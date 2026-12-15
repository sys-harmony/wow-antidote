-- Antidote - Scanner: who has a debuff you can cure, and the next player to cure
-- Who has a debuff we can cure, its colour, crowd control, range, and the next
-- unit to cure in priority order (with sharing between same-class players).
-- Secret-safe rules:
--   * aura lists may be secret (in combat): then the unit is "hidden" (Engine.lua
--     colours its square) and only never-secret learned debuffs are followed;
--   * possibly secret colours only go to SetVertexColor / SetTextColor;
--   * dispelName is read only when readable; the UNIT_AURA payload is never read.

local ADDON, ns = ...
local issecret = ns.issecret

local GetIDs = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
local GetByIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
local GetByID = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
local SpellInRange = C_Spell and C_Spell.IsSpellInRange
local ShouldAurasBeSecret = C_Secrets and C_Secrets.ShouldAurasBeSecret

local SCAN_INTERVAL = 0.10 -- seconds between scans when something changed
local REFRESH_INTERVAL = 0.50 -- forced full scan (range, deaths)

ns.state = {} -- unit -> state (see ScanUnit)
ns.curableCount = 0
ns.nextUnit = nil

------------------------------------------------------------------------
-- Aura helpers
------------------------------------------------------------------------
-- Debuffs examined per player: a generous cap costs nothing (the game returns
-- only existing ones).
local MAX_AURAS = 40
local IsSecretTable = issecrettable

-- Shared by every unit without debuffs: read only, never filled.
local EMPTY = {}

