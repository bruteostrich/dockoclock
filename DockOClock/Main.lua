local _, ns = ...
local events = CreateFrame("Frame")
local settings, timer
local voyager, inWorld = false, false
local active, remote = {}, {}

local function message(text)
    print("|cffffd36aDock O’Clock|r  " .. text)
end

-- Signs away from a dock read saved timing. Dock rows win for a shared stop.
local function view()
    if not next(remote) then return active end
    local all = {}
    for key, row in pairs(remote) do all[key] = row end
    for key, row in pairs(active) do all[key] = row end
    return all
end

local function render()
    ns.Plates.Render(view(), settings.offset, settings.billboardScale)
end

local function resize()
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
    local read = voyager and ns.Voyager.Read or ns.Standalone.Read
    local now = GetTime()
    active = read(active, now)
    remote = ns.Signs.Remote(active, remote, now, GetServerTime())
    if next(active) or next(remote) then ns.Plates.Reconcile() end
    render()
    ns.Station.Refresh()
    -- A rounded zero is cleared immediately and rechecked at the next
    -- one-second sample, without extra calls for other piers at this dock.
    cancelPoll()
    timer = C_Timer.NewTimer(1, poll)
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
    return ns.Sync.Enabled() and "sharing on" or "sharing unavailable"
end

local function sharingReport()
    if voyager then return sharingStatus() end
    local own, shared = 0, 0
    for id in pairs(ns.Paths) do
        local record = ns.Ledger.Get(id)
        if record and record.source == "local" then own = own + 1
        elseif record then shared = shared + 1 end
    end
    local sent, received = ns.Sync.Stats()
    return string.format("%s · routes %d local, %d shared · messages %d sent, %d received",
        sharingStatus(), own, shared, sent, received)
end

local function configureSync()
    if voyager then return end
    ns.Sync.Enabled(settings.sync)
    if settings.sync and ns.Sync.Start() then
        events:RegisterEvent("CHAT_MSG_ADDON")
        pcall(events.RegisterEvent, events, "BN_CHAT_MSG_ADDON")
    else
        events:UnregisterEvent("CHAT_MSG_ADDON")
        pcall(events.UnregisterEvent, events, "BN_CHAT_MSG_ADDON")
    end
end

local function login()
    events:UnregisterEvent("PLAYER_LOGIN")
    if type(DockOClockDB) ~= "table" then DockOClockDB = {} end
    settings = DockOClockDB
    if type(settings.offset) ~= "number" or not (settings.offset >= 0 and settings.offset <= 100) then
        settings.offset = 18
    end
    settings.fallback = nil -- Retire the old per-character departures panel.
    ns.Signs.Init(settings)
    ns.Station.Init(settings)
    ns.Options.Init(settings, resize)
    resize()
    ns.Minimap.Init(settings, ns.Station.Toggle)
    settings.sync = settings.sync ~= false
    ns.Ledger.Start()
    -- Only one addon on this client should answer VYF1 requests.
    voyager = ns.Voyager.Connect(changed)
    if not voyager then
        configureSync()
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
    elseif event == "PLAYER_ENTERING_WORLD" then
        cancelPoll()
        ns.Observer.Reset()
        active, remote, inWorld = {}, {}, true
        ns.Station.Resume()
        poll()
    elseif event == "PLAYER_LEAVING_WORLD" then
        cancelPoll()
        ns.Observer.Reset()
        active, remote, inWorld = {}, {}, false
        ns.Station.Suspend()
        ns.Plates.Reset()
        render()
    elseif event == "CHAT_MSG_ADDON" then
        -- The next regular sample picks up the record without a burst of
        -- position queries or a change to the ride observer's cadence.
        ns.Sync.Receive(unit, ...)
    elseif event == "CHAT_MSG_MONSTER_SAY" or event == "CHAT_MSG_MONSTER_YELL" or event == "CHAT_MSG_MONSTER_EMOTE" then
        if inWorld and not voyager then pcall(ns.Standalone.Announcement, unit, ...) end
    elseif event == "BN_CHAT_MSG_ADDON" then
        local text, _, senderID = ...
        ns.Sync.ReceiveFriend(unit, text, senderID)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        ns.Plates.Added(unit)
        render()
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        ns.Plates.Removed(unit)
        render()
    elseif event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        render()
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

