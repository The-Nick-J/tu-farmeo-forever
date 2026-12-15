local _, addon = ...
local market = { revision = 0 }
addon.market = market
local lootNames = addon.lootNames

local name = "TuFarmeoForever"
local copperPerGold = 10000
local auctionCommissionDivisor = 20
local maxAuctionAge = 3
local maxIntExact = 9007199254740991
local auctionRegistered
local function validCopper(value)
    return type(value) == "number" and value > 0 and value <= maxIntExact and value % 1 == 0
end
local requestedItems, cache, itemRevisions = {}, {}, {}
market.auctionRevision = 0
local diagnostic

local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function auctionAPI()
    local addon = plain(_G.Auctionator)
    local api = type(addon) == "table" and plain(addon.API)
    local v1 = type(api) == "table" and plain(api.v1)
    if type(v1) == "table" then return v1 end
end

local function auctionCall(method, argument)
    local api = auctionAPI()
    if not (api and type(api[method]) == "function") then return end
    local ok, result = pcall(api[method], name, argument)
    if ok then return plain(result) end
    if diagnostic then diagnostic("Auctionator", result) end
end

function market.netAuctionCopper(gross)
    return gross - math.ceil(gross / auctionCommissionDivisor)
end

local function freshPrice(link)
    if type(link) ~= "string" or link == "" then return end
    local api = auctionAPI()
    if not (api and type(api.GetAuctionAgeByItemLink) == "function"
        and type(api.IsAuctionDataExactByItemLink) == "function") then return end
    if auctionCall("IsAuctionDataExactByItemLink", link) ~= true then return end
    local price = auctionCall("GetAuctionPriceByItemLink", link)
    if type(price) ~= "number" or price <= 0 or price >= math.huge or price ~= price then return end
    local age = auctionCall("GetAuctionAgeByItemLink", link)
    if type(age) ~= "number" or age < 0 or age > maxAuctionAge or age ~= age then return end
    return market.netAuctionCopper(price)
end

-- Commodity price per unit, separate from the vendor fallback used in loot valuation.
function market.materialQuote(itemID)
    local api = auctionAPI()
    if not (api and type(api.GetAuctionPriceByItemID) == "function") then return {status = "unavailable"} end
    local price = auctionCall("GetAuctionPriceByItemID", itemID)
    if not validCopper(price) then return {status = "missing"} end
    local age = auctionCall("GetAuctionAgeByItemID", itemID)
    if type(age) ~= "number" or age < 0 or age >= math.huge or age ~= age then
        return {status = "unknownAge", unit = price}
    end
    return {status = age <= maxAuctionAge and "current" or "stale", unit = price, age = age}
end

local function itemInfo(item)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local info = getInfo and {getInfo(item.link or item.id)} or {}
    local itemName = plain(info[1])
    if not itemName and C_Item and C_Item.RequestLoadItemDataByID and not requestedItems[item.id] then
        requestedItems[item.id] = true
        C_Item.RequestLoadItemDataByID(item.id)
    end
    return itemName, plain(info[11]), plain(info[3]), plain(info[14]), plain(info[2])
end

local function isTradeable(quality, bindType, fallback)
    local pickup = Enum and Enum.ItemBind and Enum.ItemBind.OnAcquire or 1
    local quest = Enum and Enum.ItemBind and Enum.ItemBind.Quest or 4
    if type(quality) ~= "number" or type(bindType) ~= "number" then return fallback end
    return quality > 0 and bindType ~= pickup and bindType ~= quest
end

local function itemValue(item, sampleVendor)
    local itemName, vendor, quality, bindType, clientLink = itemInfo(item)
    if type(vendor) ~= "number" then vendor = sampleVendor end
    local auction
    if not item.vendorOnly and isTradeable(quality, bindType, item.tradeable == true) then
        auction = freshPrice(item.link or clientLink)
    end
    if auction and auction > (vendor or 0) then return auction, true, itemName end
    return vendor, false, itemName
end

function market.sessionQuote(item)
    local name, vendor, quality, bindType = itemInfo(item)
    local quote = { tradeable = isTradeable(quality, bindType, false), auctionStatus = "unavailable" }
    if type(vendor) == "number" and vendor >= 0 and vendor < math.huge then
        quote.vendorUnitCopper = vendor
    end
    if not name then
        quote.auctionStatus = "item_pending"
        return quote
    end
    local api = auctionAPI()
    if not (api and api.GetAuctionPriceByItemLink and api.GetAuctionAgeByItemLink and api.IsAuctionDataExactByItemLink) then
        return quote
    end
    -- The link API can fall back to a generic item price. Require Auctionator's exact-data check.
    if auctionCall("IsAuctionDataExactByItemLink", item.link) ~= true then
        quote.auctionStatus = "no_exact_price"
        return quote
    end
    local price = auctionCall("GetAuctionPriceByItemLink", item.link)
    local age = auctionCall("GetAuctionAgeByItemLink", item.link)
    if type(age) == "number" and age >= 0 and age < math.huge then quote.auctionAgeDays = age end
    if type(price) ~= "number" or price <= 0 or price >= math.huge or price % 1 ~= 0 then
        quote.auctionStatus = "no_price"
    elseif not quote.auctionAgeDays or quote.auctionAgeDays > maxAuctionAge then
        quote.auctionStatus = "not_current"
    else
        quote.auctionUnitCopper, quote.auctionStatus = price, "current"
    end
    return quote
