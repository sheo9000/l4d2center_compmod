#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <dhooks>
#include <left4dhooks>

public Plugin myinfo =
{
    name = "map_changes",
    description = "Various map changes that can't be implemented through Stripper",
    version = "1.0"
};

int g_Common;
Handle g_FireDimensions;
bool g_HasEnvFire;
float g_Start[3], g_End[3];
float g_Mins[3] = {-16.0, -16.0, 0.0};
float g_Maxs[3] = {16.0, 16.0, 72.0};
bool g_Hit, g_CheckArea;

DynamicDetour MakeHook(GameData data, const char[] name, ReturnType result, ThisPointerType thisType = ThisPointer_Ignore)
{
    DynamicDetour hook = new DynamicDetour(Address_Null, CallConv_THISCALL, result, thisType);
    if (!hook.SetFromConf(data, SDKConf_Signature, name))
        SetFailState("Missing signature for %s", name);
    return hook;
}

public void OnPluginStart()
{
    GameData data = new GameData("map_changes");
    if (data == null)
        SetFailState("Missing map_changes.txt");

    StartPrepSDKCall(SDKCall_Static);
    PrepSDKCall_SetFromConf(data, SDKConf_Signature, "FireSystem_GetFireDamageDimensions");
    PrepSDKCall_AddParameter(SDKType_CBaseEntity, SDKPass_Pointer);
    PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_ByRef, 0, VENCODE_FLAG_COPYBACK);
    PrepSDKCall_AddParameter(SDKType_Vector, SDKPass_ByRef, 0, VENCODE_FLAG_COPYBACK);
    PrepSDKCall_SetReturnInfo(SDKType_Bool, SDKPass_Plain);
    g_FireDimensions = EndPrepSDKCall();
    if (g_FireDimensions == null)
        SetFailState("Missing FireSystem_GetFireDamageDimensions");

    DynamicDetour update = MakeHook(data, "Infected::Update", ReturnType_Void, ThisPointer_CBaseEntity);
    DynamicDetour area = MakeHook(data, "ZombieBotLocomotion::IsAreaTraversable", ReturnType_Bool);
    area.AddParam(HookParamType_Int);
    DynamicDetour ray = MakeHook(data, "CNavMesh::DoesRayStayWithinMesh", ReturnType_Bool);
    ray.AddParam(HookParamType_VectorPtr);
    ray.AddParam(HookParamType_VectorPtr);
    DynamicDetour move = MakeHook(data, "INextBot::SetPosition", ReturnType_Bool);
    move.AddParam(HookParamType_VectorPtr);
    delete data;

    if (!update.Enable(Hook_Pre, BeginUpdate) || !update.Enable(Hook_Post, EndUpdate)
        || !area.Enable(Hook_Post, CheckArea) || !ray.Enable(Hook_Pre, CheckShortcut)
        || !move.Enable(Hook_Pre, CheckStep))
        SetFailState("Could not hook common infected movement");
}

public void OnMapStart()
{
    g_HasEnvFire = FindEntityByClassname(-1, "env_fire") != -1;
}

public void OnEntityCreated(int entity, const char[] classname)
{
    if (StrEqual(classname, "env_fire"))
        g_HasEnvFire = true;
}

// The engine shares the path and movement functions with other bots.
public MRESReturn BeginUpdate(int entity)
{
    char classname[16];
    GetEntityClassname(entity, classname, sizeof(classname));
    g_Common = StrEqual(classname, "infected") ? entity : 0;
    return MRES_Ignored;
}

public MRESReturn EndUpdate(int entity)
{
    g_Common = 0;
    return MRES_Ignored;
}

// A horde can check the same nav area thousands of times in a single frame.
public MRESReturn CheckArea(DHookReturn result, DHookParam params)
{
    if (!g_Common || !result.Value)
        return MRES_Ignored;

    static Address keys[4096];
    static int ticks[4096];
    static bool burning[4096];
    Address area = params.Get(1);
    int slot = (view_as<int>(area) >>> 4) % sizeof(keys);
    int tick = GetGameTickCount();
    if (keys[slot] != area || ticks[slot] != tick)
    {
        float center[3];
        L4D_GetNavAreaCenter(area, center);
        keys[slot] = area;
        ticks[slot] = tick;
        burning[slot] = HitsFire(center, center, true);
    }
    if (!burning[slot])
        return MRES_Ignored;

    result.Value = false;
    return MRES_Supercede;
}

