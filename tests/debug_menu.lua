-- Use the real login and slash handler. Only the WoW widgets are simulated.
local _, loadAddon = ...
local events, panel, scroll, box
local buttons, chat, sends = {}, {}, 0
local target = "Creature-0-1-2-3-12656-000001"
local hidden = {}
function GetBuildInfo() return "1.60.2", "71567", "", 16002 end
function GetServerTime() return 1797350400 end
function GetTime() return 50 end
function GetRealmName() return "TestRealm" end
function UnitFullName() return "PrivateRider", "TestRealm" end
function UnitGUID(unit)
    if unit == "target" then return target end
    if unit == "player" then return "Player-1-01010101" end
end
function UnitPosition() return 6494.53, 801.78, 0, 1 end
function issecretvalue(value) return value == hidden end
function print(text) chat[#chat + 1] = text end
C_Map = { GetBestMapForUnit = function() return 1439 end }
C_AddOns = { GetAddOnMetadata = function(name, field)
    assert(name == "DockOClock" and field == "Version")
    return "test-version"
end }
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function() sends = sends + 1; return 0 end,
}
SlashCmdList, UISpecialFrames = {}, {}
GameFontHighlight, ChatFontNormal = {}, {}

local widget = {}
local function make(kind)
    return setmetatable({kind = kind, visible = true}, {__index = widget})
end
UIParent = make("Frame")
UIParent.w, UIParent.h = 1024, 700
function CreateFrame(kind, name, parent)
    local frame = make(kind)
    frame.parent = parent
    if name then _G[name] = frame end
    if name == "DockOClockDebugFrame" then
        assert(not panel, "debug window must be reused")
        panel = frame
    elseif kind == "EditBox" then box = frame
    elseif kind == "ScrollFrame" then scroll = frame end
    return frame
end
function widget:RegisterEvent(event) if event == "PLAYER_LOGIN" then events = self end end
function widget:SetScript(event, fn) self[event] = fn end
function widget:CreateFontString() return make("FontString") end
function widget:CreateTexture() return make("Texture") end
function widget:SetSize(w,h) self.w, self.h = w,h end
function widget:SetWidth(w) self.w = w end
function widget:SetHeight(h) self.h = h end
function widget:Show()
    self.visible = true
    if self.OnShow then self:OnShow() end
end
function widget:Hide()
    self.visible = false
    if self.OnHide then self:OnHide() end
end
function widget:IsShown() return self.visible end
function widget:SetText(value)
    self.text, self.selected = value, false
    if self.kind == "Button" then buttons[value] = self end
    if self.OnTextChanged then self:OnTextChanged(false) end
end
function widget:LockHighlight() self.active = true end
function widget:UnlockHighlight() self.active = false end
function widget:SetMultiLine(v) self.multiline = v end
function widget:SetFocus() self.focus = true end
function widget:ClearFocus() self.focus = false end
function widget:HighlightText() self.selected = true end
function widget:SetScrollChild(child) self.child = child end
function widget:SetVerticalScroll(offset) self.offset = offset end
for _, name in ipairs({"UnregisterEvent", "SetFrameStrata", "SetPoint",
    "SetMovable", "EnableMouse", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
    "SetClampedToScreen", "SetColorTexture", "SetAutoFocus", "SetFontObject",
    "SetCursorPosition", "SetMaxLetters"}) do
    widget[name] = function() end
end

local ns = loadAddon()
events:OnEvent("PLAYER_LOGIN")
local command = SlashCmdList.DOCKOCLOCK
assert(SLASH_DOCKOCLOCK1 == "/doclock" and SLASH_DOCKOCLOCK2 == "/docklock")
assert(not panel and not box and ns.Sync.Enabled())
ns.SharingStats.Count("GUILD", "requests")
local stats = DockOClockDB.sharingStats
local function click(label)
    local button = assert(buttons[label], "Missing debug button " .. label)
    button:OnClick()
end
local function contains(fragment)
    assert(box.text:find(fragment, 1, true), "Missing " .. fragment .. " from " .. box.text)
end
command("debug")
assert(panel:IsShown() and box.multiline and scroll.child == box and box.focus and box.selected)
assert(buttons.Target.active and UISpecialFrames[1] == "DockOClockDebugFrame")
contains("test-version")
contains("WoW 1.60.2.71567")
contains("12656")
contains("boat-stormwind-auberdine")
assert(not box.text:find(target, 1, true))

-- Changing the target must not replace an active text selection mid-copy.
local captured = box.text
box.text = "accidental edit"
box:OnTextChanged(true)
assert(box.text == captured)
target = "Creature-0-1-2-3-276316-000002"
box.selected, box.focus = false, false
click("Select all")
assert(box.selected and box.focus and box.text == captured)
click("Refresh")
contains("276316")
contains("boat-southshore-auberdine")
target = hidden
click("Target")
contains("NPC unavailable")
target = nil
click("Target")
contains("NPC unavailable")

click("Calibration")
assert(buttons.Calibration.active and not buttons.Target.active)
contains("No calibration samples")
local id = "path-11616"
local stamp = (GetServerTime() - 11) * 1000.0 - ns.Paths[id].stops[1].departure
assert(ns.Ledger.Observe(id, stamp))
local observation = ns.Ledger.Get(id)
click("Refresh")
contains("Stormwind Harbor")
contains("1 sample")
click("Tram")
contains("Deeprun Tram")
click("Signs")
contains("No signs")
local position = UnitPosition
function UnitPosition() return hidden, hidden, hidden, hidden end
click("Position")
contains("position unavailable")
UnitPosition = position
click("Refresh")
contains("6494")
click("Sharing")
contains("Accepted player timings")
contains("requests in 1")
click("All reports")
for _, s in ipairs({"NPC unavailable", "Stormwind Harbor", "Accepted player timings", "Deeprun Tram", "No signs", "6494"}) do
    contains(s)
end
for _, s in ipairs({"PrivateRider", "Player-1-", "Creature-0-", "|cff"}) do
    assert(not box.text:find(s, 1, true))
end
assert(#chat == 0 and sends == 0 and box.focus and box.selected and scroll.offset == 0)
assert(stats == DockOClockDB.sharingStats and stats.channels.GUILD.requests == 1)
assert(ns.Sync.Enabled() and ns.Ledger.Get(id) == observation)
box:OnEscapePressed()
assert(not panel:IsShown() and not box.focus)
command("debug")
assert(panel:IsShown() and box.focus and buttons.Target.active and #UISpecialFrames == 1)
click("Close")
assert(not panel:IsShown() and not box.focus)
command("debug chat")
assert(not panel:IsShown() and #chat == 1 and chat[1]:find("NPC unavailable", 1, true))
