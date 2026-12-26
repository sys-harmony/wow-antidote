-- Antidote tests - Several priests sharing the work, the tank list.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U = T.M, T.ns, T.check, T.section, T.U

section("Sharing between priests")
M.raid, M.party = true, false
M.inCombat = false
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER"),
    raid2 = U("Brume", "PRIEST", "HEALER"),
    raid3 = U("Cendre", "PRIEST", "HEALER"),
    raid4 = U("Roc", "WARRIOR", "TANK"),
    raid5 = U("Sylve", "DRUID", "HEALER"),
    raid6 = U("Lumen", "PALADIN", "HEALER"),
    raid7 = U("Lame", "ROGUE", "DAMAGER"),
    raid8 = U("Fleche", "HUNTER", "DAMAGER"),
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
M.known = { [527] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
ns.playerClass = "PRIEST"
ns:DetectSpells()
ns.db.share = true
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
-- what each priest's own Antidote picks: same data, only "who am I" changes
local function NextFor(token)
    for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == token) end
    ns:ScanAll()
    return ns.nextUnit
end
local function Clear()
    for _, u in pairs(M.units) do u.auras = {} end
    M.advance(0.6)
end
M.units.raid5.auras = { { id = 1, type = "Magic", cc = true } } -- druid healer feared
M.units.raid6.auras = { { id = 2, type = "Magic", cc = true } } -- paladin healer feared
M.units.raid4.auras = { { id = 3, type = "Magic" } }            -- tank
M.advance(0.2)
local a, b, c = NextFor("raid1"), NextFor("raid2"), NextFor("raid3")
check(a == "raid6" and b == "raid5" and c == "raid4",
    "3 priests, 3 targets: each takes a different one (" .. tostring(a) .. ", " .. tostring(b) .. ", " .. tostring(c) .. ")")
ns.db.share = false
check(NextFor("raid1") == "raid6" and NextFor("raid2") == "raid6" and NextFor("raid3") == "raid6",
    "without sharing all three chase the same healer (the Decursive problem)")
ns.db.share = true

