-- Simulate both versions of CHAT_MSG_ADDON through the real event handler.
local _, loadAddon = ...
local now, frame, tick, sent = 1797350400, nil, nil, {}
local own, first, second = "Player-1-01010101", "Player-2-02020202", "Player-2-03030303"
local hidden = {}
local player, guid = hidden, hidden
function issecretvalue(v) return v == hidden end
function GetServerTime() return now end
function GetTime() return now - 1797300000 end
function GetRealmName() return "Realm" end
function UnitFullName() return player, "Realm" end
function UnitName() error("identity unavailable") end
function UnitGUID() return guid end
function IsInGuild() return true end
function CreateFrame()
    frame = { events = {} }
    function frame:RegisterEvent(e) self.events[e] = true end
    function frame:UnregisterEvent(e) self.events[e] = nil end
    function frame:SetScript(k, fn) self[k] = fn end
    return frame
end
SlashCmdList = {}
C_Timer = { NewTimer = function(_, fn)
    tick = fn
    return { Cancel = function() tick = nil end }
end }
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(tag, wire, channel)
        sent[#sent+1] = wire
        return 0
    end,
}
local function fire(event, ...)
    if frame.events[event] then frame:OnEvent(event, ...) end
end
local function addon(tag, data, channel, sender, senderGUID)
    fire("CHAT_MSG_ADDON", tag, data, channel, sender, "", 0, 0, "", 0, senderGUID)
end

-- The login restriction clears after entering the world. Existing polling
-- must resume sharing without another login, a settings edit or a new timer.
local ns = loadAddon()
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD")
assert(not ns.Sync.Enabled() and not frame.events.CHAT_MSG_ADDON and #sent == 0)
player = "Rider"
tick()
assert(ns.Sync.Enabled() and frame.events.CHAT_MSG_ADDON and frame.events.BN_CHAT_MSG_ADDON)
assert(#sent == 1 and sent[1]:match("^~RR|"))
tick()
assert(#sent == 1)

local stats = DockOClockDB.sharingStats
local function report(channel, sender, id, path, origin)
    local wire = "~RS|ttl=0|d=" .. path .. ":70:0:" .. origin
    addon("VYF1", wire, channel, sender, id)
end
-- No reliable way to exclude ourselves if our GUID is also restricted.
report("GUILD", hidden, first, 241, "aaaa")
assert(not ns.Ledger.Get("path-241"))
guid = own
report("GUILD", "Different", own, 241, "aaaa")
report("GUILD", hidden, own, 241, "aaaa")
report("GUILD", "Sailor", hidden, 241, "aaaa")
report("GUILD", "Sailor", 42, 241, "aaaa")
assert(not ns.Ledger.Get("path-241"))
report("GUILD", "Rider-OtherRealm", first, 241, "aaaa")
assert(ns.Ledger.Get("path-241").verified)
report("GUILD", hidden, first, 292, "aaaa")
assert(not ns.Ledger.Get("path-292") and stats.reasons.flood == 1)
report("GUILD", hidden, second, 292, "aaaa")
assert(ns.Ledger.Get("path-292").verified)

-- Changing a name or relay origin must not give one rider a second vote.
report("YELL", "Deckhand", first, 302, "1001")
assert(not ns.Ledger.Get("path-302").verified)
now = now + 1
report("YELL", hidden, first, 302, "2002")
assert(not ns.Ledger.Get("path-302").verified)
report("YELL", hidden, second, 302, "3003")
assert(ns.Ledger.Get("path-302").verified)

-- Nauticus can listen even when Voyager handles the VYF1 transport.
ns.Sync.Enabled(false)
local direct = "KWN4 4 C:^a7:0 xb5rM"
addon("NauticSync", direct, "PARTY", "Another", own)
assert(not ns.Nauticus.Get("path-11457"))
addon("NauticSync", direct, "PARTY", hidden, first)
assert(ns.Nauticus.Get("path-11457"))
ns.Sync.Enabled(true)
-- Legacy event payload has no sender GUID. Battle.net still supplies
-- a numeric game account ID in a different event.
local wire = "~RS|ttl=0|d=285:80:0:abcd"
fire("CHAT_MSG_ADDON", "VYF1", wire, "GUILD", "Rider-Realm")
assert(not ns.Ledger.Get("path-285"))
fire("CHAT_MSG_ADDON", "VYF1", wire, "GUILD", "Peer-Realm")
assert(ns.Ledger.Get("path-285").verified)
fire("BN_CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|rs=NORMAL|d=301:80:0:abcd", "WHISPER", 42)
assert(ns.Ledger.Get("path-301").tier == 2)

-- Identity keys must stay in memory and out of saved data and messages.
local function check(v)
    if type(v) == "table" then
        for key, value in pairs(v) do check(key); check(value) end
    elseif type(v) == "string" then
        assert(not v:find("Player-", 1, true) and not v:find("Deckhand", 1, true))
    end
end
check({DockOClockDB, DockOClockSightings, DockOClockNauticus, sent})

-- The optional Hardcore flag overrides ambiguous realm names. Older
-- clients and restricted API results keep Voyager's realm-name mapping.
local function testRuleset(realm, fn, expected)
    C_GameRules = { IsHardcoreActive = fn }
    function GetRealmName() return realm end
    local client = loadAddon()
    fire("PLAYER_LOGIN")
    local function friendPacket(rs)
        return "~RS|ttl=0|rs=" .. rs .. "|d=303:70:0:abcd"
    end
    assert(not client.Sync.ReceiveFriend("VYF1", friendPacket("UNKNOWN"), 11))
    assert(client.Sync.ReceiveFriend("VYF1", friendPacket(expected), 12))
end
testRuleset("Realm", function() return true end, "HC")
testRuleset("Realm PvP", function() return false end, "PVP")
testRuleset("Realm RP", function() return hidden end, "RP")
testRuleset("Realm HC", function() error("unavailable") end, "HC")
testRuleset("Realm PvP Classic", nil, "PVP")

-- Disabling sharing while waiting for a name cancels recovery.
player = hidden
local optedOut = loadAddon()
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD")
local prior = #sent
function print() end
SlashCmdList.DOCKOCLOCK("sync off")
player = "Rider"
tick()
assert(not frame.events.CHAT_MSG_ADDON and not optedOut.Sync.Enabled() and #sent == prior)
