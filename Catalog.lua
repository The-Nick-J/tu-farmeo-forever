local _, addon = ...
local catalog = {}
addon.catalog = catalog
local lootNames = addon.lootNames

local accents = {
    {"áÁ", "a"}, {"éÉ", "e"}, {"íÍ", "i"}, {"óÓ", "o"},
    {"úÚüÜ", "u"}, {"ñÑ", "n"},
}
local function normalize(value)
    value = value:lower()
    for _, pair in ipairs(accents) do
        -- Lua patterns operate on bytes, so replace each complete UTF-8 character.
        for letter in pair[1]:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            value = value:gsub(letter, pair[2])
        end
    end
    return value:gsub("[%p%c]+", " ")
end
catalog.normalize = normalize
function catalog.levelText(spot, area)
    local level = spot.areaMinLevels and spot.areaMinLevels[area] or spot.minLevel
    return level and ("Nv. recomendado %d+"):format(level) or "Nivel sin confirmar"
end

function catalog.rateText(spot)
    if spot.goldPerHour then return ("~%.1f oro/h estimado"):format(spot.goldPerHour) end
end

local function validSpot(spot)
    return type(spot) == "table" and type(spot.id) == "string" and spot.id ~= ""
        and type(spot.name) == "string" and type(spot.zone) == "string"
        and type(spot.target) == "string" and type(spot.loot) == "string" and type(spot.map) == "number"
        and (spot.minLevel == nil or type(spot.minLevel) == "number")
        and (spot.goldPerHour == nil or type(spot.goldPerHour) == "number")
        and (spot.areas == nil or type(spot.areas) == "table" and type(spot.color) == "table")
end

local function localizeSpot(spot)
    local name = lootNames.localize(spot.name)
    local target = lootNames.localize(spot.target)
    local loot = lootNames.localize(spot.loot)
    local focus = (_G.TuFarmeoForeverCombatFocus or {})[spot.id]
    local model = (_G.TuFarmeoForeverOnlineDrops or {})[spot.id]
        or (_G.TuFarmeoForeverClassicDrops or {})[spot.id]
    local localized = {}
    for key, value in pairs(spot) do localized[key] = value end
    localized.name, localized.target, localized.loot = name, target, loot
    if focus and focus.map == spot.map and not spot.entranceNames and not spot.materialOnly then
        localized.openWorldCombat = true
        localized.combatFocus = focus
        local band = (_G.TuFarmeoForeverCombatLevels or {})[spot.id]
        if not localized.minLevel and band then localized.minLevel = band.min end
    end
    local ids = model and (model.npcs or model.enemyIDs) or spot.enemyIDs
    local enemies = addon.enemyNames and addon.enemyNames.list(ids)
    localized.keywords = table.concat({spot.keywords or "", spot.name, spot.loot,
        model and model.targets or "", enemies or ""}, " ")
    localized.searchText = normalize(table.concat({name, spot.zone, loot, target, localized.keywords}, " "))
    return localized
end

function catalog.load(defaults, extra, report)
    local spots, byID = {}, {}
    for index, spot in ipairs(defaults) do
        spots[index], byID[spot.id] = localizeSpot(spot), index
    end
    if extra == nil then return spots end
    if type(extra) ~= "table" then report("Catálogo", "Formato de catálogo local inválido."); return spots end
    for index, spot in ipairs(extra) do
        if validSpot(spot) then
            local position = byID[spot.id] or #spots + 1
            spots[position], byID[spot.id] = localizeSpot(spot), position
        else
            report("Catálogo", ("Entrada local %d inválida."):format(index))
        end
    end
    return spots
end

local function suitability(spot, level, itemLevel, class)
    if level and spot.minLevel and level < spot.minLevel then
        return 4, ("Requiere Nv. %d+"):format(spot.minLevel)
    end
    if spot.recommendedClass and class ~= spot.recommendedClass then return 3, "Clase recomendada distinta" end
    if itemLevel and spot.minItemLevel and itemLevel < spot.minItemLevel then
        return 3, ("Equipo recomendado %d+"):format(spot.minItemLevel)
    end
    if spot.groupSuggested then return 3, "Evalúa equipo y grupo" end
    if spot.profession then return 3, "Requiere " .. spot.profession end
    if not level or not spot.minLevel then return 2, "Nivel sin confirmar" end
    if not spot.minItemLevel or not itemLevel then return 1, "Equipo sin validar" end
    return 0, "Cumples nivel y equipo"
end

function catalog.search(spots, query, level, itemLevel, class, map, personalRate)
    local words, results = {}, {}
    local normalized = normalize(query)
    if normalized:match("^%s*oro%s*$") then normalized = "" end
    for word in normalized:gmatch("%S+") do words[#words + 1] = word end
    for index, spot in ipairs(spots) do
        if not spot.materialOnly and (not map or spot.map == map) then
            local haystack = spot.searchText or normalize(table.concat({spot.name, spot.zone, spot.loot,
                spot.target or "", spot.keywords or ""}, " "))
            local matches = true
            for _, word in ipairs(words) do
                if not haystack:find(word, 1, true) then matches = false; break end
            end
            if matches then
                local priority, fit = suitability(spot, level, itemLevel, class)
                results[#results + 1] = {spot = spot, index = index, priority = priority, fit = fit, measured = personalRate(spot)}
            end
        end
    end
    table.sort(results, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        local aRate = a.measured or a.spot.goldPerHour or -1
        local bRate = b.measured or b.spot.goldPerHour or -1
        if aRate ~= bRate then return aRate > bRate end
        return a.index < b.index
    end)
    return results
end
