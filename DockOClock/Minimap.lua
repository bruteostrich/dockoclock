local _, ns = ...
local Launcher = {}
ns.Minimap = Launcher

local button

local function number(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "number"
        and value > -math.huge and value < math.huge
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

-- ElvUI exposes ROUND or SQUARE. Other skins can square individual corners.
local function squareCorner(dx, dy)
    local shape = read(GetMinimapShape)
    if (issecretvalue and issecretvalue(shape)) or type(shape) ~= "string" then return false end
    if shape == "SQUARE" then return true end
    if shape == "ROUND" then return false end
    local side, edge = dx < 0 and "LEFT" or "RIGHT", dy < 0 and "BOTTOM" or "TOP"
    if shape:match("^CORNER%-") then return shape ~= "CORNER-" .. edge .. side end
    if shape:match("^SIDE%-") then return shape ~= "SIDE-" .. side and shape ~= "SIDE-" .. edge end
    return shape == "TRICORNER-" .. edge .. side
end

local function hideTooltip(self)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function showTooltip(self)
    if self.dragging or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Dock O’Clock", 1, 0.82, 0)
    GameTooltip:AddLine("Left-click for departures and arrivals.", 1, 1, 1)
    GameTooltip:AddLine("Right-click for board visibility, size and sound.", 1, 1, 1)
    GameTooltip:AddLine("Drag to move around the minimap.", 0.75, 0.75, 0.75)
    GameTooltip:Show()
end

function Launcher.Init(settings, toggle)
    if button then return true end
    if not Minimap or not Minimap.GetWidth or not Minimap.GetHeight or not CreateFrame then return false end
    settings.minimapAngle = number(settings.minimapAngle) and settings.minimapAngle % 360 or 185
    button = CreateFrame("Button", "DockOClockMinimapButton", Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(24, 24)
    background:SetPoint("CENTER")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- TrackingBorder is decorative. Clip both layers to the watch face,
    -- leaving the rim and hover glow outside the mask.
    local circle = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
    if button.CreateMaskTexture and icon.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture(circle, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        icon:AddMaskTexture(mask)
        background:AddMaskTexture(mask)
    elseif icon.SetMask then
        icon:SetMask(circle)
        background:SetMask(circle)
    else
        -- Keep even the diagonals inside the rim on clients without masks.
        icon:SetSize(16, 16)
        background:SetSize(20, 20)
    end
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)

    -- Intersect the angle with the map's rim in the minimap's own UI units.
    local function place()
        -- Let a minimap button bag manage the icon if it moves it elsewhere.
        if button.GetParent and button:GetParent() ~= Minimap then return end
        local w, h = read(Minimap.GetWidth, Minimap), read(Minimap.GetHeight, Minimap)
        if not number(w) or not number(h) or w <= 0 or h <= 0 then return end
        local angle = math.rad(settings.minimapAngle)
        local dx, dy = math.cos(angle), math.sin(angle)
        local x, y = dx / (w / 2 + 4), dy / (h / 2 + 4)
        local scale = squareCorner(dx, dy) and math.max(math.abs(x), math.abs(y)) or math.sqrt(x*x + y*y)
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", dx / scale, dy / scale)
        local level = read(Minimap.GetFrameLevel, Minimap)
        button:SetFrameLevel((number(level) and level or 1) + 10)
    end
    local function drag()
        local x, y = read(GetCursorPosition)
        local cx, cy = read(Minimap.GetCenter, Minimap)
        local scale = read(Minimap.GetEffectiveScale, Minimap)
        if not number(x) or not number(y) or not number(cx) or not number(cy)
            or not number(scale) or scale <= 0 then return end
        local dx, dy = x / scale - cx, y / scale - cy
        if dx == 0 and dy == 0 then return end
        -- WoW has atan2, Fengari uses the two-argument atan.
        settings.minimapAngle = math.deg((math.atan2 or math.atan)(dy, dx)) % 360
        place()
    end
    button:SetScript("OnEnter", showTooltip)
    button:SetScript("OnLeave", hideTooltip)
    button:SetScript("OnMouseDown", function(self) self.dragged = false end)
    button:SetScript("OnDragStart", function(self)
        self.dragging, self.dragged = true, true
        hideTooltip(self)
        self:SetScript("OnUpdate", drag)
        drag()
    end)
    button:SetScript("OnDragStop", function(self)
        if self.dragging then drag() end
        self.dragging = false
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnHide", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        hideTooltip(self)
    end)
    button:SetScript("OnClick", function(self, key)
        if self.dragged then return end
        hideTooltip(self)
        if key == "LeftButton" then toggle()
        elseif key == "RightButton" then ns.Options.Open() end
    end)
    -- Track changing map size and scale without polling an idle icon.
    if Minimap.HookScript then pcall(Minimap.HookScript, Minimap, "OnSizeChanged", place) end
    button:SetScript("OnEvent", place)
    button:RegisterEvent("PLAYER_ENTERING_WORLD")
    button:RegisterEvent("UI_SCALE_CHANGED")
    button:RegisterEvent("DISPLAY_SIZE_CHANGED")
    place()
    return true
end
