-- Antidote - Spot: the Quick dispel button
-- The Quick dispel button: the square at the top of the block (Grid.lua) that
-- cures the next player. One secure button. Out of combat Antidote points it at
-- the next player and the spell for their debuff (attributes, allowed out of
-- combat, as the first Decursive did), so any click cures them; mind-controlled
-- (attackable) players are never its target. In combat the game freezes secure
-- buttons and, on WoW Forever, hides debuffs from addons: the button is grey and
-- casts nothing, the squares take over (they are in priority order and the game
-- colours them). With the cursor on it, the Antidote keys do what a click would
-- (Secure.lua).
-- Two looks: lit (the spell for the next player's debuff, framed in its colour,
-- in a pulsing golden halo, a red tint out of range; any click casts that spell)
-- or grey (not usable now; the tooltip says why). While it is lit, the golden
-- halo is here and the next player's square keeps a thin golden frame (Grid.lua):
-- one place to click. A small "!" when an enemy casts a debuff Antidote knows.

local ADDON, ns = ...
local L = ns.L

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FALLBACK_ICON = "Interface\\Icons\\Spell_Holy_DispelMagic"
local GOLD = { 1, 0.82, 0.1 } -- the next player's halo (Grid.lua)

-- Restricted snippet run before each click: out of combat only, the next player
-- and the spell for their debuff (set by ns:SetSpotAuto).
local CLICK = [=[
    self:SetAttribute("atd-cast", nil)
    if PlayerInCombat() then return false end
    local unit, spell = self:GetAttribute("atd-autounit"), self:GetAttribute("atd-autospell")
    if not unit or not spell or not UnitExists(unit) or UnitIsDead(unit) or UnitIsGhost(unit) then
        return false
    end
    if PlayerCanAttack(unit) then return false end
    self:SetAttribute("unit", unit)
    self:SetAttribute("spell", spell)
    if self:GetAttribute("atd-stop") then
        self:SetAttribute("type", "macro")
        self:SetAttribute("macrotext", "/stopcasting\n/cast [@" .. unit .. "] " .. spell)
    else
        self:SetAttribute("type", "spell")
    end
    self:SetAttribute("atd-cast", unit)
]=]

local root, button, overlay
local shown = {} -- what the overlay shows (repainted only on change)
local tipHeld = false -- a click hid the tooltip until the mouse leaves
local pulse = 0

-- In combat (the button is frozen).
local function Fighting()
    return (ns.inCombat or InCombatLockdown()) and true or false
end

-- The button is wanted and there is a spell to cast.
local function Active()
    return (ns.db and ns.db.spot.enabled and ns.spells and ns.spells.slot1) and true or false
end
function ns:SpotActive() return Active() end

-- The button can be used now (lit): it takes the golden halo, the next square
-- keeps a thin frame (Grid.lua). Same test as ns:UpdateSpot.
function ns:SpotUsable()
    if not (root and root:IsShown()) or Fighting() then return false end
    local want = ns.nextUnit
    return (want and ns.state[want]) and true or false
end

-- An enemy cast announced by Scanner.lua, while it lasts.
local function Incoming()
    local e = ns.incoming
    if e and (ns.incomingUntil or 0) <= GetTime() then
        ns.incoming, e = nil, nil
    end
    return e
end

------------------------------------------------------------------------
-- Tooltip: the next player's, as on their square, or why the button is grey.
------------------------------------------------------------------------
local function FillTip(t)
    local unit = ns.nextUnit
    if not Fighting() and unit and ns.unitInfo[unit] then
        ns.FillUnitTip(t, unit)
    else
        t:ClearLines()
        t:AddLine(L.BTN_TITLE, 1, 0.82, 0)
        if Fighting() then
            t:AddLine(ns.listHiddenNow and L.BTN_BLIND or L.BTN_COMBAT, 0.9, 0.75, 0.3, true)
            t:AddLine(L.BTN_USE_GRID, 0.8, 0.8, 0.8, true)
        else
            t:AddLine(L.NOTHING, 0.5, 0.9, 0.5)
        end
    end
    local e = Incoming()
    if e then
        local r, g, b = 1, 0.82, 0
        if e.t then r, g, b = ns.DebuffTypeColor(e.t) end
        t:AddLine(L.INCOMING:format(e.n or "?"), r, g, b)
    end
    t:Show()
end

-- Mouse: the button's tooltip, and the help tooltip while it can be used.
local function Enter()
    if not tipHeld then ns:ShowButtonTip(FillTip) end
    if Fighting() or not ns.nextUnit then ns:HideHelpTip() else ns:ShowHelpTip(ns.nextUnit, false) end
end
local function Leave()
    tipHeld = false
    ns:HideButtonTip()
    ns:HideHelpTip()
end
-- A press hides the tooltip until the mouse leaves.
local function Pressed()
    tipHeld = true
    ns:HideButtonTip()
