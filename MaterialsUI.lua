local _, addon = ...
local L = addon.L or function(text) return text end
local materials, market = addon.materials, addon.market
local ui = {}
addon.materialsUI = ui

local assets = "Interface\\Icons\\"
local fallback = {
    [6889] = "INV_Egg_01", [8150] = "INV_Misc_Dust_02", [17202] = "INV_Ammo_Snowball",
    [4306] = "INV_Fabric_Silk_01", [2589] = "INV_Fabric_Linen_01", [2592] = "INV_Fabric_Wool_01",
    [4338] = "INV_Fabric_Mageweave_01", [14047] = "INV_Fabric_PurpleFire_01", [14256] = "INV_Fabric_FelRag",
    [2770] = "INV_Ore_Copper_01", [2771] = "INV_Ore_Tin_01", [2772] = "INV_Ore_Iron_01",
    [3858] = "INV_Ore_Mithril_02", [10620] = "INV_Ore_Thorium_02",
}
function ui.materialTexture(item)
    local fn = C_Item and C_Item.GetItemIconByID or GetItemIcon
    if type(fn) == "function" then
        local ok, icon = pcall(fn, item[1])
        if ok and (not issecretvalue or not issecretvalue(icon)) then
            local kind = type(icon)
            if (kind == "number" and icon > 0 and icon < math.huge) or
                (kind == "string" and icon ~= "") then return icon end
        end
    end
    return assets .. (fallback[item[1]] or "INV_Misc_QuestionMark")
end

local function bagsOnly(id)
    local api = C_Item and C_Item.GetItemCount
    local ok, count
    if type(api) == "function" then
        ok,count = pcall(api,id,false,false,false,false)
    elseif type(GetItemCount) == "function" then
        ok,count = pcall(GetItemCount,id,false,false)
    end
    if ok and (not issecretvalue or not issecretvalue(count)) and type(count) == "number" and count >= 0
        and count <= 9007199254740991 and count % 1 == 0 then return count end
end

local function normalize(value)
    -- Byte-wise lower() can corrupt UTF-8 on Windows before accent folding.
    value = tostring(value or ""):gsub("[A-Z]", string.lower)
    for accented, ordinary in pairs({["á"]="a",["é"]="e",["í"]="i",["ó"]="o",["ú"]="u",["ñ"]="n",["ü"]="u",
        ["Á"]="a",["É"]="e",["Í"]="i",["Ó"]="o",["Ú"]="u",["Ñ"]="n",["Ü"]="u"}) do
        value = value:gsub(accented, ordinary)
    end
    return value:gsub("[%p%s]+", " "):match("^%s*(.-)%s*$")
end

function ui.resolveMaterial(query)
    query = normalize(query)
    if query == "" then return end
    local byID, match = query:match("^%d+$") ~= nil
    for _, item in ipairs(materials.catalog) do
        if byID then
            if query == tostring(item[1]) then return item end
        elseif query == normalize(item[2]) or query == normalize(item[3])
            or item[5] and query == normalize(item[5]) then
            if match and match[1] ~= item[1] then return end
            match = item
        end
    end
    return match
end

local function money(copper)
    return addon.money(copper, 12, false)
end

local function unitPrice(quote, detail)
    if quote.status == "unavailable" then return L("Sin Auctionator") end
    if quote.status == "missing" then return L("Sin datos del escaneo") end
    local base = money(quote.unit)
    if not detail then
        return base .. (quote.status == "stale" and L(" · Antiguo")
            or quote.status == "unknownAge" and L(" · Sin fecha") or "")
    end
    if quote.status == "unknownAge" then return base .. L(" / u · antigüedad desconocida") end
    if quote.age == 0 then return base .. L(" / u · escaneo de hoy") end
    return base .. L(" / u · hace %d d%s"):format(math.floor(quote.age), quote.status == "stale" and L(" (antiguo)") or "")
end

local sources = {
    seasonal = "Solo durante el festival · Sin tasa pública",
    classic = "Referencia Classic; no validada en Forever",
    small = "Pocos datos para estimar",
    noPace = "Falta un ritmo fiable para esta ruta",
    nodes = "Nodos conocidos; falta medir el ritmo",
    skinning = "Desuello observado; mide tu ritmo",
}
local pageSize, panelHeight = 6, 569
local function minutesText(n)
    if n >= 6000 then return L("más de 99 h") end
    if n >= 60 then return ("%d h %02d min"):format(math.floor(n/60), n%60) end
    return n .. " min"
