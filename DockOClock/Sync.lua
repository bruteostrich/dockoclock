local _, ns = ...
local Sync = {}
ns.Sync = Sync

-- The sharing rules are ported from Voyager: Forever 1.0.3's GossipEngine
-- (GPLv3, HachiDog): relaying of verified times, trickle suppression, gossip
-- deduplication, Battle.net friends and store-carry-forward. Packets stay
-- VYF1 compatible. Unlike Voyager, relays carry no player coordinates.
--
-- VYF1 uses numeric path suffixes for sightings and bit positions in the
-- lexically sorted *non-lift* route list for requests. Bit 2 is Dalaran's
-- Skycutter. Leave bit 3 reserved for the separate Mulgore service.
local bits = {
    ["path-11167"] = 1, ["path-11391"] = 2, ["path-11398"] = 4, ["path-11616"] = 16,
    ["path-241"] = 32, ["path-285"] = 64, ["path-292"] = 128, ["path-293"] = 256,
    ["path-301"] = 512, ["path-302"] = 1024, ["path-303"] = 2048,
}
local TOLERANCE = 5000
local prefix, registered, enabled = "VYF1", false, true
local playerName, origin, ruleset
local pending, wanted, published = {}, nil, {}
local nextSend, nextRequest, nextReply, publicLog = {}, {}, {}, {}
local publicQuietUntil = 0
local sent, received = 0, 0
local seen, carry, friendReply = {}, {}, {}
local friendRequestAt = 0
local position
-- Voyager throttles incoming messages by sender across channels. Offer the
-- higher-trust guild sighting first when the recipient shares several.
local channels = { "GUILD", "PARTY", "RAID", "INSTANCE_CHAT", "YELL" }
local allowed = { BNET = true }
for _, channel in ipairs(channels) do allowed[channel] = true end

local function readable(s)
    return not (issecretvalue and issecretvalue(s)) and type(s) == "string" and s ~= ""
end

-- Voyager recognizes a sighting's origin by the low 16 bits of its FNV-1a
-- name hash. Use floating point throughout to match WoW's Lua arithmetic.
local function fingerprint(name)
    local value = 2166136261.0
    for i = 1, #name do
        local byte = name:byte(i)
        for shift = 0, 7 do
            local bitValue = 2 ^ shift
            if math.floor(byte / bitValue) % 2 == 1 then
                local present = math.floor(value / bitValue) % 2
                value = value + (1 - 2 * present) * bitValue
            end
        end
        value = value * 16777619.0 % 4294967296.0
    end
    return string.format("%04x", value % 65536)
end

-- Boats share one clock across realms of the same ruleset, as in Voyager.
-- Battle.net packets from another ruleset are ignored.
local function rulesetKey()
    local realm = GetRealmName and GetRealmName()
    realm = readable(realm) and realm:lower() or "forever"
    if realm:find("pvp", 1, true) then return "PVP" end
    if realm:find("rp", 1, true) then return "RP" end
    if realm:find("hc", 1, true) or realm:find("hardcore", 1, true) then return "HC" end
    return "NORMAL"
end

function Sync.Start()
    if registered then return true end
    if not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return false end
    local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    -- Forever returns Success (0) or DuplicatePrefix (1) for usable prefixes.
    if not ok or result == false or (type(result) == "number" and result ~= 0 and result ~= 1) then
        return false
    end
    local name, realm
    if UnitFullName then name, realm = UnitFullName("player") end
    if not readable(name) and UnitName then name = UnitName("player") end
    if not readable(realm) and GetNormalizedRealmName then realm = GetNormalizedRealmName() end
    if not readable(name) then return false end
    playerName = name
    origin = fingerprint(name .. "-" .. (readable(realm) and realm:gsub("%s", "") or ""))
    ruleset = rulesetKey()
    registered = true
    return true
end

function Sync.Enabled(value)
    if value ~= nil then
        enabled = value == true
        if not enabled then pending, wanted, carry = {}, nil, {} end
    end
    return registered and enabled
end

function Sync.Stats()
    return sent, received
end

local function available(channel)
    if channel == "YELL" then return true end
    if channel == "GUILD" then return IsInGuild and IsInGuild() end
    if not IsInGroup or not IsInGroup() then return false end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return channel == "INSTANCE_CHAT"
    end
    if IsInRaid and IsInRaid() then return channel == "RAID" end
    return channel == "PARTY"
