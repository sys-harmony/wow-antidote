-- Antidote - Scanner.lua
-- Who has a debuff we can cure, its colour, crowd control, range, and the next
-- unit to cure in priority order (with sharing between same-class players).
-- Secret-safe rules:
--   * aura lists may be secret (in combat): then the unit is "hidden" (Engine.lua
--     colours its square) and only never-secret learned debuffs are followed;
--   * possibly secret colours only go to SetVertexColor / SetTextColor;
--   * dispelName is read only when readable; the UNIT_AURA payload is never read.

local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

local GetIDs = C_UnitAuras and C_UnitAuras.GetUnitAuraInstanceIDs
local GetByIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
local GetByID = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
local GetTypeColor = C_UnitAuras and C_UnitAuras.GetAuraDispelTypeColor
local SpellInRange = C_Spell and C_Spell.IsSpellInRange
local ShouldAurasBeSecret = C_Secrets and C_Secrets.ShouldAurasBeSecret

local SCAN_INTERVAL = 0.10 -- seconds between scans when something changed
local REFRESH_INTERVAL = 0.50 -- forced full scan (range, deaths)

ns.state = {} -- unit -> state (see ScanUnit)
ns.curableCount = 0
ns.nextUnit = nil

------------------------------------------------------------------------
-- Dispel type colours
------------------------------------------------------------------------
-- Dispel type IDs: the colour curve's x values.
local TYPE_IDS = { Magic = 1, Curse = 2, Disease = 3, Poison = 4, Enrage = 9, Bleed = 11 }
local FALLBACK_COLORS = {
    None = { 0.85, 0.85, 0.85 },
    Magic = { 0.20, 0.60, 1.00 },
    Curse = { 0.60, 0.00, 1.00 },
    Disease = { 0.60, 0.40, 0.00 },
    Poison = { 0.00, 0.60, 0.00 },
    Enrage = { 1.00, 0.30, 0.10 },
    Bleed = { 0.80, 0.00, 0.00 },
}

