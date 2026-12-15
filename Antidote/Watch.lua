-- Antidote - Watch: in combat, never-secret debuffs and incoming casts

local ADDON, ns = ...
local issecret = ns.issecret

local EMPTY = {}

local function AuraInstanceID(aura) return aura.auraInstanceID end

------------------------------------------------------------------------
-- Known debuffs (learned, received, built in): Known.lua (ns.known).
------------------------------------------------------------------------
-- Current instance ID, or nil.
local function InstanceID()
    if not GetInstanceInfo then return nil end
    local ok, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if ok and type(id) == "number" and not issecret(id) then return id end
    return nil
end

------------------------------------------------------------------------
-- In combat, never-secret debuffs. While the list is hidden, the game still
-- answers GetUnitAuraBySpellID for spells it declares never secret. Known ones
-- of a type you cure (this instance first) are looked up, so the halo, sharing
-- and alert work for them. Bounded: WATCH_MAX spells, every WATCH_EVERY s. The
-- game plays a sound for the others (Engine.lua).
------------------------------------------------------------------------
local GetBySpellID = C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID
local WATCH_MAX = 8
local WATCH_EVERY = 0.2
local watch = {}
ns.watchList = watch
local watchDirty, watchSpells = true, nil
local candidates = {}

-- Enum value of "never secret".
local function NeverLevel()
    return (Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret) or 0
end

-- Types the known spells cure.
local function CuredTypes()
    return (ns.spells and ns.spells.best) or EMPTY
end

-- The watched spells: never secret, a type you cure, this instance first.
function ns:RebuildWatch()
    watchDirty, watchSpells = false, ns.spellsVersion
    local before = table.concat(watch, ",")
    wipe(watch)
    wipe(candidates)
    local store, never, cured = ns.known, NeverLevel(), CuredTypes()
    if not store then return end
    for id, e in pairs(store) do
        if e.s == never and cured[e.t] then candidates[#candidates + 1] = id end
    end
    local here = InstanceID()
    table.sort(candidates, function(a, b)
        local ea, eb = store[a], store[b]
        local ha, hb = (here and ea.z == here) and 1 or 0, (here and eb.z == here) and 1 or 0
        if ha ~= hb then return ha > hb end
        if (ea.at or 0) ~= (eb.at or 0) then return (ea.at or 0) > (eb.at or 0) end
        return a < b
    end)
    for i = 1, math.min(WATCH_MAX, #candidates) do watch[i] = candidates[i] end
    -- the game's sounds leave the watched ones to Antidote's alert
    if table.concat(watch, ",") ~= before and ns.Engine and ns.Engine.SoundsChanged then ns.Engine:SoundsChanged() end
end

-- Another instance: its debuffs come first.
function ns:InvalidateWatch() watchDirty = true end

-- A new debuff was learned.
function ns:OnDebuffLearned()
    watchDirty = true
    if ns.Engine and ns.Engine.SoundsChanged then ns.Engine:SoundsChanged() end
end

-- Before each full scan (out of combat): rebuild the list if needed.
function ns:CheckWatch()
    if (watchDirty or watchSpells ~= ns.spellsVersion) and not InCombatLockdown() then ns:RebuildWatch() end
end

-- Hidden unit: looks for a watched debuff (curable again if found).
function ns:WatchUnit(info, s)
    local now = GetTime()
    if s.watchAt and now - s.watchAt < WATCH_EVERY then
        if s.watchID then -- last answer, less than WATCH_EVERY ago
            s.curable, s.watched, s.auraID, s.dispelName, s.cc = true, true, s.watchAura, s.watchType, s.watchCC
            s.auraIcon = s.watchIcon
        end
        return
    end
    s.watchAt, s.watchID = now, nil
    if not GetBySpellID then return end
    local class = (not info.isPet) and info.class or nil
    local store = ns.known
    for _, id in ipairs(watch) do
        local ok, aura = pcall(GetBySpellID, info.unit, id)
        if ok and aura ~= nil and not issecret(aura) and type(aura) == "table" then
            local ok2, inst = pcall(AuraInstanceID, aura)
            local e = store and store[id]
            if ok2 and type(inst) == "number" and not issecret(inst) and e
                and not (ns.IgnoreEntryFor and ns:IgnoreEntryFor(id, e.n, class)) then
                s.watchID, s.watchAura, s.watchType, s.watchCC = id, inst, e.t, e.cc and true or false
                s.watchIcon = ns.AuraIcon(aura)
                s.curable, s.watched, s.auraID, s.dispelName, s.cc = true, true, inst, e.t, s.watchCC
                s.auraIcon = s.watchIcon
                local n = e.n or ns:KnownName(id)
                if n then
                    local names = s.namesBuf
                    if names then wipe(names) else names = {} s.namesBuf = names end
                    names[1] = n
                    s.auraNames = names
                end
                return
            end
        end
    end
end

------------------------------------------------------------------------
-- Incoming: an enemy casting a learned debuff whose cast the game shows (never
-- secret): the Quick dispel button shows "!" (and its tooltip the name) for
-- INCOMING_FOR seconds.
------------------------------------------------------------------------
local INCOMING_FOR = 3

-- UNIT_SPELLCAST_START/SUCCEEDED handler (your own successful casts: OnOwnCast).
local function OnCast(event, unit, _, spellID)
    if issecret(spellID) or type(spellID) ~= "number" then return end
    if unit == "player" then
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            ns.LogCast(spellID)
            if ns.OnOwnCast then ns.OnOwnCast(spellID) end
        end
        return
    end
    if unit == "pet" and event == "UNIT_SPELLCAST_SUCCEEDED" then ns.LogCast(spellID) end -- felhunter
    local e = ns.known and ns.known[spellID]
    if not e or not CuredTypes()[e.t] then return end
    -- casts by your own group are not threats
    if issecret(unit) or type(unit) ~= "string" or unit == "player" or unit == "pet"
        or ns.unitInfo[unit] or (ns.unitAlias and ns.unitAlias[unit]) then return end
    if not e.n then ns:KnownName(spellID) end -- for the tooltip
    ns.incoming, ns.incomingUntil = e, GetTime() + INCOMING_FOR
    if ns.UpdateSpot then ns:UpdateSpot() end
    if ns.RefreshSquareTip then ns:RefreshSquareTip() end
end
ns.OnIncomingCast = OnCast -- for the tests
