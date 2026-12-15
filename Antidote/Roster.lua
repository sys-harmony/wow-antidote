-- Antidote - Roster: group list, role tiers and priority order
-- Tiers: TANK, HEALER, DECURSER, OTHER, PET; "_CC" = under curable crowd control;
-- SELF = you ("myself first"). A profile is an ordered list of tier keys (first
-- match wins). Within a tier your raid group comes first, except for tanks.

local ADDON, ns = ...
local L = ns.L

ns.PROFILES = {
    -- Recommended: free those who can free others from crowd control, then tanks.
    smart = { "HEALER_CC", "DECURSER_CC", "TANK_CC", "SELF", "TANK", "HEALER", "DECURSER", "OTHER_CC", "OTHER", "PET_CC", "PET" },
    -- Classic Detox order: decursers first, then tanks, then the rest.
    detox = { "HEALER", "DECURSER", "TANK", "OTHER", "PET" },
    tank = { "TANK", "HEALER", "DECURSER", "OTHER", "PET" },
}
ns.PROFILE_ORDER = { "smart", "detox", "tank", "custom" }

-- Class order within a tier (priests first).
local CLASS_ORDER = {
    TANK = { "WARRIOR", "DRUID", "PALADIN", "SHAMAN" },
    HEALER = { "PRIEST", "PALADIN", "DRUID", "SHAMAN" },
    DECURSER = { "MAGE", "DRUID", "PRIEST", "PALADIN", "SHAMAN" },
    OTHER = { "WARLOCK", "HUNTER", "ROGUE", "WARRIOR", "MAGE", "PRIEST", "DRUID", "PALADIN", "SHAMAN" },
    PET = { "WARLOCK", "HUNTER" },
}
local CLASS_RANK = {}
for tier, list in pairs(CLASS_ORDER) do
    local t = {}
    for i, class in ipairs(list) do t[class] = i end
    CLASS_RANK[tier] = t
end

local HEALER_CLASSES = { PRIEST = true, PALADIN = true, DRUID = true, SHAMAN = true }

ns.roster = {} -- unit infos, in grid order
ns.unitInfo = {} -- unit token -> info

------------------------------------------------------------------------
-- Profiles / ranks
------------------------------------------------------------------------
function ns:GetProfileList()
    local db = ns.cfg
    if db.profile == "custom" then
        return db.customOrder
    end
    return ns.PROFILES[db.profile] or ns.PROFILES.smart
end

local rankMap = {}
-- Rank of every tier key in the active profile (custom order included).
function ns:RefreshRanks()
    wipe(rankMap)
    for i, key in ipairs(ns:GetProfileList()) do
        if not rankMap[key] then rankMap[key] = i end
    end
end

-- neutral: the same on every screen, so no SELF (see Compare).
function ns:Rank(info, cc, neutral)
    if info.isPlayer and not cc and not neutral and ns.cfg.playerFirst and rankMap.SELF then
        return rankMap.SELF
    end
    local tier = info.tier
    if cc then
        local r = rankMap[tier .. "_CC"]
        if r then return r end
    end
    return rankMap[tier] or 99
end

-- Localized label of a tier key.
function ns:TierLabel(key)
    local base, cc = key:match("^(%u+)(_CC)$")
    base = base or key
    local label = L["TIER_" .. base] or base
    if cc then label = label .. L.CC_SUFFIX end
    return label
end

------------------------------------------------------------------------
-- Name lists
------------------------------------------------------------------------
-- WoW Forever names have two parts, "First Surname" (UnitName gives the
-- surname as its second value). Names come from the game; NormName also reads
-- "First-Surname" (how some addons write it, and maybe a typed name) and drops a
-- realm after a full name.
local function NormName(name)
    if type(name) ~= "string" or ns.issecret(name) then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    if not name:find(" ", 1, true) then name = name:gsub("%-", " ", 1) end
    name = name:gsub("%-.*$", ""):gsub("%s+", " ")
    return name
end
ns.NormName = NormName

-- Full name of a unit ("First Surname"; a pet: its name) and its first name.
-- nil when unknown or secret.
function ns.UnitFullName(unit)
    if not UnitName then return nil end
    local ok, first, second = pcall(UnitName, unit)
    if not ok then return nil end
    first, second = ns.SafeValue(first), ns.SafeValue(second)
    if type(first) ~= "string" or first == "" then return nil end
    if type(second) == "string" and second ~= "" then return first .. " " .. second, first end
    return first, first
