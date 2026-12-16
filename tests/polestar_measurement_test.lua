local replaceMethod = dofile("tests/replace_method.lua")
local f = assert(loadfile("tests/polestar_integration_test.lua"))()
local NS, r, backend = AzerothWaypointNS, f.runtime, f.backend
---@alias MeasurementTestCost fun(c: number, x: number, y: number, start?: boolean, z?: number): number|boolean|nil, number|nil, boolean|nil
---@type {walkCost?: MeasurementTestCost}|nil
local context
local requests, callbacks = 0, {}
NS.ScheduleActiveRouteRefresh = function() end
local policy = 2
local secret = {}
local secretChecks = false
issecretvalue = function(value) return secretChecks and value == secret end
r.Compat.GetPlayerWorldPosition = function() return 1, 0, 0 end
r.Compat.GetPlayerUnitPosition = function() return nil end
r.Nav.walk.Floor = function() return 20 end
r.Nav.danger = {
    Level = function() return 10 end,
    ZoneAt = function() return 1 end,
    Table = function() return { [2] = policy } end
}
local origins = {
    { wx = 0,   wy = 0, z = 20, start = true }, { wx = 100, wy = 0, z = 100 },
    { wx = 200, wy = 0 }, { wx = 300, wy = 0 }, { wx = 400, wy = 0 },
    { wx = 500, wy = 0 }, { wx = 600, wy = 0 }, { wx = 700, wy = 0 }, { wx = 800, wy = 0 },
}
r.Nav.PlanRoute = function(value)
    context = value
    for i, point in ipairs(origins) do value.places[i] = point end
    return { { kind = "walk", from = { c = 1, wx = 100, wy = 0, z = 100, map = 1 }, to = value.target } }
