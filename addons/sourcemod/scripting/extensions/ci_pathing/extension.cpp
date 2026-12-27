#include "extension.h"
#include "CDetour/detours.h"
#include <ISDKHooks.h>
#include <engine/IEngineTrace.h>
#include <engine/ICollideable.h>
#include <tier1/convar.h>
#include <icvar.h>
#include <shareddefs.h>
#include <algorithm>
#include <type_traits>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#if !defined(__linux__) || !defined(__i386__)
#error CI pathing supports Linux x86 L4D2 only
#endif

namespace {
class CIPathing final : public SDKExtension, public ISMEntityListener, public IConCommandBaseAccessor {
public:
    bool SDK_OnMetamodLoad(ISmmAPI *ismm, char *error, size_t maxlen, bool late) override;
    bool SDK_OnLoad(char *error, size_t maxlen, bool late) override;
    void SDK_OnAllLoaded() override;
    bool QueryRunning(char *error, size_t maxlength) override;
    void NotifyInterfaceDrop(SMInterface *iface) override;
    void SDK_OnUnload() override;
    void OnCoreMapStart(edict_t *, int, int) override;
    void OnCoreMapEnd() override;
    void OnEntityCreated(CBaseEntity *entity, const char *name) override;
    void OnEntityDestroyed(CBaseEntity *entity) override;
    bool RegisterConCommandBase(ConCommandBase *cmd) override {
        return g_SMAPI->RegisterConCommandBase(g_PLAPI, cmd);
    }
};

CIPathing extension;
CGlobalVars *globals;
ISDKHooks *sdkhooks;
IEngineTrace *trace;
IGameConfig *config;
CUtlVector<void *> *navAreas;
const Vector &(*areaCenter)(const void *);
const Vector &(*origin)(CBaseEntity *);
void *(*nextBot)(CBaseEntity *);
bool (*fireDimensions)(CBaseEntity *, Vector *, Vector *);
std::vector<CDetour *> hooks;
bool running, hooked;
int nextScan;

void Configure();
ConVar enabled("sm_ci_pathing", "0", FCVAR_NONE, "Make common infected avoid damaging map fires",
               true, 0.0f, true, 1.0f, [](IConVar *, const char *, float) { Configure(); });

const Vector hullMin(-16, -16, 0), hullMax(16, 16, 72);
constexpr float proximity = 512.0f;

struct Common {
    CBaseEntity *entity;
    int nextCheck = 0;
    Vector checkedAt{0, 0, 0};
    bool nearby = false;
};
std::unordered_map<void *, Common> commons;
Common *current;

struct Fire {
    CBaseEntity *entity;
    ICollideable *brush;
    Vector low, high; // World bounds expanded by the common's hull.

    bool operator==(const Fire &other) const {
        return entity == other.entity && low == other.low && high == other.high;
    }

