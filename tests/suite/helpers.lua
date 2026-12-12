-- Antidote tests - helpers shared by the parts of the suite. run_tests.lua loads
-- this file once the addon is loaded; each part takes what it needs from T.
local T = ...
local M, ns = T.M, T.ns
local U = T.U

-- The Quick dispel button looks grey (beta35: the only "not usable" look).
local function SpotGrey()
    local o = ns.spotOverlay
    return o and o.icon1._desat and not o.glow:IsShown() and true or false
end

local function Printed(text)
    for _, line in ipairs(M.printed) do if line:find(text, 1, true) then return true end end
    return false
end
-- what the button's tooltip says
local function Said(text)
    local t = _G.AntidoteTooltip
    if not (t and t:IsShown()) then return false end
    for _, l in ipairs(t._lines or {}) do if tostring(l):find(text, 1, true) then return true end end
    return false
end

------------------------------------------------------------------------
-- The beta13 world: a priest in a 6-man raid, and what its parts use
------------------------------------------------------------------------
local function World13()
    M.inCombat = false
    ns.inCombat = false
    M.raid, M.party = true, false
    M.partyList = {}
    M.mouseOver, M.mouseoverUnit, M.targetUnit = nil, nil, nil
    M.hideAuraList = false
    M.neverSecret = {}
    M.units = {
        raid1 = U("Moi", "PRIEST", "HEALER"),
        raid2 = U("Tankou", "WARRIOR", "TANK", { mt = true, leader = true }),
        raid3 = U("Voleur", "ROGUE", "DAMAGER"),
        raid4 = U("Magounet", "MAGE", "DAMAGER"),
        raid5 = U("Druidette", "DRUID", "HEALER"),
        raid6 = U("Démo", "WARLOCK", "DAMAGER"),
    }
    for _, u in pairs(M.units) do u.inRange = true end
    M.units.player = M.units.raid1
    M.known = { [527] = true, [988] = true, [552] = true, [528] = true }
    M.playerTypes = { Magic = true, Disease = true }
    ns.playerClass = "PRIEST"
    ns.db.share = false
    ns.db.profile = "smart"
    ns.db.includePets = true
    ns.db.syncFollow = true
    ns.cdb.master = false
    ns.db.tankNames, ns.db.skipNames, ns.db.priorityNames = {}, {}, {}
    if ns.DropRaidRules then ns.DropRaidRules() end
    ns:DetectSpells()
    ns:ApplySpellsToButtons()
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
end
local function SetAuras(unit, list) M.units[unit].auras = list M.fire("UNIT_AURA", unit) M.advance(0.3) end
-- forgets every learned debuff (Known.lua rebuilds its view)
local function ClearLearned() for k in pairs(ns.learned) do ns.learned[k] = nil end ns:BuildKnown() end
local function St(unit) return ns.state[unit] or {} end
local function Sq13(unit) for _, sq in ipairs(ns.squares) do if sq:GetAttribute("unit") == unit and sq:IsShown() then return sq end end end
local function Fight(on)
    M.inCombat = on
    M.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    M.advance(0.6)
end
local function Has(list, text) for _, l in ipairs(list or {}) do if tostring(l):find(text, 1, true) then return true end end return false end
local function TipLines(unit)
    local sq = Sq13(unit)
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    M.advance(0.4)
    local lines = _G.AntidoteTooltip and _G.AntidoteTooltip._lines or {}
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    return lines
end

T.SpotGrey, T.Printed, T.Said = SpotGrey, Printed, Said
T.World13, T.SetAuras, T.ClearLearned, T.St, T.Sq13 = World13, SetAuras, ClearLearned, St, Sq13
T.Fight, T.Has, T.TipLines = Fight, Has, TipLines
