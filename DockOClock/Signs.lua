local _, ns = ...
local Signs = {}
ns.Signs = Signs

-- A missing GUID never authorizes a creature-wide sign. A pier sign
-- can follow one visible Sentinel at its post across spawn changes.
local list, settings = {}, nil
local cache, version = {}, 0
local stops

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

-- Every boarding stop, ordered by origin and then destination, so a
-- dock's piers sit next to each other in lists and when stepping.
function Signs.Stops()
    if stops then return stops end
    stops = {}
    for _, path in pairs(ns.Paths) do
        for _, pier in ipairs(path.stops) do
            local key = pier.id .. ":" .. pier.side
            local info = ns.Standalone.Stop(key)
            stops[#stops + 1] = {
                key = key, origin = pier.name, destination = info.destination,
                text = pier.name .. " to " .. info.destination,
            }
        end
    end
    table.sort(stops, function(a, b)
        if a.origin ~= b.origin then return a.origin < b.origin end
        if a.destination ~= b.destination then return a.destination < b.destination end
        return a.key < b.key
    end)
    return stops
end

local function stopIndex(key)
    for i, stop in ipairs(Signs.Stops()) do
        if stop.key == key then return i end
    end
end

function Signs.StopText(key)
    local i = stopIndex(key)
    return i and Signs.Stops()[i].text or "Unknown stop"
end

local function changed()
    cache, version = {}, version + 1
end

-- Display keys are unique per sign and stop. Changing a sign's stop gives
-- it a new key, so the old board is released instead of reused.
local function displayKey(sign)
    return "sign" .. sign.id .. "|" .. sign.stop
end

-- Earlier /sign choices on the two piers have no "pier" field. Recognize
-- their departure without converting them into /bind records.
local pierFor, automatic = {}, {}
for pier, stop in pairs(ns.Routes.Auberdine) do
    -- Each guard needs its own frame even when Thamarian is in view.
    pierFor[stop], automatic[pier] = pier, { "sentinel:" .. pier }
end
local selectedPier, selectedGUID, selectedSign

function Signs.SentinelPier(sign)
    if sign.npc == 6086 and not sign.all then return pierFor[sign.stop] end
end

function Signs.SelectSentinel(pier, guid, sign)
    if selectedPier == pier and selectedGUID == guid and selectedSign == sign then return end
    selectedPier, selectedGUID, selectedSign = pier, guid, sign
    for unit, entry in pairs(cache) do
        if entry.id == 6086 then cache[unit] = nil end
    end
end

function Signs.SentinelChoice()
    return selectedPier, selectedGUID
end

-- The west departure can be bound at the ship or, by explicit placement,
-- on the junction guard. Keep those two physical locations distinct.
local function anchorPost(pier, point)
    local posts = ns.Routes.SentinelPosts
    if ns.Routes.NearPost(point, posts[pier], 10) then return pier end
    if pier == "west" and ns.Routes.NearPost(point, posts.junction, 10) then return "junction" end
end

-- A saved binding to another NPC replaces the automatic sentinel. Keep
-- explicitly wide signs and unrelated custom signs on their original rules.
function Signs.SentinelPost(post, active, guid)
    local pier = post == "junction" and "west" or post
    local key = ns.Routes.Auberdine[pier]
    if not active[key] then return end
    local preferred
    for _, sign in ipairs(list) do
        if sign.pier == pier and sign.npc ~= 6086 then return end
        if sign.npc == 6086 and sign.stop == key then
            if sign.all then return end
            if sign.pier or not preferred then preferred = sign end
        elseif sign.guid == guid and Signs.SentinelPier(sign) then
            -- A guard explicitly picked for another pier cannot stand in here.
            return
        end
    end
    if not preferred and (pier == "west" or settings.hiddenPiers[pier]) then return end
    -- Older builds discarded placements at the west ship. A binding
    -- without coordinates belongs to that pier, never the junction.
    local anchor = preferred and preferred.anchor
    local boundPost = anchor and anchorPost(pier, anchor)
    if post ~= (boundPost or pier) then return end
    -- A distant placement or a stop changed in Settings must not pull
    -- the chosen guard's board toward a different pier.
    return boundPost and anchor or ns.Routes.SentinelPosts[post], preferred, pier
end

