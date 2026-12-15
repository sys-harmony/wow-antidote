-- Antidote tests - Debug mode, the alert sound, Alt + drag, pixel-perfect squares.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U = T.M, T.ns, T.check, T.section, T.U

section("Debug mode")
M.raid, M.party = false, true
M.inCombat = false
M.units = {
    player = U("Moi", "PRIEST", nil),
    party1 = U("Guerrier", "WARRIOR", nil),
    party2 = U("Mage", "MAGE", nil),
}
M.partyList = { "party1", "party2" }
M.known = { [527] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
ns.playerClass = "PRIEST"
ns:DetectSpells()
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
local function CountPrinted(text)
    local n = 0
    for _, line in ipairs(M.printed) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
check(ns.db.debug == false, "debug is off by default")
SlashCmdList.ANTIDOTE("debug on")
check(ns.db.debug == true, "/anti debug on")
M.printed = {}
-- a disease the game does not count as curable by the player (what Decursive showed?)
M.units.party1.auras = { { id = 950, type = "Disease", name = "Peste", notRaid = true },
                         { id = 953, type = "Poison", name = "Venin" } }
M.fire("UNIT_AURA", "party1")
M.advance(0.6)
check(CountPrinted("Peste") == 1, "debug: a curable-type debuff the game hides is reported")
check(CountPrinted("Venin") == 0, "debug: a poison (not a priest type) is not reported")
M.advance(1.2)
check(CountPrinted("Peste") == 1, "debug: reported only once")
-- in combat: types are hidden, checked after the fight
M.units.party1.auras = nil
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.units.party2.auras = { { id = 951, type = "Disease", name = "Fievre", notRaid = true },
                         { id = 952, type = "Poison", name = "Morsure" } }
M.fire("UNIT_AURA", "party2")
M.advance(0.6)
check(CountPrinted("Fievre") == 0, "debug: nothing printed during the fight")
M.units.party2.auras = { { id = 951, type = "Disease", name = "Fievre", notRaid = true } }
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
M.advance(0.1)
check(CountPrinted("Fievre") == 1, "debug: after the fight, the hidden disease is reported")
check(CountPrinted(ns.L.DEBUG_GONE:format(1)) == 1, "debug: one expired debuff of unknown type is counted")
-- a friendly target outside the group
M.units.party2.auras = nil
M.units.escort = U("Kernobee", "WARRIOR", nil)
M.units.escort.auras = { { id = 960, type = "Magic", name = "Filet" } }
M.targetUnit = "escort"
M.advance(0.6)
check(CountPrinted("Kernobee") == 0, "debug: a friendly target outside the group has its square, nothing to report")
ns:SetOutside(false)
M.advance(0.6)
check(CountPrinted("Kernobee") == 1, "debug: with that square turned off, it is reported")
ns:SetOutside(true)
M.targetUnit = nil
M.units.escort = nil
SlashCmdList.ANTIDOTE("debug off")
check(ns.db.debug == false, "/anti debug off")
check(#M.errors == 0, "no Lua errors in debug mode: " .. table.concat(M.errors, " | "))

section("Alert sound")
M.raid, M.party = false, true
M.inCombat = false
M.targetUnit = nil
M.units = {
    player = U("Moi", "PRIEST", nil),
    party1 = U("Roc", "WARRIOR", "TANK"),
    party2 = U("Magus", "MAGE", nil),
}
for _, u in pairs(M.units) do u.inRange = true end
M.partyList = { "party1", "party2" }
M.known = { [527] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
ns.playerClass = "PRIEST"
ns:DetectSpells()
M.fire("GROUP_ROSTER_UPDATE")
local function Rings() return #M.sounds end
local function Last() return M.sounds[#M.sounds] or {} end
local function Quiet(t)
    for _, u in pairs(M.units) do u.auras = {} end
    M.fire("UNIT_AURA")
    M.advance(t or 3.5)
end
local function Debuff(unit, id, kind)
    M.units[unit].auras = { { id = id, type = kind or "Magic" } }
    M.fire("UNIT_AURA", unit)
    M.advance(0.2)
end
Quiet(4)
check(ns.db.sound == true and ns.db.soundChoice == "alarm", "sound on by default: the alarm clock")
local b = Rings()
Debuff("party1", 11)
check(Rings() == b + 1 and Last().kit == 12889 and Last().channel == "Master",
    "something to cure: one ring (the alarm clock, Master channel)")
Debuff("party2", 12, "Disease")
check(Rings() == b + 1, "a second debuff while you are still curing: no new ring (one ring per wave)")
Quiet()
b = Rings()
Debuff("party2", 13)
check(Rings() == b + 1, "a new wave after a quiet moment: rings again")
for _, u in pairs(M.units) do u.auras = {} end
M.fire("UNIT_AURA")
M.advance(0.3)
Debuff("party1", 14)
check(Rings() == b + 1, "never twice within 3 seconds")
Quiet()
b = Rings()
M.units.party1.inRange = false
Debuff("party1", 15)
check(Rings() == b, "out of range: no ring yet")
M.units.party1.inRange = true
M.advance(0.6)
check(Rings() == b + 1, "back in range: rings")
Quiet()
b = Rings()
M.units.player.dead = true
Debuff("party1", 16)
check(Rings() == b, "dead: no ring")
M.units.player.dead = false
Quiet()
b = Rings()
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
Debuff("party2", 17)
check(Rings() == b + 1, "rings in combat too")
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
Quiet()
SlashCmdList.ANTIDOTE("sound off")
check(ns.db.sound == false, "/anti sound off")
b = Rings()
Debuff("party1", 18)
check(Rings() == b, "sound off: silent")
SlashCmdList.ANTIDOTE("sound on")
check(ns.db.sound == true, "/anti sound on")
-- choices: each one plays once when chosen, so you hear it
b = Rings()
SlashCmdList.ANTIDOTE("sound ping")
check(ns.db.soundChoice == "ping" and Rings() == b + 1 and Last().kit == 3175 and Last().channel == "Master",
    "/anti sound ping: chosen and played once")
Quiet()
b = Rings()
Debuff("party2", 19)
check(Rings() == b + 1 and Last().kit == 3175, "the next alert uses the chosen sound")
SlashCmdList.ANTIDOTE("sound alarm")
check(Last().kit == 12889, "/anti sound alarm: the alarm clock")
SlashCmdList.ANTIDOTE("sound raid")
check(Last().kit == 8959, "/anti sound raid: the raid warning")
SlashCmdList.ANTIDOTE("sound bell")
check(Last().file == 566027 and ns.db.soundChoice == "bell", "/anti sound bell: the tribal bell")
SlashCmdList.ANTIDOTE("sound file 569593")
check(ns.db.soundChoice == "file" and ns.db.soundFile == 569593 and Last().file == 569593, "/anti sound file <FileDataID>")
SlashCmdList.ANTIDOTE("sound file Interface/AddOns/MyPack/ding.ogg")
check(ns.db.soundFile == "Interface\\AddOns\\MyPack\\ding.ogg" and Last().file == "Interface\\AddOns\\MyPack\\ding.ogg",
    "/anti sound file <path> (slashes accepted)")
b = Rings()
SlashCmdList.ANTIDOTE("sound file nonsense")
check(ns.db.soundFile == "Interface\\AddOns\\MyPack\\ding.ogg" and Rings() == b, "a bad file name is refused")
SlashCmdList.ANTIDOTE("sound bell")
ns:CycleSound(1)
check(ns.db.soundChoice == "ping", "next sound after the bell: the ping")
ns:CycleSound(-1)
ns:CycleSound(-1)
check(ns.db.soundChoice == "alarm", "the alarm clock comes first in the list")
ns:CycleSound(-1)
check(ns.db.soundChoice == "file", "the arrows wrap around (your file comes last)")
SlashCmdList.ANTIDOTE("sound bell")
SlashCmdList.ANTIDOTE("sound decursive")
check(ns.db.soundChoice == "bell", "there is no 'decursive' sound: the choice does not change")
SlashCmdList.ANTIDOTE("sound")
check(#M.errors == 0, "no Lua errors in sound commands: " .. table.concat(M.errors, " | "))
-- Decursive installed or not: always the chosen sound (the bell by default)
M.addons.Decursive = true
Quiet()
b = Rings()
Debuff("party1", 20)
check(Rings() == b + 1 and Last().file == 566027, "Decursive installed: still the tribal bell (Antidote never uses Decursive's sound)")
M.addons.Decursive = nil
-- a "decursive" setting saved by the beta11 test build falls back to the bell
ns.db.soundChoice = "decursive"
Quiet()
b = Rings()
Debuff("party2", 21)
check(Rings() == b + 1 and Last().kit == 12889, "an old 'decursive' setting plays the alarm clock")
SlashCmdList.ANTIDOTE("sound bell")
-- sharing: only your share of the work rings
M.raid, M.party = true, false
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER"),
    raid2 = U("Brume", "PRIEST", "HEALER"),
    raid3 = U("Cendre", "PRIEST", "HEALER"),
    raid4 = U("Roc", "WARRIOR", "TANK"),
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid3
ns.db.share = true
M.fire("GROUP_ROSTER_UPDATE")
Quiet(4)
b = Rings()
M.units.raid4.auras = { { id = 30, type = "Magic" } }
M.fire("UNIT_AURA", "raid4")
M.advance(0.2)
check(ns.nextUnit == nil and Rings() == b, "3 priests: the tank is the two others' job, so your Antidote stays quiet")
M.advance(1.1)
check(ns.nextUnit == "raid4" and Rings() == b + 1, "still not cured a second later: your turn, it rings")
Quiet()

section("Options window: sound row")
ns:ToggleConfig(true)
local cfgFrame = _G.AntidoteConfig
local function InConfig(f)
    while f do
        if f == cfgFrame then return true end
        f = f._parent
    end
    return false
end
local function FindButton(text)
    for _, f in ipairs(M.frames) do
        if f._kind == "Button" and f._text == text and InConfig(f) and f._parent and f._parent ~= cfgFrame
            and f._parent == ns.configWidgets.pages[3] then return f end
    end
end
local nextBtn, playBtn = FindButton(">"), FindButton(ns.L.CFG_SOUND_PLAY)
check(nextBtn ~= nil and playBtn ~= nil and FindButton("<") ~= nil, "sound arrows and play button in the options window")
b = Rings()
nextBtn._scripts.OnClick(nextBtn)
check(ns.db.soundChoice == "ping" and Rings() == b + 1 and Last().kit == 3175, "an arrow picks the next sound and plays it")
playBtn._scripts.OnClick(playBtn)
check(Rings() == b + 2 and Last().kit == 3175, "Play plays it again")
check(ns.configWidgets.pages[3] and ns.configWidgets.pages[3]:IsShown() == false, "the sound row lives in the Display tab")
ns:ToggleConfig(false)
SlashCmdList.ANTIDOTE("sound bell")
check(#M.errors == 0, "no Lua errors in the options window: " .. table.concat(M.errors, " | "))

section("Alt + drag (and dispels still work)")
M.raid, M.party = false, true
M.inCombat = false
M.units = {
    player = U("Moi", "PRIEST", nil),
    party1 = U("Roc", "WARRIOR", "TANK"),
    party2 = U("Magus", "MAGE", nil),
}
for _, u in pairs(M.units) do u.inRange = true end
M.partyList = { "party1", "party2" }
M.fire("GROUP_ROSTER_UPDATE")
SlashCmdList.ANTIDOTE("button on")
ns.db.grid.locked = true
M.advance(0.6)
M.units.party1.auras = { { id = 40, type = "Magic" } }
M.fire("UNIT_AURA", "party1")
M.advance(0.6)
M.blocked = {}
local grid, mover = ns.gridFrame, ns.gridFrame.mover
local function SquareOf(unit)
    for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == unit then return sq end end
end
local function ClickSquare(unit)
    M.secureClicks = {}
    local sq = SquareOf(unit)
    sq:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    return c and c.frame == sq and c.unit == unit
end
local function SpotDispels(unit)
    M.secureClicks = {}
    ns.spotButton:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    return c and c.unit == unit
end
local function Alt(down)
    M.alt = down
    M.fire("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end
check(ns.nextUnit == "party1", "someone to cure: the tank")
check(mover and not mover:IsShown(), "no move layer by default")
check(ClickSquare("party1") and SpotDispels("party1"), "the grid and the spot dispel normally")
check(SquareOf("party1"):GetAttribute("alt-type1") == nil and SquareOf("party1"):GetAttribute("*type1") == nil,
    "squares have no Alt action: an Alt-click never casts (same as before)")
-- grid
Alt(true)
check(mover:IsShown(), "Alt held out of combat: the move layer covers the grid")
local starts = 0
local realStart = grid.StartMoving
grid.StartMoving = function(self) starts = starts + 1 return realStart(self) end
mover._scripts.OnDragStart(mover)
check(starts == 1 and ns.moving == "grid", "Alt + drag moves the grid, even locked")
grid._left, grid._top = 111, 546 -- where the drag dropped it
mover._scripts.OnDragStop(mover)
local gp = ns.db.grid.point
do
    local px1 = ns.OnePixel(grid)
    local cx = (ns.Pixels(111, px1) + math.floor(ns.Pixels(grid:GetWidth(), px1) / 2)) * px1
    check(gp[1] == "TOP" and gp[2] == "BOTTOMLEFT" and math.abs(gp[3] - cx) < 1e-9 and math.abs(gp[4] - ns.Pixels(546, px1) * px1) < 1e-9
        and ns.moving == nil, "the new position is saved: the block's top centre (beta30)")
end
grid._left, grid._top = nil, nil
grid.StartMoving = realStart
Alt(false)
check(not mover:IsShown(), "Alt released: the layer is gone")
check(ClickSquare("party1"), "and the squares dispel again")
-- Alt released outside the game (Alt+Tab): no event, the layer must still go away
Alt(true)
M.alt = false
M.advance(0.05)
check(not mover:IsShown(), "Alt released outside the game (Alt+Tab, no event): the layer goes away on the next frame")
check(ClickSquare("party1"), "squares dispel after an Alt+Tab")
-- the button is part of the block: the move layer covers it too
Alt(true)
check(mover:GetFrameLevel() > ns.spotButton:GetFrameLevel(),
    "Alt held: the move layer covers the decurse button too (no cast, the drag moves the whole block)")
Alt(false)
check(SpotDispels("party1"), "Alt released: the button dispels the next player again")
-- combat: Alt never changes anything
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
Alt(true)
M.advance(0.05)
check(not mover:IsShown(), "in combat, Alt never covers the block")
check(ClickSquare("party1"), "in combat with Alt held: the squares dispel (the button is grey in combat)")
-- combat starting while Alt is held and a drag is going on
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
M.advance(0.05)
check(mover:IsShown(), "out of combat again with Alt still held: move mode is back")
mover._scripts.OnDragStart(mover)
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
check(ns.moving == nil and not mover:IsShown(), "combat starts in the middle of a drag: the drag stops, everything is clickable")
check(ClickSquare("party1"), "and the squares dispel right away")
Alt(false)
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
M.mouseOver = nil
check(#M.blocked == 0, "no blocked action while moving: " .. table.concat(M.blocked, " | "))
check(#M.errors == 0, "no Lua errors while moving: " .. table.concat(M.errors, " | "))
-- tooltip and help
do
    local sq = SquareOf("party1")
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    M.advance(0.4)
    local explains = false
    for _, l in ipairs(_G.AntidoteTooltip._lines or {}) do if tostring(l):find("Alt", 1, true) then explains = true end end
    check(#(_G.AntidoteTooltip._lines or {}) >= 2 and not explains, "the square tooltip shows the player, no instructions")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    local n = 0
    for _, l in ipairs(ns.L.HELP) do if l:find("Alt", 1, true) then n = n + 1 end end
    check(n >= 1, "/anti help tells about Alt + drag")
    check(not ns.L.BTN_FIRST_HINT:find("unlock", 1, true) and ns.L.BTN_FIRST_HINT:find("/anti button off", 1, true) ~= nil,
        "the welcome message explains the button (no /anti spot unlock any more)")
end
M.units.party1.auras = {}
M.fire("UNIT_AURA")
M.advance(0.6)

section("Pixel-perfect squares")
local px0 = ns.OnePixel(ns.gridFrame)
check(math.abs(px0 - 1) < 1e-9, "default UI scale on a 1080p screen: one interface unit is one pixel, nothing changes")
-- UI scale 1.0 on 1080p: one pixel is 0.711 unit, a 24-unit square would be 33.75 pixels
UIParent._scale = 1
M.fire("UI_SCALE_CHANGED")
M.advance(0.1)
local px = ns.OnePixel(ns.gridFrame)
local function whole(v) local n = v / px return math.abs(n - math.floor(n + 0.5)) < 1e-6 end
local sizes, petW, allWhole, offsetsWhole = {}, nil, true, true
for _, sq in ipairs(ns.squares) do
    if sq:IsShown() and sq.unit then
        local info = ns.unitInfo[sq.unit]
        if info and info.isPet then petW = sq._w else sizes[#sizes + 1] = sq._w end
        allWhole = allWhole and whole(sq._w) and whole(sq._h)
        for _, t in ipairs({ sq.glow, sq.bg, sq.fill }) do
            allWhole = allWhole and whole(t._points[1][4]) and whole(t._points[1][5])
        end
        local p = sq._points[1]
        offsetsWhole = offsetsWhole and whole(p[4]) and whole(p[5])
    end
end
local same = #sizes > 1
for _, w in ipairs(sizes) do same = same and math.abs(w - sizes[1]) < 1e-9 end
check(same and math.floor(sizes[1] / px + 0.5) == 28,
    ("UI scale 1.0: all %d player squares are exactly 28 pixels (%.4f)"):format(#sizes, (sizes[1] or 0) / px))
check(allWhole, "square sizes and insides are whole pixels")
check(offsetsWhole, "square positions are whole pixels")
local g = ns.gridFrame
g._left, g._top = 100.3, 500.77 -- dropped between two pixels
ns.SaveGridPosition()
ns:LayoutGrid()
local gp = g._points[1]
check(gp[1] == "TOPLEFT" and gp[2] == UIParent and gp[3] == "BOTTOMLEFT" and whole(gp[4]) and whole(gp[5]),
    ("the grid's corner is put on a screen pixel (%.3f, %.3f)"):format(gp[4] / px, gp[5] / px))
check(ns.db.grid.point[1] == "TOP" and ns.db.grid.point[2] == "BOTTOMLEFT" and whole(ns.db.grid.point[3]) and whole(ns.db.grid.point[4]),
    "and that position is saved (top centre, on a pixel)")
g.mover._scripts.OnDragStart(g.mover)
g._left, g._top = 250.49, 300.2
g.mover._scripts.OnDragStop(g.mover)
gp = g._points[1]
check(whole(gp[4]) and whole(gp[5]) and ns.moving == nil, "after a drag, the grid lands on a pixel")
local r = ns.spotFrame
r._left, r._top = 640.6, 400.4
ns:LayoutSpot()
local rp = r._points[1]
check(whole(r._w) and whole(r._h) and whole(rp[4]) and whole(rp[5]), "the spot too: whole pixels, on a pixel")
M.units.party1.auras = { { id = 50, type = "Magic" } }
M.fire("UNIT_AURA", "party1")
M.advance(0.6)
check(ns.nextUnit == "party1" and ClickSquare("party1") and SpotDispels("party1"),
    "after the pixel layout, the grid and the spot still dispel")
M.units.party1.auras = {}
M.fire("UNIT_AURA")
M.advance(0.6)
UIParent._scale = 768 / 1080
M.fire("UI_SCALE_CHANGED")
M.advance(0.1)
check(math.abs(ns.squares[1]._w - 20) < 1e-9, "back to the default scale: 20-pixel squares again")
check(#M.blocked == 0, "no blocked action: " .. table.concat(M.blocked, " | "))
check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
