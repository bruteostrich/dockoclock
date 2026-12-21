local ns = ...
local observer = assert(ns.Observer)
local base, departure = 1797350400, 4.86
local hidden, speed, taxi = {}
function issecretvalue(value) return value == hidden end
function GetUnitSpeed() return speed end
function IsPlayerMoving() return speed > 0 end
function UnitOnTaxi() return taxi end

-- Sample a stationary passenger on an offset carriage. Both stops fall
-- between polls. Only the server clock is truncated to whole seconds.
local function ride(track, origin, step, change)
    observer.ResetTram()
    local north, fromIF = track == "north", origin == "if"
    local destination = fromIF and "sw" or "if"
    local duration = north == fromIF and 59.067 or 58.633
    local rail = north and 4.5 or -45.4
    local carriage = north and 19 or -14
    local events = 0
    for i = 0, math.floor((change and 20 or 72) / step) do
        local t = i * step + 0.19
        local elapsed = t - departure
        local distance = 2483 * math.max(0, math.min(1, elapsed / duration))
        local p = {
            x = rail + 1.5,
            y = (fromIF and 9 + distance or 2492 - distance) + carriage,
            map = 369,
        }
        speed, taxi = 0, false
        if change then change(p, elapsed) end
        if not p.skip then
            local line, station, event, stamp = observer.TramSample(
                100 + t, base + math.floor(t), p.x, p.y, p.map)
            if line then
                events = events + 1
                assert(not change, "invalid tram sample produced a " .. tostring(event))
                assert(line == track and events <= 2, "wrong or duplicate tram observation")
                local leaving = events == 1
                assert(station == (leaving and origin or destination))
                assert(event == (leaving and "departure" or "arrival"))
                local expected = base + departure + (leaving and 0 or duration)
                assert(math.abs(stamp - expected) <= 0.6, event .. " timestamp error: " .. (stamp - expected))
            end
        end
    end
    assert(events == (change and 0 or 2), track .. " from " .. origin .. " at " .. step .. "s")
end

for _, step in ipairs({0.2, 1}) do
    for _, track in ipairs({"north", "south"}) do
        ride(track, "if", step)
        ride(track, "sw", step)
    end
end

-- A start edge must be observable. Do not infer one from a teleport,
-- obscured coordinates, or a passenger moving under their own power.
local function reject(change)
    ride("north", "if", 0.2, change)
end
reject(function(p) p.map = 0 end)
reject(function(p) p.x = hidden end)
reject(function(p) p.y = nil end)
reject(function(p, t) if math.abs(t) < 2 then p.y = hidden end end)
reject(function(p, t) p.skip = math.abs(t) < 2 end)
reject(function(p, t) p.x, p.y = p.x + 42 * math.max(t, 0), 9 end)
reject(function(p, t) p.y = 9 - 42 * math.max(t, 0) end)
reject(function(p, t) p.y = 9 + 7 * math.max(t, 0) end)
reject(function(p, t) p.x, p.y = 4.5 - math.min(49.9, 7 * math.max(t, 0)), 9 end)
reject(function(p) p.x = -20.45 end)
reject(function() speed = 7 end)
reject(function() taxi = true end)

-- The live sampler runs in the instance even when neither board has a
-- visible plate. Use the south car, departing Ironforge about 2s late.
local standalone = ns.Standalone
local monty, nipsy = ns.Routes.ByCreature[12997], ns.Routes.ByCreature[13018]
local function screenAt(y)
    local lomac, platforms, screen = ns.Routes.TramArea(-20, y, 369)
    assert(not lomac and platforms)
    return screen
end
for _, offset in ipairs({-80, 0, 80}) do
    assert(screenAt(9 + offset) == monty and screenAt(2492 + offset) == nipsy)
end
assert(not screenAt(90) and not screenAt(2411))
assert(not screenAt(nil) and not screenAt(hidden))

local start, t, map, ticker = 1797401244, 0, 369
local function server() return start + math.floor(t) end
GetServerTime = server
function GetTime() return 50 + t end
function UnitPosition()
    local distance = 2483 * math.max(0, math.min(1, (t - 4.05) / 58.633))
    return -44, 15 + distance, 0, map
end
C_Timer = {}
function C_Timer.NewTicker(delay, callback)
    assert(not ticker and delay == 0.2)
    ticker = { tick = callback }
    function ticker:Cancel() assert(self == ticker); ticker = nil end
    return ticker
end
speed, taxi = 0, false
DockOClockSightings = {}
local character = {}
standalone.StartTram("Harbor", character)
local function poll()
    local rows = {}
    standalone.AddTramBoards(rows, GetTime(), server())
    return rows
end
local origin = poll()
assert(not origin[monty].dockOnly and origin[nipsy].dockOnly)
for i = 1, 330 do
    t = i / 5
    ticker.tick()
    if i % 5 == 0 then
        local current = poll()
        if t > 7 and t < 60 then
            assert(current[monty].dockOnly and current[nipsy].dockOnly, "platform clock in the tunnel")
        end
    end
end
local saved = assert(DockOClockSightings._tram.Harbor.south)
assert(math.abs(saved.events.ifdeparture - 2050) <= 200)
assert(math.abs(saved.events.swarrival - 2050) <= 200)
assert(not DockOClockSightings._tram.Harbor.north)
-- The same car is on the left at Ironforge and right at Stormwind.
local rows = poll()
local sw = rows[nipsy]
assert(rows[monty].dockOnly and not sw.dockOnly and sw.state.tramTitle == "TRAM FAR")
assert(sw.tramSide == "right" and sw.record == saved and not sw.state.unconfirmed)
assert(sw.state.phase == "boarding" and sw.state.seconds >= 10 and sw.state.seconds <= 11)
map = 0
poll()
assert(not ticker)
t = 145
local side, _, _, record = standalone.NextTram(server(), "if")
assert(side == "left" and record == saved)
assert(not select(4, standalone.NextTram(server(), "sw")))
local position = UnitPosition
function UnitPosition() return -4835.42, -1294.31, 0, 0 end
local entrance = assert(poll()[ns.Routes.ByCreature[4081]])
assert(not entrance.dockOnly and not entrance.screenOnly and entrance.record == saved)
assert(entrance.state.tramTitle == "TRAM FAR" and not entrance.state.unconfirmed)
UnitPosition = position
standalone.StartTram("Elsewhere", character)
assert(not select(4, standalone.NextTram(server(), "if")))
standalone.StartTram("Harbor", character)
assert(select(4, standalone.NextTram(server(), "if")) == saved)
saved.offsetMs = 0/0
assert(not select(4, standalone.NextTram(server(), "if")))
saved.offsetMs, saved.seenAt = 2000, server() + 60
assert(not select(4, standalone.NextTram(server(), "if")))
standalone.StartTram("", character)
assert(character.tramRides and character.tramRides ~= DockOClockSightings._tram.Harbor)
map = 369
poll()
assert(ticker)
standalone.StopTram()
assert(not ticker)
