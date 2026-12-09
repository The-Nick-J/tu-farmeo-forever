-- Production datasets exercised across character levels and skill breakpoints.
-- Fixed map dimensions and prices here deliberately describe a fixture, not retail/server values.
local addon={}
for _,file in ipairs({"Spots.lua","LootNames.lua","Catalog.lua","Materials.lua"}) do
    assert(loadfile(file))("TuFarmeoForever",addon)
end
for _,file in ipairs({"LocalCatalog","OnlineDrops","ClassicReference","CombatLevels","MaterialDrops",
    "MaterialNodes","MaterialGatherEvidence","MaterialGatherStacks"}) do dofile("Data/"..file..".lua") end

local materials=addon.materials
local spots=addon.catalog.load(addon.spots,TuFarmeoForeverLocalCatalog,error)
materials.addGatheringZones(spots,TuFarmeoForeverMaterialNodeRows)
local ids={}
for _,spot in ipairs(spots) do
    assert(not ids[spot.id],"duplicate route " .. spot.id)
    ids[spot.id]=true
end
local function context(level, rank, mode, width, height)
    return {level=level, class="PRIEST", now=1796775000, itemLevel=27, character="fixture",
        nodeRows=TuFarmeoForeverMaterialNodeRows, observed=TuFarmeoForeverMaterialDrops,
        mobs=TuFarmeoForeverOnlineDrops, classic=TuFarmeoForeverClassicDrops,
        levels=TuFarmeoForeverCombatLevels, gatherEvidence=TuFarmeoForeverGatherEvidence,
        measuredStacks=TuFarmeoForeverGatherStacks, nodeMode=mode,
        skillRank=function() return rank end, dimensions=function() return width,height end}
end

local ranks=0
for _,item in ipairs(materials.catalog) do
    local prior={}
    for level=1,60 do
        local rows,leads=materials.rank(spots,item[1],context(level,0,nil,3600,2400))
        local seen,scores={},math.huge
        for _,row in ipairs(rows) do
            assert(row.rankScore<=scores and row.units>0 and not row.blocked)
            assert(not row.group and not seen[row.spot.id])
            if row.basis=="combat" then
                assert(level+3>=row.mobLevel and row.kills<=100)
                assert(row.units+1e-9 >= (prior[row.spot.id] or 0),"higher level should not reduce fixed-catalog combat rate")
                prior[row.spot.id]=row.units
            end
            if row.point then assert(row.point[1]>=0 and row.point[1]<=1 and row.point[2]>=0 and row.point[2]<=1) end
            seen[row.spot.id],scores=true,row.rankScore
        end
        for _,row in ipairs(leads) do assert(not seen[row.spot.id]);seen[row.spot.id]=true end
        ranks=ranks+1
    end
end

local simulations=0
for _,item in ipairs(materials.catalog) do
    if item[4]=="Minería" or item[4]=="Herboristería" then
        for _,level in ipairs({20,40,60}) do
            for _,skill in ipairs({0,1,49,50,64,65,124,125,174,175,244,245,274,275,300}) do
                for _,w in ipairs({1800,3600,7200}) do
                    local foot=materials.rank(spots,item[1],context(level,skill,"foot",w,w*.67))
                    local mount=materials.rank(spots,item[1],context(level,skill,"mounted",w,w*.67))
                    local mountedByID={}
                    for _,row in ipairs(mount) do mountedByID[row.spot.id]=row end
                    for _,row in ipairs(foot) do
                        if row.basis=="nodeScenario" then
                            local faster=assert(mountedByID[row.spot.id])
                            assert(not row.blocked and row.point and row.low<=row.high)
                            assert(faster.low+1e-9>=row.low and faster.high+1e-9>=row.high)
                            assert(row.low<=3*.25*row.circuitPoints*2.05+1e-9)
                            assert(row.high<=3*.50*row.circuitPoints*2.05+1e-9)
                            assert(row.windows>=20 and row.nodeCount>=row.circuitPoints)
                        end
                    end
                    simulations=simulations+2
                end
            end
        end
    end
end
assert(ranks>1000 and simulations>2000)
print(("OK: %d combinaciones de nivel/material y %d escenarios de recolección"):format(ranks,simulations))