public MRESReturn CheckShortcut(DHookReturn result, DHookParam params)
{
    if (!g_Common)
        return MRES_Ignored;

    float start[3], end[3];
    params.GetVector(1, start);
    params.GetVector(2, end);
    if (!HitsFire(start, end))
        return MRES_Ignored;

    result.Value = false;
    return MRES_Supercede;
}

// Catch short steps, corner cutting and fires that start after a path was built.
public MRESReturn CheckStep(DHookReturn result, DHookParam params)
{
    if (!g_Common)
        return MRES_Ignored;

    float start[3], end[3];
    GetEntPropVector(g_Common, Prop_Data, "m_vecAbsOrigin", start);
    params.GetVector(1, end);
    if (GetVectorDistance(start, end, true) == 0.0 || !HitsFire(start, end))
        return MRES_Ignored;

    result.Value = false;
    return MRES_Supercede;
}

bool HitsFire(const float start[3], const float end[3], bool checkArea = false)
{
    g_Start = start;
    g_End = end;
    g_CheckArea = checkArea;
    g_Hit = false;
    int mask = PARTITION_TRIGGER_EDICTS;
    if (g_HasEnvFire)
        mask |= PARTITION_NON_STATIC_EDICTS;
    TR_EnumerateEntitiesHull(start, end, g_Mins, g_Maxs, mask, CheckFire);
    return g_Hit;
}

public bool CheckFire(int entity)
{
    if (entity <= MaxClients || !IsValidEntity(entity))
        return true;

    char classname[24];
    GetEntityClassname(entity, classname, sizeof(classname));
    if (StrEqual(classname, "trigger_hurt"))
    {
        if (GetEntProp(entity, Prop_Data, "m_bDisabled")
            || !(GetEntProp(entity, Prop_Data, "m_bitsDamageInflict") & DMG_BURN)
            || GetEntPropFloat(entity, Prop_Data, "m_flDamage") <= 0.0)
            return true;

        // A fire can ignite under a common. Allow it to leave.
        Handle trace = TR_ClipRayHullToEntityEx(g_Start, g_End, g_Mins, g_Maxs, MASK_ALL, entity);
        g_Hit = TR_DidHit(trace) && (g_CheckArea || !TR_StartSolid(trace));
        delete trace;
    }
    else if (StrEqual(classname, "env_fire") && GetEntProp(entity, Prop_Data, "m_bEnabled")
        && GetEntPropFloat(entity, Prop_Data, "m_flDamageScale") > 0.0)
    {
        g_Hit = HitsEnvFire(entity);
    }
    return !g_Hit;
}

// env_fire has no solid brush. Sweep the common's hull through its current damage bounds.
bool HitsEnvFire(int entity)
{
    float low[3], high[3], origin[3];
    if (!SDKCall(g_FireDimensions, entity, low, high))
        return false;
    GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", origin);
    float enter = 0.0, leave = 1.0;
    bool inside = true;
    for (int i = 0; i < 3; i++)
    {
        float min = origin[i] + low[i] - g_Maxs[i] - g_Start[i];
        float max = origin[i] + high[i] - g_Mins[i] - g_Start[i];
        float delta = g_End[i] - g_Start[i];
        if (min > 0.0 || max < 0.0)
        {
            inside = false;
            if (delta == 0.0)
                return false;
        }
        if (delta == 0.0)
            continue;
        float first = (delta > 0.0 ? min : max) / delta;
        float last = (delta > 0.0 ? max : min) / delta;
        if (first > enter) enter = first;
        if (last < leave) leave = last;
        if (enter > leave) return false;
    }
    return g_CheckArea || !inside;
}
