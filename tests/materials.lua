local addon = {}
for _, file in ipairs({"LootNames.lua", "Market.lua", "Materials.lua"}) do assert(loadfile(file))("TuFarmeoForever", addon) end
local m, market = addon.materials, addon.market
local now, price, age = 10000000, 2000, 0
assert(market.materialQuote(4306).status == "unavailable")
Auctionator = {API = {v1 = {
    GetAuctionPriceByItemID = function(_, id) assert(id == 4306); return price end,
    GetAuctionAgeByItemID = function(_, id) assert(id == 4306); return age end,
}}}
local q = market.materialQuote(4306)
assert(q.status == "current" and q.unit == 2000 and q.age == 0)
assert(math.abs(m.goldPerHour(50, q) - 9.5) < 1e-8)
age = 4; assert(market.materialQuote(4306).status == "stale" and not m.goldPerHour(50, market.materialQuote(4306)))
age = nil; assert(market.materialQuote(4306).status == "unknownAge")
price = 0; assert(market.materialQuote(4306).status == "missing")
price = 0/0; assert(market.materialQuote(4306).status == "missing")
price = 2000; age = 0

local function spot(id) return {id=id, name=id, zone=id, minLevel=10} end
local easy, hard, dungeon, small, classic, node = spot("easy"), spot("hard"), spot("group"), spot("small"), spot("classic"), spot("node")
dungeon.groupSuggested = true
local spots = {easy, hard, dungeon, small, classic, node}
local function profile(amount, sample, pct)
    return {drops={{4306,amount,pct}}, source="Fixture", materialStats=true, pace=100, sample=sample}
end
local context = {level=29, class="PRIEST", character="x", now=now, levels={
    easy={max=26},hard={max=40},group={max=30},small={max=25},classic={max=25},
}, observed={easy=profile(.50,150,.34),hard=profile(.85,200,.60),group=profile(1,200,.80),small=profile(.80,3,.60)},
    classic={classic=profile(.70,0)}, nodes={[4306]={node={spawns=20, source="Nodes", skillMin=75, profession="Minería"}}}}
