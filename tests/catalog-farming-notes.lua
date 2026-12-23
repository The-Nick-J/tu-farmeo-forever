local addon = {}
assert(loadfile("Spots.lua"))("TuFarmeoForever", addon)
dofile("Data/LocalCatalog.lua")
assert(loadfile("LootNames.lua"))("TuFarmeoForever", addon)
local byID = {}
for _, spot in ipairs(TuFarmeoForeverLocalCatalog) do byID[spot.id] = spot end
assert(byID["tanaris-crates"].map == 1446 and byID["tanaris-crates"].profession == "pesca")
assert(byID["tanaris-crates"].loot:find("Mithril Bound Trunk",1,true))
assert(addon.lootNames.localize(byID["tanaris-crates"].loot):find("Valija reforzada con mitril",1,true))
assert(byID["deviate-fish"].map == 1413 and byID["deviate-fish"].loot:find("Recipe:",1,true))
assert(byID.maraudon.map == 1443 and byID.maraudon.groupSuggested)
assert(byID.whimsyfin.map == 1433 and byID.whimsyfin.target:find("Redridge Mystics",1,true))
print("OK: fishing and dungeon notes retain map IDs and distinguish recipes")