local _, ns = ...
local World, Camera, Landmarks = {}, ns.WorldCamera, ns.WorldLandmarks
ns.World = World

-- One experimental board per character. Never enter the NPC list or
-- publish coordinates. With no enabled board there is no animation driver.
local db, sign, reference, driver, label
-- All camera observations are local to the current visit. Only the sign
-- and its manual calibration belong in the character's saved variables.
local previous, automatic, heldTilt
local learned = {}
local view, row, painted, status = {}, nil, nil, "off"
local RANGE = 65
local number = Camera.Number
local options = {
    height = { -2, 15, 2.1 }, width = { 0.5, 20, Camera.BOARD_YARDS },
    pitch = { -80, 80, 15 }, yaw = { -180, 180, 0 },
    pivot = { 0, 6, 1.65 }, fov = { 20, 150 },
}
local help = "/doclock world set [stop], aim, auto, fixed, ref [yards|off] (live NPC), " ..
    "debug, on, off, clear, turn <degrees>, height/width/pivot <yards>, pitch/yaw <degrees>, fov <degrees|auto>"

local function valid(value, range)
    return number(value) and value >= range[1] and value <= range[2]
end

local function resetTracking()
    Landmarks.Reset()
    reference, automatic, heldTilt, previous, learned = nil, nil, nil, nil, {}
end

function World.Init(settings)
    resetTracking()
    db = settings
    local old = db.worldSign
    if type(old) ~= "table" or not ns.Standalone.Stop(old.stop) or not number(old.map)
        or not number(old.x) or not number(old.y) or not number(old.z) or not number(old.angle) then
        db.worldSign, sign = nil, nil
        return
    end
    for key, opt in pairs(options) do
        if not valid(old[key], opt) then old[key] = opt[3] end
    end
    old.enabled = old.enabled == true
    old.fixed = old.fixed == true
    sign = old
end

local function hide(why)
    if painted then ns.Plane.Clear(label) end
    painted, status = nil, why
end

local function stop(why)
    if driver then driver:SetScript("OnUpdate", nil) end
    if row then Landmarks.Reset() end
    row = nil
    hide(why)
end

function World.Suspend()
    resetTracking()
    stop(sign and sign.enabled and "loading" or "off")
end

local function nearby(x, y, map)
    if not x then return "position unavailable" end
    if map ~= sign.map then return "different world map" end
    if (x-sign.x)^2 + (y-sign.y)^2 > RANGE*RANGE then return "over 65 yd away" end
end

local function sampleCamera()
    local sample = {}
    sample.fov, sample.source = Camera.FOV(sign and sign.fov)
    return sample, Camera.Sample(sample, sign or { pivot = 1.65, yaw = 0, pitch = 15 })
end

local function observedPoint(ref, sample)
    local ok, x, y, scale = pcall(ns.Plates.ReferencePoint, ref.unit, ref.guid)
    if not ok or not number(x) or not number(y) or not number(scale) or scale <= 0
        or not sample.scale or sample.scale <= 0 then return end
    x, y = x*scale/sample.scale, y*scale/sample.scale
    -- A plate pushed against an edge may no longer be over the creature.
    if ref ~= reference and (math.abs(x-sample.left-sample.w/2) > sample.w*.46
        or math.abs(y-sample.bottom-sample.h/2) > sample.h*.46) then return end
    return x, y
end

local function angles(ref, sample)
    local px, py = observedPoint(ref, sample)
    if not px then return nil, "reference plate unavailable" end
    local dx, dy = ref.x-sample.x, ref.y-sample.y
    local distance2 = dx*dx + dy*dy
    if distance2 < (ref == reference and 4 or 36) then return nil, "step back from reference" end
    if ref ~= reference and distance2 > RANGE*RANGE then return nil, "distant reference" end
    local dz = ref.z + ref.height - sample.z - sample.pivot
    local yaw, pitch = Camera.Solve(sample, dx, dy, dz, px, py)
    if not yaw then return nil, "reference geometry ambiguous" end
    return yaw, pitch
end

