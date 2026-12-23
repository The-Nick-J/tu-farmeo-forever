local addon = {market={}}
assert(loadfile("Session.lua"))("TuFarmeoForever",addon)
local recap = addon.session.recap
assert(not recap({capture="other"}))
local entry={capture="loot",seconds=59,coinsCopper=1200,vendorCopper=200,
    auctionNetCopper=8500,captureAvailable=true,loot={{itemID=4306,quantity=6},{itemID=4306,quantity=4}}}
local result=recap(entry)
assert(result.wallSeconds == nil, "legacy entries without pause data have unknown recorded time")
entry.pausedSeconds=12
assert(recap(entry).wallSeconds==71)
entry.wallSeconds=90
assert(recap(entry).wallSeconds==90)
assert(result.coins==1200 and result.vendor==200 and result.auction==8500 and result.total==9900)
assert(not result.goal and not result.goldPerHour and not result.partial)
entry.goal={kind="item",itemID=4306,target=28,name="Paño de seda"}
entry.seconds=60
result=recap(entry)
assert(result.goal.count==10 and result.goal.target==28 and result.preliminary)
assert(math.abs(result.goldPerHour-59.4)<1e-9)
entry.seconds=300; entry.goal={kind="gold",target=20000}
result=recap(entry)
assert(result.goal.count==9900 and result.goal.target==20000 and not result.preliminary)
entry.auctionNetCopper=nil; entry.skipped=1
result=recap(entry)
assert(result.partial and not result.goldPerHour and not result.goal and not result.auction)
print("OK: valor histórico independiente, objetivos y umbrales de 60/300 segundos")
