-- Export a production route preview with explicitly illustrative map dimensions.
local addon = {}
for _,file in ipairs({"Spots.lua","LootNames.lua","Catalog.lua","Materials.lua"}) do
    assert(loadfile(file))("TuFarmeoForever",addon)
end
for _,file in ipairs({"LocalCatalog","MaterialNodes","MaterialGatherEvidence","MaterialGatherStacks"}) do
    dofile("Data/"..file..".lua")
end
local m=addon.materials
local spots=addon.catalog.load(addon.spots,TuFarmeoForeverLocalCatalog,error)
m.addGatheringZones(spots,TuFarmeoForeverMaterialNodeRows)
local map=tonumber(arg[1]) or 1417
local rows=m.rank(spots,2772,{level=40,nodeRows=TuFarmeoForeverMaterialNodeRows,
    gatherEvidence=TuFarmeoForeverGatherEvidence,measuredStacks=TuFarmeoForeverGatherStacks,
    dimensions=function() return 3800,2500 end,skillRank=function() return 175 end,nodeMode="foot"})
for _,row in ipairs(rows) do
    if row.spot.map==map and row.point.trace then
        print(row.spot.zone)
        print(("%.0f–%.0f u/h · Escenario a pie"):format(row.low,row.high))
        for _,p in ipairs(row.point.trace) do print(("%.3f\t%.3f"):format(p[1],p[2])) end
        return
    end
end
error("No scenario for fixture map " .. map)
