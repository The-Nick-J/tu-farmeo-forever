local _, addon = ...
local navigation = {}
addon.navigation = navigation

local market, hover = addon.market, addon.hover
local pageSize = 6

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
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

local function focusOpenMap(spot, bounds)
    local api = _G.OpenMapAPI
    if not (api and api.IsStitched and api.IsStitched()
        and api.WorldFromMap and api.MapFromWorld and api.ShowWorld) then return end
    local left, top, right, bottom = unpack(bounds)
    local u1, v1 = api.WorldFromMap(spot.map, left, top)
    local u2, v2 = api.WorldFromMap(spot.map, right, bottom)
    if not (finite(u1) and finite(v1) and finite(u2) and finite(v2)) then return end
    -- At zoom 1 the entire stitched world fits. Allow space around all sectors.
    local span = math.max(math.abs(u2 - u1), math.abs(v2 - v1))
    return span > 0 and api.ShowWorld((u1 + u2) / 2, (v1 + v2) / 2, math.max(1, .8 / span))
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
                        request.bounds = setFocus(spot) or {0, 0, 1, 1}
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

    return function(spot)
        if not (finite(spot.map) and spot.map > 0) then
            report("Ir al mapa", "Este farmeo no tiene un mapa asociado.")
            return
        end
        request = {spot = spot, remaining = 2}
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

function navigation.rank(spots, levels, level, itemLevel, class, estimate, sessions, character)
    local results, unscored = {}, {}
    for index, spot in ipairs(spots) do
        local enemies = levels[spot.id]
        local minimum = spot.minLevel or 0
        for _, areaLevel in pairs(spot.areaMinLevels or {}) do
            minimum = math.max(minimum, areaLevel)
        end
        if minimum <= level and not (spot.groupSuggested or spot.entranceNames or spot.profession or spot.elite)
            and not (enemies and enemies.elite)
            and (not spot.recommendedClass or spot.recommendedClass == class)
            and (not spot.minItemLevel or itemLevel and itemLevel >= spot.minItemLevel) then
            local value = estimate(spot)
            local model = value and value.model
            if not (model and model.skinning) then
                local entry = {index = index, spot = spot, enemies = enemies, value = value}
                local reference = model and model.pace
                local total = model and (value.copper + value.vendor + value.auction)
                local hasLevels = enemies and finite(enemies.min) and finite(enemies.max)
                    and enemies.min > 0 and enemies.max >= enemies.min
                local hasReference = finite(reference) and reference > 0
                local hasLoot = finite(total) and total > 0
                if hasLevels and hasReference and hasLoot then
                    local margin = level - enemies.max
                    local pace, recovery, count = measuredPace(sessions and sessions[spot.id], character, level)
                    if not pace then pace, recovery = estimatedPace(reference, margin) end
                    entry.pace, entry.recovery, entry.sessions = pace, recovery, count
                    entry.total = total / reference * pace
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
    table.sort(results, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.index < b.index
    end)
    local ranked = #results
    for _, entry in ipairs(unscored) do results[#results + 1] = entry end
    return results, ranked
end

function navigation.setup(spots, ui, actions)
    local panel, label, button, guard = ui.panel, ui.label, ui.button, ui.guard
    local top, menu, minimapButton, help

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
        local level, page, followPlayer = playerLevel(), 1, true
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
                    row.title:SetText(entry.spot.name)
                    if entry.total then
                        local enemies = entry.enemies
                        local range = enemies.min == enemies.max and tostring(enemies.max)
                            or ("%d–%d"):format(enemies.min, enemies.max)
                        local tags = (entry.value.model.classic or enemies.historical) and " · Ref. Classic" or ""
                        if entry.value.missing > 0 then tags = tags .. " · Botín parcial" end
                        if entry.difficulty then tags = tags .. " · Combate exigente" end
                        local basis = entry.sessions and ("Ritmo medido (%d)"):format(entry.sessions) or "Ritmo estimado"
                        row.number:SetText(tostring(rank))
                        row.sub:SetText(("Enemigos Nv. %s%s · %s"):format(range, tags, entry.spot.zone))
                        row.combat:SetText(("%s · %.0f bajas/h efectivas · %.0f%% recuperación"):format(
                            basis, entry.pace, entry.recovery * 100))
                        row.amount:SetText(("~%.2f oro/h"):format(entry.total))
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
                market.estimate, sessions, character)
            marketRevision, sessionRevision = market.revision, currentSessionRevision
            source:SetText(market.auctionatorAvailable() and "Oro/h efectivo · monedas, vendedor y Auctionator neto"
                or "Oro/h efectivo · monedas y vendedor")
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
                    actions.map(row.entry.spot)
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

        menu = panel(UIParent, 184, 155)
        menu:SetFrameStrata("DIALOG")
        menu:EnableMouse(true)
        menu:SetClampedToScreen(true)
        menu:SetPoint("TOPRIGHT", minimapButton, "BOTTOMLEFT", 2, 2)
        menu:Hide()
        label(menu, "GameFontNormal", 13, -11, 158):SetText("Tu Farmeo Forever")
        button(menu, "Top farmeos", 160, 12, 96, showTop)
        button(menu, "Buscar farmeos", 160, 12, 68, function()
            menu:Hide()
            if help then help:Hide() end
            if top then top:Hide() end
            actions.search()
        end)
        button(menu, "Sesión de farmeo", 160, 12, 40, function()
            menu:Hide()
            if help then help:Hide() end
            if top then top:Hide() end
            actions.session()
        end)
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

    return showTop, addMinimapButton, showHelp
end
