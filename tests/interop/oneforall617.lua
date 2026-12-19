-- Use the installed OneForAll as an independent reference. Dock O'Clock
-- should give the same estimates with or without the global present.
local ns, _, root = ...
local function noop() end
local client, api = {}, {
    math = math, string = string, table = table, pairs = pairs, ipairs = ipairs,
    type = type, setmetatable = setmetatable, pcall = pcall,
    CreateFrame = function() return { RegisterEvent = noop, SetScript = noop } end,
}
api._G = api
for _, file in ipairs({ "Data/TransportTimes.lua", "MapLandmarks.lua" }) do
    assert(loadfile(root .. "/" .. file, "t", api))("OneForAll", client)
end
_G.OneForAll = client
local server
function GetServerTime() return server end
ns.Ledger.Open({}, "Harbor")

-- Look up each pier by its origin map and next destination, independently
-- of the internal route IDs and stop order used by the addon.
-- OneForAll 6.18 lists Zephras on its zone map instead of its continent.
local zephras = client.TRANSPORT_TIMES.at["2521:Dalaran, Alterac Mountains"] and 2521 or 2665
local landmarks = {
    ["boat-menethil-southshore:a"] = { 1437, "Southshore, Hillsbrad Foothills" },
    ["boat-southshore-auberdine:a"] = { 1424, "Auberdine, Darkshore" },
    ["boat-auberdine-menethil:a"] = { 1439, "Menethil Harbor, Wetlands" },
    ["boat-tanaris-powderfuse:a"] = { 1446, "Powderfuse Port, Riverglades" },
    ["boat-tanaris-powderfuse:b"] = { 2548, "Steamwheedle Port, Tanaris" },
    ["airship-zephras-dalaran:a"] = { zephras, "Dalaran, Alterac Mountains" },
    ["airship-zephras-dalaran:b"] = { 1416, "Valanaar, Zephras Isle" },
    ["airship-zephras-mulgore:a"] = { zephras, "Skywatcher Plateau, Mulgore" },
    ["airship-zephras-mulgore:b"] = { 1412, "Valanaar, Zephras Isle" },
    ["boat-stormwind-auberdine:a"] = { 1453, "Auberdine, Darkshore" },
    ["boat-stormwind-auberdine:b"] = { 1439, "Stormwind Harbor, Stormwind City" },
    ["boat-bootybay-ratchet:a"] = { 1434, "Ratchet, The Barrens" },
    ["boat-bootybay-ratchet:b"] = { 1413, "Booty Bay, Stranglethorn Vale" },
    ["zeppelin-orgrimmar-gromgol:a"] = { 1411, "Grom'gol, Stranglethorn Vale" },
    ["zeppelin-orgrimmar-gromgol:b"] = { 1434, "Orgrimmar" },
    ["boat-menethil-theramore:a"] = { 1437, "Theramore Isle, Dustwallow Marsh" },
    ["boat-menethil-theramore:b"] = { 1445, "Menethil Harbor, Wetlands" },
    ["boat-auberdine-ruttheran:a"] = { 1439, "Rut'theran Village, Teldrassil" },
    ["boat-auberdine-ruttheran:b"] = { 1438, "Auberdine, Darkshore" },
    ["zeppelin-undercity-gromgol:a"] = { 1420, "Grom'gol, Stranglethorn Vale" },
    ["zeppelin-undercity-gromgol:b"] = { 1434, "Undercity" },
    ["zeppelin-orgrimmar-undercity:a"] = { 1411, "Undercity" },
    ["zeppelin-orgrimmar-undercity:b"] = { 1420, "Orgrimmar" },
    ["boat-feathermoon:a"] = { 1444, "Forgotten Coast, Feralas" },
    ["boat-feathermoon:b"] = { 1444, "Feathermoon Stronghold, Feralas" },
}

local function expected(key, map, dest)
    -- The Horde Skycutter has a measured 378.5 s loop. OneForAll uses
    -- a different period and boarding interval. Never substitute it.
    if key == "airship-zephras-mulgore:a" or key == "airship-zephras-mulgore:b" then
        local origin = math.floor((server - 1) * 1000.0 / 2^32) * 2^32
        local phase = (server * 1000.0 - origin - 2653) % 378500
        local depart = key == "airship-zephras-mulgore:a" and 223390 or 60295
        local wait = (depart - phase) % 378500
        if wait == 0 then wait = 378500 end
        return math.ceil(math.max(0, wait - 60295) / 1000), math.ceil(wait / 1000)
    end
    local state, seconds = client.TransportTime(map, dest, server)
    if state == "dock" then return 0, math.ceil(seconds) end
    assert(state == "away", dest)
    local data = client.TRANSPORT_TIMES
    local ref = data.at[map .. ":" .. dest][1]
    local route = data.routes[ref[1]]
    local stop = route[ref[2]]
    local dwell = (stop[2] - stop[1]) % route.period
    return math.ceil(seconds), math.ceil(seconds + dwell)
