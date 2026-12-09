local _, addon = ...
local navigation = {}
addon.navigation = navigation

local market, hover = addon.market, addon.hover
local pageSize = 6

local function finite(value)
    return (not issecretvalue or not issecretvalue(value))
        and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function showWorldMap()
    if not WorldMapFrame and C_AddOns and C_AddOns.LoadAddOn then
        C_AddOns.LoadAddOn("Blizzard_WorldMap")
    end
    if WorldMapFrame and WorldMapFrame:IsShown() then return end
    if OpenWorldMap then
        OpenWorldMap()
    elseif ToggleWorldMap then
        ToggleWorldMap()
    elseif WorldMapFrame and ShowUIPanel then
        ShowUIPanel(WorldMapFrame)
    end
end

local function safeMapCall(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn,...)
    if not ok or issecretvalue and (issecretvalue(a) or issecretvalue(b)) then return end
    return a,b
end

local function focusOpenMap(spot, bounds)
    local api = _G.OpenMapAPI
    if not (type(api) == "table" and (not issecretvalue or not issecretvalue(api))
        and safeMapCall(api.IsStitched) == true and type(api.MapFromWorld) == "function") then return end
    local left, top, right, bottom = unpack(bounds)
    local u1, v1 = safeMapCall(api.WorldFromMap, spot.map, left, top)
    local u2, v2 = safeMapCall(api.WorldFromMap, spot.map, right, bottom)
    if not (finite(u1) and finite(v1) and finite(u2) and finite(v2)) then return end
    -- At zoom 1 the entire stitched world fits. Allow space around all sectors.
    local span = math.max(math.abs(u2 - u1), math.abs(v2 - v1))
    return span > 0 and safeMapCall(api.ShowWorld,(u1 + u2) / 2, (v1 + v2) / 2, math.max(1, .8 / span)) == true
end

local function focusBaseMap(map, canvas, view, bounds)
    if not (map.GetScaleForMinZoom and map.GetScaleForMaxZoom and map.InstantPanAndZoom) then return end
    local left, top, right, bottom = unpack(bounds)
    local minimum, maximum = map:GetScaleForMinZoom(), map:GetScaleForMaxZoom()
    if not (finite(minimum) and finite(maximum) and minimum > 0 and maximum >= minimum) then return end
    local scale = math.min(.8 * view:GetWidth() / (canvas:GetWidth() * (right - left)),
        .8 * view:GetHeight() / (canvas:GetHeight() * (bottom - top)))
    map:InstantPanAndZoom(math.max(minimum, math.min(maximum, scale)),
        (left + right) / 2, (top + bottom) / 2, true)
end

function navigation.mapAction(prepare, report)
    local request
    local updater = CreateFrame("Frame")
    updater:Hide()

    local function finish()
        request = nil
        updater:Hide()
    end

    local function fail(message)
        local clearFocus = request.clearFocus
        finish()
        if clearFocus then clearFocus() end
        report("Ir al mapa", message)
    end

    local function update(elapsed)
        local map = WorldMapFrame
        request.remaining = request.remaining - elapsed
        if not (map and map:IsShown()) then
            if request.seen then return finish() end
            if map and map ~= request.opened then
                request.opened = map
                showWorldMap()
            end
        else
            request.seen = true
            local canvas = map.GetCanvas and map:GetCanvas()
            local view = map.ScrollContainer or map
            if map.GetMapID and canvas and canvas:GetWidth() > 0 and canvas:GetHeight() > 0
                and view:GetWidth() > 0 and view:GetHeight() > 0 then
                local spot = request.spot
                if not request.bounds then
                    local setFocus = prepare()
                    if setFocus then
                        request.clearFocus = setFocus
                        request.bounds = setFocus(spot, request.area, request.point) or {0, 0, 1, 1}
                    end
                end
                if request.bounds then
                    if focusOpenMap(spot, request.bounds) then return finish() end
                    if map:GetMapID() == spot.map then
                        focusBaseMap(map, canvas, view, request.bounds)
                        return finish()
                    end
                    if map.SetMapID and not request.mapSet then
                        request.mapSet = true
                        map:SetMapID(spot.map)
                    end
                end
            end
        end
        if request.remaining <= 0 then fail("No se pudo abrir el mapa de ese farmeo.") end
    end

    updater:SetScript("OnUpdate", function(_, elapsed)
        local ok, err = pcall(update, elapsed)
        if not ok then fail(err) end
    end)

    return function(spot, area, point)
        if not (finite(spot.map) and spot.map > 0) then
            report("Ir al mapa", "Este farmeo no tiene un mapa asociado.")
            return
        end
        if type(point) ~= "table" or not (finite(point[1]) and point[1] >= 0 and point[1] <= 1
            and finite(point[2]) and point[2] >= 0 and point[2] <= 1) then point = nil end
        request = {spot = spot, area = area, point = point, remaining = 2}
        local ok, err = pcall(showWorldMap)
        if not ok then return fail(err) end
        request.opened = WorldMapFrame
        request.seen = request.opened and request.opened:IsShown()
        updater:Show()
    end