    bool Intersects(const Vector &start, const Vector &end, bool area) const {
        for (int i = 0; i < 3; ++i) {
            if ((start[i] < low[i] && end[i] < low[i]) ||
                (start[i] > high[i] && end[i] > high[i])) return false;
        }
        // Brush bounds alone can cover empty space on irregular map triggers.
        if (brush) {
            Ray_t ray;
            ray.Init(start, end, hullMin, hullMax);
            trace_t hit;
            trace->ClipRayToCollideable(ray, MASK_ALL, brush, &hit);
            return hit.DidHit() && (area || !hit.startsolid);
        }
        if (area) return true;
        // Intersect the motion segment with the expanded env_fire box. Allow
        // escape when the fire starts under an infected.
        float enter = 0, leave = 1;
        bool inside = true;
        for (int i = 0; i < 3; ++i) {
            if (start[i] < low[i] || start[i] > high[i]) inside = false;
            const float delta = end[i] - start[i];
            if (delta == 0) continue; // Outside parallel segments were rejected above.
            float a = (low[i] - start[i]) / delta, b = (high[i] - start[i]) / delta;
            if (a > b) std::swap(a, b);
            enter = std::max(enter, a);
            leave = std::min(leave, b);
        }
        return !inside && enter <= leave;
    }
};

std::unordered_map<CBaseEntity *, bool> sources; // true for env_fire
std::vector<Fire> fires, pending;
std::unordered_set<const void *> burning;

bool HitsFire(const Vector &start, const Vector &end, bool area = false) {
    for (const Fire &fire : fires)
        if (fire.entity && fire.Intersects(start, end, area)) return true;
    return false;
}

bool Nearby(const Vector &pos) {
    for (const Fire &fire : fires) {
        float distanceSq = 0;
        for (int i = 0; i < 3; ++i) {
            const float d = pos[i] - std::clamp(pos[i], fire.low[i], fire.high[i]);
            distanceSq += d * d;
        }
        if (distanceSq <= proximity * proximity) return true;
    }
    return false;
}

// ci_motion detours Infected::Update. Scope the checks to its nested
// INextBot::Update instead, with only registered common infected as owners.
DETOUR_DECL_MEMBER0(UpdateBot, void) {
    Common *previous = current;
    auto it = commons.find(this);
    current = it == commons.end() ? nullptr : &it->second;
    const int tick = globals->tickcount;
    if (current && tick >= current->nextCheck) {
        current->checkedAt = origin(current->entity);
        current->nearby = Nearby(current->checkedAt);
        // Check immediately on spawn/fire changes, then stagger by entity index.
        const int interval = std::max(1, int(0.25f / globals->interval_per_tick));
        const int phase = gamehelpers->EntityToBCompatRef(current->entity) % interval;
        current->nextCheck = tick + interval - (tick + interval - phase) % interval;
    }
    DETOUR_MEMBER_CALL(UpdateBot)();
    current = previous;
}

DETOUR_DECL_MEMBER1(Traversable, bool, const void *, area) {
    if (current && burning.count(area)) return false;
    return DETOUR_MEMBER_CALL(Traversable)(area);
}

DETOUR_DECL_MEMBER2(Shortcut, bool, const Vector &, start, const Vector &, end) {
    // Even distant shortcuts can cross a fire.
    if (current && HitsFire(start, end)) return false;
    return DETOUR_MEMBER_CALL(Shortcut)(start, end);
}

DETOUR_DECL_MEMBER1(Step, bool, const Vector &, end) {
    if (current && nextBot(current->entity) == this) {
        const Vector &start = origin(current->entity);
        // Long steps or teleports can invalidate the cached distance.
        const float safe = proximity * 0.5f;
        if ((current->nearby || start.DistToSqr(current->checkedAt) >= safe * safe ||
             end.DistToSqr(current->checkedAt) >= safe * safe) && HitsFire(start, end))
            return false;
    }
    return DETOUR_MEMBER_CALL(Step)(end);
}

void SetHooks(bool active) {
    if (hooked == active) return;
    for (auto *hook : hooks) {
        if (active) hook->EnableDetour();
        else hook->DisableDetour();
    }
    hooked = active;
}

template <typename T>
T Field(CBaseEntity *entity, const char *name) {
    sm_datatable_info_t info;
    if (!gamehelpers->FindDataMapInfo(gamehelpers->GetDataMap(entity), name, &info)) return T{};
    return *reinterpret_cast<T *>(reinterpret_cast<char *>(entity) + info.actual_offset);
}

bool Bounds(CBaseEntity *entity, bool env, Fire &fire) {
    fire.entity = entity;
    if (env) {
        if (!Field<bool>(entity, "m_bEnabled") || Field<float>(entity, "m_flDamageScale") <= 0 ||
            !fireDimensions(entity, &fire.low, &fire.high)) return false;
        const Vector &pos = origin(entity);
        fire.low += pos;
        fire.high += pos;
    } else {
        if (Field<bool>(entity, "m_bDisabled") ||
            !(Field<int>(entity, "m_bitsDamageInflict") & DMG_BURN) ||
            Field<float>(entity, "m_flDamage") <= 0) return false;
        edict_t *edict = gamehelpers->EdictOfIndex(gamehelpers->EntityToBCompatRef(entity));
        if (!edict || !(fire.brush = edict->GetCollideable())) return false;
        fire.brush->WorldSpaceSurroundingBounds(&fire.low, &fire.high);
    }
    fire.low -= hullMax;
    fire.high -= hullMin;
    return true;
}

void Frame(bool simulating) {
    if (!running || !simulating || globals->tickcount < nextScan) return;
    nextScan = globals->tickcount + std::max(1, int(0.1f / globals->interval_per_tick));
    pending.clear();
    for (const auto &source : sources) {
        Fire fire{};
        if (Bounds(source.first, source.second, fire)) pending.push_back(fire);
    }
    if (pending == fires) return;

    fires.swap(pending);
    burning.clear();
    if (!fires.empty()) {
        for (int i = 0; i < navAreas->Count(); ++i) {
            const void *area = (*navAreas)[i];
            const Vector &center = areaCenter(area);
            if (HitsFire(center, center, true)) burning.insert(area);
        }
        for (auto &entry : commons) entry.second.nextCheck = 0;
    }
    SetHooks(!fires.empty());
}

void CIPathing::OnEntityCreated(CBaseEntity *entity, const char *name) {
    if (!name) return;
    if (!strcmp(name, "infected")) {
        commons[nextBot(entity)] = Common{entity};
    } else if (!strcmp(name, "trigger_hurt") || !strcmp(name, "env_fire")) {
        sources[entity] = name[0] == 'e';
        nextScan = 0; // Check after spawn keyvalues have been applied.
    }
}

void CIPathing::OnEntityDestroyed(CBaseEntity *entity) {
    // SDKHooks can report a disconnect after the client entity is gone.
    if (!entity) return;
    if (sources.erase(entity)) {
        // Never keep a deleted trigger's collision pointer until the next scan.
        for (Fire &fire : fires) {
            if (fire.entity == entity) {
                fire.entity = nullptr;
                fire.brush = nullptr;
            }
        }
        nextScan = 0;
        return;
    }
    const char *name = gamehelpers->GetEntityClassname(entity);
    if (!name || strcmp(name, "infected")) return;
    if (current && current->entity == entity) current = nullptr;
    commons.erase(nextBot(entity));
}

void Stop() {
    if (!running) return;
    running = false;
    SetHooks(false);
    g_pSM->RemoveGameFrameHook(Frame);
    sdkhooks->RemoveEntityListener(&extension);
    current = nullptr;
    commons.clear();
    sources.clear();
    fires.clear();
    pending.clear();
    burning.clear();
}

void Configure() {
    if (!enabled.GetBool()) {
        Stop();
        return;
    }
    if (!sdkhooks || running || !g_pSM->IsMapRunning()) return;
    running = true;
    sdkhooks->AddEntityListener(&extension);
    for (int i = globals->maxClients + 1; i < globals->maxEntities; ++i) {
        CBaseEntity *entity = gamehelpers->ReferenceToEntity(i);
        if (entity) extension.OnEntityCreated(entity, gamehelpers->GetEntityClassname(entity));
    }
    nextScan = 0;
    g_pSM->AddGameFrameHook(Frame);
}

void CIPathing::OnCoreMapStart(edict_t *, int, int) { Configure(); }
void CIPathing::OnCoreMapEnd() { Stop(); }

bool CIPathing::SDK_OnMetamodLoad(ISmmAPI *ismm, char *error, size_t maxlen, bool) {
    GET_V_IFACE_CURRENT(GetEngineFactory, g_pCVar, ICvar, CVAR_INTERFACE_VERSION);
    GET_V_IFACE_CURRENT(GetEngineFactory, trace, IEngineTrace, INTERFACEVERSION_ENGINETRACE_SERVER);
    globals = ismm->GetCGlobals();
    return true;
}

bool CIPathing::SDK_OnLoad(char *error, size_t maxlen, bool) {
    if (!gameconfs->LoadGameConfigFile("ci_pathing", &config, error, maxlen)) return false;
    auto resolve = [&](const char *name, auto &out) {
        void *address = nullptr;
        if (!config->GetMemSig(name, &address) || !address) {
            snprintf(error, maxlen, "Missing engine symbol %s", name);
            return false;
        }
        out = reinterpret_cast<std::remove_reference_t<decltype(out)>>(address);
        return true;
    };
    if (!resolve("TheNavAreas", navAreas) || !resolve("GetCenter", areaCenter) ||
        !resolve("GetAbsOrigin", origin) || !resolve("MyNextBotPointer", nextBot) ||
        !resolve("FireDimensions", fireDimensions)) {
        SDK_OnUnload();
        return false;
    }

    CDetourManager::Init(g_pSM->GetScriptingEngine(), config);
    struct Hook { const char *name; void *callback; void **trampoline; };
    const Hook specs[] = {
        {"UpdateBot", GET_MEMBER_CALLBACK(UpdateBot), GET_MEMBER_TRAMPOLINE(UpdateBot)},
        {"Traversable", GET_MEMBER_CALLBACK(Traversable), GET_MEMBER_TRAMPOLINE(Traversable)},
        {"Shortcut", GET_MEMBER_CALLBACK(Shortcut), GET_MEMBER_TRAMPOLINE(Shortcut)},
        {"Step", GET_MEMBER_CALLBACK(Step), GET_MEMBER_TRAMPOLINE(Step)}
    };
    for (const Hook &spec : specs) {
        auto *hook = CDetourManager::CreateDetour(spec.callback, spec.trampoline, spec.name);
        if (!hook) {
            snprintf(error, maxlen, "Cannot hook %s", spec.name);
            SDK_OnUnload();
            return false;
        }
        hooks.push_back(hook);
    }
    sharesys->AddDependency(myself, "sdkhooks.ext", true, true);
    ConVar_Register(0, this);
    return true;
}

void CIPathing::SDK_OnAllLoaded() {
    SM_GET_LATE_IFACE(SDKHOOKS, sdkhooks);
    Configure();
}

void CIPathing::NotifyInterfaceDrop(SMInterface *iface) {
    if (iface == sdkhooks) {
        Stop();
        sdkhooks = nullptr;
    }
}

bool CIPathing::QueryRunning(char *error, size_t maxlength) {
    SM_CHECK_IFACE(SDKHOOKS, sdkhooks);
    return true;
}

void CIPathing::SDK_OnUnload() {
    Stop();
    for (auto *hook : hooks) hook->Destroy();
    hooks.clear();
    if (config) gameconfs->CloseGameConfigFile(config);
    config = nullptr;
    ConVar_Unregister();
}
} // namespace

SMEXT_LINK(&extension);
