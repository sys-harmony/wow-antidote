-- Antidote tests - Learned debuffs shared with the group, confirmed by two players.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, World13, SetAuras, ClearLearned, Fight, Has = T.M, T.ns, T.check, T.section, T.World13, T.SetAuras, T.ClearLearned, T.Fight, T.Has

section("Debuffs learned by everyone, shared, rung by the game (beta39)")
do
    World13()
    M.errors, M.blocked, M.sent = {}, {}, {}
    ClearLearned()
    M.aurasSecret = true
    M.auraSounds = {}
    local K = ns.KnownInternals
    local function Sent(prefix)
        local t = {}
        for _, m in ipairs(M.sent) do if m.prefix == prefix then t[#t + 1] = m end end
        return t
    end
    local function Regs()
        local t, n = {}, 0
        for _, r in pairs(M.auraSounds) do t[r.info.unitToken .. ":" .. r.info.spellID] = true n = n + 1 end
        return t, n
    end
    -- 1) every type is learned, even the ones your class does not cure
    SetAuras("raid4", { { id = 3901, type = "Curse", spellId = 391001, name = "Malédiction de Tranchebauge" } })
    SetAuras("raid3", { { id = 3902, type = "Poison", spellId = 391002, name = "Venin" } })
    SetAuras("raid5", { { id = 3903, type = nil, spellId = 391003, name = "Faiblesse" } })
    local c1, c2 = ns.known[391001], ns.known[391002]
    check(c1 and c1.t == "Curse" and not c1.r and c1.n == "Malédiction de Tranchebauge" and ns.learned[391001] == c1,
        "a priest learns a curse they cannot cure (for the mages), saved for every character")
    check(c2 and c2.t == "Poison" and ns.known[391003] == nil, "a poison too; a debuff without a dispel type is not")
    check(c1.z == 0 and c1.s == 2, "with its instance and the secrecy the game gives it")
    -- 2) the game hides auras in combat: nothing learned then, but what remains is learned at the end
    Fight(true)
    SetAuras("raid4", { { id = 3904, type = "Magic", spellId = 391004, name = "Sommeil" } })
    M.advance(1)
    check(ns.known[391004] == nil, "in combat the spell is secret: not learned")
    Fight(false)
    M.advance(1)
    check(ns.known[391004] and ns.known[391004].t == "Magic", "still there when the fight ends: learned at once")
    SetAuras("raid4", {})
    SetAuras("raid3", {})
    -- 3) sounds: every known debuff of your types, for each player; none for the others
    M.advance(1.5)
    local regs, n = Regs()
    check(regs["raid2:391004"] and regs["raid6:391004"] and not regs["raid4:391001"] and not regs["raid3:391002"] and n == 6,
        "the game rings for the magic debuff on the 6 players, not for the curse or the poison (a priest cures neither): " .. n)
    check(#M.blocked == 0, "registered out of combat only")
    -- 4) no more cap of 16: 80 diseases, registered a few hundred calls per frame
    for i = 1, 80 do
        M.units.raid5.auras = { { id = 39100 + i, type = "Disease", spellId = 392000 + i, name = "Peste " .. i } }
        M.fire("UNIT_AURA", "raid5")
        M.advance(0.3)
    end
    M.units.raid5.auras = {}
    M.fire("UNIT_AURA", "raid5")
    M.advance(0.3)
    M.auraSounds = {}
    for _, h in pairs(ns.Engine.soundHandles) do for k in pairs(h) do h[k] = nil end end
    for k in pairs(ns.Engine.soundHandles) do ns.Engine.soundHandles[k] = nil end
    ns.Engine:RefreshSounds()
    local _, first = Regs()
    M.advance(0.1)
    local _, all = Regs()
    check(first == 300 and all == 81 * 6, "81 debuffs x 6 players: 300 registrations in the first frame, all " .. all .. " right after (" .. first .. ")")
    check(ns.Engine.soundSpells == 81 and ns.Engine.soundCount == 486, "counted for /anti status")
    -- 5) ignored for a class: no sound for that class (Sonic Burst on the warrior and the rogue)
    SetAuras("raid5", { { id = 3905, type = "Magic", spellId = 8281, name = "Explosion sonique" } })
    SetAuras("raid5", {})
    M.advance(1.5)
    regs = Regs()
    check(regs["raid5:8281"] and regs["raid4:8281"] and not regs["raid2:8281"] and not regs["raid3:8281"],
        "an ignored debuff (Sonic Burst on warriors and rogues) does not ring for them")
    SlashCmdList.ANTIDOTE("ignore add 391004")
    M.advance(1.5)
    regs = Regs()
    check(not regs["raid5:391004"] and not regs["raid2:391004"] and regs["raid5:8281"], "ignored for everyone: its sounds are removed, the others stay")
    SlashCmdList.ANTIDOTE("ignore del 391004")
    -- 6) received from other Antidotes of the group: used once two players sent it (beta40)
    M.missingSpells[393003] = true
    M.helpfulSpells[393004] = true
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393002X,393003M,393004C,393005p47,abc,391001D", "RAID", "Tankou")
    local p1 = K.pending[393001]
    check(not ns.known[393001] and p1 and p1.t == "Magic" and p1.w.tankou == "M" and ns.learned[393001] == p1,
        "from one player: kept pending (saved), not used")
    check(not ns.known[393002] and not ns.known[393003] and not ns.known[393004]
        and not K.pending[393002] and not K.pending[393003] and not K.pending[393004],
        "refused: an unknown type, a spell that does not exist, a buff")
    M.advance(1.5)
    check(not Regs()["raid3:393001"], "pending: no sound")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393005p47", "RAID", "Tankou")
    check(not ns.known[393001] and K.pending[393001], "the same player again: still pending")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393001M,393005p47", "RAID", "Voleur")
    local r1, r5 = ns.known[393001], ns.known[393005]
    check(r1 and r1.t == "Magic" and r1.r and r1.w == nil and r1.s == 2 and not K.pending[393001],
        "a second player: usable, marked received, secrecy asked here")
    check(r5 and r5.t == "Poison" and r5.cc and r5.z == 47, "crowd control and instance come with it")
    check(ns.known[391001].t == "Curse" and not ns.known[391001].r, "what I saw myself is never replaced by what others say")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393006M", "RAID", "Inconnu")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393007M", "WHISPER", "Tankou")
    check(not ns.known[393006] and not ns.known[393007], "nothing from outside the group, nor by whisper")
    SetAuras("raid6", { { id = 3906, type = "Magic", spellId = 393001, name = "Brûlure" } })
    SetAuras("raid6", {})
    check(not ns.known[393001].r, "a received debuff seen here later: no longer marked received")
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:393010C", "RAID", "Tankou")
    SetAuras("raid6", { { id = 3912, type = "Magic", spellId = 393010, name = "Brûlure" } })
    SetAuras("raid6", {})
    check(ns.known[393010] and ns.known[393010].t == "Magic" and not ns.known[393010].r and not K.pending[393010],
        "pending with a wrong type: seen here, the game's type wins and it is your own")
    M.advance(1.5)
    regs = Regs()
    check(regs["raid3:393001"] and regs["raid3:393010"], "received from two players or seen here: rings in combat like the others")
    M.advance(2.5) -- the debuff seen here goes out (a first-hand report)
    -- 7) a new debuff seen here goes to the group at once (out of combat)
    M.sent = {}
    SetAuras("raid3", { { id = 3907, type = "Disease", spellId = 394001, name = "Rage" } })
    M.advance(2.5)
    local out = Sent("AntidoteK")
    check(#out == 1 and out[1].msg == "E1:394001D0" and out[1].chatType == "RAID", "sent to the group: " .. tostring(out[1] and out[1].msg))
    M.sent = {}
    SetAuras("raid3", { { id = 3908, type = "Disease", spellId = 394001, name = "Rage" } })
    M.advance(2.5)
    check(#Sent("AntidoteK") == 0, "known already: not sent again")
    SetAuras("raid3", {})
    -- a fight starts before it leaves: it waits for the end of the fight
    SetAuras("raid3", { { id = 3909, type = "Poison", spellId = 394002, name = "Morsure" } })
    Fight(true)
    M.advance(3)
    check(ns.known[394002] and #Sent("AntidoteK") == 0, "learned just before a pull: nothing sent in combat")
    Fight(false)
    M.advance(2)
    check(#Sent("AntidoteK") == 1 and Sent("AntidoteK")[1].msg == "E1:394002P0", "sent once the fight is over")
    SetAuras("raid3", {})
    -- 8) built-in debuffs (KnownData.lua)
    ns.KNOWN_DATA[395001] = { "Disease", 47 }
    ns:BuildKnown()
    local b = ns.known[395001]
    check(b and b.shipped and b.t == "Disease" and b.z == 47 and b.s == 2 and ns.learned[395001] == nil, "a built-in debuff is known, never saved")
    M.advance(1.5)
    check(Regs()["raid2:395001"], "and rings in combat from the start")
    SetAuras("raid6", { { id = 3910, type = "Disease", spellId = 395001, name = "Fièvre" } })
    SetAuras("raid6", {})
    check(ns.learned[395001] == nil, "seen in game: nothing more to save")
    -- 9) export: lines for KnownData.lua, built-in ones left out
    M.spellNames[393005] = "Venin cinglant"
    M.zoneNames[47] = "Kraal de Tranchebauge"
    local text, count = ns:KnownExportText(false)
    local fn = loadstring("return {\n" .. text .. "\n}")
    local t = fn and fn()
    check(t and t[391001] and t[391001][1] == "Curse" and t[393005][1] == "Poison" and t[393005][2] == 47 and t[395001] == nil,
        "the export is a valid piece of KnownData.lua, without the built-in ones")
    check(text:find("-- Venin cinglant, Kraal de Tranchebauge (received)", 1, true) and count >= 80, "names, instance and origin in the comments")
    local all = ns:KnownExportText(true)
    check(all:find("[395001]", 1, true) and all:find("(built in)", 1, true), "export all: the built-in ones too")
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned export")
    check(_G.AntidoteExport and _G.AntidoteExport:IsShown() and _G.AntidoteExport.box:GetText() == text and _G.AntidoteExport.box._highlighted,
        "/anti learned export: a window with the text selected, ready to copy")
    _G.AntidoteExport:Hide()
    ns.KNOWN_DATA[395001] = nil
    ns:BuildKnown()
    -- 10) commands, status, options
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned")
    local kc = ns:KnownCounts()
    check(Has(M.printed, ns.L.LEARNED_SUMMARY:format(kc.total, ns.L.TYPE_Magic .. " " .. kc.Magic .. ", " .. ns.L.TYPE_Curse .. " " .. kc.Curse
        .. ", " .. ns.L.TYPE_Disease .. " " .. kc.Disease .. ", " .. ns.L.TYPE_Poison .. " " .. kc.Poison, kc.seen, kc.received, kc.shipped)),
        "/anti learned: counts per type and origin")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_LEARNED:format(kc.total, kc.seen, kc.received, kc.shipped, kc.readable, kc.cast))
        and Has(M.printed, ns.L.STATUS_LEARN_SHARE:format(2)), "/anti status: known debuffs, and two other Antidotes heard")
    SlashCmdList.ANTIDOTE("learned share off")
    check(ns.db.shareLearned == false, "/anti learned share off")
    M.sent = {}
    M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:396001M", "RAID", "Tankou")
    SetAuras("raid3", { { id = 3911, type = "Curse", spellId = 396002, name = "Malédiction" } })
    M.advance(3)
    check(not ns.known[396001] and ns.known[396002] and #Sent("AntidoteK") == 0, "off: still learned here, but nothing sent or taken")
    SetAuras("raid3", {})
    SlashCmdList.ANTIDOTE("learned share on")
    check(ns.db.shareLearned == true, "/anti learned share on")
    ns:ToggleConfig(true)
    ns:ShowConfigTab(4)
    local w = ns.configWidgets
    check(-w.pages[4].y <= 536 - 24 - 12 + 2 - 16, "the options still fit (" .. -w.pages[4].y .. " px)")
    ns:ToggleConfig(false)
    -- 11) a cap on the saved debuffs: received ones go first
    local ids = {}
    for i = 1, K.MAX + 30 do ids[#ids + 1] = (400000 + i) .. "C" end
    for i = 1, #ids, 25 do
        M.fire("CHAT_MSG_ADDON", "AntidoteK", "E1:" .. table.concat(ids, ",", i, math.min(#ids, i + 24)), "RAID", "Tankou")
    end
    local saved = 0
    for _ in pairs(ns.learned) do saved = saved + 1 end
    check(saved == K.MAX and ns.known[391001] and not ns.known[391001].r, "at most " .. K.MAX .. " saved, what you saw yourself is kept (" .. saved .. ")")
    ClearLearned()
    M.aurasSecret = false
    M.missingSpells, M.helpfulSpells = {}, {}
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Received debuffs need two players: questions, answers, refuted claims (beta40)")
do
    World13()
    M.errors, M.blocked, M.sent = {}, {}, {}
    ClearLearned()
    M.aurasSecret = true
    M.auraSounds = {}
    local K = ns.KnownInternals
    local function Msgs(kind)
        local t = {}
        for _, m in ipairs(M.sent) do
            if m.prefix == "AntidoteK" and (not kind or m.msg:sub(1, #kind) == kind) then t[#t + 1] = m.msg end
        end
        return t
    end
    local function E(text, from) M.fire("CHAT_MSG_ADDON", "AntidoteK", text, "RAID", from) end
    -- one second at a time: the mock fires timers made during an advance at once (the sender's pacing would loop)
    local function Wait(n) for _ = 1, n do M.advance(1) end end
    -- 1) ids in base-36 deltas
    local ids = { 391001, 391002, 391050, 1500000 }
    check(table.concat(K.DecodeIDs(K.EncodeIDs(ids)), ",") == table.concat(ids, ",") and #K.EncodeIDs(ids) < 20,
        "ids sent as base-36 deltas, shorter, the same ids back: " .. K.EncodeIDs(ids))
    check(#K.DecodeIDs("8dvt,0,1") == 1 and #K.DecodeIDs("8dvt,Z") == 1, "a broken list stops at the first bad item")
    -- 2) pending debuffs are asked about, grouped by the player they came from
    E("E1:398001M", "Voleur")
    E("E1:398002C,398003P", "Tankou")
    Wait(9)
    local q = Msgs("Q1:")
    table.sort(q)
    check(#q == 2 and q[1] == "Q1:tankou:" .. K.EncodeIDs({ 398002, 398003 }) and q[2] == "Q1:voleur:" .. K.EncodeIDs({ 398001 }),
        "each pending debuff asked about once, naming the player it came from: " .. table.concat(q, " | "))
    M.sent = {}
    Wait(60)
    check(#Msgs("Q1:") == 0, "not asked again soon")
    E("E1:398004M", "Magounet") -- another Antidote heard: worth asking again
    Wait(13)
    check(#Msgs("Q1:") == 3, "another Antidote joins: asked again (" .. #Msgs("Q1:") .. ")")
    M.sent = {}
    Wait(60)
    E("D1:0:" .. string.rep("0.0,", 15) .. "0.0", "Voleur") -- heard before; joins again or is back from a loading screen
    Wait(13)
    check(#Msgs("Q1:") == 3, "an Antidote already heard says hello again: asked again (" .. #Msgs("Q1:") .. ")")
    M.sent = {}
    for _ = 1, 25 do Wait(60) end
    Fight(true)
    Fight(false)
    M.advance(4)
    check(#Msgs("Q1:") == 0, "after a fight, less than 30 minutes later: not asked again")
    for _ = 1, 6 do Wait(60) end
    Fight(true)
    Fight(false)
    M.advance(4)
    check(#Msgs("Q1:") == 3, "after a fight, 30 minutes later: asked again (" .. #Msgs("Q1:") .. ")")
    -- 3) the answer of a second player makes it usable
    E("E1:398002C", "Druidette")
    check(ns.known[398002] and ns.known[398002].r and not K.pending[398002], "a second player answers: usable")
    E("E1:398001C", "Druidette")
    check(K.pending[398001] and not ns.known[398001] and K.pending[398001].w.druidette == "C", "two players who disagree on the type: still pending")
    E("E1:398001M", "Démo")
    check(ns.known[398001] and ns.known[398001].t == "Magic", "a third one agrees with the first: usable, with their type")
    -- 4) answering others' questions
    SetAuras("raid4", { { id = 3981, type = "Curse", spellId = 398100, name = "Malédiction" } })
    SetAuras("raid4", {})
    M.advance(3)
    M.advance(1) -- (timers see the end of an advance: keep the question after it)
    M.sent = {}
    E("Q1:tankou:" .. K.EncodeIDs({ 398100, 398101 }), "Magounet")
    M.advance(3.1)
    local a = Msgs("E1:")
    check(#a == 1 and a[1] == "E1:398100C0", "asked about a debuff I know: I answer, only that one: " .. table.concat(a, " | "))
    M.advance(1)
    M.sent = {}
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    E("E1:398100C", "Druidette")
    M.advance(3.1)
    check(#Msgs("E1:") == 0, "somebody answered first: I stay quiet")
    M.advance(1)
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    E("E1:398100C", "Tankou")
    M.advance(3.1)
    check(#Msgs("E1:") == 1, "the player it came from does not count as an answer")
    M.advance(1)
    M.sent = {}
    E("Q1:moi:" .. K.EncodeIDs({ 398100 }), "Magounet")
    M.advance(3.1)
    check(#Msgs("E1:") == 0, "they heard it from me: no answer")
    -- 5) the game's word: seen here without a dispel type, a claim is dropped
    E("E1:398200M", "Tankou")
    E("E1:398201M", "Tankou")
    E("E1:398201M", "Voleur")
    check(K.pending[398200] and ns.known[398201], "one pending, one received from two players")
    SetAuras("raid5", { { id = 3982, type = nil, spellId = 398200, name = "Coup" }, { id = 3983, type = nil, spellId = 398201, name = "Entaille" } })
    SetAuras("raid5", {})
    check(not K.pending[398200] and not ns.learned[398200] and not ns.known[398201] and not ns.learned[398201],
        "seen without a dispel type: both dropped (what the others said was wrong)")
    -- 6) seen here: a pending debuff is your own, and goes out as a first-hand report
    M.sent = {}
    SetAuras("raid6", { { id = 3984, type = "Magic", spellId = 398004, name = "Brûlure" } })
    SetAuras("raid6", {})
    M.advance(2.5)
    check(ns.known[398004] and not ns.known[398004].r and #Msgs("E1:398004M") == 1, "pending, then seen here: your own, sent to the group")
    -- 7) pending: no sound, not exported, not in the count; in the digest only while its witness is in the group
    E("E1:398300D", "Tankou")
    M.advance(1.5)
    local regs = {}
    for _, r in pairs(M.auraSounds) do regs[r.info.unitToken .. ":" .. r.info.spellID] = true end
    check(not regs["raid2:398300"] and regs["raid2:398001"], "a pending disease does not ring; a usable magic one does")
    local text = ns:KnownExportText(false)
    check(not text:find("[398300]", 1, true) and text:find("[398001]", 1, true), "pending debuffs are not exported")
    local d1 = K.Digest()
    local c1, b1 = d1.count, table.concat(d1.b, ",")
    ns.learned[398300].w = { absent = "D" }
    ns:BuildKnown()
    local d2 = K.Digest()
    check(d2.count == c1 and table.concat(d2.b, ",") ~= b1, "its witness gone: no longer in the digest (the count never holds pending ones)")
    ns.learned[398300].w = { tankou = "D" }
    ns:BuildKnown()
    check(table.concat(K.Digest().b, ",") == b1, "its witness in the group: in the digest, so it is not sent to me again")
    M.printed = {}
    SlashCmdList.ANTIDOTE("learned")
    check(Has(M.printed, ns.L.LEARN_PENDING:format(ns:KnownCounts().pending)) and ns:KnownCounts().pending >= 1, "/anti learned: how many wait for a second player")
    -- 8) forgotten after 30 days without a second player
    ns.learned[398300].at = time() - K.PENDING_DAYS * 86400 - 10
    ns:BuildKnown()
    check(not ns.learned[398300] and not K.pending[398300], "pending for 30 days: forgotten")
    -- 9) in combat: nothing asked, nothing answered
    E("E1:398400M", "Tankou")
    Fight(true)
    M.sent = {}
    for _ = 1, 20 do M.advance(1) end
    E("Q1:tankou:" .. K.EncodeIDs({ 398100 }), "Magounet")
    for _ = 1, 4 do M.advance(1) end
    local inCombat = #Msgs()
    Fight(false)
    for _ = 1, 5 do M.advance(1) end
    check(inCombat == 0 and #Msgs("Q1:") == 1, "in combat nothing leaves; the question goes after the fight")
    ClearLearned()
    M.aurasSecret = false
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Inquisition (Scarlet Monastery Library): built in, Dispel Magic, debug")
do
    local St, Sq13 = T.St, T.Sq13
    World13()
    M.errors, M.blocked, M.printed = {}, {}, {}
    ClearLearned()
    ns.KNOWN_DATA = T.shippedData
    ns:BuildKnown()
    local e1, e2 = ns.known[14517], ns.known[14518]
    check(e1 and e1.shipped and e1.t == "Magic" and e1.z == 189 and e2 and e2.shipped and e2.t == "Magic",
        "both Inquisition spells are built in, as magic, in the Scarlet Monastery")
    -- the Library's casters: Inquisition and Hammer of Justice on the same player
    SetAuras("raid4", {
        { id = 3960, type = "Magic", spellId = 14517, name = "Inquisition" },
        { id = 3961, type = "Magic", spellId = 5589, name = "Marteau de la justice" },
    })
    local dm = ns:SpellForType("Magic")
    check(dm == "Dissipation de la magie" and St("raid4").curable and ns.nextUnit == "raid4",
        "seen and curable: the priest's Dispel Magic, raid4 first")
    check(ns.spotButton:GetAttribute("atd-autospell") == dm, "the Quick dispel button aims at them with Dispel Magic")
    local sq = Sq13("raid4")
    M.secureClicks = {}
    sq:Click("LeftButton", true)
    local c = M.secureClicks[1]
    check(c and c.macro == "/stopcasting\n/cast [@raid4] " .. dm, "left click: stop the heal, then Dispel Magic on raid4")
    -- the dispel goes through but the game takes the Hammer of Justice
    ns:SetDebug(true)
    M.printed = {}
    local id = ns.spells.slot1.id
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-inq", id)
    SetAuras("raid4", { { id = 3960, type = "Magic", spellId = 14517, name = "Inquisition" } })
    M.advance(1)
    check(St("raid4").curable and ns.nextUnit == "raid4" and ns.spotButton:GetAttribute("atd-autounit") == "raid4",
        "Inquisition left: still lit, still next, the button still aims at them")
    check(T.Has(M.printed, ns.L.DEBUG_STILL:format(dm, "Magounet", "Inquisition")),
        "debug: the dispel went through, Inquisition is left, cast again")
    -- the game refuses the next click: debug says why, once
    M.printed = {}
    sq:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 51, "Une autre action est en cours.")
    M.fire("UI_ERROR_MESSAGE", 51, "Une autre action est en cours.")
    local n = 0
    for _, l in ipairs(M.printed) do if tostring(l):find("Une autre action est en cours.", 1, true) then n = n + 1 end end
    check(n == 1 and T.Has(M.printed, ns.L.DEBUG_REFUSED:format("Magounet", "Une autre action est en cours.")),
        "debug: a refused click says what the game answered, once")
    -- the second dispel takes Inquisition
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-inq2", id)
    SetAuras("raid4", {})
    M.advance(1)
    check(not St("raid4").curable and not T.Has(M.printed, "Inquisition."), "gone: nothing more to say")
    -- debug off: silent
    ns:SetDebug(false)
    SetAuras("raid4", { { id = 3962, type = "Magic", spellId = 14518, name = "Inquisition" }, { id = 3963, type = "Magic", spellId = 6146, name = "Lenteur" } })
    M.printed = {}
    sq:Click("LeftButton", true)
    M.fire("UI_ERROR_MESSAGE", 51, "Hors de portée.")
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-inq3", id)
    SetAuras("raid4", { { id = 3962, type = "Magic", spellId = 14518, name = "Inquisition" } })
    M.advance(1)
    check(#M.printed == 0, "debug off: nothing in the chat")
    SetAuras("raid4", {})
    ns.KNOWN_DATA = {}
    ns:BuildKnown()
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end