local ranked, leads = m.rank(spots,4306,context)
assert(#ranked == 0 and leads[1].spot == easy and leads[1].basis == "combatEvidence" and leads[1].chance == .34)
assert(#leads == 5 and leads[2].spot == node and leads[1].units == nil)
local function session(quantity,timestamp)
    return {capture="loot",character="x",level=29,class="PRIEST",seconds=500,capturedAt=timestamp or now,
        loot={{itemID=4306,quantity=quantity}},skipped=0,captureAvailable=true}
end
context.sessions={easy={session(10),session(0),session(999, now-31*86400)}}
local output = m.rank(spots,4306,context)
assert(output[1].basis == "personal" and output[1].units == 36 and output[1].count == 2)
context.sessions.easy[2].skipped=1
local _, remaining = m.rank(spots,4306,context)
assert(remaining[1].basis == "combatEvidence")
context.skillRank=function() return 70 end
local r,l=m.rank(spots,4306,context)
assert(l[#l].spot == node and l[#l].blocked:find("Habilidad insuficiente", 1, true))
context.skillRank=function() return 100 end
local n=context.nodes[4306].node
n.unitsPerWindow, n.windowsPerHour, n.routeMinutes = 2, 80, 20
local found
for _, row in ipairs(m.rank(spots,4306,context)) do if row.spot==node then found=row.units end end
assert(found==120)

dofile("Data/MaterialDrops.lua")
local observed=TuFarmeoForeverMaterialDrops
assert(observed["arathi-witherbark"].sample >= 100)
assert(observed["needles-harpias"].npcs[1] == 4101)
local candidates={}
for _, id in ipairs({"arathi-witherbark", "needles-harpias", "hillsbrad-gnolls"}) do candidates[#candidates+1]=spot(id) end
dofile("Data/CombatLevels.lua")
local _,silk=m.rank(candidates,4306,{level=40,observed=observed,levels=TuFarmeoForeverCombatLevels})
assert(#silk == 3 and silk[1].spot.id == "needles-harpias" and silk[2].spot.id == "arathi-witherbark")
print("OK: actualización AH, procedencia Forever, niveles, calidad de muestra, sesiones y límites de nodos")

-- A duplicated restored record cannot make one clean session count twice.
context.level = 29
context.sessions={easy={session(20),session(20),session(999),session(999)}}
local e = context.sessions.easy
e[1].measurementID, e[2].measurementID = "test:same", "test:same"
e[3].inconsistentTier, e[4].unverifiedGroup = true, true
local _, calibration = m.rank({easy},4306,context)
assert(calibration[1].basis == "combatEvidence" and calibration[1].count==1)
local function inspect(run, scope, tier)
    return m.calibration(e,4306,context,scope,tier,run)
end
assert(inspect(e[2]).reason=="duplicate" and inspect(e[3]).reason=="skill" and inspect(e[4]).reason=="groupUnknown")
local incomplete=session(900); incomplete.skipped=1; e[#e+1]=incomplete
assert(inspect(incomplete).reason=="capture")
local moved=session(900); moved.scopeMap,moved.materialID,moved.gatherTier=1434,4306,25; e[#e+1]=moved
assert(inspect(moved,1434,50).reason=="skill" and inspect(moved,1111,25).reason=="route")
local other=session(900); other.character="alt"; e[#e+1]=other
assert(inspect(other).reason=="character")
assert(inspect(e[1]).included)
assert(m.calibrationProgress(2,899)=="2/2 sesiones · 14:59/15:00 activos")
context.sessions=nil

-- Reference gathering math: no data or a restricted skill must not show numbers.
dofile("Data/MaterialNodes.lua")
dofile("Data/MaterialGatherEvidence.lua")
local initialized={spot("existing")}
m.addGatheringZones(initialized,TuFarmeoForeverMaterialNodeRows)
assert(#initialized>20)
local before=#initialized
m.addGatheringZones(initialized,TuFarmeoForeverMaterialNodeRows)
assert(#initialized==before)
local _, iron = m.nodeContext(initialized,TuFarmeoForeverMaterialNodeRows,2772)
local arathi = assert(iron["gather-material-zone-1417"])
local geometry = {nodeMode="foot",gatherEvidence=TuFarmeoForeverGatherEvidence,dimensions=function(id)
    assert(id==1417); return 3800,2500
end}
assert(not m.nodeScenario(arathi,124,2772,geometry,1417))
assert(not m.nodeScenario(arathi,125,3820,geometry,1417)) -- eight windows, one reporter
local lo, hi, x, y, windows, circuit = m.nodeScenario(arathi,125,2772,geometry,1417)
assert(lo>0 and hi>=lo and windows==97 and circuit>=5)
assert(x>0 and x<100 and y>0 and y<100)
geometry.nodeMode="mounted"
local faster = m.nodeScenario(arathi,125,2772,geometry,1417)
assert(faster>=lo)
geometry.dimensions=function() end
assert(not m.nodeScenario(arathi,125,2772,geometry,1417))
local unknown = {level=50,nodeMode="foot",nodeRows=TuFarmeoForeverMaterialNodeRows,
    gatherEvidence=TuFarmeoForeverGatherEvidence,dimensions=function() return 3000,2100 end}
local estimates, spare = m.rank(initialized,2772,unknown)
assert(#estimates==0 and #spare>=3)
unknown.skillRank=function() return 125 end
estimates,spare=m.rank(initialized,2772,unknown)
assert(#estimates>=3 and estimates[1].basis=="nodeScenario")
assert(estimates[1].low <= estimates[1].units and estimates[1].units <= estimates[1].high)
print("OK: ventanas Everloot, rutas únicas, profesión, opción a pie/montura y límites de dimensiones")

dofile("Data/MaterialGatherStacks.lua")
geometry.dimensions=function() return 3800,2500 end
geometry.measuredStacks=TuFarmeoForeverGatherStacks
local lowStack=m.nodeScenario(arathi,125,2772,geometry,1417)
geometry.measuredStacks={[2772]={object=1731, chance=1, quantity=99, windows=100}}
local baseline=m.nodeScenario(arathi,125,2772,geometry,1417)
assert(lowStack <= baseline and lowStack >= baseline*.99) -- copper data must not change iron
unknown.mapMin=function() return 60 end
local blocked, warning=m.rank(initialized,2772,unknown)
assert(#blocked==0 and #warning>=3 and warning[1].blocked:find("Zona sobre tu nivel",1,true))
assert(observed["desolace-odiofuria"].sample == 209 and observed["stv-kurzen-exterior"].sample==220)
assert(observed["stv-bloodscalp-tela"].sample==351)
print("OK: cantidades verificadas no se mezclan entre menas; zonas altas no reciben pronóstico")

-- Observed anchors use map fractions and are not advertised as spawn locations.
local anchor=observed["stv-kurzen-exterior"].focus
assert(math.abs(anchor[1]-.45)<1e-9 and math.abs(anchor[2]-.11)<1e-9)
assert(anchor[3]>=12 and anchor[3]<=anchor[4])
local _, focusedRow=m.rank({spot("stv-kurzen-exterior")},4306,{level=40,observed=observed,
    levels=TuFarmeoForeverCombatLevels})
assert(focusedRow[1].pointKind=="hotspot" and focusedRow[1].point[1]==.45)

-- A run targeted at another material cannot contribute a misleading zero.
local sampleRoute={id="gather-test",map=1434,name="Prueba",zone="Prueba"}
local profileContext={level=29,class="PRIEST",character="x",now=now,
    skillRank=function() return 65 end,
    nodes={[2771]={["gather-test"]={spawns=20,skillMin=65,profession="Minería"}}},
    sessions={["gather-test"]={
        {seconds=600,capture="loot",captureAvailable=true,character="x",level=29,scopeMap=1434,materialID=2770,gatherTier=1,capturedAt=now,loot={}},
        {seconds=600,capture="loot",captureAvailable=true,character="x",level=29,scopeMap=1434,materialID=2771,gatherTier=65,capturedAt=now,loot={{itemID=2771,quantity=8}}},
    }}
}
assert(#m.rank({sampleRoute},2771,profileContext)==0)
local e1=profileContext.sessions["gather-test"][1]; e1.materialID,e1.gatherTier=2771,65
local own=m.rank({sampleRoute},2771,profileContext)
assert(#own==1 and own[1].units==24 and own[1].basis=="personal")
e1.scopeMap=1451
assert(#m.rank({sampleRoute},2771,profileContext)==0)

e1.scopeMap=1434; e1.nonSolo=true
assert(#m.rank({sampleRoute},2771,profileContext)==0)

-- Expected active time is separate from the auction snapshot, and a single
-- circuit never assumes that nodes are available again after the trial.
assert(m.quantity("0042") == 42 and m.quantity(9999) == 9999)
for _, amount in ipairs({"", "0", "12.5", "1e2", "10000", "20x", 0, -1, 1.5, 0/0, math.huge}) do
    assert(m.quantity(amount) == nil)
end
local quote = {status="current",unit=1200}
assert(m.buyBudget("50", quote)==60000 and not m.buyBudget(10000,quote))
assert(not m.buyBudget(9999, {status="current",unit=9007199254740991}))
quote.status="stale"; assert(not m.buyBudget(20,quote))
assert(m.planTime({units=90,basis="combat"}, 100).minutes==67)
assert(m.planTime({units=0,basis="personal"}, 10) == nil)
assert(m.planTime({units=20,blocked="Sin profesión"}, 10) == nil)
local circuit = {units=45,basis="nodeScenario",low=30,high=60}
local minutes = m.planTime(circuit, 10)
assert(minutes.minutes==10 and minutes.slow==20 and not minutes.outside)
minutes = m.planTime(circuit, 15)
assert(minutes.minutes==15 and minutes.slow==20 and minutes.outside)
minutes = m.planTime(circuit, 25)
assert(minutes.outside and not minutes.minutes)
print("OK: metas por cantidad, compra al escaneo y límite de una sola vuelta")

-- Lots of kills do not compensate for one item window.
local scarce = {id="scarce",name="scarce",zone="scarce",map=1}
local stronger = {id="stronger",name="stronger",zone="stronger",map=1}
local function source(sample, opened, count, rate)
    return {materialStats=true, sample=sample, opened=opened, lootable=sample, pace=100,
        drops={{4306,rate,count/opened,nil,nil,count}}}
end
local supportContext={level=28, levels={scarce={max=18}, stronger={max=18}}, observed={
    scarce=source(300,300,2,.25), stronger=source(79,77,17,.23),
}}
local rates, leads = m.rank({scarce,stronger},4306,supportContext)
assert(#rates==0 and leads[1].spot==stronger and leads[1].hits==17 and leads[1].opened==77)
assert(#leads==2 and leads[2].spot==scarce and not leads[2].units and leads[2].hits==2)
supportContext.observed.scarce=source(300,300,5,.25)
rates,leads=m.rank({scarce,stronger},4306,supportContext)
assert(#rates==0 and #leads==2 and leads[1].spot==stronger and leads[2].drop>leads[1].drop)
print("OK: separar respaldo por material, días de escaneo y ritmo estimado")
