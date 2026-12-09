#include <sourcemod>
#include <left4dhooks>
#include <colors>
#undef REQUIRE_PLUGIN
#include <l4d2_boss_percents>

ConVar convarRageFlowPercent;
ConVar convarRageDistance;
ConVar convarRageFreezeTime;
ConVar convarDebug;
ConVar g_hVsBossBuffer;

Handle hTankTimer;

bool 
    bHaveHadFlowOrStaticTank, 
    libraryBossPercentAvailable = false;

int iTank = -1;
int tankSpawnedSurvivorFlow = 0;
int retreatDistance;
float retreatReference = -1.0;

public Plugin myinfo =
{
    name = "L4D2 Tank Rage",
    author = "Sir, sheo",
    description = "Manage Tank Rage when Survivors are running back.",
    url = "https://github.com/SirPlease/L4D2-Competitive-Rework"
};

public void OnPluginStart()
{
    LoadTranslation("l4d2_tankrage.phrases");
    g_hVsBossBuffer = FindConVar("versus_boss_buffer");
    convarRageFlowPercent = CreateConVar("l4d2_tankrage_flowpercent", "7", "The percentage in flow the survival have to run back to grant frustration freeze (Furthest Survivor)");
    convarRageDistance = CreateConVar("l4d2_tankrage_distance", "0", "Retreat distance in flow units per freeze. Set to 0 to use flow percentage.", _, true, 0.0);
    convarRageFreezeTime  = CreateConVar("l4d2_tankrage_freezetime", "4.0", "Seconds of Tank frustration grace added per retreat threshold.");
    convarDebug = CreateConVar("l4d2_tankrage_debug", "0", "Are we debugging?");
    HookEvent("tank_spawn", Event_TankSpawn);
    HookEvent("round_start", Event_ResetTank, EventHookMode_PostNoCopy);
    HookEvent("player_death", Event_ResetTank, EventHookMode_Post);
}

public void OnAllPluginsLoaded()
{
    libraryBossPercentAvailable = LibraryExists("l4d_boss_percent");
}

public void OnLibraryRemoved(const char[] name)
{
    if (strcmp(name, "l4d_boss_percent") == 0) libraryBossPercentAvailable = false;
}

public void OnLibraryAdded(const char[] name)
{
    if (strcmp(name, "l4d_boss_percent") == 0) libraryBossPercentAvailable = true;
}

public void L4D_OnFirstSurvivorLeftSafeArea_Post()
{
    if (libraryBossPercentAvailable)
        tankSpawnedSurvivorFlow = GetStoredTankPercent();
    else
        tankSpawnedSurvivorFlow = L4D2Direct_GetVSTankFlowPercent(InSecondHalfOfRound()) ? RoundToNearest(L4D2Direct_GetVSTankFlowPercent(InSecondHalfOfRound()) * 100.0) : 0;
}

void Event_TankSpawn(Event hEvent, char[] sEventName, bool dontBroadcast)
{
    // A positive distance opts into shared fights. Keep the original percentage
    // mode's spawn, finale, pass and death handling for ZoneMod.
    if (retreatDistance > 0)
        return;

    if (hTankTimer == null && convarRageDistance.IntValue > 0)
    {
        retreatDistance = convarRageDistance.IntValue;
        retreatReference = GetMaxSurvivorFlow();
        CPrintToChatAll("%t %t", "Tag", "SurvivorsRunBackDistance");
        hTankTimer = CreateTimer(0.1, Timer_Retreat, _, TIMER_REPEAT);
        return;
    }

    iTank = GetClientOfUserId(hEvent.GetInt("userid"));

    if (convarDebug.BoolValue) 
        PrintToChatAll("[%s]: %N is Tank", sEventName, iTank);

    if (bHaveHadFlowOrStaticTank)
        return;

    /*
        This is needed for maps that do not have a flow tank.
        We will however be checking if the map is the last map in the campaign as we don't want to mess with finale tanks
        tankSpawnedSuvivorFlow will always be 0 for static tanks, so we need to rely on another method in this check.
    */
    if (tankSpawnedSurvivorFlow == 0)
    {
        if (L4D_IsMissionFinalMap())
            return;

        tankSpawnedSurvivorFlow = min(RoundToNearest(((L4D2_GetFurthestSurvivorFlow() + g_hVsBossBuffer.FloatValue) / L4D2Direct_GetMapMaxFlowDistance()) * 100.0), 100);
    }

    if (!IsFakeClient(iTank))
    {
        CPrintToChatAll("%t %t", "Tag", "SurvivorsRunBack", convarRageFlowPercent.IntValue, convarRageFreezeTime.FloatValue);
        hTankTimer = CreateTimer(0.1, timerTank, _, TIMER_REPEAT)
        bHaveHadFlowOrStaticTank = true;
    }
}

void Event_ResetTank(Event hEvent, char[] sEventName, bool dontBroadcast)
{
    if (strcmp(sEventName, "player_death") == 0)
    {
        if (retreatDistance > 0)
        {
            if (!HasLivingTank(GetClientOfUserId(hEvent.GetInt("userid"))))
            {
                delete hTankTimer;
                retreatDistance = 0;
            }
            return;
        }

        char sVictimName[32];
        hEvent.GetString("victimname", sVictimName, sizeof(sVictimName), "None");

        if (strcmp(sVictimName, "Tank") != 0)
            return;
    }
    else
    {
        retreatDistance = 0;
        bHaveHadFlowOrStaticTank = false;
        tankSpawnedSurvivorFlow = 0;
        iTank = -1;

        if (convarDebug.BoolValue) 
            PrintToChatAll("[%s]: Everything is reset!", sEventName);
    }
    
    delete hTankTimer;
}