local byKey, anchors = {}, {}
-- A captain has one stable board across ports, separate from every shore
-- board. The stop saved in a custom binding only identifies the circuit.
local captainPaths, captainBoards = {}, {}
local function registerCaptain(npc, path)
    captainPaths[npc] = path
    captainBoards[npc] = { "captain:" .. npc }
end

function Signs.Captain(npc)
    if captainBoards[npc] then return captainPaths[npc], captainBoards[npc][1] end
end

local function reindex()
    byKey, anchors = {}, {}
    captainPaths, captainBoards = {}, {}
    for npc, path in pairs(ns.Routes.Captains) do registerCaptain(npc, path) end
    Signs.SelectSentinel()
    for pier, keys in pairs(automatic) do byKey[keys[1]] = ns.Routes.Auberdine[pier] end
    for _, sign in ipairs(list) do
        -- Editing a binding to show another stop makes it a custom sign.
        -- Also repair older saves where a previous edit left a stale tag.
        if sign.pier ~= nil and ns.Routes.Auberdine[sign.pier] ~= sign.stop then sign.pier = nil end
        if sign.all or not ns.Routes.ValidPosition(sign.anchor) then sign.anchor = nil end
        if sign.captain and sign.all then
            registerCaptain(sign.npc, ns.Standalone.Stop(sign.stop).path)
        else
            local key = displayKey(sign)
            byKey[key], anchors[key] = sign.stop, sign.anchor
        end
    end
    changed()
end

function Signs.Init(db)
    settings = db
    if type(db.hiddenPiers) ~= "table" then db.hiddenPiers = {} end
    if type(db.signs) ~= "table" then db.signs = {} end
    list = db.signs
    if type(db.signSeq) ~= "number" then db.signSeq = 0 end
    local removed = 0
    -- Older builds didn't save the target for a default sign. There is
    -- no safe way to pick that individual from other NPCs with the same ID.
    for i = #list, 1, -1 do
        local sign = list[i]
        if type(sign) ~= "table" or type(sign.npc) ~= "number" or not ns.Standalone.Stop(sign.stop) then
            table.remove(list, i)
        elseif sign.all ~= true and (type(sign.guid) ~= "string" or sign.guid == "") then
            table.remove(list, i)
            removed = removed + 1
        else
            if type(sign.id) == "number" then db.signSeq = math.max(db.signSeq, sign.id) end
            if sign.all == true then sign.guid, sign.pier = nil, nil end
        end
    end
    for _, sign in ipairs(list) do
        if type(sign.id) ~= "number" then
            db.signSeq = db.signSeq + 1
            sign.id = db.signSeq
        end
    end
    -- Earlier versions kept three Auberdine Sentinel picks by pier.
    if type(db.sentinels) == "table" then
        for _, pier in ipairs({ "south", "west", "north" }) do
            local guid = db.sentinels[pier]
            local key = ns.Routes.Auberdine[pier]
            if type(guid) == "string" and guid ~= "" and key then
                db.signSeq = db.signSeq + 1
                list[#list + 1] = { id = db.signSeq, npc = 6086, guid = guid, stop = key,
                    pier = pier, name = "Auberdine Sentinel", zone = "Darkshore" }
            end
        end
    end
    db.sentinels = nil
    reindex()
    return removed
end

function Signs.List()
    return list
end

function Signs.Version()
    return version
end

-- The live stop that a sign's board shows.
function Signs.StopOf(key)
    if type(key) ~= "string" then return end
    return byKey[key] or byKey[key:match("^(sign.-)@") or ""]
end

-- Only consider signs already matched to this nameplate. A single NPC
-- can carry several rows, but they should all scale from the same point.
function Signs.BoardPosition(keys, player)
    if not player then return end
    local fallback
    for _, key in ipairs(keys) do
        local anchor = anchors[key]
        if anchor and ns.Routes.NearPost(anchor, player, ns.Routes.EXIT) then
            if anchor.source == "questie" then return anchor end
            fallback = fallback or anchor
        end
    end
    return fallback
end

-- QuestieDB Forever lists one stationary Myizz Luckycatch at 27.46, 77.11
-- in Booty Bay. Recognize that same NPC after a login or layer change.
-- Only verified single-spawn NPCs belong here, never guards or patrols.
local uniqueMap = { [2834] = 1434 }
local function atUniqueSpawn(id)
    local map = uniqueMap[id]
    if not map or not C_Map or not C_Map.GetBestMapForUnit then return false end
    local ok, here = pcall(C_Map.GetBestMapForUnit, "player")
    return ok and not secret(here) and here == map
