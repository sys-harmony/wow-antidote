-- Cost of one full scan in a 40-man raid, in combat (Lua 5.1 + wowmock).
-- Counts calls to the game (aura, unit, spell APIs, secret checks, widget
-- methods), Lua time in this sandbox and garbage created per scan.
-- Usage, from tests/: lua5.1 lab/bench_scan.lua [addon dir] [scans]
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local function print(s) io.write(s, "\n") end -- the mock captures print()
local dir = arg[1] or "../Antidote"
local N = tonumber(arg[2]) or 500

local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end

------------------------------------------------------------------------
-- Call counters, installed before the addon caches any API in locals
------------------------------------------------------------------------
local counts, counting = {}, false
local function wrap(label, fn)
    return function(...)
        if counting then counts[label] = (counts[label] or 0) + 1 end
        return fn(...)
    end
end
local GLOBAL_PATTERNS = { "^Unit", "^Get", "^Is", "^InCombat", "^issecret", "^PlayerCan" }
for name, fn in pairs(_G) do
    if type(fn) == "function" then
        for _, p in ipairs(GLOBAL_PATTERNS) do
            if name:match(p) then _G[name] = wrap(name, fn) break end
        end
    end
end
for _, ns in ipairs({ "C_UnitAuras", "C_Spell", "C_SpellBook", "C_Secrets" }) do
    local t = _G[ns]
    if type(t) == "table" then
        for k, fn in pairs(t) do
            if type(fn) == "function" then t[k] = wrap(ns .. "." .. k, fn) end
        end
    end
end
do -- widget methods (shared metatables of frames and regions)
    local f = CreateFrame("Frame")
    local tex = f:CreateTexture()
    for _, mt in ipairs({ getmetatable(f), getmetatable(tex) }) do
        for k, fn in pairs(mt) do
            if type(fn) == "function" and k ~= "__index" then mt[k] = wrap("widget:" .. k, fn) end
        end
    end
end

