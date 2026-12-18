-- Current Forever has no YELL capability API. Simulate an upgrade
-- without changing the user's sharing preferences or saved diagnostics.
local ns = ...
local boat = "path-241"
local now, jobs, sends = 1797350400, {}, { GUILD = 0, PARTY = 0, BNET = 0, YELL = 0 }
local secret, result = {}, 0
function GetServerTime() return now end
function UnitFullName() return "Rider", "Realm" end
function issecretvalue(value) return value == secret end
function IsInGuild() return true end
function IsInGroup() return true end
function BNGetNumFriends() return 1 end
C_BattleNet = {
    GetFriendAccountInfo = function()
        return { gameAccountInfo = { gameAccountID = 12, isOnline = true, clientProgram = "WoW" } }
    end,
    SendGameData = function() sends.BNET = sends.BNET + 1 end,
}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(_, _, channel)
        sends[channel] = sends[channel] + 1
        if channel == "YELL" then return result == 0, result end
        return 0
    end,
}
C_Timer = { After = function(delay, run)
    jobs[#jobs + 1] = { due = now + delay, run = run }
end }
local function advance(seconds)
    now = now + seconds
    for i = #jobs, 1, -1 do
        if jobs[i].due <= now then table.remove(jobs, i).run() end
    end
end
local settings = { sharingStats = { channels = { YELL = { failed = 3,
    lastApiFailure = { kind = "code", code = 4, request = true, at = now - 60, build = "1.60.1.71542" },
} } } }
local function start()
    ns.SharingStats.Start(settings)
    assert(loadfile("DockOClock/Sync.lua"))("DockOClock", ns)
    assert(ns.Sync.Start())
    return ns.Sync, settings.sharingStats.channels
end
ns.Ledger.Open({}, "Realm")
local sync, channels = start()
assert(not sync.CanSendYell())
sync.Request()
advance(1)
advance(5) -- let the guild and party send slots reopen
assert(sends.GUILD == 1 and sends.PARTY == 1 and sends.BNET == 1 and sends.YELL == 0)
local first, last = ns.Paths[boat].stops[1], ns.Paths[boat].stops[2]
sync.Tick(first.dockX, first.dockY, first.map)
assert(ns.Ledger.Observe(boat, 62000))
sync.Publish(boat)
assert(sends.GUILD == 2 and sends.PARTY == 2 and sends.BNET == 2 and sends.YELL == 0)
local request = "~RR|v=1.0.3|m=20|h=000000"
sync.Receive("VYF1", request, "YELL", "Visitor")
assert(sync.Receive("VYF1", "~RS|ttl=0|d=302:80:0:abcd", "GUILD", "Guildie"))
assert(sync.Receive("VYF1", "~RS|ttl=0|d=303:70:0:beef", "YELL", "Sailor"))
assert(#jobs == 0 and channels.YELL.deferred == 0 and channels.YELL.failed == 3)
assert(channels.YELL.lastApiFailure.at == now - 66 and channels.YELL.tentative == 1)

-- Neither a failed check nor an unreadable result permits a test send.
advance(200)
for _, check in ipairs({
    function() return false end, function() error("unavailable") end,
    function() return secret end, function() return 1 end, function() return nil end,
}) do
    C_ChatInfo.IsSendableAddonMessageType = check
    sync.Request()
    assert(not sync.CanSendYell() and #jobs == 0)
end
local function supported(channel) return channel == "YELL" end
C_ChatInfo.IsSendableAddonMessageType = supported
sync.Tick(last.x, last.y, last.map)
assert(sync.CanSendYell() and #jobs == 0, "a disabled ride must not carry over")
sync.Request()
advance(1)
assert(sends.YELL == 1 and channels.YELL.sentRequests == 1 and channels.YELL.failed == 3)

-- Support can disappear between queueing a reply and its send slot.
sync.Receive("VYF1", request, "YELL", "Visitor")
assert(#jobs == 1 and channels.YELL.deferred == 1)
C_ChatInfo.IsSendableAddonMessageType = nil
advance(181)
assert(#jobs == 0 and sends.YELL == 1 and channels.YELL.failed == 3)

-- A temporary throttle permits another normal send after its cooldown.
-- A real InvalidChatType rejection stops all YELL sends until reload.
C_ChatInfo.IsSendableAddonMessageType = supported
local function publish(code)
    result = code
    advance(181)
    assert(ns.Ledger.Observe(boat, 62000))
    sync.Publish(boat)
end
publish(3)
assert(sends.YELL == 2 and sync.CanSendYell())
publish(0)
assert(sends.YELL == 3 and channels.YELL.sentReports == 1)
publish(4)
assert(sends.YELL == 4 and not sync.CanSendYell())
assert(channels.YELL.failed == 5 and channels.YELL.lastApiFailure.code == 4)
ns.SharingStats.Start(settings, true)
sync.Enabled(false)
sync.Enabled(true)
publish(0)
sync.Receive("VYF1", request, "YELL", "Visitor")
assert(#jobs == 0 and sends.YELL == 4 and not sync.CanSendYell())
assert(sends.GUILD == 6 and sends.PARTY == 6 and sends.BNET == 6)
sync = start()
sync.Request()
advance(1)
assert(sync.CanSendYell() and sends.YELL == 5)
