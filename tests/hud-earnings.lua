-- Exercise the HUD that /tf opens, using actual loot and wallet events.
local addon = {}
local frames, messages, advance = dofile("tests/support/fake-ui.lua")
local tick
C_Timer.After = function() end
C_Timer.NewTicker = function(interval, callback)
    assert(interval == 1)
    tick = callback
    return {Cancel = function() end}
end
local balance = 1000
local grouped = false
function IsInGroup() return grouped end
function GetMoney() return balance end
function GetServerTime() return 10000 end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Botín: %s", "Botín: %sx%d"
local link = "|Hitem:4306:0:0:0:0:0:0:0|h[Paño de seda]|h"
C_Item = {GetItemInfo=function() return "Paño de seda", link, 1, 1, 1, "", "", 20, "", 12345, 550, 0, 0, 0 end}
TuFarmeoForeverDB = {selected="needles-harpias", rewardEffects=false, rewardSound=false}
C_Map = {GetBestMapForUnit=function() return 1441 end}
for line in io.lines("TuFarmeoForever.toc") do
    local file = line:match("^%s*([^#%s]%S*%.lua)%s*$")
    if file then assert(loadfile(file))("TuFarmeoForever", addon) end
end
local function event(name, ...)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
    end
end
local function chat(name, lineID, text)
    event(name, text, "", "", "", "", "", 0, 0, "", 0, lineID)
end
local function button(label)
    for _, f in ipairs(frames) do
        if f.kind=="Button" and f:IsVisible() and f:GetText()==label then return f end
    end
    error("Missing button: " .. label)
end
local function press(label)
    local b=button(label)
    b.scripts.OnClick(b)
end
event("ADDON_LOADED", "TuFarmeoForever")
SlashCmdList.TUFARMEOFOREVER("")
local hud=button("Iniciar").parent
local function value(caption)
    for i, f in ipairs(hud.children) do
        if f.kind=="FontString" and f:GetText()==caption then
            local nextFont=assert(hud.children[i+1])
            assert(nextFont.kind=="FontString" and nextFont:IsVisible())
            return nextFont:GetText()
        end
    end
    error("Missing caption: " .. caption)
end
local function coin(amount, metal)
    return ("%d |TInterface\\MoneyFrame\\UI-%sIcon:13:13|t"):format(amount,metal)
end
assert(value("MONEDAS RECOGIDAS")=="—" and value("BOTÍN SI LO VENDES")=="—")
press("Iniciar")
assert(value("MONEDAS RECOGIDAS")==coin(0,"Copper"))
chat("CHAT_MSG_LOOT",1,"Botín: "..link.."x2")
advance(1); tick()
assert(value("MONEDAS RECOGIDAS")==coin(0,"Copper"))
assert(value("BOTÍN SI LO VENDES")==coin(11,"Silver"), tostring(value("BOTÍN SI LO VENDES")) .. " | " .. table.concat(messages,"; "))
assert(value("ORO/H ESTIMADO")=="—")
press("Detalles")
local function detailsInclude(pattern)
    for _, f in ipairs(hud.children) do
        if f.kind=="FontString" and f:IsVisible() and (f:GetText() or ""):find(pattern,1,true) then return true end
    end
