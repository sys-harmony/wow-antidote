-- Antidote - Engine: squares coloured by the game when it hides debuffs from addons
-- Squares coloured by the game when it hides debuffs from addons (combat, as in
-- Midnight 12.1). Each square holds a Blizzard AuraContainer that lights a texture
-- with Antidote's colours and writes "1"/"2" from the debuff type; Antidote never
-- learns what it shows. Used only while Antidote is blind for that player.
-- Client rules:
--   * never create, enable or retarget a container in combat or during an
--     encounter (a client error no pcall catches);
--   * Forever: declare the slots, then the unit, then enable;
--   * frames are never freed: containers are parked and reused;
--   * aura buttons must not take the mouse; everything on them is built in
--     initializeFrame, before the game seals them.
-- Slots: slot 1 = what spell 1 cures, slot 2 = what only spell 2 cures, plus the
-- rest with /anti filter all (colour only). Option: the game also draws the
-- debuff's icon (AuraButton:SetIcon), inside a frame of colour.

local ADDON, ns = ...

local Engine = { built = 0 }
ns.Engine = Engine
local EMPTY_LIST = {}

local TEMPLATE = "CustomAuraContainerTemplate"
local TYPES = { "Magic", "Curse", "Disease", "Poison" }
local caps -- nil: not probed; true/false once probed out of combat

-- In combat or in an encounter: containers must not be touched.
local function Unsafe()
    if InCombatLockdown() then return true end
    if IsEncounterInProgress then
        local ok, yes = pcall(IsEncounterInProgress)
        if ok and yes and not ns.issecret(yes) then return true end
    end
    return false
end
Engine.Unsafe = Unsafe

-- Blizzard_AuraContainer may be load-on-demand.
local function LoadBlizzardAddOn()
    local api = C_AddOns
    local loaded = (api and api.IsAddOnLoaded) or IsAddOnLoaded
    local load = (api and api.LoadAddOn) or LoadAddOn
    if loaded then
        local ok, yes = pcall(loaded, "Blizzard_AuraContainer")
        if ok and yes then return end
    end
    if load then pcall(load, "Blizzard_AuraContainer") end
end

-- Whether this client offers AuraContainer (probed once, out of combat).
function Engine:Available()
    if caps ~= nil then return caps end
    if Unsafe() then return false end -- never cache an answer given in combat
    LoadBlizzardAddOn()
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, UIParent, TEMPLATE)
    caps = (ok and type(c) == "table" and type(c.AddAuraSlot) == "function"
        and type(c.SetUnit) == "function" and type(c.SetEnabled) == "function") and true or false
    if ok and type(c) == "table" then pcall(c.Hide, c) end -- the probe stays hidden (never freed)
    return caps
end

-- Filter of every slot: the same as out of combat (/anti filter), so a debuff
-- the game says you cannot remove never lights a square. Each slot also keeps
-- the dispel types it covers (candidateFilters).
local function ContainerFilter()
    return ns.FilterString and ns.FilterString() or "HARMFUL|RAID"
end

