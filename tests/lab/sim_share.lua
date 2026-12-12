-- Raid simulation: several priests running Antidote, with and without sharing.
-- Each priest sees the same raid, reacts 0.3 s after his "next" appears, casts
-- an instant dispel (1.5 s global cooldown) that lands 0.15 s later. A cast that
-- lands on someone already cured is a wasted double dispel.
-- Usage, from tests/: lua5.1 lab/sim_share.lua [addon dir]
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end

local function U(name, class, role)
    return { name = name, class = class, role = role, friendly = true, auras = {}, inRange = true }
end
local PRIEST_NAMES = { "Aube", "Brume", "Cendre", "Dune", "Ether", "Flamme" }

local function BuildRaid(nPriests)
    local units, i = {}, 0
    local function add(u) i = i + 1 units["raid" .. i] = u end
    for p = 1, nPriests do add(U(PRIEST_NAMES[p], "PRIEST", "HEALER")) end
    add(U("Roc", "WARRIOR", "TANK")) add(U("Mur", "WARRIOR", "TANK"))
    add(U("Sylve", "DRUID", "HEALER")) add(U("Ronce", "DRUID", "HEALER"))
    add(U("Lumen", "PALADIN", "HEALER")) add(U("Aegis", "PALADIN", "HEALER"))
    local dps = { "Lame", "Fleche", "Givre", "Braise", "Ombre", "Rune", "Croc", "Dague", "Arc", "Feu", "Glace", "Nuit" }
    for _, n in ipairs(dps) do add(U(n, "ROGUE", "DAMAGER")) end
    return units, i
end

-- boot the addon once
M.raid = true
M.units = BuildRaid(4)
M.units.player = M.units.raid1
M.known = { [527] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)
ns.db.sound = false

local DT, DURATION = 0.05, 300
local REACT, GCD, LATENCY = 0.30, 1.5, 0.15

-- the same fight for every run: when debuffs land, on whom, crowd control or not
local function MakeFight(seed, rate)
    math.randomseed(seed)
    local events, t = {}, 0
    while t < DURATION do
        t = t + (-math.log(1 - math.random()) / rate)
        events[#events + 1] = { t = t, r = math.random(), cc = math.random() }
    end
    return events
end

local function Run(nPriests, share, events)
    local units, n = BuildRaid(nPriests)
    M.units = units
    M.units.player = M.units.raid1
    M.time = M.time + 10
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    ns.db.share = share
    local start = M.time
    local priests = {}
    for p = 1, nPriests do priests[p] = { token = "raid" .. p, gcd = 0, seen = nil, since = 0 } end
    local applied = {}   -- unit -> time the debuff landed
    local flights = {}   -- casts on their way
    local stats = { debuffs = 0, cured = 0, wasted = 0, waits = {}, ccWaits = {}, casts = 0, expired = 0 }
    local ev = 1
    local nextId = 1000
    while M.time - start < DURATION do
        M.time = M.time + DT
        local now = M.time - start
        -- new debuffs
        while events[ev] and events[ev].t <= now do
            local e = events[ev]
            local free = {}
            for i = 1, n do
                local u = M.units["raid" .. i]
                if #u.auras == 0 then free[#free + 1] = "raid" .. i end
            end
            if #free > 0 then
                local unit = free[math.floor(e.r * #free) + 1]
                local u = M.units[unit]
                local cc = (u.role == "HEALER") and e.cc < 0.35
                nextId = nextId + 1
                u.auras = { { id = nextId, type = "Magic", cc = cc } }
                applied[unit] = { t = now, cc = cc, ends = now + (cc and 8 or 20) } -- fears wear off
                stats.debuffs = stats.debuffs + 1
            end
            ev = ev + 1
        end
        -- debuffs wearing off uncured
        for unit, a in pairs(applied) do
            if a.ends <= now then
                M.units[unit].auras = {}
                applied[unit] = nil
                stats.expired = stats.expired + 1
            end
        end
        -- casts landing
        for i = #flights, 1, -1 do
            local f = flights[i]
            if f.land <= now then
                local u = M.units[f.unit]
                if #u.auras > 0 then
                    u.auras = {}
                    local a = applied[f.unit]
                    stats.cured = stats.cured + 1
                    stats.waits[#stats.waits + 1] = now - a.t
                    if a.cc then stats.ccWaits[#stats.ccWaits + 1] = now - a.t end
                    applied[f.unit] = nil
                else
                    stats.wasted = stats.wasted + 1
                end
                table.remove(flights, i)
            end
        end
        -- each priest's own Antidote, then the priest himself
        for _, p in ipairs(priests) do
            local me = M.units[p.token]
            local feared = me.auras[1] and me.auras[1].cc
            for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == p.token) end
            ns:ScanAll()
            local target = ns.nextUnit
            if target ~= p.seen then p.seen, p.since = target, now end
            if target and not feared and now >= p.gcd and now - p.since >= REACT then
                p.gcd = now + GCD
                stats.casts = stats.casts + 1
                flights[#flights + 1] = { unit = target, land = now + LATENCY }
            end
        end
    end
    return stats
end

local function Mean(t) local s = 0 for _, v in ipairs(t) do s = s + v end return #t > 0 and s / #t or 0 end
local function Max(t) local m = 0 for _, v in ipairs(t) do if v > m then m = v end end return m end

io.write(string.format("%-8s %-7s %8s %8s %8s %8s %10s %10s %10s\n",
    "priests", "share", "debuffs", "casts", "wasted", "expired", "avg wait", "CC wait", "CC max"))
local VARIANTS = {
    { label = "off" },
    { label = "A", delay = 1.0, ccDelay = 1.0, preemptCC = false },
    { label = "B", delay = 1.0, ccDelay = 1.0, preemptCC = true },
    { label = "C", delay = 1.0, ccDelay = 0.5, preemptCC = true },
    { label = "D", delay = 1.0, ccDelay = 0.3, preemptCC = true },
}
local only = os.getenv("VARIANTS")
for _, rate in ipairs({ 0.6, 1.5, 3.0 }) do
    io.write(string.format("-- %.1f debuffs per second --\n", rate))
    for _, np in ipairs({ 2, 3, 4, 6 }) do
        local events = MakeFight(1234 + np, rate)
        for _, v in ipairs(VARIANTS) do
            if not only or only:find(v.label, 1, true) then
                if v.delay then
                    ns.SHARE_TUNING.delay, ns.SHARE_TUNING.ccDelay, ns.SHARE_TUNING.preemptCC = v.delay, v.ccDelay, v.preemptCC
                end
                local s = Run(np, v.label ~= "off", events)
                io.write(string.format("%-8d %-7s %8d %8d %7.0f%% %8d %9.2fs %9.2fs %9.2fs\n",
                    np, v.label, s.debuffs, s.casts,
                    100 * s.wasted / math.max(1, s.casts), s.expired, Mean(s.waits), Mean(s.ccWaits), Max(s.ccWaits)))
            end
        end
    end
end
if #M.errors > 0 then io.write("Lua errors:\n  ", table.concat(M.errors, "\n  "), "\n") end