end

-- List key of a name: NormName, lowercased (accents and Cyrillic included).
function ns.NameKey(name)
    name = NormName(name)
    return name and ns.Lower(name) or nil
end

-- Position in the forced priority list, or nil.
function ns:PrioIndex(info)
    local key = info.key
    if not key then return 1000 end
    for i, n in ipairs(ns.cfg.priorityNames) do
        if n == key then return i end
    end
    return 1000
end

-- On the skip list: never cured.
function ns:IsSkipped(info)
    return (info.key and ns.cfg.skipNames[info.key]) and true or false
end

------------------------------------------------------------------------
-- Classification
------------------------------------------------------------------------
local function SafeRole(unit)
    if not UnitGroupRolesAssigned then return nil end
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    role = ok and ns.SafeValue(role) or nil
    if role == "NONE" then role = nil end
    return role
end

-- Main Tank mark from the raid leader (pcall: may be unavailable).
local function SafeMainTank(unit)
    if not GetPartyAssignment then return false end
    local ok, mt = pcall(GetPartyAssignment, "MAINTANK", unit)
    return ok and ns.SafeBool(mt, false) or false
end

-- Tanks: the raid leader's Main Tank marks, then the Tank role, then your /anti
-- tank list. Never the class: on Forever paladins and druids tank too.
function ns:ClassifyTier(info)
    info.tankSource = nil
    if info.isPet then return "PET" end
    if info.mainTank then info.tankSource = 1 return "TANK" end
    if info.role == "TANK" then info.tankSource = 2 return "TANK" end
    if info.key and ns.cfg.tankNames[info.key] then info.tankSource = 3 return "TANK" end
    if info.role == "HEALER" then return "HEALER" end
    if info.role == "DAMAGER" then
        return ns.DISPEL_CLASSES[info.class] and "DECURSER" or "OTHER"
    end
    -- No role information (common in pick-up groups): class heuristics.
    if HEALER_CLASSES[info.class] then return "HEALER" end
    if info.class == "MAGE" then return "DECURSER" end
    return "OTHER"
end

-- Rank of the class in the tier (lower first).
local function ClassRank(info)
    local t = CLASS_RANK[info.tier]
    return (t and info.class and t[info.class]) or 50
end

-- Priority comparison, for the grid order (no crowd control) and the live choice
-- (cc per unit). neutral = the same answer on every screen, for sharing: no "me
-- first", no "my group first", and ties broken by name (party tokens differ
-- between players).
function ns:Compare(a, aCC, b, bCC, neutral)
    local pa, pb = ns:PrioIndex(a), ns:PrioIndex(b)
    if pa ~= pb then return pa < pb end
    local ra, rb = ns:Rank(a, aCC, neutral), ns:Rank(b, bCC, neutral)
    if ra ~= rb then return ra < rb end
    if aCC ~= bCC then return aCC and true or false end
    if a.tier == "TANK" and b.tier == "TANK" then
        -- tanks: marked first, then raid position (same on every screen)
        local sa, sb = a.tankSource or 9, b.tankSource or 9
        if sa ~= sb then return sa < sb end
        if a.raidIndex and b.raidIndex and a.raidIndex ~= b.raidIndex then
            return a.raidIndex < b.raidIndex
        end
    else
        if not neutral and a.myGroup ~= b.myGroup then
            return a.myGroup and true or false
        end
        local ca, cb = ClassRank(a), ClassRank(b)
        if ca ~= cb then return ca < cb end
    end
    if neutral then
        if a.key ~= b.key and a.key and b.key then return a.key < b.key end
        if a.isPet ~= b.isPet then return b.isPet and true or false end
        return a.index < b.index
    end
    if ns.cfg.playerFirst and a.isPlayer ~= b.isPlayer then return a.isPlayer and true or false end
    return a.index < b.index
end

