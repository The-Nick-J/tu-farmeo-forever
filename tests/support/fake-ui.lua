local frames, messages = {}, {}
local methods = {}
local function widget(kind, name, parent)
    local object = setmetatable({kind = kind, name = name, parent = parent, shown = true, width = 800,
        height = 600, scripts = {}, children = {}}, {__index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^[A-Z]") then return function() end end
    end})
    frames[#frames + 1] = object
    if name then _G[name] = object end
    if parent then table.insert(parent.children, object) end
    return object
end

function methods:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
function methods:UnregisterAllEvents() self.events = {} end
function methods:SetTexture(tex) self.texture = tex end
function methods:SetScript(event, callback) self.scripts[event] = callback end
function methods:HookScript(event, callback)
    local original = self.scripts[event]
    self.scripts[event] = function(...)
        if original then original(...) end
        callback(...)
    end
end
function methods:SetFocus() self.focused=true end
function methods:ClearFocus() self.focused=false end
function methods:SetText(text)
    local changed = self.text ~= text
    self.text = text
    if self.kind=="EditBox" and changed and self.scripts.OnTextChanged then
        self.scripts.OnTextChanged(self,false)
    end
end
function methods:GetText() return self.text end
function methods:GetName() return self.name end
function methods:GetStringHeight() return 12 end
function methods:GetStringWidth() return #(self:GetText() or "") * 6 end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetHeight(height) self.height = height end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:GetAlpha() return self.alpha or 1 end
function methods:SetChecked(value) self.checked = value == true end
function methods:GetChecked() return self.checked == true end
function methods:SetRotation(value) self.rotation = value end
function methods:SetEnabled(enabled) self.enabled=enabled end
function methods:IsEnabled() return self.enabled ~= false end
function methods:SetScale(scale) self.scale = scale end
function methods:GetSize() return self.width, self.height end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetPoint(...) self.point = {...} end
function methods:SetColorTexture(...) self.color = {...} end
function methods:SetStartPoint(...) self.startPoint = {...} end
function methods:SetEndPoint(...) self.endPoint = {...} end
function methods:SetThickness(t) self.thickness = t end
function methods:GetFrameLevel() return 4 end
function methods:GetCanvasScale() return self.scale or 1 end
function methods:GetCurrentScrollX() return self.scrollX or .5 end
function methods:GetCurrentScrollY() return self.scrollY or .5 end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(shown)
    if self.shown == shown then return end
    local previous = {}
    for _, frame in ipairs(frames) do previous[frame] = frame:IsVisible() end
    self.shown = shown
    for _, frame in ipairs(frames) do
        local visible = frame:IsVisible()
        if visible ~= previous[frame] then
            local callback = frame.scripts[visible and "OnShow" or "OnHide"]
            if callback then callback(frame) end
        end
    end
end
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:CreateFontString() return widget("FontString", nil, self) end
function methods:CreateTexture() return widget("Texture", nil, self) end
function methods:CreateLine() return widget("Line", nil, self) end
function methods:RegisterForClicks(...) self.clicks = {...} end

CreateFrame = widget
UIParent, SlashCmdList = widget("Frame"), {}
local now = 0
C_Timer = { NewTicker = function() return {Cancel = function() end} end }
function GetTime() return now end
function UnitLevel() return 40 end
function UnitClass() return "Cazador", "HUNTER" end
function UnitGUID() return "test-character" end
function GetCursorPosition() return 0, 0 end
function print(message) messages[#messages + 1] = message end
return frames, messages, function(delta) now = now + delta end