-- Copies the IDs of a game list (via pcall, no closure). Returns the list, or
-- nil + true if it holds secrets.
local function CopyIDs(ids, max)
    local list
    for i = 1, max do
        local id = ids[i]
        if issecret(id) then return nil, true end
        if id == nil then break end
        if type(id) == "number" then
            list = list or {}
            list[#list + 1] = id
        end
    end
    return list or EMPTY, false
end

local function AuraInstanceID(aura) return aura.auraInstanceID end

-- Checks a game list (via pcall): "hidden" = secrets, "copy" = not plain IDs or
-- too long, "ok" = usable as is (nothing created).
local function CheckIDs(ids, max)
    for i = 1, max do
        local id = ids[i]
        if id == nil then return "ok" end
        if issecret(id) then return "hidden" end
        if type(id) ~= "number" then return "copy" end
    end
    if ids[max + 1] ~= nil then return "copy" end
    return "ok"
end

-- Plain aura instance IDs matching a filter (at most max). Returns list, hidden,
-- apiOK; hidden = the game hides the list (never compared or counted).
local function AuraIDs(unit, filter, max)
    if GetIDs then
        local ok, ids = pcall(GetIDs, unit, filter, max)
        if not ok then ns.Fail("C_UnitAuras.GetUnitAuraInstanceIDs", ids) end
        if ok then
            if issecret(ids) or (IsSecretTable and IsSecretTable(ids)) then return nil, true, true end
            if type(ids) == "table" then
                local ok2, verdict = pcall(CheckIDs, ids, max)
                if not ok2 or verdict == "hidden" then return nil, true, true end
                if verdict == "ok" then return ids, false, true end -- the game's own list, read only
                local ok3, list, hidden = pcall(CopyIDs, ids, max)
                if not ok3 or hidden then return nil, true, true end
                return list, false, true
            end
        end
    end
    if GetByIndex then
        local list
        for i = 1, max do
            local ok, aura = pcall(GetByIndex, unit, i, filter)
            if not ok then
                if i == 1 then
                    ns.Fail("C_UnitAuras.GetAuraDataByIndex", aura)
                    return nil, false, false
                end
                break
            end
            if issecret(aura) then return nil, true, true end
            if aura == nil then break end
            local ok2, id = pcall(AuraInstanceID, aura)
            if not ok2 or issecret(id) then return nil, true, true end
            if type(id) ~= "number" then break end
            list = list or {}
            list[#list + 1] = id
        end
        return list or EMPTY, false, true
    end
    return nil, false, false
end
ns.AuraIDs = AuraIDs
ns.CopyAuraIDs = CopyIDs -- Debug.lua
ns.MAX_AURAS = MAX_AURAS

-- The game declares auras secret right now (WoW Forever: in combat). Its lists
-- then still look normal but leave the secret debuffs out (seen in game in
-- beta34: a Magic stun missing from the list in combat, there once the fight was
-- over), so no list can be trusted: every unit is read as hidden (game-coloured
-- squares), as Decursive does (AurasRestricted).
-- Asked once per frame.
local secretStamp, secretValue = nil, false
local function AurasSecretNow()
    local now = GetTime()
    if secretStamp == now then return secretValue end
    secretStamp, secretValue = now, false
    if ShouldAurasBeSecret then
        local ok, v = pcall(ShouldAurasBeSecret)
        if not ok then ns.Fail("C_Secrets.ShouldAurasBeSecret", v)
        elseif not issecret(v) and v then secretValue = true end
    end
    return secretValue
end
ns.AurasSecretNow = AurasSecretNow -- Debug.lua

-- "mine": debuffs I can cure; "all": any dispellable debuff.
local function FilterString()
    return (ns.cfg.filterMode == "all") and "HARMFUL|DISPELLABLE" or "HARMFUL|RAID"
end
ns.FilterString = FilterString -- same filter for the game-coloured squares

-- Boolean unit query, default if it errors or is secret.
local function SafeUnitBool(fn, unit, default)
    if not fn then return default end
    local ok, v = pcall(fn, unit)
    if not ok then return default end
    return ns.SafeBool(v, default)
end

-- Icon of a readable (non-secret) aura table: file ID or path, or nil.
local function IconOf(aura)
    local icon = aura.icon
    if issecret(icon) then return nil end
    local t = type(icon)
    return (t == "number" or t == "string") and icon or nil
end
ns.AuraIcon = IconOf -- Watch.lua

------------------------------------------------------------------------
-- Ignore list verdicts (Ignore.lua)
------------------------------------------------------------------------
-- Remembered per aura instance: recognised out of combat, still known in combat.
local verdicts = {} -- unit -> { [auraID] = { verdict, name, version, class, spell } }

-- Spell ID, name and dispel type of an aura (via pcall).
local function AuraIdentity(unit, auraID)
    local aura = GetByID(unit, auraID)
    if issecret(aura) or type(aura) ~= "table" then return nil, nil, nil end
    return aura.spellId, aura.name, aura.dispelName
end

-- Ignore verdict of an aura instance (cached); learns the debuff.
local function AuraVerdict(unit, auraID, class)
    local c = verdicts[unit]
    if not c then c = {} verdicts[unit] = c end
    local v = c[auraID]
    if v and v.version == ns.ignoreVersion and v.class == class then return v end
    if not GetByID then return nil end
    local ok, spellId, name, dispelType = pcall(AuraIdentity, unit, auraID)
    if not ok or ns.issecret(spellId) or ns.issecret(name) then return nil end
    if type(spellId) ~= "number" then spellId = nil end
    if type(name) ~= "string" then name = nil end
    if ns.issecret(dispelType) or type(dispelType) ~= "string" then dispelType = nil end
    if not spellId and not name then return nil end
    local e = ns.IgnoreEntryFor and ns:IgnoreEntryFor(spellId, name, class)
    local verdict = "keep"
    if e then verdict = ns:IgnoreEntryImmune(e) and "immune" or "ignore" end
    v = { verdict = verdict, name = name or (e and ns:IgnoreEntryName(e)), version = ns.ignoreVersion, class = class,
        spell = spellId, t = dispelType }
    c[auraID] = v
    if spellId and verdict == "keep" then ns:LearnDebuff(unit, auraID, spellId, name, dispelType) end
    return v
end

-- Forgets verdicts of auras that are gone.
local function PruneVerdicts(unit, present)
    local c = verdicts[unit]
    if not c then return end
    for id in pairs(c) do
        if not (present and present[id]) then c[id] = nil end
    end
end

-- The unit is someone else now (your target: Outside.lua): forget what was read.
function ns:ForgetUnit(unit)
    ns.state[unit], verdicts[unit] = nil, nil
    ns.abolishUntil[unit], ns.losUntil[unit] = nil, nil -- Share.lua
end

-- The spell for the first debuff you can cure on any unit, read out of combat (the
-- keys use it for whoever the mouse is on); nil: nothing, or the game hides it.
function ns:SpellForUnit(unit)
    local best = ns.spells and ns.spells.best
    if not best or not GetByID or AurasSecretNow() then return nil end
    for _, id in ipairs(AuraIDs(unit, FilterString(), MAX_AURAS) or EMPTY) do
        local ok, spellId, name, dn = pcall(AuraIdentity, unit, id)
        if ok and not issecret(dn) and type(dn) == "string" and best[dn]
            and not ns:IgnoreEntryFor(ns.SafeValue(spellId), ns.SafeValue(name), nil) then
            return ns:SpellForType(dn)
        end
    end
    return nil
end

-- The ignore list changed: forget every verdict.
function ns:ClearAuraVerdicts()
    wipe(verdicts)
    if ns.MarkDirty then ns:MarkDirty() end
end

------------------------------------------------------------------------
-- Mind control
------------------------------------------------------------------------
-- An attackable group member is mind-controlled, unless UnitIsCharmed is readable
-- and says no (a duel). UnitCanAttack is never secret.
local function Charmed(unit)
    local ok, attackable = pcall(UnitCanAttack, "player", unit)
    if not ok then ns.Fail("UnitCanAttack", attackable) end
    if not ok or ns.issecret(attackable) or not attackable then return false end
    if UnitIsCharmed then
        local ok2, charmed = pcall(UnitIsCharmed, unit)
        if ok2 and not ns.issecret(charmed) then return charmed and true or false end
    end
    return true
end

------------------------------------------------------------------------
-- Scanning
------------------------------------------------------------------------
-- Tables reused between scans (less garbage).
local scratchKept, scratchPresent = {}, {}

-- The unit's name list, emptied for reuse (read by the tooltip).
local function Reuse(s, field)
    local t = s[field]
    if t then wipe(t) else t = {} s[field] = t end
    return t
end

-- In range of spell (unknown stays nil).
local function CheckRange(s, spell, unit)
    if spell and SpellInRange then
        local ok, r = pcall(SpellInRange, spell, unit)
        if not ok then ns.Fail("C_Spell.IsSpellInRange", r) end
        if ok and not ns.issecret(r) then s.inRange = r end
    end
end

-- Covered groups (Cover.lua): a covered debuff stays someone else's for DELAY
-- seconds (CC_DELAY for crowd control) after Antidote first saw it, then is yours.
local function CoverWaiting(s, auraID, cc, now)
    local seen = s.coverSeen
    if not seen then seen = {} s.coverSeen = seen end
    local t0 = seen[auraID]
    if not t0 then t0 = now seen[auraID] = now end
    local tune = ns.COVER_TUNING
    return now - t0 < (cc and tune.ccDelay or tune.delay)
end

-- Reads one unit into its state table.
function ns:ScanUnit(info)
    local unit = info.unit
    local s = ns.state[unit]
    if not s then
        s = {}
        ns.state[unit] = s
    end
    local exists = SafeUnitBool(UnitExists, unit, false)
    s.exists = exists
    s.offline = exists and not SafeUnitBool(UnitIsConnected, unit, true)
    s.dead = exists and SafeUnitBool(UnitIsDeadOrGhost, unit, false)
    s.curable, s.cc, s.auraID, s.dispelName, s.auraIcon = false, false, nil, nil, nil
    s.inRange = nil
    s.charmed, s.hidden, s.immune, s.watched = false, false, false, false
    s.auraNames, s.unknownAuras, s.ignoredNames = nil, 0, nil
    s.coveredBy, s.coverWho, s.coveredNames = nil, nil, nil

    if not exists or s.offline or s.dead then
        PruneVerdicts(unit, nil)
        return s
    end
    if not (ns.spells and ns.spells.slot1) then return s end -- nothing we could cast

    -- Mind control: a red square, never a dispel target. The answer (Spells.lua
    -- CHARM) is the player's choice: Ctrl-left click or key 3 (Grid/Secure.lua).
    if Charmed(unit) then
        s.charmed, s.cc = true, true
        local c = ns:CharmAnswer() and ns.spells.charm
        if c then CheckRange(s, c.id or c.name, unit) end
        return s
    end

    local filter = FilterString()
    local ids, hidden, apiOK
    if AurasSecretNow() then
        hidden, apiOK = true, true -- the list would look complete without the secret debuffs
    else
        ids, hidden, apiOK = AuraIDs(unit, filter, MAX_AURAS)
    end
    ns.auraApiOK = ns.auraApiOK or apiOK
    if hidden then
        s.hidden = true
        ns.auraListHidden = true
        -- range stays readable: the game-coloured square dims out of range
        CheckRange(s, ns:RangeSpell(), unit)
        if ns.watchList[1] then ns:WatchUnit(info, s) end
        -- a debuff the game never hides, covered in their group: the safety net works
        local d = s.watched and ns:CoverActive() and ns:CoverOf(info, s.dispelName)
        if d and s.coverSeen then
            for id in pairs(s.coverSeen) do
                if id ~= s.auraID then s.coverSeen[id] = nil end
            end
        end
        if d and CoverWaiting(s, s.auraID, s.cc, GetTime()) then
            s.coveredBy, s.coverWho = d, d
            s.coveredNames, s.auraNames = s.auraNames, nil
        end
        return s
    end
    if not ids or #ids == 0 then
        PruneVerdicts(unit, nil)
        if s.coverSeen then wipe(s.coverSeen) end
        return s
    end

    -- Ignore list: pets only follow "everyone" entries.
    local class = (not info.isPet) and info.class or nil
    local kept, present = scratchKept, scratchPresent -- used only inside this call
    wipe(kept)
    wipe(present)
    -- Covered groups (Cover.lua): a covered debuff stays in the list (sharing splits
    -- the whole list on every screen) but is not yours: coveredBy when none is.
    local cover = ns:CoverActive()
    local ccSet, now -- crowd control among their debuffs: asked once, only for a covered one
    local firstMine, coveredOnly = nil, true
    for _, id in ipairs(ids) do
        present[id] = true
        local v = AuraVerdict(unit, id, class)
        local d = cover and v and v.t and v.verdict == "keep" and ns:CoverOf(info, v.t)
        if d then
            if not ccSet then
                ccSet, now = {}, GetTime()
                for _, c in ipairs(AuraIDs(unit, filter .. "|CROWD_CONTROL", MAX_AURAS) or EMPTY) do ccSet[c] = true end
            end
            if not CoverWaiting(s, id, ccSet[id], now) then d = nil end
        end
        if d then
            -- covered by another dispeller of their group: in the list, not yours yet
            kept[#kept + 1] = id
            s.coverWho = s.coverWho or d
            if not s.coveredNames then s.coveredNames = Reuse(s, "coveredBuf") end
            s.coveredNames[#s.coveredNames + 1] = v.name or "?"
        elseif v and v.verdict ~= "keep" then
            if v.verdict == "immune" then s.immune = true end
            if not s.ignoredNames then s.ignoredNames = Reuse(s, "ignoredBuf") end
            s.ignoredNames[#s.ignoredNames + 1] = v.name or "?"
        else
            kept[#kept + 1] = id
            firstMine, coveredOnly = firstMine or id, false
            if v and v.name then
                if not s.auraNames then s.auraNames = Reuse(s, "namesBuf") end
                s.auraNames[#s.auraNames + 1] = v.name
            else
                s.unknownAuras = s.unknownAuras + 1
            end
        end
    end
    if coveredOnly and s.coverWho then s.coveredBy = s.coverWho end
    if s.coverSeen then
        for id in pairs(s.coverSeen) do
            if not present[id] then s.coverSeen[id] = nil end
        end
    end
    PruneVerdicts(unit, present)
    if s.immune or #kept == 0 then return s end

    s.curable = true
    s.auraID = firstMine or kept[1]
    -- crowd control among the kept debuffs
    local ccIDs, _, ccOK = AuraIDs(unit, filter .. "|CROWD_CONTROL", MAX_AURAS)
    ns.ccFilterOK = ns.ccFilterOK or (ccOK and true) or false
    if ccIDs then
        local mine = verdicts[unit]
        for _, id in ipairs(ccIDs) do
            for _, k in ipairs(kept) do
                if id == k then
                    s.cc = true
                    -- remembered for when the list is hidden
                    local v = mine and mine[id]
                    local e = v and v.spell and ns.known and ns.known[v.spell]
                    if e then e.cc = true end
                end
            end
        end
    end
    -- Readable dispel type (out of combat): picks the right spell. The icon is for
    -- the square (option, Grid.lua): kept per aura instance, so in combat it is
    -- read once per debuff, and only if wanted.
    local fighting = InCombatLockdown()
    if fighting and s.iconAura == s.auraID then
        s.auraIcon = s.iconCache
    elseif GetByID and (not fighting or ns.db.grid.debuffIcon) then
        local ok, aura = pcall(GetByID, unit, s.auraID)
        if not ok then ns.Fail("C_UnitAuras.GetAuraDataByAuraInstanceID", aura) end
        if ok and not ns.issecret(aura) and type(aura) == "table" then
            local dn = aura.dispelName
            if not fighting and type(dn) == "string" and not ns.issecret(dn) then s.dispelName = dn end
            s.auraIcon = IconOf(aura)
            s.iconAura, s.iconCache = s.auraID, s.auraIcon
        end
    end
    CheckRange(s, ns:RangeSpell(), unit)
    return s
end

local wasCurable = {} -- unit -> GetTime() when it became curable
ns.curableSince = wasCurable -- Share.lua

local backupTimer = false

-- What to read again: everyone (roster, combat, settings, every 0.5 s) or only
-- the players whose auras changed.
local dirtyAll, dirtyUnits = true, {}
local scannedSpells -- spells of the last full scan
local rechoose = false -- a backup delay is over: choose again

-- Something changed that needs a new choice, not a new reading (Share.lua).
function ns:Rechoose() rechoose = true end

-- A backup delay is over.
local function BackupDue()
    backupTimer = false
    rechoose = true
end

-- After any scan: count, choose, ring, draw (no aura reading).
local function Finish()
    rechoose = false
    local count = 0
    local hasSpell = ns.spells.slot1 ~= nil
    local now = GetTime()
    local hiddenNow = false
    for _, info in ipairs(ns.roster) do
        local s = ns.state[info.unit]
        if s then
            if s.hidden then hiddenNow = true end
            if not hasSpell then s.curable = false end
            if s.curable and not ns:IsSkipped(info) then
                if not s.coveredBy then count = count + 1 end -- yours (covered groups aside)
                wasCurable[info.unit] = wasCurable[info.unit] or now -- the whole list: same on every screen
            else
                wasCurable[info.unit] = nil
            end
        end
    end
    ns.curableCount = count
    ns.listHiddenNow = hiddenNow -- someone's debuffs are hidden: the button's combat tooltip says so (Spot.lua)

    local nextInfo = ns.ChooseNext()
    ns.nextUnit = nextInfo and nextInfo.unit or nil
    ns.nextInfo = nextInfo
    -- Backing someone up: choose again when the delay is over.
    local share = ns.share
    if share.waitUntil and not backupTimer then
        backupTimer = true
        C_Timer.After(math.max(0.05, share.waitUntil - GetTime()), BackupDue)
    end

    if ns.CheckAlert then ns:CheckAlert() end -- Sound.lua

    if ns.UpdateGridVisuals then ns:UpdateGridVisuals() end
    if ns.UpdateSpot then ns:UpdateSpot() end
    if ns.UpdateAutoTarget then ns:UpdateAutoTarget() end
end

-- Reads every player again.
function ns:ScanAll()
    if not ns.db or not ns.spells then return end
    dirtyAll, scannedSpells = false, ns.spellsVersion
    wipe(dirtyUnits)
    ns:CheckWatch()
    ns:UpdateCover() -- covered groups (Cover.lua): before the units, which use it
    for _, info in ipairs(ns.roster) do ns:ScanUnit(info) end
    ns:ScanOutside(true) -- your target outside the group (Outside.lua)
    if ns.secretFight ~= true and InCombatLockdown() and ShouldAurasBeSecret then
        -- what the game declares, for /anti status
        ns.secretFight = AurasSecretNow()
    end
    if ns.secretFight == true then ns.Engine:WarnIfBlind() end
    if ns.db.debug then ns:DebugScan() end
    Finish()
end

-- Reads only the players whose auras, flags or connection changed, plus the range
-- of players with a debuff (range has no event).
function ns:ScanChanged()
    if not ns.db or not ns.spells then return end
    local rangeSpell = ns:RangeSpell()
    local charm = ns:CharmAnswer() and ns.spells.charm -- range of the red squares
    for _, info in ipairs(ns.roster) do
        local unit = info.unit
        if dirtyUnits[unit] then
            ns:ScanUnit(info)
            if ns.db.debug and ns.DebugProbe then ns.DebugProbe(info) end
        else
            local s = ns.state[unit]
            if s and s.curable then
                s.inRange = nil
                CheckRange(s, rangeSpell, unit)
            elseif s and s.charmed and charm then
                s.inRange = nil
                CheckRange(s, charm.id or charm.name, unit)
            end
        end
    end
    if dirtyUnits.target then ns:ScanOutside() end
    wipe(dirtyUnits)
    -- debug: a debuff that lands in combat comes through here, not ScanAll
    if ns.db.debug and GetTime() - (ns.debugScanAt or 0) >= 0.5 then
        ns.debugScanAt = GetTime()
        ns:DebugScan()
    end
    Finish()
end
ns.dirtyUnits = dirtyUnits -- for the tests

------------------------------------------------------------------------
-- Driver
------------------------------------------------------------------------
function ns:MarkDirty() dirtyAll = true end

-- Every unit token a group member (or their pet) can have.
local GROUP_UNITS = { player = true, pet = true }
for i = 1, 4 do GROUP_UNITS["party" .. i], GROUP_UNITS["partypet" .. i] = true, true end
for i = 1, 40 do GROUP_UNITS["raid" .. i], GROUP_UNITS["raidpet" .. i] = true, true end

-- In a raid the roster uses raidN; events may name the same players player, pet,
-- partyN or partypetN: mapped here.
local alias = {}
ns.unitAlias = alias
local ALIAS_TOKENS = { "player", "pet", "party1", "party2", "party3", "party4",
    "partypet1", "partypet2", "partypet3", "partypet4" }

-- Maps player/pet/partyN tokens to raidN.
local function BuildAliases()
    wipe(alias)
    if not IsInRaid() then return end -- outside a raid the roster uses these tokens
    for _, token in ipairs(ALIAS_TOKENS) do
        if UnitExists(token) then
            for _, info in ipairs(ns.roster) do
                if info.myGroup then -- your own group: at most 10 tokens
                    local ok, same = pcall(UnitIsUnit, token, info.unit)
                    if ok and ns.SafeBool(same, false) then alias[token] = info.unit break end
                end
            end
        end
    end
end

-- Aura, flag or connection change: only that player is read again (payload
-- never read). Other units are ignored, except your target outside the group.
local function GroupUnitChanged(_, unit)
    if issecret(unit) or type(unit) ~= "string" then dirtyAll = true return end -- safe side
    if ns.unitInfo[unit] then dirtyUnits[unit] = true return end
    local a = alias[unit]
    if a then dirtyUnits[a] = true return end
    -- unknown group token (untracked pets aside): read everyone
    if GROUP_UNITS[unit] and not unit:find("pet", 1, true) then dirtyAll = true end
end

-- Colour curve, scan driver and events.
function ns:InitScanner()
    ns.curve = ns.BuildDebuffCurve()
    local driver = CreateFrame("Frame")
    local sinceScan, sinceRefresh = 0, 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        sinceScan = sinceScan + elapsed
        sinceRefresh = sinceRefresh + elapsed
        if sinceScan < SCAN_INTERVAL and sinceRefresh < REFRESH_INTERVAL then return end
        if dirtyAll or sinceRefresh >= REFRESH_INTERVAL or ns.spellsVersion ~= scannedSpells then
            sinceScan, sinceRefresh = 0, 0
            ns:ScanAll()
        elseif next(dirtyUnits) or rechoose then
            sinceScan = 0
            ns:ScanChanged()
        end
    end)
    ns:On("UNIT_AURA", GroupUnitChanged)
    ns:On("UNIT_CONNECTION", GroupUnitChanged)
    ns:On("UNIT_FLAGS", GroupUnitChanged)
    ns:On("UI_ERROR_MESSAGE", ns.OnUIError)
    ns:On("UNIT_SPELLCAST_START", ns.OnIncomingCast)
    ns:On("UNIT_SPELLCAST_SUCCEEDED", ns.OnIncomingCast)
    ns:On("PLAYER_ENTERING_WORLD", function()
        ns:InvalidateWatch() -- another instance: its debuffs first
        if ns.Engine then ns.Engine:SoundsChanged() end
    end)
end

-- Group changed: forget states, rebuild layout.
function ns:OnRosterChanged()
    wipe(ns.state)
    wipe(wasCurable)
    wipe(verdicts)
    BuildAliases()
    dirtyAll = true
    ns:OutsideChanged()
    if ns.Engine then ns.Engine:SoundsChanged() end
    if ns.KnownRosterChanged then ns:KnownRosterChanged() end -- Known.lua
    if ns.LayoutGrid then ns:LayoutGrid() end
    if ns.LayoutSpot then ns:LayoutSpot() end
end

-- Combat starts.
function ns:OnCombatStart()
    -- /anti status reports on the last fight: reset when the next one starts
    ns.auraListHidden = nil
    ns.secretFight = nil
    ns.coverUnknownFight = 0
    dirtyAll = true
end

-- Combat ends.
function ns:OnCombatEnd()
    -- Queued secure layouts run from the RunOOC queue (Core.lua).
    dirtyAll = true
    -- squares refused a container during an encounter get one now
    if ns.Engine then ns.Engine:RefreshAll() end
    ns:DebugAfterCombat()
end
