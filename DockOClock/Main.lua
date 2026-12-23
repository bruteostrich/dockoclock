local _, ns = ...
local events = CreateFrame("Frame")
local settings, timer
local configureSync, waitingForName
local voyager, inWorld = false, false
local nearby, screenArea, active, remote = {}, {}, {}, {}
local empty, previousPlates = {}, {}
local screenStops, overheadStops = empty, empty

local function message(text)
    print("|cffffd36aDock O’Clock|r  " .. text)
end

-- Signs away from a dock read saved timing. Dock rows win for a shared stop.
local function view(dockmasters, captains)
    local all = captains and ns.Plates.CaptainRows()
    if not dockmasters then return all or empty end
    if not all and not next(remote) then return active end
    all = all or {}
    for key, row in pairs(remote) do all[key] = row end
    for key, row in pairs(active) do all[key] = row end
    return all
end

-- Filter only what is shown. Changing this preference never discards a
-- timing, resets the exit radius, or changes the station board's filters.
local function showRoute(key, row, mine)
    local info = ns.Standalone.Stop(key)
    local faction = row.faction or (info and ns.Paths[info.path].faction)
    return ns.Options.ShowRoute(settings, faction, mine)
end

local function visible(stops, mine)
    if settings.showFriendly and settings.showNeutral and settings.showHostile then return stops end
    local shown = {}
    for key, row in pairs(stops) do
        if showRoute(key, row, mine) then shown[key] = row end
    end
    return shown
end

-- Camera turns and nameplate churn never need to rebuild the screen row.
local function renderPlates()
    previousPlates = ns.Plates.Render(overheadStops, settings.offset, settings.billboardScale,
        settings.billboardScreen, screenStops)
end

local function render()
    local mine = ns.Routes.PlayerFaction()
    screenStops = settings.showDockBoard and visible(screenArea, mine) or empty
    -- A taxi has its own switch. Keep sampling nearby piers underneath so
    -- their screen boards can return immediately after the flight.
    if inWorld and ns.Flights then
        local flight = ns.Flights.Board()
        if flight then screenStops = { flight = flight } end
    end
    overheadStops = visible(view(settings.showDockmasters, settings.showCaptains), mine)
    ns.Display.RenderDock(screenStops, settings, previousPlates)
    renderPlates()
end

local function visibilityChanged(key)
    if not inWorld then return end
    if ns.MapBoards and (key == "showMapBoards" or key == "showFriendly"
        or key == "showNeutral" or key == "showHostile") then
        ns.MapBoards.Refresh(settings, GetServerTime())
        if key == "showMapBoards" then return end
    end
    if settings.showDockmasters or settings.showCaptains then ns.Plates.Reconcile() end
    render()
end

local function resize(key)
    if key == "mapScale" then
        if inWorld and ns.MapBoards then ns.MapBoards.Refresh(settings) end
        return
    end
    ns.Station.SetScale(settings.stationScale)
    if inWorld then render() end
end

local function cancelPoll()
    if timer then timer:Cancel() end
    timer = nil
end

local function poll()
    timer = nil
    if not inWorld then return end
    -- UnitFullName can be restricted during login. Retry only while sharing
    -- is enabled and the name is missing, using the existing dock poll.
    if waitingForName and ns.Sync.PlayerReady() then
        configureSync()
        if not voyager then ns.Sync.Request() end
    end
    local read = voyager and ns.Voyager.Read or ns.Standalone.Read
    local now = GetTime()
    if ns.Flights then ns.Flights.Poll(now) end
    ns.Nauticus.Poll(GetServerTime())
    nearby = read(nearby, now)
    local server = GetServerTime()
    ns.Standalone.AddTramBoards(nearby, now, server)
    -- Screen and attendant ranges can overlap in either direction.
    -- Keep one timing sample and track each range across polls.
    screenArea, active = {}, {}
    for key, row in pairs(nearby) do
        if not row.dockOnly then screenArea[key] = row end
        if not row.screenOnly then active[key] = row end
    end
    remote = ns.Signs.Remote(active, remote, now, server)
    ns.World.Poll(active, now, server)
    if (settings.showDockmasters or settings.showCaptains) and (next(active) or next(remote)) then
        ns.Plates.Reconcile()
    end
    render()
    ns.Station.Refresh()
    -- A rounded zero is cleared immediately and rechecked at the next
    -- one-second sample, without extra calls for other piers at this dock.
    cancelPoll()
    timer = C_Timer.NewTimer(1, poll)
    if ns.MapBoards then ns.MapBoards.Refresh(settings, server) end
