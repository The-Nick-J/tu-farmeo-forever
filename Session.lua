local _, addon = ...
local L = addon.L or function(text) return text end
local session = { revision = 0 }
addon.session = session

local market = addon.market
local active, history, formats, onReward
local persistence, characterAtInit, readProfessionRank
local measurementSequence = 0
local lastLineIDs, recentLines, recentIndex = {}, {}, 0
local openedTransactions = {}
local transactionEvents = {
    MAIL_SHOW = "mail", MAIL_CLOSED = "mail",
    MERCHANT_SHOW = "merchant", MERCHANT_CLOSED = "merchant",
    TRADE_SHOW = "trade", TRADE_CLOSED = "trade",
    AUCTION_HOUSE_SHOW = "auction", AUCTION_HOUSE_CLOSED = "auction",
}
local copperPerGold = 10000
local minRun, minRuns, minTime = 300, 2, 900
local lootEvent, moneyEvent = "CHAT_MSG_LOOT", "CHAT_MSG_MONEY"

local function plain(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function escape(text)
    return (text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

-- Map capture order to argument order for localized formats such as %2$d ... %1$s.
local function compile(format)
    if type(format) ~= "string" then return end
    local parts, order = { "^" }, {}
    local cursor, nextArgument = 1, 1
    while true do
        local first, last, position, kind = format:find("%%(%d+)%$([sd])", cursor)
        local simpleFirst, simpleLast, simple = format:find("%%([sd])", cursor)
        if simpleFirst and (not first or simpleFirst < first) then
            first, last, position, kind = simpleFirst, simpleLast, nil, simple
        end
        if not first then break end
        parts[#parts + 1] = escape(format:sub(cursor, first - 1))
        parts[#parts + 1] = kind == "d" and "(%d+)" or "(.+)"
        order[#order + 1] = tonumber(position) or nextArgument
        nextArgument = nextArgument + 1
        cursor = last + 1
    end
    if #order == 0 then return end
    parts[#parts + 1] = escape(format:sub(cursor))
    parts[#parts + 1] = "$"
    return { pattern = table.concat(parts), order = order }
end

local function parse(format, text)
    if not format then return end
    local captures = { text:match(format.pattern) }
    if captures[1] == nil then return end
    local arguments = {}
    for index, argument in ipairs(format.order) do
        arguments[argument] = captures[index]
    end
    return arguments[1], arguments[2]
end

local function loadFormats()
    local result = {
        single = compile(LOOT_ITEM_SELF),
        stack = compile(LOOT_ITEM_SELF_MULTIPLE),
    }
    return result
end

local function seenLine(event, lineID)
    local key = event .. lineID
    if active.lines[key] or lastLineIDs[key] then return true end
    active.lines[key] = true
    -- Keep recent IDs across adjacent sessions without retaining the entire client history.
    recentIndex = recentIndex % 128 + 1
    if recentLines[recentIndex] then lastLineIDs[recentLines[recentIndex]] = nil end
    recentLines[recentIndex], lastLineIDs[key] = key, true
end

local function skip()
    active.skipped = active.skipped + 1
    active.summaryChanged = true
end

local function elapsedTime(current, now)
    now = now or GetTime()
    local paused = current.pausedSeconds or 0
    if current.pausedAt then paused = paused + math.max(0, now - current.pausedAt) end
    return math.max(0, now - current.started - paused), paused
end

local function scopeMapID(value)
    value = plain(value)
    return type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0 and value or nil
end

-- Check subzones through their parent; do not trust a cached/secret position.
local function inScope(target)
    if not (C_Map and type(C_Map.GetBestMapForUnit) == "function") then return nil end
    local ok, here = pcall(C_Map.GetBestMapForUnit, "player")
    here = ok and scopeMapID(here)
    if not here then return nil end
    for _ = 1, 8 do
        if here == target then return true end
        if type(C_Map.GetMapInfo) ~= "function" then break end
        local readOK, info = pcall(C_Map.GetMapInfo, here)
        local parent = readOK and type(plain(info)) == "table" and scopeMapID(info.parentMapID)
        if not parent or parent == here then break end
        here = parent
    end
    return false
end

local onStatusChanged, shownSpot, shownPaused, shownReason

function session.status()
    if not active then return end
    local reason = active.manualPause and "manual" or next(openedTransactions) and "gestión"
        or active.afk and "ausencia" or active.outOfScope and "zona" or nil
    return active.spotID, active.pausedAt ~= nil, reason
end

function session.watchStatus(callback)
    onStatusChanged = callback
end

local function notifyStatus()
    local spot, paused, reason = session.status()
    if spot == shownSpot and paused == shownPaused and reason == shownReason then return end
    shownSpot, shownPaused, shownReason = spot, paused, reason
    if onStatusChanged then onStatusChanged() end
end

-- Only a loot message and a positive wallet change together count as coins.
-- Each side expires independently, even if the next event is of the same kind.
local moneyCorrelationWindow, maxMoneyNotices = .75, 16
local function unmatchedMoney(current)
    current.moneyExpired = (current.moneyExpired or 0) + 1
    skip()
end
local function expireMoney(current, reset)
    local now = GetTime()
    local notices = current.moneyNotices
    while notices and notices[1] and (reset or now - notices[1] > moneyCorrelationWindow) do
        table.remove(notices, 1)
        unmatchedMoney(current)
    end
    if current.pendingMoneyGainAt and (reset or now - current.pendingMoneyGainAt > moneyCorrelationWindow) then
        current.pendingMoneyGainAt, current.pendingMoneyGain = nil, nil
    end
end

local function syncTransactionPause()
    if not active then return end
    local shouldPause = next(openedTransactions) ~= nil or active.afk == true or active.manualPause == true or active.outOfScope
    if shouldPause and not active.pausedAt then
        expireMoney(active, true)
        active.pausedAt = GetTime()
    elseif not shouldPause and active.pausedAt then
        active.moneyBalance = GetMoney and plain(GetMoney())
        active.pausedSeconds = (active.pausedSeconds or 0) + math.max(0, GetTime() - active.pausedAt)
        active.pausedAt = nil
    end
    notifyStatus()
end

local function checkScope(leavingWorld)
    if not active or not active.scopeMap then return end
    local verified = not leavingWorld and not active.scopeTransition and inScope(active.scopeMap)
    active.outOfScope = verified ~= true
    syncTransactionPause()
end

local function groupRead()
    local grouped, known
    if type(IsInGroup) == "function" then
        local ok, value = pcall(IsInGroup)
        value = ok and plain(value)
        if ok and type(value) == "boolean" then
            known, grouped = true, value
        end
    end
    if type(GetNumGroupMembers) == "function" then
        local ok, count = pcall(GetNumGroupMembers)
        count = ok and plain(count)
        if type(count) == "number" and count >= 0 and count < math.huge and count % 1 == 0 then
            known = true
            grouped = grouped or count > 1
        end
    end
    if known then return grouped == true end
end

-- Use the same normalized camp contour as the world map, not the chosen
-- label or the closest map pin. If the client cannot locate us, exclude it.
function session.sectorOutline(spot, area)
    if not area then return end
    if spot.outlines and spot.outlines[area] then return spot.outlines[area] end
    local outlines = _G.TuFarmeoForeverLocalOutlines
    local polygon = outlines and outlines[spot.id] and outlines[spot.id][area]
    if not (polygon and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapRectOnMap) then return end
    local okLayers, layers = pcall(C_Map.GetMapArtLayers, 947)
    local layer = okLayers and type(plain(layers)) == "table" and layers[1]
    local width = layer and plain(layer.layerWidth)
    local height = layer and plain(layer.layerHeight)
    local okRect, l, r, t, b = pcall(C_Map.GetMapRectOnMap, spot.map, 947)
    l,r,t,b = plain(l),plain(r),plain(t),plain(b)
    if not (okRect and type(width) == "number" and width > 0 and type(height) == "number" and height > 0
        and type(l) == "number" and type(r) == "number" and r > l
        and type(t) == "number" and type(b) == "number" and b > t) then return end
    local normalized = {}
    for _, point in ipairs(polygon) do
        normalized[#normalized+1] = {(point[1] / width - l) / (r-l), (point[2] / height - t) / (b-t)}
    end
    return normalized
end

local function withinSector(current)
    local polygon = current.sectorOutline
    if not (polygon and #polygon >= 3 and C_Map and C_Map.GetPlayerMapPosition) then return false end
    local ok, position = pcall(C_Map.GetPlayerMapPosition, current.scopeMap, "player")
    position = ok and plain(position)
    if not position or type(position.GetXY) ~= "function" then return false end
    local read, x, y = pcall(position.GetXY, position)
    x, y = plain(x), plain(y)
    if not (read and type(x) == "number" and type(y) == "number" and x > 0 and x <= 1 and y > 0 and y <= 1) then return false end
    local previous, inside = polygon[#polygon], false
    for _, point in ipairs(polygon) do
        if (point[2] > y) ~= (previous[2] > y)
            and x < point[1] + (y-point[2])*(previous[1]-point[1])/(previous[2]-point[2]) then inside = not inside end
        previous = point
    end
    return inside
end

local function checkCalibration(force)
    if not active or active.pausedAt then return end
    local grouped = groupRead()
    if grouped then active.nonSolo = true
    elseif grouped == nil then active.unverifiedGroup = true
    else active.groupChecked = true end
    if active.areaIndex and not active.sectorInvalid and not withinSector(active) then active.sectorInvalid = true end
    if not active.materialID or not active.gatherProfession or active.inconsistentTier then return end
    local now = GetTime()
    if not force and active.lastCalibrationCheck and now - active.lastCalibrationCheck < 2 then return end
    active.lastCalibrationCheck = now
    local rank = readProfessionRank and plain(readProfessionRank(active.gatherProfession))
    local tier
    if type(rank) == "number" and rank >= 1 and rank < math.huge then
        for _, threshold in ipairs(active.gatherThresholds or {}) do
            if rank >= threshold then tier = threshold end
        end
    end
    if not tier or tier ~= active.gatherTier then active.inconsistentTier = true end
end

-- A pooled drop profile for several NPCs may have a different mix from the
-- player's kills. Only calibrate against a sector with one explicit NPC.
function session.paceNPC(model)
    local npcs = model and (model.npcs or model.enemyIDs)
    if model and not model.classic and not model.skinning and type(npcs) == "table" and #npcs == 1 then
        return scopeMapID(npcs[1])
    end
end

local combatEvent = "COMBAT_LOG_EVENT_UNFILTERED"
local combatFrame

local function stopPaceCapture()
    if combatFrame and combatFrame.UnregisterEvent then combatFrame:UnregisterEvent(combatEvent) end
end

local function startPaceCapture(npc)
    if not (persistence and persistence.combatDiagnostic == true and active.combatScope and active.areaIndex and active.sectorOutline and scopeMapID(npc)
        and type(UnitGUID) == "function" and type(CombatLogGetCurrentEventInfo) == "function") then return end
    local guid = plain(UnitGUID("player"))
    if type(guid) ~= "string" or guid ~= active.character then return end
    local ok, registered = pcall(combatFrame.RegisterEvent, combatFrame, combatEvent)
    if ok and registered ~= false then
        active.pace = {npc = npc, player = guid, kills = 0, seen = {}}
    end
end

local function observeKill()
    local pace = active and active.pace
    if not pace or pace.invalid or active.pausedAt then return end
    local ok, _, kind, _, source, _, _, _, target = pcall(CombatLogGetCurrentEventInfo)
    if not ok or type(plain(kind)) ~= "string" then pace.invalid = true; return end
    if kind ~= "PARTY_KILL" then return end
    source, target = plain(source), plain(target)
    if type(source) ~= "string" then pace.invalid = true; return end
    if source ~= pace.player then return end
    if type(target) ~= "string" then pace.invalid = true; return end
    local npc = tonumber(target:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-[%da-fA-F]+$"))
    if not npc then return end
    checkScope(false)
    checkCalibration(false)
    if active.pausedAt or active.sectorInvalid or active.nonSolo or active.unverifiedGroup then return end
    -- Evidence the client emitted attributable kills, even if this NPC differs.
    pace.observed = true
    if npc ~= pace.npc or pace.seen[target] then return end
    if pace.kills >= 10000 then pace.invalid = true; return end
    pace.seen[target], pace.kills = true, pace.kills + 1
end

local function calibrationID()
    local wall = GetServerTime and scopeMapID(GetServerTime())
    if not wall then return end
    local old = persistence and scopeMapID(persistence.measurementSequence) or 0
    measurementSequence = math.max(measurementSequence, old) + 1
    if persistence then persistence.measurementSequence = measurementSequence end
    return ("%d:%d"):format(wall,measurementSequence)
end

function session.measurement()
    if not active or not active.materialID then return end
    local reason = active.nonSolo and "grupo" or active.unverifiedGroup and "grupo sin confirmar"
        or active.inconsistentTier and "habilidad no comparable" or nil
    return active.materialID, reason
end

local function quoteItem(item, force)
    local itemRevision, auctionRevision = market.itemRevision(item.id), market.auctionRevision
    if force or not item.quote or item.auctionRevision ~= auctionRevision or item.itemRevision ~= itemRevision then
        item.quote = market.sessionQuote(item)
        item.auctionRevision, item.itemRevision = auctionRevision, itemRevision
    end
    return item.quote
end

local function lootValue(quote, units)
    local gross = quote.auctionUnitCopper and units * quote.auctionUnitCopper
    local net = gross and market.netAuctionCopper(gross)
    local vendor = quote.vendorUnitCopper and units * quote.vendorUnitCopper
    if net and quote.tradeable and net > (vendor or 0) then
        return net, "Auctionator", gross, net, vendor
    elseif vendor and vendor > 0 then
        return vendor, "vendedor", gross, net, vendor
    elseif vendor == 0 and quote.auctionStatus == "not_tradeable" then
        return 0, "sin venta", gross, net, vendor
    end
    return 0, "sin valor", gross, net, vendor
end

local function isExceptional(samples, value, minimum, index)
    if value <= 0 then return false, index end
    local special = false
    if #samples >= 6 then
        local ordered = {}
        for i, sample in ipairs(samples) do ordered[i] = sample end
        table.sort(ordered)
        local middle = math.floor((#ordered + 1) / 2)
        local median = (ordered[middle] + ordered[math.floor(#ordered / 2) + 1]) / 2
        special = value >= math.max(2 * median, median + minimum)
    end
    index = index % 12 + 1
    samples[index] = value
    return special, index
end

local function flushReward(current, notify)
    local batch = current.batch
    if not batch then return end
    current.batch = nil
    local value = batch.coins
    for key, units in pairs(batch.items) do
        value = value + lootValue(quoteItem(current.items[key]), units)
    end
    local special, coinsSpecial
    special, current.valueIndex = isExceptional(current.values, value, 500, current.valueIndex)
    coinsSpecial, current.coinIndex = isExceptional(current.coinValues, batch.coins, 200, current.coinIndex)
    current.bestReward = math.max(current.bestReward, value)
    current.streak = current.lastPickup and batch.time - current.lastPickup <= 7 and current.streak + 1 or 1
    current.lastPickup = batch.time
    if notify then onReward(value, batch.coins, current.streak, special, coinsSpecial, batch.quality) end
end

function session.setManualPause(paused)
    if not active then return false end
    paused = paused == true
    if paused and not active.manualPause then flushReward(active, false) end
    active.manualPause = paused
    syncTransactionPause()
    return true
end

local function recordReward(copper, itemKey, units)
    if not onReward then return end
    local current = active
    local batch = current.batch
    if not batch then
        batch = {coins = 0, items = {}, time = GetTime()}
        current.batch = batch
        C_Timer.After(.28, function()
            if active == current and current.batch == batch then flushReward(current, true) end
        end)
    end
    if itemKey then
        batch.items[itemKey] = (batch.items[itemKey] or 0) + units
    else
        batch.coins = batch.coins + copper
    end
end

local function addLoot(text, lineID, trusted)
    local link, units = parse(formats.stack, text)
    if not link then link, units = parse(formats.single, text), 1 end
    if not link or lineID and seenLine(lootEvent, lineID) then return end
    local itemString = link:match("|H(item:%d+[^|]*)|h[^|]*|h|r$")
        or link:match("|H(item:%d+[^|]*)|h[^|]*|h$")
    local id = itemString and tonumber(itemString:match("^item:(%d+)"))
    units = tonumber(units)
    if not id or id <= 0 or id >= math.huge or not units or units <= 0 or units >= math.huge then
        if link:find("|Hitem:", 1, true) then skip() end
        return
    end
    if not trusted then skip(); return end
    local item = active.items[itemString]
    if item then
        item.quantity = item.quantity + units
    else
        active.items[itemString] = { id = id, link = link, quantity = units }
    end
    active.changed = true
    recordReward(nil, itemString, units)
    if active.batch and GetItemInfo then
        local quality = select(3, GetItemInfo(link))
        if type(quality) == "number" and quality >= 2 and quality <= 4 then
            active.batch.quality = math.max(active.batch.quality or 0, quality)
        end
    end
end

local function correlateMoney(current)
    if not current.pendingMoneyGain or not (current.moneyNotices and current.moneyNotices[1]) then return end
    table.remove(current.moneyNotices, 1)
    local copper = current.pendingMoneyGain
    current.moneyMatched = (current.moneyMatched or 0) + 1
    current.pendingMoneyGainAt, current.pendingMoneyGain = nil, nil
    current.coins = current.coins + copper
    current.summaryChanged = true
    recordReward(copper)
end

local function addMoney(lineID)
    if lineID and seenLine(moneyEvent, lineID) then return end
    local current = active
    current.moneyMessages = (current.moneyMessages or 0) + 1
    expireMoney(current)
    -- Distinct loot lines can precede successive wallet updates. Never infer a
    -- second credit from the text or from a duplicate without a usable line ID.
    local notices = current.moneyNotices or {}
    current.moneyNotices = notices
    if notices[1] and not lineID then return end
    if #notices >= maxMoneyNotices then unmatchedMoney(current); return end
    notices[#notices + 1] = GetTime()
    correlateMoney(current)
end

local function observeWallet(current)
    local balance = GetMoney and plain(GetMoney())
    if type(balance) ~= "number" or balance < 0 or balance >= math.huge or balance ~= balance then
        current.moneyBalance = nil
        expireMoney(current, true)
        return
    end
    local previous = current.moneyBalance
    current.moneyBalance = balance
    if type(previous) ~= "number" then return end
    local delta, now = balance - previous, GetTime()
    if current.pausedAt or current.manualPause or current.outOfScope or next(openedTransactions) then
        expireMoney(current, true)
        return
    end
    expireMoney(current, delta < 0)
    if delta <= 0 then return end
    -- A newer credit supersedes an unmatched one. Never sum unrelated credits.
    current.moneyGains = (current.moneyGains or 0) + 1
    current.pendingMoneyGain = delta
    current.pendingMoneyGainAt = now
    correlateMoney(current)
end

function session.moneyDiagnostic()
    if not active then return L("Tu Farmeo Forever · Sin sesión activa.") end
    return L("Monedas desde la última carga · %d mensajes · %d aumentos · %d coincidencias · %d sin confirmar"):format(
        active.moneyMessages or 0, active.moneyGains or 0, active.moneyMatched or 0, active.moneyExpired or 0)
end

function session.start(spotID, profile)
    if active then return end
    profile = type(profile) == "table" and profile or {}
    active = { spotID = spotID, started = GetTime(), coins = 0, items = {}, lines = {},
        character = profile.character, level = profile.level, class = profile.class,
        profession = profile.profession, scopeMap = scopeMapID(profile.scopeMap),
        combatScope = profile.combatScope == true and scopeMapID(profile.scopeMap) ~= nil,
        paceNPC = scopeMapID(profile.paceNPC),
        combatRunID = profile.combatScope and calibrationID() or nil, areaIndex = scopeMapID(profile.areaIndex), sectorOutline = profile.sectorOutline,
        materialID = scopeMapID(profile.materialID), gatherTier = scopeMapID(profile.gatherTier),
        gatherProfession = profile.gatherProfession, gatherThresholds = profile.gatherThresholds,
        measurementID = scopeMapID(profile.materialID) and calibrationID() or nil, deaths = 0, afk = UnitIsAFK and UnitIsAFK("player") or false,
        changed = true, skipped = 0, bestReward = 0, streak = 0,
        pausedSeconds = 0,
        values = {}, coinValues = {}, valueIndex = 0, coinIndex = 0,
        available = formats.single ~= nil and formats.stack ~= nil and session.eventsAvailable,
        moneyBalance = GetMoney and plain(GetMoney()) }
    checkScope(false)
    syncTransactionPause()
    checkCalibration(true)
    startPaceCapture(profile.paceNPC)
end

function session.running()
    return active ~= nil
end

local function nonnegative(value)
    if type(value) == "number" and value >= 0 and value < math.huge then return value end
end

-- Keep only the three most valuable stacks; never sort the entire bag on a HUD tick.
local function keepLootLeader(leaders, key, item)
    if type(item) ~= "table" or not nonnegative(item.totalCopper) or item.totalCopper <= 0
        or not scopeMapID(item.quantity) or not scopeMapID(item.itemID) then return end
    key = tostring(key)
    for index = 1, 3 do
        local other = leaders[index]
        if not other or item.totalCopper > other.item.totalCopper
            or item.totalCopper == other.item.totalCopper and key < other.key then
            table.insert(leaders, index, {key = key, item = item})
            leaders[4] = nil
            return
        end
    end
end

function session.lootLeaders(loot)
    local leaders = {}
    if type(loot) == "table" then
        for key, item in pairs(loot) do keepLootLeader(leaders, key, item) end
    end
    return leaders
end

function session.sortedLoot(loot)
    local rows = {}
    if type(loot) ~= "table" then return rows end
    for key, item in pairs(loot) do
        if type(item) == "table" and nonnegative(item.totalCopper)
            and scopeMapID(item.itemID) and scopeMapID(item.quantity) then
            rows[#rows + 1] = {key=tostring(key), item=item}
        end
    end
    table.sort(rows, function(a, b)
        if a.item.totalCopper ~= b.item.totalCopper then return a.item.totalCopper > b.item.totalCopper end
        return a.key < b.key
    end)
    return rows
end

-- Only called by the open Details view after live() refreshed the quotes.
-- Cache by totals identity; neither the timer nor page navigation recotizes loot.
local lastLootTotals, lastLootRows
function session.liveLoot(totals)
    if not active or totals ~= active.totals then return {} end
    if lastLootTotals == totals then return lastLootRows end
    local items = {}
    for key, item in pairs(active.items) do
        local value, source = lootValue(item.quote, item.quantity)
        items[key] = {itemID=item.id, link=item.link, quantity=item.quantity, totalCopper=value, source=source}
    end
    lastLootTotals, lastLootRows = totals, session.sortedLoot(items)
    return lastLootRows
end

local function totals(snapshot)
    local result = { coins = active.coins, vendor = 0, auction = 0, missing = 0, noAuction = 0, vendorFallback = 0, quantity = 0,
        skipped = active.skipped, available = active.available }
    result.lootByID = {}
    if not snapshot then result.leaders = {} end
    if snapshot then result.loot = {} end
    for key, item in pairs(active.items) do
        local quote, units = quoteItem(item, snapshot), item.quantity
        local value, source, gross, net, vendor = lootValue(quote, units)
        if source == "Auctionator" then
            result.auction = result.auction + value
        elseif source == "vendedor" then
            result.vendor = result.vendor + value
            if quote.tradeable and not gross then result.vendorFallback = result.vendorFallback + units end
        elseif source == "sin valor" then
            result.missing = result.missing + units
        end
        if not gross then result.noAuction = result.noAuction + units end
        result.quantity = result.quantity + units
        result.lootByID[item.id] = (result.lootByID[item.id] or 0) + units
        if snapshot then
            result.loot[key] = {
                itemID = item.id, link = item.link, quantity = units, source = source,
                auctionSource = gross and "Auctionator" or nil, auctionStatus = quote.auctionStatus,
                auctionAgeDays = quote.auctionAgeDays, auctionUnitCopper = quote.auctionUnitCopper,
                auctionGrossCopper = gross, auctionNetCopper = net,
                vendorUnitCopper = quote.vendorUnitCopper, vendorTotalCopper = vendor,
                totalCopper = source == "Auctionator" and net or (vendor or 0),
            }
        elseif value > 0 then
            -- Reject stacks that cannot enter the bounded list without allocating a row.
            local third = result.leaders[3]
            if not third or value >= third.item.totalCopper then
                keepLootLeader(result.leaders, key, {itemID=item.id, link=item.link,
                    quantity=units, source=source, totalCopper=value})
            end
        end
    end
    return result
end

function session.live()
    if not active then return end
    market.poll()
    expireMoney(active)
    checkScope(false)
    checkCalibration(false)
    local revision = market.revision
    if active.changed or active.revision ~= revision then
        active.totals = totals(false)
        active.revision, active.changed, active.summaryChanged = revision, false, false
    elseif active.summaryChanged then
        active.totals.coins, active.totals.skipped = active.coins, active.skipped
        active.summaryChanged = false
    end
    local elapsed = elapsedTime(active)
    local _, paused, reason = session.status()
    return active.totals, elapsed, paused, reason
end

-- Read-only HUD preview after live() has refreshed the evidence.
-- Today's market and the full sample are still evaluated when Top is opened.
function session.topLiveStatus(elapsed, total)
    if not active or not active.combatScope or not total then return end
    if not active.combatRunID then return L("Top · Registro no verificable"), "excluded" end
    if active.nonSolo then return L("Top · No cuenta: sesión en grupo"), "excluded" end
    if active.unverifiedGroup or not active.groupChecked then return L("Top · No cuenta: solitario sin confirmar"), "excluded" end
    if active.sectorInvalid then return L("Top · No cuenta: sector sin verificar"), "excluded" end
    if not total.available or total.skipped > 0 then return L("Top · No cuenta: captura incompleta"), "excluded" end
    if total.missing > 0 then return L("Top · Botín pendiente de valoración"), "waiting" end
    local remaining = math.ceil(minRun - (elapsed or 0))
    if remaining > 0 then
        return L("Top · Faltan %d:%02d activos para esta muestra"):format(math.floor(remaining/60), remaining%60), "waiting"
    end
    return active.areaIndex and L("Top · Muestra de sector lista para guardar")
        or L("Top · Muestra de ruta lista para guardar"), "ready"
end

function session.personalProgress(count, seconds)
    return L("%d/%d sesiones · %.1f/%d min activos"):format(math.min(count, minRuns), minRuns,
        math.min(seconds, minTime) / 60, minTime / 60)
end

local function runIssue(entry, character, level, class, area, now)
    if entry.capture ~= "loot" or entry.combatScope ~= true
        or type(entry.combatRunID) ~= "string" or entry.combatRunID == "" then
        return "Registro de combate no verificable"
    end
    if entry.nonSolo then return "Sesión en grupo" end
    if entry.groupChecked ~= true or entry.unverifiedGroup then return "No se pudo confirmar que jugaras solo" end
    if entry.areaIndex ~= area or (area and entry.sectorVerified ~= true) then return "Sector sin verificar" end
    if not nonnegative(entry.seconds) or entry.seconds < minRun then return "Menos de %d minutos activos" end
    if entry.character ~= character or type(entry.level) ~= "number" or type(level) ~= "number"
        or not (math.abs(entry.level - level) <= 2) or (class and entry.class ~= class) then
        return "Personaje, clase o nivel no comparable"
    end
    local captured = nonnegative(entry.capturedAt)
    local age = now and captured and now - captured
    if not age or age < 0 or age > 30 * 86400 then return "Fuera de la ventana de 30 días" end
end

local function comparableRun(...)
    return runIssue(...) == nil
end

local function captureIssue(entry)
    if entry.captureAvailable ~= true or entry.skipped ~= 0 or type(entry.loot) ~= "table"
        or not nonnegative(entry.coinsCopper) then return "Botín registrado de forma incompleta" end
end

-- Diagnostic rate of recorded player-attributed events only. The API gives no
-- coverage guarantee for pets, guardians, shared tags or filtered events.
-- Keep this rate out of economic estimates and ranking.
function session.recordedKillPace(sessionsBySpot, spotID, character, level, class, area, npc)
    if not character or not scopeMapID(area) or not scopeMapID(npc) then return end
    local now = GetServerTime and nonnegative(plain(GetServerTime()))
    local kills, seconds, wallSeconds, count, seen = 0, 0, 0, 0, {}
    for _, entry in ipairs((sessionsBySpot or {})[spotID] or {}) do
        if comparableRun(entry, character, level, class, area, now) and not seen[entry.combatRunID]
            and entry.paceNPC == npc then
            seen[entry.combatRunID] = true
            local n, wall = nonnegative(entry.recordedKills), nonnegative(entry.wallSeconds)
            -- No attributable event is ambiguous. Abstain instead of dropping
            -- potentially slow runs from the denominator.
            if not n or n % 1 ~= 0 or n > 10000 or not wall or wall < entry.seconds then return end
            kills, seconds, wallSeconds, count = kills + n, seconds + entry.seconds, wallSeconds + wall, count + 1
        end
    end
    if count >= minRuns and seconds >= minTime and kills > 0 then
        return kills * 3600 / seconds, kills, seconds, count, kills * 3600 / wallSeconds
    end
end

function session.personalRate(sessionsBySpot, spotID, character, level, class, areaIndex, selected)
    if not character then return end
    -- The quote is valid only during this recalculation, never across AH scans.
    local quotes, seen = {}, {}
    local selectedIssue = selected and "Registro de combate no verificable" or nil
    local seconds, copper, count, missingQuotes = 0, 0, 0, 0
    local now = GetServerTime and nonnegative(plain(GetServerTime()))
    for _, entry in ipairs((sessionsBySpot or {})[spotID] or {}) do
        local issue = runIssue(entry, character, level, class, areaIndex, now) or captureIssue(entry)
        if not issue and seen[entry.combatRunID] then issue = "Registro duplicado" end
        if not issue then
            local value, complete, fallback = entry.coinsCopper, true, 0
            for _, item in pairs(entry.loot) do
                local quantity = tonumber(item.quantity) or 0
                local link = type(item.link) == "string" and item.link ~= "" and item.link or nil
                local key = link or scopeMapID(item.itemID)
                if not key or quantity <= 0 or quantity >= math.huge or quantity % 1 ~= 0 then
                    complete = false
                    break
                end
                local quote = quotes[key] or market.sessionQuote({id = item.itemID, link = link})
                quotes[key] = quote
                local stackValue, source = lootValue(quote, quantity)
                if source == "sin valor" then
                    complete = false
                    break
                end
                if source == "vendedor" and quote.tradeable and quote.auctionStatus ~= "current" then fallback = fallback + 1 end
                value = value + stackValue
            end
            if complete then
                seen[entry.combatRunID] = true
                seconds, copper, count, missingQuotes = seconds + entry.seconds, copper + value, count + 1, missingQuotes + fallback
            else
                issue = "Hay botín sin valor verificable"
            end
        end
        if entry == selected then selectedIssue = issue end
    end
    if count >= minRuns and seconds >= minTime then
        return copper * 3600 / seconds / copperPerGold, count, seconds, missingQuotes, selectedIssue
    end
    return nil, count, seconds, nil, selectedIssue
end

-- Today's eligibility is separate from the immutable historical receipt.
function session.topReceipt(sessionsBySpot, spotID, entry, character, level, class)
    if not character or type(entry) ~= "table" then return end
    local rate, count, seconds, _, issue =
        session.personalRate(sessionsBySpot, spotID, character, level, class, entry.areaIndex, entry)
    local scope = entry.areaIndex and L("sector") or L("solo ruta")
    if issue then return L("Top · No cuenta: %s"):format(L(issue):format(minRun / 60)), false end
    if rate then return L("Top · Cuenta (%s) · Oro/h disponible"):format(scope), true end
    return L("Top · Cuenta (%s) · %s"):format(scope, session.personalProgress(count, seconds)), true
end

function session.latestLoot(sessionsBySpot, spotID, character)
    if type(character) ~= "string" or character == "" then return end
    local list = (sessionsBySpot or {})[spotID] or {}
    for i = #list, 1, -1 do
        local entry = list[i]
        if entry.capture == "loot" and entry.character == character then return entry end
    end
end

local function goalSnapshot()
    if not persistence then return end
    local gold = nonnegative(persistence.goalGoldCopper)
    if gold and gold > 0 then return {kind="gold", target=gold} end
    local id, count = scopeMapID(persistence.goalItemID), scopeMapID(persistence.goalItemCount)
    if id and count then
        local name = persistence.goalItemName
        return {kind="item", itemID=id, target=count, name=type(name)=="string" and name or nil}
    end
end

-- Display historical totals only. Never read today's market or goal here.
function session.recap(entry)
    if type(entry) ~= "table" or entry.capture ~= "loot" then return end
    local r = {seconds=nonnegative(entry.seconds), coins=nonnegative(entry.coinsCopper),
        vendor=nonnegative(entry.vendorCopper), auction=nonnegative(entry.auctionNetCopper),
        missing=nonnegative(entry.unvaluedQuantity) or 0, skipped=nonnegative(entry.skipped) or 0,
        paused=nonnegative(entry.pausedSeconds) or 0}
    r.partial = entry.captureAvailable ~= true or r.missing > 0 or r.skipped > 0
    if r.coins and r.vendor and r.auction then r.total = r.coins+r.vendor+r.auction end
    local recordedPause = nonnegative(entry.pausedSeconds)
    r.wallSeconds = nonnegative(entry.wallSeconds) or (r.seconds and recordedPause and r.seconds + recordedPause)
    if r.seconds and r.seconds >= 60 and r.total then
        r.goldPerHour = r.total * 3600 / r.seconds / copperPerGold
        r.preliminary = r.seconds < 300
    end
    local g = entry.goal
    if type(g)=="table" and nonnegative(g.target) and g.target>0 then
        if g.kind=="gold" and r.total then
            r.goal={kind="gold",target=g.target,count=r.total}
        elseif g.kind=="item" and scopeMapID(g.target) and scopeMapID(g.itemID) and type(entry.loot)=="table" then
            local count=0
            for _,item in pairs(entry.loot) do
                if type(item)=="table" and item.itemID==g.itemID then count=count+(scopeMapID(item.quantity) or 0) end
            end
            r.goal={kind="item",target=g.target,count=count,itemID=g.itemID,name=g.name}
        end
    end
    return r
end

-- false explicitly requests the complete list for paged history.
function session.history(sessionsBySpot, character, limit)
    local entries = {}
    if not character then return entries end
    for spotID, list in pairs(sessionsBySpot or {}) do
        for index, entry in ipairs(list) do
            if entry.capture == "loot" and entry.character == character then
                entries[#entries + 1] = {spotID = spotID, entry = entry, archiveIndex = index}
            end
        end
    end
    table.sort(entries, function(a, b)
        local timeA, timeB = nonnegative(a.entry.capturedAt) or 0, nonnegative(b.entry.capturedAt) or 0
        if timeA ~= timeB then return timeA > timeB end
        if a.spotID ~= b.spotID then return a.spotID < b.spotID end
        return a.archiveIndex > b.archiveIndex
    end)
    if limit ~= false then
        while #entries > (limit or 10) do table.remove(entries) end
    end
    return entries
end

local function snapshotEntry(duration, pausedDuration, capturedAt, ignoreGoal)
    expireMoney(active, true)
    local revision = market.revision
    local final = totals(true)
    if revision ~= market.revision then final = totals(true) end
    local pace = active.pace
    return {
        capture = "loot", seconds = math.max(1, math.floor(duration + .5)), goal = not ignoreGoal and goalSnapshot() or nil,
        pausedSeconds = math.floor(pausedDuration + .5),
        wallSeconds = math.max(1, math.floor(duration + pausedDuration + .5)),
        paceNPC = active.paceNPC or pace and pace.npc,
        recordedKills = pace and pace.observed and not pace.invalid and pace.kills or nil,
        capturedAt = capturedAt,
        character = active.character, level = active.level, class = active.class, profession = active.profession,
        deaths = active.deaths or 0, scopeMap = active.scopeMap,
        combatScope = active.combatScope, combatRunID = active.combatRunID, groupChecked = active.groupChecked,
        areaIndex = active.areaIndex, sectorVerified = active.areaIndex and not active.sectorInvalid or nil,
        materialID = active.materialID, gatherTier = active.gatherTier, nonSolo = active.nonSolo,
        measurementID = active.measurementID, inconsistentTier = active.inconsistentTier, unverifiedGroup = active.unverifiedGroup,
        direct = (final.coins + final.vendor) / copperPerGold, auction = final.auction / copperPerGold,
        coinsCopper = final.coins, vendorCopper = final.vendor, auctionNetCopper = final.auction,
        loot = final.loot, lootQuantity = final.quantity, unvaluedQuantity = final.missing,
        noAuctionQuantity = final.noAuction, skipped = final.skipped, captureAvailable = final.available,
        bestRewardCopper = active.bestReward > 0 and active.bestReward or nil,
    }
end

local function archive(spotID, entry)
    history[spotID] = history[spotID] or {}
    local list = history[spotID]
    table.insert(list, entry)
    if entry.materialID and addon.materials then
        entry.calibration = addon.materials.calibration(list, entry.materialID, {
            character=entry.character, level=entry.level, class=entry.class, now=entry.capturedAt,
        }, entry.scopeMap, entry.gatherTier, entry)
    end
    session.revision = session.revision + 1
end

function session.stop()
    if not active then return end
    checkScope(false)
    checkCalibration(true)
    flushReward(active, false)
    local duration, paused = elapsedTime(active)
    local entry = snapshotEntry(duration, paused, GetServerTime and GetServerTime())
    stopPaceCapture()
    archive(active.spotID, entry)
    active = nil
    notifyStatus()
    return entry
end

local function restoreSession(character)
    local saved = persistence and persistence.activeSession
    if type(saved) ~= "table" or type(saved.state) ~= "table" then return end
    local state, now = saved.state, GetServerTime and GetServerTime()
    if type(state.spotID) ~= "string" then return end
    if not character and state.character then return end -- UnitGUID may not be ready until PLAYER_LOGIN.
    persistence.activeSession = nil
    local elapsed, paused = math.max(0, tonumber(state.elapsed) or 0), math.max(0, tonumber(state.pausedSeconds) or 0)
    local resume = character and state.character == character and now and type(saved.savedAt) == "number"
        and now - saved.savedAt >= 0 and now - saved.savedAt <= 900
    state.items = type(state.items) == "table" and state.items or {}
    -- Revisions are local to a single UI load. Do not reuse a pre-reload price.
    for _, item in pairs(state.items) do
        item.quote, item.itemRevision, item.auctionRevision = nil, nil, nil
    end
    state.coins, state.skipped = tonumber(state.coins) or 0, tonumber(state.skipped) or 0
    state.bestReward = tonumber(state.bestReward) or 0
    if not resume then
        active = state -- Older beta snapshots did not store the final history entry.
        local entry = type(saved.entry) == "table" and saved.entry
            or snapshotEntry(elapsed, paused, saved.savedAt, true)
        archive(state.spotID, entry)
        active = nil
        return
    end
    state.pausedSeconds = paused
    state.started = GetTime() - elapsed - paused
    state.pausedAt = nil
    state.lines, state.batch, state.lastPickup = {}, nil, nil
    state.values, state.coinValues, state.valueIndex, state.coinIndex = {}, {}, 0, 0
    state.moneyBalance = GetMoney and plain(GetMoney())
    state.pendingMoneyGain, state.moneyNotices, state.pendingMoneyGainAt = nil, nil, nil
    state.afk = UnitIsAFK and UnitIsAFK("player") or false
    state.available = state.available ~= false and session.eventsAvailable
    state.changed, state.totals = true, nil
    state.revision, state.activeRevision = nil, nil
    active = state
    active.scopeMap = scopeMapID(active.scopeMap)
    checkScope(false)
    syncTransactionPause()
    checkCalibration(true)
    print(active.manualPause and L("Tu Farmeo Forever: sesión recuperada en pausa manual.")
        or L("Tu Farmeo Forever: sesión de farmeo reanudada tras la recarga."))
end

function session.init(sessions, guard, reward, savedState, character, professionRank)
    history, formats, onReward = sessions, loadFormats(), reward and guard(L("Aviso de botín"), reward)
    persistence, characterAtInit, readProfessionRank = savedState, character, professionRank
    local events = CreateFrame("Frame")
    combatFrame = events
    local lootOK, lootRegistered = pcall(events.RegisterEvent, events, lootEvent)
    local moneyOK, moneyRegistered = pcall(events.RegisterEvent, events, moneyEvent)
    local walletOK, walletRegistered = pcall(events.RegisterEvent, events, "PLAYER_MONEY")
    session.eventsAvailable = lootOK and lootRegistered ~= false and moneyOK and moneyRegistered ~= false
        and walletOK and walletRegistered ~= false
    restoreSession(character)
    events:RegisterEvent("PLAYER_LOGIN")
    events:RegisterEvent("PLAYER_LOGOUT")
    pcall(events.RegisterEvent, events, "PLAYER_DEAD")
    pcall(events.RegisterEvent, events, "PLAYER_FLAGS_CHANGED")
    local zoneEvents = {PLAYER_ENTERING_WORLD = true, PLAYER_LEAVING_WORLD = true,
        ZONE_CHANGED = true, ZONE_CHANGED_NEW_AREA = true, ZONE_CHANGED_INDOORS = true}
    for event in pairs(zoneEvents) do pcall(events.RegisterEvent, events, event) end
    pcall(events.RegisterEvent, events, "GROUP_ROSTER_UPDATE")
    local nextSectorCheck = 0
    events:SetScript("OnUpdate", guard(L("Verificar sector de farmeo"), function()
        if not active or not active.areaIndex or active.sectorInvalid then return end
        local now = GetTime()
        if now < nextSectorCheck then return end
        nextSectorCheck = now + 1
        checkScope(false)
        checkCalibration(false)
    end))
    for event in pairs(transactionEvents) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", guard(L("Sesión"), function(_, event, text, ...)
        if event == combatEvent then observeKill(); return end
        if event == "PLAYER_LOGIN" then
            local guid = UnitGUID and plain(UnitGUID("player")) or characterAtInit
            if not active then restoreSession(guid) end
            return
        end
        if zoneEvents[event] then
            if active and active.scopeMap then
                if event == "PLAYER_LEAVING_WORLD" then active.scopeTransition = true
                elseif event == "PLAYER_ENTERING_WORLD" then active.scopeTransition = false end
                checkScope(false)
            end
            return
        end
        if event == "GROUP_ROSTER_UPDATE" then checkCalibration(false); return end
        local transaction = transactionEvents[event]
        if transaction then
            openedTransactions[transaction] = event:sub(-7) ~= "_CLOSED" and true or nil
            syncTransactionPause()
            return
        end
        if event == "PLAYER_FLAGS_CHANGED" then
            local unit = plain(text)
            if unit == "player" and active then
                active.afk = UnitIsAFK and UnitIsAFK("player") or false
                syncTransactionPause()
            end
            return
        end
        if event == "PLAYER_DEAD" then
            checkScope(false)
            if active and not active.manualPause and not active.outOfScope then active.deaths = (active.deaths or 0) + 1 end
            return
        end
        if not active then return end
        if event == "PLAYER_LOGOUT" then
            checkScope(false)
            checkCalibration(true)
            flushReward(active, false)
            local elapsed, paused = elapsedTime(active)
            local savedAt = GetServerTime and GetServerTime()
            local entry = snapshotEntry(elapsed, paused, savedAt)
            stopPaceCapture()
            if persistence and savedAt and active.character then
                persistence.activeSession = {savedAt = savedAt, entry = entry, state = {
                    spotID = active.spotID, character = active.character, level = active.level, class = active.class,
                    profession = active.profession, elapsed = elapsed, pausedSeconds = paused,
                    coins = active.coins, items = active.items, skipped = active.skipped,
                    bestReward = active.bestReward, deaths = active.deaths, available = active.available,
                    manualPause = active.manualPause, scopeMap = active.scopeMap,
                    combatScope = active.combatScope, combatRunID = active.combatRunID, groupChecked = active.groupChecked,
                    paceNPC = entry.paceNPC,
                    areaIndex = active.areaIndex, sectorOutline = active.sectorOutline, sectorInvalid = active.sectorInvalid,
                    materialID = active.materialID, gatherTier = active.gatherTier, nonSolo = active.nonSolo,
                    gatherProfession = active.gatherProfession, gatherThresholds = active.gatherThresholds,
                    measurementID = active.measurementID, inconsistentTier = active.inconsistentTier, unverifiedGroup = active.unverifiedGroup,
                }}
            else
                archive(active.spotID, entry)
            end
            active = nil
            notifyStatus()
            return
        end
        checkScope(false)
        checkCalibration(false)
        if event == "PLAYER_MONEY" then
            observeWallet(active)
            return
        end
        if active.pausedAt then return end
        local lineID = plain(select(10, ...))
        local validID = type(lineID) == "number" and lineID > 0 and lineID < math.huge
        lineID = validID and lineID or nil
        -- The amount comes from the wallet. Localized or hidden chat text is irrelevant.
        if event == moneyEvent then addMoney(lineID); return end
        text = plain(text)
        if type(text) ~= "string" then
            if not lineID or not seenLine(event, lineID) then skip() end
            return
        end
        if event == lootEvent then addLoot(text, lineID, validID) end
    end))
end
