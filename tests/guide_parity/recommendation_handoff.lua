-- Two quests at one contact. The installed guide chooses the current quest,
-- reads the changed log and publishes again while its native window is closed.
local fixture = dofile("tests/guide_parity/fixture.lua")
local path = dofile("tests/native_path.lua")
local function noop() end
local function empty() return {} end
local function yes() return true end
local function loadModule(addon, file, runtime)
    assert(loadfile(path("forever", addon .. "/" .. file .. ".lua")))(addon, runtime)
end

local function beeline(f, stop)
    local r = {
        Style = {
            C = {},
            Hex = function() return "" end,
            QuestColor = noop,
            Kind = function(s) return { verb = s.k == "accept" and "Accept" or "Turn in" } end
        }
    }
    SlashCmdList = {}
    -- Both quests and the player are at the same contact. Beeline checks
    -- world-space distance before treating an offered pickup as stale.
    local hbd = {
        GetWorldCoordinatesFromZone = function(_, x, y, map) return x * 1000, y * 1000, map end,
        GetPlayerWorldPosition = function() return f.x * 1000, f.y * 1000, f.map end
    }
    LibStub = function(name) return name == "HereBeDragons-2.0" and hbd or {} end
    loadModule("Beeline", "Core", r)
    loadModule("Beeline", "Util", r)
    r.Jobs = { Inside = function() return false end }
    r.LogError = function(event, err) error(event .. ": " .. tostring(err), 0) end
    loadModule("Beeline", "State", r)
    r.State.Snapshot = noop -- the delayed SavedVariables export is separate from the live log
    loadModule("Beeline", "Engine", r)
    loadModule("Beeline", "UI/Card/Text", r)
    r.ENGLISH, r.db = true, { showNext = 1 }
    r.char = { manualDone = {}, skipped = {} }
    r.MapSpot = function(i) return nil, i end
    local steps = {}
    for i, q in ipairs(stop.quests) do
        steps[i] = { k = stop.kind, q = q.id, npc = stop.npc, name = q.name, m = f.map, x = f.x, y = f.y }
    end
    BeelineData = { id = "handoff", title = "Test route", steps = steps }
    f.load("integrations/guides/beeline/navigation")
    f.NS.Internal.BeelineNavigation.IsOwned = yes
    f.load("integrations/guides/beeline/provider")
    f.load("integrations/guides/beeline/controls")
    f.NS.GetGuideTargetProvider("beeline").installHooks()
    r.Engine.Refresh()
    return f.NS.Internal.BeelineProvider, function(event, id)
        r.Fire(event, id)
    end
end

