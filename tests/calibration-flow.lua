-- Full flow against the actual TOC, shipped routes and UI/event wiring.
local frames, messages, advance = dofile("tests/support/fake-ui.lua")
local addon, map, group, age, price = {}, 1441, 0, 0, 1000
TuFarmeoForeverDB = {rewardSound=false, rewardEffects=false}
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Recibes botín: %s", "Recibes botín: %sx%d"
YOU_LOOT_MONEY = "Obtienes %s"
local serverClockOffset = 100000
function GetServerTime() return serverClockOffset + GetTime() end
function GetNumGroupMembers() return group end
C_Timer.After = function() end
C_Map = {GetBestMapForUnit=function() return map end, GetMapInfo=function(id)
    return {parentMapID = id==90001 and 1441 or nil}
end}
local silk = "|cff1eff00|Hitem:4306::::::::|h[Paño de seda]|h|r"
C_Item={GetItemInfo=function() return "Paño de seda",silk,1,nil,nil,nil,nil,nil,nil,nil,200,nil,nil,0 end}
Auctionator={API={v1={
    GetAuctionPriceByItemID=function(_,id) if id==4306 then return price end end,
    GetAuctionAgeByItemID=function() return age end,
    GetAuctionPriceByItemLink=function() return price end,
    GetAuctionAgeByItemLink=function() return age end,
    IsAuctionDataExactByItemLink=function() return true end,
}}}
local function loadAddon()
    for line in io.lines("TuFarmeoForever.toc") do
        local file=line:match("^%s*([^#%s]%S*)%s*$")
        if file then assert(loadfile(file))("TuFarmeoForever",addon) end
    end
end
loadAddon()
local function event(name,...)
    local count = #frames
    for i=1,count do
        local f = frames[i]
        if f.events and f.events[name] and f.scripts.OnEvent then f.scripts.OnEvent(f,name,...) end
    end
end
local function label(parent, s)
    if parent:IsVisible() then
        if parent.kind=="FontString" and type(parent.text)=="string" and parent.text:find(s,1,true) then return parent end
        for _, child in ipairs(parent.children) do local result=label(child,s); if result then return result end end
    end
end
local function button(text)
    for _,f in ipairs(frames) do
        if f.kind=="Button" and f.text==text and f:IsVisible() and f.scripts.OnClick then return f end
    end
end
local function click(f) assert(f and f.scripts.OnClick); f.scripts.OnClick(f) end
local lineID = 0
local function loot(n, override)
    lineID=lineID+1
    event("CHAT_MSG_LOOT",string.format(LOOT_ITEM_SELF_MULTIPLE,override or silk,n),"","","","","",0,0,"",0,lineID)
end
local function openSilk()
    SlashCmdList.TUFARMEOFOREVER("materiales 4306")
    return assert(TuFarmeoForeverMaterials)
end
local function measure(ui, action)
    for _,f in ipairs(ui.children) do
        if type(f.route)=="table" and f.route.spot.id=="needles-harpias" then local target = assert(f[action or "measure"]); assert(target:IsVisible()); click(target); return end
    end
    error("Silk route not visible")
end
event("ADDON_LOADED", "TuFarmeoForever")
event("PLAYER_LOGIN")
local ui=openSilk()
local qty=assert(TuFarmeoForeverMaterialsQuantity)
assert(not button("Usar meta y medir"))
local bagCount = 40
C_Item.GetItemCount = function() return bagCount end
qty:SetText("40")
click(assert(button("Contar bolsas")))
assert(not button("Usar meta y medir") and label(ui, "Meta cubierta con tus bolsas"))
bagCount=nil
event("BAG_UPDATE_DELAYED")
assert(not button("Usar meta y medir") and label(ui, "Sin lectura de bolsas"))
bagCount=12
event("BAG_UPDATE_DELAYED")
assert(button("Usar meta y medir"))
SlashCmdList.TUFARMEOFOREVER("meta oro 4")
assert(table.remove(messages):find("meta fijada",1,true))
measure(ui,"usePlan")
assert(ui:IsShown() and TuFarmeoForeverDB.goalGoldCopper==40000 and not addon.session.running())
assert(table.remove(messages):find("ya tienes una meta",1,true))
SlashCmdList.TUFARMEOFOREVER("meta borrar")
assert(table.remove(messages):find("meta borrada",1,true))
measure(ui,"usePlan")
assert(TuFarmeoForeverDB.goalItemID==4306 and TuFarmeoForeverDB.goalItemCount==28)
assert(not addon.session.running())
assert(not ui:IsShown() and TuFarmeoForeverDB.selected=="needles-harpias")
local start=assert(button("Iniciar"))
assert(label(start.parent,"Medición · Paño de seda"))
click(start)
advance(150); loot(5)
click(assert(button("Pausar")))
assert(label(start.parent, "5 / 28 Paño de seda"))
loot(200)
-- Reconstruct the entire UI and addon from a SavedVariables snapshot.
local function savedCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = savedCopy(item) end
    return copy
