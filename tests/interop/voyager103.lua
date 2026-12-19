-- Optional test against an unmodified Voyager source checkout. The two
-- clients share only a clock and a mailbox. No actual WoW messages leave.
local ns, _, root = ...
local seconds, mailbox, jobs = 1797350400.0, {}, {}
local function noop() end
function GetServerTime() return seconds end
function GetTime() return seconds - 1797300000 end
function IsInGuild() return true end
function UnitFullName() return "Rider", "Realm" end
function UnitPosition() return -14298, 539, 0, 0 end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return 0 end }
function C_ChatInfo.IsSendableAddonMessageType(channel) return channel == "YELL" end
function C_ChatInfo.SendAddonMessage(prefix, payload, channel)
    assert(prefix == "VYF1")
    mailbox[channel] = payload
    return 0
end
C_Timer = {}
function C_Timer.After(delay, task)
    jobs[#jobs + 1] = { at = seconds + delay, task = task }
    return {}
end
C_Timer.NewTimer = C_Timer.After
local function advance(t)
    seconds = seconds + t
    for i = #jobs, 1, -1 do
        if jobs[i].at <= seconds then table.remove(jobs, i).task() end
    end
end

local events, db = {}, {}
local vf = { Database = {}, L = {}, version = "1.0.3", Emit = noop, On = noop }
function vf:RegisterGameEvent(event, fn) events[event] = fn end
function vf:GetPlayerFullName() return "Sailor-Realm" end
function vf:GetRulesetKey() return "NORMAL" end
function vf:ShortName(name) return name:match("^[^-]+") end
function vf:Hash4() return "1024" end
function vf:Hash6() return "012345" end
function vf.Database:GetSighting(id) return db[id] end
function vf.Database:GetSightingsTable() return db end
function vf.Database:SaveSighting(id, epoch, seenAt, tier, verified, hash)
    db[id] = { epochMs = epoch, seenAt = seenAt, tier = tier, verified = verified, oHash4 = hash }
end
vf.Database.MarkGossipSeen, vf.Database.HasGossipSeen = noop, noop
local env = {
    ipairs = ipairs, pairs = pairs, pcall = pcall, type = type, rawget = rawget, tostring = tostring,
    tonumber = tonumber, select = select, math = math, table = table, string = string,
    GetTime = GetTime, GetServerTime = GetServerTime, IsInGuild = IsInGuild,
    UnitPosition = UnitPosition, C_Timer = C_Timer, C_ChatInfo = C_ChatInfo,
}
env._G = env
env.math.atan2 = math.atan2 or math.atan -- Fengari uses Lua 5.3's two-argument atan.
for _, name in ipairs({ "Data/TransportRoutes", "Core/TransitEngine", "Core/PublicAPI",
                          "Core/Codec", "Core/GossipEngine" }) do
    assert(loadfile(root .. "/" .. name .. ".lua", "t", env))("VoyagerForever", vf)
end
events.PLAYER_LOGIN()
jobs = {} -- Ignore the startup probe. Issue explicit requests below.
local function toVoyager(channel)
    events.CHAT_MSG_ADDON("VYF1", assert(mailbox[channel]), channel, "Rider-Realm")
    mailbox = {}
end
local function fromVoyager(channel)
    ns.Sync.Receive("VYF1", assert(mailbox[channel]), channel, "Sailor-Realm")
    mailbox = {}
end
local function closePhase(actual, expected, period)
    local delta = (actual - expected) % period
    assert(math.min(delta, period - delta) <= 500.01)
end
local boat, tower = "path-241", "path-302"
ns.Ledger.Open({}, "Realm")
assert(ns.Sync.Start())
local leftRatchet = (seconds - 11) * 1000.0
assert(ns.Ledger.Observe(boat, leftRatchet - 126858))
ns.Sync.Publish(boat)
toVoyager("GUILD")
assert(db[boat].verified and db[boat].tier == 2)
closePhase(db[boat].epochMs, leftRatchet - 126887, 350818)

-- The VYF1 clock should match Voyager within one second at every stop.
-- Corrected routes have an independent clock for local display.
local hordeSky = "path-11457"
local comparisons = 0
for id, path in pairs(ns.Paths) do
    local actual = assert(vf.Data.TransitRoutes[id])
    local wire = assert(path.vyf, id)
    if id == hordeSky then assert(wire.period == 320417 and path.period == 378500) end
    if id == "path-11616" then assert(wire.period == 247081 and path.period == 246634.89) end
    assert(actual.period == wire.period and actual.kind == path.kind)
    db[id] = db[id] or { epochMs = 24000, seenAt = seconds, verified = true }
    for i, stop in ipairs(path.stops) do
        local measured, timing = actual.stops[i], wire.stops[i]
        assert(timing.arrival == measured[1] and timing.departure == measured[2])
        assert(stop.map == measured[3] and stop.dockX == measured[4] and stop.dockY == measured[5])
        local service = assert(vf.Data.TransitServices[stop.id])
        assert(service.routes[1].route == id and service.routes[1][stop.side][1] == i)
        for _, offset in ipairs({ 0, 40, 120, 200, 360 }) do
            advance(offset)
            local a, d, timed, tier, route = env.VoyagerForeverAPI:GetNextArrival(stop.id, stop.side)
            local b, e = ns.Standalone.Countdown(wire, timing, db[id].epochMs, seconds)
            assert(timed and route == id and math.abs(a-b) <= 1 and math.abs(d-e) <= 1, id)
            comparisons = comparisons + 1
        end
    end
end
assert(comparisons == 125)

-- Voyager's real local calibration -> guild packet -> Dock O'Clock.
db, mailbox, jobs = {}, {}, {}
local leftOrgrimmar = (seconds - 11) * 1000.0
local towerEpoch = (leftOrgrimmar - 109793) % 356284
vf.Gossip:OnLocalCalibration(tower, towerEpoch, seconds)
advance(8)
fromVoyager("GUILD")
assert(ns.Ledger.Get(tower).verified)
closePhase(ns.Ledger.Get(tower).epochMs, leftOrgrimmar - 109775, 356287.20)

-- Dock O'Clock requests all missing routes and consumes Voyager's reply.
ns.Ledger.Open({}, "Realm")
advance(200)
mailbox = {}
ns.Sync.Request(tower)
advance(1)
toVoyager("GUILD")
advance(5)
fromVoyager("GUILD")
closePhase(ns.Ledger.Get(tower).epochMs, leftOrgrimmar - 109775, 356287.20)

-- Voyager asks for missing routes, including the directly observed boat.
advance(10)
local leftBay = (seconds - 11) * 1000.0
assert(ns.Ledger.Observe(boat, leftBay - 293731))
vf.Gossip:MaybeRequestStale()
fromVoyager("GUILD")
advance(5)
toVoyager("GUILD")
assert(db[boat] and db[boat].verified)
closePhase(db[boat].epochMs, leftBay - 293768, 350818)

-- Nearby, unaffiliated riders exchange estimates without a guild.
-- Dock O'Clock relays Voyager's verified guild reply publicly, as Voyager
-- does, which occupies its own public slot for three minutes.
advance(250)
local relayed = assert(mailbox.YELL:match("^~RS|ttl=2|d=302:(%d+):"))
assert(tonumber(relayed) == math.floor(towerEpoch / 1000 + 0.5))
advance(181)
mailbox = {}
local public = "path-293"
local leftVillage = (seconds - 11) * 1000.0
assert(ns.Ledger.Observe(public, leftVillage - 102033))
ns.Sync.Publish(public)
toVoyager("YELL")
assert(db[public] and not db[public].verified)
closePhase(db[public].epochMs, leftVillage - 101875, 316251)
advance(181) -- Voyager's prior relay occupies its public slot for three minutes.
local circuit = "path-11167"
local leftSouthshore = (seconds - 11) * 1000.0
vf.Gossip:OnLocalCalibration(circuit, (leftSouthshore - 305621) % 486155, seconds)
advance(26)
assert(mailbox.YELL:find("|x=", 1, true))
fromVoyager("YELL")
assert(not ns.Ledger.Get(circuit).verified)
closePhase(ns.Ledger.Get(circuit).epochMs, leftSouthshore - 305665, 486207.14)

-- Exchange fresh rides through the real Voyager Battle.net message handler.
-- Both clients expose just one WoW friend. IDs are local to this simulation.
advance(200)
mailbox, jobs = {}, {}
local function friendAPI(id, receiver)
    return {
        GetFriendAccountInfo = function(i)
            assert(i == 1)
            return { gameAccountInfo = { gameAccountID = id, clientProgram = "WoW", isOnline = true } }
        end,
        SendGameData = function(target, prefix, payload)
            assert(target == id and prefix == "VYF1")
            mailbox[receiver] = payload
            return true
        end,
    }
end
function BNGetNumFriends() return 1 end
env.BNGetNumFriends = BNGetNumFriends
C_BattleNet = friendAPI(42, "Sailor")
env.C_BattleNet = friendAPI(73, "Rider")
local outbound, inbound = "path-292", "path-301"
local leftMenethil = (seconds - 11) * 1000.0
assert(ns.Ledger.Observe(outbound, leftMenethil - 114307))
ns.Sync.Publish(outbound)
local sighting = assert(mailbox.Sailor)
events.BN_CHAT_MSG_ADDON("VYF1", sighting:gsub("NORMAL", "PVP"), "WHISPER", 73)
assert(not db[outbound], "Voyager must ignore a different ruleset")
advance(2)
events.BN_CHAT_MSG_ADDON("VYF1", sighting, "WHISPER", 73)
local received = assert(db[outbound])
assert(received.verified and received.tier == 2)
closePhase(received.epochMs, leftMenethil - 114325, 329313)
local leftUndercity = (seconds - 11) * 1000.0
vf.Gossip:OnLocalCalibration(inbound, (leftUndercity - 290907) % 333044, seconds)
assert(ns.Sync.ReceiveFriend("VYF1", assert(mailbox.Rider), 42))
received = assert(ns.Ledger.Get(inbound))
assert(received.verified and received.tier == 2)
closePhase(received.epochMs, leftUndercity - 293155, 335297.20)

-- A Voyager rider reports 11s after leaving Zephras. The wire rounds
-- offsets to seconds, so allow half a second across either cycle boundary.
do
    advance(5)
    mailbox = {}
    local departed = (seconds - 11) * 1000.0
    vf.Gossip:OnLocalCalibration(hordeSky, (departed - 252208) % 320417, seconds)
    assert(ns.Sync.ReceiveFriend("VYF1", assert(mailbox.Rider), 42))
    local report = assert(ns.Ledger.Get(hordeSky))
    assert(report.source == "peer" and report.verified and report.seenAt == seconds)
    closePhase(report.epochMs, departed - 223390, 378500)

    -- In the opposite direction a fresh Voyager recipient must see the
    -- original VYF1 departure offset for Mulgore.
    advance(215)
    mailbox, db[hordeSky] = {}, nil
    departed = (seconds - 11) * 1000.0
    assert(ns.Ledger.Observe(hordeSky, departed - 60295))
    ns.Sync.Publish(hordeSky)
    events.BN_CHAT_MSG_ADDON("VYF1", assert(mailbox.Sailor), "WHISPER", 73)
    local sighting = assert(db[hordeSky])
    assert(sighting.verified and sighting.seenAt == seconds)
    closePhase(sighting.epochMs, departed - 138436, 320417)

    -- All eleven fractional schedules still exchange whole-second offsets
    -- on Voyager's clock. Use fresh recipients for both directions.
    ns.Ledger.Open({}, "Exchange")
    for _, ship in ipairs({"path-11616", "path-11167", "path-11391", "path-11398", "path-293", "path-301",
                           "path-241", "path-285", "path-292", "path-302", "path-303"}) do
        local path = ns.Paths[ship]
        local legacy = path.vyf
        advance(215)
        mailbox, db[ship] = {}, nil
        departed = (seconds - 11) * 1000.0
        vf.Gossip:OnLocalCalibration(ship, (departed - legacy.stops[2].departure) % legacy.period, seconds)
        assert(ns.Sync.ReceiveFriend("VYF1", assert(mailbox.Rider), 42), ship)
        report = assert(ns.Ledger.Get(ship))
        assert(report.verified and report.source == "peer" and report.periodMs == path.period, ship)
        closePhase(report.epochMs, departed - path.stops[2].departure, path.period)
        advance(215)
        mailbox, db[ship] = {}, nil
        departed = (seconds - 11) * 1000.0
        assert(ns.Ledger.Observe(ship, departed - path.stops[1].departure))
        ns.Sync.Publish(ship)
        events.BN_CHAT_MSG_ADDON("VYF1", assert(mailbox.Sailor), "WHISPER", 73)
        sighting = assert(db[ship], ship)
        assert(sighting.verified and sighting.seenAt == seconds)
        closePhase(sighting.epochMs, departed - legacy.stops[1].departure, legacy.period)
    end
end

-- Keep the measured route even after Voyager drops its sighting. Only the
-- proximity rows are synthetic here. Actual GetNextArrival returns untimed
-- numbers when its database is empty, which must never become the clock.
local saved, side = {}, "a"
local service = "boat-bootybay-ratchet"
local provider = env.VoyagerForeverAPI
VoyagerForeverAPI = setmetatable({ GetLocalDepartures = function()
    return { { id = service, kind = "boat", side = side, distanceYards = 20 } }
end }, { __index = provider })
local observedAt = seconds
local departedBay = (observedAt - 11) * 1000.0
db = { [boat] = { epochMs = (departedBay - 293768) % 350818, seenAt = seconds, tier = 1, verified = true } }
ns.Ledger.Open(saved, "Realm")
assert(ns.Voyager.Connect(noop))
assert(saved.Realm[boat].source == "voyager" and saved.Realm[boat].seenAt == observedAt)
assert(saved.Realm[boat].periodMs == 350822.35)
assert(math.abs(saved.Realm[boat].epochMs - (departedBay - 293731) % 350822.35) < 0.01)
local live = ns.Voyager.Read({}, GetTime())[service .. ":a"]
assert(live.record == saved.Realm[boat] and live.state.seconds)
db = {}
seconds = seconds + 86400
ns.Ledger.Open(saved, "Realm")
for _, pier in ipairs(ns.Paths[boat].stops) do
    side = pier.side
    local _, _, timed = provider:GetNextArrival(service, side)
    assert(timed == false)
    local active = ns.Voyager.Read({}, GetTime())
    local result = active[service .. ":" .. side].state
    local a, d = ns.Standalone.Countdown(ns.Paths[boat], pier, departedBay - 293731, seconds)
    assert(result.seconds == (a > 0 and a or d) and not result.unconfirmed)
    assert(result.age == seconds - observedAt and not result.text:find("~"))
end
ns.Ledger.Open(saved, "AnotherRealm")
local fallback = assert(ns.Voyager.Read({}, GetTime())[service .. ":a"])
assert(fallback.state.unconfirmed and fallback.record.source == "Server clock")
local arrival, departure = ns.Standalone.Predict(service .. ":a", ns.ServerClock.Get(boat), seconds)
assert(fallback.state.seconds == (arrival > 0 and arrival or departure) and not next(saved.AnotherRealm))

-- The three ships share one attendant, but three different physical clocks.
-- Only the Stormwind crossing has to fall back to a previous observation.
function UnitPosition() return 6494.53, 801.78, 0, 1 end
function VoyagerForeverAPI:GetLocalDepartures()
    return {
        { id = "boat-auberdine-ruttheran", side = "a", kind = "boat", distanceYards = 108.3 },
        { id = "boat-stormwind-auberdine", side = "b", kind = "boat", distanceYards = 150.4 },
        { id = "boat-auberdine-menethil", side = "a", kind = "boat", distanceYards = 90.9 },
    }
end
assert(ns.Ledger.Observe("path-11616", 50000))
seconds = seconds + 7 * 86400
db["path-11167"] = { epochMs = 145000, seenAt = seconds, tier = 1, verified = true }
db["path-293"] = { epochMs = 76000, seenAt = seconds, tier = 2, verified = true }
local hub = ns.Voyager.Read({}, GetTime())
local routes = { "path-11167", "path-11616", "path-293" }
local titles = { "Menethil Harbor", "Stormwind Harbor", "Rut'theran Village" }
for i, key in ipairs(ns.Routes.BoardKeys(12656)) do
    local row = assert(hub[key])
    assert(row.destination == titles[i] and row.state.routeId == routes[i] and row.state.seconds)
    assert(row.state.age == (i == 2 and 7 * 86400 or 0))
end

-- The two Menethil piers and the return ship from Theramore.
db["path-292"] = { epochMs = 66000, seenAt = seconds, tier = 1, verified = true }
for _, entry in ipairs({
    {12657, "boat-menethil-southshore", "a", "Southshore", "path-11167"},
    {12658, "boat-menethil-theramore", "a", "Theramore", "path-292"},
    {12716, "boat-menethil-theramore", "b", "Menethil Harbor", "path-292"},
}) do
    function VoyagerForeverAPI:GetLocalDepartures()
        return { { id = entry[2], side = entry[3], kind = "boat", distanceYards = 27 } }
    end
    local row = assert(ns.Voyager.Read({}, GetTime())[ns.Routes.ByCreature[entry[1]]])
    assert(row.destination == entry[4] and row.state.routeId == entry[5] and row.state.seconds)
end

-- Both real services name their separate island docks Valanaar Skydocks.
local leftDalaran = (seconds - 11) * 1000.0
db["path-11398"] = { epochMs = (leftDalaran - 145125) % 358672, seenAt = seconds, tier = 2, verified = true }
local leftIsland = (seconds - 11) * 1000.0
db[hordeSky] = { epochMs = (leftIsland - 252208) % 320417, seenAt = seconds, tier = 2, verified = true }
for _, entry in ipairs({
    {256306, "airship-zephras-dalaran", "b", "Zephras Isle", "path-11398"},
    {275269, "airship-zephras-dalaran", "a", "Dalaran", "path-11398"},
    {275270, "airship-zephras-mulgore", "a", "Mulgore", hordeSky},
    {262502, "airship-zephras-mulgore", "b", "Zephras Isle", hordeSky},
}) do
    local npc, sky, direction, destination, path = entry[1], entry[2], entry[3], entry[4], entry[5]
    local key = assert(ns.Routes.ByCreature[npc])
    assert(key == sky .. ":" .. direction)
    function VoyagerForeverAPI:GetLocalDepartures()
        return { { id = sky, side = direction, kind = "airship", distanceYards = 25 } }
    end
    local row = assert(ns.Voyager.Read({}, GetTime())[key])
    assert(row.destination == destination and row.state.routeId == path and row.state.seconds)
    local record = assert(ns.Ledger.Get(path))
    if path == hordeSky then
        assert(record.source == "voyager" and record.epochMs == (leftIsland - 223390) % 378500)
        assert(row.record == record and row.state.seconds == (direction == "b" and 145 or 308))
        if direction == "b" then
            -- Voyager predicts a different arrival and departure. The
            -- corrected countdown should take priority for both phases.
            local rawArrival, _, timed = provider:GetNextArrival(sky, direction)
            assert(timed and rawArrival ~= row.state.seconds and row.state.phase == "waiting")
            seconds = seconds + 145
            local boarding = ns.Voyager.Read({[key] = row}, GetTime())[key]
            local _, rawDeparture = provider:GetNextArrival(sky, direction)
            assert(boarding.state.phase == "boarding" and boarding.state.seconds == 60)
            assert(rawDeparture ~= boarding.state.seconds)
        end
    else
        assert(record.source == "voyager" and record.periodMs == 358813.10 and row.record == record)
        closePhase(record.epochMs, leftDalaran - 145155, 358813.10)
    end
end

-- Voyager's local list can omit both Horde Skycutter stops on Alliance.
for _, entry in ipairs({
    {275270, 1974.3, 1001.6, 2991, "Mulgore", "a"},
    {262502, -785.3, 369.3, 1, "Zephras Isle", "b"},
}) do
    local npc, x, y, map, destination, side = table.unpack(entry)
    local key = ns.Routes.ByCreature[npc]
    function UnitPosition() return x, y, 0, map end
    function VoyagerForeverAPI:GetLocalDepartures() return {} end
    local visitor = assert(ns.Voyager.Read({}, GetTime())[key])
    assert(visitor.destination == destination and visitor.state.routeId == "path-11457" and visitor.state.seconds)
    function VoyagerForeverAPI:GetLocalDepartures()
        return { { id = "airship-zephras-mulgore", side = side, kind = "airship", statusColor = "cyan", distanceYards = 4 } }
    end
    assert(not ns.Voyager.Read({}, GetTime())[key], "rider received the Skycutter fallback")
end

-- Run Voyager's actual faction filter at Grom'gol. Its public timetable
-- still provides both departure times to an Alliance visitor.
local gx, gy = -12430, 211
function UnitFactionGroup() return "Alliance" end
function UnitPosition() return gx, gy, 0, 0 end
env.UnitPosition, env.UnitFactionGroup = UnitPosition, UnitFactionGroup
VoyagerForeverAPI.GetLocalDepartures = provider.GetLocalDepartures
for _, row in ipairs(VoyagerForeverAPI:GetLocalDepartures()) do
    assert(not row.id:find("gromgol"))
end
local org, uc = ns.Routes.ByCreature[3149], ns.Routes.ByCreature[12137]
db["path-285"] = { epochMs = 24000, seenAt = seconds, tier = 2, verified = true }
db["path-301"] = { epochMs = 41000, seenAt = seconds, tier = 2, verified = true }
local both = ns.Voyager.Read({}, GetTime())
assert(both[org].destination == "Orgrimmar" and both[org].state.seconds)
assert(both[uc].destination == "Undercity" and both[uc].state.seconds)
function VoyagerForeverAPI:GetLocalDepartures()
    return {
        {id = both[org].id, kind = "zeppelin", side = "b", distanceYards = 116},
        {id = both[uc].id, kind = "zeppelin", side = "b", distanceYards = 3, statusColor = "cyan"},
    }
end
assert(not next(ns.Voyager.Read(both, GetTime())))
VoyagerForeverAPI.GetLocalDepartures = provider.GetLocalDepartures
gx = -13000
assert(not next(ns.Voyager.Read(both, GetTime())))

-- Ask Voyager for real local rows at Nessa, well beyond the ship radius.
function UnitPosition() return 8694.07, 950.01, 0, 1 end
env.UnitPosition = UnitPosition
local localRows = VoyagerForeverAPI:GetLocalDepartures()
assert(#localRows == 1 and localRows[1].id == "boat-auberdine-ruttheran" and localRows[1].side == "b")
local village = assert(ns.Voyager.Read({}, GetTime())[ns.Routes.ByCreature[10118]])
assert(village.destination == "Auberdine" and village.side == "b" and village.distanceYards > 170)
assert(village.state.routeId == "path-293" and village.state.seconds)

-- Jadenvis is outside the normal pier radius on the island side.
function UnitPosition() return -4316.84, 3292.65, 0, 1 end
env.UnitPosition = UnitPosition
db["path-303"] = { epochMs = 42000, seenAt = seconds, tier = 1, verified = true }
local ferry = assert(ns.Voyager.Read({}, GetTime())[ns.Routes.ByCreature[3700]])
assert(ferry.side == "a" and ferry.destination == "The Forgotten Coast" and ferry.distanceYards > 115)
assert(not ferry.screenOnly and not ferry.dockOnly and ferry.state.routeId == "path-303" and ferry.state.seconds)
-- The vessel is closer on the north side and farther away inland.
-- Both approaches must use the same pier-end boundary with Voyager.
do
    local key, pierX, pierY = ns.Routes.ByCreature[3700], -4209.4, 3290.6
    local offset = 151
    function UnitPosition() return pierX + offset, pierY, 0, 1 end
    env.UnitPosition = UnitPosition
    assert(not ns.Voyager.Read({}, GetTime())[key])
    offset = 150
    local north = ns.Voyager.Read({}, GetTime())
    assert(north[key].screenOnly and north[key].distanceYards < 150 and north[key].state.seconds)
    offset = 165
    assert(ns.Voyager.Read(north, GetTime())[key].screenOnly)
    offset = 166
    assert(not ns.Voyager.Read(north, GetTime())[key])
    offset = -151
    local inland = ns.Voyager.Read({}, GetTime())
    assert(inland[key].dockOnly and not inland[key].screenOnly)
    offset = -150
    local both = ns.Voyager.Read(inland, GetTime())
    assert(not both[key].dockOnly and both[key].distanceYards > 150)
    offset = -166
    assert(ns.Voyager.Read(both, GetTime())[key].dockOnly)
end

-- The return ferry has an overhead board at Zorbin beyond screen range.
do
    local key = ns.Routes.ByCreature[14637]
    function UnitPosition() return -4378.46, 2327.37, 0, 1 end
    env.UnitPosition = UnitPosition
    local mainland = ns.Voyager.Read({}, GetTime())
    local row = assert(mainland[key])
    assert(row.side == "b" and row.destination == "Feathermoon Stronghold")
    assert(row.dockOnly and not row.screenOnly and row.distanceYards > 115)
    assert(row.state.routeId == "path-303" and row.state.seconds and not mainland[ns.Routes.ByCreature[3700]])
    function UnitPosition() return -4347.8, 2444.4 - 100, 0, 1 end
    env.UnitPosition = UnitPosition
    local both = assert(ns.Voyager.Read(mainland, GetTime())[key])
    assert(not both.dockOnly and not both.screenOnly and both.state.seconds)
end

-- At the north pier Voyager lists both Menethil departures. Only the
-- Theramore screen row should reach this far from the south pier.
vf.L.CIRCUIT_FMT = "%s via %s"
function UnitPosition() return -3720.63, -596.35, 0, 0 end
env.UnitPosition = UnitPosition
local menethil = ns.Voyager.Read({}, GetTime())
local southBoat = assert(menethil[ns.Routes.ByCreature[12658]])
assert(southBoat.screenOnly and southBoat.destination == "Theramore" and southBoat.state.seconds)
assert(southBoat.distanceYards > 180 and southBoat.distanceYards < 190)
assert(not menethil[ns.Routes.ByCreature[12657]].screenOnly)

-- At the opposite ship Don Pompa is 184.87 yards away. Voyager only
-- supplies the 196-yard distance between ships.
function UnitPosition() return -3905.2, -585.8, 0, 0 end
env.UnitPosition = UnitPosition
local opposite = ns.Voyager.Read({}, GetTime())
local northBoat = assert(opposite[ns.Routes.ByCreature[12657]])
assert(northBoat.screenOnly and northBoat.destination == "Southshore" and northBoat.state.seconds)
assert(northBoat.distanceYards == 196)
assert(not opposite[ns.Routes.ByCreature[12658]].screenOnly)

-- Inland at Theramore, Decedra is within 200 yards while the ship is farther away.
for _, yards in ipairs({195, 200}) do
    function UnitPosition() return -4003.48, -4717.20 + yards, 0, 1 end
    env.UnitPosition = UnitPosition
    local row = assert(ns.Voyager.Read({}, GetTime())[ns.Routes.ByCreature[12716]])
    assert(row.screenOnly and row.destination == "Menethil Harbor" and row.distanceYards > 200)
    assert(row.side == "b" and row.state.routeId == "path-292" and row.state.seconds)
end

-- The next leg leaves Southshore. Voyager measures from the vessel,
-- about 40 yards beyond Raul on the approach from town.
local townDistance = 116
function UnitPosition() return -1062.19 + townDistance, -555.41, 0, 0 end
env.UnitPosition = UnitPosition
local raul = ns.Routes.ByCreature[276316]
assert(not ns.Voyager.Read({}, GetTime())[raul])
townDistance = 115
local town = ns.Voyager.Read({}, GetTime())
assert(town[raul].destination == "Auberdine" and town[raul].screenOnly)
assert(town[raul].distanceYards > 150 and town[raul].state.seconds)
townDistance = 130
assert(ns.Voyager.Read(town, GetTime())[raul].screenOnly)
townDistance = 131
assert(not ns.Voyager.Read(town, GetTime())[raul])

-- On the southern approach to Undercity, both platforms are about
-- 150 yards away. Voyager lists them for Horde and omits them for Alliance.
function UnitPosition() return 1910, 265, 0, 0 end
env.UnitPosition = UnitPosition
db["path-302"] = { epochMs = 53000, seenAt = seconds, tier = 2, verified = true }
for _, faction in ipairs({"Horde", "Alliance"}) do
    function UnitFactionGroup() return faction end
    env.UnitFactionGroup = UnitFactionGroup
    local listed = {}
    for _, row in ipairs(VoyagerForeverAPI:GetLocalDepartures()) do
        listed[row.id .. ":" .. row.side] = true
    end
    local departures = ns.Voyager.Read({}, GetTime())
    for npc, destination in pairs({[9566] = "Orgrimmar", [3150] = "Grom'gol"}) do
        local key = ns.Routes.ByCreature[npc]
        assert((listed[key] == true) == (faction == "Horde"))
        local row = assert(departures[key])
        assert(row.screenOnly and row.destination == destination and row.state.seconds)
        assert(row.distanceYards > 145 and row.distanceYards <= 160)
    end
end

-- Approach each Orgrimmar platform from the city, then walk back out.
for _, faction in ipairs({"Horde", "Alliance"}) do
    function UnitFactionGroup() return faction end
    env.UnitFactionGroup = UnitFactionGroup
    for npc, destination in pairs({[9564] = "Undercity", [12136] = "Grom'gol"}) do
        local key, pier = ns.Routes.ByCreature[npc], ns.Routes.BillboardPosition(npc)
        local function approach(yards, previous)
            function UnitPosition() return pier.x + yards, pier.y, 0, pier.map end
            env.UnitPosition = UnitPosition
            return ns.Voyager.Read(previous or {}, GetTime())
        end
        assert(not approach(281)[key])
        local entered = approach(280)
        for _, rows in ipairs({entered, approach(295, entered)}) do
            local row = assert(rows[key], faction .. " to " .. destination)
            assert(row.screenOnly and row.destination == destination and row.state.seconds)
        end
        assert(not approach(296, entered)[key])
    end
end