local function aurora(f, stop)
    local point = { map = f.map, x = f.x, y = f.y }
    local r = {
        L = function(key) return key end,
        read = function(fn, ...) if fn then return fn(...) end end,
        Nav = {
            FAR = 100000,
            Player = function() return point end,
            Between = function() return 0 end,
            Nearest = function(points) return points[1], 0 end,
            Dist = function() return 0 end,
            ZoneName = function() return "Test zone" end
        },
        Learn = {
            Refresh = noop,
            Features = empty,
            TopFeature = noop,
            Pref = function() return 1 end,
            Effort = function(_, seconds) return seconds end,
            EffortFor = function(_, _, seconds) return seconds end,
            StepShown = noop,
            StepDone = noop
        },
        Swarm = { ValueFactor = function() return 1 end, Effort = function(_, seconds) return seconds end, Info = noop },
        Loot = { BuildIndex = noop },
        UI = { PreviewRows = function() return 1 end, SetWaypoint = noop },
        db = {},
        char = { skip = {} },
        SPECIALQ = {},
        Log = noop,
        Print = error
    }
    local db = {
        ready = true,
        quests = {},
        Available = yes,
        Init = yes,
        Objectives = empty,
        PreOf = empty,
        PrereqsDone = yes,
        TargetsKnown = yes,
        Spawns = function() return { point } end,
        Q = function(_, field) if field == "finishedBy" then return { { 1 } } end end,
        SourceName = function() return stop.npc end,
        NpcName = function() return stop.npc end,
        BuildCandidates = noop,
        BuildServices = noop,
        Trim = noop,
        services = {},
        dungeons = {}
    }
    r.DB = db
    for i, q in ipairs(stop.quests) do
        db.quests[q.id] = {
            id = q.id,
            name = q.name,
            lvl = 21,
            req = 1,
            xp = 3000 / i,
            starters = { { "npc", 1 } },
            finishers = { { "npc", 1 } }
        }
    end
    db.QuestName = function(id) return db.quests[id].name end
    C_Timer.NewTicker = noop
    loadModule("AuroraGuide", "Player", r)
    loadModule("AuroraGuide", "Planner", r)
    loadModule("AuroraGuide", "API", r)
    AuroraGuide = r
    local built
    local firstFrame = #f.frame.frames + 1
    assert(r.Planner:Build(function() built = true end))
    -- Build indexes asynchronously in the game. Step its actual OnUpdate.
    for index = firstFrame, #f.frame.frames do
        local frame = f.frame.frames[index]
        local update = frame:GetScript("OnUpdate")
        if update then
            for _ = 1, 30 do
                if built or not frame:GetScript("OnUpdate") then break end
                update(frame)
            end
        end
    end
    assert(built, "AuroraGuide did not finish indexing the fixture DB")
    f.load("integrations/guides/auroraguide/source")
    f.load("integrations/guides/auroraguide/provider")
    f.NS.GetGuideTargetProvider("auroraguide").installHooks()
    local function refresh()
        r.Player:RefreshCompleted()
        r.Player:RefreshLog()
        r.Planner:Compute()
        r.API._Computed()
    end
    refresh()
    return f.NS.Internal.AuroraGuideProvider, refresh
end

