-- Use OpenMap's public API with simulated geography and map movement.
local ns, loadAddon, root = ...
local function installed(stitch, host)
    local env = { type = type }
    local om = { MapStitch = stitch, Safe = { IsSecret = function() return false end } }
    function om:GetModule(name)
        assert(name == "worldmap")
        return host
    end
    assert(loadfile(root .. "/API.lua", "t", env))("OpenMap", om)
    return assert(env.OpenMapAPI)
end
assert(loadfile("tests/map_boards.lua"))(ns, loadAddon, installed)
