-- Verify the Mulgore timetable against wall time, including a UI reload
-- and a jump in server time while the player is on a loading screen.
local ns = ...
local id, other = "path-11457", "path-11398"
local path, ledger = ns.Paths[id], ns.Ledger
local now = 1797619800
function GetServerTime() return now end

-- A saved Zephras ride, sampled 11.382 seconds into its departure.
local old = { epochMs = 92819, seenAt = 1797547096, tier = 1, source = "local", verified = true }
local alliance = { epochMs = 92819, seenAt = old.seenAt, tier = 1, source = "local", verified = true,
    periodMs = ns.Paths[other].period }
local db = { Harbor = { [id] = old, [other] = alliance } }
for i = 1, 2 do
    ledger.Open(db, "Harbor")
    local record = assert(ledger.Get(id))
    assert(record.epochMs == 20728 and record.periodMs == 378500)
    assert(record.seenAt == 1797547096 and record.tier == 1 and record.source == "local")
    assert(ledger.Get(other) == alliance and alliance.epochMs == 92819 and alliance.periodMs == 358813.10)
end

-- Anchor each observed event on its actual server timestamp. This also
-- checks the legacy wire conversion after a delay and whole-second rounding.
for _, pair in ipairs({ {138436, 60295, 11000}, {222196, 163095, 0}, {252208, 223390, 11000} }) do
    local at = now - 123
    local legacy = (at * 1000.0 - pair[1] - pair[3]) % 320417
    local measured = (at * 1000.0 - pair[2] - pair[3]) % 378500
    assert(ledger.Rebase(path.vyf, path, legacy, at) == measured)
    assert(ledger.Rebase(path, path.vyf, measured, at) == legacy)
    for _, drift in ipairs({-500, 500}) do
        assert(ledger.Rebase(path.vyf, path, (legacy + drift) % 320417, at) == (measured + drift) % 378500)
    end
end

-- An unidentified old phase cannot overwrite a new ride or get relayed.
local unknown = { epochMs = (now * 1000.0 - 100000) % 320417, seenAt = now,
    tier = 2, source = "peer", verified = true }
db.Test = { [id] = unknown }
ledger.Open(db, "Test")
assert(not ledger.Get(id) and db.Test[id] == unknown)
assert(not ledger.Rebase(path.vyf, path, 350000, now))
assert(not ledger.Rebase(path.vyf, path, 0, now + 1))
local departure = now - 11
assert(ledger.Observe(id, departure * 1000.0 - path.stops[1].departure))
local ride = assert(ledger.Get(id))
assert(ride.periodMs == path.period)
local function checkBoard(arrival, expected, docked)
    for _, row in ipairs(ns.Departures.List(now, false, arrival)) do
        if row.origin == "Mulgore" then
            assert(row.seconds == expected and not row.unconfirmed)
            assert((row.arrived == true) == docked)
            return
        end
    end
    error("Missing Mulgore departure")
end
checkBoard(true, 92, false)
checkBoard(false, 368, false)
now = departure + 103
ledger.Open(db, "Test")
assert(ledger.Get(id) == ride)
checkBoard(true, 0, true)
local island = "airship-zephras-mulgore:a"
assert(ns.Standalone.Predict(island, ride, now) == 0)
now = departure + 164
local arrival = ns.Standalone.Predict("airship-zephras-mulgore:b", ride, now)
assert(arrival == 155)
now = departure + 757
checkBoard(false, 379, false)
checkBoard(true, 103, false)
