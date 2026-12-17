local addon, ns = ...
local Plane = {}
ns.Plane = Plane

local WIDTH, HEIGHT = ns.Display.WIDTH, ns.Display.HEIGHT
local CABINET = "Interface\\AddOns\\" .. addon .. "\\Media\\Cabinet.tga"
local COLS, ROWS = 8, 3

local function create()
    local label = ns.Display.CreateBillboard(UIParent, true)
    local frame = label.frame
    if frame.SetFrameStrata then frame:SetFrameStrata("BACKGROUND") end
    label.rows = { label.destination, label.status, label.clock }
    label.tiles = {}
    -- The client interpolates texture coordinates inside two triangles.
    -- Short tiles keep the cabinet slots aligned with the projected flaps
    -- even when one end of the sign is much closer than the other.
    for j = 0, ROWS - 1 do
        for i = 0, COLS - 1 do
            local tex = frame:CreateTexture(nil, "BACKGROUND")
            if not tex.SetVertexOffset then return nil, "SetVertexOffset unavailable" end
            tex:SetTexture(CABINET)
            tex:SetTexCoord(i/COLS, (i+1)/COLS, j/ROWS, (j+1)/ROWS)
            if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
            if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
            local x, y = i*WIDTH/COLS, j*HEIGHT/ROWS
            tex:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
            tex:SetSize(WIDTH/COLS, HEIGHT/ROWS)
            label.tiles[#label.tiles + 1] = { texture = tex, x = x, y = y }
        end
    end
    return label
end

function Plane.Create()
    if not UIParent or not CreateFrame then return nil, "UI unavailable" end
    local ok, label, reason = pcall(create)
    if not ok then return nil, "cannot create projected sign" end
    return label, reason
end

local function coordinate(v)
    return not (issecretvalue and issecretvalue(v)) and type(v) == "number"
        and v > -math.huge and v < math.huge
end

local function point(project, x, y)
    local sx, sy = project(x, y)
    if not coordinate(sx) or not coordinate(sy) then error("invalid projection") end
    return sx, sy
end

-- The unwarped texture starts at (originX + x, originY - y). Model-space
-- y grows down from the top of the cabinet, but UIParent's y grows up.
local function vertex(label, project, texture, index, x, y)
    local sx, sy = point(project, x, y)
    texture:SetVertexOffset(index, sx - label.originX - x, sy - label.originY + y)
end

local function warp(label, project, texture, x, y, w, h)
    vertex(label, project, texture, 1, x,     y)     -- upper left
    vertex(label, project, texture, 2, x,     y + h) -- lower left
    vertex(label, project, texture, 3, x + w, y)     -- upper right
    vertex(label, project, texture, 4, x + w, y + h) -- lower right
end

-- A stationary camera needs only four point samples and any turning
-- flaps. Reuse all the other offsets until the view or row layout changes.
local function layoutChanged(label, project)
    local x1, y1 = point(project, 0, 0)
    local x2, y2 = point(project, 0, HEIGHT)
    local x3, y3 = point(project, WIDTH, 0)
    local x4, y4 = point(project, WIDTH, HEIGHT)
    if not label.needsLayout and label.originX == x1 and label.originY == y1
        and label.x2 == x2 and label.y2 == y2 and label.x3 == x3 and label.y3 == y3
        and label.x4 == x4 and label.y4 == y4 then return false end
    if label.originX ~= x1 or label.originY ~= y1 then
        label.frame:ClearAllPoints()
        label.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x1, y1)
        label.originX, label.originY = x1, y1
    end
    label.x2, label.y2, label.x3, label.y3, label.x4, label.y4 = x2, y2, x3, y3, x4, y4
    return true
end

local function draw(label, project)
    if UIParent.IsVisible then
        local visible = UIParent:IsVisible()
        if (issecretvalue and issecretvalue(visible)) or not visible then return false, "UI hidden" end
    end
    if not label.destination.text then return false, "empty sign" end
    if label.running then label.advance() end
    if layoutChanged(label, project) then
        for _, tile in ipairs(label.tiles) do
            warp(label, project, tile.texture, tile.x, tile.y, WIDTH/COLS, HEIGHT/ROWS)
        end
        for _, row in ipairs(label.rows) do
            for i = 1, #row.text do
                local cell = row[i]
                warp(label, project, cell.top, cell.x, cell.y, cell.width, cell.half)
                warp(label, project, cell.bottom, cell.x, cell.y + cell.half, cell.width, cell.half)
            end
        end
        label.needsLayout = nil
    end
    for cell in pairs(label.active) do
        if cell.upper ~= nil then
            local y = cell.y + cell.half - (cell.upper and cell.movingHeight or 0)
            warp(label, project, cell.moving, cell.x, y, cell.width, cell.movingHeight)
        end
    end
    label.frame:Show()
    return true
end

function Plane.Draw(label, project)
    if not label then return false, "no projected sign" end
    local ok, shown, reason = pcall(draw, label, project)
    if ok and shown then return true end
    -- A failed vertex update can leave a partially warped sign. Never
    -- display that geometry, even if the next camera sample is identical.
    label.needsLayout = true
    label.frame:Hide()
    ns.Audio.Stop(label)
    return false, ok and reason or "projection or vertex update failed"
end

function Plane.Clear(label)
    if not label then return end
    label.frame:Hide()
    ns.Display.Clear(label)
end
