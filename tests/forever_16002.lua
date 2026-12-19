-- Both clients run the same addon. GetBuildInfo must select the timetable
-- before the station, map and observer take their references to the stops.
local original, loadAddon = ...
local now, interface = 1797350400, 16001
local packets = {}
function GetServerTime() return now end
function GetBuildInfo()
    if interface == 16001 then return "1.60.1", "71542", "", interface end
    return "1.60.2", "71567", "", interface
end
function UnitFullName() return "Deckhand", "Harbor" end
function IsInGuild() return true end
function GetUnitSpeed() return 0 end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function() end } end
SlashCmdList = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, wire, channel)
        assert(prefix == "VYF1" and channel == "GUILD")
        packets[#packets + 1] = wire
        return 0
    end,
}
local live = loadAddon()
interface = 16002
local ptr = loadAddon()
local ferries = {
    ["path-11616"] = { transit = 11, period = 247514.02, live = 246634.89,
        { 6542.34, 941.60, 34647 }, { -8646.77, 1345.70, 162494 } },
    ["path-293"] = { transit = 7, period = 317695.15, live = 316102.83,
        { 8533.86, 1018.19, 42223 }, { 6594.64, 768.43, 207620 } },
}
local function key(stop) return stop.id .. ":" .. stop.side end
local function departure(epoch, edge, period)
    return now * 1000.0 - (now * 1000.0 - epoch - edge) % period
end
local count = 0
for id, path in pairs(ptr.Paths) do
    count = count + 1
    local old, expected = live.Paths[id], ferries[id]
    assert(original.Paths[id].period == old.period and not old.revised)
    local clock = ptr.ServerClock.Get(id)
    assert(clock.period == path.period and not clock.verified)
    if expected then
        assert(old.period == expected.live and path.period == expected.period and path.revised)
        assert(not clock.uncertainty and live.ServerClock.Get(id).uncertainty == 4)
    else
        assert(not path.revised and path.period == old.period)
    end
    assert(path.vyf.period == old.vyf.period)
    for i, pier in ipairs(path.stops) do
        assert(key(pier) == key(old.stops[i]) and ptr.Standalone.Stop(key(pier)).stop == pier)
        assert(path.vyf.stops[i].departure == old.vyf.stops[i].departure)
        if expected then
            local data = expected[i]
            assert(pier.dockX == data[1] and pier.dockY == data[2])
            assert(pier.arrival == data[3] and pier.departure == pier.arrival + 60000)
            local a, d = ptr.Standalone.Countdown(path, pier, 0, pier.arrival / 1000)
            assert(a == 0 and d == 60)
        else
            for field, value in pairs(old.stops[i]) do assert(pier[field] == value, id) end
        end
    end
