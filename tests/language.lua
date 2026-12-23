local addon = {}
local frames, messages = dofile("tests/support/fake-ui.lua")
Minimap = CreateFrame("Frame", "Minimap", UIParent)
UISpecialFrames = {}
function GetLocale() return "esMX" end
function GetServerTime() return 100000 end
C_Map = {GetBestMapForUnit=function() return 1441 end}
for line in io.lines("TuFarmeoForever.toc") do
    local file = line:match("^([%w_/]+%.lua)")
    if file then assert(loadfile(file))("TuFarmeoForever", addon) end
end
TuFarmeoForeverDB = {selected="needles-harpias", language="en"}
local function dispatch(event, ...)
    for i=1,#frames do
        local frame=frames[i]
        if frame.events and frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame,event,...) end
    end
end
dispatch("ADDON_LOADED", "TuFarmeoForever")
dispatch("PLAYER_LOGIN")
local slash = assert(SlashCmdList.TUFARMEOFOREVER, messages[1])
local function click(frame) assert(frame.scripts.OnClick)(frame) end
local function find(parent, text)
    for _, f in ipairs(parent.children) do
        if f:IsVisible() and f:GetText()==text then return f end
    end
    error("missing caption " .. text)
end
local function visible(text)
    for _, frame in ipairs(frames) do
        if frame:IsVisible() and frame.text == text then return true end
    end
end
assert(addon.english and addon.clientLanguage == "es")
assert(addon.command("top Tierra elemental") == "top Tierra elemental")
assert(addon.command("goal item Small Egg 5") == "meta objeto Small Egg 5")
assert(addon.command("catalog starter") == "catalogo inicial")
assert(addon.command("materials diagnostics 4306") == "materiales diagnostico 4306")
assert(addon.command("sound test") == "sonido probar")
assert(addon.command("map off") == "mapa off")
click(TuFarmeoForeverMinimapButton)
assert(visible("Top farms") and visible("Thousand Needles harpies"))
click(TuFarmeoForeverSettingsButton)
local settings = assert(TuFarmeoForeverSettings)
assert(settings:IsVisible() and not TuFarmeoForeverMenu:IsVisible())
assert(visible("Automatic (Español)") and visible("Choose the addon language."))
click(find(settings, "Español"))
click(find(settings, "Back"))
assert(TuFarmeoForeverDB.language == "en" and TuFarmeoForeverMenu:IsVisible())
slash("settings")
local combat, reloads = true, 0
function InCombatLockdown() return combat end
function ReloadUI() reloads = reloads + 1 end
click(find(settings, "Automatic (Español)"))
click(find(settings, "Apply and reload"))
assert(visible("Wait until you leave combat.") and reloads == 0 and TuFarmeoForeverDB.language == "en")
combat = false
click(find(settings, "Apply and reload"))
assert(reloads == 1 and TuFarmeoForeverDB.language == "auto")
assert(TuFarmeoForeverDB.selected == "needles-harpias")
click(find(settings, "Back"))
slash("materials Paño de seda")
assert(visible("Silk Cloth") and visible("Winter Veil"))
slash("ajustes")
click(find(settings, "Back"))
slash("top Tierra elemental")
assert(visible("Top farms") and visible("Apply") and visible("Rock Elementals") and visible("Show camps"))
assert(visible("Elemental Earth · Other"))
assert(visible("My history · 0"))
assert(addon.catalog.normalize("FÁCIL") == "facil")
assert(addon.materialsUI.resolveMaterial("pano de seda")[1] == 4306)
slash("history")
assert(visible("Farming history") and visible("This route only"))
slash("help")
assert(visible("Getting started"))
slash("search")
assert(visible("Find farms"))
slash("")
assert(visible("COINS COLLECTED") and visible("LOOT IF SOLD") and visible("Compact"))
assert(#messages == 0, table.concat(messages, "\n"))
local function routes()
    local list = addon.catalog.load(addon.spots, TuFarmeoForeverLocalCatalog, error)
    addon.materials.addGatheringZones(list, TuFarmeoForeverMaterialNodeRows)
    return list
end
local en = routes()
assert(#en >= 150 and en[1].name == "Tough Condor Meat")
assert(addon.enemyNames.targetText(en[1]):find("Dire Condor", 1, true))
assert(addon.lootNames.name(7067, "Tierra elemental") == "Elemental Earth")
for _, item in ipairs(addon.materials.catalog) do
    assert(addon.materials.name(item[1]) == item[3])
    assert(addon.materialsUI.resolveMaterial(item[2]) == item and addon.materialsUI.resolveMaterial(item[3]) == item)
end
for _, locale in ipairs({"esES", "esMX", "enUS", "enGB", "deDE"}) do
    GetLocale = function() return locale end
    for _, mode in ipairs({"auto", "invalid", "es", "en"}) do
        addon.configureLanguage({language=mode})
        local english = mode == "en" or mode ~= "es" and locale:sub(1,2) ~= "es"
        assert(addon.english == english)
        assert(addon.L("Volver") == (english and "Back" or "Volver"))
    end
end
addon.configureLanguage({language="es"})
local es = routes()
assert(es[1].name == "Carne de cóndor dura" and #es == #en)
for i, route in ipairs(es) do
    assert(route.id == en[i].id and route.map == en[i].map and route.profession == en[i].profession)
    assert(route.searchText == en[i].searchText)
end
for _, list in ipairs({en, es}) do
    for _, query in ipairs({"Swamp Jaguars", "Jaguares del Pantano", "Swamp of Sorrows", "Pantano de las Penas"}) do
        local matches = addon.catalog.search(list, query, 40, nil, nil, nil, function() end)
        assert(#matches > 0, query)
    end
end
io.write("OK: language detection, overrides, settings, bilingual search and route parity\n")
