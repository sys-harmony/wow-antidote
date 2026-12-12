-- Test runner for Antidote (Lua 5.1): lua5.1 run_tests.lua <addon dir>
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"

local pass, fail = 0, 0
local function check(cond, msg)
    if cond then pass = pass + 1 else fail = fail + 1; io.write("  FAIL: ", msg, "\n") end
end
local function section(name) io.write("\n== ", name, "\n") end

-- read TOC order
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end

------------------------------------------------------------------------
-- World setup: a priest in a 10-man raid
------------------------------------------------------------------------
local function U(name, class, role, extra)
    local u = { name = name, class = class, role = role, friendly = true, auras = {} }
    for k, v in pairs(extra or {}) do u[k] = v end
    return u
end
M.raid = true
M.units = {
    raid1 = U("Moi", "PRIEST", "HEALER"),
    raid2 = U("Tankou", "WARRIOR", "TANK", { mt = true }),
    raid3 = U("Druidette", "DRUID", "HEALER"),
    raid4 = U("Pala", "PALADIN", "HEALER"),
    raid5 = U("Prêtresse", "PRIEST", "HEALER"),
    raid6 = U("Magounet", "MAGE", "DAMAGER"),
    raid7 = U("Voleur", "ROGUE", "DAMAGER"),
    raid8 = U("Chasseur", "HUNTER", "DAMAGER"),
    raid9 = U("Démo", "WARLOCK", "DAMAGER"),
    raid10 = U("OffTank", "DRUID", "TANK"),
}
M.units.player = M.units.raid1
M.known[527] = true; M.known[988] = true; M.known[552] = true; M.known[528] = true
M.playerTypes = { Magic = true, Disease = true }

local ns = M.loadAddon(dir, files)
-- The Quick dispel button looks grey (beta35: the only "not usable" look).
local function SpotGrey()
    local o = ns.spotOverlay
    return o and o.icon1._desat and not o.glow:IsShown() and true or false
end
check(type(ns.Print) == "function", "addon namespace loaded")

M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)

