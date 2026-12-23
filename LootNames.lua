local _, addon = ...
local lootNames = {}
addon.lootNames = lootNames

-- ItemSparse.Display_lang for Forever 1.60.1.71139 (esMX), including client hotfixes.
-- Each row also lists the labels accepted by the legacy catalog.
local items = {
    [7973] = {"Almeja de boca grande", "Big-mouth Clam"},
    [785] = {"Marregal", "Mageroyal"},
    [1080] = {"Carne de cóndor dura", "Tough Condor Meat"},
    [1686] = {"Bigote de cerdas", "Bristly Whisker"},
    [1688] = {"Cola blanda larga", "Long Soft Tail"},
    [1701] = {"Garra de basilisco curva", "Curved Basilisk Claw"},
    [1702] = {"Espina de basilisco intacta", "Intact Basilisk Spine"},
    [2450] = {"Brezospina", "Briarthorn"},
    [2452] = {"Cardopresto", "Swiftthistle", "Cardo veloz"},
    [2589] = {"Paño de lino", "Linen Cloth"},
    [2592] = {"Paño de lana", "Wool Cloth"},
    [3860] = {"Barra de mitril", "Mithril Bar"},
    [4304] = {"Cuero grueso", "Thick Leather"},
    [4306] = {"Paño de seda", "Silk Cloth"},
    [4338] = {"Paño de tejido mágico", "Mageweave Cloth"},
    [4339] = {"Madeja de tejido mágico", "Bolt of Mageweave"},
    [4402] = {"Glándula de llamas pequeña", "Small Flame Sac"},
    [4479] = {"Talismán ardiente", "Burning Charm"},
    [4480] = {"Talismán del trueno", "Thundering Charm"},
    [4481] = {"Talismán blasonado", "Cresting Charm"},
    [4556] = {"Fragmento de caparazón moteado", "Speckled Shell Fragment"},
    [4582] = {"Cola tupida suave", "Soft Bushy Tail"},
    [4583] = {"Melena espesa", "Thick Furry Mane"},
    [4587] = {"Plumas de raptor tribal", "Tribal Raptor Feathers"},
    [4588] = {"Calavera de raptor prístino", "Pristine Raptor Skull"},
    [4611] = {"Perla azul", "Blue Pearl", "Blue Pearl, perla azul"},
    [5117] = {"Péndola vibrante", "Vibrant Plume"},
    [5500] = {"Perla iridiscente", "Iridescent Pearl"},
    [5635] = {"Garra afilada", "Sharp Claw"},
    [5637] = {"Colmillo grande", "Large Fang"},
    [6471] = {"Escama descarriada perfecta", "Perfect Deviate Scale"},
    [6522] = {"Pez descarriado", "Deviate Fish"},
    [6657] = {"Delicia de pez descarriado sabrosa", "Savory Deviate Delight"},
    [6889] = {"Huevo pequeño", "Small Egg"},
    [7067] = {"Tierra elemental", "Elemental Earth"},
    [7076] = {"Esencia de tierra", "Essence of Earth"},
    [7078] = {"Esencia de fuego", "Essence of Fire"},
    [7080] = {"Esencia de agua", "Essence of Water"},
    [7082] = {"Esencia de aire", "Essence of Air"},
    [7191] = {"Cableado de fusibles", "Fused Wiring", "Fused Wiring, cableado"},
    [7912] = {"Piedra sólida", "Solid Stone"},
    [8151] = {"Frasco de mojo", "Flask of Mojo"},
    [8153] = {"Atriplex salvaje", "Wildvine", "Enredadera salvaje"},
    [8170] = {"Cuero basto", "Rugged Leather"},
    [8391] = {"Papada de hiena risitas", "Snickerfang Jowl"},
    [8392] = {"Pulmón de jabalí maldito", "Blasted Boar Lung"},
    [8393] = {"Pinza de scorpok", "Scorpok Pincer"},
    [8394] = {"Cerebro de basilisco", "Basilisk Brain"},
    [8396] = {"Molleja de buitre", "Vulture Gizzard"},
    [8483] = {"Faltriquera de agua de Vagayermos", "Wastewander Water Pouch"},
    [8499] = {"Vástago carmesí diminuto", "Tiny Crimson Whelpling"},
    [8845] = {"Champiñón fantasma", "Ghost Mushroom", "Seta fantasma"},
    [10413] = {"Guantes del Colmillo", "Gloves of the Fang"},
    [11166] = {"Fórmula: encantar guantes: desuello", "Formula: Enchant Gloves - Skinning"},
    [11386] = {"Ojo de basilisco fangoso", "Squishy Basilisk Eye"},
    [11404] = {"Ojo de murciélago maligno", "Bat Eye", "Evil Bat Eye"},
    [12207] = {"Huevo gigante", "Giant Egg"},
    [12431] = {"E'ko Nevada", "Winterfall E’ko", "Winterfall E'ko"},
    [12803] = {"Esencia viva", "Living Essence"},
    [12808] = {"Esencia de no-muerto", "Essence of Undeath"},
    [12811] = {"Orbe recto", "Righteous Orb"},
    [12820] = {"Aguardiente Nevada", "Winterfall Firewater"},
    [13496] = {"Receta: poción de Protección contra la Naturaleza superior", "Recipe: Greater Nature Protection Potion", "Poción de protección contra la naturaleza superior"},
    [13926] = {"Perla de oro", "Golden Pearl", "Perla dorada", "Golden Pearl, perla dorada"},
    [14047] = {"Paño rúnico", "Runecloth"},
    [14227] = {"Seda de araña Tejehierro", "Ironweb Spider Silk"},
    [14256] = {"Tela vil", "Felcloth"},
    [14468] = {"Patrón: bolsa de paño rúnico", "Pattern: Runecloth Bag"},
    [15408] = {"Escama de escórpido gruesa", "Heavy Scorpid Scale"},
    [15416] = {"Dragontina negra", "Black Dragonscale", "Escamas de dragón negro"},
    [15417] = {"Cuero de demosaurio", "Devilsaur Leather"},
    [15422] = {"Cuero de sable de hielo", "Frostsaber Leather"},
    [15758] = {"Patrón: guanteletes de demosaurio", "Pattern: Devilsaur Gauntlets"},
    [15772] = {"Patrón: leotardos de demosaurio", "Pattern: Devilsaur Leggings"},
    [16214] = {"Fórmula: encantar brazales: Intelecto superior", "Formula: Enchant Bracer - Greater Intellect", "Intelecto superior para brazales"},
    [16223] = {"Fórmula: encantar arma: escalofrío gélido", "Formula: Enchant Weapon - Icy Chill", "Encantamiento Escalofrío"},
    [16246] = {"Fórmula: encantar brazales: fuerza excelente", "Formula: Enchant Bracer - Superior Strength", "Fuerza superior para brazales"},
    [16252] = {"Fórmula: encantar arma: cruzado", "Formula: Enchant Weapon - Crusader", "Encantamiento Cruzado"},
    [17056] = {"Pluma ligera", "Light Feather"},
    [18512] = {"Ácido de larva", "Larval Acid", "Ácido larval"},
    [19441] = {"Glándula de veneno enorme", "Huge Venom Sac"},
    [19933] = {"Sangre de escórpido resplandeciente", "Glowing Scorpid Blood"},
    [20015] = {"Plumas de raptor viejo", "Elder Raptor Feather", "Elder Raptor Feathers"},
    [20404] = {"Texto Crepuscular codificado", "Encrypted Twilight Text"},
    [20424] = {"Carne de gusano de arena", "Sandworm Meat"},
    [20768] = {"Bolsa de mocos", "Oozing Bag"},
    [20769] = {"Moquillo desagradable", "Disgusting Oozeling"},
    [21228] = {"Valija reforzada con mitril", "Mithril Bound Trunk", "Baúl de mitril abollado"},
    [21150] = {"Valija reforzada con hierro", "Ironbound Trunk", "Iron Bound Trunk", "Ironbound Trunk, Heavy Iron Bound Trunk"},
    [248549] = {"Cajón arrebatado", "Waylaid Supplies", "Waylaid Crate"},
    [251524] = {"Descarrioaleta", "Whimsyfin"},
    [251525] = {"Delicia de descarrioaleta sabrosa", "Savory Whimsyfin Delight"},
    [251526] = {"Receta: delicia de descarrioaleta sabrosa", "Recipe: Savory Whimsyfin Delight"},
}

