-- Antidote - Grid.lua
-- The block: the Quick dispel button at the top centre (Spot.lua), then one secure
-- square per group member in priority order (top-left first). Debuff colour,
-- golden halo on the next unit, dimmed out of range.
--   Left / right click = spell 1 / 2, middle or Shift-click = target, Ctrl-left
--   click on a red square = the class answer, hover + Antidote key = a click,
--   Alt + drag = move (out of combat).
-- The block hangs from its top centre, the middle of the button, which never
-- moves: it grows left and right with the group (up to Columns squares a row,
-- centred) and down; further rows keep the same columns. Solo, your own square
-- stays under the button: it always casts on you and the game colours it while
-- it hides your debuffs. Pets get 80 % squares. Pixel-perfect (Core.lua).
-- Layout changes out of combat only; colours and halo update live.

local ADDON, ns = ...
local L = ns.L

local WHITE = "Interface\\Buttons\\WHITE8X8"
local HEADER = 16 -- height of the "drag to move" band
local PAD = 4

local grid
local squares = {}
ns.squares = squares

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
-- Square tooltip: who, debuffs, waiting time, who takes him. Shown at once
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
    local top = grid:GetTop()
    local above = true
    if top then
        local need = ((t:GetHeight() or 0) + TIP_GAP) * (t:GetEffectiveScale() or 1)
        local screen = (UIParent:GetHeight() or 0) * (UIParent:GetEffectiveScale() or 1)
        above = top * (grid:GetEffectiveScale() or 1) + need <= screen
    end
    if above then
        t:SetPoint("BOTTOMLEFT", grid, "TOPLEFT", 0, TIP_GAP)
    else
        t:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 0, -TIP_GAP)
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
    g:SetOwner(grid, "ANCHOR_NONE")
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
    -- covered groups (Cover.lua): who takes his debuffs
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
-- square: a grid square (it can target). False when there is nothing to say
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
    if square then Line(L.HELP_MIDDLE .. " / " .. L.HELP_SHIFT, L.HELP_TARGET) end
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
    t:SetOwner(grid, "ANCHOR_NONE")
    tipFill = nil
    FillTip(t, sq.unit)
    PlaceTip(t)
    ShowGameTip(t, sq.unit)
end

-- The Quick dispel button's tooltip, at the same place: fill(t) writes the lines.
function ns:ShowButtonTip(fill)
    if not grid then return end
    local t = Tip()
    t:SetOwner(grid, "ANCHOR_NONE")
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
local function SquarePostClick(self)
    ns:NoteCast(self:GetAttribute("unit"))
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

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
-- Position: the block's top centre, saved as { "TOP", "BOTTOMLEFT", x, y } in
-- grid units, on a screen pixel (the default point: see AnchorPixels).
local function SavePosition()
    local left, top, w = grid:GetLeft(), grid:GetTop(), grid:GetWidth()
    if not (left and top) then return end
    local px = ns.OnePixel(grid)
    -- the same rounding as the layout: left = centre - floor(width / 2)
    local cxN = ns.Pixels(left, px) + math.floor(ns.Pixels(w or 0, px) / 2)
    ns.db.grid.point = { "TOP", "BOTTOMLEFT", cxN * px, ns.Pixels(top, px) * px }
end
ns.SaveGridPosition = SavePosition

-- Alt + drag (Move.lua): insecure layer over the grid while Alt is held out of
-- combat; takes the clicks (nothing is cast) and drags the grid.
local function CreateMover()
    local mover = CreateFrame("Frame", nil, grid)
    mover:SetAllPoints(grid)
    mover:SetFrameLevel(grid:GetFrameLevel() + 20)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:Hide()
    local tint = mover:CreateTexture(nil, "OVERLAY")
    tint:SetAllPoints()
    tint:SetTexture(WHITE)
    tint:SetVertexColor(1, 0.82, 0.1, 0.22)
    local band = mover:CreateTexture(nil, "OVERLAY", nil, 1)
    band:SetPoint("TOP", mover, "TOP", 0, 0)
    band:SetHeight(HEADER)
    band:SetTexture(WHITE)
    band:SetVertexColor(0, 0, 0, 0.85)
    local hint = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOP", mover, "TOP", 0, -2)
    hint:SetText(L.MOVE_HINT)
    -- Highlights the move layer (hover and drag). The band is at least as wide as
    -- its text: a block with one square is narrow.
    local function Lit(on)
        if on then
            band:SetWidth(math.max(mover:GetWidth() or 0, (hint:GetStringWidth() or 0) + 8))
        end
        tint:SetShown(on)
        band:SetShown(on)
        hint:SetShown(on)
    end
    mover.Lit = Lit
    mover:SetScript("OnShow", function(self) Lit(self:IsMouseOver()) end)
    mover:SetScript("OnEnter", function() Lit(true) end)
    mover:SetScript("OnLeave", function() if ns.moving ~= "grid" then Lit(false) end end)
    mover:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        ns.moving = "grid"
        grid:StartMoving()
    end)
    mover:SetScript("OnDragStop", function(self)
        grid:StopMovingOrSizing()
        if not InCombatLockdown() then ns.SnapFrameToPixels(grid) end
        SavePosition()
        if ns.moving == "grid" then ns.moving = nil end
        Lit(self:IsMouseOver())
        if ns.UpdateMoveMode then ns:UpdateMoveMode() end
    end)
    grid.mover = mover
