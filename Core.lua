local _, addon = ...
local L = addon.L or function(text) return text end
local spots
local showTop, addMinimapButton, showHelp, showJournal, showMaterials, hideMaterials, hideTop, minimapReady
local catalog, market, hover = addon.catalog, addon.market, addon.hover
local lootNames = addon.lootNames
local db, selected, measurementRoute, selectedMapPoint
local session = addon.session

local function publicValue(value)
    if issecretvalue and issecretvalue(value) then return end
    return value
end

local function publicCall(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn,...)
    if ok then return publicValue(a), publicValue(b) end
end

local function positiveNumber(x)
    return type(x) == "number" and x > 0 and x < math.huge
end

local function playerCharacter()
    local character = publicCall(UnitGUID, "player")
    return type(character) == "string" and character or nil
end
local function professionRanks()
    local skills, readable, complete = {}, false, false
    local function safeNumber(value)
        return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
            and value >= 0 and value < math.huge and value or nil
    end
    if C_SkillInfo and type(C_SkillInfo.GetSkillLineInfoByID) == "function" then
        for _, id in ipairs({186, 182, 393, 356, 129, 185}) do
            local ok, line = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
            if ok and not (issecretvalue and issecretvalue(line)) and type(line) == "table" then
                local rank = safeNumber(line.rank)
                if rank then skills[id], readable = rank, true end
            end
        end
    end
    if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
        local ok, first, second, third, fourth, fifth, sixth = pcall(GetProfessions)
        if ok then
            readable, complete = true, true
            for _, index in pairs({first, second, third, fourth, fifth, sixth}) do
                if safeNumber(index) and index > 0 then
                    local infoOK, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
                    if infoOK and safeNumber(skillLine) and safeNumber(rank) then
                        skills[skillLine] = skills[skillLine] or rank
                    else complete = false end
                end
            end
        end
    end
    if readable then skills.complete = complete; return skills end
end
local gatheringSkillIDs = {["Minería"] = 186, ["Herboristería"] = 182, ["Desuello"] = 393}
local function gatheringRank(skills, profession)
    local id = gatheringSkillIDs[profession]
    if not (skills and id) then return end
    local rank = skills[id]
    if rank ~= nil then return rank end
    if skills.complete then return 0 end
end
local function professionStatus(requirement, available)
    local skills = available or professionRanks()
    if not skills then return end
    local text = tostring(requirement or ""):gsub("[A-Z]", string.lower)
    local function known(id, minimum)
        local rank = skills[id]
        if rank == nil then if skills.complete then return false end; return nil end
        return rank >= minimum
    end
    local minimum = tonumber(text:match("(%d+)%s+de%s+pesca")) or 1
    if text:find("minería", 1, true) and text:find("herboristería", 1, true) then
        local mine, herb = known(186, 1), known(182, 1)
        if mine or herb then return true end
        if mine == false and herb == false then return false end
    elseif text:find("herboristería", 1, true) then return known(182, 1)
    elseif text:find("minería", 1, true) then return known(186, 1)
    elseif text:find("desuello", 1, true) then return known(393, 1)
    elseif text:find("pesca", 1, true) then return known(356, minimum) end
    return nil
end
local gold = {1, .78, .42}
local lastError = {}
local function report(area, err)
    local now = GetTime()
    if lastError[area] and now - lastError[area] < 15 then return end
    lastError[area] = now
    print(("|cffff7755Tu Farmeo Forever [%s]|r %s"):format(area, tostring(err)))
end

local function guard(area, fn)
    return function(...)
        local ok, result = pcall(fn, ...)
        if ok then return result end
        report(area, result)
    end
end
local function panel(parent, w, h, name, backKind)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    frame:SetSize(w, h)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = {left = 3, right = 3, top = 3, bottom = 3},
    })
    frame:SetBackdropColor(.025, .064, .083, .985)
    frame:SetBackdropBorderColor(.16, .42, .43)
    if addon.visual and parent == UIParent and (name or backKind) then addon.visual.surface(frame) end
    if backKind or name and name ~= "TuFarmeoForeverMenu" and parent == UIParent then
        local back = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        back:SetSize(backKind == "hud" and 52 or 78, 22)
        if backKind == "hud" then back:SetPoint("TOPLEFT", 9, -35)
        elseif name == "TuFarmeoForeverMaterials" then back:SetPoint("TOPLEFT", 167, -10)
        else back:SetPoint("TOPRIGHT", -35, -8) end
        back:SetText(L("Volver"))
        back:SetScript("OnClick", function()
            if addon.openMenu then frame:Hide(); addon.openMenu() end
        end)
    end
    return frame
end

local function rate(spot)
    local seconds, direct, auction, measured, partial = 0, 0, 0, 0, 0
    local sessions = db.sessions[spot.id] or {}
    for _, entry in ipairs(sessions) do
        if entry.manual ~= false then
            seconds = seconds + entry.seconds
            direct = direct + entry.direct
            auction = auction + entry.auction
            measured = measured + 1
            if entry.capture == "loot" and (not entry.captureAvailable or entry.skipped > 0 or entry.unvaluedQuantity > 0) then
                partial = partial + 1
            end
        end
    end
    if seconds == 0 then return L("Sin medición personal"), nil end
    local result = L("%.2f oro/h directo y vendedor"):format(direct * 3600 / seconds)
    if auction > 0 then
        result = result .. L("\n%.2f oro/h con AH estimada"):format((direct + auction) * 3600 / seconds)
    end
    local summary = L("\n%d sesiones · %.1f min"):format(measured, seconds / 60)
    if partial > 0 then summary = summary .. L(" · %d parciales"):format(partial) end
    return result .. summary, (direct + auction) * 3600 / seconds
end

local function makeLabel(parent, font, x, y, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    return label
end

local function button(parent, title, width, x, y, callback)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("BOTTOMLEFT", x, y)
    b:SetText(title)
    b:SetScript("OnClick", guard(title, callback))
    if addon.visual then addon.visual.button(b) end
    return b
end

local hudHeight, hudWidth, compactHeight = 335, 404, 219
local function hudButton(parent, title, width, x, y, primary, callback)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 26)
    b:SetPoint("BOTTOMLEFT", x, y)
    b:SetNormalFontObject(primary and "GameFontHighlight" or "GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
    local label = b:CreateFontString(nil, "OVERLAY", primary and "GameFontHighlight" or "GameFontHighlightSmall")
    label:SetAllPoints()
    label:SetJustifyH("CENTER")
    b:SetFontString(label)
    local t = b:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    if primary then t:SetColorTexture(.045, .35, .31, 1) else t:SetColorTexture(.075, .155, .19, 1) end
    b:SetNormalTexture(t)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, .77, .37, .15)
    b:SetHighlightTexture(hover)
    b:SetText(title)
    b:SetScript("OnClick", guard(title, callback))
    return b
end

local hud, title, zoneLabel, details, timeValue, moneyValue, status, startButton, detailsButton
local paceValue, lootValue, goalLine, goalTrack, goalFill, pauseButton
local effectsButton, volumeButton, volumePopup, volumeSlider, volumeReadout, goalButton, goalPopup
local showSearch, openSpotMap
local detailsOpen, hudTicker = false, nil
local lootPager = {page=1, size=3, byQuantity=false}
local lastTopSample
local lastSeconds, lastTotal, lastCoins, lastSkipped, lastPaused, lastPauseReason, personalSummary
local function setTextIfChanged(label, text)
    if label:GetText() == text then return false end
    label:SetText(text)
    return true
end


