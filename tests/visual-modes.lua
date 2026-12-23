local addon = {}
local frames, messages = dofile("tests/support/fake-ui.lua")
Minimap = CreateFrame("Frame", "Minimap", UIParent)
UISpecialFrames = {}
function GetLocale() return "enUS" end
function GetServerTime() return 100000 end
C_Map = {GetBestMapForUnit=function() return 1441 end}
for line in io.lines("TuFarmeoForever.toc") do
    local file = line:match("^([%w_/]+%.lua)")
    if file then assert(loadfile(file))("TuFarmeoForever", addon) end
end
TuFarmeoForeverDB = {selected="needles-harpias", language="en"}
for _, f in ipairs(frames) do
    if f.events and f.events.ADDON_LOADED and f.scripts.OnEvent then f.scripts.OnEvent(f,"ADDON_LOADED","TuFarmeoForever") end
end
assert(addon.visual.modern and not addon.visual.reduced)
addon.openMenu()
TuFarmeoForeverSettingsButton.scripts.OnClick(TuFarmeoForeverSettingsButton)
assert(TuFarmeoForeverSettings:IsVisible())
local mode = TuFarmeoForeverModeToggle
mode.scripts.OnClick(mode)
assert(TuFarmeoForeverDB.uiMode == "classic" and not addon.visual.modern)
mode.scripts.OnClick(mode)
assert(TuFarmeoForeverDB.uiMode == "modern" and addon.visual.modern)
local reduce = TuFarmeoForeverReduceMotion
reduce:SetChecked(true); reduce.scripts.OnClick(reduce)
assert(TuFarmeoForeverDB.reducedMotion and addon.visual.reduced)
assert(TuFarmeoForeverDB.selected == "needles-harpias" and TuFarmeoForeverDB.language == "en")
local card = CreateFrame("Button", nil, UIParent)
local clicks, enters = 0, 0
card:SetScript("OnClick", function() clicks=clicks+1 end)
card:SetScript("OnEnter", function() enters=enters+1 end)
addon.visual.card(card)
addon.visual.enter(card, 2)
assert(card:GetAlpha() == 1)
card.scripts.OnEnter(card); card.scripts.OnClick(card)
assert(enters == 1 and clicks == 1)
addon.visual.setReduced(false)
addon.visual.enter(card, 2)
local driver
for _, f in ipairs(frames) do if f.scripts.OnUpdate and f:IsShown() and f ~= card then driver = f end end
assert(driver, "animation driver")
driver.scripts.OnUpdate(driver, .02)
assert(card:GetAlpha() < 1)
addon.visual.setMode(false)
assert(card:GetAlpha() == 1 and not addon.visual.modern)
addon.visual.configure(TuFarmeoForeverDB)
assert(not addon.visual.modern and not addon.visual.reduced)
assert(not messages[1], messages[1])
print("OK: visual modes, settings persistence, reduced motion and card callbacks")