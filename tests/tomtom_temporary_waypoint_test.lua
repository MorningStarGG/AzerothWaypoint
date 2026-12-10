local make = assert(loadfile("tests/route_planning_fixture.lua"))()

local function Session(forever, saved)
    local f = make("mapzeroth", forever)
    local ns, callbacks = f.NS, {}
    if saved then
        f.db = saved
        ns.GetDB = function() return saved end
    end
    f.behavior.mapzeroth = "success"
    ns.RecomputeCarrier = f.recompute
    ns.ZGV = function() end
    ns.ResolvePresentation = function(carrier)
        return { carrierTitle = carrier.title, destinationTitle = carrier.finalTitle }
    end
    for _, name in ipairs({ "state", "items", "routing", "projection", "policy" }) do
        assert(loadfile("bridge/routing/queues/" .. name .. ".lua"))()
    end
    assert(loadfile("integrations/external_waypoint_sources.lua"))()
    assert(loadfile("bridge/routing/carrier_tomtom.lua"))()

    local tomtom = { waypoints = {}, save = false }
    TomTom = tomtom
    function tomtom:GetKeyArgs(map, x, y, title)
        return ns.Signature(map, x, y) .. ":" .. title
    end

    function tomtom:AddWaypoint(map, x, y, opts)
        if opts.persistent == nil then opts.persistent = self.save end
        local key = self:GetKeyArgs(map, x, y, opts.title)
        local pins = self.waypoints[map] or {}
        self.waypoints[map] = pins
        if pins[key] then return pins[key] end
        local uid = { map, x, y }
        for name, value in pairs(opts) do uid[name] = value end
        pins[key] = uid
        return uid
    end

    function tomtom:RemoveWaypoint(uid)
        local key = self:GetKeyArgs(uid[1], uid[2], uid[3], uid.title)
        local pins = assert(self.waypoints[uid[1]])
        if pins[key] ~= uid then return end
        pins[key] = nil
        callbacks.WaypointRemoved("WaypointRemoved", uid)
    end

    function tomtom:SetCrazyArrow(uid, _, title)
        self.arrow, self.arrowTitle = uid, title
    end

    function tomtom.RegisterCallback(_, event, fn) callbacks[event] = fn end

    function tomtom:ReloadWaypoints()
        local removed = self.waypoints
        self.waypoints = {}
        for _, pins in pairs(removed) do
            for _, uid in pairs(pins) do callbacks.WaypointRemoved("WaypointRemoved", uid) end
        end
        callbacks.WaypointsReloaded()
    end

    StaticPopupDialogs = nil
    ns.InstallExternalTomTomHooks()
    ns.InstallCarrierTomTomHooks()
    f.tomtom = tomtom
    f.step = {
        mapID = 1413,
        x = .5603,
        y = .1989,
        title = "Turn in 'Call of Fire'",
        subtext = "Talk to Kranal Fiss",
        semanticKind = "quest",
        semanticQuestID = 1527,
    }
    ns.RegisterGuideTargetProvider("beeline", {
        isLoaded = function() return true end,
        hasGuide = function() return true end,
        getVisibilityState = function() return "visible" end,
        extractTarget = function() return f.step end,
    })
    function f.Start()
        ns.HydrateManualQueues()
        if ns.GetSavedActiveRouteSource() == "manual" then
            assert(ns.RestoreManualQueues({ allowActiveQueueFallback = true, skipHydrate = true })
                or ns.RestoreManualAuthority())
        end
        ns.StartGuideRoutingEvaluation()
        f.drain()
    end

    function f.Publish(name, title, persistent)
        return tomtom:AddWaypoint(1411, .433, .685, { title = title, from = name, persistent = persistent })
    end

    function f.SetPlanner(behavior)
        f.behavior.mapzeroth = behavior
    end

    return f
end

local function CheckGuide(f, title, context)
    local active, source = f.NS.GetActiveAuthorityRecord()
    assert(source == "guide" and active.guideProvider == "beeline" and active.backend == "mapzeroth")
    assert(active.target.title == title and active.target.subtext == context)
    assert(f.tomtom.arrowTitle == title)
end

