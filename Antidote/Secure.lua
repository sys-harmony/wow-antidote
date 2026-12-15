-- Antidote - Secure: the Antidote keys: hidden secure buttons for key bindings and macros
-- The Antidote keys: hidden SecureActionButtons for key bindings and macros.
-- A restricted snippet picks the unit before each cast:
--   0. cursor on the Quick dispel button: the key is a click on it: out of
--      combat the next player with the spell for their debuff; in combat, or with
--      nothing to cure, nothing is cast (the button is grey);
--   1. the grid square under the cursor (geometric test), or the one of your
--      target outside the group (Outside.lua);
--   2. out of combat only: the unit Antidote chose (attributes cannot change in combat);
--   3. fallback: [@mouseover,help,nodead], then [@target,help,nodead], in the
--      group or not; out of combat with the spell for their debuff.
-- An attackable (mind-controlled) group member gets nothing from keys 1 and 2.
-- With "stop my cast" on (atd-stop, Spells.lua), keys 1 and 2 run a macro:
-- /stopcasting, then the spell on the unit.
-- Key 3 is Ctrl-left click on a red square: the class answer (atd-charm, nil when
-- the player turned it off) on the attackable member of the square under the
-- cursor, tested at press time, so it works in combat too.

local ADDON, ns = ...
local L = ns.L

local PRE_CLICK = [=[
    self:SetAttribute("atd-cast", nil)
    local slot = self:GetAttribute("atd-slot") or 1
    local unit, spell
    if slot == 3 then
        spell = self:GetAttribute("atd-charm")
        if not spell then return false end
        for i = 1, self:GetAttribute("atd-nmuf") or 0 do
            local m = self:GetFrameRef("m" .. i)
            if m and m:IsVisible() and m:IsUnderMouse() then
                unit = m:GetAttribute("unit")
                break
            end
        end
        if not unit or not UnitExists(unit) or UnitIsDead(unit) or not PlayerCanAttack(unit) then return false end
        self:SetAttribute("unit", unit)
        self:SetAttribute("spell", spell)
        self:SetAttribute("type", "spell") -- the charm answer never stops your cast
        self:SetAttribute("atd-cast", unit)
        return
    end
    local quick = self:GetFrameRef("spot")
    if quick and quick:IsVisible() and quick:IsUnderMouse() then
        if PlayerInCombat() then return false end
        unit = self:GetAttribute("atd-autounit")
        spell = self:GetAttribute("atd-autospell")
        if not unit or not spell then return false end
    else
        local n = self:GetAttribute("atd-nmuf") or 0
        for i = 1, n do
            local m = self:GetFrameRef("m" .. i)
            if m and m:IsVisible() and m:IsUnderMouse() then
                unit = m:GetAttribute("unit")
                if unit then break end
            end
        end
        if not unit then
            local o = self:GetFrameRef("outside")
            if o and o:IsVisible() and o:IsUnderMouse() then unit = o:GetAttribute("unit") end
        end
        if not unit and not PlayerInCombat() then
            unit = self:GetAttribute("atd-autounit")
            if unit then spell = self:GetAttribute("atd-autospell") end
        end
        if not unit then
            local fallback = self:GetAttribute("atd-fallback")
            if fallback then unit = SecureCmdOptionParse(fallback) end
            -- read just before this press (KeyPreClick); never in combat, where it would be old
            if unit and not PlayerInCombat() then spell = self:GetAttribute("atd-spell-" .. unit) end
        end
    end
    if not unit or unit == "" or not UnitExists(unit) or UnitIsDead(unit) or UnitIsGhost(unit) then
        return false
    end
    if PlayerCanAttack(unit) then return false end
    spell = spell or self:GetAttribute("atd-spell" .. slot)
    if not spell then return false end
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
ns.PRE_CLICK_SNIPPET = PRE_CLICK

ns.keyButtons = {}
ns.mufRefs = 0

-- Key-binding buttons: fire on key down, like action buttons.
local BUTTON_NAMES = { "AntidoteButton", "AntidoteButton2", "AntidoteButton3" }
-- Macro buttons ("/click AntidoteMacro" on any action bar button). /click sends an
-- "up" click, so these ignore ActionButtonUseKeyDown and always fire on it.
local MACRO_NAMES = { "AntidoteMacro", "AntidoteMacro2", "AntidoteMacro3" }

-- Out of combat, before a press: the spell for what the person under the mouse, or
-- your target, has. They may be outside the group, where Antidote reads nobody.
local POINTED = { "mouseover", "target" }
local function KeyPreClick(self)
    ns.LogPreClick()
    if InCombatLockdown() then return end
    for _, unit in ipairs(POINTED) do self:SetAttribute("atd-spell-" .. unit, ns:SpellForUnit(unit)) end
end

-- Remembers the unit of a press that went through.
local function KeyPostClick(self, button, down)
    local unit = self:GetAttribute("atd-cast")
    ns:NoteCast(unit)
    ns.LogPress(self, self.logName, unit, self:GetAttribute("spell"), button, down)
end

-- Hidden secure button run by a key binding or a /click macro.
local function CreateKeyButton(name, slot, forMacro)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(2, 2)
    b:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -50, 50) -- off screen: never clicked with the mouse
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "spell")
    b:SetAttribute("atd-slot", slot)
    b:SetAttribute("atd-fallback", ns.db.fallback)
    b:SetAttribute("atd-charm", ns:CharmAnswer())
    if forMacro then b:SetAttribute("useOnKeyDown", false) end
    SecureHandlerWrapScript(b, "OnClick", b, PRE_CLICK)
    -- atd-cast: the unit of a press that went through (nil if cancelled), for the
    -- line-of-sight skip.
    b.logName = (forMacro and "macro" or "key") .. slot -- Log.lua
    b:HookScript("PreClick", KeyPreClick)
    b:HookScript("PostClick", KeyPostClick)
    b:Show()
    return b
