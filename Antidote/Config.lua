-- Antidote - Config: what follows a change of settings; starts the commands and the options

local ADDON, ns = ...
local L = ns.L

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
-- Rescan and repaint after a setting changed.
local function Refresh()
    if ns.RebuildRoster then ns:RebuildRoster() end
    if ns.MarkDirty then ns:MarkDirty() end
    if ns.RefreshConfigIfShown then ns:RefreshConfigIfShown() end
end

-- After a change to a setting the raid rules share (Sync.lua).
local function RulesChanged()
    Refresh()
    if ns.OnLocalRulesChanged then ns:OnLocalRulesChanged() end
end
ns.RulesChanged = RulesChanged -- Commands.lua, OptionsTabs.lua

-- For other files: rules = true when a shared setting changed.
function ns:OnSettingsChanged(rules)
    if rules then RulesChanged() else Refresh() end
end

-- After the whole settings table changed (copy, reset).
function ns:ApplyAllSettings()
    if ns.IgnoreListChanged then ns:IgnoreListChanged() end
    ns:DetectSpells()
    ns:ApplySpellsToButtons()
    if ns.LayoutGrid then ns:LayoutGrid() end
    if ns.LayoutSpot then ns:LayoutSpot() end
    if ns.UpdateMinimap then ns:UpdateMinimap() end
    RulesChanged()
end

-- /anti profile <name>
function ns:SetProfile(name)
    if not (ns.PROFILES[name] or name == "custom") then return false end
    ns.db.profile = name
    ns.Print(L.PROFILE_SET, L["PROFILE_" .. name])
    RulesChanged()
    return true
end

-- Slash commands and the AddOns entry.
function ns:InitConfig()
    SLASH_ANTIDOTE1 = "/anti"
    SLASH_ANTIDOTE2 = "/antidote"
    SlashCmdList.ANTIDOTE = ns.SlashHandler -- Commands.lua
    pcall(ns.RegisterSettingsCategory) -- Options.lua
end
