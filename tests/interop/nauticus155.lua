-- Load the original sender in an isolated Lua environment. Only the
-- encoded text crosses from the simulated Nauticus client to our receiver.
local ns, _, root = ...
local function noop() end
local client, api = {}, {}
api.CreateFrame = function()
    return { RegisterEvent = noop, SetScript = noop, SetPropagateKeyboardInput = noop }
end
api.WorldFrame = { HookScript = noop }
api.SlashCmdList = {}
api.C_Timer = { NewTicker = noop }
api.ChatFrame_AddMessageEventFilter = noop
api.LibStub = function() return { GetLocale = function() return {} end } end
api.GetNetStats = function() return 0, 0, 0, 0 end
api.NauticusClassic = client
api.math, api.string, api.table = math, string, table
api.strbyte, api.strchar, api.strlen, api.strsub = string.byte, string.char, string.len, string.sub
api.format, api.pairs, api.ipairs, api.type, api.tonumber = string.format, pairs, ipairs, type, tonumber
api._G = api
assert(loadfile(root .. "/NautComms.lua", "t", api))()
local values, packet
function client:DebugMessage() end
function client:GetKnownCycle(id)
    local row = values[id]
    if row then return row.elapsed / 1000.0, row.boots, row.swaps end
end
function client:SendMessage(msg) packet = msg end

local server = 1797350400
function GetServerTime() return server end
function UnitFullName() return "Passenger", "Harbor" end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return 0 end }
ns.Ledger.Open({}, "Harbor")
ns.Nauticus.Start("Harbor")
assert(ns.Nauticus.Enable(true))
for _, channel in ipairs({ "GUILD", "WIDE" }) do
    for sample = 1, 250 do
        values, packet = {}, nil
        for id = 1, 14 do
            if (id + sample) % 3 ~= 0 then
                values[id] = { elapsed = (sample * 45678 + 888 * id) % 6300000,
                    boots = (id + sample) % 5, swaps = (id * sample) % 7 }
            end
            client:RequestTransport(id, channel)
        end
        client:BroadcastTransportData(channel)
        local reports = assert(ns.NauticWire.Decode(assert(packet), channel == "WIDE"))
        for id = 1, 14 do
            local v, actual = values[id], reports[id]
            if v then
                assert(actual.elapsed == v.elapsed and actual.boots == v.boots and actual.swaps == v.swaps)
            else
                assert(not actual)
            end
        end
        server = server + 1
        if channel == "WIDE" then
            ns.Nauticus.Channel("NST1 " .. packet, "Sailor", nil, nil, nil, nil, nil, 8, "NauticusSync119")
        else
            ns.Nauticus.Receive("NauticSync", packet, channel, "Sailor")
        end
    end
end
local rows = ns.Departures.List(server)
assert(#rows == 25)
for _, row in ipairs(rows) do
    local raw = assert(ns.Nauticus.Get(row.path))
    assert(row.unconfirmed and not ns.Ledger.Get(row.path))
    if row.path == "path-11457" then
        assert(raw.transit == 12 and raw.period == 347000)
        assert(row.source == "Server clock" and ns.Standalone.Record(row.path).period == 378500)
    else
        assert(row.source == "Nauticus")
    end
end
