-- Antidote - Log: a small black box, always on: the last clicks and what the game answered
--
-- Bugs show up when nobody is watching, so the last MAX_LINES events are kept per
-- character (AntidoteCharDB.log, written by the game at logout or /reload) and
-- shown by /anti log, ready to paste in a bug report:
--   * each press of a square, a key or the Quick dispel button: who, which spell,
--     what they had, what you were casting;
--   * the game's red message right after it;
--   * every dispel you cast, and whether an Antidote press asked for it (another
--     addon or an action bar may have);
--   * a moment later, what the player still has, when the game shows it.
-- Players are a group slot and a class, never a name. Nothing here may break a
-- click: every entry point is guarded. The lines are in English, for the author.

local ADDON, ns = ...
local L = ns.L
local issecret = ns.issecret

-- About five long dungeons: measured at some 10 lines a minute in the Scarlet
-- Monastery Library (three per dispel, two per refused click); under half a megabyte.
local MAX_LINES = 5000
local SHOWN_LINES = 200 -- what /anti log shows (/anti log all: everything)
local ANSWER_WINDOW = 1.0 -- seconds: a red message this soon after a press answers it
local CAST_WINDOW = 1.5 -- seconds between a press and the cast it asked for
local AFTER_DELAY = 0.8 -- seconds: the game removes the aura, Antidote reads it again
local PRESS_PAIR = 3 -- seconds: a release this soon after its press is the same click

------------------------------------------------------------------------
-- The ring of lines: log[1..MAX_LINES], log.at = the last one written
------------------------------------------------------------------------
local function Store()
    if not ns.cdb then return nil end
    if type(ns.cdb.log) ~= "table" then ns.cdb.log = { at = 0 } end
    local log = ns.cdb.log
    if type(log.at) ~= "number" or log.at < 0 or log.at > MAX_LINES then log.at = 0 end
    return log
end

local function Add(text)
    local log = Store()
    if not log then return end
    log.at = log.at % MAX_LINES + 1
    log[log.at] = ((date and date("%m-%d %H:%M:%S")) or "?") .. (InCombatLockdown() and " [combat] " or " ") .. text
end

