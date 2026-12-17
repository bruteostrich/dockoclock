local _, ns = ...
local NauticWire = {}
ns.NauticWire = NauticWire

-- Receive only. Nauticus Classic Resurrected 1.5.5, NautComms.lua (MIT).
-- The custom chat channel uses 88 printable digits. Addon messages append
-- another 29 byte values in ascending order, skipping tab, LF and CR.
local printable = "0123456789ABCDEFGHIJKLMNOPQRTUVWXYZabcdefghijklmnopqrtuvwxyz!\"#$&'()*+-./;<=>?@[\\]^_`{}~"
local digits = {}
for i = 1, #printable do digits[printable:byte(i)] = i - 1 end
local fullBase = #printable
for byte = 1, 31 do
    if byte ~= 9 and byte ~= 10 and byte ~= 13 then
        digits[byte] = fullBase
        fullBase = fullBase + 1
    end
end
digits[127] = fullBase
fullBase = fullBase + 1

local function readNumber(field, base, limit)
    -- Least significant digit first. A final zero would be redundant.
    if #field == 0 or #field > 8 or (#field > 1 and field:byte(-1) == 48) then return end
    local value = 0.0
    for i = #field, 1, -1 do
        local digit = digits[field:byte(i)]
        if not digit or digit >= base then return end
        value = value * base + digit
        if value > limit then return end
    end
    return value
end

-- Mikk's StringHash over the exact encoded list. This detects corruption,
-- but it does not establish the source or the freshness of a sighting.
local function checksum(list)
    local hash = 1.0
    for i = 1, #list, 3 do
        local a, b, c = list:byte(i, i + 2)
        local pad = #list - i + 256
        hash = (hash * 8161) % 4294967279 + a * 16776193
            + (b or pad) * 8372226 + (c or pad) * 3932164
    end
    return hash % 4294967291
end

-- The caller checks the distribution and sender and strips the WIDE tag.
-- Each item is either a bare transport request or id:elapsed[:swaps[:boots]].
-- A missing swaps field defaults to one, including the id:elapsed::boots form.
function NauticWire.Decode(text, safe)
    if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" or #text >= 254 then return end
    local list, check = text:match("^KWN4 4 ([^ ]+) ([^ ]+)$")
    if not list then return end
    local base = safe and #printable or fullBase
    if readNumber(check, base, 4294967290) ~= checksum(list) then return end

    local reports, seen = {}, {}
    for item in (list .. ","):gmatch("([^,]*),") do
        local fields = {}
        for field in (item .. ":"):gmatch("([^:]*):") do
            if #fields == 4 then return end
            fields[#fields + 1] = field
        end
        local id = readNumber(fields[1], base, 14)
        if not id or id == 0 or seen[id] then return end
        seen[id] = true
        if fields[2] then
            local elapsed = readNumber(fields[2], base, 3.2e10)
            local swaps, boots = 1, 0
            if fields[3] and (fields[3] ~= "" or not fields[4]) then
                swaps = readNumber(fields[3], base, 10000)
            end
            if fields[4] then boots = readNumber(fields[4], base, 10000) end
            if not elapsed or not swaps or not boots then return end
            reports[id] = { elapsed = elapsed, swaps = swaps, boots = boots }
        end
    end
    if next(reports) then return reports end
end
