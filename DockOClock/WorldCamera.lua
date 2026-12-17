local _, ns = ...
local Camera = {}
ns.WorldCamera = Camera

local sin, cos, sqrt, atan2 = math.sin, math.cos, math.sqrt, math.atan2 or math.atan
local min, max = math.min, math.max
local WIDTH, HEIGHT = ns.Display.WIDTH, ns.Display.HEIGHT
Camera.BOARD_YARDS = 4.6

local function number(v)
    return not (issecretvalue and issecretvalue(v)) and type(v) == "number" and math.abs(v) < math.huge
end
Camera.Number = number

-- Only public outdoor data. The third coordinate is often a zero placeholder.
function Camera.Position()
    if not UnitPosition then return end
    local ok, x, y, z, map = pcall(UnitPosition, "player")
    if ok and number(x) and number(y) and number(map) then
        return x, y, number(z) and z or 0, map
    end
end

local function read(fn, ...)
    if not fn then return end
    local ok, v = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(v)) then return end
    if type(v) == "string" then v = tonumber(v) end
    if number(v) then return v end
end

function Camera.Facing()
    return read(GetPlayerFacing)
end

function Camera.FOV(override)
    if override then return override, "manual" end
    local v = read(C_CVar and C_CVar.GetCVar, "cameraFov") or read(GetCVar, "cameraFov")
    if v and v >= 20 and v <= 150 then return v, "cameraFov" end
    v = read(GetCameraFOVDefaults) or read(C_CameraDefaults and C_CameraDefaults.GetCameraFOVDefaults)
    if v and v >= 20 and v <= 150 then return v, "default" end
    return 90, "assumed"
end

-- Work in UIParent units even when an addon insets or moves WorldFrame.
local function viewport(view)
    view.left, view.bottom = 0, 0
    view.w, view.h = read(UIParent.GetWidth, UIParent), read(UIParent.GetHeight, UIParent)
    view.scale = read(UIParent.GetEffectiveScale, UIParent)
    if not WorldFrame or not view.scale or view.scale <= 0 then return end
    local ok, left, bottom, width, height = pcall(WorldFrame.GetRect, WorldFrame)
    if not ok or not number(left) or not number(bottom) or not number(width) or not number(height)
        or width <= 0 or height <= 0 then return end
    local scale = read(WorldFrame.GetEffectiveScale, WorldFrame)
    if not scale or scale <= 0 then return end
    local k = scale / view.scale
    view.w, view.h, view.left, view.bottom = width*k, height*k, left*k, bottom*k
end

-- Forever's measured 90-degree lens is approximately the diagonal of
-- a 16:9 view. Wider displays show more on either side at the same height.
-- Keep an explicit /world fov override in horizontal degrees as before.
local REFERENCE_DIAGONAL = sqrt(1 + (16/9)^2)
function Camera.Sample(view, sign)
    view.x, view.y, view.z, view.map = Camera.Position()
    view.zoom = read(GetCameraZoom)
    viewport(view)
    -- Overhead boards need lens and range only. Their nameplate already
    -- supplies both the screen position and the direction to the NPC.
    view.facing = sign and Camera.Facing()
    view.pivot = sign and sign.pivot
    view.yaw, view.pitch = nil, nil
    if not view.x then return "player position unavailable" end
    if not view.zoom or view.zoom < 0 or view.zoom > 200 then return "camera zoom unavailable" end
    if not view.w or not view.h or view.w <= 0 or view.h <= 0 then return "screen size unavailable" end
    local span = view.source == "manual" and view.w or view.h * REFERENCE_DIAGONAL
    view.focal = span / (2 * math.tan(math.rad(view.fov) / 2))
    if view.facing then
        view.yaw = view.facing + math.rad(sign.yaw)
        view.pitch = math.rad(sign.pitch)
    end
end

local function ray(view, px, py)
    if not number(px) or not number(py) then return end
    local x, y = px - (view.left or 0), py - (view.bottom or 0)
    if x < 0 or x > view.w or y < 0 or y > view.h then return end
    return (x-view.w/2)/view.focal, (y-view.h/2)/view.focal
end

-- A point at depth d lies d*u to the right, d*v up and d-zoom ahead
-- of the camera pivot. Use the farther intersection with its range sphere.
local function depthAt(range2, zoom, s)
    local disc = (1+s)*range2 - s*zoom*zoom
    if disc < 0 then return end
    return (zoom + sqrt(disc)) / (1+s)
