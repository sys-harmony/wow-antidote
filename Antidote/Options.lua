-- Antidote - Options: the options window, its widgets and the Esc > Options > AddOns entry

local ADDON, ns = ...
local L = ns.L

local WHITE = "Interface\\Buttons\\WHITE8X8"
local frame
local widgets = {}

------------------------------------------------------------------------
-- Options window: the game's standard frame with four tabs. Every label has a
-- fixed width and line count, so nothing overlaps.
------------------------------------------------------------------------
local W, H = 480, 536
local PAD = 12
local INNER = W - 15 - 2 * PAD -- inside the inset
local ROW = 22
local pages, tabs = {}, {}
local refreshers = {} -- run by ns:RefreshConfig()
local selectedTab = 1

-- Font string with a fixed width and line count.
local function Label(parent, text, font, width, lines)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    if width then fs:SetWidth(width) end
    if lines then
        if fs.SetMaxLines then fs:SetMaxLines(lines) end
        fs:SetWordWrap(lines > 1)
    end
    fs:SetText(text or "")
    return fs
end

-- Standard button.
-- Opens the game's key bindings page (Antidote's keys: AddOns > Antidote), out of
-- combat; this window closes so the game's one is in front.
function ns:OpenKeyBindings()
    if InCombatLockdown() then ns.Print(L.COMBAT_QUEUED) end
    ns:RunOOC("keybindings", function()
        if frame then frame:Hide() end
        local opened = false
        if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
            local ok, err = pcall(Settings.OpenToCategory, Settings.KEYBINDINGS_CATEGORY_ID)
            if not ok then ns.Fail("Settings.OpenToCategory", err) end
            opened = ok
        end
        if not opened and KeyBindingFrame_LoadUI then
            local ok, err = pcall(function()
                KeyBindingFrame_LoadUI()
                ShowUIPanel(KeyBindingFrame)
            end)
            if not ok then ns.Fail("KeyBindingFrame", err) end
            opened = ok
        end
        if not opened then ns.Print(L.CFG_KEYS_HELP) end
    end)
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Small < / > button.
local function ArrowButton(parent, up, onClick)
    local b = Button(parent, up and "^" or "v", 22, onClick)
    b:SetHeight(18)
    return b
end

-- Button that asks first: "Sure?", then a second click within 4 s acts.
local function ConfirmButton(parent, text, width, action)
    local b
    b = Button(parent, text, width, function()
        if b.armed then
            b.armed = nil
            b:SetText(text)
            action()
        else
            b.armed = true
            b:SetText(L.CFG_SURE)
            C_Timer.After(4, function()
                if b.armed then b.armed = nil b:SetText(text) end
            end)
        end
    end)
    return b
end

-- Checkbox bound to a getter and a setter.
local function Checkbox(parent, text, get, set, width)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    local fs = Label(cb, text, "GameFontHighlightSmall", (width or INNER) - 26, 1)
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.label = fs
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        ns:RefreshConfig()
    end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(get() and true or false) end
    return cb
end

