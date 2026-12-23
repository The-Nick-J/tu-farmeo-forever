local frames, _, advance = dofile("tests/support/fake-ui.lua")
local addon, history, balance = {market = {revision = 0, poll = function() end}}, {}, 1000
function GetMoney() return balance end
function GetServerTime() return 100000 + GetTime() end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "%s", "%sx%d"
assert(loadfile("Session.lua"))("TuFarmeoForever", addon)
local session = addon.session
session.init(history, function(_, fn) return fn end)
local frame = frames[#frames]
local function event(name, ...)
    assert(frame.events[name])
    frame.scripts.OnEvent(frame, name, ...)
end
local function notice(id)
    event("CHAT_MSG_MONEY", "", "", "", "", "", "", 0, 0, "", 0, id)
end
local function change(delta)
    balance = balance + delta
    event("PLAYER_MONEY")
end

session.start("rapid", {character = "solo", level = 42})
notice(1)
advance(.05)
notice(2)
notice(2)
advance(.05)
change(10)
advance(.05)
change(20)
assert(session.live().coins == 30, "two loot lines, two wallet credits")
change(500) -- No third distinct loot line.
advance(59.85)
local entry = session.stop()
assert(entry.coinsCopper == 30 and entry.skipped == 0)
assert(math.abs(session.recap(entry).goldPerHour - .18) < .00001)

session.start("merged")
notice(3)
notice(4)
change(30)
advance(1)
assert(session.live().coins == 30 and session.live().skipped == 1)
assert(session.recap(session.stop()).partial)

session.start("expiry")
notice(5)
advance(.50)
notice(6)
advance(.30)
change(20)
assert(session.live().coins == 20 and session.live().skipped == 1)
notice(7)
notice(8)
session.setManualPause(true)
session.setManualPause(false)
change(100)
assert(session.stop().coinsCopper == 20)

session.start("reverse")
change(15)
notice(9)
assert(session.stop().coinsCopper == 15)

session.start("debit")
notice(10)
notice(11)
change(-5)
change(25)
assert(session.stop().coinsCopper == 0)

session.start("limit")
for i=1,20 do notice(100+i) end
for i=1,20 do change(1) end
assert(session.live().coins==16 and session.live().skipped==4)
session.stop()

session.start("untrusted")
notice(0)
notice(0)
change(1)
change(1)
assert(session.stop().coinsCopper == 1)

session.start("transaction")
notice(200)
event("MERCHANT_SHOW")
change(30)
event("MERCHANT_CLOSED")
change(40)
assert(session.stop().coinsCopper == 0)