end

-- Move.lua: shows or hides the grid's move layer.
function ns:SetGridMoveMode(on)
    if not (grid and grid.mover) then return end
    on = on and true or false
    if grid.mover:IsShown() ~= on then grid.mover:SetShown(on) end
end

-- The block frame and its move layer (once). Unlocked, the background drags it
-- and a right click opens the options; locked, it lets clicks through.
local function CreateGrid()
    grid = CreateFrame("Frame", "AntidoteGrid", UIParent)
    grid:SetSize(120, 2 * PAD + 20)
    grid:SetMovable(true)
    grid:SetClampedToScreen(true)
    grid:SetFrameStrata("MEDIUM")
    local p = ns.db.grid.point
    grid:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    grid:RegisterForDrag("LeftButton")
    grid:SetScript("OnDragStart", function()
        if (not ns.db.grid.locked or (IsAltKeyDown and IsAltKeyDown())) and not InCombatLockdown() then
            grid:StartMoving()
        end
    end)
    grid:SetScript("OnDragStop", function()
        grid:StopMovingOrSizing()
        if not InCombatLockdown() then ns.SnapFrameToPixels(grid) end
        SavePosition()
    end)
    grid:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and ns.ToggleConfig then ns:ToggleConfig() end
    end)

    local bg = grid:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(WHITE)
    bg:SetVertexColor(0, 0, 0, 0.35)
    grid.bg = bg

    CreateMover()
    ns.gridFrame = grid
end

