local path = dofile("tests/native_path.lua")
local folder = "APR/APR-Core/features/questing/"
local suggestionsFile = path("forever", folder .. "QuestLogSuggestions.lua")
local native = dofile("tests/guide_parity/native_function.lua")
local session = dofile("tests/guide_restore_test.lua")
dofile("tests/daylight_fixture.lua")

local function Exercise(owner, scenario)
    local manual = scenario == "manual" or scenario == "manual_pending"
    local NS, db, _, routes, flush = session(owner, manual and "manual" or "guide")
    local routing = NS.State.routing
    local destination = { title = "Meet at the flight master" }
    if manual then
        routing[scenario == "manual_pending" and "pendingManualAuthority" or "manualAuthority"] = destination
    end
    NS.IsRoutingEnabled = function() return scenario ~= "routing_off" end
    NS.IsAPRLoaded = function() return APR ~= nil end
    NS.GetGuideTrackerViewerProviderSettings = function() return { enabled = true } end
    NS.RegisterExternalWaypointSource = function() end
    NS.ClearManualRoute = function() error("APR's route choice cleared a manual destination") end
    for _, file in ipairs({ "core/quest_data", "core/quest_text", "integrations/guides/presentation",
        "integrations/guides/quest_selection", "integrations/guides/source_runtime",
        "integrations/guides/apr/apr_presentation" }) do
        dofile(file .. ".lua")
    end
    NS.Internal.APRPresentation.ResolveStep = function(_, step)
        return { title = step.label, stepKey = "Qpart", primaryQuestID = 42 }
    end

    local routesByKey = {
        old = { label = "Previous APR route", steps = { { label = "Old goal", Coord = { x = 1, y = 1 } } } },
        new = {
            label = "Chapter containing the quest",
            steps = {
                { label = "Accept the quest",  PickUp = { 42 },      Coord = { x = 2, y = 2 } },
                { label = "Work on the quest", Qpart = { [42] = { 1 } }, Coord = { x = 3, y = 3 } },
            }
        },
    }
    local hasQuest, choose, cancel = true, nil, nil
    C_Map = { GetBestMapForUnit = function() return 1412 end }
    C_QuestLog = {
        GetNumQuestLogEntries = function() return hasQuest and 1 or 0 end,
        GetInfo = function() return { questID = 42 } end,
    }
    APRData, APRCustomPath, APRZoneCompleted = { player = { old = 1, new = 1 } }, { player = {} }, { player = {} }
    local function Yes() return true end
    APR = {
        PlayerID = "player",
        ActiveRoute = scenario == "same_chapter" and "new" or "old",
        settings = { profile = { enableAddon = true } },
        GetSettingsProfile = function(self) return self.settings.profile end,
        GetRouteData = function(_, key) return routesByKey[key] end,
        GetRouteSteps = function(_, key) return routesByKey[key].steps end,
        GetStep = function(self, index) return routesByKey[self.ActiveRoute].steps[index] end,
        GetRouteMapID = function() return 1412 end,
        GetPlayerMapPos = function(_, _, x, y) return x / 10, y / 10 end,
        GetStepCoord = function(_, step) return step.Coord, 1412 end,
        GetRouteVisibility = function() return "visible" end,
        CanStartRoute = Yes,
        IsRouteCompatibleWithClient = Yes,
        EvaluateRouteConditions = Yes,
        AreConditionalFiltersMet = Yes,
        GetPlayerEffectiveLevel = function() return 10 end,
        GetRawStepCount = function() return 2 end,
        GetRouteSignature = function() return "signature" end,
        SetRouteProgress = function(_, key, index) APRData.player[key] = index end,
        RouteCatalog = { GetLevelRange = function() return 1, 20 end },
        questionDialog = {
            CreateSelectionPopup = function(_, _, _, results, confirm, onCancel)
                choose = function() confirm(results[1]) end
                cancel = onCancel
            end,
            CreateMessagePopup = function() assert(not hasQuest) end,
        },
        routeconfig = { SendCustomPathUpdate = function() end },
    }
    local function Trace(_, fn) return fn end
    native("forever", folder .. "StepTransitions.lua", "APR:ActivateRoute", {
        APR = APR, APRTrace = Trace, InvalidateStep = function() end, RecordTransition = function() end,
    })
    local chapterSearch = assert(loadfile(suggestionsFile))
    setfenv(chapterSearch, setmetatable({
        APRTrace = Trace,
        LibStub = function() return { GetLocale = function() return {} end } end,
    }, { __index = _G }))()
    dofile("integrations/guides/apr/apr_provider.lua")
    NS.StartGuideRoutingEvaluation()
    flush()

    local before = #routes
    local search = APR.QuestLogSuggestions
    local job = {
        player = "player",
        profile = APR.settings.profile,
        path = APRCustomPath.player,
        active = APR.ActiveRoute,
        questID = 42
    }
    search.job = job
    search:ShowResults(job, { { key = "new", data = routesByKey.new, count = 1, localZone = true } })
    flush()
    assert(APR.ActiveRoute == job.active and #routes == before, "Browsing changed navigation")

    if scenario == "cancel" then
        cancel()
        choose()
    else
        if scenario == "stale_quest" then hasQuest = false end
        if scenario == "passive_first" then NS.ScheduleGuideProviderEvaluation("apr", "passive") end
        choose()
        if scenario == "newer_guide" then assert(NS.SelectGuideProvider("polestar")) end
        if scenario == "newer_chapter" then assert(APR:ActivateRoute("old", "native_update")) end
        if scenario == "newer_manual" or scenario == "manual_at_evaluation" then
            if scenario == "newer_manual" then NS.ClearPendingGuideSelection() end
            routing.pendingManualAuthority = destination
            db.activeRouteSource = "manual"
        end
    end
    flush()

    if scenario == "cancel" or scenario == "stale_quest" or scenario == "newer_chapter" then
        assert(APR.ActiveRoute == "old" and #routes == before and NS.GetActiveGuideProvider() == owner, scenario)
        return
    end
    assert(APR.ActiveRoute == "new" and APRData.player.new == 2, scenario)
    local snapshot = NS.Internal.APRProvider.GetSnapshot()
    assert(snapshot.id == "new" and snapshot.current == 2 and snapshot.target.x == .3, scenario)
    if manual or scenario == "newer_manual" or scenario == "manual_at_evaluation" then
        assert((routing.manualAuthority or routing.pendingManualAuthority) == destination
            and db.activeRouteSource == "manual" and NS.GetActiveGuideProvider() == owner and #routes == before, scenario)
    elseif scenario == "routing_off" then
        assert(NS.GetActiveGuideProvider() == owner and #routes == before, scenario)
    elseif scenario == "newer_guide" then
        assert(NS.GetActiveGuideProvider() == "polestar" and routes[#routes] == "polestar", scenario)
        for i = before + 1, #routes do assert(routes[i] ~= "apr", scenario) end
    else
        assert(NS.GetActiveGuideProvider() == "apr" and #routes == before + 1 and routes[#routes] == "apr", scenario)
    end
end

for _, scenario in ipairs({ "confirm", "same_chapter", "passive_first", "manual", "manual_pending", "newer_manual",
    "manual_at_evaluation", "newer_guide", "newer_chapter", "routing_off", "cancel", "stale_quest" }) do
    Exercise("zygor", scenario)
end
Exercise("apr", "confirm")
print("APR quest-log confirmation switches guides and preserves manual and newer selections")
