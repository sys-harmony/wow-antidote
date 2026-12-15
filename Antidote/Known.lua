-- Antidote - Known: known dispellable debuffs: learned here, received, built in
-- Known dispellable debuffs (ns.known: spell ID -> entry), from three sources:
--   * built in (KnownData.lua);
--   * seen here: any debuff of the four types the game shows on a group member,
--     whatever your class cures (a priest also learns curses, for the mages),
--     saved for every character (AntidoteDB.learned);
--   * received from the group's other Antidotes (r: not seen here yet), used
--     once two different players sent it with the same type. Until then it is
--     pending (w = witnesses): no sound, not followed, not passed on.
-- The game plays a sound for the known ones in combat (Engine.lua); Antidote
-- follows the never-secret ones in combat (Scanner.lua). Nothing is learned while
-- the game hides auras (in combat): their spell is secret then.
-- Entry: t = type, n = name, z = instance ID, at = last seen (time()), s / c =
-- aura / cast secrecy (asked locally), cc = crowd control, r = received,
-- w = witnesses while pending (player key -> type letter), q = last asked about
-- (time()), shipped = built in (never saved). Seen here, the game's word wins:
-- a pending or received debuff becomes your own, or is dropped if the game shows
-- it without a dispel type.
--
-- Sharing (prefix "AntidoteK"), group channel only, sent out of combat:
--   E1:<entries>                           new entries seen here, extras, answers
--   D1:<count>:<n.h>,... (16 buckets)      hello: what I know (count, hash per bucket)
--   R1:<count>:<n.h>,...                   the same, answering a hello that differs
--   B1:<round>:<bucket>:<i>:<n>:<entries>  every entry I know in one bucket, or
--                                          in several small ones ("3.7.12", 1 part)
--   Q1:<witness>:<ids>                     who else knows these? (pending, heard
--                                          from <witness> only; base-36 deltas)
-- entry = <spellID><M|C|D|P>[<instanceID>], lower case letter: crowd control.
-- Someone joins: they say hello with their digest, those who differ answer with
-- theirs; the one who knows most sends the buckets that differ (not what went
-- over the channel since), the others then send only what it left out. New
-- debuffs seen here are sent at once. What arrives from one player only is then
-- asked about (Q1); one other player who knows it answers (E1). Only known
-- entries are sent; a digest also counts the pending ones whose witness is in
-- the group, so they are not sent again and again.

local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

local LEARN_MAX = 2000 -- saved entries
local MAX_WITNESSES = 4 -- kept per pending debuff
local PENDING_DAYS = 30 -- a pending debuff nobody confirms is then forgotten

local LETTER = { Magic = "M", Curse = "C", Disease = "D", Poison = "P" }
local TYPE_OF = { M = "Magic", C = "Curse", D = "Disease", P = "Poison" }
local TYPE_NUM = { Magic = 1, Curse = 2, Disease = 3, Poison = 4 }
ns.KNOWN_TYPES = { "Magic", "Curse", "Disease", "Poison" }

local GetByID = C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID
local Secrets = C_Secrets
local SpellAPI = C_Spell

local known = {}
ns.known = known
local pending = {} -- spell ID -> saved entry received from one player only (w)
local savedCount = 0 -- entries in AntidoteDB.learned (known and pending)

-- Shared with KnownNet.lua, the network half of this module. digestDirty: the
-- digest of what is known must be computed again.
local K = { pending = pending, LETTER = LETTER, TYPE_OF = TYPE_OF, TYPE_NUM = TYPE_NUM,
    MAX_WITNESSES = MAX_WITNESSES, digestDirty = true }
ns.knownCore = K

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------
local function Now() return (time and time()) or 0 end

-- Secrecy level of a spell (asked locally), or nil.
local function Secrecy(fn, id)
    if not fn then return nil end
    local ok, v = pcall(fn, id)
    if ok and not issecret(v) and type(v) == "number" then return v end
    return nil
end

-- Plain answer of a spell query (true/false), nil if unknown.
local function SpellBool(fn, id)
    if not fn then return nil end
    local ok, v = pcall(fn, id)
    if not ok or issecret(v) or v == nil then return nil end
    return v and true or false
end

