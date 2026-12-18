local ns = ...
local boards, server, now = ns.MapBoards, 1797350400, 0
local db = {showMapBoards = true, showAllFactions = true, showDockBoard = false}
local layer, requests, snapshots, fields = nil, 0, 0, {}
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
    function item:SetPoint(point, relative, anchor, x, y) self.x, self.y = x, - (y or 0) end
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
function canvas:GetWidth() return self.w end
function canvas:GetHeight() return self.h end
function canvas:GetFrameLevel() return 3 end
function CreateFrame(kind, _, parent)
    assert(kind == "Frame" and (parent == canvas or parent == layer))
    local f = region()
    if parent == canvas then assert(not layer); layer = f end
    f.CreateTexture, f.CreateFontString, f.CreateLine = region, region, region
    function f:SetFrameLevel(level) assert(level > 2002) end
    function f:SetScript(event, callback) self[event] = callback end
    function f:EnableMouse(value) assert(value == false) end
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
local id, scale, instance = 1444, 1, 1
WorldMapFrame = {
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
assert(ferry.clock.text == "--:--" and ferry.tilde.text == "")
local function checkMarker()
    local f = ferry.frame
    assert(math.abs((f.x + ferry.dot.x)*f.scale - canvas.w*(5500-3286.6)/7100) < .001)
    assert(math.abs((f.y + ferry.dot.y)*f.scale - canvas.h*(4197.3-2200)/4700) < .001)
end
checkMarker()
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
assert(ns.Ledger.Observe("path-303", server * 1000.0 - 12))
boards.Refresh(db, server)
assert(ferry.clock.text == "00:30" and ferry.clock.color[2] > ferry.clock.color[1])
assert(fields["boat-feathermoon:b"].clock.text == "02:31")
now, server = 1, server + 1
boards.Refresh(db, server)
assert(ferry.clock.text == "00:29" and next(ferry.active))
now = 1.2
layer:OnUpdate(.2)
assert(not next(ferry.active) and snapshots == 1)
ns.Ledger.Get("path-303").verified = false
boards.Refresh(db, server)
assert(ferry.tilde.text == "~")

-- Check crowded piers, different continents, the two island map IDs,
-- a faction filter change and an unsupported projection.
scale, id = 1, 1439
db.mapScale = 150
layer:OnUpdate(.02)
checkLayout(3)
assert(not ferry.frame.shown)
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
db.showAllFactions = false
boards.Refresh(db, server)
checkLayout(1)
assert(fields["boat-bootybay-ratchet:a"].frame.shown)
instance, id = 2991, 2521
layer:OnUpdate(.02)
checkLayout(1)
db.showAllFactions, id = true, 2665
boards.Refresh(db, server)
checkLayout(2)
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
db.showMapBoards = false
boards.Refresh(db, server)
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