Clear()
M.units.raid4.auras = { { id = 4, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid1") == "raid4", "one target: the first priest takes it")
check(NextFor("raid2") == "raid4", "a spare priest doubles up on the tank (urgent): if one is busy healing, the other acts")
check(NextFor("raid3") == nil, "the third one waits instead of piling on")
M.advance(1.1)
check(NextFor("raid2") == "raid4" and NextFor("raid3") == "raid4", "still afflicted after a second: the others back up")

Clear()
M.units.raid2.auras = { { id = 5, type = "Disease" } } -- Brume (priest) has a disease
M.units.raid4.auras = { { id = 6, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid2") == "raid2", "a priest with a curable debuff takes themselves")
check(NextFor("raid1") == "raid4", "and another priest takes the tank")
check(NextFor("raid3") == "raid4", "the spare priest doubles up on the tank (urgent)")

Clear()
M.units.raid2.auras = { { id = 7, type = "Magic", cc = true } } -- Brume feared: cannot act
M.units.raid4.auras = { { id = 8, type = "Magic" } }
M.advance(0.1)
check(NextFor("raid1") == "raid2", "a feared priest is freed by another priest")
check(NextFor("raid3") == "raid4", "and the tank goes to the third, not to the feared one")

Clear()
M.units.raid6.auras = { { id = 9, type = "Magic", cc = true } }
M.units.raid4.auras = { { id = 10, type = "Magic" } }
M.units.raid6.inRange = false -- out of Aube's range (same mock range for all: Brume skips it too)
M.advance(0.1)
check(NextFor("raid1") == nil, "my target is out of range and the other one is taken: wait")
M.advance(1.1)
check(NextFor("raid1") == "raid4", "after a second, back up the tank")
M.units.raid6.inRange = true
Clear()
for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == "raid1") end
-- raid groups: a player preferably goes to a priest of their own group
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER", { group = 1 }),
    raid2 = U("Brume", "PRIEST", "HEALER", { group = 2 }),
    raid3 = U("Cendre", "PRIEST", "HEALER", { group = 3 }),
    raid4 = U("Roc", "WARRIOR", "TANK", { group = 2 }),
    raid5 = U("Ecorce", "DRUID", "TANK", { group = 1 }),
    raid6 = U("Lumen", "PALADIN", "HEALER", { group = 2 }),
    raid7 = U("Sylve", "DRUID", "HEALER", { group = 1 }),
    raid8 = U("Lame", "ROGUE", "DAMAGER", { group = 1 }),
    raid9 = U("Fleche", "HUNTER", "DAMAGER", { group = 3 }),
    raid10 = U("Croc", "ROGUE", "DAMAGER", { group = 2 }),
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
M.units.raid9.auras = { { id = 20, type = "Magic" } } -- group 3 rogue... hunter
M.units.raid10.auras = { { id = 21, type = "Magic" } } -- group 2 rogue
M.advance(0.1)
check(NextFor("raid3") == "raid9" and NextFor("raid2") == "raid10",
    "each player goes to the priest of their own group (" .. tostring(NextFor("raid3")) .. ", " .. tostring(NextFor("raid2")) .. ")")
check(NextFor("raid1") == nil, "the priest of group 1 has nothing of their own: they only back up later")
Clear()

-- without sharing (alone of your class): your group first inside each category,
-- other groups' healers still before your group's damage dealers, tanks for everyone
for _, info in ipairs(ns.roster) do info.isPlayer = (info.unit == "raid1") end
ns.db.share = false
M.units.raid6.auras = { { id = 22, type = "Magic" } } -- paladin healer, group 2
M.units.raid7.auras = { { id = 23, type = "Magic" } } -- druid healer, group 1 (mine)
M.units.raid8.auras = { { id = 24, type = "Magic" } } -- rogue, group 1 (mine)
M.advance(0.6)
check(ns.nextUnit == "raid7", "healer of my group before a healer of another group")
M.units.raid7.auras = {}
M.advance(0.6)
check(ns.nextUnit == "raid6", "a healer of another group before a damage dealer of my group")
M.units.raid6.auras = {}
M.units.raid4.auras = { { id = 25, type = "Magic" } } -- warrior tank, group 2
M.units.raid5.auras = { { id = 26, type = "Magic" } } -- druid tank, group 1 (mine)
M.advance(0.6)
check(ns.nextUnit == "raid4", "tanks are ordered by raid position, not by group")
M.units.raid1.auras = { { id = 27, type = "Disease" } } -- myself
M.advance(0.6)
check(ns.nextUnit == "raid1", "myself before the tanks (after crowd control)")
SlashCmdList.ANTIDOTE("profile tank")
M.advance(0.6)
check(ns.nextUnit == "raid4", "'tank first' profile: the tank before myself")
SlashCmdList.ANTIDOTE("profile smart")
ns.db.share = true
Clear()

-- in a party each player sees the others as party1..4 in a different order:
-- the shared order must not depend on that, nor on who "I" am
do
    local x = { key = "lame", index = 1, isPlayer = true, tier = "OTHER", class = "ROGUE" }
    local y = { key = "fleche", index = 2, isPlayer = false, tier = "OTHER", class = "ROGUE" }
    local x2 = { key = "lame", index = 2, isPlayer = false, tier = "OTHER", class = "ROGUE" }
    local y2 = { key = "fleche", index = 1, isPlayer = true, tier = "OTHER", class = "ROGUE" }
    check(ns:Compare(y, false, x, false, true) and ns:Compare(y2, false, x2, false, true),
        "shared order is the same on every screen (by name, not by token or 'me first')")
    check(ns:Compare(x, false, y, false) == true, "normal order still puts me first among equals")
end
M.printed = {}
SlashCmdList.ANTIDOTE("share off")
check(ns.db.share == false, "/anti share off")
SlashCmdList.ANTIDOTE("status")
local sawOff = false
for _, l in ipairs(M.printed) do if l:find(ns.L.STATUS_SHARE_OFF, 1, true) then sawOff = true end end
check(sawOff, "status shows sharing off")
SlashCmdList.ANTIDOTE("share on")
check(ns.db.share == true, "/anti share on")
M.printed = {}
M.advance(0.6)
SlashCmdList.ANTIDOTE("status")
local sawRank = false
for _, l in ipairs(M.printed) do if l:find(ns.L.STATUS_SHARE:format(1, 3), 1, true) then sawRank = true end end
check(sawRank, "status shows 'number 1 of 3' for Aube")
check(#M.errors == 0, "no Lua errors while sharing: " .. table.concat(M.errors, " | "))

section("Tanks")
M.raid, M.party = true, false
M.inCombat = false
ns.db.share = false
local function Count(text)
    local n = 0
    for _, line in ipairs(M.printed) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end
M.units = {
    raid1 = U("Aube", "PRIEST", "HEALER"),
    raid2 = U("Guerrou", "WARRIOR", "TANK"),               -- Tank role only
    raid3 = U("Paladin", "PALADIN", nil, { mt = true }),    -- marked by the raid leader
    raid4 = U("Furax", "WARRIOR", "DAMAGER"),               -- fury warrior
    raid5 = U("Ours", "DRUID", nil),                        -- in my own list
    raid6 = U("Bouclier", "WARRIOR", nil, { mt = true }),   -- marked by the raid leader
    raid7 = U("Rage", "WARRIOR", nil),                      -- no role, no mark
}
for _, u in pairs(M.units) do u.inRange = true end
M.units.player = M.units.raid1
ns.db.tankNames = {}
M.fire("GROUP_ROSTER_UPDATE")
M.advance(0.6)
SlashCmdList.ANTIDOTE("tank add Ours")
M.advance(0.6)
do
    local names = {}
    for _, info in ipairs(ns:KnownTanks()) do names[#names + 1] = info.name end
    check(table.concat(names, ",") == "Paladin,Bouclier,Guerrou,Ours",
        "tanks: marked ones first (by raid position, whatever the class), then Tank role, then my list: " .. table.concat(names, ","))
    local shared = ns:KnownTanks()
    table.sort(shared, function(a, b) return ns:Compare(a, false, b, false, true) end)
    local n2 = {}
    for _, info in ipairs(shared) do n2[#n2 + 1] = info.name end
    check(table.concat(n2, ",") == "Paladin,Bouclier,Guerrou,Ours", "the same tank order on every screen")
    check(ns.unitInfo.raid4.tier == "OTHER" and ns.unitInfo.raid7.tier == "OTHER",
        "warriors without a mark or the Tank role count as damage dealers")
end
M.printed = {}
SlashCmdList.ANTIDOTE("status")
check(Count("Paladin (" .. ns.L.TANKSRC_1 .. ")") == 1 and Count("Guerrou (" .. ns.L.TANKSRC_2 .. ")") == 1
    and Count("Ours (" .. ns.L.TANKSRC_3 .. ")") == 1, "status lists the tanks and where they come from")
M.units.raid6.auras = { { id = 30, type = "Magic" } }
M.units.raid3.auras = { { id = 31, type = "Magic" } }
M.advance(0.6)
check(ns.nextUnit == "raid3", "the first marked tank is cured first, even a paladin")
for _, u in pairs(M.units) do u.auras = nil end
SlashCmdList.ANTIDOTE("tank clear")
M.advance(0.6)

-- nobody known as a tank in a raid: one hint, 10 s after joining, once per raid
local function Rejoin(units)
    M.raid, M.party, M.partyList = false, false, {}
    M.units = { player = units.raid1 }
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    M.units = units
    M.units.player = units.raid1
    M.raid = true
    M.printed = {}
    M.fire("GROUP_ROSTER_UPDATE")
end
Rejoin({ raid1 = U("Aube", "PRIEST", "HEALER"), raid2 = U("Furax", "WARRIOR", "DAMAGER"), raid3 = U("Rage", "WARRIOR", nil) })
M.advance(5)
check(Count(ns.L.TANKS_NONE) == 0, "no hint right away (marks and roles may come a moment later)")
M.advance(6)
check(Count(ns.L.TANKS_NONE) == 1, "hint after 10 s when no tank is known")
M.fire("GROUP_ROSTER_UPDATE")
M.advance(12)
check(Count(ns.L.TANKS_NONE) == 1, "only once per raid")
Rejoin({ raid1 = U("Aube", "PRIEST", "HEALER"), raid2 = U("Furax", "WARRIOR", "DAMAGER"), raid3 = U("Roc", "WARRIOR", nil, { mt = true }) })
M.advance(11)
check(Count(ns.L.TANKS_NONE) == 0, "no hint when the raid leader has marked a tank")
M.printed = {}
SlashCmdList.ANTIDOTE("status")
check(Count("Roc (" .. ns.L.TANKSRC_1 .. ")") == 1, "status shows the marked tank")
ns.db.share = true
M.raid, M.party = true, false
check(ns.GroupChannel() == "RAID", "a raid of players syncs on the raid channel")
M.instance = true
check(ns.GroupChannel() == "INSTANCE_CHAT", "in a battleground with friends, the sync reaches everyone")
M.instance = nil
check(#M.errors == 0, "no Lua errors in the tank section: " .. table.concat(M.errors, " | "))