local reward, rewardCaption, rewardValue, rewardCoin, rewardGlow, motion
local rewardParticles = {}
local rewardPillars = {}
local displayedCopper, displayedLoot, rewardSerial = false, false, 0
local nextRewardSoundAt = 0
local function coinText(copper, size, compact)
    local format = "%d |TInterface\\MoneyFrame\\UI-%sIcon:%d:%d|t"
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    if not compact then
        return format:format(gold, "Gold", size, size) .. "  " .. ("%02d |TInterface\\MoneyFrame\\UI-SilverIcon:%d:%d|t"):format(silver, size, size)
    end
    local parts = {}
    if gold > 0 then parts[#parts + 1] = format:format(gold, "Gold", size, size) end
    if silver > 0 then parts[#parts + 1] = format:format(silver, "Silver", size, size) end
    if copper % 100 > 0 or #parts == 0 then parts[#parts + 1] = format:format(copper % 100, "Copper", size, size) end
    return table.concat(parts, "  ")
end

local function displayEarnings(coins, loot)
    if coins ~= displayedCopper then
        displayedCopper = coins
        setTextIfChanged(moneyValue, coins and coinText(coins, 13, true) or "—")
    end
    if loot ~= displayedLoot then
        displayedLoot = loot
        setTextIfChanged(lootValue, loot and coinText(loot, 13, true) or "—")
    end
end

local function playRewardSound(highlighted, force)
    if db.rewardSound == false and not force then return false end
    local volume = math.max(0, math.min(100, math.floor((db.rewardVolume or 80) + .5)))
    if volume == 0 then return false end
    local now = GetTime()
    if not force and now < nextRewardSoundAt then return false end
    nextRewardSoundAt = now + (highlighted and 2.25 or 1.05)
    local sound = highlighted and "CoinShower" or "CoinDrop"
    local soundPath = ("Interface\\AddOns\\TuFarmeoForever\\Sounds\\Survivor%s_v2_%02d.wav"):format(sound, volume)
    local ok, played
    if PlaySoundFile then ok, played = pcall(PlaySoundFile, soundPath, "Master") end
    if ok and played ~= false then return true end
    local sounds = SOUNDKIT or {}
    local soundID = (highlighted and sounds.UI_EPICLOOT_TOAST)
        or sounds.LOOT_WINDOW_COIN_SOUND or 120
    if PlaySound then
        ok, played = pcall(PlaySound, soundID, "SFX")
        if ok and played ~= false then return true end
    end
    report(L("Sonido de botín"), played or L("No se pudo cargar el sonido del addon ni el sonido de respaldo de WoW."))
    return false
end

local function clearReward()
    rewardSerial = rewardSerial + 1
    if motion then motion:Cancel(); motion = nil end
    if reward then reward:Hide() end
    for _, particle in ipairs(rewardParticles) do particle.texture:Hide() end
    for _, pillar in ipairs(rewardPillars) do pillar:Hide() end
end

-- Wowhead Forever lists FileDataID 569738 as DivineShield. Playback must be
-- confirmed by the player on this client before it is enabled for loot.
local divineUntil = 0
function addon.playDivinePreview()
    if not PlaySoundFile or (db.rewardVolume or 80) == 0 then return false end
    local ok, played = pcall(PlaySoundFile, 569738, "SFX")
    return ok and played == true
end
local function playDivineLoot(quality)
    if not quality or quality < 2 or quality > 4 or not db.divineConfirmed or db.rewardSound == false
        or (db.rewardVolume or 80) == 0 then return false end
    local now = GetTime()
    if now < divineUntil or now < nextRewardSoundAt then return false end
    if not addon.playDivinePreview() then return false end
    divineUntil, nextRewardSoundAt = now + 2.5, now + 2.5
    return true
end
local function showReward(value, coins, streak, special, coinsSpecial, quality)
    local highlighted = special or coinsSpecial or streak >= 3
    if quality and db.divineConfirmed then
        playDivineLoot(quality)
    else
        playRewardSound(highlighted)
    end
    if not hud:IsShown() or db.rewardEffects == false then return end
    local total = session.live()
    if not total then return end
    clearReward()
    local serial = rewardSerial
    local lootPotential = math.max(0, (value or 0) - (coins or 0))
    local label = coinsSpecial and L("¡MONEDAS EXTRA!")
        or (special and lootPotential > 0 and L("¡BOTÍN DESTACADO!")
            or special and L("¡RECOMPENSA DESTACADA!")
            or (coins or 0) > 0 and lootPotential > 0 and L("MONEDAS + BOTÍN")
            or (coins or 0) > 0 and L("MONEDAS RECOGIDAS")
            or L("VALOR POTENCIAL DEL BOTÍN"))
    if streak >= 5 then label = L("¡COMBO ×%d!"):format(streak)
    elseif streak >= 3 then label = L("RACHA ×%d"):format(streak) end
    rewardCaption:SetText(label)
    if coinsSpecial and (coins or 0) > 0 then
        rewardValue:SetText("+" .. coinText(coins, 14, true) .. (lootPotential > 0
            and (L("\nBotín sin vender: ~") .. coinText(lootPotential, 13, true)) or ""))
    elseif (coins or 0) > 0 and lootPotential > 0 then
        rewardValue:SetText(L("Monedas: +") .. coinText(coins, 13, true)
            .. L("\nSi vendes el botín: ~") .. coinText(lootPotential, 13, true))
    elseif (coins or 0) > 0 then
        rewardValue:SetText("+" .. coinText(coins, 16, true) .. L(" recogidas"))
    elseif lootPotential > 0 then
        rewardValue:SetText(L("Si vendes el botín: ~") .. coinText(lootPotential, 14, true))
    else
        rewardValue:SetText(L("Objeto recogido"))
    end
    if highlighted then
        rewardCaption:SetTextColor(1, .84, .30)
        rewardValue:SetTextColor(1, .96, .71)
        rewardGlow:Show()
        for _, pillar in ipairs(rewardPillars) do pillar:Show() end
    else
        rewardCaption:SetTextColor(1, .75, .22)
        rewardValue:SetTextColor(1, .91, .55)
        rewardGlow:Hide()
        for _, pillar in ipairs(rewardPillars) do pillar:Hide() end
    end
    rewardCaption:SetShadowColor(.14, .06, 0, 1)
    rewardCaption:SetShadowOffset(1, -1)
    rewardValue:SetShadowColor(.14, .06, 0, 1)
    rewardValue:SetShadowOffset(1, -1)
    local function position(offset)
        reward:ClearAllPoints()
        reward:SetPoint("BOTTOM", hud, "TOP", 0, offset)
    end
    position(2)
    rewardCoin:SetSize(highlighted and 38 or 30, highlighted and 38 or 30)
    reward:SetScale(highlighted and .82 or .92)
    reward:SetAlpha(.55)
    reward:Show()
    if highlighted then
        for index, particle in ipairs(rewardParticles) do
            particle.x, particle.y = 0, 8 + (index % 3) * 7
            particle.vx = ((index % 5) - 2) * 10
            particle.vy = 85 + (index % 4) * 18
            particle.age, particle.bounces = 0, 0
            particle.delay = (index - 1) * .035
            particle.floor = -23 + (index % 3) * 5
            particle.texture:SetSize(17 + (index % 3) * 2, 17 + (index % 3) * 2)
            particle.texture:SetVertexColor(1, .76 + (index % 2) * .20, .22 + (index % 3) * .13)
            particle.texture:Show()
        end
    end
    local target = total.coins or 0
    local potential = (total.vendor or 0) + (total.auction or 0)
    local from, fromLoot = math.min(displayedCopper or 0, target), math.min(displayedLoot or 0, potential)
    local step = 0
    local steps = highlighted and 30 or 12
    motion = C_Timer.NewTicker(.05, guard(L("Animación de botín"), function()
        if rewardSerial ~= serial then return end
        step = step + 1
        local fraction = 1 - (1 - step / steps) ^ 2
        position(2 + math.floor(10 * fraction))
        reward:SetAlpha(.7 + .30 * math.min(1, fraction * 1.5))
        local pulse = math.sin(math.pi * step / steps)
        local iconSize = (highlighted and 38 or 30) + (highlighted and 17 or 10) * pulse
        rewardCoin:SetSize(iconSize, iconSize)
        reward:SetScale((highlighted and .82 or .92) + (highlighted and .22 or .08) * fraction)
        if highlighted then
            rewardGlow:SetSize(76 + 28 * pulse, 76 + 28 * pulse)
            rewardGlow:SetAlpha(.35 + .45 * pulse)
            for index, pillar in ipairs(rewardPillars) do
                pillar:SetAlpha((.16 + .30 * pulse) * (1 - fraction * .45))
                pillar:SetHeight(28 + ((index * 13) % 28) + 18 * pulse)
            end
        end
        displayEarnings(math.floor(from + (target - from) * fraction + .5),
            math.floor(fromLoot + (potential - fromLoot) * fraction + .5))
        if highlighted then
            for _, particle in ipairs(rewardParticles) do
                particle.age = particle.age + .05
                local age = particle.age - particle.delay
                if age <= 0 then
                    particle.texture:Hide()
                elseif age < 1.25 then
                    particle.vy = particle.vy - 360 * .05
                    particle.x = particle.x + particle.vx * .05
                    particle.y = particle.y + particle.vy * .05
                    if particle.y < particle.floor then
                        particle.y = particle.floor
                        if particle.bounces < 2 then
                            particle.vy = math.abs(particle.vy) * .42
                            particle.vx = particle.vx * .68
                            particle.bounces = particle.bounces + 1
                        else
                            particle.vy = 0
                        end
                    end
                    particle.texture:ClearAllPoints()
                    particle.texture:SetPoint("CENTER", rewardCoin, "CENTER", particle.x, particle.y)
                    particle.texture:SetAlpha(math.max(0, 1 - math.max(0, age - .72) / .53))
                    particle.texture:Show()
                else
                    particle.texture:Hide()
                end
            end
        end
        if step == steps then
            motion = nil
            lastTotal = nil
            for _, particle in ipairs(rewardParticles) do particle.texture:Hide() end
            for _, pillar in ipairs(rewardPillars) do pillar:Hide() end
        end
    end), steps)
    C_Timer.After(highlighted and 2.6 or 1.25, function()
        if rewardSerial == serial then reward:Hide() end
    end)
end

local function refreshTimer(force)
    local total, elapsed, paused, pauseReason = session.live()
    local sample, sampleState = session.topLiveStatus(elapsed, total)
    local saved = false
    local result
    local spot = spots[selected]
    local targetID, calibrationWarning = session.measurement()
    local pending = not total and measurementRoute and measurementRoute.spotID == spot.id and measurementRoute
    local targetName = addon.materials.name(targetID or pending and pending.itemID)
    if targetName then
        setTextIfChanged(zoneLabel, (calibrationWarning and L("No calibra · ") .. L(calibrationWarning) .. " · " or L("Medición · ")) .. targetName)
    else
        setTextIfChanged(zoneLabel, ("%s · %s"):format(spot.zone, catalog.levelText(spot)))
    end
    if not total and not pending then
        local entry = session.latestLoot(db.sessions, spot.id, playerCharacter())
        if entry then
            result = session.recap(entry)
            elapsed, saved = result.seconds, true
            total = { coins=result.coins or 0, vendor=result.vendor or 0, auction=result.auction or 0,
                missing=result.missing, quantity=entry.lootQuantity or 0,
                available=entry.captureAvailable, skipped=result.skipped, best=entry.bestRewardCopper,
                savedEntry=entry }
        end
    end
    local seconds = math.floor(elapsed or 0)
    local coins, skipped = total and total.coins, total and total.skipped
    if not force and seconds == lastSeconds and total == lastTotal and coins == lastCoins
        and skipped == lastSkipped and paused == lastPaused and pauseReason == lastPauseReason and sample == lastTopSample then return end
    lastSeconds, lastTotal, lastCoins, lastSkipped, lastPaused, lastPauseReason = seconds, total, coins, skipped, paused, pauseReason
    lastTopSample = sample
    hud.topSampleLine:SetShown(sample ~= nil)
    if sample then
        setTextIfChanged(hud.topSampleLine, sample)
        if sampleState == "ready" then hud.topSampleLine:SetTextColor(.45, .86, .72)
        elseif sampleState == "excluded" then hud.topSampleLine:SetTextColor(1, .72, .46)
        else hud.topSampleLine:SetTextColor(.68, .74, .83) end
    end
    local coinsCopper = total and (total.coins or 0) or 0
    local lootPotentialCopper = total and ((total.vendor or 0) + (total.auction or 0)) or 0
    local copper = coinsCopper + lootPotentialCopper
    setTextIfChanged(timeValue, ("%02d:%02d"):format(math.floor(seconds / 60), seconds % 60))
    if not motion then displayEarnings(total and coinsCopper or nil, total and lootPotentialCopper or nil) end
    local hourly = total and seconds >= 60 and copper * .36 / elapsed
    setTextIfChanged(paceValue, hourly and ("%.2f"):format(hourly) or "—")
    if not total or saved then pauseButton:Disable() else pauseButton:Enable() end
    pauseButton:SetText(pauseReason == "manual" and L("Continuar") or L("Pausar"))
    local partial = total and (not total.available or total.skipped > 0 or total.missing > 0)
    local state = saved and L("Última sesión guardada")
        or (paused and (pauseReason == "manual" and L("Pausada · manual")
            or pauseReason == "ausencia" and L("Pausada · AFK") or pauseReason == "zona"
            and L("Pausada · espera estar en la zona") or L("Pausada · gestión"))
            or (total and L("En curso") or L("Lista para iniciar")))
    if partial then
        state = state .. L(" · Registro parcial")
    end
    if saved and total.best then
        state = L("Guardada · Mejor recompensa potencial ") .. coinText(total.best, 12, true) .. (partial and L(" · Parcial") or "")
    end
    local goalText, progress, itemGoalCount, itemGoalTarget, goalIsGold
    if saved then
        local g=result.goal
        if g then
            if g.kind=="gold" then
                goalIsGold = true
                goalText=L("Meta · %.1f / %.1f oro estimado"):format(g.count/10000,g.target/10000)
            else
                local name=addon.materials.name(g.itemID) or lootNames.name(g.itemID) or type(g.name)=="string" and g.name or (L("Objeto ")..g.itemID)
                goalText=L("Meta · %d / %d %s"):format(g.count,g.target,name)
            end
            progress=g.count/g.target
        end
    elseif db.goalGoldCopper then
        goalIsGold = true
        goalText = L("Meta · %.1f / %.1f oro estimado"):format(copper / 10000, db.goalGoldCopper / 10000)
        if db.goalGoldCopper > 0 then progress = copper / db.goalGoldCopper end
    elseif db.goalItemID then
        local count = total and total.lootByID and total.lootByID[db.goalItemID] or 0
        goalText = L("Meta · %d / %d %s"):format(count, db.goalItemCount or 0, addon.materials.name(db.goalItemID) or lootNames.name(db.goalItemID) or db.goalItemName or "")
        if (db.goalItemCount or 0) > 0 then
            itemGoalCount, itemGoalTarget = count, db.goalItemCount
            progress = count / db.goalItemCount
        end
    end
    local goalHint, reached
    if progress and (total or saved) then
        reached = progress >= 1
        if reached then
            goalHint = goalIsGold and L("Estimación en meta") or L("Meta cumplida")
        elseif itemGoalTarget and total then
            local remaining = itemGoalTarget - itemGoalCount
            -- Use only captured units and active time, never prices or shares of another run.
            local minutes = not paused and total.available and total.skipped == 0
                and seconds >= 300 and itemGoalCount >= 3 and math.ceil(remaining * elapsed / itemGoalCount / 60)
            goalHint = L("Faltan %d u."):format(remaining)
            if minutes and minutes <= 1440 then
                goalHint = L("Faltan %d u. · ~%s activos"):format(remaining,
                    minutes >= 60 and L("%dh %02dm"):format(math.floor(minutes / 60), minutes % 60)
                    or L("%d min"):format(minutes))
            end
        end
    end
    setTextIfChanged(hud.goalHint, goalHint or "")
    local hintWidth = goalHint and hud.goalHint:GetStringWidth() or nil
    local goalWidth = hintWidth and math.max(150, 360 - hintWidth) or 372
    if goalLine:GetWidth() ~= goalWidth then goalLine:SetWidth(goalWidth) end
    hud.goalHint:SetShown(goalHint ~= nil)
    if reached then
        hud.goalHint:SetTextColor(.45, .86, .72)
        goalFill:SetColorTexture(.33, .76, .61, 1)
    else
        hud.goalHint:SetTextColor(.81, .87, .94)
        goalFill:SetColorTexture(.91, .67, .31, 1)
    end
    setTextIfChanged(goalLine, goalText or (saved and (db.hudCompact and L("Amplía para revisar el botín en Historial.") or L("Revisa el botín en Historial.")) or
        total and (hourly and (db.hudCompact and L("Oro/h incluye botín aún sin vender.")
            or L("Detalles muestra el ritmo por fuente y tu mejor botín.")) or L("El oro/h estimado aparece al minuto."))
        or (db.hudCompact and L("Inicia el registro o amplía para elegir una ruta.") or L("Busca una ruta o inicia el registro."))))
    goalTrack:SetShown(progress ~= nil)
    goalFill:SetShown(progress ~= nil and progress > 0)
    if progress and progress > 0 then goalFill:SetWidth(372 * math.min(1, progress)) end
    local color = paused and {.99, .77, .36} or total and {.40, .82, .68} or {.68, .72, .79}
    status:SetTextColor(color[1], color[2], color[3])
    setTextIfChanged(status, state)

    local paged, hasLoot = false, false
    if detailsOpen then
        local context = L("|cff9eb2c8RUTA E HISTORIAL|r\n%s\n%s\n%s"):format(
            addon.enemyNames.targetText(spot), spot.loot, personalSummary or "")
        local text = context
        if total then
            local heading = saved and L("DESGLOSE GUARDADO") or L("DESGLOSE DE ESTA SESIÓN")
            local function sourceLine(name, amount)
                local pace = hourly and L("  ·  %.2f oro/h"):format(amount * .36 / elapsed) or ""
                return ("%s: %s%s"):format(name, coinText(amount, 11, true), pace)
            end
            local rateNote = not hourly and L("Oro/h disponible al minuto")
                or (seconds < 300 and L("%.2f oro/h potencial · ritmo preliminar"):format(hourly)
                    or L("%.2f oro/h potencial"):format(hourly))
            local lines = {
                "|cffffd489" .. heading .. "|r",
                sourceLine(L("Monedas recogidas"), coinsCopper),
                sourceLine(L("Vendedor"), total.vendor or 0),
                sourceLine(L("Subasta neta (estimada)"), total.auction or 0),
                rateNote,
                L("%d objetos · %d sin valor"):format(total.quantity, total.missing),
            }
            if not saved and (total.vendorFallback or 0) > 0 then
                lines[#lines + 1] = L("%d u. valoradas a vendedor por falta de precio vigente de AH."):format(total.vendorFallback)
            end
            local rows
            if saved then
                if lootPager.saved ~= total.savedEntry then
                    lootPager.saved = total.savedEntry
                    lootPager.savedRows = session.sortedLoot(total.savedEntry.loot)
                end
                rows = lootPager.savedRows
            else
                rows = session.liveLoot(total)
            end
            local count = #rows
            if count > 0 then
                hasLoot = true
                if lootPager.byQuantity then
                    if lootPager.rankSource ~= rows then
                        local ordered = {}
                        for i, row in ipairs(rows) do ordered[i] = row end
                        table.sort(ordered, function(a, b)
                            if a.item.quantity ~= b.item.quantity then return a.item.quantity > b.item.quantity end
                            return a.key < b.key
                        end)
                        lootPager.rankSource, lootPager.quantityRows = rows, ordered
                    end
                    rows = lootPager.quantityRows
                end
                local pages = math.ceil(count / lootPager.size)
                lootPager.page = math.min(lootPager.page, pages)
                local first = (lootPager.page - 1) * lootPager.size + 1
                local last = math.min(first + lootPager.size - 1, count)
                paged = pages > 1
                lootPager.previous:SetEnabled(lootPager.page > 1)
                lootPager.next:SetEnabled(lootPager.page < pages)
                lines[#lines + 1] = L(lootPager.byQuantity
                    and "\n|cff9eb2c8POR CANTIDAD · %d–%d DE %d|r"
                    or "\n|cff9eb2c8BOTÍN · %d–%d DE %d|r"):format(first, last, count)
                if lootPager.byQuantity then
                    lines[#lines + 1] = seconds < 60 and L("Unidades/h a partir de 1 min activo.")
                        or (seconds < 300 and L("Ritmo preliminar · botín registrado / tiempo activo")
                            or L("Ritmo de la sesión · botín registrado / tiempo activo"))
                end
                for i = first, last do
                    local item = rows[i].item
                    local name = type(item.link) == "string" and item.link:match("|h%[(.-)%]|h")
                    local source = item.source == "Auctionator" and "AH"
                        or (item.source == "vendedor" and L("vendedor"))
                        or (item.source == "sin venta" and L("sin venta")) or L("sin valorar")
                    name = lootNames.name(item.itemID) or name or (L("Objeto ") .. item.itemID)
                    if lootPager.byQuantity then
                        local pace = seconds >= 60 and L("%.1f u/h"):format(item.quantity * 3600 / elapsed) or "—"
                        lines[#lines + 1] = ("%s ×%d · %s"):format(name, item.quantity, pace)
                    else
                        lines[#lines + 1] = ("%s ×%d · %s · %s"):format(name, item.quantity,
                            item.totalCopper > 0 and coinText(item.totalCopper, 11, true) or "—", source)
                    end
                end
            elseif total.quantity == 0 then
                lines[#lines + 1] = L("Aún no hay botín registrado.")
            end
            text = table.concat(lines, "\n") .. "\n\n" .. context
        end
        if setTextIfChanged(details, text) or force then
            local height = hudHeight + details:GetStringHeight() + 8 + (hasLoot and 30 or 0)
            if hud:GetHeight() ~= height then hud:SetHeight(height) end
        end
    elseif force then
        local height = db.hudCompact and compactHeight or hudHeight
        if hud:GetHeight() ~= height then hud:SetHeight(height) end
    end
    lootPager.previous:SetShown(paged)
    lootPager.next:SetShown(paged)
    lootPager.mode:SetShown(hasLoot)
    setTextIfChanged(lootPager.mode, lootPager.byQuantity and L("Ver valor") or L("Ver unidades/h"))
end

local function stopHUDTicker()
    if not hudTicker then return end
    hudTicker:Cancel()
    hudTicker = nil
end

local function syncEffectsButton()
    if not effectsButton then return end
    local enabled = db.rewardEffects ~= false or db.rewardSound ~= false
    effectsButton:SetText(enabled and L("FX: Sí") or L("FX: No"))
    local label = effectsButton:GetFontString()
    if label then
        if enabled then label:SetTextColor(1, .82, .38) else label:SetTextColor(.65, .65, .65) end
    end
end

local function setRewardVolume(value)
    local rounded = math.max(0, math.min(100, math.floor((value + 5) / 10) * 10))
    db.rewardVolume = rounded
    if volumeSlider and math.abs(volumeSlider:GetValue() - rounded) > .1 then volumeSlider:SetValue(rounded) end
    if volumeReadout then volumeReadout:SetText(rounded .. "%") end
end

local function refresh()
    local spot = spots[selected]
    title:SetText(spot.name)
    zoneLabel:SetText(("%s · %s"):format(spot.zone, catalog.levelText(spot)))
    startButton:SetText(session.running() and L("Detener") or L("Iniciar"))
    details:SetShown(detailsOpen)
    detailsButton:SetText(detailsOpen and L("Ocultar") or L("Detalles"))
    syncEffectsButton()
    personalSummary = detailsOpen and rate(spot) or nil
    refreshTimer(true)
    if not session.running() or not hud:IsShown() then
        stopHUDTicker()
    elseif not hudTicker then
        hudTicker = C_Timer.NewTicker(1, guard(L("Cronómetro"), function() refreshTimer() end))
    end
end

local trackedNPCs = {}
local function updateNameplateMarker(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit and UnitGUID) then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then return end
    local marker = plate.TuFarmeoForeverTargetCoin
    if not marker then
        marker = plate:CreateTexture(nil, "OVERLAY", nil, 7)
        marker:SetTexture(addon.icons.compass)
        marker:SetTexCoord(0, 1, 0, 1)
        marker:SetSize(18, 18)
        marker:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        plate.TuFarmeoForeverTargetCoin = marker
    end
    local guid = UnitGUID(unit)
    if issecretvalue and issecretvalue(guid) then marker:Hide(); return end
    local unitType, _, _, _, _, npcID = strsplit("-", guid or "")
    marker:SetShown((unitType == "Creature" or unitType == "Vehicle") and trackedNPCs[tonumber(npcID)] == true)
end

local function refreshTargetMarkers()
    for id in pairs(trackedNPCs) do trackedNPCs[id] = nil end
    -- Map previews never change the player's selected farming route.
    local spot = spots and spots[selected]
    local estimate = spot and market.estimate(spot, db.selectedArea)
    local model = estimate and estimate.model
    for _, id in ipairs(model and (model.npcs or model.enemyIDs) or spot and (spot.enemyIDs or spot.materialNPCs) or {}) do
        if type(id) == "number" then trackedNPCs[id] = true end
    end
    local count = type(MAX_NAMEPLATES) == "number" and MAX_NAMEPLATES or 40
    for i = 1, count do updateNameplateMarker("nameplate" .. i) end
end

local targetMarkerEvents = CreateFrame("Frame")
targetMarkerEvents:RegisterEvent("NAME_PLATE_UNIT_ADDED")
targetMarkerEvents:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
targetMarkerEvents:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then updateNameplateMarker(unit)
    elseif C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local plate = C_NamePlate.GetNamePlateForUnit(unit)
        if plate and plate.TuFarmeoForeverTargetCoin then plate.TuFarmeoForeverTargetCoin:Hide() end
    end
end)

local function rememberMapPoint(spotID, point)
    selectedMapPoint = nil
    db.selectedMapPoint = nil
    if type(point) ~= "table" or type(point[1]) ~= "number" or type(point[2]) ~= "number" then return end
    if point[1] < 0 or point[1] > 1 or point[2] < 0 or point[2] > 1 then return end
    local copy = {point[1], point[2]}
    if type(point.trace) == "table" then
        copy.trace = {}
        for i = 1, math.min(12, #point.trace) do
            local p = point.trace[i]
            if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" then
                copy.trace[#copy.trace+1] = {p[1], p[2]}
            end
        end
    end
    if type(point.nodeKeys) == "table" then
        local nearby = {}
        for _, key in ipairs(point.nodeKeys) do
            if type(key) == "number" and key >= 0 and key <= 9999 then
                local x, y = (math.floor(key/100)+.5)/100, (key%100+.5)/100
                local distance = (x-point[1])^2 + (y-point[2])^2
                if distance <= .10^2 then nearby[#nearby+1] = {key, distance} end
            end
        end
        table.sort(nearby, function(a,b) return a[2] < b[2] end)
        copy.nodeKeys = {}
        for i = 1, math.min(20, #nearby) do copy.nodeKeys[i] = nearby[i][1] end
    end
    selectedMapPoint = {spotID = spotID, point = copy}
    db.selectedMapPoint = selectedMapPoint
end

local function selectSpot(index, areaIndex, route, mapPoint)
    local allowed = not session.running() or selected == index
    if not session.running() then
        measurementRoute = route
        db.selectedArea = areaIndex
        selected = index
        db.selected = spots[index].id
        rememberMapPoint(spots[index].id, mapPoint or route and route.point)
        refreshTargetMarkers()
    elseif selected ~= index then
        report(L("Seleccionar farmeo"), L("Detén la sesión antes de cambiar de farmeo."))
    elseif mapPoint then
        rememberMapPoint(spots[index].id, mapPoint)
    end
    hud:Show()
    refresh()
    return allowed
end

local function buildHUD()
    hud = panel(UIParent, hudWidth, hudHeight, nil, "hud")
    hud:SetBackdropColor(.022, .056, .075, .985)
    hud:SetBackdropBorderColor(.16, .48, .48)
    hud:SetFrameStrata("MEDIUM")
    hud:SetPoint("RIGHT", -40, 40)
    hud:SetClampedToScreen(true)
    hud:SetMovable(true)
    hud:EnableMouse(true)
    hud:RegisterForDrag("LeftButton")
    hud:SetScript("OnDragStart", hud.StartMoving)
    hud:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        if x and y then
            db.x, db.y = x - UIParent:GetWidth() / 2, y - UIParent:GetHeight() / 2
        end
    end)
    if db.x and db.y then
        hud:ClearAllPoints()
        hud:SetPoint("CENTER", UIParent, "CENTER", db.x, db.y)
    end
    local function plate(x, y, width, height, r, g, b)
        local t = hud:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetSize(width, height)
        t:SetPoint("TOPLEFT", x, -y)
        t:SetColorTexture(r, g, b, 1)
        return t
    end
    plate(12, 6, 380, 57, .035, .09, .108)
    addon.icon(hud, "compass", 23, 8, 26)
    local eyebrow = makeLabel(hud, "GameFontHighlightSmall", 66, -10, 180)
    eyebrow:SetText(addon.access.starter and L("INICIAL   /   NV. 1–20") or "TU FARMEO FOREVER   /   2.0")
    eyebrow:SetTextColor(.93, .74, .43)
    title = makeLabel(hud, "GameFontHighlightLarge", 66, -26, 258)
    title:SetMaxLines(1)
    zoneLabel = makeLabel(hud, "GameFontHighlightSmall", 66, -46, 314)
    zoneLabel:SetMaxLines(1)
    zoneLabel:SetTextColor(.68, .72, .80)
    local cards = {}
    local function card(x, y, caption, width, icon)
        local bg = plate(x, y, width, 58, .041, .106, .14)
        local line = plate(x, y, width, 2, .09, .38, .37)
        local image = addon.icon(hud, icon, x + 8, y + 8, 14)
        local captionLabel = makeLabel(hud, "GameFontHighlightSmall", x + 26, -y - 10, width - 28)
        captionLabel:SetText(caption)
        captionLabel:SetTextColor(.65, .72, .82)
        local value = makeLabel(hud, "GameFontHighlightLarge", x + 8, -y - 29, width - 14)
        cards[#cards + 1] = {x=x, y=y, width=width, bg=bg, line=line, image=image, label=captionLabel, value=value}
        return value
    end
    moneyValue = card(16, 70, L("MONEDAS RECOGIDAS"), 183, "coin")
    lootValue = card(205, 70, L("BOTÍN SI LO VENDES"), 183, "loot")
    timeValue = card(16, 133, L("TIEMPO ACTIVO"), 183, "clock")
    paceValue = card(205, 133, L("ORO/H ESTIMADO"), 183, "top")
    for _, label in ipairs({moneyValue, lootValue, timeValue, paceValue}) do label:SetMaxLines(1) end
    moneyValue:SetTextColor(1, .83, .50)
    lootValue:SetTextColor(.72, .82, .95)
    paceValue:SetTextColor(.44, .92, .79)
    status = makeLabel(hud, "GameFontHighlightSmall", 16, -197, 372)
    status:SetMaxLines(1)
    hud.topSampleLine = makeLabel(hud, "GameFontHighlightSmall", 16, -211, 372)
    hud.topSampleLine:SetMaxLines(1)
    hud.topSampleLine:SetText("")
    hud.topSampleLine:Hide()
    goalLine = makeLabel(hud, "GameFontHighlightSmall", 16, -231, 372)
    goalLine:SetMaxLines(1)
    goalLine:SetTextColor(.68, .72, .80)
    hud.goalHint = makeLabel(hud, "GameFontHighlightSmall", 16, -231, 372)
    hud.goalHint:SetJustifyH("RIGHT")
    hud.goalHint:SetMaxLines(1)
    hud.goalHint:Hide()
    goalTrack = plate(16, 248, 372, 3, .15, .18, .24)
    goalFill = plate(16, 248, 1, 3, .91, .67, .31)
    goalFill:SetDrawLayer("ARTWORK")
    details = makeLabel(hud, "GameFontHighlightSmall", 16, -265, 372)
    details:SetSpacing(3)
    lootPager.previous = hudButton(hud, L("Botín anterior"), 116, 16, 80, false, function()
        lootPager.page = math.max(1, lootPager.page - 1)
        refreshTimer(true)
    end)
    lootPager.next = hudButton(hud, L("Botín siguiente"), 116, 140, 80, false, function()
        lootPager.page = lootPager.page + 1
        refreshTimer(true)
    end)
    lootPager.mode = hudButton(hud, L("Ver unidades/h"), 124, 264, 80, false, function()
        lootPager.byQuantity = not lootPager.byQuantity
        lootPager.page = 1
        refreshTimer(true)
    end)
    lootPager.mode:Hide()
    lootPager.previous:Hide()
    lootPager.next:Hide()
    local close = CreateFrame("Button", nil, hud, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -2)
    volumeButton = CreateFrame("Button", nil, hud, "UIPanelButtonTemplate")
    volumeButton:SetSize(34, 26)
    volumeButton:SetPoint("TOPRIGHT", -31, -6)
    volumeButton:SetText("SFX")
    volumeButton:SetScript("OnClick", guard(L("Volumen de recompensa"), function()
        if volumePopup:IsShown() then volumePopup:Hide() else
            volumeSlider:SetValue(db.rewardVolume or 80)
            volumePopup:Show()
        end
    end))
    volumeButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Volumen de recompensa"), 1, .82, .38)
        GameTooltip:AddLine(L("Ajusta solo los sonidos de Tu Farmeo Forever."), .9, .88, .8, true)
        GameTooltip:Show()
    end)
    volumeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

    volumePopup = panel(UIParent, 320, 130)
    volumePopup:SetFrameStrata("DIALOG")
    volumePopup:SetClampedToScreen(true)
    volumePopup:SetPoint("BOTTOM", volumeButton, "TOP", 0, 8)
    makeLabel(volumePopup, "GameFontNormal", 12, -10, 175):SetText(L("Volumen de sonidos propios"))
    makeLabel(volumePopup, "GameFontHighlightSmall", 12, -28, 298):SetText(L("Divine Shield usa el volumen de efectos de WoW; 0% lo silencia."))
    volumeReadout = makeLabel(volumePopup, "GameFontHighlightSmall", 165, -31, 30)
    volumeReadout:SetJustifyH("RIGHT")
    volumeSlider = CreateFrame("Slider", nil, volumePopup, "OptionsSliderTemplate")
    volumeSlider:SetWidth(145)
    volumeSlider:SetHeight(16)
    volumeSlider:SetPoint("TOPLEFT", 14, -62)
    volumeSlider:SetMinMaxValues(0, 100)
    volumeSlider:SetValueStep(10)
    volumeSlider:SetScript("OnValueChanged", guard(L("Volumen de recompensa"), setRewardVolume))
    button(volumePopup, L("Probar"), 62, 72, 6, function() playRewardSound(true, true) end)
    button(volumePopup, L("Probar Divine Shield"), 150, 140, 6, function()
        if (db.rewardVolume or 80) == 0 then
            db.divinePreviewOK = nil
            print(L("Sube el volumen de recompensa para probar el sonido.")); return
        end
        local accepted = addon.playDivinePreview()
        db.divinePreviewOK = accepted == true
        print(accepted and L("Si escuchaste Divine Shield, escribe /tf divine confirmar.")
            or L("El cliente no confirmó la reproducción de Divine Shield."))
    end)
    volumePopup:Hide()

    startButton = hudButton(hud, L("Iniciar"), 88, 16, 46, true, function()
        clearReward()
        local result
        if session.running() then result = session.stop() else
            local _, class = UnitClass("player")
            local spot = spots[selected]
            local target = measurementRoute and measurementRoute.spotID == spot.id and measurementRoute
            local scoped = spot.materialOnly or target or spot.openWorldCombat
            local tier = target and target.gathering and addon.materials.accessibleTier(target.gathering,
                gatheringRank(professionRanks(), target.gathering.profession))
            local thresholds, gathering = nil, target and target.gathering
            if gathering and not tier then
                print(L("Tu Farmeo Forever: no se pudo validar la habilidad para medir este material."))
                return
            end
            if gathering then
                thresholds = {gathering.skillMin}
                for _, row in ipairs(gathering.tiers or {}) do thresholds[#thresholds+1] = row[1] end
                table.sort(thresholds)
            end
            local levels = (_G.TuFarmeoForeverCombatLevels or {})[spot.id]
            local area = not target and levels and levels.areas and levels.areas[db.selectedArea] and db.selectedArea
            local profile = area and (_G.TuFarmeoForeverOnlineDrops or {})[spot.id]
            local sector = profile and profile.areas and profile.areas[area]
            session.start(spot.id, {character = playerCharacter(), level = UnitLevel("player"),
                class = class, scopeMap = scoped and spot.map or nil,
                combatScope = spot.openWorldCombat and not target and not spot.materialOnly,
                areaIndex = area, sectorOutline = area and session.sectorOutline(spot, area) or nil,
                paceNPC = session.paceNPC(sector),
                materialID = target and target.itemID or nil, gatherTier = tier and tier[1] or nil,
                gatherProfession = gathering and gathering.profession, gatherThresholds = thresholds})
            measurementRoute = nil
        end
        detailsOpen = false
        refresh()
        if result and showJournal then showJournal({spotID=spots[selected].id,entry=result}) end
    end)
    pauseButton = hudButton(hud, L("Pausar"), 88, 112, 46, false, function()
        local _, _, _, reason = session.live()
        if session.setManualPause(reason ~= "manual") then refreshTimer(true) end
    end)
    detailsButton = hudButton(hud, L("Detalles"), 88, 208, 46, false, function()
        detailsOpen = not detailsOpen
        lootPager.page = 1
        refresh()
    end)
    local mapButton = hudButton(hud, L("Mapa"), 84, 304, 46, false, function()
        local spot = spots[selected]
        local point = selectedMapPoint and selectedMapPoint.spotID == spot.id and selectedMapPoint.point
        openSpotMap(spot, db.selectedArea, point or nil)
    end)
    local navigationButtons = {
        hudButton(hud, L("Materiales"), 84, 16, 12, false, function() showMaterials() end),
        hudButton(hud, L("Buscar"), 65, 106, 12, false, function() showSearch() end),
        hudButton(hud, "Top", 50, 177, 12, false, function() showTop() end),
        hudButton(hud, L("Historial"), 80, 233, 12, false, function() showJournal() end),
    }
    goalButton = hudButton(hud, L("Meta"), 69, 319, 12, false, function()
        if goalPopup then goalPopup:SetShown(not goalPopup:IsShown()) end
    end)
    effectsButton = hudButton(hud, L("FX: Sí"), 50, 259, 222, false, function()
        local enabled = db.rewardEffects ~= false or db.rewardSound ~= false
        db.rewardEffects, db.rewardSound = not enabled, not enabled
        if enabled then clearReward(); refreshTimer(true) end
        syncEffectsButton()
    end)
    effectsButton:ClearAllPoints()
    effectsButton:SetPoint("TOPRIGHT", -68, -6)
    effectsButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Sonidos y animaciones"), 1, .82, .38)
        GameTooltip:AddLine(L("Activa o desactiva juntos los avisos de recompensa."), .9, .88, .8, true)
        GameTooltip:Show()
    end)
    effectsButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    syncEffectsButton()

    goalPopup = panel(UIParent, 230, 166)
    goalPopup:SetFrameStrata("DIALOG")
    goalPopup:SetClampedToScreen(true)
    goalPopup:SetPoint("BOTTOMLEFT", goalButton, "TOPLEFT", -150, 8)
    addon.icon(goalPopup, "goal", 12, 9, 18)
    makeLabel(goalPopup, "GameFontNormal", 36, -12, 180):SetText(L("Meta de farmeo"))
    local hint = makeLabel(goalPopup, "GameFontHighlightSmall", 12, -38, 205)
    hint:SetText(L("Usa /tf meta oro 50 o /tf meta objeto Tierra elemental 10"))
    hint:SetSpacing(2)
    local clearGoal = button(goalPopup, L("Borrar meta"), 92, 12, 10, function()
        db.goalGoldCopper, db.goalItemID, db.goalItemName, db.goalItemCount = nil, nil, nil, nil
        goalPopup:Hide(); refreshTimer(true)
    end)
    clearGoal:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L("Quitar la meta actual")); GameTooltip:Show()
    end)
    goalPopup:Hide()

    reward = CreateFrame("Frame", nil, hud)
    reward:SetSize(394, 94)
    reward:SetFrameStrata("HIGH")
    reward:SetClampedToScreen(true)
    rewardGlow = reward:CreateTexture(nil, "BACKGROUND")
    rewardGlow:SetTexture("Interface\\SpellActivationOverlay\\IconAlert")
    rewardGlow:SetPoint("LEFT", reward, "LEFT", -15, -6)
    rewardGlow:SetSize(92, 92)
    rewardGlow:SetBlendMode("ADD")
    rewardGlow:SetVertexColor(1, .62, .08)
    rewardGlow:Hide()
    for index = 1, 12 do
        local particle = reward:CreateTexture(nil, "OVERLAY")
        particle:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        particle:SetBlendMode("ADD")
        particle:Hide()
        rewardParticles[index] = {texture = particle}
    end
    rewardCoin = reward:CreateTexture(nil, "ARTWORK")
    rewardCoin:SetPoint("CENTER", reward, "LEFT", 38, -6)
    rewardCoin:SetTexture(addon.icons.compass)
    for index = 1, 5 do
        local pillar = reward:CreateTexture(nil, "BACKGROUND")
        pillar:SetTexture("Interface\\Buttons\\WHITE8X8")
        pillar:SetBlendMode("ADD")
        pillar:SetVertexColor(1, .70 + (index % 2) * .15, .20)
        pillar:SetSize(index == 3 and 4 or 2, 42)
        pillar:SetPoint("BOTTOM", rewardCoin, "CENTER", (index - 3) * 13, 2)
        pillar:SetRotation((index - 3) * .045)
        pillar:Hide()
        rewardPillars[index] = pillar
    end
    rewardCaption = makeLabel(reward, "GameFontNormalLarge", 78, -20, 305)
    rewardCaption:SetJustifyH("CENTER")
    rewardCaption:SetMaxLines(1)
    rewardValue = makeLabel(reward, "GameFontHighlightLarge", 78, -47, 305)
    rewardValue:SetJustifyH("CENTER")
    reward:Hide()
    local modeButton
    local function applyHUDLayout()
        local compact = db.hudCompact == true
        local function place(region, x, y)
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", hud, "TOPLEFT", x, -y)
        end
        for _, c in ipairs(cards) do
            local y = compact and (c.y == 70 and 66 or 102) or c.y
            c.bg:SetHeight(compact and 33 or 58)
            place(c.bg, c.x, y)
            place(c.line, c.x, y)
            place(c.image, c.x + 8, y + 8)
            place(c.label, c.x + 26, y + (compact and 4 or 10))
            place(c.value, c.x + (compact and 26 or 8), y + (compact and 16 or 29))
            c.value:SetWidth(c.width - (compact and 32 or 14))
            c.value:SetFontObject(compact and "GameFontHighlightSmall" or "GameFontHighlightLarge")
        end
        place(status, 16, compact and 140 or 197)
        place(hud.topSampleLine, 16, compact and 154 or 211)
        place(goalLine, 16, compact and 169 or 231)
        place(hud.goalHint, 16, compact and 169 or 231)
        place(goalTrack, 16, compact and 182 or 248)
        place(goalFill, 16, compact and 182 or 248)
        local function action(widget, x)
            widget:ClearAllPoints()
            widget:SetPoint("BOTTOMLEFT", x, compact and 7 or 46)
        end
        action(startButton, 16)
        action(pauseButton, 112)
        action(mapButton, compact and 208 or 304)
        action(goalButton, 319)
        if not compact then
            goalButton:ClearAllPoints()
            goalButton:SetPoint("BOTTOMLEFT", 319, 12)
        end
        for _, widget in ipairs(navigationButtons) do widget:SetShown(not compact) end
        for _, widget in ipairs({detailsButton, volumeButton, effectsButton}) do widget:SetShown(not compact) end
        if compact then detailsOpen = false; volumePopup:Hide() end
        goalPopup:Hide()
        modeButton:ClearAllPoints()
        modeButton:SetPoint("TOPRIGHT", compact and -34 or -124, -6)
        modeButton:SetText(compact and L("Ampliar") or L("Compactar"))
    end
    modeButton = hudButton(hud, L("Compactar"), 64, 0, 0, false, function()
        db.hudCompact = not db.hudCompact
        applyHUDLayout()
        refresh()
    end)
    applyHUDLayout()
    hud:SetScript("OnHide", function()
        stopHUDTicker()
        clearReward()
        if volumePopup then volumePopup:Hide() end
        if goalPopup then goalPopup:Hide() end
    end)
    hud:Hide()
    refresh()
end

local search, queryBox
local function currentMap()
    if C_Map and C_Map.GetBestMapForUnit then return C_Map.GetBestMapForUnit("player") end
end

local function buildSearch()
    search = panel(UIParent, 470, 373, nil, "search")
    search:SetPoint("CENTER")
    search:SetFrameStrata("DIALOG")
    search:EnableMouse(true)
    addon.icon(search, "search", 17, 11, 22)
    makeLabel(search, "GameFontNormalLarge", 46, -14, 380):SetText(L("Buscar farmeos"))
    local close = CreateFrame("Button", nil, search, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -2)
    queryBox = CreateFrame("EditBox", nil, search, "InputBoxTemplate")
    queryBox:SetAutoFocus(false)
    queryBox:SetMaxLetters(100)
    queryBox:SetSize(280, 24)
    queryBox:SetPoint("TOPLEFT", 20, -44)
    makeLabel(search, "GameFontHighlightSmall", 18, -70, 310):SetText(L("Escribe un material o deja vacío para buscar oro."))
    local zoneOnly = CreateFrame("CheckButton", nil, search, "UICheckButtonTemplate")
    zoneOnly:SetSize(24, 24)
    zoneOnly:SetPoint("TOPLEFT", 318, -44)
    makeLabel(search, "GameFontNormalSmall", 347, -49, 108):SetText(L("Mi zona actual"))
    local rows, results, page = {}, {}, 1
    local status = makeLabel(search, "GameFontHighlightSmall", 18, -94, 434)
    local pageLabel = makeLabel(search, "GameFontHighlightSmall", 203, -341, 80)
    local previous, nextPage
    local function draw()
        local pages = math.max(1, math.ceil(#results / #rows))
        page = math.min(page, pages)
        for row, controls in ipairs(rows) do
            local item = results[(page - 1) * #rows + row]
            hover.hide(controls.button)
            controls.index = item and item.index
            controls.button:SetShown(item ~= nil)
            if item then
                controls.icon:SetTexture(item.spot.profession and addon.icons.ore or addon.icons.target)
                controls.title:SetMaxLines(1)
                controls.summary:SetMaxLines(1)
                controls.title:SetText(item.spot.name)
                local rateLabel = item.measured and L("%.1f oro/h personal"):format(item.measured)
                    or catalog.rateText(item.spot) or L("Oro/h sin medir")
                controls.summary:SetText(("%s · %s · %s"):format(item.spot.zone, item.fit, rateLabel))
            end
        end
        pageLabel:SetText(("%d / %d"):format(page, pages))
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
    end
    local function update()
        local map = zoneOnly:GetChecked() and currentMap()
        if zoneOnly:GetChecked() and not map then
            results = {}
            status:SetText(L("No se pudo identificar tu zona actual."))
        else
            local level = UnitLevel("player")
            results = catalog.search(spots, queryBox:GetText(), level, GetAverageItemLevel and select(2, GetAverageItemLevel()),
                UnitClass and select(2, UnitClass("player")), map, function(spot)
                    local _, measured = rate(spot)
                    return measured
                end)
            if #results == 0 then
                status:SetText(L("No hay farmeos que coincidan con la búsqueda."))
            else
                status:SetText(L("%d resultados · Tu nivel: %s"):format(#results, level or "?"))
            end
        end
        page = 1
        draw()
    end
    for index = 1, 5 do
        local row = CreateFrame("Button", nil, search)
        row:SetSize(434, 39)
        row:SetPoint("TOPLEFT", 18, -116 - (index - 1) * 42)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.05, .14, .17, index % 2 == 1 and .86 or .45)
        local controls = {
            icon = addon.icon(row, "target", 7, 9, 21),
            button = row,
            title = makeLabel(row, "GameFontNormal", 36, -3, 391),
            summary = makeLabel(row, "GameFontHighlightSmall", 36, -21, 391),
        }
        rows[index] = controls
        row:SetScript("OnEnter", guard(L("Precio del farmeo"), function(self)
            local spot = spots[controls.index]
            if not spot then return end
            local _, measured = rate(spot)
            hover.show(self, spot, nil, measured)
        end))
        row:SetScript("OnLeave", function(self)
            hover.hide(self)
        end)
        row:SetScript("OnClick", guard(L("Resultado del buscador"), function()
            if session.running() then
                status:SetText(L("Detén la sesión antes de elegir otro farmeo."))
                return
            end
            selectSpot(controls.index)
            search:Hide()
        end))
    end
    previous = button(search, L("Anterior"), 100, 18, 12, function() page = page - 1; draw() end)
    nextPage = button(search, L("Siguiente"), 100, 352, 12, function() page = page + 1; draw() end)
    queryBox:SetScript("OnTextChanged", guard(L("Buscar material"), update))
    queryBox:SetScript("OnEscapePressed", queryBox.ClearFocus)
    zoneOnly:SetScript("OnClick", guard(L("Buscar en mi zona"), update))
    search:SetScript("OnShow", guard(L("Abrir buscador"), update))
    search:SetScript("OnHide", function()
        for _, controls in ipairs(rows) do hover.hide(controls.button) end
    end)
    search:Hide()
end

showSearch = function()
    if not search then buildSearch() end
    search:Show()
    queryBox:SetFocus()
end

local syncMapVisibility, mapOutlineCount
local function buildMap()
    local map = WorldMapFrame
    if not map or not map.GetCanvas then return false end
    local canvas = map:GetCanvas()
    if not canvas then return false end
    local overlay = CreateFrame("Frame", nil, canvas)
    overlay:SetAllPoints()
    overlay:EnableMouse(false)
    local watcher = CreateFrame("Frame", nil, map)
    local hovered, markerHover, tooltipMarketRevision, tooltipSessionRevision, focus, focusArea, focusBounds, focusPoint
    local materialArea
    local materialMarker = overlay:CreateTexture(nil, "OVERLAY")
    materialMarker:SetTexture(addon.icons.compass)
    materialMarker:Hide()
    local traceDots, traceLinks = {}, {}
    local traceCache
    local function hideTrace()
        traceCache = nil
        for _, dot in ipairs(traceDots) do dot:Hide() end
        for _, line in ipairs(traceLinks) do line:Hide() end
    end
    local function isMapCoordinate(x)
        return (not issecretvalue or not issecretvalue(x)) and type(x) == "number" and x >= 0 and x <= 1
    end
    -- In OpenMap's stitched view, the host canvas may be one zone.
    -- Its neighbouring zones are deliberately drawn past the 0..1 rectangle.
    local function projectedCoordinate(x, api)
        return api and type(x) == "number" and math.abs(x) < math.huge or isMapCoordinate(x)
    end
    local function tracePoint(raw)
        if type(raw) == "table" and isMapCoordinate(raw[1]) and isMapCoordinate(raw[2]) then
            return raw[1], raw[2]
        end
    end
    local banner = panel(map, 372, 46)
    banner:SetPoint("BOTTOMLEFT", map.ScrollContainer or map, "BOTTOMLEFT", 12, 32)
    banner:SetFrameStrata("DIALOG")
    local bannerText = makeLabel(banner, "GameFontNormalSmall", 10, -8, 245)
    local bannerStatus = makeLabel(banner, "GameFontHighlightSmall", 10, -24, 245)
    bannerStatus:SetMaxLines(1)
    bannerStatus:SetTextColor(.74, .81, .90)
    local function previewingOtherRoute()
        local id = session.status()
        return id and focus and focus.id ~= id
    end
    local bannerAction = button(banner, L("Abrir sesión"), 101, 262, 11, function()
        if not focus then return end
        if previewingOtherRoute() then
            map:Hide()
            hud:Show()
            refresh()
            return
        end
        for index, spot in ipairs(spots) do
            if spot == focus then
                local sector, point = focusArea, materialArea and focusPoint
                map:Hide()
                selectSpot(index, sector, nil, point)
                return
            end
        end
    end)
    bannerText:SetMaxLines(1)
    banner:Hide()
    local toggle = CreateFrame("CheckButton", nil, map, "UICheckButtonTemplate")
    toggle:SetSize(24, 24)
    toggle:SetPoint("TOPLEFT", map.ScrollContainer or map, "TOPLEFT", 78, -8)
    toggle:SetFrameStrata("DIALOG")
    local toggleLabel = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    toggleLabel:SetPoint("RIGHT", toggle, "LEFT", -2, 0)
    toggleLabel:SetText(L("Farmeos"))
    toggle:SetChecked(not db.hideMapSpots)

    local function styleRegion(region)
        if not region or not region.art then return end
        local active = region == hovered or region.spot == focus
        if active == region.emphasized then return end
        region.emphasized = active
        local rgb = region.spot.color or gold
        local alpha = active and .34 or .16
        if region.kind then alpha = active and 1 or .72 end
        if region.fill then
            region.fill:SetVertexColor(rgb[1], rgb[2], rgb[3], alpha)
        else
            for _, strip in ipairs(region.strips) do strip:SetColorTexture(rgb[1], rgb[2], rgb[3], alpha) end
        end
        for _, line in ipairs(region.lines) do
            if active then
                line:SetColorTexture(1, .92, .69, 1)
            else
                line:SetColorTexture(rgb[1], rgb[2], rgb[3], .8)
            end
        end
        for _, pointMarker in ipairs(region.pointMarkers or {}) do
            pointMarker:SetVertexColor(active and 1 or .92, active and .87 or .72, active and .45 or .25, active and 1 or .9)
        end
        if region.artScale then
            for _, line in ipairs(region.lines) do line:SetThickness((active and 2.25 or 1.25) / region.artScale) end
        end
    end

    local function hideTooltip()
        hover.hide(watcher)
        local previous = hovered
        hovered = nil
        styleRegion(previous)
    end
    local function syncVisibility()
        toggle:SetChecked(not db.hideMapSpots)
        if db.hideMapSpots then markerHover = nil end
        overlay:SetShown(focus ~= nil or not db.hideMapSpots)
        hideTooltip()
    end
    toggle:SetScript("OnClick", guard(L("Farmeos en el mapa"), function(self)
        db.hideMapSpots = not self:GetChecked()
        syncVisibility()
    end))
    overlay:SetShown(not db.hideMapSpots)
    local searchButton = button(map, L("Buscar"), 66, 0, 0, function() showSearch() end)
    searchButton:ClearAllPoints()
    searchButton:SetPoint("LEFT", toggle, "RIGHT", 4, 0)
    searchButton:SetFrameStrata("DIALOG")

    local function showTooltip(region)
        if hovered ~= region then
            hideTooltip()
            hovered = region
            styleRegion(region)
        end
        if not region then return end
        if GameTooltip:IsShown() or (search and search:IsShown())
            or (TuFarmeoForeverTop and TuFarmeoForeverTop:IsShown()) then
            hover.hide(watcher)
            return
        end
        if not hover.owns(watcher) or tooltipMarketRevision ~= market.revision or tooltipSessionRevision ~= session.revision then
            local _, measured = rate(region.spot)
            hover.show(watcher, region.spot, region.area, measured, true)
            tooltipMarketRevision, tooltipSessionRevision = market.revision, session.revision
        end
    end

    local regions, regionsByMap = {}, {}
    local calibrated = _G.TuFarmeoForeverLocalOutlines or {}
    local extraMarks = _G.TuFarmeoForeverLocalMarks or {}
    local worldLayers = C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(947)
    local world = worldLayers and worldLayers[1]
    local mapRects = {}
    local function dungeonMark(spot)
        local get = C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap
        if not (get and spot.entranceNames) then return end
        local ok, entrances = pcall(get, spot.map)
        for _, entrance in ipairs(ok and entrances or {}) do
            local name = entrance.name and entrance.name:gsub("[A-Z]", string.lower)
            for _, alias in ipairs(spot.entranceNames) do
                if name and name:find(alias, 1, true) and entrance.position then
                    local x, y = entrance.position:GetXY()
                    if x and y then
                        return {points = {{x, y}}, kind = "entrance", topLeft = {x - .005, y - .005},
                            bottomRight = {x + .005, y + .005}, radiusX = .005, radiusY = .005}
                    end
                end
            end
        end
    end
    local function withFallback(result, spot)
        local p = spot.combatFocus and spot.combatFocus[0] or spot.nodePoint
        if not next(result) and p then
            result[1] = {points={p}, kind="entrance", radiusX=.005, radiusY=.005,
                topLeft={p[1]-.005,p[2]-.005}, bottomRight={p[1]+.005,p[2]+.005}}
        end
        return result
    end
    local function zoneMarks(spot)
        local result, worldOutlines, marks = {}, calibrated[spot.id], extraMarks[spot.id]
        for index, outline in ipairs(spot.outlines or {}) do result[index] = { points = outline } end
        if not worldOutlines and not marks then
            local entrance = dungeonMark(spot)
            if entrance then result[1] = entrance end
            return withFallback(result, spot)
        end
        local rect = mapRects[spot.map]
        if rect == nil and world and world.layerWidth and world.layerHeight and world.layerWidth > 0
            and world.layerHeight > 0 and C_Map.GetMapRectOnMap then
            local l, r, t, b = C_Map.GetMapRectOnMap(spot.map, 947)
            if l and r and t and b and r > l and b > t then rect = {l, r, t, b} else rect = false end
            mapRects[spot.map] = rect
        end
        local function localize(point)
            return {(point[1] / world.layerWidth - rect[1]) / (rect[2] - rect[1]),
                (point[2] / world.layerHeight - rect[3]) / (rect[4] - rect[3])}
        end
        local function add(index, points, file, kind, bounds, localCoords)
            if not localCoords and not rect then return end
            local vertices = {}
            for i, point in ipairs(points) do
                local v = localCoords and point or localize(point)
                if v[1] < -.15 or v[1] > 1.15 or v[2] < -.15 or v[2] > 1.15 then return end
                vertices[i] = v
            end
            if #vertices == 0 then return end
            local entry = { points = vertices, fill = file, kind = kind }
            if bounds then
                entry.topLeft = localCoords and bounds[1] or localize(bounds[1])
                entry.bottomRight = localCoords and bounds[2] or localize(bounds[2])
                entry.radiusX = math.max((entry.bottomRight[1] - entry.topLeft[1]) * bounds[3], .002)
                entry.radiusY = math.max((entry.bottomRight[2] - entry.topLeft[2]) * bounds[4], .002)
            end
            result[index] = entry
        end
        for index, points in ipairs(worldOutlines or {}) do
            add(index, points, ("Contours\\%s-%d"):format(spot.id, index))
        end
        for index, ref in ipairs(marks or {}) do
            add(#(worldOutlines or {}) + index, ref.points, ("Marks\\%s-%d"):format(spot.id, index),
                ref.kind, ref.bounds, ref.zoneCoordinates)
        end
        return withFallback(result, spot)
    end

    for index, spot in ipairs(spots) do
        local outlines = zoneMarks(spot)
        local first
        local areaKeys = {}
        for area in pairs(outlines) do
            if not addon.access.starter or not spot.areaMinLevels or (spot.areaMinLevels[area] or 0) <= addon.access.limit then
                areaKeys[#areaKeys + 1] = area
            end
        end
        table.sort(areaKeys)
        for _, areaIndex in ipairs(areaKeys) do
            local mark = outlines[areaIndex]
            local outline = mark.points
            local left, right, top, bottom = math.huge, -math.huge, math.huge, -math.huge
            for _, point in ipairs(outline) do
                left, right = math.min(left, point[1]), math.max(right, point[1])
                top, bottom = math.min(top, point[2]), math.max(bottom, point[2])
            end
            if mark.topLeft then
                left, top = mark.topLeft[1], mark.topLeft[2]
                right, bottom = mark.bottomRight[1], mark.bottomRight[2]
            end
            local rx, ry = (right - left) / 2, (bottom - top) / 2
            local cx, cy = left + rx, top + ry
            local anchor, nearest
            if mark.kind then
                for _, point in ipairs(outline) do
                    local distance = (point[1] - cx)^2 + (point[2] - cy)^2
                    if not nearest or distance < nearest then anchor, nearest = point, distance end
                end
            end
            local region = {
                anchor = spot.combatFocus and (spot.combatFocus[areaIndex] or not first and spot.combatFocus[0]) or anchor,
                coords = {left + rx, top + ry, rx, ry}, spot = spot, index = index, area = areaIndex,
                outline = outline, bands = 56, first = not first,
                fillFile = mark.fill and "Interface\\AddOns\\TuFarmeoForever\\Data\\" .. mark.fill,
                kind = mark.kind, radiusX = mark.radiusX, radiusY = mark.radiusY,
                left = left, right = right, top = top, bottom = bottom,
            }
            first = true
            regions[#regions + 1] = region
            regionsByMap[spot.map] = regionsByMap[spot.map] or {}
            table.insert(regionsByMap[spot.map], region)

            local marker = CreateFrame("Button", nil, overlay)
            marker:SetNormalTexture(addon.icons.compass)
            marker:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            marker:SetScript("OnClick", guard(L("Seleccionar farmeo"), function() selectSpot(index, spot.combatFocus and spot.combatFocus[areaIndex] and areaIndex or nil) end))
            marker:SetScript("OnEnter", guard(L("Ficha del mapa"), function()
                markerHover = region
                showTooltip(region)
            end))
            marker:SetScript("OnLeave", function()
                if markerHover == region then markerHover = nil end
                if hovered == region then hideTooltip() end
            end)
            marker:Hide()
            region.marker = marker
        end
    end

    local function project(api, sourceMap, mapID, x, y)
        if sourceMap == mapID then return x, y end
        if not api or not api.WorldFromMap or not api.MapFromWorld then return end
        local u, v = publicCall(api.WorldFromMap, sourceMap, x, y)
        if type(u) == "number" and type(v) == "number" and math.abs(u) < math.huge and math.abs(v) < math.huge then
            return publicCall(api.MapFromWorld, mapID, u, v)
        end
    end

    local function drawTrace(api, mapID, width, height, scale)
        local trace = focusPoint and focusPoint.trace
        local cached = traceCache
        if cached and cached.trace == trace and cached.api == api and cached.mapID == mapID
            and cached.w == width and cached.h == height and cached.scale == scale
            and cached.project == (api and api.WorldFromMap) and cached.unproject == (api and api.MapFromWorld) then return end
        hideTrace()
        if type(trace) ~= "table" then return end
        local coords = {}
        for i = 1, math.min(12, #trace) do
            local ox, oy = tracePoint(trace[i])
            if not ox then return end
            local x, y = project(api, focus.map, mapID, ox, oy)
            -- Don't draw a disconnected or partly projected line.
            if not (projectedCoordinate(x,api) and projectedCoordinate(y,api)) then return end
            coords[i] = {x * width, -y * height}
        end
        for i = 2, #coords do
            local at, previous = coords[i], coords[i - 1]
            local dot = traceDots[i - 1]
            if not dot then
                dot = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
                dot:SetColorTexture(.38, .93, .83, .94)
                traceDots[i - 1] = dot
            end
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", overlay, "TOPLEFT", at[1], at[2])
            local size = i == #coords and 9 or 6
            dot:SetSize(size / scale, size / scale)
            dot:Show()
            if type(overlay.CreateLine) == "function" then
                local link = traceLinks[i - 1]
                if not link then
                    link = overlay:CreateLine(nil, "OVERLAY", nil, 1)
                    if link then
                        link:SetColorTexture(.38, .93, .83, .68)
                        traceLinks[i - 1] = link
                    end
                end
                if link then
                    link:SetThickness(2 / scale)
                    link:SetStartPoint("TOPLEFT", overlay, previous[1], previous[2])
                    link:SetEndPoint("TOPLEFT", overlay, at[1], at[2])
                    link:Show()
                end
            end
        end
        traceCache = {trace = trace, api = api, mapID = mapID, w = width, h = height, scale = scale,
            project = api and api.WorldFromMap, unproject = api and api.MapFromWorld}
    end

    local function projectRegion(region, api, mapID)
        local cx, cy, rx, ry = unpack(region.coords)
        local x, y = project(api, region.spot.map, mapID, cx, cy)
        if not x or not y then return end
        local ex, ey = project(api, region.spot.map, mapID, cx + rx, cy + ry)
        if not ex or not ey then return end
        local sx, sy = (ex - x) / rx, (ey - y) / ry
        if sx <= 0 or sy <= 0 then return end
        local anchor = region.anchor
        return {
            x = anchor and x + (anchor[1] - cx) * sx or x,
            y = anchor and y + (anchor[2] - cy) * sy or y,
            sx = sx, sy = sy, dx = x - cx * sx, dy = y - cy * sy,
            left = x + (region.left - cx) * sx, right = x + (region.right - cx) * sx,
            top = y + (region.top - cy) * sy, bottom = y + (region.bottom - cy) * sy,
        }
    end

    local function scanBands(region)
        local bands, points, xs = {}, region.outline, {}
        local step = (region.bottom - region.top) / region.bands
        for row = 1, region.bands do
            local top = region.top + (row - 1) * step
            local y = top + step / 2
            for i = #xs, 1, -1 do xs[i] = nil end
            local previous = points[#points]
            for _, point in ipairs(points) do
                if (point[2] > y) ~= (previous[2] > y) then
                    xs[#xs + 1] = point[1] + (y - point[2]) * (previous[1] - point[1]) / (previous[2] - point[2])
                end
                previous = point
            end
            table.sort(xs)
            for i = 1, #xs - 1, 2 do
                bands[#bands + 1] = {xs[i], top, xs[i + 1] - xs[i], step}
            end
        end
        return bands
    end

    -- A preview envelope around documented nodes. A single observation gets a
    -- small visual halo, which does not imply a verified farming boundary.
    local function materialEnvelope(spot, point)
        local samples = {{point[1], point[2]}}
        for i = 1, math.min(12, #(point.trace or {})) do
            local x, y = tracePoint(point.trace[i])
            if x then samples[#samples+1] = {x, y} end
        end
        local nearby = {}
        for _, key in ipairs(point.nodeKeys or {}) do
            if type(key) == "number" and key >= 0 and key <= 9999 then
                local x, y = (math.floor(key / 100) + .5) / 100, (key % 100 + .5) / 100
                local distance = (x-point[1])^2 + (y-point[2])^2
                if distance <= .10^2 then nearby[#nearby+1] = {x, y, distance = distance} end
            end
        end
        table.sort(nearby, function(a,b) return a.distance < b.distance end)
        for i = 1, math.min(20, #nearby) do samples[#samples+1] = nearby[i] end
        local corners, radius = {}, #samples > 1 and .006 or .015
        for _, p in ipairs(samples) do
            for _, dx in ipairs({-radius, radius}) do
                for _, dy in ipairs({-radius, radius}) do
                    corners[#corners+1] = {math.max(0, math.min(1,p[1]+dx)), math.max(0, math.min(1,p[2]+dy))}
                end
            end
        end
        table.sort(corners, function(a,b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
        local function cross(a,b,c) return (b[1]-a[1])*(c[2]-a[2]) - (b[2]-a[2])*(c[1]-a[1]) end
        local hull = {}
        for _, p in ipairs(corners) do
            while #hull >= 2 and cross(hull[#hull-1],hull[#hull],p) <= 0 do table.remove(hull) end
            hull[#hull+1] = p
        end
        local lower = #hull
        for i = #corners-1, 1, -1 do
            local p = corners[i]
            while #hull > lower and cross(hull[#hull-1],hull[#hull],p) <= 0 do table.remove(hull) end
            hull[#hull+1] = p
        end
        table.remove(hull)
        local left, top, right, bottom = 1, 1, 0, 0
        for _, p in ipairs(hull) do
            left, top = math.min(left,p[1]), math.min(top,p[2])
            right, bottom = math.max(right,p[1]), math.max(bottom,p[2])
        end
        if #hull < 3 or right <= left or bottom <= top then return end
        return {spot = {map = spot.map, color = {.38,.93,.83}}, outline = hull, bands = 24,
            left = left, top = top, right = right, bottom = bottom,
            coords = {(left+right)/2, (top+bottom)/2, (right-left)/2, (bottom-top)/2}}
    end

    local function placeArtwork(region, width, height, revision)
        local art = region.art
        if not art then
            art = CreateFrame("Frame", nil, overlay)
            art:SetSize(1, 1)
            art:Hide()
            region.art = art
            region.strips, region.lines = {}, {}
            if region.fillFile then
                local fill = art:CreateTexture(nil, "ARTWORK")
                if fill:SetTexture(region.fillFile) ~= false then
                    fill:SetPoint("TOPLEFT", art, "TOPLEFT")
                    region.fill = fill
                else
                    fill:Hide()
                end
            end
            if not region.fill and not region.kind then
                region.bandsGeometry = scanBands(region)
                for i = 1, #region.bandsGeometry do region.strips[i] = art:CreateTexture(nil, "ARTWORK") end
            end
            for i = 1, region.kind and 0 or #region.outline do
                local line = art:CreateLine(nil, "OVERLAY")
                region.lines[i] = line
            end
            if region.kind == "points" then
                region.pointMarkers = {}
                for i = 1, #region.outline do
                    local pointMarker = art:CreateTexture(nil, "OVERLAY", nil, 3)
                    pointMarker:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
                    pointMarker:SetTexCoord(.08, .92, .08, .92)
                    region.pointMarkers[i] = pointMarker
                end
            end
            styleRegion(region)
        end
        local g = region.geometry
        local left, top = g.left * width, g.top * height
        if region.artLeft ~= left or region.artTop ~= top then
            art:ClearAllPoints()
            art:SetPoint("TOPLEFT", overlay, "TOPLEFT", left, -top)
            region.artLeft, region.artTop = left, top
        end
        local sx, sy = g.sx * width, g.sy * height
        -- OpenMap can move the contour to a new canvas origin without changing its size.
        -- Ignore floating-point noise in the projected size, in canvas units.
        if not region.artSX or math.abs(sx - region.artSX) > 1e-6 or math.abs(sy - region.artSY) > 1e-6 then
            local dx, dy = region.left * sx, region.top * sy
            if region.fill then
                region.fill:SetSize((region.right - region.left) * sx, (region.bottom - region.top) * sy)
            else
                for i, band in ipairs(region.bandsGeometry or {}) do
                    local strip = region.strips[i]
                    strip:ClearAllPoints()
                    strip:SetPoint("TOPLEFT", art, "TOPLEFT", band[1] * sx - dx, dy - band[2] * sy)
                    strip:SetSize(band[3] * sx, band[4] * sy)
                end
            end
            for i, line in ipairs(region.lines) do
                local a, b = region.outline[i], region.outline[i % #region.outline + 1]
                line:SetStartPoint("TOPLEFT", art, a[1] * sx - dx, dy - a[2] * sy)
                line:SetEndPoint("TOPLEFT", art, b[1] * sx - dx, dy - b[2] * sy)
            end
            for i, pointMarker in ipairs(region.pointMarkers or {}) do
                local point = region.outline[i]
                pointMarker:ClearAllPoints()
                pointMarker:SetPoint("CENTER", art, "TOPLEFT", point[1] * sx - dx, dy - point[2] * sy)
            end
            region.artSX, region.artSY = sx, sy
        end
        region.artRevision = revision
    end

    local function contains(region, x, y)
        local g = region.geometry
        if x < g.left or x > g.right or y < g.top or y > g.bottom then return false end
        local localX, localY = (x - g.dx) / g.sx, (y - g.dy) / g.sy
        local points, inside = region.outline, false
        if region.kind then
            for _, point in ipairs(points) do
                local dx, dy = (localX - point[1]) / region.radiusX, (localY - point[2]) / region.radiusY
                if dx * dx + dy * dy <= 1 then return true end
            end
            return false
        end
        local previous = points[#points]
        for _, point in ipairs(points) do
            if (point[2] > localY) ~= (previous[2] > localY)
                and localX < point[1] + (localY - point[2]) * (previous[1] - point[1]) / (previous[2] - point[2]) then
                inside = not inside
            end
            previous = point
        end
        return inside
    end

    local function viewport(view, viewWidth, width, height, scale)
        local viewHeight = view.GetHeight and view:GetHeight()
        if not viewHeight or viewHeight <= 0 then return end
        if view.GetCurrentScrollX and view.GetCurrentScrollY then
            local x, y = view:GetCurrentScrollX(), view:GetCurrentScrollY()
            if x and y and x == x and y == y then
                local halfWidth = viewWidth / (2 * width * scale)
                local halfHeight = viewHeight / (2 * height * scale)
                return x - halfWidth, y - halfHeight, x + halfWidth, y + halfHeight
            end
        end
        if not (canvas.GetLeft and view.GetEffectiveScale) then return end
        local cx, cy, vx, vy = canvas:GetLeft(), canvas:GetTop(), view:GetLeft(), view:GetTop()
        local cs, vs = canvas:GetEffectiveScale(), view:GetEffectiveScale()
        if not (cx and cy and vx and vy and cs and vs and cs > 0 and vs > 0) then return end
        -- Convert screen bounds to the same normalized canvas coordinates as the artwork.
        local left = (vx * vs - cx * cs) / (width * cs)
        local top = (cy * cs - vy * vs) / (height * cs)
        return left, top, left + viewWidth * vs / (width * cs), top + viewHeight * vs / (height * cs)
    end

    local active, detailed = {}, {}
    local visibleMap, lastAPI, lastProject, lastUnproject, lastWidth, lastHeight, lastViewWidth, lastLevel, lastScale
    local lastLeft, lastTop, lastRight, lastBottom, lastHidden
    local focusDirty
    local hoverGeometryRevision, lastHitRevision, lastCursorX, lastCursorY, lastHit = 0, -1, nil, nil, nil
    local revision = 0
    local function updateRegions(mapID, api, width, height, viewWidth, level, scale, left, top, right, bottom)
        local projection, unprojection = api and api.WorldFromMap, api and api.MapFromWorld
        local changedMap = visibleMap ~= mapID or lastAPI ~= api or lastProject ~= projection or lastUnproject ~= unprojection
        if changedMap then
            for _, region in ipairs(active) do
                region.marker:Hide()
                if region.art then region.art:Hide() end
            end
            active = api and regions or regionsByMap[mapID] or {}
            for _, region in ipairs(active) do
                region.geometry = projectRegion(region, api, mapID)
            end
        end
        if changedMap or width ~= lastWidth or height ~= lastHeight then revision = revision + 1 end
        if level ~= lastLevel then overlay:SetFrameLevel(level) end
        if changedMap or width ~= lastWidth or height ~= lastHeight or scale ~= lastScale
            or viewWidth ~= lastViewWidth or level ~= lastLevel
            or left ~= lastLeft or top ~= lastTop or right ~= lastRight or bottom ~= lastBottom
            or focusDirty or db.hideMapSpots ~= lastHidden then
            hoverGeometryRevision = hoverGeometryRevision + 1
            for i = #detailed, 1, -1 do detailed[i] = nil end
            local focusVisible = focus and mapID == focus.map
            if focusPoint and focus then
                local x, y = project(api, focus.map, mapID, focusPoint[1], focusPoint[2])
                if projectedCoordinate(x,api) and projectedCoordinate(y,api)
                    and (not left or x >= left and x <= right and y >= top and y <= bottom) then
                    materialMarker:ClearAllPoints()
                    materialMarker:SetPoint("CENTER", overlay, "TOPLEFT", x * width, -y * height)
                    materialMarker:SetSize(24 / scale, 24 / scale)
                    materialMarker:Show()
                    drawTrace(api, mapID, width, height, scale)
                    focusVisible = true
                else materialMarker:Hide(); hideTrace() end
            else materialMarker:Hide(); hideTrace() end

            if materialArea then
                local g = projectRegion(materialArea, api, mapID)
                if g then
                    materialArea.geometry = g
                    placeArtwork(materialArea, width, height, hoverGeometryRevision)
                    materialArea.art:SetFrameLevel(level + 1)
                    materialArea.artScale = scale
                    for _, line in ipairs(materialArea.lines) do line:SetThickness(2 / scale) end
                    materialArea.art:Show()
                elseif materialArea.art then materialArea.art:Hide() end
            end

            if focus and not focusBounds and api and not focusVisible and left then
                local x, y = project(api, focus.map, mapID, .5, .5)
                focusVisible = x and y and x >= left and x <= right and y >= top and y <= bottom
            end
            local padX, padY = 22 / (width * scale), 22 / (height * scale)
            for _, region in ipairs(active) do
                local g = region.geometry
                local focused = region.spot == focus and (not focusArea or region.area == focusArea)
                local enabled = (focused or not db.hideMapSpots) and not (materialArea and region.spot == focus)
                local pointSet = region.kind == "points"
                local threshold = pointSet and .08 or .8
                local zoomed = g and (focused or not api or width * scale * g.sx >= viewWidth * threshold)
                local showArt = enabled and zoomed and region.kind ~= "entrance" and (not left or
                    (g.right >= left - padX and g.left <= right + padX and g.bottom >= top - padY and g.top <= bottom + padY))
                local showMarker = enabled and g and (pointSet and not zoomed or not pointSet and (zoomed or region.first)) and (not left or
                    (g.x >= left - padX and g.x <= right + padX and g.y >= top - padY and g.y <= bottom + padY))
                if focused and (showArt or showMarker) then focusVisible = true end
                styleRegion(region)
                local marker = region.marker
                if showMarker then
                    if region.markerRevision ~= revision then
                        marker:ClearAllPoints()
                        marker:SetPoint("CENTER", overlay, "TOPLEFT", g.x * width, -g.y * height)
                        region.markerRevision = revision
                    end
                    local size = (focused and 24 or 14) / scale
                    if region.markerSize ~= size then
                        marker:SetSize(size, size)
                        region.markerSize = size
                    end
                    local markerLevel = level + (focused and 3 or 2)
                    if region.markerLevel ~= markerLevel then
                        marker:SetFrameLevel(markerLevel)
                        region.markerLevel = markerLevel
                    end
                end
                if marker:IsShown() ~= not not showMarker then marker:SetShown(not not showMarker) end
                if showArt then
                    if region.artRevision ~= revision then placeArtwork(region, width, height, revision) end
                    if region.artLevel ~= level then
                        region.art:SetFrameLevel(level + 1)
                        region.artLevel = level
                    end
                    if region.artScale ~= scale then
                        region.artScale = scale
                        local thickness = ((hovered == region or focused) and 2.25 or 1.25) / scale
                        for _, line in ipairs(region.lines) do line:SetThickness(thickness) end
                        for _, pointMarker in ipairs(region.pointMarkers or {}) do
                            pointMarker:SetSize(13 / scale, 13 / scale)
                        end
                    end
                    detailed[#detailed + 1] = region
                end
                if region.art and region.art:IsShown() ~= not not showArt then region.art:SetShown(not not showArt) end
            end
            banner:SetShown(not not focusVisible)
        end
        focusDirty, lastHidden = false, db.hideMapSpots
        if banner:IsShown() then
            local preview = previewingOtherRoute()
            setTextIfChanged(bannerAction, preview and L("Volver al HUD") or L("Abrir sesión"))
            setTextIfChanged(bannerStatus, preview and (L("Solo vista previa · ") .. spots[selected].name)
                or L("Abrir el HUD no inicia el farmeo."))
        end
        visibleMap, lastAPI, lastProject, lastUnproject = mapID, api, projection, unprojection
        lastWidth, lastHeight, lastViewWidth, lastLevel, lastScale = width, height, viewWidth, level, scale
        lastLeft, lastTop, lastRight, lastBottom = left, top, right, bottom
    end

    local elapsedTotal = 0
    watcher:SetScript("OnUpdate", guard(L("Render del mapa"), function(_, elapsed)
        if db.hideMapSpots and not focus then return end
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < .05 then return end
        elapsedTotal = 0
        local mapID = map:GetMapID()
        local width, height = canvas:GetSize()
        local view = map.ScrollContainer or map
        local viewWidth = view:GetWidth()
        local scale = view.GetCanvasScale and view:GetCanvasScale() or 1
        if not scale or scale <= 0 then scale = 1 end
        if not mapID or width <= 0 or height <= 0 or viewWidth <= 0 then
            materialMarker:Hide()
            hideTrace()
            banner:Hide()
            focusDirty = true
            return
        end
        local api = publicValue(_G.OpenMapAPI)
        if type(api) ~= "table" or publicCall(api.IsStitched) ~= true then
            api = nil
        elseif type(api.WorldFromMap) ~= "function" or type(api.MapFromWorld) ~= "function" then
            report("OpenMap", L("Faltan las funciones de proyección WorldFromMap o MapFromWorld."))
            api = nil
        end
        local artLevel = api and publicCall(api.ArtTopLevel)
        artLevel = positiveNumber(artLevel) and artLevel or nil
        local level = math.max(canvas:GetFrameLevel() + 4, artLevel and artLevel + 1 or 0)
        updateRegions(mapID, api, width, height, viewWidth, level, scale, viewport(view, viewWidth, width, height, scale))

        if markerHover and markerHover.marker:IsVisible() then
            showTooltip(markerHover)
            return
        end
        markerHover = nil
        local cursorX, cursorY = GetCursorPosition()
        local cursorChanged = cursorX ~= lastCursorX or cursorY ~= lastCursorY
        local geometryChanged = lastHitRevision ~= hoverGeometryRevision
        local hit = lastHit
        if cursorChanged or geometryChanged then
            lastCursorX, lastCursorY, lastHitRevision = cursorX, cursorY, hoverGeometryRevision
            hit = nil
            if #detailed > 0 then
                local x, y
                if api and api.CursorPosition then
                    local u, v = publicCall(api.CursorPosition)
                    if type(u) == "number" and type(v) == "number" then x, y = publicCall(api.MapFromWorld, mapID, u, v) end
                elseif map.GetNormalizedCursorPosition and (not map.IsCanvasMouseFocus or map:IsCanvasMouseFocus()) then
                    x, y = map:GetNormalizedCursorPosition()
                end
                if x and y then
                    for _, region in ipairs(detailed) do
                        if contains(region, x, y) then hit = region; break end
                    end
                end
            end
            lastHit = hit
        end
        showTooltip(hit)
    end))
    local function setFocus(spot, areaIndex, point)
        if spot and not point then
            point = spot.combatFocus and (spot.combatFocus[areaIndex or 0] or spot.combatFocus[0]) or spot.nodePoint
        end
        if spot ~= focus or areaIndex ~= focusArea or point ~= focusPoint then
            focusDirty = true
            banner:Hide()
            if materialArea and materialArea.art then materialArea.art:Hide() end
            materialArea = spot and point and not point.combat and materialEnvelope(spot, point) or nil
        end
        focus, focusArea, focusBounds, markerHover, focusPoint = spot, areaIndex, nil, nil, point
        materialMarker:Hide()
        hideTrace()
        if spot then
            local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
            for _, region in ipairs(regionsByMap[spot.map] or {}) do
                if region.spot == spot and (not areaIndex or region.area == areaIndex) then
                    left, top = math.min(left, region.left), math.min(top, region.top)
                    right, bottom = math.max(right, region.right), math.max(bottom, region.bottom)
                end
            end
            if left < right and top < bottom then focusBounds = {left, top, right, bottom} end
            local suffix = areaIndex and (L(" · Sector ") .. areaIndex) or ""
            if focusPoint then
                local x, y = focusPoint[1], focusPoint[2]
                local minX, minY, maxX, maxY = x, y, x, y
                local trace = focusPoint.trace
                local pathShown = type(trace) == "table" and #trace > 1
                if pathShown then
                    for i = 1, math.min(12, #trace) do
                        local px, py = tracePoint(trace[i])
                        if px then
                            minX, minY = math.min(minX,px), math.min(minY,py)
                            maxX, maxY = math.max(maxX,px), math.max(maxY,py)
                        end
                    end
                end
                if materialArea then
                    minX, minY = math.min(minX, materialArea.left), math.min(minY, materialArea.top)
                    maxX, maxY = math.max(maxX, materialArea.right), math.max(maxY, materialArea.bottom)
                end
                local margin = pathShown and .045 or .09
                focusBounds = {math.max(0, minX-margin), math.max(0, minY-margin),
                    math.min(1, maxX+margin), math.min(1, maxY+margin)}
                bannerText:SetText(focusPoint.combat and L("Bajas observadas · %.1f, %.1f"):format(x*100,y*100) or pathShown and L("Inicio orientativo · nodos documentados") or L("Referencia de material · ") .. spot.name)
            else
                bannerText:SetText(focusBounds and (L("Farmeo en el mapa · ") .. spot.name .. suffix) or L("Solo zona · sin punto confirmado"))
                focusBounds = focusBounds or {0, 0, 1, 1}
            end
        end
        syncVisibility()
        return focusBounds
    end
    watcher:SetScript("OnHide", function() setFocus() end)
    mapOutlineCount = #regions
    syncMapVisibility = syncVisibility
    return setFocus
end

local function materialContext()
    local _, class = publicCall(UnitClass, "player")
    local overall, equipped = publicCall(GetAverageItemLevel)
    local level, skills = publicCall(UnitLevel, "player"), professionRanks()
    level = positiveNumber(level) and math.floor(level) or 0
    return {level = level, class = type(class) == "string" and class or nil,
        itemLevel = positiveNumber(equipped) and equipped or positiveNumber(overall) and overall or nil,
        now = publicCall(GetServerTime), character = playerCharacter(), sessions = db.sessions,
        skill = function(req) if skills then return professionStatus(req, skills) end end,
        skillRank = function(prof) return gatheringRank(skills, prof) end,
        observed = _G.TuFarmeoForeverMaterialDrops, mobs = _G.TuFarmeoForeverOnlineDrops,
        classic = _G.TuFarmeoForeverClassicDrops, levels = _G.TuFarmeoForeverCombatLevels,
        nodeRows = _G.TuFarmeoForeverMaterialNodeRows, gatherEvidence = _G.TuFarmeoForeverGatherEvidence,
        measuredStacks = _G.TuFarmeoForeverGatherStacks,
        mapMin = function(id)
            local lower = publicCall(C_Map and C_Map.GetMapLevels,id)
            if positiveNumber(lower) then return lower end
        end,
        dimensions = function(id)
            local w, h = publicCall(C_Map and C_Map.GetMapWorldSize,id)
            if positiveNumber(w) and positiveNumber(h) then return w,h end
        end,
    }
end

local function materialDiagnostic(query)
    local material = addon.materials
    local context = materialContext()
    local observed, skinCount = 0, 0
    for _ in pairs(context.observed or {}) do observed = observed + 1 end
    for _ in pairs(_G.TuFarmeoForeverMaterialSkin or {}) do skinCount = skinCount + 1 end
    local date = _G.TuFarmeoForeverMaterialDataStamp or L("sin verificar")
    local prefix = L("Tu Farmeo Forever · Materiales: ")
    print(prefix .. L("datos %s · %d materiales · %d rutas de combate · %d perfiles de desuello · %d grupos de nodos"):format(
        date, #material.catalog, observed, skinCount, #(context.nodeRows or {})))
    local here = publicCall(C_Map and C_Map.GetBestMapForUnit,"player")
    local worldSized = positiveNumber(here) and context.dimensions(here)
    print(prefix .. L("Auctionator %s · nivel %s · mapa %s"):format(
        market.auctionatorAvailable() and L("conectado") or L("no disponible"),
        context.level > 0 and L("confirmado") or L("sin confirmar"),
        not positiveNumber(here) and L("sin zona confirmada") or worldSized and L("confirmado con dimensiones") or L("sin dimensiones")))
    if query == "" then return end

    local item = addon.materialsUI.resolveMaterial(query)
    if not item then
        print(prefix .. L("usa el nombre exacto en español o inglés, o el ID del objeto."))
        return
    end
    local profession = item[4]
    local gathering = profession=="Minería" or profession=="Herboristería" or profession=="Desuello"
    local qualification = gathering and context.skillRank(profession)
    context.nodeMode = "foot" -- diagnostic only; does not change player preference
    local ranked, leads = material.rank(spots,item[1],context)
    local readable = { current=L("vigente"), stale=L("antigua"), unknownAge=L("sin fecha"), unavailable=L("API no disponible"),
        missing=L("sin precio del escaneo") }
    local quote = market.materialQuote(item[1])
    local skillSummary = ""
    if gathering then
        skillSummary = " · " .. L(profession) .. " " .. (qualification == nil and L("sin confirmar")
            or qualification == 0 and L("no aprendida") or L("confirmada"))
    end
    print(prefix .. L("%s · AH %s%s · %d estimables, %d referencias sin tasa (prueba a pie)"):format(
        addon.materials.name(item[1]), readable[quote.status] or L("sin verificar"), skillSummary, #ranked, #leads))
end

local init = CreateFrame("Frame")
init:RegisterEvent("ADDON_LOADED")
init:RegisterEvent("PLAYER_LOGIN")
local mapReady
local function prepareMap()
    if not mapReady then mapReady = buildMap() end
    return mapReady
end

init:SetScript("OnEvent", guard(L("Inicio"), function(_, event, name)
    if event == "ADDON_LOADED" and name == "TuFarmeoForever" then
        TuFarmeoForeverDB = TuFarmeoForeverDB or {}
        db = TuFarmeoForeverDB
        addon.visual.configure(db)
        if addon.configureLanguage then addon.configureLanguage(db) end
        db.sessions = db.sessions or {}
        if db.rewardSound == nil then db.rewardSound = true end
        if db.rewardVolume == nil then db.rewardVolume = 80 end
        spots = catalog.load(addon.spots, _G.TuFarmeoForeverLocalCatalog, report)
        addon.access.starter = db.starterView == true and not db.activeSession
        addon.materials.addGatheringZones(spots, _G.TuFarmeoForeverMaterialNodeRows)
        spots = addon.access.routes(spots, db)
        local previous = ({ "condores", "perlas", "pieles" })[db.selected] or db.selected
        selected = 1
        for index, spot in ipairs(spots) do
            if spot.id == previous then selected = index; break end
        end
        if spots[selected].id ~= previous then db.selectedArea = nil end
        selectedMapPoint = db.selectedMapPoint
        if type(selectedMapPoint) ~= "table" or selectedMapPoint.spotID ~= spots[selected].id then
            selectedMapPoint = nil
            db.selectedMapPoint = nil
        end
        market.init(report)
        refreshTargetMarkers()
        session.init(db.sessions, guard, showReward, db, playerCharacter(), function(profession)
            return gatheringRank(professionRanks(), profession)
        end)
        buildHUD()
        openSpotMap = addon.navigation.mapAction(prepareMap, report)
        local openMaterialPanel
        openMaterialPanel, hideMaterials = addon.materialsUI.setup(spots, {panel = panel, label = makeLabel, button = button, guard = guard}, {
            map = openSpotMap,
            measure = function(row, plannedCount)
                local spot = row.spot
                local goalName
                if plannedCount ~= nil then
                    goalName = addon.materials.name(row.itemID)
                    if not (goalName and addon.materials.quantity(plannedCount) == plannedCount) then return false end
                    if session.running() then
                        print(L("Tu Farmeo Forever: termina el farmeo actual antes de usar una nueva meta."))
                        return false
                    end
                    if db.goalGoldCopper or db.goalItemID and
                        (db.goalItemID ~= row.itemID or db.goalItemCount ~= plannedCount) then
                        print(L("Tu Farmeo Forever: ya tienes una meta. Usa Medir para conservarla o bórrala desde Meta."))
                        return false
                    end
                end
                if session.running() then
                    if spots[selected].id == spot.id and session.measurement() == row.itemID then
                        selectSpot(selected)
                        return true
                    end
                    print(L("Tu Farmeo Forever: termina el farmeo actual antes de iniciar una medición."))
                    return false
                end
                for i, candidate in ipairs(spots) do
                    if candidate.id == spot.id then
                        local route = {spotID = spot.id, itemID = row.itemID, gathering = row.gathering, point = row.point}
                        if goalName then
                            db.goalItemID, db.goalItemName, db.goalItemCount = row.itemID, goalName, plannedCount
                        end
                        selectSpot(i, nil, route)
                        return true
                    end
                end
            end,
            context = materialContext,
        })
        showMaterials = function(...)
            if hideTop then hideTop() end
            return openMaterialPanel(...)
        end
        if type(db.topFavorites) ~= "table" then db.topFavorites = {} end
        addon.crafting.setup({panel=panel, label=makeLabel, button=button}, professionRanks)
        showTop, addMinimapButton, showHelp, showJournal, hideTop = addon.navigation.setup(spots,
            {panel = panel, label = makeLabel, button = button, guard = guard},
            {rate = rate, select = selectSpot, map = openSpotMap, search = showSearch, materials = showMaterials, crafting = addon.crafting.open,
                closeMaterials = hideMaterials,
                session = function() hud:Show(); refresh() end,
                sessionStatus = function()
                    local id, paused, reason = session.status()
                    if id then
                        for _, spot in ipairs(spots) do
                            if spot.id == id then return spot.name, true, paused, reason end
                        end
                        return L("Ruta no disponible"), true, paused, reason
                    end
                    return spots[selected].name, false
                end,
                watchSession = function(callback) session.watchStatus(guard(L("Estado del menú"), callback)) end,
                closeSearch = function() if search then search:Hide() end end,
                topFavorites = db.topFavorites,
                combatHistory = function() return db.sessions, playerCharacter(), session.revision end,
                personalRate = function(spot, level, class, area)
                    return session.personalRate(db.sessions, spot.id, playerCharacter(), level, class, area)
                end,
                history = function() return session.history(db.sessions, playerCharacter(), false) end,
                isCrowded = function(spotID)
                    local stamp = db.crowdedSpots and db.crowdedSpots[spotID]
                    local age = stamp and GetServerTime() - stamp
                    return age and age >= 0 and age < 1800 or false
                end,
                professionStatus = professionStatus})
        SLASH_TUFARMEOFOREVER1 = "/tf"
        SlashCmdList.TUFARMEOFOREVER = guard("/tf", function(message)
            if addon.command then message = addon.command(message) end
            if message == "ajustes" and addon.openSettings then addon.openSettings(); return end
            local mode = message:match("^%s*catalogo%s*(%a*)%s*$")
            if mode then addon.access.command(db, mode); return end
            if message:match("^%s*sonido%s+probar%s*$") then
                if playRewardSound(true, true) then
                    print(L("Tu Farmeo Forever · prueba enviada al canal principal de sonido."))
                else
                    print(L("Tu Farmeo Forever · no se pudo reproducir el sonido. Revisa el volumen principal de WoW."))
                end
                return
            end
            local setting, option = message:match("^%s*(%a+)%s+(%a+)%s*$")
            if (setting == "efectos" or setting == "sonido") and (option == "on" or option == "off") then
                if setting == "efectos" then
                    db.rewardEffects = option == "on"
                    if not db.rewardEffects then clearReward(); refreshTimer(true) end
                else
                    db.rewardSound = option == "on"
                end
                print(("Tu Farmeo Forever · %s %s."):format(L(setting), option == "on" and L("activados") or L("desactivados")))
                return
            end
            local pause, resume = message:match("^%s*pausa%s*$"), message:match("^%s*continuar%s*$")
            if pause or resume then
                if not session.setManualPause(pause ~= nil) then
                    print(L("Tu Farmeo Forever · no hay una sesión activa."))
                else
                    print(pause and L("Tu Farmeo Forever · pausa manual activada. Usa /tf continuar.")
                        or L("Tu Farmeo Forever · pausa manual desactivada."))
                    refreshTimer(true)
                end
                return
            end
            local materialDiag = message:match("^%s*materiales%s+diagnostico%s+(.+)$")
            -- Explicit byte-safe spellings (accented Latin UTF-8 characters
            -- cannot be matched with a one-byte bracket class in Lua).
            materialDiag = materialDiag or message:match("^%s*materiales%s+diagnóstico%s+(.+)$")
            if materialDiag or message:match("^%s*materiales%s+diagnostico%s*$") or
                message:match("^%s*materiales%s+diagnóstico%s*$") then materialDiagnostic(materialDiag or ""); return end
            local materialQuery = message:match("^%s*materiales%s+(.+)$")
            if materialQuery or message:match("^%s*materiales%s*$") then showMaterials(materialQuery); return end
            local topQuery = message:match("^%s*top%s+(.-)%s*$")
            if topQuery or message:match("^%s*top%s*$") then showTop(topQuery); return end
            if message:match("^%s*historial%s*$") then if showJournal then showJournal() end; return end
            local crowded = message:match("^%s*competido%s+(%a+)%s*$")
            if crowded == "on" or crowded == "off" then
                db.crowdedSpots = db.crowdedSpots or {}
                if crowded == "on" then db.crowdedSpots[spots[selected].id] = GetServerTime()
                else db.crowdedSpots[spots[selected].id] = nil end
                print(L("Tu Farmeo Forever · %s marcado como %s durante 30 minutos."):format(
                    spots[selected].name, crowded == "on" and L("concurrido") or L("libre")))
                if showTop and TuFarmeoForeverTop and TuFarmeoForeverTop:IsShown() then showTop() end
                return
            end
            if message:match("^%s*ayuda%s*$") then showHelp(); return end
            local goal = message:match("^%s*meta%s+(.+)$")
            if goal then
                if goal:match("^borrar%s*$") then
                    db.goalGoldCopper, db.goalItemID, db.goalItemName, db.goalItemCount = nil, nil, nil, nil
                    print(L("Tu Farmeo Forever · meta borrada.")); refreshTimer(true); return
                end
                local amount = goal:match("^oro%s+(%d+)$")
                if amount and tonumber(amount) > 0 then
                    db.goalGoldCopper, db.goalItemID, db.goalItemName, db.goalItemCount = tonumber(amount) * 10000, nil, nil, nil
                    print(L("Tu Farmeo Forever · meta fijada en %s oro."):format(amount)); refreshTimer(true); return
                end
                local itemName, count = goal:match("^objeto%s+(.+)%s+(%d+)$")
                local itemID, localized
                if itemName then itemID, localized = lootNames.find(itemName) end
                if itemID and tonumber(count) > 0 then
                    db.goalGoldCopper, db.goalItemID, db.goalItemName, db.goalItemCount = nil, itemID, localized, tonumber(count)
                    print(L("Tu Farmeo Forever · meta fijada: %d × %s."):format(tonumber(count), localized)); refreshTimer(true); return
                end
                print(L("Tu Farmeo Forever · uso: /tf meta oro 50 | /tf meta objeto Tierra elemental 10 | /tf meta borrar"))
                return
            end
            if message:match("^%s*buscar%s*$") then showSearch(); return end
            if message:match("^%s*diagnostico%s+combate%s+on%s*$") or message:match("^%s*diagnostico%s+combate%s+off%s*$") then
                db.combatDiagnostic = message:match("on%s*$") ~= nil
                print(L("Diagnóstico de combate: ") .. (db.combatDiagnostic and L("activado para la próxima sesión") or L("desactivado")))
                return
            end
            if message:match("^%s*divine%s+confirmar%s*$") then
                if db.divinePreviewOK then db.divineConfirmed = true; db.divinePreviewOK = nil
                    print(L("Divine Shield activado para botín verde, azul y morado."))
                else print(L("Primero prueba Divine Shield en el control de sonido.")) end
                return
            end
            if message:match("^%s*divine%s+off%s*$") then
                db.divineConfirmed, db.divinePreviewOK = nil, nil
                print(L("Divine Shield desactivado.")); return
            end
            if message:match("^%s*diagnostico%s*$") then
                local api = _G.OpenMapAPI
                local mapID = WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
                local stitched = type(api) == "table" and publicCall(api.IsStitched) == true
                local metadata = _G.TuFarmeoForeverDataMeta or {}
                if session.moneyDiagnostic then print(session.moneyDiagnostic()) end
                print(L("Tu Farmeo Forever · mapa: %s (%s) · modo: %s · marcas: %s · farmeos: %d · marcas calibradas: %d"):format(
                    mapReady and L("listo") or L("pendiente"), tostring(mapID or "?"),
                    stitched and L("OpenMap continuo") or "base", db.hideMapSpots and L("ocultas") or L("visibles"), #spots, mapOutlineCount or 0))
                local readMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
                local version = publicCall(readMetadata, "TuFarmeoForever", "Version")
                local stamp = publicCall(readMetadata, "TuFarmeoForever", "X-Git-Commit")
                if type(stamp) ~= "string" or not stamp:match("^[0-9a-f]+$") or #stamp ~= 40 then stamp = nil end
                local _, clientBuild = publicCall(GetBuildInfo)
                print(L("Tu Farmeo Forever · addon: %s (%s) · cliente: %s"):format(
                    tostring(version or L("n/d")), stamp and stamp:sub(1, 12) or L("sin sello Git"), tostring(clientBuild or L("n/d"))))
                print(L("Tu Farmeo Forever · datos: %s · build de los datos Forever %s · catálogo integrado %d rutas"):format(
                    tostring(metadata.catalog or L("n/d")), tostring(metadata.clientBuild or L("n/d")), #(_G.TuFarmeoForeverLocalCatalog or {})))
                print("Tu Farmeo Forever · Auctionator: " .. (market.auctionatorAvailable() and L("conectado") or L("no disponible")))
                return
            end
            local mode = message:match("^%s*mapa%s+(%a+)%s*$")
            if mode == "on" or mode == "off" then
                db.hideMapSpots = mode == "off"
                if syncMapVisibility then syncMapVisibility() end
                print(L("Tu Farmeo Forever: marcas ") .. (db.hideMapSpots and L("ocultas.") or L("activadas.")))
                return
            end
            if hud:IsShown() then hud:Hide() else hud:Show(); refresh() end
        end)
        if hooksecurefunc and _G.ToggleWorldMap then
            hooksecurefunc("ToggleWorldMap", guard(L("Abrir mapa"), function()
                if not prepareMap() then report(L("Abrir mapa"), L("Lienzo de WorldMapFrame no disponible.")) end
            end))
        end
    end
    if db then prepareMap() end
    if addMinimapButton and not minimapReady then minimapReady = addMinimapButton() end
    if mapReady and minimapReady then init:UnregisterAllEvents() end
end))
