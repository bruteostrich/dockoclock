local addon, ns = ...
local Station = {}
ns.Station = Station

local panel, heading, countText, empty, emptyTitle, emptyHint
local lastHeight, lastScale
local requestedScale = 1
local settings, nextSnapshot = {}, 0
local suspended = false
local rows = {}
local WIDTH, TOP, PITCH, FOOT = 880, 86, 28, 44
local OPEN, CHANGE = 2.75, 2.15
local brass, ivory = {1, .81, .44}, {1, .97, .87}
local muted, green = {.73, .79, .81}, {.53, .94, .69}
local colors = { Alliance = {.39, .70, 1}, Horde = {1, .43, .32}, Neutral = brass }
local piers = {
    [ns.Routes.Auberdine.north] = "Auberdine - North",
    [ns.Routes.Auberdine.west] = "Auberdine - West",
    [ns.Routes.Auberdine.south] = "Auberdine - South",
}
local timeBox = { x = 709, y = 20, w = 95, h = 31, gap = 1.6 }
local fromBox = { x = 108, y = 3, w = 249, h = 22, gap = 1 }
local toBox = { x = 370, y = 3, w = 249, h = 22, gap = 1 }
local statusBox = { x = 632, y = 3, w = 113, h = 22, gap = 1 }
-- Keep the five timer flaps aligned when a report gains confirmation.
local tildeBox = { x = 746.5, y = 2, w = 10, h = 24, gap = 0 }
local timerBox = { x = 758, y = 2, w = 99, h = 24, gap = 1.5 }
local fields = { "origin", "destination", "status", "clock" }

-- Board filters by the player's faction. Hostile routes are hidden until
-- the player asks for them. Neutral services stay on by default.
local filters = {
    { relation = "friendly", setting = "boardFriendly", label = "Friendly" },
    { relation = "neutral", setting = "boardNeutral", label = "Neutral" },
    { relation = "hostile", setting = "boardHostile", label = "Hostile" },
}
local swatches, filterChecks = {}, {}

function Station.Init(db)
    settings = db
    settings.boardView = settings.boardView == "arrivals" and "arrivals" or "departures"
    settings.showUntimed = settings.showUntimed == true
    settings.boardFriendly = settings.boardFriendly ~= false
    settings.boardNeutral = settings.boardNeutral ~= false
    settings.boardHostile = settings.boardHostile == true
end

-- A route without a faction is neutral. While the player's faction is
-- unknown, faction routes are neither friendly nor hostile and stay shown.
function Station.Relation(faction, mine)
    if faction ~= "Alliance" and faction ~= "Horde" then return "neutral" end
    if not mine then return end
    return faction == mine and "friendly" or "hostile"
end

local function wanted(trip, mine)
    local relation = Station.Relation(trip.faction, mine)
    if not relation then return true end
    for _, filter in ipairs(filters) do
        if filter.relation == relation then return settings[filter.setting] == true end
    end
    return true
end

local function fill(parent, x, y, w, h, r, g, b)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    texture:SetSize(w, h)
    texture:SetColorTexture(r, g, b)
    return texture
end

local function caption(parent, x, y, w, h, text, color, font)
    local label = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    label:SetSize(w, h)
    label:SetJustifyH("LEFT")
    label:SetTextColor(color[1], color[2], color[3])
    label:SetText(text)
    return label
end

-- Slice the original cabinet at the inner rim. The screws stay round
-- as the frame grows from a single crossing to the full timetable.
local function cabinet()
    local art = "Interface\\AddOns\\" .. addon .. "\\Media\\Cabinet.tga"
    local u, v = {0, 8/244, 236/244, 1}, {0, 7/76, 68/76, 1}
    local left, right = {"LEFT","LEFT","RIGHT"}, {"LEFT","RIGHT","RIGHT"}
    local top, bottom = {"TOP","TOP","BOTTOM"}, {"TOP","BOTTOM","BOTTOM"}
    local start, finish = {0, 10, -10}, {10, -10, 0}
    for i = 1, 3 do
        for j = 1, 3 do
            local a = top[j] .. left[i]
            local b = bottom[j] .. right[i]
            local part = panel:CreateTexture(nil, "BACKGROUND")
            part:SetPoint("TOPLEFT", panel, a, start[i], -start[j])
            part:SetPoint("BOTTOMRIGHT", panel, b, finish[i], -finish[j])
            if i == 2 and j == 2 then
                part:SetColorTexture(.056, .075, .083)
            else
                part:SetTexture(art)
                part:SetTexCoord(u[i], u[i+1], v[j], v[j+1])
            end
        end
    end
