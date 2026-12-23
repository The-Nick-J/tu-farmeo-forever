-- Regression test for the reward sound fallback.
local f = assert(io.open("Core.lua", "r"))
local source = f:read("*a"); f:close()
local first = assert(source:find("local function playRewardSound(", 1, true))
local last = assert(source:find("\nend", first, true)) + 4
local chunk = source:sub(first, last)
local prefix = [[
local db = {rewardVolume=80}
local nextRewardSoundAt = 0
local L = function(s) return s end
local reported = 0
local report = function() reported = reported + 1 end
]]
local suffix = [[
return playRewardSound, function() return reported end
]]
local function setup(fileResult, fallbackResult)
 local calls = 0
 PlaySoundFile = function() return fileResult end
 PlaySound = function() calls = calls + 1; return fallbackResult end
 local play, reports = assert(loadstring(prefix .. chunk .. suffix))()
 return play, reports, function() return calls end
end
function GetTime() return 10 end
local play, reports, calls = setup(false, true)
assert(play(false, true) and calls()==1 and reports()==0)
play, reports, calls = setup(true, true)
assert(play(false, true) and calls()==0 and reports()==0)
play, reports, calls = setup(false, false)
assert(not play(false, true) and calls()==1 and reports()==1)
PlaySoundFile = function() error("missing file") end
play, reports, calls = setup(false, true)
PlaySoundFile = function() error("missing file") end
assert(play(false, true) and calls()==1)
print("OK: reward sound fallback")