-- A secure square: clicks cast, visuals are textures.
local function CreateSquare(index)
    local sq = CreateFrame("Button", "AntidoteSquare" .. index, grid, "SecureActionButtonTemplate")
    sq:RegisterForClicks("AnyUp", "AnyDown")
    sq:SetAttribute("type1", "spell")
    sq:SetAttribute("type2", "spell")
    sq:SetAttribute("shift-type1", "target")
    sq:SetAttribute("shift-type2", "target")
    sq:SetAttribute("type3", "target")

    local glow = sq:CreateTexture(nil, "BACKGROUND", nil, -2)
    glow:SetPoint("TOPLEFT", -3, 3)
    glow:SetPoint("BOTTOMRIGHT", 3, -3)
    glow:SetTexture(WHITE)
    glow:SetVertexColor(1, 0.82, 0.1, 0.95)
    glow:Hide()
    sq.glow = glow

    local border = sq:CreateTexture(nil, "BACKGROUND", nil, -1)
    border:SetAllPoints()
    border:SetTexture(WHITE)
    sq.border = border

    local bg = sq:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetTexture(WHITE)
    bg:SetVertexColor(0.08, 0.08, 0.08, 0.9)
    sq.bg = bg

    local fill = sq:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetTexture(WHITE)
    fill:Hide()
    sq.fill = fill

    -- The debuff's icon over the colour, which stays as a thin frame (option,
    -- off by default; in combat the game draws it, Engine.lua).
    local icon = sq:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetPoint("TOPLEFT", 4, -4)
    icon:SetPoint("BOTTOMRIGHT", -4, 4)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:Hide()
    sq.icon = icon

    -- The game's own colours (Engine.lua), over the fill: shown only while the game
    -- hides this player's debuffs from Antidote.
    local engine = CreateFrame("Frame", nil, sq)
    engine:SetPoint("TOPLEFT", 2, -2)
    engine:SetPoint("BOTTOMRIGHT", -2, 2)
    engine:SetFrameLevel(sq:GetFrameLevel() + 1)
    engine:Hide()
    sq.engine = engine

    -- Name, "!" and key hints above everything (child frames draw over the parent).
    local over = CreateFrame("Frame", nil, sq)
    over:SetAllPoints(sq)
    over:SetFrameLevel(sq:GetFrameLevel() + 20)
    sq.over = over

    local cc = over:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cc:SetPoint("RIGHT", -1, 0)
    cc:SetText("!")
    cc:SetTextColor(1, 0.2, 0.2)
    cc:Hide()
    sq.ccText = cc

    -- Which key / mouse button cures this debuff (two-spell classes)
    local hint1 = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint1:SetPoint("BOTTOMLEFT", 1, 0)
    hint1:SetText("1")
    hint1:Hide()
    sq.hint1 = hint1
    local hint2 = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint2:SetPoint("BOTTOMRIGHT", -1, 0)
    hint2:SetText("2")
    hint2:Hide()
    sq.hint2 = hint2

    -- Name on top: the 1/2 hints use the bottom corners, "!" the right edge.
    local text = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOP", 0, -1)
    text:SetWordWrap(false)
    sq.text = text

    local hl = sq:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(WHITE)
    hl:SetVertexColor(1, 1, 1, 0.15)

    sq:SetScript("OnEnter", SquareOnEnter)
    sq:SetScript("OnLeave", SquareOnLeave)
    sq:HookScript("OnMouseDown", SquareOnMouseDown)
    sq:HookScript("PostClick", SquarePostClick)

    squares[index] = sq
    local s1 = ns:SlotSpell(1)
    local s2 = ns:SlotSpell(2) or s1
    sq:SetAttribute("spell1", s1)
    sq:SetAttribute("spell2", s2)
    ns:SetCharmAttributes(sq, ns:CharmAnswer())
    ns:RegisterSquare(index, sq)
    return sq
end

-- Spells of every square (out of combat).
function ns:ApplySpellsToSquares(s1, s2, charm)
    for _, sq in ipairs(squares) do
        sq:SetAttribute("spell1", s1)
        sq:SetAttribute("spell2", s2)
        ns:SetCharmAttributes(sq, charm)
    end
end

------------------------------------------------------------------------
-- Layout (out of combat)
------------------------------------------------------------------------
-- Why the block is hidden ("setting", "nospell", "solo"), or nil when it shows.
-- Kept in ns.gridHidden for /anti status.
local function HideReason()
    local cfg = ns.db.grid
    if not cfg.shown then return "setting" end
    if not (ns.spells and ns.spells.slot1) then return "nospell" end
    if cfg.hideSolo and not IsInGroup() then return "solo" end
    return nil
end

local function ShouldShow()
    local reason = HideReason()
    ns.gridHidden = reason
    return reason == nil
end

-- The next player's golden halo, or a thin golden frame while the Quick dispel
-- button can be used (it then holds the halo: one place to click).
local function SetGlow(sq, thin)
    if sq.glowThin == thin then return end
    sq.glowThin = thin
    local out = thin and sq.glowFrame or sq.glowHalo
    sq.glow:ClearAllPoints()
    sq.glow:SetPoint("TOPLEFT", sq, "TOPLEFT", -out, out)
    sq.glow:SetPoint("BOTTOMRIGHT", sq, "BOTTOMRIGHT", out, -out)
end

-- Insides of a square, in whole screen pixels (sN: its size in pixels).
local function SquarePixels(sq, px, sN)
    local edge = ns.Pixels(1, px, 1) * px
    local fill = ns.Pixels(2, px, 2) * px
    sq.glowHalo, sq.glowFrame = ns.Pixels(3, px, 2) * px, edge
    sq.glowThin = nil
    SetGlow(sq, false)
    sq.bg:ClearAllPoints()
    sq.bg:SetPoint("TOPLEFT", sq, "TOPLEFT", edge, -edge)
    sq.bg:SetPoint("BOTTOMRIGHT", sq, "BOTTOMRIGHT", -edge, edge)
    sq.fill:ClearAllPoints()
    sq.fill:SetPoint("TOPLEFT", sq, "TOPLEFT", fill, -fill)
    sq.fill:SetPoint("BOTTOMRIGHT", sq, "BOTTOMRIGHT", -fill, fill)
    sq.engine:ClearAllPoints()
    sq.engine:SetPoint("TOPLEFT", sq, "TOPLEFT", fill, -fill)
    sq.engine:SetPoint("BOTTOMRIGHT", sq, "BOTTOMRIGHT", -fill, fill)
    -- size of the game's aura buttons, set once (Engine.lua): computed, not read
    -- back from a frame that may not have been laid out yet
    sq.engineW = math.max(0, sN * px - 2 * fill)
    sq.engineH = sq.engineW
    -- the debuff icon leaves a frame of colour; the game's icon uses the same inset
    sq.iconInset = ns.Pixels(2, px, 1) * px
    local inner = fill + sq.iconInset
    sq.icon:ClearAllPoints()
    sq.icon:SetPoint("TOPLEFT", sq, "TOPLEFT", inner, -inner)
    sq.icon:SetPoint("BOTTOMRIGHT", sq, "BOTTOMRIGHT", -inner, inner)