Action timerTank(Handle timer)
{
    if (IsClientInGame(iTank) && !IsFakeClient(iTank))
    {
        int current = GetBossProximity();

        if (current == 0) 
          return Plugin_Continue;

        int diff = tankSpawnedSurvivorFlow - current;
        int flowPercent = convarRageFlowPercent.IntValue;

        if (diff >= flowPercent)
        {
            float fTimeToAdd = 0.0;

            for (int i = diff; i >= flowPercent; i -= flowPercent)
            {
                tankSpawnedSurvivorFlow -= flowPercent;
                fTimeToAdd += convarRageFreezeTime.FloatValue;
            }

            int tankFrustration = 100 - L4D_GetTankFrustration(iTank);
            float fTankGrace = CTimer_GetRemainingTime(GetFrustrationTimer(iTank));

            if (fTankGrace < 0.0) fTankGrace = 0.0;

            if (convarDebug.BoolValue)
            {
                PrintToChatAll("\x04[\x03%N\x04]\x01: Flow Difference since last check: %i", iTank, diff);
                PrintToChatAll("\x04[\x03%N\x04]\x01: Frus: \x03%i \x01- Grace: \x03%f\x04s", iTank, tankFrustration, fTankGrace);
                PrintToChatAll("\x04[\x03%N\x04]\x01: Set Grace To: \x03%f\x04s", iTank, fTankGrace + fTimeToAdd);
            }

            fTankGrace += fTimeToAdd;
            CTimer_Start(GetFrustrationTimer(iTank), fTankGrace);
        }
    }
    
    return Plugin_Continue;
}

int GetBossProximity()
{
    float fSurvivorCompletion = GetMaxSurvivorFlow() / L4D2Direct_GetMapMaxFlowDistance();

    if (fSurvivorCompletion <= 0.0)
        return 0;

    float proximity = fSurvivorCompletion + g_hVsBossBuffer.FloatValue / L4D2Direct_GetMapMaxFlowDistance();

    return RoundToNearest(((proximity > 1.0) ? 1.0 : proximity) * 100.0);
}

bool IsLivingTank(int client)
{
    return IsClientInGame(client) && GetClientTeam(client) == 3 && IsPlayerAlive(client)
        && L4D2_GetPlayerZombieClass(client) == L4D2ZombieClass_Tank;
}

bool HasLivingTank(int exclude = 0)
{
    for (int client = 1; client <= MaxClients; client++)
    {
        if (client != exclude && IsLivingTank(client))
            return true;
    }
    return false;
}

Action Timer_Retreat(Handle timer)
{
    // Also handle Tanks disappearing without a death event.
    if (!HasLivingTank())
    {
        hTankTimer = null;
        retreatDistance = 0;
        return Plugin_Stop;
    }

    float flow = GetMaxSurvivorFlow();
    if (flow < 0.0)
        return Plugin_Continue;
    if (retreatReference < 0.0)
        retreatReference = flow;

    int steps = RoundToFloor((retreatReference - flow) / retreatDistance);
    if (steps <= 0)
        return Plugin_Continue;

    // Spend each threshold once for the fight, then extend each Tank's own timer.
    retreatReference -= steps * retreatDistance;
    float extra = steps * convarRageFreezeTime.FloatValue;
    for (int client = 1; client <= MaxClients; client++)
    {
        if (!IsLivingTank(client))
            continue;

        CountdownTimer grace = GetFrustrationTimer(client);
        float remaining = CTimer_GetRemainingTime(grace);
        if (remaining < 0.0)
            remaining = 0.0;

        CTimer_Start(grace, remaining + extra);
        if (convarDebug.BoolValue)
            PrintToChatAll("[Tank Rage] %N gained %.1f seconds (%.1f remaining)", client, extra, remaining + extra);
    }
    return Plugin_Continue;
}

// Negative means no reliable sample. Zero is a valid distance at map start.
float GetMaxSurvivorFlow()
{
    float flow = -1.0, tmp_flow = 0.0;
    Address pNavArea;
    for (int i = 1; i <= MaxClients; i++) {
        if (IsClientInGame(i) && GetClientTeam(i) == 2 && IsPlayerAlive(i)) {
            pNavArea = L4D_GetLastKnownArea(i);
            if (pNavArea != Address_Null) {
                tmp_flow = L4D2Direct_GetTerrorNavAreaFlow(pNavArea);
                flow = (flow > tmp_flow) ? flow : tmp_flow;
            }
            else return -1.0;
        }
    }

    return flow;
}

CountdownTimer GetFrustrationTimer(int client)
{
    static int s_iOffs_m_frustrationTimer = -1;
    if (s_iOffs_m_frustrationTimer == -1)
        s_iOffs_m_frustrationTimer = FindSendPropInfo("CTerrorPlayer", "m_frustration") + 4;
    
    return view_as<CountdownTimer>(GetEntityAddress(client) + view_as<Address>(s_iOffs_m_frustrationTimer));
}

InSecondHalfOfRound()
{
    return GameRules_GetProp("m_bInSecondHalfOfRound");
}

int min(int a, int b) 
{
    return a < b ? a : b;
}

/**
 * Check if the translation file exists
 *
 * @param translation	Translation name.
 * @noreturn
 */
stock void LoadTranslation(const char[] translation)
{
	char
		sPath[PLATFORM_MAX_PATH],
		sName[64];

	FormatEx(sName, sizeof(sName), "translations/%s.txt", translation);
	BuildPath(Path_SM, sPath, sizeof(sPath), sName);
	if (!FileExists(sPath))
		SetFailState("Missing translation file %s.txt", translation);

	LoadTranslations(translation);
}
