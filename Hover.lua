local _, addon = ...
local L = addon.L or function(text) return text end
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
    return ("%.2f"):format(gold):gsub("%.", addon.english and "." or ",")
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
    local estimate
    if rank then estimate = rank.value else estimate = addon.market.estimate(spot, area) end
    local inner = width - padding * 2
    if rank and rank.personal then
        local note = rank.preliminary and L("TU DATO PRELIMINAR") or L("TU HISTORIAL")
        top = top + label(note .. L("   ·   Precios actuales"), "GameFontNormalSmall", palette.accent,
            padding, top, inner) + 5
        icon(icons.coin, padding, top, 18)
        top = top + label(amount(rank.total) .. L(" oro/h potencial"), "GameFontNormalLarge",
            palette.gold, padding + 24, top, inner - 24) + 8
        top = top + label(L("%d sesiones · %.1f min activos · Botín revalorizado"):format(rank.sessions,
            rank.personalSeconds / 60), "GameFontHighlightSmall", palette.muted, padding, top, inner) + 8
        if (rank.vendorFallback or 0) > 0 then
            top = top + label(L("Incluye botín a vendedor por falta de AH"), "GameFontHighlightSmall",
                palette.warning, padding, top, inner) + 4
        end
        return rule(top, width)
    end
    if not estimate then return top end
    local model = estimate.model
    if not model or (estimate.known == 0 and (not estimate.perKill or estimate.perKill.copper <= 0) and estimate.copper <= 0) then
        top = top + label(model and L("Precios de botín pendientes") or L("Botín sin muestra pública"),
            "GameFontNormal", palette.warning, padding, top, inner) + 6
        for i, quote in ipairs(estimate.quotes or {}) do
            if i > 2 then break end
            local text = L("%s · %s oro/u · %s"):format(quote.name, amount(quote.price),
                quote.auction and L("Subasta neta") or L("Vendedor"))
            top = top + label(text, "GameFontHighlightSmall", palette.muted, padding, top, inner) + 3
        end
        return top + 3
    end

    local per = estimate.perKill
    if not per and type(model.pace) == "number" and model.pace > 0 then
        per = {copper=estimate.copper/model.pace, vendor=estimate.vendor/model.pace, auction=estimate.auction/model.pace}
    end
    if not per then return top end
    local source = (model.classic or rank and rank.classic) and "CLASSIC 1.12" or "FOREVER"
    top = top + label(source .. L(" · COBERTURA PARCIAL"), "GameFontNormalSmall",
        (model.classic or rank and rank.classic) and palette.warning or palette.accent, padding, top, inner) + 5
    local valueLabel = model.skinning and L("≈ %.1f plata/desuello") or L("≈ %.1f plata/baja")
    top = top + label(valueLabel:format((per.copper + per.vendor + per.auction)*100),
        "GameFontNormalLarge", palette.gold, padding, top, inner) + 6
    top = top + label(L("Sin oro/h hasta medir el ritmo"), "GameFontHighlightSmall", palette.muted,
        padding, top, inner) + 5
    local sample = model.opened or model.sample
    if sample and sample > 0 then
        local count = model.opened and L("%d cadáveres abiertos") or L("%d observaciones")
        top = top + label(count:format(sample), "GameFontHighlightSmall", palette.muted, padding, top, inner) + 4
    end
    top = top + label(L("Por baja: %s p monedas · %s p vendedor · %s p AH"):format(
        amount(per.copper*100), amount(per.vendor*100), amount(per.auction*100)),
        "GameFontHighlightSmall", palette.muted, padding, top, inner) + 4
    if rank and type(rank.sessions) == "number" and type(rank.personalSeconds) == "number" and addon.session then
        top = top + label(addon.session.personalProgress(rank.sessions, rank.personalSeconds) .. L(" · mínimo 5 min por sesión"),
            "GameFontHighlightSmall", palette.accent, padding, top, inner) + 4
    end
    local known = {}
    for _, item in ipairs(estimate.items or {}) do known[#known+1] = item end
    table.sort(known, function(a,b)
        local av = (a.units or 0) * (a.unit or 0)
        local bv = (b.units or 0) * (b.unit or 0)
        if av == bv then return a.id < b.id end
        return av > bv
    end)
    local best, fallback, omitted = {}, {}, {}
    for _, item in ipairs(known) do
        local name = addon.lootNames.name(item.id) or ("#" .. item.id)
        if #best < 3 and (item.unit or 0) > 0 then best[#best+1] = name end
        if item.tradeable and item.quote and item.quote.status ~= "current" then fallback[#fallback+1] = name end
    end
    for _, id in ipairs(model.coverageFocus or {}) do
        omitted[#omitted+1] = addon.lootNames.name(id) or ("#" .. id)
    end
    local function list(values)
        if #values <= 3 then return table.concat(values, ", ") end
        local rest = #values - 3
        return table.concat(values, ", ", 1, 3) .. (" +%d"):format(rest)
    end
    if #best > 0 then
        top = top + label(L("Mayor aporte: ") .. list(best), "GameFontHighlightSmall", palette.accent, padding, top, inner) + 4
    end
    if #fallback > 0 then
        top = top + label(L("Sin cotización AH utilizable: ") .. list(fallback), "GameFontHighlightSmall",
            palette.warning, padding, top, inner) + 4
    end
    if #omitted > 0 then
        top = top + label(L("Sin tasa suficiente: ") .. list(omitted), "GameFontHighlightSmall",
            palette.warning, padding, top, inner) + 4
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

local function unitPrice(copper)
    if type(copper) ~= "number" or copper <= 0 then return "—" end
    return addon.money(copper, 12, true)
end

local function lootTable(source, spot, area, top, width)
    local ids = addon.market.lootList(spot, area)
    if #ids == 0 then return top end
    local size = math.max(1, math.min(5, math.floor((UIParent:GetHeight()-top-166)/26)))
    local pages = math.ceil(#ids/size)
    local page = math.max(1, math.min(source.lootPage or 1, pages))
    source.lootPage, source.lootPages = page, pages
    local right = width - padding
    label(L("Por unidad") .. (pages > 1 and L(" · Rueda %d/%d"):format(page,pages) or ""),
        "GameFontNormalSmall", palette.gold, padding, top, right-padding-183)
    label(L("Subasta"), "GameFontNormalSmall", palette.accent, right-182, top, 94, "RIGHT")
    label(L("Vendedor"), "GameFontNormalSmall", palette.muted, right-85, top, 85, "RIGHT")
    top = top + 17
    for i = (page-1)*size+1, math.min(page*size,#ids) do
        local name, art, price, vendor, status, _, quote = addon.market.lootPrice(ids[i])
        borderedIcon(art or icons.loot, padding, top, 22)
        local h = label(name, "GameFontHighlightSmall", palette.text, padding+27, top+4, right-padding-212)
        local age = quote and quote.age
        local a = label(price and (unitPrice(price) .. (type(age) == "number" and L(" · %dd"):format(age) or ""))
            or (status=="not_current" or status=="stale") and L("Antiguo") or "—",
            "GameFontHighlightSmall", palette.accent, right-182, top+4, 94, "RIGHT")
        local v = label(unitPrice(vendor), "GameFontHighlightSmall", palette.text, right-85, top+4, 85, "RIGHT")
        top = top + math.max(26,h+8,a+8,v+8)
    end
    return top + 4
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
    local objective = sector and L(sector.name) or addon.enemyNames.targetText(spot)
    top = detail(L("Objetivo"), objective, icons.target, top, width)
    top = detail(L("Botín"), spot.loot, icons.loot, top, width)
    if rank and addon.market.lootList then top = lootTable(source, spot, area, top, width) end
    if personal ~= nil and not (rank and rank.personal) then
        top = top + label(L("Historial de la ruta · ") .. amount(personal) .. L(" oro/h"), "GameFontNormalSmall",
            palette.accent, padding, top, inner) + 8
    end
    if model then
        top = rule(top, width)
        local credit = L("Tasas · ") .. model.source
        local targets = addon.enemyNames.list(model.enemyIDs or model.npcs, 4) or ((addon.english or not model.npcs) and model.targets)
        if targets then credit = credit .. " · " .. targets end
        top = top + label(credit, "GameFontHighlightSmall", palette.muted, padding, top, inner) + 4
        if hasAuction then
            top = top + label(L("Auctionator · 5 % de comisión al vender"), "GameFontHighlightSmall",
                palette.muted, padding, top, inner) + 4
        end
    end
    if map then
        top = top + label(L("Clic en la moneda para abrir el farmeo"), "GameFontHighlightSmall",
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