------------------------------------------------------------------------
-- Enumeration
------------------------------------------------------------------------
local function CollectTokens()
    local tokens = {}
    local pets = ns.cfg.includePets
    if IsInRaid() then
        local n = GetNumGroupMembers()
        for i = 1, n do tokens[#tokens + 1] = "raid" .. i end
        if pets then
            for i = 1, n do tokens[#tokens + 1] = "raidpet" .. i end
        end
    else
        tokens[1] = "player"
        local n = IsInGroup() and (GetNumSubgroupMembers and GetNumSubgroupMembers() or (GetNumGroupMembers() - 1)) or 0
        for i = 1, n do tokens[#tokens + 1] = "party" .. i end
        if pets then
            tokens[#tokens + 1] = "pet"
            for i = 1, n do tokens[#tokens + 1] = "partypet" .. i end
        end
    end
    return tokens
end

-- Raid group (1-8) of a unit, and whether the game told it (1 outside a raid,
-- 1 and false when it hides it: Cover.lua then counts the player as not covered).
local function RaidGroup(unit)
    local n = unit:match("^raid(%d+)$") or unit:match("^raidpet(%d+)$")
    if not n or not GetRaidRosterInfo then return 1, false end
    local ok, _, _, group = pcall(GetRaidRosterInfo, tonumber(n))
    group = ok and ns.SafeValue(group) or nil
    if type(group) == "number" then return group, true end
    return 1, false
end

-- Static info of a unit: name, class, tier, group, pet...
local function BuildInfo(unit, index)
    if not UnitExists(unit) then return nil end
    local isPet = unit:find("pet", 1, true) ~= nil
    local name, first = ns.UnitFullName(unit)
    local class
    if isPet then
        -- pets sort by their owner's class (a felhunter before a hunter's pet)
        local owner = unit == "pet" and "player" or unit:gsub("pet", "")
        local ok, c = pcall(UnitClassBase, owner)
        class = ok and ns.SafeValue(c) or nil
    else
        local ok, c = pcall(UnitClassBase, unit)
        class = ok and ns.SafeValue(c) or nil
    end
    local isPlayer = false
    if not isPet then
        local ok, same = pcall(UnitIsUnit, unit, "player")
        isPlayer = ok and ns.SafeBool(same, false) or false
    end
    local info = {
        unit = unit,
        index = index,
        isPet = isPet,
        name = name, -- "First Surname" on WoW Forever
        first = first, -- the first name alone (squares that show names)
        key = name and ns.Lower(name) or nil,
        class = class,
        role = (not isPet) and SafeRole(unit) or nil,
        mainTank = (not isPet) and IsInRaid() and SafeMainTank(unit) or false,
        isPlayer = isPlayer,
        raidIndex = tonumber(unit:match("^raid(%d+)$")),
    }
    info.group, info.groupKnown = RaidGroup(unit)
    info.tier = ns:ClassifyTier(info)
    return info
end
ns.BuildUnitInfo = BuildInfo -- Outside.lua

-- Rebuilds the group list in grid order (players, then pets).
function ns:RebuildRoster()
    if not ns.db then return end
    ns:RefreshRanks()
    wipe(ns.roster)
    wipe(ns.unitInfo)
    local myGroup = 1
    for index, unit in ipairs(CollectTokens()) do
        local info = BuildInfo(unit, index)
        if info then
            ns.roster[#ns.roster + 1] = info
            ns.unitInfo[unit] = info
            if info.isPlayer then myGroup = info.group end
        end
    end
    for _, info in ipairs(ns.roster) do info.myGroup = (info.group == myGroup) end
    table.sort(ns.roster, function(a, b) return ns:Compare(a, false, b, false) end)
    for i, info in ipairs(ns.roster) do info.order = i end

    ns.rosterVersion = (ns.rosterVersion or 0) + 1
    if ns.OnRosterChanged then ns:OnRosterChanged() end
    ns:CheckTanks()
end

------------------------------------------------------------------------
-- "No tank known" hint: once per raid, 10 s after joining (marks and roles
-- arrive late), only if nobody counts as a tank.
------------------------------------------------------------------------
local tankHintDone, tankHintPending = false, false

-- Tanks Antidote knows, with where each comes from.
function ns:KnownTanks()
    local list = {}
    for _, info in ipairs(ns.roster) do
        if info.tier == "TANK" then list[#list + 1] = info end
    end
    return list
end

-- Says once if nobody counts as a tank in a raid.
function ns:CheckTanks()
    if not IsInRaid() then
        tankHintDone = false
        return
    end
    if tankHintDone or tankHintPending then return end
    tankHintPending = true
    C_Timer.After(10, function()
        tankHintPending = false
        if tankHintDone or not IsInRaid() then return end
        tankHintDone = true
        if #ns:KnownTanks() == 0 then ns.Print(L.TANKS_NONE) end
    end)
end

-- Name of your target (default for /anti prio add and the like).
function ns:TargetName()
    if not UnitExists("target") or not UnitIsPlayer("target") then return nil end
    return (ns.UnitFullName("target"))
end
