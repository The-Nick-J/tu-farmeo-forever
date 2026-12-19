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
                    request.setFocus = request.setFocus or prepare()
                    if request.setFocus then
                        -- A ready route without map geometry can still show its zone.
                        local bounds = request.setFocus(spot, request.area, request.point) or {0, 0, 1, 1}
                        if type(bounds) == "table" and finite(bounds[1]) and finite(bounds[2])
                            and finite(bounds[3]) and finite(bounds[4])
                            and bounds[3] > bounds[1] and bounds[4] > bounds[2] then
                            request.bounds, request.clearFocus = bounds, request.setFocus
                        end
                    end
                end
                if request.bounds then
                    if focusOpenMap(spot, request.bounds) then return finish() end
                    if map:GetMapID() == spot.map then
                        request.mapReadyFrames = (request.mapReadyFrames or 0) + 1
                        if request.mapReadyFrames >= 2 then
                            focusBaseMap(map, canvas, view, request.bounds)
                            return finish()
                        end
                    else
                        request.mapReadyFrames = 0
                        local now = GetTime()
                        if map.SetMapID and (not request.mapSetAt or now - request.mapSetAt > .5) then
                            request.mapSetAt = now
                            map:SetMapID(spot.map)
                        end
                    end
                end
            end
        end
        if request.remaining <= 0 then fail("No se pudo centrar el mapa en ese farmeo.") end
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
        request = {spot = spot, area = area, point = point, remaining = 5}
        local ok, err = pcall(showWorldMap)
        if not ok then return fail(err) end
        request.opened = WorldMapFrame
        request.seen = request.opened and request.opened:IsShown()
        updater:Show()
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
    local starterLimit = addon.access and addon.access.starter and (addon.access.limit or 20)
    for index, spot in ipairs(spots) do
        local enemies = levels[spot.id]
        local areas = enemies and enemies.areas
        local firstArea, lastArea = areas and 1 or 0, areas and #areas or 0
        if firstArea == 0 then firstArea, lastArea = 0, 0 end
        local minimum = spot.minLevel or 0
        local visible = not spot.materialOnly and minimum <= level and (not starterLimit or minimum <= starterLimit)
        local routeValue = visible and estimate(spot) or nil
        local routeModel = routeValue and routeValue.model
        local requiresProfession = spot.profession or routeModel and routeModel.skinning
        local professionFit = not requiresProfession or not includeProfessions or not professionStatus
            or professionStatus(spot.profession or "desuello") ~= false
        if visible and (includeProfessions or not requiresProfession)
            and professionFit
            and not (spot.groupSuggested or spot.entranceNames or spot.elite)
            and not (enemies and enemies.elite)
            and (not spot.recommendedClass or spot.recommendedClass == class)
            and (not spot.minItemLevel or itemLevel and itemLevel >= spot.minItemLevel) then
            -- Personal history belongs to the route, never to an arbitrary sector.
            local personalGPH, personalCount, personalSeconds
            if personalRate and firstArea == 0 then
                personalGPH, personalCount, personalSeconds = personalRate(spot, level, class)
            end
            local hasPersonal = finite(personalGPH) and personalGPH >= 0 and finite(personalCount)
                and personalCount > 0 and finite(personalSeconds) and personalSeconds > 0
            for areaIndex = firstArea, lastArea do
                local area = areaIndex > 0 and areas[areaIndex]
                local areaMinimum = area and area.min or (spot.areaMinLevels and spot.areaMinLevels[areaIndex]) or minimum
                local areaEnemies = area or enemies
                if areaMinimum <= level and (not starterLimit or areaMinimum <= starterLimit) then
                    local value = area and routeModel and routeModel.areas and estimate(spot, areaIndex) or routeValue
                    local model = value and value.model
                    local entry = {index = index, spot = spot, enemies = areaEnemies, value = value,
                        areaIndex = areaIndex > 0 and areaIndex or nil, areaName = area and area.name,
                        requirement = requiresProfession, sample = model and (model.opened or model.sample),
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
                        entry.preliminary = personalSeconds < 300
                        -- Compare gold/h inside each evidence band. A short or empty
                        -- run must not displace every established route by default.
                        entry.evidenceRank = personalGPH == 0 and 0 or (entry.preliminary and 1 or 2)
                        entry.difficulty = hasLevels and level - areaEnemies.max <= 1
                        results[#results + 1] = entry
                    elseif hasLevels and hasReference and hasLoot then
                        local margin = level - areaEnemies.max
                        local pace, recovery = estimatedPace(reference, margin)
                        entry.pace, entry.recovery = pace, recovery
                        entry.total = modelValue / reference * pace
                        local sample = entry.sample
                        entry.unverified = not finite(sample) or sample <= 0
                        entry.evidenceRank = entry.unverified and 0 or (sample >= 30 and 2 or 1)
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
        if a.evidenceRank ~= b.evidenceRank then return a.evidenceRank > b.evidenceRank end
        if a.total ~= b.total then return a.total > b.total end
        if a.index == b.index then return (a.areaIndex or 0) < (b.areaIndex or 0) end
        return a.index < b.index
    end)
    local ranked = #results
    for _, entry in ipairs(unscored) do results[#results + 1] = entry end
    return results, ranked
end

-- Filter the already ranked results without recalculating AH data while typing.
function navigation.filterTop(entries, query, ratedOnly, evidence)
    local normalize = addon.catalog.normalize
    local words, filtered, rated = {}, {}, 0
    local counts = {all = 0, personal = 0, estimate = 0}
    for word in normalize(query):gmatch("%S+") do words[#words+1] = word end
    for _, entry in ipairs(entries) do
        local match = entry.total ~= nil or not ratedOnly
        if match and #words > 0 then
            local spot = entry.spot
            local text = normalize(table.concat({spot.name, spot.zone or "", entry.areaName or "",
                spot.target or "", spot.loot or "", spot.keywords or ""}, " "))
            for _, word in ipairs(words) do
                if not text:find(word, 1, true) then match = false; break end
            end
        end
        if match then
            local kind = entry.total ~= nil and (entry.personal and "personal" or "estimate")
            counts.all = counts.all + 1
            if kind then counts[kind] = counts[kind] + 1 end
            if not evidence or evidence == "all" or kind == evidence then
                filtered[#filtered+1] = entry
                if kind then rated = rated + 1 end
            end
        end
    end
    return filtered, rated, #words > 0, counts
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
    local function unit(n, kind)
        return ("%d|TInterface\\MoneyFrame\\UI-%sIcon:12:12:1:0|t"):format(n, kind)
    end
    local parts = {}
    if copper >= 10000 then parts[#parts + 1] = unit(math.floor(copper / 10000), "Gold") end
    if copper >= 100 then parts[#parts + 1] = unit(math.floor(copper / 100) % 100, "Silver") end
    if copper % 100 > 0 or copper == 0 then parts[#parts + 1] = unit(copper % 100, "Copper") end
    return table.concat(parts, "  ")
end

local function badge(parent, key, fallback, x, y, size)
    if addon.icon and addon.icons and addon.icons[key] then return addon.icon(parent, key, x, y, size) end
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetSize(size, size)
    texture:SetPoint("TOPLEFT", x, -y)
    texture:SetTexture(addon.icons and addon.icons[key] or ("Interface\\Icons\\" .. fallback))
    return texture
end

local function accent(parent, x, y, width, height, r, g, b)
    local texture = parent:CreateTexture(nil, "ARTWORK")
    texture:SetSize(width, height)
    texture:SetPoint("TOPLEFT", x, -y)
    texture:SetColorTexture(r, g, b, 1)
    return texture
end

function navigation.setup(spots, ui, actions)
    local panel, label, button, guard = ui.panel, ui.label, ui.button, ui.guard
    local top, menu, minimapButton, help, journal, renderJournal
    local topWidth, topHeight, bridgeSpace = 554, 614, 62
    local showTop, setTopQuery, refreshTop
    local topExpanded, resumeTop
    local function fitTop()
        local height = topExpanded and topHeight + bridgeSpace or topHeight
        local scale = math.min(1, (UIParent:GetWidth()-16)/topWidth, (UIParent:GetHeight()-16)/height)
        if scale > 0 then top:SetScale(scale) end
    end

    local function playerLevel()
        return math.max(1, UnitLevel("player") or 1)
    end

    local function buildTop()
        top = panel(UIParent, topWidth, topHeight, "TuFarmeoForeverTop")
        top:SetPoint("CENTER")
        top:SetFrameStrata("DIALOG")
        top:SetBackdropColor(.045,.055,.073,.98)
        top:SetBackdropBorderColor(.29,.34,.43)
        top:SetClampedToScreen(true)
        top:EnableMouse(true)
        top:Hide()
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = top:GetName() end

        badge(top, "top", "INV_Misc_Coin_01", 18, 14, 36)
        label(top, "GameFontNormalLarge", 64, -13, 430):SetText("Top farmeos")
        label(top, "GameFontHighlightSmall", 64, -36, 462):SetText("Compara rutas en solitario y elige qué farmear")
        accent(top, 18, 56, 518, 1, .21, .27, .35)
        local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        close:SetScript("OnClick", function() top:Hide() end)

        label(top, "GameFontHighlight", 18, -106, 46):SetText("Nivel")
        local levelBox = CreateFrame("EditBox", nil, top, "InputBoxTemplate")
        levelBox:SetSize(43, 22)
        levelBox:SetPoint("TOPLEFT", 68, -101)
        levelBox:SetAutoFocus(false)
        levelBox:SetMaxLetters(2)
        levelBox:SetNumeric(true)

        local searchBox = CreateFrame("EditBox", "TuFarmeoForeverTopSearch", top, "InputBoxTemplate")
        searchBox:SetSize(414, 26)
        searchBox:SetPoint("TOPLEFT", 23, -63)
        searchBox:SetAutoFocus(false)
        searchBox:SetMaxLetters(60)
        local placeholder = label(top, "GameFontHighlightSmall", 30, -70, 375)
        placeholder:SetText("Buscar por zona, enemigo o botín")
        placeholder:SetTextColor(.62,.69,.80)
        local source = label(top, "GameFontHighlightSmall", 18, -167, 518)
        source:SetTextColor(.72,.76,.83)
        local footer = label(top, "GameFontHighlightSmall", 122, -582, 310)
        footer:SetJustifyH("CENTER")

        local materialCard = CreateFrame("Frame", "TuFarmeoForeverTopMaterial", top)
        materialCard:SetSize(518,54)
        materialCard:SetPoint("TOPLEFT",18,-188)
        local plate = materialCard:CreateTexture(nil,"BACKGROUND")
        plate:SetAllPoints()
        plate:SetColorTexture(.095,.17,.21,1)
        local edge = materialCard:CreateTexture(nil,"ARTWORK")
        edge:SetPoint("TOPLEFT")
        edge:SetSize(3,54)
        edge:SetColorTexture(.45,.86,.72,1)
        local materialIcon = materialCard:CreateTexture(nil,"ARTWORK")
        materialIcon:SetPoint("TOPLEFT",12,-11)
        materialIcon:SetSize(32,32)
        materialIcon:SetTexCoord(.06,.94,.06,.94)
        local itemName = label(materialCard,"GameFontHighlight",54,-9,285)
        itemName:SetMaxLines(1)
        itemName:SetTextColor(.63,.95,.83)
        label(materialCard,"GameFontHighlightSmall",54,-31,282):SetText("Último escaneo de AH y rutas del material")
        local material
        button(materialCard,"Abrir en Materiales",155,349,15,function()
            if not material or not actions.materials then return end
            top:Hide()
            actions.materials(tostring(material[1]), nil, function() showTop(nil,true) end)
        end)
        materialCard:Hide()

        local rows, allResults, results = {}, {}, {}
        local level, page, followPlayer, includeProfessions, ratedOnly = playerLevel(), 1, true, false, false
        local ranked, marketRevision, sessionRevision
        local evidence, evidenceTabs = "all", {}
        local tabDefinitions = {
            {"all", "Todas", 18}, {"personal", "Mi historial", 194}, {"estimate", "Estimaciones", 370},
        }
        local prev, nextPage
        local empty = label(top, "GameFontHighlight", 24, -235, 506)
        empty:SetJustifyH("CENTER")
        empty:SetMaxLines(3)
        local function render()
            local pages = math.max(1, math.ceil(#results / pageSize))
            page = math.min(page, pages)
            prev:SetEnabled(page > 1)
            nextPage:SetEnabled(page < pages)
            footer:SetText(#results > 0 and ("%d / %d · %d rutas · %d con oro/h"):format(page,pages,#results,ranked) or "")
            for i, row in ipairs(rows) do
                local active = row.entry and row.showLoot and hover.owns(row)
                if row.entry then hover.hide(row) end
                local rank = (page - 1) * pageSize + i
                local entry = results[rank]
                if active and entry and (row.entry.spot ~= entry.spot or row.entry.areaIndex ~= entry.areaIndex) then row.lootPage = 1 end
                row.entry = entry
                if active and entry then row.showLoot() end
                row:SetShown(entry ~= nil)
                if entry then
                    local areaName = entry.areaName and entry.areaName:match("^(.-) · ") or entry.areaName
                    row.title:SetText(entry.spot.name .. (areaName and (" · " .. areaName) or ""))
                    if entry.crowded or entry.difficulty then
                        row.accent:SetColorTexture(1, .54, .30, 1)
                        row.combat:SetTextColor(1, .76, .48)
                    elseif entry.personal and not entry.preliminary and entry.total > 0 then
                        row.accent:SetColorTexture(.37, .86, .71, 1)
                        row.combat:SetTextColor(.56, .92, .80)
                    elseif entry.evidenceRank == 2 then
                        row.accent:SetColorTexture(.96, .72, .32, 1)
                        row.combat:SetTextColor(.92, .82, .64)
                    else
                        row.accent:SetColorTexture(.32, .43, .56, 1)
                        row.combat:SetTextColor(.65, .74, .84)
                    end
                    row.mapButton:SetEnabled(finite(entry.spot.map) and entry.spot.map > 0)
                    if entry.total then
                        local enemies = entry.enemies
                        local range = enemies and enemies.min and enemies.max and (enemies.min == enemies.max and tostring(enemies.max)
                            or ("%d–%d"):format(enemies.min, enemies.max)) or "sin confirmar"
                        local flags = entry.crowded and "Concurrido · " or entry.difficulty and "Exigente · " or ""
                        local profession = entry.professionUnknown and " · Profesión pendiente"
                            or entry.requirement and " · Profesión" or ""
                        local basis
                        if entry.personal then
                            basis = ("%s · %.1f min"):format(entry.preliminary and "Tu dato preliminar" or "Tu historial",
                                entry.personalSeconds / 60)
                        else
                            local sample = entry.unverified and (entry.classic and "Classic sin muestra" or "Sin muestra")
                                or entry.sample < 30 and "Muestra pequeña" or "Estimación"
                            local partial = entry.value and entry.value.missing > 0 and " · Parcial" or ""
                            basis = ("%s · %.0f %s/h%s"):format(sample, entry.pace,
                                entry.value.model.skinning and "desuellos" or "bajas", partial)
                        end
                        row.number:SetText(tostring(rank))
                        row.sub:SetText(("Nv. %s · %s%s"):format(range, entry.spot.zone, profession))
                        row.combat:SetText(flags .. basis)
                        row.amount:SetText((entry.personal and "" or "~") .. (("%.2f oro/h"):format(entry.total):gsub("%.", ",")))
                    else
                        row.number:SetText("—")
                        row.sub:SetText(entry.spot.zone)
                        row.combat:SetText(entry.reason)
                        row.amount:SetText("Sin oro/h")
                    end
                end
            end
        end

        local function headerButton(title,width,x,y,callback)
            local widget = button(top,title,width,x,0,callback)
            widget:ClearAllPoints()
            widget:SetPoint("TOPLEFT",x,-y)
            return widget
        end
        local clearSearch = headerButton("Limpiar", 82, 454, 66, function()
            searchBox:SetText("")
            searchBox:SetFocus()
        end)
        local function refilter()
            local query = searchBox:GetText() or ""
            local hasTerms, counts
            material = actions.materials and addon.materialsUI.resolveMaterial(query) or nil
            materialCard:SetShown(material ~= nil)
            if material then
                itemName:SetText(material[2] .. " · " .. material[4])
                materialIcon:SetTexture(addon.materialsUI.materialTexture(material))
            end
            local expanded = material ~= nil
            if topExpanded ~= expanded then
                topExpanded = expanded
                local shift = expanded and bridgeSpace or 0
                top:SetSize(topWidth,topHeight+shift)
                footer:ClearAllPoints()
                footer:SetPoint("TOPLEFT",122,-582-shift)
                empty:ClearAllPoints()
                empty:SetPoint("TOPLEFT",24,-235-shift)
                for i,row in ipairs(rows) do
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT",18,-189-(i-1)*63-shift)
                end
                fitTop()
            end
            results, ranked, hasTerms, counts = navigation.filterTop(allResults, query, ratedOnly, evidence)
            for _, tab in ipairs(tabDefinitions) do
                local key, caption = tab[1], tab[2]
                local widget = evidenceTabs[key]
                widget:SetText(("%s%s · %d"):format(evidence == key and "• " or "", caption, counts[key]))
                if evidence == key then widget:LockHighlight() else widget:UnlockHighlight() end
            end
            placeholder:SetShown(query == "")
            clearSearch:SetEnabled(query ~= "")
            empty:SetText(material and ("No hay rutas de combate con estos filtros.\nConsulta las rutas del objeto en Materiales.")
                or evidence == "personal" and (hasTerms
                    and "No hay sesiones tuyas para esta búsqueda.\nPrueba otra zona o cambia a Todas."
                    or "Todavía no hay sesiones tuyas elegibles.\nPrueba Estimaciones para elegir una ruta y medirla.")
                or evidence == "estimate" and "No hay estimaciones con estos filtros.\nCambia a Todas para ver las demás rutas."
                or hasTerms and "No hay coincidencias con esta búsqueda.\nPrueba otra zona o quita un filtro."
                or ratedOnly and "No hay rutas con oro/h.\nDesactiva el filtro para ver las demás."
                or "No hay farmeos en solitario con estos requisitos.\nPrueba otro nivel o incluye profesiones.")
            empty:SetShown(#results == 0)
            render()
        end
        for _, tab in ipairs(tabDefinitions) do
            local key, caption, x = tab[1], tab[2], tab[3]
            evidenceTabs[key] = headerButton(caption, 166, x, 128, function()
                if evidence == key then return end
                evidence, page = key, 1
                refilter()
            end)
        end
        local function refresh()
            local itemLevel
            if GetAverageItemLevel then local _, equipped = GetAverageItemLevel(); itemLevel = equipped end
            local _, class = UnitClass("player")
            local sessions, character, currentSessionRevision = actions.combatHistory()
            allResults = navigation.rank(spots, _G.TuFarmeoForeverCombatLevels or {}, level, itemLevel, class,
                market.estimate, sessions, character, actions.personalRate, includeProfessions,
                actions.isCrowded, actions.professionStatus)
            marketRevision, sessionRevision = market.revision, currentSessionRevision
            source:SetText((market.auctionatorAvailable() and "Auctionator neto" or "Precio de vendedor")
                .. "   ·   Orden por confianza y oro/h   ·   ~ Estimación")
            refilter()
        end
        refreshTop = refresh
        setTopQuery = function(query) searchBox:SetText(query) end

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
        headerButton("Aplicar", 66, 123, 97, applyLevel)
        headerButton("Mi nivel", 72, 195, 97, function()
            followPlayer = true
            levelBox:ClearFocus()
            setLevel(playerLevel())
        end)
        local professionButton
        professionButton = headerButton("Prof.: No", 92, 278, 97, function()
            includeProfessions = not includeProfessions
            professionButton:SetText(includeProfessions and "Prof.: Sí" or "Prof.: No")
            page = 1; refresh()
        end)
        levelBox:SetScript("OnEnterPressed", guard("Nivel de Top farmeos", applyLevel))
        levelBox:SetScript("OnEscapePressed", function(box)
            box:SetText(tostring(level))
            box:ClearFocus()
        end)
        local ratedButton
        ratedButton = headerButton("Solo con oro/h: No", 155, 381, 97, function()
            ratedOnly, page = not ratedOnly, 1
            ratedButton:SetText(ratedOnly and "Solo con oro/h: Sí" or "Solo con oro/h: No")
            refilter()
        end)
        searchBox:SetScript("OnTextChanged", guard("Buscar en Top", function()
            page = 1; refilter()
        end))
        searchBox:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
        searchBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
        prev = button(top, "Anterior", 92, 18, 14, function() page = page - 1; render() end)
        nextPage = button(top, "Siguiente", 92, 444, 14, function() page = page + 1; render() end)

        for i = 1, pageSize do
            local row = CreateFrame("Button", nil, top)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetSize(518, 58)
            row:SetPoint("TOPLEFT", 18, -189 - (i - 1) * 63)
            local background = row:CreateTexture(nil, "BACKGROUND")
            background:SetAllPoints()
            background:SetColorTexture(.078, .105, .15, i % 2 == 0 and .95 or .75)
            row.accent = accent(row, 0, 3, 3, 52, .28, .38, .52)
            local highlight = row:CreateTexture(nil, "HIGHLIGHT")
            highlight:SetAllPoints()
            highlight:SetColorTexture(.39, .66, .68, .20)
            row.number = label(row, "GameFontNormal", 6, -21, 26)
            row.number:SetJustifyH("CENTER")
            row.title = label(row, "GameFontHighlight", 36, -7, 327)
            row.title:SetMaxLines(1)
            row.sub = label(row, "GameFontHighlightSmall", 36, -24, 327)
            row.sub:SetMaxLines(1)
            row.sub:SetTextColor(.71,.76,.83)
            row.combat = label(row, "GameFontHighlightSmall", 36, -40, 327)
            row.combat:SetMaxLines(1)
            row.amount = label(row, "GameFontNormal", 371, -7, 136)
            row.amount:SetJustifyH("RIGHT")
            row.showLoot = guard("Detalle de Top farmeos", function()
                if not row.entry then return end
                local _, measured = actions.rate(row.entry.spot)
                hover.show(row, row.entry.spot, row.entry.areaIndex, measured, false, row.entry)
            end)
            row:SetScript("OnEnter", function() row.lootPage = 1; row.showLoot() end)
            if row.EnableMouseWheel then
                row:EnableMouseWheel(true)
                row:SetScript("OnMouseWheel", function(_, delta)
                    row.lootPage = math.max(1, math.min(row.lootPages or 1, (row.lootPage or 1)-delta))
                    row.showLoot()
                end)
            end
            row:SetScript("OnLeave", function() hover.hide(row) end)
            local function mapRoute()
                if not row.entry or not finite(row.entry.spot.map) or row.entry.spot.map <= 0 then return end
                top:Hide()
                actions.map(row.entry.spot, row.entry.areaIndex)
            end
            local function openHUD()
                if row.entry and actions.select(row.entry.index, row.entry.areaIndex) ~= false then top:Hide() end
            end
            row.mapButton = button(row, "Mapa", 60, 373, 5, mapRoute)
            row.hudButton = button(row, "Abrir HUD", 70, 437, 5, openHUD)
            row:SetScript("OnClick", guard("Abrir farmeo", function(_, mouseButton)
                if mouseButton == "LeftButton" then mapRoute()
                elseif mouseButton == "RightButton" then openHUD() end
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
            searchBox:ClearFocus()
            for _, row in ipairs(rows) do hover.hide(row) end
        end)
        top:SetScript("OnShow", guard("Abrir Top farmeos", function()
            if resumeTop then
                resumeTop = nil
                refresh()
            else
                followPlayer = true
                setLevel(playerLevel())
            end
        end))
    end

    showTop = function(query, returning)
        if menu then menu:Hide() end
        if help then help:Hide() end
        if journal then journal:Hide() end
        if actions.closeMaterials then actions.closeMaterials() end
        actions.closeSearch()
        if not top then buildTop() end
        if type(query) == "string" then setTopQuery(query) end
        fitTop()
        if top:IsShown() then refreshTop()
        else
            resumeTop = returning == true
            top:Show()
        end
    end

    local function showHelp()
        if menu then menu:Hide() end
        if top then top:Hide() end
        actions.closeSearch()
        if not help then
            help = panel(UIParent, 390, 302, "TuFarmeoForeverHelp")
            help:SetPoint("CENTER", 0, 30)
            help:SetFrameStrata("DIALOG")
            help:EnableMouse(true)
            help:SetClampedToScreen(true)
            if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = help:GetName() end

            help:SetBackdropColor(.045, .055, .073, .98)
            help:SetBackdropBorderColor(.29, .34, .43)
            badge(help, "compass", "INV_Misc_Map_01", 16, 10, 30)
            label(help, "GameFontNormalLarge", 56, -16, 292):SetText("Cómo empezar")
            local close = CreateFrame("Button", nil, help, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            local intro = label(help, "GameFontHighlight", 16, -50, 358)
            intro:SetText("Encuentra un lugar adecuado, revisa el mapa y mide el botín real de tu personaje.")
            intro:SetSpacing(3)
            local steps = label(help, "GameFontHighlightSmall", 16, -93, 358)
            steps:SetText("|cffffd15c1. Elige|r  Abre Top farmeos para ver opciones acordes a tu nivel.\n\n"
                .. "|cffffd15c2. Llega|r  Usa Mapa para ver la zona o Abrir HUD para preparar el farmeo.\n\n"
                .. "|cffffd15c3. Mide|r  En el HUD, pulsa Iniciar antes de farmear. El botín propio y las monedas se registran automáticamente.\n\n"
                .. "|cffffd15c4. Compara|r  Detén la sesión para guardar el resultado. Auctionator aporta cotizaciones recientes; sin precio disponible se usa el valor de vendedor.")
            steps:SetSpacing(2)
            button(help, "Top farmeos", 112, 16, 14, showTop)
            button(help, "Cerrar", 82, 290, 14, function() help:Hide() end)
        end
        help:Show()
    end

    local preferredResult, journalPage, filterRoute
    local journalHeight, pageSize = 636, 8
    local function showJournal(result)
        preferredResult = type(result)=="table" and result.entry and result or nil
        journalPage, filterRoute = 1, nil
        if menu then menu:Hide() end
        if not journal then
            journal = panel(UIParent, 550, journalHeight, "TuFarmeoForeverJournal")
            journal:SetBackdropColor(.045, .055, .073, .98)
            journal:SetBackdropBorderColor(.29, .34, .43)
            journal:SetPoint("CENTER"); journal:SetFrameStrata("DIALOG"); journal:EnableMouse(true)
            journal:SetClampedToScreen(true)
            if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = journal:GetName() end
            badge(journal, "journal", "INV_Misc_Book_09", 16, 9, 27)
            label(journal, "GameFontNormalLarge", 52, -13, 310):SetText("Historial de farmeo")
            label(journal, "GameFontHighlightSmall", 391, -17, 124):SetText("Total al terminar")
            accent(journal, 16, 40, 518, 1, .21, .27, .35)
            local close = CreateFrame("Button", nil, journal, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            local bg = journal:CreateTexture(nil,"BACKGROUND",nil,1)
            bg:SetPoint("TOPLEFT",12,-340)
            bg:SetSize(526,244)
            bg:SetColorTexture(.078,.105,.15,1)
            accent(journal, 12, 340, 3, 244, .4, .82, .72)
            local detailTitle = label(journal, "GameFontNormalLarge", 24, -350, 330)
            detailTitle:SetMaxLines(1)
            local receipt = label(journal, "GameFontNormal", 356, -352, 166)
            receipt:SetJustifyH("RIGHT")
            receipt:SetMaxLines(1)
            local amounts = {}
            local metricIcons = {"coin", "vendor", "auction"}
            for i, caption in ipairs({"Monedas", "Vendedor", "Subasta neta"}) do
                local x = 24 + (i - 1) * 168
                badge(journal, metricIcons[i], "INV_Misc_Coin_01", x, 376, 15)
                local heading = label(journal, "GameFontHighlightSmall", x + 20, -378, 138)
                heading:SetTextColor(.72, .77, .85)
                heading:SetText(caption)
                local value = label(journal, "GameFontHighlight", x, -396, 158)
                value:SetMaxLines(1)
                amounts[i] = value
            end
            local timing = label(journal, "GameFontHighlightSmall", 24, -423, 500)
            timing:SetMaxLines(1)
            local goal = label(journal, "GameFontNormal", 24, -443, 500)
            goal:SetMaxLines(1)
            local detail = label(journal, "GameFontHighlightSmall", 24, -470, 500)
            detail:SetMaxLines(5)
            detail:SetSpacing(3)
            local calibration = label(journal, "GameFontHighlightSmall", 24, -562, 500)
            calibration:SetMaxLines(1)
            local selectedRow, selectedSpot, selectedMaterial
            local pageLabel = label(journal, "GameFontHighlightSmall", 16, -314, 186)
            pageLabel:SetMaxLines(1)
            local previousPage = button(journal, "Anterior", 70, 206, journalHeight-332, function()
                if journalPage > 1 then journalPage = journalPage - 1; renderJournal() end
            end)
            local lastPage = 1
            local nextPage = button(journal, "Siguiente", 76, 282, journalHeight-332, function()
                if journalPage < lastPage then journalPage = journalPage + 1; renderJournal() end
            end)
            local filterButton = button(journal, "Solo esta ruta", 170, 364, journalHeight-332, function()
                if not selectedRow then return end
                preferredResult = selectedRow.record
                filterRoute = not filterRoute and preferredResult.spotID or nil
                journalPage = 1
                renderJournal()
            end)
            local backButton = button(journal,"Volver a Materiales",164,158,16,function()
                if selectedMaterial and selectedRow and actions.materials then
                    journal:Hide()
                    actions.materials(tostring(selectedMaterial), selectedRow.record.spotID)
                end
            end)
            local mapButton = button(journal,"Ver en el mapa",126,24,16,function()
                if selectedSpot and actions.map then
                    journal:Hide()
                    actions.map(selectedSpot)
                end
            end)
            local function showLoot(row)
                if selectedRow then selectedRow:UnlockHighlight() end
                selectedRow = row and row.record and row or nil
                if selectedRow then selectedRow:LockHighlight() end
                local record = row and row.record
                filterButton:SetEnabled(record ~= nil)
                selectedSpot = row and row.spot
                local materialID = record and record.entry.materialID
                selectedMaterial = materialID and addon.materials.name(materialID) and materialID or nil
                backButton:SetShown(selectedMaterial ~= nil and actions.materials ~= nil)
                calibration:SetShown(selectedMaterial ~= nil)
                if selectedMaterial then
                    local status, counted = addon.materials.calibrationReceipt(record.entry.calibration)
                    calibration:SetText(status)
                    if counted then calibration:SetTextColor(.45,.86,.72)
                    elseif counted == false then calibration:SetTextColor(1,.72,.46)
                    else calibration:SetTextColor(.68,.74,.83) end
                end
                mapButton:SetShown(selectedSpot ~= nil and actions.map ~= nil)
                if not record then
                    detailTitle:SetText("Resultado de la sesión")
                    receipt:SetText("")
                    for _, value in ipairs(amounts) do value:SetText("—") end
                    timing:SetText(""); goal:SetText("")
                    detail:SetText("Todavía no hay sesiones guardadas.")
                    return
                end
                local entry, lines = record.entry, {}
                local summary = addon.session.recap(entry)
                local function amount(coins) return coins and journalMoney(coins) or "n/d" end
                detailTitle:SetText(row.spotName)
                receipt:SetText("~ " .. amount(summary.total))
                amounts[1]:SetText(amount(summary.coins))
                amounts[2]:SetText(amount(summary.vendor))
                amounts[3]:SetText(amount(summary.auction))
                local active = math.floor(summary.seconds or 0)
                local rateNote = summary.goldPerHour and ("%.2f oro/h estimado%s"):format(
                    summary.goldPerHour, summary.preliminary and " (preliminar)" or "")
                    or active < 60 and "Muestra corta: sin oro/h" or "Sin oro/h"
                timing:SetText(("%d:%02d activos  ·  %s%s"):format(math.floor(active/60),active%60,rateNote,
                    summary.partial and "  ·  Registro parcial" or ""))
                local g = summary.goal
                if not g then
                    goal:SetText("Botín de mayor valor")
                elseif g.kind=="gold" then
                    goal:SetText(("Meta guardada: %.1f / %.1f oro estimado"):format(g.count/10000,g.target/10000))
                else
                    goal:SetText(("Meta guardada: %d / %d %s"):format(g.count,g.target,
                        type(g.name)=="string" and g.name or addon.materials.name(g.itemID) or ("Objeto "..g.itemID)))
                end
                local loot = journalLoot(entry)
                if #loot == 0 then lines[1] = "Sin detalle de objetos para esta sesión." end
                for i = 1, math.min(3, #loot) do
                    local item = loot[i]
                    local source = item.source == "Auctionator" and "  |cff83e2cdSubasta neta|r"
                        or item.source == "vendedor" and "  |cffb8cce2Vendedor|r" or ""
                    local value = item.value > 0 and (journalMoney(item.value) .. source)
                        or item.source == "sin venta" and "sin venta" or "sin valorar"
                    lines[#lines + 1] = ("%d × %s · %s"):format(item.quantity, item.name, value)
                end
                if #loot > 3 then lines[#lines + 1] = #loot == 4 and "Y 1 tipo más" or ("Y %d tipos más"):format(#loot - 3) end
                detail:SetText(table.concat(lines, "\n"))
            end
            local rows = {}
            for i = 1, pageSize do
                local row = CreateFrame("Button", nil, journal)
                row:SetSize(518, 32)
                row:SetPoint("TOPLEFT", 16, -47 - (i - 1) * 32)
                local base = row:CreateTexture(nil, "BACKGROUND")
                base:SetAllPoints()
                base:SetColorTexture(.08, .11, .15, i % 2 == 0 and .75 or .45)
                local highlight = row:CreateTexture(nil, "HIGHLIGHT")
                highlight:SetAllPoints()
                highlight:SetColorTexture(.30, .80, .72, .23)
                row.text = label(row, "GameFontHighlightSmall", 8, -3, 350)
                row.text:SetMaxLines(1)
                row.meta = label(row, "GameFontHighlightSmall", 8, -17, 350)
                row.meta:SetTextColor(.69, .77, .87)
                row.meta:SetMaxLines(1)
                row.sum = label(row, "GameFontNormal", 360, -9, 146)
                row.sum:SetJustifyH("RIGHT")
                row.sum:SetMaxLines(1)
                row:SetScript("OnClick", guard("Ver botín de sesión", showLoot))
                rows[i] = row
            end
            renderJournal = guard("Historial", function()
                local history, selectedAbsolute = {}, nil
                for _, record in ipairs(actions.history and actions.history() or {}) do
                    if not filterRoute or record.spotID == filterRoute then
                        history[#history + 1] = record
                        if preferredResult and record.entry == preferredResult.entry then selectedAbsolute = #history end
                    end
                end
                if preferredResult and not selectedAbsolute and not filterRoute then
                    table.insert(history, 1, preferredResult)
                    selectedAbsolute = 1
                end
                preferredResult = nil
                lastPage = math.max(1, math.ceil(#history / pageSize))
                if selectedAbsolute then journalPage = math.ceil(selectedAbsolute / pageSize) end
                journalPage = math.min(journalPage, lastPage)
                local offset = (journalPage - 1) * pageSize
                local selectedIndex = selectedAbsolute and selectedAbsolute - offset or 1
                pageLabel:SetText(("%d–%d de %d sesiones"):format(
                    #history > 0 and offset + 1 or 0, math.min(offset + pageSize, #history), #history))
                previousPage:SetEnabled(journalPage > 1)
                nextPage:SetEnabled(journalPage < lastPage)
                filterButton:SetText(filterRoute and "Ver todas las rutas" or "Solo esta ruta")
                for i, row in ipairs(rows) do
                    local record = history[offset + i]
                    row.record, row.spot = record, nil
                    if record then
                        local entry = record.entry
                        row.spotName = record.spotID
                        for _, candidate in ipairs(spots) do
                            if candidate.id == record.spotID then
                                row.spotName = candidate.name
                                if candidate.map then row.spot=candidate end
                                break
                            end
                        end
                        local summary = addon.session.recap(entry)
                        local seconds = math.floor(summary.seconds or 0)
                        local pace = summary.goldPerHour and ("%.2f oro/h%s"):format(summary.goldPerHour,
                            summary.preliminary and " (preliminar)" or "") or "sin oro/h"
                        local dateText = entry.capturedAt and type(date)=="function" and date("%d/%m %H:%M", entry.capturedAt) or "Fecha n/d"
                        row.text:SetText(("|cffffd15c%s|r   %s"):format(dateText, row.spotName))
                        row.meta:SetText(("Nv. %s · %d:%02d · %s%s%s"):format(entry.level or "?", math.floor(seconds / 60),
                            seconds % 60, pace, (entry.deaths or 0) > 0 and (" · Muertes " .. entry.deaths) or "",
                            summary.partial and " · Parcial" or ""))
                        row.sum:SetText(summary.total and ("~ " .. journalMoney(summary.total)) or "Sin total")
                    end
                    row:SetShown(record ~= nil)
                end
                showLoot(rows[selectedIndex])
            end)
            journal:SetScript("OnShow", renderJournal)
            journal:Hide()
        end
        if top then top:Hide() end
        -- Fit the whole receipt when opened in a smaller game window.
        local scale = math.min(1, (UIParent:GetWidth() - 16) / 550, (UIParent:GetHeight() - 16) / journalHeight)
        if scale > 0 then journal:SetScale(scale) end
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
        coin:SetSize(23, 23)
        coin:SetPoint("CENTER")
        coin:SetTexture(addon.icons and addon.icons.compass or "Interface\\MoneyFrame\\UI-GoldIcon")
        local rim = minimapButton:CreateTexture(nil, "OVERLAY")
        rim:SetSize(54, 54)
        rim:SetPoint("TOPLEFT")
        rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

        local width, height = 474, 303
        menu = panel(UIParent, width, height, "TuFarmeoForeverMenu")
        menu:SetFrameStrata("DIALOG")
        menu:EnableMouse(true)
        menu:SetClampedToScreen(true)
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        menu:SetBackdropColor(.045,.055,.073,.98)
        menu:SetBackdropBorderColor(.29,.34,.43)
        menu:Hide()
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = menu:GetName() end
        local close = CreateFrame("Button", nil, menu, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-7,-7)
        close:SetScript("OnClick",function() menu:Hide() end)
        badge(menu, "compass", "INV_Misc_Map_01", 20, 12, 41)
        label(menu,"GameFontNormalLarge",73,-15,335):SetText("Tu Farmeo Forever")
        local intro = label(menu,"GameFontHighlightSmall",73,-39,350)
        intro:SetText("Encuentra tu próxima ruta o retoma tu sesión.")
        intro:SetTextColor(.72,.77,.85)
        local divider = menu:CreateTexture(nil,"ARTWORK")
        divider:SetPoint("TOPLEFT",20,-64)
        divider:SetSize(434,1)
        divider:SetColorTexture(.21,.27,.35,1)
        local refreshSessionCard
        local entries = {
            {"Top farmeos", "Combate según tu nivel y oro por hora", showTop, "top", "Ability_DualWield"},
            {"Abrir HUD", "", actions.session, "coin", "INV_Misc_Coin_01"},
            {"Buscar farmeos", "Zonas, enemigos y botín", actions.search, "search", "INV_Misc_Map_01"},
            {"Materiales", "Rutas y precios de subasta", actions.materials, "ore", "INV_Misc_Bag_10"},
            {"Historial", "Resultados y botín de cada sesión", showJournal, "journal", "INV_Misc_Book_09"},
            {"Cómo empezar", "Aprende a elegir y medir una ruta", showHelp, "compass", "INV_Misc_Map_01"},
        }
        for i, entry in ipairs(entries) do
            local card = CreateFrame("Button", nil, menu)
            card:SetSize(212,60)
            card:SetPoint("TOPLEFT",20+(i-1)%2*222,-77-math.floor((i-1)/2)*68)
            local base = card:CreateTexture(nil,"BACKGROUND")
            base:SetAllPoints()
            if i == 1 then base:SetColorTexture(.17,.135,.088,1)
            else base:SetColorTexture(.080,.112,.16,1) end
            local hoverTexture = card:CreateTexture(nil,"HIGHLIGHT")
            hoverTexture:SetAllPoints()
            hoverTexture:SetColorTexture(.35,.66,.70,.16)
            badge(card, entry[4], entry[5], 11, 16, 28)
            local title = label(card,"GameFontHighlight",48,-8,155)
            title:SetText(entry[1])
            if i == 1 then title:SetTextColor(1,.82,.47)
            else title:SetTextColor(.66,.92,.86) end
            local desc = label(card,"GameFontHighlightSmall",48,-27,155)
            desc:SetText(entry[2])
            desc:SetTextColor(.73,.79,.87)
            desc:SetMaxLines(2)
            if entry[3] == actions.session then
                local accent = card:CreateTexture(nil,"ARTWORK")
                accent:SetPoint("TOPLEFT",0,-5)
                accent:SetSize(2,50)
                local route = label(card,"GameFontHighlightSmall",48,-43,155)
                desc:SetMaxLines(1)
                route:SetMaxLines(1)
                if route.SetWordWrap then route:SetWordWrap(false) end
                local reasons = {manual="manual", ["gestión"]="servicios", ausencia="ausencia", zona="fuera de zona"}
                refreshSessionCard = function()
                    local name, running, paused, reason = actions.sessionStatus()
                    title:SetText(running and "Volver al HUD" or "Abrir HUD")
                    route:SetText(name or "")
                    route:SetTextColor(.73,.79,.87)
                    if paused then
                        desc:SetText(reasons[reason] and ("En pausa · " .. reasons[reason]) or "En pausa")
                        desc:SetTextColor(1,.77,.44)
                        accent:SetColorTexture(1,.72,.30,1)
                    elseif running then
                        desc:SetText("En curso")
                        desc:SetTextColor(.61,.92,.77)
                        accent:SetColorTexture(.38,.85,.65,1)
                    else
                        desc:SetText("Sin sesión · ruta seleccionada")
                        desc:SetTextColor(.73,.79,.87)
                        accent:SetColorTexture(.37,.45,.55,1)
                    end
                end
            end
            local action = entry[3]
            card:SetScript("OnClick",guard(entry[1],function()
                menu:Hide()
                action()
            end))
        end
        menu:SetScript("OnShow", refreshSessionCard)
        actions.watchSession(function()
            if menu:IsVisible() then refreshSessionCard() end
        end)
        local function openMenu()
            if GameTooltip and GameTooltip:IsOwned(minimapButton) then GameTooltip:Hide() end

            if top then top:Hide() end
            if help then help:Hide() end
            if journal then journal:Hide() end
            if actions.closeMaterials then actions.closeMaterials() end
            actions.closeSearch()
            local scale = math.min(1, (UIParent:GetWidth()-16)/width, (UIParent:GetHeight()-16)/height)
            if scale > 0 then menu:SetScale(scale) end
            menu:Show()
        end
        addon.openMenu = openMenu
        minimapButton:SetScript("OnClick", guard("Menú del minimapa", function()
            if menu:IsShown() then menu:Hide() else openMenu() end
        end))
        minimapButton:SetScript("OnEnter", function(self)
            if menu:IsShown() or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Tu Farmeo Forever", 1, .78, .42)
            GameTooltip:AddLine("Clic para abrir el panel principal", .84, .82, .77)
            GameTooltip:Show()
        end)
        minimapButton:SetScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        return true
    end

    return showTop, addMinimapButton, showHelp, showJournal, function()
        if top then top:Hide() end
    end
end