end

local function measuredPace(sessions, character, level)
    if not character then return end
    local seconds, kills, recovery, count = 0, 0, 0, 0
    for _, session in ipairs(sessions or {}) do
        local sample = session.combat
        if session.manual ~= false and type(sample) == "table" and sample.character == character and sample.level == level
            and finite(session.seconds) and session.seconds > 0
            and finite(sample.kills) and sample.kills >= 0 and sample.kills % 1 == 0
            and finite(sample.recovery) and sample.recovery >= 0 and sample.recovery < session.seconds then
            seconds = seconds + session.seconds
            kills = kills + sample.kills
            recovery = recovery + sample.recovery
            count = count + 1
        end
    end
    if count > 0 then
        return kills * 3600 / seconds, recovery / seconds, count
    end
end

local function estimatedPace(reference, margin)
    -- The reference is a ceiling for the estimate. The upper enemy level avoids assuming an easy mix.
    local deficit = math.max(0, 6 - margin)
    local activePace = reference / (1 + .075 * deficit + .04 * math.max(0, 4 - margin) ^ 2)
    local recovery = math.min(.65, .02 + .025 * deficit + .025 * math.max(0, 3 - margin) ^ 2)
    return activePace * (1 - recovery), recovery
end

function navigation.rank(spots, levels, level, itemLevel, class, estimate, sessions, character, personalRate,
    includeProfessions, isCrowded, professionStatus)
    local results, unscored = {}, {}
    for index, spot in ipairs(spots) do
        local enemies = levels[spot.id]
        local areas = enemies and enemies.areas
        local firstArea, lastArea = areas and 1 or 0, areas and #areas or 0
        if firstArea == 0 then firstArea, lastArea = 0, 0 end
        local minimum = spot.minLevel or 0
        local value = estimate(spot)
        local model = value and value.model
        local hasPersonal, personalGPH, personalCount, personalSeconds
        -- The session identifies the route, not any one sector.
        if personalRate and firstArea == 0 then
            personalGPH, personalCount, personalSeconds = personalRate(spot, level, class)
            hasPersonal = finite(personalGPH) and personalGPH >= 0 and personalCount and personalCount > 0
        end
        local requiresProfession = spot.profession or model and model.skinning
        local professionFit = not requiresProfession or not includeProfessions or not professionStatus
            or professionStatus(spot.profession or "desuello") ~= false
        if not spot.materialOnly and minimum <= level and (includeProfessions or not requiresProfession)
            and professionFit
            and not (spot.groupSuggested or spot.entranceNames or spot.elite)
            and not (enemies and enemies.elite)
            and (not spot.recommendedClass or spot.recommendedClass == class)
            and (not spot.minItemLevel or itemLevel and itemLevel >= spot.minItemLevel) then
            for areaIndex = firstArea, lastArea do
                local area = areaIndex > 0 and areas[areaIndex]
                local areaMinimum = area and area.min or (spot.areaMinLevels and spot.areaMinLevels[areaIndex]) or minimum
                local areaEnemies = area or enemies
                if areaMinimum <= level then
                    local entry = {index = index, spot = spot, enemies = areaEnemies, value = value,
                        areaIndex = areaIndex > 0 and areaIndex or nil, areaName = area and area.name,
                        requirement = requiresProfession, sample = model and model.sample,
                        source = model and model.source, classic = model and model.classic or enemies and enemies.historical}
                    entry.professionUnknown = requiresProfession and includeProfessions and professionStatus
                        and professionStatus(spot.profession or "desuello") == nil
                    entry.crowded = isCrowded and isCrowded(spot.id) or false
                    local reference = model and model.pace
                    local modelValue = model and (value.copper + value.vendor + value.auction)
                    local hasLevels = areaEnemies and finite(areaEnemies.min) and finite(areaEnemies.max)
                        and areaEnemies.min > 0 and areaEnemies.max >= areaEnemies.min
                    local hasReference = finite(reference) and reference > 0
                    local hasLoot = finite(modelValue) and modelValue > 0
                    if hasPersonal then
                        entry.total, entry.personal, entry.sessions, entry.personalSeconds = personalGPH, true, personalCount, personalSeconds
                        entry.difficulty = false
                        results[#results + 1] = entry
                    elseif hasLevels and hasReference and hasLoot then
                        local margin = level - areaEnemies.max
                        local pace, recovery = estimatedPace(reference, margin)
                        entry.pace, entry.recovery = pace, recovery
                        entry.total = modelValue / reference * pace
                        entry.difficulty = margin <= 1
                        results[#results + 1] = entry
                    else
                        local loot = not model and "Sin muestra de botín"
                            or not hasReference and "Ritmo de referencia pendiente"
                            or not hasLoot and "Valor del botín pendiente"
                        if not hasLevels then entry.reason = "Nivel enemigo sin confirmar" end
                        if loot then entry.reason = entry.reason and (entry.reason .. " · " .. loot) or loot end
                        unscored[#unscored + 1] = entry
                    end
                end
            end
        end
    end
    table.sort(results, function(a, b)
        if a.crowded ~= b.crowded then return not a.crowded end
        if a.total ~= b.total then return a.total > b.total end
        return a.index < b.index
    end)
    local ranked = #results
    for _, entry in ipairs(unscored) do results[#results + 1] = entry end
    return results, ranked
end

-- Journal values are snapshots, not live Auctionator quotes.
local function journalLoot(entry)
    local list = {}
    for key, item in pairs(type(entry.loot) == "table" and entry.loot or {}) do
        if type(item) == "table" and finite(item.quantity) and item.quantity > 0 then
            local name = type(item.link) == "string" and item.link:match("|h%[([^%]]+)%]|h")
            local value = finite(item.totalCopper) and math.max(0, item.totalCopper) or 0
            list[#list + 1] = {name = name or (item.itemID and ("Objeto #" .. item.itemID) or "Objeto sin nombre"),
                key = tostring(key), value = value, quantity = item.quantity, source = item.source}
        end
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return list
end

local function journalMoney(value)
    local copper = finite(value) and math.max(0, math.floor(value)) or 0
    return ("%d o %02d p %02d c"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

function navigation.setup(spots, ui, actions)
    local panel, label, button, guard = ui.panel, ui.label, ui.button, ui.guard
        local top, menu, minimapButton, help, journal, renderJournal

    local function playerLevel()
        return math.max(1, UnitLevel("player") or 1)
    end

    local function buildTop()
        top = panel(UIParent, 480, 492, "TuFarmeoForeverTop")
        top:SetPoint("CENTER", 0, 38)
        top:SetFrameStrata("DIALOG")
        top:EnableMouse(true)
        top:Hide()
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = top:GetName() end

        label(top, "GameFontNormalLarge", 18, -16, 330):SetText("Top farmeos")
        local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        close:SetScript("OnClick", function() top:Hide() end)

        label(top, "GameFontHighlight", 18, -57, 46):SetText("Nivel")
        local levelBox = CreateFrame("EditBox", nil, top, "InputBoxTemplate")
        levelBox:SetSize(43, 22)
        levelBox:SetPoint("TOPLEFT", 68, -51)
        levelBox:SetAutoFocus(false)
        levelBox:SetMaxLetters(2)
        levelBox:SetNumeric(true)

        label(top, "GameFontHighlightSmall", 295, -57, 168):SetText("Izq. mapa · Der. ficha")
        local source = label(top, "GameFontHighlightSmall", 18, -88, 444)
        source:SetTextColor(.72, .68, .60)
        local footer = label(top, "GameFontHighlightSmall", 135, -469, 210)
        footer:SetJustifyH("CENTER")

        local rows, results = {}, {}
        local level, page, followPlayer, includeProfessions = playerLevel(), 1, true, false
        local ranked, marketRevision, sessionRevision
        local prev, nextPage
        local function render()
            local pages = math.max(1, math.ceil(#results / pageSize))
            page = math.min(page, pages)
            prev:SetEnabled(page > 1)
            nextPage:SetEnabled(page < pages)
            footer:SetText(#results > 0 and ("%d / %d · %d con oro/h · %d sin datos"):format(
                page, pages, ranked, #results - ranked) or "")
            for i, row in ipairs(rows) do
                if row.entry then hover.hide(row) end
                local rank = (page - 1) * pageSize + i
                local entry = results[rank]
                row.entry = entry
                row:SetShown(entry ~= nil)
                if entry then
                    row.title:SetText(entry.spot.name .. (entry.areaName and (" · " .. entry.areaName) or ""))
                    if entry.total then
                        local enemies = entry.enemies
                        local range = enemies and enemies.min and enemies.max and (enemies.min == enemies.max and tostring(enemies.max)
                            or ("%d–%d"):format(enemies.min, enemies.max)) or "sin confirmar"
                        local tags = (entry.value and entry.value.model and entry.value.model.classic or enemies and enemies.historical) and " · Ref. Classic" or ""
                        if entry.value and entry.value.missing > 0 then tags = tags .. " · Botín parcial" end
                        if entry.difficulty then tags = tags .. " · Combate exigente" end
                        if entry.crowded then tags = tags .. " · Marcado concurrido" end
                        if entry.requirement then tags = tags .. " · Profesión" end
                        if entry.professionUnknown then tags = tags .. " sin verificar" end
                        local basis = entry.personal and ("Tu dato · %d sesiones / %.0f min"):format(entry.sessions, (entry.personalSeconds or 0) / 60)
                            or entry.sessions and ("Ritmo medido (%d)"):format(entry.sessions) or "Ritmo estimado"
                        row.number:SetText(tostring(rank))
                        row.sub:SetText(("Enemigos Nv. %s%s · %s"):format(range, tags, entry.spot.zone))
                        row.combat:SetText(entry.personal and basis or (("%s · %.0f bajas/h efectivas · %.0f%% recuperación"):format(
                            basis, entry.pace, entry.recovery * 100)))
                        row.amount:SetText((entry.personal and "● " or "~") .. ("%.2f oro/h"):format(entry.total))
                    else
                        row.number:SetText("—")
                        row.sub:SetText(entry.spot.zone)
                        row.combat:SetText(entry.reason)
                        row.amount:SetText("Sin oro/h")
                    end
                end
            end
        end

        local empty = label(top, "GameFontHighlight", 18, -167, 444)
        empty:SetJustifyH("CENTER")
        local function refresh()
            local itemLevel
            if GetAverageItemLevel then local _, equipped = GetAverageItemLevel(); itemLevel = equipped end
            local _, class = UnitClass("player")
            local sessions, character, currentSessionRevision = actions.combatHistory()
            results, ranked = navigation.rank(spots, _G.TuFarmeoForeverCombatLevels or {}, level, itemLevel, class,
                market.estimate, sessions, character, actions.personalRate, includeProfessions,
                actions.isCrowded, actions.professionStatus)
            marketRevision, sessionRevision = market.revision, currentSessionRevision
            source:SetText((market.auctionatorAvailable() and "Estimación con Auctionator neto" or "Estimación con precio de vendedor")
                .. (includeProfessions and " · rutas con profesión" or " · solo rutas sin profesión"))
            empty:SetText("No hay farmeos en solitario que cumplan los requisitos.")
            empty:SetShown(#results == 0)
            render()
        end

        local function setLevel(value)
            level = math.max(1, math.min(60, value))
            page = 1
            levelBox:SetText(tostring(level))
            refresh()
        end
        local function applyLevel()
            local requested = tonumber(levelBox:GetText())
            if requested then
                followPlayer = false
                setLevel(requested)
            else
                levelBox:SetText(tostring(level))
            end
            levelBox:ClearFocus()
        end
        button(top, "Aplicar", 70, 123, 418, applyLevel)
        button(top, "Mi nivel", 80, 199, 418, function()
            followPlayer = true
            levelBox:ClearFocus()
            setLevel(playerLevel())
        end)
        local professionButton
        professionButton = button(top, "Prof.: No", 72, 286, 418, function()
            includeProfessions = not includeProfessions
            professionButton:SetText(includeProfessions and "Prof.: Sí" or "Prof.: No")
            page = 1; refresh()
        end)
        levelBox:SetScript("OnEnterPressed", guard("Nivel de Top farmeos", applyLevel))
        levelBox:SetScript("OnEscapePressed", function(box)
            box:SetText(tostring(level))
            box:ClearFocus()
        end)
        prev = button(top, "Anterior", 92, 18, 11, function() page = page - 1; render() end)
        nextPage = button(top, "Siguiente", 92, 370, 11, function() page = page + 1; render() end)

        for i = 1, pageSize do
            local row = CreateFrame("Button", nil, top)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetSize(444, 50)
            row:SetPoint("TOPLEFT", 18, -109 - (i - 1) * 55)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(.28, .20, .10, i % 2 == 0 and .40 or .24)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(.79, .56, .23, .21)
            row.number = label(row, "GameFontNormal", 7, -13, 24)
            row.title = label(row, "GameFontHighlight", 33, -5, 293)
            row.title:SetMaxLines(1)
            row.sub = label(row, "GameFontHighlightSmall", 33, -20, 402)
            row.sub:SetMaxLines(1)
            row.sub:SetTextColor(.74, .70, .63)
            row.combat = label(row, "GameFontHighlightSmall", 33, -34, 402)
            row.combat:SetMaxLines(1)
            row.amount = label(row, "GameFontNormal", 329, -7, 106)
            row.amount:SetJustifyH("RIGHT")
            row:SetScript("OnEnter", guard("Detalle de Top farmeos", function()
                if not row.entry then return end
                local _, measured = actions.rate(row.entry.spot)
                hover.show(row, row.entry.spot, nil, measured)
            end))
            row:SetScript("OnLeave", function() hover.hide(row) end)
            row:SetScript("OnClick", guard("Abrir farmeo", function(_, mouseButton)
                if not row.entry then return end
                top:Hide()
                if mouseButton == "LeftButton" then
                    actions.map(row.entry.spot, row.entry.areaIndex)
                elseif mouseButton == "RightButton" then
                    actions.select(row.entry.index)
                end
            end))
            rows[i] = row
        end

        local elapsed = 0
        top:SetScript("OnUpdate", guard("Actualizar Top farmeos", function(_, delta)
            elapsed = elapsed + delta
            if elapsed < .35 then return end
            elapsed = 0
            local current = playerLevel()
            local _, _, currentSessionRevision = actions.combatHistory()
            if followPlayer and current ~= level and not levelBox:HasFocus() then
                setLevel(current)
            elseif marketRevision ~= market.revision or sessionRevision ~= currentSessionRevision then
                refresh()
            end
        end))
        top:SetScript("OnHide", function()
            levelBox:ClearFocus()
            for _, row in ipairs(rows) do hover.hide(row) end
        end)
        top:SetScript("OnShow", guard("Abrir Top farmeos", function()
            followPlayer = true
            setLevel(playerLevel())
        end))
    end

    local function showTop()
        if menu then menu:Hide() end
        if help then help:Hide() end
        actions.closeSearch()
        if not top then buildTop() end
        top:Show()
    end

    local function showHelp()
        if menu then menu:Hide() end
        if top then top:Hide() end
        actions.closeSearch()
        if not help then
            help = panel(UIParent, 350, 268, "TuFarmeoForeverHelp")
            help:SetPoint("CENTER", 0, 30)
            help:SetFrameStrata("DIALOG")
            help:EnableMouse(true)
            help:SetClampedToScreen(true)
            if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = help:GetName() end

            label(help, "GameFontNormalLarge", 16, -16, 292):SetText("Cómo empezar")
            local close = CreateFrame("Button", nil, help, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            local intro = label(help, "GameFontHighlight", 16, -50, 318)
            intro:SetText("Encuentra un lugar adecuado, revisa el mapa y mide el botín real de tu personaje.")
            intro:SetSpacing(3)
            local steps = label(help, "GameFontHighlightSmall", 16, -93, 318)
            steps:SetText("|cffffd15c1. Elige|r  Abre Top farmeos para ver opciones acordes a tu nivel.\n\n"
                .. "|cffffd15c2. Llega|r  Haz clic en una fila para centrar el mapa en la zona.\n\n"
                .. "|cffffd15c3. Mide|r  En el HUD, pulsa Iniciar antes de farmear. El botín propio y las monedas se registran automáticamente.\n\n"
                .. "|cffffd15c4. Compara|r  Detén la sesión para guardar el resultado. Auctionator aporta cotizaciones recientes; sin precio disponible se usa el valor de vendedor.")
            steps:SetSpacing(2)
            button(help, "Top farmeos", 112, 16, 14, showTop)
            button(help, "Cerrar", 82, 250, 14, function() help:Hide() end)
        end
        help:Show()
    end

    local function showJournal()
        if menu then menu:Hide() end
        if not journal then
            journal = panel(UIParent, 420, 448, "TuFarmeoForeverJournal")
            journal:SetPoint("CENTER", 0, 24); journal:SetFrameStrata("DIALOG"); journal:EnableMouse(true)
            journal:SetClampedToScreen(true)
            if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = journal:GetName() end
            label(journal, "GameFontNormalLarge", 16, -16, 340):SetText("Tus últimas sesiones")
            local close = CreateFrame("Button", nil, journal, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            local detailTitle = label(journal, "GameFontNormal", 16, -319, 385)
            detailTitle:SetMaxLines(1)
            local detail = label(journal, "GameFontHighlightSmall", 16, -343, 385)
            detail:SetMaxLines(5)
            detail:SetSpacing(3)
            local selectedRow
            local function showLoot(row)
                if selectedRow then selectedRow:UnlockHighlight() end
                selectedRow = row and row.record and row or nil
                if selectedRow then selectedRow:LockHighlight() end
                local record = row and row.record
                if not record then
                    detailTitle:SetText("Botín guardado")
                    detail:SetText("Todavía no hay sesiones guardadas.")
                    return
                end
                local entry, lines = record.entry, {}
                detailTitle:SetText("Botín guardado · " .. row.spotName)
                lines[1] = "Monedas recogidas: " .. journalMoney(entry.coinsCopper)
                local loot = journalLoot(entry)
                if #loot == 0 then lines[2] = "Sin detalle de objetos para esta sesión." end
                for i = 1, math.min(3, #loot) do
                    local item = loot[i]
                    local source = item.source == "Auctionator" and " (subasta neta estimada)"
                        or item.source == "vendedor" and " (vendedor)" or ""
                    local value = item.value > 0 and (journalMoney(item.value) .. source) or "sin valorar"
                    lines[#lines + 1] = ("%d × %s · %s"):format(item.quantity, item.name, value)
                end
                if #loot > 3 then lines[#lines + 1] = #loot == 4 and "Y 1 tipo más" or ("Y %d tipos más"):format(#loot - 3) end
                detail:SetText(table.concat(lines, "\n"))
            end
            local rows = {}
            for i = 1, 8 do
                local row = CreateFrame("Button", nil, journal)
                row:SetSize(388, 32)
                row:SetPoint("TOPLEFT", 16, -47 - (i - 1) * 32)
                row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
                row.text = label(row, "GameFontHighlightSmall", 2, -1, 384)
                row.text:SetMaxLines(2)
                row:SetScript("OnClick", guard("Ver botín de sesión", showLoot))
                rows[i] = row
            end
            renderJournal = guard("Historial", function()
                local history = actions.history and actions.history() or {}
                for i, row in ipairs(rows) do
                    local record = history[i]
                    row.record = record
                    if record then
                        local entry = record.entry
                        row.spotName = record.spotID
                        for _, candidate in ipairs(spots) do
                            if candidate.id == record.spotID then row.spotName = candidate.name; break end
                        end
                        local total = (entry.coinsCopper or 0) + (entry.vendorCopper or 0) + (entry.auctionNetCopper or 0)
                        local seconds = entry.seconds or 0
                        local perHour = seconds > 0 and total * 3600 / seconds / 10000 or 0
                        local dateText = entry.capturedAt and date("%d/%m %H:%M", entry.capturedAt) or "Fecha n/d"
                        row.text:SetText(("|cffffd15c%s|r · %s\n%s · %d:%02d · %.2f oro/h · %d muertes"):format(
                            dateText, row.spotName, entry.level and ("Nv. " .. entry.level) or "Nv. n/d",
                            math.floor(seconds / 60), seconds % 60, perHour, entry.deaths or 0))
                    end
                    row:SetShown(record ~= nil)
                end
                showLoot(rows[1])
            end)
            journal:SetScript("OnShow", renderJournal)
            journal:Hide()
        end
        if top then top:Hide() end
        if journal:IsShown() then renderJournal() else journal:Show() end
    end

    local function addMinimapButton()
        if minimapButton then return true end
        if not Minimap then return false end
        minimapButton = CreateFrame("Button", "TuFarmeoForeverMinimapButton", Minimap)
        minimapButton:SetSize(32, 32)
        minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
        minimapButton:SetPoint("CENTER", Minimap, "BOTTOMRIGHT", -18, 22)
        minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local field = minimapButton:CreateTexture(nil, "BACKGROUND")
        field:SetSize(24, 24)
        field:SetPoint("CENTER")
        field:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
        field:SetVertexColor(.23, .17, .10)
        local coin = minimapButton:CreateTexture(nil, "ARTWORK")
        coin:SetSize(19, 19)
        coin:SetPoint("CENTER")
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        local rim = minimapButton:CreateTexture(nil, "OVERLAY")
        rim:SetSize(54, 54)
        rim:SetPoint("TOPLEFT")
        rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

        menu = panel(UIParent, 184, 211)
        menu:SetFrameStrata("DIALOG")
        menu:EnableMouse(true)
        menu:SetClampedToScreen(true)
        menu:SetPoint("TOPRIGHT", minimapButton, "BOTTOMLEFT", 2, 2)
        menu:Hide()
        label(menu, "GameFontNormal", 13, -11, 158):SetText("Tu Farmeo Forever")
        button(menu, "Materiales", 160, 12, 152, function()
            menu:Hide(); if help then help:Hide() end; if top then top:Hide() end
            actions.materials()
        end)
        button(menu, "Top farmeos", 160, 12, 124, showTop)
        button(menu, "Buscar farmeos", 160, 12, 96, function()
            menu:Hide()
            if help then help:Hide() end
            if top then top:Hide() end
            actions.search()
        end)
        button(menu, "Sesión de farmeo", 160, 12, 68, function()
            menu:Hide()
            if help then help:Hide() end
            if top then top:Hide() end
            actions.session()
        end)
        button(menu, "Historial", 160, 12, 40, showJournal)
        button(menu, "Cómo empezar", 160, 12, 12, showHelp)
        minimapButton:SetScript("OnClick", guard("Menú del minimapa", function()
            if GameTooltip:IsOwned(minimapButton) then GameTooltip:Hide() end
            menu:SetShown(not menu:IsShown())
        end))
        minimapButton:SetScript("OnHide", function() menu:Hide() end)
        minimapButton:SetScript("OnEnter", function(self)
            if menu:IsShown() then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Tu Farmeo Forever", 1, .78, .42)
            GameTooltip:AddLine("Clic para abrir el menú", .84, .82, .77)
            GameTooltip:Show()
        end)
        minimapButton:SetScript("OnLeave", function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        return true
    end

    return showTop, addMinimapButton, showHelp, showJournal
end
