-- Antidote tests - Other classes, the square tooltip, /anti status, party and solo play, pets.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U = T.M, T.ns, T.check, T.section, T.U

section("Other classes")
local function Reload(class, known, types)
    M.units.player.class = class
    M.units.raid1.class = class
    M.known = {}
    for _, id in ipairs(known) do M.known[id] = true end
    M.playerTypes = types
    ns.playerClass = class
    ns:DetectSpells()
    return ns:SlotSpell(1), ns:SlotSpell(2)
end
local s1, s2 = Reload("MAGE", { 475 }, { Curse = true })
check(s1 == "Délivrance de la malédiction mineure" and s2 == nil, "mage: Remove Lesser Curse only")
do -- one spell: one help line, key 1 only even with key 2 bound
    M.bindings = { ["CTRL-D"] = "CLICK AntidoteButton:LeftButton", ["CTRL-F"] = "CLICK AntidoteButton2:LeftButton" }
    ns:ShowHelpTip(nil)
    local hl = _G.AntidoteHelpTooltip._lines or {}
    check(#hl == 1 and hl[1] == ns.L.HELP_CLICK .. " / CTRL-D | Délivrance de la malédiction mineure",
        "mage help: one line 'Click / key 1', key 2 not shown")
    ns:HideHelpTip()
    M.bindings = {}
end
s1, s2 = Reload("DRUID", { 2782, 8946, 2893 }, { Curse = true, Poison = true })
check(s1 == "Délivrance de la malédiction" and s2 == "Abolir le poison", "druid: Remove Curse + Abolish Poison")
ns.db.preferAbolish = false
s1, s2 = Reload("DRUID", { 2782, 8946, 2893 }, { Curse = true, Poison = true })
check(s2 == "Guérison du poison", "druid: Cure Poison when Abolish is not preferred")
ns.db.preferAbolish = true
s1, s2 = Reload("PALADIN", { 1152, 4987 }, { Magic = true, Poison = true, Disease = true })
check(s1 == "Épuration" and s2 == nil, "paladin: Cleanse covers everything")
s1, s2 = Reload("PALADIN", { 1152 }, { Poison = true, Disease = true })
check(s1 == "Purification", "low level paladin: Purify")
s1, s2 = Reload("SHAMAN", { 526, 2870 }, { Poison = true, Disease = true })
check(s1 == "Guérison du poison" and s2 == "Guérison des maladies", "shaman: Cure Poison + Cure Disease")
s1, s2 = Reload("WARRIOR", {}, {})
check(s1 == nil, "warrior: nothing")
SlashCmdList.ANTIDOTE("spell1 Dissipation de la magie")
check(ns:SlotSpell(1) == "Dissipation de la magie", "manual override")
SlashCmdList.ANTIDOTE("spell reset")

