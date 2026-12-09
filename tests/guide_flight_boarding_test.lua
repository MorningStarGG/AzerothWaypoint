-- Real planner and taxi-window entry points. The master observations, the
-- available ticket, and the native step are independent parts of this fixture.
local f = dofile("tests/route_planning_fixture.lua")("direct", true)
local NS = f.NS
NS.RecomputeCarrier = function()
    local record = NS.GetActiveAuthorityRecord()
    if record then NS.Internal.RouteProgress.EnsureLeg(record) end
end
local map, px, landing = 1, .11, { nodeID = 42, name = "Landing, Zone", position = { x = .8, y = .2 } }
NS.GetPlayerMapID = function() return map end
NS.GetPlayerMapPosition = function() return map, px, .2 end
NS.GetPlayerWaypointDistance = function(m, x) if map == m then return math.abs(px - x) * 1000 end end
C_TaxiMap = { GetTaxiNodesForMap = function() return { landing } end }
dofile("bridge/flightmap_window.lua")
dofile("bridge/flightmap_match.lua")
dofile("bridge/flightmap_departures.lua")
local w = NS.Internal.TaxiWindow
local step, current, acquired = {}, true, false
local provider = {
    isLoaded = function() return true end,
    getVisibilityState = function() return "visible" end,
    getFlightInstruction = function()
        if current and not acquired then return step, 42, "Landing" end
    end,
}
NS.RegisterGuideTargetProvider("rxp", provider)
NS.State.routing.activeGuideProvider = "rxp"
local function observe(id, offers)
    local nodes, byID = {}, {}
    for _, dest in ipairs(offers) do
        local n = { name = dest.name, nodeID = dest.nodeID }
        nodes[#nodes + 1], byID[n.nodeID] = n, n
    end
    w.ObserveDepartures({ sourceNodeID = id, source = { name = "Master " .. id }, reachable = nodes, reachableByID = byID })
end
observe(5, { landing })
local function start()
    assert(NS.RouteViaBackend(map, .8, .2, "Fly to Landing", nil, {
        authority = "guide",
        guideProvider = "rxp",
        guideTarget = { guideStepIdentity = "guide/1" }
    }))
    f.drain()
    return NS.State.routing.guideRouteStates.rxp
end
px = .20
local record = start()
assert(NS.GetActiveAuthorityRecord() == record)
assert(w.GuideTicketName("Landing\239\188\140Zone", "landing"), "Localized settlement separator lost its ticket")
-- Another master is closer after going off the guide's expected approach.
px = .45
observe(7, { landing })
px = .425
assert(w.FindGuideBoarding(record, NS.GetActiveGuideTravelIntent()).id == 7)
observe(7, {})
px = .20
assert(record.currentLeg.guideBoarding == 5 and record.currentLeg.x == .11,
    "Current planner did not approach observed master")
local function replace(x)
    local endLeg = NS.RouteSpecials.MakeDestinationLeg("direct", 1, x, .2, "Walk")
    return NS.ReplaceActiveRouteLegs(record, record.currentLeg, record._routeAcceptedPlanGeneration, { endLeg })
end
assert(not replace(.12), "Walking refinement displaced the boarding point")
assert(replace(.11) and record.currentLeg.guideBoarding == 5, "Walking refinement lost the boarding hold")
assert(record.target.x == .8 and record._routePlanning.activeBoarding, "Approach replaced guide destination")
assert(not NS.Internal.RouteProgress.PollLeg(record, "guide") and record.currentLeg.guideBoarding,
    "Boarding advanced the guide")
f.taxi = true
NS.NoteRoutePlanningEnvironment("PLAYER_CONTROL_LOST")
current, px, f.taxi = false, .80, false
NS.NoteRoutePlanningEnvironment("PLAYER_CONTROL_GAINED")
f.drain()
assert(record.currentLeg.x == .8 and not record.currentLeg.guideBoarding)
current, px = true, .20
local function refresh()
    NS.RequestRoutePlan(record, "direct", nil, "initial")
    f.drain()
end
local delayed
f.behavior.direct = function(a)
    if a.boarding then
        delayed = a; return "pending"
    end
    return a:Complete({ status = "success", legs = { NS.RouteSpecials.MakeDestinationLeg("direct", a.mapID, a.x, a.y, a.title) } })
end
refresh()
assert(delayed and record.currentLeg.x == .8, "Guide destination disappeared during approach calculation")
local function finish(a)
    a:Complete({ status = "success", legs = { NS.RouteSpecials.MakeDestinationLeg("direct", a.mapID, a.x, a.y, a.title) } })
    f.drain()
end
step = {}
finish(delayed)
assert(not record.currentLeg.guideBoarding, "Late approach committed to a new step at the same location")
refresh()
delayed:Complete({ status = "failed", reason = "no_walk" })
f.drain()
assert(record.currentLeg.x == .8 and not record.currentLeg.guideBoarding and not record._corePlanning)
delayed = nil
refresh()
assert(not delayed, "Unchanged failed approach triggered another search")
f.px = f.px + 120
refresh()
assert(delayed, "Moving to a different approach never retried the departure")
delayed:Complete({ status = "failed", reason = "no_walk" })
f.drain()
-- A live visit disproves the old observation even if APR still remembers it.
px = .11
observe(5, {})
px = .2
assert(not w.FindGuideBoarding(record, NS.GetActiveGuideTravelIntent()))
local mock = {
    GetSnapshotKey = function() return "build" end,
    IsNodeAvailable = function() return true end,
    IsFlightMasterCandidate = function() return true end,
    GetNode = function() return {} end,
    GetNodeName = function() return "Second master" end,
    GetNodeMapPosition = function() return { mapID = map, x = .12, y = .2 } end,
}
APR = { PlayerID = "Me", taxiData = mock, HasTaxiNode = function() return true end }
APRData = { Me = { NavigationTaxi = { build = { offers = { [5] = { [42] = {} }, [6] = { [42] = { legacy = true } } } } } } }
local get = function() return w.FindGuideBoarding(record, NS.GetActiveGuideTravelIntent()) end
assert(not get(), "Legacy or superseded ticket selected")
APRData.Me.NavigationTaxi.build.offers[6][42] = { priceCopper = 10 }
assert(get().id == 6, "Current character's verified APR offer was missed")
APR.PlayerID = "Other"
assert(not get(), "Borrowed another character's flight paths")
acquired = true
assert(not NS.GetActiveGuideTravelIntent())
assert(not w.IsWalkingItinerary({ { kind = "walk", walking = { required = true } }, { kind = "destination" } }))
assert(not w.IsWalkingItinerary({ { kind = "portal" }, { kind = "destination" } }))
print("Guide flight boarding: current planner, directed offers, stale approach, source arbitration and landing passed")