end

-- Top centre of the block in screen pixels: the saved { "TOP", "BOTTOMLEFT", x, y },
-- or the default point (the block's centre, offset from the screen's centre).
local function AnchorPixels(px)
    local p = ns.db.grid.point or ns.DEFAULTS.grid.point
    local x, y = tonumber(p[3]) or 0, tonumber(p[4]) or 0
    if p[1] == "TOP" and p[2] == "BOTTOMLEFT" then return ns.Pixels(x, px), ns.Pixels(y, px) end
    local scale = grid:GetScale() or 1
    if scale <= 0 then scale = 1 end
    local W, H = (UIParent:GetWidth() or 0) / scale, (UIParent:GetHeight() or 0) / scale
    return ns.Pixels(W / 2 + x, px), ns.Pixels(H / 2 + y + (grid:GetHeight() or 0) / 2, px)
end

-- Button, squares, sizes and positions for the current group (out of combat).
------------------------------------------------------------------------
-- Covered groups (Cover.lua): a player another dispeller covers for every type
-- you cure is dimmed, in and out of combat (alpha only, so it follows deaths
-- and resurrections during a fight too).
------------------------------------------------------------------------
local COVER_ALPHA = 0.4

-- Covered for every type you cure, nothing for you, not mind-controlled.
local function Covered(info, s)
    if not info or info.isPlayer or not ns:CoverActive() then return nil end
    if s and ((s.curable and not s.coveredBy) or s.charmed) then return nil end
    return ns:FullyCovered(info)
end

local function DoLayout()
    local cfg = ns.db.grid
    grid:SetScale(cfg.scale or 1) -- first: the pixel size depends on the scale
    local px = ns.OnePixel(grid)
    -- sizes below are whole screen pixels; units = pixels * px
    local sizeN = ns.Pixels(math.max(10, math.floor(cfg.size or 20)), px, 8)
    local spacingN = ns.Pixels(math.max(0, math.floor(cfg.spacing or 2)), px, 0)
    local padN = ns.Pixels(PAD, px, 1)
    local petN = math.max(6, math.floor(sizeN * 0.8 + 0.5)) -- Decursive: 16 px pets next to 20 px players
    local insetN = math.floor((sizeN - petN) / 2) -- a pet square is centred in its cell
    local cols = math.max(1, math.floor(cfg.columns or 8))
    local n = #ns.roster

    -- The Quick dispel button: about 1.8 squares, centred at the top (36 px with 20 px squares,
    -- the size of a game action button).
    local button = ns.SpotActive and ns:SpotActive() or false
    local btnN = math.floor(sizeN * 1.8 + 0.5)
    -- every member has a square, yourself too when solo: with the button alone
    -- nothing would be left to click while the game hides your debuffs
    local count = n
    local stepN = sizeN + spacingN
    -- width of a row of k squares
    local function RowWidth(k) return k * stepN - spacingN end

    -- Where the block hangs: its top centre.
    local cxN, topAbsN = AnchorPixels(px)

    -- The width follows the group: the button or the widest row (Columns at most),
    -- around the centre. A single row is centred (with three squares the middle one
    -- sits under the button's centre); with several rows the squares keep the
    -- columns of the full rows, the last row starting on the left: a player who
    -- leaves only moves the squares after his, not the whole row by half a square.
    local perRow = math.min(cols, count)
    local contentN = math.max(button and btnN or 0, (perRow > 0) and RowWidth(perRow) or 0)
    local widthN = 2 * padN + contentN
    local halfN = math.floor(widthN / 2)
    local topN = button and (padN + btnN + padN) or padN
    local rows = math.ceil(count / cols)
    local heightN = topN + ((rows > 0) and (rows * stepN - spacingN + padN) or 0)
    if button and ns.PlaceSpot then
        -- always centre - floor(button / 2) on screen: the button never moves
        ns:PlaceSpot(px, halfN - math.floor(btnN / 2), padN, btnN)
    end

    local rowLeftN = halfN - math.floor(RowWidth(perRow) / 2) -- every row starts here
    for i = 1, count do
        local sq = squares[i] or CreateSquare(i)
        local info = ns.roster[i]
        sq.unit = info.unit
        sq:SetAttribute("unit", info.unit)
        local sN = info.isPet and petN or sizeN
        local inset = info.isPet and insetN or 0
        sq:SetSize(sN * px, sN * px)
        sq:ClearAllPoints()
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        sq:SetPoint("TOPLEFT", grid, "TOPLEFT", (rowLeftN + col * stepN + inset) * px,
            -(topN + row * stepN + inset) * px)
        SquarePixels(sq, px, sN)
        sq:Show()
        ns.Engine:Attach(sq, info.unit)
    end
    for i = count + 1, #squares do
        local sq = squares[i]
        sq.unit = nil
        sq:SetAttribute("unit", nil)
        ns.Engine:Attach(sq, nil)
        sq:Hide()
    end

    grid:SetSize(widthN * px, heightN * px)
    grid:ClearAllPoints()
    grid:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cxN - halfN) * px, topAbsN * px)
    ns.db.grid.point = { "TOP", "BOTTOMLEFT", cxN * px, topAbsN * px }
    grid:EnableMouse(not cfg.locked)
    grid:SetShown(ShouldShow())
    ns:UpdateGridVisuals(true)
