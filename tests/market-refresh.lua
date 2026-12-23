local frames, _, advance = dofile("tests/support/fake-ui.lua")
local addon, history = {}, {}
local itemID, basePrice, age, calls = 7067, nil, 0, 0
local commodity = "|Hitem:7067:0:0:0:0:0:0:0|h[Tierra elemental]|h"
local gear = "|Hitem:100:0:0:0:0:0:56:0|h[Equipo con sufijo]|h"
local gearBase = "|Hitem:100:0:0:0:0:0:0:0|h[Equipo base]|h"
function GetMoney() return 1000 end
function GetServerTime() return 100000 + GetTime() end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Botín: %s", "Botín: %sx%d"
C_Item = {GetItemInfo = function(key)
    if key == itemID or key == commodity then return "Tierra elemental", commodity, 1, 1, 1, "", "", 20, "", 12345, 400, 7, 0, 0 end
    if key == 100 or key == gear or key == gearBase then
        return "Equipo", key == gear and gear or gearBase, 2, 1, 1, "", "", 1, "", 12345, 250, 4, 0, 2
    end
end}
-- Auctionator 359/360 API surface: no DB update callback. Exact-link keys are
-- distinct from base-ID prices.
Auctionator = {API = {v1 = {
    GetAuctionPriceByItemID = function(_, id)
        assert(id == itemID, "non-curated equipment must not inherit the base ID")
        calls = calls + 1
        return basePrice
    end,
    GetAuctionAgeByItemID = function() return age end,
    GetAuctionPriceByItemLink = function(_, link)
        assert(link == gearBase, "non-exact link must not be priced")
        return 50000
    end,
    GetAuctionAgeByItemLink = function() return 0 end,
    IsAuctionDataExactByItemLink = function(_, link) return link == gearBase end,
}}}
for _, f in ipairs({"LootNames.lua", "Market.lua", "Materials.lua", "Session.lua"}) do
    assert(loadfile(f))("TuFarmeoForever", addon)
end
local market, session = addon.market, addon.session
market.init(error)
session.init(history, function(_, f) return f end)
local function event(name, ...)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
    end
end
local function check(n, expected) assert(math.abs(n - expected) < 1e-9, tostring(n) .. " != " .. expected) end
local spot = {id = "rock"}
TuFarmeoForeverOnlineDrops = {rock={pace = 100, coin = 100,
    drops = {{itemID, .1, 400, true}, {100, .01, 250, true}}}}
session.start("rock", {character="solo", level=50})
event("CHAT_MSG_LOOT", "Botín: " .. commodity .. "x2", "", "", "", "", "", 0, 0, "", 0, 1)

local noAH = market.estimate(spot)
check(noAH.perKill.copper, .01)
check(noAH.perKill.vendor, .00425)
assert(noAH.vendorFallback == 2)
assert(market.materialQuote(itemID).status == "missing")
assert(session.live().vendor == 800 and session.live().vendorFallback == 2)
local suffixQuote = market.sessionQuote({id = 100, link = gear})
assert(suffixQuote.auctionStatus == "no_exact_price" and not suffixQuote.auctionUnitCopper)
assert(market.sessionQuote({id = 100, link = gearBase}).auctionUnitCopper == 50000)

event("AUCTION_HOUSE_SHOW")
event("AUCTION_HOUSE_CLOSED")
advance(2)
local unchanged = market.revision
assert(not market.poll() and market.revision == unchanged)
basePrice = 15000 -- Auctionator finishes writing after the AH window closed.
local snapshotCalls = calls
for _=1, 10 do assert(not market.poll()) end
assert(calls == snapshotCalls, "no API reads per frame/tick burst")
advance(2)
assert(market.poll() and market.revision > unchanged)
local refreshed = market.estimate(spot)
assert(refreshed ~= noAH and refreshed.items[1].quote.unit == 15000 and refreshed.items[1].quote.source == "Auctionator")
check(refreshed.perKill.auction, .1425)
check(refreshed.perKill.vendor, .00025)
assert(refreshed.items[2].quote.status == "no_exact_price")
assert(session.live().auction == 28500 and session.live().vendor == 0)
assert(market.materialQuote(itemID).unit == 15000)
check(addon.materials.goldPerHour(1, market.materialQuote(itemID)), 1.425)

age = 4 -- Price aging with no AH event, scan, or DB callback.
advance(2)
assert(market.poll())
local expired = market.estimate(spot)
assert(expired.items[1].quote.status == "stale" and expired.items[1].vendorFallback)
assert(market.materialQuote(itemID).status == "stale")
assert(session.live().vendor == 800 and session.live().auction == 0)
age = 0
advance(2)
assert(session.live().auction == 28500, "HUD's session tick polls on its own")
local entry = assert(session.stop())
assert(entry.auctionNetCopper == 28500)
basePrice = 6000
advance(2)
assert(market.poll())
assert(entry.auctionNetCopper == 28500, "a re-quote must not rewrite archived receipts")
io.write("OK: shared unit quote, missing → current → expired, async scan after close, exact variants and immutable receipts\n")
