-- Antidote - Debug: /anti debug reports debuffs Antidote may have missed

local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

local GetIDs = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
local GetByIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
local GetByID = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
local IsSecretTable = issecrettable
local EMPTY = {}

------------------------------------------------------------------------
-- Debug mode (/anti debug on): report debuffs Antidote may have missed
------------------------------------------------------------------------
-- Out of combat every harmful aura is checked by type (like Decursive) against
-- the game's "curable" filter; in combat, suspects are checked after the fight.
local debugSeen = {} -- "unit:auraID" -> true: report each aura once
local debugPending = {} -- auras seen in combat, checked after the fight
local IsFilteredOut = C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID

-- Types your class can cure (all its spells).
local function ClassTypes()
    local types = {}
    for _, e in ipairs(ns.SPELL_DATA[ns.playerClass or ""] or {}) do
        for t in pairs(e.types) do types[t] = true end
    end
    return types
end

-- Reports a missed debuff once.
local function DebugReport(unit, auraID, name, dispelName)
    local key = unit .. ":" .. tostring(auraID)
    if debugSeen[key] then return end
    debugSeen[key] = true
    local info = ns.unitInfo[unit]
    ns.Print(L.DEBUG_MISS:format((info and info.name) or unit, tostring(name), L["TYPE_" .. dispelName] or dispelName))
end

-- Debug: an aura your class could cure that Antidote does not see?
local function CheckAura(unit, auraID, types)
    if not (GetByID and IsFilteredOut) then return "unknown" end
    local ok, aura = pcall(GetByID, unit, auraID)
    if not ok or type(aura) ~= "table" then return "gone" end
    local dn = aura.dispelName
    if type(dn) ~= "string" or ns.issecret(dn) or not types[dn] then return "other" end
    local ok2, out = pcall(IsFilteredOut, unit, auraID, ns.FilterString())
    if ok2 and out == true then
        DebugReport(unit, auraID, ns.SafeValue(aura.name), dn)
        return "missed"
    end
    return "fine"
end

local hiddenReported = false

-- Debug checks after a scan.
function ns:DebugScan()
    local types = ClassTypes()
    local inCombat = InCombatLockdown()
    -- The game may hide the whole list in combat: say so once.
    if ns.auraListHidden and not hiddenReported then
        hiddenReported = true
        ns.Print(ns.Engine and ns.Engine:Ready() and L.DEBUG_HIDDEN_ENGINE or L.DEBUG_HIDDEN)
    end
    for _, info in ipairs(ns.roster) do
        local unit, s = info.unit, ns.state[info.unit]
        if s and s.exists and not s.dead and not s.offline then
            if not inCombat then
                for i = 1, 40 do
                    local ok, aura = pcall(GetByIndex, unit, i, "HARMFUL")
                    if not ok or type(aura) ~= "table" then break end
                    local id = aura.auraInstanceID
                    if type(id) == "number" and not ns.issecret(id) then CheckAura(unit, id, types) end
                end
            elseif not s.curable then
                -- once per aura: nothing created on later scans
                local ids = ns.AuraIDs(unit, "HARMFUL|DISPELLABLE", ns.MAX_AURAS)
                for _, id in ipairs(ids or EMPTY) do
                    local key = unit .. ":" .. id
                    if not debugPending[key] then debugPending[key] = { unit = unit, id = id } end
                end
            end
        end
    end
    -- A friendly target outside the group has its square (Outside.lua); with that
    -- option off it is not watched: say so once.
    if UnitExists("target") and not inCombat and not ns.unitInfo.target then
        local okA, assist = pcall(UnitCanAssist, "player", "target")
        local tracked = false
        for _, info in ipairs(ns.roster) do
            local okU, same = pcall(UnitIsUnit, info.unit, "target")
            if okU and ns.SafeBool(same, false) then tracked = true break end
        end
        if okA and ns.SafeBool(assist, false) and not tracked then
            local ids = ns.AuraIDs("target", ns.FilterString(), 1)
            if ids and ids[1] then
                local okG, guid = pcall(UnitGUID, "target")
                local key = "target:" .. tostring(okG and ns.SafeValue(guid) or "?")
                if not debugSeen[key] then
                    debugSeen[key] = true
                    local okN, name = pcall(UnitName, "target")
                    ns.Print(L.DEBUG_TARGET:format(tostring(okN and ns.SafeValue(name) or "?")))
                end
            end
        end
    end
end

-- Probe: when a member's debuffs change, what each of the game's filters returns
-- for them (a count, "hidden" when the list is secret, "-" when the game refuses
-- the filter), and whether auras are secret right now. A line only when it
-- changes, and something is (or was) there or auras are secret.
local PROBE_FILTERS = { "HARMFUL", "HARMFUL|RAID", "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|DISPELLABLE" }
local probeLast = {} -- unit -> { line, any }
local function ProbeCount(unit, filter)
    if not GetIDs then return "-", false end
    local ok, ids = pcall(GetIDs, unit, filter, ns.MAX_AURAS)
    if not ok then return "-", false end
    if issecret(ids) or (IsSecretTable and IsSecretTable(ids)) then return L.PROBE_HIDDEN, true end
    if type(ids) ~= "table" then return "0", false end
    local ok2, list, hidden = pcall(ns.CopyAuraIDs, ids, ns.MAX_AURAS)
    if not ok2 or hidden then return L.PROBE_HIDDEN, true end
    return tostring(#list), #list > 0
end
function ns.DebugProbe(info)
    local unit = info.unit
    local counts, any = {}, false
    for i, f in ipairs(PROBE_FILTERS) do
        local text, some = ProbeCount(unit, f)
        counts[i] = text
        any = any or some
    end
    local secret = ns.AurasSecretNow()
    local line = L.DEBUG_PROBE:format(info.name or unit, secret and L.PROBE_YES or L.PROBE_NO,
        counts[1], counts[2], counts[3], counts[4])
    local last = probeLast[unit]
    if last and last.line == line then return end
    -- while auras are secret an empty answer is news too (the debuffs may be left out)
    if any or secret or (last and last.any) then ns.Print(line) end
    probeLast[unit] = { line = line, any = any }
end

-- Debug: checks the auras remembered during the fight.
-- Debug mode: your dispel went through, yet the player still has something you
-- cure. A dispel removes one effect per cast (two for Dispel Magic rank 2), and the
-- game picks which: another one may be left, or the same one put back.
function ns:DebugStillThere(unit, spell)
    if not (ns.db and ns.db.debug) then return end
    local s, info = ns.state[unit], ns.unitInfo[unit]
    if not (s and s.curable and info) then return end
    local what = s.auraNames and #s.auraNames > 0 and table.concat(s.auraNames, ", ")
        or (s.dispelName and L["TYPE_" .. s.dispelName]) or "?"
    ns.Print(L.DEBUG_STILL, spell, info.name or unit, what)
end

function ns:DebugAfterCombat()
    if not ns.db.debug then wipe(debugPending) return end
    local types = ClassTypes()
    local gone, missed = 0, 0
    for key, p in pairs(debugPending) do
        local r = CheckAura(p.unit, p.id, types)
        if r == "gone" then gone = gone + 1 elseif r == "missed" then missed = missed + 1 end
        debugPending[key] = nil
    end
    if gone > 0 then ns.Print(L.DEBUG_GONE:format(gone)) end
end

-- /anti debug on|off
function ns:SetDebug(on)
    ns.db.debug = on and true or false
    wipe(debugSeen)
    wipe(debugPending)
    wipe(probeLast)
    ns.Print(on and L.DEBUG_ON or L.DEBUG_OFF)
end
