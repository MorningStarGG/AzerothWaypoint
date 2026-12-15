local NativePath = dofile("tests/native_path.lua")
local fixture = assert(loadfile("tests/polestar_integration_test.lua"))()
local r, NS = fixture.runtime, AzerothWaypointNS
local backend, provider = fixture.backend, NS.Internal.PolestarProvider
local P = NS.Internal.PolestarPresentation
local context
fixture.settings["nav.navRouting"] = false
r.Nav.PlanRoute = function(value)
    context = value
    return { { kind = "walk", from = { map = 1, c = 1, wx = 0, wy = 0 }, to = value.target } }
end
local escort, timed, count, itemReads, cooldownReads = false, false, 0, 0, 0
r.Engine.EscortRunning = function() return escort end
r.Compat.QuestTimerRunning = function() return timed end
local taxiSeen = { [1] = true }
r.Nav.GetTaxiSeen = function() return taxiSeen end
r.Nav.TaxiMaybe = function(id) return id == 234 end
r.Nav.BoundInn = function() return { c = 1, wx = 900, wy = 0, map = 1 } end
r.Compat.GetItemCount = function()
    itemReads = itemReads + 1
    return count
end
r.Compat.GetItemBaseCooldown = function() return 3600 end
r.Transit.Teleports = function() return { { spell = 556, bind = true, name = "Astral Recall", ready = 0, length = 900 } } end
local function plan()
    backend.PlanRoute(NS.record, 1, .85, .85, "Current contract")
    assert(context)
    return context
end
local c = plan()
assert(c.seen[1] and c.level and c.maybe({ id = 234 }) and not c.maybe({ id = 345 }))
assert(c.hearth and c.noStone and c.teleports[1].bind and c.teleports[1].length == 900,
    "Astral Recall needs a usable Hearthstone or lost bind metadata")
count = 1
c = plan()
assert(not c.noStone and c.hearthLength == 3600)
local valid, normal = NS.validator()
assert(valid)
fixture.settings["nav.hearth"] = false
local originalCooldown = C_Item.GetItemCooldown
C_Item.GetItemCooldown = function(...)
    cooldownReads = cooldownReads + 1
    return originalCooldown(...)
end
local reads = itemReads
c = plan()
assert(c.noStone and c.hearth and c.teleports[1].bind and not c.noHearth)
assert(select(2, NS.validator()) ~= normal and itemReads == reads and cooldownReads == 0)
local invalidate = backend.OnPlanInvalidated
local settingsInvalidations = 0
backend.OnPlanInvalidated = function(reason)
    assert(reason == "settings")
    settingsInvalidations = settingsInvalidations + 1
end
fixture.fire("SETTING_CHANGED", "nav.hearth")
assert(settingsInvalidations == 1, "Changing Hearthstone did not invalidate the accepted plan")
backend.OnPlanInvalidated = invalidate
fixture.settings["nav.hearth"] = true
c = plan()
assert(not c.noStone and itemReads > reads and cooldownReads > 0)
C_Item.GetItemCooldown = originalCooldown
escort = true
c = plan()
assert(c.walkOnly and not c.hearth and not c.teleports, "Escort allowed transport or teleport")
local validEscort, escortFingerprint = NS.validator()
assert(validEscort and escortFingerprint ~= normal)
escort, timed = false, true
c = plan()
assert(not c.walkOnly and not c.hearth and not c.teleports, "Ordinary timer policy changed")
timed = false
local _, beforeSeen = NS.validator()
taxiSeen[2] = true
assert(select(2, NS.validator()) ~= beforeSeen, "Flight observation missing from fingerprint")

