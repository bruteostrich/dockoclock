local _, ns = ...
local MapBoards = {}
ns.MapBoards = MapBoards

-- Zone rectangles overlap. Only show a pier on its own map or continent.
-- The two Zephras Isle views use different UI map IDs for instance 2991.
local zones = {
    ["Booty Bay"] = 1434, ["Grom'gol"] = 1434, Ratchet = 1413,
    ["Stormwind Harbor"] = 1453, Auberdine = 1439, ["Rut'theran Village"] = 1438,
    ["Menethil Harbor"] = 1437, Southshore = 1424, Theramore = 1445,
    ["Feathermoon Stronghold"] = 1444, ["The Forgotten Coast"] = 1444,
    ["Steamwheedle Port"] = 1446, ["Powderfuse Port"] = 2548,
    Undercity = 1420, Orgrimmar = 1411, Mulgore = 1412, Dalaran = 1416,
    ["Zephras Isle"] = 2521,
}
local continents = { [0] = 1415, [1] = 1414, [2991] = 2665 }
local supported = {}
for _, id in pairs(zones) do supported[id] = true end
for _, id in pairs(continents) do supported[id] = true end
local number = ns.WorldCamera.Number
local min, max = math.min, math.max
local WIDTH, HEIGHT, GAP = 58, 20, 9
local DETAIL_HEIGHT, DETAIL_GAP = 68, 6
local gold, green, gray = {1, .81, .44}, {.53, .94, .69}, {.73, .79, .81}
local ivory = {1, .97, .87}
local layer, canvas, settings, mapID, faction, width, height, lastScale
local cards, visible = {}, {}
local nextSnapshot, retryBounds = 0, false
local detail, hovered

-- Paths and GetWorldPosFromMapPos use north, west in yards. Sample the
-- open map once per change, even when the player is on a different continent.
local function bounds(id)
    local instance, corner = C_Map.GetWorldPosFromMapPos(id, CreateVector2D(0, 0))
    local other, center = C_Map.GetWorldPosFromMapPos(id, CreateVector2D(.5, .5))
    if not number(instance) or not number(other) or instance ~= other or not corner or not center then return end
    local north, west = corner:GetXY()
    local x, y = center:GetXY()
    if not number(north) or not number(west) or not number(x) or not number(y)
        or north <= x or west <= y then return end
    return instance, north, west, 2 * (north - x), 2 * (west - y)
end

local function cabinet(frame)
    frame:EnableMouse(false)
    local rim = frame:CreateTexture(nil, "BORDER")
    rim:SetAllPoints(frame)
    rim:SetColorTexture(.65, .48, .24, 1)
    local face = frame:CreateTexture(nil, "BORDER", nil, 1)
    face:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    face:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    face:SetColorTexture(.045, .060, .068, 1)
end

local function create(key, path)
    local frame = CreateFrame("Frame", nil, layer)
    cabinet(frame)
    frame:SetSize(WIDTH, HEIGHT)
    local lead = frame:CreateLine(nil, "BACKGROUND")
    lead:SetColorTexture(.97, .74, .33, 1)
    lead:SetThickness(1.5)
    lead:SetEndPoint("CENTER", frame, 0, 0)
    local dot = frame:CreateTexture(nil, "ARTWORK")
    dot:SetSize(6, 6)
    dot:SetColorTexture(.10, .08, .04, 1)
    local center = frame:CreateTexture(nil, "OVERLAY")
    center:SetSize(4, 4)
    center:SetPoint("CENTER", dot, "CENTER")
    center:SetColorTexture(1, .80, .37, 1)
    return {
        key = key, path = path, frame = frame, lead = lead, dot = dot, active = {},
        tildeBox = {x = 4, y = 3, w = 7, h = 14, gap = 0},
        clockBox = {x = 12, y = 3, w = 42, h = 14, gap = 1},
    }
end

-- One shared, mouse-transparent panel outside the scrolling canvas. It
-- never resizes a pin or takes ownership of another addon's GameTooltip.
local function createDetail()
    local frame = CreateFrame("Frame", nil, UIParent)
    cabinet(frame)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    local function line(font, y, color)
        local text = frame:CreateFontString(nil, "ARTWORK", font)
        text:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -y)
        text:SetTextColor(color[1], color[2], color[3])
        return text
    end
    frame.route = line("GameFontNormal", 9, gold)
    frame.times = line("GameFontHighlight", 28, gray)
    frame.source = line("GameFontHighlightSmall", 48, gray)
    return frame
end

