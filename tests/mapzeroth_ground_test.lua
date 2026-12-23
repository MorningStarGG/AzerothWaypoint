-- Coordinator and ground queue boundaries with controlled completions.
dofile("tests/mapzeroth_roads_test.lua")
local replaceMethod = dofile("tests/replace_method.lua")
local addon = MapzerothAddon
local f = dofile("tests/route_planning_fixture.lua")("mapzeroth", true)
local NS = f.NS
local start = { id = "player", mapID = 1, x = .1, y = .1 }
local mid = { id = "gate", mapID = 1, x = .25, y = .1 }
local settings = { groundRouter = true, groundMode = "auto", groundDrops = "auto", groundRough = 1 }
local queue, jobs, builds, plans, draws = {}, {}, 0, 0, 0
local price, status, pack, transport = 0, "ok", true, false
local nav = { OFF_LINE = 25 }
---@type {rough: table<integer, table|boolean>}
local continent = { rough = { [1] = {}, [2] = {} } }
local ensuredRough
addon.NavGround = nav
function nav:Active() return settings.groundRouter end

function nav:Covers() return true end

function nav:Ensure(_, _, rough)
    ensuredRough = rough
    if pack then return continent end
end

function nav:Pending() return #queue end

function nav:JobNames()
    local names = {}
    for i, job in ipairs(queue) do names[i] = job.name end
    return names
end

