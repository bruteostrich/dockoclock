local _, ns = ...
local Stats = {}
ns.SharingStats = Stats

-- Per character, across sessions. Store bounded counters and last events.
-- Never keep sender names, account IDs, wire payloads or raw error text.
local db
local order = { "GUILD", "PARTY", "RAID", "INSTANCE_CHAT", "YELL", "BNET", "OTHER" }
local labels = {
    GUILD = "Guild", PARTY = "Party", RAID = "Raid", INSTANCE_CHAT = "Instance",
    YELL = "Nearby", BNET = "Battle.net", OTHER = "Other",
}
local reasons = {
    format = "malformed", compressed = "compression", restricted = "unreadable",
    channel = "unsupported channel", ruleset = "different ruleset", flood = "rate limited",
    route = "unknown route", invalid = "invalid timing", expired = "expired timing",
    duplicate = "duplicate", priority = "higher priority clock", older = "older timing",
    vote = "needs corroboration", api = "send failed", combat = "combat", unavailable = "channel unavailable",
}
local fields = {
    "sentRequests", "sentReports", "requests", "reports", "confirmed", "tentative",
    "rejected", "deferred", "failed",
}
local function value(n)
    return type(n) == "number" and n >= 0 and n < 1e12 and n == math.floor(n) and n or 0
end

local failureText = {
    exception = "API raised an error", ["false"] = "API returned false",
    restricted = "restricted result", unknown = "unrecognized result",
}

local function cleanFailure(event)
    if type(event) ~= "table" or value(event.at) == 0 then return end
    local clean = { at = event.at, request = event.request == true }
    local code = event.code
    if event.kind == "code" and type(code) == "number" and code ~= 0 and math.abs(code) < 2^32
        and code == math.floor(code) then
        clean.kind, clean.code = "code", code
    else
        clean.kind = failureText[event.kind] and event.kind or "unknown"
    end
    if type(event.build) == "string" and #event.build <= 30 and event.build:match("^%d+%.%d+%.%d+%.%d+$") then
        clean.build = event.build
    end
    if type(event.sendable) == "boolean" then clean.sendable = event.sendable end
    if type(event.lockdown) == "boolean" then clean.lockdown = event.lockdown end
    return clean
end

-- Only read capabilities after a failed call. No retries or probe sends.
local function capability(fn, ...)
    if not fn then return end
    local ok, result = pcall(fn, ...)
    if ok and not (issecretvalue and issecretvalue(result)) and type(result) == "boolean" then return result end
end

function Stats.ApiFailure(channel, request, kind, code)
    if not db then return end
    local event = { at = GetServerTime(), request = request, kind = kind, code = code }
    if GetBuildInfo then
        local version, build = GetBuildInfo()
        if version and build then event.build = version .. "." .. build end
    end
    if channel ~= "BNET" and C_ChatInfo then
        event.sendable = capability(C_ChatInfo.IsSendableAddonMessageType, channel)
        event.lockdown = capability(C_ChatInfo.InChatMessagingLockdown)
    end
    -- A later failure on another channel or a rejected inbound report
    -- must not overwrite the last result from YELL.
    local row = db.channels[channel] or {}
    db.channels[channel] = row
    row.lastApiFailure = cleanFailure(event)
end

function Stats.Start(settings, reset)
    local old = settings.sharingStats
    if reset or type(old) ~= "table" or type(old.channels) ~= "table" then old = {} end
    db = { since = value(old.since), channels = {}, reasons = {} }
    if db.since == 0 or db.since > GetServerTime() then db.since = GetServerTime() end
    for _, channel in ipairs(order) do
        local row = old.channels and old.channels[channel]
        if type(row) == "table" then
            local clean = {}
            for _, key in ipairs(fields) do clean[key] = value(row[key]) end
            clean.lastApiFailure = cleanFailure(row.lastApiFailure)
            db.channels[channel] = clean
        end
    end
    if type(old.reasons) == "table" then
        for key in pairs(reasons) do
            local count = value(old.reasons[key])
            if count > 0 then db.reasons[key] = count end
        end
    end
    for _, key in ipairs({ "lastSent", "lastReceived", "lastAccepted", "lastRejected" }) do
        local event = old[key]
        if type(event) == "table" and labels[event.channel] and value(event.at) > 0 then
            local clean = { at = event.at, channel = event.channel }
            if key == "lastAccepted" and ns.Paths[event.path] then
                clean.path, clean.verified = event.path, event.verified == true
            elseif key == "lastRejected" and reasons[event.reason] then
                clean.reason = event.reason
            end
            db[key] = clean
        end
    end
    settings.sharingStats = db
