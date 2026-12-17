local ns = ...
local plates = ns.Plates
local spawn = assert(ns.Routes.AttendantPosition(12656))
local keys = ns.Routes.BoardKeys(12656)
local active = {}
for _, key in ipairs(keys) do
    -- The three piers are different distances away. All boards must use
    -- Thamarian's position at the junction instead of those route distances.
    active[key] = { destination = key, state = {}, distanceYards = 90 }
end

local range, zoom, now, readings = 12, 8, 0, 0
local focal = math.sqrt(1280^2 + 720^2)
local token = "nameplate1"
local plate = { unitToken = token, scale = 1.125, u = 0, v = 0 }
UIParent = {}
function UIParent:GetWidth() return 2560 end
function UIParent:GetHeight() return 1440 end
function UIParent:GetEffectiveScale() return 0.75 end
function GetTime() return now end
function GetCameraZoom() return zoom end
function GetCVar(name) if name == "cameraFov" then return "90" end end
function UnitPosition(unit)
    assert(unit == "player")
    return spawn.x-range, spawn.y, 0, spawn.map
end
function UnitGUID(unit)
    if unit == token then return "Creature-0-1-2-3-12656-ABC" end
end
C_NamePlate = { GetNamePlateForUnit = function(unit) if unit == token then return plate end end }
function plate:IsVisible() return true end
function plate:GetEffectiveScale() return self.scale end
function plate:GetCenter()
    readings = readings + 1
    if self.restricted then error("restricted geometry") end
    local ratio = UIParent:GetEffectiveScale()/self.scale
    return (1280+self.u*focal)*ratio, (720+self.v*focal)*ratio
end

-- The size driver is separate from the split-flap animation on each label.
local driver, boards, updates, openings = nil, {}, 0, 0
function CreateFrame(kind)
    assert(kind == "Frame" and not driver, "expected one shared size driver")
    driver = {}
    function driver:SetScript(event, callback) self[event] = callback end
    return driver
