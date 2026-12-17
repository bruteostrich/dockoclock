local ns = ...
local Camera = ns.WorldCamera
local pi = math.pi

local function near(actual, expected, label)
    assert(type(actual) == "number" and math.abs(actual - expected) < 1e-6,
        label .. ": expected " .. expected .. ", got " .. tostring(actual))
end

-- WoW world axes are north, west, up. UIParent starts at the lower left.
local function camera(yaw, pitch)
    return {
        w = 1600, h = 900, zoom = 10, focal = 1000,
        x = -14290, y = 556, z = 4, pivot = 1.6, yaw = yaw, pitch = pitch,
    }
end

-- Use independently computed observations. Solve must not need the current
-- heading or the absolute coordinates of the player.
local lens = { w = 1600, h = 900, zoom = 10, focal = 1000 }
local function recover(dx, dy, dz, px, py, yaw, pitch)
    local a, b = Camera.Solve(lens, dx, dy, dz, px, py)
    assert(a and b, "expected a camera solution")
    near(math.cos(a), math.cos(yaw), "heading north component")
    near(math.sin(a), math.sin(yaw), "heading west component")
    near(b, pitch, "pitch")
end
recover(10, -2, 0, 900, 450, 0, 0)
recover(3, 12, 0, 800 + 3000/22, 450, pi/2, 0)
recover(3, -12, -1, 800 - 3000/22, 450 - 1000/22, -pi/2, 0)

-- A 3-4-5 heading gives 13 yards forward and 2 right. Tilt using a
-- 7-24-25 triangle, including the height of the landmark above the pivot.
local tilt = math.atan(7/24)
recover(11.6, 6.2, 0.75, 800 + 2000/22.27, 450 + 4360/22.27, math.atan(3/4), tilt)
lens.w, lens.h, lens.zoom, lens.focal = 2048, 1200, 5, 1150
recover(11.6, 6.2, 0.75, 1024 + 2300/17.27, 600 + 5014/17.27, math.atan(3/4), tilt)

assert(Camera.Solve(lens, 0, 0, 0, 1024, 600) == nil, "coincident landmark")
assert(Camera.Solve(lens, 0, 0, 2, 1024, 1060) == nil, "no horizontal bearing")
assert(Camera.Solve(lens, 2, 0, 0, 1714, 600) == nil, "ray misses landmark sphere")
assert(Camera.Solve(lens, 10, 0, 0, 0/0, 600) == nil, "invalid screen coordinate")
assert(Camera.Solve(lens, nil, 0, 0, 1024, 600) == nil, "unknown location")
assert(Camera.Solve(lens, 10, 0, 0/0, 1024, 600) == nil, "invalid height")
lens.zoom = 0
recover(10, -2, 0, 1254, 600, 0, 0)

-- Three different elevations projected at yaw 20, downward tilt 25.
-- The solver receives no yaw, pitch or plate heights. The plate centers
-- are 4, 6 and 3.5 yards high, far from the default 2.2-yard estimate.
do
    local view = { x = -4830, y = -880, zoom = 14, pivot = 1.65 }
    local a = { x = -4816, y = -888, u = 0.5481398196271898, v = 0.29101401741872884 }
    local b = { x = -4804, y = -870, u = -0.013485152345626226, v = 0.42009334694943834 }
    local c = { x = -4818, y = -865, u = -0.35571385045664444, v = 0.306555368788674 }
    local yaw, pitch, strength = Camera.SolveThree(view, a, b, c)
    near(yaw, math.rad(20), "three-plate yaw")
    near(pitch, math.rad(25), "three-plate pitch")
    assert(strength > 0)

    -- Same view with ordinary 2.1, 2.2 and 2.35-yard plates rounded to
    -- the nearest screen pixel at a focal length of 1000.
    a.u, a.v, b.u, b.v, c.u, c.v = .529, .207, -.013, .315, -.350, .265
    local function closePose()
        local angle, tilt, quality = Camera.SolveThree(view, c, a, b)
        assert(angle and math.abs(math.deg(angle)-20) < 0.6)
        assert(tilt and math.abs(math.deg(tilt)-25) < 1.5)
        return quality
    end
    local rounded = closePose()
    a.x, b.y, c.x = a.x+0.2, b.y-0.2, c.x-0.2
    assert(closePose() < rounded, "map uncertainty should weaken this fit")
    assert(not Camera.SolveThree(view, a, a, c), "duplicate NPC")
    b.v = -.4
    assert(not Camera.SolveThree(view, a, b, c), "implausible plate height")
    b.v = .315
    a.u = 1.6
    assert(not Camera.SolveThree(view, a, b, c), "no forward intersection")
    a.u = .529
    b.u = .28
    assert(not Camera.SolveThree(view, a, b, c), "inconsistent horizontal position")
    a.u, b.u, c.u = .01, 0, -.01
    assert(not Camera.SolveThree(view, a, b, c), "no horizontal leverage")
    b.u = 0/0
    assert(not Camera.SolveThree(view, a, b, c), "unreadable landmark")
