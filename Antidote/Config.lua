-- Antidote - Config.lua
-- Slash commands, the options window (four tabs) and the Esc > Options > AddOns entry.

local ADDON, ns = ...
local L = ns.L

local WHITE = "Interface\\Buttons\\WHITE8X8"
local frame
local widgets = {}

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function OnOff(arg, current)
    if arg == "on" or arg == "1" or arg == "true" then return true end
    if arg == "off" or arg == "0" or arg == "false" then return false end
    return not current
end

-- Rescan and repaint after a setting changed.
local function Refresh()
    if ns.RebuildRoster then ns:RebuildRoster() end
    if ns.MarkDirty then ns:MarkDirty() end
    if frame and frame:IsShown() then ns:RefreshConfig() end
end

-- After a change to a setting the raid rules share (Sync.lua).
local function RulesChanged()
    Refresh()
    if ns.OnLocalRulesChanged then ns:OnLocalRulesChanged() end
end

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

-- Refreshes the options window if it is open.
function ns:RefreshConfigIfShown()
    if frame and frame:IsShown() then ns:RefreshConfig() end
end

-- /anti profile <name>
function ns:SetProfile(name)
    if not (ns.PROFILES[name] or name == "custom") then return false end
    ns.db.profile = name
    ns.Print(L.PROFILE_SET, L["PROFILE_" .. name])
    RulesChanged()
    return true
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

-- Number of names in a set.
local function CountSet(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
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


------------------------------------------------------------------------
-- Options window: the game's standard frame with four tabs. Every label has a
-- fixed width and line count, so nothing overlaps.
------------------------------------------------------------------------
local W, H = 480, 528
local PAD = 12
local INNER = W - 15 - 2 * PAD -- inside the inset
local ROW = 22
local pages, tabs = {}, {}
local refreshers = {} -- run by ns:RefreshConfig()
local selectedTab = 1

-- Font string with a fixed width and line count.
local function Label(parent, text, font, width, lines)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    if width then fs:SetWidth(width) end
    if lines then
        if fs.SetMaxLines then fs:SetMaxLines(lines) end
        fs:SetWordWrap(lines > 1)
    end
    fs:SetText(text or "")
    return fs
end

-- Standard button.
-- Opens the game's key bindings page (Antidote's keys: AddOns > Antidote), out of
-- combat; this window closes so the game's one is in front.
function ns:OpenKeyBindings()
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:RunOOC("keybindings", function()
        if frame then frame:Hide() end
        local opened = false
        if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
            local ok, err = pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
            if not ok then ns.Fail("Settings.OpenToCategory", err) end
            opened = ok
        end
        if not opened and KeyBindingFrame_LoadUI then
            local ok, err = pcall(function()
                KeyBindingFrame_LoadUI()
                ShowUIPanel(KeyBindingFrame)
            end)
            if not ok then ns.Fail("KeyBindingFrame", err) end
            opened = ok
        end
        if not opened then ns.Print(L.CFG_KEYS_HELP) end
    end)
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Small < / > button.
local function ArrowButton(parent, up, onClick)
    local b = Button(parent, up and "^" or "v", 22, onClick)
    b:SetHeight(18)
    return b
end

-- Button that asks first: "Sure?", then a second click within 4 s acts.
local function ConfirmButton(parent, text, width, action)
    local b
    b = Button(parent, text, width, function()
        if b.armed then
            b.armed = nil
            b:SetText(text)
            action()
        else
            b.armed = true
            b:SetText(L.CFG_SURE)
            C_Timer.After(4, function()
                if b.armed then b.armed = nil b:SetText(text) end
            end)
        end
    end)
    return b
end

-- Checkbox bound to a getter and a setter.
local function Checkbox(parent, text, get, set, width)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local fs = Label(cb, text, "GameFontHighlightSmall", (width or INNER) - 26, 1)
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.label = fs
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        ns:RefreshConfig()
    end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(get() and true or false) end
    return cb
end

