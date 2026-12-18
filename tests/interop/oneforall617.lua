-- Compare Dock O'Clock with the installed addon's own landmark clock.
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
-- of the internal route IDs and stop order used by the adapter.
local landmarks = {
    ["boat-menethil-southshore:a"] = { 1437, "Southshore, Hillsbrad Foothills" },
    ["boat-southshore-auberdine:a"] = { 1424, "Auberdine, Darkshore" },
    ["boat-auberdine-menethil:a"] = { 1439, "Menethil Harbor, Wetlands" },
    ["boat-tanaris-powderfuse:a"] = { 1446, "Powderfuse Port, Riverglades" },
    ["boat-tanaris-powderfuse:b"] = { 2548, "Steamwheedle Port, Tanaris" },
    ["airship-zephras-dalaran:a"] = { 2665, "Dalaran, Alterac Mountains" },
    ["airship-zephras-dalaran:b"] = { 1416, "Valanaar, Zephras Isle" },
    ["airship-zephras-mulgore:a"] = { 2665, "Skywatcher Plateau, Mulgore" },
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

local function expected(map, dest)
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
        assert(not arrivals[trip.arrivalKey] and trip.unconfirmed and trip.source == "OneForAll")
        arrivals[trip.arrivalKey] = trip
    end
    assert(#rows == 25, "Expected a OneForAll estimate at every stop")
    for _, row in ipairs(rows) do
        local key = row.key
        local landmark = assert(landmarks[key], key)
        assert(not seen[key], key)
        seen[key] = true
        local record = assert(ns.Standalone.Record(row.path))
        assert(record.source == "OneForAll" and record.verified == false and not ns.Ledger.Get(row.path))
        assert(row.source == record.source and row.unconfirmed)
        local arrival, departure = expected(landmark[1], landmark[2])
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
