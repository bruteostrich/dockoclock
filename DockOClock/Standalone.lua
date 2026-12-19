local _, ns = ...
local Standalone = {}
ns.Standalone = Standalone

-- Each stop boards for the next stop in travel order. This also handles
-- the three one-way services that share a single ship and observation.
local index = {}
for id, path in pairs(ns.Paths) do
    for i, stop in ipairs(path.stops) do
        local destination = path.stops[i % #path.stops + 1]
        index[stop.id .. ":" .. stop.side] = {
            path = id, stop = stop, kind = path.kind,
            destination = destination.name,
            destinationKey = destination.id .. ":" .. destination.side,
        }
    end
end

function Standalone.Stop(key)
    return index[key]
end

-- Skycutter attendants who announce an arrival. Brix is a board anchor only.
-- Require a monster event, the matching speaker, line and nearby dock.
-- No general chat, flavor lines or other Skycutters feed this clock.
local callers = {
    ["Arcanist Laurain"] = 256306,
    ["High Order Dockmaster"] = 275269,
    ["Windshapers Dockmaster"] = 275270,
}
function Standalone.Announcement(text, speaker)
    if issecretvalue and (issecretvalue(text) or issecretvalue(speaker)) then return end
    if type(text) ~= "string" or type(speaker) ~= "string" then return end
    local npc = callers[speaker]
    if not npc then return end
    local info = index[ns.Routes.ByCreature[npc]]
    local line = text:lower()
    if not line:find("skycutter", 1, true) or not line:find("just arrived", 1, true)
        or not line:find(info.destination:lower(), 1, true) then return end
    local yards = ns.Routes.AttendantDistance(ns.Routes.ByCreature[npc])
    if not yards or yards > ns.Routes.ENTER then return end
    local now = GetServerTime()
    local previous = ns.Ledger.Get(info.path)
    -- Ignore repeated announcements and preserve an immediately preceding ride.
    if previous and previous.source == "local" and now - previous.seenAt < 150 then return end
    if ns.Ledger.Observe(info.path, now * 1000.0 - info.stop.arrival) then
        ns.Sync.Publish(info.path)
    end
end

-- Durations are measured modulo the cycle so a call spanning phase zero
-- (Feathermoon) has the same behavior as any other boarding interval.
function Standalone.Countdown(path, pier, epochMs, server, learned)
    local period = learned or path.period
    local phase = (server * 1000.0 - epochMs) % period
    -- A fractional loop and a Unix timestamp can leave a sub-microsecond
    -- remainder at an exact door transition. Keep the timetable's 0.01 ms
    -- precision so the display doesn't show an extra second of boarding.
    if learned or path.serverClock then phase = math.floor(phase * 100 + 0.5) / 100 end
    local dwell = (pier.departure - pier.arrival) % period
    local since = (phase - pier.arrival) % period
    if since < dwell then
        return 0, math.ceil((dwell - since) / 1000)
    end
    local wait = period - since
    -- Subtracting a fractional period can reintroduce a tiny remainder
    -- even for an exact whole-second wait.
    if learned or path.serverClock then wait = math.floor(wait * 100 + 0.5) / 100 end
    return math.ceil(wait / 1000), math.ceil((wait + dwell) / 1000)
end

-- The server's 32-bit millisecond counter rolls over about every 49.7 days.
-- Re-evaluate the origin each sample, including while a board stays open.
Standalone.ClockOrigin = ns.Ledger.ClockOrigin

-- Deeprun Tram, Azeroth Tripview 1.16.3 (Cloverdev). Facing down the
-- tunnel, left is south at Ironforge and north at Stormwind. The cars
-- trade ends, so the same station-relative timetable works at both ends.
local tram = {
    period = 143333, source = "Deeprun timetable", verified = false, uncertainty = 2,
    left  = { arrival = 59067,  departure = 71167 },
    right = { arrival = 129800, departure = 0 },
}
-- The car stays on the same physical rail, but changes sides when seen
-- from the other station. Only that car's timetable changes after a ride.
local function platform(rail, station)
    if (rail == "north") == (station == "sw") then return tram.left end
    return tram.right
end

local rides, sampler = {}, nil
function Standalone.StopTram()
    if sampler then sampler:Cancel() end
    sampler = nil
    ns.Observer.ResetTram()
end

-- Keep tram observations separate from the ledger's shareable path IDs.
function Standalone.StartTram(realm, character)
    Standalone.StopTram()
    if not realm or realm == "" then realm = GetRealmName and GetRealmName() end
    if realm and realm ~= "" then
        local db = DockOClockSightings
        if type(db._tram) ~= "table" then db._tram = {} end
        if type(db._tram[realm]) ~= "table" then db._tram[realm] = {} end
        rides = db._tram[realm]
    else
        if type(character.tramRides) ~= "table" then character.tramRides = {} end
        rides = character.tramRides
    end
end

local function validShift(value)
    return type(value) == "number" and math.abs(value) <= tram.period / 2
end

local function learned(rail, server)
    local r = rides[rail]
    if type(r) == "table" and r.source == "tram ride" and r.verified == true
        and r.periodMs == tram.period and validShift(r.offsetMs)
        and type(r.seenAt) == "number" and r.seenAt > 0 and r.seenAt <= server
        and type(r.events) == "table" then return r end
end

local function sampleRide(now, server, x, y, map)
    local rail, station, event, stamp = ns.Observer.TramSample(now, server, x, y, map)
    if not rail then return end
    local expected = platform(rail, station)[event]
    local phase = math.floor(stamp * 1000.0 + 0.5) - Standalone.ClockOrigin(server)
    local shift = (phase - expected + tram.period / 2) % tram.period - tram.period / 2
    local old = learned(rail, server)
    -- A measured edge corrects the whole car. Retain individual arrival
    -- and departure refinements only while they agree on the same cycle.
    local events = {}
    if old then
        for key, value in pairs(old.events) do
            if validShift(value) and math.abs(value - shift) <= 2500 then events[key] = value end
        end
    end
    events[station .. event] = shift
    rides[rail] = { offsetMs = shift, seenAt = server, periodMs = tram.period, events = events,
        source = "tram ride", verified = true }
end

local function samplePlayer()
    sampleRide(GetTime(), GetServerTime(), ns.Routes.PlayerPosition())
end

local function observeTram(now, server, x, y, map)
    if map ~= 369 then return Standalone.StopTram() end
    if sampler then return end
    sampleRide(now, server, x, y, map)
    -- A car crosses a full platform in about a second. Sample only player
    -- movement at 5 Hz in the tunnel, leaving board and network polls alone.
    if C_Timer and C_Timer.NewTicker then sampler = C_Timer.NewTicker(0.2, samplePlayer) end
end

function Standalone.TramStatus(reset)
    if reset then
        Standalone.StopTram()
        rides.north, rides.south = nil, nil
        return "Cleared both tram ride timings. Using the built-in timetable."
    end
    local server = GetServerTime()
    local function describe(rail)
        local r = learned(rail, server)
        if not r then return rail .. " estimated" end
        return string.format("%s ride %+.2fs (%ds ago)", rail, r.offsetMs / 1000, server - r.seenAt)
    end
    local x, _, map = ns.Routes.PlayerPosition()
    local status = not x and "position unavailable" or map == 369 and "watching for a ride" or "outside the tram"
    return "Deeprun Tram · " .. describe("north") .. " · " .. describe("south") .. " · " .. status
end

local function tramTimes(rail, station, server, origin)
    local base = platform(rail, station)
    local r = learned(rail, server)
    if not r then return Standalone.Countdown(tram, base, origin, server) end
    local function adjusted(event)
        local value = r.events[station .. event]
        if not validShift(value) or math.abs(value - r.offsetMs) > 2500 then value = r.offsetMs end
        return base[event] + value
    end
    local stop = { arrival = adjusted("arrival"), departure = adjusted("departure") }
    local a, d = Standalone.Countdown(tram, stop, origin, server)
    return a, d, r
end

function Standalone.NextTram(server, station)
    station = station or "sw"
    local origin = Standalone.ClockOrigin(server)
    local la, ld, left = tramTimes(station == "sw" and "north" or "south", station, server, origin)
    local ra, rd, right = tramTimes(station == "sw" and "south" or "north", station, server, origin)
    -- Keep the lit track through boarding, then immediately switch sides.
    if ld < rd then return "left", la, ld, left end
    return "right", ra, rd, right
end

-- The Ironforge plate and screen share one stop, clock and sound owner.
-- The two inside boards remain independent of the city screen triggers.
function Standalone.AddTramBoards(nearby, now, server)
    local x, y, map = ns.Routes.PlayerPosition()
    observeTram(now, server, x, y, map)
    local lomac, platforms, screen = ns.Routes.TramArea(x, y, map)
    if not lomac and not platforms and not screen then return end
    local function add(key, destination, inside)
        local id, side = key:match("^(.+):([ab])$")
        local track, arrival, departure, ride = Standalone.NextTram(server, side == "a" and "sw" or "if")
        local age = ride and server - ride.seenAt
        local state = ns.Timing.Evaluate(nil, now, key, arrival, departure, true, nil, id, age, not ride)
        -- North is the first rail from both portals. Facing down the
        -- tunnel it is on the right in Ironforge and left in Stormwind.
        if not inside then
            local nearTrack = side == "a" and "left" or "right"
            state.tramTitle = track == nearTrack and "TRAM NEAR" or "TRAM FAR"
        end
        nearby[key] = {
            id = id, side = side, destination = destination, faction = "Alliance",
            screenOnly = not inside and not lomac, dockOnly = key ~= screen,
            tramInside = inside, tramSide = inside and track, record = ride or tram,
            state = state,
        }
    end
    if screen == ns.Routes.StormwindTram then add(screen, "Ironforge", false) end
    if lomac or screen == ns.Routes.IronforgeTram then add(ns.Routes.IronforgeTram, "Stormwind", false) end
    if platforms then
        add(ns.Routes.ByCreature[12997], "Stormwind", true)
        add(ns.Routes.ByCreature[13018], "Ironforge", true)
    end
end

-- Only display consumers can fall back to the independent clocks.
-- Gossip and observation always use the normal Voyager-compatible ledger.
function Standalone.Record(id)
    -- Nauticus uses a 347 s Horde Skycutter with a 30 s island stop.
    -- Keep the measured circuit at both docks, including for estimates.
    return ns.Ledger.Get(id) or (id ~= "path-11457" and ns.Nauticus and ns.Nauticus.Get(id))
        or (ns.ServerClock and ns.ServerClock.Get(id))
end

function Standalone.Predict(key, record, server)
    if record.source == "Nauticus" then
        local route = ns.NauticRoutes[record.transit]
        return Standalone.Countdown(route, route.stops[key], record.epochMs, server)
    end
    local info = index[key]
    local path, epoch = ns.Paths[info.path], record.epochMs
    if record.source == "Server clock" then
        local origin = Standalone.ClockOrigin(server) + (path.clockOffset or 0)
        return Standalone.Countdown(path, info.stop, origin, server)
    end
    local period = record.calibration and record.calibration.period
    if period then
        -- Recover the start of the observed circuit on the original clock.
        -- Applying a new modulus to a Unix-time offset would move the dock.
        local stamp = record.seenAt * 1000.0
        epoch = stamp - (stamp - epoch) % path.period
    end
    if record.seenAt then
        -- Carry the rider's measured offset across the 32-bit clock wrap.
        -- Keep the original epoch in the ledger for VYF1 conversion.
        epoch = epoch + (Standalone.ClockOrigin(server) - Standalone.ClockOrigin(record.seenAt))
    end
    return Standalone.Countdown(path, info.stop, epoch, server, period)
end

-- A calculated timetable has no observation age.
function Standalone.Apply(row, key, prior, now, server, record)
    local info = index[key]
    local arrival, departure = Standalone.Predict(key, record, server)
    -- Changing the calibration is not evidence of a departure.
    local history = prior and prior.record == record and prior.state or nil
    row.record = record
    row.state = ns.Timing.Evaluate(history, now, key, arrival, departure, true, nil,
        info.path, record.seenAt and server - record.seenAt, not record.verified)
end

-- The same captain stays aboard through every leg, including map changes.
-- A zero arrival marks the current port. At sea the earliest arrival is
-- the destination itself, not the next departure listed for that port.
function Standalone.CaptainRow(id, now, server)
    local path = ns.Paths[id]
    local record = Standalone.Record(id)
    local row = { captain = true, faction = path.faction, record = record, destination = "Next stop" }
    local first, arrival, departure
    if record then
        for i, pier in ipairs(path.stops) do
            local key = pier.id .. ":" .. pier.side
            local a, d = Standalone.Predict(key, record, server)
            if not arrival or a < arrival then
                first, arrival, departure = i, a, d
                if a == 0 then break end
            end
        end
    end
    if not first then
        row.state = ns.Timing.Evaluate(nil, now, id)
        return row
    end
    local docked = arrival == 0
    local origin = path.stops[docked and first or (first - 2) % #path.stops + 1]
    row.id, row.side = origin.id, origin.side
    row.destination = index[origin.id .. ":" .. origin.side].destination
    if docked then row.dockKey = origin.id .. ":" .. origin.side end
    local age = record.seenAt and server - record.seenAt
    row.state = ns.Timing.Evaluate(nil, now, id, arrival, departure, true, nil, id, age, not record.verified)
    if docked and row.state.seconds and record.verified then
        row.state.text = "Leaves in " .. ns.Timing.Format(departure)
    end
    return row
end

function Standalone.Read(previous, now)
    local x, y, map = ns.Routes.PlayerPosition()
    local server = GetServerTime()
    -- Sharing needs the last position to repeat a ride at the next pier.
    ns.Sync.Tick(x, y, map)
    local path, epoch, riding = ns.Observer.Sample(now, server, x, y, map)
    if path and ns.Ledger.Observe(path, epoch) then ns.Sync.Publish(path) end
    if not x or riding then return {} end

    local active = ns.Routes.Nearby(index, nil, previous, x, y, map)
    for key, row in pairs(active) do
        local info = index[key]
        local record = Standalone.Record(info.path)
        if not record or not record.verified or server - record.seenAt >= ns.Ledger.FRESH then
            ns.Sync.Request(info.path)
        end
        if record then
            Standalone.Apply(row, key, previous[key], now, server, record)
        else
            row.state = ns.Timing.Evaluate(nil, now, key)
        end
    end
    return active
end