local wp = r.Engine.GetWaypoint()
local originalMap = wp.map
r.Nav.IsBattlegroundMap = function(map) return map == 1459 end
wp.map = 1459
fixture.fire("WAYPOINT_CHANGED"); fixture.drain()
assert(provider.GetSnapshot().destinationReason == "battleground_queue")
assert(#provider.GetSnapshot().steps[1].rows > 0 and not fixture.provider.extractTarget())
assert(not provider.RoutePoint(wp, "Battleground"))
wp.map = originalMap
fixture.fire("WAYPOINT_CHANGED"); fixture.drain()
assert(fixture.provider.extractTarget(), "Outdoor navigation did not resume")

-- The same provider contract drives the shared dispatcher for every planner.
do
    local gameNS = AzerothWaypointNS
    local selectedPlanner, publications, cleared = "direct", 0, 0
    local routeNS = {
        State = { routing = {} },
        GetDB = function() return { activeGuideProvider = "polestar" } end,
        IsRoutingEnabled = function() return true end,
        GetRoutingBackend = function(id)
            assert(id == selectedPlanner)
            return { Clear = function() cleared = cleared + 1 end }
        end,
        RouteViaBackend = function()
            publications = publications + 1; return true
        end,
    }
    AzerothWaypointNS = routeNS
    assert(loadfile("core/scheduling.lua"))()
    assert(loadfile("bridge/routing/guide.lua"))()
    routeNS.RegisterGuideTargetProvider("polestar", fixture.provider)
    for _, planner in ipairs({ "direct", "polestar" }) do
        selectedPlanner = planner
        local target = fixture.provider.extractTarget()
        routeNS.State.routing.guideRouteStates = { polestar = { backend = planner, target = target } }
        wp.map = 1459
        fixture.fire("WAYPOINT_CHANGED"); fixture.drain()
        local gated, suppressed = fixture.provider.extractTarget()
        assert(not routeNS.UpdateGuideTarget("polestar", gated, suppressed))
        assert(not routeNS.State.routing.guideRouteStates.polestar)
        wp.map = originalMap
        fixture.fire("WAYPOINT_CHANGED"); fixture.drain()
    end
    assert(cleared == 2 and publications == 0)
    AzerothWaypointNS = gameNS
end

local complete, activeTab = nil, 1
local originalTabs = r.Engine.GetTabs
r.Engine.GetTabs = function() return originalTabs(), activeTab end
r.Engine.ProgressSoon = function(callback) complete = callback end
local progressPaints = 0
provider.SubscribeProgress(function() progressPaints = progressPaints + 1 end)
fixture.fire("STEP_UPDATED"); fixture.drain()
local snapshot = provider.GetSnapshot()
local beforePaint = progressPaints
complete(3, 20)
assert(provider.GetSnapshot() == snapshot and snapshot.done == 3 and progressPaints == beforePaint + 1)
fixture.fire("STEP_UPDATED"); fixture.drain()
assert(snapshot.done == 3 and progressPaints == beforePaint + 1, "Pending count cleared the same tab")
activeTab = 2
local oldCount = complete
oldCount(19, 20)
assert(snapshot.done == 3, "A late count escaped its tab")
fixture.fire("TABS_CHANGED"); fixture.drain()
oldCount(19, 20)
assert(provider.GetSnapshot().done == nil, "A new tab inherited the old count")
complete(11, 25)
assert(provider.GetSnapshot().done == 11 and progressPaints == beforePaint + 2)
r.Engine.ProgressSoon, r.Engine.GetTabs = nil, originalTabs
fixture.fire("TABS_CHANGED"); fixture.drain()

-- Native localized material formatting consumes a copied, bounded structure.
local ui = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    Compat = r.Compat,
    Thousands = tostring,
    RegisterDefaults = function() end,
    On = function() end
}
assert(loadfile(NativePath("forever", "Polestar/UI/UI.lua")))("Polestar", ui)
r.UI.MaterialsLine = ui.UI.MaterialsLine
local nativeGoal = {
    t = "auction",
    text = "Buy Linen Cloth",
    status = "active",
    index = 1,
    materials = { bank = 12, mail = 3, toGet = 5, alts = { { name = "Other", count = 2 } } }
}
local copied = P.CopyGoal(nativeGoal)
local fact = P.Resolve(r, copied)
assert(fact.action == "buy" and fact.context:find("12 in your bank", 1, true) and fact.context:find("5 to buy", 1, true))
nativeGoal.materials.bank, nativeGoal.materials.alts[1].name = 99, "Changed"
assert(copied.materials.bank == 12 and copied.materials.alts[1].name == "Other")
assert(P.Resolve(r, { t = "collect", text = "Gather Cloth" }).action == "collect")
assert(P.Resolve(r, { t = "getfp", text = "Learn the flight path" }).travelType == "taxi")
assert(P.Resolve(r, { t = "enter", text = "Enter the mine" }).action == "travel")
assert(P.Resolve(r,
    { t = "turnin", text = "Turn in Task", directText = "Accept and hand in during the same conversation" }).context)

