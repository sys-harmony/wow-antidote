-- Logins (lua5.1 test_login.lua [addon dir] [case]), one saved state per case:
--   old    data older than version 9: dropped once (defaults, the welcome message,
--          settings saved under "First Surname - Realm"); the next login keeps them;
--   v9     1.0.0-beta32 to beta39 data: kept, converted to version 10 (debuffs
--          received from one player wait for a second one);
--   newer  data of a later version: kept as it is, a notice, version not lowered;
--   broken values of the wrong type or out of range: back to the defaults.
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"
local case = arg[2] or "old"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end
M.raid = false
M.units = { player = { name = "Moi", surname = "Lumière", class = "PRIEST", friendly = true, auras = {} } }
M.known[527] = true
M.playerTypes = { Magic = true }
local KEY = "Moi Lumière - Forever"
if case == "old" then
    AntidoteDB = { dbVersion = 8, chars = { ["Moi - Forever"] = { grid = { size = 30 }, debug = true } } }
elseif case == "v9" then
    AntidoteDB = { dbVersion = 9, chars = { [KEY] = { grid = { size = 30, columns = 5 }, profile = "tank", tankNames = { ["roc val"] = true } } },
        learned = { [391001] = { t = "Curse", at = 1 }, [391002] = { t = "Magic", at = M.clock - 86400, r = true } } }
elseif case == "newer" then
    AntidoteDB = { dbVersion = 99, future = "kept", chars = { [KEY] = { grid = { size = 26 }, futureOption = 3 } } }
elseif case == "broken" then
    AntidoteDB = { dbVersion = 10, chars = { [KEY] = {
        grid = { size = "big", columns = 500, spacing = -3, scale = 0 / 0, point = { "CENTER" } },
        profile = "weird", filterMode = 7, sound = "yes", priorityNames = { 12, "lame val" },
        skipNames = { [3] = true, ["roc val"] = "x", ["aube val"] = true },
        customOrder = { "TANK", "TANK", "NOPE" }, ignoreList = { 5, { id = 710, all = true } }, spot = 4,
    } } }
    AntidoteCharDB = { master = "no", spellOverride = 3 }
end
local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)
local function Printed(text)
    for _, l in ipairs(M.printed) do if l:find(text, 1, true) then return true end end
    return false
end
local db = ns.db
local out
if case == "old" then
    local keys = 0
    for _ in pairs(AntidoteDB.chars) do keys = keys + 1 end
    out = ("key=%s chars=%d size=%s debug=%s hint=%s version=%s"):format(tostring(ns.charKey), keys,
        tostring(db.grid.size), tostring(db.debug), tostring(Printed(ns.L.BTN_FIRST_HINT)), tostring(AntidoteDB.dbVersion))
    -- next login: kept
    db.grid.size = 30
    ns.db = nil
    ns.InitDB()
    out = out .. ("\nnext size=%s version=%s"):format(tostring(ns.db.grid.size), tostring(AntidoteDB.dbVersion))
elseif case == "v9" then
    local r = AntidoteDB.learned[391002]
    out = ("size=%s columns=%s profile=%s tank=%s version=%s seen=%s pending=%s witness=%s"):format(
        tostring(db.grid.size), tostring(db.grid.columns), tostring(db.profile), tostring(db.tankNames["roc val"]),
        tostring(AntidoteDB.dbVersion), tostring(ns.known[391001] ~= nil), tostring(ns.known[391002] == nil and ns.KnownInternals.pending[391002] ~= nil),
        tostring(r and r.w and r.w["?"]))
elseif case == "newer" then
    out = ("size=%s future=%s option=%s version=%s notice=%s"):format(tostring(db.grid.size), tostring(AntidoteDB.future),
        tostring(db.futureOption), tostring(AntidoteDB.dbVersion), tostring(Printed(ns.L.DB_NEWER)))
elseif case == "broken" then
    local order = table.concat(db.customOrder, ",")
    local tanks = 0
    for _, c in ipairs(db.customOrder) do if c == "TANK" then tanks = tanks + 1 end end
    out = ("size=%s columns=%s spacing=%s scale=%s point=%s profile=%s filter=%s sound=%s prio=%s skip=%s order=%s ignore=%d spot=%s master=%s spells=%s"):format(
        tostring(db.grid.size), tostring(db.grid.columns), tostring(db.grid.spacing), tostring(db.grid.scale), tostring(type(db.grid.point[2]) == "string" and type(db.grid.point[4]) == "number"),
        tostring(db.profile), tostring(db.filterMode), tostring(db.sound), table.concat(db.priorityNames, ","),
        tostring(db.skipNames["aube val"] == true and db.skipNames["roc val"] == nil and db.skipNames[3] == nil),
        (order:match("^TANK,") and not order:find("NOPE") and tanks == 1 and #db.customOrder == #ns.DEFAULT_CUSTOM) and "ok" or order,
        #db.ignoreList, tostring(type(db.spot) == "table" and db.spot.enabled), tostring(ns.cdb.master), type(ns.cdb.spellOverride))
end
io.write(out, "\n", ("errors=%d\n"):format(#M.errors))
