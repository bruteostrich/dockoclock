local ns = ...
local audio, keys = ns.Audio, ns.Routes.ByCreature
local label = { unit = "nameplate17", key = keys[260405] }
local x, y, map, now, count, last = -6939.9, -4883.1, 1, 0, 0
function GetTime() return now end
function issecretvalue(value) return value == -99 end
function UnitPosition(unit)
    assert(unit == "player")
    count = count + 1
    return x, y, 0, map
end
function PlaySoundFile(path, channel)
    assert(channel == "SFX")
    last = path
    return true, 100
end
function SetCVar() error("changed a game volume") end
C_CVar = { SetCVar = SetCVar }

-- Sample only sounds which can actually play, including the first open
-- and the exact 10 and 28 yard boundaries. All nine files must be reachable.
local function play(kind, expected)
    now = now + 4
    local before = count
    assert(audio.Play(label, kind))
    assert(last == "Interface\\AddOns\\DockOClock\\Media\\" .. expected .. ".ogg", last)
    assert(count == before + 1)
    assert(not audio.Play(label, kind) and count == before + 1)
end
for _, pair in ipairs({{"opening","Opening"}, {"change","Change"}, {"tick","Tick"}}) do
    for _, row in ipairs({{0,""}, {10,""}, {10.1,"Mid"}, {28,"Mid"}, {28.1,"Far"}}) do
        x = -6939.9 + row[1]
        play(pair[1], pair[2] .. row[2])
    end
end
-- The volume setting and distance combine on the same gain scale.
-- Check every possible slider/distance combination for each sound.
local levels = { [0]="", "03", "Mid", "09", "Far", "15", "18", "21",
    "24", "27", "30", "33", "36", "39" }
for volume = 100, 10, -10 do
    assert(audio.SetVolume(volume) == volume)
    for _, band in ipairs({{5,0}, {15,2}, {32,4}}) do
        x = -6939.9 + band[1]
        local suffix = levels[(100-volume)/10 + band[2]]
        play("opening", "Opening" .. suffix)
        play("change", "Change" .. suffix)
        play("tick", "Tick" .. suffix)
    end
end
local before = count
audio.SetVolume(0)
now = now + 4
assert(not audio.Play(label, "tick") and not audio.Play(label, "opening") and count == before)
audio.SetVolume(100)
audio.SetMode("board")
now = now + 4
assert(not audio.Play(label, "tick"))
audio.SetMode("off")
assert(not audio.Play(label, "opening") and count == before)
audio.SetMode("all")

-- Check both axes and separate attendants at the same tower, including
-- NPCs whose locations differ from the route's pier coordinates.
for _, place in ipairs({
    {9559,0,-14289.18,556.60}, {9558,1,-996.09,-3815.80}, {260359,0,-8213.64,-5759.06},
    {276318,0,-8625.16,1271.52},
    {276316,0,-1062.19,-555.41},
    {12657,0,-3720.63,-596.35}, {12658,0,-3906.40,-609.17}, {12716,1,-4003.48,-4717.20},
    {3700,1,-4316.84,3292.65}, {14637,1,-4378.46,2327.37},
    {256306,0,529.1,419.1}, {275269,2991,1869.4,576.7},
    {262502,1,-785.3,369.3}, {275270,2991,1974.3,1001.6},
    {12656,1,6494.53,801.78}, {10118,1,8694.07,950.01},
    {260405,1,-6939.9,-4883.15}, {9564,1,1331.05,-4649.61}, {9566,0,2064.04,288.64},
    {12136,1,1353.96,-4642.73}, {3149,0,-12441.17,215.21},
    {3150,0,2054.70,241.65}, {12137,0,-12417.77,208.19},
}) do
    local key = assert(keys[place[1]])
    map, x, y = place[2], place[3], place[4]
    local anchor = assert(ns.Routes.BillboardPosition(place[1]))
    assert(anchor.map == map and math.abs(anchor.x-x) < .1 and math.abs(anchor.y-y) < .1)
    local band, yards = audio.Level(key)
    assert(band == "near" and yards < 0.1)
    if place[1] == 9564 then assert(audio.Level(keys[12136]) == "mid") end
    x, y = x+8, y+8
    assert(audio.Level(key) == "mid")
    y = y+24
    assert(audio.Level(key) == "far")
end

-- All three Auberdine boards follow the same attendant for sound levels.
map, x, y = 1, 6494.53, 801.78
for _, stopKey in ipairs(ns.Routes.BoardKeys(12656)) do
    assert(audio.Level(stopKey) == "near")
end

-- Restricted coordinates, map changes, interaction checks and combat.
local key, unit = label.key, label.unit
map = 0
assert(audio.Level(key, unit) == nil)
map, x = 1, -99
assert(audio.Level(key, unit) == nil)
x, y = 0/0, 0
assert(audio.Level(key, unit) == nil)
function UnitPosition() error("blocked") end
local combat, requests, close, within = false, 0
function InCombatLockdown() return combat end
function CheckInteractDistance(token, index)
    requests = requests + 1
    assert(token == unit and (index == 2 or index == 4))
    if index == 2 then return close end
    return within
end
close = 1
assert(audio.Level(key, unit) == "near" and requests == 1)
close, within = false, true
assert(audio.Level(key, unit) == "mid")
within = false
assert(audio.Level(key, unit) == "far")
within = -99
assert(audio.Level(key, unit) == nil)
combat, requests = true, 0
assert(audio.Level(key, unit) == nil and requests == 0)
combat = false
function CheckInteractDistance() error("blocked") end
assert(audio.Level(key, unit) == nil)
now = now + 4
assert(audio.Play(label,"tick") and last:find("Tick.ogg", 1, true))