local GlobalColor -- defined below
-- r, g, b of a dispel type, for other files.
function ns.DebuffTypeColor(name) return GlobalColor(name) end
-- Colour of a dispel type (the game's, else ours).
function GlobalColor(name)
    local c = _G["DEBUFF_TYPE_" .. name:upper() .. "_COLOR"]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    local f = FALLBACK_COLORS[name]
    return f[1], f[2], f[3]
end

-- Colour curve for GetAuraDispelTypeColor (x = dispel type ID).
local function BuildCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then return nil end
    if curve.SetType and Enum and Enum.LuaCurveType then
        pcall(curve.SetType, curve, Enum.LuaCurveType.Step)
    end
    local okAll = pcall(function()
        local r, g, b = GlobalColor("None")
        curve:AddPoint(0, CreateColor(r, g, b, 1))
        for name, x in pairs(TYPE_IDS) do
            r, g, b = GlobalColor(name)
            curve:AddPoint(x, CreateColor(r, g, b, 1))
        end
    end)
    return okAll and curve or nil
end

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

-- A new debuff was learned.
function ns:OnDebuffLearned()
    watchDirty = true
    if ns.Engine and ns.Engine.SoundsChanged then ns.Engine:SoundsChanged() end
end

-- Before each full scan (out of combat): rebuild the list if needed.
local function CheckWatch()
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
                s.watchIcon = IconOf(aura)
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
        if event == "UNIT_SPELLCAST_SUCCEEDED" and ns.OnOwnCast then ns.OnOwnCast(spellID) end
        return
    end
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

-- Forgets verdicts of auras that are gone.
local function PruneVerdicts(unit, present)
    local c = verdicts[unit]
    if not c then return end
    for id in pairs(c) do
        if not (present and present[id]) then c[id] = nil end
    end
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
        -- a debuff the game never hides, covered in his group: the safety net works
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
    local ccSet, now -- crowd control among his debuffs: asked once, only for a covered one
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
            -- covered by another dispeller of his group: in the list, not yours yet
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

-- The (possibly secret) colour goes straight to the widget (via pcall).
local function PaintTexture(texture, color) texture:SetVertexColor(color.r, color.g, color.b, 1) end
local function PaintText(fs, color) fs:SetTextColor(color.r, color.g, color.b, color.a) end

-- Paints the colour of the unit's first curable debuff. True: the colour is final
-- for that debuff; false: a fallback, paint again next time.
function ns:ApplyDebuffColor(texture, unit, s)
    s = s or ns.state[unit]
    if s and s.watched and s.dispelName then
        -- never-secret debuff: its type is known
        local r, g, b = GlobalColor(s.dispelName)
        texture:SetVertexColor(r, g, b, 1)
        return true
    end
    if ns.curve and GetTypeColor and s and s.auraID then
        local ok, color = pcall(GetTypeColor, unit, s.auraID, ns.curve)
        if not ok then ns.Fail("C_UnitAuras.GetAuraDispelTypeColor", color) end
        if ok and color then
            if pcall(PaintTexture, texture, color) then return true end
        end
    end
    -- No curve or aura gone: type colour if known, else gold.
    local c = s and s.dispelName and FALLBACK_COLORS[s.dispelName]
    if c then
        texture:SetVertexColor(c[1], c[2], c[3], 1)
    else
        texture:SetVertexColor(1, 0.82, 0, 1)
    end
    return false
end

------------------------------------------------------------------------
-- "Which key?" hints (two-spell classes): one curve per slot maps each type to
-- white, alpha 1 if that slot cures it. The (secret) result goes to SetTextColor,
-- so the right "1"/"2" shows without reading the type.
------------------------------------------------------------------------
function ns:BuildSlotCurves()
    ns.slotCurves = nil
    local s = ns.spells
    if not (s and s.slot1 and s.slot2) then return end
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return end
    local curves = {}
    for i = 1, 2 do
        local slot = s["slot" .. i]
        local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
        if not ok or not curve then return end
        if curve.SetType and Enum and Enum.LuaCurveType then
            pcall(curve.SetType, curve, Enum.LuaCurveType.Step)
        end
        local okAll = pcall(function()
            curve:AddPoint(0, CreateColor(1, 1, 1, 0))
            for name, x in pairs(TYPE_IDS) do
                curve:AddPoint(x, CreateColor(1, 1, 1, (slot.types and slot.types[name]) and 1 or 0))
            end
        end)
        if not okAll then return end
        curves[i] = curve
    end
    ns.slotCurves = curves
end

-- Shows a square's "1"/"2" hints (font strings): only the key that cures the
-- debuff stays visible. False: fallback used, paint again next time.
function ns:ApplySlotHints(hint1, hint2, unit, s)
    local curves = ns.slotCurves
    if not curves or not s or not s.curable then
        hint1:Hide()
        hint2:Hide()
        return true
    end
    if s.watched and s.dispelName then
        for i = 1, 2 do
            local fs = (i == 1) and hint1 or hint2
            local slot = ns.spells["slot" .. i]
            fs:SetTextColor(1, 1, 1, (slot and slot.types and slot.types[s.dispelName]) and 1 or 0)
            fs:Show()
        end
        return true
    end
    local allDone = true
    for i = 1, 2 do
        local fs = (i == 1) and hint1 or hint2
        local done = false
        if GetTypeColor and s.auraID then
            local ok, color = pcall(GetTypeColor, unit, s.auraID, curves[i])
            if ok and color then
                done = pcall(PaintText, fs, color)
            end
        end
        if not done then
            -- Fallback: the type is readable.
            local slot = ns.spells["slot" .. i]
            local covers = s.dispelName and slot and slot.types and slot.types[s.dispelName]
            fs:SetTextColor(1, 1, 1, covers and 1 or 0)
            allDone = false
        end
        fs:Show()
    end
    return allDone
end

local wasCurable = {} -- unit -> GetTime() when it became curable

------------------------------------------------------------------------
-- Sharing the work (no double dispels)
------------------------------------------------------------------------
-- Every same-class Antidote computes the same assignment from the same data, with
-- no messages:
--   1. a dispeller with a debuff he can cure takes himself (not if crowd-controlled);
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

-- A free dispeller for this player, from his group first.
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
    local since = wasCurable[t.unit] or now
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
-- by an Antidote square, button or key), he is passed over for ABOLISH_WAIT
-- seconds: the spell removes one more debuff every 3 seconds, so two of its
-- ticks are covered, plus a second of margin. Out of combat the buff is
-- readable: if it is gone (dispelled by an enemy), he is offered again at once;
-- so is he if his readable debuff is of a type Abolish does not remove.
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
ns.curableSince = wasCurable

local backupTimer = false

-- What to read again: everyone (roster, combat, settings, every 0.5 s) or only
-- the players whose auras changed.
local dirtyAll, dirtyUnits = true, {}
local scannedSpells -- spells of the last full scan
local rechoose = false -- a backup delay is over: choose again

-- A backup delay is over.
local function BackupDue()
    backupTimer = false
    rechoose = true
end

-- Last player an Antidote button cast on (square, Quick dispel button, key).
local lastCastUnit, lastCastTime = nil, 0
-- An Antidote button cast on unit.
function ns:NoteCast(unit)
    if type(unit) == "string" and not issecret(unit) and ns.unitInfo[unit] then
        lastCastUnit, lastCastTime = unit, GetTime()
    end
end

