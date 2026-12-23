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
local friendly, neutral, hostile
local stitched, layerLevel, viewLeft, viewTop, viewRight, viewBottom
local cards, projected, visible = {}, {}, {}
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
    frame:Hide()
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
        local marker = card.stale and "~" or ""
        times = "Departs in " .. marker .. ns.Timing.Format(card.departure)
        color = ivory
        if card.arrival > 0 then
            times = "Docks in " .. marker .. ns.Timing.Format(card.arrival) .. "  ·  " .. times
        elseif not card.stale then
            times, color = "Boarding  ·  " .. times, green
        end
        if card.estimate then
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

local function hide(card)
    if hovered == card then hover(nil) end
    ns.Display.ResetFields(card)
    card.frame:Hide()
    card.inView = nil
end

local function clear()
    for i = #visible, 1, -1 do
        hide(visible[i])
        visible[i] = nil
    end
    for i = #projected, 1, -1 do projected[i] = nil end
    mapID, width, height, stitched = nil, nil, nil, nil
end

-- OpenMap keeps Blizzard's canvas but changes the map under its centre.
-- Its canvas coordinates can legitimately be outside that map's 0..1 box.
local function stitchedMap()
    local api = OpenMapAPI
    if type(api) ~= "table" or type(api.CanvasFromWorldPos) ~= "function"
        or type(api.IsStitched) ~= "function" then return end
    local ok, active = pcall(api.IsStitched)
    if ok and active then return api end
end

local function setLayerLevel(api)
    if InCombatLockdown and InCombatLockdown() then return end
    local level = canvas:GetFrameLevel() + 3000
    if api and api.ArtTopLevel then
        local ok, top = pcall(api.ArtTopLevel)
        if ok and number(top) then level = max(level, top + 2) end
    end
    if level ~= layerLevel then
        layer:SetFrameLevel(level)
        layerLevel = level
    end
end

