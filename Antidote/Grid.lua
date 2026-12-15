-- Antidote - Grid: the block: the Quick dispel button and one secure square per player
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

-- The spells of a square's left and right clicks. With "stop my cast" on
-- (Spells.lua), each click is a macro: /stopcasting, then the spell on the
-- square's unit; the spell attributes stay for everything that reads them.
-- Out of combat only, like every attribute here.
local function SetSquareActions(sq, s1, s2)
    local unit = sq:GetAttribute("unit")
    local stop = ns:StopCastingOn() and unit ~= nil
    sq:SetAttribute("spell1", s1)
    sq:SetAttribute("spell2", s2)
    sq:SetAttribute("type1", (stop and s1) and "macro" or "spell")
    sq:SetAttribute("type2", (stop and s2) and "macro" or "spell")
    sq:SetAttribute("macrotext1", stop and ns.StopCastMacro(unit, s1) or nil)
    sq:SetAttribute("macrotext2", stop and ns.StopCastMacro(unit, s2) or nil)
end

ns.SetSquareActions = SetSquareActions -- Outside.lua

-- A secure square: clicks cast, visuals are textures.
local function BuildSquare(name)
    local sq = CreateFrame("Button", name, grid, "SecureActionButtonTemplate")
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

    local scripts = ns.SquareScripts -- Tooltips.lua
    sq:SetScript("OnEnter", scripts.OnEnter)
    sq:SetScript("OnLeave", scripts.OnLeave)
    sq:HookScript("OnMouseDown", scripts.OnMouseDown)
    sq:HookScript("PreClick", ns.LogPreClick)
    sq:HookScript("PostClick", scripts.PostClick)
    return sq
end
ns.BuildSquare = BuildSquare -- Outside.lua

-- The square of the index-th group member.
local function CreateSquare(index)
    local sq = BuildSquare("AntidoteSquare" .. index)
    squares[index] = sq
    local s1 = ns:SlotSpell(1)
    SetSquareActions(sq, s1, ns:SlotSpell(2) or s1)
    ns:SetCharmAttributes(sq, ns:CharmAnswer())
    ns:RegisterSquare(index, sq)
    return sq
end

-- Spells of every square (out of combat).
function ns:ApplySpellsToSquares(s1, s2, charm)
    for _, sq in ipairs(squares) do
        SetSquareActions(sq, s1, s2)
        ns:SetCharmAttributes(sq, charm)
    end
    ns:ApplySpellsToOutside()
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
ns.SquarePixels = SquarePixels -- Outside.lua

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
    -- leaves only moves the squares after theirs, not the whole row by half a square.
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
        SetSquareActions(sq, ns:SlotSpell(1), ns:SlotSpell(2) or ns:SlotSpell(1))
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
        SetSquareActions(sq, ns:SlotSpell(1), ns:SlotSpell(2) or ns:SlotSpell(1))
        ns.Engine:Attach(sq, nil)
        sq:Hide()
    end

    -- Your target outside the group: beside the button (or the first row without
    -- it), on the right, on the left at the edge of the screen. The button never
    -- moves, so neither does it.
    local leftN = button and (halfN - math.floor(btnN / 2)) or rowLeftN
    local rightN = leftN + (button and btnN or RowWidth(perRow))
    local gapN = padN + spacingN -- clear of the button's halo
    local scale = grid:GetScale() or 1
    local screenN = ns.Pixels((UIParent:GetWidth() or 0) / scale, px)
    local outN = rightN + gapN
    if cxN - halfN + outN + sizeN > screenN then outN = leftN - gapN - sizeN end
    ns:PlaceOutside(px, outN, button and (padN + math.floor((btnN - sizeN) / 2)) or topN, sizeN)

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

-- Repaints one square if what it shows changed. force: anyway.
local function PaintSquare(sq, force)
    local unit = sq.unit
    if not unit then return end
    local showNames, idle = ns.db.grid.showNames, IdleAlpha()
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
            sq.text:SetText(ns.FirstChars(info.first or info.name, 4))
            sq.text:Show()
        else
            sq.text:Hide()
        end
    end
end
ns.PaintSquare = PaintSquare -- Outside.lua

-- Repaints what changed (every scan, in combat too). force: everything.
function ns:UpdateGridVisuals(force)
    if not grid then return end
    if ns.spellsVersion ~= paintedSpells then paintedSpells, force = ns.spellsVersion, true end
    ns.Engine:CheckConfig()
    for _, sq in ipairs(squares) do PaintSquare(sq, force) end
    ns:UpdateOutside(force)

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
