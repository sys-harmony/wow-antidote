-- Antidote - Move: Alt + left-drag moves the block, out of combat
-- Alt + left-drag moves the block (grid and Quick dispel button), out of combat,
-- locked or not. While Alt is held, an insecure layer covers the block: clicks
-- cast nothing, a drag moves. In combat nothing moves (frames holding secure
-- buttons are frozen).

local ADDON, ns = ...

local poll = CreateFrame("Frame") -- polls only while Alt is held (or during a drag)
poll:Hide()

-- Alt is down and moving is allowed (never in combat).
local function AltHeld()
    return (IsAltKeyDown and IsAltKeyDown()) and true or false
end

-- Shows or hides the block's move layer.
function ns:UpdateMoveMode()
    local allowed = AltHeld() and ns.protectedReady and not ns.inCombat and not InCombatLockdown()
    if ns.SetGridMoveMode then ns:SetGridMoveMode(allowed or ns.moving == "grid") end
    poll:SetShown((allowed or ns.moving ~= nil) and true or false)
end

-- Alt may be released outside any event we get: check every frame while held.
poll:SetScript("OnUpdate", function() ns:UpdateMoveMode() end)

ns:On("MODIFIER_STATE_CHANGED", function() ns:UpdateMoveMode() end)

-- Entering combat: stop any move and give the clicks back.
ns:On("PLAYER_REGEN_DISABLED", function()
    if ns.moving == "grid" and ns.gridFrame then
        ns.gridFrame:StopMovingOrSizing()
        if ns.SaveGridPosition then ns.SaveGridPosition() end
    end
    ns.moving = nil
    if ns.SetGridMoveMode then ns:SetGridMoveMode(false) end
    poll:Hide()
end)

ns:On("PLAYER_REGEN_ENABLED", function() ns:UpdateMoveMode() end)
