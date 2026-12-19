local _, ns = ...
local ServerClock = {}
ns.ServerClock = ServerClock

-- The uncertainty values (seconds) are from OneForAll Forever 6.17.0's
-- Tripview timetable. The complete route data lives in Paths.lua.
-- No runtime dependency or observation is needed. The measured Mulgore
-- circuit differs from Tripview, so its error bound does not apply.
local uncertainty = {
    ["path-11167"] = 4, ["path-11391"] = 25, ["path-11398"] = 25,
    ["path-11616"] = 4, ["path-241"] = 4, ["path-285"] = 10,
    ["path-292"] = 4, ["path-293"] = 4, ["path-301"] = 10,
    ["path-302"] = 10, ["path-303"] = 10,
}

-- Stable identities let every board use the same display-only estimate.
-- Standalone.Predict reads the current clock on each sample, including
-- across a rollover. These records never go through Ledger or Sync.
local estimates = {}
for id, path in pairs(ns.Paths) do
    estimates[id] = {
        source = "Server clock", verified = false, period = path.period,
        -- The published error bounds predate the 1.60.2 ferry paths.
        uncertainty = not path.revised and uncertainty[id] or nil,
    }
end

function ServerClock.Get(id)
    return estimates[id]
end

function ServerClock.Status()
    local count = 0
    for id, estimate in pairs(estimates) do
        if ns.Standalone.Record(id) == estimate then count = count + 1 end
    end
    return string.format("Server clock %d estimate%s", count, count == 1 and "" or "s")
end
