local ns = ...
local button, resized, shape, px, py
local masks = "texture"
local circle = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local frames, departures, settings = 0, 0, 0
local function toggle() departures = departures + 1 end
function ns.Options.Open() settings = settings + 1 end
local function near(a, b) assert(math.abs(a - b) < 0.001, tostring(a) .. " vs " .. tostring(b)) end
local function noop() end
function CreateFrame(kind, name, parent)
    assert(kind == "Button" and name == "DockOClockMinimapButton" and parent == Minimap)
    frames = frames + 1
    button = { SetFrameStrata = noop, SetClampedToScreen = noop, ClearAllPoints = noop }
    function button:SetSize(w, h) assert(w == 32 and h == 32) end
    button.parent = parent
    function button:GetParent() return self.parent end
    function button:SetFrameLevel(level) self.level = level end
    function button:RegisterForClicks(a, b) assert(a == "LeftButtonUp" and b == "RightButtonUp") end
    function button:RegisterForDrag(key) assert(key == "LeftButton") end
    function button:SetHighlightTexture(path) self.highlight = path end
    if masks == "texture" then
        function button:CreateMaskTexture()
            local mask = {}
            function mask:SetAllPoints(owner) self.owner = owner end
            function mask:SetTexture(path, h, v)
                assert(h == "CLAMPTOBLACKADDITIVE" and v == h)
                self.path = path
            end
            return mask
        end
    end
    function button:CreateTexture(_, layer)
        local texture = { SetTexCoord = noop }
        button[layer] = texture
        function texture:SetPoint(point) self.point = point end
        function texture:SetSize(w, h) self.width, self.height = w, h end
        function texture:SetTexture(path) self.path = path end
        if masks == "texture" then
            function texture:AddMaskTexture(mask) self.mask = mask end
        elseif masks == "legacy" then
            function texture:SetMask(path) self.mask = path end
        end
        return texture
    end
    function button:SetPoint(point, relative, other, x, y)
        assert(point == "CENTER" and relative == Minimap and other == "CENTER")
        self.x, self.y = x, y
    end
    function button:SetScript(script, fn) self[script] = fn end
    function button:RegisterEvent(event) self[event] = true end
    return button
end

-- Partial UI clients must still reach the rest of login.
local db = { minimapAngle = 405 }
assert(not ns.Minimap.Init(db, toggle))
Minimap = {}
assert(not ns.Minimap.Init(db, toggle) and frames == 0)
function Minimap:GetWidth() return self.width or 180 end
function Minimap:GetHeight() return self.height or 180 end
function Minimap:GetFrameLevel() return 5 end
function Minimap:GetEffectiveScale() return 0.75 end
function Minimap:GetCenter() return 1000, 600 end
function Minimap:HookScript(script, fn) assert(script == "OnSizeChanged"); resized = fn end
function GetCursorPosition() return px, py end
assert(ns.Minimap.Init(db, toggle) and ns.Minimap.Init(db, toggle))
assert(frames == 1 and db.minimapAngle == 45 and button.level > 5)
local face, backing, rim = button.ARTWORK, button.BACKGROUND, button.OVERLAY
assert(face.path:find("PocketWatch") and rim.path:find("TrackingBorder") and button.highlight)
assert(face.point == "CENTER" and face.width == 22 and face.height == 22)
assert(face.mask.path == circle and face.mask.owner == face)
assert(backing.mask == face.mask and not rim.mask)
near(button.x, 94 / math.sqrt(2))
near(button.y, button.x)
assert(not button.OnUpdate and button.PLAYER_ENTERING_WORLD and button.UI_SCALE_CHANGED)

-- A map skin may be loaded after the launcher and resized during play.
function GetMinimapShape() return shape end
shape = "SQUARE"
button:OnEvent("PLAYER_ENTERING_WORLD")
near(button.x, 94)
near(button.y, 94)
Minimap.width, Minimap.height = 240, 160
resized()
near(button.x, 84)
near(button.y, 84)

GameTooltip = { lines = {} }
function GameTooltip:SetOwner(owner) self.owner = owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
function GameTooltip:SetText(text) self.title = text end
function GameTooltip:AddLine(text) self.lines[#self.lines+1] = text end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.shown = false end
button:OnEnter()
assert(GameTooltip.shown and GameTooltip.title == "Dock O’Clock" and #GameTooltip.lines == 3)
GameTooltip:SetOwner(Minimap)
button:OnLeave()
assert(GameTooltip.shown, "must leave other tooltips alone")
button:OnEnter()
button:OnClick("LeftButton")
assert(not GameTooltip.shown and departures == 1 and settings == 0)
button:OnClick("RightButton")
assert(settings == 1 and departures == 1)

-- Drag through two quadrants on a scaled minimap. A release following a
-- drag cannot open the board. Restricted cursor readings preserve position.
button:OnMouseDown()
px, py = 750, 375
button:OnDragStart()
near(db.minimapAngle, 270)
near(button.x, 0)
near(button.y, -84)
px, py = 675, 450
button:OnUpdate()
near(db.minimapAngle, 180)
near(button.x, -124)
near(button.y, 0)
function issecretvalue(v) return v == -123 end
px = -123
button:OnDragStop()
near(db.minimapAngle, 180)
button:OnClick("LeftButton")
assert(not button.OnUpdate and departures == 1)
button:OnMouseDown()
button:OnClick("LeftButton")
assert(departures == 2)

-- Reloading restores the saved position even after a minimap shape change.
shape = "ROUND"
masks = "legacy"
assert(loadfile("DockOClock/Minimap.lua"))("DockOClock", ns)
assert(ns.Minimap.Init(db, toggle))
assert(button.ARTWORK.mask == circle and button.BACKGROUND.mask == circle and not button.OVERLAY.mask)
near(button.x, -124)
near(button.y, 0)
button:OnDragStart()
button:OnHide()
assert(not button.OnUpdate and not button.dragging)
button.parent = {}
Minimap.width = 400
resized()
near(button.x, -124)
masks = nil
assert(loadfile("DockOClock/Minimap.lua"))("DockOClock", ns)
local fresh = { minimapAngle = 0/0 }
assert(ns.Minimap.Init(fresh, toggle) and fresh.minimapAngle == 185)
assert(button.ARTWORK.width == 16 and button.ARTWORK.height == 16 and button.BACKGROUND.width == 20)