end

-- Coalesce calibration bursts and zone events, letting the provider finish
-- updating its data before we read it. Plate churn never requests new times.
local function changed()
    if not inWorld then return end
    cancelPoll()
    timer = C_Timer.NewTimer(0, poll)
end

local function sharingStatus()
    if voyager then return "sharing managed by Voyager" end
    if not settings.sync then return "sharing off" end
    if not ns.Sync.Enabled() then return "sharing unavailable" end
    return ns.Sync.CanSendYell() and "sharing on · YELL enabled" or "sharing on · YELL unavailable"
end

local function sharingReport()
    local estimates = ns.Nauticus.Status()
    estimates = estimates .. " · " .. ns.ServerClock.Status()
    if voyager then return sharingStatus() .. " · " .. estimates end
    local own, shared = 0, 0
    for id in pairs(ns.Paths) do
        local record = ns.Ledger.Get(id)
        if record and record.source == "local" then own = own + 1
        elseif record then shared = shared + 1 end
    end
    local sent, received = ns.Sync.Stats()
    return string.format("%s · routes %d local, %d shared · messages %d sent, %d received · %s",
        sharingStatus(), own, shared, sent, received, estimates)
end

local function calibrationReport(write)
    local lines = {}
    for id, path in pairs(ns.Paths) do
        local record = ns.Ledger.Get(id)
        local model = record and record.calibration
        if model then
            local names = {}
            for i, stop in ipairs(path.stops) do names[i] = stop.name end
            local period = model.period or path.period
            local status = model.period and string.format("learned %+.1f ms/loop", period - path.period)
                or (model.resetAt and "relearning after a timing change" or "reference")
            lines[#lines + 1] = string.format("%s · %d sample%s · %.3f s · %s",
                table.concat(names, " / "), #model.samples, #model.samples == 1 and "" or "s", period / 1000, status)
        end
    end
    if #lines == 0 then return write("No calibration samples yet. Stand still on deck as your transport leaves.") end
    table.sort(lines)
    write("Calibration needs 3 consistent observations of the same dock event across at least 12 circuits.")
    for _, line in ipairs(lines) do write(line) end
end

configureSync = function()
    local share = not voyager and settings.sync
    waitingForName = settings.sync and C_ChatInfo and not ns.Sync.PlayerReady()
    ns.Sync.Enabled(share)
    local vyf = share and not waitingForName and ns.Sync.Start()
    local nauticus = ns.Nauticus.Enable(settings.sync)
    if vyf or nauticus then
        events:RegisterEvent("CHAT_MSG_ADDON")
    else
        events:UnregisterEvent("CHAT_MSG_ADDON")
    end
    if vyf then pcall(events.RegisterEvent, events, "BN_CHAT_MSG_ADDON")
    else pcall(events.UnregisterEvent, events, "BN_CHAT_MSG_ADDON") end
    if settings.sync then events:RegisterEvent("CHAT_MSG_CHANNEL")
    else events:UnregisterEvent("CHAT_MSG_CHANNEL") end
end

local function login()
    events:UnregisterEvent("PLAYER_LOGIN")
    if type(DockOClockDB) ~= "table" then DockOClockDB = {} end
    settings = DockOClockDB
    if type(settings.offset) ~= "number" or not (settings.offset >= 0 and settings.offset <= 100) then
        settings.offset = 18
    end
    settings.fallback = nil -- Each display has its own visibility preference.
    local removed = ns.Signs.Init(settings)
    ns.World.Init(settings)
    if removed > 0 then
        message(string.format("Removed %d old sign%s missing an individual NPC ID. To restore a sign, target the NPC and use /doclock sign <stop>.",
            removed, removed == 1 and "" or "s"))
    end
    ns.Station.Init(settings)
    ns.Options.Init(settings, resize, visibilityChanged)
    if ns.Flights then
        ns.Flights.Init(settings)
        events:RegisterEvent("TAXIMAP_OPENED")
        events:RegisterEvent("TAXIMAP_CLOSED")
        pcall(events.RegisterEvent, events, "TAXI_NODE_STATUS_CHANGED")
    end
    if settings.showFlights and (not ns.Flights or not ns.FlightTimes) then
        message("Flight board files didn't load. Restart WoW to pick up the new addon files.")
    end
    if not ns.MapBoards then
        message("Map boards didn't load. Restart WoW to pick up the new addon file.")
    end
    resize()
    ns.Minimap.Init(settings, ns.Station.Toggle)
    settings.sync = settings.sync ~= false
    if ns.SharingStats then ns.SharingStats.Start(settings) end
    local realm = ns.Ledger.Start()
    ns.Standalone.StartTram(realm, settings)
    ns.Nauticus.Start(realm)
    -- Only one addon on this client should answer VYF1 requests.
    voyager = ns.Voyager.Connect(changed)
    configureSync()
    if not voyager then
        for _, event in ipairs({ "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE" }) do
            events:RegisterEvent(event)
        end
        -- Like Voyager, ask guild, group and Battle.net friends for missing
        -- routes shortly after login instead of waiting for a pier.
        if C_Timer and C_Timer.After then C_Timer.After(12, function() ns.Sync.Request() end) end
    end
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
        "ZONE_CHANGED_NEW_AREA", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    }) do
        events:RegisterEvent(event)
    end
    pcall(events.RegisterEvent, events, "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED")
