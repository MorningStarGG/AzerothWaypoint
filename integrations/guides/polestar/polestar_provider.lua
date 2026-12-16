-- ============================================================
-- Polestar guide provider
-- ============================================================
--
-- Publishes Polestar's active guide destination and forwards guide choices and
-- service searches to its native APIs.

local NS = _G.AzerothWaypointNS
local P = NS.Internal.PolestarPresentation
local Source = NS.Internal.GuideSourceRuntime
local QuestSelection = NS.Internal.GuideQuestSelection
local EMPTY = {}
local API = { counters = { received = 0, coalesced = 0, built = 0, reused = 0, waypoint = 0 } }
NS.Internal.PolestarProvider = API
local snapshot = { state = "loading", current = 0, total = 0, steps = {}, tabs = {} }
local target, explicit, routeSchedule, subscribed
local epoch, presentationRevision = 0, 0
local observation = Source.CreateObservation()
local listeners, hooked = {}, setmetatable({}, { __mode = "k" })
local progressListeners, pendingProgress = {}, nil
local required = { "GetGuide", "GetStepIndex", "GetStepView", "GetWaypoint", "GetTabs", "Prev", "Next", "Skip", "AimGoal" }
local workFields = { "map", "x", "y", "f", "z" }
local waypointFields = { "stepIndex", "goalIndex", "map", "x", "y", "f", "z", "r", "spot", "area", "search", "via",
    "keepHearth", "escort", "label", "warning" }
local escortNPC, escortHint
local function EscortHint(r, id)
    local escort = r.Nav and r.Nav.escort
    local navTarget = id and P.Call(r.Nav, "GetTarget")
    if not navTarget or navTarget.escort ~= id or not P.Call(escort, "InSight", id) then return end
    local sex = P.Call(escort, "Sex")
    local key = sex == 3 and "Stay with her" or sex == 2 and "Stay with him" or "Stay close"
    return r.L and r.L[key] or key
end

local readingHelpers = { "ReadingGoal", "GoalLine", "GoalSubline", "GoalDetail", "GroupName" }

function API.GetRuntime()
    if not NS.IsWoWForever() then return nil end
    local r = rawget(_G, "Polestar")
    if type(r) ~= "table" or type(r.On) ~= "function" or type(r.Off) ~= "function" then return nil end
    for _, key in ipairs(required) do if type(r.Engine) ~= "table" or type(r.Engine[key]) ~= "function" then return nil end end
    return r
end

NS.IsPolestarLoaded = function() return API.GetRuntime() ~= nil end
function API.GetSnapshot() return snapshot end

function API.Subscribe(fn) listeners[#listeners + 1] = fn end

function API.SubscribeProgress(fn) progressListeners[#progressListeners + 1] = fn end

if not NS.IsWoWForever() then return end
local Native = NS.Internal.NativeMapWaypoints

local function PublishProgress(done, count)
    if snapshot.done == done and snapshot.count == count then return end
    snapshot.done, snapshot.count = done, count
    for _, fn in ipairs(progressListeners) do fn(snapshot) end
end

local function ProgressReady(pending, done, count)
    if pending ~= pendingProgress or pending.epoch ~= epoch or pending.runtime ~= API.GetRuntime()
        or pending.guide ~= P.Call(pending.runtime.Engine, "GetGuide") then
        return
    end
    local _, tab = P.Call(pending.runtime.Engine, "GetTabs")
    if tab ~= pending.tab or snapshot.id ~= pending.guide.id or snapshot.activeTab ~= tab then return end
    PublishProgress(done, count)
end

local function ContentSignature(s, t)
    s.target = t
    local parts = { Source.Signature(s), s.rawCurrent, epoch, s.activeTab or 0,
        s.destinationReason or "", tostring(s.resumeEarlier) }
    for _, step in ipairs(s.steps) do
        parts[#parts + 1] = tostring(step.index) .. (step.sticky and "s" or "")
        for _, item in ipairs(step.materialBagItems or EMPTY) do
            parts[#parts + 1] = table.concat({ item.item or "", item.need or "", item.have or "", tostring(item.done) },
                ":")
        end
        for _, row in ipairs(step.rows) do
            parts[#parts + 1] = table.concat({ row.goalIndex or "", row.stepIndex or "",
                row.hereSerial or "", row.wayChoice or "", row.usableItem or "", tostring(row.tickable), tostring(row
                .ticked) }, ":")
            local point = row.hoverGoal
            if point then
                parts[#parts + 1] = table.concat({ "hover", point.map or "", point.x or "", point.y or "",
                    tostring(point.f or ""), row.hoverNPC or "" }, ":")
            end
            local d = row.interaction
            if d then
                parts[#parts + 1] = table.concat({ d.action, d.step, d.epoch, d.target or "", d.goal or "",
                    d.tab or "", d.quest or "", d.answer or "", d.item or "", d.way or "" }, ":")
            end
        end
    end
    for _, tab in ipairs(s.tabs) do
        parts[#parts + 1] = tab.id; parts[#parts + 1] = tab.title
    end
    if t then
        parts[#parts + 1] = tostring(t.navigationHeight) .. ":" .. tostring(t.navigationContinent)
        parts[#parts + 1] = table.concat({ t.navigationNpcID or "", t.navigationObjectID or "", t.polestarEscort or "" },
            ":")
        parts[#parts + 1] = table.concat({ tostring(t.keepBindReturn), t.approachMapID or "",
            t.approachX or "", t.approachY or "", t.approachHeight or "" }, ":")
        local area = t.navigationArea
        if area then
            parts[#parts + 1] = table.concat({ area.id, area.radius, area.arrivalRadius,
                tostring(area.search), tostring(area.height), tostring(area.continent), area.spotCount or 0 }, ":")
        end
    end
    return table.concat(parts, "\031")
end

local function PublicNumber(value)
    if type(issecretvalue) == "function" and issecretvalue(value) then return end
    if type(value) == "number" and value == value and math.abs(value) < math.huge then return value end
end

local function IsBattleground(runtime, map)
    return PublicNumber(map) and P.Call(runtime.Nav, "IsBattlegroundMap", map) == true
end

local function NavigationArea(r, wp, map, x, y, guideID)
    local radius = PublicNumber(wp.area)
    local arrival = PublicNumber(wp.r) or PublicNumber(r.Nav and r.Nav.DEFAULT_RADIUS)
    if not radius or radius <= 0 or not arrival or arrival < 0 then return end
    local spot = PublicNumber(wp.spot)
    local c = P.Call(r.Compat, "MapToWorld", map, x * 100, y * 100)
    return {
        id = table.concat({ guideID, wp.stepIndex, wp.goalIndex, spot or "single" }, ":"),
        radius = radius,
        arrivalRadius = arrival,
        search = wp.search == true,
        spot = spot,
        spotCount = type(wp.spots) == "table" and #wp.spots or nil,
        height = PublicNumber(wp.z),
        continent = PublicNumber(c)
    }
end

local function NativeQuestState(runtime, id)
    return P.Call(runtime.Compat, "IsOnQuest", id), P.Call(runtime.Compat, "IsQuestReadyForTurnIn", id)
end

local function LevelReturn(d)
    local r = API.GetRuntime()
    local e, frame = r and r.Engine, r and r.UI and r.UI.GuideFrame
    local g = P.Call(e, "GetGuide")
    if not g or g.id ~= d.guide or epoch ~= d.epoch or P.Call(e, "GetStepIndex") ~= d.step then return end
    local view = P.Call(e, "GetStepView", d.step, true)
    local goal = view and view.goals and view.goals[d.goal]
    local step = g.steps and g.steps[d.step]
    local raw = step and step.goals and step.goals[d.goal]
    if not goal or goal.status == "done" or goal.status == "na" or goal.status == "skipped" or not raw then return end
    local back = P.Call(frame, "LevelBack", g, raw)
    if type(back) == "table" and type(back.id) == "string" and tonumber(raw.level) then
        return back, tonumber(raw.level),
            frame
    end
end

-- ============================================================
-- Guide questions and row actions
-- ============================================================

