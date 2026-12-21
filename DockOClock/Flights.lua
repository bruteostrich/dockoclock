-- Flight master rides are local to this character. They never enter the
-- boat ledger, station timetable, or timing exchange.
local _, ns = ...
local Flights = {}
ns.Flights = Flights
local db, hooked, open, closedAt, offers, flight
local MAX_TIME = 7200
local retired = { [3206] = true, [3207] = true, [3208] = true }
local continents = { [0] = 1415, [1] = 1414 }

local function readable(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return readable(a), readable(b) end
    return nil
end

local function id(value)
    if readable(value) and type(value) == "number" and value > 0 and value % 1 == 0 then return value end
end

local function duration(value)
    if type(value) == "number" and value > 0 and value <= MAX_TIME then return value end
end

local function speed()
    return call(IsPlayerSpell, 1225490) and 1.2 or 1 -- Frequent Flier
end

-- Read the itinerary while the route API is still live. A different set
-- of learned connections can change the path between the same two towns.
local function itinerary(nodes, origin, slot)
    local count = id(call(GetNumRoutes, slot))
    if not count or count > 100 then return end
    local points, ids, previous = { origin }, { origin.id }, origin
    for hop = 1, count do
        local from = nodes[call(TaxiGetNodeSlot, slot, hop, true)]
        local to = nodes[call(TaxiGetNodeSlot, slot, hop, false)]
        if from ~= previous or not to or to == from then return end
        points[hop+1], ids[hop+1], previous = to, to.id, to
    end
    if previous == nodes[slot] then return { points = points, key = table.concat(ids, ":") } end
end

local function snapshot()
    local map = id(call(GetTaxiMapID))
    if not map or not C_TaxiMap then return end
    local raw = call(C_TaxiMap.GetAllTaxiNodes, map)
    if type(raw) ~= "table" then return end
    local nodes, origin = {}, nil
    for _, node in pairs(raw) do
        if type(node) == "table" then
            local slot, number = id(node.slotIndex), id(node.nodeID)
            local cost = readable(node.specialIconCostString)
            if slot and number and not retired[number] and not readable(node.isMapLayerTransition)
                and not readable(node.useSpecialIcon) and (not cost or cost == "") then
                local kind = call(TaxiNodeGetType, slot) or readable(node.state)
                local name = call(TaxiNodeName, slot) or readable(node.name)
                if nodes[slot] then return end
                nodes[slot] = { id = number, name = name, pos = readable(node.position),
                    reachable = kind == "REACHABLE" or kind == 1 }
                if kind == "CURRENT" or kind == 0 then
                    if origin then return end
                    origin = nodes[slot]
                end
            end
        end
    end
    if not origin then return end
    local routes = {}
    for slot, node in pairs(nodes) do
        if node.reachable then routes[slot] = itinerary(nodes, origin, slot) end
    end
    return { map = map, origin = origin.id, nodes = nodes, routes = routes }
end

function Flights.MapChanged()
    if open then offers = call(snapshot) or offers end
end

function Flights.MapOpened()
    -- The taxi frame may finish populating a few frames after the event.
    -- Scope retries to this conversation with the flight master.
    local session, attempts = {}, 0
    open, closedAt, offers = session, nil, nil
    local function capture()
        if open ~= session then return end
        Flights.MapChanged()
        attempts = attempts + 1
        if (attempts == 1 or not offers or not next(offers.routes)) and attempts < 10
            and C_Timer and C_Timer.After then C_Timer.After(0.1, capture) end
    end
    capture()
end

function Flights.MapClosed()
    -- TakeTaxiNode can close the map synchronously before our post-hook.
    open, closedAt = false, GetTime()
end

local function landing(map, position)
    if not position or not C_Map then return end
    local instance, vector = call(C_Map.GetWorldPosFromMapPos, map, position)
    if not vector or type(instance) ~= "number" then return end
    local x, y = call(vector.GetXY, vector)
    x, y = x or readable(vector.x), y or readable(vector.y)
    if type(x) == "number" and type(y) == "number" then return { map = instance, x = x, y = y } end
end

-- Preflight Forever saves normal-speed durations under the continent.
-- Read an exact path match only. Never write to the other addon's tables.
local function preflightTime(map, origin, destination, key)
    local maps = PreflightDB and PreflightDB.maps
    local origins = maps and maps[map] and maps[map].origins
    local routes = origins and origins[origin] and origins[origin].routes
    local row = routes and routes[destination]
    if row and row.key == key then return duration(row.duration) end
end

local function selected(slot)
    if not id(slot) or (flight and flight.start) then return end
    local now = GetTime()
    local current = offers
    if not open and (not closedAt or now - closedAt > 0.5) then current = nil end
    current = current or call(snapshot)
    if not current then return end
    local node, route = current.nodes[slot], current.routes[slot]
    if not node or not node.reachable or type(node.name) ~= "string" then return end
    local name = node.name:match("^%s*([^,]+)")
    if not name then return end
    local map, origin, faction = current.map, current.origin, ns.Routes.PlayerFaction()
    local target = call(landing, map, node.pos)
    local key, measured
    if route and faction then
        key = faction .. ":" .. route.key
        measured = duration(db.flightTimes[key])
            or call(preflightTime, target and continents[target.map] or map, origin, node.id, route.key)
    end
    local normal = measured or (ns.FlightTimes and ns.FlightTimes.Lookup(faction, map, origin, node.id, route))
    local factor = speed()
    flight = { requested = now, name = name, target = target, key = key, factor = factor,
        direct = route and #route.points == 2, duration = normal and normal / factor, estimate = not measured }
    offers = nil
end

local function learn(seconds)
    local target = flight.target
    if not target or not flight.key or not duration(seconds) or seconds < 1
        or speed() ~= flight.factor or call(UnitIsDeadOrGhost, "player") then return end
    local x, y, map = ns.Routes.PlayerPosition()
    if map ~= target.map or (x-target.x)^2 + (y-target.y)^2 > 175^2 then return end
    local normal = duration(seconds * flight.factor)
    if normal then db.flightTimes[flight.key] = normal end
end

function Flights.Init(settings)
    db, flight, offers, closedAt, open = settings, nil, nil, nil, false
    if type(db.flightTimes) ~= "table" then db.flightTimes = {} end
    if not hooked and hooksecurefunc and TakeTaxiNode then
        hooked = pcall(hooksecurefunc, "TakeTaxiNode", function(slot) pcall(selected, slot) end)
        if hooked and TaxiRequestEarlyLanding then
            pcall(hooksecurefunc, "TaxiRequestEarlyLanding", function()
                -- A direct flight has no earlier stop. On a longer trip the
                -- original destination and countdown no longer apply.
                if flight and not flight.direct then
                    flight.key, flight.duration, flight.name = nil, nil, "Next stop"
                    if db.activeFlight then
                        db.activeFlight.name, db.activeFlight.duration = flight.name, nil
                    end
                end
            end)
        end
    end
end

function Flights.Suspend()
    -- The next in-world poll can resume the saved display only.
    open, offers, flight = false, nil, nil
end

function Flights.Poll(now)
    if closedAt and now - closedAt > 0.5 then offers, closedAt = nil, nil end
    if not flight and not db.activeFlight then return end
    local ok, airborne = pcall(UnitOnTaxi, "player")
    if not ok or (issecretvalue and issecretvalue(airborne)) then return end
    if not flight then
        -- Resume the display after a UI reload, without learning from an
        -- interrupted observation or reusing a previous ride on the ground.
        local saved = db.activeFlight
        db.activeFlight = nil
        if not airborne or type(saved) ~= "table" or type(saved.name) ~= "string"
            or type(saved.at) ~= "number" then return end
        local age = GetServerTime() - saved.at
        if age < 0 or age > (duration(saved.duration) or MAX_TIME) + 90 then return end
        flight = { name = saved.name, start = now-age, duration = duration(saved.duration),
            direct = saved.direct, estimate = saved.estimate == true }
        db.activeFlight = saved
    end
    if not flight.start then
        if now - flight.requested > 5 then flight = nil return end
        if not airborne then return end
        flight.start = now
        db.activeFlight = { name = flight.name, at = GetServerTime(),
            direct = flight.direct, duration = flight.duration, estimate = flight.estimate }
    elseif not airborne or now - flight.start > MAX_TIME then
        if not airborne then learn(now - flight.start) end
        flight, db.activeFlight = nil, nil
    end
end

function Flights.Board()
    if not db.showFlights or not flight or not flight.start then return end
    local state = { phase = "flight", text = "In flight" }
    if flight.duration then
        local left = math.ceil(flight.duration - (GetTime() - flight.start))
        if left > 0 then
            state.seconds, state.unconfirmed = left, flight.estimate
            state.text = "Arrives in " .. (flight.estimate and "~" or "") .. ns.Timing.Format(left)
        else
            state.phase, state.text = "landing", "Arriving"
        end
    end
    return { destination = flight.name, state = state, silent = not db.flightSound }
end
