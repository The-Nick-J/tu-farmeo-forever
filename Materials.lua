local _, addon = ...
local L = addon.L or function(text) return text end
local materials = {}
addon.materials = materials

-- Common materials are curated, not a claim about today's auction volume.
materials.catalog = {
    {4306, "Paño de seda", "Silk Cloth", "Tela"},
    {2589, "Paño de lino", "Linen Cloth", "Tela"},
    {2592, "Paño de lana", "Wool Cloth", "Tela"},
    {4338, "Paño de tejido mágico", "Mageweave Cloth", "Tela"},
    {14047, "Paño rúnico", "Runecloth", "Tela"},
    {14256, "Tela vil", "Felcloth", "Tela"},
    {2770, "Mena de cobre", "Copper Ore", "Minería"},
    {2771, "Mena de estaño", "Tin Ore", "Minería"},
    {2772, "Mena de hierro", "Iron Ore", "Minería"},
    {3858, "Mena de mitril", "Mithril Ore", "Minería"},
    {10620, "Mena de torio", "Thorium Ore", "Minería"},
    {2775, "Mena de plata", "Silver Ore", "Minería"},
    {2447, "Flor de paz", "Peacebloom", "Herboristería"},
    {2449, "Raíz de tierra", "Earthroot", "Herboristería"},
    {2450, "Brezospina", "Briarthorn", "Herboristería"},
    {2452, "Cardopresto", "Swiftthistle", "Herboristería", "Cardo veloz"},
    {765, "Hojaplata", "Silverleaf", "Herboristería"},
    {785, "Marregal", "Mageroyal", "Herboristería"},
    {3820, "Alga estranguladora", "Stranglekelp", "Herboristería"},
    {13464, "Sansam dorado", "Golden Sansam", "Herboristería"},
    {7067, "Tierra elemental", "Elemental Earth", "Otros"},
    {7075, "Núcleo de tierra", "Core of Earth", "Otros"},
    {13926, "Perla de oro", "Golden Pearl", "Otros"},
    {2318, "Cuero ligero", "Light Leather", "Desuello"},
    {2319, "Cuero medio", "Medium Leather", "Desuello", "Cuero mediano"},
    {4234, "Cuero pesado", "Heavy Leather", "Desuello"},
    {4304, "Cuero grueso", "Thick Leather", "Desuello"},
    {8170, "Cuero basto", "Rugged Leather", "Desuello"},
    {6889, "Huevo pequeño", "Small Egg", "Invierno", "Huevos pequeños"},
    {8150, "Sal de roca", "Deeprock Salt", "Invierno", "Rock Salt"},
    {17202, "Bola de nieve", "Snowball", "Invierno", "Bolas de nieve"},
}

-- Winter Veil, WoW Forever. Calendar dates are a discovery hint, not a live spawn check.
-- https://worldofwarcraft.blizzard.com/en-gb/news/24315750
-- https://www.wowhead.com/forever/es/guide/holidays/feast-of-winter-veil
materials.winter = {
    [6889] = {hint = "5 galletas · 5 huevos + 5 especias festivas. Compra la leche en una posada.",
        words = "galletas jengibre especias leche ponche cooking gingerbread"},
    [8150] = {hint = "Acebo · 1 sal de roca para la entrega tras rescatar a Metzen. Cocina 300.",
        words = "acebo metzen holly"},
    [17202] = {hint = "Nieve de Vacaciones en Alterac. También se vende en los puestos festivos.",
        words = "nieve vacaciones alterac snow"},
}

function materials.winterSeason()
    local calendar = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    if type(calendar) ~= "function" then return false end
    local ok, now = pcall(calendar)
    if not ok or type(now) ~= "table" or type(now.monthDay) ~= "number" then return false end
    return (now.year == 2026 and now.month == 12 and now.monthDay >= 15)
        or (now.year == 2027 and now.month == 1 and now.monthDay <= 2)
end

