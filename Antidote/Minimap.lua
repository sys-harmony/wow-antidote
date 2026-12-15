-- Antidote - Minimap: the minimap button
-- Minimap button with LibDBIcon's usual look: left click opens the options,
-- right click shows or hides the grid, drag moves it around the minimap.
-- "/anti minimap off" hides it.

local ADDON, ns = ...
local L = ns.L

local ICON = "Interface\\AddOns\\Antidote\\Media\\icon"   -- the logo, drawn round for this button
local RADIUS_EXTRA = 5
local button, tip

-- Puts the button on the minimap edge at the saved angle.
local function Place()
    local mm = Minimap
    if not (button and mm) then return end
    local angle = math.rad(tonumber(ns.db.minimap.angle) or 200)
    local r = (mm:GetWidth() or 140) / 2 + RADIUS_EXTRA
    button:ClearAllPoints()
    button:SetPoint("CENTER", mm, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

-- The private minimap tooltip (created once).
local function Tip()
    if not tip then
        -- Private tooltip: GameTooltip is never touched.
        tip = CreateFrame("GameTooltip", "AntidoteMinimapTooltip", UIParent, "GameTooltipTemplate")
    end
    return tip
end

-- Tooltip: title and the two clicks.
local function OnEnter(self)
    local t = Tip()
    t:SetOwner(self, "ANCHOR_LEFT")
    t:ClearLines()
    t:AddLine(L.TITLE)
    t:AddLine(L.MINIMAP_LEFT, 1, 1, 1)
    t:AddLine(L.MINIMAP_RIGHT, 1, 1, 1)
    t:AddLine(L.MINIMAP_DRAG, 0.7, 0.7, 0.7)
    t:Show()
end

-- Hides the tooltip.
local function OnLeave()
    if tip then tip:Hide() end
end

-- While dragging: the angle follows the cursor around the minimap.
local function DragUpdate()
    local mm = Minimap
    local mx, my = mm:GetCenter()
    if not mx then return end
    local cx, cy = GetCursorPosition()
    local scale = mm:GetEffectiveScale() or 1
    cx, cy = cx / scale, cy / scale
    ns.db.minimap.angle = math.floor(math.deg(math.atan2(cy - my, cx - mx)) + 0.5) % 360
    Place()
end

-- Builds the button once (art, clicks, drag).
local function Create()
    button = CreateFrame("Button", "AntidoteMinimapButton", Minimap)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetSize(31, 31)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight

    local overlay = button:CreateTexture(nil, "OVERLAY")
    overlay:SetSize(50, 50)
    overlay:SetTexture(136430) -- Interface\Minimap\MiniMap-TrackingBorder
    overlay:SetPoint("TOPLEFT", button, "TOPLEFT")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(24, 24)
    background:SetTexture(136467) -- Interface\Minimap\UI-Minimap-Background
    background:SetPoint("CENTER", 0, 1)   -- the middle of the ring, one unit above the button's

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetTexture(ICON)
    icon:SetPoint("CENTER", 0, 1)
    button.icon = icon

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns:ToggleGrid()
        else
            ns:ToggleConfig()
        end
    end)
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", OnLeave)
    button:SetScript("OnDragStart", function(self)
        OnLeave()
        self:SetScript("OnUpdate", DragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        Place()
    end)
end

-- Shown or hidden according to the settings.
function ns:UpdateMinimap()
    if not button then return end
    button:SetShown(not ns.db.minimap.hide)
    Place()
end

-- /anti minimap on|off
function ns:SetMinimapShown(show)
    ns.db.minimap.hide = not show
    ns:UpdateMinimap()
    ns.Print(show and L.MINIMAP_ON or L.MINIMAP_OFF)
end

-- Creates the minimap button.
function ns:InitMinimap()
    if button or not Minimap then return end
    Create()
    ns:UpdateMinimap()
end
