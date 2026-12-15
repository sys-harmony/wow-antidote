-- luacheck configuration (https://luacheck.readthedocs.io).
-- WoW: Forever runs Lua 5.1 (in game: /run print(_VERSION)).
std = "lua51"
max_line_length = false
-- Event handlers and callbacks receive arguments they do not always need.
unused_args = false

include_files = { "Antidote/**/*.lua", "tools/**/*.lua" }

ignore = {
    "211/ADDON", -- local ADDON, ns = ...: not every file needs the addon name
    "542",       -- empty if branches, kept on purpose to document a case
}

-- Globals the addon defines: saved variables, slash commands, key bindings,
-- XML mixins and functions named in the TOC.
globals = {
    "Antidote", "Antidote_ToggleGrid", "AntidoteCharDB", "AntidoteDB", "BINDING_HEADER_ANTIDOTE",
    "BINDING_NAME_ANTIDOTE_TOGGLE", "SLASH_ANTIDOTE1", "SLASH_ANTIDOTE2", "SlashCmdList",
}

-- The WoW API the addon reads. A name missing here is either new API to add,
-- or a typo.
read_globals = {
    "ButtonFrameTemplate_HideAttic", "ButtonFrameTemplate_HideButtonBar",
    "ButtonFrameTemplate_HidePortrait", "C_AddOnProfiler", "C_AddOns", "C_ChatInfo", "C_CurveUtil",
    "C_RestrictedActions", "C_Secrets", "C_Spell", "C_SpellBook", "C_Timer", "C_UI", "C_UnitAuras",
    "ChatFontNormal", "CLASS_ICON_TCOORDS", "CONTAINER_OFFSET_X", "CONTAINER_OFFSET_Y", "CopyTable",
    "CreateColor", "CreateFrame", "CreateMacro", "date", "EditMacro", "Enum",
    "GameTooltip_SetDefaultAnchor", "GameTooltipText", "GetAddOnMetadata", "GetBindingKey",
    "GetBindingText", "GetClassAtlas", "GetCurrentBindingSet", "GetCursorPosition", "geterrorhandler",
    "GetInstanceInfo", "GetLocale", "GetMacroIndexByName", "GetNumGroupMembers",
    "GetNumSubgroupMembers", "GetPartyAssignment", "GetPhysicalScreenSize", "GetRaidRosterInfo",
    "GetRealmName", "GetRealZoneText", "GetTime", "HideUIPanel", "InCombatLockdown", "IsAddOnLoaded",
    "IsAltKeyDown", "IsControlKeyDown", "IsEncounterInProgress", "IsInGroup", "IsInRaid", "IsPlayerSpell", "IsShiftKeyDown",
    "issecrettable", "issecretvalue", "KeyBindingFrame", "KeyBindingFrame_LoadUI",
    "LE_PARTY_CATEGORY_HOME", "LE_PARTY_CATEGORY_INSTANCE", "LoadAddOn", "LOCALIZED_CLASS_NAMES_MALE",
    "Minimap", "PanelTemplates_SetNumTabs", "PanelTemplates_SetTab", "PixelUtil", "PlaySound",
    "PlaySoundFile", "RAID_CLASS_COLORS", "RegisterStateDriver", "ReloadUI", "SaveBindings", "SecureHandlerSetFrameRef",
    "SecureHandlerWrapScript", "SetBindingClick", "Settings", "SettingsPanel", "ShowUIPanel",
    "SOUNDKIT", "SPELL_FAILED_LINE_OF_SIGHT", "time", "UIParent", "UISpecialFrames", "UnitCanAssist", "UnregisterStateDriver",
    "UnitCanAttack", "UnitCastingInfo", "UnitChannelInfo", "UnitClass", "UnitClassBase", "UnitExists", "UnitGroupRolesAssigned", "UnitGUID",
    "UnitIsCharmed", "UnitIsConnected", "UnitIsDeadOrGhost", "UnitIsGroupAssistant",
    "UnitIsGroupLeader", "UnitIsPlayer", "UnitIsPVP", "UnitIsUnit", "UnitName", "UnitPlayerOrPetInParty", "UnitPlayerOrPetInRaid", "UNKNOWNOBJECT", "wipe",
}
