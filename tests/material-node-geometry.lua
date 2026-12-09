local addon = {}
assert(loadfile("Materials.lua"))("TuFarmeoForever",addon)
dofile("Data/MaterialNodes.lua")
dofile("Data/MaterialGatherEvidence.lua")
local materials=addon.materials
local meterW,meterH=5000,2000
local ctx={gatherEvidence=TuFarmeoForeverGatherEvidence,dimensions=function() return meterW,meterH end,nodeMode="foot"}
local function route(primary, alternates)
    return {tiers={{125,15,primary,alternates}}}
end
-- A 70%-of-map gap cannot bridge two otherwise valid clusters.
local close={1010,1011,1012,1013,1014}
local disconnected={1010,1011,1012,1013,1014,8080,8081,8082,8083,8084,8085}
local a,b,_,_,_,inspected,trace=materials.nodeScenario(route(disconnected),125,2772,ctx,1)
local lo,hi=materials.nodeScenario(route(close),125,2772,ctx,1)
assert(inspected==5 and a==lo and b==hi)
assert(#trace==5 and trace[1][1]==.105 and trace[#trace][2]==.145)
for i=1,#trace do assert(trace[i][1]<.2 and trace[i][2]<.2) end
assert(not materials.nodeScenario(route({1010,1011,1012,1013,8080,8081,8082,8083,8084}),125,2772,ctx,1))
assert(not materials.nodeScenario(route({1010,1011,1012,1013,1014,1014}),125,2772,ctx,1))
-- Identical # of points, size of physical steps favors an alternate start.
local across, vertical={1010,1110,1210,1310,1410,1510},{3020,3021,3022,3023,3024,3025}
local function pick()
    return materials.nodeScenario(route(across,{vertical}),125,2772,ctx,1)
end
local loF,hiF,xF,yF=pick()
assert(xF==30.5 and yF==20.5)
ctx.nodeMode="mounted"
local loM,hiM,xM,yM=pick()
assert(xM==xF and yM==yF and loM>=loF and hiM>=hiF)
meterW,meterH=2000,5000
local _,_,x,y=pick()
assert(x==10.5 and y==10.5)
assert(not materials.nodeScenario(route(close),124,2772,ctx,1))

local paths, alternatives, excluded=0,0,0
for _,row in ipairs(TuFarmeoForeverMaterialNodeRows) do
    for _,tier in ipairs(row[4]) do
        local primary=tier[3]
        local candidates={primary}
        if #primary==0 then excluded=excluded+1 end
        for _,alt in ipairs(tier[4] or {}) do candidates[#candidates+1]=alt;alternatives=alternatives+1 end
        assert(#candidates<=4)
        local distinct={}
        for _,path in ipairs(candidates) do
            local coords={}
            local key=table.concat(path,",")
            assert(not distinct[key]);distinct[key]=true
            assert(#path<=math.min(72,tier[2]) and (#path==0 or #path>=5))
            local prior
            for _,cell in ipairs(path) do
                assert(cell>=0 and cell<=9999 and not coords[cell]);coords[cell]=true
                if prior then
                    local dx,dy=math.floor(cell/100)-math.floor(prior/100),cell%100-prior%100
                    assert(dx*dx+dy*dy<=100,"generated path crosses a disconnected gap")
                end
                prior=cell
            end
            paths=paths+1
        end
    end
end
assert(alternatives>25 and excluded>0)
print(("OK: geometría real, %d caminos (%d alternativos) y %d mapas sin recorrido fiable"):format(paths,alternatives,excluded))

-- Added staples use their own recorded node source; Swiftthistle is a
-- secondary result of Briarthorn, not another kind of live plant.
dofile("Data/MaterialGatherStacks.lua")
ctx.measuredStacks=TuFarmeoForeverGatherStacks
ctx.nodeRows=TuFarmeoForeverMaterialNodeRows
ctx.nodeMode="foot"
ctx.level=40
ctx.skillRank=function() return 125 end
local added = {}
materials.addGatheringZones(added,ctx.nodeRows)
local briars=materials.rank(added,2450,ctx)
local swift=materials.rank(added,2452,ctx)
local roots=materials.rank(added,2449,ctx)
local silver, silverLeads=materials.rank(added,2775,ctx)
assert(#briars>=3 and #swift>=3 and #roots>=3)
assert(#silver==0 and #silverLeads>=3 and not silverLeads[1].units)
assert(briars[1].spot.id==swift[1].spot.id and briars[1].low>swift[1].low)
assert(swift[1].gathering.profession=="Herboristería" and swift[1].gathering.nodeLabel)
print("OK: nuevas hierbas basadas en ventanas conocidas; plata sin tasa por muestra insuficiente")
