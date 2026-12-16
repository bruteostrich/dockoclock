local _, ns = ...
local Plates = {}
ns.Plates = Plates

-- A token can outlive a readable GUID. Keep it until removal and recheck
-- ownership on each refresh. Labels belong to stops so one attendant
-- can carry multiple boards, but a second token cannot duplicate them.
local tokens, labels, pool = {}, {}, {}
local reasons = {}
-- A dock stays active well beyond nameplate range. Track each attendant
-- separately from both the polling radius and the reusable plate token.
local visits = {}
-- A pier sign can coexist with the same departure on Thamarian's stack.
-- Use a distinct display key for each sign, sharing the live stop data.
local sentinels = {}
local pierKeys = { north = { "north" }, west = { "west" }, south = { "south" } }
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

function Plates.Init(settings)
    if type(settings.sentinels) ~= "table" then settings.sentinels = {} end
    sentinels = settings.sentinels
end

-- NPC 6086 is shared by guards across town. Require the complete, readable
-- spawn GUID on every match, including when a nameplate token gets reused.
function Plates.Sentinel(unit, id)
    if id ~= 6086 then return end
    local guid, creature = creatureGUID(unit)
    if creature ~= id then return end
    for pier in pairs(pierKeys) do
        if sentinels[pier] == guid then return pier end
    end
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
    pool[#pool + 1] = label
end

local function releaseUnit(unit)
    for key, label in pairs(labels) do
        if label.unit == unit then release(key) end
    end
end

function Plates.Bind(pier, remove)
    local key = ns.Routes.Auberdine[pier]
    if not key then return "Use /doclock bind north, west or south. Use /doclock unbind with the same pier." end
    local destination = ns.Standalone.Stop(key).destination
    if remove then
        sentinels[pier] = nil
    else
        if Plates.CreatureID("target") ~= 6086 then return "Target an Auberdine Sentinel first." end
        local guid, id = creatureGUID("target")
        if id ~= 6086 then return "This sentinel's individual ID is unavailable. Try again outside combat." end
        for other in pairs(pierKeys) do
            if other ~= pier and sentinels[other] == guid then
                return "This sentinel already serves the " .. other .. " pier. Use /doclock unbind " .. other .. " first."
            end
        end
        if sentinels[pier] == guid then return "This sentinel already shows " .. destination .. "." end
        sentinels[pier] = guid
    end
    release(pier)
    visits[pier] = nil
    return (remove and "Removed" or "Assigned") .. " the " .. destination .. " sentinel board at the " .. pier .. " pier."
end

function Plates.Removed(unit)
    unit = plateToken(unit)
    if not unit then return end
    tokens[unit] = nil
    releaseUnit(unit)
end

function Plates.Added(unit)
    unit = plateToken(unit)
    if not unit then return end
    releaseUnit(unit)
    tokens[unit] = true
end

function Plates.Reset()
    for unit in pairs(tokens) do Plates.Removed(unit) end
    reasons, visits = {}, {}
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
    if unit and not tokens[unit] then tokens[unit] = true end
end

-- Skin addons can finish binding their unit after the add event or reload.
-- Discover late owners without detaching labels that are already live.
function Plates.Reconcile()
    if not C_NamePlate then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or secret(plates) or type(plates) ~= "table" then return end
    for _, plate in pairs(plates) do pcall(remember, plate) end
end

local function matchPlate(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not accessible(plate) then return nil end
    local token = owner(plate)
    -- Some plate styles only expose the association through GetNamePlateForUnit.
    if secret(token) or (token ~= nil and plateToken(token) ~= unit) then return nil end
    local id = Plates.CreatureID(unit)
    local keys = ns.Routes.BoardKeys(id) or pierKeys[Plates.Sentinel(unit, id)]
    if not keys then return nil end
    local visible = plate:IsVisible()
    if secret(visible) or not visible then return nil, keys, "plate hidden" end
    if plate.GetEffectiveAlpha then
        local alpha = plate:GetEffectiveAlpha()
        if secret(alpha) or alpha <= 0 then return nil, keys, "plate faded" end
    end
    if C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera then
        local behind = C_NamePlateManager.IsNamePlateUnitBehindCamera(unit)
        if secret(behind) or behind then return nil, keys, "behind camera" end
    end
    return plate, keys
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

local function visibleVisit(key, stop, attaching)
    local visit = visits[key]
    -- New polls give us new stop records. Skip unrelated nameplate events.
    if not attaching and visit and visit.sample == stop then return visit, false end
    local restore = attaching and visit ~= nil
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

local function show(unit, plate, key, stop, offset, scale)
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
    if (label.scale or 1) ~= scale then
        label.frame:SetScale(scale)
        label.scale = scale
    end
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
    local visit, restore = visibleVisit(key, stop, attaching)
    ns.Display.Update(label, stop.destination, stop.state, restore)
    visits[key] = visit
    return true
end

local function stopFor(active, key)
    return active[ns.Routes.Auberdine[key] or key]
end

function Plates.Render(active, offset, percent)
    local scale = (percent or 100) / 100
    local shown = {}
    reasons = {}
    for key in pairs(labels) do
        if not stopFor(active, key) then release(key) end
    end
    if not next(active) then
        if next(visits) then visits = {} end
        return shown
    end
    for unit, previous in pairs(tokens) do
        local ok, plate, keys, reason = pcall(matchPlate, unit)
        -- A token can change owners without a removal event. Reuse its
        -- frames before painting any of the new attendant's boards.
        if previous ~= true and previous ~= keys then releaseUnit(unit) end
        tokens[unit] = keys or true
        if ok and keys then
            -- Give each active stop its own anchor and clipping check. A
            -- clipped top board leaves the lower boards in their places.
            -- Offsets are in the scaled child's units. Keep the requested
            -- gap above the NPC fixed and scale the stack with its boards.
            local y = offset / scale
            for _, key in ipairs(keys) do
                local stop = stopFor(active, key)
                if stop and not shown[key] then
                    local painted, visible
                    if plate then painted, visible = pcall(show, unit, plate, key, stop, y, scale) end
                    if painted and visible then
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
    -- Sample on loss and on each poll while the plate is missing or faded.
    -- A visible plate clipped by the camera is still in range.
    for key, visit in pairs(visits) do
        local stop, reason = stopFor(active, key), reasons[key]
        if not stop then
            visits[key] = nil
        elseif not shown[key] and visit.closest and (not visit.peak or visit.sample ~= stop)
            and (not reason or reason == "plate hidden" or reason == "plate faded") then
            local yards, source = range(key, stop)
            if source == visit.source and yards then
                visit.peak = math.max(visit.peak or yards, yards)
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

function Plates.Describe(id, active)
    local key = ns.Routes.ByCreature[id] or Plates.Sentinel("target", id)
    local reason = key and reasons[key]
    if id == 6086 and not key then reason = "unassigned sentinel · /doclock bind north, west or south" end
    local keys = ns.Routes.BoardKeys(id)
    if keys and #keys > 1 then
        local count, attached, hidden = 0
        for _, k in ipairs(keys) do
            if labels[k] then
                count, attached = count + 1, reasons[k]
            elseif active[k] then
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
        elseif not key then reason = "unmapped NPC"
        else reason = "plate found, owner unavailable" end
    end
    return string.format("%s · NPC plates %s · always show %s", reason or "target a shipmaster",
        option("nameplateShowFriendlyNpcs"), option("nameplateShowAll"))
end