local function LiveQuestion(engine, step)
    if not step or P.Call(engine, "GetLiveStep") ~= step then return end
    local quest, title, info = P.Call(engine, "GroupQuestion")
    if type(quest) == "number" then
        if type(info) ~= "table" then info = nil end
        return quest, P.Text(title), info and info.escort == true, info and P.Text(info.text)
    end
end

local function ResolveGroupAnswer(d)
    local r = API.GetRuntime()
    local e = r and r.Engine
    local answer = e and rawget(e, "AnswerGroup")
    if type(answer) ~= "function" or (d.answer ~= "do" and d.answer ~= "skip") then return end
    local g = P.Call(e, "GetGuide")
    local _, tab = P.Call(e, "GetTabs")
    if g and g.id == d.guide and epoch == d.epoch and tab == d.tab
        and P.Call(e, "GetStepIndex") == d.step and LiveQuestion(e, d.step) == d.quest then
        return answer
    end
end

local function ResolveSkip(d)
    local r = API.GetRuntime()
    local e = r and r.Engine
    local g = P.Call(e, "GetGuide")
    local _, tab = P.Call(e, "GetTabs")
    if not e or not g or g.id ~= d.guide or epoch ~= d.epoch or tab ~= d.tab
        or P.Call(e, "GetStepIndex") ~= d.current then
        return
    end
    if d.action == "skip_step" then
        if d.step == d.current and d.step > 0 then return e.Skip end
        return
    end
    if type(e.SkipQuest) ~= "function" or P.Call(e, "IsQuestSkipped", d.quest) ~= d.restore then return end
    local goal
    if d.here then
        for _, entry in ipairs(P.Call(e, "GetWhileHereList") or EMPTY) do
            if entry.appeared == d.here and entry.step == d.step and entry.index == d.goal then
                goal = entry
                break
            end
        end
    else
        local view = P.Call(e, "GetStepView", d.step, true)
        goal = view and view.goals and view.goals[d.goal]
    end
    if goal and goal.quest == d.quest and (d.restore or (goal.status ~= "done" and goal.status ~= "na"
            and goal.status ~= "skipped")) then
        return e.SkipQuest
    end
end

function API.GetQuestSkipAction(s, row)
    local quest = PublicNumber(row.questID)
    if not quest or quest < 1 or quest ~= math.floor(quest) or not row.goalIndex or not row.stepIndex then return end
    local r = API.GetRuntime()
    local e = r and r.Engine
    if not e or type(e.SkipQuest) ~= "function" then return end
    local restore = P.Call(e, "IsQuestSkipped", quest)
    if type(restore) ~= "boolean" or (not restore and (row.skippedQuest or row.status == "complete")) then return end
    return {
        provider = "polestar",
        action = "skip_quest",
        guide = s.id,
        epoch = s.epoch,
        tab = s.activeTab,
        current = s.rawCurrent,
        step = row.stepIndex,
        goal = row.goalIndex,
        here = row.hereSerial,
        quest = quest,
        restore = restore,
        label = restore and "Restore This Quest" or "Skip This Quest",
        detail = not restore and "Polestar also skips quests that depend on this quest." or nil
    }
end

local function ResolveProfessionAction(d)
    local r = API.GetRuntime()
    local e = r and r.Engine
    local g = P.Call(e, "GetGuide")
    if not g or g.id ~= d.guide or epoch ~= d.epoch or P.Call(e, "GetStepIndex") ~= d.step then return end
    local step = snapshot.steps and snapshot.steps[1]
    for _, row in ipairs(step and step.rows or EMPTY) do
        if row.interaction == d then return r, e end
    end
end

local function CycleMethod(e, goal)
    if not goal or goal.status == "done" or goal.status == "skipped" or goal.unavailable == "skipped" then return end
    if type(goal.alternatives) == "number" and goal.alternatives > 0 and e.CycleCandidate then return "CycleCandidate" end
    if type(goal.spots) == "number" and goal.spots > 1 and e.CycleSpot then return "CycleSpot" end
end

local function CycleOwner(d)
    local r = API.GetRuntime()
    local e = r and r.Engine
    local g = P.Call(e, "GetGuide")
    local _, tab = P.Call(e, "GetTabs")
    if not g or g.id ~= d.guide or d.tab ~= tab or d.epoch ~= epoch or P.Call(e, "GetStepIndex") ~= d.current then return end
    local step = g.steps and g.steps[d.step]
    local goal = step and step.goals and step.goals[d.goal]
    if not goal or goal ~= d.record or P.Call(e, "IsAreaGoal", goal) then return end
    local view = P.Call(e, "GetStepView", d.step, true)
    if CycleMethod(e, view and view.goals and view.goals[d.goal]) == d.method then return r, e end
end

function API.GetCycleAction(s, row)
    if row.hereSerial or row.skippedQuest or row.status == "complete" or not row.goalIndex then return end
    local r = API.GetRuntime()
    local e = r and r.Engine
    local g = P.Call(e, "GetGuide")
    local step = g and g.id == s.id and g.steps and g.steps[row.stepIndex]
    local goal = step and step.goals and step.goals[row.goalIndex]
    if not goal or P.Call(e, "IsAreaGoal", goal) then return end
    local view = P.Call(e, "GetStepView", row.stepIndex, true)
    local method = CycleMethod(e, view and view.goals and view.goals[row.goalIndex])
    if not method then return end
    return {
        provider = "polestar",
        action = "cycle",
        method = method,
        record = goal,
        epoch = s.epoch,
        tab = s.activeTab,
        guide = s.id,
        current = s.rawCurrent,
        step = row.stepIndex,
        goal = row.goalIndex,
        label = method == "CycleSpot" and "Next Spawn Spot" or "Next Target",
    }
end

function API.GetRowActionState(d)
    if InCombatLockdown() then return false, "This guide control is unavailable during combat." end
    if d.action == "cycle" then return CycleOwner(d) ~= nil, "The goal or its alternatives changed." end
    if d.action == "group_choice" then
        return ResolveGroupAnswer(d) ~= nil, "The quest choice changed."
    end
    if d.action == "skip_quest" or d.action == "skip_step" then
        return ResolveSkip(d) ~= nil, "The guide entry changed. Open its menu again."
    end
    if d.action == "profession_spec" or d.action == "profession_material" then
        return ResolveProfessionAction(d) ~= nil, "The profession step changed."
    end
    local back = LevelReturn(d)
    return back ~= nil and back.id == d.target, "The guide suggestion changed."
end

function API.RunRowAction(d)
    if d.action == "cycle" then
        if InCombatLockdown() then return false end
        local r, e = CycleOwner(d)
        if not r or not e or not P.Call(e, d.method, d.step, d.goal) then return false end
        if d.step == d.current then
            P.Call(r.Nav, "ReleaseTarget")
            P.Call(r.UI and r.UI.GuideFrame, "UpdateTargets")
        end
        API.Schedule("cycle")
        return true
    end
    if d.action == "profession_spec" or d.action == "profession_material" then
        if InCombatLockdown() then return false, "This guide control is unavailable during combat." end
        local r, e = ResolveProfessionAction(d)
        if not r then return false, "The profession step changed." end
        local result
        if d.action == "profession_spec" then
            result = P.Call(e, "ToggleGoal", d.step, d.goal)
        elseif d.way == "vendor" or d.way == "bank" or d.way == "mail" then
            if d.way ~= "vendor" then
                local view = P.Call(e, "GetStepView", d.step, true)
                local model = view and P.Call(e, "KindModel", "get", view, "profession")
                local pickup
                for _, item in ipairs(model and model.items or EMPTY) do
                    local way = item.ways and item.ways[1]
                    if item.item == d.item and not item.done and way and way.current
                        and way.way == d.way and way.goalIndex == d.goal then
                        pickup = true; break
                    end
                end
                if not pickup then return false, "The material pickup changed." end
            end
            result = P.Call(e, "AimGoal", d.step, d.goal)
            if result then API.Activate() end
        else
            result = P.Call(r.Materials, "SetWay", d.guide, d.item, d.way)
        end
        if result then API.Schedule(d.action) end
        return result == true
    end
    if d.action == "skip_quest" or d.action == "skip_step" then
        if InCombatLockdown() then return false, "This guide control is unavailable during combat." end
        local skip = ResolveSkip(d)
        if not skip then return false, "The guide entry changed. Open its menu again." end
        local ok, result = pcall(skip, d.quest, not d.restore)
        if not ok or not result then return false end
        -- A progress change uses the provider's ordinary refresh. Explicit
        -- activation would let it take over a manual route.
        API.Schedule(d.action)
        return true
    end
    if d.action == "group_choice" then
        if InCombatLockdown() then return false, "This guide control is unavailable during combat." end
        local answer = ResolveGroupAnswer(d)
        if not answer then return false, "The quest choice changed." end
        answer(d.quest, d.answer)
        API.Schedule("quest_choice")
        return true
    end
    local enabled, reason = API.GetRowActionState(d)
    if not enabled then return false, reason end
    local back, _, frame = LevelReturn(d)
    if not frame or type(frame.GoLevel) ~= "function" then return false, "Native guide switching is unavailable." end
    local ok = pcall(frame.GoLevel, back)
    if ok then API.Activate() end
    return ok
