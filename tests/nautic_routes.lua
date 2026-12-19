local ns = ...
local routes = ns.NauticRoutes
assert(not routes[9] and not routes[10], "trams have no matching Dock O'Clock stop")

-- Every stop must belong to exactly one Nauticus transit, including
-- the three one-way services that make up a single trip around the coast.
local paths, stops = {}, {}
local pathCount, stopCount = 0, 0
for id, route in pairs(routes) do
    assert(ns.Paths[route.path] and not paths[route.path], "bad path for transit " .. id)
    paths[route.path] = true
    pathCount = pathCount + 1
    for key, stop in pairs(route.stops) do
        assert(not stops[key] and ns.Standalone.Stop(key).path == route.path, key)
        assert(0 <= stop.arrival and stop.arrival < stop.departure and stop.departure < route.period, key)
        stops[key] = true
        stopCount = stopCount + 1
    end
end
for id, path in pairs(ns.Paths) do
    assert(paths[id], id)
    for _, pier in ipairs(path.stops) do
        local key = pier.id .. ":" .. pier.side
        assert(stops[key], key)
    end
end
assert(pathCount == 12 and stopCount == 25)

-- For a known elapsed time in ms, check seconds to arrival and departure
-- using the same rounding as Dock O'Clock's countdowns.
local function check(id, key, elapsed, arrival, departure)
    local route = routes[id]
    local now = 1797350400
    local epoch = now * 1000.0 - elapsed
    local a, d = ns.Standalone.Countdown(route, assert(route.stops[key]), epoch, now)
    assert(a == arrival and d == departure, key .. " at " .. elapsed .. "ms gave " .. a .. "/" .. d)
end

-- The route number and platform order belong to Nauticus. In particular
-- Grom'gol and Auberdine each appear on more than one service.
check(1, "zeppelin-orgrimmar-undercity:b", 191139, 0, 60)
check(2, "zeppelin-orgrimmar-gromgol:b", 138314, 0, 60)
check(3, "zeppelin-undercity-gromgol:b", 155978, 0, 60)
check(6, "boat-menethil-theramore:b", 164003, 0, 60)
check(7, "boat-auberdine-ruttheran:a", 164465, 0, 60)
check(8, "boat-feathermoon:b", 119881, 0, 60)

-- Ratchet is first. Retain fractional round-trip times even after many laps.
check(4, "boat-bootybay-ratchet:b", 0, 0, 60)
check(4, "boat-bootybay-ratchet:a", 166807, 1, 61)
check(4, "boat-bootybay-ratchet:a", 166808, 0, 60)
check(4, "boat-bootybay-ratchet:a", 226808, 291, 351)
check(4, "boat-bootybay-ratchet:b", 350823200, 1, 61)

-- The Forever circuit starts in Menethil. Stormwind begins in transit.
check(5, "boat-menethil-southshore:a", 486226, 0, 60)
check(5, "boat-southshore-auberdine:a", 202265, 0, 61)
check(5, "boat-auberdine-menethil:a", 345796, 0, 60)
check(11, "boat-stormwind-auberdine:a", 0, 18, 78)
check(11, "boat-stormwind-auberdine:b", 135092, 0, 60)

-- Both Skycutters start at Zephras, with different dwell and lap times.
-- Swapping in Voyager's path period would move both second-lap arrivals.
assert(routes[12].period ~= ns.Paths["path-11457"].period)
assert(routes[13].period ~= ns.Paths["path-11398"].period)
check(12, "airship-zephras-mulgore:a", 347000, 0, 30)
check(12, "airship-zephras-mulgore:b", 347000 + 182432, 0, 61)
check(13, "airship-zephras-dalaran:a", 353000, 0, 60)
check(13, "airship-zephras-dalaran:b", 353000 + 183953, 0, 61)
check(14, "boat-tanaris-powderfuse:b", 271412, 1, 61)
check(14, "boat-tanaris-powderfuse:a", 133442, 0, 60)

-- On reload, only transit 12 is incompatible with the built-in estimate.
-- A rider observation should override either kind of estimated clock.
local now = 1797350400
function GetServerTime() return now end
local cache = {}
for id, route in pairs(routes) do
    cache[route.path] = { source = "Nauticus", verified = false, transit = id, period = route.period,
        epochMs = now * 1000.0, seenAt = now, boots = 0, swaps = 1 }
end
DockOClockNauticus = { Harbor = cache }
ns.Ledger.Open({}, "Harbor")
ns.Nauticus.Start("Harbor")
for id, route in pairs(routes) do
    local raw = assert(ns.Nauticus.Get(route.path))
    local active = ns.Standalone.Record(route.path)
    if id == 12 then
        assert(raw.period == 347000 and active.period == 378500 and active.source == "Server clock")
    else
        assert(active == raw, route.path)
    end
end
assert(ns.Nauticus.Status():find("11 estimates", 1, true))
assert(ns.ServerClock.Status() == "Server clock 1 estimate")
for _, route in pairs(routes) do
    assert(ns.Ledger.Observe(route.path, now * 1000.0 - ns.Paths[route.path].stops[1].departure))
    assert(ns.Standalone.Record(route.path).source == "local")
end
assert(ns.Nauticus.Status():find("0 estimates", 1, true))
assert(ns.ServerClock.Status() == "Server clock 0 estimates")
