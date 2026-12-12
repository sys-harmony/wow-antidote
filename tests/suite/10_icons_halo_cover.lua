-- Antidote tests - Debuff icons, the golden halo, covered groups.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local M, ns, check, section, U, World13, SetAuras, St, Sq13, Fight, Has, TipLines = T.M, T.ns, T.check, T.section, T.U, T.World13, T.SetAuras, T.St, T.Sq13, T.Fight, T.Has, T.TipLines

section("Debuff icon in squares, the game's tooltip in combat (beta37)")
do
    World13()
    M.errors, M.blocked = {}, {}
    ns.fails = {}
    local sq = Sq13("raid4")
    local burn = { id = 3701, type = "Magic", spellId = 5555, name = "Brûlure de mana", icon = 136170 }
    -- 1) off by default: the square looks as before
    check(ns.db.grid.debuffIcon == false, "the icon option is off by default")
    SetAuras("raid4", { burn })
    check(sq.fill._shown and not sq.icon._shown, "off: a lit square shows its colour only")
    local c = sq.engineC
    check(c and c._slots[1].button._iconTex == nil, "off: the game's buttons get no icon")
    -- 2) on: Antidote draws the icon out of combat, the colour stays as a frame
    SlashCmdList.ANTIDOTE("icons on")
    check(ns.db.grid.debuffIcon == true, "/anti icons on")
    check(sq.fill._shown and sq.icon._shown and sq.icon._texture == 136170, "out of combat: the debuff's own icon in the square")
    local inset = sq.iconInset or 0
    local ip, fp = sq.icon._points[1], sq.fill._points[1]
    check(inset > 0 and ip and fp and ip[4] > fp[4] and ip[5] < fp[5], "the icon sits inside the colour, which stays as a frame")
    -- the containers are rebuilt with the icon (out of combat only)
    c = sq.engineC
    local b1 = c and c._slots[1].button
    check(#M.blocked == 0 and b1 and b1._iconTex ~= nil, "the game's buttons are rebuilt with an icon texture, out of combat")
    local ep = b1 and b1._iconTex._points[1]
    check(ep and math.abs(ep[4] - inset) < 1e-9 and math.abs(ep[5] + inset) < 1e-9, "the game's icon uses the same inset as Antidote's")
    check(b1._dtText and (b1._dtText.fs._layer == "OVERLAY") and (b1._iconTex._layer == "ARTWORK"), "the 1/2 hint stays above the icon")
    -- 3) in combat, auras secret: the game draws the icon, Antidote's stays off
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    SetAuras("raid4", { burn })
    M.advance(0.6)
    local shown = M.EngineVisible(sq.engineC)
    check(sq.engine._shown and shown and shown._iconTex and shown._iconTex._engineIcon == 136170 and shown._iconTex._shown,
        "in combat the game draws the debuff's icon on its colour")
    check(not sq.icon._shown and not sq.fill._shown, "Antidote's own icon stays off (it cannot see)")
    -- a debuff the game never hides: Antidote paints it, icon included
    local seen = { id = 3702, type = "Disease", spellId = 3702002, name = "Peste", icon = 136127 }
    M.neverSecret[seen.spellId] = true
    Fight(false)
    SetAuras("raid3", { seen }) -- learned out of combat
    ns:RebuildWatch() -- done before the next full scan out of combat
    Fight(true)
    SetAuras("raid3", { seen })
    M.advance(0.6)
    local sq3 = Sq13("raid3")
    check(St("raid3").watched and sq3.fill._shown and sq3.icon._shown and sq3.icon._texture == 136127,
        "a debuff seen before the fight: Antidote's own icon, in combat too")
    -- 4) switched off in combat: nothing touched, applied after the fight
    M.blocked = {}
    SlashCmdList.ANTIDOTE("icons off")
    check(#M.blocked == 0 and not sq3.icon._shown, "off in combat: Antidote's icons go at once, no container touched")
    check(sq.engineC._slots[1].button._iconTex ~= nil, "the game's icons stay until the end of the fight")
    Fight(false)
    M.advance(0.3)
    check(#M.blocked == 0 and sq.engineC._slots[1].button._iconTex == nil, "after the fight the containers lose their icon")
    M.aurasSecret, M.dropSecretAuras = nil, nil
    SetAuras("raid3", {})
    -- 5) a client without AuraButton:SetIcon: colours as before, the failure counted
    M.noSetIcon = true
    ns.Engine:ResetProbe()
    for _, q in ipairs(ns.squares) do q.engineCache = {} end -- no container built earlier with an icon
    ns.db.grid.debuffIcon = true
    ns:UpdateGridVisuals(true)
    M.advance(0.3)
    check(#M.errors == 0 and (ns.fails["AuraButton:SetIcon"] or 0) > 0 and sq.engineC and sq.engineC._slots[1].button._dtTex,
        "no SetIcon: no error, the game's colours stay, the failure is counted for /anti status")
    M.noSetIcon = nil
    ns.db.grid.debuffIcon = false
    ns:UpdateGridVisuals(true)
    M.advance(0.3)
    -- 6) the options window has the checkbox, and the Display tab still fits
    ns:ToggleConfig(true)
    local found
    for _, page in ipairs(ns.configWidgets.pages) do
        for _, child in ipairs(page._children or {}) do
            if child.label and child.label._text == ns.L.CFG_ICONS then found = child end
        end
    end
    check(found ~= nil, "a checkbox in the options window")
    if found then
        found:SetChecked(true)
        found._scripts.OnClick(found)
        check(ns.db.grid.debuffIcon == true, "the checkbox switches the option on")
        found:SetChecked(false)
        found._scripts.OnClick(found)
        check(ns.db.grid.debuffIcon == false, "and off")
    end
    ns:ToggleConfig(false)

    -- 7) the game's tooltip beside Antidote's, while the game hides the list
    local g = ns.gridFrame
    g._left, g._top, g._w = 100, 300, 200
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    SetAuras("raid4", { burn })
    M.advance(0.6)
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    local gt = _G.AntidoteGameTooltip
    check(AntidoteTooltip:IsShown() and Has(AntidoteTooltip._lines, ns.L.TIP_HIDDEN_LIST), "Antidote's tooltip: debuffs hidden by the game")
    check(gt and gt:IsShown() and gt._gameDebuff and gt._gameDebuff.unit == "raid4" and gt._gameDebuff.index == 1
        and gt._gameDebuff.filter == "HARMFUL|RAID", "beside it, the game's tooltip for their first debuff you can remove (your filter)")
    check(gt and Has(gt._lines, "game:Brûlure de mana"), "(mock) the game writes the debuff itself")
    local p = gt and gt._points[1]
    check(p and p[1] == "BOTTOMLEFT" and p[2] == AntidoteTooltip and p[3] == "BOTTOMRIGHT", "on the right of Antidote's tooltip, level with it")
    check(gt and gt._mouse == false, "it never takes the mouse")
    -- an idle player: nothing at index 1, no empty box
    local sq5 = Sq13("raid5")
    sq._scripts.OnLeave(sq)
    check(not gt:IsShown(), "hidden when the mouse leaves")
    M.mouseOver = sq5
    sq5._scripts.OnEnter(sq5)
    check(AntidoteTooltip:IsShown() and not gt:IsShown(), "a player with nothing you can remove: no empty box")
    sq5._scripts.OnLeave(sq5)
    -- a click hides both
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    sq._scripts.OnMouseDown(sq)
    check(not AntidoteTooltip:IsShown() and not gt:IsShown(), "a click hides both")
    sq._scripts.OnLeave(sq)
    -- filter all: the same filter as the squares
    ns.db.filterMode = "all"
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    check(gt._gameDebuff.filter == "HARMFUL|DISPELLABLE", "with /anti filter all, the same filter as the squares")
    sq._scripts.OnLeave(sq)
    ns.db.filterMode = "mine"
    -- the Quick dispel button's tooltip never shows it
    sq._scripts.OnEnter(sq)
    ns:ShowButtonTip(function(t) t:ClearLines() t:AddLine("x") end)
    check(not gt:IsShown(), "the Quick dispel button's tooltip hides it")
    ns:HideButtonTip()
    sq._scripts.OnLeave(sq)
    -- a client without SetUnitDebuff: no error, no box, counted
    M.noSetUnitDebuff = true
    sq._scripts.OnEnter(sq)
    check(#M.errors == 0 and not gt:IsShown() and (ns.fails["GameTooltip:SetUnitDebuff"] or 0) > 0, "no SetUnitDebuff: no error, no box, the failure counted")
    sq._scripts.OnLeave(sq)
    M.noSetUnitDebuff = nil
    -- /anti engine off turns it off with the game's colours
    SlashCmdList.ANTIDOTE("engine off")
    M.mouseOver = sq
    sq._scripts.OnEnter(sq)
    check(AntidoteTooltip:IsShown() and not gt:IsShown(), "/anti engine off: no game tooltip either")
    sq._scripts.OnLeave(sq)
    SlashCmdList.ANTIDOTE("engine on")
    sq._scripts.OnEnter(sq)
    check(gt:IsShown(), "/anti engine on: back")
    sq._scripts.OnLeave(sq)
    -- the icon is read once per debuff in combat (game that shows the list), only with the option
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = nil, nil
    Fight(true)
    SetAuras("raid4", { burn })
    M.auraReads = 0
    for _ = 1, 5 do ns:ScanAll() end
    check(M.auraReads == 0, "in combat, option off: the aura is never read for an icon (" .. M.auraReads .. ")")
    ns.db.grid.debuffIcon = true
    M.auraReads = 0
    for _ = 1, 5 do ns:ScanAll() end
    check(M.auraReads == 0 and St("raid4").auraIcon == 136170, "option on: the icon read out of combat is reused, not read again (" .. M.auraReads .. ")")
    -- a new debuff in combat (readable here): the icon adds one read, not one per scan
    M.neverSecret[5556], M.neverSecret[5557] = true, true
    local function ReadsFor(aura)
        M.auraReads = 0
        SetAuras("raid4", { aura })
        for _ = 1, 5 do ns:ScanAll() end
        return M.auraReads
    end
    ns.db.grid.debuffIcon = false
    local off = ReadsFor({ id = 3703, type = "Magic", spellId = 5556, name = "Autre", icon = 136171 })
    ns.db.grid.debuffIcon = true
    local on = ReadsFor({ id = 3704, type = "Magic", spellId = 5557, name = "Encore", icon = 136172 })
    check(on - off == 1 and St("raid4").auraIcon == 136172, "a new debuff in combat: its icon is read once, then reused (" .. off .. " reads without the option, " .. on .. " with it)")
    M.neverSecret[5556], M.neverSecret[5557] = nil, nil
    ns.db.grid.debuffIcon = false
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = true, true
    Fight(true)
    -- out of combat: Antidote names the debuffs itself, no second box
    Fight(false)
    M.aurasSecret, M.dropSecretAuras = nil, nil
    SetAuras("raid4", { burn })
    sq._scripts.OnEnter(sq)
    check(Has(AntidoteTooltip._lines, "Brûlure de mana") and not gt:IsShown(), "out of combat: Antidote's own lines, no second box")
    sq._scripts.OnLeave(sq)
    M.mouseOver = nil
    SetAuras("raid4", {})
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("One golden halo: on the Quick dispel button while it can be used (beta37)")
do
    World13()
    M.errors, M.blocked = {}, {}
    local ov, sq = ns.spotOverlay, Sq13("raid4")
    local function Glow(q) return q.glow._shown, q.glowThin end
    SetAuras("raid4", { { id = 3801, type = "Magic" } })
    check(ns.nextUnit == "raid4" and ns:SpotUsable(), "out of combat with someone to cure: the button can be used")
    local vc = ov.glow._vc or {}
    check(ov.glow._shown and vc[1] == 1 and math.abs(vc[2] - 0.82) < 1e-6 and math.abs(vc[3] - 0.1) < 1e-6,
        "the button has the golden halo")
    local e = ov.edge._vc or {}
    check(e[3] == 1 and e[1] < 0.5, "its frame keeps the debuff's colour (blue: magic)")
    local on, thin = Glow(sq)
    local p = sq.glow._points[1]
    check(on and thin == true and p and math.abs(p[4] + sq.glowFrame) < 1e-9 and sq.glowFrame < sq.glowHalo,
        "the next square keeps a thin golden frame, not the halo")
    for _, u in ipairs({ "raid1", "raid2", "raid3", "raid5" }) do
        check(not Sq13(u).glow._shown, "no gold on " .. u)
    end
    -- in combat the button is grey: the full halo goes back to the square
    Fight(true)
    M.advance(0.3)
    on, thin = Glow(sq)
    p = sq.glow._points[1]
    check(not ov.glow._shown and not ns:SpotUsable(), "in combat the button is grey, no halo")
    check(on and thin == false and p and math.abs(p[4] + sq.glowHalo) < 1e-9, "the next square has the full golden halo again")
    Fight(false)
    M.advance(0.3)
    on, thin = Glow(sq)
    check(ov.glow._shown and on and thin == true, "after the fight: halo on the button, thin frame on the square")
    -- button turned off: the square keeps the full halo
    SlashCmdList.ANTIDOTE("button off")
    M.advance(0.3)
    on, thin = Glow(sq)
    check(not ns:SpotUsable() and on and thin == false, "/anti button off: the full halo on the next square")
    SlashCmdList.ANTIDOTE("button on")
    M.advance(0.3)
    on, thin = Glow(sq)
    check(ns:SpotUsable() and on and thin == true, "/anti button on: back on the button")
    -- nothing to cure: no gold anywhere
    SetAuras("raid4", {})
    check(not ov.glow._shown and not sq.glow._shown, "nothing to cure: no gold anywhere")
    -- mind control: never gold
    M.units.raid3.charmed, M.units.raid3.hostile = true, true
    SetAuras("raid3", { { id = 3802, type = "Magic" } })
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(ns.nextUnit ~= "raid3" and not Sq13("raid3").glow._shown and not ov.glow._shown, "a mind-controlled player: no golden halo, no frame, button not lit")
    M.units.raid3.charmed, M.units.raid3.hostile = nil, nil
    SetAuras("raid3", {})
    M.fire("UNIT_FLAGS", "raid3")
    M.advance(0.3)
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end

section("Covered groups: groups another dispeller covers are dimmed, not yours (beta38)")
do
    World13()
    M.errors, M.blocked = {}, {}
    M.printed = {}
    -- 12 players in 6 groups: a paladin covers group 2 for everything a priest cures,
    -- a shaman group 3 for disease only, a warlock does not count (group 4), another
    -- priest covers group 5 (with a paladin), a druid cures nothing of yours (group 6)
    M.units = {
        raid1 = U("Moi", "PRIEST", "HEALER", { group = 1 }),
        raid2 = U("Tankou", "WARRIOR", "TANK", { group = 1, mt = true, leader = true }),
        raid3 = U("Uther", "PALADIN", "HEALER", { group = 2 }),
        raid4 = U("Magounet", "MAGE", "DAMAGER", { group = 2 }),
        raid5 = U("Thrall", "SHAMAN", "HEALER", { group = 3 }),
        raid6 = U("Voleur", "ROGUE", "DAMAGER", { group = 3 }),
        raid7 = U("Démo", "WARLOCK", "DAMAGER", { group = 4 }),
        raid8 = U("Chasseur", "HUNTER", "DAMAGER", { group = 4 }),
        raid9 = U("Brume", "PRIEST", "HEALER", { group = 5 }),
        raid10 = U("Lumière", "PALADIN", "DAMAGER", { group = 5 }),
        raid11 = U("Druidette", "DRUID", "HEALER", { group = 6 }),
        raid12 = U("Gardien", "WARRIOR", "TANK", { group = 6 }),
    }
    for _, u in pairs(M.units) do u.inRange = true end
    M.units.player = M.units.raid1
    ns.db.includePets = false
    M.fire("GROUP_ROSTER_UPDATE")
    local function Tick(sec) for _ = 1, math.ceil(sec / 0.5) do M.advance(0.5) end end
    local function Info(u) return ns.unitInfo[u] end
    local function Shown() local n = 0 for _, sq in ipairs(ns.squares) do if sq:IsShown() then n = n + 1 end end return n end
    local idle = ns.IdleAlpha()
    local function Dim(u) local sq = Sq13(u) return sq and math.abs(sq._alpha - idle * 0.4) < 1e-6 end
    local function Normal(u) local sq = Sq13(u) return sq and math.abs(sq._alpha - idle) < 1e-6 end
    Tick(1)
    -- 1) off by default: nothing changes
    check(ns.db.cover == false and not ns:CoverActive() and Normal("raid4") and Normal("raid10"), "off by default: every square as usual")
    -- 2) on: covering waits 1 s without change
    SlashCmdList.ANTIDOTE("cover on")
    check(Has(M.printed, ns.L.COVER_ON), "/anti cover on says it")
    M.advance(0.5)
    check(ns:CoverActive() and Normal("raid4"), "not at once: a group is covered after 1 s without change")
    Tick(1.5)
    check(ns:FullyCovered(Info("raid4")) and ns:FullyCovered(Info("raid4")).name == "Uther", "group 2: the paladin covers magic and disease")
    check(Shown() == 12 and Dim("raid3") and Dim("raid4"), "its squares stay, dimmed (no square ever moves)")
    check(ns:CoverOf(Info("raid6"), "Disease") and not ns:CoverOf(Info("raid6"), "Magic") and Normal("raid6"),
        "group 3: the shaman covers disease only; magic stays yours, so not dimmed")
    check(not ns:FullyCovered(Info("raid8")) and Normal("raid8"), "group 4: a warlock covers nothing (their felhunter may not be out)")
    check(ns:FullyCovered(Info("raid10")) and ns:FullyCovered(Info("raid10")).name == "Brume" and Dim("raid10"),
        "group 5: another priest covers their group, like any dispeller")
    check(not ns:CoverOf(Info("raid12"), "Magic") and Normal("raid12"), "group 6: a druid cures nothing of yours")
    check(not ns:FullyCovered(Info("raid2")) and Normal("raid1") and Normal("raid2"), "your own group stays yours")
    -- 3) per type, out of combat, with the safety net
    local plague = { id = 3901, type = "Disease", spellId = 3901001, name = "Peste" }
    SetAuras("raid6", { plague })
    local s6 = St("raid6")
    check(s6.curable and s6.coveredBy and s6.coveredBy.name == "Thrall" and ns.nextUnit ~= "raid6" and not Sq13("raid6").fill._shown,
        "a disease in group 3: left to the shaman, not lit, not yours (no halo, button, key)")
    check(Has(TipLines("raid6"), ns.L.TIP_COVERED_LIST:format("Thrall", 3, "Peste")), "the tooltip says who takes it")
    check(ns.curableCount == 0, "not counted as yours in /anti status")
    Tick(3.5)
    check(St("raid6").curable and not St("raid6").coveredBy and ns.nextUnit == "raid6" and Sq13("raid6").fill._shown,
        "still there 3 s later: yours again (safety net), lit, the halo on them")
    SetAuras("raid6", { { id = 3902, type = "Magic", spellId = 3902001, name = "Brûlure" } })
    check(not St("raid6").coveredBy and ns.nextUnit == "raid6", "a magic debuff in group 3: yours at once")
    SetAuras("raid6", {})
    -- crowd control: 1.5 s
    SetAuras("raid4", { { id = 3903, type = "Magic", cc = true, spellId = 3903001, name = "Métamorphose" } })
    check(St("raid4").coveredBy and ns.nextUnit ~= "raid4" and Dim("raid4"), "a polymorph in group 2: the paladin's, still dimmed")
    Tick(2)
    check(not St("raid4").coveredBy and ns.nextUnit == "raid4" and Sq13("raid4")._alpha == 1, "crowd control still there 1.5 s later: yours, lit at full strength")
    SetAuras("raid4", {})
    Tick(1)
    check(Dim("raid4"), "cured: dimmed again")
    -- 4) the paladin dies: group 2 is yours at once; revived: theirs again 10 s later
    M.units.raid3.dead = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and Normal("raid4"), "the paladin dies: group 2 is yours at once")
    M.units.raid3.dead = false
    Tick(5)
    check(not ns:FullyCovered(Info("raid4")), "revived: still yours 5 s later")
    Tick(7)
    check(ns:FullyCovered(Info("raid4")) and Dim("raid4"), "10 s after their resurrection, their group is theirs again")
    -- 5) group 5: the priest dies, the paladin there still covers it; both gone: yours
    M.units.raid9.dead = true
    Tick(0.5)
    check(ns:FullyCovered(Info("raid10")) and Dim("raid10"), "the other priest dead: the paladin of group 5 still covers it")
    M.units.raid10.dead = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid10")) and not ns:FullyCovered(Info("raid9")), "both dispellers of group 5 dead: yours at once")
    M.units.raid9.dead, M.units.raid10.dead = false, false
    Tick(12)
    check(ns:FullyCovered(Info("raid10")), "both back: covered again after 10 s")
    -- 6) moves: uncovered at once, covered after 1 s without change
    M.units.raid3.group = 4
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and not ns:FullyCovered(Info("raid8")), "the paladin moved: group 2 yours at once, group 4 not covered yet")
    Tick(1.5)
    check(ns:FullyCovered(Info("raid8")) and Dim("raid8"), "then group 4, where they are now")
    M.units.raid3.group = 2
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    -- 7) what the game hides counts as not covered
    M.units.raid3.group = M.secret(2)
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")) and (ns.coverUnknown or 0) >= 1, "their group hidden by the game: group 2 not covered")
    M.units.raid3.group = 2
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    M.units.raid3.dead = M.secret(false)
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "their death state hidden: not covered")
    M.units.raid3.dead = false
    Tick(2)
    M.units.raid3.offline = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "disconnected: not covered")
    M.units.raid3.offline = nil
    M.units.raid3.hostile = true
    Tick(0.5)
    check(not ns:FullyCovered(Info("raid4")), "mind-controlled: not covered")
    M.units.raid3.hostile = nil
    Tick(2)
    check(ns:FullyCovered(Info("raid4")) and Dim("raid4"), "all back: covered again")
    -- 8) in combat: a death lights the group again at once, nothing protected touched
    Fight(true)
    M.units.raid3.dead = true
    Tick(1)
    check(Normal("raid4") and #M.blocked == 0, "in combat the paladin dies: their group lights up again at once")
    Fight(false)
    M.units.raid3.dead = false
    Tick(12)
    check(Dim("raid4"), "revived: dimmed again 10 s later")
    -- 9) game sounds: only for what is yours before the fight
    ns.learned[3910001] = { t = "Disease", n = "Fièvre", at = 1, s = 1 }
    ns.learned[3910002] = { t = "Magic", n = "Flétrissure", at = 1, s = 1 }
    ns:BuildKnown()
    ns.Engine:SoundsChanged(0.1)
    Tick(1)
    local regs = {}
    for _, r in pairs(M.auraSounds) do regs[r.info.unitToken .. ":" .. r.info.spellID] = true end
    check(not regs["raid4:3910001"] and not regs["raid4:3910002"] and not regs["raid6:3910001"] and regs["raid6:3910002"]
        and regs["raid8:3910001"] and regs["raid2:3910002"] and not regs["raid10:3910002"], "the game's sounds skip what another dispeller covers")
    -- 10) sharing between priests splits the same way, covered or not
    ns.db.share = true
    SetAuras("raid10", { { id = 3920, type = "Magic", spellId = 3920001 } })
    SetAuras("raid8", { { id = 3921, type = "Magic", spellId = 3921001 } })
    SetAuras("raid12", { { id = 3922, type = "Magic", spellId = 3922001 } })
    Tick(1)
    local function Owners()
        local t = {}
        for u, d in pairs(ns.share.owner or {}) do t[u] = d.unit end
        return t
    end
    local on = Owners()
    check(ns.nextUnit ~= "raid10" and St("raid10").coveredBy, "with the option, you never pick a player Brume covers")
    SlashCmdList.ANTIDOTE("cover off")
    Tick(1)
    local off = Owners()
    local same = true
    for u, d in pairs(off) do if on[u] ~= d then same = false end end
    for u, d in pairs(on) do if off[u] ~= d then same = false end end
    check(same and next(on) ~= nil, "the split between priests is the same with the option on or off (every screen of your class agrees)")
    SlashCmdList.ANTIDOTE("cover on")
    ns.db.share = false
    for _, u in ipairs({ "raid10", "raid8", "raid12" }) do SetAuras(u, {}) end
    Tick(2)
    -- 11) the raid leader's rules carry it; members before beta38 still get rules without it
    local enc = ns.EncodeRules()
    check(enc:match(";[01][01][01][am]c;"), "master rules carry it")
    local data = ns.DecodeRules(enc)
    check(data and data.cover == true, "and a member reads it back")
    ns.db.cover = false
    enc = ns.EncodeRules()
    check(enc:match(";[01][01][01][am];") and ns.DecodeRules(enc).cover == false, "off: the same four flags as before beta38")
    ns.db.cover = true
    Tick(2)
    -- 12) status, options window
    M.printed = {}
    SlashCmdList.ANTIDOTE("status")
    check(Has(M.printed, ns.L.STATUS_COVER:format(ns.L.STATUS_COVER_GROUP:format(2, "Uther") .. ", "
        .. ns.L.STATUS_COVER_GROUP:format(3, "Thrall: " .. ns.L.TYPE_Disease) .. ", " .. ns.L.STATUS_COVER_GROUP:format(5, "Brume"))),
        "/anti status lists the covered groups (and the types when only some are)")
    check(not Has(M.printed, "Druidette"), "not a group covered only for types you do not cure")
    ns:ToggleConfig(true)
    local found
    for _, page in ipairs(ns.configWidgets.pages) do
        for _, child in ipairs(page._children or {}) do
            if child.label and child.label._text == ns.L.CFG_COVER then found = child end
        end
    end
    check(found ~= nil, "a checkbox in the options window")
    if found then
        found:SetChecked(false)
        found._scripts.OnClick(found)
        check(ns.db.cover == false, "the checkbox turns it off")
        found:SetChecked(true)
        found._scripts.OnClick(found)
        check(ns.db.cover == true, "and on")
    end
    ns:ToggleConfig(false)
    -- 13) off again, then a 5-player group: nothing changes
    SlashCmdList.ANTIDOTE("cover off")
    Tick(1)
    check(Normal("raid4") and Normal("raid10") and not ns:CoverActive(), "/anti cover off: every square as usual")
    SlashCmdList.ANTIDOTE("cover on")
    M.raid, M.party = false, true
    M.partyList = { "party1", "party2" }
    M.units = {
        player = U("Moi", "PRIEST", "HEALER"),
        party1 = U("Uther", "PALADIN", "HEALER"),
        party2 = U("Magounet", "MAGE", "DAMAGER"),
    }
    M.fire("GROUP_ROSTER_UPDATE")
    Tick(2)
    check(not ns:CoverActive() and Shown() == 3, "a 5-player group: no effect")
    ns.db.cover = false
    ns.db.includePets = true
    check(#M.errors == 0 and #M.blocked == 0, "no Lua errors, nothing blocked: " .. table.concat(M.errors, " | ") .. table.concat(M.blocked, " | "))
end