end

local function check(now)
    server = now
    local rows, seen = ns.Departures.List(server), {}
    local arrivals = {}
    for _, trip in ipairs(ns.Departures.List(server, false, true)) do
        assert(not arrivals[trip.arrivalKey] and trip.unconfirmed and trip.source == "Server clock")
        arrivals[trip.arrivalKey] = trip
    end
    assert(#rows == 25, "Expected a built-in estimate at every stop")
    for _, row in ipairs(rows) do
        local key = row.key
        local landmark = assert(landmarks[key], key)
        assert(not seen[key], key)
        seen[key] = true
        local record = assert(ns.Standalone.Record(row.path))
        assert(record.source == "Server clock" and record.verified == false and not ns.Ledger.Get(row.path))
        assert(row.source == record.source and row.unconfirmed)
        local arrival, departure = expected(key, landmark[1], landmark[2])
        local a, d = ns.Standalone.Predict(key, record, server)
        assert(a == arrival and d == departure, key .. " at " .. server)
        assert(row.seconds == departure and row.boarding == (arrival == 0), key)
        local incoming = assert(arrivals[key])
        assert(incoming.destination == row.origin and incoming.seconds == arrival and incoming.arrived == (arrival == 0), key)
    end
end

-- Straddle the 32-bit millisecond wrap, then sample a full loop for every vessel.
local wrap = math.floor(419 * 2^32 / 1000)
for offset = -1, 2 do check(wrap + offset) end
for offset = 15, 510, 15 do check(wrap + offset) end

-- Repeat on a fresh login with no other addon. A ride aligned with the
-- reference before rollover should still agree weeks later.
_G.OneForAll = nil
ns.Ledger.Open({}, "Elsewhere")
for _, offset in ipairs({-1, 0, 1, 2, 86400, 30 * 86400}) do check(wrap + offset) end
local corrected = 0
for key, landmark in pairs(landmarks) do
    local info = ns.Standalone.Stop(key)
    local path = ns.Paths[info.path]
    local data = client.TRANSPORT_TIMES
    local ref = data.at[landmark[1] .. ":" .. landmark[2]][1]
    local schedule = data.routes[ref[1]]
    local pier = schedule[ref[2]]
    local estimate = assert(ns.ServerClock.Get(info.path))
    if info.path == "path-11457" then
        assert(path.period == 378500 and schedule.period == 346.75970 and not estimate.uncertainty)
    else
        corrected = corrected + 1
        assert(path.serverClock and estimate.uncertainty == schedule.q, key)
        assert(math.abs(path.period - schedule.period * 1000) < 0.001, key)
        assert(math.abs(info.stop.arrival - pier[1] * 1000) < 0.001, key)
        assert(math.abs(info.stop.departure - pier[2] * 1000) < 0.001, key)
        server = wrap - 86400
        assert(ns.Ledger.Observe(info.path, ns.Standalone.ClockOrigin(server)))
        local ride = ns.Standalone.Record(info.path)
        assert(ride.source == "local" and ride.periodMs == path.period)
        for _, offset in ipairs({-1, 0, 1, 2, 86400, 30 * 86400}) do
            server = wrap + offset
            local arrival, departure = expected(key, landmark[1], landmark[2])
            local a, d = ns.Standalone.Predict(key, ride, server)
            assert(a == arrival and d == departure, key .. " at " .. server)
        end
    end
end
assert(corrected == 23)
_G.OneForAll = client

-- The two platforms swap north and south. Check every second of an
-- entire tram loop on each side of the server counter rollover.
for offset = -144, 144 do
    server = wrap + offset
    local side, arrival, departure = ns.Standalone.NextTram(server)
    local function platform(map, dest, left, right)
        local state, seconds, uncertainty = client.TransportTime(map, dest, server)
        assert(uncertainty == 2)
        assert((arrival == 0) == (state == "dock"), dest .. " at " .. server)
        assert((arrival > 0 and arrival or departure) == math.ceil(seconds), dest .. " at " .. server)
        local stops = client.TRANSPORT_TIMES.at[map .. ":" .. dest]
        local track = side == "left" and left or right
        local data = client.TRANSPORT_TIMES.routes[track]
        local stop = data[stops[1][1] == track and stops[1][2] or stops[2][2]]
        local dwell = (stop[2] - stop[1]) % data.period
        assert(departure == math.ceil(seconds + (arrival > 0 and dwell or 0)))
    end
    platform(1455, "Stormwind City", "TRAM_S", "TRAM_N")
    platform(1453, "Ironforge", "TRAM_N", "TRAM_S")
end