section("Tooltip")
M.mouseOver = ns.squares[1]
ns.squares[1]._scripts.OnEnter(ns.squares[1])
check(_G.AntidoteTooltip and AntidoteTooltip:IsShown() and #(AntidoteTooltip._lines or {}) >= 2, "private tooltip filled at once, like Decursive")
ns.squares[1]._scripts.OnLeave(ns.squares[1])
M.mouseOver = nil
check(not AntidoteTooltip:IsShown(), "hidden when the mouse leaves")
check(#M.errors == 0, "no errors from tooltip")

section("Status / misc")
M.printed = {}
SlashCmdList.ANTIDOTE("status")
check(#M.printed >= 7, "status prints")
SlashCmdList.ANTIDOTE("help")
SlashCmdList.ANTIDOTE("")
check(_G.AntidoteConfig and AntidoteConfig:IsShown(), "config window opens")
do
    local labels = {}
    for i, key in ipairs(ns.PROFILE_ORDER) do
        local t = ns.L["PROFILE_" .. key .. "_BTN"]
        labels[i] = t
        check(t ~= ("PROFILE_" .. key .. "_BTN") and #t <= 12, "short button label for profile " .. key)
    end
end
SlashCmdList.ANTIDOTE("profile custom")
check(ns.db.profile == "custom", "custom profile")
SlashCmdList.ANTIDOTE("reset")
check(ns.db.profile == "smart", "reset restores defaults")
check(ns.db.filterMode == "mine", "default filter: debuffs I can dispel")
SlashCmdList.ANTIDOTE("filter raid")
check(ns.db.filterMode == "mine", "old filter name maps to mine")
SlashCmdList.ANTIDOTE("filter all")
check(ns.db.filterMode == "all", "filter all")
SlashCmdList.ANTIDOTE("filter mine")
check(ns.db.filterMode == "mine", "filter mine")

section("Party / solo")
M.raid = false
M.party = true
M.units = {
    player = U("Moi", "PRIEST", nil),
    party1 = U("Guerrier", "WARRIOR", nil),
    party2 = U("Mage", "MAGE", nil),
}
M.partyList = { "party1", "party2" }
M.known = { [527] = true, [552] = true }
M.playerTypes = { Magic = true, Disease = true }
ns.playerClass = "PRIEST"
M.units.player.class = "PRIEST"
ns:DetectSpells()
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
check(#ns.roster == 3, "party: 3 units")
check(ns.roster[1].name == "Moi", "no roles: priest counted as healer (smart profile: tanks first, none tagged)")
SlashCmdList.ANTIDOTE("tank add Guerrier")
check(ns.roster[1].name == "Moi" and ns.roster[2].name == "Guerrier", "forced tank goes first after yourself")
SlashCmdList.ANTIDOTE("tank clear")

-- Solo: just the player
M.party = false
M.units = { player = U("Moi", "PRIEST", nil) }
M.partyList = {}
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
check(#ns.roster == 1 and ns.roster[1].unit == "player", "solo: the grid shows your own square")
M.units.player.auras = { { id = 901, type = "Magic" } }
M.units.player.inRange = true
M.fire("UNIT_AURA", "player")
M.advance(0.6)
check(ns.nextUnit == "player", "solo: your own debuff is next")

-- Solo, the block is just as wide as what it shows (beta30)
do
    local g = _G.AntidoteGrid
    local gpx = ns.OnePixel(g)
    local inner = ns:SpotActive() and ns.spotFrame._w or ns.squares[1]._w
    check(math.abs(g:GetWidth() - (2 * ns.Pixels(4, gpx, 1) * gpx + inner)) < 1e-6,
        "solo: the block is as wide as its button (or its one square), with its padding")
end
M.units.player.auras = nil
M.fire("UNIT_AURA", "player")
M.advance(0.6)

section("Pets")
check(ns.db.includePets == true, "pets are included by default")
M.party = true
M.units = {
    player = U("Moi", "PRIEST", nil),
    party1 = U("Chasseur", "HUNTER", nil),
    partypet1 = U("Loup", "HUNTER", nil),
}
M.partyList = { "party1" }
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
local petIndex
for i, info in ipairs(ns.roster) do if info.unit == "partypet1" then petIndex = i end end
check(petIndex == #ns.roster, "hunter pet listed, after the players")
-- (the test world switched classes earlier without the SPELLS_CHANGED the game sends)
M.fire("SPELLS_CHANGED")
do
    local petSq, playerSq
    for _, sq in ipairs(ns.squares) do
        if sq:GetAttribute("unit") == "partypet1" then petSq = sq end
        if sq:GetAttribute("unit") == "party1" then playerSq = sq end
    end
    local size, spacing, cols = ns.db.grid.size, ns.db.grid.spacing, ns.db.grid.columns
    local want = math.floor(size * 0.8 + 0.5)
    check(petSq and playerSq and petSq._w == want and petSq._h == want and playerSq._w == size and playerSq._h == size,
        ("pet squares are smaller, like in Decursive (pet %s px, player %s px)"):format(tostring(petSq and petSq._w), tostring(playerSq and playerSq._w)))
    local p = petSq and petSq._points[1]
    local col, row = (petIndex - 1) % cols, math.floor((petIndex - 1) / cols)
    local inset = math.floor((size - want) / 2)
    -- the squares start below the decurse button (1.8 squares, padding above and below)
    local top = ns.db.spot.enabled and (4 + math.floor(size * 1.8 + 0.5) + 4) or 4
    check(p and p[4] == 4 + col * (size + spacing) + inset and p[5] == -(top + row * (size + spacing) + inset),
        "the pet square sits in the middle of its cell")
    check(petSq and petSq:GetAttribute("type1") == "macro" and petSq:GetAttribute("spell1") ~= nil
        and petSq:GetAttribute("macrotext1") == "/stopcasting\n/cast [@partypet1] " .. petSq:GetAttribute("spell1")
        and petSq:GetAttribute("unit") == "partypet1", "a pet square still casts the dispel on the pet")
    M.secureClicks = {}
    petSq:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(c and c.frame == petSq and c.unit == "partypet1", "clicking the (smaller) pet square dispels the pet")
end
M.units.partypet1.auras = { { id = 902, type = "Disease" } }
M.units.partypet1.inRange = true
M.fire("UNIT_AURA", "partypet1")
M.advance(0.6)
check(ns.nextUnit == "partypet1", "a debuffed pet is next when no player needs curing")
M.units.party1.auras = { { id = 903, type = "Magic" } }
M.units.party1.inRange = true
M.fire("UNIT_AURA", "party1")
M.advance(0.6)
check(ns.nextUnit == "party1", "players still come before pets")
SlashCmdList.ANTIDOTE("pets off")
M.advance(0.6)
petIndex = nil
for i, info in ipairs(ns.roster) do if info.unit == "partypet1" then petIndex = i end end
check(petIndex == nil, "/anti pets off removes pets")
SlashCmdList.ANTIDOTE("pets on")
