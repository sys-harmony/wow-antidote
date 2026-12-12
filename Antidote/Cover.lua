-- Antidote - Cover: covered groups: players another dispeller covers are dimmed
-- Covered groups (raid rule, off by default; /anti cover, shared by /anti master).
-- A raid group is covered for a debuff type when it holds another dispeller who
-- cures that type (your class or another): its players are not yours for that
-- type. Covered for every type you cure, a player's square is dimmed.
-- Rules:
--  - dispellers: the classes of Spells.lua, not their pet spells (warlocks: the
--    felhunter may not be out); alive, connected, not mind-controlled, and
--    REVIVE seconds after a resurrection;
--  - your own group is never covered for you;
--  - sharing (Scanner.lua) still splits the whole list, covered or not, so every
--    screen of your class agrees; coverage only changes what you see and pick;
--  - whatever the game hides (group, death, connection) counts as not covered;
--  - uncovering applies at once, covering after SETTLE seconds without change
--    (a leader moving players around), so squares do not flicker;
--  - out of combat a covered debuff still there after DELAY seconds (CC_DELAY
--    for crowd control) is yours again (Scanner.lua): it catches dispellers who
--    do not dispel. In combat the game hides debuffs: no such safety net.

local ADDON, ns = ...

local TUNING = { revive = 10, settle = 1.0, delay = 3.0, ccDelay = 1.5 }
ns.COVER_TUNING = TUNING

local committed = {} -- group -> { [type] = { name, group } }: what is applied
local since = {} -- "group:type" -> when the candidate cover first appeared
local wasDead = {} -- player key -> true while dead
local revivedAt = {} -- player key -> time of the resurrection
local active = false -- option on, in a raid, and you can cure something
ns.coverUnknown = 0 -- players whose group or state the game hid (last update)

-- Types each class cures for others (pet spells left out).
local classTypes
local function ClassTypes()
    if classTypes then return classTypes end
    classTypes = {}
    for class, list in pairs(ns.SPELL_DATA or {}) do
        local t
        for _, spell in ipairs(list) do
            if not spell.pet then
                t = t or {}
                for ty in pairs(spell.types) do t[ty] = true end
            end
        end
        classTypes[class] = t
    end
    return classTypes
end

-- A boolean unit answer and whether the game gave it.
local function Read(fn, unit)
    if not fn then return nil, false end
    local ok, v = pcall(fn, unit)
    if not ok or ns.issecret(v) then return nil, false end
    return v and true or false, true
end

local function Attackable(unit) return UnitCanAttack("player", unit) end

-- Mind-controlled, or unknown (true: does not cover).
local function MaybeCharmed(unit)
    local attackable, known = Read(UnitCanAttack and Attackable, unit)
    if not known then return true end
    return attackable
end

-- The option is on (it applies in a raid only: ns:CoverActive).
function ns:CoverOn()
    return (ns.cfg and ns.cfg.cover) and true or false
end

-- The option applies now.
function ns:CoverActive() return active end

-- Candidate coverage from the roster now: group -> { [type] = dispeller }.
local function Compute(now)
    local cand, blocked, unknown = {}, {}, 0
    local types = ClassTypes()
    local mine = ns.spells and ns.spells.best or {} -- only the types you cure matter
    for _, info in ipairs(ns.roster) do
        if not info.isPet then
            local u, key = info.unit, info.key or info.unit
            local dead, deadKnown = Read(UnitIsDeadOrGhost, u)
            -- resurrections (seen on each update, every full scan)
            if deadKnown and dead then
                wasDead[key], revivedAt[key] = true, nil
            elseif deadKnown and wasDead[key] then
                wasDead[key], revivedAt[key] = nil, now
            end
            if not info.groupKnown then
                unknown = unknown + 1
            elseif info.myGroup or info.isPlayer then
                blocked[info.group] = true
            else
                local cures = info.class and types[info.class]
                if cures then
                    local online, onlineKnown = Read(UnitIsConnected, u)
                    local recent = revivedAt[key] and now - revivedAt[key] < TUNING.revive
                    if not (deadKnown and onlineKnown) then
                        unknown = unknown + 1
                    elseif not dead and online and not recent and not MaybeCharmed(u) then
                        local g = cand[info.group]
                        if not g then g = {} cand[info.group] = g end
                        for ty in pairs(cures) do
                            if mine[ty] then g[ty] = g[ty] or { name = info.first or info.name or u, group = info.group } end
                        end
                        if not next(g) then cand[info.group] = nil end
                    end
                end
            end
        end
    end
    for g in pairs(blocked) do cand[g] = nil end
    return cand, unknown
