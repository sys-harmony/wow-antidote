-- Antidote - Core: namespace, saved variables, events, the out-of-combat queue, secret-safe helpers
-- Rules (Forever runs the Midnight client API):
--   * a value that may be secret is never compared, computed with or used as a key;
--   * secure frames change out of combat only: through ns:RunOOC().

local ADDON, ns = ...
local L = ns.L

Antidote = ns -- global, handy for /dump

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.VERSION = (GetMeta and GetMeta(ADDON, "Version")) or "1.0.0"

------------------------------------------------------------------------
-- Secret-safe helpers
------------------------------------------------------------------------
local issecret = issecretvalue or function() return false end
ns.issecret = issecret

-- Plain boolean, or default when the value is secret.
function ns.SafeBool(v, default)
    if issecret(v) then return default end
    return v and true or false
end

-- The value, or nil when it is secret.
function ns.SafeValue(v)
    if issecret(v) then return nil end
    return v
end

-- Chat line with the Antidote prefix.
function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    print("|cff33ff99" .. L.TITLE .. "|r: " .. tostring(msg))
end

-- Silent failures of game calls (a pcall that returned an error), counted per
-- place: a client patch that changes an API shows up here. In debug mode the
-- first failure of each place is printed; /anti status lists them all.
ns.fails = {}
function ns.Fail(site, err)
    local n = (ns.fails[site] or 0) + 1
    ns.fails[site] = n
    if n == 1 then
        local text = (not issecret(err) and type(err) == "string") and err or "?"
        if #text > 120 then text = text:sub(1, 117) .. "..." end
        if ns.LogLine then ns.LogLine("refused call " .. site .. ": " .. text) end -- Log.lua
        if ns.db and ns.db.debug then ns.Print(ns.L.DEBUG_FAIL, site, text) end
    end
end

