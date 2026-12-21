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
    function frame:SetPoint(point, anchor, relative, x, y)
        if anchor == UIParent then
            assert(self.parent == UIParent and point == "TOP" and relative == "TOP" and y <= 0)
            self.screen, self.x = true, x
        end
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
        board.frame.displayStatus = board.status.text
        board.frame.state, board.frame.silent = state, board.silent
        local _, stop = ...
        board.frame.phase = state.phase
        board.frame.tramInside, board.frame.tramSide = stop and stop.tramInside, stop and stop.tramSide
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
local function checkEstimate(destination, plate)
    local row = assert(label(destination), "missing " .. destination)
    assert(row.state.unconfirmed and row.countdown:match(" in ~%d+:%d%d$"), row.countdown)
    assert(row.parent == plate and row.anchor == plate)
    return row
end
-- Let the live digit finish flipping before checking for an opening roll.
local function finishDigitFlip(row)
    clock = clock + .25
    row:onUpdate(.25)
    assert(not row.onUpdate)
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
    local addon = loadAddon()
    observe(addon.Display)
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
    return assert(SlashCmdList.DOCKOCLOCK), addon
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
command("debug chat")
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

-- The billboard starts on the server clock. A real VYF1 event replaces
-- it on the next tick. A single public report can't turn it green.
local sent, prefixes = {}, {}
local x, y, map = -14298.1, 539.4, 0
function UnitPosition() return x, y, 0, map end
function GetUnitSpeed() return 0 end
function UnitFullName() return "Pilot", "Harbor" end
function IsInGuild() return true end
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(prefix)
        assert(prefix == "VYF1" or prefix == "NauticSync")
        prefixes[prefix] = true
        return 0
    end,
    SendAddonMessage = function(prefix, packet, channel)
        assert(prefix == "VYF1")
        sent[channel] = packet
        return 0
    end,
}
-- Exercise plate-only operation for the following animation, audio and
-- sign tests. Both defaults and the transitions are tested below.
assert(DockOClockDB.showDockmasters and DockOClockDB.showDockBoard)
assert(DockOClockDB.screenScale == 100 and DockOClockDB.billboardScale == 100)
command("screen off")
DockOClockDB.fallback = true
command = login(nil)
assert(driver.events.CHAT_MSG_ADDON and sent.GUILD:find("~RR|", 1, true))
assert(DockOClockDB.fallback == nil and #frames == 1, "legacy fallback survived login")
local grizzlowe = attach(one, 9559)
fire("NAME_PLATE_UNIT_ADDED", one)
local opening = check("Ratchet", "Arrives in ~3:49", grizzlowe)
assert(not next(DockOClockSightings.Harbor))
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
command("calibration")
assert(messages[#messages]:find("Ratchet / Booty Bay · 1 sample · 350.822 s · reference", 1, true))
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
check("Powderfuse Port", "Arrives in ~2:14", steamfizzle)
checkBillboards(1)
guids.target = guids[one]
command("debug chat")
assert(messages[#messages]:find("260405", 1, true))
assert(messages[#messages]:find("boat-tanaris-powderfuse · side a", 1, true))
x, y, map = -8171, -5745, 0
fire("PLAYER_ENTERING_WORLD")
check("Steamwheedle Port", "Leaves in ~1:00", sadi)
checkBillboards(1)
plates[two], guids[two] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", two)
checkBillboards(0)

-- Return to the original pier before loading the Voyager-backed session.
-- Keep the prior ride for the fallback checks below. With no saved
-- observation, a real live provider outranks the server estimate.
local previousRide = DockOClockSightings.Harbor["path-241"]
DockOClockSightings.Harbor["path-241"] = nil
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
prefixes = {}
command = login(api)
assert(not prefixes.VYF1 and not driver.events.BN_CHAT_MSG_ADDON and not next(sent),
    "Voyager should own VYF1 messaging when installed")
assert(calls == 1 and #messages == 0)
local waiting, boarding = "Arrives in 1:24", "Board now · Leaves in 0:38"
-- Already inside the dock radius, but not yet close enough for WoW to
-- expose Grizzlowe's plate. The screen board is disabled.
command("debug chat")
assert(messages[1]:find("no target plate", 1, true))
for _, arg in ipairs({ "bad", "off" }) do
    local before = #messages
    command("fallback " .. arg)
    assert(DockOClockDB.fallback == nil and #messages == before + 1)
    assert(messages[#messages]:lower():find("screen board off", 1, true))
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
command("debug chat")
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
-- The provider rounds to zero. A saved ride takes precedence while
-- present. Returning to the API must not infer a departure.
DockOClockSightings.Harbor["path-241"] = previousRide
departure = 0
tick(1)
check("Ratchet", "Arrives in 4:37", grizzlowe)
DockOClockSightings.Harbor["path-241"] = nil
arrival, departure = 252, 290
tick(1)
check("Ratchet", "Arrives in 4:12", grizzlowe)
DockOClockSightings.Harbor["path-241"] = previousRide
timed = false
callbacks.FT_TIMETABLE_UPDATED()
callbacks.FT_CALIBRATED()
tick(0)
check("Ratchet", "Arrives in 4:36", grizzlowe)
assert(calls == 5)

DockOClockSightings.Harbor["path-241"] = nil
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
command("debug chat")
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
DockOClockDB.sound = "board" -- isolate opening sounds from the estimated countdown ticks
command = login(nil)
checkOpening(1)
for i = 1, 3 do tick(1) end
x, steamfizzle.alpha = x + 34, 0
tick(1)
checkBillboards(0)
x, steamfizzle.alpha = x - 30, 1
tick(1)
assert(check("Powderfuse Port", "Arrives in ~2:09", steamfizzle).onUpdate)
checkOpening(2)

-- Stormwind Harbor's attendant serves the Auberdine boat on side a.
-- Approach from the city, 30 yards from Idrieth but over 100 from the ship.
DockOClockDB, DockOClockSightings = { sound = "off", showDockBoard = false }, {}
plates, guids = {}, {}
function UnitFactionGroup() return "Alliance" end
function GetServerTime() return 1797350400 + math.floor(clock) end
x, y, map = -8625.16, 1241.52, 0
local stormwind = attach(one, 276318)
attach(two, 9559)
command = login(nil)
check("Auberdine", "Arrives in ~1:07", stormwind)
checkBillboards(1)
guids.target = guids[one]
command("debug chat")
assert(messages[#messages]:find("276318", 1, true))
assert(messages[#messages]:find(harbor .. " · side a", 1, true))
assert(messages[#messages]:find("~30 yd", 1, true))
-- Voyage observed 10 s after leaving Auberdine, reported 75 s later
-- on the original VYF1 timetable. The ship is now at Stormwind.
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=11616:7:75:abcd", "GUILD", "Crew-Harbor")
tick(1)
check("Auberdine", "Board now · Leaves in 0:42", stormwind)
plates[one], guids[one] = nil, nil
fire("NAME_PLATE_UNIT_REMOVED", one)
checkBillboards(0)

-- Voyager supplies a different countdown. The saved, corrected clock
-- takes precedence, and the NPC must never claim the return trip.
stormwind = attach(one, 276318)
rows = { { id = harbor, side = "a", kind = "boat", distanceYards = 107 } }
arrival, departure, timed, age = 84, 122, true, 10
login(api)
check("Auberdine", "Board now · Leaves in 0:43", stormwind)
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
checkHarbor("Arrives in 0:51", "Arrives in ~1:41", "Arrives in ~1:17")
checkOpening(1)
command("billboard 75")
local bottomScale = label(southPier)
assert(bottomScale.scale == .75 and bottomScale.offset * bottomScale.scale == DockOClockDB.offset)
assert((label(west).offset - bottomScale.offset) * .75 == 79 * .75)
assert(DockOClockDB.billboardScreen == false)
command("billboard screen")
assert(DockOClockDB.billboardScreen and messages[#messages]:find("fixed screen size", 1, true))
command("billboard world")
assert(not DockOClockDB.billboardScreen and messages[#messages]:find("3.45 yd wide", 1, true))
assert(DockOClockDB.billboardScale == 75)
command("station 125")
assert(DockOClockDB.stationScale == 125 and label(west).scale == .75)
command("billboard 100")
checkHarbor("Arrives in 0:51", "Arrives in ~1:41", "Arrives in ~1:17")
checkOpening(1)
guids.target = guids[one]
command("debug chat")
local diagnostics = table.concat(messages, "\n")
for _, part in ipairs({ "12656", west, southPier, northPier }) do
    assert(diagnostics:find(part, 1, true), "missing Auberdine diagnostic for " .. part)
end
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=11167:7:1:abcd", "GUILD", "Crew-Harbor")
tick(1)
checkHarbor("Arrives in 0:50", "Arrives in 0:12", "Arrives in ~1:16")
fire("CHAT_MSG_ADDON", "VYF1", "~RS|ttl=0|d=293:11:1:abcd", "GUILD", "Crew-Harbor")
tick(1)
checkHarbor("Arrives in 0:49", "Arrives in 0:11", "Board now · Leaves in 0:05")
thamarian.behind = true
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkBillboards(0)
for i = 1, 4 do tick(1) end
local sounds = #played
thamarian.behind = false
fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", one)
checkHarbor("Arrives in 0:45", "Arrives in 0:07", "Board now · Leaves in 0:01")
assert(#played == sounds and not label(west).onUpdate and not label(southPier).onUpdate
    and not label(northPier).onUpdate, "turning back should restore all three boards quietly")

-- The corrected clocks take precedence over Voyager's old countdowns
-- and its untimed placeholder for the west pier.
local circuit, tree = "boat-auberdine-menethil", "boat-auberdine-ruttheran"
local towerServices, towerArrival = api.GetAllServices, api.GetNextArrival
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
checkHarbor("Arrives in 0:45", "Arrives in 0:07", "Board now · Leaves in 0:01")
-- Without saved north and south observations, query each boarding side.
do
    local saved = DockOClockSightings.Harbor
    DockOClockSightings.Harbor = { ["path-11616"] = saved["path-11616"] }
    login(api)
    checkHarbor("Arrives in 0:45", boarding, waiting)
    DockOClockSightings.Harbor = saved
end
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
    assert(DockOClockDB.signs[1].pier == "west", "migrated pick lost its pier")
    check(west, "Arrives in 0:45", second)
    checkBillboards(1)
    guids.target = guids[two]
    command("bind west")
    assert(messages[#messages]:find("already shows", 1, true))
    command("debug chat")
    assert(messages[#messages]:find("attached to nameplate2", 1, true))
    assert(messages[#messages - 1]:find("Sign 1", 1, true))
    guids.target = guids[one]
    command("bind north")
    guids.target = guids[three]
    command("bind south")
    checkBillboards(3)
    check(northPier, "Board now · Leaves in 0:01", first)
    check(southPier, "Arrives in 0:07", third)
    guids.target = secret
    command("bind west")
    guids.target = guids[one]
    command("bind unknown")
    check(west, "Arrives in 0:45", second)
    local original = guids[two]
    guids[two] = guids[one] .. "different"
    tick(1)
    checkBillboards(2)
    assert(not label(west))
    guids[one], guids[two] = original, guids[one]
    command = login(api)
    check(west, "Arrives in 0:45", first)
    check(northPier, "Board now · Leaves in 0:01", second)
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
    check(west, "Arrives in 0:45", overview)
    assert(#DockOClockDB.signs == 0)

    -- A custom sign can serve the same departure as a pier pick. Moving
    -- the pick to another creature ID leaves that custom sign alone.
    plates[fourth], guids[fourth] = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", fourth)
    guids.target = guids[two]
    command("sign stormwind harbor")
    guids.target = guids[one]
    command("bind west")
    checkBillboards(2)
    local other = attach(fourth, 6740)
    fire("NAME_PLATE_UNIT_ADDED", fourth)
    guids.target = guids[fourth]
    command("bind west")
    checkBillboards(2)
    local byPlate = {}
    for _, frame in ipairs(frames) do
        if frame.shown and frame.destination then byPlate[frame.parent] = frame.destination end
    end
    assert(byPlate[second] == west and byPlate[other] == west)
    local addon
    command, addon = login(api)
    guids.target = guids[two]
    for _, invalid in ipairs({ "unbind", "unbind nowhere", "unbind 1", "unsign west", "unsign typo" }) do
        command(invalid)
        assert(#DockOClockDB.signs == 2, "invalid command removed a sign: " .. invalid)
    end
    command("unbind west")
    checkBillboards(1)
    check(west, "Arrives in 0:45", second)
    assert(#DockOClockDB.signs == 1 and not DockOClockDB.signs[1].pier)
    command("signs clear")

    -- The Settings arrow turns the pier pick into a different departure.
    -- Unbinding the old pier must leave that edited sign intact.
    command("bind west")
    local edited = addon.Signs.Step(1, 1)
    addon.SignsChanged()
    command("unbind west")
    assert(DockOClockDB.signs[1] == edited and not edited.pier, "unbind removed a repurposed sign")
    checkBillboards(1)
    command("signs clear")
end

-- Raul's Southshore sign shares the Auberdine circuit observation.
plates, guids = {}, {}
local raul = attach(one, 276316)
x, y, map = -1062.19, -555.41, 0
command = login(nil)
checkBillboards(1)
assert(label("Auberdine").parent == raul and label("Auberdine").countdown ~= "Waiting for timing")
guids.target = guids[one]
command("debug chat")
assert(messages[#messages]:find("boat-southshore-auberdine · side a", 1, true))

-- Decedra stands up the Theramore pier. Her sign follows her plate even
-- on the town approach where the ship itself is over 100 yards away.
do
    plates, guids = {}, {}
    x, y, map = -4003.48, -4717.20 + 90, 1
    local doclock, client = login(nil)
    assert(client.Ledger.Observe("path-292", GetServerTime() * 1000.0 - 246990))
    tick(1)
    checkBillboards(0)
    local decedra = attach(one, 12716)
    fire("NAME_PLATE_UNIT_ADDED", one)
    checkBillboards(1)
    check("Menethil Harbor", "Board now · Leaves in 0:30", decedra)
    guids.target = guids[one]
    doclock("debug chat")
    assert(messages[#messages]:find("boat-menethil-theramore · side b", 1, true))
    fire("NAME_PLATE_UNIT_REMOVED", one)
    checkBillboards(0)

    -- Both Menethil plates are available. Follow only the nearby pier.
    -- Adam shares Decedra's clock, Don uses the separate Southshore circuit.
    plates, guids = {}, {}
    local adam, don = attach(one, 12658), attach(two, 12657)
    x, y, map = -3906.40, -609.17, 0
    tick(1)
    checkBillboards(1)
    check("Theramore", "Arrives in 2:15", adam)
    x, y = -3720.63, -596.35
    assert(client.Ledger.Observe("path-11167", GetServerTime() * 1000.0 - 62526))
    tick(1)
    checkBillboards(1)
    check("Southshore", "Board now · Leaves in 0:40", don)
end

-- Nessa is in the village, well outside the ship's activation radius.
do
    plates, guids = {}, {}
    x, y, map = 8694.07, 950.01, 1
    local doclock, client = login(nil)
    assert(client.Ledger.Observe("path-293", GetServerTime() * 1000.0 - 71033))
    tick(1)
    checkBillboards(0)
    local nessa = attach(one, 10118)
    fire("NAME_PLATE_UNIT_ADDED", one)
    checkBillboards(1)
    check("Auberdine", "Board now · Leaves in 0:30", nessa)
    guids.target = guids[one]
    doclock("debug chat")
    assert(messages[#messages]:find("boat-auberdine-ruttheran · side b", 1, true))
    fire("NAME_PLATE_UNIT_REMOVED", one)
    checkBillboards(0)
end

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
    local signAddon
    command, signAddon = login(nil)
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
    local saved = DockOClockDB.signs[1]
    assert(saved.anchor.source == "player" and saved.anchor.map == 0 and saved.anchor.x == x)
    assert(messages[#messages]:find("Saved your position", 1, true))
    local lookup = signAddon.WorldLandmarks.NearestSpawn
    signAddon.WorldLandmarks.NearestSpawn = function(id, player)
        if id == 6740 and player.x == x and player.y == y and player.map == map then
            return { x=x+3, y=y-4, map=map, source="questie" }
        end
    end
    command("sign ratchet")
    assert(messages[#messages]:find("already shows", 1, true))
    assert(messages[#messages]:find("QuestieDB", 1, true))
    assert(#DockOClockDB.signs == 1 and saved.anchor.source == "questie" and saved.anchor.y == y-4)
    signAddon.WorldLandmarks.NearestSpawn = lookup
    tick(1)
    checkBillboards(1)
    assert(label("Ratchet").parent == innkeeper)
    -- Default scope is a single spawn. The old "only" spelling still works.
    guids.target = guids[two]
    command("sign undercity")
    assert(messages[#messages]:find("Several stops", 1, true))
    command("sign orgrimmar to undercity")
    tick(1)
    checkBillboards(2)
    assert(label("Undercity").parent == guard)
    assert(DockOClockDB.signs[2].guid == guids[two] and not DockOClockDB.signs[2].all)
    command("sign orgrimmar to undercity only")
    assert(#DockOClockDB.signs == 2, "only must not create a duplicate")
    guids.target = guids.nameplate3
    plates.target = twin
    local before = #messages
    command("debug chat")
    assert(#messages == before + 1, "twin's diagnostics included another guard's sign")
    assert(messages[#messages]:find("different spawn ID", 1, true))
    plates.target = nil
    command("unsign")
    assert(#DockOClockDB.signs == 2, "twin removed the selected guard's sign")
    local original = guids[two]
    guids[two] = original .. "new"
    tick(1)
    checkBillboards(1)
    assert(not label("Undercity"), "respawn inherited a targeted sign")
    guids[two] = original
    tick(1)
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
    -- Even with the creature ID, a restricted GUID cannot silently widen
    -- the scope. Explicit "all" provides one board per matching nameplate.
    local function guardID(unit)
        if unit == "target" then return 68 end
    end
    UnitCreatureID = guardID
    guids.target = guids[one] -- Nameplate is being reused, the IDs disagree.
    command("sign ratchet")
    assert(#DockOClockDB.signs == 0)
    guids.target = secret
    command("sign ratchet")
    command("sign ratchet only")
    assert(#DockOClockDB.signs == 0)
    checkBillboards(0)
    command("sign ratchet all")
    UnitCreatureID = nil
    assert(#DockOClockDB.signs == 1 and DockOClockDB.signs[1].all == true)
    command = login(nil)
    tick(1)
    local function checkTwins()
        checkBillboards(2)
        local matched = {}
        for _, frame in ipairs(frames) do
            if frame.shown and frame.destination then matched[frame.parent] = frame.destination end
        end
        assert(matched[guard] == "Ratchet" and matched[twin] == "Ratchet")
    end
    checkTwins()
    for _, unit in ipairs({ two, "nameplate3" }) do
        guids.target = guids[unit]
        plates.target = unit == two and guard or nil -- GUID alone identifies the twin.
        command("debug chat")
        assert(messages[#messages]:find("attached to " .. unit, 1, true), "debug identified the wrong guard")
    end
    guids.target = secret
    UnitCreatureID = guardID
    command("debug chat")
    assert(messages[#messages]:find("NPC 68 ", 1, true))
    assert(not messages[#messages]:find("attached to nameplate", 1, true), "debug guessed a guard")
    UnitCreatureID = nil
    guids.target = guids.nameplate3
    command("unsign")
    checkBillboards(0)

    -- Overlapping scopes share a single board per guard. Removing the
    -- broader sign restores the original one-guard coverage.
    guids.target = guids[two]
    command("sign ratchet")
    command("sign ratchet all")
    checkTwins()
    guids.target = guids.nameplate3
    command("unsign")
    checkBillboards(1)
    assert(label("Ratchet").parent == guard)
    command("signs clear")

    -- On upgrade remove only the ambiguous old entries. A valid "only"
    -- sign and an explicit "all" survive. Warn once with the dropped count.
    guids.target = guids[one]
    command("sign ratchet only")
    assert(DockOClockDB.signs[1].guid == guids[one])
    guids.target = guids[two]
    command("sign orgrimmar to undercity all")
    for i = 1, 2 do
        table.insert(DockOClockDB.signs, { npc = 68, stop = "boat-bootybay-ratchet:a" })
    end
    command = login(nil)
    local notice = table.concat(messages, " "):lower()
    assert(notice:find("removed") and notice:find("sign") and notice:find("2"), "missing legacy sign notice")
    assert(#DockOClockDB.signs == 2)
    checkBillboards(3)
    assert(label("Ratchet").parent == innkeeper)
    command = login(nil)
    assert(#messages == 0 and #DockOClockDB.signs == 2, "sign migration repeated")
    checkBillboards(3)
    command("signs clear")
    checkBillboards(0)
    assert(#DockOClockDB.signs == 0)
end

-- A city sign has no mapped dockmaster position. Camera turns can change
-- the nameplate token, while a real walk away can reuse the same token.
for _, suffix in ipairs({ "", " all" }) do
    DockOClockDB, DockOClockSightings = { sound = "board", sync = false }, {}
    played, stopped, plates, guids = {}, {}, {}, {}
    x, y, map = -8800, 640, 0
    attach(one, 68)
    command = login(nil)
    guids.target = guids[one]
    command("sign ratchet" .. suffix)
    assert(label("Ratchet").onUpdate)
    checkOpening(1)

    local function hideForFourSeconds(unit, yards, otherGUID)
        plates[unit], guids[unit] = nil, nil
        fire("NAME_PLATE_UNIT_REMOVED", unit)
        x = x + yards
        for i = 1, 4 do tick(1) end
        checkBillboards(0)
        x = x - yards
        local returned = attach(two, 68)
        guids[two] = otherGUID or guids.target
        fire("NAME_PLATE_UNIT_ADDED", two)
        return checkEstimate("Ratchet", returned)
    end
    assert(not hideForFourSeconds(one, 0).onUpdate, "stationary turn replayed a city sign" .. suffix)
    checkOpening(1)
    local originalPosition = UnitPosition
    UnitPosition = nil
    assert(not hideForFourSeconds(two, 0).onUpdate, "missing coordinates triggered a roll")
    UnitPosition = originalPosition
    tick(1)
    checkOpening(1)
    assert(hideForFourSeconds(two, 65).onUpdate, "walk back did not replay a city sign" .. suffix)
    checkOpening(2)
    if suffix == " all" then
        assert(hideForFourSeconds(two, 0, guids.target .. "b").onUpdate, "second guard inherited the first visit")
        checkOpening(3)
    else
        for i = 1, 4 do tick(1) end
        command("sign ratchet all")
        checkBillboards(1)
        assert(not label("Ratchet").onUpdate, "adding another scope rolled the same departure again")
        checkOpening(2)
    end
end

-- An announcement is a fresh local observation. Ignore chat, dialogue,
-- duplicates, the Horde caller and any announcement from a distant dock.
do
    DockOClockDB, DockOClockSightings = {sync = false, showDockBoard = false}, {}
    plates, guids = {}, {}
    local laurain = attach(one, 256306)
    local master = attach(two, 275269)
    local line = "The skycutter to Zephras Isle has just arrived."
    local other = "The skycutter bound for Dalaran City has just arrived. All aboard!"
    x, y, map = 529, 419, 0
    command = login(nil)
    checkBillboards(1)
    check("Zephras Isle", "Arrives in ~0:14", laurain)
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
    check("Zephras Isle", "Board now · Leaves in 0:59", laurain)
    fire("CHAT_MSG_MONSTER_YELL", line, "Arcanist Laurain")
    assert(saved["path-11398"] == measured)
    x, y, map = 1869, 577, 2991
    tick(1)
    checkBillboards(1)
    assert(label("Dalaran").parent == master)
    saved["path-11398"] = nil
    fire("CHAT_MSG_MONSTER_SAY", other, "High Order Dockmaster")
    tick(1)
    check("Dalaran", "Board now · Leaves in 0:59", master)
end

-- The Horde skycutter has its own island dock, clock and caller. Brix
-- greets riders in Mulgore but is not a confirmed arrival announcer.
do
    DockOClockDB, DockOClockSightings = {sync = false, showDockBoard = false}, {}
    plates, guids = {}, {}
    local windshapers = attach(one, 275270)
    local brix = attach(two, 262502)
    attach("nameplate3", 275269) -- The other island dockmaster.
    local source = "Windshapers Dockmaster"
    local line = "The Skycutter bound for Mulgore has just arrived. All aboard!"
    x, y, map = 1974.3, 1001.6, 2991
    function UnitFactionGroup() return "Alliance" end
    command = login(nil)
    checkBillboards(1)
    check("Mulgore", "Arrives in ~4:12", windshapers)
    assert(not DockOClockDB.boardHostile)
    x, y, map = -785.3, 369.3, 1
    fire("PLAYER_ENTERING_WORLD")
    checkBillboards(1)
    check("Zephras Isle", "Arrives in ~1:29", brix)
    assert(not DockOClockDB.boardHostile)
    x, y, map = 1974.3, 1001.6, 2991
    function UnitFactionGroup() return "Horde" end
    command = login(nil)
    checkBillboards(1)
    check("Mulgore", "Arrives in ~4:12", windshapers)
    guids.target = guids[one]
    command("debug chat")
    assert(messages[#messages]:find("airship-zephras-mulgore · side a", 1, true))
    local saved = DockOClockSightings.Harbor
    fire("CHAT_MSG_SAY", line, source)
    fire("CHAT_MSG_MONSTER_YELL", line, "High Order Dockmaster")
    fire("CHAT_MSG_MONSTER_YELL", "The Skycutter bound for Dalaran City has just arrived.", source)
    fire("CHAT_MSG_MONSTER_YELL", "The Skycutter bound for Mulgore is on the way.", source)
    fire("CHAT_MSG_MONSTER_YELL", secret, source)
    x = x + 120
    fire("CHAT_MSG_MONSTER_YELL", line, source)
    assert(not next(saved))
    x = x - 120
    fire("CHAT_MSG_MONSTER_YELL", line, source)
    local record = assert(saved["path-11457"])
    assert(record.source == "local" and record.verified and not saved["path-11398"])
    tick(1)
    check("Mulgore", "Board now · Leaves in 1:00", windshapers)
    fire("CHAT_MSG_MONSTER_YELL", line, source)
    assert(saved["path-11457"] == record)
    x, y, map = -785.3, 369.3, 1
    fire("PLAYER_ENTERING_WORLD")
    checkBillboards(1)
    check("Zephras Isle", "Arrives in 3:35", brix)
    guids.target = guids[two]
    command("debug chat")
    assert(messages[#messages]:find("airship-zephras-mulgore · side b", 1, true))
    saved["path-11457"] = nil
    fire("CHAT_MSG_MONSTER_YELL", "The Skycutter to Zephras Isle has just arrived.", "Brix Xizzix")
    fire("CHAT_MSG_MONSTER_SAY", line, source)
    assert(not next(saved))
end

-- Each stop gets one screen copy regardless of nameplate churn. Opening,
-- changing or hiding its overhead twin must not restart or mute the screen.
do
    local function copies(destination)
        local screen, overhead
        for _, frame in ipairs(frames) do
            if frame.shown and frame.destination == destination then
                if frame.screen then
                    assert(not screen and frame.anchor == UIParent and frame.offset <= 0)
                    screen = frame
                else
                    assert(not overhead and frame.anchor == frame.parent and frame.parent ~= UIParent)
                    overhead = frame
                end
            end
        end
        return screen, overhead
    end
    local function at(card, centerX, down)
        assert(math.abs(card.x * card.scale - centerX) < .001)
        assert(math.abs(-card.offset * card.scale - down) < .001)
    end
    local function none()
        for _, f in ipairs(frames) do
            if f ~= driver then
                assert(not f.shown and not f.onUpdate and not f.anchor and not f.destination)
            end
        end
    end
    -- Upgrade an existing character whose single size setting applied to both boards.
    DockOClockDB, DockOClockSightings = {sync = false, sound = "board", billboardScale = 90}, {}
    played, stopped, plates, guids = {}, {}, {}, {}
    function UnitFactionGroup() return "Alliance" end
    x, y, map = -8625.16, 1241.52, 0 -- city side of Idrieth, over 100 yd from the ship
    command = login(nil)
    local screen, overhead = copies("Auberdine")
    assert(screen and not overhead and screen.countdown == "Arrives in ~0:10")
    assert(DockOClockDB.screenScale == 90 and DockOClockDB.billboardScale == 90)
    assert(screen.x == 0 and screen.scale == .9 and screen.onUpdate and #played == 1)
    at(screen, 0, 52)
    for i = 1, 4 do tick(1) end
    finishDigitFlip(screen)
    assert(screen.countdown == "Arrives in ~0:06")
    local idrieth = attach(one, 276318)
    fire("NAME_PLATE_UNIT_ADDED", one)
    local same, twin = copies("Auberdine")
    assert(same == screen and twin.parent == idrieth and twin.countdown == screen.countdown)
    assert(twin.scale == .9)
    assert(twin.onUpdate and not screen.onUpdate and #played == 1, "second opening sound")
    idrieth.behind = true
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
    assert(copies("Auberdine") == screen and not twin.shown and #played == 1)
    idrieth.behind = false
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
    assert(twin.shown and not twin.onUpdate and #played == 1)
    command("anchor -120 85")
    at(screen, -120, 85)
    command("billboard 125")
    assert(screen.scale == .9 and twin.scale == 1.25)
    command("screen 85")
    assert(screen.scale == .85 and twin.scale == 1.25)
    at(screen, -120, 85)
    command("station 115")
    assert(DockOClockDB.stationScale == 115 and screen.scale == .85 and twin.scale == 1.25)
    assert(copies("Auberdine") == screen and select(2, copies("Auberdine")) == twin)
    assert(not screen.onUpdate and not twin.onUpdate and #played == 1, "resizing replayed the opening")
    -- The map preference works before WorldMapFrame loads and leaves both
    -- nearby countdowns running without replaying their opening.
    assert(DockOClockDB.showMapBoards and DockOClockDB.mapScale == 100)
    command("map off")
    assert(not DockOClockDB.showMapBoards and messages[#messages]:find("map boards off", 1, true))
    command("map 80")
    assert(not DockOClockDB.showMapBoards and DockOClockDB.mapScale == 80)
    assert(messages[#messages]:find("map boards 80%", 1, true))
    command("map 175")
    assert(DockOClockDB.mapScale == 80 and messages[#messages]:find("/doclock map 50–150", 1, true))
    assert(copies("Auberdine") == screen and select(2, copies("Auberdine")) == twin)
    assert(not screen.onUpdate and not twin.onUpdate and #played == 1)
    command("dockmasters off")
    assert(screen.shown and not twin.shown and not DockOClockDB.showDockmasters)
    command("demo")
    assert(screen.displayTitle == "DEMO ONLY")
    command("replay")
    assert(screen.displayTitle == "AUBERDINE")
    command("screen off")
    none()
    command = login(nil)
    assert(not DockOClockDB.showMapBoards and DockOClockDB.mapScale == 80)
    command("map on")
    assert(DockOClockDB.showMapBoards and messages[#messages]:find("map boards on", 1, true))
    assert(DockOClockDB.mapScale == 80)
    assert(not DockOClockDB.showDockmasters and not DockOClockDB.showDockBoard)
    assert(DockOClockDB.screenScale == 85 and DockOClockDB.billboardScale == 125 and DockOClockDB.stationScale == 115)
    none()
    command("dockmasters on")
    screen, overhead = copies("Auberdine")
    assert(not screen and overhead.parent == idrieth)
    command("fallback on")
    screen, twin = copies("Auberdine")
    assert(screen and not screen.onUpdate and twin == overhead and DockOClockDB.showDockBoard)
    assert(screen.scale == .85 and twin.scale == 1.25)
    assert(DockOClockDB.screenX == -120 and DockOClockDB.screenY == 85)
    at(screen, -120, 85)
    fire("PLAYER_LEAVING_WORLD")
    none()
    assert(not timer)
    fire("PLAYER_ENTERING_WORLD")
    assert(copies("Auberdine") and overhead.shown)
    x, y, map = -8800, 640, 0
    tick(1)
    none()

    -- A remote custom sign on another NPC never adds its stop to the screen.
    guids.target = guids[one]
    command("sign ratchet")
    screen, overhead = copies("Ratchet")
    assert(not screen and overhead.parent == idrieth)
    command("dockmasters off")
    none()
    assert(#DockOClockDB.signs == 1)
    command("dockmasters on")
    assert(select(2, copies("Ratchet")))

    -- Approach Feathermoon from the north, where the ferry is closer
    -- than the pier end. Only the pier end sets the 150/165 boundaries.
    DockOClockDB, DockOClockSightings = {sync = false}, {}
    plates, guids = {}, {}
    local pierX, pierY = -4209.4, 3290.6
    x, y, map = pierX + 151, pierY, 1
    command = login(nil)
    none()
    x = pierX + 150
    tick(1)
    local coast = assert(copies("The Forgotten Coast"))
    assert(coast.onUpdate and coast.displayClock == "~02:23")
    x = pierX + 165
    tick(1)
    assert(copies("The Forgotten Coast") == coast)
    x = pierX + 166
    tick(1)
    none()
    x = -4197.3
    tick(1)
    assert(copies("The Forgotten Coast") == coast and coast.onUpdate)

    -- Jadenvis is about 120 yards south of the ferry. Start a fresh
    -- visit at his position and verify that his board is island-side only.
    do
        local jadenvis = attach(one, 3700)
        x, y = -4316.84, 3292.65
        local doclock, client = login(nil)
        assert(client.Ledger.Observe("path-303", GetServerTime() * 1000.0 - 12))
        tick(1)
        local screen, overhead = copies("The Forgotten Coast")
        assert(screen and overhead.parent == jadenvis and screen.countdown == overhead.countdown)
        assert(overhead.countdown == "Board now · Leaves in 0:29")
        guids.target = guids[one]
        doclock("debug chat")
        assert(messages[#messages]:find("boat-feathermoon · side a", 1, true))
        -- Heading inland keeps his plate in range after the screen
        -- clears. His plate alone must not grant the screen exit buffer.
        x, y = pierX - 165, pierY
        tick(1)
        assert(copies("The Forgotten Coast") == screen)
        x = pierX - 166
        tick(1)
        local inland, plate = copies("The Forgotten Coast")
        assert(not inland and plate == overhead)
        x = pierX - 151
        tick(1)
        assert(not copies("The Forgotten Coast") and select(2, copies("The Forgotten Coast")) == overhead)
        x = pierX - 150
        tick(1)
        assert(copies("The Forgotten Coast") and select(2, copies("The Forgotten Coast")) == overhead)
        x, y = -4347.8, 2444.4
        tick(1)
        assert(not copies("The Forgotten Coast"))
        assert(copies("Feathermoon Stronghold") and not select(2, copies("Feathermoon Stronghold")))
        x = -4347.8 + 116
        tick(1)
        none()
    end

    -- Zorbin is about 121 yards inland. His board works on a fresh visit
    -- while the mainland screen still follows the ferry's 100/115 yards.
    do
        DockOClockDB, DockOClockSightings = {sync = false}, {}
        plates, guids = {}, {}
        local zorbin = attach(one, 14637)
        x, y, map = -4378.46, 2327.37, 1
        local doclock, client = login(nil)
        assert(client.Ledger.Observe("path-303", GetServerTime() * 1000.0 - 90108))
        tick(1)
        local screen, overhead = copies("Feathermoon Stronghold")
        assert(not screen and overhead.parent == zorbin)
        assert(overhead.countdown == "Board now · Leaves in 0:59")
        guids.target = guids[one]
        doclock("debug chat")
        assert(messages[#messages]:find("boat-feathermoon · side b", 1, true))
        x, y = -4347.8, 2444.4 - 101
        tick(1)
        assert(not copies("Feathermoon Stronghold"))
        y = 2444.4 - 100
        tick(1)
        local dock, plate = copies("Feathermoon Stronghold")
        assert(dock and plate == overhead and dock.countdown == plate.countdown)
        y = 2444.4 - 115
        tick(1)
        assert(copies("Feathermoon Stronghold") == dock)
        y = 2444.4 - 116
        tick(1)
        screen, plate = copies("Feathermoon Stronghold")
        assert(not screen and plate == overhead)
        x, y = -4197.3, 3286.6
        tick(1)
        assert(not select(2, copies("Feathermoon Stronghold")))
        assert(copies("The Forgotten Coast") and not select(2, copies("The Forgotten Coast")))
    end

    -- Menethil's Theramore countdown starts well before Adam's board.
    -- Simulate both nameplates staying visible throughout the walk.
    DockOClockDB, DockOClockSightings = {sync = false, tick = false}, {}
    played, stopped, plates, guids = {}, {}, {}, {}
    local adam, don = attach(one, 12658), attach(two, 12657)
    x, y, map = -3905.2, -585.8 + 221, 0
    local menethil, client = login(nil)
    none()
    assert(client.Ledger.Observe("path-292", GetServerTime() * 1000.0 - 53307))
    y = -585.8 + 220
    tick(1)
    local early, plate = copies("Theramore")
    assert(early and not plate and early.countdown == "Board now · Leaves in 1:00")
    guids.target = guids[one]
    menethil("sign")
    assert(messages[#messages]:find("not at a dock", 1, true))
    y = -585.8 + 110
    tick(1)
    assert(copies("Theramore") == early and not select(2, copies("Theramore")))
    y = -585.8 + 99
    tick(1)
    assert(copies("Theramore") == early and select(2, copies("Theramore")).parent == adam)
    assert(#played == 1 and early.countdown == "Board now · Leaves in 0:58")
    x, y = -3720.63, -596.35
    tick(1)
    assert(copies("Theramore") == early and not select(2, copies("Theramore")))
    assert(copies("Southshore") and select(2, copies("Southshore")).parent == don)
    assert(early.x < copies("Southshore").x, "Southshore belongs on the right at Menethil")
    x, y = -3905.2, -585.8 + 235
    tick(1)
    assert(copies("Theramore") == early and not copies("Southshore"))
    assert(early.x == 0, "the remaining screen board should recenter")
    menethil("screen off")
    none()
    menethil("screen on")
    assert(copies("Theramore"))
    y = -585.8 + 236
    tick(1)
    none()

    -- Southshore has its own 185/200-yard screen range. Approach from
    -- north of the ship so the pier is closer than Don Pompa.
    x, y = -3709.5 + 186, -575.1
    tick(1)
    none()
    x = -3709.5 + 185
    tick(1)
    local north, northPlate = copies("Southshore")
    assert(north and not northPlate and not copies("Theramore"))
    guids.target = guids[two]
    menethil("sign")
    assert(messages[#messages]:find("not at a dock", 1, true))
    x = -3709.5 + 200
    tick(1)
    assert(copies("Southshore") == north)
    x = -3709.5 + 201
    tick(1)
    none()

    -- At the Theramore ship, Don is just inside 185 yards even though
    -- his ship is farther away. Only Adam should have an overhead board.
    x, y = -3905.2, -585.8
    tick(1)
    local otherPier, otherPlate = copies("Southshore")
    assert(otherPier and not otherPlate and select(2, copies("Theramore")).parent == adam)
    assert(copies("Theramore").x < otherPier.x)
    x, y = -3720.63, -596.35
    tick(1)
    assert(copies("Southshore") == otherPier and select(2, copies("Southshore")).parent == don)
    assert(copies("Theramore") and not select(2, copies("Theramore")))
    assert(copies("Theramore").x < otherPier.x, "walking between piers reversed the screen boards")

    -- Enter Theramore from town, then leave past the ship. Only the
    -- screen countdown gets the extra range at both ends of the pier.
    plates, guids = {}, {}
    local decedra = attach(one, 12716)
    x, y, map = -4003.48, -4717.20 + 201, 1
    tick(1)
    none()
    y = -4717.20 + 200
    tick(1)
    local harbor, onDecedra = copies("Menethil Harbor")
    assert(harbor and not onDecedra)
    y = -4717.20 + 100
    tick(1)
    assert(copies("Menethil Harbor") == harbor and select(2, copies("Menethil Harbor")).parent == decedra)
    x, y = -4016.4, -4740.6 - 215
    tick(1)
    assert(copies("Menethil Harbor") == harbor and not select(2, copies("Menethil Harbor")))
    y = -4740.6 - 216
    tick(1)
    none()

    -- At Southshore the next stop is Auberdine. Walk toward Raul from
    -- town, then leave past the ship. Only the screen gets 15 more yards.
    plates, guids = {}, {}
    local sweete = attach(one, 276316)
    x, y, map = -1062.19 + 116, -555.41, 0
    command = login(nil)
    none()
    x = -1062.19 + 115
    tick(1)
    local auberdine, onRaul = copies("Auberdine")
    assert(auberdine and not onRaul and not copies("Southshore"))
    x = -1062.19 + 100
    tick(1)
    assert(copies("Auberdine") == auberdine and select(2, copies("Auberdine")).parent == sweete)
    x, y = -1102.6 - 130, -554.7
    tick(1)
    assert(copies("Auberdine") == auberdine and not select(2, copies("Auberdine")))
    x = -1102.6 - 131
    tick(1)
    none()
    x = -1102.6 - 116
    tick(1)
    none()
    x = -1102.6 - 115
    tick(1)
    assert(copies("Auberdine") and not select(2, copies("Auberdine")))

    -- Fit Thamarian's three screen cards without shrinking the hovering boards
    -- or overwriting the requested screen size when the window is narrow.
    local originalWidth, originalHeight = UIParent.GetWidth, UIParent.GetHeight
    function UIParent:GetWidth() return 720 end
    function UIParent:GetHeight() return 130 end
    x, y, map = 6494.53, 801.78, 1
    plates, guids = {}, {}
    local hub = attach(one, 12656)
    hub.y = 10 -- Keep the nameplate inside the short test window.
    command = login(nil)
    local openings = #played
    command("anchor -120 85")
    command("screen 150")
    command("billboard 75")
    local priorRight = -360
    for _, destination in ipairs({southPier, northPier, west}) do
        local card, npc = copies(destination)
        assert(card and npc.parent == hub and npc.displayClock == card.displayClock)
        assert(card.scale < 1 and npc.scale == .75 and DockOClockDB.screenScale == 150)
        assert((card.x - card.width/2) * card.scale > priorRight)
        assert(math.abs((card.height - card.offset) * card.scale - 130) < .001)
        priorRight = (card.x + card.width/2) * card.scale
    end
    assert(math.abs(priorRight - 344) < .001)
    assert(DockOClockDB.screenX == -120 and DockOClockDB.screenY == 85)
    UIParent.GetWidth, UIParent.GetHeight = originalWidth, originalHeight
    tick(1)
    assert(copies(west).scale == 1.5 and copies(west).clears == 0)
    assert(select(2, copies(west)).scale == .75)
    local left = copies(southPier)
    assert(math.abs((left.x - left.width/2) * left.scale + 584) < .001)
    command("billboard 100")
    assert(copies(west).scale == 1.5)
    command("screen 100")
    local middle, right = copies(northPier), copies(west)
    at(middle, -120, 85)
    local leftX, rightX = left.x, right.x
    command("anchor 500 0")
    at(right, 584 - right.width/2, 0)
    command("anchor reset")
    at(left, leftX + 120, 52)
    at(middle, 0, 52)
    at(right, rightX + 120, 52)
    assert(DockOClockDB.screenX == 0 and DockOClockDB.screenY == 52)
    assert(#played == openings and left.clears + middle.clears + right.clears == 0)

    -- Voyager supplies two simultaneous departures on a shared tower.
    -- Reordering and removing rows must leave the surviving flaps alone.
    api.GetAllServices, api.GetNextArrival = towerServices, towerArrival
    plates, guids = {}, {}
    x, y, map = 1354, -4642.7, 1
    function UnitFactionGroup() return "Horde" end
    played, stopped = {}, {}
    local frezzaPlate = attach(one, 9564)
    rows = {
        { id = tower1, side = "a", kind = "zeppelin", distanceYards = 5 },
        { id = tower2, side = "a", kind = "zeppelin", distanceYards = 20 },
    }
    arrival, departure, timed = 84, 122, true
    local before = calls
    command = login(api)
    local uc, plate = copies("Undercity")
    local gg = assert(copies("Grom'gol"))
    assert(uc.x > 0 and gg.x == -uc.x and uc.x - gg.x > uc.width)
    assert(plate.parent == frezzaPlate and uc.displayClock == "01:24" and plate.displayClock == uc.displayClock)
    assert(calls == before + 2 and #played == 1)
    rows[1], rows[2] = rows[2], rows[1]
    arrival = 83
    tick(1)
    assert(copies("Undercity") == uc and uc.x > 0 and uc.displayClock == "01:23")
    assert(calls == before + 4 and plate.displayClock == uc.displayClock)
    rows[1].distanceYards = 295
    rows[2].distanceYards = 116
    tick(1)
    assert(copies("Grom'gol") == gg and copies("Undercity") == uc and not plate.shown)
    rows[1].distanceYards = 296
    tick(1)
    assert(not gg.shown and not gg.onUpdate and uc.shown and uc.x == 0 and uc.clears == 0)
    assert(#played == 1)
    rows = {}
    tick(1)
    none()

    -- Approach Undercity from the north as Alliance. The screen rows
    -- start early, while both simulated nameplates keep their old range.
    do
        DockOClockDB, DockOClockSightings = {sync = false, sound = "off"}, {}
        plates, guids = {}, {}
        local zapetta, hin = attach(one, 9566), attach(two, 3150)
        function UnitFactionGroup() return "Alliance" end
        x, y, map = 2230, 265, 0
        command = login(nil)
        none()
        x = 2210
        tick(1)
        local org, orgPlate = copies("Orgrimmar")
        local grom, gromPlate = copies("Grom'gol")
        assert(org and grom and not orgPlate and not gromPlate)
        command("factions off")
        none()
        command("factions on")
        org, grom = copies("Orgrimmar"), copies("Grom'gol")
        x = 2060
        tick(1)
        assert(copies("Orgrimmar") == org and select(2, copies("Orgrimmar")).parent == zapetta)
        assert(copies("Grom'gol") == grom and select(2, copies("Grom'gol")).parent == hin)
        x = 2230
        tick(1)
        assert(copies("Orgrimmar") == org and not select(2, copies("Orgrimmar")))
        assert(not copies("Grom'gol"))
        x = 2240
        tick(1)
        none()
    end

    -- The nearby control is independent of the big board's Hostile filter.
    -- Both Grom'gol platforms are visible to an Alliance visitor by default.
    DockOClockDB, DockOClockSightings = {sync = false, sound = "off", boardHostile = false}, {}
    plates, guids = {}, {}
    local nezraz, squibby = attach(one, 3149), attach(two, 12137)
    function UnitFactionGroup() return "Alliance" end
    x, y, map = -12430, 211, 0
    command = login(nil)
    local function gromgol()
        for destination, owner in pairs({Orgrimmar = nezraz, Undercity = squibby}) do
            local card, npc = copies(destination)
            assert(card and npc and npc.parent == owner and card.displayClock == npc.displayClock)
        end
        assert(DockOClockDB.showHostile and not DockOClockDB.boardHostile)
    end
    gromgol()
    command("factions off")
    none()
    guids.target = guids[one]
    command("debug chat")
    assert(messages[#messages]:find("/doclock hostile on", 1, true))
    command = login(nil)
    none()
    assert(not DockOClockDB.showHostile)
    command("hostile on")
    command("friendly off")
    command("neutral off")
    gromgol()
    assert(not DockOClockDB.showFriendly and not DockOClockDB.showNeutral)
    command("factions on")
    assert(DockOClockDB.showFriendly and DockOClockDB.showNeutral)
    gromgol()
    command("factions off")
    x, y = -14298, 539
    tick(1)
    assert(copies("Ratchet"), "a neutral departure was filtered out")
    command("neutral off")
    none()
    command = login(nil)
    none()
    assert(DockOClockDB.boardNeutral and not DockOClockDB.showNeutral)
    x, y = -8625.16, 1271.52
    tick(1)
    assert(copies("Auberdine"), "a friendly departure was filtered out")
    command("friendly off")
    none()
    command("friendly on")
    assert(copies("Auberdine") and not DockOClockDB.showHostile and not DockOClockDB.showNeutral)
    function UnitFactionGroup() return "Horde" end
    tick(1)
    none()
    command("factions on")
    assert(copies("Auberdine"))

    -- A taxi owns the screen during flight, independently of dock boards,
    -- sound and faction filters. Landing restores the regular dock display.
    do
        local faction, hooks, airborne, available, ready = UnitFactionGroup, {}, false, true, false
        function UnitFactionGroup() return "Alliance" end
        function hooksecurefunc(name, callback) hooks[name] = callback end
        function UnitOnTaxi(unit) return unit == "player" and airborne end
        function GetTaxiMapID() if available then return 1415 end end
        C_TaxiMap = {}
        function C_TaxiMap.GetAllTaxiNodes(mapID)
            if not ready or mapID ~= 1415 then return {} end
            return {
                { slotIndex = 1, nodeID = 2, state = 0, name = "Stormwind" },
                { slotIndex = 2, nodeID = 6, state = 1, name = "Ironforge, Dun Morogh" },
            }
        end
        function GetNumRoutes(slot) if slot == 2 then return 1 end end
        function TaxiGetNodeSlot(slot, hop, from) return from and 1 or 2 end
        function TakeTaxiNode(slot)
            -- The client can close the map before the selection post-hook.
            fire("TAXIMAP_CLOSED")
            available = false
            fire("TAXI_NODE_STATUS_CHANGED")
            hooks.TakeTaxiNode(slot)
        end
        DockOClockDB = {sync = false, sound = "all", flightTimes = {["Alliance:2:6"] = 60}}
        played, stopped, plates, guids = {}, {}, {}, {}
        command = login(nil)
        assert(DockOClockDB.showFlights and DockOClockDB.flightSound)
        local card = assert(copies("Auberdine"))
        fire("TAXIMAP_OPENED")
        ready = true
        fire("TAXI_NODE_STATUS_CHANGED")
        TakeTaxiNode(2)
        tick(1)
        assert(copies("Auberdine") == card and not copies("Ironforge"))
        airborne = true
        tick(1)
        assert(copies("Ironforge") == card and card.displayClock == "01:00" and not copies("Auberdine"))
        local roll = #played
        assert(roll > 1 and not stopped[roll] and played[roll].path:find("Opening", 1, true))
        command("screen off")
        command("friendly off")
        command("flightsound off")
        assert(copies("Ironforge") == card and card.silent and stopped[roll])
        tick(1)
        assert(card.displayClock == "00:59")
        command("flights off")
        none()
        command("flights on")
        assert(copies("Ironforge") == card and card.silent)
        command("screen on")
        command("friendly on")
        assert(not copies("Auberdine"))
        fire("PLAYER_LEAVING_WORLD")
        none()
        fire("PLAYER_ENTERING_WORLD")
        for i = 1, 5 do tick(1) end
        assert(copies("Ironforge") == card and card.displayClock == "00:54" and #played == roll)
        local function checkReminder()
            assert(card.displayClock == "00:31")
            tick(1)
            assert(card.displayClock == "00:30" and card.onUpdate)
            -- Even the opening clock digits settle within 0.75s. The
            -- destination and status drums must still be turning.
            clock = clock + .75
            card:onUpdate(.75)
            assert(card.onUpdate, "only the digits rolled at 30 seconds")
            for remaining = 29, 27, -1 do
                tick(1)
                assert(copies("Ironforge") == card and card.displayClock == "00:" .. remaining)
            end
            finishDigitFlip(card) -- no second roll below the threshold
        end
        for i = 1, 23 do tick(1) end
        checkReminder()
        assert(card.silent and #played == roll)
        airborne = false
        tick(1)
        assert(not copies("Ironforge") and copies("Auberdine") == card and not card.silent)
        assert(#played == roll + 1 and played[#played].path:find("Opening", 1, true))

        -- With second clicks off, the next flight should still play one
        -- full opening sound on takeoff and one at the landing reminder.
        command("tick off")
        command("flightsound on")
        DockOClockDB.flightTimes["Alliance:2:6"] = 35
        available, airborne = true, true
        fire("TAXIMAP_OPENED")
        TakeTaxiNode(2)
        for i = 1, 5 do tick(1) end
        checkOpening(roll + 2)
        checkReminder()
        checkOpening(roll + 3)
        airborne = false
        tick(1)
        UnitFactionGroup = faction
        hooksecurefunc, UnitOnTaxi, GetTaxiMapID, C_TaxiMap = nil, nil, nil, nil
        GetNumRoutes, TaxiGetNodeSlot, TakeTaxiNode = nil, nil, nil
    end
end

-- Myizz is one stationary NPC in Booty Bay. His customized sign should
-- survive a different spawn GUID without becoming a general "all" sign.
do
    local key = "boat-bootybay-ratchet:a"
    local old = "Creature-0-41972-0-11027277-2834-0000000001"
    local sign = {id = 6, npc = 2834, name = "Myizz Luckycatch", guid = old, stop = key}
    local guard = {id = 5, npc = 6086, name = "Auberdine Sentinel",
        guid = "Creature-0-1-2-3-6086-AA", stop = "boat-auberdine-ruttheran:a"}
    DockOClockDB = { signs = {guard, sign}, sync = false, showDockBoard = false }
    DockOClockSightings, plates, guids = {}, {}, {}
    local myizz = attach(one, 2834)
    attach(two, 6086)
    guids.target, plates.target = guids[one], myizz
    local mapID = 1434
    function C_Map.GetBestMapForUnit() return mapID end
    x, y, map = -14550, 475, 0
    command = login(nil)
    checkBillboards(1)
    check("Ratchet", "Arrives in ~4:01", myizz)
    command("debug chat")
    assert(messages[#messages]:find("boat-bootybay-ratchet · side a", 1, true))
    assert(messages[#messages]:find("attached to nameplate1", 1, true))
    command("sign ratchet")
    assert(#DockOClockDB.signs == 2 and sign.guid == old and not sign.all)
    mapID = 1439
    tick(1)
    checkBillboards(0)
    command("debug chat")
    assert(messages[#messages]:find("different spawn ID", 1, true))
    mapID = secret
    tick(1)
    checkBillboards(0)
    mapID = 1434
    guids[one], guids.target = secret, secret
    function UnitCreatureID(unit) if unit == one or unit == "target" then return 2834 end end
    tick(1)
    checkBillboards(0)
    command("debug chat")
    assert(messages[#messages]:find("ID unavailable", 1, true))
    UnitCreatureID = nil
    guids[one] = "Creature-0-99-0-200-2834-0000000002"
    guids.target = guids[one]
    command = login(nil)
    checkBillboards(1)
    assert(label("Ratchet").parent == myizz)
    command("unsign")
    assert(#DockOClockDB.signs == 1 and DockOClockDB.signs[1] == guard)
    checkBillboards(0)
end

-- The original north and south signs were placed with /sign, without
-- /bind tags. Both guards have new GUIDs and neither exposes coordinates.
do
    local function sentinelSign(id, stop)
        return {id = id, npc = 6086, name = "Auberdine Sentinel", zone = "Darkshore",
            stop = stop, guid = "Creature-0-10-1-11-6086-000000000" .. id}
    end
    DockOClockDB = {sync = false, sound = "board", showDockBoard = false, signs = {
        sentinelSign(4, "boat-auberdine-menethil:a"),
        sentinelSign(5, "boat-auberdine-ruttheran:a"),
    }}
    DockOClockSightings, plates, guids, played, stopped = {}, {}, {}, {}, {}
    function UnitFactionGroup() return "Alliance" end
    function UnitPosition(unit)
        if unit == "player" then return x, y, 0, map end
    end
    function C_Map.GetBestMapForUnit(unit)
        if unit == "player" then return map == 1 and 1439 or 1434 end
    end
    function CheckInteractDistance(unit) return plates[unit] ~= nil end
    local function pair(layer)
        for _, unit in ipairs({one, two}) do
            attach(unit, 6086)
            guids[unit] = "Creature-0-" .. layer .. "-1-42-6086-000000000" .. unit:sub(-1)
        end
    end
    local function winner(destination)
        checkBillboards(1)
        local board = assert(label(destination), "wrong sentinel destination")
        local unit = board.parent.namePlateUnitToken
        assert((unit == one or unit == two) and not board.parent.behind)
        return unit
    end
    local function target(unit)
        plates.target, guids.target = plates[unit], guids[unit]
    end

    x, y, map = 6575.31, 769.69, 1
    pair(20)
    command = login(nil)
    local selected = winner(northPier)
    for i = 1, 4 do tick(1) end
    assert(winner(northPier) == selected and #played == 1)
    target(selected)
    command("debug chat")
    assert(messages[#messages]:find("boat-auberdine-ruttheran · side a", 1, true))
    assert(messages[#messages]:find("attached to " .. selected, 1, true))
    plates.target, guids.target = nil, nil

    plates[one].behind, plates[two].behind = true, true
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", selected)
    checkBillboards(0)
    plates[one].behind, plates[two].behind = false, false
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", selected)
    selected = winner(northPier)
    assert(not label(northPier).onUpdate and #played == 1, "camera turn replayed the sentinel opening")

    -- A new owner takes over the winner's token without a removal event.
    local other = selected == one and two or one
    attach(selected, 68)
    tick(1)
    assert(winner(northPier) == other, "the second sentinel did not take over")
    local overview = attach("nameplate3", 12656)
    fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    checkBillboards(4)
    local destinations = {}
    for _, frame in ipairs(frames) do
        if frame.shown and frame.parent == overview then destinations[frame.destination] = true end
    end
    assert(destinations[northPier] and destinations[west] and destinations[southPier])
    plates.nameplate3, guids.nameplate3 = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    assert(winner(northPier) == other)

    -- Rediscover the same NPC type in town, on another continent and at
    -- the south pier. Stale nameplate tokens must never carry a north sign.
    pair(30)
    x, y = 6330, 505
    tick(1)
    checkBillboards(0)
    x, y, map = 6430.78, 815.54, 0
    tick(1)
    checkBillboards(0)
    map = 1
    tick(1)
    winner(southPier)
    pair(40)
    command = login(nil)
    selected = winner(southPier)
    other = selected == one and two or one
    target(other)
    command("bind south")
    assert(winner(southPier) == other, "rebinding did not move the south board")
    target(selected)
    command("bind south")
    tick(1)
    assert(winner(southPier) == selected, "repeated binding left duplicate south boards")
    assert(#DockOClockDB.signs == 2 and DockOClockDB.signs[1].anchor.source == "player")
    assert(DockOClockDB.signs[1].anchor.x == x and DockOClockDB.signs[1].anchor.y == y)
    command("sign")
    assert(#DockOClockDB.signs == 2 and DockOClockDB.signs[1].pier == "south")
    local legacy = DockOClockDB.signs[2]
    attach("nameplate3", 6740)
    target("nameplate3")
    command("bind north")
    assert(#DockOClockDB.signs == 3)
    command("unbind north")
    assert(#DockOClockDB.signs == 2 and DockOClockDB.signs[2] == legacy)

    -- With no saved signs, each pier has a single automatic board. It
    -- must coexist with all three Thamarian frames, even for the same stop.
    DockOClockDB = {sync = false, showDockBoard = false}
    plates, guids = {}, {}
    pair(50)
    command = login(nil)
    winner(southPier)
    x, y = 6510.25, 829.29
    tick(1)
    checkBillboards(0)
    x, y = 6575.31, 769.69
    tick(1)
    selected = winner(northPier)
    overview = attach("nameplate3", 12656)
    fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
    checkBillboards(4)
    plates.nameplate3, guids.nameplate3 = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    target(selected)
    command("debug chat")
    assert(messages[#messages]:find("boat-auberdine-ruttheran · side a", 1, true))
    command("unbind north")
    checkBillboards(0)
    local bindAddon
    command, bindAddon = login(nil)
    checkBillboards(0)
    command("bind north")
    assert(winner(northPier) == selected)
    assert(#DockOClockDB.signs == 1 and DockOClockDB.signs[1].anchor.source == "player")
    -- Placement uses QuestieDB even if the client provides a different
    -- live reading. Still check the guard's actual post during rendering.
    local nearby = selected
    function UnitPosition(unit)
        if unit == "player" then return x, y, 0, map end
        if unit == nearby or unit == "target" then return x + 2, y + 3, 0, map end
        return x + 80, y, 0, map
    end
    bindAddon.WorldLandmarks.NearestSpawn = function(id, player)
        if id == 6086 and player.x == x and player.y == y and player.map == map then
            return { x=x-1, y=y+4, map=map, source="questie" }
        end
    end
    command("bind north")
    local anchor = DockOClockDB.signs[1].anchor
    assert(#DockOClockDB.signs == 1 and anchor.source == "questie" and anchor.x == x-1 and anchor.y == y+4)
    assert(messages[#messages]:find("QuestieDB", 1, true))
    nearby = selected == one and two or one
    tick(1)
    assert(winner(northPier) == nearby)

    -- The player can see a plate before getting into interaction range.
    -- A saved player anchor at the far side of the pair must not delay it.
    function UnitPosition(unit)
        if unit == "player" then return x, y, 0, map end
    end
    function CheckInteractDistance() return false end
    local saved = sentinelSign(5, "boat-auberdine-ruttheran:a")
    saved.anchor = { x = 6583, y = 769.69, map = 1, source = "player" }
    DockOClockDB = {sync = false, showDockBoard = false, sound = "board", signs = {saved}}
    plates, guids, played = {}, {}, {}
    x, y = 6575.31 - 45, 769.69
    command = login(nil)
    checkBillboards(0)
    pair(60)
    fire("NAME_PLATE_UNIT_ADDED", one)
    fire("NAME_PLATE_UNIT_ADDED", two)
    selected = winner(northPier)
    for _, distance in ipairs({41, 35, 28, 20, 35, 44}) do
        x = 6575.31 - distance
        tick(1)
        assert(winner(northPier) == selected)
    end
    finishDigitFlip(label(northPier))
    assert(#played == 1)
    plates[one], plates[two], guids[one], guids[two] = nil, nil, nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", one)
    fire("NAME_PLATE_UNIT_REMOVED", two)
    checkBillboards(0)

    -- No saved sign or previously recognized guards required on approach.
    DockOClockDB = {sync = false, showDockBoard = false}
    x, y = 6430.78 + 40, 815.54
    pair(61)
    command = login(nil)
    winner(southPier)

    -- Walking away from the junction, the known junction guard must
    -- never borrow the south board, even if the pier is now closer.
    plates, guids = {}, {}
    x, y = 6510.25, 829.29
    attach(one, 6086)
    command = login(nil)
    checkBillboards(0)
    x, y = 6430.78 + 45, 815.54
    tick(1)
    checkBillboards(0)
    attach(two, 6086)
    guids[two] = guids[one] .. "2"
    fire("NAME_PLATE_UNIT_ADDED", two)
    assert(winner(southPier) == two)
    x = 6430.78 + 40
    tick(1)
    assert(winner(southPier) == two)
    plates[two], guids[two] = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", two)
    checkBillboards(0)

    -- Where the client provides a guard position it beats player proximity.
    x, y = 6510.25, 829.29
    function UnitPosition(unit)
        if unit == "player" or unit == one then return x, y, 0, map end
        if unit == two then return 6429.47, 810.95, 0, 1 end
    end
    attach(two, 6086)
    guids[two] = guids[one] .. "3"
    fire("NAME_PLATE_UNIT_ADDED", two)
    assert(winner(southPier) == two)
end

-- Both city entrances and platforms have screens independent of nameplates.
-- Ironforge and both platforms also have NPC boards.
do
    local faction = "Alliance"
    function UnitFactionGroup() return faction end
    function UnitPosition(unit)
        if unit == "player" and x then return x, y, 0, map end
    end
    function C_Map.GetBestMapForUnit() if map == 0 then return 1455 end end
    -- The wrapped server clock starts at 58,049 ms of the 143,333 ms loop.
    function GetServerTime() return 1797350493 + math.floor(clock) end
    DockOClockSightings, DockOClockNauticus = {}, {}
    DockOClockDB = {sync = false, sound = "board", showDockBoard = true, showAllFactions = false}

    local function tramCopies(onScreen, onPlate)
        local screen, overhead
        for _, frame in ipairs(frames) do
            if frame ~= driver and frame.shown then
                if frame.screen then
                    assert(not screen and frame.parent == UIParent and not frame.silent)
                    assert(not frame.tramInside and not frame.tramSide)
                    screen = frame
                else
                    assert(not overhead and frame.parent == plates[one] and frame.anchor == plates[one])
                    assert((frame.silent == true) == onScreen, "the screen copy should own the sound")
                    overhead = frame
                end
            end
        end
        assert((screen ~= nil) == onScreen and (overhead ~= nil) == onPlate)
        if screen and overhead then assert(screen.state == overhead.state) end
        return screen, overhead
    end
    local function ironforge(onScreen, onPlate, track, digits)
        local screen, overhead = tramCopies(onScreen, onPlate)
        for _, frame in pairs({screen, overhead}) do
            assert(track and frame.displayTitle:match("^TRAM " .. track .. "%s*$"), frame.displayTitle)
            assert(not frame.tramInside and frame.displayClock == "~" .. digits, frame.displayClock)
        end
        return screen or overhead
    end

    -- With no map projection the city-bounds fallback includes Lomac.
    -- Looking down the tunnel from Ironforge, left is the far rail.
    plates, guids, played, stopped = {}, {}, {}, {}
    x, y, map = -4843, -1283, 0
    attach(one, 4081)
    command = login(nil)
    assert(DockOClockDB.showAllFactions == nil and not DockOClockDB.showHostile)
    assert(DockOClockDB.showFriendly and DockOClockDB.showNeutral)
    assert(ironforge(true, true, "FAR", "00:02").countdown == "Arrives in ~0:02")
    assert(#played == 1)
    command("screen off")
    ironforge(false, true, "FAR", "00:02")
    command("screen on")
    command("dockmasters off")
    ironforge(true, false, "FAR", "00:02")
    command("dockmasters on")
    ironforge(true, true, "FAR", "00:02")
    tick(1)
    tick(1)
    assert(ironforge(true, true, "FAR", "00:12").countdown == "Leaves in ~0:12")
    clock = 12
    tick(1)
    ironforge(true, true, "FAR", "00:01")
    tick(1)
    assert(ironforge(true, true, "NEAR", "00:58").countdown == "Arrives in ~0:58")
    x, y, map = nil, nil, nil
    tick(1)
    ironforge(false, true, "NEAR", "00:57")

    -- Shift the projection away from both the fallback and the NPC. No
    -- nameplate is needed at the inclusive 30-yard entrance boundary.
    local ifNorth, ifWest, ifProjections = -4800, -1260, 0
    function CreateVector2D(u, v) return {x=u, y=v} end
    function C_Map.GetWorldPosFromMapPos(ui, pos)
        if ui ~= 1455 then return end
        assert(pos.x == 0.7345 and pos.y == 0.5045)
        ifProjections = ifProjections + 1
        return 0, {GetXY = function() return ifNorth, ifWest end}
    end
    plates, guids = {}, {}
    DockOClockDB.sound = "off"
    x, y, map = ifNorth + 18, ifWest + 24.1, 0
    command = login(nil)
    assert(ifProjections == 1)
    ironforge(false, false)
    y = ifWest + 24
    tick(1)
    ironforge(true, false, "FAR", "00:01")
    y = ifWest + 24.1
    tick(1)
    ironforge(false, false)
    x, y = ifNorth, ifWest
    tick(1)
    ironforge(true, false, "FAR", "00:11")
    map = 369
    tick(1)
    ironforge(false, false)
    C_Map.GetWorldPosFromMapPos = nil

    local function station(npc, destination, provider)
        plates, guids = {}, {}
        attach(one, npc)
        command = login(provider)
        local screen, row = tramCopies(x ~= nil, true)
        assert(row.destination == destination and row.tramInside and row.displayTitle == "")
        return row, screen
    end
    local function follow(npc, destination, left, right)
        played, stopped = {}, {}
        local arrows, card = station(npc, destination)
        assert(#played == 1, "expected one opening for both tram boards")
        local function at(second, side, phase, digits)
            -- Skip the middle of long runs. Neither board needs a
            -- nameplate or zone event to switch to the next train.
            if second > 0 then
                clock = second - 1
                tick(1)
            end
            local screen, overhead = tramCopies(true, true)
            assert(screen == card and overhead == arrows and screen.destination == destination)
            assert(overhead.tramInside and overhead.displayTitle == "" and overhead.tramSide == side)
            assert(screen.displayTitle == "TRAM " .. (side == "left" and left or right), screen.displayTitle)
            assert(screen.phase == phase and overhead.phase == phase, "wrong tram signal at " .. second)
            assert(screen.displayClock == "~" .. digits and overhead.displayClock == screen.displayClock)
            assert(screen.displayStatus == (phase == "boarding" and "LEAVES IN " or "ARRIVES IN"))
        end
        at(0,  "left",  "waiting",  "00:02")
        at(1,  "left",  "waiting",  "00:01")
        at(2,  "left",  "boarding", "00:12")
        at(13, "left",  "boarding", "00:01")
        at(14, "right", "waiting",  "00:58")
        at(71, "right", "waiting",  "00:01")
        at(72, "right", "boarding", "00:14")
        guids.target = guids[one]
        command("debug chat")
        assert(messages[#messages]:find("right track · Leaves in ~0:14", 1, true))
        at(85, "right", "boarding", "00:01")
        at(86, "left",  "waiting",  "00:59")

        command("screen off")
        tramCopies(false, true)
        command("screen on")
        command("dockmasters off")
        tramCopies(true, false)
        command("dockmasters on")
        tramCopies(true, true)
        command("friendly off")
        tramCopies(false, false)
        command("friendly on")
        tramCopies(true, true)
        plates[one], guids[one], guids.target = nil, nil, nil
        fire("NAME_PLATE_UNIT_REMOVED", one)
        assert(tramCopies(true, false).displayTitle == "TRAM " .. left)
    end

    -- The north rail is nearest both entrances, on opposite sides when
    -- facing into the tunnel from Monty and Nipsy.
    DockOClockDB.sound = "board"
    x, y, map = -20, 9, 369
    follow(12997, "Stormwind", "FAR ", "NEAR")
    y = 1250
    tick(1)
    tramCopies(false, false)
    y = 2492
    tick(1)
    local arrival = tramCopies(true, false)
    assert(arrival.destination == "Ironforge" and arrival.displayTitle == "TRAM NEAR")
    follow(13018, "Ironforge", "NEAR", "FAR ")
    DockOClockDB.sound = "off"
    -- The client can withhold all coordinates inside the instance. A
    -- visible plate with a unique NPC ID still identifies the platform.
    x, y, map = nil, nil, nil
    tick(1)
    tramCopies(false, false)
    assert(station(12997, "Stormwind").tramInside)
    assert(station(13018, "Ironforge").tramInside)
    command("dockmasters off")
    checkBillboards(0)
    command("dockmasters on")
    checkBillboards(1)
    faction = "Horde"
    tick(1)
    checkBillboards(0)
    command("factions on")
    checkBillboards(1)
    assert(label("Ironforge").tramInside)
    command("factions off")
    checkBillboards(0)

    -- A connected Voyager with no local departures still allows the
    -- tram clock. Instance ID is the eighth GetInstanceInfo return.
    faction, rows = "Alliance", {}
    function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,369 end
    local before = calls
    assert(station(13018, "Ironforge", api).tramSide == "left")
    assert(calls == before and callbacks.FT_CALIBRATED)
    fire("PLAYER_LEAVING_WORLD")
    checkBillboards(0)
    function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,33 end
    fire("PLAYER_ENTERING_WORLD")
    checkBillboards(0)

    plates, guids = {}, {}
    -- Use a shifted projection so an accidental hard-coded trigger or a
    -- reversed coordinate pair cannot pass the 50-yard boundary check.
    local north, west, projections = -8370, 560, 0
    function C_Map.GetWorldPosFromMapPos(ui, pos)
        if ui == 1455 then return end
        assert(ui == 1453 and pos.x == 0.6625 and pos.y == 0.3428)
        projections = projections + 1
        return 0, {GetXY = function() return north, west end}
    end
    x, y, map = north + 30, west + 40.1, 0
    command = login(api)
    assert(projections == 1 and not label("Ironforge"))
    y = west + 40
    tick(1)
    local screen = assert(label("Ironforge"))
    assert(screen.screen and screen.parent == UIParent and not screen.tramInside)
    local function stormwind(second, track, status, digits)
        if second > 1 then
            clock = second - 1
            tick(1)
        end
        assert(label("Ironforge") == screen and screen.displayTitle == "TRAM " .. track)
        assert(screen.displayStatus == status and screen.displayClock == "~" .. digits, screen.countdown)
    end
    -- Follow each train through its arrival and boarding window, then
    -- switch to the next track's arrival on the same screen board.
    stormwind(1,  "NEAR", "ARRIVES IN", "00:01")
    command("dockmasters off")
    stormwind(2,  "NEAR", "LEAVES IN ", "00:12")
    stormwind(13, "NEAR", "LEAVES IN ", "00:01")
    stormwind(14, "FAR ", "ARRIVES IN", "00:58")
    stormwind(71, "FAR ", "ARRIVES IN", "00:01")
    stormwind(72, "FAR ", "LEAVES IN ", "00:14")
    stormwind(85, "FAR ", "LEAVES IN ", "00:01")
    stormwind(86, "NEAR", "ARRIVES IN", "00:59")
    command("screen off")
    assert(not label("Ironforge"))
    command("screen on")
    assert(label("Ironforge"))
    y = west + 40.1
    tick(1)
    assert(not label("Ironforge") and projections == 1)
    x, y, map = north, west, 369
    tick(1)
    assert(not label("Ironforge"))
    -- Standalone works with the city bounds when projection is unavailable.
    C_Map.GetWorldPosFromMapPos = nil
    x, y, map = -8390.83, 571.82, 0
    command = login(nil)
    local fallback = assert(label("Ironforge"))
    assert(fallback.screen and fallback.displayTitle == "TRAM NEAR")
    assert(fallback.displayStatus == "ARRIVES IN" and fallback.displayClock == "~00:02")
    x, y, map = nil, nil, nil
    tick(1)
    assert(not label("Ironforge"))
end

-- A passenger can calibrate a rail without a nameplate, even when Voyager
-- supplies the other routes. Use the ordinary poll with no fast ticker.
do
    DockOClockDB, DockOClockSightings, DockOClockNauticus = {sync = false, sound = "off"}, {}, {}
    plates, guids, rows = {}, {}, {}
    local start = 1797401244
    map = 369
    function GetServerTime() return start + math.floor(clock) end
    function GetInstanceInfo() return nil,nil,nil,nil,nil,nil,nil,map end
    function UnitFactionGroup() return "Alliance" end
    function GetUnitSpeed() return 0 end
    function UnitPosition(unit)
        if unit ~= "player" then return end
        if map == 369 then
            local fraction = math.max(0, math.min(1, (clock - 4) / 58.633))
            return 4.5, 2491 - 2483 * fraction, 0, map
        end
        return -8390.83, 571.82, 0, map
    end
    function C_Map.GetBestMapForUnit() if map == 0 then return 1453 end end
    C_Map.GetWorldPosFromMapPos = nil
    command = login(api)
    assert(callbacks.FT_CALIBRATED)
    assert(label("Ironforge").screen)
    for _ = 1, 33 do tick(1) end
    checkBillboards(0)
    for _ = 1, 33 do tick(1) end
    assert(label("Stormwind").screen and not label("Ironforge"))
    local first = #messages + 1
    command("tram")
    local report = table.concat(messages, " ", first):lower()
    assert(report:find("north ride") and report:find("south estimated"), report)
    fire("PLAYER_LEAVING_WORLD")

    -- Log back in at the Stormwind entrance one cycle later. The north
    -- car actually left two seconds later than the default timetable.
    start, map = start + 143, 0
    command = login(nil)
    local screen = assert(label("Ironforge"))
    local function rail(track, status, digits)
        assert(screen == label("Ironforge") and screen.screen and screen.displayTitle == "TRAM " .. track)
        assert(screen.displayStatus == status and screen.displayClock == digits, screen.countdown)
    end
    rail("NEAR", "BOARD NOW ", "00:05")
    for _ = 1, 3 do tick(1) end
    rail("NEAR", "BOARD NOW ", "00:02")
    for _ = 1, 5 do tick(1) end
    rail("FAR ", "ARRIVES IN", "~00:53")
    clock = 79
    tick(1)
    rail("NEAR", "ARRIVES IN", "00:56")
    command("tram reset")
    tick(0)
    rail("NEAR", "ARRIVES IN", "~00:54")
end

-- A ship's captain travels with the route. Thamarian can show the same
-- destination at the pier, but his board keeps the shore boarding prompt.
do
    DockOClockDB = {sync = false, sound = "off", showDockBoard = false}
    DockOClockSightings, DockOClockNauticus, plates, guids = {}, {}, {}, {}
    x, y, map = 6494.53, 801.78, 1
    function GetServerTime() return 1797955285 + math.floor(clock) end
    function UnitPosition(unit)
        if unit == "player" and x then return x, y, 0, map end
    end
    function C_Map.GetBestMapForUnit() return 1439 end
    local shore, captain = attach(one, 12656), attach(two, 280602)
    local client
    command, client = login(nil)
    local function inPort(leaves, boarding)
        checkBillboards(4)
        local ship, dock
        for _, frame in ipairs(frames) do
            if frame.shown and frame.destination == northPier then
                if frame.parent == captain then ship = frame end
                if frame.parent == shore then dock = frame end
            end
        end
        assert(ship and ship.countdown == leaves and ship.displayStatus == "LEAVES IN ")
        assert(dock and dock.countdown == boarding)
        assert(label(west).parent == shore and label(southPier).parent == shore)
    end
    inPort("Leaves in ~0:52", "Leaves in ~0:52")
    assert(not next(DockOClockSightings.Harbor), "a captain sighting must not calibrate the ship")
    -- A ride places us two seconds before departure on path 293.
    assert(client.Ledger.Observe("path-293", GetServerTime() * 1000.0 - 264286))
    tick(1)
    inPort("Leaves in 0:01", "Board now · Leaves in 0:01")
    command("captains off")
    checkBillboards(3)
    check(northPier, "Board now · Leaves in 0:01", shore)
    command("dockmasters off")
    checkBillboards(0)
    command("captains on")
    checkBillboards(1)
    check(northPier, "Leaves in 0:01", captain)
    command("dockmasters on")
    inPort("Leaves in 0:01", "Board now · Leaves in 0:01")
    command("friendly off")
    checkBillboards(0)
    command("friendly on")
    inPort("Leaves in 0:01", "Board now · Leaves in 0:01")
    plates[one], guids[one] = nil, nil
    fire("NAME_PLATE_UNIT_REMOVED", one)
    x, y = 7400, 830
    tick(1)
    checkBillboards(1)
    assert(check(northPier, "Arrives in 1:32", captain).displayStatus == "ARRIVES IN")
    captain.behind = true
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", two)
    checkBillboards(0)
    captain.behind = false
    fire("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED", two)
    check(northPier, "Arrives in 1:32", captain)
    command("captains off")
    checkBillboards(0)
    command("captains on")
    check(northPier, "Arrives in 1:32", captain)

    -- Reload at sea without any nearby dock, then arrive and reverse.
    fire("PLAYER_LEAVING_WORLD")
    checkBillboards(0)
    clock = 93
    fire("PLAYER_ENTERING_WORLD")
    fire("NAME_PLATE_UNIT_ADDED", two)
    check(northPier, "Arrives in 0:01", captain)
    x, y = 8533.7, 1025.1
    tick(1)
    assert(check("Auberdine", "Leaves in 1:00", captain).displayStatus == "LEAVES IN ")
    clock = 153
    tick(1)
    check("Auberdine", "Arrives in 1:45", captain)
    guids[two] = secret
    tick(1)
    checkBillboards(0)

    -- A custom captain follows the entire three-stop circuit even when
    -- the stop named in the command is no longer the ship's destination.
    x, y, map = -1102.6, -554.7, 0
    local custom = attach(two, 999999)
    guids.target, plates.target = guids[two], custom
    fire("NAME_PLATE_UNIT_ADDED", two)
    assert(client.Ledger.Observe("path-11167", GetServerTime() * 1000.0 - 303665))
    command("captain Southshore")
    tick(1)
    assert(#DockOClockDB.signs == 1)
    check("Auberdine", "Leaves in 0:01", custom)
    tick(1)
    check("Auberdine", "Arrives in 1:25", custom)
    command("captains off")
    checkBillboards(0)
    command("captains on")
    check("Auberdine", "Arrives in 1:25", custom)
    command("unsign 1")
    checkBillboards(0)
end
