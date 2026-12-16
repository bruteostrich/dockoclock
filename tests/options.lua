local ns = ...
local options, audio = ns.Options, ns.Audio
local widgets, sounds, stopped = {}, {}, {}
local now, panel, opened, combat = 0
local db = { sound = "board", volume = 0/0, billboardScale = 0/0 }
local resized = 0
local function onResize()
    resized = resized + 1
end
UIParent = {}
function GetTime() return now end
function InCombatLockdown() return combat end
function PlaySoundFile(path, channel)
    assert(channel == "SFX")
    sounds[#sounds+1] = path:match("Media\\(.+)$")
    return true, #sounds
end
function StopSound(id) stopped[id] = true end

local function noop() end
local function widget(kind)
    local control = {
        kind = kind, scripts = {}, SetSize = noop, SetHeight = noop,
        SetJustifyH = noop, SetHitRectInsets = noop, SetOrientation = noop,
    }
    function control:SetPoint(point, relative, anchor)
        if point == "LEFT" and anchor == "RIGHT" and relative.kind == "Slider" then
            relative.readout = self
        end
    end
    function control:SetScript(event, cb) self.scripts[event] = cb end
    function control:SetEnabled(enabled) self.enabled = enabled end
    function control:SetChecked(checked) self.checked = checked end
    function control:GetChecked() return self.checked end
    function control:SetText(text) self.text = text end
    function control:CreateFontString() return widget("FontString") end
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
    if kind == "Frame" then
        assert(parent == UIParent and not panel)
        panel = item
    else
        assert(parent == panel)
        widgets[kind] = widgets[kind] or {}
        table.insert(widgets[kind], item)
    end
    return item
end

-- Board and sound preferences work even if Blizzard's settings UI loads later.
options.Init(db, onResize)
assert(db.sound == "board" and not db.tick and db.volume == 100 and db.tickEvery == 1)
assert(db.stationScale == 100 and db.billboardScale == 100 and resized == 0)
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
local master, tick, five = widgets.CheckButton[1], widgets.CheckButton[2], widgets.CheckButton[3]
local station, billboard, slider = widgets.Slider[1], widgets.Slider[2], widgets.Slider[3]
assert(#widgets.Slider == 3 and slider.low == 0 and slider.high == 100 and slider.step == 10)
for _, size in ipairs({station, billboard}) do
    assert(size.low == 50 and size.high == 150 and size.step == 5)
end
assert(station.value == 125 and station.readout.text == "125%" and billboard.value == 100)
assert(resized == 1)
billboard:SetValue(80)
assert(db.billboardScale == 80 and billboard.readout.text == "80%" and db.stationScale == 125)
assert(options.Change("billboard", "81") and resized == 2 and billboard.value == 80)
station:SetValue(150)
assert(resized == 3 and db.stationScale == 150 and db.billboardScale == 80 and #sounds == 0)
local rollTest, tickTest = widgets.Button[1], widgets.Button[2]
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
assert(stopped[5])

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
assert(resized == 4 and station.value == 150 and billboard.value == 50 and #widgets.Slider == 3)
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
db.stationScale, db.billboardScale = 30, 111
options.Init(db)
assert(db.tickEvery == 1 and not five.checked)
assert(station.value == 100 and billboard.value == 110)
assert(options.Change("station", "105") and station.value == 105 and resized == 4)

-- The signs list pages, steps a sign's stop and removes signs.
do
    local signs = ns.Signs
    local store = { signs = {
        { npc = 6740, stop = "boat-bootybay-ratchet:a", name = "Innkeeper" },
        { npc = 68, guid = "Creature-0-1-2-3-68-01", stop = "zeppelin-orgrimmar-undercity:a", name = "Guard" },
        { npc = 1, stop = "not-a-stop:a" },
    } }
    for i = 1, 5 do store.signs[#store.signs + 1] = { npc = 100 + i, stop = "boat-bootybay-ratchet:b" } end
    signs.Init(store)
    assert(#signs.List() == 7 and signs.List()[1].id and signs.List()[2].guid)
    options.Refresh()
    local buttons = widgets.Button
    -- Test roll, test tick, then five rows of <, >, Remove, then page <, >, Clear all.
    local prev1, next1, remove1 = buttons[3], buttons[4], buttons[5]
    local prevPage, nextPage, clear = buttons[18], buttons[19], buttons[20]
    assert(prevPage.enabled == false and nextPage.enabled == true and clear.enabled == true)
    local before = signs.List()[1].stop
    next1:Click()
    assert(signs.List()[1].stop ~= before)
    prev1:Click()
    assert(signs.List()[1].stop == before)
    nextPage:Click()
    assert(nextPage.enabled == false and prevPage.enabled == true)
    -- Page two holds signs 6 and 7. The first row removes sign 6.
    local sixth = signs.List()[6]
    remove1:Click()
    assert(#signs.List() == 6 and signs.List()[6] ~= sixth)
    clear:Click()
    assert(#signs.List() == 0 and clear.enabled == false)
end