end

local function covers(sign, id, guid, unique)
    if sign.npc ~= id then return false end
    if sign.all == true then return true end
    if not sign.guid or not guid then return false end
    if selectedPier and Signs.SentinelPier(sign) == selectedPier then
        return sign == selectedSign and guid == selectedGUID
    end
    return sign.guid == guid or (unique and not sign.pier)
end

-- One board per stop on this nameplate. Keep overlapping records for
-- removal, but prefer a built-in board, then a specific sign, then "all".
function Signs.Keys(id, guid, base, unit)
    base = captainBoards[id] or base
    if id == 6086 and selectedPier and guid and guid == selectedGUID and not selectedSign then
        base = automatic[selectedPier]
    end
    if type(id) ~= "number" or #list == 0 then return base end
    unit = unit or ""
    -- Cache one owner per token, including when a token moves to a twin.
    local entry, unique = cache[unit], atUniqueSpawn(id)
    if entry and entry.id == id and entry.guid == guid and entry.base == base
        and entry.unique == unique then return entry.keys end
    local keys, slots
    for _, sign in ipairs(list) do
        if not sign.captain and covers(sign, id, guid, unique) then
            if not keys then
                keys, slots = {}, {}
                if base then
                    for i, key in ipairs(base) do keys[i], slots[byKey[key] or key] = key, i end
                end
            end
            local slot = slots[sign.stop]
            if not slot then
                slots[sign.stop] = #keys + 1
                keys[#keys + 1] = displayKey(sign) .. (sign.all == true and ("@" .. unit) or "")
            elseif sign.all ~= true and keys[slot]:find("@", 1, true) then
                -- Only an "all" key has a nameplate suffix.
                keys[slot] = displayKey(sign)
            end
        end
    end
    if keys and base and #keys == #base then keys = base end
    cache[unit] = { id = id, guid = guid, base = base, unique = unique, keys = keys or base }
    return keys or base
end

-- Signs that match this exact unit, for diagnostics and removal.
function Signs.ForUnit(id, guid)
    local found, unique = {}, atUniqueSpawn(id)
    for i, sign in ipairs(list) do
        if covers(sign, id, guid, unique) then found[#found + 1] = i end
    end
    return found
end

-- Distinct stops that some sign shows, for timing away from the dock.
function Signs.StopKeys()
    local seen, keys = {}, {}
    for _, sign in ipairs(list) do
        if not sign.captain and not seen[sign.stop] then
            seen[sign.stop] = true
            keys[#keys + 1] = sign.stop
        end
    end
    return keys
end

-- Build board rows for signed stops that the dock reader did not return.
-- These use the saved route timing, the same as the station board.
function Signs.SavedRow(key, previous, now, server)
    local info = ns.Standalone.Stop(key)
    local row = { destination = info.destination }
    local record = ns.Standalone.Record(info.path)
    if record then
        ns.Standalone.Apply(row, key, previous, now, server, record)
    else
        row.state = ns.Timing.Evaluate(nil, now, key)
    end
    return row
end

function Signs.Remote(active, previous, now, server)
    local rows = {}
    for _, key in ipairs(Signs.StopKeys()) do
        if not active[key] then rows[key] = Signs.SavedRow(key, previous[key], now, server) end
    end
    return rows
end

-- Pick a stop from what the player typed. Empty means the nearest stop
-- the player is standing at. A number is a position in /doclock stops.
function Signs.FindStop(query, active)
    query = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local all = Signs.Stops()
    if query == "" then
        local best, yards
        for key, row in pairs(active or {}) do
            local d = type(row.distanceYards) == "number" and row.distanceYards or math.huge
            if ns.Standalone.Stop(key) and (not best or d < yards or (d == yards and key < best)) then
                best, yards = key, d
            end
        end
        if best then return best end
        return nil, "You are not at a dock. Name a stop, for example /doclock sign ratchet, or see /doclock stops."
    end
    local n = tonumber(query)
    if n then
        if all[n] then return all[n].key end
        return nil, "There is no stop " .. query .. ". See /doclock stops."
    end
    local plain = function(s) return s:lower():gsub("[’']", "") end
    local q = plain(query)
    local matches, exact = {}, {}
    for _, stop in ipairs(all) do
        -- An exact destination wins over partial matches.
        if plain(stop.destination) == q then exact[#exact + 1] = stop end
        if plain(stop.text):find(q, 1, true) then matches[#matches + 1] = stop end
    end
    if #exact > 0 then matches = exact end
    if #matches == 1 then return matches[1].key end
    if #matches == 0 then return nil, "No stop matches \"" .. query .. "\". See /doclock stops." end
    local names = {}
    for i = 1, math.min(#matches, 6) do
        names[i] = stopIndex(matches[i].key) .. ". " .. matches[i].text
    end
    return nil, "Several stops match. Use the number: " .. table.concat(names, ", ")
end

function Signs.RouteText(sign)
    if not sign.captain then return Signs.StopText(sign.stop) end
    local path = ns.Paths[ns.Standalone.Stop(sign.stop).path]
    local ports = {}
    for i, stop in ipairs(path.stops) do ports[i] = stop.name end
    return table.concat(ports, " / ")
end

local function describe(sign)
    local who = sign.name or ("NPC " .. sign.npc)
    if sign.captain then return who .. " (captain, NPC " .. sign.npc .. ") follows " .. Signs.RouteText(sign) end
    local pier = Signs.SentinelPier(sign)
    if pier then
        who = who .. " · one guard at the " .. pier .. " pier"
    else
        who = who .. (sign.all == true and " (every one)" or " (this one only)")
        if sign.pier then who = who .. " · " .. sign.pier .. " pier" end
    end
    return who .. " shows " .. Signs.StopText(sign.stop)
end
Signs.Describe = describe

-- Use the vessel center, not a shore attendant or the extended screen
-- radius. At a shared pier ask for the stop number if a ship is ambiguous.
function Signs.PlaceCaptain(target, query)
    local npc = target.id
    if not npc then return "Target the ship’s captain first." end
    if ns.Routes.Captains[npc] then return "This captain already has a built-in board." end
    if ns.Routes.BoardKeys(npc) or npc == 6086 then return "Target the captain aboard the ship." end
    local key, problem
    if query ~= "" then
        key, problem = Signs.FindStop(query)
        if not key then return problem end
    else
        local x, y, map = ns.Routes.PlayerPosition()
        for _, path in pairs(ns.Paths) do
            for _, stop in ipairs(path.stops) do
                if x and stop.map == map and (x-stop.dockX)^2 + (y-stop.dockY)^2 <= 35^2 then
                    if key then return "Several ships are nearby. Use /doclock captain <stop number> from /doclock stops." end
                    key = stop.id .. ":" .. stop.side
                end
            end
        end
        if not key then return "Stand aboard while docked or use /doclock captain <stop number> from /doclock stops." end
    end
    for _, sign in ipairs(list) do
        if sign.captain and sign.npc == npc then
            sign.stop = key
            reindex()
            return describe(sign) .. "."
        end
    end
    settings.signSeq = settings.signSeq + 1
    local sign = { id = settings.signSeq, npc = npc, name = target.name, captain = true, all = true, stop = key }
    list[#list + 1] = sign
    reindex()
    return describe(sign) .. ". Remove it with /doclock unsign " .. #list .. "."
end

-- QuestieDB lists spawn points by creature ID. Use the player's position
-- to distinguish nearby copies once, when the sign is placed.
local function capturePosition(id)
    local x, y, map = ns.Routes.PlayerPosition()
    if not x or map < 0 then return end
    local player = {x = x, y = y, map = map, source = "player"}
    if ns.WorldLandmarks and ns.WorldLandmarks.NearestSpawn then
        local ok, point = pcall(ns.WorldLandmarks.NearestSpawn, id, player)
        if ok and point then return point end
    end
    return player
end

local function locationMessage(anchor)
    if not anchor then return "" end
    if anchor.source == "questie" then return " Saved the nearest QuestieDB spawn." end
    return " Saved your position."
end

-- Add or change the sign on the targeted NPC.
function Signs.Place(stop, all, target, pier)
    local id, guid, name, zone = target.id, target.guid, target.name, target.zone
    if not id then return "Target an NPC first." end
    if not ns.Standalone.Stop(stop) then return "Unknown stop. See /doclock stops." end
    if pier and ns.Routes.Auberdine[pier] ~= stop then return "Choose north, west or south." end
    all = all == true and not pier
    if all then
        guid = nil
    elseif type(guid) ~= "string" or guid == "" then
        return "This NPC's individual ID is unavailable. Try again outside combat."
    end
    local binding, unique = nil, atUniqueSpawn(id)
    local post = id == 6086 and not all and pierFor[stop]
    local anchor = not all and capturePosition(id) or nil
    local atPost = post and anchorPost(post, anchor)
    for i, sign in ipairs(list) do
        -- At a verified post, /sign and /bind on the same pair of guards
        -- update one preference, whichever command the player used first.
        if atPost and sign.npc == 6086 and sign.pier == post then pier = post end
        if pier and sign.pier == pier then binding = i end
        if atPost and not binding and not sign.pier and Signs.SentinelPier(sign) == post then
            binding = i
        end
        if not sign.captain and sign.stop == stop and (post and sign.guid == guid or not post and covers(sign, id, guid, unique))
            and sign.npc == id and sign.pier == pier
            and (sign.all == true) == all then
            if anchor then
                sign.anchor = anchor
                reindex()
            end
            return "This NPC already shows " .. Signs.StopText(stop) .. "." .. locationMessage(anchor)
        end
    end
    -- Replace only the prior binding, after validating the new target.
    -- A manual sign for this departure can belong to another NPC.
    settings.signSeq = settings.signSeq + 1
    local sign = { id = settings.signSeq, npc = id, guid = guid, all = all or nil,
        stop = stop, pier = pier, name = name, zone = zone, anchor = anchor }
    if post then settings.hiddenPiers[post] = nil end
    list[binding or (#list + 1)] = sign
    reindex()
    return "Sign added. " .. describe(sign) .. "." .. locationMessage(anchor)
end

function Signs.Remove(index)
    local sign = list[index]
    if not sign then return end
    local pier = sign.pier or Signs.SentinelPier(sign)
    if pier then settings.hiddenPiers[pier] = true end
    table.remove(list, index)
    reindex()
    return sign
end

function Signs.Unbind(pier)
    -- Leave separately placed signs intact when removing a /bind override.
    local removed, inferred
    for i = #list, 1, -1 do
        if list[i].pier == pier then
            Signs.Remove(i)
            removed = true
        elseif Signs.SentinelPier(list[i]) == pier then
            inferred = i
        end
    end
    if removed or pier == "west" then return removed end
    if inferred then return Signs.Remove(inferred) end
    if settings.hiddenPiers[pier] then return false end
    settings.hiddenPiers[pier] = true
    changed()
    return true
end

function Signs.Clear()
    for i = #list, 1, -1 do
        local pier = list[i].pier or Signs.SentinelPier(list[i])
        if pier then settings.hiddenPiers[pier] = true end
        list[i] = nil
    end
    reindex()
end

-- Step a sign to the previous or next stop in the list.
function Signs.Step(index, delta)
    local sign = list[index]
    if not sign then return end
    local all = Signs.Stops()
    local i = stopIndex(sign.stop) or 1
    local start = i
    local original = ns.Standalone.Stop(sign.stop).path
    repeat
        i = (i - 1 + delta) % #all + 1
        sign.stop = all[i].key
    until not sign.captain or i == start or ns.Standalone.Stop(sign.stop).path ~= original
    reindex()
    return sign
end

function Signs.SetStop(index, stop)
    local sign = list[index]
    if not sign or not ns.Standalone.Stop(stop) then return end
    sign.stop = stop
    reindex()
    return sign
end

-- Read the target's creature ID, spawn GUID, name and zone.
function Signs.Target(unit)
    unit = unit or "target"
    local id = ns.Plates.CreatureID(unit)
    local target = { id = id, guid = ns.Plates.CreatureGUID(unit, id) }
    if UnitName then
        local ok, name = pcall(UnitName, unit)
        if ok and not secret(name) and type(name) == "string" then target.name = name end
    end
    if GetZoneText then
        local ok, zone = pcall(GetZoneText)
        if ok and not secret(zone) and type(zone) == "string" and zone ~= "" then target.zone = zone end
    end
    return target
end