-- Current instance ID, or nil.
local function InstanceID()
    if not GetInstanceInfo then return nil end
    local ok, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if ok and type(id) == "number" and not issecret(id) then return id end
    return nil
end

-- The secrecy the game gives the spell, asked here (never trusted from others).
local function Fill(e, id)
    e.s = Secrecy(Secrets and Secrets.GetSpellAuraSecrecy, id)
    e.c = Secrecy(Secrets and Secrets.GetSpellCastSecrecy, id)
end

-- Spell name in the client's language, or nil.
function ns:KnownName(id)
    local e = known[id]
    if e and e.n then return e.n end
    local fn = SpellAPI and SpellAPI.GetSpellName
    if not fn then return nil end
    local ok, n = pcall(fn, id)
    if ok and type(n) == "string" and not issecret(n) and n ~= "" then
        if e then e.n = n end
        return n
    end
    return nil
end

-- Built-in entry of a spell, or nil.
local function Shipped(id)
    local d = ns.KNOWN_DATA and ns.KNOWN_DATA[id]
    local t = type(d) == "table" and d[1] or d
    if not TYPE_NUM[t] then return nil end
    local e = { t = t, z = type(d) == "table" and tonumber(d[2]) or nil, shipped = true }
    Fill(e, id)
    e.cc = SpellBool(SpellAPI and SpellAPI.IsSpellCrowdControl, id) or nil
    return e
end

-- Witnesses of a pending entry, cleaned (key -> type letter); false if none left.
local function CleanWitnesses(e)
    if type(e.w) ~= "table" then return false end
    local n = 0
    for key, l in pairs(e.w) do
        if type(key) ~= "string" or key == "" or not TYPE_OF[l] or n >= MAX_WITNESSES then
            e.w[key] = nil
        else
            n = n + 1
        end
    end
    return n > 0
end

