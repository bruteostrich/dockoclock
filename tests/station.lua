-- Exercise the actual station, atlas, sound effects and ledger in a mock UI.
local ns = ...
local frames, panel, close, played, stopped = {}, nil, nil, {}, {}
local checkbox, prefs, tabs = nil, {}, {}
local now, base, db = 0, 1797350400, {}
function GetTime() return now end
function GetServerTime() return base + math.floor(now) end
function GetGameTime() return 18, 42 end
function PlaySoundFile(path)
    played[#played + 1] = assert(path:match("Media\\(%w+)%.ogg$"))
    return true, #played
end
function StopSound(id) stopped[#stopped+1] = id end
UIParent = { GetWidth = function() return 1024 end, GetHeight = function() return 640 end }
UISpecialFrames = {}

local object = {}
local function new(kind)
    return setmetatable({ kind = kind, visible = true, points = {} }, { __index = object })
end
function object:SetSize(w,h) self.w, self.h = w,h end
function object:SetHeight(h) self.h = h end
function object:SetScale(s) self.scale = s end
function object:SetHitRectInsets() end
function object:SetChecked(v) self.checked = v end
function object:GetChecked() return self.checked end
function object:ClearAllPoints() self.points = {} end
function object:SetPoint(pos, ref, anchor, x, y)
    self.points[pos] = {anchor, x, y}
    if self.kind == "OVERLAY" then self.hinge = ref end
end
function object:Show() self.visible = true end
function object:Hide()
    if self.visible and self.OnHide then self:OnHide() end
    self.visible = false
end
function object:IsShown() return self.visible end
function object:SetScript(event, fn) self[event] = fn end
function object:SetText(text) self.text = text end
function object:SetTexCoord(...) self.uv = {...} end
function object:SetTexture(path) self.art = path end
function object:SetColorTexture(...) self.color = {...} end
object.SetTextColor, object.SetVertexColor = object.SetColorTexture, object.SetColorTexture
function object:StartMoving() self.moving = true end
function object:StopMovingOrSizing() self.moving = false end
for _, name in ipairs({"SetClampedToScreen", "SetMovable", "RegisterForDrag", "EnableMouse",
                        "SetFrameStrata", "SetJustifyH"}) do
    object[name] = function() end
end
function object:CreateTexture(_, layer)
    local region = new(layer)
    self.regions[#self.regions+1] = region
    return region
end
function object:CreateFontString(_, layer, font)
    local region = self:CreateTexture(nil, layer)
    region.font = font
    return region
end
function CreateFrame(kind, name, parent, template)
    local frame = new(kind)
    frame.regions = {}
    if parent == UIParent then
        assert(name == "DockOClockStation" and not panel)
        panel = frame
    else
        assert(parent == panel)
    end
    if kind == "Button" then
        if template == "UIPanelCloseButton" then close = frame
        else assert(not template); tabs[#tabs+1] = frame end
    end
    if kind == "CheckButton" then assert(template == "UICheckButtonTemplate"); checkbox = frame end
    frames[#frames+1] = frame
    return frame
end

local function step(t)
    now = t
    if panel.OnUpdate then panel:OnUpdate() end
end
local atlas = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:-~.'?/"
local function glyph(tex)
    local index = 8*math.floor(tex.uv[3]*8) + math.floor(tex.uv[1]*8)+1
    return atlas:sub(index,index)
end
local function readHalf(half)
    -- A prefix added to an existing row can be created after its digits.
    table.sort(half, function(a,b) return a.points.TOPLEFT[2] < b.points.TOPLEFT[2] end)
    local right = 0
    for i, tex in ipairs(half) do
        local x = tex.points.TOPLEFT[2]
        assert(x >= right, "overlapping station flaps")
        right, half[i] = x + tex.w, glyph(tex)
    end
    return table.concat(half)
end
local function readRows()
    local rows = {}
    for _, f in ipairs(frames) do
        if f.visible and f.h == 28 then
            local top, bottom = {}, {}
            for _, tex in ipairs(f.regions) do
                if tex.visible and tex.uv then
                    assert(tex.kind == "ARTWORK")
                    local x = tex.points.TOPLEFT[2]
                    assert(x >= 0 and x+tex.w <= f.w)
                    local half = (tex.uv[3]*512)%64 == 2 and top or bottom
                    half[#half+1] = tex
                end
            end
            local text = readHalf(top)
            assert(text == readHalf(bottom))
            local index = (-f.points.TOPLEFT[3]-86)/28+1
            assert(index == math.floor(index) and not rows[index])
            rows[index] = text
        end
    end
    return rows
end
local function caption(text)
    for _, f in ipairs(frames) do
        if f.visible then
            for _, part in ipairs(f.regions) do
                if part.font and part.text == text then return part end
            end
        end
    end
end
local function checkTabs(view)
    local text, underline = {}, nil
    for _, f in ipairs(frames) do
        if f.h == 86 then
            for _, part in ipairs(f.regions) do
                local anchor = part.points.TOPLEFT
                if anchor and part.visible and part.uv and anchor[3] == -19 then
                    text[#text+1] = part
                elseif anchor and part.visible and anchor[3] == -55 then
                    assert(not underline)
                    underline = anchor[2]
                end
            end
        end
    end
    assert(readHalf(text) == "DEPARTURESARRIVALS")
    assert(underline == (view == "arrivals" and 259 or 23))
    assert(caption(view == "arrivals" and "ARRIVES IN" or "DEPARTS IN"))
    assert(prefs.boardView == view)
end
local station = ns.Station
-- Suppress the timetable to exercise the station's empty and partial
-- schedules, including the user's option to show untimed rows.
local timetable = ns.ServerClock.Get
ns.ServerClock.Get = function() end
station.Init(prefs)
station.SetScale(80)
ns.Ledger.Open(db, "Harbor")
station.Refresh()
assert(not panel)
station.Toggle()
assert(panel.visible and #UISpecialFrames == 1 and #readRows() == 0 and #played == 0)
local departures, arrivals = tabs[1], tabs[2]
assert(#tabs == 2 and departures.points.TOPLEFT[2]+departures.w < arrivals.points.TOPLEFT[2])
checkTabs("departures")
arrivals:OnEnter()
arrivals:OnClick()
arrivals:OnLeave()
checkTabs("arrivals")
assert(caption("No arrivals recorded yet") and #played == 0)
departures:OnClick()
checkTabs("departures")
assert(caption("No departures recorded yet"))
assert(panel.scale == .8 and not checkbox.checked)
station.SetScale(150)
assert(panel.w * panel.scale <= UIParent:GetWidth() and panel.scale > 1)
station.SetScale(100)
assert(panel.scale == 1 and #played == 0)
panel:OnDragStart()
assert(panel.moving)
panel:OnDragStop()
assert(not panel.moving)
-- Auberdine is boarding, while Stormwind must show time to departure
-- rather than the significantly shorter time until arrival.
local route = "path-11616"
assert(ns.Ledger.Observe(route, GetServerTime()*1000.0-50000))
station.Refresh()
assert(panel.OnUpdate and played[1] == "Opening" and #played == 1)
step(.09)
step(3)
station.Refresh()
step(3.2)
local rows = readRows()
assert(#rows == 2 and rows[1]:find("AUBERDINE - WEST",1,true) and rows[1]:find("STORMWIND HARBOR",1,true))
assert(rows[1]:find("BOARDING 00:42",1,true) and rows[2]:find("SCHEDULED02:49",1,true))
assert(played[2] == "Tick" and not panel.OnUpdate)
ns.Audio.SetTickEvery(5)
for i = 4, 8 do
    step(i)
    station.Refresh()
    step(i+.2)
    assert(#played == (i >= 5 and 3 or 2), "expected click only at :40")
end
assert(readRows()[1]:find("00:37",1,true))
step(45)
station.Refresh()
step(48)
assert(readRows()[1]:find("STORMWIND HARBOR",1,true) == 1, "re-sort at departure")
assert(played[#played] == "Change")
close:OnClick()
assert(not panel.visible and not panel.OnUpdate)
local allocated = #frames
station.Toggle()
assert(panel.OnUpdate and played[#played] == "Opening")
station.Toggle()
assert(#stopped >= 1 and not panel.OnUpdate and not panel.visible and #frames == allocated)

-- All 25 known departures must fit at once, including an estimate.
now = 86400
for id in pairs(ns.Paths) do
    if id == "path-293" then
        assert(ns.Ledger.Receive(id, 80000, GetServerTime(), "Rider", "YELL", "abcd"))
    elseif id ~= route then
        assert(ns.Ledger.Observe(id, 50000))
    end
end
station.Refresh()
assert(#frames == allocated, "closed board allocated more rows")
station.Toggle()
step(now + 3)
rows = readRows()
assert(#rows == 25 and panel.h*panel.scale <= UIParent:GetHeight() and panel.w*panel.scale <= UIParent:GetWidth())
local estimates = 0
for _, text in ipairs(rows) do
    if text:find("~%d%d:%d%d$") then
        assert(text:find("BOARDING ~",1,true) or text:find("SCHEDULED~",1,true), text)
        estimates = estimates+1
    end
end
assert(estimates == 2)
assert(table.concat(rows):find("FEATHERMOON STRONGHOLD", 1, true))
assert(table.concat(rows):find("ZEPHRAS ISLE", 1, true))
assert(table.concat(rows):find("MULGORE", 1, true))
assert(table.concat(rows):find("AUBERDINE - NORTH",1,true) and table.concat(rows):find("AUBERDINE - SOUTH",1,true))
station.Close()
assert(not panel.visible and not panel.OnUpdate)

-- A clean installation with the built-in timetable starts with all 25
-- clocks, even when untimed rows are hidden. A single ride replaces
-- just the two estimates for its route in both views.
do
    ns.ServerClock.Get = timetable
    ns.Ledger.Open({}, "New")
    station.Toggle()
    assert(not checkbox.checked)
    local function estimatesOnBoard(view, expected)
        step(now + 3)
        checkTabs(view)
        assert(caption("25 " .. view .. "  ·  12 routes"))
        local rows, estimates = readRows(), 0
        assert(#rows == 25)
        for _, line in ipairs(rows) do
            assert(line:find("%d%d:%d%d$"), line)
            if line:find("~%d%d:%d%d$") then estimates = estimates + 1
            else assert(line:find("RATCHET", 1, true) and line:find("BOOTY BAY", 1, true), line) end
        end
        assert(estimates == expected)
    end
    estimatesOnBoard("departures", 25)
    arrivals:OnClick()
    estimatesOnBoard("arrivals", 25)
    assert(ns.Ledger.Observe("path-241", GetServerTime() * 1000.0 - 126858))
    station.Refresh()
    estimatesOnBoard("arrivals", 23)
    departures:OnClick()
    estimatesOnBoard("departures", 23)
    station.Close()
    ns.ServerClock.Get = function() end
end

-- Start empty and keep the same station open during a ride, a guild
-- update and a remote Voyager route update without a callback.
ns.Ledger.Open({}, "Fresh")
station.Toggle()
assert(#readRows() == 0 and not checkbox.checked)
local function toggleUntimed()
    checkbox:SetChecked(not checkbox.checked)
    checkbox:OnClick()
    assert(prefs.showUntimed == checkbox.checked)
end
toggleUntimed()
step(now + 3)
local function verifyCount(timed)
    local view = readRows()
    assert(#view == 25)
    for i, text in ipairs(view) do
        assert((text:find("NO TIMING--:--", 1, true) ~= nil) == (i > timed), text)
    end
end
verifyCount(0)
local before = #played
station.Refresh()
step(now+1)
assert(#played == before, "untimed rows must not tick")
assert(ns.Ledger.Observe("path-11398", GetServerTime()*1000.0-125155))
station.Refresh()
step(now+3)
verifyCount(2)
assert(readRows()[1]:find("ZEPHRAS ISLE", 1, true) and readRows()[1]:find("BOARDING 00:20", 1, true))
assert(ns.Ledger.Receive("path-11167", 3000, GetServerTime(), "Crew", "GUILD", "1102"))
station.Refresh()
step(now+3)
verifyCount(5)
local raw
VoyagerForeverAPI = {
    GetAPIVersion = function() return 1 end,
    GetAllServices = function() return {
        {id = "boat-bootybay-ratchet", kind = "boat", from = "Booty Bay", to = "Ratchet", oneWay = false},
    } end,
    GetLocalDepartures = function() return {} end,
    GetNextArrival = function() return nil end,
    GetRouteState = function(_, id) if id == "path-241" then return raw end end,
}
assert(ns.Voyager.Connect(function() end))
raw = {routeId = "path-241", periodMs = 350818, epochMs = 72000,
    seenAt = GetServerTime(), verified = true, trustTier = 2}
step(now+6)
station.Refresh()
step(now+3)
verifyCount(7)
local total = #frames
toggleUntimed()
step(now+3)
assert(#readRows() == 7)
toggleUntimed()
step(now+3)
verifyCount(7)
assert(#frames == total)
station.Close()
station.Toggle()
assert(checkbox.checked)
station.Close()

-- A departure wraps behind two others. Inspect the moving flap textures
-- at each visible position, independent of which frame owns that position.
do
    local a = { key="a", path="a", origin="Ratchet", destination="Booty Bay", kind="boat", seconds=1, boarding=true }
    local b = { key="b", path="b", origin="Dalaran", destination="Zephras Isle", kind="airship", faction="Alliance", seconds=44, boarding=true }
    local c = { key="c", path="c", origin="Orgrimmar", destination="Undercity", kind="zeppelin", faction="Horde", seconds=116 }
    local d = { key="d", path="d", origin="Southshore", destination="Auberdine", kind="boat", faction="Alliance" }
    local order, list = { a, b, c, d }, ns.Departures.List
    ns.Departures.List = function() return order end
    local function visibleRows()
        local result = {}
        for _, f in ipairs(frames) do
            if f.visible and f.h == 28 then
                result[(-f.points.TOPLEFT[3] - 86)/28 + 1] = f
            end
        end
        return result
    end
    local function marker(frame)
        local kind, color
        for _, part in ipairs(frame.regions) do
            if part.kind == "BACKGROUND" then color = table.concat(part.color, ",") end
            if part.font then kind = part.text end
        end
        return kind .. "/" .. color
    end
    step(now+4)
    station.Toggle()
    step(now+4)
    -- Changing the source's confidence must leave both halves of every
    -- digit and the colon in place, with the ordinary status and clock tint.
    local function timerLayout(frame, color)
        local parts = {}
        for _, tex in ipairs(frame.regions) do
            if tex.visible and tex.uv and tex.points.TOPLEFT[2] >= 620 then
                local x, y = tex.points.TOPLEFT[2], tex.points.TOPLEFT[3]
                for i = 1, 3 do assert(tex.color[i] == color[i], "wrong status or clock color") end
                if glyph(tex):match("[%d:]") then
                    parts[#parts+1] = table.concat({x, y, tex.w, tex.h}, ",")
                end
            end
        end
        assert(#parts == 10)
        table.sort(parts)
        return table.concat(parts, "|")
    end
    local green, brass = {.53, .94, .69}, {1, .81, .44}
    local confirmed = visibleRows()
    local boarding = timerLayout(confirmed[2], green)
    local scheduled = timerLayout(confirmed[3], brass)
    for _, unconfirmed in ipairs({true, false}) do
        b.unconfirmed, c.unconfirmed = unconfirmed, unconfirmed
        station.Refresh()
        step(now+3)
        local prefix = unconfirmed and "~" or ""
        local text, rendered = readRows(), visibleRows()
        assert(text[2]:find("BOARDING " .. prefix .. "00:44", 1, true), text[2])
        assert(text[3]:find("SCHEDULED" .. prefix .. "01:56", 1, true), text[3])
        assert(timerLayout(rendered[2], green) == boarding, "boarding timer shifted")
        assert(timerLayout(rendered[3], brass) == scheduled, "scheduled timer shifted")
    end
    -- A same-second correction on row two must animate immediately and
    -- stay silent even with every countdown tick enabled.
    ns.Audio.SetTickEvery(1)
    local beforeCorrection = #played
    assert(not panel.OnUpdate and readRows()[2]:find("BOARDING 00:44", 1, true))
    b.seconds = 32
    station.Refresh()
    assert(panel.OnUpdate, "lower row correction waited for a top-row tick")
    step(now+.2)
    assert(not panel.OnUpdate and readRows()[2]:find("BOARDING 00:32", 1, true))
    assert(#played == beforeCorrection, "a lower row triggered a station tick")
    ns.Audio.SetTickEvery(5)

    local original, labels = visibleRows(), {}
    for i, trip in ipairs(order) do labels[trip.key] = marker(original[i]) end
    local start, sounds = now, #played
    a.seconds, a.boarding, b.seconds, c.seconds = 350, false, 31, 115
    order = { b, c, a, d }
    station.Refresh()
    local from, to = {}, {}
    for sample = 1, 20 do
        step(start + sample / 10)
        if sample % 10 == 0 then
            a.seconds, b.seconds, c.seconds = a.seconds-1, b.seconds-1, c.seconds-1
            station.Refresh()
            station.Refresh() -- same-second API notification
        end
        for i, f in ipairs(visibleRows()) do
            for _, tex in ipairs(f.regions) do
                if tex.visible and tex.kind == "OVERLAY" then
                    local x = tex.hinge.points.TOPLEFT[2]
                    if x >= 108 and x < 357 then from[i] = true end
                    if x >= 370 and x < 619 then to[i] = true end
                end
            end
        end
    end
    for i = 1, 3 do
        assert(from[i] and to[i], "both ports must roll on moved row " .. i)
    end
    assert(not from[4] and not to[4], "stationary row restarted")
    step(start+3)
    assert(not panel.OnUpdate, "countdown polls restarted the roll")
    assert(#played == sounds+1 and played[#played] == "Change", "one shared roll per reorder")
    local settled, current = readRows(), visibleRows()
    for i, trip in ipairs(order) do
        assert(settled[i]:find(trip.origin:upper(), 1, true) == 1)
        assert(settled[i]:find(trip.destination:upper(), 1, true) == 23)
        assert(marker(current[i]) == labels[trip.key], "wrong type or faction after reorder")
    end
    assert(settled[1]:find("BOARDING 00:29",1,true) and settled[3]:find("SCHEDULED05:48",1,true))
    -- Map transfer: suspend any running animation, then take a fresh
    -- reading on the same panel without replaying the entire opening.
    local anchor, frameCount = panel.points.TOPLEFT, #frames
    local previousSound = #played
    station.Suspend()
    station.Suspend()
    assert(not panel.visible and not panel.OnUpdate)
    step(now+12)
    b.seconds, c.seconds, a.seconds = 17, 101, 336
    station.Resume()
    station.Refresh()
    step(now+.2)
    assert(panel.visible and panel.points.TOPLEFT == anchor and checkbox.checked and #frames == frameCount)
    assert(readRows()[1]:find("BOARDING 00:17", 1, true))
    assert(not panel.OnUpdate and #played == previousSound, "travel replayed station opening")
    station.Suspend()
    step(now+20)
    b.boarding, b.seconds, c.seconds, a.seconds = false, 356, 81, 316
    order = { c, a, b, d }
    station.Resume()
    station.Refresh()
    step(now+3)
    assert(readRows()[1]:find("ORGRIMMAR", 1, true) == 1)
    assert(#played == previousSound + 1 and played[#played] == "Change")
    station.Suspend()
    station.Close()
    station.Resume()
    station.Refresh()
    assert(not panel.visible and not panel.OnUpdate)
    station.Toggle()
    panel:Hide() -- Escape
    station.Suspend()
    station.Resume()
    assert(not panel.visible)
    station.Close()
    ns.Departures.List = list
end

-- Board filters by the player's faction. Hostile routes start hidden, and
-- every route stays visible while the faction is unknown.
do
    assert(ns.Station.Relation("Horde", "Horde") == "friendly")
    assert(ns.Station.Relation("Alliance", "Horde") == "hostile")
    assert(ns.Station.Relation(nil, "Horde") == "neutral" and ns.Station.Relation(nil, nil) == "neutral")
    assert(ns.Station.Relation("Alliance", nil) == nil)
    local boxes = {}
    for _, f in ipairs(frames) do
        if f.kind == "CheckButton" and f ~= checkbox then boxes[#boxes + 1] = f end
    end
    assert(#boxes == 3 and boxes[1].checked and boxes[2].checked and not boxes[3].checked)
    assert(prefs.boardFriendly and prefs.boardNeutral and not prefs.boardHostile and prefs.showUntimed)
    local function expect(keep)
        local n = 0
        for _, trip in ipairs(ns.Departures.List(GetServerTime(), true)) do
            if keep(trip.faction) then n = n + 1 end
        end
        return n
    end
    local function click(box, value)
        box:SetChecked(value)
        box:OnClick()
    end
    local function message()
        for _, f in ipairs(frames) do
            for _, region in ipairs(f.regions) do
                if region.font and region.text and region.text:find("No departures", 1, true) then
                    return f.visible and region.text
                end
            end
        end
    end
    station.Toggle()
    step(now + 4)
    assert(#readRows() == 25, "unknown faction hides nothing")
    UnitFactionGroup = function() return "Horde" end
    station.Refresh()
    step(now + 4)
    local horde = expect(function(f) return f ~= "Alliance" end)
    assert(#readRows() == horde and horde == 12)
    local friendly = table.concat(readRows())
    assert(friendly:find("MULGORE", 1, true) and not friendly:find("DALARAN", 1, true))
    click(boxes[3], true)
    step(now + 4)
    assert(prefs.boardHostile and #readRows() == 25)
    click(boxes[1], false)
    click(boxes[2], false)
    step(now + 4)
    assert(not prefs.boardFriendly and not prefs.boardNeutral)
    assert(#readRows() == expect(function(f) return f == "Alliance" end))
    local hostile = table.concat(readRows())
    assert(hostile:find("DALARAN", 1, true) and not hostile:find("MULGORE", 1, true))
    click(boxes[3], false)
    step(now + 4)
    assert(#readRows() == 0 and message() == "No departures match the board filters")
    arrivals:OnClick()
    assert(caption("No arrivals match the board filters"))
    departures:OnClick()
    station.Close()
    station.Toggle()
    assert(not boxes[1].checked and not boxes[3].checked, "filters persist")
    click(boxes[1], true)
    click(boxes[2], true)
    step(now + 4)
    assert(#readRows() == horde)
    station.Close()
    UnitFactionGroup = nil
end

-- A view change reuses the open panel, flips the rows together and keeps
-- the leading docked 00:00 from silencing the next positive countdown.
do
    raw = nil -- Stop the earlier mock Voyager refresh from adding a second route.
    ns.Ledger.Open({}, "Arrivals")
    prefs.showUntimed = false
    station.Init(prefs)
    step(now+5)
    assert(ns.Ledger.Observe("path-11616", GetServerTime()*1000.0 - 191662))
    local start = now
    station.Toggle()
    step(start+3)
    local original, sounds = panel.points.TOPLEFT, #played
    assert(caption("2 departures  ·  1 route"))
    arrivals:OnClick()
    checkTabs("arrivals")
    assert(#played == sounds+1 and played[#played] == "Change" and panel.OnUpdate)
    assert(caption("2 arrivals  ·  1 route") and panel.points.TOPLEFT == original)
    step(start+6)
    station.Refresh()
    step(start+6.2)
    local view = readRows()
    assert(view[1]:find("AUBERDINE - WEST",1,true) == 1 and view[1]:find("ARRIVED  00:00",1,true))
    assert(view[2]:find("STORMWIND HARBOR",1,true) == 1 and view[2]:find("AUBERDINE - WEST",1,true) == 23)
    assert(view[2]:find("SCHEDULED01:24",1,true), view[2])
    assert(#played == sounds+1)
    step(start+10)
    station.Refresh()
    step(start+10.2)
    assert(played[#played] == "Tick" and #played == sounds+2)
    assert(readRows()[2]:find("SCHEDULED01:20",1,true))
    arrivals:OnClick()
    assert(not panel.OnUpdate and #played == sounds+2)
    station.Suspend()
    step(start+31)
    station.Resume()
    station.Refresh()
    step(start+34)
    checkTabs("arrivals")
    assert(readRows()[1]:find("STORMWIND HARBOR",1,true) == 1)
    assert(readRows()[1]:find("SCHEDULED00:59",1,true))
    station.Close()
    station.Init(prefs)
    station.Toggle()
    checkTabs("arrivals")
    step(start+38)
    departures:OnClick()
    checkTabs("departures")
    step(start+41)
    assert(readRows()[1]:find("AUBERDINE - WEST",1,true) == 1)
    assert(readRows()[1]:find("SCHEDULED01:52",1,true))
    station.Close()
end
ns.ServerClock.Get = timetable
