local _, ns = ...
local Options = {}
ns.Options = Options
local db, category, refresh, sizeChanged
local MIN_SIZE, MAX_SIZE, SIZE_STEP = 50, 150, 5
local SIGN_ROWS, SIGN_TOP, SIGN_PITCH = 5, 500, 28

local function sizePercent(value)
    if type(value) == "number" and value >= MIN_SIZE and value <= MAX_SIZE then
        return math.floor(value / SIZE_STEP + 0.5) * SIZE_STEP
    end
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
    if cmd == "station" or cmd == "billboard" then
        local value = sizePercent(tonumber(arg))
        if not value then return false end
        local key = cmd .. "Scale"
        local changed = db[key] ~= value
        db[key] = value
        if refresh then refresh() end
        if changed and sizeChanged then sizeChanged() end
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

local function build(panel)
    local syncing = false
    local function text(y, caption, font)
        local label = panel:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
        label:SetPoint("TOPLEFT", 20, -y)
        label:SetPoint("TOPRIGHT", -20, -y)
        label:SetJustifyH("LEFT")
        label:SetText(caption)
        return label
    end
    local function checkbox(key, y, caption, interval)
        local check = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", interval and 40 or 16, -y)
        check:SetSize(28, 28)
        check:SetHitRectInsets(0, -190, 0, 0)
        local label = check:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        label:SetPoint("LEFT", check, "RIGHT", 4, 0)
        label:SetText(caption)
        check:SetScript("OnClick", function(self)
            if interval then
                Options.Change(key, self:GetChecked() and "5" or "1")
            else
                Options.Change(key, self:GetChecked() and "on" or "off")
            end
        end)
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
        local control = action(x, 398, 124, caption, function() ns.Audio.Preview(kind) end)
        control:SetHeight(26)
        return control
    end
    local function slider(name, key, caption, y, minimum, maximum, step, lowText, highText)
        text(y - 22, caption, "GameFontNormal")
        local control = CreateFrame("Slider", name, panel, "UISliderTemplate")
        control:SetOrientation("HORIZONTAL")
        control:SetPoint("TOPLEFT", 22, -y)
        control:SetPoint("TOPRIGHT", -86, -y)
        control:SetHeight(18)
        control:SetMinMaxValues(minimum, maximum)
        control:SetValueStep(step)
        control:SetObeyStepOnDrag(true)
        local value = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        value:SetPoint("LEFT", control, "RIGHT", 16, 0)
        local low = control:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        low:SetPoint("TOPLEFT", control, "BOTTOMLEFT", 0, -4)
        low:SetText(lowText or minimum .. "%")
        local high = control:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        high:SetPoint("TOPRIGHT", control, "BOTTOMRIGHT", 0, -4)
        high:SetText(highText or maximum .. "%")
        control:SetScript("OnValueChanged", function(_, level)
            if not syncing then Options.Change(key, level) end
        end)
        return function(percent)
            control:SetValue(percent)
            value:SetText(percent .. "%")
        end
    end

    text(18, "Dock O’Clock", "GameFontNormalLarge")
    text(44, "Board sizes and sound preferences are saved for this character.")
    local station = slider("DockOClockStationScaleSlider", "station", "Station board size", 96,
        MIN_SIZE, MAX_SIZE, SIZE_STEP)
    local billboard = slider("DockOClockBillboardScaleSlider", "billboard", "Overhead board size", 170,
        MIN_SIZE, MAX_SIZE, SIZE_STEP)
    local master = checkbox("sound", 220, "Play board sounds")
    local tick = checkbox("tick", 250, "Play countdown ticks")
    local five = checkbox("tick", 280, "Only tick on 5 and 0", true)
    local volume = slider("DockOClockVolumeSlider", "volume", "Board volume", 344,
        0, 100, 10, "Silent", "Full")
    local rollTest = button(20, "Test roll", "opening")
    local tickTest = button(154, "Test tick", "tick")
    local hint = text(436, "")

    -- Signs: boards the player put over NPCs with /doclock sign. Each row
    -- steps through stops or removes its sign. Five rows to a page.
    local signs = ns.Signs
    local page = 1
    local signTitle = text(470, "Signs", "GameFontNormal")
    local signHint = text(SIGN_TOP + SIGN_ROWS * SIGN_PITCH + 6,
        "Target any NPC and type /doclock sign <stop> to add one. /doclock stops lists the stops.",
        "GameFontHighlightSmall")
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
    local prevPage = action(400, 466, 28, "<", function()
        page = page - 1
        refresh()
    end)
    local nextPage = action(432, 466, 28, ">", function()
        page = page + 1
        refresh()
    end)
    local clear = action(564, 466, 80, "Clear all", function()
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
                local who = (sign.name or ("NPC " .. sign.npc)) .. (sign.guid and " · this one" or "")
                if sign.zone then who = who .. " · " .. sign.zone end
                r.who:SetText(who)
                r.stop:SetText(signs.StopText(sign.stop))
            end
        end
        if #list == 0 then
            signRows[1].who:Show()
            signRows[1].who:SetText("No signs yet.")
        end
        signHint:SetText(#list == 0
            and "Target any NPC and type /doclock sign <stop> to add one. /doclock stops lists the stops."
            or "Use < and > to change a sign's stop. Signs are saved for this character.")
    end

    refresh = function()
        syncing = true
        local enabled = db.sound ~= "off"
        local audible = enabled and db.volume > 0
        master:SetChecked(enabled)
        tick:SetChecked(db.tick)
        five:SetChecked(db.tickEvery == 5)
        five:SetEnabled(audible and db.tick)
        station(db.stationScale)
        billboard(db.billboardScale)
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
    panel:SetScript("OnShow", refresh)
    panel:SetScript("OnHide", function() ns.Audio.Preview(nil) end)
    refresh()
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

function Options.Init(settings, onSizeChanged)
    db, sizeChanged = settings, onSizeChanged
    db.stationScale = sizePercent(db.stationScale) or 100
    db.billboardScale = sizePercent(db.billboardScale) or 100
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
