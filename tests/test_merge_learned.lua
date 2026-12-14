-- tools/merge_learned.lua on made-up exports, against a copy of KnownData.lua.
-- lua5.1 test_merge_learned.lua [addon dir]   (also run by run_tests.lua)
local dir = arg[1] or "../Antidote"
local lua = arg[-1] or "lua5.1"
local pass, fail = 0, 0
local function check(cond, msg)
    if cond then pass = pass + 1 else fail = fail + 1; io.write("FAIL: ", msg, "\n") end
end
local function read(path) local f = assert(io.open(path)) local s = f:read("*a") f:close() return s end
local function write(path, s) local f = assert(io.open(path, "w")) f:write(s) f:close() end
local function run(args)
    local h = io.popen(lua .. " ../tools/merge_learned.lua " .. args .. " 2>&1")
    local out = h:read("*a")
    h:close()
    return out
end
-- The KnownData table the addon would see.
local function load(path)
    local ns = {}
    local chunk = assert(loadfile(path))
    setfenv(chunk, { })
    chunk("Antidote", ns)
    return ns.KNOWN_DATA
end

local data = os.tmpname()
write(data, read(dir .. "/KnownData.lua"))
local before = load(data)
check(type(before) == "table", "the shipped KnownData.lua loads")
local shipped = 0
for _ in pairs(before) do shipped = shipped + 1 end

-- Two players. The first header line and the chat around are ignored.
local a, b = os.tmpname(), os.tmpname()
write(a, table.concat({
    "Here is my list!",
    "\t-- Antidote 1.0.0-beta40, 2026-12-01: 4 debuffs, 3 seen here, 1 received",
    '\t[900001] = { "Magic", 409 }, -- Test Hex, Molten Core',
    '\t[900002] = { "Curse" }, -- Test Curse (received)',
    '\t[900003] = { "Poison", 48 }, -- Test Venom, Blackfathom Deeps',
    '\t[900004] = { "Disease" }, -- Test Plague',
}, "\n"))
write(b, table.concat({
    '[900002] = { "Curse", 36 }, -- Test Curse, Deadmines (received)',
    '[900003] = { "Disease" }, -- Test Venom',
    '[900005] = { "Magic" }, -- Lonely Hex (received)',
    '[900001] = { "Magic" }, -- Test Hex',
    '[900006] = { "Shadow" }, -- not a dispel type',
}, "\n"))

local out = run("--dry-run --data " .. data .. " " .. a .. " " .. b)
check(read(data) == read(dir .. "/KnownData.lua"), "--dry-run writes nothing")
check(out:find("Added (3)", 1, true), "dry run reports 3 additions: " .. out)

out = run("--data " .. data .. " " .. a .. " " .. b)
local known = load(data)
check(known[900001] and known[900001][1] == "Magic" and known[900001][2] == 409, "seen by a player: built in, with its instance")
check(known[900002] and known[900002][1] == "Curse" and known[900002][2] == 36, "received by two players: built in")
check(known[900004] and known[900004][1] == "Disease" and known[900004][2] == nil, "no instance: none written")
check(known[900003] == nil and out:find("900003: Disease / Poison", 1, true), "types that differ: left out and reported")
check(known[900005] == nil and out:find("Received by one player only", 1, true), "received by one player only: left out")
check(known[900006] == nil, "not a dispel type: ignored")
local count = 0
for _ in pairs(known) do count = count + 1 end
check(count == shipped + 3, "exactly three debuffs added: " .. count)
check(read(data):find('\n    [900001] = { "Magic", 409 }, -- Test Hex, Molten Core', 1, true), "the line keeps the name for the reader, indented like the code")
check(not read(data):find("(received)", 1, true), "markers of the export are not copied")

-- Again with the same exports: nothing changes.
local once = read(data)
run("--data " .. data .. " " .. a .. " " .. b)
check(read(data) == once, "merging the same exports twice changes nothing")

-- A later export that contradicts a built-in type is reported, the built-in entry stays.
local c = os.tmpname()
write(c, '[900001] = { "Curse" }, -- Test Hex')
out = run("--data " .. data .. " " .. c)
check(load(data)[900001][1] == "Magic" and out:find("built in: Magic", 1, true), "a built-in type is never overwritten")

os.remove(data); os.remove(a); os.remove(b); os.remove(c)
io.write(string.format("%d passed, %d failed\n", pass, fail))
os.exit(fail == 0 and 0 or 1)
