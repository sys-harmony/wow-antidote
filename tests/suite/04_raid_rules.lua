-- Antidote tests - Raid rules shared by the raid leader on the hidden channel.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U = T.M, T.ns, T.check, T.section, T.U

section("Raid rules (hidden channel)")
M.raid, M.party = true, false
M.inCombat = false
ns.db.share = true
ns.db.profile = "smart"
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
ns.cdb.master = false
ns.db.syncFollow = true
local function Raid(extra)
    local units = {
        raid1 = U("Aube", "PRIEST", "HEALER"),
        raid2 = U("Chef", "WARRIOR", "DAMAGER", { leader = true }),
        raid3 = U("Assist", "MAGE", "DAMAGER", { assist = true }),
        raid4 = U("Brume", "PRIEST", "HEALER"),
        raid5 = U("Roc", "WARRIOR", nil),
        raid6 = U("Lame", "ROGUE", "DAMAGER"),
    }
    for k, v in pairs(extra or {}) do for kk, vv in pairs(v) do units[k][kk] = vv end end
    for _, u in pairs(units) do u.inRange = true end
    M.raid, M.party = true, false
    M.units = units
    M.units.player = units.raid1
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
end
local function From(sender, text) M.fire("CHAT_MSG_ADDON", "Antidote", text, "RAID", sender) M.advance(0.1) end
local function Sent(pattern)
    local out = {}
    for _, m in ipairs(M.sent) do if m.msg:find(pattern) then out[#out + 1] = m end end
    return out
end
local function Says(text) for _, l in ipairs(M.printed) do if l:find(text, 1, true) then return true end end return false end

Raid()
M.advance(3)
check(#Sent("^Q$") >= 1, "joining a group: Antidote asks for the raid rules")
M.sent, M.printed = {}, {}

-- the raid leader shares: profile "tank first", Roc in the tank list, Lame first, Brume skipped
local rules = "v3;tank;;110m;roc;lame;brume;"
From("Chef", "R:1:1:1:" .. rules)
check(ns.cfg.profile == "tank" and ns.db.profile == "smart", "raid rules apply, your own setting is kept")
check(ns.unitInfo.raid5.tier == "TANK" and ns.unitInfo.raid5.tankSource == 3, "the leader's tank list counts")
check(ns:PrioIndex(ns.unitInfo.raid6) == 1 and ns:IsSkipped(ns.unitInfo.raid4), "the leader's priority and skip lists count")
check(Says(ns.L.SYNC_FOLLOW:sub(1, 10)), "you are told whose rules you follow")
local acks = Sent("^A:1:1:")
check(#acks == 1 and acks[1].chatType == "WHISPER" and acks[1].target == "Chef", "the leader gets an answer: you follow")
M.sent, M.printed = {}, {}
From("Chef", "R:2:1:1:" .. rules)
check(#Sent("^A:") == 0 and #M.printed == 0, "the same rules again: no answer, no message (a 40-man raid stays quiet)")

-- somebody without rank cannot impose rules
From("Lame", "R:7:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "tank", "only the raid leader or an assistant can share rules")

-- an assistant does not override the leader
From("Assist", "R:3:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "tank", "the leader's rules win over an assistant's")

-- local change while following: saved for later, said once
M.printed = {}
SlashCmdList.ANTIDOTE("profile detox")
check(ns.db.profile == "detox" and ns.cfg.profile == "tank", "a local change is saved for later")
check(Says(ns.L.SYNC_LOCAL_NOTE:sub(1, 12)), "and you are told why it does not apply yet")
SlashCmdList.ANTIDOTE("profile smart")

-- the leader stops: back to your own settings, then the assistant can lead
From("Chef", "X:1")
check(ns.cfg.profile == "smart" and ns.unitInfo.raid5.tier == "OTHER", "leader stops: back to your own settings")
From("Assist", "R:4:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "detox", "then an assistant's rules apply")
From("Chef", "R:2:1:1:" .. rules)
check(ns.cfg.profile == "tank", "and the leader's rules take over again")

-- rules in several parts, out of order
local long = "v3;custom;" .. table.concat(ns.DEFAULT_CUSTOM, ",") .. ";011m;roc;lame,aube,brume;;"
From("Chef", "R:9:2:2:" .. long:sub(41))
check(ns.cfg.profile == "tank", "half a message changes nothing")
From("Chef", "R:9:1:2:" .. long:sub(1, 40))
check(ns.cfg.profile == "custom" and #ns.cfg.customOrder == #ns.DEFAULT_CUSTOM and ns.cfg.includePets == true
    and ns.cfg.playerFirst == false, "a message in two parts, received out of order")

-- broken messages are ignored
From("Chef", "R:10:1:1:v9;tank;;110m;;;")
From("Chef", "R:11:1:1:v3;nonsense;;110m;;;;")
From("Chef", "R:12:1:1:v3;custom;FOO,BAR;110m;;;;")
From("Chef", "R:13:1:99:v3;tank")
check(ns.cfg.profile == "custom", "unknown version, unknown profile, bad order or bad parts are ignored")

-- the master loses their rank
Raid({ raid2 = { leader = false }, raid3 = { leader = true, assist = false } })
check(ns.cfg.profile == "smart" and ns:RaidRulesSource() == nil, "the master is no longer leader or assistant: rules dropped")

-- opting out
Raid()
From("Chef", "R:20:1:1:" .. rules)
check(ns.cfg.profile == "tank", "following again")
SlashCmdList.ANTIDOTE("sync off")
check(ns.cfg.profile == "smart", "/anti sync off: back to your own settings")
M.sent, M.printed = {}, {}
From("Chef", "R:21:1:1:" .. rules)
check(ns.cfg.profile == "smart" and Says(ns.L.SYNC_IGNORED:format("Chef")), "rules are ignored and you are told once")
check(#Sent("^A:21:0:") == 1, "the leader learns that you keep your own")
M.sent = {}
SlashCmdList.ANTIDOTE("sync on")
check(#Sent("^Q$") == 1, "/anti sync on asks for the rules again")
From("Chef", "R:22:1:1:" .. rules)
check(ns.cfg.profile == "tank", "and follows them")

-- answers wait for the end of combat
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.sent = {}
From("Chef", "R:23:1:1:v3;detox;;110m;;;;")
check(ns.cfg.profile == "detox", "rules received in combat apply at once")
check(#Sent("^A:23") == 0, "nothing is sent in combat")
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
check(#Sent("^A:23:1:") == 1, "the answer leaves after combat")

-- leaving the group
M.raid, M.party = false, false
M.units = { player = M.units.raid1 }
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
check(ns.cfg.profile == "smart" and ns:RaidRulesSource() == nil, "leaving the group: rules dropped")

-- MASTER SIDE: the player is the raid leader
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
M.sent, M.printed = {}, {}
ns.db.tankNames = { roc = true }
ns.db.priorityNames = { "lame" }
SlashCmdList.ANTIDOTE("master on")
local parts = Sent("^R:")
check(#parts >= 1 and parts[1].chatType == "RAID", "master on: the rules go to the raid channel")
do
    local seqN, n
    local buf = {}
    for _, m in ipairs(parts) do
        local s2, i, nn, part = m.msg:match("^R:(%d+):(%d+):(%d+):(.*)$")
        seqN, n = s2, tonumber(nn)
        buf[tonumber(i)] = part
    end
    local payload = table.concat(buf)
    check(payload == ns.EncodeRules(), "what is sent is exactly your own rules")
    local data = ns.DecodeRules(payload)
    check(data and data.profile == ns.db.profile and data.tankNames.roc and data.priorityNames[1] == "lame",
        "and it decodes back to the same rules")
end
M.sent = {}
M.fire("GROUP_ROSTER_UPDATE")
M.advance(4)
check(#Sent("^R:") == 0, "the master does not resend on every roster change")
From("Brume", "Q")
M.advance(1.2)
check(#Sent("^R:") >= 1, "a request (newcomer, /reload) gets the rules again")
-- answers
local lastSeq = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(lastSeq))
From("Lame", ("A:%d:0:1.0"):format(lastSeq))
M.printed = {}
SlashCmdList.ANTIDOTE("master")
check(Says(ns.L.STATUS_RULES_MASTER:format(2, 1)), "the master sees who answered and who follows")
-- a change is shared again, after combat only
M.inCombat = true
M.fire("PLAYER_REGEN_DISABLED")
M.sent = {}
SlashCmdList.ANTIDOTE("tank add Lame")
M.advance(2.5)
check(#Sent("^R:") == 0, "no rules are sent in combat")
M.inCombat = false
M.fire("PLAYER_REGEN_ENABLED")
check(#Sent("^R:") >= 1, "they leave as soon as combat ends")
-- addon chat restricted by the game
M.sent = {}
M.chatRestricted = true
SlashCmdList.ANTIDOTE("tank del Lame")
M.advance(2.5)
check(#Sent("^R:") == 0, "nothing is sent while the game restricts addon chat")
M.chatRestricted = false
M.fire("ADDON_RESTRICTION_STATE_CHANGED")
M.advance(1)
check(#Sent("^R:") >= 1, "sent once the restriction ends")
-- long lists: several parts, every message within 255 bytes
M.sent = {}
for i = 1, 30 do ns.db.priorityNames[#ns.db.priorityNames + 1] = "joueurnumero" .. i end
ns:BroadcastRules()
parts = Sent("^R:")
check(#parts >= 3, "long lists are cut into several messages (" .. #parts .. ")")
-- round trip: the same messages, received by a member, give the same rules
local expected = ns.EncodeRules()
SlashCmdList.ANTIDOTE("master off")
check(#Sent("^X:") == 1, "master off tells the group")
Raid() -- now Chef leads again and Aube is a simple member
M.sent = {}
local mine = ns.db.priorityNames
ns.db.priorityNames = {}
for _, m in ipairs(parts) do From("Chef", m.msg) end
check(#ns.cfg.priorityNames == #mine and ns.cfg.priorityNames[31] == "joueurnumero30",
    "round trip through the channel: a member gets exactly the master's rules")
ns.db.priorityNames, ns.db.tankNames = {}, {}
From("Chef", "X:99")
-- not leader nor assistant: master waits
M.sent, M.printed = {}, {}
SlashCmdList.ANTIDOTE("master on")
check(#Sent("^R:") == 0 and Says(ns.L.MASTER_NOT_ELIGIBLE:sub(1, 12)), "master needs to be leader or assistant")
Raid({ raid1 = { assist = true } })
M.advance(3.5)
check(#Sent("^R:") >= 1, "promoted to assistant: the rules leave")
-- a stop the game refused must not leave after newer rules (beta17)
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
check(#Sent("^R:") >= 1, "sharing again")
M.chatRestricted = true
SlashCmdList.ANTIDOTE("master off")
check(#Sent("^X:") == 0, "master off while the game refuses addon messages: the stop waits")
M.chatRestricted = false
M.sent = {}
SlashCmdList.ANTIDOTE("master on") -- messages go through again before the game says so
local newRules = #Sent("^R:")
M.fire("ADDON_RESTRICTION_STATE_CHANGED")
M.advance(3)
check(newRules >= 1 and #Sent("^X:") == 0, "the old stop no longer leaves after the new rules (it would cancel them on every screen)")
M.sent = {}
M.chatRestricted = true
SlashCmdList.ANTIDOTE("master off")
M.chatRestricted = false -- accepted again, with no event (too many messages, for example)
M.advance(2.5)
check(#Sent("^X:") == 1, "a stop the game refused leaves 2 s later, without waiting for a fight or a restriction to end")
-- (beta18) the largest rules the protocol allows: 40 tanks, 40 first, 40 skipped, 40 ignored debuffs
SlashCmdList.ANTIDOTE("master off")
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
local function Name(prefix, i) return (prefix .. "nomlongnumero"):sub(1, 9) .. ("%03d"):format(i) end -- 12 characters
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
for i = 1, 40 do
    ns.db.tankNames[Name("t", i)] = true
    ns.db.skipNames[Name("s", i)] = true
    ns.db.priorityNames[i] = Name("p", i)
end
local savedIgnore = ns.db.ignoreList
ns.db.ignoreList = {}
for i = 1, 40 do ns.db.ignoreList[i] = { name = ("Malédiction très longue numéro %02d"):format(i), classes = { WARRIOR = true, ROGUE = true } } end
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
local big = Sent("^R:")
local bigN = big[1] and tonumber(big[1].msg:match("^R:%d+:%d+:(%d+):")) or 0
check(bigN > 10 and #big == bigN, ("the largest rules leave in full (%d messages, more than the old limit of 10)"):format(bigN))
local bigPayload = ns.EncodeRules()
SlashCmdList.ANTIDOTE("master off")
-- received by a member
Raid()
for _, m in ipairs(big) do From("Chef", m.msg) end
check(ns:RaidRulesSource() == "Chef" and #ns.cfg.priorityNames == 40 and ns.cfg.tankNames[Name("t", 40)] and ns.cfg.skipNames[Name("s", 1)]
    and #ns.cfg.ignoreList == 40, "and a member gets all of them")
From("Chef", "X:1")
-- the game holds messages back: 10 at once, then one more each second
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
local realSendAM = C_ChatInfo.SendAddonMessage
local budget, lastRefill = 10, M.time
C_ChatInfo.SendAddonMessage = function(...)
    budget = math.min(10, budget + math.floor(M.time - lastRefill))
    lastRefill = lastRefill + math.floor(M.time - lastRefill)
    if budget <= 0 then return 3 end -- AddonMessageThrottle
    budget = budget - 1
    return realSendAM(...)
end
M.sent = {}
SlashCmdList.ANTIDOTE("master on")
local early = #Sent("^R:")
for _ = 1, 60 do M.advance(1) end
local got = Sent("^R:")
local seqs = {}
for _, m in ipairs(got) do seqs[m.msg:match("^R:(%d+):")] = true end
local nSeq = 0
for _ in pairs(seqs) do nSeq = nSeq + 1 end
check(early < bigN and #got == bigN and nSeq == 1, ("held back by the game: the rest leaves later, in order, with the same number (%d at once, %d in all)"):format(early, #got))
-- a newcomer asks while the rules are still on their way: they are sent again once the first ones have all left
budget = 0
lastRefill = M.time
M.sent = {}
From("Brume", "Q")
M.advance(1.5)
From("Lame", "Q")
for _ = 1, 120 do M.advance(1) end
local seqs2 = {}
for _, m in ipairs(Sent("^R:")) do seqs2[m.msg:match("^R:(%d+):")] = (seqs2[m.msg:match("^R:(%d+):")] or 0) + 1 end
local complete = 0
for _, c in pairs(seqs2) do if c == bigN then complete = complete + 1 end end
check(complete >= 1, "a request while the rules are on their way: they end up complete")
C_ChatInfo.SendAddonMessage = realSendAM
ns.db.ignoreList = savedIgnore
ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
SlashCmdList.ANTIDOTE("master off")
-- demoted, then promoted again: the rules are shared again on their own
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
SlashCmdList.ANTIDOTE("master on")
M.advance(1)
Raid({ raid1 = { leader = false }, raid2 = { leader = true } })
M.advance(1)
M.sent = {}
Raid({ raid1 = { assist = true }, raid2 = { leader = true } })
M.advance(3.5)
check(#Sent("^R:") >= 1, "a master demoted, then promoted again, shares their rules again")
-- who follows: only answers to the current rules count
M.sent = {}
ns:BroadcastRules()
local s1 = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(s1))
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 1), "Brume follows the current rules")
ns.db.priorityNames = { "lame" }
M.sent = {}
ns:BroadcastRules()
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 0), "new rules: Brume no longer counts until they answer them")
local s2 = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
From("Brume", ("A:%d:1:1.0"):format(s2))
M.sent = {}
ns:BroadcastRules() -- the same rules again (a newcomer asked): answers stay valid
check(ns:SyncStatusText() == ns.L.STATUS_RULES_MASTER:format(1, 1), "the same rules sent again: their answer still counts")
ns.db.priorityNames = {}
-- (beta19) messages from outside the group
SlashCmdList.ANTIDOTE("master off")
Raid({ raid1 = { leader = true }, raid2 = { leader = false } })
SlashCmdList.ANTIDOTE("master on")
M.advance(1)
local function Whisper(sender, text) M.fire("CHAT_MSG_ADDON", "Antidote", text, "WHISPER", sender) M.advance(0.1) end
local statusBefore = ns:SyncStatusText()
Whisper("Inconnu Ailleurs", "A:1:1:1.0")
check(ns:SyncStatusText() == statusBefore, "an answer whispered by someone outside the group is not counted")
Whisper("Brume", "A:1:1:1.0")
check(ns:SyncStatusText() ~= statusBefore, "a group member's whispered answer is")
-- (beta20) an answer to rules the master never sent (a number from before their /reload, or forged)
M.sent = {}
ns:BroadcastRules()
local current = tonumber(Sent("^R:")[1].msg:match("^R:(%d+):"))
local beforeForged = ns:SyncStatusText()
Whisper("Lame", ("A:%d:1:1.0"):format(current + 999))
check(ns:SyncStatusText() == beforeForged, "an answer to rules never sent is not counted")
Whisper("Lame", ("A:%d:1:1.0"):format(current))
check(ns:SyncStatusText() ~= beforeForged, "the same member answering the current rules is")
M.sent = {}
for _ = 1, 5 do Whisper("Inconnu Ailleurs", "Q") M.advance(1.2) end
check(#Sent("^R:") == 0, "requests whispered from outside the group do not make the master send their rules again")
SlashCmdList.ANTIDOTE("master off")
Raid()
local fake = "v3;tank;;111m;;;;"
Whisper("Chef Ailleurs", "R:1:1:1:" .. fake)
check(ns:RaidRulesSource() == nil, "rules whispered by a namesake of the raid leader are ignored")
From("Chef", "R:1:1:1:" .. fake)
check(ns:RaidRulesSource() == "Chef", "the same rules from the raid leader, on the raid channel, are followed")
Whisper("Chef Ailleurs", "X:1")
check(ns:RaidRulesSource() == "Chef", "a stop whispered by a namesake changes nothing")
From("Chef", "X:1")
check(ns:RaidRulesSource() == nil, "the raid leader's own stop does")
SlashCmdList.ANTIDOTE("master off")
ns.cdb.master = false
check(#M.errors == 0, "no Lua errors with the raid rules: " .. table.concat(M.errors, " | "))