end
Polestar_NavEngine.FindMany = function(_, _, points, done, _, _, progress)
    requests = requests + 1
    callbacks[#callbacks + 1] = { points = points, done = done, progress = progress }
    return {}
end
local function plan(record, x)
    NS.record = record
    backend.PlanRoute(record, 1, x or .85, .85, "Measured destination")
end
local function current() return assert(context, "Native planner context was not captured") end
local function prices() return assert(current().walkCost, "Completed measurements were not supplied to the planner") end
local record = { navigationHeight = 0, navigationContinent = 1 }
plan(record)
local batch = callbacks[#callbacks]
local costs, yards = {}, {}
for i, point in ipairs(batch.points) do
    if point.x == 0 then
        costs[i], yards[i] = 12, 84
    elseif point.x == 100 then
        costs[i] = false
    elseif point.x == 300 then
        costs[i], yards[i] = 0, 0
    elseif point.x == 400 then
        costs[i] = 0 / 0
    elseif point.x == 500 then
        costs[i] = -1
    elseif point.x == 600 then
        costs[i] = math.huge
    elseif point.x == 700 then
        costs[i] = "invalid"
    elseif point.x == 800 then
        costs[i] = secret
    end
end
secretChecks = true
batch.done(costs, nil, { yards = yards, walkChecked = true, capped = true })
secretChecks = false
plan(record)
local lookup = prices()
assert(lookup(1, 200, 0, nil, nil) == nil, "An unmeasured origin became a verified refusal")
assert(lookup(1, 100, 0, nil, 100) == false, "An explicit refusal lost its meaning")
local cost, distance, checked = lookup(1, 0, 0, true, 20)
assert(cost == 12 and distance == 84 and checked, "Verified measurement metadata changed")
cost, distance = lookup(1, 300, 0, nil, nil)
assert(cost == 0 and distance == 0, "Zero cost/distance was treated as missing")
for _, x in ipairs({ 400, 500, 600, 700, 800 }) do
    assert(lookup(1, x, 0, nil, nil) == nil, "Malformed cost entered the planner")
end
assert(lookup(1, 0, 0, true, 100) == nil, "Measurement escaped its origin floor")
costs[1], yards[1] = 999, 999
for _ = 1, 20 do plan(record) end
assert(requests == 1, "Completed unknown origins were searched repeatedly")
assert(prices()(1, 0, 0, true, 20) == 12, "Native result mutation changed the cached answer")

origins[#origins + 1] = { wx = 120, wy = 0, z = 0 }
plan(record)
assert(requests == 1, "A newly eligible secondary anchor bypassed the measurement window")
f.advanceTime(30)
plan(record)
assert(requests == 2)
local incremental = callbacks[#callbacks]
local kept, unpriced
for _, point in ipairs(incremental.points) do
    if point.x == 300 then kept = point end
    if point.x == 120 then unpriced = point end
    assert(point.x ~= 100, "A verified refusal was searched again")
end
assert(kept and kept.known == 0 and kept.knownYards == 0 and unpriced and not unpriced.known,
    "Incremental batch did not preserve a verified price")
incremental.done({}, nil, { walkChecked = true })
plan(record)
assert(prices()(1, 300, 0, false, nil) == 0 and prices()(1, 100, 0, false, 100) == false)
assert(requests == 2, "An unchanged incremental batch was repeated")
origins[#origins] = nil

-- Policy changes invalidate even when the destination and all origins match.
policy = 3
plan(record)
assert(requests == 3 and current().walkCost == nil, "Changed danger policy reused old prices")
callbacks[#callbacks].done({}, nil, { unjoined = true, walkChecked = true })
plan(record)
assert(requests == 3 and prices()(1, 100, 0, nil, 100) == nil,
    "Completed unjoined batch was retried or turned into refusal")

origins[#origins + 1] = { wx = 150, wy = 0, z = 0 }
plan(record)
assert(requests == 4, "A newly requested origin was incorrectly covered")
local late = callbacks[#callbacks]
record.navigationHeight = 100
plan(record)
assert(requests == 5 and current().walkCost == nil, "Changed target floor reused old measurements")
local stale = backend.counters.stale
late.done({ 1 }, nil, { walkChecked = true })
assert(backend.counters.stale == stale + 1, "Superseded measurement was accepted")
backend.Clear(record)
callbacks[#callbacks].done({}, nil, { capped = true })
assert(backend.counters.stale == stale + 2, "Cleared owner accepted a late batch")

record = {}; plan(record, .8)
local abandoned = callbacks[#callbacks]
local before = requests
record = {}; plan(record, .8)
assert(requests == before + 1, "Equal coordinates coalesced searches belonging to different route owners")
stale = backend.counters.stale
abandoned.done({}, nil, { walkChecked = true })
assert(backend.counters.stale == stale + 1, "Replaced owner published an equal-coordinate batch")
callbacks[#callbacks].done(nil, nil, { walkChecked = true })
plan(record, .8)
assert(prices()(1, 100, 0, nil, 100) == nil, "Malformed batch became an explicit refusal")
before = requests
backend.frame.event(nil, "ADDON_LOADED", "Polestar_Nav_EK")
plan(record, .8)
assert(requests == before + 1 and current().walkCost == nil,
    "New terrain data reused a completed unknown measurement")
callbacks[#callbacks].done({}, nil, { unjoined = true })

-- The existing cache remains bounded, including completed unknown batches.
for i = 1, 5 do
    record = {}; plan(record, .7 + i / 100)
    callbacks[#callbacks].done({}, nil, { capped = true })
end
local count = requests
record = {}; plan(record, .71)
assert(requests == count + 1, "Measurement cache exceeded its four-entry bound")

-- Identical XY and walking floors can describe opposite sides of a lift city.
do
    local surfaceZ = 70
    r.Nav.travel.LiftCity = function() return { map = 1456, middle = 102 } end
    r.Nav.travel.LiftSide = function(_, _, _, z)
        if z then return z > 102 and 1456 or 1412 end
    end
    r.Nav.walk.SurfaceSideZ = function() return surfaceZ end
    local owner = {}
    plan(owner, .84)
    local lower = assert(owner.currentLeg.routeGeometryKey)
    callbacks[#callbacks].done({ 12 }, nil, { walkChecked = true })
    local before = requests
    surfaceZ = 75
    plan(owner, .84)
    assert(prices() and requests == before and owner.currentLeg.routeGeometryKey == lower)
    assert(owner._fixtureResult.mode == "retained", "A height sample on the same side replaced the plan")
    surfaceZ = 135
    plan(owner, .84)
    assert(current().walkCost == nil and requests == before + 1, "Other lift side reused the earlier walking prices")
    assert(owner._fixtureResult.mode == "restart", "Other lift side retained the earlier route geometry")
    callbacks[#callbacks].done({}, nil, { unjoined = true })
    r.Nav.travel.LiftCity, r.Nav.travel.LiftSide, r.Nav.walk.SurfaceSideZ = nil, nil, nil
end
-- Keep the verified landing prices on movement. A dearer start invalidates
-- the comparisons pruned against its previous cost.
do
    local owner, roadData = {}, { [2] = 3 }
    local saved = r.Nav.danger.Table
    r.Nav.danger.Table = function() return roadData, "2=3" end
    r.Nav.danger.Along = function(data, _, _, _, _, _, road)
        assert(data == roadData and road == true)
        return 3
    end
    plan(owner, .82)
    assert(current().walkDanger(1, 0, 0, 10, 10, true) == 3)
    local full = callbacks[#callbacks]
    local prices = {}
    for i, point in ipairs(full.points) do prices[i] = point.bound and 50 or 80 end
    full.done(prices, nil, { walkChecked = true, pruned = true })
    origins[1].wx = 45
    plan(owner, .82)
    local moved = callbacks[#callbacks]
    assert(moved ~= full and #moved.points == 1 and moved.points[1].bound)
    moved.done({ 40 }, nil, { walkChecked = true })
    plan(owner, .82)
    assert(current().walkCost(1, 300, 0) == 80 and callbacks[#callbacks] == moved)
    origins[1].wx = 90
    plan(owner, .82)
    assert(#callbacks[#callbacks].points == 1)
    callbacks[#callbacks].done({ 70 }, nil, { walkChecked = true })
    plan(owner, .82)
    assert(#callbacks[#callbacks].points > 1, "The old comparison bound survived a longer walk")
    origins[1].wx, r.Nav.danger.Table = 0, saved
end

-- Apply checked partials for the active flight, and finish a capped
-- comparison with one targeted query if its landing is still unknown.
do
    local owner, refreshes = {}, 0
    local nativePlan = r.Nav.PlanRoute
    local adoptPlan = backend.AdoptPlan
    backend.AdoptPlan = function(attempt, active, result)
        -- Mirror the coordinator's release before replacing an itinerary.
        if active == owner and result.mode ~= "retained" then backend.ReleasePlan(active, attempt) end
        adoptPlan(attempt, active, result)
    end
    NS.ScheduleActiveRouteRefresh = function(reason)
        assert(reason == "polestar_measurement_ready")
        refreshes = refreshes + 1
    end
    r.Nav.PlanRoute = function(value)
        context = value
        for i, point in ipairs(origins) do value.places[i] = point end
        local origin = { c = 1, wx = 0, wy = 0, z = 20, map = 1 }
        local landing = { c = 1, wx = 100, wy = 0, z = 100, map = 1 }
        if value.walkCost and value.walkCost(1, 100, 0, false, 100) == 76 then
            return { { kind = "walk", from = origin, to = value.target } }
        end
        return { { kind = "fly", from = origin, to = landing }, { kind = "walk", from = landing, to = value.target } }
    end
    plan(owner, .93)
    local initial = callbacks[#callbacks]
    local landingIndex, otherIndex
    for i, point in ipairs(initial.points) do
        if point.x == 100 then landingIndex = i elseif point.x == 200 then otherIndex = i end
    end
    assert(initial.points[landingIndex].first)
    initial.progress({ [otherIndex] = 10, [landingIndex] = 76 }, nil, {})
    assert(refreshes == 0, "Unverified partial cost woke the planner")
    initial.progress({ [otherIndex] = 10 }, nil, { walkChecked = true })
    assert(refreshes == 0, "An unrelated landing woke the planner")
    initial.progress({ [landingIndex] = 76 }, nil, { walkChecked = true })
    initial.progress({ [landingIndex] = 76 }, nil, { walkChecked = true })
    assert(refreshes == 1)
    plan(owner, .93)
    assert(owner.currentLeg.polestarKind == "walk" and callbacks[#callbacks] == initial,
        "Applying a partial cost lost the active batch")
    initial.done({ [landingIndex] = 76 }, nil, { walkChecked = true })
    assert(refreshes == 2, "A replaced itinerary lost the final batch result")

    plan(owner, .94)
    local capped = callbacks[#callbacks]
    capped.done({}, nil, { capped = true })
    plan(owner, .94)
    local followup = callbacks[#callbacks]
    assert(followup ~= capped and #followup.points == 1 and followup.points[1].x == 100)
    local beforeFollowup = refreshes
    followup.done({}, nil, { capped = true })
    for _ = 1, 3 do plan(owner, .94) end
    assert(callbacks[#callbacks] == followup and refreshes == beforeFollowup, "A capped landing kept retrying")
    assert(prices()(1, 100, 0, false, 100) == nil, "A cap became a refusal")
    r.Nav.PlanRoute = nativePlan
    backend.AdoptPlan = adoptPlan
end

-- Use the accepted terrain path as planner evidence and only once for
-- this origin. The next plan chooses a flight over the measured detour.
Polestar_NavEngine.FindMany = nil
local detour, repriced = nil, 0
replaceMethod(NS, "ScheduleActiveRouteRefresh", function(reason)
    assert(reason == "polestar_path_measured")
    repriced = repriced + 1
end)
Polestar_NavEngine.Find = function(_, from, to, callback)
    detour = callback
    return {}
end
replaceMethod(r.Nav, "PlanRoute", function(value)
    context = value
    local start = { c = 1, wx = 0, wy = 0, z = 20, map = 1 }
    local cost = value.walkCost and value.walkCost(1, 0, 0, true, 20)
    if cost and cost > 1500 then
        return { { kind = "fly", from = start, to = value.target, label = "Shorter flight" } }
    end
    return { { kind = "walk", from = start, to = value.target, seconds = 85 } }
end)
local trip = { navigationHeight = 20, navigationContinent = 1 }
plan(trip)
backend.PollNavigationLeg(trip)
assert(detour, "No terrain path requested")
detour({ { x = 0, y = 0, z = 20 }, { x = 0, y = 900, z = 20 },
    { x = 850, y = 900, z = 20 }, { x = 850, y = 850, z = 20 } })
f.drain()
assert(repriced == 1 and trip.currentLeg.polestarKind == "walk")
plan(trip)
local detourCost = prices()(1, 0, 0, true, 20)
assert(type(detourCost) == "number" and detourCost >= 1800 and trip.currentLeg.polestarKind == "fly")
f.drain()
assert(repriced == 1, "The same path continually requested replanning")

local finalWalkPlanner = r.Nav.PlanRoute
local hub = { c = 1, wx = 100, wy = 0, z = 20, map = 1 }
local start = { c = 1, wx = 0, wy = 0, z = 20, map = 1 }
local toHub = { kind = "walk", from = start, to = hub, seconds = 15 }
replaceMethod(r.Nav, "PlanRoute", function(value)
    context = value
    if value.walkLegs then return { { kind = "walk", from = start, to = value.target, seconds = 150 } } end
    return { toHub, { kind = "fly", from = hub, to = value.target } }
end)
local crossing = { navigationHeight = 20, navigationContinent = 1 }
plan(crossing)
backend.PollNavigationLeg(crossing)
local hubPath = { { x = 0, y = 0, z = 20 }, { x = 0, y = 500, z = 20 },
    { x = 100, y = 500, z = 20 }, { x = 100, y = 0, z = 20 } }
detour(hubPath, nil, { reached = hubPath[3] })
f.drain()
assert(repriced == 1 and not context.walkLegs, "Partial route repriced a hub")
local fullCrossing = { navigationHeight = 20, navigationContinent = 1 }
plan(fullCrossing)
backend.PollNavigationLeg(fullCrossing)
detour(hubPath, nil, { walkChecked = true })
f.drain()
assert(repriced == 2)
plan(fullCrossing)
assert(context.walkLegs[1].start and context.walkLegs[1].tx == 100 and context.walkLegs[1].yards == 1100)
plan(fullCrossing)
assert(context.walkLegs and repriced == 2, "An itinerary refresh restored the expensive hub")
plan(fullCrossing, .75)
assert(not context.walkLegs, "Intermediate measurement escaped its route destination")
r.Nav.PlanRoute = finalWalkPlanner

-- Only a native unreachable result can rule out the direct walk from this origin.
local refusals = 0
replaceMethod(NS, "ScheduleActiveRouteRefresh", function(reason)
    assert(reason == "polestar_walk_unreachable")
    refusals = refusals + 1
end)
r.Nav.travel.ZoneOf = function() return 1426 end
local refused = {}
plan(refused, .68)
backend.PollNavigationLeg(refused)
detour(nil, "no safe walking route", { blockedReason = "danger" })
f.drain()
assert(refusals == 0)
local unreachable = {}
plan(unreachable, .69)
backend.PollNavigationLeg(unreachable)
detour(nil, "unreachable", {})
f.drain()
assert(refusals == 1)
plan(unreachable, .69)
assert(current().noDirect, "A verified unreachable walk was considered again at the same origin")
plan(unreachable, .68)
assert(not current().noDirect, "Unreachable evidence escaped its destination")

do
    local originX, floor, inCombat = 0, 20, false
    local probe, done, calls, cancellations, refresh = true, nil, 0, 0, nil
    local close = { navigationHeight = 28, navigationContinent = 1 }
    local function closePlan()
        NS.record = close
        backend.PlanRoute(close, 1, .12, 0, "Nearby zone")
    end
    r.Compat.GetPlayerWorldPosition = function() return 1, originX, 0 end
    r.Compat.GetPlayerUnitPosition = function() return originX, 0, floor, 1 end
    InCombatLockdown = function() return inCombat end
    NS.ScheduleActiveRouteRefresh = function(reason)
        assert(not refresh, "More than one near-crossing refresh was scheduled")
        refresh = reason
    end
    Polestar_NavEngine.FindMany = function(_, goal, pick, callback, options, reverse, partial)
        assert(#pick == 1 and pick[1].start and pick[1].bound and pick[1].x == originX and pick[1].z == floor)
        assert(goal.z == 28 and not goal.reach and reverse and not partial, "Near crossing used an approximate price")
        assert(options.walkLevel and options.style == "roads")
        calls, done = calls + 1, callback
        return {}
    end
    Polestar_NavEngine.Cancel = function()
        cancellations = cancellations + 1
        done({ 145 }, nil, { yards = { 150 }, walkChecked = true })
    end
    r.Nav.PlanRoute = function(value)
        context = value
        local source = { c = 1, wx = value.wx, wy = value.wy, z = value.z, map = 1 }
        value.places[1] = { wx = source.wx, wy = source.wy, z = source.z, start = true }
        value.places[2] = { wx = 350, wy = 0, z = 28 }
        if probe then value.nearProbe.yards = 120 end
        local cost = value.walkCost and value.walkCost(1, source.wx, source.wy, true, source.z)
        if cost then return { { kind = "walk", from = source, to = value.target } } end
        local gate = { c = 1, wx = 350, wy = 0, map = 1 }
        return {
            { kind = "walk", from = source, to = gate },
            { kind = "walk", from = gate,   to = value.target, crossing = "far_pass", handmade = true }
        }
    end
    probe = false; closePlan()
    assert(calls == 0 and #close.legs == 2, "Ordinary nearby routing started an extra search")
    probe = true
    Polestar_NavEngine.Available = function() return false end
    closePlan()
    assert(calls == 0, "A near crossing searched a continent without walking data")
    Polestar_NavEngine.Available = function() return true end
    closePlan(); closePlan()
    assert(calls == 1 and #close.legs == 2 and not refresh)
    done({ 145 }, nil, { yards = { 150 }, walkChecked = true, reached = {} })
    for _ = 1, 5 do closePlan() end
    assert(calls == 1 and #close.legs == 2 and not refresh, "An incomplete search changed the route or kept retrying")
    originX = 30; closePlan()
    local oldDone = assert(done)
    inCombat = true; f.sendFrameEvent("PLAYER_REGEN_DISABLED"); closePlan()
    oldDone({ 145 }, nil, { yards = { 150 }, walkChecked = true })
    assert(calls == 2 and cancellations == 1 and #close.legs == 2 and not refresh)
    inCombat = false; f.sendFrameEvent("PLAYER_REGEN_ENABLED")
    assert(refresh == "polestar_crossing_combat_rearm")
    refresh = nil; closePlan()
    assert(calls == 3 and #close.legs == 2)
    floor = 25
    done({ 145 }, nil, { yards = { 150 }, walkChecked = true })
    assert(not refresh, "A result from the previous floor requested a refresh")
    closePlan()
    assert(calls == 4 and #close.legs == 2)
    done({ 140 }, nil, { yards = { 148 }, walkChecked = true })
    assert(refresh == "polestar_measurement_ready" and #close.legs == 2,
        "Verified path bypassed the planner or never requested a refresh")
    refresh = nil; closePlan(); closePlan()
    assert(calls == 4 and #close.legs == 1 and not refresh)
    assert(prices()(1, 30, 0, true, 25) == 140 and not prices()(1, 30, 0, true, 20),
        "The verified price escaped its origin floor")
    f.sendFrameEvent("PLAYER_REGEN_DISABLED")
    f.sendFrameEvent("PLAYER_REGEN_ENABLED")
    assert(not refresh, "A completed crossing still requested a post-combat refresh")
end
print("Polestar sparse measurements, verified refusals, policy/floor/origin invalidation and bounded reuse passed")