-- Slider: label  [<] ====o==== [>]  value
local function Slider(parent, text, minV, maxV, step, get, set, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(INNER, 24)
    local label = Label(f, text, "GameFontHighlightSmall", 128, 1)
    label:SetPoint("LEFT", f, "LEFT", 0, 0)
    local s = CreateFrame("Slider", nil, f)
    -- Value on the slider's steps, within range.
    local function Snap(v)
        v = math.floor((v - minV) / step + 0.5) * step + minV
        return math.min(maxV, math.max(minV, v))
    end
    -- Sets the value (and the setting) if it changed.
    local function Apply(v)
        v = Snap(v)
        if v ~= f.value then
            f.value = v
            set(v)
        end
        f.updating = true
        s:SetValue(v)
        f.updating = false
        f.valueText:SetText(fmt and fmt(v) or tostring(v))
    end
    local minus = Button(f, "<", 22, function() Apply((f.value or get()) - step) end)
    minus:SetPoint("LEFT", f, "LEFT", 132, 0)
    if s.SetOrientation then s:SetOrientation("HORIZONTAL") end
    s:EnableMouse(true)
    s:SetSize(170, 16)
    if s.SetHitRectInsets then s:SetHitRectInsets(0, 0, -4, -4) end
    s:SetPoint("LEFT", minus, "RIGHT", 6, 0)
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE)
    track:SetVertexColor(0.3, 0.3, 0.3, 1)
    track:SetPoint("LEFT", s, "LEFT", 0, 0)
    track:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    track:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 0.82, 0, 1)
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    local plus = Button(f, ">", 22, function() Apply((f.value or get()) + step) end)
    plus:SetPoint("LEFT", s, "RIGHT", 6, 0)
    f.valueText = Label(f, "", "GameFontHighlightSmall", 46, 1)
    f.valueText:SetPoint("LEFT", plus, "RIGHT", 6, 0)
    s:SetScript("OnValueChanged", function(_, v)
        if not f.updating then Apply(v) end
    end)
    f.slider, f.minus, f.plus, f.Apply = s, minus, plus, Apply
    refreshers[#refreshers + 1] = function()
        f.value = Snap(get())
        f.updating = true
        s:SetValue(f.value)
        f.updating = false
        f.valueText:SetText(fmt and fmt(f.value) or tostring(f.value))
    end
    return f
end

-- Vertical stacking inside a tab page.
local function Put(page, widget, height, x)
    widget:SetPoint("TOPLEFT", page, "TOPLEFT", x or 0, page.y)
    page.y = page.y - height
end

-- Section title.
local function Header(page, text, gap)
    page.y = page.y - (gap or 6)
    local h = Label(page, text, "GameFontNormal", INNER, 1)
    Put(page, h, 18)
    return h
end

-- Paragraph of help text.
local function Text(page, text, lines, font)
    local fs = Label(page, text, font or "GameFontHighlightSmall", INNER, lines or 1)
    fs:SetHeight(13 * (lines or 1))
    Put(page, fs, 13 * (lines or 1) + 3)
    return fs
end

-- The widget kit and the layout, for OptionsTabs.lua (which adds O.BUILDERS).
local O = { Label = Label, Button = Button, ArrowButton = ArrowButton, ConfirmButton = ConfirmButton,
    Checkbox = Checkbox, Slider = Slider, Put = Put, Header = Header, Text = Text,
    WHITE = WHITE, INNER = INNER, ROW = ROW, widgets = widgets, refreshers = refreshers }
ns.options = O

------------------------------------------------------------------------
-- The frame
------------------------------------------------------------------------
local TAB_KEYS = { "CFG_TAB_PRIORITIES", "CFG_TAB_IGNORE", "CFG_TAB_DISPLAY", "CFG_TAB_CHARACTER" }

-- Shows tab i.
local function ShowTab(i)
    selectedTab = i
    for j, page in ipairs(pages) do page:SetShown(j == i) end
    if PanelTemplates_SetTab then
        pcall(PanelTemplates_SetTab, frame, i)
    end
    ns:RefreshConfig()
end
ns.ShowConfigTab = function(_, i) ShowTab(i) end

-- The options window (built on first open).
local function BuildFrame()
    frame = CreateFrame("Frame", "AntidoteConfig", UIParent, "ButtonFrameTemplate")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    -- standard look: no portrait, no bottom bar
    for _, fn in ipairs({ ButtonFrameTemplate_HidePortrait, ButtonFrameTemplate_HideAttic, ButtonFrameTemplate_HideButtonBar }) do
        if fn then pcall(fn, frame) end
    end
    local title = L.TITLE .. "  |cff888888v" .. ns.VERSION .. "|r"
    if frame.SetTitle then
        pcall(frame.SetTitle, frame, title)
    else
        local t = Label(frame, title, "GameFontNormal")
        t:SetPoint("TOP", frame, "TOP", 0, -5)
    end
    -- Esc closes it
    if UISpecialFrames then table.insert(UISpecialFrames, "AntidoteConfig") end

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", frame, "TOPLEFT", 9 + PAD, -24 - PAD + 2)
    content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6 - PAD, 4 + PAD)
    widgets.syncNote = Label(frame, "", "GameFontHighlightSmall", 220, 1)
    widgets.syncNote:SetJustifyH("RIGHT")
    widgets.syncNote:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -5)
    widgets.syncNote:SetTextColor(1, 0.82, 0.1)

    for i, key in ipairs(TAB_KEYS) do
        local page = CreateFrame("Frame", nil, content)
        page:SetAllPoints(content)
        page.y = 0
        page:Hide()
        O.BUILDERS[i](page)
        pages[i] = page
        local tab = CreateFrame("Button", "AntidoteConfigTab" .. i, frame, "PanelTabButtonTemplate")
        tab:SetID(i)
        tab:SetText(L[key])
        tab:SetScript("OnClick", function(self) ShowTab(self:GetID()) end)
        -- no GameTooltip on our tabs (it can be tainted)
        tab:SetScript("OnEnter", nil)
        tab:SetScript("OnLeave", nil)
        if i == 1 then tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2) end
        tabs[i] = tab
    end
    frame.Tabs = frame.Tabs or tabs
    if PanelTemplates_SetNumTabs then
        pcall(PanelTemplates_SetNumTabs, frame, #tabs)
    else
        for i = 2, #tabs do tabs[i]:SetPoint("TOPLEFT", tabs[i - 1], "TOPRIGHT", 3, 0) end
    end
    widgets.tabs, widgets.pages = tabs, pages
    frame:HookScript("OnShow", function() ShowTab(selectedTab) end)
end

-- Every widget shows the current settings again.
function ns:RefreshConfig()
    if not frame then return end
    local source = ns.RaidRulesSource and ns:RaidRulesSource()
    widgets.syncNote:SetText(source and L.CFG_SYNC_NOTE:format(source) or "")
    for _, fn in ipairs(refreshers) do
        local ok, err = pcall(fn)
        if not ok then geterrorhandler()(err) end
    end
end

-- Opens or closes the options window.
function ns:ToggleConfig(show)
    if not frame then BuildFrame() end
    if show == nil then show = not frame:IsShown() end
    frame:SetShown(show)
end

ns.configWidgets = widgets

------------------------------------------------------------------------
-- Esc > Options > AddOns entry (a small canvas with a button)
------------------------------------------------------------------------
-- The page's button: opens Antidote's window and closes the game's settings
-- panel, which is large and would hide the block.
local function OpenFromSettings()
    if InCombatLockdown() then
        ns:ToggleConfig(true) -- leave the game's panel alone in combat
        return
    end
    ns:ToggleConfig(true)
    local panel = SettingsPanel
    if panel and panel.IsShown and panel:IsShown() then
        local ok, err = pcall(HideUIPanel, panel)
        if not ok then ns.Fail("HideUIPanel", err) end
    end
end

local function RegisterSettingsCategory()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local canvas = CreateFrame("Frame")
    local t = Label(canvas, L.TITLE, "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    local d = Label(canvas, L.SETTINGS_DESC, "GameFontHighlight", 520, 3)
    d:SetPoint("TOPLEFT", 16, -44)
    local b = Button(canvas, L.CFG_OPEN, 260, OpenFromSettings)
    b:SetPoint("TOPLEFT", 16, -100)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, canvas, L.TITLE)
    if not ok then ns.Fail("Settings.RegisterCanvasLayoutCategory", category) end
    if ok and category then
        pcall(Settings.RegisterAddOnCategory, category)
    end
end

-- Refreshes the options window if it is open.
function ns:RefreshConfigIfShown()
    if frame and frame:IsShown() then ns:RefreshConfig() end
end

ns.RegisterSettingsCategory = RegisterSettingsCategory -- called by Config.lua
