local fixture = assert(loadfile("tests/mapzeroth_presentation_test.lua"))()
local NS, routing, backend = fixture.NS, fixture.routing, fixture.backend

-- Load the installed PlaceAt implementation with equivalent coordinates on
-- the Dun Morogh and Ironforge maps. AWP still owns the original destination.
local NativePath = dofile("tests/native_path.lua")
local addon = MapzerothAddon
local function vector(x, y)
    return { GetXY = function() return x, y end }
end
CreateVector2D = vector
Enum = { UIMapType = { Zone = 3, Dungeon = 4 } }
addon.World.GetContainerForMap = function() return true end
addon.RoadData = nil
for _, client in ipairs({ "forever", "retail" }) do
    local zone, city = 27, 87
    if client == "forever" then zone, city = 1426, 1455 end
    local cityType, worldAvailable, intent = Enum.UIMapType.Zone, true, nil
    local function mapXY(id, x, y)
        if id == zone then return x * 1000, y * 1000 end
        return 400 + x * 200, 400 + y * 200
    end
    NS.IsWoWForever = function() return client == "forever" end
    NS.ResolveInstanceRouteIntent = function() return intent end
    NS.GetWorldPositionFromMapCoords = function(id, x, y)
        if worldAvailable then return 0, mapXY(id, x, y) end
    end
    C_Map = {
        GetMapInfo = function(id) return { mapID = id, mapType = id == zone and Enum.UIMapType.Zone or cityType } end,
        GetMapInfoAtPosition = function(id) if id == zone then return C_Map.GetMapInfo(city) end end,
        GetWorldPosFromMapPos = function(id, point) return 0, vector(mapXY(id, point:GetXY())) end,
        GetMapPosFromWorldPos = function(_, point, id)
            assert(id == city)
            local x, y = point:GetXY()
            return city, vector((x - 400) / 200, (y - 400) / 200)
        end,
    }
    addon.TravelGraph.WorldPosition = function(point)
        local x, y = mapXY(point.mapID, point.x, point.y)
        return x, y, 0
    end
    assert(loadfile(NativePath(client, "Mapzeroth/Location.lua")))("Mapzeroth", addon)
    local start = { id = "YOU", mapID = city, x = .1, y = .1 }
    addon.GetPlayerStart = function() return start end
    local goal = {
        mapID = zone,
        x = .5,
        y = .5,
        title = "Turn in the Ironforge quest",
        subtext = "Talk to the quest giver",
        guideProvider = "zygor",
        semanticKind = "quest",
        semanticQuestID = 9,
        iconHintKind = "quest",
        iconHintQuestID = 9
    }
    local function plan(method, offset, hasCorner)
        addon.Journey.PlanEntry = function(_, _, entry)
            local placed = entry.dest
            assert(placed.mapID == city, "Mapzeroth did not plan on the city map")
            local path = { start }
            if hasCorner then path[#path + 1] = { mapID = city, x = .2, y = .4 } end
            path[#path + 1] = { id = placed.id, mapID = city, x = placed.x + offset, y = placed.y }
            return { goal = placed.id, steps = { { method = method, nodeID = placed.id, path = path } } }
        end
        local record = {
            backend = "mapzeroth",
            type = "guide",
            authority = "guide",
            target = goal,
            mapID = goal.mapID,
            x = goal.x,
            y = goal.y,
            title = goal.title,
            guideProvider = goal.guideProvider
        }
        routing.guideRouteState, routing.manualAuthority = record, nil
        backend.PlanRoute(record, goal.mapID, goal.x, goal.y, goal.title)
        assert(record._fixtureResult.status == "success", tostring(record._fixtureResult.reason))
        return record
    end

    local record = plan("walk", 0, true)
    local legs = record.legs
    local final = legs[2]
    assert(#legs == 2 and legs[1].mapID == city and legs[1].routeLegKind == "carrier")
    assert(final.routeLegKind == "destination" and final.mapID == zone and final.x == .5 and final.y == .5
        and final.arrivalRadius == 15, client .. " did not reconcile the city destination")
    assert(final.walking and final.walking.to.mapID == city and final.walking.group.endpoint == final,
        "Final projection moved the underlying walking geometry")
    record.currentLegIndex, record.currentLeg = #legs, final
    NS.RecomputeCarrier()
    local shown = routing.presentationState
    assert(shown.overlayTitle == goal.title and shown.iconHintQuestID == 9 and shown.pinpointSubtext == goal.subtext)
    assert(#plan("fly", 0).legs == 1, "An equivalent final flight added a second destination")
    assert(#plan("walk", .01).legs == 2, "A distinct approach was merged into the destination")
    assert(#plan("transition", 0).legs == 2, "A crossing was merged into the destination")
    worldAvailable = false
    assert(#plan("walk", 0).legs == 2, "Unverified projection was merged into the destination")
    worldAvailable, cityType = true, Enum.UIMapType.Dungeon
    assert(#plan("walk", 0).legs == 2, "Overlapping floors were merged into the destination")
    cityType = Enum.UIMapType.Zone
    intent = { entrance = { mapID = zone, x = .5, y = .5 }, travelType = "dungeon" }
    assert(#plan("walk", 0).legs == 2, "Instance routing lost its separate final destination")
end
print("Mapzeroth city endpoint reconciliation passed on both clients")
