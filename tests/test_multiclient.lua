-- Several Antidote clients side by side, each in its own simulated game, linked
-- by a fake addon channel: raid rules shared by the raid leader under latency,
-- duplicates, lost messages, loading screens, reloads, rank changes and two masters.
-- Messages from one player keep their order (as in WoW); everything else is free.
-- Usage: lua5.1 test_multiclient.lua [addon dir]
package.path = "./?.lua;" .. package.path
local dir = arg[1] or "../Antidote"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end

local pass, fail = 0, 0
local function check(cond, msg)
    if cond then pass = pass + 1 else fail = fail + 1; io.write("  FAIL: ", msg, "\n") end
end
local function section(name) io.write("\n== ", name, "\n") end

------------------------------------------------------------------------
-- The raid (the same on every screen); Chef leads, Aube assists
------------------------------------------------------------------------
local ROSTER
local function NewRoster()
    ROSTER = {
        { name = "Chef", class = "WARRIOR", role = "TANK", leader = true },
        { name = "Aube", class = "PRIEST", role = "HEALER", assist = true },
        { name = "Brume", class = "PRIEST", role = "HEALER" },
        { name = "Cendre", class = "PRIEST", role = "HEALER" },
        { name = "Roc", class = "WARRIOR", role = "DAMAGER" },
        { name = "Lame", class = "ROGUE", role = "DAMAGER" },
    }
end

------------------------------------------------------------------------
-- Clients and the fake addon channel
------------------------------------------------------------------------
local clients, byName, net

local function Fresh(seed)
    NewRoster()
    clients, byName = {}, {}
    net = { time = 0, queue = {}, counter = 0, last = {}, dup = 0, latency = function() return 0.05 end, drop = nil }
    math.randomseed(seed or 1)
end

