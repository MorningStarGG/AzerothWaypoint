local f = assert(loadfile("tests/polestar_presentation_test.lua"))()
local NS, r, backend, routing = AzerothWaypointNS, f.runtime, f.backend, f.routing
local target, run = f.target, f.run
local now = 200
GetTime = function() return now end
local c, wx, wy, observedRide, carried = 1, 0, 0, nil, false
r.Compat.GetPlayerWorldPosition = function() return c, wx, wy end
r.Transit.Riding = function() return observedRide end
r.Transit.Carried = function() return carried end
local from = { c = 1, wx = 0, wy = 0, map = 1, name = "Departure" }
local to = { c = 2, wx = 700, wy = 800, map = 2, name = "Receiving dock" }
local transport = { kind = "zeppelin", a = from, b = to }
r.Nav.GetTravelData = function()
    return {
        transports = { transport, {
            kind = "zeppelin",
            a = from,
            b = { c = 2, wx = 20, wy = 100, map = 2, name = "Other dock" }
        } }
    }
end
local goal = target("Beyond the dock"); goal.mapID = 2
local record = run(goal, function()
    return { {
        kind = "zeppelin",
        from = from,
        to = to,
        transport = transport,
        label = "Board the zeppelin",
        rideLabel = "Riding to the receiving dock",
        ride = 65
    } }
end)
local leg, generation = record.currentLeg, record._routeAcceptedPlanGeneration
assert(leg.polestarRide and leg.polestarRide.shared and routing.carrierState.mapID == 1)
wx = 75; NS.RecomputeCarrier()
assert(record.currentLeg == leg and routing.carrierState.mapID == 1, "Walking away from the dock was treated as boarding")
wx = 2; NS.RecomputeCarrier()
wx, carried = 80, true
observedRide = { kind = "zeppelin", dock = "Other dock", arriveIn = 44 }
NS.RecomputeCarrier()
assert(routing.carrierState.mapID == 1 and not backend.GetTransportStatus(record), "Wrong ride changed the carrier")
local matchingRide = { kind = "zeppelin", route = "loop", dock = "Receiving dock", arriveIn = 59 }
observedRide = matchingRide
NS.RecomputeCarrier()
local title, deadline = backend.GetTransportStatus(record)
assert(title == "Riding to the receiving dock" and deadline == GetTime() + 59)
assert(routing.carrierState.mapID == 2 and routing.carrierState.title == title)
local speed, wet, left = 0, false, 0
r.Compat.GetPlayerSpeed = function() return speed end
r.Compat.IsSwimming = function() return wet end
local refresh = NS.ScheduleActiveRouteRefresh
NS.ScheduleActiveRouteRefresh = function(reason)
    if reason == "polestar_transport_left" then left = left + 1 else refresh(reason) end
end
observedRide = { kind = "zeppelin", route = "loop", dock = "Other dock" }
backend.PollNavigationLeg(record, true, c, wx, wy)
assert(backend.GetTransportStatus(record) and left == 0, "The next stop changed on the same ride")
observedRide, carried, speed = nil, false, 7
backend.PollNavigationLeg(record, true, c, wx, wy)
now = now + 2
observedRide, carried = matchingRide, true
backend.PollNavigationLeg(record, true, c, wx, wy)
assert(backend.GetTransportStatus(record) and left == 0, "A slow sample lost an active ride")
observedRide, carried = nil, false
backend.PollNavigationLeg(record, true, c, wx, wy)
now = now + 4
backend.PollNavigationLeg(record, true, c, wx, wy)
assert(backend.GetTransportStatus(record) and left == 0)
now = now + 1
backend.PollNavigationLeg(record, true, c, wx, wy)
assert(not backend.GetTransportStatus(record) and left == 1)
local function boardAgain()
    backend.PollNavigationLeg(record, true, c, 0, 0)
    observedRide, carried, wet = matchingRide, true, false
    backend.PollNavigationLeg(record, true, c, wx, wy)
    assert(backend.GetTransportStatus(record))
end
boardAgain()
wet = true
backend.PollNavigationLeg(record, true, c, wx, wy)
assert(not backend.GetTransportStatus(record) and left == 2)
boardAgain()
NS.ScheduleActiveRouteRefresh = refresh
c, wx, wy = 2, 150, 200
NS.RecomputeCarrier()
assert(record.currentLeg == leg and record._routeAcceptedPlanGeneration == generation,
    "A map crossing skipped the receiving dock")
wx, wy = 700, 800
NS.RecomputeCarrier()
assert(record.currentLeg ~= leg and not backend.GetTransportStatus(record))
print("Polestar transport progress, carrier and arrival passed")
