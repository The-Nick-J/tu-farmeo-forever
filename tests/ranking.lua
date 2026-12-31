local addon = {}
local frames, methods = {}, {}
local now, playerLevel, balance = 0, 38, 0
function GetMoney() return balance end
function PlaySoundFile() return true end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Recibes botín: %s", "Recibes botín: %sx%d"
YOU_LOOT_MONEY, GOLD_AMOUNT = "Obtienes %s", "%d oro"

local function widget(kind, name, parent)
    local object = {kind = kind, name = name, shown = true, scripts = {}, children = {}, events = {}}
    setmetatable(object, {__index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^[A-Z]") then return function() end end
    end})
    if name then _G[name] = object end
    if parent then table.insert(parent.children, object) end
    table.insert(frames, object)
    return object
end

function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:SetFocus() self.focused=true end
function methods:ClearFocus() self.focused=false end
function methods:HookScript(event, callback)
    local old = self.scripts[event]
    self.scripts[event] = function(...) if old then old(...) end; callback(...) end
end
function methods:SetText(text) self.text = text; self.textWrites = (self.textWrites or 0) + 1 end
function methods:GetText() return self.text end
function methods:GetName() return self.name end
function methods:GetStringHeight() return 12 end
function methods:GetWidth() return 1024 end
function methods:GetHeight() return 768 end
function methods:GetEffectiveScale() return 1 end
function methods:IsShown() return self.shown end
function methods:SetShown(shown)
    if shown == self.shown then return end
    self.shown = shown
    local callback = self.scripts[shown and "OnShow" or "OnHide"]
    if callback then callback(self) end
end
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture", nil, self) end

CreateFrame = widget
UIParent, SlashCmdList = widget("Frame"), {}
function UnitLevel() return playerLevel end
function UnitGUID() return "test-character" end
function UnitClass() return "Cazador", "HUNTER" end

