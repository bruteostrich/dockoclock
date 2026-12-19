-- Exercise the live message decoder and Voyager event bridge with a ferry
-- whose true circuit is 150 ms longer than the shared VYF1 timetable.
local ns = ...
local ledger, sync = ns.Ledger, ns.Sync
local id, service = "path-241", "boat-bootybay-ratchet"
local base, actual, depart = 350818.0, 350968.0, 126887
local first = math.floor(1797350400000.0 / base) * base + 72000 + depart
local now, guild
function GetServerTime() return now end
function UnitFullName() return "Captain", "Harbor" end
function IsInGuild() return true end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, wire, channel)
        if prefix == "VYF1" and channel == "GUILD" then guild = wire end
        return 0
    end,
}

-- Twenty circuits move the phase by exactly three seconds, well inside
-- the old five-second agreement threshold. Observe on the deck as usual.
local function ratchet(n)
    local event = first + n * 20 * actual
    now = math.floor(event / 1000) + 11
    return math.floor((event - depart) % base / 1000 + 0.5)
end
local function samples()
    local record = ledger.Get(id)
    local model = record and record.calibration
    return model and #model.samples or 0
end
local function learned()
    local record = assert(ledger.Get(id))
    local model = assert(record.calibration)
    assert(model.base == 350822.35 and ns.Paths[id].period == model.base and ns.Paths[id].vyf.period == base)
    assert(model.period and math.abs(model.period - actual) < 1, "missed the measured drift")
    return record
end
local function report(offset, hash, ttl, channel, age, sender)
    local wire = string.format("~RS|ttl=%d|d=241:%d:%d:%s", ttl, offset, age or 0, hash)
    return sync.Receive("VYF1", wire, channel or "GUILD", sender or "Crew-Harbor")
end

-- Get this character's actual outgoing origin, then feed it back through
-- a different sender. Even a trusted channel can echo our own sighting.
ratchet(0)
ledger.Open({}, "Harbor")
assert(sync.Start() and ledger.Observe("path-302", 27000))
sync.Publish("path-302")
local own = assert(guild:match(":0:(%x%x%x%x)$"))
for i, case in ipairs({
    { own, 0 }, { "0000", 0 }, { "abcd+1234", 0 },
    { "a123", 1 }, { "b456", 2 }, { "c789", 3, "YELL" },
}) do
    ledger.Open({}, "Harbor")
    assert(report(ratchet(i), case[1], case[2], case[3]))
    assert(samples() == 0, "echo, relay or tentative report taught the clock")
end

-- Two public witnesses can confirm one observation. If the newest
-- timestamp belongs to a relay, the older vote cannot make it trainable.
for _, hops in ipairs({ 2, 3 }) do
    ledger.Open({}, "Harbor")
    local phase = ratchet(6)
    now = now + hops
    assert(report(phase, "f123", hops, "YELL", 1))
    assert(not ledger.Get(id).verified and samples() == 0)
    assert(report(phase, "a456", 3, "YELL", 2, "Rider-Harbor"))
    assert(ledger.Get(id).verified and ledger.Get(id).seenAt == now - 1)
    assert(samples() == (hops == 3 and 1 or 0))
end

local saved = {}
for i, hash in ipairs({ "aa01", "bb02", "cc03" }) do
    ledger.Open(saved, "Harbor")
    local phase = ratchet(i + 6)
    local wire = string.format("~RS|ttl=0|rs=NORMAL|d=241:%d:0:%s", phase, hash)
    if i == 2 then
        assert(report(phase, hash, 0, "GUILD"))
    else
        assert(sync.ReceiveFriend("VYF1", wire, 400 + i))
    end
    assert(samples() == i, "lost a trusted observation across reload")
    local localOffset = (first + (i + 6) * 20 * actual - 126858) % 350822.35
    assert(math.abs(ledger.Get(id).epochMs - localOffset) < 0.01, "failed to apply a small phase correction")
    now = now + 2
    report(phase, hash, 0, "GUILD", 2)
    assert(samples() == i, "counted the same ride over two channels")
end
local function checkPrivacy(data)
    for k, v in pairs(data) do
        if type(v) == "table" then checkPrivacy(v) end
        for _, field in ipairs({ k, v }) do
            if type(field) == "string" then
                assert(not field:find("Crew") and not field:find("bnet:"))
                assert(field ~= "aa01" and field ~= "bb02" and field ~= "cc03")
            end
        end
    end
end
checkPrivacy(saved)
learned()

-- A newly observed ride must still publish the original phase and age,
-- without a learned period or an alternate clock on the wire.
local phase = ratchet(10)
assert(ledger.Observe(id, first + 200 * actual - 126858))
learned()
guild = nil
sync.Publish(id)
assert(guild == string.format("~RS|ttl=0|d=241:%d:0:%s", phase, own))

-- With Voyager installed, only FT_CALIBRATED proves a local observation.
-- A tier-one snapshot can be a cached sighting or a remote refresh.
sync.Enabled(false)
local callbacks, state = {}, nil
local api = {}
function api:GetAPIVersion() return 1 end
function api:GetAllServices()
    return { { id = service, kind = "boat", from = "Booty Bay", to = "Ratchet", oneWay = false } }
end
function api:GetLocalDepartures()
    return { { id = service, side = "b", kind = "boat", distanceYards = 10 } }
end
function api:GetNextArrival() return 120, 180, true, 1, id, 11 end
function api:GetRouteState(path) if path == id then return state end end
function api:RegisterCallback(event, fn) callbacks[event] = fn end
VoyagerForeverAPI = api
local function snapshot(n, age, tier, verified)
    local phase = ratchet(n)
    state = { routeId = id, periodMs = base, epochMs = phase * 1000, seenAt = now,
        trustTier = tier, verified = verified }
    now = now + age
end
local function fire(event) callbacks[event](event, id) end
ledger.Open({}, "Voyager")
snapshot(11, 0, 1, true)
assert(ns.Voyager.Connect(function() end))
assert(ledger.Get(id).source == "voyager" and samples() == 0)
snapshot(12, 0, 1, true)
fire("FT_TIMETABLE_UPDATED")
assert(samples() == 0)
for i, case in ipairs({ { 31, 1, true }, { 0, 2, true }, { 0, 1, false } }) do
    ledger.Open({}, "Voyager")
    snapshot(i + 12, case[1], case[2], case[3])
    fire("FT_CALIBRATED")
    assert(samples() == 0, "stale or untrusted callback trained the model")
end
ledger.Open({}, "Voyager")
for i = 1, 3 do
    snapshot(i + 15, 0, 1, true)
    fire("FT_CALIBRATED")
    fire("FT_TIMETABLE_UPDATED")
    fire("FT_CALIBRATED")
    ns.Voyager.RefreshRoutes()
    assert(samples() == i, "Voyager callback pair must count once")
end
local record = learned()
local key = service .. ":b"
local row = assert(ns.Voyager.Read({}, 100)[key])
local arrival = ns.Standalone.Predict(key, record, now)
assert(arrival ~= 120 and row.state.seconds == arrival, "Voyager displaced the learned clock")

-- Twenty circuits later the old timetable would have sent the boat away.
-- Check the board against the simulated departure, independently of Predict.
local nextTrip = first + 19 * 20 * actual
now = math.floor(nextTrip / 1000) - 1
row = assert(ns.Voyager.Read({}, 7100)[key])
assert(row.state.phase == "boarding" and row.state.seconds == math.ceil((nextTrip - now * 1000.0) / 1000))
