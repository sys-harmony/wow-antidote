-- Antidote - Ignore: debuffs left alone: harmless ones, ones to keep, per class
-- Debuffs left alone (like Detox and Decursive): harmless ones, ones to keep
-- (Delusions of Jin'do), and ones irrelevant to some classes (Silence on a rogue).
-- Names and spell IDs are readable out of combat only: in combat Antidote can
-- only ignore debuffs recognised before the fight and "never secret" spells.
-- Entry: { id = spell ID or nil, name = typed name or nil, all = true or
-- classes = { WARRIOR = true, ... } }. Defaults are spell IDs (any language).

local ADDON, ns = ...
local L = ns.L

local CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "PALADIN", "SHAMAN" }
ns.IGNORE_CLASSES = CLASSES
local CLASS_CODE = { WARRIOR = "W", ROGUE = "R", HUNTER = "H", MAGE = "M", WARLOCK = "K", PRIEST = "P", DRUID = "D", PALADIN = "A", SHAMAN = "S" }
local CODE_CLASS = {}
for class, code in pairs(CLASS_CODE) do CODE_CLASS[code] = class end

local MAX_ENTRIES = 40

-- Decursive's lists for the 1.12 content (Forever).
local CASTERS = { "MAGE", "WARLOCK", "DRUID", "PALADIN", "PRIEST", "SHAMAN" }
local NO_MANA = { "WARRIOR", "ROGUE" }
local DEFAULT_IGNORE = {
    { id = 15822, en = "Dreamless Sleep" }, -- a potion: a buff in disguise
    { id = 24360, en = "Greater Dreamless Sleep" },
    { id = 2096, en = "Mind Vision" },
    { id = 24306, en = "Delusions of Jin'do" }, -- the player must see the shades
    { id = 710, en = "Banish", immune = true }, -- out of reach: the whole player is left alone
    { id = 13810, en = "Frost Trap Aura" }, -- reapplied at once
    { id = 15487, en = "Silence", classes = NO_MANA },
    { id = 8281, en = "Sonic Burst", classes = NO_MANA },
    { id = 19372, en = "Ancient Hysteria", classes = NO_MANA },
    { id = 19659, en = "Ignite Mana", classes = NO_MANA },
    { id = 16567, en = "Tainted Mind", classes = NO_MANA },
    { id = 28732, en = "Widow's Embrace", classes = NO_MANA },
    { id = 19496, en = "Magma Shackles", classes = { "HUNTER", "MAGE" } },
    { id = 11443, en = "Cripple", classes = CASTERS },
    { id = 26072, en = "Dust Cloud", classes = CASTERS },
}
local DEFAULT_BY_ID = {}
for _, d in ipairs(DEFAULT_IGNORE) do DEFAULT_BY_ID[d.id] = d end

-- Entry from a default definition.
local function NewEntry(d)
    local e = { id = d.id, name = d.name }
    if d.classes then
        e.classes = {}
        for _, c in ipairs(d.classes) do e.classes[c] = true end
    else
        e.all = true
    end
    return e
end