local function project(id, mine, api)
    clear()
    mapID, faction, stitched, retryBounds = id, mine, api, false
    friendly, neutral, hostile = settings.showFriendly, settings.showNeutral, settings.showHostile
    local ok, instance, north, west, tall, wide
    if not api then
        if not supported[id] then return end
        ok, instance, north, west, tall, wide = pcall(bounds, id)
        if not ok or not instance then
            retryBounds = true
            return
        end
    end
    local eligible = false
    for pathID, path in pairs(ns.Paths) do
        if ns.Options.ShowRoute(settings, path.faction, mine) then
            eligible = true
            for _, pier in ipairs(path.stops) do
                local u, v
                if api then
                    -- A nil result is normal for an unstitched continent (Zephras Isle).
                    ok, u, v = pcall(api.CanvasFromWorldPos, pier.map, pier.x, pier.y)
                    if not ok then retryBounds = true end
                elseif pier.map == instance and (zones[pier.name] == id or continents[instance] == id) then
                    u, v = (west - pier.y) / wide, (north - pier.x) / tall
                    if u < 0 or u > 1 or v < 0 or v > 1 then u = nil end
                end
                if number(u) and number(v) then
                    local key = pier.id .. ":" .. pier.side
                    local card = cards[key] or create(key, pathID)
                    card.u, card.v = u, v
                    cards[key], projected[#projected+1] = card, card
                end
            end
        end
    end
    if api and eligible and #projected == 0 then retryBounds = true end
    -- Stable placement when clocks change order at shared docks.
    table.sort(projected, function(a, b)
        if a.v == b.v then return a.key < b.key end
        return a.v < b.v
    end)
end

-- OpenMap scrolls past the host map's edges. Clamp the labels to the
-- actual window and keep the gold dots at the unmodified port positions.
local function viewport(scroll, w, h, size)
    if not stitched then return 0, 0, w, h end
    if scroll and scroll.GetCurrentScrollX and scroll.GetCurrentScrollY then
        local u, v = scroll:GetCurrentScrollX(), scroll:GetCurrentScrollY()
        local sw, sh = scroll:GetWidth(), scroll:GetHeight()
        if number(u) and number(v) and number(sw) and number(sh) and sw > 0 and sh > 0 then
            local x, y = u * w, v * h
            local dx, dy = sw / (2 * size), sh / (2 * size)
            return x - dx, y - dy, x + dx, y + dy
        end
    end
    -- Let the scroll frame clip the pins while its view is being initialized.
    return -math.huge, -math.huge, math.huge, math.huge
end

local function visiblePorts()
    local count, added = 0, false
    for _, card in ipairs(projected) do
        local x, y = card.u * width, card.v * height
        if x >= viewLeft and x <= viewRight and y >= viewTop and y <= viewBottom then
            count = count + 1
            visible[count] = card
            if not card.inView then added, card.inView = true, true end
        elseif card.inView then
            hide(card)
        end
    end
    for i = #visible, count + 1, -1 do visible[i] = nil end
    return added
end

-- Keep each marker at the actual pier. Try nearby label positions without
-- covering neighboring piers or the boards already placed above them.
local function place(card, index, scale)
    local x, y = card.u * width, card.v * height
    local left, top, best
    local function try(a, b)
        a = max(viewLeft + 2, min(a, viewRight - WIDTH - 2))
        b = max(viewTop + 2, min(b, viewBottom - HEIGHT - 2))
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
            card.estimate, card.stale = ns.Ledger.IsEstimate(record, server)
            color = arrival == 0 and not card.stale and green or gold
            if card.estimate then estimate = "~" end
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
    local api = stitchedMap()
    local mine = faction
    if server or id ~= mapID then mine = ns.Routes.PlayerFaction() end
    -- A missing projection during a map transition can recover on the next
    -- regular poll. Never retry failed coordinate queries at the frame rate.
    if server or id ~= mapID or api ~= stitched then setLayerLevel(api) end
    if id ~= mapID or api ~= stitched or faction ~= mine or (server and retryBounds)
        or friendly ~= settings.showFriendly or neutral ~= settings.showNeutral
        or hostile ~= settings.showHostile then
        project(id, mine, api)
    end
    if #projected == 0 then return end
    local scroll = map.ScrollContainer
    local zoom = map.GetCanvasScale and map:GetCanvasScale()
        or scroll and scroll.GetCanvasScale and scroll:GetCanvasScale() or canvas:GetScale()
    if not number(zoom) or zoom <= 0 then return end
    -- Lay out in board units so labels, clamping and pier offsets agree
    -- at every size. Cancel map zoom to keep the chosen size on screen.
    local size = (settings.mapScale or 100) / 100
    local scale = size / zoom
    local w, h = canvas:GetWidth() / scale, canvas:GetHeight() / scale
    if w <= 0 or h <= 0 then return end
    local l, t, r, b = viewport(scroll, w, h, size)
    local added
    if w ~= width or h ~= height or scale ~= lastScale
        or l ~= viewLeft or t ~= viewTop or r ~= viewRight or b ~= viewBottom then
        width, height, lastScale = w, h, scale
        viewLeft, viewTop, viewRight, viewBottom = l, t, r, b
        added = visiblePorts()
        for i, card in ipairs(visible) do place(card, i, scale) end
    end
    if #visible > 0 and (added or server) then paint(server or GetServerTime(), GetTime(), added) end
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
    if not db.showMapBoards or not map or not map.GetMapID
        or not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D or stitchedMap()) then
        return MapBoards.Hide()
    end
    local child = map.GetCanvas and map:GetCanvas() or map.ScrollContainer and map.ScrollContainer.Child
    if not child then return MapBoards.Hide() end
    settings = db
    if child ~= canvas then
        MapBoards.Hide()
        canvas = child
        layer = CreateFrame("Frame", nil, canvas)
        layer:SetAllPoints(canvas)
        layer:EnableMouse(false)
        layerLevel = nil
        layer:SetScript("OnUpdate", onUpdate)
        layer:SetScript("OnHide", clear)
        cards = {}
    end
    layer:Show()
    if layer:IsVisible() then update(server) end
end