end

local function section(anchor, y, h)
    local frame = CreateFrame("Frame", nil, panel)
    frame:SetSize(WIDTH, h)
    frame:SetPoint(anchor, panel, anchor, 0, y)
    return frame
end

local function stopAnimation()
    panel:SetScript("OnUpdate", nil)
    ns.Audio.Stop(heading)
    heading.tickAt, heading.tickSeconds, heading.quietUntil = nil, nil, nil
    ns.Display.ResetFields(heading)
    for _, row in ipairs(rows) do
        ns.Display.ResetFields(row)
        row.frame:Hide()
    end
end

-- The headings share the row artwork. Leave the selected tab underlined
-- so the current view is clear at small scales and without color cues.
local function viewTab(view, x)
    local text = view:upper()
    local box = { x = x, y = 19, w = #text * 22 - 2, h = 33, gap = 2 }
    local line = fill(heading.frame, x, 55, box.w, 2, brass[1], brass[2], brass[3])
    local button = CreateFrame("Button", nil, panel)
    button:SetPoint("TOPLEFT", panel, "TOPLEFT", x - 6, -12)
    button:SetSize(box.w + 12, 48)
    local function draw(hover)
        local selected = settings.boardView == view
        local color = selected and brass or hover and ivory or muted
        ns.Display.Field(heading, view, box, text, color, 0, 0)
        if selected then line:Show() else line:Hide() end
    end
    button:SetScript("OnEnter", function() draw(true) end)
    button:SetScript("OnLeave", function() draw(false) end)
    button:SetScript("OnClick", function()
        if settings.boardView == view then return end
        settings.boardView = view
        Station.Refresh()
    end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function() panel:StartMoving() end)
    button:SetScript("OnDragStop", function() panel:StopMovingOrSizing() end)
    return draw
end

local function create()
    panel = CreateFrame("Frame", "DockOClockStation", UIParent)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    panel:SetSize(WIDTH, TOP + FOOT + 3 * PITCH)
    panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -72)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        stopAnimation()
    end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1] = "DockOClockStation" end
    cabinet()
    heading = { frame = section("TOPLEFT", 0, TOP), active = {} }
    local head = heading.frame
    heading.drawDepartures = viewTab("departures", 23)
    heading.drawArrivals = viewTab("arrivals", 259)
    fill(head, 452, 21, 1, 28, .49, .37, .21)
    caption(head, 470, 18, 140, 34, "Dock O’Clock", ivory, "GameFontNormalLarge")
    caption(head, 615, 19, 91, 32, "REALM TIME", brass)
    fill(head, 16, 61, WIDTH-32, 1, .49, .37, .21)
    caption(head, 32, 64, 72, 20, "TYPE", brass)
    caption(head, fromBox.x, 64, fromBox.w, 20, "FROM", brass)
    caption(head, toBox.x, 64, toBox.w, 20, "TO", brass)
    caption(head, statusBox.x, 64, statusBox.w, 20, "STATUS", brass)
    heading.timerLabel = caption(head, timerBox.x, 64, timerBox.w, 20, "", brass)
    local closeButton = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    closeButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -20, -19)
    closeButton:SetScript("OnClick", Station.Close)
    local footer = section("BOTTOMLEFT", 0, FOOT)
    fill(footer, 16, 3, WIDTH-32, 1, .49, .37, .21)
    countText = caption(footer, 24, 7, 180, 22, "", muted)
    for i, filter in ipairs(filters) do
        local x = 535 + (i-1)*111
        local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        box:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", x - 4, 6)
        box:SetSize(24, 24)
        box:SetHitRectInsets(0, -80, 0, 0)
        box:SetChecked(settings[filter.setting] == true)
        box:SetScript("OnClick", function(self)
            settings[filter.setting] = self:GetChecked() and true or false
            Station.Refresh()
        end)
        filterChecks[filter.relation] = box
        swatches[filter.relation] = fill(footer, x + 22, 12, 4, 11, 1, 1, 1)
        caption(footer, x + 31, 7, 76, 22, filter.label, ivory)
    end
    local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    check:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 205, 6)
    check:SetSize(24, 24)
    check:SetHitRectInsets(0, -145, 0, 0)
    check:SetChecked(settings.showUntimed == true)
    caption(footer, 232, 7, 150, 22, "Show untimed routes", ivory)
    check:SetScript("OnClick", function(self)
        settings.showUntimed = self:GetChecked() and true or false
        Station.Refresh()
    end)
    caption(footer, 391, 7, 143, 22, "~ Unconfirmed", muted)
    empty = section("TOPLEFT", -TOP, 3*PITCH)
    emptyTitle = caption(empty, 32, 11, WIDTH-64, 26, "", ivory, "GameFontNormalLarge")
    emptyHint = caption(empty, 32, 43, WIDTH-64, 22, "", muted, "GameFontHighlight")
