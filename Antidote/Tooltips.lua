-- Antidote - Tooltips: the squares' tooltip, the help tooltip and the Quick dispel button's

local ADDON, ns = ...
local L = ns.L

-- Private tooltip: touching GameTooltip from addon code can taint it.
local tip
-- The private tooltip (created once).
local function Tip()
    if not tip then
        tip = CreateFrame("GameTooltip", "AntidoteTooltip", UIParent, "GameTooltipTemplate")
        tip:SetClampedToScreen(true)
        tip:EnableMouse(false)
    end
    return tip
end

------------------------------------------------------------------------
-- Square tooltip: who, debuffs, waiting time, who takes them. Shown at once
-- above the grid's left edge (below if no room), so it covers nothing; never
-- takes the mouse. A click hides it until the mouse leaves the square. What the
-- clicks and keys cast is in the help tooltip (below).
------------------------------------------------------------------------
local TIP_GAP = 2
local tipSquare, tipSuppressed = nil, nil
local tipFill = nil -- the Quick dispel button's filler while it owns the tooltip (Spot.lua)

-- Called after FillTip: the height depends on the lines.
local function PlaceTip(t)
    t:ClearAllPoints()
    local top = ns.gridFrame:GetTop()
    local above = true
    if top then
        local need = ((t:GetHeight() or 0) + TIP_GAP) * (t:GetEffectiveScale() or 1)
        local screen = (UIParent:GetHeight() or 0) * (UIParent:GetEffectiveScale() or 1)
        above = top * (ns.gridFrame:GetEffectiveScale() or 1) + need <= screen
    end
    if above then
        t:SetPoint("BOTTOMLEFT", ns.gridFrame, "TOPLEFT", 0, TIP_GAP)
    else
        t:SetPoint("TOPLEFT", ns.gridFrame, "BOTTOMLEFT", 0, -TIP_GAP)
    end
    t.antidoteAbove = above
end

