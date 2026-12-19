-- Two clients can ask for timings at the same time. Our own request
-- consumes the send slot even if we have a fresh answer for the other rider.
local ns = ...
local now, jobs, sent
local boat, ferry = "path-241", "path-303"
function GetServerTime() return now end
function UnitFullName() return "Rider", "Realm" end
function IsInGuild() return true end
C_Timer = { After = function(delay, run)
    jobs[#jobs + 1] = { due = now + delay, run = run }
end }
C_ChatInfo = {
    IsSendableAddonMessageType = function(channel) return channel == "YELL" end,
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, packet, channel)
        assert(prefix == "VYF1")
        local box = sent[channel]
        box[#box + 1] = { at = now, text = packet }
        return 0
    end,
}
local function advance(seconds)
    for _ = 1, seconds do
        now = now + 1
        for i = #jobs, 1, -1 do
            if jobs[i].due <= now then table.remove(jobs, i).run() end
        end
    end
end
local function client()
    now, jobs, sent = 1797350400, {}, { GUILD = {}, YELL = {} }
    local a = { Paths = ns.Paths }
    for _, name in ipairs({ "Ledger", "Sync" }) do
        assert(loadfile("DockOClock/" .. name .. ".lua"))("DockOClock", a)
    end
    a.Ledger.Open({}, "Realm")
    assert(a.Sync.Start())
    -- The replies must encode these exact offsets on Voyager's clock.
    for id, offset in pairs({[boat] = 62000, [ferry] = 93000}) do
        local path = ns.Paths[id]
        assert(a.Ledger.Observe(id, a.Ledger.Rebase(path.vyf, path, offset, now)))
    end
    a.Sync.Request()
    advance(1)
    for _, box in pairs(sent) do
        assert(#box == 1 and box[1].text:match("^~RR|"))
    end
    return a.Sync, a.Ledger
end
local function ask(sync, channel, sender, mask)
    sync.Receive("VYF1", "~RR|v=1.0.3|m=" .. mask .. "|h=000000", channel, sender)
end

-- Different masks and duplicate requests share one reply at the next
-- channel slot. Recompute ages when sending so waiting never freshens data.
local sync, ledger = client()
local observedAt = ledger.Get(boat).seenAt
for channel in pairs(sent) do
    ask(sync, channel, "First", "20")
    ask(sync, channel, "Second", "800")
    ask(sync, channel, "Third", "20")
end
advance(4)
assert(#sent.GUILD == 1 and #sent.YELL == 1)
advance(6)
assert(#sent.GUILD == 2, "guild request lost during our own send cooldown")
advance(169)
assert(#sent.YELL == 1, "public reply bypassed the three-minute cooldown")
advance(10)
assert(#sent.YELL == 2, "nearby request lost during our own send cooldown")
advance(200)
for channel, box in pairs(sent) do
    assert(#box == 2, "duplicate reply on " .. channel)
    local reply, expected = box[2], { ["241"] = 62, ["303"] = 93 }
    local data = assert(reply.text:match("^~RS|ttl=0|d=(.+)$"))
    for entry in data:gmatch("[^,]+") do
        local id, phase, age = entry:match("^(%d+):(%d+):(%d+):%x%x%x%x$")
        assert(id and expected[id] == tonumber(phase), "unexpected timing " .. entry)
        assert(tonumber(age) == reply.at - observedAt, "reply age ignored cooldown")
        expected[id] = nil
    end
    assert(not next(expected), "a second request mask was lost on " .. channel)
end

-- The ferry is still fresh at request time but expires before the public slot.
sync, ledger = client()
ledger.Get(ferry).seenAt = now - ledger.FRESH + 100
ask(sync, "YELL", "First", "820")
advance(190)
assert(#sent.YELL == 2 and sent.YELL[2].text:match("^~RS|ttl=0|d=241:62:%d+:%x+$"))
assert(ledger.Get(ferry), "an expired reply should leave the saved clock intact")

-- The rider's own announcement already answers the request. Preserve
-- its hop count regardless of which was queued first.
for _, first in ipairs({ true, false }) do
    sync = client()
    if first then sync.Publish(boat) end
    ask(sync, "YELL", "First", "20")
    if not first then sync.Publish(boat) end
    advance(400)
    assert(#sent.YELL == 2 and sent.YELL[2].text:match("^~RS|ttl=3|d=241:62:%d+:%x+$"))
end

-- A matching guild response suppresses only the route it answered.
sync = client()
ask(sync, "GUILD", "First", "820")
sync.Receive("VYF1", "~RS|ttl=0|d=241:62:1:abcd", "GUILD", "Second")
advance(10)
assert(#sent.GUILD == 2 and sent.GUILD[2].text:match("^~RS|ttl=0|d=303:93:%d+:%x+$"))
-- Once a response goes out, the longer anti-spam window still applies.
advance(5)
ask(sync, "GUILD", "Third", "800")
advance(40)
assert(#sent.GUILD == 2, "replied twice to guild requests within a minute")

-- Switching sharing back on cannot revive replies cancelled by opting out.
sync = client()
ask(sync, "GUILD", "First", "20")
ask(sync, "YELL", "First", "20")
sync.Enabled(false)
sync.Enabled(true)
advance(400)
assert(#sent.GUILD == 1 and #sent.YELL == 1)
