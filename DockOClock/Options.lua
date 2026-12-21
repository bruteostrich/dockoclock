local _, ns = ...
local Options = {}
ns.Options = Options
local db, category, refresh, layoutChanged, visibilityChanged
local MIN_SIZE, MAX_SIZE, SIZE_STEP = 50, 150, 5
local DEFAULT_X, DEFAULT_Y, MAX_COORD = 0, 52, 99999
local SIGN_ROWS, SIGN_TOP, SIGN_PITCH = 5, 440, 28
local SIGN_HEADER = SIGN_TOP - 50
local visibilityKeys = {
    dockmasters = "showDockmasters", captains = "showCaptains", screen = "showDockBoard",
    map = "showMapBoards", flights = "showFlights", flightsound = "flightSound",
    friendly = "showFriendly", neutral = "showNeutral", hostile = "showHostile",
}

-- Use the station's faction rules with the small boards' own preferences.
-- Until WoW identifies the player, only neutral routes can be classified.
function Options.ShowRoute(settings, faction, mine)
    local relation = ns.Station.Relation(faction, mine)
    return not relation or settings[visibilityKeys[relation]] ~= false, relation
end

local function sizePercent(value)
    if type(value) == "number" and value >= MIN_SIZE and value <= MAX_SIZE then
        return math.floor(value / SIZE_STEP + 0.5) * SIZE_STEP
    end
end

local function coordinate(value, minimum)
    if type(value) == "string" then
        value = tonumber(value:match("^%s*([+-]?%d+)%s*$"))
    end
    if type(value) == "number" and value >= minimum and value <= MAX_COORD and value % 1 == 0 then
        return value
    end
end

local function setPosition(x, y)
    x, y = coordinate(x, -MAX_COORD), coordinate(y, 0)
    if not x or not y then return false end
    local changed = db.screenX ~= x or db.screenY ~= y
    db.screenX, db.screenY = x, y
    if refresh then refresh(true) end
    if changed and layoutChanged then layoutChanged() end
    return true
end

-- Keep the legacy sound modes for existing characters and slash commands.
-- While muted, store the tick preference separately so unmuting restores it.
local function apply(enabled)
    db.sound = enabled and (db.tick and "all" or "board") or "off"
    ns.Audio.SetMode(db.sound)
    db.tickEvery = ns.Audio.SetTickEvery(db.tickEvery)
    db.volume = ns.Audio.SetVolume(db.volume)
    if refresh then refresh() end
end

function Options.Change(cmd, arg)
    -- Preserve the old slash command as two presets for the three filters.
    if cmd == "factions" and (arg == "on" or arg == "off") then
        local hostile = arg == "on"
        if not db.showFriendly or not db.showNeutral or db.showHostile ~= hostile then
            db.showFriendly, db.showNeutral, db.showHostile = true, true, hostile
            if refresh then refresh() end
            if visibilityChanged then visibilityChanged("showHostile") end
        end
        return true
    end
    local setting = visibilityKeys[cmd]
    if setting and (arg == "on" or arg == "off") then
        local enabled = arg == "on"
        if db[setting] ~= enabled then
            db[setting] = enabled
            if refresh then refresh() end
            if visibilityChanged then visibilityChanged(setting) end
        end
        return true
    end
    if cmd == "anchor" then
        if arg == "reset" then return setPosition(DEFAULT_X, DEFAULT_Y) end
        return setPosition(arg:match("^(%S+)%s+(%S+)$"))
    end
    if cmd == "station" or cmd == "billboard" or cmd == "screen" or cmd == "map" then
        local key, value
        if cmd == "billboard" and (arg == "world" or arg == "screen") then
            key, value = "billboardScreen", arg == "screen"
        else
            key, value = cmd .. "Scale", sizePercent(tonumber(arg))
            if not value then return false end
        end
        local changed = db[key] ~= value
        db[key] = value
        if refresh then refresh() end
        if changed and layoutChanged then layoutChanged(key) end
        return true
    end
    local enabled = db.sound ~= "off"
    if cmd == "sound" then
        if arg == "all" or arg == "board" then
            db.tick = arg == "all"
            enabled = true
        elseif arg == "on" or arg == "off" then
            enabled = arg == "on"
        else return false end
    elseif cmd == "tick" then
        if arg == "on" or arg == "off" then
            db.tick = arg == "on"
        elseif arg == "1" or arg == "5" then
            db.tick, db.tickEvery = true, tonumber(arg)
        else return false end
    elseif cmd == "volume" then
        local value = tonumber(arg)
        if not value or not (value >= 0 and value <= 100) then return false end
        db.volume = value
    else return false end
    apply(enabled)
    return true
