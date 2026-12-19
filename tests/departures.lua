local ns = ...
local ledger, list = ns.Ledger, ns.Departures.List
local now, db = 1797350400, {}
function GetServerTime() return now end
local function unexpected() error("the station board must only read the timetable") end
ns.Observer.Sample, ns.Sync.Request, ns.Sync.Publish = unexpected, unexpected, unexpected
UnitPosition, UnitFactionGroup = unexpected, unexpected

local function atPhase(id, phase)
    assert(ledger.Observe(id, now * 1000.0 - phase))
end

-- One measured crossing supplies both directions, even away from the docks.
-- A visible countdown always includes the time the vessel spends boarding.
ledger.Open(db, "Realm")
assert(#list(now) == 25 and not next(db.Realm))
-- Exercise the missing-data UI independently of the built-in timetable.
ns.ServerClock.Get = function() end
assert(#list(now) == 0)
local all = list(now, true)
assert(#all == 25)
for i, row in ipairs(all) do
    assert(not row.seconds and not row.boarding and not row.source)
    if i > 1 then assert(row.origin >= all[i-1].origin) end
end
atPhase("path-11616", 191662)
local rows = list(now)
assert(#rows == 2)
all = list(now, true)
assert(#all == 25 and all[1].key == rows[1].key and all[2].key == rows[2].key and not all[3].seconds)
assert(rows[1].key == "boat-stormwind-auberdine:a" and rows[1].seconds == 30 and rows[1].boarding)
assert(rows[1].origin == "Stormwind Harbor" and rows[1].destination == "Auberdine")
assert(rows[2].key == "boat-stormwind-auberdine:b" and rows[2].seconds == 150 and not rows[2].boarding)
assert(rows[2].origin == "Auberdine" and rows[2].destination == "Stormwind Harbor")
assert(rows[1].source == "local" and not rows[1].unconfirmed and rows[1].age == 0)
-- The vessel is at Stormwind. The leg coming from Auberdine has
-- arrived, and the leg heading back reaches the west pier in 90 seconds.
local inbound = list(now, false, true)
assert(#inbound == 2 and inbound[1].key == rows[2].key and inbound[1].arrivalKey == rows[1].key)
assert(inbound[1].seconds == 0 and inbound[1].arrived and not inbound[1].boarding)
assert(inbound[1].origin == "Auberdine" and inbound[1].destination == "Stormwind Harbor")
assert(inbound[2].key == rows[1].key and inbound[2].arrivalKey == rows[2].key)
assert(inbound[2].seconds == 90 and not inbound[2].arrived)
assert(inbound[2].source == "local" and not inbound[2].unconfirmed and inbound[2].age == 0)
local includingUntimed = list(now, true, true)
assert(#includingUntimed == 25 and includingUntimed[1].seconds == 0)
assert(includingUntimed[2].seconds == 90 and not includingUntimed[3].seconds)
now = now + 1
assert(list(now)[1].seconds == 29 and rows[1].seconds == 30)
assert(list(now, false, true)[1].seconds == 0)
now = now + 29
rows = list(now)
assert(rows[1].origin == "Auberdine" and rows[1].seconds == 120)
assert(rows[2].origin == "Stormwind Harbor" and rows[2].seconds == 247 and not rows[2].boarding)
inbound = list(now, false, true)
assert(inbound[1].seconds == 60 and inbound[1].destination == "Auberdine")
assert(inbound[2].seconds == 187 and not inbound[2].arrived)

-- Estimates and old imported observations stay visible across logins.
assert(ledger.Receive("path-241", 0, now - 30, "Traveler", "YELL", "0123"))
assert(ledger.Import("path-302", 24000, now - 60, 2, true))
now = now + 30 * 86400
ledger.Open(db, "Elsewhere")
assert(#list(now) == 0)
ledger.Open(db, "Realm")
rows = list(now)
assert(#rows == 6)
local sources = { ["path-241"] = "peer", ["path-11616"] = "local", ["path-302"] = "voyager" }
for _, row in ipairs(rows) do
    assert(row.unconfirmed == (row.path == "path-241"))
    assert(row.source == sources[row.path])
    assert(row.age == 30 * 86400 + (row.source == "voyager" and 60 or 30))
end

-- Boarding continues through cycle zero at Feathermoon. Ties in displayed
-- seconds keep the same order, even when the route table order changes.
ledger.Open({}, "New")
atPhase("path-303", 0)
atPhase("path-11616", 191662)
rows = list(now)
assert(rows[1].seconds == 30 and rows[2].seconds == 30)
assert(rows[1].boarding and rows[2].boarding and rows[1].key < rows[2].key)
assert(rows[1].origin == "Feathermoon Stronghold")
inbound = list(now, false, true)
assert(inbound[1].seconds == 0 and inbound[2].seconds == 0 and inbound[1].key < inbound[2].key)
assert(inbound[1].destination == "Feathermoon Stronghold" and inbound[1].arrived)

-- Twelve physical routes, including the three one-way legs of the shared circuit.
local count = 0
for id in pairs(ns.Paths) do
    atPhase(id, 0)
    count = count + 1
end
assert(count == 12)
local seen, last, alliance, horde = {}, 0, 0, 0
rows = list(now)
assert(#rows == 25)
for _, row in ipairs(rows) do
    assert(not seen[row.key] and row.seconds >= last and row.seconds > 0)
    seen[row.key], last = row.destination, row.seconds
    local stop = ns.Standalone.Stop(row.key)
    assert(stop.path == row.path and stop.stop.name == row.origin)
    assert(row.seconds == math.ceil(stop.stop.departure / 1000))
    if row.faction == "Alliance" then alliance = alliance + 1 end
    if row.faction == "Horde" then horde = horde + 1 end
    local skycutter = row.path == "path-11398" or row.path == "path-11457"
    assert(row.kind == (skycutter and "airship" or row.faction == "Horde" and "zeppelin" or "boat"))
end
assert(alliance == 13 and horde == 8)
assert(seen["airship-zephras-dalaran:a"] == "Dalaran")
assert(seen["airship-zephras-dalaran:b"] == "Zephras Isle")
assert(seen["airship-zephras-mulgore:a"] == "Mulgore")
assert(seen["airship-zephras-mulgore:b"] == "Zephras Isle")
assert(seen["boat-menethil-southshore:a"] == "Southshore")
assert(seen["boat-southshore-auberdine:a"] == "Auberdine")
assert(seen["boat-auberdine-menethil:a"] == "Menethil Harbor")

-- Each arrival uses the destination's timestamp on its provider's clock.
-- At phase zero the Feathermoon crossing is already alongside.
inbound = list(now, false, true)
local byKey, lastETA = {}, 0
assert(#inbound == #rows)
for _, trip in ipairs(inbound) do
    local target = ns.Standalone.Stop(trip.arrivalKey)
    assert(trip.path == target.path and trip.destination == target.stop.name)
    assert(trip.origin == ns.Standalone.Stop(trip.key).stop.name and seen[trip.key] == trip.destination)
    assert(not byKey[trip.key] and trip.seconds >= lastETA)
    local expected = target.stop.name == "Feathermoon Stronghold" and 0 or math.ceil(target.stop.arrival / 1000)
    assert(trip.seconds == expected and trip.arrived == (expected == 0))
    byKey[trip.key], lastETA = trip, trip.seconds
end
assert(byKey["boat-menethil-southshore:a"].seconds == 246)
assert(byKey["boat-southshore-auberdine:a"].seconds == 391)
assert(byKey["boat-auberdine-menethil:a"].seconds == 44)
