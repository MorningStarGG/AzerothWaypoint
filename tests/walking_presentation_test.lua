-- The formatter has no movement, planner or native database dependency.
AzerothWaypointNS = { Internal = {} }
assert(loadfile("integrations/guides/presentation.lua"))()
assert(loadfile("bridge/routing/walking_presentation.lua"))()
local NS = AzerothWaypointNS
local display = NS.Internal.RouteWalkingPresentation
local final = { routeLegKind = "destination" }
local leg = { routeLegKind = "carrier", kind = "movement", mapID = 1, x = .2, y = .3, title = "Follow the path" }
local record = { authority = "guide", type = "guide", title = "Turn in 'Journey'", target = { guideStepIdentity = "a" } }
NS.Internal.GuidePresentation.SetDestinationContext(record.target, "Cairne Bloodhoof", "npc", "turnin", nil, record
    .title)
display.Describe(leg, "path", final)
local shown = display.Resolve(record, leg)
assert(shown.title == "Follow the path toward Cairne Bloodhoof" and shown.subtext == record.title)
for _ = 1, 100 do assert(display.Resolve(record, leg) == shown, "Unchanged walking display was rebuilt") end
record.title = "Turn in 'Another quest'"
record.target.destinationPurpose = record.title
local nextShown = display.Resolve(record, leg)
assert(nextShown ~= shown and nextShown.title == shown.title and nextShown.subtext == record.title)
assert(leg.title == "Follow the path" and leg.x == .2 and leg.y == .3, "Display rewrote navigation inputs")

local departure = { routeLegKind = "carrier" }
display.Describe(leg, "path", departure, "Thunder Bluff flight master", "Walk to the flight master")
shown = display.Resolve(record, leg)
assert(shown.title == "Walk to the flight master" and shown.subtext == record.title)
leg.walkingDescription.instruction = "Board the tram"
assert(display.Resolve(record, leg).title == "Board the tram", "An edited walking instruction stayed cached")
leg.walkingDescription.instruction = "Walk to the flight master"
record.target.destinationName = "Another NPC"
assert(display.Resolve(record, leg).title == shown.title, "Final NPC replaced an intermediate approach")
display.Describe(leg, "path", final, nil, "Ride the elevator up")
assert(display.Resolve(record, leg).title == "Ride the elevator up")
display.Describe(leg, "path", final)
record.target.destinationName = nil
assert(display.Resolve(record, leg).title == "Follow the path to the quest giver")
record.target.destinationAction = nil
assert(display.Resolve(record, leg).title == "Follow the path")
record.target.destinationName = "凯恩·血蹄"
assert(display.Resolve(record, leg).title == "Follow the path toward 凯恩·血蹄")

local manual = { authority = "manual", type = "manual", title = "My camp" }
assert(display.Resolve(manual, leg).title == "Follow the path toward My camp")
assert(not display.Resolve(manual, leg).subtext, "Manual name was repeated as its purpose")
manual.identity = { destinationKind = "corpse" }
assert(display.Resolve(manual, leg).title == "Follow the path toward your corpse"
    and not display.Resolve(manual, leg).subtext, "Corpse adopted suspended guide context")
local reads = 0
NS.ResolveQuestPresentation = function()
    reads = reads + 1
    return { title = "Turn in 'Journey'", action = "turnin" }
end
manual.identity, manual.manualQuestID = nil, 9
assert(display.Resolve(manual, leg).title == "Follow the path to the quest giver"
    and display.Resolve(manual, leg).subtext == "Turn in 'Journey'")
assert(loadfile("interface/queue/model.lua"))()
local model = NS.Internal.QueueUI
local before = reads
local title, detail = model.BuildDetailEntryTexts({
    entryType = "travel",
    manualQuestID = 9,
    mapID = 1,
    x = .2,
    y = .3,
    title = "Walk to the flight master",
    subtext = "Turn in 'Journey'"
})
assert(title == "Walk to the flight master" and detail:find("Turn in 'Journey'", 1, true) and reads == before,
    "Queue details replaced a travel instruction with its quest title")
