local snapshot, routeReads, listener
local speedReads, recordReads, perkReads = 0, 0, 0
local forever = true
local hopsBySlot = { [2] = { { 1, 2 } }, [3] = { { 1, 2 }, { 2, 3 } } }
local function OpenWindow(source, stop, destination)
    routeReads = 0
    speedReads, recordReads, perkReads = 0, 0, 0
    snapshot = {
        sourceNodeID = source or 10,
        bySlot = { { nodeID = source or 10 }, { nodeID = stop or 20 }, { nodeID = destination or 30 } },
    }
    snapshot.source = snapshot.bySlot[1]
    snapshot.reachableByID = {}
    for slot, node in ipairs(snapshot.bySlot) do
        node.slotIndex = slot
        node.name = ({ "Origin, Zone A", "Stop, Zone B", "Landing, Zone C" })[slot]
        if slot > 1 then snapshot.reachableByID[node.nodeID] = node end
    end
end

GetNumRoutes = function(slot)
    routeReads = routeReads + 1
    return #(hopsBySlot[slot] or {})
end
TaxiGetNodeSlot = function(slot, hop, from) return hopsBySlot[slot][hop][from and 1 or 2] end
UnitFactionGroup = function() return "Alliance" end
AzerothWaypointNS = {
    State = {},
    IsWoWForever = function() return forever end,
    Internal = {},
}
local NS = AzerothWaypointNS
local flightEvents
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, _, fn) flightEvents = fn end }
end
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("bridge/flightmap_window.lua"))()
assert(loadfile("bridge/flightmap_match.lua"))()
assert(loadfile("bridge/flightmap_departures.lua"))()
NS.Internal.TaxiWindow.GetSnapshot = function() return snapshot end
NS.Internal.TaxiWindow.Subscribe = function(callback) listener = callback end
assert(loadfile("bridge/routing/backends/farstrider.lua"))()
local function LoadTimes()
    assert(loadfile("bridge/flightmap_times.lua"))()
end
LoadTimes()
NS.InitializeFlightMapTimes()

local function ExpectTime(slot, seconds, provider, estimated)
    local result = assert(NS.GetFlightMapTaxiTime(slot))
    assert(result.seconds == seconds and result.provider == provider and result.estimated == estimated,
        string.format("Slot %d returned %s from %s", slot, result.seconds, result.provider))
    return result
end

local timings = { [10] = { [20] = 90 }, [20] = { [30] = 110 } }
local inFlight = { db = { global = { Alliance = timings } }, SpeedFactor = function() return .5 end }
InFlight = inFlight
local recorded = { ["10>20"] = 71, ["10>30"] = 181 }
DaylightUIDB = { flightTimes = recorded }
local guesses = { ["10>20"] = 85, ["20>30"] = 135 }
local daylightGuessThrows = false
local flight = {
    Guess = function(_, _, hops)
        if daylightGuessThrows then error("incompatible Daylight module") end
        local seconds = 0
        for _, hop in ipairs(hops) do
            local segment = guesses[hop[1] .. ">" .. hop[2]]
            if not segment then return nil end
            seconds = seconds + segment
        end
        return seconds
    end
}
DaylightUI = {
    GetModule = function(_, name)
        assert(name == "QoL")
        return { ns = { Flight = flight } }
    end
}
local distances = { [100020] = 3040, [200030] = 6080 }
local speed, activeRank = 30.4, 1
local ellesmereRecorded = { ["10:20"] = 120, ["10:20:30"] = 144 }
local function ReadSetting(key)
    if key == "times" then
        recordReads = recordReads + 1
        return ellesmereRecorded
    end
    assert(key == "speed")
    speedReads = speedReads + 1
    return speed
end
EllesmereUI = { _FlightTimerRoutes = distances, _FlightTimer = { Get = ReadSetting } }
C_Traits = {
    GetConfigIDByTreeID = function(tree)
        assert(tree == 1188); return 42
    end,
    GetNodeInfo = function(config, node)
        assert(config == 42 and node == 110300)
        perkReads = perkReads + 1
        return { activeRank = activeRank }
    end,
}

OpenWindow()
ExpectTime(2, 45, "InFlight", false)
assert(routeReads == 0, "An existing time scanned route hops")
ExpectTime(3, 100, "InFlight", true)
assert(routeReads == 1 and recordReads == 0 and perkReads == 0, "InFlight must own its adjustment")

-- InFlight can be installed without a usable time for the current trip.
timings[10][20] = nil
OpenWindow()
ExpectTime(2, 71, "DaylightUI", false)
ExpectTime(3, 181, "DaylightUI", false)
assert(recordReads == 0 and perkReads == 0, "Daylight recordings must remain as flown")
assert(not NS.GetFlightMapTaxiTime(2, 30), "A stale slot was paired with another destination")

