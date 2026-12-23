local _, ns = ...
local Departures = {}
ns.Departures = Departures

local function earlier(a, b)
    -- Untimed stops follow the live countdowns in origin/destination order.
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

-- Keep the same FROM -> TO leg in both views. Its arrival uses the next
-- physical stop's clock, including the wrap from Auberdine to Menethil.
function Departures.List(server, showUntimed, arrivals)
    local rows = {}
    for id, path in pairs(ns.Paths) do
        local record = ns.Standalone.Record(id)
        if record or showUntimed then
            for _, pier in ipairs(path.stops) do
                local key = pier.id .. ":" .. pier.side
                local stop = ns.Standalone.Stop(key)
                local row = {
                    key = key, path = id, kind = path.kind, faction = path.faction,
                    origin = pier.name, destination = stop.destination,
                    arrivalKey = arrivals and stop.destinationKey or nil,
                }
                if record then
                    local arrival, departure = ns.Standalone.Predict(row.arrivalKey or key, record, server)
                    local estimate, stale = ns.Ledger.IsEstimate(record, server)
                    row.unconfirmed, row.source = estimate, record.source
                    local docked = arrival == 0 and not stale
                    if arrivals then
                        row.seconds, row.arrived = arrival, docked
                    else
                        row.seconds, row.boarding = departure, docked
                    end
                    row.age = record.seenAt and math.max(0, server - record.seenAt)
                end
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, earlier)
    return rows
end
