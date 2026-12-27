-- Run Daylight's installed turn-in handler through the real supertrack hook.
local path = dofile("tests/native_path.lua")
local make = dofile("tests/route_planning_fixture.lua")
local function setup()
    local f = make("zygor", false)
    local ns, routing = f.NS, f.NS.State.routing
    local focus = 0
    local tracked = {
        SetSuperTrackedQuestID = function(id) focus = id end,
        GetSuperTrackedQuestID = function() return focus end,
        IsSuperTrackingAnything = function() return focus ~= 0 end,
    }
    _G.C_SuperTrack = tracked
    _G.C_QuestLog = {
        IsOnQuest = function() return true end,
        GetTitleForQuestID = function() return "Next campaign quest" end,
        GetNextWaypoint = function() return 1412, .42, .5 end,
    }
    _G.Enum = { SuperTrackingMapPinType = {}, QuestClassification = { Campaign = 1 } }
    _G.hooksecurefunc = function(owner, key, hook)
        local original = owner[key]
        owner[key] = function(...)
            original(...)
            hook(...)
        end
    end
    _G.debugstack = function()
        return (debug.traceback():gsub("/", "\\"))
    end
    ns.State.init = { playerLoggedIn = true }
    ns.IsTrackedQuestAutoRouteEnabled = function() return f.auto end
    ns.GetGenericAddonBlizzardTakeoverDecision = function(name) return true, "unknown_enabled", name end
    ns.Log = function() end
    ns.ZGV = function() return f.zygor end
    ns.ReadWaypointCoords = function(record) return record.mapID, record.x, record.y end
    f.auto, f.behavior.zygor = true, "success"
    for _, file in ipairs({
        "core/quest_data", "core/quest_text", "bridge/routing/queues/state", "bridge/routing/queues/items",
        "bridge/routing/queues/routing", "bridge/routing/queues/policy",
        "bridge/takeovers/tomtom_bridge_blizzard_core", "bridge/takeovers/tomtom_bridge_quest_takeover",
    }) do
        dofile(file .. ".lua")
    end
    assert(ns.InstallBlizzardTakeoverHooks())
    local quests = {
        Scenario = { Call = function(fn, ...) if fn then return fn(...) end end },
        Data = { Headers = function() return nil, nil, { [42] = 2, [43] = 1, [44] = 3 } end },
        Tracker = { Shown = function(id) return id ~= 43 end },
    }
    local game = setmetatable({
        DaylightUI = { IS_RETAIL = true, L = {}, IsSecret = function() return false end, SafeCall = ns.SafeCall },
        UnitExists = function() return f.busy end,
        C_QuestInfoSystem = { GetQuestClassification = function() return 1 end },
        C_CampaignInfo = { GetCampaignID = function(id) return id == 44 and 6 or 5 end },
    }, { __index = _G })
    local sections = assert(loadfile(path("retail", "DaylightUI_Quests/Sections.lua")))
    setfenv(sections, game)("DaylightUI_Quests", quests)
    quests.Sections.OnEvent("QUEST_TURNED_IN", 41)
    return f, routing, tracked
end

local f, routing, tracked = setup()
f.busy = true
f.drain(1)
assert(not tracked.IsSuperTrackingAnything())
f.busy = false
local manual = f.start(1412, .6, .7, "Manual destination")
f.drain(.5)
assert(routing.manualAuthority == manual)
f.drain(1)
assert(tracked.GetSuperTrackedQuestID() == 42 and routing.manualAuthority == manual)

f, routing, tracked = setup()
f.behavior.zygor = function() return "pending" end
local pending = f.start(1412, .6, .7, "Pending destination")
f.drain(1.1)
assert(tracked.GetSuperTrackedQuestID() == 42 and routing.pendingManualAuthority == pending)

f, routing, tracked = setup()
f.auto = false
f.drain(1.1)
assert(tracked.GetSuperTrackedQuestID() == 42 and not routing.manualAuthority)

f, routing, tracked = setup()
tracked.SetSuperTrackedQuestID(44)
f.drain(1.1)
assert(tracked.GetSuperTrackedQuestID() == 44 and routing.manualAuthority.identity.questID == 44)

f, routing, tracked = setup()
local ns = f.NS
ns.RegisterGuideTargetProvider("wowpro", {
    isLoaded = function() return true end,
    getVisibilityState = function() return "visible" end,
})
routing.activeGuideProvider = "wowpro"
routing.guideRouteStates.wowpro = { semanticQuestID = 42, guideProvider = "wowpro" }
f.zygor = { CurrentStep = { goals = { { questid = 44 } } } }
assert(ns.IsCurrentGuideStepQuest(42) and not ns.IsCurrentGuideStepQuest(44))
f.drain(1.1)
assert(tracked.GetSuperTrackedQuestID() == 42 and not routing.manualAuthority)

f, routing, tracked = setup()
f.drain(1.1)
assert(routing.manualAuthority.identity.questID == 42, "An idle player should still get automatic routing")

-- Explicit clicks continue through the normal confirmation path.
f, routing, tracked = setup()
local clicked
f.NS.BeginPendingGuideTakeover = function(request) clicked = request.questID end
local native = dofile("tests/guide_parity/native_function.lua")
local clicks = {}
native("retail", "DaylightUI_Quests/Clicks.lua", "Clicks.Focus", { Clicks = clicks, DUI = { SafeCall = f.NS.SafeCall } })
local function OnClick() clicks.Focus({ id = 44 }) end
OnClick()
assert(clicked == 44)
f.drain(1.1)
assert(tracked.GetSuperTrackedQuestID() == 44)
print("Daylight campaign handoff preserves manual, pending and matching guide routes")
