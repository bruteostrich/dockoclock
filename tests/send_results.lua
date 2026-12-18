-- Exercise repeated API return shapes on Guild. An InvalidChatType
-- response on YELL would disable further attempts for the session.
local ns = ...
local now, calls = 1797350400, 0
function GetServerTime() return now end
function GetBuildInfo() return "1.60.1", "71542" end
function UnitFullName() return "Rider", "Realm" end
function IsInGuild() return true end
local secret = {}
function issecretvalue(v) return v == secret end
local respond
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, text, channel)
        calls = calls + 1
        assert(prefix == "VYF1" and text:match("^~RS") and channel == "GUILD")
        return respond()
    end,
    IsSendableAddonMessageType = function() return false end,
    InChatMessagingLockdown = function() return false end,
}
Enum = { SendAddonMessageResult = { InvalidChatType = 4 } }
local settings = { sharingStats = { since = now - 180, channels = { GUILD = { failed = 1 } } } }
ns.SharingStats.Start(settings)
ns.Ledger.Open({}, "Realm")
assert(ns.Sync.Start())
local function report()
    local lines = {}
    ns.SharingStats.Report(function(line) lines[#lines+1] = line end, "sharing on")
    return table.concat(lines, "\n")
end
assert(not report():find("last failed", 1, true), "older saves cannot recover a missing code")
local function publish(fn)
    respond = fn
    now = now + 181
    local before = calls
    assert(ns.Ledger.Observe("path-241", 10000))
    ns.Sync.Publish("path-241")
    assert(calls == before + 1, "diagnostics must not add a send")
    return settings.sharingStats.channels.GUILD.lastApiFailure
end
local entry = publish(function() return false, 4 end)
assert(entry.code == 4 and entry.kind == "code" and entry.request == false and entry.at == now)
assert(entry.sendable == false and entry.lockdown == false)
assert(ns.Sync.Stats() == 0)
-- A failed submission still consumes the normal send slot.
assert(ns.Ledger.Observe("path-303", 40000))
ns.Sync.Publish("path-303")
assert(calls == 1)
ns.SharingStats.Start(settings)
local text = report()
assert(text:find("GUILD · last failed report · code 4 (InvalidChatType)", 1, true))
assert(text:find("channel unavailable", 1, true) and text:find("chat unlocked", 1, true))
-- No enum, unknown code, restricted capability and an unavailable check.
Enum = nil
C_ChatInfo.IsSendableAddonMessageType = function() error("private") end
C_ChatInfo.InChatMessagingLockdown = function() return secret end
entry = publish(function() return 97 end)
assert(entry.code == 97 and entry.sendable == nil and entry.lockdown == nil)
assert(report():find("code 97", 1, true))
entry = publish(function() return false end)
assert(entry.kind == "false" and not entry.code and report():find("API returned false", 1, true))
entry = publish(function() error("private player name and message") end)
assert(entry.kind == "exception" and not entry.code and not report():find("private", 1, true))
for _, v in pairs(entry) do assert(not tostring(v):find("private", 1, true)) end
entry = publish(function() return secret end)
assert(entry.kind == "restricted" and not entry.code)
assert(ns.Sync.Stats() == 0)
-- Successful sends preserve the failure for the next inspection.
for _, success in ipairs({function() return 0 end, function() return true end, function() end}) do
    assert(publish(success) == entry)
end
assert(ns.Sync.Stats() == 3)
assert(settings.sharingStats.channels.GUILD.sentReports == 3)
assert(settings.sharingStats.channels.GUILD.failed == 6 and calls == 8)
