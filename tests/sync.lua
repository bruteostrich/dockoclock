local ns = ...
local now = 1800000000
local boat, zeppelin = "path-241", "path-302"
local function fromWire(id, offset, stamp)
    local route = ns.Paths[id]
    return ns.Ledger.Rebase(route.vyf, route, offset, stamp)
end
local outbox, jobs, stored, received = {}, {}, {}, {}
local guild, group, combat, registration = true, "PARTY", false, 0

function GetServerTime() return now end
function UnitFullName() return "Harbor", "My Realm" end
function IsInGuild() return guild end
function IsInGroup(cat) return group and (not cat or group == "INSTANCE_CHAT") end
function IsInRaid() return group == "RAID" end
function InCombatLockdown() return combat end
function issecretvalue(s) return s == "redacted" end
LE_PARTY_CATEGORY_INSTANCE = 2
C_Timer = {}
function C_Timer.After(delay, fn)
    jobs[#jobs + 1] = { at = now + delay, run = fn }
end
local function advance(seconds)
    now = now + seconds
    for i = #jobs, 1, -1 do
        if jobs[i].at <= now then table.remove(jobs, i).run() end
    end
end
C_ChatInfo = {}
function C_ChatInfo.IsSendableAddonMessageType(channel) return channel == "YELL" end
function C_ChatInfo.RegisterAddonMessagePrefix(p)
    assert(p == "VYF1")
    return registration
end
function C_ChatInfo.SendAddonMessage(p, wire, channel, target)
    assert(p == "VYF1" and #wire <= 230 and not target)
    outbox[#outbox + 1] = { wire = wire, channel = channel }
    return 0
end
local function frame(channel)
    for _, item in ipairs(outbox) do
        if item.channel == channel then return item.wire end
    end
end
local function fresh()
    outbox, jobs, stored, received = {}, {}, {}, {}
    local addon = { Paths = ns.Paths, Ledger = { ValidReport = ns.Ledger.ValidReport,
        Rebase = ns.Ledger.Rebase, FRESH = ns.Ledger.FRESH } }
    function addon.Ledger.Get(k) return stored[k] end
    function addon.Ledger.Receive(...)
        received[#received + 1] = { ... }
        return true
    end
    assert(loadfile("DockOClock/Sync.lua"))("DockOClock", addon)
    return addon.Sync
end
local sync = fresh()
local savedName = UnitFullName
UnitFullName = nil
assert(not sync.Start(), "sharing needs a stable origin")
UnitFullName = savedName
registration = 2
assert(not sync.Start() and not sync.Enabled())
registration = 1
assert(sync.Start() and sync.Enabled())
registration = 0

-- Path 241 remains bit 5 when the Mulgore Skycutter fills bit 3.
-- As in Voyager, a request lists every route without a fresh verified time.
for k in pairs(ns.Paths) do
    if k ~= boat then stored[k] = { source = "peer", verified = true, seenAt = now, epochMs = 0 } end
end
sync.Request(boat)
sync.Request(boat)
advance(1)
assert(#outbox == 3)
for _, channel in ipairs({ "PARTY", "GUILD", "YELL" }) do
    assert(frame(channel):match("^~RR|v=[^|]+|m=20|h=000000$"))
end
stored = {}
outbox = {}
sync.Request(boat)
advance(1)
assert(#outbox == 0)
stored[boat] = { source = "local", seenAt = now, epochMs = fromWire(boat, 0, now) }
sync.Publish(boat)
sync.Publish(boat)
advance(4)
assert(#outbox == 2 and not frame("YELL"))
assert(frame("GUILD"):match("^~RS|ttl=0|d=241:0:4:%x%x%x%x$"))
assert(frame("PARTY") == frame("GUILD"))
advance(175)
-- A rider's own public announcement may be relayed for up to three hops.
assert(#outbox == 3 and frame("YELL"):match("^~RS|ttl=3|d=241:0:179:%x%x%x%x$"))
local wire = frame("YELL")

-- A second Dock O'Clock client must accept the first client's packet.
sync = fresh()
assert(sync.Start())
assert(sync.Receive("VYF1", wire, "YELL", "Rider-Realm"))
assert(received[1][1] == boat and received[1][2] == fromWire(boat, 0, now - 179) and received[1][3] == now - 179)
assert(not sync.Receive("VYF1", wire, "YELL", "Rider-Realm"))
assert(#received == 1 and #outbox == 0)
local function legacyRide()
    return math.floor(((now * 1000.0 - 252208 - 11000) % 320417) / 1000 + 0.5)
end
local remote = "~RS|ttl=3|x=-14250|y=550|d=241:351:4:AbCd+1234,302:1750000000:19:cafe,11457:" .. legacyRide() .. ":0:dead"
assert(sync.Receive("VYF1", remote, "YELL", "Other"))
assert(#received == 4 and received[2][1] == boat and received[2][2] == fromWire(boat, 351000, now - 4))
assert(received[2][4] == "Other" and received[2][5] == "YELL" and received[2][6] == "abcd+1234")
assert(received[3][1] == zeppelin and received[3][2] == fromWire(zeppelin, 1750000000000.0, now - 19))
local expectedRide = (now * 1000.0 - 223390 - 11000) % 378500
assert(received[4][1] == "path-11457" and math.abs(received[4][2] - expectedRide) <= 500)
assert(sync.Receive("VYF1", "~RS|ttl=0|d=path-302:48:0:0012", "GUILD", "Member"))

-- Exercise all five VYF1 SafeByte substitutions before native inflation.
Enum = { CompressionMethod = { Zlib = 0, Deflate = 1 } }
local compressed = "~Z\255\001\255\002\255\003\255\004\255\005"
local decoded
C_EncodingUtil = { DecompressString = function(data, method)
    decoded = method == 0 and data == "\000\n\r|\255"
    return remote:sub(3)
end }
assert(sync.Receive("VYF1", compressed, "RAID", "RaidMember") and decoded)
assert(#received == 8)
C_EncodingUtil.DecompressString = function() error("corrupt") end
assert(not sync.Receive("VYF1", compressed, "RAID", "Bad"))
assert(not sync.Receive("VYF1", remote, "WHISPER", "Other2"))
assert(not sync.Receive("VYF1", remote, "YELL", "Harbor-MyRealm"))
assert(not sync.Receive("VYF1", remote, "GUILD", "redacted"))
assert(not sync.Receive("XYZ", wire, "PARTY", "Other3"))
for i, malformed in ipairs({
    "", "~Z\255\006", "~R" .. string.rep("a", 229), "S|ttl=0|d=241:4:0:abcd",
    "~RS|ttl=0|d=241:4:7201:0000", "~RS|ttl=0|d=241:4:0:invalid",
    "~RS|ttl=0|d=999:4:0:0000", "~RS|ttl=0|d=241:-4:0:0000", "~RS|ttl=4|d=241:0:0:0000",
}) do
    assert(not sync.Receive("VYF1", malformed, "GUILD", "Bad" .. i))
end
assert(#received == 8 and #outbox == 0)
assert(sync.Receive("VYF1", wire, "GUILD", "Rider-Realm"), "guild may upgrade a public sighting")

sync = fresh()
assert(sync.Start())
stored[boat] = { source = "peer", seenAt = now, epochMs = 111111 }
stored[zeppelin] = { source = "local", seenAt = now - 8, epochMs = fromWire(zeppelin, 3500, now - 8) }
sync.Publish(boat)
local req = "~RR|v=1.0.3|m=3fff|h=004455"
sync.Receive("VYF1", req, "GUILD", "Customer")
sync.Receive("VYF1", req, "GUILD", "OtherCustomer")
advance(4)
assert(#outbox == 1 and frame("GUILD"):match("^~RS|ttl=0|d=302:4:12:%x%x%x%x$"))
outbox = {}
sync.Receive("VYF1", "~RR|v=1.0.3|m=20|h=000000", "YELL", "Customer")
advance(5)
assert(#outbox == 0)
sync.Receive("VYF1", req, "YELL", "Customer")
sync.Enabled(false)
sync.Request(boat)
sync.Publish(zeppelin)
assert(not sync.Receive("VYF1", wire, "YELL", "Peer"))
sync.Enabled(true)
advance(5)
assert(#outbox == 0 and #received == 0, "opt-out must cancel queued replies")
stored[zeppelin].seenAt = now - 2700
sync.Publish(zeppelin)
advance(5)
assert(#outbox == 0)

sync = fresh()
assert(sync.Start())
stored[boat] = { source = "local", seenAt = now, epochMs = fromWire(boat, 350100, now) }
sync.Receive("VYF1", req, "GUILD", "Customer")
sync.Receive("VYF1", "~RS|ttl=0|d=241:0:10:1111", "GUILD", "Answered")
advance(5)
assert(#outbox == 0, "matching guild replies suppress pending duplicates across phase zero")
stored[boat].verified = false
sync.Publish(boat)
assert(#outbox == 0, "never send an unverified local record")

sync = fresh()
assert(sync.Start())
for k in pairs(ns.Paths) do sync.Request(k) end
advance(1)
assert(frame("GUILD"):find("|m=fff|", 1, true))
-- A request for only the Horde skycutter must not select Dalaran.
sync = fresh()
assert(sync.Start())
for k in pairs(ns.Paths) do
    if k ~= "path-11457" then stored[k] = { source = "local", verified = true, seenAt = now, epochMs = 0 } end
end
sync.Request("path-11457")
advance(1)
assert(frame("GUILD"):find("|m=8|", 1, true))
sync = fresh()
assert(sync.Start())
stored["path-11398"] = { source = "local", verified = true, seenAt = now, epochMs = 91000 }
stored["path-11457"] = { source = "local", verified = true, seenAt = now,
    epochMs = (now * 1000.0 - 223390 - 11000) % 378500 }
local expectedWire = legacyRide()
sync.Receive("VYF1", "~RR|v=1.0.3|m=8|h=000000", "GUILD", "Customer")
advance(5)
assert(frame("GUILD"):match("^~RS|ttl=0|d=11457:" .. expectedWire .. ":5:%x%x%x%x$"))
for _, kind in ipairs({ "RAID", "INSTANCE_CHAT" }) do
    sync = fresh()
    assert(sync.Start())
    group = kind
    sync.Request(boat)
    advance(1)
    assert(#outbox == 3 and frame(kind))
end
sync = fresh()
assert(sync.Start())
guild, group, combat = false, false, true
sync.Request(boat)
advance(1)
assert(#outbox == 0)
combat = false
for i = 1, 7 do
    stored[boat] = { source = "local", seenAt = now, epochMs = 155600 }
    sync.Publish(boat)
    advance(181)
end
assert(#outbox == 6 and frame("YELL"), "public sends must be bounded")

-- Stored clocks remain useful to the board without being sent as new
-- sightings to a player requesting the route.
sync = fresh()
guild, group = true, false
assert(sync.Start())
stored[boat] = { source = "local", verified = true, seenAt = now - 86400, epochMs = 5000 }
stored[zeppelin] = { source = "voyager", verified = true, seenAt = now, epochMs = 6000 }
sync.Receive("VYF1", req, "GUILD", "Requester")
advance(5)
assert(#outbox == 0)
sync.Request(boat)
advance(1)
assert(frame("GUILD"):find("|m=bff|", 1, true), "still seek corrections for old clocks")
