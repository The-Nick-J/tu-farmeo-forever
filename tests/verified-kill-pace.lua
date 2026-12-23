local addon, history = {}, {}
local now, grouped, x, combat = 0, false, .5, {}
local player, frame = "Player-1-ABCD"
local combatEvent = "COMBAT_LOG_EVENT_UNFILTERED"
function GetTime() return now end
function GetServerTime() return 200000 + now end
function UnitGUID() return player end
function IsInGroup() return grouped end
function GetMoney() return 0 end
function CombatLogGetCurrentEventInfo() return unpack(combat, 1, 8) end
function CreateFrame()
    frame = {events = {}, scripts = {}}
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    return frame
end
C_Map = {
    GetBestMapForUnit = function() return 7 end,
    GetPlayerMapPosition = function() return {GetXY = function() return x, .5 end} end,
}
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "%s", "%sx%d"
assert(loadfile("Market.lua"))("test", addon)
assert(loadfile("Session.lua"))("test", addon)
assert(loadfile("Navigation.lua"))("test", addon)
local session, nav = addon.session, addon.navigation
local settings = {}
session.init(history, function(_, fn) return fn end, nil, settings)
session.start("disabled", {character=player, level=42, class="HUNTER", scopeMap=7,
    combatScope=true, areaIndex=1, sectorOutline={{.1,.1},{.9,.1},{.9,.9}}, paceNPC=92})
assert(not frame.events[combatEvent], "combat diagnostics must be opt-in")
session.stop()
settings.combatDiagnostic = true
local contour = {{.1,.1},{.9,.1},{.9,.9},{.1,.9}}
local function start(spot)
    session.start(spot, {character=player, level=42, class="HUNTER", scopeMap=7,
        combatScope=true, areaIndex=1, sectorOutline=contour, paceNPC=92})
end
local function event(kind, source, npc, id)
    combat = {now, kind, false, source, nil, nil, nil, ("Creature-0-1-2-3-%d-%08X"):format(npc, id)}
    if frame.events[combatEvent] then frame.scripts.OnEvent(frame, combatEvent) end
end
local function run(spot, duration, n, pause)
    start(spot)
    event("UNIT_DIED", player, 92, 77)
    event("PARTY_KILL", "Pet-0-1-2-3-1-AB", 92, 77)
    event("PARTY_KILL", "Creature-0-1-2-3-333-AB", 92, 78) -- guardian source
    event("PARTY_KILL", "Player-1-DCBA", 92, 80) -- shared target, different credited source
    event("PARTY_KILL", player, 93, 79) -- support a verified zero for NPC 92
    for i=1,n do event("PARTY_KILL", player, 92, i) end
    if n > 0 then event("PARTY_KILL", player, 92, n) end
    if pause then
        assert(session.setManualPause(true))
        event("PARTY_KILL", player, 92, 99)
        now = now + pause
        assert(session.setManualPause(false))
    end
    now = now + duration
    local entry = assert(session.stop())
    assert(not frame.events[combatEvent] and entry.recordedKills == n)
    assert(entry.seconds == duration and session.recap(entry).wallSeconds == duration + (pause or 0))
    return entry
end
local function pace(id, area, character)
    return session.recordedKillPace(history, id, character or player, 42, "HUNTER", area or 1, 92)
end
run("aggregate", 300, 10)
run("aggregate", 600, 10)
local aggregate, totalKills, totalSeconds = pace("aggregate")
assert(aggregate == 80 and totalKills == 20 and totalSeconds == 900,
    "aggregate is 3600 * (10+10)/(300+600), not the mean of rates")
local a = run("fast", 300, 10, 300)
assert(pace("fast") == nil)
run("fast", 600, 20)
history.fast[#history.fast + 1] = a
local rate, kills, seconds, runs, wall = pace("fast")
assert(rate == 120 and kills == 30 and seconds == 900 and runs == 2 and wall == 90)
run("slow", 450, 0)
run("slow", 450, 10)
assert(pace("slow") == 40 and not pace("slow", 2) and not pace("slow", 1, "other"))
start("silent")
now = now + 450
assert(session.stop().recordedKills == nil)
run("silent", 450, 5)
run("silent", 450, 5)
assert(not pace("silent"))
start("outside")
x = .95
event("PARTY_KILL", player, 92, 1)
assert(not session.stop().sectorVerified)
x = .5
grouped = true
start("group")
event("PARTY_KILL", player, 92, 1)
assert(session.stop().recordedKills == nil)
grouped = false
local combatAPI = CombatLogGetCurrentEventInfo
CombatLogGetCurrentEventInfo = nil
start("unsupported")
assert(not frame.events[combatEvent] and session.stop().recordedKills == nil)
CombatLogGetCurrentEventInfo = combatAPI
start("filtered")
event("PARTY_KILL", player, 92, 1)
event("PARTY_KILL", nil, 92, 2)
assert(session.stop().recordedKills == nil, "unreadable attribution invalidates the capture")
assert(not session.paceNPC({npcs={92,93}}) and not session.paceNPC({npcs={92},classic=true}))
assert(not session.paceNPC({npcs={92},skinning=true}))

local spots, levels = {}, {}
for _, id in ipairs({"slow","fast","reference"}) do
    spots[#spots+1] = {id=id}
    levels[id] = {min=40,max=40,areas={{min=40,max=40}}}
end
local stale = false
local model = {npcs={92},sample=100}
local function estimate(spot, area)
    if not area then return {model={areas={model}}} end
    local expired = spot.id == "fast" and stale
    return {model=model, perKill={copper=0,vendor=spot.id == "reference" and 9 or .05,auction=0},
        missing=0,vendorFallback=expired and 1 or 0,items={{quote={status=expired and "stale" or "current"}}}}
end
local function rank()
    return nav.rank(spots, levels, 42, nil, "HUNTER", estimate, history, player, nil, false)
end
local rows = rank()
assert(rows[1].spot.id == "reference" and rows[1].perKill == 9)
assert(rows[2].spot.id == "slow" and rows[3].spot.id == "fast")
for _, row in ipairs(rows) do assert(row.total == nil) end
stale = true
rows = rank()
assert(rows[3].spot.id == "fast" and rows[3].stalePrices and rows[3].total == nil)
local net = addon.market.netAuctionCopper
assert(net(1) == 0 and net(20) == 19 and net(21) == 19)
assert(net(101)*2 == 190 and net(202) == 191)
print("Verified kill pace passed")
