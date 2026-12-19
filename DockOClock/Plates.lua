local _, ns = ...
local Plates = {}
ns.Plates = Plates

-- A token can outlive a readable GUID. Keep it until removal and recheck
-- ownership on each refresh. Labels belong to stops so one attendant
-- can carry multiple boards, but a second token cannot duplicate them.
local tokens, labels, pool = {}, {}, {}
local captainUnits = {}
local reasons = {}
local sizeDriver, view = nil, { sample = 0 }
-- A dock stays active well beyond nameplate range. Track each attendant
-- separately from both the polling radius and the reusable plate token.
local visits = {}
local guardPosts = {}
-- Only learn a guard's identity where the post is unambiguous. This is
-- not a visibility limit. The nearest other guard is over 75 yards away.
local LEARN_POST = 32
local MIN_WALK_OUT, MIN_WALK_BACK = 2, 0.5 -- yards, ignore small range fluctuations

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function plateToken(unit)
    if secret(unit) or type(unit) ~= "string" then return nil end
    return unit:lower():match("^nameplate%d+$")
end

local function creatureGUID(unit)
    if not UnitGUID then return end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or secret(guid) or type(guid) ~= "string" then return end
    local id = guid:match("^Creature%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-.")
    if id then return guid, tonumber(id) end
end

function Plates.CreatureID(unit)
    if secret(unit) or type(unit) ~= "string" then return nil end
    if UnitCreatureID then
        local readable, id = pcall(UnitCreatureID, unit)
        if not readable or secret(id) then return nil end
        if type(id) == "number" and id > 0 then return id end
    end
    local _, id = creatureGUID(unit)
    return id
end

-- The complete spawn GUID, only when it is readable and names this creature.
function Plates.CreatureGUID(unit, expectedID)
    if secret(unit) or type(unit) ~= "string" then return nil end
    local guid, id = creatureGUID(unit)
    if expectedID and id ~= expectedID then return nil end
    return guid
end

-- Attendant boards plus any player signs for this unit. A sign limited to
-- one spawn needs the complete, readable GUID on every match, including
-- when a nameplate token gets reused.
local function boardKeys(unit, id)
    local base = ns.Routes.BoardKeys(id)
    if not ns.Signs then return base end
    local guid = Plates.CreatureGUID(unit, id)
    return ns.Signs.Keys(id, guid, base, unit), guid
end
Plates.BoardKeys = boardKeys

-- "all" produces one key per plate. Track its actual owner across token
-- changes, keeping the token as a fallback when WoW conceals the GUID.
local function ownerKey(key, guid)
    local prefix = guid and key:match("^(sign.-@)")
    return prefix and (prefix .. guid) or key
end