end

function Stats.Count(channel, kind, detail)
    if not db then return end
    local row = db.channels[channel] or {}
    db.channels[channel] = row
    row[kind] = (row[kind] or 0) + 1
    if kind == "deferred" then return end
    local event = { channel = channel, at = GetServerTime() }
    if kind == "sentRequests" or kind == "sentReports" then
        db.lastSent = event
    elseif kind == "requests" or kind == "reports" then
        db.lastReceived = event
    elseif kind == "confirmed" or kind == "tentative" then
        event.path, event.verified = detail, kind == "confirmed"
        db.lastAccepted = event
    elseif reasons[detail] then
        db.reasons[detail] = (db.reasons[detail] or 0) + 1
        event.reason, db.lastRejected = detail, event
    end
end

local function age(at)
    local seconds = math.max(0, math.floor(GetServerTime() - at))
    if seconds == 0 then return "just now" end
    if seconds < 60 then return seconds .. "s ago" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. "h ago" end
    return math.floor(seconds / 86400) .. "d ago"
end

local function last(event)
    return event and (labels[event.channel] .. " " .. age(event.at)) or "none"
end

local function failureLine(channel, event)
    local result = failureText[event.kind]
    if event.code then
        result = "code " .. tostring(event.code)
        -- Battle.net uses a different API. Only decode chat results with
        -- the client's own enum, and preserve unknown numbers verbatim.
        if channel ~= "BNET" and Enum and type(Enum.SendAddonMessageResult) == "table" then
            for name, number in pairs(Enum.SendAddonMessageResult) do
                if number == event.code and type(name) == "string" and name:match("^%a[%w_]*$") then
                    result = result .. " (" .. name .. ")"
                    break
                end
            end
        end
    end
    local line = channel .. " · last failed " .. (event.request and "request" or "report")
        .. " · " .. result .. " · " .. age(event.at)
    if event.build then line = line .. " · WoW " .. event.build end
    if event.sendable ~= nil then line = line .. (event.sendable and " · channel supported" or " · channel unavailable") end
    if event.lockdown ~= nil then line = line .. (event.lockdown and " · chat locked" or " · chat unlocked") end
    return line
end

function Stats.Report(printLine, status)
    local totals, lines = {}, {}
    for _, key in ipairs(fields) do totals[key] = 0 end
    for _, channel in ipairs(order) do
        local row = db.channels[channel]
        if row then
            for _, key in ipairs(fields) do totals[key] = totals[key] + (row[key] or 0) end
            lines[#lines+1] = string.format("%s · sent %d · requests in %d · reports in %d · accepted %d · skipped %d · failed sends %d",
                labels[channel], (row.sentRequests or 0) + (row.sentReports or 0), row.requests or 0, row.reports or 0,
                (row.confirmed or 0) + (row.tentative or 0), row.rejected or 0, row.failed or 0)
            if row.lastApiFailure then lines[#lines+1] = failureLine(channel, row.lastApiFailure) end
        end
    end
    printLine(status .. " · Saved totals for this character · started " .. age(db.since))
    printLine(string.format("Sent to WoW · requests %d · reports %d · delayed replies %d · last sent %s",
        totals.sentRequests, totals.sentReports, totals.deferred, last(db.lastSent)))
    printLine(string.format("Received · requests %d · reports %d · last received %s",
        totals.requests, totals.reports, last(db.lastReceived)))
    printLine(string.format("Accepted player timings · %d confirmed · %d tentative", totals.confirmed, totals.tentative))
    local event = db.lastAccepted
    if event and event.path then
        local ports = {}
        for _, stop in ipairs(ns.Paths[event.path].stops) do ports[#ports+1] = stop.name end
        printLine("Last accepted · " .. table.concat(ports, " / ") .. (event.verified and " (confirmed)" or " (tentative)") .. " · " .. last(event))
    end
    for _, line in ipairs(lines) do printLine(line) end
    if next(db.reasons) then
        local list = {}
        for key, n in pairs(db.reasons) do list[#list+1] = reasons[key] .. " " .. n end
        table.sort(list)
        printLine("Skipped or failed · " .. table.concat(list, " · "))
        local rejected = db.lastRejected
        if rejected and rejected.reason then printLine("Last issue · " .. reasons[rejected.reason] .. " · " .. last(rejected)) end
    end
    printLine("Delivery is unconfirmed. Server clock estimates are local. Clear totals with /doclock sync reset.")
end