-- Load Polestar's installed public follower API, without running its login/UI.
r.L = ui.L
local messages, modules, tickers = {}, {}, {}
for _, name in ipairs({ "RegisterDefaults", "RegisterEvent", "UnregisterEvent", "OnLogin", "OnInit" }) do r[name] = function() end end
r.On = function(event, fn) messages[event] = fn end
r.SafeCall = function(fn) return fn() end
r.NewTicker = function(_, fn)
    local ticker = { callback = fn, Cancel = function(self) self.cancelled = true end }
    tickers[#tickers + 1] = ticker
    return ticker
end
r.Nav.RegisterModule = function(value) modules[#modules + 1] = value end
r.Nav.GetTarget = function() return { map = 1, x = 50, y = 50, label = "Guide target" } end
r.Nav.Reapply = function() for _, value in ipairs(modules) do if value.OnTarget then value:OnTarget() end end end
local samples = 0
r.Nav.Sample = function() samples = samples + 1 end
r.Nav.arrow = { frame = { IsShown = function() return false end } }
assert(loadfile(NativePath("forever", "Polestar/Nav/Journey.lua")))("Polestar", r)
local routing = true
NS.IsRoutingEnabled = function() return routing end
local markerStates = {}
fixture.settings["nav.gameMarker"] = true
r.Nav.LightMarker = function() markerStates[#markerStates + 1] = r.Get("nav.gameMarker") end
NS.RefreshPolestarNavigationOwnership()
assert(provider.GetFollowerStatus() and r.Nav.FollowerPins() and r.Nav.FollowerShows())
assert(markerStates[1] == false and provider.GetSavedNavigationOption("nav.gameMarker") == true)
local ticker = assert(tickers[1], "Polestar follower did not start its ticker")
assert(#tickers == 1 and not ticker.cancelled)
ticker.callback()
assert(samples == 1, "Hidden native arrow lost native route sampling")
fixture.drain()
local received = provider.counters.received
for _ = 1, 100 do messages.ROUTE_ADVANCED() end
fixture.drain()
assert(provider.counters.received == received, "Unchanged follower notifications rebuilt the guide")
for _, guide in ipairs({ "zygor", "dugi", "rxp", "polestar" }) do
    NS.GetActiveGuideProvider = function() return guide end
    NS.RefreshPolestarNavigationOwnership()
    assert(provider.GetFollowerStatus() and #tickers == 1, "Guide switch released follower")
end
assert(r.Get("nav.tomtom") == false, "TomTom conflict protection removed")
fixture.settings["nav.blizzardWaypoint"] = true
assert(r.Get("nav.blizzardWaypoint") == true, "Private Blizzard setting interception remains")
routing = false
local inCombat = true
_G.InCombatLockdown = function() return inCombat end
NS.RefreshPolestarNavigationOwnership()
assert(provider.GetFollowerStatus() and not ticker.cancelled, "Combat toggle invoked native bridge refresh")
inCombat = false
NS.RefreshPolestarNavigationOwnership()
assert(not provider.GetFollowerStatus() and not r.Nav.FollowerPins() and not r.Nav.FollowerShows() and ticker.cancelled)
assert(markerStates[2] == true and fixture.settings["nav.gameMarker"] == true)
assert(r.Get("nav.tomtom") == true and fixture.settings["nav.arrow"] == nil, "Native preferences changed")
routing = true
NS.RefreshPolestarNavigationOwnership()
assert(provider.GetFollowerStatus() and #tickers == 2, "Follower failed to rearm after routing toggle")
print("Polestar current travel inputs, presentation and installed follower lifecycle passed")

-- Exercise the installed engine's actual success, failure and selected-goal
-- contract through the provider and the shared guide authority.
local e, nav = r.Engine, r.Nav
local guide, current = e.GetGuide(), e.GetStepIndex()
local originalWaypoint = e.GetWaypoint()
local waypoint, manualPoint = originalWaypoint, nil
local nativeSuggestions = {
    {
        step = 12,
        index = 1,
        quest = 81,
        appeared = 20,
        t = "turnin",
        status = "active",
        text = "Turn in another quest"
    },
    {
        step = -2,
        index = 82,
        quest = 82,
        appeared = 26,
        t = "turnin",
        status = "active",
        text = "Turn in The Spare Key",
        hereText = "Turn in The Spare Key to Lin"
    },
}
local nativeRows = {}
for i, goal in ipairs(nativeSuggestions) do nativeRows[i] = { s = goal.step, g = goal.index, goal = goal } end
e.GetWhileHereList = function() return nativeSuggestions end
local regularView = e.GetStepView
e.GetStepView = function(index, shared) if index == current then return regularView(index, shared) end end
e.GetWaypoint = function() return waypoint end
local canAim, publishWaypoint, held, releases, markers = true, true, false, 0, 0
local env = {
    Engine = e,
    guide = guide,
    current = current,
    Own = { hereOn = nativeRows, hereSeenAt = function() return { map = 1, x = 42, y = 63 } end },
    Spots = { chosen = {}, pinned = {} },
    waypointOf = function(_, _, point) if canAim then return point end end,
}
env.evaluate = function()
    if not publishWaypoint then return end
    local goal = assert(env.aim)
    waypoint = {
        stepIndex = goal.step,
        goalIndex = goal.index,
        quest = goal.quest,
        map = 1,
        x = 42,
        y = 63,
        kind = goal.t
    }
    fixture.fire("WAYPOINT_CHANGED")
end
dofile("tests/guide_parity/native_function.lua")("forever", "Polestar/Core/Engine.lua", "Engine.AimWhileHere", env)
e.DismissWhileHere = function() return true end
nav.IsOverride = function() return manualPoint ~= nil and not held end
nav.IsHeld = function() return held end
local replaceMethod = dofile("tests/replace_method.lua")
replaceMethod(nav, "GetTarget", function() return manualPoint or waypoint end)
nav.ReleaseTarget = function()
    releases = releases + 1; manualPoint = nil
end
r.UI.GuideFrame = { UpdateTargets = function() markers = markers + 1 end }

local db, releasesByAuthority, plans = { activeRouteSource = "guide" }, 0, {}
local state = NS.State.routing
NS.GetDB = function() return db end
NS.GetSavedActiveRouteSource = function() return db.activeRouteSource end
NS.SetActiveRouteSource = function(source) db.activeRouteSource = source end
NS.ClearManualRoute = function(reason, options)
    assert(reason == "PolestarNearbySelected" and options.preserveManualQueue)
    local adopted = state.pendingManualAuthority or state.manualAuthority
    state.pendingManualAuthority, state.manualAuthority = nil, nil
    releasesByAuthority = releasesByAuthority + 1
    if adopted and adopted.sourceAddon == "polestar" then nav.ReleaseTarget() end
end
NS.RouteViaBackend = function(_, x, y, title, _, options)
    assert(options.authority == "guide" and options.guideProvider == "polestar")
    plans[#plans + 1] = { x = x, y = y, title = title }
    return true
end
assert(loadfile("bridge/routing/guide.lua"))()
NS.RegisterGuideTargetProvider("polestar", fixture.provider)
fixture.provider.installHooks(function(reason, options) NS.ScheduleGuideProviderEvaluation("polestar", reason, options) end)
fixture.drain()
plans = {}

local function viewerAim()
    return provider.Action("here", guide.id, current, 26, provider.GetSnapshot().epoch)
end
local function markManual(record, pending)
    manualPoint = { map = 1, x = 20, y = 30 }
    if pending then state.pendingManualAuthority = record else state.manualAuthority = record end
    db.activeRouteSource = "manual"
end
local adopted = { sourceAddon = "polestar" }
markManual(adopted, true)
canAim = false
assert(not e.AimWhileHere(2) and not viewerAim())
canAim, publishWaypoint = true, false
assert(e.AimWhileHere(2) and not viewerAim(), "Native success without a matching waypoint took over")
publishWaypoint = true
assert(provider.Action("dismiss_here", guide.id, current, 26, provider.GetSnapshot().epoch))
assert(not provider.Action("here", guide.id, current, 27, provider.GetSnapshot().epoch))
assert(not provider.Action("here", guide.id, current, 26, provider.GetSnapshot().epoch - 1))
fixture.drain()
assert(state.pendingManualAuthority == adopted and releasesByAuthority == 0 and releases == 0 and #plans == 0)

-- The Viewer identifies a suggestion by its appearance, independent of its slot.
nativeRows[1], nativeRows[2] = nativeRows[2], nativeRows[1]
nativeSuggestions[1], nativeSuggestions[2] = nativeSuggestions[2], nativeSuggestions[1]
assert(viewerAim() and not state.pendingManualAuthority and not manualPoint)
fixture.drain()
assert(releasesByAuthority == 1 and releases == 1 and markers == 1 and #plans == 1)
assert(plans[1].x == .42 and plans[1].y == .63 and plans[1].title == nativeSuggestions[1].hereText)

-- Native clicks keep their own success return and their own target release.
markManual({}, false)
fixture.provider.installHooks(function(reason, options) NS.ScheduleGuideProviderEvaluation("polestar", reason, options) end)
assert(e.AimWhileHere() and manualPoint and releasesByAuthority == 2)
nav.ReleaseTarget()
fixture.drain()
assert(markers == 1 and releases == 2)
markManual({}, false)
provider.Schedule("explicit", true)
assert(viewerAim() and releasesByAuthority == 3 and releases == 3 and markers == 2)
local replacement = {}
markManual(replacement, true)
fixture.drain()
assert(state.pendingManualAuthority == replacement and releasesByAuthority == 3,
    "Deferred guide refresh cleared a newer manual route")
held = true
assert(not viewerAim() and releasesByAuthority == 3 and releases == 3)
print("Polestar nearby aim uses the native result and exact waypoint with a single guide takeover")