-- Slider: label  [<] ====o==== [>]  value
local function Slider(parent, text, minV, maxV, step, get, set, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(INNER, 24)
    local label = Label(f, text, "GameFontHighlightSmall", 128, 1)
    label:SetPoint("LEFT", f, "LEFT", 0, 0)
    local s = CreateFrame("Slider", nil, f)
    -- Value on the slider's steps, within range.
    local function Snap(v)
        v = math.floor((v - minV) / step + 0.5) * step + minV
        return math.min(maxV, math.max(minV, v))
    end
    -- Sets the value (and the setting) if it changed.
    local function Apply(v)
        v = Snap(v)
        if v ~= f.value then
            f.value = v
            set(v)
        end
        f.updating = true
        s:SetValue(v)
        f.updating = false
        f.valueText:SetText(fmt and fmt(v) or tostring(v))
    end
    local minus = Button(f, "<", 22, function() Apply((f.value or get()) - step) end)
    minus:SetPoint("LEFT", f, "LEFT", 132, 0)
    if s.SetOrientation then s:SetOrientation("HORIZONTAL") end
    s:EnableMouse(true)
    s:SetSize(170, 16)
    if s.SetHitRectInsets then s:SetHitRectInsets(0, 0, -4, -4) end
    s:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE)
    track:SetVertexColor(0.3, 0.3, 0.3, 1)
    track:SetPoint("LEFT", s, "LEFT", 0, 0)
    track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    track:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 0.82, 0, 1)
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    local plus = Button(f, ">", 22, function() Apply((f.value or get()) + step) end)
    plus:SetPoint("LEFT", s, "RIGHT", 6, 0)
    f.valueText = Label(f, "", "GameFontHighlightSmall", 46, 1)
    f.valueText:SetPoint("LEFT", plus, "RIGHT", 6, 0)
    s:SetScript("OnValueChanged", function(_, v)
        if not f.updating then Apply(v) end
    end)
    f.slider, f.minus, f.plus, f.Apply = s, minus, plus, Apply
    refreshers[#refreshers + 1] = function()
        f.value = Snap(get())
        f.updating = true
        s:SetValue(f.value)
        f.updating = false
        f.valueText:SetText(fmt and fmt(f.value) or tostring(f.value))
    end
    return f
end

-- Vertical stacking inside a tab page.
local function Put(page, widget, height, x)
    widget:SetPoint("TOPLEFT", page, "TOPLEFT", x or 0, page.y)
    page.y = page.y - height
end

-- Section title.
local function Header(page, text, gap)
    page.y = page.y - (gap or 6)
    local h = Label(page, text, "GameFontNormal", INNER, 1)
    Put(page, h, 18)
    return h
end

-- Paragraph of help text.
local function Text(page, text, lines, font)
    local fs = Label(page, text, font or "GameFontHighlightSmall", INNER, lines or 1)
    fs:SetHeight(13 * (lines or 1))
    Put(page, fs, 13 * (lines or 1) + 3)
    return fs
end

------------------------------------------------------------------------
-- Tab 1: priorities
------------------------------------------------------------------------
local function MoveCategory(index, delta)
    local list = ns.db.customOrder
    local j = index + delta
    if j < 1 or j > #list then return end
    list[index], list[j] = list[j], list[index]
    RulesChanged()
end

-- Profile, order, sharing, pets, filter, lists.
local function BuildPriorities(page)
    local db = ns.db
    Header(page, L.CFG_PROFILE, 0)
    local buttons = {}
    local bw = math.floor((INNER - 3 * 4) / 4)
    for i, key in ipairs(ns.PROFILE_ORDER) do
        local b = Button(page, L["PROFILE_" .. key .. "_BTN"], bw, function() ns:SetProfile(key) end)
        b:SetPoint("TOPLEFT", page, "TOPLEFT", (i - 1) * (bw + 4), page.y)
        b.key = key
        buttons[i] = b
    end
    page.y = page.y - 26
    local desc = Text(page, "", 3)
    page.y = page.y - 2

    Header(page, L.CFG_ORDER)
    local resetOrder = Button(page, L.CFG_RESET_ORDER, 120, function()
        ns.db.customOrder = CopyTable(ns.DEFAULT_CUSTOM)
        RulesChanged()
    end)
    resetOrder:SetHeight(20)
    resetOrder:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y + 21)
    local rows = {}
    for i = 1, #ns.DEFAULT_CUSTOM do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(INNER, 18)
        row.text = Label(row, "", "GameFontHighlightSmall", INNER - 60, 1)
        row.text:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.up = ArrowButton(row, true, function() MoveCategory(i, -1) end)
        row.up:SetPoint("RIGHT", row, "RIGHT", -24, 0)
        row.down = ArrowButton(row, false, function() MoveCategory(i, 1) end)
        row.down:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        Put(page, row, 18)
        rows[i] = row
    end
    page.y = page.y - 4
    Header(page, L.CFG_RULES_OPTIONS)
    Put(page, Checkbox(page, L.CFG_PLAYERFIRST, function() return db.playerFirst end, function(v) db.playerFirst = v; RulesChanged() end), ROW)
    Put(page, Checkbox(page, L.CFG_PETS, function() return db.includePets end, function(v) db.includePets = v; RulesChanged() end), ROW)
    Put(page, Checkbox(page, L.CFG_SHARE, function() return db.share end, function(v) db.share = v; RulesChanged() end), ROW)
    Put(page, Checkbox(page, L.CFG_COVER, function() return db.cover end, function(v) db.cover = v; RulesChanged() end), ROW)
    page.y = page.y - 4
    local lists = Text(page, "", 1)
    Text(page, L.CFG_LISTS_HELP, 2, "GameFontDisableSmall")

    refreshers[#refreshers + 1] = function()
        local db2 = ns.db
        for _, b in ipairs(buttons) do
            if b.key == db2.profile then b:LockHighlight() else b:UnlockHighlight() end
        end
        desc:SetText(L.PROFILE_LINE:format(L["PROFILE_" .. db2.profile], L["PROFILE_" .. db2.profile .. "_DESC"]))
        local list = (db2.profile == "custom") and db2.customOrder or (ns.PROFILES[db2.profile] or ns.PROFILES.smart)
        local editable = (db2.profile == "custom")
        for i, row in ipairs(rows) do
            local key = list[i]
            if key then
                row.text:SetText(i .. ". " .. ns:TierLabel(key))
                row:Show()
                row.up:SetShown(editable)
                row.down:SetShown(editable)
                row.up:SetEnabled(i > 1)
                row.down:SetEnabled(i < #list)
            else
                row:Hide()
            end
        end
        resetOrder:SetShown(editable)
        lists:SetText(L.CFG_LISTS:format(#db2.priorityNames, CountSet(db2.skipNames), CountSet(db2.tankNames)))
    end
    widgets.profileButtons, widgets.orderRows, widgets.profileDesc = buttons, rows, desc
end

------------------------------------------------------------------------
-- Tab 2: ignored debuffs
------------------------------------------------------------------------
local IGNORE_ROWS = 13

-- Class icon button (ignored debuffs per class).
local function ClassIcon(parent, class)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local atlas = GetClassAtlas and GetClassAtlas(class:lower())
    if atlas and icon.SetAtlas then
        icon:SetAtlas(atlas)
    else
        icon:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if c then icon:SetTexCoord(c[1], c[2], c[3], c[4]) end
    end
    b.icon = icon
    b.class = class
    return b
end

-- Ignored debuffs: list, classes, add and reset.
local function BuildIgnore(page)
    local state = { offset = 0, selected = nil }
    Header(page, L.CFG_IGNORE_TITLE, 0)
    local note = Text(page, "", 3, "GameFontDisableSmall")
    local rulesNote = Text(page, "", 1)
    rulesNote:SetTextColor(1, 0.82, 0.1)

    local rows = {}
    for i = 1, IGNORE_ROWS do
        local r = CreateFrame("Button", nil, page)
        r:SetSize(INNER, 17)
        local sel = r:CreateTexture(nil, "BACKGROUND")
        sel:SetAllPoints()
        sel:SetTexture(WHITE)
        sel:SetVertexColor(1, 0.82, 0, 0.18)
        sel:Hide()
        r.sel = sel
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(WHITE)
        hl:SetVertexColor(1, 1, 1, 0.08)
        r.name = Label(r, "", "GameFontHighlightSmall", 190, 1)
        r.name:SetPoint("LEFT", r, "LEFT", 4, 0)
        r.who = Label(r, "", "GameFontDisableSmall", INNER - 204, 1)
        r.who:SetPoint("LEFT", r, "LEFT", 200, 0)
        r:SetScript("OnClick", function(self)
            state.selected = self.entry
            ns:RefreshConfig()
        end)
        Put(page, r, 17)
        rows[i] = r
    end
    local prevPage = Button(page, "<", 22, function()
        state.offset = math.max(0, state.offset - IGNORE_ROWS)
        ns:RefreshConfig()
    end)
    local nextPage = Button(page, ">", 22, function()
        state.offset = state.offset + IGNORE_ROWS
        ns:RefreshConfig()
    end)
    local pageText = Label(page, "", "GameFontHighlightSmall", 50, 1)
    nextPage:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y - 2)
    pageText:SetPoint("RIGHT", nextPage, "LEFT", -4, 0)
    pageText:SetJustifyH("CENTER")
    prevPage:SetPoint("RIGHT", pageText, "LEFT", -4, 0)
    page.y = page.y - 28

    -- the selected entry: who it is ignored for
    local selName = Label(page, "", "GameFontNormalSmall", INNER, 1)
    Put(page, selName, 16)
    local everyone = Button(page, L.IGNORE_EVERYONE, 90, function()
        if state.selected then ns:IgnoreSetAll(state.selected) end
    end)
    everyone:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    local icons = {}
    for i, class in ipairs(ns.IGNORE_CLASSES) do
        local b = ClassIcon(page, class)
        b:SetPoint("TOPLEFT", page, "TOPLEFT", 96 + (i - 1) * 25, page.y)
        b:SetScript("OnClick", function(self)
            if state.selected then ns:IgnoreToggleClass(state.selected, self.class) end
        end)
        icons[i] = b
    end
    local remove = Button(page, L.IGNORE_REMOVE, 90, function()
        if state.selected then
            ns:IgnoreRemoveEntry(state.selected)
            state.selected = nil
            ns:RefreshConfig()
        end
    end)
    remove:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y)
    page.y = page.y - 26
    local selWho = Label(page, "", "GameFontDisableSmall", INNER, 1)
    Put(page, selWho, 18)

    -- add / reset
    local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    box:SetSize(190, 20)
    box:SetAutoFocus(false)
    if box.SetMaxLetters then box:SetMaxLetters(40) end
    box:SetPoint("TOPLEFT", page, "TOPLEFT", 6, page.y - 2)
    -- Adds the typed name or spell ID.
    local function Add()
        local e, msg = ns:IgnoreAdd(box:GetText() or "")
        if msg then ns.Print(msg) end
        if e then
            state.selected = e
            box:SetText("")
            box:ClearFocus()
        end
        ns:RefreshConfig()
    end
    box:SetScript("OnEnterPressed", Add)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local add = Button(page, L.IGNORE_ADD, 80, Add)
    add:SetPoint("LEFT", box, "RIGHT", 8, 0)
    local reset = ConfirmButton(page, L.IGNORE_DEFAULTS, 150, function()
        ns:IgnoreReset()
        state.selected, state.offset = nil, 0
        ns:RefreshConfig()
    end)
    reset:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y)
    page.y = page.y - 26
    Text(page, L.CFG_IGNORE_ADD_HELP, 2, "GameFontDisableSmall")

    refreshers[#refreshers + 1] = function()
        local own = ns.db.ignoreList or {}
        local visible, total, known = ns:IgnoreCombatCount()
        note:SetText(L.CFG_IGNORE_NOTE .. (known and (" " .. L.IGNORE_COMBAT_COUNT:format(visible, total)) or ""))
        local following = ns.syncRules and ns.syncRules.ignoreList
        rulesNote:SetText(following and L.CFG_IGNORE_RULES:format(ns:RaidRulesSource() or "?") or "")
        -- the window edits your own list (never the raid rules)
        local found = false
        for _, e in ipairs(own) do if e == state.selected then found = true end end
        if not found then state.selected = nil end
        if state.offset >= #own then state.offset = math.max(0, math.floor((#own - 1) / IGNORE_ROWS) * IGNORE_ROWS) end
        for i, r in ipairs(rows) do
            local e = own[state.offset + i]
            r.entry = e
            if e then
                r.name:SetText(ns:IgnoreEntryName(e))
                r.who:SetText(ns:IgnoreEntryWho(e))
                r.sel:SetShown(e == state.selected)
                r:Show()
            else
                r:Hide()
            end
        end
        local pagesN = math.max(1, math.ceil(#own / IGNORE_ROWS))
        local cur = math.floor(state.offset / IGNORE_ROWS) + 1
        pageText:SetText(cur .. "/" .. pagesN)
        prevPage:SetEnabled(cur > 1)
        nextPage:SetEnabled(cur < pagesN)
        local e = state.selected
        selName:SetText(e and L.IGNORE_SELECTED:format(ns:IgnoreEntryName(e)) or L.IGNORE_PICK)
        selWho:SetText(e and ns:IgnoreEntryWho(e) or "")
        everyone:SetEnabled(e ~= nil)
        remove:SetEnabled(e ~= nil)
        if e and e.all then everyone:LockHighlight() else everyone:UnlockHighlight() end
        for _, b in ipairs(icons) do
            local on = e and (e.all or (e.classes and e.classes[b.class])) or false
            if b.icon.SetDesaturated then b.icon:SetDesaturated(not on) end
            b.icon:SetAlpha((e and on) and 1 or 0.35)
            b:SetEnabled(e ~= nil)
        end
    end
    widgets.ignore = { rows = rows, state = state, box = box, add = add, icons = icons, everyone = everyone, remove = remove, reset = reset }
end

------------------------------------------------------------------------
-- Tab 3: display
------------------------------------------------------------------------
local function BuildDisplay(page)
    local db = ns.db
    Header(page, L.CFG_GRID, 0)
    local half = math.floor(INNER / 2)
    -- Two widgets on one row.
    local function Two(a, b)
        a:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
        b:SetPoint("TOPLEFT", page, "TOPLEFT", half, page.y)
        page.y = page.y - ROW
    end
    Two(Checkbox(page, L.CFG_SHOWGRID, function() return db.grid.shown end, function(v) db.grid.shown = v; ns:LayoutGrid() end, half),
        Checkbox(page, L.CFG_LOCK, function() return db.grid.locked end, function(v) ns:SetGridLocked(v) end, half))
    Two(Checkbox(page, L.CFG_NAMES, function() return db.grid.showNames end, function(v) db.grid.showNames = v; ns:UpdateGridVisuals() end, half),
        Checkbox(page, L.CFG_HIDESOLO, function() return db.grid.hideSolo end, function(v) db.grid.hideSolo = v; ns:LayoutGrid() end, half))
    local icons = Checkbox(page, L.CFG_ICONS, function() return db.grid.debuffIcon end,
        function(v) db.grid.debuffIcon = v; ns:UpdateGridVisuals(true) end)
    icons:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    page.y = page.y - ROW - 4
    Put(page, Slider(page, L.CFG_SIZE, 12, 40, 1, function() return db.grid.size or 20 end,
        function(v) db.grid.size = v; ns:LayoutGrid() end), 26)
    Put(page, Slider(page, L.CFG_COLUMNS, 1, 40, 1, function() return db.grid.columns or 8 end,
        function(v) db.grid.columns = v; ns:LayoutGrid() end), 26)
    Put(page, Slider(page, L.CFG_SPACING, 0, 10, 1, function() return db.grid.spacing or 2 end,
        function(v) db.grid.spacing = v; ns:LayoutGrid() end), 26)
    Put(page, Slider(page, L.CFG_TRANSPARENCY, 0, 90, 5, function() return math.floor((db.grid.transparency or 0.45) * 100 + 0.5) end,
        function(v)
            db.grid.transparency = v / 100
            ns:UpdateGridVisuals(true)
            if ns.UpdateSpot then ns:UpdateSpot() end
        end,
        function(v) return v .. " %" end), 26)
    Text(page, L.CFG_GRID_HINT, 2, "GameFontDisableSmall")

    Header(page, L.CFG_SPOT_HEADER)
    local spot = Checkbox(page, L.CFG_SPOT, function() return db.spot.enabled end, function(v) ns:SetSpotEnabled(v) end)
    spot:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    page.y = page.y - ROW - 2
    Text(page, L.CFG_MOVE_HINT, 1, "GameFontDisableSmall")

    Header(page, L.CFG_SOUND_HEADER)
    local snd = Checkbox(page, L.CFG_SOUND_LABEL, function() return db.sound end, function(v) db.sound = v end, 120)
    snd:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    local prev = Button(page, "<", 22, function() ns:CycleSound(-1) end)
    prev:SetPoint("TOPLEFT", page, "TOPLEFT", 132, page.y) -- the sliders' "<" column
    local sname = Label(page, "", "GameFontHighlightSmall", 150, 1)
    sname:SetJustifyH("CENTER")
    sname:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    local nxt = Button(page, ">", 22, function() ns:CycleSound(1) end)
    nxt:SetPoint("LEFT", sname, "RIGHT", 4, 0)
    local play = Button(page, L.CFG_SOUND_PLAY, 90, function() ns:PlayAlert() end)
    play:SetPoint("LEFT", nxt, "RIGHT", 8, 0)
    page.y = page.y - ROW - 2
    local soundDesc = Text(page, "", 1, "GameFontDisableSmall")

    Header(page, L.CFG_MINIMAP_HEADER)
    Put(page, Checkbox(page, L.CFG_MINIMAP, function() return not db.minimap.hide end,
        function(v) db.minimap.hide = not v; if ns.UpdateMinimap then ns:UpdateMinimap() end end), ROW)

    -- Language: a way back to English (or another) for a lost player
    Header(page, L.CFG_LANG_HEADER)
    -- Name of a language code ("auto" included).
    local function LangName(code)
        if code == "auto" then
            local game = ns.GameLocale()
            return L.CFG_LANG_AUTO:format(ns.LANGUAGE_NAMES[game] or game)
        end
        return ns.LANGUAGE_NAMES[code] or code
    end
    -- Arrows: previous/next language.
    local function CycleLang(delta)
        local list = { "auto" }
        for _, c in ipairs(ns:AvailableLanguages()) do list[#list + 1] = c end
        local at, cur = 1, ns:SavedLanguage()
        for i, c in ipairs(list) do if c == cur then at = i end end
        at = (at - 1 + delta) % #list + 1
        ns:SetLanguage(list[at])
    end
    local lprev = Button(page, "<", 22, function() CycleLang(-1) end)
    lprev:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    local lname = Label(page, "", "GameFontHighlightSmall", 210, 1)
    lname:SetJustifyH("CENTER")
    lname:SetPoint("LEFT", lprev, "RIGHT", 4, 0)
    local lnext = Button(page, ">", 22, function() CycleLang(1) end)
    lnext:SetPoint("LEFT", lname, "RIGHT", 4, 0)
    local reload = Button(page, L.CFG_LANG_RELOAD, 120, function() ns:ReloadInterface() end)
    reload:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y)
    page.y = page.y - ROW - 2
    Text(page, L.CFG_LANG_NOTE, 1, "GameFontDisableSmall")

    refreshers[#refreshers + 1] = function()
        lname:SetText(LangName(ns:SavedLanguage()))
        reload:SetEnabled(ns:WantedLanguage() ~= ns.activeLanguage)
        sname:SetText(ns:SoundName())
        soundDesc:SetText(ns:SoundIsFile() and ns:SoundDescription() or L.CFG_SOUND_HINT)
    end
    widgets.soundName, widgets.soundDesc = sname, soundDesc
    widgets.lang = { prev = lprev, name = lname, nxt = lnext, reload = reload }
end

------------------------------------------------------------------------
-- Tab 4: this character (settings, keys, spells, raid rules)
------------------------------------------------------------------------
local function BuildCharacter(page)
    local db = ns.db
    local chosen = nil
    Header(page, L.CFG_CHAR_HEADER, 0)
    local who = Text(page, "", 1)
    local copyLabel = Label(page, L.CFG_COPY_FROM, "GameFontHighlightSmall", 110, 1)
    copyLabel:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y - 5)
    -- Arrows: previous/next character to copy from.
    local function Cycle(delta)
        local list = ns:OtherCharacters()
        if #list == 0 then chosen = nil return end
        local at = 0
        for i, k in ipairs(list) do if k == chosen then at = i end end
        at = ((at - 1 + delta) % #list) + 1
        chosen = list[at]
        ns:RefreshConfig()
    end
    local prev = Button(page, "<", 22, function() Cycle(-1) end)
    prev:SetPoint("TOPLEFT", page, "TOPLEFT", 112, page.y)
    local cname = Label(page, "", "GameFontHighlightSmall", 170, 1)
    cname:SetJustifyH("CENTER")
    cname:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    local nxt = Button(page, ">", 22, function() Cycle(1) end)
    nxt:SetPoint("LEFT", cname, "RIGHT", 4, 0)
    local copy = ConfirmButton(page, L.CFG_COPY, 90, function()
        if chosen and ns:CopySettingsFrom(chosen) then
            ns.Print(L.COPY_DONE, chosen)
            ns:ApplyAllSettings()
        end
    end)
    copy:SetPoint("LEFT", nxt, "RIGHT", 8, 0)
    page.y = page.y - ROW - 4
    local reset = ConfirmButton(page, L.CFG_RESET_CHAR, 200, function()
        ns:ResetDB()
        ns.Print(L.RESET_DONE)
        ns:ApplyAllSettings()
    end)
    Put(page, reset, ROW + 2)
    Text(page, L.CFG_CHAR_HELP, 2, "GameFontDisableSmall")

    Header(page, L.CFG_KEYS)
    local keys = Text(page, "", 2)
    Text(page, L.CFG_KEYS_HELP, 2, "GameFontDisableSmall")
    Put(page, Button(page, L.CFG_OPEN_BINDINGS, 200, function() ns:OpenKeyBindings() end), ROW + 2)

    Header(page, L.CFG_SPELLS)
    local spells = Text(page, "", 1)
    local charm = Text(page, "", 1)
    local charmBox = Checkbox(page, L.CFG_CHARMANSWER, function() return db.charmAnswer ~= false end,
        function(v) db.charmAnswer = v; ns:ApplySpellsToButtons(); ns:MarkDirty() end)
    Put(page, charmBox, ROW)
    Put(page, Checkbox(page, L.CFG_ABOLISH, function() return db.preferAbolish end,
        function(v) db.preferAbolish = v; ns:DetectSpells(); ns:ApplySpellsToButtons() end), ROW)
    Put(page, Checkbox(page, L.CFG_ABOLISHWAIT, function() return db.abolishWait ~= false end,
        function(v) db.abolishWait = v; wipe(ns.abolishUntil); ns:MarkDirty() end), ROW)

    Header(page, L.CFG_RAID)
    local status = Text(page, "", 2)
    Put(page, Checkbox(page, L.CFG_MASTER, function() return ns:IsMaster() end, function(v) ns:SetMaster(v) end), ROW)
    Put(page, Checkbox(page, L.CFG_FOLLOW, function() return ns.db.syncFollow end, function(v) ns:SetSyncFollow(v) end), ROW)
    -- learned debuffs (Known.lua): shared with the group, exported for the author
    local learnShare = Checkbox(page, L.CFG_LEARN_SHARE, function() return ns.db.shareLearned ~= false end,
        function(v) ns:SetLearnShare(v) end, 300)
    learnShare:SetPoint("TOPLEFT", page, "TOPLEFT", 0, page.y)
    local export = Button(page, L.CFG_LEARN_EXPORT, 110, function() ns:ShowKnownExport(false) end)
    export:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, page.y)
    page.y = page.y - ROW - 2

    refreshers[#refreshers + 1] = function()
        local list = ns:OtherCharacters()
        local ok = false
        for _, k in ipairs(list) do if k == chosen then ok = true end end
        if not ok then chosen = list[1] end
        who:SetText(L.CFG_CHAR_NOW:format(ns.charKey or "?"))
        cname:SetText(chosen or L.CFG_NO_OTHER)
        prev:SetEnabled(#list > 1)
        nxt:SetEnabled(#list > 1)
        copy:SetEnabled(chosen ~= nil)
        keys:SetText(L.BINDS_NOW:format(ns:GetBindingText(1), ns:GetBindingText(2), ns:GetBindingText(3)))
        spells:SetText(ns:SpellsText())
        local c = ns:CharmSpell()
        charm:SetText(c and L.CFG_CHARM_SPELL:format(c) or L.CFG_CHARM_NONE)
        charmBox:SetEnabled(c ~= nil)
        status:SetText(ns:SyncStatusText())
    end
    widgets.copy = { prev = prev, nxt = nxt, button = copy, name = cname, Cycle = Cycle, chosen = function() return chosen end }
    widgets.keys, widgets.spells = keys, spells
end

------------------------------------------------------------------------
-- The frame
------------------------------------------------------------------------
local TAB_KEYS = { "CFG_TAB_PRIORITIES", "CFG_TAB_IGNORE", "CFG_TAB_DISPLAY", "CFG_TAB_CHARACTER" }
local BUILDERS = { BuildPriorities, BuildIgnore, BuildDisplay, BuildCharacter }

-- Shows tab i.
local function ShowTab(i)
    selectedTab = i
    for j, page in ipairs(pages) do page:SetShown(j == i) end
    if PanelTemplates_SetTab then
        pcall(PanelTemplates_SetTab, frame, i)
    end
    ns:RefreshConfig()
end
ns.ShowConfigTab = function(_, i) ShowTab(i) end

-- The options window (built on first open).
local function BuildFrame()
    frame = CreateFrame("Frame", "AntidoteConfig", UIParent, "ButtonFrameTemplate")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    -- standard look: no portrait, no bottom bar
    for _, fn in ipairs({ ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideAttic, ButtonFrameTemplate_HideButtonBar }) do
        if fn then pcall(fn, frame) end
    end
    local title = L.TITLE .. "  |cff888888v" .. ns.VERSION .. "|r"
    if frame.SetTitle then
        pcall(frame.SetTitle, frame, title)
    else
        local t = Label(frame, title, "GameFontNormal")
        t:SetPoint("TOP", frame, "TOP", 0, -5)
    end
    -- Esc closes it
    if UISpecialFrames then table.insert(UISpecialFrames, "AntidoteConfig") end

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", frame, "TOPLEFT", 9 + PAD, -24 - PAD + 2)
    content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6 - PAD, 4 + PAD)
    widgets.syncNote = Label(frame, "", "GameFontHighlightSmall", 220, 1)
    widgets.syncNote:SetJustifyH("RIGHT")
    widgets.syncNote:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -5)
    widgets.syncNote:SetTextColor(1, 0.82, 0.1)

    for i, key in ipairs(TAB_KEYS) do
        local page = CreateFrame("Frame", nil, content)
        page:SetAllPoints(content)
        page.y = 0
        page:Hide()
        BUILDERS[i](page)
        pages[i] = page
        local tab = CreateFrame("Button", "AntidoteConfigTab" .. i, frame, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(L[key])
        tab:SetScript("OnClick", function(self) ShowTab(self:GetID()) end)
        -- no GameTooltip on our tabs (it can be tainted)
        tab:SetScript("OnEnter", nil)
        tab:SetScript("OnLeave", nil)
        if i == 1 then tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2) end
        tabs[i] = tab
    end
    frame.Tabs = frame.Tabs or tabs
    if PanelTemplates_SetNumTabs then
        pcall(PanelTemplates_SetNumTabs, frame, #tabs)
    else
        for i = 2, #tabs do tabs[i]:SetPoint("TOPLEFT", tabs[i - 1], "TOPRIGHT", 3, 0) end
    end
    widgets.tabs, widgets.pages = tabs, pages
    frame:HookScript("OnShow", function() ShowTab(selectedTab) end)
end

-- Every widget shows the current settings again.
function ns:RefreshConfig()
    if not frame then return end
    local source = ns.RaidRulesSource and ns:RaidRulesSource()
    widgets.syncNote:SetText(source and L.CFG_SYNC_NOTE:format(source) or "")
    for _, fn in ipairs(refreshers) do
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()(err) end
    end
end

-- Opens or closes the options window.
function ns:ToggleConfig(show)
    if not frame then BuildFrame() end
    if show == nil then show = not frame:IsShown() end
    frame:SetShown(show)
end

ns.configWidgets = widgets

------------------------------------------------------------------------
-- Esc > Options > AddOns entry (a small canvas with a button)
------------------------------------------------------------------------
-- The page's button: opens Antidote's window and closes the game's settings
-- panel, which is large and would hide the block.
local function OpenFromSettings()
    if InCombatLockdown() then
        ns:ToggleConfig(true) -- leave the game's panel alone in combat
        return
    end
    ns:ToggleConfig(true)
    local panel = SettingsPanel
    if panel and panel.IsShown and panel:IsShown() then
        local ok, err = pcall(HideUIPanel, panel)
        if not ok then ns.Fail("HideUIPanel", err) end
    end
end

local function RegisterSettingsCategory()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    local t = Label(canvas, L.TITLE, "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    local d = Label(canvas, L.SETTINGS_DESC, "GameFontHighlight", 520, 3)
    d:SetPoint("TOPLEFT", 16, -44)
    local b = Button(canvas, L.CFG_OPEN, 260, OpenFromSettings)
    b:SetPoint("TOPLEFT", 16, -100)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, canvas, L.TITLE)
    if not ok then ns.Fail("Settings.RegisterCanvasLayoutCategory", category) end
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end

-- Slash commands and the AddOns entry.
function ns:InitConfig()
    SLASH_ANTIDOTE1 = "/anti"
    SLASH_ANTIDOTE2 = "/antidote"
    SlashCmdList.ANTIDOTE = SlashHandler
    pcall(RegisterSettingsCategory)
end
