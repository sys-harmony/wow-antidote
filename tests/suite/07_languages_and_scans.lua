-- Antidote tests - Languages, lighter scans, names with accents, rescanning only who changed, command limits.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, dir, World13, SetAuras, St, Sq13, Fight, Has = T.M, T.ns, T.check, T.section, T.dir, T.World13, T.SetAuras, T.St, T.Sq13, T.Fight, T.Has

section("Languages")
do
    M.errors = {}
    local h = io.popen("lua5.1 check_locales.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    check(out:find("0 problem(s)", 1, true) ~= nil, "every language has every text, same %s/%d and same || as English: " .. out:gsub("\n", " | "))
    check(ns.activeLanguage == "frFR" and ns.L.CFG_TAB_PRIORITIES == "Priorités", "a French client gets French")
    local langs = table.concat(ns:AvailableLanguages(), " ")
    check(langs:find("enUS") and langs:find("deDE") and not langs:find("koKR") and not langs:find("zhTW"),
        "on a French client, every language but Korean and Chinese (no fonts for them): " .. langs)
    M.printed = {}
    SlashCmdList.ANTIDOTE("lang en")
    check(AntidoteDB.language == "enUS" and ns:WantedLanguage() == "enUS", "/anti lang en: English saved for every character")
    check(ns.L.CFG_TAB_PRIORITIES == "Priorités", "nothing changes before the reload (no mixed window)")
    local said = false
    for _, l in ipairs(M.printed) do if l:find("English", 1, true) and l:find("/reload", 1, true) then said = true end end
    check(said, "you are told to reload")
    ns:ToggleConfig(true)
    ns:ShowConfigTab(3)
    local lw = ns.configWidgets.lang
    check(lw.name._text == "English" and lw.reload._enabled ~= false, "the Display tab shows the choice and offers Reload")
    local reloaded = false
    ReloadUI = function() reloaded = true end
    lw.reload._scripts.OnClick(lw.reload)
    check(reloaded, "Reload reloads the interface")
    ReloadUI = nil
    -- what the reload does
    ns:ApplyLocale(ns:WantedLanguage())
    check(ns.L.CFG_TAB_PRIORITIES == "Priorities" and ns.L.LOADED:find("loaded", 1, true), "after the reload: English everywhere")
    check(_G["BINDING_NAME_CLICK AntidoteButton:LeftButton"] == ns.L.BIND_SMART, "key binding labels follow")
    lw.nxt._scripts.OnClick(lw.nxt)
    check(AntidoteDB.language == "deDE", "the arrow goes to the next language (Deutsch)")
    SlashCmdList.ANTIDOTE("lang auto")
    check(AntidoteDB.language == nil and ns:WantedLanguage() == "frFR", "/anti lang auto: back to the game's language")
    M.printed = {}
    SlashCmdList.ANTIDOTE("lang klingon")
    check(AntidoteDB.language == nil and #M.printed == 1, "an unknown language changes nothing")
    for _, code in ipairs(ns.LANGUAGES) do
        ns:ApplyLocale(code)
        local ok = type(ns.L.HELP) == "table" and #ns.L.HELP == #ns.L_EN.HELP and ns.L.CFG_TAB_IGNORE ~= "CFG_TAB_IGNORE"
        check(ok and ns.activeLanguage == code, "language " .. code .. " applies: " .. tostring(ns.L.CFG_TAB_IGNORE))
    end
    ns:ApplyLocale("frFR")
    ns:ToggleConfig(false)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Lighter scans (beta15)")
do
    World13()
    M.errors = {}
    -- Only group members wake the scanner up
    local scans, partial = 0, 0
    local realScan, realChanged = ns.ScanAll, ns.ScanChanged
    ns.ScanAll = function(self, ...) scans = scans + 1 return realScan(self, ...) end
    ns.ScanChanged = function(self, ...) partial = partial + 1 return realChanged(self, ...) end
    M.advance(0.6) -- a forced refresh happens here: counting starts from it
    scans, partial = 0, 0
    M.fire("UNIT_AURA", "nameplate3")
    M.fire("UNIT_AURA", "target")
    M.fire("UNIT_FLAGS", "focus")
    M.advance(0.15)
    check(scans == 0 and partial == 0, "auras of nameplates, target, focus do not trigger a scan")
    M.fire("UNIT_AURA", "raid4")
    M.advance(0.15)
    check(partial == 1 and scans == 0, "an aura change on a group member does")
    scans, partial = 0, 0
    M.fire("UNIT_AURA", M.secret("raid4"))
    M.advance(0.15)
    check(scans == 1 and #M.errors == 0, "an unreadable unit token reads everyone again (safe side)")
    scans, partial = 0, 0
    M.advance(0.5)
    check(scans == 1, "the forced refresh (range, deaths) still runs twice a second")
    ns.ScanAll, ns.ScanChanged = realScan, realChanged

    -- A square is repainted only when what it shows changes
    SetAuras("raid4", { { id = 1201, type = "Magic" } })
    local sq = Sq13("raid4")
    local fill, hint = sq.fill, sq.hint1
    local paints, hints = 0, 0
    local realPaint, realHint = fill.SetVertexColor, hint.SetTextColor
    fill.SetVertexColor = function(self, ...) paints = paints + 1 return realPaint(self, ...) end
    hint.SetTextColor = function(self, ...) hints = hints + 1 return realHint(self, ...) end
    for _ = 1, 3 do ns:ScanAll() end
    check(paints == 0 and hints == 0, "same debuff: the square is not repainted on every scan")
    SetAuras("raid4", { { id = 1202, type = "Disease" } })
    local col = C_UnitAuras.GetAuraDispelTypeColor("raid4", 1202, ns.curve)
    local vc = fill._vc
    check(paints == 1 and vc and vc[1] == col.r and vc[2] == col.g and vc[3] == col.b, "another debuff: repainted once, in its colour")
    check(hints == 1, "and its \"1\"/\"2\" hint too")
    Fight(true)
    paints = 0
    for _ = 1, 3 do ns:ScanAll() end
    check(paints == 0, "in combat too: nothing repainted while nothing changes")
    SetAuras("raid4", { { id = 1203, type = "Magic" } })
    check(paints == 1 and fill._secretColor == true, "a new debuff in combat: repainted with the secret colour, untouched")
    Fight(false)
    -- fallback colour (no colour curve): painted again on the next scan, as before
    local curve = ns.curve
    ns.curve = nil
    SetAuras("raid4", { { id = 1204, type = "Magic" } })
    local p1 = paints
    ns:ScanAll()
    check(paints == p1 + 1, "a fallback colour is repainted on the next scan")
    ns.curve = curve
    ns:ScanAll()
    local p2 = paints
    ns:ScanAll()
    check(paints == p2, "back to the game's colour: stable again")
    -- new spells: the hints are repainted
    local h1 = hints
    ns:DetectSpells()
    ns:ScanAll()
    local h2 = hints
    ns:ScanAll()
    check(h2 > h1 and hints == h2, "spells changed: hints repainted once")
    fill.SetVertexColor, hint.SetTextColor = nil, nil

    -- No temporary tables for players without debuffs; name lists reused but current
    -- (beta17) Antidote reads the game's own list: it creates nothing more than the game does
    local function Garbage(fn)
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 200 do fn() end
        local kb = collectgarbage("count") - before
        collectgarbage("restart")
        return kb
    end
    M.units.raid3.auras = { { id = 1199, type = "Magic" }, { id = 1198, type = "Disease" } }
    local raw = Garbage(function() C_UnitAuras.GetUnitAuraInstanceIDs("raid3", "HARMFUL|RAID", 40) end)
    local mine = Garbage(function() ns.AuraIDs("raid3", "HARMFUL|RAID", 40) end)
    local none = Garbage(function() ns.AuraIDs("raid6", "HARMFUL|RAID", 40) end)
    local rawNone = Garbage(function() C_UnitAuras.GetUnitAuraInstanceIDs("raid6", "HARMFUL|RAID", 40) end)
    check(mine <= raw * 1.05 + 0.01 and none <= rawNone * 1.05 + 0.01, ("reading debuffs creates nothing beyond the game's own list (%.1f KB for %.1f KB)"):format(mine, raw))
    M.units.raid3.auras = {}
    local a = ns.AuraIDs("raid6", "HARMFUL|RAID", 40)
    SetAuras("raid4", { { id = 1205, type = "Magic", spellId = 6001, name = "Brûlure de mana" } })
    SetAuras("raid4", { { id = 1206, type = "Magic", spellId = 6002, name = "Trait de givre" } })
    local names = St("raid4").auraNames
    check(names and #names == 1 and names[1] == "Trait de givre", "debuff names follow the current debuffs (the reused list is emptied)")
    SetAuras("raid4", {})
    check(a[1] == nil and next(a) == nil, "a list read earlier was never written into")

    -- /anti status: Antidote's CPU time, from the game's own profiler
    C_AddOnProfiler = {
        IsEnabled = function() return true end,
        GetAddOnMetric = function(name, metric)
            return name == "Antidote" and ({ [1] = 0.0421, [2] = 0.1337, [4] = 2.25 })[metric] or 0
        end,
    }
    Enum.AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3, PeakTime = 4 }
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_CPU:format(0.0421, 0.1337, 2.25)), "/anti status shows Antidote's CPU time")
    C_AddOnProfiler.IsEnabled = function() return false end
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_CPU_OFF), "profiler switched off in the game: it says so")
    C_AddOnProfiler = nil
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_CPU:match("^[^%%]+")), "no profiler in the client: no line")
    Enum.AddOnProfilerMetric = nil
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Names with accents and Cyrillic (beta16)")
do
    World13()
    M.errors = {}
    local Lw = ns.Lower
    check(Lw("Élise") == "élise" and Lw("ÉLODIE") == "élodie" and Lw("Œil") == "œil" and Lw("ÇA") == "ça", "French capitals")
    check(Lw("Überwältigen") == "überwältigen" and Lw("Ñandú") == "ñandú" and Lw("ÀÉÎÕÜ") == "àéîõü", "German, Spanish, Portuguese, Italian capitals")
    check(Lw("Артём") == "артём" and Lw("ЁЖИК") == "ёжик" and Lw("Немота") == "немота" and Lw("ЯРОСТЬ") == "ярость", "Cyrillic capitals")
    check(Lw("Łukasz") == "łukasz" and Lw("Ÿ") == "ÿ" and Lw("ŽOFIE") == "žofie" and Lw("ĞĚŠ") == "ğěš", "Latin Extended-A capitals")
    check(Lw("élise") == "élise" and Lw("×÷") == "×÷" and Lw("ß") == "ß" and Lw("团队") == "团队" and Lw("공격대") == "공격대", "lowercase, signs and scripts without case untouched")
    check(Lw(Lw("Артём Élise")) == "артём élise" and Lw(nil) == nil, "stable, and safe on nil")
    -- a raid member whose name starts with an accent, typed in lowercase
    M.units.raid3.name = "Élise"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    SlashCmdList.ANTIDOTE("tank add élise")
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local isTank = false
    for _, t in ipairs(ns:KnownTanks()) do if t.unit == "raid3" then isTank = true end end
    check(isTank, "/anti tank add élise: Élise counts as a tank")
    SlashCmdList.ANTIDOTE("skip add ÉLISE")
    check(ns:IsSkipped(ns.unitInfo.raid3), "/anti skip add ÉLISE: Élise is skipped")
    SlashCmdList.ANTIDOTE("skip clear")
    SlashCmdList.ANTIDOTE("tank clear")
    M.units.raid3.name = "Voleur"
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    -- a debuff name typed in lowercase
    SlashCmdList.ANTIDOTE("ignore add немота")
    SetAuras("raid4", { { id = 1301, type = "Magic", spellId = 7701, name = "Немота" } })
    check(not St("raid4").curable and Has(St("raid4").ignoredNames, "Немота"), "/anti ignore add немота: the game's \"Немота\" is ignored")
    SlashCmdList.ANTIDOTE("ignore del НЕМОТА")
    SetAuras("raid4", { { id = 1302, type = "Magic", spellId = 7701, name = "Немота" } })
    check(St("raid4").curable, "/anti ignore del НЕМОТА removes it")
    SetAuras("raid4", {})
    -- raid rules from a leader: names lowered the same way
    local data = ns.DecodeRules("v3;smart;;111m;Élise;Артём;ÖDLAND;")
    check(data and data.tankNames["élise"] and data.priorityNames[1] == "артём" and data.skipNames["ödland"], "raid rules: names lowered the same way on every screen")
    -- /anti copy with an accented character name
    AntidoteDB.chars["Élodie - Forever"] = { profile = "tank" }
    M.printed = {}
    SlashCmdList.ANTIDOTE("copy élodie")
    check(ns.db.profile == "tank" and Has(M.printed, "Élodie - Forever"), "/anti copy élodie finds \"Élodie - Forever\"")
    AntidoteDB.chars["Élodie - Forever"] = nil
    -- logins (beta40: settings kept from version 9 on, converted, checked)
    local function Login(case)
        local h = io.popen("lua5.1 test_login.lua " .. dir .. " " .. case .. " 2>&1")
        local out = h:read("*a")
        h:close()
        return out, (out:gsub("\n", " "))
    end
    local out, line = Login("old")
    check(out:find("key=Moi Lumière - Forever chars=1 size=20 debug=false hint=true version=10", 1, true) ~= nil,
        "settings older than beta32: dropped once (defaults, welcome message), saved under the full name: " .. line)
    check(out:find("next size=30 version=10", 1, true) ~= nil and out:find("errors=0", 1, true) ~= nil,
        "the next login keeps them: " .. line)
    out, line = Login("v9")
    check(out:find("size=30 columns=5 profile=tank tank=true version=10 seen=true pending=true witness=M", 1, true) ~= nil
        and out:find("errors=0", 1, true) ~= nil,
        "beta32 to beta39 settings: kept and converted (a debuff received from one player waits for a second): " .. line)
    out, line = Login("newer")
    check(out:find("size=26 future=kept option=3 version=99 notice=true", 1, true) ~= nil and out:find("errors=0", 1, true) ~= nil,
        "settings of a later version: kept as they are, a notice, the version is not lowered: " .. line)
    out, line = Login("broken")
    check(out:find("size=20 columns=40 spacing=0 scale=1 point=true profile=smart filter=mine sound=true prio=lame val skip=true order=ok ignore=1 spot=true master=false spells=table", 1, true) ~= nil
        and out:find("errors=0", 1, true) ~= nil,
        "values of the wrong type or out of range: back to the defaults or within limits, the rest kept: " .. line)
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Rescan only the players who changed (beta16)")
do
    World13()
    M.errors = {}
    ns.db.share = true
    M.units.raid5.class = "PRIEST" -- a second priest: who takes whom is compared too
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local reads = {}
    local realScanUnit = ns.ScanUnit
    ns.ScanUnit = function(self, info, ...) reads[#reads + 1] = info.unit return realScanUnit(self, info, ...) end
    M.advance(0.6)
    wipe(reads)
    M.units.raid4.auras = { { id = 1401, type = "Magic" } }
    M.fire("UNIT_AURA", "raid4")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid4" and St("raid4").curable, "an aura change: only that player is read again")
    wipe(reads)
    M.units.raid1.auras = { { id = 1402, type = "Magic" } }
    M.fire("UNIT_AURA", "player")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid1" and St("raid1").curable, "\"player\" in a raid: your own raid square, nobody else")
    M.units.party1 = M.units.raid2
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    wipe(reads)
    M.fire("UNIT_AURA", "party1")
    M.advance(0.12)
    check(#reads == 1 and reads[1] == "raid2", "partyN in a raid (your group): mapped to the raid square")
    M.units.party1 = nil
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    wipe(reads)
    M.fire("UNIT_AURA", "raidpet3")
    M.advance(0.12)
    check(#reads == 0, "a pet Antidote does not track: ignored")
    wipe(reads)
    M.fire("UNIT_AURA", "party4")
    M.advance(0.12)
    check(#reads == #ns.roster, "a group token it cannot place: everyone read again (safe side)")
    -- range moves without any event: kept fresh for players with a debuff
    M.advance(0.6)
    M.units.raid4.inRange = false
    M.units.raid6.auras = { { id = 1403, type = "Curse" } }
    M.fire("UNIT_AURA", "raid6")
    M.advance(0.12)
    check(St("raid4").inRange == false, "range of a player with a debuff follows on the next scan, without an event of their own")
    M.units.raid4.inRange = true
    -- new spells: everyone read again at once
    M.advance(0.6)
    wipe(reads)
    ns:DetectSpells()
    M.advance(0.12)
    check(#reads == #ns.roster, "spells changed: everyone read again")
    ns.ScanUnit = realScanUnit

    -- Whatever happens, a full scan right after never finds anything the partial scans missed
    local function Snap()
        local t = { ns.nextUnit or "-", tostring(ns.curableCount) }
        local owner, second = ns.share.owner or {}, ns.share.second or {}
        for _, info in ipairs(ns.roster) do
            local s = ns.state[info.unit] or {}
            t[#t + 1] = table.concat({ info.unit, tostring(s.curable), tostring(s.cc), tostring(s.charmed),
                tostring(s.inRange), tostring(s.auraID), tostring(s.dead), tostring(s.offline),
                tostring(owner[info.unit] and owner[info.unit].unit), tostring(second[info.unit] and second[info.unit].unit) }, ",")
        end
        return table.concat(t, ";")
    end
    for _, u in pairs(M.units) do u.auras = {} end
    M.fire("UNIT_AURA")
    M.advance(0.6)
    math.randomseed(1601)
    local units = { "raid1", "raid2", "raid3", "raid4", "raid5", "raid6" }
    local nextId, diff, steps, curableSeen, charmedSeen = 1500, 0, 400, 0, 0
    for step = 1, steps do
        if step == 101 then Fight(true) elseif step == 301 then Fight(false) end
        local u = units[math.random(#units)]
        local x = M.units[u]
        local r = math.random(8)
        if r == 1 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Magic" } }; M.fire("UNIT_AURA", u)
        elseif r == 2 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Disease", cc = math.random() < 0.5 } }; M.fire("UNIT_AURA", u)
        elseif r == 3 then nextId = nextId + 1; x.auras = { { id = nextId, type = "Curse" } }; M.fire("UNIT_AURA", u)
        elseif r == 4 then x.auras = {}; M.fire("UNIT_AURA", u)
        elseif r == 5 then x.inRange = not (x.inRange ~= false) -- range moves without an event of its own
        elseif r == 6 and u ~= "raid1" then x.hostile = not x.hostile; x.charmed = x.hostile; M.fire("UNIT_FLAGS", u)
        elseif r == 7 then x.offline = not x.offline; M.fire("UNIT_CONNECTION", u)
        else x.dead = not x.dead; if x.dead then x.auras = {} end; M.fire("UNIT_AURA", u) end
        -- in a fight buffs come and go all the time: someone else's auras change too
        if r == 5 or math.random() < 0.5 then M.fire("UNIT_AURA", units[math.random(#units)]) end
        M.advance(0.1 + math.random() * 0.05)
        curableSeen = curableSeen + ns.curableCount
        for _, uu in ipairs(units) do if ns.state[uu] and ns.state[uu].charmed then charmedSeen = charmedSeen + 1 end end
        local a = Snap()
        ns:ScanAll()
        if Snap() ~= a then diff = diff + 1 end
    end
    for _, x in pairs(M.units) do x.hostile, x.charmed, x.offline, x.dead, x.inRange, x.auras = nil, nil, nil, nil, true, {} end
    M.fire("UNIT_AURA")
    M.advance(0.6)
    -- (beta34: a mind-controlled player is no longer counted as curable)
    check(diff == 0 and curableSeen > 100 and charmedSeen > 50, ("%d random changes in and out of combat (debuffs, crowd control, range, mind control, deaths, disconnections): %d difference(s) with a full scan"):format(steps, diff))
    ns.db.share = false
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("More debuffs, hidden list per fight (beta17)")
do
    World13()
    M.errors = {}
    -- crowd control as the 9th debuff of a player
    local list = {}
    for i = 1, 8 do list[i] = { id = 1700 + i, type = "Magic" } end
    list[9] = { id = 1709, type = "Magic", cc = true }
    SetAuras("raid4", list)
    check(St("raid4").curable and St("raid4").cc, "crowd control as a 9th debuff is still seen")
    SetAuras("raid4", {})
    -- the hidden list is reported after the fight, and forgotten at the next one
    SetAuras("raid4", { { id = 1710, type = "Magic" } })
    M.hideAuraList = true
    Fight(true)
    M.hideAuraList = false
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_HIDDEN:sub(1, 20)), "after a fight where the game hid the list, /anti status still says so")
    Fight(true)
    Fight(false)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(not Has(M.printed, ns.L.STATUS_HIDDEN:sub(1, 20)), "after a normal fight, it no longer does")
    SetAuras("raid4", {})
    -- the decurse button is repainted only when what it shows changes
    local ov = ns.spotOverlay
    SetAuras("raid4", { { id = 1720, type = "Magic" } })
    local paints = 0
    local realTex = ov.icon1.SetTexture
    ov.icon1.SetTexture = function(self, ...) paints = paints + 1 return realTex(self, ...) end
    for _ = 1, 3 do ns:ScanAll() end
    check(ns.nextUnit == "raid4" and paints == 0, "same next player: the button is not repainted")
    SetAuras("raid2", { { id = 1721, type = "Magic" } }) -- the tank comes first
    check(ns.nextUnit == "raid2" and paints >= 1, "another next player: repainted")
    ov.icon1.SetTexture = nil
    check(ov.glow:IsShown() and ns.spotButton:GetAttribute("atd-autounit") == "raid2", "the button points at the new next player")
    SetAuras("raid2", {})
    SetAuras("raid4", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Commands within limits, lists shown without sharing (beta19)")
do
    World13()
    M.errors = {}
    local g = ns.db.grid
    local saved = { g.size, g.columns, g.spacing, g.scale }
    local ok = pcall(SlashCmdList.ANTIDOTE, "scale 0")
    check(ok and g.scale == 0.5 and #M.errors == 0, "/anti scale 0: kept within 0.5-2, no error (the game refuses a scale of 0)")
    SlashCmdList.ANTIDOTE("size 0")
    SlashCmdList.ANTIDOTE("cols -5")
    SlashCmdList.ANTIDOTE("spacing -3")
    check(g.size == 12 and g.columns == 1 and g.spacing == 0, "size, columns and spacing kept within the limits of the sliders")
    SlashCmdList.ANTIDOTE("size 100")
    SlashCmdList.ANTIDOTE("cols 7.6")
    check(g.size == 40 and g.columns == 8, "and on the high side, in whole numbers")
    g.size, g.columns, g.spacing, g.scale = saved[1], saved[2], saved[3], saved[4]
    ns:LayoutGrid()
    ns:LayoutSpot()
    -- showing a list is not a change
    ns.cdb.master = true
    SlashCmdList.ANTIDOTE("master on")
    M.advance(4)
    M.sent = {}
    SlashCmdList.ANTIDOTE("prio list")
    SlashCmdList.ANTIDOTE("tank list")
    M.advance(4)
    local resent = 0
    for _, m in ipairs(M.sent) do if m.msg:find("^R:") then resent = resent + 1 end end
    check(resent == 0, "/anti prio list and /anti tank list: the master does not send their rules again")
    SlashCmdList.ANTIDOTE("master off")
    ns.cdb.master = false
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end
