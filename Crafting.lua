local _, addon = ...
local crafting = {}
addon.crafting = crafting

-- Forever item and recipe records. Sources and version caveats are in
-- Data/Fuentes-fabricacion.md. Quantities are per craft.
crafting.recipes = {
    {output=1251, count=1, skill=1, profession=129, kind="firstAid",
        name={"Venda de lino","Linen Bandage"}, quest="The Alliance Needs Linen Bandages! · 20", inputs={{2589,1}}},
    {output=2581, count=1, skill=40, profession=129, kind="firstAid",
        name={"Venda de lino gruesa","Heavy Linen Bandage"}, inputs={{2589,2}}},
    {output=279968, count=1, skill=20, profession=129, kind="firstAid",
        name={"Botiquín de primeros auxilios","First Aid Kit"}, inputs={{1251,3},{159,1}}},
    {output=3575, count=1, skill=125, profession=186, kind="mining",
        name={"Lingote de hierro","Iron Bar"}, quest="Smelt On, Smelt Off · 40", inputs={{2772,1}}},
    {output=3860, count=1, skill=175, profession=186, kind="mining",
        name={"Lingote de mitril","Mithril Bar"}, quest="Smelt On, Smelt Off · 40", inputs={{3858,1}}},
    {output=6657, count=1, skill=85, profession=185, kind="cooking",
        name={"Delicia de pez descarriado sabrosa","Savory Deviate Delight"}, inputs={{6522,1},{2678,1}}},
    {output=251525, count=1, skill=85, skillUnverified=true, profession=185, kind="cooking",
        name={"Delicia de descarrioaleta sabrosa","Savory Whimsyfin Delight"}, inputs={{251524,1},{2678,1}}},
}

