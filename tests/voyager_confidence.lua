local ns = ...
local ledger, server = ns.Ledger, 1797350400
function GetServerTime() return server end
local id, key = "path-303", "boat-feathermoon:a"
local epoch = (server * 1000.0) % ns.Paths[id].period
local db = {}
ledger.Open(db, "Realm")
local record = assert(ledger.Import(id, epoch, server - 7199, 2, true))

-- The ferry is already docked as the import crosses two hours. Keep
-- counting on every board without turning a prediction into a prompt.
local function check(rough, left)
    local row = {}
    ns.Standalone.Apply(row, key, nil, 42, server, record)
    assert(row.state.seconds == left and row.state.unconfirmed == rough)
    assert(row.state.text == (rough and "Leaves in ~0:" or "Board now · Leaves in 0:") .. left)
    local captain = ns.Standalone.CaptainRow(id, 42, server)
    assert(captain.dockKey == key and captain.state.unconfirmed == rough)
    assert(captain.state.text == (rough and "Leaves in ~0:" or "Leaves in 0:") .. left)
    local count = 0
    for _, inbound in ipairs({false, true}) do
        for _, trip in ipairs(ns.Departures.List(server, false, inbound)) do
            if (trip.arrivalKey or trip.key) == key then
                assert(trip.seconds == (inbound and 0 or left) and trip.unconfirmed == rough)
                local status = inbound and "arrived" or "boarding"
                assert(trip[status] == (not rough))
                count = count + 1
            end
        end
    end
    assert(count == 2)
end
check(false, 30)
server = server + 1
check(true, 29)
ledger.Open(db, "Realm")
assert(ledger.Get(id) == record and record.verified and record.tier == 2)
check(true, 29)
record = assert(ledger.Import(id, epoch, server, 2, true))
check(false, 29)

-- A stale verified cache entry should not erase the pending second vote.
ledger.Open({}, "Elsewhere")
assert(ledger.Receive(id, epoch, server - 45, "First", "PARTY", "1111"))
local first = ledger.Get(id)
local kept, useSaved = ledger.Import(id, 100, server - 10800, 2, true)
assert(not first.verified and kept == first and useSaved)
assert(ledger.Receive(id, epoch, server - 30, "Second", "PARTY", "2222"))
assert(ledger.Get(id).verified and not ledger.IsEstimate(ledger.Get(id), server + 86400))
assert(ledger.Observe(id, epoch))
assert(not ledger.IsEstimate(ledger.Get(id), server + 86400))
