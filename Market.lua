local _, addon = ...
local L = addon.L or function(text) return text end
local market = { revision = 0 }
addon.market = market
local lootNames = addon.lootNames

local name = "TuFarmeoForever"
local copperPerGold = 10000
local auctionCommissionDivisor = 20
local maxAuctionAge = 3
local maxIntExact = 9007199254740991
local auctionRegistered
local function positiveInteger(value)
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

local function exactPrice(itemLink)
    local api = auctionAPI()
    if not (api and type(api.GetAuctionAgeByItemLink) == "function"
        and type(api.GetAuctionPriceByItemLink) == "function"
        and type(api.IsAuctionDataExactByItemLink) == "function") then return nil, "unavailable" end
    if type(itemLink) ~= "string" or itemLink == "" then return nil, "no_item_link" end
    if auctionCall("IsAuctionDataExactByItemLink", itemLink) ~= true then return nil, "no_exact_price" end
    local price = auctionCall("GetAuctionPriceByItemLink", itemLink)
    if not positiveInteger(price) then return nil, "no_price" end
    local age = auctionCall("GetAuctionAgeByItemLink", itemLink)
    if type(age) ~= "number" or age < 0 or age >= math.huge or age ~= age then return nil, "not_current" end
    if age > maxAuctionAge then return nil, "not_current", age end
    return price, "current", age
end

-- Commodity price per unit, separate from the vendor fallback used in loot valuation.
function market.materialQuote(itemID)
    local api = auctionAPI()
    if not (api and type(api.GetAuctionPriceByItemID) == "function") then return {status = "unavailable"} end
    local price = auctionCall("GetAuctionPriceByItemID", itemID)
    if not positiveInteger(price) then return {status = "missing"} end
    local age = auctionCall("GetAuctionAgeByItemID", itemID)
    if type(age) ~= "number" or age < 0 or age >= math.huge or age ~= age then
        return {status = "unknownAge", unit = price}
    end
    return {status = age <= maxAuctionAge and "current" or "stale", unit = price, age = age}
end

local function requestItem(id, attempt)
    requestedItems[id] = attempt
    C_Item.RequestLoadItemDataByID(id)
end

local function itemInfo(item)
    local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
    local link = type(item.link) == "string" and item.link ~= "" and item.link or nil
    local id = item.id or (link and tonumber(link:match("item:(%d+)")))
    if not link and not positiveInteger(id) then return end
    local info = getInfo and {getInfo(link or id)} or {}
    local itemName = plain(info[1])
    if not itemName and positiveInteger(id) and C_Item and C_Item.RequestLoadItemDataByID and not requestedItems[id] then
        requestItem(id, 1)
    end
    return itemName, plain(info[11]), plain(info[3]), plain(info[14]), link or plain(info[2]), plain(info[10])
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
        local gross = exactPrice(clientLink)
        auction = gross and market.netAuctionCopper(gross)
    end
    if auction and auction > (vendor or 0) then return auction, true, itemName end
    return vendor, false, itemName
end

function market.sessionQuote(item)
    local name, vendor, quality, bindType, clientLink = itemInfo(item)
    local quote = { tradeable = isTradeable(quality, bindType, false), auctionStatus = "unavailable" }
    if type(vendor) == "number" and vendor >= 0 and vendor < math.huge then
        quote.vendorUnitCopper = vendor
    end
    if not name then
        quote.auctionStatus = "item_pending"
        return quote
    end
    if quote.tradeable then
        quote.auctionUnitCopper, quote.auctionStatus, quote.auctionAgeDays = exactPrice(clientLink)
    else
        quote.auctionStatus = "not_tradeable"
    end
    return quote
end

local function scanShortcut()
    local parent = _G.AuctionHouseFrame or _G.AuctionFrame
    if not parent or market.scanButton then return end
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(265, 22)
    button:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -32, -2)
    button:SetText(L("Actualizar precios · Tu Farmeo Forever"))
    button:SetScript("OnClick", function()
        if not auctionAPI() then
            print(L("Tu Farmeo Forever: Auctionator no está disponible."))
            return
        end
        local tab = _G.AuctionatorTabs_Auctionator
        -- Use the native scan mode and cooldown in the original hardware click.
        if tab and type(tab.Click) == "function" then pcall(tab.Click, tab) end
        local native = _G.AuctionatorConfigFrame and _G.AuctionatorConfigFrame.ScanButton
        if native and type(native.Click) == "function" then
            if native.IsEnabled and not native:IsEnabled() then
                print(L("Tu Farmeo Forever · Auctionator aún no permite otro escaneo."))
                return
            end
            local ok = pcall(native.Click, native)
            if ok then return end
        end
        local label = native and native.GetText and native:GetText() or L("Escaneo completo")
        print(L("Tu Farmeo Forever: en la pestaña Auctionator, pulsa %q."):format(label))
    end)
    market.scanButton = button
end

local function profile(spot)
    local localProfiles = _G.TuFarmeoForeverLocalMarket
    return localProfiles and localProfiles[spot.id] or spot.market
end

function market.lootList(spot, area)
    local items, seen = {}, {}
    local estimate = market.estimate(spot, area)
    local model = estimate and estimate.model
    local spec = profile(spot)
    local function add(id)
        if positiveInteger(id) and not seen[id] then
            items[#items+1] = id
            seen[id] = true
        end
    end
    for _, item in ipairs(spec and spec.quotes or {}) do add(lootNames.quoteID(item)) end
    for _, drop in ipairs(model and model.drops or {}) do add(drop[1]) end
    return items
end

function market.lootPrice(id)
    local name, vendor, quality, bind, link, texture = itemInfo({id=id})
    local price, status
    if name and isTradeable(quality, bind, false) then price, status = exactPrice(link) end
    return lootNames.name(id, name) or name or (L("Objeto #") .. id), texture, price, vendor, status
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
        elseif plain(id) and requestedItems[id] then
            local attempt = requestedItems[id]
            if plain(success) then
                requestedItems[id] = nil
                itemRevisions[id] = (itemRevisions[id] or 0) + 1
                cache = {}
                market.revision = market.revision + 1
            elseif type(attempt) == "number" and attempt < 3 and C_Timer and C_Timer.After then
                -- Both item events may report the same failure. Queue only one retry.
                requestedItems[id] = "waiting"
                C_Timer.After(attempt * 2, function()
                    if requestedItems[id] == "waiting" then requestItem(id, attempt + 1) end
                end)
            end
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

function market.estimate(spot, areaIndex)
    local profiles = _G.TuFarmeoForeverOnlineDrops
    local classic = _G.TuFarmeoForeverClassicDrops
    local model = profiles and profiles[spot.id] or classic and classic[spot.id]
    local spec = profile(spot)
    if not spec and not model then return end
    local sector = model and model.areas and model.areas[areaIndex]
    model = sector or model
    local key = sector or spot.id
    local hit = cache[key]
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
            elseif price ~= 0 or drop[4] ~= false then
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
                local label = lootNames.name(id, clientName) or L("Objeto #%d · nombre esMX pendiente"):format(id)
                data.quotes[#data.quotes + 1] = {name = label, price = price / copperPerGold, auction = auction}
            end
        end
    end
    cache[key] = {time = now, value = data}
    return data
end
