local ns, _, openMap = ...
local boards, server, now = ns.MapBoards, 1797350400, 0
local db = {showMapBoards = true, showFriendly = true, showNeutral = true, showHostile = true, showDockBoard = false}
local layer, requests, snapshots, fields = nil, 0, 0, {}
local detail, pointer, focus, clipped, screenTop
local id, scale, instance = 1444, 1, 1
function GetServerTime() return server end
function GetTime() return now end
function UnitFactionGroup() return "Alliance" end
local function unexpected() error("map boards must be silent and read-only") end
ns.Audio.Play, ns.Observer.Sample, ns.Sync.Request, ns.Sync.Publish, UnitPosition =
    unexpected, unexpected, unexpected, unexpected, unexpected
function ns.Voyager.RefreshRoutes() snapshots = snapshots + 1 end
ns.Ledger.Open({}, "Harbor")

local function noop() end
local function region()
    local item = {
        SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetVertexColor = noop,
        SetAllPoints = noop, ClearAllPoints = noop, SetTextColor = noop,
        SetStartPoint = noop, SetEndPoint = noop, SetThickness = noop,
    }
    function item:SetPoint(point, relative, anchor, x, y)
        self.point, self.relative, self.x, self.y = point, relative, x, - (y or 0)
    end
    function item:SetSize(w, h) self.w, self.h = w, h end
    function item:SetText(text) self.text = text end
    function item:GetStringWidth() return #self.text * 6 end
    function item:Show() self.shown = true end
    function item:Hide()
        if self.shown and self.OnHide then self:OnHide() end
        self.shown = false
    end
    return item
end
local canvas = {w = 900, h = 600, shown = false}
UIParent = {GetEffectiveScale = function() return 1 end, GetHeight = function() return 900 end}
local scroll = { IsMouseOver = function() return not clipped end }
function canvas:GetParent() return scroll end
function GetMouseFoci() return {focus or canvas} end
function canvas:GetWidth() return self.w end
function canvas:GetHeight() return self.h end
function canvas:GetFrameLevel() return 3 end
function CreateFrame(kind, _, parent)
    assert(kind == "Frame" and (parent == canvas or parent == layer or parent == UIParent))
    local f = region()
    if parent == canvas then assert(not layer); layer = f end
    if parent == UIParent then assert(not detail, "reuse one hover panel"); detail = f end
    f.CreateTexture, f.CreateLine = region, region
    function f:CreateFontString()
        assert(self == detail, "resting map timers should have no labels")
        return region()
    end
    function f:SetFrameLevel(level) assert(level > 2002); self.level = level end
    function f:SetFrameStrata(strata) assert(strata == "TOOLTIP") end
    function f:SetClampedToScreen(value) assert(value) end
    function f:SetScript(event, callback) self[event] = callback end
    function f:EnableMouse(value) assert(value == false) end
    function f:IsMouseOver() return self == pointer end
    function f:GetTop() return screenTop or 350 end
    function f:GetEffectiveScale() return self.scale * scale end
    function f:SetScale(value) self.scale = value end
    function f:IsVisible() return self.shown and canvas.shown and layer.shown end
    return f
end
local field = ns.Display.Field
function ns.Display.Field(card, ...)
    fields[card.key] = card
    return field(card, ...)
end
local function count()
    local found = 0
    for _, card in pairs(fields) do
        if card.frame:IsVisible() then found = found + 1 end
    end
    return found
end
local function checkLayout(n)
    assert(count() == n, count() .. " map boards, expected " .. n)
    for _, a in pairs(fields) do
        local f = a.frame
        if f:IsVisible() then
            assert(f.w == 58 and f.h == 20 and not f.OnEnter and not f.OnLeave)
            assert(f.x >= 0 and f.y >= 0 and (f.x+f.w)*f.scale <= canvas.w and (f.y+f.h)*f.scale <= canvas.h)
            for _, b in pairs(fields) do
                local g = b.frame
                if g:IsVisible() and g ~= f then
                    assert(f.x+f.w <= g.x or g.x+g.w <= f.x or f.y+f.h <= g.y or g.y+g.h <= f.y,
                        "overlap at " .. (db.mapScale or 100) .. "% between " .. a.key .. " and " .. b.key)
                end
            end
        end
    end
