-- Exercise Battle.net through Main's event frame as well as Sync's send counters.
local _, loadAddon = ...
local now, combat, result = 1797350400, false, false
local frame, calls = { events = {} }, {}
function frame:RegisterEvent(name) self.events[name] = true end
function frame:UnregisterEvent(name) self.events[name] = nil end
function frame:SetScript(name, fn) self[name] = fn end
function CreateFrame() return frame end
SlashCmdList = {}
function GetServerTime() return now end
function GetRealmName() return "Forever" end
function UnitFullName() return "Rider", "Forever" end
function InCombatLockdown() return combat end
function BNGetNumFriends() return 1, 1 end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function() return false end, -- Isolate successful Battle.net sends.
}
C_BattleNet = {
    GetFriendAccountInfo = function()
        return { gameAccountInfo = { gameAccountID = 42, isOnline = true, clientProgram = "WoW" } }
    end,
    SendGameData = function(id, prefix, text)
        calls[#calls + 1] = { id = id, prefix = prefix, text = text }
        return result
    end,
}

local ns = loadAddon()
frame:OnEvent("PLAYER_LOGIN")
assert(frame.events.BN_CHAT_MSG_ADDON, "standalone sharing should register Battle.net")

local function publish()
    now = now + 181 -- Clear the per-route publish cooldown between attempts.
    assert(ns.Ledger.Observe("path-241", 42000))
    ns.Sync.Publish("path-241")
end
publish()
assert(#calls == 1 and calls[1].id == 42 and calls[1].prefix == "VYF1")
assert(ns.Sync.Stats() == 0, "explicit false is a failed Battle.net send")
combat, result = true, true
publish()
assert(#calls == 1 and ns.Sync.Stats() == 0, "no Battle.net sends during combat")
combat = false
publish()
assert(#calls == 2 and ns.Sync.Stats() == 1, "Battle.net sends resume after combat")

local wire = "~RS|ttl=0|rs=NORMAL|d=302:80:0:abcd"
function issecretvalue(value) return value == 99 end
for _, id in ipairs({ 0, -1, 1.5, 0/0, math.huge, -math.huge, 4294967296.0, 99 }) do
    assert(not ns.Sync.ReceiveFriend("VYF1", wire, id), "reject invalid sender " .. tostring(id))
end
assert(not ns.Ledger.Get("path-302"))
frame:OnEvent("BN_CHAT_MSG_ADDON", "VYF1", wire, "WHISPER", 42)
local record = assert(ns.Ledger.Get("path-302"), "Main should read the fourth event argument as sender ID")
local path = ns.Paths["path-302"]
assert(record.verified and record.tier == 2 and record.periodMs == path.period)
assert(record.epochMs == ns.Ledger.Rebase(path.vyf, path, 80000, record.seenAt))