------------------------------------------------------------------------
-- The game's own tooltip for the first debuff you can remove (your filter),
-- beside the square tooltip while the game hides this player's debuffs
-- (Decursive's method). The game writes it; Antidote never reads it.
-- /anti engine off turns it off with the game's colours.
------------------------------------------------------------------------
local gameTip
local function HideGameTip()
    if gameTip then gameTip:Hide() end
end

-- After PlaceTip(t): on its right, level with it (on its left without room).
local function ShowGameTip(t, unit)
    local s = unit and ns.state[unit]
    if ns.db.engine == false
        or not (s and s.exists and s.hidden and not (s.curable and not s.coveredBy) and not s.charmed and not s.offline and not s.dead) then
        HideGameTip()
        return
    end
    if not gameTip then
        gameTip = CreateFrame("GameTooltip", "AntidoteGameTooltip", UIParent, "GameTooltipTemplate")
        gameTip:SetClampedToScreen(true)
        gameTip:EnableMouse(false)
    end
    local g = gameTip
    g:SetOwner(ns.gridFrame, "ANCHOR_NONE")
    local ok, err = false, "no GameTooltip:SetUnitDebuff"
    if g.SetUnitDebuff then ok, err = pcall(g.SetUnitDebuff, g, unit, 1, ns.FilterString()) end
    if not ok then
        ns.Fail("GameTooltip:SetUnitDebuff", err)
        g:Hide()
        return
    end
    -- nothing at that index: the game leaves the tooltip empty
    local okN, n = pcall(g.NumLines, g)
    if okN and not ns.issecret(n) and n == 0 then
        g:Hide()
        return
    end
    local above = t.antidoteAbove
    local p, rp = above and "BOTTOMLEFT" or "TOPLEFT", above and "BOTTOMRIGHT" or "TOPRIGHT"
    g:ClearAllPoints()
    g:SetPoint(p, t, rp, TIP_GAP, 0)
    g:Show()
    local okR, right = pcall(g.GetRight, g)
    local screen = UIParent:GetRight()
    if okR and not ns.issecret(right) and right and screen
        and right * (g:GetEffectiveScale() or 1) > screen * (UIParent:GetEffectiveScale() or 1) then
        g:ClearAllPoints()
        g:SetPoint(above and "BOTTOMRIGHT" or "TOPRIGHT", t, above and "BOTTOMLEFT" or "TOPLEFT", -TIP_GAP, 0)
    end
end

-- Helping someone flagged for PvP flags you too.
local function WouldFlag(unit)
    if not UnitIsPVP then return false end
    local okT, theirs = pcall(UnitIsPVP, unit)
    local okM, mine = pcall(UnitIsPVP, "player")
    return okT and okM and ns.SafeBool(theirs, false) and not ns.SafeBool(mine, true)
end

-- Tooltip lines for a unit.
local function FillTip(t, unit)
    local info = ns.unitInfo[unit]
    local s = ns.state[unit]
    t:ClearLines()
    local r, g, b = ns.ClassColor(info and info.class)
    t:AddDoubleLine((info and info.name) or unit, info and ns:TierLabel(info.tier) or "", r, g, b, 0.7, 0.7, 0.7)
    if not s or not s.exists then
        -- nothing more to say
    elseif s.offline then
        t:AddLine(L.OFFLINE, 0.6, 0.6, 0.6)
    elseif s.dead then
        t:AddLine(L.DEAD, 0.6, 0.6, 0.6)
    elseif s.charmed then
        t:AddLine(L.TIP_CHARMED, 1, 0.25, 0.25)
        if s.inRange == false then t:AddLine(L.OUT_OF_RANGE, 1, 0.3, 0.3) end
    elseif s.coveredBy then
        -- only covered debuffs: the line below says who takes them
    elseif s.curable then
        local typeName = s.dispelName and (L["TYPE_" .. s.dispelName] or s.dispelName)
        for i, n in ipairs(s.auraNames or {}) do
            t:AddLine((i == 1 and typeName) and (n .. " (" .. typeName .. ")") or n, 1, 0.82, 0)
        end
        if (s.unknownAuras or 0) > 0 then
            t:AddLine(L.TIP_UNKNOWN_DEBUFF:format(s.unknownAuras), 1, 0.82, 0)
        end
        if s.cc then t:AddLine(L.CC, 1, 0.3, 0.3) end
        local since = ns.curableSince[unit]
        if since then t:AddLine(L.TIP_WAITING:format(math.max(0, GetTime() - since)), 0.85, 0.85, 0.85) end
        local left, ab = ns:AbolishLeft(unit)
        if left then
            local name
            for _, e in ipairs(ns.spells and ns.spells.list or {}) do if e.id == ab.id then name = e.name end end
            t:AddLine(L.TIP_ABOLISH:format(name or "?", math.ceil(left)), 0.5, 0.8, 1)
        end
        if s.inRange == false then t:AddLine(L.OUT_OF_RANGE, 1, 0.3, 0.3) end
        local sh = ns.share
        local owner = sh and (sh.count or 0) > 1 and sh.owner and sh.owner[unit]
        if owner then
            t:AddLine(owner.isPlayer and L.TIP_YOURS or L.TIP_TAKEN:format(owner.name or owner.unit), 0.5, 0.8, 1)
        end
    elseif s.hidden then
        t:AddLine(L.TIP_HIDDEN_LIST, 0.6, 0.6, 0.6)
    else
        t:AddLine(L.NOTHING, 0.5, 0.9, 0.5)
    end
    -- covered groups (Cover.lua): who takes their debuffs
    local cov = s and s.coverWho
    if cov and s.coveredNames then
        t:AddLine(L.TIP_COVERED_LIST:format(cov.name, cov.group, table.concat(s.coveredNames, ", ")), 0.5, 0.8, 1, true)
    else
        cov = info and s and s.exists and not s.charmed and ns:FullyCovered(info)
        if cov then t:AddLine(L.TIP_COVERED:format(cov.name, cov.group), 0.5, 0.8, 1) end
    end
    if s and s.ignoredNames then
        t:AddLine(L.TIP_IGNORED:format(table.concat(s.ignoredNames, ", ")), 0.6, 0.6, 0.6, true)
    end
    if info and ns:IsSkipped(info) then t:AddLine(L.TIP_SKIPPED, 0.6, 0.6, 0.6) end
    if info and info.outside and WouldFlag(unit) then t:AddLine(L.TIP_PVP, 1, 0.5, 0.2) end
    t:Show()
end

ns.FillUnitTip = FillTip

------------------------------------------------------------------------
-- Help tooltip, like Decursive's: what each click and Antidote key does on the
-- hovered square or Quick dispel button, at the game's default tooltip place
-- (bottom right). Private, never takes the mouse. A key is named only if bound
-- (Antidote has no default keys); a one-spell class gets one line. On a red
-- (mind-controlled) square: the Ctrl-left click answer, if wanted. Squares also
-- say how to target.
------------------------------------------------------------------------
local help
local function HelpTip()
    if not help then
        help = CreateFrame("GameTooltip", "AntidoteHelpTooltip", UIParent, "GameTooltipTemplate")
        help:SetClampedToScreen(true)
        help:EnableMouse(false)
    end
    return help
end

-- The key bound to Antidote key 1, 2 or 3, as the game writes it, or nil.
local function KeyText(slot)
    local key = GetBindingKey and GetBindingKey(ns:BindingCommand(slot))
    if not key then return nil end
    return (GetBindingText and GetBindingText(key, "KEY_")) or key
end

-- "Left click / CTRL-D", or "Left click" without a key.
local function Input(label, slot)
    local k = KeyText(slot)
    return k and (label .. " / " .. k) or label
end

-- unit: the player a click would reach (nil: none yet, the class's spells);
-- square: a ns.gridFrame square (it can target). False when there is nothing to say
-- (dead, offline).
local function FillHelp(t, unit, square)
    local sp = ns.spells
    if not (sp and sp.slot1) then return false end
    local s = unit and ns.state[unit]
    if s and (s.offline or s.dead) then return false end
    local gold, white = { 1, 0.82, 0 }, { 1, 1, 1 }
    local function Line(left, right)
        t:AddDoubleLine(left, right, gold[1], gold[2], gold[3], white[1], white[2], white[3])
    end
    if not square then
        -- the Quick dispel button: any click casts the spell for the next debuff
        Line(Input(L.HELP_CLICK, 1), ns:SpellForType(s and s.dispelName) or sp.slot1.name)
        return true
    end
    if s and s.charmed then
        local c = ns:CharmAnswer()
        if c then Line(Input(L.HELP_CTRL_LEFT, 3), c) end
    else
        local s1, s2 = sp.slot1.name, sp.slot2 and sp.slot2.name
        if s2 and s2 ~= s1 then
            Line(Input(L.HELP_LEFT, 1), s1)
            Line(Input(L.HELP_RIGHT, 2), s2)
        else
            Line(Input(L.HELP_CLICK, 1), s1)
        end
    end
    if square and unit ~= "target" then Line(L.HELP_MIDDLE .. " / " .. L.HELP_SHIFT, L.HELP_TARGET) end
    return true
end

-- Line 1 of a game tooltip uses the bigger header font (made for a name): give
-- it the font of the other lines, as Decursive does.
local function EvenFonts(t)
    local name, font = t:GetName(), GameTooltipText
    if not (name and font) then return end
    for _, side in ipairs({ "Left", "Right" }) do
        local fs = _G[name .. "Text" .. side .. "1"]
        if fs and fs.SetFontObject then fs:SetFontObject(font) end
    end
end

-- Shows the help for this unit (see FillHelp), or hides it.
function ns:ShowHelpTip(unit, square)
    local t = HelpTip()
    -- anchor first: SetOwner clears the lines
    local anchored = false
    if GameTooltip_SetDefaultAnchor then
        local ok, err = pcall(GameTooltip_SetDefaultAnchor, t, UIParent)
        if not ok then ns.Fail("GameTooltip_SetDefaultAnchor", err) end
        anchored = ok
    end
    if not anchored then
        t:SetOwner(UIParent, "ANCHOR_NONE")
        t:ClearAllPoints()
        t:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -(CONTAINER_OFFSET_X or 0) - 13, CONTAINER_OFFSET_Y or 64)
    end
    t:ClearLines()
    if FillHelp(t, unit, square) then
        EvenFonts(t)
        t:Show()
    else
        t:Hide()
    end
end

function ns:HideHelpTip()
    if help then help:Hide() end
end

-- Shows the tooltip of a square.
local function ShowTip(sq)
    if not sq.unit then return end
    local t = Tip()
    t:SetOwner(ns.gridFrame, "ANCHOR_NONE")
    tipFill = nil
    FillTip(t, sq.unit)
    PlaceTip(t)
    ShowGameTip(t, sq.unit)
end

-- The Quick dispel button's tooltip, at the same place: fill(t) writes the lines.
function ns:ShowButtonTip(fill)
    if not ns.gridFrame then return end
    local t = Tip()
    t:SetOwner(ns.gridFrame, "ANCHOR_NONE")
    tipSquare, tipFill = nil, fill
    fill(t)
    PlaceTip(t)
    HideGameTip()
end

-- Hides the button's tooltip (not a square's).
function ns:HideButtonTip()
    if tipFill then
        tipFill = nil
        if tip then tip:Hide() end
        HideGameTip()
    end