end

-- Layout now, or after combat.
function ns:LayoutGrid()
    if not grid then return end
    ns:RunOOC("layout-grid", DoLayout)
end

-- Shows or hides the grid (minimap right click, key binding).
function ns:ToggleGrid()
    ns.db.grid.shown = not ns.db.grid.shown
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:LayoutGrid()
end

-- /anti lock|unlock
function ns:SetGridLocked(locked)
    ns.db.grid.locked = locked and true or false
    ns.Print(locked and L.LOCKED or L.UNLOCKED)
    ns:UpdateGridVisuals()
    if ns.UpdateSpot then ns:UpdateSpot() end -- its idle background is the grid's
    -- unlocked: the background takes the mouse (drag, right click)
    ns:RunOOC("grid-mouse", function() grid:EnableMouse(not ns.db.grid.locked) end)
end

-- Back to the default position.
------------------------------------------------------------------------
-- Live visuals (allowed in combat: textures and alpha only)
------------------------------------------------------------------------
-- What a square shows, as one string: redrawn only when it changes. Never a value
-- that may be secret (booleans, names, the plain ID of the first debuff).
local function Signature(unit, info, s, showNames)
    if not s or not s.exists then return "none" end
    return (info and info.class or "?") .. ":" .. ((info and showNames and info.name) or "") .. ":"
        .. (s.offline and "o" or "") .. (s.dead and "d" or "")
        .. (s.curable and ("c" .. (s.auraID or "")) or "") .. (s.cc and "x" or "") .. (s.charmed and "m" or "")
        .. ((s.inRange == false) and "r" or "") .. (s.hidden and "h" or "")
        .. ((unit == ns.nextUnit) and (ns.SpotUsable and ns:SpotUsable() and "N" or "n") or "")
        .. (s.coveredBy and "w" or "") .. (Covered(info, s) and "v" or "")
        .. ((info and ns:IsSkipped(info)) and "s" or "")
end

local CHARMED_COLOR = { 1, 0.1, 0.1 } -- Decursive's mind-control colour

-- Opacity of a square with nothing to cure (option "Transparency").
local function IdleAlpha()
    local t = tonumber(ns.db.grid.transparency) or 0.45
    return 1 - math.min(0.9, math.max(0, t))
end
ns.IdleAlpha = IdleAlpha

-- Opacity of the grid background (lighter when locked, follows Transparency).
local function BackgroundAlpha()
    return (ns.db.grid.locked and 0.25 or 0.5) * math.min(1, IdleAlpha() / 0.55)
end

local paintedSpells -- spells the "1"/"2" hints were painted for