end

-- Every frame while lit: the glow pulses.
local function OnUpdate(_, elapsed)
    if not shown.lit then return end
    pulse = pulse + (elapsed or 0)
    overlay.glow:SetAlpha(0.55 + 0.45 * math.sin(pulse * 5))
end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
-- The button frame (inside the block), its secure button and overlay (once).
local function CreateRoot()
    local grid = ns.gridFrame
    root = CreateFrame("Frame", "AntidoteSpot", grid)
    root:SetSize(51, 51)
    root:SetPoint("TOP", grid, "TOP", 0, -4)
    root:SetFrameLevel(grid:GetFrameLevel() + 2)
    root:Hide()

    button = CreateFrame("Button", "AntidoteQuickButton", root, "SecureActionButtonTemplate")
    button:SetAllPoints(root)
    button:SetFrameLevel(root:GetFrameLevel() + 1)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "spell")
    button:SetAttribute("atd-stop", ns:StopCastingOn())
    SecureHandlerWrapScript(button, "OnClick", button, CLICK)
    button:HookScript("PreClick", ns.LogPreClick)
    button:HookScript("PostClick", function(self, mouse, down)
        local unit = self:GetAttribute("atd-cast")
        ns:NoteCast(unit)
        ns.LogPress(self, "quick", unit, self:GetAttribute("spell"), mouse, down)
    end)
    button:HookScript("OnEnter", Enter)
    button:HookScript("OnLeave", Leave)
    button:HookScript("OnMouseDown", Pressed)
    -- Secure.lua: an Antidote key pressed with the cursor here acts as a click

    -- Mouse-transparent overlay with all the visuals (under the grid's move layer).
    overlay = CreateFrame("Frame", nil, root)
    overlay:SetAllPoints(root)
    overlay:EnableMouse(false)
    overlay:SetFrameLevel(root:GetFrameLevel() + 12)
    overlay:SetScript("OnUpdate", OnUpdate)

    local glow = overlay:CreateTexture(nil, "BACKGROUND", nil, -1)
    glow:SetTexture(WHITE)
    glow:Hide()
    overlay.glow = glow
    local edge = overlay:CreateTexture(nil, "BACKGROUND", nil, 0)
    edge:SetAllPoints()
    edge:SetTexture(WHITE)
    overlay.edge = edge
    local bg = overlay:CreateTexture(nil, "BORDER")
    bg:SetTexture(WHITE)
    overlay.bg = bg
    -- the icon of the spell that cures the next debuff
    local icon1 = overlay:CreateTexture(nil, "ARTWORK", nil, 0)
    icon1:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    overlay.icon1 = icon1
    -- red tint: the next player is out of range (like the action bars)
    local range = overlay:CreateTexture(nil, "ARTWORK", nil, 2)
    range:SetTexture(WHITE)
    range:SetVertexColor(1, 0.1, 0.1, 0.45)
    range:Hide()
    overlay.range = range
    local badge = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    badge:SetPoint("TOPLEFT", 3, -1)
    badge:SetText("!")
    badge:Hide()
    overlay.badge = badge

    ns.spotFrame = root
    ns.spotButton = button
    ns.spotOverlay = overlay
    if ns.LinkSpot then ns:LinkSpot() end
end

-- References from the key buttons to the button (out of combat; again when the
-- key buttons are created).
function ns:LinkSpot()
    if not button then return end
    for _, k in ipairs(ns.keyButtons or {}) do SecureHandlerSetFrameRef(k, "spot", button) end
end

-- Out of combat (Secure.lua): any click goes to this player, with this spell.
function ns:SetSpotAuto(unit, spell)
    if not button or InCombatLockdown() then return end
    button:SetAttribute("atd-autounit", unit)
    button:SetAttribute("atd-autospell", spell)
    button:SetAttribute("atd-stop", ns:StopCastingOn())
end

------------------------------------------------------------------------
-- Layout (out of combat)
------------------------------------------------------------------------
-- Grid.lua: position and size in the block, in whole screen pixels.
function ns:PlaceSpot(px, xN, yN, sizeN)
    if not root then return end
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", ns.gridFrame, "TOPLEFT", xN * px, -yN * px)
    root:SetSize(sizeN * px, sizeN * px)
    local edgeN = math.max(1, math.floor(sizeN / 24 + 0.5))
    local edge, glow = edgeN * px, (edgeN + 2) * px
    overlay.glow:ClearAllPoints()
    overlay.glow:SetPoint("TOPLEFT", overlay, "TOPLEFT", -glow, glow)
    overlay.glow:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", glow, -glow)
    for _, tex in ipairs({ overlay.bg, overlay.icon1, overlay.range }) do
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", overlay, "TOPLEFT", edge, -edge)
        tex:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -edge, edge)
    end
    shown.done = false
end

