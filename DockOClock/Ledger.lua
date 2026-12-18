local _, ns = ...
local Ledger = { OWN_PRIORITY = 600, FRESH = 2700, MAX_PACKET_AGE = 7200, REFRESH = 1200 }
ns.Ledger = Ledger

-- One cycle offset per path, shared between characters on this realm.
-- Trust follows Voyager 1.0.3's gossip engine: 1 is this client's own ride,
-- 2 a guild member or Battle.net friend, 3 a public or group report.
-- Origin hashes are kept in memory for relaying and are never saved.
local records, votes, origins = {}, {}, {}

local function number(value)
    return type(value) == "number" and value >= 0 and value < math.huge
end

-- A cycle offset alone cannot be rescaled. Recover the actual dock event
-- at the observation time, then express that same instant on the other
-- timetable. VYF1 rounds to seconds, including at a cycle boundary.
function Ledger.Rebase(from, to, epochMs, seenAt)
    if not number(epochMs) or not number(seenAt) or seenAt > GetServerTime() then return end
    local stamp = seenAt * 1000.0
    if epochMs > from.period + 500 and (epochMs < 1e12 or epochMs > stamp + 1000) then return end
    local phase = (stamp - epochMs) % from.period
    for i, stop in ipairs(from.stops) do
        -- Dock announcements are immediate. Deck observations arrive
        -- during acceleration, or later in the first minute for Voyager.
        local arrival = (phase - stop.arrival + 1000) % from.period - 1000
        if arrival <= 1000 then
            return (stamp - arrival - to.stops[i].arrival) % to.period
        end
        local ride = (phase - stop.departure + 1000) % from.period - 1000
        if ride <= 60000 then
            return (stamp - ride - to.stops[i].departure) % to.period
        end
    end
end

local function save(id, epoch, seenAt, source, verified, tier)
    local path = ns.Paths[id]
    records[id] = { epochMs = epoch, seenAt = seenAt, source = source, verified = verified, tier = tier,
        periodMs = path.vyf and path.period or nil }
end

-- A cycle offset remains useful across logins. Only invalid data is removed.
function Ledger.Get(id)
    local entry, path = records[id], ns.Paths[id]
    if type(entry) == "table" and path and number(entry.epochMs) and entry.epochMs < path.period
        and (entry.source == "local" or entry.source == "peer" or entry.source == "voyager")
        and type(entry.verified) == "boolean" and number(entry.seenAt) and entry.seenAt <= GetServerTime() then
        if path.vyf and entry.periodMs ~= path.period then
            -- Untagged saves predate the correction. Keep the original age
            -- and trust. Leave ambiguous saves intact until a new sighting.
            if entry.periodMs and entry.periodMs ~= path.vyf.period then return end
            local epoch = Ledger.Rebase(path.vyf, path, entry.epochMs, entry.seenAt)
            if not epoch then return end
            entry.epochMs, entry.periodMs = epoch, path.period
        end
        if (entry.tier ~= 1 and entry.tier ~= 2 and entry.tier ~= 3)
            or (entry.source == "peer" and entry.tier == 1) then
            -- Older records can lack a tier. Only a local ride has tier 1.
            entry.tier = entry.source == "local" and 1 or 3
        end
        return entry
    end
    records[id], origins[id] = nil, nil
end

-- Time changes which corrections can win, never whether the clock runs.
-- After 10 minutes a friend or guildmate can correct our ride. After 45
-- minutes any newer, independently confirmed report can replace it.
function Ledger.Tier(entry, now)
    if not entry then return 99 end
    local age = now - entry.seenAt
    if age >= Ledger.FRESH then return 3 end
    if entry.tier == 1 and age >= Ledger.OWN_PRIORITY then return 2 end
    return entry.tier
end

function Ledger.Origin(id)
    return origins[id]
end

function Ledger.Open(db, realm)
    if type(db[realm]) ~= "table" then db[realm] = {} end
    records, votes, origins = db[realm], {}, {}
    for id in pairs(records) do Ledger.Get(id) end
end

function Ledger.Start()
    if type(DockOClockSightings) ~= "table" then DockOClockSightings = {} end
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName()
    Ledger.Open(DockOClockSightings, realm)
    return realm
end

function Ledger.Observe(id, epochMs)
    local now, path = GetServerTime(), ns.Paths[id]
    if not path or not number(epochMs) or epochMs > (now + 1) * 1000.0 then return false end
    save(id, epochMs % path.period, now, "local", true, 1)
    votes[id], origins[id] = nil, nil
    return true
end

local function agree(a, b, period)
    local distance = math.abs(a - b)
    return math.min(distance, period - distance) <= 5000
end

local function independent(first, second)
    for code in first:gmatch("[^+]+") do
        if second:find(code, 1, true) then return false end
    end
    return true
end

local function store(id, epoch, seenAt, tier, verified, origin)
    save(id, epoch, seenAt, "peer", verified, tier)
    origins[id] = origin
    if verified then votes[id] = nil end
    return true, verified
