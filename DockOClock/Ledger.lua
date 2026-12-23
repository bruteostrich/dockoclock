local _, ns = ...
local Ledger = { OWN_PRIORITY = 600, FRESH = 2700, MAX_PACKET_AGE = 7200, REFRESH = 1200 }
ns.Ledger = Ledger

-- One cycle offset per path, shared between characters on this realm.
-- Trust follows Voyager 1.0.3's gossip engine: 1 is this client's own ride,
-- 2 a guild member or Battle.net friend, 3 a public or group report.
-- Origin hashes are kept in memory for relaying and are never saved.
local records, votes, origins = {}, {}, {}
local revised = {}

-- A pre-patch phase describes a different physical loop. Keep the two
-- 16002 ferries separate, so switching clients never overwrites a ride
-- or fits a period across the change. All other paths keep their history.
local function storage(path)
    return path and path.revised and revised or records
end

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
    -- An observation refreshed mid-trip may not identify a dock event.
    -- The server-clock schedules share their cycle origin with Voyager,
    -- so retain the start of the observed cycle in either direction.
    -- The Mulgore schedule has a different origin and cannot do this.
    if from.serverClock or to.serverClock then
        return (stamp - phase) % to.period
    end
end

-- The server's 32-bit millisecond counter wraps about every 49.7 days.
local WRAP = 4294967296.0
function Ledger.ClockOrigin(server)
    return math.floor((server - 1) * 1000.0 / WRAP) * WRAP
end

-- Keep the observation and its wire offset on the published timetable.
-- Only local predictions use a fitted period. Each sample identifies an
-- actual dock event (positive stop index for departure, negative for
-- arrival), not the time a message was received or a board was read.
local HISTORY, MIN_LOOPS, MAX_CHANGE = 48, 12, 250 -- samples, circuits, ms per circuit
local function dockEvent(path, record)
    local stamp = record.seenAt * 1000.0
    local phase = (stamp - record.epochMs) % path.period
    for i, stop in ipairs(path.stops) do
        -- A ride is recognized about 11 seconds into acceleration.
        -- Allow for whole-second VYF1 rounding, but skip mid-trip updates.
        local lag = (phase - stop.departure + 1000) % path.period - 1000
        if lag <= 15000 then return { edge = i, at = stamp - lag } end
        if path.kind == "airship" then
            lag = (phase - stop.arrival + 1000) % path.period - 1000
            if lag <= 1000 then return { edge = -i, at = stamp - lag } end
        end
    end
end

local function edgeOffset(path, sample)
    local stop = path.stops[math.abs(sample.edge)]
    return sample.edge > 0 and stop.departure or stop.arrival
end

