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
local vf = { Database = {}, version = "1.0.3", Emit = noop, On = noop }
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
local boat, tower = "path-241", "path-302"
ns.Ledger.Open({}, "Realm")
assert(ns.Sync.Start())
assert(ns.Ledger.Observe(boat, 76000))
ns.Sync.Publish(boat)
toVoyager("GUILD")
assert(db[boat].verified and db[boat].epochMs == 76000 and db[boat].tier == 2)

-- Both sides should show the same stop within one second of rounding.
local stops = 0
for id, path in pairs(ns.Paths) do
    local actual = assert(vf.Data.TransitRoutes[id])
    assert(actual.period == path.period and actual.kind == path.kind)
    db[id] = db[id] or { epochMs = 24000, seenAt = seconds, verified = true }
    for i, stop in ipairs(path.stops) do
        stops = stops + 1
        local measured = actual.stops[i]
        assert(stop.arrival == measured[1] and stop.departure == measured[2])
        assert(stop.map == measured[3] and stop.dockX == measured[4] and stop.dockY == measured[5])
        local service = assert(vf.Data.TransitServices[stop.id])
        assert(service.routes[1].route == id and service.routes[1][stop.side][1] == i)
        for _, offset in ipairs({ 0, 40, 120, 200, 360 }) do
            advance(offset)
            local a, d, timed, tier, route = env.VoyagerForeverAPI:GetNextArrival(stop.id, stop.side)
            local b, e = ns.Standalone.Countdown(path, stop, db[id].epochMs, seconds)
            assert(timed and route == id and math.abs(a-b) <= 1 and math.abs(d-e) <= 1, id)
        end
    end
end
assert(stops == 23)

-- Voyager's real local calibration -> guild packet -> Dock O'Clock.
db, mailbox, jobs = {}, {}, {}
vf.Gossip:OnLocalCalibration(tower, 125000, seconds)
advance(8)
fromVoyager("GUILD")
assert(ns.Ledger.Get(tower).epochMs == 125000 and ns.Ledger.Get(tower).verified)

-- Dock O'Clock requests all missing routes and consumes Voyager's reply.
ns.Ledger.Open({}, "Realm")
advance(200)
mailbox = {}
ns.Sync.Request(tower)
advance(1)
toVoyager("GUILD")
advance(5)
fromVoyager("GUILD")
assert(ns.Ledger.Get(tower).epochMs == 125000)

-- Voyager asks for missing routes, including the directly observed boat.
advance(10)
assert(ns.Ledger.Observe(boat, 181000))
vf.Gossip:MaybeRequestStale()
fromVoyager("GUILD")
advance(5)
toVoyager("GUILD")
assert(db[boat] and db[boat].epochMs == 181000 and db[boat].verified)

-- Nearby, unaffiliated riders exchange estimates without a guild.
-- Dock O'Clock relays Voyager's verified guild reply publicly, as Voyager
-- does, which occupies its own public slot for three minutes.
advance(250)
assert(mailbox.YELL and mailbox.YELL:match("^~RS|ttl=2|d=302:125:"))
advance(181)
mailbox = {}
local public = "path-293"
assert(ns.Ledger.Observe(public, 0))
ns.Sync.Publish(public)
toVoyager("YELL")
assert(db[public] and db[public].epochMs == 0 and not db[public].verified)
advance(181) -- Voyager's prior relay occupies its public slot for three minutes.
local circuit = "path-11167"
vf.Gossip:OnLocalCalibration(circuit, 222000, seconds)
advance(26)
assert(mailbox.YELL:find("|x=", 1, true))
fromVoyager("YELL")
assert(ns.Ledger.Get(circuit).epochMs == 222000 and not ns.Ledger.Get(circuit).verified)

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
assert(ns.Ledger.Observe(outbound, 35000))
ns.Sync.Publish(outbound)
local sighting = assert(mailbox.Sailor)
events.BN_CHAT_MSG_ADDON("VYF1", sighting:gsub("NORMAL", "PVP"), "WHISPER", 73)
assert(not db[outbound], "Voyager must ignore a different ruleset")
advance(2)
events.BN_CHAT_MSG_ADDON("VYF1", sighting, "WHISPER", 73)
local received = assert(db[outbound])
assert(received.verified and received.tier == 2 and received.epochMs == 35000)
vf.Gossip:OnLocalCalibration(inbound, 46000, seconds)
assert(ns.Sync.ReceiveFriend("VYF1", assert(mailbox.Rider), 42))
received = assert(ns.Ledger.Get(inbound))
assert(received.verified and received.tier == 2 and received.epochMs == 46000)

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
db = { [boat] = { epochMs = 76000, seenAt = seconds, tier = 1, verified = true } }
ns.Ledger.Open(saved, "Realm")
assert(ns.Voyager.Connect(noop))
assert(saved.Realm[boat].source == "voyager" and saved.Realm[boat].seenAt == observedAt)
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
    local a, d = ns.Standalone.Countdown(ns.Paths[boat], pier, 76000, seconds)
    assert(result.seconds == (a > 0 and a or d) and not result.unconfirmed)
    assert(result.age == seconds - observedAt and not result.text:find("~"))
end
ns.Ledger.Open(saved, "AnotherRealm")
assert(ns.Voyager.Read({}, GetTime())[service .. ":a"].state.phase == "unknown")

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

-- The real service calls the Zephras Isle end Valanaar Skydocks.
local sky = "airship-zephras-dalaran"
db["path-11398"] = { epochMs = 91000, seenAt = seconds, tier = 2, verified = true }
for _, npc in ipairs({ 256306, 275269 }) do
    local key = ns.Routes.ByCreature[npc]
    local direction = npc == 256306 and "b" or "a"
    function VoyagerForeverAPI:GetLocalDepartures()
        return { { id = sky, side = direction, kind = "airship", distanceYards = 25 } }
    end
    local row = assert(ns.Voyager.Read({}, GetTime())[key])
    assert(row.destination == (npc == 256306 and "Zephras Isle" or "Dalaran"))
    assert(row.state.routeId == "path-11398" and row.state.seconds)
end