end
local function animation() end
function ns.Display.CreateBillboard(parent)
    local frame = { parent = parent, scale = 1 }
    function frame:SetParent(p) self.parent = p end
    function frame:SetScale(s) self.scale = s end
    function frame:GetEffectiveScale() return self.scale*self.parent:GetEffectiveScale() end
    function frame:ClearAllPoints() self.anchor, self.offset = nil, nil end
    function frame:SetPoint(edge, anchor, side, x, y)
        assert(edge == "BOTTOM" and side == "TOP" and x == 0)
        self.anchor, self.offset = anchor, y
    end
    function frame:SetScript(event, callback) self[event] = callback end
    function frame:Hide() self.shown = false end
    function frame:Show() self.shown = true end
    boards[#boards+1] = frame
    return { frame = frame }
end
function ns.Display.Update(label, destination)
    updates = updates + 1
    if label.frame.destination ~= destination then
        openings = openings + 1
        label.frame.destination, label.frame.OnUpdate = destination, animation
    end
end
function ns.Display.Clear(label)
    label.frame.destination, label.frame.OnUpdate = nil, nil
end

local function near(actual, expected, tolerance)
    assert(math.abs(actual-expected) < tolerance, "expected " .. expected .. ", got " .. actual)
end
local function advance()
    local before = updates
    readings = 0
    now = now + 0.1
    assert(driver and driver.OnUpdate, "no size driver")
    driver:OnUpdate(0.1)
    assert(readings <= 1, "measured a shared plate more than once per frame")
    assert(updates == before, "size change touched the flap animation")
end
local function stack(depth, percent)
    assert(#boards == 3 and openings == 3)
    for i, frame in ipairs(boards) do
        assert(frame.shown and frame.parent == plate and frame.anchor == plate)
        assert(frame.destination == keys[i] and frame.OnUpdate == animation)
        if depth then
            local scale = frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
            -- Allow the small difference between horizontal range and a
            -- ray to the plate a fraction of a yard above the camera pivot.
            near(244*scale, 4.6*focal/depth*percent/100, 0.5)
            near(frame.offset*scale, 18 + (i-1)*79*scale, 0.01)
        else
            near(frame.scale, percent/100, 1e-6)
            near(frame.offset, 18/frame.scale + (i-1)*79, 1e-6)
        end
    end
    return boards[1]:GetEffectiveScale()
end

plates.Added(token)
local shown = plates.Render(active, 18, 100)
for _, key in ipairs(keys) do assert(shown[key]) end
local close = stack(20, 100)
assert(plates.Describe(12656, active):find("world size 4.60 yd · depth ~20.0 yd", 1, true))
range = 32
advance()
near(close/stack(40, 100), 2, 0.003)
zoom = 16
advance()
stack(48, 100)

-- At a slant, 12 yards sideways and 16 forward put the plate 20 yards
-- from the player but only 24 yards deep with an eight-yard camera arm.
range, zoom, plate.u = 20, 8, 0.5
advance()
stack(24, 100)
-- Same angular distance from center along a diagonal, with a new UI skin.
plate.scale, plate.u, plate.v = 0.9, 0.4, -0.3
advance()
stack(24, 100)
plate.restricted = true
advance()
stack(28, 100)

plate.restricted, plate.u, plate.v = false, 0, 0
plates.Render(active, 18, 125, false)
stack(28, 125)
zoom = nil
advance()
stack(nil, 125)
assert(plates.Describe(12656, active):find("screen size fallback", 1, true))
zoom = 8
advance()
stack(28, 125)
plates.Render(active, 18, 125, true)
stack(nil, 125)
assert(not driver.OnUpdate, "fixed sizing left the size driver running")
plates.Render(active, 18, 100, false)
stack(28, 100)
assert(driver.OnUpdate)
-- First-person and near-tangent observations remain finite. An unrelated
-- map or unreadable scales must use the original percentage.
zoom, range = 0, 0
advance()
near(244*boards[1]:GetEffectiveScale()/UIParent:GetEffectiveScale(), .7*1440, .01)
zoom, range, plate.u = 20, .5, .75
advance()
stack(20, 100)
local hidden, visiblePosition = {}, UnitPosition
function issecretvalue(value) return value == hidden end
plate.scale = hidden
advance()
assert(boards[1].scale == 1)
plate.scale = .9
function UnitPosition() return spawn.x, spawn.y, 0, 0 end
advance()
stack(nil,100)
function UnitPosition() return hidden, 0, 0, 1 end
advance()
stack(nil,100)
UnitPosition, range, plate.u = visiblePosition, 20, 0
advance()
stack(40,100)
assert(not next(plates.Render({}, 18, 100)))
assert(not driver.OnUpdate, "empty dock left the size driver running")
for _, frame in ipairs(boards) do assert(not frame.shown and frame.parent == UIParent) end

-- All three piers use NPC 6086. Measure the selected guard at this pier even
-- though the same departure also appears over Thamarian at the junction.
do
    local post, guid, actual = ns.Routes.SentinelPosts.north, "Creature-0-1-2-3-6086-AA"
    function UnitGUID(unit) if unit == token then return guid end end
    function UnitPosition(unit)
        if unit == "player" then return post.x-range, post.y, 0, post.map end
        if unit == token and actual then return actual.x, actual.y, 0, actual.map end
    end
    local function sentinel(pier, depth, percent)
        local found
        for _, frame in ipairs(boards) do
            if frame.shown then
                assert(not found and frame.destination == ns.Routes.Auberdine[pier])
                assert(frame.parent == plate and frame.anchor == plate)
                found = frame
            end
        end
        assert(found, "missing " .. pier .. " Sentinel board")
        if not depth then return near(found.scale, percent/100, .0001) end
        local scale = found:GetEffectiveScale()/UIParent:GetEffectiveScale()
        near(244*scale, 4.6*focal/depth*percent/100, .5)
        near(found.offset*scale, 18, .01)
    end

    ns.Signs.Init({})
    range, zoom = 12, 8
    plates.Render(active, 18, 100)
    sentinel("north", 20, 100)
    range = 32
    advance()
    sentinel("north", 40, 100)
    zoom = 16
    advance()
    sentinel("north", 48, 100)
    plates.Render(active, 18, 125, true)
    sentinel("north", nil, 125)
    assert(not driver.OnUpdate, "fixed Sentinel kept the size driver running")

    -- Recycle the token at the other pier with a saved sign and a new
    -- spawn ID. Live coordinates override a saved placement when readable.
    post, guid = ns.Routes.SentinelPosts.south, "Creature-0-1-2-3-6086-BB"
    ns.Signs.Init({ signs = {{ npc = 6086, guid = "Creature-0-1-2-3-6086-OLD",
        stop = ns.Routes.Auberdine.south, pier = "south" }} })
    range, zoom = 16, 8
    plates.Render(active, 18, 125, false)
    sentinel("south", 24, 125)
    ns.Signs.List()[1].anchor = { x = post.x-3, y = post.y, map = post.map, source = "player" }
    plates.Render(active, 18, 125, false)
    sentinel("south", 21, 125)
    actual = { x = post.x+4, y = post.y, map = post.map }
    plates.Render(active, 18, 125, false)
    sentinel("south", 28, 125)
    guid, actual.x = "Creature-0-1-2-3-6086-CC", post.x-4
    plates.Render(active, 18, 125, false)
    sentinel("south", 20, 125)

    -- Player reading beside the west ship's guard. Backing toward town
    -- used to decrease depth because the other guard is at y=829.29.
    local x, y = 6535, 916.40002441406
    local west = ns.Routes.Auberdine.west
    function UnitPosition(unit)
        if unit == "player" then return x, y, 0, 1 end
    end
    guid, zoom = "Creature-0-1-2-3-6086-DD", 10
    ns.Signs.Init({})
    assert(not next(plates.Render(active, 18, 100)), "west must stay opt-in")
    local target = {id = 6086, guid = guid}
    ns.Signs.Place(west, false, target, "west")
    local placement = assert(ns.Signs.List()[1].anchor)
    assert(placement.source == "player" and placement.x == x and placement.y == y)
    plates.Render(active, 18, 100)
    sentinel("west", 10, 100)
    for _, back in ipairs({10, 20, 30, 40}) do
        y = placement.y - back
        advance()
        sentinel("west", 10 + back, 100)
        plates.Render(active, 18, 100)
        sentinel("west", 10 + back, 100)
    end

    -- Old builds discarded the anchor. Recover the west ship location
    -- after a reload and spawn change, without moving to the junction.
    local old = {signs = {{npc = 6086, guid = guid, stop = west, pier = "west"}}}
    ns.Signs.Init(old)
    guid, y = "Creature-0-1-2-3-6086-EE", 904.4
    plates.Render(active, 18, 100)
    sentinel("west", 22, 100)
    x, y = 6510.25, 829.29
    guid = "Creature-0-1-2-3-6086-FF"
    assert(not next(plates.Render(active, 18, 100)), "junction borrowed the ship's board")
    -- Preserve a deliberate, separately located junction placement.
    ns.Signs.Place(west, false, {id = 6086, guid = guid}, "west")
    ns.Signs.Init(old)
    assert(#old.signs == 1 and old.signs[1].anchor.y == y)
    plates.Render(active, 18, 100)
    sentinel("west", 10, 100)
    x, y, guid = 6535, 916.4, "Creature-0-1-2-3-6086-GG"
    assert(not next(plates.Render(active, 18, 100)), "ship borrowed a junction board")
    UnitPosition = visiblePosition
end

-- A player sign on an unrelated NPC must not shrink according to the
-- location of the route's default dockmaster. Reuse the same frame pool.
local guard = "Creature-0-1-2-3-68-ABC"
function UnitGUID(unit) if unit == token then return guard end end
local settings = { signs = { { npc = 68, guid = guard, stop = keys[1] } } }
ns.Signs.Init(settings)
plates.Added(token)
assert(next(plates.Render(active, 18, 75)))
assert(not driver.OnUpdate)
local count = 0
for _, frame in ipairs(boards) do
    if frame.shown then
        count = count + 1
        near(frame.scale, .75, .0001)
        near(frame.offset, 24, .0001)
    end
end
assert(count == 1)

-- Repeating /sign on an old custom sign saves a location. The stack
-- scales from that spawn even after a reload, without more DB lookups.
range, zoom = 12, 8
local reads = 0
ns.WorldLandmarks.NearestSpawn = function(id, player)
    reads = reads + 1
    if id == 68 then
        return {x = player.x+4, y = player.y, map = player.map, source = "questie"}
    end
end
ns.Signs.Place(keys[1], false, {id = 68, guid = guard})
ns.Signs.Init(settings)
assert(#settings.signs == 1 and settings.signs[1].anchor.source == "questie")
local function checkGuard(depth)
    for _, frame in ipairs(boards) do
        if frame.shown then
            local scale = frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
            near(244*scale, 4.6*focal/depth, .5)
            return
        end
    end
    error("missing guard")
end
range = 20
plates.Render(active, 18, 100)
checkGuard(20)
range = 40
advance()
checkGuard(40)
plates.Render(active, 18, 100, true)
assert(not driver.OnUpdate and reads == 1)
