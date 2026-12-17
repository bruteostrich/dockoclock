local _, ns = ...
local OneForAll = {}
ns.OneForAll = OneForAll

-- OneForAll 6.17.0 exposes the Azeroth Tripview timetable at runtime.
-- Match the ordered physical stops in Paths.lua, independent of which
-- direction is called side A. No observations or phase offsets are shared.
local routes = {
    ["path-11167"] = "MH_AU", ["path-11391"] = "RG_TA",
    ["path-11398"] = "ZI_DA", ["path-11457"] = "ZI_MU",
    ["path-11616"] = "SW_AU", ["path-241"] = "RA_BB",
    ["path-285"] = "OG_GG", ["path-292"] = "MH_TH",
    ["path-293"] = "RT_AU", ["path-301"] = "UC_GG",
    ["path-302"] = "OG_UC", ["path-303"] = "FM_FC",
}
local cache = {}

local function readable(value, kind)
    return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function timetable()
    local addon = _G.OneForAll
    local data = readable(addon, "table") and addon.TRANSPORT_TIMES
    return readable(data, "table") and readable(data.routes, "table") and data.routes
end

local function seconds(value, limit)
    return readable(value, "number") and value >= 0 and value < limit
end

function OneForAll.Get(id)
    local all = timetable()
    local route = all and all[routes[id]]
    if not readable(route, "table") then return end
    local cached = cache[id]
    if cached and cached.route == route then return cached end

    local path, period = ns.Paths[id], route.period
    if not path or #route ~= #path.stops or not seconds(period, 1000) or period == 0 then return end
    local stops = {}
    for i, pier in ipairs(path.stops) do
        local dock = route[i]
        if not readable(dock, "table") or not seconds(dock[1], period)
            or not seconds(dock[2], period) or dock[1] == dock[2] then return end
        stops[pier.id .. ":" .. pier.side] = {
            arrival = dock[1] * 1000.0, departure = dock[2] * 1000.0,
        }
    end
    cache[id] = {
        source = "OneForAll", verified = false, route = route, stops = stops,
        period = period * 1000.0, uncertainty = seconds(route.q, period) and route.q or nil,
    }
    return cache[id]
end

-- Match OneForAll.TransportTime's server clock. The 32-bit millisecond
-- counter wraps about every 49.7 days. Recompute the origin for each
-- sample so a board left open across the boundary follows the new loop.
local WRAP = 4294967296.0
function OneForAll.Predict(key, record, server)
    local origin = math.floor((server - 1) * 1000.0 / WRAP) * WRAP
    return ns.Standalone.Countdown(record, record.stops[key], origin, server)
end

function OneForAll.Status()
    if not timetable() then return end
    local count = 0
    for id in pairs(routes) do
        local record = ns.Standalone.Record(id)
        if record and record.source == "OneForAll" then count = count + 1 end
    end
    return string.format("OneForAll %d estimate%s", count, count == 1 and "" or "s")
end