-- Slots of a square, from the spells and the filter.
local function Specs()
    local spells = ns.spells
    local s1, s2 = spells and spells.slot1, spells and spells.slot2
    if not s1 then return nil end
    local hints = (s2 ~= nil and s2 ~= s1) and true or false
    local specs, covered = {}, {}
    -- One slot for the types this spell cures (nil: every type left).
    local function Add(spell, hint)
        local set, n = {}, 0
        for _, t in ipairs(TYPES) do
            if not covered[t] and (spell == nil or (spell.types and spell.types[t])) then
                set[t], covered[t], n = true, true, n + 1
            end
        end
        if n > 0 then specs[#specs + 1] = { types = set, hint = hint } end
    end
    Add(s1, hints and "1" or nil)
    if s2 and s2 ~= s1 then Add(s2, "2") end
    if ns.cfg and ns.cfg.filterMode == "all" then Add(nil, nil) end -- what you cannot cure: colour only
    return specs
end

-- Text key of the slot layout, for the signature.
local function SpecsKey(specs)
    local parts = {}
    for i, spec in ipairs(specs) do
        local types = {}
        for _, t in ipairs(TYPES) do
            if spec.types[t] then types[#types + 1] = t end
        end
        parts[i] = table.concat(types, "+") .. "=" .. (spec.hint or "")
    end
    return table.concat(parts, ",")
end

-- The icon option, as a boolean.
local function IconOption()
    return (ns.db and ns.db.grid and ns.db.grid.debuffIcon) and true or false
end

-- Inset of the debuff icon in the aura buttons, or nil (option off).
local function IconInset(sq)
    return IconOption() and (sq.iconInset or 0) or nil
end

-- What is built into a container: size, filter, slots, icon. Not the unit
-- (SetUnit retargets a live container).
local function Signature(sq, specs)
    local w, h, inset = sq.engineW, sq.engineH, IconInset(sq)
    return ("%d:%d:%s:%s:%s"):format(math.floor((w or 0) * 100 + 0.5), math.floor((h or 0) * 100 + 0.5),
        ContainerFilter(), SpecsKey(specs), inset and math.floor(inset * 100 + 0.5) or "-")
end

local PRESERVE = (Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    and Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset) or 3

-- Called by the game once per aura button, before sealing it.
local function InitButton(b, w, h, spec, inset)
    pcall(b.SetMouseClickEnabled, b, false)
    pcall(b.SetMouseMotionEnabled, b, false)
    pcall(b.SetSize, b, w, h)
    local fill = b:CreateTexture(nil, "ARTWORK")
    fill:SetAllPoints(b)
    fill:SetColorTexture(1, 1, 1, 1)
    local options = { style = PRESERVE, showWhenHarmful = true, showWhenHelpful = false }
    if ns.curve then options.customDispelColorCurve = ns.curve end
    local okT, errT = pcall(b.AddDispelTypeTexture, b, fill, options)
    if not okT then ns.Fail("AuraButton:AddDispelTypeTexture", errT) end
    if inset then
        -- the game puts the debuff's icon here; the colour stays around it
        local icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
        icon:SetPoint("TOPLEFT", b, "TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset, inset)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local okI, errI = false, "no AuraButton:SetIcon"
        if b.SetIcon then okI, errI = pcall(b.SetIcon, b, icon) end
        if not okI then
            ns.Fail("AuraButton:SetIcon", errI)
            icon:Hide()
        end
    end
    if spec.hint then
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint(spec.hint == "1" and "BOTTOMLEFT" or "BOTTOMRIGHT", b, spec.hint == "1" and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -1)
        local map = {}
        for t in pairs(spec.types) do map[t] = spec.hint end
        local ok = false
        if b.SetDispelTypeText then
            local err
            ok, err = pcall(b.SetDispelTypeText, b, fs, { showWhenHarmful = true, customDispelTextMap = map })
            if not ok then ns.Fail("AuraButton:SetDispelTypeText", err) end
        end
        if not ok then fs:SetText(spec.hint) end -- fallback: the slot only holds these types
    end
end

-- Creates a square's container with its slots (out of combat).
local function Build(sq, specs, unit)
    local ok0, c = pcall(CreateFrame, "AuraContainer", nil, sq.engine, TEMPLATE)
    if not ok0 or not c then
        if not ok0 then ns.Fail("CreateFrame AuraContainer", c) end
        return nil
    end
    c:ClearAllPoints()
    c:SetAllPoints(sq.engine)
    local w, h, inset = sq.engineW or 0, sq.engineH or 0, IconInset(sq)
    local base = sq.engine:GetFrameLevel()
    local filter = ContainerFilter()
    for i, spec in ipairs(specs) do
        local ok, b = pcall(c.AddAuraSlot, c, "antidote" .. i, filter, {
            candidateFilters = { includeDispelTypes = spec.types },
            initializeFrame = function(button) InitButton(button, w, h, spec, inset) end,
        })
        if not ok then ns.Fail("AuraContainer:AddAuraSlot", b) end
        if ok and b then
            pcall(b.ClearAllPoints, b)
            pcall(b.SetAllPoints, b, sq.engine)
            pcall(b.SetFrameLevel, b, base + 10 - i) -- spell 1 above spell 2
        end
    end
    -- Forever: the unit after the slots, enabled last
    local okU, errU = pcall(c.SetUnit, c, unit)
    local okE, errE = true, nil
    if okU then okE, errE = pcall(c.SetEnabled, c, true) end
    if not okU or not okE then
        ns.Fail(okU and "AuraContainer:SetEnabled" or "AuraContainer:SetUnit", okU and errE or errU)
        pcall(c.SetEnabled, c, false)
        c:Hide()
        return nil
    end
    Engine.built = Engine.built + 1
    return c
end

-- Stops a container listening (kept for reuse).
local function Park(sq)
    local c = sq.engineC
    if not c or sq.engineParked then return end
    pcall(c.SetEnabled, c, false)
    sq.engineParked = true
    sq.engineUnit = nil
end

-- Binds a square's container to a unit (out of combat). unit nil: park it.
function Engine:Attach(sq, unit)
    if not sq.engine then return false end
    if not unit or (ns.db and ns.db.engine == false) then
        Park(sq)
        return true
    end
    if Unsafe() or not self:Available() then return false end
    local specs = Specs()
    if not specs or #specs == 0 then
        Park(sq)
        return false
    end
    local sig = Signature(sq, specs)
    local c = sq.engineC
    if c and sq.engineSig == sig then
        if sq.engineUnit ~= unit then
            if not pcall(c.SetUnit, c, unit) then return false end
            sq.engineUnit = unit
        end
        if sq.engineParked then
            if not pcall(c.SetEnabled, c, true) then return false end
            sq.engineParked = nil
        end
        return true
    end
    -- another configuration: park the old container, reuse a cached one or build
    sq.engineCache = sq.engineCache or {}
    if c then
        Park(sq)
        c:Hide()
        sq.engineCache[sq.engineSig] = c
        sq.engineC, sq.engineSig = nil, nil
    end
    local cached = sq.engineCache[sig]
    if cached then
        sq.engineCache[sig] = nil
        cached:Show()
        if not pcall(cached.SetUnit, cached, unit) or not pcall(cached.SetEnabled, cached, true) then
            cached:Hide()
            sq.engineCache[sig] = cached
            return false
        end
        c = cached
    else
        c = Build(sq, specs, unit)
        if not c then return false end
    end
    sq.engineC, sq.engineSig, sq.engineUnit, sq.engineParked = c, sig, unit, nil
    return true
end

-- The square keeps its unit ("target") but the unit is someone else now: the game
-- reads their debuffs again. Blizzard offers this call for target changes; it only
-- marks the container, so it is fine in combat.
function Engine:UnitChanged(sq)
    local c = sq.engineC
    if not c or sq.engineParked or not c.UpdateAllAuras then return end
    local ok, err = pcall(c.UpdateAllAuras, c)
    if not ok then ns.Fail("AuraContainer:UpdateAllAuras", err) end
end

-- Every square checks its container (spells, filter or sizes changed; out of combat).
function Engine:RefreshAll()
    if not ns.squares then return end
    for _, sq in ipairs(ns.squares) do
        self:Attach(sq, sq.unit)
    end
    ns:AttachOutside()
    Engine.spells, Engine.filter, Engine.icon = ns.spellsVersion, ns.cfg and ns.cfg.filterMode, IconOption()
end

-- On every grid repaint: if spells, filter or the icon option changed, rebuild
-- (after combat if needed).
function Engine:CheckConfig()
    if Engine.spells ~= ns.spellsVersion or Engine.filter ~= (ns.cfg and ns.cfg.filterMode)
        or Engine.icon ~= IconOption() then
        if Engine.spells ~= ns.spellsVersion then Engine:SoundsChanged() end
        Engine.spells, Engine.filter, Engine.icon = ns.spellsVersion, ns.cfg and ns.cfg.filterMode, IconOption()
        ns:RunOOC("engine-refresh", function() Engine:RefreshAll() end)
    end
end

-- Tests only: probe the client again.
function Engine:ResetProbe() caps = nil end

-- True when at least one square can show the game's colours now.
function Engine:Ready()
    if caps ~= true or (ns.db and ns.db.engine == false) then return false end
    for _, sq in ipairs(ns.squares or {}) do
        if sq.engineC and not sq.engineParked then return true end
    end
    return false
end

-- Once per session, when the game hides debuffs but no square can show its
-- colours (client without AuraContainer, or containers that failed to build).
function Engine:WarnIfBlind()
    if self.warned or (ns.db and ns.db.engine == false) then return end
    if not (ns.gridFrame and ns.gridFrame:IsShown()) or self:Ready() then return end
    self.warned = true
    ns.Print(ns.L.ENGINE_MISSING)
end

-- /anti engine on|off: the off switch, in case the client behaves otherwise.
function Engine:SetEnabled(on)
    ns.db.engine = on and true or false
    ns.Print(on and ns.L.ENGINE_ON or ns.L.ENGINE_OFF)
    ns:RunOOC("engine-refresh", function() Engine:RefreshAll() end)
    Engine:SoundsChanged()
    if ns.UpdateGridVisuals then ns:UpdateGridVisuals(true) end
end

-- For /anti status: available, and squares with an active container.
function Engine:Status()
    local n = 0
    for _, sq in ipairs(ns.squares or {}) do
        if sq.engineC and not sq.engineParked then n = n + 1 end
    end
    return caps, n
end

------------------------------------------------------------------------
-- Sounds played by the game (C_UnitAuras.AddAuraSound: one unit, one spell, one
-- file). Antidote cannot ring while blind, so it registers every known debuff
-- (Known.lua) of a type you cure, for each player: the urgent tone for tanks and
-- healers. The never-secret ones Antidote watches ring through its own alert
-- instead, and ignored ones (for that player's class) not at all. Registered out
-- of combat only, SOUND_BUDGET game calls per frame; 3 s throttle; your own sound
-- file if you chose one. With covered groups (Cover.lua), not for the types
-- another class covers then.
------------------------------------------------------------------------
local SOUND_BUDGET = 300
local SOUND_ALERT = "Interface\\AddOns\\Antidote\\Sounds\\alert.ogg"
local SOUND_URGENT = "Interface\\AddOns\\Antidote\\Sounds\\urgent.ogg"
local soundHandles = {} -- unit -> { file = sound, [spellID] = handle (false: refused) }
local soundList, soundSet = {}, {}
local soundPending, soundJob = false, false
Engine.soundSpells, Engine.soundPlayers, Engine.soundCount, Engine.soundHandles = 0, 0, 0, soundHandles

-- The game declares auras secret right now.
local function AurasSecretNow()
    local f = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if not f then return false end
    local ok, v = pcall(f)
    return (ok and not ns.issecret(v) and v) and true or false
end

-- Known debuffs of a type you cure, the ones Antidote watches aside (sorted).
function Engine:SoundSpellList()
    wipe(soundList)
    local store = ns.known
    local cured = ns.spells and ns.spells.best
    if not store or not cured then return soundList end
    local never = (Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret) or 0
    local watched = {}
    for _, id in ipairs(ns.watchList or EMPTY_LIST) do watched[id] = true end
    for id, e in pairs(store) do
        if cured[e.t] and not (e.s == never and watched[id]) then soundList[#soundList + 1] = id end
    end
    table.sort(soundList)
    return soundList
end

-- Not for this player: a type another class covers, or a debuff ignored for their
-- class (Ignore.lua).
local function Unwanted(info, id, e, skip)
    if skip and skip[e.t] then return true end
    return ns.IgnoreEntryFor and ns:IgnoreEntryFor(id, e.n or ns:KnownName(id), info.class) ~= nil
end

-- Types another class covers for this player (covered groups), or nil.
local function CoveredTypes(info, cover)
    if not cover then return nil end
    local set
    for _, t in ipairs(TYPES) do
        if ns:CoverOf(info, t) then
            set = set or {}
            set[t] = true
        end
    end
    return set
end

local function Continue()
    soundJob = false
    Engine:RefreshSounds()
end

-- Brings the game's registrations up to date: new ones first, then the old ones
-- go (no gap); SOUND_BUDGET calls, then the rest on the next frame.
function Engine:RefreshSounds()
    soundPending = false
    local api = C_UnitAuras
    local add, remove = api and api.AddAuraSound, api and api.RemoveAuraSound
    if not add or not remove then return end
    if Unsafe() or AurasSecretNow() then
        self:SoundsChanged(5) -- not now: retry in a few seconds
        return
    end
    local spells = EMPTY_LIST
    if ns.db.sound and ns.db.engine ~= false then spells = self:SoundSpellList() end
    wipe(soundSet)
    for _, id in ipairs(spells) do soundSet[id] = true end
    local file = ns.db.soundChoice == "file" and ns.db.soundFile or nil
    local cover = ns.CoverActive and ns:CoverActive()
    local store = ns.known or EMPTY_LIST
    local trigger = (Enum and Enum.UnitAuraSoundTrigger and Enum.UnitAuraSoundTrigger.Added) or 0
    local calls, players = 0, 0
    local wanted = {} -- unit -> roster info
    if #spells > 0 then
        for _, info in ipairs(ns.roster or EMPTY_LIST) do
            if not info.isPet then
                wanted[info.unit] = info
                players = players + 1
            end
        end
    end
    for unit, info in pairs(wanted) do
        local urgent = info.tier == "TANK" or info.tier == "HEALER"
        local f = file or (urgent and SOUND_URGENT or SOUND_ALERT)
        local h = soundHandles[unit]
        if h and h.file ~= f then
            -- another tone for this player (role, file): registered again
            for id, handle in pairs(h) do
                if id ~= "file" and handle then pcall(remove, handle) calls = calls + 1 end
            end
            h = nil
        end
        if not h then
            h = { file = f }
            soundHandles[unit] = h
        end
        local skip = CoveredTypes(info, cover)
        for _, id in ipairs(spells) do
            if h[id] == nil and not Unwanted(info, id, store[id], skip) then
                if calls >= SOUND_BUDGET then
                    if not soundJob then soundJob = true C_Timer.After(0, Continue) end
                    return
                end
                local sound = { unitToken = unit, spellID = id, outputChannel = "Master", throttleSeconds = 3 }
                if type(f) == "number" then sound.soundFileID = f else sound.soundFileName = f end
                local ok, handle = pcall(add, trigger, sound)
                calls = calls + 1
                if not ok then ns.Fail("C_UnitAuras.AddAuraSound", handle) end
                h[id] = (ok and handle) or false -- refused: not asked again for this player
            end
        end
    end
    local count = 0
    for unit, h in pairs(soundHandles) do
        local info = wanted[unit]
        local skip = info and CoveredTypes(info, cover)
        for id, handle in pairs(h) do
            if id ~= "file" then
                local e = store[id]
                if not info or not soundSet[id] or not e or Unwanted(info, id, e, skip) then
                    if calls >= SOUND_BUDGET then
                        if not soundJob then soundJob = true C_Timer.After(0, Continue) end
                        return
                    end
                    if handle then pcall(remove, handle) calls = calls + 1 end
                    h[id] = nil
                elseif handle then
                    count = count + 1
                end
            end
        end
        if not info then soundHandles[unit] = nil end
    end
    Engine.soundSpells, Engine.soundPlayers, Engine.soundCount = #spells, players, count
end

-- Group, known debuffs, spells or sound settings changed: register again shortly.
function Engine:SoundsChanged(delay)
    if soundPending then return end
    soundPending = true
    C_Timer.After(delay or 1, function() Engine:RefreshSounds() end)
end