end
assert(detailsInclude("Top · Faltan 4:59 activos para esta muestra"))
assert(detailsInclude("Oro/h disponible al minuto"))
assert(detailsInclude("Paño de seda ×2"))
assert(not detailsInclude("6.60 oro/h"))
chat("CHAT_MSG_MONEY",2,"Loot money")
balance=balance+200
event("PLAYER_MONEY")
advance(59); tick()
assert(value("MONEDAS RECOGIDAS")==coin(2,"Silver"))
assert(value("BOTÍN SI LO VENDES")==coin(11,"Silver"), tostring(value("BOTÍN SI LO VENDES")) .. " | " .. table.concat(messages,"; "))
assert(value("ORO/H ESTIMADO")=="7.80")
assert(detailsInclude("7.80 oro/h potencial · ritmo preliminar"))
assert(detailsInclude("Monedas recogidas: " .. coin(2, "Silver"):gsub(":13:13", ":11:11") .. "  ·  1.20 oro/h"))
assert(detailsInclude("Vendedor: " .. coin(11, "Silver"):gsub(":13:13", ":11:11") .. "  ·  6.60 oro/h"))
press("Ocultar")
assert(not detailsInclude("BOTÍN DE MAYOR VALOR ESTIMADO"))
press("Detalles")
local fullHeight = hud:GetHeight()
local sessionBefore = addon.session.live()
SlashCmdList.TUFARMEOFOREVER("meta objeto Paño de seda 10")
press("Compactar")
assert(hud:GetHeight()==219 and fullHeight>219 and TuFarmeoForeverDB.hudCompact)
assert(addon.session.live()==sessionBefore and TuFarmeoForeverDB.goalItemCount==10)
assert(detailsInclude("Meta · 2 / 10") and detailsInclude("Top · Faltan 4:00"))
assert(not detailsInclude("BOTÍN DE MAYOR VALOR ESTIMADO"))
assert(value("BOTÍN SI LO VENDES")==coin(11,"Silver"))
assert(button("Mapa"):IsVisible() and button("Meta"):IsVisible())
local function buttonHidden(text)
    for _, f in ipairs(hud.children) do
        if f.kind=="Button" and f:GetText()==text then return not f:IsVisible() end
    end