InFlight = nil
activeRank = 0
recorded["10>20"], recorded["10>30"] = nil, nil
ellesmereRecorded = {}
local daylight = DaylightUI
local farstriderPaths = { { 10, 20, 80 }, { 20, 30, 121 }, { 30, 20, 96 } }
FarstriderLibData = { TaxiPaths = farstriderPaths }
OpenWindow()
ExpectTime(3, 220, "DaylightUI", true)
DaylightUI = nil
OpenWindow()
ExpectTime(2, 80, "FarstriderLib", true)
ExpectTime(3, 201, "FarstriderLib", true)
FarstriderLibData.TaxiPaths = { { 10, 20, 80 }, { 30, 20, 96 } }
OpenWindow()
ExpectTime(2, 80, "FarstriderLib", true)
local estimate = ExpectTime(3, 300, "EllesmereUI", true)
assert(NS.FormatFlightMapTaxiTime(estimate) == "~5m 00s")
assert(NS.GetFlightMapTaxiTime(3, 30) == estimate and routeReads == 2, "Repeated lookup rescanned hops")
assert(speedReads == 1, "Ellesmere speed was reread within the same window")
activeRank = 1
OpenWindow()
ExpectTime(2, 67, "FarstriderLib", true)
ExpectTime(3, 250, "EllesmereUI", true)
assert(perkReads == 1, "Two providers refreshed the same window's perk")
speed = 38
FarstriderLibData = nil
OpenWindow()
ExpectTime(3, 200, "EllesmereUI", true)
speed = nil
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "An absent Ellesmere base speed was replaced with a guessed speed")

EllesmereUI = nil
FarstriderLibData = { TaxiPaths = farstriderPaths }
OpenWindow()
ExpectTime(3, 168, "FarstriderLib", true)

-- A complete Daylight estimate keeps priority over a complete Farstrider estimate.
DaylightUI = daylight
OpenWindow()
ExpectTime(3, 183, "DaylightUI", true)
assert(routeReads == 1, "Providers did not share the captured hops")
FarstriderLibData = nil
activeRank = 0
ExpectTime(2, 71, "DaylightUI", true)
assert(perkReads == 1, "Another slot reread the perk while the window stayed open")
OpenWindow()
ExpectTime(2, 85, "DaylightUI", true)
activeRank = 1
OpenWindow()
ExpectTime(2, 71, "DaylightUI", true)
local traits = C_Traits
C_Traits = nil
OpenWindow()
ExpectTime(2, 85, "DaylightUI", true)
assert(perkReads == 0)
C_Traits = traits

-- Incomplete or mismatched paths cannot produce a partial estimate.
for _, badHops in ipairs({ { { 1, 2 }, { 2, 4 } }, { { 1, 2 }, { 1, 3 } }, { { 1, 2 } } }) do
    hopsBySlot[3] = badHops
    OpenWindow()
    assert(not NS.GetFlightMapTaxiTime(3), "Accepted incomplete or mismatched hops")
end
hopsBySlot[3] = { { 1, 2 }, { 2, 3 } }

recorded["30>10"], recorded["10>30"] = 50, math.huge
daylightGuessThrows = true
EllesmereUI = { _FlightTimerRoutes = { [100020] = -1 }, _FlightTimer = { Get = ReadSetting } }
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "Accepted an invalid or reversed time")
local reads = routeReads
recorded["10>30"] = 182
assert(not NS.GetFlightMapTaxiTime(3) and routeReads == reads, "A cached miss was reevaluated")
listener(nil)
ExpectTime(3, 182, "DaylightUI", false)
OpenWindow(11, 21, 31)
assert(not NS.GetFlightMapTaxiTime(3), "Reused a time after the taxi slot changed")
recorded["11>31"] = 132
OpenWindow(11, 21, 31)
ExpectTime(3, 132, "DaylightUI", false)

-- Match complete routes, including an alternate path to the same destination.
EllesmereUI = { _FlightTimer = { Get = ReadSetting } }
recorded["10>30"] = nil
daylightGuessThrows = false
FarstriderLibData = { TaxiPaths = farstriderPaths }
ellesmereRecorded = { ["10:20"] = 120, ["10:20:30"] = 144, ["10:30"] = 168 }
OpenWindow()
snapshot.bySlot[4], hopsBySlot[4] = { nodeID = 30 }, { { 1, 4 } }
ExpectTime(2, 100, "EllesmereUI", false)
local learned = ExpectTime(3, 120, "EllesmereUI", false)
ExpectTime(4, 140, "EllesmereUI", false)
assert(NS.FormatFlightMapTaxiTime(learned) == "2m 00s")
assert(NS.GetFlightMapTaxiTime(3) == learned and routeReads == 3 and recordReads == 1 and perkReads == 1
    and speedReads == 0, "Learned times did not reuse the route and settings snapshot")

