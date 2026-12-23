local saved
local function boot(variables)
    local addon = {}
    local frames, messages = dofile("tests/support/fake-ui.lua")
    Minimap = CreateFrame("Frame", "Minimap", UIParent)
    Minimap:SetSize(140, 140)
    local scale = 1.25
    function Minimap:GetEffectiveScale() return scale end
    function Minimap:GetCenter() return 440, 360 end
    UISpecialFrames = {}
    function GetLocale() return "enUS" end
    function GetServerTime() return 100000 end
    for line in io.lines("TuFarmeoForever.toc") do
        local file = line:match("^([%w_/]+%.lua)")
        if file then assert(loadfile(file))("TuFarmeoForever", addon) end
    end
    TuFarmeoForeverDB = variables
    local function dispatch(event, ...)
        for i = 1, #frames do
            local frame = frames[i]
            if frame.events and frame.events[event] and frame.scripts.OnEvent then
                frame.scripts.OnEvent(frame, event, ...)
            end
        end
    end
    dispatch("ADDON_LOADED", "TuFarmeoForever")
    dispatch("PLAYER_LOGIN")
    assert(not messages[1], messages[1])
    local shift, x, y = false, 0, 0
    function IsShiftKeyDown() return shift end
    function GetCursorPosition() return x, y end
    return TuFarmeoForeverMinimapButton, TuFarmeoForeverMenu, function(dx, dy, isShift, newScale)
        if newScale then scale = newScale end
        shift, x, y = isShift, (440 + dx) * scale, (360 + dy) * scale
    end
end

local function fire(frame, event, ...)
    return assert(frame.scripts[event], event)(frame, ...)
end
local function click(coin, button)
    fire(coin, "OnMouseDown", button)
    fire(coin, "OnClick", button)
end
local function offset(coin, x, y)
    local point = coin.point
    assert(point[1] == "CENTER" and point[2] == Minimap and point[3] == "CENTER")
    assert(math.abs(point[4] - x) < .001 and math.abs(point[5] - y) < .001,
        ("misplaced coin: %g, %g; expected %g, %g"):format(point[4], point[5], x, y))
end

local coin, menu, cursor = boot({language="en", selected="badlands-elementales"})
local defaults = {-60.621778, -35}
offset(coin, unpack(defaults))
click(coin, "LeftButton")
assert(menu:IsVisible() and menu.parent == UIParent and menu.point[1] == "CENTER")
click(coin, "RightButton")
assert(not menu:IsVisible(), "existing right click still toggles the menu")

cursor(140, 0, false)
fire(coin, "OnMouseDown", "LeftButton")
fire(coin, "OnDragStart", "LeftButton")
assert(not coin.scripts.OnUpdate and not TuFarmeoForeverDB.minimapDirection)
offset(coin, unpack(defaults))

local tooltip = {}
GameTooltip = {
    SetOwner=function(self, owner) self.owner=owner end,
    IsOwned=function(self, owner) return self.owner == owner end,
    SetText=function() end, AddLine=function(_, text) tooltip[#tooltip+1]=text end,
    Show=function() end, Hide=function(self) self.owner=nil end,
}
fire(coin, "OnEnter")
assert(tooltip[2] == "Shift + drag to move")
cursor(-100, 0, true)
fire(coin, "OnMouseDown", "LeftButton")
fire(coin, "OnDragStart", "LeftButton")
assert(not GameTooltip:IsOwned(coin))
offset(coin, -70, 0)
cursor(0, 220, false) -- releasing Shift does not interrupt a gesture already started
fire(coin, "OnUpdate")
offset(coin, 0, 70)
fire(coin, "OnDragStop")
assert(not coin.scripts.OnUpdate)
fire(coin, "OnClick", "LeftButton")
assert(not menu:IsShown(), "drag release must not toggle the menu")
saved = TuFarmeoForeverDB.minimapDirection
assert(saved.x == 0 and saved.y == 1)

click(coin, "LeftButton")
assert(menu:IsShown(), "the next real click must open the menu")
click(coin, "LeftButton")

local resizedNative = false
Minimap:HookScript("OnSizeChanged", function() resizedNative = true end)
Minimap:SetSize(200, 180)
fire(Minimap, "OnSizeChanged", 200, 180)
offset(coin, 0, 90)
assert(resizedNative, "existing minimap handlers stay installed")

-- A separate load with a reconstructed SavedVariables table models /reload and login.
GameTooltip = nil
coin, menu, cursor = boot({language="es", minimapDirection={x=saved.x, y=saved.y}, selected="badlands-elementales"})
offset(coin, 0, 70)
cursor(500, 0, true, 2) -- effective scale changes; persist a relative direction
fire(coin, "OnMouseDown", "LeftButton")
fire(coin, "OnDragStart", "LeftButton")
offset(coin, 70, 0)
Minimap:Hide() -- hiding while dragging cancels the gesture
assert(not coin.scripts.OnUpdate and TuFarmeoForeverDB.minimapDirection.y == 1)
offset(coin, 0, 70)
Minimap:Show()
click(coin, "LeftButton")
fire(TuFarmeoForeverSettingsButton, "OnClick")
local settings = assert(TuFarmeoForeverSettings)
assert(settings:IsVisible())
local reset
for _, child in ipairs(settings.children) do
    if child:GetText() == "Restablecer posición" then reset = child break end
end
fire(assert(reset), "OnClick")
assert(TuFarmeoForeverDB.minimapDirection == nil and TuFarmeoForeverDB.language == "es"
    and TuFarmeoForeverDB.selected == "badlands-elementales")
offset(coin, unpack(defaults))
assert(settings:IsVisible() and not menu:IsVisible())

coin = boot({minimapDirection={x=math.huge, y=0}})
offset(coin, unpack(defaults))
io.write("OK: minimap clicks, Shift-drag, scale and resize, reopen, persistence and localized reset\n")
