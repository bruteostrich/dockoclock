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
-- Skycutter, bit 3 is Mulgore's.
local bits = {
    ["path-11167"] = 1, ["path-11391"] = 2, ["path-11398"] = 4, ["path-11457"] = 8,
    ["path-11616"] = 16,
    ["path-241"] = 32, ["path-285"] = 64, ["path-292"] = 128, ["path-293"] = 256,
    ["path-301"] = 512, ["path-302"] = 1024, ["path-303"] = 2048,
}
local TOLERANCE = 5000
local prefix, registered, enabled = "VYF1", false, true
local playerName, playerRealm, playerGUID, origin, ruleset
local pending, wanted, published = {}, nil, {}
local nextSend, nextRequest, nextReply, publicLog = {}, {}, {}, {}
local publicQuietUntil = 0
local yellRejected = false
local sent, received = 0, 0
local countEvent = ns.SharingStats and ns.SharingStats.Count or function() end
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

local function readPlayer(fn)
    if not fn then return end
    local ok, value, realm = pcall(fn, "player")
    if ok and readable(value) then return value, realm end
end

-- A restricted name at login can become available once the world has loaded.
-- Both receivers need the name for older clients. VYF1 also needs it for its
-- origin hash. Only cache a successful lookup.
function Sync.PlayerReady()
    if playerName then return true end
    local name, realm = readPlayer(UnitFullName)
    if not name then name = readPlayer(UnitName) end
    if not name then return false end
    if not readable(realm) and GetNormalizedRealmName then realm = GetNormalizedRealmName() end
    playerName = name
    playerRealm = readable(realm) and realm:gsub("%s", "") or ""
    return true
end

local function validPlayerGUID(guid)
    return readable(guid) and #guid <= 64 and guid:match("^Player%-.+")
end

-- CHAT_MSG_ADDON field 10 is a server-supplied character GUID on 1.60.2.
-- Keep it local to sender throttling, voting and echo checks. Never switch
-- the same sender to a second voting identity if a GUID is restricted.
-- A second true marks a self-echo, which isn't a failed packet.
function Sync.SenderKey(sender, guid)
    if issecretvalue and issecretvalue(guid) then return end
    if guid ~= nil then
        if not validPlayerGUID(guid) then return end
        if not playerGUID then
            local own = readPlayer(UnitGUID)
            if not validPlayerGUID(own) then return end
            playerGUID = own
        end
        if guid == playerGUID then return nil, true end
        return "guid:" .. guid
    end
    if not readable(sender) or not playerName then return end
    if sender:match("^[^-]+") == playerName then return nil, true end
    return sender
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
    if C_GameRules and C_GameRules.IsHardcoreActive then
        local ok, active = pcall(C_GameRules.IsHardcoreActive)
        if ok and not (issecretvalue and issecretvalue(active)) and active == true then return "HC" end
    end
    local realm = GetRealmName and GetRealmName()
    realm = readable(realm) and realm:lower() or "forever"
    if realm:find("pvp", 1, true) then return "PVP" end
    if realm:find("rp", 1, true) then return "RP" end
    if realm:find("hc", 1, true) or realm:find("hardcore", 1, true) then return "HC" end
    return "NORMAL"
end

function Sync.Start()
    if registered then return true end
    if not C_ChatInfo or not C_ChatInfo.SendAddonMessage or not Sync.PlayerReady() then return false end
    local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    -- Forever returns Success (0) or DuplicatePrefix (1) for usable prefixes.
    if not ok or (issecretvalue and issecretvalue(result)) or result == false
        or (type(result) == "number" and result ~= 0 and result ~= 1) then
        return false
    end
    origin = fingerprint(playerName .. "-" .. playerRealm)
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

-- Forever added the capability check alongside addon YELL support.
-- Older clients have neither. Never send a probe or use public chat.
function Sync.CanSendYell()
    local check = C_ChatInfo and C_ChatInfo.IsSendableAddonMessageType
    if yellRejected or not check then return false end
    local ok, supported = pcall(check, "YELL")
    return ok and not (issecretvalue and issecretvalue(supported)) and supported == true
end

local function available(channel)
    if channel == "YELL" then return Sync.CanSendYell() end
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

local function failed(channel, reason)
    countEvent(channel, "failed", reason)
    return false
end

-- Some clients return a boolean before the enum. Never pass a thrown
-- error's contents or a restricted return value to saved diagnostics.
local function sendFailure(ok, result, ...)
    if not ok then return "exception" end
    local last = select(-1, result, ...)
    if issecretvalue and (issecretvalue(result) or issecretvalue(last)) then return "restricted" end
    if type(result) == "number" and result ~= 0 then return "code", result end
    if type(last) == "number" and last ~= 0 then return "code", last end
    if result == false or last == false then return "false" end