end

local function scanShortcut()
    local parent = _G.AuctionHouseFrame
    if not parent or market.scanButton then return end
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(182, 20)
    button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -32, -2)
    button:SetText("Escanear con Auctionator")
    button:SetScript("OnClick", function()
        if not auctionAPI() then
            print("Tu Farmeo Forever: Auctionator no está disponible.")
            return
        end
        local tab = _G.AuctionatorTabs_Auctionator
        -- In Auctionator 352 the tab click only opens the native UI. The user starts the scan there.
        if tab and type(tab.Click) == "function" then pcall(tab.Click, tab) end
        local native = _G.AuctionatorConfigFrame and _G.AuctionatorConfigFrame.ScanButton
        local label = native and native.GetText and native:GetText() or "Escaneo completo"
        print(("Tu Farmeo Forever: en la pestaña Auctionator, pulsa %q."):format(label))
    end)
    market.scanButton = button
end

local function profile(spot)
    local localProfiles = _G.TuFarmeoForeverLocalMarket
    return localProfiles and localProfiles[spot.id] or spot.market
end

-- A fork may load on demand, change its API table or lack the scan callback.
-- Register only once per implementation and leave the material panel's lightweight
-- refresh available for versions that don't support this notification.
local function attachAuctionator()
    local api = auctionAPI()
    local register = api and api.RegisterForDBUpdate
    if type(register) ~= "function" or register == auctionRegistered then return end
    local ok, result = pcall(register, name, market.invalidate)
    if ok and result ~= false then
        auctionRegistered = register
    elseif diagnostic and not ok then
        diagnostic("Auctionator", result)
    end
end

function market.init(report)
    diagnostic = report
    local events = CreateFrame("Frame")
    events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", function(_, event, id, success)
        if event == "AUCTION_HOUSE_SHOW" then
            attachAuctionator()
            scanShortcut()
        elseif event == "ADDON_LOADED" then
            if id == "Auctionator" then attachAuctionator(); market.invalidate() end
        elseif plain(id) and requestedItems[id] == true and plain(success) then
            requestedItems[id] = "loaded"
            itemRevisions[id] = (itemRevisions[id] or 0) + 1
            cache = {}
            market.revision = market.revision + 1
        end
    end)
    attachAuctionator()
end

function market.itemRevision(id)
    return itemRevisions[id] or 0
end

function market.invalidate()
    cache = {}
    market.auctionRevision = market.auctionRevision + 1
    market.revision = market.revision + 1
end

function market.auctionatorAvailable()
    local api = auctionAPI()
    return api and type(api.GetAuctionPriceByItemID) == "function"
end

function market.estimate(spot)
    local profiles = _G.TuFarmeoForeverOnlineDrops
    local classic = _G.TuFarmeoForeverClassicDrops
    local model = profiles and profiles[spot.id] or classic and classic[spot.id]
    local spec = profile(spot)
    if not spec and not model then return end
    local hit = cache[spot.id]
    local now = GetTime()
    if hit and now - hit.time < 10 then return hit.value end
    local data = {vendor = 0, auction = 0, copper = 0, missing = 0, known = 0, model = model}
    if model and type(model.pace) == "number" and model.pace > 0 and model.pace < math.huge then
        local factor = model.pace / copperPerGold
        data.copper = (model.coin or 0) * factor
        for _, drop in ipairs(model.drops or {}) do
            local price, auction = itemValue({id = drop[1], tradeable = drop[4]}, drop[3])
            if price and price > 0 then
                local field = auction and "auction" or "vendor"
                data[field] = data[field] + price * drop[2] * factor
                data.known = data.known + 1
            else
                data.missing = data.missing + 1
            end
        end
    end
    if data.known == 0 and spec and spec.quotes then
        data.quotes = {}
        for _, item in ipairs(spec.quotes) do
            local id = lootNames.quoteID(item)
            local price, auction, clientName = itemValue({id = id, link = item.link,
                vendorOnly = item.vendorOnly, tradeable = item.tradeable})
            if price and price > 0 then
                local label = lootNames.name(id, clientName) or ("Objeto #%d · nombre esMX pendiente"):format(id)
                data.quotes[#data.quotes + 1] = {name = label, price = price / copperPerGold, auction = auction}
            end
        end
    end
    cache[spot.id] = {time = now, value = data}
    return data
end