-- Capture only on set/aim. Two sightings of the same stationary spawn
-- from distinct positions can locate its plate even away from a pier.
local function capture(sample, placing)
    ns.Plates.Reconcile()
    local now = GetTime()
    local first = previous
    if first and (now-first.time > 120 or first.map ~= sample.map) then first = nil end
    if first and first.placing then
        -- Backing straight away after placement preserves camera tilt and
        -- yaw offset. Two explicit aims instead measure both independently.
        first.pitch, first.yaw = sample.pitch, first.facing + sample.yaw - sample.facing
    end
    sample.time, sample.placing, sample.points = now, placing, {}
    learned = {}
    for guid, unit in pairs(ns.Plates.CameraUnits()) do
        unit.guid = guid
        local px, py = observedPoint(unit, sample)
        if px then
            local u = (px-sample.left-sample.w/2)/sample.focal
            local v = (py-sample.bottom-sample.h/2)/sample.focal
            sample.points[guid] = { u = u, v = v }
            local known = ns.Routes.AttendantPosition(unit.id)
            local start = first and first.points[guid]
            if not placing and known and known.map == sample.map then
                local height = Camera.PlateHeight(sample, known.x-sample.x, known.y-sample.y, px, py)
                if height and height > 0 and height < 8 then
                    learned[guid] = { x = known.x, y = known.y, z = sample.z,
                        height = height, score = 3, kind = "dock" }
                else
                    -- An inconsistent landmark must not undo a cursor aim.
                    learned[guid] = false
                end
            elseif not known and start then
                local x,y,z,quality = Camera.Triangulate(first, sample, start.u, start.v, u, v)
                if x then
                    learned[guid] = { x = x, y = y, z = z, height = 0, score = quality, kind = "learned" }
                end
            end
        end
    end
    previous = sample
end

-- Share one snapshot with the single-plate fallback. A nearby attendant
-- can supply a reference even for a sign showing a different departure.
local function selectAutomatic()
    local sample, why = sampleCamera()
    if why then automatic = nil; Landmarks.Reset(); return end
    ns.Plates.Reconcile()
    local units = ns.Plates.CameraUnits()
    Landmarks.Refresh(sign, sample, units, observedPoint, learned)
    local best
    for guid, unit in pairs(units) do
        local candidate = learned[guid]
        if candidate == nil then
            local point = ns.Routes.AttendantPosition(unit.id)
            if point and point.map == sample.map then
                candidate = { x = point.x, y = point.y, z = sign.z, height = 2.2, score = 2, kind = "dock" }
            end
        end
        if candidate then
            candidate.guid, candidate.unit, candidate.id = guid, unit.unit, unit.id
            if (not best or candidate.score > best.score) and angles(candidate, sample) then best = candidate end
        end
    end
    automatic = best
end

local function track(sample)
    if reference then
        local yaw, pitch = angles(reference, sample)
        if not yaw then return pitch end
        sample.yaw, sample.pitch = yaw, pitch
        return
    end
    if sign.fixed then return end
    local yaw, pitch = Landmarks.Track(sample, observedPoint)
    if yaw then
        sample.yaw, sample.pitch, heldTilt = yaw, pitch, pitch
        return
    end
    if automatic then
        if not ns.Plates.Stationary(automatic.unit) then
            learned[automatic.guid] = false
        else
            local yaw, pitch = angles(automatic, sample)
            if yaw then
                sample.yaw, sample.pitch, heldTilt = yaw, pitch, pitch
                return
            end
        end
        automatic = nil
    end
    if heldTilt then sample.pitch = heldTilt end
end

local function draw()
    local why = Camera.Sample(view, sign) or nearby(view.x, view.y, view.map)
    if not why then why = track(view) end
    if why then hide(why); return end
    if not view.yaw then hide("player facing unavailable"); return end
    local project, problem = Camera.Projector(view, sign)
    if not project then hide(problem); return end
    if row ~= painted then
        -- Restore a clipped board instantly. Timing and animation remain
        -- independent of camera changes and never cause an extra timing poll.
        ns.Display.Update(label, row.destination, row.state, true)
        painted = row
    end
    local visible, reason = ns.Plane.Draw(label, project)
    if not visible then stop(reason); return end
    status = "visible"
end

local function frame()
    if not pcall(draw) then stop("camera or display update failed") end
end

function World.Poll(active, now, server)
    if not sign or not sign.enabled then return end
    local x, y, _, map = Camera.Position()
    local why = nearby(x, y, map)
    if why then stop(why); return end
    if not label then
        label, why = ns.Plane.Create()
        if not label then
            sign.enabled = false
            stop(why)
            return
        end
    end
    if reference then
        if not reference.unit then ns.Plates.Reconcile() end
        reference.unit = ns.Plates.ReferenceUnit(reference.guid)
    elseif not sign.fixed and (not automatic or GetLibQuestieDB) then
        selectAutomatic()
    end
    view.fov, view.source = Camera.FOV(sign.fov)
    row = active[sign.stop] or ns.Signs.SavedRow(sign.stop, row, now, server)
    if not driver then driver = CreateFrame("Frame", nil, UIParent) end
    driver:SetScript("OnUpdate", frame)
    frame()