end

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, unit, ...)
    if event == "PLAYER_LOGIN" then
        login()
    elseif event == "TAXIMAP_OPENED" then
        ns.Flights.MapOpened()
    elseif event == "TAXIMAP_CLOSED" then
        ns.Flights.MapClosed()
    elseif event == "TAXI_NODE_STATUS_CHANGED" then
        ns.Flights.MapChanged()
    elseif event == "PLAYER_ENTERING_WORLD" then
        cancelPoll()
        ns.Observer.Reset()
        ns.Standalone.StopTram()
        nearby, screenArea, active, remote, inWorld = {}, {}, {}, {}, true
        -- A reload or map transfer may place us at sea with no dock rows.
        if settings.showCaptains then ns.Plates.Reconcile() end
        ns.Station.Resume()
        poll()
    elseif event == "PLAYER_LEAVING_WORLD" then
        cancelPoll()
        if ns.Flights then ns.Flights.Suspend() end
        ns.Observer.Reset()
        ns.Standalone.StopTram()
        nearby, screenArea, active, remote, inWorld = {}, {}, {}, {}, false
        ns.Station.Suspend()
        if ns.MapBoards then ns.MapBoards.Hide() end
        ns.World.Suspend()
        ns.Plates.Reset()
        render()
    elseif event == "CHAT_MSG_ADDON" then
        -- The next regular sample picks up the record without a burst of
        -- position queries or a change to the ride observer's cadence.
        ns.Nauticus.Receive(unit, ...)
        if not voyager then ns.Sync.Receive(unit, ...) end
    elseif event == "CHAT_MSG_CHANNEL" then
        ns.Nauticus.Channel(unit, ...)
    elseif event == "CHAT_MSG_MONSTER_SAY" or event == "CHAT_MSG_MONSTER_YELL" or event == "CHAT_MSG_MONSTER_EMOTE" then
        if inWorld and not voyager then pcall(ns.Standalone.Announcement, unit, ...) end
    elseif event == "BN_CHAT_MSG_ADDON" then
        local text, _, senderID = ...
        ns.Sync.ReceiveFriend(unit, text, senderID)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        local captain = ns.Plates.Added(unit)
        if captain and settings.showCaptains then render()
        elseif settings.showDockmasters or settings.showCaptains then renderPlates() end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        ns.Plates.Removed(unit)
        if settings.showDockmasters or settings.showCaptains then renderPlates() end
    elseif event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        if settings.showDockmasters or settings.showCaptains then renderPlates() end
    else
        changed()
    end
end)

local function mapID()
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and not (issecretvalue and issecretvalue(id)) and type(id) == "number" then return id end
    end
    return "unknown"
end

