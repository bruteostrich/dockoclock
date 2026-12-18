-- Standalone clients share only simulated world time and the wire.
local ns = ...
local clock, player, x, y = 1797350400, nil, nil, nil
local wire, jobs = {}, {}
function GetServerTime() return clock end
function GetUnitSpeed() return 0 end
function UnitFullName() return player, "Realm" end
function UnitFactionGroup() return "Alliance" end
function UnitPosition() return x, y, 0, 0 end
function IsInGuild() return true end
C_ChatInfo = {
    IsSendableAddonMessageType = function(channel) return channel == "YELL" end,
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, packet, channel)
        assert(prefix == "VYF1")
        wire[channel] = { prefix, packet, channel, player .. "-Realm" }
        return 0
    end,
}
C_Timer = { After = function(delay, task)
    jobs[#jobs + 1] = { due = clock + delay, run = task, name = player }
end }
local function advance()
    clock = clock + 1
    for i = #jobs, 1, -1 do
        if jobs[i].due <= clock then
            player = jobs[i].name
            table.remove(jobs, i).run()
        end
    end
end
local function client(name)
    player = name
    local a = { Paths = ns.Paths, Routes = ns.Routes, Timing = ns.Timing }
    for _, module in ipairs({ "Sync", "Ledger", "Observer", "Standalone" }) do
        assert(loadfile("DockOClock/" .. module .. ".lua"))("DockOClock", a)
    end
    a.Ledger.Open({}, "Realm")
    assert(a.Sync.Start())
    return a
end
local rider, friend, passerby = client("Skipper"), client("Deckhand"), client("Visitor")
local unpackPacket = unpack or table.unpack
local path = "path-241"
local route = "boat-bootybay-ratchet:a"
local stop = ns.Paths[path].stops[2]
local history = {}
for t = -4, 12 do
    advance()
    player = "Skipper"
    x, y = stop.dockX + math.max(0, t)^2 / 2, stop.dockY
    history = rider.Standalone.Read(history, t + 20)
end
assert(rider.Ledger.Get(path).source == "local")
assert(not friend.Ledger.Get(path))
assert(friend.Sync.Receive(unpackPacket(wire.GUILD)))
assert(friend.Ledger.Get(path).source == "peer")
x, y = stop.x, stop.y
local estimate = friend.Standalone.Read({}, 33)[route]
assert(estimate.state.phase == "waiting" and not estimate.state.unconfirmed)
assert(math.abs(estimate.record.epochMs - rider.Ledger.Get(path).epochMs) <= 500)

-- The initial public request consumed the public slot. The deferred
-- announcement has to preserve the original observation time.
wire = {}
for i = 1, 181 do
    advance()
    if wire.YELL then break end
end
assert(wire.YELL, "rider never published a public sighting")
assert(passerby.Sync.Receive(unpackPacket(wire.YELL)))
wire = {}
player = "Visitor"
local tentative = passerby.Standalone.Read({}, 214)[route]
-- The guild member relays the ride publicly and may be heard first. The
-- simulated guild delivery adds a second to their copy of the time.
assert(math.abs(tentative.record.seenAt - rider.Ledger.Get(path).seenAt) <= 1)
assert(tentative.state.unconfirmed and tentative.state.text:find("~", 1, true))
advance()
assert(not wire.YELL and wire.GUILD[2]:match("^~RR|"), "seek confirmation without relaying a peer sighting")