end

-- Creates the key and macro buttons once.
function ns:InitSecure()
    if ns.keyButtons[1] then return end
    for slot, name in ipairs(BUTTON_NAMES) do
        ns.keyButtons[#ns.keyButtons + 1] = CreateKeyButton(name, slot, false)
    end
    for slot, name in ipairs(MACRO_NAMES) do
        ns.keyButtons[#ns.keyButtons + 1] = CreateKeyButton(name, slot, true)
    end
    if ns.LinkSpot then ns:LinkSpot() end
    ns:ApplySpellsToButtons()
end

-- /anti macro [2|3]: creates or updates the character macro that clicks the key button.
function ns:CreateAntidoteMacro(slot)
    slot = (slot == 2 or slot == 3) and slot or 1
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:RunOOC("macro" .. slot, function()
        local name = (slot == 1) and "Antidote" or ("Antidote" .. slot)
        local spell
        if slot == 3 then spell = ns:CharmSpell() else spell = ns:SlotSpell(slot) or ns:SlotSpell(1) end
        local body = (spell and ("#showtooltip " .. spell .. "\n") or "") .. "/click " .. MACRO_NAMES[slot]
        local index = GetMacroIndexByName and GetMacroIndexByName(name) or 0
        local ok
        if index and index > 0 then
            ok = pcall(EditMacro, index, name, "INV_MISC_QUESTIONMARK", body)
        else
            local okCreate, newIndex = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
            ok = okCreate and newIndex and true or false
        end
        ns.Print(ok and L.MACRO_DONE or L.MACRO_FAIL, name)
    end)
end

-- Grid squares: on an attackable (mind-controlled) member the game remaps the
-- click (SecureTemplates harmbutton), in combat too. Left and right clicks, with
-- any modifier, go to "noharm" (nothing); Shift-click still targets; Ctrl-left
-- click goes to "charm", the class answer (charm: nil when the player turned it
-- off). Middle click is not remapped: it targets.
function ns:SetCharmAttributes(b, charm)
    b:SetAttribute("*harmbutton1", "noharm")
    b:SetAttribute("*harmbutton2", "noharm")
    b:SetAttribute("shift-type-noharm", "target")
    b:SetAttribute("ctrl-harmbutton1", charm and "charm" or "noharm")
    b:SetAttribute("ctrl-type-charm", charm and "spell" or nil)
    b:SetAttribute("ctrl-spell-charm", charm)
end

-- Gives the key buttons a reference to each new grid square (out of combat).
function ns:RegisterSquare(index, square)
    for _, b in ipairs(ns.keyButtons) do
        SecureHandlerSetFrameRef(b, "m" .. index, square)
    end
    if index > ns.mufRefs then
        ns.mufRefs = index
        for _, b in ipairs(ns.keyButtons) do
            b:SetAttribute("atd-nmuf", index)
        end
    end
end

-- Pushes the detected spells into every secure button (queued in combat).
function ns:ApplySpellsToButtons()
    if not ns.protectedReady and not ns.keyButtons[1] then return end
    ns:RunOOC("apply-spells", function()
        local s1 = ns:SlotSpell(1)
        local s2 = ns:SlotSpell(2) or s1
        local charm = ns:CharmAnswer()
        local stop = ns:StopCastingOn()
        for _, b in ipairs(ns.keyButtons) do
            b:SetAttribute("atd-spell1", s1)
            b:SetAttribute("atd-spell2", s2)
            b:SetAttribute("atd-charm", charm)
            b:SetAttribute("atd-fallback", ns.db.fallback)
            b:SetAttribute("atd-stop", stop)
        end
        if ns.spotButton then ns.spotButton:SetAttribute("atd-stop", stop) end
        if ns.ApplySpellsToSquares then ns:ApplySpellsToSquares(s1, s2, charm) end
        ns.appliedAuto = nil -- forces the auto target to be set again
        ns:UpdateAutoTarget()
    end)
end

-- Out of combat: points the keys at the next unit, with the spell for its debuff.
function ns:UpdateAutoTarget()
    if InCombatLockdown() or not ns.keyButtons[1] then return end
    local unit, spell = nil, nil
    if ns.nextUnit then -- never a mind-controlled member (Scanner.lua)
        unit = ns.nextUnit
        local s = ns.state[unit]
        spell = ns:SpellForType(s and s.dispelName)
    end
    local key = (unit or "-") .. "|" .. (spell or "-")
    if key == ns.appliedAuto then return end
    ns.appliedAuto = key
    for _, b in ipairs(ns.keyButtons) do
        b:SetAttribute("atd-autounit", unit)
        b:SetAttribute("atd-autospell", spell)
    end
    -- the Quick dispel button too: out of combat any click goes there
    if ns.SetSpotAuto then ns:SetSpotAuto(unit, spell) end
end

------------------------------------------------------------------------
-- Key bindings
------------------------------------------------------------------------
function ns:BindingCommand(slot)
    return "CLICK " .. BUTTON_NAMES[slot] .. ":LeftButton"
end

-- Key bound to Antidote key 1, 2 or 3, for display.
function ns:GetBindingText(slot)
    local key = GetBindingKey(ns:BindingCommand(slot))
    if not key then return L.NOT_BOUND end
    return (GetBindingText and GetBindingText(key, "KEY_")) or key
end

-- /anti bind <KEY>: binds the key to Antidote key 1, 2 or 3 (character binding).
function ns:Bind(key, slot)
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:RunOOC("bind" .. slot, function()
        key = key:upper()
        local ok = SetBindingClick(key, BUTTON_NAMES[slot], "LeftButton")
        if ok then
            local set = GetCurrentBindingSet and GetCurrentBindingSet() or 1
            SaveBindings(set)
            ns.Print(L.BOUND, key, ({ L.BIND_SMART, L.BIND_SECOND, L.BIND_CHARM })[slot])
        else
            ns.Print(L.BIND_FAILED, key)
        end
    end)
end
