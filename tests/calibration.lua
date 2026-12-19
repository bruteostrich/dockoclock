-- Replay dock events with the same timestamp and phase that Observer
-- supplies. A learned period affects predictions only, never the stored
-- Voyager-compatible offset or the reference stop table.
local ns = ...
local ledger, predict = ns.Ledger, ns.Standalone.Predict
local now = 1797350400
function GetServerTime() return now end
local start = now * 1000.0
local function close(a, b)
    assert(math.abs(a - b) < 0.01, tostring(a) .. " versus " .. tostring(b))
end
local function ride(id, stop, at, arrival)
    local edge = ns.Paths[id].stops[stop][arrival and "arrival" or "departure"]
    now = math.floor(at / 1000 + 0.5) + (arrival and 0 or 11)
    assert(ledger.Observe(id, at - edge))
    local r = ledger.Get(id)
    assert(r.verified and r.source == "local" and r.seenAt == now)
    return r
end

-- Check both drift directions across all docks. A single calibration
-- should move arrivals and departures on the entire circuit together.
local tested = 0
for id, path in pairs(ns.Paths) do
    local base = path.period
    for i, pier in ipairs(path.stops) do
        local db = {}
        ledger.Open(db, "")
        local actual = base + (i == 1 and -150 or 150)
        for j = 0, 2 do
            local event = start + j * 20 * actual
            local r = ride(id, i, event)
            assert(#r.calibration.samples == j + 1)
            if j < 2 then assert(not r.calibration.period) end
            close(r.epochMs, (event - pier.departure) % base)
            ledger.Open(db, "")
        end
        local record = assert(ledger.Get(id))
        close(record.calibration.period, actual)
        assert(path.period == base)
        local origin = start - pier.departure
        for _, other in ipairs(path.stops) do
            local key = other.id .. ":" .. other.side
            for _, offset in ipairs({ -10, 1, 25, 130 }) do
                local check = math.floor((origin + 250 * actual + other.departure) / 1000) + offset
                local a, d = predict(key, record, check)
                local phase = (check * 1000.0 - origin) % actual
                local untilDeparture = (other.departure - phase) % actual
                local dwell = (other.departure - other.arrival) % actual
                local untilArrival = math.max(0, untilDeparture - dwell)
                assert(a == math.ceil(untilArrival / 1000 - 0.00001), key)
                assert(d == math.ceil(untilDeparture / 1000 - 0.00001), key)
            end
        end
        local check = math.floor((start + 250 * actual) / 1000) - 10
        for _, incoming in ipairs({false, true}) do
            local rows = ns.Departures.List(check, false, incoming)
            assert(#rows == 25)
            local measured = 0
            for _, row in ipairs(rows) do
                if row.path == id then
                    measured = measured + 1
                    local a, d = predict(row.arrivalKey or row.key, record, check)
                    assert(row.seconds == (incoming and a or d) and not row.unconfirmed)
                else
                    assert(row.source == "Server clock" and row.unconfirmed)
                end
            end
            assert(measured == #path.stops)
        end
        ledger.Open(db, "Elsewhere")
        assert(not ledger.Get(id))
        ledger.Open(db, "")
        assert(#ledger.Get(id).calibration.samples == 3)
        tested = tested + 1
    end
end
assert(tested == 25)

local id = "path-241"
local base = ns.Paths[id].period
local actual = base + 150
local function sample(loop, errorMs)
    return ride(id, 1, start + loop * base + (errorMs or 0)).calibration
end
-- A repeated event, a short run, small measurement noise and a late
-- outlier cannot establish a trend.
ledger.Open({}, "Test")
sample(0)
assert(#sample(0, 450).samples == 1)
sample(5, 1000)
assert(not sample(10, 2000).period)
for _, errors in ipairs({{300, -400, 550}, {0, 0, 2500}, {0, -3000, 4000}, {0, 6500, 13000}}) do
    ledger.Open({}, "Test")
    sample(0, errors[1])
    sample(20, errors[2])
    assert(not sample(40, errors[3]).period)
end

-- Abrupt changes discard the old fit but immediately use the new ride.
ledger.Open({}, "Test")
sample(0)
sample(20, 3000)
close(sample(40, 6000).period, actual)
local reset = sample(42, 50000)
assert(reset.resetAt == now and #reset.samples == 1 and not reset.period)
local r = assert(ledger.Get(id))
assert(r.verified and r.seenAt == now)
close(r.epochMs, (start + 42 * base + 50000 - 126858) % base)
sample(62, 53000)
close(sample(82, 56000).period, actual)

-- Don't estimate the loop count through an ambiguous gap.
ledger.Open({}, "Test")
sample(0)
sample(20, 3000)
assert(#sample(1200, 180000).samples == 1)

-- Keep bounded history. Damaged calibration never discards the clock.
local db = {}
ledger.Open(db, "Test")
for i = 1, 80 do sample(i, i * 100) end
local record = ledger.Get(id)
assert(#record.calibration.samples <= 48)
close(record.calibration.period, base + 100)
for _, bad in ipairs({true, {base = base, samples = {"bad"}},
        {base = base, samples = {}, period = 0}, {base = base + 1, samples = {}}}) do
    record.calibration = bad
    ledger.Open(db, "Test")
    assert(ledger.Get(id) == record and not record.calibration.period and #record.calibration.samples == 1)
end

-- Don't treat an arrival or a different pier as a repeat departure.
local sky = "path-11457"
local loop = ns.Paths[sky].period + 150
local function skyEvent(n, stop, arrival)
    local point = ns.Paths[sky].stops[stop]
    return ride(sky, stop, start + loop * n + (arrival and point.arrival or point.departure), arrival)
end
ledger.Open({}, "Test")
skyEvent(0, 1, true)
skyEvent(10, 1)
skyEvent(15, 2, true)
assert(not skyEvent(20, 1, true).calibration.period)
close(skyEvent(40, 1, true).calibration.period, loop)

-- A server clock rollover changes the origin. Keep the learned length,
-- but start a new sampling window and preserve the raw saved sighting.
local sw = "path-11616"
local period = ns.Paths[sw].period - 100
local wrap = math.floor(419 * 2^32 / 1000)
local event = (wrap - 100) * 1000.0
ledger.Open({}, "Wrap")
for j = 2, 0, -1 do ride(sw, 2, event - j * 20 * period) end
local old = assert(ledger.Get(sw))
close(old.calibration.period, period)
local stamp = old.epochMs
local s = wrap + 450
local a, d = predict("boat-stormwind-auberdine:a", old, s)
local expected = (event + 2^32 - s * 1000.0) % period
assert(d == math.ceil(expected / 1000) and old.epochMs == stamp)
local nextRide = ride(sw, 2, s * 1000.0 + expected)
assert(#nextRide.calibration.samples == 1)
close(nextRide.calibration.period, period)
