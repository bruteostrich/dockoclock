local _, ns = ...
local Nauticus = {}
ns.Nauticus = Nauticus

-- Read-only compatibility with NauticusClassicResurrected 1.5.5. Its
-- elapsed clock, route periods and boarding intervals belong together.
-- Keep these estimates out of Ledger, VYF1 votes, replies and relays.
local prefix = "NauticSync"
local channels = { PARTY = true, RAID = true, GUILD = true, YELL = true }
local cache, lastSync = {}, {}
local enabled, registered, client, nextRead
local senders, count, window = {}, 0, nil

local function readable(v)
    return not (issecretvalue and issecretvalue(v)) and type(v) == "string" and v ~= ""
end

local function number(v, max)
    return not (issecretvalue and issecretvalue(v)) and type(v) == "number" and v >= 0 and v <= max
end

function Nauticus.Start(realm)
    if type(DockOClockNauticus) ~= "table" then DockOClockNauticus = {} end
    if type(DockOClockNauticus[realm]) ~= "table" then DockOClockNauticus[realm] = {} end
    cache = DockOClockNauticus[realm]
    for id in pairs(cache) do Nauticus.Get(id) end
end

function Nauticus.Get(id)
    -- Transits 7 and 11 only describe the old Auberdine routes. Leave
    -- their saved clocks alone for 1.60.1, including on a downgrade.
    if ns.Paths[id] and ns.Paths[id].revised then return end
    local entry = cache[id]
    if not entry then return end
    local route = type(entry) == "table" and ns.NauticRoutes[entry.transit]
    if route and route.path == id and number(entry.period, 1e6) and math.abs(entry.period - route.period) < 0.01
        and entry.source == "Nauticus" and entry.verified == false
        and number(entry.seenAt, GetServerTime()) and number(entry.epochMs, entry.seenAt * 1000.0)
        and number(entry.boots, 10000) and number(entry.swaps, 10001) then
        return entry
    end
    cache[id] = nil
end

local function accept(transit, elapsed, boots, swaps, server)
    local route = ns.NauticRoutes[transit]
    -- Elapsed includes the offset of the calibration point within its
    -- first cycle. Reject old incoming reports, not prior saved clocks.
    if not route or not number(elapsed, ns.Ledger.MAX_PACKET_AGE * 1000 + route.period)
        or not number(boots, 10000) or not number(swaps, 10001) then return false end
    local id = route.path
    if ns.Paths[id].revised or ns.Ledger.Get(id) then return false end
    local epoch = server * 1000.0 - elapsed
    if epoch < 0 then return false end
    local old = Nauticus.Get(id)
    if old then
        -- Rebroadcasts of a single cycle are not new observations. Prefer
        -- fewer reboots and relays until a genuinely newer cycle arrives.
        local delta = epoch - old.epochMs
        if delta < -route.period / 2 then return false end
        if delta <= route.period / 2 and (boots > old.boots
            or (boots == old.boots and swaps >= old.swaps)) then return false end
    end
    cache[id] = { source = "Nauticus", verified = false, transit = transit, period = route.period,
        epochMs = epoch, seenAt = server, boots = boots, swaps = swaps }
    return true
end

-- The optional local addon's saved cycles are account-wide. Only consume
-- updates observed after enabling on this realm, never another realm's
-- login snapshot. No hooks or writes to the other addon are needed.
local function sample(n, baseline, server)
    for id, route in pairs(ns.NauticRoutes) do
        local period = n.rtts[id]
        if number(period, 1000) and math.abs(period * 1000 - route.period) < 0.01 then
            local stamp = n:GetLastSync(id)
            if number(stamp, 1e11) and stamp ~= lastSync[id] then
                if not baseline then
                    local since, boots, swaps = n:GetKnownCycle(id)
                    if number(since, 1e8) then accept(id, since * 1000.0, boots, swaps, server) end
                end
                lastSync[id] = stamp
            end
        end
    end
end

function Nauticus.Poll(server)
    if not enabled or server < nextRead then return end
    nextRead = server + 2
    local n = _G.NauticusClassic
    if type(n) ~= "table" or n.DEFAULT_PREFIX ~= prefix or type(n.rtts) ~= "table"
        or type(n.GetKnownCycle) ~= "function" or type(n.GetLastSync) ~= "function" then return end
    local baseline = client ~= n
    if baseline then lastSync = {} end
    if pcall(sample, n, baseline, server) then client = n end
end

function Nauticus.Enable(value)
    enabled = value == true
    if not enabled then
        client = nil
        return false
    end
    nextRead = 0
    Nauticus.Poll(GetServerTime())
    if not ns.Sync.PlayerReady() then return false end
    if not registered and C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
        registered = ok and not (issecretvalue and issecretvalue(result))
            and (result == 0 or result == 1 or result == true)
    end
    return registered
end

local function lagMs()
    if GetNetStats then
        local ok, _, _, ms = pcall(GetNetStats)
        if ok and number(ms, 2000) then return ms end
    end
    return 0
end

local function receive(text, sender, safe, senderGUID)
    if not enabled or not readable(text) or text:sub(1,7) ~= "KWN4 4 " then return false end
    sender = ns.Sync.SenderKey(sender, senderGUID)
    if not sender or #sender > 128 then return false end
    local server = GetServerTime()
    if window ~= server then senders, window, count = {}, server, 0 end
    if count >= 32 or senders[sender] then return false end
    senders[sender], count = true, count + 1
    local reports = ns.NauticWire.Decode(text, safe)
    if not reports then return false end
    local changed, lag = false, lagMs()
    for id, report in pairs(reports) do
        if accept(id, report.elapsed + lag, report.boots, report.swaps + 1, server) then changed = true end
    end
    return changed
end

function Nauticus.Receive(tag, text, channel, sender, _, _, _, _, _, senderGUID)
    if not registered or not readable(tag) or tag ~= prefix or not readable(channel) or not channels[channel] then
        return false
    end
    return receive(text, sender, false, senderGUID)
end

-- Only messages WoW already delivers. Never join, filter or write to chat.
function Nauticus.Channel(text, sender, _, _, _, _, _, _, baseName)
    if not readable(baseName) or baseName:lower() ~= "nauticussync119" or not readable(text)
        or #text > 255 or text:sub(1, 5) ~= "NST1 " then return false end
    return receive(text:sub(6), sender, true)
end

function Nauticus.Status()
    local total = 0
    for id in pairs(ns.Paths) do
        local record = ns.Standalone.Record(id)
        if record and record.source == "Nauticus" then total = total + 1 end
    end
    local mode = not enabled and "off" or (registered and "listening" or client and "local" or "unavailable")
    return string.format("Nauticus %s · %d estimate%s", mode, total, total == 1 and "" or "s")
end
