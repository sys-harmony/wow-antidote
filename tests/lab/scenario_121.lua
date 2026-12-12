-- Antidote under the 12.1 aura rules (Midnight 12.1, and Forever if it follows them):
-- while auras are secret (combat), GetUnitAuraInstanceIDs returns a secret
-- vector and the calls by index / instance ID raise a Lua error.
-- From tests/: lua5.1 lab/scenario_121.lua [addon dir]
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
local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)

-- the 12.1 rule: these calls raise an error while auras are secret
for _, name in ipairs({ "GetAuraDataByAuraInstanceID", "GetAuraDataByIndex", "GetAuraDispelTypeColor", "IsAuraFilteredOutByInstanceID" }) do
    local real = C_UnitAuras[name]
    C_UnitAuras[name] = function(...)
        if M.inCombat and M.hideAuraList then error(name .. ": auras are secret") end
        return real(...)
    end
end

local function Sq(unit)
    for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == unit then return sq end end
end
local function Report(label)
    local lit = {}
    for _, u in ipairs({ "raid2", "raid3", "raid4" }) do
        local sq = Sq(u)
        local what = "dark"
        if sq and sq.fill._shown then
            what = "lit"
        elseif sq and sq.engine and sq.engine._shown and sq.engineC then
            local b = M.EngineVisible(sq.engineC)
            if b then
                local hint = b._dtText and b._dtText.fs._shown and b._dtText.fs._text or ""
                what = "game:" .. tostring(b._type) .. (hint ~= "" and ("[" .. hint .. "]") or "")
            end
        end
        lit[#lit + 1] = u .. "=" .. what
    end
    local ov = ns.spotOverlay
    local button = ov.glow:IsShown() and "lit" or "grey"
    io.write(("%-34s next=%-7s button=%-5s squares: %s errors=%d\n"):format(label,
        tostring(ns.nextUnit), button, table.concat(lit, " "), #M.errors))
end
local function Set(unit, auras)
    M.units[unit].auras = auras
    M.fire("UNIT_AURA", unit)
    M.advance(0.2)
end

Set("raid3", { { id = 1, type = "Magic" } })
Report("out of combat, mage has magic")
M.hideAuraList = true
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.advance(0.6)
Report("combat starts (12.1 rules)")
Set("raid4", { { id = 2, type = "Disease" } })
Report("combat, rogue gets a disease")
-- what still works in combat: the key on a hovered square, a click on a square
M.secureClicks = {}
M.cursorOver = Sq("raid4")
AntidoteButton2:Click("LeftButton", true)
local c = M.secureClicks[#M.secureClicks]
io.write(("key 2 over the rogue's square: %s\n"):format(c and (tostring(c.unit) .. " / " .. tostring(c.spell)) or "nothing cast"))
M.cursorOver = nil
M.secureClicks = {}
Sq("raid3"):Click("LeftButton", true)
c = M.secureClicks[#M.secureClicks]
io.write(("left click on the mage's square: %s\n"):format(c and (tostring(c.unit) .. " / " .. tostring(c.spell)) or "nothing cast"))
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
M.advance(0.6)
Report("combat over")
M.printed = {}
SlashCmdList.ANTIDOTE("status")
for _, l in ipairs(M.printed) do if l:find(ns.L.STATUS_HIDDEN:sub(1, 15), 1, true) then io.write("/anti status: " .. l .. "\n") end end
for _, e in ipairs(M.errors) do io.write("ERROR: " .. e .. "\n") end
