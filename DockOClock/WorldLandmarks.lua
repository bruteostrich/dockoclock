local addonName, ns = ...
local Landmarks, Camera = {}, ns.WorldCamera
ns.WorldLandmarks = Landmarks

local number = Camera.Number
local provider, npc, maps
local selected, reason
local cache = {}

function Landmarks.Reset()
    selected, reason, cache = nil, nil, {}
    if not npc then provider = nil end
end

-- QuestieDB Forever supplies the two ZoneDB maps as Lua source. Read only
-- numeric assignments, in base then override order, without executing it.
local function readMaps(source, result)
    if type(source) ~= "string" then return end
    for area, map in source:gmatch("\n%s*%[(%d+)%]%s*=%s*(%d+)%s*,") do
        result[tonumber(area)] = tonumber(map)
    end
end

local function connect()
    local lib = provider(6, addonName)
    if not lib or not lib.Npc or type(lib.Npc.spawns) ~= "function" then return end
    local zones = lib.Support.Get("ZoneDB").private
    local result = {}
    readMaps(zones.areaIdToUiMapId, result)
    readMaps(zones.areaIdToUiMapIdOverride, result)
    if next(result) then npc, maps = lib.Npc, result end
end

local function ensureProvider()
    if provider ~= GetLibQuestieDB then
        Landmarks.Reset()
        provider, npc, maps = GetLibQuestieDB, nil, nil
        if type(provider) == "function" then pcall(connect) end
    end
end

-- UnitPosition and GetWorldPosFromMapPos both return north, west in yards.
-- For camera caching, false rejects a record and nil allows a later retry.
local function worldPoint(uiMap, point, continent)
    if type(point) ~= "table" then return false end
    local u, v = point[1], point[2]
    if point[3] ~= nil or not number(u) or not number(v)
        or u < 0 or u > 100 or v < 0 or v > 100 then return false end
    local map, pos = C_Map.GetWorldPosFromMapPos(uiMap, CreateVector2D(u/100, v/100))
    if not number(map) or not pos then return end
    if map ~= continent then return map end
    local x, y = pos:GetXY()
    if not number(x) or not number(y) then return end
    return map, x, y
end

-- A placement is a one-time search relative to the player. Scan all spawns
-- of the targeted NPC, independent of the camera's unique landmark cache.
function Landmarks.NearestSpawn(id, player)
    if not number(id) or id <= 0 or type(player) ~= "table" or not number(player.x)
        or not number(player.y) or not number(player.map) then return end
    ensureProvider()
    if not npc or not C_Map or not C_Map.GetWorldPosFromMapPos or not CreateVector2D then return end
    local ok, spawns = pcall(npc.spawns, id)
    if not ok or type(spawns) ~= "table" then return end
    local found, best = nil, 10^2
    for area, points in pairs(spawns) do
        local uiMap = maps[area]
        if uiMap and uiMap > 0 and type(points) == "table" then
            for _, point in pairs(points) do
                local valid, map, x, y = pcall(worldPoint, uiMap, point, player.map)
                if valid and map == player.map then
                    local range2 = (x-player.x)^2 + (y-player.y)^2
                    if range2 <= best then
                        best = range2
                        found = { x=x, y=y, map=map, source="questie" }
                    end
                end
            end
        end
    end
    return found
end

-- Match a plate to one unambiguous stationary spawn near the saved board.
local function locate(id, sign)
    local paths = npc.waypoints(id)
    if paths and next(paths) then return false end
    local spawns = npc.spawns(id)
    if not spawns then return false end
    local found, count = nil, 0
    for area, points in pairs(spawns) do
        local uiMap = maps[area]
        if not uiMap or uiMap <= 0 then return false end
        count = count + #points
        if count > 32 then return false end -- avoid scanning mass spawns
        for _, point in ipairs(points) do
            local map, x, y = worldPoint(uiMap, point, sign.map)
            if not map then return map end
            if map == sign.map then
                local range2 = (x-sign.x)^2 + (y-sign.y)^2
                if range2 <= 100^2 then
                    if found then return false end
                    found = { x = x, y = y, range2 = range2 }
                end
            end
        end
    end
    if not found or found.range2 > 65^2 then return false end
    return found
end

local function measure(point, view, observedPoint)
    local px, py = observedPoint(point, view)
    if not px then return false end
    point.u = (px-view.left-view.w/2)/view.focal
    point.v = (py-view.bottom-view.h/2)/view.focal
    return true
end

local function leftToRight(a, b)
    if a.u == b.u then return a.id < b.id end
    return a.u < b.u
end

-- Keep a working trio through changes in the surrounding crowd. On
-- acquisition, sample across the viewport and test at most 35 triples.
local function choose(points, view)
    local n = #points
    if n < 3 then return end
    table.sort(points, leftToRight)
    if n > 7 then
        for i = 1, 7 do points[i] = points[1 + math.floor((i-1)*(n-1)/6)] end
        n = 7
    end
    local best, score
    for i = 1, n-2 do
        for j = i+1, n-1 do
            for k = j+1, n do
                local a,b,c = points[i], points[j], points[k]
                local _, _, quality = Camera.SolveThree(view, a,b,c)
                if quality and (not score or quality > score) then
                    best, score = {a,b,c}, quality
                end
            end
        end
    end
    return best
end

-- Once per world poll, look up only IDs that could supply a screen point.
-- Cache geographic matches for this placement, never the screen positions.
function Landmarks.Refresh(sign, view, units, observedPoint, learned)
    ensureProvider()
    if not npc or type(npc.waypoints) ~= "function" then
        selected, reason = nil, "QuestieDB unavailable"
        return
    end
    local seen = {}
    for guid, unit in pairs(units) do
        seen[unit.id] = seen[unit.id] and true or guid
    end
    if selected then
        for _, point in ipairs(selected) do
            if seen[point.id] ~= point.guid then selected = nil; break end
            point.unit = units[point.guid].unit
        end
        if selected then return end
    end
    local points, failed = {}, 0
    for guid, unit in pairs(units) do
        local id = unit.id
        local known = learned and learned[guid]
        if seen[id] == guid and known ~= false then
            local position = cache[id]
            if position == nil then
                local ok, match = pcall(locate, id, sign)
                if ok then position, cache[id] = match, match end
                if position == nil then failed = failed + 1 end
            end
            if position then
                local point = { guid=guid, id=id, unit=unit.unit, x=position.x, y=position.y }
                if known then point.height = known.z + known.height - view.z end
                if measure(point, view, observedPoint) then points[#points+1] = point end
            end
        end
    end
    selected = choose(points, view)
    if selected then
        reason = string.format("live QuestieDB trio %d, %d, %d", selected[1].id, selected[2].id, selected[3].id)
    elseif #points < 3 then
        reason = string.format("QuestieDB %d/3 usable plates", #points)
        if failed > 0 then reason = reason .. " · failed lookups " .. failed end
    else
        reason = "QuestieDB no consistent trio"
    end
end

function Landmarks.Track(view, observedPoint)
    if not selected then return end
    for _, point in ipairs(selected) do
        if not ns.Plates.Stationary(point.unit) or not measure(point, view, observedPoint) then
            selected, reason = nil, "QuestieDB plate lost"
            return
        end
    end
    local yaw, pitch = Camera.SolveThree(view, selected[1], selected[2], selected[3])
    if not yaw then selected, reason = nil, "QuestieDB no consistent trio" end
    return yaw, pitch
end

function Landmarks.Status()
    return reason, selected ~= nil
end
