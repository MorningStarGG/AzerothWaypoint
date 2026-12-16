local root = dofile("tests/native_path.lua")("forever", "Mapzeroth/")
dofile("tests/mapzeroth_backend_test.lua")
local addon = MapzerothAddon
assert(loadfile(root .. "Data/Forever/Nodes_Kalimdor.lua"))("Mapzeroth", addon)
assert(loadfile(root .. "Data/Forever/Nodes_EasternKingdoms.lua"))("Mapzeroth", addon)
assert(loadfile(root .. "World.lua"))("Mapzeroth", addon)
addon.World:Build()
local f = dofile("tests/route_planning_fixture.lua")("mapzeroth", true)
local NS = f.NS
assert(loadfile("bridge/routing/backends/mapzeroth_ground.lua"))()
assert(loadfile("bridge/routing/backends/mapzeroth.lua"))()
local progress = NS.Internal.RouteProgress
local from, to, kind, finalAtDock
addon.GetPlayerStart = function() return from end
addon.PlaceAt = function(_, map, x, y) return { id = "final", mapID = map, x = x, y = y } end
addon.Journey.Build = function(_, ctx, start) return { ctx = ctx, start = start } end
addon.Journey.PlanEntry = function(_, _, entry)
    local steps = { { method = kind, fromID = from.id, nodeID = to.id, path = { from, to } } }
    if not finalAtDock then
        steps[2] = { method = "walk", nodeID = entry.dest.id, path = { to, entry.dest } }
    end
    return { steps = steps }
end

local function Verify(pass, sourceID, landingID, finishAtDock)
    kind, finalAtDock = pass, finishAtDock
    from, to = assert(addon.World:GetNode(sourceID)), assert(addon.World:GetNode(landingID))
    local at = from
    f.map = from.mapID
    NS.GetPlayerWaypointDistance = function(map, x, y)
        return map == at.mapID and x == at.x and y == at.y and 0 or 1000
    end
    local record = f.start(to.mapID, to.x, to.y + (finalAtDock and 0 or .02), "After transport")
    f.drain(1)
    progress.EnsureLeg(record)
    local leg = assert(record.currentLeg)
    assert(record.backend == "mapzeroth" and leg.kind == kind and leg.routeLegKind == "carrier")
    assert(leg.mapID == from.mapID and leg.x == from.x and leg.y == from.y)
    assert(leg.transportDestination.mapID == to.mapID and leg.transportDestination.x == to.x
        and leg.transportDestination.y == to.y)
    assert(not progress.PollLeg(record, "manual", "ground", from.mapID, from.x, from.y))
    at, f.map = to, to.mapID
    assert(progress.PollLeg(record, "manual", "ground", to.mapID, to.x, to.y))
    assert(record.currentLeg.routeLegKind == "destination" and record.currentLegIndex == 2)
end

Verify("ship", "DOCK_FORGOTTENCOAST", "DOCK_FEATHERMOON", false)
Verify("ship", "DOCK_FEATHERMOON", "DOCK_FORGOTTENCOAST", true)
Verify("ship", "DOCK_STEAMWHEEDLE", "DOCK_POWDERFUSE", false)
Verify("zeppelin", "ZEPPELIN_ORGRIMMAR_TIRISFAL", "ZEPPELIN_TIRISFAL_ORGRIMMAR", false)
Verify("transition", "PORTAL_RUTTHERAN_DARNASSUS", "PORTAL_DARNASSUS_RUTTHERAN", false)
Verify("transition", "PORTAL_DARNASSUS_RUTTHERAN", "PORTAL_RUTTHERAN_DARNASSUS", false)
Verify("tram", "TRAM_IRONFORGE", "TRAM_STORMWIND", false)

print("Mapzeroth transports retain boarding and arrival, including both Feathermoon ferry directions")
