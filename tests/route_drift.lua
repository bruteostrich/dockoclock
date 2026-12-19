-- Replay 0.5.0 observations using the server timestamps at which they
-- were learned. The saved offset is relative to the old route period.
local ns = ...
local ledger, predict = ns.Ledger, ns.Standalone.Predict
local now = 1797626667
function GetServerTime() return now end

local function close(a, b, tolerance)
    assert(math.abs(a - b) < tolerance, tostring(a) .. " vs " .. tostring(b))
end

local harbor = "path-11616"
local sw, au = "boat-stormwind-auberdine:a", "boat-stormwind-auberdine:b"
local function migrate(id, epoch, stamp, source, period)
    local saved = { epochMs = epoch, seenAt = stamp, source = source, periodMs = period,
        verified = source ~= "peer", tier = source == "local" and 1 or 3 }
    local db = { [""] = { [id] = saved } }
    ledger.Open(db, "")
    local record = assert(ledger.Get(id))
    local adjusted = record.epochMs
    assert(record.periodMs == ns.Paths[id].period)
    assert(record.seenAt == stamp and record.source == source)
    assert(record.verified == (source ~= "peer") and record.tier == (source == "local" and 1 or 3))
    ledger.Open(db, "")
    assert(ledger.Get(id).epochMs == adjusted, "converted the same observation twice")
    return record
end

local old = migrate(harbor, 19965, 1797389999, "local")
local current = migrate(harbor, 244830, 1797538720, "local")
close(current.epochMs, 23641.27, 0.01)
-- These departures were 603 circuits apart. Both must now predict
-- the same sailing to within the sampling error of the two rides.
close(old.epochMs, current.epochMs, 300) -- milliseconds
local arrival, departure = predict(sw, current, now)
assert(arrival == 31 and departure == 91)
arrival, departure = predict(au, current, now)
assert(arrival == 150 and departure == 210)

-- A valid Voyager offset near the old cycle end exceeds the new period.
local tail = migrate(harbor, 247043, 1797300783, "voyager", 247081)
close(tail.epochMs, 89520.12, 0.01)
for _, epoch in ipairs({246635, 247080}) do
    local refreshed = migrate(harbor, epoch, 1797350400, "peer")
    assert(refreshed.epochMs >= 0 and refreshed.epochMs < refreshed.periodMs)
end

-- A real departure in either direction must survive VYF1 encoding and
-- decoding without accumulating an extra loop of drift during transit.
local function checkRoute(id)
    local path = ns.Paths[id]
    local legacy = path.vyf
    local at = now - 600
    for i, stop in ipairs(path.stops) do
        local event = (at - 11) * 1000.0
        local actual = (event - stop.departure) % path.period
        local wire = assert(ledger.Rebase(path, legacy, actual, at))
        close(wire, (event - legacy.stops[i].departure) % legacy.period, 0.01)
        local rounded = math.floor(wire / 1000 + 0.5) * 1000.0
        local back = assert(ledger.Rebase(legacy, path, rounded, at))
        local delta = (back - actual) % path.period
        assert(math.min(delta, path.period - delta) < 501)
        -- Timestamp arithmetic must not turn an exact departure into
        -- one remaining second of boarding, even after a save/reload.
        assert(ledger.Observe(id, event - stop.departure))
        local ride = ledger.Get(id)
        assert(ride.periodMs == path.period)
        local key = stop.id .. ":" .. stop.side
        local a, d = predict(key, ride, at - 12)
        assert(a == 0 and d == 1)
        a, d = predict(key, ride, at - 11)
        assert(a > 0 and d == math.ceil(path.period / 1000))
        local epoch = (now * 1000.0 + 100000 - stop.arrival) % path.period
        a, d = ns.Standalone.Countdown(path, stop, epoch, now)
        local dwell = (stop.departure - stop.arrival) % path.period
        assert(a == 100 and d == 100 + math.ceil(dwell / 1000), key)
    end
end
checkRoute(harbor)