end

-- Keep the cabinet camera-facing. Only its projected width changes.
-- A plate near head height is approximately level with the camera pivot.
-- Off-axis plates need optical depth, not just the distance to the player.
function Camera.BillboardScale(view, point, plate, multiplier)
    if point.map ~= view.map or not view.scale or view.scale <= 0 then return end
    local parent = read(plate.GetEffectiveScale, plate)
    if not parent or parent <= 0 then return end
    local ratio = view.scale / parent
    local range2 = (point.x-view.x)^2 + (point.y-view.y)^2
    local s = 0
    local ok, x, y = pcall(plate.GetCenter, plate)
    if ok and number(x) and number(y) then
        local u, v = ray(view, x/ratio, y/ratio)
        if u then s = u*u + v*v end
    end
    -- Clamp noisy or stacked plate readings at a side-on view. When
    -- geometry is blocked, s=0 gives the centered zoom + range estimate.
    if view.zoom > 0 then s = min(s, range2 / view.zoom^2) end
    local depth = depthAt(range2, view.zoom, s)
    if not depth or not number(depth) then return end
    -- Bound the close-up case, including standing inside an NPC in first person.
    local width = min(view.w*.5, view.h*.7, view.focal*Camera.BOARD_YARDS*multiplier/max(depth, .1))
    return width*ratio/WIDTH, ratio, depth
end

-- Invert one projected landmark for a centered, zero-roll chase camera.
-- X points north, Y west, Z up. Screen Y increases upward. Intersect the
-- ray with a sphere around the pivot, taking only the forward solution.
local function solveRay(view, dx, dy, dz, u, v)
    local s, r = u*u + v*v, view.zoom
    local range2 = dx*dx + dy*dy
    local d = depthAt(range2 + dz*dz, r, s)
    if not d or d <= r then return end
    local horizontal2 = range2 - (u*d)^2
    if horizontal2 <= 0.01 then return end
    local forward = sqrt(horizontal2)
    local yaw = atan2(dy, dx) + atan2(u*d, forward)
    local pitch = atan2(v*d, d-r) - atan2(dz, forward)
    if math.abs(pitch) >= math.pi/2 then return end
    return yaw, pitch
end

function Camera.Solve(view, dx, dy, dz, px, py)
    if not number(dx) or not number(dy) or not number(dz) then return end
    local u, v = ray(view, px, py)
    if u then return solveRay(view, dx, dy, dz, u, v) end
end

-- Estimate a starting pose from each plate separately. The height hint
-- only seeds the fit and steadies it when the three observations disagree.
local function estimate(view, point, pivot)
    if not point or not number(point.x) or not number(point.y)
        or not number(point.u) or not number(point.v) then return end
    local height = number(point.height) and point.height or 2.2
    return solveRay(view, point.x-view.x, point.y-view.y, height-pivot, point.u, point.v)
end

-- A normalized ray reaches the mapped forward coordinate at depth d.
-- The remaining lateral error (in yards) and its two angle derivatives
-- need no NPC elevation. Recover height separately for a sanity check.
local function horizontal(view, point, sa, ca, sb, cb)
    local x, y, u, v = point.x-view.x, point.y-view.y, point.u, point.v
    local forward, right, q = x*ca + y*sa, x*sa - y*ca, cb + v*sb
    if forward < 0.5 or q < 0.1 then return end
    local d = (forward + view.zoom*cb)/q
    if d <= view.zoom then return end
    local dz = view.zoom*sb + d*(v*cb-sb)
    return right-u*d, forward + u*right/q, u*dz/q, dz
end

