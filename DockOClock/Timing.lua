local _, ns = ...
local Timing = {}
ns.Timing = Timing

local DEPARTED_FOR = 5
local SAMPLE_GAP = 2 -- A full one-second poll was missed.

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function seconds(value)
    -- Keep even malformed numeric results within Lua 5.1's integer formatter.
    return not secret(value) and type(value) == "number" and value >= 0 and value <= 2147483647
end

function Timing.Format(value)
    value = math.ceil(value)
    return string.format("%d:%02d", math.floor(value / 60), value % 60)
end

-- The key identifies a service and boarding side. A different internal path
-- can also interrupt an observation, but never identifies the stop itself.
function Timing.Evaluate(previous, now, key, arrival, departure, timed, tier, routeId, age, unconfirmed)
    local state = {
        key = key, at = now, phase = "unknown", text = "Waiting for timing",
        r = 0.76, g = 0.78, b = 0.82,
    }

    -- Untimed results can include plausible-looking placeholder numbers.
    if secret(timed) or timed ~= true then return state end
    if not seconds(arrival) or not seconds(departure) or departure < arrival
        or secret(routeId) or secret(age) or (age ~= nil and not seconds(age)) then
        return state
    end
    -- Keep the observation age for diagnostics. A confirmed cycle remains
    -- usable until a new observation corrects it.
    state.age, state.routeId = age, routeId
    state.unconfirmed = unconfirmed
    local continuous = previous and not previous.unconfirmed and not unconfirmed
        and previous.key == key and previous.routeId == routeId
        and now >= previous.at and now - previous.at < SAMPLE_GAP

    -- Expose the same rounded countdown to the mechanical display and chat.
    -- Zero departure and missing data must never reuse an old number.
    if departure > 0 then state.seconds = math.ceil(arrival > 0 and arrival or departure) end
    if departure == 0 then
        -- Voyager rounds to whole seconds. Suppress the prompt at 0:00,
        -- retaining only a recent boarding observation across this boundary.
        if continuous and previous.boardedAt and now - previous.boardedAt < SAMPLE_GAP then
            state.boardedAt = previous.boardedAt
        end
    elseif unconfirmed then
        state.phase = arrival > 0 and "waiting" or "boarding"
        state.text = arrival > 0 and "Arrives in ~" .. Timing.Format(arrival)
            or "Leaves in ~" .. Timing.Format(departure)
    elseif arrival == 0 then
        state.phase, state.boardedAt = "boarding", now
        state.text = "Board now · Leaves in " .. Timing.Format(departure)
        state.r, state.g, state.b = 0.35, 1, 0.45
    else
        if continuous then
            state.departedUntil = previous.boardedAt and now + DEPARTED_FOR or previous.departedUntil
        end
        if state.departedUntil and now < state.departedUntil then
            state.phase = "departed"
            state.text = "Departed · Next in " .. Timing.Format(arrival)
            state.r, state.g, state.b = 1, 0.35, 0.32
        else
            state.phase = "waiting"
            state.text = "Arrives in " .. Timing.Format(arrival)
            state.r, state.g, state.b = 1, 0.82, 0.25
        end
    end
    return state
end
