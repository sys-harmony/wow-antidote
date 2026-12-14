-- Antidote - Spells: dispel spells, the debuff types each cures, the spell on each key
-- Known dispel spells, the debuff types each cures, and which spell goes on
-- slot 1 (left click, key 1) and slot 2 (right click, key 2).
-- Detection: spell IDs (all ranks), then their localized names, then literal
-- names in the spell book (in case Forever renumbers a spell).
-- /anti spell1|spell2 forces a spell.

local ADDON, ns = ...
local L = ns.L

local DATA = {
    PRIEST = {
        { key = "DISPEL_MAGIC", ids = { 527, 988 }, names = { "Dispel Magic", "Dissipation de la magie" }, types = { Magic = true }, prio = 2 },
        { key = "ABOLISH_DISEASE", ids = { 552 }, names = { "Abolish Disease", "Abolir maladie" }, types = { Disease = true }, prio = 3, abolish = true },
        { key = "CURE_DISEASE", ids = { 528 }, names = { "Cure Disease", "Guérison des maladies" }, types = { Disease = true }, prio = 2 },
    },
    PALADIN = {
        { key = "CLEANSE", ids = { 4987 }, names = { "Cleanse", "Épuration" }, types = { Magic = true, Poison = true, Disease = true }, prio = 3 },
        { key = "PURIFY", ids = { 1152 }, names = { "Purify", "Purification" }, types = { Poison = true, Disease = true }, prio = 2 },
    },
    DRUID = {
        { key = "REMOVE_CURSE", ids = { 2782 }, names = { "Remove Curse", "Délivrance de la malédiction" }, types = { Curse = true }, prio = 2 },
        { key = "ABOLISH_POISON", ids = { 2893 }, names = { "Abolish Poison", "Abolir le poison" }, types = { Poison = true }, prio = 3, abolish = true },
        { key = "CURE_POISON", ids = { 8946 }, names = { "Cure Poison", "Guérison du poison" }, types = { Poison = true }, prio = 2 },
    },
    MAGE = {
        { key = "REMOVE_LESSER_CURSE", ids = { 475 }, names = { "Remove Lesser Curse", "Remove Curse", "Délivrance de la malédiction mineure", "Délivrance de la malédiction" }, types = { Curse = true }, prio = 2 },
    },
    SHAMAN = {
        { key = "CURE_POISON", ids = { 526 }, names = { "Cure Poison", "Guérison du poison" }, types = { Poison = true }, prio = 2 },
        { key = "CURE_DISEASE", ids = { 2870 }, names = { "Cure Disease", "Guérison des maladies" }, types = { Disease = true }, prio = 2 },
    },
    WARLOCK = { -- felhunter
        { key = "DEVOUR_MAGIC", ids = { 19505, 19731, 19734, 19736 }, names = { "Devour Magic", "Dévorer la magie" }, types = { Magic = true }, prio = 2, pet = true },
    },
}
ns.SPELL_DATA = DATA

-- Answer to a mind-controlled member (Decursive's 1.12 list): an offensive dispel
-- or a spell that takes them out of the fight; first known entry wins. Druids and
-- paladins have none (the square still shows it).
local CHARM = {
    PRIEST = {
        { key = "DISPEL_MAGIC", ids = { 527, 988 }, names = { "Dispel Magic", "Dissipation de la magie" } },
    },
    SHAMAN = {
        { key = "PURGE", ids = { 370, 8012 }, names = { "Purge" } },
    },
    MAGE = {
        { key = "POLYMORPH", ids = { 118, 12824, 12825, 12826 }, names = { "Polymorph", "Métamorphose" } },
    },
    WARLOCK = {
        { key = "DEVOUR_MAGIC", ids = { 19505, 19731, 19734, 19736 }, names = { "Devour Magic", "Dévorer la magie" }, pet = true },
        { key = "FEAR", ids = { 5782, 6213, 6215 }, names = { "Fear", "Peur" } },
    },
}

-- Classes that cure something (role heuristics).
ns.DISPEL_CLASSES = { PRIEST = true, PALADIN = true, DRUID = true, MAGE = true, SHAMAN = true }

local BANK_PLAYER = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
local BANK_PET = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet) or 1

-- Localized spell name, or nil.
local function SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if not ok then ns.Fail("C_Spell.GetSpellName", name) end
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return nil
end
ns.SpellName = SpellName

-- Spell icon, with a generic fallback.
local function SpellIcon(spell)
    if spell and C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, spell)
        if ok and icon then return icon end
    end
    return 136071 -- generic dispel-like icon
end
ns.SpellIcon = SpellIcon

-- Known by the player (or the pet: felhunter), whatever the API generation.
local function IsKnownID(id, pet)
    local bank = pet and BANK_PET or BANK_PLAYER
    local SB = C_SpellBook
    if SB and SB.IsSpellKnown then
        local ok, known = pcall(SB.IsSpellKnown, id, bank)
        if ok and known then return true end
    end
    if SB and SB.IsSpellKnownOrInSpellBook then
        local ok, known = pcall(SB.IsSpellKnownOrInSpellBook, id, bank)
        if ok and known then return true end
    end
    if not pet and IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, id)
        if ok and known then return true end
    end
    return false
end

