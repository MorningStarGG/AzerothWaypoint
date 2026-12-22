local make = dofile("tests/route_planning_fixture.lua")
local native = dofile("tests/guide_parity/native_function.lua")
local f = make("mapzeroth", true)
local NS, routing = f.NS, f.NS.State.routing
NS.State.init = { playerLoggedIn = true }
local guideVisibility = "absent"
NS.GetGuideVisibilityState = function() return guideVisibility end
NS.IsTrackedQuestAutoRouteEnabled = function() return true end
NS.Log = function() end
NS.ZGV = function() end
NS.ReadWaypointCoords = function(record) return record.mapID, record.x, record.y end

local autoClear, focus, watched, lookups = false, 0, {}, 0
local activeQuests = {}
NS.IsUntrackedQuestAutoClearEnabled = function() return autoClear end
C_QuestLog = {
    IsOnQuest = function(id) return activeQuests[id] ~= false end,
    GetQuestWatchType = function(id) return watched[id] end,
    RemoveQuestWatch = function(id) watched[id] = nil end,
    GetNextWaypoint = function(id)
        lookups = lookups + 1; return 1412, id / 100, .5
    end,
    GetTitleForQuestID = function(id) return "Quest " .. id end,
}
Enum = { SuperTrackingMapPinType = {} }
C_SuperTrack = {
    SetSuperTrackedQuestID = function(id) focus = id end,
    GetSuperTrackedQuestID = function() return focus end,
}
hooksecurefunc = function(owner, key, hook)
    local original = owner[key]
    owner[key] = function(...)
        original(...)
        hook(...)
    end
end
for _, name in ipairs({ "state", "items", "routing", "policy" }) do
    assert(loadfile("bridge/routing/queues/" .. name .. ".lua"))()
end
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("bridge/takeovers/tomtom_bridge_blizzard_core.lua"))()
assert(loadfile("bridge/takeovers/tomtom_bridge_quest_takeover.lua"))()
NS.IsExplicitUserSupertrack = function() return false end
assert(NS.InstallBlizzardTakeoverHooks())

-- Questie 12.22 queues tracker layout instead of updating it directly.
-- This fixture exercises focus and watches, with layout stubbed on both builds.
local tracker = { Update = function() end, QueueUpdate = function() end }
local env = {
    Questie = { db = { profile = {}, char = {} }, Debug = function() end, IsForever = true },
    QuestieTracker = tracker,
    QuestieCompat = { IsSuperTrackingSupported = function() return true end },
    ActiveQuests = { Iterate = function() return function() end end },
    TrackerUtils = {},
    MapIconVisibility = { ToggleQuestNotes = function() end },
    TaintWatch = { Note = function() end },
    CommsVisibility = { ScheduleSnapshot = function() end },
    QuestieCombatQueue = { Queue = function(_, callback) callback() end },
}
native("forever", "Questie/Modules/QuestieCompat.lua", "QuestieCompat.ClearSuperTrackedQuest", env)
env._ClearSuperTrackedQuest = function(id)
    if focus == id then env.QuestieCompat.ClearSuperTrackedQuest() end
end
native("forever", "Questie/Modules/Tracker/TrackerUtils.lua", "TrackerUtils:UnFocus", env)
native("forever", "Questie/Modules/Tracker/QuestieTracker.lua", "QuestieTracker:Toggle", env)
native("forever", "Questie/Modules/Tracker/QuestieTracker.lua", "QuestieTracker:UntrackQuestId", env)

local function Follow(id)
    env.Questie.db.char = { TrackerFocus = id, TrackedQuests = { [id] = true } }
    env.Questie.db.profile.trackerEnabled = true
    watched[id] = 1
    f.behavior.mapzeroth = "success"
    C_SuperTrack.SetSuperTrackedQuestID(id)
    f.drain()
    assert(routing.manualAuthority.identity.questID == id)
end

local function HoldPlan()
    f.behavior.mapzeroth = function() return "pending" end
end

local function FinishPlan(attempt)
    attempt:Complete({
        status = "success",
        legs = { NS.RouteSpecials.MakeDestinationLeg("mapzeroth", attempt.mapID, attempt.x, attempt.y, attempt.title) },
    })
    f.drain(.01)
end

Follow(10)
local oldQueue = routing.manualAuthority.queueID
HoldPlan()
local manual = f.start(1412, .6, .7, "Manual destination")
f.drain(.01)
local attempt = f.lastAttempt
tracker:Toggle()
assert(not routing.manualAuthority and routing.pendingManualAuthority == manual, "Toggle interrupted the replacement")
assert(not NS.RouteQueueInternal.GetQueueByID(oldQueue), "The retired quest stop remained restorable")
FinishPlan(attempt)
assert(routing.manualAuthority == manual)

Follow(10)
tracker:UntrackQuestId(10)
f.drain()
assert(focus == 0 and not routing.manualAuthority, "Native unfocus should release its route with auto-clear off")

Follow(10)
local otherQuest = env.Questie.db.char
Follow(11)
env.Questie.db.char = otherQuest
tracker:UntrackQuestId(10)
f.drain()
assert(focus == 11 and routing.manualAuthority.identity.questID == 11)

