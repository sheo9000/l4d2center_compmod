#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <left4dhooks>
#undef REQUIRE_PLUGIN
#include <l4d2lib>
#define REQUIRE_PLUGIN

#define TEAM_SIZE 4
#define ITEM_PILLS (1 << 0)
#define ITEM_AID_KIT (1 << 1)

ConVar g_SupportedItems;
ConVar g_ReferenceItems;
ConVar g_Enabled;
ConVar g_DefibPenalty;
ConVar g_SurvivalBonus;
bool g_AliasesRegistered;
int g_MapDistance = -1;

enum struct RoundBonus
{
    int total;
    int maxBonus;
    int items;
    int pills;
    int aidkits;
    int incaps;
}

RoundBonus g_FinalBonus[2];
int g_ScoringTeam = -1;
int g_SavedPenalty, g_SavedSurvivalBonus;

public Plugin myinfo =
{
    name = "L4D2Center Scoring System",
    author = "sheo",
    description = "Health bonus system",
    version = "1.0"
};

public void OnPluginStart()
{
    g_Enabled = CreateConVar("l4d2center_scoremod_enabled", "0",
        "0 = informational only, 1 = apply the health bonus to versus scores.", _, true, 0.0, true, 1.0);
    g_DefibPenalty = FindConVar("vs_defib_penalty");
    g_SurvivalBonus = FindConVar("vs_survival_bonus");
    g_SupportedItems = CreateConVar("scoremod_l4d2center_items", "1",
        "Health items counted in the bonus (bitmask): 0 = none, 1 = pills, 2 = aid kits, 3 = both.");
    g_ReferenceItems = CreateConVar("scoremod_l4d2center_reference_items", "-1",
        "Health items per survivor at 100% bonus: -1 = match supported items, 0 = none, 1 = pills, 2 = aid kits, 3 = both.",
        _, true, -1.0, true, 3.0);
    RegConsoleCmd("sm_health2", CmdHealth, "Show the team's current health bonus.");
    g_Enabled.AddChangeHook(OnEnabledChanged);
    RegisterEnabledAliases();
    HookEvent("round_start", OnRoundStart, EventHookMode_PostNoCopy);
}

void OnEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!convar.BoolValue)
        RestoreScoringInputs();
    RegisterEnabledAliases();
}

void RegisterEnabledAliases()
{
    if (!g_Enabled.BoolValue || g_AliasesRegistered)
        return;

    RegConsoleCmd("sm_health", CmdHealthAlias, "Show the team's current health bonus.");
    RegConsoleCmd("sm_damage", CmdHealthAlias, "Show the team's current health bonus.");
    RegConsoleCmd("sm_bonus", CmdHealthAlias, "Show the team's current health bonus.");
    RegConsoleCmd("sm_mapinfo", CmdMapInfo, "Show the map distance and bonus at 100%.");
    g_AliasesRegistered = true;
}

public Action CmdHealthAlias(int client, int args)
{
    if (!g_Enabled.BoolValue)
        return Plugin_Continue;
    return CmdHealth(client, args);
}

public void OnMapStart()
{
    g_MapDistance = -1;
    g_FinalBonus[0].total = -1;
    g_FinalBonus[1].total = -1;
}

void OnRoundStart(Event event, const char[] name, bool dontBroadcast)
{
    // The chapter scoreboard reads the replicated cvars and defib count after round end.
    RestoreScoringInputs();
    g_FinalBonus[GameRules_GetProp("m_bInSecondHalfOfRound")].total = -1;
}

public void OnConfigsExecuted()
{
    CacheMapDistance();
}

void CacheMapDistance()
{
    int distance = -1;
    if (LibraryExists("l4d2lib"))
        distance = L4D2_GetMapValueInt("max_distance", -1);

    if (distance >= 0)
        g_MapDistance = distance;
    else
    {
        distance = L4D_GetVersusMaxCompletionScore();
        // Tank rush temporarily sets the engine distance to zero.
        if (distance > 0)
            g_MapDistance = distance;
    }
}

int GetPillHealth()
{
    ConVar hot = FindConVar("l4d_pills_hot");
    ConVar total = FindConVar("l4d_pills_hot_total");
    if (hot != null && hot.BoolValue && total != null)
        return total.IntValue;

    return FindConVar("pain_pills_health_value").IntValue;
}