end
local function planLabel(row, quantity)
    local data = materials.planTime(row, quantity)
    if not data then return "" end
    if not data.minutes then return L("Meta: >1 vuelta (20 min)") end
    if data.outside then return L("Meta: ~%d a >20 min"):format(data.minutes) end
    if data.slow and data.slow > data.minutes then return L("Meta: ~%d–%d min activos"):format(data.minutes,data.slow) end
    return L("Meta: ~") .. minutesText(data.minutes) .. L(" activos")
end

function ui.setup(spots, widgets, actions)
    local panel, label, button, guard = widgets.panel, widgets.label, widgets.button, widgets.guard
    local frame, search, refresh, select = nil, nil, nil, 4306
    local page, elapsed, poll, revision, sessionRevision, nodeMode, group = 1, 0, 0, nil, nil, nil, nil
    local matches, amounts, indexByItem = {}, {}, {}
    local useBags, returnSpot, returnItem = false, nil, nil
    for _, item in ipairs(materials.catalog) do
        local winter = materials.winter[item[1]]
        local tags = winter and (" navidad festival de invierno winter veil christmas " .. winter.words) or ""
        indexByItem[item[1]] = normalize(table.concat(item, " ") .. " " .. (addon.translateEnglish and addon.translateEnglish(item[4]) or "") .. tags)
    end
    local rows, cards = {}, {}

    local function build()
        frame = panel(UIParent, 704, panelHeight, "TuFarmeoForeverMaterials")
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        frame:EnableMouse(true)
        frame:SetBackdropColor(.043, .054, .076, 1)
        frame:SetBackdropBorderColor(.34, .39, .50)
        frame:Hide()
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = frame:GetName() end
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -3)
        local function shade(parent, x, y, w, h, r, g, b)
            local t = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
            t:SetSize(w, h); t:SetPoint("TOPLEFT", x, -y)
            t:SetColorTexture(r, g, b, 1)
            return t
        end
        local function field(parent, font, x, y, w, color)
            local t = label(parent, font, x, -y, w)
            t:SetMaxLines(1)
            if color then t:SetTextColor(color[1], color[2], color[3]) end
            return t
        end
        local gold, mute, mint, amber = {1, .80, .45}, {.68, .74, .83}, {.45, .86, .72}, {1, .64, .39}
        local function tint(label, color)
            label:SetTextColor(color[1], color[2], color[3])
        end
        local function quoteTint(quote, normal)
            if quote.status == "stale" or quote.status == "unknownAge" then return amber end
            return quote.status == "current" and normal or mute
        end
        addon.icon(frame, "ore", 18, 11, 22)
        field(frame, "GameFontHighlightLarge", 48, 15, 200):SetText(L("Materiales"))
        local subtitle = field(frame, "GameFontHighlightSmall", 18, 38, 488, mute)
        local returnToTop
        local backToTop = button(frame, L("Volver a Top"), 106, 555, panelHeight - 48, function()
            local resume = returnToTop
            if not resume then return end
            returnToTop = nil
            frame:Hide()
            resume()
        end)
        backToTop:Hide()
        shade(frame, 18, 58, 668, 1, .16, .20, .27)
        shade(frame, 281, 73, 1, 430, .16, .20, .27)

        search = CreateFrame("EditBox", "TuFarmeoForeverMaterialsSearch", frame, "InputBoxTemplate")
        search:SetPoint("TOPLEFT", 22, -74)
        search:SetSize(203, 26)
        search:SetAutoFocus(false)
        search:SetMaxLetters(60)
        search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        search:SetScript("OnArrowPressed", guard(L("Navegar materiales"), function(_, key)
            local delta = key == "UP" and -1 or key == "DOWN" and 1 or 0
            if #matches == 0 or delta == 0 then return end
            local current = 1
            for i, item in ipairs(matches) do if item[1] == select then current = i; break end end
            current = math.max(1, math.min(#matches, current + delta))
            select, page = matches[current][1], math.ceil(current / pageSize)
            refresh()
        end))
        local skipSearchChange
        local winterButton = button(frame, L("Festival de Invierno"), 150, 270, panelHeight - 34, function()
            group, page, returnSpot, returnItem = "Invierno", 1, nil, nil
            skipSearchChange = true
            search:SetText("")
            skipSearchChange = false
            search:ClearFocus()
            refresh()
        end)
        winterButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L("Festival de Invierno · 15 dic – 2 ene"))
            GameTooltip:AddLine(L("Huevo pequeño, sal de roca y bolas de nieve. Comprueba su valor con tu último escaneo."), .8, .88, .98, true)
            GameTooltip:Show()
        end)
        winterButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local clearButton = button(frame, "×", 33, 230, 468, function()
            search:SetText("")
            search:SetFocus()
        end)
        local placeholder = field(frame, "GameFontHighlightSmall", 30, 82, 190, mute)
        placeholder:SetText(L("Buscar: seda, torio, 4306…"))
        local filters = {}
        local filterSpec = {{L("Todo"), false, 18, 46}, {L("Telas"), "Tela", 67, 44},
            {L("Mena"), "Minería", 114, 44}, {L("Hierbas"), "Herboristería", 161, 54}, {L("Cuero"), "Desuello", 218, 49}}
        for i, option in ipairs(filterSpec) do
            local caption, key = option[1], option[2]
            filters[i] = button(frame, caption, option[4], option[3], 434, function()
                group, page = key or nil, 1
                refresh()
            end)
            filters[i].categoryKey = key
        end
        local pager = field(frame, "GameFontHighlightSmall", 103, 414, 108, mute)
        pager:SetJustifyH("CENTER")
        local previous = button(frame, L("Anterior"), 76, 18, 143, function() page = math.max(1, page - 1); refresh() end)
        local following = button(frame, L("Siguiente"), 76, 190, 143, function() page = page + 1; refresh() end)

        for i = 1, pageSize do
            local row = CreateFrame("Button", nil, frame)
            row:SetSize(250, 39)
            row:SetPoint("TOPLEFT", 17, -145 - (i - 1) * 41)
            row.bg = shade(row, 0, 0, 250, 39, .075, .10, .145)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(24, 24); row.icon:SetPoint("LEFT", 7, 0); row.icon:SetTexCoord(.06, .94, .06, .94)
            row.name = field(row, "GameFontHighlight", 38, 5, 207)
            row.price = field(row, "GameFontHighlightSmall", 38, 20, 207, mute)
            row:SetScript("OnClick", guard(L("Seleccionar material"), function(self)
                if self.item then select = self.item[1]; refresh() end
            end))
            if addon.visual then addon.visual.card(row) end
            rows[i] = row
        end

        local activeItem
        local selectedIcon = frame:CreateTexture(nil, "ARTWORK")
        selectedIcon:SetSize(36, 36); selectedIcon:SetPoint("TOPLEFT", 297, -72); selectedIcon:SetTexCoord(.05, .95, .05, .95)
        local selectedName = field(frame, "GameFontHighlightLarge", 344, 73, 339)
        local selectedPrice = field(frame, "GameFontHighlightSmall", 344, 97, 340, gold)
        local recipeButton = button(frame, L("Ver recetas"), 126, 552, panelHeight - 95, function()
            if activeItem and addon.crafting and addon.crafting.open(activeItem[1], function()
                frame:Show()
                refresh(true)
            end) then
                frame:Hide()
            end
        end)
        recipeButton:Hide()
        local quantityLabel = field(frame, "GameFontHighlightSmall", 297, 122, 62, mute)
        quantityLabel:SetText(L("Cantidad"))
        local quantity = CreateFrame("EditBox", "TuFarmeoForeverMaterialsQuantity", frame, "InputBoxTemplate")
        quantity:SetPoint("TOPLEFT", 362, -114)
        quantity:SetSize(53, 26)
        quantity:SetAutoFocus(false)
        quantity:SetMaxLetters(4)
        quantity:SetNumeric(true)
        quantity:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        quantity:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        local function focusQuantity(self)
            self:ClearFocus()
            if quantity:IsShown() then
                quantity:SetFocus()
                quantity:HighlightText()
            end
        end
        search:SetScript("OnTabPressed", focusQuantity)
        search:SetScript("OnEnterPressed", focusQuantity)
        quantity:SetScript("OnTabPressed", function(self)
            self:ClearFocus()
            search:SetFocus()
            search:HighlightText()
        end)
        frame:HookScript("OnHide", function() search:ClearFocus(); quantity:ClearFocus() end)
        local compare = field(frame, "GameFontHighlightSmall", 429, 122, 257, gold)
        local explanation = field(frame, "GameFontHighlightSmall", 297, 150, 387, mute)
        explanation:SetMaxLines(2)
        local modes = {}
        local descriptors = {{L("Solo nodos"), false, 435, 85}, {L("A pie"), "foot", 524, 60}, {L("Montura"), "mounted", 588, 76}}
        for i, descriptor in ipairs(descriptors) do
            local value = descriptor[2] or nil
            local choice = button(frame, descriptor[1], descriptor[4], descriptor[3], 535, function()
                nodeMode = value
                refresh()
            end)
            modes[i] = {widget=choice, value=value}
        end
        local keyboardHint = field(frame, "GameFontHighlightSmall", 18, 444, 249, mute)
        keyboardHint:SetText(L("↑ ↓ Elegir · Tab o Enter: cantidad"))
        local noItem = field(frame, "GameFontHighlight", 18, 151, 245, mute)
        noItem:SetText(L("Sin coincidencias."))
        local usePlan
        for i = 1, 3 do
            local card = CreateFrame("Button", nil, frame)
            card:SetSize(388, 104); card:SetPoint("TOPLEFT", 297, -178 - (i - 1) * 109)
            shade(card, 0, 0, 388, 104, .078, .105, .15)
            card.accent = shade(card, 0, 0, 3, 104, .45, .86, .72)
            card.accent:SetDrawLayer("ARTWORK")
            card.accent:Hide()
            card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            card.title = field(card, "GameFontHighlight", 10, 7, 368)
            card.metrics = field(card, "GameFontHighlight", 10, 26, 365, mint)
            card.meta = field(card, "GameFontHighlightSmall", 10, 43, 368, mute)
            card.rhythm = field(card, "GameFontHighlightSmall", 10, 60, 368, gold)
            card.plan = field(card, "GameFontHighlightSmall", 10, 85, 163, gold)
            card.plan:SetMaxLines(1)
            card.measure = button(card, L("Medir"), 62, 172, 4, function()
                if card.route and actions.measure and actions.measure(card.route) then frame:Hide() end
            end)
            card.usePlan = button(card, L("Usar meta y medir"), 137, 239, 4, function()
                if usePlan then usePlan(card) end
            end)
            card:SetScript("OnEnter", guard(L("Detalle de ruta de material"), function(self)
                local row = self.route
                if not row or not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(row.spot.name)
                if row.gathering and row.gathering.nodeLabel then
                    GameTooltip:AddLine(L("Recolecta ") .. row.gathering.nodeLabel .. L("; este modelo no incluye otras plantas."), .78, .86, .93, true)
                end
                if row.source then GameTooltip:AddLine(L("Fuente: ") .. row.source, .72, .78, .86, true) end
                if row.skinChance then
                    GameTooltip:AddLine(L("Cuero en %.1f %% de %d desuellos · %.2f u/desuello. No es botín al matar."):format(
                        100 * row.skinChance, row.skinSample, row.skinUnits), .78, .86, .93, true)
                end
                if row.hits then
                    GameTooltip:AddLine(L("El material salió en %d de %d cadáveres abiertos. El porcentaje de la ficha es por baja."):format(
                        row.hits,row.opened), .78, .86, .93, true)
                    if row.hits < 10 then
                        GameTooltip:AddLine(L("Pocos hallazgos para esta ruta; el resultado puede variar bastante."), .98, .76, .44, true)
                    end
                elseif row.basis == "combatEvidence" then
                    GameTooltip:AddLine(L("Esta fuente no desglosa cuántos cadáveres dieron el material."), .78, .86, .93, true)
                end
                if row.count then
                    GameTooltip:AddLine(L("Tu ritmo usa sesiones compatibles de los últimos 30 días; mide al menos 5 min activos por sesión."), .57, .8, .73, true)
                end
                if row.mixLow then
                    GameTooltip:AddLine(L("Mezcla observada de enemigos: %.2f–%.2f u/baja."):format(row.mixLow,row.mixHigh),
                        .78, .86, .93, true)
                end
                if row.basis == "nodeScenario" then
                    GameTooltip:AddLine(L("Un recorrido de 20 min con puntos documentados, sin respawn. El mapa muestra el primer tramo, no terreno validado."), .78, .86, .93, true)
                end
                if row.spot.target then GameTooltip:AddLine(row.spot.target,.93,.93,.93,true) end
                if row.point then
                    GameTooltip:AddLine(L("%s: %.0f, %.0f (aprox.)"):format(row.pointKind == "hotspot"
                        and L("Concentración de bajas observadas") or row.pointKind == "seasonal" and L("Nieve de temporada")
                        or L("Inicio del circuito"), row.point[1]*100, row.point[2]*100),
                        .57,.8,.73,true)
                end
                if row.basis=="combatEvidence" then
                    GameTooltip:AddLine(L("Las rutas sin medición se comparan por botín por baja y respaldo de la muestra."), .78, .86, .93, true)
                end
                GameTooltip:AddLine(L("Clic para abrir el mapa."),.57,.8,.73)
                GameTooltip:Show()
            end))
            card:SetScript("OnLeave", function(self)
                if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end)
            card:SetScript("OnClick", guard(L("Mapa de material"), function(self)
                if self.route then frame:Hide(); actions.map(self.route.spot, nil, self.route.point) end
            end))
            cards[i] = card
        end
        local footer = field(frame, "GameFontHighlightSmall", 297, 511, 390, mute)
        footer:SetMaxLines(2)
        footer:SetText(L("Clic en una ruta: mapa · AH neta con 5 % de comisión asumida."))
        local marketHint = field(frame, "GameFontHighlightSmall", 18, 548, 672, mute)
        marketHint:SetText(L("Precios de Auctionator · Escanea desde la casa de subastas para actualizarlos."))

        local activeQuote, changingQuantity, cachedContext
        local quotes = {}
        local function modelFor(selectedItem, suppliedContext, force)
            local gathering = selectedItem[4] == "Minería" or selectedItem[4] == "Herboristería"
            local mode = gathering and nodeMode or nil
            if not force and not suppliedContext and cachedContext
                and cachedContext.item == selectedItem and cachedContext.mode == mode
                and cachedContext.revision == sessionRevision then return cachedContext end
            local context = suppliedContext or actions.context()
            context.nodeMode = mode
            local skill = gathering and context.skillRank and context.skillRank(selectedItem[4])
            local keyDay = type(context.now) == "number" and math.floor(context.now/86400) or nil
            if not force and cachedContext and cachedContext.item == selectedItem and cachedContext.mode == mode
                and cachedContext.revision == sessionRevision and cachedContext.level == context.level
                and cachedContext.skill == skill and cachedContext.character == context.character
                and cachedContext.class == context.class and cachedContext.ilvl == context.itemLevel
                and cachedContext.day == keyDay then return cachedContext end
            local ranked, leads = materials.rank(spots,selectedItem[1],context)
            cachedContext = {item=selectedItem, mode=mode, gathering=gathering, revision=sessionRevision,
                level=context.level, skill=skill, character=context.character, class=context.class, ilvl=context.itemLevel,
                day=keyDay, ranked=ranked, leads=leads}
            return cachedContext
        end
        local knownCount
        local bagCount = field(frame, "GameFontHighlightSmall", 125, 467, 147, mute)
        local updatePlan
        local function readBags()
            knownCount = useBags and activeItem and bagsOnly(activeItem[1]) or nil
        end
        local bags = button(frame, L("Contar bolsas"), 102, 18, 81, function()
            useBags = not useBags
            readBags()
            updatePlan()
        end)
        usePlan = function(card)
            if not (activeItem and card.route and card.route.itemID == activeItem[1]
                and card.measure:IsShown() and actions.measure) then return end
            readBags() -- Recheck inventory at the moment the player accepts the target.
            updatePlan()
            local needed = materials.remaining(amounts[activeItem[1]], knownCount)
            if useBags and knownCount == nil then return end
            if needed and needed > 0 and actions.measure(card.route, needed) then frame:Hide() end
        end
        updatePlan = function()
            local amount = activeItem and amounts[activeItem[1]]
            local needed = materials.remaining(amount, knownCount)
            local budget = materials.buyBudget(needed, activeQuote)
            bags:SetShown(activeItem ~= nil)
            bags:SetText(useBags and L("Bolsas: sí") or L("Contar bolsas"))
            bagCount:SetShown(useBags and activeItem ~= nil)
            bagCount:SetText(knownCount ~= nil and L("Llevas %d"):format(knownCount) or L("Sin lectura de bolsas"))
            if not amount then
                compare:SetText(L("Opcional · compara tiempo y compra"))
            elseif needed == 0 then
                compare:SetText(L("Meta cubierta con tus bolsas"))
            elseif budget then
                compare:SetText((useBags and knownCount ~= nil and L("Faltan %d · compra "):format(needed) or L("Compra al escaneo: ")) .. money(budget))
            else
                compare:SetText(L("Compra: sin cotización vigente"))
            end
            for _, card in ipairs(cards) do
                card.plan:SetText(planLabel(card.route, needed))
                card.usePlan:SetShown(card.route ~= nil and card.measure:IsShown()
                    and needed ~= nil and needed > 0 and (not useBags or knownCount ~= nil))
            end
            marketHint:SetText(amount and
                (useBags and knownCount == nil and L("No pude leer tus bolsas; el cálculo usa la cantidad completa.")
                or L("Meta en tiempo activo, sin viaje. El escaneo no garantiza precio ni stock."))
                or L("Precios de Auctionator · Escanea desde la casa de subastas para actualizarlos."))
        end
        local inventoryEvents = CreateFrame("Frame")
        pcall(inventoryEvents.RegisterEvent,inventoryEvents,"BAG_UPDATE_DELAYED")
        inventoryEvents:SetScript("OnEvent", guard(L("Bolsas de materiales"), function()
            if not useBags or not frame:IsShown() then return end
            readBags()
            updatePlan()
        end))
        quantity:SetScript("OnTextChanged", guard(L("Cantidad de material"), function(self)
            if changingQuantity or not activeItem then return end
            amounts[activeItem[1]] = materials.quantity(self:GetText())
            updatePlan()
        end))
        local function updateQuotes(force)
            if force or revision ~= market.revision then quotes = {} end
            revision = market.revision
            for _, row in ipairs(rows) do
                if row.item then
                    row.icon:SetTexture(ui.materialTexture(row.item))
                    local quote = quotes[row.item[1]] or market.materialQuote(row.item[1])
                    quotes[row.item[1]] = quote
                    row.price:SetText(unitPrice(quote, false))
                    tint(row.price, quoteTint(quote,mute))
                end
            end
            local quote = activeItem and quotes[activeItem[1]]
            activeQuote = quote
            if quote then
                selectedIcon:SetTexture(ui.materialTexture(activeItem))
                selectedPrice:SetText(unitPrice(quote, true))
                tint(selectedPrice, quoteTint(quote,gold))
            end
            for _, card in ipairs(cards) do
                local row = card.route
                if row then
                    tint(card.metrics, row.blocked and amber or row.units ~= nil and mint or mute)
                    if row.basis == "nodeScenario" then
                        local lowGold, highGold = materials.goldPerHour(row.low, quote), materials.goldPerHour(row.high, quote)
                        card.metrics:SetText(L("~%.0f–%.0f u/h · %s"):format(row.low, row.high,
                            lowGold and L("~%.2f–%.2f oro/h neto"):format(lowGold,highGold) or L("sin oro/h de AH")))
                    elseif row.units ~= nil and not row.blocked then
                        local profit = materials.goldPerHour(row.units, quote)
                        card.metrics:SetText(L("%s%.1f u/h · %s"):format(row.basis=="personal" and "" or "~", row.units,
                            profit and L("~%.2f oro/h neto"):format(profit) or L("sin oro/h de AH")))
                    elseif row.basis == "combatEvidence" then
                        card.metrics:SetText(L("%.2f u/baja · sin oro/h medido"):format(row.drop))
                    else
                        card.metrics:SetText(row.blocked or L(sources[row.basis]) or L("Sin estimación"))
                    end
                end
            end
            updatePlan()
        end

        refresh = guard(L("Actualizar materiales"), function(force, suppliedContext)
            local query = normalize(search:GetText())
            placeholder:SetText(group == "Invierno" and L("Buscar en Navidad…") or L("Buscar: seda, torio, 4306…"))
            placeholder:SetShown(query == "")
            clearButton:SetShown(query ~= "")
            matches = {}
            local selectedItem
            for _, item in ipairs(materials.catalog) do
                local index = indexByItem[item[1]]
                local match = group == nil or item[4] == group
                for word in query:gmatch("%S+") do if not index:find(word, 1, true) then match = false; break end end
                if match then
                    matches[#matches + 1] = item
                    if item[1] == select then selectedItem = item end
                end
            end
            selectedItem = selectedItem or matches[1]
            local pages = math.max(1, math.ceil(#matches / pageSize))
            page = math.max(1, math.min(page, pages))
            local first, last = (page - 1) * pageSize + 1, math.min(page * pageSize, #matches)
            local visible = false
            for i = first, last do if matches[i] == selectedItem then visible = true; break end end
            if not visible then selectedItem = matches[first] end
            for _, filter in ipairs(filters) do
                if (filter.categoryKey or nil) == group then filter:Disable() else filter:Enable() end
            end
            pager:SetText(("%d / %d"):format(page,pages))
            if page > 1 then previous:Enable() else previous:Disable() end
            if page < pages then following:Enable() else following:Disable() end
            for i, row in ipairs(rows) do
                row.item = matches[(page - 1) * pageSize + i]
                if addon.visual then addon.visual.deal(row, row.item and row.item[1], i - 1) end
                row:SetShown(row.item ~= nil)
                if row.item then
                    local on = selectedItem == row.item
                    if addon.visual then addon.visual.select(row, on) end
                    row.bg:SetColorTexture(on and .19 or .075, on and .15 or .10, on and .09 or .145, 1)
                    row.name:SetText(materials.name(row.item[1]))
                end
            end
            noItem:SetShown(selectedItem == nil)
            selectedIcon:SetShown(selectedItem ~= nil)
            if activeItem ~= selectedItem then
                activeItem = selectedItem
                readBags()
                changingQuantity = true
                local existingAmount = activeItem and amounts[activeItem[1]]
                quantity:SetText(existingAmount and tostring(existingAmount) or "")
                changingQuantity = false
            end
            local recipeCount = activeItem and addon.crafting and #addon.crafting.recipesUsing(activeItem[1]) or 0
            recipeButton:SetShown(recipeCount > 0)
            if recipeCount > 0 then recipeButton:SetText(L("Ver recetas (%d)"):format(recipeCount)) end
            selectedName:SetWidth(recipeCount > 0 and 200 or 339)
            quantityLabel:SetShown(activeItem ~= nil)
            quantity:SetShown(activeItem ~= nil)
            compare:SetShown(activeItem ~= nil)
            sessionRevision = addon.session and addon.session.revision
            local ranked, leads = {}, {}
            if selectedItem then
                select = selectedItem[1]
                selectedName:SetText(materials.name(selectedItem[1]))
                local model = modelFor(selectedItem, suppliedContext, force == true)
                ranked, leads = model.ranked, model.leads
                for _, option in ipairs(modes) do
                    option.widget:SetShown(model.gathering == true)
                    if option.value == nodeMode then option.widget:Disable() else option.widget:Enable() end
                end
                local hasScenario, minSkill = false, nil
                for _, row in ipairs(ranked) do if row.basis == "nodeScenario" then hasScenario = true; break end end
                for _, row in ipairs(leads) do
                    if row.skillMin and (not minSkill or row.skillMin < minSkill) then minSkill = row.skillMin end
                end
                if model.level < 1 then
                    explanation:SetText(L("Nivel sin confirmar · Vuelve a abrir el menú tras cargar."))
                elseif materials.winter[select] then
                    explanation:SetText(L(materials.winter[select].hint))
                elseif model.gathering and model.skill == 0 then
                    explanation:SetText(L("Aprende ") .. L(selectedItem[4]) .. L(" para estimar el rendimiento."))
                elseif model.gathering and model.skill == nil then
                    explanation:SetText(L("Habilidad sin confirmar · Se muestran puntos documentados."))
                elseif model.gathering and minSkill and model.skill < minSkill then
                    explanation:SetText(L("%s %d · Necesitas al menos %d para estos nodos."):format(L(selectedItem[4]),model.skill,minSkill))
                elseif hasScenario then
                    explanation:SetText(L("%s %d · 20 min · 25–50 %% de puntos útiles · Sin respawn."):format(L(selectedItem[4]),model.skill))
                elseif model.gathering and nodeMode and #ranked == 0 then
                    explanation:SetText(L("%s %d · No hay un recorrido estimable con estos datos."):format(L(selectedItem[4]),model.skill))
                elseif model.gathering then
                    explanation:SetText(("%s %d · %s"):format(L(selectedItem[4]),model.skill,
                        #ranked > 0 and L("Se incluyen tus mediciones.") or L("Puntos documentados; elige un escenario.")))
                else
                    explanation:SetText(#ranked > 0 and L("Tasa y respaldo · Nivel %d · Solo"):format(model.level)
                        or L("Nivel %d · Sin una tasa fiable; consulta las rutas documentadas."):format(model.level))
                end
            else
                cachedContext = nil
                selectedName:SetText(L("Elige un material"))
                selectedPrice:SetText("")
                for _, option in ipairs(modes) do option.widget:Hide() end
                explanation:SetText(L("Prueba el nombre en español, inglés o el ID del objeto."))
            end
            local focused
            if returnSpot and selectedItem and returnItem == selectedItem[1] then
                for _, list in ipairs({ranked,leads}) do
                    for _, row in ipairs(list) do
                        if row.spot.id == returnSpot then focused = row; break end
                    end
                    if focused then break end
                end
                if not focused then explanation:SetText(L("La ruta anterior no está disponible con tu nivel o profesión actual.")) end
            end
            local visibleRoutes = {}
            for i = 1, #cards do
                local row = ranked[i] or leads[i - #ranked]
                visibleRoutes[i] = row
                if row == focused and row then focused = nil end
            end
            if focused then visibleRoutes[#cards] = focused end
            for i, card in ipairs(cards) do
                local row = visibleRoutes[i]
                card.route = row
                card:SetShown(row ~= nil)
                if row then
                    card.measure:SetShown(actions.measure ~= nil and not row.blocked and (not row.gathering or row.gatherTier ~= nil))
                    local isReturn = returnItem == row.itemID and returnSpot == row.spot.id
                    card.accent:SetShown(isReturn)
                    card.title:SetText((isReturn and L("Tu ruta · ") or ranked[i] == row and ("#%d · "):format(i)
                        or L("Ruta · ")) .. row.spot.name)
                    card.rhythm:SetText(row.count ~= nil and
                        (L("Tu ritmo · ") .. materials.calibrationProgress(row.count, row.seconds, row.basis == "personal")) or
                        (card.measure:IsShown() and L("Tu ritmo · Datos del personaje no disponibles") or ""))
                    tint(card.rhythm, row.basis == "personal" and mint or gold)
                    local levelText = row.spot.zone
                    if row.mobLevel then levelText = levelText .. L(" · Nv. %d"):format(row.mobLevel) end
                    local evidence = row.basis == "personal" and L("Medición propia")
                        or row.skinChance and L("%.0f %% · %d desollados"):format(row.skinChance * 100, row.skinSample)
                        or row.hits and row.chance and L("%.0f %% obs. · %d hallazgos"):format(row.chance * 100, row.hits)
                        or row.chance and L("%.0f %% obs. · %d bajas"):format(row.chance * 100, row.sample)
                        or row.drop and L("%.2f u/baja · %d muestras"):format(row.drop, row.sample or 0)
                        or row.nodeCount and (row.nodeCount == 0 and L("Sin puntos accesibles") or
                            L("%d puntos documentados"):format(row.nodeCount)) or L("Sin medición")
                    if row.hits and row.hits < 10 then
                        evidence = evidence .. L(" · pocos datos")
                    end
                    if row.mixLow and (row.mixHigh - row.mixLow) / math.max(row.drop, .01) > .65 then
                        evidence = evidence .. L(" · variable")
                    end
                    if row.gathering and not row.gatherTier and not row.blocked then
                        evidence = evidence .. L(" · habilidad no confirmada")
                    end
                    if row.basis == "nodeScenario" then
                        if row.gathering.nodeLabel then
                            card.meta:SetText(L("Brezospina · inicio ~%.0f, %.0f"):format(row.x,row.y))
                        else
                            card.meta:SetText(L("Circuito · hasta %d puntos · inicio ~%.0f, %.0f"):format(row.circuitPoints, row.x, row.y))
                        end
                    else
                        card.meta:SetText(levelText .. " · " .. evidence)
                    end
                end
            end
            if selectedItem and (not cachedContext or cachedContext.level > 0) and #ranked == 0 and #leads == 0 then
                if select == 6889 then
                    explanation:SetText(L("Primera ruta de huevos desde el nivel 7 en Mulgore."))
                elseif addon.access and addon.access.starter then
                    explanation:SetText(L("Sin recorridos para este material en la vista inicial a tu nivel."))
                else
                    explanation:SetText(L("No hay rutas compatibles con este personaje y material en el catálogo."))
                end
            end
            updateQuotes(force == true)
        end)
        search:SetScript("OnTextChanged", guard(L("Buscar material"), function()
            if not skipSearchChange then page, returnSpot, returnItem = 1, nil, nil; refresh() end
        end))
        frame:SetScript("OnUpdate", guard(L("Cotizaciones de materiales"), function(_, delta)
            elapsed, poll = elapsed + delta, poll + delta
            if elapsed < .5 then return end
            elapsed = 0
            market.poll()
            if addon.session and sessionRevision ~= addon.session.revision then
                poll = 0; refresh()
            elseif poll >= 5 then
                poll = 0
                local previousModel = cachedContext
                local nextModel = activeItem and modelFor(activeItem, actions.context(), false)
                if nextModel and nextModel ~= previousModel then refresh() end
                updateQuotes(true)
            elseif revision ~= market.revision then
                -- A new AH scan changes prices only.
                updateQuotes(false)
            end
        end))
        return function(query, preferredSpot, onReturn)
            returnToTop = type(onReturn) == "function" and onReturn or nil
            winterButton:SetText(materials.winterSeason() and L("Navidad · Rutas") or L("Festival de Invierno"))
            backToTop:SetShown(returnToTop ~= nil)
            subtitle:SetText(returnToTop and L("Desde Top · Cotización del escaneo y rutas para este material")
                or L("Elige qué necesitas · Compara rutas según tu nivel"))
            returnSpot, returnItem = preferredSpot, preferredSpot and tonumber(query) or nil
            if query and query ~= "" then
                group, page, skipSearchChange = nil, 1, true
                search:SetText(query)
                skipSearchChange = false
            end
            readBags()
            refresh(true)
        end
    end

    local openQuery
    return function(query, preferredSpot, onReturn)
        if not frame then openQuery = build() end
        local scale = math.min(1, (UIParent:GetWidth()-16)/704, (UIParent:GetHeight()-16)/panelHeight)
        if scale > 0 then frame:SetScale(scale) end
        if addon.crafting and addon.crafting.close then addon.crafting.close() end
        openQuery(query, preferredSpot, onReturn)
        frame:Show()
    end, function()
        if frame then frame:Hide() end
    end
end
