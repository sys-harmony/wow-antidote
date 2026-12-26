-- Minimal WoW API mock for testing Antidote outside the game (Lua 5.1).
-- Emulates: frames/regions, protected frames + combat lockdown blocking,
-- secret values (opaque objects that explode when misused), units, auras,
-- spells, secure handler wrap/frame refs, a restricted snippet runner.

local M = {}
_G.MOCK = M

M.errors = {}
M.blocked = {}
M.printed = {}
M.time = 0
M.inCombat = false
M.locale = "frFR"

------------------------------------------------------------------------
-- Secret values
------------------------------------------------------------------------
local secretMT = {}
local function boom(op) return function() error("SECRET MISUSE: " .. op, 2) end end
secretMT.__index = boom("index")
secretMT.__newindex = boom("newindex")
secretMT.__call = boom("call")
secretMT.__concat = boom("concat")
secretMT.__add = boom("arith")
secretMT.__sub = boom("arith")
secretMT.__mul = boom("arith")
secretMT.__div = boom("arith")
secretMT.__unm = boom("arith")
secretMT.__lt = boom("compare")
secretMT.__le = boom("compare")
secretMT.__eq = boom("compare")
secretMT.__tostring = function() return "<secret>" end
function M.secret(v)
    local s = setmetatable({}, secretMT)
    rawset(s, "\0v", v) -- never read by addon code
    return s
end
-- What issecretvalue was asked about (see M.fire: event tables in combat).
local askedSecrets = setmetatable({}, { __mode = "k" })
function issecretvalue(v)
    local secret = type(v) == "table" and getmetatable(v) == secretMT
    if secret then askedSecrets[v] = true end
    return secret
end
function canaccessvalue(v) return not issecretvalue(v) end
local function reveal(v) if issecretvalue(v) then return rawget(v, "\0v") end return v end
M.reveal = reveal

