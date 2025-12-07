#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <reapi>

#define CONFIG_FILENAME "bots.ini"

enum _:FileSection 
{
    SECTION_NONE,
    SECTION_SETTINGS,
    SECTION_BOT_NAMES,
    SECTION_BOT_COUNT
}

new g_currentFileSection = SECTION_NONE
new g_reservedSlots, g_totalSlots
new Array:g_botNamesArray, Array:g_connectedBotNamesArray, Array:g_botIdsArray
new g_maxBotCount, g_currentBotCount, g_requestedBotCount

public plugin_init() 
{
    register_plugin("[KIDD] Spectator Bots", "1.6", "kidd0x + autorul original")

    new configFilePath[64]
    get_configsdir(configFilePath, charsmax(configFilePath))
    add(configFilePath, charsmax(configFilePath), "/")
    add(configFilePath, charsmax(configFilePath), CONFIG_FILENAME)

    CreateDefaultConfigFile(configFilePath)

    g_botNamesArray = ArrayCreate(32)
    g_connectedBotNamesArray = ArrayCreate(32)
    g_botIdsArray = ArrayCreate()

    new INIParser:parser = INI_CreateParser()
    INI_SetReaders(parser, "OnKeyValue", "OnNewSection")
    INI_ParseFile(parser, configFilePath)
    INI_DestroyParser(parser)

    g_maxBotCount = ArraySize(g_botNamesArray)
    g_totalSlots = get_maxplayers()
    g_requestedBotCount = min(g_requestedBotCount, g_maxBotCount)
}

public plugin_cfg() set_task(3.0, "BotConnectionTask", .flags = "b")

public BotConnectionTask() 
{
    if(g_requestedBotCount > g_maxBotCount)
        g_requestedBotCount = g_maxBotCount

    if(g_currentBotCount >= g_requestedBotCount) return

    new reason[128], randomIndex
    for(new i = g_currentBotCount, botEntity, botName[32]; i < g_requestedBotCount; ++i) 
    {
        if(!CanAddBot()) break

        do {
            randomIndex = random_num(0, g_maxBotCount - 1)
            ArrayGetString(g_botNamesArray, randomIndex, botName, charsmax(botName))
        } while (ArrayFindString(g_connectedBotNamesArray, botName) != -1)

        botEntity = engfunc(EngFunc_CreateFakeClient, botName)
        if(!botEntity || !pev_valid(botEntity)) break

        engfunc(EngFunc_FreeEntPrivateData, botEntity)
        dllfunc(MetaFunc_CallGameEntity, "player", botEntity)

        set_user_info(botEntity, "model", "gordon")
        set_user_info(botEntity, "*bot", "1")
        set_pev(botEntity, pev_spawnflags, pev(botEntity, pev_spawnflags) | FL_FAKECLIENT)
        set_pev(botEntity, pev_flags, pev(botEntity, pev_flags) | FL_FAKECLIENT)

        dllfunc(DLLFunc_ClientConnect, botEntity, "bot", "127.0.0.1", reason)
        if(!is_user_connected(botEntity)) break

        dllfunc(DLLFunc_ClientPutInServer, botEntity)
        if(pev_valid(botEntity) != 2) break

        ArrayPushCell(g_botIdsArray, botEntity)
        ArrayPushString(g_connectedBotNamesArray, botName)

        RequestFrame("HandleBotNameAndTeam", botEntity)
    }

    g_currentBotCount = ArraySize(g_botIdsArray)
}

public HandleBotNameAndTeam(entity) 
{
    rh_update_user_info(entity)
    rg_set_user_team(entity, TEAM_UNASSIGNED)
}

public client_connect(playerId) 
{
    if(is_user_bot(playerId)) return

    if(!CanAddBot() && g_currentBotCount > 0) 
    {
        new botId = ArrayGetCell(g_botIdsArray, --g_currentBotCount)
        ArrayDeleteItem(g_botIdsArray, g_currentBotCount)
        ArrayDeleteItem(g_connectedBotNamesArray, g_currentBotCount)
        server_cmd("kick #%i", get_user_userid(botId))
    }
}

public client_disconnected(playerId) 
{
    if(!is_user_bot(playerId)) return

    new botIndex = ArrayFindValue(g_botIdsArray, playerId)
    if(botIndex == -1) return

    g_currentBotCount--
    ArrayDeleteItem(g_botIdsArray, botIndex)
    ArrayDeleteItem(g_connectedBotNamesArray, botIndex)
}

public CreateDefaultConfigFile(const configFilePath[]) 
{
    if(file_exists(configFilePath)) return

    write_file(configFilePath, "[SETTINGS]")
    write_file(configFilePath, "; Cate sloturi libere sa fie")
    write_file(configFilePath, "empty_slot = 2")
    write_file(configFilePath, "")
    write_file(configFilePath, "[BOT_NAMES]")
    write_file(configFilePath, "^"bot name 1^"")
    write_file(configFilePath, "^"bot name 2^"")
    write_file(configFilePath, "")
    write_file(configFilePath, "")
    write_file(configFilePath, "[BOT_COUNT]")
    write_file(configFilePath, "bot_count = 3")
}

public bool:OnNewSection(INIParser:parser, const section[], bool:invalidTokens, bool:closeBracket, bool:extraTokens, curtok, any:data) 
{
    if(!closeBracket) set_fail_state("[KIDD SPEC BOTS] Check the correctness of section [%s]", section)

    if(strcmp(section, "SETTINGS") == 0) 
    {
        g_currentFileSection = SECTION_SETTINGS
        return true
    }

    if(strcmp(section, "BOT_NAMES") == 0) 
    {
        g_currentFileSection = SECTION_BOT_NAMES
        return true
    }

    if(strcmp(section, "BOT_COUNT") == 0) 
    {
        g_currentFileSection = SECTION_BOT_COUNT
        return true
    }

    return false
}

public bool:OnKeyValue(INIParser:parser, const key[], const value[]) 
{
    switch(g_currentFileSection) 
    {
        case SECTION_NONE: return false
        case SECTION_SETTINGS: if(key[0] == 'e') g_reservedSlots = str_to_num(value)
        case SECTION_BOT_NAMES:
        {
            if(key[0] == '"') 
            {
                static botName[32]
                parse(key, botName, charsmax(botName))
                ArrayPushString(g_botNamesArray, botName)
            }
        }
        case SECTION_BOT_COUNT: if(key[0] == 'b') g_requestedBotCount = str_to_num(value)
    }

    return true
}

stock bool:CanAddBot() 
{
    new playerArray[32], playerCount
    get_players(playerArray, playerCount, "c")
    return (g_totalSlots - playerCount) > g_reservedSlots
}