local function debugTarget(write)
    local id = ns.Plates.CreatureID("target")
    local service, side = ns.Routes.Attendant(id)
    local boards = ns.Plates.BoardKeys("target", id)
    local key = ns.Routes.ByCreature[id]
    local sign = boards and not key and boards[1]
    if sign then
        key = ns.Signs.StopOf(sign) or sign
        service, side = key:match("^(.+):([ab])$")
    end
    for _, i in ipairs(ns.Signs.ForUnit(id, ns.Plates.CreatureGUID("target", id))) do
        write("Sign " .. i .. " · " .. ns.Signs.Describe(ns.Signs.List()[i]))
    end
    local path, captainKey = ns.Signs.Captain(id)
    local all = view(true, true)
    if path then
        key = captainKey
        if not all[key] then
            -- Keep this diagnostic read independent of plate visibility.
            local snapshot = {}
            for k, row in pairs(all) do snapshot[k] = row end
            snapshot[key] = ns.Standalone.CaptainRow(path, GetTime(), GetServerTime())
            all = snapshot
        end
        service, side = all[key].id or path, all[key].side
    end
    local stop = all[key]
    if stop and stop.tramInside then side = stop.tramSide end
    local age = stop and stop.state.age
    local source = voyager and ("Voyager " .. ns.Voyager.Status()) or "standalone"
    if stop and stop.record then
        source = source .. " " .. stop.record.source
        if ns.Ledger.IsEstimate(stop.record, GetServerTime()) then source = source .. " (unconfirmed)" end
        if stop.record.uncertainty then source = source .. " ±" .. stop.record.uncertainty .. "s" end
    end
    local sound = ""
    if stop then
        local band, yards = ns.Audio.Level(sign or key, "target")
        sound = " · audio " .. (band or "default")
        if yards then sound = sound .. string.format(" (~%.0f yd)", yards) end
    end
    local display
    if path and not settings.showCaptains then display = "captain boards off"
    elseif not path and not settings.showDockmasters then display = "dockmaster boards off"
    else display = ns.Plates.Describe(id, all) end
    if stop then
        local shown, relation = showRoute(key, stop, ns.Routes.PlayerFaction())
        if not shown then
            display = relation .. " routes hidden · /doclock " .. relation .. " on"
        elseif screenStops[key] then
            display = display .. " · on screen"
        end
    end
    write(string.format("NPC %s · map %s · service %s · side %s · age %s · %s · %s · %s%s",
        id or "unavailable", mapID(), service or "unmapped", side or "-",
        age and (age .. "s") or "unknown", source, sharingStatus(), display, sound))
    if stop and stop.captain then
        write("Captain · " .. stop.destination .. " · " .. stop.state.text)
    elseif stop and stop.tramInside then
        write("Facing down the tunnel · " .. side .. " track · " .. stop.state.text)
    elseif boards and #boards > 1 then
        for i = #boards, 1, -1 do
            local row = all[ns.Signs.StopOf(boards[i]) or boards[i]]
            if row then
                local ageText = row.state.age and (" · age " .. row.state.age .. "s") or ""
                write(row.destination .. " · " .. row.state.text .. ageText)
            end
        end
    end
end

local function signsChanged()
    -- Rendering releases removed keys. Keep other visits so changing one
    -- sign doesn't replay the opening on every nearby board.
    if inWorld then
        remote = ns.Signs.Remote(active, remote, GetTime(), GetServerTime())
        ns.Plates.Reconcile()
        render()
    end
    ns.Options.Refresh()
end
ns.SignsChanged = signsChanged

local function listSigns(write)
    local list = ns.Signs.List()
    if #list == 0 then
        write("No signs yet. Target any NPC and type /doclock sign <stop>.")
        return
    end
    for i, sign in ipairs(list) do
        write(i .. ". " .. ns.Signs.Describe(sign) .. (sign.zone and (" · " .. sign.zone) or ""))
    end
    if write == message then
        message("/doclock unsign 2 removes sign 2. /doclock signs clear removes all. Also in /doclock settings.")
    end
end

-- Reports use the same readers as the chat commands. None of these
-- actions request timings, change settings or reset the player's data.
local reports = {
    { "Target", debugTarget },
    { "Calibration", calibrationReport },
    { "Sharing", function(write)
        write(sharingReport())
        if ns.SharingStats then ns.SharingStats.Report(write, sharingStatus()) end
    end },
    { "Tram", function(write) write(ns.Standalone.TramStatus(false)) end },
    { "Signs", listSigns },
    { "Position", function(write)
        local x, y, map = ns.Routes.PlayerPosition()
        write("Zone map " .. mapID())
        write(x and string.format("Player position %.2f, %.2f · world map %d", x, y, map)
            or "Player position unavailable")
    end },
}