end

local function delayFor(channel, now)
    local ready = nextSend[channel] or 0
    if channel == "YELL" and #publicLog == 6 then ready = math.max(ready, publicLog[1] + 3600) end
    return ready - now
end

local function send(channel, text, now)
    if not Sync.Enabled() or not available(channel) or delayFor(channel, now) > 0
        or #text > 230 or (InCombatLockdown and InCombatLockdown()) then return false end
    -- Even a rejected send must not turn into a retry loop.
    nextSend[channel] = now + (channel == "YELL" and 180 or 5)
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix, text, channel)
    if not ok or result == false or (type(result) == "number" and result ~= 0) then return false end
    sent = sent + 1
    if channel == "YELL" then
        if #publicLog == 6 then table.remove(publicLog, 1) end
        publicLog[#publicLog + 1] = now
    end
    return true
end

local function validFriendID(id)
    return not (issecretvalue and issecretvalue(id)) and type(id) == "number"
        and id > 0 and id <= 4294967295.0 and id == math.floor(id)
end

-- Up to eight online WoW friends on Battle.net, as in Voyager.
local function friends(each)
    if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then return end
    local ok, count = pcall(BNGetNumFriends)
    if not ok or type(count) ~= "number" then return end
    local reached = 0
    for i = 1, count do
        local found, account = pcall(C_BattleNet.GetFriendAccountInfo, i)
        local game = found and type(account) == "table" and account.gameAccountInfo
        if type(game) == "table" and validFriendID(game.gameAccountID)
            and not (issecretvalue and issecretvalue(game.isOnline)) and game.isOnline
            and readable(game.clientProgram) and game.clientProgram == "WoW" then
            each(game.gameAccountID)
            reached = reached + 1
            if reached >= 8 then return end
        end
    end
end

local function whisperFriend(id, text)
    local deliver = (C_BattleNet and C_BattleNet.SendGameData) or BNSendGameData
    if not deliver or not Sync.Enabled() or #text > 230
        or (InCombatLockdown and InCombatLockdown()) then return false end
    local ok, result = pcall(deliver, id, prefix, text)
    if not ok or result == false or (type(result) == "number" and result ~= 0) then return false end
    sent = sent + 1
    return true
end

local function phaseOf(path, record)
    return math.floor((record.epochMs % ns.Paths[path].period) / 1000 + 0.5)
end

-- Advertise our own fresh rides and other players' verified times, but
-- never a tentative report or an old or imported display time.
local function entry(path, now)
    if not origin or not bits[path] or not ns.Paths[path] then return end
    local record = ns.Ledger.Get(path)
    if not record or record.source == "voyager" then return end
    if record.source == "local" then
        if record.verified == false then return end
    elseif record.verified ~= true then
        return
    end
    local age = now - record.seenAt
    if age < 0 or age >= ns.Ledger.FRESH then return end
    local hash = record.source == "local" and origin
        or (ns.Ledger.Origin and ns.Ledger.Origin(path)) or "0000"
    return string.format("%s:%d:%d:%s", path:sub(6), phaseOf(path, record), age, hash)
end

-- Deduplicate gossip per channel, route and ten-second phase bucket.
local function gossipKey(channel, path, now)
    local record = ns.Ledger.Get(path)
    if not record then return end
    return channel .. ":" .. path .. ":" .. math.floor(phaseOf(path, record) / 10)
end

local function recentlySent(channel, path, now, window)
    local key = gossipKey(channel, path, now)
    return key and seen[key] and now - seen[key] < window
end

-- A packet has one hop limit and room for six routes. Keep the remainder
-- queued for the next slot and recheck the underlying observation each time.
local function queue(channel, path, delay, direct, ttl)
    ttl = channel == "YELL" and (ttl or 0) or 0
    local batch = pending[channel] or {}
    local record = ns.Ledger.Get(path)
    if not record then return end
    local prior = batch[path]
    if not prior or prior.record ~= record or prior.seenAt ~= record.seenAt
        or direct or (not prior.direct and ttl > prior.ttl) then
        batch[path] = { record = record, seenAt = record.seenAt, direct = direct == true, ttl = ttl }
    end
    if pending[channel] then return end
    pending[channel] = batch
    local function flush()
        if pending[channel] ~= batch then return end
        local now = GetServerTime()
        local wait = delayFor(channel, now)
        if wait > 0 and C_Timer and C_Timer.After then
            C_Timer.After(wait, flush)
            return
        end
        pending[channel] = nil
        local paths, data = {}, {}
        for k, item in pairs(batch) do
            data[k] = item.record == ns.Ledger.Get(k) and item.seenAt == item.record.seenAt and entry(k, now)
            if data[k] then
                paths[#paths + 1] = k
            else
                batch[k] = nil
            end
        end
        if #paths == 0 then return end
        table.sort(paths, function(a, b)
            local x, y = batch[a], batch[b]
            if x.ttl ~= y.ttl then return x.ttl > y.ttl end
            if x.direct ~= y.direct then return x.direct == true end
            return a < b
        end)
        local hops, entries = batch[paths[1]].ttl, {}
        for _, k in ipairs(paths) do
            if batch[k].ttl ~= hops or #entries == 6 then break end
            entries[#entries + 1] = data[k]
            batch[k] = nil
        end
        if not send(channel, "~RS|ttl=" .. hops .. "|d=" .. table.concat(entries, ","), now) then return end
        for i = 1, #entries do
            local key = gossipKey(channel, paths[i], now)
            if key then seen[key] = now end
        end
        if next(batch) and C_Timer and C_Timer.After then
            pending[channel] = batch
            C_Timer.After(delayFor(channel, now), flush)
        end
    end
    if delay > 0 and C_Timer and C_Timer.After then C_Timer.After(delay, flush) else flush() end
end

-- Voyager's yell relay: up to three hops, with a random delay so that one
-- nearby relay usually answers and the others hear it and stand down.
local function queueYell(path, ttl, now, force)
    if ttl < 0 or (not force and recentlySent("YELL", path, now, 900)) then return end
    local delay = 5 + math.random() * 15
    queue("YELL", path, math.max(delay, delayFor("YELL", now)), false, ttl)
end

local function queueGuild(path, now)
    if not available("GUILD") or recentlySent("GUILD", path, now, 1800) then return end
    queue("GUILD", path, math.max(1.5 + math.random() * 4.5, delayFor("GUILD", now)), false)
end

local function sendToFriends(path, now)
    local data = entry(path, now)
    if not data then return end
    local text = "~RS|ttl=0|rs=" .. ruleset .. "|d=" .. data
    friends(function(id) whisperFriend(id, text) end)
end

function Sync.Publish(path)
    if not Sync.Enabled() then return end
    local now = GetServerTime()
    local record = ns.Ledger.Get(path)
    if not record or record.source ~= "local" or not entry(path, now) then return end
    if published[path] and now - published[path] < 180 then
        -- A return leg can start before the first public slot opens. Update
        -- any unsent ride without scheduling an extra announcement.
        for _, batch in pairs(pending) do
            local item = batch[path]
            if item and (item.direct or item.ttl == 3) then
                item.record, item.seenAt, item.heard = record, record.seenAt, nil
            end
        end
        return
    end
    published[path] = now
    for _, channel in ipairs(channels) do
        if available(channel) then queue(channel, path, delayFor(channel, now), true, 3) end
    end
    sendToFriends(path, now)
    -- Repeat once at the next dock unless a relay is heard first.
    if position then
        carry[path] = { x = position.x, y = position.y, map = position.map, at = now, record = record }
    end
end

-- Store-carry-forward. Voyager repeats an unechoed ride once the rider has
-- moved 250 yards. Here the rider must also have reached another pier, so
-- the repeat is heard by people waiting there rather than out at sea.
function Sync.Tick(x, y, map)
    if type(x) ~= "number" or type(y) ~= "number" or type(map) ~= "number" then return end
    position = { x = x, y = y, map = map }
    if not next(carry) or not Sync.Enabled() then return end
    local now = GetServerTime()
    for path, state in pairs(carry) do
        local elapsed = now - state.at
        if state.echo or elapsed > 600 or state.record ~= ns.Ledger.Get(path) or state.record.source ~= "local" then
            carry[path] = nil
        elseif elapsed >= 15 and (map ~= state.map or (x - state.x)^2 + (y - state.y)^2 >= 250^2) then
            for _, line in pairs(ns.Paths) do
                for _, stop in ipairs(line.stops) do
                    if stop.map == map and (x - stop.x)^2 + (y - stop.y)^2 <= 100^2 then
                        carry[path] = nil
                        queueYell(path, 3, now, true)
                        break
                    end
                end
                if not carry[path] then break end
            end
        end
    end
end

-- Without a path, ask for every route that lacks a fresh verified time.
local function missing(now)
    local mask = 0
    for path, flag in pairs(bits) do
        local record = ns.Paths[path] and ns.Ledger.Get(path)
        if not record or not record.verified or now - record.seenAt >= ns.Ledger.FRESH then mask = mask + flag end
    end
    return mask
end

function Sync.Request(path)
    if not Sync.Enabled() or (path and (not bits[path] or not ns.Paths[path])) then return end
    if wanted then return end
    local now = GetServerTime()
    local due = now >= friendRequestAt
    for _, channel in ipairs(channels) do
        if not pending[channel] and available(channel) and now >= (nextRequest[channel] or 0) and delayFor(channel, now) <= 0
            and (channel ~= "YELL" or now >= publicQuietUntil) then due = true end
    end
    if not due then return end
    local request = {}
    wanted = request
    local function ask()
        if wanted ~= request then return end
        wanted = nil
        local time = GetServerTime()
        local mask = missing(time)
        if mask == 0 then return end
        local text = string.format("~RR|v=0.4.3|m=%x|h=000000", mask)
        for _, channel in ipairs(channels) do
            if not pending[channel] and time >= (nextRequest[channel] or 0) and (channel ~= "YELL" or time >= publicQuietUntil)
                and send(channel, text, time) then
                nextRequest[channel] = time + (channel == "YELL" and 1800 or 900)
            end
        end
        if time >= friendRequestAt then
            friendRequestAt = time + 900
            friends(function(id) whisperFriend(id, text .. "|rs=" .. ruleset) end)
        end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.5, ask) else ask() end
end

-- Another guild member answered with the same estimate during our jitter.
-- Only cancel requested replies, never the original rider's announcement.
local function suppressReply(path, epochMs)
    local batch = pending.GUILD
    if not batch or not batch[path] or batch[path].direct then return end
    local current = ns.Ledger.Get(path)
    if not current then return end
    local period = ns.Paths[path].period
    local delta = (epochMs - current.epochMs) % period
    if math.min(delta, period - delta) <= TOLERANCE then
        batch[path] = nil
        if not next(batch) then pending.GUILD = nil end
    end
end

-- Trickle: once two other players have yelled the same time, drop it from
-- our own pending yell. A relay also confirms that our ride was carried.
local function overheard(path, epochMs, sender, ttl)
    local current = ns.Ledger.Get(path)
    if not current then return end
    local period = ns.Paths[path].period
    local delta = (epochMs - current.epochMs) % period
    if math.min(delta, period - delta) > TOLERANCE then return end
    if ttl < 3 and carry[path] then carry[path].echo = true end
    local batch = pending.YELL
    local item = batch and batch[path]
    if not item then return end
    if item.heard and item.heard ~= sender then
        batch[path] = nil
        if not next(batch) then pending.YELL = nil end
    else
        item.heard = sender
    end
end

local function reply(channel, mask, now, friend)
    if friend then
        if now < (friendReply[friend] or 0) then return end
        local entries = {}
        for path, flag in pairs(bits) do
            local data = math.floor(mask / flag) % 2 == 1 and entry(path, now)
            if data and #entries < 6 then entries[#entries + 1] = data end
        end
        if #entries > 0 then
            friendReply[friend] = now + 60
            whisperFriend(friend, "~RS|ttl=0|rs=" .. ruleset .. "|d=" .. table.concat(entries, ","))
        end
        return
    end
    if now < (nextReply[channel] or 0) or delayFor(channel, now) > 0 then return end
    for path, flag in pairs(bits) do
        if math.floor(mask / flag) % 2 == 1 and entry(path, now) then
            nextReply[channel] = now + 60
            queue(channel, path, 1 + math.random() * 3)
        end
    end
end

-- Pass a newly verified time on, as Voyager does: a public report loses one
-- hop and also reaches the guild; a trusted or group report goes public.
local function relay(path, channel, ttl, now)
    if channel == "YELL" then
        if ttl > 0 then
            queueYell(path, ttl - 1, now)
            queueGuild(path, now)
        end
    else
        queueYell(path, 2, now)
    end
end

local escaped = { string.char(0), "\n", "\r", "|", string.char(255) }
local function decode(wire)
    local tag, body = wire:sub(1, 2), wire:sub(3)
    if tag == "~R" then return body end
    local methods = Enum and Enum.CompressionMethod
    if tag ~= "~Z" or not methods or not C_EncodingUtil then return end
    local invalid = false
    local raw = body:gsub("\255(.)", function(code)
        local byte = escaped[code:byte()]
        if not byte then invalid = true end
        return byte
    end)
    if invalid or body:sub(-1) == "\255" then return end
    local ok, plain = pcall(C_EncodingUtil.DecompressString, raw, methods.Zlib or methods.Deflate)
    if ok and readable(plain) and #plain <= 512 then return plain end
end

local senders, count, window = {}, 0, nil
function Sync.Receive(p, wire, channel, sender)
    if not Sync.Enabled() or not readable(p) or p ~= prefix or not readable(channel) or not allowed[channel]
        or not readable(wire) or #wire > 230 or not readable(sender) or #sender > 128
        or sender:match("^[^-]+") == playerName then return false end
    local now = GetServerTime()
    if window ~= now then senders, count, window = {}, 0, now end
    local key = channel .. ":" .. sender
    if senders[key] or count >= 32 then return false end
    senders[key], count = true, count + 1
    local packet = decode(wire)
    if not packet then return false end
    local friend = channel == "BNET" and tonumber(sender:match("^bnet:(%d+)$"))
    if channel == "BNET" and not validFriendID(friend) then return false end
    local mask = packet:match("^R|v=[01]%.[%d%.]+|m=(%x+)|h=%x%x%x%x%x%x$")
    if friend then mask = packet:match("^R|v=[01]%.[%d%.]+|m=(%x+)|h=%x%x%x%x%x%x|rs=" .. ruleset .. "$") end
    if mask and #mask <= 4 then
        if channel == "YELL" then publicQuietUntil = now + 60 end
        received = received + 1
        reply(channel, tonumber(mask, 16), now, friend)
        return false
    end
    local ttl, data = packet:match("^S|ttl=([0-3])|d=([^|]+)$")
    if not ttl then ttl, data = packet:match("^S|ttl=([0-3])|x=%-?%d+|y=%-?%d+|d=([^|]+)$") end
    if friend then
        local tag
        ttl, tag, data = packet:match("^S|ttl=([0-3])|rs=(%w+)|d=([^|]+)$")
        if tag ~= ruleset then return false end
    end
    if not data then return false end
    ttl = tonumber(ttl)
    received = received + 1
    local accepted, seenPaths, n = false, {}, 0
    for item in data:gmatch("[^,]+") do
        n = n + 1
        if n > 6 then break end
        local code, epoch, age, hash = item:match("^([%w%-]+):(%d+):(%d+):([%x+]+)$")
        if code and #epoch <= 10 and #age <= 4
            and (hash:match("^%x%x%x%x$") or hash:match("^%x%x%x%x%+%x%x%x%x$")) then
            local path = code:match("^%d+$") and ("path-" .. code) or code
            if bits[path] and ns.Paths[path] and not seenPaths[path] then
                local epochMs, seenAt = tonumber(epoch) * 1000.0, now - tonumber(age)
                if ns.Ledger.ValidReport(path, epochMs, seenAt, now) then
                    seenPaths[path] = true
                    if now - seenAt < ns.Ledger.FRESH then
                        if channel == "GUILD" then suppressReply(path, epochMs) end
                        if channel == "YELL" then
                            publicQuietUntil = now + 60
                            overheard(path, epochMs, sender, ttl)
                        end
                    end
                    local changed, fresh = ns.Ledger.Receive(path, epochMs, seenAt, sender, channel, hash:lower())
                    if changed then accepted = true end
                    if fresh then relay(path, channel, ttl, now) end
                end
            end
        end
    end
    return accepted
end

-- Battle.net game data arrives with a numeric sender ID.
function Sync.ReceiveFriend(p, wire, senderID)
    if not validFriendID(senderID) then return false end
    return Sync.Receive(p, wire, "BNET", "bnet:" .. string.format("%.0f", senderID))
end
