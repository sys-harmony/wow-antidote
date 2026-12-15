-- Antidote tests - Your target outside the group (Outside.lua), and special names everywhere.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, World13, SetAuras, Fight, Has, St, Sq13, U =
    T.M, T.ns, T.check, T.section, T.World13, T.SetAuras, T.Fight, T.Has, T.St, T.Sq13, T.U

local function Target(unit)
    M.targetUnit = unit
    M.fire("PLAYER_TARGET_CHANGED")
end
local function Stranger(id, name, class, auras, extra)
    local u = U(name, class, nil, { inRange = true, auras = auras })
    for k, v in pairs(extra or {}) do u[k] = v end
    M.units[id] = u
end
local function Macro(unit, spell) return "/stopcasting\n/cast [@" .. unit .. "] " .. spell end
local function NoErrors(what)
    check(#M.errors == 0 and #M.blocked == 0, what .. ": no error, nothing blocked: "
        .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("A square for your target outside the group")
do
    World13()
    local secretBefore = M.aurasSecret
    M.errors, M.blocked, M.aurasSecret = {}, {}, true
    ns.db.grid.showNames = false
    local s1, s2 = ns:SlotSpell(1), ns:SlotSpell(2)
    local sq = ns.outsideSquare
    check(sq and sq:GetAttribute("unit") == "target" and not sq:IsShown(), "it exists, aims at your target, and is hidden without one")

    -- 1) out of combat: shown when there is something to cure
    Stranger("walker", "Élîsa", "MAGE", { { id = 5001, type = "Magic", spellId = 13323, name = "Métamorphose" } }, { surname = "Ñandú" })
    Stranger("clean", "Passant", "ROGUE", {})
    M.sounds = {}
    Target("walker")
    check(sq:IsVisible() and sq.fill:IsShown() and sq:GetAlpha() == 1, "a cursed stranger: the square lights at once")
    check(ns.nextUnit == nil and ns.curableCount == 0, "never the Quick dispel button's choice, never counted")
    M.advance(1)
    check(#M.sounds == 0, "and no sound")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    sq:Click("RightButton", true)
    local l, r = M.secureClicks[1], M.secureClicks[2]
    check(l and l.unit == "target" and l.macro == Macro("target", s1), "left click: spell 1 on your target")
    check(r and r.unit == "target" and r.macro == Macro("target", s2), "right click: spell 2")
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    local lines = _G.AntidoteTooltip._lines
    check(Has(lines, "Élîsa Ñandú | " .. ns.L.TIER_OUTSIDE) and Has(lines, "Métamorphose") and not Has(lines, ns.L.TIP_PVP), "tooltip: who, outside the group, what they have")
    local help = _G.AntidoteHelpTooltip._lines
    check(Has(help, s1) and Has(help, s2) and not Has(help, ns.L.HELP_TARGET), "help: both clicks, no \"target\" line (it is your target)")
    M.units.walker.pvp = true
    sq._scripts.OnEnter(sq)
    check(Has(_G.AntidoteTooltip._lines, ns.L.TIP_PVP), "flagged for PvP: the tooltip warns you")
    M.units.player.pvp = true
    sq._scripts.OnEnter(sq)
    check(not Has(_G.AntidoteTooltip._lines, ns.L.TIP_PVP), "not when you are flagged already")
    M.units.player.pvp = nil
    -- cured under the mouse: it stays until the mouse leaves, so a second click hits nothing else
    SetAuras("walker", {})
    M.fire("UNIT_AURA", "target")
    M.advance(0.2)
    check(sq:IsShown() and not sq.fill:IsShown(), "cured: the square goes out, but stays under the mouse")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    M.advance(0.6)
    check(not sq:IsShown(), "and hides once the mouse has left")
    M.units.walker.auras = { { id = 5002, type = "Disease", name = "Peste" } }
    M.fire("UNIT_AURA", "target")
    M.advance(0.15)
    check(sq:IsShown() and sq.hint2:IsShown(), "a disease lands on them: back, with a 2")

    -- 2) who does not get it
    Target("clean")
    check(not sq:IsShown(), "a stranger with nothing to cure: no square")
    SetAuras("raid4", { { id = 5003, type = "Magic" } })
    Target("raid4")
    M.advance(0.6)
    check(not sq:IsShown() and Sq13("raid4").fill:IsShown(), "a group member: their own square only")
    SetAuras("raid4", {})
    Stranger("enemy", "Méchant", "MAGE", { { id = 5004, type = "Magic" } }, { hostile = true, friendly = false })
    Target("enemy")
    check(not sq:IsShown(), "an enemy: no square")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    check(not M.secureClicks[1] or M.secureClicks[1].type == nil or M.secureClicks[1].spell == nil and M.secureClicks[1].macro == nil, "and its click would do nothing")
    M.units.walker.dead = true
    Target("walker")
    check(not sq:IsShown(), "a dead one: no square")
    M.units.walker.dead = nil
    Target(nil)
    check(not sq:IsShown() and ns.unitInfo.target == nil, "no target: no square")

    -- 3) in combat: the game shows it and colours it
    M.units.walker.auras = { { id = 5005, type = "Magic", name = "Métamorphose" } }
    M.units.clean.auras = {}
    Fight(true)
    check(not sq:IsShown(), "in combat without a target: hidden")
    Target("walker")
    M.advance(0.1)
    check(sq:IsVisible() and sq:GetAlpha() == 1 and sq.engine:IsShown(), "a friend outside the group: shown, coloured by the game")
    check(M.EngineVisible(sq.engineC) and M.EngineVisible(sq.engineC)._type == "Magic", "with the colour of what they have")
    local updates = sq.engineC._updates or 0
    Target("clean")
    M.advance(0.1)
    check(sq:IsVisible() and sq.engineC._updates == updates + 1 and not M.EngineVisible(sq.engineC), "another one: the game reads again, nothing left of the first")
    Target("raid4")
    check(not sq:IsShown(), "a group member: hidden")
    Target("enemy")
    check(not sq:IsShown(), "an enemy: hidden")
    Target("walker")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].macro == Macro("target", s1), "its click casts in combat too")
    Fight(false)
    check(sq:IsShown() and sq.fill:IsShown() and not sq.engine:IsShown(), "after the fight Antidote reads them itself again")
    NoErrors("target square")

    -- 4) place: beside the button, off the members' squares, inside the screen
    local function X(f) return f._points[1][4], f._points[1][5] end
    local bx = X(ns.spotFrame)
    local ox, oy = X(sq)
    check(ox > bx + ns.spotFrame._w and sq._w == ns.squares[1]._w, "on the right of the Quick dispel button, the size of a square")
    local rowTop = select(2, X(ns.squares[1]))
    check(oy - sq._h > rowTop, "above the members' squares")
    local point = ns.db.grid.point
    ns.db.grid.point = { "TOP", "BOTTOMLEFT", UIParent:GetWidth() - 25, 400 }
    ns:LayoutGrid()
    check(X(sq) + sq._w < X(ns.spotFrame), "at the right edge of the screen: on the left of the button")
    ns.db.grid.point = point
    ns:SetSpotEnabled(false)
    ox, oy = X(sq)
    local last = ns.squares[#ns.roster]
    check(ox > X(last) + last._w and oy == select(2, X(ns.squares[1])), "without the button: at the end of the first row")
    ns:SetSpotEnabled(true)

    -- 5) the option
    ns:ToggleConfig(true)
    ns:SetOutside(false)
    check(not sq:IsShown() and ns.unitInfo.target == nil and M.drivers[sq] == nil and sq.engineParked, "option off: gone, nothing read any more")
    M.advance(1)
    Fight(true)
    check(not sq:IsShown(), "in combat either")
    Fight(false)
    ns:SetOutside(true)
    check(sq:IsShown() and M.drivers[sq] ~= nil and not sq.engineParked, "back on")
    ns:ToggleConfig(false)
    -- turned off in the middle of a fight: invisible at once, removed after it
    Fight(true)
    ns:SetOutside(false)
    check(sq:GetAlpha() == 0, "turned off in combat: invisible at once")
    Fight(false)
    check(not sq:IsShown(), "and gone after the fight")
    ns:SetOutside(true)

    -- 6) solo, yourself as the target: your own square is enough
    M.raid = false
    local me = M.units.player
    M.units = { player = me, walker = M.units.walker }
    me.auras = { { id = 5006, type = "Magic" } }
    M.fire("GROUP_ROSTER_UPDATE")
    Target("player")
    M.advance(0.6)
    check(not sq:IsShown() and ns.nextUnit == "player", "solo, targeting yourself: no second square")
    Target("walker")
    check(sq:IsShown(), "solo, a stranger: the square")
    me.auras = {}
    -- they join the group while targeted
    M.party, M.partyList = true, { "party1" }
    M.units.party1 = M.units.walker
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    check(not sq:IsShown() and Sq13("party1") ~= nil, "they join the group: their own square takes over")
    M.party, M.partyList = false, {}
    Target(nil)
    NoErrors("option, place, solo")
    M.aurasSecret = secretBefore
