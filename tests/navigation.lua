local addon, frames, messages = {}, {}, {}
local methods = {}
local function widget(kind, name, parent)
    local object = setmetatable({kind = kind, name = name, parent = parent, shown = true, width = 800,
        height = 600, scripts = {}, children = {}}, {__index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^[A-Z]") then return function() end end
    end})
    frames[#frames + 1] = object
    if name then _G[name] = object end
    if parent then table.insert(parent.children, object) end
    return object
end

function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:GetName() return self.name end
function methods:GetStringHeight() return 12 end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:GetSize() return self.width, self.height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetPoint(...) self.point = {...} end
function methods:SetColorTexture(...) self.color = {...} end
function methods:GetFrameLevel() return 4 end
function methods:GetCanvasScale() return self.scale or 1 end
function methods:GetCurrentScrollX() return self.scrollX or .5 end
function methods:GetCurrentScrollY() return self.scrollY or .5 end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(shown)
    if self.shown == shown then return end
    local previous = {}
    for _, frame in ipairs(frames) do previous[frame] = frame:IsVisible() end
    self.shown = shown
    for _, frame in ipairs(frames) do
        local visible = frame:IsVisible()
        if visible ~= previous[frame] then
            local callback = frame.scripts[visible and "OnShow" or "OnHide"]
            if callback then callback(frame) end
        end
    end
end
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture", nil, self) end
function methods:CreateLine() return widget("Line", nil, self) end
function methods:RegisterForClicks(...) self.clicks = {...} end

CreateFrame = widget
UIParent, SlashCmdList = widget("Frame"), {}
local now = 0
C_Timer = { NewTicker = function() return {Cancel = function() end} end }
function GetTime() return now end
function UnitLevel() return 40 end
function UnitClass() return "Cazador", "HUNTER" end
function UnitGUID() return "test-character" end
function GetCursorPosition() return 0, 0 end
function print(message) messages[#messages + 1] = message end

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
init.scripts.OnEvent(init, "ADDON_LOADED", "TuFarmeoForever")

local function tick(elapsed)
    elapsed = elapsed or .06
    now = now + elapsed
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
tick()
assert(banner("Farmeo en el mapa · Sectores"):IsVisible() and opens == 2 and mapChanges == 1)

-- Changing the base-map zone never carries marks to that zone or automatically jumps back.
map.mapID = 10
tick()
assert(#visibleMarkers() == 0 and not banner("Farmeo en el mapa · Sectores"):IsVisible() and mapChanges == 1)
map.mapID = 20
tick()
assert(#visibleMarkers() == 2)
map:Hide()
click(topRow("Sectores"))
tick()
assert(#visibleMarkers() == 2 and banner("Farmeo en el mapa · Sectores"):IsVisible())
map:Hide()
map:Show()
tick()
assert(#visibleMarkers() == 0 and not banner("Farmeo en el mapa · Sectores"):IsVisible())

-- Right-click continues opening the existing details and the HUD's map button keeps the active session.
click(topRow("Otra ruta"), "RightButton")
local hud
for _, frame in ipairs(UIParent.children) do
    if child(frame, "Button", "Ir al mapa") then hud = frame; break end
end
assert(hud and hud:IsShown() and TuFarmeoForeverDB.selected == "Otra ruta")
local start = assert(child(hud, "Button", "Iniciar"))
click(start)
assert(start:GetText() == "Detener")
click(child(hud, "Button", "Ir al mapa"))
tick()
assert(start:GetText() == "Detener" and hud:IsShown() and TuFarmeoForeverDB.selected == "Otra ruta")
assert(#visibleMarkers() == 1 and banner("Farmeo en el mapa · Otra ruta"):IsVisible())

click(topRow("Sectores"))
tick()
assert(banner("Farmeo en el mapa · Sectores"):IsVisible())
assert(start:GetText() == "Detener" and TuFarmeoForeverDB.selected == "Otra ruta")
click(topRow("Sectores"), "RightButton")
assert(TuFarmeoForeverDB.selected == "Otra ruta")
assert(messages[#messages]:find("Detén la sesión antes de cambiar", 1, true))

-- A route without geometry opens the zone and shows a fallback rather than placing a pin.
click(topRow("Sin contorno"))
tick()
assert(targetMap == 30)
map.mapID = targetMap
tick()
assert(banner("Farmeo sin marca · Sin contorno"):IsVisible() and #visibleMarkers() == 0)
closeTo(map.pan[1], 1)
closeTo(map.pan[2], .5)
closeTo(map.pan[3], .5)

-- An entrance from the catalogue keeps its actual location when reached from the HUD.
click(start)
click(child(hud, "Button", "Ir al mapa"))
tick()
assert(targetMap == 20 and not addon.session.running() and TuFarmeoForeverDB.selected == "Otra ruta")
map.mapID = targetMap
tick()
assert(TuFarmeoForeverDB.sessions["Otra ruta"])
TuFarmeoForeverDB.hideMapSpots = false
map.mapID, view.scale, view.scrollX, view.scrollY = 40, 1, .5, .5
tick()
click(assert(visibleMarkers()[1]))
assert(TuFarmeoForeverDB.selected == "Entrada")
click(child(hud, "Button", "Ir al mapa"))
tick()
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
assert(not banner("Farmeo sin marca · Sin contorno"):IsVisible())
map.mapID, view.scale, view.scrollX, view.scrollY = 30, 1, .5, .5
tick()
assert(banner("Farmeo sin marca · Sin contorno"):IsVisible() and #visibleMarkers() == 0)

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
tick(1)
assert(#messages == before + 1 and messages[#messages]:find("No se pudo abrir el mapa", 1, true))
for _, message in ipairs(messages) do
    assert(message:find("Detén la sesión antes de cambiar", 1, true)
        or message:find("No se pudo abrir el mapa", 1, true), message)
end
io.write("OK: Top, ficha, sesión, carga tardía, mapa base, OpenMap, sectores, entradas y rutas sin contorno\n")
