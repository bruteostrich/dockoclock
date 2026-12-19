local ns = ...
local signs = ns.Signs
local west, south = ns.Routes.Auberdine.west, ns.Routes.Auberdine.south
local a = { id = 6086, guid = "Creature-0-1-2-3-6086-aa" }
local b = { id = 6086, guid = "Creature-0-1-2-3-6086-bb" }
local token = "nameplate1"
local db = { signs = {
    { id = 8, npc = a.id, stop = west, guid = a.guid },
    { npc = a.id, stop = west, guid = "" },
    { npc = a.id, stop = south, all = "true" },
    { npc = a.id, stop = south, all = false },
} }
assert(signs.Init(db) == 3 and #db.signs == 1)
assert(signs.Init(db) == 0)
local keys = signs.Keys(a.id, a.guid, nil, token)
assert(#keys == 1 and not keys[1]:find("@", 1, true))
assert(signs.Keys(a.id, a.guid, nil, token) == keys)
assert(signs.Keys(a.id, a.guid, nil, "nameplate2")[1] == keys[1])
for _, guid in ipairs({b.guid, false}) do
    assert(not signs.Keys(a.id, guid or nil, nil, token))
    assert(#signs.ForUnit(a.id, guid or nil) == 0)
end
assert(not signs.Keys(9559, a.guid, nil, token))
assert(signs.Keys(a.id, a.guid, nil, token)[1] == keys[1])

-- An all-spawns sign placed while a GUID is readable also covers a
-- different spawn. Each nameplate gets its own attachment and timer.
signs.Place(south, true, a)
assert(db.signs[2].all == true and not db.signs[2].guid and db.signs[2].id > 8)
local base = { "built-in" }
local first = signs.Keys(a.id, a.guid, base, token)
local second = signs.Keys(b.id, b.guid, base, "nameplate2")
assert(#first == 3 and #second == 2 and #base == 1 and first[1] == base[1])
assert(first[3]:match("@nameplate1$") and second[2]:match("@nameplate2$"))
assert(signs.StopOf(first[3]) == south and signs.StopOf(second[2]) == south)
assert(#signs.ForUnit(a.id, a.guid) == 2 and #signs.ForUnit(b.id, b.guid) == 1)
assert(#signs.ForUnit(a.id, nil) == 1 and #signs.Keys(a.id, nil, nil, token) == 1)
signs.Remove(2)
assert(not signs.StopOf(first[3]) and signs.Keys(b.id, b.guid, base, token) == base)

-- Validate an attempted move before touching the old pier binding.
signs.Place(west, false, b, "west")
local bound, revision = db.signs[2], signs.Version()
assert(bound.pier == "west" and not db.signs[1].pier)
signs.Place(west, false, { id = 6086 }, "west")
assert(db.signs[2] == bound and signs.Version() == revision)
assert(signs.Init(db) == 0 and db.signs[2].pier == "west" and not db.signs[1].pier)
signs.Clear()
assert(signs.Keys(a.id, a.guid, base, token) == base)

-- The nearest-scope board wins even if the wider sign came first.
-- Removing either sign by number must leave the other record working.
for _, broadFirst in ipairs({ true, false }) do
    signs.Place(west, broadFirst, a)
    signs.Place(west, not broadFirst, a)
    local mine, broad = broadFirst and 2 or 1, broadFirst and 1 or 2
    local key = "sign" .. db.signs[mine].id .. "|" .. west
    local twin = "sign" .. db.signs[broad].id .. "|" .. west .. "@nameplate2"
    assert(#db.signs == 2 and signs.Init(db) == 0)
    local stack = signs.Keys(a.id, a.guid, nil, token)
    assert(#stack == 1 and stack[1] == key)
    assert(signs.Keys(b.id, b.guid, nil, "nameplate2")[1] == twin)
    assert(#signs.ForUnit(a.id, a.guid) == 2 and #signs.ForUnit(b.id, b.guid) == 1)
    local builtIn = { west }
    assert(signs.Keys(a.id, a.guid, builtIn, token) == builtIn)
    signs.SetStop(mine, south)
    assert(#signs.Keys(a.id, a.guid, nil, token) == 2)
    signs.SetStop(mine, west)
    assert(#signs.Keys(a.id, a.guid, nil, token) == 1)
    signs.Remove(1)
    stack = signs.Keys(a.id, a.guid, nil, token)
    assert(#stack == 1 and #signs.ForUnit(a.id, a.guid) == 1)
    if broadFirst then
        assert(stack[1] == key and not signs.Keys(b.id, b.guid, nil, "nameplate2"))
    else
        assert(stack[1]:match("@nameplate1$") and signs.Keys(b.id, b.guid, nil, "nameplate2")[1] == twin)
    end
    signs.Clear()
end

-- Rebinding onto an existing custom sign still moves the old binding.
signs.Place(west, false, a)
signs.Place(west, false, b, "west")
signs.Place(west, false, a, "west")
assert(#db.signs == 2 and db.signs[2].guid == a.guid and db.signs[2].pier == "west")
assert(#signs.Keys(a.id, a.guid, nil, token) == 1 and not signs.Keys(b.id, b.guid, nil, "nameplate2"))
signs.Remove(2)
assert(not db.signs[1].pier and #signs.Keys(a.id, a.guid, nil, token) == 1)
signs.Clear()

-- Editing a pier's departure in Settings turns it into an independent
-- sign, so future bind/unbind operations cannot remove the edited sign.
signs.Place(west, false, a, "west")
signs.SetStop(1, west)
assert(db.signs[1].pier == "west")
signs.Step(1, 1)
local edited = db.signs[1]
assert(edited.stop ~= west and not edited.pier)
signs.Place(west, false, b, "west")
assert(#db.signs == 2 and db.signs[1] == edited)
signs.SetStop(2, south)
assert(not db.signs[2].pier)
signs.Place(south, false, a, "south")
edited.pier = "west" -- An old save retained the pier after an edit.
assert(signs.Init(db) == 0 and #db.signs == 3)
assert(not db.signs[1].pier and not db.signs[2].pier and db.signs[3].pier == "south")

-- A mapped attendant can still get remote timing from the sign. Keep
-- the original stack and do not add duplicate copies of the same stop.
signs.Clear()
local attendant = { id = 12656, guid = "Creature-0-1-2-3-12656-cc" }
local overview = ns.Routes.BoardKeys(attendant.id)
signs.Place(west, true, attendant)
signs.Place(west, false, attendant, "west")
assert(signs.Keys(attendant.id, attendant.guid, overview, token) == overview and #overview == 3)
assert(#signs.StopKeys() == 1 and signs.Remote({}, {}, 1, 1)[west].destination == "Stormwind Harbor")
local personal = signs.Keys(attendant.id, attendant.guid, nil, token)
assert(#personal == 1 and not personal[1]:find("@", 1, true))
signs.Remove(2)
assert(signs.Keys(attendant.id, attendant.guid, overview, token) == overview)
assert(signs.Remote({}, {}, 1, 1)[west])

-- A custom sign keeps its own location through editing and reloading.
-- A failed optional lookup can still use the player's map (including 0).
signs.Clear()
local custom = {id=68, guid="Creature-0-1-2-3-68-abc"}
local calls, savedUnitPosition, savedLandmarks = 0, UnitPosition, ns.WorldLandmarks
ns.WorldLandmarks = {NearestSpawn=function()
    calls = calls + 1
    error("provider unavailable")
end}
local player = {x=100, y=230, map=0}
function UnitPosition(unit) if unit == "player" then return player.x, player.y, 0, player.map end end
signs.Place(west, false, custom, "west")
local spot = db.signs[1].anchor
assert(calls == 1 and spot.source == "player" and spot.x == 100 and spot.y == 230 and spot.map == 0)
signs.Step(1, 1)
signs.Init(db)
local stack = signs.Keys(custom.id, custom.guid, nil, token)
assert(signs.BoardPosition(stack, player) == spot and not db.signs[1].pier)
assert(not signs.BoardPosition(stack, {x=100, y=230, map=1}))
assert(not signs.BoardPosition(stack, {x=500, y=230, map=0}))
signs.Place(west, true, custom)
assert(not db.signs[2].anchor and calls == 1)
local twin = signs.Keys(custom.id, "another", nil, "nameplate2")
assert(#twin == 1 and not signs.BoardPosition(twin, player))
function UnitPosition() return nil end
signs.Place(db.signs[1].stop, false, custom)
assert(#db.signs == 2 and db.signs[1].anchor == spot and calls == 1)
db.signs[1].anchor = {x=math.huge, y=4, map=1}
db.signs[2].anchor = spot
signs.Init(db)
assert(not db.signs[1].anchor and not db.signs[2].anchor)
UnitPosition, ns.WorldLandmarks = savedUnitPosition, savedLandmarks

-- Captain bindings follow the route across spawns. They never save the
-- pier as a fixed position or add a duplicate stationary timer.
do
    local store, target = {}, { id = 994441, name = "Test Sailor" }
    signs.Init(store)
    local pos
    function UnitPosition(unit)
        if unit == "player" and pos then return pos.dockX, pos.dockY, 0, pos.map end
    end
    assert(signs.Captain(280602) == "path-293")
    assert(signs.PlaceCaptain(target, ""):find("docked"))
    assert(signs.PlaceCaptain({id=280602}, "Southshore"):find("built-in", 1, true))
    assert(#store.signs == 0)
    pos = ns.Paths["path-11616"].stops[1]
    assert(signs.PlaceCaptain(target, ""):find("Stormwind Harbor"))
    assert(signs.Captain(target.id) == "path-11616" and #signs.StopKeys() == 0)
    assert(not store.signs[1].anchor and store.signs[1].all)
    signs.Init(store)
    local route, k = signs.Captain(target.id)
    assert(route == "path-11616" and signs.Keys(target.id, nil, nil, token)[1] == k)
    signs.PlaceCaptain(target, "Southshore")
    assert(#store.signs == 1 and signs.Captain(target.id) == "path-11167")
    assert(signs.RouteText(store.signs[1]):find("Auberdine"))
    signs.Step(1, 1)
    assert(signs.Captain(target.id) ~= "path-11167")
    signs.Remove(1)
    assert(not signs.Captain(target.id) and signs.Captain(280602) == "path-293")
end

-- A previous captain binding and the built-in route share one board.
-- Clearing custom signs leaves the default in place for the whole circuit.
local function checkDefaultCaptain(npc, path, stop)
    local store = { signs = {
        { id = 1, npc = npc, captain = true, all = true, stop = stop },
    } }
    signs.Init(store)
    local function checkBoard()
        local route, key = signs.Captain(npc)
        local keys = signs.Keys(npc, nil, nil, token)
        assert(route == path and #keys == 1 and keys[1] == key)
        assert(signs.PlaceCaptain({id=npc}, ""):find("built-in", 1, true))
        assert(#signs.StopKeys() == 0)
    end
    checkBoard()
    assert(#store.signs == 1)
    signs.Clear()
    checkBoard()
    signs.Init({})
    checkBoard()
end
checkDefaultCaptain(280528, "path-11167", "boat-menethil-southshore:a")
checkDefaultCaptain(280602, "path-293", "boat-auberdine-ruttheran:a")
checkDefaultCaptain(280604, "path-11616", "boat-stormwind-auberdine:b")