bool HoldsItem(int client, L4DWeaponSlot slot, L4D2WeaponId id)
{
    int item = GetPlayerWeaponSlot(client, view_as<int>(slot));
    return item != -1 && L4D2_GetWeaponId(item) == id;
}

int GetMaxBonus()
{
    // A late load during a freeze may have missed the original engine distance.
    if (g_MapDistance < 0)
        CacheMapDistance();
    return g_MapDistance < 0 ? -1 : 2 * g_MapDistance;
}

void CalculateTeamBonus(RoundBonus bonus, bool countSurvivors = true)
{
    bonus.items = g_SupportedItems.IntValue;
    if (!countSurvivors)
        return;

    int reference = g_ReferenceItems.IntValue;
    if (reference == -1)
        reference = bonus.items;
    int pillHP = GetPillHealth();
    int earnedPillHP = (bonus.items & ITEM_PILLS) ? pillHP : 0;
    float kitFactor = FindConVar("first_aid_heal_percent").FloatValue;
    int reviveHP = FindConVar("survivor_revive_health").IntValue;
    int maxIncaps = L4D2_GetScriptValueInt("SurvivorMaxIncapacitatedCount",
        FindConVar("survivor_max_incapacitated_count").IntValue);
    int fullIncapHP = maxIncaps * reviveHP;

    int standing, totalMaxHP, teamPillHP, teamIncapHP;
    float teamHP, teamKitHP;
    for (int i = 1; i <= MaxClients && standing < TEAM_SIZE; i++)
    {
        if (!IsClientInGame(i) || L4D_GetClientTeam(i) != L4DTeam_Survivor || !IsPlayerAlive(i))
            continue;
        if (L4D_IsPlayerIncapacitated(i) || L4D_IsPlayerHangingFromLedge(i) || GetEntProp(i, Prop_Send, "m_isFallingFromLedge"))
            continue;

        int maxHP = GetEntProp(i, Prop_Send, "m_iMaxHealth");
        if (maxHP <= 0)
            continue;

        standing++;
        totalMaxHP += maxHP;

        float hp = GetClientHealth(i) + L4D_GetTempHealth(i);
        if (hp > maxHP)
            hp = float(maxHP);

        int unusedIncaps = maxIncaps - L4D_GetPlayerReviveCount(i);
        if (unusedIncaps > 0)
        {
            int incapHP = unusedIncaps * reviveHP;
            hp += incapHP;
            teamIncapHP += incapHP;
        }
        if (earnedPillHP > 0 && HoldsItem(i, L4DWeaponSlot_Pills, L4D2WeaponId_PainPills))
        {
            hp += earnedPillHP;
            teamPillHP += earnedPillHP;
        }
        float earnedKitHP = (bonus.items & ITEM_AID_KIT) ? maxHP * kitFactor + fullIncapHP : 0.0;
        if (earnedKitHP > 0.0 && HoldsItem(i, L4DWeaponSlot_FirstAid, L4D2WeaponId_FirstAidKit))
        {
            hp += earnedKitHP;
            teamKitHP += earnedKitHP;
        }

        teamHP += hp;
    }

    if (standing > 0)
    {
        float maxHP = float(totalMaxHP) / standing;
        int referencePillHP = (reference & ITEM_PILLS) ? pillHP : 0;
        float referenceKitHP = (reference & ITEM_AID_KIT) ? maxHP * kitFactor + fullIncapHP : 0.0;
        float referenceTeamHP = TEAM_SIZE * (maxHP + fullIncapHP + referencePillHP + referenceKitHP);
        if (referenceTeamHP > 0.0)
        {
            float scale = bonus.maxBonus / referenceTeamHP;
            bonus.total = RoundToNearest(teamHP * scale);
            // Round cumulative points so the displayed shares sum to the awarded total.
            float itemHP = teamPillHP + teamKitHP;
            bonus.pills = RoundToNearest(teamPillHP * scale);
            bonus.aidkits = RoundToNearest(itemHP * scale) - bonus.pills;
            bonus.incaps = RoundToNearest((itemHP + teamIncapHP) * scale) - bonus.pills - bonus.aidkits;
        }
    }
}

