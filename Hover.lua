local _, addon = ...
local hover = {}
addon.hover = hover

local palette = {
    gold = {1, .83, .49},
    text = {.92, .91, .88},
    muted = {.70, .72, .76},
    accent = {.47, .88, .77},
    warning = {.97, .71, .43},
    rule = {.24, .32, .4, .85},
    tile = {.078, .108, .155, 1},
}
local icons = {
    map = "Interface\\Icons\\INV_Misc_Map_01",
    target = "Interface\\Icons\\Ability_Hunter_SniperShot",
    loot = "Interface\\Icons\\INV_Misc_Bag_10",
    vendor = "Interface\\Icons\\INV_Scroll_03",
    auction = "Interface\\Icons\\INV_Misc_Coin_01",
    coin = "Interface\\MoneyFrame\\UI-GoldIcon",
}
local frame, owner
for key, path in pairs(addon.icons or {}) do
    if icons[key] then icons[key] = path end
end
local labels, textures = {}, {}
local labelCount, textureCount = 0, 0
local padding = 14

local function build()
    frame = CreateFrame("Frame", "TuFarmeoForeverHoverCard", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("TOOLTIP")
    frame:EnableMouse(false)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 13,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(.045, .055, .073, .99)
    frame:SetBackdropBorderColor(.29, .34, .43, .98)
    frame:Hide()
end

local function label(value, font, color, x, y, width, alignment)
    labelCount = labelCount + 1
    local fs = labels[labelCount]
    if not fs then
        fs = frame:CreateFontString(nil, "OVERLAY")
        fs:SetWordWrap(true)
        fs:SetSpacing(2)
        labels[labelCount] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetWidth(width)
    fs:SetFontObject(font)
    fs:SetTextColor(unpack(color))
    fs:SetJustifyH(alignment or "LEFT")
    fs:SetText(value)
    fs:Show()
    return fs:GetStringHeight()
end

local function texture(layer, x, y, width, height)
    textureCount = textureCount + 1
    local tex = textures[textureCount]
    if not tex then
        tex = frame:CreateTexture(nil, layer)
        textures[textureCount] = tex
    else
        tex:SetDrawLayer(layer)
    end
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", x, -y)
    tex:SetSize(width, height)
    tex:Show()
    return tex
end

local function rect(color, x, y, width, height)
    texture("ARTWORK", x, y, width, height):SetColorTexture(unpack(color))
end

local function icon(path, x, y, size)
    local tex = texture("OVERLAY", x, y, size, size)
    tex:SetTexture(path)
    tex:SetVertexColor(1, 1, 1, 1)
    if path == icons.coin then tex:SetTexCoord(0, 1, 0, 1)
    else tex:SetTexCoord(.07, .93, .07, .93) end
end

local function borderedIcon(path, x, y, size)
    rect(palette.rule, x, y, size, size)
    icon(path, x + 1, y + 1, size - 2)
end

local function amount(gold)
    return ("%.2f"):format(gold):gsub("%.", ",")
end

local function rule(top, width)
    rect(palette.rule, padding, top, width - padding * 2, 1)
    return top + 11
end

local function detail(title, body, path, top, width)
    local x = padding + 26
    borderedIcon(path, padding, top + 1, 19)
    local h = label(title, "GameFontNormalSmall", palette.gold, x, top, width - x - padding)
    h = h + 3 + label(body, "GameFontHighlightSmall", palette.text, x, top + h + 3, width - x - padding)
    return top + math.max(h, 20) + 10
end

local function metric(title, amountGold, path, x, top, width)
    rect(palette.tile, x, top, width, 42)
    icon(path, x + 6, top + 6, 12)
    label(title, "GameFontHighlightSmall", palette.muted, x + 22, top + 6, width - 27)
    label(amount(amountGold), "GameFontNormal", amountGold > 0 and palette.text or palette.muted,
        x + 6, top + 23, width - 12)
end

local function marketBlock(top, width, spot, area, rank)
    local estimate = rank and rank.value or addon.market.estimate(spot, area)
    local inner = width - padding * 2
    if rank and rank.personal then
        local note = rank.preliminary and "TU DATO PRELIMINAR" or "TU HISTORIAL"
        top = top + label(note .. "   ·   Precios actuales", "GameFontNormalSmall", palette.accent,
            padding, top, inner) + 5
        icon(icons.coin, padding, top, 18)
        top = top + label(amount(rank.total) .. " oro/h potencial", "GameFontNormalLarge",
            palette.gold, padding + 24, top, inner - 24) + 8
        top = top + label(("%d sesiones · %.1f min activos · Botín revalorizado"):format(rank.sessions,
            rank.personalSeconds / 60), "GameFontHighlightSmall", palette.muted, padding, top, inner) + 8
        return rule(top, width)
    end
    if not estimate then return top end
    local model = estimate.model
    if not model or (estimate.known == 0 and estimate.copper <= 0) then
        top = top + label(model and "Precios de botín pendientes" or "Botín sin muestra pública",
            "GameFontNormal", palette.warning, padding, top, inner) + 6
        for i, quote in ipairs(estimate.quotes or {}) do
            if i > 2 then break end
            local text = ("%s · %s oro/u · %s"):format(quote.name, amount(quote.price),
                quote.auction and "Subasta neta" or "Vendedor")
            top = top + label(text, "GameFontHighlightSmall", palette.muted, padding, top, inner) + 3
        end
        return top + 3
    end

    local adjusted = rank and rank.pace and model.pace and model.pace > 0
    local factor = adjusted and rank.pace / model.pace or 1
    local total = (estimate.copper + estimate.vendor + estimate.auction) * factor
    local reference = model.classic and "CLASSIC 1.12" or "FOREVER"
    reference = reference .. (adjusted and "   ·   AJUSTADO AL NIVEL" or "   ·   REFERENCIA")
    top = top + label(reference, "GameFontNormalSmall", model.classic and palette.warning or palette.accent,
        padding, top, inner) + 5
    icon(icons.coin, padding, top + 2, 18)
    top = top + label("≈ " .. amount(total) .. " oro/h potencial", "GameFontNormalLarge", palette.gold,
        padding + 24, top, inner - 24) + 9

    local cell = (inner - 12) / 3
    metric("Monedas", estimate.copper * factor, icons.coin, padding, top, cell)
    metric("Vendedor", estimate.vendor * factor, icons.vendor, padding + cell + 6, top, cell)
    metric("Subasta neta", estimate.auction * factor, icons.auction, padding + (cell + 6) * 2, top, cell)
    top = top + 50

    local pace = ("%.0f %s/h"):format(adjusted and rank.pace or model.pace, model.skinning and "desuellos" or "bajas")
    local sample = model.opened or model.sample
    local basis = model.classic and "Sin muestra de Forever"
        or sample and sample > 0 and ("%d saqueos%s"):format(sample, sample < 30 and " · muestra pequeña" or "")
        or "Sin muestra confirmada"
    top = top + label(pace .. (adjusted and (" · %.0f%% recuperación"):format(rank.recovery * 100) or " de referencia") .. " · " .. basis,
        "GameFontHighlightSmall", palette.muted, padding, top, inner) + 4

    local flags = {}
    if estimate.missing > 0 then flags[#flags + 1] = ("%d sin precio · parcial"):format(estimate.missing) end
    if rank and rank.difficulty then flags[#flags + 1] = "Combate exigente" end
    if rank and rank.crowded then flags[#flags + 1] = "Zona concurrida" end
    if model.skinning then flags[#flags + 1] = "Requiere Desuello" end
    if model.containers then flags[#flags + 1] = "Incluye almejas" end
    if #flags > 0 then
        top = top + label(table.concat(flags, "   ·   "), "GameFontHighlightSmall", palette.warning,
            padding, top, inner) + 4
    end
    return top + 5, model, estimate.auction > 0
end

local function position(width, height)
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    x, y = x / scale, y / scale
    local left = x + 18
    if left + width > screenWidth - 8 then left = x - width - 18 end
    local top = y - 17
    if top - height < 8 then top = y + height + 18 end
    left = math.max(8, math.min(left, screenWidth - width - 8))
    top = math.max(height + 8, math.min(top, screenHeight - 8))
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

function hover.show(source, spot, area, personal, map, rank)
    if not frame then build() end
    labelCount, textureCount = 0, 0
    local width = math.min(394, UIParent:GetWidth() - 16)
    local inner = width - padding * 2
    rect(palette.gold, padding, 5, 36, 2)
    borderedIcon(icons.map, padding, 15, 35)
    local x = padding + 45
    local heading = label(spot.name, "GameFontNormalLarge", palette.gold, x, 15, width - x - padding)
    local sub = label(spot.zone .. "  ·  " .. addon.catalog.levelText(spot, area),
        "GameFontHighlightSmall", palette.muted, x, 19 + heading, width - x - padding)
    local top = rule(math.max(56, 25 + heading + sub), width)
    local model, hasAuction
    top, model, hasAuction = marketBlock(top, width, spot, area, rank)
    if model then top = rule(top, width) end
    local sectors = (_G.TuFarmeoForeverCombatLevels or {})[spot.id]
    local sector = sectors and sectors.areas and sectors.areas[area]
    local objective = sector and sector.name or addon.enemyNames.targetText(spot)
    top = detail("Objetivo", objective, icons.target, top, width)
    top = detail("Botín", spot.loot, icons.loot, top, width)
    if personal ~= nil and not (rank and rank.personal) then
        top = top + label("Historial de la ruta · " .. amount(personal) .. " oro/h", "GameFontNormalSmall",
            palette.accent, padding, top, inner) + 8
    end
    if model then
        top = rule(top, width)
        local credit = "Tasas · " .. model.source
        local targets = addon.enemyNames.list(model.enemyIDs or model.npcs, 4) or (not model.npcs and model.targets)
        if targets then credit = credit .. " · " .. targets end
        top = top + label(credit, "GameFontHighlightSmall", palette.muted, padding, top, inner) + 4
        if hasAuction then
            top = top + label("Auctionator · 5 % de comisión al vender", "GameFontHighlightSmall",
                palette.muted, padding, top, inner) + 4
        end
    end
    if map then
        top = top + label("Clic en la moneda para abrir el farmeo", "GameFontHighlightSmall",
            palette.muted, padding, top, inner, "RIGHT") + 3
    end

    for i = labelCount + 1, #labels do labels[i]:Hide() end
    for i = textureCount + 1, #textures do textures[i]:Hide() end
    local height = top + 9
    frame:SetSize(width, height)
    if owner ~= source or not frame:IsShown() or height ~= frame.contentHeight then position(width, height) end
    frame.contentHeight = height
    owner = source
    frame:Show()
end

function hover.owns(source)
    return owner == source and frame and frame:IsShown()
end

function hover.hide(source)
    if hover.owns(source) then
        owner = nil
        frame:Hide()
    end
end
