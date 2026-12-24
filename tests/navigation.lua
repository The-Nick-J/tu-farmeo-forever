local addon = {}
local frames, messages, advanceClock = dofile("tests/support/fake-ui.lua")
local widget = CreateFrame
Minimap = widget("Frame","Minimap",UIParent)
UISpecialFrames = {}
local function rect(l, t, r, b) return {{l, t}, {r, t}, {r, b}, {l, b}} end
local function spot(id, map, outlines)
    return {id = id, name = id, map = map, zone = "Zona " .. map, target = "Prueba", loot = "", outlines = outlines}
end
local spots = {
    spot("Sectores", 20, {rect(.2, .3, .3, .4), rect(.7, .5, .8, .6)}),
    spot("Otra ruta", 20, {rect(.4, .35, .5, .45)}),
    spot("Sin contorno", 30),
    spot("Entrada", 40),
}
spots[4].entranceNames = {"entrada"}
C_EncounterJournal = {GetDungeonEntrancesForMap = function(mapID)
    assert(mapID == 40)
    return {{name = "Entrada", position = {GetXY = function() return .78, .24 end}}}
end}
TuFarmeoForeverDB = {selected = "Otra ruta", hideMapSpots = true}
for line in io.lines("TuFarmeoForever.toc") do
    local file = line:match("^([%w]+%.lua)")
    if file then
        assert(loadfile(file))("TuFarmeoForever", addon)
        if file == "Spots.lua" then addon.spots = spots end
    end
