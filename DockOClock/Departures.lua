local _, ns = ...
local Departures = {}
ns.Departures = Departures

local function earlier(a, b)
    -- Untimed stops follow the live departures in origin/destination order.
    if not a.seconds or not b.seconds then
        if a.seconds then return true end
        if b.seconds then return false end
        if a.origin ~= b.origin then return a.origin < b.origin end
        if a.destination ~= b.destination then return a.destination < b.destination end
        return a.key < b.key
    end
    if a.seconds ~= b.seconds then return a.seconds < b.seconds end
    return a.key < b.key
end

-- Every stop on a measured path has its own departure. Use the same server
-- second for the whole board, including both ends of a crossing.
function Departures.List(server, showUntimed)
    local rows = {}
    for id, path in pairs(ns.Paths) do
        local record = ns.Ledger.Get(id)
        if record or showUntimed then
            for _, pier in ipairs(path.stops) do
                local key = pier.id .. ":" .. pier.side
                local row = {
                    key = key, path = id, kind = path.kind, faction = path.faction,
                    origin = pier.name, destination = ns.Standalone.Stop(key).destination,
                }
                if record then
                    local arrival, departure = ns.Standalone.Countdown(path, pier, record.epochMs, server)
                    row.seconds, row.boarding = departure, arrival == 0
                    row.unconfirmed, row.source = not record.verified, record.source
                    row.age = math.max(0, server - record.seenAt)
                end
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, earlier)
    return rows
end
