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
    [12657] = { "boat-menethil-southshore", "a" },    -- Don Pompa, Menethil Harbor
    [12658] = { "boat-menethil-theramore", "a" },     -- Adam Lind, Menethil Harbor
    [12716] = { "boat-menethil-theramore", "b" },     -- Decedra Willham, Theramore
    [3700]  = { "boat-feathermoon", "a" },            -- Jadenvis Seawatcher, Feathermoon Stronghold
    [14637] = { "boat-feathermoon", "b" },            -- Zorbin Fandazzle, The Forgotten Coast
    [256306] = { "airship-zephras-dalaran", "b" },    -- Arcanist Laurain, Dalaran
    [275269] = { "airship-zephras-dalaran", "a" },    -- High Order Dockmaster, Zephras Isle
    [275270] = { "airship-zephras-mulgore", "a" },    -- Windshapers Dockmaster, Zephras Isle
    [262502] = { "airship-zephras-mulgore", "b" },    -- Brix Xizzix, Skywatcher Plateau
    [12656] = { "boat-stormwind-auberdine", "b" },    -- Thamarian, Auberdine (three piers)
    [10118] = { "boat-auberdine-ruttheran", "b" },    -- Nessa Shadowsong, Rut'theran Village
    [9564]  = { "zeppelin-orgrimmar-undercity", "a" }, -- Frezza, Orgrimmar
    [9566]  = { "zeppelin-orgrimmar-undercity", "b" }, -- Zapetta, Undercity
    [12136] = { "zeppelin-orgrimmar-gromgol", "a" },   -- Snurk Bucksquick, Orgrimmar
    [3149]  = { "zeppelin-orgrimmar-gromgol", "b" },   -- Nez'raz, Grom'gol
    [3150]  = { "zeppelin-undercity-gromgol", "a" },   -- Hin Denburg, Undercity
    [12137] = { "zeppelin-undercity-gromgol", "b" },   -- Squibby Overspeck, Grom'gol
    [4081]  = { "tram-entrance", "b" },              -- Lomac Gearstrip, Ironforge
    [12997] = { "tram-platform", "b" },              -- Monty, Ironforge end
    [13018] = { "tram-platform", "a" },              -- Nipsy, Stormwind end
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

-- Darkshore NPC 6086. North and south are the QuestieDB pair midpoints.
-- West is a player reading beside the Stormwind ship's guard, 17 Dec 2026.
-- The separate junction Sentinel is about 91 yards inland from that guard.
Routes.SentinelPosts = {
    north = { x = 6575.31, y = 769.69, map = 1 },
    south = { x = 6430.78, y = 815.54, map = 1 },
    west  = { x = 6535.00, y = 916.40, map = 1 },
    junction = { x = 6510.25, y = 829.29, map = 1 },
}

function Routes.BoardKeys(creatureID)
    return boards[creatureID]
end

function Routes.Attendant(creatureID)
    local stop = attendants[creatureID]
    if stop then return stop[1], stop[2] end
end

-- A captain travels the full circuit and has no fixed shore position.
-- Map only confirmed passenger NPCs, never a range of adjacent IDs.
Routes.Captains = {
    [280528] = "path-11167", -- Captain Undertow, Menethil Harbor / Southshore / Auberdine
    [280602] = "path-293", -- Auberdine / Rut'theran Village, Forever PTR
    [280604] = "path-11616", -- Captain Mistshade, Auberdine / Stormwind Harbor
}

