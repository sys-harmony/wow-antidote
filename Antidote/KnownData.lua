-- Antidote - KnownData: the dispellable debuffs built into this version
-- Collected in game by Antidote players (/anti learned export, or a combat log), merged by
-- tools/merge_learned.lua.
-- Format: [spellID] = { "Magic" | "Curse" | "Disease" | "Poison", instanceID },
-- instanceID being where it was first seen (may be left out). Names in the
-- comments are only there to read the list.

local ADDON, ns = ...

ns.KNOWN_DATA = {
    [113] = { "Magic", 47 }, -- Chains of Ice, Razorfen Kraul
    [744] = { "Poison", 1 }, -- Poison, Kalimdor
    [3427] = { "Disease", 0 }, -- Infected Wound, Eastern Kingdoms
    [3429] = { "Disease", 0 }, -- Plague Mind, Eastern Kingdoms
    [3635] = { "Magic", 1 }, -- Crystal Gaze, Kalimdor
    [5589] = { "Magic", 189 }, -- Hammer of Justice, Scarlet Monastery
    [6146] = { "Magic", 189 }, -- Slow, Scarlet Monastery
    [6984] = { "Magic", 47 }, -- Frost Shot, Razorfen Kraul
    [7964] = { "Magic", 0 }, -- Smoke Bomb, Eastern Kingdoms
    [8139] = { "Disease", 0 }, -- Fevered Fatigue, Eastern Kingdoms
    [8272] = { "Magic", 1 }, -- Mind Tremor, Kalimdor
    [8281] = { "Magic", 47 }, -- Sonic Burst, Razorfen Kraul
    [8988] = { "Magic", 189 }, -- Silence, Scarlet Monastery
    [9672] = { "Magic", 47 }, -- Frostbolt, Razorfen Kraul
    [12531] = { "Magic", 1 }, -- Chilling Touch, Kalimdor
    [13323] = { "Magic", 189 }, -- Polymorph, Scarlet Monastery
    [14517] = { "Magic", 189 }, -- Crusader Strike, Scarlet Monastery
    [14518] = { "Magic", 189 }, -- Crusader Strike, Scarlet Monastery
    [15548] = { "Magic", 47 }, -- Thunderclap, Razorfen Kraul
    [18159] = { "Curse", 1 }, -- Curse of the Vengeful Centaur, Kalimdor
}