end

local function location()
    local x, y, z, map = Camera.Position()
    if x then return { x = x, y = y, z = z, map = map } end
end

local function bind(query, active)
    local key, why = ns.Signs.FindStop(query, active)
    if not key then
        if query == "" then return nil, "No nearby stop. Use /doclock world set ratchet or /doclock stops." end
        return nil, why
    end
    local point = location()
    if not point then return nil, "Player position unavailable. Try outdoors." end
    point.angle = Camera.Facing()
    if not point.angle then return nil, "Player facing unavailable. Try outdoors." end
    point.stop, point.enabled = key, true
    for key, opt in pairs(options) do point[key] = sign and sign[key] or opt[3] end
    stop("placing")
    resetTracking()
    sign, db.worldSign = point, point
    local sample, issue = sampleCamera()
    if not issue and sample.facing then capture(sample, true) end
    return "Placed " .. ns.Signs.StopText(key) .. " here."
end

local function aim()
    local sample, why = sampleCamera()
    if why then return nil, why end
    if sample.map ~= sign.map then return nil, "Return to the sign's map." end
    if not sample.facing then return nil, "Player facing unavailable." end
    local dx, dy = sign.x-sample.x, sign.y-sample.y
    if dx*dx + dy*dy < 16 then return nil, "Back up at least 4 yd and point at the original spot on the ground." end
    if dx*math.cos(sample.facing) + dy*math.sin(sample.facing) <= 0 then
        return nil, "Face the saved spot with your character first."
    end
    local ok, x, y = pcall(GetCursorPosition)
    if not ok or not number(x) or not number(y) or not sample.scale or sample.scale <= 0 then
        return nil, "Cursor position or UI scale unavailable."
    end
    local yaw, pitch = Camera.Solve(sample, dx, dy, sign.z-sample.z-sample.pivot,
        x/sample.scale, y/sample.scale)
    if not yaw or math.abs(math.deg(pitch)) > 80 then
        return nil, "Cannot solve that view. Back up and point at the original ground spot."
    end
    sign.yaw = (math.deg(yaw-sample.facing) + 180) % 360 - 180
    sign.pitch, sign.fixed = math.deg(pitch), false
    Landmarks.Reset()
    reference, automatic, heldTilt = nil, nil, nil
    sample.yaw, sample.pitch = yaw, pitch
    capture(sample, false)
    return string.format("Calibrated yaw offset %.1f°, tilt %.1f°.", sign.yaw, sign.pitch)
end

-- A session-only landmark tracks free orbit while the stationary NPC is
-- visible. The saved sign stays at its original coordinates even if the
-- landmark disappears. Never follow a recycled token or a same-ID twin.
local function landmark(arg)
    if arg == "off" then
        reference = nil
        return "Manual camera reference removed."
    end
    local height = arg == "" and 2.2 or tonumber(arg)
    if not number(height) or height < 0 or height > 12 then return nil, "Use /doclock world ref [0–12|off]." end
    local point = location()
    if not point or point.map ~= sign.map then return nil, "Return to the sign's map first." end
    point.guid = ns.Plates.CreatureGUID("target")
    if not point.guid then return nil, "Stand on a stationary NPC and target it first." end
    ns.Plates.Reconcile()
    point.unit = ns.Plates.ReferenceUnit(point.guid)
    if not point.unit then return nil, "The target needs a visible nameplate." end
    Landmarks.Reset()
    automatic, heldTilt = nil, nil
    point.height, reference = height, point
    return "Camera reference set here for this session. Back up and keep its plate visible. /doclock world ref off to detach."
end

local function fmt(value)
    return number(value) and string.format("%.2f", value) or "?"
end