-- The camera needs the actual attendant, even where a pier position is
-- good enough for volume and approach detection.
local spawns = {
    [4081]   = { map = 0, x = -4842.96, y = -1283.47 },
    [9559]   = { map = 0, x = -14289.18, y = 556.60 },
    [9558]   = { map = 1, x = -996.09,   y = -3815.80 },
    [260359] = { map = 0, x = -8213.64,  y = -5759.06 },
    [276318] = { map = 0, x = -8625.16,  y = 1271.52, approach = true },
    [276316] = { map = 0, x = -1062.19,  y = -555.41, approach = true },
    [12657]  = { map = 0, x = -3720.63,  y = -596.35, approach = true },
    [12658]  = { map = 0, x = -3906.40,  y = -609.17, approach = true },
    [12716]  = { map = 1, x = -4003.48,  y = -4717.20, approach = true },
    [3700]   = { map = 1, x = -4316.84,  y = 3292.65, approach = true },
    [14637]  = { map = 1, x = -4378.46,  y = 2327.37, approach = true },
    [12656]  = { map = 1, x = 6494.53,   y = 801.78, approach = true },
    [10118]  = { map = 1, x = 8694.07,   y = 950.01, approach = true },
    -- Approximate NPC positions from QuestieDB and the dock map bounds.
    [256306] = { map = 0, x = 529.1, y = 419.1 },
    [275269] = { map = 2991, x = 1869.4, y = 576.7 },
    [275270] = { map = 2991, x = 1974.3, y = 1001.6 },
    [262502] = { map = 1, x = -785.3, y = 369.3 },
}

function Routes.AttendantPosition(creatureID)
    if issecretvalue and issecretvalue(creatureID) then return end
    return spawns[creatureID]
end

local positions = {}
for id, point in pairs(spawns) do
    for _, k in ipairs(boards[id]) do positions[k] = point end
end

-- Keep the normal pier radius for boarding. Also check distant attendants
-- on the approach from town. Nessa stands about 177 yards from the ship.
Routes.ENTER, Routes.EXIT = 100, 115
-- Screen ranges by departure stop. An attendant can provide a second
-- approach point, or the screen can stay tied to the pier alone.
local screenRanges = {
    [Routes.ByCreature[276316]] = { enter = 115, attendant = true }, -- Southshore to Auberdine
    [Routes.ByCreature[12657]] = { enter = Routes.ENTER * 1.85, attendant = true }, -- Menethil to Southshore
    [Routes.ByCreature[12658]] = { enter = 220 }, -- Menethil to Theramore
    [Routes.ByCreature[12716]] = { enter = Routes.ENTER * 2, attendant = true }, -- Theramore to Menethil
    -- Voyager's island pier waypoint, about 13 yards inland from the ferry.
    -- Only this point controls the Feathermoon screen countdown.
    [Routes.ByCreature[3700]] = { enter = 150, point = { map = 1, x = -4209.4, y = 3290.6 } },
    [Routes.ByCreature[14637]] = { enter = Routes.ENTER, pierOnly = true }, -- The Forgotten Coast
    [Routes.ByCreature[9566]] = { enter = 160 }, -- Undercity to Orgrimmar
    [Routes.ByCreature[3150]] = { enter = 160 }, -- Undercity to Grom'gol
    [Routes.ByCreature[9564]] = { enter = 280 }, -- Orgrimmar to Undercity
    [Routes.ByCreature[12136]] = { enter = 280 }, -- Orgrimmar to Grom'gol
}
local screenBuffer = Routes.EXIT - Routes.ENTER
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
        local range = screenRanges[k]
        if range then
            local extra = range.attendant and offsets[k] or 0
            if range.point then
                extra = math.ceil(math.sqrt((pier.x - range.point.x)^2 + (pier.y - range.point.y)^2))
            end
            Routes.SEARCH = math.max(Routes.SEARCH, range.enter + screenBuffer + extra)
        end
    end
end

-- Use the host creature for the whole stack, including custom rows. At
-- Steamwheedle and the zeppelin towers the stop's x/y already match the
-- attendant's spawn. dockX/dockY there are the vessel, not the attendant.
function Routes.BillboardPosition(creatureID)
    return positions[Routes.ByCreature[creatureID]]
end

