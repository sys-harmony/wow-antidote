-- Antidote - Share: who cures whom when several Antidotes of a class play together

local ADDON, ns = ...
local issecret = ns.issecret

local EMPTY = {}
local GetBySpellID = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID

------------------------------------------------------------------------
-- Sharing the work (no double dispels)
------------------------------------------------------------------------
-- Every same-class Antidote computes the same assignment from the same data, with
-- no messages:
--   1. a dispeller with a debuff they can cure takes themselves (not if crowd-controlled);
--   2. the others take the remaining players in priority order, one each,
--      preferably from the player's raid group;
--   3. spare dispellers double up on urgent players (tanks, crowd-controlled
--      healers and dispellers);
--   4. the rest back up: a player still afflicted after delay (ccDelay for crowd
--      control) is anyone's.
-- Strategy chosen with tests/lab/sim_strategies.lua, values with tests/lab/sim_share.lua.
local SHARE = { delay = 1.0, ccDelay = 0.5, preemptCC = true }
ns.SHARE_TUNING = SHARE
local share = { rank = nil, count = 0, waitUntil = nil }
ns.share = share

-- Not known to be out of range.
local function InRange(info)
    return ns.state[info.unit].inRange ~= false
end

-- Tanks, and crowd-controlled healers or dispellers.
local function Urgent(info, cc)
    local t = info.tier
    return t == "TANK" or (cc and (t == "HEALER" or t == "DECURSER")) or false
end

-- Tables reused by every choice: choosing allocates nothing.
local dispellerList, targetList, used = {}, {}, {}
local ownerOf, secondOf = {}, {} -- read by the tooltip: who takes whom

local function ByKey(a, b) return a.key < b.key end