-- Spell book lookup by name: spell ID and name, or nil.
local function FindByName(name)
    local SB = C_SpellBook
    if not (SB and SB.FindSpellBookSlotForSpell and SB.GetSpellBookItemInfo) then return nil end
    local ok, slot, bank = pcall(SB.FindSpellBookSlotForSpell, name)
    if not ok or not slot then return nil end
    local ok2, info = pcall(SB.GetSpellBookItemInfo, slot, bank)
    if ok2 and type(info) == "table" and info.spellID then
        return info.spellID, info.name
    end
    return nil
end

-- Spell ID and name of an entry the player knows, or nil.
local function Resolve(entry)
    -- 1) known spell IDs, highest rank first
    for i = #entry.ids, 1, -1 do
        local id = entry.ids[i]
        if IsKnownID(id, entry.pet) then
            return id, SpellName(id) or entry.names[1]
        end
    end
    -- 2) names: localized name of the first ID, then the literal names
    local tried = {}
    local candidates = {}
    local loc = SpellName(entry.ids[1])
    if loc then candidates[#candidates + 1] = loc end
    for _, n in ipairs(entry.names) do candidates[#candidates + 1] = n end
    for _, n in ipairs(candidates) do
        if not tried[n] then
            tried[n] = true
            local id, name = FindByName(n)
            if id then return id, name or n end
        end
    end
    return nil
end

-- ns.spells = {
--   list   = { resolved entries },
--   best   = { [dispelType] = entry },
--   slot1, slot2 = entries ({ name = <spell name used in attributes>, types = {...} }),
--   charm = answer to mind control, or nil,
-- }
function ns:DetectSpells()
    local class = ns.playerClass or select(2, UnitClass("player"))
    local db = ns.db
    local preferAbolish = not db or db.preferAbolish ~= false
    local list, best = {}, {}

    for order, entry in ipairs(DATA[class] or {}) do
        local id, name = Resolve(entry)
        if id then
            local prio = entry.prio
            if entry.abolish and not preferAbolish then prio = prio - 2 end
            list[#list + 1] = {
                key = entry.key, id = id, name = name, types = entry.types,
                prio = prio, pet = entry.pet, order = order,
            }
        end
    end

    for _, r in ipairs(list) do
        for t in pairs(r.types) do
            if not best[t] or r.prio > best[t].prio then best[t] = r end
        end
    end

    -- Slots: distinct best spells in data order (the first entry is the main spell).
    local slots, seen = {}, {}
    for _, r in ipairs(list) do
        local used = false
        for t in pairs(r.types) do
            if best[t] == r then used = true end
        end
        if used and not seen[r] then
            seen[r] = true
            slots[#slots + 1] = r
        end
    end

    -- Manual overrides (/anti spell1 <name>)
    local over = ns.cdb and ns.cdb.spellOverride
    for i = 1, 2 do
        local o = over and over[i]
        if o and o ~= "" then
            local id = tonumber(o)
            local name = id and SpellName(id) or o
            slots[i] = { key = "OVERRIDE" .. i, id = id, name = name, types = (slots[i] and slots[i].types) or {}, override = true }
        end
    end

    -- Mind control answer
    local charm
    for _, entry in ipairs(CHARM[class] or {}) do
        local id, name = Resolve(entry)
        if id then charm = { key = entry.key, id = id, name = name } break end
    end

    ns.spells = { list = list, best = best, slot1 = slots[1], slot2 = slots[2], charm = charm }
    ns.spellsVersion = (ns.spellsVersion or 0) + 1
    if ns.BuildSlotCurves then ns:BuildSlotCurves() end
    return ns.spells
end

-- A click first stops your own cast (a heal half-way through), then dispels:
-- Decursive does the same. On by default; never when the pet dispels (felhunter),
-- since stopping your cast would not help it.
function ns:StopCastingOn()
    if ns.db and ns.db.stopCasting == false then return false end
    local s1 = ns.spells and ns.spells.slot1
    return s1 ~= nil and not s1.pet
end

-- The macro a click runs when it stops your cast first, or nil.
function ns.StopCastMacro(unit, spell)
    if not unit or not spell then return nil end
    return "/stopcasting\n/cast [@" .. unit .. "] " .. spell
end

-- Spell for a dispel type (out of combat, when the type is readable).
function ns:SpellForType(dispelName)
    local s = ns.spells
    if not s then return nil end
    local e = dispelName and s.best[dispelName]
    if e then return e.name end
    return s.slot1 and s.slot1.name
end

-- Spell for a mind-controlled member, or nil.
function ns:CharmSpell()
    local c = ns.spells and ns.spells.charm
    return c and c.name
end

-- The same, if the player wants it (Ctrl-left click, Antidote key 3), or nil.
function ns:CharmAnswer()
    if ns.db and ns.db.charmAnswer == false then return nil end
    return ns:CharmSpell()
end

-- Spell name on slot i (1 or 2), or nil.
function ns:SlotSpell(i)
    local s = ns.spells
    local e = s and s["slot" .. i]
    return e and e.name
end

-- Spell used for range checks.
function ns:RangeSpell()
    local s = ns.spells
    return s and s.slot1 and (s.slot1.id or s.slot1.name)
end

-- /anti spells: the detected spells and slots.
function ns:SpellsText()
    return L.SPELLS:format(ns:SlotSpell(1) or L.NONE, ns:SlotSpell(2) or L.NONE)
end
