local _, loadAddon = ...
local frames, messages, timer, clock, driver
local plates, guids, callbacks, rows = {}, {}, {}, {}
local secret = "Creature-0-1-2-3-9559-RESTRICTED"
local one, two = "nameplate1", "nameplate2"

UIParent = { shown = true }
function UIParent:GetWidth() return 1200 end
function UIParent:GetHeight() return 800 end
function UIParent:GetEffectiveScale() return 1 end
STANDARD_TEXT_FONT = "font"
SlashCmdList = {}
print = function(text) messages[#messages + 1] = text end
function GetTime() return clock end
function GetServerTime() return 1797350400 + math.floor(clock) end
function GetNormalizedRealmName() return "Harbor" end
function UnitFactionGroup() return "Horde" end
function issecretvalue(value) return value == secret end
function UnitGUID(unit) return guids[unit] end
C_Map = { GetBestMapForUnit = function() return 1434 end }
C_NamePlate = {
    GetNamePlates = function() return plates end,
    GetNamePlateForUnit = function(unit) return plates[unit] end,
}
C_NamePlateManager = {
    IsNamePlateUnitBehindCamera = function(unit) return plates[unit].behind end,
}
C_Timer = {}
function C_Timer.NewTimer(delay, callback)
    assert(not timer, "two simultaneous polls")
    timer = { delay = delay, callback = callback }
    function timer:Cancel()
        assert(self == timer)
        timer = nil
    end
    return timer
end
local function tick(expected)
    assert(timer and timer.delay == expected, "unexpected time to next poll")
    local t, start = timer, clock
    if t.delay > 0 then
        -- Advance the actual animation handlers between polls. Nameplate churn
        -- and animation must leave the one-second timing sample scheduled.
        for i = 1, 4 do
            clock = start + t.delay * i / 4
            for _, frame in ipairs(frames) do
                if frame.shown and frame.onUpdate then frame:onUpdate(t.delay / 4) end
            end
        end
        assert(timer == t)
    end
    timer = nil
    t.callback()
end

local function noop() end
local function region(frame)
    local item = { shown = true, SetAllPoints = noop, SetColorTexture = noop, SetHeight = noop,
        SetPoint = noop, ClearAllPoints = noop, SetSize = noop, SetVertexColor = noop,
        SetJustifyH = noop, SetFont = noop }
    function item:Show() self.shown = true end
    function item:Hide() self.shown = false end
    function item:SetTexture(path) self.texture = path end
    function item:SetTexCoord() frame.crops = frame.crops + 1 end
    function item:SetText(text) self.text = text end
    function item:SetTextColor(r, g, b) self.rgb = { r, g, b } end
    return item
end
function CreateFrame(_, _, parent)
    local frame = { parent = parent, shown = true, crops = 0, events = {},
        CreateTexture = region, CreateFontString = region }
    frames[#frames + 1] = frame
    function frame:SetScript(name, fn)
        if name == "OnEvent" then
            assert(not driver or driver == self)
            driver, self.onEvent = self, fn
        else
            assert(name == "OnUpdate" and self ~= driver)
            self.onUpdate = fn
        end
    end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return self.shown and self.parent.shown end
    function frame:EnableMouse(enabled) assert(not enabled) end
    function frame:SetSize(w, h) self.width, self.height = w, h end
    function frame:SetScale(scale) self.scale = scale end
    function frame:SetParent(p) self.parent = p end
    function frame:ClearAllPoints() self.anchor = nil end
    function frame:SetPoint(_, anchor, _, _, y)
        assert(anchor ~= UIParent, "screen-anchored panel created")
        self.anchor, self.offset = anchor, y
    end
    function frame:GetRect() return 100, self.parent.y or 200, self.width, self.height end
    function frame:GetEffectiveScale() return self.scale or 1 end
    return frame
end

-- Observe complete incoming text even while the displayed glyphs are changing.
-- Run the real renderer and keep the observation on the mock frame only.
local function observe(display)
    local create, update, clear = display.CreateBillboard, display.Update, display.Clear
    display.CreateBillboard = function(plate)
        local board = create(plate)
        board.frame.clears = 0
        return board
    end
    display.Update = function(board, destination, state, ...)
        update(board, destination, state, ...)
        board.frame.destination, board.frame.countdown = destination, state.text
        board.frame.displayTitle, board.frame.displayClock = board.destination.text, board.clock.text
    end
    display.Clear = function(board)
        clear(board)
        local frame = board.frame
        frame.destination, frame.countdown = nil, nil
        frame.clears = frame.clears + 1
    end
end

-- Inspect even hidden frames so a panel or a stale attachment can't be
-- masked by a hidden parent.
local function checkBillboards(expected)
    local count = 0
    for _, frame in ipairs(frames) do
        if frame ~= driver then
            assert(frame.clears, "unexpected panel created")
            if frame.shown then
                local plate = frame.parent
                assert(plate == plates[plate.namePlateUnitToken] and plate.shown and frame.anchor == plate,
                    "orphaned billboard")
                assert(frame.destination and frame.countdown)
                count = count + 1
            else
                assert(frame.parent == UIParent and not frame.anchor)
                assert(not frame.destination and not frame.countdown and not frame.onUpdate,
                    "a released billboard is still running")
            end
        end
    end
    assert(count == expected, "expected " .. expected .. " billboards, got " .. count)
end
local function label(text)
    local result
    for _, frame in ipairs(frames) do
        if frame.shown and frame.destination == text then
            assert(not result, "duplicate live label for " .. text)
            result = frame
        end
    end
    return result
end
local function check(destination, countdown, plate)
    local row = assert(label(destination), "missing " .. destination)
    assert(row.countdown == countdown, row.countdown)
    assert(plate and row.parent == plate and row.anchor == plate)
    return row
end
local function attach(unit, id)
    local plate = { namePlateUnitToken = unit, shown = true }
    function plate:IsVisible() return self.shown end
    guids[unit] = "Creature-0-1-2-3-" .. id .. "-00001"
    plates[unit] = plate
    return plate
end
local function fire(event, ...)
    if driver.events[event] then driver:onEvent(event, ...) end
end
local function login(api)
    VoyagerForeverAPI = api
    frames, messages, timer, clock, driver = {}, {}, nil, 0, nil
    callbacks = {}
    observe(loadAddon().Display)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
    return assert(SlashCmdList.DOCKOCLOCK)
end

-- With neither Voyager nor messaging available, keep sampling silently.
local command = login(nil)
assert(timer and #messages == 0)
fire("PLAYER_ENTERING_WORLD")
assert(#messages == 0)
for i, expected in ipairs({
    "Arrives in 1:24", "Board now · Leaves in 0:38", "Departed · Next in 4:12",
    "Waiting for timing", "Leaves in ~0:38",
}) do
    command("test")
    assert(#messages == i and messages[i]:find("PREVIEW") and messages[i]:find(expected, 1, true))
    assert(timer and #frames == 1, "preview created a frame")
end
command("test")
assert(#messages == 6 and messages[6]:find("PREVIEW") and messages[6]:lower():find("closed"))
assert(#frames == 1)
guids.target = secret
command("debug")
local debugMessage = messages[#messages]
assert(debugMessage:find("unavailable") and not debugMessage:find("9559") and debugMessage:find("standalone"))
command("offset 26")
command("offset 999")
assert(DockOClockDB.offset == 26 and DockOClockDB.fallback == nil)
assert(DockOClockDB.sound == "all" and DockOClockDB.tick == true and DockOClockDB.volume == 100)
command("settings")
assert(messages[#messages]:find("/doclock sound", 1, true) and #frames == 1,
    "missing Settings API should leave slash commands available")
command("replay")
assert(messages[#messages]:find("No visible", 1, true) and #frames == 1)
command("demo")
assert(messages[#messages]:find("No visible", 1, true) and #frames == 1)
command("sound off")
assert(DockOClockDB.sound == "off")
command = login({ GetAPIVersion = function() return 2 end })
assert(timer and #messages == 0)
assert(DockOClockDB.sound == "off")
command("sound board")
assert(DockOClockDB.sound == "board" and DockOClockDB.tick == false)
local beforeInvalid = #messages
command("sound bad")
assert(DockOClockDB.sound == "board" and #messages == beforeInvalid + 1)
command("sound all")
assert(DockOClockDB.sound == "all" and DockOClockDB.tick == true)

-- The billboard starts with no estimate. A real VYF1 event reaches the
-- clock on the next tick. A single public report can't turn it green.
local sent = {}
local x, y, map = -14298.1, 539.4, 0
function UnitPosition() return x, y, 0, map end
function GetUnitSpeed() return 0 end
function UnitFullName() return "Pilot", "Harbor" end
function IsInGuild() return true end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix) assert(prefix == "VYF1"); return 0 end,
    SendAddonMessage = function(prefix, packet, channel)
        assert(prefix == "VYF1")
        sent[channel] = packet
        return 0
    end,
}
DockOClockDB.fallback = true
command = login(nil)
assert(driver.events.CHAT_MSG_ADDON and sent.GUILD:find("~RR|", 1, true))
assert(DockOClockDB.fallback == nil and #frames == 1, "legacy fallback survived login")
local grizzlowe = attach(one, 9559)
fire("NAME_PLATE_UNIT_ADDED", one)
local opening = check("Ratchet", "Waiting for timing", grizzlowe)
assert(opening.onUpdate, "expected the opening roll")
local initialCrops = opening.crops
local ep = math.floor(((GetServerTime() * 1000.0 - 240000) % 350818) / 1000 + 0.5)
local packet = "~RS|ttl=0|d=241:" .. ep .. ":1:"
fire("CHAT_MSG_ADDON", "VYF1", packet .. "1001", "YELL", "Jack-Harbor")
tick(1)
assert(opening.crops > initialCrops, "no motion during the opening roll")
assert(label("Ratchet").countdown:find("Leaves in ~", 1, true))
fire("CHAT_MSG_ADDON", "VYF1", packet .. "2002", "YELL", "Jill-Harbor")
tick(1)
assert(label("Ratchet").countdown:find("Board now", 1, true))
command("sync off")
assert(not driver.events.CHAT_MSG_ADDON and not DockOClockDB.sync)
-- Stand still on the deck through departure. The resulting direct record
-- supersedes the peer estimate, even with sharing turned off.
x, y = -14277.7, 582.9
for i = 1, 4 do tick(1) end
sent = {}
for i = 1, 12 do
    x = -14277.7 + 0.5 * i^2
    tick(1)
end
assert(DockOClockSightings.Harbor["path-241"].source == "local")
assert(not next(sent) and not label("Ratchet"))
command("sync on")
assert(messages[2]:find("1 local, 0 shared", 1, true))
fire("CHAT_MSG_ADDON", "VYF1", "~RR|v=1.0.3|m=20|h=000000", "GUILD", "Crew-Harbor")
assert(sent.GUILD:find("~RS|ttl=0|d=241:", 1, true))
x, y = -14298.1, 539.4
fire("PLAYER_ENTERING_WORLD")
assert(label("Ratchet").countdown:find("Arrives in", 1, true))
assert(#messages == 2)
-- A new UI session without Voyager reuses the saved calibration.
local elapsed = clock
function GetServerTime() return 1797350400 + elapsed + math.floor(clock) end
command = login(nil)
assert(label("Ratchet").countdown:find("Arrives in", 1, true))
command("sync off")
command = login(nil)
assert(not driver.events.CHAT_MSG_ADDON and not DockOClockDB.sync and label("Ratchet"))

-- The Steamwheedle route must work without Voyager or a previous sighting.
-- Show only the correct attendant even if both tokens are present.
x, y, map = -6939.9, -4883.1, 1
local steamfizzle = attach(one, 260405)
local sadi = attach(two, 260359)
fire("PLAYER_ENTERING_WORLD")
check("Powderfuse Port", "Waiting for timing", steamfizzle)
checkBillboards(1)
guids.target = guids[one]
command("debug")
assert(messages[#messages]:find("260405", 1, true))
assert(messages[#messages]:find("boat-tanaris-powderfuse · side a", 1, true))
x, y, map = -8171, -5745, 0
fire("PLAYER_ENTERING_WORLD")
check("Steamwheedle Port", "Waiting for timing", sadi)
checkBillboards(1)
plates[two], guids[two] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", two)
checkBillboards(0)

-- Return to the original pier before loading the Voyager-backed session.
x, y, map = -14298.1, 539.4, 0
attach(one, 9559)
fire("PLAYER_ENTERING_WORLD")
command("sync on")
sent = {}

local boat, harbor = "boat-bootybay-ratchet", "boat-stormwind-auberdine"
local tower1, tower2 = "zeppelin-orgrimmar-undercity", "zeppelin-orgrimmar-gromgol"
local calls, arrival, departure, timed, age = 0, 84, 122, true, 83
local api = {}
function api:GetAPIVersion() return 1 end
function api:GetAllServices()
    return {
        { id = boat, kind = "boat", from = "Booty Bay", to = "Ratchet", oneWay = false },
        { id = harbor, kind = "boat", from = "Stormwind Harbor", to = "Auberdine", oneWay = false },
        { id = tower1, kind = "zeppelin", from = "Orgrimmar", to = "Undercity", oneWay = false },
        { id = tower2, kind = "zeppelin", from = "Orgrimmar", to = "Grom'gol", oneWay = false },
    }
end
function api:RegisterCallback(name, fn) callbacks[name] = fn end
function api:GetLocalDepartures() return rows end
function api:GetNextArrival(id, side)
    calls = calls + 1
    if id == boat then assert(rows[1].side == side) end
    return arrival, departure, timed, 1, "internal", age
end
guids.target = guids[one]
plates[one], guids[one] = nil, nil
C_CVar = {
    GetCVar = function(key)
        if key == "nameplateShowFriendlyNpcs" then return "1" end
        if key == "nameplateShowAll" then return "0" end
    end,
    SetCVar = function() error("Dock O'Clock must leave nameplate preferences untouched") end,
}
rows = { { id = boat, side = "a", kind = "boat", distanceYards = 95 } }
command = login(api)
assert(not driver.events.CHAT_MSG_ADDON and not next(sent), "Voyager should own messaging when installed")
assert(calls == 1 and #messages == 0)
local waiting, boarding = "Arrives in 1:24", "Board now · Leaves in 0:38"
-- Already inside the dock radius, but not yet close enough for WoW to
-- expose Grizzlowe's plate. Neither legacy command can enable a list.
command("debug")
assert(messages[1]:find("no target plate", 1, true))
for _, arg in ipairs({ "on", "off" }) do
    local before = #messages
    command("fallback " .. arg)
    assert(DockOClockDB.fallback == nil and #messages == before + 1)
    assert(messages[#messages]:lower():find("billboard", 1, true))
end
assert(#frames == 1)
rows[1].distanceYards = 15
grizzlowe = attach(one, 9559)
fire("NAME_PLATE_UNIT_ADDED", one)
local ratchet = check("Ratchet", waiting, grizzlowe)
assert(ratchet.offset == 26 and ratchet.onUpdate)
local clears = ratchet.clears
command("demo")
assert(messages[#messages]:find("DEMO ONLY", 1, true) and ratchet.displayTitle == "DEMO ONLY")
assert(calls == 1 and #frames == 2)
command("replay")
assert(ratchet.displayTitle == " RATCHET ")
assert(check("Ratchet", waiting, grizzlowe) == ratchet)
assert(ratchet.onUpdate and ratchet.clears > clears and calls == 1 and #frames == 2)
checkBillboards(1)
command("debug")
for _, part in ipairs({ "9559", "1434", boat, "side a", "83s", "API v1",
    "attached to nameplate1", "NPC plates on", "always show off" }) do
    assert(messages[#messages]:find(part, 1, true))
end
fire("NAME_PLATE_UNIT_REMOVED", one)
checkBillboards(0)
fire("NAME_PLATE_UNIT_ADDED", one)
check("Ratchet", waiting, grizzlowe)
grizzlowe.behind = true
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkBillboards(0)
grizzlowe.behind = false
grizzlowe.y = 790 -- The plate is on screen but its billboard is clipped.
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkBillboards(0)
grizzlowe.y = nil
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
check("Ratchet", waiting, grizzlowe)
assert(calls == 1 and #frames == 2)

arrival, departure = 0, 38
tick(1)
check("Ratchet", boarding, grizzlowe)
assert(calls == 2)
command("test")
assert(messages[#messages]:find("PREVIEW") and messages[#messages]:find(waiting, 1, true))
check("Ratchet", boarding, grizzlowe)
checkBillboards(1)
local diagnosticCount = #messages
-- A replacement token can arrive before the old one is removed.
attach(two, 9559)
fire("NAME_PLATE_UNIT_ADDED", two)
checkBillboards(1)
assert(label("Ratchet").countdown == boarding)
plates[two], guids[two] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", two)
check("Ratchet", boarding, grizzlowe)
-- The provider rounds to zero. Fall back to the ride from our previous
-- session, then switch to the live schedule without inferring a departure.
departure = 0
tick(1)
check("Ratchet", "Arrives in 4:37", grizzlowe)
arrival, departure = 252, 290
tick(1)
check("Ratchet", "Arrives in 4:12", grizzlowe)
timed = false
callbacks.FT_TIMETABLE_UPDATED()
callbacks.FT_CALIBRATED()
tick(0)
check("Ratchet", "Arrives in 4:36", grizzlowe)
assert(calls == 5)

arrival, departure, timed, age = 0, 38, true, 2700
tick(1)
check("Ratchet", boarding, grizzlowe)
age = 2
tick(1)
check("Ratchet", boarding, grizzlowe)
fire("PLAYER_LEAVING_WORLD")
callbacks.FT_TIMETABLE_UPDATED()
callbacks.FT_CALIBRATED()
assert(not timer)
checkBillboards(0)
arrival, departure = 84, 122
fire("PLAYER_ENTERING_WORLD")
check("Ratchet", waiting, grizzlowe)
rows[1].side = "b"
fire("ZONE_CHANGED_NEW_AREA")
tick(0)
checkBillboards(0)
local grimble = attach(one, 9558)
fire("NAME_PLATE_UNIT_ADDED", one)
check("Booty Bay", waiting, grimble)
local grimbleGUID = guids[one]
guids[one] = secret
tick(1)
checkBillboards(0)
guids[one] = grimbleGUID
tick(1)
check("Booty Bay", waiting, grimble)
rows[1].distanceYards = 116
tick(1)
checkBillboards(0)

-- A shared tower with both plates, just one, then no plates.
assert(#messages == diagnosticCount, "routine operation should be silent")
local played, stopped = {}, {}
function PlaySoundFile(path, channel)
    played[#played + 1] = { path = path, channel = channel }
    return true, #played
end
function StopSound(id) stopped[id] = true end
command("sound off")
rows = {
    { id = tower1, side = "a", kind = "zeppelin", distanceYards = 20 },
    { id = tower2, side = "a", kind = "zeppelin", distanceYards = 28 },
}
local frezza, snurk = attach(one, 9564), attach(two, 12136)
fire("PLAYER_ENTERING_WORLD")
local north = check("Undercity", waiting, frezza)
local south = check("Grom'gol", waiting, snurk)
local oldNorth, oldSouth, oldCalls = north.clears, south.clears, calls
assert(#played == 0)
command("sound board")
command("replay")
assert(north.clears > oldNorth and south.clears > oldSouth and calls == oldCalls)
assert(north.onUpdate and south.onUpdate)
assert(#played == 1 and played[1].channel == "SFX" and played[1].path:find("Opening.ogg", 1, true))
command("sound off")
assert(stopped[1])
diagnosticCount = #messages
checkBillboards(2)
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
checkBillboards(1)
check("Grom'gol", waiting, snurk)
plates[two], guids[two] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", two)
checkBillboards(0)
tick(1)
checkBillboards(0)
rows = { { id = harbor, side = "a", kind = "boat", distanceYards = 100 } }
attach(one, 99999)
tick(1)
checkBillboards(0)
rows = {}
tick(1)
checkBillboards(0)
assert(#frames == 3, "expected only the event driver and two reusable billboards")
assert(#messages == diagnosticCount, "routine operation should be silent")

-- Turning away can hide a nameplate for much longer than a whole sound.
-- Exercise the real renderer and audio, with enough time to outlast its
-- overlap protection and debounce even if the first clip is interrupted.
played, stopped = {}, {}
command("sound all")
x, y, map = -14289.18, 556.60, 0 -- beside Grizzlowe
rows = { { id = boat, side = "a", kind = "boat", distanceYards = 15 } }
tick(1)
grizzlowe = attach(one, 9559)
function grizzlowe:GetEffectiveAlpha() return self.alpha or 1 end
fire("NAME_PLATE_UNIT_ADDED", one)
check("Ratchet", waiting, grizzlowe)
local function checkOpening(n)
    assert(#played == n and played[n].path:find("Opening.ogg", 1, true), "expected opening " .. n)
end
checkOpening(1)
local function checkReturn(reason, expected, digits)
    local board = check("Ratchet", expected or waiting, grizzlowe)
    assert(#played == 1, "returning from " .. reason .. " replayed the opening")
    assert(board.displayTitle == " RATCHET " and not board.onUpdate,
        "returning from " .. reason .. " restarted the flap animation")
    assert(board.displayClock == (digits or "01:24"), "stale countdown after " .. reason)
end
local function turnAway(field, value)
    local old = grizzlowe[field]
    grizzlowe[field] = value
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
    checkBillboards(0)
    for i = 1, 4 do tick(1) end
    grizzlowe[field] = old
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
    checkReturn(field)
end
turnAway("behind", true)
turnAway("y", 790)
turnAway("alpha", 0)
turnAway("shown", false)

-- Losing a token alone does not prove that we left the pier.
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
arrival, departure = 80, 118
for i = 1, 4 do tick(1) end
checkBillboards(0)
grizzlowe = attach(two, 9559)
fire("NAME_PLATE_UNIT_ADDED", two)
checkReturn("a replaced token", "Arrives in 1:20", "01:20")

-- A genuine change after looking back still gets its roll.
arrival, departure = 0, 38
tick(1)
check("Ratchet", boarding, grizzlowe)
assert(#played == 2 and played[2].path:find("Change.ogg", 1, true))
for i = 1, 3 do tick(1) end
command("replay")
checkOpening(3)
plates[two], guids[two] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", two)
rows[1].distanceYards = 116
for i = 1, 4 do tick(1) end
checkBillboards(0)
rows[1].distanceYards = 15
tick(1)
assert(#played == 3, "sound played before a plate was visible")
grizzlowe = attach(one, 9559)
fire("NAME_PLATE_UNIT_ADDED", one)
check("Ratchet", boarding, grizzlowe)
checkOpening(4)

-- Walking away changes the next audible event without restarting the roll.
-- Keep Voyager's pier distance fixed to distinguish it from NPC distance.
x = x + 20
for i = 1, 3 do tick(1) end
assert(#played == 4)
guids.target = guids[one]
command("debug")
assert(messages[#messages]:find("audio mid (~20 yd)", 1, true))
departure = 37
tick(1)
tick(1)
assert(#played == 5 and played[5].path:find("TickMid.ogg", 1, true))
x = x + 12
arrival, departure = 252, 290
tick(1)
assert(#played == 6 and played[6].path:find("ChangeFar.ogg", 1, true))
for i = 1, 3 do tick(1) end
command("replay")
assert(#played == 7 and played[7].path:find("OpeningFar.ogg", 1, true))

-- A reused plate must pass the current unit to the fallback range check.
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
for i = 1, 4 do tick(1) end
UnitPosition = nil
local observed
function CheckInteractDistance(unit, index)
    observed = unit
    return index == 4
end
attach(two, 9559)
fire("NAME_PLATE_UNIT_ADDED", two)
assert(#played == 7 and observed == nil)
command("replay")
assert(observed == two and #played == 8 and played[8].path:find("OpeningMid.ogg", 1, true))

-- Changing the mix must work without loading the settings UI. Zero volume
-- stops the current roll and leaves the visual countdown running.
command("volume 0")
assert(stopped[8] and DockOClockDB.volume == 0)
for i = 1, 4 do tick(1) end
command("replay")
assert(#played == 8 and label("Ratchet").onUpdate)
command("tick off")
assert(DockOClockDB.sound == "board" and DockOClockDB.tick == false)
command("sound off")
command("tick on")
assert(DockOClockDB.sound == "off" and DockOClockDB.tick == true)
command("tick off")
command("volume 58")
assert(DockOClockDB.volume == 60)
for _, bad in ipairs({"volume -1", "volume 101", "volume high", "tick maybe"}) do
    command(bad)
    assert(DockOClockDB.volume == 60 and DockOClockDB.tick == false and DockOClockDB.sound == "off")
end

-- Muting and reloading preserve the independent tick preference and volume.
command = login(api)
assert(#played == 8 and DockOClockDB.volume == 60 and DockOClockDB.tick == false)
command("sound on")
assert(DockOClockDB.sound == "board")
command("replay")
assert(#played == 9 and played[9].path:find("Opening18.ogg", 1, true))
for i = 1, 3 do tick(1) end
arrival, departure = 251, 289
tick(1)
tick(1)
assert(#played == 9 and label("Ratchet").displayClock == "04:11")
command("tick on")
arrival, departure = 250, 288
tick(1)
tick(1)
assert(DockOClockDB.sound == "all" and #played == 10 and played[10].path:find("Tick18.ogg", 1, true))

-- Walk out of Grizzlowe's nameplate range twice without ever leaving the
-- active Booty Bay route. A different token can own the returning plate.
played, stopped, plates, guids = {}, {}, {}, {}
command("volume 100")
arrival, departure = 84, 122
function UnitPosition() return x, y, 0, map end
CheckInteractDistance = nil
local function walk(yards)
    x, y, map = -14289.18 + yards, 556.60, 0
    rows[1].distanceYards = math.sqrt((x + 14298.1)^2 + (y - 539.4)^2)
    assert(rows[1].distanceYards < 100)
end
walk(5)
local token = one
grizzlowe = attach(token, 9559)
command = login(api)
checkOpening(1)
for i, yards in ipairs({35, 10}) do
    for j = 1, 3 do tick(1) end
    walk(37)
    tick(1)
    assert(not check("Ratchet", waiting, grizzlowe).onUpdate and #played == i)
    walk(45)
    plates[token], guids[token] = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", token)
    tick(1)
    checkBillboards(0)
    assert(#played == i, "opening played away from the attendant")
    walk(yards)
    token = token == one and two or one
    grizzlowe = attach(token, 9559)
    fire("NAME_PLATE_UNIT_ADDED", token)
    local board = check("Ratchet", waiting, grizzlowe)
    assert(board.onUpdate, "walk back within the active dock did not restart the opening animation")
    local file = yards == 35 and "OpeningFar.ogg" or "Opening.ogg"
    assert(#played == i+1 and played[i+1].path:find(file, 1, true), "missing opening sound on approach")
    local crops = board.crops
    walk(5)
    tick(1)
    assert(board.crops > crops and #played == i+1, "opening must animate exactly once per approach")
end

-- At the edge of a shorter nameplate range, even losing the entire
-- token while standing still must not replay the board.
local function losePlate()
    plates[token], guids[token] = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", token)
    checkBillboards(0)
end
local function regainPlate()
    grizzlowe = attach(token, 9559)
    fire("NAME_PLATE_UNIT_ADDED", token)
    return check("Ratchet", waiting, grizzlowe)
end
walk(19)
for i = 1, 4 do tick(1) end
losePlate()
for i = 1, 5 do tick(1) end
assert(not regainPlate().onUpdate and #played == 3)
-- No intervening timing poll. The removal event itself captures the walk.
local polls = calls
walk(22)
losePlate()
walk(19)
assert(regainPlate().onUpdate and calls == polls)
assert(#played == 4 and played[4].path:find("OpeningMid.ogg", 1, true))

-- Moving while the plate is gone must work even if it disappeared before
-- the outward walk. Muting the sound must leave the opening animation on.
command("sound off")
losePlate()
walk(32)
tick(1)
walk(16)
assert(regainPlate().onUpdate and #played == 4)
command("sound all")

-- Position readings can be restricted. Switching between the NPC and
-- Voyager's pier reference point must not itself count as movement.
losePlate()
UnitPosition = nil
rows[1].distanceYards = 60
tick(1)
rows[1].distanceYards = 12
tick(1)
assert(not regainPlate().onUpdate and #played == 4)
losePlate()
rows[1].distanceYards = 36
tick(1)
rows[1].distanceYards = 18
tick(1)
assert(regainPlate().onUpdate)
checkOpening(5)

-- Standalone, with no timing on file, the old plate can stay allocated
-- and simply fade out while the player backs away.
function UnitPosition() return x, y, 0, map end
x, y, map = -6939.9, -4883.1, 1
played, stopped, plates, guids = {}, {}, {}, {}
steamfizzle = attach(one, 260405)
function steamfizzle:GetEffectiveAlpha() return self.alpha or 1 end
command = login(nil)
checkOpening(1)
for i = 1, 3 do tick(1) end
x, steamfizzle.alpha = x + 34, 0
tick(1)
checkBillboards(0)
x, steamfizzle.alpha = x - 30, 1
tick(1)
assert(check("Powderfuse Port", "Waiting for timing", steamfizzle).onUpdate)
checkOpening(2)

-- Stormwind Harbor's attendant serves the Auberdine boat on side a.
-- Approach from the city, 30 yards from Idrieth but over 100 from the ship.
DockOClockDB, DockOClockSightings = { sound = "off" }, {}
plates, guids = {}, {}
function UnitFactionGroup() return "Alliance" end
function GetServerTime() return 1797350400 + math.floor(clock) end
x, y, map = -8625.16, 1241.52, 0
local stormwind = attach(one, 276318)
attach(two, 9559)
command = login(nil)
check("Auberdine", "Waiting for timing", stormwind)
checkBillboards(1)
guids.target = guids[one]
command("debug")
assert(messages[#messages]:find("276318", 1, true))
assert(messages[#messages]:find(harbor .. " · side a", 1, true))
assert(messages[#messages]:find("~30 yd", 1, true))
-- At this server time, offset 7 places the ship at the Stormwind pier.
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=11616:7:1:abcd", "GUILD", "Crew-Harbor")
tick(1)
check("Auberdine", "Board now · Leaves in 0:42", stormwind)
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
checkBillboards(0)

-- Voyager supplies a different countdown. The same NPC must never
-- claim the return trip from Auberdine, even with its plate still visible.
stormwind = attach(one, 276318)
rows = { { id = harbor, side = "a", kind = "boat", distanceYards = 107 } }
arrival, departure, timed, age = 84, 122, true, 10
login(api)
check("Auberdine", waiting, stormwind)
checkBillboards(1)
rows[1].distanceYards = 10
rows[1].side = "b"
tick(1)
checkBillboards(0)

-- A week later, the same saved crossing supplies the return trip. The
-- north and west boarding points are both over 100 yards from Thamarian.
local west, southPier, northPier = "Stormwind Harbor", "Menethil Harbor", "Rut'theran Village"
local thamarian = attach(one, 12656)
x, y, map = 6494.53, 801.78, 1
function GetServerTime() return 1797350400 + 7 * 86400 + math.floor(clock) end
played, stopped = {}, {}
DockOClockDB.sound = "all"
local function checkHarbor(westTime, southTime, northTime)
    checkBillboards(3)
    local bottom = check(southPier, southTime, thamarian).offset
    local middle = check(west, westTime, thamarian).offset
    local top = check(northPier, northTime, thamarian).offset
    assert(bottom == DockOClockDB.offset and middle - bottom == 79
        and top - middle == 79, "Auberdine boards must not overlap")
end
command = login(nil)
checkHarbor("Arrives in 2:37", "Waiting for timing", "Waiting for timing")
checkOpening(1)
command("billboard 75")
local bottomScale = label(southPier)
assert(bottomScale.scale == .75 and bottomScale.offset * bottomScale.scale == DockOClockDB.offset)
assert((label(west).offset - bottomScale.offset) * .75 == 79 * .75)
command("station 125")
assert(DockOClockDB.stationScale == 125 and label(west).scale == .75)
command("billboard 100")
checkHarbor("Arrives in 2:37", "Waiting for timing", "Waiting for timing")
checkOpening(1)
guids.target = guids[one]
command("debug")
local diagnostics = table.concat(messages, "\n")
for _, part in ipairs({ "12656", west, southPier, northPier }) do
    assert(diagnostics:find(part, 1, true), "missing Auberdine diagnostic for " .. part)
end
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=11167:7:1:abcd", "GUILD", "Crew-Harbor")
tick(1)
checkHarbor("Arrives in 2:36", "Arrives in 0:12", "Waiting for timing")
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=293:11:1:abcd", "GUILD", "Crew-Harbor")
tick(1)
checkHarbor("Arrives in 2:35", "Arrives in 0:11", "Board now · Leaves in 0:05")
thamarian.behind = true
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkBillboards(0)
for i = 1, 4 do tick(1) end
local sounds = #played
thamarian.behind = false
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkHarbor("Arrives in 2:31", "Arrives in 0:07", "Board now · Leaves in 0:01")
assert(#played == sounds and not label(west).onUpdate and not label(southPier).onUpdate
    and not label(northPier).onUpdate, "turning back should restore all three boards quietly")

-- Each Voyager query must use the correct service and boarding side.
-- Only the west pier needs its saved time when Voyager returns a placeholder.
local circuit, tree = "boat-auberdine-menethil", "boat-auberdine-ruttheran"
function api:GetAllServices()
    return {
        { id = harbor, kind = "boat", from = west, to = "Auberdine", oneWay = false },
        { id = circuit, kind = "boat", from = "Auberdine", to = southPier, oneWay = true },
        { id = tree, kind = "boat", from = "Auberdine", to = northPier, oneWay = false },
    }
end
rows = {
    { id = tree, side = "a", kind = "boat", distanceYards = 108.3 },
    { id = harbor, side = "b", kind = "boat", distanceYards = 150.4 },
    { id = circuit, side = "a", kind = "boat", distanceYards = 90.9 },
}
function api:GetNextArrival(id, side)
    if id == harbor and side == "b" then return 68, 83, false end
    if id == circuit and side == "a" then return 0, 38, true, 2, "path-11167", 1 end
    if id == tree and side == "a" then return 84, 122, true, 2, "path-293", 1 end
end
function GetServerTime() return 1797350400 + 7 * 86400 + 6 + math.floor(clock) end
login(api)
checkHarbor("Arrives in 2:31", boarding, waiting)
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
checkBillboards(0)

-- Same creature ID, distinct spawns. Binding reuses the live stop without
-- another query, and follows the selected guard across recycled tokens.
do
    local three, fourth = "nameplate3", "nameplate4"
    local first, second, third = attach(one, 6086), attach(two, 6086), attach(three, 6086)
    guids[two], guids[three] = guids[one] .. "2", guids[one] .. "3"
    -- An earlier sentinel pick becomes a sign for that one guard.
    DockOClockDB.sentinels = { west = guids[two] }
    command = login(api)
    assert(DockOClockDB.sentinels == nil and #DockOClockDB.signs == 1 and DockOClockDB.signs[1].guid == guids[two])
    check(west, "Arrives in 2:31", second)
    checkBillboards(1)
    guids.target = guids[two]
    command("bind west")
    assert(messages[#messages]:find("already shows", 1, true))
    command("debug")
    assert(messages[#messages]:find("attached to nameplate2", 1, true))
    assert(messages[#messages - 1]:find("Sign 1", 1, true))
    guids.target = guids[one]
    command("bind north")
    guids.target = guids[three]
    command("bind south")
    checkBillboards(3)
    check(northPier, waiting, first)
    check(southPier, boarding, third)
    guids.target = secret
    command("bind west")
    guids.target = "Creature-0-1-2-3-9559-AB"
    command("bind west")
    command("bind unknown")
    check(west, "Arrives in 2:31", second)
    local original = guids[two]
    guids[two] = guids[one] .. "different"
    tick(1)
    checkBillboards(2)
    assert(not label(west))
    guids[one], guids[two] = original, guids[one]
    command = login(api)
    check(west, "Arrives in 2:31", first)
    check(northPier, waiting, second)
    checkBillboards(3)
    local overview = attach(fourth, 12656)
    fire("NAME_PLATE_UNIT_ADDED", fourth)
    checkBillboards(6)
    local stacked = 0
    for _, frame in ipairs(frames) do
        if frame.shown and frame.parent == overview then stacked = stacked + 1 end
    end
    assert(stacked == 3)
    command("unbind north")
    command("unbind south")
    command("unbind west")
    checkBillboards(3)
    check(west, "Arrives in 2:31", overview)
    assert(#DockOClockDB.signs == 0)
end

-- Raul's Southshore sign shares the Auberdine circuit observation.
plates, guids = {}, {}
local raul = attach(one, 276316)
x, y, map = -1062.19, -555.41, 0
command = login(nil)
checkBillboards(1)
assert(label("Auberdine").parent == raul and label("Auberdine").countdown ~= "Waiting for timing")
guids.target = guids[one]
command("debug")
assert(messages[#messages]:find("boat-southshore-auberdine · side a", 1, true))

-- A sign can go over any NPC, anywhere, for any stop. Away from the dock
-- it uses the saved route timing, like the station board.
do
    plates, guids = {}, {}
    DockOClockDB.signs = nil
    local innkeeper = attach(one, 6740)
    local guard = attach(two, 68)
    local twin = attach("nameplate3", 68)
    guids.nameplate3 = guids[two] .. "b"
    x, y, map = -8800, 640, 0
    command = login(nil)
    checkBillboards(0)
    guids.target = nil
    command("sign ratchet")
    assert(messages[#messages]:find("Target an NPC", 1, true))
    guids.target = guids[one]
    command("sign")
    assert(messages[#messages]:find("not at a dock", 1, true))
    command("sign nowhere")
    assert(messages[#messages]:find("No stop matches", 1, true))
    command("sign auberdine")
    assert(messages[#messages]:find("Several stops", 1, true))
    command("sign ratchet")
    assert(messages[#messages]:find("Sign added", 1, true))
    command("sign ratchet")
    assert(messages[#messages]:find("already shows", 1, true))
    tick(1)
    checkBillboards(1)
    assert(label("Ratchet").parent == innkeeper)
    -- "only" limits the sign to the targeted guard, not its twin.
    guids.target = guids[two]
    command("sign undercity")
    assert(messages[#messages]:find("Several stops", 1, true))
    command("sign orgrimmar to undercity only")
    tick(1)
    checkBillboards(2)
    assert(label("Undercity").parent == guard)
    -- A second sign on the same NPC stacks above the first.
    guids.target = guids[one]
    command("sign 1")
    tick(1)
    checkBillboards(3)
    command("signs")
    assert(messages[#messages - 1]:find("3. ", 1, true))
    command("unsign 9")
    assert(messages[#messages]:find("no sign 9", 1, true))
    command("unsign 2")
    tick(1)
    checkBillboards(2)
    assert(not label("Undercity"))
    -- Settings keep the list across a reload.
    command = login(nil)
    checkBillboards(2)
    assert(#DockOClockDB.signs == 2)
    guids.target = guids[one]
    command("unsign")
    assert(messages[#messages]:find("Removed 2 signs", 1, true))
    checkBillboards(0)
    guids.target = guids[two]
    command("sign ratchet")
    tick(1)
    checkBillboards(2)
    assert(twin)
    command("signs clear")
    checkBillboards(0)
    assert(#DockOClockDB.signs == 0)
end

-- An announcement is a fresh local observation. Ignore chat, dialogue,
-- duplicates, the Horde caller and any announcement from a distant dock.
do
    DockOClockDB, DockOClockSightings = {sync = false}, {}
    plates, guids = {}, {}
    local laurain = attach(one, 256306)
    local master = attach(two, 275269)
    local line = "The skycutter to Zephras Isle has just arrived."
    local other = "The skycutter bound for Dalaran City has just arrived. All aboard!"
    x, y, map = 529, 419, 0
    command = login(nil)
    checkBillboards(1)
    check("Zephras Isle", "Waiting for timing", laurain)
    local saved = DockOClockSightings.Harbor
    fire("CHAT_MSG_SAY", line, "Arcanist Laurain")
    fire("CHAT_MSG_MONSTER_YELL", line, "Windshapers Dockmaster")
    fire("CHAT_MSG_MONSTER_SAY", "The ride can sometimes be bumpy.", "Arcanist Laurain")
    fire("CHAT_MSG_MONSTER_SAY", other, "High Order Dockmaster")
    fire("CHAT_MSG_MONSTER_SAY", secret, "Arcanist Laurain")
    fire("CHAT_MSG_MONSTER_SAY", line, secret)
    assert(not next(saved))
    fire("CHAT_MSG_MONSTER_YELL", line, "Arcanist Laurain")
    local measured = assert(saved["path-11398"])
    assert(measured.verified and measured.source == "local")
    tick(1)
    check("Zephras Isle", "Board now · Leaves in 1:00", laurain)
    fire("CHAT_MSG_MONSTER_YELL", line, "Arcanist Laurain")
    assert(saved["path-11398"] == measured)
    x, y, map = 1869, 577, 2991
    tick(1)
    checkBillboards(1)
    assert(label("Dalaran").parent == master)
    saved["path-11398"] = nil
    fire("CHAT_MSG_MONSTER_SAY", other, "High Order Dockmaster")
    tick(1)
    check("Dalaran", "Board now · Leaves in 1:00", master)
end
