-- Load the installed Forever provider without Questie. Fengari cannot read
-- TOC metadata or decode CBOR, so supply the decoded fields used by this
-- test. The schema, accessors, corrections and zone maps come from QuestieDB.
local ns, _, root = ...
local rows = {
    [14183] = {1537, 19.61, 51.77}, [5112] = {1537, 18.64, 51.76},
    [5111] = {1537, 18.15, 51.45}, [9559] = {33, 26.08, 73.35},
    [4631] = {33, 26.35, 73.56}, [2594] = {33, 26.66, 73.64},
    [14842] = {1537, 29.65, 75.25}, [4624] = {33, 27.96, 76.87},
    [6086] = {148, 33.08, 40.22},
}
local ids = {}
local fields = { ["X-Npc-IDS"] = ids }
for id, row in pairs(rows) do
    ids[#ids + 1] = id
    local key = "X-Npc-" .. id
    fields[key .. "-S"] = { p = id == 14842 and 192 or 64 }
    fields[key .. "-7"] = { [row[1]] = {{row[2], row[3]}} }
end
-- Two points suffice to exercise the patrol and multiple-spawn cases.
fields["X-Npc-14842-8"] = { [1537] = {{{31.64, 78.36}, {31.242, 77.738}}} }
fields["X-Npc-4624-7"][33][2] = {26.13, 73.09}
-- The five pier and junction spawns from QuestieDB Forever 1.1.15.
fields["X-Npc-6086-7"][148] = {
    {33.08,40.22}, {33.24,40.30}, {32.53,43.60}, {32.39,43.54}, {32.25,41.75},
}

local function pass(value) return value end
C_EncodingUtil = {
    DecodeBase64 = pass, DecompressString = pass,
    DeserializeCBOR = function(key) return fields[key] or {} end,
}
function GetAddOnMetadata(name, key)
    assert(name == "QuestieDB")
    if key == "X-Flavor" then return "Forever" end
    if fields[key] or key:match("%-IDS$") then return key end
end
function UnitFactionGroup() return "Alliance" end
function UnitClassBase() return "WARRIOR" end

local provider = {}
local function load(file)
    return assert(loadfile(root .. "/" .. file))("QuestieDB", provider)
end
local config = load("src/config.lua")
for _, file in ipairs(config.bakedFileList(config.flavorByName.Forever)) do
    if file ~= "src/config.lua" then load(file) end
end
assert(GetLibQuestieDB(6, "DockOClock"))

-- Keep all samples in range in a small synthetic world. Verify the map and
-- percentages handed to the client before testing camera geometry elsewhere.
function CreateVector2D(u, v) return {x = u, y = v} end
C_Map = {}
local maps = {}
function C_Map.GetWorldPosFromMapPos(ui, pos)
    maps[100 * pos.y] = ui
    return 0, {GetXY = function() return 100 * pos.y, 100 * pos.x end}
end

-- Binding accepts repeated NPCs even though they are ambiguous landmarks.
-- Both spawns are nearby, and the closer one is second in QuestieDB.
local nearest = ns.WorldLandmarks.NearestSpawn
local player = {map=0, x=74, y=26}
local getLib = GetLibQuestieDB
GetLibQuestieDB = nil
assert(nearest(4624, player) == nil)
GetLibQuestieDB = getLib
local spawn = assert(nearest(4624, player))
assert(spawn.map == 0 and spawn.source == "questie" and maps[spawn.x] == 1434)
assert(math.abs(spawn.x - 73.09) < .001 and math.abs(spawn.y - 26.13) < .001)
local other = assert(nearest(4624, {map=0, x=77, y=28}))
assert(math.abs(other.x - 76.87) < .001 and math.abs(other.y - 27.96) < .001)
assert(nearest(999999, player) == nil)
assert(nearest(4624, {map=0, x=spawn.x-6, y=spawn.y-8}))
assert(nearest(4624, {map=0, x=spawn.x-6, y=spawn.y-8.01}) == nil)
assert(nearest(4624, {map=1, x=74, y=26}) == nil)
assert(nearest(4624, {map=0, y=26}) == nil)
assert(nearest(4624, nil) == nil)
local convert = C_Map.GetWorldPosFromMapPos
C_Map.GetWorldPosFromMapPos = function() return nil end
assert(nearest(4624, player) == nil)
C_Map.GetWorldPosFromMapPos = function()
    return 0, {GetXY = function() return 0/0, 26 end}
end
assert(nearest(4624, player) == nil)
C_Map.GetWorldPosFromMapPos = convert

-- Exercise both placement paths with the actual Darkshore map and
-- spawn pairs. The west ship is absent from this version of QuestieDB.
do
    local function darkshore(u, v)
        return 8333.3333 - 4366.6667*v, 2941.6667 - 6550*u
    end
    function C_Map.GetWorldPosFromMapPos(ui, pos)
        assert(ui == 1439)
        return 1, {GetXY = function() return darkshore(pos.x, pos.y) end}
    end
    local previous, x, y = UnitPosition
    function UnitPosition(unit) if unit == "player" then return x, y, 0, 1 end end
    local db, routes = {}, ns.Routes.Auberdine
    ns.Signs.Init(db)
    local function place(pier, u, v, bind)
        local gx, gy = darkshore(u/100, v/100)
        x, y = gx+1, gy-1
        ns.Signs.Place(routes[pier], false, {id=6086, guid="guard-"..pier}, bind and pier)
        local point = assert(ns.Signs.SentinelPost(pier, {[routes[pier]]=true}))
        assert(point.source == "questie" and math.abs(point.x-gx) < .01 and math.abs(point.y-gy) < .01)
    end
    place("north", 33.24, 40.30, true)
    place("south", 32.39, 43.54, false)
    x, y = 6535, 916.40002441406
    ns.Signs.Place(routes.west, false, {id=6086, guid="guard-west"}, "west")
    ns.Signs.Init(db)
    local west = ns.Signs.SentinelPost("west", {[routes.west]=true})
    assert(#db.signs == 3 and west.source == "player" and west.x == x and west.y == y)
    UnitPosition, C_Map.GetWorldPosFromMapPos = previous, convert
end

local view = {left=0, bottom=0, w=800, h=600, focal=500}
local function check(first, second)
    local seen, units = {}, {}
    for _, id in ipairs({first, second, 14842, 4624}) do
        units["guid" .. id] = {id=id, unit="nameplate" .. id}
    end
    ns.WorldLandmarks.Reset()
    ns.WorldLandmarks.Refresh({map=0, x=60, y=20}, view, units, function(point)
        local row = rows[point.id]
        assert(maps[point.x] == (row[1] == 1537 and 1455 or 1434))
        assert(math.abs(point.x - row[3]) < 0.001 and math.abs(point.y - row[2]) < 0.001)
        seen[point.id] = true
        return 400, 300
    end)
    assert(seen[first] and seen[second] and not seen[14842] and not seen[4624])
    assert(ns.WorldLandmarks.Status() == "QuestieDB 2/3 usable plates")
end
check(14183, 5112)
check(5111, 9559)
check(4631, 2594)

-- Ironforge, using the city map bounds and simulated 2560x1440 plate
-- centers at 125 degrees yaw and 18 degrees downward pitch.
function C_Map.GetWorldPosFromMapPos(ui, pos)
    assert(ui == 1455)
    return 0, { GetXY = function()
        return -4569.2412109375 - 527.6044921875 * pos.y, -713.5913696289062 - 790.6251220703125 * pos.x
    end }
end
local screen = { [14183]={1118,997}, [5112]={1331,1031}, [5111]={1469,1041} }
local units = {}
for id in pairs(screen) do units["guid"..id] = {id=id, unit="nameplate"..id} end
local function observe(point) return screen[point.id][1], screen[point.id][2] end
local camera = {x=-4830.5, y=-880, zoom=14, pivot=1.65, left=0, bottom=0, w=2560, h=1440,
    focal=math.sqrt(1280^2 + 720^2)}
ns.WorldLandmarks.Reset()
ns.WorldLandmarks.Refresh({map=0, x=-4830.8, y=-876.1}, camera, units, observe)
local yaw, pitch = ns.WorldLandmarks.Track(camera, observe)
assert(yaw and math.abs(math.deg(yaw)-125) < .1)
assert(pitch and math.abs(math.deg(pitch)-18) < .5)
