-- Antidote - Sync: raid rules shared by the raid leader (/anti master)
-- Raid rules: with /anti master, the raid leader (or an assistant) shares their
-- rules over the addon channel, out of combat, so every Antidote sorts and splits
-- the work identically (sharing depends on it).
-- Shared: profile, custom order, myself first, sharing, pets, filter, covered
-- groups, tank, priority and skip lists, ignored debuffs. Never the grid, the
-- button, keys or spells.
-- Own settings are never overwritten (ns.cfg); /anti sync off keeps them.
-- Leader wins over assistants; between assistants, the first followed.
-- Messages (prefix "Antidote"), held back in combat and while addon chat is restricted:
--   Q                        a member asks for the rules
--   R:<seq>:<i>:<n>:<part>   the rules in n parts (255-byte limit, at most MAX_PARTS)
--   X:<seq>                  the master stops sharing
--   A:<seq>:<1|0>:<version>  a member follows (1) or not (0); sent only on change

local ADDON, ns = ...
local L = ns.L

local PREFIX = "Antidote"
local PROTO = 3 -- rules of another protocol are ignored (3: lists of full names)
local CHUNK = 200
local MAX_LIST = 40
local MAX_ITEM = 48 -- longest list entry (longer ones are dropped)
local MAX_PARTS = 50 -- largest rules (3 lists of 40 + 40 ignored debuffs) need about 43

local follow = nil -- rules followed: { from, name, sender, rank, seq, payload }
local inbox = {} -- sender key -> { seq, n, parts, count }
local acks = {} -- master: sender key -> { seq, follow, version }
local seq = 0 -- master: number of the last rules sent
local sending = false -- master: rules sent in this group
local outbox = nil -- master: rules being sent { parts, next }
local rulesSeq = 0 -- master: number of the last changed rules (older answers are stale)
local lastPayload = nil
local pending = {} -- waiting for the end of combat: rules, request, acks
local notices = {} -- one-time messages
local localNoteShown = false
local wasInGroup = false
local loadedOnce = false -- the first loading screen (login) has passed

------------------------------------------------------------------------
-- Group helpers
------------------------------------------------------------------------
local function UnitByKey(key)
    for _, info in ipairs(ns.roster) do
        if not info.isPet and info.key == key then return info.unit, info end
    end
end

-- 2 = raid leader, 1 = assistant, 0 = neither.
local function RankOf(unit)
    if not unit or not UnitExists(unit) then return 0 end
    local ok, lead = pcall(UnitIsGroupLeader, unit)
    if ok and ns.SafeBool(lead, false) then return 2 end
    if IsInRaid() and UnitIsGroupAssistant then
        local ok2, assist = pcall(UnitIsGroupAssistant, unit)
        if ok2 and ns.SafeBool(assist, false) then return 1 end
    end
    return 0
end

-- Leader or assistant: may share rules.
local function Eligible()
    return IsInGroup() and RankOf("player") > 0
end

-- The group's addon channel (raid, party, instance), or nil.
local function Channel()
    if LE_PARTY_CATEGORY_INSTANCE and LE_PARTY_CATEGORY_HOME
        and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

-- Not in combat and addon chat not restricted.
local function CanSend()
    if InCombatLockdown() then return false end
    local R, E = C_RestrictedActions, Enum and Enum.AddOnRestrictionType
    if R and R.IsAddOnRestrictionActive and E and E.Chat then
        local ok, active = pcall(R.IsAddOnRestrictionActive, E.Chat)
        if ok and active == true then return false end
    end
    return true
end

ns.GroupChannel, ns.CanSendAddon = Channel, CanSend -- also for Known.lua

-- true if sent; false if it must wait
local function Send(text, chatType, target)
    chatType = chatType or Channel()
    if not chatType or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return false end
    if not CanSend() then return false end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, text, chatType, target)
    if not ok then ns.Fail("C_ChatInfo.SendAddonMessage", result) end
    if not ok then return false end
    return result == nil or result == true or result == 0
end

------------------------------------------------------------------------
-- Rules <-> text
------------------------------------------------------------------------
local VALID_TIER = {}
for _, k in ipairs(ns.DEFAULT_CUSTOM) do VALID_TIER[k] = true end