end
local init = frames[#frames]
TuFarmeoForeverOnlineDrops = TuFarmeoForeverOnlineDrops or {}
TuFarmeoForeverOnlineDrops["Otra ruta"] = {npcs={90001}}
TuFarmeoForeverOnlineDrops["Sectores"] = {npcs={90002}}
local plates = {nameplate1=widget("Frame",nil,UIParent), nameplate2=widget("Frame",nil,UIParent)}
for _, plate in pairs(plates) do plate.TuFarmeoForeverTargetCoin = false end
local npcs = {nameplate1=90001,nameplate2=90002}
C_NamePlate = {GetNamePlateForUnit=function(unit) return plates[unit] end}
local readGUID = UnitGUID
function UnitGUID(unit)
    if npcs[unit] then return ("Creature-0-1-2-3-%d-00"):format(npcs[unit]) end
    return readGUID(unit)
end
function strsplit(_, guid) return guid:match("^([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)%-([^-]+)") end
local function npcCoin(unit) return assert(plates[unit].TuFarmeoForeverTargetCoin):IsShown() end
init.scripts.OnEvent(init, "ADDON_LOADED", "TuFarmeoForever")

local function tick(elapsed)
    elapsed = elapsed or .06
    advanceClock(elapsed)
    local count = #frames
    for i = 1, count do
        local frame = frames[i]
        if frame:IsVisible() and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
    end
end

local function child(parent, kind, text)
    for _, frame in ipairs(parent.children) do
        if frame.kind == kind and (not text or frame:GetText() == text) then return frame end
    end
end

local function topRow(id)
    SlashCmdList.TUFARMEOFOREVER("top")
    for _, frame in ipairs(TuFarmeoForeverTop.children) do
        if frame.kind == "Button" and type(frame.entry) == "table" and frame.entry.spot.id == id then
            assert(frame.clicks[1] == "LeftButtonUp" and frame.clicks[2] == "RightButtonUp")
            return frame
        end
    end
    error("Missing row " .. id)
end

local function click(button, mouseButton)
    button.scripts.OnClick(button, mouseButton or "LeftButton")
end

local function closeTo(actual, expected)
    assert(math.abs(actual - expected) < 1e-6, tostring(actual) .. " != " .. tostring(expected))
end

local map, canvas, view, targetMap, opens, loads, mapChanges = nil, nil, nil, nil, 0, 0, 0
local hasCanvas = false
OpenWorldMap = function()
    opens = opens + 1
    if map then map:Show() end
end
C_AddOns = {LoadAddOn = function(name)
    assert(name == "Blizzard_WorldMap")
    loads = loads + 1
end}

local function createMap()
    map = widget("Frame", "WorldMapFrame")
    canvas, view = widget("Frame", nil, map), widget("Frame", nil, map)
    map.ScrollContainer = view
    map.mapID = 10
    function map:GetCanvas() return hasCanvas and canvas or nil end
    function map:GetMapID() return self.mapID end
    function map:SetMapID(id)
        targetMap = id
        mapChanges = mapChanges + 1
    end
    function map:GetScaleForMinZoom() return 1 end
    function map:GetScaleForMaxZoom() return 4 end
    function map:InstantPanAndZoom(scale, x, y, exact)
        assert(exact)
        view.scale, view.scrollX, view.scrollY = scale, x, y
        self.pan = {scale, x, y}
    end
    map:Hide()
end

local function banner(text)
    for _, frame in ipairs(map.children) do
        if frame.kind == "Frame" and child(frame, "FontString", text) then return frame end
    end
end

local function visibleMarkers()
    local result = {}
    for _, marker in ipairs(canvas.children[1].children) do
        if marker.kind == "Button" and marker:IsVisible() then result[#result + 1] = marker end
    end
    return result
end

-- Clicking Top opens a late-loading map and retains the current session route.
click(topRow("Sectores"))
assert(not TuFarmeoForeverTop:IsShown() and TuFarmeoForeverDB.selected == "Otra ruta")
assert(loads == 1 and opens == 1 and not WorldMapFrame)
tick()
createMap()
tick()
assert(opens == 2 and map:IsShown() and not targetMap)
tick()
assert(not targetMap)
hasCanvas = true
tick()
assert(targetMap == 20 and mapChanges == 1 and type(map.pan) ~= "table")
map.mapID = targetMap
tick()
assert(map.pan == nil, "base map must settle before centering")
tick()
closeTo(map.pan[1], 4 / 3)
closeTo(map.pan[2], .5)
closeTo(map.pan[3], .45)
assert(banner("Farmeo en el mapa · Sectores"):IsVisible())
local markers = visibleMarkers()
assert(#markers == 2)
closeTo(markers[1].point[4], 200)
closeTo(markers[2].point[4], 600)
closeTo(markers[1].width * view.scale, 24)
for _, art in ipairs(canvas.children[1].children) do
    if art.kind == "Frame" and art:IsVisible() then
        local color = child(art, "Line").color
        assert(color[1] == 1 and color[2] == .92)
    end
end
assert(TuFarmeoForeverDB.hideMapSpots)
click(topRow("Sectores"))
tick(); tick()
assert(banner("Farmeo en el mapa · Sectores"):IsVisible() and opens == 2 and mapChanges == 1)

-- Changing the base-map zone never carries marks to that zone or automatically jumps back.
map.mapID = 10
tick(); tick()
assert(#visibleMarkers() == 0 and not banner("Farmeo en el mapa · Sectores"):IsVisible() and mapChanges == 1)
map.mapID = 20
tick(); tick()
assert(#visibleMarkers() == 2)
map:Hide()
click(topRow("Sectores"))
tick(); tick()
assert(#visibleMarkers() == 2 and banner("Farmeo en el mapa · Sectores"):IsVisible())
map:Hide()
map:Show()
tick()
assert(#visibleMarkers() == 0 and not banner("Farmeo en el mapa · Sectores"):IsVisible())

-- Right-click continues opening the existing details and the HUD's map button keeps the active session.
click(topRow("Otra ruta"), "RightButton")
local hud
for _, frame in ipairs(UIParent.children) do
    if child(frame, "Button", "Mapa") then hud = frame; break end
end
assert(hud and hud:IsShown() and TuFarmeoForeverDB.selected == "Otra ruta")
local start = assert(child(hud, "Button", "Iniciar"))
click(start)
assert(start:GetText() == "Detener")
click(child(hud, "Button", "Mapa"))
tick(); tick()
assert(start:GetText() == "Detener" and hud:IsShown() and TuFarmeoForeverDB.selected == "Otra ruta")
assert(#visibleMarkers() == 1 and banner("Farmeo en el mapa · Otra ruta"):IsVisible())

click(topRow("Sectores"))
tick(); tick()
assert(banner("Farmeo en el mapa · Sectores"):IsVisible())
assert(start:GetText() == "Detener" and TuFarmeoForeverDB.selected == "Otra ruta")
assert(npcCoin("nameplate1") and not npcCoin("nameplate2"), "preview never retargets in-world coins")
local previewBanner = assert(banner("Farmeo en el mapa · Sectores"))
assert(child(previewBanner, "FontString", "Solo vista previa · Otra ruta"))
addon.session.setManualPause(true)
local previousGoal = TuFarmeoForeverDB.goalItemID
click(assert(child(previewBanner, "Button", "Volver al HUD")))
local _, _, paused = addon.session.live()
assert(not map:IsShown() and hud:IsShown() and paused and TuFarmeoForeverDB.selected == "Otra ruta"
    and TuFarmeoForeverDB.goalItemID == previousGoal)
addon.session.setManualPause(false)
click(topRow("Sectores"))
tick(); tick()

click(topRow("Sectores"), "RightButton")
assert(TuFarmeoForeverDB.selected == "Otra ruta")
assert(messages[#messages]:find("Detén la sesión antes de cambiar", 1, true))

-- A route without geometry opens the zone and shows a fallback rather than placing a pin.
click(topRow("Sin contorno"))
tick()
assert(targetMap == 30)
map.mapID = targetMap
tick(); tick()
assert(banner("Solo zona · sin punto confirmado"):IsVisible() and #visibleMarkers() == 0)
closeTo(map.pan[1], 1)
closeTo(map.pan[2], .5)
closeTo(map.pan[3], .5)

-- An entrance from the catalogue keeps its actual location when reached from the HUD.
click(start)
click(child(hud, "Button", "Mapa"))
tick()
assert(targetMap == 20 and not addon.session.running() and TuFarmeoForeverDB.selected == "Otra ruta")
map.mapID = targetMap
tick(); tick()
assert(TuFarmeoForeverDB.sessions["Otra ruta"])
TuFarmeoForeverDB.hideMapSpots = false
map.mapID, view.scale, view.scrollX, view.scrollY = 40, 1, .5, .5
tick()
click(assert(visibleMarkers()[1]))
assert(TuFarmeoForeverDB.selected == "Entrada")
click(child(hud, "Button", "Mapa"))
tick(); tick()
closeTo(map.pan[2], .78)
closeTo(map.pan[3], .24)
assert(#visibleMarkers() == 1 and banner("Farmeo en el mapa · Entrada"):IsVisible())
assert(#canvas.children[1].children >= 4)
assert(#messages == 1)

-- Model OpenMap's changing host map and use a zoom at which the ordinary renderer culls contours.
local rects = {[10] = {0, 0, 1}, [20] = {.25, .35, .2}, [30] = {.6, .6, .15}, [40] = {.8, .5, .1}}
local worldCalls, worldTarget = 0
OpenMapAPI = {
    IsStitched = function() return true end,
    WorldFromMap = function(id, x, y)
        local r = rects[id]
        if r then return r[1] + x * r[3], r[2] + y * r[3] end
    end,
    MapFromWorld = function(id, u, v)
        local r = rects[id]
        if r then return (u - r[1]) / r[3], (v - r[2]) / r[3] end
    end,
    ArtTopLevel = function() return 100 end,
    ShowWorld = function(u, v, zoom)
        worldCalls, worldTarget = worldCalls + 1, {u, v, zoom}
        return true
    end,
}
map.mapID, view.scale, view.scrollX, view.scrollY = 10, 2, .35, .44
local changes = mapChanges
click(topRow("Sectores"))
tick()
assert(worldCalls == 1 and mapChanges == changes)
closeTo(worldTarget[1], .35)
closeTo(worldTarget[2], .44)
closeTo(worldTarget[3], 20 / 3)
assert(banner("Farmeo en el mapa · Sectores"):IsVisible())
markers = visibleMarkers()
closeTo(markers[1].point[4], 240)
closeTo(markers[2].point[4], 320)
closeTo(markers[2].width * view.scale, 24)
local drawn = 0
for _, art in ipairs(canvas.children[1].children) do
    if art.kind == "Frame" and art:IsVisible() then drawn = drawn + 1 end
end
assert(drawn == 2)

map.mapID, view.scale, view.scrollX, view.scrollY = 20, 1, .5, .45
tick()
assert(worldCalls == 1 and banner("Farmeo en el mapa · Sectores"):IsVisible())
closeTo(visibleMarkers()[2].point[4], 600)
map.mapID, view.scale, view.scrollX, view.scrollY = 10, 10, .9, .9
tick()
assert(worldCalls == 1 and #visibleMarkers() == 0 and not banner("Farmeo en el mapa · Sectores"):IsVisible())

click(topRow("Sin contorno"))
tick()
assert(worldCalls == 2 and mapChanges == changes)
closeTo(worldTarget[1], .675)
closeTo(worldTarget[2], .675)
assert(not banner("Solo zona · sin punto confirmado"):IsVisible())
map.mapID, view.scale, view.scrollX, view.scrollY = 30, 1, .5, .5
tick()
assert(banner("Solo zona · sin punto confirmado"):IsVisible() and #visibleMarkers() == 0)

-- An unsupported stitched target falls back to the requested base zone.
rects[20] = nil
OpenMapAPI.ShowWorld = function() error("Unexpected glide") end
click(topRow("Sectores"))
tick()
assert(mapChanges == changes + 1 and targetMap == 20)
OpenMapAPI = nil
map.mapID = targetMap
tick()
assert(banner("Farmeo en el mapa · Sectores"):IsVisible())

local focused = banner("Farmeo en el mapa · Sectores")
assert(focused.point[1] == "BOTTOMLEFT")
click(assert(child(focused, "Button", "Abrir sesión")))
assert(not map:IsShown() and hud:IsShown() and TuFarmeoForeverDB.selected == "Sectores")
assert(not npcCoin("nameplate1") and npcCoin("nameplate2"), "explicit idle route selection retargets coins")
for _, frame in ipairs(frames) do
    if frame.events and frame.events.NAME_PLATE_UNIT_ADDED then
        frame.scripts.OnEvent(frame, "NAME_PLATE_UNIT_REMOVED", "nameplate2")
        assert(not npcCoin("nameplate2"))
        npcs.nameplate2 = 90100
        frame.scripts.OnEvent(frame, "NAME_PLATE_UNIT_ADDED", "nameplate2")
        assert(not npcCoin("nameplate2"), "recycled plate must not show previous NPC coin")
    end
end

-- A closed map stays closed and an unavailable canvas fails once.
click(topRow("Sin contorno"))
map:Hide()
tick()
assert(not map:IsShown() and mapChanges == changes + 1)
hasCanvas = false
click(topRow("Sectores"))
tick(1.2)
local before = #messages
tick(1)
tick(2.9)
assert(#messages == before + 1 and messages[#messages]:find("No se pudo centrar el mapa", 1, true))
for _, message in ipairs(messages) do
    assert(message:find("Detén la sesión antes de cambiar", 1, true)
        or message:find("No se pudo centrar el mapa", 1, true), message)
end
io.write("OK: Top, ficha, sesión, carga tardía, mapa base, OpenMap, sectores, entradas y rutas sin contorno\n")

-- The new player's entry point: use the Spanish (accent-insensitive) slash query.
local unitPrice = 1234
Auctionator = {API = {v1 = {
    GetAuctionPriceByItemID = function(_, id) if id==4306 then return unitPrice end end,
    GetAuctionAgeByItemID = function() return 0 end,
}}}
TuFarmeoForeverMaterialDrops = {
    ["Sin contorno"] = {source="Forever Drop Tables", materialStats=true, pace=100, sample=120, drops={{4306,.5,.4}}},
}
TuFarmeoForeverCombatLevels = {["Sin contorno"] = {min=20,max=30}}
local function findLabel(parent, fragment)
    for _, e in ipairs(parent.children) do
        if e.kind == "FontString" and type(e:GetText()) == "string" and e:GetText():find(fragment,1,true) then return e end
        local hit = findLabel(e,fragment)
        if hit then return hit end
    end
end
SlashCmdList.TUFARMEOFOREVER("materiales pano de seda")
local materialsPanel = assert(TuFarmeoForeverMaterials)
assert(materialsPanel:IsShown() and findLabel(materialsPanel, "escaneo de hoy"))
assert(findLabel(materialsPanel, addon.money(1234, 12, false)))
assert(findLabel(materialsPanel, "0.50 u/baja") and findLabel(materialsPanel, "40 % obs."))
unitPrice = 3000
addon.market.invalidate()
materialsPanel.scripts.OnUpdate(materialsPanel,.6)
assert(findLabel(materialsPanel, addon.money(3000, 12, false)) and not findLabel(materialsPanel, "oro/h neto"))
local matCard
for _, row in ipairs(materialsPanel.children) do
    if type(row.route)=="table" and row.route.spot.id=="Sin contorno" then matCard=row end
end
hasCanvas=true
click(assert(matCard))
tick()
assert(not materialsPanel:IsShown() and targetMap==30)
assert(TuFarmeoForeverDB.selected=="Sectores")
io.write("OK: consulta de material, recotización y mapa sin cambiar farmeo\n")

-- No matching queries clear the detail, and an outdated scan never yields AH gold/h.
SlashCmdList.TUFARMEOFOREVER("materiales sin_coincidencia")
assert(findLabel(materialsPanel, "Sin coincidencias."))
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
Auctionator.API.v1.GetAuctionAgeByItemID=function() return 4 end
addon.market.invalidate()
materialsPanel.scripts.OnUpdate(materialsPanel,.55)
assert(findLabel(materialsPanel,"(antiguo)") and findLabel(materialsPanel,"sin oro/h medido"))
assert(not findLabel(materialsPanel,"oro/h neto"))
io.write("OK: búsqueda vacía, ID numérico y precio antiguo sin valoración de AH\n")

-- A documented material hotspot previews a point, not an automatic player waypoint.
local hotspot = TuFarmeoForeverMaterialDrops["Sin contorno"]
hotspot.focus = {.64, .35, 20, 40}
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
local pointCard
for _, row in ipairs(materialsPanel.children) do
    if type(row.route)=="table" and row.route.spot.id=="Sin contorno" then pointCard=row end
end
assert(pointCard and pointCard.route.pointKind=="hotspot")
map.mapID = 30
click(pointCard)
tick(); tick()
assert(map:IsShown() and TuFarmeoForeverDB.selected=="Sectores")
closeTo(map.pan[2], .64)
closeTo(map.pan[3], .35)
local backdrop = assert(banner("Referencia de material · Sin contorno"))
assert(backdrop:IsVisible())
map:Hide()
assert(not backdrop:IsVisible())
io.write("OK: el punto documentado centra el mapa sin cambiar la sesión ni fijar un waypoint\n")

-- Recollection overlay uses the chosen path, which is carried through the
-- deferred zone/viewport navigation; color identifies only these decorations.
local oldRank = addon.materials.rank
local route = pointCard.route
local points = {{.64,.35},{.66,.36},{.68,.38},{.71,.41},{.73,.43}}
route.point.trace = points
addon.materials.rank = function() return {route}, {} end
local pathCaption = "Inicio orientativo · nodos documentados"
local function openTrace()
    SlashCmdList.TUFARMEOFOREVER("materiales 4306")
    for _, card in ipairs(materialsPanel.children) do
        if card.route==route then click(card); return end
    end
    error("Could not open route for trace test")
end
local function decorations()
    local dots, lines, pool = {}, {}, 0
    for _, node in ipairs(canvas.children[1].children) do
        if node.color and node.color[1] == .38 then
            pool = pool + 1
            if node:IsVisible() then
                if node.kind=="Line" then lines[#lines+1] = node else dots[#dots+1] = node end
            end
        end
    end
    return dots, lines, pool
end
map.mapID=30
openTrace(); tick(); tick()
local dots, links, pool = decorations()
assert(#dots==4 and #links==4 and pool==8)
closeTo(links[1].startPoint[3], .64 * canvas.width)
closeTo(links[1].endPoint[3], .66 * canvas.width)
closeTo(dots[4].point[5], -.43 * canvas.height)
closeTo(map.pan[2], (.64+.73)/2)
closeTo(map.pan[3], (.35+.43)/2)
assert(banner(pathCaption):IsVisible() and TuFarmeoForeverDB.selected=="Sectores")
map.mapID=nil; tick()
dots, links, pool = decorations()
assert(#dots==0 and #links==0 and not banner(pathCaption):IsVisible())
map.mapID=30; tick()
assert(#decorations()==4 and banner(pathCaption):IsVisible())
map.mapID=40; tick()
dots, links, pool = decorations()
assert(#dots==0 and #links==0 and pool==8 and not banner(pathCaption):IsVisible())
map.mapID=30; tick()
dots, links, pool = decorations()
assert(#dots==4 and #links==4 and pool==8)
map:Hide()
assert(#decorations()==0)
map:Show(); tick()
assert(#decorations()==0 and not banner(pathCaption):IsVisible())

-- Stitched projection uses the same geometry and does not grow the pool.
OpenMapAPI = {
    IsStitched = function() return true end,
    WorldFromMap = function(_,x,y) return .6+.15*x,.6+.15*y end,
    MapFromWorld = function(_,x,y) return x,y end,
    ShowWorld=function(x,y) map.mapID=10;view.scrollX,view.scrollY=x,y;return true end,
}
openTrace(); tick()
dots, links, pool = decorations()
assert(#dots==4 and #links==4 and pool==8)
closeTo(links[1].endPoint[3], (.6+.15*.66)*canvas.width)
local before = #messages
OpenMapAPI.MapFromWorld=function(_,u,v)
    if u>.6+.15*.645 then return nil,nil end
    return u,v
end
tick()
dots, links, pool = decorations()
assert(#dots==0 and #links==0 and pool==8 and #messages==before)

-- If the provider is unloaded mid-pan or throws, fall back and clear any
-- drawn trace instead of leaving the last good geometry on screen.
OpenMapAPI.MapFromWorld=function() error("projection unavailable") end
tick()
assert(#decorations()==0 and #messages==before)
OpenMapAPI.ShowWorld=function() error("pan unavailable") end
openTrace(); tick()
assert(targetMap==30 and #messages==before)
map.mapID=30; tick(); tick()
assert(#decorations()==4 and banner(pathCaption):IsVisible())
-- OpenMap can host the whole stitched view on the current zone's
-- canvas. Neighbouring zones can legitimately project beyond 0..1.
OpenMapAPI.MapFromWorld=function(_,u,v) return u+1.2,v-1.3 end
OpenMapAPI.ShowWorld=function(u,v)
    map.mapID=10
    view.scrollX,view.scrollY=u+1.2,v-1.3
    return true
end
openTrace(); tick()
dots, links, pool=decorations()
assert(#dots==4 and #links==4 and pool==8)
assert(links[1].endPoint[3]>canvas.width and links[1].endPoint[4]>0)
assert(TuFarmeoForeverDB.selected=="Sectores")
addon.materials.rank=oldRank
io.write("OK: tramo de nodos en mapa base/OpenMap, ocultamiento, proyección incompleta y reutilización\n")

-- The history map is a preview, not a route/session change.
OpenMapAPI = nil
hasCanvas = true
map:Hide()
map.mapID = 20
assert(start:GetText() == "Iniciar")
click(start)
assert(addon.session.running())
local activeTotals = addon.session.live()
TuFarmeoForeverDB.sessions["Otra ruta"] = {
    {character="test-character", capture="loot", capturedAt=100, seconds=360, coinsCopper=10000},
}
TuFarmeoForeverDB.sessions["Eliminada"] = {
    {character="test-character", capture="loot", capturedAt=90, seconds=360, coinsCopper=10000},
}
UIParent:SetSize(430, 360)
SlashCmdList.TUFARMEOFOREVER("historial")
local historyPanel = assert(TuFarmeoForeverJournal)
local historyMap = assert(child(historyPanel, "Button", "Ver en el mapa"))
assert(historyPanel:IsVisible() and historyMap:IsVisible())
closeTo(historyPanel.scale, (360 - 16) / 636)
-- Browse a complete saved loot receipt without recalculating prices or switching sessions.
local receiptEntry = TuFarmeoForeverDB.sessions["Otra ruta"][1]
receiptEntry.loot = {
    {link="|h[Test A]|h", quantity=3, totalCopper=130, source="Auctionator"},
    {link="|h[Test B]|h", quantity=2, totalCopper=90, source="vendedor"},
    {link="|h[Test C]|h", quantity=1, totalCopper=10, source="vendedor"},
    {link="|h[Test D]|h", quantity=2, totalCopper=0, source="sin venta"},
    {link="|h[Test E]|h", quantity=1, source="sin valor"},
}
SlashCmdList.TUFARMEOFOREVER("historial")
local function visibleText(text)
    for _, f in ipairs(historyPanel.children) do
        if f.kind=="FontString" and f:IsVisible() and f:GetText()==text then return f end
    end
end
assert(visibleText("Top · No cuenta: Registro de combate no verificable"))
local prevLoot = assert(child(historyPanel,"Button","Botín anterior"))
local nextLoot = assert(child(historyPanel,"Button","Botín siguiente"))
assert(visibleText("Objetos 1–3 de 5") and visibleText("Test A") and not visibleText("Test D"))
assert(visibleText("~ 43|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:0|t"))
assert(not prevLoot:IsEnabled() and nextLoot:IsEnabled())
click(nextLoot)
assert(visibleText("Objetos 4–5 de 5") and visibleText("Test D") and visibleText("Test E"))
assert(visibleText("sin venta") and visibleText("sin valorar") and not visibleText("Test C"))
assert(prevLoot:IsEnabled() and not nextLoot:IsEnabled() and addon.session.live()==activeTotals)
click(prevLoot)
assert(visibleText("Objetos 1–3 de 5") and receiptEntry.loot[1].totalCopper==130)
-- Only this character's stored runs are paginated, with stable ties and an intact receipt.
local runs = TuFarmeoForeverDB.sessions["Otra ruta"]
for i = 1, 10 do
    runs[#runs+1] = {character="test-character", capture="loot", capturedAt=i, seconds=360,
        coinsCopper=i, vendorCopper=0, auctionNetCopper=0}
end
runs[#runs+1] = {character="other-character", capture="loot", capturedAt=1000, seconds=360}
runs[#runs+1] = {character="test-character", capture="loot", capturedAt=1, seconds=360,
    coinsCopper=77, vendorCopper=0, auctionNetCopper=0}
SlashCmdList.TUFARMEOFOREVER("historial")
local function pageIs(label) assert(child(historyPanel,"FontString",label)) end
local prev = assert(child(historyPanel,"Button","Anterior"))
local nextPage = assert(child(historyPanel,"Button","Siguiente"))
local filter = assert(child(historyPanel,"Button","Solo esta ruta"))
pageIs("1–8 de 13 sesiones")
assert(not prev:IsEnabled() and nextPage:IsEnabled())
click(nextPage)
pageIs("9–13 de 13 sesiones")
assert(prev:IsEnabled() and not nextPage:IsEnabled())
local oldRow
for _, row in ipairs(historyPanel.children) do
    if row.record and row.record.entry.coinsCopper==77 then oldRow=row end
end
click(assert(oldRow))
click(filter)
pageIs("9–12 de 12 sesiones")
assert(filter:GetText()=="Ver todas las rutas")
click(filter)
pageIs("9–13 de 13 sesiones")
click(prev)
pageIs("1–8 de 13 sesiones")
assert(#runs==13 and addon.session.live()==activeTotals)
local missingRouteRow
for _, row in ipairs(historyPanel.children) do
    if row.record and row.record.spotID == "Eliminada" then missingRouteRow = row end
end
click(assert(missingRouteRow))
assert(not historyMap:IsVisible())
assert(not prevLoot:IsVisible() and not nextLoot:IsVisible() and not visibleText("Test A"))
assert(visibleText("Sin detalle de objetos para esta sesión."))
UIParent:SetSize(1000, 800)
SlashCmdList.TUFARMEOFOREVER("historial")
assert(historyPanel.scale == 1 and historyMap:IsVisible())
click(historyMap)
tick()
assert(not historyPanel:IsShown() and map:IsShown())
assert(banner("Farmeo en el mapa · Otra ruta"):IsVisible())
assert(TuFarmeoForeverDB.selected == "Sectores" and addon.session.live() == activeTotals)
io.write("OK: historial apto para ventana pequeña y mapa sin cambiar el farmeo activo\n")

-- Search and explicit row actions through the same controls the player uses.
local rowLevels = _G.TuFarmeoForeverCombatLevels
rowLevels.Sectores = {areas={{name="Ladera cálida",min=20,max=25},{name="Ladera fría",min=25,max=31}}}
UIParent:SetSize(430,360)
SlashCmdList.TUFARMEOFOREVER("top FRIA zona 20")
local top = assert(TuFarmeoForeverTop)
assert(top:IsShown())
closeTo(top.scale,math.min((430-16)/1122,(360-16)/614))
for _, card in ipairs(top.children) do
    if type(card.entry) == "table" then
        assert(card.width == 356 and card.height == 176, "modern cards use the compact grid")
    end
end
local searchBox = assert(TuFarmeoForeverTopSearch)
local function oneTopRow(id, area)
    local match
    for _, f in ipairs(top.children) do
        if type(f.entry)=="table" then
            assert(not match and f:IsVisible())
            assert(f.entry.spot.id==id and f.entry.areaIndex==area)
            match=f
        end
    end
    return assert(match)
end
local selectedRow = oneTopRow("Sectores",2)
assert(selectedRow.title:GetText():find("Ladera fría",1,true))
local beforeSearch, beforeMessages = addon.market.estimate, #messages
addon.market.estimate = function() error("Typing should not recalculate market estimates") end
searchBox:SetText("otra prueba")
selectedRow = oneTopRow("Otra ruta")
assert(#messages == beforeMessages)
addon.market.estimate = beforeSearch
advanceClock(16)
click(selectedRow.hudButton)
assert(top:IsVisible() and addon.session.live()==activeTotals and TuFarmeoForeverDB.selected=="Sectores")
assert(messages[#messages]:find("Detén la sesión antes de cambiar",1,true), table.concat(messages,"\n"))
searchBox:SetText("inexistente")
local noMatch
for _, f in ipairs(top.children) do
    if f.kind=="FontString" and type(f.text)=="string" and f.text:find("No hay coincidencias",1,true) then noMatch=f end
    assert(type(f.entry)~="table")
end
assert(noMatch and noMatch:IsVisible())
click(assert(child(top,"Button","Limpiar")))
assert(searchBox:GetText()=="" and not noMatch:IsVisible())

-- Make sure a searched sector's visible map button uses that exact sector.
searchBox:SetText("fria")
selectedRow = oneTopRow("Sectores",2)
map.mapID=20
click(selectedRow.mapButton)
tick(); tick()
assert(not top:IsShown() and map:IsShown() and addon.session.live()==activeTotals)
closeTo(map.pan[2], .75)
closeTo(map.pan[3], .55)
map:Hide()
SlashCmdList.TUFARMEOFOREVER("top otra")
assert(searchBox:GetText()=="otra")
click(start) -- Stop the earlier session; opening the HUD never starts a new one.
SlashCmdList.TUFARMEOFOREVER("top otra")
click(oneTopRow("Otra ruta").hudButton)
assert(not top:IsShown() and hud:IsShown() and not addon.session.running() and TuFarmeoForeverDB.selected=="Otra ruta")
io.write("OK: búsqueda acentuada, sector, ventana pequeña y botones Mapa/HUD sin iniciar ni cambiar una sesión por accidente\n")

-- Exact catalog lookup bridges even a rated-only, level-1 Top with no results.
UIParent:SetSize(500,386)
click(start) -- Begin a session on Otra ruta; navigation must not replace or pause it.
local bridgeTotals = addon.session.live()
local selectedBefore = TuFarmeoForeverDB.selected
local goalBefore = TuFarmeoForeverDB.goalItemID
SlashCmdList.TUFARMEOFOREVER("top paño de seda")
local materialCard = assert(TuFarmeoForeverTopMaterial)
local goToMaterial = assert(child(materialCard, "Button", "Abrir en Materiales"))
assert(materialCard:IsVisible() and goToMaterial:IsVisible())
closeTo(top.scale,math.min((500-16)/1122,(386-16)/676))
local lvl = assert(child(top, "EditBox"))
lvl:SetText("1"); lvl.scripts.OnEnterPressed(lvl)
click(assert(child(top, "Button", "Solo con oro/h: No")))
click(assert(child(top, "Button", "Prof.: No")))
local clear = assert(child(top, "Button", "Limpiar"))
assert(clear.point[1]=="TOPLEFT" and clear.point[3]==-66)
local emptyCombat = child(top, "FontString", "No hay rutas de combate con estos filtros.\nConsulta las rutas del objeto en Materiales.")
assert(emptyCombat and emptyCombat:IsVisible())
for _, f in ipairs(top.children) do assert(type(f.entry)~="table") end
click(goToMaterial)
local materialPanel = assert(TuFarmeoForeverMaterials)
assert(not top:IsShown() and materialPanel:IsVisible() and TuFarmeoForeverMaterialsSearch:GetText()=="4306")
local back = assert(child(materialPanel, "Button", "Volver a Top"))
assert(back:IsVisible() and addon.session.live()==bridgeTotals and TuFarmeoForeverDB.selected==selectedBefore
    and TuFarmeoForeverDB.goalItemID==goalBefore)
click(back)
assert(top:IsVisible() and not materialPanel:IsShown())
assert(searchBox:GetText()=="paño de seda" and lvl:GetText()=="1" and emptyCombat:IsVisible())
assert(child(top,"Button","Prof.: Sí") and child(top,"Button","Solo con oro/h: Sí"))
assert(addon.session.live()==bridgeTotals)
for _, query in ipairs({"PAÑO de seda", "Silk Cloth", "4306", "Cuero mediano"}) do
    searchBox:SetText(query)
    assert(goToMaterial:IsVisible(),query)
end
for _, query in ipairs({"paño", "zona 20", "999999","!"}) do
    searchBox:SetText(query)
    assert(not goToMaterial:IsVisible(),query)
end
closeTo(top.scale,math.min((500-16)/1122,(386-16)/614))
searchBox:SetText("4306")
assert(materialCard:IsVisible())
SlashCmdList.TUFARMEOFOREVER("materiales 4306")
assert(not top:IsShown() and not back:IsVisible(), "standalone Materiales has no contextual back action")
io.write("OK: Top ↔ Materiales, alias/ID, filtros conservados, ventana pequeña y sesión intacta\n")

-- The minimap coin opens the center-screen launcher, independent of its parent.
UIParent:SetSize(390,335)
local coin = assert(TuFarmeoForeverMinimapButton)
local menu = assert(TuFarmeoForeverMenu)
assert(menu.parent==UIParent and menu.point[1]=="CENTER" and menu.point[2]==UIParent)
assert(not menu:IsShown())
local escRegistered
for _, name in ipairs(UISpecialFrames) do if name==menu:GetName() then escRegistered=true end end
assert(escRegistered)
local function menuCard(title)
    for _, f in ipairs(menu.children) do
        if f.kind=="Button" and child(f,"FontString",title) then return f end
    end
    error("Missing menu entry "..title)
end
click(coin)
assert(menu:IsVisible() and not materialPanel:IsShown())
closeTo(menu.scale,(390-16)/474)
for _, name in ipairs({"Materiales","Top farmeos","Buscar farmeos","Volver al HUD","Historial","Cómo empezar"}) do
    assert(menuCard(name):IsVisible())
end
assert(addon.session.running() and addon.session.live()==bridgeTotals)
Minimap:Hide(); assert(menu:IsVisible()); Minimap:Show()
click(coin); assert(not menu:IsShown())
click(coin)
local close = assert(child(menu,"Button"))
click(close); assert(not menu:IsShown())
click(coin); click(menuCard("Top farmeos"))
assert(top:IsShown() and not menu:IsShown())
click(coin); assert(menu:IsShown() and not top:IsShown())
click(menuCard("Materiales"))
assert(materialPanel:IsShown() and not menu:IsShown())
click(coin); click(menuCard("Historial"))
assert(historyPanel:IsShown() and not menu:IsShown())
local function dispatchSession(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
end
click(coin)
local sessionCard = menuCard("Volver al HUD")
assert(child(sessionCard,"FontString","En curso") and child(sessionCard,"FontString","Otra ruta"))
SlashCmdList.TUFARMEOFOREVER("pausa")
assert(child(sessionCard,"FontString","En pausa · manual"))
dispatchSession("MAIL_SHOW")
SlashCmdList.TUFARMEOFOREVER("continuar")
assert(child(sessionCard,"FontString","En pausa · servicios"))
local afk = true
UnitIsAFK = function() return afk end
dispatchSession("PLAYER_FLAGS_CHANGED","player")
dispatchSession("MAIL_CLOSED")
assert(child(sessionCard,"FontString","En pausa · ausencia"))
click(sessionCard)
local totals, _, paused = addon.session.live()
assert(hud:IsShown() and not menu:IsShown() and totals==bridgeTotals and paused)
assert(TuFarmeoForeverDB.selected==selectedBefore and TuFarmeoForeverDB.goalItemID==goalBefore)
afk = false
dispatchSession("PLAYER_FLAGS_CHANGED","player")
click(coin); assert(child(sessionCard,"FontString","En curso"))
click(start) -- The visible panel reacts to stop without polling.
assert(child(sessionCard,"FontString","Sin sesión · ruta seleccionada"))
click(coin); click(coin)
click(menuCard("Abrir HUD")); assert(not addon.session.running())
io.write("OK: moneda abre el panel centrado y estado cambia sin tocar sesión ni meta\n")