-- Saved entries, then built-in ones (Core.lua, once the saved variables are in).
-- Broken entries, pending ones nobody confirmed in PENDING_DAYS, and pending ones
-- built in since are dropped.
function ns:BuildKnown()
    wipe(known)
    wipe(pending)
    savedCount = 0
    local store, oldest, drop = ns.learned or {}, Now() - PENDING_DAYS * 86400, {}
    local shipped = ns.KNOWN_DATA or {}
    for id, e in pairs(store) do
        if type(id) ~= "number" or type(e) ~= "table" or not TYPE_NUM[e.t] then
            drop[#drop + 1] = id
        elseif e.w ~= nil then
            if CleanWitnesses(e) and type(e.at) == "number" and e.at >= oldest and not shipped[id] then
                pending[id] = e
                savedCount = savedCount + 1
            else
                drop[#drop + 1] = id
            end
        else
            known[id] = e
            savedCount = savedCount + 1
        end
    end
    for _, id in ipairs(drop) do store[id] = nil end
    for id in pairs(shipped) do
        if type(id) == "number" and not known[id] then known[id] = Shipped(id) end
    end
    K.digestDirty = true
    if ns.OnDebuffLearned then ns:OnDebuffLearned() end -- watch list and sounds
end

-- Too many saved entries (a debuff seen here when full): pending ones go first,
-- then received ones, then the oldest.
local function Evict()
    local store = ns.learned
    while savedCount > LEARN_MAX do
        local oldID, oldAt, oldRank
        for id, e in pairs(store) do
            local rank, at = (e.w and 0) or (e.r and 1) or 2, e.at or 0
            if not oldID or rank < oldRank or (rank == oldRank and at < oldAt) then oldID, oldAt, oldRank = id, at, rank end
        end
        if not oldID then return end
        store[oldID] = nil
        savedCount = savedCount - 1
        if pending[oldID] then
            pending[oldID] = nil
        else
            known[oldID] = Shipped(oldID)
        end
        K.digestDirty = true
    end
end

-- A received or pending debuff the game shows without a dispel type: dropped.
local function Refute(id)
    local store = ns.learned
    local e = store and store[id]
    if not e or not (e.w or e.r) then return end
    store[id] = nil
    savedCount = savedCount - 1
    if pending[id] then
        pending[id] = nil
    else
        known[id] = Shipped(id)
        if ns.OnDebuffLearned then ns:OnDebuffLearned(id) end
    end
    K.digestDirty = true
end

-- A pending entry becomes usable (confirmed by a second player, or seen here).
local function Usable(id, e)
    e.w, e.q = nil, nil
    pending[id] = nil
    known[id] = e
    Fill(e, id)
    if not e.cc then e.cc = SpellBool(SpellAPI and SpellAPI.IsSpellCrowdControl, id) or nil end
    if not e.n then ns:KnownName(id) end
    K.digestDirty = true
    if ns.OnDebuffLearned then ns:OnDebuffLearned(id) end
end

-- New saved entry.
local function Add(id, t, z, name, cc, received)
    local store = ns.learned
    if not store then return nil end
    local e = { t = t, n = name, z = z, at = Now(), cc = cc or nil, r = received or nil }
    Fill(e, id)
    if store[id] == nil then savedCount = savedCount + 1 end
    store[id] = e
    known[id] = e
    if not e.n then ns:KnownName(id) end
    K.digestDirty = true
    if savedCount > LEARN_MAX then Evict() end
    if ns.OnDebuffLearned then ns:OnDebuffLearned(id) end
    return e
end

local function Sharing() return ns.db and ns.db.shareLearned ~= false end

-- A debuff received from one player only: saved, waiting for a second one.
local function AddPending(id, e)
    ns.learned[id] = e
    savedCount = savedCount + 1
    pending[id] = e
end

K.Now, K.SpellBool, K.Sharing, K.Usable, K.AddPending = Now, SpellBool, Sharing, Usable, AddPending
function K.Full() return savedCount >= LEARN_MAX end

------------------------------------------------------------------------
-- Learning (out of combat: every harmful aura of a group member, new ones only)
------------------------------------------------------------------------
-- A debuff the game shows on a group member (Scanner.lua calls it too).
-- dn: its type, when already read.
function ns:LearnDebuff(unit, auraID, spellId, name, dn)
    local store = ns.learned
    if not store or issecret(spellId) or type(spellId) ~= "number" then return end
    if dn == nil and GetByID and unit and auraID then
        local ok, aura = pcall(GetByID, unit, auraID)
        if ok and type(aura) == "table" and not issecret(aura) then dn = aura.dispelName end
    end
    if issecret(dn) or not LETTER[dn] then dn = nil end
    if issecret(name) or type(name) ~= "string" then name = nil end
    local e = store[spellId]
    if e and e.w then
        -- pending: seen here, it is your own now, with the game's type
        if not dn then return end
        e.t, e.r, e.at = dn, nil, Now()
        e.n = name or e.n
        e.z = e.z or InstanceID()
        Usable(spellId, e)
        K.Push(spellId) -- a first-hand report: the others may have it pending
        return
    end
    if e then
        e.at = Now()
        if dn then
            e.r = nil -- seen here now
            if e.t ~= dn then
                -- received with another type: the game's word wins
                e.t, K.digestDirty = dn, true
                if ns.OnDebuffLearned then ns:OnDebuffLearned(spellId) end
            end
        end
        return
    end
    if not dn then return end
    local k = known[spellId]
    if k and k.t == dn then return end -- built in already
    Add(spellId, dn, InstanceID(), name, k and k.cc, false)
    if not k then K.Push(spellId) end
end

local seenAuras = {} -- unit -> { [auraInstanceID] = pass }: read once each
local pass = 0

-- Every harmful aura of a unit not read yet.
local function LearnUnit(unit)
    local ids = ns.AuraIDs and ns.AuraIDs(unit, "HARMFUL", 40)
    if not ids then return end -- hidden or no API
    pass = pass + 1
    local cache = seenAuras[unit]
    if not cache then cache = {} seenAuras[unit] = cache end
    for _, id in ipairs(ids) do
        local read = cache[id] ~= nil
        if not read and GetByID then
            local ok, aura = pcall(GetByID, unit, id)
            if ok and type(aura) == "table" and not issecret(aura) then
                local sp, dn = aura.spellId, aura.dispelName
                -- secret values: read again later (the end of the fight reads everyone)
                if not issecret(sp) and not issecret(dn) then
                    read = true
                    if LETTER[dn] then
                        ns:LearnDebuff(unit, id, sp, aura.name, dn)
                    elseif type(sp) == "number" then
                        Refute(sp) -- no dispel type: what others said was wrong
                    end
                end
            end
        end
        if read then cache[id] = pass end
    end
    for id, p in pairs(cache) do
        if p ~= pass then cache[id] = nil end
    end
end

local learnDirty, learnAll, learnTimer, learnTries = {}, true, false, 0

-- The game hides auras right now.
local function AurasSecret()
    local f = Secrets and Secrets.ShouldAurasBeSecret
    if not f then return false end
    local ok, v = pcall(f)
    return ok and (issecret(v) or v == true)
end

local LearnSoon
local function LearnDue()
    learnTimer = false
    if not ns.db or not ns.learned then return end
    if AurasSecret() then
        -- just out of combat, the game may still hide them a moment
        if not InCombatLockdown() and learnTries < 10 then
            learnTries = learnTries + 1
            LearnSoon(1)
        end
        return
    end
    learnTries = 0
    if learnAll then
        learnAll = false
        wipe(learnDirty)
        for _, info in ipairs(ns.roster or {}) do LearnUnit(info.unit) end
    else
        for unit in pairs(learnDirty) do
            if ns.unitInfo and ns.unitInfo[unit] then LearnUnit(unit) end
        end
        wipe(learnDirty)
    end
end

LearnSoon = function(delay)
    if learnTimer then return end
    learnTimer = true
    C_Timer.After(delay or 0.2, LearnDue)
end

-- UNIT_AURA (payload never read).
local function OnAura(_, unit)
    if issecret(unit) or type(unit) ~= "string" then
        learnAll = true
    else
        local u = (ns.unitInfo and ns.unitInfo[unit] and unit) or (ns.unitAlias and ns.unitAlias[unit])
        if not u then return end
        learnDirty[u] = true
    end
    -- a fight where the game hides auras: read at its end (PLAYER_REGEN_ENABLED)
    if InCombatLockdown() and ns.secretFight == true then return end
    LearnSoon()
end

------------------------------------------------------------------------
-- Status, commands, export
------------------------------------------------------------------------
-- Counts: total, seen, received, shipped, readable (never secret), cast, per type.
function ns:KnownCounts()
    local never = (Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret) or 0
    local c = { total = 0, seen = 0, received = 0, shipped = 0, readable = 0, cast = 0, pending = 0,
        Magic = 0, Curse = 0, Disease = 0, Poison = 0 }
    for _ in pairs(pending) do c.pending = c.pending + 1 end
    for _, e in pairs(known) do
        c.total = c.total + 1
        if e.shipped then c.shipped = c.shipped + 1 elseif e.r then c.received = c.received + 1 else c.seen = c.seen + 1 end
        c[e.t] = c[e.t] + 1
        if e.s == never then c.readable = c.readable + 1 end
        if e.c == never then c.cast = c.cast + 1 end
    end
    return c
end

function ns:KnownStatusLines()
    local c = ns:KnownCounts()
    local lines = { L.STATUS_LEARNED:format(c.total, c.seen, c.received, c.shipped, c.readable, c.cast) }
    if c.pending > 0 then lines[#lines + 1] = L.LEARN_PENDING:format(c.pending) end
    if not Sharing() then
        lines[#lines + 1] = L.STATUS_LEARN_SHARE_OFF
    else
        lines[#lines + 1] = L.STATUS_LEARN_SHARE:format(ns:KnownPeers())
    end
    return lines
end

-- /anti learned
function ns:PrintKnown()
    local c = ns:KnownCounts()
    local types = {}
    for _, t in ipairs(ns.KNOWN_TYPES) do types[#types + 1] = (L["TYPE_" .. t] or t) .. " " .. c[t] end
    ns.Print(L.LEARNED_SUMMARY:format(c.total, table.concat(types, ", "), c.seen, c.received, c.shipped))
    if c.pending > 0 then ns.Print(L.LEARN_PENDING:format(c.pending)) end
    ns.Print(Sharing() and L.STATUS_LEARN_SHARE:format(ns:KnownPeers()) or L.STATUS_LEARN_SHARE_OFF)
end

-- /anti learned share on|off
function ns:SetLearnShare(on)
    ns.db.shareLearned = on and true or false
    ns.Print(on and L.LEARN_SHARE_ON or L.LEARN_SHARE_OFF)
    K.SharingChanged(on)
    if on then ns:KnownRosterChanged() end
    if ns.RefreshConfigIfShown then ns:RefreshConfigIfShown() end
end

-- Name of an instance, or nil.
local function ZoneName(z)
    if not GetRealZoneText or not z then return nil end
    local ok, name = pcall(GetRealZoneText, z)
    if ok and type(name) == "string" and not issecret(name) and name ~= "" then return name end
    return nil
end

-- Lines for KnownData.lua: the debuffs not built in (all: every known one).
function ns:KnownExportText(all)
    local ids = {}
    for id, e in pairs(known) do
        if all or not e.shipped then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local lines, seen, received = {}, 0, 0
    for _, id in ipairs(ids) do
        local e = known[id]
        if e.shipped then
        elseif e.r then received = received + 1 else seen = seen + 1 end
        local where = ZoneName(e.z)
        local note = (ns:KnownName(id) or "?") .. (where and (", " .. where) or "")
            .. (e.r and " (received)" or "") .. (e.shipped and " (built in)" or "")
        note = note:gsub("[%c]", " ")
        lines[#lines + 1] = ("\t[%d] = { %q%s }, -- %s"):format(id, e.t, e.z and (", " .. e.z) or "", note)
    end
    local date = (date and date("%Y-%m-%d")) or "?"
    table.insert(lines, 1, ("\t-- Antidote %s, %s: %d debuffs, %d seen here, %d received"):format(
        tostring(ns.VERSION), date, #ids, seen, received))
    return table.concat(lines, "\n"), #ids
end

local exportFrame

-- The copy window (learned debuffs, /anti log): a read-only text box to copy from.
local function BuildExport()
    local f = CreateFrame("Frame", "AntidoteExport", UIParent, "ButtonFrameTemplate")
    f:SetSize(560, 420)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    for _, fn in ipairs({ ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideAttic, ButtonFrameTemplate_HideButtonBar }) do
        if fn then pcall(fn, f) end
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "AntidoteExport") end
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -32)
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -32)
    hint:SetJustifyH("LEFT")
    if hint.SetMaxLines then hint:SetMaxLines(2) end
    hint:SetWordWrap(true)
    f.hint = hint
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -62)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 16)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    if ChatFontNormal then box:SetFontObject(ChatFontNormal) end
    box:SetWidth(500)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- read only: an edit puts the list back
    box:SetScript("OnTextChanged", function(self, user)
        if user and f.text then
            self:SetText(f.text)
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(box)
    f.box = box
    return f
end

-- Shows a text in the copy window, selected.
function ns:ShowCopyWindow(text, title, hint)
    exportFrame = exportFrame or BuildExport()
    if exportFrame.SetTitle then pcall(exportFrame.SetTitle, exportFrame, L.TITLE .. " - " .. title) end
    exportFrame.hint:SetText(hint)
    exportFrame.text = text
    exportFrame.box:SetText(text)
    exportFrame:Show()
    exportFrame.box:SetFocus()
    exportFrame.box:HighlightText()
end

-- /anti learned export [all]
function ns:ShowKnownExport(all)
    local text, n = ns:KnownExportText(all)
    if n == 0 then
        ns.Print(L.EXPORT_EMPTY)
        return
    end
    ns:ShowCopyWindow(text, L.EXPORT_TITLE, L.EXPORT_HINT)
    ns.Print(L.EXPORT_SHOWN:format(n))
end

------------------------------------------------------------------------
function ns:InitKnown()
    ns:On("UNIT_AURA", OnAura)
    ns:On("PLAYER_REGEN_ENABLED", function()
        learnAll = true
        LearnSoon(0.5)
    end)
    ns:On("PLAYER_ENTERING_WORLD", function()
        wipe(seenAuras)
        learnAll = true
        LearnSoon(1)
    end)
    K.InitNet() -- after the handlers above: what is learned goes out first
end

-- Scanner.lua: the group changed.
function ns:KnownRosterChanged()
    wipe(seenAuras)
    learnAll = true
    LearnSoon(0.5)
    K.digestDirty = true -- the pending entries whose witness is in the group
    K.NetRosterChanged()
end

-- For the tests.
ns.KnownInternals = { LearnUnit = LearnUnit, MAX = LEARN_MAX, pending = pending, PENDING_DAYS = PENDING_DAYS }
