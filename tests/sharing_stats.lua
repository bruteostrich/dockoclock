-- Use the actual event and slash handlers. The simulated transport records
-- attempts without contacting any other client.
local _, loadAddon = ...
local now, frame, jobs, messages, sent = 1797350400, nil, {}, {}, {}
function GetServerTime() return now end
function GetTime() return now - 1797300000 end
function GetRealmName() return "Forever" end
function GetBuildInfo() return "1.60.2", "71347" end
function UnitFullName() return "TestRider", "Forever" end
function IsInGuild() return true end
function print(text) messages[#messages+1] = text end
function CreateFrame()
    frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(k, fn) self[k] = fn end
    return frame
end
SlashCmdList = {}
Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, InvalidChatType = 4 } }
C_ChatInfo = {
    IsSendableAddonMessageType = function(channel) return channel == "YELL" end,
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, packet, channel)
        assert(prefix == "VYF1")
        sent[#sent+1] = packet
        return channel == "GUILD" and 0 or 3
    end,
}
C_Timer = { After = function(delay, fn)
    jobs[#jobs+1] = { at = now+delay, run = fn }
end }
local function advance(seconds)
    now = now + seconds
    for i = #jobs, 1, -1 do
        if jobs[i].at <= now then table.remove(jobs, i).run() end
    end
end
local function fire(event, ...)
    if frame.events[event] then frame:OnEvent(event, ...) end
end
local function login()
    jobs = {}
    local ns = loadAddon()
    fire("PLAYER_LOGIN")
    return ns
end
local function command(text)
    local pending, attempts = #jobs, #sent
    messages = {}
    SlashCmdList.DOCKOCLOCK("sync " .. text)
    assert(#jobs == pending and #sent == attempts, "diagnostics generated traffic")
    assert(#messages > 0)
    return table.concat(messages, "\n"):lower()
end

local ns = login()
local stats = assert(DockOClockDB.sharingStats)
local since = now
assert(stats.since == since and #sent == 0)
advance(12)
advance(1)
assert(#sent == 2 and stats.channels.GUILD.sentRequests == 1)
assert(stats.channels.YELL.failed == 1 and (stats.channels.YELL.sentRequests or 0) == 0)
local failure = assert(stats.channels.YELL.lastApiFailure)
assert(failure.code == 3 and failure.at == now and failure.request and failure.build == "1.60.2.71347")
assert(failure.sendable and failure.lockdown == nil and not stats.channels.GUILD.lastApiFailure)
assert(command("stats"):find("yell enabled", 1, true), "throttling must not disable YELL")
local request = "~RR|v=1.0.3|m=2|h=000000"
fire("CHAT_MSG_ADDON", "OtherPrefix", request, "GUILD", "TestVisitor")
fire("CHAT_MSG_ADDON", "VYF1", request, "GUILD", "TestRider-Forever")
assert((stats.channels.GUILD.requests or 0) == 0 and (stats.channels.GUILD.rejected or 0) == 0)
assert(stats.reasons.api == 1 and not stats.lastReceived)

-- An incoming request can queue a reply, but is never an accepted timing.
assert(ns.Ledger.Observe("path-11391", 73000))
fire("CHAT_MSG_ADDON", "VYF1", request, "GUILD", "TestVisitor")
assert(stats.channels.GUILD.requests == 1 and not stats.lastAccepted)
assert(stats.channels.GUILD.deferred == 1 and #sent == 2)
advance(5)
assert(stats.channels.GUILD.sentReports == 1 and #sent == 3)

-- Each packet can change multiple clocks. Public reports start tentative.
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=241:70:1:beef,292:30:1:beef", "GUILD", "TestVisitor")
assert(stats.channels.GUILD.reports == 1 and stats.channels.GUILD.confirmed == 2)
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=293:42:1:deed,302:88:2:deed", "YELL", "TestVisitor")
assert(stats.channels.YELL.reports == 1 and stats.channels.YELL.tentative == 2)
assert(stats.lastAccepted.channel == "YELL" and not stats.lastAccepted.verified)
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=293:42:0:feed", "YELL", "SecondRider")
assert(stats.channels.YELL.confirmed == 1 and stats.lastAccepted.verified)
fire("BN_CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|rs=NORMAL|d=285:22:0:abcd", "WHISPER", 918273)
local acceptedAt = now
assert(stats.channels.BNET.confirmed == 1 and stats.lastAccepted.path == "path-285")
assert(stats.lastAccepted.channel == "BNET" and stats.lastAccepted.at == acceptedAt)
advance(1)
-- One report can contain more than one reason for keeping existing clocks.
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=241:70:2:beef,11391:12:0:beef,285:7:7300:beef", "GUILD", "TestVisitor")
assert(stats.channels.GUILD.reports == 2 and stats.channels.GUILD.confirmed == 2)
assert(stats.reasons.duplicate == 1 and stats.reasons.priority == 1 and stats.reasons.expired == 1)
fire("CHAT_MSG_ADDON", "VYF1", "~Rprivate-bad-data", "PARTY", "TestVisitor")
assert(stats.reasons.format == 1 and stats.lastAccepted.at == acceptedAt)
assert(stats.lastRejected.channel == "PARTY")
local function checkPrivacy(t)
    for k, v in pairs(t) do
        local data = tostring(k) .. " " .. (type(v) == "table" and "" or tostring(v))
        for _, private in ipairs({"TestVisitor", "TestRider", "SecondRider", "918273", "beef", "~R", "private-bad-data"}) do
            assert(not data:find(private, 1, true), "private field in saved diagnostics")
        end
        if type(v) == "table" then checkPrivacy(v) end
    end
end
checkPrivacy(stats)

-- Per-character history survives a reload while the original session
-- counters start over. Reading or resetting diagnostics leaves sharing alone.
stats.channels.TestVisitor = { confirmed = 5 }
stats.channels.GUILD.tentative = "bad"
stats.channels.YELL.lastApiFailure.raw = "private-bad-data"
stats.reasons.TestVisitor = 15
stats.lastAccepted.sender = "TestVisitor"
C_ChatInfo.IsSendableAddonMessageType = nil
ns = login()
stats = DockOClockDB.sharingStats
checkPrivacy(stats)
assert((stats.channels.GUILD.tentative or 0) == 0)
assert(stats.since == since and stats.channels.GUILD.confirmed == 2)
assert(stats.lastAccepted.at == acceptedAt and stats.channels.BNET.confirmed == 1)
local sentCount, receivedCount = ns.Sync.Stats()
assert(sentCount == 0 and receivedCount == 0)
local report = command("stats")
assert(report:find("yell · last failed request · code 3 (addonmessagethrottle)", 1, true))
assert(report:find("wow 1.60.2.71347", 1, true))
assert(report:find("sharing on · yell unavailable", 1, true), "show current support separately from saved errors")
assert(stats.channels.YELL.lastApiFailure.code == 3 and not stats.channels.GUILD.lastApiFailure)
for _, word in ipairs({"guild", "battle.net", "nearby", "confirmed", "tentative", "malformed", "orgrimmar"}) do
    assert(report:find(word, 1, true), word)
end
-- A matching refresh updates the confirmation count and translates the
-- wire offset at the new timestamp without a new relay.
local previous = ns.Ledger.Get("path-241")
advance(1200)
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=241:70:0:beef", "GUILD", "TestVisitor")
local refreshed = ns.Ledger.Get("path-241")
local boat = ns.Paths["path-241"]
assert(refreshed.verified and refreshed.seenAt == now and refreshed.source == previous.source)
assert(refreshed.epochMs == ns.Ledger.Rebase(boat.vyf, boat, 70000, now))
assert(stats.channels.GUILD.confirmed == 3 and stats.lastAccepted.verified)
SlashCmdList.DOCKOCLOCK("sync off")
fire("CHAT_MSG_ADDON", "VYF1", request, "GUILD", "TestVisitor")
assert(stats.channels.GUILD.requests == 1 and not ns.Sync.Enabled())
local before = ns.Ledger.Get("path-285")
command("reset")
stats = DockOClockDB.sharingStats
assert(stats.since == now and not stats.lastAccepted and not next(stats.reasons))
assert(not stats.channels.YELL and not command("stats"):find("last failed", 1, true))
assert(not DockOClockDB.sync and not ns.Sync.Enabled() and ns.Ledger.Get("path-285") == before)
ns = login()
stats = DockOClockDB.sharingStats
assert(stats.since == now and not stats.lastAccepted)
assert(not stats.channels.GUILD or (stats.channels.GUILD.confirmed or 0) == 0)
assert(ns.Ledger.Get("path-285").epochMs == before.epochMs and ns.Ledger.Get("path-11391").source == "local")
assert(not ns.Sync.Enabled())

-- If Voyager takes over, a received packet is not a standalone success.
DockOClockDB.sync = true
VoyagerForeverAPI = {
    GetAPIVersion = function() return 1 end,
    GetAllServices = function()
        return {{ id = "boat-bootybay-ratchet", kind = "boat", from = "Booty Bay", to = "Ratchet" }}
    end,
    GetLocalDepartures = function() return {} end,
    GetNextArrival = function() end,
}
ns = login()
assert(not ns.Sync.Enabled() and command("stats"):find("voyager", 1, true))
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=301:42:0:feed", "GUILD", "TestVisitor")
assert(not ns.Ledger.Get("path-301") and not DockOClockDB.sharingStats.lastAccepted)