-- Match by item ID, never by the localized display name.
function crafting.recipesUsing(id)
    local matches = {}
    for _, recipe in ipairs(crafting.recipes) do
        for _, ingredient in ipairs(recipe.inputs) do
            if ingredient[1] == id then
                matches[#matches + 1] = recipe
                break
            end
        end
    end
    return matches
end

local function validMoney(n)
    return type(n) == "number" and n >= 0 and n < math.huge and n % 1 == 0
end

-- Quotes are provided by the caller. Input vendor *sell* prices cannot be
-- used as purchase costs. Only a current AH quote supplies a purchase cost.
function crafting.evaluate(recipe, getQuote, netAuction)
    local result = {inputs={}, complete=true}
    local cost, rawNet, rawQuoted = 0, 0, true
    for _, input in ipairs(recipe.inputs) do
        local quote = getQuote(input[1]) or {}
        local unit = quote.auctionStatus == "current" and quote.auctionUnitCopper or nil
        if not validMoney(unit) then unit = nil end
        result.inputs[#result.inputs+1] = {id=input[1], count=input[2], unit=unit, status=quote.auctionQuote and quote.auctionQuote.status or quote.auctionStatus}
        if unit then cost = cost + unit * input[2] else result.complete = false end
        if unit and quote.tradeable == true then
            rawNet = rawNet + netAuction(unit) * input[2]
        else
            rawQuoted = false
        end
    end
    if result.complete then result.cost = cost end
    local output = getQuote(recipe.output) or {}
    if validMoney(output.vendorUnitCopper) then result.vendor = output.vendorUnitCopper * recipe.count end
    if output.auctionStatus == "current" and validMoney(output.auctionUnitCopper) and output.tradeable then
        result.auction = netAuction(output.auctionUnitCopper) * recipe.count
    end
    result.outputStatus = output.auctionStatus
    if rawQuoted then result.rawAuction = rawNet end
    if rawQuoted and result.auction then result.craftPremium = result.auction - rawNet end
    if result.cost then
        if result.vendor then result.vendorMargin = result.vendor - result.cost end
        if result.auction then result.auctionMargin = result.auction - result.cost end
    end
    return result
end

function crafting.setup(ui, ranks)
    local L = addon.L
    local frame, title, requirement, lines, summary, index, quest, comparison, verdict
    local lastRevision, sincePoll = nil, 0
    local list, material, returnToMaterials = crafting.recipes, nil, nil
    local context, back
    index = 1
    local function money(n)
        if n == nil then return L("Sin precio vigente") end
        local sign = n < 0 and "-" or ""
        n = math.abs(n)
        if GetCoinTextureString then return sign .. GetCoinTextureString(n) end
        return sign .. tostring(n) .. L(" cobres")
    end
    local function itemName(id)
        local get = C_Item and C_Item.GetItemInfo or GetItemInfo
        local name = get and get(id)
        return addon.lootNames.name(id, name) or name or ("#" .. id)
    end
    local function draw()
        local recipe = list[index]
        context:SetText(material and L("Con %s · Receta %d de %d"):format(itemName(material), index, #list)
            or L("Receta %d de %d"):format(index, #list))
        back:SetShown(returnToMaterials ~= nil)
        local market = addon.market
        local result = crafting.evaluate(recipe, function(id) return market.sessionQuote({id=id}) end, market.netAuctionCopper)
        lastRevision = market.revision
        local language = addon.english and 2 or 1
        title:SetText(recipe.name[language])
        local skills = ranks and ranks()
        local rank = skills and skills[recipe.profession]
        local state = recipe.skillUnverified and L("Habilidad sin confirmar")
            or rank and (rank >= recipe.skill and L("Habilidad suficiente") or L("Habilidad insuficiente"))
            or skills and skills.complete and recipe.kind == "mining" and L("Profesión no aprendida") or L("Habilidad sin confirmar")
        requirement:SetText((recipe.kind == "cooking" and L("Cocina") or recipe.kind == "mining" and L("Minería") or L("Primeros auxilios"))
            .. " · " .. (recipe.skillUnverified and "85–125" or recipe.skill) .. " · " .. state)
        quest:SetText(recipe.quest and (L("Misión") .. " · " .. recipe.quest) or "")
        for i=1,2 do
            local row = result.inputs[i]
            local amount = row and (row.unit and money(row.unit) or row.status == "stale" and L("Precio antiguo") or row.status == "unknownAge" and L("Fecha desconocida") or L("Sin precio vigente"))
            lines[i]:SetText(row and (row.count .. " × " .. itemName(row.id) .. "  ·  " .. amount) or "")
        end
        summary[1]:SetText(L("Coste de compra") .. "  ·  " .. money(result.cost))
        summary[2]:SetText(L("Venta al vendedor") .. "  ·  " .. money(result.vendor))
        summary[3]:SetText(L("Subasta neta") .. "  ·  " .. money(result.auction))
        summary[4]:SetText(L("Margen al vendedor") .. "  ·  " .. money(result.vendorMargin))
        summary[5]:SetText(L("Margen en subasta") .. "  ·  " .. money(result.auctionMargin))
        local delta = result.craftPremium
        comparison:SetText(delta and L("Ingredientes %s · Fabricado %s"):format(money(result.rawAuction), money(result.auction))
            or L("Faltan precios vigentes o algún objeto no admite subasta."))
        if not delta then
            verdict:SetText(L("Sin comparación en subasta"))
            verdict:SetTextColor(.70, .76, .84)
        elseif delta > 0 then
            verdict:SetText(L("Fabricar deja %s más"):format(money(delta)))
            verdict:SetTextColor(.45, .90, .74)
        elseif delta < 0 then
            verdict:SetText(L("Vender los ingredientes deja %s más"):format(money(-delta)))
            verdict:SetTextColor(.99, .76, .48)
        else
            verdict:SetText(L("Mismo valor estimado antes de depósitos"))
            verdict:SetTextColor(.70, .76, .84)
        end
    end
    local function build()
        frame = ui.panel(UIParent, 440, 465, "TuFarmeoForeverCrafting")
        frame:SetFrameStrata("DIALOG")
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        frame:SetClampedToScreen(true)
        ui.label(frame,"GameFontNormalLarge",20,-18,300):SetText(L("Fabricación"))
        context = ui.label(frame,"GameFontHighlightSmall",20,-417,400)
        context:SetTextColor(.66,.79,.87)
        local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -3)
        close:SetScript("OnClick", function() crafting.close() end)
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = frame:GetName() end
        title = ui.label(frame,"GameFontHighlight",20,-52,400)
        requirement = ui.label(frame,"GameFontHighlightSmall",20,-76,400)
        lines, summary = {}, {}
        for i=1,2 do lines[i] = ui.label(frame,"GameFontHighlight",20,-98-(i-1)*23,400) end
        for i=1,5 do summary[i] = ui.label(frame,"GameFontHighlightSmall",20,-150-(i-1)*22,400) end
        quest = ui.label(frame,"GameFontHighlightSmall",20,-265,400)
        local card = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        card:SetPoint("TOPLEFT", 14, -287)
        card:SetSize(412, 77)
        card:SetColorTexture(.042, .105, .134, 1)
        local owned = ui.label(frame,"GameFontHighlightSmall",24,-295,392)
        owned:SetText(L("SI YA TIENES LOS INGREDIENTES · POR FABRICACIÓN"))
        owned:SetTextColor(.66,.79,.87)
        comparison = ui.label(frame,"GameFontHighlightSmall",24,-316,392)
        verdict = ui.label(frame,"GameFontHighlight",24,-339,392)
        ui.label(frame,"GameFontDisableSmall",20,-377,400):SetText(L("Estimación con comisión, sin depósitos ni ventas garantizadas."))
        ui.label(frame,"GameFontDisableSmall",20,-393,400):SetText(L("Confirma que aprendiste la receta antes de comprar."))
        frame:SetScript("OnUpdate", function(_, elapsed)
            sincePoll = sincePoll + elapsed
            if sincePoll < 1 then return end
            sincePoll = 0
            addon.market.poll()
            if addon.market.revision ~= lastRevision then draw() end
        end)
        frame:SetScript("OnHide", function() sincePoll = 0 end)
        ui.button(frame,L("Anterior"),80,20,13,function()
            index = (index - 2) % #list + 1; draw()
        end)
        ui.button(frame,L("Siguiente"),85,108,13,function()
            index = index % #list + 1; draw()
        end)
        ui.button(frame,L("Actualizar"),85,200,13,draw)
        back = ui.button(frame,L("Volver a Materiales"),134,292,13,function()
            local resume = returnToMaterials
            if not resume then return end
            crafting.close()
            resume()
        end)
        frame:Hide()
    end
    function crafting.open(id, onReturn)
        local recipes = id and crafting.recipesUsing(id) or crafting.recipes
        if #recipes == 0 then return false end
        list, material, index = recipes, id, 1
        returnToMaterials = id and type(onReturn) == "function" and onReturn or nil
        if not frame then build() end
        local scale = math.min(1, (UIParent:GetWidth()-16)/440, (UIParent:GetHeight()-16)/465)
        if scale > 0 then frame:SetScale(scale) end
        draw()
        frame:Show()
        return true
    end
    function crafting.close()
        returnToMaterials = nil
        if frame then frame:Hide() end
    end
end