-- Three stationary plates, with absolute world x/y and normalized screen
-- u/v (right/up). Fit yaw and downward pitch in radians without scanning
-- angles or allocating tables on every camera update.
function Camera.SolveThree(view, a, b, c)
    if not number(view.x) or not number(view.y) or not number(view.zoom) or view.zoom < 0 then return end
    local pivot = number(view.pivot) and view.pivot or 1.65
    local ya, pa = estimate(view, a, pivot)
    local yb, pb = estimate(view, b, pivot)
    local yc, pc = estimate(view, c, pivot)
    if not ya or not yb or not yc then return end
    local span = max(a.u,b.u,c.u) - min(a.u,b.u,c.u)
    if span < 0.06 or (a.x-b.x)^2+(a.y-b.y)^2 < 0.25
        or (b.x-c.x)^2+(b.y-c.y)^2 < 0.25 or (c.x-a.x)^2+(c.y-a.y)^2 < 0.25 then return end
    local yaw = atan2(sin(ya)+sin(yb)+sin(yc), cos(ya)+cos(yb)+cos(yc))
    local low, high = min(pa,pb,pc), max(pa,pb,pc)
    local prior = pa+pb+pc - low - high
    -- A narrow cluster is strong evidence for the median. Allow greater
    -- departures from it when the plate elevations appear to differ.
    local variance = max(0.03, min(0.18, 2*(high-low)))^2
    local pitch = prior
    for step = 1, 8 do
        local sa, ca, sb, cb = sin(yaw), cos(yaw), sin(pitch), cos(pitch)
        local e1, y1, p1, z1 = horizontal(view, a, sa, ca, sb, cb)
        local e2, y2, p2, z2 = horizontal(view, b, sa, ca, sb, cb)
        local e3, y3, p3, z3 = horizontal(view, c, sa, ca, sb, cb)
        if not e1 or not e2 or not e3 then return end
        local error2 = e1*e1 + e2*e2 + e3*e3
        -- Eliminate yaw from the two Gauss-Newton equations. At head
        -- height the pitch derivative can be tiny. Tie noisy fits to the
        -- median tilt, fading to zero for an exact fit.
        local yy, yp = y1*y1+y2*y2+y3*y3, y1*p1+y2*p2+y3*p3
        if yy < 1 then return end
        local pp = p1*p1+p2*p2+p3*p3 - yp*yp/yy
        local ey, ep = e1*y1+e2*y2+e3*y3, e1*p1+e2*p2+e3*p3
        local weight = error2 / variance
        local dp = (ey*yp/yy - ep + weight*(prior-pitch))/(max(0,pp)+weight+1e-12)
        dp = max(-0.15, min(0.15, dp))
        local dy = -(ey+yp*dp)/yy
        if step == 8 or math.abs(dp)+math.abs(dy) < 1e-8 then
            if not number(error2) or error2 > 0.4^2 or math.abs(pitch) >= math.pi/2
                or pivot+min(z1,z2,z3) < -2 or pivot+max(z1,z2,z3) > 12 then return end
            return yaw, pitch, min(1,span)/(1+sqrt(error2)*5)
        end
        yaw, pitch = yaw + dy, pitch + dp
    end
end

-- The eye lies one zoom length behind the pivot. Keep the ray unnormalized
-- so its parameter is depth along the camera's forward axis, in yards.
local function sightline(view, u, v)
    if not number(u) or not number(v) or not number(view.yaw) or not number(view.pitch)
        or not number(view.x) or not number(view.y) or not number(view.z)
        or not number(view.pivot) or not number(view.zoom) or view.zoom < 0 then return end
    local sa, ca, sb, cb = sin(view.yaw), cos(view.yaw), sin(view.pitch), cos(view.pitch)
    local arm, forward = view.zoom*cb, cb + v*sb
    return view.x - arm*ca, view.y - arm*sa, view.z + view.pivot + view.zoom*sb,
        forward*ca + u*sa, forward*sa - u*ca, v*cb - sb
end

-- Check the same forward branch used by Solve. A shifted or moving plate
-- can send the two rays past one another instead of through a common point.
local function plateError(view, x, y, z, u, v)
    local dx, dy, height = x-view.x, y-view.y, z-view.z
    if height < 0.25 or height > 12 or dx*dx + dy*dy > 65*65 then return end
    local sa, ca, sb, cb = sin(view.yaw), cos(view.yaw), sin(view.pitch), cos(view.pitch)
    local forward, dz = dx*ca + dy*sa, height-view.pivot
    local depth = view.zoom + forward*cb - dz*sb
    if forward < 0.1 or depth <= view.zoom then return end
    return sqrt(((dx*sa - dy*ca)/depth - u)^2 + ((forward*sb + dz*cb)/depth - v)^2)
end

