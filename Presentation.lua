local _, addon = ...
local path = "Interface\\AddOns\\TuFarmeoForever\\Data\\Icons\\"
local icons = {}
addon.icons = icons
for key in ("compass map target loot vendor auction coin top journal search goal ore clock"):gmatch("%a+") do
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
        print("Tu Farmeo Forever · Catálogo " .. (access.starter and "inicial (1–20)" or "completo")
            .. " · /tf catalogo inicial | completo")
        return
    end
    if mode ~= "inicial" and mode ~= "completo" then
        print("Usa /tf catalogo inicial o /tf catalogo completo.")
        return
    end
    if addon.session.running() then
        print("Termina la sesión antes de cambiar el catálogo.")
        return
    end
    db.starterView = mode == "inicial"
    print("Tu Farmeo Forever · Catálogo " .. mode .. " seleccionado. Usa /reload para aplicarlo.")
end

function addon.icon(parent, key, x, y, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    tex:SetSize(size, size)
    tex:SetTexture(icons[key])
    return tex
end
