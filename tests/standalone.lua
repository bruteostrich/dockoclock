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
assert(read()[line .. "a"].state.text == "Waiting for timing")
assert(ledger.Observe(boat, now * 1000.0 - 233741))
local entry = ledger.Get(boat)
assert(entry.source == "local" and entry.epochMs >= 0 and entry.epochMs < 350818)
local active = read()
assert(active[line .. "a"].state.text == "Board now · Leaves in 1:01")
for i = 1, 61 do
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
assert(ledger.Observe(boat, now * 1000.0 - 66861))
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
assert(ledger.Get(boat).verified and ledger.Get(boat).epochMs == ((now - 3) * 1000.0) % 350818)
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
    assert(key == "source" or key == "verified" or key == "epochMs" or key == "seenAt" or key == "tier")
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
            assert(not read()[key])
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
assert(count == 23)
-- Raul stands 40 yards up the pier. One ride on the circuit also
-- calibrates the departure from Southshore, whose next stop is Auberdine.
x, y, continent, faction = -986, -555.41, 0, "Alliance"
local southshore = assert(ns.Routes.ByCreature[276316])
assert(southshore == "boat-southshore-auberdine:a")
assert(ledger.Observe("path-11167", now * 1000.0 - 265621))
local raul = assert(read()[southshore])
assert(raul.destination == "Auberdine" and raul.state.text == "Board now · Leaves in 0:40")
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
assert(harbor[order[1]].state.phase == "unknown" and harbor[order[3]].state.phase == "unknown")
-- All three should still be active on the town approach, beyond the
-- normal pier scan radius for the west boat. Preserve the faction filter.
y = y - 80
local approach = read()
for _, k in ipairs(order) do assert(approach[k]) end
faction = "Horde"
assert(not next(read()))
x, y, continent, faction = 1331, -4649.6, 1, "Horde"
local shared = read()
assert(shared[ns.Routes.ByCreature[9564]] and shared[ns.Routes.ByCreature[12136]])
x = "restricted"
assert(not next(read(shared)))
UnitPosition = function() error("unavailable") end
assert(not next(read(shared)))