local kinds = { boat = "Boat", zeppelin = "Zeppelin", airship = "Skycutter" }
local sources = { ["local"] = "Local observation", peer = "Player report", voyager = "Voyager" }
local function showDetail(card)
    if not detail then detail = createDetail() end
    local info = ns.Standalone.Stop(card.key)
    local record = card.record
    local source = record and (sources[record.source] or record.source) or "No timing"
    local times, color = "Waiting for timing", gray
    if record then
        local dock = card.arrival == 0 and "Boarding" or "Docks in " .. ns.Timing.Format(card.arrival)
        times = dock .. "  ·  Departs in " .. ns.Timing.Format(card.departure)
        color = card.arrival == 0 and green or ivory
        if not record.verified then
            source = source .. " estimate"
            if record.uncertainty then source = source .. " (±" .. record.uncertainty .. "s)" end
        elseif record.calibration and record.calibration.period then
            source = source .. " · Calibrated"
        end
    end
    detail.route:SetText(info.stop.name .. " to " .. info.destination)
    detail.times:SetText(times)
    detail.times:SetTextColor(color[1], color[2], color[3])
    detail.source:SetText(kinds[info.kind] .. " · " .. source)
    detail:SetSize(math.ceil(max(detail.route:GetStringWidth(), detail.times:GetStringWidth(),
        detail.source:GetStringWidth())) + 20, DETAIL_HEIGHT)
    local top = card.frame:GetTop()
    local above = number(top) and top * card.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        + DETAIL_HEIGHT + DETAIL_GAP <= UIParent:GetHeight()
    detail:ClearAllPoints()
    if above then detail:SetPoint("BOTTOM", card.frame, "TOP", 0, DETAIL_GAP)
    else detail:SetPoint("TOP", card.frame, "BOTTOM", 0, -DETAIL_GAP) end
    detail:Show()
end

local function hover(card)
    if card == hovered then return end
    hovered = card
    if card then showDetail(card) elseif detail then detail:Hide() end
end

-- IsMouseOver also hits clipped frames and frames behind other windows.
-- Only check focus ancestry when the cursor actually touches a timer.
local function overMap()
    local scroll = WorldMapFrame.ScrollContainer or canvas
    if not scroll:IsMouseOver() then return false end
    local focus
    if GetMouseFoci then
        local list = GetMouseFoci()
        focus = list and list[1]
    elseif GetMouseFocus then
        focus = GetMouseFocus()
    else
        return true
    end
    while focus do
        if focus == scroll then return true end
        if focus.IsForbidden and focus:IsForbidden() then return false end
        focus = focus:GetParent()
    end
    return false
end

local function clear()
    hover(nil)
    for i = #visible, 1, -1 do
        local card = visible[i]
        ns.Display.ResetFields(card)
        card.frame:Hide()
        visible[i] = nil
    end
    mapID, width, height = nil, nil, nil
end