end

-- The cabinet has fixed rows. Sorting changes the departure assigned to
-- each position, so all the intervening rows turn over in place.
local function newRow(i)
    local frame = CreateFrame("Frame", nil, panel)
    frame:SetSize(WIDTH, PITCH)
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -TOP - (i-1)*PITCH)
    return {
        frame = frame, active = {},
        marker = fill(frame, 21, 4, 4, 20, 1, 1, 1),
        kind = caption(frame, 32, 1, 74, PITCH-2, "", ivory),
    }
end

local function advance()
    local now = GetTime()
    local moving = ns.Display.AdvanceFields(heading, now)
    for _, row in ipairs(rows) do
        if row.key and ns.Display.AdvanceFields(row, now) then moving = true end
    end
    if heading.tickAt and now >= heading.tickAt then
        if now - heading.tickAt < .15 then ns.Audio.Play(heading, "tick", heading.tickSeconds) end
        heading.tickAt, heading.tickSeconds = nil, nil
    end
    if not moving and not heading.tickAt then panel:SetScript("OnUpdate", nil) end
end

local function pad(name)
    local upper = name:upper():gsub("’", "'")
    return string.format("%-22s", upper)
end

local function paint(row, trip, now, switched)
    local color, state = brass, "SCHEDULED"
    if not trip.seconds then color, state = muted, "NO TIMING"
    elseif trip.arrived then color, state = green, "ARRIVED  "
    elseif trip.boarding then color, state = green, "BOARDING " end
    local duration = not row.key and OPEN or (switched or row.key ~= trip.key) and CHANGE or nil
    local changed = duration or (row.status.text ~= state and CHANGE or nil)
    if duration then
        local marker = colors[trip.faction] or colors.Neutral
        row.marker:SetColorTexture(marker[1], marker[2], marker[3])
        row.kind:SetText(trip.kind:upper())
        -- Even two services with the same port or status turn over together.
        for _, name in ipairs(fields) do
            if row[name] then row[name].text = nil end
        end
        ns.Display.Field(row, "origin", fromBox, pad(piers[trip.key] or trip.origin), muted, now, duration)
        ns.Display.Field(row, "destination", toBox, pad(piers[trip.arrivalKey] or trip.destination), ivory, now, duration)
    end
    local clock = trip.seconds and string.format("%02d:%02d",
        math.floor(trip.seconds / 60), trip.seconds % 60) or "--:--"
    ns.Display.Field(row, "status", statusBox, state, color, now, changed)
    ns.Display.Field(row, "tilde", tildeBox, trip.seconds and trip.unconfirmed and "~" or "", color, now, 0)
    ns.Display.Field(row, "clock", timerBox, clock, color, now, duration)
    row.key, row.seconds = trip.key, trip.seconds
    row.frame:Show()
    return changed
end

-- Keep the preference when a long timetable temporarily needs less space.
local function resize(height)
    local scale = math.min(requestedScale, (UIParent:GetWidth()-32)/WIDTH, (UIParent:GetHeight()-32)/height)
    if scale <= 0 then return end
    if lastHeight ~= height then panel:SetHeight(height) end
    if lastScale ~= scale then panel:SetScale(scale) end
    lastHeight, lastScale = height, scale
end

function Station.SetScale(percent)
    requestedScale = percent / 100
    if lastHeight and panel:IsShown() then resize(lastHeight) end
end

