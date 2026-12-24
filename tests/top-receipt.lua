local addon = { market = { sessionQuote = function() return {} end } }
assert(loadfile("Session.lua"))("TuFarmeoForever", addon)
local s = addon.session
function GetServerTime() return 5000000 end
local function entry(id, seconds)
    return {capture="loot", combatScope=true, combatRunID=id, character="Nico",
        level=50, class="PRIEST", capturedAt=GetServerTime()-100, seconds=seconds,
        groupChecked=true, captureAvailable=true, skipped=0, loot={}, coinsCopper=10000,
        vendorCopper=0, auctionNetCopper=0}
end
local a, b = entry("a", 450), entry("b", 450)
local db = {farm={a}}
local function receipt(e) return s.topReceipt(db, "farm", e or a, "Nico", 50, "PRIEST") end
assert(receipt():find("1/2 sesiones",1,true))
assert(receipt():find("solo ruta",1,true))
table.insert(db.farm,b)
assert(receipt():find("Oro/h disponible",1,true))
assert(s.personalRate(db,"farm","Nico",50,"PRIEST") == 8)
local function excludes(key, value, label)
    local old = a[key]
    a[key] = value
    local line, counts = receipt()
    assert(counts == false and line:find(label,1,true), line)
    assert(not s.personalRate(db,"farm","Nico",50,"PRIEST"))
    a[key] = old
end
excludes("nonSolo",true,"Sesión en grupo")
excludes("unverifiedGroup",true,"No se pudo confirmar")
excludes("seconds",299,"Menos de 5")
excludes("skipped",1,"incompleta")
excludes("areaIndex",1,"Sector sin verificar")
excludes("capturedAt",0,"30 días")
excludes("level",47,"no comparable")
a.loot = {{itemID=4306,quantity=1}}
assert(receipt():find("sin valor verificable",1,true))
assert(s.recap(a).total == 10000, "eligibility must not mutate historical totals")
print("OK: Historial usa el mismo criterio que Top y explica avance, exclusión y alcance")
