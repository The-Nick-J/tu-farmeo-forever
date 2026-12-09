-- Render the real addon's frame declarations in a fake WoW API, exporting
-- positions/text to TSV. No game client. Auction prices and map sizes are fixtures.
-- texlua tools/preview-materials.lua silk 1024 768
local case, screenW, screenH = arg[1] or "silk", tonumber(arg[2]) or 1024, tonumber(arg[3]) or 768
local addon, nodes = {}, {}
local methods = {}
local function new(kind, name, parent, template)
    local x = setmetatable({kind=kind, name=name, parent=parent, template=template, scripts={}, shown=true},
        {__index=function(_, k)
            return methods[k] or (type(k)=="string" and k:match("^[A-Z]") and function() end or nil)
        end})
    nodes[#nodes+1] = x
    if name then _G[name]=x end
    return x
end
CreateFrame = new
UIParent = new("Root")
UIParent.w,UIParent.h = screenW,screenH
function methods:SetSize(w,h) self.w,self.h=w,h end
function methods:SetWidth(w) self.w=w end
function methods:SetHeight(h) self.h=h end
function methods:GetWidth() return self.w end
function methods:GetHeight() return self.h end
function methods:SetScale(s) self.scale=s end
function methods:SetPoint(point,a,b,c,d)
    if type(a)=="table" then self.anchor={point,a,b,c,d}
    else self.anchor={point,self.parent,point,a or 0,b or 0} end
end
function methods:SetText(v) self.text=v end
function methods:GetText() return self.text or "" end
function methods:SetColorTexture(...) self.color={...} end
function methods:SetBackdropColor(...) self.color={...} end
function methods:SetTextColor(...) self.color={...} end
function methods:SetTexture(t) self.tex=t end
function methods:SetJustifyH(h) self.justify=h end
function methods:SetMaxLines(m) self.lines=m end
function methods:SetScript(name,fn) self.scripts[name]=fn end
function methods:SetShown(show) self.shown=show end
function methods:IsShown() return self.shown end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:Enable() self.disabled=false end
function methods:Disable() self.disabled=true end
function methods:CreateTexture() return new("Texture",nil,self) end
function methods:CreateFontString(_,_,font) return new("Label",nil,self,font) end

for _, file in ipairs({"Spots.lua","LootNames.lua","EnemyNames.lua","Catalog.lua","Market.lua","Materials.lua","MaterialsUI.lua"}) do
    assert(loadfile(file))("TuFarmeoForever",addon)
end
for _, file in ipairs({"LocalCatalog.lua","ClassicReference.lua","OnlineDrops.lua","CombatLevels.lua","MaterialDrops.lua","MaterialNodes.lua","MaterialGatherEvidence.lua","MaterialGatherStacks.lua"}) do
    dofile("Data/"..file)
end
local prices={[4306]=2741,[2589]=417,[2592]=1490,[4338]=3911,[14047]=6243,[2770]=1780,[2771]=3278,[2772]=5240,[3858]=9600,[10620]=12340}
local age = case=="stale" and 4 or 0
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) return prices[id] end,GetAuctionAgeByItemID=function() return age end}}}
local spots = addon.catalog.load(addon.spots,TuFarmeoForeverLocalCatalog,error)
addon.materials.addGatheringZones(spots,TuFarmeoForeverMaterialNodeRows)
local function panel(parent,w,h,name)
    local o=new("Panel",name,parent);o:SetSize(w,h);return o
end
local function label(parent,font,x,y,w)
    local o=new("Label",nil,parent,font);o:SetWidth(w);o:SetPoint("TOPLEFT",x,y);return o
end
local function button(parent,t,w,x,y,callback)
    local o = new("Button",nil,parent,"UIPanelButtonTemplate")
    o:SetSize(w,24);o:SetPoint("BOTTOMLEFT",x,y);o:SetText(t);o:SetScript("OnClick",callback);return o
end
local show=addon.materialsUI.setup(spots,{panel=panel,label=label,button=button,guard=function(_,fn) return fn end},{
    context=function()
        return {level=40,class="PRIEST",mobs=TuFarmeoForeverOnlineDrops,classic=TuFarmeoForeverClassicDrops,
            levels=TuFarmeoForeverCombatLevels,observed=TuFarmeoForeverMaterialDrops,
            nodeRows=TuFarmeoForeverMaterialNodeRows,gatherEvidence=TuFarmeoForeverGatherEvidence,
            measuredStacks=TuFarmeoForeverGatherStacks,
            dimensions=function() return 4300,3050 end,skillRank=function() return case=="blocked" and 1 or 175 end}
    end,map=function() end,measure=function() return true end,
})
show(case=="empty" and "sin coincidencias" or (case=="nodes" or case=="blocked") and "mena de hierro" or nil)
if case=="nodes" or case=="blocked" then
    for _,node in ipairs(nodes) do if node.text=="A pie" then node.scripts.OnClick(node); break end end
end
if case=="plan" or case=="bags" or case=="nodes" or case=="stale" then
    local qty=assert(TuFarmeoForeverMaterialsQuantity)
    qty:SetText(case=="nodes" and "30" or "40")
    qty.scripts.OnTextChanged(qty)
end
if case=="bags" then
    C_Item={GetItemCount=function(id) return id==4306 and 11 end}
    for _, node in ipairs(nodes) do if node.text=="Contar bolsas" then node.scripts.OnClick(node); break end end
end
local anchor={TOPLEFT={0,0},TOPRIGHT={1,0},BOTTOMLEFT={0,1},BOTTOMRIGHT={1,1},CENTER={.5,.5},
    LEFT={0,.5},RIGHT={1,.5},TOP={.5,0},BOTTOM={.5,1}}
local function rect(o)
    if not o.parent then return 0,0,o.w,o.h,1 end
    local a=o.anchor
    if not a then return 0,0,0,0,1 end
    local px,py,pw,ph,ownerScale=rect(a[2] or o.parent)
    local pid, oid=anchor[a[3]], anchor[a[1]]
    local s=(o.scale or 1)*ownerScale
    local w,h=(o.w or 1)*s,(o.h or 1)*s
    return px+pw*pid[1]+a[4]*s-w*oid[1],py+ph*pid[2]-a[5]*s-h*oid[2],w,h,s
end
local function visible(o) return o.shown and (not o.parent or visible(o.parent)) end
for _, o in ipairs(nodes) do
    if o.kind~="Root" and o.parent and visible(o) then
        local x,y,w,h,s=rect(o)
        local c=o.color or {}
        local labelText=(o.text or ""):gsub("[\t\r\n]"," ")
        local packed=table.concat(c,",")
        print(("%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.3f\t%s\t%s\t%s\t%s\t%s\t%s"):format(
            o.kind,x,y,w,h,s,o.template or "",packed,tostring(o.tex or ""),labelText,o.justify or "",o.disabled and "disabled" or ""))
    end
end
