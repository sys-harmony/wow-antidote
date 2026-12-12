-- What the decurse button shows, value by value: lua5.1 compare_spot.lua <addon dir>
-- Run it on two versions and compare the output (diff) to prove that a change
-- leaves the button's looks exactly as they were (baseline: button_baseline.txt).
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end
local function U(name, class, role, extra)
    local u = { name = name, class = class, role = role, friendly = true, auras = {}, inRange = true }
    for k, v in pairs(extra or {}) do u[k] = v end
    return u
end
M.raid = true
M.units = {
    raid1 = U("Moi", "PRIEST", "HEALER"),
    raid2 = U("Tankou", "WARRIOR", "TANK", { mt = true }),
    raid3 = U("Magounet", "MAGE", "DAMAGER"),
    raid4 = U("Voleur", "ROGUE", "DAMAGER"),
}
M.units.player = M.units.raid1
M.known[527] = true; M.known[988] = true; M.known[552] = true; M.known[528] = true
M.playerTypes = { Magic = true, Disease = true }
-- one icon per spell, to see which spell the button shows
C_Spell.GetSpellTexture = function(spell) return "icon:" .. tostring(spell) end
local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)

local ov = ns.spotOverlay
local function V(t)
    if type(t) ~= "table" then return tostring(t) end
    local out = {}
    for i = 1, 4 do
        local x = t[i]
        out[i] = (x == nil and "-") or (type(x) == "number" and ("%.3f"):format(x)) or "secret"
    end
    return table.concat(out, ",")
end
local function S(r) return r:IsShown() and "on" or "off" end
local function Dump(label)
    io.write(("%s | edge=%s bg=%s glow=%s:%s icon1=%s:%s:%s:%s:%.3f range=%s badge=%s\n"):format(label,
        V(ov.edge._vc), V(ov.bg._vc), S(ov.glow), V(ov.glow._vc),
        S(ov.icon1), tostring(ov.icon1._texture), V(ov.icon1._vc), tostring(ov.icon1._desat or false), ov.icon1:GetAlpha(),
        S(ov.range), S(ov.badge)))
end
local function Set(unit, auras)
    M.units[unit].auras = auras
    M.fire("UNIT_AURA", unit)
    ns:ScanAll()
end
-- someone to cure: every debuff type the priest cures, out of combat and in combat
Set("raid3", { { id = 1, type = "Magic", spellId = 100, name = "Brûlure" } })
Dump("magic, mage")
Set("raid2", { { id = 2, type = "Disease", spellId = 101, name = "Peste" } })
Dump("disease, tank first")
Set("raid2", {})
Set("raid3", {})
M.units.raid4.hostile, M.units.raid4.charmed = true, true
M.fire("UNIT_FLAGS", "raid4")
M.advance(0.3)
Dump("mind control")
M.units.raid4.hostile, M.units.raid4.charmed = nil, nil
M.fire("UNIT_FLAGS", "raid4")
M.advance(0.3)
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
Set("raid4", { { id = 3, type = "Magic", spellId = 102, name = "Gel" } })
Dump("in combat, magic")
M.units.raid4.inRange = false
ns:ScanAll()
Dump("in combat, the only one out of range (skipped: nobody reachable)")
M.units.raid4.inRange = true
Set("raid4", {})
Dump("in combat, nothing to cure")
M.hideAuraList = true
Set("raid4", { { id = 4, type = "Magic", spellId = 103, name = "Givre" } })
Dump("in combat, debuffs hidden by the game")
M.hideAuraList = false
M.fire("PLAYER_REGEN_ENABLED")
M.inCombat = false
Set("raid4", {})
Dump("out of combat, nothing to cure")
io.write(("errors=%d\n"):format(#M.errors))
