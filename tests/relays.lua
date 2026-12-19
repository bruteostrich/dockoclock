-- A local timer and outbox reproduce contention between requests,
-- direct observations and relayed sightings without any game traffic.
local ns = ...
local now, jobs, outbox = 1797350400, {}, {}
local boat = "path-241"
local function boatOffset(wire)
    local path = ns.Paths[boat]
    return ns.Ledger.Rebase(path.vyf, path, wire, now)
end
function GetServerTime() return now end
function UnitFullName() return "Deckhand", "Realm" end
function IsInGuild() return true end
math.random = function() return 0 end
C_Timer = { After = function(delay, run)
    jobs[#jobs + 1] = { due = now + delay, run = run }
end }
C_ChatInfo = {
    IsSendableAddonMessageType = function(channel) return channel == "YELL" end,
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, text, channel)
        assert(prefix == "VYF1" and #text <= 230)
        local box = outbox[channel]
        box[#box + 1] = { time = now, text = text }
        return 0
    end,
}
local function advance(seconds)
    for step = 1, seconds do
        now = now + 1
        for i = #jobs, 1, -1 do
            if jobs[i].due <= now then table.remove(jobs, i).run() end
        end
    end
end
local function client()
    jobs, outbox = {}, { GUILD = {}, YELL = {} }
    local a = { Paths = ns.Paths }
    for _, module in ipairs({ "Ledger", "Sync" }) do
        assert(loadfile("DockOClock/" .. module .. ".lua"))("DockOClock", a)
    end
    a.Ledger.Open({}, "Realm")
    assert(a.Sync.Start())
    return a.Sync, a.Ledger
end

-- A local request that comes due during a relay's random delay must
-- leave the public send slot available for that sighting.
local sync, ledger = client()
assert(sync.Receive("VYF1", "~RS|ttl=0|d=241:120:0:abcd", "GUILD", "Member"))
sync.Request("path-302")
advance(25)
assert(outbox.YELL[1] and outbox.YELL[1].text:match("^~RS|ttl=2|d=241:120:"),
    "a missing-route request displaced the pending public sighting")

-- The Ratchet and Booty Bay departures are 167 seconds apart. A passenger
-- who stays aboard can observe both before the public slot reopens.
sync, ledger = client()
sync.Request(boat)
advance(10)
assert(ledger.Observe(boat, boatOffset(120000)))
sync.Publish(boat)
advance(167)
assert(ledger.Observe(boat, boatOffset(121000)))
sync.Publish(boat)
advance(50)
assert(#outbox.YELL == 2 and outbox.YELL[2].time - outbox.YELL[1].time >= 180,
    "expected one public sighting after the request cooldown")
assert(outbox.YELL[2].text:match("^~RS|ttl=3|d=241:121:%d+:%x+$"),
    "second departure must update the pending ride without restarting its cooldown")
assert(#outbox.GUILD == 2, "second departure duplicated an already sent sighting")

-- One channel can have a requested reply (zero hops), ten relays
-- (two hops), and a new local calibration (three hops) waiting at once.
sync, ledger = client()
assert(ledger.Observe("path-303", 30000))
sync.Receive("VYF1", "~RR|v=1.0.3|m=800|h=000000", "YELL", "Asker")
local expected = { ["303"] = 0, ["241"] = 3 }
for _, code in ipairs({ "11167", "11391", "11398", "11457", "11616", "285", "292", "293", "301", "302" }) do
    expected[code] = 2
    local epoch = code == "11457" and math.floor((((now-1)*1000.0 - 149436) % 320417) / 1000 + 0.5) or 60
    assert(sync.Receive("VYF1", "~RS|ttl=0|d=" .. code .. ":" .. epoch .. ":1:abcd", "GUILD", "Member" .. code))
end
assert(ledger.Observe(boat, boatOffset(120000)))
sync.Publish(boat)
advance(1200)
local last
for _, message in ipairs(outbox.YELL) do
    assert(not last or message.time - last >= 180, "public batch cooldown bypassed")
    last = message.time
    local ttl, entries = message.text:match("^~RS|ttl=(%d)|d=(.+)$")
    assert(ttl and entries)
    local n = 0
    for item in entries:gmatch("[^,]+") do
        local code = item:match("^(%d+):")
        assert(expected[code] == tonumber(ttl), "duplicate or incorrect hop count for " .. item)
        expected[code] = nil
        n = n + 1
    end
    assert(n >= 1 and n <= 6)
end
assert(not next(expected), "queued paths beyond the first packet were lost")

-- The seventh public packet must wait for the hourly cap. During the
-- wait the older of two guild sightings will expire.
sync, ledger = client()
for i = 1, 6 do
    assert(ledger.Observe("path-285", i * 10000))
    sync.Publish("path-285")
    advance(180)
end
advance(220)
assert(#outbox.YELL == 6)
assert(sync.Receive("VYF1", "~RS|ttl=0|d=302:60:1:abcd,303:60:500:abcd", "GUILD", "Member"))
assert(ledger.Observe(boat, boatOffset(120000)))
sync.Publish(boat)
advance(2299)
assert(#outbox.YELL == 6, "exceeded six public sends in an hour")
advance(210)
assert(#outbox.YELL == 8, "fresh queued sightings never resumed after the hourly cap")
local first, second = outbox.YELL[7], outbox.YELL[8]
assert(first.time >= outbox.YELL[1].time + 3600 and second.time - first.time >= 180)
assert(first.text:match("^~RS|ttl=3|d=241:120:%d+:%x+$"), "rider's own sighting should go first")
assert(second.text:match("^~RS|ttl=2|d=302:60:%d+:abcd$"), "expired sighting escaped the delayed batch")

-- 471s is an impossible cycle offset but reduces to 120.182s modulo
-- the Booty Bay cycle. It would match 120s if suppression ran first.
for _, bad in ipairs({ "241:120:2700:beef", "241:471:1:beef" }) do
    sync, ledger = client()
    assert(sync.Receive("VYF1", "~RS|ttl=0|d=241:120:0:abcd", "GUILD", "Member"))
    for _, sender in ipairs({ "NearbyA", "NearbyB" }) do
        assert(not sync.Receive("VYF1", "~RS|ttl=2|d=" .. bad, "YELL", sender))
    end
    advance(25)
    assert(#outbox.YELL == 1, "bad public reports suppressed a fresh relay: " .. bad)

    sync, ledger = client()
    assert(ledger.Observe(boat, boatOffset(120000)))
    sync.Receive("VYF1", "~RR|v=1.0.3|m=20|h=000000", "GUILD", "Asker")
    assert(not sync.Receive("VYF1", "~RS|ttl=0|d=" .. bad, "GUILD", "Other"))
    advance(10)
    assert(#outbox.GUILD == 1, "bad guild report suppressed a fresh answer: " .. bad)

    sync, ledger = client()
    local start, finish = ns.Paths[boat].stops[1], ns.Paths[boat].stops[2]
    sync.Tick(start.dockX, start.dockY, start.map)
    assert(ledger.Observe(boat, boatOffset(120000)))
    sync.Publish(boat)
    advance(200)
    assert(#outbox.YELL == 1)
    assert(not sync.Receive("VYF1", "~RS|ttl=2|d=" .. bad, "YELL", "Other"))
    sync.Tick(finish.x, finish.y, finish.map)
    advance(25)
    assert(#outbox.YELL == 2, "bad report suppressed the next-pier repeat: " .. bad)
end