-- "all" opts in to the whole creature ID. Accept the old "only" suffix
-- as an alias for the new single-spawn default.
local function placeSign(cmd, arg)
    local target = ns.Signs.Target("target")
    if cmd == "captain" then return ns.Signs.PlaceCaptain(target, arg) end
    if cmd == "bind" then
        local key = ns.Routes.Auberdine[arg]
        if not key then return "Use /doclock bind north, west or south, or /doclock sign <stop> for any stop." end
        return ns.Signs.Place(key, false, target, arg)
    end
    if not target.id then return "Target an NPC first, then type /doclock sign <stop>." end
    local rest, suffix = arg:match("^(.-)%s+(%S+)$")
    suffix = suffix or arg
    local query = arg
    if suffix == "all" or suffix == "only" then query = rest or "" end
    local key, problem = ns.Signs.FindStop(query, active)
    if not key then return problem end
    return ns.Signs.Place(key, suffix == "all", target)
end

local function removeSign(cmd, arg)
    if cmd == "unbind" then
        if not ns.Routes.Auberdine[arg] then return "Use /doclock unbind north, west or south." end
        if not ns.Signs.Unbind(arg) then
            return "No guard is chosen for the " .. arg .. " pier."
        end
        return "Removed the " .. arg .. " pier sign."
    end
    if arg ~= "" then
        local n = tonumber(arg)
        if not n then return "Use /doclock unsign [number] or /doclock signs." end
        local sign = ns.Signs.Remove(n)
        if not sign then return "There is no sign " .. arg .. ". See /doclock signs." end
        return "Removed " .. ns.Signs.Describe(sign) .. "."
    end
    local target = ns.Signs.Target("target")
    local found = target.id and ns.Signs.ForUnit(target.id, target.guid) or {}
    local removed = #found
    for i = removed, 1, -1 do ns.Signs.Remove(found[i]) end
    if removed == 0 then return "The target has no sign to remove. See /doclock signs for the full list." end
    return "Removed " .. removed .. (removed == 1 and " sign" or " signs") .. " from the target."
end

