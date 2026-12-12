-- Strategy lab: which way of choosing "who do I cure next" keeps a 40-man raid
-- alive best, with several priests and no communication between them?
--
-- The world: 8 groups of 5, priests spread across groups, priests busy healing
-- about half of the time, range that is worse for other groups, a steady drizzle
-- of debuffs, regular debuffs on the tanks and waves of fear (crowd control)
-- on a dozen players. Every strategy plays exactly the same fights.
--
-- Score ("danger"): every second a debuff stays on someone costs its weight:
-- crowd control on a healer or a tank 10, on a dispeller 5, debuff on a tank 6,
-- on a healer 3, on a dispeller 2, crowd control on anyone else 2, anything else 1.
-- Lower is better.
--
-- Usage, from tests/: lua5.1 lab/sim_strategies.lua [addon dir]
package.path = "./?.lua;" .. package.path
local M = dofile("wowmock.lua")
local dir = arg[1] or "../Antidote"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end

------------------------------------------------------------------------
-- Raid composition
------------------------------------------------------------------------
local PRIEST_GROUPS = {
    [2] = { 1, 5 }, [3] = { 1, 4, 7 }, [4] = { 1, 3, 5, 7 },
    [6] = { 1, 2, 3, 5, 6, 7 }, [8] = { 1, 2, 3, 4, 5, 6, 7, 8 },
}
local PRIEST_NAMES = { "Aube", "Brume", "Cendre", "Dune", "Ether", "Flamme", "Givre", "Halo" }

