local addon, ns = ...
local Display = { WIDTH = 244, HEIGHT = 76 }
ns.Display = Display

local MEDIA = "Interface\\AddOns\\" .. addon .. "\\Media\\"
local OPEN, CHANGE, TICK = 2.75, 2.15, 0.145
local FLIGHT_REMINDER = 30
local ivory = { 1, 0.97, 0.87 }
local gold, green = { 1, 0.80, 0.38 }, { 0.53, 0.94, 0.69 }
local red, gray = { 1, 0.57, 0.47 }, { 0.78, 0.81, 0.84 }

-- Each 64px square has a two-pixel gutter. Split it at the hinge.
local glyphs = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:-~.'?/"
local atlas = {}
for i = 0, #glyphs - 1 do
    local x, y = i % 8 * 64, math.floor(i / 8) * 64
    atlas[glyphs:sub(i+1, i+1)] = {
        left = (x+2)/512, right = (x+62)/512,
        top = (y+2)/512, mid = (y+32)/512, bottom = (y+62)/512,
    }
end

local function face(texture, char, upper, color, shade)
    local uv = atlas[char] or atlas["?"]
    texture:SetTexCoord(uv.left, uv.right, upper and uv.top or uv.mid, upper and uv.mid or uv.bottom)
    texture:SetVertexColor(color[1]*shade, color[2]*shade, color[3]*shade)
end

local function flap(frame, layer)
    local tex = frame:CreateTexture(nil, layer)
    tex:SetTexture(MEDIA .. "Flaps.tga")
    -- A half flap must be able to shrink below a whole UI pixel.
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    tex:Hide()
    return tex
end

local function newCell(frame)
    return { top = flap(frame, "ARTWORK"), bottom = flap(frame, "ARTWORK"),
        moving = flap(frame, "OVERLAY"), drops = {} }
end

local function hide(cell)
    cell.top:Hide()
    cell.bottom:Hide()
    cell.moving:Hide()
    cell.goal, cell.upper = nil, nil
end

local function place(cell, frame, x, y, width, height)
    cell.x, cell.y = x, y
    cell.half, cell.width = height/2, width
    cell.top:ClearAllPoints()
    cell.bottom:ClearAllPoints()
    cell.top:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    cell.bottom:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y-cell.half)
    cell.top:SetSize(width, cell.half)
    cell.bottom:SetSize(width, cell.half)
    cell.top:Show()
    cell.bottom:Show()
end

local function settle(cell)
    face(cell.top, cell.goal, true, cell.color, 1)
    face(cell.bottom, cell.goal, false, cell.color, 1)
    cell.moving:Hide()
    cell.upper = nil
end

-- The two fixed faces reveal the new top and the old bottom. The third
-- texture folds the old top down to the hinge, then unfolds the new bottom.
local function letter(cell, step)
    if step == 0 then return cell.from end
    if step == cell.count then return cell.goal end
    if cell.clock then return "-" end
    return string.char(65 + (cell.goal:byte() - 65 - cell.count + step) % 26)
end

local function draw(cell, now)
    local step = cell.step
    while step <= cell.count and now >= cell.drops[step] do step = step + 1 end
    if step > cell.count then settle(cell); return true end
    local remaining = cell.drops[step] - now
    if remaining > cell.swing then
        if cell.step ~= step then
            local ch = letter(cell, step-1)
            face(cell.top, ch, true, cell.color, 1)
            face(cell.bottom, ch, false, cell.color, 1)
            cell.moving:Hide()
            cell.upper = nil
        end
        cell.step = step
        return false
    end
    if cell.step ~= step or cell.upper == nil then
        cell.before, cell.after = letter(cell, step-1), letter(cell, step)
        face(cell.top, cell.after, true, cell.color, 1)
        face(cell.bottom, cell.before, false, cell.color, 1)
        cell.step, cell.upper = step, nil
    end
    local f = 1 - remaining / cell.swing
    local cosine = math.cos(math.pi * f * (0.27 + 0.73*f))
    local upper = cosine >= 0
    local moving = cell.moving
    if upper ~= cell.upper then
        cell.upper = upper
        moving:ClearAllPoints()
        moving:SetPoint(upper and "BOTTOM" or "TOP", cell.bottom, "TOP", 0, 0)
        face(moving, upper and cell.before or cell.after, upper, cell.color, 1)
        moving:Show()
    end
    local projection = math.abs(cosine)
    cell.movingHeight = math.max(0.05, cell.half * projection)
    moving:SetSize(cell.width, cell.movingHeight)
    local shade = 0.56 + 0.44 * projection
    local color = cell.color
    moving:SetVertexColor(color[1]*shade, color[2]*shade, color[3]*shade)
    return false
