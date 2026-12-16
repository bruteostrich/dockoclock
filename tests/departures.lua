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
assert(#list(now) == 0)
local all = list(now, true)
assert(#all == 23)
for i, row in ipairs(all) do
    assert(not row.seconds and not row.boarding and not row.source)
    if i > 1 then assert(row.origin >= all[i-1].origin) end
end
atPhase("path-11616", 192103)
local rows = list(now)
assert(#rows == 2)
all = list(now, true)
assert(#all == 23 and all[1].key == rows[1].key and all[2].key == rows[2].key and not all[3].seconds)
assert(rows[1].key == "boat-stormwind-auberdine:a" and rows[1].seconds == 30 and rows[1].boarding)
assert(rows[1].origin == "Stormwind Harbor" and rows[1].destination == "Auberdine")
assert(rows[2].key == "boat-stormwind-auberdine:b" and rows[2].seconds == 150 and not rows[2].boarding)
assert(rows[2].origin == "Auberdine" and rows[2].destination == "Stormwind Harbor")
assert(rows[1].source == "local" and not rows[1].unconfirmed and rows[1].age == 0)
now = now + 1
assert(list(now)[1].seconds == 29 and rows[1].seconds == 30)
now = now + 29
rows = list(now)
assert(rows[1].origin == "Auberdine" and rows[1].seconds == 120)
assert(rows[2].origin == "Stormwind Harbor" and rows[2].seconds == 248 and not rows[2].boarding)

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
atPhase("path-11616", 191103)
rows = list(now)
assert(rows[1].seconds == 31 and rows[2].seconds == 31)
assert(rows[1].boarding and rows[2].boarding and rows[1].key < rows[2].key)
assert(rows[1].origin == "Feathermoon Stronghold")

-- All eleven routes, including the three one-way legs of the shared circuit.
for id in pairs(ns.Paths) do atPhase(id, 0) end
local seen, last, alliance, horde = {}, 0, 0, 0
rows = list(now)
assert(#rows == 23)
for _, row in ipairs(rows) do
    assert(not seen[row.key] and row.seconds >= last and row.seconds > 0)
    seen[row.key], last = row.destination, row.seconds
    local stop = ns.Standalone.Stop(row.key)
    assert(stop.path == row.path and stop.stop.name == row.origin)
    assert(row.seconds == math.ceil(stop.stop.departure / 1000))
    if row.faction == "Alliance" then alliance = alliance + 1 end
    if row.faction == "Horde" then horde = horde + 1 end
    assert(row.kind == (row.path == "path-11398" and "airship" or row.faction == "Horde" and "zeppelin" or "boat"))
end
assert(alliance == 13 and horde == 6)
assert(seen["airship-zephras-dalaran:a"] == "Dalaran")
assert(seen["airship-zephras-dalaran:b"] == "Zephras Isle")
assert(seen["boat-menethil-southshore:a"] == "Southshore")
assert(seen["boat-southshore-auberdine:a"] == "Auberdine")
assert(seen["boat-auberdine-menethil:a"] == "Menethil Harbor")