local function coordinate(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and math.abs(value) < math.huge
end

local function unitPosition(unit)
    if not UnitPosition then return end
    local ok, x, y, _, map = pcall(UnitPosition, unit)
    if ok and coordinate(x) and coordinate(y) and coordinate(map) then return x, y, map end
end

function Routes.PlayerPosition()
    return unitPosition("player")
end

-- Non-party NPC positions are usually unavailable on Forever. A missing
-- or restricted reading is never interpreted as the player's coordinates.
function Routes.SentinelPosition(unit)
    local x, y, map = unitPosition(unit)
    if x then return { x = x, y = y, map = map, source = "npc" } end
end

function Routes.ValidPosition(point)
    return type(point) == "table" and coordinate(point.map) and point.map >= 0
        and coordinate(point.x) and coordinate(point.y)
end

function Routes.NearPost(point, post, radius)
    if not post or not Routes.ValidPosition(point) or point.map ~= post.map then return false end
    return (point.x - post.x)^2 + (point.y - post.y)^2 <= radius^2
end

-- The junction guard shares the pier guards' creature ID. Include that
-- post in the comparison even when nobody has bound a west board.
local postOrder = { "junction", "west", "north", "south" }
function Routes.ClosestSentinelPost(point, skipJunction)
    if not point or point.map ~= 1 then return end
    local nearest, best
    for i = skipJunction and 2 or 1, #postOrder do
        local pier = postOrder[i]
        local post = Routes.SentinelPosts[pier]
        local d2 = (point.x - post.x)^2 + (point.y - post.y)^2
        if d2 <= Routes.EXIT^2 and (not best or d2 < best) then
            nearest, best = pier, d2
        end
    end
    return nearest, best
end

function Routes.AttendantDistance(k, x, y, map)
    local point = positions[k]
    if not point then return end
    if not map then x, y, map = Routes.PlayerPosition() end
    if map == point.map then
        local yards = math.sqrt((x - point.x)^2 + (y - point.y)^2)
        if yards < math.huge then return yards end
    end
end

-- The city pins control the screen boards. Keep Lomac's own position
-- for his plate and audio, even when both copies are showing.
Routes.StormwindTram = key("tram-entrance", "a")
Routes.IronforgeTram = Routes.ByCreature[4081]
local stormwind = { ui = 1453, u = 0.6625, v = 0.3428, radius = 50,
    fallback = { map = 0, x = -8390.83, y = 571.82 } }
local ironforge = { ui = 1455, u = 0.7345, v = 0.5045, radius = 30,
    fallback = { map = 0, x = -4835.417677246094, y = -1294.305521789551 } }

local function tramEntrance(pin)
    if not C_Map.GetWorldPosFromMapPos then return end
    local map, point = C_Map.GetWorldPosFromMapPos(pin.ui, CreateVector2D(pin.u, pin.v))
    if not coordinate(map) or map ~= 0 or not point then return end
    local x, y = point:GetXY()
    if coordinate(x) and coordinate(y) then return { map = map, x = x, y = y } end
end

local function nearEntrance(pin, x, y)
    if not pin.point and CreateVector2D and C_Map then
        local ok, point = pcall(tramEntrance, pin)
        if ok then pin.point = point end
    end
    local point = pin.point or pin.fallback
    if pin == stormwind then positions[Routes.StormwindTram] = point end
    return (x - point.x)^2 + (y - point.y)^2 <= pin.radius^2
end

-- The rails run along the instance's Y axis. Use the same station limits
-- for the screen clock and ride sampling, including the ends of the cars.
function Routes.TramStation(y)
    if not coordinate(y) then return end
    if math.abs(y - 9) <= 80 then return "if" end
    if math.abs(y - 2492) <= 80 then return "sw" end
end

-- Monty and Nipsy have unique nameplates. Both remain eligible even if
-- the client cannot tell us which station to put on screen.
function Routes.TramArea(x, y, map)
    if not map and GetInstanceInfo then
        local ok, _, _, _, _, _, _, _, instance = pcall(GetInstanceInfo)
        if ok and coordinate(instance) then map = instance end
    end
    if not map then return true, true end -- Only the NPC ID is available.
    if map == 369 then
        local station = Routes.TramStation(y)
        if station == "if" then return false, true, Routes.ByCreature[12997] end
        if station == "sw" then return false, true, Routes.ByCreature[13018] end
        return false, true
    end
    if map == 0 then
        if not x then return true, false end
        local lomac = Routes.AttendantDistance(Routes.IronforgeTram, x, y, map) <= Routes.EXIT
        local screen
        if nearEntrance(ironforge, x, y) then screen = Routes.IronforgeTram
        elseif nearEntrance(stormwind, x, y) then screen = Routes.StormwindTram end
        return lomac, false, screen
    end
    return false, false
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
            or (service.kind == "airship" and (service.id == "airship-zephras-dalaran"
                or service.id == "airship-zephras-mulgore")))
            and populated(service.id) and populated(service.from) and populated(service.to) then
            index[key(service.id, "a")] = { kind = service.kind, destination = service.to }
            if service.oneWay == false then
                -- Voyager names the island stop after Valanaar Skydocks.
                local from = service.kind == "airship" and "Zephras Isle" or service.from
                index[key(service.id, "b")] = { kind = service.kind, destination = from }
            end
        end
    end
    return index
