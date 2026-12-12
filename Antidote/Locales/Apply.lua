-- Antidote - Locales: picks and applies the language
-- The game's language, or the one chosen with /anti lang (saved for
-- all characters, applied after a reload). English first, then the language's
-- own texts on top: anything a language lacks stays in English.

local ADDON, ns = ...
local L = ns.L
ns.LOCALES = ns.LOCALES or {}

local EN = {}
for k, v in pairs(L) do EN[k] = v end
ns.L_EN = EN

ns.LANGUAGES = { "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }
-- Each language under its own name (never translated: a lost player must find his).
ns.LANGUAGE_NAMES = {
    enUS = "English", deDE = "Deutsch", esES = "Español (España)", esMX = "Español (México)",
    frFR = "Français", itIT = "Italiano", ptBR = "Português (Brasil)", ruRU = "Русский",
    koKR = "한국어", zhCN = "简体中文", zhTW = "繁體中文",
}
-- Korean and Chinese need the fonts of a Korean or Chinese client.
local CJK = { koKR = true, zhCN = true, zhTW = true }

-- The client's language (enGB counts as enUS).
local function GameLocale()
    local loc = GetLocale and GetLocale() or "enUS"
    if loc == "enGB" then loc = "enUS" end
    return loc
end
ns.GameLocale = GameLocale

-- Languages this client can display.
function ns:AvailableLanguages()
    local game = GameLocale()
    local list = {}
    for _, code in ipairs(ns.LANGUAGES) do
        if not CJK[code] or CJK[game] then list[#list + 1] = code end
    end
    return list
end

-- English base, then the language's texts on top.
local function Apply(code)
    wipe(L)
    for k, v in pairs(EN) do L[k] = v end
    local fn = code and ns.LOCALES[code]
    if fn then fn(L) end
    ns.activeLanguage = fn and code or "enUS"
    -- Key binding labels (read by the Key Bindings UI)
    BINDING_HEADER_ANTIDOTE = L.BIND_HEADER
    _G["BINDING_NAME_CLICK AntidoteButton:LeftButton"] = L.BIND_SMART
    _G["BINDING_NAME_CLICK AntidoteButton2:LeftButton"] = L.BIND_SECOND
    _G["BINDING_NAME_CLICK AntidoteButton3:LeftButton"] = L.BIND_CHARM
    BINDING_NAME_ANTIDOTE_TOGGLE = L.BIND_TOGGLE
end
ns.ApplyLocale = function(_, code) Apply(code) end

-- "auto" or a language code, saved for every character.
function ns:SavedLanguage()
    local saved = AntidoteDB and AntidoteDB.language
    if saved == "enUS" or (saved and ns.LOCALES[saved]) then return saved end
    return "auto"
end

-- The chosen language, or the game's.
function ns:WantedLanguage()
    local saved = ns:SavedLanguage()
    if saved ~= "auto" then return saved end
    return GameLocale()
end

-- Saved now, applied after a reload (the windows keep the texts they were built with).
function ns:SetLanguage(code)
    AntidoteDB = AntidoteDB or {}
    AntidoteDB.language = (code ~= "auto") and code or nil
    local name = (code == "auto") and L.CFG_LANG_AUTO:format(ns.LANGUAGE_NAMES[GameLocale()] or GameLocale())
        or ns.LANGUAGE_NAMES[code] or code
    ns.Print(L.LANG_SET, name)
    if ns.RefreshConfigIfShown then ns:RefreshConfigIfShown() end
end

local ALIASES = {
    en = "enUS", english = "enUS", engb = "enUS", de = "deDE", deutsch = "deDE", german = "deDE",
    es = "esES", mx = "esMX", fr = "frFR", francais = "frFR", french = "frFR", it = "itIT",
    pt = "ptBR", br = "ptBR", ru = "ruRU", ko = "koKR", kr = "koKR", cn = "zhCN", zh = "zhCN", tw = "zhTW",
}

-- /anti lang [code|auto]
function ns:HandleLanguageCommand(arg)
    arg = (arg or ""):lower()
    if arg == "" then
        ns.Print(L.LANG_NOW, ns.LANGUAGE_NAMES[ns.activeLanguage] or ns.activeLanguage)
        ns.Print(L.LANG_USAGE, table.concat(ns:AvailableLanguages(), ", "))
        return
    end
    if arg == "auto" then ns:SetLanguage("auto") return end
    local code = ALIASES[arg]
    if not code then
        for _, c in ipairs(ns.LANGUAGES) do if c:lower() == arg then code = c end end
    end
    local ok = false
    for _, c in ipairs(ns:AvailableLanguages()) do if c == code then ok = true end end
    if ok then ns:SetLanguage(code) else ns.Print(L.LANG_UNKNOWN, table.concat(ns:AvailableLanguages(), ", ")) end
end

-- Reloads the UI (options window button, after a language change).
function ns:ReloadInterface()
    if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
end

-- The game's language at once (saved settings are not loaded yet)...
Apply(GameLocale())
-- ...and the chosen one as soon as they are.
local waiter = CreateFrame("Frame")
waiter:RegisterEvent("ADDON_LOADED")
waiter:SetScript("OnEvent", function(self, _, name)
    if name ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    local want = ns:WantedLanguage()
    if want ~= ns.activeLanguage then Apply(want) end
end)

setmetatable(L, { __index = function(_, k) return EN[k] or k end })
