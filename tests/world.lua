-- Exercise the actual slash handler, event loop, timing and texture renderer.
local _, loadAddon = ...
local function noop() end
local x, y, z, map, heading, zoom = 500, -150, 0, 0, 0, 10
local hidden, clock, positions, zooms = {}, 0, 0, 0
local mouseX, mouseY, output
local frames, events, timer, addon, board, driver
local plates, guids = {}, {}
local wantVertices = true
UIParent = {}
function UIParent:GetWidth() return 1600 end
function UIParent:GetHeight() return 900 end
function UIParent:GetEffectiveScale() return .75 end
function UIParent:IsVisible() return true end
SlashCmdList = {}
function print(message) output = message end
function issecretvalue(value) return value == hidden end
function GetServerTime() return 1797350400 + clock end
function GetTime() return clock end
function UnitFactionGroup() return "Horde" end
function GetNormalizedRealmName() return "Port" end
function UnitGUID(unit) return guids[unit] end
function UnitPosition(unit)
    assert(unit == "player")
    positions = positions + 1
    return x, y, z, map
end
function GetPlayerFacing() return heading end
function GetCameraZoom() zooms = zooms + 1; return zoom end
function GetCursorPosition() return mouseX, mouseY end
C_CVar = { GetCVar = function(key) if key == "cameraFov" then return "90" end end }
C_NamePlate = {
    GetNamePlates = function() return plates end,
    GetNamePlateForUnit = function(unit) return plates[unit] end,
}
C_Timer = {}
function C_Timer.NewTimer(_, poll)
    assert(not timer)
    timer = { callback = poll, Cancel = function() timer = nil end }
    return timer
end
local function tick()
    local poll = timer.callback
    timer, clock = nil, clock + 1
    poll()
end
local function texture(frame)
    local t = { SetTexture = noop, SetTexCoord = noop, SetVertexColor = noop,
        SetPoint = noop, SetSize = noop, ClearAllPoints = noop, Hide = noop, Show = noop }
    if wantVertices then
        function t:SetVertexOffset(_, u, v)
            assert(math.abs(u) < 5000 and math.abs(v) < 5000)
            frame.writes = frame.writes + 1
        end
    end
    return t
