local _, ns = ...
local Observer = {}
ns.Observer = Observer

-- Observe a departure from the deck. Only a stationary passenger can use
-- their own world position as a proxy for the vessel's movement.
local watch

function Observer.Reset()
    watch = nil
end

local function secret(v)
    return issecretvalue and issecretvalue(v)
end

local function number(v)
    return not secret(v) and type(v) == "number" and math.abs(v) < math.huge
end

local function blocked(fn, ...)
    if not fn then return false end
    local ok, value = pcall(fn, ...)
    return not ok or secret(value) or value
end

local function passenger()
    if blocked(InCombatLockdown) or blocked(UnitAffectingCombat, "player")
        or blocked(UnitOnTaxi, "player") or blocked(IsSwimming) or blocked(IsFalling)
        or blocked(IsFlying) or not GetUnitSpeed then return false end
    local ok, speed = pcall(GetUnitSpeed, "player")
    return ok and number(speed) and speed == 0
end

-- Trams run along two straight rails at about 42 yd/s. A passenger's
-- position on the car shifts both endpoints by the same amount. Measure
-- the transition out of rest, not the crossing of a fixed platform point.
local ride
function Observer.ResetTram()
    ride = nil
end

local function stationAt(y)
    if math.abs(y - 9) <= 80 then return "if" end
    if math.abs(y - 2492) <= 80 then return "sw" end
end

local function waitForTram(track, now, server, x, y)
    local station = stationAt(y)
    if not station then return Observer.ResetTram() end
    ride = { track = track, station = station, x = x, y = y, since = now, still = now,
        last = now, server = server, offset = server - now, distance = 0 }
end

function Observer.TramSample(now, server, x, y, map)
    if not number(map) or map ~= 369 or not number(x) or not number(y)
        or not number(now) or not number(server) or not passenger() then
        return Observer.ResetTram()
    end
    local track = math.abs(x - 4.5) <= 12 and "north" or math.abs(x + 45.4) <= 12 and "south"
    if not track then return Observer.ResetTram() end
    local w = ride
    if not w or w.track ~= track or math.abs(x - w.x) > 2 or now < w.last
        or now - w.last > 1.5 or math.abs(server - now - w.offset) > 1.5 then
        return waitForTram(track, now, server, x, y)
    end
    local dt = now - w.last
    if dt < 0.05 then return end
    -- Bracket a server second boundary to align the fractional motion
    -- times with the whole-second clock used by the countdowns.
    if server == w.server + 1 and dt <= 0.4 then
        w.offset = server - (now + w.last) / 2
    end
    w.last, w.server = now, server
    local distance = (y - w.y) * (w.station == "if" and 1 or -1)
    if math.abs(distance) <= 0.2 and w.distance == 0 then
        w.still = now
        return
    end
    local step = distance - w.distance
    if w.still - w.since < 1 or step < -0.2 or step > 60 * dt + 12 then
        return waitForTram(track, now, server, x, y)
    end
    if not w.left then w.left = (now + w.still) / 2 end
    local elapsed = now - w.left
    if (not w.departed and elapsed > 5) or elapsed > 63 then return Observer.ResetTram() end
    if step > 0.2 then
        w.distance, w.moving = distance, now
        -- The last sample usually covers only part of a tick in motion.
        -- Interpolate that short step at the normal tunnel speed.
        w.arrived = now - math.max(0, dt - step / 42)
        if not w.departed and distance >= 100 and elapsed >= 2 then
            local speed = distance / elapsed
            if speed < 30 or speed > 55 then return Observer.ResetTram() end
            w.departed = true
            return track, w.station, "departure", w.left + w.offset
        end
    elseif w.departed and now - w.moving >= 0.6 then
        local station = stationAt(y)
        -- Do not confuse a position stall in the tunnel with an arrival.
        if station and station ~= w.station and math.abs(distance - 2483) <= 8
            and math.abs(w.moving - w.left - 59) <= 3 then
            waitForTram(track, now, server, x, y)
            return track, station, "arrival", w.arrived + w.offset
        end
        Observer.ResetTram()
    end
end

-- Use distance to the moored vessel, not the pier or the NPC. They can
-- differ by more than 80 yards. Keep both candidates at a shared tower.
local function begin(now, server, x, y, map)
    local candidates
    for id, path in pairs(ns.Paths) do
        for _, stop in ipairs(path.stops) do
            if stop.map == map and (x - stop.dockX)^2 + (y - stop.dockY)^2 <= 35^2 then
                candidates = candidates or {}
                candidates[#candidates + 1] = { id = id, stop = stop }
            end
        end
    end
    if candidates then
        watch = { candidates = candidates, x = x, y = y, map = map,
            since = now, still = now, last = now, offset = server - now,
            distance = 0, lastX = x, lastY = y, estimates = {} }
    end
end

local function identify(candidates, dx, dy, distance)
    local match
    for _, candidate in ipairs(candidates) do
        local stop = candidate.stop
        local length = math.sqrt(stop.dx^2 + stop.dy^2)
        -- Allow some curvature and passenger offset. Fail closed when the
        -- outbound heading fits more than one route.
        if length > 0 and dx * stop.dx + dy * stop.dy >= 0.8 * distance * length then
            if match then return nil end
            match = candidate
        end
    end
    return match
end

function Observer.Sample(now, server, x, y, map)
    if not number(now) or not number(server) or not number(x) or not number(y)
        or not number(map) or not passenger() then
        return Observer.Reset()
    end
    local w = watch
    if not w or w.map ~= map or now < w.last or now - w.last > 1.8
        or math.abs(server - now - w.offset) > 1.5 then
        Observer.Reset()
        return begin(now, server, x, y, map)
    end
    local dt = now - w.last
    if dt < 0.5 then return nil, nil, w.distance > 4 end -- e.g. a zone event
    local step = math.sqrt((x - w.lastX)^2 + (y - w.lastY)^2)
    w.last, w.lastX, w.lastY = now, x, y
    local dx, dy = x - w.x, y - w.y
    local distance = math.sqrt(dx * dx + dy * dy)
    if w.riding then
        if now > w.riding or distance <= w.distance or step > 45 * dt then
            return Observer.Reset()
        end
        w.distance = distance
        return nil, nil, true
    end
    if distance <= 0.2 and w.distance == 0 then
        w.still = now
        return
    end

    local elapsed = now - w.still
    if w.still - w.since < 1.5 or elapsed > 14 or distance <= w.distance
        or step > 18 * dt then
        return Observer.Reset()
    end
    w.distance = distance

    -- The first outbound waypoints are consistent with acceleration of
    -- about 1 yard/s² from rest. Compare multiple inferred departure times
    -- with the observed end of the stationary interval. A jump, a constant
    -- speed pass or a delayed start must not seed a shared clock.
    local departed = now - math.sqrt(2 * distance)
    if math.abs(departed - w.still) > 2 then return Observer.Reset() end
    if distance < 18 then return nil, nil, distance > 4 end
    local samples = w.estimates
    samples[#samples + 1] = departed
    if distance < 55 then return nil, nil, true end
    Observer.Reset()
    if #samples < 4 then return end
    table.sort(samples)
    if samples[#samples] - samples[1] > 1.5 then return end
    local anchor = samples[math.ceil(#samples / 2)]
    local match = identify(w.candidates, dx, dy, distance)
    if not match then return end
    -- Departure is the phase in this particular route, including for a
    -- boarding interval spanning the period boundary at Feathermoon.
    local stamp = math.floor((server - (now - anchor)) * 1000.0 + 0.5)
    w.riding = now + 25
    watch = w
    return match.id, stamp - match.stop.departure, true
end
