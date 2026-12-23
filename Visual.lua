local _, addon = ...
local visual = {}
addon.visual = visual

-- All decoration is local to the frame. No game assets or sound are added.
local saved, driver
local listeners = {}
function visual.onModeChanged(fn) listeners[#listeners + 1] = fn end
local function notifyMode() for _, fn in ipairs(listeners) do fn() end end
local cards, surfaces, jobs, buttons = {}, {}, {}, {}
-- Decorative layers leave the underlying button templates and hit areas intact.
function visual.button(button)
    if buttons[button] then return end
    local parts = {}
    local function band(top, bottom, color)
        local t = button:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 2, -top)
        t:SetPoint("TOPRIGHT", -2, -top)
        t:SetHeight(bottom - top)
        t:SetColorTexture(unpack(color))
        t:SetShown(visual.modern == true)
        parts[#parts + 1] = t
    end
    band(2, 3, {.75,.49,.23,1})
    band(3, 7, {.52,.13,.06,1})
    band(7, 15, {.40,.075,.035,1})
    band(15, 21, {.29,.045,.025,1})
    band(21, 22, {.58,.31,.12,1})
    buttons[button] = parts
end
local function texture(parent, layer)
    local t = parent:CreateTexture(nil, layer)
    return t
end
local function tint(t, r, g, b, a)
    t:SetColorTexture(r, g, b, a)
end
local function edge(parent, a, b, x, y, w, h)
    local t = texture(parent, "ARTWORK")
    t:SetPoint(a, parent, b, x, y)
    t:SetSize(w, h)
    return t
end
local function stop(frame)
    jobs[frame] = nil
    if frame.SetAlpha then frame:SetAlpha(1) end
end
local function drawCard(c, hover, pulse)
    local strength = math.max(hover or 0, pulse or 0, c.selected and .45 or 0)
    c.glow:SetAlpha(.08 + .24 * strength)
    c.top:SetAlpha(.45 + .55 * strength)
    c.left:SetAlpha(.40 + .60 * strength)
    -- Only the light rotates. Text, hit areas and child buttons stay fixed.
    if c.shine.SetRotation then c.shine:SetRotation((c.tilt or 0) * (hover or 0) * .045) end
    c.shine:SetHeight(4 + 3 * strength)
    c.shine:SetAlpha(.04 + .17 * strength)
end
local function ensureDriver()
    if driver then return end
    driver = CreateFrame("Frame")
    driver:Hide()
    driver:SetScript("OnUpdate", function(self, elapsed)
        local busy = false
        for frame, j in pairs(jobs) do
            j.time = j.time + elapsed
            local c = cards[frame]
            if not c or not visual.modern or visual.reduced or not frame:IsVisible() then
                stop(frame)
            else
                local progress = math.min(1, math.max(0, (j.time - j.delay) / .32))
                local eased = 1 - (1 - progress)^3
                frame:SetAlpha(j.deal and (.35 + .65 * eased) or 1)
                local step = math.min(1, elapsed * 14)
                c.hover = c.hover + ((c.inside and 1 or 0) - c.hover) * step
                c.pulse = math.max(0, c.pulse - elapsed * 3.5)
                drawCard(c, c.hover, c.pulse)
                if progress < 1 or math.abs(c.hover - (c.inside and 1 or 0)) > .01 or c.pulse > 0 then
                    busy = true
                else
                    stop(frame)
                    drawCard(c, c.inside and 1 or 0, 0)
                end
            end
        end
        if not busy then self:Hide() end
    end)
end
local function animate(frame, delay, deal)
    if not visual.modern or visual.reduced then return end
    ensureDriver()
    jobs[frame] = {time=0, delay=delay or 0, deal=deal == true}
    driver:Show()
end
local function apply()
    for _, parts in pairs(buttons) do
        for _, part in ipairs(parts) do part:SetShown(visual.modern == true) end
    end
    for frame, s in pairs(surfaces) do s:SetShown(visual.modern) end
    for frame, c in pairs(cards) do
        stop(frame)
        for _, t in ipairs(c.parts) do t:SetShown(visual.modern) end
        c.hover, c.pulse = 0, 0
        if visual.modern then drawCard(c, c.inside and 1 or 0, 0) end
    end
    if driver then driver:Hide() end
end
function visual.configure(db)
    saved = db
    visual.modern = db.uiMode ~= "classic"
    visual.reduced = db.reducedMotion == true
    apply()
end
function visual.setMode(modern)
    if not saved then return end
    visual.modern = modern == true
    saved.uiMode = visual.modern and "modern" or "classic"
    apply()
    notifyMode()
end
function visual.setReduced(reduced)
    if not saved then return end
    visual.reduced = reduced == true
    saved.reducedMotion = visual.reduced
    apply()
end
function visual.surface(frame)
    if surfaces[frame] then return end
    local strip = texture(frame, "ARTWORK")
    strip:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -4)
    strip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -4)
    strip:SetHeight(2)
    tint(strip, .90, .65, .27, .85)
    strip:SetShown(visual.modern == true)
    surfaces[frame] = strip
end
function visual.card(frame)
    if cards[frame] then return end
    local c = {inside=false, hover=0, pulse=0}
    c.glow = texture(frame, "BACKGROUND", 2)
    c.glow:SetAllPoints(frame)
    tint(c.glow, .55, .19, .06, 1)
    c.top = edge(frame, "TOPLEFT", "TOPLEFT", 3, -1, 1, 2)
    c.top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -1)
    tint(c.top, .96, .72, .32, 1)
    c.left = edge(frame, "TOPLEFT", "TOPLEFT", 1, -4, 2, 1)
    c.left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 4)
    tint(c.left, .84, .58, .25, 1)
    c.shine = texture(frame, "ARTWORK", 0)
    c.shine:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -3)
    c.shine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -3)
    c.shine:SetHeight(4)
    tint(c.shine, 1, .68, .28, 1)
    c.parts = {c.glow, c.top, c.left, c.shine}
    cards[frame] = c
    for _, t in ipairs(c.parts) do t:SetShown(visual.modern == true) end
    if visual.modern then drawCard(c, 0, 0) end
    if frame.HookScript then
        frame:HookScript("OnEnter", function()
            c.inside = true
            if GetCursorPosition and frame.GetCenter and frame.GetEffectiveScale then
                local x = GetCursorPosition()
                local center = frame:GetCenter()
                local scale = frame:GetEffectiveScale()
                if x and center and scale and scale > 0 then
                    c.tilt = x / scale < center and -1 or 1
                end
            end
            if jobs[frame] then stop(frame) end
            if visual.reduced then drawCard(c, 1, 0) else animate(frame) end
        end)
        frame:HookScript("OnLeave", function()
            c.inside = false
            if visual.reduced then drawCard(c, 0, 0) else animate(frame) end
        end)
        frame:HookScript("OnClick", function()
            if visual.modern and not visual.reduced then c.pulse = 1; animate(frame) end
        end)
        frame:HookScript("OnHide", function()
            c.inside = false; c.hover = 0; c.pulse = 0; stop(frame)
        end)
    end
end
function visual.select(frame, selected)
    local c = cards[frame]
    if not c or c.selected == selected then return end
    c.selected = selected
    if visual.modern then drawCard(c, c.hover, c.pulse) end
end
function visual.enter(frame, position)
    if cards[frame] then animate(frame, math.min(4, math.max(0, position or 0)) * .075, true) end
end
function visual.deal(frame, key, position)
    local c = cards[frame]
    if not c or c.key == key then return end
    c.key = key
    if key then visual.enter(frame, position) end
end