end

local function inRange(k, yards, limit, requirePosition)
    if yards <= limit then return true end
    if offsets[k] and yards <= limit + offsets[k] then
        local distance = Routes.AttendantDistance(k)
        -- Only the normal dock check allows an approximate attendant
        -- range when Voyager knows the pier but WoW hides our position.
        if not distance then return not requirePosition end
        return distance <= limit
    end
    return false
end

-- Both readers use the same timing row as the player approaches the pier.
-- An early screen appearance must not count as entering nameplate range.
local function addNearby(active, previous, k, stop, id, side, yards, x, y, map)
    local prior = previous[k]
    local limit = prior and not prior.screenOnly and Routes.EXIT or Routes.ENTER
    local atDock = inRange(k, yards, limit)
    local range = screenRanges[k]
    local onScreen = atDock
    if range then
        local radius = range.enter + (prior and not prior.dockOnly and screenBuffer or 0)
        local point = range.point
        if point then
            -- Voyager reports distance to the vessel. Measure from the
            -- pier independently, even while the attendant is in range.
            onScreen = map == point.map and (x - point.x)^2 + (y - point.y)^2 <= radius^2
        elseif range.pierOnly then
            onScreen = yards <= radius
        elseif not atDock then
            onScreen = yards <= radius or (range.attendant and inRange(k, yards, radius, true))
        end
    end
    if not atDock and not onScreen then return end
    active[k] = { id = id, side = side, destination = stop.destination,
        distanceYards = yards, screenOnly = not atDock, dockOnly = not onScreen }
end

function Routes.PlayerFaction()
    if not UnitFactionGroup then return end
    local ok, faction = pcall(UnitFactionGroup, "player")
    if not ok or (issecretvalue and issecretvalue(faction)) then return end
    if faction == "Alliance" or faction == "Horde" then return faction end
end

function Routes.Nearby(index, rows, previous, x, y, map)
    local active, supplied = {}, {}
    if not map then x, y, map = Routes.PlayerPosition() end
    for _, row in ipairs(rows or {}) do
        -- Voyager 1.0.3 marks an active ride cyan. Its distance may then refer
        -- to the far pier, while its side still describes the origin.
        if type(row) == "table" and populated(row.id) then supplied[row.id] = true end
        if type(row) == "table" and row.statusColor ~= "cyan" and populated(row.id)
            and (row.side == "a" or row.side == "b") then
            local k = key(row.id, row.side)
            local stop, yards = index[k], row.distanceYards
            if stop and row.kind == stop.kind and type(yards) == "number" and yards >= 0 then
                addNearby(active, previous, k, stop, row.id, row.side, yards, x, y, map)
            end
        end
    end
    -- Standalone scans every stop. Voyager's local list omits the other
    -- faction, so only fill in missing services it advertises in its index.
    -- An explicit row (including a ride or an out-of-range pier) always wins.
    if not map then return active end
    local mine = rows and Routes.PlayerFaction()
    for _, path in pairs(ns.Paths) do
        if not rows or (path.faction and path.faction ~= mine) then
            for _, pier in ipairs(path.stops) do
                if pier.map == map and not supplied[pier.id] then
                    local k = key(pier.id, pier.side)
                    local center = path.kind == "airship" and positions[k] or pier
                    local d2 = (x - center.x)^2 + (y - center.y)^2
                    if index[k] and d2 <= Routes.SEARCH^2 then
                        addNearby(active, previous, k, index[k], pier.id, pier.side, math.sqrt(d2), x, y, map)
                    end
                end
            end
        end
    end
    return active
end
