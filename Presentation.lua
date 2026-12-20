local _, addon = ...
local L = addon.L or function(text) return text end
-- Render copper amounts with the native WoW currency textures.
function addon.money(copper, size, compact)
    if type(copper) ~= "number" or copper < 0 then return "—" end
    size = size or 12
    copper = math.floor(copper + .5)
    local amounts = {math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100}
    local names = {"Gold", "Silver", "Copper"}
    local parts = {}
    for i, amount in ipairs(amounts) do
        if not compact or amount > 0 or i == 3 and #parts == 0 then
            parts[#parts + 1] = ("%d |TInterface\\MoneyFrame\\UI-%sIcon:%d:%d|t"):format(
                amount, names[i], size, size)
        end
    end
    return table.concat(parts, "  ")
end

local path = "Interface\\AddOns\\TuFarmeoForever\\Data\\Icons\\"
local icons = {}
addon.icons = icons
for key in ("compass map target loot vendor auction coin top journal search goal ore clock settings"):gmatch("%a+") do
    icons[key] = path .. key .. ".tga"
end

-- A reversible browsing preference. Keep one catalog and all saved sessions.
local access = {limit = 20}
addon.access = access
function access.routes(all, db)
    access.starter = db.starterView == true and not db.activeSession
    if not access.starter then return all end
    local visible = {}
    for _, spot in ipairs(all) do
        if spot.minLevel and spot.minLevel <= access.limit then
            visible[#visible + 1] = spot
        end
    end
    if #visible > 0 then return visible end
    access.starter = false
    return all
end

function access.command(db, mode)
    if mode == "" then
        print(L("Tu Farmeo Forever · Catálogo ") .. (access.starter and L("inicial (1–20)") or "completo")
            .. L(" · /tf catalogo inicial | completo"))
        return
    end
    if mode ~= "inicial" and mode ~= "completo" then
        print(L("Usa /tf catalogo inicial o /tf catalogo completo."))
        return
    end
    if addon.session.running() then
        print(L("Termina la sesión antes de cambiar el catálogo."))
        return
    end
    db.starterView = mode == "inicial"
    print(L("Tu Farmeo Forever · Catálogo ") .. L(mode) .. L(" seleccionado. Usa /reload para aplicarlo."))
end

function addon.icon(parent, key, x, y, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    tex:SetSize(size, size)
    tex:SetTexture(icons[key])
    return tex
end
