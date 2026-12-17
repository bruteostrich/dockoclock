local ns = ...
local routes, plates = ns.Routes, ns.Plates
local secret = {}
function issecretvalue(v) return v == secret end

local dock = assert(routes.AttendantPosition(9559))
assert(dock.map == 0 and dock.x == -14289.18 and dock.y == 556.60)
for _, id in ipairs({ 9558, 260359, 276318, 276316, 12656, 10118, 12657, 12658, 12716, 256306, 275269, 275270, 262502 }) do
    local p = assert(routes.AttendantPosition(id))
    assert(p.map and p.x and p.y)
end
for _, id in ipairs({ 260405, 9564, 9566, 12136, 3149, 3150, 12137, 999, secret }) do
    assert(not routes.AttendantPosition(id), "pier or unknown location used as a spawn")
end

local units, guids = {}, {}
local a, b = "nameplate1", "nameplate2"
local first, second = "Creature-0-1-2-3-9559-AAA", "Creature-0-1-2-3-9559-BBB"
function UnitGUID(unit)
    assert(unit ~= "target")
    return guids[unit]
end
C_NamePlate = {
    GetNamePlates = function() return units end,
    GetNamePlateForUnit = function(unit) return units[unit] end,
}
for _, token in ipairs({ a, b, "nameplate3" }) do
    units[token] = { unitToken = token, IsVisible = function() return true end }
end
guids[a], guids[b], guids.nameplate3 = first, second, "Player-1-ABC"
plates.Reconcile()
local both = plates.CameraUnits()
assert(both[first].unit == a and both[first].id == 9559 and both[second].unit == b)
assert(not both[guids.nameplate3] and plates.Stationary(a))

guids[b] = first
assert(not next(plates.CameraUnits()), "ambiguous handoff")
guids[b] = second
local function onlySecond()
    local selected = plates.CameraUnits()
    assert(not selected[first] and selected[second].unit == b)
end
local speed = 0
function GetUnitSpeed(unit)
    if unit == b then return 0 end
    if speed == "blocked" then error("restricted") end
    return speed
end
for _, value in ipairs({ 2, secret, "blocked" }) do
    speed = value
    assert(not plates.Stationary(a))
    onlySecond()
end
speed = 0
assert(plates.Stationary(a))
units[a].unitToken = b
onlySecond()
units[a].unitToken = a
units[a].IsVisible = function() error("blocked plate") end
onlySecond()
units[a].IsVisible = function() return true end
units[a].GetEffectiveAlpha = function() return 0 end
onlySecond()
units[a].GetEffectiveAlpha = nil
guids[a] = secret
onlySecond()
guids[a] = first
assert(plates.CameraUnits()[first])
plates.Removed(a)
onlySecond()