end
event("PLAYER_LOGOUT")
assert(TuFarmeoForeverDB.activeSession and TuFarmeoForeverDB.goalItemCount==28)
local persisted = savedCopy(TuFarmeoForeverDB)
serverClockOffset = GetServerTime() + 15
frames, messages, advance = dofile("tests/support/fake-ui.lua")
C_Timer.After = function() end
TuFarmeoForeverDB, addon = persisted, {}
loadAddon()
event("ADDON_LOADED", "TuFarmeoForever")
event("PLAYER_LOGIN")
assert(table.remove(messages):find("recuperada en pausa manual",1,true))
SlashCmdList.TUFARMEOFOREVER("")
local resumed = assert(button("Continuar"))
local reloadedHUD = resumed.parent
assert(label(reloadedHUD, "5 / 28 Paño de seda") and label(reloadedHUD, "02:30"))
assert(addon.session.running() and addon.session.measurement()==4306)
click(resumed)
assert(label(reloadedHUD, "5 / 28 Paño de seda"))
event("MAIL_SHOW"); advance(45); event("MAIL_CLOSED")
map=123; event("ZONE_CHANGED_NEW_AREA"); loot(30); advance(45)
map=90001; event("ZONE_CHANGED_INDOORS"); advance(150); loot(5)
click(assert(button("Detener")))
assert(label(reloadedHUD, "10 / 28 Paño de seda"))
local a=assert(TuFarmeoForeverDB.sessions["needles-harpias"][1])
assert(a.measurementID and not a.nonSolo and not a.unverifiedGroup and a.seconds==300 and a.pausedSeconds==90 and a.lootQuantity==10)
local journal=assert(TuFarmeoForeverJournal)
assert(label(journal,"Meta guardada: 10 / 28 Paño de seda"))
assert(label(journal,"Monedas recogidas") and label(journal,"AH potencial (neta)"))
assert(label(journal,"5:00 activos") and not label(journal,"(preliminar)"))
assert(label(journal,"Tu ritmo · contó · 1/2 sesiones · 5:00/15:00 activos"))
assert(a.calibration.included and not a.calibration.rate)
local records=TuFarmeoForeverDB.sessions["needles-harpias"]
records[#records+1]={capture="loot",character="alt",seconds=999,lootQuantity=50,loot={}}
SlashCmdList.TUFARMEOFOREVER("meta oro 40")
assert(table.remove(messages):find("meta fijada",1,true))
assert(label(reloadedHUD,"10 / 28 Paño de seda") and not label(reloadedHUD,"40.0 oro"))
SlashCmdList.TUFARMEOFOREVER("historial")
assert(label(journal,"Meta guardada: 10 / 28 Paño de seda"))
assert(addon.session.latestLoot(TuFarmeoForeverDB.sessions,"needles-harpias","alt")==records[#records])
assert(not addon.session.latestLoot(TuFarmeoForeverDB.sessions,"needles-harpias",nil))
records[#records]=nil
TuFarmeoForeverDB.goalGoldCopper=nil
TuFarmeoForeverDB.goalItemID,TuFarmeoForeverDB.goalItemName,TuFarmeoForeverDB.goalItemCount=4306,"Paño de seda",28
ui=openSilk()
assert(not label(ui,"sesiones propias"))
measure(ui); click(assert(button("Iniciar")))
advance(300); click(assert(button("Detener"))) -- Complete sample with zero silk.
local b=assert(TuFarmeoForeverDB.sessions["needles-harpias"][2])
assert(b.measurementID~=a.measurementID and b.seconds==300 and b.calibration.included and not b.calibration.rate)
assert(label(journal,"Tu ritmo · contó · 2/2 sesiones · 10:00/15:00 activos"))
UIParent:SetSize(500,400)
click(assert(button("Volver a Materiales")))
assert(not journal:IsShown() and not addon.session.running())
assert(label(ui,"Tu ruta ·") and label(ui,"2/2 sesiones · 10:00/15:00 activos"))
assert(ui.scale == (400 - 16) / 569)
UIParent:SetSize(1000,800)
measure(ui); click(assert(button("Iniciar")))
advance(300); loot(20); click(assert(button("Detener")))
assert(label(journal,"Tu ritmo · contó · 120.0 u/h medidos"))
click(assert(button("Volver a Materiales")))
assert(label(ui,"3 sesiones propias · 15:00 activos") and label(ui,"120.0 u/h") and label(ui,"11.40 oro/h"))
price=2000; addon.market.invalidate()
ui.scripts.OnUpdate(ui,.55)
assert(label(ui,"120.0 u/h") and label(ui,"22.80 oro/h"))
measure(ui); click(assert(button("Iniciar")))
group=2; event("GROUP_ROSTER_UPDATE"); advance(600); loot(200)
group=0; event("GROUP_ROSTER_UPDATE"); click(assert(button("Detener")))
assert(TuFarmeoForeverDB.sessions["needles-harpias"][4].nonSolo)
assert(label(journal,"Tu ritmo · no contó: Recorrido en grupo"))
click(assert(button("Volver a Materiales")))
assert(label(ui,"120.0 u/h") and not label(ui,"4 sesiones propias"))
measure(ui); click(assert(button("Iniciar")))
advance(299); click(assert(button("Detener")))
assert(label(journal,"Tu ritmo · no contó: Necesita al menos 5 min activos"))
click(assert(button("Volver a Materiales")))
ui:Hide()
local hud=reloadedHUD
hud:Show()
click(assert(button("Iniciar"))) -- Same route, but now a regular session.
assert(addon.session.running() and not addon.session.measurement())
ui=openSilk()
assert(TuFarmeoForeverMaterialsQuantity):SetText("28")
measure(ui,"usePlan")
assert(ui:IsShown() and TuFarmeoForeverDB.goalItemCount==28 and not addon.session.measurement())
assert(table.remove(messages):find("termina el farmeo actual",1,true))
measure(ui)
assert(ui:IsShown() and addon.session.running() and not addon.session.measurement())
assert(messages[#messages]:find("termina el farmeo actual",1,true))
table.remove(messages)
click(assert(button("Detener")))
assert(#messages==0,table.concat(messages,"\n"))
io.write("OK: Materiales → Medir → HUD → resultado → misma ruta, minutos activos y tasa observada\n")
