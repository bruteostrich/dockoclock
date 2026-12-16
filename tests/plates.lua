local ns = ...
-- Keep the mock frame pool separate from any other tests in the same process.
local addon = { Routes = ns.Routes, Display = {
    CreateBillboard = ns.Display.CreateBillboard, HEIGHT = ns.Display.HEIGHT,
} }
function addon.Display.Update(board, destination, state, ...)
    ns.Display.Update(board, destination, state, ...)
    board.frame.destination, board.frame.countdown = destination, state.text
    board.frame.title = board.destination.text
end
function addon.Display.Clear(board)
    ns.Display.Clear(board)
    board.frame.destination, board.frame.countdown, board.frame.title = nil, nil, nil
end
assert(loadfile("DockOClock/Plates.lua"))("DockOClock", addon)
local plates = addon.Plates
local keys = assert(ns.Routes.ByCreature)
local undercity, gromgol = assert(keys[9564]), assert(keys[12136])
assert(undercity ~= gromgol and keys[9558] and keys[9559] and keys[9558] ~= keys[9559])

local frames, world, guids = {}, {}, {}
local function noop() end
local function region()
    return {
        SetPoint = noop, ClearAllPoints = noop, SetAllPoints = noop, SetHeight = noop, SetSize = noop,
        SetColorTexture = noop, SetTexture = noop, SetTexCoord = noop, SetVertexColor = noop,
        Show = noop, Hide = noop, SetJustifyH = noop, SetText = noop, SetFont = noop, SetTextColor = noop,
    }
