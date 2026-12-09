AzerothWaypointNS = {}
assert(loadfile("core/core.lua"))()
assert(loadfile("core/map_coordinates.lua"))()
assert(loadfile("core/util.lua"))()
assert(loadfile("core/instance_entrances.lua"))()
local NS = AzerothWaypointNS
local maps = {
    [10] = { name = "Outdoor", mapType = 3, parentMapID = 1 },
    [11] = { name = "Other faction", mapType = 3, parentMapID = 1 },
    [90] = { name = "Dungeon", mapType = 4, parentMapID = 10 },
    [91] = { name = "Raid", mapType = 4, parentMapID = 10 },
    [92] = { name = "Interior", mapType = 5, parentMapID = 10 },
}
Enum = { UIMapType = { Continent = 2, Zone = 3, Dungeon = 4, Micro = 5 } }
CreateVector2D = function(x, y) return { x = x, y = y } end
local wrongSpace, wrongMap, blizzard, faction, lookups = false, false, true, "Alliance", 0
local journalGameMap = 555
C_Map = {
    GetMapInfo = function(map) return maps[map] end,
    GetWorldPosFromMapPos = function(map, pos)
        return map < 90 and 1 or wrongSpace and 1 or 555, CreateVector2D(pos.x * 1000, pos.y * 1000)
    end,
    GetMapPosFromWorldPos = function(_, pos, map)
        return wrongMap and 10 or map, CreateVector2D(pos.x / 1000, pos.y / 1000)
    end,
    CanSetUserWaypointOnMap = function() return true end,
}
EJ_GetInstanceForMap = function(map) if map == 91 then return 123 end end
EJ_GetInstanceInfo = function() return unpack({ [1] = "Test raid", [12] = true }, 1, 12) end
C_EncounterJournal = {
    GetInstanceForGameMap = function(id) if id == journalGameMap then return 123 end end,
    GetDungeonEntrancesForMap = function()
        if blizzard then return { { journalInstanceID = 123, position = CreateVector2D(.2, .3) } } end
    end,
}
FarstriderLibData_API = {
    GetInstanceEntrance = function(id)
        assert(id == 555)
        lookups = lookups + 1
        return { mapId = 1, uiMapHint = faction == "Alliance" and 10 or 11, pos = CreateVector2D(350, 470) }
    end
}
local function route(map)
    return NS.ResolveInstanceRouteIntent(map, .4, .5, "Original waypoint")
end
assert(not route(93))
maps[93] = { mapType = 4 }
assert(not route(93))
maps[93].parentMapID = 10
assert(route(93).entrance.mapID == 10, "Late map or parent data was permanently cached as unavailable")
lookups = 0
assert(route(91).entrance.x == .2 and lookups == 0, "Farstrider replaced a known Blizzard entrance")
blizzard = false
local result = assert(route(90))
assert(result.entrance.x == .35 and result.travelType == "dungeon"
    and result.final.mapID == 90 and result.final.x == .4 and result.final.title == "Original waypoint")
faction = "Horde"
assert(route(91).entrance.mapID == 11 and route(91).travelType == "raid")
journalGameMap = 556
assert(not route(91), "A different journal instance ID was accepted")
wrongMap = true
assert(not route(90), "Wrong UI map round-trip was accepted")
wrongMap, wrongSpace = false, true
assert(not route(90) and not route(92), "Shared outdoor or indoor micro maps used the fallback")
wrongSpace = false
NS.IsWoWForever = function() return true end
maps[1447], maps[2974] = { name = "Azshara", mapType = 3 }, { name = "Blackmaw Hold", mapType = 4, parentMapID = 1447 }
C_Map.GetWorldPosFromMapPos = function(map, pos)
    return maps[map].mapType == 3 and 1 or 555, CreateVector2D(pos.x * 1000, pos.y * 1000)
