-- Run from the addon root: texlua tools/export-material-inputs.lua > /tmp/material-inputs.tsv
local addon = {}
assert(loadfile("Spots.lua"))("TuFarmeoForever", addon)
dofile("Data/LocalCatalog.lua")
dofile("Data/OnlineDrops.lua")
dofile("Data/ClassicReference.lua")
assert(loadfile("Materials.lua"))("TuFarmeoForever", addon)
addon.materials.addGatheringZones(TuFarmeoForeverLocalCatalog, {})
for _, item in ipairs(addon.materials.catalog) do print(("item\t%d"):format(item[1])) end
local maps, routeIDs, overrides = {}, {}, {}
for _, route in ipairs(addon.spots) do maps[route.id] = route.map end
for _, route in ipairs(TuFarmeoForeverLocalCatalog) do
    maps[route.id] = route.map
    if route.materialSkinNPCs then
        print(("skin\t%s\t%d\t0\t%s"):format(route.id, route.map, table.concat(route.materialSkinNPCs, ",")))
    end
    if route.materialNPCs then overrides[route.id] = {npcs=route.materialNPCs,pace=100} end
end
for id in pairs(maps) do routeIDs[#routeIDs + 1] = id end
table.sort(routeIDs)
for _, id in ipairs(routeIDs) do
    local profile = overrides[id] or TuFarmeoForeverOnlineDrops[id] or TuFarmeoForeverClassicDrops[id]
    if profile and profile.npcs and #profile.npcs > 0 then
        print(("route\t%s\t%d\t%d\t%s"):format(id, maps[id], profile.pace, table.concat(profile.npcs, ",")))
    end
end