local winterRoutes = {
    {id = "material-huevo-mulgore", map = 1412, zone = "Mulgore", name = "Aves de las llanuras",
        target = "Busca las aves carroñeras de nivel 7 a 9 cerca de 45, 47.", loot = "Huevo pequeño",
        materialNPCs = {2970}, minLevel = 7, mobLevels = {min = 7, max = 9}, materialOnly = true,
        nodePoint = {.45, .47}},
    {id = "material-huevo-poniente", map = 1436, zone = "Páramos de Poniente", name = "Carroñeros jóvenes",
        target = "Recorre los campos cerca de 53, 39 y busca aves de nivel 10 a 11.", loot = "Huevo pequeño",
        materialNPCs = {199}, minLevel = 10, mobLevels = {min = 10, max = 11}, materialOnly = true,
        nodePoint = {.53, .39}},
    -- https://azeroth.wiki/forever/map/alterac-mountains/holiday-snow
    {id = "material-nieve-alterac", map = 1416, zone = "Montañas de Alterac", name = "Nieve de Vacaciones",
        target = "Durante el festival busca montones de nieve en torno a 44, 49. Hay ogros cerca.",
        loot = "Bola de nieve", materialOnly = true, seasonalNode = 17202, nodePoint = {.44, .492}},
}
function materials.name(itemID)
    for _, item in ipairs(materials.catalog) do if item[1]==itemID then return addon.english and item[3] or item[2] end end
end

local catalogCategory = {}
for _,item in ipairs(materials.catalog) do catalogCategory[item[1]] = item[4] end
local function number(x)
    return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end
local function positive(x) return number(x) and x > 0 end
local function expectedDrops(profile, itemID)
    for _, row in ipairs(profile and profile.drops or {}) do
        if row[1] == itemID and positive(row[2]) then return row[2], profile.materialStats and row[3] or nil, row[4], row[5], profile.materialStats and row[6] or nil end
    end
end

local minSessions, minTotal, minRun = 2, 900, 300

local function exclusion(entry, itemID, context, scopeMap, gatherTier, seen)
    local age = number(entry.capturedAt) and context.now - entry.capturedAt
    if type(age) ~= "number" or age < 0 or age > 30 * 86400 then return "date" end
    if entry.character ~= context.character or entry.level ~= context.level
        or entry.class and entry.class ~= context.class then return "character" end
    if scopeMap and (entry.scopeMap ~= scopeMap or entry.materialID ~= itemID) then return "route" end
    if gatherTier and entry.gatherTier ~= gatherTier or entry.inconsistentTier == true then return "skill" end
    if entry.nonSolo == true then return "group" end
    if entry.unverifiedGroup == true then return "groupUnknown" end
    if not positive(entry.seconds) or entry.seconds < minRun then return "short" end
    if entry.capture ~= "loot" or entry.captureAvailable ~= true or (entry.skipped or 0) ~= 0
        or type(entry.loot) ~= "table" then return "capture" end
    if type(entry.measurementID) == "string" and seen[entry.measurementID] then return "duplicate" end
end

-- One eligibility path for both the route estimate and a saved run's receipt.
function materials.calibration(entries, itemID, context, scopeMap, gatherTier, inspect)
    local result = {count=0, seconds=0, total=0, reason=inspect and "context" or nil}
    if not context.character or not positive(context.level) or not positive(context.now) then return result end
    result.available = true
    local seen = {}
    for _, entry in ipairs(entries or {}) do
        if type(entry) == "table" then
            local reason = exclusion(entry, itemID, context, scopeMap, gatherTier, seen)
            if entry == inspect then
                result.included, result.reason = reason == nil, reason
            end
            if not reason then
                if type(entry.measurementID) == "string" then seen[entry.measurementID] = true end
                -- A run with zero units still contributes all its active time.
                for _, item in pairs(entry.loot) do
                    if type(item) == "table" and item.itemID == itemID and positive(item.quantity) then
                        result.total = result.total + item.quantity
                    end
                end
                result.seconds, result.count = result.seconds + entry.seconds, result.count + 1
            end
        end
    end
    if result.count >= minSessions and result.seconds >= minTotal then
        result.rate = result.total * 3600 / result.seconds
    end
    return result
end

local function clockText(seconds)
    return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end
function materials.calibrationProgress(count, seconds, ready)
    if ready then return L("%d sesiones propias · %s activos"):format(count, clockText(seconds)) end
    return L("%d/%d sesiones · %s/%s activos"):format(math.min(minSessions, count), minSessions,
        clockText(math.min(minTotal, seconds)), clockText(minTotal))
end

