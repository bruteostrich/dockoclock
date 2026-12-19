-- Relaying, trust tiers and Battle.net sharing ported from Voyager's gossip
-- engine. Each client has its own Sync and Ledger; only the clock is shared.
local ns = ...
local now, me, x, y, map = 1797350400, "Harbor", 0, 0, 0
local outbox, friendbox, jobs = {}, {}, {}
local guild, friendsOnline, realmName = true, {}, "Forever"
local boat = "path-241"
local period = ns.Paths[boat].period

function GetServerTime() return now end
function GetRealmName() return realmName end
function UnitFullName() return me, "Realm" end
function IsInGuild() return guild end
function IsInGroup() return false end
function IsInRaid() return false end
function InCombatLockdown() return false end
math.random = function() return 0 end
C_Timer = { After = function(delay, fn) jobs[#jobs + 1] = { at = now + delay, run = fn, who = me } end }
local function advance(seconds)
    for _ = 1, seconds do
        now = now + 1
        for i = #jobs, 1, -1 do
            if jobs[i].at <= now then
                local job = table.remove(jobs, i)
                local was = me
                me = job.who
                job.run()
                me = was
            end
        end
    end
end
C_ChatInfo = {
    IsSendableAddonMessageType = function(channel) return channel == "YELL" end,
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(p, text, channel)
        outbox[#outbox + 1] = { p, text, channel, me .. "-Realm" }
        return 0
    end,
}
function BNGetNumFriends() return #friendsOnline end
C_BattleNet = {
    GetFriendAccountInfo = function(i) return friendsOnline[i] end,
    SendGameData = function(id, p, text) friendbox[#friendbox + 1] = { id = id, p = p, text = text, from = me } end,
}
local function friend(id, program, online)
    return { gameAccountInfo = { gameAccountID = id, clientProgram = program or "WoW", isOnline = online ~= false } }
end
local function client(name)
    me = name
    local a = { Paths = ns.Paths, Routes = ns.Routes }
    for _, module in ipairs({ "Ledger", "Sync" }) do
        assert(loadfile("DockOClock/" .. module .. ".lua"))("DockOClock", a)
    end
    a.Ledger.Open({}, "Realm")
    assert(a.Sync.Start())
    return a
end
local function sent(channel)
    for i = #outbox, 1, -1 do
        if outbox[i][3] == channel then return outbox[i] end
    end
end
local unpackPacket = unpack or table.unpack

-- 1. A guild report is trusted and passed on publicly with two hops left.
local relay = client("Relay")
outbox = {}
assert(relay.Sync.Receive("VYF1", "~RS|ttl=0|d=241:120:30:abcd", "GUILD", "Member"))
local record = relay.Ledger.Get(boat)
assert(record.verified and record.tier == 2 and relay.Ledger.Origin(boat) == "abcd")
advance(4)
assert(not sent("YELL"))
advance(2)
local yell = assert(sent("YELL"), "a verified guild time is relayed publicly")
assert(yell[2]:match("^~RS|ttl=2|d=241:120:3[56]:abcd$"))
assert(not yell[2]:find("x=", 1, true), "relays carry no coordinates")

-- 2. A single public report stays tentative and is never relayed.
local listener = client("Listener")
outbox = {}
assert(listener.Sync.Receive(unpackPacket(yell)))
assert(not listener.Ledger.Get(boat).verified)
advance(30)
assert(#outbox == 0)

-- 3. A second independent sender confirms it; the time then loses a hop
--    and also reaches the listener's guild.
assert(listener.Sync.Receive("VYF1", "~RS|ttl=2|d=241:121:36:1234", "YELL", "Stranger"))
assert(listener.Ledger.Get(boat).verified and listener.Ledger.Get(boat).tier == 3)
advance(20)
assert(sent("GUILD")[2]:match("^~RS|ttl=0|d=241:12[01]:%d+:%x+"))
local hop = assert(sent("YELL"))
assert(hop[2]:match("^~RS|ttl=1|d=241:"))

-- 4. Trickle: hearing two other players yell the same time cancels ours.
local quiet = client("Quiet")
outbox = {}
assert(quiet.Sync.Receive("VYF1", "~RS|ttl=0|d=241:200:10:beef", "GUILD", "Member"))
quiet.Sync.Receive("VYF1", "~RS|ttl=2|d=241:201:12:aaaa", "YELL", "Other1")
quiet.Sync.Receive("VYF1", "~RS|ttl=2|d=241:199:12:bbbb", "YELL", "Other2")
advance(30)
assert(not sent("YELL"), "two nearby relays already covered this time")

-- 5. Requests are answered with verified times from other players, not
--    with tentative ones.
local helper = client("Helper")
outbox = {}
assert(helper.Sync.Receive("VYF1", "~RS|ttl=0|d=302:77:20:cafe", "GUILD", "Member"))
assert(helper.Sync.Receive("VYF1", "~RS|ttl=3|d=241:15:20:aaaa", "YELL", "Lonely"))
outbox = {}
helper.Sync.Receive("VYF1", "~RR|v=1.0.3|m=420|h=000000", "GUILD", "Asker")
advance(6)
local answer = assert(sent("GUILD"))[2]
assert(answer:find("302:77:", 1, true) and not answer:find("241:", 1, true))

-- 6. Battle.net friends receive a fresh ride with the ruleset and can ask
--    for missing routes. Other games, offline friends and rulesets are skipped.
local rider = client("Rider")
friendsOnline = { friend(1), friend(2, "App"), friend(3, "WoW", false) }
for id = 4, 12 do friendsOnline[#friendsOnline + 1] = friend(id) end
assert(rider.Ledger.Observe(boat, now * 1000.0 - 5000))
rider.Sync.Publish(boat)
assert(#friendbox == 8, "at most eight friends")
assert(friendbox[1].id == 1 and friendbox[1].text:match("^~RS|ttl=0|rs=NORMAL|d=241:%d+:0:%x%x%x%x$"))
local packet = friendbox[1].text

local buddy = client("Buddy")
assert(buddy.Sync.ReceiveFriend("VYF1", packet, 1))
assert(buddy.Ledger.Get(boat).verified and buddy.Ledger.Get(boat).tier == 2)
assert(not buddy.Sync.ReceiveFriend("VYF1", "~RS|ttl=0|d=302:5:0:abcd", 1), "friend packets name a ruleset")
assert(not buddy.Sync.ReceiveFriend("VYF1", (packet:gsub("NORMAL", "PVP")), 2))
assert(not buddy.Sync.ReceiveFriend("VYF1", packet, "1"))

friendbox = {}
advance(2)
rider.Sync.Receive("VYF1", "~RR|v=0.3.5|m=20|h=000000|rs=NORMAL", "BNET", "bnet:5")
assert(#friendbox == 1 and friendbox[1].id == 5 and friendbox[1].text:find("|rs=NORMAL|d=241:", 1, true))
advance(2)
rider.Sync.Receive("VYF1", "~RR|v=0.3.5|m=20|h=000000|rs=NORMAL", "BNET", "bnet:5")
assert(#friendbox == 1, "one Battle.net reply per friend per minute")
rider.Sync.Receive("VYF1", "~RR|v=0.3.5|m=20|h=000000|rs=PVP", "BNET", "bnet:6")
assert(#friendbox == 1)

-- A player missing routes also asks friends, at most every 15 minutes.
local asker = client("Asker")
friendbox = {}
asker.Sync.Request()
advance(1)
assert(#friendbox == 8 and friendbox[1].text:match("^~RR|v=[^|]+|m=fff|h=000000|rs=NORMAL$"))
friendbox = {}
advance(1000)
asker.Sync.Request()
advance(1)
assert(#friendbox == 8)
friendsOnline = {}

-- 7. Trust tiers. A friend's newer report can replace our own ride after
--    ten minutes. A matching report twenty minutes newer refreshes the
--    record without being relayed.
local ledger = client("Tiers").Ledger
assert(ledger.Observe(boat, 0))
assert(not ledger.Receive(boat, 100000, now - 60, "Friend", "BNET", "abcd"))
now = now + 700
assert(ledger.Receive(boat, 100000, now, "Friend", "BNET", "abcd"))
assert(ledger.Get(boat).epochMs == 100000 and ledger.Get(boat).tier == 2)
now = now + 1300
local changed, fresh = ledger.Receive(boat, 101000, now, "Public", "YELL", "1111")
assert(not changed, "one public report cannot refresh a trusted record")
changed, fresh = ledger.Receive(boat, 101000, now, "Guildie", "GUILD", "2222")
assert(changed and not fresh and ledger.Get(boat).seenAt == now and ledger.Get(boat).epochMs == 101000)
assert(ledger.Origin(boat) == "2222")
-- Old saved records without a tier are read as public, or as our own ride.
local db = { Realm = { [boat] = { epochMs = 5, seenAt = now, source = "peer", verified = true } } }
ledger.Open(db, "Realm")
assert(ledger.Get(boat).tier == 3)

-- 8. Store-carry-forward: an unechoed ride is repeated once at the next pier.
local mule = client("Mule")
outbox = {}
local start = ns.Paths[boat].stops[1]
local finish = ns.Paths[boat].stops[2]
mule.Sync.Tick(start.dockX, start.dockY, start.map)
assert(mule.Ledger.Observe(boat, now * 1000.0))
mule.Sync.Publish(boat)
advance(200)
outbox = {}
mule.Sync.Tick(start.dockX + 400, start.dockY, start.map)
advance(30)
assert(not sent("YELL"), "nobody is listening out at sea")
mule.Sync.Tick(finish.x, finish.y, finish.map)
advance(30)
assert(assert(sent("YELL"))[2]:match("^~RS|ttl=3|d=241:"))
outbox = {}
mule.Sync.Tick(finish.x + 1, finish.y, finish.map)
advance(30)
assert(not sent("YELL"), "carried once")

local echoed = client("Echoed")
outbox = {}
echoed.Sync.Tick(start.dockX, start.dockY, start.map)
assert(echoed.Ledger.Observe(boat, now * 1000.0))
echoed.Sync.Publish(boat)
local phase = math.floor((now * 1000.0 % ns.Paths[boat].vyf.period) / 1000 + 0.5)
echoed.Sync.Receive("VYF1", "~RS|ttl=2|d=241:" .. phase .. ":3:aaaa", "YELL", "Relayer")
advance(200)
outbox = {}
echoed.Sync.Tick(finish.x, finish.y, finish.map)
advance(30)
assert(not sent("YELL"), "a heard relay means the ride already spread")

-- 9. Opting out drops carried rides and pending relays.
local off = client("Off")
outbox = {}
assert(off.Sync.Receive("VYF1", "~RS|ttl=0|d=241:120:30:abcd", "GUILD", "Member"))
off.Sync.Enabled(false)
advance(30)
assert(#outbox == 0)