end

-- Square hover: tooltip at once (unless a click hid it).
local function SquareOnEnter(self)
    if not self.unit then return end
    tipSquare, tipFill = self, nil
    if tipSuppressed ~= self then ShowTip(self) end
    ns:ShowHelpTip(self.unit, true)
end

-- Leaving a square hides its tooltip.
local function SquareOnLeave(self)
    if tipSquare == self then tipSquare = nil end
    if tipSuppressed == self then tipSuppressed = nil end
    if tip then tip:Hide() end
    HideGameTip()
    ns:HideHelpTip()
end

-- A click hides the tooltip until the mouse leaves.
local function SquareOnMouseDown(self)
    tipSuppressed = self
    if tip then tip:Hide() end
    HideGameTip()
end

-- A click casts on the square's player: remembered for the line-of-sight skip.
local SQUARE_SPELLS = { LeftButton = "spell1", RightButton = "spell2" }
local function SquarePostClick(self, button, down)
    local unit = self:GetAttribute("unit")
    ns:NoteCast(unit)
    local spell = SQUARE_SPELLS[button]
    ns.LogPress(self, "square", unit, spell and self:GetAttribute(spell), button, down)
end

-- After every scan: a shown tooltip is refilled and placed again.
function ns:RefreshSquareTip()
    if not (tip and tip:IsShown()) then
        HideGameTip()
        return
    end
    if tipSquare and tipSquare.unit then
        FillTip(tip, tipSquare.unit)
        PlaceTip(tip)
        ShowGameTip(tip, tipSquare.unit)
    elseif tipFill then
        tipFill(tip)
        PlaceTip(tip)
        HideGameTip()
    end
end

-- Set on every square by Grid.lua.
ns.SquareScripts = { OnEnter = SquareOnEnter, OnLeave = SquareOnLeave, OnMouseDown = SquareOnMouseDown,
    PostClick = SquarePostClick }
