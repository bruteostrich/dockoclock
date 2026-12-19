local ns = ...
local ledger, standalone = ns.Ledger, ns.Standalone
local now, db = 1797350400, {}
local boat, line = "path-241", "boat-bootybay-ratchet:"
local faction, x, y, continent = "Alliance", -14298.1, 539.4, 0
function GetServerTime() return now end
function UnitFactionGroup() return faction end
function UnitPosition() return x, y, nil, continent end
function issecretvalue(value) return value == "restricted" end
local function read(previous)
    return standalone.Read(previous or {}, now)
end
ledger.Open(db, "Realm")
local estimate = read()[line .. "a"]
assert(estimate.record.source == "Server clock" and estimate.state.text:find("~") and not ledger.Get(boat))
assert(ledger.Observe(boat, now * 1000.0 - 233731))
local entry = ledger.Get(boat)
assert(entry.source == "local" and entry.epochMs >= 0 and entry.epochMs < 350822.35)
local active = read()
assert(active[line .. "a"].state.text == "Board now · Leaves in 1:00")
for i = 1, 60 do
    now = now + 1
    active = read(active)
end
assert(active[line .. "a"].state.phase == "departed")
-- Hysteresis is keyed to the particular boarding side.
x = -14298.1 + 115
assert(read(active)[line .. "a"] and not next(read()))
x = x + 1
assert(not next(read(active)))
x, y, continent = -985.3, -3796.6, 1
local other = read(active)[line .. "b"]
assert(other.destination == "Booty Bay" and other.state.phase ~= "departed")
assert(ledger.Observe(boat, now * 1000.0 - 66858))
local boarded = read()
assert(boarded[line .. "b"].state.phase == "boarding")
assert(ledger.Observe(boat, now * 1000.0 - 150000))
assert(read(boarded)[line .. "b"].state.phase == "waiting", "clock correction inferred departure")
assert(not ledger.Receive(boat, 0, now, "a", "GUILD", "0001"))
ledger.Open(db, "Elsewhere")
assert(not ledger.Get(boat))
ledger.Open(db, "Realm")
assert(ledger.Get(boat).source == "local")
local saved = ledger.Get(boat)
for _, age in ipairs({2699, 2700, 7200, 7 * 86400}) do
    now = saved.seenAt + age
    ledger.Open(db, "Realm")
    local state = read()[line .. "b"].state
    assert(ledger.Get(boat) == saved and state.age == age and state.phase ~= "unknown")
    local arr, dep = standalone.Countdown(ns.Paths[boat], ns.Paths[boat].stops[1], saved.epochMs, now)
    assert(state.seconds == (arr > 0 and arr or dep) and not state.text:find("~"))
end

-- A matching report across the wrap boundary can confirm a peer, but two
-- reports relayed from the same origin do not count as independent.
ledger.Open(db, "AnotherRealm")
assert(ledger.Receive(boat, 350000, now, "Ada", "YELL", "abcd"))
assert(not ledger.Get(boat).verified)
assert(read()[line .. "b"].state.text:find("~"))
assert(not ledger.Receive(boat, 0, now, "Ben", "PARTY", "abcd+dcba"))
assert(not ledger.Receive(boat, 0, now, "Ada", "RAID", "2222"))
assert(ledger.Receive(boat, 0, now, "Bob", "YELL", "1234"))
assert(ledger.Get(boat).verified and ledger.Get(boat).epochMs == 0)
now = now + 1
assert(not ledger.Receive(boat, 190000, now, "Chris", "YELL", "3456"))
assert(ledger.Receive(boat, (now - 3) * 1000.0, now, "Guild", "GUILD", "3456"))
assert(ledger.Get(boat).verified and ledger.Get(boat).epochMs == ((now - 3) * 1000.0) % 350822.35)
assert(not ledger.Receive(boat, 1000000000, now, "Ben", "GUILD", "1111"))
assert(not ledger.Receive(boat, 0, now + 1, "Ben", "GUILD", "1111"))
assert(not ledger.Receive(boat, 0, now - 7200, "Ben", "GUILD", "1111"))
assert(not ledger.Receive(boat, (now + 50) * 1000.0, now, "Ben", "GUILD", "1111"))
assert(not ledger.Receive(boat, 0 / 0, now, "Ben", "GUILD", "1111"))
assert(not ledger.Receive("path-999", 0, now, "Ben", "GUILD", "1111"))
assert(not ledger.Observe(boat, math.huge))
assert(ledger.Observe(boat, 0))
assert(ledger.Get(boat).source == "local")
for key in pairs(db.AnotherRealm[boat]) do
    assert(key == "source" or key == "verified" or key == "epochMs" or key == "seenAt" or key == "tier"
        or key == "periodMs" or key == "calibration")
