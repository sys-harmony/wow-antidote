-- Antidote tests - Debuffs the game hides: line of sight, secret auras, squares coloured by the game.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U, SpotGrey, World13, SetAuras, St, Sq13, Fight, Has = T.M, T.ns, T.check, T.section, T.U, T.SpotGrey, T.World13, T.SetAuras, T.St, T.Sq13, T.Fight, T.Has

section("First game in Gnomeregan (beta22)")
do
    World13()
    M.errors = {}
    -- the grid: locked by default; the decurse button moves with it
    check(ns.DEFAULTS.grid.locked == true and ns.DEFAULTS.spot.locked == nil, "the grid is locked by default (the button has no lock of its own)")
    local g = ns.gridFrame
    local starts = 0
    local realStart = g.StartMoving
    g.StartMoving = function(self) starts = starts + 1 return realStart(self) end
    ns.db.grid.locked = true
    ns:LayoutGrid()
    check(not g._mouse, "locked: the block lets clicks through (no title bar any more)")
    M.alt = false
    g._scripts.OnDragStart(g)
    check(starts == 0, "locked: a drag without Alt moves nothing")
    M.alt = true
    M.fire("MODIFIER_STATE_CHANGED", "LALT", 1)
    check(g.mover:IsShown(), "with Alt held, the move layer covers the block")
    g.mover._scripts.OnDragStart(g.mover)
    check(starts == 1 and ns.moving == "grid", "Alt + drag moves it")
    g.mover._scripts.OnDragStop(g.mover)
    M.alt = false
    M.fire("MODIFIER_STATE_CHANGED", "LALT", 0)
    SlashCmdList.ANTIDOTE("unlock")
    check(g._mouse == true, "/anti unlock: the background takes the mouse")
    g._scripts.OnDragStart(g)
    check(starts == 2, "unlocked: a plain drag moves it")
    g._scripts.OnDragStop(g)
    local opened = false
    local realToggle = ns.ToggleConfig
    ns.ToggleConfig = function() opened = true end
    g._scripts.OnMouseUp(g, "RightButton")
    ns.ToggleConfig = realToggle
    check(opened, "unlocked: a right click on the block opens the options")
    SlashCmdList.ANTIDOTE("lock")
    check(not g._mouse, "locked again: clicks go through")
    g.StartMoving = nil
    -- the button with nothing to cure: a dim grey icon, faded like the idle squares
    local ov = ns.spotOverlay
    SetAuras("raid4", {})
    ns:ScanAll()
    check(ns.nextUnit == nil and ov.icon1._desat and not ov.glow:IsShown(), "nothing to cure: dim grey icon, no glow")
    SlashCmdList.ANTIDOTE("alpha 0")
    check(math.abs(ov.icon1:GetAlpha() - ns.IdleAlpha()) < 1e-9 and ov.icon1:GetAlpha() == 1, "Transparency 0 %: the idle icon fully visible")
    SlashCmdList.ANTIDOTE("alpha 90")
    check(math.abs(ov.icon1:GetAlpha() - 0.1) < 1e-9, "Transparency 90 %: the idle icon almost invisible, like the squares")
    SlashCmdList.ANTIDOTE("alpha 45")
    SetAuras("raid4", { { id = 2201, type = "Magic" } })
    check(ns.nextUnit == "raid4" and not ov.icon1._desat and ov.icon1:GetAlpha() == 1 and ov.glow:IsShown(),
        "someone to cure: full colour whatever the Transparency")
    SetAuras("raid4", {})
    check(ov.icon1._desat, "and dim again once cured")
    -- value by value, the button's looks (compare_spot.lua, kept output)
    local h = io.popen("lua5.1 compare_spot.lua 2>&1")
    local now = h:read("*a")
    h:close()
    -- beta35: one button, out of combat only. Lit = the spell for the next debuff
    -- (Abolish for a disease) in a golden halo (beta37), in combat and under mind
    -- control = the idle grey.
    local f = io.open("button_baseline.txt")
    local before = f and f:read("*a")
    if f then f:close() end
    check(before and now == before, "the button's looks (lit out of combat with the right spell; grey in combat, under mind control and idle) are unchanged")
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Honest title, line of sight, what the game declares (beta26)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local ov = ns.spotOverlay
    -- 1) the button never says "nothing to cure" while the game hides the list
    SetAuras("raid3", { { id = 2601, type = "Magic" } })
    check(ns.nextUnit == "raid3" and ov.glow:IsShown() and not SpotGrey(), "out of combat: the button is lit for Voleur")
    M.hideAuraList = true
    Fight(true)
    check(ns.nextUnit == nil and SpotGrey(), "the game hides the list in combat: the button is grey")
    do
        M.mouseOver = ns.spotFrame
        ns.spotButton._scripts.OnEnter(ns.spotButton)
        local says = false
        for _, l in ipairs(_G.AntidoteTooltip._lines or {}) do if l == ns.L.BTN_BLIND then says = true end end
        check(says, "its tooltip says the game hides the debuffs and the squares show them")
        M.mouseOver = nil
        ns.spotButton._scripts.OnLeave(ns.spotButton)
    end
    SlashCmdList.ANTIDOTE("engine off")
    check(SpotGrey(), "game colours turned off: still grey")
    SlashCmdList.ANTIDOTE("engine on")
    M.hideAuraList = false
    M.advance(0.6)
    check(ns.nextUnit == "raid3" and SpotGrey(), "the list visible again in the same fight: still grey (in combat the button cannot change its target)")
    SetAuras("raid3", {})
    check(SpotGrey(), "a fight where the game shows everything: plain idle, as before")
    M.hideAuraList = true
    M.advance(0.6)
    Fight(false)
    M.hideAuraList = false
    M.advance(0.6)
    check(SpotGrey() and ns.auraListHidden, "after the fight: idle again (/anti status still remembers the hidden list)")
    -- 2) out of line of sight: the key and the spot move on for a few seconds
    SetAuras("raid2", { { id = 2602, type = "Magic" } })
    SetAuras("raid3", { { id = 2603, type = "Magic" } })
    check(ns.nextUnit == "raid2", "the tank comes first")
    M.secureClicks = {}
    AntidoteButton:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid2", "the Antidote key casts on the tank")
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid3" and AntidoteButton:GetAttribute("atd-autounit") == "raid3", "out of line of sight: the next press goes to the rogue")
    M.advance(1.5)
    check(ns.nextUnit == "raid3", "still the rogue a moment later")
    M.advance(1.6)
    check(ns.nextUnit == "raid2", "after 3 seconds, the tank comes first again")
    -- only one player to cure: they stay chosen
    SetAuras("raid3", {})
    AntidoteButton:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid2" and ns.losUntil.raid2, "the only player to cure stays chosen (nobody else to go to)")
    M.advance(3.1)
    SetAuras("raid3", { { id = 2604, type = "Magic" } })
    -- other errors, late errors, cancelled presses: nothing changes
    AntidoteButton:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 51, SPELL_FAILED_OUT_OF_RANGE)
    M.advance(0.15)
    check(ns.nextUnit == "raid2", "another error (out of range): nothing changes")
    AntidoteButton:Click("LeftButton", true)
    M.advance(1.2)
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid2", "an error more than a second after the press is someone else's: nothing changes")
    SlashCmdList.ANTIDOTE("skip add Tankou")
    M.advance(0.3)
    SetAuras("raid3", {})
    M.secureClicks = {}
    AntidoteButton:Click("LeftButton", true)
    check(#M.secureClicks == 0, "a press with nobody to cure is cancelled")
    SlashCmdList.ANTIDOTE("skip del Tankou")
    SetAuras("raid3", { { id = 2605, type = "Magic" } })
    M.advance(0.3)
    check(ns.nextUnit == "raid2", "the tank is back")
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid2", "a cancelled press is not blamed for someone else's error")
    -- a click on a square, a click on the spot
    local sq = Sq13("raid2")
    sq:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid3", "a click on the tank's square, out of line of sight: the rogue is next")
    M.advance(3.1)
    check(ns.nextUnit == "raid2", "and the tank again 3 seconds later")
    check(ns.spotButton:GetAttribute("atd-autounit") == "raid2", "the Quick dispel button aims at the tank")
    M.advance(0.3)
    ns.spotButton:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid3" and ns.spotButton:GetAttribute("atd-autounit") == "raid3",
        "a click on the button (the tank), out of line of sight: it moves to the rogue")
    M.advance(3.1)
    -- sharing between two priests: same rule
    ns.db.share = true
    M.units.raid5.class = "PRIEST"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local before = ns.nextUnit
    check(before ~= nil, "sharing: something to cure (" .. tostring(before) .. ")")
    check(before == "raid3" and ns.share.owner.raid2.unit == "raid5", "sharing: I take the rogue, the other priest the tank")
    ns:NoteCast(before)
    M.fire("UI_ERROR_MESSAGE", 50, SPELL_FAILED_LINE_OF_SIGHT)
    M.advance(0.15)
    check(ns.nextUnit == "raid3", "sharing: my rogue out of line of sight, the tank is the other priest's: no double dispel at once")
    M.advance(1.0)
    check(ns.nextUnit == "raid2", "sharing: after the usual backup delay, I back the other priest up on the tank")
    M.advance(2.0)
    check(ns.nextUnit == "raid3", "sharing: back to my rogue after 3 seconds")
    ns.db.share = false
    M.units.raid5.class = "DRUID"
    SetAuras("raid2", {})
    SetAuras("raid3", {})
    -- 3) /anti status says what the game declared during the last fight
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_SECRET_ON:sub(1, 15)) and not Has(M.printed, ns.L.STATUS_SECRET_OFF:sub(1, 15)) or ns.secretFight ~= nil,
        "no fight yet in this test: nothing new said")
    M.aurasSecret = true
    Fight(true)
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_SECRET_ON), "the game made auras secret during the fight: /anti status says so")
    M.aurasSecret = false
    Fight(true)
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_SECRET_OFF), "it did not: /anti status says so too")
    M.aurasSecret = nil
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Auras declared secret, list that looks complete (beta35, Crystal Gaze)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local stun = { id = 3501, type = "Magic", spellId = 3635, name = "Regard de cristal" }
    -- out of combat: seen (what the player saw once the basilisk was dead)
    SetAuras("raid3", { stun })
    check(St("raid3").curable and not St("raid3").hidden, "out of combat the Magic stun is a debuff to cure")
    SetAuras("raid3", {})
    -- in combat, WoW Forever: auras secret, the list readable but without the stun
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    M.printed = {}
    ns.db.debug = true
    SetAuras("raid3", { stun })
    local ids = C_UnitAuras.GetUnitAuraInstanceIDs("raid3", "HARMFUL|RAID", 40)
    check(type(ids) == "table" and #ids == 0, "(mock) the game's list looks normal and leaves the stun out")
    check(St("raid3").hidden and not St("raid3").curable, "Antidote does not believe it: the list counts as hidden")
    check(ns.listHiddenNow, "the list is known as hidden (the button stays grey, never \"nothing to cure\")")
    M.advance(0.6)
    local sq = Sq13("raid3")
    local shown = sq and sq.engineC and M.EngineVisible(sq.engineC)
    check(sq and sq.engine._shown and shown and shown._type == "Magic", "the game lights their square with the Magic colour")
    check(sq.engineC._slots[1].filter == "HARMFUL|RAID", "its slots use your filter, as out of combat (beta36)")
    -- a Magic debuff the game says you cannot remove: never lit (beta36)
    SetAuras("raid3", { { id = 2899, type = "Magic", spellId = 779001, notRaid = true } })
    M.advance(0.6)
    check(St("raid3").hidden and not (sq.engineC and M.EngineVisible(sq.engineC)), "a debuff the game says you cannot remove does not light their square")
    SetAuras("raid3", { stun })
    M.advance(0.6)
    check(M.EngineVisible(sq.engineC) ~= nil, "the stun lights it again")
    -- the probe says what each filter of the game returned
    local probed = false
    for _, l in ipairs(M.printed) do
        if tostring(l):find(ns.L.PROBE_YES, 1, true) and tostring(l):find("Voleur", 1, true) then probed = true end
    end
    check(probed, "debug probe: a line for them, auras secret = yes, with each filter's count")
    ns.db.debug = false
    -- /anti status says the game made auras secret
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_SECRET_ON), "/anti status: the game made auras secret during the fight")
    check(St("raid3").curable and not St("raid3").hidden, "after the fight: Antidote reads the list again (the stun is there)")
    M.aurasSecret, M.dropSecretAuras = nil, nil
    SetAuras("raid3", {})
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Debug: failures of game calls, key bindings button (beta35)")
do
    World13()
    M.errors = {}
    wipe(ns.fails)
    ns.db.debug = true
    M.printed = {}
    ns.Fail("C_Test.Thing", "bad argument #1")
    ns.Fail("C_Test.Thing", "bad argument #1")
    check(Has(M.printed, "C_Test.Thing") and Has(M.printed, "bad argument #1"), "debug: the first failure of a place is printed")
    local n = 0
    for _, l in ipairs(M.printed) do if tostring(l):find("C_Test.Thing", 1, true) then n = n + 1 end end
    check(n == 1, "only once per place")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, "C_Test.Thing x2"), "/anti status (debug): each place with its count")
    wipe(ns.fails)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_FAILS_NONE), "/anti status (debug): none")
    ns.db.debug = false
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_FAILS_NONE), "not shown outside debug mode")
    -- a real game call that errors is counted
    local old = C_ChatInfo.SendAddonMessage
    C_ChatInfo.SendAddonMessage = function() error("chat throttled") end
    if ns.SendRaw then ns.SendRaw("x", "RAID") end
    C_ChatInfo.SendAddonMessage = old
    -- key bindings button
    local opened
    Settings.KEYBINDINGS_CATEGORY_ID = Settings.KEYBINDINGS_CATEGORY_ID or 42
    local oldOpen = Settings.OpenToCategory
    Settings.OpenToCategory = function(id) opened = id end
    ns:OpenKeyBindings()
    M.advance(0.1)
    check(opened == Settings.KEYBINDINGS_CATEGORY_ID, "the Key bindings button opens the game's key bindings page")
    opened = nil
    M.inCombat = true
    ns:OpenKeyBindings()
    check(opened == nil, "not in combat")
    M.inCombat = false
    M.fire("PLAYER_REGEN_ENABLED")
    M.advance(0.3)
    check(opened == Settings.KEYBINDINGS_CATEGORY_ID, "after the fight it opens")
    Settings.OpenToCategory = oldOpen
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Squares coloured by the game when it hides debuffs (beta27)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local E = ns.Engine
    local function Ctr(unit) local sq = Sq13(unit) return sq and sq.engineC, sq end
    -- 1) built out of combat, the Forever way, and they never take the mouse
    local c, sq = Ctr("raid3")
    check(c ~= nil and E:Available(), "every square gets a container from the game (out of combat)")
    local log = table.concat(c._log, ",")
    check(log:match("^slot,slot,unit,enable") ~= nil, "slots first, then the unit, enabled last (Forever): " .. log)
    check(#c._slots == 2 and c._slots[1].filter == "HARMFUL|RAID" and c._slots[1].types.Magic and not c._slots[1].types.Disease
        and c._slots[2].types.Disease and not c._slots[2].types.Magic, "a priest: slot 1 = what Dispel Magic cures, slot 2 = what only the disease spell cures, Antidote's own filter")
    local b1, b2 = c._slots[1].button, c._slots[2].button
    check(b1._mouseClick == false and b1._mouseMotion == false and b2._mouseClick == false, "the game's buttons never take the mouse (clicks, tooltip and the key stay Antidote's)")
    check(b1._dtTex and b1._dtTex[1].opts.customDispelColorCurve == ns.curve, "the game paints with Antidote's own colours")
    check(b1._dtText and b1._dtText.opts.customDispelTextMap.Magic == "1" and b2._dtText.opts.customDispelTextMap.Disease == "2",
        "the game writes 1 or 2 from the debuff type: the key to press")
    check((b1._level or 0) > (b2._level or 0), "spell 1 above spell 2")
    check(sq.over and sq.text._parent == sq.over and (sq.over._level or 0) > (b1._level or 0), "names and hints stay above the game's colours")
    -- 2) out of combat, and in combat while Antidote sees: Antidote paints, as before
    SetAuras("raid3", { { id = 2701, type = "Magic" } })
    check(sq.fill._shown and not sq.engine._shown, "out of combat: Antidote's own painting (halo, ignored debuffs, \"!\")")
    Fight(true)
    check(sq.fill._shown and not sq.engine._shown, "in combat while the game shows the list: unchanged")
    -- 3) the game hides the list: the game colours the squares
    M.hideAuraList = true
    M.advance(0.6)
    local shown = M.EngineVisible(c)
    check(sq.engine._shown and not sq.fill._shown and shown and shown._type == "Magic" and shown._dtText.fs._text == "1",
        "the game hides the list: the square is lit by the game, with its \"1\"")
    check(sq._alpha == 1 and math.abs((sq.border._vc[4] or 1) - ns.IdleAlpha()) < 1e-6, "full opacity for the game's colour, the idle look on the frame only")
    check(not sq.hint1._shown and not sq.hint2._shown and not sq.glow._shown, "Antidote's own hints and halo stay off (it cannot see)")
    local _, sq4 = Ctr("raid4")
    check(sq4.engine._shown and M.EngineVisible(sq4.engineC) == nil and sq4._alpha == 1, "an idle player: game layer on, nothing lit")
    SetAuras("raid4", { { id = 2702, type = "Disease" } })
    local v4 = M.EngineVisible(sq4.engineC)
    check(v4 and v4._type == "Disease" and v4._dtText.fs._text == "2", "a disease in combat: lit by the game with \"2\" (the second key)")
    SetAuras("raid4", { { id = 2702, type = "Disease" }, { id = 2703, type = "Magic" } })
    v4 = M.EngineVisible(sq4.engineC)
    check(v4 and v4._type == "Magic" and v4._dtText.fs._text == "1", "magic and disease: the first spell's colour and \"1\" on top")
    M.units.raid4.inRange = false
    M.advance(0.6)
    check(sq4._alpha == 0.35, "out of range: the square is dimmed (range stays readable in combat)")
    M.units.raid4.inRange = true
    -- the keys still work: hover the lit square
    M.secureClicks = {}
    M.cursorOver = sq4
    AntidoteButton2:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid4", "key 2 over a game-lit square casts on them")
    M.cursorOver = nil
    -- 4) roster change in combat: nothing touched until the fight ends
    local built = E.built
    M.units.raid7 = U("Nouveau", "PALADIN", "HEALER")
    M.units.raid7.inRange = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.3)
    check(#M.blocked == 0, "roster change in combat: no container created, retargeted or enabled (a client error there): " .. table.concat(M.blocked, " | "))
    M.hideAuraList = false
    Fight(false)
    M.advance(0.3)
    check(#M.blocked == 0 and Sq13("raid7") and Sq13("raid7").engineC, "after the fight the newcomer's square gets its game layer")
    check(E.built - built <= 1, "existing squares are retargeted, not rebuilt (frames are never freed): " .. (E.built - built))
    -- 5) an encounter between two pulls: refused, done after the next fight
    M.encounter = true
    M.units.raid8 = U("Tardif", "HUNTER", "DAMAGER")
    M.units.raid8.inRange = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.3)
    local sq8 = Sq13("raid8")
    check(#M.blocked == 0 and sq8 and sq8.engineUnit ~= "raid8", "during an encounter, nothing is built or retargeted")
    M.hideAuraList = true
    Fight(true)
    check(not sq8.engine._shown, "a square whose container still follows someone else never shows the game layer")
    M.hideAuraList = false
    M.encounter = false
    Fight(false)
    check(sq8.engineC ~= nil and sq8.engineUnit == "raid8", "done once the fight is over")
    -- 6) settings that change the slots: rebuilt out of combat, reused when back
    built = E.built
    SlashCmdList.ANTIDOTE("filter all")
    M.advance(0.3)
    c = Ctr("raid3")
    check(#c._slots == 3 and c._slots[3].types.Curse and c._slots[3].types.Poison and not c._slots[3].button._dtText
        and c._slots[1].filter == "HARMFUL|DISPELLABLE",
        "/anti filter all: every dispellable debuff, a third slot for what you cannot cure (colour only, no key)")
    local afterAll = E.built
    SlashCmdList.ANTIDOTE("filter mine")
    M.advance(0.3)
    check(#Ctr("raid3")._slots == 2 and E.built == afterAll, "back to mine: the earlier containers are reused, none built")
    -- 7) the switch, and a client without the game's containers
    SlashCmdList.ANTIDOTE("engine off")
    M.advance(0.3)
    local parked = true
    for _, x in ipairs(ns.squares) do if x.engineC and x.engineC._enabled then parked = false end end
    check(parked and ns.db.engine == false, "/anti engine off: every container stops listening")
    M.hideAuraList = true
    Fight(true)
    check(not sq.engine._shown, "turned off: the squares stay dark while the game hides the list, as before")
    M.hideAuraList = false
    Fight(false)
    SlashCmdList.ANTIDOTE("engine on")
    M.advance(0.3)
    check(Ctr("raid3")._enabled, "/anti engine on: listening again")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_ENGINE_ON:match("^[^%%]+")), "/anti status says the game's colours are ready")
    M.engineEnabled = false
    E:ResetProbe()
    check(E:Available() == false, "a client without AuraContainer: detected, no error")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_ENGINE_OFF), "/anti status says so")
    -- beta36: the game hides debuffs and no square can show its colours: said once
    check(not E.warned, "with the game's colours ready, no warning was ever printed")
    local function Warnings()
        local n = 0
        for _, l in ipairs(M.printed) do if tostring(l):find(ns.L.ENGINE_MISSING, 1, true) then n = n + 1 end end
        return n
    end
    M.printed = {}
    M.aurasSecret = true
    Fight(true)
    M.advance(0.6)
    check(Warnings() == 1, "a fight where the game hides debuffs: the chat says the squares will stay dark")
    Fight(false)
    Fight(true)
    M.advance(0.6)
    check(Warnings() == 1, "only once per session")
    Fight(false)
    E.warned = nil
    SlashCmdList.ANTIDOTE("engine off")
    M.printed = {}
    Fight(true)
    M.advance(0.6)
    check(Warnings() == 0, "turned off by you (/anti engine off): no warning")
    Fight(false)
    SlashCmdList.ANTIDOTE("engine on")
    E.warned = nil
    M.aurasSecret = false
    M.engineEnabled = true
    E:ResetProbe()
    E:RefreshAll()
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Event tables in combat")
do
    -- In combat the game makes the tables an event carries secret; Antidote never
    -- reads them (UNIT_AURA's updateInfo included), so no field is ever tested.
    local payload = { isFullUpdate = false, addedAuras = { { auraInstanceID = 901, spellId = 6136 } },
                      updatedAuraInstanceIDs = { 901 }, removedAuraInstanceIDs = { 900 } }
    M.inCombat = true
    local ok, err = pcall(M.fire, "UNIT_AURA", "raid2", payload)
    check(ok, "UNIT_AURA in combat, with a secret updateInfo: no field read unchecked " .. tostring(err or ""))
    -- the test client itself: a field read and tested without issecretvalue fails
    local probe = CreateFrame("Frame")
    probe:RegisterEvent("TEST_PAYLOAD")
    probe:SetScript("OnEvent", function(_, _, info) if info.flag then return end end)
    ok, err = pcall(M.fire, "TEST_PAYLOAD", { flag = true })
    check(not ok and tostring(err):find("field flag read in combat without issecretvalue", 1, true),
        "test client: an unchecked field read in combat fails the test")
    probe:SetScript("OnEvent", function(_, _, info) if issecretvalue(info.flag) then return end end)
    check(pcall(M.fire, "TEST_PAYLOAD", { flag = true }), "test client: a field asked about first is fine")
    M.inCombat = false
    probe:SetScript("OnEvent", function(_, _, info) if info.flag then return end end)
    check(pcall(M.fire, "TEST_PAYLOAD", { flag = true }), "test client: out of combat the same table is readable")
    probe:UnregisterEvent("TEST_PAYLOAD")
end