-- Repaints what changed (every scan, in combat too). force: everything.
function ns:UpdateGridVisuals(force)
    if not grid then return end
    if ns.spellsVersion ~= paintedSpells then paintedSpells, force = ns.spellsVersion, true end
    ns.Engine:CheckConfig()
    local showNames = ns.db.grid.showNames
    local idle = IdleAlpha()
    for _, sq in ipairs(squares) do
        local unit = sq.unit
        if unit then
            local info = ns.unitInfo[unit]
            local s = ns.state[unit]
            local curable = s and s.exists and not s.offline and not s.dead and s.curable and not s.coveredBy
                and not (info and ns:IsSkipped(info))
            -- Redrawn only when what it shows changes.
            local sig = Signature(unit, info, s, showNames)
            if force or sig ~= sq.sig then
                sq.sig = sig
                local r, g, b = ns.ClassColor(info and info.class)
                sq.border:SetVertexColor(r, g, b, 1)
                sq.bg:SetVertexColor(0.08, 0.08, 0.08, 0.9)
                local engineOn, iconShown = false, false
                local alpha = idle
                if not s or not s.exists then
                    sq.fill:Hide()
                    alpha = idle * 0.45
                elseif s.offline or s.dead then
                    sq.fill:Show()
                    sq.fill:SetVertexColor(0.3, 0.3, 0.3, 1)
                    alpha = idle * 0.75
                elseif s.charmed then
                    -- red even without an answer for your class: the raid must know (dimmed
                    -- out of the answer's range, when the player wants it)
                    sq.fill:Show()
                    sq.fill:SetVertexColor(CHARMED_COLOR[1], CHARMED_COLOR[2], CHARMED_COLOR[3], 1)
                    alpha = (s.inRange == false) and 0.35 or 1
                elseif s.hidden and not curable and sq.engineC and not sq.engineParked and sq.engineUnit == unit then
                    -- The game colours the square itself (Antidote is blind). Idle and lit squares
                    -- look the same to Antidote, so the idle look goes on the frame only and the
                    -- square keeps full opacity (dimmed out of range). engineUnit check: a container
                    -- not yet retargeted (encounter) would show someone else's debuffs.
                    sq.fill:Hide()
                    engineOn = true
                    sq.border:SetVertexColor(r, g, b, idle)
                    sq.bg:SetVertexColor(0.08, 0.08, 0.08, 0.9 * idle)
                    alpha = (s.inRange == false) and 0.35 or 1
                elseif curable then
                    sq.fill:Show()
                    -- a fallback colour is painted again next scan
                    if not ns:ApplyDebuffColor(sq.fill, unit, s) then sq.sig = nil end
                    if ns.db.grid.debuffIcon and s.auraIcon then
                        sq.icon:SetTexture(s.auraIcon)
                        iconShown = true
                    end
                    alpha = (s.inRange == false) and 0.35 or 1
                else
                    sq.fill:Hide()
                end
                if Covered(info, s) then alpha = alpha * COVER_ALPHA end
                sq:SetAlpha(alpha)
                sq.icon:SetShown(iconShown)
                sq.engine:SetShown(engineOn)
                if unit == ns.nextUnit then
                    SetGlow(sq, ns.SpotUsable and ns:SpotUsable() or false)
                    sq.glow:Show()
                else
                    sq.glow:Hide()
                end
                sq.ccText:SetShown((curable and s.cc) or (s and s.charmed) or false)
                if curable and not s.charmed then
                    if not ns:ApplySlotHints(sq.hint1, sq.hint2, unit, s) then sq.sig = nil end
                else
                    sq.hint1:Hide()
                    sq.hint2:Hide()
                end
                if showNames and info and info.name then
                    sq.text:SetText((info.first or info.name):sub(1, 4))
                    sq.text:Show()
                else
                    sq.text:Hide()
                end
            end
        end
    end

    grid.bg:SetVertexColor(0, 0, 0, BackgroundAlpha())
    ns:RefreshSquareTip()
end

-- Creates the grid and its first layout.
function ns:InitGrid()
    if grid then return end
    CreateGrid()
    ns:LayoutGrid()
    -- a new UI scale or resolution changes the pixel size
    ns:On("UI_SCALE_CHANGED", function() ns:LayoutGrid() end)
    ns:On("DISPLAY_SIZE_CHANGED", function() ns:LayoutGrid() end)
end