end

local function AddGroupChoice(step, runtime, guideID, tab, quest, title, escort, note)
    local L = runtime.L or EMPTY
    local caption = escort and "Escort quest: %s" or "Group quest: %s"
    local heading = string.format(L[caption] or caption, title or tostring(quest))
    table.insert(step.rows, 1, { text = heading, kind = "info", role = "support", status = "warning", fullHeight = true })
    if note then
        table.insert(step.rows, 2,
            { text = note, kind = "info", role = "support", status = "passive", fullHeight = true })
    end
    local accept = escort and "Do it" or "Do it with a group"
    local index = note and 3 or 2
    for offset, answer in ipairs({ "do", "skip" }) do
        local key = answer == "do" and accept or "Skip it"
        local label = L[key] or key
        table.insert(step.rows, index + offset - 1, {
            text = label,
            kind = "info",
            fullHeight = true,
            hideActions = true,
            objectiveKey = "group_choice:" .. quest .. ":" .. answer,
            interaction = {
                provider = "polestar",
                action = "group_choice",
                guide = guideID,
                tab = tab,
                step = step.index,
                epoch = epoch,
                quest = quest,
                answer = answer,
                label = label
            }
        })
    end
end

local function AddLevelReturn(step, view, guideID)
    for _, goal in ipairs(view.goals or EMPTY) do
        if goal.t == "level" then
            local d = {
                provider = "polestar",
                action = "level_return",
                guide = guideID,
                step = view.index,
                goal = goal.index,
                epoch = epoch
            }
            local back, level = LevelReturn(d)
            if back then
                d.target = back.id
                local r = API.GetRuntime()
                local locales = r and rawget(r, "L")
                local format = locales and locales["Level with %s meanwhile: this guide picks up at level %d"]
                    or "Level with %s meanwhile: this guide picks up at level %d"
                local text = string.format(format, back.title or back.id, level)
                d.label = text
                local at = #step.rows + 1
                for i, row in ipairs(step.rows) do
                    if row.goalIndex == goal.index then
                        at = i + 1; break
                    end
                end
                table.insert(step.rows, at, {
                    text = text,
                    kind = "info",
                    status = "passive",
                    fullHeight = true,
                    interaction = d,
                    hideActions = true
                })
            end
        end
    end
end

