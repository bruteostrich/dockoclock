local addon, ns = ...
local Audio = {}
ns.Audio = Audio

local folder = "Interface\\AddOns\\" .. addon .. "\\Media\\"
-- One step is 3 dB. Reuse the original near, mid and far recordings at
-- their existing gains. Distance adds two or four steps to the slider.
local suffix = { [0] = "", "03", "Mid", "09", "Far", "15", "18", "21",
    "24", "27", "30", "33", "36", "39" }
local distanceSteps = { near = 0, mid = 2, far = 4 }
local function clip(name, duration)
    local result = { duration = duration }
    for i = 0, #suffix do result[i] = folder .. name .. suffix[i] .. ".ogg" end
    return result
end
local clips = {
    opening = clip("Opening", 3),
    change  = clip("Change", 2.35),
    tick    = clip("Tick", 0.161),
}

-- All visible boards share one audible mechanism and one tick interval.
local mode = "all"
local volumeSteps = 0
local preview = {}
local owner, current, handle
local endsAt, nextRoll = 0, 0
local tickEvery, lastTick = 1, nil

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

-- Sample once per audible event. Changing the listener's position never
-- interrupts an existing clip or changes any of the client's volume CVars.
function Audio.Level(key, unit)
    local yards = ns.Routes.AttendantDistance(key)
    if yards then
        return yards <= 10 and "near" or yards <= 28 and "mid" or "far", yards
    end
    -- When player coordinates are unavailable, ask about the actual NPC.
    -- The trade and follow checks provide approximate distance bands.
    if unit and CheckInteractDistance and not (InCombatLockdown and InCombatLockdown()) then
        local ok, near = pcall(CheckInteractDistance, unit, 2)
        if not ok or secret(near) then return end
        if near == true or near == 1 then return "near" end
        local checked, mid = pcall(CheckInteractDistance, unit, 4)
        if not checked or secret(mid) then return end
        return (mid == true or mid == 1) and "mid" or "far"
    end
end

local function stop()
    -- If the client gave us no usable handle, let the clip's time expire
    -- before starting another. Never stop a handle after its clip has ended.
    if handle and StopSound and GetTime() < endsAt then
        local ok, stopped = pcall(StopSound, handle)
        if ok and not secret(stopped) and stopped ~= false then endsAt = 0 end
    end
    owner, current, handle = nil, nil, nil
end

function Audio.Stop(label)
    if owner and owner == label then stop() end
end

function Audio.SetMode(value)
    mode = (value == "board" or value == "off") and value or "all"
    if mode == "off" or (mode == "board" and current == "tick") then stop() end
    return mode
end

function Audio.SetTickEvery(value)
    tickEvery = value == 5 and 5 or 1
    return tickEvery
end

function Audio.SetVolume(value)
    if type(value) ~= "number" or not (value >= 0 and value <= 100) then value = 100 end
    volumeSteps = 10 - math.floor(value / 10 + 0.5)
    if volumeSteps == 10 then stop() end
    return (10 - volumeSteps) * 10
end

function Audio.Play(label, kind, seconds)
    local clip = clips[kind]
    if not clip or not label or label.silent or mode == "off" or volumeSteps == 10
        or not PlaySoundFile or not GetTime then return false end
    if kind == "tick" and mode ~= "all" then return false end
    local now = GetTime()
    if label == preview then
        -- A deliberate test can replace our own sound, even during a roll.
        stop()
    elseif kind == "tick" then
        -- Align the click with the digit that just flipped even after a
        -- roll, a delayed frame or a change to the timing.
        if tickEvery == 5 and (not seconds or seconds % 5 ~= 0) then return false end
        if lastTick and now < lastTick + 0.5 then return false end
    else
        if now < nextRoll then return false end
        -- Give a word change priority over a countdown click.
        if current == "tick" and now < endsAt then stop() end
    end
    if now < endsAt then return false end

    local level = Audio.Level(label.key, label.unit) or "near"
    local ok, played, id = pcall(PlaySoundFile, clip[volumeSteps + distanceSteps[level]], "SFX")
    if not ok or secret(played) or not played then return false end
    if secret(id) or type(id) ~= "number" then id = nil end
    owner, current, handle = label, kind, id
    endsAt = now + clip.duration
    -- Suppress repeated starts from plate churn and slightly offset polls.
    if label ~= preview then
        if kind == "tick" then lastTick = now else nextRoll = now + 0.5 end
    end
    return true
end

function Audio.Preview(kind)
    if not kind then return Audio.Stop(preview) end
    return Audio.Play(preview, kind)
end
