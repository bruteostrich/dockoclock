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
