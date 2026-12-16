-- Use the same acceptance window for storing reports and for acting on
-- overheard packets, even when the route already has a better record.
local ns = ...
local ledger, id = ns.Ledger, "path-241"
local now, db = 1797350400, {}
function GetServerTime() return now end
ledger.Open(db, "Harbor")
local valid = ledger.ValidReport
assert(valid(id, 0, now, now))
assert(valid(id, ns.Paths[id].period + 500, now - 7199, now))
assert(valid(id, (now - 29) * 1000.0, now - 30, now))
assert(not valid(id, (now - 28) * 1000.0, now - 30, now))
assert(not valid(id, ns.Paths[id].period + 501, now, now))
assert(not valid(id, 0, now - 7200, now))
assert(not valid(id, 0, now + 1, now))
assert(not valid("invalid", 0, now, now))
assert(not valid(id, 0/0, now, now))

-- Measure priority from our own ride. Delayed reports must still be newer.
for _, channel in ipairs({ "GUILD", "BNET" }) do
    assert(ledger.Observe(id, 50000))
    now = now + 599
    assert(not ledger.Receive(id, 100000, now, "Friend", channel, "abcd"))
    now = now + 1
    assert(not ledger.Receive(id, 100000, now - 600, "Friend", channel, "abcd"))
    assert(ledger.Receive(id, 100000, now - 1, "Friend", channel, "abcd"))
    assert(ledger.Get(id).tier == 2 and ledger.Get(id).epochMs == 100000)
end

-- Even matching public reports cannot shorten the 45-minute window.
assert(ledger.Observe(id, 50000))
now = now + 2699
for _, phase in ipairs({ 50000, 120000 }) do
    assert(not ledger.Receive(id, phase, now, "A", "PARTY", "1111"))
    assert(not ledger.Receive(id, phase, now, "B", "YELL", "2222"))
end
assert(ledger.Get(id).source == "local" and ledger.Get(id).epochMs == 50000)
now = now + 1
assert(not ledger.Receive(id, 120000, now, "B", "YELL", "2222"))
assert(not ledger.Receive(id, 120000, now, "C", "RAID", "2222"))
assert(ledger.Receive(id, 120000, now, "A", "PARTY", "1111"))
assert(ledger.Get(id).tier == 3 and ledger.Get(id).epochMs == 120000)

-- A weeks-old guild timing keeps counting until a confirmed correction.
now = now + 1
assert(ledger.Receive(id, 80000, now, "Friend", "GUILD", "abcd"))
now = now + 14 * 86400
ledger.Open(db, "Harbor")
assert(ledger.Get(id).epochMs == 80000 and ledger.Get(id).verified)
assert(not ledger.Receive(id, 160000, now, "A", "YELL", "1111"))
assert(ledger.Get(id).epochMs == 80000)
assert(ledger.Receive(id, 160000, now, "B", "PARTY", "2222"))
assert(ledger.Get(id).epochMs == 160000)

-- A matching refresh must not pass local ride priority to a peer. Preserve
-- the calibrated phase and signal an update without triggering a new relay.
assert(ledger.Observe(id, 50000))
now = now + 1200
local original = ledger.Get(id)
assert(not ledger.Receive(id, 51000, now - 1, "Guild", "GUILD", "1234"))
local changed, fresh = ledger.Receive(id, 51000, now, "Guild", "GUILD", "1234")
local record = ledger.Get(id)
assert(changed and not fresh and record == original and record.epochMs == 50000)
assert(record.tier == 2 and record.source == "peer" and ledger.Origin(id) == "1234")

-- The first public vote is newer. Give it credit and consume both votes.
now = now + 1300
assert(not ledger.Receive(id, 54000, now - 5, "First", "PARTY", "1111"))
changed, fresh = ledger.Receive(id, 50000, now - 30, "Second", "YELL", "2222")
record = ledger.Get(id)
assert(changed and not fresh and record.tier == 3 and record.verified)
assert(record.epochMs == 50000 and record.seenAt == now - 5 and ledger.Origin(id) == "1111")
-- 58s would agree with the previous 54s vote, but needs two new votes.
assert(not ledger.Receive(id, 58000, now, "Third", "PARTY", "3333"))
assert(ledger.Get(id).epochMs == 50000)

-- Peer origin hashes do not persist through reload. An unknown origin
-- cannot confirm another report or block two known origins from agreeing.
record.tier = 1
ledger.Open(db, "Harbor")
assert(not ledger.Origin(id) and ledger.Get(id).tier == 3)
ledger.Open({}, "Elsewhere")
assert(ledger.Receive(id, 0, now, "Unknown", "YELL", "0000"))
assert(not ledger.Get(id).verified)
assert(not ledger.Receive(id, 0, now, "First", "YELL", "1111"))
assert(not ledger.Receive(id, 0, now, "Unknown2", "YELL", "3333+0000"))
assert(not ledger.Receive(id, 0, now, "Relay", "PARTY", "1111+2222"))
assert(ledger.Receive(id, 0, now, "Second", "YELL", "2222"))
assert(ledger.Get(id).verified and ledger.Origin(id) == "2222")
