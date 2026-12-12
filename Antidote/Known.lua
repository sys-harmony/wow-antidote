-- Antidote - Known.lua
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
-- Someone joins: he says hello with his digest, those who differ answer with
-- theirs; the one who knows most sends the buckets that differ (not what went
-- over the channel since), the others then send only what it left out. New
-- debuffs seen here are sent at once. What arrives from one player only is then
-- asked about (Q1); one other player who knows it answers (E1). Only known
-- entries are sent; a digest also counts the pending ones whose witness is in
-- the group, so they are not sent again and again.

local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

local PREFIX = "AntidoteK"
local LEARN_MAX = 2000 -- saved entries
local BUCKETS = 16
local MAX_TEXT = 250 -- the game's limit is 255
local SEND_GAP = 1.0 -- seconds between two messages (after a burst of SEND_BURST)
local SEND_BURST = 3
local COLLECT = 6 -- seconds to gather the answers before comparing
local WAIT_DUMP = 40 -- seconds to wait for the buckets of the one who knows most
local MAX_ID = 99999999
local MAX_ENTRIES = 60 -- per message: more cannot fit
local WITNESSES = 2 -- different players before a received debuff is used
local MAX_WITNESSES = 4 -- kept per pending debuff
local PENDING_DAYS = 30 -- a pending debuff nobody confirms is then forgotten
local ASK_AGAIN = 1800 -- seconds before asking the same players about a pending debuff again
local ASK_DELAY = 8 -- seconds to gather new pending debuffs before asking
local MAX_ASK = 120 -- ids per question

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
local digest, digestDirty = nil, true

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
    digestDirty = true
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
        digestDirty = true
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
    digestDirty = true
end

-- A pending entry becomes usable (confirmed by a second player, or seen here).
local function Usable(id, e)
    e.w, e.q = nil, nil
    pending[id] = nil
    known[id] = e
    Fill(e, id)
    if not e.cc then e.cc = SpellBool(SpellAPI and SpellAPI.IsSpellCrowdControl, id) or nil end
    if not e.n then ns:KnownName(id) end
    digestDirty = true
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
    digestDirty = true
    if savedCount > LEARN_MAX then Evict() end
    if ns.OnDebuffLearned then ns:OnDebuffLearned(id) end
    return e
end

local function Sharing() return ns.db and ns.db.shareLearned ~= false end

------------------------------------------------------------------------
-- Sending (one message per SEND_GAP after a short burst; held in combat)
------------------------------------------------------------------------
local queue = {}
local tokens, lastPump = SEND_BURST, 0
local pumpTimer = false

-- "sent", "wait" (later) or "drop".
local function SendText(text)
    local channel = ns.GroupChannel and ns.GroupChannel()
    if not channel or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "drop" end
    if ns.CanSendAddon and not ns.CanSendAddon() then return "wait" end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, channel)
    if not ok then
        ns.Fail("C_ChatInfo.SendAddonMessage", result)
        return "wait"
    end
    if result == nil or result == true or result == 0 then return "sent" end
    return "wait" -- throttled or locked down
end

local Pump
local function PumpLater(delay)
    if pumpTimer then return end
    pumpTimer = true
    C_Timer.After(delay, Pump)
end

Pump = function()
    pumpTimer = false
    if #queue == 0 then return end
    if not IsInGroup() or not Sharing() then wipe(queue) return end
    local now = GetTime()
    tokens = math.min(SEND_BURST, tokens + (now - lastPump) / SEND_GAP)
    lastPump = now
    while #queue > 0 and tokens >= 1 do
        local r = SendText(queue[1])
        if r == "wait" then
            tokens = 0
            -- combat: the end of combat sends them; otherwise try again shortly
            if not InCombatLockdown() then PumpLater(2) end
            return
        end
        table.remove(queue, 1)
        if r == "sent" then tokens = tokens - 1 end
    end
    if #queue > 0 then PumpLater(SEND_GAP) end
end