function nav:Sliced(work, done, failed, name, alive)
    queue[#queue + 1] = { work = work, done = done, name = name, alive = alive, failed = failed }
end

function nav.HubSpot(_, _, x, y) return x, y end

function nav.Tick() end

function nav:QueryOpts(ctx)
    return { level = ctx.level, mode = settings.groundMode, drops = { tier = settings.groundDrops }, rough = settings
    .groundRough }
end

function nav:Route(_, a, b, opts)
    draws = draws + 1
    jobs[draws] = { from = a, to = b, opts = opts }
    local lo, hi, edge, base = { 300, 100, 10 }, { 300, 100, 80 }, { 500, 100, 80 }, { 504, 100, 62 }
    -- The vertical boarding and landing share XY in the native points.
    -- The outgoing swimming classification belongs only to the landing.
    lo.sw, base.sw = 1, .5
    return {
        status = status,
        jumps = { { lo, hi, 2 }, { edge, base, 1 } },
        points = { { a[1], a[2], 10 }, lo, { 302, 100, 80 }, { 305, 100, 80 }, edge, base, { b[1], b[2], 62 } },
    }
end

local function Drain()
    local count = 0
    while #queue > 0 do
        count = count + 1
        assert(count < 12, "Unbounded ground retries")
        local job = table.remove(queue, 1)
        if not job.alive or job.alive() then job.done(job.work()) end
        f.drain(0)
    end
end

addon.Options.Get = function(_, k) return settings[k] end
addon.GetPlayerStart = function() return start end
addon.PlaceAt = function(_, mapID, x, y) return { id = "goal", mapID = mapID, x = x, y = y } end
addon.Journey.Build = function(_, ctx, from)
    builds = builds + 1
    if price < 2 then
        nav:Sliced(function() price = price + 1 end, function() end, nil, price == 0 and "load" or "prices")
    end
    return { ctx = ctx, start = from }
end
addon.Journey.PlanEntry = function(_, session, entry)
    plans = plans + 1
    assert(price == 2, "Provisional costs escaped into route selection")
    local step = { method = "walk", nodeID = entry.dest.id, path = { session.start, mid, entry.dest } }
    if not transport then return { steps = { step } } end
    step.path = { mid, entry.dest }
    return { steps = { { method = "ship", fromID = start.id, nodeID = mid.id, path = { start, mid } }, step } }
end
NS.GetPlayerMapPosition = function() return 1, start.x, start.y end
NS.GetWorldPositionFromMapCoords = function(_, x, y) return 1, x * 1000, y * 1000 end
local z = 10
UnitPosition = function() return 0, 0, z, 1 end
dofile("bridge/routing/backends/mapzeroth_ground.lua")
dofile("bridge/routing/backends/mapzeroth.lua")
local backend = NS.RoutingBackend_Mapzeroth
backend.Initialize()
local optionListener = assert(rawget(_G, "__mapzerothOptionListener"))
local route = nav.Route
nav.Route = nil
assert(backend.GetCompatibilityStatus().missing == "NavGround.Route" and not backend.IsAvailable())
nav.Route = route
local function Begin(x)
    local r = f.start(1, x, .1, "Quest")
    f.drain(0)
    return r
end
local function Finish(r)
    Drain()
    NS.Internal.RouteProgress.EnsureLeg(r)
    assert(r.backend == "mapzeroth" and not r._coreRoutePending)
    return r
end

local r = Begin(.9)
assert(r._coreRoutePending and plans == 0)
Finish(r)
assert(builds == 3 and plans == 1 and draws == 1 and #r.legs == 7)
assert(r.legs[1].title == "Board the lift" and r.legs[2].title == "Ride the lift to the landing")
assert(r.legs[5].walking.required and r.legs[6].walking.to.transition == "drop")
assert(r.legs[7].title == "Quest" and r.legs[7].x == .9)
assert(jobs[1].opts.z == 10 and ensuredRough == 1)
assert(r.legs[2].routeTravelType ~= "swim" and r.legs[3].routeTravelType == "swim")
assert(r.legs[7].walkingDescription.mode == "swim" and r.legs[7].routeTravelType == nil)
do
    local refresh = NS.RequestRouteGeometryRefresh
    local requests = 0
    NS.RequestRouteGeometryRefresh = function(_, _, done)
        requests = requests + 1; done(true); return true
    end
    local function Poll(y) backend.PollNavigationLeg(r, true, 1, .1, y, 10) end
    Poll(.14); f.drain(1); Poll(.1)
    assert(requests == 0, "A brief deviation started a mesh recovery")
    Poll(.14); f.drain(1.4); Poll(.14)
    assert(requests == 0, "Mesh recovery ignored the confirmation interval")
    f.drain(.2); Poll(.14)
    assert(requests == 1, "A sustained 40-yard deviation did not recover the mesh")
    f.drain(1); Poll(.14)
    assert(requests == 1, "Mesh recovery ignored its eight-second spacing")
    Poll(.1)
    r._mapzerothLastGroundRecoveryAt = nil
    NS.RequestRouteGeometryRefresh = refresh
end
local function Next(record)
    assert(NS.AdvanceActiveRouteLeg(record, record.currentLeg, record._routeAcceptedPlanGeneration, "test"))
end
local deps = r._routeTravelDependencies
Next(r)
assert(r._routeTravelDependencies == deps and not backend.CanAdvanceLeg(r, r.currentLeg))
z = 80
assert(backend.CanAdvanceLeg(r, r.currentLeg))
z = 0
assert(not backend.CanAdvanceLeg(r, r.currentLeg))
assert(not backend.PollNavigationLeg(r, true, 1, .308, .1))
assert(backend.PollNavigationLeg(r, true, 1, .310, .1))
assert(r.currentLegIndex == 3)
z = 10
for _ = 1, 20 do backend.PollNavigationLeg(r, true, 1, .302, .1, 80) end
assert(draws == 1 and #queue == 0, "Movement launched more searches")

-- Replacing a destination retires its queued work before it runs.
local old = Begin(.8)
local active = Begin(.7)
Finish(active)
assert(draws == 2 and NS.GetActiveAuthorityRecord() == active and active.legs[#active.legs].x == .7)
assert(old ~= active)
-- A setting changed while the first walk was in the queue.
r = Begin(.65)
settings.groundDrops = "safe"
optionListener("groundDrops")
Finish(r)
assert(jobs[draws].opts.drops.tier == "safe" and r.legs[#r.legs].x == .65)
local beforeRoughDraw = draws
r = Begin(.655)
settings.groundRough = 2
optionListener("groundRough")
Finish(r)
assert(jobs[draws].opts.rough == 2 and ensuredRough == 2)
assert(draws == beforeRoughDraw + 1, "A superseded offroading draw still ran")
settings.groundRough = 1
optionListener("groundRough")

-- No coverage preserves the graph. A verified failure must not turn
-- into a line straight through the same obstacle.
pack = false
r = Finish(Begin(.61))
assert(#r.legs == 2 and r.legs[1].x == mid.x and not r.legs[1].walking.to.ground)
pack, status = true, "goal off the mesh"
r = Finish(Begin(.62))
assert(#r.legs == 2 and r.legs[1].x == mid.x)
status = "no data"
r = Finish(Begin(.625))
assert(#r.legs == 2 and r.legs[1].x == mid.x)
status = "noroute"
f.behavior.zygor = "success"
r = Begin(.63)
Drain()
assert(r.backend == "zygor" and not r._coreRoutePending)
status = "ok"

-- A future walk is resolved from the actual landing when it becomes active.
transport = true
local before = draws
r = Finish(Begin(.64))
assert(draws == before and r.legs[2].mapzerothGround)
Next(r)
start.x = .255
assert(not backend.CanAdvanceLeg(r, r.currentLeg))
backend.PollNavigationLeg(r)
backend.PollNavigationLeg(r)
assert(#queue == 1)
Drain()
assert(draws == before + 1 and jobs[draws].from[1] == 255 and r.currentLegIndex == 2)
assert(r.legs[1].kind == "ship" and r.currentLeg.walking.to.departure == "lift")
assert(r.legs[#r.legs].title == "Quest")
transport, start.x = false, .1
-- The coordinator owns the landing. Ignore a previous refresh and any
-- number of in-flight map changes, even for a taxi outside the itinerary.
local count = plans
NS.ScheduleActiveRouteRefresh("ZONE_CHANGED")
f.taxi = true
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_LOST")
for map = 2, 4 do
    f.map = map
    NS.NoteRouteEnvironmentChanged("ZONE_CHANGED_NEW_AREA")
end
f.drain(1)
assert(plans == count)
f.taxi, f.map = false, 1
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_GAINED")
f.drain(1)
Finish(r)
assert(plans == count + 1 and r.currentLegIndex == 1)
-- A very short flight can land before a queued refresh runs.
count = plans
NS.ScheduleActiveRouteRefresh("ZONE_CHANGED")
f.taxi = true
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_LOST")
f.taxi = false
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_GAINED")
f.drain(1)
Finish(r)
assert(plans == count + 1, "A refresh queued before boarding survived the landing")

-- Some clients report regained control before clearing the taxi flag.
count = plans
f.taxi = true
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_LOST")
NS.NoteRouteEnvironmentChanged("PLAYER_CONTROL_GAINED")
f.taxi = false
f.drain(1)
Finish(r)
assert(plans == count + 1, "Delayed dismount did not resume planning")

-- A stalled or interrupted native lookup cannot publish late.
r = Begin(.71)
assert(#queue == 1)
f.drain(16)
assert(r.backend == "zygor")
Drain()
assert(r.backend == "zygor")
r = Begin(.72)
f.combat = true
Drain()
assert(r._coreRoutePending)
f.combat = false
f.event("PLAYER_REGEN_ENABLED")
f.drain(0)
Finish(r)

local ground = NS.Internal.MapzerothGround
local function Find(job)
    if ground.WaitForPrices(job) then return end
    return { x = .5 }
end
local hits = 0
local function Complete(point)
    assert(point.x == .5); hits = hits + 1
end
for _, cancel in ipairs({ true, false }) do
    nav:Sliced(function() end, function() end, nil, "prices")
    local result, stop = ground.Search(addon, Find, Complete)
    assert(result == "pending")
    if cancel then stop() end
    Drain()
    assert(hits == (cancel and 0 or 1))
end
assert(ground.Search(addon, Find, Complete).x == .5 and hits == 1)

do
    local loads, prices, completed = 0, 0, 0
    local function Lookup(job)
        if loads < 2 then
            nav:Sliced(function() loads = loads + 1 end, function() end, nil, "load")
        elseif prices == 0 then
            nav:Sliced(function() prices = prices + 1 end, function() end, nil, "prices")
        end
        if ground.WaitForPrices(job) then return end
        return { x = .9 }
    end
    assert(ground.Search(addon, Lookup, function(point)
        assert(point.x == .9); completed = completed + 1
    end) == "pending")
    Drain()
    assert(loads == 2 and prices == 1 and completed == 1)
    local failures = 0
    local function MovingLookup(job)
        nav:Sliced(function() end, function() end, nil, "prices")
        if ground.WaitForPrices(job) then return end
        error("Provisional prices escaped the bounded wait")
    end
    assert(ground.Search(addon, MovingLookup, function(point)
        assert(not point); failures = failures + 1
    end) == "pending")
    Drain()
    assert(failures == 1)
end

-- Identical geometry with a different offroading variant is a new query.
-- The native router can finish an old load and then queue the requested pack.
do
    local section = assert(ground.Section(addon, { start, { id = "roughGoal", mapID = 1, x = .99, y = .1 } }, { 1 }, 1))
    local ctx = addon:GetPlayerContext()
    local function Draw()
        local points
        ground.Draw({ nav = nav, failed = function(reason) error(reason) end }, addon, section, ctx,
            function(value, reason) points = assert(value, reason) end)
        Drain()
        assert(points)
        return points
    end
    local originalEnsure = nav.Ensure
    local before = draws
    Draw(); Draw()
    assert(draws == before + 1 and ensuredRough == 1, "Repeated ground drawing missed the cache")
    settings.groundRough = 2
    local loads = 0
    local waiting = false
    replaceMethod(nav, "Ensure", function(self, c, quiet, rough)
        assert(rough == 2)
        if loads < 2 then
            if not waiting then
                waiting = true
                nav:Sliced(function() loads = loads + 1 end, function() waiting = false end, nil, "load")
            end
            return nil
        end
        return originalEnsure(self, c, quiet, rough)
    end)
    Draw(); Draw()
    assert(loads == 2 and ensuredRough == 2 and draws == before + 2 and jobs[draws].opts.rough == 2)
    nav.Ensure = originalEnsure
    continent.rough[2] = false
    Draw()
    assert(draws == before + 3, "Unavailable variant reused the loaded variant's geometry")
    continent.rough[2] = {}
    settings.groundRough = 1
end
-- Player height matters even when a lift moves between identical map points.
r = Begin(.735)
z = 80
Finish(r)
assert(jobs[draws].opts.z == 80)
z = 10

-- A continent covers both zones. It should only be used between them,
-- even if the last successful projection used the parent map.
local originalProject, originalMap = addon.Navigation.MapPoint, C_Map
C_Map = { GetMapInfo = function(id) return { parentMapID = id ~= 100 and 100 or 0 } end }
addon.Navigation.MapPoint = function(point, map)
    local x = point.world.x
    if map == 100 or map == 1 and x < 300 or map == 2 and x > 303 then
        return x / 1000, point.world.y / 1000
    end
end
mid.mapID = 2
r = Finish(Begin(.738))
assert(r.legs[1].walking.to.mapID == 100 and r.legs[4].walking.to.mapID == 2)
mid.mapID = 1
addon.Navigation.MapPoint, C_Map = originalProject, originalMap

-- The clickable boat may be removed from the native graph while the walk to
-- it is drawing, or while waiting at its boarding location.
do
    local edges, meets, getContext, planEntry = addon.Edges, addon.MeetsRequirements, addon.GetPlayerContext,
        addon.Journey.PlanEntry
    local quest = true
    local clickPlans = 0
    addon.Edges = { { method = "rowboat", from = mid.id, to = "goal", requirements = { questInLog = 79242 } } }
    addon.GetPlayerContext = function()
        local ctx = getContext()
        ctx.questInLog = function(id) return id == 79242 and quest end
        return ctx
    end
    addon.MeetsRequirements = function(_, requirements, ctx)
        return not requirements or ctx.questInLog(requirements.questInLog)
    end
    replaceMethod(addon.Journey, "PlanEntry", function(_, session, entry)
        clickPlans = clickPlans + 1
        local walk = {
            method = "walk",
            nodeID = quest and mid.id or entry.dest.id,
            path = { session.start, quest and mid or entry.dest }
        }
        if not quest then return { steps = { walk } } end
        return {
            steps = { walk, {
                method = "rowboat",
                fromID = mid.id,
                nodeID = entry.dest.id,
                path = { mid, entry.dest }
            } }
        }
    end)
    r = Begin(.765)
    assert(r._coreRoutePending and clickPlans == 1)
    quest = false
    Finish(r)
    assert(clickPlans == 2, "The quest changed after native planning without a fresh plan")
    for _, leg in ipairs(r.legs) do assert(leg.kind ~= "portal", "Obsolete boat was published") end

    quest = true
    r = Finish(Begin(.766))
    while r.currentLeg.kind ~= "portal" do Next(r) end
    assert(r.currentLeg.routeTravelType == "ship" and r.currentLeg.transportDestination)
    quest = false
    f.event("QUEST_LOG_UPDATE"); f.drain(.36); Drain()
    for _, leg in ipairs(r.legs) do assert(leg.kind ~= "portal", "Removed quest retained the boat") end
    addon.Edges, addon.MeetsRequirements, addon.GetPlayerContext, addon.Journey.PlanEntry = edges, meets, getContext,
        planEntry
end

-- The planner distinguishes a charged transporter from one still in
-- the inventory with no uses left. Walking must not rescan the itinerary.
settings.groundRouter = false
replaceMethod(addon.Journey, "PlanEntry", function(_, session, entry)
    return {
        steps = {
            { method = "walk", nodeID = mid.id, path = { session.start, mid } },
            {
                method = "teleport",
                fromID = mid.id,
                nodeID = entry.dest.id,
                path = { mid, entry.dest },
                source = { itemID = 222, charges = true }
            },
        }
    }
end)
---@type number?
local uses = 1
C_Item = {
    GetItemCount = function(id, bank, includeUses)
        assert(id == 222 and not bank and includeUses)
        return uses
    end,
    GetItemCooldown = function() return 0, 0 end,
}
r = Finish(Begin(.74))
local dependencies = r._routeTravelDependencies
local dep = assert(dependencies[1])
assert(dep.requiresCharges and NS.ProbeRouteTravelDependency(r, dep) == "ready")
Next(r)
assert(r._routeTravelDependencies == dependencies and r.currentLeg.specialAction.routeDependency.requiresCharges)
uses = 0
assert(NS.ProbeRouteTravelDependency(r, dep) == "unavailable")
uses = nil
assert(NS.ProbeRouteTravelDependency(r, dep) == "unknown")
Next(r)
assert(#r._routeTravelDependencies == 0)
print("Mapzeroth prices, landing, cancellation, settings, coverage, searches, charges and transition gates passed")
