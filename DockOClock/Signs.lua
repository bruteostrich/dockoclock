local _, ns = ...
local Signs = {}
ns.Signs = Signs

-- Player-placed signs. Each one puts a departure board for a chosen stop
-- over an NPC anywhere in the world. A sign follows every NPC with that
-- creature ID, or only one individual spawn when the player asks for it
-- (for example one guard among many that share an ID).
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

local byKey = {}
local function reindex()
    byKey = {}
    for _, sign in ipairs(list) do byKey[displayKey(sign)] = sign.stop end
    changed()
end

function Signs.Init(db)
    settings = db
    if type(db.signs) ~= "table" then db.signs = {} end
    list = db.signs
    if type(db.signSeq) ~= "number" then db.signSeq = 0 end
    -- Drop entries that no longer name a known stop or NPC.
    for i = #list, 1, -1 do
        local sign = list[i]
        if type(sign) ~= "table" or type(sign.npc) ~= "number" or not ns.Standalone.Stop(sign.stop) then
            table.remove(list, i)
        elseif type(sign.id) ~= "number" then
            db.signSeq = db.signSeq + 1
            sign.id = db.signSeq
        end
    end
    -- Earlier versions kept three Auberdine Sentinel picks by pier.
    if type(db.sentinels) == "table" then
        for _, pier in ipairs({ "south", "west", "north" }) do
            local guid = db.sentinels[pier]
            local key = ns.Routes.Auberdine[pier]
            if type(guid) == "string" and key then
                db.signSeq = db.signSeq + 1
                list[#list + 1] = { id = db.signSeq, npc = 6086, guid = guid, stop = key,
                    name = "Auberdine Sentinel", zone = "Darkshore" }
            end
        end
    end
    db.sentinels = nil
    reindex()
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

-- Stable list of display keys for one nameplate. Mapped attendant boards
-- come first, so a sign added to an attendant stacks above its own board.
-- A sign for every NPC with an ID gets one board per nameplate.
function Signs.Keys(id, guid, base, unit)
    if type(id) ~= "number" then return base end
    unit = unit or ""
    local cacheKey = id .. "|" .. (guid or "") .. "|" .. unit
    local entry = cache[cacheKey]
    if entry == nil then
        local keys = {}
        if base then for _, k in ipairs(base) do keys[#keys + 1] = k end end
        local any = false
        for _, sign in ipairs(list) do
            if sign.npc == id and (not sign.guid or sign.guid == guid) then
                keys[#keys + 1] = displayKey(sign) .. (sign.guid and "" or ("@" .. unit))
                any = true
            end
        end
        entry = any and keys or false
        cache[cacheKey] = entry
    end
    return entry or base
end

-- Signs that match this exact unit, for diagnostics and removal.
function Signs.ForUnit(id, guid)
    local found = {}
    for i, sign in ipairs(list) do
        if sign.npc == id and (not sign.guid or sign.guid == guid) then found[#found + 1] = i end
    end
    return found
end

-- Distinct stops that some sign shows, for timing away from the dock.
function Signs.StopKeys()
    local seen, keys = {}, {}
    for _, sign in ipairs(list) do
        if not seen[sign.stop] then
            seen[sign.stop] = true
            keys[#keys + 1] = sign.stop
        end
    end
    return keys
end

-- Build board rows for signed stops that the dock reader did not return.
-- These use the saved route timing, the same as the station board.
function Signs.Remote(active, previous, now, server)
    local rows = {}
    for _, key in ipairs(Signs.StopKeys()) do
        if not active[key] then
            local info = ns.Standalone.Stop(key)
            local row = { destination = info.destination }
            local record = ns.Ledger.Get(info.path)
            if record then
                ns.Standalone.Apply(row, key, previous[key], now, server, record)
            else
                row.state = ns.Timing.Evaluate(nil, now, key)
            end
            rows[key] = row
        end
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

local function describe(sign)
    local who = sign.name or ("NPC " .. sign.npc)
    if sign.guid then who = who .. " (this one only)" end
    return who .. " shows " .. Signs.StopText(sign.stop)
end
Signs.Describe = describe

-- Add or change the sign on the targeted NPC.
function Signs.Place(stop, only, target)
    local id, guid, name, zone = target.id, target.guid, target.name, target.zone
    if not id then return "Target an NPC first." end
    if only and not guid then return "This NPC's individual ID is unavailable. Try again outside combat." end
    for _, sign in ipairs(list) do
        local same = sign.npc == id and ((only and sign.guid == guid) or (not only and not sign.guid))
        if same and sign.stop == stop then return "This NPC already shows " .. Signs.StopText(stop) .. "." end
    end
    settings.signSeq = settings.signSeq + 1
    local sign = { id = settings.signSeq, npc = id, guid = only and guid or nil, stop = stop,
        name = name, zone = zone }
    list[#list + 1] = sign
    reindex()
    return "Sign added. " .. describe(sign) .. "."
end

function Signs.Remove(index)
    local sign = list[index]
    if not sign then return end
    table.remove(list, index)
    reindex()
    return sign
end

function Signs.Clear()
    for i = #list, 1, -1 do list[i] = nil end
    reindex()
end

-- Step a sign to the previous or next stop in the list.
function Signs.Step(index, delta)
    local sign = list[index]
    if not sign then return end
    local all = Signs.Stops()
    local i = stopIndex(sign.stop) or 1
    sign.stop = all[(i - 1 + delta) % #all + 1].key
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
    local target = { id = ns.Plates.CreatureID(unit), guid = ns.Plates.CreatureGUID(unit) }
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