SLASH_DOCKOCLOCK1 = "/doclock"
SLASH_DOCKOCLOCK2 = "/docklock"
SlashCmdList.DOCKOCLOCK = function(input)
    local cmd, arg = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    local number = tonumber(arg)
    if cmd == "test" then
        message(ns.Display.Test())
    elseif cmd == "replay" or cmd == "demo" then
        local dock = ns.Display.ReplayDock(cmd == "demo")
        if ns.Plates.Replay(cmd == "demo") or dock then
            render()
            if cmd == "demo" then
                message("DEMO ONLY · Sample times for 13 seconds. Use /doclock replay to return to live times.")
            end
        else
            message("No visible board. Check /doclock settings or move closer to a transport.")
        end
    elseif cmd == "board" then
        ns.Station.Toggle()
    elseif cmd == "world" then
        message(ns.World.Command(arg, active, inWorld))
    elseif cmd == "sign" or cmd == "bind" or cmd == "captain" or cmd == "unsign" or cmd == "unbind" then
        local before = ns.Signs.Version()
        local action = (cmd == "unsign" or cmd == "unbind") and removeSign or placeSign
        message(action(cmd, arg))
        if ns.Signs.Version() ~= before then signsChanged() end
    elseif cmd == "signs" then
        if arg == "clear" then
            ns.Signs.Clear()
            signsChanged()
            message("All signs removed.")
        else
            listSigns(message)
        end
    elseif cmd == "stops" then
        local parts = {}
        for i, stop in ipairs(ns.Signs.Stops()) do parts[#parts + 1] = i .. ". " .. stop.text end
        message("Stops for /doclock sign and /doclock captain · " .. table.concat(parts, " · "))
    elseif cmd == "settings" then
        if not ns.Options.Open() then
            message("Open Settings > AddOns > Dock O’Clock or use /doclock sound on/off, tick on/off/1/5, volume 0–100, screen/dockmasters/captains/map/flights/flightsound on/off, friendly/neutral/hostile on/off, station/billboard/screen/map 50–150.")
        end
    elseif cmd == "anchor" then
        local changed = ns.Options.Change(cmd, arg)
        local status = string.format("Screen position X %d · Y %d down from top", settings.screenX, settings.screenY)
        if not changed then status = status .. " · /doclock anchor X Y or /doclock anchor reset" end
        message(status)
    elseif ((cmd == "screen" or cmd == "map") and not number) or cmd == "dockmasters" or cmd == "captains"
        or cmd == "flights" or cmd == "flightsound" or cmd == "friendly" or cmd == "neutral"
        or cmd == "hostile" or cmd == "factions" or cmd == "fallback" then
        local key = cmd == "fallback" and "screen" or cmd
        local changed = (arg == "on" or arg == "off") and ns.Options.Change(key, arg)
        local status = "Screen board " .. (settings.showDockBoard and "on" or "off")
            .. " · dockmaster boards " .. (settings.showDockmasters and "on" or "off")
            .. " · captain boards " .. (settings.showCaptains and "on" or "off")
            .. " · map boards " .. (settings.showMapBoards and "on" or "off")
            .. " · flight boards " .. (settings.showFlights and "on" or "off")
            .. " · flight sound " .. (settings.flightSound and "on" or "off")
            .. " · friendly " .. (settings.showFriendly and "on" or "off")
            .. " · neutral " .. (settings.showNeutral and "on" or "off")
            .. " · hostile " .. (settings.showHostile and "on" or "off")
        if not changed then status = status .. " · /doclock " .. key .. " on/off" end
        message(status)
    elseif cmd == "station" or cmd == "billboard" or cmd == "screen" or cmd == "map" then
        local changed = ns.Options.Change(cmd, arg)
        local status = string.format("Station board %d%% · dockmaster boards %d%% · screen boards %d%% · map boards %d%%",
            settings.stationScale, settings.billboardScale, settings.screenScale, settings.mapScale)
        if cmd == "billboard" then
            status = status .. (settings.billboardScreen and " · dockmaster boards use fixed screen size" or
                string.format(" · dockmaster boards %.2f yd wide", ns.WorldCamera.BOARD_YARDS*settings.billboardScale/100))
            if not changed then status = status .. " · /doclock billboard 50–150, world or screen" end
        elseif not changed then
            status = status .. " · /doclock " .. cmd .. " 50–150"
        end
        message(status)
    elseif cmd == "sound" or cmd == "tick" or cmd == "volume" then
        local changed = ns.Options.Change(cmd, arg)
        local status = string.format("Sound %s · tick %s · volume %d%%",
            settings.sound == "off" and "off" or "on",
            settings.tick and (settings.tickEvery == 5 and "on 5 and 0" or "on") or "off", settings.volume)
        if not changed then
            status = status .. " · /doclock sound on/off/all/board, tick on/off/1/5, volume 0–100"
        end
        message(status)
    elseif cmd == "debug" then
        if arg == "chat" or not ns.Debug then
            debugTarget(message)
        else
            ns.Debug.Open(reports)
        end
    elseif cmd == "calibration" then
        calibrationReport(message)
    elseif cmd == "tram" then
        message(ns.Standalone.TramStatus(arg == "reset"))
        if arg == "reset" then changed() end
    elseif cmd == "sync" then
        if arg == "stats" or arg == "reset" then
            if not ns.SharingStats then return message("Restart WoW to load the sharing diagnostics.") end
            if arg == "stats" then return ns.SharingStats.Report(message, sharingStatus()) end
            ns.SharingStats.Start(settings, true)
            return message("Cleared saved sharing totals. Timings and sharing settings are unchanged.")
        end
        if arg == "on" or arg == "off" then
            settings.sync = arg == "on"
            configureSync()
        end
        message(sharingReport() .. " · /doclock sync stats for saved totals")
    elseif cmd == "offset" and number and number >= 0 and number <= 100 then
        settings.offset = math.floor(number)
        render()
        message("Nameplate offset " .. settings.offset)
    else
        message("/doclock board, screen on/off, anchor X Y or reset, dockmasters on/off, captains on/off, captain [stop], map on/off, friendly/neutral/hostile on/off, factions on/off, flights/flightsound on/off, sign [stop] [all], unsign [number], signs [clear], stops, tram [reset], world, bind/unbind north/west/south, settings, station/billboard/screen/map 50–150, sound on/off/all/board, tick on/off/1/5, volume 0–100, demo, replay, test, debug, calibration, offset 0–100, sync on/off/stats/reset")
    end
end
