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
function Standalone.Countdown(path, pier, epochMs, server)
    local period = path.period
    local phase = (server * 1000.0 - epochMs) % period
    local dwell = (pier.departure - pier.arrival) % period
    local since = (phase - pier.arrival) % period
    if since < dwell then
        return 0, math.ceil((dwell - since) / 1000)
    end
    local wait = period - since
    return math.ceil(wait / 1000), math.ceil((wait + dwell) / 1000)
end

-- Only display consumers can fall back to the independent clocks.
-- Gossip and observation always use the normal Voyager-compatible ledger.
function Standalone.Record(path)
    return ns.Ledger.Get(path) or (ns.Nauticus and ns.Nauticus.Get(path))
        or (ns.OneForAll and ns.OneForAll.Get(path))
end

function Standalone.Predict(key, record, server)
    if record.source == "Nauticus" then
        local route = ns.NauticRoutes[record.transit]
        return Standalone.Countdown(route, route.stops[key], record.epochMs, server)
    elseif record.source == "OneForAll" then
        return ns.OneForAll.Predict(key, record, server)
    end
    local info = index[key]
    return Standalone.Countdown(ns.Paths[info.path], info.stop, record.epochMs, server)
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