end
local function makeFrame(_, _, parent)
    local frame = { parent = parent, CreateTexture = region, CreateFontString = region }
    frames[#frames + 1] = frame
    function frame:Hide() self.visible = false end
    function frame:Show() self.visible = true end
    function frame:IsShown() return self.visible end
    function frame:IsVisible() return self.visible and self.parent.visible end
    function frame:SetScript(name, fn)
        assert(name == "OnUpdate")
        self.onUpdate = fn
    end
    function frame:SetParent(p) self.parent = p end
    function frame:EnableMouse(value) self.mouse = value end
    function frame:SetSize(w, h) self.width, self.height = w, h end
    function frame:GetRect()
        if self.parent.noRect then error("restricted position") end
        return 100, (self.parent.y or 300) + self.offset, self.width, self.height
    end
    function frame:GetEffectiveScale() return 1 end
    function frame:ClearAllPoints() self.anchor, self.offset = nil, nil end
    function frame:SetPoint(point, plate, relative, x, y)
        assert(point == "BOTTOM" and relative == "TOP" and x == 0)
        if plate.blockAnchor then error("inaccessible anchor") end
        self.anchor, self.offset = plate, y
    end
    return frame
end

local function guid(id)
    return "Creature-0-AF23-1-3-" .. id .. "-00FF12AB"
end

local function add(unit, id)
    local plate = { unitToken = unit, visible = true, alpha = 1 }
    function plate:IsForbidden() return self.forbidden end
    function plate:IsVisible() return self.visible end
    function plate:GetEffectiveAlpha() return self.alpha end
    world[unit], guids[unit] = plate, guid(id)
    return plate
end

local function displayed(plate)
    for _, frame in ipairs(frames) do
        if frame.visible and frame.anchor == plate then return frame end
    end
end

local function checkReleased(frame)
    assert(not frame.visible and frame.anchor == nil and frame.parent == UIParent)
    assert(not frame.destination and not frame.countdown and not frame.onUpdate)
end

local hiddenGUID = "Creature-0-56-1-3-9564-001"
local mocks = {
    UIParent = {
        GetEffectiveScale = function() return 0.75 end,
        GetHeight = function() return 800 end,
        GetWidth = function() return 1200 end,
    },
    CreateFrame = makeFrame,
    GetTime = function() return 0 end,
    UnitGUID = function(unit)
        if guids[unit] == false then error("restricted identity") end
        return guids[unit]
    end,
    issecretvalue = function(value) return value == hiddenGUID end,
    C_NamePlate = {
        GetNamePlates = function() return world end,
        GetNamePlateForUnit = function(unit) return world[unit] end,
    },
    C_NamePlateManager = {
        IsNamePlateUnitBehindCamera = function(unit) return world[unit].behind end,
    },
}

local function exercise()
    guids.target = guid(9559)
    assert(plates.CreatureID("target") == 9559)
    guids.target = "Creature-0-42-1-1-9559-123-456"
    assert(plates.CreatureID("target") == 9559)
    for _, value in ipairs({ hiddenGUID, "Player-1-9559", "Creature-0-1-2-bad-id-X", false }) do
        guids.target = value
        assert(plates.CreatureID("target") == nil)
    end

    local one, two = "nameplate1", "nameplate2"
    local first, second = add(one, 9564), add(two, 12136)
    function first:GetUnit() return self.unitToken end
    local state = ns.Timing.Evaluate(nil, 0, undercity, 84, 122, true)
    local active = {
        [undercity] = { destination = "Undercity", state = state },
        [gromgol] = { destination = "Grom'gol", state = state },
    }
    add("nameplate3", 9559) -- Mapped, but not at this dock.
    add("nameplate4", 99999)
    plates.Reconcile()
    local shown = plates.Render(active, 18)
    assert(shown[undercity] and shown[gromgol] and #frames == 2)
    local label = assert(displayed(first))
    assert(displayed(second).destination == "Grom'gol")
    assert(label.parent == first and label.mouse == false and label.offset == 18)
    assert(label.destination == "Undercity" and label.countdown == state.text and label.onUpdate)
    active[undercity].state = ns.Timing.Evaluate(nil, 0, undercity)
    plates.Render(active, 26)
    assert(label.offset == 26 and label.countdown == "Waiting for timing")
    assert(displayed(second).countdown == "Arrives in 1:24")

    plates.Removed(one)
    checkReleased(label)
    assert(not plates.Render(active, 18)[undercity])
    plates.Added(one)
    assert(plates.Render(active, 18)[undercity] and #frames == 2)
    guids[one] = guid(99999) -- An unrelated owner reuses this token.
    plates.Added(one)
    checkReleased(label)
    assert(not plates.Render(active, 18)[undercity])
    guids[one] = guid(9564)
    assert(plates.Render(active, 18)[undercity])
    guids[one] = hiddenGUID
    assert(not plates.Render(active, 18)[undercity])
    checkReleased(label)
    guids[one] = guid(9564)

    for key, value in pairs({
        visible = false, behind = true, alpha = 0, forbidden = true, y = 570,
        unitToken = two, blockAnchor = true,
    }) do
        assert(plates.Render(active, 18)[undercity])
        local old = first[key]
        first[key] = value
        shown = plates.Render(active, 19)
        assert(not shown[undercity] and shown[gromgol], "failed to hide billboard for " .. key)
        checkReleased(label)
        first[key] = old
    end
    assert(plates.Render(active, 18)[undercity])
    assert(not next(plates.Render({}, 18)))
    for _, frame in ipairs(frames) do checkReleased(frame) end
    assert(plates.Render(active, 18)[undercity] and #frames == 2)
    plates.Reset()
    assert(not next(plates.Render(active, 18)))
    for _, frame in ipairs(frames) do checkReleased(frame) end

    -- Variants used by different nameplate implementations.
    first.GetUnit, first.unitToken, first.namePlateUnitToken = nil, nil, one
    second.unitToken, second.UnitFrame = nil, { unit = two }
    plates.Reconcile()
    shown = plates.Render(active, 18)
    assert(shown[undercity] and shown[gromgol])
    second.UnitFrame.unit = hiddenGUID
    assert(not plates.Render(active, 18)[gromgol])
    second.UnitFrame = { IsForbidden = function() return true end }
    assert(not plates.Render(active, 18)[gromgol])
    second.UnitFrame = nil
    plates.Added(two)
    assert(plates.Render(active, 18)[gromgol])
    world[two] = nil
    assert(not plates.Render(active, 18)[gromgol])
    plates.Reset()

    -- A late-bound ElvUI name-only frame. The stock child is unused, and
    -- WoW can disallow reading geometry while still allowing SetPoint.
    world = {}
    local token = "nameplate19"
    local grizzlowe = add(token, 9559)
    grizzlowe.unitToken, grizzlowe.noRect = nil, true
    grizzlowe.UnitFrame = { IsForbidden = function() return true end }
    guids[token] = nil
    local bay = { [keys[9559]] = { destination = "Ratchet", state = state } }
    local title = { IsVisible = function() return true end }
    plates.Reconcile()
    assert(not next(plates.Render(bay, 18)))
    grizzlowe.unitFrame = { Name = title, GetAttribute = function(_, attr)
        assert(attr == "unit")
        return "NamePlate19"
    end }
    local id = 9559
    UnitCreatureID = function(unit) assert(unit == token); return id end
    plates.Reconcile()
    assert(plates.Render(bay, 18)[keys[9559]])
    local sign = assert(displayed(title))
    assert(sign.parent == grizzlowe and sign.destination == "Ratchet" and sign.onUpdate)
    assert(plates.Describe(9559, bay):find("attached to nameplate19", 1, true))
    title.blockAnchor = true
    plates.Added("NamePlate19")
    assert(plates.Render(bay, 18)[keys[9559]] and displayed(grizzlowe))
    id = hiddenGUID
    assert(not next(plates.Render(bay, 18)))
    id = 99999
    assert(not next(plates.Render(bay, 18)))
    id = 9559
    assert(plates.Render(bay, 18)[keys[9559]])
    plates.Removed("NamePlate19")
    checkReleased(sign)
    UnitCreatureID = nil
    plates.Reset()

    -- One nameplate at the junction in Auberdine covers three piers. Each
    -- label follows the same ElvUI name, with its own live timing state.
    world = {}
    local thamarian = add(one, 12656)
    thamarian.unitFrame = { unit = one, Name = { IsVisible = function() return true end } }
    local name = thamarian.unitFrame.Name
    local order = assert(ns.Routes.BoardKeys(12656))
    assert(#order == 3 and order[1] == "boat-auberdine-menethil:a"
        and order[2] == "boat-stormwind-auberdine:b" and order[3] == "boat-auberdine-ruttheran:a")
    local hub = {
        [order[1]] = { destination = "Menethil Harbor", state = ns.Timing.Evaluate(nil, 0, order[1]) },
        [order[2]] = { destination = "Stormwind Harbor", state = ns.Timing.Evaluate(nil, 0, order[2], 0, 38, true) },
        [order[3]] = { destination = "Rut'theran Village", state = ns.Timing.Evaluate(nil, 0, order[3], 64, 98, true) },
    }
    local function boards(offset, expected)
        local visible = plates.Render(hub, offset)
        local stack = {}
        for _, frame in ipairs(frames) do
            if frame.visible then
                local position = (frame.offset - offset) / (frame.height + 3) + 1
                assert(position <= expected and not stack[position], "unexpected or overlapping board")
                assert(frame.parent == thamarian and frame.anchor == name and frame.mouse == false)
                stack[position] = frame
            else
                checkReleased(frame)
            end
        end
        local position = 0
        for _, k in ipairs(order) do
            if hub[k] and position < expected then
                position = position + 1
                local board = assert(stack[position])
                assert(visible[k] and board.destination == hub[k].destination and board.countdown == hub[k].state.text)
            else
                assert(not visible[k])
            end
        end
        assert(position == expected)
        return stack
    end
    plates.Reconcile()
    local stack = boards(18, 3)
    assert(#frames == 3 and plates.Describe(12656, hub):find("3/3 boards attached", 1, true))
    for _, frame in ipairs(stack) do assert(frame.onUpdate) end
    assert(boards(26, 3)[2] == stack[2])
    thamarian.y = 370
    assert(boards(26, 2)[1] == stack[1])
    assert(plates.Describe(12656, hub):find("outside screen", 1, true))
    thamarian.y = nil
    assert(not boards(26, 3)[3].onUpdate, "unclipping a board restarted its roll")
    thamarian.behind = true
    boards(18, 0)
    thamarian.behind = false
    for _, frame in ipairs(boards(18, 3)) do assert(not frame.onUpdate, "camera turn replayed a roll") end
    assert(plates.Replay(true))
    for _, frame in ipairs(boards(18, 3)) do assert(frame.title == "DEMO ONLY") end
    assert(plates.Replay(false))
    for _, frame in ipairs(boards(18, 3)) do assert(frame.title ~= "DEMO ONLY" and frame.onUpdate) end
    local middle = hub[order[2]]
    hub[order[2]] = nil
    boards(18, 2)
    hub[order[2]] = middle
    boards(18, 3)

    -- A replacement unit may be added before its predecessor is removed.
    local replacement = add(two, 12656)
    plates.Added(two)
    shown = plates.Render(hub, 18)
    assert(#frames == 3 and shown[order[1]] and shown[order[2]] and shown[order[3]])
    plates.Removed(one)
    shown = plates.Render(hub, 18)
    for _, frame in ipairs(frames) do
        assert(frame.visible and frame.parent == replacement and frame.anchor == replacement)
    end
    -- A recycled nameplate can switch between mapped NPCs without an
    -- explicit Added event while the previous routes remain in range.
    world[one] = nil
    guids[two] = guid(9559)
    hub[keys[9559]] = bay[keys[9559]]
    plates.Reconcile()
    assert(plates.Render(hub, 18)[keys[9559]] and #frames == 3)
    assert(displayed(replacement).destination == "Ratchet")
    guids[two] = guid(12656)
    plates.Reconcile()
    assert(plates.Render(hub, 18)[order[2]] and #frames == 3)
    guids[two] = guid(99999)
    assert(not next(plates.Render(hub, 18)))
    for _, frame in ipairs(frames) do checkReleased(frame) end
    assert(not plates.Replay(true))
    plates.Reset()
end

local saved = {}
for key, value in pairs(mocks) do saved[key], _G[key] = _G[key], value end
local ok, err = pcall(exercise)
for key in pairs(mocks) do _G[key] = saved[key] end
assert(ok, err)
