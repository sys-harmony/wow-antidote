-- Antidote tests - The click log (/anti log).
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, World13, SetAuras, Fight, Has, Sq13 = T.M, T.ns, T.check, T.section, T.World13, T.SetAuras, T.Fight, T.Has, T.Sq13

section("Click log: always on, every press and its answer")
do
    World13()
    M.errors, M.blocked, M.printed = {}, {}, {}
    ns.fails = {}
    ns.cdb.log = nil
    ns.db.debug = false
    local function Last(n) local l = ns:LogLines() return l[#l - (n or 0)] or "" end
    local function Find(text) return Last():find(text, 1, true) ~= nil end
    local dm, id = ns:SlotSpell(1), ns.spells.slot1.id
    -- 1) a click in the middle of a heal, the dispel goes through
    SetAuras("raid4", { { id = 3980, type = "Magic", spellId = 14517, name = "Inquisition" } })
    local sq = Sq13("raid4")
    _G.UnitCastingInfo = function() return "Soins supérieurs" end
    sq:Click("LeftButton", true)
    _G.UnitCastingInfo = nil
    check(Find("square LeftButton -> raid4 MAGE (" .. dm .. "), has: Inquisition, while casting Soins supérieurs"), "the press: " .. Last())
    sq:Click("LeftButton", false)
    check(#ns:LogLines() == 1, "press and release: one line")
    M.advance(0.1)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-log1", id)
    check(Find("cast " .. id) and Find("0.10 s after the press"), "the cast it asked for: " .. Last())
    SetAuras("raid4", {})
    M.advance(1)
    check(Find("after: raid4 MAGE has: nothing to cure"), "a moment later, what is left: " .. Last())
    -- 2) a dispel Antidote did not ask for
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-log2", 527)
    check(Find("cast 527") and Find("not asked by Antidote"), "another addon's dispel, another rank: " .. Last())
    local n = #ns:LogLines()
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-log3", 2061)
    M.fire("UI_ERROR_MESSAGE", 51, "Vous ne pouvez pas faire ça.")
    check(#ns:LogLines() == n, "a heal, or a red message with no press: nothing written")
    -- 3) refused clicks: the message after the press, or before it in the same instant
    M.advance(2)
    SetAuras("raid4", { { id = 3981, type = "Magic", spellId = 14517, name = "Inquisition" } })
    sq:Click("LeftButton", true)
    M.advance(0.1)
    M.fire("UI_ERROR_MESSAGE", 51, "|cffff0000Hors de portée.|r")
    check(Find("game: Hors de portée.") and not Last():find("|", 1, true), "a late refusal, without colour codes: " .. Last())
    M.advance(4)
    ns:SetDebug(true)
    M.printed = {}
    M.fire("UI_ERROR_MESSAGE", 51, "Une autre action est en cours.")
    sq:Click("LeftButton", true)
    check(Find("game: Une autre action est en cours.") and Last(1):find("square LeftButton", 1, true), "an immediate refusal follows its press")
    check(Has(M.printed, ns.L.DEBUG_REFUSED:format("Magounet", "Une autre action est en cours.")), "and debug mode says it too")
    ns:SetDebug(false)
    M.advance(4)
    M.fire("UI_ERROR_MESSAGE", 51, M.secret("caché"))
    check(#M.errors == 0, "a secret message is harmless")
    -- 4) the Quick dispel button and the keys
    ns.spotButton:Click("LeftButton", true)
    check(Last(1):find("quick LeftButton -> raid4 MAGE (" .. dm .. ")", 1, true) or Find("quick LeftButton -> raid4 MAGE (" .. dm .. ")"), "the Quick dispel button: " .. Last())
    M.advance(4)
    Fight(true)
    ns.spotButton:Click("LeftButton", true)
    check(Find("[combat] quick LeftButton -> nothing cast"), "in combat it casts nothing, and the log says so: " .. Last())
    M.advance(4)
    M.cursorOver = sq
    AntidoteButton2:Click("LeftButton", true)
    M.cursorOver = nil
    check(Find("key2 LeftButton -> raid4 MAGE (" .. ns:SlotSpell(2) .. ")"), "the key, its spell and its target: " .. Last())
    Fight(false)
    -- 5) no names, a bounded size, the window
    check(not table.concat(ns:LogLines(), "\n"):find("Magounet", 1, true), "no player name in the log")
    M.printed = {}
    SlashCmdList.ANTIDOTE("log")
    local box = _G.AntidoteExport and _G.AntidoteExport.box
    check(box and _G.AntidoteExport:IsShown() and box:GetText() == table.concat(ns:LogLines(), "\n") and box._highlighted, "/anti log: ready to copy")
    for i = 1, 2100 do ns.LogLine("filler " .. i) end
    local lines = ns:LogLines()
    check(#lines == 2000 and lines[1]:find("filler 101$") and lines[2000]:find("filler 2100$"), "2000 lines at most, oldest dropped first: " .. #lines)
    SlashCmdList.ANTIDOTE("log")
    local short = box and box:GetText() or ""
    check(select(2, short:gsub("\n", "")) == 199 and short:find("filler 2100$"), "/anti log shows the last 200")
    SlashCmdList.ANTIDOTE("log all")
    check(select(2, box:GetText():gsub("\n", "")) == 1999, "/anti log all shows everything")
    _G.AntidoteExport:Hide()
    -- 6) cleared, empty, damaged by hand
    SlashCmdList.ANTIDOTE("log clear")
    M.printed = {}
    SlashCmdList.ANTIDOTE("log")
    check(Has(M.printed, ns.L.LOG_EMPTY) and not _G.AntidoteExport:IsShown(), "cleared: nothing to show")
    ns.cdb.log = { at = "x", [1] = 12 }
    ns.LogLine("still fine")
    check(Find("still fine"), "a damaged log starts again")
    ns.cdb.log = nil
    SetAuras("raid4", {})
    check(ns.fails.Log == nil and #M.errors == 0 and #M.blocked == 0, "no error in the log itself, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end
