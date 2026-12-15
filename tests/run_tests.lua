-- Test runner for Antidote (Lua 5.1): lua5.1 run_tests.lua <addon dir>
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"

local pass, fail = 0, 0
local current = "" -- the running section, for the annotations
-- On GitHub Actions, each failure also becomes an annotation on the run.
local function annotate(title, msg)
    if os.getenv("GITHUB_ACTIONS") ~= "true" then return end
    local function esc(text, property)
        text = tostring(text):gsub("%%", "%%25"):gsub("\r", "%%0D"):gsub("\n", "%%0A")
        if property then text = text:gsub(":", "%%3A"):gsub(",", "%%2C") end
        return text
    end
    io.write("::error title=", esc(title, true), "::", esc(msg), "\n")
end
local function check(cond, msg)
    if cond then pass = pass + 1 else
        fail = fail + 1
        io.write("  FAIL: ", msg, "\n")
        annotate(current, msg)
    end
end
local function section(name) current = name; io.write("\n== ", name, "\n") end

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

local ns = M.loadAddon(dir)
check(type(ns.Print) == "function", "addon namespace loaded")

-- The built-in debuffs (KnownData.lua): checked here, then set aside, so the parts
-- test the mechanics from an empty list (11_shared_learning puts it back).
local shippedData, nShipped, badShipped = ns.KNOWN_DATA, 0, {}
local TYPES = { Magic = true, Curse = true, Disease = true, Poison = true }
for id, d in pairs(shippedData or {}) do
    nShipped = nShipped + 1
    if type(id) ~= "number" or type(d) ~= "table" or not TYPES[d[1]] or (d[2] ~= nil and type(d[2]) ~= "number") then
        badShipped[#badShipped + 1] = tostring(id)
    end
end
check(nShipped > 0 and #badShipped == 0, "KnownData.lua: " .. nShipped .. " built-in debuffs, each a type and an instance ID"
    .. (#badShipped > 0 and (" (wrong: " .. table.concat(badShipped, ", ") .. ")") or ""))
ns.KNOWN_DATA = {}

M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)

------------------------------------------------------------------------
-- The parts, in order: each one starts from the game the previous one left.
------------------------------------------------------------------------
local T = { M = M, ns = ns, check = check, section = section, dir = dir, U = U, shippedData = shippedData }
assert(loadfile("suite/helpers.lua"))(T)
for _, part in ipairs({
    "01_core",
    "02_classes_and_groups",
    "03_sharing_and_tanks",
    "04_raid_rules",
    "05_debug_sound_move",
    "06_settings_and_lists",
    "07_languages_and_scans",
    "08_secret_auras",
    "09_learning_and_block",
    "10_icons_halo_cover",
    "11_shared_learning",
    "12_separate_runs",
    "13_click_log",
    "14_outside_target",
}) do
    local ok, err = xpcall(function() assert(loadfile("suite/" .. part .. ".lua"))(T) end, debug.traceback)
    if not ok then
        fail = fail + 1
        io.write("  ERROR in ", part, ": ", tostring(err), "\n")
        annotate("Lua error in " .. part, err)
        break -- the next parts start from the game this one left
    end
end

io.write(string.format("\n%d passed, %d failed\n", pass, fail))
if #M.errors > 0 then io.write("Lua errors:\n  ", table.concat(M.errors, "\n  "), "\n") end
os.exit(fail == 0 and 0 or 1)