local function NewClient(me, saved)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local chunk = assert(loadfile("wowmock.lua"))
    setfenv(chunk, env)
    local M = chunk()
    M.raid = true
    M.units = {}
    for i, p in ipairs(ROSTER) do
        M.units["raid" .. i] = { name = p.name, surname = "Val", class = p.class, role = p.role, leader = p.leader, assist = p.assist,
            friendly = true, inRange = true, auras = {}, group = 1 }
        if p.name == me then M.units.player = M.units["raid" .. i] end
    end
    M.known = {}
    if M.units.player.class == "PRIEST" then M.known = { [527] = true, [988] = true, [552] = true, [528] = true } end
    M.playerTypes = { Magic = true, Disease = true }
    env.AntidoteDB = saved and saved.db or nil
    env.AntidoteCharDB = saved and saved.cdb or nil
    local ns = M.loadAddon(dir, files)
    M.fire("ADDON_LOADED", "Antidote")
    M.fire("PLAYER_LOGIN")
    M.fire("PLAYER_ENTERING_WORLD")
    local c = { name = me, env = env, M = M, ns = ns, sentIndex = #M.sent, loading = false }
    for i, o in ipairs(clients) do if o.name == me then table.remove(clients, i) break end end
    clients[#clients + 1] = c
    byName[me] = c
    return c
end

-- Messages one player sends reach each other player in the order sent.
local function Route()
    for _, c in ipairs(clients) do
        local sent = c.M.sent
        for i = c.sentIndex + 1, #sent do
            local m = sent[i]
            local targets = {}
            if m.chatType == "WHISPER" then
                local t = byName[(m.target or ""):gsub("[ %-].*$", "")]
                if t then targets[1] = t end
            else
                for _, o in ipairs(clients) do if o ~= c then targets[#targets + 1] = o end end
            end
            for _, t in ipairs(targets) do
                local copies = (math.random() < net.dup) and 2 or 1
                for _ = 1, copies do
                    if not (net.drop and net.drop(c, t, m.msg)) then
                        local key = c.name .. ">" .. t.name
                        local at = math.max(net.time + net.latency(), net.last[key] or 0)
                        net.last[key] = at
                        net.counter = net.counter + 1
                        net.queue[#net.queue + 1] = { at = at, n = net.counter, from = c, to = t, msg = m.msg, chatType = m.chatType, prefix = m.prefix }
                    end
                end
            end
        end
        c.sentIndex = #sent
    end
end

local function Deliver()
    table.sort(net.queue, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end)
    local keep = {}
    for _, q in ipairs(net.queue) do
        if q.at <= net.time then
            -- a client in a loading screen, or gone, loses what arrives meanwhile
            if not q.to.loading and byName[q.to.name] == q.to then
                q.to.M.fire("CHAT_MSG_ADDON", q.prefix or "Antidote", q.msg, q.chatType, q.from.name .. " Val")  -- WoW Forever: the full name
            end
        else
            keep[#keep + 1] = q
        end
    end
    net.queue = keep
end

local function Run(seconds)
    for _ = 1, math.floor(seconds / 0.1 + 0.5) do
        net.time = net.time + 0.1
        for _, c in ipairs(clients) do c.M.advance(0.1) end
        Route()
        Deliver()
    end
end

local function SetRank(name, leader, assist)
    for i, p in ipairs(ROSTER) do
        if p.name == name then
            p.leader, p.assist = leader, assist
            for _, c in ipairs(clients) do c.M.units["raid" .. i].leader, c.M.units["raid" .. i].assist = leader, assist end
        end
    end
    for _, c in ipairs(clients) do c.M.fire("GROUP_ROSTER_UPDATE") end
end

local function LoadingScreen(c, seconds)
    c.loading = true
    Run(seconds)
    c.loading = false
    c.M.fire("PLAYER_ENTERING_WORLD")
end

local function Cmd(c, text) c.env.SlashCmdList.ANTIDOTE(text) end

-- Chef shares "tank first, Roc is a tank, Lame first" (and, if long, many first names)
local function ChefRules(chef, long)
    local db = chef.ns.db
    db.profile = "tank"
    db.tankNames = { ["roc val"] = true }
    db.priorityNames = { "lame val" }
    if long then for i = 1, 30 do db.priorityNames[#db.priorityNames + 1] = "joueurnumero" .. i end end
end

local function Follows(c, master)
    return c.ns:RaidRulesSource() == master .. " Val" and c.ns.cfg.profile == "tank" and c.ns.cfg.priorityNames[1] == "lame val"
end

local function Status(chef, users, following)
    return chef.ns:SyncStatusText() == chef.ns.L.STATUS_RULES_MASTER:format(users, following)
end

local function Standard(seed, long)
    Fresh(seed)
    local chef = NewClient("Chef")
    local aube, brume, cendre = NewClient("Aube"), NewClient("Brume"), NewClient("Cendre")
    Run(4)
    ChefRules(chef, long)
    return chef, aube, brume, cendre
end

------------------------------------------------------------------------
-- Scenarios
------------------------------------------------------------------------
section("Normal channel")
do
    local chef, aube, brume, cendre = Standard(1)
    Cmd(chef, "master on")
    Run(6)
    check(Follows(aube, "Chef") and Follows(brume, "Chef") and Follows(cendre, "Chef"), "the three priests follow the raid leader's rules")
    check(Status(chef, 3, 3), "the master sees 3 answers, 3 followers: " .. chef.ns:SyncStatusText())
end

section("Every message twice")
do
    local chef, aube, brume, cendre = Standard(2, true)
    net.dup = 1
    Cmd(chef, "master on")
    Run(8)
    check(Follows(aube, "Chef") and Follows(brume, "Chef") and Follows(cendre, "Chef"), "duplicates change nothing: everyone follows")
    check(Status(chef, 3, 3), "each member counted once: " .. chef.ns:SyncStatusText())
end

section("Slow, uneven channel (0.05 to 2 s per message)")
do
    local chef, aube, brume, cendre = Standard(3, true)
    net.latency = function() return 0.05 + math.random() * 1.95 end
    Cmd(chef, "master on")
    Run(15)
    check(Follows(aube, "Chef") and Follows(brume, "Chef") and Follows(cendre, "Chef"), "everyone follows")
    chef.ns.db.priorityNames[1] = "roc val"
    chef.ns:OnLocalRulesChanged()
    Run(15)
    local ok = true
    for _, c in ipairs({ aube, brume, cendre }) do ok = ok and c.ns.cfg.priorityNames[1] == "roc val" end
    check(ok, "a change reaches everyone")
    check(Status(chef, 3, 3), "and everyone answered it: " .. chef.ns:SyncStatusText())
end

section("A loading screen during the sharing")
do
    local chef, aube, brume, cendre = Standard(4)
    Cmd(chef, "master on")
    LoadingScreen(brume, 6) -- Brume zones in while the rules go out
    check(not Follows(brume, "Chef"), "(Brume missed the rules)")
    Run(10)
    check(Follows(brume, "Chef"), "after the loading screen, Brume gets the rules")
    -- a change made while Brume is in another loading screen
    chef.ns.db.priorityNames[1] = "roc val"
    chef.ns:OnLocalRulesChanged()
    LoadingScreen(brume, 5)
    Run(10)
    check(brume.ns.cfg.priorityNames[1] == "roc val", "a change sent during a loading screen is caught up afterwards")
end

section("Lost messages (30 % of the rules to Cendre)")
do
    local chef, aube, brume, cendre = Standard(5, true)
    net.drop = function(from, to, msg) return to.name == "Cendre" and msg:sub(1, 2) == "R:" and math.random() < 0.3 end
    Cmd(chef, "master on")
    Run(90)
    check(Follows(aube, "Chef") and Follows(brume, "Chef"), "the others follow")
    check(Follows(cendre, "Chef"), "Cendre ends up with complete rules despite the losses")
end

section("The master reloads")
do
    local chef, aube, brume, cendre = Standard(6)
    Cmd(chef, "master on")
    Run(6)
    local saved = { db = chef.env.AntidoteDB, cdb = chef.env.AntidoteCharDB }
    chef = NewClient("Chef", saved) -- /reload: same saved settings, fresh memory (counter back to 0)
    Run(10)
    check(Follows(aube, "Chef") and Follows(brume, "Chef") and Follows(cendre, "Chef"), "everyone still follows")
    check(Status(chef, 3, 3), "the master knows who follows again: " .. chef.ns:SyncStatusText())
    chef.ns.db.priorityNames[1] = "roc val"
    chef.ns:OnLocalRulesChanged()
    Run(10)
    local ok = true
    for _, c in ipairs({ aube, brume, cendre }) do ok = ok and c.ns.cfg.priorityNames[1] == "roc val" end
    check(ok, "his next change reaches everyone")
end

section("Demoted, promoted again")
do
    local chef, aube, brume, cendre = Standard(7)
    Cmd(chef, "master on")
    Run(6)
    SetRank("Chef", false, false)
    SetRank("Roc", true, false)
    Run(4)
    check(brume.ns:RaidRulesSource() == nil and cendre.ns:RaidRulesSource() == nil, "Chef no longer leads nor assists: his rules are dropped")
    SetRank("Chef", false, true)
    Run(8)
    check(Follows(brume, "Chef") and Follows(cendre, "Chef"), "promoted to assistant: everyone follows him again")
end

section("Two masters: the raid leader wins, his assistant takes over")
do
    local chef, aube, brume, cendre = Standard(8)
    aube.ns.db.profile = "detox"
    aube.ns.db.priorityNames = { "brume" }
    Cmd(chef, "master on")
    Run(3)
    Cmd(aube, "master on")
    Run(8)
    check(Follows(brume, "Chef") and Follows(cendre, "Chef"), "the raid leader's rules win")
    Cmd(chef, "master off")
    Run(10)
    check(brume.ns:RaidRulesSource() == "Aube Val" and cendre.ns:RaidRulesSource() == "Aube Val" and brume.ns.cfg.profile == "detox",
        "the raid leader stops sharing: his assistant's rules take over")
end

section("The raid leader loses his rank: his assistant's rules take over")
do
    local chef, aube, brume, cendre = Standard(10)
    aube.ns.db.profile = "detox"
    aube.ns.db.priorityNames = { "brume" }
    Cmd(chef, "master on")
    Run(3)
    Cmd(aube, "master on")
    Run(8)
    check(Follows(brume, "Chef") and Follows(cendre, "Chef"), "the raid leader's rules win")
    SetRank("Chef", false, false) -- he hands the lead to Roc and is no longer assistant
    SetRank("Roc", true, false)
    Run(10)
    check(brume.ns:RaidRulesSource() == "Aube Val" and cendre.ns:RaidRulesSource() == "Aube Val" and cendre.ns.cfg.profile == "detox",
        "the assistant who shares too takes over")
end

section("Everything at once (duplicates, delays, losses, loading screens)")
do
    local chef, aube, brume, cendre = Standard(9, true)
    net.dup = 0.3
    net.latency = function() return 0.05 + math.random() * 1.5 end
    net.drop = function(from, to, msg) return math.random() < 0.15 end
    Cmd(chef, "master on")
    LoadingScreen(cendre, 4)
    Run(30)
    chef.ns.db.priorityNames[1] = "roc val"
    chef.ns:OnLocalRulesChanged()
    LoadingScreen(aube, 3)
    Run(120)
    local ok = true
    for _, c in ipairs({ aube, brume, cendre }) do ok = ok and c.ns:RaidRulesSource() == "Chef Val" and c.ns.cfg.priorityNames[1] == "roc val" end
    check(ok, "everyone ends up with the latest rules")
end

section("Covered groups shared by the master (beta38)")
do
    local chef, aube, brume, cendre = Standard(11)
    chef.ns.db.cover = true
    aube.ns.db.cover = false
    Cmd(chef, "master on")
    Run(8)
    local ok = true
    for _, c in ipairs({ aube, brume, cendre }) do ok = ok and Follows(c, "Chef") and c.ns.cfg.cover == true end
    check(ok, "the raid leader turns covered groups on: every member applies it")
    check(aube.ns.db.cover == false, "a member's own setting is kept (back when he stops following)")
    chef.ns.db.cover = false
    chef.ns:OnLocalRulesChanged()
    Run(8)
    ok = true
    for _, c in ipairs({ aube, brume, cendre }) do ok = ok and c.ns.cfg.cover == false end
    check(ok, "turned off by the leader: off for everyone")
end

------------------------------------------------------------------------
-- Learned debuffs exchanged between Antidotes (beta39)
------------------------------------------------------------------------
local LETTERS = { M = "Magic", C = "Curse", D = "Disease", P = "Poison" }
-- c's Antidote saw these debuffs (ids from + 1 .. from + n) out of combat.
local function Seed(c, from, n, letter)
    for i = 1, n do c.ns.learned[from + i] = { t = LETTERS[letter], at = 1 } end
    c.ns:BuildKnown()
end
-- c sees a debuff on a raid member (out of combat).
local function See(c, index, id, kind)
    c.M.units["raid" .. index].auras = { { id = id, type = kind, spellId = id, name = "Aura " .. id } }
    c.M.fire("UNIT_AURA", "raid" .. index)
end
local function Knows(c, from, n)
    for i = 1, n do if not c.ns.known[from + i] then return false end end
    return true
end
local function Count(c)
    local n = 0
    for _ in pairs(c.ns.known) do n = n + 1 end
    return n
end
-- messages of the learned-debuff channel sent by c (kind: "E", "D", "B" or nil for all)
local function Sent(c, kind, from)
    local n = 0
    for i = (from or 0) + 1, #c.M.sent do
        local m = c.M.sent[i]
        if m.prefix == "AntidoteK" and (not kind or m.msg:sub(1, 1) == kind) then n = n + 1 end
    end
    return n
end
local function Errors()
    local n = 0
    for _, c in ipairs(clients) do n = n + #c.M.errors end
    return n
end
-- pending: received from one player only (beta40)
local function Pending(c, id) return c.ns.KnownInternals.pending[id] end
local function Holds(c, from, n) -- known or pending
    for i = 1, n do if not (c.ns.known[from + i] or Pending(c, from + i)) then return false end end
    return true
end
local function PendingAll(c, from, n)
    for i = 1, n do if c.ns.known[from + i] or not Pending(c, from + i) then return false end end
    return true
end

section("Learned debuffs: a new one reaches the group at once, used once two saw it (beta39, beta40)")
do
    Fresh(21)
    local aube, brume, roc = NewClient("Aube"), NewClient("Brume"), NewClient("Roc")
    Run(10)
    See(aube, 6, 500001, "Curse")
    Run(4)
    check(Pending(brume, 500001) and Pending(roc, 500001) and not brume.ns.known[500001] and not roc.ns.known[500001],
        "a priest sees a curse on the rogue: the others hold it, pending (one player said it)")
    check(aube.ns.known[500001] and not aube.ns.known[500001].r, "for the one who saw it, it is his own")
    check(Sent(aube, "E") == 1 and Sent(brume, "E") == 0, "one message, from the one who saw it")
    See(brume, 6, 500001, "Curse")
    Run(4)
    local e = roc.ns.known[500001]
    check(brume.ns.known[500001] and not brume.ns.known[500001].r and e and e.t == "Curse" and e.r,
        "the other priest sees it too: his own, and the warrior's Antidote now has it from two players")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: someone joins with nothing (beta39, beta40)")
do
    Fresh(22)
    local aube, brume, roc = NewClient("Aube"), NewClient("Brume"), NewClient("Roc")
    Seed(aube, 510000, 120, "D")
    Seed(brume, 510000, 120, "D")
    Seed(roc, 510000, 120, "D")
    Run(30)
    local marks = {}
    for _, c in ipairs({ aube, brume, roc }) do marks[c] = #c.M.sent end
    local cendre = NewClient("Cendre")
    Run(60)
    check(Knows(cendre, 510000, 120) and Count(cendre) == 120, "the newcomer gets all 120 debuffs, usable (sent by one, confirmed by another)")
    local dumps, answers = 0, 0
    for _, c in ipairs({ aube, brume, roc }) do
        if Sent(c, "B", marks[c]) > 0 then dumps = dumps + 1 end
        answers = answers + Sent(c, "E", marks[c])
    end
    check(dumps == 1, "only one player sends them (" .. dumps .. ")")
    check(Sent(cendre, "Q") >= 1 and answers <= 8, "one question, about one answer per 25 debuffs (" .. Sent(cendre, "Q") .. " questions, " .. answers .. " answers)")
    local total = Sent(cendre)
    for _, c in ipairs({ aube, brume, roc }) do total = total + Sent(c, nil, marks[c]) end
    check(total <= 24, "a handful of messages for 120 debuffs (" .. total .. ")")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: a big list, two newcomers at once (beta39, beta40)")
do
    Fresh(26)
    local aube, roc = NewClient("Aube"), NewClient("Roc")
    Seed(aube, 600000, 800, "M")
    Seed(roc, 600000, 800, "M")
    Run(30)
    local marks = { [aube] = #aube.M.sent, [roc] = #roc.M.sent }
    local brume, cendre = NewClient("Brume"), NewClient("Cendre")
    Seed(cendre, 700000, 30, "C")
    Run(150)
    check(Knows(brume, 600000, 800) and Knows(cendre, 600000, 800), "800 debuffs two players know: both newcomers can use them")
    check(PendingAll(brume, 700000, 30) and PendingAll(aube, 700000, 30) and PendingAll(roc, 700000, 30) and Count(cendre) == 830,
        "30 only one player knows: the others hold them, pending")
    local total = Sent(brume) + Sent(cendre) + Sent(aube, nil, marks[aube]) + Sent(roc, nil, marks[roc])
    check(total <= 95, "about one message per 25 debuffs, twice: sent, then confirmed (" .. total .. " messages)")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: the newcomer knows some the others lack (beta39, beta40)")
do
    Fresh(23)
    local aube, brume = NewClient("Aube"), NewClient("Brume")
    Seed(aube, 520000, 40, "M")
    Seed(brume, 520000, 40, "M")
    Run(30)
    local cendre = NewClient("Cendre")
    Seed(cendre, 520000, 10, "M") -- 10 in common
    Seed(cendre, 530000, 7, "P") -- 7 nobody else has
    Run(60)
    check(Knows(cendre, 520000, 40) and PendingAll(aube, 530000, 7) and PendingAll(brume, 530000, 7),
        "everyone ends up with every debuff: the 7 only he knows wait for a second player")
    check(Count(aube) == 40 and Count(brume) == 40 and Count(cendre) == 47, "40, 40 and 47 usable, no duplicates")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: loading screen, combat, duplicates, delays (beta39)")
do
    Fresh(24)
    net.dup = 0.3
    net.latency = function() return 0.05 + math.random() * 1.5 end
    local aube, brume, cendre = NewClient("Aube"), NewClient("Brume"), NewClient("Cendre")
    Run(20)
    -- Brume is in a loading screen while Aube sees three debuffs
    brume.loading = true
    See(aube, 6, 540001, "Poison")
    Run(1)
    See(aube, 5, 540002, "Magic")
    Run(1)
    See(aube, 1, 540003, "Disease")
    Run(5)
    brume.loading = false
    brume.M.fire("PLAYER_ENTERING_WORLD")
    check(not Pending(brume, 540001) and Pending(cendre, 540003), "lost during the loading screen")
    Run(60)
    check(Holds(brume, 540000, 3), "after the loading screen, he catches up")
    -- in combat nothing leaves; it goes after the fight
    cendre.M.inCombat = true
    cendre.M.fire("PLAYER_REGEN_DISABLED")
    local mark = #cendre.M.sent
    See(cendre, 6, 540004, "Curse") -- seen just before (auras readable): sent in combat? no
    Run(5)
    check(Sent(cendre, nil, mark) == 0, "nothing sent in combat")
    cendre.M.inCombat = false
    cendre.M.fire("PLAYER_REGEN_ENABLED")
    Run(5)
    check(Pending(aube, 540004) and Pending(brume, 540004), "sent when the fight ends")
    check(Errors() == 0, "no Lua errors (every message under 255 bytes)")
end

section("Learned debuffs: sharing switched off on one client (beta39)")
do
    Fresh(25)
    local aube, brume = NewClient("Aube"), NewClient("Brume")
    Cmd(brume, "learned share off")
    Run(10)
    See(aube, 6, 550001, "Curse")
    See(brume, 5, 550002, "Magic")
    Run(10)
    check(not Pending(brume, 550001) and not Pending(aube, 550002) and brume.ns.known[550002], "off: he learns for himself, sends and takes nothing")
    Cmd(brume, "learned share on")
    Run(60)
    check(Pending(brume, 550001) and Pending(aube, 550002), "on again: both catch up")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: two Antidotes alone, then a third (beta40)")
do
    Fresh(27)
    local aube = NewClient("Aube")
    Seed(aube, 560000, 100, "C")
    Run(5)
    local brume = NewClient("Brume")
    Run(60)
    check(PendingAll(brume, 560000, 100), "what the other learned elsewhere: pending (one player said it)")
    check(Sent(brume, "Q") == 0, "nobody else to ask: no question")
    local marks = { [aube] = #aube.M.sent, [brume] = #brume.M.sent }
    for _ = 1, 3 do
        LoadingScreen(brume, 2)
        Run(30)
    end
    check(Sent(aube, "B", marks[aube]) == 0 and Sent(aube, "E", marks[aube]) == 0 and Sent(brume, "Q", marks[brume]) == 0,
        "three loading screens: nothing sent again (his digest counts what he holds from Aube)")
    local cendre = NewClient("Cendre")
    Seed(cendre, 560000, 100, "C")
    Run(60)
    check(Knows(brume, 560000, 100), "a third Antidote who knows them joins: Brume asks, he answers, usable")
    check(Errors() == 0, "no Lua errors")
end

section("Learned debuffs: one player alone says it, nobody passes it on (beta40)")
do
    Fresh(28)
    local aube, brume, lame = NewClient("Aube"), NewClient("Brume"), NewClient("Lame")
    Run(10)
    -- Lame's Antidote claims 20 debuffs nobody else ever saw
    Seed(lame, 570000, 20, "M")
    lame.M.fire("PLAYER_ENTERING_WORLD")
    Run(60)
    check(PendingAll(aube, 570000, 20) and PendingAll(brume, 570000, 20), "held pending by the others")
    See(aube, 6, 570100, "Magic") -- one Aube saw himself
    Run(5)
    local rang, own = false, false
    for _, r in pairs(aube.M.auraSounds) do
        if r.info.spellID > 570000 and r.info.spellID <= 570020 then rang = true end
        if r.info.spellID == 570100 then own = true end
    end
    check(own and not rang, "no sound registered for them (one is, for a debuff Aube saw)")
    Cmd(lame, "learned share off")
    Run(5)
    local cendre = NewClient("Cendre")
    Run(90)
    local got = false
    for i = 1, 20 do if cendre.ns.known[570000 + i] or Pending(cendre, 570000 + i) then got = true end end
    check(not got, "a newcomer never gets them from the others: what is pending is not passed on")
    check(Errors() == 0, "no Lua errors")
end

local errors = 0
for _, c in ipairs(clients) do errors = errors + #c.M.errors end
check(errors == 0, "no Lua errors")

io.write(string.format("\n%d passed, %d failed\n", pass, fail))
os.exit(fail == 0 and 0 or 1)