OpenWindow(11, 21, 31)
recorded["11>31"] = nil
assert(not NS.GetFlightMapTaxiTime(3), "A new flight master reused recorded data from the same slot")
ellesmereRecorded = { ["11:21:31"] = 216 }
activeRank = 0
listener(nil)
ExpectTime(3, 216, "EllesmereUI", false)
assert(recordReads == 2 and perkReads == 1, "Closing the flight window kept stale Ellesmere data")

DaylightUI = nil
EllesmereUI._FlightTimerRoutes = distances
ellesmereRecorded = { ["10:20:30"] = math.huge, ["30:20:10"] = 100, ["10:30"] = 1 }
OpenWindow()
ExpectTime(3, 201, "FarstriderLib", true)
DaylightUI = daylight

-- Aurora stores localized settlement names and the actual takeoff/landing
-- points. Exercise the real Blizzard catalogue matcher, without an active guide.
local nodes = {
    { nodeID = 10, name = "Origin, Zone A",  position = { x = .1, y = .1 } },
    { nodeID = 20, name = "Stop, Zone B",    position = { x = .2, y = .2 } },
    { nodeID = 30, name = "Landing, Zone C", position = { x = .4, y = .4 } },
}
C_TaxiMap = { GetTaxiNodesForMap = function() return nodes end }
NS.GetMapContinentAncestor = function() return 1415 end
local worldReads = 0
NS.GetWorldPositionFromMapCoords = function(map, x, y)
    worldReads = worldReads + 1
    if map == 1426 or map == 1455 then return 0, x * 1000, y * 1000 end
end
local origin, landing = { m = 1426, x = .1, y = .1 }, { m = 1455, x = .4, y = .4 }
local endpoints = { a = origin, b = landing }
local observations = { ["Origin>Landing"] = 149, ["Landing>Origin"] = 271 }
AuroraGuide = { db = { flightTimes = observations, flightPts = { ["Origin>Landing"] = endpoints } } }
InFlight, DaylightUI = nil, nil
speed, activeRank = 30.4, 1
ellesmereRecorded = { ["10:20:30"] = 144 }
OpenWindow()
ExpectTime(3, 120, "EllesmereUI", false)
ellesmereRecorded = {}
OpenWindow()
ExpectTime(3, 149, "AuroraGuide", false)
FarstriderLibData = nil
OpenWindow()
ExpectTime(3, 149, "AuroraGuide", false)
DaylightUI = daylight
OpenWindow()
ExpectTime(3, 149, "AuroraGuide", false)
recorded["10>30"] = 181
OpenWindow()
ExpectTime(3, 181, "DaylightUI", false)
InFlight = inFlight
timings[10][20] = 90
worldReads = 0
OpenWindow()
ExpectTime(3, 100, "InFlight", true)
assert(worldReads == 0, "Aurora timing ran before an existing source")

local ellesmere = EllesmereUI
InFlight, DaylightUI, EllesmereUI = nil, nil, nil
hopsBySlot[3] = nil
OpenWindow()
local observed = ExpectTime(3, 149, "AuroraGuide", false)
assert(NS.FormatFlightMapTaxiTime(observed) == "2m 29s" and routeReads == 0 and perkReads == 0)
assert(NS.GetFlightMapTaxiTime(3) == observed and worldReads == 4)
observations["Origin>Landing"] = nil
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "Used the recording for the return flight")
observations["Origin>Landing"] = 173
assert(not NS.GetFlightMapTaxiTime(3), "Retried a cached miss")
OpenWindow()
ExpectTime(3, 173, "AuroraGuide", false)
for _, bad in ipairs({ false, { m = 0 }, { m = 1455, x = .436, y = .4 }, { m = 9999, x = .4, y = .4 } }) do
    endpoints.b = bad
    OpenWindow()
    assert(not NS.GetFlightMapTaxiTime(3), "Accepted an unverified landing")
end
endpoints.b, endpoints.a = landing, { m = 1426, x = .05, y = .1 }
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "Accepted a recording from a different origin")
endpoints.a = origin
nodes[4] = { nodeID = 40, name = "Landing, Different Zone", position = { x = .4, y = .4 } }
NS.Internal.TaxiWindow.InvalidateGuideFlightCatalog()
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "Accepted an ambiguous settlement name")
nodes[4] = nil
NS.Internal.TaxiWindow.InvalidateGuideFlightCatalog()
OpenWindow(nil, nil, 31)
assert(not NS.GetFlightMapTaxiTime(3), "Accepted a name with the wrong Blizzard node ID")
hopsBySlot[3] = { { 1, 2 }, { 2, 3 } }
DaylightUI, EllesmereUI, FarstriderLibData = daylight, ellesmere, {}