-- Same-class players who can act, sorted by name.
local function Dispellers()
    local list = dispellerList
    wipe(list)
    for _, info in ipairs(ns.roster) do
        if not info.isPet and info.key and info.class == ns.playerClass then
            local s = ns.state[info.unit]
            -- a crowd-controlled dispeller cannot act: the others cover
            if s and s.exists and not s.dead and not s.offline and not s.cc then list[#list + 1] = info end
        end
    end
    table.sort(list, ByKey)
    return list
end

local sortSharing = false
-- Priority order (sharing: "myself first" is ignored, so every screen agrees).
local function ByPriority(a, b)
    return ns:Compare(a, ns.state[a.unit].cc, b, ns.state[b.unit].cc, sortSharing)
end

-- A free dispeller for this player, from their group first.
local function Take(t, dispellers)
    for _, d in ipairs(dispellers) do
        if not used[d] and d.group == t.group then used[d] = true return d end
    end
    for _, d in ipairs(dispellers) do
        if not used[d] then used[d] = true return d end
    end
end

-- When a player owned by someone else may be backed up.
local function Due(t, now)
    local since = ns.curableSince[t.unit] or now
    return since + (ns.state[t.unit].cc and SHARE.ccDelay or SHARE.delay)
end

-- Line of sight: a player an Antidote cast just failed on for that reason is
-- passed over for LOS_SKIP seconds (unless nobody else is left), so the key and
-- the button move on.
local LOS_WINDOW = 1.0 -- seconds between the click and the game's error
local LOS_SKIP = 3.0 -- seconds the player is passed over
local losUntil = {} -- unit -> time
local losNow = nil -- time of this choice while someone is passed over

-- In range and not passed over for line of sight.
local function Reachable(t)
    if not InRange(t) then return false end
    if losNow then
        local u = losUntil[t.unit]
        if u and u > losNow then return false end
    end
    return true
end

-- Abolish: once your Abolish Disease / Abolish Poison lands on a player (cast
-- by an Antidote square, button or key), they are passed over for ABOLISH_WAIT
-- seconds: the spell removes one more debuff every 3 seconds, so two of its
-- ticks are covered, plus a second of margin. Out of combat the buff is
-- readable: if it is gone (dispelled by an enemy), they are offered again at once;
-- so are they if their readable debuff is of a type Abolish does not remove.
local ABOLISH_WAIT = 7
local ABOLISH_KEYS = { ABOLISH_DISEASE = true, ABOLISH_POISON = true }
local abolishUntil = {} -- unit -> { t = end time, id = spell ID, types = set }
ns.abolishUntil = abolishUntil -- for the tests

-- Seconds of Abolish left on a unit (nil: not passed over).
function ns:AbolishLeft(unit, now)
    local a = abolishUntil[unit]
    if not a then return nil end
    now = now or GetTime()
    if a.t <= now or not ns.db or ns.db.abolishWait == false then
        abolishUntil[unit] = nil
        return nil
    end
    local s = ns.state[unit]
    if not s or s.charmed or s.dead then return nil end
    if s.dispelName and not a.types[s.dispelName] then return nil end
    if not InCombatLockdown() and not s.hidden and GetBySpellID then
        local ok, aura = pcall(GetBySpellID, unit, a.id)
        if ok and aura == nil then -- the buff is gone: Abolish was lost or done
            abolishUntil[unit] = nil
            return nil
        end
    end
    return a.t - now, a
end

-- Sharing pick: my own player first, then back the others up. reach = Reachable,
-- or InRange for a second try when everyone is out of sight.
local function SharePick(targets, owner, second, me, now, reach)
    -- mine first, unless a crowd-controlled player has waited too long
    for _, t in ipairs(targets) do
        if reach(t) then
            if owner[t.unit] == me or second[t.unit] == me then return t end
            if SHARE.preemptCC and ns.state[t.unit].cc and now >= Due(t, now) then return t end
        end
    end
    -- nothing of mine: back the others up
    for _, t in ipairs(targets) do
        if reach(t) then
            local due = Due(t, now)
            if not owner[t.unit] or now >= due then return t end
            if not share.waitUntil or due < share.waitUntil then share.waitUntil = due end
        end
    end
    return nil
end

-- Yours to pick: not covered (Cover.lua) and reachable, or in range.
local function MineReachable(t) return not ns.state[t.unit].coveredBy and Reachable(t) end
local function MineInRange(t) return not ns.state[t.unit].coveredBy and InRange(t) end

-- The next unit to cure for you, or nil.
local function ChooseNext()
    share.rank, share.count, share.waitUntil = nil, 0, nil
    losNow = nil
    if next(losUntil) then
        local now = GetTime()
        for u, t in pairs(losUntil) do
            if t <= now then losUntil[u] = nil end
        end
        if next(losUntil) then losNow = now end
    end
    share.owner, share.second = nil, nil
    local dispellers = ns.cfg.share and Dispellers() or EMPTY
    local me
    for i, d in ipairs(dispellers) do
        if d.isPlayer then me, share.rank = d, i end
    end
    share.count = #dispellers
    local sharing = #dispellers > 1 and me ~= nil

    -- Every curable player in priority order, reachable or not (others may reach them).
    local targets = targetList
    wipe(targets)
    for _, info in ipairs(ns.roster) do
        local s = ns.state[info.unit]
        if s and s.curable and not ns:IsSkipped(info) and not (next(abolishUntil) and ns:AbolishLeft(info.unit)) then
            targets[#targets + 1] = info
        end
    end
    sortSharing = sharing
    table.sort(targets, ByPriority)
    if not sharing then
        for _, t in ipairs(targets) do
            if MineReachable(t) then return t end
        end
        if losNow then
            for _, t in ipairs(targets) do
                if MineInRange(t) then return t end
            end
        end
        return nil
    end

    local owner, second = ownerOf, secondOf
    wipe(owner)
    wipe(second)
    wipe(used)
    for _, d in ipairs(dispellers) do
        local s = ns.state[d.unit]
        if s.curable and not s.cc and not ns:IsSkipped(d) then
            owner[d.unit], used[d] = d, true
        end
    end
    for _, t in ipairs(targets) do
        if not owner[t.unit] then
            local d = Take(t, dispellers)
            if not d then break end
            owner[t.unit] = d
        end
    end
    for _, t in ipairs(targets) do
        if owner[t.unit] and Urgent(t, ns.state[t.unit].cc) then
            local d = Take(t, dispellers)
            if not d then break end
            second[t.unit] = d
        end
    end

    share.owner, share.second = owner, second -- the tooltip says who takes whom

    local now = GetTime()
    -- the split above uses the whole list; what you pick skips covered players
    local t = SharePick(targets, owner, second, me, now, MineReachable)
    if not t and losNow then t = SharePick(targets, owner, second, me, now, MineInRange) end
    return t
end

ns.ChooseNext = ChooseNext -- for tests/lab/sim_strategies.lua
-- Last player an Antidote button cast on (square, Quick dispel button, key).
local lastCastUnit, lastCastTime = nil, 0
local heldError, heldAt = nil, nil -- a red error no press explains yet
local OnUIError
-- An Antidote button cast on unit. The game refuses some casts at once, before
-- PostClick tells us about the press: that error is answered now.
function ns:NoteCast(unit)
    if not issecret(unit) and type(unit) == "string" and ns.unitInfo[unit] then
        lastCastUnit, lastCastTime = unit, GetTime()
        if heldError and heldAt == lastCastTime then OnUIError(nil, nil, heldError) end
        heldError = nil
    end
end

-- The game's red error right after an Antidote cast: debug mode tells why the
-- click was refused (once per click); "Target not in line of sight" passes the
-- player over.
local reportedCast = nil
function OnUIError(_, _, message)
    if issecret(message) or type(message) ~= "string" then return end
    local now = GetTime()
    if not lastCastUnit or now - lastCastTime > LOS_WINDOW then
        heldError, heldAt = message, now
        return
    end
    if ns.db and ns.db.debug and reportedCast ~= lastCastTime then
        reportedCast = lastCastTime
        local info = ns.unitInfo[lastCastUnit]
        ns.Print(ns.L.DEBUG_REFUSED, info and info.name or lastCastUnit, message)
    end
    if message ~= SPELL_FAILED_LINE_OF_SIGHT then return end
    losUntil[lastCastUnit] = now + LOS_SKIP
    lastCastUnit = nil
    ns:Rechoose() -- choose again next tick, nothing to read
end
ns.OnUIError = OnUIError -- registered by Scanner.lua
ns.losUntil = losUntil -- for the tests

-- Your own successful cast: an Abolish on the player an Antidote button just
-- cast on starts their wait.
local ABOLISH_CAST_WINDOW = 1.5 -- seconds between the click and the success
-- In debug mode, any other dispel: a moment later, says if the player still has
-- something you cure (Debug.lua).
local STILL_DELAY = 0.8 -- seconds: the game removes the aura, Antidote reads it again
function ns.OnOwnCast(spellID)
    if not lastCastUnit or not ns.db then return end
    local now = GetTime()
    if now - lastCastTime > ABOLISH_CAST_WINDOW then return end
    for _, r in ipairs(ns.spells and ns.spells.list or EMPTY) do
        if r.id == spellID and not ABOLISH_KEYS[r.key] and ns.db.debug and ns.DebugStillThere then
            local unit, name, who = lastCastUnit, r.name, ns.unitInfo[lastCastUnit]
            C_Timer.After(STILL_DELAY, function()
                if ns.unitInfo[unit] == who then ns:DebugStillThere(unit, name) end -- not another target
            end)
            return
        end
        if ABOLISH_KEYS[r.key] and r.id == spellID and ns.db.abolishWait ~= false then
            local unit = lastCastUnit
            abolishUntil[unit] = { t = now + ABOLISH_WAIT, id = r.id, types = r.types }
            lastCastUnit = nil
            ns:Rechoose()
            C_Timer.After(ABOLISH_WAIT + 0.05, function() ns:Rechoose() end)
            if ns.RefreshSquareTip then ns:RefreshSquareTip() end
            return
        end
    end
end