end

section("Antidote keys on someone outside the group")
do
    World13()
    M.errors, M.blocked = {}, {}
    local s1, s2 = ns:SlotSpell(1), ns:SlotSpell(2)
    local sq = ns.outsideSquare
    local function Press(button)
        M.secureClicks = {}
        button:Click("LeftButton", true)
        return M.secureClicks[#M.secureClicks]
    end
    Stranger("sick", "Malade", "ROGUE", { { id = 5010, type = "Disease", name = "Peste" } })
    Stranger("cursed", "Maudit", "ROGUE", { { id = 5011, type = "Magic", name = "Lenteur" } })
    -- under the mouse, out of combat: the spell for what they have
    M.mouseoverUnit = "sick"
    local c = Press(AntidoteButton)
    check(c and c.unit == "mouseover" and c.macro == Macro("mouseover", s2), "key 1 on a sick stranger under the mouse: the disease spell")
    M.mouseoverUnit = "cursed"
    c = Press(AntidoteButton)
    check(c and c.macro == Macro("mouseover", s1), "on a slowed one: Dispel Magic")
    -- your group comes first
    SetAuras("raid4", { { id = 5012, type = "Magic" } })
    c = Press(AntidoteButton)
    check(c and c.unit == "raid4", "someone of your group has a debuff: they come first")
    SetAuras("raid4", {})
    -- your target
    M.mouseoverUnit = nil
    Target("sick")
    c = Press(AntidoteButton)
    check(c and c.unit == "target" and c.macro == Macro("target", s2), "your sick target: the disease spell")
    -- an ignored debuff does not choose the spell
    ns:IgnoreAdd("Lenteur")
    M.units.sick.auras = { { id = 5013, type = "Magic", name = "Lenteur" }, { id = 5014, type = "Disease", name = "Peste" } }
    c = Press(AntidoteButton)
    check(c and c.macro == Macro("target", s2), "an ignored debuff does not choose the spell")
    ns:HandleIgnoreCommand("del", "Lenteur")
    -- in combat: what was read before the fight is not used
    Fight(true)
    c = Press(AntidoteButton)
    check(c and c.macro == Macro("target", s1), "in combat key 1 is spell 1, whatever was read before")
    c = Press(AntidoteButton2)
    check(c and c.macro == Macro("target", s2), "and key 2 spell 2")
    -- the mouse on the square
    M.cursorOver = sq
    M.mouseoverUnit = "cursed"
    c = Press(AntidoteButton2)
    check(c and c.unit == "target" and c.macro == Macro("target", s2), "with the mouse on the square, a key is a click on it")
    M.cursorOver, M.mouseoverUnit = nil, nil
    Fight(false)
    Target(nil)
    NoErrors("keys")
end

section("Special names: keys and sharing")
do
    World13()
    M.errors, M.blocked = {}, {}
    M.units.raid1.name, M.units.raid1.surname = "Ekaterina", "Turangalîla"
    M.units.raid5 = U("Ярослав", "PRIEST", "HEALER", { surname = "Ёлкин", inRange = true })
    M.units.raid3.name, M.units.raid3.surname = "홍길동전기", nil
    M.units.raid4.name, M.units.raid4.surname = "Jean-Loup", "D'Arc"
    ns.db.share = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    M.units.raid3.auras = { { id = 5020, type = "Magic" } }
    M.units.raid4.auras = { { id = 5021, type = "Magic" } }
    M.fire("UNIT_AURA", "raid3")
    M.fire("UNIT_AURA", "raid4")
    M.advance(0.3)
    local a, b = ns.share.owner and ns.share.owner.raid3, ns.share.owner and ns.share.owner.raid4
    check(ns.share.count == 2 and a and b and a ~= b, "two priests with accented and Cyrillic names: one player each")
    local mine = a and a.isPlayer and "raid3" or "raid4"
    check(ns.nextUnit == mine, "you are sent to yours")
    M.secureClicks = {}
    AntidoteButton:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(c and c.unit == mine and c.macro == Macro(mine, ns:SlotSpell(1)), "the key too, by group slot, never by name")
    Fight(true)
    for _, unit in ipairs({ "raid3", "raid4", "raid5" }) do
        M.cursorOver = Sq13(unit)
        M.secureClicks = {}
        AntidoteButton:Click("LeftButton", true)
        c = M.secureClicks[#M.secureClicks]
        check(c and c.macro == Macro(unit, ns:SlotSpell(1)), "in combat, the key on the square of " .. tostring(ns.unitInfo[unit].name))
    end
    M.cursorOver = nil
    Fight(false)
    check(St("raid3").curable and St("raid4").curable, "both still seen after the fight")
    ns.db.share = false
    World13()
    NoErrors("special names")
end