-- "Target not in line of sight" right after an Antidote cast: pass him over.
local function OnUIError(_, _, message)
    if not lastCastUnit or issecret(message) or message ~= SPELL_FAILED_LINE_OF_SIGHT then return end
    local now = GetTime()
    if now - lastCastTime > LOS_WINDOW then return end
    losUntil[lastCastUnit] = now + LOS_SKIP
    lastCastUnit = nil
    rechoose = true -- choose again next tick, nothing to read
end
ns.losUntil = losUntil -- for the tests

-- Your own successful cast: an Abolish on the player an Antidote button just
-- cast on starts his wait.
local ABOLISH_CAST_WINDOW = 1.5 -- seconds between the click and the success
function ns.OnOwnCast(spellID)
    if not lastCastUnit or not ns.db or ns.db.abolishWait == false then return end
    local now = GetTime()
    if now - lastCastTime > ABOLISH_CAST_WINDOW then return end
    for _, r in ipairs(ns.spells and ns.spells.list or EMPTY) do
        if ABOLISH_KEYS[r.key] and r.id == spellID then
            local unit = lastCastUnit
            abolishUntil[unit] = { t = now + ABOLISH_WAIT, id = r.id, types = r.types }
            lastCastUnit = nil
            rechoose = true
            C_Timer.After(ABOLISH_WAIT + 0.05, function() rechoose = true end)
            if ns.RefreshSquareTip then ns:RefreshSquareTip() end
            return
        end
    end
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

    local nextInfo = ChooseNext()
    ns.nextUnit = nextInfo and nextInfo.unit or nil
    ns.nextInfo = nextInfo
    -- Backing someone up: choose again when the delay is over.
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
    CheckWatch()
    ns:UpdateCover() -- covered groups (Cover.lua): before the units, which use it
    for _, info in ipairs(ns.roster) do ns:ScanUnit(info) end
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
    local ok2, out = pcall(IsFilteredOut, unit, auraID, FilterString())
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
                local ids = AuraIDs(unit, "HARMFUL|DISPELLABLE", MAX_AURAS)
                for _, id in ipairs(ids or EMPTY) do
                    local key = unit .. ":" .. id
                    if not debugPending[key] then debugPending[key] = { unit = unit, id = id } end
                end
            end
        end
    end
    -- A friendly target outside the group is not watched: say so once.
    if UnitExists("target") and not inCombat then
        local okA, assist = pcall(UnitCanAssist, "player", "target")
        local tracked = false
        for _, info in ipairs(ns.roster) do
            local okU, same = pcall(UnitIsUnit, info.unit, "target")
            if okU and ns.SafeBool(same, false) then tracked = true break end
        end
        if okA and ns.SafeBool(assist, false) and not tracked then
            local ids = AuraIDs("target", FilterString(), 1)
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
-- for him (a count, "hidden" when the list is secret, "-" when the game refuses
-- the filter), and whether auras are secret right now. A line only when it
-- changes, and something is (or was) there or auras are secret.
local PROBE_FILTERS = { "HARMFUL", "HARMFUL|RAID", "HARMFUL|RAID_PLAYER_DISPELLABLE", "HARMFUL|DISPELLABLE" }
local probeLast = {} -- unit -> { line, any }
local function ProbeCount(unit, filter)
    if not GetIDs then return "-", false end
    local ok, ids = pcall(GetIDs, unit, filter, MAX_AURAS)
    if not ok then return "-", false end
    if issecret(ids) or (IsSecretTable and IsSecretTable(ids)) then return L.PROBE_HIDDEN, true end
    if type(ids) ~= "table" then return "0", false end
    local ok2, list, hidden = pcall(CopyIDs, ids, MAX_AURAS)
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
    local secret = AurasSecretNow()
    local line = L.DEBUG_PROBE:format(info.name or unit, secret and L.PROBE_YES or L.PROBE_NO,
        counts[1], counts[2], counts[3], counts[4])
    local last = probeLast[unit]
    if last and last.line == line then return end
    -- while auras are secret an empty answer is news too (the debuffs may be left out)
    if any or secret or (last and last.any) then ns.Print(line) end
    probeLast[unit] = { line = line, any = any }
end

-- Debug: checks the auras remembered during the fight.
local function DebugAfterCombat()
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

------------------------------------------------------------------------
-- Driver
------------------------------------------------------------------------
function ns:MarkDirty() dirtyAll = true end

-- Every unit token a group member (or his pet) can have.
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
-- never read). Non-group units are ignored.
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
    ns.curve = BuildCurve()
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
    ns:On("UI_ERROR_MESSAGE", OnUIError)
    ns:On("UNIT_SPELLCAST_START", OnCast)
    ns:On("UNIT_SPELLCAST_SUCCEEDED", OnCast)
    ns:On("PLAYER_ENTERING_WORLD", function()
        watchDirty = true -- another instance: its debuffs first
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
    DebugAfterCombat()
end
