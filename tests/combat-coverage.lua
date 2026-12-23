dofile("Data/OnlineDrops.lua")
dofile("Data/MaterialDrops.lua")
dofile("Data/CombatLevels.lua")
dofile("Data/LocalCatalog.lua")

local combat, materials = TuFarmeoForeverOnlineDrops, TuFarmeoForeverMaterialDrops
local function byID(model)
    local rows = {}
    for _, row in ipairs(model.drops) do
        assert(row[2] > 0 and not rows[row[1]], "estimated quantities must be positive and unique")
        rows[row[1]] = row
    end
    return rows
end
local function includes(list, item)
    for _, id in ipairs(list or {}) do if id == item then return true end end
    return false
end
local function reconcile(c,m,item,minimumHits)
    local cr,mr = byID(c)[item],byID(m)[item]
    assert(mr[6] >= (minimumHits or 3) and cr and math.abs(cr[2] - mr[2]) < 0.000001)
end

local route = combat["badlands-elementales"]
local ids = {2735,2736,92}
local sector = {"material-badlands-menores","material-badlands-mayores","material-badlands-sur"}
local kills,opened = 0,0
for i,c in ipairs(route.areas) do
    local m = materials[sector[i]]
    assert(#c.npcs == 1 and c.npcs[1] == ids[i] and m.npcs[1] == ids[i])
    assert(c.coverage == "partial" and c.sample == m.sample and c.opened == m.opened and c.lootable == m.lootable)
    kills,opened = kills + c.sample,opened + c.opened
    reconcile(c,m,8150)
    if i == 2 then
        for _, rare in ipairs{7067,7075} do
            assert(byID(m)[rare][6] == 2 and includes(c.coverageFocus,rare) and not byID(c)[rare])
        end
    else
        reconcile(c,m,7067)
    end
end
assert(kills == route.sample and opened == route.opened and includes(route.coverageFocus,7075))
local south, southBand = materials[sector[3]],TuFarmeoForeverCombatLevels[sector[3]]
assert(south.focus[1] == .43 and south.focus[2] == .81 and southBand.min == 39 and southBand.max == 40)
local southCatalog
for _, row in ipairs(TuFarmeoForeverLocalCatalog) do if row.id == sector[3] then southCatalog = row; break end end
assert(southCatalog and southCatalog.materialOnly and southCatalog.materialNPCs[1] == 92)

local jadefire, jadefireMaterial = combat["felcloth-felwood"],materials["felcloth-felwood"]
assert(jadefire.source == jadefireMaterial.source and jadefire.sample == 48 and jadefire.opened == 38)
assert(jadefire.npcs[1] == 7106 and jadefire.npcs[2] == 7110 and jadefire.coin > 0)
reconcile(jadefire,jadefireMaterial,4338)
reconcile(jadefire,jadefireMaterial,14047)
assert(byID(jadefireMaterial)[14256][6] == 1 and not byID(jadefire)[14256] and includes(jadefire.coverageFocus,14256))

for _, id in ipairs{"arathi-witherbark","duskwood-ogres","living-felwood","redridge-gnolls","winterfall-furbolgs"} do
    local c,m = combat[id],materials[id]
    assert(c.coverage == "partial" and #c.coverageFocus > 0 and #c.npcs == #m.npcs)
    for _,npc in ipairs(c.npcs) do assert(includes(m.npcs,npc)) end
    for _, item in ipairs(c.coverageFocus) do assert(byID(m)[item] and not byID(c)[item]) end
end
print("OK: tres sectores Badlands y los Jadefire usan evidencia coherente; las ausencias se señalan sin inventar tasas")