local function BuildRaid(nPriests)
    local units, n = {}, 0
    local function add(name, class, role, group, extra)
        n = n + 1
        local u = { name = name, class = class, role = role, group = group, friendly = true, auras = {}, inRange = true }
        for k, v in pairs(extra or {}) do u[k] = v end
        units["raid" .. n] = u
    end
    local hasPriest, p = {}, 0
    for _, g in ipairs(PRIEST_GROUPS[nPriests]) do hasPriest[g] = true end
    local other = { "DRUID", "PALADIN" }
    local dpsClasses = { "ROGUE", "WARRIOR", "MAGE", "WARLOCK", "HUNTER" }
    local d = 0
    for g = 1, 8 do
        local slots = 5
        if hasPriest[g] then
            p = p + 1
            add(PRIEST_NAMES[p], "PRIEST", "HEALER", g)
        else
            add("Soin" .. g, other[g % 2 + 1], "HEALER", g)
        end
        slots = slots - 1
        if g == 1 then
            add("Roc", "WARRIOR", "TANK", g, { mt = true })
            add("Mur", "WARRIOR", "TANK", g)
            slots = slots - 2
        elseif g == 2 then
            add("Bastion", "WARRIOR", "TANK", g)
            slots = slots - 1
        elseif g % 2 == 0 then
            add("Soin" .. g .. "b", other[(g + 1) % 2 + 1], "HEALER", g)
            slots = slots - 1
        end
        for _ = 1, slots do
            d = d + 1
            local class = dpsClasses[(d - 1) % #dpsClasses + 1]
            add("Dps" .. d, class, "DAMAGER", g)
        end
    end
    return units, n
end

------------------------------------------------------------------------
-- Boot the addon once (only its roster and priority order are used here)
------------------------------------------------------------------------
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

------------------------------------------------------------------------
-- Strategies. Each one answers, for one priest: who do I cure now?
-- W = world view shared by everybody (what any Antidote can know)
------------------------------------------------------------------------
local TANK_X = tonumber(os.getenv("TANKX") or "1") -- sensitivity: how much worse a tank debuff is
local function Weight(info, cc)
    local t = info.tier
    if cc then
        if t == "TANK" then return 10 * TANK_X end
        if t == "HEALER" or t == "TANK" then return 10 end
        if t == "DECURSER" then return 5 end
        return 2
    end
    if t == "TANK" then return 6 * TANK_X end
    if t == "HEALER" then return 3 end
    if t == "DECURSER" then return 2 end
    return 1
end
local function Urgent(info, cc)
    return (cc and (info.tier == "HEALER" or info.tier == "DECURSER" or info.tier == "TANK")) or info.tier == "TANK"
end

local DELAY, CC_DELAY = 1.0, 0.5

-- importance order, the same on every screen
local function Ordered(W)
    local t = {}
    for _, info in ipairs(ns.roster) do
        if W.curable[info.unit] then t[#t + 1] = info end
    end
    table.sort(t, function(a, b) return ns:Compare(a, W.cc[a.unit] or false, b, W.cc[b.unit] or false, true) end)
    return t
end

-- dispellers able to act, sorted by name
local function Dispellers(W)
    local d = {}
    for _, info in ipairs(ns.roster) do
        if info.class == "PRIEST" and not W.cc[info.unit] then d[#d + 1] = info end
    end
    table.sort(d, function(a, b) return a.key < b.key end)
    return d
end

-- owner[unit] = dispeller info, or a set { [info] = true } for several owners
local function Owns(o, me)
    if o == nil then return false end
    if o == me then return true end
    return type(o) == "table" and o.unit == nil and o[me] == true
end

local function PickWithOwners(W, me, targets, owner, now, delay, ccDelay)
    delay, ccDelay = delay or DELAY, ccDelay or CC_DELAY
    for _, t in ipairs(targets) do
        if W.reach(me, t) then
            if Owns(owner[t.unit], me) then return t end
            if W.cc[t.unit] and now >= W.since[t.unit] + ccDelay then return t end
        end
    end
    for _, t in ipairs(targets) do
        if W.reach(me, t) then
            local due = W.since[t.unit] + (W.cc[t.unit] and ccDelay or delay)
            if not owner[t.unit] or now >= due then return t end
        end
    end
end

-- dynamic assignment in importance order; groupPref: prefer a dispeller of the target's group
local function DynamicOwners(W, targets, dispellers, groupPref, filter, urgentOwners, spare)
    local owner, used = {}, {}
    for _, d in ipairs(dispellers) do
        if W.curable[d.unit] then owner[d.unit] = d; used[d] = true end
    end
    local function Take(t)
        local pick
        if groupPref then
            for _, d in ipairs(dispellers) do
                if not used[d] and d.group == t.group then pick = d break end
            end
        end
        if not pick then
            for _, d in ipairs(dispellers) do
                if not used[d] then pick = d break end
            end
        end
        if pick then used[pick] = true end
        return pick
    end
    for _, t in ipairs(targets) do
        if not owner[t.unit] and (not filter or filter(t)) then
            local want = (urgentOwners and Urgent(t, W.cc[t.unit])) and urgentOwners or 1
            if spare then want = 1 end
            if want == 1 then
                owner[t.unit] = Take(t)
            else
                local set = {}
                for _ = 1, want do
                    local d = Take(t)
                    if d then set[d] = true end
                end
                if next(set) then owner[t.unit] = set end
            end
        end
    end
    -- spare dispellers (more dispellers than players to cure) become second
    -- owners of the urgent players, in importance order, instead of idling
    if spare then
        for _, t in ipairs(targets) do
            local o = owner[t.unit]
            if Urgent(t, W.cc[t.unit]) and o and o.unit then
                local extra = Take(t)
                if not extra then break end
                owner[t.unit] = { [o] = true, [extra] = true }
            end
        end
    end
    return owner, used
end

-- static ownership from the roster: your group, plus groups without a dispeller
local function StaticOwners(W, dispellers)
    local byGroup = {}
    for _, d in ipairs(dispellers) do
        byGroup[d.group] = byGroup[d.group] or {}
        table.insert(byGroup[d.group], d)
    end
    local foster, k = {}, 0
    for g = 1, 8 do
        if not byGroup[g] and #dispellers > 0 then
            k = k + 1
            foster[g] = dispellers[(k - 1) % #dispellers + 1]
        end
    end
    local owner = {}
    local count = {}
    local members = {}
    for _, info in ipairs(ns.roster) do
        members[info.group] = members[info.group] or {}
        table.insert(members[info.group], info)
    end
    for g, list in pairs(members) do
        table.sort(list, function(a, b) return a.key < b.key end)
        local ds = byGroup[g]
        local i = 0
        for _, info in ipairs(list) do
            if info.class == "PRIEST" and not W.cc[info.unit] then
                owner[info.unit] = info -- yourself
            elseif ds then
                i = i + 1
                owner[info.unit] = ds[(i - 1) % #ds + 1]
            else
                owner[info.unit] = foster[g]
            end
        end
    end
    return owner
end

local STRATEGIES = {}

-- "off": everybody takes the first player of the importance order (the Decursive way)
STRATEGIES.off = function(W, me, now)
    for _, t in ipairs(W.targets) do
        if W.reach(me, t) then return t end
    end
end

-- "guild": the usual guild habit, done by each priest on his own: myself, then my
-- group (healers, dispellers, others), then the other groups (same order)
STRATEGIES.guild = function(W, me, now)
    if W.curable[me.unit] then return me end
    for pass = 1, 2 do
        for _, t in ipairs(W.targets) do
            local mine = (t.group == me.group)
            if ((pass == 1) == mine) and W.reach(me, t) then return t end
        end
    end
end

-- "rr": beta6 - dynamic assignment in importance order, backups after a delay
STRATEGIES.rr = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersRR, now)
end

-- "rr+group": same, but each player preferably goes to a priest of his group
STRATEGIES.rrgroup = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersRRG, now)
end

-- "rrfast": rr with shorter backup delays (0.5 s, 0.25 s for crowd control)
STRATEGIES.rrfast = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersRRG, now, 0.5, 0.25)
end

-- "rr2": urgent players get two owners at once (if one is busy healing, the
-- other acts), the rest one owner, group preference
STRATEGIES.rr2 = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersRR2, now)
end

-- "rrspare": rrgroup, and spare dispellers double up on urgent players
STRATEGIES.rrspare = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersSpare, now)
end

