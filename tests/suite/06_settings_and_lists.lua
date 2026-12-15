-- Antidote tests - Ignored debuffs, mind control, per-character settings, the minimap button, the options window.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U, World13, SetAuras, St, Sq13, Fight, Has, TipLines = T.M, T.ns, T.check, T.section, T.U, T.World13, T.SetAuras, T.St, T.Sq13, T.Fight, T.Has, T.TipLines

section("Ignored debuffs")
do
    M.spellNames[2096] = "Vision télépathique"
    M.spellNames[15487] = "Silence"
    M.spellNames[710] = "Bannir"
    World13()
    M.errors = {}
    check(#ns.db.ignoreList == 15, "15 debuffs ignored by default (Decursive's list): " .. #ns.db.ignoreList)
    ns:IgnoreListChanged()
    local mv = select(2, ns:FindIgnoreEntry("2096"))
    check(mv and ns:IgnoreEntryName(mv) == "Vision télépathique" and mv.all, "Mind Vision: ignored for everyone, in the game's language")
    local dream = select(2, ns:FindIgnoreEntry("Dreamless Sleep"))
    check(dream and ns:IgnoreEntryName(dream) == "Dreamless Sleep", "a spell the client does not name keeps its English name")
    local sil = select(2, ns:FindIgnoreEntry("Silence"))
    check(sil and sil.classes and sil.classes.WARRIOR and sil.classes.ROGUE and not sil.all, "Silence: warriors and rogues only")

    -- out of combat
    SetAuras("raid2", { { id = 901, type = "Magic", spellId = 2096, name = "Vision télépathique" } })
    check(not St("raid2").curable and ns.nextUnit ~= "raid2", "Mind Vision on the tank: not cured")
    check(Has(TipLines("raid2"), "Vision télépathique"), "the tooltip says it is ignored")
    SetAuras("raid3", { { id = 902, type = "Magic", spellId = 15487, name = "Silence" } })
    SetAuras("raid4", { { id = 903, type = "Magic", spellId = 15487, name = "Silence" } })
    check(not St("raid3").curable, "Silence on the rogue: ignored")
    check(St("raid4").curable and ns.nextUnit == "raid4", "Silence on the mage: cured")
    SetAuras("raid3", { { id = 902, type = "Magic", spellId = 15487, name = "Silence" }, { id = 904, type = "Disease", spellId = 7777, name = "Peste" } })
    check(St("raid3").curable and St("raid3").auraID == 904, "the rogue's other debuff is still cured (and coloured)")
    check(AntidoteButton:GetAttribute("atd-autospell") ~= nil, "the key is set for it")
    SetAuras("raid5", { { id = 905, type = "Magic", spellId = 710, name = "Bannir" }, { id = 906, type = "Magic", spellId = 8888, name = "Brûlure" } })
    check(not St("raid5").curable, "a banished player is left alone (out of reach)")
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    SetAuras("raid5", {})

    -- in combat: names are secret
    Fight(true)
    check(not St("raid2").curable, "in combat: the Mind Vision seen before the fight stays ignored")
    SetAuras("raid4", { { id = 950, type = "Magic", spellId = 2096, name = "Vision télépathique" } })
    check(St("raid4").curable, "a Mind Vision that appears in combat cannot be recognised (the game hides its name): cured")
    check(#M.errors == 0, "no error with secret names: " .. table.concat(M.errors, " | "))
    M.neverSecret[2096] = true
    SetAuras("raid4", { { id = 951, type = "Magic", spellId = 2096, name = "Vision télépathique" } })
    check(not St("raid4").curable, "a spell the game leaves visible is recognised in combat")
    local visible, total, known = ns:IgnoreCombatCount()
    check(known and visible == 1 and total == 15, "the options tell how many entries are recognisable in combat (1 of 15)")
    M.neverSecret[2096] = nil
    SetAuras("raid4", { { id = 952, type = "Magic", spellId = 2096, name = "Vision télépathique" } })
    Fight(false)
    check(not St("raid4").curable, "after the fight, it is recognised and ignored")
    SetAuras("raid2", {})
    SetAuras("raid4", {})

    -- pets follow "everyone" entries only
    M.units.raidpet6 = U("Chien", "WARLOCK", nil)
    M.units.raidpet6.inRange = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    SetAuras("raidpet6", { { id = 960, type = "Magic", spellId = 11443, name = "Estropier" } })
    check(St("raidpet6").curable, "Cripple (casters only) is not ignored on a warlock's pet")
    SetAuras("raidpet6", { { id = 961, type = "Magic", spellId = 2096, name = "Vision télépathique" } })
    check(not St("raidpet6").curable, "an 'everyone' entry applies to pets")
    M.units.raidpet6 = nil
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)

    -- commands
    M.printed = {}
    SlashCmdList.ANTIDOTE("ignore add Fléau de test")
    check(select(2, ns:FindIgnoreEntry("fléau de test")) ~= nil, "/anti ignore add <name>")
    SlashCmdList.ANTIDOTE("ignore add Fléau de test")
    check(Has(M.printed, ns.L.IGNORE_ALREADY), "no duplicate")
    SlashCmdList.ANTIDOTE("ignore add 12345")
    local byId = select(2, ns:FindIgnoreEntry("12345"))
    check(byId and byId.id == 12345 and byId.all, "/anti ignore add <spell ID>")
    SlashCmdList.ANTIDOTE("ignore add a,b")
    check(Has(M.printed, ns.L.IGNORE_BADNAME), "a name with a comma is refused")
    SetAuras("raid4", { { id = 970, type = "Magic", spellId = 4444, name = "Fléau de test" } })
    check(not St("raid4").curable, "a debuff added by name is ignored at once")
    SlashCmdList.ANTIDOTE("ignore del Fléau de test")
    SetAuras("raid4", { { id = 971, type = "Magic", spellId = 4444, name = "Fléau de test" } })
    check(St("raid4").curable, "/anti ignore del: cured again")
    SetAuras("raid4", {})
    M.printed = {}
    SlashCmdList.ANTIDOTE("ignore")
    check(Has(M.printed, ns.L.IGNORE_HEADER:format(16)), "/anti ignore lists the entries")
    SlashCmdList.ANTIDOTE("ignore reset")
    check(#ns.db.ignoreList == 15, "/anti ignore reset: the default list")

    -- the Ignored tab
    ns:ToggleConfig(true)
    ns:ShowConfigTab(2)
    local w = ns.configWidgets.ignore
    check(w.rows[1]:IsShown() and w.rows[1].name._text ~= "", "the Ignored tab lists the debuffs")
    local silRow
    for _, r in ipairs(w.rows) do if r.entry and r.entry.id == 15487 then silRow = r end end
    silRow._scripts.OnClick(silRow)
    check(w.state.selected == silRow.entry and silRow.sel._shown, "a click selects a debuff")
    local mageIcon
    for _, b in ipairs(w.icons) do if b.class == "MAGE" then mageIcon = b end end
    check(mageIcon.icon._alpha < 1, "mage not ticked for Silence")
    mageIcon._scripts.OnClick(mageIcon)
    check(silRow.entry.classes.MAGE == true and mageIcon.icon._alpha == 1, "a class icon adds that class")
    SetAuras("raid4", { { id = 972, type = "Magic", spellId = 15487, name = "Silence" } })
    check(not St("raid4").curable, "Silence is now ignored on the mage too")
    w.everyone._scripts.OnClick(w.everyone)
    check(silRow.entry.all == true, "Everyone: ignored for all classes")
    w.everyone._scripts.OnClick(w.everyone)
    check(not silRow.entry.all and silRow.entry.classes.MAGE, "Everyone again: back to the chosen classes")
    w.remove._scripts.OnClick(w.remove)
    check(select(2, ns:FindIgnoreEntry("15487")) == nil and #ns.db.ignoreList == 14, "Remove")
    SetAuras("raid4", { { id = 973, type = "Magic", spellId = 15487, name = "Silence" } })
    check(St("raid4").curable, "removed: cured again")
    SetAuras("raid4", {})
    w.box:SetText("Fléau du tab")
    w.add._scripts.OnClick(w.add)
    check(select(2, ns:FindIgnoreEntry("Fléau du tab")) ~= nil and w.state.selected and w.box:GetText() == "", "the box adds a debuff and selects it")
    w.reset._scripts.OnClick(w.reset)
    check(#ns.db.ignoreList == 15, "Default list asks first (one click does nothing)")
    w.reset._scripts.OnClick(w.reset)
    check(#ns.db.ignoreList == 15 and select(2, ns:FindIgnoreEntry("15487")) ~= nil, "second click: back to the default list")
    ns:ToggleConfig(false)

    -- raid rules carry the list
    local enc = ns:EncodeIgnoreList(ns.db.ignoreList)
    local dec = ns:DecodeIgnoreList(enc)
    check(#dec == 15 and ns:EncodeIgnoreList(dec) == enc, "the list survives the hidden channel: " .. #enc .. " characters")
    check(ns.EncodeRules():match("^v3;") and ns.DecodeRules(ns.EncodeRules()).ignoreList, "raid rules carry the ignored debuffs")
    check(ns.DecodeRules("v2;tank;;110m;roc;lame;brume;") == nil, "rules of another protocol are ignored")
    M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", "Tankou")
    M.advance(0.6)
    check(ns.syncRules and #ns.cfg.ignoreList == 1, "following the raid leader: their list applies")
    SetAuras("raid3", { { id = 980, type = "Magic", spellId = 15487, name = "Silence" } })
    check(St("raid3").curable, "the leader's list has no Silence: the rogue's Silence is cured")
    check(#ns.db.ignoreList == 15, "your own list is kept")
    ns.DropRaidRules()
    M.advance(0.6)
    check(not St("raid3").curable, "rules dropped: your list again")
    SetAuras("raid3", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Mind control")
do
    World13()
    M.errors = {}
    M.spellNames[118] = "Métamorphose"
    M.spellNames[370] = "Purge"
    check(ns:CharmSpell() == "Dissipation de la magie", "priest: Dispel Magic for mind-controlled allies")
    check(ns.db.charmAnswer == true and ns:CharmAnswer() == "Dissipation de la magie", "the answer is on by default")
    check(AntidoteButton3:GetAttribute("atd-charm") == "Dissipation de la magie", "Antidote key 3 knows it")
    check(AntidoteMacro3 and AntidoteMacro3:GetAttribute("atd-slot") == 3, "and its macro button")
    local sq = Sq13("raid3")
    check(sq:GetAttribute("*harmbutton1") == "noharm" and sq:GetAttribute("*harmbutton2") == "noharm"
        and sq:GetAttribute("ctrl-harmbutton1") == "charm" and sq:GetAttribute("ctrl-type-charm") == "spell"
        and sq:GetAttribute("ctrl-spell-charm") == "Dissipation de la magie" and sq:GetAttribute("shift-type-noharm") == "target",
        "squares: on an attackable member left/right go nowhere, Ctrl-left = the answer, Shift = target")
    -- a duel is not a mind control
    M.units.raid3.hostile = true
    M.units.raid3.charmed = false
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(not St("raid3").charmed and not St("raid3").curable, "a duel (attackable, not charmed) is not a mind control")
    M.units.raid3.charmed = true
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(St("raid3").charmed and not St("raid3").curable and St("raid3").cc, "a mind-controlled rogue: red, crowd control, not a dispel target")
    check(ns.nextUnit ~= "raid3", "they are never 'next' (golden halo, Quick dispel, keys)")
    sq = Sq13("raid3")
    check(sq.fill._shown and sq.fill._vc[1] == 1 and sq.fill._vc[2] < 0.2 and sq.ccText._shown, "their square turns red with the '!'")
    check(not sq.glow._shown, "no golden halo on them")
    check(Has(TipLines("raid3"), ns.L.TIP_CHARMED), "the tooltip says it")
    sq._scripts.OnEnter(sq)
    local hl = _G.AntidoteHelpTooltip._lines or {}
    check(#hl == 2 and hl[1] == ns.L.HELP_CTRL_LEFT .. " | Dissipation de la magie"
        and hl[2] == ns.L.HELP_MIDDLE .. " / " .. ns.L.HELP_SHIFT .. " | " .. ns.L.HELP_TARGET,
        "help tooltip: Ctrl-left click answer, then how to target")
    sq._scripts.OnLeave(sq)
    check(AntidoteButton:GetAttribute("atd-autounit") ~= "raid3", "out of combat the keys never aim at them")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(c and c.unit == "raid3" and c.type == nil, "left click on their square casts nothing")
    sq:Click("RightButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == nil, "right click casts nothing")
    M.ctrl = true
    sq:Click("LeftButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.unit == "raid3" and c.type == "spell" and c.spell == "Dissipation de la magie", "Ctrl-left click casts the answer")
    sq:Click("RightButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == nil, "Ctrl-right click casts nothing")
    M.ctrl = false
    M.shift = true
    sq:Click("LeftButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == "target" and c.unit == "raid3", "Shift-click targets them")
    M.shift = false
    sq:Click("MiddleButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == "target" and c.unit == "raid3", "middle click targets them")
    check(ns.spotButton:GetAttribute("atd-autounit") ~= "raid3", "the Quick dispel button never aims at them")
    -- the button pointed at them before they were controlled: a click casts nothing
    ns.spotButton:SetAttribute("atd-autounit", "raid3")
    ns.spotButton:SetAttribute("atd-autospell", "Dissipation de la magie")
    local n0 = #M.secureClicks
    ns.spotButton:Click("LeftButton", true)
    check(#M.secureClicks == n0, "a stale Quick dispel click on them casts nothing")
    ns.appliedAuto = nil
    ns:UpdateAutoTarget()
    -- in combat: UnitIsCharmed is secret, UnitCanAttack is not
    Fight(true)
    check(St("raid3").charmed and ns.nextUnit ~= "raid3", "in combat (charm state hidden by the game) they are still detected, never next")
    -- Forever: auras secret in combat (beta35 switch); the charm check comes first
    M.aurasSecret, M.dropSecretAuras = true, true
    M.fire("UNIT_AURA", "raid3")
    M.advance(0.6)
    local r = sq.fill:IsShown() and sq.fill._vc and sq.fill._vc[1]
    check(St("raid3").charmed and not St("raid3").hidden and r == 1 and not sq.engine:IsShown(),
        "auras secret in combat: still red, never handed to the game's colours")
    M.aurasSecret, M.dropSecretAuras = nil, nil
    M.cursorOver = sq
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton, "LeftButton", true) == false, "hovered red square + key 1: nothing")
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton2, "LeftButton", true) == false, "hovered red square + key 2: nothing")
    local ok = M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true)
    check(ok ~= false and AntidoteButton3:GetAttribute("unit") == "raid3" and AntidoteButton3:GetAttribute("spell") == "Dissipation de la magie",
        "hovered red square + key 3: the answer, in combat")
    M.cursorOver = Sq13("raid4")
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true) == false, "key 3 on a normal square: nothing")
    M.cursorOver = nil
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true) == false, "key 3 with no square under the mouse: nothing")
    check(#M.errors == 0 and #M.blocked == 0, "no error, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
    Fight(false)
    -- the option off: red square, nothing cast, help says only how to target
    ns.db.charmAnswer = false
    ns:ApplySpellsToButtons()
    M.advance(0.3)
    check(ns:CharmAnswer() == nil and AntidoteButton3:GetAttribute("atd-charm") == nil, "option off: no answer for the keys")
    sq = Sq13("raid3")
    check(sq:GetAttribute("ctrl-harmbutton1") == "noharm" and sq:GetAttribute("ctrl-spell-charm") == nil, "option off: Ctrl-left click goes nowhere")
    M.ctrl = true
    sq:Click("LeftButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == nil, "option off: Ctrl-left click casts nothing")
    M.ctrl = false
    M.cursorOver = sq
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true) == false, "option off: key 3 casts nothing")
    M.cursorOver = nil
    sq._scripts.OnEnter(sq)
    hl = _G.AntidoteHelpTooltip._lines or {}
    check(#hl == 1 and hl[1]:find(ns.L.HELP_TARGET, 1, true), "option off: the help only says how to target")
    sq._scripts.OnLeave(sq)
    check(sq.fill._shown and sq.fill._vc[1] == 1, "option off: still red")
    ns.db.charmAnswer = true
    ns:ApplySpellsToButtons()
    M.advance(0.3)
    -- the option in the Character tab
    M.printed = {}
    SlashCmdList.ANTIDOTE("bind3 CTRL-G")
    check(M.bindings["CTRL-G"] == "CLICK AntidoteButton3:LeftButton", "/anti bind3 binds Antidote key 3")
    SlashCmdList.ANTIDOTE("bind")
    check(Has(M.printed, "CTRL-G"), "/anti bind shows the three keys")
    sq._scripts.OnEnter(sq)
    hl = _G.AntidoteHelpTooltip._lines or {}
    check(hl[1] == ns.L.HELP_CTRL_LEFT .. " / CTRL-G | Dissipation de la magie", "the help names key 3 on the answer line")
    sq._scripts.OnLeave(sq)
    M.bindings = {}
    SlashCmdList.ANTIDOTE("macro 3")
    M.advance(0.1)
    local mac
    for _, m in ipairs(M.macros) do if m.name == "Antidote3" then mac = m end end
    check(mac and mac.body:find("/click AntidoteMacro3", 1, true) and mac.body:find("Dissipation de la magie", 1, true),
        "/anti macro 3: an 'Antidote3' macro with the answer's icon")
    -- a class with no answer: red, nothing cast, option greyed
    M.units.player.class, M.units.raid1.class = "DRUID", "DRUID"
    ns.playerClass = "DRUID"
    M.known = { [2782] = true }
    M.playerTypes = { Curse = true }
    ns:DetectSpells()
    ns:ApplySpellsToButtons()
    M.advance(0.6)
    check(ns:CharmSpell() == nil and St("raid3").charmed and not St("raid3").curable, "druid: no spell, but the square still shows the mind control")
    check(ns.nextUnit ~= "raid3", "and they are never 'next'")
    sq = Sq13("raid3")
    check(sq.fill._shown and sq.fill._vc[1] == 1, "their square is red anyway")
    M.secureClicks = {}
    M.ctrl = true
    sq:Click("LeftButton", true)
    M.ctrl = false
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == nil, "Ctrl-left click casts nothing (no answer)")
    M.cursorOver = sq
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true) == false, "key 3 does nothing on them")
    M.cursorOver = nil
    -- mage: Polymorph
    M.units.player.class, M.units.raid1.class = "MAGE", "MAGE"
    ns.playerClass = "MAGE"
    M.known = { [475] = true, [118] = true }
    ns:DetectSpells()
    check(ns:CharmSpell() == "Métamorphose", "mage: Polymorph")
    M.units.player.class, M.units.raid1.class = "SHAMAN", "SHAMAN"
    ns.playerClass = "SHAMAN"
    M.known = { [526] = true, [370] = true }
    ns:DetectSpells()
    check(ns:CharmSpell() == "Purge", "shaman: Purge")
    M.units.raid3.hostile, M.units.raid3.charmed = nil, nil
    World13()
    check(not St("raid3").charmed, "freed: back to normal")
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Settings per character")
do
    World13()
    M.errors = {}
    check(ns.charKey == "Moi - Forever" and AntidoteDB.chars["Moi - Forever"] == ns.db, "settings saved under 'Name - Realm'")
    AntidoteDB.chars["Mago - Forever"] = { profile = "detox", grid = { size = 30, columns = 5, point = { "TOP", "BOTTOMLEFT", 700, 500 } }, sound = false }
    ns.db.grid.size = 24
    local before = ns.db
    M.printed = {}
    SlashCmdList.ANTIDOTE("chars")
    check(Has(M.printed, "Mago - Forever"), "/anti chars lists the other characters")
    SlashCmdList.ANTIDOTE("copy mago")
    M.advance(0.3)
    check(ns.db == before and ns.db.profile == "detox" and ns.db.grid.size == 30 and ns.db.sound == false, "/anti copy Mago: their settings, same table")
    check(ns.db.grid.spacing == 2 and #ns.db.ignoreList == 15, "missing settings are filled in")
    check(math.abs(ns.squares[1]._w - 30) < 1e-9, "the grid follows at once")
    do
        local p = ns.gridFrame._points[1]
        local px = ns.OnePixel(ns.gridFrame)
        check(p and p[2] == UIParent and math.abs(p[4] + ns.gridFrame._w / 2 - 700) <= px and math.abs(p[5] - 500) <= px,
            "and moves to Mago's place (beta36: the layout alone places it)")
    end
    check(AntidoteDB.chars["Mago - Forever"].profile == "detox" and AntidoteDB.chars["Mago - Forever"] ~= ns.db, "Mago keeps their own")
    ns.db.profile = "tank"
    check(AntidoteDB.chars["Mago - Forever"].profile == "detox", "changing yours does not touch theirs")
    SlashCmdList.ANTIDOTE("reset")
    M.advance(0.3)
    check(ns.db.profile == "smart" and ns.db.grid.size == 20 and AntidoteDB.chars["Mago - Forever"].grid.size == 30, "/anti reset: this character only")
    do
        local p = ns.gridFrame._points[1]
        check(p and math.abs(p[4] + ns.gridFrame._w / 2 - 700) > 1, "/anti reset puts the block back in its default place")
    end
    -- the Character tab
    ns:ToggleConfig(true)
    ns:ShowConfigTab(4)
    local cw = ns.configWidgets.copy
    check(cw.name._text == "Mago - Forever" and cw.button._enabled ~= false, "the Character tab offers Mago")
    cw.button._scripts.OnClick(cw.button)
    check(ns.db.profile == "smart", "Copy asks first")
    cw.button._scripts.OnClick(cw.button)
    check(ns.db.profile == "detox", "second click copies")
    ns:ToggleConfig(false)
    SlashCmdList.ANTIDOTE("reset")
    AntidoteDB.chars["Mago - Forever"] = nil
    M.advance(0.3)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Square tooltip")
do
    World13()
    M.errors = {}
    local g = ns.gridFrame
    g._left, g._top, g._w = 100, 300, 200
    SetAuras("raid4", { { id = 990, type = "Magic", spellId = 5555, name = "Brûlure de mana" } })
    local sq = Sq13("raid4")
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    check(AntidoteTooltip:IsShown(), "shown at once, like Decursive")
    local p = AntidoteTooltip._points[1]
    check(#AntidoteTooltip._points == 1 and p and p[1] == "BOTTOMLEFT" and p[2] == g and p[3] == "TOPLEFT"
        and (p[4] or 0) == 0 and (p[5] or 0) > 0,
        "just above the grid, on its left edge: it covers no square and not the title bar")
    check(AntidoteTooltip._mouse == false, "it never takes the mouse")
    local lines = AntidoteTooltip._lines
    check(Has(lines, "Magounet") and Has(lines, "Brûlure de mana") and Has(lines, ns.L.TYPE_Magic), "name, debuff and type")
    check(Has(lines, ns.L.TIP_WAITING:match("^[^%%]+")), "how long they have waited")
    M.advance(2)
    check(Has(AntidoteTooltip._lines, "2 s") or Has(AntidoteTooltip._lines, "3 s"), "the waiting time goes up while it is shown")
    sq._scripts.OnMouseDown(sq)
    check(not AntidoteTooltip:IsShown(), "a click hides it")
    M.advance(1)
    check(not AntidoteTooltip:IsShown(), "and it stays hidden on that square")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid4" and M.secureClicks[1].type == "macro"
        and M.secureClicks[1].macro == "/stopcasting\n/cast [@raid4] " .. ns:SlotSpell(1), "the click itself casts as always")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    check(not AntidoteTooltip:IsShown(), "hidden when the mouse leaves")
    -- the mouse sweeps over the grid: the tooltip follows the square under it
    local other = Sq13("raid3")
    M.mouseOver = other
    other._scripts.OnEnter(other)
    p = AntidoteTooltip._points[1]
    check(AntidoteTooltip:IsShown() and Has(AntidoteTooltip._lines, "Voleur") and p[2] == g and p[1] == "BOTTOMLEFT",
        "the next square shows its own player at once, in the same place")
    other._scripts.OnLeave(other)
    -- grid at the top of the screen: no room above, the tooltip goes under the grid
    g._top = 760
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    p = AntidoteTooltip._points[1]
    check(#AntidoteTooltip._points == 1 and p and p[1] == "TOPLEFT" and p[2] == g and p[3] == "BOTTOMLEFT"
        and (p[4] or 0) == 0 and (p[5] or 0) < 0, "no room above: under the grid, on its left edge")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    g._top = 300
    -- sharing: who takes whom
    ns.db.share = true
    M.units.raid5.class = "PRIEST"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    SetAuras("raid3", { { id = 991, type = "Magic" } })
    local l3, l4 = TipLines("raid3"), TipLines("raid4")
    check((Has(l3, ns.L.TIP_YOURS) or Has(l3, "Druidette")) and (Has(l4, ns.L.TIP_YOURS) or Has(l4, "Druidette")), "with two priests, it says who takes whom")
    ns.db.share = false
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    g._left, g._top = nil, nil
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Minimap button and grid settings")
do
    World13()
    M.errors = {}
    local b = _G.AntidoteMinimapButton
    check(b and b._parent == Minimap and b:IsShown(), "a button on the minimap")
    local p = b._points[1]
    check(p and p[2] == Minimap and math.abs(math.sqrt(p[4] ^ 2 + p[5] ^ 2) - 75) < 0.01, "on the edge of the minimap")
    b._scripts.OnClick(b, "LeftButton")
    check(AntidoteConfig:IsShown(), "left click: options")
    b._scripts.OnClick(b, "LeftButton")
    check(not AntidoteConfig:IsShown(), "again: closed")
    local shown = ns.db.grid.shown
    b._scripts.OnClick(b, "RightButton")
    M.advance(0.1)
    check(ns.db.grid.shown ~= shown, "right click: shows or hides the grid")
    b._scripts.OnClick(b, "RightButton")
    M.advance(0.1)
    b._scripts.OnDragStart(b)
    local sc = Minimap:GetEffectiveScale()
    M.cursor = { (700 + 100) * sc, 500 * sc }
    b._scripts.OnUpdate(b)
    b._scripts.OnDragStop(b)
    check(ns.db.minimap.angle == 0, "a drag moves it around the minimap (angle " .. tostring(ns.db.minimap.angle) .. ")")
    SlashCmdList.ANTIDOTE("minimap off")
    check(not b:IsShown() and ns.db.minimap.hide == true, "/anti minimap off hides it")
    SlashCmdList.ANTIDOTE("minimap on")
    check(b:IsShown(), "/anti minimap on brings it back")
    ns.db.minimap.angle = 200
    ns:UpdateMinimap()

    -- grid settings in the Display tab
    ns:ToggleConfig(true)
    ns:ShowConfigTab(3)
    local page = ns.configWidgets.pages[3]
    local sliders = {}
    for _, f in ipairs(M.frames) do
        if f._kind == "Frame" and f.slider and f._parent == page then sliders[#sliders + 1] = f end
    end
    check(#sliders == 4, "four sliders: size, columns, spacing, transparency")
    sliders[1].slider:SetValue(30)
    M.advance(0.1)
    check(ns.db.grid.size == 30 and math.abs(ns.squares[1]._w - 30) < 1e-9, "size slider: 30-pixel squares")
    sliders[1].plus._scripts.OnClick(sliders[1].plus)
    check(ns.db.grid.size == 31, "the > button adds one")
    sliders[1].slider:SetValue(24)
    sliders[2].slider:SetValue(3)
    M.advance(0.1)
    check(ns.db.grid.columns == 3, "columns slider")
    local sq4 = ns.squares[4]
    check(sq4._points[1][5] < ns.squares[1]._points[1][5], "with 3 columns the 4th square starts a new row")
    sliders[2].slider:SetValue(8)
    sliders[3].slider:SetValue(6)
    check(ns.db.grid.spacing == 6, "spacing slider")
    sliders[3].slider:SetValue(3)
    sliders[4].slider:SetValue(70)
    M.advance(0.1)
    check(math.abs(ns.db.grid.transparency - 0.7) < 1e-9 and sliders[4].valueText._text == "70 %", "transparency slider, in percent")
    local idleSq = Sq13("raid6")
    check(math.abs(idleSq._alpha - 0.3) < 1e-9, "idle squares follow it (30 % opaque)")
    SetAuras("raid6", { { id = 995, type = "Magic" } })
    check(Sq13("raid6")._alpha == 1, "a square with something to cure stays fully visible")
    SetAuras("raid6", {})
    sliders[4].slider:SetValue(45)
    Fight(true)
    M.blocked = {}
    sliders[1].slider:SetValue(28)
    check(#M.blocked == 0 and ns:PendingCount() > 0, "in combat the new size waits for the end of the fight")
    Fight(false)
    check(math.abs(ns.squares[1]._w - 28) < 1e-9, "applied after the fight")
    sliders[1].slider:SetValue(24)
    M.advance(0.1)
    SlashCmdList.ANTIDOTE("alpha 20")
    check(math.abs(ns.db.grid.transparency - 0.2) < 1e-9, "/anti alpha 20")
    SlashCmdList.ANTIDOTE("alpha 45")
    ns:ToggleConfig(false)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Options window: tabs and layout")
do
    M.errors = {}
    ns:ToggleConfig(true)
    local w = ns.configWidgets
    check(#w.tabs == 4 and #w.pages == 4, "four tabs")
    for i = 1, 4 do
        ns:ShowConfigTab(i)
        local only = true
        for j = 1, 4 do if (w.pages[j]:IsShown() and true or false) ~= (i == j) then only = false end end
        check(only, "tab " .. i .. " shows its page only")
    end
    w.tabs[2]._scripts.OnClick(w.tabs[2])
    check(w.pages[2]:IsShown(), "clicking a tab switches")
    check(w.tabs[1]._scripts.OnEnter == nil, "tabs never touch the game's tooltip")
    -- every page fits in the window
    local deepest = 0
    for i = 1, 4 do
        local page = w.pages[i]
        if -page.y > deepest then deepest = -page.y end
    end
    check(deepest <= 536 - 24 - 12 + 2 - 16, "every page fits in the window (deepest: " .. deepest .. " px)")
    ns:ToggleConfig(false)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Debuff list hidden by the game")
do
    World13()
    M.errors = {}
    ns:SetDebug(true)
    M.printed = {}
    SetAuras("raid4", { { id = 996, type = "Magic" } })
    check(St("raid4").curable, "out of combat: seen")
    M.hideAuraList = true
    Fight(true)
    check(not St("raid4").curable and St("raid4").hidden and #M.errors == 0, "if the game hides the whole list in combat: dark squares, no Lua error")
    check(Has(M.printed, ns.L.DEBUG_HIDDEN:sub(1, 20)), "debug mode says so once")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_HIDDEN:sub(1, 20)), "/anti status says so")
    M.hideAuraList = false
    Fight(false)
    check(St("raid4").curable, "after the fight: seen again")
    ns:SetDebug(false)
    ns.auraListHidden = nil
    SetAuras("raid4", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Stop my cast to dispel (as Decursive does)")
do
    World13()
    M.errors = {}
    local s1, s2 = ns:SlotSpell(1), ns:SlotSpell(2)
    local function Macro(unit, spell) return "/stopcasting\n/cast [@" .. unit .. "] " .. spell end
    check(s1 and s2 and s1 ~= s2 and ns:StopCastingOn(), "on by default")
    local sq = Sq13("raid4")
    check(sq and sq:GetAttribute("type1") == "macro" and sq:GetAttribute("macrotext1") == Macro("raid4", s1)
        and sq:GetAttribute("type2") == "macro" and sq:GetAttribute("macrotext2") == Macro("raid4", s2),
        "a square's left and right clicks stop your cast, then dispel its player")
    check(sq:GetAttribute("spell1") == s1 and sq:GetAttribute("spell2") == s2, "the square still names its two spells")
    M.secureClicks = {}
    sq:Click("RightButton", true)
    local c = M.secureClicks[1]
    check(c and c.type == "macro" and c.macro == Macro("raid4", s2), "right click: the macro with the second spell")
    -- keys 1 and 2 on the hovered square, in combat
    Fight(true)
    M.cursorOver = sq
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton, "LeftButton", true) ~= false
        and AntidoteButton:GetAttribute("type") == "macro" and AntidoteButton:GetAttribute("macrotext") == Macro("raid4", s1),
        "key 1 in combat: stop, then the first spell on the hovered player")
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton2, "LeftButton", true) ~= false
        and AntidoteButton2:GetAttribute("type") == "macro" and AntidoteButton2:GetAttribute("macrotext") == Macro("raid4", s2),
        "key 2: the second spell")
    M.cursorOver = nil
    Fight(false)
    -- the Quick dispel button (out of combat)
    SetAuras("raid4", { { id = 996, type = "Magic" } })
    local auto = ns.spotButton:GetAttribute("atd-autospell")
    check(ns.nextUnit == "raid4" and auto ~= nil, "raid4 is next")
    M.secureClicks = {}
    ns.spotButton:Click("LeftButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == "macro" and c.macro == Macro("raid4", auto), "Quick dispel: stop, then the spell for their debuff")
    -- the option off: every click casts the spell directly, as before
    ns.db.stopCasting = false
    ns:ApplySpellsToButtons()
    check(not ns:StopCastingOn() and sq:GetAttribute("type1") == "spell" and sq:GetAttribute("type2") == "spell"
        and sq:GetAttribute("macrotext1") == nil and sq:GetAttribute("spell1") == s1, "option off: the squares cast the spell")
    M.cursorOver = sq
    M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton, "LeftButton", true)
    check(AntidoteButton:GetAttribute("type") == "spell" and AntidoteButton:GetAttribute("spell") == s1, "so do the keys")
    M.cursorOver = nil
    M.secureClicks = {}
    ns.spotButton:Click("LeftButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == "spell" and c.spell == auto, "and the Quick dispel button")
    ns.db.stopCasting = true
    ns:ApplySpellsToButtons()
    check(sq:GetAttribute("type1") == "macro" and sq:GetAttribute("macrotext1") == Macro("raid4", s1), "back on")
    -- a warlock's felhunter dispels: stopping your own cast would not help it
    local saved = ns.spells
    ns.spells = { slot1 = { name = "Dévorer la magie", pet = true } }
    check(not ns:StopCastingOn(), "never when the pet dispels")
    ns.spells = saved
    SetAuras("raid4", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Names with accents, hyphens, Cyrillic or Korean letters")
do
    check(ns.FirstChars("Élîsa", 4) == "Élîs" and ns.FirstChars("Bo", 4) == "Bo" and ns.FirstChars("", 4) == "", "cut by letters, not by bytes")
    local shown = ns.db.grid.showNames
    for _, case in ipairs({
        { "Élîsa", "Ñandú", "Élîs" },
        { "Jean-Loup", "D'Arc", "Jean" },
        { "Ярослав", "Ёлкин", "Ярос" },
        { "홍길동전기", nil, "홍길동전" },
        { "A[b]%s;c", nil, "A[b]" },
    }) do
        World13()
        M.errors = {}
        M.units.raid4.name, M.units.raid4.surname = case[1], case[2]
        ns.db.grid.showNames = true
        M.fire("GROUP_ROSTER_UPDATE")
        M.advance(0.6)
        SetAuras("raid4", { { id = 3970, type = "Magic", spellId = 14517, name = "Inquisition" } })
        local sq = Sq13("raid4")
        check(St("raid4").curable and ns.nextUnit == "raid4", case[1] .. ": seen, and next")
        check(sq.text._text == case[3], case[1] .. ": the square shows \"" .. tostring(sq.text._text) .. "\"")
        M.secureClicks = {}
        sq:Click("LeftButton", true)
        local c = M.secureClicks[1]
        check(c and c.unit == "raid4" and c.macro == "/stopcasting\n/cast [@raid4] " .. ns:SlotSpell(1), case[1] .. ": a square's click never uses the name")
        M.secureClicks = {}
        ns.spotButton:Click("LeftButton", true)
        c = M.secureClicks[#M.secureClicks]
        check(c and c.unit == "raid4" and c.macro == "/stopcasting\n/cast [@raid4] " .. ns:SlotSpell(1), case[1] .. ": nor the Quick dispel button's")
        SetAuras("raid4", {})
        check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
    end
    ns.db.grid.showNames = shown
    World13()
end