end

-- The map can load after login. No remote reads or pins while closed.
boards.Refresh(db, server)
assert(not layer)
WorldMapFrame = {
    ScrollContainer = scroll,
    GetCanvas = function() return canvas end, GetMapID = function() return id end,
    GetCanvasScale = function() return scale end,
}
function CreateVector2D(x, y) return {x = x, y = y, GetXY = function() return x, y end} end
C_Map = {}
function C_Map.GetWorldPosFromMapPos(map, pos)
    requests = requests + 1
    assert(id == map)
    if id == 1444 then
        return 1, CreateVector2D(-2200 - pos.y * 4700, 5500 - pos.x * 7100)
    end
    return instance, CreateVector2D(12000 - pos.y * 28000, 11000 - pos.x * 32000)
end
boards.Refresh(db, server)
assert(requests == 0 and snapshots == 0)
canvas.shown = true
layer:OnUpdate(0)
checkLayout(2)
local ferry = fields["boat-feathermoon:a"]
-- Both ends of the ferry have a server-clock estimate before the first
-- ride. Its boarding window at Feathermoon crosses the cycle boundary.
assert(ferry.clock.text == "01:30" and ferry.tilde.text == "~")
assert(fields["boat-feathermoon:b"].clock.text == "03:30")
assert(not ns.Ledger.Get("path-303"))
local function checkMarker()
    local f = ferry.frame
    assert(math.abs((f.x + ferry.dot.x)*f.scale - canvas.w*(5500-3286.6)/7100) < .001)
    assert(math.abs((f.y + ferry.dot.y)*f.scale - canvas.h*(4197.3-2200)/4700) < .001)
end
checkMarker()
-- Hover has its own read-only panel. Native tooltips, map clicks and
-- distant pins stay untouched, and the hovered card never moves.
local firstX, firstY = ferry.frame.x, ferry.frame.y
assert(not detail and ferry.clock[1].x == 12)
GameTooltip = setmetatable({}, { __index = unexpected })
pointer = ferry.frame
layer:OnUpdate(.01)
assert(detail.shown and detail.relative == pointer and detail.point == "BOTTOM")
assert(detail.route.text == "Feathermoon Stronghold to The Forgotten Coast")
assert(detail.times.text:find("Docks in ", 1, true) and detail.times.text:find("Departs in 1:30", 1, true))
assert(detail.source.text == "Boat · Server clock estimate (±10s)")
assert(ferry.frame.x == firstX and ferry.frame.y == firstY and snapshots == 1)
focus = { GetParent = function() return nil end }
layer:OnUpdate(.01)
assert(not detail.shown, "hover through another window")
focus, clipped = nil, true
layer:OnUpdate(.01)
assert(not detail.shown, "clipped timer still responds")
clipped, screenTop, pointer = false, 890, fields["boat-feathermoon:b"].frame
layer:OnUpdate(.01)
assert(detail.shown and detail.relative == pointer and detail.point == "TOP")
assert(detail.route.text == "The Forgotten Coast to Feathermoon Stronghold")
assert(detail.times.text:find("Departs in 3:30", 1, true))
screenTop, pointer = nil, nil
layer:OnUpdate(.01)
assert(not detail.shown)
scale = 2
layer:OnUpdate(.01)
assert(ferry.frame.scale == .5 and requests == 2)
checkMarker()

-- Resize the open map independently of zoom and without fetching new data.
for _, percent in ipairs({50, 85, 150, 100}) do
    db.mapScale = percent
    boards.Refresh(db)
    assert(ferry.frame.scale * scale == percent / 100)
    assert(requests == 2 and snapshots == 1 and not next(ferry.active))
    checkMarker()
    checkLayout(2)
end