-- "decursive": Decursive's default order, as its author describes it: yourself,
-- then your group, then the groups after yours, then the groups before (each
-- player has a different order, so collisions are rarer). No category order.
local function DecursiveOrder(W, me)
    local list = {}
    for _, info in ipairs(ns.roster) do
        if W.curable[info.unit] then list[#list + 1] = info end
    end
    local function key(info)
        if info == me then return -1 end
        local d = (info.group - me.group) % 8 -- 0 = my group, 1 = next group...
        return d * 100 + tonumber(info.unit:match("%d+"))
    end
    table.sort(list, function(a, b) return key(a) < key(b) end)
    return list
end
STRATEGIES.decursive = function(W, me, now)
    for _, t in ipairs(DecursiveOrder(W, me)) do
        if W.reach(me, t) then return t end
    end
end
-- "decuprio": the same with the usual guild priority list (tanks, then healers)
STRATEGIES.decuprio = function(W, me, now)
    for _, tier in ipairs({ "TANK", "HEALER" }) do
        for _, t in ipairs(DecursiveOrder(W, me)) do
            if t.tier == tier and W.reach(me, t) then return t end
        end
    end
    return STRATEGIES.decursive(W, me, now)
end

-- "tank2" / "tank3": beta7, plus guards: every tank always has 2 owners
-- (tank3: the main tank 3), even when nobody is spare
STRATEGIES.tank2 = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersTank2, now)
end
STRATEGIES.tank3 = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersTank3, now)
end
-- "mtguard": the main tank (raid-lead mark) always has 2 owners when there are
-- at least 4 dispellers; other tanks as usual (spare doubling)
STRATEGIES.mtguard = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersMT, now)
end

