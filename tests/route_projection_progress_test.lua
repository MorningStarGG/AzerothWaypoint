-- Passed route legs may remain in route history, but must never be published
-- again as TomTom pins after their carrier has advanced.
local NS = { State = { routing = {} }, Internal = {}, RouteQueueInternal = {} }
AzerothWaypointNS = NS
local routing, Queue = NS.State.routing, NS.RouteQueueInternal
GetTime = function() return 100 end
assert(loadfile("bridge/routing/queues/state.lua"))()
Queue.GetTimeSafe = GetTime
Queue.TrimString = function(v) return v end
Queue.EnsureQueueState = function() return routing end
Queue.SameWaypointCoords = function(am, ax, ay, bm, bx, by) return am == bm and ax == bx and ay == by end
NS.Signature = function(map, x, y) return map .. ":" .. x .. ":" .. y end
local pins, adds, removes = {}, 0, 0
TomTom = {
    AddWaypoint = function(_, map, x, y, opts)
        adds = adds + 1
        local uid = { map = map, x = x, y = y, opts = opts, title = opts.title, fromAWP = opts.fromAWP }
        pins[uid] = true
        return uid
    end,
    RemoveWaypoint = function(_, uid)
        pins[uid] = nil; removes = removes + 1
    end,
}
assert(loadfile("bridge/routing/queues/projection.lua"))()
assert(loadfile("bridge/routing/carrier_tomtom.lua"))()
local record = { mapID = 1, x = .8, y = .8, title = "Final", currentLegIndex = 1, legs = {} }
for i = 1, 4 do
    record.legs[i] = {
        mapID = 1,
        x = i * .2,
        y = i * .2,
        title = "Leg " .. i,
        routeLegKind = i == 4 and "destination" or "carrier",
        kind = "movement"
    }
end
local queue = { id = "fixture" }
local function publish(index)
    record.currentLegIndex = index
    routing.activeQueueProjection = Queue.BuildRouteProjection(queue, record)
    routing.activeQueueKey = queue.id
    assert(NS.PublishQueueProjectionPins())
    local count = 0
    for uid in pairs(pins) do
        count = count + 1
        assert(uid.x > record.legs[index].x, "A passed/head leg was republished as a map/minimap pin")
    end
    assert(count == 4 - index, "Future route pin disappeared")
    assert(#routing.activeQueueProjection.entries == 4, "Pin cleanup destroyed route history")
end
publish(1)
local firstPins = {}
for uid in pairs(pins) do firstPins[uid.x] = uid end
publish(2)
assert(pins[firstPins[3 * .2]] and pins[firstPins[.8]], "Advancement rebuilt unchanged future pins")
assert(routing.activeQueueProjection.entries[1].isPassed, "Passed leg lost its projection state")
local beforeAdds, beforeRemoves = adds, removes
assert(NS.PublishQueueProjectionPins())
assert(adds == beforeAdds and removes == beforeRemoves, "Unchanged pin projection churned TomTom waypoints")
publish(3)

-- Persistent destination queues apply the same filter to their travel legs,
-- while preserving the other top-level queued destinations.
queue.items = { { mapID = 1, x = .8, y = .8, title = "Final" }, { mapID = 2, x = .5, y = .5, title = "Next destination" } }
queue.activeItemIndex = 1
local projection = Queue.BuildDestinationQueueProjection(queue, record)
assert(#projection.publishedEntries == 2, "Destination queue retained passed legs or lost a future destination")
assert(projection.publishedEntries[1].mapID == 1 and projection.publishedEntries[1].x == .8)
assert(projection.publishedEntries[2].mapID == 2, "Top-level queued destination was removed")
routing.activeQueueProjection = projection
NS.PublishQueueProjectionPins()
assert(removes > 0, "Old projection UIDs were never removed")

-- A path and its future pins are shared while their display inputs agree.
-- Include native updates that keep the same leg, item and snapshot tables.
do
    local builds = 0
    local build = Queue.BuildProjectionEntry
    Queue.BuildProjectionEntry = function(...)
        builds = builds + 1; return build(...)
    end
    local long = { mapID = 1, x = 1, y = .5, title = "Guide", currentLegIndex = 1, legs = {} }
    for i = 1, 100 do
        long.legs[i] = { mapID = 1, x = i / 100, y = .5, title = "Walk", routeLegKind = "carrier" }
    end
    long.legs[100].routeLegKind = "destination"
    local active = { mirrorTitle = "Current", contentSig = "stable" }
    local ctx = { source = "guide", activePresentation = active, finalSnapshot = { mirrorTitle = "Final" } }
    local first = Queue.BuildRouteProjection(queue, long, ctx)
    routing.activeQueueProjection = first
    local future = NS.GetActiveQueuePublishedEntries()
    for i = 1, 50 do
        assert(Queue.BuildRouteProjection(queue, long, ctx) == first)
        assert(NS.GetActiveQueuePublishedEntries() == future)
    end
    assert(builds == 100, "Stable route rebuilt entries")
    long.legs[60].title = "Bridge"
    local changed = Queue.BuildRouteProjection(queue, long, ctx)
    assert(changed.entries[60].title == "Bridge" and first.entries[60].title == "Walk")
    long.legs[60].x = .594
    assert(Queue.BuildRouteProjection(queue, long, ctx).entries[60].x == .594)
    active.iconHintQuestID = 42
    assert(Queue.BuildRouteProjection(queue, long, ctx).entries[1].iconHintQuestID == 42)
    local manual = Queue.BuildDestinationQueueProjection(queue, long)
    assert(Queue.BuildDestinationQueueProjection(queue, long) == manual)
    queue.items[2].title = "Renamed"
    assert(Queue.BuildDestinationQueueProjection(queue, long).publishedEntries[100].title == "Renamed")
    local progress = "0/3"
    long.meta = { manualQuestID = 42 }
    NS.ResolveQuestPresentation = function() return { title = progress } end
    assert(Queue.BuildRouteProjection(queue, long).entries[100].title == "0/3")
    progress = "1/3"
    assert(Queue.BuildRouteProjection(queue, long).entries[100].title == "1/3")
    long.meta.mapPinInfo = { icon = { id = 10 } }
    local pinned = Queue.BuildRouteProjection(queue, long)
    long.meta.mapPinInfo.icon.id = 11
    assert(Queue.BuildRouteProjection(queue, long).entries[1].mapPinInfo.icon.id == 11)
    assert(pinned.entries[1].mapPinInfo.icon.id == 10)
    local snapshot = Queue.ResolveGuideFinalProjectionSnapshot(long)
    assert(snapshot == Queue.ResolveGuideFinalProjectionSnapshot(long))
    long.iconHintQuestID = 55
    assert(Queue.ResolveGuideFinalProjectionSnapshot(long).iconHintQuestID == 55 and snapshot.iconHintQuestID == nil)
end
print("Route pin removal, future pins, stable publication and destination queue projection passed")