-- Visibility (out of combat).
local function DoLayout()
    if not Active() then
        root:Hide()
        ns:HideButtonTip()
        ns:UpdateGridVisuals() -- the full halo goes back to the next square
        return
    end
    root:Show()
    shown.done = false
    ns:UpdateSpot()
    ns:UpdateGridVisuals() -- the next square's halo or thin frame
end

-- Layout now or after combat.
function ns:LayoutSpot()
    if not root then return end
    ns:RunOOC("layout-spot", DoLayout)
end

-- /anti button on|off
function ns:SetSpotEnabled(on)
    ns.db.spot.enabled = on and true or false
    ns.Print(on and L.SPOT_ON or L.SPOT_OFF)
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:LayoutGrid() -- the block makes room for it, or gives it back
    ns:LayoutSpot()
end

------------------------------------------------------------------------
-- Live update (after every scan, in combat too)
------------------------------------------------------------------------
-- Sets an icon texture to a spell's icon.
local function SetIcon(tex, spell)
    tex:SetTexture((spell and ns.SpellIcon(spell)) or FALLBACK_ICON)
end

-- Grey: the first spell's icon, dim, like the idle squares (not usable now).
local function PaintGrey(alpha)
    local o = overlay
    SetIcon(o.icon1, ns:SlotSpell(1))
    o.icon1:SetVertexColor(1, 1, 1, 1)
    o.icon1:SetDesaturated(true)
    o.icon1:SetAlpha(alpha)
    o.icon1:Show()
    o.glow:Hide()
    o.range:Hide()
    o.edge:SetVertexColor(0, 0, 0, 0.5)
    o.bg:SetVertexColor(0, 0, 0, 0.3)
end

function ns:UpdateSpot()
    if not root or not root:IsShown() then return end
    local fighting = Fighting()
    local want = (not fighting) and ns.nextUnit or nil
    local st = want and ns.state[want]
    local aura, dispel = st and st.auraID, st and st.dispelName
    local far = (st and st.inRange == false) or false
    local incoming = Incoming()
    local idle = ns.IdleAlpha and ns.IdleAlpha() or 0.55
    local p = shown
    if p.done and p.want == want and p.fighting == fighting and p.aura == aura and p.dispel == dispel
        and p.far == far and p.incoming == incoming and p.spells == ns.spellsVersion and p.idle == idle then
        return
    end
    p.want, p.fighting, p.aura, p.dispel, p.far = want, fighting, aura, dispel, far
    p.incoming, p.spells, p.idle, p.done = incoming, ns.spellsVersion, idle, true
    p.lit = false

    local o = overlay
    if want and st then
        p.lit = true
        o.bg:SetVertexColor(0.05, 0.05, 0.05, 0.9)
        o.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        o.glow:Show()
        -- a fallback colour is painted again next scan
        if not ns:ApplyDebuffColor(o.edge, want, st) then p.done = false end
        SetIcon(o.icon1, ns:SpellForType(dispel) or ns:SlotSpell(1))
        o.icon1:SetVertexColor(1, 1, 1, 1)
        o.icon1:SetDesaturated(false)
        o.icon1:SetAlpha(1)
        o.icon1:Show()
        o.range:SetShown(far)
    else
        -- nothing to cure, or in combat: grey (the tooltip says which)
        PaintGrey(idle)
    end
    if incoming then
        local r, g, b = 1, 0.82, 0
        if incoming.t then r, g, b = ns.DebuffTypeColor(incoming.t) end
        o.badge:SetTextColor(r, g, b)
        o.badge:Show()
    else
        o.badge:Hide()
    end
    if not p.lit then o.glow:SetAlpha(1) end
end

-- The game blocked one of Antidote's actions: counted with the other failures
-- (/anti debug, /anti status).
local function Blocked(_, addon, func)
    if ns.SafeValue(addon) ~= ADDON then return end
    ns.Fail("ADDON_ACTION_BLOCKED", tostring(ns.SafeValue(func) or "?"))
end

-- Combat starts or ends: grey or lit again.
local function CombatChanged()
    shown.done = false
    if root then
        ns:UpdateSpot()
        ns:UpdateGridVisuals() -- halo on the next square in combat, thin frame out of it
    end
end

function ns:InitSpot()
    if root then return end
    CreateRoot()
    ns:On("ADDON_ACTION_BLOCKED", Blocked)
    ns:On("ADDON_ACTION_FORBIDDEN", Blocked)
    ns:On("PLAYER_REGEN_DISABLED", CombatChanged)
    ns:On("PLAYER_REGEN_ENABLED", CombatChanged)
    local cfg = ns.db.spot
    ns:LayoutGrid() -- places the button in the block
    ns:LayoutSpot()
    if cfg.enabled and not cfg.hintShown then
        cfg.hintShown = true
        ns.Print(L.BTN_FIRST_HINT)
    end
end