local function release(key)
    local label = labels[key]
    if not label then return end
    labels[key] = nil
    label.frame:Hide()
    ns.Display.Clear(label)
    label.frame:ClearAllPoints()
    label.frame:SetParent(UIParent)
    label.plate, label.offset, label.key, label.relative, label.unit = nil, nil, nil, nil, nil
    label.stack, label.rowOffset = nil, nil
    pool[#pool + 1] = label
    if sizeDriver and not next(labels) then sizeDriver:SetScript("OnUpdate", nil) end
end

local function releaseUnit(unit)
    for key, label in pairs(labels) do
        if label.unit == unit then release(key) end
    end
end

function Plates.Removed(unit)
    unit = plateToken(unit)
    if not unit then return end
    tokens[unit] = nil
    captainUnits[unit] = nil
    releaseUnit(unit)
end

-- Discover captains on plate events and normal dock scans. A ship can
-- leave every dock radius, so keep its plate until WoW removes the unit.
local function trackCaptain(unit)
    if not ns.Signs then return end
    local id = Plates.CreatureID(unit)
    if not id then
        -- An add event at sea can arrive before the NPC ID. Give new
        -- tokens three more reads, keeping known captains through combat.
        local tries = captainUnits[unit] or 0
        if tries ~= true then captainUnits[unit] = tries < 3 and tries + 1 or nil end
        return
    end
    local path, key = ns.Signs.Captain(id)
    captainUnits[unit] = path and true or nil
    return path, key
end

function Plates.CaptainRows()
    if not next(captainUnits) then return end
    local rows, now, server
    for unit in pairs(captainUnits) do
        local path, key = trackCaptain(unit)
        if path then
            if not rows then rows, now, server = {}, GetTime(), GetServerTime() end
            rows[key] = ns.Standalone.CaptainRow(path, now, server)
        end
    end
    return rows
end

function Plates.Added(unit)
    unit = plateToken(unit)
    if not unit then return end
    releaseUnit(unit)
    tokens[unit] = true
    return trackCaptain(unit)
end

function Plates.Reset()
    for unit in pairs(tokens) do Plates.Removed(unit) end
    if ns.Signs then ns.Signs.SelectSentinel() end
    reasons, visits, guardPosts = {}, {}, {}
end

-- Use only attached live boards. The next render rechecks visibility and
-- replays the opening without changing the timer or requesting more data.
function Plates.Replay(demo)
    if not next(labels) then return false end
    for _, label in pairs(labels) do
        ns.Display.Clear(label)
        if demo then label.demoAt = GetTime() end
    end
    return true
end

local function accessible(plate)
    if secret(plate) or not plate then return false end
    if plate.IsForbidden then
        local forbidden = plate:IsForbidden()
        if secret(forbidden) or forbidden then return false end
    end
    return true
end

local function frameUnit(frame)
    if secret(frame) then return false end
    if not frame then return nil end
    if not accessible(frame) then return false end
    local unit = frame.unit
    if secret(unit) or unit ~= nil then return unit end
    unit = frame.__unit
    if secret(unit) or unit ~= nil then return unit end
    if frame.GetAttribute then return frame:GetAttribute("unit") end
end

local function owner(plate)
    local token
    if plate.GetUnit then token = plate:GetUnit() end
    if secret(token) or token ~= nil then return token end
    token = plate.unitToken
    if secret(token) or token ~= nil then return token end
    token = plate.namePlateUnitToken
    if secret(token) or token ~= nil then return token end
    -- ElvUI/oUF replaces the Blizzard UnitFrame with a separate unitFrame.
    token = frameUnit(plate.unitFrame)
    if secret(token) or token ~= nil then return token end
    return frameUnit(plate.UnitFrame)
end

local function remember(plate)
    if not accessible(plate) then return end
    local unit = plateToken(owner(plate))
    if unit then
        if not tokens[unit] then tokens[unit] = true end
        trackCaptain(unit)
    end
end

-- Skin addons can finish binding their unit after the add event or reload.
-- Discover late owners without detaching labels that are already live.
function Plates.Reconcile()
    if not C_NamePlate then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or secret(plates) or type(plates) ~= "table" then return end
    for _, plate in pairs(plates) do pcall(remember, plate) end
end

local function ownedPlate(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not accessible(plate) then return nil end
    local token = owner(plate)
    -- Some plate styles only expose the association through GetNamePlateForUnit.
    if secret(token) or (token ~= nil and plateToken(token) ~= unit) then return nil end
    return plate
end

local function hiddenReason(unit, plate)
    local visible = plate:IsVisible()
    if secret(visible) or not visible then return "plate hidden" end
    if plate.GetEffectiveAlpha then
        local alpha = plate:GetEffectiveAlpha()
        if secret(alpha) or alpha <= 0 then return "plate faded" end
    end
    if C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera then
        local behind = C_NamePlateManager.IsNamePlateUnitBehindCamera(unit)
        if secret(behind) or behind then return "behind camera" end
    end
end

local function matchPlate(unit)
    local plate = ownedPlate(unit)
    if not plate then return nil end
    local id = Plates.CreatureID(unit)
    local keys, guid = boardKeys(unit, id)
    if not keys then return nil end
    local reason = hiddenReason(unit, plate)
    if reason then return nil, keys, reason, guid end
    return plate, keys, nil, guid, id
end

-- Optional camera landmark only. Resolve once per poll and verify ownership
-- before every sample. No board, route, or saved NPC binding is required.
function Plates.ReferenceUnit(guid)
    for unit in pairs(tokens) do
        if creatureGUID(unit) == guid then return unit end
    end
end

function Plates.ReferencePoint(unit, guid)
    if not unit or not tokens[unit] or creatureGUID(unit) ~= guid then return end
    local plate = ownedPlate(unit)
    if not plate or hiddenReason(unit, plate) then return end
    local x, y = plate:GetCenter()
    return x, y, plate:GetEffectiveScale()
end

function Plates.Stationary(unit)
    if not GetUnitSpeed then return true end
    if secret(unit) or type(unit) ~= "string" then return false end
    local ok, speed = pcall(GetUnitSpeed, unit)
    return ok and not secret(speed) and speed == 0
end

-- A pier has at most two guards. Use a readable identity for this visit,
-- but do not write the new spawn GUID over the player's original choice.
local function sentinelCandidate(unit, active, nearest, canLearn)
    if Plates.CreatureID(unit) ~= 6086 then return end
    local guid = Plates.CreatureGUID(unit, 6086)
    if not guid then return end
    local plate = ownedPlate(unit)
    if not plate or hiddenReason(unit, plate) or not Plates.Stationary(unit) then return end
    local point = ns.Routes.SentinelPosition(unit)
    local post
    if point then
        post = ns.Routes.ClosestSentinelPost(point)
        if not ns.Routes.NearPost(point, ns.Routes.SentinelPosts[post], 18) then return end
        guardPosts[guid] = post
    else
        -- Near a post we can confidently identify a guard for this visit.
        -- At the edge of nameplate range the junction and a pier can overlap.
        -- An unfamiliar guard is eligible immediately, even at the far edge.
        if canLearn then guardPosts[guid] = nearest end
        post = guardPosts[guid] or nearest
    end
    local anchor, sign, pier = ns.Signs.SentinelPost(post, active, guid)
    if not anchor then return end
    local score = 500
    if point then
        if not ns.Routes.NearPost(point, anchor, 18) then return end
        score = (point.x - anchor.x)^2 + (point.y - anchor.y)^2
    elseif CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then
        -- Without NPC coordinates, prefer a guard in interaction range.
        local ok, near = pcall(CheckInteractDistance, unit, 4)
        if ok and not secret(near) and (near == true or near == 1) then score = 400 end
    end
    return guid, score, pier, sign, point or anchor
end

local function selectSentinel(position, active)
    local nearest, distance2 = ns.Routes.ClosestSentinelPost(position)
    if not nearest then
        if next(guardPosts) then guardPosts = {} end
        return ns.Signs.SelectSentinel()
    end
    local canLearn = distance2 <= LEARN_POST^2
    -- Only one guard stands at the junction. If we already recognize that
    -- plate, a second guard coming into view belongs to the nearest pier.
    if nearest == "junction" and not canLearn then
        for guid, post in pairs(guardPosts) do
            if post == "junction" and Plates.ReferenceUnit(guid) then
                nearest = ns.Routes.ClosestSentinelPost(position, true) or nearest
                break
            end
        end
    end
    local lastPier, lastGUID = ns.Signs.SentinelChoice()
    local chosen, best, chosenPier, chosenSign, chosenPoint
    for unit in pairs(tokens) do
        local ok, guid, score, pier, sign, point = pcall(sentinelCandidate, unit, active, nearest, canLearn)
        if ok and guid then
            -- A manual pick takes precedence, then keep a visible guard
            -- rather than bouncing between twins whenever the camera moves.
            if sign and guid == sign.guid then score = -2
            elseif lastPier == pier and guid == lastGUID then score = -1 end
            if not best or score < best or score == best and guid < chosen then
                chosen, best, chosenPier, chosenSign = guid, score, pier, sign
                chosenPoint = point
            end
        end
    end
    ns.Signs.SelectSentinel(chosenPier, chosen, chosenSign)
    return chosen, chosenPoint
end

local function cameraCandidate(unit, guid, id)
    local plate = ownedPlate(unit)
    if not plate or hiddenReason(unit, plate) or not Plates.Stationary(unit) then return false end
    if UnitCreatureID and Plates.CreatureID(unit) ~= id then return false end
    return creatureGUID(unit) == guid
end

-- Snapshot eligible landmarks without consulting the target or the list
-- of signs. During token handoffs neither copy of a GUID is trustworthy.
function Plates.CameraUnits()
    local units, seen = {}, {}
    for unit in pairs(tokens) do
        local guid, id = creatureGUID(unit)
        if guid then
            if seen[guid] then
                units[guid] = nil
            else
                seen[guid] = true
                local ok, eligible = pcall(cameraCandidate, unit, guid, id)
                if ok and eligible then units[guid] = { unit = unit, id = id } end
            end
        end
    end
    return units
end

local function nameAnchor(plate, unit)
    local frame = plate.unitFrame
    if not accessible(frame) or plateToken(frameUnit(frame)) ~= unit then return plate end
    local name = frame.Name
    if not accessible(name) or not name.IsVisible then return plate end
    local visible = name:IsVisible()
    if secret(visible) or not visible then return plate end
    return name
end

local function anchor(frame, plate, relative, offset)
    -- Inherit the plate's movement, visibility and fading. Only change our frame.
    frame:ClearAllPoints()
    frame:SetParent(plate)
    frame:SetPoint("BOTTOM", relative, "TOP", 0, offset)
end

-- A clamped plate may be visible with its label completely above the screen.
-- Some clients restrict anchored geometry. In that case rely on the plate's
-- visibility and behind-camera checks without touching restricted numbers.
local function onScreen(frame)
    if not frame.GetRect then return true end
    local x, y, w, h = frame:GetRect()
    if secret(x) or secret(y) or secret(w) or secret(h) or not x then return true end
    local scale, parentScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if secret(scale) or secret(parentScale) then return true end
    return x >= 0 and y >= 0
        and (x + w) * scale <= UIParent:GetWidth() * parentScale
        and (y + h) * scale <= UIParent:GetHeight() * parentScale
end

-- Prefer the actual attendant. When only Voyager has a distance, compare
-- pier readings with other pier readings, never with NPC measurements.
local function range(key, stop)
    local yards = ns.Routes.AttendantDistance(key)
    if yards then return yards, "npc" end
    return stop.distanceYards, "pier"
end

-- Custom signs can be a continent away from their departure. Use the
-- player's last position with the sign in view as the reference point.
local function displacement(visit, position)
    if position and visit.origin and position.map == visit.origin.map then
        return math.sqrt((position.x - visit.origin.x)^2 + (position.y - visit.origin.y)^2)
    end
end

local function visibleVisit(key, stop, attaching, position)
    local visit = visits[key]
    -- New polls give us new stop records. Skip unrelated nameplate events.
    if not attaching and visit and visit.sample == stop then return visit, false end
    local restore = attaching and visit ~= nil
    if stop.captain or stop.tramInside or (ns.Signs and ns.Signs.StopOf(key)) then
        visit = visit or { source = "sign" }
        if attaching and visit.peak and visit.peak >= MIN_WALK_OUT then
            local yards = displacement(visit, position)
            if yards and visit.peak - yards >= MIN_WALK_BACK then restore = false end
        end
        visit.origin, visit.peak, visit.sample = position, nil, stop
        return visit, restore
    end
    local yards, source = range(key, stop)
    if not visit or visit.source ~= source then visit = { source = source } end
    if attaching then
        -- A real approach has an outward leg while the board drops out
        -- and a closer reading on return. A stationary turn has neither.
        if visit.peak and yards and visit.peak - visit.closest >= MIN_WALK_OUT
            and visit.peak - yards >= MIN_WALK_BACK then
            restore = false
        end
        visit.closest, visit.peak = nil, nil
    end
    if yards then visit.closest = math.min(visit.closest or yards, yards) end
    visit.sample = stop
    return visit, restore
end

-- Sample the lens once and solve each visible dockmaster once, even
-- when several departures share a nameplate. Offsets use child units.
local function sampleView()
    view.sample = view.sample + 1
    local ok, issue = pcall(ns.WorldCamera.Sample, view)
    view.ready = ok and not issue
end

local function measure(stack)
    stack.sample = view.sample
    local scale, ratio, depth
    if view.ready then
        local ok
        ok, scale, ratio, depth = pcall(ns.WorldCamera.BillboardScale, view, stack.point,
            stack.plate, stack.multiplier)
        if not ok then scale = nil end
    end
    if not scale then scale, ratio, depth = stack.multiplier, 1, nil end
    stack.scale, stack.gap, stack.depth = scale, stack.offset*ratio/scale, depth
end

local function newStack(plate, point, offset, scale, screenFixed, sampled)
    local stack = { plate = plate, offset = offset, multiplier = scale, scale = scale, gap = offset/scale }
    if screenFixed or not point or not GetCameraZoom or not ns.WorldCamera then return stack, sampled end
    stack.point = point
    if not sampled then
        view.fov, view.source = ns.WorldCamera.FOV()
        sampleView()
    end
    measure(stack)
    return stack, true
end

local function setScale(label, scale)
    if (label.scale or 1) ~= scale then
        label.frame:SetScale(scale)
        label.scale = scale
    end
end

-- Resizing is independent of the one-second timetable and the flaps'
-- own animation. Never move, scale or change the underlying nameplate.
local function resizeLabel(label)
    local stack = label.stack
    if stack.sample ~= view.sample then measure(stack) end
    setScale(label, stack.scale)
    local offset = stack.gap + label.rowOffset
    if label.offset ~= offset then
        label.frame:SetPoint("BOTTOM", label.relative, "TOP", 0, offset)
        label.offset = offset
    end
end

local function resizeBoards()
    sampleView()
    for _, label in pairs(labels) do
        if label.stack then pcall(resizeLabel, label) end
    end
end

local function show(unit, plate, key, stop, rowOffset, stack, position, silent)
    local label = labels[key]
    if label and (label.plate ~= plate or label.unit ~= unit) then
        release(key)
        label = nil
    end
    local attaching = not label
    if not label then
        label = table.remove(pool) or ns.Display.CreateBillboard(plate)
        labels[key] = label
        label.unit = unit
    end
    label.stack, label.rowOffset = stack.point and stack or nil, rowOffset
    local offset = stack.gap + rowOffset
    setScale(label, stack.scale)
    local ok, relative = pcall(nameAnchor, plate, unit)
    if not ok then relative = plate end
    if label.plate ~= plate or label.offset ~= offset or label.relative ~= relative then
        if relative == plate or not pcall(anchor, label.frame, plate, relative, offset) then
            relative = plate
            anchor(label.frame, plate, plate, offset)
        end
        label.plate, label.offset, label.key, label.relative = plate, offset, key, relative
    end
    label.frame:Show()
    -- Reading coordinates can be blocked even when normal anchoring works.
    local readable, fits = pcall(onScreen, label.frame)
    if readable and not fits then return false end
    local visit, restore = visibleVisit(key, stop, attaching, position)
    -- The screen copy owns the sound for this stop even if the plate
    -- appears later or disappears partway through an opening roll.
    label.silent = silent
    ns.Display.Update(label, stop.destination, stop.state, restore, stop)
    visits[key] = visit
    return true
end

local function stopFor(active, key)
    return active[ns.Signs and ns.Signs.StopOf(key) or key]
end

function Plates.Render(active, offset, percent, screenFixed, screen)
    local scale = (percent or 100) / 100
    local sampled, dynamic
    local shown = {}
    reasons = {}
    for key in pairs(labels) do
        if not stopFor(active, key) then release(key) end
    end
    if not next(active) then
        if ns.Signs then ns.Signs.SelectSentinel() end
        if next(guardPosts) then guardPosts = {} end
        if next(visits) then visits = {} end
        return shown
    end
    local position, sentinelGUID, sentinelPoint
    if ns.Signs then
        local x, y, map = ns.Routes.PlayerPosition()
        if x then position = { x = x, y = y, map = map } end
        sentinelGUID, sentinelPoint = selectSentinel(position, active)
    end
    for unit, previous in pairs(tokens) do
        local ok, plate, keys, reason, guid, id = pcall(matchPlate, unit)
        -- A token can change owners without a removal event. Reuse its
        -- frames before painting any of the new attendant's boards.
        if previous ~= true and previous ~= keys then releaseUnit(unit) end
        tokens[unit] = keys or true
        if ok and keys then
            -- Give each active stop its own anchor and clipping check. A
            -- clipped top board leaves the lower boards in their places.
            -- Offsets are in the scaled child's units. Keep the requested
            -- gap above the NPC fixed and scale the stack with its boards.
            local stack, y = nil, 0
            for _, rawKey in ipairs(keys) do
                local key = ownerKey(rawKey, guid)
                local stop = stopFor(active, key)
                if stop and not shown[key] then
                    local painted, visible
                    if plate then
                        if not stack then
                            -- The same creature ID is used at several posts. Size only
                            -- the chosen guard's stack from its location this render.
                            local point
                            if not stop.captain then
                                point = guid and guid == sentinelGUID and sentinelPoint
                                    or ns.Routes.BillboardPosition(id)
                                    or (ns.Signs and ns.Signs.BoardPosition(keys, position))
                            end
                            stack, sampled = newStack(plate, point, offset, scale, screenFixed, sampled)
                        end
                        local silent = screen and stopFor(screen, stop.dockKey or key) ~= nil
                        painted, visible = pcall(show, unit, plate, key, stop, y, stack, position, silent)
                    end
                    if painted and visible then
                        if stack.point then dynamic = true end
                        shown[key] = true
                        reasons[key] = "attached to " .. unit
                    else
                        reasons[key] = reason or (painted and "outside screen" or "anchor blocked")
                    end
                end
                if stop then y = y + ns.Display.HEIGHT + 3 end
            end
        end
    end
    for key in pairs(labels) do
        if not shown[key] then release(key) end
    end
    if dynamic and not sizeDriver then sizeDriver = CreateFrame("Frame", nil, UIParent) end
    if sizeDriver then sizeDriver:SetScript("OnUpdate", dynamic and resizeBoards or nil) end
    -- Sample on loss and on each poll while the plate is missing or faded.
    -- A visible plate clipped by the camera is still in range.
    for key, visit in pairs(visits) do
        local stop, reason = stopFor(active, key), reasons[key]
        if not stop then
            visits[key] = nil
        elseif not shown[key] and (not visit.peak or visit.sample ~= stop)
            and (not reason or reason == "plate hidden" or reason == "plate faded") then
            if visit.source == "sign" then
                local yards = displacement(visit, position)
                -- Don't retain visits to every guard encountered on a long trip.
                if position and visit.origin and (not yards or yards > ns.Routes.EXIT) then
                    visits[key] = nil
                elseif yards then
                    visit.peak = math.max(visit.peak or 0, yards)
                end
            elseif visit.closest then
                local yards, source = range(key, stop)
                if source == visit.source and yards then
                    visit.peak = math.max(visit.peak or yards, yards)
                end
            end
            visit.sample = stop
        end
    end
    return shown
end

local function option(name)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    if get then
        local ok, value = pcall(get, name)
        if ok and not secret(value) then
            if value == "1" then return "on" end
            if value == "0" then return "off" end
        end
    end
    return "?"
end

local FRIENDLY_NPCS = "nameplateShowFriendlyNpcs"

function Plates.FriendlyNPCStatus()
    return option(FRIENDLY_NPCS)
end

-- Only the explicit Settings button calls this. WoW can reject a write
-- without raising an error, so the panel reads the setting back afterwards.
function Plates.SetFriendlyNPCs(enabled)
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    if set and Plates.FriendlyNPCStatus() == (enabled and "off" or "on") then
        pcall(set, FRIENDLY_NPCS, enabled and "1" or "0")
    end
end

-- The target can be one of several identical NPCs. Resolve its own plate
-- when possible, never another guard's attachment with the same ID.
local function targetToken()
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    if accessible(plate) then return plateToken(owner(plate)) end
end

function Plates.Describe(id, active)
    local keys, guid = boardKeys("target", id)
    if keys and not guid and C_NamePlate then
        local ok, unit = pcall(targetToken)
        if ok and unit and Plates.CreatureID(unit) == id then
            keys, guid = boardKeys(unit, id)
        end
    end
    local key = keys and ownerKey(keys[1], guid)
    local reason = key and reasons[key]
    local shown = key and labels[key]
    if keys and #keys > 1 then
        local count, attached, hidden = 0
        for _, rawKey in ipairs(keys) do
            local k = ownerKey(rawKey, guid)
            if labels[k] then
                count, attached = count + 1, reasons[k]
                shown = labels[k]
            elseif stopFor(active, k) then
                hidden = hidden or reasons[k]
            end
        end
        if attached or hidden then
            reason = string.format("%d/%d boards %s", count, #keys, attached or "attached")
            if hidden then reason = reason .. " · " .. hidden end
        end
    end
    if not reason and key and not stopFor(active, key) then reason = "outside stop" end
    if not reason and id and C_NamePlate then
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
        if not ok or secret(plate) then reason = "restricted plate"
        elseif not plate then reason = "no target plate"
        elseif not key then
            reason = "no board · /doclock sign <stop> adds one"
            if ns.Signs then
                for _, sign in ipairs(ns.Signs.List()) do
                    if sign.npc == id and not sign.all then
                        reason = guid and "saved sign has a different spawn ID"
                            or "saved sign needs an individual ID · ID unavailable"
                        break
                    end
                end
            end
        else reason = "plate found, owner unavailable" end
    end
    if shown and reason then
        local stack = shown.stack
        if stack and stack.depth then
            reason = reason .. string.format(" · world size %.2f yd · depth ~%.1f yd",
                ns.WorldCamera.BOARD_YARDS*stack.multiplier, stack.depth)
        else
            reason = reason .. (stack and " · screen size fallback" or " · screen size")
        end
    end
    return string.format("%s · NPC plates %s · always show %s", reason or "target a shipmaster",
        Plates.FriendlyNPCStatus(), option("nameplateShowAll"))
end
