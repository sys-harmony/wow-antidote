-- Antidote - KnownData: the dispellable debuffs built into this version
-- Dispellable debuffs built into this version, collected in game by Antidote
-- players (/anti learned export, or a combat log) and added by the author between
-- versions.
-- Format: [spellID] = { "Magic" | "Curse" | "Disease" | "Poison", instanceID },
-- instanceID being where it was first seen (may be left out). Names in the
-- comments are only there to read the list.

local ADDON, ns = ...

ns.KNOWN_DATA = {
    [113] = { "Magic", 47 }, -- Chaînes de glace, Razorfen Kraul
    [744] = { "Poison", 1 }, -- Poison, Kalimdor
    [3427] = { "Disease", 0 }, -- Blessure infectée, Eastern Kingdoms
    [3429] = { "Disease", 0 }, -- Esprit pestiféré, Eastern Kingdoms
    [3635] = { "Magic", 1 }, -- Regard de cristal, Kalimdor
    [5589] = { "Magic", 189 }, -- Marteau de la justice, Scarlet Monastery
    [6146] = { "Magic", 189 }, -- Lenteur, Scarlet Monastery
    [6984] = { "Magic", 47 }, -- Flèche de givre, Razorfen Kraul
    [7964] = { "Magic", 0 }, -- Bombe fumigène, Eastern Kingdoms
    [8139] = { "Disease", 0 }, -- Fatigue fièvreuse, Eastern Kingdoms
    [8272] = { "Magic", 1 }, -- Tremblement psychique, Kalimdor
    [8281] = { "Magic", 47 }, -- Explosion sonore, Razorfen Kraul
    [8988] = { "Magic", 189 }, -- Silence, Scarlet Monastery
    [9672] = { "Magic", 47 }, -- Eclair de givre, Razorfen Kraul
    [12531] = { "Magic", 1 }, -- Toucher glacial, Kalimdor
    [13323] = { "Magic", 189 }, -- Métamorphose, Scarlet Monastery
    [14517] = { "Magic", 189 }, -- Inquisition, Scarlet Monastery
    [14518] = { "Magic", 189 }, -- Inquisition, Scarlet Monastery
    [15548] = { "Magic", 47 }, -- Coup de tonnerre, Razorfen Kraul
    [18159] = { "Curse", 1 }, -- Malédiction du Centaure vengeur, Kalimdor
}
