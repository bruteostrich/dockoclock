local ns = ...
local boat, harbor = "boat-bootybay-ratchet", "boat-stormwind-auberdine"
local tanaris = "boat-tanaris-powderfuse"
local theramore = "boat-menethil-theramore"
local village = "boat-auberdine-ruttheran"
local southshore = "boat-menethil-southshore"
local tower, jungle = "zeppelin-orgrimmar-undercity", "zeppelin-orgrimmar-gromgol"
local northern = "zeppelin-undercity-gromgol"
local circuit = "boat-southshore-auberdine"
local sky = "airship-zephras-mulgore"
local services = {
    { id = boat, kind = "boat", from = "Booty Bay", to = "Ratchet", oneWay = false },
    { id = harbor, kind = "boat", from = "Stormwind Harbor", to = "Auberdine", oneWay = false },
    { id = tanaris, kind = "boat", from = "Steamwheedle Port", to = "Powderfuse Port", oneWay = false },
    { id = theramore, kind = "boat", from = "Menethil Harbor", to = "Theramore", oneWay = false },
    { id = village, kind = "boat", from = "Auberdine", to = "Rut'theran Village", oneWay = false },
    { id = southshore, kind = "boat", from = "Menethil Harbor", to = "Southshore",
      oneWay = true, circuit = true, nextLeg = "Auberdine" },
    { id = tower, kind = "zeppelin", from = "Orgrimmar", to = "Undercity", oneWay = false },
    { id = jungle, kind = "zeppelin", from = "Orgrimmar", to = "Grom'gol", oneWay = false },
    { id = northern, kind = "zeppelin", from = "Undercity", to = "Grom'gol", oneWay = false },
    { id = circuit, kind = "boat", from = "Southshore", to = "Auberdine",
      oneWay = true, circuit = true, nextLeg = "Menethil Harbor" },
    { id = sky, kind = "airship", from = "Valanaar Skydocks", to = "Mulgore", oneWay = false },
    { id = "rail", kind = "tram", from = "Station", to = "City", oneWay = false },
    { id = "flight", kind = "airship", from = "A", to = "B", oneWay = false },
    { id = "bad", kind = "boat", from = "Pier", to = "  ", oneWay = false },
}
local function row(id, side, yards, kind, color)
    -- Conflicting cached times ensure we query the stop itself.
    return { id = id, side = side, distanceYards = yards, kind = kind or "boat",
        statusColor = color, isBoarding = true, isTimed = true, arrSec = 0, depSec = 9 }
end

local function failure() error("provider failure") end
local function changed() end
local function mock()
    local api = { callbacks = {}, calls = {}, rows = {} }
    function api:GetAPIVersion() return 1 end
    function api:GetAllServices() return services end
    function api:RegisterCallback(event, fn) self.callbacks[event] = fn end
    function api:GetLocalDepartures() return self.rows end
    function api:GetNextArrival(id, side)
        local key = id .. ":" .. side
        self.calls[key] = (self.calls[key] or 0) + 1
        if self.query then return self.query(id, side) end
        return 84, 122, true, 2, "path-241", 31
    end
    return api
end

local function connect(api, expected)
    _G.VoyagerForeverAPI = api
    local addon = { Routes = ns.Routes, Timing = ns.Timing, Ledger = ns.Ledger }
    assert(loadfile("DockOClock/Voyager.lua"))("DockOClock", addon)
    local voyager = addon.Voyager
    assert(voyager.Connect(changed) == expected, voyager.Status())
    return voyager
end