public Action L4D2_OnEndVersusModeRound(bool countSurvivors)
{
    int half = GameRules_GetProp("m_bInSecondHalfOfRound");
    if (g_FinalBonus[half].total >= 0)
        return Plugin_Continue;

    RoundBonus bonus;
    bonus.maxBonus = GetMaxBonus();
    if (bonus.maxBonus < 0)
        return Plugin_Continue;

    CalculateTeamBonus(bonus, countSurvivors);
    g_FinalBonus[half] = bonus;
    if (g_Enabled.BoolValue)
    {
        g_ScoringTeam = GameRules_GetProp("m_bAreTeamsFlipped");
        g_SavedPenalty = g_DefibPenalty.IntValue;
        g_SavedSurvivalBonus = g_SurvivalBonus.IntValue;
        g_SurvivalBonus.IntValue = 0;
        // The engine subtracts the penalty, so one synthetic defib awards the exact bonus.
        g_DefibPenalty.IntValue = -bonus.total;
        GameRules_SetProp("m_iVersusDefibsUsed", bonus.total > 0 ? 1 : 0, 4, g_ScoringTeam);
    }
    return Plugin_Continue;
}

void RestoreScoringInputs()
{
    if (g_ScoringTeam == -1)
        return;

    GameRules_SetProp("m_iVersusDefibsUsed", 0, 4, g_ScoringTeam);
    g_DefibPenalty.IntValue = g_SavedPenalty;
    g_SurvivalBonus.IntValue = g_SavedSurvivalBonus;
    g_ScoringTeam = -1;
}

public void OnMapEnd()
{
    RestoreScoringInputs();
}

public void L4D2_OnEndVersusModeRound_PostHandled()
{
    // Another plugin blocked the engine call. Discard the snapshot so a retry can score.
    g_FinalBonus[GameRules_GetProp("m_bInSecondHalfOfRound")].total = -1;
    RestoreScoringInputs();
}

public void OnPluginEnd()
{
    RestoreScoringInputs();
}

public Action CmdMapInfo(int client, int args)
{
    if (!g_Enabled.BoolValue)
        return Plugin_Continue;

    int maxBonus = GetMaxBonus();
    if (maxBonus < 0)
    {
        ReplyToCommand(client, "[L4D2Center] Map distance is unavailable.");
        return Plugin_Handled;
    }

    ReplyToCommand(client, "Distance: %d | Bonus at 100%%: %d", g_MapDistance, maxBonus);
    return Plugin_Handled;
}

void PrintRoundBonus(int client, int round, RoundBonus bonus, bool showDistance = true)
{
    float percent = bonus.maxBonus > 0 ? 100.0 * bonus.total / bonus.maxBonus : 0.0;
    char distance[32];
    if (showDistance)
        Format(distance, sizeof(distance), " (distance: %d)", bonus.maxBonus / 2);

    int hp = bonus.total - bonus.pills - bonus.aidkits - bonus.incaps;
    char items[48], details[128];
    if (bonus.items & ITEM_PILLS)
        Format(items, sizeof(items), ", Pills: %d", bonus.pills);
    if (bonus.items & ITEM_AID_KIT)
        Format(items, sizeof(items), "%s, Aidkits: %d", items, bonus.aidkits);
    Format(details, sizeof(details), "%s [HP: %d%s, Incaps: %d]", distance, hp, items, bonus.incaps);
    if (client == 0)
        PrintToServer("R#%d Bonus: %d <%.1f%%>%s", round, bonus.total, percent, details);
    else
        PrintToChat(client, "\x01R\x04#%d\x01 Bonus: \x05%d\x01 <\x03%.1f%%\x01>%s", round, bonus.total, percent, details);
}

public Action CmdHealth(int client, int args)
{
    int half = GameRules_GetProp("m_bInSecondHalfOfRound");
    if (half == 1 && g_FinalBonus[0].total >= 0)
        PrintRoundBonus(client, 1, g_FinalBonus[0], false);
    if (g_FinalBonus[half].total >= 0)
    {
        PrintRoundBonus(client, half + 1, g_FinalBonus[half]);
        return Plugin_Handled;
    }

    RoundBonus bonus;
    bonus.maxBonus = GetMaxBonus();
    if (bonus.maxBonus >= 0)
    {
        CalculateTeamBonus(bonus);
        PrintRoundBonus(client, half + 1, bonus);
    }
    else if (client == 0)
        PrintToServer("[L4D2Center] Map distance is unavailable.");
    else
        PrintToChat(client, "[L4D2Center] Map distance is unavailable.");
    return Plugin_Handled;
}