Follow(10)
local questieMeta = NS.BuildRouteMeta(NS.BuildExternalTomTomIdentity({ from = "Questie" }, 1412, .3, .4), {
    sourceAddon = "Questie", manualQuestID = 10, questContext = { questID = 10 },
})
assert(NS.RequestManualRoute(1412, .3, .4, "Questie pin", questieMeta))
f.drain()
local explicit = routing.manualAuthority
tracker:UntrackQuestId(10)
f.drain()
assert(routing.manualAuthority == explicit, "Unfocus cleared a placed Questie waypoint with auto-clear off")
autoClear = true
watched[10] = 1
tracker:UntrackQuestId(10)
f.drain()
assert(not routing.manualAuthority, "Auto-clear did not clear the untracked quest waypoint")

HoldPlan()
C_SuperTrack.SetSuperTrackedQuestID(10)
f.drain(.01)
assert(routing.pendingManualAuthority._automaticQuestRoute)
attempt = f.lastAttempt
C_SuperTrack.SetSuperTrackedQuestID(0)
FinishPlan(attempt)
assert(not routing.pendingManualAuthority and not routing.manualAuthority, "Cleared focus committed an automatic route")

local queue = NS.RouteQueueInternal
f.behavior.mapzeroth = "success"
local queued = queue.CreateDestinationQueue({
    { mapID = 1412, x = .3, y = .4, title = "Quest stop",      meta = questieMeta },
    { mapID = 1412, x = .5, y = .4, title = "First other stop" },
    { mapID = 1412, x = .6, y = .4, title = "Last other stop" },
}, "imported")
queue.AddManualQueue(queued, false)
assert(NS.RouteQueueByID(queued.id, 1))
f.drain()
HoldPlan()
assert(NS.RouteQueueByID(queued.id, 2))
f.drain(.01)
manual, attempt = routing.pendingManualAuthority, f.lastAttempt
C_QuestLog.RemoveQuestWatch(10)
f.drain(.01)
assert(routing.pendingManualAuthority == manual and #queued.items == 2)
FinishPlan(attempt)
assert(routing.manualAuthority == manual and manual.queueItemIndex == 1 and queued.activeItemIndex == 1)

Follow(10)
HoldPlan()
assert(NS.RouteQueueByID(queued.id, 2))
f.drain(.01)
manual, attempt = routing.pendingManualAuthority, f.lastAttempt
C_QuestLog.RemoveQuestWatch(10)
f.drain(.01)
C_SuperTrack.SetSuperTrackedQuestID(0)
FinishPlan(attempt)
assert(routing.manualAuthority == manual, "Watch-first cleanup interrupted a replacement")

f.behavior.mapzeroth = "success"
local removedTarget = queue.CreateDestinationQueue({
    { mapID = 1412, x = .5, y = .4, title = "Keep this stop" },
    { mapID = 1412, x = .3, y = .4, title = "Remove this stop", meta = questieMeta },
}, "imported")
queue.AddManualQueue(removedTarget, false)
assert(NS.RouteQueueByID(removedTarget.id, 1))
f.drain()
local keptRoute = routing.manualAuthority
HoldPlan()
assert(NS.RouteQueueByID(removedTarget.id, 2))
f.drain(.01)
attempt = f.lastAttempt
C_QuestLog.RemoveQuestWatch(10)
f.drain(.01)
FinishPlan(attempt)
assert(routing.manualAuthority == keptRoute and not routing.pendingManualAuthority and #removedTarget.items == 1,
    "A removed selection replaced the active route")

Follow(10)
local takeovers = NS.Internal.BlizzardTakeovers
local confirmed = 0
takeovers.BlizzardKinds.taxi_node = {
    commitPending = function()
        confirmed = confirmed + 1; return true
    end
}
guideVisibility = "visible"
assert(NS.BeginPendingGuideTakeover({ kind = "taxi_node", pinID = 15 }))
C_SuperTrack.SetSuperTrackedQuestID(0)
f.drain(10)
assert(confirmed == 1, "Clearing quest focus cancelled an unrelated confirmation")
guideVisibility = "absent"

Follow(10)
local data = NS.Internal.QuestData
local before = lookups
data.RequestRefresh(11)
f.drain(.01)
f.drain(.1)
assert(lookups == before, "An unrelated provider update resolved the active quest")
data.RequestRefresh(10)
data.RequestRefresh(11)
f.drain(.01)
f.drain(.1)
assert(lookups == before + 1, "The batch did not resolve the matching quest once")
data.RequestRefresh()
f.drain(.01)
f.drain(.1)
assert(lookups == before + 2, "The broad refresh did not resolve the active quest")
NS.ScheduleActiveQuestBackedManualRefresh("QUEST_LOG_UPDATE", 10)
Follow(11)
before = lookups
f.drain(.1)
assert(lookups == before, "An old timer resolved the new route")
Follow(10)
HoldPlan()
manual = f.start(1412, .6, .7, "Newer selection")
f.drain(.01)
attempt = f.lastAttempt
data.RequestRefresh(10)
f.drain(.01)
f.drain(.1)
assert(routing.pendingManualAuthority == manual, "Refreshing quest data replaced the newer selection")
FinishPlan(attempt)
for _, event in ipairs({ "QUEST_TURNED_IN", "QUEST_REMOVED" }) do
    Follow(10)
    NS.ScheduleActiveQuestBackedManualRefresh(event, 10)
    NS.ScheduleActiveQuestBackedManualRefresh("QUEST_LOG_UPDATE")
    NS.ScheduleActiveQuestBackedManualRefresh("QUEST_LOG_UPDATE", 11)
    data.RequestRefresh(10)
    f.drain(.01)
    f.drain(.1)
    assert(not routing.manualAuthority, "A generic refresh replaced " .. event)
end

print("Installed Questie focus ownership, pending and queued routes, and scoped quest refreshes passed")