return function(key, scenario, inspectViewer)
    -- The matrix reuses each authored scenario across providers. Give this
    -- transition its own mutable quest log even if an assertion fails.
    local source = scenario.stop
    local stop = { kind = source.kind, npc = source.npc, dialog = source.dialog, gossip = source.gossip, quests = {} }
    for i, q in ipairs(source.quests) do stop.quests[i] = { id = q.id, name = q.name, state = q.state } end
    local f = fixture.setup("forever", { stop = stop })
    local first, second = unpack(stop.quests)
    local log = C_QuestLog
    local function entries()
        local rows = {}
        for _, q in ipairs(stop.quests) do
            if log.IsOnQuest(q.id) then rows[#rows + 1] = { questID = q.id, title = q.name } end
        end
        return rows
    end
    log.GetNumQuestLogEntries = function() return #entries() end
    log.GetInfo = function(i) return entries()[i] end
    log.GetAllCompletedQuestIDs = function()
        local done = {}
        for _, q in ipairs(stop.quests) do if log.IsQuestFlaggedCompleted(q.id) then done[#done + 1] = q.id end end
        return done
    end
    log.GetQuestObjectives = function(id)
        if log.IsOnQuest(id) then
            return { {
                text = "Collect supplies",
                finished = log.IsComplete(id),
                numRequired = 1,
                numFulfilled = log.IsComplete(id) and 1 or 0
            } }
        end
        return {}
    end
    UnitLevel = function() return 21 end
    time = function() return 10000 end
    local setup = key == "auroraguide" and aurora or beeline
    local api, refresh = setup(f, stop)
    f.flush()
    local adapter = f.NS.GetGuideTargetProvider(key)
    local common = f.NS.Internal.GuideTrackerViewer
    f.load("integrations/guides/viewer_actions")
    common.CreateNativeFrameCloak = function() return { Refresh = noop } end
    common.SourceViewer = {
        Register = function(spec)
            assert(#spec.frames() == 0); return { GetStatus = noop }
        end
    }
    f.NS.GetGuideActionSettings = empty
    f.load("integrations/guides/guide_actions")
    f.load("integrations/guides/" .. key .. "/viewer")
    local actions = common.GuideActions
    local function read(q)
        assert(not api.lastError, api.lastError)
        local snapshot = api.GetSnapshot()
        local target = assert(adapter.extractTarget(), "Missing " .. key .. " target: " .. snapshot.state)
        local shown, queue, icon = fixture.publish(f, target)
        local title = (stop.kind == "accept" and "Accept" or "Turn in") .. " '" .. q.name .. "'"
        assert(shown.overlayTitle == title, tostring(shown.overlayTitle) .. " expected " .. title)
        assert(shown.carrierTitle == title and shown.pinpointSubtext == "Talk to " .. stop.npc)
        assert(shown.semanticQuestID == q.id and icon == (stop.kind == "accept" and "AvailableQuest" or "CompleteQuest"))
        assert(queue.mirrorTitle == title and queue.semanticQuestID == q.id and
            queue.pinpointSubtext == shown.pinpointSubtext)
        assert(target.mapID == f.map and target.x == f.x and target.y == f.y)
        if inspectViewer then inspectViewer(snapshot, q) end
        local found
        for _, row in ipairs(snapshot.steps[1].rows) do
            if row.questID == q.id and row.text and row.text:find(q.name, 1, true) then
                found = true; break
            end
        end
        assert(found, "Viewer lost " .. title)
        local copy = {}
        for k, v in pairs(target) do copy[k] = v end
        copy.title, copy.subtext = shown.overlayTitle, shown.pinpointSubtext
        copy.semanticKind, copy.semanticQuestID = shown.semanticKind, shown.semanticQuestID
        copy.iconHintKind, copy.iconHintQuestID = shown.iconHintKind, shown.semanticQuestID
        return copy
    end
    local a = read(first)
    f.openGossip()
    read(first)
    f.openDialog(second.id)
    read(first)
    f.closeDialog()
    read(first)
    local before = api.GetSnapshot()
    local firstAction = assert(actions.providers[key].collect().actions[1])
    assert(firstAction.payload == stop.npc and actions.IsCurrent(key, firstAction))
    local menu = {}
    local root = {
        CreateButton = function(_, label, fn)
            menu[label] = fn
            return { SetEnabled = noop }
        end
    }
    if key == "beeline" then
        local currentRow
        for _, row in ipairs(before.steps[1].rows) do
            if row.kind == "goal" and row.questID == first.id then
                currentRow = row; break
            end
        end
        api.AddStepMenu(root, before, assert(currentRow))
        api.GetRuntime().Engine.Undo = function() error("Stale menu undid the new step") end
    else
        local native = api.GetRuntime()
        native.UI.current = native.Planner.steps[1]
        native.UI.actBtns = { [2] = { enabled = true, label = "Later" } }
        native.UI.LaterButton = function() error("Stale menu postponed the new recommendation") end
        api.AddTaskMenu(root, before)
    end
    first.state = stop.kind == "accept" and "active" or "rewarded"
    refresh(stop.kind == "accept" and "QUEST_ACCEPTED" or "QUEST_TURNED_IN", first.id)
    f.flush()
    local b = read(second)
    assert(before.controlsSig ~= api.GetSnapshot().controlsSig, "Previous action still owns the new quest")
    assert(not actions.IsCurrent(key, firstAction), "A previous quest's target control remained usable")
    local nextAction = assert(actions.providers[key].collect().actions[1])
    assert(nextAction.payload == stop.npc and actions.IsCurrent(key, nextAction))
    assert(menu[key == "beeline" and "Undo Beeline Action" or "Later"])()
    assert(not api.RunAction("reload", before.id, before.current, before.taskKey, before.epoch))
    local wakes = 0
    f.NS.ScheduleGuideProviderEvaluation = function() wakes = wakes + 1 end
    refresh("QUEST_LOG_UPDATE"); f.flush()
    read(second)
    assert(wakes == 0, "An unchanged quest log woke the route planner")
    return a, b
end