local captions = {
    ["Equipo BoE"] = "Equipo que se liga al equiparlo",
    ["Rich Thorium Vein"] = "Veta rica de torio",
    ["Thorium"] = "Vetas de torio",
}

local patterns = {}
local function addPattern(alias, localized)
    local pattern = alias:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    patterns[#patterns + 1] = {alias = alias, pattern = "%f[%w\128-\255]" .. pattern .. "%f[^%w\128-\255]",
        name = localized}
end

for _, entry in pairs(items) do
    for index = 2, #entry do addPattern(entry[index], entry[1]) end
end
for alias, localized in pairs(captions) do addPattern(alias, localized) end
table.sort(patterns, function(a, b)
    if #a.alias ~= #b.alias then return #a.alias > #b.alias end
    return a.alias < b.alias
end)

function lootNames.name(id, clientName)
    if addon.english then
        return items[id] and items[id][2] or addon.materials and addon.materials.name(id) or clientName
    end
    if GetLocale and GetLocale() == "esMX" and type(clientName) == "string" and clientName ~= "" then
        return clientName
    end
    if items[id] then return items[id][1] end
    if addon.materials then return addon.materials.name(id) end
end

function lootNames.find(query)
    if type(query) ~= "string" then return end
    local needle = query:lower():gsub("[%p%c]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if addon.materialsUI then
        local item = addon.materialsUI.resolveMaterial(query)
        if item then return item[1], addon.materials.name(item[1]) end
    end
    for id, names in pairs(items) do
        for _, candidate in ipairs(names) do
            local normalized = candidate:lower():gsub("[%p%c]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
            if normalized == needle then return id, addon.english and names[2] or names[1] end
        end
    end
end

function lootNames.quoteID(item)
    -- Some older catalogs used the ID for Long Soft Tail on a Bristly Whisker quote.
    if item.link then return tonumber(item.link:match("item:(%d+)")) or item.id end
    if item.id == 1688 and item.title == "Bristly Whisker" then return 1686 end
    return item.id
end

function lootNames.localize(text)
    -- The fishing route lists the recipe found in loot, not the cooked dish.
    text = text:gsub("^Savory Whimsyfin Delight, Whimsyfin$", "Recipe: Savory Whimsyfin Delight, Whimsyfin")
    -- Tokens keep replacements out of the matching pass and give longer aliases precedence.
    for index, entry in ipairs(patterns) do
        text = text:gsub(entry.pattern, "\0" .. index .. "\0")
    end
    return (text:gsub("%z(%d+)%z", function(index) return patterns[tonumber(index)].name end))
end
