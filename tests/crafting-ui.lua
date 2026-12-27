local addon = {L=function(s) return s end, english=true, lootNames={name=function(_, name) return name end}}
assert(loadfile("Crafting.lua"))("TuFarmeoForever", addon)
local output, pending, polls = 100, nil, 0
addon.market = {
    revision=0,
    sessionQuote=function(item)
        return {auctionStatus="current", auctionUnitCopper=item.id == 1251 and output or 100, vendorUnitCopper=5, tradeable=true}
    end,
    poll=function()
        polls = polls + 1
        if pending then output, pending = pending, nil; addon.market.revision = addon.market.revision + 1 end
    end,
    netAuctionCopper=function(n) return n-math.ceil(n/20) end,
}
UIParent = {GetWidth=function() return 1920 end, GetHeight=function() return 1080 end}
CreateFrame = function() return {SetPoint=function() end, SetScript=function() end} end
local labels, buttons, frame = {}, {}, {}
function frame:SetFrameStrata() end
function frame:SetPoint() end
function frame:SetScale() end
function frame:SetClampedToScreen() end
function frame:SetScript(key, fn) self[key]=fn end
function frame:CreateTexture()
    return { SetPoint=function() end, SetSize=function() end, SetColorTexture=function() end }
end
function frame:Hide() self.visible=false; if self.OnHide then self:OnHide() end end
function frame:Show() self.visible=true end
local ui = {
    panel=function() return frame end,
    label=function(_, _, _, y)
        local label = {}
        function label:SetText(s) self.text=s end
        function label:SetTextColor() end
        labels[y]=label
        return label
    end,
    button=function(_, title, _, _, _, fn) buttons[title]=fn; return {SetShown=function() end} end,
}
addon.crafting.setup(ui, function() return {[129]=1, complete=true} end)
addon.crafting.open()
assert(frame.visible and labels[-52].text == "Linen Bandage")
assert(labels[-76].text:find("Habilidad suficiente",1,true))
assert(labels[-265].text:find("The Alliance Needs Linen Bandages!",1,true))
assert(labels[-339].text:find("Mismo valor",1,true))
pending=200
frame:OnUpdate(.4)
assert(polls==0 and labels[-339].text:find("Mismo valor",1,true))
frame:OnUpdate(.7)
assert(polls==1 and labels[-339].text:find("Fabricar deja 95",1,true))
pending=80
frame:OnUpdate(1)
assert(labels[-339].text:find("Vender los ingredientes deja 19",1,true))
buttons.Siguiente()
assert(labels[-52].text == "Heavy Linen Bandage")
assert(labels[-76].text:find("Habilidad insuficiente",1,true))
buttons.Siguiente()
assert(labels[-52].text == "First Aid Kit")
buttons.Anterior()
assert(labels[-52].text == "Heavy Linen Bandage")
local returned = false
assert(not addon.crafting.open(4306, function() error("not a recipe ingredient") end))
assert(addon.crafting.open(2589, function() returned = true end))
assert(labels[-417].text:find("Receta 1 de 2",1,true))
buttons.Siguiente()
assert(labels[-52].text == "Heavy Linen Bandage")
buttons.Siguiente()
assert(labels[-52].text == "Linen Bandage")
buttons["Volver a Materiales"]()
assert(returned and not frame.visible)
addon.crafting.open()
assert(labels[-417].text == "Receta 1 de 7")
addon.crafting.close()
assert(not frame.visible)
print("OK: crafting panel navigation, requirements and close")