end
assert(count == 12 and ptr.Paths["path-11457"].period == 378500)
assert(#ptr.Departures.List(now) == 25 and #ptr.Departures.List(now, false, true) == 25)
-- The captain follows the physical ship, not a single departure. Check
-- every port edge on both clients, including the three-stop route and
-- Feathermoon's boarding window across the start of the next cycle.
for _, client in ipairs({ live, ptr }) do
    local clock = client.Standalone
    local get = clock.Record
    local record = { source = "local", epochMs = 0, verified = true }
    clock.Record = function() return record end
    for id, path in pairs(client.Paths) do
        for i, pier in ipairs(path.stops) do
            local dest = path.stops[i % #path.stops + 1]
            local dock = clock.CaptainRow(id, 0, pier.arrival/1000)
            assert(dock.captain and dock.destination == dest.name and dock.dockKey == key(pier))
            assert(dock.faction == path.faction and dock.state.phase == "boarding" and dock.state.text:find("Leaves in"))
            local trip = clock.CaptainRow(id, 0, pier.departure/1000)
            assert(trip.destination == dest.name and not trip.dockKey and trip.state.phase == "waiting")
            assert(trip.state.seconds == math.ceil(((dest.arrival - pier.departure) % path.period) / 1000))
        end
    end
    clock.Record = function() end
    assert(clock.CaptainRow("path-293", 0, now).state.phase == "unknown")
    clock.Record = get
end
-- Repeat the existing simulated deck observations with the new headings.
assert(loadfile("tests/observer.lua"))(ptr)
function issecretvalue() return false end

local db, realm = {}, "Harbor"
live.Ledger.Open(db, realm)
local unaffected = "path-11167"
assert(live.Ledger.Observe(unaffected, 1000))
local same = live.Ledger.Get(unaffected)
local old, nautic = {}, {}
for id, expected in pairs(ferries) do
    local route = live.Paths[id]
    local event = (now - 11) * 1000.0
    -- Exercise an unversioned 0.5.0 sighting and a 0.5.1 sighting with history.
    if expected.transit == 11 then
        assert(live.Ledger.Observe(id, event - route.stops[1].departure))
    else
        db[realm][id] = { source = "local", verified = true, seenAt = now, tier = 1,
            epochMs = (event - route.vyf.stops[1].departure) % route.vyf.period }
    end
    old[id] = db[realm][id]
    nautic[id] = { source = "Nauticus", verified = false, seenAt = now, epochMs = event,
        period = ptr.NauticRoutes[expected.transit].period, transit = expected.transit, boots = 0, swaps = 0 }
end
DockOClockNauticus = { [realm] = nautic }
now = now + 5
ptr.Ledger.Open(db, realm)
ptr.Nauticus.Start(realm)
assert(ptr.Sync.Start() and ptr.Ledger.Get(unaffected) == same)
for id in pairs(ferries) do
    assert(not ptr.Ledger.Get(id) and db[realm][id] == old[id])
    assert(not ptr.Nauticus.Get(id) and nautic[id])
    assert(ptr.Standalone.Record(id) == ptr.ServerClock.Get(id))
    ptr.Sync.Publish(id)
    assert(not ptr.Sync.Receive("VYF1", "~RS|ttl=0|d=" .. id:sub(6) .. ":12:10:abcd", "GUILD", id))
end
assert(#packets == 0 and old["path-293"].periodMs == nil)
assert(old["path-11616"].calibration.base == 246634.89)

-- A stale Voyager login snapshot or bare countdown must not replace the
-- new estimate. A fresh calibration uses the unchanged wire timetable.
local sw = "path-11616"
local route, pier = ptr.Paths[sw], ptr.Paths[sw].stops[2]
local observation = { routeId = sw, trustTier = 1, verified = true,
    periodMs = route.vyf.period, epochMs = 10000, seenAt = now - 1 }
local api = {}
function api:GetAPIVersion() return 1 end
function api:GetAllServices()
    return {{ id = pier.id, kind = "boat", from = "Stormwind Harbor", to = "Auberdine" }}
end
function api:GetRouteState(id) if id == sw then return observation end end
function api:GetNextArrival() return 0, 8, true, 1, sw, 1 end
function api:GetLocalDepartures()
    return {{ id = pier.id, side = pier.side, kind = "boat", distanceYards = 2 }}
end
function api:RegisterCallback(event, fn) self[event] = fn end
VoyagerForeverAPI = api
assert(ptr.Voyager.Connect(function() end))
local row = ptr.Voyager.Read({}, 1)[key(pier)]
assert(row.state.unconfirmed and row.record.source == "Server clock" and not ptr.Ledger.Get(sw))
now = now + 20
observation.seenAt = now
observation.epochMs = ((now - 11) * 1000.0 - route.vyf.stops[2].departure) % route.vyf.period
api.FT_CALIBRATED("FT_CALIBRATED", sw)
local first = assert(ptr.Ledger.Get(sw))
assert(first.source == "voyager" and first.verified and #first.calibration.samples == 1)
assert(first.calibration.samples[1].edge == 2 and first.calibration.base == route.period)
assert(ptr.Voyager.Read({}, 2)[key(pier)].record == first)
VoyagerForeverAPI = nil

-- New observations must survive reloading, encode as VYF1 at either
-- pier and decode to within half a second for a second 16002 client.
local received = loadAddon()
local other = {}
received.Ledger.Open(other, realm)
assert(received.Sync.Start())
for id in pairs(ferries) do
    local path = ptr.Paths[id]
    for i, stop in ipairs(path.stops) do
        now = now + 300
        local event = (now - 11) * 1000.0
        local stamp = event - stop.departure
        local start = #packets
        assert(ptr.Ledger.Observe(id, stamp))
        ptr.Sync.Publish(id)
        assert(#packets == start + 1)
        local packet = packets[#packets]
        local seconds = tonumber(packet:match(id:sub(6) .. ":(%d+):0:"))
        local expected = (event - path.vyf.stops[i].departure) % path.vyf.period
        assert(seconds == math.floor(expected / 1000 + 0.5))
        received.Ledger.Open({}, realm)
        assert(received.Sync.Receive("VYF1", packet, "GUILD", "Other-Realm"))
        local peer = assert(received.Ledger.Get(id))
        assert(peer.verified and peer.periodMs == path.period and peer.source == "peer")
        assert(math.abs(departure(peer.epochMs, stop.departure, path.period) - event) <= 501)
    end
    local ride = ptr.Ledger.Get(id)
    assert(ride.source == "local" and ride.verified and ride.calibration.base == path.period)
    for _ = 1, 2 do
        now = now + 10
        ptr.Ledger.Open(db, realm)
        assert(ptr.Ledger.Get(id) == ride and db[realm][id] == old[id])
    end
end
-- The first-login cutoff must not reset on later logins. Older live
-- clients still recognize their original history and Nauticus caches.
local localRide = ptr.Ledger.Get(sw)
local reader = loadAddon()
reader.Ledger.Open(other, realm)
assert(reader.Ledger.Import(sw, localRide.epochMs, localRide.seenAt, 1, true))
assert(reader.Ledger.Get(sw).seenAt == localRide.seenAt)
live.Ledger.Open(db, realm)
live.Nauticus.Start(realm)
for id in pairs(ferries) do
    assert(live.Ledger.Get(id) == old[id] and old[id].periodMs == live.Paths[id].period)
    assert(live.Nauticus.Get(id) == nautic[id])
end
assert(live.Ledger.Get(unaffected) == same)
ptr.Ledger.Open(db, realm)
assert(ptr.Ledger.Get(sw) == localRide)

-- Exercise drift in both directions and clock rollover using the revised
-- periods and the separate saved records on the new client.
assert(loadfile("tests/calibration.lua"))(ptr)
