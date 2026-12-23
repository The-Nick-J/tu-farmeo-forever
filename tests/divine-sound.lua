-- Exercise the actual guarded Divine Shield integration without playing audio.
local f = assert(io.open("Core.lua","r"))
local src = f:read("*a"); f:close()
local a = assert(src:find("local divineUntil",1,true))
local b = assert(src:find("local function showReward",a,true))
local pre = [[
local addon, db, nextRewardSoundAt = {}, {}, 0
]]
local post = [[
return addon, db, playDivineLoot
]]
local addon, db, play = assert(loadstring(pre .. src:sub(a,b-1) .. post))()
local now, calls, accepted = 10, 0, true
function GetTime() return now end
function PlaySoundFile(id, channel)
    assert(id == 569738 and channel == "SFX")
    calls = calls + 1
    return accepted
end
assert(not play(2) and calls == 0)
assert(addon.playDivinePreview() and calls == 1)
db.divineConfirmed = true
assert(not play(1) and not play(5) and calls == 1)
assert(play(2) and calls == 2)
assert(not play(3) and calls == 2)
now = 13
assert(play(4) and calls == 3)
now = 16; accepted = false
assert(not play(3) and calls == 4)
db.rewardSound = false
assert(not play(2) and calls == 4)
db.rewardSound = true; db.rewardVolume = 0
assert(not addon.playDivinePreview() and not play(2) and calls == 4)
print("OK: Divine Shield opt-in, quality, cooldown and failure")