end

-- The station and the nameplate cabinets share the same mechanical cells.
-- Only cells that are still turning need a per-frame update.
function Display.AdvanceFields(label, now)
    for cell in pairs(label.active) do
        if draw(cell, now) then label.active[cell] = nil end
    end
    return next(label.active) ~= nil
end

local function advance(label, now)
    Display.AdvanceFields(label, now)
    if label.tickAt and now >= label.tickAt then
        if now - label.tickAt < 0.15 then ns.Audio.Play(label, "tick", label.tickSeconds) end
        label.tickAt, label.tickSeconds = nil, nil
    end
    if not next(label.active) and not label.tickAt then
        label.frame:SetScript("OnUpdate", nil)
        label.running = nil
    end
end

-- Schedule each drum independently. Its last few flaps slow down, and
-- the final drum latches at the last impact in the corresponding recording.
local function roll(cell, now, duration, position, lower)
    local shift = lower and duration == OPEN
    local delay = math.floor(position*3)*0.112 + (shift and 0.086 or 0)
    local finish = duration * (shift and (0.48+0.455*position) or (0.57+0.43*position))
    local count = math.max(5, math.floor((finish-delay-0.145)/0.115+0.5))
    local interval = (finish-delay-0.13)/count
    cell.count, cell.swing = count, math.min(0.097, interval*0.88)
    for i = 1, count do
        local brake = i == count and 0.13 or i == count-1 and 0.055 or i == count-2 and 0.015 or 0
        cell.drops[i] = now + delay + i*interval + brake
    end
end

local function updateRow(label, bank, text, color, now, duration, box)
    local row = label[bank]
    if row.text == text and row.color == color then return end
    local clock, lower = bank == "clock", bank == "status"
    local count = #text
    local layout = not row.text or #row.text ~= count
    if layout and label.projected then label.needsLayout = true end
    local x, y, w, h, gap = 10, 9, 224, 30, count > 12 and 0.7 or 1.4
    if lower then y, w, h, gap = 44, 138, 23, 1 end
    if clock then x, y, w, h, gap = 156, 44, 78, 23, 1 end
    if box then x, y, w, h, gap = box.x, box.y, box.w, box.h, box.gap end
    -- An empty optional field only needs to hide its previous cells.
    local width = count > 0 and (w-gap*(count-1)) / (clock and count-0.5 or count)
    local first = text:find("%S") or 1
    local last = #text:gsub(" +$", "")
    for i = 1, count do
        local cell = row[i]
        if not cell then
            cell = newCell(label.frame)
            cell.clock = clock
            row[i] = cell
        end
        local ch = text:sub(i,i)
        local size = clock and ch == ":" and width/2 or width
        if layout then place(cell, label.frame, x, y, size, h) end
        x = x + size + gap
        if cell.goal ~= ch or cell.color ~= color or (duration and (not clock or not row.text)) then
            local from = cell.goal or " "
            -- Never leave an expired boarding instruction or a stale number
            -- visible during a transition. Begin a new phrase from blank.
            if duration then from = " " end
            cell.from, cell.goal, cell.color = from, ch, color
            cell.step, cell.upper = 1, nil
            label.active[cell] = nil
            if duration == 0 or from == ch or (bank == "destination" and label.demoAt)
                or (clock and text == "--:--" and duration ~= OPEN) then
                settle(cell)
            else
                face(cell.top, from, true, color, 1)
                face(cell.bottom, from, false, color, 1)
                cell.moving:Hide()
                if not clock then
                    roll(cell, now, duration, (i-first)/math.max(1,last-first), lower)
                elseif duration == OPEN and ch ~= ":" and ch ~= "-" then
                    cell.count, cell.swing = 2, TICK
                    cell.drops[1], cell.drops[2] = now+0.18+(i-1)*0.028, now+0.455+(i-1)*0.054
                else
                    cell.count, cell.swing = 1, TICK
                    cell.drops[1] = now + (duration == OPEN and 0.56 or TICK)
                end
                label.active[cell] = true
            end
        end
    end
    for i = count+1, #row do
        label.active[row[i]] = nil
        hide(row[i])
    end
    row.text, row.color = text, color
