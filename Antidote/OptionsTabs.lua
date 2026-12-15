-- Antidote - OptionsTabs: the four tabs of the options window

local ADDON, ns = ...
local L = ns.L
local RulesChanged = ns.RulesChanged -- Config.lua
local O = ns.options -- Options.lua
local Label, Button, ArrowButton, ConfirmButton = O.Label, O.Button, O.ArrowButton, O.ConfirmButton
local Checkbox, Slider, Put, Header, Text = O.Checkbox, O.Slider, O.Put, O.Header, O.Text
local WHITE, INNER, ROW = O.WHITE, O.INNER, O.ROW
local widgets, refreshers = O.widgets, O.refreshers

-- Number of names in a set.
local function CountSet(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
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
    Two(Checkbox(page, L.CFG_ICONS, function() return db.grid.debuffIcon end, function(v) db.grid.debuffIcon = v; ns:UpdateGridVisuals(true) end, half),
        Checkbox(page, L.CFG_OUTSIDE, function() return db.outside ~= false end, function(v) ns:SetOutside(v) end, half))
    page.y = page.y - 4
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
    Put(page, Checkbox(page, L.CFG_STOPCAST, function() return db.stopCasting ~= false end,
        function(v) db.stopCasting = v; ns:ApplySpellsToButtons() end), ROW)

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

O.BUILDERS = { BuildPriorities, BuildIgnore, BuildDisplay, BuildCharacter }
