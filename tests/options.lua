local ns = ...
local options, audio = ns.Options, ns.Audio
local widgets, sounds, stopped, captions = {}, {}, {}, {}
local now, panel, opened, combat = 0
local db = { sound = "board", volume = 0/0, billboardScale = 0/0, screenX = 0/0, screenY = -1 }
local resized, mapResized = 0, 0
local function onResize(key)
    if key == "mapScale" then mapResized = mapResized + 1
    else resized = resized + 1 end
end
local visibility = {}
local function onVisibility(key)
    visibility[#visibility+1] = { key = key, enabled = db[key] }
end
UIParent = {}
function GetTime() return now end
function InCombatLockdown() return combat end
local friendly, writes = "0", {}
C_CVar = {
    GetCVar = function(key)
        if key == "nameplateShowFriendlyNpcs" then return friendly end
    end,
    SetCVar = function(key, value)
        writes[#writes+1] = {key, value}
        friendly = value
    end,
}
function PlaySoundFile(path, channel)
    assert(channel == "SFX")
    sounds[#sounds+1] = path:match("Media\\(.+)$")
    return true, #sounds
end
function StopSound(id) stopped[id] = true end

local function noop() end
local function widget(kind)
    local control = {
        kind = kind, scripts = {},
        SetJustifyH = noop, SetOrientation = noop,
    }
    function control:SetHitRectInsets(_, right) self.hitWidth = self.w - right end
    function control:SetSize(w, h) self.w, self.h = w, h end
    function control:SetHeight(h) self.h = h end
    function control:EnableMouse(value) self.mouse = value end
    function control:SetPoint(point, relative, anchor)
        if point == "TOPLEFT" and type(relative) == "number" then
            self.left, self.top = relative, -anchor
        end
        if point == "LEFT" and anchor == "RIGHT" and relative.kind == "Slider" then
            relative.readout = self
        end
    end
    function control:SetScript(event, cb) self.scripts[event] = cb end
    function control:RegisterEvent(event) self.event = event end
    function control:UnregisterEvent(event) if self.event == event then self.event = nil end end
    function control:SetEnabled(enabled) self.enabled = enabled end
    function control:SetChecked(checked) self.checked = checked end
    function control:GetChecked() return self.checked end
    function control:SetText(text) self.text = text end
    function control:GetText() return self.text end
    function control:SetAutoFocus(value) self.autoFocus = value end
    function control:SetFocus() self.focused = true end
    function control:ClearFocus() self.focused = false end
    function control:HighlightText() self.highlighted = true end
    function control:CreateFontString()
        local text = widget("FontString")
        text.parent = self
        captions[#captions+1] = text
        return text
    end
    function control:SetMinMaxValues(low, high) self.low, self.high = low, high end
    function control:SetValueStep(step) self.step = step end
    function control:SetObeyStepOnDrag(value) assert(value) end
    function control:SetValue(value)
        -- Fire even on programmatic updates to catch recursive callbacks.
        self.value = value
        self.scripts.OnValueChanged(self, value)
    end
    function control:Show() self.shown = true end
    function control:Hide()
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function control:Click()
        assert(self.enabled ~= false)
        if self.kind == "CheckButton" then self.checked = not self.checked end
        self.scripts.OnClick(self)
    end
    return control
end
function CreateFrame(kind, _, parent)
    local item = widget(kind)
    if kind == "Frame" and parent == UIParent then
        assert(not panel)
        panel = item
    else
        assert(parent == panel)
        widgets[kind] = widgets[kind] or {}
        table.insert(widgets[kind], item)
    end
    return item
end

-- Board and sound preferences work even if Blizzard's settings UI loads later.
options.Init(db, onResize, onVisibility)
assert(db.showDockBoard and db.showDockmasters and db.showCaptains and db.showMapBoards and #visibility == 0)
assert(db.showFlights and db.flightSound and db.showFriendly and db.showNeutral and db.showHostile)
assert(db.showAllFactions == nil)
assert(db.sound == "board" and not db.tick and db.volume == 100 and db.tickEvery == 1)
assert(db.stationScale == 100 and db.billboardScale == 100 and db.screenScale == 100 and resized == 0)
assert(db.mapScale == 100 and mapResized == 0)
assert(db.screenX == 0 and db.screenY == 52)
assert(options.Change("station", "124") and db.stationScale == 125 and resized == 1)
assert(not options.Change("station", "151") and not options.Change("billboard", "49"))
assert(not options.Change("station", "bad") and not options.Change("billboard", 0/0))
assert(db.stationScale == 125 and db.billboardScale == 100 and resized == 1)
assert(not panel and not options.Open())
local category = { GetID = function() return 911 end }
Settings = {}
function Settings.RegisterCanvasLayoutCategory(frame, name)
    assert(frame == panel and not frame.shown and name == "Dock O’Clock")
    return category
end
function Settings.RegisterAddOnCategory(item) assert(item == category) end
function Settings.OpenToCategory(id)
    assert(id == 911)
    opened = id
    panel.shown = true
    panel.scripts.OnShow(panel)
end
combat = true
assert(not options.Open() and not panel)
combat = false
assert(options.Open() and opened and panel.shown and #sounds == 0)
local dockmasters, captains, screen, map, flights, friendlyBox, neutralBox, hostileBox, flightSound,
    master, tick, five = table.unpack(widgets.CheckButton)
local station, billboard, screenSize, mapSize, slider = table.unpack(widgets.Slider)
local xBox, yBox = table.unpack(widgets.EditBox)
local apply, reset, rollTest, tickTest = table.unpack(widgets.Button)
local plateButton = widgets.Button[23]
assert(plateButton.enabled and plateButton.text == "Enable friendly NPC nameplates")
assert(plateButton.top + plateButton.h < dockmasters.top and plateButton.left + plateButton.w <= 644)
assert(panel.event == "CVAR_UPDATE" and #writes == 0)
assert(#widgets.CheckButton == 12)
local function checkRow(row, below)
    for i, box in ipairs(row) do
        assert(box.checked and box.top == row[1].top and box.top + box.h < below.top)
        if i > 1 then assert(row[i-1].left + row[i-1].hitWidth < box.left) end
        assert(box.left + box.hitWidth <= 644)
    end
end
checkRow({dockmasters, captains, screen, map, flights}, friendlyBox)
checkRow({friendlyBox, neutralBox, hostileBox, flightSound}, station)
assert(station.top + station.h + 6 < billboard.top and billboard.top + billboard.h + 6 < screenSize.top)
assert(screenSize.top + screenSize.h + 6 < mapSize.top)
assert(mapSize.top + mapSize.h + 16 < xBox.top and xBox.top + xBox.h < master.top)
for _, label in ipairs(captions) do
    if label.parent.kind == "Slider" then
        assert(label.parent == mapSize or label.parent == slider, "range labels must fit below the last track")
    end
end
assert(xBox.top == yBox.top and yBox.top == apply.top and apply.top == reset.top)
assert(xBox.left + xBox.w < yBox.left and yBox.left + yBox.w < apply.left)
assert(apply.left + apply.w < reset.left and reset.left + reset.w <= 644)
assert(not xBox.autoFocus and not yBox.autoFocus and xBox.text == "0" and yBox.text == "52")
assert(apply.text == "Apply" and reset.text == "Reset")

-- Each switch applies immediately to its own board and survives a reload.
dockmasters:Click()
assert(not db.showDockmasters and db.showDockBoard and not dockmasters.checked and screen.checked)
assert(#visibility == 1 and visibility[1].key == "showDockmasters" and visibility[1].enabled == false)
screen:Click()
assert(not db.showDockmasters and not db.showDockBoard and #visibility == 2)
assert(visibility[2].key == "showDockBoard" and visibility[2].enabled == false)
options.Init(db, onResize, onVisibility)
assert(not screen.checked and not dockmasters.checked and map.checked and flights.checked and #visibility == 2)
assert(options.Change("screen", "on") and screen.checked and not dockmasters.checked)
assert(options.Change("screen", "on") and #visibility == 3)
assert(not options.Change("screen", "world") and not options.Change("dockmasters", ""))
assert(db.showDockBoard and not db.showDockmasters and #visibility == 3)
assert(options.Change("dockmasters", "on") and dockmasters.checked and screen.checked)
assert(options.Change("screen", "off") and not screen.checked and dockmasters.checked)
screen:Click()
assert(#visibility == 6 and visibility[6].key == "showDockBoard" and visibility[6].enabled)
assert(db.showDockmasters and db.showDockBoard and db.showFriendly and db.showNeutral and db.showHostile)

-- The old All factions switch hid only the opposing faction's routes.
local legacy = { showAllFactions = false }
options.Init(legacy)
assert(legacy.showAllFactions == nil and legacy.showFriendly and legacy.showNeutral and legacy.showHostile == false)
assert(friendlyBox.checked and neutralBox.checked and not hostileBox.checked and flights.checked and flightSound.checked)
options.Init(legacy)
assert(not hostileBox.checked and not options.ShowRoute(legacy, "Horde", "Alliance"))
options.Init(db, onResize, onVisibility)

-- Each filter and flight preference persists separately from the other boards.
db.boardFriendly, db.boardNeutral, db.boardHostile = false, true, true
local switches = {
    { friendlyBox, "friendly", "showFriendly" },
    { neutralBox, "neutral", "showNeutral" },
    { hostileBox, "hostile", "showHostile" },
    { flights, "flights", "showFlights" },
    { flightSound, "flightsound", "flightSound" },
}
for _, switch in ipairs(switches) do
    local box, cmd, key = table.unpack(switch)
    local before = #visibility
    box:Click()
    assert(db[key] == false and not box.checked)
    assert(#visibility == before + 1 and visibility[#visibility].key == key and not visibility[#visibility].enabled)
    options.Init(db, onResize, onVisibility)
    for _, other in ipairs(switches) do
        assert(other[1].checked == (other ~= switch) and db[other[3]] == (other ~= switch))
    end
    assert(options.ShowRoute(db, "Alliance", "Alliance") == (box ~= friendlyBox))
    assert(options.ShowRoute(db, nil, "Alliance") == (box ~= neutralBox))
    assert(options.ShowRoute(db, "Horde", "Alliance") == (box ~= hostileBox))
    assert(db.boardFriendly == false and db.boardNeutral and db.boardHostile)
    assert(dockmasters.checked and captains.checked and screen.checked and map.checked)
    assert(master.checked and not tick.checked and db.sound == "board" and db.volume == 100)
    assert(not options.Change(cmd, "bad") and options.Change(cmd, "off") and #visibility == before + 1)
    assert(options.Change(cmd, "on") and db[key] and box.checked)
    assert(#visibility == before + 2 and visibility[#visibility].key == key and visibility[#visibility].enabled)
end

-- The previous slash command still selects either of its original presets.
friendlyBox:Click()
neutralBox:Click()
visibility = {}
assert(options.Change("factions", "off") and friendlyBox.checked and neutralBox.checked and not hostileBox.checked)
assert(options.Change("factions", "off") and #visibility == 1)
assert(not options.Change("factions", "all") and not db.showHostile)
assert(options.Change("factions", "on") and friendlyBox.checked and neutralBox.checked and hostileBox.checked)
assert(#visibility == 2 and db.showAllFactions == nil)

visibility = {}
map:Click()
assert(not db.showMapBoards and not map.checked and dockmasters.checked and screen.checked and flights.checked)
assert(#visibility == 1 and visibility[1].key == "showMapBoards" and not visibility[1].enabled)
options.Init(db, onResize, onVisibility)
assert(not map.checked and options.Change("map", "off") and #visibility == 1)
-- The scale can be set while hidden, without turning map boards back on.
assert(mapSize.value == 100 and mapSize.readout.text == "100%")
assert(options.Change("map", "85") and not db.showMapBoards and not map.checked)
assert(mapSize.value == 85 and mapSize.readout.text == "85%" and mapResized == 1)
assert(options.Change("map", "84") and db.mapScale == 85 and mapResized == 1)
assert(not options.Change("map", "49") and not options.Change("map", "151"))
assert(not options.Change("map", 0/0) and not options.Change("map", "bad"))
options.Init(db, onResize, onVisibility)
assert(not map.checked and db.mapScale == 85 and mapSize.value == 85 and #visibility == 1)
assert(options.Change("map", "on") and map.checked and db.showMapBoards)
mapSize:SetValue(150)
assert(db.mapScale == 150 and mapSize.readout.text == "150%" and mapResized == 2)
assert(map.checked and db.stationScale == 125 and db.screenScale == 100 and db.billboardScale == 100)
assert(#visibility == 2 and visibility[2].key == "showMapBoards" and visibility[2].enabled)
assert(db.boardFriendly == false and db.boardNeutral and db.boardHostile)
assert(db.sound == "board" and not db.billboardScreen and #sounds == 0)
assert(#widgets.Slider == 5 and slider.low == 0 and slider.high == 100 and slider.step == 10)
for _, size in ipairs({station, billboard, screenSize, mapSize}) do
    assert(size.left == station.left)
    assert(size.low == 50 and size.high == 150 and size.step == 5)
end
assert(station.value == 125 and station.readout.text == "125%" and billboard.value == 100)
assert(resized == 1)
billboard:SetValue(80)
assert(db.billboardScale == 80 and billboard.readout.text == "80%" and db.stationScale == 125)
assert(db.screenScale == 100 and screenSize.value == 100 and screenSize.readout.text == "100%")
assert(options.Change("billboard", "81") and resized == 2 and billboard.value == 80)
station:SetValue(150)
assert(resized == 3 and db.stationScale == 150 and db.billboardScale == 80 and #sounds == 0)
assert(rollTest.left > master.left + master.hitWidth and tickTest.left > rollTest.left + rollTest.w)
assert(rollTest.top + rollTest.h < slider.top - 22)
assert(master.checked and not tick.checked and slider.value == 100)
assert(not five.checked and not five.enabled)
assert(rollTest.enabled and not tickTest.enabled)

-- Both controls and commands go through the same immediate settings path.
slider:SetValue(70)
assert(db.volume == 70 and #sounds == 0)
rollTest:Click()
assert(sounds[1] == "Opening09.ogg")
master:Click()
assert(stopped[1] and db.sound == "off" and not tick.checked and db.volume == 70)
assert(not rollTest.enabled and not tickTest.enabled)
assert(resized == 3 and options.Change("billboard", "50") and resized == 4)
assert(station.value == 150 and billboard.value == 50 and billboard.readout.text == "50%")
assert(db.sound == "off" and slider.readout.text == "70%" and #sounds == 1)
master:Click()
assert(db.sound == "board" and rollTest.enabled and not tickTest.enabled)
tick:Click()
tickTest:Click()
assert(db.sound == "all" and db.tick and sounds[2] == "Tick09.ogg")
tick:Click()
assert(stopped[2] and not tickTest.enabled)
assert(options.Change("sound","all") and tick.checked)
assert(options.Change("volume","49") and slider.value == 50)
rollTest:Click()
tickTest:Click()
assert(sounds[3] == "Opening15.ogg" and stopped[3] and sounds[4] == "Tick15.ogg")
slider:SetValue(0)
assert(stopped[4] and not rollTest.enabled and not tickTest.enabled)
assert(not audio.Preview("opening") and #sounds == 4)
slider:SetValue(100)
rollTest:Click()
panel:Hide()
assert(stopped[5] and not panel.event)

-- Closing the page must never stop a live dock's sound, and previews
-- must not consume the debounce window for a newly visible board.
assert(audio.Play({}, "opening") and sounds[6] == "Opening.ogg")
assert(options.Open() and #sounds == 6)
panel:Hide()
assert(not stopped[6])
assert(options.Change("sound", "off") and stopped[6] and not master.checked)

-- Muting the board or disabling the ticks preserves the interval on reload.
assert(options.Change("tick", "5") and db.sound == "off" and db.tick)
assert(five.checked and not five.enabled and db.tickEvery == 5)
options.Init(db)
assert(options.Open() and not master.checked and five.checked and not five.enabled)
assert(resized == 4 and station.value == 150 and billboard.value == 50 and #widgets.Slider == 5)
assert(mapSize.value == 150 and mapResized == 2)
master:Click()
assert(db.sound == "all" and five.enabled and tickTest.enabled)
tick:Click()
assert(not five.enabled and five.checked and not tickTest.enabled)
options.Init(db)
assert(db.sound == "board" and not tick.checked and db.tickEvery == 5)
assert(options.Change("tick", "on") and five.checked and five.enabled)
five:Click()
assert(db.tickEvery == 1 and db.tick and db.sound == "all")
five:Click()
assert(db.tickEvery == 5)
now = 10
assert(audio.Play({}, "tick", 45))
now = 11
assert(not audio.Play({}, "tick", 44))
tickTest:Click()
assert(sounds[#sounds] == "Tick.ogg")
assert(options.Change("tick", "off") and db.tickEvery == 5)
assert(options.Change("tick", "1") and tick.checked and not five.checked)
assert(not options.Change("tick", "3") and db.tickEvery == 1)
now = 12
assert(audio.Play({}, "tick"))
db.tickEvery = "bad"
db.stationScale, db.billboardScale, db.mapScale = 30, 111, 0/0
options.Init(db)
assert(db.tickEvery == 1 and not five.checked)
assert(station.value == 100 and billboard.value == 110 and mapSize.value == 100)
assert(options.Change("station", "105") and station.value == 105 and resized == 4)
assert(not db.billboardScreen and not options.Change("station", "screen"))
assert(options.Change("billboard", "screen") and db.billboardScreen and db.billboardScale == 110)
options.Init(db, onResize)
assert(db.billboardScreen and options.Change("billboard", "world") and not db.billboardScreen and resized == 5)
assert(options.Change("billboard", "world") and resized == 5)

-- Moving or sizing a hidden screen row leaves it off and the other scales intact.
assert(options.Change("screen", "off"))
screenSize:SetValue(85)
assert(not screen.checked and db.screenScale == 85 and screenSize.readout.text == "85%")
assert(db.billboardScale == 110 and db.stationScale == 105 and resized == 6)
assert(options.Change("screen", "84") and screenSize.value == 85 and resized == 6)
assert(not options.Change("screen", "49") and not options.Change("screen", "151"))
assert(not options.Change("screen", 0/0) and db.screenScale == 85)
xBox:SetText("-150")
xBox.scripts.OnTabPressed(xBox)
assert(yBox.focused and yBox.highlighted)
yBox:SetText("95")
apply:Click()
assert(db.screenX == -150 and db.screenY == 95 and resized == 7 and not yBox.focused and not screen.checked)
options.Init(db, onResize, onVisibility)
assert(options.Open() and xBox.text == "-150" and yBox.text == "95" and screenSize.value == 85)
assert(options.Change("screen", "on") and screen.checked)
for _, bad in ipairs({"", "52.5", "a", "-10"}) do
    xBox:SetText("44")
    yBox:SetText(bad)
    apply:Click()
    assert(db.screenX == -150 and db.screenY == 95 and resized == 7)
end
yBox.scripts.OnEscapePressed(yBox)
assert(xBox.text == "-150" and yBox.text == "95")
xBox:SetText("25")
yBox:SetText("0")
yBox.scripts.OnEnterPressed(yBox)
assert(db.screenX == 25 and db.screenY == 0 and resized == 8)
assert(not options.Change("anchor", "wrong 50") and not options.Change("anchor", "10 -1"))
assert(options.Change("anchor", "-50 100") and xBox.text == "-50" and yBox.text == "100" and resized == 9)
reset:Click()
assert(db.screenX == 0 and db.screenY == 52 and xBox.text == "0" and yBox.text == "52")
assert(resized == 10 and db.screenScale == 85 and db.billboardScale == 110 and db.stationScale == 105)
reset:Click()
assert(resized == 10)

-- The signs list pages, steps a sign's stop and removes signs.
do
    local signs = ns.Signs
    local function caption(prefix)
        for _, label in ipairs(captions) do
            if label.text and label.text:sub(1, #prefix) == prefix then return label end
        end
        error("Missing caption " .. prefix)
    end
    -- The old hint started at y=646 below the 600-unit canvas, even
    -- with just two signs. Both hints belong between the heading and rows.
    local hint = caption("Target an NPC")
    local help = caption("/doclock bind").parent
    local first, last = widgets.Button[5], widgets.Button[19]
    assert(help.mouse and help.top + help.h <= hint.top and hint.top + 16 <= first.top)
    assert(last.top + last.h <= 600 - 12)
    local commands, lines = {}, {}
    GameTooltip = {
        SetOwner = function(self, owner) self.owner = owner end,
        IsOwned = function(self, owner) return self.owner == owner end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, text) self.title = text end,
        AddLine = function(_, text) lines[#lines + 1] = text end,
        AddDoubleLine = function(_, cmd, stop) commands[cmd] = stop end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
    }
    dockmasters.scripts.OnEnter(dockmasters)
    assert(GameTooltip.shown and GameTooltip:IsOwned(dockmasters))
    assert(GameTooltip.title == "Dockmaster boards" and lines[#lines]:find(plateButton.text, 1, true))
    assert(caption("Dockmaster board size"))
    assert(lines[#lines]:find("custom signs") and lines[#lines]:find("/doclock dockmasters"))
    assert(lines[#lines]:find("friendly NPC nameplates") and lines[#lines]:find("floating name"))
    plateButton.scripts.OnEnter(plateButton)
    assert(GameTooltip:IsOwned(plateButton) and lines[#lines]:find("all friendly NPCs"))
    assert(GameTooltip.title == plateButton.text and lines[#lines]:find("Dockmaster boards"))
    plateButton.scripts.OnLeave(plateButton)
    assert(not GameTooltip.shown and #writes == 0)
    screen.scripts.OnEnter(screen)
    dockmasters.scripts.OnLeave(dockmasters)
    assert(GameTooltip.shown and GameTooltip:IsOwned(screen) and lines[#lines]:find("/doclock screen"))
    screen.scripts.OnHide(screen)
    assert(not GameTooltip.shown)
    map.scripts.OnEnter(map)
    assert(GameTooltip:IsOwned(map) and GameTooltip.title == "Map boards")
    assert(lines[#lines]:find("world map") and lines[#lines]:find("/doclock map"))
    assert(lines[#lines]:find("Map board size") and lines[#lines]:find("/doclock map 85"))
    map.scripts.OnLeave(map)
    assert(not GameTooltip.shown)
    local function checkHelp(box, title, command, ...)
        assert(caption(title).parent == box)
        box.scripts.OnEnter(box)
        assert(GameTooltip.shown and GameTooltip:IsOwned(box) and GameTooltip.title == title)
        assert(lines[#lines]:find("/doclock " .. command .. " on or off", 1, true))
        for _, phrase in ipairs({...}) do assert(lines[#lines]:find(phrase, 1, true), phrase) end
        box.scripts.OnLeave(box)
        assert(not GameTooltip.shown)
    end
    checkHelp(flights, "Flight board", "flights", "time to landing", "Screen board is off", "estimate")
    checkHelp(flightSound, "Flight sounds", "flightsound", "countdown ticks", "Board volume")
    for _, filter in ipairs({
        {friendlyBox, "Friendly", "your faction"},
        {neutralBox, "Neutral", "both factions"},
        {hostileBox, "Hostile", "opposing faction"},
    }) do
        checkHelp(filter[1], filter[2], filter[2]:lower(), filter[3], "map boards", "separate filters", "flight timer")
    end
    help.scripts.OnEnter(help)
    assert(GameTooltip.shown and GameTooltip:IsOwned(help) and GameTooltip.title:find("Auberdine"))
    assert(commands["/doclock bind north"] == "Rut'theran Village")
    assert(commands["/doclock bind west"] == "Stormwind Harbor")
    assert(commands["/doclock bind south"] == "Menethil Harbor")
    local tip = table.concat(lines, " ")
    assert(tip:find("one sentinel by location") and tip:find("north and south piers"))
    assert(tip:find("Thamarian shows the west route") and tip:find("stand next to a guard"))
    assert(tip:find("QuestieDB") and tip:find("10 yards") and tip:find("save your position"))
    assert(tip:find("/doclock unbind west", 1, true))
    help.scripts.OnLeave(help)
    assert(not GameTooltip.shown)
    help.scripts.OnEnter(help)
    GameTooltip:SetOwner(panel)
    help.scripts.OnLeave(help)
    assert(GameTooltip.shown, "another control owns the tooltip")
    help.scripts.OnEnter(help)
    help.scripts.OnHide(help)
    assert(not GameTooltip.shown)
    local store = { signs = {
        { npc = 6740, all = true, stop = "boat-bootybay-ratchet:a", name = "Innkeeper" },
        { npc = 68, guid = "Creature-0-1-2-3-68-01", stop = "zeppelin-orgrimmar-undercity:a", name = "Guard" },
        { npc = 6086, guid = "Creature-0-1-2-3-6086-01", stop = ns.Routes.Auberdine.west, pier = "west", name = "Sentinel" },
        { npc = 6086, guid = "Creature-0-1-2-3-6086-02", stop = ns.Routes.Auberdine.north, name = "Sentinel" },
        { npc = 6086, guid = "Creature-0-1-2-3-6086-03", stop = ns.Routes.Auberdine.south, name = "Sentinel" },
        { npc = 1, stop = "not-a-stop:a" },
    } }
    for i = 1, 2 do store.signs[#store.signs + 1] = { npc = 100 + i, all = true, stop = "boat-bootybay-ratchet:b" } end
    signs.Init(store)
    assert(#signs.List() == 7 and signs.List()[1].id and signs.List()[2].guid)
    options.Refresh()
    assert(caption("Use < and >") == hint)
    local visible = {}
    for _, label in ipairs(captions) do
        if label.shown and label.text then visible[label.text] = label end
    end
    assert(visible["Innkeeper · every one"] and visible["Guard · this one"])
    assert(visible["Sentinel · north pier"] and visible["Sentinel · south pier"])
    assert(not signs.List()[4].pier and not signs.List()[5].pier)
    local buttons = widgets.Button
    -- Position and preview buttons, five rows of <, >, Remove, then page <, >, Clear all.
    local pier = assert(visible["Sentinel · west pier"])
    buttons[12]:Click() -- Advance the third row to another stop.
    assert(pier.text == "Sentinel · this one" and not signs.List()[3].pier)
    local prev1, next1, remove1 = buttons[5], buttons[6], buttons[7]
    local prevPage, nextPage, clear = buttons[20], buttons[21], buttons[22]
    assert(prevPage.enabled == false and nextPage.enabled == true and clear.enabled == true)
    local before = signs.List()[1].stop
    next1:Click()
    assert(signs.List()[1].stop ~= before)
    prev1:Click()
    assert(signs.List()[1].stop == before)
    nextPage:Click()
    assert(nextPage.enabled == false and prevPage.enabled == true)
    assert(caption("Use < and >") == hint and hint.top < first.top)
    -- Page two holds signs 6 and 7. The first row removes sign 6.
    local sixth = signs.List()[6]
    remove1:Click()
    assert(#signs.List() == 6 and signs.List()[6] ~= sixth)
    clear:Click()
    assert(#signs.List() == 0 and clear.enabled == false)
    assert(caption("Target an NPC") == hint)

    -- Nameplate changes leave the board checkboxes alone. The button and
    -- open tooltip should both show the next action after each click.
    local note = caption("Dockmaster & Captain boards")
    captains.scripts.OnEnter(captains)
    assert(GameTooltip.title == "Captain boards" and lines[#lines]:find("/doclock captains"))
    captains.scripts.OnLeave(captains)
    captains:Click()
    assert(not db.showCaptains and not captains.checked and visibility[#visibility].key == "showCaptains")
    options.Init(db, onResize, onVisibility)
    assert(not captains.checked and dockmasters.checked and #writes == 0)
    assert(options.Change("captains", "on") and captains.checked and db.showCaptains)
    local enable, disable = "Enable friendly NPC nameplates", "Disable friendly NPC nameplates"
    local boardState, changes = db.showDockmasters, #visibility
    plateButton.scripts.OnEnter(plateButton)
    combat = true
    plateButton:Click()
    panel.scripts.OnEvent(panel, "CVAR_UPDATE", "nameplateShowAll")
    assert(#writes == 0 and plateButton.enabled and note.text:find("combat"))
    combat = false
    plateButton:Click()
    assert(#writes == 1 and writes[1][1] == "nameplateShowFriendlyNpcs" and writes[1][2] == "1")
    assert(plateButton.enabled and plateButton.text == disable and GameTooltip.title == disable)
    plateButton.scripts.OnLeave(plateButton)
    panel:Hide()
    assert(friendly == "1" and options.Open() and plateButton.text == disable and #writes == 1)
    plateButton.scripts.OnEnter(plateButton)
    plateButton:Click()
    assert(#writes == 2 and writes[2][1] == "nameplateShowFriendlyNpcs" and writes[2][2] == "0")
    assert(friendly == "0" and plateButton.enabled and plateButton.text == enable and GameTooltip.title == enable)
    assert(db.showDockmasters == boardState and #visibility == changes)
    plateButton.scripts.OnLeave(plateButton)
    -- If the game already applied the action, a delayed event must not
    -- cause the click to undo it.
    friendly = "1"
    plateButton:Click()
    assert(plateButton.text == disable and friendly == "1" and #writes == 2)
    friendly = "0"
    panel.scripts.OnEvent(panel, "CVAR_UPDATE", "nameplateShowFriendlyNPCs")
    assert(plateButton.enabled and plateButton.text == enable and #writes == 2)
    -- A failed or silently ignored write must never display success.
    C_CVar.SetCVar = function() error("restricted") end
    plateButton:Click()
    assert(plateButton.enabled and plateButton.text == enable and note.text:find("WoW"))
    friendly = "1"
    panel.scripts.OnEvent(panel, "CVAR_UPDATE", "nameplateShowFriendlyNPCs")
    C_CVar.SetCVar = noop
    plateButton:Click()
    assert(plateButton.enabled and plateButton.text == disable and note.text:find("WoW"))
    friendly = nil
    panel.scripts.OnEvent(panel, "CVAR_UPDATE")
    assert(not plateButton.enabled and plateButton.text:find("unavailable"))
    -- Older clients can expose only the global CVar functions.
    GetCVar, C_CVar, friendly = C_CVar.GetCVar, nil, "0"
    SetCVar = function(_, value) friendly = value end
    assert(options.Open() and plateButton.enabled)
    plateButton:Click()
    assert(friendly == "1" and plateButton.text == disable)
    plateButton:Click()
    assert(friendly == "0" and plateButton.text == enable)
end