end
assert(buttonHidden("Historial") and buttonHidden("Detalles"))
hud:Hide()
SlashCmdList.TUFARMEOFOREVER("")
assert(button("Ampliar") and hud:GetHeight()==219)
press("Pausar")
advance(20); tick()
assert(value("TIEMPO ACTIVO")=="01:00")
assert(value("ORO/H ESTIMADO")=="7.80")
press("Ampliar")
assert(hud:GetHeight()==335 and not TuFarmeoForeverDB.hudCompact)
assert(detailsInclude("Meta · 2 / 10") and button("Historial"):IsVisible())
assert(addon.session.live()==sessionBefore)
press("Continuar")
advance(240); tick()
assert(detailsInclude("Top · Muestra de ruta lista para guardar"))
grouped = true
event("GROUP_ROSTER_UPDATE")
tick() -- even with no change in elapsed time
assert(detailsInclude("Top · No cuenta: sesión en grupo"))
grouped = false
event("GROUP_ROSTER_UPDATE")
tick()
assert(detailsInclude("Top · No cuenta: sesión en grupo"), "a mixed run cannot regain solo eligibility")
press("Detener")
assert(not detailsInclude("Top · No cuenta"))
assert(value("MONEDAS RECOGIDAS")==coin(2,"Silver"))
assert(value("BOTÍN SI LO VENDES")==coin(11,"Silver"), tostring(value("BOTÍN SI LO VENDES")) .. " | " .. table.concat(messages,"; "))
press("Detalles")
assert(detailsInclude("DESGLOSE GUARDADO"))
assert(detailsInclude("Paño de seda ×2"))
local leaders = addon.session.lootLeaders({
    c={itemID=3, quantity=2, totalCopper=30},
    z={itemID=4, quantity=1, totalCopper=25},
    b={itemID=2, quantity=3, totalCopper=30},
    a={itemID=1, quantity=2, totalCopper=100},
    invalid={itemID=5, quantity=0, totalCopper=100000},
    unknown={itemID=6, quantity=1, totalCopper=0},
})
assert(#leaders==3 and leaders[1].key=="a" and leaders[2].key=="b" and leaders[3].key=="c")
assert(#messages==1 and messages[1]:find("meta fijada",1,true), table.concat(messages,"\n"))
-- Multi-page live loot includes unpriced items and leaves the session running.
local originalInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(item)
    if tostring(item):find("99004",1,true) then return nil end
    return originalInfo(item)
end
press("Iniciar")
for i=1,4 do
    chat("CHAT_MSG_LOOT",10+i,("Botín: |Hitem:%d:0:0:0:0:0:0:0:0|h[Prueba %d]|hx%d"):format(99000+i,i,i))
end
advance(1)
press("Detalles")
assert(detailsInclude("BOTÍN · 1–3 DE 4") and not detailsInclude("Prueba 4"))
assert(button("Botín anterior").enabled == false)
local total = addon.session.live()
local rows = addon.session.liveLoot(total)
assert(#rows==4 and rows[4].item.totalCopper==0)
press("Botín siguiente")
assert(detailsInclude("BOTÍN · 4–4 DE 4") and detailsInclude("Prueba 4 ×4 · — · sin valorar"))
assert(button("Botín siguiente").enabled == false)
assert(addon.session.live()==total and addon.session.liveLoot(total)==rows)
press("Botín anterior")
assert(detailsInclude("BOTÍN · 1–3 DE 4"))
press("Ver unidades/h")
assert(detailsInclude("POR CANTIDAD · 1–3 DE 4"))
assert(detailsInclude("Prueba 4 ×4 · —") and not detailsInclude("Prueba 1"))
assert(detailsInclude("Unidades/h a partir de 1 min activo."))
advance(59); tick()
assert(detailsInclude("Prueba 4 ×4 · 240.0 u/h") and detailsInclude("Ritmo preliminar"))
press("Pausar")
advance(30); tick()
assert(detailsInclude("Prueba 4 ×4 · 240.0 u/h"))
press("Continuar")
press("Ver valor")
assert(detailsInclude("BOTÍN · 1–3 DE 4") and not detailsInclude("240.0 u/h"))
press("Detener")
press("Detalles")
press("Botín siguiente")
assert(detailsInclude("DESGLOSE GUARDADO") and detailsInclude("Prueba 4"))
press("Compactar")
assert(not detailsInclude("Prueba 4") and buttonHidden("Botín siguiente"))
-- Material-goal guidance in the compact HUD, without treating value as progress.
SlashCmdList.TUFARMEOFOREVER("meta objeto Paño de seda 10")
press("Iniciar")
chat("CHAT_MSG_LOOT", 30, "Botín: "..link.."x2")
advance(299); tick()
assert(detailsInclude("Faltan 8 u.") and not detailsInclude("~"))
advance(1); tick()
assert(not detailsInclude("~"), "five minutes without enough units is still too early")
chat("CHAT_MSG_LOOT", 31, "Botín: "..link)
advance(1); tick()
assert(detailsInclude("Faltan 7 u. · ~12 min activos"))
press("Pausar")
advance(300); tick()
assert(detailsInclude("Faltan 7 u.") and not detailsInclude("~"))
press("Continuar")
assert(detailsInclude("Faltan 7 u. · ~12 min activos"), "pause time must not change the estimate")
chat("CHAT_MSG_LOOT", 32, "Botín: "..link.."x8")
advance(1); tick()
assert(detailsInclude("Meta cumplida") and detailsInclude("Meta · 11 / 10"))
assert(addon.session.running(), "completion does not stop the session")
press("Detener")
assert(detailsInclude("Meta cumplida"), "HUD keeps the saved result")
press("Iniciar")
assert(detailsInclude("Faltan 10 u.") and not detailsInclude("Meta cumplida"))
SlashCmdList.TUFARMEOFOREVER("meta oro 1")
chat("CHAT_MSG_LOOT", 33, "Botín: "..link.."x20")
advance(1); tick()
assert(detailsInclude("Estimación en meta") and not detailsInclude("Meta cumplida"))
SlashCmdList.TUFARMEOFOREVER("meta borrar")
assert(not detailsInclude("Estimación en meta") and not detailsInclude("Faltan 10 u."))
io.write("OK: HUD separa monedas y botín desde el primer objeto; tasa al minuto y valores al pausar o guardar\n")