-- Require evidence in the middle of the interval. A single late endpoint
-- can pass the rounding tolerance, so check that the drift also had the
-- same direction before and after the middle observation.
local function supports(samples, i, base, period, drift)
    local first, last = samples[i], samples[#samples]
    local loops = last.lap - first.lap
    local direction = drift > 0 and 1 or -1
    local total, matches = 0, 0
    for j = i + 1, #samples - 1 do
        local middle = samples[j]
        local n = middle.lap - first.lap
        if middle.edge == last.edge and n >= loops / 4 and n <= loops * 3 / 4 then
            total = total + 1
            local gap = middle.at - first.at
            local firstDrift = gap - n * base
            if math.abs(gap - n * period) <= 1500 and (math.abs(drift) < 2000
                or (firstDrift * direction >= 500 and (drift - firstDrift) * direction >= 500)) then
                matches = matches + 1
            end
        end
    end
    return matches > total / 2
end

-- Use the longest supported baseline ending at the new event. Count laps
-- between adjacent observations so we can fit even a very long history.
local function fit(samples, base)
    local last = samples[#samples]
    for i = 1, #samples - 2 do
        local first = samples[i]
        if first.edge == last.edge then
            local loops = last.lap - first.lap
            if loops < MIN_LOOPS then break end
            local elapsed = last.at - first.at
            local period = elapsed / loops
            local drift = elapsed - loops * base
            if math.abs(period - base) <= MAX_CHANGE and supports(samples, i, base, period, drift) then
                -- Ignore differences comparable to VYF1's rounding noise.
                return math.abs(drift) < 2000 and base or period
            end
        end
    end
end

local function learn(path, record)
    local sample = dockEvent(path, record)
    if not sample then return end
    local model = record.calibration or { base = path.period, samples = {} }
    local samples = model.samples
    local prev = samples[#samples]
    sample.lap = 0
    if prev then
        local elapsed = sample.at - prev.at
        if elapsed < 20000 then return end -- replay, the same sailing, or out of order
        local delta = elapsed - (edgeOffset(path, sample) - edgeOffset(path, prev))
        local period = model.period or path.period
        local loops = math.floor(delta / period + 0.5)
        local errorMs = math.abs(delta - loops * period)
        local wrap = Ledger.ClockOrigin(prev.at / 1000) ~= Ledger.ClockOrigin(record.seenAt)
        -- Never count laps through rollover or across a gap long enough
        -- to make the lap count ambiguous. A phase jump starts a new fit.
        if wrap or loops * MAX_CHANGE >= period / 2 then
            samples = {}
        elseif errorMs > math.min(period / 4, 5000 + math.abs(loops) * MAX_CHANGE) then
            samples, model.period, model.resetAt = {}, nil, record.seenAt
        else
            sample.lap = prev.lap + loops
        end
    end
    if #samples == HISTORY then table.remove(samples, 1) end
    samples[#samples + 1] = sample
    model.samples = samples
    local period = fit(samples, path.period)
    if period then
        model.period = period ~= path.period and period or nil
        model.resetAt = nil
    end
    record.calibration = model
end

-- Saved history is optional. A bad history or a changed reference
-- timetable must never cost us the last usable observation.
local function validHistory(path, record)
    local model = record.calibration
    if type(model) ~= "table" or model.base ~= path.period or type(model.samples) ~= "table"
        or #model.samples == 0 or #model.samples > HISTORY then return false end
    if model.period ~= nil and (not number(model.period) or math.abs(model.period - path.period) > MAX_CHANGE) then
        return false
    end
    local previous = 0
    for i = 1, #model.samples do
        local s = model.samples[i]
        if type(s) ~= "table" or not number(s.at) or s.at <= previous or s.at > (record.seenAt + 1) * 1000.0
            or not number(s.lap) or s.lap % 1 ~= 0 or (i > 1 and s.lap < model.samples[i - 1].lap)
            or type(s.edge) ~= "number" or not path.stops[math.abs(s.edge)] then return false end
        previous = s.at
    end
    return true
end

local function save(id, epoch, seenAt, source, verified, tier, train)
    local path = ns.Paths[id]
    local store = storage(path)
    local previous = store[id]
    -- A record from an incompatible schedule may still be on disk, even
    -- though Get correctly declines to use it for a prediction.
    local history = previous and validHistory(path, previous) and previous.calibration or nil
    store[id] = { epochMs = epoch, seenAt = seenAt, source = source, verified = verified, tier = tier,
        periodMs = path.vyf and path.period or nil, calibration = history }
    if verified and train then learn(path, store[id]) end
    return store[id]
end

-- A cycle offset remains useful across logins. Only invalid data is removed.
function Ledger.Get(id)
    local path = ns.Paths[id]
    local store = storage(path)
    local entry = store[id]
    local legacy = path and path.vyf and type(entry) == "table" and entry.periodMs ~= path.period
    if legacy and path.revised then return end
    -- Validate on the original clock. A valid offset can exceed a shorter
    -- replacement period.
    local source = legacy and path.vyf or path
    if type(entry) == "table" and source and number(entry.epochMs) and entry.epochMs < source.period
        and (entry.source == "local" or entry.source == "peer" or entry.source == "voyager")
        and type(entry.verified) == "boolean" and number(entry.seenAt) and entry.seenAt <= GetServerTime() then
        if legacy then
            if entry.periodMs and entry.periodMs ~= source.period then return end
            local epoch = Ledger.Rebase(source, path, entry.epochMs, entry.seenAt)
            if not epoch then return end
            -- The previous test build already collected absolute dock
            -- timestamps. Retain those samples and any compatible fit.
            if validHistory(source, entry) then
                entry.calibration.base = path.period
            end
            entry.epochMs, entry.periodMs = epoch, path.period
        end
        if (entry.tier ~= 1 and entry.tier ~= 2 and entry.tier ~= 3)
            or (entry.source == "peer" and entry.tier == 1) then
            -- Older records can lack a tier. Only a local ride has tier 1.
            entry.tier = entry.source == "local" and 1 or 3
        end
        return entry
    end
    store[id], origins[id] = nil, nil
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

-- Voyager 1.0.5 can return a verified sighting from its six-hour cache.
-- After two hours it is only an estimate. Keep the stored trust and phase
-- intact so the countdown survives reloads and Voyager dropping the entry.
function Ledger.RoughVoyager(age)
    return not (issecretvalue and issecretvalue(age)) and type(age) == "number" and age >= 2 * 60 * 60
end

-- The second result lets station and map boards suppress a stale dock
-- status without changing how they show other estimated timetables.
function Ledger.IsEstimate(record, server)
    local stale = record.source == "voyager" and Ledger.RoughVoyager(server - record.seenAt)
    return not record.verified or stale, stale
end

function Ledger.Origin(id)
    return origins[id]
end

function Ledger.Open(db, realm)
    if type(db[realm]) ~= "table" then db[realm] = {} end
    records, votes, origins = db[realm], {}, {}
    revised = nil
    for id, path in pairs(ns.Paths) do
        if path.revised and not revised then
            -- Keep metadata outside the original realm table. Older builds
            -- remove unrecognized keys when they validate that table.
            local key = realm .. ":16002"
            if type(db[key]) ~= "table" then db[key] = {} end
            revised = db[key]
            local now = GetServerTime()
            if not number(revised.since) or revised.since > now then revised.since = now end
        end
        local record = Ledger.Get(id)
        if record and not validHistory(ns.Paths[id], record) then
            record.calibration = nil
            -- Seed pre-0.5.1 saves only after migrating their wire clock.
            if record.verified and record.source == "local" then learn(ns.Paths[id], record) end
        end
    end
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
    save(id, epochMs % path.period, now, "local", true, 1, true)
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

local function store(id, epoch, seenAt, tier, verified, origin, train)
    save(id, epoch, seenAt, "peer", verified, tier, train)
    origins[id] = origin
    if verified then votes[id] = nil end
    return true, verified
end

-- Two public senders with distinct origins must agree within five seconds.
-- On agreement, return the more recent of the two reports.
local function vote(id, epoch, seenAt, sender, origin, period, now, train)
    -- A restored peer record may have lost its origin. It can still be an
    -- estimate, but must not occupy the vote slot or confirm another vote.
    if not origin or origin:find("0000", 1, true) then return false end
    local current = votes[id]
    if current and now - current.at <= 120 and agree(current.epoch, epoch, period) then
        if sender ~= current.sender and independent(current.origin, origin) then
            if current.seenAt > seenAt then
                return true, current.epoch, current.seenAt, current.origin, current.train
            end
            return true, epoch, seenAt, origin, train
        end
        return false
    end
    votes[id] = { at = now, sender = sender, origin = origin, epoch = epoch, seenAt = seenAt, train = train }
    return false
end

local function validTiming(id, epochMs, seenAt, now)
    local path = ns.Paths[id]
    if not path or not number(now) or not number(epochMs) or not number(seenAt) or seenAt > now then return false end
    -- VYF1 and Voyager don't specify the client build of an observation.
    -- Don't let a login snapshot restore a pre-change phase or relay it.
    if path.revised and revised.since and seenAt < revised.since then return false end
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

-- Save the observed cycle, never a countdown or placeholder. Imports are display
-- only. The second result indicates that our existing clock takes priority.
function Ledger.Import(id, epochMs, seenAt, tier, verified, calibrated)
    local now = GetServerTime()
    if not validTiming(id, epochMs, seenAt, now) or type(verified) ~= "boolean"
        or (tier ~= 1 and tier ~= 2 and tier ~= 3) then return end
    local current = Ledger.Get(id)
    local epoch = epochMs % ns.Paths[id].period
    if current then
        -- A rough cache entry must not displace a newer tentative sighting
        -- or clear the votes that could confirm it.
        if seenAt <= current.seenAt and Ledger.RoughVoyager(now - seenAt) then return current, true end
        if current.verified and (not verified or tier > Ledger.Tier(current, now)) then return current, true end
        if current.verified == verified then
            if seenAt < current.seenAt then return current, true end
            if seenAt == current.seenAt and tier >= current.tier then
                return current, epoch ~= current.epochMs
            end
        end
    end
    -- A routine API refresh can retain tier 1. Only Voyager's explicit
    -- local calibration callback identifies a new ride.
    local record = save(id, epoch, seenAt, "voyager", verified, tier, calibrated and tier == 1 and now - seenAt <= 30)
    votes[id], origins[id] = nil, nil
    return record
end

-- Returns true when the stored record changed, and a second true when a new
-- verified time arrived that is worth passing on. A third result explains
-- why an incoming timing did not update the clock.
function Ledger.Receive(id, epochMs, seenAt, sender, channel, origin, relay)
    local path, now = ns.Paths[id], GetServerTime()
    local valid, reason = Ledger.ValidReport(id, epochMs, seenAt, now)
    if not valid then return false, false, reason end
    local epoch = epochMs % path.period
    local tier = (channel == "GUILD" or channel == "BNET") and 2 or 3
    local current = Ledger.Get(id)
    local held = current and Ledger.Tier(current, now)
    local train = not relay and now - seenAt < Ledger.FRESH and origin and origin ~= "0000"
        and origin:match("^%x%x%x%x$") ~= nil

    -- A matching public refresh must not strip our ride of its priority.
    if current and current.tier == 1 and tier > held then return false, false, "priority" end

    -- A matching report at least 20 minutes newer corrects small drift
    -- without a new relay. Keep the epoch paired with its actual timestamp.
    if current and current.verified and agree(current.epochMs, epoch, path.period) then
        if seenAt < current.seenAt + Ledger.REFRESH then return false, false, "duplicate" end
        if tier == 3 then
            local agreed, bestEpoch, bestSeen, bestOrigin, bestTrain =
                vote(id, epoch, seenAt, sender, origin, path.period, now, train)
            if not agreed then return false, false, "vote" end
            epoch, seenAt, origin, train = bestEpoch, bestSeen, bestOrigin, bestTrain
        end
        if current.epochMs == epoch and not (current.calibration and current.calibration.period) then
            -- Preserve the board's departure history for an unchanged clock.
            current.seenAt, current.source, current.tier = seenAt, "peer", tier
            if train then learn(path, current) end
            origins[id], votes[id] = origin, nil
        else
            store(id, epoch, seenAt, tier, true, origin, train)
        end
        return true
    end

    if tier == 2 then
        if not current or not current.verified or seenAt > current.seenAt then
            return store(id, epoch, seenAt, 2, true, origin, train)
        end
        return false, false, "older"
    end

    if current and current.verified and held < 3 then return false, false, "priority" end
    local agreed, bestEpoch, bestSeen, bestOrigin, bestTrain =
        vote(id, epoch, seenAt, sender, origin, path.period, now, train)
    if current and current.verified then
        if not agreed then return false, false, "vote" end
        if bestSeen <= current.seenAt then return false, false, "older" end
        return store(id, bestEpoch, bestSeen, 3, true, bestOrigin, bestTrain)
    end
    if agreed then return store(id, bestEpoch, bestSeen, 3, true, bestOrigin, bestTrain) end
    if current and seenAt <= current.seenAt then return false, false, "older" end
    return store(id, epoch, seenAt, 3, false, origin)
end