-- "real": the addon's own code (Scanner.lua ChooseNext), fed with this world
STRATEGIES.real = function(W, me, now)
    for _, info in ipairs(ns.roster) do
        local u = info.unit
        info.isPlayer = (info == me)
        local st = ns.state[u] or {}
        ns.state[u] = st
        st.exists, st.dead, st.offline = true, false, false
        st.curable = W.curable[u] or false
        st.cc = W.cc[u] or false
        st.inRange = W.reach(me, info)
        ns.curableSince[u] = W.since[u] and (W.start + W.since[u]) or nil
    end
    ns.db.share = true
    return ns.ChooseNext()
end

-- "urgall": urgent players are for everyone (no sharing), the rest is shared
STRATEGIES.urgall = function(W, me, now)
    for _, t in ipairs(W.targets) do
        if Urgent(t, W.cc[t.unit]) and W.reach(me, t) then return t end
    end
    return PickWithOwners(W, me, W.targets, W.ownersRRG, now)
end

-- "partition": owners fixed by the roster (your group + groups without a priest)
STRATEGIES.partition = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersStatic, now)
end

-- "hybrid": urgent players (crowd control on healers, dispellers, tanks; tanks)
-- assigned dynamically with group preference, the rest by fixed group ownership
STRATEGIES.hybrid = function(W, me, now)
    return PickWithOwners(W, me, W.targets, W.ownersHybrid, now)
end

------------------------------------------------------------------------
-- The fight
------------------------------------------------------------------------
local DT, DURATION = 0.1, 240
local GCD, LATENCY = 1.5, 0.15

