local ns = ...
local flights, lookup = ns.Flights, ns.FlightTimes.Lookup
local now, airborne, perk, dead = 100, false, false, false
local x, y, world = 10, -10, 0
local hooks, empty, broken, apiDown, blocked = {}, false, false, false, {}
local db = { showFlights = true, flightSound = true }
local nodes = {
    [1] = { slotIndex = 8, nodeID = 7, name = "Menethil Harbor", state = 0 },
    [4] = { slotIndex = 1, nodeID = 6, name = "Ironforge, Dun Morogh", state = 1, position = {x=10, y=-10} },
    [6] = { slotIndex = 3, nodeID = 2, name = "Stormwind", state = 1, position = {x=1000, y=1000} },
    [7] = { slotIndex = 6, nodeID = 9, name = "Special", state = 1, useSpecialIcon = true },
    [8] = { slotIndex = 7, nodeID = 3207, name = "Retired", state = 1 },
    [9] = { slotIndex = 9, nodeID = 9000, name = "Unknown route", state = 1 },
    [12] = { slotIndex = 12, nodeID = 10000, name = "Map change", state = 1, isMapLayerTransition = true },
}
function GetTime() return now end
function GetServerTime() return 1700000000 + now end
function issecretvalue(v) return v == blocked end
function UnitOnTaxi(unit) assert(unit == "player") return airborne end
function UnitIsDeadOrGhost() return dead end
function UnitPosition() return x, y, 0, world end
function UnitFactionGroup() return "Alliance" end
function IsPlayerSpell(id) assert(id == 1225490) return perk end
function TakeTaxiNode() error("must never initiate travel") end
function TaxiRequestEarlyLanding() error("must never stop travel") end
function hooksecurefunc(name, callback)
    assert(not hooks[name])
    hooks[name] = callback
end
function GetTaxiMapID() return 13 end
C_TaxiMap = { GetAllTaxiNodes = function(map)
    assert(map == 13)
    if apiDown then error("closed") end
    if not empty then return nodes end
end }
C_Map = { GetWorldPosFromMapPos = function(map, position) assert(map == 13) return 0, position end }
function GetNumRoutes(slot) return slot == 3 and 2 or 1 end
function TaxiGetNodeSlot(slot, hop, from)
    if hop == 1 then return from and 8 or (slot == 3 and 1 or slot) end
    return from and (broken and 8 or 1) or slot
end
local function poll(seconds)
    now = now + (seconds or 0)
    flights.Poll(now)
    return flights.Board()
end
local function choose(slot)
    flights.MapOpened()
    flights.MapClosed()
    apiDown = true
    hooks.TakeTaxiNode(slot)
    apiDown = false
    assert(not flights.Board(), "a click alone must not start the board")
end
local function takeoff(slot)
    choose(slot)
    airborne = true
    return assert(poll())
end
local function land(seconds)
    airborne = false
    assert(not poll(seconds))
    assert(not db.activeFlight)
end

assert(lookup("Alliance", 1415, 7, 6) == 89)
assert(lookup("Alliance", 1415, 7, 2) == 261)
-- InFlight 12.1.005 direct legs are normal-speed seconds. Missing
-- directions still use their own path lengths, even at shared nodes.
assert(lookup("Alliance", 1415, 7, 14) == 110)
assert(lookup("Alliance", 1415, 5, 3276) == 132)
assert(lookup("Alliance", 1415, 3276, 5) == 131)
assert(lookup("Alliance", 1415, 3276, 8) == 173)
assert(lookup("Alliance", 1414, 52, 3242) == 81)
assert(lookup("Alliance", 1414, 3242, 52) == 75)
assert(lookup("Horde", 1415, 10, 13) == 74)
assert(lookup("Horde", 1415, 13, 10) == 74)
assert(lookup("Horde", 1415, 21, 3203) == 128)
assert(lookup("Horde", 1415, 56, 3203) == 170)
assert(lookup("Horde", 1415, 70, 3203) == 141)
assert(lookup("Horde", 1415, 3203, 17) == 328)
assert(lookup("Horde", 1415, 3203, 21) == 120)
assert(lookup("Horde", 1415, 3203, 56) == 154)
for _, faction in ipairs({"Alliance", "Horde"}) do
    assert(lookup(faction, 1414, 559, 3242) == 37)
    assert(lookup(faction, 1414, 3242, 559) == 1849/30)
