local addon, price, scans, enabled = {}, 800, 0, true
local update, event
GetTime = function() return 1 end
AuctionHouseFrame = {}
CreateFrame = function()
    return {RegisterEvent=function() end, SetPoint=function() end, SetSize=function() end,
        SetText=function() end, SetScript=function(self,k,f)
            if k=="OnEvent" then event=f else self.click=f end
        end}
end
C_Item = {GetItemInfo=function(id)
    return "Tierra elemental", "item:"..id, 1, 1, 1, "", "", 20, "", 12345, 400, 0, 0, 0
end}
Auctionator = {API={v1={
    RegisterForDBUpdate=function(_,f) update=f end,
    GetAuctionAgeByItemLink=function() return 0 end,
    GetAuctionPriceByItemLink=function(_,link) assert(link=="item:7067"); return price end,
    IsAuctionDataExactByItemLink=function() return true end,
}}}
AuctionatorConfigFrame = {ScanButton={
    IsEnabled=function() return enabled end,
    Click=function() scans=scans+1; price=1600; update() end,
}}
assert(loadfile("LootNames.lua"))("TuFarmeoForever",addon)
assert(loadfile("Market.lua"))("TuFarmeoForever",addon)
local m = addon.market
m.init(error)
event(nil,"AUCTION_HOUSE_SHOW")
local spot = {id="rock",market={quotes={{id=7067}}}}
TuFarmeoForeverOnlineDrops={rock={pace=100,drops={{7067,1,400,true}}}}
assert(#m.lootList(spot)==1)
local _,icon,ah,vendor=m.lootPrice(7067)
assert(icon==12345 and ah==800 and vendor==400)
assert(math.abs(m.estimate(spot).auction-7.6)<.001)
m.scanButton.click()
assert(scans==1 and select(3,m.lootPrice(7067))==1600)
assert(math.abs(m.estimate(spot).auction-15.2)<.001)
enabled=false
m.scanButton.click()
assert(scans==1)
print("OK: unit prices, icons, scan, cooldown and net gold per hour")
