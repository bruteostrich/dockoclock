local ns = ...
local path = "path-11457"
local key = "airship-zephras-mulgore:a"
-- 221.976 s after the counter wraps, five seconds left at Zephras.
local now = 1799591519
local saved, sent = {}, {}
function GetServerTime() return now end
function UnitFactionGroup() return "Horde" end
function UnitPosition() return 1974.3, 1001.6, 0, 2991 end
function UnitFullName() return "Rider", "Harbor" end
function IsInGuild() return true end
function issecretvalue(v) return v == "restricted" end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(_, packet)
        sent[#sent + 1] = packet
        return 0
    end,
}
ns.Ledger.Open(saved, "Harbor")
ns.Nauticus.Start("Harbor")
assert(ns.Sync.Start() and ns.Nauticus.Enable(true))

-- Every route has an independent estimate before another addon loads.
assert(not OneForAll and not ns.ServerClock.Get("path-missing"))
assert(ns.ServerClock.Status() == "Server clock 12 estimates")
local function estimates(arrivals)
    local byKey, rows = {}, ns.Departures.List(now, false, arrivals)
    assert(#rows == 25)
    for _, row in ipairs(rows) do
        local id = arrivals and row.arrivalKey or row.key
        assert(not byKey[id] and row.unconfirmed and row.source == "Server clock")
        assert(row.seconds >= 0 and not row.age and not ns.Ledger.Get(row.path))
        local estimate = ns.Standalone.Record(row.path)
        assert(not estimate.seenAt and not estimate.calibration and not estimate.verified)
        byKey[id] = row.seconds
    end
    return byKey
end
local departures, arrivals = estimates(false), estimates(true)
assert(departures[key] == 5 and arrivals[key] == 0)
assert(departures["airship-zephras-mulgore:b"] == 220 and arrivals["airship-zephras-mulgore:b"] == 160)
local record = ns.Standalone.Record(path)
assert(record.source == "Server clock" and not record.uncertainty and ns.Paths[path].period == 378500)
local sign = ns.Signs.SavedRow(key, nil, 0, now)
assert(sign.state.text == "Leaves in ~0:05" and not sign.state.age)
assert(ns.Signs.SavedRow(key, sign, 6, now+6).state.text == "Arrives in ~5:17")

-- An installed addon can change its timetable or become unreadable without
-- changing any board. In particular, keep the measured Horde Skycutter.
OneForAll = { TRANSPORT_TIMES = { routes = {
    ZI_MU = { period = 346.75970, q = 25, {78.518, 138.518}, {241.91, 271.91} },
    SW_AU = "restricted",
} } }
local withAddon = estimates(false)
for id, value in pairs(departures) do assert(withAddon[id] == value, id) end
OneForAll = setmetatable({}, { __index = function() error("external timetable accessed") end })
assert(ns.Standalone.Record(path) == record)

-- No reports, no saved data. A nearby pier still asks for real timings.
ns.Sync.Receive("VYF1", "~RR|v=1.0.3|m=8|h=000000", "GUILD", "Crew")
ns.Sync.Publish(path)
assert(#sent == 0 and not ns.Ledger.Origin(path))
local active = ns.Standalone.Read({}, 1)
assert(active[key].record == record and active[key].state.text == sign.state.text)
assert(#sent > 0)
for _, packet in ipairs(sent) do assert(packet:find("|m=fff|", 1, true)) end
assert(not next(saved.Harbor) and not next(DockOClockNauticus.Harbor))

-- Timetables are local and still work with message reception disabled.
ns.Sync.Enabled(false)
ns.Nauticus.Enable(false)
assert(ns.Standalone.Record(path) == record)
assert(ns.Nauticus.Enable(true))
-- A Nauticus estimate for the 347 s Horde schedule must not replace
-- the measured 378.5 s one. A confirmed player report still takes priority.
assert(ns.Nauticus.Receive("NauticSync", "KWN4 4 C:^a7:0 xb5rM", "GUILD", "Crew"))
assert(ns.Standalone.Record(path) == record and ns.ServerClock.Status() == "Server clock 12 estimates")
assert(ns.Ledger.Receive(path, 3000, now, "Mate", "GUILD", "1234"))
assert(ns.Standalone.Record(path).source == "peer")
assert(ns.ServerClock.Status() == "Server clock 11 estimates")
local confirmed = 0
for _, row in ipairs(ns.Departures.List(now)) do
    if row.path == path then
        assert(not row.unconfirmed and row.source == "peer")
        confirmed = confirmed + 1
    else
        assert(row.unconfirmed and row.source == "Server clock")
    end
end
assert(confirmed == 2)
assert(ns.Ledger.Observe(path, now * 1000.0 - ns.Paths[path].stops[2].arrival))
now = now + 7 * 86400
assert(ns.Standalone.Record(path).source == "local")
ns.Ledger.Open({}, "Elsewhere")
ns.Nauticus.Start("Elsewhere")
assert(ns.Standalone.Record(path) == record)
assert(ns.Ledger.Import(path, 2000, now - 86400, 2, true))
assert(ns.Standalone.Record(path).source == "voyager")
ns.Ledger.Open({}, "New")
OneForAll = nil
assert(ns.Standalone.Record(path) == record and #ns.Departures.List(now) == 25)
local safe = "NST1 KWN4 4 1,4:wiF,5:6[5:0,B:&k4::1,C:/'7:0 vw#vl"
assert(ns.Nauticus.Channel(safe, "Crew", nil, nil, nil, nil, nil, nil, "NauticusSync119"))
assert(ns.Standalone.Record("path-241").source == "Nauticus" and ns.Standalone.Record(path) == record)
for id in pairs(ns.Paths) do
    if id ~= path then assert(ns.Ledger.Observe(id, 2000)) end
end
assert(ns.ServerClock.Status() == "Server clock 1 estimate")
