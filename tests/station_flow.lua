-- Exercise the minimap and slash commands through Main's real event handler.
-- The station renderer and minimap geometry have their own tests.
local _, loadAddon = ...
local frame, timer, clock = nil, nil, 0
function CreateFrame()
    frame = { events = {} }
    function frame:RegisterEvent(name) self.events[name] = true end
    function frame:UnregisterEvent(name) self.events[name] = nil end
    function frame:SetScript(name, fn) self[name] = fn end
    return frame
end
function GetTime() return clock end
function GetServerTime() return 1797350400 + clock end
function GetRealmName() return "Harbor" end
function print() end
SlashCmdList = {}
C_Timer = {}
function C_Timer.NewTimer(delay, fn)
    timer = { delay = delay, run = fn }
    function timer:Cancel() if self == timer then timer = nil end end
    return timer
end
local function fire(event)
    assert(frame.events[event], event)
    frame:OnEvent(event)
end
local function poll()
    local nextPoll = assert(timer)
    timer, clock = nil, clock + nextPoll.delay
    nextPoll.run()
end

local function session(withButton)
    local ns = loadAddon()
    local visible, toggles, updates, click = false, 0, 0, nil
    local suspended = false
    function ns.Station.Toggle()
        visible, toggles = not visible, toggles + 1
    end
    function ns.Station.Refresh()
        if visible then updates = updates + 1 end
    end
    function ns.Station.Suspend() suspended, visible = visible, false end
    function ns.Station.Resume() visible, suspended = suspended, false end
    if withButton then
        function ns.Minimap.Init(settings, toggle)
            assert(settings == DockOClockDB and type(toggle) == "function")
            click = toggle
            return true
        end
    end
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
    poll()
    assert(not visible and toggles == 0, "station opened by itself")
    local command = SlashCmdList.DOCKOCLOCK
    if withButton then
        assert(click, "minimap toggle missing")()
        assert(visible)
        command("board")
        assert(not visible, "minimap and command must control the same board")
        command("tick 5")
    end
    assert(DockOClockDB.tick and DockOClockDB.tickEvery == 5, "lost tick interval on reload")
    command("board")
    assert(visible, "board command must work without a minimap")
    local before = updates
    poll()
    assert(visible and updates == before + 1, "open station must refresh on each poll")
    fire("PLAYER_LEAVING_WORLD")
    assert(not timer and not visible and suspended, "map load must pause the station")
    clock = clock + 12
    fire("PLAYER_ENTERING_WORLD")
    assert(timer and visible and updates == before + 2, "station must refresh on arrival")
    command("board")
    assert(not visible)
    fire("PLAYER_LEAVING_WORLD")
    fire("PLAYER_ENTERING_WORLD")
    assert(not visible and not suspended and updates == before + 2, "closed station reopened")
    fire("PLAYER_LEAVING_WORLD")
    return command
end

DockOClockDB = { sync = false, fallback = true }
session(true)
local command = session(false)
command("tick off")
assert(not DockOClockDB.tick and DockOClockDB.tickEvery == 5)
command("tick on")
assert(DockOClockDB.tick and DockOClockDB.tickEvery == 5)
command("tick 1")
assert(DockOClockDB.tick and DockOClockDB.tickEvery == 1)
