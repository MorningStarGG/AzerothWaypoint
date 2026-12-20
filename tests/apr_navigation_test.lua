local f = assert(loadfile("tests/daylight_fixture.lua"))()
assert(loadfile("core/core.lua"))()
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("core/service_search.lua"))()
assert(loadfile("integrations/guides/source_runtime.lua"))()
assert(loadfile("integrations/guides/native_map_waypoints.lua"))()
assert(loadfile("integrations/guides/apr/navigation.lua"))()
assert(loadfile("integrations/guides/apr/services.lua"))()
local NS = AzerothWaypointNS
NS.State.routing = {}
local navigation = NS.Internal.APRNavigation
local search = NS.Internal.ServiceSearch
local routing, guide, serviceStarts, nativeClicks, routeClears, lastCancelled = true, {}, 0, 0, 0, nil
local records, publications = {}, {}
local adapter = { extractTarget = function() return guide end }
local registered = adapter
NS.IsRoutingEnabled = function() return routing end
NS.GetGuideTargetProvider = function() return registered end
NS.RegisterGuideTargetProvider = function(_, provider)
    registered = provider; return true
end
NS.ScheduleGuideProviderEvaluation = function() return true end
NS.ClearGuideRouteState = function() error("APR cleared the accepted guide") end
NS.BuildManualIdentity = function() return {} end
NS.BuildRouteMeta = function(_, meta) return meta end
function NS.RequestManualRoute(mapID, x, y, title, meta, options)
    publications[#publications + 1] = { mapID = mapID, x = x, y = y, title = title, meta = meta }
    if options and options.nativeMapWaypoint then
        local record = { _nativeMapWaypoint = options.nativeMapWaypoint }
        records[#records + 1] = record
        NS.State.routing.manualAuthority = record
    end
    return true
end

NS.CancelPendingManualRoute = function(reason) lastCancelled = reason end
NS.ClearManualRoute = function()
    routeClears = routeClears + 1
    NS.State.routing.manualAuthority = nil
end
NS.GetGuideTrackerViewerOrder = function() return { "apr", "fallback" } end
NS.GetZygorPointer = function() end
local context = {}
local instance = {}
local library = { Instance = instance, BeginModule = function() return true end }
local originalStub = LibStub
LibStub = function() return library end
if os.getenv("AWP_TEST_SUITE") ~= "standalone" then
    local nativePath = dofile("tests/native_path.lua")
    local path = "APR/APR-Core/libs/LibAPRNavigation-1.0/"
    assert(loadfile(nativePath("forever", path .. "AzerothWaypoint.lua")))()
    assert(loadfile(nativePath("forever", path .. "WaypointUI.lua")))()
    local questLog = { [42] = true }
    local nativeAPR = { ActiveQuests = {} }
    local recovery = assert(loadfile(nativePath("forever", "APR/APR-Core/features/questing/QuestRecovery.lua")))
    setfenv(recovery, setmetatable({
        APR = nativeAPR,
        C_QuestLog = {
            IsOnQuest = function(id) return questLog[id] end,
            IsQuestFlaggedCompleted = function() return false end,
        }
    }, { __index = _G }))()
    local findRecovery = assert(rawget(nativeAPR, "GetMissingQuestRecoveryTarget"))
    local step = { Done = { 41 }, DoneDB = { 41, 42 } }
    assert(not findRecovery(nativeAPR, step, 41), "An active alternate must exclude recovery")
    questLog[42] = false
    assert(#findRecovery(nativeAPR, step, 41) == 2)
end
LibStub = originalStub

local data = setmetatable({
    profile = "forever",
    waypointOptions = { guideProviderID = "apr", finalDestination = true },
    waypointUIEnabled = true,
    env = {
        worldToMap = function(_, x, y, map) return map, x / 100, y / 100 end,
        getCharacter = function() return { faction = "Horde", class = "SHAMAN", level = 19 } end,
        getWaypointTarget = function(final)
            local x = final and .6 or .17
            return { mapID = 1456, x = x, y = .4, transient = not final }, { guideMode = "override" }
        end,
    },
}, { __index = instance })
local service = {
    StartWaypoint = function(_, point)
        assert(point); nativeClicks = nativeClicks + 1; return true
    end,
    Start = function(_, record, point)
        assert(record and point); serviceStarts = serviceStarts + 1
    end,
    GetStep = function(self) return self.active end,
    RestoreWaypoint = function() return true end,
    CancelSearch = function() end,
    CancelTraining = function() end,
    Cancel = function(self) self.active = nil end,
}
local playerMap = 1456
APR = {
    settings = { profile = { enableAddon = true } },
    Services = service,
    NavigationData = data,
    navigation = {
        state = "guiding",
        _routedStepContext = context,
        destination = { uiMapID = 1456, instanceID = 1, x = 60, y = 40, z = 128 }
    },
    GetNavigationPlayerPosition = function() return { uiMapID = playerMap, instanceID = 1, x = 22, y = 33 } end,
    IsStepContextCurrent = function(_, value) return value == context end,
}

if data.ConnectAzerothWaypoint then
    assert(data:RefreshAzerothWaypoint())
    assert(registered.extractTarget().x == .17)
end
navigation.Install(APR, adapter)
assert(registered == adapter and not data.env.getAzerothWaypointAPI() and not data.env.getWaypointUIAPI())
if data.RefreshAzerothWaypoint then
    assert(not data:RefreshAzerothWaypoint())
    assert(data:ReleaseAzerothWaypoint())
end
local final = assert(navigation.GetGuideDestination(APR))
local mapID, x, y = navigation.Project(data, final)
assert(mapID == 1456 and x == .6 and y == .4)
APR.navigation._routedStepContext = {}
assert(not navigation.GetGuideDestination(APR))
APR.navigation._routedStepContext = context

local waypoint = { uiMapID = 1456, instanceID = 1, x = 25, y = 30, z = 125 }
assert(not APR.ActiveRoute and service:StartWaypoint(waypoint))
assert(nativeClicks == 0 and publications[1].meta.navigationHeight == 125 and #publications == 1)
local first = records[1]._nativeMapWaypoint
assert(service:Start({ name = "Innkeeper" }, waypoint))
assert(serviceStarts == 0 and #publications == 2 and first.current(first.target))
NS.Internal.NativeMapWaypoints.Retire(records[1])
assert(not first.current(first.target))
service:Cancel()
f.Flush()
assert(routeClears == 1 and registered == adapter and not lastCancelled)
assert(not service:RestoreWaypoint())
rawset(_G, "ChatEdit_GetActiveWindow", function() return true end)
assert(not service:StartWaypoint(waypoint) and #publications == 2)
rawset(_G, "ChatEdit_GetActiveWindow", nil)
routing = false
WaypointUIAPI = {}
assert(data.env.getWaypointUIAPI() == WaypointUIAPI and service:RestoreWaypoint())
assert(service:StartWaypoint(waypoint) and nativeClicks == 1)
service:Start({ name = "Native" }, waypoint)
assert(serviceStarts == 1)
routing = true

local catalogue = {
    { service = "trainer", name = "Alchemy Trainer", skill = 171,  expansion = 10 },
    { service = "repair", name = "Repair Merchant" },
    { service = "class", name = "Mage Trainer",     class = "MAGE" },
    { service = "pet",   name = "Hunter Pet Trainer", class = "HUNTER" },
}
local status, jobs, cancels, scans = "ready", 0, 0, 0
debugprofilestop = function() return 0 end
local observed = { service = "", skill = 0 }
data.GetServiceLocations = function() return catalogue end
data.ServiceMatches = function(_, entry, query, character)
    scans = scans + 1
    return entry.service == query.service and (not entry.class or entry.class == character.class)
end
data.CreateServiceSearch = function(_, options)
    observed.service, observed.skill = options.query.service, options.query.skill or 0
    jobs = jobs + 1
    local job = { status = "planning", phase = "candidate" }
    function job:Cancel()
        cancels = cancels + 1; self.status = "cancelled"
    end

    function job:Step(operations, budget)
        assert(budget == 1.5 and self.status == "planning")
        if self.phase == "candidate" then
            assert(operations == 512)
            self.phase = "search"
            return "planning"
        end
        assert(operations == 64)
        self.status = status
        for _, record in ipairs(catalogue) do
            if record.service == options.query.service then
                return status, status == "ready" and { target = waypoint, record = record } or nil
            end
        end
        error("Unexpected service " .. options.query.service)
    end

    return job
end
EXPANSION_NAME10 = "The War Within"
local keys = {}
for _, query in ipairs(search.GetCapabilities("apr")) do keys[search.Key(query)] = true end
assert(keys["trainer:alchemy"] and keys["repair:"] and not keys["class:MAGE"] and not keys["pettrainer:"])
local calls = scans
assert(search.GetCapabilities("apr") and scans == calls and jobs == 0)
assert(search.Request(search.Query("trainer", "alchemy")))
f.Flush()
assert(observed.service == "trainer" and observed.skill == 171 and #publications == 3)
assert(publications[3].title == "Alchemy Trainer (The War Within)" and
publications[3].meta.queueSourceType == "transient_source")
assert(search.Request(search.Query("repair")))
search.Cancel()
f.Flush()
assert(cancels == 1 and #publications == 3)
assert(search.Request(search.Query("repair")))
playerMap = 1412
f.Flush()
assert(#publications == 3, "A service result from the old zone was accepted")
assert(search.Request(search.Query("repair")))
APR.navigationGeometryRevision = 2
f.Flush()
assert(#publications == 3, "A stale geometry result was accepted")
assert(not search.Request(search.Query("pettrainer"), "apr"))
data.env.getCharacter = function() return { faction = "Horde", class = "HUNTER", level = 19 } end
search.InvalidateCapabilities()
local foundPet
for _, query in ipairs(search.GetCapabilities("apr")) do
    if query.service == "pettrainer" then foundPet = query end
end
assert(foundPet and search.Request(foundPet, "apr"))
f.Flush()
assert(observed.service == "pet" and #publications == 4 and publications[4].title == "Hunter Pet Trainer")
data.profile = "retail"
assert(not search.Request(foundPet, "apr"))
data.profile = "forever"
search.Register("fallback", { label = "Fallback", Find = function() return { mapID = 1412, x = .2, y = .4, title =
    "Fallback repair" } end })
status = "no_path"
assert(search.Request(search.Query("repair")))
f.Flush()
assert(publications[5].title == "Fallback repair" and serviceStarts == 1)
print("APR guide endpoint, native handoff, scoped clearing, and cancellable service search passed")
