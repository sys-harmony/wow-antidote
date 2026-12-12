-- Antidote - Colors: dispel type colours, painted even when the type is secret

local ADDON, ns = ...

local GetTypeColor = C_UnitAuras and C_UnitAuras.GetAuraDispelTypeColor

------------------------------------------------------------------------
-- Dispel type colours
------------------------------------------------------------------------
-- Dispel type IDs: the colour curve's x values.
local TYPE_IDS = { Magic = 1, Curse = 2, Disease = 3, Poison = 4, Enrage = 9, Bleed = 11 }
local FALLBACK_COLORS = {
    None = { 0.85, 0.85, 0.85 },
    Magic = { 0.20, 0.60, 1.00 },
    Curse = { 0.60, 0.00, 1.00 },
    Disease = { 0.60, 0.40, 0.00 },
    Poison = { 0.00, 0.60, 0.00 },
    Enrage = { 1.00, 0.30, 0.10 },
    Bleed = { 0.80, 0.00, 0.00 },
}

local GlobalColor -- defined below
-- r, g, b of a dispel type, for other files.
function ns.DebuffTypeColor(name) return GlobalColor(name) end
-- Colour of a dispel type (the game's, else ours).
function GlobalColor(name)
    local c = _G["DEBUFF_TYPE_" .. name:upper() .. "_COLOR"]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    local f = FALLBACK_COLORS[name]
    return f[1], f[2], f[3]
end

-- Colour curve for GetAuraDispelTypeColor (x = dispel type ID).
function ns.BuildDebuffCurve()
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then return nil end
    if curve.SetType and Enum and Enum.LuaCurveType then
        pcall(curve.SetType, curve, Enum.LuaCurveType.Step)
    end
    local okAll = pcall(function()
        local r, g, b = GlobalColor("None")
        curve:AddPoint(0, CreateColor(r, g, b, 1))
        for name, x in pairs(TYPE_IDS) do
            r, g, b = GlobalColor(name)
            curve:AddPoint(x, CreateColor(r, g, b, 1))
        end
    end)
    return okAll and curve or nil
end

-- The (possibly secret) colour goes straight to the widget (via pcall).
local function PaintTexture(texture, color) texture:SetVertexColor(color.r, color.g, color.b, 1) end
local function PaintText(fs, color) fs:SetTextColor(color.r, color.g, color.b, color.a) end

-- Paints the colour of the unit's first curable debuff. True: the colour is final
-- for that debuff; false: a fallback, paint again next time.
function ns:ApplyDebuffColor(texture, unit, s)
    s = s or ns.state[unit]
    if s and s.watched and s.dispelName then
        -- never-secret debuff: its type is known
        local r, g, b = GlobalColor(s.dispelName)
        texture:SetVertexColor(r, g, b, 1)
        return true
    end
    if ns.curve and GetTypeColor and s and s.auraID then
        local ok, color = pcall(GetTypeColor, unit, s.auraID, ns.curve)
        if not ok then ns.Fail("C_UnitAuras.GetAuraDispelTypeColor", color) end
        if ok and color then
            if pcall(PaintTexture, texture, color) then return true end
        end
    end
    -- No curve or aura gone: type colour if known, else gold.
    local c = s and s.dispelName and FALLBACK_COLORS[s.dispelName]
    if c then
        texture:SetVertexColor(c[1], c[2], c[3], 1)
    else
        texture:SetVertexColor(1, 0.82, 0, 1)
    end
    return false
end

------------------------------------------------------------------------
-- "Which key?" hints (two-spell classes): one curve per slot maps each type to
-- white, alpha 1 if that slot cures it. The (secret) result goes to SetTextColor,
-- so the right "1"/"2" shows without reading the type.
------------------------------------------------------------------------
function ns:BuildSlotCurves()
    ns.slotCurves = nil
    local s = ns.spells
    if not (s and s.slot1 and s.slot2) then return end
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return end
    local curves = {}
    for i = 1, 2 do
        local slot = s["slot" .. i]
        local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
        if not ok or not curve then return end
        if curve.SetType and Enum and Enum.LuaCurveType then
            pcall(curve.SetType, curve, Enum.LuaCurveType.Step)
        end
        local okAll = pcall(function()
            curve:AddPoint(0, CreateColor(1, 1, 1, 0))
            for name, x in pairs(TYPE_IDS) do
                curve:AddPoint(x, CreateColor(1, 1, 1, (slot.types and slot.types[name]) and 1 or 0))
            end
        end)
        if not okAll then return end
        curves[i] = curve
    end
    ns.slotCurves = curves
end

-- Shows a square's "1"/"2" hints (font strings): only the key that cures the
-- debuff stays visible. False: fallback used, paint again next time.
function ns:ApplySlotHints(hint1, hint2, unit, s)
    local curves = ns.slotCurves
    if not curves or not s or not s.curable then
        hint1:Hide()
        hint2:Hide()
        return true
    end
    if s.watched and s.dispelName then
        for i = 1, 2 do
            local fs = (i == 1) and hint1 or hint2
            local slot = ns.spells["slot" .. i]
            fs:SetTextColor(1, 1, 1, (slot and slot.types and slot.types[s.dispelName]) and 1 or 0)
            fs:Show()
        end
        return true
    end
    local allDone = true
    for i = 1, 2 do
        local fs = (i == 1) and hint1 or hint2
        local done = false
        if GetTypeColor and s.auraID then
            local ok, color = pcall(GetTypeColor, unit, s.auraID, curves[i])
            if ok and color then
                done = pcall(PaintText, fs, color)
            end
        end
        if not done then
            -- Fallback: the type is readable.
            local slot = ns.spells["slot" .. i]
            local covers = s.dispelName and slot and slot.types and slot.types[s.dispelName]
            fs:SetTextColor(1, 1, 1, covers and 1 or 0)
            allDone = false
        end
        fs:Show()
    end
    return allDone
end