-- Within an open taxi window, context changes invalidate the selection once.
local style, activeGuide = "daylight", "polestar"
local polestarReads, catalogRefreshes = 0, 0
NS.Internal.Appearance = { GetEffectiveID = function() return style end }
NS.GetActiveGuideProvider = function() return activeGuide end
NS.RefreshFlightMapCatalog = function(options)
    assert(options.refreshTimes); catalogRefreshes = catalogRefreshes + 1
end
Polestar = {
    Maps = {
        LearnedFlight = function(from, to)
            polestarReads = polestarReads + 1
            if from == 10 and to == 30 then return 155 end
        end
    }
}
ellesmereRecorded = { ["10:20:30"] = 144 }
activeRank = 1
OpenWindow()
ExpectTime(3, 181, "DaylightUI", false)
style = "ellesmere"
NS.RefreshFlightTimePriority()
ExpectTime(3, 120, "EllesmereUI", false)
assert(polestarReads == 0 and catalogRefreshes == 1)
ellesmereRecorded = {}
OpenWindow()
ExpectTime(3, 155, "Polestar", false)
NS.RefreshFlightTimePriority()
ExpectTime(3, 155, "Polestar", false)
assert(polestarReads == 1 and catalogRefreshes == 1, "Unchanged priority discarded a recording")
activeGuide = "auroraguide"
NS.RefreshFlightTimePriority()
ExpectTime(3, 173, "AuroraGuide", false)
activeGuide = "zygor"
NS.RefreshFlightTimePriority()
ExpectTime(3, 181, "DaylightUI", false)
recorded["10>30"], observations["Origin>Landing"] = nil, nil
OpenWindow()
ExpectTime(3, 155, "Polestar", false)
assert(perkReads == 0, "An elapsed Polestar time was adjusted a second time")
Polestar.Maps.LearnedFlight = function() return 0 end
OpenWindow()
ExpectTime(3, 250, "EllesmereUI", true)
style = "daylight"
NS.RefreshFlightTimePriority()
ExpectTime(3, 183, "DaylightUI", true)

-- The native estimate is already scaled to this character. Cache it once per
-- window, then invalidate when the native flight timer learns a new speed.
local estimateReads, nativeEnded, scale = 0, nil, 0.8
Polestar.On = function(event, callback)
    assert(event == "FLIGHT_ENDED"); nativeEnded = callback
end
Polestar.Maps.EstimateFlight = function(from, to)
    assert(from == 10 and to == 30)
    estimateReads = estimateReads + 1
    return 200 * scale
end
flightEvents(nil, "ADDON_LOADED", "Polestar")
style, activeGuide = nil, "polestar"
OpenWindow()
ExpectTime(3, 160, "Polestar", true)
ExpectTime(3, 160, "Polestar", true)
assert(estimateReads == 1 and perkReads == 0)
scale = 1; nativeEnded()
ExpectTime(3, 200, "Polestar", true)
scale = 0.9; flightEvents(nil, "TRAIT_CONFIG_UPDATED")
ExpectTime(3, 180, "Polestar", true)
assert(estimateReads == 3 and perkReads == 0)
local batchReads = 0
local savedDaylight, savedEllesmere, savedAurora = DaylightUI, EllesmereUI, AuroraGuide
DaylightUI, EllesmereUI, AuroraGuide = nil, nil, nil
Polestar.Nav = {
    travel = {
        FlightTimes = function(from)
            assert(from == 10); batchReads = batchReads + 1; return { [20] = 100, [30] = 200 }
        end
    }
}
Polestar.Maps.FlightScale = function() return scale end
OpenWindow()
ExpectTime(2, 90, "Polestar", true)
ExpectTime(3, 180, "Polestar", true)
assert(batchReads == 1 and estimateReads == 3 and perkReads == 0)
DaylightUI, EllesmereUI, AuroraGuide = savedDaylight, savedEllesmere, savedAurora

forever = false
ellesmereRecorded = { ["10:20:30"] = 144 }
FarstriderLibData.TaxiPaths = farstriderPaths
LoadTimes()
OpenWindow()
assert(not NS.GetFlightMapTaxiTime(3), "Forever-only timing source used on Retail")
assert(recordReads == 0 and perkReads == 0)
InFlight = inFlight
timings[10][20] = 90
OpenWindow()
ExpectTime(2, 45, "InFlight", false)
ExpectTime(3, 100, "InFlight", true)
assert(perkReads == 0, "Retail consulted a Forever perk")

print("Flight time precedence, route validation, bonuses, fallbacks and snapshot caching passed")