local reasonText = {
    date="Fecha de la sesión no verificable", character="No coincide el personaje o nivel",
    route="La ruta medida no coincide", skill="Cambió el tramo de habilidad",
    group="Recorrido en grupo", groupUnknown="No pude comprobar que jugaras en solitario",
    short="Necesita al menos 5 min activos", capture="Registro de botín incompleto",
    duplicate="Esa medición ya estaba registrada", context="No pude verificar esta medición",
}
function materials.calibrationReceipt(run)
    if type(run) ~= "table" then return L("Tu ritmo · sin confirmación para este registro") end
    if run.included then
        if run.rate ~= nil then return L("Tu ritmo · contó · %.1f u/h medidos"):format(run.rate), true end
        return L("Tu ritmo · contó · ") .. materials.calibrationProgress(run.count, run.seconds), true
    end
    return L("Tu ritmo · no contó: ") .. L(reasonText[run.reason] or reasonText.context), false
end
-- Relative combat throughput, not a prediction of actual kills. Uses the
-- existing ranking curve; the pace is an explicitly assumed max, not game data.
local function combatPace(reference, margin)
    local deficit = math.max(0, 6 - margin)
    local actions = reference / (1 + .075 * deficit + .04 * math.max(0, 4 - margin) ^ 2)
    return actions * (1 - math.min(.65, .02 + .025 * deficit + .025 * math.max(0, 3 - margin) ^ 2))
end

local function routeFits(spot, profile, levelInfo, context)
    if positive(spot.minLevel) and spot.minLevel > context.level then return false end
    if spot.recommendedClass and spot.recommendedClass ~= context.class then return false end
    if positive(spot.minItemLevel) and (not positive(context.itemLevel) or context.itemLevel < spot.minItemLevel) then return false end
    if (spot.groupSuggested or spot.entranceNames or spot.elite or levelInfo and levelInfo.elite)
        and not context.includeGroup then return false end
    if (profile and profile.skinning or spot.profession) and context.skill
        and context.skill(profile and profile.skinning and "Desuello" or spot.profession) == false then return false end
    return true
end

-- Normalize a single finite walk to units/h. No visits are repeated and
-- no respawn is inferred. These are explicit scenarios, not confidence bounds.
local function physicalSteps(path, width, height)
    if type(path) ~= "table" then return end
    local steps, seen, prior = {}, {}, nil
    local maxHop = math.min(480, .12 * math.min(width, height))
    for i, key in ipairs(path) do
        if i > 72 then break end
        if not number(key) or key % 1 ~= 0 or key < 0 or key > 9999 or seen[key] then return end
        local distance = 0
        if prior then
            local dx = (math.floor(key / 100) - math.floor(prior / 100)) * width / 100
            local dy = (key % 100 - prior % 100) * height / 100
            distance = math.sqrt(dx * dx + dy * dy)
            if distance > maxHop then break end
        end
        steps[i], seen[key], prior = distance * 1.5, true, key
    end
    if #steps >= 5 then return steps end
end

local function scenarioWalk(steps, speed, activeFraction)
    local budget, seconds, visited, last = 20 * 60, 0, 0, 0
    for _, distance in ipairs(steps) do
        seconds = seconds + distance / speed + 1.5 + activeFraction * 3.5
        if seconds > budget then break end
        visited, last = visited + 1, seconds
    end
    return visited, last
end

local function selectCircuit(tier, width, height)
    if not tier then return end
    local best, bestPath, bestN, bestTime
    local function try(path)
        local steps = physicalSteps(path, width, height)
        if not steps then return end
        -- Choose based on the same conservative walking baseline for both
        -- speed settings, so mounting changes speed, not the advertised route.
        local n, time = scenarioWalk(steps, 7, .25)
        if n >= 5 and (not best or n > bestN or (n == bestN and time < bestTime - .001)) then
            best, bestPath, bestN, bestTime = steps, path, n, time
        end
    end
    try(tier[3])
    for i, path in ipairs(tier[4] or {}) do if i <= 3 then try(path) end end
    return best, bestPath
end