end
local ready = false
Polestar = {
    Dungeons = {
        ForMap = function(map) if ready and map == 2974 then return "blackmaw-hold" end end,
        Get = function()
            return { map = 2974, name = "Blackmaw Hold", entrance = { map = 1447, x = 35, y = 23.5, z = 166 } }
        end,
    }
}
assert(route(2974).entrance.mapID == 11, "Polestar replaced an available Farstrider entrance")
FarstriderLibData_API.GetInstanceEntrance = function() end
assert(not route(2974), "Unloaded Codex supplied an entrance")
ready = true
local blackmaw = assert(route(2974))
assert(blackmaw.entrance.mapID == 1447 and blackmaw.entrance.x == .35 and blackmaw.entrance.y == .235
    and blackmaw.entrance.navigationHeight == 166 and not blackmaw.portal,
    "Polestar's single entrance gained an extra point or lost its height")
assert(blackmaw.final.mapID == 2974 and blackmaw.final.x == .4)
local doorReads, wing = 0, nil
Polestar.Codex = {
    Object = function(id)
        return { instance = id == 13 and "blackmaw-hold" or "different-instance", wing = "east" }
    end
}
Polestar.Dungeons.EntranceFor = function(_, requested)
    doorReads, wing = doorReads + 1, requested
    return { map = 1447, x = requested and 40 or 35, y = 23.5 }
end
local target = { mapID = 2974, x = .4, y = .5, navigationObjectID = 13 }
local function door() return NS.ResolveInstanceRouteIntent(2974, .4, .5, "Waypoint", target).entrance end
assert(door().x == .4 and wing == "east" and doorReads == 1)
target.navigationObjectID = 21
assert(door().x == .35 and not wing)
target.navigationNpcID = 4
assert(door().x == .35 and not wing)
target.x, target.navigationObjectID, target.navigationNpcID = .6, 13, nil
assert(door().x == .35 and not wing, "Unrelated target supplied a wing")
Polestar.Dungeons.EntranceFor = nil

assert(loadfile("integrations/guides/source_runtime.lua"))()
assert(loadfile("integrations/guides/apr/navigation.lua"))()
local aprLookups, access, registered = 0, false, false
local confirmed = {
    instanceID = 555,
    kind = "delve",
    reviewStatus = "confirmed",
    position = { space = "map", uiMapID = 10, x = .5, y = .6, z = 42 },
    approach = { { space = "map", uiMapID = 10, x = .48, y = .59 } },
}
APR = {
    NavigationData = {
        waypointOptions = { guideProviderID = "apr", finalDestination = true },
        env = {},
        GetEntranceForMap = function(_, map)
            aprLookups = aprLookups + 1
            if registered and access and map == 92 then return confirmed end
        end,
        GetEntranceForInstance = function(_, instanceID)
            assert(instanceID == 555)
            if access then return confirmed end
        end,
        ResolvePosition = function(_, point) return point end,
    }
}
assert(route(2974).entrance.mapID == 1447 and aprLookups == 0, "APR displaced an existing Polestar entrance")
assert(not route(92), "APR offered a locked entrance")
access = true
result = assert(route(92))
assert(result.travelType == "delve" and result.entrance.x == .48 and result.portal.x == .5
    and result.portal.navigationHeight == 42 and result.final.mapID == 92)
registered = true
confirmed.instanceID = 556
assert(not route(92), "APR accepted a different game instance")
confirmed.instanceID, confirmed.reviewStatus = 555, "candidate"
assert(not route(92), "APR accepted an unconfirmed catalogue entry")
confirmed.reviewStatus = "confirmed"
local alternate = {
    id = "alternate",
    instanceID = 555,
    kind = "delve",
    reviewStatus = "confirmed",
    position = { space = "map", uiMapID = 11, x = .5, y = .6 }
}
local data = APR.NavigationData
data.GetEntrancesForMap = function() return { confirmed, alternate } end
confirmed.position.uiMapID = 92
assert(route(92).entrance.mapID == 11, "An unprojectable APR entrance blocked another confirmed entrance")
confirmed.position.uiMapID = 10
wrongMap = true
assert(not route(92), "APR accepted an exterior that could not round trip")
wrongMap = false
assert(route(92), "An unavailable map lookup was cached permanently")
print("Verified instance entrance fallback, provider precedence, faction, map identity and separated approach passed")