local function debugTarget()
    local id = ns.Plates.CreatureID("target")
    local service, side = ns.Routes.Attendant(id)
    local boards = ns.Plates.BoardKeys("target", id)
    local key = ns.Routes.ByCreature[id]
    local sign = boards and not key and boards[1]
    if sign then
        key = ns.Signs.StopOf(sign)
        service, side = key:match("^(.+):([ab])$")
    end
    for _, i in ipairs(ns.Signs.ForUnit(id, ns.Plates.CreatureGUID("target"))) do
        message("Sign " .. i .. " · " .. ns.Signs.Describe(ns.Signs.List()[i]))
    end
    local all = view()
    local stop = all[key]
    local age = stop and stop.state.age
    local source = voyager and ("Voyager " .. ns.Voyager.Status()) or "standalone"
    if stop and stop.record then
        source = source .. " " .. stop.record.source .. (stop.record.verified and "" or " (unconfirmed)")
    end
    local sound = ""
    if stop then
        local band, yards = ns.Audio.Level(sign or key, "target")
        sound = " · audio " .. (band or "default")
        if yards then sound = sound .. string.format(" (~%.0f yd)", yards) end
    end
    message(string.format("NPC %s · map %s · service %s · side %s · age %s · %s · %s · %s%s",
        id or "unavailable", mapID(), service or "unmapped", side or "-",
        age and (age .. "s") or "unknown", source, sharingStatus(), ns.Plates.Describe(id, active), sound))
    if boards and #boards > 1 then
        for i = #boards, 1, -1 do
            local row = all[ns.Signs.StopOf(boards[i]) or boards[i]]
            if row then
                local ageText = row.state.age and (" · age " .. row.state.age .. "s") or ""
                message(row.destination .. " · " .. row.state.text .. ageText)
            end
        end
    end
end

local function signsChanged()
    ns.Plates.Forget()
    if inWorld then
        remote = ns.Signs.Remote(active, remote, GetTime(), GetServerTime())
        ns.Plates.Reconcile()
        render()
    end
    ns.Options.Refresh()
end
ns.SignsChanged = signsChanged

local function listSigns()
    local list = ns.Signs.List()
    if #list == 0 then
        message("No signs yet. Target any NPC and type /doclock sign <stop>.")
        return
    end
    for i, sign in ipairs(list) do
        message(i .. ". " .. ns.Signs.Describe(sign) .. (sign.zone and (" · " .. sign.zone) or ""))
    end
    message("/doclock unsign 2 removes sign 2. /doclock signs clear removes all. Also in /doclock settings.")
end

-- "/doclock sign ratchet only" limits the sign to the targeted spawn.
-- The old "/doclock bind west" picks an Auberdine pier for one guard.
local function placeSign(cmd, arg)
    local only = false
    local query = arg
    if cmd == "bind" then
        local key = ns.Routes.Auberdine[arg]
        if not key then return "Use /doclock bind north, west or south, or /doclock sign <stop> for any stop." end
        local target = ns.Signs.Target("target")
        if not target.id then return "Target an NPC first." end
        if not target.guid then return "This NPC's individual ID is unavailable. Try again outside combat." end
        -- A pier keeps one chosen guard. Binding another guard moves it.
        local list = ns.Signs.List()
        for i = #list, 1, -1 do
            local sign = list[i]
            if sign.stop == key and sign.guid and sign.guid ~= target.guid and sign.npc == target.id then
                ns.Signs.Remove(i)
            end
        end
        return ns.Signs.Place(key, true, target)
    end
    local rest = query:match("^(.-)%s+only$")
    if rest or query == "only" then query, only = rest or "", true end
    local target = ns.Signs.Target("target")
    if not target.id then return "Target an NPC first, then type /doclock sign <stop>." end
    local key, problem = ns.Signs.FindStop(query, active)
    if not key then return problem end
    return ns.Signs.Place(key, only, target)
