-- Load and boot exactly the files in the distribution, with no fixture replacing Data.
-- When run outside the checkout (e.g. an unpacked ZIP), pass the absolute fixture path.
local addon = {}
local frames, messages = dofile(arg[1] or "tests/support/fake-ui.lua")
local unique, count, metadata = {}, 0, {}
for line in io.lines("TuFarmeoForever.toc") do
    local field, value = line:match("^## ([%w-]+):%s*(.-)%s*$")
    if field then metadata[field] = value end
    local file = line:match("^%s*([^#%s]%S*)%s*$")
    if file then
        assert(file:match("^[%w_/]+%.lua$") and not unique[file], file)
        unique[file], count = true, count + 1
        assert(loadfile(file))("TuFarmeoForever", addon)
    end
end
assert(count >= 20 and unique["Core.lua"] and unique["Data/MaterialDrops.lua"])
assert(TuFarmeoForeverMaterialDrops["arathi-witherbark"].sample > 100)
assert(#TuFarmeoForeverMaterialNodeRows > 100 and #TuFarmeoForeverLocalCatalog > 40)
function GetServerTime() return 100000 end
function GetLocale() return "esMX" end
local icon
C_Item = {GetItemIconByID = function(id) if id == 4306 then return icon end end}
UISpecialFrames, TuFarmeoForeverDB = {}, {selected="needles-harpias"}
C_Map = {GetBestMapForUnit=function() return 1441 end}
local function dispatch(event, ...)
    local n = #frames
    for i=1,n do
        local frame=frames[i]
        if frame.events and frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
end
local function textUnder(frame, text)
    if frame:IsVisible() then
        if frame.kind=="FontString" and type(frame.text)=="string" and frame.text:find(text,1,true) then return true end
        for _, obj in ipairs(frame.children) do if textUnder(obj,text) then return true end end
    end
    return false
end
local function textureUnder(frame, texture)
    if frame:IsVisible() then
        if frame.kind=="Texture" and frame.texture==texture then return true end
        for _, obj in ipairs(frame.children) do if textureUnder(obj,texture) then return true end end
    end
    return false
end
dispatch("ADDON_LOADED","TuFarmeoForever")
dispatch("PLAYER_LOGIN")
assert(SlashCmdList.TUFARMEOFOREVER, messages[1])
C_AddOns = {GetAddOnMetadata = function(addonName, key)
    assert(addonName == "TuFarmeoForever")
    return metadata[key]
end}
function GetBuildInfo() return "1.60.1", "123456" end
assert(#messages == 0, table.concat(messages,"\n"))
SlashCmdList.TUFARMEOFOREVER("diagnostico")
local expectedBuild = metadata["X-Git-Commit"] and metadata["X-Git-Commit"]:sub(1,12) or "sin sello Git"
assert(table.concat(messages, "\n"):find("addon: " .. metadata.Version .. " (" .. expectedBuild .. ") · cliente: 123456",1,true))
for i = #messages, 1, -1 do messages[i] = nil end
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
local ui = assert(TuFarmeoForeverMaterials)
assert(textUnder(ui,"Paño de seda") and textUnder(ui,"Sin Auctionator"))
assert(textUnder(ui,"Ruta ·") and textUnder(ui,"u/baja · sin oro/h medido"))
assert(textureUnder(ui,"Interface\\Icons\\INV_Fabric_Silk_01"))
local function press(parent, caption)
    for _, f in ipairs(parent.children) do
        if f.kind=="Button" and f:IsVisible() and f:GetText()==caption then
            assert(f.scripts.OnClick)(f)
            return
        end
    end
    error("missing button: "..caption)
end
-- Use the actual Top entry point and simulate travel during an open search.
local originalMap, originalLevelForZone = C_Map.GetBestMapForUnit, UnitLevel
local activeMap = 1418
C_Map.GetBestMapForUnit = function() return activeMap end
UnitLevel = function() return 50 end
SlashCmdList.TUFARMEOFOREVER("top badlands")
local top = assert(TuFarmeoForeverTop)
assert(textUnder(top,"sectores"))
local normalRank, rankCalls = addon.navigation.rank, 0
addon.navigation.rank = function(...) rankCalls=rankCalls+1; return normalRank(...) end
press(top,"Mi zona")
assert(textUnder(top,"Zona actual:") and textUnder(top,"sectores"))
assert(rankCalls==0 and TuFarmeoForeverTopSearch:GetText()=="badlands")
activeMap=1441
top.scripts.OnUpdate(top,1)
assert(not textUnder(top,"sectores") and textUnder(top,"No hay rutas de esta zona"))
activeMap=nil
top.scripts.OnUpdate(top,1)
assert(textUnder(top,"Zona actual sin confirmar") and not textUnder(top,"sectores"))
press(top,"Todas las zonas")
assert(textUnder(top,"sectores") and TuFarmeoForeverTopSearch:GetText()=="badlands")
addon.navigation.rank = normalRank
UnitLevel, C_Map.GetBestMapForUnit = originalLevelForZone, originalMap
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
local resolve = addon.materialsUI.resolveMaterial
assert(resolve(" PAÑO de seda ")[1]==4306 and resolve("silk cloth")[1]==4306 and resolve("4306")[1]==4306)
assert(resolve("Cuero mediano")[1]==2319 and not resolve("Paño") and not resolve("0"))
local catalog = addon.materials.catalog
table.insert(catalog,{90001,"Otro material","Other","Tela","Paño de seda"})
assert(not resolve("paño de seda") and resolve("4306")[1]==4306)
table.remove(catalog)
SlashCmdList.TUFARMEOFOREVER("top Silk Cloth")
local bridge = assert(TuFarmeoForeverTopMaterial)
assert(textUnder(bridge,"Paño de seda") and textureUnder(bridge,"Interface\\Icons\\INV_Fabric_Silk_01"))
press(bridge,"Abrir en Materiales")
assert(textUnder(ui,"Paño de seda") and textUnder(ui,"Sin Auctionator"))
press(ui,"Volver a Top")
assert(TuFarmeoForeverTopSearch:GetText()=="Silk Cloth" and bridge:IsVisible())
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
local price, age, registerCount, callback = 1234, 0, 0
local blocked = {}
function issecretvalue(value) return value == blocked end
Auctionator={API={v1={
    RegisterForDBUpdate=function(name, fn) assert(name=="TuFarmeoForever"); registerCount=registerCount+1; callback=fn end,
    GetAuctionPriceByItemID=function(_,id) if id==4306 then return price end end,
    GetAuctionAgeByItemID=function(_,id) assert(id==4306); return age end,
}}}
dispatch("ADDON_LOADED","Auctionator")
dispatch("AUCTION_HOUSE_SHOW")
assert(registerCount==1 and type(callback)=="function")
local function tick(delta) ui.scripts.OnUpdate(ui,delta) end
tick(.5)
local expectedCoins = "0 |TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t  12 |TInterface\\MoneyFrame\\UI-SilverIcon:12:12|t  34 |TInterface\\MoneyFrame\\UI-CopperIcon:12:12|t"
assert(addon.money(1234, 12, false) == expectedCoins)
assert(textUnder(ui,expectedCoins) and not textUnder(ui,"oro/h neto"))
age=5; callback(); tick(.5)
SlashCmdList.TUFARMEOFOREVER("top 4306")
press(bridge,"Abrir en Materiales")
assert(textUnder(ui,"antiguo") and textUnder(ui,"sin oro/h medido"))
age=0; callback(); tick(.5)

local input = assert(TuFarmeoForeverMaterialsQuantity)
local quantityChanged = assert(input.scripts.OnTextChanged)
input:SetText("20")
quantityChanged(input)
assert(textUnder(ui,"Compra al escaneo: " .. addon.money(24680, 12, false)) and not textUnder(ui,"Meta: ~"))
assert(TuFarmeoForeverDB.goalItemCount == nil, "the material planner must not change the HUD goal")
SlashCmdList.TUFARMEOFOREVER("materiales 2589")
assert(input:GetText() == "")
input:SetText("12")
quantityChanged(input)
press(ui,"Ver recetas (2)")
local craftingPanel = assert(TuFarmeoForeverCrafting)
assert(not ui:IsVisible() and craftingPanel:IsVisible())
assert(textUnder(craftingPanel,"Venda de lino") and textUnder(craftingPanel,"Receta 1 de 2"))
press(craftingPanel,"Siguiente")
assert(textUnder(craftingPanel,"Venda de lino gruesa"))
press(craftingPanel,"Volver a Materiales")
assert(ui:IsVisible() and not craftingPanel:IsVisible())
assert(textUnder(ui,"Paño de lino") and input:GetText()=="12")
assert(TuFarmeoForeverDB.goalItemCount == nil)
input:SetText("")
quantityChanged(input)
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
assert(input:GetText() == "20")
price, icon = 4321, 12345
callback()
tick(.5)
assert(textUnder(ui,addon.money(4321, 12, false)) and textureUnder(ui,12345))
local getIcon = C_Item.GetItemIconByID
C_Item.GetItemIconByID = function() error("icon not available yet") end
callback()
tick(.5)
assert(textUnder(ui,addon.money(4321, 12, false)) and textureUnder(ui,"Interface\\Icons\\INV_Fabric_Silk_01"))
C_Item.GetItemIconByID = function() return {} end
callback()
tick(.5)
assert(textureUnder(ui,"Interface\\Icons\\INV_Fabric_Silk_01"))
C_Item.GetItemIconByID = getIcon
callback()
tick(.5)
assert(textureUnder(ui,12345))
assert(textUnder(ui,"Compra al escaneo: " .. addon.money(86420, 12, false)))
age = 6 -- Another fork missed the callback; refresh cheaply without reranking.
local rank = addon.materials.rank
addon.materials.rank = function() error("market polling must not rerank") end
tick(5)
addon.materials.rank = rank
assert(textUnder(ui,"(antiguo)") and not textUnder(ui,"oro/h neto"))
assert(textUnder(ui,"Compra: sin cotización vigente") and not textUnder(ui,"Meta: ~"))
input:SetText("")
quantityChanged(input)
assert(not textUnder(ui, "Meta: ~"))
SlashCmdList.TUFARMEOFOREVER("materiales zz-inexistente")
assert(not input:IsShown())
for _, invalid in ipairs({blocked, math.huge, -20, 1.5, 1e20, 0/0, "600"}) do
    price = invalid
    assert(addon.market.materialQuote(4306).status=="missing")
end
price, age = 500, blocked
assert(addon.market.materialQuote(4306).status=="unknownAge")
assert(#messages==0, table.concat(messages,"\n"))
io.write("OK: instalación desde TOC completo, datos reales, seda, íconos, Auctionator tardío y refresco\n")

-- Input and cache: keyboard focus and repeated edits don't rerank a held
-- selection or reread unchanged AH entries; skill changes invalidate it.
local originalRank = addon.materials.rank
local rankCalls, scanReads, skill = 0, 0, 125
addon.materials.rank = function(...) rankCalls=rankCalls+1; return originalRank(...) end
C_SkillInfo = {GetSkillLineInfoByID=function(id)
    if id==186 then return {rank=skill} end
end}
C_Map.GetMapWorldSize=function() return 3800,2500 end
Auctionator.API.v1.GetAuctionPriceByItemID=function(_,id)
    scanReads=scanReads+1
    return 5441
end
Auctionator.API.v1.GetAuctionAgeByItemID=function() return 0 end
SlashCmdList.TUFARMEOFOREVER("materiales 2772")
assert(rankCalls==1 and textUnder(ui,"Minería 125"))
local search=assert(TuFarmeoForeverMaterialsSearch)
local previousScanReads=scanReads
search:SetFocus()
search.scripts.OnTabPressed(search)
assert(not search.focused and input.focused)
input.scripts.OnTabPressed(input)
assert(search.focused and not input.focused)
search:SetText("mena de hierro")
search:SetText("mena de hier")
assert(rankCalls==1 and scanReads==previousScanReads)
local function control(caption)
    for _, f in ipairs(ui.children) do
        if f.kind=="Button" and f.text==caption then return f end
    end
end
local walk=assert(control("A pie"))
walk.scripts.OnClick(walk)
assert(rankCalls==2 and textUnder(ui,"25–50 %") and scanReads==previousScanReads)
skill=1
tick(5)
assert(rankCalls==3 and textUnder(ui,"Minería 1") and textUnder(ui,"Habilidad insuficiente"))
assert(not textUnder(ui,"25–50 %"))
search.scripts.OnEnterPressed(search)
assert(input.focused)
ui:Hide()
assert(not input.focused and not search.focused)
io.write("OK: controles de nodos, Tab/Enter, foco, caché y cambio de habilidad\n")

-- Count only the selected item in bags. Updates touch no rankings nor
-- auction calls, and an unreadable count must not silently become zero.
local held, queries = 5, 0
C_Item.GetItemCount=function(item, bank, charges, reagents, account)
    assert(item==4306 and bank==false and charges==false and reagents==false and account==false)
    queries=queries+1
    return held
end
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
input:SetText("20")
assert(textUnder(ui,"Compra al escaneo: " .. addon.money(108820, 12, false)) and queries==0)
local bags=assert(control("Contar bolsas"))
local beforeRank,beforeScan=rankCalls,scanReads
bags.scripts.OnClick(bags)
assert(textUnder(ui,"Llevas 5") and textUnder(ui,"Faltan 15 · compra " .. addon.money(81615, 12, false)))
held=30; dispatch("BAG_UPDATE_DELAYED")
assert(textUnder(ui,"Meta cubierta") and not textUnder(ui,"Meta: ~"))
held=blocked; dispatch("BAG_UPDATE_DELAYED")
assert(textUnder(ui,"No pude leer tus bolsas") and textUnder(ui,addon.money(108820, 12, false)))
assert(queries==3 and rankCalls==beforeRank and scanReads==beforeScan)
bags.scripts.OnClick(bags)
assert(not textUnder(ui,"No pude leer tus bolsas") and textUnder(ui,"Compra al escaneo"))
io.write("OK: cantidades de bolsas optativas y actualización sin nuevos cálculos de ranking\n")

-- Read-only shareable diagnosis. It reports statuses rather than prices,
-- unit GUIDs, realm names, bag contents, or player position.
local function diagnose(command)
    local start = #messages
    SlashCmdList.TUFARMEOFOREVER(command)
    local harvested = {}
    for i=start+1,#messages do harvested[#harvested+1] = messages[i] end
    return table.concat(harvested,"\n")
end
local info=diagnose("materiales diagnóstico silky")
assert(info:find("2026-12-08 (0ff0c81)",1,true) and info:find("usa el nombre exacto",1,true))
assert(not info:find("test-character",1,true) and not info:find("5441",1,true))
assert(diagnose("materiales diagnostico Silk Cloth"):find("Paño de seda · AH vigente",1,true))
assert(diagnose("materiales diagnóstico 2772"):find("Minería confirmada",1,true))
local readLevel, readMap = UnitLevel, C_Map.GetBestMapForUnit
UnitLevel = function() return blocked end
C_Map.GetBestMapForUnit = function() error("mock map during load") end
Auctionator = {API={v1=blocked}}
info=diagnose("materiales diagnostico 4306")
assert(info:find("nivel sin confirmar",1,true) and info:find("mapa sin zona confirmada",1,true))
assert(info:find("AH API no disponible",1,true) and not info:find("mock map during load",1,true))
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
assert(textUnder(ui,"Nivel sin confirmar") and not textUnder(ui,"#1 ·"))
UnitLevel, C_Map.GetBestMapForUnit = readLevel, readMap
io.write("OK: diagnóstico útil sin valores privados, mapa durante carga, nivel/API restringidos\n")

-- Every shipped material opens at the minimum, middle, and maximum tested
-- character level without depending on an AH scan, profession or world size.
local beforeMessages, iterations = #messages, 0
local originalLevel = UnitLevel
Auctionator = nil
C_SkillInfo = nil
C_Map.GetMapWorldSize = nil
for _, level in ipairs({1, 30, 60}) do
    UnitLevel = function() return level end
    for _, item in ipairs(addon.materials.catalog) do
        SlashCmdList.TUFARMEOFOREVER("materiales " .. item[1])
        assert(ui:IsShown() and textUnder(ui,item[2]), item[2])
        local cards = 0
        for _, f in ipairs(ui.children) do
            if f:IsVisible() and type(f.route)=="table" then
                cards = cards+1
                assert(f.route.itemID==item[1], item[2])
            end
        end
        assert(cards<=3 and textUnder(ui,"Sin Auctionator") and not textUnder(ui,"oro/h neto"), item[2])
        iterations = iterations+1
    end
end
UnitLevel = originalLevel
assert(#messages == beforeMessages, messages[#messages])
assert(iterations==3 * #addon.materials.catalog and #addon.materials.catalog >= 28)
io.write(("OK: %d pantallas reales de Materiales en escenarios sin AH o profesión\n"):format(iterations))