end

local function submitted(channel, text, ...)
    local request = text:sub(3, 3) == "R"
    local reason, code = sendFailure(...)
    if reason then
        -- A real InvalidChatType overrides an optimistic capability until
        -- the next UI load. Throttling and combat don't disable the channel.
        if channel == "YELL" and code then
            local results = Enum and Enum.SendAddonMessageResult
            if code == (results and results.InvalidChatType or 4) then
                yellRejected, pending.YELL, carry = true, nil, {}
            end
        end
        if ns.SharingStats then ns.SharingStats.ApiFailure(channel, request, reason, code) end
        return failed(channel, "api")
    end
    sent = sent + 1
    countEvent(channel, request and "sentRequests" or "sentReports")
    return true
end

local function send(channel, text, now)
    if not Sync.Enabled() or not available(channel) or delayFor(channel, now) > 0 then return false end
    if #text > 230 then return failed(channel, "format") end
    if InCombatLockdown and InCombatLockdown() then return failed(channel, "combat") end
    -- Even a rejected send must not turn into a retry loop.
    nextSend[channel] = now + (channel == "YELL" and 180 or 5)
    if not submitted(channel, text, pcall(C_ChatInfo.SendAddonMessage, prefix, text, channel)) then return false end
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
    if not Sync.Enabled() then return false end
    if not deliver then return failed("BNET", "unavailable") end
    if #text > 230 then return failed("BNET", "format") end
    if InCombatLockdown and InCombatLockdown() then return failed("BNET", "combat") end
    return submitted("BNET", text, pcall(deliver, id, prefix, text))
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
    -- VYF1 has no field for a custom period. Send the same observed
    -- departure or announcement using the receiving client's clock.
    local route, phase = ns.Paths[path], phaseOf(path, record)
    if route.vyf then
        local epoch = ns.Ledger.Rebase(route, route.vyf, record.epochMs, record.seenAt)
        if not epoch then return end
        phase = math.floor(epoch / 1000 + 0.5)
    end
    return string.format("%s:%d:%d:%s", path:sub(6), phase, age, hash)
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
local function queue(channel, path, delay, direct, ttl, requested)
    ttl = channel == "YELL" and (ttl or 0) or 0
    local batch = pending[channel] or {}
    local record = ns.Ledger.Get(path)
    if not record then return end
    local prior = batch[path]
    if not prior or prior.record ~= record or prior.seenAt ~= record.seenAt
        or direct or (not prior.direct and ttl > prior.ttl) then
        batch[path] = { record = record, seenAt = record.seenAt, direct = direct == true, ttl = ttl,
            requested = requested or (prior and prior.requested) }
    elseif requested then
        prior.requested = true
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
        local hops, entries, answered = batch[paths[1]].ttl, {}, false
        for _, k in ipairs(paths) do
            if batch[k].ttl ~= hops or #entries == 6 then break end
            entries[#entries + 1] = data[k]
            if batch[k].requested then answered = true end
            batch[k] = nil
        end
        if not send(channel, "~RS|ttl=" .. hops .. "|d=" .. table.concat(entries, ","), now) then return end
        if answered then nextReply[channel] = now + 60 end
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
    if ttl < 0 or not Sync.CanSendYell() or (not force and recentlySent("YELL", path, now, 900)) then return end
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
    if position and Sync.CanSendYell() then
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
        local text = string.format("~RR|v=0.5.1|m=%x|h=000000", mask)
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
    -- A login request can occupy our own send slot just as another player
    -- asks. Merge their routes into the normal queue. Only a successful
    -- answer starts the separate one-minute duplicate-reply limit.
    if now < (nextReply[channel] or 0) or (channel == "YELL" and not Sync.CanSendYell()) then return end
    local wait, deferred = delayFor(channel, now), false
    for path, flag in pairs(bits) do
        if math.floor(mask / flag) % 2 == 1 and entry(path, now) then
            local batch = pending[channel]
            if wait > 0 and not (batch and batch[path]) then deferred = true end
            queue(channel, path, math.max(wait, 1 + math.random() * 3), false, 0, true)
        end
    end
    if deferred then countEvent(channel, "deferred") end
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
local function reject(channel, reason)
    countEvent(channel, "rejected", reason)
    return false
end

-- A single report packet can contain several independent route updates.
local function receiveTiming(item, channel, sender, ttl, now, seenPaths)
    local code, epoch, age, hash = item:match("^([%w%-]+):(%d+):(%d+):([%x+]+)$")
    if not code or #epoch > 10 or #age > 4
        or not (hash:match("^%x%x%x%x$") or hash:match("^%x%x%x%x%+%x%x%x%x$")) then
        return reject(channel, "format")
    end
    local path = code:match("^%d+$") and ("path-" .. code) or code
    if not bits[path] or not ns.Paths[path] then return reject(channel, "route") end
    if seenPaths[path] then return reject(channel, "duplicate") end
    local epochMs, seenAt = tonumber(epoch) * 1000.0, now - tonumber(age)
    local route = ns.Paths[path]
    if route.vyf then
        epochMs = ns.Ledger.Rebase(route.vyf, route, epochMs, seenAt)
        if not epochMs then return reject(channel, "invalid") end
    end
    local valid, problem = ns.Ledger.ValidReport(path, epochMs, seenAt, now)
    if not valid then return reject(channel, problem) end
    seenPaths[path] = true
    if now - seenAt < ns.Ledger.FRESH then
        if channel == "GUILD" then suppressReply(path, epochMs) end
        if channel == "YELL" then
            publicQuietUntil = now + 60
            overheard(path, epochMs, sender, ttl)
        end
    end
    hash = hash:lower()
    -- Relays can supply a countdown but not another drift measurement.
    local relayed = hash == origin or ttl == 1 or ttl == 2
    local changed, fresh, reason = ns.Ledger.Receive(path, epochMs, seenAt, sender, channel, hash, relayed)
    if not changed then return reject(channel, reason or "invalid") end
    local record = ns.Ledger.Get(path)
    countEvent(channel, record and record.verified and "confirmed" or "tentative", path)
    if fresh then relay(path, channel, ttl, now) end
    return true
end

function Sync.Receive(p, wire, channel, sender, _, _, _, _, _, senderGUID)
    if not Sync.Enabled() or not readable(p) or p ~= prefix then return false end
    if not readable(channel) or not allowed[channel] then return reject("OTHER", "channel") end
    if channel ~= "BNET" then
        local key, own = Sync.SenderKey(sender, senderGUID)
        if own then return false end
        sender = key
    end
    if not readable(wire) or not readable(sender) then return reject(channel, "restricted") end
    if #wire > 230 or #sender > 128 then return reject(channel, "format") end
    local now = GetServerTime()
    if window ~= now then senders, count, window = {}, 0, now end
    local key = channel .. ":" .. sender
    if senders[key] or count >= 32 then return reject(channel, "flood") end
    senders[key], count = true, count + 1
    local packet = decode(wire)
    if not packet then return reject(channel, wire:sub(1, 2) == "~Z" and "compressed" or "format") end
    local friend = channel == "BNET" and tonumber(sender:match("^bnet:(%d+)$"))
    if channel == "BNET" and not validFriendID(friend) then return reject(channel, "restricted") end
    if friend and packet:match("|rs=(%w+)") ~= ruleset then return reject(channel, "ruleset") end
    local mask = packet:match("^R|v=[01]%.[%d%.]+|m=(%x+)|h=%x%x%x%x%x%x$")
    if friend then mask = packet:match("^R|v=[01]%.[%d%.]+|m=(%x+)|h=%x%x%x%x%x%x|rs=" .. ruleset .. "$") end
    if mask and #mask <= 4 then
        if channel == "YELL" then publicQuietUntil = now + 60 end
        received = received + 1
        countEvent(channel, "requests")
        reply(channel, tonumber(mask, 16), now, friend)
        return false
    end
    local ttl, data = packet:match("^S|ttl=([0-3])|d=([^|]+)$")
    if not ttl then ttl, data = packet:match("^S|ttl=([0-3])|x=%-?%d+|y=%-?%d+|d=([^|]+)$") end
    if friend then
        local tag
        ttl, tag, data = packet:match("^S|ttl=([0-3])|rs=(%w+)|d=([^|]+)$")
        if tag ~= ruleset then return reject(channel, "format") end
    end
    if not data then return reject(channel, "format") end
    ttl = tonumber(ttl)
    received = received + 1
    countEvent(channel, "reports")
    local accepted, seenPaths, n = false, {}, 0
    for item in data:gmatch("[^,]+") do
        n = n + 1
        if n > 6 then reject(channel, "format"); break end
        if receiveTiming(item, channel, sender, ttl, now, seenPaths) then accepted = true end
    end
    if n == 0 then return reject(channel, "format") end
    return accepted
end

-- Battle.net game data arrives with a numeric sender ID.
function Sync.ReceiveFriend(p, wire, senderID)
    if not validFriendID(senderID) then
        if Sync.Enabled() and readable(p) and p == prefix then return reject("BNET", "restricted") end
        return false
    end
    return Sync.Receive(p, wire, "BNET", "bnet:" .. string.format("%.0f", senderID))
end