end

-- The same plate is 12 yards ahead, 7 right and 1 above the pivot.
-- Backing straight up ten yards changes only the denominator of each ray.
local first, back = camera(0, 0), camera(0, 0)
back.x = first.x - 10
local triangulate = Camera.Triangulate
local function checkPlate(second, u, v)
    local x, y, z, quality = triangulate(first, second, 7/22, 1/22, u, v)
    near(x, first.x + 12, "plate north")
    near(y, first.y - 7, "plate west")
    near(z, first.z + 2.6, "plate elevation")
    assert(quality > 0)
    return quality
end
local quality = checkPlate(back, 7/32, 1/32)
local px, py, pz, noisy = triangulate(first, back, 7/22, 1/22, 7/32, 1/32 - 0.001)
assert(noisy and noisy < quality and math.abs(px-first.x-12) < 0.1
    and math.abs(py-first.y+7) < 0.1 and math.abs(pz-first.z-2.6) < 0.1)

-- A separate aim from the side sees that mark 9 yards ahead, 3 left and
-- 0.2 above the new pivot. A larger crossing angle gives a stronger fix.
local side = camera(-pi/2, tilt)
side.x, side.y, side.z = first.x+9, first.y+2, first.z+0.5
side.zoom, side.pivot = 14, 1.9
assert(checkPlate(side, -3/22.584, 2.712/22.584) > quality)

assert(not triangulate(first, back, 1/22, 0, 1/32, 0), "too little parallax")
assert(not triangulate(first, back, 0, 0, 0, 0), "parallel rays")
assert(not triangulate(first, back, 7/22, 1/22, 7/32, 1/32+0.03), "shifted plate")
assert(not triangulate(first, back, 2/7, 1/7, 2/17, 1/17), "behind first pivot")
assert(not triangulate(first, back, -7/30, -1/30, -7/20, -1/20), "behind both eyes")
assert(not triangulate(first, back, 7/22, -2/22, 7/32, -2/32), "underground")
assert(not triangulate(first, back, 35/85, 1/85, 35/95, 1/95), "out of range")
assert(not triangulate(first, back, 7/22, 1/22, 7/32, 0/0), "invalid plate position")
first.map, back.map = 0, 1
assert(not triangulate(first, back, 7/22, 1/22, 7/32, 1/32), "different maps")

local function point(project, u, v, x, y)
    local px, py = project(u, v)
    near(px, x, "screen x at " .. u .. "," .. v)
    near(py, y, "screen y at " .. u .. "," .. v)
end

local front = camera(0, 0)
local function board(dx, dy, angle)
    return { x = front.x + dx, y = front.y + dy, z = front.z + 0.5,
        angle = angle, width = 4.88, height = 1.6 }
end

-- A 4.88-yard cabinet at 20 yards depth occupies exactly 244 by 76 UI
-- units. Its post stands half a yard higher than the player's ground.
local sign = board(10, 0, 0)
local function faceOn(view, target)
    local project = assert(Camera.Projector(view, target))
    point(project, 0, 0, 678, 551)
    point(project, 244, 76, 922, 475)
    point(project, 122, 76, 800, 475)
    point(project, 156, 44, 834, 507) -- top left of the countdown
end
faceOn(front, sign)
faceOn(camera(pi/2, 0), board(0, 10, pi/2))
local rear = camera(pi, 0)
rear.x = front.x + 20
faceOn(rear, sign) -- same post from the other side, text still left to right