section("Init")
check(#M.errors == 0, "no Lua errors at login: " .. table.concat(M.errors, " | "))
check(ns.db.spot.enabled == true and ns.spotFrame and ns.spotFrame:IsShown(), "the decurse button is on by default")
do
    local n = 0
    for _, l in ipairs(M.printed) do if l:find(ns.L.BTN_FIRST_HINT, 1, true) then n = n + 1 end end
    check(n == 1 and ns.db.spot.hintShown == true, "a one-time message explains the button")
end
check(#M.blocked == 0, "no blocked actions at login")
check(ns.spells.slot1 and ns.spells.slot1.name == "Dissipation de la magie", "slot1 = Dispel Magic (localized)")
check(ns.spells.slot2 and ns.spells.slot2.name == "Abolir maladie", "slot2 = Abolish Disease")
check(_G.AntidoteButton and _G.AntidoteButton2, "Antidote buttons created")
check(#M.wraps == 7, "OnClick wraps: 3 key buttons, 3 macro buttons and the Quick dispel button")
check(AntidoteMacro and AntidoteMacro:GetAttribute("useOnKeyDown") == false, "macro button fires on /click (up)")
check(AntidoteButton:GetAttribute("atd-spell1") == "Dissipation de la magie", "atd-spell1 set")
check(AntidoteButton:GetAttribute("atd-spell2") == "Abolir maladie", "atd-spell2 set")

check(ns.db.share == true, "sharing is on by default")
ns.db.share = false -- the next sections test the priority order alone; sharing has its own section
section("Priority order - smart profile (grid)")
local order = {}
for i, info in ipairs(ns.roster) do order[i] = info.name end
io.write("  ", table.concat(order, " > "), "\n")
check(order[1] == "Moi", "yourself first (right after crowd control, which nobody has here)")
check(order[2] == "Tankou" and order[3] == "OffTank", "then tanks (warrior then druid)")
check(order[4] == "Prêtresse", "priests first among healers")
check(order[5] == "Pala" and order[6] == "Druidette", "then paladin, druid")
check(order[7] == "Magounet", "then decursers (mage)")
check(order[8] == "Démo", "then others, warlock first")
check(#ns.squares == 10, "10 squares created")
check(ns.squares[1]:GetAttribute("unit") == "raid1", "square 1 = yourself")
check(ns.squares[2]:GetAttribute("unit") == "raid2", "square 2 = tank unit")
check(ns.squares[1]:GetAttribute("spell1") == "Dissipation de la magie", "square spell1")
check(ns.squares[1]:GetAttribute("shift-type1") == "target", "shift-click targets")
check(AntidoteButton:GetAttribute("atd-nmuf") == 10, "frame refs count = 10")

section("Next target selection (out of combat)")
M.units.raid7.auras = { { id = 701, type = "Magic" } }     -- rogue, magic
M.units.raid2.auras = { { id = 201, type = "Disease" } }   -- tank, disease
M.units.raid6.auras = { { id = 601, type = "Curse" } }     -- mage, curse: not curable by a priest
-- the game sends one UNIT_AURA per player whose auras changed
M.fire("UNIT_AURA", "raid7")
M.fire("UNIT_AURA", "raid2")
M.fire("UNIT_AURA", "raid6")
M.advance(0.2)
check(ns.nextUnit == "raid2", "tank beats rogue (smart profile)")
check(ns.curableCount == 2, "curse on mage is not counted for a priest")
check(AntidoteButton:GetAttribute("atd-autounit") == "raid2", "auto unit = tank")
check(AntidoteButton:GetAttribute("atd-autospell") == "Abolir maladie", "auto spell = Abolish Disease for a disease")
do
    local last = M.sounds[#M.sounds]
    check(last and last.kit == 12889 and last.channel == "Master", "alert played: the alarm clock on Master (Decursive is not installed here)")
end
local sqTank
for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == "raid2" then sqTank = sq end end
check(sqTank and sqTank.hint2._shown and sqTank.hint2._tc[4] == 1 and sqTank.hint1._tc[4] == 0, "hint '2' (Abolish Disease) shown on the tank's disease, '1' hidden")
local sqRogue
for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == "raid7" then sqRogue = sq end end
check(sqRogue and sqRogue.hint1._tc[4] == 1 and sqRogue.hint2._tc[4] == 0, "hint '1' (Dispel Magic) on the rogue's magic debuff")

-- CC on a healer beats the tank's non-CC debuff
M.units.raid4.auras = { { id = 401, type = "Magic", cc = true } }
M.fire("UNIT_AURA")
M.advance(0.2)
check(ns.nextUnit == "raid4", "healer under crowd control first (smart profile)")
check(AntidoteButton:GetAttribute("atd-autospell") == "Dissipation de la magie", "auto spell = Dispel Magic for magic")

-- Out of range healer is skipped
M.units.raid4.inRange = false
M.advance(0.6)
check(ns.nextUnit == "raid2", "out-of-range healer skipped, back to tank")

-- Skip list
SlashCmdList.ANTIDOTE("skip add Tankou")
M.advance(0.2)
check(ns.nextUnit == "raid7", "skipped tank ignored -> rogue")
SlashCmdList.ANTIDOTE("skip clear")
M.advance(0.2)
check(ns.nextUnit == "raid2", "skip cleared")

-- Forced priority with target
M.targetUnit = "raid7"
SlashCmdList.ANTIDOTE("prio add")
M.advance(0.2)
check(ns.nextUnit == "raid7", "forced priority (target) wins")
check(ns.roster[1].name == "Voleur", "forced priority also first in the grid")
SlashCmdList.ANTIDOTE("prio clear")
M.targetUnit = nil
M.advance(0.2)

section("Detox profile (the original order)")
SlashCmdList.ANTIDOTE("profile detox")
M.advance(0.2)
order = {}
for i, info in ipairs(ns.roster) do order[i] = info.name end
io.write("  ", table.concat(order, " > "), "\n")
check(order[1] == "Moi" and order[2] == "Prêtresse", "priests first")
check(order[5] == "Magounet", "decursers after healers")
check(order[6] == "Tankou" and order[7] == "OffTank", "then tanks")
M.units.raid4.inRange = true
M.advance(0.6)
check(ns.nextUnit == "raid4", "detox profile: healer (paladin) before tank")
SlashCmdList.ANTIDOTE("profile smart")
check(ns.db.profile == "smart", "profile smart")
M.advance(0.2)

section("Restricted snippet (Antidote key)")
local b1 = AntidoteButton
-- 1) out of combat, nothing hovered -> auto unit
M.secureClicks = {}
b1:Click("LeftButton", true)
local c = M.secureClicks[#M.secureClicks]
check(c and c.unit == ns.nextUnit and c.spell == b1:GetAttribute("atd-autospell"), "OOC: auto unit + auto spell")
-- 2) hovering a square -> that unit, slot spell
M.cursorOver = ns.squares[8]
b1:Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
check(c and c.unit == ns.squares[8]:GetAttribute("unit") and c.spell == "Dissipation de la magie", "hovered square wins")
AntidoteButton2:Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
check(c and c.spell == "Abolir maladie", "key 2 uses slot 2 spell on hover")
M.cursorOver = nil

-- key binding press: down fires, release does not
M.secureClicks = {}
b1:Click("LeftButton", true)
b1:Click("LeftButton", false)
check(#M.secureClicks == 1, "binding: one cast per key press (down only)")
-- macro /click sends an up click
AntidoteMacro:Click("LeftButton", false)
check(#M.secureClicks == 2, "macro /click AntidoteMacro casts")
c = M.secureClicks[#M.secureClicks]
check(c.unit == ns.nextUnit, "macro button uses the same smart logic")
SlashCmdList.ANTIDOTE("macro")
check(M.macros[1] and M.macros[1].name == "Antidote" and M.macros[1].body:find("/click AntidoteMacro", 1, true), "/anti macro creates the macro")
check(M.macros[1].body:find("#showtooltip Dissipation de la magie", 1, true) == 1, "macro shows the spell tooltip/icon")
SlashCmdList.ANTIDOTE("macro")
check(#M.macros == 1, "running it again updates instead of duplicating")

section("Combat")
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.blocked = {}
M.units.raid8.auras = { { id = 801, type = "Magic" } }
M.fire("UNIT_AURA")
M.advance(0.6)
check(#M.errors == 0, "no Lua errors in combat: " .. table.concat(M.errors, " | "))
check(#M.blocked == 0, "no blocked protected calls during combat scans: " .. table.concat(M.blocked, " | "))
local secretPainted = false
for _, sq in ipairs(ns.squares) do if sq.fill._secretColor then secretPainted = true end end
check(secretPainted, "secret debuff colours handed to SetVertexColor")
local secretHint = false
for _, sq in ipairs(ns.squares) do if sq.hint1._secretTextColor then secretHint = true end end
check(secretHint, "key hints use secret colours in combat (no Lua read of the type)")
-- auto unit must be ignored in combat
local n0 = #M.secureClicks
b1:Click("LeftButton", true)
check(#M.secureClicks == n0, "in combat with no hover/mouseover/target: click cancelled")
M.mouseoverUnit = "raid8"
b1:Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
check(c and c.unit == "mouseover" and c.spell == "Dissipation de la magie", "in combat: mouseover fallback")
M.mouseoverUnit = nil
M.targetUnit = "raid5"
b1:Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
check(c and c.unit == "target", "in combat: friendly target fallback")
M.targetUnit = nil
M.cursorOver = ns.squares[3]
b1:Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
check(c and c.unit == ns.squares[3]:GetAttribute("unit"), "in combat: hovered square still works")
M.cursorOver = nil

-- roster change in combat: queued, no blocked calls
M.units.raid11 = U("Retard", "SHAMAN", "HEALER")
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.2)
check(#M.blocked == 0, "roster change in combat does not touch protected frames: " .. table.concat(M.blocked, " | "))
check(ns:PendingCount() >= 1, "layout queued for after combat")
check(#ns.squares == 10, "no square created in combat")
-- slash commands in combat must not break
SlashCmdList.ANTIDOTE("show")
SlashCmdList.ANTIDOTE("bind F")
check(#M.blocked == 0, "slash commands in combat are deferred")

M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
M.advance(0.2)
check(#ns.squares == 11, "square created after combat")
check(ns:PendingCount() == 0, "queue flushed")
check(M.bindings.F == "CLICK AntidoteButton:LeftButton", "deferred binding applied after combat")

section("Decurse button")
SlashCmdList.ANTIDOTE("button on")
M.advance(0.2)
local savedAuras = {}
for k, u in pairs(M.units) do savedAuras[k] = u.auras end
-- exactly one curable debuff in the group (unit nil: none)
local function OnlyDebuff(unit, id, kind)
    for _, u in pairs(M.units) do u.auras = {} end
    if unit then
        M.units[unit].auras = { { id = id, type = kind or "Magic" } }
        M.units[unit].inRange = true
    end
    M.fire("UNIT_AURA")
    M.advance(0.6)
end
local function Printed(text)
    for _, line in ipairs(M.printed) do if line:find(text, 1, true) then return true end end
    return false
end
-- what the button's tooltip says
local function Said(text)
    local t = _G.AntidoteTooltip
    if not (t and t:IsShown()) then return false end
    for _, l in ipairs(t._lines or {}) do if tostring(l):find(text, 1, true) then return true end end
    return false
end
check(ns.spotFrame and ns.spotFrame:IsShown(), "button shown")
check(ns.spotFrame._parent == ns.gridFrame, "the button lives inside the block")
do
    local p = ns.spotFrame._points[1]
    local px = ns.OnePixel(ns.gridFrame)
    local gw, bw = ns.gridFrame._w, ns.spotFrame._w
    check(p and p[1] == "TOPLEFT" and p[2] == ns.gridFrame and math.abs(p[4] + bw / 2 - gw / 2) <= px,
        "button at the top centre of the block")
    local size = ns.db.grid.size
    check(math.abs(bw - math.floor(size * 1.8 + 0.5) * px) < 1e-6, "button about 1.8 squares (36 px with 20 px squares)")
    local cols = ns.db.grid.columns
    check(math.abs(gw - (2 * 4 + cols * (size + ns.db.grid.spacing) - ns.db.grid.spacing) * px) < 1e-6,
        "fixed width: always the Columns setting")
    local sq1 = ns.squares[1]._points[1]
    check(sq1 and -sq1[5] >= (4 + bw / px + 4) * px - 1e-6, "squares start below the button")
end
check(ns.gridPilot == nil, "no title line any more")
local function Fight(on)
    M.inCombat = on
    M.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    M.advance(0.1)
end
-- beta35: one secure button (Quick dispel), out of combat only
do
    local b = ns.spotButton
    local o = ns.spotOverlay
    local function Last() return M.secureClicks[#M.secureClicks] end
    check(b and b._protected and b._parent == ns.spotFrame, "one secure button inside the block")
    check(ns.spotSlots == nil and ns.spotShield == nil and ns.TestSpot == nil, "no stack of buttons, no shield, no button test any more")
    check(b:GetAttribute("type") == "spell", "it casts spells")
    -- out of combat: any click, the next player and the spell for his debuff
    OnlyDebuff("raid7", 9301, "Disease")
    check(ns.nextUnit == "raid7" and b:GetAttribute("atd-autounit") == "raid7" and b:GetAttribute("atd-autospell") == "Abolir maladie",
        "out of combat it points at the next player, with the spell for his debuff")
    M.secureClicks = {}
    b:Click("LeftButton", true)
    check(Last() and Last().frame == b and Last().unit == "raid7" and Last().spell == "Abolir maladie", "left click: cured with the right spell")
    b:Click("RightButton", true)
    check(Last() and Last().unit == "raid7" and Last().spell == "Abolir maladie", "right click: the same (any click casts the right spell)")
    check(o.glow:IsShown() and not o.icon1._desat and o.hint1 == nil and o.icon2 == nil, "lit: the spell's icon, no 1/2 hint")
    OnlyDebuff("raid7", 9302, "Magic")
    b:Click("RightButton", true)
    check(Last() and Last().spell == "Dissipation de la magie", "magic: Dispel Magic, whatever the click")
    -- its tooltip: the next player's
    M.mouseOver = ns.spotFrame
    b._scripts.OnEnter(b)
    local tl = _G.AntidoteTooltip._lines or {}
    local named = false
    for _, l in ipairs(tl) do if tostring(l):find(ns.unitInfo.raid7.name, 1, true) then named = true end end
    check(named, "tooltip: the next player's, as on his square")
    b._scripts.OnLeave(b)
    M.mouseOver = nil
    -- nothing to cure: grey, nothing cast
    OnlyDebuff(nil)
    check(SpotGrey(), "nothing to cure: grey")
    local n0 = #M.secureClicks
    b:Click("LeftButton", true)
    check(#M.secureClicks == n0, "a click casts nothing")
    -- in combat: grey and nothing cast, even with a player to cure
    OnlyDebuff("raid7", 9303, "Magic")
    Fight(true)
    M.advance(0.6)
    check(SpotGrey(), "in combat: grey (the button cannot change its target)")
    n0 = #M.secureClicks
    b:Click("LeftButton", true)
    check(#M.secureClicks == n0, "in combat a click casts nothing")
    M.mouseOver = ns.spotFrame
    b._scripts.OnEnter(b)
    check(Said(ns.L.BTN_COMBAT) and Said(ns.L.BTN_USE_GRID), "tooltip: it cannot change its target, click the squares")
    check(not (_G.AntidoteHelpTooltip and _G.AntidoteHelpTooltip:IsShown()), "no help tooltip on a grey button")
    b._scripts.OnLeave(b)
    M.hideAuraList = true
    M.advance(0.6)
    b._scripts.OnEnter(b)
    check(Said(ns.L.BTN_BLIND), "the game hides debuffs: the tooltip says so (the squares show them)")
    b._scripts.OnLeave(b)
    M.mouseOver = nil
    M.hideAuraList = false
    Fight(false)
    M.advance(0.6)
    check(o.glow:IsShown() and not SpotGrey(), "after the fight: lit again")
    -- a blocked action is counted with the failures
    wipe(ns.fails)
    M.fire("ADDON_ACTION_BLOCKED", "Antidote", "SomeProtectedThing()")
    M.fire("ADDON_ACTION_BLOCKED", "OtherAddon", "x()")
    check(ns.fails.ADDON_ACTION_BLOCKED == 1, "a blocked Antidote action is counted (/anti status in debug mode)")
    wipe(ns.fails)
    -- /anti button off|on
    SlashCmdList.ANTIDOTE("button off")
    M.advance(0.2)
    check(not ns.spotFrame:IsShown(), "/anti button off hides it")
    SlashCmdList.ANTIDOTE("button on")
    M.advance(0.2)
    check(ns.spotFrame:IsShown(), "/anti button on shows it")
    check(#M.blocked == 0, "nothing protected called from insecure code: " .. table.concat(M.blocked, " | "))
end

-- the Antidote keys with the cursor on the button = a click on it (out of combat)
do
    local k1, k2, mac = AntidoteButton, AntidoteButton2, AntidoteMacro
    local function Last() return M.secureClicks[#M.secureClicks] end
    check(k1:GetAttribute("frameref-spot") == ns.spotButton, "keys know the button")
    OnlyDebuff("raid7", 9401, "Disease")
    M.mouseOver = ns.spotFrame
    M.targetUnit = "raid5"
    M.secureClicks = {}
    k1:Click("LeftButton", true)
    check(Last() and Last().unit == "raid7" and Last().spell == "Abolir maladie", "key 1 on the button: the next player, the right spell")
    OnlyDebuff("raid7", 9402, "Magic")
    k2:Click("LeftButton", true)
    check(Last() and Last().unit == "raid7" and Last().spell == "Dissipation de la magie", "key 2 on the button: the right spell too")
    mac:Click("LeftButton", false)
    check(Last() and Last().frame == mac and Last().unit == "raid7", "the macro does the same")
    OnlyDebuff(nil)
    local n0 = #M.secureClicks
    k1:Click("LeftButton", true)
    check(#M.secureClicks == n0, "nothing to cure: a key on the button casts nothing (not the friendly target)")
    OnlyDebuff("raid7", 9403, "Magic")
    Fight(true)
    M.advance(0.6)
    n0 = #M.secureClicks
    k1:Click("LeftButton", true)
    check(#M.secureClicks == n0, "in combat: a key on the button casts nothing (never the target)")
    Fight(false)
    M.mouseOver = nil
    OnlyDebuff(nil)
    k1:Click("LeftButton", true)
    check(Last() and Last().unit == "target", "off the button the key works as before (friendly target)")
    M.targetUnit = nil
end

-- beta33: the help tooltip (like Decursive's), bottom right: clicks and keys
do
    local H = _G.AntidoteHelpTooltip
    local function HelpLines() return (H and H:IsShown() and H._lines) or {} end
    local function Has(text) for _, l in ipairs(HelpLines()) do if l == text then return true end end return false end
    local sq = ns.squares[1]
    M.bindings = {}
    OnlyDebuff("raid7", 9501, "Magic")
    sq._scripts.OnEnter(sq)
    H = _G.AntidoteHelpTooltip
    check(H and H:IsShown(), "hovering a square shows the help tooltip")
    check(Has(ns.L.HELP_LEFT .. " | Dissipation de la magie") and Has(ns.L.HELP_RIGHT .. " | Abolir maladie") and #HelpLines() == 3
        and Has(ns.L.HELP_MIDDLE .. " / " .. ns.L.HELP_SHIFT .. " | " .. ns.L.HELP_TARGET),
        "no key bound: left click, right click, no key named; then how to target (squares)")
    local p = H._points[1]
    check(p and p[1] == "BOTTOMRIGHT" and p[2] == UIParent, "at the bottom right of the screen")
    for _, l in ipairs(AntidoteTooltip._lines or {}) do
        check(not tostring(l):find(ns.L.HELP_LEFT, 1, true), "the square tooltip no longer lists the clicks")
    end
    -- line 1 gets the normal font, not the bigger header font of game tooltips
    local font = {}
    local oldFont = _G.GameTooltipText
    _G.GameTooltipText = font
    for _, side in ipairs({ "Left", "Right" }) do
        _G["AntidoteHelpTooltipText" .. side .. "1"] = { SetFontObject = function(self, f) self.font = f end }
    end
    ns:ShowHelpTip(sq.unit)
    check(_G.AntidoteHelpTooltipTextLeft1.font == font and _G.AntidoteHelpTooltipTextRight1.font == font,
        "line 1 of the help uses the same font as the others")
    _G.GameTooltipText = oldFont
    _G.AntidoteHelpTooltipTextLeft1, _G.AntidoteHelpTooltipTextRight1 = nil, nil
    sq._scripts.OnLeave(sq)
    check(not H:IsShown(), "leaving the square hides it")
    -- keys bound: named on their line
    SlashCmdList.ANTIDOTE("bind CTRL-D")
    SlashCmdList.ANTIDOTE("bind2 CTRL-F")
    sq._scripts.OnEnter(sq)
    check(Has(ns.L.HELP_LEFT .. " / CTRL-D | Dissipation de la magie") and Has(ns.L.HELP_RIGHT .. " / CTRL-F | Abolir maladie"),
        "keys bound: each line names its key")
    sq._scripts.OnLeave(sq)
    -- the Quick dispel button: one line, the spell for the next debuff (any click)
    M.mouseOver = ns.spotFrame
    ns.spotButton._scripts.OnEnter(ns.spotButton)
    check(#HelpLines() == 1 and Has(ns.L.HELP_CLICK .. " / CTRL-D | Dissipation de la magie"),
        "the Quick dispel button: one line, any click casts the spell for the next debuff (no target line)")
    M.mouseOver = nil
    ns.spotButton._scripts.OnLeave(ns.spotButton)
    check(not H:IsShown(), "and hides it when the mouse leaves")
    -- a mind-controlled player: the class answer
    local mc = M.units.raid7
    mc.hostile, mc.charmed = true, true
    M.fire("UNIT_FLAGS", "raid7")
    M.advance(0.6)
    local msq
    for _, x in ipairs(ns.squares) do if x.unit == "raid7" then msq = x end end
    check(ns.state.raid7 and ns.state.raid7.charmed, "raid7 mind-controlled")
    msq._scripts.OnEnter(msq)
    check(#HelpLines() == 2 and Has(ns.L.HELP_CTRL_LEFT .. " | " .. tostring(ns:CharmSpell())),
        "mind control: the Ctrl-left click answer (key 3 not bound: no key named), then how to target")
    msq._scripts.OnLeave(msq)
    mc.hostile, mc.charmed = nil, nil
    M.fire("UNIT_FLAGS", "raid7")
    M.advance(0.6)
    M.bindings = {}
end

for k, u in pairs(M.units) do u.auras = savedAuras[k] end
M.fire("UNIT_AURA")
M.advance(0.6)
check(#M.errors == 0, "no errors in button tests: " .. table.concat(M.errors, " | "))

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
    check(petSq and petSq:GetAttribute("type1") == "spell" and petSq:GetAttribute("spell1") ~= nil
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

section("Sharing between priests")
M.raid, M.party = true, false
M.inCombat = false
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER"),
    raid2 = U("Brume", "PRIEST", "HEALER"),
    raid3 = U("Cendre", "PRIEST", "HEALER"),
    raid4 = U("Roc", "WARRIOR", "TANK"),
    raid5 = U("Sylve", "DRUID", "HEALER"),
    raid6 = U("Lumen", "PALADIN", "HEALER"),
    raid7 = U("Lame", "ROGUE", "DAMAGER"),
    raid8 = U("Fleche", "HUNTER", "DAMAGER"),
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
M.known = { [527] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
ns.playerClass = "PRIEST"
ns:DetectSpells()
ns.db.share = true
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
-- what each priest's own Antidote picks: same data, only "who am I" changes
local function NextFor(token)
    for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == token) end
    ns:ScanAll()
    return ns.nextUnit
end
local function Clear()
    for _, u in pairs(M.units) do u.auras = {} end
    M.advance(0.6)
end
M.units.raid5.auras = { { id = 1, type = "Magic", cc = true } } -- druid healer feared
M.units.raid6.auras = { { id = 2, type = "Magic", cc = true } } -- paladin healer feared
M.units.raid4.auras = { { id = 3, type = "Magic" } }            -- tank
M.advance(0.2)
local a, b, c = NextFor("raid1"), NextFor("raid2"), NextFor("raid3")
check(a == "raid6" and b == "raid5" and c == "raid4",
    "3 priests, 3 targets: each takes a different one (" .. tostring(a) .. ", " .. tostring(b) .. ", " .. tostring(c) .. ")")
ns.db.share = false
check(NextFor("raid1") == "raid6" and NextFor("raid2") == "raid6" and NextFor("raid3") == "raid6",
    "without sharing all three chase the same healer (the Decursive problem)")
ns.db.share = true

Clear()
M.units.raid4.auras = { { id = 4, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid1") == "raid4", "one target: the first priest takes it")
check(NextFor("raid2") == "raid4", "a spare priest doubles up on the tank (urgent): if one is busy healing, the other acts")
check(NextFor("raid3") == nil, "the third one waits instead of piling on")
M.advance(1.1)
check(NextFor("raid2") == "raid4" and NextFor("raid3") == "raid4", "still afflicted after a second: the others back up")

Clear()
M.units.raid2.auras = { { id = 5, type = "Disease" } } -- Brume (priest) has a disease
M.units.raid4.auras = { { id = 6, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid2") == "raid2", "a priest with a curable debuff takes himself")
check(NextFor("raid1") == "raid4", "and another priest takes the tank")
check(NextFor("raid3") == "raid4", "the spare priest doubles up on the tank (urgent)")

Clear()
M.units.raid2.auras = { { id = 7, type = "Magic", cc = true } } -- Brume feared: cannot act
M.units.raid4.auras = { { id = 8, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid1") == "raid2", "a feared priest is freed by another priest")
check(NextFor("raid3") == "raid4", "and the tank goes to the third, not to the feared one")

Clear()
M.units.raid6.auras = { { id = 9, type = "Magic", cc = true } }
M.units.raid4.auras = { { id = 10, type = "Magic" } }
M.units.raid6.inRange = false -- out of Aube's range (same mock range for all: Brume skips it too)
M.advance(0.1)
check(NextFor("raid1") == nil, "my target is out of range and the other one is taken: wait")
M.advance(1.1)
check(NextFor("raid1") == "raid4", "after a second, back up the tank")
M.units.raid6.inRange = true
Clear()
for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == "raid1") end
-- raid groups: a player preferably goes to a priest of his own group
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER", { group = 1 }),
    raid2 = U("Brume", "PRIEST", "HEALER", { group = 2 }),
    raid3 = U("Cendre", "PRIEST", "HEALER", { group = 3 }),
    raid4 = U("Roc", "WARRIOR", "TANK", { group = 2 }),
    raid5 = U("Ecorce", "DRUID", "TANK", { group = 1 }),
    raid6 = U("Lumen", "PALADIN", "HEALER", { group = 2 }),
    raid7 = U("Sylve", "DRUID", "HEALER", { group = 1 }),
    raid8 = U("Lame", "ROGUE", "DAMAGER", { group = 1 }),
    raid9 = U("Fleche", "HUNTER", "DAMAGER", { group = 3 }),
    raid10 = U("Croc", "ROGUE", "DAMAGER", { group = 2 }),
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
M.units.raid9.auras = { { id = 20, type = "Magic" } } -- group 3 rogue... hunter
M.units.raid10.auras = { { id = 21, type = "Magic" } } -- group 2 rogue
M.advance(0.1)
check(NextFor("raid3") == "raid9" and NextFor("raid2") == "raid10",
    "each player goes to the priest of his own group (" .. tostring(NextFor("raid3")) .. ", " .. tostring(NextFor("raid2")) .. ")")
check(NextFor("raid1") == nil, "the priest of group 1 has nothing of his own: he only backs up later")
Clear()

-- without sharing (alone of your class): your group first inside each category,
-- other groups' healers still before your group's damage dealers, tanks for everyone
for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == "raid1") end
ns.db.share = false
M.units.raid6.auras = { { id = 22, type = "Magic" } } -- paladin healer, group 2
M.units.raid7.auras = { { id = 23, type = "Magic" } } -- druid healer, group 1 (mine)
M.units.raid8.auras = { { id = 24, type = "Magic" } } -- rogue, group 1 (mine)
M.advance(0.6)
check(ns.nextUnit == "raid7", "healer of my group before a healer of another group")
M.units.raid7.auras = {}
M.advance(0.6)
check(ns.nextUnit == "raid6", "a healer of another group before a damage dealer of my group")
M.units.raid6.auras = {}
M.units.raid4.auras = { { id = 25, type = "Magic" } } -- warrior tank, group 2
M.units.raid5.auras = { { id = 26, type = "Magic" } } -- druid tank, group 1 (mine)
M.advance(0.6)
check(ns.nextUnit == "raid4", "tanks are ordered by raid position, not by group")
M.units.raid1.auras = { { id = 27, type = "Disease" } } -- myself
M.advance(0.6)
check(ns.nextUnit == "raid1", "myself before the tanks (after crowd control)")
SlashCmdList.ANTIDOTE("profile tank")
M.advance(0.6)
check(ns.nextUnit == "raid4", "'tank first' profile: the tank before myself")
SlashCmdList.ANTIDOTE("profile smart")
ns.db.share = true
Clear()

-- in a party each player sees the others as party1..4 in a different order:
-- the shared order must not depend on that, nor on who "I" am
do
    local x = { key = "lame", index = 1, isPlayer = true, tier = "OTHER", class = "ROGUE" }
    local y = { key = "fleche", index = 2, isPlayer = false, tier = "OTHER", class = "ROGUE" }
    local x2 = { key = "lame", index = 2, isPlayer = false, tier = "OTHER", class = "ROGUE" }
    local y2 = { key = "fleche", index = 1, isPlayer = true, tier = "OTHER", class = "ROGUE" }
    check(ns:Compare(y, false, x, false, true) and ns:Compare(y2, false, x2, false, true),
        "shared order is the same on every screen (by name, not by token or 'me first')")
    check(ns:Compare(x, false, y, false) == true, "normal order still puts me first among equals")
end
M.printed = {}
SlashCmdList.ANTIDOTE("share off")
check(ns.db.share == false, "/anti share off")
SlashCmdList.ANTIDOTE("status")
local sawOff = false
for _, l in ipairs(M.printed) do if l:find(ns.L.STATUS_SHARE_OFF, 1, true) then sawOff = true end end
check(sawOff, "status shows sharing off")
SlashCmdList.ANTIDOTE("share on")
check(ns.db.share == true, "/anti share on")
M.printed = {}
M.advance(0.6)
SlashCmdList.ANTIDOTE("status")
local sawRank = false
for _, l in ipairs(M.printed) do if l:find(ns.L.STATUS_SHARE:format(1, 3), 1, true) then sawRank = true end end
check(sawRank, "status shows 'number 1 of 3' for Aube")
check(#M.errors == 0, "no Lua errors while sharing: " .. table.concat(M.errors, " | "))

section("Tanks")
M.raid, M.party = true, false
M.inCombat = false
ns.db.share = false
local function Count(text)
    local n = 0
    for _, line in ipairs(M.printed) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER"),
    raid2 = U("Guerrou", "WARRIOR", "TANK"),               -- Tank role only
    raid3 = U("Paladin", "PALADIN", nil, { mt = true }),    -- marked by the raid leader
    raid4 = U("Furax", "WARRIOR", "DAMAGER"),               -- fury warrior
    raid5 = U("Ours", "DRUID", nil),                        -- in my own list
    raid6 = U("Bouclier", "WARRIOR", nil, { mt = true }),   -- marked by the raid leader
    raid7 = U("Rage", "WARRIOR", nil),                      -- no role, no mark
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
ns.db.tankNames = {}
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
SlashCmdList.ANTIDOTE("tank add Ours")
M.advance(0.6)
do
    local names = {}
    for _, info in ipairs(ns:KnownTanks()) do names[#names + 1] = info.name end
    check(table.concat(names, ",") == "Paladin,Bouclier,Guerrou,Ours",
        "tanks: marked ones first (by raid position, whatever the class), then Tank role, then my list: " .. table.concat(names, ","))
    local shared = ns:KnownTanks()
    table.sort(shared, function(a, b) return ns:Compare(a, false, b, false, true) end)
    local n2 = {}
    for _, info in ipairs(shared) do n2[#n2 + 1] = info.name end
    check(table.concat(n2, ",") == "Paladin,Bouclier,Guerrou,Ours", "the same tank order on every screen")
    check(ns.unitInfo.raid4.tier == "OTHER" and ns.unitInfo.raid7.tier == "OTHER",
        "warriors without a mark or the Tank role count as damage dealers")
end
M.printed = {}
SlashCmdList.ANTIDOTE("status")
check(Count("Paladin (" .. ns.L.TANKSRC_1 .. ")") == 1 and Count("Guerrou (" .. ns.L.TANKSRC_2 .. ")") == 1
    and Count("Ours (" .. ns.L.TANKSRC_3 .. ")") == 1, "status lists the tanks and where they come from")
M.units.raid6.auras = { { id = 30, type = "Magic" } }
M.units.raid3.auras = { { id = 31, type = "Magic" } }
M.advance(0.6)
check(ns.nextUnit == "raid3", "the first marked tank is cured first, even a paladin")
for _, u in pairs(M.units) do u.auras = nil end
SlashCmdList.ANTIDOTE("tank clear")
M.advance(0.6)

-- nobody known as a tank in a raid: one hint, 10 s after joining, once per raid
local function Rejoin(units)
    M.raid, M.party, M.partyList = false, false, {}
    M.units = { player = units.raid1 }
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    M.units = units
    M.units.player = units.raid1
    M.raid = true
    M.printed = {}
    M.fire("GROUP_ROSTER_UPDATE")
end
Rejoin({ raid1 = U("Aube", "PRIEST", "HEALER"), raid2 = U("Furax", "WARRIOR", "DAMAGER"), raid3 = U("Rage", "WARRIOR", nil) })
M.advance(5)
check(Count(ns.L.TANKS_NONE) == 0, "no hint right away (marks and roles may come a moment later)")
M.advance(6)
check(Count(ns.L.TANKS_NONE) == 1, "hint after 10 s when no tank is known")
M.fire("GROUP_ROSTER_UPDATE")
M.advance(12)
check(Count(ns.L.TANKS_NONE) == 1, "only once per raid")
Rejoin({ raid1 = U("Aube", "PRIEST", "HEALER"), raid2 = U("Furax", "WARRIOR", "DAMAGER"), raid3 = U("Roc", "WARRIOR", nil, { mt = true }) })
M.advance(11)
check(Count(ns.L.TANKS_NONE) == 0, "no hint when the raid leader has marked a tank")
M.printed = {}
SlashCmdList.ANTIDOTE("status")
check(Count("Roc (" .. ns.L.TANKSRC_1 .. ")") == 1, "status shows the marked tank")
ns.db.share = true
check(#M.errors == 0, "no Lua errors in the tank section: " .. table.concat(M.errors, " | "))

section("Raid rules (hidden channel)")
M.raid, M.party = true, false
M.inCombat = false
ns.db.share = true
ns.db.profile = "smart"
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
ns.cdb.master = false
ns.db.syncFollow = true
local function Raid(extra)
    local units = {
        raid1 = U("Aube", "PRIEST", "HEALER"),
        raid2 = U("Chef", "WARRIOR", "DAMAGER", { leader = true }),
        raid3 = U("Assist", "MAGE", "DAMAGER", { assist = true }),
        raid4 = U("Brume", "PRIEST", "HEALER"),
        raid5 = U("Roc", "WARRIOR", nil),
        raid6 = U("Lame", "ROGUE", "DAMAGER"),
    }
    for k, v in pairs(extra or {}) do for kk, vv in pairs(v) do units[k][kk] = vv end end
    for _, u in pairs(units) do u.inRange = true end
    M.raid, M.party = true, false
    M.units = units
    M.units.player = units.raid1
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
end
local function From(sender, text) M.fire("CHAT_MSG_ADDON", "Antidote", text, "RAID", sender) M.advance(0.1) end
local function Sent(pattern)
    local out = {}
    for _, m in ipairs(M.sent) do if m.msg:find(pattern) then out[#out + 1] = m end end
    return out
end
local function Says(text) for _, l in ipairs(M.printed) do if l:find(text, 1, true) then return true end end return false end

Raid()
M.advance(3)
check(#Sent("^Q$") >= 1, "joining a group: Antidote asks for the raid rules")
M.sent, M.printed = {}, {}

-- the raid leader shares: profile "tank first", Roc in the tank list, Lame first, Brume skipped
local rules = "v3;tank;;110m;roc;lame;brume;"
From("Chef", "R:1:1:1:" .. rules)
check(ns.cfg.profile == "tank" and ns.db.profile == "smart", "raid rules apply, your own setting is kept")
check(ns.unitInfo.raid5.tier == "TANK" and ns.unitInfo.raid5.tankSource == 3, "the leader's tank list counts")
check(ns:PrioIndex(ns.unitInfo.raid6) == 1 and ns:IsSkipped(ns.unitInfo.raid4), "the leader's priority and skip lists count")
check(Says(ns.L.SYNC_FOLLOW:sub(1, 10)), "you are told whose rules you follow")
local acks = Sent("^A:1:1:")
check(#acks == 1 and acks[1].chatType == "WHISPER" and acks[1].target == "Chef", "the leader gets an answer: you follow")
M.sent, M.printed = {}, {}
From("Chef", "R:2:1:1:" .. rules)
check(#Sent("^A:") == 0 and #M.printed == 0, "the same rules again: no answer, no message (a 40-man raid stays quiet)")

-- somebody without rank cannot impose rules
From("Lame", "R:7:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "tank", "only the raid leader or an assistant can share rules")

-- an assistant does not override the leader
From("Assist", "R:3:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "tank", "the leader's rules win over an assistant's")

-- local change while following: saved for later, said once
M.printed = {}
SlashCmdList.ANTIDOTE("profile detox")
check(ns.db.profile == "detox" and ns.cfg.profile == "tank", "a local change is saved for later")
check(Says(ns.L.SYNC_LOCAL_NOTE:sub(1, 12)), "and you are told why it does not apply yet")
SlashCmdList.ANTIDOTE("profile smart")

-- the leader stops: back to your own settings, then the assistant can lead
From("Chef", "X:1")
check(ns.cfg.profile == "smart" and ns.unitInfo.raid5.tier == "OTHER", "leader stops: back to your own settings")
From("Assist", "R:4:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "detox", "then an assistant's rules apply")
From("Chef", "R:2:1:1:" .. rules)
check(ns.cfg.profile == "tank", "and the leader's rules take over again")

-- rules in several parts, out of order
local long = "v3;custom;" .. table.concat(ns.DEFAULT_CUSTOM, ",") .. ";011m;roc;lame,aube,brume;;"
From("Chef", "R:9:2:2:" .. long:sub(41))
check(ns.cfg.profile == "tank", "half a message changes nothing")
From("Chef", "R:9:1:2:" .. long:sub(1, 40))
check(ns.cfg.profile == "custom" and #ns.cfg.customOrder == #ns.DEFAULT_CUSTOM and ns.cfg.includePets == true
    and ns.cfg.playerFirst == false, "a message in two parts, received out of order")

-- broken messages are ignored
From("Chef", "R:10:1:1:v9;tank;;110m;;;")
From("Chef", "R:11:1:1:v3;nonsense;;110m;;;;")
From("Chef", "R:12:1:1:v3;custom;FOO,BAR;110m;;;;")
From("Chef", "R:13:1:99:v3;tank")
check(ns.cfg.profile == "custom", "unknown version, unknown profile, bad order or bad parts are ignored")

-- the master loses his rank
Raid({ raid2 = { leader = false }, raid3 = { leader = true, assist = false } })
check(ns.cfg.profile == "smart" and ns:RaidRulesSource() == nil, "the master is no longer leader or assistant: rules dropped")

-- opting out
Raid()
From("Chef", "R:20:1:1:" .. rules)
check(ns.cfg.profile == "tank", "following again")
SlashCmdList.ANTIDOTE("sync off")
check(ns.cfg.profile == "smart", "/anti sync off: back to your own settings")
M.sent, M.printed = {}, {}
From("Chef", "R:21:1:1:" .. rules)
check(ns.cfg.profile == "smart" and Says(ns.L.SYNC_IGNORED:format("Chef")), "rules are ignored and you are told once")
check(#Sent("^A:21:0:") == 1, "the leader learns that you keep your own")
M.sent = {}
SlashCmdList.ANTIDOTE("sync on")
check(#Sent("^Q$") == 1, "/anti sync on asks for the rules again")
From("Chef", "R:22:1:1:" .. rules)
check(ns.cfg.profile == "tank", "and follows them")

-- answers wait for the end of combat
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.sent = {}
From("Chef", "R:23:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "detox", "rules received in combat apply at once")
check(#Sent("^A:23") == 0, "nothing is sent in combat")
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
check(#Sent("^A:23:1:") == 1, "the answer leaves after combat")

-- leaving the group
M.raid, M.party = false, false
M.units = { player = M.units.raid1 }
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
check(ns.cfg.profile == "smart" and ns:RaidRulesSource() == nil, "leaving the group: rules dropped")

-- MASTER SIDE: the player is the raid leader
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
M.sent, M.printed = {}, {}
ns.db.tankNames = { roc = true }
ns.db.priorityNames = { "lame" }
SlashCmdList.ANTIDOTE("master on")
local parts = Sent("^R:")
check(#parts >= 1 and parts[1].chatType == "RAID", "master on: the rules go to the raid channel")
do
    local seqN, n
    local buf = {}
    for _, m in ipairs(parts) do
        local s2, i, nn, part = m.msg:match("^R:(%d+):(%d+):(%d+):(.*)$")
        seqN, n = s2, tonumber(nn)
        buf[tonumber(i)] = part
    end
    local payload = table.concat(buf)
    check(payload == ns.EncodeRules(), "what is sent is exactly your own rules")
    local data = ns.DecodeRules(payload)
    check(data and data.profile == ns.db.profile and data.tankNames.roc and data.priorityNames[1] == "lame",
        "and it decodes back to the same rules")
end
M.sent = {}
M.fire("GROUP_ROSTER_UPDATE")
M.advance(4)
check(#Sent("^R:") == 0, "the master does not resend on every roster change")
From("Brume", "Q")
M.advance(1.2)
check(#Sent("^R:") >= 1, "a request (newcomer, /reload) gets the rules again")
-- answers
local lastSeq = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(lastSeq))
From("Lame", ("A:%d:0:1.0"):format(lastSeq))
M.printed = {}
SlashCmdList.ANTIDOTE("master")
check(Says(ns.L.STATUS_RULES_MASTER:format(2, 1)), "the master sees who answered and who follows")
-- a change is shared again, after combat only
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.sent = {}
SlashCmdList.ANTIDOTE("tank add Lame")
M.advance(2.5)
check(#Sent("^R:") == 0, "no rules are sent in combat")
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
check(#Sent("^R:") >= 1, "they leave as soon as combat ends")
-- addon chat restricted by the game
M.sent = {}
M.chatRestricted = true
SlashCmdList.ANTIDOTE("tank del Lame")
M.advance(2.5)
check(#Sent("^R:") == 0, "nothing is sent while the game restricts addon chat")
M.chatRestricted = false
M.fire("ADDON_RESTRICTION_STATE_CHANGED")
M.advance(1)
check(#Sent("^R:") >= 1, "sent once the restriction ends")
-- long lists: several parts, every message within 255 bytes
M.sent = {}
for i = 1, 30 do ns.db.priorityNames[#ns.db.priorityNames + 1] = "joueurnumero" .. i end
ns:BroadcastRules()
parts = Sent("^R:")
check(#parts >= 3, "long lists are cut into several messages (" .. #parts .. ")")
-- round trip: the same messages, received by a member, give the same rules
local expected = ns.EncodeRules()
SlashCmdList.ANTIDOTE("master off")
check(#Sent("^X:") == 1, "master off tells the group")
Raid() -- now Chef leads again and Aube is a simple member
M.sent = {}
local mine = ns.db.priorityNames
ns.db.priorityNames = {}
for _, m in ipairs(parts) do From("Chef", m.msg) end
check(#ns.cfg.priorityNames == #mine and ns.cfg.priorityNames[31] == "joueurnumero30",
    "round trip through the channel: a member gets exactly the master's rules")
ns.db.priorityNames, ns.db.tankNames = {}, {}
From("Chef", "X:99")
-- not leader nor assistant: master waits
M.sent, M.printed = {}, {}
SlashCmdList.ANTIDOTE("master on")
check(#Sent("^R:") == 0 and Says(ns.L.MASTER_NOT_ELIGIBLE:sub(1, 12)), "master needs to be leader or assistant")
Raid({ raid1 = { assist = true } })
M.advance(3.5)
check(#Sent("^R:") >= 1, "promoted to assistant: the rules leave")
-- a stop the game refused must not leave after newer rules (beta17)
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
check(#Sent("^R:") >= 1, "sharing again")
M.chatRestricted = true
SlashCmdList.ANTIDOTE("master off")
check(#Sent("^X:") == 0, "master off while the game refuses addon messages: the stop waits")
M.chatRestricted = false
M.sent = {}
SlashCmdList.ANTIDOTE("master on") -- messages go through again before the game says so
local newRules = #Sent("^R:")
M.fire("ADDON_RESTRICTION_STATE_CHANGED")
M.advance(3)
check(newRules >= 1 and #Sent("^X:") == 0, "the old stop no longer leaves after the new rules (it would cancel them on every screen)")
M.sent = {}
M.chatRestricted = true
SlashCmdList.ANTIDOTE("master off")
M.chatRestricted = false -- accepted again, with no event (too many messages, for example)
M.advance(2.5)
check(#Sent("^X:") == 1, "a stop the game refused leaves 2 s later, without waiting for a fight or a restriction to end")
-- (beta18) the largest rules the protocol allows: 40 tanks, 40 first, 40 skipped, 40 ignored debuffs
SlashCmdList.ANTIDOTE("master off")
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
local function Name(prefix, i) return (prefix .. "nomlongnumero"):sub(1, 9) .. ("%03d"):format(i) end -- 12 characters
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
for i = 1, 40 do
    ns.db.tankNames[Name("t", i)] = true
    ns.db.skipNames[Name("s", i)] = true
    ns.db.priorityNames[i] = Name("p", i)
end
local savedIgnore = ns.db.ignoreList
ns.db.ignoreList = {}
for i = 1, 40 do ns.db.ignoreList[i] = { name = ("Malédiction très longue numéro %02d"):format(i), classes = { WARRIOR = true, ROGUE = true } } end
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
local big = Sent("^R:")
local bigN = big[1] and tonumber(big[1].msg:match("^R:%d+:%d+:(%d+):")) or 0
check(bigN > 10 and #big == bigN, ("the largest rules leave in full (%d messages, more than the old limit of 10)"):format(bigN))
local bigPayload = ns.EncodeRules()
SlashCmdList.ANTIDOTE("master off")
-- received by a member
Raid()
for _, m in ipairs(big) do From("Chef", m.msg) end
check(ns:RaidRulesSource() == "Chef" and #ns.cfg.priorityNames == 40 and ns.cfg.tankNames[Name("t", 40)] and ns.cfg.skipNames[Name("s", 1)]
    and #ns.cfg.ignoreList == 40, "and a member gets all of them")
From("Chef", "X:1")
-- the game holds messages back: 10 at once, then one more each second
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
local realSendAM = C_ChatInfo.SendAddonMessage
local budget, lastRefill = 10, M.time
C_ChatInfo.SendAddonMessage = function(...)
    budget = math.min(10, budget + math.floor(M.time - lastRefill))
    lastRefill = lastRefill + math.floor(M.time - lastRefill)
    if budget <= 0 then return 3 end -- AddonMessageThrottle
    budget = budget - 1
    return realSendAM(...)
end
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
local early = #Sent("^R:")
for _ = 1, 60 do M.advance(1) end
local got = Sent("^R:")
local seqs = {}
for _, m in ipairs(got) do seqs[m.msg:match("^R:(%d+):")] = true end
local nSeq = 0
for _ in pairs(seqs) do nSeq = nSeq + 1 end
check(early < bigN and #got == bigN and nSeq == 1, ("held back by the game: the rest leaves later, in order, with the same number (%d at once, %d in all)"):format(early, #got))
-- a newcomer asks while the rules are still on their way: they are sent again once the first ones have all left
budget = 0
lastRefill = M.time
M.sent = {}
From("Brume", "Q")
M.advance(1.5)
From("Lame", "Q")
for _ = 1, 120 do M.advance(1) end
local seqs2 = {}
for _, m in ipairs(Sent("^R:")) do seqs2[m.msg:match("^R:(%d+):")] = (seqs2[m.msg:match("^R:(%d+):")] or 0) + 1 end
local complete = 0
for _, c in pairs(seqs2) do if c == bigN then complete = complete + 1 end end
check(complete >= 1, "a request while the rules are on their way: they end up complete")
C_ChatInfo.SendAddonMessage = realSendAM
ns.db.ignoreList = savedIgnore
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
SlashCmdList.ANTIDOTE("master off")
-- demoted, then promoted again: the rules are shared again on their own
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
SlashCmdList.ANTIDOTE("master on")
M.advance(1)
Raid({ raid1 = { leader = false }, raid2 = { leader = true } })
M.advance(1)
M.sent = {}
Raid({ raid1 = { assist = true }, raid2 = { leader = true } })
M.advance(3.5)
check(#Sent("^R:") >= 1, "a master demoted, then promoted again, shares his rules again")
-- who follows: only answers to the current rules count
M.sent = {}
ns:BroadcastRules()
local s1 = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(s1))
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 1), "Brume follows the current rules")
ns.db.priorityNames = { "lame" }
M.sent = {}
ns:BroadcastRules()
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 0), "new rules: Brume no longer counts until he answers them")
local s2 = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(s2))
M.sent = {}
ns:BroadcastRules() -- the same rules again (a newcomer asked): answers stay valid
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 1), "the same rules sent again: his answer still counts")
ns.db.priorityNames = {}
-- (beta19) messages from outside the group
SlashCmdList.ANTIDOTE("master off")
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
SlashCmdList.ANTIDOTE("master on")
M.advance(1)
local function Whisper(sender, text) M.fire("CHAT_MSG_ADDON", "Antidote", text, "WHISPER", sender) M.advance(0.1) end
local statusBefore = ns:SyncStatusText()
Whisper("Inconnu Ailleurs", "A:1:1:1.0")
check(ns:SyncStatusText() == statusBefore, "an answer whispered by someone outside the group is not counted")
Whisper("Brume", "A:1:1:1.0")
check(ns:SyncStatusText() ~= statusBefore, "a group member's whispered answer is")
-- (beta20) an answer to rules the master never sent (a number from before his /reload, or forged)
M.sent = {}
ns:BroadcastRules()
local current = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
local beforeForged = ns:SyncStatusText()
Whisper("Lame", ("A:%d:1:1.0"):format(current + 999))
check(ns:SyncStatusText() == beforeForged, "an answer to rules never sent is not counted")
Whisper("Lame", ("A:%d:1:1.0"):format(current))
check(ns:SyncStatusText() ~= beforeForged, "the same member answering the current rules is")
M.sent = {}
for _ = 1, 5 do Whisper("Inconnu Ailleurs", "Q") M.advance(1.2) end
check(#Sent("^R:") == 0, "requests whispered from outside the group do not make the master send his rules again")
SlashCmdList.ANTIDOTE("master off")
Raid()
local fake = "v3;tank;;111m;;;;"
Whisper("Chef Ailleurs", "R:1:1:1:" .. fake)
check(ns:RaidRulesSource() == nil, "rules whispered by a namesake of the raid leader are ignored")
From("Chef", "R:1:1:1:" .. fake)
check(ns:RaidRulesSource() == "Chef", "the same rules from the raid leader, on the raid channel, are followed")
Whisper("Chef Ailleurs", "X:1")
check(ns:RaidRulesSource() == "Chef", "a stop whispered by a namesake changes nothing")
From("Chef", "X:1")
check(ns:RaidRulesSource() == nil, "the raid leader's own stop does")
SlashCmdList.ANTIDOTE("master off")
ns.cdb.master = false
check(#M.errors == 0, "no Lua errors with the raid rules: " .. table.concat(M.errors, " | "))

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
check(CountPrinted("Kernobee") == 1, "debug: a friendly target outside the group is reported")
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

------------------------------------------------------------------------
-- beta13: ignored debuffs, mind control, per-character settings, tooltip,
-- minimap button, grid settings, options window
------------------------------------------------------------------------
local function World13()
    M.inCombat = false
    ns.inCombat = false
    M.raid, M.party = true, false
    M.partyList = {}
    M.mouseOver, M.mouseoverUnit, M.targetUnit = nil, nil, nil
    M.hideAuraList = false
    M.neverSecret = {}
    M.units = {
        raid1 = U("Moi", "PRIEST", "HEALER"),
        raid2 = U("Tankou", "WARRIOR", "TANK", { mt = true, leader = true }),
        raid3 = U("Voleur", "ROGUE", "DAMAGER"),
        raid4 = U("Magounet", "MAGE", "DAMAGER"),
        raid5 = U("Druidette", "DRUID", "HEALER"),
        raid6 = U("Démo", "WARLOCK", "DAMAGER"),
    }
    for _, u in pairs(M.units) do u.inRange = true end
    M.units.player = M.units.raid1
    M.known = { [527] = true, [988] = true, [552] = true, [528] = true }
    M.playerTypes = { Magic = true, Disease = true }
    ns.playerClass = "PRIEST"
    ns.db.share = false
    ns.db.profile = "smart"
    ns.db.includePets = true
    ns.db.syncFollow = true
    ns.cdb.master = false
    ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
    if ns.DropRaidRules then ns.DropRaidRules() end
    ns:DetectSpells()
    ns:ApplySpellsToButtons()
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
end
local function SetAuras(unit, list) M.units[unit].auras = list M.fire("UNIT_AURA", unit) M.advance(0.3) end
-- forgets every learned debuff (Known.lua rebuilds its view)
local function ClearLearned() for k in pairs(ns.learned) do ns.learned[k] = nil end ns:BuildKnown() end
local function St(unit) return ns.state[unit] or {} end
local function Sq13(unit) for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == unit and sq:IsShown() then return sq end end end
local function Fight(on)
    M.inCombat = on
    M.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    M.advance(0.6)
end
local function Has(list, text) for _, l in ipairs(list or {}) do if tostring(l):find(text, 1, true) then return true end end return false end
local function TipLines(unit)
    local sq = Sq13(unit)
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    M.advance(0.4)
    local lines = _G.AntidoteTooltip and _G.AntidoteTooltip._lines or {}
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    return lines
end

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
    check(ns.syncRules and #ns.cfg.ignoreList == 1, "following the raid leader: his list applies")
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
    check(ns.nextUnit ~= "raid3", "he is never 'next' (golden halo, Quick dispel, keys)")
    sq = Sq13("raid3")
    check(sq.fill._shown and sq.fill._vc[1] == 1 and sq.fill._vc[2] < 0.2 and sq.ccText._shown, "his square turns red with the '!'")
    check(not sq.glow._shown, "no golden halo on him")
    check(Has(TipLines("raid3"), ns.L.TIP_CHARMED), "the tooltip says it")
    sq._scripts.OnEnter(sq)
    local hl = _G.AntidoteHelpTooltip._lines or {}
    check(#hl == 2 and hl[1] == ns.L.HELP_CTRL_LEFT .. " | Dissipation de la magie"
        and hl[2] == ns.L.HELP_MIDDLE .. " / " .. ns.L.HELP_SHIFT .. " | " .. ns.L.HELP_TARGET,
        "help tooltip: Ctrl-left click answer, then how to target")
    sq._scripts.OnLeave(sq)
    check(AntidoteButton:GetAttribute("atd-autounit") ~= "raid3", "out of combat the keys never aim at him")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(c and c.unit == "raid3" and c.type == nil, "left click on his square casts nothing")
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
    check(c and c.type == "target" and c.unit == "raid3", "Shift-click targets him")
    M.shift = false
    sq:Click("MiddleButton", true)
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == "target" and c.unit == "raid3", "middle click targets him")
    check(ns.spotButton:GetAttribute("atd-autounit") ~= "raid3", "the Quick dispel button never aims at him")
    -- the button pointed at him before he was controlled: a click casts nothing
    ns.spotButton:SetAttribute("atd-autounit", "raid3")
    ns.spotButton:SetAttribute("atd-autospell", "Dissipation de la magie")
    local n0 = #M.secureClicks
    ns.spotButton:Click("LeftButton", true)
    check(#M.secureClicks == n0, "a stale Quick dispel click on him casts nothing")
    ns.appliedAuto = nil
    ns:UpdateAutoTarget()
    -- in combat: UnitIsCharmed is secret, UnitCanAttack is not
    Fight(true)
    check(St("raid3").charmed and ns.nextUnit ~= "raid3", "in combat (charm state hidden by the game) he is still detected, never next")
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
    check(ns.nextUnit ~= "raid3", "and he is never 'next'")
    sq = Sq13("raid3")
    check(sq.fill._shown and sq.fill._vc[1] == 1, "his square is red anyway")
    M.secureClicks = {}
    M.ctrl = true
    sq:Click("LeftButton", true)
    M.ctrl = false
    c = M.secureClicks[#M.secureClicks]
    check(c and c.type == nil, "Ctrl-left click casts nothing (no answer)")
    M.cursorOver = sq
    check(M.runSnippet(ns.PRE_CLICK_SNIPPET, AntidoteButton3, "LeftButton", true) == false, "key 3 does nothing on him")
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
    check(ns.db == before and ns.db.profile == "detox" and ns.db.grid.size == 30 and ns.db.sound == false, "/anti copy Mago: his settings, same table")
    check(ns.db.grid.spacing == 2 and #ns.db.ignoreList == 15, "missing settings are filled in")
    check(math.abs(ns.squares[1]._w - 30) < 1e-9, "the grid follows at once")
    do
        local p = ns.gridFrame._points[1]
        local px = ns.OnePixel(ns.gridFrame)
        check(p and p[2] == UIParent and math.abs(p[4] + ns.gridFrame._w / 2 - 700) <= px and math.abs(p[5] - 500) <= px,
            "and moves to Mago's place (beta36: the layout alone places it)")
    end
    check(AntidoteDB.chars["Mago - Forever"].profile == "detox" and AntidoteDB.chars["Mago - Forever"] ~= ns.db, "Mago keeps his own")
    ns.db.profile = "tank"
    check(AntidoteDB.chars["Mago - Forever"].profile == "detox", "changing yours does not touch his")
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
    check(Has(lines, ns.L.TIP_WAITING:match("^[^%%]+")), "how long he has waited")
    M.advance(2)
    check(Has(AntidoteTooltip._lines, "2 s") or Has(AntidoteTooltip._lines, "3 s"), "the waiting time goes up while it is shown")
    sq._scripts.OnMouseDown(sq)
    check(not AntidoteTooltip:IsShown(), "a click hides it")
    M.advance(1)
    check(not AntidoteTooltip:IsShown(), "and it stays hidden on that square")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid4" and M.secureClicks[1].type == "spell", "the click itself casts as always")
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
    check(deepest <= 528 - 24 - 12 + 2 - 16, "every page fits in the window (deepest: " .. deepest .. " px)")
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

section("Languages")
do
    M.errors = {}
    local h = io.popen("lua5.1 check_locales.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    check(out:find("0 problem(s)", 1, true) ~= nil, "every language has every text, same %s/%d and same || as English: " .. out:gsub("\n", " | "))
    check(ns.activeLanguage == "frFR" and ns.L.CFG_TAB_PRIORITIES == "Priorités", "a French client gets French")
    local langs = table.concat(ns:AvailableLanguages(), " ")
    check(langs:find("enUS") and langs:find("deDE") and not langs:find("koKR") and not langs:find("zhCN"),
        "on a French client, every language but Korean and Chinese (no fonts for them): " .. langs)
    M.printed = {}
    SlashCmdList.ANTIDOTE("lang en")
    check(AntidoteDB.language == "enUS" and ns:WantedLanguage() == "enUS", "/anti lang en: English saved for every character")
    check(ns.L.CFG_TAB_PRIORITIES == "Priorités", "nothing changes before the reload (no mixed window)")
    local said = false
    for _, l in ipairs(M.printed) do if l:find("English", 1, true) and l:find("/reload", 1, true) then said = true end end
    check(said, "you are told to reload")
    ns:ToggleConfig(true)
    ns:ShowConfigTab(3)
    local lw = ns.configWidgets.lang
    check(lw.name._text == "English" and lw.reload._enabled ~= false, "the Display tab shows the choice and offers Reload")
    local reloaded = false
    ReloadUI = function() reloaded = true end
    lw.reload._scripts.OnClick(lw.reload)
    check(reloaded, "Reload reloads the interface")
    ReloadUI = nil
    -- what the reload does
    ns:ApplyLocale(ns:WantedLanguage())
    check(ns.L.CFG_TAB_PRIORITIES == "Priorities" and ns.L.LOADED:find("loaded", 1, true), "after the reload: English everywhere")
    check(_G["BINDING_NAME_CLICK AntidoteButton:LeftButton"] == ns.L.BIND_SMART, "key binding labels follow")
    lw.nxt._scripts.OnClick(lw.nxt)
    check(AntidoteDB.language == "deDE", "the arrow goes to the next language (Deutsch)")
    SlashCmdList.ANTIDOTE("lang auto")
    check(AntidoteDB.language == nil and ns:WantedLanguage() == "frFR", "/anti lang auto: back to the game's language")
    M.printed = {}
    SlashCmdList.ANTIDOTE("lang klingon")
    check(AntidoteDB.language == nil and #M.printed == 1, "an unknown language changes nothing")
    for _, code in ipairs(ns.LANGUAGES) do
        ns:ApplyLocale(code)
        local ok = type(ns.L.HELP) == "table" and #ns.L.HELP == #ns.L_EN.HELP and ns.L.CFG_TAB_IGNORE ~= "CFG_TAB_IGNORE"
        check(ok and ns.activeLanguage == code, "language " .. code .. " applies: " .. tostring(ns.L.CFG_TAB_IGNORE))
    end
    ns:ApplyLocale("frFR")
    ns:ToggleConfig(false)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Lighter scans (beta15)")
do
    World13()
    M.errors = {}
    -- Only group members wake the scanner up
    local scans, partial = 0, 0
    local realScan, realChanged = ns.ScanAll, ns.ScanChanged
    ns.ScanAll = function(self, ...) scans = scans + 1 return realScan(self, ...) end
    ns.ScanChanged = function(self, ...) partial = partial + 1 return realChanged(self, ...) end
    M.advance(0.6) -- a forced refresh happens here: counting starts from it
    scans, partial = 0, 0
    M.fire("UNIT_AURA", "nameplate3")
    M.fire("UNIT_AURA", "target")
    M.fire("UNIT_FLAGS", "focus")
    M.advance(0.15)
    check(scans == 0 and partial == 0, "auras of nameplates, target, focus do not trigger a scan")
    M.fire("UNIT_AURA", "raid4")
    M.advance(0.15)
    check(partial == 1 and scans == 0, "an aura change on a group member does")
    scans, partial = 0, 0
    M.fire("UNIT_AURA", M.secret("raid4"))
    M.advance(0.15)
    check(scans == 1 and #M.errors == 0, "an unreadable unit token reads everyone again (safe side)")
    scans, partial = 0, 0
    M.advance(0.5)
    check(scans == 1, "the forced refresh (range, deaths) still runs twice a second")
    ns.ScanAll, ns.ScanChanged = realScan, realChanged

    -- A square is repainted only when what it shows changes
    SetAuras("raid4", { { id = 1201, type = "Magic" } })
    local sq = Sq13("raid4")
    local fill, hint = sq.fill, sq.hint1
    local paints, hints = 0, 0
    local realPaint, realHint = fill.SetVertexColor, hint.SetTextColor
    fill.SetVertexColor = function(self, ...) paints = paints + 1 return realPaint(self, ...) end
    hint.SetTextColor = function(self, ...) hints = hints + 1 return realHint(self, ...) end
    for _ = 1, 3 do ns:ScanAll() end
    check(paints == 0 and hints == 0, "same debuff: the square is not repainted on every scan")
    SetAuras("raid4", { { id = 1202, type = "Disease" } })
    local col = C_UnitAuras.GetAuraDispelTypeColor("raid4", 1202, ns.curve)
    local vc = fill._vc
    check(paints == 1 and vc and vc[1] == col.r and vc[2] == col.g and vc[3] == col.b, "another debuff: repainted once, in its colour")
    check(hints == 1, "and its \"1\"/\"2\" hint too")
    Fight(true)
    paints = 0
    for _ = 1, 3 do ns:ScanAll() end
    check(paints == 0, "in combat too: nothing repainted while nothing changes")
    SetAuras("raid4", { { id = 1203, type = "Magic" } })
    check(paints == 1 and fill._secretColor == true, "a new debuff in combat: repainted with the secret colour, untouched")
    Fight(false)
    -- fallback colour (no colour curve): painted again on the next scan, as before
    local curve = ns.curve
    ns.curve = nil
    SetAuras("raid4", { { id = 1204, type = "Magic" } })
    local p1 = paints
    ns:ScanAll()
    check(paints == p1 + 1, "a fallback colour is repainted on the next scan")
    ns.curve = curve
    ns:ScanAll()
    local p2 = paints
    ns:ScanAll()
    check(paints == p2, "back to the game's colour: stable again")
    -- new spells: the hints are repainted
    local h1 = hints
    ns:DetectSpells()
    ns:ScanAll()
    local h2 = hints
    ns:ScanAll()
    check(h2 > h1 and hints == h2, "spells changed: hints repainted once")
    fill.SetVertexColor, hint.SetTextColor = nil, nil

    -- No temporary tables for players without debuffs; name lists reused but current
    -- (beta17) Antidote reads the game's own list: it creates nothing more than the game does
    local function Garbage(fn)
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 200 do fn() end
        local kb = collectgarbage("count") - before
        collectgarbage("restart")
        return kb
    end
    M.units.raid3.auras = { { id = 1199, type = "Magic" }, { id = 1198, type = "Disease" } }
    local raw = Garbage(function() C_UnitAuras.GetUnitAuraInstanceIDs("raid3", "HARMFUL|RAID", 40) end)
    local mine = Garbage(function() ns.AuraIDs("raid3", "HARMFUL|RAID", 40) end)
    local none = Garbage(function() ns.AuraIDs("raid6", "HARMFUL|RAID", 40) end)
    local rawNone = Garbage(function() C_UnitAuras.GetUnitAuraInstanceIDs("raid6", "HARMFUL|RAID", 40) end)
    check(mine <= raw * 1.05 + 0.01 and none <= rawNone * 1.05 + 0.01, ("reading debuffs creates nothing beyond the game's own list (%.1f KB for %.1f KB)"):format(mine, raw))
    M.units.raid3.auras = {}
    local a = ns.AuraIDs("raid6", "HARMFUL|RAID", 40)
    SetAuras("raid4", { { id = 1205, type = "Magic", spellId = 6001, name = "Brûlure de mana" } })
    SetAuras("raid4", { { id = 1206, type = "Magic", spellId = 6002, name = "Trait de givre" } })
    local names = St("raid4").auraNames
    check(names and #names == 1 and names[1] == "Trait de givre", "debuff names follow the current debuffs (the reused list is emptied)")
    SetAuras("raid4", {})
    check(a[1] == nil and next(a) == nil, "a list read earlier was never written into")

    -- /anti status: Antidote's CPU time, from the game's own profiler
    C_AddOnProfiler = {
        IsEnabled = function() return true end,
        GetAddOnMetric = function(name, metric)
            return name == "Antidote" and ({ [1] = 0.0421, [2] = 0.1337, [4] = 2.25 })[metric] or 0
        end,
    }
    Enum.AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3, PeakTime = 4 }
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_CPU:format(0.0421, 0.1337, 2.25)), "/anti status shows Antidote's CPU time")
    C_AddOnProfiler.IsEnabled = function() return false end
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_CPU_OFF), "profiler switched off in the game: it says so")
    C_AddOnProfiler = nil
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_CPU:match("^[^%%]+")), "no profiler in the client: no line")
    Enum.AddOnProfilerMetric = nil
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Names with accents and Cyrillic (beta16)")
do
    World13()
    M.errors = {}
    local Lw = ns.Lower
    check(Lw("Élise") == "élise" and Lw("ÉLODIE") == "élodie" and Lw("Œil") == "œil" and Lw("ÇA") == "ça", "French capitals")
    check(Lw("Überwältigen") == "überwältigen" and Lw("Ñandú") == "ñandú" and Lw("ÀÉÎÕÜ") == "àéîõü", "German, Spanish, Portuguese, Italian capitals")
    check(Lw("Артём") == "артём" and Lw("ЁЖИК") == "ёжик" and Lw("Немота") == "немота" and Lw("ЯРОСТЬ") == "ярость", "Cyrillic capitals")
    check(Lw("Łukasz") == "łukasz" and Lw("Ÿ") == "ÿ" and Lw("ŽOFIE") == "žofie" and Lw("ĞĚŠ") == "ğěš", "Latin Extended-A capitals")
    check(Lw("élise") == "élise" and Lw("×÷") == "×÷" and Lw("ß") == "ß" and Lw("团队") == "团队" and Lw("공격대") == "공격대", "lowercase, signs and scripts without case untouched")
    check(Lw(Lw("Артём Élise")) == "артём élise" and Lw(nil) == nil, "stable, and safe on nil")
    -- a raid member whose name starts with an accent, typed in lowercase
    M.units.raid3.name = "Élise"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    SlashCmdList.ANTIDOTE("tank add élise")
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local isTank = false
    for _, t in ipairs(ns:KnownTanks()) do if t.unit == "raid3" then isTank = true end end
    check(isTank, "/anti tank add élise: Élise counts as a tank")
    SlashCmdList.ANTIDOTE("skip add ÉLISE")
    check(ns:IsSkipped(ns.unitInfo.raid3), "/anti skip add ÉLISE: Élise is skipped")
    SlashCmdList.ANTIDOTE("skip clear")
    SlashCmdList.ANTIDOTE("tank clear")
    M.units.raid3.name = "Voleur"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    -- a debuff name typed in lowercase
    SlashCmdList.ANTIDOTE("ignore add немота")
    SetAuras("raid4", { { id = 1301, type = "Magic", spellId = 7701, name = "Немота" } })
    check(not St("raid4").curable and Has(St("raid4").ignoredNames, "Немота"), "/anti ignore add немота: the game's \"Немота\" is ignored")
    SlashCmdList.ANTIDOTE("ignore del НЕМОТА")
    SetAuras("raid4", { { id = 1302, type = "Magic", spellId = 7701, name = "Немота" } })
    check(St("raid4").curable, "/anti ignore del НЕМОТА removes it")
    SetAuras("raid4", {})
    -- raid rules from a leader: names lowered the same way
    local data = ns.DecodeRules("v3;smart;;111m;Élise;Артём;ÖDLAND;")
    check(data and data.tankNames["élise"] and data.priorityNames[1] == "артём" and data.skipNames["ödland"], "raid rules: names lowered the same way on every screen")
    -- /anti copy with an accented character name
    AntidoteDB.chars["Élodie - Forever"] = { profile = "tank" }
    M.printed = {}
    SlashCmdList.ANTIDOTE("copy élodie")
    check(ns.db.profile == "tank" and Has(M.printed, "Élodie - Forever"), "/anti copy élodie finds \"Élodie - Forever\"")
    AntidoteDB.chars["Élodie - Forever"] = nil
    -- logins (beta40: settings kept from version 9 on, converted, checked)
    local function Login(case)
        local h = io.popen("lua5.1 test_login.lua " .. dir .. " " .. case .. " 2>&1")
        local out = h:read("*a")
        h:close()
        return out, (out:gsub("\n", " "))
    end
    local out, line = Login("old")
    check(out:find("key=Moi Lumière - Forever chars=1 size=20 debug=false hint=true version=10", 1, true) ~= nil,
        "settings older than beta32: dropped once (defaults, welcome message), saved under the full name: " .. line)
    check(out:find("next size=30 version=10", 1, true) ~= nil and out:find("errors=0", 1, true) ~= nil,
        "the next login keeps them: " .. line)
    out, line = Login("v9")
    check(out:find("size=30 columns=5 profile=tank tank=true version=10 seen=true pending=true witness=M", 1, true) ~= nil
        and out:find("errors=0", 1, true) ~= nil,
        "beta32 to beta39 settings: kept and converted (a debuff received from one player waits for a second): " .. line)
    out, line = Login("newer")
    check(out:find("size=26 future=kept option=3 version=99 notice=true", 1, true) ~= nil and out:find("errors=0", 1, true) ~= nil,
        "settings of a later version: kept as they are, a notice, the version is not lowered: " .. line)
    out, line = Login("broken")
    check(out:find("size=20 columns=40 spacing=0 scale=1 point=true profile=smart filter=mine sound=true prio=lame val skip=true order=ok ignore=1 spot=true master=false spells=table", 1, true) ~= nil
        and out:find("errors=0", 1, true) ~= nil,
        "values of the wrong type or out of range: back to the defaults or within limits, the rest kept: " .. line)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Rescan only the players who changed (beta16)")
do
    World13()
    M.errors = {}
    ns.db.share = true
    M.units.raid5.class = "PRIEST" -- a second priest: who takes whom is compared too
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local reads = {}
    local realScanUnit = ns.ScanUnit
    ns.ScanUnit = function(self, info, ...) reads[#reads + 1] = info.unit return realScanUnit(self, info, ...) end
    M.advance(0.6)
    wipe(reads)
    M.units.raid4.auras = { { id = 1401, type = "Magic" } }
    M.fire("UNIT_AURA", "raid4")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid4" and St("raid4").curable, "an aura change: only that player is read again")
    wipe(reads)
    M.units.raid1.auras = { { id = 1402, type = "Magic" } }
    M.fire("UNIT_AURA", "player")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid1" and St("raid1").curable, "\"player\" in a raid: your own raid square, nobody else")
    M.units.party1 = M.units.raid2
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    wipe(reads)
    M.fire("UNIT_AURA", "party1")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid2", "partyN in a raid (your group): mapped to the raid square")
    M.units.party1 = nil
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    wipe(reads)
    M.fire("UNIT_AURA", "raidpet3")
    M.advance(0.12)
    check(#reads == 0, "a pet Antidote does not track: ignored")
    wipe(reads)
    M.fire("UNIT_AURA", "party4")
    M.advance(0.12)
    check(#reads == #ns.roster, "a group token it cannot place: everyone read again (safe side)")
    -- range moves without any event: kept fresh for players with a debuff
    M.advance(0.6)
    M.units.raid4.inRange = false
    M.units.raid6.auras = { { id = 1403, type = "Curse" } }
    M.fire("UNIT_AURA", "raid6")
    M.advance(0.12)
    check(St("raid4").inRange == false, "range of a player with a debuff follows on the next scan, without an event of his own")
    M.units.raid4.inRange = true
    -- new spells: everyone read again at once
    M.advance(0.6)
    wipe(reads)
    ns:DetectSpells()
    M.advance(0.12)
    check(#reads == #ns.roster, "spells changed: everyone read again")
    ns.ScanUnit = realScanUnit

    -- Whatever happens, a full scan right after never finds anything the partial scans missed
    local function Snap()
        local t = { ns.nextUnit or "-", tostring(ns.curableCount) }
        local owner, second = ns.share.owner or {}, ns.share.second or {}
        for _, info in ipairs(ns.roster) do
            local s = ns.state[info.unit] or {}
            t[#t + 1] = table.concat({ info.unit, tostring(s.curable), tostring(s.cc), tostring(s.charmed),
                tostring(s.inRange), tostring(s.auraID), tostring(s.dead), tostring(s.offline),
                tostring(owner[info.unit] and owner[info.unit].unit), tostring(second[info.unit] and second[info.unit].unit) }, ",")
        end
        return table.concat(t, ";")
    end
    for _, u in pairs(M.units) do u.auras = {} end
    M.fire("UNIT_AURA")
    M.advance(0.6)
    math.randomseed(1601)
    local units = { "raid1", "raid2", "raid3", "raid4", "raid5", "raid6" }
    local nextId, diff, steps, curableSeen, charmedSeen = 1500, 0, 400, 0, 0
    for step = 1, steps do
        if step == 101 then Fight(true) elseif step == 301 then Fight(false) end
        local u = units[math.random(#units)]
        local x = M.units[u]
        local r = math.random(8)
        if r == 1 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Magic" } }; M.fire("UNIT_AURA", u)
        elseif r == 2 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Disease", cc = math.random() < 0.5 } }; M.fire("UNIT_AURA", u)
        elseif r == 3 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Curse" } }; M.fire("UNIT_AURA", u)
        elseif r == 4 then x.auras = {}; M.fire("UNIT_AURA", u)
        elseif r == 5 then x.inRange = not (x.inRange ~= false) -- range moves without an event of its own
        elseif r == 6 and u ~= "raid1" then x.hostile = not x.hostile; x.charmed = x.hostile; M.fire("UNIT_FLAGS", u)
        elseif r == 7 then x.offline = not x.offline; M.fire("UNIT_CONNECTION", u)
        else x.dead = not x.dead; if x.dead then x.auras = {} end; M.fire("UNIT_AURA", u) end
        -- in a fight buffs come and go all the time: someone else's auras change too
        if r == 5 or math.random() < 0.5 then M.fire("UNIT_AURA", units[math.random(#units)]) end
        M.advance(0.1 + math.random() * 0.05)
        curableSeen = curableSeen + ns.curableCount
        for _, uu in ipairs(units) do if ns.state[uu] and ns.state[uu].charmed then charmedSeen = charmedSeen + 1 end end
        local a = Snap()
        ns:ScanAll()
        if Snap() ~= a then diff = diff + 1 end
    end
    for _, x in pairs(M.units) do x.hostile, x.charmed, x.offline, x.dead, x.inRange, x.auras = nil, nil, nil, nil, true, {} end
    M.fire("UNIT_AURA")
    M.advance(0.6)
    -- (beta34: a mind-controlled player is no longer counted as curable)
    check(diff == 0 and curableSeen > 100 and charmedSeen > 50, ("%d random changes in and out of combat (debuffs, crowd control, range, mind control, deaths, disconnections): %d difference(s) with a full scan"):format(steps, diff))
    ns.db.share = false
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("More debuffs, hidden list per fight (beta17)")
do
    World13()
    M.errors = {}
    -- crowd control as the 9th debuff of a player
    local list = {}
    for i = 1, 8 do list[i] = { id = 1700 + i, type = "Magic" } end
    list[9] = { id = 1709, type = "Magic", cc = true }
    SetAuras("raid4", list)
    check(St("raid4").curable and St("raid4").cc, "crowd control as a 9th debuff is still seen")
    SetAuras("raid4", {})
    -- the hidden list is reported after the fight, and forgotten at the next one
    SetAuras("raid4", { { id = 1710, type = "Magic" } })
    M.hideAuraList = true
    Fight(true)
    M.hideAuraList = false
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_HIDDEN:sub(1, 20)), "after a fight where the game hid the list, /anti status still says so")
    Fight(true)
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_HIDDEN:sub(1, 20)), "after a normal fight, it no longer does")
    SetAuras("raid4", {})
    -- the decurse button is repainted only when what it shows changes
    local ov = ns.spotOverlay
    SetAuras("raid4", { { id = 1720, type = "Magic" } })
    local paints = 0
    local realTex = ov.icon1.SetTexture
    ov.icon1.SetTexture = function(self, ...) paints = paints + 1 return realTex(self, ...) end
    for _ = 1, 3 do ns:ScanAll() end
    check(ns.nextUnit == "raid4" and paints == 0, "same next player: the button is not repainted")
    SetAuras("raid2", { { id = 1721, type = "Magic" } }) -- the tank comes first
    check(ns.nextUnit == "raid2" and paints >= 1, "another next player: repainted")
    ov.icon1.SetTexture = nil
    check(ov.glow:IsShown() and ns.spotButton:GetAttribute("atd-autounit") == "raid2", "the button points at the new next player")
    SetAuras("raid2", {})
    SetAuras("raid4", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Commands within limits, lists shown without sharing (beta19)")
do
    World13()
    M.errors = {}
    local g = ns.db.grid
    local saved = { g.size, g.columns, g.spacing, g.scale }
    local ok = pcall(SlashCmdList.ANTIDOTE, "scale 0")
    check(ok and g.scale == 0.5 and #M.errors == 0, "/anti scale 0: kept within 0.5-2, no error (the game refuses a scale of 0)")
    SlashCmdList.ANTIDOTE("size 0")
    SlashCmdList.ANTIDOTE("cols -5")
    SlashCmdList.ANTIDOTE("spacing -3")
    check(g.size == 12 and g.columns == 1 and g.spacing == 0, "size, columns and spacing kept within the limits of the sliders")
    SlashCmdList.ANTIDOTE("size 100")
    SlashCmdList.ANTIDOTE("cols 7.6")
    check(g.size == 40 and g.columns == 8, "and on the high side, in whole numbers")
    g.size, g.columns, g.spacing, g.scale = saved[1], saved[2], saved[3], saved[4]
    ns:LayoutGrid()
    ns:LayoutSpot()
    -- showing a list is not a change
    ns.cdb.master = true
    SlashCmdList.ANTIDOTE("master on")
    M.advance(4)
    M.sent = {}
    SlashCmdList.ANTIDOTE("prio list")
    SlashCmdList.ANTIDOTE("tank list")
    M.advance(4)
    local resent = 0
    for _, m in ipairs(M.sent) do if m.msg:find("^R:") then resent = resent + 1 end end
    check(resent == 0, "/anti prio list and /anti tank list: the master does not send his rules again")
    SlashCmdList.ANTIDOTE("master off")
    ns.cdb.master = false
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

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
    -- only one player to cure: he stays chosen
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
    check(sq and sq.engine._shown and shown and shown._type == "Magic", "the game lights his square with the Magic colour")
    check(sq.engineC._slots[1].filter == "HARMFUL|RAID", "its slots use your filter, as out of combat (beta36)")
    -- a Magic debuff the game says you cannot remove: never lit (beta36)
    SetAuras("raid3", { { id = 2899, type = "Magic", spellId = 779001, notRaid = true } })
    M.advance(0.6)
    check(St("raid3").hidden and not (sq.engineC and M.EngineVisible(sq.engineC)), "a debuff the game says you cannot remove does not light his square")
    SetAuras("raid3", { stun })
    M.advance(0.6)
    check(M.EngineVisible(sq.engineC) ~= nil, "the stun lights it again")
    -- the probe says what each filter of the game returned
    local probed = false
    for _, l in ipairs(M.printed) do
        if tostring(l):find(ns.L.PROBE_YES, 1, true) and tostring(l):find("Voleur", 1, true) then probed = true end
    end
    check(probed, "debug probe: a line for him, auras secret = yes, with each filter's count")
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
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid4", "key 2 over a game-lit square casts on him")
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

section("Debuffs learned out of combat (beta27)")
do
    World13()
    M.errors = {}
    ClearLearned()
    M.neverSecret[777001] = true
    M.neverSecretCast[777001] = true
    SetAuras("raid3", { { id = 2711, type = "Magic", spellId = 777001, name = "Fièvre noire" } })
    SetAuras("raid4", { { id = 2712, type = "Disease", spellId = 777002, name = "Peste" } })
    local e1, e2 = ns.learned[777001], ns.learned[777002]
    check(e1 and e1.t == "Magic" and e1.n == "Fièvre noire" and e1.s == 0 and e1.c == 0, "a magic debuff the game never hides: learned, readable in combat, announced by its cast")
    check(e2 and e2.t == "Disease" and e2.s == 2, "a disease the game hides in combat: learned as such")
    local c = ns:KnownCounts()
    check(c.total == 2 and c.seen == 2 and c.readable == 1 and c.cast == 1, "counted: 2 learned, 1 readable in combat, 1 announced")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_LEARNED:format(2, 2, 0, 0, 1, 1)), "/anti status gives the counts")
    -- ignored debuffs are not learned, nor anything in combat
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    Fight(true)
    SetAuras("raid3", { { id = 2713, type = "Magic", spellId = 777003 } })
    Fight(false)
    SetAuras("raid3", {})
    check(ns.learned[777003] == nil or ns.learned[777003].t == "Magic", "in combat nothing is read; seen again after the fight it is learned normally")
    check(AntidoteDB.learned == ns.learned, "kept for every character (account-wide)")
    ClearLearned()
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("In combat, what the game never hides; incoming casts; game sounds (beta28)")
do
    World13()
    M.errors, M.blocked = {}, {}
    ClearLearned()
    M.neverSecret = { [778001] = true, [778003] = true }
    M.auraSounds, M.soundsPlayed = {}, {}
    -- learned out of combat: a magic debuff the game never hides, a disease it hides,
    -- crowd control (never hidden) on the healer
    SetAuras("raid3", { { id = 2801, type = "Magic", spellId = 778001, name = "Brûlure" } })
    SetAuras("raid4", { { id = 2802, type = "Disease", spellId = 778002, name = "Peste" } })
    SetAuras("raid5", { { id = 2803, type = "Magic", spellId = 778003, name = "Sommeil", cc = true } })
    check(ns.learned[778003] and ns.learned[778003].cc, "crowd control is remembered with the debuff")
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    SetAuras("raid5", {})
    local w = {}
    for _, id in ipairs(ns.watchList) do w[id] = true end
    check(w[778001] and w[778003] and not w[778002] and #ns.watchList == 2, "watched in combat: the never-secret debuffs you cure, not the hidden one")
    -- the game hides the list; the never-secret debuff is seen anyway
    M.hideAuraList = true
    Fight(true)
    SetAuras("raid3", { { id = 2811, type = "Magic", spellId = 778001, name = "Brûlure" } })
    SetAuras("raid4", { { id = 2812, type = "Disease", spellId = 778002, name = "Peste" } })
    M.advance(0.3)
    local s3 = St("raid3")
    check(s3.hidden and s3.curable and s3.watched and s3.dispelName == "Magic", "the game hides the list, yet Antidote sees this debuff (never secret)")
    check(ns.nextUnit == "raid3" and SpotGrey(), "in combat again: next player found, the button stays grey (out of combat only, beta35)")
    check(ns.spotOverlay.corner == nil, "no small '?' in its corner any more (beta35): lit or grey only")
    local sq3, sq4 = Sq13("raid3"), Sq13("raid4")
    check(sq3.fill._shown and not sq3.engine._shown and sq3.glow._shown, "his square: Antidote's own colour and halo")
    check(sq4.engine._shown and not St("raid4").curable and M.EngineVisible(sq4.engineC)._type == "Disease", "the hidden disease: lit by the game, not chosen by Antidote")
    -- crowd control on the healer comes first, in combat too
    SetAuras("raid5", { { id = 2813, type = "Magic", spellId = 778003, name = "Sommeil", cc = true } })
    M.advance(0.3)
    check(St("raid5").cc and ns.nextUnit == "raid5", "crowd control on the healer (remembered): he comes first, in combat")
    -- cost: a few lookups, each player at most 5 times a second
    M.spellLookups = 0
    for _ = 1, 10 do M.fire("UNIT_AURA") M.advance(0.1) end
    check(M.spellLookups <= 6 * 2 * 6, "lookups stay bounded (" .. M.spellLookups .. " in 1 s for 6 players, 2 spells)")
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    SetAuras("raid5", {})
    M.hideAuraList = false
    Fight(false)
    -- the ignore list still applies
    SlashCmdList.ANTIDOTE("ignore add 778001")
    M.hideAuraList = true
    Fight(true)
    SetAuras("raid3", { { id = 2821, type = "Magic", spellId = 778001, name = "Brûlure" } })
    M.advance(0.3)
    check(not St("raid3").curable, "an ignored debuff is not chosen, in combat either")
    SetAuras("raid3", {})
    M.hideAuraList = false
    Fight(false)
    SlashCmdList.ANTIDOTE("ignore del 778001")
    -- incoming: an enemy casting a learned debuff the game shows
    Fight(true)
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate3", "Cast-1", 778001)
    check(ns.spotOverlay.badge:IsShown(), "an enemy casts it: the button shows '!' before anyone is hit")
    do
        M.mouseOver = ns.spotFrame
        ns.spotButton._scripts.OnEnter(ns.spotButton)
        local says = false
        for _, l in ipairs(_G.AntidoteTooltip._lines or {}) do if l == ns.L.INCOMING:format("Brûlure") then says = true end end
        check(says, "and its tooltip names the debuff")
        M.mouseOver = nil
        ns.spotButton._scripts.OnLeave(ns.spotButton)
    end
    M.advance(3.2)
    check(not ns.spotOverlay.badge:IsShown(), "gone 3 seconds later")
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "raid6", "Cast-2", 778001)
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate4", "Cast-3", M.secret(778001))
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate5", "Cast-4", 999999)
    M.advance(0.1)
    check(ns.incoming == nil, "your group casting it, a hidden cast, an unknown spell: nothing announced")
    Fight(false)
    -- sounds played by the game for the hidden debuffs, tanks and healers urgent
    M.advance(1.2)
    check(#M.blocked == 0, "nothing registered in combat")
    local n = M.AuraSoundCount()
    check(n == 6 and ns.Engine.soundSpells == 1 and ns.Engine.soundPlayers == 6, "the hidden disease is registered for the 6 players (the never-secret ones ring through Antidote): " .. n)
    M.soundsPlayed = {}
    M.AuraLanded("raid2", 778002)
    M.AuraLanded("raid4", 778002)
    M.AuraLanded("raid4", 778001)
    check(#M.soundsPlayed == 2 and M.soundsPlayed[1]:find("urgent", 1, true) and M.soundsPlayed[2]:find("alert", 1, true),
        "the tank gets the urgent tone, the rogue the normal one; a never-secret debuff rings through Antidote instead")
    local reg
    for _, r in pairs(M.auraSounds) do reg = r end
    check(reg.info.throttleSeconds == 3 and reg.info.outputChannel == "Master", "3 seconds between two plays, Master channel, like Antidote's alert")
    SlashCmdList.ANTIDOTE("sound off")
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "/anti sound off: every registration removed")
    SlashCmdList.ANTIDOTE("sound on")
    M.advance(1.2)
    check(M.AuraSoundCount() == 6, "/anti sound on: registered again")
    SlashCmdList.ANTIDOTE("engine off")
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "/anti engine off: the game's sounds go too")
    SlashCmdList.ANTIDOTE("engine on")
    M.advance(1.2)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_SOUNDS:format(1, 6)), "/anti status gives the counts")
    M.hideAuraList = false
    ClearLearned()
    M.neverSecret = {}
    ns:OnDebuffLearned()
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "nothing learned: nothing registered")
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("One block, the decurse button at the top (beta29)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local g = ns.gridFrame
    local px = ns.OnePixel(g)
    local cfg = ns.db.grid
    local function Shown()
        local n = 0
        for _, sq in ipairs(ns.squares) do if sq:IsShown() then n = n + 1 end end
        return n
    end
    local raidW = g._w
    -- the button's place on screen: the block's corner plus its place in the block
    local function ButtonX() return g._points[1][4] + ns.spotFrame._points[1][4] end
    local raidX = ButtonX()
    local cells = math.min(cfg.columns, #ns.roster)
    check(math.abs(raidW - (2 * 4 + cells * (cfg.size + cfg.spacing) - cfg.spacing) * px) < 1e-6, "a raid: as wide as its widest row (beta30)")
    -- solo without a pet: the button and your own square under it (beta31)
    M.raid, M.party = false, false
    M.units = { player = U("Moi", "PRIEST", nil) }
    M.units.player.inRange = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    check(#ns.roster == 1 and Shown() == 1 and ns.squares[1].unit == "player" and ns.spotFrame:IsShown(),
        "solo without a pet: the button and your own square (beta31)")
    check(math.abs(g._w - (4 + ns.spotFrame._w / px + 4) * px) < 1e-6, "solo: the block is just as wide as the button")
    check(math.abs(ButtonX() - raidX) < 1e-6, "the button never moves on screen")
    check(math.abs(g._h - (4 + ns.spotFrame._w / px + 4 + cfg.size + 4) * px) < 1e-6, "solo: the button, then your square (44 x 68 by default)")
    do
        local sq = ns.squares[1]
        local sqCentre = sq._points[1][4] + sq._w / 2
        local btnCentre = ns.spotFrame._points[1][4] + ns.spotFrame._w / 2
        check(math.abs(sqCentre - btnCentre) <= px, "your square is centred under the button")
    end
    -- in combat, the game hides your debuffs: the button shows "?", your square still casts on you
    M.inCombat = true
    M.fire("PLAYER_REGEN_DISABLED")
    M.hideAuraList = true
    M.units.player.auras = { { id = 2902, type = "Magic" } }
    M.fire("UNIT_AURA", "player")
    M.advance(0.6)
    check(ns.listHiddenNow and ns.nextUnit == nil and SpotGrey(), "solo in combat, debuffs hidden: the button is grey")
    M.secureClicks = {}
    ns.squares[1]:Click("LeftButton", true)
    local sc = M.secureClicks[#M.secureClicks]
    check(sc and sc.unit == "player" and sc.spell == "Dissipation de la magie", "your square still casts on you (left click: spell 1)")
    M.advance(0.3)
    M.hideAuraList = false
    M.units.player.auras = {}
    M.inCombat = false
    M.fire("PLAYER_REGEN_ENABLED")
    M.fire("UNIT_AURA", "player")
    M.advance(0.6)
    SetAuras("player", { { id = 2901, type = "Disease" } })
    M.secureClicks = {}
    ns.spotButton:Click("RightButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(ns.nextUnit == "player" and c and c.unit == "player" and c.spell == "Abolir maladie", "solo: the button cures yourself")
    M.advance(0.3)
    SetAuras("player", {})
    -- with a pet: your square and your pet's
    M.units.pet = U("Toutou", "WARRIOR", nil)
    M.units.pet.inRange = true
    M.fire("UNIT_PET", "player")
    M.advance(0.6)
    check(#ns.roster == 2 and Shown() == 2, "solo with a pet: your square and your pet's are back")
    M.units.pet = nil
    M.fire("UNIT_PET", "player")
    M.advance(0.6)
    -- the button turned off: your square alone
    SlashCmdList.ANTIDOTE("button off")
    M.advance(0.2)
    check(Shown() == 1 and not ns.spotFrame:IsShown(), "button off: your square alone")
    SlashCmdList.ANTIDOTE("button on")
    M.advance(0.2)
    check(Shown() == 1 and ns.spotFrame:IsShown(), "button on again: the button and your square")
    -- /anti status says whether the button is on
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.SPOT_ON), "/anti status: the button is on")
    World13()
    -- the game blocks an action: counted, the button keeps working out of combat
    SetAuras("raid3", { { id = 2903, type = "Magic" } })
    Fight(true)
    M.fire("ADDON_ACTION_BLOCKED", "Antidote", "Frame:Show()")
    M.advance(0.3)
    Fight(false)
    M.advance(0.3)
    M.secureClicks = {}
    ns.spotButton:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid3", "after a blocked action, out of combat it still casts on the next player")
    wipe(ns.fails)
    M.advance(0.3)
    Fight(false)
    SetAuras("raid3", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Reference scale, alarm clock, vanishing block (beta30)")
do
    check(ns.DEFAULTS.grid.size == 20 and ns.DEFAULTS.grid.spacing == 2 and ns.DEFAULTS.soundChoice == "alarm", "new defaults")
    check(ns.SOUND_ORDER[1] == "alarm" and ns.SOUND_ORDER[2] == "bell", "the alarm clock is first in the list")

    -- the block hid itself for a moment (the spell book answered late) and stayed hidden
    local grid = ns.gridFrame
    check(grid:IsShown() and ns.gridHidden == nil, "block shown")
    local saved = ns.spells.slot1
    ns.spells.slot1 = nil
    ns:LayoutGrid() M.advance(0.1)
    check(not grid:IsShown() and ns.gridHidden == "nospell", "no spell found: hidden, and the reason is kept for /anti status")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Printed(ns.L.STATUS_BLOCK_HIDDEN:format(ns.L.HIDDEN_nospell)), "/anti status says why the block is hidden")
    ns.spells.slot1 = saved
    M.fire("SPELLS_CHANGED") M.advance(2)
    check(grid:IsShown() and ns.gridHidden == nil and ns.spotFrame:IsShown(), "spells known again: the block and the button come back by themselves")
    ns.db.grid.shown = false
    ns:LayoutGrid() M.advance(0.1)
    check(ns.gridHidden == "setting", "hidden by the option: reason 'setting'")
    ns.db.grid.shown = true
    ns:LayoutGrid() M.advance(0.1)

    -- The block grows around its top centre; the button never moves (beta30)
    World13()
    ns.db.includePets = false
    local g = ns.gridFrame
    local px = ns.OnePixel(g)
    local cfg = ns.db.grid
    local cols = cfg.columns
    local step = (cfg.size + cfg.spacing) * px
    local function ButtonX() return g._points[1][4] + ns.spotFrame._points[1][4] end
    local function ButtonCentre() return ButtonX() + ns.spotFrame._w / 2 end
    -- screen centres of the shown squares, in roster order
    local function Centres()
        local list = {}
        for _, sq in ipairs(ns.squares) do
            if sq:IsShown() and sq.unit then
                list[#list + 1] = { x = g._points[1][4] + sq._points[1][4] + sq._w / 2, y = sq._points[1][5] }
            end
        end
        return list
    end
    local function Group(n)
        M.raid, M.party = n > 5, n > 1 and n <= 5
        M.units = { player = U("Moi", "PRIEST", "HEALER") }
        M.units.player.inRange = true
        M.partyList = {}
        for i = 2, n do
            local key = (n > 5) and ("raid" .. i) or ("party" .. (i - 1))
            M.units[key] = U("J" .. i, "WARRIOR", "DAMAGER")
            M.units[key].inRange = true
            if n <= 5 then M.partyList[#M.partyList + 1] = key end
        end
        if n > 5 then M.units.raid1 = M.units.player end
        M.fire("GROUP_ROSTER_UPDATE")
        M.advance(0.6)
    end
    Group(1)
    local x0, c0 = ButtonX(), ButtonCentre()
    check(#ns.roster == 1 and #Centres() == 1 and math.abs(Centres()[1].x - c0) <= px and math.abs(g._w - (8 * px + ns.spotFrame._w)) < 1e-6,
        "solo: the button and your square centred under it")
    Group(2)
    local c = Centres()
    check(#c == 2 and math.abs(ButtonX() - x0) < 1e-6, "two players: the button has not moved")
    check(#c == 2 and math.abs((c[1].x + c[2].x) / 2 - c0) <= px, "two players: both squares centred under the button")
    Group(3)
    c = Centres()
    check(#c == 3 and math.abs(c[2].x - c0) <= px, "three players: the middle square sits under the button's centre")
    check(math.abs(ButtonX() - x0) < 1e-6, "three players: the button has not moved")
    Group(math.min(cols, 40))
    c = Centres()
    check(#c == cols and math.abs(g._w - (8 * px + cols * step - cfg.spacing * px)) < 1e-6, "a full row: the block is as wide as Columns")
    Group(cols + 3)
    c = Centres()
    check(#c == cols + 3 and math.abs(c[cols + 1].x - c[1].x) < 1e-6 and math.abs(c[cols + 3].x - c[3].x) < 1e-6,
        "a second row keeps the columns of the first one, starting on the left (not centred)")
    check(math.abs(ButtonX() - x0) < 1e-6, "a raid: the button has not moved")
    -- someone leaves during a fight: nothing moves before the end of the fight
    M.inCombat = true
    M.fire("PLAYER_REGEN_DISABLED")
    local before = Centres()
    M.units["raid" .. (cols + 3)] = nil
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local during = Centres()
    local still = #during == #before
    for i = 1, math.min(#before, #during) do still = still and math.abs(before[i].x - during[i].x) < 1e-6 end
    check(still and #M.blocked == 0, "a player leaves in combat: no square moves until the fight ends")
    M.inCombat = false
    M.fire("PLAYER_REGEN_ENABLED")
    M.advance(0.6)
    check(#Centres() == cols + 2 and math.abs(ButtonX() - x0) < 1e-6, "after the fight: his square is gone, the button has not moved")
    World13()

    -- Esc > Options > AddOns > Antidote: the short page as before; its button opens
    -- Antidote's window and closes the game's panel
    local canvas = M.settingsCanvas
    check(canvas ~= nil, "Antidote has a page in the game's settings")
    if canvas then
        local open
        for _, c in ipairs(canvas._children or {}) do
            if c._scripts and c._scripts.OnClick then open = c end
        end
        check(open ~= nil and canvas._scripts.OnShow == nil, "the page has its button and opens nothing by itself")
        if _G.AntidoteConfig then AntidoteConfig:Hide() end
        SettingsPanel:Show()
        canvas._parent = SettingsPanel
        canvas:Show()
        M.hiddenPanels = {}
        M.advance(0.5)
        check(SettingsPanel:IsShown() and not (_G.AntidoteConfig and AntidoteConfig:IsShown()),
            "picking Antidote in the game's settings shows its page: the game's panel stays open")
        open._scripts.OnClick(open, "LeftButton")
        M.advance(0.1)
        check(AntidoteConfig and AntidoteConfig:IsShown() and not SettingsPanel:IsShown() and M.hiddenPanels[1] == SettingsPanel,
            "its button opens Antidote's window and closes the game's panel")
        -- in combat: the window opens, the game's panel is left alone
        AntidoteConfig:Hide()
        SettingsPanel:Show()
        M.hiddenPanels = {}
        M.inCombat = true
        open._scripts.OnClick(open, "LeftButton")
        M.advance(0.1)
        check(AntidoteConfig:IsShown() and SettingsPanel:IsShown() and #M.hiddenPanels == 0, "in combat the game's panel is left alone")
        M.inCombat = false
        AntidoteConfig:Hide()
        SettingsPanel:Hide()
        canvas._parent = nil
    end

    -- the button's tooltip comes and goes with the hover
    ns:ShowButtonTip(function(t) t:ClearLines() t:AddLine("player") t:Show() end)
    check(Said("player"), "the hover tooltip shows")
    ns:HideButtonTip()
    check(not AntidoteTooltip:IsShown(), "and goes when the mouse leaves")
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Full names, click lines, Quick dispel, Abolish (beta32)")
do
    World13()
    M.errors = {}
    -- WoW Forever names: "First Surname"
    M.units.raid1.surname = "Lumière"
    M.units.raid2.surname = "Fer"
    M.units.raid3.surname = "Ombre"
    M.units.raid4.surname = "Ombre" -- Magounet Ombre
    M.units.raid7 = U("Voleur", "ROGUE", "DAMAGER", { surname = "Gris", inRange = true }) -- a second Voleur
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local me = ns.unitInfo.raid1
    check(me.name == "Moi Lumière" and me.first == "Moi" and me.key == "moi lumière",
        "your full name: 'First Surname' (" .. tostring(me.name) .. ")")
    check(ns:CharKey() == "Moi Lumière - Forever", "settings saved under the full name")
    check(ns.NormName("Tankou-Fer") == "Tankou Fer" and ns.NormName("Tankou Fer-Royaume") == "Tankou Fer"
        and ns.NormName("Tankou Fer") == "Tankou Fer", "'First-Surname' and a realm after the full name read as 'First Surname'")
    -- tooltip: the full name
    local sq = Sq13("raid2")
    sq._scripts.OnEnter(sq)
    check(Said("Tankou Fer"), "the tooltip shows the full name")
    sq._scripts.OnLeave(sq)
    -- lists hold full names; a typed first name is completed from the group
    ns.db.skipNames, ns.db.tankNames, ns.db.priorityNames = {}, {}, {}
    SlashCmdList.ANTIDOTE("skip add magounet")
    check(ns.db.skipNames["magounet ombre"] and ns:IsSkipped(ns.unitInfo.raid4), "a first name typed alone: the group member's full name is saved")
    M.printed = {}
    SlashCmdList.ANTIDOTE("skip add voleur")
    check(Has(M.printed, ns.L.NAME_AMBIGUOUS:format("voleur")) and not ns.db.skipNames["voleur ombre"] and not ns.db.skipNames["voleur gris"],
        "two Voleur in the group: the full name is asked for")
    SlashCmdList.ANTIDOTE("skip add Voleur Gris")
    check(ns.db.skipNames["voleur gris"] and ns:IsSkipped(ns.unitInfo.raid7) and not ns:IsSkipped(ns.unitInfo.raid3),
        "the full name means him only, not his namesake")
    M.printed = {}
    SlashCmdList.ANTIDOTE("tank add Inconnu")
    check(Has(M.printed, ns.L.NAME_FULL:format("Inconnu")) and not next(ns.db.tankNames), "nobody of that first name: the full name is asked for")
    SlashCmdList.ANTIDOTE("tank add Inconnu Loin")
    check(ns.db.tankNames["inconnu loin"], "a full name is saved even out of the group")
    SlashCmdList.ANTIDOTE("tank del inconnu")
    check(not next(ns.db.tankNames), "removed by his first name: found in the list")
    M.targetUnit = "raid2"
    check(ns:TargetName() == "Tankou Fer", "/anti tank add on your target saves the full name")
    M.targetUnit = nil
    ns.db.skipNames = {}
    -- communication: the game gives the sender's full name ("First-Surname" read too)
    for _, form in ipairs({ "Tankou Fer", "Tankou-Fer" }) do
        ns.DropRaidRules()
        M.advance(0.6)
        M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", form)
        M.advance(0.6)
        check(ns.syncRules and ns:RaidRulesSource() == "Tankou Fer", "rules from '" .. form .. "' are the leader's (Tankou Fer)")
    end
    ns.DropRaidRules()
    M.advance(0.6)
    M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", "Tankou Autre")
    M.advance(0.6)
    check(not ns.syncRules, "a namesake outside the group is not the leader")
    M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", "Moi Lumière")
    M.advance(0.6)
    check(not ns.syncRules, "your own messages are recognised as yours")

    -- what the clicks do: in the help tooltip, not the square's
    sq._scripts.OnEnter(sq)
    check(not Said(ns.L.HELP_LEFT), "square tooltip: no click lines (they are in the help tooltip)")
    local hl = _G.AntidoteHelpTooltip and _G.AntidoteHelpTooltip._lines or {}
    check(hl[1] == ns.L.HELP_LEFT .. " | Dissipation de la magie" and hl[2] == ns.L.HELP_RIGHT .. " | Abolir maladie",
        "help tooltip: left click and right click lines")
    sq._scripts.OnLeave(sq)

    -- Quick dispel (beta35, was Smart Dispel)
    check(ns.L.BTN_TITLE == "Dissipation rapide" or ns.L.BTN_TITLE == "Quick dispel", "the button is called Quick dispel")

    -- Abolish: the player is passed over 7 s after your Abolish lands
    ns.db.abolishWait = true
    SetAuras("raid2", { { id = 701, type = "Disease" }, { id = 702, spellId = 552 } }) -- disease + Abolish buff
    SetAuras("raid4", { { id = 703, type = "Disease" } })
    M.advance(0.6)
    check(ns.nextUnit == "raid2", "the tank first")
    sq = Sq13("raid2")
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 552)
    M.advance(0.6)
    check(ns.abolishUntil.raid2 and ns.nextUnit == "raid4", "your Abolish landed on the tank: he waits, the next player comes")
    check(St("raid2").curable, "his square keeps its colour")
    sq._scripts.OnEnter(sq)
    check(Said(ns.L.TIP_ABOLISH:format("Abolir maladie", 7)) or Said(ns.L.TIP_ABOLISH:format("Abolir maladie", 6)), "his tooltip says Abolish is working")
    sq._scripts.OnLeave(sq)
    -- out of combat the buff is readable: gone means lost
    SetAuras("raid2", { { id = 701, type = "Disease" } })
    M.advance(0.6)
    check(ns.nextUnit == "raid2" and not ns.abolishUntil.raid2, "Abolish dispelled by an enemy (buff gone): offered again at once")
    -- in combat (list hidden), the timer: 7 s, then offered again
    Fight(true)
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid4", "in combat: passed over")
    M.advance(5.5)
    check(ns.nextUnit == "raid4", "still passed over after 6 s (two ticks of Abolish)")
    M.advance(1.2)
    check(ns.nextUnit == "raid2", "after 7 s: offered again")
    Fight(false)
    M.advance(0.6)
    -- a cast that did not come from Antidote (no click just before) changes nothing
    M.advance(3)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 552)
    M.advance(0.6)
    check(not next(ns.abolishUntil), "a cast without an Antidote click before it: nobody waits")
    -- another spell (Dispel Magic) does not start a wait
    sq:Click("LeftButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 527)
    M.advance(0.6)
    check(not next(ns.abolishUntil), "Dispel Magic: no wait")
    -- his remaining debuff is Magic (readable out of combat): not passed over
    SetAuras("raid2", { { id = 704, type = "Magic" }, { id = 702, spellId = 552 } })
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-5", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid2", "Magic left on him: Abolish does not remove it, he stays first")
    -- the option
    wipe(ns.abolishUntil)
    ns.db.abolishWait = false
    SetAuras("raid2", { { id = 701, type = "Disease" }, { id = 702, spellId = 552 } })
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-6", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid2" and not next(ns.abolishUntil), "option off: no wait")
    ns.db.abolishWait = true
    SetAuras("raid2", {})
    SetAuras("raid4", {})
    World13()
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Debuff icon in squares, the game's tooltip in combat (beta37)")
do
    World13()
    M.errors, M.blocked = {}, {}
    ns.fails = {}
    local sq = Sq13("raid4")
    local burn = { id = 3701, type = "Magic", spellId = 5555, name = "Brûlure de mana", icon = 136170 }
    -- 1) off by default: the square looks as before
    check(ns.db.grid.debuffIcon == false, "the icon option is off by default")
    SetAuras("raid4", { burn })
    check(sq.fill._shown and not sq.icon._shown, "off: a lit square shows its colour only")
    local c = sq.engineC
    check(c and c._slots[1].button._iconTex == nil, "off: the game's buttons get no icon")
    -- 2) on: Antidote draws the icon out of combat, the colour stays as a frame
    SlashCmdList.ANTIDOTE("icons on")
    check(ns.db.grid.debuffIcon == true, "/anti icons on")
    check(sq.fill._shown and sq.icon._shown and sq.icon._texture == 136170, "out of combat: the debuff's own icon in the square")
    local inset = sq.iconInset or 0
    local ip, fp = sq.icon._points[1], sq.fill._points[1]
    check(inset > 0 and ip and fp and ip[4] > fp[4] and ip[5] < fp[5], "the icon sits inside the colour, which stays as a frame")
    -- the containers are rebuilt with the icon (out of combat only)
    c = sq.engineC
    local b1 = c and c._slots[1].button
    check(#M.blocked == 0 and b1 and b1._iconTex ~= nil, "the game's buttons are rebuilt with an icon texture, out of combat")
    local ep = b1 and b1._iconTex._points[1]
    check(ep and math.abs(ep[4] - inset) < 1e-9 and math.abs(ep[5] + inset) < 1e-9, "the game's icon uses the same inset as Antidote's")
    check(b1._dtText and (b1._dtText.fs._layer == "OVERLAY") and (b1._iconTex._layer == "ARTWORK"), "the 1/2 hint stays above the icon")
    -- 3) in combat, auras secret: the game draws the icon, Antidote's stays off
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    SetAuras("raid4", { burn })
    M.advance(0.6)
    local shown = M.EngineVisible(sq.engineC)
    check(sq.engine._shown and shown and shown._iconTex and shown._iconTex._engineIcon == 136170 and shown._iconTex._shown,
        "in combat the game draws the debuff's icon on its colour")
    check(not sq.icon._shown and not sq.fill._shown, "Antidote's own icon stays off (it cannot see)")
    -- a debuff the game never hides: Antidote paints it, icon included
    local seen = { id = 3702, type = "Disease", spellId = 3702002, name = "Peste", icon = 136127 }
    M.neverSecret[seen.spellId] = true
    Fight(false)
    SetAuras("raid3", { seen }) -- learned out of combat
    ns:RebuildWatch() -- done before the next full scan out of combat
    Fight(true)
    SetAuras("raid3", { seen })
    M.advance(0.6)
    local sq3 = Sq13("raid3")
    check(St("raid3").watched and sq3.fill._shown and sq3.icon._shown and sq3.icon._texture == 136127,
        "a debuff seen before the fight: Antidote's own icon, in combat too")
    -- 4) switched off in combat: nothing touched, applied after the fight
    M.blocked = {}
    SlashCmdList.ANTIDOTE("icons off")
    check(#M.blocked == 0 and not sq3.icon._shown, "off in combat: Antidote's icons go at once, no container touched")
    check(sq.engineC._slots[1].button._iconTex ~= nil, "the game's icons stay until the end of the fight")
    Fight(false)
    M.advance(0.3)
    check(#M.blocked == 0 and sq.engineC._slots[1].button._iconTex == nil, "after the fight the containers lose their icon")
    M.aurasSecret, M.dropSecretAuras = nil, nil
    SetAuras("raid3", {})
    -- 5) a client without AuraButton:SetIcon: colours as before, the failure counted
    M.noSetIcon = true
    ns.Engine:ResetProbe()
    for _, q in ipairs(ns.squares) do q.engineCache = {} end -- no container built earlier with an icon
    ns.db.grid.debuffIcon = true
    ns:UpdateGridVisuals(true)
    M.advance(0.3)
    check(#M.errors == 0 and (ns.fails["AuraButton:SetIcon"] or 0) > 0 and sq.engineC and sq.engineC._slots[1].button._dtTex,
        "no SetIcon: no error, the game's colours stay, the failure is counted for /anti status")
    M.noSetIcon = nil
    ns.db.grid.debuffIcon = false
    ns:UpdateGridVisuals(true)
    M.advance(0.3)
    -- 6) the options window has the checkbox, and the Display tab still fits
    ns:ToggleConfig(true)
    local found
    for _, page in ipairs(ns.configWidgets.pages) do
        for _, child in ipairs(page._children or {}) do
            if child.label and child.label._text == ns.L.CFG_ICONS then found = child end
        end
    end
    check(found ~= nil, "a checkbox in the options window")
    if found then
        found:SetChecked(true)
        found._scripts.OnClick(found)
        check(ns.db.grid.debuffIcon == true, "the checkbox switches the option on")
        found:SetChecked(false)
        found._scripts.OnClick(found)
        check(ns.db.grid.debuffIcon == false, "and off")
    end
    ns:ToggleConfig(false)

    -- 7) the game's tooltip beside Antidote's, while the game hides the list
    local g = ns.gridFrame
    g._left, g._top, g._w = 100, 300, 200
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    SetAuras("raid4", { burn })
    M.advance(0.6)
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    local gt = _G.AntidoteGameTooltip
    check(AntidoteTooltip:IsShown() and Has(AntidoteTooltip._lines, ns.L.TIP_HIDDEN_LIST), "Antidote's tooltip: debuffs hidden by the game")
    check(gt and gt:IsShown() and gt._gameDebuff and gt._gameDebuff.unit == "raid4" and gt._gameDebuff.index == 1
        and gt._gameDebuff.filter == "HARMFUL|RAID", "beside it, the game's tooltip for his first debuff you can remove (your filter)")
    check(gt and Has(gt._lines, "game:Brûlure de mana"), "(mock) the game writes the debuff itself")
    local p = gt and gt._points[1]
    check(p and p[1] == "BOTTOMLEFT" and p[2] == AntidoteTooltip and p[3] == "BOTTOMRIGHT", "on the right of Antidote's tooltip, level with it")
    check(gt and gt._mouse == false, "it never takes the mouse")
    -- an idle player: nothing at index 1, no empty box
    local sq5 = Sq13("raid5")
    sq._scripts.OnLeave(sq)
    check(not gt:IsShown(), "hidden when the mouse leaves")
    M.mouseOver = sq5
    sq5._scripts.OnEnter(sq5)
    check(AntidoteTooltip:IsShown() and not gt:IsShown(), "a player with nothing you can remove: no empty box")
    sq5._scripts.OnLeave(sq5)
    -- a click hides both
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    sq._scripts.OnMouseDown(sq)
    check(not AntidoteTooltip:IsShown() and not gt:IsShown(), "a click hides both")
    sq._scripts.OnLeave(sq)
    -- filter all: the same filter as the squares
    ns.db.filterMode = "all"
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    check(gt._gameDebuff.filter == "HARMFUL|DISPELLABLE", "with /anti filter all, the same filter as the squares")
    sq._scripts.OnLeave(sq)
    ns.db.filterMode = "mine"
    -- the Quick dispel button's tooltip never shows it
    sq._scripts.OnEnter(sq)
    ns:ShowButtonTip(function(t) t:ClearLines() t:AddLine("x") end)
    check(not gt:IsShown(), "the Quick dispel button's tooltip hides it")
    ns:HideButtonTip()
    sq._scripts.OnLeave(sq)
    -- a client without SetUnitDebuff: no error, no box, counted
    M.noSetUnitDebuff = true
    sq._scripts.OnEnter(sq)
    check(#M.errors == 0 and not gt:IsShown() and (ns.fails["GameTooltip:SetUnitDebuff"] or 0) > 0, "no SetUnitDebuff: no error, no box, the failure counted")
    sq._scripts.OnLeave(sq)
    M.noSetUnitDebuff = nil
    -- /anti engine off turns it off with the game's colours
    SlashCmdList.ANTIDOTE("engine off")
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    check(AntidoteTooltip:IsShown() and not gt:IsShown(), "/anti engine off: no game tooltip either")
    sq._scripts.OnLeave(sq)
    SlashCmdList.ANTIDOTE("engine on")
    sq._scripts.OnEnter(sq)
    check(gt:IsShown(), "/anti engine on: back")
    sq._scripts.OnLeave(sq)
    -- the icon is read once per debuff in combat (game that shows the list), only with the option
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = nil, nil
    Fight(true)
    SetAuras("raid4", { burn })
    M.auraReads = 0
    for _ = 1, 5 do ns:ScanAll() end
    check(M.auraReads == 0, "in combat, option off: the aura is never read for an icon (" .. M.auraReads .. ")")
    ns.db.grid.debuffIcon = true
    M.auraReads = 0
    for _ = 1, 5 do ns:ScanAll() end
    check(M.auraReads == 0 and St("raid4").auraIcon == 136170, "option on: the icon read out of combat is reused, not read again (" .. M.auraReads .. ")")
    -- a new debuff in combat (readable here): the icon adds one read, not one per scan
    M.neverSecret[5556], M.neverSecret[5557] = true, true
    local function ReadsFor(aura)
        M.auraReads = 0
        SetAuras("raid4", { aura })
        for _ = 1, 5 do ns:ScanAll() end
        return M.auraReads
    end
    ns.db.grid.debuffIcon = false
    local off = ReadsFor({ id = 3703, type = "Magic", spellId = 5556, name = "Autre", icon = 136171 })
    ns.db.grid.debuffIcon = true
    local on = ReadsFor({ id = 3704, type = "Magic", spellId = 5557, name = "Encore", icon = 136172 })
    check(on - off == 1 and St("raid4").auraIcon == 136172, "a new debuff in combat: its icon is read once, then reused (" .. off .. " reads without the option, " .. on .. " with it)")
    M.neverSecret[5556], M.neverSecret[5557] = nil, nil
    ns.db.grid.debuffIcon = false
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    -- out of combat: Antidote names the debuffs itself, no second box
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = nil, nil
    SetAuras("raid4", { burn })
    sq._scripts.OnEnter(sq)
    check(Has(AntidoteTooltip._lines, "Brûlure de mana") and not gt:IsShown(), "out of combat: Antidote's own lines, no second box")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    SetAuras("raid4", {})
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("One golden halo: on the Quick dispel button while it can be used (beta37)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local ov, sq = ns.spotOverlay, Sq13("raid4")
    local function Glow(q) return q.glow._shown, q.glowThin end
    SetAuras("raid4", { { id = 3801, type = "Magic" } })
    check(ns.nextUnit == "raid4" and ns:SpotUsable(), "out of combat with someone to cure: the button can be used")
    local vc = ov.glow._vc or {}
    check(ov.glow._shown and vc[1] == 1 and math.abs(vc[2] - 0.82) < 1e-6 and math.abs(vc[3] - 0.1) < 1e-6,
        "the button has the golden halo")
    local e = ov.edge._vc or {}
    check(e[3] == 1 and e[1] < 0.5, "its frame keeps the debuff's colour (blue: magic)")
    local on, thin = Glow(sq)
    local p = sq.glow._points[1]
    check(on and thin == true and p and math.abs(p[4] + sq.glowFrame) < 1e-9 and sq.glowFrame < sq.glowHalo,
        "the next square keeps a thin golden frame, not the halo")
    for _, u in ipairs({ "raid1", "raid2", "raid3", "raid5" }) do
        check(not Sq13(u).glow._shown, "no gold on " .. u)
    end
    -- in combat the button is grey: the full halo goes back to the square
    Fight(true)
    M.advance(0.3)
    on, thin = Glow(sq)
    p = sq.glow._points[1]
    check(not ov.glow._shown and not ns:SpotUsable(), "in combat the button is grey, no halo")
    check(on and thin == false and p and math.abs(p[4] + sq.glowHalo) < 1e-9, "the next square has the full golden halo again")
    Fight(false)
    M.advance(0.3)
    on, thin = Glow(sq)
    check(ov.glow._shown and on and thin == true, "after the fight: halo on the button, thin frame on the square")
    -- button turned off: the square keeps the full halo
    SlashCmdList.ANTIDOTE("button off")
    M.advance(0.3)
    on, thin = Glow(sq)
    check(not ns:SpotUsable() and on and thin == false, "/anti button off: the full halo on the next square")
    SlashCmdList.ANTIDOTE("button on")
    M.advance(0.3)
    on, thin = Glow(sq)
    check(ns:SpotUsable() and on and thin == true, "/anti button on: back on the button")
    -- nothing to cure: no gold anywhere
    SetAuras("raid4", {})
    check(not ov.glow._shown and not sq.glow._shown, "nothing to cure: no gold anywhere")
    -- mind control: never gold
    M.units.raid3.charmed, M.units.raid3.hostile = true, true
    SetAuras("raid3", { { id = 3802, type = "Magic" } })
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(ns.nextUnit ~= "raid3" and not Sq13("raid3").glow._shown and not ov.glow._shown, "a mind-controlled player: no golden halo, no frame, button not lit")
    M.units.raid3.charmed, M.units.raid3.hostile = nil, nil
    SetAuras("raid3", {})
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Covered groups: groups another dispeller covers are dimmed, not yours (beta38)")
do
    World13()
    M.errors, M.blocked = {}, {}
    M.printed = {}
    -- 12 players in 6 groups: a paladin covers group 2 for everything a priest cures,
    -- a shaman group 3 for disease only, a warlock does not count (group 4), another
    -- priest covers group 5 (with a paladin), a druid cures nothing of yours (group 6)
    M.units = {
        raid1 = U("Moi", "PRIEST", "HEALER", { group = 1 }),
        raid2 = U("Tankou", "WARRIOR", "TANK", { group = 1, mt = true, leader = true }),
        raid3 = U("Uther", "PALADIN", "HEALER", { group = 2 }),
        raid4 = U("Magounet", "MAGE", "DAMAGER", { group = 2 }),
        raid5 = U("Thrall", "SHAMAN", "HEALER", { group = 3 }),
        raid6 = U("Voleur", "ROGUE", "DAMAGER", { group = 3 }),
        raid7 = U("Démo", "WARLOCK", "DAMAGER", { group = 4 }),
        raid8 = U("Chasseur", "HUNTER", "DAMAGER", { group = 4 }),
        raid9 = U("Brume", "PRIEST", "HEALER", { group = 5 }),
        raid10 = U("Lumière", "PALADIN", "DAMAGER", { group = 5 }),
        raid11 = U("Druidette", "DRUID", "HEALER", { group = 6 }),
        raid12 = U("Gardien", "WARRIOR", "TANK", { group = 6 }),
    }
    for _, u in pairs(M.units) do u.inRange = true end
    M.units.player = M.units.raid1
    ns.db.includePets = false
    M.fire("GROUP_ROSTER_UPDATE")
    local function Tick(sec) for _ = 1, math.ceil(sec / 0.5) do M.advance(0.5) end end
    local function Info(u) return ns.unitInfo[u] end
    local function Shown() local n = 0 for _, sq in ipairs(ns.squares) do if sq:IsShown() then n = n + 1 end end return n end
    local idle = ns.IdleAlpha()
    local function Dim(u) local sq = Sq13(u) return sq and math.abs(sq._alpha - idle * 0.4) < 1e-6 end
    local function Normal(u) local sq = Sq13(u) return sq and math.abs(sq._alpha - idle) < 1e-6 end
    Tick(1)
    -- 1) off by default: nothing changes
    check(ns.db.cover == false and not ns:CoverActive() and Normal("raid4") and Normal("raid10"), "off by default: every square as usual")
    -- 2) on: covering waits 1 s without change
    SlashCmdList.ANTIDOTE("cover on")
    check(Has(M.printed, ns.L.COVER_ON), "/anti cover on says it")
    M.advance(0.5)
    check(ns:CoverActive() and Normal("raid4"), "not at once: a group is covered after 1 s without change")
    Tick(1.5)
    check(ns:FullyCovered(Info("raid4")) and ns:FullyCovered(Info("raid4")).name == "Uther", "group 2: the paladin covers magic and disease")
    check(Shown() == 12 and Dim("raid3") and Dim("raid4"), "its squares stay, dimmed (no square ever moves)")
    check(ns:CoverOf(Info("raid6"), "Disease") and not ns:CoverOf(Info("raid6"), "Magic") and Normal("raid6"),
        "group 3: the shaman covers disease only; magic stays yours, so not dimmed")
    check(not ns:FullyCovered(Info("raid8")) and Normal("raid8"), "group 4: a warlock covers nothing (his felhunter may not be out)")
    check(ns:FullyCovered(Info("raid10")) and ns:FullyCovered(Info("raid10")).name == "Brume" and Dim("raid10"),
        "group 5: another priest covers his group, like any dispeller")
    check(not ns:CoverOf(Info("raid12"), "Magic") and Normal("raid12"), "group 6: a druid cures nothing of yours")
    check(not ns:FullyCovered(Info("raid2")) and Normal("raid1") and Normal("raid2"), "your own group stays yours")
    -- 3) per type, out of combat, with the safety net
    local plague = { id = 3901, type = "Disease", spellId = 3901001, name = "Peste" }
    SetAuras("raid6", { plague })
    local s6 = St("raid6")
    check(s6.curable and s6.coveredBy and s6.coveredBy.name == "Thrall" and ns.nextUnit ~= "raid6" and not Sq13("raid6").fill._shown,
        "a disease in group 3: left to the shaman, not lit, not yours (no halo, button, key)")
    check(Has(TipLines("raid6"), ns.L.TIP_COVERED_LIST:format("Thrall", 3, "Peste")), "the tooltip says who takes it")
    check(ns.curableCount == 0, "not counted as yours in /anti status")
    Tick(3.5)
    check(St("raid6").curable and not St("raid6").coveredBy and ns.nextUnit == "raid6" and Sq13("raid6").fill._shown,
        "still there 3 s later: yours again (safety net), lit, the halo on him")
    SetAuras("raid6", { { id = 3902, type = "Magic", spellId = 3902001, name = "Brûlure" } })
    check(not St("raid6").coveredBy and ns.nextUnit == "raid6", "a magic debuff in group 3: yours at once")
    SetAuras("raid6", {})
    -- crowd control: 1.5 s
    SetAuras("raid4", { { id = 3903, type = "Magic", cc = true, spellId = 3903001, name = "Métamorphose" } })
    check(St("raid4").coveredBy and ns.nextUnit ~= "raid4" and Dim("raid4"), "a polymorph in group 2: the paladin's, still dimmed")
    Tick(2)
    check(not St("raid4").coveredBy and ns.nextUnit == "raid4" and Sq13("raid4")._alpha == 1, "crowd control still there 1.5 s later: yours, lit at full strength")
    SetAuras("raid4", {})
    Tick(1)
    check(Dim("raid4"), "cured: dimmed again")
    -- 4) the paladin dies: group 2 is yours at once; revived: his again 10 s later
    M.units.raid3.dead = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and Normal("raid4"), "the paladin dies: group 2 is yours at once")
    M.units.raid3.dead = false
    Tick(5)
    check(not ns:FullyCovered(Info("raid4")), "revived: still yours 5 s later")
    Tick(7)
    check(ns:FullyCovered(Info("raid4")) and Dim("raid4"), "10 s after his resurrection, his group is his again")
    -- 5) group 5: the priest dies, the paladin there still covers it; both gone: yours
    M.units.raid9.dead = true
    Tick(0.5)
    check(ns:FullyCovered(Info("raid10")) and Dim("raid10"), "the other priest dead: the paladin of group 5 still covers it")
    M.units.raid10.dead = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid10")) and not ns:FullyCovered(Info("raid9")), "both dispellers of group 5 dead: yours at once")
    M.units.raid9.dead, M.units.raid10.dead = false, false
    Tick(12)
    check(ns:FullyCovered(Info("raid10")), "both back: covered again after 10 s")
    -- 6) moves: uncovered at once, covered after 1 s without change
    M.units.raid3.group = 4
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and not ns:FullyCovered(Info("raid8")), "the paladin moved: group 2 yours at once, group 4 not covered yet")
    Tick(1.5)
    check(ns:FullyCovered(Info("raid8")) and Dim("raid8"), "then group 4, where he is now")
    M.units.raid3.group = 2
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    -- 7) what the game hides counts as not covered
    M.units.raid3.group = M.secret(2)
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and (ns.coverUnknown or 0) >= 1, "his group hidden by the game: group 2 not covered")
    M.units.raid3.group = 2
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    M.units.raid3.dead = M.secret(false)
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "his death state hidden: not covered")
    M.units.raid3.dead = false
    Tick(2)
    M.units.raid3.offline = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "disconnected: not covered")
    M.units.raid3.offline = nil
    M.units.raid3.hostile = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "mind-controlled: not covered")
    M.units.raid3.hostile = nil
    Tick(2)
    check(ns:FullyCovered(Info("raid4")) and Dim("raid4"), "all back: covered again")
    -- 8) in combat: a death lights the group again at once, nothing protected touched
    Fight(true)
    M.units.raid3.dead = true
    Tick(1)
    check(Normal("raid4") and #M.blocked == 0, "in combat the paladin dies: his group lights up again at once")
    Fight(false)
    M.units.raid3.dead = false
    Tick(12)
    check(Dim("raid4"), "revived: dimmed again 10 s later")
    -- 9) game sounds: only for what is yours before the fight
    ns.learned[3910001] = { t = "Disease", n = "Fièvre", at = 1, s = 1 }
    ns.learned[3910002] = { t = "Magic", n = "Flétrissure", at = 1, s = 1 }
    ns:BuildKnown()
    ns.Engine:SoundsChanged(0.1)
    Tick(1)
    local regs = {}
    for _, r in pairs(M.auraSounds) do regs[r.info.unitToken .. ":" .. r.info.spellID] = true end
    check(not regs["raid4:3910001"] and not regs["raid4:3910002"] and not regs["raid6:3910001"] and regs["raid6:3910002"]
        and regs["raid8:3910001"] and regs["raid2:3910002"] and not regs["raid10:3910002"], "the game's sounds skip what another dispeller covers")
    -- 10) sharing between priests splits the same way, covered or not
    ns.db.share = true
    SetAuras("raid10", { { id = 3920, type = "Magic", spellId = 3920001 } })
    SetAuras("raid8", { { id = 3921, type = "Magic", spellId = 3921001 } })
    SetAuras("raid12", { { id = 3922, type = "Magic", spellId = 3922001 } })
    Tick(1)
    local function Owners()
        local t = {}
        for u, d in pairs(ns.share.owner or {}) do t[u] = d.unit end
        return t
    end
    local on = Owners()
    check(ns.nextUnit ~= "raid10" and St("raid10").coveredBy, "with the option, you never pick a player Brume covers")
    SlashCmdList.ANTIDOTE("cover off")
    Tick(1)
    local off = Owners()
    local same = true
    for u, d in pairs(off) do if on[u] ~= d then same = false end end
    for u, d in pairs(on) do if off[u] ~= d then same = false end end
    check(same and next(on) ~= nil, "the split between priests is the same with the option on or off (every screen of your class agrees)")
    SlashCmdList.ANTIDOTE("cover on")
    ns.db.share = false
    for _, u in ipairs({ "raid10", "raid8", "raid12" }) do SetAuras(u, {}) end
    Tick(2)
    -- 11) the raid leader's rules carry it; members before beta38 still get rules without it
    local enc = ns.EncodeRules()
    check(enc:match(";[01][01][01][am]c;"), "master rules carry it")
    local data = ns.DecodeRules(enc)
    check(data and data.cover == true, "and a member reads it back")
    ns.db.cover = false
    enc = ns.EncodeRules()
    check(enc:match(";[01][01][01][am];") and ns.DecodeRules(enc).cover == false, "off: the same four flags as before beta38")
    ns.db.cover = true
    Tick(2)
    -- 12) status, options window
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_COVER:format(ns.L.STATUS_COVER_GROUP:format(2, "Uther") .. ", "
        .. ns.L.STATUS_COVER_GROUP:format(3, "Thrall: " .. ns.L.TYPE_Disease) .. ", " .. ns.L.STATUS_COVER_GROUP:format(5, "Brume"))),
        "/anti status lists the covered groups (and the types when only some are)")
    check(not Has(M.printed, "Druidette"), "not a group covered only for types you do not cure")
    ns:ToggleConfig(true)
    local found
    for _, page in ipairs(ns.configWidgets.pages) do
        for _, child in ipairs(page._children or {}) do
            if child.label and child.label._text == ns.L.CFG_COVER then found = child end
        end
    end
    check(found ~= nil, "a checkbox in the options window")
    if found then
        found:SetChecked(false)
        found._scripts.OnClick(found)
        check(ns.db.cover == false, "the checkbox turns it off")
        found:SetChecked(true)
        found._scripts.OnClick(found)
        check(ns.db.cover == true, "and on")
    end
    ns:ToggleConfig(false)
    -- 13) off again, then a 5-player group: nothing changes
    SlashCmdList.ANTIDOTE("cover off")
    Tick(1)
    check(Normal("raid4") and Normal("raid10") and not ns:CoverActive(), "/anti cover off: every square as usual")
    SlashCmdList.ANTIDOTE("cover on")
    M.raid, M.party = false, true
    M.partyList = { "party1", "party2" }
    M.units = {
        player = U("Moi", "PRIEST", "HEALER"),
        party1 = U("Uther", "PALADIN", "HEALER"),
        party2 = U("Magounet", "MAGE", "DAMAGER"),
    }
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    check(not ns:CoverActive() and Shown() == 3, "a 5-player group: no effect")
    ns.db.cover = false
    ns.db.includePets = true
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Debuffs learned by everyone, shared, rung by the game (beta39)")
do
    World13()
    M.errors, M.blocked, M.sent = {}, {}, {}
    ClearLearned()
    M.aurasSecret = true
    M.auraSounds = {}
    local K = ns.KnownInternals
    local function Sent(prefix)
        local t = {}
        for _, m in ipairs(M.sent) do if m.prefix == prefix then t[#t + 1] = m end end
        return t
    end
    local function Regs()
        local t, n = {}, 0
        for _, r in pairs(M.auraSounds) do t[r.info.unitToken .. ":" .. r.info.spellID] = true n = n + 1 end
        return t, n
    end
    -- 1) every type is learned, even the ones your class does not cure
    SetAuras("raid4", { { id = 3901, type = "Curse", spellId = 391001, name = "Malédiction de Tranchebauge" } })
    SetAuras("raid3", { { id = 3902, type = "Poison", spellId = 391002, name = "Venin" } })
    SetAuras("raid5", { { id = 3903, type = nil, spellId = 391003, name = "Faiblesse" } })
    local c1, c2 = ns.known[391001], ns.known[391002]
    check(c1 and c1.t == "Curse" and not c1.r and c1.n == "Malédiction de Tranchebauge" and ns.learned[391001] == c1,
        "a priest learns a curse he cannot cure (for the mages), saved for every character")
    check(c2 and c2.t == "Poison" and ns.known[391003] == nil, "a poison too; a debuff without a dispel type is not")
    check(c1.z == 0 and c1.s == 2, "with its instance and the secrecy the game gives it")
    -- 2) the game hides auras in combat: nothing learned then, but what remains is learned at the end
    Fight(true)
    SetAuras("raid4", { { id = 3904, type = "Magic", spellId = 391004, name = "Sommeil" } })
    M.advance(1)
    check(ns.known[391004] == nil, "in combat the spell is secret: not learned")
    Fight(false)
    M.advance(1)
    check(ns.known[391004] and ns.known[391004].t == "Magic", "still there when the fight ends: learned at once")
    SetAuras("raid4", {})
    SetAuras("raid3", {})
    -- 3) sounds: every known debuff of your types, for each player; none for the others
    M.advance(1.5)
    local regs, n = Regs()
    check(regs["raid2:391004"] and regs["raid6:391004"] and not regs["raid4:391001"] and not regs["raid3:391002"] and n == 6,
        "the game rings for the magic debuff on the 6 players, not for the curse or the poison (a priest cures neither): " .. n)
    check(#M.blocked == 0, "registered out of combat only")
    -- 4) no more cap of 16: 80 diseases, registered a few hundred calls per frame
    for i = 1, 80 do
        M.units.raid5.auras = { { id = 39100 + i, type = "Disease", spellId = 392000 + i, name = "Peste " .. i } }
        M.fire("UNIT_AURA", "raid5")
        M.advance(0.3)
    end
    M.units.raid5.auras = {}
    M.fire("UNIT_AURA", "raid5")
    M.advance(0.3)
    M.auraSounds = {}
    for _, h in pairs(ns.Engine.soundHandles) do for k in pairs(h) do h[k] = nil end end
    for k in pairs(ns.Engine.soundHandles) do ns.Engine.soundHandles[k] = nil end
    ns.Engine:RefreshSounds()
    local _, first = Regs()
    M.advance(0.1)
    local _, all = Regs()
    check(first == 300 and all == 81 * 6, "81 debuffs x 6 players: 300 registrations in the first frame, all " .. all .. " right after (" .. first .. ")")
    check(ns.Engine.soundSpells == 81 and ns.Engine.soundCount == 486, "counted for /anti status")
    -- 5) ignored for a class: no sound for that class (Sonic Burst on the warrior and the rogue)
    SetAuras("raid5", { { id = 3905, type = "Magic", spellId = 8281, name = "Explosion sonique" } })
    SetAuras("raid5", {})
    M.advance(1.5)
    regs = Regs()
    check(regs["raid5:8281"] and regs["raid4:8281"] and not regs["raid2:8281"] and not regs["raid3:8281"],
        "an ignored debuff (Sonic Burst on warriors and rogues) does not ring for them")
    SlashCmdList.ANTIDOTE("ignore add 391004")
    M.advance(1.5)
    regs = Regs()
    check(not regs["raid5:391004"] and not regs["raid2:391004"] and regs["raid5:8281"], "ignored for everyone: its sounds are removed, the others stay")
    SlashCmdList.ANTIDOTE("ignore del 391004")
    -- 6) received from other Antidotes of the group: used once two players sent it (beta40)
    M.missingSpells[393003] = true
    M.helpfulSpells[393004] = true
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393002X,393003M,393004C,393005p47,abc,391001D", "RAID", "Tankou")
    local p1 = K.pending[393001]
    check(not ns.known[393001] and p1 and p1.t == "Magic" and p1.w.tankou == "M" and ns.learned[393001] == p1,
        "from one player: kept pending (saved), not used")
    check(not ns.known[393002] and not ns.known[393003] and not ns.known[393004]
        and not K.pending[393002] and not K.pending[393003] and not K.pending[393004],
        "refused: an unknown type, a spell that does not exist, a buff")
    M.advance(1.5)
    check(not Regs()["raid3:393001"], "pending: no sound")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393005p47", "RAID", "Tankou")
    check(not ns.known[393001] and K.pending[393001], "the same player again: still pending")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393005p47", "RAID", "Voleur")
    local r1, r5 = ns.known[393001], ns.known[393005]
    check(r1 and r1.t == "Magic" and r1.r and r1.w == nil and r1.s == 2 and not K.pending[393001],
        "a second player: usable, marked received, secrecy asked here")
    check(r5 and r5.t == "Poison" and r5.cc and r5.z == 47, "crowd control and instance come with it")
    check(ns.known[391001].t == "Curse" and not ns.known[391001].r, "what I saw myself is never replaced by what others say")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393006M", "RAID", "Inconnu")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393007M", "WHISPER", "Tankou")
    check(not ns.known[393006] and not ns.known[393007], "nothing from outside the group, nor by whisper")
    SetAuras("raid6", { { id = 3906, type = "Magic", spellId = 393001, name = "Brûlure" } })
    SetAuras("raid6", {})
    check(not ns.known[393001].r, "a received debuff seen here later: no longer marked received")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393010C", "RAID", "Tankou")
    SetAuras("raid6", { { id = 3912, type = "Magic", spellId = 393010, name = "Brûlure" } })
    SetAuras("raid6", {})
    check(ns.known[393010] and ns.known[393010].t == "Magic" and not ns.known[393010].r and not K.pending[393010],
        "pending with a wrong type: seen here, the game's type wins and it is your own")
    M.advance(1.5)
    regs = Regs()
    check(regs["raid3:393001"] and regs["raid3:393010"], "received from two players or seen here: rings in combat like the others")
    M.advance(2.5) -- the debuff seen here goes out (a first-hand report)
    -- 7) a new debuff seen here goes to the group at once (out of combat)
    M.sent = {}
    SetAuras("raid3", { { id = 3907, type = "Disease", spellId = 394001, name = "Rage" } })
    M.advance(2.5)
    local out = Sent("AntidoteK")
    check(#out == 1 and out[1].msg == "E1:394001D0" and out[1].chatType == "RAID", "sent to the group: " .. tostring(out[1] and out[1].msg))
    M.sent = {}
    SetAuras("raid3", { { id = 3908, type = "Disease", spellId = 394001, name = "Rage" } })
    M.advance(2.5)
    check(#Sent("AntidoteK") == 0, "known already: not sent again")
    SetAuras("raid3", {})
    -- a fight starts before it leaves: it waits for the end of the fight
    SetAuras("raid3", { { id = 3909, type = "Poison", spellId = 394002, name = "Morsure" } })
    Fight(true)
    M.advance(3)
    check(ns.known[394002] and #Sent("AntidoteK") == 0, "learned just before a pull: nothing sent in combat")
    Fight(false)
    M.advance(2)
    check(#Sent("AntidoteK") == 1 and Sent("AntidoteK")[1].msg == "E1:394002P0", "sent once the fight is over")
    SetAuras("raid3", {})
    -- 8) built-in debuffs (KnownData.lua)
    ns.KNOWN_DATA[395001] = { "Disease", 47 }
    ns:BuildKnown()
    local b = ns.known[395001]
    check(b and b.shipped and b.t == "Disease" and b.z == 47 and b.s == 2 and ns.learned[395001] == nil, "a built-in debuff is known, never saved")
    M.advance(1.5)
    check(Regs()["raid2:395001"], "and rings in combat from the start")
    SetAuras("raid6", { { id = 3910, type = "Disease", spellId = 395001, name = "Fièvre" } })
    SetAuras("raid6", {})
    check(ns.learned[395001] == nil, "seen in game: nothing more to save")
    -- 9) export: lines for KnownData.lua, built-in ones left out
    M.spellNames[393005] = "Venin cinglant"
    M.zoneNames[47] = "Kraal de Tranchebauge"
    local text, count = ns:KnownExportText(false)
    local fn = loadstring("return {\n" .. text .. "\n}")
    local t = fn and fn()
    check(t and t[391001] and t[391001][1] == "Curse" and t[393005][1] == "Poison" and t[393005][2] == 47 and t[395001] == nil,
        "the export is a valid piece of KnownData.lua, without the built-in ones")
    check(text:find("-- Venin cinglant, Kraal de Tranchebauge (received)", 1, true) and count >= 80, "names, instance and origin in the comments")
    local all = ns:KnownExportText(true)
    check(all:find("[395001]", 1, true) and all:find("(built in)", 1, true), "export all: the built-in ones too")
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned export")
    check(_G.AntidoteExport and _G.AntidoteExport:IsShown() and _G.AntidoteExport.box:GetText() == text and _G.AntidoteExport.box._highlighted,
        "/anti learned export: a window with the text selected, ready to copy")
    _G.AntidoteExport:Hide()
    ns.KNOWN_DATA[395001] = nil
    ns:BuildKnown()
    -- 10) commands, status, options
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned")
    local kc = ns:KnownCounts()
    check(Has(M.printed, ns.L.LEARNED_SUMMARY:format(kc.total, ns.L.TYPE_Magic .. " " .. kc.Magic .. ", " .. ns.L.TYPE_Curse .. " " .. kc.Curse
        .. ", " .. ns.L.TYPE_Disease .. " " .. kc.Disease .. ", " .. ns.L.TYPE_Poison .. " " .. kc.Poison, kc.seen, kc.received, kc.shipped)),
        "/anti learned: counts per type and origin")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_LEARNED:format(kc.total, kc.seen, kc.received, kc.shipped, kc.readable, kc.cast))
        and Has(M.printed, ns.L.STATUS_LEARN_SHARE:format(2)), "/anti status: known debuffs, and two other Antidotes heard")
    SlashCmdList.ANTIDOTE("learned share off")
    check(ns.db.shareLearned == false, "/anti learned share off")
    M.sent = {}
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:396001M", "RAID", "Tankou")
    SetAuras("raid3", { { id = 3911, type = "Curse", spellId = 396002, name = "Malédiction" } })
    M.advance(3)
    check(not ns.known[396001] and ns.known[396002] and #Sent("AntidoteK") == 0, "off: still learned here, but nothing sent or taken")
    SetAuras("raid3", {})
    SlashCmdList.ANTIDOTE("learned share on")
    check(ns.db.shareLearned == true, "/anti learned share on")
    ns:ToggleConfig(true)
    ns:ShowConfigTab(4)
    local w = ns.configWidgets
    check(-w.pages[4].y <= 478, "the options still fit (" .. -w.pages[4].y .. " px)")
    ns:ToggleConfig(false)
    -- 11) a cap on the saved debuffs: received ones go first
    local ids = {}
    for i = 1, K.MAX + 30 do ids[#ids + 1] = (400000 + i) .. "C" end
    for i = 1, #ids, 25 do
        M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:" .. table.concat(ids, ",", i, math.min(#ids, i + 24)), "RAID", "Tankou")
    end
    local saved = 0
    for _ in pairs(ns.learned) do saved = saved + 1 end
    check(saved == K.MAX and ns.known[391001] and not ns.known[391001].r, "at most " .. K.MAX .. " saved, what you saw yourself is kept (" .. saved .. ")")
    ClearLearned()
    M.aurasSecret = false
    M.missingSpells, M.helpfulSpells = {}, {}
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Received debuffs need two players: questions, answers, refuted claims (beta40)")
do
    World13()
    M.errors, M.blocked, M.sent = {}, {}, {}
    ClearLearned()
    M.aurasSecret = true
    M.auraSounds = {}
    local K = ns.KnownInternals
    local function Msgs(kind)
        local t = {}
        for _, m in ipairs(M.sent) do
            if m.prefix == "AntidoteK" and (not kind or m.msg:sub(1, #kind) == kind) then t[#t + 1] = m.msg end
        end
        return t
    end
    local function E(text, from) M.fire("CHAT_MSG_ADDON", "AntidoteK", text, "RAID", from) end
    -- one second at a time: the mock fires timers made during an advance at once (the sender's pacing would loop)
    local function Wait(n) for _ = 1, n do M.advance(1) end end
    -- 1) ids in base-36 deltas
    local ids = { 391001, 391002, 391050, 1500000 }
    check(table.concat(K.DecodeIDs(K.EncodeIDs(ids)), ",") == table.concat(ids, ",") and #K.EncodeIDs(ids) < 20,
        "ids sent as base-36 deltas, shorter, the same ids back: " .. K.EncodeIDs(ids))
    check(#K.DecodeIDs("8dvt,0,1") == 1 and #K.DecodeIDs("8dvt,Z") == 1, "a broken list stops at the first bad item")
    -- 2) pending debuffs are asked about, grouped by the player they came from
    E("E1:398001M", "Voleur")
    E("E1:398002C,398003P", "Tankou")
    Wait(9)
    local q = Msgs("Q1:")
    table.sort(q)
    check(#q == 2 and q[1] == "Q1:tankou:" .. K.EncodeIDs({ 398002, 398003 }) and q[2] == "Q1:voleur:" .. K.EncodeIDs({ 398001 }),
        "each pending debuff asked about once, naming the player it came from: " .. table.concat(q, " | "))
    M.sent = {}
    Wait(60)
    check(#Msgs("Q1:") == 0, "not asked again soon")
    E("E1:398004M", "Magounet") -- another Antidote heard: worth asking again
    Wait(13)
    check(#Msgs("Q1:") == 3, "another Antidote joins: asked again (" .. #Msgs("Q1:") .. ")")
    M.sent = {}
    Wait(60)
    E("D1:0:" .. string.rep("0.0,", 15) .. "0.0", "Voleur") -- heard before; joins again or is back from a loading screen
    Wait(13)
    check(#Msgs("Q1:") == 3, "an Antidote already heard says hello again: asked again (" .. #Msgs("Q1:") .. ")")
    M.sent = {}
    for _ = 1, 25 do Wait(60) end
    Fight(true)
    Fight(false)
    M.advance(4)
    check(#Msgs("Q1:") == 0, "after a fight, less than 30 minutes later: not asked again")
    for _ = 1, 6 do Wait(60) end
    Fight(true)
    Fight(false)
    M.advance(4)
    check(#Msgs("Q1:") == 3, "after a fight, 30 minutes later: asked again (" .. #Msgs("Q1:") .. ")")
    -- 3) the answer of a second player makes it usable
    E("E1:398002C", "Druidette")
    check(ns.known[398002] and ns.known[398002].r and not K.pending[398002], "a second player answers: usable")
    E("E1:398001C", "Druidette")
    check(K.pending[398001] and not ns.known[398001] and K.pending[398001].w.druidette == "C", "two players who disagree on the type: still pending")
    E("E1:398001M", "Démo")
    check(ns.known[398001] and ns.known[398001].t == "Magic", "a third one agrees with the first: usable, with their type")
    -- 4) answering others' questions
    SetAuras("raid4", { { id = 3981, type = "Curse", spellId = 398100, name = "Malédiction" } })
    SetAuras("raid4", {})
    M.advance(3)
    M.advance(1) -- (timers see the end of an advance: keep the question after it)
    M.sent = {}
    E("Q1:tankou:" .. K.EncodeIDs({ 398100, 398101 }), "Magounet")
    M.advance(3.1)
    local a = Msgs("E1:")
    check(#a == 1 and a[1] == "E1:398100C0", "asked about a debuff I know: I answer, only that one: " .. table.concat(a, " | "))
    M.advance(1)
    M.sent = {}
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    E("E1:398100C", "Druidette")
    M.advance(3.1)
    check(#Msgs("E1:") == 0, "somebody answered first: I stay quiet")
    M.advance(1)
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    E("E1:398100C", "Tankou")
    M.advance(3.1)
    check(#Msgs("E1:") == 1, "the player it came from does not count as an answer")
    M.advance(1)
    M.sent = {}
    E("Q1:moi:" .. K.EncodeIDs({ 398100 }), "Magounet")
    M.advance(3.1)
    check(#Msgs("E1:") == 0, "they heard it from me: no answer")
    -- 5) the game's word: seen here without a dispel type, a claim is dropped
    E("E1:398200M", "Tankou")
    E("E1:398201M", "Tankou")
    E("E1:398201M", "Voleur")
    check(K.pending[398200] and ns.known[398201], "one pending, one received from two players")
    SetAuras("raid5", { { id = 3982, type = nil, spellId = 398200, name = "Coup" }, { id = 3983, type = nil, spellId = 398201, name = "Entaille" } })
    SetAuras("raid5", {})
    check(not K.pending[398200] and not ns.learned[398200] and not ns.known[398201] and not ns.learned[398201],
        "seen without a dispel type: both dropped (what the others said was wrong)")
    -- 6) seen here: a pending debuff is your own, and goes out as a first-hand report
    M.sent = {}
    SetAuras("raid6", { { id = 3984, type = "Magic", spellId = 398004, name = "Brûlure" } })
    SetAuras("raid6", {})
    M.advance(2.5)
    check(ns.known[398004] and not ns.known[398004].r and #Msgs("E1:398004M") == 1, "pending, then seen here: your own, sent to the group")
    -- 7) pending: no sound, not exported, not in the count; in the digest only while its witness is in the group
    E("E1:398300D", "Tankou")
    M.advance(1.5)
    local regs = {}
    for _, r in pairs(M.auraSounds) do regs[r.info.unitToken .. ":" .. r.info.spellID] = true end
    check(not regs["raid2:398300"] and regs["raid2:398001"], "a pending disease does not ring; a usable magic one does")
    local text = ns:KnownExportText(false)
    check(not text:find("[398300]", 1, true) and text:find("[398001]", 1, true), "pending debuffs are not exported")
    local d1 = K.Digest()
    local c1, b1 = d1.count, table.concat(d1.b, ",")
    ns.learned[398300].w = { absent = "D" }
    ns:BuildKnown()
    local d2 = K.Digest()
    check(d2.count == c1 and table.concat(d2.b, ",") ~= b1, "its witness gone: no longer in the digest (the count never holds pending ones)")
    ns.learned[398300].w = { tankou = "D" }
    ns:BuildKnown()
    check(table.concat(K.Digest().b, ",") == b1, "its witness in the group: in the digest, so it is not sent to me again")
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned")
    check(Has(M.printed, ns.L.LEARN_PENDING:format(ns:KnownCounts().pending)) and ns:KnownCounts().pending >= 1, "/anti learned: how many wait for a second player")
    -- 8) forgotten after 30 days without a second player
    ns.learned[398300].at = time() - K.PENDING_DAYS * 86400 - 10
    ns:BuildKnown()
    check(not ns.learned[398300] and not K.pending[398300], "pending for 30 days: forgotten")
    -- 9) in combat: nothing asked, nothing answered
    E("E1:398400M", "Tankou")
    Fight(true)
    M.sent = {}
    for _ = 1, 20 do M.advance(1) end
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    for _ = 1, 4 do M.advance(1) end
    local inCombat = #Msgs()
    Fight(false)
    for _ = 1, 5 do M.advance(1) end
    check(inCombat == 0 and #Msgs("Q1:") == 1, "in combat nothing leaves; the question goes after the fight")
    ClearLearned()
    M.aurasSecret = false
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Several clients side by side (separate run)")
do
    local h = io.popen("lua5.1 test_multiclient.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    local p, f = out:match("(%d+) passed, (%d+) failed")
    check(p and tonumber(f) == 0 and tonumber(p) >= 23, "raid rules between several clients (latency, duplicates, losses, loading screens, reloads, rank changes, two masters): " .. (p or "?") .. " passed, " .. (f or "?") .. " failed")
    if f and tonumber(f) > 0 then io.write(out) end
end

section("Merging learned debuffs into KnownData.lua (tools/merge_learned.lua)")
do
    local h = io.popen("lua5.1 test_merge_learned.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    local p, f = out:match("(%d+) passed, (%d+) failed")
    check(p and tonumber(f) == 0 and tonumber(p) >= 14, "exports seen, received, conflicting, merged twice: " .. (p or "?") .. " passed, " .. (f or "?") .. " failed")
    if f and tonumber(f) > 0 then io.write(out) end
end

io.write(string.format("\n%d passed, %d failed\n", pass, fail))
if #M.errors > 0 then io.write("Lua errors:\n  ", table.concat(M.errors, "\n  "), "\n") end
os.exit(fail == 0 and 0 or 1)