local ticker, motion, after = nil, nil, {}
C_Timer = { After = function(_, callback) after[#after + 1] = callback end,
NewTicker = function(interval, callback, iterations)
    if interval == .05 then
        assert(iterations == 12)
        motion = {tick = callback, Cancel = function(self) self.cancelled = true end}
        return motion
    end
    assert(interval == 1)
    assert(not ticker or ticker.cancelled)
    ticker = {tick = callback, Cancel = function(self) self.cancelled = true end}
    return ticker
end }
function GetTime() return now end
function GetServerTime() return 100000 + now end
function GetCursorPosition() return 512, 384 end
function GetAverageItemLevel() return 25, 24 end

local price, age, auctionUpdate = 600, 1
local exact, hasLink = true, true
local link = "item:123:0:0:0:0:0:0:0"
C_Item = {GetItemInfo = function(id)
    if id == 123 then return "Tela de prueba", hasLink and link or nil end
end}
Auctionator = {API = {v1 = {
    GetAuctionPriceByItemID = function(_, id) if id == 123 then return price end end,
    GetAuctionAgeByItemID = function() return age end,
    GetAuctionPriceByItemLink = function(_, item) if item == link then return price end end,
    GetAuctionAgeByItemLink = function(_, item) if item == link then return age end end,
    IsAuctionDataExactByItemLink = function(_, item)
        assert(type(item) == "string", "query needs an item link")
        return item == link and exact
    end,
    RegisterForDBUpdate = function(_, callback) auctionUpdate = callback end,
}}}

local function route(id, minimum, attributes)
    local spot = {id = id, name = id, minLevel = minimum, zone = "Zona", map = 1, target = "Objetivo", loot = "Botín"}
    for key, value in pairs(attributes or {}) do spot[key] = value end
    return spot
end

local easy = route("Fácil", 30, {loot = "Linen Cloth", enemyIDs = {1024, 1027}})
local hard = route("Difícil", 37)
local spots = {easy, hard}
local levels = {
    [easy.id] = {min = 30, max = 32},
    [hard.id] = {min = 37, max = 37},
}
local models = {
    [easy.id] = {pace = 100, coin = 300, drops = {{120, 1, 500}}, source = "Fixture", sample = 40,
        enemyIDs = {1024}, targets = "Objetivos de la muestra"},
    [hard.id] = {pace = 100, coin = 70, sample = 40, drops = {{123, 1, 200, true}}},
}

local function addRoute(id, attributes, enemies, model)
    spots[#spots + 1] = route(id, 30, attributes)
    levels[id], models[id] = enemies, model
end
local normal, coin = {min = 30, max = 32}, {pace = 100, coin = 150}
addRoute("Sin nivel", nil, nil, coin)
addRoute("Sin muestra", nil, normal)
addRoute("Sin valoración", nil, normal, {pace = 100, drops = {{124, 1}}})
addRoute("Sin referencia de ritmo", nil, normal, {coin = 450})
addRoute("Élite", {elite = true}, normal, coin)
addRoute("Élite del perfil", nil, {min = 30, max = 32, elite = true}, coin)
addRoute("En grupo", {groupSuggested = true}, normal, coin)
addRoute("Mazmorra", {entranceNames = {"Entrada"}}, normal, coin)
addRoute("Profesión", {profession = "Minería"}, normal, coin)
addRoute("Desuello", nil, normal, {pace = 100, coin = 400, skinning = true})
addRoute("Otra clase", {recommendedClass = "WARRIOR"}, normal, coin)
addRoute("Equipo", {minItemLevel = 25}, normal, coin)
addRoute("Nivel recomendado", {areaMinLevels = {46, 35}}, normal, coin)

TuFarmeoForeverCombatLevels, TuFarmeoForeverOnlineDrops = levels, models
TuFarmeoForeverDB = {sessions = {[hard.id] = {
    {seconds = 500, direct = 1000, auction = 0},
    {seconds = 600, direct = 0, auction = 0, combat = {character = "another", level = 38, kills = 90, recovery = 0}},
    {seconds = 600, direct = 0, auction = 0, combat = {character = "test-character", level = 39, kills = 15, recovery = 0}},
    {seconds = 600, direct = 0, auction = 0, combat = {character = "test-character", level = 38, kills = 15, recovery = 600}},
}}}

for line in io.lines("TuFarmeoForever.toc") do
    local file = line:match("^([%w]+%.lua)")
    if file then
        assert(loadfile(file))("TuFarmeoForever", addon)
        if file == "Spots.lua" then addon.spots = spots end
    end
end
assert(frames[#frames].scripts.OnEvent)(frames[#frames], "ADDON_LOADED", "TuFarmeoForever")
assert(auctionUpdate)

local rank = addon.navigation.rank
local function at(level, sessions)
    return rank(spots, levels, level, 24, "HUNTER", addon.market.estimate, sessions, "test-character")
end

local row35, count35 = at(35)
assert(count35 == 0 and row35[1].spot == easy)
local row38, count38 = at(38, TuFarmeoForeverDB.sessions)
local row39, count39 = at(39)
local row45, count45 = at(45)
assert(count38 == 0 and count39 == 0 and count45 == 0)
assert(row38[1].spot == easy and row38[2].spot == hard and row38[2].difficulty)
assert(row39[1].spot == easy and row45[1].spot == easy and row45[1].perKill == row39[1].perKill)
assert(#row38 == 7 and row38[3].perKill == .045 and row38[3].total == nil)
assert(row38[5].reason == "Nivel enemigo sin confirmar")
assert(row38[6].reason == "Sin muestra de botín")
assert(row38[7].reason == "Valor del botín pendiente")
for _, row in ipairs(row38) do assert(row.total == nil and row.pace == nil) end
local filter = addon.navigation.filterTop
local query, rated = filter(row38,"facil linen",false)
assert(#query==1 and rated==0 and query[1]==row38[1])
query, rated = filter(row38,"",true)
assert(#query==0 and rated==0)
query, rated = filter({{spot=easy, total=0},{spot=hard}},"",true)
assert(#query==1 and rated==1 and query[1].total==0)

local function child(parent, kind, text)
    for _, element in ipairs(parent.children) do
        if element.kind == kind and (not text or element:GetText() == text) then return element end
    end
end

SlashCmdList.TUFARMEOFOREVER("top")
local top = assert(TuFarmeoForeverTop)
local firstRow
for _, element in ipairs(top.children) do
    if element.kind == "Button" and element.entry then firstRow = element; break end
end
assert(firstRow and firstRow.title:GetText() == easy.id)
assert(firstRow.combat:GetText():find("cobertura parcial", 1, true))
firstRow.scripts.OnEnter(firstRow)
local card = assert(TuFarmeoForeverHoverCard)
assert(card:IsShown() and child(card, "FontString", "Paño de lino"))
local localizedTarget = "Múrloc Branquiazul, Guerrero Branquiazul · Objetivo"
assert(child(card, "FontString", localizedTarget))
assert(child(card, "FontString", "Tasas · Fixture · Múrloc Branquiazul"))
models[easy.id].enemyIDs = nil
firstRow.scripts.OnEnter(firstRow)
assert(child(card, "FontString", "Tasas · Fixture · Objetivos de la muestra"))
firstRow.scripts.OnLeave(firstRow)
local levelBox = assert(child(top, "EditBox"))
levelBox:SetText("45")
levelBox.scripts.OnEnterPressed(levelBox)
assert(firstRow.title:GetText() == easy.id)
levelBox:SetText("38")
levelBox.scripts.OnEnterPressed(levelBox)
assert(firstRow.title:GetText() == easy.id)

price = 2500
auctionUpdate()
top.scripts.OnUpdate(top, .4)
assert(firstRow.title:GetText() == hard.id and firstRow.amount:GetText() == "~24,4 plata/baja")
age = 4
auctionUpdate()
top.scripts.OnUpdate(top, .4)
assert(firstRow.title:GetText() == easy.id)
age, exact = 1, false
auctionUpdate()
top.scripts.OnUpdate(top, .4)
assert(firstRow.title:GetText() == easy.id, "no exact variant price means vendor fallback")
exact, hasLink = true, false
auctionUpdate()
top.scripts.OnUpdate(top, .4)
assert(firstRow.title:GetText() == easy.id, "no loaded link means vendor fallback")
hasLink = true
age, price = 1, 600
auctionUpdate()
top.scripts.OnUpdate(top, .4)

firstRow.scripts.OnClick(firstRow, "RightButton")
local hud
for _, frame in ipairs(UIParent.children) do
    if child(frame, "Button", "Iniciar") then hud = frame end
    assert(not child(frame, "Button", "Guardar"))
end
assert(child(hud, "FontString", "Lista para iniciar"))
for _, title in ipairs({"TIEMPO ACTIVO", "MONEDAS RECOGIDAS", "ORO/H ESTIMADO", "BOTÍN SI LO VENDES", "—"}) do
    assert(child(hud, "FontString", title))
end
assert(child(hud, "Button", "Materiales") and child(hud, "Button", "Buscar") and child(hud, "Button", "Top") and child(hud, "Button", "Historial"))
local pauseButton = assert(child(hud, "Button", "Pausar"))
SlashCmdList.TUFARMEOFOREVER("meta oro 4")
assert(child(hud, "FontString", "Meta · 0.0 / 4.0 oro estimado"))

assert(child(hud, "Button", "Detalles")).scripts.OnClick()
local hudLoot
for _, element in ipairs(hud.children) do
    if element.kind == "FontString" and element:GetText():find("Paño de lino", 1, true) then hudLoot = element end
end
assert(hudLoot and not hudLoot:GetText():find("Linen Cloth", 1, true))
assert(hudLoot:GetText():find(localizedTarget, 1, true))
local start = assert(child(hud, "Button", "Iniciar"))
start.scripts.OnClick()
assert(start.text == "Detener" and ticker and not ticker.cancelled)
assert(not hud.scripts.OnUpdate)
pauseButton.scripts.OnClick(pauseButton)
assert(pauseButton:GetText() == "Continuar")
assert(child(hud, "FontString", "Pausada · manual") and start.text == "Detener")
pauseButton.scripts.OnClick(pauseButton)
assert(pauseButton:GetText() == "Pausar")
assert(child(hud, "FontString", "En curso") and start.text == "Detener")
hud:Hide()
assert(ticker.cancelled)
for _, frame in ipairs(frames) do
    if frame.events.CHAT_MSG_MONEY then
        frame.scripts.OnEvent(frame, "CHAT_MSG_MONEY", "Obtienes 2 oro", "", "", "", "", "", 0, 0, "", 0, 1)
    end
end
balance = balance + 20000
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_MONEY then frame.scripts.OnEvent(frame, "PLAYER_MONEY") end
end
now = now + 600
SlashCmdList.TUFARMEOFOREVER("")
assert(hud:IsShown())
assert(not ticker.cancelled)
ticker.tick()
local timeLabel = assert(child(hud, "FontString", "10:00"))
assert(child(hud, "FontString", "12.00"))
assert(child(hud, "FontString", "Meta · 2.0 / 4.0 oro estimado"))
local writes = timeLabel.textWrites
for _ = 1, 4 do ticker.tick() end
assert(timeLabel.textWrites == writes)
now = now + 1
ticker.tick()
assert(timeLabel:GetText() == "10:01" and timeLabel.textWrites == writes + 1)
now = now - 1
assert(child(hud, "FontString", "En curso"))
assert(child(hud, "FontString", "2 |TInterface\\MoneyFrame\\UI-GoldIcon:13:13|t"))
assert(not hudLoot:IsShown())
start.scripts.OnClick()
assert(start.text == "Iniciar" and not addon.session.running() and ticker.cancelled)
assert(child(hud, "FontString", "Guardada · Mejor recompensa potencial 2 |TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t"))
local saved = TuFarmeoForeverDB.sessions[easy.id][1]
assert(saved.capture == "loot" and saved.seconds == 600 and saved.direct == 2 and not saved.combat)
assert(#TuFarmeoForeverDB.sessions[easy.id] == 1 and #TuFarmeoForeverDB.sessions[hard.id] == 4)
assert(addon.session.personalRate(TuFarmeoForeverDB.sessions, easy.id, "test-character",38,"HUNTER") == nil)
SlashCmdList.TUFARMEOFOREVER("top")
assert(firstRow.title:GetText() == easy.id and firstRow.entry.perKill and not firstRow.entry.total)
-- Add two synthetic, compatible verified solo captures to exercise the measured tabs.
local stored = TuFarmeoForeverDB.sessions[easy.id]
for i=1,2 do
    stored[#stored+1]={capture="loot",character="test-character",level=38,class="HUNTER",seconds=450,
        capturedAt=GetServerTime(),captureAvailable=true,combatScope=true,combatRunID="rank-test:"..i,groupChecked=true,
        coinsCopper=15000,loot={},skipped=0}
end
SlashCmdList.TUFARMEOFOREVER("top")
assert(firstRow.title:GetText() == easy.id and firstRow.combat:GetText():find("Tu historial", 1, true))
assert(firstRow.amount:GetText():find("12,00 oro/h", 1, true))
-- Evidence tabs reuse the current query and ranked results, with counts for both views.
local function evidenceTab(caption)
    for _, f in ipairs(top.children) do
        if f.kind=="Button" and type(f:GetText())=="string" and f:GetText():find(caption .. " · ",1,true) then return f end
    end
    error("Missing tab " .. caption)
end
local personalTab, estimateTab, allTab = evidenceTab("Mi historial"), evidenceTab("Estimaciones"), evidenceTab("Todas")
local box = assert(TuFarmeoForeverTopSearch)
local savedEstimate = addon.market.estimate
addon.market.estimate = function() error("Changing tabs must not query the market again") end
personalTab.scripts.OnClick(personalTab)
assert(personalTab:GetText()=="• Mi historial · 1" and firstRow.entry.personal)
for _, f in ipairs(top.children) do
    if f.entry then assert(f.entry.personal) end
end
box:SetText("dificil"); box.scripts.OnTextChanged(box)
assert(not firstRow.entry and personalTab:GetText()=="• Mi historial · 0")
estimateTab.scripts.OnClick(estimateTab)
assert(box:GetText()=="dificil" and estimateTab:GetText()=="• Estimaciones · 1")
assert(firstRow.entry.spot.id==hard.id and not firstRow.entry.personal)
box:SetText(""); box.scripts.OnTextChanged(box)
assert(firstRow.entry.spot.id~=easy.id, "personal performance must not appear in Estimaciones")
allTab.scripts.OnClick(allTab)
assert(firstRow.entry.spot.id==easy.id and firstRow.entry.personal)
local favoritesTab = evidenceTab("Favoritas")
assert(favoritesTab:GetText()=="Favoritas · 0")
local pin = assert(firstRow.pinButton)
pin.scripts.OnClick(pin)
assert(TuFarmeoForeverDB.topFavorites[easy.id .. ":0"]==true and pin:GetText()=="Fijada")
favoritesTab.scripts.OnClick(favoritesTab)
assert(firstRow.entry.spot.id==easy.id and favoritesTab:GetText()=="• Favoritas · 1")
for _, row in ipairs(top.children) do if row.entry then assert(row.entry.spot.id==easy.id) end end
box:SetText("dificil"); box.scripts.OnTextChanged(box)
assert(not firstRow.entry and favoritesTab:GetText()=="• Favoritas · 0")
box:SetText(""); box.scripts.OnTextChanged(box)
pin.scripts.OnClick(pin)
assert(not firstRow.entry and not TuFarmeoForeverDB.topFavorites[easy.id .. ":0"])
allTab.scripts.OnClick(allTab)
assert(firstRow.entry.spot.id==easy.id and pin:GetText()=="Fijar")
local example = {{spot=easy, areaIndex=1},{spot=easy, areaIndex=2}}
local pinnedSector = addon.navigation.filterTop(example, "", false, "favorites", {[easy.id..":2"]=true})
assert(#pinnedSector==1 and pinnedSector[1].areaIndex==2)
addon.market.estimate = savedEstimate

local split = route("Sectores", 30)
local splitLevels = {[split.id] = {areas = {{min = 30, max = 32}, {min = 34, max = 37}}}}
local splitRows, splitCount = rank({split}, splitLevels, 38, 24, "HUNTER",
    function() return {model = {pace = 100}, copper = 10, vendor = 0, auction = 0} end,
    nil, "test-character", function(_,_,_,area) if not area then return 12, 2, 900 end end)
assert(splitCount == 1 and #splitRows == 3 and splitRows[1].areaIndex == nil)
assert(splitRows[1].personal and not splitRows[2].personal and not splitRows[3].personal)
assert(splitRows[2].areaIndex == 1 and splitRows[3].areaIndex == 2 and not splitRows[2].perKill)

SlashCmdList.TUFARMEOFOREVER("")
assert(not hud:IsShown())
SlashCmdList.TUFARMEOFOREVER("")
start.scripts.OnClick()
for _, frame in ipairs(frames) do
    if frame.events.CHAT_MSG_MONEY then
        frame.scripts.OnEvent(frame, "CHAT_MSG_MONEY", "Obtienes 1 oro", "", "", "", "", "", 0, 0, "", 0, 2)
    end
end
balance = balance + 10000
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_MONEY then frame.scripts.OnEvent(frame, "PLAYER_MONEY") end
end
after[#after]()
local toast
for _, frame in ipairs(hud.children) do
    if child(frame, "FontString", "MONEDAS RECOGIDAS") then toast = frame end
end
assert(toast and toast:IsShown() and motion)
for _ = 1, 12 do motion.tick() end
assert(child(hud, "FontString", "1 |TInterface\\MoneyFrame\\UI-GoldIcon:13:13|t"))
after[#after]()
assert(not toast:IsShown())
start.scripts.OnClick()
assert(stored[#stored].bestRewardCopper == 10000)

print("OK: recuperación histórica, niveles, filtros, HUD automático y actualización de Auctionator")

-- Journal keeps the saved valuation after an Auctionator update, and handles older entries.
local function journalEntry(timestamp)
    return {capture = "loot", character = "test-character", level = 38, seconds = 610,
        capturedAt = timestamp, coinsCopper = 10000, vendorCopper = 10200, auctionNetCopper = 23456,
        deaths = 2}
end
local latest, older = journalEntry(200), journalEntry(100)
latest.loot = {
    variantA = {itemID = 123, link = "|Hitem:123:1|h[Tela del águila]|h", quantity = 3,
        totalCopper = 23456, source = "Auctionator"},
    variantB = {itemID = 123, link = "|Hitem:123:2|h[Tela del oso]|h", quantity = 2,
        totalCopper = 10200, source = "vendedor"},
    unknown = {itemID = 456, quantity = 1},
    last = {itemID = 999, quantity = 1, source = "sin valor"},
}
TuFarmeoForeverDB.sessions[easy.id] = {older, latest}
date = function(_, stamp) return tostring(stamp) end
SlashCmdList.TUFARMEOFOREVER("historial")
local journal = assert(TuFarmeoForeverJournal)
assert(journal:IsShown())
local function containsText(parent, needle)
    for _, element in ipairs(parent.children) do
        local value = element:GetText()
        if type(value) == "string" and value:find(needle, 1, true) then return element end
    end
end
assert(containsText(journal, "Monedas") and containsText(journal, "1|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:1:0|t  0|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t"))
assert(containsText(journal, "Vendedor") and containsText(journal, "1|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:1:0|t  2|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t"))
assert(containsText(journal, "Subasta neta") and containsText(journal, "2|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:1:0|t  34|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t  56|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:0|t"))
local function visibleExact(text)
    for _, element in ipairs(journal.children) do
        if element:IsShown() and element:GetText() == text then return element end
    end
end
local copy = assert(visibleExact("Copiar resumen"))
copy.scripts.OnClick(copy)
local copyPanel, copyText = assert(TuFarmeoForeverJournalCopy), assert(TuFarmeoForeverJournalCopyText)
local savedSummary = copyText:GetText()
assert(copyPanel:IsShown() and copyText.focused)
assert(savedSummary:find("Tiempo activo: 10:10",1,true))
assert(savedSummary:find("Monedas recogidas: 1.0000 oro",1,true))
assert(savedSummary:find("Subasta neta (estimada): 2.3456 oro",1,true))
assert(savedSummary:find("Registro parcial",1,true) and savedSummary:find("Tela del águila ×3",1,true))
assert(not savedSummary:find("|",1,true) and not savedSummary:find("test-character",1,true))
copyText.scripts.OnEscapePressed(copyText)
assert(not copyPanel:IsShown() and not copyText.focused and copyText:GetText()=="")
local first = assert(visibleExact("Tela del águila"))
local second = assert(visibleExact("Tela del oso"))
local unitText = "~ 78|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:0|t  19|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:0|t"
assert(first ~= second and visibleExact(unitText))
assert(visibleExact("Objeto #456") and not visibleExact("Objeto #999") and visibleExact("Objetos 1–3 de 4"))
local more = assert(visibleExact("Botín siguiente"))
more.scripts.OnClick(more)
assert(visibleExact("Objeto #999") and not visibleExact("Tela del águila"))
price = 97500
auctionUpdate()
SlashCmdList.TUFARMEOFOREVER("historial")
assert(visibleExact(unitText) and latest.loot.variantA.totalCopper == 23456)
copy.scripts.OnClick(copy)
assert(copyText:GetText()==savedSummary, "copy must not use the new auction price")
for _, row in ipairs(journal.children) do
    if type(row.record) == "table" and row.record.entry == older then
        assert(containsText(row, "10:10") and containsText(row, "Muertes 2"))
        row.scripts.OnClick(row)
    end
end
assert(visibleExact("Sin detalle de objetos para esta sesión."))
assert(not copyPanel:IsShown() and copyText:GetText()=="")
copy.scripts.OnClick(copy)
assert(not copyText:GetText():find("Tela del águila",1,true))
journal:Hide()
assert(not copyPanel:IsShown() and not copyText.focused)
TuFarmeoForeverDB.sessions[easy.id] = nil
SlashCmdList.TUFARMEOFOREVER("historial")
assert(visibleExact("Todavía no hay sesiones guardadas.") and not visibleExact("Copiar resumen"))
print("OK: historial por sesión, variantes y precios guardados tras un escaneo")
