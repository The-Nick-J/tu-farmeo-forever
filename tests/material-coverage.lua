local addon = {}
for _, file in ipairs({"Spots.lua", "LootNames.lua", "Catalog.lua", "Materials.lua"}) do
    assert(loadfile(file))("TuFarmeoForever", addon)
end
for _, file in ipairs({"LocalCatalog.lua", "CombatLevels.lua", "MaterialDrops.lua", "OnlineDrops.lua", "ClassicReference.lua"}) do
    assert(loadfile("Data/" .. file))()
end
local spots = addon.catalog.load(addon.spots, TuFarmeoForeverLocalCatalog, error)
local m = addon.materials
local context = {level=60, observed=TuFarmeoForeverMaterialDrops, levels=TuFarmeoForeverCombatLevels,
    mobs=TuFarmeoForeverOnlineDrops, classic=TuFarmeoForeverClassicDrops, character="test", now=500000}
local function keyed(tbl)
    local rows = {}
    for _, row in ipairs(tbl) do rows[row.spot.id] = row end
    return rows
end
local _, runeLeads = m.rank(spots, 14047, context)
local rune = keyed(runeLeads)
assert(rune["material-dalson-runecloth"].sample == 50)
assert(rune["material-dalson-runecloth"].point[2] == .57)
local felRanks, felLeads = m.rank(spots, 14256, context)
local fel = keyed(felLeads)
local south = keyed(felLeads)["felcloth-felwood"]
assert(fel["material-jadefire-norte"].sample == 101 and fel["material-jadefire-norte"].point[2] < .25)
assert(south.point[2] > .60 and south.hits == 1 and south.units == nil)
assert(fel["felcloth-azshara"].sample == 59 and fel["felcloth-azshara"].hits == 5)
assert(fel["material-jadefire-norte"].hits == 6 and fel["material-jadefire-norte"].opened == 100)
local tr, tl = m.rank(spots, 7067, context)
local earth = keyed(tl)
local upper = keyed(tl)["material-badlands-mayores"]
assert(not earth["badlands-elementales"])
assert(earth["material-dalaran-tierra"].mobLevel == 33)
assert(upper.hits == 2 and upper.units == nil and earth["material-badlands-menores"].point[2] ~= upper.point[2])
context.level = 19
-- These profile rows must not reintroduce a corpse table in the skinning UI.
local r, leads = m.rank(spots, 2318, context)
assert(#r == 0 and #leads == 3 and leads[1].skinChance > .7)
local known = keyed(leads)
local boar = assert(known["material-cuero-westfall"])
assert(boar.units == nil and boar.skinSample == 95 and boar.skinUnits > boar.skinChance and boar.gatherTier == nil)
context.skillRank = function(profession) assert(profession == "Desuello"); return 0 end
r, leads = m.rank(spots, 2318, context)
assert(#r == 0 and leads[1].blocked)
context.skillRank = function() return 85 end
local function measurement(elapsed, material, amount)
    return {capture="loot", captureAvailable=true, character="test", level=19, seconds=elapsed,
        capturedAt=499000, scopeMap=1436, materialID=material, gatherTier=1,
        loot={{itemID=2318,quantity=amount}}}
end
context.sessions = {["material-cuero-westfall"]={measurement(300,2318,8), measurement(600,2318,4), measurement(600,4304,30)}}
r = m.rank(spots, 2318, context)
assert(#r == 1 and r[1].basis == "personal" and r[1].count == 2 and r[1].units == 48)
context.level=60
r, leads = m.rank(spots, 4304, context)
assert(#r==0 and #leads>=3 and keyed(leads)["ungoro-raptors"].skinSample==59)
assert(keyed(leads)["material-cuero-stv"].skinSample==86)
local _, medium=m.rank(spots,2319,context)
local _, heavy=m.rank(spots,4234,context)
local _, rugged=m.rank(spots,8170,context)
assert(#medium>=3 and keyed(medium)["material-cuero-yetis"].skinSample==280)
assert(#heavy>=3 and keyed(heavy)["material-cuero-jungle"].skinSample==339)
assert(#rugged>=3 and keyed(rugged)["material-cuero-ungoro-gorila"].skinSample==145)
print("OK: cobertura de tela y tierra con campamentos distintos; desuello separado y calibración propia")
