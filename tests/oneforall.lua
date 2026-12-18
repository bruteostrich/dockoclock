local ns = ...
local path = "path-11457"
local key = "airship-zephras-mulgore:a"
local now = 125 * 2^32 / 1000 + 200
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

-- An absent, incompatible or incomplete provider cannot create a clock.
assert(not ns.OneForAll.Status() and #ns.Departures.List(now) == 0)
OneForAll = { TRANSPORT_TIMES = { routes = {} } }
local routes = OneForAll.TRANSPORT_TIMES.routes
for _, bad in ipairs({
    "restricted", { period = 0 }, { period = 300, {0, 60} },
    { period = 0/0, {0, 60}, {175, 205} },
    { period = 300, {0, 60}, {175, 300} },
    { period = 300, {0, 60}, {175, "restricted"} },
    { period = 300, {0, 60}, {175, 175} },
}) do
    routes.ZI_MU = bad
    assert(not ns.Standalone.Record(path) and #ns.Departures.List(now, true) == 25)
end

-- Synthetic schedule. The island is stop 2 even though it's side A.
routes.ZI_MU = { period = 300, q = 25, {0, 60}, {175, 205} }
local record = ns.Standalone.Record(path)
assert(record.source == "OneForAll" and not record.verified and record.uncertainty == 25)
assert(ns.OneForAll.Status() == "OneForAll 1 estimate")
local rows = ns.Departures.List(now)
assert(#rows == 2 and rows[1].key == key and rows[1].seconds == 5)
assert(rows[1].unconfirmed and not rows[1].age and rows[2].seconds == 160)
local sign = ns.Signs.SavedRow(key, nil, 0, now)
assert(sign.state.text == "Leaves in ~0:05" and not sign.state.age)
assert(ns.Signs.SavedRow(key, sign, 6, now+6).state.text == "Arrives in ~4:29")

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
assert(ns.Nauticus.Receive("NauticSync", "KWN4 4 C:^a7:0 xb5rM", "GUILD", "Crew"))
assert(ns.Standalone.Record(path).source == "Nauticus")
assert(ns.OneForAll.Status() == "OneForAll 0 estimates")
assert(ns.Ledger.Receive(path, 3000, now, "Mate", "GUILD", "1234"))
assert(ns.Standalone.Record(path).source == "peer")
assert(not ns.Departures.List(now)[1].unconfirmed)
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
assert(not ns.Standalone.Record(path) and #ns.Departures.List(now) == 0)