------------------------------------------------------------------------
-- A 40-man raid: 8 groups of 5, 4 priests, 2 tanks, 8 healers
------------------------------------------------------------------------
local CLASSES = { "MAGE", "ROGUE", "HUNTER", "WARLOCK", "WARRIOR" }
M.raid = true
M.units = {}
local id = 1000
for i = 1, 40 do
    local class, role = CLASSES[i % #CLASSES + 1], "DAMAGER"
    if i == 2 or i == 7 then class, role = "WARRIOR", "TANK" end
    if i == 1 or i == 11 or i == 21 or i == 31 then class, role = "PRIEST", "HEALER" end
    if i == 3 or i == 13 then class, role = "DRUID", "HEALER" end
    if i == 4 or i == 14 then class, role = "PALADIN", "HEALER" end
    local u = { name = "P" .. i, class = class, role = role, group = math.ceil(i / 5),
        friendly = true, inRange = (i % 9 ~= 0), auras = {} }
    -- two debuffs nobody can cure on everyone (sunders, burns, raid-wide auras...)
    for _ = 1, 2 do id = id + 1; u.auras[#u.auras + 1] = { id = id } end
    M.units["raid" .. i] = u
end
M.units.player = M.units.raid1
local function addAura(i, t, cc) id = id + 1; table.insert(M.units["raid" .. i].auras, { id = id, type = t, cc = cc }) end
for _, i in ipairs({ 5, 9, 17, 22, 28, 36 }) do addAura(i, "Magic") end -- six magic debuffs
addAura(13, "Magic", true)  -- a feared druid healer
addAura(2, "Disease")       -- the tank
addAura(19, "Curse")        -- not for priests

M.known[527] = true; M.known[988] = true; M.known[552] = true; M.known[528] = true
M.playerTypes = { Magic = true, Disease = true }

local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
for _ = 1, 20 do ns:ScanAll() end -- warm-up (verdict caches, tables)
assert(#M.errors == 0, table.concat(M.errors, " | "))

------------------------------------------------------------------------
-- Measure
------------------------------------------------------------------------
collectgarbage("collect")
local memBefore = collectgarbage("count")
collectgarbage("stop")
counting = true
local t0 = os.clock()
for _ = 1, N do ns:ScanAll() end
local elapsed = os.clock() - t0
counting = false
local garbage = (collectgarbage("count") - memBefore) / N
collectgarbage("restart")

local byCat, total = {}, 0
local list = {}
for name, n in pairs(counts) do
    local per = n / N
    total = total + per
    local cat = name:match("^widget:") and "widget methods"
        or name:match("^C_UnitAuras") and "aura API"
        or name:match("^issecret") and "secret checks"
        or (name:match("^Unit") or name:match("^C_Spell")) and "unit / spell API"
        or "other"
    byCat[cat] = (byCat[cat] or 0) + per
    list[#list + 1] = { name = name, per = per }
end
table.sort(list, function(a, b) return a.per > b.per end)

print(("Roster: %d units, in combat, sharing %s, %d curable for this priest"):format(
    #ns.roster, ns.cfg.share and "on" or "off", ns.curableCount or 0))
print(("Per full scan: %.0f calls to the game, %.3f ms of Lua here, %.1f KB of garbage"):format(
    total, elapsed * 1000 / N, garbage))
local cats = {}
for cat, n in pairs(byCat) do cats[#cats + 1] = { cat = cat, n = n } end
table.sort(cats, function(a, b) return a.n > b.n end)
for _, c in ipairs(cats) do print(("  %-18s %6.0f"):format(c.cat, c.n)) end
print("Top calls:")
for i = 1, math.min(12, #list) do print(("  %-45s %6.1f"):format(list[i].name, list[i].per)) end
for _, hz in ipairs({ 2, 10 }) do
    print(("At %2d scans/s: %6.0f calls/s, %5.1f ms/s of Lua here, %6.0f KB/s of garbage"):format(
        hz, total * hz, elapsed * 1000 / N * hz, garbage * hz))
end

------------------------------------------------------------------------
-- Where the garbage comes from (the mock's secrets are tables: the game's are not)
------------------------------------------------------------------------
local function measure(fn, reps)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, reps do fn() end
    local kb = (collectgarbage("count") - before) / reps
    collectgarbage("restart")
    return kb
end
local secretSize = measure(function() M.secret(1) end, 10000)
local secrets = 0
local realSecret = M.secret
M.secret = function(v) secrets = secrets + 1 return realSecret(v) end
local scanUnits = measure(function() for _, info in ipairs(ns.roster) do ns:ScanUnit(info) end end, N)
local perScanSecrets = secrets / N
secrets = 0
local choose = measure(function() ns.ChooseNext() end, N)
local visuals = measure(function()
    if ns.UpdateGridVisuals then ns:UpdateGridVisuals() end
    if ns.UpdateSpot then ns:UpdateSpot() end
    if ns.UpdateAutoTarget then ns:UpdateAutoTarget() end
end, N)
local visualSecrets = secrets / N
M.secret = realSecret
print(("Garbage per scan: reading 40 units %.1f KB (of which mock secrets %.1f KB), choosing %.1f KB, drawing %.1f KB (mock secrets %.1f KB)"):format(
    scanUnits, perScanSecrets * secretSize, choose, visuals, visualSecrets * secretSize))
local real = scanUnits - perScanSecrets * secretSize + choose + visuals - visualSecrets * secretSize
print(("Without the mock's secret tables: about %.1f KB per scan, %.0f KB/s at 10 scans/s"):format(real, real * 10))

-- Same, with the mock's widget setters made allocation-free (the game's do not create tables)
do
    local f = CreateFrame("Frame")
    local tex = f:CreateTexture()
    local saved = {}
    for _, mt in ipairs({ getmetatable(f), getmetatable(tex) }) do
        for k, fn in pairs(mt) do
            if type(fn) == "function" and (k:match("^Set") or k == "ClearAllPoints") then
                saved[#saved + 1] = { mt, k, fn }
                mt[k] = function() end
            end
        end
    end
    secrets = 0
    M.secret = function(v) secrets = secrets + 1 return realSecret(v) end
    local drawing = measure(function()
        if ns.UpdateGridVisuals then ns:UpdateGridVisuals() end
        if ns.UpdateSpot then ns:UpdateSpot() end
        if ns.UpdateAutoTarget then ns:UpdateAutoTarget() end
    end, N)
    local drawingSecrets = secrets / N * secretSize
    M.secret = realSecret
    for _, s in ipairs(saved) do s[1][s[2]] = s[3] end
    local reading = measure(function() for _, info in ipairs(ns.roster) do ns:ScanUnit(info) end end, N)
    print(("Without the mock's own allocations: reading %.1f KB/scan, drawing %.1f KB/scan, choosing %.1f KB/scan"):format(
        reading, drawing - drawingSecrets, choose))
    local total2 = reading + drawing - drawingSecrets + choose
    print(("=> about %.0f KB per scan, %.0f KB/s at 10 scans/s"):format(total2, total2 * 10))
end

------------------------------------------------------------------------
-- A busy raid fight: every 0.1 s the auras of 5 players change (buffs,
-- debuffs, heals over time...). Before beta16 each change meant a full scan;
-- since beta16 only those 5 players are read again, plus a full scan twice a
-- second (range, deaths).
------------------------------------------------------------------------
do
    local function cost(fn, reps)
        for k in pairs(counts) do counts[k] = nil end
        collectgarbage("collect")
        collectgarbage("stop")
        local mem = collectgarbage("count")
        counting = true
        local t = os.clock()
        for _ = 1, reps do fn() end
        local ms = (os.clock() - t) * 1000 / reps
        counting = false
        local kb = (collectgarbage("count") - mem) / reps
        collectgarbage("restart")
        local calls = 0
        for name, n in pairs(counts) do
            if not name:match("^issecret") then calls = calls + n end -- secret checks cost next to nothing
        end
        return calls / reps, ms, kb
    end
    local fc, fms, fkb = cost(function() ns:ScanAll() end, N)
    print(("Busy fight, full scan: %.0f calls (secret checks aside), %.3f ms, %.1f KB"):format(fc, fms, fkb))
    if ns.ScanChanged and ns.dirtyUnits then
        local i = 0
        local pc, pms, pkb = cost(function()
            for _ = 1, 5 do
                i = i % 40 + 1
                ns.dirtyUnits["raid" .. i] = true
            end
            ns:ScanChanged()
        end, N)
        print(("Busy fight, 5 players read again: %.0f calls, %.3f ms, %.1f KB"):format(pc, pms, pkb))
        print(("Per second (8 partial + 2 full): %.0f calls, %.1f ms, %.0f KB   (all full: %.0f calls, %.1f ms, %.0f KB)"):format(
            8 * pc + 2 * fc, 8 * pms + 2 * fms, 8 * pkb + 2 * fkb, 10 * fc, 10 * fms, 10 * fkb))
    else
        print(("Per second (10 full scans): %.0f calls, %.1f ms, %.0f KB"):format(10 * fc, 10 * fms, 10 * fkb))
    end
end