local function exercise()
    connect(nil, false)
    for _, method in ipairs({ "GetAPIVersion", "GetAllServices", "GetLocalDepartures", "GetNextArrival" }) do
        local broken = mock()
        broken[method] = nil
        connect(broken, false)
    end
    for _, method in ipairs({ "GetAPIVersion", "GetAllServices" }) do
        for _, result in ipairs({ failure, function() return 2 end, function() return {} end }) do
            local broken = mock()
            broken[method] = result
            connect(broken, false)
        end
    end
    local optional = mock()
    optional.RegisterCallback = nil
    connect(optional, true)
    optional.RegisterCallback = failure
    connect(optional, true)

    local api = mock()
    local voyager = connect(api, true)
    assert(api.callbacks.FT_TIMETABLE_UPDATED == changed and api.callbacks.FT_CALIBRATED == changed)
    local ready = voyager.Status()
    local active, time = {}, 0
    local function poll(rows, ...)
        api.rows, api.calls, time = rows, {}, time + 1
        active = voyager.Read(active, time)
        local expected = {}
        for _, key in ipairs({ ... }) do
            assert(active[key] and api.calls[key] == 1, "expected one query for " .. key)
            assert(active[key].id .. ":" .. active[key].side == key)
            expected[key] = true
        end
        for key in pairs(active) do assert(expected[key], "unexpected stop " .. key) end
        for key in pairs(api.calls) do assert(expected[key], "unexpected query " .. key) end
    end

    local keys = ns.Routes.ByCreature
    local a, b = boat .. ":a", boat .. ":b"
    assert(keys[9559] == a and keys[9558] == b)
    local pier = row(boat, "a", 100)
    poll({ row(boat, "a", 101) })
    poll({ pier, pier }, a)
    assert(active[a].destination == "Ratchet" and active[a].state.text == "Arrives in 1:24")
    assert(active[a].state.age == 31 and active[a].state.routeId == "path-241")
    api.query = function() return 0, 38, true, 2, "path-241", 32 end
    poll({ pier }, a)
    assert(active[a].state.text == "Board now · Leaves in 0:38")
    api.query = function() return 252, 290, true, 2, "path-241", 33 end
    poll({ pier }, a)
    assert(active[a].state.text == "Departed · Next in 4:12")
    -- API v1 can provide age even when GetRouteState is unavailable.
    api.query = function() return 0, 38, true, 2, "path-241", 7200 end
    poll({ pier }, a)
    assert(active[a].state.text == "Leaves in ~0:38" and not active[a].state.boardedAt)
    api.query = function() return 252, 290, true, 2, "path-241", 7201 end
    poll({ pier }, a)
    assert(active[a].state.text == "Arrives in ~4:12")
    api.query = function() return { arrSec = 0, depSec = 38, isTimed = true } end
    poll({ pier }, a)
    assert(active[a].state.phase == "unknown")
    api.query = nil
    poll({ row(boat, "a", 115), row(boat, "b", 101) }, a)
    poll({ row(boat, "a", 116) })
    poll({ row(boat, "a", 110) })
    poll({ row(boat, "b", 0) }, b)
    assert(active[b].destination == "Booty Bay")

    assert(keys[260405] == tanaris .. ":a" and keys[260359] == tanaris .. ":b")
    api.query = function() return 0, 38, true, 1, "path-11391", 3 end
    poll({ row(tanaris, "a", 12) }, keys[260405])
    assert(active[keys[260405]].destination == "Powderfuse Port")
    assert(active[keys[260405]].state.text == "Board now · Leaves in 0:38")
    poll({ row(tanaris, "b", 15) }, keys[260359])
    assert(active[keys[260359]].destination == "Steamwheedle Port")
    assert(keys[10118] == village .. ":b")
    api.query = function() return 23, 83, true, 2, "path-293", 7 end
    poll({ row(village, "b", 177) }, keys[10118])
    assert(active[keys[10118]].destination == "Auberdine")
    assert(active[keys[10118]].state.text == "Arrives in 0:23")
    assert(keys[12716] == theramore .. ":b")
    api.query = function() return 22, 82, true, 2, "path-292", 7 end
    poll({ row(theramore, "b", 27) }, keys[12716])
    assert(active[keys[12716]].destination == "Menethil Harbor")
    assert(active[keys[12716]].state.text == "Arrives in 0:22")
    assert(keys[12658] == theramore .. ":a" and keys[12657] == southshore .. ":a")
    poll({ row(theramore, "a", 221) })
    poll({ row(theramore, "a", 220) }, keys[12658])
    assert(active[keys[12658]].screenOnly and active[keys[12658]].state.seconds)
    poll({ row(theramore, "a", 235) }, keys[12658])
    poll({ row(theramore, "a", 236) })
    poll({ row(theramore, "b", 201) })
    poll({ row(theramore, "b", 200) }, keys[12716])
    assert(active[keys[12716]].screenOnly and active[keys[12716]].state.seconds)
    poll({ row(theramore, "b", 215) }, keys[12716])
    poll({ row(theramore, "b", 216) })
    poll({ row(theramore, "b", 200, "boat", "cyan") })
    poll({ row(theramore, "a", 200, "boat", "cyan") })
    poll({ row(theramore, "a", 23) }, keys[12658])
    assert(active[keys[12658]].destination == "Theramore" and not active[keys[12658]].screenOnly)
    api.query = function() return 0, 31, true, 1, "path-11167", 4 end
    poll({ row(southshore, "a", 186) })
    poll({ row(southshore, "a", 185) }, keys[12657])
    assert(active[keys[12657]].screenOnly and active[keys[12657]].state.seconds)
    poll({ row(southshore, "a", 200) }, keys[12657])
    poll({ row(southshore, "a", 201) })
    poll({ row(southshore, "a", 150, "boat", "cyan") })
    poll({ row(circuit, "a", 160) })
    poll({ row(southshore, "a", 24) }, keys[12657])
    assert(active[keys[12657]].destination == "Southshore" and not active[keys[12657]].screenOnly)
    assert(keys[275270] == sky .. ":a" and keys[262502] == sky .. ":b")
    api.query = function(_, side)
        if side == "a" then return 0, 29, true, 1, "path-11457", 3 end
        return 176, 236, true, 1, "path-11457", 3
    end
    poll({ row(sky, "a", 25, "airship") }, keys[275270])
    assert(active[keys[275270]].destination == "Mulgore")
    assert(active[keys[275270]].state.text == "Board now · Leaves in 0:29")
    poll({ row(sky, "b", 10, "airship") }, keys[262502])
    assert(active[keys[262502]].destination == "Zephras Isle")
    assert(active[keys[262502]].state.text == "Arrives in 2:56")
    poll({ row(sky, "a", 25, "zeppelin"), row(sky, "b", 10, "boat") })
    api.query = nil

    poll({ row("rail", "a", 10, "tram"), row("flight", "a", 10, "airship"),
        row("bad", "a", 2), row("missing", "a", 2), row("path-241", "a", 2),
        row(boat, "a", 10, "zeppelin"), row(circuit, "b", 15), row(boat, "c", 2),
        row(boat, "b", 0, "boat", "cyan"), row(boat, "a", -1), row(boat, "a", "12"),
        row(boat, "a", nil), row(boat, "a", 0 / 0), {}, false })
    local leg = row(circuit, "a", 15)
    assert(keys[276316] == circuit .. ":a")
    leg.to = "Auberdine via Menethil Harbor"
    poll({ leg }, circuit .. ":a")
    assert(active[circuit .. ":a"].destination == "Auberdine")
    assert(keys[276318] == harbor .. ":a")
    poll({ row(harbor, "a", 90) }, keys[276318])
    assert(active[keys[276318]].destination == "Auberdine")
    poll({ row(harbor, "b", 12) }, harbor .. ":b")
    assert(not active[keys[276318]] and active[harbor .. ":b"].destination == "Stormwind Harbor")

    local orgrimmar = { row(tower, "a", 20, "zeppelin"), row(jungle, "a", 40, "zeppelin") }
    api.query = function(id)
        if id == tower then return 0, 38, true, 1, "path-302", 5 end
        return 68, 83, false
    end
    poll(orgrimmar, keys[9564], keys[12136])
    assert(active[keys[9564]].destination == "Undercity" and active[keys[9564]].state.phase == "boarding")
    assert(active[keys[12136]].destination == "Grom'gol" and active[keys[12136]].state.phase == "unknown")
    api.query = function(id)
        if id == tower then failure() end
        return 0, 38, true, 1, "path-285", 2700
    end
    poll(orgrimmar, keys[9564], keys[12136])
    assert(active[keys[9564]].state.text == "Waiting for timing" and voyager.Status() ~= ready)
    assert(active[keys[12136]].state.text == "Board now · Leaves in 0:38")
    api.query = function() return 200, 230, true, 1, "path-302", 1 end
    poll(orgrimmar, keys[9564], keys[12136])
    assert(active[keys[9564]].state.phase == "waiting" and voyager.Status() == ready)
    api.query = nil
    -- The two ends of the same zeppelin line have different screen ranges.
    local function durotar(yards)
        return { row(tower, "a", yards, "zeppelin"), row(jungle, "a", yards, "zeppelin") }
    end
    poll(durotar(296))
    poll(durotar(281))
    poll(durotar(280), keys[9564], keys[12136])
    assert(active[keys[9564]].screenOnly and active[keys[12136]].screenOnly)
    poll(durotar(295), keys[9564], keys[12136])
    poll(durotar(296))
    local function undercity(yards)
        return { row(tower, "b", yards, "zeppelin"), row(northern, "a", yards, "zeppelin") }
    end
    poll(undercity(161))
    poll(undercity(160), keys[9566], keys[3150])
    assert(active[keys[9566]].screenOnly and active[keys[3150]].screenOnly)
    poll(undercity(175), keys[9566], keys[3150])
    poll(undercity(176))
    poll({ row(jungle, "b", 120, "zeppelin"), row(northern, "b", 120, "zeppelin") })
    poll({ row(tower, "b", 36, "zeppelin"), row(northern, "a", 11, "zeppelin") }, keys[9566], keys[3150])
    assert(not active[keys[9566]].screenOnly and not active[keys[3150]].screenOnly)
    assert(active[keys[9566]].destination == "Orgrimmar")
    assert(active[keys[3150]].destination == "Grom'gol")
    poll({ row(jungle, "b", 12, "zeppelin"), row(northern, "b", 18, "zeppelin") }, keys[3149], keys[12137])
    assert(active[keys[3149]].destination == "Orgrimmar")
    assert(active[keys[12137]].destination == "Undercity")

    local read = api.GetLocalDepartures
    api.GetLocalDepartures = failure
    poll({ pier })
    assert(voyager.Status() ~= ready)
    api.GetLocalDepartures = read
    poll(nil)
    poll({ pier }, a)
    assert(voyager.Status() == ready)
    _G.VoyagerForeverAPI = nil
    poll({ pier })
    assert(voyager.Status() ~= ready)

    -- Route-state callbacks can carry an update while we are away. Only
    -- remember the right route and period, never the placeholder countdown.
    local server, path = 1797350400, "path-241"
    function GetServerTime() return server end
    ns.Ledger.Open({}, "Harbor")
    api = mock()
    api.rows = { pier }
    api.query = function() return 68, 83, false end
    local raw = { routeId = path, periodMs = 1, epochMs = 60000, seenAt = server, trustTier = 1, verified = true }
    function api:GetRouteState(id) if id == path then return raw end end
    _G.VoyagerForeverAPI = api
    assert(ns.Voyager.Connect(changed))
    local fallback = ns.Voyager.Read({}, 1)[a]
    assert(not ns.Ledger.Get(path) and fallback.record.source == "Server clock" and fallback.state.unconfirmed)
    raw.periodMs = ns.Paths[path].period
    api.callbacks.FT_CALIBRATED("FT_CALIBRATED", path)
    local ride = assert(ns.Ledger.Get(path))
    assert(ride.tier == 1 and ride.verified and ride.source == "voyager")
    server = server + 599
    raw.epochMs, raw.seenAt, raw.trustTier = 80000, server, 2
    api.callbacks.FT_TIMETABLE_UPDATED("FT_TIMETABLE_UPDATED", path)
    assert(ns.Ledger.Get(path) == ride)
    server = server + 1
    api.callbacks.FT_TIMETABLE_UPDATED("FT_TIMETABLE_UPDATED", path)
    local correction = assert(ns.Ledger.Get(path))
    assert(correction.epochMs == 80000 and correction.tier == 2)
    server = server + 86400
    raw.verified, raw.trustTier, raw.seenAt, raw.epochMs = false, 3, server, 90000
    api.query = function() return 0, 10, true, 3, path, 0 end
    local kept = ns.Voyager.Read({}, 2)[a]
    assert(kept.record == correction and kept.state.unconfirmed and kept.state.text:find("~"))
    -- The provider can lose either API result independently. Ignore any
    -- placeholders and recompute the current stop from its saved cycle.
    raw = nil
    local measured = ns.Paths[path]
    local prior = {}
    for i, query in ipairs({
        failure, function() end,
        function() return 68, 83, false, nil, "path-302" end,
        function() return 0, 0, true, 2, path, 15 end,
        function() return "84", 122, true, 2, path, 15 end,
        function() return 0, 10, true, 2, "path-302", 15 end,
        function() return 20, 10, true, 2, path, 0 end,
    }) do
        api.query = query
        server = server + 1
        prior = ns.Voyager.Read(prior, i + 2)
        local recovered = prior[a]
        local arrive, depart = ns.Standalone.Countdown(measured, measured.stops[2], correction.epochMs, server)
        assert(recovered.record == correction and recovered.state.seconds == (arrive > 0 and arrive or depart),
            "lost the saved timing on unusable arrival result " .. i)
        assert(recovered.state.age == server - correction.seenAt)
        assert(recovered.state.unconfirmed and recovered.state.text:find("~"))
    end
    -- A newer measured phase is usable even if the separate arrival query fails.
    raw = { routeId = path, periodMs = measured.period, epochMs = 90000, seenAt = server, trustTier = 1, verified = true }
    api.query = failure
    local newer = ns.Voyager.Read(prior, 10)[a]
    assert(newer.record.epochMs == 90000 and newer.state.seconds and newer.state.phase ~= "departed")
    assert(not newer.state.unconfirmed)
    ns.Ledger.Open({}, "Other")
    raw.verified, raw.trustTier = false, 3
    api.query = function() return 0, 10, true, 3, path, 0 end
    local provisional = ns.Voyager.Read({}, 5)[a]
    local arrival, departure = ns.Standalone.Predict(a, provisional.record, server)
    assert(provisional.state.unconfirmed and provisional.state.seconds == (arrival > 0 and arrival or departure))
    raw = nil
    api.query = function() return 68, 83, false end
    server = server + 86400
    local estimate = ns.Voyager.Read({}, 6)[a].state
    assert(estimate.unconfirmed and estimate.text:find("~"))
end

local saved = _G.VoyagerForeverAPI
local ok, err = pcall(exercise)
_G.VoyagerForeverAPI = saved
assert(ok, err)