end

-- Two public senders with distinct origins must agree within five seconds.
-- On agreement, return the more recent of the two reports.
local function vote(id, epoch, seenAt, sender, origin, period, now)
    -- A restored peer record may have lost its origin. It can still be an
    -- estimate, but must not occupy the vote slot or confirm another vote.
    if not origin or origin:find("0000", 1, true) then return false end
    local current = votes[id]
    if current and now - current.at <= 120 and agree(current.epoch, epoch, period) then
        if sender ~= current.sender and independent(current.origin, origin) then
            if current.seenAt > seenAt then return true, current.epoch, current.seenAt, current.origin end
            return true, epoch, seenAt, origin
        end
        return false
    end
    votes[id] = { at = now, sender = sender, origin = origin, epoch = epoch, seenAt = seenAt }
    return false
end

local function validTiming(id, epochMs, seenAt, now)
    local path = ns.Paths[id]
    if not path or not number(now) or not number(epochMs) or not number(seenAt) or seenAt > now then return false end
    -- Voyager normally sends a rounded offset, including zero. Some relays
    -- instead carry an absolute epoch. Reject future and implausible offsets.
    return epochMs <= path.period + 500 or (epochMs >= 1e12 and epochMs <= (seenAt + 1) * 1000.0)
end

function Ledger.ValidReport(id, epochMs, seenAt, now)
    -- Reject old packets on the wire without deleting saved observations.
    if not validTiming(id, epochMs, seenAt, now) then return false, "invalid" end
    if now - seenAt >= Ledger.MAX_PACKET_AGE then return false, "expired" end
    return true
end

-- Voyager can drop an observation from its API after two hours. Keep the
-- actual cycle, never a countdown or placeholder. Imported data is display
-- only. The second result indicates that our existing clock takes priority.
function Ledger.Import(id, epochMs, seenAt, tier, verified)
    local now = GetServerTime()
    if not validTiming(id, epochMs, seenAt, now) or type(verified) ~= "boolean"
        or (tier ~= 1 and tier ~= 2 and tier ~= 3) then return end
    local current = Ledger.Get(id)
    local epoch = epochMs % ns.Paths[id].period
    if current then
        if current.verified and (not verified or tier > Ledger.Tier(current, now)) then return current, true end
        if current.verified == verified then
            if seenAt < current.seenAt then return current, true end
            if seenAt == current.seenAt and tier >= current.tier then
                return current, epoch ~= current.epochMs
            end
        end
    end
    save(id, epoch, seenAt, "voyager", verified, tier)
    votes[id], origins[id] = nil, nil
    return records[id]
end

-- Returns true when the stored record changed, and a second true when a new
-- verified time arrived that is worth passing on. A third result explains
-- why an incoming timing did not update the clock.
function Ledger.Receive(id, epochMs, seenAt, sender, channel, origin)
    local path, now = ns.Paths[id], GetServerTime()
    local valid, reason = Ledger.ValidReport(id, epochMs, seenAt, now)
    if not valid then return false, false, reason end
    local epoch = epochMs % path.period
    local tier = (channel == "GUILD" or channel == "BNET") and 2 or 3
    local current = Ledger.Get(id)
    local held = current and Ledger.Tier(current, now)

    -- A matching public refresh must not strip our ride of its priority.
    if current and current.tier == 1 and tier > held then return false, false, "priority" end

    -- A matching report at least 20 minutes newer updates the timestamp
    -- without relaying it any further.
    if current and current.verified and agree(current.epochMs, epoch, path.period) then
        if seenAt < current.seenAt + Ledger.REFRESH then return false, false, "duplicate" end
        if tier == 3 then
            local agreed, _, bestSeen, bestOrigin = vote(id, epoch, seenAt, sender, origin, path.period, now)
            if not agreed then return false, false, "vote" end
            seenAt, origin = bestSeen, bestOrigin
        end
        -- Preserve the record identity so Standalone keeps the departure
        -- history for this unchanged phase. Consume the votes without relaying.
        current.seenAt, current.source, current.tier = seenAt, "peer", tier
        origins[id], votes[id] = origin, nil
        return true
    end

    if tier == 2 then
        if not current or not current.verified or seenAt > current.seenAt then
            return store(id, epoch, seenAt, 2, true, origin)
        end
        return false, false, "older"
    end

    if current and current.verified and held < 3 then return false, false, "priority" end
    local agreed, bestEpoch, bestSeen, bestOrigin = vote(id, epoch, seenAt, sender, origin, path.period, now)
    if current and current.verified then
        if not agreed then return false, false, "vote" end
        if bestSeen <= current.seenAt then return false, false, "older" end
        return store(id, bestEpoch, bestSeen, 3, true, bestOrigin)
    end
    if agreed then return store(id, bestEpoch, bestSeen, 3, true, bestOrigin) end
    if current and seenAt <= current.seenAt then return false, false, "older" end
    return store(id, epoch, seenAt, 3, false, origin)
end
