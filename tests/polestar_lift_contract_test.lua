-- Execute the installed native follower and AWP's policy on identical samples.
local Native = dofile("tests/guide_parity/native_function.lua")
local f = assert(loadfile("tests/polestar_integration_test.lua"))()
local NS, r, backend = AzerothWaypointNS, f.runtime, f.backend
NS.RequestRouteGeometryRefresh = function() return false end
local PollLift
for index = 1, 100 do
    local key, value = debug.getupvalue(backend.PollNavigationLeg, index)
    if not key then break end
    if key == "PollLift" then
        PollLift = value; break
    end
end
assert(PollLift)
local function deck(z) return { c = 1, wx = 100, wy = 0, z = z } end
local x, z, falling, swimming = 100, 0, false, false
local trackedFloor
r.Nav.walk.TrackedFloor = function() return trackedFloor end
IsFalling = function() return falling end
r.Compat.GetPlayerUnitPosition = function() return x, 0, z, 1 end
r.Compat.GetPlayerWorldPosition = function() return 1, x, 0 end
r.Compat.Readable = function(value) return value end
r.Compat.IsOnTaxi = function() return false end
r.Compat.IsSwimming = function() return swimming end
local originalAdvance = NS.AdvanceActiveRouteLeg
local function run(samples, expected)
    local nativeLeg = { kind = "lift", from = deck(0), to = deck(100) }
    local leg = { polestarKind = "lift", polestarFrom = deck(0), polestarTo = deck(100) }
    local record = { backend = "polestar", currentLeg = leg, _routeAcceptedPlanGeneration = 1 }
    local state = { generation = 1 }
    local advanced = false
    NS.AdvanceActiveRouteLeg = function(owner, current, generation)
        assert(owner == record and current == leg and generation == 1)
        advanced = true; return true
    end
    local env = {
        Travel = { Active = function() return true end, Placed = function() return false end },
        ns = { Compat = r.Compat },
        Nav = { walk = { Track = function() end, TrackedFloor = function() return trackedFloor end } },
        legs = { nativeLeg, { kind = "walk" } },
        ci = 1,
        TK = { LIFT_LEAVE = 30, DECK_DZ = 3 },
        LIFT_LEAVE = 30,
        DECK_DZ = 3,
        FLOOR_DZ = 20,
        IsFalling = function() return falling end,
        yards = function(_, ax, ay, _, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
    }
    env.advance = function() env.ci = env.ci + 1 end
    Native("forever", "Polestar/Nav/Travel.lua", "Travel.Aim", env)
    for _, sample in ipairs(samples) do
        x, z, falling, swimming = sample.x, sample.z, sample.falling == true, sample.swimming == true
        env.Travel.Aim(1, x, 0)
        PollLift(r, record, state, leg, 1, x, 0)
        assert(advanced == (env.ci == 2), "AWP/native lift completion disagreement")
    end
    assert(advanced == expected)
end
run({ { x = 105, z = 100 }, { x = 140, z = 100 } }, true)
run({ { x = 105, z = 0 }, { x = 140, z = 0 } }, false)
run({ { x = 125, z = 100 }, { x = 140, z = 100 } }, false)
run({ { x = 140, z = 150 } }, false)
run({ { x = 125 }, { x = 140 } }, true)
run({ { x = 105, z = 100, falling = true }, { x = 140, z = 100, falling = true } }, false)
run({ { x = 105, z = 100, swimming = true }, { x = 140, z = 100, swimming = true } }, false)
trackedFloor = 0
run({ { x = 140 } }, false)
trackedFloor = 100
run({ { x = 140 } }, true)
trackedFloor = nil
NS.AdvanceActiveRouteLeg = originalAdvance
print("Installed Polestar lift follower matches AWP on observed, missing, wrong and unavailable deck heights")

-- Use the installed classifier and travel graph through AWP's planner. The
-- native terrain reader gets controlled surfaces from an already decoded cell.
local path = dofile("tests/native_path.lua")
local function noop() end
local native = {
    Nav = { RegisterModule = noop },
    Compat = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    RegisterDefaults = noop,
    RegisterEvent = noop,
    RegisterCommand = noop,
    On = noop,
    OnInit = noop,
    OnLogin = noop,
    Get = function() return true end,
}
assert(loadfile(path("forever", "Polestar/Nav/Travel.lua")))("Polestar", native)
assert(loadfile(path("forever", "Polestar/Nav/TravelData.lua")))("Polestar", native)
local travel = native.Nav.travel
local surfaces, surfaceReads = {}, 0
local terrain = {
    SurfacesAt = function(_, _, _, heights)
        surfaceReads = surfaceReads + 1
        for i, height in ipairs(surfaces) do heights[i] = height end
        return #surfaces
    end,
}
Native("forever", "Polestar/Nav/Walk.lua", "Walk.SurfaceSideZ", {
    Walk = r.Nav.walk, surf = {}, surfArea = {}, engine = function() return terrain end,
})
r.Nav.travel = travel
local context
r.Nav.PlanRoute = function(value)
    context = value
    return native.Nav.PlanRoute(value)
end
local city, sourceMap, observedZ, walkingZ, combat
f.settings["nav.navRouting"] = false
r.Compat.GetPlayerFaction = function() return "Horde" end
r.Compat.GetPlayerWorldPosition = function() return city.c, city.shafts[1], city.shafts[2] end
r.Compat.GetPlayerUnitPosition = function() return city.shafts[1], city.shafts[2], observedZ, city.c end
r.Compat.MapToWorld = function(_, mx, my) return city.c, city.shafts[1] + (mx - 50) * 20, city.shafts[2] + (my - 50) * 20 end
r.Compat.WorldToMap = function(_, wx, wy) return 50 + (wx - city.shafts[1]) / 20, 50 + (wy - city.shafts[2]) / 20 end
r.Nav.walk.Floor = function() return walkingZ end
NS.GetPlayerMapID = function() return sourceMap end
InCombatLockdown = function() return combat == true end
local function hasLift(record)
    for _, leg in ipairs(record.legs) do if leg.polestarKind == "lift" then return true end end
    return false
end
local function startZone()
    return travel.ZoneOf(context.map, context.c, context.wx, context.wy, nil, context.z, nil, context.clientZ or false)
end
local function plan(targetMap, targetZ, authority)
    local record = { authority = authority, navigationHeight = targetZ, navigationContinent = city.c }
    NS.record = record
    backend.PlanRoute(record, targetMap, .54, .5175, "Lift route test")
    assert(record._fixtureResult.status == "success")
    return record
end
for _, entry in ipairs(travel.LIFT_CITIES) do
    city = entry
    local low, high = city.middle - 30, city.middle + 30
    for _, height in ipairs({ low, high }) do
        local targetMap = travel.LiftSide(city.c, city.shafts[1], city.shafts[2], height, city.map)
        sourceMap = targetMap == city.map and city.ground or city.map
        walkingZ = height + 1
        observedZ, surfaces = nil, { height }
        local before = surfaceReads
        local record = plan(targetMap, height, "guide")
        assert(surfaceReads == before + 1 and startZone() == targetMap and not hasLift(record),
            "Same-side route took an unnecessary lift or used the client map")
        assert(context.clientZ == height and context.z == walkingZ and context.liftFloor(city.c) == nil,
            "Lift-side evidence leaked into the walking or boarding height")
        for _ = 1, 10 do backend.PollNavigationLeg(record) end
        assert(surfaceReads == before + 1, "Movement updates probed the lift surfaces")

        observedZ, surfaces = height, { height == low and high or low }
        plan(targetMap, height, "manual")
        assert(surfaceReads == before + 1 and startZone() == targetMap and context.liftFloor(city.c) == height,
            "Terrain was read despite a valid observed height")
        assert(context.liftFloor(city.c == 0 and 1 or 0) == nil, "Boarding sample crossed continents")

        observedZ, surfaces = nil, { height }
        record = plan(sourceMap, height == low and high or low, "manual")
        assert(startZone() == targetMap, "A cross-city destination changed the inferred origin")
        if city.above == false then assert(hasLift(record), "Lift-side evidence removed a required crossing") end

        observedZ, surfaces = 0, { low, high }
        record = plan(targetMap, height, "guide")
        assert(context.clientZ == nil and startZone() == sourceMap and context.liftFloor(city.c) == nil,
            "Ambiguous lift surfaces overrode the client map")
        if city.above == false then
            assert(hasLift(record),
                "Expected a real crossing between the reported start and target")
        end
        surfaces = {}
        plan(targetMap, height, "guide")
        assert(context.clientZ == nil and startZone() == sourceMap, "An unloaded cell supplied lift-side evidence")
        combat, surfaces = true, { height }
        before = surfaceReads
        plan(targetMap, height, "guide")
        assert(surfaceReads == before and context.clientZ == nil, "Combat planning queried terrain surfaces")
        combat = false
    end
end
sourceMap, observedZ = 1426, nil
r.Compat.GetPlayerWorldPosition = function() return 0, -5600, -500 end
r.Compat.MapToWorld = function() return 0, -5550, -525 end
r.Compat.WorldToMap = function() return 50, 50 end
local before = surfaceReads
plan(sourceMap, nil, "manual")
assert(surfaceReads == before, "An ordinary route probed lift surfaces")
print("Installed Polestar elevator routing uses native lift-side evidence only during eligible plans")