end

-- Verify each departure and exact time boundaries, including one-way legs
-- and the interval around phase zero at Feathermoon.
local count = 0
for id, path in pairs(ns.Paths) do
    for i, pier in ipairs(path.stops) do
        count = count + 1
        faction, x, y, continent = path.faction or "Horde", pier.x, pier.y, pier.map
        local key = pier.id .. ":" .. pier.side
        local stop = assert(read()[key])
        assert(stop.destination == path.stops[i % #path.stops + 1].name)
        if #path.stops == 3 then assert(pier.side == "a") end
        if path.faction then
            faction = faction == "Horde" and "Alliance" or "Horde"
            assert(read()[key], key)
        end
        local function at(phase)
            return standalone.Countdown(path, pier, now * 1000.0 - phase, now)
        end
        local arrival, departure = at(pier.arrival)
        assert(arrival == 0 and departure > 0)
        assert(at(pier.arrival - 1) == 1)
        assert(at(pier.departure - 1) == 0)
        assert(at(pier.departure) > 0)
        assert(at(pier.arrival + path.period) == 0)
    end
end
assert(count == 25)

-- Two dockside cycles and both wall-clock flights. The island stop now
-- has the same boarding window as Mulgore, independent of Dalaran.
local sky = ns.Paths["path-11457"]
assert(sky.period == 378500 and sky.faction == "Horde" and sky.kind == "airship")
local mulgore, zephras = sky.stops[1], sky.stops[2]
assert(mulgore.side == "b" and mulgore.departure - mulgore.arrival == 60295)
assert(zephras.side == "a" and zephras.departure - zephras.arrival == 60295)
assert(zephras.arrival - mulgore.departure == 102800)
assert((mulgore.arrival - zephras.departure) % sky.period == 155110)
local windshapers, plateau = ns.Routes.ByCreature[275270], ns.Routes.ByCreature[262502]
assert(windshapers == "airship-zephras-mulgore:a" and plateau == "airship-zephras-mulgore:b")
x, y, continent, faction = 1974.3, 1001.6, 2991, "Horde"
assert(read()[windshapers].state.unconfirmed and not ledger.Get("path-11457"))
assert(ledger.Observe("path-11457", now * 1000.0 - zephras.arrival - 1000))
local island = read()
assert(island[windshapers].destination == "Mulgore" and island[windshapers].state.seconds == 60)
assert(island[windshapers].state.phase == "boarding" and not ledger.Get("path-11398"))
x, y, continent = -785.3, 369.3, 1
local mainland = read(island)
assert(mainland[plateau].destination == "Zephras Isle" and mainland[plateau].state.seconds == 215)
assert(mainland[plateau].state.phase == "waiting" and not mainland[windshapers])
faction = "Alliance"
local guest = read()
assert(guest[plateau].destination == "Zephras Isle" and guest[plateau].state.seconds == 215)
assert(not guest[windshapers])
x = x + 110
assert(not read()[plateau] and read(guest)[plateau])
x = x + 6
assert(not read(guest)[plateau])
x, y, continent = 1974.3, 1001.6, 2991
local visitor = read()
assert(visitor[windshapers].destination == "Mulgore" and visitor[windshapers].state.seconds == 60)
x = x + 110
assert(not read()[windshapers] and read(visitor)[windshapers])
x = x + 6
assert(not read(visitor)[windshapers])
x, y, continent, faction = -785.3, 369.3, 1, "Horde"
now = now + 215
assert(read(mainland)[plateau].state.text == "Board now · Leaves in 1:00")

-- Raul stands 40 yards up the pier. One ride on the circuit also
-- calibrates the departure from Southshore, whose next stop is Auberdine.
x, y, continent, faction = -986, -555.41, 0, "Alliance"
local southshore = assert(ns.Routes.ByCreature[276316])
assert(southshore == "boat-southshore-auberdine:a")
assert(ledger.Observe("path-11167", now * 1000.0 - 265665))
local raul = assert(read()[southshore])
assert(raul.destination == "Auberdine" and raul.state.text == "Board now · Leaves in 0:40")

-- Rut'theran Village is a two-way route. Both Nessa and the ship should
-- activate the Auberdine departure, with the usual entry and exit radii.
local village = assert(ns.Routes.ByCreature[10118])
assert(village == "boat-auberdine-ruttheran:b")
x, y, continent = 8694.07 + 100, 950.01, 1
local nearNessa = read()
assert(nearNessa[village].destination == "Auberdine" and nearNessa[village].distanceYards > 250)
x = x + 15
assert(not read()[village] and read(nearNessa)[village])
x = x + 1
assert(not read(nearNessa)[village])
x, y = 8533.7, 1025.1
assert(read()[village].destination == "Auberdine")

-- Some Forever clients persist sightings under the empty normalized realm.
-- Simulate a cold login with only a week-old Stormwind ride on file.
function GetNormalizedRealmName() return "" end
DockOClockSightings = { [""] = { ["path-11616"] = {
    source = "local", verified = true, tier = 1, epochMs = 25000, seenAt = now - 7 * 86400,
} } }
ledger.Start()
x, y, continent, faction = 6494.53, 801.78, 1, "Alliance"
local harbor = read()
local order = ns.Routes.BoardKeys(12656)
assert(#order == 3 and harbor[order[2]].state.age == 7 * 86400 and harbor[order[2]].state.seconds)
assert(harbor[order[1]].state.unconfirmed and harbor[order[3]].state.unconfirmed)
-- All three should still be active on the town approach, beyond the
-- normal pier scan radius for the west boat, regardless of player faction.
y = y - 80
local approach = read()
for _, k in ipairs(order) do assert(approach[k]) end
faction = "Horde"
local visitorApproach = read()
for _, k in ipairs(order) do assert(visitorApproach[k]) end
-- Approaching the tower from the south reaches Frezza's platform first.
local uc, grom = ns.Routes.ByCreature[9564], ns.Routes.ByCreature[12136]
x, y, continent, faction = 1331 - 280, -4649.6, 1, "Alliance"
local first = read()
assert(first[uc].screenOnly and not first[grom])
x, y = 1354 - 280, -4642.7
local both = read(first)
assert(both[uc].screenOnly and both[grom].screenOnly)
x, y = 1331 - 295, -4649.6
local leaving = read(both)
assert(leaving[uc].screenOnly and not leaving[grom])
x = 1331 - 296
assert(not read(leaving)[uc])
x, y, continent, faction = 1331, -4649.6, 1, "Horde"
local shared = read()
assert(not shared[uc].screenOnly and not shared[grom].screenOnly)
x = "restricted"
assert(not next(read(shared)))
UnitPosition = function() error("unavailable") end
assert(not next(read(shared)))

-- Whole server seconds that land exactly on each tram door transition.
-- There should never be a sample with no signal or a zero departure.
for _, sample in ipairs({
    {1797358234, "left",  0, 13}, -- 59067 ms
    {1797401246, "right", 59, 73}, -- 71167 ms
    {1797386828, "right", 0, 14}, -- 129800 ms
    {1797472268, "right", 0,  1}, -- last millisecond
    {1797472698, "left", 60, 72}, -- cycle restart
}) do
    local side, arrival, departure = standalone.NextTram(sample[1])
    assert(side == sample[2] and arrival == sample[3] and departure == sample[4])
end
