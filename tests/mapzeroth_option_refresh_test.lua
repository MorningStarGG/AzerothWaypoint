local replaceMethod = dofile("tests/replace_method.lua")
local NativePath = dofile("tests/native_path.lua")
assert(loadfile("tests/mapzeroth_roads_test.lua"))()
local addon = MapzerothAddon
addon.DEFAULT_LOADING_SCREEN_TAX, addon.DEFAULT_REAGENT_SAVING, addon.RULESET = 5, 120, "forever"
MapzerothRebuildDB = { settings = { routeMode = "safest", groundRouter = false } }
assert(loadfile(NativePath("forever", "Mapzeroth/Options.lua")))("Mapzeroth", addon)
-- Exercise graph-only routing with the current Forever router switched off.
assert(loadfile(NativePath("forever", "Mapzeroth/NavGround.lua")))("Mapzeroth", addon)
local f = assert(loadfile("tests/route_planning_fixture.lua"))()("mapzeroth", true)
local NS = f.NS
local create = CreateFrame
CreateFrame = function(...)
    local frame = create(...)
    frame.RegisterUnitEvent = frame.RegisterEvent
    return frame
end
assert(loadfile("bridge/routing/walking.lua"))()
assert(loadfile("bridge/routing/walking_presentation.lua"))()
assert(loadfile("bridge/routing/backends/mapzeroth_ground.lua"))()
assert(loadfile("bridge/routing/backends/mapzeroth.lua"))()
local backend = NS.RoutingBackend_Mapzeroth
backend.Initialize()
-- This case stays on one map. The base fixture deliberately offsets
-- projected placements onto map 2 for its cross-map checks.
addon.PlaceAt = function(_, map, x, y) return { id = "goal", mapID = map, x = x, y = y } end
local graphPlan = addon.Journey.PlanEntry
replaceMethod(addon.Journey, "PlanEntry", function(self, session, entry)
    if addon.Options:Get("routeMode") == "fastest" then
        return { steps = { { method = "walk", path = { session.start, entry.dest } } } }
    end
    return graphPlan(self, session, entry)
end)
local record = f.start(1, .9, .1, "Road preference")
f.drain()
assert(record.backend == "mapzeroth" and #record.legs > 2)
local stateFingerprint = record._routeBackendStateFingerprint
addon.Options:Set("waypointRoute", "on")
f.drain(0); f.drain(.36)
assert(record._coreLastBackendValidationReason == nil, "Native waypoint offers should not invalidate an AWP plan")
addon.Options:Set("reagentSaving", 90)
f.drain(0); f.drain(.36)
assert(record._coreLastBackendValidationReason == "MAPZEROTH_OPTION_reagentSaving"
    and record._routeBackendStateFingerprint ~= stateFingerprint,
    "Native reagent threshold should validate the active plan")
local fingerprint = record.planFingerprint
addon.Options:Set("routeMode", "fastest")
f.drain(0); f.drain(.36)
assert(record.planFingerprint ~= fingerprint and #record.legs == 1,
    "Native route mode change did not replace the active road geometry")
addon.Options:Set("routeMode", "safest")
f.drain(0); f.drain(.36)
assert(#record.legs > 2, "Changing back to roads did not restore geometry")
local previous = record.planFingerprint
f.combat = true
addon.Options:Set("routeMode", "fastest")
f.drain(1)
assert(record.planFingerprint == previous, "Setting change replanned during combat")
f.combat = false
f.event("PLAYER_REGEN_ENABLED"); NS.FlushDeferredRouteBackendStateValidations(); f.drain(.36); f.drain(.36)
assert(#record.legs == 1, "Deferred road preference was lost after combat")

-- A projected graph endpoint can be a carrier before AWP's exact final
-- destination. It must not make acceptance skip newly inserted road legs.
addon.Options:Set("routeMode", "fastest")
replaceMethod(addon.Journey, "PlanEntry", function()
    if addon.Options:Get("routeMode") == "safest" then return graphPlan() end
    return {
        steps = { {
            method = "walk",
            path = {
                { mapID = 1, x = .1, y = .1 }, { mapID = 1, x = .9, y = .1 }, { mapID = 1, x = .9, y = .5 },
            }
        } }
    }
end)
record = f.start(1, .91, .51, "Exact off-graph destination")
f.drain(1)
NS.Internal.RouteProgress.EnsureLeg(record)
assert(record.currentLeg.routeLegKind == "carrier" and record.currentLeg.walking.to.anchor)
addon.Options:Set("routeMode", "safest")
f.drain(0); f.drain(.36)
NS.Internal.RouteProgress.EnsureLeg(record)
assert(record.currentLegIndex == 1 and record.currentLeg.fixedWalkingGeometry,
    "Route acceptance skipped the new road geometry by matching its old walking endpoint")

-- An ordinary route can be active when spirit is released. If there is no
-- walking path, hold a direct heading and recover the planner when alive.
local ghost, ghostPlans = false, 0
UnitIsGhost = function() return ghost end
local context, planEntry = addon.GetPlayerContext, addon.Journey.PlanEntry
replaceMethod(addon, "GetPlayerContext", function(self)
    local ctx = context(self)
    ctx.ghost, ctx.ghostSpeed = ghost, ghost and 8.2 or nil
    return ctx
end)
replaceMethod(addon.Journey, "PlanEntry", function(self, session, entry)
    if ghost then
        ghostPlans = ghostPlans + 1; return nil
    end
    return planEntry(self, session, entry)
end)
f.behavior.zygor = "success"
record = f.start(1, .91, .51, "Life state changes")
f.drain(1)
assert(record.backend == "mapzeroth")
ghost = true
backend.OnLifeStateChanged()
backend.OnLifeStateChanged()
f.drain(1); f.drain(1)
assert(record.backend == "direct" and ghostPlans == 1, "Ghost fallback did not retain a direct heading")
ghost = false
backend.OnLifeStateChanged()
f.drain(1); f.drain(1)
assert(record.backend == "mapzeroth", "Resurrection did not recover Mapzeroth without a zone change")
addon.GetPlayerContext, addon.Journey.PlanEntry = context, planEntry

-- Shared travel preferences participate in the same invalidation path.
for _, setting in ipairs({ { "avoidTram", true }, { "cooldownSaving", 240 } }) do
    local before = record._routeBackendStateFingerprint
    addon.Options:Set(setting[1], setting[2])
    f.drain(0); f.drain(.36)
    assert(record._routeBackendStateFingerprint ~= before, setting[1])
end

-- Offroading invalidates even when the graph-only fixture leaves geometry
-- unchanged. Native SetWalkMode updates two saved options in one operation.
if addon.Options:Get("groundRough") then
    local beforeRough = record._routeBackendStateFingerprint
    addon.Options:Set("groundRough", "little")
    f.drain(0); f.drain(.36)
    assert(record._routeBackendStateFingerprint ~= beforeRough, "Offroading did not refresh the route")
end
if addon.Options.SetWalkMode then
    local original, modePlans = addon.Journey.PlanEntry, 0
    replaceMethod(addon.Journey, "PlanEntry", function(...)
        modePlans = modePlans + 1
        return original(...)
    end)
    for _, mode in ipairs({ "fastest", "safest", "auto" }) do
        local beforeMode, beforePlans = record._routeBackendStateFingerprint, modePlans
        addon.Options:SetWalkMode(mode)
        f.drain(0); f.drain(.36)
        assert(record._routeBackendStateFingerprint ~= beforeMode and modePlans == beforePlans + 1)
    end
    addon.Journey.PlanEntry = original
end

local from = { id = "player", mapID = 1, x = .35, y = .25 }
addon.GetPlayerStart = function() return from end

-- Mapzeroth prices a mount it has seen even when the riding spell is not
-- reported by the client. Only a new effective speed should replan.
assert(loadfile(NativePath("forever", "Mapzeroth/MovementSpeed.lua")))("Mapzeroth", addon)
addon.WALK_SPEED, addon.RidingSkills = 7, { { spellID = 33388, bonus = .6 } }
addon.World.GetFlag = function() return false end
local ridingBonus, mounted, plans = nil, false, 0
IsMounted = function() return mounted end
replaceMethod(addon, "GetPlayerContext", function()
    local ctx = context()
    ctx.knowsSpell, ctx.ridingBonus = function() return false end, ridingBonus
    return ctx
end)
replaceMethod(addon.Journey, "PlanEntry", function(_, session, entry)
    plans = plans + 1
    return {
        steps = { {
            method = "walk",
            path = { session.start, entry.dest },
            iconSource = select(2, addon:GetGroundSpeed(nil, session.ctx))
        } }
    }
end)
record = f.start(1, .6, .8, "Riding destination")
f.drain(1)
assert(plans == 1)
mounted = true
f.event("PLAYER_MOUNT_DISPLAY_CHANGED")
f.event("PLAYER_MOUNT_DISPLAY_CHANGED")
f.drain(.5)
assert(plans == 1)
ridingBonus = .6
f.drain(.5); f.drain(.36)
assert(plans == 2, "Learning the effective native riding speed did not refresh the route once")
mounted = false
f.event("PLAYER_MOUNT_DISPLAY_CHANGED")
mounted = true
f.event("PLAYER_MOUNT_DISPLAY_CHANGED")
f.drain(1); f.drain(.36)
assert(plans == 2, "Dismounting or mounting at a known rank replanned")
f.taxi = true
f.event("PLAYER_MOUNT_DISPLAY_CHANGED")
f.drain(1)
assert(plans == 2, "Getting on a taxi refreshed riding guidance")

print("Native Mapzeroth Safest and Fastest changes refresh accepted geometry and defer through combat")
