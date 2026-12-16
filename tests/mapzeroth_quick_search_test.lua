local loadNative = dofile("tests/guide_parity/native_function.lua")

for _, client in ipairs({ "forever", "retail" }) do
    local f = dofile("tests/route_planning_fixture.lua")("zygor", client == "forever")
    local NS = f.NS
    local mapzerothPlanner = NS.RoutingBackend_Mapzeroth
    assert(loadfile("bridge/routing/backends/mapzeroth_ground.lua"))()
    assert(loadfile("bridge/routing/backends/mapzeroth.lua"))()
    local ownership = NS.RoutingBackend_Mapzeroth
    NS.RoutingBackend_Mapzeroth = mapzerothPlanner
    assert(loadfile("core/service_search.lua"))()

    local nodes = {
        innA = { id = "innA", mapID = 2, x = .1, y = .2 },
        innB = { id = "innB", mapID = 2, x = .3, y = .4 },
    }
    local nativePreviews, nativeStarts, costReads = 0, 0, 0
    local canReach = true
    local addon = dofile("tests/mapzeroth_navigation_fixture.lua")({
        World = { GetNode = function(_, id) return nodes[id] end },
        GetPlayerStart = function() return { id = "player" } end,
        GetPlayerContext = function() return {} end,
        Journey = {
            Build = function(_, ctx, start) return { ctx = ctx, start = start } end,
            CostsTo = function(_, _, ids)
                costReads = costReads + 1
                assert(ids.innA and ids.innB and not ids.missing)
                return canReach and { innA = 10, innB = 5 } or {}
            end,
        },
    })
    function addon.Panel:Toggle() end

    function addon.Panel:ShowRoute(_, onReady)
        nativePreviews = nativePreviews + 1; onReady({})
    end

    function addon.Panel:StartRoute() nativeStarts = nativeStarts + 1 end

    loadNative(client, "Mapzeroth/UI/Panel.lua", "Panel:RouteToEntry", {
        Panel = addon.Panel,
        addon = addon,
        startPlanned = function(plan)
            if plan then addon.Panel:StartRoute() end
        end,
    })
    local state = { selected = 1, results = { { name = "Inn A", nodeIDs = { "innA" } } } }
    local quickSearch = { Hide = function() end }
    loadNative(client, "Mapzeroth/UI/QuickSearch.lua", "QuickSearch:Route",
        { QuickSearch = quickSearch, addon = addon, state = state })
    MapzerothAddon = addon

    f.routing = false
    assert(ownership.RefreshNativeNavigationOwnership())
    assert(quickSearch:Route() and nativePreviews == 1 and nativeStarts == 1 and #f.calls == 0)

    f.routing, f.behavior.mapzeroth = true, "success"
    assert(ownership.RefreshNativeNavigationOwnership())
    assert(quickSearch:Route())
    f.drain()
    assert(#f.calls == 1 and f.calls[1] == "mapzeroth" and costReads == 0)
    local route = assert(NS.State.routing.manualAuthority)
    assert(NS.GetRoutePlanningStatus(route).preferred == "mapzeroth" and route.title == "Inn A" and
        route.x == nodes.innA.x)
    assert(route.meta.queueSourceType == "transient_source" and route.sourceAddon == "Mapzeroth")
    assert(NS.RequestRoutePlan(route, NS.GetSelectedBackendID(), route.meta, "refresh"))
    f.drain()
    assert(#f.calls == 2 and f.calls[2] == "mapzeroth" and NS.GetRoutePlanningStatus(route).preferred == "mapzeroth")

    state.results[1] = { name = "Town Inns", nodeIDs = { "innA", "missing", "innB" } }
    f.behavior.mapzeroth, f.behavior.zygor = "failed", "success"
    assert(quickSearch:Route())
    f.drain()
    route = assert(NS.State.routing.manualAuthority)
    assert(route.x == nodes.innB.x and route.backend ~= "mapzeroth" and f.calls[3] == "mapzeroth")
    assert(costReads == 1 and f.db.routingBackend == "zygor")

    local calls = #f.calls
    canReach = false
    assert(not addon.Panel:RouteToEntry(state.results[1]))
    assert(not addon.Panel:RouteToEntry({ name = "Missing", nodeID = "missing" }))
    assert(costReads == 2 and #f.calls == calls and NS.State.routing.manualAuthority == route)
    assert(nativePreviews == 1 and nativeStarts == 1, "AWP ownership allowed a native preview or start")

    if client == "forever" then
        -- Grouped results have to wait for native prices. A newer click
        -- supersedes that job, including its deferred publication.
        local pending, finish = true, nil
        canReach = true
        addon.NavGround = {
            Active = function() return true end,
            Pending = function() return pending and 1 or 0 end,
            JobNames = function() return { "prices" } end,
            Sliced = function(_, work, done)
                finish = function()
                    pending = false; done(work())
                end
            end,
        }
        assert(quickSearch:Route() and costReads == 2)
        assert(addon.Panel:RouteToEntry({ name = "New inn", nodeID = "innA" }))
        finish()
        f.drain(0)
        assert(NS.State.routing.manualAuthority.title == "New inn" and costReads == 2)
        pending = true
        assert(quickSearch:Route() and costReads == 2)
        finish()
        f.drain(0)
        assert(NS.State.routing.manualAuthority.title == "Town Inns" and costReads == 3)
    end
end

do
    local f = dofile("tests/route_planning_fixture.lua")("zygor", true)
    local mode, pin, offers, nativeStarts = "off", 0, 0, 0
    local addon = dofile("tests/mapzeroth_navigation_fixture.lua")({
        GetWaypoint = function() return { id = pin } end,
        Options = { Get = function(_, key) if key == "waypointRoute" then return mode end end },
        Panel = { RouteToWaypoint = function() nativeStarts = nativeStarts + 1 end },
        WaypointPrompt = { Show = function() offers = offers + 1 end },
    })
    MapzerothAddon = addon
    loadNative("forever", "Mapzeroth/UI/WaypointPrompt.lua", "WaypointPrompt:OnWaypointChanged", {
        addon = addon,
        WaypointPrompt = addon.WaypointPrompt,
        ready = true,
        waypointShown = function() return false end,
        headingThere = function() return false end,
        justAsked = function() return false end,
        remember = function() end,
    })
    assert(loadfile("bridge/routing/backends/mapzeroth_ground.lua"))()
    assert(loadfile("bridge/routing/backends/mapzeroth.lua"))()
    local backend = f.NS.RoutingBackend_Mapzeroth
    for _, awpOwns in ipairs({ true, false }) do
        f.routing = awpOwns
        assert(backend.RefreshNativeNavigationOwnership())
        for _, value in ipairs({ "off", "ask", "on" }) do
            mode, pin = value, pin + 1
            addon.WaypointPrompt:OnWaypointChanged()
            assert(offers == (not awpOwns and value ~= "off" and 1 or 0))
            assert(nativeStarts == (not awpOwns and value == "on" and 1 or 0))
        end
    end
end

print("Mapzeroth Quick Search handoff, grouped destinations, and fallback passed on both clients")
