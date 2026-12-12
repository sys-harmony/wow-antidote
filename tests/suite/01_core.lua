-- Antidote tests - Login, the priority order, the next player to cure, the Antidote key, combat and the Quick dispel button.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U, SpotGrey, Said = T.M, T.ns, T.check, T.section, T.U, T.SpotGrey, T.Said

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
    -- out of combat: any click, the next player and the spell for their debuff
    OnlyDebuff("raid7", 9301, "Disease")
    check(ns.nextUnit == "raid7" and b:GetAttribute("atd-autounit") == "raid7" and b:GetAttribute("atd-autospell") == "Abolir maladie",
        "out of combat it points at the next player, with the spell for their debuff")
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
    check(named, "tooltip: the next player's, as on their square")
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