-- Keys of a set, sorted (stable text).
local function SortedKeys(set)
    local t = {}
    for k in pairs(set) do t[#t + 1] = k end
    table.sort(t)
    return t
end

-- At most MAX_LIST clean, short names (the same rule as SplitList), so the rules
-- always fit in MAX_PARTS messages.
local function ListText(list)
    local t = {}
    for _, item in ipairs(list) do
        if #t >= MAX_LIST then break end
        if type(item) == "string" and item ~= "" and #item <= MAX_ITEM and not item:find("[%c;:|,]") then
            t[#t + 1] = item
        end
    end
    return table.concat(t, ",")
end

-- from your own settings (never somebody else's rules)
local function Encode()
    local db = ns.db
    local order = (db.profile == "custom") and table.concat(db.customOrder, ",") or ""
    local flags = (db.playerFirst and "1" or "0") .. (db.share and "1" or "0")
        .. (db.includePets and "1" or "0") .. ((db.filterMode == "all") and "a" or "m")
    -- covered groups: a fifth flag only when on, so rules without it still reach
    -- members on versions before beta38
    if db.cover then flags = flags .. "c" end
    return ("v%d;%s;%s;%s;%s;%s;%s;%s"):format(PROTO, db.profile, order, flags,
        ListText(SortedKeys(db.tankNames)), ListText(db.priorityNames),
        ListText(SortedKeys(db.skipNames)), ns:EncodeIgnoreList(db.ignoreList))
end
ns.EncodeRules = Encode

-- Comma list -> clean names (at most max).
local function SplitList(s, max)
    local t = {}
    for item in s:gmatch("[^,]+") do
        if #t >= max then break end
        if #item <= MAX_ITEM and not item:find("[%c;:|]") then t[#t + 1] = ns.Lower(item) end
    end
    return t
end

-- Rules text -> settings table, or nil if invalid.
local function Decode(payload)
    local v, profile, order, flags, tanks, prio, skip, ignore =
        payload:match("^v(%d+);(%a+);([^;]*);([^;]*);([^;]*);([^;]*);([^;]*);([^;]*)$")
    if not v or tonumber(v) ~= PROTO then return nil end
    if not (ns.PROFILES[profile] or profile == "custom") then return nil end
    if not flags:match("^[01][01][01][am]c?$") then return nil end
    local data = { profile = profile }
    if profile == "custom" then
        local list, seen = {}, {}
        for _, k in ipairs(SplitList(order:upper(), 20)) do
            k = k:upper()
            if VALID_TIER[k] and not seen[k] then list[#list + 1] = k; seen[k] = true end
        end
        if #list == 0 then return nil end
        data.customOrder = list
    end
    data.playerFirst = flags:sub(1, 1) == "1"
    data.share = flags:sub(2, 2) == "1"
    data.includePets = flags:sub(3, 3) == "1"
    data.filterMode = (flags:sub(4, 4) == "a") and "all" or "mine"
    data.cover = flags:sub(5, 5) == "c"
    data.tankNames = {}
    for _, n in ipairs(SplitList(tanks, MAX_LIST)) do data.tankNames[n] = true end
    data.priorityNames = SplitList(prio, MAX_LIST)
    data.skipNames = {}
    for _, n in ipairs(SplitList(skip, MAX_LIST)) do data.skipNames[n] = true end
    data.ignoreList = ns:DecodeIgnoreList(ignore)
    return data
end
ns.DecodeRules = Decode

-- Number of keys.
local function Count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

-- Short text for chat: profile and list sizes.
local function Summary(data)
    return L.SYNC_SUMMARY:format(L["PROFILE_" .. data.profile .. "_BTN"] or data.profile,
        Count(data.tankNames), #data.priorityNames, Count(data.skipNames))
end

------------------------------------------------------------------------
-- Master side
------------------------------------------------------------------------
function ns:IsMaster()
    return ns.cdb and ns.cdb.master and true or false
end

-- A refused message (combat, restrictions, throttling) waits in pending and leaves
-- after combat, when restrictions end, or 2 s later.
local Flush -- defined below
local flushTimer = false
-- Retry of refused messages.
local function FlushDue()
    flushTimer = false
    Flush()
end
-- Retry refused messages in 2 s.
local function FlushSoon()
    if flushTimer then return end
    flushTimer = true
    C_Timer.After(2, FlushDue)
end

-- Sends the remaining parts. A part held back by the game is resent later from
-- there, with the same number, so big rules always arrive complete.
local function SendOutbox()
    local o = outbox
    if not o then return end
    if not ns:IsMaster() or not Eligible() then outbox = nil return end
    while o.next <= #o.parts do
        if not Send(o.parts[o.next]) then
            FlushSoon()
            return
        end
        o.next = o.next + 1
    end
    outbox = nil
    sending = true
end

-- Master: sends the current rules to the group.
local function Broadcast()
    if not ns:IsMaster() or not Eligible() then return end
    -- New rules replace a stop not yet sent (sent after them, it would cancel them).
    pending.stop = nil
    -- rules already being sent: these follow afterwards
    if outbox or not CanSend() then pending.rules = true return end
    pending.rules = nil
    local payload = Encode()
    seq = seq + 1
    if payload ~= lastPayload then lastPayload, rulesSeq = payload, seq end
    local n = math.max(1, math.ceil(#payload / CHUNK))
    local parts = {}
    for i = 1, n do
        parts[i] = ("R:%d:%d:%d:%s"):format(seq, i, n, payload:sub((i - 1) * CHUNK + 1, i * CHUNK))
    end
    outbox = { parts = parts, next = 1 }
    SendOutbox()
end
ns.BroadcastRules = Broadcast

local broadcastTimer = false
-- Master: sends the rules shortly (changes are coalesced).
local function BroadcastSoon(delay)
    if broadcastTimer or not ns:IsMaster() then return end
    broadcastTimer = true
    C_Timer.After(delay or 1.5, function()
        broadcastTimer = false
        Broadcast()
    end)
end

-- Master: tells the group to drop the rules.
local function StopSharing()
    local wasSending = sending or outbox ~= nil
    outbox = nil
    if wasSending and IsInGroup() then
        pending.rules = nil -- the stop is the last word
        if not Send(("X:%d"):format(seq)) then
            pending.stop = true
            FlushSoon()
        end
    end
    sending = false
    wipe(acks)
end

------------------------------------------------------------------------
-- Member side
------------------------------------------------------------------------
local function AfterRulesChange()
    if ns.IgnoreListChanged then ns:IgnoreListChanged() end
    if ns.RebuildRoster then ns:RebuildRoster() end
    if ns.MarkDirty then ns:MarkDirty() end
    if ns.RefreshConfigIfShown then ns:RefreshConfigIfShown() end
end

-- Member: tells the master whether they follow (only on change).
local function Ack(sender, s, doesFollow)
    local text = ("A:%d:%s:%s"):format(s, doesFollow and "1" or "0", tostring(ns.VERSION))
    if not Send(text, "WHISPER", sender) then
        pending.ack = { text = text, sender = sender }
        FlushSoon()
    end
end

-- Member: drops the raid rules, back to own settings.
local function Drop(message)
    if not follow then return end
    follow = nil
    ns.syncRules = nil
    localNoteShown = false
    AfterRulesChange()
    if message then ns.Print(message) end
end
ns.DropRaidRules = Drop

local lastRequest = -100
local function Request(asked) -- asked: typed by the player, always sent
    if not IsInGroup() or ns:IsMaster() then return end
    -- one request is enough: the answer goes to everyone
    if not asked and GetTime() - lastRequest < 5 then return end
    if Send("Q") then
        pending.request = nil
        lastRequest = GetTime()
    else
        pending.request = true
        FlushSoon()
    end
end

-- Asks again shortly (after a loading screen, lost parts, a master gone).
local requestTimer = false
-- Delayed request.
local function RequestDue()
    requestTimer = false
    Request()
end
-- Requests the rules after delay (one pending at a time).
local function RequestSoon(delay)
    if requestTimer then return end
    requestTimer = true
    C_Timer.After(delay or 2, RequestDue)
end

-- Rules expected (parts lost, or sent during a loading screen): ask after delay,
-- then every 10 s, at most 3 times, until complete.
local retries, retryTimer = 0, false
-- Still incomplete: ask again (up to 3 times).
local function RetryDue()
    retryTimer = false
    if retries <= 0 then return end
    retries = retries - 1
    Request()
    if retries > 0 then
        retryTimer = true
        C_Timer.After(10, RetryDue)
    end
end
-- Starts the retries for rules known to be coming.
local function ExpectRules(delay)
    retries = 3
    if not retryTimer then
        retryTimer = true
        C_Timer.After(delay or 0.1, RetryDue)
    end
end

-- Member: a rules part arrived; follows them once complete.
local function OnRules(key, sender, text)
    local s, i, n, part = text:match("^R:(%d+):(%d+):(%d+):(.*)$")
    s, i, n = tonumber(s), tonumber(i), tonumber(n)
    if not s or n < 1 or n > MAX_PARTS or i < 1 or i > n then return end
    local unit, info = UnitByKey(key)
    local rank = RankOf(unit)
    if rank == 0 then return end -- leader or assistant only
    local box = inbox[key]
    if not box or box.seq ~= s or box.n ~= n then
        box = { seq = s, n = n, parts = {}, count = 0 }
        inbox[key] = box
        -- parts lost: still incomplete later, ask again
        C_Timer.After(6, function()
            if inbox[key] == box and box.count < box.n then
                inbox[key] = nil
                ExpectRules()
            end
        end)
    end
    if not box.parts[i] then
        box.parts[i] = part
        box.count = box.count + 1
    end
    if box.count < box.n then return end
    inbox[key] = nil
    local payload = table.concat(box.parts)
    local data = Decode(payload)
    if not data then return end
    retries = 0 -- complete: no more retries
    local name = (info and info.name) or key

    if ns:IsMaster() then
        if rank > RankOf("player") and not notices["master:" .. key] then
            notices["master:" .. key] = true
            ns.Print(L.SYNC_OTHER_MASTER:format(name))
        end
        return
    end
    if follow and follow.from ~= key then
        local current = RankOf((UnitByKey(follow.from)))
        if current > 0 and current >= rank then return end -- leader over assistants, first come
    end
    if not ns.db.syncFollow then
        if not notices["ignored:" .. key] then
            notices["ignored:" .. key] = true
            ns.Print(L.SYNC_IGNORED:format(name))
        end
        Ack(sender, s, false)
        return
    end
    local newMaster = not follow or follow.from ~= key
    local changed = newMaster or follow.payload ~= payload
    -- a lower number: the master reloaded and forgot their followers
    local restarted = not newMaster and s < (follow.seq or 0)
    follow = { from = key, name = name, sender = sender, rank = rank, seq = s, payload = payload }
    ns.syncRules = data
    if changed then
        AfterRulesChange()
        ns.Print((newMaster and L.SYNC_FOLLOW or L.SYNC_UPDATED):format(name, Summary(data)))
        Ack(sender, s, true) -- only on change: a 40-man raid stays quiet
    elseif restarted then
        Ack(sender, s, true)
    end
end

-- Rules, stops and requests travel on the group channel only; answers to the
-- master are whispered, and only group members' answers count.
local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

-- CHAT_MSG_ADDON handler.
local function OnMessage(_, prefix, text, channel, sender)
    if ns.SafeValue(prefix) ~= PREFIX then return end
    text, sender, channel = ns.SafeValue(text), ns.SafeValue(sender), ns.SafeValue(channel)
    if type(text) ~= "string" or type(sender) ~= "string" or not ns.db then return end
    -- The game gives the sender's full name (whispers back need it); NormName
    -- reads "First-Surname" too. (Ambiguate would cut that surname as a realm.)
    local key = ns.NameKey(sender)
    if not key or key == ns.NameKey((ns.UnitFullName("player"))) then return end
    local kind = text:sub(1, 1)
    -- Whispers (from inside the group or not) are never accepted as rules, stops
    -- or requests.
    if kind ~= "A" and not GROUP_CHANNELS[channel] then return end
    if kind == "Q" then
        if ns:IsMaster() and Eligible() then BroadcastSoon(1) end
    elseif kind == "R" then
        OnRules(key, sender, text)
    elseif kind == "X" then
        -- X's number is deliberately not checked: one player's messages arrive in order,
        -- a pending stop is dropped when they share again, and a member who missed their
        -- last rules would otherwise keep rules nobody shares.
        if follow and follow.from == key then
            Drop(L.SYNC_STOPPED:format(follow.name))
            RequestSoon(2) -- an assistant who shares too can take over
        end
    elseif kind == "A" then
        local s, f, version = text:match("^A:(%d+):([01]):(.*)$")
        s = tonumber(s)
        -- only answers to rules this master really sent (not from before a /reload,
        -- nor forged)
        if s and s >= 1 and s <= seq and ns:IsMaster() and UnitByKey(key) then
            acks[key] = { seq = s, follow = (f == "1"), version = version }
        end
    end
end

------------------------------------------------------------------------
-- Group changes, end of combat
------------------------------------------------------------------------
local function OnRoster()
    if not ns.db then return end
    local inGroup = IsInGroup()
    if not inGroup then
        if follow then Drop(L.SYNC_LEFT) end
        sending, outbox = false, nil
        wipe(acks)
        wipe(inbox)
        wasInGroup = false
        return
    end
    if follow and RankOf((UnitByKey(follow.from))) == 0 then
        Drop(L.SYNC_MASTER_GONE:format(follow.name))
        RequestSoon(2) -- an assistant who shares too can take over
    end
    for key in pairs(acks) do -- forget the answers of those who left
        if not UnitByKey(key) then acks[key] = nil end
    end
    if not wasInGroup then
        wasInGroup = true
        C_Timer.After(2, Request) -- just joined: ask for the raid rules
    end
    -- no longer leader or assistant: members drop the rules; shared again when promoted
    if ns:IsMaster() and not Eligible() and (sending or outbox) then
        sending, outbox = false, nil
        wipe(acks)
    end
    -- a master sends unasked once per group (or when promoted); newcomers ask (Q)
    if ns:IsMaster() and Eligible() and not sending and not outbox then BroadcastSoon(3) end
end

Flush = function()
    if not CanSend() then return end
    if pending.stop then
        if Send(("X:%d"):format(seq)) then pending.stop = nil else FlushSoon() end
    end
    if outbox then SendOutbox() end
    if pending.rules and not outbox then Broadcast() end
    if pending.request then Request() end
    if pending.ack then
        local a = pending.ack
        pending.ack = nil
        if not Send(a.text, "WHISPER", a.sender) then
            pending.ack = a
            FlushSoon()
        end
    end
end

------------------------------------------------------------------------
-- Commands and settings
------------------------------------------------------------------------
-- Config.lua: you changed a shared setting.
function ns:OnLocalRulesChanged()
    if ns:IsMaster() then BroadcastSoon(2) end
    if follow and not localNoteShown then
        localNoteShown = true
        ns.Print(L.SYNC_LOCAL_NOTE:format(follow.name))
    end
end

-- /anti master on|off
function ns:SetMaster(on)
    ns.cdb.master = on and true or false
    if on then
        if Eligible() then
            ns.Print(L.MASTER_ON)
            if follow then Drop() end -- a master follows nobody
            Broadcast()
        else
            ns.Print(L.MASTER_NOT_ELIGIBLE)
        end
    else
        StopSharing()
        ns.Print(L.MASTER_OFF)
        Request(true) -- maybe somebody else shares rules
    end
end

-- /anti sync on|off
function ns:SetSyncFollow(on)
    ns.db.syncFollow = on and true or false
    if on then
        ns.Print(L.SYNC_ON)
        wipe(notices)
        Request(true)
    else
        Drop()
        ns.Print(L.SYNC_OWN)
    end
end

-- Whose rules you follow, or how many follow yours.
function ns:SyncStatusText()
    if ns:IsMaster() then
        if not Eligible() then return L.STATUS_RULES_MASTER_WAIT end
        local users, following = 0, 0
        for _, a in pairs(acks) do
            users = users + 1
            -- only answers to the current rules count
            if a.follow and (a.seq or 0) >= rulesSeq then following = following + 1 end
        end
        return L.STATUS_RULES_MASTER:format(users, following)
    end
    if follow then return L.STATUS_RULES_FOLLOW:format(follow.name) end
    return L.STATUS_RULES_OWN
end

-- Name of the player whose rules you follow, or nil.
function ns:RaidRulesSource()
    return follow and follow.name or nil
end

------------------------------------------------------------------------
function ns:InitSync()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
    end
    ns:On("CHAT_MSG_ADDON", OnMessage)
    ns:On("GROUP_ROSTER_UPDATE", OnRoster)
    ns:On("PARTY_LEADER_CHANGED", OnRoster)
    ns:On("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(3, OnRoster)
        -- what was sent during a loading screen never arrived: ask again (not at login:
        -- joining already asks)
        if loadedOnce then
            if follow then ExpectRules(4) else RequestSoon(4) end
        end
        loadedOnce = true
    end)
    ns:On("PLAYER_REGEN_ENABLED", Flush)
    ns:On("ADDON_RESTRICTION_STATE_CHANGED", function() C_Timer.After(0.5, Flush) end)
end
