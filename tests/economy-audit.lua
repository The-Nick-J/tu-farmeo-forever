-- Full level-50 catalog, real /tf Top, delayed Auctionator prices, and scoped receipts.
local addon = {}
local frames, messages, advance = dofile("tests/support/fake-ui.lua")
function UIParent:GetEffectiveScale() return 1 end
C_Timer.After = function() end
function GetServerTime() return 200000 + GetTime() end
function UnitLevel() return 50 end
function UnitClass() return "Sacerdote", "PRIEST" end
function GetLocale() return "esMX" end
local grouped, x, wallet = false, .43, 0
function IsInGroup() return grouped end
function GetMoney() return wallet end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "%s", "%sx%d"
C_Map = {
    GetBestMapForUnit=function() return 1418 end,
    GetPlayerMapPosition=function(mapID)
        assert(mapID == 1418)
        return {GetXY=function() return x,.81 end}
    end,
}
local ask, age
Auctionator = {API={v1={
    GetAuctionPriceByItemID=function(_,id) if id == 7067 then return ask end end,
    GetAuctionAgeByItemID=function(_,id) if id == 7067 then return age end end,
}}}
local function dispatch(event, ...)
    local n=#frames
    for i=1,n do
        local frame=frames[i]
        if frame.events and frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
end
for line in io.lines("TuFarmeoForever.toc") do
    local file=line:match("^%s*([^#%s]%S*)%s*$")
    if file then assert(loadfile(file))("TuFarmeoForever",addon) end
end
dispatch("ADDON_LOADED","TuFarmeoForever")
SlashCmdList.TUFARMEOFOREVER("top badlands")
local top=assert(TuFarmeoForeverTop)
local id="badlands-elementales"
local function find(pred)
    for _, f in ipairs(top.children) do if f:IsVisible() and pred(f) then return f end end
end
local function rowFor(n) return find(function(f) return f.entry and f.entry.spot.id == id and f.entry.areaIndex==n end) end
local group = find(function(f) return f.entry and f.entry.group and f.entry.groupKey==id end)
assert(group and #group.entry.members==3 and not rowFor(3), "three camps collapse into one expandable group")
group.groupButton.scripts.OnClick(group.groupButton)
local south=assert(rowFor(3))
local noAuction=south.entry.perKill
assert(noAuction>0 and not south.entry.total and not south.entry.pace)
south.pinButton.scripts.OnClick(south.pinButton)
assert(TuFarmeoForeverDB.topFavorites[id .. ":3"] and not TuFarmeoForeverDB.topFavorites[id .. ":1"])
south.scripts.OnEnter(south)
local hover=assert(TuFarmeoForeverHoverCard)
local function textUnder(f,needle)
    if not f:IsVisible() then return end
    if type(f.text)=="string" and f.text:find(needle,1,true) then return true end
    for _, child in ipairs(f.children) do if textUnder(child,needle) then return true end end
end
assert(textUnder(hover,"Mayor aporte") and textUnder(hover,"Sin oro/h hasta medir") and textUnder(hover,"Sin cotización AH utilizable"))
south.scripts.OnLeave(south)
dispatch("AUCTION_HOUSE_SHOW")
dispatch("AUCTION_HOUSE_CLOSED")
top.scripts.OnUpdate(top,.4)
ask,age=15000,0 -- Auctionator finishes after close; no callback is installed.
advance(3)
top.scripts.OnUpdate(top,3)
south=assert(rowFor(3))
assert(south.entry.perKill > noAuction and south.entry.total==nil)
assert(math.abs((south.entry.perKill-noAuction) - (15000*.95-400)/10000*(6/54)) < .0001)
age=4
advance(3)
top.scripts.OnUpdate(top,3)
assert(math.abs(rowFor(3).entry.perKill-noAuction)<1e-8)
ask,age=15000,0

local s=addon.session
local contour={{.38,.77},{.47,.77},{.47,.85},{.38,.85}}
local sequence=0
local function capture(area, duration, copper, mode)
    grouped=mode=="group" and true or (mode=="unknown" and "unknown" or false)
    x=.43
    s.start(id,{character="test-character",class="PRIEST",level=50,combatScope=true,scopeMap=1418,
        areaIndex=area,sectorOutline=area and contour or nil})
    if mode=="other camp" then
        x=.18
        -- Even with the HUD closed and no loot, the session frame checks location.
        advance(2)
        for _, f in ipairs(frames) do
            if f.events and f.events.CHAT_MSG_MONEY and f.scripts.OnUpdate then f.scripts.OnUpdate(f,2) end
        end
        x=.43
    end
    sequence=sequence+1
    dispatch("CHAT_MSG_MONEY","","","","","","",0,0,"",0,sequence)
    wallet=wallet+copper
    dispatch("PLAYER_MONEY")
    advance(duration)
    return assert(s.stop())
end
local function rate(area)
    return s.personalRate(TuFarmeoForeverDB.sessions,id,"test-character",50,"PRIEST",area)
end
local a=capture(3,450,20000)
local total,count,seconds=rate(3)
assert(a.areaIndex==3 and a.sectorVerified and a.groupChecked and not total and count==1 and seconds==450)
assert(capture(3,450,1000000,"group").nonSolo)
assert(capture(3,450,1000000,"unknown").unverifiedGroup)
assert(not capture(3,450,1000000,"other camp").sectorVerified)
assert(capture(nil,450,1000000).areaIndex==nil)
assert(capture(3,299,1000000).seconds==299)
local b=capture(3,450,10000)
total,count,seconds=rate(3)
assert(total==12 and count==2 and seconds==900 and b.coinsCopper==10000)
local none,zero=rate(1)
assert(not none and zero==0)
local whole,one=rate(nil)
assert(not whole and one==1, "route-wide receipt stays separate")
SlashCmdList.TUFARMEOFOREVER("top badlands")
top.scripts.OnUpdate(top,.4)
assert(rowFor(3).entry.personal and rowFor(3).entry.total==12 and not rowFor(1).entry.total)
SlashCmdList.TUFARMEOFOREVER("top")
local ranked=addon.navigation.rank(addon.catalog.load(addon.spots,TuFarmeoForeverLocalCatalog,error),
    TuFarmeoForeverCombatLevels,50,50,"PRIEST",addon.market.estimate,nil,nil,
    function(spot,_,_,area) if spot.id==id then return rate(area) end end)
assert(ranked[1].spot.id==id and ranked[1].areaIndex==3 and ranked[1].personal, "verified Badlands is allowed to win")
assert(a.direct==2 and a.auction==0 and a.coinsCopper==20000 and #TuFarmeoForeverDB.sessions[id]==7)
assert(#messages==0,table.concat(messages,"\n"))
io.write("OK: nivel 50, escaneo asíncrono, sectores/favoritos y ranking solo con medición válida\n")