end
function CreateFrame(_, _, parent)
    local f = { RegisterEvent = noop, UnregisterEvent = noop, SetSize = noop, ClearAllPoints = noop,
        EnableMouse = noop, CreateTexture = texture, writes = 0 }
    frames[#frames+1] = f
    function f:SetPoint(_, relative, _, sx, sy)
        assert(parent == UIParent and relative == UIParent)
        self.x, self.y = sx, sy
    end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:SetScript(event, fn)
        self[event] = fn
        if event == "OnEvent" then events = self end
        if event == "OnUpdate" and fn then driver = self end
    end
    return f
end
local function fire(name, ...) events:OnEvent(name, ...) end
local function login()
    frames, board, driver, timer = {}, nil, nil, nil
    addon = loadAddon()
    local create = addon.Plane.Create
    addon.Plane.Create = function()
        local label, why = create()
        board = label
        return label, why
    end
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
end
local function command(s, expected)
    output = nil
    SlashCmdList.DOCKOCLOCK("world " .. s)
    assert(output and output:find(expected,1,true), s .. " -> " .. tostring(output))
end
local function near(actual,expected)
    assert(math.abs(actual-expected)<.001, tostring(actual) .. " differs from " .. expected)
end

DockOClockDB = { sync = false, sound = "off" }
login()
tick()
assert(#frames==1 and zooms==0 and not DockOClockDB.worldSign)
command("", "set [stop]")
command("debug", "cameraFov")
local cvars = C_CVar
C_CVar = { GetCVar = function() return hidden end }
command("debug", "90.00° (assumed)")
function GetCameraFOVDefaults() return 85 end
command("debug", "85.00° (default)")
C_CVar = cvars
command("set", "No nearby")
command("set 998", "no stop")
heading = hidden
command("set ratchet", "facing unavailable")
heading = 0
assert(not DockOClockDB.worldSign)
command("set ratchet", "visible")
local saved = assert(DockOClockDB.worldSign)
assert(saved.x == x and saved.y == y and saved.z == 0 and saved.map == 0 and saved.angle == heading)
assert(#addon.Signs.List() == 0 and not next(guids))
assert(board.frame.shown and board.frame.writes>0 and board.clock.text:find("~", 1, true), board.clock.text)
assert(board.destination.text == " RATCHET ")
local anchored = board.frame.x
command("set nonexistent", "No stop")
command("width 0", "0.5")
command("height 0/0", "Use")
assert(saved == DockOClockDB.worldSign and saved.width == 4.6)
command("aim", "Back up")
x = 490
driver:OnUpdate()
assert(board.frame.x > anchored and saved.x == 500)
-- The cursor points to the mark on level ground, pitch zero, yaw zero.
local focal = math.sqrt(1600^2+900^2)/2
mouseX, mouseY = 800*.75, (450-focal*1.65/20)*.75
command("aim", "Calibrated")
near(saved.pitch,0)
near(saved.yaw,0)
near(board.frame.x,800-focal*2.3/20)
-- An inset game viewport is measured in WorldFrame's own scale.
WorldFrame = {
    GetRect = function() return 75, 30, 600, 337.5 end,
    GetEffectiveScale = function() return 1.5 end,
}
driver:OnUpdate()
near(board.frame.x,750-focal*.75*2.3/20)
mouseX, mouseY = 750*.75, (397.5-focal*.75*1.65/20)*.75
command("aim", "Calibrated")
near(saved.pitch,0)
near(saved.yaw,0)
WorldFrame.GetRect = function() return hidden,0,10,10 end
driver:OnUpdate()
near(board.frame.x,800-focal*2.3/20)
WorldFrame = nil
mouseX = hidden
command("aim", "Cursor")
near(saved.pitch,0)
command("turn 90", "edge-on")
assert(not board.frame.shown)
command("turn -90", "visible")
command("width 6", "visible")
command("height 3", "visible")
command("fov 60", "visible")
command("debug", "manual")
command("debug", "horizontal 60.0°")
mouseX, mouseY = 800*.75, (450-800*math.sqrt(3)*1.65/20)*.75
command("aim", "Calibrated")
near(saved.pitch,0)
command("fov auto", "visible")
command("pitch 12", "visible")
command("pivot 2", "visible")
command("yaw -5", "visible")
assert(saved.fov==nil and saved.pivot==2 and saved.pitch==12 and saved.yaw==-5 and saved.height==3)
local last = board.frame.x
zoom = 18
driver:OnUpdate()
assert(board.frame.x ~= last)
zoom = hidden
driver:OnUpdate()
assert(not board.frame.shown)
command("debug", "camera zoom unavailable")
zoom = 10
driver:OnUpdate()
assert(board.frame.shown)

-- Use one visible landmark for free orbit without tying the sign to it.
command("ref", "stationary NPC")
local guid = "Creature-0-1-2-3-68-DEADBEEF"
guids.target, guids.nameplate1 = guid, guid
local plate = { namePlateUnitToken = "nameplate1", px = 800, py = 450 }
function plate:IsVisible() return true end
function plate:GetEffectiveScale() return 1.5 end
function plate:GetCenter() return self.px/2, self.py/2 end
plates.nameplate1 = plate
x = 498
command("ref 2", "reference set")
guids.target, x = nil, 488
driver:OnUpdate()
assert(board.frame.shown and saved.x==500 and saved.y==-150 and #addon.Signs.List()==0)
near(board.frame.x,800-focal*3/22)
command("debug", "estimated yaw 0.0°")
plate.px = 860
driver:OnUpdate()
assert(board.frame.x>800-focal*3/22)
local original = plate.GetCenter
plate.GetCenter = function() return hidden,450 end
driver:OnUpdate()
assert(not board.frame.shown)
plate.GetCenter = original
guids.nameplate1 = guid .. "2"
driver:OnUpdate()
assert(not board.frame.shown)
command("debug", "reference plate unavailable")
guids.nameplate1 = guid
tick()
assert(board.frame.shown)
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
plates, guids = {}, {}
driver:OnUpdate()
assert(not board.frame.shown)
command("ref off", "visible")

-- No map, quest tracking, targeting or matching departure required. A
-- nearby dockmaster can be measured at any sign, whatever its timetable.
do
    local navigationCalls = 0
    local blocked = setmetatable({}, { __index = function()
        navigationCalls = navigationCalls + 1
        error("unexpected navigation access")
    end })
    C_Map, C_SuperTrack, C_Navigation = blocked, blocked, blocked
    command("pin", "set [stop]")
    assert(not output:find("pin",1,true))
    local function screen(dx, dy, dz, yaw, pitch, scale)
        local a, b = math.rad(yaw), math.rad(pitch)
        local forward = dx*math.cos(a)+dy*math.sin(a)
        local depth = zoom+forward*math.cos(b)-dz*math.sin(b)
        return (800+focal*(dx*math.sin(a)-dy*math.cos(a))/depth)*scale,
            (450+focal*(forward*math.sin(b)+dz*math.cos(b))/depth)*scale
    end
    local speed = 0
    function GetUnitSpeed(unit) return speed end
    local dock = "Creature-0-1-2-3-9559-ABCD"
    local lookup = addon.Routes.AttendantPosition
    addon.Routes.AttendantPosition = function(id)
        if id == 9559 then return {x=518,y=-150,map=0} end
        return lookup(id)
    end
    plates.nameplate1, guids.nameplate1 = plate, dock
    plate.px, plate.py = screen(30,0,.2,0,0,1)
    command("auto", "visible")
    command("debug", "live dock plate 9559")
    near(board.frame.x,800-focal*3/22)
    local level = board.frame.y
    plate.px, plate.py = screen(30,0,.2,0,18,1)
    driver:OnUpdate()
    assert(board.frame.y > level + 100)
    command("debug", "tilt 18.0°")
    local center = board.frame.x
    plate.px, plate.py = screen(30,0,.2,17,18,1)
    driver:OnUpdate()
    assert(board.frame.x > center + 100)
    command("debug", "estimated yaw 17.0°")

    -- Calibrate the actual height of the plate from a cursor observation.
    plate.px, plate.py = screen(30,0,1,17,18,1)
    mouseX, mouseY = screen(12,0,-2,17,18,.75)
    command("aim", "Live dock plate")
    near(saved.pitch,18)
    near(saved.yaw,17)
    plate.px, plate.py = screen(30,0,1,-10,6,1)
    driver:OnUpdate()
    command("debug", "estimated yaw 350.0° · tilt 6.0°")
    assert(not guids.target and heading == 0 and saved.x == 500 and saved.y == -150)

    -- Holding the latest pitch is session-only. A blocked plate, clamped
    -- point or token handoff must never hide or rebind an automatic sign.
    plate.GetCenter = function() return hidden,450 end
    driver:OnUpdate()
    command("debug", "holding last tilt")
    assert(board.frame.shown)
    near(saved.pitch,18)
    plate.GetCenter = original
    plate.px = 1
    tick()
    command("debug", "holding last tilt")
    plate.px, plate.py = screen(30,0,1,10,12,1)
    tick()
    command("debug", "estimated yaw 10.0° · tilt 12.0°")
    guids.nameplate1 = guid
    driver:OnUpdate()
    assert(board.frame.shown)
    command("debug", "holding last tilt")
    command("fixed", "visible")
    command("debug", "character + fixed tilt")
    addon.Routes.AttendantPosition = lookup

    -- On an existing sign far from any mapped dock, two cursor aims
    -- locate the same stationary NPC from two directions.
    local function sight(yaw, pitch)
        plate.px, plate.py = screen(512-x,-157-y,1,yaw,pitch,1)
        mouseX, mouseY = screen(500-x,-150-y,-2,yaw,pitch,.75)
    end
    sight(0,10)
    command("aim", "Fixed tilt")
    y = -144
    sight(5,14)
    command("aim", "Live learned plate")
    sight(-5,6)
    driver:OnUpdate()
    command("debug", "estimated yaw 355.0° · tilt 6.0°")
    speed = 2
    driver:OnUpdate()
    command("debug", "holding last tilt")
    speed = 0
    tick()
    command("debug", "holding last tilt")
    assert(board.frame.shown and saved == DockOClockDB.worldSign)

    -- On a fresh sign backing up after set provides the second viewpoint.
    x, y = 500, -150
    sight(0,10)
    command("set ratchet", "Placed")
    saved = DockOClockDB.worldSign
    x = 488
    sight(0,10)
    command("aim", "Live learned plate")
    sight(8,20)
    driver:OnUpdate()
    command("debug", "estimated yaw 8.0° · tilt 20.0°")
    fire("NAME_PLATE_UNIT_REMOVED","nameplate1")
    plates, guids = {}, {}
    driver:OnUpdate()
    command("debug", "holding last tilt")
    assert(board.frame.shown and not saved.guid and #addon.Signs.List() == 0)
    assert(navigationCalls == 0)
    C_Map, C_SuperTrack, C_Navigation, GetUnitSpeed = nil, nil, nil, nil
end

-- A saved observation supplies a live countdown far from the pier.
local key = saved.stop
local info = addon.Standalone.Stop(key)
local record = { verified=true, epochMs=GetServerTime()*1000.0-info.stop.arrival+65000,seenAt=GetServerTime() }
local get = addon.Ledger.Get
addon.Ledger.Get = function(path) if path==info.path then return record end; return get(path) end
tick()
assert(board.status.text=="ARRIVES IN" and board.clock.text=="01:04")
tick()
assert(board.clock.text=="01:03")
SlashCmdList.DOCKOCLOCK("signs clear")
assert(DockOClockDB.worldSign == saved and board.frame.shown)
command("off","off")
assert(not driver.OnUpdate and not board.frame.shown and not board.running)
local calls = zooms
login()
assert(not driver and not board and zooms==calls)
command("on","visible")
assert(saved.width == 6 and board.frame.shown)
fire("PLAYER_LEAVING_WORLD")
assert(not driver.OnUpdate and not board.frame.shown)
map = 1
fire("PLAYER_ENTERING_WORLD")
assert(not driver.OnUpdate)
map,x = 0,400
tick()
assert(not driver.OnUpdate)
x = 490
tick()
assert(board.frame.shown)
x = hidden
driver:OnUpdate()
assert(not board.frame.shown)
command("set ratchet", "position unavailable")
assert(DockOClockDB.worldSign == saved)
x = 490
command("clear","cleared")
assert(not DockOClockDB.worldSign and not driver.OnUpdate)
-- A placement without a query picks the nearest active stop. Its live
-- result wins over saved data, even with an NPC sign for the same route.
local localStop = "boat-bootybay-ratchet:a"
local active = {
    [localStop] = { destination="Ratchet", state={phase="boarding",seconds=18}, distanceYards=6 },
    ["boat-bootybay-ratchet:b"] = { destination="Booty Bay", state={}, distanceYards=13 },
}
assert(addon.World.Command("set",active,true):find("Placed"))
assert(DockOClockDB.worldSign.stop==localStop and board.clock.text=="00:18" and board.status.text=="BOARD NOW ")
local placed = DockOClockDB.worldSign
login()
assert(board.frame.shown and DockOClockDB.worldSign==placed)
command("set booty bay","Placed")
assert(placed~=DockOClockDB.worldSign and board.destination.text=="BOOTY BAY")
command("clear","cleared")
DockOClockDB.worldSign = { stop=localStop, x=0/0, y=0, z=0, map=0, angle=0, enabled=true }
login()
assert(not DockOClockDB.worldSign and not board)
-- Automatic tracking needs only readable plates and the optional provider.
-- Exercise the actual renderer while orbiting independently of player facing.
do
    x,y,z,map,heading,zoom = 500,-150,0,0,0,14
    local spawns = {
        [101] = {[10]={{52,10}}}, [102] = {[10]={{43,18}}}, [103] = {[10]={{29,23}}},
        [104] = {[10]={{42,15},{41,16}}}, [105] = {[10]={{36,16}}},
        [106] = {[10]={{33,17,1}}}, [107] = {[11]={{32,18}}},
        [108] = {[10]={{31,89}}}, [109] = {[10]={{hidden,12}}},
    }
    local calls, moving = 0, nil
    local lib = {
        Npc = {
            spawns = function(id)
                calls = calls+1
                if id == 110 then error("unreadable record") end
                return spawns[id]
            end,
            waypoints = function(id) if id == 105 then return {[10]={{{36,16},{42,12}}}} end end,
        },
        Support = { Get = function(key)
            assert(key == "ZoneDB")
            return {private = {
                areaIdToUiMapId="return {\n [10] = 1,\n [11] = 2,\n}",
                areaIdToUiMapIdOverride="return {\n [10] = 3,\n}",
            }}
        end },
    }
    function GetLibQuestieDB(contract, name)
        assert(contract == 6 and name == "DockOClock")
        return lib
    end
    function CreateVector2D(u,v) return {x=u,y=v} end
    C_Map = { GetWorldPosFromMapPos = function(ui,p)
        assert(ui == 3 or ui == 2)
        return ui == 3 and 0 or 1, { GetXY = function() return 500+100*p.y, -190+100*p.x end }
    end }
    function GetUnitSpeed(unit) return moving == unit and 3 or 0 end
    local function add(n,id)
        local unit = "nameplate" .. n
        guids[unit] = "Creature-0-1-2-3-" .. id .. "-ABC" .. n
        plates[unit] = setmetatable({namePlateUnitToken=unit,px=800,py=450}, {__index=plate})
    end
    local function orbit(yaw, pitch)
        local a,b = math.rad(yaw),math.rad(pitch)
        for n=1,3 do
            local p = spawns[100+n][10][1]
            local dx,dy,dz = 500+p[2]-x,-190+p[1]-y,.55
            local forward = dx*math.cos(a)+dy*math.sin(a)
            local depth = zoom+forward*math.cos(b)-dz*math.sin(b)
            local frame = plates["nameplate"..n]
            frame.px = 800+focal*(dx*math.sin(a)-dy*math.cos(a))/depth
            frame.py = 450+focal*(forward*math.sin(b)+dz*math.cos(b))/depth
        end
    end
    for n=1,10 do add(n,100+n) end
    assert(calls==0)
    orbit(20,25)
    command("set ratchet","Tracking three")
    local spot = DockOClockDB.worldSign
    command("debug","live QuestieDB trio 101, 102, 103")
    command("debug","estimated yaw 20.0° · tilt 25.0°")
    local reads = calls
    x, zoom = 490, 11
    orbit(5,4)
    driver:OnUpdate()
    command("debug","estimated yaw 5.0° · tilt 4.0°")
    local low = board.frame.y
    orbit(-10,18)
    driver:OnUpdate()
    command("debug","estimated yaw 350.0° · tilt 18.0°")
    assert(board.frame.y > low and reads == calls and calls > 0)
    assert(heading == 0 and spot.x == 500 and spot.y == -150 and spot.pitch == 15)
    assert(not guids.target and not spot.guid and #addon.Signs.List()==0)
    tick()
    assert(calls==reads)
    moving = "nameplate3"
    driver:OnUpdate()
    command("debug","holding last tilt")
    assert(board.frame.shown)
    tick()
    command("debug","QuestieDB 2/3 usable plates")
    moving = nil
    tick()
    command("debug","live QuestieDB trio")
    guids.nameplate3 = guids.nameplate3 .. "B"
    driver:OnUpdate()
    command("debug","plate lost")
    tick()
    command("debug","live QuestieDB trio")
    add(11,103)
    tick()
    command("debug","QuestieDB 2/3 usable plates")
    plates.nameplate11, guids.nameplate11 = nil,nil
    plates.nameplate2.px = 1
    tick()
    command("debug","QuestieDB 2/3 usable plates")
    orbit(12,14)
    tick()
    command("debug","live QuestieDB trio")
    command("fixed","visible")
    command("debug","character + fixed tilt")
    reads = calls
    tick()
    assert(calls==reads and not output:find("QuestieDB"))
    command("auto","Tracking three")
    command("debug","estimated yaw 12.0° · tilt 14.0°")
    -- Losing a member falls back to a mapped attendant immediately.
    -- Reacquire a trio even while that single plate is still usable.
    local lookup = addon.Routes.AttendantPosition
    addon.Routes.AttendantPosition = function(id)
        if id == 102 then return {map=0,x=518,y=-147} end
        return lookup(id)
    end
    tick()
    moving = "nameplate3"
    driver:OnUpdate()
    command("debug","live dock plate 102")
    moving = nil
    tick()
    command("debug","live QuestieDB trio")
    addon.Routes.AttendantPosition = lookup
    guids.target = guids.nameplate2
    command("ref","reference set")
    command("debug","live plate reference")
    command("ref off","visible")
    command("debug","live QuestieDB trio")
    command("off","off")
    reads = calls
    tick()
    assert(not driver.OnUpdate and calls==reads)
    command("on","Tracking three")
    assert(spot == DockOClockDB.worldSign)
    GetLibQuestieDB = function() error("provider failed") end
    tick()
    command("debug","QuestieDB unavailable")
    assert(board.frame.shown)
    command("clear","cleared")
    plates, guids = {}, {}
    C_Map, CreateVector2D, GetUnitSpeed, GetLibQuestieDB = nil, nil, nil, nil
end
-- With no vertex support, don't allocate another frame on every poll.
wantVertices = false
login()
command("set ratchet","SetVertexOffset unavailable")
local count = #frames
tick()
assert(not driver and not board and #frames==count)
command("clear","cleared")
