local ns = ...
local observer = assert(ns.Observer)
local base = 1797350400.0
local hidden = {}
local flags = {}
issecretvalue = function(v) return v == hidden end
GetUnitSpeed = function() return flags.speed or 0 end
IsSwimming = function() return flags.swimming end
IsFalling = function() return flags.falling end
IsFlying = function() return flags.flying end
InCombatLockdown = function() return flags.combat end
UnitOnTaxi = function() return flags.taxi end

-- Model a rider offset from the vessel's center, at rest on the deck for
-- four seconds, then moving with the departing vessel. Times are relative
-- to actual departure, including a fractional polling phase and jitter.
local function trip(stop, change, expectedID)
    observer.Reset()
    local samples = 0
    local norm = math.sqrt(stop.dx^2 + stop.dy^2)
    for i = -4, 19 do
        local t = i + 0.42 + (i % 3 - 1) * 0.12
        local distance = math.max(t, 0)^2 / 2
        local x = stop.dockX + 8 + distance * stop.dx / norm
        local y = stop.dockY - 6 + distance * stop.dy / norm
        local p = { x = x, y = y, map = stop.map, server = base + t, clock = 60 + t }
        flags = {}
        if change then change(i, p, distance) end
        local id, epoch, riding = observer.Sample(p.clock, p.server, p.x, p.y, p.map)
        if expectedID and i >= 5 then
            assert(riding, "lost ride " .. expectedID)
            local duplicate, _, stillRiding = observer.Sample(p.clock, p.server, p.x, p.y, p.map)
            assert(not duplicate and stillRiding)
        end
        if id then
            assert(id == expectedID, "unexpected observation " .. id)
            assert(i >= 9 and i <= 13)
            -- Also catches accidental 32-bit integer overflow on Fengari.
            assert(math.abs(epoch + stop.departure - base * 1000.0) < 300)
            samples = samples + 1
        end
    end
    assert(samples == (expectedID and 1 or 0), "wrong observation count for " .. stop.name)
end

local count = 0
for id, path in pairs(ns.Paths) do
    for _, stop in ipairs(path.stops) do
        trip(stop, nil, id)
        count = count + 1
    end
end
assert(count == 25)

-- The Horde Skycutter uses different decks and bearings from the Alliance
-- service. Check measured vessel coordinates separately from the pier pins.
local horde = ns.Paths["path-11457"].stops
assert(horde[1].map == 1 and horde[1].dockX == -802 and horde[1].dockY == 366.5)
assert(horde[2].map == 2991 and horde[2].dockX == 1952.5 and horde[2].dockY == 1019.1)
for _, stop in ipairs(horde) do
    trip(stop, function(_, p)
        p.x, p.y = 2 * (stop.dockX + 8) - p.x, 2 * (stop.dockY - 6) - p.y
    end) -- travelling the wrong way cannot calibrate this service
end

local ratchet = ns.Paths["path-241"].stops[1]
for _, flag in ipairs({ "swimming", "falling", "flying", "combat", "taxi" }) do
    trip(ratchet, function(i) flags[flag] = i == 5 end)
end
trip(ratchet, function(i) if i == 4 then flags.speed = 7 end end)
trip(ratchet, function(i) if i == 4 then flags.speed = hidden end end)
trip(ratchet, function(i, p) if i == 6 then p.x = hidden end end)
trip(ratchet, function(i, p) if i == 3 then p.map = 0 end end)
trip(ratchet, function(i, p) if i == 4 then p.y = nil end end)
trip(ratchet, function(i, p) if i >= 4 then p.x = p.x + 100 end end)
trip(ratchet, function(i, p)
    if i == 7 then p.x = 2 * (ratchet.dockX + 8) - p.x end
end) -- teleport at the same radius
trip(ratchet, function(i, p) if i >= 4 then p.clock = p.clock + 3 end end)
trip(ratchet, function(i, p) if i >= 5 then p.server = p.server + 10 end end)
trip(ratchet, function(i) if i == 5 then observer.Reset() end end)
trip(ratchet, function(i, p) if i <= 1 then p.x = nil end end) -- already moving
trip(ratchet, function(_, p) p.x, p.y = ratchet.dockX, ratchet.dockY end) -- moored
trip(ratchet, function(_, p) p.y = p.y + 400 end) -- far from any pier
trip(ratchet, function(_, p) p.x = 2 * ratchet.dockX - p.x end) -- wrong bearing
trip(ratchet, function(i, p)
    p.x, p.y = ratchet.dockX + math.max(0, i) * 5, ratchet.dockY - math.max(0, i) * 3
end) -- constant speed

-- Both Grom'gol decks fit the radius here. A heading between their outbound
-- legs must not mark either route as timed.
local first = ns.Paths["path-285"].stops[1]
local second = ns.Paths["path-301"].stops[1]
local function midpoint(_, p, distance)
    p.x = (first.dockX + second.dockX) / 2 - 0.3 * distance
    p.y = (first.dockY + second.dockY) / 2 - 0.954 * distance
end
trip(first, midpoint)
trip(first, function(i, p, distance)
    midpoint(i, p, 0)
    p.x, p.y = p.x - 0.75 * distance, p.y - 0.66 * distance
end, "path-285")
