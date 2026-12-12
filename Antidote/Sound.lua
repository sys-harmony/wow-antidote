-- Antidote - Sound: the alert sound when someone needs you
-- Alert sound: rings once when there is someone for YOU to cure (the next player
-- picked for you, in range; with sharing, only your share). One ring per wave,
-- at most every 3 seconds. Default: the game's alarm clock;
-- other game sounds or your own file. Master channel, so it is heard with sound
-- effects off. The tones in Sounds/ are only for the game-played sounds (Engine.lua).

local ADDON, ns = ...
local L = ns.L

local GAP = 3 -- minimum seconds between two alerts

ns.SOUND_ORDER = { "alarm", "bell", "ping", "raid" }
local SOUNDS = {
    bell  = { file = 566027 },                          -- Sound/Doodad/BellTollTribal.ogg
    ping  = { kit = "MAP_PING", id = 3175 },
    alarm = { kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    raid  = { kit = "RAID_WARNING", id = 8959 },
}

------------------------------------------------------------------------
-- Playback
------------------------------------------------------------------------
local function PlayEntry(e)
    local ok, willPlay
    if e.kit then
        ok, willPlay = pcall(PlaySound, (SOUNDKIT and SOUNDKIT[e.kit]) or e.id, "Master")
        if not ok then ns.Fail("PlaySound", willPlay) end
    else
        ok, willPlay = pcall(PlaySoundFile, e.file, "Master")
        if not ok then ns.Fail("PlaySoundFile", willPlay) end
    end
    return ok and willPlay and true or false
end

-- The saved choice, validated ("file" needs a file; anything unknown is the alarm clock).
local function CurrentChoice()
    local db = ns.db
    if db.soundChoice == "file" and db.soundFile then return "file" end
    if SOUNDS[db.soundChoice] then return db.soundChoice end
    return "alarm"
end

-- Plays the chosen alert (or a given choice). Returns true if it will play.
function ns:PlayAlert(choice)
    choice = choice or CurrentChoice()
    if choice == "file" and ns.db.soundFile then return PlayEntry({ file = ns.db.soundFile }) end
    return PlayEntry(SOUNDS[choice] or SOUNDS.alarm)
end

------------------------------------------------------------------------
-- When to ring (after every scan, in combat too)
------------------------------------------------------------------------
local hadJob = false
local lastAlert = -1e9

-- Rings when a job for you appears after a moment without one.
function ns:CheckAlert()
    local job = ns.nextInfo ~= nil
    if job and not hadJob and ns.db.sound then
        local now = GetTime()
        if now - lastAlert >= GAP and not ns.SafeBool(UnitIsDeadOrGhost("player"), false) then
            lastAlert = now
            -- Played on the next frame: a slow first disk read must not delay the scan.
            C_Timer.After(0, function() ns:PlayAlert() end)
        end
    end
    hadJob = job
end

------------------------------------------------------------------------
-- Settings
------------------------------------------------------------------------
function ns:SoundName(choice)
    choice = choice or CurrentChoice()
    if choice == "file" then return L.SOUND_file end
    return L["SOUND_" .. (SOUNDS[choice] and choice or "alarm")]
end

-- Display name, e.g. "Alarm clock" or "Your file (Interface\AddOns\...)".
function ns:SoundDescription()
    local choice = CurrentChoice()
    if choice == "file" then return L.SOUND_DESC_FILE:format(tostring(ns.db.soundFile)) end
    return ns:SoundName(choice)
end

-- True when the alert is your own file.
function ns:SoundIsFile()
    return CurrentChoice() == "file"
end

-- Status line: on/off and the sound's name.
function ns:SoundStatusText()
    return L.SOUND_STATUS:format(ns.db.sound and L.ENABLED or L.DISABLED, ns:SoundDescription())
end

-- Choices in display order; "file" last, once a file was set.
function ns:SoundChoices()
    local list = {}
    for i, k in ipairs(ns.SOUND_ORDER) do list[i] = k end
    if ns.db.soundFile then list[#list + 1] = "file" end
    return list
end

-- Selects a sound and plays it once.
function ns:SetSoundChoice(choice, quiet)
    ns.db.soundChoice = choice
    if ns.Engine then ns.Engine:SoundsChanged() end -- the game-played sounds use your file too
    if not quiet then ns.Print(L.SOUND_SET, ns:SoundDescription()) end
    ns:PlayAlert()
    ns:RefreshConfigIfShown()
end

-- Arrows in the options: previous/next sound.
function ns:CycleSound(delta)
    local list = ns:SoundChoices()
    local at, current = 1, CurrentChoice()
    for i, k in ipairs(list) do if k == current then at = i end end
    at = (at - 1 + delta) % #list + 1
    ns:SetSoundChoice(list[at], true)
end

-- /anti sound file <path or FileDataID>
function ns:SetSoundFile(arg)
    arg = arg and arg:match("^%s*(.-)%s*$") or ""
    local file = tonumber(arg)
    if not file and (arg:lower():match("%.ogg$") or arg:lower():match("%.mp3$")) then
        file = (arg:gsub("/", "\\"))
    end
    if not file then
        ns.Print(L.SOUND_FILE_BAD)
        return false
    end
    ns.db.soundFile = file
    ns:SetSoundChoice("file")
    return true
end

-- /anti sound on|off|test|file|<name>
function ns:HandleSoundCommand(sub, rest)
    local db = ns.db
    if sub == "" then
        ns.Print(ns:SoundStatusText())
        ns.Print(L.SOUND_USAGE)
    elseif sub == "on" or sub == "off" then
        db.sound = (sub == "on")
        ns.Print(ns:SoundStatusText())
        if ns.Engine then ns.Engine:SoundsChanged() end
        ns:RefreshConfigIfShown()
    elseif sub == "test" or sub == "play" then
        ns:PlayAlert()
    elseif sub == "file" then
        ns:SetSoundFile(rest)
    elseif SOUNDS[sub] then
        ns:SetSoundChoice(sub)
    else
        ns.Print(L.SOUND_USAGE)
    end
end