-- With the sign rotated, each edge has its own depth. The same projection
-- must hold inside the cabinet, where individual split flaps are drawn.
local oblique = assert(Camera.Projector(front, board(10, 0, math.atan(3/4))))
point(oblique, 0, 0, 800 - 1952/18.536, 450 + 2020/18.536)
point(oblique, 244, 0, 800 + 1952/21.464, 450 + 2020/21.464)
point(oblique, 122, 76, 800, 475)
point(oblique, 183, 19, 800 + 976/20.732, 450 + 1640/20.732)

-- Looking down makes the top of the same vertical plane closer.
local pitched = assert(Camera.Projector(camera(0, tilt), sign))
point(pitched, 0, 0, 800 - 2440/19.0344, 450 + 4739.2/19.0344)
point(pitched, 122, 76, 800, 450 + 3280/19.46)

-- Pitch and skew together produce a vertical gradient across a flap row.
local angled = board(1, 10, pi/2 + math.atan(3/4))
local mixed = assert(Camera.Projector(camera(pi/2, tilt), angled))
point(mixed, 183, 19, 800 + 1976/19.84352, 450 + 4579.36/19.84352)

local function culled(target, label)
    local project, reason = Camera.Projector(front, target)
    assert(project == nil and type(reason) == "string" and #reason > 0, label)
end
culled(board(-15, 0, 0), "behind the camera")
culled(board(10, 60, 0), "fully offscreen")
culled(board(10, 0, pi/2), "edge on")
culled(board(1000, 0, 0), "too small to read")

-- Reproduce the west-facing outdoor view on 16:9 and 32:9 displays.
-- Only the horizontal center changes when the viewport grows wider.
local width, heading, x, y
WorldFrame = nil
UIParent = {}
function UIParent:GetWidth() return width end
function UIParent:GetHeight() return 1440 end
function UIParent:GetEffectiveScale() return 1 end
function UnitPosition(unit)
    assert(unit == "player")
    return x, y, 0, 0
end
function GetCameraZoom() return 14 end
function GetPlayerFacing() return math.rad(heading) end
local post = {
    x = -4830.80, y = -876.10, z = 0, angle = math.rad(98.4),
    pivot = 1.65, yaw = -1.24, pitch = 17.9, height = 2.1, width = 4.6,
}
local view = { fov = 90 }
local function sample(source, focal)
    view.source = source
    assert(Camera.Sample(view, post) == nil)
    near(view.focal, focal, source .. " focal length")
    return assert(Camera.Projector(view, post))
end

-- At 90 degrees the automatic focal length is half the 2560x1440
-- reference diagonal. Expected offsets come from rays from the camera
-- to the bottom midpoint and two opposite corners of the upright sign.
local auto = math.sqrt(1280^2 + 720^2)
for _, w in ipairs({ 2560, 5120 }) do
    width, heading, post.pitch = w, 90.34, 17.9
    x, y = -4830.50, -880.00
    local center = width/2
    local project = sample("cameraFov", auto)
    point(project, 122, 76, center - 30.19653322, 855.86895226)
    point(project, 0, 0, center - 230.35106908, 971.67139929)
    point(project, 244, 76, center + 156.39735736, 862.54904979)

    -- Tilt alone moves the bottom upward by about 74 UI units.
    post.pitch = 31.9
    point(sample("cameraFov", auto), 122, 76, center - 31.07964118, 929.95596776)
    post.pitch = 17.9
    local manual = sample("manual", center)
    point(manual, 122, 76, center - 52.63711933*w/5120, 720 + 236.84011009*w/5120)

    heading = 135.34
    project = sample("cameraFov", auto)
    point(project, 122, 76, center + 219.39508099, 838.81938945)
    point(project, 0, 0, center + 52.75167674, 981.66751878)
    point(project, 244, 76, center + 415.09649827, 809.42644586)

    -- Standing on the mark eliminates horizontal parallax when turning.
    x, y = post.x, post.y
    point(sample("cameraFov", auto), 122, 76, center, 765.36836867)
    heading = 90.34
    point(sample("cameraFov", auto), 122, 76, center, 765.36836867)
end

-- At 60 degrees the half-angle tangent gives a factor of sqrt(3).
view.fov = 60
sample("cameraFov", auto*math.sqrt(3))
sample("manual", width/2*math.sqrt(3))