end

-- With a number, remove that sign. Otherwise remove the target's signs.
local function removeSign(arg)
    local list = ns.Signs.List()
    local n = tonumber(arg)
    if n then
        local sign = ns.Signs.Remove(n)
        if not sign then return "There is no sign " .. arg .. ". See /doclock signs." end
        return "Removed: " .. ns.Signs.Describe(sign) .. "."
    end
    local key = ns.Routes.Auberdine[arg]
    if key then
        -- "/doclock unbind west" clears that pier's chosen guards anywhere.
        local removed = 0
        for i = #list, 1, -1 do
            if list[i].stop == key and list[i].guid then
                ns.Signs.Remove(i)
                removed = removed + 1
            end
        end
        if removed == 0 then return "No guard is chosen for the " .. arg .. " pier." end
        return "Removed the " .. arg .. " pier sign."
    end
    local target = ns.Signs.Target("target")
    local found = target.id and ns.Signs.ForUnit(target.id, target.guid) or {}
    local removed = 0
    for i = #found, 1, -1 do
        if not key or list[found[i]].stop == key then
            ns.Signs.Remove(found[i])
            removed = removed + 1
        end
    end
    if removed == 0 then return "The target has no sign to remove. See /doclock signs for the full list." end
    return "Removed " .. removed .. (removed == 1 and " sign" or " signs") .. " from the target."
end

SLASH_DOCKOCLOCK1 = "/doclock"
SlashCmdList.DOCKOCLOCK = function(input)
    local cmd, arg = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    local offset = tonumber(arg)
    if cmd == "test" then
        message(ns.Display.Test())
    elseif cmd == "replay" or cmd == "demo" then
        if ns.Plates.Replay(cmd == "demo") then
            render()
            if cmd == "demo" then
                message("DEMO ONLY · Sample times for 13 seconds. Use /doclock replay to return to live times.")
            end
        else
            message("No visible board. Move closer to a mapped attendant.")
        end
    elseif cmd == "board" then
        ns.Station.Toggle()
    elseif cmd == "sign" or cmd == "bind" then
        message(placeSign(cmd, arg))
        signsChanged()
    elseif cmd == "unsign" or cmd == "unbind" then
        message(removeSign(arg))
        signsChanged()
    elseif cmd == "signs" then
        if arg == "clear" then
            ns.Signs.Clear()
            signsChanged()
            message("All signs removed.")
        else
            listSigns()
        end
    elseif cmd == "stops" then
        local parts = {}
        for i, stop in ipairs(ns.Signs.Stops()) do parts[#parts + 1] = i .. ". " .. stop.text end
        message("Stops for /doclock sign: " .. table.concat(parts, " · "))
    elseif cmd == "settings" then
        if not ns.Options.Open() then
            message("Open Settings > AddOns > Dock O’Clock or use /doclock sound on/off, tick on/off/1/5, volume 0–100, station or billboard 50–150.")
        end
    elseif cmd == "station" or cmd == "billboard" then
        local changed = ns.Options.Change(cmd, arg)
        local status = string.format("Station board %d%% · overhead boards %d%%", settings.stationScale, settings.billboardScale)
        if not changed then status = status .. " · /doclock " .. cmd .. " 50–150" end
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
        debugTarget()
    elseif cmd == "sync" then
        if not voyager and (arg == "on" or arg == "off") then
            settings.sync = arg == "on"
            configureSync()
        end
        message(sharingReport())
    elseif cmd == "offset" and offset and offset >= 0 and offset <= 100 then
        settings.offset = math.floor(offset)
        render()
        message("Nameplate offset " .. settings.offset)
    elseif cmd == "fallback" then
        message("Automatic displays stay on billboards. Use /doclock board to open departures.")
    else
        message("/doclock board, sign [stop] [only], unsign [number], signs [clear], stops, settings, station/billboard 50–150, sound on/off/all/board, tick on/off/1/5, volume 0–100, demo, replay, test, debug, offset 0–100, sync on/off")
    end
end
