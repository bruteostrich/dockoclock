local ns = ...
local evaluate = ns.Timing.Evaluate
local pier = "boat-bootybay-ratchet:a"
local opposite = "boat-bootybay-ratchet:b"

assert(ns.Timing.Format(0) == "0:00")
assert(ns.Timing.Format(8) == "0:08")
assert(ns.Timing.Format(60) == "1:00")
assert(ns.Timing.Format(3601) == "60:01")

local waiting = evaluate(nil, 0, pier, 84, 122, true)
assert(waiting.phase == "waiting" and waiting.text == "Arrives in 1:24")
assert(waiting.r > waiting.g and waiting.g > waiting.b)
local boarding = evaluate(waiting, 1, pier, 0, 38, true)
assert(boarding.phase == "boarding" and boarding.text == "Board now · Leaves in 0:38")
assert(boarding.g > boarding.r and boarding.g > boarding.b)

-- A fresh departure lasts five seconds from observation, across updates.
local nextBoat = evaluate(boarding, 2, pier, 252, 290, true)
assert(nextBoat.phase == "departed" and nextBoat.text == "Departed · Next in 4:12")
assert(nextBoat.r > nextBoat.g and nextBoat.r > nextBoat.b)
for t = 3, 6 do
    nextBoat = evaluate(nextBoat, t, pier, 254 - t, 292 - t, true)
    assert(nextBoat.phase == "departed" and nextBoat.departedUntil == 7)
end
assert(nextBoat.text == "Departed · Next in 4:08")
assert(evaluate(nextBoat, 7, pier, 247, 285, true).phase == "waiting")

-- Zero remaining time clears the prompt. It cannot itself establish boarding.
local boundary = evaluate(boarding, 2, pier, 0, 0, true)
assert(boundary.phase == "unknown" and boundary.text == "Waiting for timing")
assert(evaluate(boundary, 3, pier, 252, 290, true).phase == "departed")
local unobserved = evaluate(nil, 2, pier, 0, 0, true)
assert(evaluate(unobserved, 3, pier, 252, 290, true).phase == "waiting")
local repeated = evaluate(boundary, 3, pier, 0, 0, true)
assert(evaluate(repeated, 4, pier, 252, 290, true).phase == "waiting")

-- No inference after a reload, missed poll, time reversal, or stop/path change.
assert(evaluate(nil, 2, pier, 252, 290, true).phase == "waiting")
assert(evaluate(boarding, 3, pier, 252, 290, true).phase == "waiting")
assert(evaluate(boarding, 0, pier, 252, 290, true).phase == "waiting")
assert(evaluate(boarding, 2, opposite, 252, 290, true).phase == "waiting")
local fresh = evaluate(nil, 1, pier, 0, 38, true, 1, "path", 2699)
assert(fresh.age == 2699 and fresh.text == boarding.text)
assert(evaluate(fresh, 2, pier, 252, 290, true, 1, "other", 0).phase == "waiting")
assert(evaluate(fresh, 2, opposite, 252, 290, true, 1, "path", 0).phase == "waiting")

-- Confirmation survives the former 45-minute and two-hour boundaries.
-- Age stays available for diagnostics, including Voyager's timed results.
local older = evaluate(fresh, 2, pier, 0, 37, true, 1, "path", 2700)
assert(older.age == 2700 and older.text == "Board now · Leaves in 0:37" and older.g == boarding.g)
assert(evaluate(older, 3, pier, 252, 290, true, 1, "path", 2701).phase == "departed")
for _, age in ipairs({ 2700, 7200, 7 * 86400 }) do
    local confirmed = evaluate(nil, 1, pier, 84, 122, true, 2, "path", age)
    assert(confirmed.age == age and confirmed.text == waiting.text and confirmed.r == waiting.r)
    assert(evaluate(confirmed, 2, pier, 0, 38, true, 2, "path", age + 1).text == boarding.text)
    local estimate = evaluate(nil, 1, pier, 84, 122, true, 3, "path", age, true)
    assert(estimate.unconfirmed and estimate.text == "Arrives in ~1:24")
    local tentative = evaluate(estimate, 2, pier, 0, 38, true, 3, "path", age + 1, true)
    assert(tentative.text == "Leaves in ~0:38" and tentative.g < boarding.g)
    assert(evaluate(tentative, 3, pier, 252, 290, true, 3, "path", age + 2).phase == "waiting")
end

local function checkGap(...)
    local gap = evaluate(boarding, 2, pier, ...)
    assert(gap.phase == "unknown" and gap.text == "Waiting for timing")
    assert(evaluate(gap, 3, pier, 252, 290, true).phase == "waiting")
end
checkGap()
checkGap(68, 83, false)
checkGap(0, 38, 1)
checkGap(nil, 38, true)
checkGap(0, nil, true)
checkGap("0", 38, true)
checkGap(-1, 38, true)
checkGap(20, 10, true)
checkGap(0, math.huge, true)
checkGap(0, 1e100, true)
checkGap(0 / 0, 38, true)
checkGap(0, 38, true, 1, nil, -1)
checkGap(0, 38, true, 1, nil, "unknown")
