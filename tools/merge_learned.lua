-- Merges "/anti learned export" texts sent by players into Antidote/KnownData.lua.
--
--   lua5.1 tools/merge_learned.lua [--dry-run] [--data path/to/KnownData.lua] export1.txt [export2.txt ...]
--
-- An export is the text of the in-game export window: one line per debuff,
--   [spellID] = { "Magic", instanceID }, -- name, zone (received)
-- with the instance ID optional and "(received)" when the player got it from
-- another Antidote rather than seeing it themselves. Other lines are ignored, so a
-- whole message can be pasted as is.
--
-- The same rules as in game decide what gets built in:
--   * a debuff seen by a player themselves is accepted;
--   * a debuff only received must come from at least two exports;
--   * a debuff whose type differs between two sources (exports or the current
--     KnownData.lua) is left out and reported: the author decides.
-- Entries already built in are kept. The file is written back sorted by spell
-- ID; --dry-run only prints what would change.

local TYPES = { Magic = true, Curse = true, Disease = true, Poison = true }

local function fail(msg)
    io.stderr:write("merge_learned: ", msg, "\n")
    os.exit(2)
end

-- Arguments
local here = (arg[0]:match("^(.*)[/\\]") or ".")
local dataPath = here .. "/../Antidote/KnownData.lua"
local dryRun, exports = false, {}
local i = 1
while arg[i] do
    local a = arg[i]
    if a == "--dry-run" then
        dryRun = true
    elseif a == "--data" then
        i = i + 1
        dataPath = arg[i] or fail("--data needs a path")
    else
        exports[#exports + 1] = a
    end
    i = i + 1
end
if #exports == 0 then fail("no export file given (see the header of this script)") end

-- One export or data line, or nil.
local function ParseLine(line)
    local id, kind, rest = line:match('^%s*%[(%d+)%]%s*=%s*{%s*"(%a+)"(.-)}%s*,?%s*(.*)$')
    if not id or not TYPES[kind] then return nil end
    local zone = rest:match("^%s*,%s*(%d+)%s*$")
    local tail = line:match("}%s*,?%s*%-%-%s*(.*)$") or ""
    local received = tail:find("(received)", 1, true) ~= nil
    local note = tail:gsub("%s*%(received%)", ""):gsub("%s*%(built in%)", ""):gsub("%s+$", "")
    return { id = tonumber(id), t = kind, z = tonumber(zone), note = note, received = received }
end

local function ReadFile(path)
    local f = io.open(path, "r")
    if not f then fail("cannot read " .. path) end
    local text = f:read("*a")
    f:close()
    return text
end

-- Current KnownData.lua: the text around the table, and its entries.
local data = ReadFile(dataPath)
local head, body = data:match("^(.-ns%.KNOWN_DATA%s*=%s*{\n)(.-)\n?}%s*$")
if not head then fail(dataPath .. " does not look like KnownData.lua (ns.KNOWN_DATA = { ... })") end
local built = {}
for line in (body .. "\n"):gmatch("([^\n]*)\n") do
    local e = ParseLine(line)
    if e then built[e.id] = e end
end

-- Exports: who saw what.
local votes = {} -- [id] = { seen = n, received = n, types = { [type] = true }, best = entry }
for _, path in ipairs(exports) do
    local inThisFile = {}
    for line in (ReadFile(path) .. "\n"):gmatch("([^\n]*)\n") do
        local e = ParseLine(line)
        if e and not inThisFile[e.id] then
            inThisFile[e.id] = true
            local v = votes[e.id] or { seen = 0, received = 0, types = {} }
            votes[e.id] = v
            v.types[e.t] = true
            if e.received then v.received = v.received + 1 else v.seen = v.seen + 1 end
            if not v.best or (v.best.received and not e.received) or (not v.best.z and e.z) then v.best = e end
        end
    end
end

-- Decide.
local added, conflicts, waiting = {}, {}, {}
local ids = {}
for id in pairs(votes) do ids[#ids + 1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
    local v = votes[id]
    local nTypes = 0
    for _ in pairs(v.types) do nTypes = nTypes + 1 end
    local old = built[id]
    if nTypes > 1 or (old and not v.types[old.t]) then
        conflicts[#conflicts + 1] = id
    elseif not old then
        if v.seen >= 1 or v.received >= 2 then
            built[id] = { id = id, t = v.best.t, z = v.best.z, note = v.best.note }
            added[#added + 1] = id
        else
            waiting[#waiting + 1] = id
        end
    elseif not old.z and v.best.z then
        old.z = v.best.z
    end
end

-- Report.
local function List(t)
    local out = {}
    for _, id in ipairs(t) do
        local e = built[id] or votes[id].best
        out[#out + 1] = ("  %d %s%s"):format(id, e.t or "?", e.note ~= "" and (" -- " .. e.note) or "")
    end
    return table.concat(out, "\n")
end
print(("%d export(s), %d debuff(s) in them, %d already built in"):format(#exports, #ids, #ids - #added - #conflicts - #waiting))
if #added > 0 then print(("Added (%d):\n%s"):format(#added, List(added))) end
if #waiting > 0 then print(("Received by one player only, left out (%d):\n%s"):format(#waiting, List(waiting))) end
if #conflicts > 0 then
    print(("Type differs between sources, left out (%d):"):format(#conflicts))
    for _, id in ipairs(conflicts) do
        local seenTypes = {}
        for t in pairs(votes[id].types) do seenTypes[#seenTypes + 1] = t end
        table.sort(seenTypes)
        print(("  %d: %s%s"):format(id, table.concat(seenTypes, " / "),
            built[id] and (" (built in: " .. built[id].t .. ")") or ""))
    end
end
if dryRun then return end

-- Write back, sorted by spell ID.
local order = {}
for id in pairs(built) do order[#order + 1] = id end
table.sort(order)
local lines = {}
for _, id in ipairs(order) do
    local e = built[id]
    lines[#lines + 1] = ("    [%d] = { %q%s },%s"):format(id, e.t, e.z and (", " .. e.z) or "",
        (e.note and e.note ~= "") and (" -- " .. e.note) or "")
end
local out = head .. table.concat(lines, "\n") .. (#lines > 0 and "\n" or "") .. "}\n"
local f = io.open(dataPath, "w")
if not f then fail("cannot write " .. dataPath) end
f:write(out)
f:close()
print(("Wrote %s: %d debuff(s) built in"):format(dataPath, #order))