local function Enqueue(text)
    if #queue >= 400 then return end -- something is wrong: drop rather than flood
    queue[#queue + 1] = text
    PumpLater(0)
end

-- One entry as text.
local function EntryText(id, e)
    local l = LETTER[e.t]
    if e.cc then l = l:lower() end
    return tostring(id) .. l .. (e.z and tostring(e.z) or "")
end

-- Entries as comma lists of at most room characters each (at least one list).
local function Chunks(ids, room)
    local out, parts, size = {}, {}, 0
    for _, id in ipairs(ids) do
        local e = known[id]
        if e then
            local t = EntryText(id, e)
            if #parts > 0 and size + 1 + #t > room then
                out[#out + 1] = table.concat(parts, ",")
                parts, size = {}, 0
            end
            size = size + #t + (#parts > 0 and 1 or 0)
            parts[#parts + 1] = t
        end
    end
    if #parts > 0 or #out == 0 then out[#out + 1] = table.concat(parts, ",") end
    return out
end

local recent = {} -- spell ID -> when it went over the channel (sent or received)
local reports = {} -- spell ID -> { [player key] = when he sent it }

------------------------------------------------------------------------
-- Group members
------------------------------------------------------------------------
local function MyKey() return ns.NameKey((ns.UnitFullName("player"))) end

local function InGroup(key)
    for _, info in ipairs(ns.roster or {}) do
        if not info.isPet and info.key == key then return true end
    end
    return false
end

-- Keys of the group's players (not pets).
local function GroupKeys()
    local set = {}
    for _, info in ipairs(ns.roster or {}) do
        if not info.isPet and info.key then set[info.key] = true end
    end
    return set
end

-- An entry went over the channel, sent by key.
local function Heard(id, key, now)
    recent[id] = now
    local r = reports[id]
    if not r then r = {} reports[id] = r end
    r[key] = now
end

-- Sends entries (E messages).
local function SendEntries(ids)
    if #ids == 0 then return end
    local now, me = GetTime(), MyKey() or "?"
    for _, id in ipairs(ids) do Heard(id, me, now) end
    for _, text in ipairs(Chunks(ids, MAX_TEXT - 3)) do Enqueue("E1:" .. text) end
end

------------------------------------------------------------------------
-- Learning (out of combat: every harmful aura of a group member, new ones only)
------------------------------------------------------------------------
local pushList, pushTimer = {}, false

-- A new debuff seen here: sent to the group shortly (several together).
local function Push(id)
    if not Sharing() or not IsInGroup() then return end
    pushList[#pushList + 1] = id
    if pushTimer then return end
    pushTimer = true
    C_Timer.After(2, function()
        pushTimer = false
        local ids = pushList
        pushList = {}
        SendEntries(ids)
    end)
end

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
        Push(spellId) -- a first-hand report: the others may have it pending
        return
    end
    if e then
        e.at = Now()
        if dn then
            e.r = nil -- seen here now
            if e.t ~= dn then
                -- received with another type: the game's word wins
                e.t, digestDirty = dn, true
                if ns.OnDebuffLearned then ns:OnDebuffLearned(spellId) end
            end
        end
        return
    end
    if not dn then return end
    local k = known[spellId]
    if k and k.t == dn then return end -- built in already
    Add(spellId, dn, InstanceID(), name, k and k.cc, false)
    if not k then Push(spellId) end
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
-- Receiving
------------------------------------------------------------------------
local AskSoon

-- An entry received from key: a new pending one (if plausible), or one more
-- witness of a pending one. True once two players agree: usable then.
local function Receive(id, l, z, key)
    if not id or id < 1 or id > MAX_ID or id % 1 ~= 0 or known[id] then return false end
    local t = TYPE_OF[l:upper()]
    if not t or not key then return false end
    if z and (z < 0 or z > 1000000 or z % 1 ~= 0) then z = nil end
    local crowd = l ~= l:upper()
    local e = pending[id]
    if e then
        if e.w[key] then return false end
        local n, agree = 0, 1
        for _, w in pairs(e.w) do
            n = n + 1
            if w == LETTER[t] then agree = agree + 1 end
        end
        if n >= MAX_WITNESSES then return false end
        e.w[key] = LETTER[t]
        e.at = Now()
        if crowd then e.cc = true end
        e.z = e.z or z
        digestDirty = true -- a witness in the group: counted in the digest
        if agree < WITNESSES then return false end
        e.t = t
        Usable(id, e)
        return true
    end
    if savedCount >= LEARN_MAX then return false end -- full: room is kept for what you see
    if SpellBool(SpellAPI and SpellAPI.DoesSpellExist, id) == false then return false end
    -- a spell cast only on friends is a buff, not a debuff
    if SpellBool(SpellAPI and SpellAPI.IsSpellHelpful, id) == true
        and SpellBool(SpellAPI and SpellAPI.IsSpellHarmful, id) == false then return false end
    local store = ns.learned
    if not store then return false end
    e = { t = t, z = z, at = Now(), cc = crowd or nil, r = true, w = { [key] = LETTER[t] } }
    store[id] = e
    savedCount = savedCount + 1
    pending[id] = e
    digestDirty = true
    AskSoon()
    return false
end

-- Entries of a message from key; returns how many became usable.
local function Merge(body, key)
    local added, n, now = 0, 0, GetTime()
    for item in body:gmatch("[^,]+") do
        n = n + 1
        if n > MAX_ENTRIES then break end
        local id, l, z = item:match("^(%d+)([MCDPmcdp])(%d*)$")
        id = tonumber(id)
        if id then
            Heard(id, key, now)
            if Receive(id, l, tonumber(z), key) then added = added + 1 end
        end
    end
    return added
end

------------------------------------------------------------------------
-- Confirmations: pending debuffs are asked about (Q1); one player who knows
-- them, other than the one they came from, answers with an E1 message.
------------------------------------------------------------------------
local heard = {} -- key -> time: Antidotes heard sharing (status)
local newPeerAt = 0 -- time(): an Antidote first heard, or saying hello (joined, reloaded, back from a loading screen)
local askTimer = false
local answers, answerTimer = {}, false -- id -> { at, w = witness, by = asker }

-- Base-36 deltas of sorted ids: "7mo,1,2s" (shorter than the ids).
local function Base36(n)
    local digits, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    repeat
        local d = n % 36
        s = digits:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    until n == 0
    return s
end

local function EncodeIDs(ids)
    local parts, prev = {}, 0
    for i, id in ipairs(ids) do
        parts[i] = Base36(id - prev)
        prev = id
    end
    return table.concat(parts, ",")
end

local function DecodeIDs(text)
    local ids, prev = {}, 0
    for item in text:gmatch("[^,]+") do
        if #ids >= MAX_ASK or not item:match("^[0-9a-z]+$") then break end
        local d = tonumber(item, 36)
        if not d or d < 1 then break end
        prev = prev + d
        if prev > MAX_ID then break end
        ids[#ids + 1] = prev
    end
    return ids
end

-- The first witness of a pending entry (sorted: every screen picks the same).
local function FirstWitness(e)
    local first
    for key in pairs(e.w) do if not first or key < first then first = key end end
    return first
end

-- Asks the group about pending debuffs: those not asked for ASK_AGAIN, or
-- since an Antidote joined the group or came back (his hello: he may know them,
-- or have missed the question during a loading screen). Only when somebody else
-- than their witnesses can answer.
local function AskDue()
    askTimer = false
    if not Sharing() or not IsInGroup() or not next(pending) then return end
    if InCombatLockdown() then return end -- the end of the fight asks again
    local now, me = Now(), MyKey()
    local others = {} -- Antidotes heard this session, in the group now (a quiet one counts)
    for key in pairs(heard) do
        if key ~= me and InGroup(key) then others[#others + 1] = key end
    end
    if #others == 0 then return end
    local groups = {}
    for id, e in pairs(pending) do
        if not e.q or now - e.q >= ASK_AGAIN or e.q < newPeerAt then
            local helper = false
            for _, key in ipairs(others) do
                if not e.w[key] then helper = true break end
            end
            if helper then
                local w = FirstWitness(e)
                if w and not w:find("[:,]") then
                    groups[w] = groups[w] or {}
                    table.insert(groups[w], id)
                end
            end
        end
    end
    for w, ids in pairs(groups) do
        table.sort(ids)
        local head = "Q1:" .. w .. ":"
        local i = 1
        while i <= #ids do
            -- as many ids as fit after the header
            local chunk, size = {}, #head
            while i <= #ids and #chunk < MAX_ASK do
                local cost = #Base36(ids[i] - (chunk[#chunk] or 0)) + 1
                if #chunk > 0 and size + cost > MAX_TEXT then break end
                chunk[#chunk + 1] = ids[i]
                size = size + cost
                i = i + 1
            end
            Enqueue(head .. EncodeIDs(chunk))
        end
        for _, id in ipairs(ids) do pending[id].q = now end
    end
end

AskSoon = function(delay)
    if askTimer then return end
    askTimer = true
    C_Timer.After(delay or ASK_DELAY, AskDue)
end

-- Someone other than the witness and the asker sent it since the question.
local function AnsweredSince(id, a)
    for key, at in pairs(reports[id] or {}) do
        if at >= a.at and key ~= a.w and key ~= a.by then return true end
    end
    return false
end

local function FlushAnswers()
    answerTimer = false
    local ids = {}
    for id, a in pairs(answers) do
        if known[id] and not AnsweredSince(id, a) then ids[#ids + 1] = id end
    end
    wipe(answers)
    table.sort(ids)
    SendEntries(ids)
end

-- Q1: someone asks about debuffs he heard from witness only. Those I know are
-- sent after a short random delay, unless somebody else answers first. Those I
-- have pending from the same witness count as asked (the answers serve me too).
local function OnAsk(key, text)
    local w, body = text:match("^Q1:([^:]+):(.+)$")
    if not w then return end
    local me, t, now = MyKey(), GetTime(), Now()
    if w == me then return end -- they heard it from me
    local any = false
    for _, id in ipairs(DecodeIDs(body)) do
        if known[id] then
            answers[id] = { at = t, w = w, by = key }
            any = true
        elseif pending[id] and pending[id].w[w] then
            pending[id].q = now
        end
    end
    if any and not answerTimer then
        answerTimer = true
        C_Timer.After(0.5 + math.random() * 2.5, FlushAnswers)
    end
end

------------------------------------------------------------------------
-- Digests and rounds
------------------------------------------------------------------------
local peers = {} -- key -> { count, b = { "n.h" x16 }, at }: digests received
local members = {} -- keys in the group at the last roster change
local inbox = {} -- "key:round:bucket" -> { n, parts, count, at }
local waiting = {} -- bucket -> true: expecting the dump of the one who knows most
local lastDigest, helloTimer, replyTimer, reconcileTimer, waitTimer = -100, false, false, false, false
local round, retries = 0, 0
local roundStart = nil -- first hello of the round being compared

-- Count of the known entries and hash of each bucket (order-free). The pending
-- entries whose witness is in the group count in the hashes: he holds them, so
-- they need not be sent to me again. They are never in the count, which picks
-- the one who sends (only known entries are sent).
local function Digest()
    if digest and not digestDirty then return digest end
    local n, h, count = {}, {}, 0
    for b = 1, BUCKETS do n[b], h[b] = 0, 0 end
    local function Count(id, e)
        local b = id % BUCKETS + 1
        n[b] = n[b] + 1
        h[b] = (h[b] + id * 40503 + TYPE_NUM[e.t] * 7919) % 16777213
    end
    for id, e in pairs(known) do
        Count(id, e)
        count = count + 1
    end
    if next(pending) then
        local group = GroupKeys()
        for id, e in pairs(pending) do
            for key in pairs(e.w) do
                if group[key] then Count(id, e) break end
            end
        end
    end
    local b = {}
    for i = 1, BUCKETS do b[i] = ("%x.%x"):format(n[i], h[i]) end
    digest, digestDirty = { count = count, b = b }, false
    return digest
end

local ReconcileSoon

-- D1 (hello: answer me) or R1 (an answer).
local function SendDigest(kind)
    if not Sharing() or not IsInGroup() then return end
    local d = Digest()
    lastDigest = GetTime()
    Enqueue(("%s:%d:%s"):format(kind, d.count, table.concat(d.b, ",")))
    if kind == "D1" then
        roundStart = roundStart or GetTime()
        ReconcileSoon()
    end
end

-- Hello in delay seconds (joined, after a loading screen).
local function HelloSoon(delay)
    if helloTimer then return end
    helloTimer = true
    C_Timer.After(delay, function()
        helloTimer = false
        SendDigest("D1")
    end)
end

-- Answer to a hello whose digest differs (one serves several hellos).
local function ReplySoon()
    if replyTimer or GetTime() - lastDigest < 5 then return end
    replyTimer = true
    C_Timer.After(1 + math.random() * 2, function()
        replyTimer = false
        SendDigest("R1")
    end)
end

-- Every entry I know in these buckets (B messages), but those already sent on
-- the channel since the round began (everyone got them). A big bucket takes
-- several messages; small ones share one ("3.7.12": buckets 3, 7 and 12).
local function SendBuckets(list, since)
    local room = MAX_TEXT - 40
    local packB, packT, size = {}, {}, 0
    local function Flush()
        if #packB == 0 then return end
        Enqueue(("B1:%d:%s:1:1:%s"):format(round, table.concat(packB, "."), table.concat(packT, ",")))
        packB, packT, size = {}, {}, 0
    end
    local now = GetTime()
    for _, b in ipairs(list) do
        local ids = {}
        for id in pairs(known) do
            if id % BUCKETS + 1 == b and not (recent[id] and recent[id] >= since) then ids[#ids + 1] = id end
        end
        table.sort(ids)
        local me = MyKey() or "?"
        for _, id in ipairs(ids) do Heard(id, me, now) end
        local chunks = Chunks(ids, room)
        if #chunks > 1 then
            for i, text in ipairs(chunks) do
                Enqueue(("B1:%d:%d:%d:%d:%s"):format(round, b, i, #chunks, text))
            end
        else
            local text = chunks[1]
            if #packB > 0 and size + #text + 4 > room then Flush() end
            packB[#packB + 1] = b
            if text ~= "" then packT[#packT + 1] = text end
            size = size + #text + 4
        end
    end
    Flush()
end

local ExtrasSoon

local function CheckWaiting()
    waitTimer = false
    if not next(waiting) then return end
    wipe(waiting)
    ExtrasSoon() -- what did come
    -- the buckets never came (he left, a loading screen): hello again, twice at most
    if retries < 2 then
        retries = retries + 1
        HelloSoon(1 + math.random() * 2)
    end
end

-- My buckets are still on their way.
local function Dumping()
    for _, text in ipairs(queue) do
        if text:sub(1, 3) == "B1:" then return true end
    end
    return false
end

-- After a hello and its answers: the one who knows most sends the buckets that
-- differ; the others wait for them (then send what they left out).
local function Reconcile()
    reconcileTimer = false
    if not Sharing() or not IsInGroup() then roundStart = nil return end
    if Dumping() then ReconcileSoon() return end -- mine first
    local now, mine, me = GetTime(), Digest(), MyKey()
    local since = (roundStart or now) - 3
    roundStart = nil
    local diff, any = {}, false
    -- the candidates: those whose digest everyone has (me if I sent mine)
    local bestKey, bestCount = nil, -1
    if now - lastDigest < 60 then bestKey, bestCount = me, mine.count end
    for key, p in pairs(peers) do
        if now - p.at < 60 and InGroup(key) then
            for i = 1, BUCKETS do
                if p.b[i] ~= mine.b[i] then diff[i], any = true, true end
            end
            if p.count > bestCount or (p.count == bestCount and (not bestKey or key < bestKey)) then
                bestKey, bestCount = key, p.count
            end
        end
    end
    for id, t in pairs(recent) do if now - t > 300 then recent[id] = nil end end
    for id, r in pairs(reports) do
        for key, t in pairs(r) do if now - t > 300 then r[key] = nil end end
        if not next(r) then reports[id] = nil end
    end
    for slot, box in pairs(inbox) do if now - box.at > 60 then inbox[slot] = nil end end
    if not any then return end
    if bestKey == me then
        round = round + 1
        local list = {}
        for i = 1, BUCKETS do if diff[i] then list[#list + 1] = i end end
        SendBuckets(list, since)
    else
        for i = 1, BUCKETS do if diff[i] then waiting[i] = true end end
        if not waitTimer then
            waitTimer = true
            C_Timer.After(WAIT_DUMP, CheckWaiting)
        end
    end
end

ReconcileSoon = function()
    if reconcileTimer then return end
    reconcileTimer = true
    C_Timer.After(COLLECT, Reconcile)
end

-- D1 / R1: someone's digest.
local function OnDigest(key, text)
    local kind, count, rest = text:match("^([DR])1:(%d+):(.+)$")
    count = tonumber(count)
    if not count then return end
    local b = {}
    for item in rest:gmatch("[^,]+") do
        if #b >= BUCKETS or not item:match("^%x+%.%x+$") then return end
        b[#b + 1] = item
    end
    if #b ~= BUCKETS then return end
    peers[key] = { count = count, b = b, at = GetTime() }
    if kind ~= "D" then return end -- an answer: kept for the comparison
    local mine = Digest()
    for i = 1, BUCKETS do
        if b[i] ~= mine.b[i] then
            ReplySoon()
            roundStart = roundStart or GetTime()
            ReconcileSoon()
            return
        end
    end
end

-- What I know in the buckets received and their dumps left out: sent once every
-- bucket I expect is in (all together), unless somebody sends it first.
local extraBuckets, extraDump, extraTimer = {}, {}, false

local function FlushExtras()
    extraTimer = false
    local ids, now = {}, GetTime()
    for id in pairs(known) do
        if extraBuckets[id % BUCKETS + 1] and not extraDump[id] and not (recent[id] and now - recent[id] < 60) then
            ids[#ids + 1] = id
        end
    end
    wipe(extraBuckets)
    wipe(extraDump)
    table.sort(ids)
    SendEntries(ids)
end

ExtrasSoon = function()
    if extraTimer or not next(extraBuckets) or next(waiting) then return end
    extraTimer = true
    C_Timer.After(0.3 + math.random() * 2.2, FlushExtras)
end

-- B: one part of somebody's bucket (or several small buckets, complete).
local function OnBucket(key, text)
    local r, bs, i, n, body = text:match("^B1:(%d+):([%d%.]+):(%d+):(%d+):(.*)$")
    r, i, n = tonumber(r), tonumber(i), tonumber(n)
    if not r or n < 1 or n > 200 or i < 1 or i > n then return end
    local set, count = {}, 0
    for b in bs:gmatch("%d+") do
        b = tonumber(b)
        if b < 1 or b > BUCKETS then return end
        set[b], count = true, count + 1
    end
    if count == 0 or (count > 1 and n ~= 1) then return end
    local slot = key .. ":" .. r .. ":" .. bs
    local box = inbox[slot]
    if not box then
        box = { n = n, parts = {}, count = 0, at = GetTime() }
        inbox[slot] = box
    end
    if box.n ~= n or box.parts[i] then return end
    box.parts[i], box.count = body, box.count + 1
    Merge(body, key)
    if box.count < n then return end
    inbox[slot] = nil
    for b in pairs(set) do
        waiting[b] = nil
        extraBuckets[b] = true
    end
    for _, part in pairs(box.parts) do
        for id in part:gmatch("(%d+)[MCDPmcdp]") do extraDump[tonumber(id)] = true end
    end
    ExtrasSoon()
end

local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

-- CHAT_MSG_ADDON handler.
local function OnMessage(_, prefix, text, channel, sender)
    if ns.SafeValue(prefix) ~= PREFIX then return end
    text, channel, sender = ns.SafeValue(text), ns.SafeValue(channel), ns.SafeValue(sender)
    if type(text) ~= "string" or type(sender) ~= "string" or not GROUP_CHANNELS[channel] then return end
    if not ns.db or not ns.learned or not Sharing() then return end
    local key = ns.NameKey(sender)
    if not key or key == MyKey() or not InGroup(key) then return end
    local kind = text:sub(1, 3)
    if not heard[key] or kind == "D1:" then
        -- a new Antidote, or one who joined or came back: ask again what waits
        newPeerAt = Now()
        if next(pending) then AskSoon(12) end -- after the round his hello starts
    end
    heard[key] = GetTime()
    if kind == "E1:" then
        Merge(text:sub(4), key)
    elseif kind == "D1:" or kind == "R1:" then
        OnDigest(key, text)
    elseif kind == "B1:" then
        OnBucket(key, text)
    elseif kind == "Q1:" then
        OnAsk(key, text)
    end
end

-- Scanner.lua: the group changed.
function ns:KnownRosterChanged()
    wipe(seenAuras)
    learnAll = true
    LearnSoon(0.5)
    digestDirty = true -- the pending entries whose witness is in the group
    if not IsInGroup() then
        wipe(queue) wipe(peers) wipe(inbox) wipe(waiting) wipe(members) wipe(pushList) wipe(answers)
        return
    end
    local first = next(members) == nil
    local now = {}
    for _, info in ipairs(ns.roster or {}) do
        if not info.isPet and info.key then now[info.key] = true end
    end
    for key in pairs(peers) do if not now[key] then peers[key] = nil end end
    wipe(members)
    for key in pairs(now) do members[key] = true end
    -- just joined (or logged in, or reloaded, in a group): my digest
    if first and Sharing() then
        retries = 0
        HelloSoon(3 + math.random() * 2)
    end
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

-- Other Antidotes heard sharing in the group (last 30 minutes).
function ns:KnownPeers()
    local n, now = 0, GetTime()
    for key, t in pairs(heard) do
        if now - t < 1800 and InGroup(key) then n = n + 1 end
    end
    return n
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
    if on then
        wipe(members) -- as if just joined: digests
        ns:KnownRosterChanged()
    else
        wipe(queue)
        wipe(answers)
    end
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

-- The export window: a read-only text box to copy from.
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
    if f.SetTitle then pcall(f.SetTitle, f, L.TITLE .. " - " .. L.EXPORT_TITLE) end
    if UISpecialFrames then table.insert(UISpecialFrames, "AntidoteExport") end
    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -32)
    hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -32)
    hint:SetJustifyH("LEFT")
    if hint.SetMaxLines then hint:SetMaxLines(2) end
    hint:SetWordWrap(true)
    hint:SetText(L.EXPORT_HINT)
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

-- /anti learned export [all]
function ns:ShowKnownExport(all)
    local text, n = ns:KnownExportText(all)
    if n == 0 then
        ns.Print(L.EXPORT_EMPTY)
        return
    end
    exportFrame = exportFrame or BuildExport()
    exportFrame.text = text
    exportFrame.box:SetText(text)
    exportFrame:Show()
    exportFrame.box:SetFocus()
    exportFrame.box:HighlightText()
    ns.Print(L.EXPORT_SHOWN:format(n))
end

------------------------------------------------------------------------
function ns:InitKnown()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
    ns:On("UNIT_AURA", OnAura)
    ns:On("CHAT_MSG_ADDON", OnMessage)
    ns:On("PLAYER_REGEN_ENABLED", function()
        learnAll = true
        LearnSoon(0.5)
        PumpLater(0.5)
        if next(pending) then AskSoon(3) end
    end)
    ns:On("ADDON_RESTRICTION_STATE_CHANGED", function() PumpLater(0.5) end)
    ns:On("PLAYER_ENTERING_WORLD", function()
        wipe(seenAuras)
        learnAll = true
        LearnSoon(1)
        -- what was sent during the loading screen never arrived: compare again
        if IsInGroup() and next(members) and Sharing() then HelloSoon(4 + math.random() * 2) end
    end)
end

-- For the tests.
ns.KnownInternals = { LearnUnit = LearnUnit, MAX = LEARN_MAX, pending = pending, Digest = Digest,
    EncodeIDs = EncodeIDs, DecodeIDs = DecodeIDs, ASK_AGAIN = ASK_AGAIN, PENDING_DAYS = PENDING_DAYS }
