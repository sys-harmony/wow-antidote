-- Antidote - Commands: /anti and its subcommands, and /anti status

local ADDON, ns = ...
local L = ns.L
local RulesChanged = ns.RulesChanged -- Config.lua

local function OnOff(arg, current)
    if arg == "on" or arg == "1" or arg == "true" then return true end
    if arg == "off" or arg == "0" or arg == "false" then return false end
    return not current
end

------------------------------------------------------------------------
-- Name lists
------------------------------------------------------------------------
-- Lists hold full names ("first surname", lowercased). A typed first name alone
-- means the group member who has it; with none or several, the full name is
-- asked for (it would match nobody). `list`: entries to search too (removal of
-- someone who left the group).
local function ListName(rest, list)
    if not rest or rest == "" then
        local key = ns.NameKey(ns:TargetName())
        if not key then ns.Print(L.NEED_NAME) end
        return key
    end
    local key = ns.NameKey(rest)
    if not key then ns.Print(L.NEED_NAME) return nil end
    if key:find(" ", 1, true) then return key end
    local found
    local function Consider(full)
        if full == key or full:sub(1, #key + 1) == key .. " " then
            if found and found ~= full then found = false end
            if found == nil then found = full end
        end
    end
    for _, info in ipairs(ns.roster) do
        if info.key then Consider(info.key) end
    end
    for k, v in pairs(list or {}) do Consider(type(k) == "number" and v or k) end
    if found == false then ns.Print(L.NAME_AMBIGUOUS, rest) return nil end
    if not found then ns.Print(L.NAME_FULL, rest) return nil end
    return found
end

-- /anti prio add|del|list|clear [name] (default: your target)
local function HandlePrio(sub, rest)
    local list = ns.db.priorityNames
    if sub == "add" then
        local key = ListName(rest); if not key then return end
        for i = #list, 1, -1 do if list[i] == key then table.remove(list, i) end end
        list[#list + 1] = key
        ns.Print(L.PRIO_ADDED, key, #list)
    elseif sub == "del" or sub == "remove" then
        local key = ListName(rest, list); if not key then return end
        for i = #list, 1, -1 do if list[i] == key then table.remove(list, i) end end
        ns.Print(L.PRIO_REMOVED, key)
    elseif sub == "clear" then
        wipe(list)
    else
        ns.Print(#list > 0 and table.concat(list, ", ") or L.LIST_EMPTY)
        return -- only listed: nothing to share again
    end
    ns.Print(#list > 0 and table.concat(list, ", ") or L.LIST_EMPTY)
    RulesChanged()
end

-- /anti skip|tank add|del|list|clear [name]
local function HandleSet(set, sub, rest, addedMsg, removedMsg)
    if sub == "add" then
        local key = ListName(rest); if not key then return end
        set[key] = true
        ns.Print(addedMsg, key)
    elseif sub == "del" or sub == "remove" then
        local key = ListName(rest, set); if not key then return end
        set[key] = nil
        ns.Print(removedMsg, key)
    elseif sub == "clear" then
        wipe(set)
    end
    local names = {}
    for k in pairs(set) do names[#names + 1] = k end
    table.sort(names)
    ns.Print(#names > 0 and table.concat(names, ", ") or L.LIST_EMPTY)
    -- showing the list is no change
    if sub == "add" or sub == "del" or sub == "remove" or sub == "clear" then RulesChanged() end
end

------------------------------------------------------------------------
-- Status
------------------------------------------------------------------------
-- Antidote's CPU time from the game's addon profiler, read only on /anti status.
local function PrintCPU()
    local P = C_AddOnProfiler
    local M = Enum and Enum.AddOnProfilerMetric
    if not (P and P.GetAddOnMetric and M) then return end
    if P.IsEnabled then
        local ok, on = pcall(P.IsEnabled)
        if ok and on == false then ns.Print(L.STATUS_CPU_OFF) return end
    end
    -- One profiler metric, 0 if unreadable.
    local function Get(metric)
        local ok, v = pcall(P.GetAddOnMetric, ADDON, metric)
        if ok and type(v) == "number" and not ns.issecret(v) then return v end
        return 0
    end
    ns.Print(L.STATUS_CPU, Get(M.RecentAverageTime), Get(M.EncounterAverageTime), Get(M.PeakTime))
end

-- /anti status
function ns:PrintStatus()
    local db = ns.db
    ns.Print(L.STATUS_HEADER .. " " .. tostring(ns.VERSION)) -- the version, for bug reports
    local cfg = ns.cfg
    ns.Print(L.STATUS_CLASS, tostring(ns.playerClass), L["PROFILE_" .. cfg.profile] or cfg.profile, cfg.filterMode)
    ns.Print(ns:SyncStatusText())
    ns.Print(ns:SpellsText())
    local nextName = ns.nextInfo and (ns.nextInfo.name or ns.nextInfo.unit) or L.NONE
    ns.Print(L.STATUS_ROSTER, #ns.roster, ns.curableCount or 0, nextName)
    ns.Print(L.STATUS_COMBAT, InCombatLockdown() and L.YES or L.NO, ns:PendingCount())
    ns.Print(L.STATUS_API, ns.auraApiOK and L.OK or L.MISSING, ns.curve and L.OK or L.MISSING, ns.ccFilterOK and L.OK or L.UNTESTED)
    PrintCPU()
    ns.Print(db.spot.enabled and L.SPOT_ON or L.SPOT_OFF)
    if ns.gridHidden then ns.Print(L.STATUS_BLOCK_HIDDEN, L["HIDDEN_" .. ns.gridHidden]) end
    ns.Print(ns:SoundStatusText())
    local visible, total, known = ns:IgnoreCombatCount()
    ns.Print(L.STATUS_IGNORE, total, known and L.STATUS_IGNORE_COMBAT:format(visible) or "")
    if ns.auraListHidden then ns.Print(ns.Engine:Ready() and L.STATUS_HIDDEN_ENGINE or L.STATUS_HIDDEN) end
    if ns.secretFight ~= nil then ns.Print(ns.secretFight and L.STATUS_SECRET_ON or L.STATUS_SECRET_OFF) end
    if db.debug then
        local fails = ns.FailsText()
        ns.Print(fails and L.STATUS_FAILS:format(fails) or L.STATUS_FAILS_NONE)
    end
    local engineOK = ns.Engine:Available()
    local _, engineSquares = ns.Engine:Status()
    if db.engine == false then
        ns.Print(L.STATUS_ENGINE_DISABLED)
    else
        ns.Print(engineOK and L.STATUS_ENGINE_ON:format(engineSquares) or L.STATUS_ENGINE_OFF)
    end
    for _, line in ipairs(ns:KnownStatusLines()) do ns.Print(line) end
    ns.Print(L.STATUS_SOUNDS:format(ns.Engine.soundSpells or 0, ns.Engine.soundPlayers or 0))
    ns.Print(L.STATUS_CHAR, ns.charKey or "?")
    local tanks = {}
    for _, info in ipairs(ns:KnownTanks()) do
        tanks[#tanks + 1] = (info.name or info.unit) .. " (" .. L["TANKSRC_" .. (info.tankSource or 3)] .. ")"
    end
    if #tanks > 0 then
        ns.Print(L.STATUS_TANKS, table.concat(tanks, ", "))
    else
        ns.Print(L.STATUS_TANKS_NONE)
    end
    local sh = ns.share or {}
    if not ns.cfg.share then
        ns.Print(L.STATUS_SHARE_OFF)
    elseif (sh.count or 0) > 1 and sh.rank then
        ns.Print(L.STATUS_SHARE, sh.rank, sh.count)
    else
        ns.Print(L.STATUS_SHARE_ALONE)
    end
    -- covered groups (Cover.lua)
    if not ns:CoverOn() then
        ns.Print(L.STATUS_COVER_OFF)
    else
        local parts = {}
        for _, c in ipairs(ns:CoverList()) do
            local who = c.name
            if c.types then
                local names = {}
                for _, ty in ipairs(c.types) do names[#names + 1] = L["TYPE_" .. ty] or ty end
                who = who .. ": " .. table.concat(names, ", ")
            end
            parts[#parts + 1] = L.STATUS_COVER_GROUP:format(c.group, who)
        end
        ns.Print(L.STATUS_COVER:format(#parts > 0 and table.concat(parts, ", ") or L.STATUS_COVER_NONE))
        if (ns.coverUnknownFight or 0) > 0 then ns.Print(L.STATUS_COVER_UNKNOWN:format(ns.coverUnknownFight)) end
    end
    ns.Print(L.BINDS_NOW, ns:GetBindingText(1), ns:GetBindingText(2), ns:GetBindingText(3))
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
-- Same limits as the option sliders: a typo like "/anti scale 0" must not break
-- the grid.
local GRID_RANGES = { size = { 12, 40 }, columns = { 1, 40 }, spacing = { 0, 10 }, scale = { 0.5, 2 } }

-- Number within range (whole: rounded).
local function Clamp(v, range, whole)
    v = math.min(range[2], math.max(range[1], v))
    if whole then v = math.floor(v + 0.5) end
    return v
end

-- /anti <command> ...
local function SlashHandler(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    local sub, rest2 = rest:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    local db = ns.db

    if cmd == "" or cmd == "config" or cmd == "options" then
        ns:ToggleConfig()
    elseif cmd == "help" then
        for _, line in ipairs(L.HELP) do ns.Print(line) end
    elseif cmd == "show" or cmd == "hide" then
        db.grid.shown = (cmd == "show")
        if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
        ns:LayoutGrid()
    elseif cmd == "lock" or cmd == "unlock" then
        ns:SetGridLocked(cmd == "lock")
    elseif cmd == "profile" then
        if not ns:SetProfile(sub) then ns.Print(table.concat(ns.PROFILE_ORDER, " / ")) end
    elseif cmd == "prio" then
        HandlePrio(sub, rest2)
    elseif cmd == "skip" then
        HandleSet(db.skipNames, sub, rest2, L.SKIP_ADDED, L.SKIP_REMOVED)
    elseif cmd == "tank" then
        HandleSet(db.tankNames, sub, rest2, L.TANK_ADDED, L.TANK_REMOVED)
    elseif cmd == "bind" or cmd == "bind2" or cmd == "bind3" then
        if rest == "" then
            ns.Print(L.BINDS_NOW, ns:GetBindingText(1), ns:GetBindingText(2), ns:GetBindingText(3))
        else
            ns:Bind(rest, (cmd == "bind2" and 2) or (cmd == "bind3" and 3) or 1)
        end
    elseif cmd == "macro" then
        ns:CreateAntidoteMacro(tonumber(sub) or 1)
    elseif cmd == "spells" then
        ns:DetectSpells()
        ns.Print(ns:SpellsText())
    elseif cmd == "spell1" or cmd == "spell2" or cmd == "spell" then
        if cmd == "spell" and sub == "reset" then
            wipe(ns.cdb.spellOverride)
            ns.Print(L.SPELL_RESET)
        elseif cmd ~= "spell" and rest ~= "" then
            local slot = (cmd == "spell1") and 1 or 2
            ns.cdb.spellOverride[slot] = rest
            ns.Print(L.SPELL_OVERRIDE, slot, rest)
        end
        ns:DetectSpells()
        ns:ApplySpellsToButtons()
        ns.Print(ns:SpellsText())
    elseif cmd == "pets" then
        db.includePets = OnOff(sub, db.includePets)
        RulesChanged()
    elseif cmd == "share" then
        db.share = OnOff(sub, db.share)
        ns.Print(db.share and L.SHARE_ON or L.SHARE_OFF)
        RulesChanged()
    elseif cmd == "cover" then
        db.cover = OnOff(sub, db.cover)
        ns.Print(db.cover and L.COVER_ON or L.COVER_OFF)
        RulesChanged()
    elseif cmd == "master" then
        if sub == "" then ns.Print(ns:SyncStatusText()) else ns:SetMaster(OnOff(sub, ns:IsMaster())) end
    elseif cmd == "sync" then
        if sub == "" then ns.Print(ns:SyncStatusText()) else ns:SetSyncFollow(OnOff(sub, db.syncFollow)) end
    elseif cmd == "debug" then
        ns:SetDebug(OnOff(sub, ns.db.debug))
    elseif cmd == "log" then
        ns:HandleLogCommand(sub)
    elseif cmd == "engine" then
        ns.Engine:SetEnabled(OnOff(sub, ns.db.engine ~= false))
    elseif cmd == "sound" then
        ns:HandleSoundCommand(sub, rest2)
    elseif cmd == "learned" or cmd == "known" then
        if sub == "share" then
            ns:SetLearnShare(OnOff(rest2:lower(), db.shareLearned ~= false))
        elseif sub == "export" then
            ns:ShowKnownExport(rest2:lower() == "all")
        else
            ns:PrintKnown()
        end
    elseif cmd == "names" then
        db.grid.showNames = OnOff(sub, db.grid.showNames)
        ns:UpdateGridVisuals()
    elseif cmd == "icons" then
        db.grid.debuffIcon = OnOff(sub, db.grid.debuffIcon)
        ns:UpdateGridVisuals(true)
    elseif cmd == "filter" then
        db.filterMode = (sub == "all") and "all" or "mine"
        RulesChanged()
    elseif cmd == "size" or cmd == "cols" or cmd == "scale" or cmd == "spacing" then
        local v = tonumber(sub)
        if v then
            local key = (cmd == "cols") and "columns" or cmd
            db.grid[key] = Clamp(v, GRID_RANGES[key], key ~= "scale")
            ns:LayoutGrid()
        end
    elseif cmd == "alpha" or cmd == "transparency" then
        local v = tonumber(sub)
        if v then
            db.grid.transparency = math.min(90, math.max(0, v)) / 100
            ns:UpdateGridVisuals(true)
            if ns.UpdateSpot then ns:UpdateSpot() end
        end
        ns.Print(L.TRANSPARENCY_NOW, math.floor((db.grid.transparency or 0) * 100 + 0.5))
    elseif cmd == "lang" or cmd == "language" or cmd == "langue" then
        ns:HandleLanguageCommand(sub)
    elseif cmd == "ignore" then
        ns:HandleIgnoreCommand(sub, rest2)
    elseif cmd == "minimap" then
        ns:SetMinimapShown(OnOff(sub, db.minimap.hide))
    elseif cmd == "copy" or cmd == "chars" then
        local list = ns:OtherCharacters()
        if cmd == "copy" and rest ~= "" then
            local want, found = ns.Lower(rest), nil
            for _, key in ipairs(list) do
                local low = ns.Lower(key)
                if low == want or low:sub(1, #want + 3) == want .. " - " then found = key break end
            end
            if found and ns:CopySettingsFrom(found) then
                ns.Print(L.COPY_DONE, found)
                ns:ApplyAllSettings()
            else
                ns.Print(L.COPY_UNKNOWN, rest)
            end
        else
            ns.Print(L.CHARS_LIST, ns.charKey or "?", #list > 0 and table.concat(list, ", ") or L.NONE)
        end
    elseif cmd == "button" then
        ns:SetSpotEnabled(OnOff(sub, db.spot.enabled))
    elseif cmd == "status" then
        ns:PrintStatus()
    elseif cmd == "reset" then
        ns:ResetDB()
        ns.Print(L.RESET_DONE)
        ns:ApplyAllSettings()
    else
        ns.Print(L.UNKNOWN_CMD)
    end
end
ns.SlashHandler = SlashHandler -- registered by Config.lua
