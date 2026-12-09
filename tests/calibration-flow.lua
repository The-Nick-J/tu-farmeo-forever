-- Full flow against the actual TOC, shipped routes and UI/event wiring.
local frames, messages, advance = dofile("tests/support/fake-ui.lua")
local addon, map, group, age, price = {}, 1441, 0, 0, 1000
TuFarmeoForeverDB = {rewardSound=false, rewardEffects=false}
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Recibes botín: %s", "Recibes botín: %sx%d"
YOU_LOOT_MONEY = "Obtienes %s"
function GetServerTime() return 100000 + GetTime() end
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
for line in io.lines("TuFarmeoForever.toc") do
    local file=line:match("^%s*([^#%s]%S*)%s*$")
    if file then assert(loadfile(file))("TuFarmeoForever",addon) end
end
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
local function measure(ui)
    for _,f in ipairs(ui.children) do
        if type(f.route)=="table" and f.route.spot.id=="needles-harpias" then click(assert(f.measure)); return end
    end
    error("Silk route not visible")
end
event("ADDON_LOADED", "TuFarmeoForever")
event("PLAYER_LOGIN")
local ui=openSilk()
measure(ui)
assert(not ui:IsShown() and TuFarmeoForeverDB.selected=="needles-harpias")
local start=assert(button("Iniciar"))
assert(label(start.parent,"Medición · Paño de seda"))
click(start)
advance(150); loot(5)
event("MAIL_SHOW"); advance(45); event("MAIL_CLOSED")
map=123; event("ZONE_CHANGED_NEW_AREA"); loot(30); advance(45)
map=90001; event("ZONE_CHANGED_INDOORS"); advance(150); loot(5)
click(assert(button("Detener")))
local a=assert(TuFarmeoForeverDB.sessions["needles-harpias"][1])
assert(a.measurementID and not a.nonSolo and not a.unverifiedGroup and a.seconds==300 and a.pausedSeconds==90 and a.lootQuantity==10)
ui=openSilk()
assert(not label(ui,"sesiones propias"))
measure(ui); click(assert(button("Iniciar")))
advance(600); loot(20); click(assert(button("Detener")))
local b=assert(TuFarmeoForeverDB.sessions["needles-harpias"][2])
assert(b.measurementID~=a.measurementID and b.seconds==600)
ui=openSilk()
assert(label(ui,"2 sesiones propias") and label(ui,"120.0 u/h") and label(ui,"11.40 oro/h"))
price=2000; addon.market.invalidate()
ui.scripts.OnUpdate(ui,.55)
assert(label(ui,"120.0 u/h") and label(ui,"22.80 oro/h"))
measure(ui); click(assert(button("Iniciar")))
group=2; event("GROUP_ROSTER_UPDATE"); advance(600); loot(200)
group=0; event("GROUP_ROSTER_UPDATE"); click(assert(button("Detener")))
assert(TuFarmeoForeverDB.sessions["needles-harpias"][3].nonSolo)
ui=openSilk()
assert(label(ui,"120.0 u/h") and not label(ui,"3 sesiones propias"))
ui:Hide()
local hud=start.parent
hud:Show()
click(assert(button("Iniciar"))) -- Same route, but now a regular session.
assert(addon.session.running() and not addon.session.measurement())
ui=openSilk()
measure(ui)
assert(ui:IsShown() and addon.session.running() and not addon.session.measurement())
assert(messages[#messages]:find("termina el farmeo actual",1,true))
table.remove(messages)
click(assert(button("Detener")))
assert(#messages==0,table.concat(messages,"\n"))
io.write("OK: Materiales → Medir → HUD → dos sesiones → tasa observada y precio renovado\n")