-- The failures as one line ("place x2, place x1"), or nil.
function ns.FailsText()
    local keys = {}
    for site in pairs(ns.fails) do keys[#keys + 1] = site end
    if #keys == 0 then return nil end
    table.sort(keys)
    for i, site in ipairs(keys) do keys[i] = site .. " x" .. ns.fails[site] end
    return table.concat(keys, ", ")
end

------------------------------------------------------------------------
-- Case-insensitive names
------------------------------------------------------------------------
-- string.lower only handles A-Z. ns.Lower also lowers UTF-8 accented Latin
-- (Latin-1, Latin Extended-A) and Cyrillic capitals: "élise" matches "Élise".
-- For names only (lists, commands, raid rules), never in the scan loop.
local char, byte = string.char, string.byte

local function LowerLatin1(c) -- U+00C0-U+00DE -> U+00E0-U+00FE
    local b = byte(c, 2)
    if b == 0x97 then return c end -- multiplication sign
    return "\195" .. char(b + 0x20)
end

local function LowerExtendedA(c) -- U+0100-U+017F: upper/lower pairs
    local cp = (byte(c, 1) - 0xC0) * 64 + (byte(c, 2) - 0x80)
    if cp == 0x178 then return "\195\191" end -- Y with diaeresis
    local upper
    if cp <= 0x137 or (cp >= 0x14A and cp <= 0x177) then
        upper = cp % 2 == 0 and cp ~= 0x130 -- dotted I has no simple lowercase
    elseif (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then
        upper = cp % 2 == 1
    end
    if not upper then return c end
    cp = cp + 1
    return char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
end

local function LowerCyrillic(c) -- U+0400-U+042F -> U+0430-U+044F
    local b = byte(c, 2)
    if b >= 0x90 and b <= 0x9F then return "\208" .. char(b + 0x20) end
    if b >= 0xA0 then return "\209" .. char(b - 0x20) end
    return "\209" .. char(b + 0x10)
end

-- Lowercase, accented Latin and Cyrillic capitals included.
function ns.Lower(s)
    if type(s) ~= "string" then return s end
    s = s:lower()
    if not s:find("[\195-\197\208]") then return s end -- nothing beyond A-Z to lower
    s = s:gsub("\195[\128-\158]", LowerLatin1)
    s = s:gsub("[\196\197][\128-\191]", LowerExtendedA)
    s = s:gsub("\208[\128-\175]", LowerCyrillic)
    return s
end

-- The first n characters of a UTF-8 text: string.sub counts bytes, and would cut an
-- accented, Cyrillic or Korean letter in half.
function ns.FirstChars(s, n)
    local out = {}
    for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if #out == n then break end
        out[#out + 1] = c
    end
    return table.concat(out)
end

------------------------------------------------------------------------
-- Pixel-perfect layout
------------------------------------------------------------------------
-- Sizes are interface units times the UI scale, and each edge is rounded on its
-- own: equal squares could differ by a pixel. Sizes and offsets are whole screen
-- pixels and frames sit on the pixel grid, so every square is identical.

-- One screen pixel, in the frame's own units.
function ns.OnePixel(frame)
    local factor
    if PixelUtil and PixelUtil.GetPixelToUIUnitFactor then
        local ok, f = pcall(PixelUtil.GetPixelToUIUnitFactor)
        if ok and type(f) == "number" and f > 0 then factor = f end
    end
    if not factor then
        local _, h = GetPhysicalScreenSize()
        factor = (h and h > 0) and (768 / h) or 1
    end
    local scale = frame and frame:GetEffectiveScale() or 1
    if not scale or scale <= 0 then scale = 1 end
    return factor / scale
end

-- Interface units -> whole screen pixels (at least minPixels).
function ns.Pixels(v, px, minPixels)
    local n = math.floor(v / px + 0.5)
    if minPixels and n < minPixels then n = minPixels end
    return n
end

-- Puts a frame's top-left corner on a screen pixel (out of combat).
function ns.SnapFrameToPixels(frame)
    local left, top = frame:GetLeft(), frame:GetTop()
    if not left or not top then return false end
    local px = ns.OnePixel(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ns.Pixels(left, px) * px, ns.Pixels(top, px) * px)
    return true
end

-- Class colour, grey if unknown.
function ns.ClassColor(class)
    local c = class and (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if c then return c.r, c.g, c.b end
    return 0.6, 0.6, 0.6
end

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------
-- AntidoteDB = {
--   dbVersion = ns.DB_VERSION (older data is converted, see MIGRATIONS; a newer
--               version's data is kept and used as far as this version understands it),
--   chars = { ["First Surname - Realm"] = { settings below } },
--   learned = debuffs seen out of combat or received, for every character (Known.lua),
-- }
-- AntidoteCharDB (per character): spell overrides and the raid-master switch.
ns.DEFAULT_CUSTOM = { "HEALER_CC", "DECURSER_CC", "TANK_CC", "SELF", "TANK", "HEALER", "DECURSER", "OTHER_CC", "OTHER", "PET_CC", "PET" }

local DEFAULTS = {
    profile = "smart",
    customOrder = nil, -- filled from DEFAULT_CUSTOM on first use
    playerFirst = true,
    includePets = true,
    debug = false, -- /anti debug: report possibly missed debuffs
    engine = true, -- /anti engine: game-coloured squares while it hides debuffs
    share = true, -- split the work with same-class players
    cover = false, -- raid: groups another dispeller covers are dimmed, not yours (Cover.lua)
    syncFollow = true, -- follow the raid rules
    shareLearned = true, -- exchange learned debuffs with the group's Antidotes (Known.lua)
    preferAbolish = true,
    outside = true, -- a square for your target outside the group (Outside.lua)
    stopCasting = true, -- a click first stops your own cast, as in Decursive (Spells.lua)
    abolishWait = true, -- pass a player over 7 s after your Abolish lands on them
    charmAnswer = true, -- Ctrl-left click / key 3 on a mind-controlled member: the class answer
    sound = true, -- alert sound (Sound.lua)
    soundChoice = "alarm", -- the game's alarm clock
    -- soundFile = nil,     -- /anti sound file: a path or a FileDataID
    filterMode = "mine", -- "mine": debuffs I can cure; "all": any dispellable one
    fallback = "[@mouseover,help,nodead] mouseover; [@target,help,nodead] target",
    priorityNames = {}, -- names cured before anyone else, in order
    skipNames = {}, -- set: name -> true
    tankNames = {}, -- set: name -> true
    -- ignoreList: Ignore.lua (an array: not merged from these defaults)
    grid = {
        shown = true,
        locked = true, -- Alt + drag moves it (unlocked: a plain drag too)
        hideSolo = false,
        showNames = false,
        debuffIcon = false, -- the debuff's icon in lit squares
        size = 20,
        spacing = 2,
        columns = 8,
        scale = 1,
        transparency = 0.45, -- of squares with nothing to cure
        point = { "CENTER", "CENTER", -320, -140 },
    },
    spot = { -- the Quick dispel button at the top of the grid (Spot.lua)
        enabled = true,
        hintShown = false, -- the one-time message that explains it
    },
    minimap = {
        hide = false,
        angle = 200, -- degrees around the minimap
    },
}
ns.DEFAULTS = DEFAULTS

local CHAR_DEFAULTS = {
    master = false, -- /anti master: share my rules with the group
    spellOverride = {}, -- [1] / [2] = spell name or ID
}

-- Copies missing default values into dst (recursive).
local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

-- Full copy of a settings table.
local function DeepCopy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = (type(v) == "table") and DeepCopy(v) or v end
    return c
end

ns.DB_VERSION = 10

-- Conversions of the saved data: MIGRATIONS[v] turns version v - 1 into v. From
-- version 9 (1.0.0-beta32) on nothing is dropped: a format change adds a step
-- here instead. Older data (another character key, names in lists) starts again
-- from the defaults.
local OLDEST = 9
local MIGRATIONS = {
    -- 10 (1.0.0-beta40): debuffs received from one Antidote wait for a second
    -- player; the one they came from is unknown ("?"), so one more is enough.
    [10] = function(root)
        local letter = { Magic = "M", Curse = "C", Disease = "D", Poison = "P" }
        for _, e in pairs(type(root.learned) == "table" and root.learned or {}) do
            if type(e) == "table" and e.r and e.w == nil and letter[e.t] then e.w = { ["?"] = letter[e.t] } end
        end
    end,
}

-- Brings the saved data to this version. Returns "new" (nothing saved yet),
-- "reset" (too old), "newer" (kept as it is) or "ok".
local function Migrate(root)
    local v = root.dbVersion
    if next(root) == nil then
        root.chars, root.dbVersion = {}, ns.DB_VERSION
        return "new"
    end
    if type(v) ~= "number" or v < OLDEST or type(root.chars) ~= "table" then
        wipe(root)
        root.chars, root.dbVersion = {}, ns.DB_VERSION
        return "reset"
    end
    if v > ns.DB_VERSION then return "newer" end
    for step = v + 1, ns.DB_VERSION do
        local f = MIGRATIONS[step]
        if f then
            local ok, err = pcall(f, root)
            if not ok then ns.Fail("Migration " .. step, err) end
        end
        root.dbVersion = step
    end
    return "ok"
end

-- Limits of the saved settings (the same as the options and commands).
local RANGES = {
    size = { 12, 40, true }, columns = { 1, 40, true }, spacing = { 0, 10, true },
    scale = { 0.5, 2 }, transparency = { 0, 0.9 },
}
local CHOICES = {
    profile = { smart = true, detox = true, tank = true, custom = true },
    filterMode = { mine = true, all = true },
}

-- Drops saved values of the wrong type (a hand edit, another version): the
-- defaults fill them in again. Unknown keys are left alone (a newer version's).
local function Sanitize(defaults, db)
    for k, def in pairs(defaults) do
        local v = db[k]
        if v ~= nil and type(v) ~= type(def) then
            db[k] = nil
        elseif type(def) == "table" and type(v) == "table" and next(def) and #def == 0 then
            Sanitize(def, v) -- a group of settings (grid, spot, minimap)
        end
    end
end

-- Values out of range or unknown, lists holding something else than names.
local function Validate(db)
    for k, set in pairs(CHOICES) do
        if not set[db[k]] then db[k] = DEFAULTS[k] end
    end
    local grid = db.grid
    for k, r in pairs(RANGES) do
        local v = grid[k]
        if v ~= v or v == math.huge or v == -math.huge then v = DEFAULTS.grid[k] end -- NaN, infinity
        v = math.min(r[2], math.max(r[1], v))
        if r[3] then v = math.floor(v + 0.5) end
        grid[k] = v
    end
    local p = grid.point
    if type(p[1]) ~= "string" or type(p[2]) ~= "string" or type(p[3]) ~= "number" or type(p[4]) ~= "number" then
        grid.point = CopyTable(DEFAULTS.grid.point)
    end
    local names = {}
    for _, n in ipairs(db.priorityNames) do
        if type(n) == "string" and n ~= "" then names[#names + 1] = n end
    end
    db.priorityNames = names
    for _, field in ipairs({ "skipNames", "tankNames" }) do
        for k, v in pairs(db[field]) do
            if type(k) ~= "string" or v ~= true then db[field][k] = nil end
        end
    end
    if db.soundFile ~= nil and type(db.soundFile) ~= "string" and type(db.soundFile) ~= "number" then db.soundFile = nil end
    -- custom order: known categories once each, the missing ones at the end
    if type(db.customOrder) == "table" then
        local valid, seen, order = {}, {}, {}
        for _, c in ipairs(ns.DEFAULT_CUSTOM) do valid[c] = true end
        for _, c in ipairs(db.customOrder) do
            if valid[c] and not seen[c] then order[#order + 1], seen[c] = c, true end
        end
        for _, c in ipairs(ns.DEFAULT_CUSTOM) do
            if not seen[c] then order[#order + 1] = c end
        end
        db.customOrder = order
    end
    if type(db.ignoreList) == "table" then
        local list = {}
        for _, e in ipairs(db.ignoreList) do
            if type(e) == "table" and (type(e.id) == "number" or type(e.name) == "string") then list[#list + 1] = e end
        end
        db.ignoreList = list
    end
end

-- "First Surname - Realm": key of this character's settings (UnitName gives
-- the surname as its second value on WoW Forever).
function ns:CharKey()
    local ok, name, surname = pcall(UnitName or function() end, "player")
    local realm = GetRealmName and GetRealmName()
    if not ok or ns.issecret(name) then name = nil end
    if ns.issecret(surname) then surname = nil end
    if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return nil end
    if type(realm) ~= "string" or realm == "" then realm = "?" end
    if type(surname) == "string" and surname ~= "" then name = name .. " " .. surname end
    return name .. " - " .. realm
end

-- Checks the settings and fills the missing ones with defaults.
local function Complete(db)
    Sanitize(DEFAULTS, db)
    CopyDefaults(DEFAULTS, db)
    if type(db.customOrder) ~= "table" or #db.customOrder == 0 then
        db.customOrder = CopyTable(ns.DEFAULT_CUSTOM)
    end
    if db.ignoreList ~= nil and type(db.ignoreList) ~= "table" then db.ignoreList = nil end
    Validate(db)
    if ns.CompleteIgnoreList then ns:CompleteIgnoreList(db) end
    return db
end

-- Loads this character's settings. False: too early (name unknown yet).
local function InitDB()
    local key = ns:CharKey()
    if not key then return false end -- try again at PLAYER_LOGIN
    AntidoteDB = AntidoteDB or {}
    AntidoteCharDB = AntidoteCharDB or {}
    local root = AntidoteDB
    ns.dbState = Migrate(root)
    if type(AntidoteCharDB.master) ~= "boolean" then AntidoteCharDB.master = nil end
    if type(AntidoteCharDB.spellOverride) ~= "table" then AntidoteCharDB.spellOverride = nil end
    CopyDefaults(CHAR_DEFAULTS, AntidoteCharDB)
    if type(root.learned) ~= "table" then root.learned = {} end
    ns.learned = root.learned -- debuffs learned out of combat, for every character
    if ns.BuildKnown then ns:BuildKnown() end -- Known.lua: learned + built in
    local db = root.chars[key]
    if type(db) ~= "table" then
        db = {}
        root.chars[key] = db
    end
    ns.charKey = key
    ns.db = Complete(db)
    ns.cdb = AntidoteCharDB
    return true
end

-- /anti reset: this character only.
function ns:ResetDB()
    local db = ns.db
    wipe(db)
    Complete(db)
    ns.db = db
end

-- Other characters with settings (sorted).
function ns:OtherCharacters()
    local list = {}
    for key in pairs((AntidoteDB and AntidoteDB.chars) or {}) do
        if key ~= ns.charKey then list[#list + 1] = key end
    end
    table.sort(list)
    return list
end

-- Copies another character's settings into this one (same table, so references
-- to ns.db stay valid).
function ns:CopySettingsFrom(key)
    local src = AntidoteDB and AntidoteDB.chars and AntidoteDB.chars[key]
    if type(src) ~= "table" or key == ns.charKey then return false end
    local copy = DeepCopy(src)
    local db = ns.db
    wipe(db)
    for k, v in pairs(copy) do db[k] = v end
    Complete(db)
    return true
end

------------------------------------------------------------------------
-- Effective settings: the raid rules (Sync.lua) when followed, else your own.
-- Read ns.cfg.x for these keys; write ns.db.x.
------------------------------------------------------------------------
ns.SYNCED = {
    profile = true, customOrder = true, playerFirst = true, share = true, includePets = true,
    filterMode = true, tankNames = true, priorityNames = true, skipNames = true, ignoreList = true,
    cover = true,
}
ns.cfg = setmetatable({}, {
    __index = function(_, k)
        local r = ns.syncRules
        if r and ns.SYNCED[k] and r[k] ~= nil then return r[k] end
        return ns.db[k]
    end,
    __newindex = function() error("Antidote: write settings to ns.db, not ns.cfg") end,
})

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

-- Registers an event handler (several per event).
function ns:On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        eventFrame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

------------------------------------------------------------------------
-- Out-of-combat queue for protected changes
------------------------------------------------------------------------
local pending, pendingOrder = {}, {}

-- Runs fn now, or after combat if in combat (one pending call per key).
function ns:RunOOC(key, fn)
    if not InCombatLockdown() then
        fn()
        return true
    end
    if not pending[key] then
        pendingOrder[#pendingOrder + 1] = key
    end
    pending[key] = fn
    return false
end

-- Calls waiting for the end of combat.
function ns:PendingCount()
    return #pendingOrder
end

ns:On("PLAYER_REGEN_ENABLED", function()
    ns.inCombat = false
    local order = pendingOrder
    pendingOrder = {}
    for _, key in ipairs(order) do
        local fn = pending[key]
        pending[key] = nil
        if fn then
            local ok, err = pcall(fn)
            if not ok then geterrorhandler()(err) end
        end
    end
    if ns.OnCombatEnd then ns:OnCombatEnd() end
end)

ns:On("PLAYER_REGEN_DISABLED", function()
    ns.inCombat = true
    if ns.OnCombatStart then ns:OnCombatStart() end
end)

------------------------------------------------------------------------
-- Life cycle
------------------------------------------------------------------------
ns:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    InitDB()
end)
ns.InitDB = InitDB

-- Secure frames cannot be created in combat (e.g. /reload in combat): built
-- through the out-of-combat queue.
local function InitProtected()
    ns:InitSecure()
    ns:InitGrid()
    ns:InitSpot()
    ns.protectedReady = true
    ns:RebuildRoster()
end

ns:On("PLAYER_LOGIN", function()
    if not ns.db and not InitDB() then
        -- should not happen: no name to save the settings under
        ns.charKey = "?"
        AntidoteDB = AntidoteDB or {}
        AntidoteDB.chars = AntidoteDB.chars or {}
        AntidoteDB.chars["?"] = AntidoteDB.chars["?"] or {}
        ns.db = Complete(AntidoteDB.chars["?"])
        AntidoteCharDB = AntidoteCharDB or {}
        ns.cdb = CopyDefaults(CHAR_DEFAULTS, AntidoteCharDB)
        if type(AntidoteDB.learned) ~= "table" then AntidoteDB.learned = {} end
        ns.learned = AntidoteDB.learned
        ns:BuildKnown()
    end
    ns.playerClass = select(2, UnitClass("player"))
    ns.inCombat = InCombatLockdown()

    ns:DetectSpells()
    ns:InitScanner()
    ns:InitConfig()
    ns:InitSync()
    ns:InitKnown()
    if ns.InitMinimap then ns:InitMinimap() end
    ns:RebuildRoster() -- insecure part only until the secure frames exist
    ns:RunOOC("init-protected", InitProtected)

    ns.Print(L.LOADED, ns.VERSION)
    if ns.dbState == "newer" then ns.Print(L.DB_NEWER) end
    if not ns.spells.slot1 then
        ns.Print(L.NO_SPELL)
    end
    if ns.db.debug then ns.Print(L.DEBUG_ON) end -- a reminder that debug mode is still on
end)

-- Group changed: rebuild the roster and the block.
local function RosterChanged()
    if ns.RebuildRoster and ns.db then ns:RebuildRoster() end
end

-- Spells changed (learned, talents): detect again.
local retryScheduled = false
local function SpellsChanged()
    if not ns.db then return end
    local had = ns.spells and ns.spells.slot1
    ns:DetectSpells()
    -- The spell book can answer late right after a change: if the spell vanished,
    -- look again shortly (a real unlearn simply stays gone).
    if had and not ns.spells.slot1 and not retryScheduled then
        retryScheduled = true
        C_Timer.After(1.5, function()
            retryScheduled = false
            if ns.db then SpellsChanged() end
        end)
    end
    if ns.ApplySpellsToButtons then ns:ApplySpellsToButtons() end
    -- the block and the button show or hide with the spells: lay them out again
    if ns.LayoutGrid then ns:LayoutGrid() end
    if ns.LayoutSpot then ns:LayoutSpot() end
end

ns:On("PLAYER_ENTERING_WORLD", RosterChanged)
ns:On("GROUP_ROSTER_UPDATE", RosterChanged)
ns:On("PLAYER_ROLES_ASSIGNED", RosterChanged)
ns:On("UNIT_PET", function(_, unit)
    if ns.db and ns.cfg.includePets then RosterChanged() end
    local u = ns.SafeValue(unit)
    if ns.playerClass == "WARLOCK" and (u == nil or u == "player") then SpellsChanged() end
end)
ns:On("SPELLS_CHANGED", SpellsChanged)
ns:On("LEARNED_SPELL_IN_SKILL_LINE", SpellsChanged)
ns:On("PET_BAR_UPDATE", function()
    if ns.playerClass == "WARLOCK" then SpellsChanged() end
end)

-- Global used by Bindings.xml
function Antidote_ToggleGrid()
    if ns.ToggleGrid then ns:ToggleGrid() end
end
