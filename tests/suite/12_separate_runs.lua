-- Antidote tests - Suites that run in their own process.
-- A part of run_tests.lua: the parts run in order, in one simulated game.
local T = ...
local check, section, dir = T.check, T.section, T.dir

section("Several clients side by side (separate run)")
do
    local h = io.popen("lua5.1 test_multiclient.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    local p, f = out:match("(%d+) passed, (%d+) failed")
    check(p and tonumber(f) == 0 and tonumber(p) >= 23, "raid rules between several clients (latency, duplicates, losses, loading screens, reloads, rank changes, two masters): " .. (p or "?") .. " passed, " .. (f or "?") .. " failed")
    if f and tonumber(f) > 0 then
        io.write(out)
        for msg in out:gmatch("FAIL: ([^\n]*)") do check(false, "test_multiclient: " .. msg) end
    end
end

section("Merging learned debuffs into KnownData.lua (tools/merge_learned.lua)")
do
    local h = io.popen("lua5.1 test_merge_learned.lua " .. dir .. " 2>&1")
    local out = h:read("*a")
    h:close()
    local p, f = out:match("(%d+) passed, (%d+) failed")
    check(p and tonumber(f) == 0 and tonumber(p) >= 14, "exports seen, received, conflicting, merged twice: " .. (p or "?") .. " passed, " .. (f or "?") .. " failed")
    if f and tonumber(f) > 0 then
        io.write(out)
        for msg in out:gmatch("FAIL: ([^\n]*)") do check(false, "test_merge_learned: " .. msg) end
    end
end