-- A fresh copy of the default list.
function ns:DefaultIgnoreList()
    local list = {}
    for _, d in ipairs(DEFAULT_IGNORE) do list[#list + 1] = NewEntry(d) end
    return list
end

-- Default list for new character settings (Core.lua).
function ns:CompleteIgnoreList(db)
    if type(db.ignoreList) ~= "table" then db.ignoreList = ns:DefaultIgnoreList() end
end

------------------------------------------------------------------------
-- Names
------------------------------------------------------------------------
local function SpellName(id)
    return id and ns.SpellName and ns.SpellName(id) or nil
end

-- Display name: the spell's localized name, else the typed one.
function ns:IgnoreEntryName(e)
    if e.id then
        return SpellName(e.id) or (DEFAULT_BY_ID[e.id] and DEFAULT_BY_ID[e.id].en) or ("#" .. e.id)
    end
    return e.name or "?"
end

-- Localized class name.
local function ClassName(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (names and names[class]) or (class:sub(1, 1) .. class:sub(2):lower())
end

-- "Everyone" or the classes it applies to.
function ns:IgnoreEntryWho(e)
    if e.all then return L.IGNORE_EVERYONE end
    local t = {}
    for _, c in ipairs(CLASSES) do
        if e.classes and e.classes[c] then t[#t + 1] = ClassName(c) end
    end
    return #t > 0 and table.concat(t, ", ") or L.IGNORE_NOBODY
end

-- Banish-like: the whole player is left alone.
function ns:IgnoreEntryImmune(e)
    return e.id ~= nil and DEFAULT_BY_ID[e.id] ~= nil and DEFAULT_BY_ID[e.id].immune == true
end

------------------------------------------------------------------------
-- Matching (index rebuilt when the list changes)
------------------------------------------------------------------------
ns.ignoreVersion = 1
local index = { list = nil, version = 0, byId = {}, byName = {} }

-- Lookup tables by spell ID and by lowercased name.
local function Index()
    local list = ns.cfg.ignoreList or {}
    if index.list == list and index.version == ns.ignoreVersion then return index end
    wipe(index.byId)
    wipe(index.byName)
    for _, e in ipairs(list) do
        if e.id then
            index.byId[e.id] = e
            local n = SpellName(e.id)
            if n then index.byName[ns.Lower(n)] = e end
        end
        if e.name then index.byName[ns.Lower(e.name)] = e end
    end
    index.list, index.version = list, ns.ignoreVersion
    return index
end

-- Entry ignoring this debuff on this class, or nil (class nil = a pet: "everyone"
-- entries only). Plain values only, never secrets.
function ns:IgnoreEntryFor(spellId, name, class)
    local ix = Index()
    local e = (spellId and ix.byId[spellId]) or (name and ix.byName[ns.Lower(name)])
    if not e then return nil end
    if e.all or (class and e.classes and e.classes[class]) then return e end
    return nil
end

-- After any change of the list (yours or the raid rules).
function ns:IgnoreListChanged()
    ns.ignoreVersion = ns.ignoreVersion + 1
    if ns.ClearAuraVerdicts then ns:ClearAuraVerdicts() end
    if ns.Engine and ns.Engine.SoundsChanged then ns.Engine:SoundsChanged() end -- ignored: no sound
end

-- Entries recognisable in combat. Returns visible, total, known (false: the
-- client cannot tell).
function ns:IgnoreCombatCount()
    local list = ns.cfg.ignoreList or {}
    local get = C_Secrets and C_Secrets.GetSpellAuraSecrecy
    local never = Enum and Enum.SecrecyLevel and Enum.SecrecyLevel.NeverSecret
    local visible = 0
    for _, e in ipairs(list) do
        if e.id and get and never ~= nil then
            local ok, level = pcall(get, e.id)
            if ok and not ns.issecret(level) and level == never then visible = visible + 1 end
        end
    end
    return visible, #list, (get ~= nil and never ~= nil)
end

------------------------------------------------------------------------
-- Editing (your own list; the raid rules are never edited)
------------------------------------------------------------------------
local function OwnList()
    ns:CompleteIgnoreList(ns.db)
    return ns.db.ignoreList
end

-- Your list changed: rebuild, rescan, tell the raid if you share rules.
local function Changed()
    ns:IgnoreListChanged()
    if ns.OnSettingsChanged then ns:OnSettingsChanged(true) end
end

-- Entry matching a spell ID or a name, and its index.
local function Find(list, text)
    text = text and text:match("^%s*(.-)%s*$")
    if not text or text == "" then return nil end
    local id = tonumber(text)
    local lower = ns.Lower(text)
    for i, e in ipairs(list) do
        if id and e.id == id then return i, e end
        if not id then
            if e.name and ns.Lower(e.name) == lower then return i, e end
            local n = e.id and SpellName(e.id)
            if n and ns.Lower(n) == lower then return i, e end
            local d = e.id and DEFAULT_BY_ID[e.id]
            if d and ns.Lower(d.en) == lower then return i, e end
        end
    end
end
ns.FindIgnoreEntry = function(_, text) return Find(OwnList(), text) end

-- text: spell ID or debuff name. Returns the entry, or nil and a message.
function ns:IgnoreAdd(text)
    local list = OwnList()
    text = text and text:match("^%s*(.-)%s*$") or ""
    if text == "" then return nil, L.IGNORE_NEED end
    local _, existing = Find(list, text)
    if existing then return existing, L.IGNORE_ALREADY end
    if #list >= MAX_ENTRIES then return nil, L.IGNORE_FULL:format(MAX_ENTRIES) end
    local id = tonumber(text)
    local e
    if id then
        id = math.floor(id)
        if id <= 0 then return nil, L.IGNORE_NEED end
        e = { id = id, all = true }
    else
        if #text > 40 or text:find("[%c,;:|@~]") then return nil, L.IGNORE_BADNAME end
        e = { name = text, all = true }
    end
    list[#list + 1] = e
    Changed()
    return e
end

-- /anti ignore del <name or id>
function ns:IgnoreRemove(text)
    local list = OwnList()
    local i, e = Find(list, text)
    if not i then return nil end
    table.remove(list, i)
    Changed()
    return e
end

-- Removes an entry (options window).
function ns:IgnoreRemoveEntry(entry)
    local list = OwnList()
    for i, e in ipairs(list) do
        if e == entry then
            table.remove(list, i)
            Changed()
            return true
        end
    end
    return false
end

-- on: true/false, nil toggles
function ns:IgnoreSetAll(entry, on)
    if on == nil then on = not entry.all end
    if on then
        entry.all = true
    else
        entry.all = nil
        entry.classes = entry.classes or {}
    end
    Changed()
end

-- Toggles one class of an entry (options window).
function ns:IgnoreToggleClass(entry, class)
    if entry.all then
        -- from "everyone" to "everyone but this class"
        entry.all = nil
        entry.classes = {}
        for _, c in ipairs(CLASSES) do entry.classes[c] = (c ~= class) or nil end
    else
        entry.classes = entry.classes or {}
        entry.classes[class] = (not entry.classes[class]) or nil
        local n = 0
        for _, c in ipairs(CLASSES) do if entry.classes[c] then n = n + 1 end end
        if n == #CLASSES then entry.all, entry.classes = true, nil end
    end
    Changed()
end

-- /anti ignore reset: back to the defaults.
function ns:IgnoreReset()
    ns.db.ignoreList = ns:DefaultIgnoreList()
    Changed()
end

------------------------------------------------------------------------
-- Raid rules (Sync.lua): "15822@*,15487@WR,~Some name@*"
------------------------------------------------------------------------
function ns:EncodeIgnoreList(list)
    local parts = {}
    for _, e in ipairs(list or {}) do
        local who
        if e.all then
            who = "*"
        else
            local t = {}
            for _, c in ipairs(CLASSES) do
                if e.classes and e.classes[c] then t[#t + 1] = CLASS_CODE[c] end
            end
            who = table.concat(t)
        end
        if who ~= "" then
            if e.id then
                parts[#parts + 1] = e.id .. "@" .. who
            elseif e.name and not e.name:find("[%c,;:|@~]") then
                parts[#parts + 1] = "~" .. e.name .. "@" .. who
            end
        end
        if #parts >= MAX_ENTRIES then break end
    end
    return table.concat(parts, ",")
end

-- Raid rules text -> entries (bad items are skipped).
function ns:DecodeIgnoreList(s)
    local list = {}
    if type(s) ~= "string" then return nil end
    for item in s:gmatch("[^,]+") do
        if #list >= MAX_ENTRIES then break end
        local what, who = item:match("^(.-)@([%*WRHMKPDAS]+)$")
        if what and what ~= "" then
            local e = {}
            local id = what:match("^(%d+)$")
            if id then
                e.id = tonumber(id)
            else
                local name = what:match("^~(.+)$")
                if name and #name <= 40 and not name:find("[%c;:|]") then e.name = name end
            end
            if e.id or e.name then
                if who:find("*", 1, true) then
                    e.all = true
                else
                    e.classes = {}
                    for code in who:gmatch(".") do
                        local c = CODE_CLASS[code]
                        if c then e.classes[c] = true end
                    end
                end
                list[#list + 1] = e
            end
        end
    end
    return list
end

------------------------------------------------------------------------
-- /anti ignore
------------------------------------------------------------------------
function ns:PrintIgnoreList()
    local list = ns.cfg.ignoreList or {}
    ns.Print(L.IGNORE_HEADER:format(#list))
    for _, e in ipairs(list) do
        ns.Print("  " .. ns:IgnoreEntryName(e) .. " - " .. ns:IgnoreEntryWho(e))
    end
    local visible, total, known = ns:IgnoreCombatCount()
    if known then ns.Print(L.IGNORE_COMBAT_COUNT:format(visible, total)) end
    if ns.syncRules and ns.syncRules.ignoreList then ns.Print(L.IGNORE_FROM_RULES) end
end

-- /anti ignore [add|del <name or id>|reset]
function ns:HandleIgnoreCommand(sub, rest)
    if sub == "add" then
        local e, msg = ns:IgnoreAdd(rest)
        if e and not msg then
            ns.Print(L.IGNORE_ADDED, ns:IgnoreEntryName(e))
        else
            ns.Print(msg or L.IGNORE_NEED)
        end
    elseif sub == "del" or sub == "remove" then
        local e = ns:IgnoreRemove(rest)
        ns.Print(e and L.IGNORE_REMOVED:format(ns:IgnoreEntryName(e)) or L.IGNORE_NOT_FOUND:format(rest or ""))
    elseif sub == "reset" then
        ns:IgnoreReset()
        ns.Print(L.IGNORE_RESET)
    else
        ns:PrintIgnoreList()
    end
end