function Station.Refresh()
    if not panel or not panel:IsShown() then return end
    local server, now = GetServerTime(), GetTime()
    -- Callbacks handle Voyager updates immediately. Also pick up remote
    -- routes on API builds that omit some callbacks, only while open.
    if now >= nextSnapshot then
        ns.Voyager.RefreshRoutes()
        nextSnapshot = now + 5
    end
    local view = settings.boardView
    local arrivals = view == "arrivals"
    local switched = heading.view ~= view
    if switched then
        heading.view = view
        heading.drawDepartures()
        heading.drawArrivals()
        heading.timerLabel:SetText(arrivals and "ARRIVES IN" or "DEPARTS IN")
    end
    local all, trips, mine = ns.Departures.List(server, settings.showUntimed, arrivals), {}, ns.Routes.PlayerFaction()
    for _, trip in ipairs(all) do
        if wanted(trip, mine) then trips[#trips + 1] = trip end
    end
    -- Swatches follow the player's faction colors. Unknown shows both sides.
    local hostile = mine == "Alliance" and "Horde" or mine == "Horde" and "Alliance"
    for relation, color in pairs({ friendly = colors[mine or "Alliance"], neutral = colors.Neutral,
                                   hostile = colors[hostile or "Horde"] }) do
        swatches[relation]:SetColorTexture(color[1], color[2], color[3])
    end
    resize(TOP + FOOT + (#trips > 0 and #trips or 3)*PITCH)
    if #trips == 0 then
        if #all > 0 then
            emptyTitle:SetText("No " .. view .. " match the board filters")
            emptyHint:SetText("Tick Friendly, Neutral or Hostile below to show more routes.")
        else
            emptyTitle:SetText("No " .. view .. " recorded yet")
            emptyHint:SetText("Stand still on deck through departure or receive a timing from another player.")
        end
        empty:Show()
    else
        empty:Hide()
    end
    local hour, minute
    if GetGameTime then hour, minute = GetGameTime() end
    local clock = hour and minute and string.format("%02d:%02d", hour, minute) or "--:--"
    ns.Display.Field(heading, "clock", timeBox, clock, brass, now, not heading.clock and 0 or nil)
    local paths, count, timed = {}, 0, 0
    local opening, changed, tick = false, false, false
    local nextSeconds
    local moving = next(heading.active) ~= nil
    for i, trip in ipairs(trips) do
        local row = rows[i] or newRow(i)
        rows[i] = row
        -- Arrived vessels hold at zero. Tick the first running clock.
        if not nextSeconds and trip.seconds and trip.seconds > 0 then
            nextSeconds = trip.seconds
            tick = row.seconds ~= nextSeconds
        end
        local roll = paint(row, trip, now, switched)
        -- A timing correction can flip a lower clock between top-row ticks.
        if not moving and next(row.active) then moving = true end
        if roll == OPEN then opening = true elseif roll == CHANGE then changed = true end
        if trip.seconds then timed = timed + 1 end
        if not paths[trip.path] then paths[trip.path], count = true, count+1 end
    end
    for i = #trips + 1, #rows do
        local row = rows[i]
        if row.key then
            ns.Display.ResetFields(row)
            row.key, row.seconds = nil, nil
            row.frame:Hide()
        end
    end
    local total = settings.showUntimed and (timed .. "/" .. #trips .. " timed") or (#trips .. " " .. view)
    countText:SetText(string.format("%s  ·  %d %s", total, count, count == 1 and "route" or "routes"))
    if opening or changed then
        heading.quietUntil = now + (opening and OPEN or CHANGE)
        heading.tickAt, heading.tickSeconds = nil, nil
        ns.Audio.Play(heading, opening and "opening" or "change")
    elseif tick and now >= (heading.quietUntil or 0) then
        heading.tickAt, heading.tickSeconds = now + .123, nextSeconds
    elseif not nextSeconds then
        heading.tickAt, heading.tickSeconds = nil, nil
    end
    if moving or heading.tickAt then panel:SetScript("OnUpdate", advance) end
end

function Station.Close()
    suspended = false
    if panel then panel:Hide() end
end

-- A loading screen interrupts the display, but it doesn't close the
-- passenger's timetable. Keep this intent in memory for this session only.
function Station.Suspend()
    if panel and panel:IsShown() then
        suspended = true
        panel:Hide()
    end
end

function Station.Resume()
    if not suspended then return end
    suspended, nextSnapshot = false, 0
    panel:Show()
    -- Main's entry poll refreshes the retained rows from current server time.
end

function Station.Toggle()
    if not panel then create() end
    if suspended or panel:IsShown() then return Station.Close() end
    for _, row in ipairs(rows) do row.key = nil end
    nextSnapshot = 0
    panel:Show()
    Station.Refresh()
end
