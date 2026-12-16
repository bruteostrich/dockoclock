local _, ns = ...
local Routes = { ByCreature = {} }
ns.Routes = Routes

local function key(id, side)
    return id .. ":" .. side
end

-- Creature ID -> boarding stop. The two ends of a line are different stops.
-- Unmapped stops still participate in timing collection and sharing.
local attendants = {
    [9559]  = { "boat-bootybay-ratchet", "a" },        -- Grizzlowe, Booty Bay
    [9558]  = { "boat-bootybay-ratchet", "b" },        -- Grimble, Ratchet
    [260405] = { "boat-tanaris-powderfuse", "a" },     -- Wharfmaster Steamfizzle, Steamwheedle Port
    [260359] = { "boat-tanaris-powderfuse", "b" },     -- Sadi, Powderfuse Port
    [276318] = { "boat-stormwind-auberdine", "a" },   -- Idrieth Mossgrove, Stormwind Harbor
    [276316] = { "boat-southshore-auberdine", "a" },  -- Raul Sweete, Southshore
    [256306] = { "airship-zephras-dalaran", "b" },    -- Arcanist Laurain, Dalaran
    [275269] = { "airship-zephras-dalaran", "a" },    -- High Order Dockmaster, Zephras Isle
    [12656] = { "boat-stormwind-auberdine", "b" },    -- Thamarian, Auberdine (three piers)
    [9564]  = { "zeppelin-orgrimmar-undercity", "a" }, -- Frezza, Orgrimmar
    [9566]  = { "zeppelin-orgrimmar-undercity", "b" }, -- Zapetta, Undercity
    [12136] = { "zeppelin-orgrimmar-gromgol", "a" },   -- Snurk Bucksquick, Orgrimmar
    [3149]  = { "zeppelin-orgrimmar-gromgol", "b" },   -- Nez'raz, Grom'gol
    [3150]  = { "zeppelin-undercity-gromgol", "a" },   -- Hin Denburg, Undercity
    [12137] = { "zeppelin-undercity-gromgol", "b" },   -- Squibby Overspeck, Grom'gol
}

local boards = {}
for creatureID, stop in pairs(attendants) do
    Routes.ByCreature[creatureID] = key(stop[1], stop[2])
    boards[creatureID] = { Routes.ByCreature[creatureID] }
end

-- Thamarian's overview and the individual pier boards use the same stops.
Routes.Auberdine = {
    south = key("boat-auberdine-menethil", "a"),
    west = Routes.ByCreature[12656],
    north = key("boat-auberdine-ruttheran", "a"),
}
local piers = Routes.Auberdine
boards[12656] = { piers.south, piers.west, piers.north } -- bottom to top

function Routes.BoardKeys(creatureID)
    return boards[creatureID]
end

function Routes.Attendant(creatureID)
    local stop = attendants[creatureID]
    if stop then return stop[1], stop[2] end
end

-- The opening and the volume use the same distance to the attendant.
-- Several attendants stand away from the route reference point (QuestieDB
-- Forever spawn locations). Keep vessel and route measurements unchanged.
local positions = {
    [Routes.ByCreature[9559]]   = { map = 0, x = -14289.18, y = 556.60 },
    [Routes.ByCreature[9558]]   = { map = 1, x = -996.09,   y = -3815.80 },
    [Routes.ByCreature[260359]] = { map = 0, x = -8213.64,  y = -5759.06 },
    [Routes.ByCreature[276318]] = { map = 0, x = -8625.16,  y = 1271.52, approach = true },
    [Routes.ByCreature[276316]] = { map = 0, x = -1062.19,  y = -555.41, approach = true },
    -- Approximate NPC positions from QuestieDB and the dock map bounds.
    [Routes.ByCreature[256306]] = { map = 0, x = 529.1, y = 419.1 },
    [Routes.ByCreature[275269]] = { map = 2991, x = 1869.4, y = 576.7 },
}
local thamarian = { map = 1, x = 6494.53, y = 801.78, approach = true }
for _, k in ipairs(boards[12656]) do positions[k] = thamarian end

-- Keep the normal pier radius for boarding. Also check distant attendants
-- on the approach from town, up to 151 yards from the ship in Auberdine.
Routes.ENTER, Routes.EXIT = 100, 115
Routes.SEARCH = Routes.EXIT
local offsets = {}
for _, path in pairs(ns.Paths) do
    for _, pier in ipairs(path.stops) do
        local k = key(pier.id, pier.side)
        positions[k] = positions[k] or pier
        local npc = positions[k]
        if npc.approach and npc.map == pier.map then
            offsets[k] = math.ceil(math.sqrt((pier.x - npc.x)^2 + (pier.y - npc.y)^2))
            Routes.SEARCH = math.max(Routes.SEARCH, Routes.EXIT + offsets[k])
        end
    end
end

local function coordinate(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and math.abs(value) < math.huge
end

function Routes.PlayerPosition()
    if not UnitPosition then return end
    local ok, x, y, _, map = pcall(UnitPosition, "player")
    if ok and coordinate(x) and coordinate(y) and coordinate(map) then return x, y, map end
end

function Routes.AttendantDistance(k)
    local point = positions[k]
    if not point then return end
    local x, y, map = Routes.PlayerPosition()
    if map == point.map then
        local yards = math.sqrt((x - point.x)^2 + (y - point.y)^2)
        if yards < math.huge then return yards end
    end
end

local function populated(value)
    return type(value) == "string" and value:find("%S") ~= nil
end

-- Only index directions offered by the provider. On a circuit, the destination
-- is the immediate next pier, not the final point in a formatted itinerary.
function Routes.Index(services)
    local index = {}
    for _, service in ipairs(services) do
        if type(service) == "table" and (service.kind == "boat" or service.kind == "zeppelin"
            or (service.kind == "airship" and service.id == "airship-zephras-dalaran"))
            and populated(service.id) and populated(service.from) and populated(service.to) then
            index[key(service.id, "a")] = { kind = service.kind, destination = service.to }
            if service.oneWay == false then
                -- Voyager names the island stop after Valanaar Skydocks.
                local from = service.id == "airship-zephras-dalaran" and "Zephras Isle" or service.from
                index[key(service.id, "b")] = { kind = service.kind, destination = from }
            end
        end
    end
    return index
end

local function inRange(k, yards, limit)
    if yards <= limit then return true end
    if offsets[k] and yards <= limit + offsets[k] then
        local distance = Routes.AttendantDistance(k)
        -- Voyager can still locate the pier when player coordinates are
        -- restricted. A matching visible plate is required in either case.
        return not distance or distance <= limit
    end
    return false
end

function Routes.Nearby(index, rows, previous)
    local active = {}
    for _, row in ipairs(rows) do
        -- Voyager 1.0.3 marks an active ride cyan. Its distance may then refer
        -- to the far pier, while its side still describes the origin.
        if type(row) == "table" and row.statusColor ~= "cyan" and populated(row.id)
            and (row.side == "a" or row.side == "b") then
            local k = key(row.id, row.side)
            local stop, yards = index[k], row.distanceYards
            if stop and row.kind == stop.kind and type(yards) == "number"
                and yards >= 0 and inRange(k, yards, previous[k] and Routes.EXIT or Routes.ENTER) then
                active[k] = { id = row.id, side = row.side, destination = stop.destination,
                    distanceYards = yards }
            end
        end
    end
    return active
end