end
assert(lookup("Horde", 1414, 53, 3242) == 4078/30)
assert(lookup("Alliance", 1415, 5, 8) == 416)
local viaKeep = {points = {{id=5}, {id=3276}, {id=8}}}
local duration, source = lookup("Alliance", 1415, 5, 8, viaKeep)
assert(duration == 132 + 173 and source == "InFlight route-leg estimate")
local viaKeepBack = {points = {{id=8}, {id=3276}, {id=5}}}
duration, source = lookup("Alliance", 1415, 8, 5, viaKeepBack)
assert(duration == 5531/30 + 131 and source == "Flight path estimate")
assert(not lookup("Alliance", 1415, 3203, 21))
assert(not lookup(nil, 1415, 7, 6))
flights.Init(db)
assert(not poll())
for _, slot in ipairs({6, 7, 8, 12, 90, blocked}) do
    choose(slot)
    airborne = true
    assert(not poll())
    land(1)
end
choose(1)
assert(not poll(6))
airborne = true
assert(not poll(), "a failed booking must expire")
land(2)

local row = takeoff(1)
assert(row.destination == "Ironforge" and not row.silent and row.state.unconfirmed)
assert(row.state.seconds == 89 and row.state.text == "Arrives in ~1:29")
db.showFlights = false
assert(not poll(5))
db.showFlights, db.flightSound = true, false
row = poll(1)
assert(row.silent and row.state.seconds == 83)
airborne = blocked
assert(poll(1) and not next(db.flightTimes))
db.flightSound, airborne = true, true
assert(not poll(1).silent)
land(76)
assert(db.flightTimes["Alliance:7:6"] == 84)
perk = true
row = takeoff(1)
assert(not row.state.unconfirmed and row.state.seconds == 70)
hooks.TaxiRequestEarlyLanding()
assert(flights.Board().state.seconds == 70, "direct flights have no earlier stop")
land(75)
assert(db.flightTimes["Alliance:7:6"] == 90)
perk = false

-- Verify the actual hops rather than just matching the two endpoints.
local path = { key = "7:2", duration = 274 }
PreflightDB = { maps = { [1415] = { origins = { [7] = {routes = { [2] = path }} } } } }
row = takeoff(3)
assert(row.state.unconfirmed and row.state.seconds == 299)
land(91) -- first stop, never reached Stormwind
assert(not db.flightTimes["Alliance:7:6:2"])
path.key, perk = "7:6:2", true
row = takeoff(3)
assert(not row.state.unconfirmed and row.state.seconds == 229)
hooks.TaxiRequestEarlyLanding()
assert(poll(2).state.phase == "flight" and not flights.Board().state.seconds)
flights.Init(db)
assert(poll(3).destination == "Next stop" and not flights.Board().state.seconds)
x, y = 1000, 1000
land(170)
assert(not db.flightTimes["Alliance:7:6:2"] and path.duration == 274)
perk, broken = false, true
assert(takeoff(3).state.seconds == 261)
land(261)
assert(not db.flightTimes["Alliance:7:6:2"])
broken, PreflightDB = false, nil

-- A UI reload can recover the countdown, never a partial measurement.
takeoff(3)
now = now + 41
flights.Init(db)
assert(poll().state.seconds == 258)
row = poll(258)
assert(row.state.phase == "landing" and not row.state.seconds)
land(3)
assert(not db.flightTimes["Alliance:7:6:2"])
row = takeoff(9)
assert(not row.state.seconds and row.state.text == "In flight")
land(70)
for _, cause in ipairs({"world", "death", "perk"}) do
    takeoff(3)
    if cause == "world" then world = 1 elseif cause == "death" then dead = true else perk = true end
    land(233)
    world, perk, dead = 0, false, false
    assert(not db.flightTimes["Alliance:7:6:2"])
end
empty = true
flights.MapOpened()
empty = false
flights.MapChanged()
apiDown = true
flights.MapChanged()
apiDown = false
hooks.TakeTaxiNode(3)
flights.MapClosed()
airborne = true
assert(poll().state.seconds == 299)
land(281)
assert(db.flightTimes["Alliance:7:6:2"] == 281)
path.duration = 300
PreflightDB = { maps = { [1415] = { origins = { [7] = {routes = { [2] = path }} } } } }
assert(takeoff(3).state.seconds == 281 and path.duration == 300)
flights.Suspend()
assert(not flights.Board() and poll(5).state.seconds == 276)
land(5)
assert(db.flightTimes["Alliance:7:6:2"] == 281)

-- A partial first map needs a retry. A delayed callback from a previous
-- visit must not change the route chosen from the next map.
local queue = {}
C_Timer = { After = function(_, fn) queue[#queue+1] = fn end }
local full = nodes
nodes = {full[1]}
flights.MapOpened()
flights.MapClosed()
flights.MapOpened()
nodes = full
assert(#queue == 2)
queue[1]()
queue[2]()
assert(#queue == 2)
flights.MapClosed()
apiDown = true
hooks.TakeTaxiNode(1)
airborne = true
assert(poll().state.seconds == 90)
airborne = nil -- older clients return nil on the ground
assert(not poll(94))