local function ResolveAlternative(r, guide, waypoint, view, goal, fact)
    local steps = guide.steps
    local step = steps and steps[waypoint.stepIndex]
    local authored = step and step.goals
    local raw = authored and authored[waypoint.goalIndex]
    if not (QuestSelection and raw and raw.either) or (fact.action ~= "accept" and fact.action ~= "turnin") then return end
    local ids, candidates = {}, {}
    for index, candidate in ipairs(view.goals) do
        local definition = authored[index]
        if definition and definition.either and candidate.t == goal.t and type(candidate.quest) == "number"
            and candidate.map == goal.map and candidate.x == goal.x and candidate.y == goal.y and candidate.f == goal.f
            and candidate.npc == goal.npc and candidate.npcName == goal.npcName
            and candidate.status ~= "na" and candidate.status ~= "skipped" and not candidate.unavailable
        then
            ids[#ids + 1], candidates[candidate.quest] = candidate.quest, candidate
        end
    end
    if #ids < 2 then return end
    local id = QuestSelection.Select(fact.action, ids, true, NativeQuestState, r, true)
    local _, choice
    if id then _, choice = P.GoalFacts(r, view, candidates[id]) end
    local title, context = NS.Internal.GuidePresentation.DescribeQuestAlternative(fact.action,
        choice and choice.title, fact.context)
    if title then return { ids = ids, questID = id, title = title, context = context } end
end

local function Refresh()
    local r = API.GetRuntime()
    local e = r and r.Engine
    local g = P.Call(e, "GetGuide")
    local at = P.Call(e, "GetStepIndex") or 0
    local current = P.Call(e, "StepNumber", at) or at
    local total = P.Call(e, "StepTotal") or 0
    local tabs, activeTab = P.Call(e, "GetTabs")
    local done, count
    if g and type(e.ProgressSoon) == "function" then
        local sameTab = pendingProgress and pendingProgress.epoch == epoch
            and pendingProgress.runtime == r and pendingProgress.guide == g
            and pendingProgress.tab == activeTab
        if not sameTab then
            local request = { runtime = r, guide = g, tab = activeTab, epoch = epoch }
            request.callback = function(d, n) ProgressReady(request, d, n) end
            pendingProgress = request
        end
        done, count = P.Call(e, "ProgressSoon", pendingProgress.callback)
        if done == nil and sameTab then
            done, count = snapshot.done, snapshot.count
        end
    else
        pendingProgress = nil
        done, count = P.Call(e, "GetProgress")
    end
    local view = g and P.Call(e, "GetStepView", at, true)
    local along, nearby = P.Call(e, "GetAlong"), P.Call(e, "GetWhileHereList")
    local paused = P.Call(r, "PauseHides", "arrow") == true
    local wp = not paused and P.Call(e, "GetWaypoint") or nil
    local resumeEarlier = g ~= nil and at == 0 and P.Call(e, "EndedOpen") == true
    local work = wp
    if wp and wp.via then work = wp.work end
    local owner = g and type(wp) == "table" and wp.stepIndex and
        (wp.stepIndex == at and view or P.Call(e, "GetStepView", wp.stepIndex, true))
    local nearbyOwner
    local authoredGoal = owner and owner.goals and owner.goals[wp.goalIndex]
    if wp and wp.goalIndex and not authoredGoal and not wp.escort then
        for _, entry in ipairs(nearby or EMPTY) do
            if entry.step == wp.stepIndex and entry.index == wp.goalIndex then
                nearbyOwner = entry; break
            end
        end
    end
    local escortID = wp and wp.escort
    if escortID ~= escortNPC then
        escortNPC = escortID
        escortHint = escortNPC and EscortHint(r, escortNPC)
    end
    local sourceStep = owner and g.steps and g.steps[wp.stepIndex]
    local sourceGoal = sourceStep and sourceStep.goals and sourceStep.goals[wp.goalIndex]
    local leftOut = g and P.Call(r, "Get", "guideWindow.leftOut") and P.Call(e, "LeftOutHere", at)
    local quest, questionTitle, escort, escortNote = LiveQuestion(e, view and view.index)
    local ui = r and r.UI
    local _, caution = P.Call(ui, "StepMark", view, g and g.steps and g.steps[at])
    observation:Begin()
    observation:Push(r ~= nil); observation:Push(g and g.id); observation:Push(g and g.title)
    observation:Push(at); observation:Push(current); observation:Push(total)
    observation:Push(paused); observation:Push(resumeEarlier)
    observation:Push(type(UnitLevel) == "function" and UnitLevel("player"))
    observation:Push(epoch); observation:Push(presentationRevision)
    observation:Push(quest); observation:Push(questionTitle); observation:Push(escort); observation:Push(escortNote)
    observation:Push(caution); observation:Push(escortHint)
    observation:Push(sourceGoal and sourceGoal.class)
    observation:Push(sourceGoal and sourceGoal.skillLine)
    observation:Push(sourceGoal and sourceGoal.skill)
    observation:Push(sourceGoal and sourceGoal.spell)
    for _, method in ipairs(readingHelpers) do
        observation:Push(ui and type(ui[method]) == "function")
    end
    observation:Push(activeTab)
    for _, tab in ipairs(tabs or EMPTY) do
        observation:Push(tab.guideId); observation:Push(tab.title)
    end
    P.ObserveStep(observation, view)
    for _, step in ipairs(along or EMPTY) do P.ObserveStep(observation, step) end
    for _, goal in ipairs(nearby or EMPTY) do
        -- A nearby entry has the same copied goal fields as a normal goal.
        P.ObserveGoal(observation, goal)
        observation:Push(goal.appeared); observation:Push(goal.here); observation:Push(goal.hereText)
        observation:Push(goal.hereSub); observation:Push(goal.hereTip); observation:Push(goal.firstStep)
        observation:Push(goal.later); observation:Push(goal.keptFor)
    end
    if owner ~= view then P.ObserveStep(observation, owner) else observation:Push("current_owner") end
    for _, key in ipairs(waypointFields) do
        observation:Push(wp and wp[key])
    end
    for _, key in ipairs(workFields) do observation:Push(work and work[key]) end
    observation:Push(wp and type(wp.spots) == "table" and #wp.spots)
    for _, entry in ipairs(leftOut or EMPTY) do
        observation:Push(entry.quest); observation:Push(entry.title); observation:Push(entry.kind); observation:Push(
            entry.text)
    end
    if not observation:Finish() then
        PublishProgress(done, count)
        API.counters.reused = API.counters.reused + 1; return false
    end
    local nextSnapshot = {
        id = g and g.id,
        title = P.Text(g and g.title),
        current = current,
        rawCurrent = at,
        epoch = epoch,
        activeTab = activeTab,
        total = total,
        state = not r and "absent" or not g and "empty" or at == 0 and "complete" or "ready",
        steps = {},
        tabs = {},
        destinationReason = paused and "paused" or "no_native_waypoint",
        resumeEarlier = resumeEarlier,
        done = done,
        count = count
    }
    for i, tab in ipairs(tabs or EMPTY) do
        nextSnapshot.tabs[#nextSnapshot.tabs + 1] = {
            id = tab.guideId,
            title = P.Text(tab.title) or tab.guideId,
            index = i,
            active = i == activeTab
        }
    end
    if view then
        nextSnapshot.steps[1] = P.BuildStep(r, view, false)
        if P.Call(e, "GuideKind") == "profession" then
            P.ProfessionRows(r, view, nextSnapshot.steps[1], g.id, epoch)
        end
        AddLevelReturn(nextSnapshot.steps[1], view, g.id)
        P.AddLeftOut(nextSnapshot.steps[1], leftOut)
        if quest then
            AddGroupChoice(nextSnapshot.steps[1], r, g.id, activeTab, quest, questionTitle, escort, escortNote)
        elseif type(caution) == "string" and caution ~= "" then
            table.insert(nextSnapshot.steps[1].rows, 1, {
                text = caution,
                sectionGuidance = "warning",
                purpose = "warning",
                kind = "info",
                role = "support",
                status = "warning",
                fullHeight = true
            })
        end
    end
    for _, step in ipairs(along or EMPTY) do nextSnapshot.steps[#nextSnapshot.steps + 1] = P.BuildStep(r, step, true) end
    local here
    local includeQuests = P.Call(ui and ui.GuideFrame, "KindHas", "whileHereQuests") ~= false
    for _, goal in ipairs(nearby or EMPTY) do
        if includeQuests or not (goal.quest or goal.here == "turnin") then
            local title = goal.here ~= "work" and P.Text(P.Call(ui, "HereText", goal))
                or P.Text(P.Call(ui, "GoalLine", goal, nil, true))
            title = title or P.Text(goal.hereText) or P.Text(goal.text)
            if title then
                if not here then
                    here = { index = at, title = "While you're here", sticky = true, section = "nearby", rows = {}, goals = {} }
                    nextSnapshot.steps[#nextSnapshot.steps + 1] = here
                end
                local tip = P.Text(P.Call(ui, "HereStep", goal, true)) or P.Text(goal.hereTip or goal.detail)
                local sub = P.Text(P.Call(ui, "HereStep", goal)) or P.Text(goal.hereSub)
                here.goals[#here.goals + 1] = P.CopyGoal(goal)
                local row = {
                    text = title,
                    kind = "goal",
                    status = "incomplete",
                    fullHeight = true,
                    action = goal.t,
                    stepIndex = goal.step,
                    goalIndex = goal.index,
                    questID = goal.quest,
                    hereSerial = goal.appeared,
                    hoverTips = tip and { { text = tip, kind = "tip" } } or nil
                }
                P.SetQuestFollowupHover(r, row, goal)
                here.rows[#here.rows + 1] = row
                if sub and sub ~= title then
                    here.rows[#here.rows + 1] = { text = sub, kind = "tip", role = "support", fullHeight = true }
                end
            end
        end
    end
    local nextTarget
    if r and g and type(wp) == "table" and wp.stepIndex and wp.goalIndex then
        nextSnapshot.destinationReason = "unavailable_native_owner"
        local goal = authoredGoal or nearbyOwner
        local map, x, y = P.Coordinates(r, work)
        if IsBattleground(r, map) or IsBattleground(r, work and work.map) then
            nextSnapshot.destinationReason = "battleground_queue"
        elseif map and goal and goal.status ~= "na" and goal.status ~= "skipped" and goal.status ~= "done" and not goal.unavailable then
            local _, fact = P.GoalFacts(r, owner or { goals = EMPTY }, goal)
            if fact then
                local alternative = not nearbyOwner and owner and ResolveAlternative(r, g, wp, owner, goal, fact)
                if alternative then
                    nextSnapshot.handoffQuestIDs, nextSnapshot.handoffAction = alternative.ids, fact.action
                end
                local questID = fact.questID
                if alternative then questID = alternative.questID end
                local context = alternative and alternative.context or fact.context
                if wp.escort then context = escortHint end
                local warning = P.Text(wp.warning)
                if warning then context = warning end
                nextTarget = {
                    mapID = map,
                    x = x,
                    y = y,
                    title = wp.escort and P.Text(wp.label) or nearbyOwner and P.Text(nearbyOwner.hereText)
                        or alternative and alternative.title or fact.title,
                    subtext = context,
                    guideProvider = "polestar",
                    kind = "guide_goal",
                    source = "polestar.step#" .. wp.stepIndex,
                    guideStepIdentity = g.id .. "\031" .. wp.stepIndex .. ":" .. wp.goalIndex,
                    semanticKind = fact.travelType and "travel" or fact.questID and "quest" or "guide",
                    semanticTravelType = fact.travelType,
                    semanticQuestID = questID,
                    iconHintQuestID = questID,
                    iconHintKind = fact.travelType or (fact.questID and "quest" or "guide"),
                    polestarEscort = wp.escort,
                    polestarOwner = wp.stepIndex,
                    polestarGoal = wp.goalIndex,
                    authoredFlight = goal.t == "fly" or nil,
                    polestarAction = fact.action,
                    polestarTitleSource = fact.titleSource,
                    polestarContextSource = warning and "native_warning" or wp.escort and (context and "native_escort") or
                        fact.contextSource,
                    polestarSuppression = fact.suppression
                }
                NS.Internal.GuidePresentation.SetDestinationContext(nextTarget, fact.destinationName,
                    fact.destinationKind,
                    fact.action, questID, nextTarget.title)
                if sourceGoal and not questID and not fact.travelType and (goal.t == "train" or goal.t == "learn" and goal.npc) then
                    local common = NS.Internal.GuidePresentation
                    local profession = common.Profession(sourceGoal.skillLine or sourceGoal.skill,
                        goal.t == "learn" and sourceGoal.spell or nil)
                    local icon = common.ProfessionIcon(profession) or common.TrainingSpellIcon(sourceGoal.spell)
                    if not icon and goal.t == "train"
                        and (sourceGoal.class == true or goal.npc and P.Call(e, "IsClassTrainer", goal.npc)) then
                        local info = P.Call(r.Compat, "GetPlayerInfo")
                        icon = common.ClassTrainerIcon(info and info.class)
                    end
                    nextTarget.destinationServiceIcon = icon
                end
                if not wp.via and not wp.escort and not wp.area and not wp.spot
                    and goal.map == work.map and goal.x == work.x and goal.y == work.y and goal.f == work.f then
                    nextTarget.navigationNpcID = PublicNumber(goal.npc)
                    nextTarget.navigationObjectID = PublicNumber(goal.object)
                end
                nextTarget.keepBindReturn = wp.keepHearth == true or nil
                nextTarget.navigationArea = NavigationArea(r, work, map, x, y, g.id)
                if wp.via and work ~= wp then
                    nextTarget.approachMapID, nextTarget.approachX, nextTarget.approachY = P.Coordinates(r, wp)
                    nextTarget.approachHeight = PublicNumber(wp.z)
                end
                local height = PublicNumber(work.z)
                local continent = PublicNumber(P.Call(r.Compat, "MapToWorld", map, x * 100, y * 100))
                if height and continent then
                    nextTarget.navigationHeight, nextTarget.navigationContinent = height,
                        continent
                end
                nextSnapshot.destinationReason = "native_goal"
            end
        end
    end
    local sig = ContentSignature(nextSnapshot, nextTarget)
    if sig == snapshot.signature then
        PublishProgress(done, count)
        API.counters.reused = API.counters.reused + 1; return false
    end
    API.counters.built = API.counters.built + 1
    nextSnapshot.signature = sig
    snapshot, target = nextSnapshot, nextTarget
    return true
end

-- ============================================================
-- Evaluating the guide target
-- ============================================================

local function Evaluate()
    local intent = explicit
    explicit = false
    local changed = Refresh()
    intent = intent and snapshot.destinationReason ~= "paused"
    if routeSchedule and (changed or intent) then
        routeSchedule("PolestarUpdated",
            intent and { explicit = true, allowProviderSwitch = true } or { presentationRefresh = true })
    end
    for _, fn in ipairs(listeners) do fn(snapshot, changed) end
end
local refreshQueue = NS.Internal.Scheduling.CreateCoalescer(Evaluate)
function API.Schedule(reason, intent)
    API.counters.received = API.counters.received + 1
    if reason == "WAYPOINT_CHANGED" then API.counters.waypoint = API.counters.waypoint + 1 end
    if reason == "guide_quest_dialog" then presentationRevision = presentationRevision + 1 end
    explicit = explicit or intent and P.Call(API.GetRuntime(), "PauseHides", "arrow") ~= true
    if not refreshQueue:Request() then API.counters.coalesced = API.counters.coalesced + 1 end
end

if QuestSelection then QuestSelection.Watch(API) end
function API.Activate()
    if P.Call(API.GetRuntime(), "PauseHides", "arrow") == true then return false end
    if NS.SelectGuideProvider then NS.SelectGuideProvider("polestar", "PolestarSelected") end
    API.Schedule("explicit", true)
    return true
end

local function WireNativeTabs()
    local r = API.GetRuntime()
    local frame = r and r.UI and r.UI.GuideFrame
    for _, tab in ipairs(frame and frame.tabs or EMPTY) do
        if not tab._awpPolestarTab then
            tab._awpPolestarTab = true
            tab:HookScript("OnClick", function(_, button) if button == "LeftButton" then API.Activate() end end)
        end
    end
end

local serviceKinds = {
    anvil = "npc_workshop_blacksmithing",
    pettrainer = "gossip_hunter",
    trainer = "gossip_poi",
    class = "gossip_poi",
    weapon = "gossip_poi",
    repair = "npc_repair",
    reagents = "npc_vendor",
    vendor = "npc_vendor",
    food = "npc_vendor",
    general = "npc_vendor",
    arrows = "npc_vendor",
    bullets = "npc_vendor",
    ranged = "npc_vendor",
    innkeeper = "npc_innkeeper",
    bank = "npc_banker",
    mailbox = "npc_mailbox",
    auction = "npc_auctioneer",
    ["auction-friendly"] = "npc_auctioneer",
    ["auction-neutral"] = "npc_auctioneer",
    flight = "npc_flightmaster",
    flightmaster = "npc_flightmaster",
    stable = "npc_stable_master"
}

local function SearchPoint(point, label, searchKind)
    local r = API.GetRuntime()
    if not r or InCombatLockdown() then return false end
    local map, x, y = P.Coordinates(r, point)
    if not map or IsBattleground(r, map) or IsBattleground(r, point.map) then return false end
    local service = searchKind or point.stop
    local metadata = {
        sourceAddon = "polestar",
        searchKind = serviceKinds[service] or service,
        queueSourceType =
        "transient_source"
    }
    local height = PublicNumber(point.z)
    local continent = PublicNumber(P.Call(r.Compat, "MapToWorld", map, x * 100, y * 100))
    if height and continent then metadata.navigationHeight, metadata.navigationContinent = height, continent end
    return { mapID = map, x = x, y = y, title = P.Text(label) or "Polestar waypoint", meta = metadata }
end

function API.RoutePoint(point, label, searchKind)
    local result = SearchPoint(point, label, searchKind)
    return result and NS.Internal.ServiceSearch.Publish(result) or false
end

local nearbyKinds = {
    anvil = "anvil",
    battlemaster = "battlemaster",
    auctioneer = "auction",
    ["auction-friendly"] = "auction-friendly",
    ["auction-neutral"] = "auction-neutral",
    banker = "bank",
    flightmaster = "flight",
    innkeeper = "innkeeper",
    mailbox = "mailbox",
    repair = "repair",
    vendor = "vendor",
    stable = "stable",
    transmogrifier = "transmogrifier",
    trainer = "trainer",
    riding = "riding",
    food = "food",
    reagents = "reagents",
    class = "class",
    weapon = "weapon",
    general = "general",
    arrows = "arrows",
    bullets = "bullets",
    ranged = "ranged"
}
local Search = NS.Internal.ServiceSearch
local capabilityCache = {}
local function CodexAvailable(r)
    if r.Codex and type(r.Codex.IsLoaded) == "function" and r.Codex.IsLoaded() then return true end
    return C_AddOns and type(C_AddOns.DoesAddOnExist) == "function" and C_AddOns.DoesAddOnExist("Polestar_Codex")
        and NS.IsAddonEnabledForCurrentCharacter and NS.IsAddonEnabledForCurrentCharacter("Polestar_Codex") == true or
        false
end
local function GetCapabilities()
    local r = API.GetRuntime()
    local nearby = r and r.Nav and r.Nav.nearby
    local skills = r and r.Compat and r.Compat.SKILL_LINES
    local info = r and r.Compat and type(r.Compat.GetPlayerInfo) == "function" and r.Compat.GetPlayerInfo() or EMPTY
    local available = r and CodexAvailable(r) or false
    local goTo = r and r.GoTo
    local cache = capabilityCache
    if cache.runtime == r and cache.nearby == nearby and cache.goTo == goTo
        and cache.skills == skills and cache.available == available
        and cache.class == info.class and cache.level == info.level and cache.faction == info.faction
        and cache.generation == Search.Generation() then
        return cache.capabilities
    end
    cache.runtime, cache.nearby, cache.skills, cache.available = r, nearby, skills, available
    cache.goTo = goTo
    cache.class, cache.level, cache.faction, cache.generation = info.class, info.level, info.faction, Search.Generation()
    local capabilities = {}
    cache.capabilities = capabilities
    if available and goTo and type(goTo.Search) == "function" then
        capabilities[#capabilities + 1] = Search.Query("pettrainer")
    end
    if not r or not nearby or type(nearby.Find) ~= "function" then return capabilities end
    local kinds = {}
    for _, kind in ipairs(nearby.KINDS or EMPTY) do
        if not nearby.Fits or nearby.Fits(kind) then kinds[kind.key] = true end
    end
    if kinds.class and (available or r.Engine and type(r.Engine.NearestClassTrainer) == "function") then
        local query = Search.Query("class", info.class)
        if query then capabilities[#capabilities + 1] = query end
    end
    if kinds.anvil then capabilities[#capabilities + 1] = Search.Query("anvil") end
    if not available then return capabilities end
    for service, key in pairs(nearbyKinds) do
        if kinds[key] and service ~= "class" and service ~= "weapon" and service ~= "anvil" then
            if service == "trainer" then
                capabilities[#capabilities + 1] = Search.Query("trainer")
                for profession in pairs(Search.Professions) do
                    if skills and skills[profession] then
                        capabilities[#capabilities + 1] = Search.Query("trainer",
                            profession)
                    end
                end
            else
                capabilities[#capabilities + 1] = Search.Query(service)
            end
        end
    end
    local weapons = kinds.weapon and nearby.Weapons and nearby.Weapons() or EMPTY
    if #weapons > 0 then
        capabilities[#capabilities + 1] = Search.Query("weapon")
        for _, weapon in ipairs(weapons) do
            local query = Search.Query("weapon", weapon.line, weapon.label .. " Trainer")
            if query then capabilities[#capabilities + 1] = query end
        end
    end
    return capabilities
end

-- ============================================================
-- Nearby service search
-- ============================================================

local petSearchRuntime, petSearchFaction
local function FindPetTrainer(r)
    if not CodexAvailable(r) then return end
    local info = P.Call(r.Compat, "GetPlayerInfo")
    local side = info and (info.faction == "Alliance" and "A" or info.faction == "Horde" and "H")
    if petSearchRuntime == r and petSearchFaction ~= side then
        P.Call(r.GoTo, "DropResultsCache")
    end
    petSearchRuntime, petSearchFaction = r, side
    local results = P.Call(r.GoTo, "Search", "pet trainer")
    for _, point in ipairs(results or EMPTY) do
        local npc = point.kind == "npc" and PublicNumber(point.id) and P.Call(r.Codex, "Npc", point.id)
        -- Go To can fall back to a generic NPC name match.
        if type(npc) == "table" and not npc.instance and type(npc.subName) == "string"
            and npc.subName:lower() == "pet trainer"
            and (npc.faction == nil or npc.faction == "AH"
                or side and type(npc.faction) == "string" and npc.faction:find(side, 1, true)) then
            local result = SearchPoint(point, point.name, "pettrainer")
            if result then return result end
        end
    end
end

local function FindNearby(query)
    local r = API.GetRuntime()
    local nearby = r and r.Nav and r.Nav.nearby
    if not r or InCombatLockdown() then return nil end
    if query.service == "pettrainer" then return FindPetTrainer(r) end
    if not nearby or type(nearby.Find) ~= "function" then return nil end
    local key = nearbyKinds[query.service]
    if not key then return nil end
    local supported = false
    for _, kind in ipairs(nearby.KINDS or {}) do
        if kind.key == key and (not nearby.Fits or nearby.Fits(kind)) then
            supported = true; break
        end
    end
    if not supported then return nil end
    if query.service == "class" then
        local info = r.Compat and r.Compat.GetPlayerInfo and r.Compat.GetPlayerInfo()
        if not info or query.classToken ~= info.class then return nil end
    end
    local line = query.weaponLine
    if query.service == "weapon" and line and nearby.Weapons then
        local eligible = false
        for _, weapon in ipairs(nearby.Weapons()) do
            if weapon.line == line then
                eligible = true; break
            end
        end
        if not eligible then return nil end
    end
    if query.profession then
        local skills = r.Compat and r.Compat.SKILL_LINES
        line = skills and skills[query.profession]
        if not line then return nil end
    end
    local point, reason = nearby.Find(key, line)
    if not point then
        if reason == "missing" or reason == "disabled" or reason == "empty" then
            return nil, "Nearby services need Polestar_Codex installed, enabled and ready."
        end
        return nil, "No matching nearby service is available."
    end
    return SearchPoint(point, point.name or query.label, key)
end

Search.Register("polestar", { label = "Polestar", Find = FindNearby, GetCapabilities = GetCapabilities })

function API.FindNearest(key, line, label)
    for service, native in pairs(nearbyKinds) do
        if native == key then
            local subject = service == "weapon" and line or nil
            if service == "trainer" and line then
                local r = API.GetRuntime()
                for profession, id in pairs(r and r.Compat and r.Compat.SKILL_LINES or EMPTY) do
                    if id == line then
                        subject = profession; break
                    end
                end
                if not subject then return false end
            end
            local query = Search.Query(service, subject, label)
            return query and Search.Request(query, "polestar") or false
        end
    end
    return false
end

local function Hook(object, key, callback)
    if type(object) ~= "table" or type(object[key]) ~= "function" then return end
    hooked[object] = hooked[object] or {}
    if hooked[object][key] then return end
    hooked[object][key] = true
    hooksecurefunc(object, key, callback)
end

-- The native method returns whether the selected suggestion could be aimed.
-- Use that result for both entry points so a rejected aim leaves AWP alone.
local function AimNearby(r, aim, index, entry, fromViewer)
    local e, nav = r.Engine, r.Nav
    local guide = P.Call(e, "GetGuide")
    local guideEpoch = epoch
    local step, goal, quest = entry and entry.step, entry and entry.index, entry and entry.quest
    local override = fromViewer and P.Call(nav, "IsOverride") and P.Call(nav, "GetTarget")
    local result = aim(index)
    if result ~= true or not step or not goal or not guide or guideEpoch ~= epoch
        or P.Call(e, "GetGuide") ~= guide or P.Call(nav, "IsHeld") then
        return result, false
    end

    local waypoint = P.Call(e, "GetWaypoint")
    if type(waypoint) ~= "table" or waypoint.escort or waypoint.stepIndex ~= step or waypoint.goalIndex ~= goal then
        return result, false
    end
    local point = waypoint
    if waypoint.via then
        point = waypoint.work
    elseif waypoint.quest ~= quest then
        return result, false
    end
    local map = P.Coordinates(r, point)
    if not PublicNumber(map) or map <= 0 then return result, false end
    if IsBattleground(r, map) or IsBattleground(r, point.map) then return result, false end

    if NS.IsRoutingEnabled() and not InCombatLockdown() and NS.SelectGuideProvider
        and P.Call(r, "PauseHides", "arrow") ~= true then
        -- The click takes precedence over any queued explicit refresh.
        explicit = false
        API.Schedule("nearby_aim")
        NS.SelectGuideProvider("polestar", "PolestarNearbySelected")
    end
    if fromViewer then
        -- AWP selection may have retired an adopted override already.
        if override and P.Call(nav, "IsOverride") and P.Call(nav, "GetTarget") == override then
            P.Call(nav, "ReleaseTarget")
        end
        P.Call(r.UI and r.UI.GuideFrame, "UpdateTargets")
    end
    return result, true
end

local function InstallNearbyAim(r)
    local e = r.Engine
    local aim = e.AimWhileHere
    if type(aim) ~= "function" then return end
    hooked[e] = hooked[e] or {}
    if hooked[e].AimWhileHere then return end
    hooked[e].AimWhileHere = aim
    e.AimWhileHere = function(index)
        local entries = P.Call(e, "GetWhileHereList")
        local entry = entries and entries[index or 1]
        local result = AimNearby(r, aim, index, entry)
        return result
    end
end

local suppressed = {
    ["nav.tomtom"] = true,
    ["nav.followTomTom"] = true,
    ["nav.spfHandoff"] = true
}
local suppressionRuntime
local readNativeOption
local followerRuntime
local followerOwned = false
function API.GetSavedNavigationOption(path)
    if readNativeOption then return readNativeOption(path) end
end

local function RefreshGameMarker(r, released)
    if not r or not r.Nav then return end
    P.Call(r.Nav, "LightMarker")
    local bridge = r.Nav.bridges
    if released and P.Call(r, "Get", "nav.gameMarker") and bridge and bridge.OnTarget then
        pcall(bridge.OnTarget, bridge, P.Call(r.Nav, "GetTarget"))
    end
    local review = NS.Internal.OverlapReview
    if review then review.Invalidate("polestarGameMarker") end
end
local FOLLOWER_OWNER = "AzerothWaypoint"
local observed, observedWork = {}, {}
local function ObserveFollower()
    local r = API.GetRuntime()
    if not r or not followerOwned or r ~= followerRuntime then return end
    local waypoint = P.Call(r.Engine, "GetWaypoint")
    local changed = false
    local work = type(waypoint) == "table" and waypoint.work
    for _, key in ipairs(workFields) do
        local value = Source.Scalar(work and work[key])
        if observedWork[key] ~= value then observedWork[key], changed = value, true end
    end
    for _, key in ipairs(waypointFields) do
        local value = type(waypoint) == "table" and waypoint[key] or nil
        local kind = type(value)
        if kind ~= "number" and kind ~= "string" and kind ~= "boolean" then value = nil end
        if type(issecretvalue) == "function" and issecretvalue(value) then value = nil end
        if observed[key] ~= value then observed[key], changed = value, true end
    end
    if changed then API.Schedule("follower") end
end

function NS.RefreshPolestarNavigationOwnership()
    local r = API.GetRuntime()
    local wanted = NS.IsRoutingEnabled()
    if InCombatLockdown() then return end
    if followerRuntime and (not wanted or followerRuntime ~= r) then
        local previous = followerRuntime
        local api = previous.Nav.API
        local ok = pcall(api.Unfollow, FOLLOWER_OWNER)
        if not ok then return end
        followerRuntime, followerOwned = nil, false
        RefreshGameMarker(previous, true)
    end
    local api = r and r.Nav and r.Nav.API
    if not wanted or followerOwned or type(api) ~= "table" or type(api.Follow) ~= "function"
        or type(api.Unfollow) ~= "function" then
        return
    end
    local ok, followed = pcall(api.Follow, FOLLOWER_OWNER, ObserveFollower, { pin = true, shows = true })
    if ok and followed == true then
        followerRuntime, followerOwned = r, true
        RefreshGameMarker(r)
    end
end

function API.GetFollowerStatus() return followerOwned end

local function Install()
    local r = API.GetRuntime()
    if not r then return false end
    if subscribed ~= r then
        subscribed = r
        -- Use the native navigation refresh. Only a live escort needs a sight read,
        -- and only a change of instruction wakes the guide presentation.
        P.Call(r.Nav, "RegisterModule", {
            Refresh = function()
                if not escortNPC then return end
                local hint = EscortHint(r, escortNPC)
                if hint ~= escortHint then
                    escortHint = hint; API.Schedule("escort_sight")
                end
            end,
        })
        for _, event in ipairs({ "GUIDE_CHANGED", "STEP_CHANGED", "STEP_UPDATED", "WAYPOINT_CHANGED", "TABS_CHANGED",
            "GUIDES_REGISTERED", "PACKS_CHANGED", "GUIDE_COMPLETED", "WHILE_HERE_CHANGED", "QUEST_TIMER",
            "POLESTAR_PAUSED",
            "NAME_LEARNED", "NAMES_LOADED", "QUESTDB_LOADED", "PARTY_PROGRESS", "TIMED_PULL" }) do
            P.Call(r, "On", event, function()
                if event == "GUIDE_CHANGED" then epoch = epoch + 1 end
                if event == "POLESTAR_PAUSED" and P.Call(r, "PauseHides", "arrow") == true then explicit = false end
                -- These helpers can change their text without changing a goal's
                -- coordinates or scalar view fields (names, timers, party work).
                if event == "NAME_LEARNED" or event == "NAMES_LOADED" or event == "QUESTDB_LOADED"
                    or event == "QUEST_TIMER" or event == "PARTY_PROGRESS" or event == "TIMED_PULL" then
                    presentationRevision = presentationRevision + 1
                end
                API.Schedule(event)
            end)
        end
        for _, event in ipairs({ "MATERIALS_CHANGED", "MATERIALS_COUNTS", "MATERIALS_PRICES", "KIND_CRAFT_MADE" }) do
            P.Call(r, "On", event, function()
                if P.Call(r.Engine, "GuideKind") == "profession" then
                    presentationRevision = presentationRevision + 1
                    API.Schedule(event)
                end
            end)
        end
        P.Call(r, "On", "AREA_CHANGED", function()
            if P.Call(r.Engine, "GuideKind") == "profession" then
                presentationRevision = presentationRevision + 1
                API.Schedule("areas")
            end
        end)
        local bagRefresh = NS.Internal.Scheduling.CreateCoalescer(function()
            local step = snapshot.steps and snapshot.steps[1]
            if not API.IsViewerVisible or not API.IsViewerVisible() or not step or not step.materialBagItems
                or P.Call(r.Engine, "GetStepIndex") ~= step.index then
                return
            end
            local warning = P.Call(r.KindCraft, "BagShortage", step.materialBagItems)
            if step.bagSlotsNeeded ~= (warning and warning.need) or step.bagSlotsFree ~= (warning and warning.free) then
                presentationRevision = presentationRevision + 1
                API.Schedule("material_bag_space")
            end
        end)
        P.Call(r, "RegisterEvent", "BAG_UPDATE_DELAYED", function()
            local step = snapshot.steps and snapshot.steps[1]
            if step and step.materialBagItems then bagRefresh:Request() end
        end)
        P.Call(r, "On", "SETTING_CHANGED", function(path)
            -- Layout, sound and trail appearance do not change guide text.
            local cosmetic = type(path) == "string" and (path:match("^sounds?%.") or path:match("^nav%.worldTrail")
                or path:match("^buttons%..+Size$") or path == "ui.scale" or path == "ui.locked"
                or path == "nav.arrowTheme" or path == "nav.arrowStyle" or path == "nav.arrowScheme"
                or path:match("^nav%.arrowGlow") or path:match("^theme%.") or path == "theme")
            if not cosmetic then
                presentationRevision = presentationRevision + 1
                API.Schedule("settings")
            end
            local b = NS.RoutingBackend_Polestar
            if b and (path == "" or path == "nav" or path == "nav.travel" or path == "nav.teleports"
                    or path == "nav.navRouting" or path == "nav.routeStyle" or path == "nav.hearth") then
                b.OnPlanInvalidated("settings")
            end
        end)
    end
    if suppressionRuntime ~= r and type(r.Get) == "function" then
        local original = r.Get
        readNativeOption = original
        if Native then Native.InstallPolestar(r, original) end
        r.Get = function(path)
            if suppressed[path] and NS.IsRoutingEnabled() then return false end
            if path == "nav.gameMarker" and followerRuntime == r then return false end
            if path == "nav.mapPlan" and Native and Native.PolestarYields() then return false end
            return original(path)
        end
        suppressionRuntime = r
    end
    Hook(r.UI and r.UI.Picker, "LoadSelected", API.Activate)
    Hook(r.UI and r.UI.GuideFrame, "AimGoal", API.Activate)
    Hook(r.Engine, "AimAlong", API.Activate)
    InstallNearbyAim(r)
    local function CurrentPoint(point)
        if P.Call(r.Nav, "IsHeld") then return nil end
        return P.Call(r.Nav, "IsOverride") == true and P.Call(r.Nav, "GetTarget") == point
    end
    Hook(r.Nav, "SetTarget", function()
        if not NS.IsRoutingEnabled() or not P.Call(r.Nav, "IsOverride") then return end
        local point = P.Call(r.Nav, "GetTarget")
        if type(point) ~= "table" then return end
        if not Native or type(r.Nav.ReleaseTarget) ~= "function" then
            API.RoutePoint(point, point.label)
            return
        end
        local map, x, y = P.Coordinates(r, point)
        if map and not IsBattleground(r, map) and not IsBattleground(r, point.map) then
            Native.Adopt("polestar", point, CurrentPoint, r.Nav.ReleaseTarget, map, x, y,
                P.Text(point.label) or "Polestar waypoint")
        end
    end)
    Hook(r.UI and r.UI.GuideFrame, "RenderTabs", WireNativeTabs)
    WireNativeTabs()
    NS.RefreshPolestarNavigationOwnership()
    API.Schedule("ready")
    return true
end

-- ============================================================
-- Guide commands and registration
-- ============================================================

function API.Action(action, guideID, stepIndex, goalIndex, expectedEpoch, expectedChoice)
    local r = API.GetRuntime()
    if not r then return false end
    if action == "active" then
        return API.Activate()
    end
    local e, ui = r.Engine, r.UI
    local g = P.Call(e, "GetGuide")
    if (action == "route" or action == "here") and P.Call(r, "PauseHides", "arrow") == true then return false end
    if InCombatLockdown() then
        if action ~= "route" or not g or g.id ~= guideID or expectedEpoch and epoch ~= expectedEpoch then return false end
        local waypoint = P.Call(e, "GetWaypoint")
        if not waypoint or not goalIndex or stepIndex ~= waypoint.stepIndex or goalIndex ~= waypoint.goalIndex then return false end
        API.Activate()
        return true
    end
    if action == "chooser" then
        return ui and type(ui.ShowPicker) == "function" and
            pcall(ui.ShowPicker, { newTab = true }) or false
    end
    if action == "settings" then
        return ui and type(ui.ShowOptions) == "function" and pcall(ui.ShowOptions, "guide") or
            false
    end
    if not g or g.id ~= guideID or expectedEpoch and epoch ~= expectedEpoch then return false end
    if action ~= "route" and action ~= "toggle" and P.Call(e, "GetStepIndex") ~= stepIndex then return false end
    -- Native previews publish step changes through the existing subscriptions.
    if action == "previous" then return pcall(e.Prev) end
    if action == "next" then return pcall(e.Next) end
    local methods = { skip = "Skip", complete = "Skip", recheck = "SetGuide" }
    local ok
    if action == "here" or action == "dismiss_here" then
        for i, entry in ipairs(P.Call(e, "GetWhileHereList") or EMPTY) do
            if entry.appeared == goalIndex then
                if action == "here" then
                    local aim = hooked[e] and hooked[e].AimWhileHere or e.AimWhileHere
                    if type(aim) ~= "function" then return false end
                    local success, _, matched = pcall(AimNearby, r, aim, i, entry, true)
                    return success and matched == true
                end
                ok = P.Call(e, "DismissWhileHere", i) == true
                break
            end
        end
    elseif action == "way" then
        local view = P.Call(e, "GetStepView", stepIndex, true)
        local entry = view and view.goals and view.goals[goalIndex]
        if not entry or entry.t ~= "way" or (entry.wayState or "open") ~= expectedChoice then return false end
        ok = P.Call(e, "ToggleGoal", stepIndex, goalIndex)
    elseif action == "route" or action == "toggle" then
        local view = P.Call(e, "GetStepView", stepIndex, true)
        if not goalIndex or not view or not view.goals[goalIndex] then return false end
        if action == "toggle" and not view.goals[goalIndex].tickable then return false end
        local method = action == "toggle" and "ToggleGoal"
            or stepIndex == P.Call(e, "GetStepIndex") and "AimGoal" or "AimAlong"
        local success, result = pcall(e[method], stepIndex, goalIndex)
        ok = success and result ~= false
    elseif methods[action] then
        ok = pcall(e[methods[action]], action == "recheck" and g.id or nil)
    else
        return false
    end
    if ok then
        if action == "dismiss_here" or action == "way" then API.Schedule(action) else API.Activate() end
    end
    return ok
end

function API.SelectTab(id)
    local r = API.GetRuntime()
    if not r or InCombatLockdown() then return false end
    for i, tab in ipairs(P.Call(r.Engine, "GetTabs") or EMPTY) do
        if tab.guideId == id then
            local ok = pcall(r.Engine.SelectTab, i); if ok then API.Activate() end; return ok
        end
    end
    return false
end

NS.RegisterExternalWaypointSource("polestar", {
    displayName = "Polestar",
    aliases = { "Polestar" },
    stackMatches = { "interface\\addons\\polestar\\", "polestar\\" },
    guideProvider = "polestar",
    transient = true
})
NS.RegisterGuideTargetProvider("polestar", {
    label = "Polestar",
    displayName = "Polestar",
    icon = "Interface\\AddOns\\Polestar\\Media\\UI\\logo",
    isLoaded = NS.IsPolestarLoaded,
    structuredPresentation = true,
    hasGuide = function() return snapshot.id ~= nil end,
    getVisibilityState = function() return API.GetRuntime() and "visible" or "absent" end,
    getActivationToken = function() return (snapshot.id or "") .. ":" .. (snapshot.rawCurrent or 0) end,
    getFlightInstruction = function(owned)
        local r = API.GetRuntime()
        if not r or P.Call(r, "PauseHides", "arrow") == true
            or snapshot.state ~= "ready" or not target or owned.guideStepIdentity ~= target.guideStepIdentity
            or P.Call(r.Engine, "EscortRunning") or P.Call(r.Nav, "IsOverride") then
            return
        end
        local wp = P.Call(r.Engine, "GetWaypoint")
        if not wp or wp.stepIndex ~= target.polestarOwner or wp.goalIndex ~= target.polestarGoal then return end
        local guide = P.Call(r.Engine, "GetGuide")
        local step = guide and guide.id == snapshot.id and guide.steps and guide.steps[wp.stepIndex]
        local goal = step and step.goals and step.goals[wp.goalIndex]
        if not goal then return end
        if goal.t == "fly" and (goal.node or goal.location) then
            return goal, tonumber(goal.node), goal.location
        end
        local navTarget = P.Call(r.Nav, "GetTarget")
        if not navTarget or navTarget.stepIndex ~= wp.stepIndex or navTarget.goalIndex ~= wp.goalIndex
            or navTarget.map ~= wp.map or navTarget.x ~= wp.x or navTarget.y ~= wp.y then
            return
        end
        local legs, index = P.Call(r.Nav, "GetRoute")
        local last = legs and legs[#legs] and legs[#legs].to
        local c, wx, wy = P.Call(r.Nav, "GetTargetWorld")
        if not last or not c or last.c ~= c or last.wx ~= wx or last.wy ~= wy then return end
        for i = index or 1, #legs do
            local leg = legs[i]
            if leg.kind == "fly" and leg.to then return goal, tonumber(leg.to.id), leg.to.name end
            if leg.kind ~= "walk" or leg.crossing or leg.passes then return end
        end
    end,
    extractTarget = function()
        if P.Call(API.GetRuntime(), "PauseHides", "arrow") == true then return nil, true end
        return target, target == nil
    end,
    installHooks = function(schedule)
        routeSchedule = schedule; return Install()
    end,
    getDebugLines = function()
        return { "polestar state=" ..
        snapshot.state .. " guide=" .. tostring(snapshot.id) .. " step=" .. snapshot.current,
            "owner=" .. tostring(target and target.polestarOwner) .. " goal=" .. tostring(target and target.polestarGoal)
            .. " action=" .. tostring(target and target.polestarAction) .. " title=" .. tostring(target and target.title)
            ..
            " context=" ..
            tostring(target and target.subtext) .. " suppression=" .. tostring(target and target.polestarSuppression),
            "destination=" ..
            tostring(snapshot.destinationReason) .. " titleSource=" .. tostring(target and target.polestarTitleSource)
            .. " contextSource=" .. tostring(target and target.polestarContextSource),
            "follower=" .. tostring(followerOwned) .. " routing=" .. tostring(NS.IsRoutingEnabled()) }
    end,
})
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ITEM_DATA_LOAD_RESULT",
    "QUEST_DATA_LOAD_RESULT", "SPELL_DATA_LOAD_RESULT", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED" }) do
    pcall(watcher.RegisterEvent, watcher,
        event)
end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and (type(addon) ~= "string" or not addon:match("^Polestar")) then return end
    if event == "SKILL_LINES_CHANGED" then
        local runtime = API.GetRuntime()
        if P.Call(runtime and runtime.Engine, "GuideKind") ~= "profession" then return end
    end
    if not subscribed then
        Install()
    else
        presentationRevision = presentationRevision + 1
        API.Schedule(event)
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then
        NS.RefreshPolestarNavigationOwnership()
    end
end)