function materials.nodeScenario(gathering, skill, itemID, context, map)
    local evidence = (context.gatherEvidence or {})[itemID]
    if itemID == 3820 then return end -- underwater path/derivative speed is not modeled
    if not evidence or not positive(skill) or not context.dimensions or type(context.dimensions) ~= "function"
        or not positive(evidence.windows) or evidence.windows < 20
        or not positive(evidence.reporters) or evidence.reporters < 2
        or not positive(evidence.hits) or evidence.hits > evidence.windows then return end
    local tier
    for _, candidate in ipairs(gathering.tiers or {}) do
        -- Thorium evidence in this snapshot is for Small Thorium Veins. Do
        -- not transfer that loot-window fraction to Rich or Heavy veins.
        if candidate[1] <= skill and (itemID ~= 10620 or candidate[1] == 245) then tier = candidate end
    end
    local width, height = context.dimensions(map)
    if not positive(width) or not positive(height) then return end
    local steps, path = selectCircuit(tier, width, height)
    if not steps then return end
    local speed = context.nodeMode == "mounted" and 11.2 or 7
    local perWindow = evidence.hits / evidence.windows
    local additional = (context.measuredStacks or {})[itemID]
    if type(additional) == "table" and additional.object == evidence.object
        and positive(additional.windows) and additional.windows >= 40 and positive(additional.quantity)
        and positive(additional.chance) and additional.chance <= 1 then
        -- Replace both inputs with the other sample together; do not pool
        -- overlapping win counts or apply a different node type's stack size.
        perWindow = additional.quantity * additional.chance
    end
    local inspectedLow = scenarioWalk(steps, speed, .25)
    local inspectedHigh = scenarioWalk(steps, speed, .50)
    if inspectedHigh < 5 then return end
    local low, high = inspectedLow * .25 * perWindow * 3, inspectedHigh * .50 * perWindow * 3
    -- The visible preview is the opening segment of the actual chosen
    -- path, bounded to keep the map light and clearly a reference.
    local trace = {}
    for i = 1, math.min(12, inspectedHigh, inspectedLow) do
        local key = path[i]
        trace[i] = {(math.floor(key / 100) + .5) / 100, (key % 100 + .5) / 100}
    end
    return math.min(low, high), math.max(low, high),
        math.floor(path[1] / 100) + .5, path[1] % 100 + .5, evidence.windows, inspectedLow, trace
end

