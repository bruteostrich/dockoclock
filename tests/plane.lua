local ns = ...
local plane = ns.Plane
local now, textures, offsets, supported = 0, {}, 0, false
local secret = {}
function issecretvalue(v) return v == secret end
function GetTime() return now end
UIParent = { visible = true }
function UIParent:IsVisible() return self.visible end

function CreateFrame(_, _, parent)
    assert(parent == UIParent)
    local frame = {}
    function frame:EnableMouse(value) assert(not value) end
    function frame:Hide() self.shown = false end
    function frame:Show() self.shown = true end
    function frame:SetSize(w, h) assert(w == 244 and h == 76) end
    function frame:SetScript(_, fn) assert(not fn, "animation has two update loops") end
    function frame:ClearAllPoints() self.x, self.y = nil, nil end
    function frame:SetPoint(a, relative, b, x, y)
        assert(a == "TOPLEFT" and relative == UIParent and b == "BOTTOMLEFT")
        self.x, self.y = x, y
    end
    function frame:CreateTexture(_, layer)
        local tex = { layer = layer, shown = true, offsets = {} }
        textures[#textures + 1] = tex
        function tex:Hide() self.shown = false end
        function tex:Show() self.shown = true end
        function tex:SetTexture(path) self.path = path end
        function tex:SetTexCoord(l, r, t, b) self.uv = { l, r, t, b } end
        function tex:SetVertexColor() end
        function tex:SetSize(w, h) self.width, self.height = w, h end
        function tex:ClearAllPoints() self.anchor = nil end
        function tex:SetPoint(a, relative, b, x, y)
            self.anchor, self.relative, self.x, self.y = a, relative, x, -y
        end
        if supported then
            function tex:SetVertexOffset(index, x, y)
                if self.blocked then error("restricted") end
                self.offsets[index] = { x, y }
                offsets = offsets + 1
            end
        end
        return tex
    end
    return frame
end

local missing, reason = plane.Create()
assert(not missing and reason:find("SetVertexOffset"))
textures, supported = {}, true
local label = assert(plane.Create())
local frame = label.frame
local slope, pan = 0.002, 0
local function project(x, y)
    local d = 1 + x*slope + y*.0006
    return 180 + pan + (x + .06*y)/d, 450 + (.20*x - y)/d
end
local function close(a, b) assert(math.abs(a-b) < .00001) end
local function check(t)
    -- Recover the unwarped rectangle from the anchors, including a folding
    -- half-flap attached at its hinge rather than at the cabinet origin.
    local x, y, w, h = t.x, t.y, t.width, t.height
    if t.relative ~= frame then
        assert(t.relative.layer == "ARTWORK" and t.layer == "OVERLAY")
        x, y = t.relative.x, t.relative.y - (t.anchor == "BOTTOM" and h or 0)
    end
    if t.layer == "BACKGROUND" then
        assert(t.path:find("Cabinet.tga", 1, true))
        close(t.uv[1]*244, x); close(t.uv[2]*244, x+w)
        close(t.uv[3]*76, y); close(t.uv[4]*76, y+h)
    end
    for i = 1, 4 do
        local u, v = x + (i > 2 and w or 0), y + (i%2 == 0 and h or 0)
        local sx, sy = project(u, v)
        close(frame.x + u + t.offsets[i][1], sx)
        close(frame.y - v + t.offsets[i][2], sy)
    end
end
local function draw(time)
    now = time
    assert(plane.Draw(label, project))
    assert(frame.shown)
    for _, t in ipairs(textures) do if t.shown then check(t) end end
end
local function update(destination, seconds, returning)
    ns.Display.Update(label, destination, { seconds = seconds, phase = "waiting" }, returning)
end

update("Ratchet", 62)
draw(.060)
local flap = label.destination[2].moving
assert(flap.shown and flap.anchor == "BOTTOM")
draw(.096)
assert(flap.shown and flap.anchor == "TOP")
draw(2.8)
assert(not flap.shown and not label.running)
local writes, count = offsets, #textures
draw(2.9)
assert(offsets == writes and #textures == count, "stationary sign was rebuilt")
slope = -.001
draw(3) -- top left unchanged, nearer and farther ends swapped
pan = 41
draw(3.1)
update("Ratchet", 61)
draw(3.16)
assert(label.clock[5].moving.shown)
draw(3.3)
assert(not label.clock[5].moving.shown)
update("Steamwheedle Port", 60, true)
draw(4)
assert(label.destination[17].top.shown)
update("Ratchet", 59, true)
draw(5)
assert(not label.destination[17].top.shown)

-- A partial failure must never leave the old board or half its cells shown.
pan = 50
flap = label.clock[5].bottom
flap.blocked = true
assert(not plane.Draw(label, project) and not frame.shown)
flap.blocked = nil
draw(6)
UIParent.visible = false
assert(not plane.Draw(label, project) and not frame.shown)
UIParent.visible = true
for _, value in ipairs({ secret, 0/0, math.huge }) do
    draw(7)
    assert(not plane.Draw(label, function() return value, 1 end) and not frame.shown)
end
update("Ratchet", 58)
draw(7.05)
plane.Clear(label)
assert(not frame.shown and not label.running and not next(label.active))
assert(not plane.Draw(label, project))
update("Ratchet", 57, true)
draw(8)
