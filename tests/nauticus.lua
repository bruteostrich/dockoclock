-- Real event handler, simulated WoW transport. Nothing is sent by Nauticus.
local _, loadAddon = ...
local frame, now, realm = nil, 1797350400, "Harbor"
local messages, prefixes, sent = {}, {}, {}
local secret = {}
function issecretvalue(v) return v == secret end
function GetServerTime() return now end
function GetTime() return now - 1797300000 end
function GetRealmName() return realm end
function UnitFullName() return "Rider", realm end
function UnitFactionGroup() return "Horde" end
function UnitPosition() return 1974.3, 1001.6, 0, 2991 end
function IsInGuild() return true end
function print(s) messages[#messages + 1] = s end
function CreateFrame()
    frame = { events = {} }
    function frame:RegisterEvent(e) self.events[e] = true end
    function frame:UnregisterEvent(e) self.events[e] = nil end
    function frame:SetScript(k, fn) self[k] = fn end
    return frame
end
SlashCmdList = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(tag)
        local duplicate = prefixes[tag]
        prefixes[tag] = true
        return duplicate and 1 or 0
    end,
    SendAddonMessage = function(prefix, packet)
        assert(prefix == "VYF1")
        sent[#sent+1] = packet
        return 0
    end,
}
function JoinChannelByName() error("must not join channels") end
function SendChatMessage() error("must not send chat") end
local function fire(event, ...)
    if frame.events[event] then frame:OnEvent(event, ...) end
end
local function login()
    local client = loadAddon()
    fire("PLAYER_LOGIN")
    return client
end
local function wide(text, channel)
    fire("CHAT_MSG_CHANNEL", text, "Visitor", nil, nil, nil, nil, nil, 7, channel)
end
local direct = "KWN4 4 C:^a7:0 xb5rM" -- transit 12, elapsed 100 seconds
local safe = "NST1 KWN4 4 1,4:wiF,5:6[5:0,B:&k4::1,C:/'7:0 vw#vl"
local path, a, b = "path-11457", "airship-zephras-mulgore:a", "airship-zephras-mulgore:b"
local c = login()
local function byStop(arrivals)
    local rows, indexed = c.Departures.List(now, false, arrivals), {}
    assert(#rows == 25)
    for _, row in ipairs(rows) do
        assert(not indexed[row.key])
        indexed[row.key] = row
    end
    return indexed
end
assert(prefixes.NauticSync and prefixes.VYF1)
assert(frame.events.CHAT_MSG_ADDON and frame.events.CHAT_MSG_CHANNEL)
for _, bad in ipairs({ "WHISPER", "BNET", "CHANNEL", "SAY", secret }) do
    fire("CHAT_MSG_ADDON", "NauticSync", direct, bad, "Crew")
end
for _, bad in ipairs({ "Rider", "Rider-Harbor", secret }) do
    fire("CHAT_MSG_ADDON", "NauticSync", direct, "PARTY", bad)
end
fire("CHAT_MSG_ADDON", secret, direct, "RAID", "Other")
fire("CHAT_MSG_ADDON", "NauticSync", secret, "RAID", "Other")
fire("CHAT_MSG_ADDON", "Other", direct, "RAID", "Other")
wide(safe, "General")
wide(safe, secret)
wide(secret, "NauticusSync119")
wide(safe:sub(6), "NauticusSync119")
assert(not c.Nauticus.Get(path) and not next(DockOClockNauticus.Harbor))
for _, row in pairs(byStop()) do assert(row.unconfirmed and row.source == "Server clock") end
fire("CHAT_MSG_ADDON", "NauticSync", direct, "YELL", "Other")
local estimate = assert(c.Nauticus.Get(path))
assert(not estimate.verified and estimate.source == "Nauticus" and estimate.transit == 12)
assert(not c.Ledger.Get(path) and not next(DockOClockSightings.Harbor))
-- Transit 12 remains queryable, but its 347s circuit and 30s island
-- stop cannot replace the measured 378.5s schedule on any board.
local rawA, rawD = c.Standalone.Predict(a, estimate, now)
assert(rawA == 247 and rawD == 277)
local rows, arrivals = byStop(), byStop(true)
assert(rows[b].source == "Server clock" and rows[b].seconds == 113)
assert(rows[a].source == "Server clock" and rows[a].seconds == 276 and rows[a].unconfirmed)
assert(arrivals[a].seconds == 52 and arrivals[a].destination == "Mulgore")
assert(arrivals[b].seconds == 215 and arrivals[b].unconfirmed)
assert(c.Signs.SavedRow(a, nil, GetTime(), now).state.text == "Arrives in ~3:35")
SlashCmdList.DOCKOCLOCK("sync")
assert(messages[#messages]:find("Nauticus listening · 0 estimates · Server clock 12 estimates", 1, true))
fire("CHAT_MSG_ADDON", "VYF1", "~RR|v=1.0.3|m=8|h=000000", "GUILD", "Crew")
c.Sync.Publish(path)
assert(#sent == 0 and not c.Ledger.Origin(path), "Nauticus leaked to VYF1")

-- Toggling reception leaves prior clocks intact and isolates other realms.
SlashCmdList.DOCKOCLOCK("sync off")
assert(not frame.events.CHAT_MSG_ADDON and not frame.events.CHAT_MSG_CHANNEL)
wide(safe, "NauticusSync119")
assert(not c.Nauticus.Receive("NauticSync", direct, "GUILD", "Sailor"))
assert(not c.Nauticus.Get("path-241"))
now = now + 247
c = login()
local active = c.Standalone.Read({}, GetTime())
assert(active[a].state.text == "Leaves in ~0:29" and active[a].record.source == "Server clock")
assert(c.Nauticus.Get(path).transit == 12)
realm = "Elsewhere"
c = login()
assert(not c.Nauticus.Get(path) and c.ServerClock.Status() == "Server clock 12 estimates")
realm = "Harbor"
c = login()
SlashCmdList.DOCKOCLOCK("sync on")
wide(safe, "NauticusSync119")
assert(c.Nauticus.Get("path-241") and c.Nauticus.Get(path))
SlashCmdList.DOCKOCLOCK("sync")
assert(messages[#messages]:find("Nauticus listening · 3 estimates · Server clock 9 estimates", 1, true))
-- The ship left Ratchet a minute ago. Both directions and the arrival
-- board must now use the received transit 4 clock.
local bay, ratchet = "boat-bootybay-ratchet:a", "boat-bootybay-ratchet:b"
rows, arrivals = byStop(), byStop(true)
assert(rows[bay].source == "Nauticus" and rows[bay].seconds == 107 and rows[bay].unconfirmed)
assert(rows[ratchet].source == "Nauticus" and rows[ratchet].seconds == 291)
assert(arrivals[bay].seconds == 231 and arrivals[ratchet].seconds == 47)
assert(c.Signs.SavedRow(bay, nil, GetTime(), now).state.text == "Arrives in ~0:47")
assert(rows[a].source == "Server clock" and rows[a].seconds == 29)
assert(not c.Nauticus.Get("path-302"), "a requested route acquired a timer")
assert(c.Ledger.Observe(path, now * 1000.0 - c.Paths[path].stops[2].arrival))
local ride = c.Ledger.Get(path)
now = now + 86400
assert(c.Standalone.Record(path) == ride)
assert(not c.Nauticus.Receive("NauticSync", direct, "PARTY", "Mate"))
assert(c.Standalone.Record(path) == ride and c.Nauticus.Get("path-241"))

-- Optional local Nauticus must report a new sync on this realm. Its
-- account-wide startup snapshot or another route model is insufficient.
local stamp, elapsed, boots = now-1, 0, 0
NauticusClassic = {
    DEFAULT_PREFIX = "NauticSync", rtts = { [13] = 353 },
    GetLastSync = function(_, id) assert(id == 13) return stamp end,
    GetKnownCycle = function() return elapsed, boots, 0 end,
}
c = login()
local alliance = "path-11398"
local function sample()
    now = now + 3
    c.Nauticus.Poll(now)
end
sample()
assert(not c.Nauticus.Get(alliance))
NauticusClassic.rtts[13], stamp = 358.672, now
sample()
assert(not c.Nauticus.Get(alliance))
NauticusClassic.rtts[13], stamp, elapsed = 353, now, 9000
sample()
assert(not c.Nauticus.Get(alliance), "stale incoming cycle")
stamp, elapsed = now, 0
sample()
local current = assert(c.Nauticus.Get(alliance))
assert(current.epochMs == now * 1000.0 and not c.Ledger.Get(alliance))
stamp, elapsed, boots = now, 1, 3
sample()
assert(c.Nauticus.Get(alliance) == current, "a worse repeat displaced a fresh cycle")
NauticusClassic.GetLastSync = function() error("addon not ready") end
sample()
assert(c.Nauticus.Get(alliance) == current)

-- With Voyager installed we only register the passive NauticSync prefix.
-- A timed API result and then a saved Voyager report both outrank it.
realm, prefixes, sent, NauticusClassic = "Both", {}, {}, nil
local available
VoyagerForeverAPI = {
    GetAPIVersion = function() return 1 end,
    GetAllServices = function() return {{id="airship-zephras-mulgore", kind="airship",
        from="Valanaar Skydocks", to="Mulgore", oneWay=false}} end,
    GetLocalDepartures = function() return {{id="airship-zephras-mulgore", side="a",
        kind="airship", distanceYards=10}} end,
    GetNextArrival = function() return 9, 39, available, 1, path, 0 end,
}
c = login()
assert(prefixes.NauticSync and not prefixes.VYF1)
-- Neither an unrelated addon table nor transit 12 should change the
-- built-in Mulgore estimate when Voyager has no timing.
OneForAll = { TRANSPORT_TIMES = { routes = {
    ZI_MU = { period = 300, q = 25, {0, 60}, {175, 205} },
} } }
local fallback = c.Voyager.Read({}, GetTime())[a]
assert(fallback.record.source == "Server clock" and fallback.state.text:find("~"))
SlashCmdList.DOCKOCLOCK("sync")
assert(messages[#messages]:find("Server clock 12 estimates", 1, true))
fire("CHAT_MSG_ADDON", "NauticSync", direct, "RAID", "Friend")
assert(c.Nauticus.Get(path).transit == 12)
assert(c.Voyager.Read({}, GetTime())[a].state.text == fallback.state.text)
available = true
assert(c.Voyager.Read({}, GetTime())[a].state.text == "Arrives in 0:09")
assert(c.Ledger.Import(path, 0, now, 2, true))
assert(c.Standalone.Record(path).source == "voyager")
SlashCmdList.DOCKOCLOCK("sync off")
assert(not frame.events.CHAT_MSG_ADDON and not next(sent))