function materials.addGatheringZones(spots, nodeRows)
    local represented, minimum = {}, {}
    local existing = {}
    for _, spot in ipairs(spots) do
        if spot.id:match("^swiftthistle%-") then
            for _, row in ipairs(nodeRows or {}) do
                if row[1] == 2452 and row[2] == spot.map then
                    local trace, path = {}, row[4][1][3]
                    for i = 1, math.min(12, #path) do
                        local key = path[i]
                        trace[i] = {(math.floor(key / 100) + .5) / 100, (key % 100 + .5) / 100}
                    end
                    if trace[1] then spot.nodePoint = {trace[1][1], trace[1][2], trace = trace} end
                    break
                end
            end
        end
        existing[spot.id] = true
        if spot.id == "badlands-elementales" and spot.materialSplit then spot.materialSplit[8150] = true end
        local sample = (_G.TuFarmeoForeverMaterialDrops or {})[spot.id]
        if sample and sample.focus and (spot.id == "condores" or spot.id == "material-dalaran-tierra"
            or spot.id == "material-badlands-menores" or spot.id == "material-badlands-mayores") then
            spot.nodePoint = {sample.focus[1], sample.focus[2]}
        end
    end
    for _, route in ipairs(winterRoutes) do
        if not existing[route.id] then
            local localized = {}
            for key, value in pairs(route) do localized[key] = value end
            localized.name, localized.zone = L(route.name), L(route.zone)
            localized.target, localized.loot = L(route.target), L(route.loot)
            spots[#spots + 1] = localized
        end
    end
    for _, spot in ipairs(spots) do
        if spot.id:match("^gather%-") then represented[spot.map] = true end
        if spot.map and positive(spot.minLevel) and not spot.profession and not spot.entranceNames then
            minimum[spot.map] = math.min(spot.minLevel, minimum[spot.map] or math.huge)
        end
    end
    for _, row in ipairs(nodeRows or {}) do
        local zone = row[2]
        local starter = addon.access and addon.access.starter
        if not represented[zone] and (not starter or minimum[zone] and minimum[zone] <= addon.access.limit) then
            spots[#spots + 1] = {id = "gather-material-zone-" .. zone, name = L(row[3]), zone = L(row[3]), map = zone,
                target = L("Registra una vuelta de recolección. Detén la sesión al terminar."), loot = L("Recolección"),
                materialOnly = true, minLevel = starter and minimum[zone] or nil}
            represented[zone] = true
        end
    end
end

-- Use existing gathering routes if available, otherwise add read-only zone
-- recommendations. Their positions count describes coverage, not occupancy.
function materials.nodeContext(spots, nodeRows, itemID)
    local result, expanded, represented = {}, {}, {}
    for _, spot in ipairs(spots) do
        expanded[#expanded + 1] = spot
        if spot.id:match("^gather%-") then represented[spot.map] = spot end
    end
    for _, row in ipairs(nodeRows or {}) do
        -- In the starter view, only use gathering routes retained by the catalog filter.
        if row[1] == itemID and (represented[row[2]] or not (addon.access and addon.access.starter)) then
            local zone, tiers = row[2], row[4]
            local route = represented[zone]
            if not route then
                route = {id = "material-zone-" .. zone, name = L(row[3]), zone = L(row[3]), map = zone}
                expanded[#expanded + 1] = route
            end
            result[route.id] = {spawns = tiers[#tiers][2], skillMin = tiers[1][1],
                tiers = tiers, profession = catalogCategory[itemID] == "Herboristería" and "Herboristería" or "Minería",
                nodeLabel = itemID == 2452 and L("Cardopresto de Brezospina") or nil, source = "Forever Nodes / GatherLite"}
        end
    end
    return expanded, result
end

function materials.accessibleTier(gathering, skill)
    if not number(skill) or not positive(gathering.skillMin) or skill < gathering.skillMin then return end
    local tier = {gathering.skillMin, gathering.spawns}
    for _, candidate in ipairs(gathering.tiers or {}) do
        if candidate[1] <= skill then tier = candidate end
    end
    return tier
end

-- Returns numeric recommendations separately from evidenced leads without a
-- trustworthy hourly model. Do not silently fill a top-three with guesses.
-- Wilson ordering for sparse conditional reports. This is not shown as
-- a confidence interval: crowded reports may not be independent.
local function conservativeShare(p, n)
    local z = 1.645
    return (p + z*z/(2*n) - z * math.sqrt(p*(1-p)/n + z*z/(4*n*n))) / (1 + z*z/n)
end

function materials.rank(spots, itemID, context)
    local rows, leads = {}, {}
    if not positive(context.level) then return rows, leads end
    local mobs, classic, levels = context.mobs or {}, context.classic or {}, context.levels or {}
    local nodeRows
    spots, nodeRows = materials.nodeContext(spots, context.nodeRows, itemID)
    local nodes = (context.nodes or {})[itemID] or nodeRows
    local observed = context.observed or {}
    local skinProfiles = context.skins or _G.TuFarmeoForeverMaterialSkin or {}
    for _, spot in ipairs(spots) do
        local profile = observed[spot.id]
        local drop, chance, mixLow, mixHigh, hits = expectedDrops(profile, itemID)
        if not drop then
            profile = mobs[spot.id]
            drop = expectedDrops(profile, itemID)
        end
        local historic = false
        if not drop then
            profile = classic[spot.id]
            drop, historic = expectedDrops(profile, itemID), true
        end
        local levelInfo, gathering = levels[spot.id] or spot.mobLevels, nodes[spot.id]
        local snow = spot.seasonalNode == itemID and spot.nodePoint
        local skin = skinProfiles[spot.id] and skinProfiles[spot.id][itemID]
        local isLeather = catalogCategory[itemID] == "Desuello"
        -- Discard regular corpse-loot leather rows. They are not observations of
        -- skinning and can't explain the material's throughput.
        if isLeather then drop, chance = nil, nil end
        local group = spot.groupSuggested or spot.entranceNames or spot.elite or levelInfo and levelInfo.elite
        if (drop or gathering or skin or snow) and not (spot.materialSplit and spot.materialSplit[itemID]) and routeFits(spot, profile, levelInfo, context) then
            -- Carry the skill-tracking schema into the existing measurement path,
            -- but never treat a skinned corpse as a gathering-node position.
            local scope = gathering or (skin and {profession = "Desuello", skillMin = 1})
            local gatherSkill = scope and context.skillRank and context.skillRank(scope.profession)
            local tier = scope and materials.accessibleTier(scope, gatherSkill)
            local rate, count, seconds
            if not scope or tier then
                local state = materials.calibration((context.sessions or {})[spot.id], itemID, context,
                    spot.map, tier and tier[1])
                if state.available then rate,count,seconds = state.rate,state.count,state.seconds end
            end
            local row = {spot = spot, count = count, seconds = seconds, units = rate, chance = chance,
                itemID = itemID, gatherTier = tier and tier[1], gathering = scope,
                group = group and true or false}
            if positive(hits) and positive(profile.opened) and hits <= profile.opened then
                row.hits, row.opened = hits, profile.opened
            end
            local original = observed[spot.id]
            local focus = original and original.focus
            if focus and positive(focus[1]) and focus[1] < 1 and positive(focus[2]) and focus[2] < 1 then
                row.point, row.pointKind = {focus[1], focus[2]}, "hotspot"
            end
            if tier then
                row.nodeCount = tier[2]
                local key = tier[3] and tier[3][1]
                if number(key) and key >= 0 and key <= 9999 then
                    row.point = {(math.floor(key / 100) + .5) / 100, (key % 100 + .5) / 100}
                    row.pointKind = "node"
                    row.point.nodeKeys = tier[3]
                end
            end
            if skin then
                row.skinChance, row.skinSample = skin[1] / skin[2], skin[2]
                row.evidenceScore = conservativeShare(row.skinChance, row.skinSample)
                row.source = L("Forever Drop Tables · desuello")
                row.skinUnits = skin[3] / skin[2]
                if skin[4] and skin[5] then
                    row.point, row.pointKind = {skin[4], skin[5]}, "hotspot"
                end
                if number(gatherSkill) and gatherSkill < 1 then row.blocked = L("Requiere aprender Desuello") end
            end
            local insufficient = gathering and number(gatherSkill) and positive(gathering.skillMin) and gatherSkill < gathering.skillMin
            if snow then
                row.point, row.pointKind, row.source = snow, "seasonal", "Azeroth Wiki · Forever"
                row.basis = "seasonal"
                local min = context.mapMin and context.mapMin(spot.map)
                if positive(min) and context.level + 3 < min then
                    row.blocked = L("Zona sobre tu nivel (recom. %d+)"):format(math.floor(min))
                end
            end
            if rate ~= nil and not insufficient and not row.blocked then
                row.basis, row.rankScore = "personal", rate
            elseif snow then
                -- A known snow pile alone cannot establish snowballs per hour.
                row.basis = "seasonal"
            elseif skin then
                row.basis = "skinning"
                row.sample = skin[2]
                if not row.blocked and levelInfo and context.level + 3 < levelInfo.max then
                    row.blocked = L("Enemigos sobre tu nivel (Nv. %d)"):format(levelInfo.max)
                end
                -- The public sample is conditional on skinning. It doesn't
                -- tell us how many skins/hour or the full size of each stack.
            elseif gathering then
                row.basis = "nodes"
                row.nodeCount, row.source = row.nodeCount or gathering.spawns, gathering.source
                row.skillMin, row.windows = gathering.skillMin, gathering.windows
                local skill = gatherSkill
                local min = context.mapMin and context.mapMin(spot.map)
                if insufficient then
                    row.nodeCount = 0
                    row.blocked = L("Habilidad insuficiente (mín. ") .. row.skillMin .. ")"
                elseif positive(min) and context.level + 3 < min then
                    row.blocked = L("Zona sobre tu nivel (recom. %d+)"):format(math.floor(min))
                end
                if not row.blocked and context.nodeMode then
                    local low, high, x, y, sample, circuitPoints, trace = materials.nodeScenario(gathering, skill, itemID, context, spot.map)
                    if low then
                        row.basis, row.low, row.high = "nodeScenario", low, high
                        row.units, row.rankScore = (low + high) / 2, low
                        row.x, row.y, row.windows, row.circuitPoints = x, y, sample, circuitPoints
                        row.point, row.pointKind = {x / 100, y / 100, trace = trace}, "node"
                    end
                end
                if row.units == nil and not row.blocked and positive(gathering.unitsPerWindow) and positive(gathering.windowsPerHour)
                    and positive(gathering.routeMinutes) and positive(row.nodeCount) then
                    -- Calibrate before quoting units/hour: pins aren't living nodes.
                    row.units = gathering.unitsPerWindow * math.min(gathering.windowsPerHour, 60 * row.nodeCount / gathering.routeMinutes)
                    row.rankScore = row.units
                end
            elseif historic or not positive(profile.sample) or profile.sample < 10 or row.hits and row.hits < 3 then
                row.basis = historic and "classic" or "small"
                row.drop, row.sample, row.source = drop, profile.sample, profile.source
            elseif not levelInfo or not positive(levelInfo.max) or levelInfo.historical
                or context.level + 3 < levelInfo.max or not positive(profile.pace) or group then
                row.basis = "noPace"
                row.drop, row.sample, row.source = drop, profile.sample, profile.source
            else
                local kills = combatPace(profile.pace, context.level - levelInfo.max)
                row.basis, row.drop, row.kills = "combat", drop, kills
                row.sample, row.source, row.mobLevel = profile.sample, profile.source, levelInfo.max
                row.units = kills * drop
                if number(mixLow) and number(mixHigh) and mixLow >= 0 and mixLow <= drop and mixHigh >= drop then
                    row.mixLow, row.mixHigh = kills * mixLow, kills * mixHigh
                end
                -- Prefer similar estimates backed by more data and a less fragile creature mix.
                local mixAdjusted = row.mixLow and (.75 * row.units + .25 * row.mixLow) or row.units
                local opened = row.opened or profile.sample
                local recoveryEvidence = 1
                if row.opened and positive(profile.lootable) and profile.lootable >= row.opened then
                    recoveryEvidence = .75 + .25 * row.opened / profile.lootable
                end
                local itemEvidence = row.hits and row.hits / (row.hits + 3) or .82
                row.rankScore = mixAdjusted * opened / (opened + 20) * recoveryEvidence * itemEvidence
            end
            if row.basis ~= "personal" and levelInfo then row.mobLevel = levelInfo.max end
            if row.units and row.units > 0 and not row.blocked then
                rows[#rows + 1] = row
            else
                leads[#leads + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.rankScore ~= b.rankScore then return a.rankScore > b.rankScore end
        if a.units ~= b.units then return a.units > b.units end
        return a.spot.id < b.spot.id
    end)
    table.sort(leads, function(a, b)
        if (not a.blocked) ~= (not b.blocked) then return not a.blocked end
        if a.evidenceScore and b.evidenceScore and a.evidenceScore ~= b.evidenceScore then
            return a.evidenceScore > b.evidenceScore
        end
        if (a.nodeCount or 0) ~= (b.nodeCount or 0) then return (a.nodeCount or 0) > (b.nodeCount or 0) end
        if (a.sample or 0) ~= (b.sample or 0) then return (a.sample or 0) > (b.sample or 0) end
        return a.spot.id < b.spot.id
    end)
    return rows, leads
end

function materials.goldPerHour(units, quote)
    if not number(units) or units < 0 or not quote or quote.status ~= "current" or not positive(quote.unit) then return end
    return units * quote.unit * .95 / 10000
end

-- User input is deliberately bounded. Quantities are whole items, not stacks.
function materials.quantity(value)
    if type(value) == "string" then
        if #value > 4 or not value:match("^%d+$") then return end
        value = tonumber(value)
    end
    if number(value) and value >= 1 and value <= 9999 and value % 1 == 0 then return value end
end

function materials.remaining(quantity, inBags)
    local amount = materials.quantity(quantity)
    if not amount then return end
    if number(inBags) and inBags >= 0 and inBags % 1 == 0 then
        return math.max(0, amount - inBags)
    end
    return amount
end

function materials.buyBudget(quantity, quote)
    local count = materials.quantity(quantity)
    if not count or not quote or quote.status ~= "current" or not positive(quote.unit)
        or quote.unit % 1 ~= 0 or quote.unit > 9007199254740991 / count then return end
    return count * quote.unit
end

-- Units/h for nodes normalizes *one* circuit and can't assume the nodes
-- respawn. Stop the time estimate at 20 minutes even if the tooltip
-- expresses the circuit's rate in hourly units.
function materials.planTime(row, quantity)
    local count = materials.quantity(quantity)
    if not (count and row and not row.blocked and positive(row.units)) then return end
    if row.basis ~= "nodeScenario" then return {minutes = math.ceil(60 * count / row.units)} end
    if not positive(row.high) then return end
    local best = 60 * count / row.high
    if best > 20 + 1e-9 then return {outside=true} end
    local cautious = positive(row.low) and 60 * count / row.low or math.huge
    return {minutes=math.ceil(math.min(20,best)), slow=math.ceil(math.min(20,cautious)),
        outside=cautious > 20 + 1e-9}
end
