local ns = ...
local display, evaluate = ns.Display, ns.Timing.Evaluate
local now, frame, sounds, textures = 0, nil, {}, {}
local atlas = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:-~.'?/"
function GetTime() return now end
function PlaySoundFile(path, channel)
    assert(channel == "SFX")
    sounds[#sounds+1] = path:match("Media\\(%w+)%.ogg$")
    return true, #sounds
end
function StopSound() return true end
function CreateFrame(_, _, plate)
    assert(plate and not frame)
    frame = {}
    function frame:SetScript(event, callback)
        assert(event == "OnUpdate")
        self.update = callback
    end
    function frame:Hide() end
    function frame:SetSize(w,h) assert(w == 244 and h == 76) end
    function frame:EnableMouse(value) assert(not value) end
    function frame:CreateTexture(_, layer)
        local tex = { layer = layer }
        textures[#textures+1] = tex
        function tex:SetTexture(path) self.path = path end
        function tex:SetAllPoints() end
        function tex:SetSize(w,h) assert(w > 0 and h > 0); self.w, self.h = w,h end
        function tex:SetPoint(_, _, _, x,y) self.x, self.y = x,y end
        function tex:ClearAllPoints() end
        function tex:Show() self.shown = true end
        function tex:Hide() self.shown = false end
        function tex:SetVertexColor(r,g,b) self.r, self.g, self.b = r,g,b end
        function tex:SetColorTexture(r,g,b,a) self:SetVertexColor(r,g,b); self.a = a end
        function tex:SetTexCoord(l,r,t,b)
            assert(l > 0 and t > 0 and r < 1 and b < 1)
            assert((r-l)*512 == 60 and (b-t)*512 == 30)
            local col, row = math.floor(l*8), math.floor(t*8)
            local idx = 8*row + col + 1
            assert(idx <= #atlas)
            self.glyph = atlas:sub(idx,idx)
            self.upper = (t*512)%64 == 2
        end
        return tex
    end
    return frame
end

local label = display.CreateBillboard({})
local function run(t)
    local elapsed = t-now
    now = t
    if frame.update then frame:update(elapsed) end
end
local function show(dest,a,d,age,estimated)
    local state = evaluate(label.previous,now,dest,a,d,true,1,"route",age,estimated)
    label.previous = state
    display.Update(label,dest,state)
end
-- Read the actual UV coordinates back as glyphs on both sides of the hinge.
local function read(row, x, width)
    local text, edge = "", x
    for _,cell in ipairs(row) do
        local top, bottom = cell.top, cell.bottom
        if top.shown then
            assert(top.x >= edge-0.001 and top.x == bottom.x and top.y-top.h == bottom.y)
            assert(top.upper and not bottom.upper and bottom.shown and not cell.moving.shown)
            assert(top.glyph == bottom.glyph and top.path:find("Media\\Flaps.tga",1,true))
            text, edge = text .. top.glyph, top.x + top.w
        else
            assert(not bottom.shown and not cell.moving.shown)
        end
    end
    assert(math.abs(edge-x-width) < 0.001, "wrong board width")
    return text
end
local function clock() return read(label.clock,156,78) end
local function status() return read(label.status,10,138) end
local function title() return read(label.destination,10,224) end

show("Ratchet",62,100)
assert(textures[1].path:find("Media\\Cabinet.tga",1,true))
assert(title()=="         " and sounds[1]=="Opening")
run(0.060)
local cell = label.destination[2]
assert(cell.moving.shown and cell.moving.upper and cell.moving.h < cell.top.h)
run(0.096)
assert(cell.moving.shown and not cell.moving.upper)
run(1); show("Ratchet",61,99)
run(2); show("Ratchet",60,98)
run(2.3)
assert(clock()=="01:00" and frame.update and #sounds==1)
run(2.75)
assert(title()==" RATCHET " and status()=="ARRIVES IN" and not frame.update)
local allocated = #textures
run(3); show("Ratchet",59,97)
run(3.05)
assert(not label.clock[1].moving.shown and not label.clock[3].moving.shown)
assert(label.clock[2].moving.shown and label.clock[4].moving.shown and label.clock[5].moving.shown)
run(3.13); run(3.16)
assert(clock()=="00:59" and sounds[2]=="Tick" and #sounds==2 and not frame.update)
show("Ratchet",59,97)
assert(not frame.update and #sounds==2 and #textures==allocated)

run(4); show("Ratchet",0,38)
assert(sounds[3]=="Change" and title()==" RATCHET ")
run(5); show("Ratchet",0,37)
run(6); show("Ratchet",0,36)
run(6.16)
assert(status()=="BOARD NOW " and clock()=="00:36" and not frame.update)
assert(label.status[1].top.g > label.status[1].top.r and #sounds==3)
run(7); show("Ratchet",252,290)
assert(status()=="          ", "old boarding instruction left on screen")
run(9.16)
assert(status()=="DEPARTED  " and clock()=="04:12")
assert(label.status[1].top.r > label.status[1].top.g)
run(10); show("Ratchet",0,38,2699)
run(11); show("Ratchet",0,37,2700)
run(12.16)
assert(status()=="BOARD NOW " and clock()=="00:37")
assert(label.status[1].top.g > label.status[1].top.r and #sounds==5)
show("Ratchet",0,37,86400)
assert(not frame.update and #sounds==5, "age alone must not change the board or play a roll")
show("Ratchet",0,38,86400,true)
run(14.35)
assert(status()=="LEAVES IN " and clock()=="~00:38")
show("Ratchet",0,0)
assert(clock()=="--:--")
run(16.54)
assert(status()=="NO TIMING " and not frame.update)

-- Releasing and reusing a board during a roll must cancel updates and
-- reset every tile, including the extra cells on longer routes.
for _,destination in ipairs({"Steamwheedle Port","Powderfuse Port","Grom’gol","Ratchet"}) do
    display.Clear(label)
    show(destination,68,100,3,true)
    run(now+2.8)
    assert(title():match("^%s*(.-)%s*$")==destination:upper():gsub("’","'"))
    assert(status()=="ARRIVES IN" and clock()=="~01:08")
end
show("Ratchet",0,9)
run(now+0.3)
assert(frame.update)
display.Clear(label)
assert(not frame.update and not next(label.active))
for i = 2,#textures do assert(not textures[i].shown) end

-- Even without a real timing, the demo exercises both rolls and countdown.
local start, live = now, evaluate(nil, now, "Wharf")
label.demoAt = start
local function preview(t)
    run(start+t)
    display.Update(label, "Powderfuse Port", live)
end
preview(0)
assert(title()=="DEMO ONLY")
preview(1); preview(2); run(start+2.8)
assert(status()=="ARRIVES IN" and clock()=="00:06")
preview(8); preview(9); preview(10); run(start+10.25)
assert(title()=="DEMO ONLY" and status()=="BOARD NOW " and clock()=="00:36")
local beforeReturn = #sounds
preview(13)
assert(not frame.update and #sounds == beforeReturn, "demo expiry replayed the opening")
assert(title()=="POWDERFUSE PORT" and status()=="NO TIMING " and clock()=="--:--")
assert(not label.demoAt and not live.seconds and live.phase=="unknown")
label.demoAt = now
display.Clear(label)
assert(not label.demoAt)

-- A pooled board coming back into view paints both halves immediately.
-- Regular countdown clicks resume with the next change.
display.Update(label, "Ratchet", evaluate(nil, now, "Wharf", 60, 98, true), true)
assert(title()==" RATCHET " and status()=="ARRIVES IN" and clock()=="01:00")
assert(not frame.update and not next(label.active) and #sounds == beforeReturn)
run(now+1)
display.Update(label, "Ratchet", evaluate(nil, now, "Wharf", 59, 97, true))
run(now+0.16)
assert(clock()=="00:59" and #sounds == beforeReturn+1 and sounds[#sounds]=="Tick")

-- The opening finishes midway through a five-second interval. The click
-- belongs to the displayed number, including a minute rollover.
display.Clear(label)
ns.Audio.SetTickEvery(5)
run(now + 3)
local start = now
for i = 0, 10 do
    run(start + i)
    local before = #sounds
    display.Update(label, "Zephras Isle", evaluate(nil, now, "Sky", 64-i, 124-i, true))
    run(start + i + .16)
    if i == 0 then assert(sounds[#sounds] == "Opening")
    elseif i == 4 or i == 9 then
        assert(#sounds == before+1 and sounds[#sounds] == "Tick")
        assert(clock() == (i == 4 and "01:00" or "00:55"))
    else assert(#sounds == before) end
end

-- Interior tram cabinets reuse the frame. Only the track lights and two
-- centered fields remain. The lights can switch without a countdown tick.
display.Clear(label)
local tram = {tramInside=true, tramSide="left"}
local waiting = evaluate(nil, now, "tram", 42, 60, true)
display.Update(label, "Stormwind", waiting, true, tram)
local signals = assert(label.signals)
local used = #textures
assert(label.tramBack.shown and label.destination.text == "")
for _, cell in ipairs(label.destination) do assert(not cell.top.shown and not cell.bottom.shown) end
assert(read(label.status,56,132) == "ARRIVES IN" and read(label.clock,61,122) == "00:42")
local function checkArrow(arrow, lit, boarding)
    assert(#arrow > 0)
    for i, lamp in ipairs(arrow) do
        local bulb = lamp.bulb
        assert(bulb.shown and lamp.halo.shown == lit)
        assert(bulb.x + bulb.w/2 < 56 or bulb.x - bulb.w/2 > 188)
        assert(arrow[i].bulb.x + (arrow == signals.left and signals.right or signals.left)[i].bulb.x == 244)
        if not lit then assert(bulb.r < .25 and bulb.g < .25)
        elseif boarding then assert(bulb.g == 1 and bulb.r < .6)
        else assert(bulb.r == 1 and bulb.g > .6 and bulb.b < .35) end
    end
end
checkArrow(signals.left, true)
checkArrow(signals.right, false)
local beforeSwitch = #sounds
tram.tramSide = nil
display.Update(label, "Stormwind", waiting, false, tram)
checkArrow(signals.left, false)
checkArrow(signals.right, false)
tram.tramSide = "right"
display.Update(label, "Stormwind", waiting, false, tram)
checkArrow(signals.left, false)
checkArrow(signals.right, true)
assert(#sounds == beforeSwitch and not frame.update and #textures == used)
run(now + 42)
display.Update(label, "Stormwind", evaluate(nil,now,"tram",0,18,true), false, tram)
checkArrow(signals.right, true, true)
assert(frame.update)
run(now + 2.2)
assert(read(label.status,56,132) == "BOARD NOW " and read(label.clock,61,122) == "00:18")
display.Update(label, "Stormwind", evaluate(nil,now,"tram",0,12,true,nil,"tram",nil,true), false, tram)
checkArrow(signals.left, false)
checkArrow(signals.right, true, true)
run(now + 2.2)
assert(read(label.status,56,132) == "LEAVES IN " and read(label.clock,61,122) == "~00:12")
display.Update(label, "Stormwind", evaluate(nil,now,"tram"), false, tram)
checkArrow(signals.left, false)
checkArrow(signals.right, false)
assert(read(label.clock,61,122) == "--:--")
display.Clear(label)
for i = 2,#textures do assert(not textures[i].shown) end
display.Update(label, "Ironforge", waiting, true, {tramInside=false})
assert(title()=="IRONFORGE" and status()=="ARRIVES IN" and clock()=="00:42")
assert(not label.tramBack.shown and not label.tramLayout)
display.Update(label, "Ironforge", waiting, false, {tramInside=false})
assert(not frame.update)
display.Update(label, "Stormwind", waiting, true, tram)
assert(label.tramBack.shown and label.destination.text == "" and #textures == used)
checkArrow(signals.right, true)

-- Both city boards reuse the regular destination, status and clock slots.
-- A learned Stormwind trip should turn green at arrival, with no lamps.
local function city(destination, track, arrival, leave, estimate, restore)
    local side = destination == "Ironforge" and "a" or "b"
    local state = evaluate(nil, now, "tram-entrance:" .. side, arrival, leave, true, nil, "tram", nil, estimate)
    state.tramTitle = "TRAM " .. track
    display.Update(label, destination, state, restore)
end
city("Ironforge", "NEAR", 1, 13, false, true)
assert(not label.tramBack.shown and title() == "TRAM NEAR")
assert(status() == "ARRIVES IN" and clock() == "00:01")
for _, arrow in ipairs({signals.left, signals.right}) do
    for _, lamp in ipairs(arrow) do assert(not lamp.bulb.shown and not lamp.halo.shown) end
end
run(now + 3)
local beforeArrival = #sounds
city("Ironforge", "NEAR", 0, 12, false)
run(now + 2.2)
assert(title() == "TRAM NEAR" and status() == "BOARD NOW " and clock() == "00:12")
assert(label.status[1].top.g > label.status[1].top.r)
assert(sounds[#sounds] == "Change" and #sounds == beforeArrival + 1)
run(now + 12)
city("Ironforge", "FAR", 58, 72, false)
run(now + 2.2)
assert(sounds[#sounds] == "Change" and #sounds == beforeArrival + 2)
assert(title() == "TRAM FAR " and status() == "ARRIVES IN" and clock() == "00:58")
display.Clear(label)
display.Update(label, "Ratchet", waiting, true)
assert(not label.tramBack.shown and title()==" RATCHET " and status()=="ARRIVES IN" and clock()=="00:42")

-- A track change on the Ironforge board flips the existing heading.
-- It should never restart the opening sound or disturb the clock layout.
display.Clear(label)
run(now + 3)
city("Stormwind", "FAR", 0, 1, true, true)
assert(title() == "TRAM FAR " and status() == "LEAVES IN " and clock() == "~00:01")
run(now + 1)
local beforeSwitch = #sounds
city("Stormwind", "NEAR", 58, 71, true)
run(now + 2.2)
assert(#sounds == beforeSwitch + 1 and sounds[#sounds] == "Change")
assert(title() == "TRAM NEAR" and status() == "ARRIVES IN" and clock() == "~00:58")

-- Unknown and elapsed taxi estimates should never tell a rider to board.
for _, sample in ipairs({
    { {phase="flight", seconds=89, unconfirmed=true}, "ARRIVES IN", "~01:29" },
    { {phase="flight", seconds=70}, "ARRIVES IN", "01:10" },
    { {phase="flight"}, "IN FLIGHT ", "--:--" },
    { {phase="landing"}, "ARRIVING  ", "00:00" },
}) do
    display.Clear(label)
    display.Update(label, "Ironforge", sample[1], true)
    assert(title() == "IRONFORGE" and status() == sample[2] and clock() == sample[3])
end

-- Measured and estimated flights replay all three rows on crossing :30.
-- A redraw in the same second cannot restart the animation or its sound.
local function flight(seconds, estimate, restore)
    display.Update(label, "Ironforge", {phase="flight", seconds=seconds, unconfirmed=estimate}, restore)
end
for _, remaining in ipairs({30, 29}) do
    local estimated = remaining == 29
    display.Clear(label)
    run(now + 4)
    flight(31, estimated, true)
    local start, before = now + 31 - remaining, #sounds
    run(start)
    flight(remaining, estimated)
    assert(label.active[label.destination[1]] and label.active[label.status[1]] and label.active[label.clock[1]])
    assert(#sounds == before + 1 and sounds[#sounds] == "Opening")
    run(start + 0.7)
    flight(remaining, estimated)
    assert(label.rollUntil == start + 2.75)
    for elapsed = 1, 2 do
        run(start + elapsed)
        flight(remaining - elapsed, estimated)
    end
    run(start + 2.8)
    assert(title() == "IRONFORGE" and status() == "ARRIVES IN" and not frame.update)
    assert(clock() == (estimated and "~00:27" or "00:28") and #sounds == before + 1)
end

-- No extra roll on a short flight, a restored board, or a dock countdown.
display.Clear(label)
run(now + 4)
local before = #sounds
flight(31, false, true)
display.Clear(label)
flight(30, false, true)
flight(29, false)
assert(label.rollUntil == now and #sounds == before)
display.Clear(label)
display.Update(label, "Ratchet", {phase="waiting", seconds=31}, true)
display.Update(label, "Ratchet", {phase="waiting", seconds=30})
assert(not label.active[label.destination[2]] and not label.active[label.status[1]] and #sounds == before)