local function debugInfo()
    local sample, issue = sampleCamera()
    local data = string.format("Player %s, %s, %s map %s · heading %s° · zoom %s · FOV %s° (%s)",
        fmt(sample.x), fmt(sample.y), fmt(sample.z), sample.map or "?",
        fmt(sample.facing and math.deg(sample.facing)), fmt(sample.zoom), fmt(sample.fov), sample.source)
    if issue then
        data = data .. " · " .. issue
    else
        local horizontal = 2*math.deg(math.atan(sample.w/(2*sample.focal)))
        data = data .. string.format(" · view %.2f:1 · horizontal %.1f°", sample.w/sample.h, horizontal)
    end
    if not sign then return data .. " · no world sign" end
    local details, trio = Landmarks.Status()
    local mode = sign.fixed and "character + fixed tilt" or "auto · fixed tilt"
    if reference then
        mode = "live plate reference " .. fmt(reference.height) .. " yd"
    elseif trio then
        mode = details
    elseif automatic then
        mode = "live " .. automatic.kind .. " plate " .. automatic.id
    elseif heldTilt then
        mode = "auto · holding last tilt"
    end
    if details and not trio and not reference and not sign.fixed then mode = mode .. " · " .. details end
    local pose = string.format("saved yaw offset %.1f° · tilt %.1f°", sign.yaw, sign.pitch)
    if status == "visible" or (trio and number(view.yaw) and number(view.pitch)) then
        pose = string.format("estimated yaw %.1f° · tilt %.1f°", math.deg(view.yaw)%360, math.deg(view.pitch))
    end
    return data .. string.format("\n%s · %s, %s, %s map %s · angle %.1f° · %.1f yd wide · bottom %.1f yd" ..
        "\n%s · %s · pivot %.2f · %s",
        ns.Signs.StopText(sign.stop), fmt(sign.x), fmt(sign.y), fmt(sign.z), sign.map, math.deg(sign.angle),
        sign.width, sign.height, status, mode, sign.pivot, pose)
end

function World.Command(input, active, inWorld)
    local cmd, arg = input:match("^(%S*)%s*(.-)%s*$")
    if cmd == "debug" then return debugInfo() end
    if cmd == "" or cmd == "help" then return help end
    if cmd == "clear" and arg == "" then
        stop("off")
        resetTracking()
        sign, db.worldSign = nil, nil
        return "World sign cleared."
    end
    if not inWorld then return "Wait for the loading screen to finish." end
    local result, problem
    if cmd == "set" then
        result, problem = bind(arg, active)
    elseif not sign then
        return "Stand where you want the sign. Use /doclock world set [stop]."
    elseif cmd == "off" and arg == "" then
        resetTracking()
        sign.enabled = false
        stop("off")
        return "World sign off. /doclock world on restores it."
    elseif cmd == "on" and arg == "" then
        sign.enabled = true
        result = "World sign enabled."
    elseif cmd == "aim" and arg == "" then
        result, problem = aim()
    elseif cmd == "ref" then
        result, problem = landmark(arg)
    elseif (cmd == "auto" or cmd == "fixed") and arg == "" then
        sign.fixed = cmd == "fixed"
        Landmarks.Reset()
        reference, automatic, heldTilt = nil, nil, nil
        result = sign.fixed and "Using character heading and fixed tilt." or "Automatic camera tracking enabled."
    elseif cmd == "turn" and number(tonumber(arg)) then
        sign.angle = (sign.angle + math.rad(tonumber(arg) % 360)) % (2*math.pi)
        result = string.format("Sign angle %.1f°.", math.deg(sign.angle))
    elseif options[cmd] then
        local range = options[cmd]
        if cmd == "fov" and arg == "auto" then
            sign.fov = nil
        elseif valid(tonumber(arg), range) then
            sign[cmd] = tonumber(arg)
        else
            return string.format("Use /doclock world %s %g–%g.", cmd, range[1], range[2])
        end
        if cmd == "pitch" or cmd == "yaw" then
            sign.fixed = true
            Landmarks.Reset()
            reference, automatic, heldTilt = nil, nil, nil
        elseif cmd == "pivot" or cmd == "fov" then
            Landmarks.Reset()
            automatic, previous, heldTilt, learned = nil, nil, nil, {}
        end
        result = "World sign " .. cmd .. " " .. arg .. "."
    else
        return help
    end
    if not result then return problem end
    World.Poll(active, GetTime(), GetServerTime())
    local details, trio = Landmarks.Status()
    if trio and (cmd == "set" or cmd == "auto" or cmd == "aim" or cmd == "on") then
        result = result .. " Tracking three QuestieDB plates."
    elseif cmd == "set" and sign.enabled then
        result = result .. " Back straight up, then use /doclock world aim over the ground mark."
    elseif cmd == "auto" and details then
        result = result .. " " .. details .. "."
    elseif cmd == "aim" and sign.enabled then
        result = result .. (automatic and (" Live " .. automatic.kind .. " plate.") or " Fixed tilt.")
    end
    return result .. " (" .. status .. ")"
end
