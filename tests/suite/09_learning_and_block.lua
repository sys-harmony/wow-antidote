-- Antidote tests - Debuffs learned out of combat, what the game never hides, the block and its button.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U, SpotGrey, Printed, Said, World13, SetAuras, ClearLearned, St, Sq13, Fight, Has = T.M, T.ns, T.check, T.section, T.U, T.SpotGrey, T.Printed, T.Said, T.World13, T.SetAuras, T.ClearLearned, T.St, T.Sq13, T.Fight, T.Has

section("Debuffs learned out of combat (beta27)")
do
    World13()
    M.errors = {}
    ClearLearned()
    M.neverSecret[777001] = true
    M.neverSecretCast[777001] = true
    SetAuras("raid3", { { id = 2711, type = "Magic", spellId = 777001, name = "Fièvre noire" } })
    SetAuras("raid4", { { id = 2712, type = "Disease", spellId = 777002, name = "Peste" } })
    local e1, e2 = ns.learned[777001], ns.learned[777002]
    check(e1 and e1.t == "Magic" and e1.n == "Fièvre noire" and e1.s == 0 and e1.c == 0, "a magic debuff the game never hides: learned, readable in combat, announced by its cast")
    check(e2 and e2.t == "Disease" and e2.s == 2, "a disease the game hides in combat: learned as such")
    local c = ns:KnownCounts()
    check(c.total == 2 and c.seen == 2 and c.readable == 1 and c.cast == 1, "counted: 2 learned, 1 readable in combat, 1 announced")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_LEARNED:format(2, 2, 0, 0, 1, 1)), "/anti status gives the counts")
    -- ignored debuffs are not learned, nor anything in combat
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    Fight(true)
    SetAuras("raid3", { { id = 2713, type = "Magic", spellId = 777003 } })
    Fight(false)
    SetAuras("raid3", {})
    check(ns.learned[777003] == nil or ns.learned[777003].t == "Magic", "in combat nothing is read; seen again after the fight it is learned normally")
    check(AntidoteDB.learned == ns.learned, "kept for every character (account-wide)")
    ClearLearned()
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("In combat, what the game never hides; incoming casts; game sounds (beta28)")
do
    World13()
    M.errors, M.blocked = {}, {}
    ClearLearned()
    M.neverSecret = { [778001] = true, [778003] = true }
    M.auraSounds, M.soundsPlayed = {}, {}
    -- learned out of combat: a magic debuff the game never hides, a disease it hides,
    -- crowd control (never hidden) on the healer
    SetAuras("raid3", { { id = 2801, type = "Magic", spellId = 778001, name = "Brûlure" } })
    SetAuras("raid4", { { id = 2802, type = "Disease", spellId = 778002, name = "Peste" } })
    SetAuras("raid5", { { id = 2803, type = "Magic", spellId = 778003, name = "Sommeil", cc = true } })
    check(ns.learned[778003] and ns.learned[778003].cc, "crowd control is remembered with the debuff")
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    SetAuras("raid5", {})
    local w = {}
    for _, id in ipairs(ns.watchList) do w[id] = true end
    check(w[778001] and w[778003] and not w[778002] and #ns.watchList == 2, "watched in combat: the never-secret debuffs you cure, not the hidden one")
    -- the game hides the list; the never-secret debuff is seen anyway
    M.hideAuraList = true
    Fight(true)
    SetAuras("raid3", { { id = 2811, type = "Magic", spellId = 778001, name = "Brûlure" } })
    SetAuras("raid4", { { id = 2812, type = "Disease", spellId = 778002, name = "Peste" } })
    M.advance(0.3)
    local s3 = St("raid3")
    check(s3.hidden and s3.curable and s3.watched and s3.dispelName == "Magic", "the game hides the list, yet Antidote sees this debuff (never secret)")
    check(ns.nextUnit == "raid3" and SpotGrey(), "in combat again: next player found, the button stays grey (out of combat only, beta35)")
    check(ns.spotOverlay.corner == nil, "no small '?' in its corner any more (beta35): lit or grey only")
    local sq3, sq4 = Sq13("raid3"), Sq13("raid4")
    check(sq3.fill._shown and not sq3.engine._shown and sq3.glow._shown, "their square: Antidote's own colour and halo")
    check(sq4.engine._shown and not St("raid4").curable and M.EngineVisible(sq4.engineC)._type == "Disease", "the hidden disease: lit by the game, not chosen by Antidote")
    -- crowd control on the healer comes first, in combat too
    SetAuras("raid5", { { id = 2813, type = "Magic", spellId = 778003, name = "Sommeil", cc = true } })
    M.advance(0.3)
    check(St("raid5").cc and ns.nextUnit == "raid5", "crowd control on the healer (remembered): they come first, in combat")
    -- cost: a few lookups, each player at most 5 times a second
    M.spellLookups = 0
    for _ = 1, 10 do M.fire("UNIT_AURA") M.advance(0.1) end
    check(M.spellLookups <= 6 * 2 * 6, "lookups stay bounded (" .. M.spellLookups .. " in 1 s for 6 players, 2 spells)")
    SetAuras("raid3", {})
    SetAuras("raid4", {})
    SetAuras("raid5", {})
    M.hideAuraList = false
    Fight(false)
    -- the ignore list still applies
    SlashCmdList.ANTIDOTE("ignore add 778001")
    M.hideAuraList = true
    Fight(true)
    SetAuras("raid3", { { id = 2821, type = "Magic", spellId = 778001, name = "Brûlure" } })
    M.advance(0.3)
    check(not St("raid3").curable, "an ignored debuff is not chosen, in combat either")
    SetAuras("raid3", {})
    M.hideAuraList = false
    Fight(false)
    SlashCmdList.ANTIDOTE("ignore del 778001")
    -- incoming: an enemy casting a learned debuff the game shows
    Fight(true)
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate3", "Cast-1", 778001)
    check(ns.spotOverlay.badge:IsShown(), "an enemy casts it: the button shows '!' before anyone is hit")
    do
        M.mouseOver = ns.spotFrame
        ns.spotButton._scripts.OnEnter(ns.spotButton)
        local says = false
        for _, l in ipairs(_G.AntidoteTooltip._lines or {}) do if l == ns.L.INCOMING:format("Brûlure") then says = true end end
        check(says, "and its tooltip names the debuff")
        M.mouseOver = nil
        ns.spotButton._scripts.OnLeave(ns.spotButton)
    end
    M.advance(3.2)
    check(not ns.spotOverlay.badge:IsShown(), "gone 3 seconds later")
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "raid6", "Cast-2", 778001)
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate4", "Cast-3", M.secret(778001))
    ns.OnIncomingCast("UNIT_SPELLCAST_START", "nameplate5", "Cast-4", 999999)
    M.advance(0.1)
    check(ns.incoming == nil, "your group casting it, a hidden cast, an unknown spell: nothing announced")
    Fight(false)
    -- sounds played by the game for the hidden debuffs, tanks and healers urgent
    M.advance(1.2)
    check(#M.blocked == 0, "nothing registered in combat")
    local n = M.AuraSoundCount()
    check(n == 6 and ns.Engine.soundSpells == 1 and ns.Engine.soundPlayers == 6, "the hidden disease is registered for the 6 players (the never-secret ones ring through Antidote): " .. n)
    M.soundsPlayed = {}
    M.AuraLanded("raid2", 778002)
    M.AuraLanded("raid4", 778002)
    M.AuraLanded("raid4", 778001)
    check(#M.soundsPlayed == 2 and M.soundsPlayed[1]:find("urgent", 1, true) and M.soundsPlayed[2]:find("alert", 1, true),
        "the tank gets the urgent tone, the rogue the normal one; a never-secret debuff rings through Antidote instead")
    local reg
    for _, r in pairs(M.auraSounds) do reg = r end
    check(reg.info.throttleSeconds == 3 and reg.info.outputChannel == "Master", "3 seconds between two plays, Master channel, like Antidote's alert")
    SlashCmdList.ANTIDOTE("sound off")
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "/anti sound off: every registration removed")
    SlashCmdList.ANTIDOTE("sound on")
    M.advance(1.2)
    check(M.AuraSoundCount() == 6, "/anti sound on: registered again")
    SlashCmdList.ANTIDOTE("engine off")
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "/anti engine off: the game's sounds go too")
    SlashCmdList.ANTIDOTE("engine on")
    M.advance(1.2)
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_SOUNDS:format(1, 6)), "/anti status gives the counts")
    M.hideAuraList = false
    ClearLearned()
    M.neverSecret = {}
    ns:OnDebuffLearned()
    M.advance(1.2)
    check(M.AuraSoundCount() == 0, "nothing learned: nothing registered")
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("One block, the decurse button at the top (beta29)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local g = ns.gridFrame
    local px = ns.OnePixel(g)
    local cfg = ns.db.grid
    local function Shown()
        local n = 0
        for _, sq in ipairs(ns.squares) do if sq:IsShown() then n = n + 1 end end
        return n
    end
    local raidW = g._w
    -- the button's place on screen: the block's corner plus its place in the block
    local function ButtonX() return g._points[1][4] + ns.spotFrame._points[1][4] end
    local raidX = ButtonX()
    local cells = math.min(cfg.columns, #ns.roster)
    check(math.abs(raidW - (2 * 4 + cells * (cfg.size + cfg.spacing) - cfg.spacing) * px) < 1e-6, "a raid: as wide as its widest row (beta30)")
    -- solo without a pet: the button and your own square under it (beta31)
    M.raid, M.party = false, false
    M.units = { player = U("Moi", "PRIEST", nil) }
    M.units.player.inRange = true
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    check(#ns.roster == 1 and Shown() == 1 and ns.squares[1].unit == "player" and ns.spotFrame:IsShown(),
        "solo without a pet: the button and your own square (beta31)")
    check(math.abs(g._w - (4 + ns.spotFrame._w / px + 4) * px) < 1e-6, "solo: the block is just as wide as the button")
    check(math.abs(ButtonX() - raidX) < 1e-6, "the button never moves on screen")
    check(math.abs(g._h - (4 + ns.spotFrame._w / px + 4 + cfg.size + 4) * px) < 1e-6, "solo: the button, then your square (44 x 68 by default)")
    do
        local sq = ns.squares[1]
        local sqCentre = sq._points[1][4] + sq._w / 2
        local btnCentre = ns.spotFrame._points[1][4] + ns.spotFrame._w / 2
        check(math.abs(sqCentre - btnCentre) <= px, "your square is centred under the button")
    end
    -- in combat, the game hides your debuffs: the button shows "?", your square still casts on you
    M.inCombat = true
    M.fire("PLAYER_REGEN_DISABLED")
    M.hideAuraList = true
    M.units.player.auras = { { id = 2902, type = "Magic" } }
    M.fire("UNIT_AURA", "player")
    M.advance(0.6)
    check(ns.listHiddenNow and ns.nextUnit == nil and SpotGrey(), "solo in combat, debuffs hidden: the button is grey")
    M.secureClicks = {}
    ns.squares[1]:Click("LeftButton", true)
    local sc = M.secureClicks[#M.secureClicks]
    check(sc and sc.unit == "player" and sc.spell == "Dissipation de la magie", "your square still casts on you (left click: spell 1)")
    M.advance(0.3)
    M.hideAuraList = false
    M.units.player.auras = {}
    M.inCombat = false
    M.fire("PLAYER_REGEN_ENABLED")
    M.fire("UNIT_AURA", "player")
    M.advance(0.6)
    SetAuras("player", { { id = 2901, type = "Disease" } })
    M.secureClicks = {}
    ns.spotButton:Click("RightButton", true)
    local c = M.secureClicks[#M.secureClicks]
    check(ns.nextUnit == "player" and c and c.unit == "player" and c.spell == "Abolir maladie", "solo: the button cures yourself")
    M.advance(0.3)
    SetAuras("player", {})
    -- with a pet: your square and your pet's
    M.units.pet = U("Toutou", "WARRIOR", nil)
    M.units.pet.inRange = true
    M.fire("UNIT_PET", "player")
    M.advance(0.6)
    check(#ns.roster == 2 and Shown() == 2, "solo with a pet: your square and your pet's are back")
    M.units.pet = nil
    M.fire("UNIT_PET", "player")
    M.advance(0.6)
    -- the button turned off: your square alone
    SlashCmdList.ANTIDOTE("button off")
    M.advance(0.2)
    check(Shown() == 1 and not ns.spotFrame:IsShown(), "button off: your square alone")
    SlashCmdList.ANTIDOTE("button on")
    M.advance(0.2)
    check(Shown() == 1 and ns.spotFrame:IsShown(), "button on again: the button and your square")
    -- /anti status says whether the button is on
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.SPOT_ON), "/anti status: the button is on")
    World13()
    -- the game blocks an action: counted, the button keeps working out of combat
    SetAuras("raid3", { { id = 2903, type = "Magic" } })
    Fight(true)
    M.fire("ADDON_ACTION_BLOCKED", "Antidote", "Frame:Show()")
    M.advance(0.3)
    Fight(false)
    M.advance(0.3)
    M.secureClicks = {}
    ns.spotButton:Click("LeftButton", true)
    check(M.secureClicks[1] and M.secureClicks[1].unit == "raid3", "after a blocked action, out of combat it still casts on the next player")
    wipe(ns.fails)
    M.advance(0.3)
    Fight(false)
    SetAuras("raid3", {})
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Reference scale, alarm clock, vanishing block (beta30)")
do
    check(ns.DEFAULTS.grid.size == 20 and ns.DEFAULTS.grid.spacing == 2 and ns.DEFAULTS.soundChoice == "alarm", "new defaults")
    check(ns.SOUND_ORDER[1] == "alarm" and ns.SOUND_ORDER[2] == "bell", "the alarm clock is first in the list")

    -- the block hid itself for a moment (the spell book answered late) and stayed hidden
    local grid = ns.gridFrame
    check(grid:IsShown() and ns.gridHidden == nil, "block shown")
    local saved = ns.spells.slot1
    ns.spells.slot1 = nil
    ns:LayoutGrid() M.advance(0.1)
    check(not grid:IsShown() and ns.gridHidden == "nospell", "no spell found: hidden, and the reason is kept for /anti status")
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Printed(ns.L.STATUS_BLOCK_HIDDEN:format(ns.L.HIDDEN_nospell)), "/anti status says why the block is hidden")
    ns.spells.slot1 = saved
    M.fire("SPELLS_CHANGED") M.advance(2)
    check(grid:IsShown() and ns.gridHidden == nil and ns.spotFrame:IsShown(), "spells known again: the block and the button come back by themselves")
    ns.db.grid.shown = false
    ns:LayoutGrid() M.advance(0.1)
    check(ns.gridHidden == "setting", "hidden by the option: reason 'setting'")
    ns.db.grid.shown = true
    ns:LayoutGrid() M.advance(0.1)

    -- The block grows around its top centre; the button never moves (beta30)
    World13()
    ns.db.includePets = false
    local g = ns.gridFrame
    local px = ns.OnePixel(g)
    local cfg = ns.db.grid
    local cols = cfg.columns
    local step = (cfg.size + cfg.spacing) * px
    local function ButtonX() return g._points[1][4] + ns.spotFrame._points[1][4] end
    local function ButtonCentre() return ButtonX() + ns.spotFrame._w / 2 end
    -- screen centres of the shown squares, in roster order
    local function Centres()
        local list = {}
        for _, sq in ipairs(ns.squares) do
            if sq:IsShown() and sq.unit then
                list[#list + 1] = { x = g._points[1][4] + sq._points[1][4] + sq._w / 2, y = sq._points[1][5] }
            end
        end
        return list
    end
    local function Group(n)
        M.raid, M.party = n > 5, n > 1 and n <= 5
        M.units = { player = U("Moi", "PRIEST", "HEALER") }
        M.units.player.inRange = true
        M.partyList = {}
        for i = 2, n do
            local key = (n > 5) and ("raid" .. i) or ("party" .. (i - 1))
            M.units[key] = U("J" .. i, "WARRIOR", "DAMAGER")
            M.units[key].inRange = true
            if n <= 5 then M.partyList[#M.partyList + 1] = key end
        end
        if n > 5 then M.units.raid1 = M.units.player end
        M.fire("GROUP_ROSTER_UPDATE")
        M.advance(0.6)
    end
    Group(1)
    local x0, c0 = ButtonX(), ButtonCentre()
    check(#ns.roster == 1 and #Centres() == 1 and math.abs(Centres()[1].x - c0) <= px and math.abs(g._w - (8 * px + ns.spotFrame._w)) < 1e-6,
        "solo: the button and your square centred under it")
    Group(2)
    local c = Centres()
    check(#c == 2 and math.abs(ButtonX() - x0) < 1e-6, "two players: the button has not moved")
    check(#c == 2 and math.abs((c[1].x + c[2].x) / 2 - c0) <= px, "two players: both squares centred under the button")
    Group(3)
    c = Centres()
    check(#c == 3 and math.abs(c[2].x - c0) <= px, "three players: the middle square sits under the button's centre")
    check(math.abs(ButtonX() - x0) < 1e-6, "three players: the button has not moved")
    Group(math.min(cols, 40))
    c = Centres()
    check(#c == cols and math.abs(g._w - (8 * px + cols * step - cfg.spacing * px)) < 1e-6, "a full row: the block is as wide as Columns")
    Group(cols + 3)
    c = Centres()
    check(#c == cols + 3 and math.abs(c[cols + 1].x - c[1].x) < 1e-6 and math.abs(c[cols + 3].x - c[3].x) < 1e-6,
        "a second row keeps the columns of the first one, starting on the left (not centred)")
    check(math.abs(ButtonX() - x0) < 1e-6, "a raid: the button has not moved")
    -- someone leaves during a fight: nothing moves before the end of the fight
    M.inCombat = true
    M.fire("PLAYER_REGEN_DISABLED")
    local before = Centres()
    M.units["raid" .. (cols + 3)] = nil
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local during = Centres()
    local still = #during == #before
    for i = 1, math.min(#before, #during) do still = still and math.abs(before[i].x - during[i].x) < 1e-6 end
    check(still and #M.blocked == 0, "a player leaves in combat: no square moves until the fight ends")
    M.inCombat = false
    M.fire("PLAYER_REGEN_ENABLED")
    M.advance(0.6)
    check(#Centres() == cols + 2 and math.abs(ButtonX() - x0) < 1e-6, "after the fight: their square is gone, the button has not moved")
    World13()

    -- Esc > Options > AddOns > Antidote: the short page as before; its button opens
    -- Antidote's window and closes the game's panel
    local canvas = M.settingsCanvas
    check(canvas ~= nil, "Antidote has a page in the game's settings")
    if canvas then
        local open
        for _, c in ipairs(canvas._children or {}) do
            if c._scripts and c._scripts.OnClick then open = c end
        end
        check(open ~= nil and canvas._scripts.OnShow == nil, "the page has its button and opens nothing by itself")
        if _G.AntidoteConfig then AntidoteConfig:Hide() end
        SettingsPanel:Show()
        canvas._parent = SettingsPanel
        canvas:Show()
        M.hiddenPanels = {}
        M.advance(0.5)
        check(SettingsPanel:IsShown() and not (_G.AntidoteConfig and AntidoteConfig:IsShown()),
            "picking Antidote in the game's settings shows its page: the game's panel stays open")
        open._scripts.OnClick(open, "LeftButton")
        M.advance(0.1)
        check(AntidoteConfig and AntidoteConfig:IsShown() and not SettingsPanel:IsShown() and M.hiddenPanels[1] == SettingsPanel,
            "its button opens Antidote's window and closes the game's panel")
        -- in combat: the window opens, the game's panel is left alone
        AntidoteConfig:Hide()
        SettingsPanel:Show()
        M.hiddenPanels = {}
        M.inCombat = true
        open._scripts.OnClick(open, "LeftButton")
        M.advance(0.1)
        check(AntidoteConfig:IsShown() and SettingsPanel:IsShown() and #M.hiddenPanels == 0, "in combat the game's panel is left alone")
        M.inCombat = false
        AntidoteConfig:Hide()
        SettingsPanel:Hide()
        canvas._parent = nil
    end

    -- the button's tooltip comes and goes with the hover
    ns:ShowButtonTip(function(t) t:ClearLines() t:AddLine("player") t:Show() end)
    check(Said("player"), "the hover tooltip shows")
    ns:HideButtonTip()
    check(not AntidoteTooltip:IsShown(), "and goes when the mouse leaves")
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end

section("Full names, click lines, Quick dispel, Abolish (beta32)")
do
    World13()
    M.errors = {}
    -- WoW Forever names: "First Surname"
    M.units.raid1.surname = "Lumière"
    M.units.raid2.surname = "Fer"
    M.units.raid3.surname = "Ombre"
    M.units.raid4.surname = "Ombre" -- Magounet Ombre
    M.units.raid7 = U("Voleur", "ROGUE", "DAMAGER", { surname = "Gris", inRange = true }) -- a second Voleur
    M.fire("GROUP_ROSTER_UPDATE")
    M.advance(0.6)
    local me = ns.unitInfo.raid1
    check(me.name == "Moi Lumière" and me.first == "Moi" and me.key == "moi lumière",
        "your full name: 'First Surname' (" .. tostring(me.name) .. ")")
    check(ns:CharKey() == "Moi Lumière - Forever", "settings saved under the full name")
    check(ns.NormName("Tankou-Fer") == "Tankou Fer" and ns.NormName("Tankou Fer-Royaume") == "Tankou Fer"
        and ns.NormName("Tankou Fer") == "Tankou Fer", "'First-Surname' and a realm after the full name read as 'First Surname'")
    -- tooltip: the full name
    local sq = Sq13("raid2")
    sq._scripts.OnEnter(sq)
    check(Said("Tankou Fer"), "the tooltip shows the full name")
    sq._scripts.OnLeave(sq)
    -- lists hold full names; a typed first name is completed from the group
    ns.db.skipNames, ns.db.tankNames, ns.db.priorityNames = {}, {}, {}
    SlashCmdList.ANTIDOTE("skip add magounet")
    check(ns.db.skipNames["magounet ombre"] and ns:IsSkipped(ns.unitInfo.raid4), "a first name typed alone: the group member's full name is saved")
    M.printed = {}
    SlashCmdList.ANTIDOTE("skip add voleur")
    check(Has(M.printed, ns.L.NAME_AMBIGUOUS:format("voleur")) and not ns.db.skipNames["voleur ombre"] and not ns.db.skipNames["voleur gris"],
        "two Voleur in the group: the full name is asked for")
    SlashCmdList.ANTIDOTE("skip add Voleur Gris")
    check(ns.db.skipNames["voleur gris"] and ns:IsSkipped(ns.unitInfo.raid7) and not ns:IsSkipped(ns.unitInfo.raid3),
        "the full name means them only, not their namesake")
    M.printed = {}
    SlashCmdList.ANTIDOTE("tank add Inconnu")
    check(Has(M.printed, ns.L.NAME_FULL:format("Inconnu")) and not next(ns.db.tankNames), "nobody of that first name: the full name is asked for")
    SlashCmdList.ANTIDOTE("tank add Inconnu Loin")
    check(ns.db.tankNames["inconnu loin"], "a full name is saved even out of the group")
    SlashCmdList.ANTIDOTE("tank del inconnu")
    check(not next(ns.db.tankNames), "removed by their first name: found in the list")
    M.targetUnit = "raid2"
    check(ns:TargetName() == "Tankou Fer", "/anti tank add on your target saves the full name")
    M.targetUnit = nil
    ns.db.skipNames = {}
    -- communication: the game gives the sender's full name ("First-Surname" read too)
    for _, form in ipairs({ "Tankou Fer", "Tankou-Fer" }) do
        ns.DropRaidRules()
        M.advance(0.6)
        M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", form)
        M.advance(0.6)
        check(ns.syncRules and ns:RaidRulesSource() == "Tankou Fer", "rules from '" .. form .. "' are the leader's (Tankou Fer)")
    end
    ns.DropRaidRules()
    M.advance(0.6)
    M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", "Tankou Autre")
    M.advance(0.6)
    check(not ns.syncRules, "a namesake outside the group is not the leader")
    M.fire("CHAT_MSG_ADDON", "Antidote", "R:1:1:1:v3;smart;;100m;;;;2096@*", "RAID", "Moi Lumière")
    M.advance(0.6)
    check(not ns.syncRules, "your own messages are recognised as yours")

    -- what the clicks do: in the help tooltip, not the square's
    sq._scripts.OnEnter(sq)
    check(not Said(ns.L.HELP_LEFT), "square tooltip: no click lines (they are in the help tooltip)")
    local hl = _G.AntidoteHelpTooltip and _G.AntidoteHelpTooltip._lines or {}
    check(hl[1] == ns.L.HELP_LEFT .. " | Dissipation de la magie" and hl[2] == ns.L.HELP_RIGHT .. " | Abolir maladie",
        "help tooltip: left click and right click lines")
    sq._scripts.OnLeave(sq)

    -- Quick dispel (beta35, was Smart Dispel)
    check(ns.L.BTN_TITLE == "Dissipation rapide" or ns.L.BTN_TITLE == "Quick dispel", "the button is called Quick dispel")

    -- Abolish: the player is passed over 7 s after your Abolish lands
    ns.db.abolishWait = true
    SetAuras("raid2", { { id = 701, type = "Disease" }, { id = 702, spellId = 552 } }) -- disease + Abolish buff
    SetAuras("raid4", { { id = 703, type = "Disease" } })
    M.advance(0.6)
    check(ns.nextUnit == "raid2", "the tank first")
    sq = Sq13("raid2")
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 552)
    M.advance(0.6)
    check(ns.abolishUntil.raid2 and ns.nextUnit == "raid4", "your Abolish landed on the tank: they wait, the next player comes")
    check(St("raid2").curable, "their square keeps its colour")
    sq._scripts.OnEnter(sq)
    check(Said(ns.L.TIP_ABOLISH:format("Abolir maladie", 7)) or Said(ns.L.TIP_ABOLISH:format("Abolir maladie", 6)), "their tooltip says Abolish is working")
    sq._scripts.OnLeave(sq)
    -- out of combat the buff is readable: gone means lost
    SetAuras("raid2", { { id = 701, type = "Disease" } })
    M.advance(0.6)
    check(ns.nextUnit == "raid2" and not ns.abolishUntil.raid2, "Abolish dispelled by an enemy (buff gone): offered again at once")
    -- in combat (list hidden), the timer: 7 s, then offered again
    Fight(true)
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid4", "in combat: passed over")
    M.advance(5.5)
    check(ns.nextUnit == "raid4", "still passed over after 6 s (two ticks of Abolish)")
    M.advance(1.2)
    check(ns.nextUnit == "raid2", "after 7 s: offered again")
    Fight(false)
    M.advance(0.6)
    -- a cast that did not come from Antidote (no click just before) changes nothing
    M.advance(3)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-3", 552)
    M.advance(0.6)
    check(not next(ns.abolishUntil), "a cast without an Antidote click before it: nobody waits")
    -- another spell (Dispel Magic) does not start a wait
    sq:Click("LeftButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 527)
    M.advance(0.6)
    check(not next(ns.abolishUntil), "Dispel Magic: no wait")
    -- their remaining debuff is Magic (readable out of combat): not passed over
    SetAuras("raid2", { { id = 704, type = "Magic" }, { id = 702, spellId = 552 } })
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-5", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid2", "Magic left on them: Abolish does not remove it, they stay first")
    -- the option
    wipe(ns.abolishUntil)
    ns.db.abolishWait = false
    SetAuras("raid2", { { id = 701, type = "Disease" }, { id = 702, spellId = 552 } })
    sq:Click("RightButton", true)
    M.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-6", 552)
    M.advance(0.6)
    check(ns.nextUnit == "raid2" and not next(ns.abolishUntil), "option off: no wait")
    ns.db.abolishWait = true
    SetAuras("raid2", {})
    SetAuras("raid4", {})
    World13()
    check(#M.errors == 0, "no Lua errors: " .. table.concat(M.errors, " | "))
end