local function MakeFight(seed, scenario)
    math.randomseed(seed)
    local ev = {}
    local t = 0
    while t < DURATION do -- drizzle
        t = t + (-math.log(1 - math.random()) / scenario.rate)
        ev[#ev + 1] = { t = t, kind = "one", r = math.random(), cc = math.random() < 0.1 }
    end
    for w = scenario.waveEvery, DURATION, scenario.waveEvery do -- fear waves
        local picks = {}
        for i = 1, scenario.waveSize do picks[i] = math.random() end
        ev[#ev + 1] = { t = w, kind = "wave", picks = picks }
    end
    for w = 5, DURATION, scenario.tankEvery do -- tank debuffs
        ev[#ev + 1] = { t = w + math.random() * 2, kind = "tank", r = math.random() }
    end
    table.sort(ev, function(a, b) return a.t < b.t end)
    -- per-priest behaviour (reaction time, healing habits) and range noise
    local rng = {}
    for i = 1, 20000 do rng[i] = math.random() end
    return ev, rng
end

local function Run(strategy, nPriests, events, rng, decursive, aware)
    local units, n = BuildRaid(nPriests)
    M.units = units
    M.units.player = M.units.raid1
    M.time = 1000 -- every run starts at the same clock: results do not depend on run order
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.3)
    local infoOf = {}
    for _, info in ipairs(ns.roster) do
        info.group = M.units[info.unit].group
        infoOf[info.unit] = info
    end
    local ri = 0
    local function R() ri = ri % #rng + 1 return rng[ri] end

    local priests = {}
    local others = {} -- priests playing with Decursive (unit -> true)
    local k = 0
    for _, info in ipairs(ns.roster) do
        if info.class == "PRIEST" then
            k = k + 1
            local deco = decursive and k % 2 == 0 and k / 2 <= decursive -- every other priest
            if deco then others[info.unit] = true end
            priests[#priests + 1] = { info = info, gcd = 0, busy = 0, seen = nil, since = 0,
                react = 0.2 + 0.25 * R(), deco = deco }
        end
    end
    local W = { curable = {}, cc = {}, since = {} }
    ns.playerClass = "PRIEST"
    local outOfRange = {} -- [priestUnit][targetUnit] = true
    local function Resample()
        for _, p in ipairs(priests) do
            local t = {}
            for _, info in ipairs(ns.roster) do
                local pOut = (info.group == p.info.group) and 0.03 or 0.15
                if info.unit ~= p.info.unit and R() < pOut then t[info.unit] = true end
            end
            outOfRange[p.info.unit] = t
        end
    end
    Resample()
    W.reach = function(me, t) return not outOfRange[me.unit][t.unit] end

    local afflict = {}  -- unit -> { t, ends, weight, cc }
    local flights = {}
    local stats = { danger = 0, wasted = 0, casts = 0, expired = 0, ccHealerWaits = {}, tankWaits = {} }
    local function Close(unit, now, cured)
        local a = afflict[unit]
        stats.danger = stats.danger + a.weight * (now - a.t)
        if a.ccHealer then table.insert(stats.ccHealerWaits, now - a.t) end
        if a.tank then table.insert(stats.tankWaits, now - a.t) end
        if not cured then stats.expired = stats.expired + 1 end
        afflict[unit] = nil
        W.curable[unit], W.cc[unit], W.since[unit] = nil, nil, nil
    end
    local function Apply(unit, now, cc, duration)
        if afflict[unit] then return end
        local info = infoOf[unit]
        afflict[unit] = { t = now, ends = now + duration, weight = Weight(info, cc), cc = cc,
            ccHealer = cc and info.tier == "HEALER", tank = (not cc) and info.tier == "TANK" }
        W.curable[unit], W.cc[unit], W.since[unit] = true, cc or nil, now
    end
    local allUnits = {}
    for i = 1, n do allUnits[i] = "raid" .. i end

    local start = M.time
    W.start = start
    local e = 1
    local nextResample = 4
    while true do
        local now = M.time - start
        if now >= DURATION then break end
        M.time = M.time + DT
        now = M.time - start
        if now >= nextResample then Resample() nextResample = now + 4 end
        while events[e] and events[e].t <= now do
            local ev = events[e]
            if ev.kind == "one" then
                Apply(allUnits[math.floor(ev.r * n) + 1], now, ev.cc, ev.cc and 8 or 20)
            elseif ev.kind == "tank" then
                Apply(ev.r < 0.6 and "raid2" or "raid3", now, false, 20) -- main tank more often
            else
                for _, r in ipairs(ev.picks) do Apply(allUnits[math.floor(r * n) + 1], now, true, 8) end
            end
            e = e + 1
        end
        for unit, a in pairs(afflict) do
            if a.ends <= now then Close(unit, now, false) end
        end
        for i = #flights, 1, -1 do
            local f = flights[i]
            if f.land <= now then
                if afflict[f.unit] then Close(f.unit, now, true) else stats.wasted = stats.wasted + 1 end
                table.remove(flights, i)
            end
        end
        -- shared view for this tick
        W.targets = Ordered(W)
        local dispellers = Dispellers(W)
        if aware then -- Antidote knows who runs it: only they share the work
            local d = {}
            for _, x in ipairs(dispellers) do if not others[x.unit] then d[#d + 1] = x end end
            dispellers = d
        end
        W.ownersRR = DynamicOwners(W, W.targets, dispellers, false)
        W.ownersRRG = DynamicOwners(W, W.targets, dispellers, true)
        W.ownersRR2 = DynamicOwners(W, W.targets, dispellers, true, nil, 2)
        W.ownersSpare = DynamicOwners(W, W.targets, dispellers, true, nil, nil, true)
        for _, guards in ipairs({ { "ownersTank2", 2, 2 }, { "ownersTank3", 3, 2 },
            { "ownersMT", (#dispellers >= 4) and 2 or 1, 1 } }) do
            -- first the tanks get their guards, then the usual assignment for the rest
            local owner, used = {}, {}
            for _, d in ipairs(dispellers) do
                if W.curable[d.unit] then owner[d.unit] = d; used[d] = true end
            end
            local function Take(t)
                for _, d in ipairs(dispellers) do
                    if not used[d] and d.group == t.group then used[d] = true return d end
                end
                for _, d in ipairs(dispellers) do
                    if not used[d] then used[d] = true return d end
                end
            end
            for _, t in ipairs(W.targets) do
                if t.tier == "TANK" and not owner[t.unit] then
                    local set = {}
                    local want = (M.units[t.unit].mt and guards[2]) or guards[3]
                    for _ = 1, want do
                        local d = Take(t)
                        if d then set[d] = true end
                    end
                    if next(set) then owner[t.unit] = set end
                end
            end
            for _, t in ipairs(W.targets) do
                if not owner[t.unit] then
                    local d = Take(t)
                    if not d then break end
                    owner[t.unit] = d
                end
            end
            for _, t in ipairs(W.targets) do -- spare: double up on the other urgent players
                local o = owner[t.unit]
                if o and o.unit and Urgent(t, W.cc[t.unit]) then
                    local d = Take(t)
                    if not d then break end
                    owner[t.unit] = { [o] = true, [d] = true }
                end
            end
            W[guards[1]] = owner
        end
        W.ownersStatic = StaticOwners(W, dispellers)
        do
            local urgentOwners, used = DynamicOwners(W, W.targets, dispellers, true, function(t) return Urgent(t, W.cc[t.unit]) end)
            local static = W.ownersStatic
            local h = {}
            for u, d in pairs(static) do h[u] = d end
            for u, d in pairs(urgentOwners) do h[u] = d end
            W.ownersHybrid = h
        end
        for _, p in ipairs(priests) do
            local me = p.info
            if not W.cc[me.unit] then
                local target = (p.deco and STRATEGIES.off or strategy)(W, me, now)
                if target ~= p.seen then p.seen, p.since = target, now end
                if now >= p.busy and now >= p.gcd then
                    if target and now - p.since >= p.react then
                        p.gcd = now + GCD
                        stats.casts = stats.casts + 1
                        flights[#flights + 1] = { unit = target.unit, land = now + LATENCY }
                    elseif not target and R() < 0.5 * DT then
                        p.busy = now + 1.5 + 1.5 * R() -- a heal
                    end
                end
            end
        end
    end
    for unit in pairs(afflict) do Close(unit, M.time - start, false) end
    return stats
end

local function Mean(t) local s = 0 for _, v in ipairs(t) do s = s + v end return #t > 0 and s / #t or 0 end
local function P95(t)
    if #t == 0 then return 0 end
    local c = {}
    for i, v in ipairs(t) do c[i] = v end
    table.sort(c)
    return c[math.max(1, math.floor(#c * 0.95))]
end

local SCENARIOS = {
    { name = "calm", rate = 0.25, waveEvery = 45, waveSize = 8, tankEvery = 15 },
    { name = "hard", rate = 0.7, waveEvery = 25, waveSize = 14, tankEvery = 8 },
}
local ORDER = { "off", "decursive", "decuprio", "guild", "rr", "rrgroup", "rrfast", "rr2", "rrspare", "real", "tank2", "tank3", "mtguard", "urgall", "partition", "hybrid" }
-- a wasted dispel is a global cooldown not spent healing: count it like a healer
-- unable to act for 1.5 s at half the weight of crowd control (7.5 points)
local WASTE_COST = 7.5
local only = os.getenv("ONLY")
local SEEDS = tonumber(os.getenv("SEEDS") or "3")
local PRIESTS = { 3, 4, 6 }

io.write(string.format("%-6s %-3s %-10s %8s %8s %8s %8s %9s %9s %8s\n",
    "fight", "pr", "strategy", "total", "danger", "wasted", "expired", "CCheal", "CCh p95", "tank"))
for _, sc in ipairs(SCENARIOS) do
    for _, np in ipairs(PRIESTS) do
        local fights = {}
        for s = 1, SEEDS do
            local ev, rng = MakeFight(1000 * s + np, sc)
            fights[s] = { ev = ev, rng = rng }
        end
        local base
        for _, name in ipairs(ORDER) do
            if not only or only:find(name, 1, true) then
                local acc = { danger = 0, wasted = 0, casts = 0, expired = 0, cch = {}, tank = {} }
                for s = 1, SEEDS do
                    local st = Run(STRATEGIES[name], np, fights[s].ev, fights[s].rng)
                    acc.danger = acc.danger + st.danger / SEEDS
                    acc.wasted = acc.wasted + st.wasted
                    acc.casts = acc.casts + st.casts
                    acc.expired = acc.expired + st.expired / SEEDS
                    for _, v in ipairs(st.ccHealerWaits) do acc.cch[#acc.cch + 1] = v end
                    for _, v in ipairs(st.tankWaits) do acc.tank[#acc.tank + 1] = v end
                end
                local total = acc.danger + WASTE_COST * acc.wasted / SEEDS
                base = base or total
                io.write(string.format("%-6s %-3d %-10s %7.0f%s %8.0f %7.0f%% %8.1f %8.2fs %8.2fs %7.2fs\n",
                    sc.name, np, name, total, (name == "off") and " " or (total < base and "-" or "+"), acc.danger,
                    100 * acc.wasted / math.max(1, acc.casts), acc.expired,
                    Mean(acc.cch), P95(acc.cch), Mean(acc.tank)))
            end
        end
    end
end
if #M.errors > 0 then io.write("Lua errors:\n  ", table.concat(M.errors, "\n  "), "\n") end

------------------------------------------------------------------------
-- Mixed raids: half of the priests play with Decursive (they rush the top
-- player). Does it help Antidote to know who runs Antidote (out-of-combat
-- discovery over the addon channel)?
------------------------------------------------------------------------
if os.getenv("MIXED") then
    local strat = os.getenv("MIXED")
    io.write("\nMixed raids (half of the priests with Decursive), Antidote strategy: " .. strat .. "\n")
    io.write(string.format("%-6s %-3s %-22s %8s %8s %8s %9s %8s\n", "fight", "pr", "Antidote users", "total", "danger", "wasted", "CCheal", "tank"))
    for _, sc in ipairs(SCENARIOS) do
        for _, np in ipairs({ 4, 6 }) do
            local fights = {}
            for s = 1, SEEDS do
                local ev, rng = MakeFight(1000 * s + np, sc)
                fights[s] = { ev = ev, rng = rng }
            end
            for _, mode in ipairs({ { "all Decursive", "off", nil, false },
                { "half, unaware", strat, np / 2, false }, { "half, aware", strat, np / 2, true },
                { "all Antidote", strat, nil, false } }) do
                local acc = { danger = 0, wasted = 0, casts = 0, cch = {}, tank = {} }
                for s = 1, SEEDS do
                    local st = Run(STRATEGIES[mode[2]], np, fights[s].ev, fights[s].rng, mode[3], mode[4])
                    acc.danger = acc.danger + st.danger / SEEDS
                    acc.wasted = acc.wasted + st.wasted
                    acc.casts = acc.casts + st.casts
                    for _, v in ipairs(st.ccHealerWaits) do acc.cch[#acc.cch + 1] = v end
                    for _, v in ipairs(st.tankWaits) do acc.tank[#acc.tank + 1] = v end
                end
                io.write(string.format("%-6s %-3d %-22s %8.0f %8.0f %7.0f%% %8.2fs %7.2fs\n", sc.name, np, mode[1],
                    acc.danger + WASTE_COST * acc.wasted / SEEDS, acc.danger, 100 * acc.wasted / math.max(1, acc.casts),
                    Mean(acc.cch), Mean(acc.tank)))
            end
        end
    end
end