end

local function showBindHelp(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Auberdine pier boards", 1, 0.82, 0)
    GameTooltip:AddLine("Dock O’Clock automatically picks one sentinel by location on each of the north and south piers.", 1, 1, 1, true)
    GameTooltip:AddLine("Thamarian keeps all three boards. Only Thamarian shows the west route unless you bind it to another NPC.", 1, 1, 1, true)
    GameTooltip:AddLine("To save a preferred spot, stand next to a guard, target them and type the command for that pier.", 1, 1, 1, true)
    GameTooltip:AddLine("Bind and sign save the nearest matching QuestieDB spawn within 10 yards of you. If none matches, they save your position.", 1, 1, 1, true)
    for _, pier in ipairs({ "north", "west", "south" }) do
        local stop = ns.Standalone.Stop(ns.Routes.Auberdine[pier])
        GameTooltip:AddDoubleLine("/doclock bind " .. pier, stop.destination, 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:AddLine("Use /doclock unbind west to remove the extra west board, or replace west with north or south.", 1, 1, 1, true)
    GameTooltip:Show()
end

local function hideHelp(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function tooltip(control, caption, help)
    local function show(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(caption or self:GetText(), 1, 0.82, 0)
        GameTooltip:AddLine(help, 1, 1, 1, true)
        GameTooltip:Show()
    end
    control:SetScript("OnEnter", show)
    control:SetScript("OnLeave", hideHelp)
    control:SetScript("OnHide", hideHelp)
    return show
end

local function build(panel)
    local syncing = false
    local function text(y, caption, font, left)
        local label = panel:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
        label:SetPoint("TOPLEFT", left or 20, -y)
        label:SetPoint("TOPRIGHT", -20, -y)
        label:SetJustifyH("LEFT")
        label:SetText(caption)
        return label
    end
    local function checkbox(key, x, y, caption, hitWidth, help)
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", x, -y)
        check:SetSize(28, 28)
        check:SetHitRectInsets(0, 28 - (hitWidth or 218), 0, 0)
        local label = check:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        label:SetText(caption)
        check:SetScript("OnClick", function(self)
            if key == "tickEvery" then
                Options.Change("tick", self:GetChecked() and "5" or "1")
            else
                Options.Change(key, self:GetChecked() and "on" or "off")
            end
        end)
        if help then tooltip(check, caption, help) end
        return check
    end
    local function action(x, y, w, caption, onClick)
        local control = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        control:SetSize(w, 24)
        control:SetPoint("TOPLEFT", x, -y)
        control:SetText(caption)
        control:SetScript("OnClick", onClick)
        return control
    end
    local function button(x, caption, kind)
        local control = action(x, 251, 124, caption, function() ns.Audio.Preview(kind) end)
        control:SetHeight(26)
        return control
    end
    local function slider(name, key, caption, y, minimum, maximum, step, lowText, highText)
        local control = CreateFrame("Slider", name, panel, "UISliderTemplate")
        control:SetOrientation("HORIZONTAL")
        control:SetPoint("TOPLEFT", 190, -y)
        local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetSize(158, 20)
        label:SetPoint("RIGHT", control, "LEFT", -12, 0)
        label:SetJustifyH("LEFT")
        label:SetText(caption)
        control:SetPoint("TOPRIGHT", -86, -y)
        control:SetHeight(18)
        control:SetMinMaxValues(minimum, maximum)
        control:SetValueStep(step)
        control:SetObeyStepOnDrag(true)
        local value = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        value:SetPoint("LEFT", control, "RIGHT", 16, 0)
        if lowText and highText then
            local low = control:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            low:SetPoint("TOPLEFT", control, "BOTTOMLEFT", 0, -4)
            low:SetText(lowText)
            local high = control:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            high:SetPoint("TOPRIGHT", control, "BOTTOMRIGHT", 0, -4)
            high:SetText(highText)
        end
        control:SetScript("OnValueChanged", function(_, level)
            if not syncing then Options.Change(key, level) end
        end)
        return function(percent)
            control:SetValue(percent)
            value:SetText(percent .. "%")
        end
    end

    text(18, "Dock O’Clock", "GameFontNormalLarge")
    local plateNote = text(21, "", "GameFontHighlightSmall", 158)
    local dockmasters = checkbox("dockmasters", 16, 40, "Dockmaster boards", 154,
        "Check Dockmaster boards to show timers and custom signs above NPCs. A visible nameplate is required. A floating name alone isn’t enough. If friendly NPC nameplates are off, click “Enable friendly NPC nameplates”.\n\n/doclock dockmasters on or off")
    local captains = checkbox("captains", 173, 40, "Captain boards", 131,
        "Show the next destination above a ship’s captain. The timer counts down to departure while docked and arrival while sailing. A visible nameplate is required. To add another captain, target them aboard a docked ship and type /doclock captain.\n\n/doclock captains on or off")
    local screen = checkbox("screen", 307, 40, "Screen board", 118,
        "Show nearby transports even when no dockmaster is visible. Use /doclock screen on or off. Screen position moves the whole row. Negative X moves left, positive X moves right and Y measures down from the top.")
    local map = checkbox("map", 428, 40, "Map boards", 106,
        "Show departure timers beside ports on the world map. Hover over a timer for the route, docking time and timing source. Green means boarding. A ~ marks an estimate. Use /doclock map on or off. Adjust Map board size below or type /doclock map 85 for 85%.")
    local flights = checkbox("flights", 537, 40, "Flight board", 107,
        "Show your destination and time to landing on a flight master ride. Uses Screen position and Screen board size, even when Screen board is off. A ~ marks an estimate.\n\n/doclock flights on or off")
    local function filter(key, x, caption, group)
        return checkbox(key, x, 69, caption, 112,
            "Show " .. group .. " on dockmaster, captain, screen and map boards. The station board has separate filters. Your own flight timer is independent.\n\n/doclock " .. key .. " on or off")
    end
    local friendly = filter("friendly", 16, "Friendly", "your faction’s routes")
    local neutral = filter("neutral", 173, "Neutral", "routes open to both factions")
    local hostile = filter("hostile", 307, "Hostile", "the opposing faction’s routes")
    local flightSound = checkbox("flightsound", 428, 69, "Flight sounds", 180,
        "Play rolls and countdown ticks on your flight board. Play board sounds, tick frequency and Board volume still apply.\n\n/doclock flightsound on or off")
    -- The four size tracks share one pair of range labels below the last row.
    local station = slider("DockOClockStationScaleSlider", "station", "Station board size", 103,
        MIN_SIZE, MAX_SIZE, SIZE_STEP)
    local billboard = slider("DockOClockBillboardScaleSlider", "billboard", "Dockmaster board size", 130,
        MIN_SIZE, MAX_SIZE, SIZE_STEP)
    local screenSize = slider("DockOClockScreenScaleSlider", "screen", "Screen board size", 157,
        MIN_SIZE, MAX_SIZE, SIZE_STEP)
    local mapSize = slider("DockOClockMapScaleSlider", "map", "Map board size", 184,
        MIN_SIZE, MAX_SIZE, SIZE_STEP, MIN_SIZE .. "%", MAX_SIZE .. "%")
    local position = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    position:SetPoint("TOPLEFT", 20, -228)
    local function field(left, caption)
        local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
        box:SetSize(60, 24)
        box:SetPoint("TOPLEFT", left, -222)
        box:SetAutoFocus(false)
        local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        label:SetPoint("RIGHT", box, "LEFT", -12, 0)
        label:SetText(caption)
        return box
    end
    local xBox, yBox = field(252, "X from center"), field(418, "Y from top")
    local function restorePosition()
        position:SetText("Screen position")
        xBox:SetText(tostring(db.screenX))
        yBox:SetText(tostring(db.screenY))
        xBox:ClearFocus()
        yBox:ClearFocus()
    end
    local function applyPosition()
        if not setPosition(xBox:GetText(), yBox:GetText()) then
            position:SetText("|cffff6565Use integers, Y >= 0|r")
        end
    end
    for _, box in ipairs({xBox, yBox}) do
        box:SetScript("OnEnterPressed", applyPosition)
        box:SetScript("OnEscapePressed", restorePosition)
        box:SetScript("OnTabPressed", function(self)
            local other = self == xBox and yBox or xBox
            other:SetFocus()
            other:HighlightText()
        end)
    end
    action(494, 222, 72, "Apply", applyPosition)
    action(572, 222, 72, "Reset", function() Options.Change("anchor", "reset") end)
    local master = checkbox("sound", 16, 251, "Play board sounds")
    local tick = checkbox("tick", 16, 279, "Play countdown ticks")
    local five = checkbox("tickEvery", 40, 308, "Only tick on 5 and 0")
    local volume = slider("DockOClockVolumeSlider", "volume", "Board volume", 344,
        0, 100, 10, "Silent", "Full")
    -- Preview controls share the sound section with the checkboxes so
    -- all five sign rows fit inside the 600-unit Settings canvas.
    local rollTest = button(354, "Test roll", "opening")
    local tickTest = button(488, "Test tick", "tick")
    local hint = text(284, "", "GameFontHighlightSmall", 354)

    -- Signs: boards the player put over NPCs with /doclock sign. Each row
    -- steps through stops or removes its sign. Five rows to a page.
    local signs = ns.Signs
    local page = 1
    local signTitle = text(SIGN_HEADER + 4, "Signs", "GameFontNormal")
    local signHint = text(SIGN_TOP - 20, "", "GameFontHighlightSmall")
    local bindHelp = CreateFrame("Frame", nil, panel)
    bindHelp:SetSize(140, 24)
    bindHelp:SetPoint("TOPLEFT", 222, -SIGN_HEADER)
    bindHelp:EnableMouse(true)
    local bindLabel = bindHelp:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    bindLabel:SetPoint("LEFT", bindHelp, "LEFT", 0, 0)
    bindLabel:SetText("/doclock bind  (?)")
    bindHelp:SetScript("OnEnter", showBindHelp)
    bindHelp:SetScript("OnLeave", hideHelp)
    bindHelp:SetScript("OnHide", hideHelp)
    local signRows = {}
    local function changed()
        if ns.SignsChanged then ns.SignsChanged() else refresh() end
    end
    local function row(i)
        local y = SIGN_TOP + (i - 1) * SIGN_PITCH
        local r = {}
        r.who = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        r.who:SetPoint("TOPLEFT", 20, -(y + 6))
        r.who:SetSize(220, 14)
        r.who:SetJustifyH("LEFT")
        r.stop = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        r.stop:SetPoint("TOPLEFT", 276, -(y + 6))
        r.stop:SetSize(250, 14)
        r.stop:SetJustifyH("LEFT")
        local function index() return (page - 1) * SIGN_ROWS + i end
        r.prev = action(244, y, 28, "<", function()
            signs.Step(index(), -1)
            changed()
        end)
        r.next = action(530, y, 28, ">", function()
            signs.Step(index(), 1)
            changed()
        end)
        r.remove = action(564, y, 80, "Remove", function()
            signs.Remove(index())
            changed()
        end)
        return r
    end
    for i = 1, SIGN_ROWS do signRows[i] = row(i) end
    local prevPage = action(400, SIGN_HEADER, 28, "<", function()
        page = page - 1
        refresh()
    end)
    local nextPage = action(432, SIGN_HEADER, 28, ">", function()
        page = page + 1
        refresh()
    end)
    local clear = action(564, SIGN_HEADER, 80, "Clear all", function()
        signs.Clear()
        changed()
    end)
    local function showSigns()
        local list = signs.List()
        local pages = math.max(1, math.ceil(#list / SIGN_ROWS))
        page = math.min(math.max(page, 1), pages)
        signTitle:SetText(#list == 0 and "Signs" or string.format("Signs (%d) · page %d of %d", #list, page, pages))
        prevPage:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
        clear:SetEnabled(#list > 0)
        for i, r in ipairs(signRows) do
            local sign = list[(page - 1) * SIGN_ROWS + i]
            local controls = { r.who, r.stop, r.prev, r.next, r.remove }
            for _, control in ipairs(controls) do
                if sign then control:Show() else control:Hide() end
            end
            if sign then
                local pier = sign.pier or signs.SentinelPier(sign)
                local scope = sign.captain and "captain" or pier and (pier .. " pier") or (sign.all == true and "every one" or "this one")
                local who = (sign.name or ("NPC " .. sign.npc)) .. " · " .. scope
                if sign.zone then who = who .. " · " .. sign.zone end
                r.who:SetText(who)
                r.stop:SetText(signs.RouteText(sign))
            end
        end
        if #list == 0 then
            signRows[1].who:Show()
            signRows[1].who:SetText("No signs yet.")
        end
        signHint:SetText(#list == 0
            and "Target an NPC and use /doclock sign <stop>. Add all for every NPC with that ID."
            or "Use < and > to change a sign's stop. Signs are saved for this character.")
    end

    local plateStatus, showPlateHelp
    local function updatePlateButton(button)
        local status = ns.Plates.FriendlyNPCStatus()
        plateStatus = status
        button:SetEnabled(status == "on" or status == "off")
        button:SetText(status == "on" and "Disable friendly NPC nameplates"
            or status == "off" and "Enable friendly NPC nameplates"
            or "NPC nameplates unavailable")
        if GameTooltip and GameTooltip:IsOwned(button) and GameTooltip:IsShown() then
            showPlateHelp(button)
        end
        plateNote:SetText("Dockmaster & Captain boards need nameplates.")
        return status
    end
    local plateButton = action(416, 12, 228, "", function(self)
        if InCombatLockdown and InCombatLockdown() then
            plateNote:SetText("|cffff6565Try again after combat.|r")
            return
        end
        -- Honor the action the player saw even if WoW changed the setting
        -- before the panel received CVAR_UPDATE.
        local desired = plateStatus == "off" and "on" or "off"
        ns.Plates.SetFriendlyNPCs(desired == "on")
        if updatePlateButton(self) ~= desired then
            plateNote:SetText("|cffff6565WoW couldn’t change nameplates.|r")
        end
    end)
    showPlateHelp = tooltip(plateButton, nil,
        "Turns WoW’s nameplates on or off for all friendly NPCs. Your choice stays in effect after you leave the dock. Turning them off hides Dockmaster boards and Captain boards above friendly NPCs. Screen and map boards still work.")

    refresh = function(resetFields)
        syncing = true
        local enabled = db.sound ~= "off"
        local audible = enabled and db.volume > 0
        dockmasters:SetChecked(db.showDockmasters)
        captains:SetChecked(db.showCaptains)
        screen:SetChecked(db.showDockBoard)
        map:SetChecked(db.showMapBoards)
        flights:SetChecked(db.showFlights)
        flightSound:SetChecked(db.flightSound)
        friendly:SetChecked(db.showFriendly)
        neutral:SetChecked(db.showNeutral)
        hostile:SetChecked(db.showHostile)
        master:SetChecked(enabled)
        tick:SetChecked(db.tick)
        five:SetChecked(db.tickEvery == 5)
        five:SetEnabled(audible and db.tick)
        station(db.stationScale)
        billboard(db.billboardScale)
        screenSize(db.screenScale)
        mapSize(db.mapScale)
        if resetFields then restorePosition() end
        volume(db.volume)
        rollTest:SetEnabled(audible)
        tickTest:SetEnabled(audible and db.tick)
        if not enabled then
            hint:SetText("Board sounds are off. Your tick and volume preferences are saved.")
        elseif not audible then
            hint:SetText("Raise the volume to hear the board and test sounds.")
        else
            hint:SetText("Tests play at close range. At the dock, sounds get quieter as you walk away.")
        end
        showSigns()
        syncing = false
    end
    local function showPanel()
        panel:RegisterEvent("CVAR_UPDATE")
        updatePlateButton(plateButton)
        refresh(true)
    end
    panel:SetScript("OnEvent", function()
        -- Unrelated game settings must not clear a failed click's message.
        if ns.Plates.FriendlyNPCStatus() ~= plateStatus then updatePlateButton(plateButton) end
    end)
    panel:SetScript("OnShow", showPanel)
    panel:SetScript("OnHide", function()
        panel:UnregisterEvent("CVAR_UPDATE")
        ns.Audio.Preview(nil)
    end)
    showPanel()
end

local function register()
    if category then return true end
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then
        return false
    end
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    -- Only allocate controls when the player opens the settings page.
    -- After the first show, build replaces this handler with refresh.
    panel:SetScript("OnShow", build)
    category = Settings.RegisterCanvasLayoutCategory(panel, "Dock O’Clock")
    Settings.RegisterAddOnCategory(category)
    return true
end

function Options.Init(settings, onLayoutChanged, onVisibilityChanged)
    db, layoutChanged, visibilityChanged = settings, onLayoutChanged, onVisibilityChanged
    -- The former All factions checkbox only controlled hostile routes.
    if db.showHostile == nil then db.showHostile = db.showAllFactions ~= false end
    db.showAllFactions = nil
    for _, key in pairs(visibilityKeys) do db[key] = db[key] ~= false end
    db.stationScale = sizePercent(db.stationScale) or 100
    db.billboardScale = sizePercent(db.billboardScale) or 100
    -- Older characters used billboardScale for both displays.
    db.screenScale = sizePercent(db.screenScale) or db.billboardScale
    db.mapScale = sizePercent(db.mapScale) or 100
    db.screenX = coordinate(db.screenX, -MAX_COORD) or DEFAULT_X
    db.screenY = coordinate(db.screenY, 0) or DEFAULT_Y
    db.billboardScreen = db.billboardScreen == true
    if db.sound == "off" then db.tick = db.tick ~= false
    else db.tick = db.sound ~= "board" end
    apply(db.sound ~= "off")
    register()
end

-- Repaint the open page after signs change from a slash command.
function Options.Refresh()
    if refresh then refresh() end
end

function Options.Open()
    if (InCombatLockdown and InCombatLockdown()) or not register() or not Settings.OpenToCategory then
        return false
    end
    local ok, result = pcall(Settings.OpenToCategory, category:GetID())
    return ok and result ~= false
end