local function project(id, mine)
    clear()
    mapID, faction, retryBounds = id, mine, false
    if not supported[id] then return end
    local ok, instance, north, west, tall, wide = pcall(bounds, id)
    if not ok or not instance then
        retryBounds = true
        return
    end
    for pathID, path in pairs(ns.Paths) do
        if not mine or not path.faction or path.faction == mine then
            for _, pier in ipairs(path.stops) do
                if pier.map == instance and (zones[pier.name] == id or continents[instance] == id) then
                    local u, v = (west - pier.y) / wide, (north - pier.x) / tall
                    if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
                        local key = pier.id .. ":" .. pier.side
                        local card = cards[key] or create(key, pathID)
                        card.u, card.v = u, v
                        cards[key], visible[#visible+1] = card, card
                    end
                end
            end
        end
    end
    -- Stable placement when clocks change order at shared docks.
    table.sort(visible, function(a, b)
        if a.v == b.v then return a.key < b.key end
        return a.v < b.v
    end)
end

-- Keep each marker at the actual pier. Try nearby label positions without
-- covering neighboring piers or the boards already placed above them.
local function place(card, index, scale)
    local x, y = card.u * width, card.v * height
    local left, top, best
    local function try(a, b)
        a = max(2, min(a, width - WIDTH - 2))
        b = max(2, min(b, height - HEIGHT - 2))
        local score = 0
        for i, other in ipairs(visible) do
            if i < index and a < other.left + WIDTH + 3 and a + WIDTH + 3 > other.left
                and b < other.top + HEIGHT + 3 and b + HEIGHT + 3 > other.top then
                score = score + 10
            end
            local px, py = other.u * width, other.v * height
            if px > a - 8 and px < a + WIDTH + 8 and py > b - 8 and py < b + HEIGHT + 8 then
                score = score + 1
            end
        end
        if not best or score < best then left, top, best = a, b, score end
        return score == 0
    end
    for step = 0, 6 do
        local d = GAP + step * (HEIGHT + 3)
        local above, below = y - HEIGHT - d, y + d
        if try(x - WIDTH/2, above) or try(x - WIDTH/2, below)
            or try(x + d, y - HEIGHT/2) or try(x - WIDTH - d, y - HEIGHT/2)
            or try(x + GAP, above) or try(x - WIDTH - GAP, above)
            or try(x + GAP, below) or try(x - WIDTH - GAP, below) then break end
    end
    card.left, card.top = left, top
    card.frame:SetScale(scale)
    card.frame:SetPoint("TOPLEFT", layer, "TOPLEFT", left, -top)
    card.dot:SetPoint("CENTER", card.frame, "TOPLEFT", x - left, top - y)
    card.lead:SetStartPoint("TOPLEFT", card.frame, x - left, top - y)
    card.frame:Show()
end

local function paint(server, now, instant)
    if now >= nextSnapshot then
        ns.Voyager.RefreshRoutes()
        nextSnapshot = now + 5
    end
    for _, card in ipairs(visible) do
        local record = ns.Standalone.Record(card.path)
        card.record = record
        local clock, color, estimate = "--:--", gray, ""
        if record then
            local arrival, departure = ns.Standalone.Predict(card.key, record, server)
            card.arrival, card.departure = arrival, departure
            clock = string.format("%02d:%02d", math.floor(departure/60), departure%60)
            color = arrival == 0 and green or gold
            if not record.verified then estimate = "~" end
        end
        -- Center confirmed clocks once the estimate marker disappears.
        local x = estimate == "" and 8 or 12
        if card.clockBox.x ~= x then
            card.clockBox.x = x
            if card.clock then card.clock.text = nil end
        end
        -- Only the time flaps move. Map activity never enters the audio path.
        ns.Display.Field(card, "tilde", card.tildeBox, estimate, color, now, 0)
        ns.Display.Field(card, "clock", card.clockBox, clock, color, now, instant and 0 or nil)
        if hovered == card then showDetail(card) end
    end
end

local function update(server)
    local map = WorldMapFrame
    local id = map and map:GetMapID()
    if not number(id) then
        if mapID then clear() end
        return
    end
    local mine = faction
    if server or id ~= mapID then mine = not settings.showAllFactions and ns.Routes.PlayerFaction() end
    -- A missing projection during a map transition can recover on the next
    -- regular poll. Never retry failed coordinate queries at the frame rate.
    if id ~= mapID or faction ~= mine or (server and retryBounds) then
        project(id, mine)
    end
    if #visible == 0 then return end
    local scroll = map.ScrollContainer
    local zoom = map.GetCanvasScale and map:GetCanvasScale()
        or scroll and scroll.GetCanvasScale and scroll:GetCanvasScale() or canvas:GetScale()
    if not number(zoom) or zoom <= 0 then return end
    -- Lay out in board units so labels, clamping and pier offsets agree
    -- at every size. Cancel map zoom to keep the chosen size on screen.
    local scale = (settings.mapScale or 100) / 100 / zoom
    local w, h = canvas:GetWidth() / scale, canvas:GetHeight() / scale
    if w <= 0 or h <= 0 then return end
    local initial = not width
    if w ~= width or h ~= height or scale ~= lastScale then
        width, height, lastScale = w, h, scale
        for i, card in ipairs(visible) do place(card, i, scale) end
    end
    if initial or server then paint(server or GetServerTime(), GetTime(), initial) end
end

local function onUpdate()
    update()
    local now = GetTime()
    local hit
    for _, card in ipairs(visible) do
        if next(card.active) then ns.Display.AdvanceFields(card, now) end
        if card.frame:IsMouseOver() then hit = card end
    end
    hover(hit and overMap() and hit or nil)
end

function MapBoards.Hide()
    if layer then layer:Hide() end
end

-- A child of the map canvas pans and clips with it. Avoid replacing any
-- Blizzard scripts or registering mouse handlers on the map itself.
function MapBoards.Refresh(db, server)
    local map = WorldMapFrame
    if not db.showMapBoards or not map or not map.GetMapID or not C_Map
        or not C_Map.GetWorldPosFromMapPos or not CreateVector2D then return MapBoards.Hide() end
    local child = map.GetCanvas and map:GetCanvas() or map.ScrollContainer and map.ScrollContainer.Child
    if not child then return MapBoards.Hide() end
    settings = db
    if child ~= canvas then
        MapBoards.Hide()
        canvas = child
        layer = CreateFrame("Frame", nil, canvas)
        layer:SetAllPoints(canvas)
        layer:EnableMouse(false)
        -- Stay above the exploration overlay, including a fully revealed map.
        layer:SetFrameLevel(canvas:GetFrameLevel() + 3000)
        layer:SetScript("OnUpdate", onUpdate)
        layer:SetScript("OnHide", clear)
        cards = {}
    end
    layer:Show()
    if layer:IsVisible() then update(server) end
end
