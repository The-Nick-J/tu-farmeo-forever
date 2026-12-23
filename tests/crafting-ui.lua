local addon = {L=function(s) return s end, english=true, lootNames={name=function(_, name) return name end}}
assert(loadfile("Crafting.lua"))("TuFarmeoForever", addon)
addon.market = {
    sessionQuote=function(item)
        return {auctionStatus="current", auctionUnitCopper=100, vendorUnitCopper=5, tradeable=true}
    end,
    netAuctionCopper=function(n) return n-math.ceil(n/20) end,
}
local labels, buttons, frame = {}, {}, {}
function frame:SetFrameStrata() end
function frame:SetPoint() end
function frame:SetClampedToScreen() end
function frame:Hide() self.visible=false end
function frame:Show() self.visible=true end
local ui = {
    panel=function() return frame end,
    label=function(_, _, _, y)
        local label = {}
        function label:SetText(s) self.text=s end
        labels[y]=label
        return label
    end,
    button=function(_, title, _, _, _, fn) buttons[title]=fn end,
}
addon.crafting.setup(ui, function() return {[129]=1, complete=true} end)
addon.crafting.open()
assert(frame.visible and labels[-52].text == "Linen Bandage")
assert(labels[-76].text:find("Habilidad suficiente",1,true))
assert(labels[-265].text:find("The Alliance Needs Linen Bandages!",1,true))
buttons.Siguiente()
assert(labels[-52].text == "Heavy Linen Bandage")
assert(labels[-76].text:find("Habilidad insuficiente",1,true))
buttons.Siguiente()
assert(labels[-52].text == "First Aid Kit")
buttons.Anterior()
assert(labels[-52].text == "Heavy Linen Bandage")
addon.crafting.close()
assert(not frame.visible)
print("OK: crafting panel navigation, requirements and close")