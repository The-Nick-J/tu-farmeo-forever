local _, addon = ...
local L = addon.L or function(text) return text end
local enemyNames = {}
addon.enemyNames = enemyNames

-- WoW Forever esMX client captures, QuestieDB commit 3d6ad7a.
local names = {
    [428] = "Cóndor temible",
    [1024] = "Múrloc Branquiazul",
    [1027] = "Guerrero Branquiazul",
}

function enemyNames.list(ids, limit, forSearch)
    if addon.english and not forSearch then return end
    if type(ids) ~= "table" then return end
    local labels = {}
    local extra = _G.TuFarmeoForeverEnemyNames or {}
    local missing = 0
    for _, id in ipairs(ids) do
        if type(id) == "number" and id > 0 and id < math.huge and id % 1 == 0 then
            local label = names[id] or extra[id]
            if label and (not limit or #labels < limit) then
                labels[#labels + 1] = label
            else
                missing = missing + 1
                if not limit and not forSearch then labels[#labels + 1] = L("PNJ #%.0f (nombre esMX pendiente)"):format(id) end
            end
        end
    end
    if #labels == 0 then return end
    if limit and missing > 0 then labels[#labels + 1] = ("+%d"):format(missing) end
    return table.concat(labels, ", ")
end

function enemyNames.targetText(spot)
    local online = _G.TuFarmeoForeverOnlineDrops or {}
    local classic = _G.TuFarmeoForeverClassicDrops or {}
    local model = online[spot.id] or classic[spot.id]
    local labels = addon.english and model and model.targets or enemyNames.list(spot.enemyIDs) or model and enemyNames.list(model.enemyIDs or model.npcs, 3)
    if not labels then return spot.target end
    if spot.target == "" then return labels end
    return labels .. " · " .. spot.target
end