end

-- Static fields are positioned once, then update only their changed flaps.
function Display.Field(label, name, box, text, color, now, duration)
    if not label[name] then label[name] = {} end
    updateRow(label, name, text, color, now, duration, box)
end

function Display.ResetFields(label)
    for cell in pairs(label.active) do
        settle(cell)
        label.active[cell] = nil
    end
end

local function words(state, captain)
    if state.phase == "flight" and not state.seconds then return "IN FLIGHT ", "--:--", gray end
    if state.phase == "landing" then return "ARRIVING  ", "00:00", gold end
    if not state.seconds then return "NO TIMING ", "--:--", gray end
    local secs = state.seconds
    local clock = string.format("%02d:%02d", math.floor(secs/60), secs%60)
    if state.unconfirmed then
        return state.phase == "boarding" and "LEAVES IN " or "ARRIVES IN", "~" .. clock, gray
    end
    if state.phase == "boarding" then return captain and "LEAVES IN " or "BOARD NOW ", clock, green end
    if state.phase == "departed" then return "DEPARTED  ", clock, red end
    return "ARRIVES IN", clock, gold
end

local function destinationText(name)
    local text = name:upper():gsub("’","'"):gsub("[\194-\244][\128-\191]+","?")
    local padding = math.max(0, 9-#text)
    local left = math.floor(padding/2)
    return string.rep(" ",left) .. text .. string.rep(" ",padding-left)
end

-- Only the boards inside the stations use lamps flanking a clock.
local platform = {
    status = { x = 56, y = 9, w = 132, h = 21, gap = 1 },
    clock = { x = 61, y = 33, w = 122, h = 34, gap = 1.5 },
}
local unlit = { 0.19, 0.21, 0.22 }
local amber, go = { 1, 0.76, 0.21 }, { 0.41, 1, 0.55 }

local function newArrow(frame, tip, direction)
    local arrow = {}
    local function pixel(x, y, layer, size)
        local part = frame:CreateTexture(nil, layer)
        part:SetPoint("CENTER", frame, "TOPLEFT", x, -y)
        part:SetSize(size, size)
        if part.SetSnapToPixelGrid then part:SetSnapToPixelGrid(false) end
        return part
    end
    -- Mirror the same matrix around the clock. The center row extends
    -- inward to form the shaft, with a pair of bulbs on each diagonal.
    for row = -4, 4 do
        for col = math.abs(row), row == 0 and 6 or math.min(4, math.abs(row)+1) do
            local x, y = tip + direction*col*5.5, 38 + row*5.5
            arrow[#arrow+1] = { halo = pixel(x, y, "ARTWORK", 9), bulb = pixel(x, y, "OVERLAY", 4.5) }
        end
    end
    return arrow
end

local function light(arrow, color)
    if arrow.color == color then return end
    arrow.color = color
    for _, lamp in ipairs(arrow) do
        if color then
            lamp.bulb:SetColorTexture(color[1], color[2], color[3], 1)
            lamp.bulb:Show()
            if color ~= unlit then
                lamp.halo:SetColorTexture(color[1], color[2], color[3], 0.20)
                lamp.halo:Show()
            else
                lamp.halo:Hide()
            end
        else
            lamp.bulb:Hide()
            lamp.halo:Hide()
        end
    end
end

-- Retain the brass rim, covering the ordinary destination and split slots.
local function tramPanel(label, layout)
    if not label.tramBack then
        local back = label.frame:CreateTexture(nil, "BORDER")
        back:SetPoint("TOPLEFT", label.frame, "TOPLEFT", 7, -6)
        back:SetSize(230, 64)
        back:SetColorTexture(0.035, 0.048, 0.055, 1)
        label.tramBack = back
    end
    label.tramLayout = layout
    label.tramBack:Show()
end

local function tramSignals(label, side, state)
    local signals = label.signals
    if not signals then
        signals = { left = newArrow(label.frame, 13, 1), right = newArrow(label.frame, 231, -1) }
        label.signals = signals
    end
    local color = state.seconds and (state.phase == "boarding" and go or state.phase == "waiting" and amber)
    light(signals.left, side == "left" and color or unlit)
    light(signals.right, side == "right" and color or unlit)
end

function Display.CreateBillboard(plate, projected)
    local frame = CreateFrame("Frame", nil, plate)
    frame:Hide()
    frame:EnableMouse(false)
    frame:SetSize(Display.WIDTH, Display.HEIGHT)
    if not projected then
        local cabinet = frame:CreateTexture(nil, "BACKGROUND")
        cabinet:SetAllPoints()
        cabinet:SetTexture(MEDIA .. "Cabinet.tga")
    end
    local label = { frame = frame, projected = projected, destination = {}, status = {}, clock = {}, active = {} }
    label.advance = function() advance(label, GetTime()) end
    return label
end

function Display.Clear(label)
    label.frame:SetScript("OnUpdate", nil)
    ns.Audio.Stop(label)
    label.demoAt, label.flightSeconds = nil, nil
    if label.tramLayout then
        light(label.signals.left, nil)
        light(label.signals.right, nil)
        label.tramBack:Hide()
        label.tramLayout = nil
    end
    label.running, label.tickAt, label.tickSeconds, label.rollUntil = nil, nil, nil, nil
    for _, row in ipairs({ label.destination, label.status, label.clock }) do
        row.text, row.color = nil, nil
        for _, cell in ipairs(row) do
            label.active[cell] = nil
            hide(cell)
        end
    end
end

function Display.Update(label, destination, state, returning, stop)
    local now = GetTime()
    -- Substitute the sample only at paint time. Live polling and sharing
    -- continue normally, and the demo marker is visible from the first frame.
    if label.demoAt then
        local elapsed = math.floor(now - label.demoAt)
        if elapsed >= 0 and elapsed < 13 then
            destination = "DEMO ONLY"
            state = ns.Timing.Evaluate(nil, now, "preview", math.max(0, 8-elapsed), 46-elapsed, true)
        else
            Display.Clear(label)
            returning = true
        end
    end
    local layout = stop and stop.tramInside and not label.demoAt and platform or nil
    if label.tramLayout ~= layout then
        if label.destination.text then Display.Clear(label) end
        if layout then tramPanel(label, layout) end
    end
    -- Replay the whole board once when the flight crosses 30 seconds.
    -- A late poll can skip :30, and several redraws can share one second.
    local remaining = state.phase == "flight" and state.seconds or nil
    if remaining and remaining <= FLIGHT_REMINDER
        and label.flightSeconds and label.flightSeconds > FLIGHT_REMINDER then
        Display.Clear(label)
    end
    label.flightSeconds = remaining
    -- Track changes can precede the next digit change. Update lamps first
    -- without restarting the opening roll when another train takes over.
    if layout then tramSignals(label, stop.tramSide, state) end
    local title = layout and "" or destinationText(state.tramTitle or destination)
    local status, clock, color = words(state, stop and stop.captain and not label.demoAt)
    -- A track change is a regular roll on the existing city board.
    local retitle = title ~= label.destination.text
    local opening = retitle and (not state.tramTitle or not label.destination.text)
    local changed = retitle or status ~= label.status.text or color ~= label.status.color
    if not changed and label.clock.text == clock then return end
    -- A zero-duration restore paints the current time in one frame. The
    -- next real digit or status change uses the normal animation and sound.
    local duration = opening and (returning and 0 or OPEN) or changed and CHANGE or nil
    if retitle then updateRow(label, "destination", title, ivory, now, duration) end
    if duration then
        updateRow(label, "status", status, color, now, duration, layout and layout.status)
        label.tickAt, label.tickSeconds, label.rollUntil = nil, nil, now+duration
        if duration > 0 then ns.Audio.Play(label, opening and "opening" or "change") end
    elseif now >= label.rollUntil then
        label.tickAt, label.tickSeconds = now + TICK - 0.022, state.seconds
    end
    updateRow(label, "clock", clock, color, now, duration, layout and layout.clock)
    if duration ~= 0 and not label.running then
        -- Plane.Draw advances the flaps immediately before mapping their corners.
        if not label.projected then label.frame:SetScript("OnUpdate", label.advance) end
        label.running = true
    end
end

-- A compact row around one screen anchor. Key by boarding stop so another
-- pier appearing or disappearing never restarts a neighboring countdown.
local dock, pool = {}, {}
local GAP, MARGIN = 6, 16
-- Match the two piers as seen from town at Menethil Harbor.
local screenOrder = {
    ["boat-menethil-theramore:a"] = 1,
    ["boat-menethil-southshore:a"] = 2,
}

local function releaseDock(key, label)
    label.frame:Hide()
    Display.Clear(label)
    label.frame:ClearAllPoints()
    label.key, label.x, label.y, label.scale = nil, nil, nil, nil
    dock[key], pool[#pool + 1] = nil, label
end

-- Only physical stops belong here. A saved sign on a distant NPC must
-- never cause a trip to appear on the player's screen.
function Display.RenderDock(nearby, settings, previousPlates)
    for key, label in pairs(dock) do
        if not nearby[key] then releaseDock(key, label) end
    end
    if not next(nearby) then return end
    local keys = {}
    for key in pairs(nearby) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local first, second = screenOrder[a] or 0, screenOrder[b] or 0
        if first ~= second then return first < second end
        local left, right = nearby[a].destination, nearby[b].destination
        if left == right then return a < b end
        return left < right
    end)
    local pitch = Display.WIDTH + GAP
    local width, height = UIParent:GetWidth() - 2 * MARGIN, UIParent:GetHeight()
    local rowWidth = #keys * pitch - GAP
    local scale = math.min(settings.screenScale / 100, width / rowWidth, height / Display.HEIGHT)
    if scale <= 0 then return end
    -- Clamp the whole row, keeping the preferred anchor for when it fits again.
    -- SetPoint uses scaled frame units, while the saved offsets use UIParent units.
    local limit = math.max(0, (width - rowWidth * scale) / 2)
    local center = math.max(-limit, math.min(limit, settings.screenX)) / scale
    local y = -math.min(settings.screenY, height - Display.HEIGHT * scale) / scale
    for i, key in ipairs(keys) do
        local stop, label = nearby[key], dock[key]
        local entering = not label
        if entering then
            label = table.remove(pool) or Display.CreateBillboard(UIParent)
            label.key, dock[key] = key, label
        end
        local x = center + (i - (#keys + 1) / 2) * pitch
        if label.x ~= x or label.y ~= y or label.scale ~= scale then
            label.frame:ClearAllPoints()
            label.frame:SetScale(scale)
            label.frame:SetPoint("TOP", UIParent, "TOP", x, y)
            label.x, label.y, label.scale = x, y, scale
        end
        -- Screen labels are pooled between flight and dock boards.
        if stop.silent and not label.silent then ns.Audio.Stop(label) end
        label.silent = stop.silent
        -- Enabling the screen copy of a visible board needn't replay it.
        Display.Update(label, stop.destination, stop.state, entering and previousPlates[key])
        label.frame:Show()
    end
end

function Display.ReplayDock(demo)
    if not next(dock) then return false end
    for _, label in pairs(dock) do
        Display.Clear(label)
        if demo then label.demoAt = GetTime() end
    end
    return true
end

-- Each sample is isolated from the live polling history, even at the pier.
local sample = 0
function Display.Test()
    local evaluate = ns.Timing.Evaluate
    local boarding = evaluate(nil, 0, "preview", 0, 38, true)
    local examples = {
        evaluate(nil, 0, "preview", 84, 122, true),
        boarding,
        evaluate(boarding, 1, "preview", 252, 290, true),
        evaluate(nil, 0, "preview", 68, 83, false),
        evaluate(nil, 0, "preview", 0, 38, true, 3, nil, 0, true),
    }
    sample = (sample + 1) % (#examples + 1)
    if sample == 0 then return "PREVIEW closed" end
    return "PREVIEW  ·  Grizzlowe  ·  Ratchet  ·  " .. examples[sample].text
end