-- Two normalized observations of one spawn, in screen-right and screen-up
-- units. Take the midpoint of the shortest segment between their sightlines.
function Camera.Triangulate(first, second, u0, v0, u1, v1)
    if number(first.map) and number(second.map) and first.map ~= second.map then return end
    local x0, y0, z0, ax, ay, az = sightline(first, u0, v0)
    local x1, y1, z1, bx, by, bz = sightline(second, u1, v1)
    if not x0 or not x1 then return end
    local dx, dy, dz = x1-x0, y1-y0, z1-z0
    local aa, bb, ab = ax*ax + ay*ay + az*az, bx*bx + by*by + bz*bz, ax*bx + ay*by + az*bz
    local det = aa*bb - ab*ab
    if det < 0.02^2 * aa*bb then return end -- near-parallel rays cannot fix range
    local ad, bd = ax*dx + ay*dy + az*dz, bx*dx + by*dy + bz*dz
    local t, s = (ad*bb - bd*ab)/det, (ad*ab - bd*aa)/det
    if not number(t) or not number(s) or t <= first.zoom or s <= second.zoom then return end
    local x = (x0 + ax*t + x1 + bx*s)/2
    local y = (y0 + ay*t + y1 + by*s)/2
    local z = (z0 + az*t + z1 + bz*s)/2
    local e0, e1 = plateError(first, x, y, z, u0, v0), plateError(second, x, y, z, u1, v1)
    if not number(e0) or not number(e1) or max(e0, e1) > 0.004 then return end
    -- Prefer wider crossing angles and smaller reprojection errors.
    return x, y, z, sqrt(det/(aa*bb)) / (1 + 250*max(e0, e1))
end

-- During cursor calibration the camera angles are known independently.
-- Infer the dock attendant's plate height above the ground. Its
-- horizontal position must also agree with the observed screen point.
function Camera.PlateHeight(view, dx, dy, px, py)
    local u, v = ray(view, px, py)
    if not u then return end
    local yaw, pitch = view.yaw, view.pitch
    local forward = dx*cos(yaw) + dy*sin(yaw)
    local sb, cb = sin(pitch), cos(pitch)
    local denominator = cb + v*sb
    if forward < 2 or denominator < 0.1 then return end
    local dz = (v*(view.zoom + forward*cb) - forward*sb) / denominator
    local depth = view.zoom + forward*cb - dz*sb
    local lateral = dx*sin(yaw) - dy*cos(yaw)
    if depth <= 0 or math.abs(lateral - u*depth) > 2 then return end
    return view.pivot + dz
end

-- Coefficients for the one fixed vertical plane, shared by cabinet and
-- individual flap vertices. Cache the closure to avoid per-frame garbage.
local function projector(view)
    return function(x, y)
        local u, v = x / WIDTH - 0.5, 1 - y / HEIGHT
        local k = view.focal / (view.depth + u*view.du + v*view.dv)
        return (view.left or 0) + view.w/2 + k*(view.right + u*view.ru),
               (view.bottom or 0) + view.h/2 + k*(view.up + u*view.uu + v*view.uv)
    end
end

function Camera.Projector(view, sign)
    local a, b = view.yaw, view.pitch
    local sa, ca, sb, cb = sin(a), cos(a), sin(b), cos(b)
    local x, y = sign.x - view.x, sign.y - view.y
    local z = sign.z + sign.height - view.z - view.pivot
    local forward = x*ca + y*sa
    local across = sign.width
    local height = across*HEIGHT/WIDTH
    local skew, normal = sin(sign.angle-a), cos(sign.angle-a)
    local side = x*cos(sign.angle) + y*sin(sign.angle) + view.zoom*cb*normal
    if math.abs(side) < 0.01 then return nil, "edge-on" end
    if side < 0 then across = -across end -- readable from either side
    view.depth, view.du, view.dv = view.zoom + forward*cb - z*sb, across*skew*cb, -height*sb
    if view.depth - math.abs(view.du)/2 + min(0,view.dv) < 0.25 then return nil, "behind camera" end
    view.right, view.ru = x*sa - y*ca, across*normal
    view.up, view.uu, view.uv = forward*sb + z*cb, across*skew*sb, height*cb
    view.project = view.project or projector(view)
    local p = view.project
    local x1,y1 = p(0,0)
    local x2,y2 = p(WIDTH,0)
    local x3,y3 = p(0,HEIGHT)
    local x4,y4 = p(WIDTH,HEIGHT)
    local left, bottom = view.left or 0, view.bottom or 0
    if max(x1,x2,x3,x4) <= left or min(x1,x2,x3,x4) >= left + view.w
        or max(y1,y2,y3,y4) <= bottom or min(y1,y2,y3,y4) >= bottom + view.h then return nil, "off screen" end
    local area = math.abs((x4-x1)*(y3-y2) - (y4-y1)*(x3-x2)) / 2
    if area < 20 then return nil, "edge-on or too small" end
    return p
end
