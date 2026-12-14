local addon, frames = {}, {}
local now, auctionUpdate, tabClicks, nativeScans = 0, nil, 0, 0
local requests, prices, ages, exact, items, messages = {}, {}, {}, {}, {}, {}
local secret = {}

-- esMX values from the Forever 1.60.1.70862 GlobalStrings.
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Recibes botín: %s", "Recibes botín: %sx%d"
YOU_LOOT_MONEY, LOOT_MONEY_SPLIT = "Obtienes %s", "Tu parte del botín es %s."
YOU_LOOT_MONEY_GUILD = "Obtienes %s (%s depositado en el banco de hermandad)"
LOOT_MONEY_SPLIT_GUILD = "Tu parte del botín es %s. (%s depositado en el banco de hermandad)"
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d oro", "%d plata", "%d cobre"
GOLD_AMOUNT_SYMBOL, SILVER_AMOUNT_SYMBOL, COPPER_AMOUNT_SYMBOL = "o", "p", "c"
GOLD_AMOUNT_TEXTURE = "%d|TInterface\\MoneyFrame\\UI-GoldIcon:%d:%d:2:0|t"

local methods = {}
function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetScript(name, callback) self.scripts[name] = callback end
function methods:SetSize() end
function methods:SetPoint() end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end

function CreateFrame(kind, _, parent)
    local frame = setmetatable({ kind = kind, parent = parent, events = {}, scripts = {} }, { __index = methods })
    frames[#frames + 1] = frame
    return frame
end

local function event(name, ...)
    for _, frame in ipairs(frames) do
        if frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
    end
end

local function chat(name, lineID, message)
    event(name, message, "", "", "", "", "", 0, 0, "", 0, lineID)
end

function GetTime() return now end
function GetServerTime() return 1764612000 + now end
function issecretvalue(value) return value == secret end
C_Item = {
    GetItemInfo = function(link)
        local info = items[link:match("item:[^|]+")]
        if not info then return end
        return "objeto", link, info.quality or 2, 10, 1, nil, nil, 20, nil, nil, info.vendor, 0, 0, info.bind or 0
    end,
    RequestLoadItemDataByID = function(id)
        requests[id] = (requests[id] or 0) + 1
    end,
}
Auctionator = { API = { v1 = {
    GetAuctionPriceByItemLink = function(_, link) return prices[link] end,
    GetAuctionAgeByItemLink = function(_, link) return ages[link] end,
    IsAuctionDataExactByItemLink = function(_, link) return exact[link] end,
    RegisterForDBUpdate = function(_, callback) assert(not auctionUpdate); auctionUpdate = callback end,
} } }

assert(loadfile("Market.lua"))("TuFarmeoForever", addon)
assert(loadfile("Session.lua"))("TuFarmeoForever", addon)
local market, session = addon.market, addon.session
local legacy = { seconds = 120, direct = 3, auction = 1,
    combat = { character = "fixture", level = 38, kills = 2, recovery = 5 } }
local history = { ruta = { legacy } }
market.init(function(_, err) error(err) end)
session.init(history, function(_, fn) return fn end)
assert(auctionUpdate)
local function item(id, suffix, color)
    local key = ("item:%d:0:0:0:0:0:%d:0"):format(id, suffix)
    return key, ("%s|H%s|h[Objeto %d]|h|r"):format(color or "|cff22aa33", key, suffix)
end
local aKey, a = item(123, 7)
local bKey, b = item(123, 18, "|cnIQ2:")
local cKey, c = item(124, 0)
local dKey, d = item(125, 0)
local eKey, e = item(126, 0)
local fKey, f = item(127, 0)
local allyKey, ally = item(128, 0)
local laterKey, later = item(129, 0)
local boundaryKey, boundary = item(130, 0)
local loot, money = "CHAT_MSG_LOOT", "CHAT_MSG_MONEY"
local function single(link) return LOOT_ITEM_SELF:format(link) end
local function stack(link, units) return LOOT_ITEM_SELF_MULTIPLE:format(link, units) end

chat(loot, 1, single(ally))
assert(session.stop() == nil and session.live() == nil)
session.start("ruta")
session.start("otra")
assert(session.running())
chat(loot, 2, stack(a, 3))
chat(loot, 2, stack(a, 3))
chat(loot, 3, stack(a, 3)) -- Same text, different client line.
chat(loot, 4, single(b))
chat(loot, 5, single(c))
chat(loot, 6, single(d))
chat(loot, 7, single(e))
chat(loot, 8, single(f))
chat(loot, 9, "Alguien recibe botín: " .. ally)
chat(loot, 10, "Recibes: " .. ally)
chat(loot, 11, "Ganaste: " .. ally)
chat(loot, 12, secret)
chat(loot, 12, secret)
chat(loot, 0, single(ally))
chat(loot, 13, single(ally) .. "xmalformado")

event("MAIL_SHOW")
event("MERCHANT_SHOW")
chat(loot, 14, single(ally))
event("MAIL_CLOSED")
chat(money, 15, "Obtienes 90 oro")
event("MERCHANT_CLOSED")
chat(loot, 16, single(boundary))
chat(money, 17, "Obtienes 1 oro, 2 plata, 3 cobre")
chat(money, 17, "Obtienes 1 oro, 2 plata, 3 cobre")
chat(money, 18, "Obtienes 1p")
chat(money, 19, "Tu parte del botín es 4 plata. (9 oro depositado en el banco de hermandad)")
chat(money, 20, "Obtienes |cffffff004|r|TInterface\\MoneyFrame\\UI-GoldIcon:8:8:2:0|t 5 cobre")
chat(money, 21, "Obtienes 1 plata, 2 plata")
chat(money, 22, "Recibes 17 oro por una venta")
event("PLAYER_MONEY")
event("BAG_UPDATE_DELAYED")
event("PLAYER_LEAVING_WORLD")
event("PLAYER_ENTERING_WORLD")

items[cKey], items[dKey], items[eKey], items[fKey], items[boundaryKey] =
    { vendor = 1900 }, { vendor = 30 }, { vendor = 60, bind = 1 }, {}, { vendor = 2 }
prices[a], prices[b], prices[c], prices[d], prices[e], prices[f] = 101, 250, 1111, 3333, 5555, 1523
ages[a], ages[b], ages[c], ages[d], ages[e], ages[f] = 1, 2, 4, 1, 0, nil
exact[a], exact[b], exact[c], exact[d], exact[e], exact[f] = true, true, true, false, true, true
now = 60
local totals, elapsed = session.live()
assert(elapsed == 60 and totals.coins == 50708 and totals.quantity == 12 and totals.skipped == 6)
assert(totals.auction == 0 and totals.noAuction == 11 and totals.missing == 8)
assert(requests[123] == 1 and requests[128] == nil)
event("ITEM_DATA_LOAD_RESULT", 123, false)
assert(session.live().auction == 0)

items[aKey], items[bKey] = { vendor = 90 }, { vendor = 510 }
local quote = market.sessionQuote
local refreshed = {}
market.sessionQuote = function(item)
    refreshed[item.id] = (refreshed[item.id] or 0) + 1
    return quote(item)
end
event("ITEM_DATA_LOAD_RESULT", 123, true)
event("GET_ITEM_INFO_RECEIVED", 123, true)
totals = session.live()
assert(refreshed[123] == 2 and next(refreshed, 123) == nil)
market.sessionQuote = quote
assert(totals.auction == 575 and totals.vendor == 2502 and totals.noAuction == 4 and totals.missing == 1)
prices[a] = 307
auctionUpdate()
assert(session.live().auction == 1749)
prices[a] = 111 -- Final save re-reads the active DB even without an update notification.
chat(loot, 23, single(later))
now = 61
local first = assert(session.stop())
assert(first == history.ruta[2] and history.ruta[1] == legacy and history.otra == nil)
assert(first.seconds == 61 and first.capturedAt == GetServerTime() and first.coinsCopper == 50708)
assert(first.auctionNetCopper == 632 and first.vendorCopper == 2502 and first.direct == 5.3210)
assert(first.captureAvailable and first.skipped == 6 and first.lootQuantity == 13 and first.unvaluedQuantity == 2)
assert(first.loot[allyKey] == nil and first.combat == nil and first.noAuctionQuantity == 5)
local quote = assert(first.loot[aKey])
assert(quote.quantity == 6 and quote.link == a and quote.auctionSource == "Auctionator" and quote.source == "Auctionator")
assert(quote.auctionUnitCopper == 111 and quote.auctionGrossCopper == 666 and quote.auctionNetCopper == 632)
assert(quote.auctionAgeDays == 1 and quote.vendorUnitCopper == 90 and quote.vendorTotalCopper == 540)
assert(first.loot[bKey].source == "vendedor" and first.loot[bKey].auctionUnitCopper == 250)
assert(first.loot[cKey].auctionStatus == "not_current" and first.loot[cKey].auctionUnitCopper == nil)
assert(first.loot[dKey].auctionStatus == "no_exact_price" and first.loot[dKey].totalCopper == 30)
assert(first.loot[eKey].source == "vendedor" and first.loot[eKey].auctionGrossCopper == 5555)
assert(first.loot[fKey].auctionStatus == "not_current" and not first.loot[fKey].auctionAgeDays)
assert(first.loot[laterKey].auctionStatus == "item_pending" and requests[129] == 1)
assert(session.stop() == nil and not session.running())
chat(money, 24, "Obtienes 5 oro")
prices[a], ages[a] = 801, 0
items[laterKey] = { vendor = 70 }
event("GET_ITEM_INFO_RECEIVED", 129, true)
auctionUpdate()
assert(first.loot[aKey].auctionUnitCopper == 111 and first.loot[laterKey].auctionStatus == "item_pending")

session.start("ruta")
chat(loot, 16, single(boundary)) -- Replayed across stop/start.
chat(loot, 25, single(a))
chat(loot, 26, single(later))
event("PLAYER_LOGOUT")
event("PLAYER_LOGOUT")
local second = assert(history.ruta[3])
assert(#history.ruta == 3 and second.seconds == 1 and second.coinsCopper == 0 and second.lootQuantity == 2)
assert(second.loot[aKey].auctionUnitCopper == 801 and second.loot[laterKey].vendorUnitCopper == 70)
assert(first.loot[aKey].auctionUnitCopper == 111 and first.loot[boundaryKey].quantity == 1)

local output = print
print = function(message) messages[#messages + 1] = message end
event("AUCTION_HOUSE_SHOW")
assert(not market.scanButton) -- House UI has not loaded.
AuctionHouseFrame = CreateFrame("Frame")
AuctionatorTabs_Auctionator = { Click = function() tabClicks = tabClicks + 1 end }
AuctionatorConfigFrame = { ScanButton = {
    GetText = function() return "Escaneo completo" end,
    Click = function() nativeScans = nativeScans + 1 end,
} }
event("AUCTION_HOUSE_SHOW")
local button = assert(market.scanButton)
assert(button.parent == AuctionHouseFrame and button:GetText() == "Escanear con Auctionator")
event("AUCTION_HOUSE_CLOSED")
event("AUCTION_HOUSE_SHOW")
assert(market.scanButton == button)
local oldRevision = market.revision
button.scripts.OnClick()
assert(tabClicks == 1 and nativeScans == 0 and market.revision == oldRevision)
assert(messages[#messages]:find('pulsa "Escaneo completo"', 1, true))
auctionUpdate()
assert(market.revision == oldRevision + 1)
event("AUCTION_HOUSE_CLOSED")
Auctionator = nil
button.scripts.OnClick()
assert(tabClicks == 1 and messages[#messages]:find("no está disponible", 1, true))
print = output

-- Round-trip the plain Lua values in the history across a simulated reload.
local function savedValue(value)
    if type(value) == "string" then return ("%q"):format(value) end
    if type(value) == "number" or type(value) == "boolean" then return tostring(value) end
    assert(type(value) == "table")
    local fields = {}
    for key, nested in pairs(value) do
        fields[#fields + 1] = "[" .. savedValue(key) .. "]=" .. savedValue(nested)
    end
    return "{" .. table.concat(fields, ",") .. "}"
end
history = assert(loadstring("return " .. savedValue(history)))()
frames = {}
assert(loadfile("Session.lua"))("TuFarmeoForever", addon)
session = addon.session
session.init(history, function(_, fn) return fn end)
assert(not session.running() and history.ruta[1].combat.kills == 2)
assert(history.ruta[2].loot[aKey].auctionGrossCopper == 666 and history.ruta[3].seconds == 1)
session.start("ruta")
chat(loot, 1, single(b))
now = now + 10
local withoutAuctionator = assert(session.stop())
assert(withoutAuctionator.loot[bKey].vendorTotalCopper == 510)
assert(withoutAuctionator.loot[bKey].auctionStatus == "unavailable" and withoutAuctionator.noAuctionQuantity == 1)
assert(history.ruta[2].loot[bKey].auctionUnitCopper == 250)

-- A reward is emitted only for grouped loot, even when prices refresh.
local pending, rewards = {}, {}
C_Timer = {After = function(_, callback) pending[#pending + 1] = callback end}
local function runPending()
    local callbacks = pending
    pending = {}
    for _, callback in ipairs(callbacks) do callback() end
end
session.init(history, function(_, fn) return fn end, function(...) rewards[#rewards + 1] = {...} end)
session.start("racha")
for line = 10, 15 do
    now = now + 1
    chat(money, line, "Obtienes 1 plata")
    runPending()
end
assert(#rewards == 6 and rewards[6][3] == 6 and not rewards[6][5])
chat(money, 16, "Obtienes 2 plata")
chat(money, 17, "Obtienes 2 plata")
runPending()
assert(#rewards == 7 and rewards[7][1] == 400 and rewards[7][3] == 7 and rewards[7][5])
now = now + 8
chat(money, 18, "Obtienes 1 plata")
runPending()
assert(rewards[8][3] == 1)
market.invalidate()
session.live()
assert(#rewards == 8)
chat(money, 19, "Obtienes 20 plata")
assert(session.stop().bestRewardCopper == 2000)
runPending()
assert(#rewards == 8)

print("OK: captura esMX, variantes, duplicados, transacciones, carga de ítems, historial y escaneo de Auctionator")

-- Exercise full logout/login cycles with persisted variables and a reset session module.
local savedState = {}
local function boot(character, professionRank)
    frames = {}
    assert(loadfile("Session.lua"))("TuFarmeoForever", addon)
    session = addon.session
    session.init(history, function(_, fn) return fn end, nil, savedState, character, professionRank)
end

boot("fixture")
session.start("recarga", {character = "fixture", level = 38, class = "HUNTER"})
chat(money, 201, "Obtienes 1 oro")
chat(loot, 202, single(a))
now = now + 300
event("PLAYER_DEAD")
event("MAIL_SHOW")
now = now + 20
event("PLAYER_LOGOUT")
assert(savedState.activeSession and not history.recarga)
now = now + 60
boot(nil)
assert(not session.running() and savedState.activeSession)
UnitGUID = function() return "fixture" end
event("PLAYER_LOGIN")
local restored, elapsed = session.live()
assert(restored.coins == 10000 and restored.quantity == 1 and elapsed == 300)
assert(not savedState.activeSession and not history.recarga)
now = now + 10
local resumed = session.stop()
assert(resumed.seconds == 310 and resumed.pausedSeconds == 20 and resumed.deaths == 1)
assert(#history.recarga == 1 and resumed.lootQuantity == 1)

session.start("expirada", {character = "fixture", level = 38, class = "HUNTER"})
chat(money, 203, "Obtienes 1 oro")
chat(loot, 204, single(a))
now = now + 600
local finishedAt = GetServerTime()
event("PLAYER_LOGOUT")
local snapshot = assert(savedState.activeSession.entry)
prices[a] = 4000
now = now + 901
boot("fixture")
assert(not session.running() and not savedState.activeSession)
local expired = assert(history.expirada[1])
assert(expired.seconds == 600 and expired.capturedAt == finishedAt and expired.coinsCopper == 10000)
assert(expired.loot[aKey].auctionUnitCopper == snapshot.loot[aKey].auctionUnitCopper)
boot("fixture")
assert(#history.expirada == 1)

session.start("cambio", {character = "fixture", level = 38})
chat(money, 205, "Obtienes 1 oro")
now = now + 600
event("PLAYER_LOGOUT")
savedState.activeSession.entry = nil -- Simulate a checkpoint from 0.3.0-beta.1.
boot("other")
assert(not session.running() and not savedState.activeSession and #history.cambio == 1)
assert(history.cambio[1].character == "fixture" and history.cambio[1].coinsCopper == 10000)
local gph, count, seconds = session.personalRate(history, "cambio", "fixture", 38)
assert(gph == 6 and count == 1 and seconds == 600)
print("OK: oro/h en unidades correctas, recarga sin tiempo desconectado, historial al expirar o cambiar de personaje")

boot("fixture")
assert(not session.setManualPause(true))
local afk = false
UnitIsAFK = function() return afk end
session.start("pausa-manual", {character = "fixture", level = 38})
chat(money, 301, "Obtienes 1 oro")
now = now + 30
assert(session.setManualPause(true))
now = now + 15
chat(money, 302, "Obtienes 6 oro")
chat(loot, 303, single(a))
chat(loot, 304, secret)
event("PLAYER_DEAD")
local pausedTotal, pausedElapsed, isPaused, reason = session.live()
assert(pausedTotal.coins == 10000 and pausedTotal.quantity == 0 and pausedTotal.skipped == 0)
assert(pausedElapsed == 30 and isPaused and reason == "manual")
event("PLAYER_LOGOUT")
now = now + 60
boot("fixture")
local _, restoredTime, stillPaused, restoredReason = session.live()
assert(restoredTime == 30 and stillPaused and restoredReason == "manual")
local restoredSpot, restoredPaused, restoredStatus = session.status()
assert(restoredSpot == "pausa-manual" and restoredPaused and restoredStatus == "manual")
now = now + 10
event("MAIL_SHOW")
assert(session.setManualPause(false))
local _, mailTime, mailPaused, mailReason = session.live()
assert(mailTime == 30 and mailPaused and mailReason == "gestión")
afk = true
event("PLAYER_FLAGS_CHANGED", "player")
now = now + 5
event("MAIL_CLOSED")
local _, afkTime, afkPaused, afkReason = session.live()
assert(afkTime == 30 and afkPaused and afkReason == "ausencia")
afk = false
event("PLAYER_FLAGS_CHANGED", "player")
now = now + 3
chat(money, 305, "Obtienes 1 oro")
event("PLAYER_DEAD")
local stopped = session.stop()
assert(stopped.seconds == 33 and stopped.pausedSeconds == 30)
assert(stopped.coinsCopper == 20000 and stopped.deaths == 1 and stopped.lootQuantity == 0)
print("OK: pausa manual, botín omitido, recarga y coexistencia con AFK y correo")

-- Calibration scopes the clock and loot to a zone, including its submaps.
boot("fixture")
local playerMap=7
C_Map = {
    GetBestMapForUnit=function() return playerMap end,
    GetMapInfo=function(map)
        return {parentMapID=map==71 and 7 or 1}
    end,
}
session.start("zona", {character="fixture",level=38,scopeMap=7,materialID=2771,gatherTier=65})
chat(money, 411, "Obtienes 1 oro")
now=now+60
playerMap=71
event("ZONE_CHANGED_INDOORS")
chat(money, 412, "Obtienes 1 oro")
now=now+60
playerMap=12
event("ZONE_CHANGED_NEW_AREA")
now=now+30
chat(money, 413, "Obtienes 50 oro")
local _, e, p, why = session.live()
assert(e==120 and p and why=="zona")
event("PLAYER_LOGOUT")
now=now+90
boot("fixture")
local total, e, p, why = session.live()
assert(total.coins==20000 and e==120 and p and why=="zona")
playerMap=7
event("PLAYER_ENTERING_WORLD")
now=now+42
chat(money, 414, "Obtienes 1 oro")
local result=session.stop()
assert(result.scopeMap==7 and result.materialID==2771 and result.gatherTier==65 and result.coinsCopper==30000 and result.seconds==162 and result.pausedSeconds==30)
print("OK: calibración por zona, submapas, botín ajeno ignorado y persistencia de alcance")

-- A loading transition must stay paused even when the client keeps returning the old map.
session.start("zona", {character="fixture",scopeMap=7})
now=now+30
event("PLAYER_LEAVING_WORLD")
now=now+10
local _, timeWhileLoading, loadingPaused = session.live()
assert(timeWhileLoading==30 and loadingPaused)
event("ZONE_CHANGED")
now=now+5
event("PLAYER_ENTERING_WORLD")
now=now+12
assert(session.stop().seconds==42)

-- Group capture still appears in the journal, but is not a solo material calibration.
local groupSize=0
GetNumGroupMembers=function() return groupSize end
session.start("zona", {character="fixture",scopeMap=7,materialID=4306})
now=now+60
groupSize=3; event("GROUP_ROSTER_UPDATE")
now=now+60
groupSize=0; event("GROUP_ROSTER_UPDATE")
assert(session.stop().nonSolo)

-- A material run preserves its identity and actual skill band across /reload.
local mining=74
local function readRank(name) assert(name=="Minería"); return mining end
boot("fixture", readRank)
session.start("mina", {character="fixture",level=38,scopeMap=7,materialID=2771,
    gatherTier=65,gatherProfession="Minería",gatherThresholds={65,75}})
now=now+320
event("PLAYER_LOGOUT")
local checkpoint=assert(savedState.activeSession)
local identity=assert(checkpoint.entry.measurementID)
now=now+60
boot("fixture", readRank)
assert(session.measurement()==2771)
mining=75
now=now+200
local entry=session.stop()
assert(entry.measurementID==identity and entry.seconds==520 and entry.inconsistentTier)
assert(#history.mina==1)
-- An unreadable group roster never upgrades to a trusted solo measurement.
GetNumGroupMembers=function() return secret end
IsInGroup=nil
session.start("mina", {character="fixture",level=38,scopeMap=7,materialID=2771})
now=now+320
local id, reason=session.measurement()
assert(id==2771 and reason=="grupo sin confirmar")
assert(session.stop().unverifiedGroup)
IsInGroup=function() return false end
session.start("mina", {character="fixture",level=38,scopeMap=7,materialID=2771})
now=now+320
local fallback=session.stop()
assert(fallback.measurementID~=identity and not fallback.unverifiedGroup)
print("OK: identidad tras recarga, cambio de habilidad y grupo sin confirmar")
