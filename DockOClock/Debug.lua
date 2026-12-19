local addon, ns = ...
local Debug = {}
ns.Debug = Debug

-- Take a snapshot only when requested. Updating the edit box on a timer
-- would move the selection while a player is trying to copy the report.
local panel, output, scroll, title, hint
local buttons, current, snapshot = {}, 1, ""
local WIDTH, HEIGHT = 664, 388

local function header()
    local text = "Dock O’Clock"
    local metadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if metadata then
        local version = metadata(addon, "Version")
        if version then text = text .. " " .. version end
    end
    if GetBuildInfo then
        local version, build = GetBuildInfo()
        if version and build then text = text .. " · WoW " .. version .. "." .. build end
    end
    return text .. " · Server time " .. GetServerTime()
end

local function selectAll()
    output:SetFocus()
    output:SetCursorPosition(0)
    output:HighlightText()
    scroll:SetVerticalScroll(0)
end

local function capture(reports, index)
    current = index
    local all = index == #reports + 1
    local lines = { header() }
    local function write(line)
        lines[#lines + 1] = line
    end
    for i, report in ipairs(reports) do
        if all or i == index then
            write("\n" .. report[1])
            report[2](write)
        end
    end
    title:SetText(all and "All reports" or reports[index][1])
    hint:SetText(all and "Includes your in-game position." or "Click Refresh to take a new reading.")
    for i, button in ipairs(buttons) do
        if i == index then button:LockHighlight() else button:UnlockHighlight() end
    end
    snapshot = table.concat(lines, "\n")
    output:SetText(snapshot)
    selectAll()
end

local function create(reports)
    panel = CreateFrame("Frame", "DockOClockDebugFrame", UIParent)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetPoint("CENTER")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        output:ClearFocus()
    end)
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames + 1] = "DockOClockDebugFrame" end

    local function fill(x, y, w, h, r, g, b)
        local tex = panel:CreateTexture(nil, "BACKGROUND")
        tex:SetPoint("TOPLEFT", x, -y)
        tex:SetSize(w, h)
        tex:SetColorTexture(r, g, b, 1)
    end
    local function label(x, y, text, font)
        local field = panel:CreateFontString(nil, "ARTWORK", font)
        field:SetPoint("TOPLEFT", x, -y)
        field:SetText(text)
        return field
    end
    local function button(x, y, w, name, click)
        local control = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        control:SetSize(w, 26)
        control:SetPoint("TOPLEFT", x, -y)
        control:SetText(name)
        control:SetScript("OnClick", click)
        return control
    end
    local function close() panel:Hide() end

    fill(0, 0, WIDTH, HEIGHT, .45, .36, .21)
    fill(1, 1, WIDTH - 2, HEIGHT - 2, .056, .075, .083)
    fill(1, 48, WIDTH - 2, 1, .31, .26, .17)
    fill(164, 84, 482, 248, .015, .022, .027)
    label(18, 16, "Dock O’Clock  ·  Diagnostics", "GameFontNormalLarge")
    label(20, 62, "Reports", "GameFontNormal")
    title = label(164, 62, "", "GameFontNormal")
    hint = label(353, 63, "", "GameFontHighlightSmall")
    button(WIDTH - 112, 11, 94, "Refresh", function() capture(reports, current) end)
    for i = 1, #reports + 1 do
        local name = reports[i] and reports[i][1] or "All reports"
        local y = reports[i] and 84 + (i - 1) * 34 or 306
        buttons[i] = button(17, y, 129, name, function() capture(reports, i) end)
    end

    scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 174, -94)
    scroll:SetSize(442, 228)
    output = CreateFrame("EditBox", nil, scroll)
    output:SetMultiLine(true)
    output:SetAutoFocus(false)
    output:SetFontObject(GameFontHighlight)
    output:SetWidth(442)
    output:SetMaxLetters(0)
    output:SetScript("OnEscapePressed", close)
    output:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(snapshot)
            selectAll()
        end
    end)
    scroll:SetScrollChild(output)
    label(19, 355, "Ctrl+C to copy   ·   Esc to close", "GameFontHighlight")
    button(435, 346, 108, "Select all", selectAll)
    button(552, 346, 94, "Close", close)
end

function Debug.Open(reports)
    if not panel then create(reports) end
    panel:Show()
    capture(reports, 1)
end
