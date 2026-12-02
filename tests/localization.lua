local addon = {}
for _, file in ipairs({"Spots.lua", "LootNames.lua", "EnemyNames.lua", "Catalog.lua", "Market.lua"}) do
    assert(loadfile(file))("TuFarmeoForever", addon)
end

local lootNames, catalog, market = addon.lootNames, addon.catalog, addon.market
assert(lootNames.name(1686) == "Bigote de cerdas")
assert(lootNames.name(1688) == "Cola blanda larga")
assert(lootNames.name(10413) == "Guantes del Colmillo")
assert(lootNames.localize("Blue Pearl, perla azul") == "Perla azul")
assert(lootNames.localize("Golden Pearl, perla dorada") == "Perla de oro")
assert(lootNames.localize("Savory Whimsyfin Delight, Whimsyfin")
    == "Receta: delicia de descarrioaleta sabrosa, Descarrioaleta")
assert(lootNames.localize("Winterfall E’ko") == "E'ko Nevada")
assert(lootNames.localize("Recoge Mageroyal y Briarthorn.") == "Recoge Marregal y Brezospina.")
assert(lootNames.localize("Rich Thorium Vein") == "Veta rica de torio")
assert(lootNames.localize("Blue Pearlescent") == "Blue Pearlescent")

local spots = catalog.load(addon.spots, nil, error)
local enemyNames = addon.enemyNames
assert(enemyNames.targetText(spots[1]) ==
    "Cóndor temible · Busca los cóndores al norte y al sur del lago Everstill.")
assert(enemyNames.targetText(spots[2]) == "Múrloc Branquiazul, Guerrero Branquiazul · " .. spots[2].target)
assert(enemyNames.targetText(spots[3]) == spots[3].target)
assert(enemyNames.targetText({enemyIDs = {1027, 999999}, target = "Abre las almejas."}) ==
    "Guerrero Branquiazul, PNJ #999999 (nombre esMX pendiente) · Abre las almejas.")
assert(enemyNames.targetText({enemyIDs = {1024}, target = ""}) == "Múrloc Branquiazul")
assert(enemyNames.targetText({enemyIDs = {}, target = "Busca Dire Condor cerca del lago."}) ==
    "Busca Dire Condor cerca del lago.")
assert(enemyNames.list({false, "428", 0, 1.5, math.huge}) == nil)
assert(spots[1].name == "Carne de cóndor dura")
assert(spots[1].loot == "Carne de cóndor dura, Huevo pequeño y Pluma ligera → Casa de subastas")
assert(spots[2].name == "Perla iridiscente" and spots[3].loot:find("Bigote de cerdas", 1, true))
local function find(text)
    return catalog.search(spots, text, 38, nil, "HUNTER", nil, function() end)[1].spot
end
assert(find("carne de condor dura") == spots[1] and find("Tough Condor Meat") == spots[1])
assert(find("Huevo pequeño") == spots[1] and find("bigote de cerdas") == spots[3])

local locale, queried = "esES"
function GetLocale() return locale end
function GetTime() return 0 end
C_Item = {GetItemInfo = function(id)
    queried = id
    local name = locale == "esMX" and "Nombre del cliente" or "Nombre de otra región"
    return name, nil, 0, nil, nil, nil, nil, nil, nil, nil, (id == 1686 and 733 or 806)
end}

local quoteSpot = {id = "custom", market = {quotes = {{id = 1688, title = "Bristly Whisker"}}}}
local result = market.estimate(quoteSpot).quotes[1]
assert(queried == 1686 and result.name == "Bigote de cerdas" and result.price == .0733)
local tailSpot = {id = "tail", market = {quotes = {{id = 1688, title = "Long Soft Tail"}}}}
assert(market.estimate(tailSpot).quotes[1].name == "Cola blanda larga" and queried == 1688)

local futureSpot = {id = "future", market = {quotes = {{id = 999999, title = "Fallback name"}}}}
assert(market.estimate(futureSpot).quotes[1].name == "Objeto #999999 · nombre esMX pendiente")
locale = "esMX"
market.invalidate()
assert(market.estimate(futureSpot).quotes[1].name == "Nombre del cliente")

print("OK: nombres esMX de enemigos y botín, búsqueda, ID de cotización y variantes")
