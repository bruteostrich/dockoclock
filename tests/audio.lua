local ns = ...
local audio = assert(ns.Audio)
local one, two = {}, {}
local now, started, stopped = 0, {}, {}
local base = "Interface\\AddOns\\DockOClock\\Media\\"
function GetTime() return now end
function issecretvalue(value) return value == -99 end
local function play(file, channel)
    started[#started + 1] = { file, channel }
    return true, 100 + #started
end
function StopSound(id) stopped[#stopped + 1] = id end

-- The second tower cannot interrupt the first roll or add ticks over it.
PlaySoundFile = play
assert(audio.Play(one, "opening"))
assert(started[1][1] == base .. "Opening.ogg" and started[1][2] == "SFX")
assert(not audio.Play(two, "opening"))
audio.Stop(two)
now = 2.99
assert(not audio.Play(two, "change") and not audio.Play(one, "tick"))
assert(#started == 1 and #stopped == 0)
now = 3
assert(audio.Play(two, "tick"))
assert(started[2][1] == base .. "Tick.ogg" and started[2][2] == "SFX")
now = 3.2
assert(not audio.Play(one, "tick"), "offset ticks must coalesce")
audio.Stop(two)
assert(#stopped == 0, "an expired handle may have been reused")

now = 4
assert(audio.Play(one, "tick"))
assert(audio.Play(two, "change") and stopped[1] == 103)
assert(started[4][1] == base .. "Change.ogg" and started[4][2] == "SFX")
audio.Stop(one)
assert(#stopped == 1)
assert(audio.SetMode("board") == "board" and #stopped == 1)
now = 6.4
assert(not audio.Play(one, "tick") and audio.Play(two, "opening"))
audio.Stop(two)
assert(stopped[2] == 105)
now = 6.5
assert(not audio.Play(two, "opening"), "plate churn restarted the clatter")
now = 7
assert(audio.Play(two, "change"))
assert(audio.SetMode("off") == "off" and stopped[3] == 106)
now = 11
assert(not audio.Play(one, "opening") and not audio.Play(two, "tick"))
assert(audio.SetMode("all") == "all" and audio.Play(one, "tick"))
audio.SetMode("board")
assert(stopped[4] == 107)
audio.SetMode("all")

-- Missing, muted or restricted audio must not break the board or let
-- uninterruptible clips stack when a label is released.
now = 12
PlaySoundFile = nil
assert(not audio.Play(one, "opening"))
PlaySoundFile = function() error("restricted") end
assert(not audio.Play(one, "tick"))
PlaySoundFile = function() return false end
assert(not audio.Play(one, "change"))
PlaySoundFile = function() return true, -99 end
assert(audio.Play(one, "opening"))
audio.Stop(one)
now = 13
assert(#stopped == 4 and not audio.Play(two, "change"))
PlaySoundFile = play
StopSound = function() error("restricted") end
now = 15
assert(audio.Play(two, "change"))
audio.Stop(two)
now = 16
assert(not audio.Play(one, "tick"))
StopSound = nil
now = 18
assert(audio.Play(one, "opening"))
audio.SetMode("off")

-- The countdown's digit controls the click even when the preceding roll
-- ended on a different digit. A preview never moves the next real click.
audio.SetMode("all")
assert(audio.SetTickEvery(5) == 5)
now = 21
assert(not audio.Play(one, "tick", 63) and not audio.Play(two, "tick"))
assert(audio.Play(one, "tick", 60))
for i = 1, 4 do
    now = 21 + i
    assert(not audio.Play(two, "tick", 60 - i) and not audio.Play(one, "tick", 120 - i))
    if i == 2 then assert(audio.Preview("tick")) end
end
now = 25.99
assert(audio.Play(two, "tick", 55))
now = 26
assert(not audio.Play(one, "tick", 115))
now = 26.5
assert(audio.Play(one, "change"), "a slower tick must not delay word changes")
now = 30
assert(not audio.Play(one, "tick", 51))
now = 31
PlaySoundFile = function() return false end
assert(not audio.Play(one, "tick", 50))
PlaySoundFile = play
assert(audio.Play(two, "tick", 50), "a failed sound must not consume the tick interval")
now = 32
assert(audio.SetTickEvery(1) == 1 and audio.Play(one, "tick"))
now = 33
assert(audio.SetTickEvery(5) == 5 and not audio.Play(two, "tick", 48))
assert(audio.SetTickEvery(0/0) == 1 and audio.Play(two, "tick"))
