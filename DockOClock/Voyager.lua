local _, ns = ...
local Voyager = {}
ns.Voyager = Voyager

local api, stops
local status = "not connected"

function Voyager.Status()
    return status
end

-- Read the measured offset through Voyager's public API. The numbers from
-- GetNextArrival are rounded and can be placeholders when timing is absent.
local function remember(id, calibrated)
    if type(api.GetRouteState) ~= "function" or not ns.Paths[id] then return end
    local ok, route = pcall(api.GetRouteState, api, id)
    if not ok or (issecretvalue and issecretvalue(route)) or type(route) ~= "table" then return end
    if issecretvalue and (issecretvalue(route.routeId) or issecretvalue(route.periodMs)
        or issecretvalue(route.epochMs) or issecretvalue(route.seenAt)
        or issecretvalue(route.trustTier) or issecretvalue(route.verified)) then return end
    if route.routeId ~= id then return end
    local path, epoch = ns.Paths[id], route.epochMs
    if path.vyf and route.periodMs == path.vyf.period then
        epoch = ns.Ledger.Rebase(path.vyf, path, epoch, route.seenAt)
        if not epoch then return end
    elseif route.periodMs ~= path.period then return end
    return ns.Ledger.Import(id, epoch, route.seenAt, route.trustTier, route.verified, calibrated)
end

function Voyager.RefreshRoutes()
    if api and api == _G.VoyagerForeverAPI and type(api.GetRouteState) == "function" then
        for id in pairs(ns.Paths) do remember(id) end
    end
end

function Voyager.Connect(changed)
    local candidate = _G.VoyagerForeverAPI
    if type(candidate) ~= "table" then
        status = "unavailable"
        return false
    end
    status = "incompatible API"
    for _, name in ipairs({ "GetAPIVersion", "GetAllServices", "GetLocalDepartures", "GetNextArrival" }) do
        if type(candidate[name]) ~= "function" then return false end
    end
    local ok, version = pcall(candidate.GetAPIVersion, candidate)
    if not ok or version ~= 1 then return false end
    local loaded, services = pcall(candidate.GetAllServices, candidate)
    if not loaded or type(services) ~= "table" then return false end
    stops = ns.Routes.Index(services)
    if not next(stops) then
        status = "no compatible services"
        return false
    end
    api = candidate
    status = "API v1 ready"
    -- Capture updates even when the player is away from the pier.
    local callback = changed
    if type(api.GetRouteState) == "function" then
        Voyager.RefreshRoutes()
        callback = function(event, id)
            if type(id) == "string" and not (issecretvalue and issecretvalue(id)) then
                remember(id, event == "FT_CALIBRATED")
            end
            changed(event, id)
        end
    end
    if type(api.RegisterCallback) == "function" then
        for _, event in ipairs({ "FT_TIMETABLE_UPDATED", "FT_CALIBRATED" }) do
            pcall(api.RegisterCallback, api, event, callback)
        end
    end
    return true
end

-- Use local rows solely to find nearby stops. Their embedded times may
-- describe a different side. Always ask for the specific boarding side.
function Voyager.Read(previous, now)
    if not api or api ~= _G.VoyagerForeverAPI then
        status = "unavailable"
        return {}
    end
    local ok, rows = pcall(api.GetLocalDepartures, api)
    if not ok or type(rows) ~= "table" then
        status = "local departures unavailable"
        return {}
    end
    status = "API v1 ready"
    local active = ns.Routes.Nearby(stops, rows, previous)
    for key, stop in pairs(active) do
        local prior = previous[key] and previous[key].state
        local info = ns.Standalone and ns.Standalone.Stop(key)
        local success, arrival, departure, timed, tier, routeId, age =
            pcall(api.GetNextArrival, api, stop.id, stop.side)
        -- GetRouteState is independent of the arrival query. Only look up the
        -- path mapped to this pier, even if the query names another route.
        local record, useSaved
        if info then record, useSaved = remember(info.path) end
        if previous[key] and previous[key].record ~= record then prior = nil end
        if not success then
            status = "arrival query failed"
            stop.state = ns.Timing.Evaluate(nil, now, key)
        elseif info and not (issecretvalue and issecretvalue(routeId)) and type(routeId) == "string"
            and routeId ~= info.path and ns.Paths[routeId] then
            stop.state = ns.Timing.Evaluate(nil, now, key)
        else
            stop.record = record
            stop.state = ns.Timing.Evaluate(prior, now, key, arrival, departure, timed, tier, routeId, age,
                ns.Ledger.RoughVoyager(age) or (record and ns.Ledger.IsEstimate(record, GetServerTime())))
        end
        -- Prefer the corrected clock on every board, even when Voyager
        -- also returned a live countdown computed on its older schedule.
        local saved
        -- On the changed ferries a raw countdown has no schedule or
        -- observation date. Use only a dated sighting or the new estimate.
        if info and (ns.Paths[info.path].revised or useSaved or not stop.state.seconds) then
            saved = record or ns.Standalone.Record(info.path)
        elseif info then
            local known = record or ns.Ledger.Get(info.path)
            if ns.Paths[info.path].vyf or (known and known.calibration and known.calibration.period) then
                saved = known
            end
        end
        if saved then ns.Standalone.Apply(stop, key, previous[key], now, GetServerTime(), saved) end
    end
    return active
end
