-- Checks every language against English: lua5.1 check_locales.lua [addon dir]
local dir = arg[1] or "../Antidote"
GetLocale = function() return "enUS" end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end, UnregisterEvent = function() end } end
local ns = {}
local files = {}
for line in io.lines(dir .. "/Antidote.toc") do
    local f = line:match("^%s*(Locales[\\/].-%.lua)%s*$")
    if f then files[#files + 1] = (f:gsub("\\", "/")) end
end
for _, f in ipairs(files) do local c = loadfile(dir .. "/" .. f) if c then c("Antidote", ns) else print("(not written yet: " .. f .. ")") end end
local EN = ns.L_EN
local function Specs(s)
    local t = {}
    for spec in s:gsub("%%%%", ""):gmatch("%%[%d%.]*[sdfx]") do t[#t + 1] = spec end
    return table.concat(t, " ")
end
local function Pipes(s) local _, n = s:gsub("||", "") return n end
local problems, total = 0, 0
for _, code in ipairs(ns.LANGUAGES) do
    if code ~= "enUS" then
        local L = {}
        for k, v in pairs(EN) do L[k] = v end
        local seen = {}
        local proxy = setmetatable({}, { __newindex = function(_, k, v) seen[k] = true rawset(L, k, v) end, __index = L })
        local fn = ns.LOCALES[code]
        if not fn then print(code .. ": MISSING LANGUAGE") problems = problems + 1 else fn(proxy) end
        local missing, extra = {}, {}
        for k, v in pairs(EN) do
            if not seen[k] and k ~= "TITLE" and k ~= "BIND_HEADER" then missing[#missing + 1] = k end
        end
        for k in pairs(seen) do if EN[k] == nil then extra[#extra + 1] = k end end
        table.sort(missing) table.sort(extra)
        if fn and #missing > 0 then print(code .. ": missing " .. #missing .. ": " .. table.concat(missing, " ")) problems = problems + 1 end
        if #extra > 0 then print(code .. ": unknown keys: " .. table.concat(extra, " ")) problems = problems + 1 end
        for k, v in pairs(EN) do
            local t = rawget(L, k)
            if type(v) == "string" and type(t) == "string" then
                total = total + 1
                if Specs(v) ~= Specs(t) then print(("%s %s: format %q vs %q"):format(code, k, Specs(v), Specs(t))) problems = problems + 1 end
                if Pipes(v) ~= Pipes(t) then print(("%s %s: pipes %d vs %d"):format(code, k, Pipes(v), Pipes(t))) problems = problems + 1 end
                if t:find("[^|]|[^|cr]") then print(("%s %s: lone pipe"):format(code, k)) problems = problems + 1 end
            elseif type(v) == "table" and fn then
                if type(t) ~= "table" or #t ~= #v then print(("%s %s: %d lines instead of %d"):format(code, k, type(t) == "table" and #t or 0, #v)) problems = problems + 1
                else
                    for i = 1, #v do
                        if Pipes(v[i]) ~= Pipes(t[i]) then print(("%s HELP[%d]: pipes %d vs %d"):format(code, i, Pipes(v[i]), Pipes(t[i]))) problems = problems + 1 end
                        local cmdA = v[i]:match("^(|cff33ff99[^|]*)") local cmdB = t[i]:match("^(|cff33ff99[^|]*)")
                        if not cmdB then print(("%s HELP[%d]: no colour code"):format(code, i)) problems = problems + 1 end
                    end
                end
            end
        end
    end
end
print(("%d strings checked, %d problem(s)"):format(total, problems))
os.exit(problems == 0 and 0 or 1)
