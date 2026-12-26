local addon = {L=function(s) return s end}
assert(loadfile("Crafting.lua"))("TuFarmeoForever", addon)
local c = addon.crafting
assert(#c.recipes == 7)
assert(c.recipes[1].inputs[1][1] == 2589)
local function net(n) return n - math.ceil(n / 20) end
local quotes = {
    [6522]={auctionStatus="current", auctionUnitCopper=100, tradeable=true},
    [2678]={auctionStatus="current", auctionUnitCopper=20, tradeable=true},
    [6657]={auctionStatus="current", auctionUnitCopper=200, vendorUnitCopper=5, tradeable=true},
}
local function quote(id) return quotes[id] end
local r = c.evaluate(c.recipes[6], quote, net)
assert(r.cost == 120 and r.vendor == 5 and r.auction == 190)
assert(r.vendorMargin == -115 and r.auctionMargin == 70)
assert(r.rawAuction == 114 and r.craftPremium == 76)
quotes[2678] = {auctionStatus="not_current", vendorUnitCopper=1, auctionQuote={status="stale"}}
r = c.evaluate(c.recipes[6], quote, net)
assert(not r.complete and r.cost == nil and r.auctionMargin == nil and r.craftPremium == nil)
assert(r.inputs[2].status == "stale" and r.rawAuction == nil and r.craftPremium == nil)
quotes[2678] = nil
r = c.evaluate(c.recipes[6], quote, net)
assert(r.cost == nil)
quotes[2678] = {auctionStatus="current", auctionUnitCopper=20}
quotes[6657] = {auctionStatus="current", auctionUnitCopper=200, vendorUnitCopper=5, tradeable=false}
r = c.evaluate(c.recipes[6], quote, net)
assert(r.vendorMargin == -115 and r.auction == nil and r.auctionMargin == nil and r.craftPremium == nil)
quotes[6657] = {auctionStatus="not_current", vendorUnitCopper=5, tradeable=true}
r = c.evaluate(c.recipes[6], quote, net)
assert(r.vendorMargin == -115 and r.auction == nil)
r = c.evaluate({output=1,count=2,inputs={{2,3}}}, function(id)
    if id == 1 then return {auctionStatus="current",auctionUnitCopper=21,tradeable=true} end
    return {auctionStatus="current",auctionUnitCopper=10}
end, net)
assert(r.cost == 30 and r.auction == 38 and r.auctionMargin == 8)
print("OK: crafting quantities, net fees, missing/stale prices and non-tradeable outputs")