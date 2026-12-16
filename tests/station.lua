-- Exercise the actual station, atlas, sound effects and ledger in a mock UI.
local ns = ...
local frames, panel, close, played, stopped = {}, nil, nil, {}, {}
local checkbox, prefs = nil, {}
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
    if kind == "Button" then assert(template == "UIPanelCloseButton"); close = frame end
    if kind == "CheckButton" then assert(template == "UICheckButtonTemplate"); checkbox = frame end
    frames[#frames+1] = frame
    return frame
end

local function step(t)
    now = t
    if panel.OnUpdate then panel:OnUpdate() end
end
local atlas = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:-~.'?/"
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
                    local index = 8*math.floor(tex.uv[3]*8) + math.floor(tex.uv[1]*8)+1
                    local half = (tex.uv[3]*512)%64 == 2 and top or bottom
                    half[#half+1] = atlas:sub(index,index)
                end
            end
            assert(table.concat(top) == table.concat(bottom))
            local index = (-f.points.TOPLEFT[3]-86)/28+1
            assert(index == math.floor(index) and not rows[index])
            rows[index] = table.concat(top)
        end
    end
    return rows
end
local station = ns.Station
station.Init(prefs)
station.SetScale(80)
ns.Ledger.Open(db, "Harbor")
station.Refresh()
assert(not panel)
station.Toggle()
assert(panel.visible and #UISpecialFrames == 1 and #readRows() == 0 and #played == 0)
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
assert(rows[1]:find("BOARDING 00:42",1,true) and rows[2]:find("SCHEDULED02:50",1,true))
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

-- All 23 known services must fit at once, including an estimate.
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
assert(#rows == 23 and panel.h*panel.scale <= UIParent:GetHeight() and panel.w*panel.scale <= UIParent:GetWidth())
local estimates = 0
for _, text in ipairs(rows) do
    if text:find("ESTIMATE ~",1,true) then estimates = estimates+1 end
end
assert(estimates == 2)
assert(table.concat(rows):find("FEATHERMOON STRONGHOLD", 1, true))
assert(table.concat(rows):find("ZEPHRAS ISLE", 1, true))
assert(table.concat(rows):find("AUBERDINE - NORTH",1,true) and table.concat(rows):find("AUBERDINE - SOUTH",1,true))
station.Close()
assert(not panel.visible and not panel.OnUpdate)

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
    assert(#view == 23)
    for i, text in ipairs(view) do
        assert((text:find("NO TIMING--:--", 1, true) ~= nil) == (i > timed), text)
    end
end
verifyCount(0)
local before = #played
station.Refresh()
step(now+1)
assert(#played == before, "untimed rows must not tick")
assert(ns.Ledger.Observe("path-11398", GetServerTime()*1000.0-125125))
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
    local b = { key="b", path="b", origin="Dalaran", destination="Zephras Isle", kind="airship", faction="Alliance", seconds=32, boarding=true }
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
    assert(#readRows() == 23, "unknown faction hides nothing")
    UnitFactionGroup = function() return "Horde" end
    station.Refresh()
    step(now + 4)
    local horde = expect(function(f) return f ~= "Alliance" end)
    assert(#readRows() == horde and horde < 23 and horde > 0)
    click(boxes[3], true)
    step(now + 4)
    assert(prefs.boardHostile and #readRows() == 23)
    click(boxes[1], false)
    click(boxes[2], false)
    step(now + 4)
    assert(not prefs.boardFriendly and not prefs.boardNeutral)
    assert(#readRows() == expect(function(f) return f == "Alliance" end))
    click(boxes[3], false)
    step(now + 4)
    assert(#readRows() == 0 and message() == "No departures match the board filters")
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
