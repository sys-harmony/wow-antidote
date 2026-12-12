-- Antidote - KnownNet: shares known debuffs with the group's other Antidotes

local ADDON, ns = ...

local PREFIX = "AntidoteK"
local BUCKETS = 16
local MAX_TEXT = 250 -- the game's limit is 255
local SEND_GAP = 1.0 -- seconds between two messages (after a burst of SEND_BURST)
local SEND_BURST = 3
local COLLECT = 6 -- seconds to gather the answers before comparing
local WAIT_DUMP = 40 -- seconds to wait for the buckets of the one who knows most
local MAX_ID = 99999999
local MAX_ENTRIES = 60 -- per message: more cannot fit
local WITNESSES = 2 -- different players before a received debuff is used
local ASK_AGAIN = 1800 -- seconds before asking the same players about a pending debuff again
local ASK_DELAY = 8 -- seconds to gather new pending debuffs before asking
local MAX_ASK = 120 -- ids per question

local K = ns.knownCore -- Known.lua
local known, pending = ns.known, K.pending
local LETTER, TYPE_OF, TYPE_NUM = K.LETTER, K.TYPE_OF, K.TYPE_NUM
local MAX_WITNESSES = K.MAX_WITNESSES
local Now, SpellBool, Sharing, Usable = K.Now, K.SpellBool, K.Sharing, K.Usable
local SpellAPI = C_Spell
local digest -- see Digest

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
local reports = {} -- spell ID -> { [player key] = when they sent it }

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
-- New debuffs seen here
------------------------------------------------------------------------
local pushList, pushTimer = {}, false

-- A new debuff seen here: sent to the group shortly (several together).
function K.Push(id)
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
        K.digestDirty = true -- a witness in the group: counted in the digest
        if agree < WITNESSES then return false end
        e.t = t
        Usable(id, e)
        return true
    end
    if K.Full() then return false end -- full: room is kept for what you see
    if SpellBool(SpellAPI and SpellAPI.DoesSpellExist, id) == false then return false end
    -- a spell cast only on friends is a buff, not a debuff
    if SpellBool(SpellAPI and SpellAPI.IsSpellHelpful, id) == true
        and SpellBool(SpellAPI and SpellAPI.IsSpellHarmful, id) == false then return false end
    if not ns.learned then return false end
    e = { t = t, z = z, at = Now(), cc = crowd or nil, r = true, w = { [key] = LETTER[t] } }
    K.AddPending(id, e)
    K.digestDirty = true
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
-- since an Antidote joined the group or came back (their hello: they may know them,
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

-- Q1: someone asks about debuffs they heard from witness only. Those I know are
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
-- entries whose witness is in the group count in the hashes: they hold them, so
-- they need not be sent to me again. They are never in the count, which picks
-- the one who sends (only known entries are sent).
local function Digest()
    if digest and not K.digestDirty then return digest end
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
    digest, K.digestDirty = { count = count, b = b }, false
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
    -- the buckets never came (they left, a loading screen): hello again, twice at most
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
        if next(pending) then AskSoon(12) end -- after the round their hello starts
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

-- The group changed (Known.lua).
function K.NetRosterChanged()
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

-- /anti learned share on|off (Known.lua).
function K.SharingChanged(on)
    if on then
        wipe(members) -- as if just joined: digests
    else
        wipe(queue)
        wipe(answers)
    end
end

-- Other Antidotes heard sharing in the group (last 30 minutes).
function ns:KnownPeers()
    local n, now = 0, GetTime()
    for key, t in pairs(heard) do
        if now - t < 1800 and InGroup(key) then n = n + 1 end
    end
    return n
end

function K.InitNet()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
    ns:On("CHAT_MSG_ADDON", OnMessage)
    ns:On("PLAYER_REGEN_ENABLED", function()
        PumpLater(0.5)
        if next(pending) then AskSoon(3) end
    end)
    ns:On("ADDON_RESTRICTION_STATE_CHANGED", function() PumpLater(0.5) end)
    ns:On("PLAYER_ENTERING_WORLD", function()
        -- what was sent during the loading screen never arrived: compare again
        if IsInGroup() and next(members) and Sharing() then HelloSoon(4 + math.random() * 2) end
    end)
end

-- For the tests.
local T = ns.KnownInternals
T.Digest, T.EncodeIDs, T.DecodeIDs, T.ASK_AGAIN = Digest, EncodeIDs, DecodeIDs, ASK_AGAIN