-- New timings arrive even while looking at a remote map. Both docks
-- share the station's departure clock, without playing a nearby roll.
pointer = ferry.frame
layer:OnUpdate(.01)
assert(ns.Ledger.Observe("path-303", server * 1000.0 - 12))
boards.Refresh(db, server)
assert(detail.shown and detail.times.text == "Boarding  ·  Departs in 0:30")
assert(detail.source.text == "Boat · Local observation" and ferry.clock[1].x == 8)
assert(ferry.clock.text == "00:30" and ferry.tilde.text == "" and ferry.clock.color[2] > ferry.clock.color[1])
assert(fields["boat-feathermoon:b"].clock.text == "02:31")
now, server = 1, server + 1
boards.Refresh(db, server)
assert(ferry.clock.text == "00:29" and next(ferry.active))
assert(detail.times.text == "Boarding  ·  Departs in 0:29")
now = 1.2
layer:OnUpdate(.2)
assert(not next(ferry.active) and snapshots == 1)
ns.Ledger.Get("path-303").verified = false
boards.Refresh(db, server)
assert(ferry.tilde.text == "~")
assert(ferry.clock[1].x == 12 and detail.source.text:find("estimate", 1, true))

-- A verified Voyager clock ages in place, even with the tooltip still open.
local imported = ns.Ledger.Get("path-303")
imported.source, imported.verified, imported.seenAt = "voyager", true, server - 7199
boards.Refresh(db, server)
assert(ferry.tilde.text == "" and detail.times.text:find("Boarding", 1, true))
boards.Refresh(db, server + 1)
assert(imported.verified and ferry.tilde.text == "~" and ferry.clock.text == "00:28")
assert(ferry.clock.color[1] > ferry.clock.color[2] and detail.times.text == "Departs in ~0:28")
assert(detail.source.text == "Boat · Voyager estimate")

-- Check crowded piers, different continents, the two island map IDs,
-- a faction filter change and an unsupported projection.
scale, id = 1, 1439
db.mapScale = 150
layer:OnUpdate(.02)
checkLayout(3)
assert(not ferry.frame.shown and not detail.shown)
pointer = nil
canvas.w, canvas.h = 640, 426
for world = 1, 0, -1 do
    instance, id = world, world == 1 and 1414 or 1415
    layer:OnUpdate(.02)
    for percent = 50, 150, 5 do
        db.mapScale = percent
        boards.Refresh(db)
        checkLayout(instance == 1 and 12 or 11)
    end
end
db.mapScale = 100
id = 1434
layer:OnUpdate(.02)
checkLayout(3)
db.showHostile = false
boards.Refresh(db, server)
checkLayout(1)
assert(fields["boat-bootybay-ratchet:a"].frame.shown)
db.showNeutral = false
boards.Refresh(db, server)
checkLayout(0)
db.showHostile = true
boards.Refresh(db, server)
checkLayout(2)
assert(not fields["boat-bootybay-ratchet:a"].frame.shown)
db.showNeutral, db.showHostile = true, false
instance, id = 2991, 2521
layer:OnUpdate(.02)
checkLayout(1)
db.showHostile, id = true, 2665
boards.Refresh(db, server)
checkLayout(2)
db.showFriendly = false
boards.Refresh(db, server)
checkLayout(1)
assert(fields["airship-zephras-mulgore:a"].frame.shown)
db.showFriendly = true
id = 947
layer:OnUpdate(.02)
checkLayout(0)
local project = C_Map.GetWorldPosFromMapPos
local failures = 0
function C_Map.GetWorldPosFromMapPos()
    failures = failures + 1
    error("map not ready")
end
id = 1444
layer:OnUpdate(.02)
layer:OnUpdate(.02)
assert(failures == 1 and count() == 0)
C_Map.GetWorldPosFromMapPos = project
boards.Refresh(db, server)
checkLayout(2)
pointer = ferry.frame
layer:OnUpdate(.01)
assert(detail.shown)
db.showMapBoards = false
boards.Refresh(db, server)
assert(not detail.shown)
pointer = nil
checkLayout(0)
db.mapScale = 75
boards.Refresh(db)
checkLayout(0)
db.showMapBoards = true
boards.Refresh(db, server)
assert(fields["boat-feathermoon:a"] == ferry and not next(ferry.active))
assert(ferry.frame.scale == .75)
checkMarker()
checkLayout(2)