-- Tripview 1.16.3 / OneForAll 6.17.0, in physical stop order. Keep the
-- 0.5.0 wire values independent of the current route definitions. Each row
-- gives the service key, new arrival and departure, then the old pair (ms).
local schedules = {
    ["path-241"] = { period = 350822.35, legacy = 350818,
        { "boat-bootybay-ratchet:b", 66858, 126858, 66861, 126887 },
        { "boat-bootybay-ratchet:a", 233731, 293731, 233741, 293768 },
    },
    ["path-285"] = { period = 303466.20, legacy = 303463,
        { "zeppelin-orgrimmar-gromgol:b", 38559, 98559, 38573, 98603 },
        { "zeppelin-orgrimmar-gromgol:a", 203577, 263577, 203559, 263589 },
    },
    ["path-292"] = { period = 329314.92, legacy = 329313,
        { "boat-menethil-theramore:a", 54307, 114307, 54297, 114325 },
        { "boat-menethil-theramore:b", 217990, 277990, 217967, 277995 },
    },
    ["path-302"] = { period = 356287.20, legacy = 356284,
        { "zeppelin-orgrimmar-undercity:a", 49775, 109775, 49775, 109793 },
        { "zeppelin-orgrimmar-undercity:b", 240694, 300694, 240706, 300725 },
    },
    ["path-303"] = { period = 317044.20, legacy = 317038,
        { "boat-feathermoon:a", 287040, 30000, 287026, 30012 },
        { "boat-feathermoon:b", 90108, 150108, 90127, 150150 },
    },
    ["path-11167"] = { period = 486207.14, legacy = 486155,
        { "boat-menethil-southshore:a", 43526, 103526, 43530, 103554 },
        { "boat-southshore-auberdine:a", 245665, 305665, 245597, 305621 },
        { "boat-auberdine-menethil:a", 390266, 450266, 390196, 450219 },
    },
    ["path-11391"] = { period = 271036.30, legacy = 271091,
        { "boat-tanaris-powderfuse:a", 37910, 97910, 37913, 97936 },
        { "boat-tanaris-powderfuse:b", 174382, 234382, 174415, 234438 },
    },
    ["path-11398"] = { period = 358813.10, legacy = 358672,
        { "airship-zephras-dalaran:b", 85155, 145155, 85102, 145125 },
        { "airship-zephras-dalaran:a", 252768, 312768, 252637, 312660 },
    },
    ["path-293"] = { period = 316102.83, legacy = 316251,
        { "boat-auberdine-ruttheran:b", 42033, 102033, 41862, 101875 },
        { "boat-auberdine-ruttheran:a", 206286, 266286, 206420, 266433 },
    },
    ["path-301"] = { period = 335297.20, legacy = 333044,
        { "zeppelin-undercity-gromgol:b", 53877, 113877, 53810, 113840 },
        { "zeppelin-undercity-gromgol:a", 233155, 293155, 230877, 290907 },
    },
}
for id, expected in pairs(schedules) do
    local route = ns.Paths[id]
    assert(route.period == expected.period and route.vyf.period == expected.legacy, id)
    assert(#route.stops == #expected and #route.vyf.stops == #expected, id)
    for i, row in ipairs(expected) do
        local stop, wire = route.stops[i], route.vyf.stops[i]
        assert(stop.id .. ":" .. stop.side == row[1], id)
        assert(stop.arrival == row[2] and stop.departure == row[3], row[1])
        assert(wire.arrival == row[4] and wire.departure == row[5], row[1])
        -- A passenger was observed eleven seconds after departure.
        local event = (now - 11) * 1000.0
        local record = migrate(id, (event - row[5]) % expected.legacy, now, "local")
        close(record.epochMs, (event - row[3]) % expected.period, 0.01)
    end
    checkRoute(id)
end

-- A prior test build may have fitted a period before the built-in
-- reference changed. Absolute event times and the fit must survive.
do
    local event, period = (now - 11) * 1000.0, 350968
    local history = { base = 350818, period = period, samples = {} }
    for i = 0, 2 do
        history.samples[i + 1] = {at = event - period * (40 - 20 * i), edge = 1, lap = i * 20}
    end
    local ride = {source = "local", tier = 1, verified = true, seenAt = now, calibration = history,
        epochMs = (event - 126887) % 350818}
    local db = { Harbor = { ["path-241"] = ride } }
    for i = 1, 2 do
        ledger.Open(db, "Harbor")
        assert(ride.calibration == history and history.base == 350822.35 and history.period == period)
        assert(#history.samples == 3 and history.samples[1].at == event - period * 40)
        close(ride.epochMs, (event - 126858) % 350822.35, 0.01)
        local a, d = predict("boat-bootybay-ratchet:b", ride, now + 35085)
        assert(a == 0 and d == 1)
    end
end

-- Two Dalaran departures 196 circuits apart. Their reconstructed event
-- times differ from a whole number of corrected loops by just 0.7934 s.
local dalaran = "path-11398"
local first = migrate(dalaran, 43243, 1797546619, "local")
local last = migrate(dalaran, 71692, 1797616947, "local")
close(first.epochMs, 116913.90, 0.01)
close(last.epochMs, 117707.30, 0.01)
close(first.epochMs, last.epochMs, 1000)
for _, ride in ipairs({first, last}) do
    local a, d = predict("airship-zephras-dalaran:b", ride, now)
    assert(a == 256 and d == 316)
end
-- At either Skycutter dock an NPC announcement anchors the arrival itself.
for _, row in ipairs(schedules[dalaran]) do
    local announcement = migrate(dalaran, (now * 1000.0 - row[4]) % 358672, now, "local")
    local a, d = predict(row[1], announcement, now)
    assert(a == 0 and d == 60)
end

-- One saved ride from the south pier calibrates all three services.
-- The north pier runs on its own clock.
local south = migrate("path-11167", 49581, 1797543552, "local")
local north = migrate("path-293", 18899, 1797542834, "local")
close(south.epochMs, 287734.92, 0.01)
close(north.epochMs, 106199.75, 0.01)
local a, d = predict("boat-auberdine-menethil:a", south, now)
assert(a == 0 and d == 16)
a, d = predict("boat-menethil-southshore:a", south, now)
assert(a == 96 and d == 156)
a, d = predict("boat-southshore-auberdine:a", south, now)
assert(a == 298 and d == 358)
a, d = predict("boat-auberdine-ruttheran:a", north, now)
assert(a == 180 and d == 240)

-- Crossing the 32-bit clock wrap keeps the rider's measured difference
-- from the timetable without changing the original observation for VYF1.
local wrap = math.floor(419 * 2^32 / 1000)
local original = current.epochMs
local start = ns.Standalone.ClockOrigin(current.seenAt)
local path = ns.Paths[harbor]
local offset = (original - start) % path.period
for _, second in ipairs({wrap - 1, wrap, wrap + 1, wrap + 2, wrap + 86400}) do
    local a, d = predict(sw, current, second)
    local expected = ns.Standalone.ClockOrigin(second) + offset
    local ea, ed = ns.Standalone.Countdown(path, path.stops[2], expected, second)
    assert(a == ea and d == ed and current.epochMs == original)
end
