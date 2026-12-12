-- Dumps the options window layout (frFR) for preview rendering. From tests/: lua5.1 lab/preview_options.lua <out.json> [locale]
package.path = "./?.lua;" .. package.path
local out, locale = arg[1] or "/tmp/options.json", arg[2] or "frFR"
local M = dofile("wowmock.lua")
M.locale = locale
local dir = "../Antidote"
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    if line:match("%.lua%s*$") then files[#files + 1] = line:match("^%s*(.-)%s*$") end
end
-- remember every region and its font template
local regions = {}
local FrameMT = getmetatable(UIParent)
do
    local probe = UIParent:CreateFontString()
    local RegionMT = getmetatable(probe)
    RegionMT.SetJustifyH = function(self, j) self._justify = j end
    RegionMT.SetWordWrap = function(self, v) self._wrap = v end
    FrameMT.SetJustifyH = function(self, j) self._justify = j end
    FrameMT.SetWordWrap = function(self, v) self._wrap = v end
end
local origFS, origTex = FrameMT.CreateFontString, FrameMT.CreateTexture
FrameMT.CreateFontString = function(self, name, layer, template)
    local r = origFS(self, name, layer) r._font = template regions[#regions + 1] = r return r
end
FrameMT.CreateTexture = function(self, name, layer)
    local r = origTex(self, name, layer) regions[#regions + 1] = r return r
end
function GetClassAtlas(c) return ("classicon-%s"):format(c) end
M.raid = true
local function U(n, c, r, e) local u = { name = n, class = c, role = r, friendly = true, auras = {}, inRange = true } for k, v in pairs(e or {}) do u[k] = v end return u end
M.units = { raid1 = U("Ekaterina", "PRIEST", "HEALER"), raid2 = U("Tankou", "WARRIOR", "TANK", { leader = true }), raid3 = U("Voleur", "ROGUE", "DAMAGER") }
M.units.player = M.units.raid1
M.known = { [527] = true, [988] = true, [552] = true, [528] = true }
M.playerTypes = { Magic = true, Disease = true }
M.spellNames[2096] = locale == "frFR" and "Vision télépathique" or "Mind Vision"
M.spellNames[15487] = "Silence"
local ns = M.loadAddon(dir, files)
M.fire("ADDON_LOADED", "Antidote")
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD")
M.advance(0.6)
AntidoteDB.chars["Mago - Forever"] = { profile = "smart" }
ns:ToggleConfig(true)
local function Visible(o)
    while o do
        if o._shown == false then return false end
        o = o._parent
    end
    return true
end
local function Inside(o)
    while o do
        if o == AntidoteConfig then return true end
        o = o._parent
    end
    return false
end
local ids, nextId = {}, 0
local function Id(o) if not o then return nil end if not ids[o] then nextId = nextId + 1 ids[o] = nextId end return ids[o] end
local function J(v)
    local t = type(v)
    if t == "nil" then return "null" elseif t == "boolean" then return tostring(v) elseif t == "number" then return tostring(v)
    elseif t == "string" then return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. '"'
    elseif t == "table" then
        if #v > 0 or next(v) == nil then
            local p = {} for _, x in ipairs(v) do p[#p + 1] = J(x) end return "[" .. table.concat(p, ",") .. "]"
        end
        local p = {} for k, x in pairs(v) do p[#p + 1] = J(tostring(k)) .. ":" .. J(x) end return "{" .. table.concat(p, ",") .. "}"
    end
    return "null"
end
local tabsOut = {}
for tab = 1, 4 do
    ns:ShowConfigTab(tab)
    if tab == 2 then
        local _, e = ns:FindIgnoreEntry("15487")
        ns.configWidgets.ignore.state.selected = e
        ns:RefreshConfig()
    end
    local objs = {}
    local function Add(o, kind)
        if not Inside(o) and o ~= AntidoteConfig then return end
        local pts = {}
        for _, p in ipairs(o._points or {}) do
            if p[1] == "ALL" then pts[#pts + 1] = { "ALL", Id(p[2] or o._parent) }
            else
                local rel = p[2]
                local relId
                if type(rel) == "table" then relId = Id(rel) else relId = Id(o._parent) end
                local rp = (type(p[2]) == "string") and p[2] or p[3]
                local x, y = p[4], p[5]
                if type(p[2]) == "string" or p[2] == nil then
                    -- SetPoint(point, x, y) or SetPoint(point)
                    rp = p[1]
                    x, y = (type(p[2]) == "number") and p[2] or 0, (type(p[3]) == "number") and p[3] or 0
                    if type(p[2]) == "string" then rp = p[2] x, y = p[3] or 0, p[4] or 0 end
                end
                pts[#pts + 1] = { p[1], relId, rp or p[1], x or 0, y or 0 }
            end
        end
        objs[#objs + 1] = {
            id = Id(o), parent = Id(o._parent), kind = kind or o._kind, template = o._template, font = o._font,
            text = o._text, shown = Visible(o), w = o._w, h = o._h, points = pts, vc = o._vc, tc = o._tc,
            texture = (type(o._texture) == "string") and o._texture or nil, atlas = o._atlas, alpha = o._alpha,
            enabled = o._enabled, checked = o._checked, layer = o._layer, desat = o._desat,
            value = o._value, min = o._min, max = o._max, maxLines = o._maxLines,
            justify = o._justify, wrap = o._wrap, thumbOf = nil,
        }
    end
    Add(AntidoteConfig, "Frame")
    for _, f in ipairs(M.frames) do if Inside(f) then Add(f) end end
    for _, r in ipairs(regions) do if Inside(r) then Add(r) end end
    tabsOut[tab] = { root = Id(AntidoteConfig), objs = objs, tabTexts = {} }
    for i, t in ipairs(ns.configWidgets.tabs) do tabsOut[tab].tabTexts[i] = t._text end
end
local f = io.open(out, "w")
f:write(J({ width = AntidoteConfig._w, height = AntidoteConfig._h, tabs = tabsOut }))
f:close()
print("ok " .. #regions)