title = model.BuildDetailEntryTexts({
    entryType = "final_destination",
    manualQuestID = 9,
    mapID = 1,
    x = .2,
    y = .3,
    title =
    "Old quest text"
})
assert(title == "Turn in 'Journey'" and reads == before + 1, "Final quest details stopped using quest presentation")
local replaceMethod = dofile("tests/replace_method.lua")
replaceMethod(NS, "ResolveQuestPresentation", function()
    return { title = "Turn in 'Journey'", subtext = "Speak to the quest giver" }
end)
title, detail = model.BuildDetailEntryTexts({
    entryType = "final_destination",
    manualQuestID = 9,
    mapID = 1,
    x = .2,
    y = .3,
    movementInstruction = "Swim to the quest giver"
})
assert(title == "Turn in 'Journey'" and detail:find("Swim to the quest giver", 1, true)
    and detail:find("Speak to the quest giver", 1, true))
leg.routeLegKind = "destination"
assert(not display.Resolve(record, leg), "Final presentation was replaced by walking text")
local retainedLeg = { routeLegKind = "carrier" }
display.Describe(retainedLeg, "path", final)
local owners = setmetatable({}, { __mode = "k" })
do
    local temporary = { type = "manual", title = "Temporary target" }
    owners[temporary] = true
    display.Resolve(temporary, retainedLeg)
end
collectgarbage("collect")
assert(next(owners) == nil, "A retained leg display kept a discarded authority alive")
assert(loadfile("bridge/routing/walking.lua"))()
local walking = NS.Internal.RouteWalking
GetTime = function() return 100 end
NS.GetWorldPositionFromMapCoords = function(_, x, y) return 1, x * 100, y * 100 end
local approach = { approachMapID = 1, approachX = .4, approachY = .2, approachHeight = 12 }
local bend = { routeLegKind = "carrier" }
walking.Bind(bend, {}, { c = 1, wx = 0, wy = 20, z = 12 }, { c = 1, wx = 80, wy = 20, z = 12 }, false)
walking.ApplyGuideApproach({ bend }, approach)
assert(bend.guideApproach and not bend.walking.required)
NS.ResolveUserWaypointMapCoordsFromWorldPosition = function(x, y, map) return map, x / 100, y / 100 end
local endpoint = { routeLegKind = "destination" }
local points = {
    { c = 1, wx = 0,  wy = 20, z = 12, mapID = 1, x = 0,  y = .2 },
    { c = 1, wx = 80, wy = 20, z = 12, mapID = 1, x = .8, y = .2 },
}
local fixed = walking.BuildFixedLegs(points, endpoint, "fixture", nil, approach)
assert(#fixed == 2 and fixed[1].x == .4 and not fixed[1].walking.required and fixed[#fixed] == endpoint,
    "A verified approach should split only the existing path")
local swimEndpoint = { routeLegKind = "carrier", routeTravelType = "ride" }
local swimPoints = {
    { c = 1, wx = 0,  wy = 20, z = 12, mapID = 1, x = 0,  y = .2, swim = true },
    { c = 1, wx = 80, wy = 20, z = 12, mapID = 1, x = .8, y = .2 },
}
local swimLegs = walking.BuildFixedLegs(swimPoints, swimEndpoint, "mapzeroth", nil, approach)
assert(#swimLegs == 2 and swimLegs[1].routeTravelType == "swim" and swimLegs[2].routeTravelType == "swim",
    "Splitting a swimming section lost the swim classification")
approach.approachHeight = 80
walking.ApplyGuideApproach({ bend }, approach)
assert(not bend.guideApproach, "An approach on another floor took over this walk")
approach.approachHeight, approach.approachX = 12, -.5
walking.ApplyGuideApproach({ bend }, approach)
assert(not bend.guideApproach, "A passed approach was added back to the walk")
print("Walking display naming, purpose, cache, missing/localized names and ownership passed")
