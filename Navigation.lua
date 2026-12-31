local _, addon = ...
local L = addon.L or function(text) return text end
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
        report(L("Ir al mapa"), message)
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
        if request.remaining <= 0 then fail(L("No se pudo centrar el mapa en ese farmeo.")) end
    end

    updater:SetScript("OnUpdate", function(_, elapsed)
        local ok, err = pcall(update, elapsed)
        if not ok then fail(err) end
    end)

    return function(spot, area, point)
        if not (finite(spot.map) and spot.map > 0) then
            report(L("Ir al mapa"), L("Este farmeo no tiene un mapa asociado."))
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


function navigation.rank(spots, levels, level, itemLevel, class, estimate, sessions, character, personalRate,
    includeProfessions, isCrowded, professionStatus)
    local results = {}
    local starterLimit = addon.access and addon.access.starter and (addon.access.limit or 20)
    for index, spot in ipairs(spots) do
        local enemies = levels[spot.id]
        local areas = enemies and enemies.areas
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
            for n = 0, areas and #areas or 0 do
                local areaIndex = n > 0 and n or nil
                local area = areaIndex and areas[areaIndex]
                local areaEnemies = area or enemies
                local areaMinimum = area and area.min or (spot.areaMinLevels and spot.areaMinLevels[n]) or minimum
                local hasLevels = areaEnemies and finite(areaEnemies.min) and finite(areaEnemies.max)
                    and areaEnemies.min > 0 and areaEnemies.max >= areaEnemies.min
                if areaMinimum <= level and (not starterLimit or areaMinimum <= starterLimit) then
                    local value
                    if not area then value = routeValue
                    elseif routeModel and routeModel.areas and routeModel.areas[areaIndex] then value = estimate(spot, areaIndex) end
                    local model = value and value.model
                    local perKill = value and value.perKill
                    local projected = perKill and (perKill.copper + perKill.vendor + perKill.auction)
                    -- Support older third-party estimates, but only as value per action.
                    if not perKill and model and finite(model.pace) and model.pace > 0 then
                        projected = (value.copper + value.vendor + value.auction) / model.pace
                    end
                    local gph, count, seconds, fallback
                    if personalRate then gph,count,seconds,fallback = personalRate(spot, level, class, areaIndex) end
                    local personal = finite(gph) and gph >= 0 and finite(count) and finite(seconds)
                        and count >= 2 and seconds >= 900
                    local hasProgress = finite(count) and count > 0 and finite(seconds)
                    local entry = {index=index, spot=spot, enemies=areaEnemies, value=value, areaIndex=areaIndex,
                        areaName=area and L(area.name) or (areas and L("Ruta completa") or nil),
                        groupKey=areas and spot.id or nil, requirement=requiresProfession,
                        sample=model and (model.opened or model.sample),
                        classic=model and model.classic == true or false,
                        difficulty=hasLevels and level - areaEnemies.max <= 1 or false,
                        crowded=isCrowded and isCrowded(spot.id) or false,
                        personal=personal, sessions=count, personalSeconds=seconds, vendorFallback=fallback}
                    entry.professionUnknown = requiresProfession and includeProfessions and professionStatus
                        and professionStatus(spot.profession or "desuello") == nil
                    for _, item in ipairs(value and value.items or {}) do
                        if item.quote and item.quote.status == "stale" then entry.stalePrices = true; break end
                    end
                    if personal then entry.total = gph end
                    if hasLevels and finite(projected) and projected > 0 and (not areas or n > 0) then
                        entry.perKill = projected
                        entry.smallSample = not finite(entry.sample) or entry.sample < 30
                    elseif not personal then
                        entry.reason = not hasLevels and L("Nivel enemigo sin confirmar") or not model and L("Sin muestra de botín")
                            or L("Valor del botín pendiente")
                    end
                    -- A route-wide measurement has its own row, never three copies
                    -- attributed to the camps; before starting one there is no extra row.
                    if not areas or n > 0 or personal or hasProgress then results[#results + 1] = entry end
                end
            end
        end
    end
    table.sort(results, function(a, b)
        if a.personal ~= b.personal then return a.personal end
        if a.personal and a.total ~= b.total then return a.total > b.total end
        if (a.perKill ~= nil) ~= (b.perKill ~= nil) then return a.perKill ~= nil end
        if a.perKill and b.perKill then
            if not not a.classic ~= not not b.classic then return not a.classic end
            if a.perKill ~= b.perKill then return a.perKill > b.perKill end
        end
        if a.index == b.index then return (a.areaIndex or 0) < (b.areaIndex or 0) end
        return a.index < b.index
    end)
    local measured = 0
    for _, entry in ipairs(results) do if entry.personal then measured = measured + 1 end end
    return results, measured
end

function navigation.groupTop(entries, expanded)
    local groups, ordered = {}, {}
    for _, entry in ipairs(entries) do
        if entry.groupKey then
            local group = groups[entry.groupKey]
            if not group then
                group = {group=true, groupKey=entry.groupKey, spot=entry.spot, members={}}
                groups[entry.groupKey] = group
                ordered[#ordered+1] = group
            end
            group.members[#group.members+1] = entry
        else ordered[#ordered+1] = entry end
    end
    local visible = {}
    for _, entry in ipairs(ordered) do
        if not entry.group then visible[#visible+1] = entry
        elseif #entry.members == 1 then visible[#visible+1] = entry.members[1]
        else
            visible[#visible+1] = entry
            if expanded[entry.groupKey] then
                for _, member in ipairs(entry.members) do visible[#visible+1] = member end
            end
        end
    end
    return visible
end

-- Sector favorites are independent: two map sectors of one route need not share a pin.
local function favoriteKey(entry)
    return entry.spot.id .. ":" .. tostring(entry.areaIndex or 0)
end

-- Filter the already ranked results without recalculating AH data while typing.
function navigation.filterTop(entries, query, ratedOnly, evidence, favorites, zoneMap)
    local normalize = addon.catalog.normalize
    local words, filtered, rated = {}, {}, 0
    local counts = {all = 0, personal = 0, estimate = 0, favorites = 0}
    for word in normalize(query):gmatch("%S+") do words[#words+1] = word end
    for _, entry in ipairs(entries) do
        local match = (entry.total ~= nil or not ratedOnly)
            and (zoneMap == nil or zoneMap ~= false and entry.spot.map == zoneMap)
        if match and #words > 0 then
            local spot = entry.spot
            local text = spot.searchText or normalize(table.concat({spot.name, spot.zone or "",
                spot.target or "", spot.loot or "", spot.keywords or ""}, " "))
            if entry.areaName then text = text .. " " .. normalize(entry.areaName) end
            for _, word in ipairs(words) do
                if not text:find(word, 1, true) then match = false; break end
            end
        end
        if match then
            local personal = entry.personal or (entry.sessions or 0) > 0
            local estimate = not entry.personal and entry.perKill ~= nil
            counts.all = counts.all + 1
            if personal then counts.personal = counts.personal + 1 end
            if estimate then counts.estimate = counts.estimate + 1 end
            local favorite = favorites and favorites[favoriteKey(entry)] == true
            if favorite then counts.favorites = counts.favorites + 1 end
            if not evidence or evidence == "all" or evidence == "personal" and personal or evidence == "estimate" and estimate
                or evidence == "favorites" and favorite then
                filtered[#filtered+1] = entry
                if entry.total ~= nil then rated = rated + 1 end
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
            list[#list + 1] = {name = item.itemID and addon.lootNames and addon.lootNames.name(item.itemID, name) or name or (item.itemID and (L("Objeto #") .. item.itemID) or L("Objeto sin nombre")),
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

-- Plain text on purpose: no hyperlinks, player identity, or live repricing.
function navigation.journalSummary(entry, spotName)
    local r = addon.session.recap(entry)
    if not r then return end
    local function amount(value)
        return value and L("%.4f oro"):format(value / 10000) or L("n/d")
    end
    local function clean(value)
        return (value:gsub("[|%c]", ""))
    end
    local duration = r.seconds and math.floor(r.seconds)
    local active = duration and ("%d:%02d"):format(math.floor(duration/60), duration%60) or L("n/d")
    local lines = {
        L("Tu Farmeo Forever · %s"):format(clean(spotName or L("Ruta no disponible"))),
        L("Tiempo activo: %s"):format(active) .. (r.partial and " · " .. L("Registro parcial") or ""),
        L("Monedas recogidas") .. ": " .. amount(r.coins),
        L("Valor de vendedor al guardar") .. ": " .. amount(r.vendor),
        L("Subasta neta (estimada)") .. ": " .. amount(r.auction),
        L("Valor al terminar; no son ventas confirmadas."),
    }
    local loot = journalLoot(entry)
    if #loot > 0 then
        lines[#lines + 1] = L("Botín destacado (%d de %d)"):format(math.min(3,#loot), #loot)
        for i = 1, math.min(3, #loot) do
            local item = loot[i]
            lines[#lines + 1] = ("%s ×%d"):format(clean(item.name),item.quantity)
        end
    end
    return table.concat(lines, "\n")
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
        label(top, "GameFontNormalLarge", 64, -13, 430):SetText(L("Top farmeos"))
        local subtitle = label(top, "GameFontHighlightSmall", 64, -36, 353)
        subtitle:SetMaxLines(1)
        subtitle:SetText(L("Compara rutas en solitario y elige qué farmear"))
        accent(top, 18, 56, 518, 1, .21, .27, .35)
        local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        close:SetScript("OnClick", function() top:Hide() end)

        label(top, "GameFontHighlight", 18, -106, 46):SetText(L("Nivel"))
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
        placeholder:SetText(L("Buscar por zona, enemigo o botín"))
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
        label(materialCard,"GameFontHighlightSmall",54,-31,282):SetText(L("Último escaneo de AH y rutas del material"))
        local material
        button(materialCard,L("Abrir en Materiales"),155,349,15,function()
            if not material or not actions.materials then return end
            top:Hide()
            actions.materials(tostring(material[1]), nil, function() showTop(nil,true) end)
        end)
        materialCard:Hide()

        local rows, allResults, results = {}, {}, {}
        local level, page, followPlayer, includeProfessions, ratedOnly = playerLevel(), 1, true, false, false
        local ranked, visibleCount, marketRevision, sessionRevision
        local expandedGroups = {}
        local layoutTop
        local refilter
        local evidence, evidenceTabs = "all", {}
        local favorites = actions.topFavorites or {}
        local zoneOnly, currentZone = false, nil
        local zones = {}
        for _, spot in ipairs(spots) do if spot.map then zones[spot.map] = spot.zone end end
        local function playerMap()
            local id = safeMapCall(C_Map and C_Map.GetBestMapForUnit, "player")
            return finite(id) and id > 0 and id % 1 == 0 and id or false
        end
        local tabDefinitions = {
            {"all", L("Todas"), 18}, {"personal", L("Mi historial"), 149},
            {"estimate", L("Estimaciones"), 280}, {"favorites", L("Favoritas"), 411},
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
            footer:SetText(#results > 0 and L("%d / %d · %d resultados · %d medidos"):format(page,pages,visibleCount,ranked) or "")
            for i, row in ipairs(rows) do
                local active = row.entry and row.showLoot and hover.owns(row)
                if row.entry then hover.hide(row) end
                local rank = (page - 1) * pageSize + i
                local entry = results[rank]
                if active and entry and (row.entry.spot ~= entry.spot or row.entry.areaIndex ~= entry.areaIndex) then row.lootPage = 1 end
                row.entry = entry
                if row.updatePortrait then row.updatePortrait(entry) end
                if addon.visual then
                    local key = entry and (entry.spot.id .. ":" .. tostring(entry.areaIndex or 0) .. ":" .. tostring(entry.group == true))
                    addon.visual.deal(row, key, i - 1)
                end
                if active and entry and not entry.group then row.showLoot() end
                row:SetShown(entry ~= nil)
                if entry then
                    row.pinButton:SetShown(not entry.group)
                    row.mapButton:SetShown(not entry.group)
                    row.hudButton:SetShown(not entry.group)
                    row.groupButton:SetShown(entry.group == true)
                    if entry.group then
                        local open = expandedGroups[entry.groupKey]
                        row.number:SetText(open and "−" or "+")
                        row.title:SetText(entry.spot.name)
                        row.sub:SetText(entry.spot.zone)
                        row.combat:SetText(L("%d sectores o mediciones"):format(#entry.members))
                        row.accent:SetColorTexture(.59,.70,.87,1)
                        row.combat:SetTextColor(.71,.80,.94)
                        row.amount:SetText("")
                        row.groupButton:SetText(open and L("Ocultar sectores") or L("Ver sectores"))
                    else
                        local areaName = entry.areaName and entry.areaName:match("^(.-) · ") or entry.areaName
                        row.title:SetText(entry.spot.name .. (areaName and (" · " .. areaName) or ""))
                        local enemies = entry.enemies
                        local range = enemies and enemies.min and enemies.max and (enemies.min == enemies.max and tostring(enemies.max)
                            or ("%d–%d"):format(enemies.min, enemies.max)) or L("sin confirmar")
                        local flags = entry.crowded and L("Concurrido · ") or entry.difficulty and L("Exigente · ") or ""
                        local profession = entry.professionUnknown and L(" · Profesión pendiente")
                            or entry.requirement and L(" · Profesión") or ""
                        local basis = entry.reason or ""
                        local pinned = favorites[favoriteKey(entry)] == true
                        if addon.visual then addon.visual.select(row, pinned) end
                        row.pinButton:SetText(pinned and L("Fijada") or L("Fijar"))
                        if pinned then row.pinButton:LockHighlight() else row.pinButton:UnlockHighlight() end
                        row.mapButton:SetEnabled(finite(entry.spot.map) and entry.spot.map > 0)
                        row.sub:SetText(L("Nv. %s · %s%s"):format(range, entry.spot.zone, profession))
                        if entry.personal then
                            basis = L("Tu historial · potencial · %d sesiones · %.1f min activos"):format(entry.sessions, entry.personalSeconds/60)
                            if (entry.vendorFallback or 0) > 0 then basis = L(" · Vendedor: AH ausente o caducada") end
                            row.amount:SetText(L("%.2f oro/h"):format(entry.total):gsub("%.", addon.english and "." or ","))
                            row.accent:SetColorTexture(.37,.86,.71,1)
                            row.combat:SetTextColor(.56,.92,.80)
                        elseif entry.perKill then
                            basis = entry.classic and L("Classic · referencia histórica")
                                or entry.smallSample and L("Forever · muestra pequeña") or L("Forever · cobertura parcial")
                            local amount = L("~%.1f plata/baja")
                            if entry.value.model.skinning then amount = L("~%.1f plata/desuello") end
                            row.amount:SetText(amount:format(entry.perKill*100):gsub("%.", addon.english and "." or ","))
                            row.accent:SetColorTexture(.96,.72,.32,1)
                            row.combat:SetTextColor(.92,.82,.64)
                        else
                            row.amount:SetText(L("Sin tasa"))
                            row.accent:SetColorTexture(.32,.43,.56,1)
                            row.combat:SetTextColor(.65,.74,.84)
                        end
                        if not entry.personal and (entry.sessions or 0) > 0 then
                            basis = addon.session.personalProgress(entry.sessions, entry.personalSeconds)
                        end
                        if not entry.personal and entry.value then
                            if entry.stalePrices then basis = basis .. L(" · Precio caducado") end
                            if (entry.value.vendorFallback or 0) > 0 then basis = L(" · Vendedor: AH ausente o caducada") end
                            if (entry.value.missing or 0) > 0 then basis = basis .. L(" · Precios faltantes") end
                        end
                        row.number:SetText(entry.personal and "✓" or entry.perKill and "≈" or "—")
                        local fallback = entry.personal and (entry.vendorFallback or 0) > 0
                            or not entry.personal and entry.value and (entry.value.vendorFallback or 0) > 0
                        row.combat:SetText(fallback and basis or flags .. basis)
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
        local clearSearch = headerButton(L("Limpiar"), 82, 454, 66, function()
            searchBox:SetText("")
            searchBox:SetFocus()
        end)
        local zoneButton = headerButton(L("Mi zona"), 110, 416, 14, function()
            zoneOnly = not zoneOnly
            currentZone = zoneOnly and playerMap() or nil
            page = 1
            refilter()
        end)
        refilter = function()
            local query = searchBox:GetText() or ""
            local hasTerms, counts
            material = actions.materials and addon.materialsUI.resolveMaterial(query) or nil
            materialCard:SetShown(material ~= nil)
            if material then
                itemName:SetText(addon.materials.name(material[1]) .. " · " .. L(material[4]))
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
                if layoutTop then layoutTop() end
                fitTop()
            end
            local zoneFilter
            -- False means the map is unavailable; nil means no zone filter.
            if zoneOnly then zoneFilter = currentZone or false end
            results, ranked, hasTerms, counts = navigation.filterTop(allResults, query, ratedOnly, evidence, favorites, zoneFilter)
            zoneButton:SetText(zoneOnly and L("Todas las zonas") or L("Mi zona"))
            if zoneOnly then zoneButton:LockHighlight() else zoneButton:UnlockHighlight() end
            subtitle:SetText(not zoneOnly and L("Compara rutas en solitario y elige qué farmear")
                or not currentZone and L("Zona actual sin confirmar")
                or L("Zona actual: %s"):format(zones[currentZone] or L("sin rutas en el catálogo")))
            visibleCount = #results
            results = navigation.groupTop(results, expandedGroups)
            source:SetText(evidence == "personal" and L("Mediciones en solitario · oro/h potencial")
                or evidence == "estimate" and L("Valor por baja · Forever primero · sin ritmo medido")
                or L("Primero oro/h del historial · después valor por baja"))
            for _, tab in ipairs(tabDefinitions) do
                local key, caption = tab[1], tab[2]
                local widget = evidenceTabs[key]
                widget:SetText(("%s%s · %d"):format(evidence == key and "• " or "", caption, counts[key]))
                if evidence == key then widget:LockHighlight() else widget:UnlockHighlight() end
            end
            placeholder:SetShown(query == "")
            clearSearch:SetEnabled(query ~= "")
            empty:SetText(zoneOnly and (not currentZone and L("No se pudo leer tu zona.\nEspera a que cargue el mapa o pulsa Todas las zonas.")
                or L("No hay rutas de esta zona con esos filtros.\nPrueba otro filtro o pulsa Todas las zonas."))
                or material and (L("No hay rutas de combate con estos filtros.\nConsulta las rutas del objeto en Materiales."))
                or evidence == "personal" and (hasTerms
                    and L("No hay sesiones tuyas para esta búsqueda.\nPrueba otra zona o cambia a Todas.")
                    or L("Todavía no hay sesiones tuyas elegibles.\nPrueba Estimaciones para elegir una ruta y medirla."))
                or evidence == "estimate" and L("No hay estimaciones con estos filtros.\nCambia a Todas para ver las demás rutas.")
                or evidence == "favorites" and L("No hay favoritas con estos filtros.\nUsa Fijar en Todas o cambia el nivel o la búsqueda.")
                or hasTerms and L("No hay coincidencias con esta búsqueda.\nPrueba otra zona o quita un filtro.")
                or ratedOnly and L("No hay rutas con oro/h.\nDesactiva el filtro para ver las demás.")
                or L("No hay farmeos en solitario con estos requisitos.\nPrueba otro nivel o incluye profesiones."))
            empty:SetShown(#results == 0)
            render()
        end
        for _, tab in ipairs(tabDefinitions) do
            local key, caption, x = tab[1], tab[2], tab[3]
            evidenceTabs[key] = headerButton(caption, 125, x, 128, function()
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
        headerButton(L("Aplicar"), 66, 123, 97, applyLevel)
        headerButton(L("Mi nivel"), 72, 195, 97, function()
            followPlayer = true
            levelBox:ClearFocus()
            setLevel(playerLevel())
        end)
        local professionButton
        professionButton = headerButton(L("Prof.: No"), 92, 278, 97, function()
            includeProfessions = not includeProfessions
            professionButton:SetText(includeProfessions and L("Prof.: Sí") or L("Prof.: No"))
            page = 1; refresh()
        end)
        levelBox:SetScript("OnEnterPressed", guard(L("Nivel de Top farmeos"), applyLevel))
        levelBox:SetScript("OnEscapePressed", function(box)
            box:SetText(tostring(level))
            box:ClearFocus()
        end)
        local ratedButton
        ratedButton = headerButton(L("Solo con oro/h: No"), 155, 381, 97, function()
            ratedOnly, page = not ratedOnly, 1
            ratedButton:SetText(ratedOnly and L("Solo con oro/h: Sí") or L("Solo con oro/h: No"))
            refilter()
        end)
        searchBox:SetScript("OnTextChanged", guard(L("Buscar en Top"), function()
            page = 1; refilter()
        end))
        searchBox:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
        searchBox:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
        prev = button(top, L("Anterior"), 92, 18, 14, function() page = page - 1; render() end)
        nextPage = button(top, L("Siguiente"), 92, 444, 14, function() page = page + 1; render() end)

        for i = 1, pageSize do
            local row = CreateFrame("Button", nil, top)
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            row:SetSize(518, 58)
            row:SetPoint("TOPLEFT", 18, -189 - (i - 1) * 63)
            local background = row:CreateTexture(nil, "BACKGROUND")
            row.background = background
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
            row.sub = label(row, "GameFontHighlightSmall", 36, -24, 270)
            row.sub:SetMaxLines(1)
            row.sub:SetTextColor(.71,.76,.83)
            row.combat = label(row, "GameFontHighlightSmall", 36, -40, 270)
            row.combat:SetMaxLines(1)
            row.amount = label(row, "GameFontNormal", 371, -7, 136)
            row.amount:SetJustifyH("RIGHT")
            row.showLoot = guard(L("Detalle de Top farmeos"), function()
                if not row.entry or row.entry.group then return end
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
                if not row.entry or row.entry.group or not finite(row.entry.spot.map) or row.entry.spot.map <= 0 then return end
                top:Hide()
                actions.map(row.entry.spot, row.entry.areaIndex)
            end
            local function openHUD()
                if row.entry and not row.entry.group and actions.select(row.entry.index, row.entry.areaIndex) ~= false then top:Hide() end
            end
            row.pinButton = button(row, L("Fijar"), 55, 314, 5, function()
                if not row.entry or row.entry.group then return end
                local key = favoriteKey(row.entry)
                if favorites[key] then favorites[key] = nil else favorites[key] = true end
                refilter()
            end)
            row.mapButton = button(row, L("Mapa"), 60, 373, 5, mapRoute)
            row.hudButton = button(row, L("Abrir HUD"), 70, 437, 5, openHUD)
            local function toggleGroup()
                if not row.entry or not row.entry.group then return end
                local key = row.entry.groupKey
                expandedGroups[key] = not expandedGroups[key]
                refilter()
            end
            row.groupButton = button(row, L("Ver sectores"), 125, 381, 5, toggleGroup)
            row.groupButton:Hide()
            row:SetScript("OnClick", guard(L("Abrir farmeo"), function(_, mouseButton)
                if row.entry and row.entry.group and mouseButton == "LeftButton" then toggleGroup()
                elseif mouseButton == "LeftButton" then mapRoute()
                elseif mouseButton == "RightButton" then openHUD() end
            end))
            if addon.visual then addon.visual.card(row) end
            -- Native models are loaded only for visible modern cards with a known NPC.
            local portrait, model, fallback, countLabel, cycle, ids, current
            function row.updatePortrait(entry)
                local modern = addon.visual and addon.visual.modern
                if not modern then
                    if portrait then portrait:Hide(); row.portraitKey = nil; if model then model:Hide() end end
                    return
                end
                if not portrait then
                    portrait = CreateFrame("Button", nil, row)
                    portrait:SetSize(84, 76)
                    portrait:SetPoint("TOPLEFT", 12, -12)
                    local border = portrait:CreateTexture(nil, "BACKGROUND")
                    border:SetAllPoints(); border:SetColorTexture(.29,.16,.06,1)
                    -- Keep the fallback above the model until the client reports a load.
                    fallback = CreateFrame("Frame", nil, portrait)
                    fallback:SetAllPoints(portrait)
                    local fallbackIcon = fallback:CreateTexture(nil, "ARTWORK")
                    fallbackIcon:SetPoint("CENTER"); fallbackIcon:SetSize(56,56)
                    fallbackIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                    local ok, result = pcall(CreateFrame, "PlayerModel", nil, portrait)
                    if ok and result and result.SetCreature then
                        model = result
                        model:SetPoint("TOPLEFT", 3, -3); model:SetSize(78, 66)
                        if fallback.SetFrameLevel and model.GetFrameLevel then
                            local level = model:GetFrameLevel()
                            if finite(level) then fallback:SetFrameLevel(level + 1) end
                        end
                        if model.SetScript then
                            pcall(model.SetScript, model, "OnModelLoaded", function() fallback:Hide() end)
                        end
                    end
                    countLabel = portrait:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
                    countLabel:SetPoint("BOTTOM",0,0)
                    portrait:SetScript("OnClick", function()
                        if ids and #ids > 1 then
                            current = (current or 1) % #ids + 1
                            if model then
                                fallback:Show()
                                local okLoad = pcall(model.SetCreature, model, ids[current])
                                if okLoad then model:Show() else model:Hide() end
                            end
                            countLabel:SetText(("%d/%d"):format(current,#ids))
                        end
                    end)
                end
                portrait:Show()
                local value = entry and not entry.group and entry.value
                local source = value and value.model
                local nextIDs = source and (source.npcs or source.enemyIDs)
                    or entry and not entry.group and entry.spot and (entry.spot.enemyIDs or entry.spot.materialNPCs or entry.spot.materialSkinNPCs)
                local key = entry and not entry.group and (entry.spot.id .. ":" .. tostring(entry.areaIndex or 0))
                if key ~= row.portraitKey then
                    row.portraitKey, ids, current = key, nextIDs, 1
                    fallback:Show()
                    if model then model:Hide() end
                    if model and ids and type(ids[1]) == "number" then
                        local okLoad = pcall(model.SetCreature, model, ids[1])
                        if okLoad then model:Show() end
                    end
                end
                countLabel:SetText(ids and #ids > 1 and ("%d/%d"):format(current or 1,#ids) or "")
            end
            rows[i] = row
        end

        layoutTop = function()
            local modern = addon.visual and addon.visual.modern
            topWidth = modern and 1122 or 554
            local shift = topExpanded and bridgeSpace or 0
            top:SetSize(topWidth, topHeight + shift)
            for i, row in ipairs(rows) do
                row:ClearAllPoints()
                row:SetSize(modern and 356 or 518, modern and 176 or 58)
                row.background:SetColorTexture(modern and .16 or .078, modern and .085 or .105,
                    modern and .035 or .15, modern and .96 or (i % 2 == 0 and .95 or .75))
                row:SetPoint("TOPLEFT", 18 + (modern and ((i-1) % 3) * 365 or 0),
                    -189 - (modern and math.floor((i-1)/3) * 184 or (i-1)*63) - shift)
                local function place(widget, x, y, width)
                    widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,y); widget:SetWidth(width)
                end
                place(row.number, modern and 92 or 6, modern and -53 or -21, 26)
                place(row.title, modern and 104 or 36, -7, modern and 242 or 327)
                place(row.sub, modern and 104 or 36, modern and -29 or -24, modern and 242 or 270)
                place(row.combat, modern and 12 or 36, modern and -86 or -40, modern and 332 or 270)
                place(row.amount, modern and 12 or 371, modern and -108 or -7, modern and 320 or 136)
                row.amount:SetJustifyH(modern and "LEFT" or "RIGHT")
                local function placeButton(widget, x, y)
                    widget:ClearAllPoints(); widget:SetPoint("BOTTOMLEFT",x,y)
                end
                placeButton(row.pinButton, modern and 10 or 314, modern and 8 or 5)
                placeButton(row.mapButton, modern and 70 or 373, modern and 8 or 5)
                placeButton(row.hudButton, modern and 134 or 437, modern and 8 or 5)
                placeButton(row.groupButton, modern and 10 or 381, modern and 8 or 5)
                row.updatePortrait(row.entry)
            end
            fitTop()
        end
        if addon.visual then addon.visual.onModeChanged(layoutTop) end
        layoutTop()
        local elapsed = 0
        top:SetScript("OnUpdate", guard(L("Actualizar Top farmeos"), function(_, delta)
            elapsed = elapsed + delta
            if elapsed < .35 then return end
            elapsed = 0
            if market.poll then market.poll() end
            if zoneOnly then
                local observed = playerMap()
                if observed ~= currentZone then
                    currentZone, page = observed, 1
                    refilter()
                end
            end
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
        top:SetScript("OnShow", guard(L("Abrir Top farmeos"), function()
            if zoneOnly then currentZone = playerMap() end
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
            label(help, "GameFontNormalLarge", 56, -16, 292):SetText(L("Cómo empezar"))
            local close = CreateFrame("Button", nil, help, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -4, -4)
            local intro = label(help, "GameFontHighlight", 16, -50, 358)
            intro:SetText(L("Encuentra un lugar adecuado, revisa el mapa y mide el botín real de tu personaje."))
            intro:SetSpacing(3)
            local steps = label(help, "GameFontHighlightSmall", 16, -93, 358)
            steps:SetText(L("|cffffd15c1. Elige|r  Abre Top farmeos para ver opciones acordes a tu nivel.\n\n")
                .. L("|cffffd15c2. Llega|r  Usa Mapa para ver la zona o Abrir HUD para preparar el farmeo.\n\n")
                .. L("|cffffd15c3. Mide|r  En el HUD, pulsa Iniciar antes de farmear. El botín propio y las monedas se registran automáticamente.\n\n")
                .. L("|cffffd15c4. Compara|r  Detén la sesión para guardar el resultado. Auctionator aporta cotizaciones recientes; sin precio disponible se usa el valor de vendedor."))
            steps:SetSpacing(2)
            button(help, L("Top farmeos"), 112, 16, 14, showTop)
            button(help, L("Cerrar"), 82, 290, 14, function() help:Hide() end)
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
            label(journal, "GameFontNormalLarge", 52, -13, 310):SetText(L("Historial de farmeo"))
            label(journal, "GameFontHighlightSmall", 391, -17, 124):SetText(L("Total al terminar"))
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
            for i, caption in ipairs({L("Monedas"), L("Vendedor"), L("Subasta neta")}) do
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
            local lootColumns = {
                {24, 203, "Objeto", "LEFT"}, {230, 41, "Cant.", "RIGHT"},
                {277, 77, "Por unidad", "RIGHT"}, {360, 78, "Total", "RIGHT"},
                {445, 78, "Fuente", "LEFT"},
            }
            local lootHeaders, lootRows, shownLoot, lootPage = {}, {}, {}, 1
            local lootPageSize = 3
            for index, col in ipairs(lootColumns) do
                local heading = label(journal, "GameFontHighlightSmall", col[1], -465, col[2])
                heading:SetJustifyH(col[4])
                heading:SetMaxLines(1)
                heading:SetTextColor(.65, .77, .89)
                heading:SetText(L(col[3]))
                lootHeaders[index] = heading
            end
            for i = 1, lootPageSize do
                local row = {}
                for j, col in ipairs(lootColumns) do
                    local cell = label(journal, "GameFontHighlightSmall", col[1], -481 - (i-1)*17, col[2])
                    cell:SetJustifyH(col[4])
                    cell:SetMaxLines(1)
                    row[j] = cell
                end
                row[4]:SetTextColor(.98, .82, .51)
                lootRows[i] = row
            end
            local emptyLoot = label(journal, "GameFontHighlightSmall", 24, -478, 500)
            local lootCount = label(journal, "GameFontHighlightSmall", 24, -539, 220)
            local previousLoot, nextLoot
            local function drawLoot(emptyMessage)
                local count = #shownLoot
                local offset = (lootPage - 1) * lootPageSize
                emptyLoot:SetShown(count == 0)
                emptyLoot:SetText(emptyMessage or L("Sin detalle de objetos para esta sesión."))
                for _, heading in ipairs(lootHeaders) do heading:SetShown(count > 0) end
                for i, row in ipairs(lootRows) do
                    local item = shownLoot[offset + i]
                    for _, cell in ipairs(row) do cell:SetShown(item ~= nil) end
                    if item then
                        local source = item.source == "Auctionator" and L("Subasta neta")
                            or item.source == "vendedor" and L("Vendedor")
                            or item.source == "sin venta" and L("sin venta") or L("sin valorar")
                        local unit = item.value / item.quantity
                        row[1]:SetText(item.name)
                        row[2]:SetText(tostring(item.quantity))
                        row[3]:SetText(item.value > 0 and ((unit % 1 ~= 0 and "~ " or "") .. journalMoney(math.floor(unit + .5))) or "—")
                        row[4]:SetText(item.value > 0 and journalMoney(item.value) or "—")
                        row[5]:SetText(source)
                    end
                end
                lootCount:SetShown(count > 0)
                lootCount:SetText(L("Objetos %d–%d de %d"):format(offset + 1, math.min(offset + lootPageSize, count), count))
                previousLoot:SetShown(count > lootPageSize)
                nextLoot:SetShown(count > lootPageSize)
                previousLoot:SetEnabled(lootPage > 1)
                nextLoot:SetEnabled(offset + lootPageSize < count)
            end
            previousLoot = button(journal, L("Botín anterior"), 122, 273, journalHeight-556, function()
                if lootPage > 1 then lootPage = lootPage - 1; drawLoot() end
            end)
            nextLoot = button(journal, L("Botín siguiente"), 122, 401, journalHeight-556, function()
                if lootPage * lootPageSize < #shownLoot then lootPage = lootPage + 1; drawLoot() end
            end)
            local calibration = label(journal, "GameFontHighlightSmall", 24, -562, 500)
            calibration:SetMaxLines(1)
            local selectedRow, selectedSpot, selectedMaterial
            local pageLabel = label(journal, "GameFontHighlightSmall", 16, -314, 186)
            pageLabel:SetMaxLines(1)
            local previousPage = button(journal, L("Anterior"), 70, 206, journalHeight-332, function()
                if journalPage > 1 then journalPage = journalPage - 1; renderJournal() end
            end)
            local lastPage = 1
            local nextPage = button(journal, L("Siguiente"), 76, 282, journalHeight-332, function()
                if journalPage < lastPage then journalPage = journalPage + 1; renderJournal() end
            end)
            local filterButton = button(journal, L("Solo esta ruta"), 170, 364, journalHeight-332, function()
                if not selectedRow then return end
                preferredResult = selectedRow.record
                filterRoute = not filterRoute and preferredResult.spotID or nil
                journalPage = 1
                renderJournal()
            end)
            local backButton = button(journal,L("Volver a Materiales"),164,158,16,function()
                if selectedMaterial and selectedRow and actions.materials then
                    journal:Hide()
                    actions.materials(tostring(selectedMaterial), selectedRow.record.spotID)
                end
            end)
            local mapButton = button(journal,L("Ver en el mapa"),126,24,16,function()
                if selectedSpot and actions.map then
                    journal:Hide()
                    actions.map(selectedSpot)
                end
            end)
            local copyPanel, copyBox, copyValue
            local copyButton = button(journal,L("Copiar resumen"),162,364,16,function()
                if not selectedRow or not selectedRow.record then return end
                local summary = navigation.journalSummary(selectedRow.record.entry, selectedRow.spotName)
                if not summary then return end
                if not copyPanel then
                    copyPanel = panel(journal, 500, 292, "TuFarmeoForeverJournalCopy")
                    copyPanel:SetFrameStrata("DIALOG")
                    copyPanel:SetFrameLevel((journal:GetFrameLevel() or 1) + 12)
                    copyPanel:SetPoint("CENTER")
                    copyPanel:SetBackdropColor(.045,.055,.073,1)
                    copyPanel:SetBackdropBorderColor(.29,.34,.43)
                    copyPanel:EnableMouse(true)
                    copyPanel:SetClampedToScreen(true)
                    label(copyPanel,"GameFontNormalLarge",16,-12,460):SetText(L("Resumen de la sesión"))
                    label(copyPanel,"GameFontHighlightSmall",16,-37,460):SetText(L("Ctrl+C o Cmd+C para copiar. No se envía nada al chat."))
                    local scroll = CreateFrame("ScrollFrame",nil,copyPanel,"UIPanelScrollFrameTemplate")
                    scroll:SetPoint("TOPLEFT",16,-62)
                    scroll:SetPoint("BOTTOMRIGHT",-36,48)
                    copyBox = CreateFrame("EditBox","TuFarmeoForeverJournalCopyText",scroll)
                    copyBox:SetSize(440,220)
                    copyBox:SetMultiLine(true)
                    copyBox:SetFontObject(GameFontHighlight)
                    copyBox:SetAutoFocus(false)
                    scroll:SetScrollChild(copyBox)
                    copyBox:SetScript("OnEscapePressed",function() copyPanel:Hide() end)
                    copyBox:SetScript("OnTextChanged",function(box,userInput)
                        if userInput and copyValue then
                            box:SetText(copyValue)
                            box:HighlightText()
                        end
                    end)
                    copyPanel:SetScript("OnHide",function()
                        copyBox:ClearFocus()
                        copyValue = nil
                        copyBox:SetText("")
                    end)
                    button(copyPanel,L("Cerrar"),88,396,12,function() copyPanel:Hide() end)
                    journal:HookScript("OnHide",function() copyPanel:Hide() end)
                end
                copyValue = summary
                copyBox:SetText(summary)
                copyPanel:Show()
                copyBox:SetFocus()
                copyBox:HighlightText()
            end)
            local function showLoot(row)
                if copyPanel then copyPanel:Hide() end
                if selectedRow then selectedRow:UnlockHighlight() end
                selectedRow = row and row.record and row or nil
                if selectedRow then selectedRow:LockHighlight() end
                local record = row and row.record
                filterButton:SetEnabled(record ~= nil)
                copyButton:SetShown(record ~= nil)
                selectedSpot = row and row.spot
                local materialID = record and record.entry.materialID
                selectedMaterial = materialID and addon.materials.name(materialID) and materialID or nil
                backButton:SetShown(selectedMaterial ~= nil and actions.materials ~= nil)
                local status, counted
                if selectedMaterial then
                    status, counted = addon.materials.calibrationReceipt(record.entry.calibration)
                elseif record and actions.combatHistory and addon.session.topReceipt then
                    local sessions, character = actions.combatHistory()
                    local _, class = UnitClass("player")
                    status, counted = addon.session.topReceipt(sessions, record.spotID, record.entry, character, playerLevel(), class)
                end
                calibration:SetShown(status ~= nil)
                if status then
                    calibration:SetText(status)
                    if counted then calibration:SetTextColor(.45,.86,.72)
                    elseif counted == false then calibration:SetTextColor(1,.72,.46)
                    else calibration:SetTextColor(.68,.74,.83) end
                end
                mapButton:SetShown(selectedSpot ~= nil and actions.map ~= nil)
                if not record then
                    detailTitle:SetText(L("Resultado de la sesión"))
                    receipt:SetText("")
                    for _, value in ipairs(amounts) do value:SetText("—") end
                    timing:SetText(""); goal:SetText("")
                    shownLoot, lootPage = {}, 1
                    drawLoot(L("Todavía no hay sesiones guardadas."))
                    return
                end
                local entry = record.entry
                local summary = addon.session.recap(entry)
                local function amount(coins) return coins and journalMoney(coins) or L("n/d") end
                detailTitle:SetText(row.spotName)
                receipt:SetText("~ " .. amount(summary.total))
                amounts[1]:SetText(amount(summary.coins))
                amounts[2]:SetText(amount(summary.vendor))
                amounts[3]:SetText(amount(summary.auction))
                local active = math.floor(summary.seconds or 0)
                local rateNote = summary.goldPerHour and L("%.2f oro/h estimado%s"):format(
                    summary.goldPerHour, summary.preliminary and L(" (preliminar)") or "")
                    or active < 60 and L("Muestra corta: sin oro/h") or L("Sin oro/h")
                local wall = summary.wallSeconds and math.floor(summary.wallSeconds)
                local recorded = wall and ("%d:%02d"):format(math.floor(wall/60),wall%60) or L("desconocido")
                timing:SetText(L("%d:%02d activos · tiempo registrado %s · %s%s"):format(
                    math.floor(active/60),active%60,recorded,rateNote,
                    summary.partial and L("  ·  Registro parcial") or ""))
                local g = summary.goal
                if not g then
                    goal:SetText(L("Botín guardado"))
                elseif g.kind=="gold" then
                    goal:SetText(L("Meta guardada: %.1f / %.1f oro estimado"):format(g.count/10000,g.target/10000))
                else
                    goal:SetText(L("Meta guardada: %d / %d %s"):format(g.count,g.target,
                        addon.materials.name(g.itemID) or addon.lootNames and addon.lootNames.name(g.itemID) or type(g.name)=="string" and g.name or (L("Objeto ")..g.itemID)))
                end
                shownLoot, lootPage = journalLoot(entry), 1
                drawLoot()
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
                row:SetScript("OnClick", guard(L("Ver botín de sesión"), showLoot))
                rows[i] = row
            end
            renderJournal = guard(L("Historial"), function()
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
                pageLabel:SetText(L("%d–%d de %d sesiones"):format(
                    #history > 0 and offset + 1 or 0, math.min(offset + pageSize, #history), #history))
                previousPage:SetEnabled(journalPage > 1)
                nextPage:SetEnabled(journalPage < lastPage)
                filterButton:SetText(filterRoute and L("Ver todas las rutas") or L("Solo esta ruta"))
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
                        local pace = summary.goldPerHour and L("%.2f oro/h%s"):format(summary.goldPerHour,
                            summary.preliminary and L(" (preliminar)") or "") or L("sin oro/h")
                        local dateText = entry.capturedAt and type(date)=="function" and date("%d/%m %H:%M", entry.capturedAt) or L("Fecha n/d")
                        row.text:SetText(("|cffffd15c%s|r   %s"):format(dateText, row.spotName))
                        row.meta:SetText(L("Nv. %s · %d:%02d · %s%s%s"):format(entry.level or "?", math.floor(seconds / 60),
                            seconds % 60, pace, (entry.deaths or 0) > 0 and (L(" · Muertes ") .. entry.deaths) or "",
                            summary.partial and L(" · Parcial") or ""))
                        row.sum:SetText(summary.total and ("~ " .. journalMoney(summary.total)) or L("Sin total"))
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

    local settings, refreshSettings
    local placeMinimapButton
    local function buildSettings()
        settings = panel(UIParent, 424, 365, "TuFarmeoForeverSettings")
        settings:SetFrameStrata("DIALOG")
        settings:SetPoint("CENTER")
        settings:EnableMouse(true)
        settings:SetClampedToScreen(true)
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = settings:GetName() end
        local close = CreateFrame("Button", nil, settings, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -5, -4)
        close:SetScript("OnClick", function() settings:Hide() end)
        badge(settings, "settings", "INV_Misc_Gear_01", 18, 12, 26)
        label(settings, "GameFontNormalLarge", 52, -16, 240):SetText(L("Ajustes"))
        label(settings, "GameFontHighlight", 22, -55, 380):SetText(L("Elige el idioma del addon."))
        local note = label(settings, "GameFontHighlightSmall", 22, -128, 380)
        local selected, apply
        local choices, indicators = {}, {}
        local function selectLanguage(key)
            selected = key
            for id, choice in pairs(choices) do
                if id == key then choice:Disable() else choice:Enable() end
                indicators[id]:SetShown(id == key)
            end
            if key == addon.language then apply:Disable() else apply:Enable() end
            note:SetText(L("La interfaz se recargará para aplicar el cambio."))
        end
        local auto = L("Automático") .. " (" .. (addon.clientLanguage == "es" and "Español" or "English") .. ")"
        for _, option in ipairs({{"auto", auto, 168, 22}, {"es", "Español", 98, 198}, {"en", "English", 98, 304}}) do
            local key = option[1]
            local indicator = settings:CreateTexture(nil, "ARTWORK")
            indicator:SetPoint("BOTTOMLEFT", option[4] + 5, 254)
            indicator:SetSize(option[3] - 10, 2)
            indicator:SetColorTexture(.33, .91, .78, 1)
            indicators[key] = indicator
            choices[key] = button(settings, option[2], option[3], option[4], 258, function() selectLanguage(key) end)
        end
        apply = button(settings, L("Aplicar y recargar"), 184, 120, 187, function()
            if selected == addon.language then return end
            if InCombatLockdown and InCombatLockdown() then
                note:SetText(L("Espera a salir de combate."))
                return
            end
            TuFarmeoForeverDB.language = selected
            note:SetText(L("Cambio guardado. Usa /reload."))
            local reload = ReloadUI or C_UI and C_UI.Reload
            if reload then reload() end
        end)
        accent(settings, 22, 188, 380, 1, .21, .27, .35)
        label(settings, "GameFontHighlight", 22, -213, 175):SetText(L("Interfaz"))
        local mode = CreateFrame("Button", "TuFarmeoForeverModeToggle", settings)
        mode:SetSize(196, 26)
        mode:SetPoint("TOPLEFT", 206, -207)
        local track = mode:CreateTexture(nil, "BACKGROUND")
        track:SetAllPoints(); track:SetColorTexture(.07,.11,.16,1)
        local knob = mode:CreateTexture(nil, "ARTWORK")
        knob:SetSize(96, 22); knob:SetColorTexture(.18,.43,.44,1)
        local classic = mode:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        classic:SetPoint("LEFT", 10, 0); classic:SetText(L("Clásico"))
        local modern = mode:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        modern:SetPoint("RIGHT", -10, 0); modern:SetText(L("Moderno"))
        local reduce = CreateFrame("CheckButton", "TuFarmeoForeverReduceMotion", settings, "UICheckButtonTemplate")
        reduce:SetSize(24,24); reduce:SetPoint("TOPLEFT", 20, -246)
        label(settings, "GameFontHighlight", 50, -250, 340):SetText(L("Movimiento reducido"))
        local function refreshVisual()
            local isModern = addon.visual.modern
            knob:ClearAllPoints()
            knob:SetPoint(isModern and "RIGHT" or "LEFT", isModern and -2 or 2, 0)
            classic:SetTextColor(1, 1, 1); modern:SetTextColor(1, 1, 1)
            reduce:SetChecked(addon.visual.reduced == true)
        end
        mode:SetScript("OnClick", function()
            addon.visual.setMode(not addon.visual.modern); refreshVisual()
        end)
        reduce:SetScript("OnClick", function()
            addon.visual.setReduced(reduce:GetChecked() == true); refreshVisual()
        end)
        accent(settings, 22, 282, 380, 1, .21, .27, .35)
        label(settings, "GameFontHighlight", 22, -316, 180):SetText(L("Moneda del minimapa"))
        button(settings, L("Restablecer posición"), 174, 228, 20, function()
            TuFarmeoForeverDB.minimapDirection = nil
            if placeMinimapButton then placeMinimapButton() end
        end)
        refreshSettings = function()
            selectLanguage(addon.language)
            refreshVisual()
            local scale = math.min(1, (UIParent:GetWidth() - 16) / 424, (UIParent:GetHeight() - 16) / 365)
            if scale > 0 then settings:SetScale(scale) end
        end
    end

    function addon.openSettings()
        if menu then menu:Hide() end
        if top then top:Hide() end
        if help then help:Hide() end
        if journal then journal:Hide() end
        if actions.closeMaterials then actions.closeMaterials() end
        actions.closeSearch()
        if not settings then buildSettings() end
        refreshSettings()
        settings:Show()
    end

    local function addMinimapButton()
        if minimapButton then return true end
        if not Minimap then return false end
        minimapButton = CreateFrame("Button", "TuFarmeoForeverMinimapButton", Minimap)
        minimapButton:SetSize(32, 32)
        minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
        minimapButton:SetClampedToScreen(true)
        minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        minimapButton:RegisterForDrag("LeftButton")

        local dragX, dragY, dragging, ignoreRelease
        local function direction(x, y)
            if not (finite(x) and finite(y)) then return end
            local magnitude = math.sqrt(x * x + y * y)
            if magnitude > .001 and magnitude < math.huge then return x / magnitude, y / magnitude end
        end

        -- Record a direction instead of a screen coordinate so the coin moves with
        -- the minimap and follows its edge even after a size or UI scale change.
        placeMinimapButton = function(x, y)
            if not x then
                local saved = TuFarmeoForeverDB.minimapDirection
                if type(saved) == "table" then x, y = direction(saved.x, saved.y) end
            end
            if not x then x, y = -.8660254038, -.5 end -- lower left, away from native zoom
            local width, height = Minimap:GetSize()
            if not (finite(width) and finite(height) and width > 0 and height > 0) then return end
            minimapButton:ClearAllPoints()
            minimapButton:SetPoint("CENTER", Minimap, "CENTER", x * width / 2, y * height / 2)
        end

        local function cursorDirection()
            local cx, cy = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local width, height = Minimap:GetSize()
            local x, y = GetCursorPosition()
            if not (finite(cx) and finite(cy) and finite(scale) and scale > 0 and finite(x) and finite(y)
                and finite(width) and finite(height) and width > 0 and height > 0) then return end
            local dx, dy = x / scale - cx, y / scale - cy
            if dx * dx + dy * dy < 16 then return end -- ignore the ambiguous center
            return direction(dx / width, dy / height)
        end
        local function followCursor()
            local x, y = cursorDirection()
            if x then
                dragX, dragY = x, y
                placeMinimapButton(x, y)
            end
        end
        minimapButton:SetScript("OnMouseDown", function(_, mouseButton)
            -- The next real left press clears suppression, including on clients
            -- that do not send OnClick when the previous drag ends.
            if mouseButton == "LeftButton" then ignoreRelease = false end
        end)
        minimapButton:SetScript("OnDragStart", function(self, mouseButton)
            if mouseButton and mouseButton ~= "LeftButton" then return end
            if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
            dragging, ignoreRelease = true, true
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            followCursor()
            self:SetScript("OnUpdate", followCursor)
        end)
        minimapButton:SetScript("OnDragStop", function(self)
            if not dragging then return end
            followCursor()
            if dragX then TuFarmeoForeverDB.minimapDirection = {x = dragX, y = dragY} end
            dragging, dragX, dragY = false, nil, nil
            self:SetScript("OnUpdate", nil)
        end)
        minimapButton:SetScript("OnHide", function(self)
            if not dragging then return end
            dragging, dragX, dragY = false, nil, nil
            self:SetScript("OnUpdate", nil)
            placeMinimapButton()
        end)
        Minimap:HookScript("OnSizeChanged", function() placeMinimapButton(dragX, dragY) end)
        placeMinimapButton()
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

        local width, height = 474, 371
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
        local gear = CreateFrame("Button", "TuFarmeoForeverSettingsButton", menu)
        gear:SetSize(26, 26)
        gear:SetPoint("TOPRIGHT", -41, -9)
        badge(gear, "settings", "INV_Misc_Gear_01", 0, 0, 26)
        gear:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
        gear:SetScript("OnClick", guard(L("Ajustes"), addon.openSettings))
        gear:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(L("Ajustes") .. " · " .. L("Idioma"))
            GameTooltip:Show()
        end)
        gear:SetScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        badge(menu, "compass", "INV_Misc_Map_01", 20, 12, 41)
        label(menu,"GameFontNormalLarge",73,-15,335):SetText("Tu Farmeo Forever")
        local intro = label(menu,"GameFontHighlightSmall",73,-39,350)
        intro:SetText(L("Encuentra tu próxima ruta o retoma tu sesión."))
        intro:SetTextColor(.72,.77,.85)
        local divider = menu:CreateTexture(nil,"ARTWORK")
        divider:SetPoint("TOPLEFT",20,-64)
        divider:SetSize(434,1)
        divider:SetColorTexture(.21,.27,.35,1)
        local refreshSessionCard
        local menuCards = {}
        local entries = {
            {L("Top farmeos"), L("Combate según tu nivel y oro por hora"), showTop, "top", "Ability_DualWield"},
            {L("Abrir HUD"), "", actions.session, "coin", "INV_Misc_Coin_01"},
            {L("Buscar farmeos"), L("Zonas, enemigos y botín"), actions.search, "search", "INV_Misc_Map_01"},
            {L("Materiales"), L("Rutas y precios de subasta"), actions.materials, "ore", "INV_Misc_Bag_10"},
            {L("Historial"), L("Resultados y botín de cada sesión"), showJournal, "journal", "INV_Misc_Book_09"},
            {L("Cómo empezar"), L("Aprende a elegir y medir una ruta"), showHelp, "compass", "INV_Misc_Map_01"},
            {L("Fabricación"), L("Costes y márgenes de recetas"), actions.crafting, "ore", "Trade_Engineering"},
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
                local reasons = {manual="manual", ["gestión"]="servicios", ausencia="ausencia", zona=L("fuera de zona")}
                refreshSessionCard = function()
                    local name, running, paused, reason = actions.sessionStatus()
                    title:SetText(running and L("Volver al HUD") or L("Abrir HUD"))
                    route:SetText(name or "")
                    route:SetTextColor(.73,.79,.87)
                    if paused then
                        desc:SetText(reasons[reason] and (L("En pausa · ") .. L(reasons[reason])) or L("En pausa"))
                        desc:SetTextColor(1,.77,.44)
                        accent:SetColorTexture(1,.72,.30,1)
                    elseif running then
                        desc:SetText(L("En curso"))
                        desc:SetTextColor(.61,.92,.77)
                        accent:SetColorTexture(.38,.85,.65,1)
                    else
                        desc:SetText(L("Sin sesión · ruta seleccionada"))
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
            if addon.visual then addon.visual.card(card); menuCards[i] = card end
        end
        menu:SetScript("OnShow", function()
            refreshSessionCard()
            if addon.visual then for i, card in ipairs(menuCards) do addon.visual.enter(card, i - 1) end end
        end)
        actions.watchSession(function()
            if menu:IsVisible() then refreshSessionCard() end
        end)
        local function openMenu()
            if settings then settings:Hide() end
            if addon.crafting then addon.crafting.close() end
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
        minimapButton:SetScript("OnClick", guard(L("Menú del minimapa"), function(_, mouseButton)
            if ignoreRelease and (not mouseButton or mouseButton == "LeftButton") then return end
            if menu:IsShown() then menu:Hide() else openMenu() end
        end))
        minimapButton:SetScript("OnEnter", function(self)
            if dragging or menu:IsShown() or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Tu Farmeo Forever", 1, .78, .42)
            GameTooltip:AddLine(L("Clic para abrir el panel principal"), .84, .82, .77)
            GameTooltip:AddLine(L("Shift + arrastrar para mover"), .65, .86, .96)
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