local onwardTitle = "Accept Your Place in the World"
for _, forever in ipairs({ false, true }) do
    local f = Session(forever)
    f.db.activeGuideProvider, f.db.activeRouteSource = "beeline", "guide"
    local source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    assert(f.NS.GetManualAuthority().queueIsTransient and f.tomtom.arrow == source)
    assert(f.db.activeRouteSource == "guide" and not f.db.manualAuthority and not f.db.manualQueues)
    local fresh = Session(forever, f.db)
    fresh.Start()
    CheckGuide(fresh, "Turn in 'Call of Fire'", "Talk to Kranal Fiss")

    f = Session(forever)
    f.Start()
    local ordinary = f.Publish("OtherAddon", "Saved destination", nil)
    f.drain()
    local saved = assert(f.db.manualAuthority)
    local queues = assert(f.db.manualQueues)
    assert(ordinary.persistent == false and queues.activeQueueID == saved.queueID)
    local sameKey = f.Publish("Onward", "Saved destination", false)
    assert(not sameKey and f.NS.GetManualAuthority().sourceAddon == "OtherAddon")
    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    assert(f.NS.GetManualAuthority().tomTomSourceUID == source)
    assert(f.db.manualAuthority == saved and f.db.manualQueues == queues and f.db.activeRouteSource == "manual")
    f.tomtom:SetCrazyArrow(source, 15, onwardTitle)
    f.drain()
    assert(#f.NS.RouteQueueInternal.GetTransientQueueStack() == 1)
    f.tomtom:RemoveWaypoint(source)
    local replacement = f.Publish("Onward", onwardTitle, false)
    f.drain()
    assert(f.NS.GetManualAuthority().tomTomSourceUID == replacement)
    assert(#f.NS.RouteQueueInternal.GetTransientQueueStack() == 1)
    f.tomtom:RemoveWaypoint(replacement)
    f.drain()
    assert(f.NS.GetManualAuthority().queueID == saved.queueID and f.tomtom.arrow == ordinary)
    assert(#f.NS.RouteQueueInternal.GetTransientQueueStack() == 0)

    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    f.Publish("TemporaryAddon", "Another temporary stop", false)
    f.drain()
    f.tomtom:ReloadWaypoints()
    f.drain()
    assert(f.NS.GetManualAuthority().queueID == saved.queueID)
    assert(#f.NS.RouteQueueInternal.GetTransientQueueStack() == 0)

    assert(f.NS.SelectGuideProvider("beeline"))
    f.drain()
    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    f.step = {
        mapID = 1413,
        x = .57,
        y = .2,
        title = "Next step",
        subtext = "Next contact",
        semanticKind = "quest",
        semanticQuestID = 1528,
    }
    f.NS.ScheduleGuideProviderEvaluation("beeline", "step")
    f.drain()
    f.tomtom:RemoveWaypoint(source)
    f.drain()
    CheckGuide(f, "Next step", "Next contact")

    -- A completion queued before the next-frame removal must lose ownership.
    local attempt
    local function HoldPlan(value)
        attempt = value
        return "pending"
    end
    f.SetPlanner(HoldPlan)
    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    assert(attempt and f.NS.State.routing.pendingManualAuthority.tomTomSourceUID == source)
    assert(attempt:Complete({
        status = "success",
        legs = { f.NS.RouteSpecials.MakeDestinationLeg("mapzeroth", 1411, .433, .685, onwardTitle) },
    }))
    f.tomtom:RemoveWaypoint(source)
    f.SetPlanner("success")
    f.drain()
    assert(not f.NS.GetManualAuthority() and not f.NS.State.routing.pendingManualAuthority)
    CheckGuide(f, "Next step", "Next contact")

    -- An old removal must leave a newer plan alone, even while it is pending.
    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    f.SetPlanner(HoldPlan)
    f.tomtom:RemoveWaypoint(source)
    replacement = f.Publish("Onward", onwardTitle, false)
    f.drain()
    assert(f.NS.State.routing.pendingManualAuthority.tomTomSourceUID == replacement)
    assert(attempt:Complete({
        status = "success",
        legs = { f.NS.RouteSpecials.MakeDestinationLeg("mapzeroth", 1411, .433, .685, onwardTitle) },
    }))
    f.SetPlanner("success")
    f.drain()
    assert(f.NS.GetManualAuthority().tomTomSourceUID == replacement)
    assert(#f.NS.RouteQueueInternal.GetTransientQueueStack() == 1)
    f.tomtom:RemoveWaypoint(replacement)
    f.drain()
    CheckGuide(f, "Next step", "Next contact")

    source = f.Publish("Onward", onwardTitle, false)
    f.drain()
    f.tomtom:ReloadWaypoints()
    f.drain()
    CheckGuide(f, "Next step", "Next contact")

    f.routing = false
    source = f.Publish("Onward", onwardTitle, false)
    assert(source and not f.NS.State.routing.pendingManualAuthority)
    f.routing = true
    f.tomtom:SetCrazyArrow(source, 15, onwardTitle)
    f.drain()
    assert(f.NS.GetManualAuthority().tomTomSourceUID == source)
    assert(not f.db.manualAuthority and f.db.activeRouteSource == "guide")
    f.tomtom:RemoveWaypoint(source)
    f.drain()
    CheckGuide(f, "Next step", "Next contact")
end

print("Temporary TomTom waypoint lifetime, route restoration and exact pin cleanup passed")