-- An error here is counted with the game's refused calls, never thrown.
local function Guard(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then ns.Fail("Log", err) end
    end
end
ns.LogLine = Guard(Add)

-- The lines (the last ones only, if a number is given), oldest first.
function ns:LogLines(last)
    local out, log = {}, Store()
    if not log then return out end
    for i = MAX_LINES - math.min(last or MAX_LINES, MAX_LINES) + 1, MAX_LINES do
        local line = log[(log.at + i - 1) % MAX_LINES + 1]
        if type(line) == "string" then out[#out + 1] = line end
    end
    return out
end

------------------------------------------------------------------------
-- What is written
------------------------------------------------------------------------
-- "raid4 MAGE"
local function Who(unit)
    local info = ns.unitInfo[unit]
    return unit .. " " .. ((info and info.class) or "?")
end

-- What the last scan saw on a unit.
local function Debuffs(unit)
    local s = ns.state[unit]
    if not s then return "not read" end
    local text
    if s.charmed then
        text = "mind-controlled"
    elseif s.curable then
        text = s.auraNames and #s.auraNames > 0 and table.concat(s.auraNames, ", ") or s.dispelName or "a debuff"
    elseif s.hidden then
        text = "debuffs hidden by the game"
    else
        text = "nothing to cure"
    end
    if s.inRange == false then text = text .. ", out of range" end
    return text
end

-- What you are casting or channeling, or nil.
local function CastingNow()
    local name = UnitCastingInfo and UnitCastingInfo("player")
    if not issecret(name) and name == nil then name = UnitChannelInfo and UnitChannelInfo("player") end
    if issecret(name) then return "a hidden spell" end
    return name or nil
end

local casting = nil -- read before the press: the press itself may stop the cast
local press = nil -- the last press: { t, down, frame, unit, answered }
local held, heldAt = nil, nil -- a red message that came before its press

local function Modifiers()
    return (IsControlKeyDown and IsControlKeyDown() and "ctrl-" or "") .. (IsShiftKeyDown and IsShiftKeyDown() and "shift-" or "")
        .. (IsAltKeyDown and IsAltKeyDown() and "alt-" or "")
end

-- PreClick of every Antidote button.
ns.LogPreClick = Guard(function() casting = CastingNow() end)

-- PostClick of every Antidote button. unit: nil when the press did nothing.
ns.LogPress = Guard(function(frame, source, unit, spell, button, down)
    local now = GetTime()
    -- buttons hear both the press and the release: one line for the two
    if not down and press and press.down and press.frame == frame and now - press.t < PRESS_PAIR then
        press.down = false
        press.t = now
        return
    end
    press = { t = now, down = down and true or false, frame = frame, unit = unit }
    local text = source .. " " .. Modifiers() .. tostring(button)
    if unit then
        text = text .. " -> " .. Who(unit) .. " (" .. tostring(spell or "no spell") .. "), has: " .. Debuffs(unit)
    else
        text = text .. " -> nothing cast: nobody to aim at"
    end
    if casting then text = text .. ", while casting " .. tostring(casting) end
    Add(text)
    -- The game refuses some casts at once, before PostClick.
    if held and heldAt == now then Add("  game: " .. held) end
    held = nil
end)

-- Red messages, only those that answer a press.
ns.LogError = Guard(function(message)
    if issecret(message) then message = "(hidden message)" end
    if type(message) ~= "string" then return end
    message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "/")
    local now = GetTime()
    if press and now - press.t <= ANSWER_WINDOW then
        Add("  game: " .. message)
    else
        held, heldAt = message, now
    end
end)

-- Every rank of the dispels of your class, and the mind-control answer.
local function IsDispel(spellID)
    for _, data in ipairs({ ns.SPELL_DATA[ns.playerClass or ""] or {}, (ns.spells and ns.spells.list) or {} }) do
        for _, e in ipairs(data) do
            if e.id == spellID then return true, e.name end
            for _, id in ipairs(e.ids or {}) do
                if id == spellID then return true, e.names and e.names[1] end
            end
        end
    end
    local charm = ns.spells and ns.spells.charm
    if charm and charm.id == spellID then return true, charm.name end
    return false
end

local After = Guard(function(unit, who)
    if not who or ns.unitInfo[unit] ~= who then return end -- someone else now, or never read (mouseover)
    Add("  after: " .. Who(unit) .. " has: " .. Debuffs(unit))
end)

-- Your own (or your pet's) successful cast.
ns.LogCast = Guard(function(spellID)
    local dispel, name = IsDispel(spellID)
    if not dispel then return end
    local now = GetTime()
    local what = "cast " .. spellID .. " " .. tostring(name or "?")
    if press and press.unit and not press.answered and now - press.t <= CAST_WINDOW then
        press.answered = true
        Add(("  %s, %.2f s after the press"):format(what, now - press.t))
        local unit, who = press.unit, ns.unitInfo[press.unit]
        C_Timer.After(AFTER_DELAY, function() After(unit, who) end)
    else
        Add(what .. ", not asked by Antidote (action bar or another addon)")
    end
end)

ns:On("UI_ERROR_MESSAGE", function(_, _, message) ns.LogError(message) end)

-- Where, with which version: one line per loading screen.
ns:On("PLAYER_ENTERING_WORLD", Guard(function()
    local zone, id = "?", nil
    if GetInstanceInfo then
        local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
        zone, id = ns.SafeValue(name) or "?", ns.SafeValue(instanceID)
    end
    Add(("== Antidote %s, %s, %s (%s), stop my cast: %s"):format(tostring(ns.VERSION), tostring(ns.playerClass), tostring(zone),
        tostring(id or "?"), ns.StopCastingOn and ns:StopCastingOn() and "on" or "off"))
end))

------------------------------------------------------------------------
-- /anti log, /anti log all, /anti log clear
------------------------------------------------------------------------
function ns:HandleLogCommand(sub)
    if sub == "clear" then
        if ns.cdb then ns.cdb.log = nil end
        ns.Print(L.LOG_CLEARED)
        return
    end
    local lines = ns:LogLines(sub ~= "all" and SHOWN_LINES or nil)
    if #lines == 0 then
        ns.Print(L.LOG_EMPTY)
        return
    end
    ns:ShowCopyWindow(table.concat(lines, "\n"), L.LOG_TITLE, L.LOG_HINT)
end