end

-- Applies the candidate: uncover at once, cover after SETTLE seconds.
local function Commit(cand, now)
    local changed = false
    for g, list in pairs(committed) do
        for ty in pairs(list) do
            if not (cand[g] and cand[g][ty]) then
                list[ty], changed = nil, true
            end
        end
        if not next(list) then committed[g] = nil end
    end
    for k in pairs(since) do
        local g, ty = k:match("^(%d+):(%a+)$")
        g = tonumber(g)
        if not (cand[g] and cand[g][ty]) then since[k] = nil end
    end
    for g, list in pairs(cand) do
        for ty, d in pairs(list) do
            local have = committed[g] and committed[g][ty]
            if have then
                have.name = d.name -- the first one listed covers it now
            else
                local k = g .. ":" .. ty
                since[k] = since[k] or now
                if now - since[k] >= TUNING.settle then
                    committed[g] = committed[g] or {}
                    committed[g][ty], since[k], changed = d, nil, true
                end
            end
        end
    end
    return changed
end

-- Before each full scan (Scanner.lua). Free when the option is off.
function ns:UpdateCover()
    local was = active
    active = ns:CoverOn() and IsInRaid() and (ns.spells and ns.spells.best and next(ns.spells.best)) and true or false
    local changed
    if active then
        local now = GetTime()
        local cand, unknown = Compute(now)
        ns.coverUnknown = unknown
        if InCombatLockdown() then ns.coverUnknownFight = math.max(ns.coverUnknownFight or 0, unknown) end
        changed = Commit(cand, now)
    else
        changed = next(committed) ~= nil
        wipe(committed)
        wipe(since)
        wipe(wasDead)
        wipe(revivedAt)
    end
    if (changed or was ~= active) and ns.Engine then
        ns.Engine:SoundsChanged() -- registered again out of combat
    end
end

-- Who covers this player's debuffs of type ty, or nil.
function ns:CoverOf(info, ty)
    if not active or not info or not ty or not info.groupKnown then return nil end
    local g = committed[info.group]
    return g and g[ty] or nil
end

-- Covered for every type you cure: who covers them (the first type's), or nil.
function ns:FullyCovered(info)
    if not active or not info or not info.groupKnown or info.isPlayer then return nil end
    local g = committed[info.group]
    local best = ns.spells and ns.spells.best
    if not g or not best then return nil end
    local who
    for ty in pairs(best) do
        local d = g[ty]
        if not d then return nil end
        who = who or d
    end
    return who
end

-- The covered groups, for /anti status: { { group, name, types }, ... } in group
-- order; types lists the covered ones when not all of yours are (else nil).
function ns:CoverList()
    local list = {}
    local best = ns.spells and ns.spells.best or {}
    for g, types in pairs(committed) do
        local _, d = next(types)
        local partial
        for ty in pairs(best) do
            if not types[ty] then partial = true end
        end
        local only
        if partial then
            only = {}
            for ty in pairs(types) do only[#only + 1] = ty end
            table.sort(only)
        end
        list[#list + 1] = { group = g, name = d and d.name or "?", types = only }
    end
    table.sort(list, function(a, b) return a.group < b.group end)
    return list
end