-- Visit every zone. The deliberately overlapping test map bounds must
-- still yield each of the 25 departures on exactly one home zone map.
local seen = {}
for world, zones in pairs({
    [0] = {1416, 1420, 1424, 1434, 1437, 1453, 2548},
    [1] = {1411, 1412, 1413, 1438, 1439, 1444, 1445, 1446},
    [2991] = {2521},
}) do
    for _, zone in ipairs(zones) do
        instance, id = world, zone
        layer:OnUpdate(.02)
        assert(count() > 0, "no departure at " .. zone)
        for key, card in pairs(fields) do
            if card.frame:IsVisible() then
                assert(not seen[key])
                seen[key] = true
            end
        end
    end
end
for _, trip in ipairs(ns.Departures.List(server, true)) do assert(seen[trip.key], trip.key) end
boards.Hide()
checkLayout(0)

-- OpenMap can change the Blizzard map underneath a stationary port. Its
-- public API returns coordinates relative to that map, including outside it.
local cx, cy, active, calls = .5, .5, true, 0
function scroll:GetCurrentScrollX() return cx end
function scroll:GetCurrentScrollY() return cy end
function scroll:GetWidth() return 900 end
function scroll:GetHeight() return 600 end
local stitch, host = {artTop = 3650}, {}
function stitch.FromYards(continent, north, west)
    calls = calls + 1
    if continent == 2991 then return end -- OpenMap shows Zephras separately
    return (continent == 0 and .75 or .25) - west/60000, (13000 - north)/30000
end
function host.IsStitched() return active end
function host.HostMap() return id end
function host.FromWorld(map, u, v)
    assert(map == id)
    if id == 1429 then return u - 1, v + 1 end
    return u, v
end
local function mockAPI()
    return {
        IsStitched = host.IsStitched,
        ArtTopLevel = function() return stitch.artTop end,
        CanvasFromWorldPos = function(...)
            local u, v = stitch.FromYards(...)
            if u then return host.FromWorld(id, u, v) end
        end,
    }
end
OpenMapAPI = type(openMap) == "function" and openMap(stitch, host) or mockAPI()
local nativeRequests = requests
scale, canvas.w, canvas.h, id, db.mapScale = 1, 900, 600, 947, 100
boards.Refresh(db, server)
assert(layer.level > stitch.artTop)
checkLayout(23)
db.showHostile = false
boards.Refresh(db, server)
checkLayout(16)
db.showFriendly = false
boards.Refresh(db, server)
checkLayout(4)
db.showNeutral = false
boards.Refresh(db, server)
checkLayout(0)
db.showHostile = true
boards.Refresh(db, server)
checkLayout(7)
db.showFriendly, db.showNeutral = true, true
boards.Refresh(db, server)
checkLayout(23)

local pier = ns.Standalone.Stop(ferry.key).stop
cx, cy = stitch.FromYards(pier.map, pier.x, pier.y)
local cached = calls
for _, zoom in ipairs({2, 16, 48, 192}) do
    scale = zoom
    layer:OnUpdate(.01)
    assert(ferry.frame:IsVisible() and math.abs(ferry.frame.scale * scale - 1) < .001)
end
assert(calls == cached, "zoom reprojected every port on an unchanged host")
cx, cy, id = cx - 1, cy + 1, 1429
pointer = ferry.frame
layer:OnUpdate(.01)
assert(ferry.frame:IsVisible() and detail.shown and ferry.frame.x < 0)
assert(math.abs((ferry.frame.x + ferry.dot.x)*ferry.frame.scale - canvas.w*cx) < .001)
assert(math.abs((ferry.frame.y + ferry.dot.y)*ferry.frame.scale - canvas.h*cy) < .001)
cached = calls
cx = cx + .1
layer:OnUpdate(.01)
assert(not ferry.frame:IsVisible() and not detail.shown)
cx = cx - .1
layer:OnUpdate(.01)
assert(ferry.frame:IsVisible() and detail.shown and calls == cached and requests == nativeRequests)

-- Stitched mode can switch off without changing the host ID.
active = false
layer:OnUpdate(.01)
assert(not detail.shown and layer.level == canvas:GetFrameLevel() + 3000)
checkLayout(0)
pointer, scale, instance, id = nil, 1, 2991, 2521
layer:OnUpdate(.01)
checkLayout(2)
OpenMapAPI = nil
boards.Hide()
