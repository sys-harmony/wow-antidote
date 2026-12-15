-- Antidote - Outside: one more square, for your target when it is a friend outside the group
-- Someone you meet with a curse is one click away: target them. The square sits
-- beside the Quick dispel button and works like the others (left / right click,
-- an Antidote key with the mouse on it).
--   * Its unit is always "target", so nothing protected changes in combat.
--   * Out of combat Antidote shows it only when your target has something you cure
--     (or while the mouse is still on it), so it never flickers in town.
--   * In combat the game hides debuffs and freezes secure frames: the game's own
--     state driver shows it for any friendly target outside the group, and the
--     game colours it (Engine.lua).
-- Never the Quick dispel button's choice, never shared, no sound: helping
-- strangers stays your decision (they may be flagged for PvP).

local ADDON, ns = ...
local issecret = ns.issecret

local UNIT = "target"
-- "wait" is neither show nor hide: out of combat the driver leaves it to Antidote
local DRIVER = "[nocombat] wait; [@target,help,nodead,noparty,noraid] show; hide"

local square
local driven = false -- the state driver is registered
local info = nil -- your target while it is a friend outside the group

-- A unit question: true, false, or nil when the game hides the answer.
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or issecret(v) then return nil end
    return v and true or false
end

-- Your target is a friend who has no square in the grid. What the game hides
-- counts as outside: in combat the state driver has the last word.
local function IsOutside()
    if not ns.db or ns.db.outside == false then return false end
    if not Ask(UnitExists, UNIT) or Ask(UnitCanAssist, "player", UNIT) == false then return false end
    if Ask(UnitPlayerOrPetInParty, UNIT) or Ask(UnitPlayerOrPetInRaid, UNIT) or Ask(UnitIsUnit, "pet", UNIT) then return false end
    for _, member in ipairs(ns.roster) do
        if Ask(UnitIsUnit, member.unit, UNIT) then return false end
    end
    return true
end

-- Out of combat: something to cure (or hidden by the game), or still under the mouse.
local function Wanted()
    local s = info and ns.state[UNIT]
    if not s or not s.exists or s.dead or s.offline or s.charmed or ns:IsSkipped(info) then return false end
    return (s.curable or s.hidden or (square:IsShown() and square:IsMouseOver())) and true or false
end

-- Reads your target again. check: also whether it is still outside the group.
function ns:ScanOutside(check)
    if check and IsOutside() ~= (info ~= nil) then
        ns:OutsideChanged()
    elseif info then
        ns:ScanUnit(info)
    end
end

-- Repaints the square (in combat too) and, out of combat, shows or hides it.
function ns:UpdateOutside(force)
    if not square then return end
    if info then ns.PaintSquare(square, force) else square:SetAlpha(0) end
    if driven and not InCombatLockdown() then square:SetShown(Wanted()) end
end

-- Another target, another group or the option: start again.
function ns:OutsideChanged()
    if not ns.db or not ns.spells then return end
    ns:ForgetUnit(UNIT)
    info = IsOutside() and ns.BuildUnitInfo(UNIT) or nil
    if info then info.tier, info.outside = "OUTSIDE", true end
    ns.unitInfo[UNIT] = info -- the tooltip, the click log and the aura events find it there
    if not square then return end
    square.unit = info and UNIT or nil
    ns.Engine:UnitChanged(square)
    ns:ScanOutside()
    ns:UpdateOutside(true)
    ns:RefreshSquareTip()
end

-- Grid.lua, out of combat: creates the square, places it, follows the option.
function ns:PlaceOutside(px, xN, yN, sizeN)
    local on = ns.db.outside ~= false
    if not square then
        if not on then return end
        square = ns.BuildSquare("AntidoteOutsideSquare")
        square:SetAttribute("unit", UNIT)
        square:Hide()
        for _, k in ipairs(ns.keyButtons) do SecureHandlerSetFrameRef(k, "outside", square) end
        ns.outsideSquare = square
    end
    square:SetSize(sizeN * px, sizeN * px)
    square:ClearAllPoints()
    square:SetPoint("TOPLEFT", ns.gridFrame, "TOPLEFT", xN * px, -yN * px)
    ns.SquarePixels(square, px, sizeN)
    ns:ApplySpellsToOutside()
    if on ~= driven then
        driven = on
        if on then
            RegisterStateDriver(square, "visibility", DRIVER)
        else
            UnregisterStateDriver(square, "visibility")
            square:Hide()
        end
    end
    ns:AttachOutside()
end

-- Its left and right clicks, like any square's; nothing on an enemy.
function ns:ApplySpellsToOutside()
    if not square then return end
    ns.SetSquareActions(square, ns:SlotSpell(1), ns:SlotSpell(2) or ns:SlotSpell(1))
    ns:SetCharmAttributes(square, nil)
end

-- The game's colours (Engine.lua, out of combat).
function ns:AttachOutside()
    if square then ns.Engine:Attach(square, driven and UNIT or nil) end
end

-- The option (Display tab).
function ns:SetOutside(on)
    ns.db.outside = on and true or false
    ns:OutsideChanged()
    ns:LayoutGrid()
end

ns:On("PLAYER_TARGET_CHANGED", function() ns:OutsideChanged() end)