------------------------------------------------------------------------
-- Basics
------------------------------------------------------------------------
function GetTime() return M.time end
-- wall clock (saved timestamps) and dates, as in WoW
M.clock = 1700000000
function time() return M.clock + math.floor(M.time) end
function date(fmt) return os.date(fmt, time()) end
-- the instance you are in (8th value), and instance names
M.instanceID = 0
M.zoneNames = {}
function GetInstanceInfo() return "World", "none", 0, "", 5, 0, false, M.instanceID end
function GetRealZoneText(id) return M.zoneNames[id] or "" end
ChatFontNormal = {}
function GetLocale() return M.locale end
function InCombatLockdown() return M.inCombat end
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end M.printed[#M.printed + 1] = table.concat(t, " ") end
function geterrorhandler() return function(e) M.errors[#M.errors + 1] = tostring(e) end end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
function CopyTable(t) local c = {} for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end return c end
strlower, strupper = string.lower, string.upper
-- sounds: every call is logged; a missing file does not play (like the client)
M.sounds = {}
M.missingFiles = {}
function PlaySound(id, channel)
    M.lastSound, M.lastSoundChannel = id, channel
    M.sounds[#M.sounds + 1] = { kit = id, channel = channel }
    return true, 1
end
function PlaySoundFile(file, channel)
    M.sounds[#M.sounds + 1] = { file = file, channel = channel }
    if M.missingFiles[file] then return false end
    return true, 2
end
SOUNDKIT = { MAP_PING = 3175, ALARM_CLOCK_WARNING_3 = 12889, RAID_WARNING = 8959 }
RAID_CLASS_COLORS = setmetatable({}, { __index = function(_, k) return { r = 0.5, g = 0.5, b = 0.5 } end })
M.addons = {}
C_AddOns = {
    GetAddOnMetadata = function(_, key) if key == "Version" then return "1.0.0-test" end end,
    DoesAddOnExist = function(name) return M.addons[name] ~= nil end,
    IsAddOnLoaded = function(name) return M.loadedAddons[name] == true end,
    LoadAddOn = function(name) M.loadedAddons[name] = true return true end,
}
M.loadedAddons = {}
M.encounter = false
function IsEncounterInProgress() return M.encounter end
M.cvars = {}
C_CVar = { GetCVarBool = function(name) local v = M.cvars[name] if v == nil then return true end return v end }
M.alt = false
function IsAltKeyDown() return M.alt end
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, LuaCurveType = { Linear = 0, Step = 1 },
    AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
    SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, AddOnMessageLockdown = 11 } }

-- addon channel
M.sent = {}
M.chatRestricted = false
C_ChatInfo = {}
function C_ChatInfo.RegisterAddonMessagePrefix(p) M.prefix = p return true end
function C_ChatInfo.SendAddonMessage(prefix, msg, chatType, target)
    assert(type(msg) == "string" and #msg <= 255, "addon message longer than 255 bytes")
    if M.chatRestricted then return 11 end
    table.insert(M.sent, { prefix = prefix, msg = msg, chatType = chatType, target = target })
    return 0
end
C_RestrictedActions = {}
function C_RestrictedActions.IsAddOnRestrictionActive(kind) return kind == 5 and M.chatRestricted or false end
function Ambiguate(name) return (name:gsub("%-.*$", "")) end
LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE = 1, 2
GameTooltip = setmetatable({}, { __index = function() return function() end end })

C_Timer = { tickers = {} }
function C_Timer.NewTicker(interval, fn)
    local t = { interval = interval, fn = fn, acc = 0, cancelled = false }
    function t:Cancel() self.cancelled = true end
    C_Timer.tickers[#C_Timer.tickers + 1] = t
    return t
end
function C_Timer.After(d, fn) local t; t = C_Timer.NewTicker(d, function() t:Cancel() fn() end) end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
local frames = {}
M.frames = frames
local named = {}
local eventFrames = {}

local PROTECTED_METHODS = {
    Show = true, Hide = true, SetShown = true, SetPoint = true, ClearAllPoints = true, SetAllPoints = true,
    SetSize = true, SetWidth = true, SetHeight = true, SetScale = true, SetAttribute = true, SetFrameLevel = true,
    SetFrameStrata = true, EnableMouse = true, RegisterForClicks = true, SetParent = true, StartMoving = true,
    SetID = true, SetHitRectInsets = true, Raise = true, Lower = true,
}

local function isProtected(f)
    if f._protected then return true end
    for _, c in ipairs(f._children) do
        if isProtected(c) then return true end
    end
    return false
end
M.isProtected = isProtected

local Region = {}
Region.__index = Region
function Region:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Region:ClearAllPoints() self._points = {} end
function Region:SetAllPoints(rel) self._points = { { "ALL", rel } } end
function Region:SetSize(w, h) self._w, self._h = w, h end
function Region:SetWidth(w) self._w = w end
function Region:SetHeight(h) self._h = h end
function Region:GetWidth() return self._w or 0 end
function Region:GetHeight()
    if self._h then return self._h end
    if self._lines then return 10 + 14 * #self._lines end -- a tooltip: about 14 px a line
    return 0
end
function Region:Show() self._shown = true end
function Region:Hide() self._shown = false end
function Region:SetShown(v) if issecretvalue(v) then error("SetShown secret from tainted code") end self._shown = v and true or false end
function Region:IsShown() return self._shown end
function Region:SetAlpha(a) if issecretvalue(a) then error("alpha secret") end self._alpha = a end
function Region:GetAlpha() return self._alpha or 1 end
-- textures
function Region:SetTexture(t) self._texture = t end
function Region:SetColorTexture(...) self._color = { ... } end
function Region:SetVertexColor(r, g, b, a)
    self._vc = { r, g, b, a }
    self._secretColor = issecretvalue(r) or issecretvalue(g) or issecretvalue(b)
end
function Region:SetDrawLayer() end
function Region:SetTexCoord() end
-- font strings
function Region:SetText(t) if issecretvalue(t) then self._secretText = true else self._text = t end end
function Region:GetText() return self._text end
-- rough font metrics: ~5.5 px per character (GameFontNormalSmall)
function Region:GetStringWidth() return self._text and (#self._text * 5.5) or 0 end
function Region:GetUnboundedStringWidth() return self:GetStringWidth() end
function Region:SetTextColor(r, g, b, a)
    self._tc = { r, g, b, a }
    self._secretTextColor = issecretvalue(r) or issecretvalue(a)
end
function Region:SetJustifyH() end
function Region:SetJustifyV() end
function Region:SetWordWrap() end
function Region:SetFormattedText(f, ...) self._text = f:format(...) end
function Region:SetAtlas(a) self._atlas = a end
function Region:SetDesaturated(v) self._desat = v end
function Region:SetMaxLines(n) self._maxLines = n end
function Region:SetNonSpaceWrap() end
function Region:GetStringHeight() return 12 end
function Region:IsTruncated() return false end

local function NewRegion(kind, parent)
    local r = setmetatable({ _kind = kind, _points = {}, _shown = true, _parent = parent }, Region)
    return r
end

local Frame = {}
Frame.__index = function(t, k)
    local v = Frame[k]
    if v ~= nil then return v end
    return nil
end

local function guard(self, method)
    if M.inCombat and PROTECTED_METHODS[method] and isProtected(self) then
        local msg = "ADDON_ACTION_BLOCKED: " .. (self._name or self._kind) .. ":" .. method
        M.blocked[#M.blocked + 1] = msg
        return false
    end
    return true
end

for name, fn in pairs(Region) do
    if name ~= "__index" then
        Frame[name] = function(self, ...)
            if not guard(self, name) then return end
            return fn(self, ...)
        end
    end
end

function Frame:IsVisible()
    local f = self
    while f do
        if not f._shown then return false end
        f = f._parent
    end
    return true
end
function Frame:GetName() return self._name end
function Frame:CreateTexture(_, layer) local r = NewRegion("Texture", self) r._layer = layer return r end
function Frame:CreateFontString(_, layer) local r = NewRegion("FontString", self) r._layer = layer return r end
function Frame:SetScript(script, fn) self._scripts[script] = fn end
function Frame:GetScript(script) return self._scripts[script] end
function Frame:HookScript(script, fn) local old = self._scripts[script] self._scripts[script] = function(...) if old then old(...) end fn(...) end end
function Frame:RegisterEvent(e) eventFrames[self] = true self._events[e] = true end
function Frame:UnregisterEvent(e) self._events[e] = nil end
function Frame:RegisterUnitEvent(e) self:RegisterEvent(e) end
function Frame:SetAttribute(k, v)
    if not guard(self, "SetAttribute") then return end
    if issecretvalue(v) then error("SetAttribute with a secret value") end
    self._attrs[k] = v
end
function Frame:GetAttribute(k) return self._attrs[k] end
function Frame:RegisterForClicks(...) if not guard(self, "RegisterForClicks") then return end self._clicks = { ... } end
function Frame:RegisterForDrag() end
function Frame:SetMovable() end
function Frame:SetClampedToScreen() end
function Frame:SetFrameStrata(s) if not guard(self, "SetFrameStrata") then return end self._strata = s end
function Frame:SetFrameLevel(l) if not guard(self, "SetFrameLevel") then return end self._level = l end
function Frame:GetFrameLevel() return self._level or 1 end
function Frame:EnableMouse(v) if not guard(self, "EnableMouse") then return end self._mouse = v end
-- like the game: a scale of 0 or less is an error ("Scale must be > 0")
function Frame:SetScale(s)
    if type(s) ~= "number" or s <= 0 then error("Frame:SetScale(): Scale must be > 0", 2) end
    if not guard(self, "SetScale") then return end
    self._scale = s
end
function Frame:StartMoving() if not guard(self, "StartMoving") then return end end
function Frame:StopMovingOrSizing() end
function Frame:GetPoint(i) local p = self._points[i or 1] if p then return p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0 end end
function Frame:SetClipsChildren(v) if issecretvalue(v) then error("secret clip") end self._clips = v and true or false end
function Frame:IsMouseOver() return M.mouseOver == self end
-- screen geometry: a 1080p screen; UIParent at the default UI scale (768 / 1080)
M.screen = { 1920, 1080 }
function GetPhysicalScreenSize() return M.screen[1], M.screen[2] end
function Frame:GetEffectiveScale()
    local s, f = 1, self
    while f do s = s * (f._scale or 1) f = f._parent end
    return s
end
function Frame:GetScale() return self._scale or 1 end
-- tests set _left/_top to say where a frame is on screen (nil = not laid out yet)
function Frame:GetLeft() return self._left end
function Frame:GetTop() return self._top end
function Frame:SetNormalTexture() end
function Frame:SetPushedTexture() end
function Frame:SetDisabledTexture() end
function Frame:SetHighlightTexture() end
function Frame:LockHighlight() end
function Frame:UnlockHighlight() end
function Frame:SetEnabled(v) self._enabled = v end
function Frame:SetChecked(v) self._checked = v end
function Frame:GetChecked() return self._checked end
function Frame:SetText(t) self._text = t end
function Frame:SetToplevel() end
function Frame:SetID(id) self._id = id end
function Frame:GetID() return self._id or 0 end
function Frame:Enable() self._enabled = true end
function Frame:Disable() self._enabled = false end
function Frame:IsEnabled() return self._enabled ~= false end
function Frame:GetRight() return self._left and (self._left + (self._w or 0)) end
function Frame:GetCenter() if self._left then return self._left + (self._w or 0) / 2, (self._top or 0) - (self._h or 0) / 2 end return 700, 500 end
function Frame:ClearLines() self._lines = {} end
function Frame:AddDoubleLine(a, b) self._lines = self._lines or {} self._lines[#self._lines + 1] = tostring(a) .. " | " .. tostring(b) end
function Frame:NumLines() return #(self._lines or {}) end
-- edit boxes
function Frame:SetAutoFocus() end
function Frame:ClearFocus() self._focus = false end
function Frame:SetFocus() self._focus = true end
function Frame:SetMaxLetters() end
function Frame:SetMultiLine(v) self._multiLine = v end
function Frame:SetFontObject() end
function Frame:HighlightText() self._highlighted = true end
function Frame:SetScrollChild(c) self._scrollChild = c end
-- sliders
function Frame:SetOrientation() end
function Frame:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Frame:GetMinMaxValues() return self._min, self._max end
function Frame:SetValueStep(v) self._step = v end
function Frame:SetObeyStepOnDrag() end
function Frame:SetThumbTexture(t) self._thumb = t end
function Frame:SetValue(v)
    if self._min then v = math.max(self._min, math.min(self._max, v)) end
    local changed = v ~= self._value
    self._value = v
    local fn = self._scripts.OnValueChanged
    if changed and fn then fn(self, v, true) end
end
function Frame:GetValue() return self._value end
function Frame:SetOwner(owner) self._owner = owner self._lines = {} end
function Frame:AddLine(text) self._lines = self._lines or {} self._lines[#self._lines + 1] = text end
-- GameTooltip:SetUnitDebuff: the game writes the index-th matching debuff (in
-- combat too: the addon never reads it). Defined after auraMatches (M.TooltipDebuff).
function Frame:SetUnitDebuff(unit, index, filter)
    if M.noSetUnitDebuff then error("no SetUnitDebuff") end
    self._lines = {}
    self._gameDebuff = { unit = unit, index = index, filter = filter }
    local a = M.TooltipDebuff and M.TooltipDebuff(unit, index, filter)
    if a then self._lines[1] = "game:" .. (a.name or ("Aura" .. a.id)) end
end
function Frame:GetAlpha() return self._alpha or 1 end
function Frame:Click(button, down)
    -- like the engine: PreClick, OnClick, PostClick
    for _, script in ipairs({ "PreClick", "OnClick", "PostClick" }) do
        local fn = self._scripts[script]
        if fn then fn(self, button or "LeftButton", down) end
    end
end
M.cursor = { 500, 400 }
function GetCursorPosition() return M.cursor[1], M.cursor[2] end

function CreateFrame(kind, name, parent, template)
    local f = setmetatable({
        _kind = kind, _name = name, _parent = parent, _children = {}, _points = {}, _shown = true,
        _attrs = {}, _scripts = {}, _events = {}, _template = template,
    }, Frame)
    if template and template:find("Secure") then f._protected = true end
    if kind == "AuraContainer" then
        if not M.engineEnabled then error("CreateFrame: unknown frame type 'AuraContainer'") end
        M.MakeAuraContainer(f)
    end
    if template and template:find("SecureActionButtonTemplate") then
        f._scripts.OnClick = function(self, button, down)
            -- emulate SecureActionButton_OnClick's key-down logic
            local useOnKeyDown = self._attrs.useOnKeyDown
            if useOnKeyDown == nil then useOnKeyDown = M.cvarKeyDown end
            local clickAction = (down and useOnKeyDown) or (not down and not useOnKeyDown)
            if not clickAction then return end
            -- like SecureTemplates: modified attributes, harmbutton/helpbutton remap
            local attrs = self._attrs
            local function Suffix(b)
                if b == "LeftButton" or b == nil then return "1" elseif b == "RightButton" then return "2"
                elseif b == "MiddleButton" then return "3" end
                return "-" .. tostring(b)
            end
            local function Lookup(name, suffix)
                local prefix = (M.ctrl and "ctrl-" or "") .. (M.shift and "shift-" or "")
                for _, k in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name, "*" .. name, name }) do
                    if attrs[k] ~= nil then return attrs[k] end
                end
            end
            local suffix = Suffix(button)
            local unit = Lookup("unit", suffix)
            if unit then
                local virtual
                if UnitCanAttack("player", unit) then virtual = Lookup("harmbutton", suffix)
                elseif UnitCanAssist("player", unit) then virtual = Lookup("helpbutton", suffix) end
                if virtual then
                    suffix = "-" .. virtual
                    unit = Lookup("unit", suffix)
                end
            end
            M.secureClicks[#M.secureClicks + 1] = { frame = self, button = button, down = down,
                unit = unit, spell = Lookup("spell", suffix), type = Lookup("type", suffix),
                macro = Lookup("macrotext", suffix) }
        end
    end
    if M.inCombat and f._protected then
        M.blocked[#M.blocked + 1] = "ADDON_ACTION_BLOCKED: CreateFrame(" .. tostring(template) .. ")"
    end
    if parent then parent._children[#parent._children + 1] = f end
    frames[#frames + 1] = f
    if name then named[name] = f; _G[name] = f end
    return f
end
M.secureClicks = {}
M.cvarKeyDown = true
M.macros = {}
function GetMacroIndexByName(name) for i, m in ipairs(M.macros) do if m.name == name then return i end end return 0 end
function CreateMacro(name, icon, body, perChar) if M.inCombat then error("blocked") end M.macros[#M.macros + 1] = { name = name, body = body } return #M.macros end
function EditMacro(i, name, icon, body) M.macros[i] = { name = name, body = body } return i end

UIParent = CreateFrame("Frame", "UIParent")
UIParent._scale = 768 / 1080
UIParent._w, UIParent._h = 1920 * 1080 / 768, 768
Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap._w, Minimap._h = 140, 140
UISpecialFrames = {}
function GetRealmName() return M.realm or "Forever" end
-- game build: a new one asks for the decurse button's click test again
function GetBuildInfo() return "1.60.1", M.build or "71139", "Nov 13 2026", 16001 end
M.shift = false

-- In combat, the tables that come with an event (UNIT_AURA's updateInfo...) are secret,
-- all fields together: M.fire fails when addon code read some without testing any with
-- issecretvalue (a plain "if" on a secret errors only in the game).
local function secretFields(t, reads)
    return setmetatable({}, {
        __index = function(_, k)
            if t[k] == nil then return nil end
            local s = M.secret(t[k])
            reads[#reads + 1] = { k, s }
            return s
        end,
        __newindex = boom("newindex"),
    })
end
function M.fire(event, ...)
    if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then M.resolveDrivers() end
    if event == "UNIT_AURA" then M.EngineRefreshAll() end -- the game's containers react first
    local n, args, reads = select("#", ...), { ... }, {}
    if M.inCombat then
        for i = 1, n do
            if type(args[i]) == "table" and not issecretvalue(args[i]) then
                reads[i] = {}
                args[i] = secretFields(args[i], reads[i])
            end
        end
    end
    for f in pairs(eventFrames) do
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, unpack(args, 1, n)) end
    end
    for _, list in pairs(reads) do
        local fields, asked = {}, false
        for _, r in ipairs(list) do
            fields[#fields + 1] = tostring(r[1])
            asked = asked or askedSecrets[r[2]] == true
        end
        if #fields > 0 and not asked then
            error(("SECRET MISUSE: %s: field %s read in combat without issecretvalue"):format(event, table.concat(fields, ", ")), 2)
        end
    end
end

function M.advance(dt)
    M.time = M.time + dt
    M.resolveDrivers() -- the game looks again every 0.2 s
    for _, f in ipairs(frames) do
        local fn = f._scripts.OnUpdate
        if fn then fn(f, dt) end
    end
    for _, t in ipairs(C_Timer.tickers) do
        if not t.cancelled then
            t.acc = t.acc + dt
            while t.acc >= t.interval and not t.cancelled do
                t.acc = t.acc - t.interval
                t.fn(t)
            end
        end
    end
end

------------------------------------------------------------------------
-- Secure handlers + restricted snippet runner
------------------------------------------------------------------------
M.wraps = {}
function SecureHandlerWrapScript(frame, script, header, pre, post)
    if M.inCombat then M.blocked[#M.blocked + 1] = "ADDON_ACTION_BLOCKED: SecureHandlerWrapScript" return end
    assert(isProtected(header) and header._protected, "Header frame must be explicitly protected")
    M.wraps[#M.wraps + 1] = { frame = frame, script = script, header = header, pre = pre }
    local orig = frame._scripts[script]
    frame._scripts[script] = function(self, button, down)
        local newbutton = M.runSnippet(pre, self, button, down)
        if newbutton == false then M.cancelled = (M.cancelled or 0) + 1 return end
        if orig then orig(self, button, down) end
    end
end
function SecureHandlerSetFrameRef(frame, label, ref)
    if M.inCombat then M.blocked[#M.blocked + 1] = "ADDON_ACTION_BLOCKED: SecureHandlerSetFrameRef" return end
    frame._attrs["frameref-" .. label] = ref
end

local function Handle(f)
    if not f then return nil end
    local h = {}
    function h:GetAttribute(k) return f._attrs[k] end
    function h:SetAttribute(k, v) f._attrs[k] = v end -- secure context: allowed in combat
    function h:GetFrameRef(label) return Handle(f._attrs["frameref-" .. label]) end
    function h:IsVisible() return f:IsVisible() end
    function h:IsShown() return f._shown end
    -- geometric test: the frame itself, or one laid over the frame the mouse is on
    function h:IsUnderMouse()
        if M.cursorOver == f then return true end
        local p = f._points[1]
        return M.mouseOver ~= nil and (M.mouseOver == f or (p and p[1] == "ALL" and p[2] == M.mouseOver)) or false
    end
    return h
end

-- Mock of SecureCmdOptionParse for "[@mouseover,help,nodead] mouseover; [@target,help,nodead] target"
-- The secure state driver's conditions, enough for "[@target,help,nodead,noparty] show; hide".
local function DriverParse(s)
    for clause in s:gmatch("[^;]+") do
        local cond, action = clause:match("^%s*%[(.-)%]%s*(%S+)%s*$")
        if not cond then return clause:match("^%s*(%S+)%s*$") end
        local unit = cond:match("@(%w+)") or "target"
        local holds = {
            combat = M.inCombat, exists = UnitExists(unit),
            help = UnitExists(unit) and UnitCanAssist("player", unit), dead = UnitIsDeadOrGhost(unit),
            party = UnitPlayerOrPetInParty(unit), raid = UnitPlayerOrPetInRaid(unit),
        }
        local ok = true
        for word in cond:gmatch("[^,]+") do
            if not word:find("^@") then
                local no = holds[word] == nil and word:match("^no(%a+)$")
                assert(holds[word] ~= nil or holds[no] ~= nil, "state driver: unknown condition " .. word)
                if no then ok = ok and not holds[no] else ok = ok and holds[word] end
            end
        end
        if ok then return action end
    end
end
-- SecureStateDriver.lua: on "visibility" only show and hide act, in combat too.
M.drivers = {}
local function ResolveDriver(frame)
    local v = DriverParse(M.drivers[frame])
    if v == "show" then frame._shown = true elseif v == "hide" then frame._shown = false end
end
function M.resolveDrivers() for frame in pairs(M.drivers) do ResolveDriver(frame) end end
function RegisterStateDriver(frame, state, values)
    if M.inCombat then M.blocked[#M.blocked + 1] = "ADDON_ACTION_BLOCKED: RegisterStateDriver" return end
    assert(state == "visibility", "only visibility is emulated")
    M.drivers[frame] = values
    ResolveDriver(frame)
end
function UnregisterStateDriver(frame)
    if M.inCombat then M.blocked[#M.blocked + 1] = "ADDON_ACTION_BLOCKED: UnregisterStateDriver" return end
    M.drivers[frame] = nil
end

local function OptionParse(s)
    for clause in s:gmatch("[^;]+") do
        local cond, action = clause:match("%[(.-)%]%s*(%S+)")
        if cond then
            local unit = cond:match("@(%w+)")
            local u = M.units[unit == "mouseover" and M.mouseoverUnit or unit == "target" and M.targetUnit or unit]
            if u and u.friendly and not u.dead then return action end
        end
    end
    return nil
end

function M.runSnippet(body, frame, button, down)
    local env = {
        PlayerInCombat = function() return M.inCombat end,
        PlayerCanAttack = function(u) local x = M.resolve(u) return x and x.hostile or false end,
        SecureCmdOptionParse = OptionParse,
        UnitExists = function(u) return UnitExists(u) end,
        UnitIsDead = function(u) local x = M.resolve(u) return x and x.dead or false end,
        UnitIsGhost = function() return false end,
    }
    local fn = assert(loadstring("local self, button, down = ...\n" .. body))
    setfenv(fn, env)
    return fn(Handle(frame), button, down)
end

------------------------------------------------------------------------
-- Units / group
------------------------------------------------------------------------
M.units = {}      -- token -> { name, class, role, friendly, dead, offline, inRange, auras = { {id, type, cc} } }
M.raid = false
function M.resolve(token)
    if token == "mouseover" then token = M.mouseoverUnit end
    if token == "target" then token = M.targetUnit end
    return token and M.units[token]
end
function UnitExists(u) return M.resolve(u) ~= nil end
-- WoW Forever: the surname comes as the second value (other clients: the realm)
function UnitName(u) local x = M.resolve(u) if not x then return nil end return x.name, x.surname end
function UnitClass(u) local x = M.resolve(u) if x then return x.class, x.class end end
function UnitClassBase(u) local x = M.resolve(u) if x then return x.class end end
function UnitGroupRolesAssigned(u) local x = M.resolve(u) return (x and x.role) or "NONE" end
function UnitIsUnit(a, b) local x, y = M.resolve(a), M.resolve(b) return x ~= nil and x == y end
function UnitIsConnected(u) local x = M.resolve(u) return x and not x.offline end
function UnitIsDeadOrGhost(u) local x = M.resolve(u) return x and x.dead or false end
local function InGroup(u, pattern)
    local x = M.resolve(u)
    for token, y in pairs(M.units) do
        if x ~= nil and x == y and (token == "player" or token == "pet" or token:find(pattern)) then return true end
    end
    return false
end
function UnitPlayerOrPetInParty(u) return (M.party or M.raid) and InGroup(u, "^party") or false end
function UnitPlayerOrPetInRaid(u) return M.raid and InGroup(u, "^raid") or false end
function UnitIsPVP(u) local x = M.resolve(u) return x and x.pvp or false end
function UnitIsPlayer(u) return M.resolve(u) ~= nil end
function IsInRaid() return M.raid end
function IsInGroup(category)   -- M.instance: the group was made by the game (dungeon finder, battleground)
    if category == LE_PARTY_CATEGORY_INSTANCE then return M.instance == true end
    return M.raid or M.party
end
function GetNumGroupMembers() local n = 0 for k in pairs(M.units) do if k:match("^raid%d+$") then n = n + 1 end end return M.raid and n or (M.party and (#M.partyList + 1) or 0) end
function GetNumSubgroupMembers() return M.party and #M.partyList or 0 end
function UnitIsGroupLeader(u) local x = M.resolve(u) return (x and x.leader) or false end
function UnitIsGroupAssistant(u) local x = M.resolve(u) return (x and x.assist) or false end
function GetRaidRosterInfo(i)
    local x = M.units["raid" .. i]
    if not x then return nil end
    return x.name, 0, x.group or 1, 60, x.class, x.class, "Zone", not x.offline, x.dead, nil, false, x.role
end
function GetPartyAssignment(kind, u) local x = M.resolve(u) return kind == "MAINTANK" and x and x.mt or false end
M.partyList = {}

------------------------------------------------------------------------
-- Auras
------------------------------------------------------------------------
local function auraMatches(a, filter, playerTypes)
    if filter:find("CROWD_CONTROL", 1, true) and not a.cc then return false end
    if filter:find("RAID", 1, true) then return playerTypes[a.type] == true and not a.notRaid end
    if filter:find("DISPELLABLE", 1, true) then return a.type ~= nil end
    return true
end
M.playerTypes = { Magic = true, Disease = true }
M.neverSecret = {}  -- spell IDs the game leaves visible in combat
function M.TooltipDebuff(unit, index, filter)
    local x = M.resolve(unit)
    local n = 0
    for _, a in ipairs(x and x.auras or {}) do
        if auraMatches(a, filter or "HARMFUL", M.playerTypes) then
            n = n + 1
            if n == index then return a end
        end
    end
    return nil
end

------------------------------------------------------------------------
-- Blizzard's AuraContainer (Forever, Midnight 12.1): the game reads the auras
-- and lights the textures an addon gave it, in combat too. Emulated with the
-- rules of the real client: no creation, slot, unit or enabling in combat or
-- in an encounter (a client error there), and on Forever the aura events only
-- follow slots declared before the unit (else the container never lights).
------------------------------------------------------------------------
M.engineEnabled = true
M.containers = {}
local function EngineViolation(what)
    if M.inCombat or M.encounter then M.blocked[#M.blocked + 1] = "AuraContainer:" .. what .. " in combat/encounter" end
end
local function NewAuraButton(container)
    local b = CreateFrame("Frame", nil, container)
    b._shown = false
    b._mouseClick, b._mouseMotion = true, true -- the game's buttons take the mouse unless told otherwise
    function b:SetMouseClickEnabled(v) if self._sealed then error("aura button sealed") end self._mouseClick = v end
    function b:SetMouseMotionEnabled(v) if self._sealed then error("aura button sealed") end self._mouseMotion = v end
    function b:AddDispelTypeTexture(tex, opts) self._dtTex = self._dtTex or {} self._dtTex[#self._dtTex + 1] = { tex = tex, opts = opts } end
    function b:SetDispelTypeText(fs, opts) self._dtText = { fs = fs, opts = opts } end
    if not M.noSetIcon then
        function b:SetIcon(tex) if self._sealed then error("aura button sealed") end self._iconTex = tex end
    end
    return b
end
function M.EngineRefresh(c)
    for _, slot in ipairs(c._slots) do
        local b, found = slot.button, nil
        local x = c._unit and c._enabled and c._eventsOK and M.resolve(c._unit)
        if x then
            for _, a in ipairs(x.auras or {}) do
                if auraMatches(a, slot.filter, M.playerTypes) and (not slot.types or slot.types[a.type]) then found = a break end
            end
        end
        b._shown = found ~= nil
        b._type = found and found.type or nil
        for _, d in ipairs(b._dtTex or {}) do
            d.tex._shown = b._shown
            d.tex._engineType = b._type -- the colour the game paints (never readable by the addon)
        end
        if b._iconTex then
            -- the game fills the icon (the addon never learns which)
            b._iconTex._shown = b._shown
            b._iconTex._engineIcon = found and M.AuraIcon(found) or nil
        end
        if b._dtText then
            local map = b._dtText.opts and b._dtText.opts.customDispelTextMap or {}
            b._dtText.fs._text = b._type and map[b._type] or nil
            b._dtText.fs._shown = b._shown and b._dtText.fs._text ~= nil
        end
    end
end
function M.EngineRefreshAll()
    for _, c in ipairs(M.containers) do M.EngineRefresh(c) end
end
-- What a player sees on a square's game layer: the shown slot on top (highest level).
function M.EngineVisible(container)
    local best
    for _, slot in ipairs(container._slots) do
        local b = slot.button
        if b._shown and (not best or (b._level or 0) > (best._level or 0)) then best = b end
    end
    return best
end
function M.MakeAuraContainer(f)
    EngineViolation("create")
    f._slots, f._log = {}, {}
    function f:AddAuraSlot(key, filter, options)
        EngineViolation("AddAuraSlot")
        for _, slot in ipairs(self._slots) do if slot.key == key then error("aura slot '" .. key .. "' already exists") end end
        self._log[#self._log + 1] = "slot"
        local b = NewAuraButton(self)
        if options and options.initializeFrame then options.initializeFrame(b) end
        b._sealed = true
        local cf = options and options.candidateFilters
        self._slots[#self._slots + 1] = { key = key, filter = filter, types = cf and cf.includeDispelTypes, button = b }
        return b
    end
    function f:SetUnit(u)
        EngineViolation("SetUnit")
        if type(u) ~= "string" then error("SetUnit: string expected") end
        self._log[#self._log + 1] = "unit"
        if self._unit == nil then self._eventsOK = #self._slots > 0 end -- Forever: slots first
        self._unit = u
        M.EngineRefresh(self)
    end
    function f:SetEnabled(v)
        EngineViolation("SetEnabled")
        self._log[#self._log + 1] = v and "enable" or "disable"
        self._enabled = v and true or false
        M.EngineRefresh(self)
    end
    function f:UpdateAllAuras()
        self._updates = (self._updates or 0) + 1
        M.EngineRefresh(self)
    end
    M.containers[#M.containers + 1] = f
end
function M.AuraIcon(a) return a.icon or (500000 + a.id) end
local function AuraData(a)
    local dn, name, spellId, icon = a.type, a.name or ("Aura" .. a.id), a.spellId or (100000 + a.id), M.AuraIcon(a)
    if M.inCombat and not M.neverSecret[spellId] then
        dn = M.secret(dn)
        if not M.neverSecret[spellId] then name, spellId, icon = M.secret(name), M.secret(spellId), M.secret(icon) end
    end
    return { auraInstanceID = a.id, dispelName = dn, name = name, spellId = spellId, icon = icon }
end
C_Secrets = {}
function C_Secrets.GetSpellAuraSecrecy(id) return M.neverSecret[id] and 0 or 2 end
-- true in combat when a test sets M.aurasSecret (what Forever and Midnight 12.1 do)
M.neverSecretCast = {}
function C_Secrets.GetSpellCastSecrecy(id) return M.neverSecretCast[id] and 0 or 2 end
function C_Secrets.ShouldAurasBeSecret() return (M.inCombat and M.aurasSecret) and true or false end
SPELL_FAILED_LINE_OF_SIGHT = "Target not in line of sight"
SPELL_FAILED_OUT_OF_RANGE = "Out of range"
Enum = Enum or {}
Enum.SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 }

C_UnitAuras = {}
function C_UnitAuras.GetUnitAuraInstanceIDs(unit, filter, max)
    if M.inCombat and M.hideAuraList then return M.secret({}) end
    local x = M.resolve(unit)
    local ids = {}
    -- M.dropSecretAuras: what WoW Forever was seen doing (beta34) while auras are
    -- secret: a plain list, the secret auras simply left out
    local drop = M.inCombat and M.aurasSecret and M.dropSecretAuras
    if x and x.auras then
        for _, a in ipairs(x.auras) do
            if auraMatches(a, filter, M.playerTypes)
                and not (drop and not M.neverSecret[a.spellId or (100000 + a.id)]) then
                ids[#ids + 1] = a.id
            end
        end
    end
    return ids
end
-- Lookups by spell ID: only auras the game declares never secret answer while
-- auras are secret (RequiresNonSecretAura: no values otherwise).
M.spellLookups = 0
function C_UnitAuras.GetUnitAuraBySpellID(unit, spellID)
    M.spellLookups = M.spellLookups + 1
    if M.inCombat and not M.neverSecret[spellID] then return nil end
    local x = M.resolve(unit)
    for _, a in ipairs((x and x.auras) or {}) do
        if (a.spellId or (100000 + a.id)) == spellID then return AuraData(a) end
    end
    return nil
end
-- Sounds the game plays itself when an aura lands (AddAuraSound).
Enum.UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 }
M.auraSounds, M.auraSoundNext, M.soundsPlayed = {}, 1, {}
function C_UnitAuras.AddAuraSound(trigger, info)
    if M.inCombat then M.blocked[#M.blocked + 1] = "AddAuraSound in combat" end
    if type(info) ~= "table" or type(info.unitToken) ~= "string" or type(info.spellID) ~= "number" then error("bad sound info") end
    if not info.soundFileName and not info.soundFileID then return nil end
    local t = info.throttleSeconds
    if t ~= nil and (t < 0 or t > 5) then return nil end
    local h = M.auraSoundNext
    M.auraSoundNext = h + 1
    M.auraSounds[h] = { trigger = trigger, info = info }
    return h
end
function C_UnitAuras.RemoveAuraSound(h) M.auraSounds[h] = nil end
function M.AuraSoundCount() local n = 0 for _ in pairs(M.auraSounds) do n = n + 1 end return n end
-- an aura lands on a unit: the game plays the registered sounds (throttle ignored here)
function M.AuraLanded(unitToken, spellID)
    for _, r in pairs(M.auraSounds) do
        if r.info.unitToken == unitToken and r.info.spellID == spellID then
            M.soundsPlayed[#M.soundsPlayed + 1] = r.info.soundFileName or r.info.soundFileID
        end
    end
end
M.auraReads = 0 -- calls to GetAuraDataByAuraInstanceID (tests count them)
function C_UnitAuras.GetAuraDataByAuraInstanceID(unit, id)
    M.auraReads = M.auraReads + 1
    local x = M.resolve(unit)
    for _, a in ipairs((x and x.auras) or {}) do
        if a.id == id then
            return AuraData(a)
        end
    end
end
function C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
    local x = M.resolve(unit)
    local n = 0
    for _, a in ipairs((x and x.auras) or {}) do
        if auraMatches(a, filter or "HARMFUL", M.playerTypes) then
            n = n + 1
            if n == index then
                return AuraData(a)
            end
        end
    end
end
function C_UnitAuras.IsAuraFilteredOutByInstanceID(unit, id, filter)
    local x = M.resolve(unit)
    for _, a in ipairs((x and x.auras) or {}) do
        if a.id == id then return not auraMatches(a, filter, M.playerTypes) end
    end
    return true
end
function UnitCanAssist(a, b) local x = M.resolve(b) return x ~= nil and not x.hostile end
function UnitCanAttack(a, b) local x = M.resolve(b) return x ~= nil and x.hostile == true end
function UnitIsCharmed(u)
    local x = M.resolve(u)
    local v = x and x.charmed or false
    if M.inCombat then return M.secret(v) end
    return v
end
function UnitGUID(u) local x = M.resolve(u) return x and ("GUID-" .. x.name) end
local TYPE_X = { Magic = 1, Curse = 2, Disease = 3, Poison = 4 }
function C_UnitAuras.GetAuraDispelTypeColor(unit, id, curve)
    if issecretvalue(id) then error("secret argument to GetAuraDispelTypeColor from tainted code") end
    local x = M.resolve(unit)
    for _, a in ipairs((x and x.auras) or {}) do
        if a.id == id then
            local c = curve.points[TYPE_X[a.type] or 0] or { 1, 1, 1, 1 }
            if M.inCombat then
                return { r = M.secret(c[1]), g = M.secret(c[2]), b = M.secret(c[3]), a = M.secret(c[4]) }
            end
            return { r = c[1], g = c[2], b = c[3], a = c[4] }
        end
    end
    error("invalid aura instance")
end

C_CurveUtil = {}
function C_CurveUtil.CreateColorCurve()
    local c = { points = {} }
    function c:SetType(t) self.type = t end
    function c:AddPoint(x, color) self.points[x] = { color.r, color.g, color.b, color.a == nil and 1 or color.a } end
    return c
end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end

------------------------------------------------------------------------
-- Spells
------------------------------------------------------------------------
M.known = {}
M.spellNames = {
    [527] = "Dissipation de la magie", [988] = "Dissipation de la magie", [552] = "Abolir maladie", [528] = "Guérison des maladies",
    [4987] = "Épuration", [1152] = "Purification", [2782] = "Délivrance de la malédiction", [2893] = "Abolir le poison",
    [8946] = "Guérison du poison", [475] = "Délivrance de la malédiction mineure", [526] = "Guérison du poison", [2870] = "Guérison des maladies",
}
C_Spell = {}
function C_Spell.GetSpellName(id) return M.spellNames[id] end
-- spells that do not exist, spells cast only on friends (buffs), crowd control
M.missingSpells, M.helpfulSpells, M.ccSpells = {}, {}, {}
function C_Spell.DoesSpellExist(id) return not M.missingSpells[id] end
function C_Spell.IsSpellHelpful(id) return M.helpfulSpells[id] == true end
function C_Spell.IsSpellHarmful(id) return not M.helpfulSpells[id] end
function C_Spell.IsSpellCrowdControl(id) return M.ccSpells[id] == true end
function C_Spell.GetSpellTexture() return 135894 end
function C_Spell.IsSpellInRange(spell, unit)
    local x = M.resolve(unit)
    if not x then return nil end
    return x.inRange ~= false
end
C_SpellBook = {}
function C_SpellBook.IsSpellKnown(id, bank) return M.known[id] == true end
function C_SpellBook.FindSpellBookSlotForSpell(name) return nil end
function C_SpellBook.GetSpellBookItemInfo() return nil end

------------------------------------------------------------------------
-- Bindings / misc
------------------------------------------------------------------------
M.bindings = {}
function GetBindingKey(cmd) for k, v in pairs(M.bindings) do if v == cmd then return k end end end
function GetBindingText(k) return k end
function SetBindingClick(key, button, mb) if M.inCombat then return false end M.bindings[key] = "CLICK " .. button .. ":" .. (mb or "LeftButton") return true end
function GetCurrentBindingSet() return 1 end
function SaveBindings() M.savedBindings = true end
function GetMouseFoci() return M.foci or {} end
SlashCmdList = {}
Settings = {}
function Settings.RegisterCanvasLayoutCategory(frame, name) M.settingsCanvas = frame return { frame = frame, name = name, GetID = function() return 1 end } end
-- the game's settings panel (Esc > Options)
SettingsPanel = CreateFrame("Frame", "SettingsPanel", UIParent)
SettingsPanel:Hide()
M.hiddenPanels = {}
function HideUIPanel(f) M.hiddenPanels[#M.hiddenPanels + 1] = f f:Hide() end
function Settings.RegisterAddOnCategory() end

------------------------------------------------------------------------
-- Loader
------------------------------------------------------------------------
-- The addon's Lua files, in the order of the TOC (the game's own load order).
function M.tocFiles(dir)
    local files = {}
    for line in io.lines(dir .. "/Antidote.toc") do
        local file = line:match("^%s*([^#].-%.lua)%s*$")
        if file then files[#files + 1] = (file:gsub("\\", "/")) end
    end
    return files
end

function M.loadAddon(dir, files)
    local ns = {}
    local env = getfenv(1) -- several clients side by side (test_multiclient.lua): each in its own world
    for _, file in ipairs(files or M.tocFiles(dir)) do
        local chunk = assert(loadfile(dir .. "/" .. file))
        setfenv(chunk, env)
        chunk("Antidote", ns)
    end
    return ns
end

return M
