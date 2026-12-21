-- ============================================================
-- APR guide provider
-- ============================================================
--
-- Observes APR step changes and publishes the selected guide target and its
-- available actions.

local NS = _G.AzerothWaypointNS

local PROVIDER = "apr"
local APRPresentation = NS.Internal.APRPresentation
local Navigation = NS.Internal.APRNavigation
local R = NS.Internal.GuideSourceRuntime
local guideAdapter

local function GetAPR()
    return rawget(_G, "APR")
end

local function IsLoaded()
    return type(NS.IsAPRLoaded) == "function" and NS.IsAPRLoaded() or type(GetAPR()) == "table"
end

local function GetCurrentStepIndex(APR)
    local route = APR and APR.ActiveRoute
    local data = rawget(_G, "APRData")
    local playerID = APR and APR.PlayerID
    local playerData = type(data) == "table" and playerID and data[playerID] or nil
    return type(playerData) == "table" and route and tonumber(playerData[route]) or nil
end

local function GetCurrentStep(APR)
    local index = GetCurrentStepIndex(APR)
    if not index or type(APR.GetStep) ~= "function" then
        return nil, nil
    end
    local ok, step = pcall(APR.GetStep, APR, index)
    if ok and type(step) == "table" then
        return step, index
    end
    return nil, index
end

local function IsCurrentStepFrameShown(APR)
    local frame = rawget(_G, "CurrentStepScreenPanel")
    if frame and type(frame.IsShown) == "function" then
        return frame:IsShown()
    end
    local currentStep = APR and APR.currentStep
    if type(currentStep) == "table" and type(currentStep.IsShown) == "function" then
        return currentStep:IsShown()
    end
    return true
end

local function GetVisibilityState()
    local APR = GetAPR()
    if not IsLoaded() or type(APR) ~= "table" then
        return "absent"
    end
    local profile = APR.settings and APR.settings.profile
    if type(profile) == "table" and profile.enableAddon == false then
        return "absent"
    end
    if not APR.ActiveRoute or not GetCurrentStep(APR) then
        return "absent"
    end
    if NS.GetGuideTrackerViewerProviderSettings("apr").enabled then return "visible" end
    if type(profile) == "table" and profile.currentStepShow == false then
        return "hidden"
    end
    return IsCurrentStepFrameShown(APR) and "visible" or "hidden"
end

local function GetRouteFallbackMapID(APR)
    if type(APR.GetCurrentRouteMapIDsAndName) == "function" then
        local ok, _, mapID = pcall(APR.GetCurrentRouteMapIDsAndName, APR)
        if ok and type(mapID) == "number" and mapID > 0 then
            return mapID
        end
    end
    if APR.ActiveRoute and type(APR.GetRouteMapID) == "function" then
        local ok, mapID = pcall(APR.GetRouteMapID, APR, APR.ActiveRoute)
        if ok and type(mapID) == "number" and mapID > 0 then
            return mapID
        end
    end
    return type(C_Map) == "table" and type(C_Map.GetBestMapForUnit) == "function" and C_Map.GetBestMapForUnit("player") or
        nil
end

-- ============================================================
-- Native target and snapshot
-- ============================================================

local P = NS.Internal.GuidePresentation
local serviceRecords, trainersByNPC
local function ResolveTrainingIcon(apr, step, record)
    local rule = type(step.LearnSkill) == "table" and step.LearnSkill or nil
    if not rule and not step.LearnProfession then return end
    if not record and rule and rule.npcID then
        local data = Navigation and Navigation.GetData(apr)
        local records = R.Call(data, "GetServiceLocations")
        if type(records) == "table" then
            if records ~= serviceRecords then
                serviceRecords, trainersByNPC = records, {}
                for _, row in ipairs(records) do
                    if row.npcID and (row.service == "class" or row.service == "trainer"
                            or row.service == "pet" or row.service == "riding") then
                        local previous = trainersByNPC[row.npcID]
                        if previous == nil then
                            trainersByNPC[row.npcID] = row
                        elseif previous and (previous.service ~= row.service or previous.class ~= row.class or previous.skill ~= row.skill) then
                            trainersByNPC[row.npcID] = false
                        end
                    end
                end
            end
            record = trainersByNPC[rule.npcID]
        end
    end
    if record then
        if (record.service == "class" or record.service == "pet") and record.class then
            return P.ClassTrainerIcon(record.class)
        end
        if record.service == "riding" then return "npc_trainer_riding" end
        if record.service == "trainer" then return P.ProfessionIcon(P.Profession(record.skill)) end
        return
    end
    local spell = step.LearnProfession or
        rule and (rule.spellID or rule.spellIDs and #rule.spellIDs == 1 and rule.spellIDs[1])
    return P.TrainingSpellIcon(spell) or step.LearnProfession and P.ProfessionIcon(P.Profession(nil, spell))
end

local function Height(z)
    z = R.Scalar(z)
    if type(z) == "number" and math.abs(z) < math.huge then return z end
end

local function LessonKnown(apr, step)
    local rule = type(step.LearnSkill) == "table" and step.LearnSkill
    local spell = step.LearnProfession or rule and rule.spellID
    if spell then return R.Call(apr, "IsSpellKnown", spell) == true end
    if rule and rule.spellIDs and #rule.spellIDs > 0 then
        for _, id in ipairs(rule.spellIDs) do
            if not R.Call(apr, "IsSpellKnown", id) then return false end
        end
        return true
    end
end

-- APR fills a missing runtime Coord once. Subsequent POI refreshes can
-- move that site. Authored positions still belong to the route.
local function EventSite(a, route, step)
    local id = route and route.schedule and route.schedule.areaPoiID
    local runtime = a.runtimeRouteStep
    local original = runtime and runtime.step == step and runtime.source
    if not id or not original or original.Coord or original.Coords or type(step.DoScenario) ~= "table"
        or not route.mapID or step.DoScenario.mapID ~= route.mapID then
        return
    end
    local points = a.EventRoutes and a.EventRoutes.pois
    local point = points and points[id]
    if point and type(point.x) == "number" and point.x >= 0 and point.x <= 100
        and type(point.y) == "number" and point.y >= 0 and point.y <= 100 then
        return point
    end
end

local function ExtractNativeTarget(APR, step, stepIndex, presentation, route)
    if step.NoArrow and (APR.IsInRouteZone or step.Dungeon) then return nil, true end

    local mapID, x, y, height, source
    local destination = Navigation and Navigation.GetGuideDestination(APR)
    local owner = Navigation and Navigation.PeekTraining(APR, step, destination)
    local site = not step.NoArrow and EventSite(APR, route, step)
    if site then
        mapID, x, y, source = route.mapID, site.x / 100, site.y / 100, "event"
        destination = nil
    elseif APR.Services and APR.Services.PeekTraining and
        (step.LearnSkill or step.LearnProfession and not step.Coord and not step.Coords) then
        if not owner or LessonKnown(APR, step) then return nil, true end
        destination, source = owner.target, "trainer"
    elseif route and route.schedule and route.schedule.areaPoiID and step.DoScenario and step.Coord then
        -- The event site can move before the previous navigation result is retired.
        destination, source = nil, "event"
    end
    if destination and not step.NoArrow and not (destination.instanceEntrance and (step.Coord or step.Coords)) then
        local data = Navigation.GetData(APR)
        if data then mapID, x, y = Navigation.Project(data, destination) end
        if mapID then height, source = Height(destination.z), source or "navigation" end
    end
    if not mapID then
        local fallbackMapID = GetRouteFallbackMapID(APR)
        local zoneHint = type(APR.GetPlayerParentMapID) == "function" and APR:GetPlayerParentMapID() or fallbackMapID
        if type(APR.GetStepCoord) ~= "function" or type(APR.GetPlayerMapPos) ~= "function" then return nil, true end
        local coord, coordMapID = APR:GetStepCoord(step, fallbackMapID, zoneHint)
        mapID = type(coordMapID) == "number" and coordMapID > 0 and coordMapID or fallbackMapID
        if type(coord) ~= "table" or type(coord.x) ~= "number" or type(coord.y) ~= "number" or type(mapID) ~= "number" then
            return nil, true
        end
        x, y = APR:GetPlayerMapPos(mapID, coord.y, coord.x)
        height, source = Height(coord.z), source or "step"
    end
    if type(x) ~= "number" or type(y) ~= "number" or x < 0 or y < 0 or x > 1 or y > 1 then
        return nil, true
    end

    local title, questID = presentation.title, presentation.primaryQuestID
    local kind = (questID or presentation.handoffAction) and "quest" or nil
    local target = {
        mapID = mapID,
        x = x,
        y = y,
        title = title,
        rawTitle = presentation.rawTitle or title,
        subtext = presentation.subtext,
        source = stepIndex and ("apr.step#" .. tostring(stepIndex)) or "apr.step",
        kind = "guide_goal",
        guideProvider = PROVIDER,
        guideStepIdentity = APR.ActiveRoute .. "\031" .. stepIndex,
        semanticKind = kind,
        semanticQuestID = questID,
        navigationHeight = height,
        iconHintKind = kind,
        iconHintQuestID = questID,
        destinationServiceIcon = not kind and ResolveTrainingIcon(APR, step, owner and owner.record) or nil,
        aprDestinationSource = source,
        aprTrainerID = owner and owner.record and owner.record.npcID,
        authoredFlight = presentation.stepKey == "UseFlightPath" and not step.GetFP or nil,
        aprStepKey = presentation.stepKey,
        aprQuestIDs = presentation.questIDs,
        aprTitleSource = presentation.titleSource,
        aprSubtextSource = presentation.subtextSource,
    }
    NS.Internal.GuidePresentation.SetDestinationContext(target, nil, nil, presentation.handoffAction,
        questID, title)
    return target, false
end

local actionNames = {
    PickUp = "accept",
    Done = "turnin",
    Qpart = "complete",
    QpartPart = "complete",
    Scenario = "complete",
    Waypoint = "goto",
    UseFlightPath = "fly",
    GetFP = "fpath",
    UseItem = "use",
    UseSpell = "cast",
    TakePortal = "goto",
    Note = "info",
    Grind = "kill",
    LootItems = "collect"
}
local observation = R.CreateObservation()
local hiddenProfessionStep, professionRevision = nil, 0
local observedNativeStep
local AddQuestFactID = R.AddQuestFactID
local ObserveQuestFacts = R.CreateQuestFactObserver(function(push, id)
    local apr = GetAPR()
    local entry = apr.ActiveQuests and apr.ActiveQuests[id]
    push(entry ~= nil)
    push(type(entry) == "table" and entry.status)
    if apr.Contains then push(apr:Contains(apr.BonusObj, id)) end
end)

local eventReset = 0
local function EventRun(a, route)
    local events, key = a.EventRoutes, a.ActiveRoute
    if not route or not route.schedule or not events or not events.IsActive then return end
    if not R.Call(events, "IsActive", key) then return "inactive" end
    local saved = events.saved and events.saved[key]
    local reset = route.schedule.reset
    local deadline = (reset == "daily" or reset == "weekly") and saved and saved.deadline
    return "active:" .. tostring(saved and saved.start or "") .. ":" .. tostring(deadline or "") .. ":" .. eventReset
end

local function ObservePoint(point)
    observation:Push(point and (point.uiMapID or point.mapID))
    observation:Push(point and point.instanceID)
    observation:Push(point and point.x)
    observation:Push(point and point.y)
    observation:Push(point and point.z)
end

local function Changed(checkQuests)
    local a = GetAPR()
    local profile = a and a.settings and a.settings.profile
    observation:Begin()
    observation:Push(a and a.ActiveRoute)
    observation:Push(a and GetCurrentStepIndex(a))
    observation:Push(profile and profile.enableAddon)
    observation:Push(a and a.startupQuestStatePending)
    observation:Push(profile and profile.currentStepShow)
    observation:Push(professionRevision)
    observation:Push(a and a.routeValidationPending)
    observation:Push(a and a.routeValidationFailed)
    observation:Push(R.Call(a, "IsTemporaryRouteActive"))
    local runtime = a and a.runtimeRouteStep and a.runtimeRouteStep.step
    observation:Push(runtime and runtime.NoArrow)
    local route = a and a.RouteQuestStepList and a.RouteQuestStepList[a.ActiveRoute]
    if route and route.schedule then
        observation:Push(EventRun(a, route))
        observation:Push(route.label)
        observation:Push(route.mapID)
        observation:Push(runtime and runtime.Zone)
        ObservePoint(runtime and runtime.Coord)
        ObservePoint(runtime and EventSite(a, route, runtime))
    end
    if runtime and (runtime.SelfFoundNote ~= nil or runtime.SkillGoal or runtime.LootItems) then
        observation:Push(R.Call(a, "IsSelfFoundCharacter"))
    end
    if Navigation then
        local point = Navigation.GetGuideDestination(a)
        ObservePoint(point)
        observation:Push(a and a.navigationGeometryRevision)
        local training = a and a.Services and
            (a.Services.training or runtime and (runtime.LearnSkill or runtime.LearnProfession))
            and Navigation.PeekTraining(a, runtime or GetCurrentStep(a), point)
        local service = training and training.record
        if training then ObservePoint(training.target) end
        observation:Push(training and training.signature)
        observation:Push(service and service.expansion)
        observation:Push(service and service.npcID)
        observation:Push(service and service.name)
        observation:Push(service and service.service)
        observation:Push(service and service.class)
        observation:Push(service and service.skill)
    end
    for _, name in ipairs({ "questsList", "questsExtraTextList", "fillersList" }) do
        for key, row in pairs(a and a.currentStep and a.currentStep[name] or {}) do
            observation:Push(key)
            observation:Push(row.font and row.font:GetText())
            observation:Push(row.questID)
            observation:Push(row.isScenario)
            for _, sub in ipairs(row.subTexts or {}) do
                observation:Push(sub.text)
                observation:Push(sub.questID)
            end
        end
    end
    if type(C_Map) == "table" and C_Map.GetBestMapForUnit then observation:Push(C_Map.GetBestMapForUnit("player")) end
    local changed = observation:Finish()
    return changed or (checkQuests and a ~= nil and not a.startupQuestStatePending
        and (not profile or profile.enableAddon ~= false) and GetCurrentStep(a) ~= observedNativeStep)
end

local function HasQuest(list, questID)
    if type(list) ~= "table" or not questID then return false end
    for key, value in pairs(list) do
        if type(value) == "number" and value == questID or type(value) == "table" and tonumber(key) == questID then return true end
    end
    return false
end
local function LearnSkillSpell(rule)
    if type(rule) == "table" then
        return rule.spellID or rule.spellIDs and #rule.spellIDs == 1 and rule.spellIDs[1] or nil
    end
end

local function RowFacts(a, step, entry, presentation)
    local native = a.currentStep and a.currentStep.questsList and a.currentStep.questsList[entry.key]
    local key = native and native.questID
    if key == "SKILL_GOAL" or key == "LEARN_PROFESSION" or key == "LearnSkill" then
        local id = key == "LEARN_PROFESSION" and step.LearnProfession or
            key == "LearnSkill" and LearnSkillSpell(step.LearnSkill)
        return "learn", "incomplete", nil, id and "spell" or nil, tonumber(id)
    end
    if type(key) == "string" and key:find("BUY_ITEM_", 1, true) == 1 then
        local item = APRPresentation.ResolveMerchantItem(step, key, entry.key)
        return "buy", "incomplete", item and item.questID, item and "item", item and item.itemID
    end
    local questID = APRPresentation.ResolveRowQuestID(step, presentation.stepKey, native and native.questID, entry.key)
    local action = HasQuest(step.PickUp, questID) and "accept" or HasQuest(step.Done, questID) and "turnin"
        or native and native.isQuestObjective and "complete" or actionNames[presentation.stepKey] or "goal"
    local status = "incomplete"
    if questID and C_QuestLog then
        if action == "accept" and C_QuestLog.IsOnQuest and R.Scalar(C_QuestLog.IsOnQuest(questID)) == true then
            status = "complete"
        elseif action == "complete" and native and tonumber(native.objectiveIndex) and C_QuestLog.GetQuestObjectives then
            local objectives = C_QuestLog.GetQuestObjectives(questID)
            local objective = objectives and objectives[tonumber(native.objectiveIndex)]
            if objective and R.Scalar(objective.finished) == true then status = "complete" end
        end
    end
    return action, status, questID
end
local function NativeText(value)
    local text = R.PlainText(value)
    return text and text:gsub("^%-%s+", "") or nil
end

-- Extra lines describe the entire APR step. Associate a contact with its
-- quest only when the marker names that quest and the instruction agrees.
local function QuestContact(step, presentation)
    local action, id = presentation.handoffAction, presentation.primaryQuestID
    if not action or not id or not presentation.questIDs or #presentation.questIDs ~= 1
        or type(step.RaidIcon) ~= "table" then
        return
    end
    local data = rawget(_G, "APRData")
    local names = data and data.NPCList
    if type(names) ~= "table" or type(presentation.subtext) ~= "string" then return end
    for _, marker in ipairs(step.RaidIcon) do
        if type(marker) == "table" and marker.questID == id and not marker.objectiveIndex then
            local name = R.PlainText(R.Scalar(names[marker.npcID]))
            if P.IsQuestContactLine(presentation.subtext, action, name) then
                return P.QuestContactHeading("Talk to " .. name, marker.npcID, step)
            end
        end
    end
end

-- ============================================================
-- Missing quest recovery
-- ============================================================

local function CanRecover(a, step, questID)
    return a.StartQuestRecovery and a.CaptureStepContext and a.IsStepContextCurrent
        and not a.routeValidationPending and not a.routeValidationFailed
        and not R.Call(a, "IsTemporaryRouteActive")
        and not R.Call(a, "Contains", a.BonusObj, questID)
        and R.Call(a, "GetMissingQuestRecoveryTarget", step, questID) ~= nil
end

local function AddRecoveryRows(a, step, snapshot, main)
    if not a.GetMissingQuestRecoveryTarget then return end
    local ids, seen = {}, {}
    local function add(id)
        id = tonumber(id)
        if not id or seen[id] then return end
        seen[id] = true
        AddQuestFactID(snapshot.questFactIDs, id)
        if CanRecover(a, step, id) then ids[#ids + 1] = id end
    end
    for id in pairs(step.Qpart or step.QpartPart or {}) do add(id) end
    for _, id in ipairs(step.QpartDB or step.DoneDB or step.Done or {}) do add(id) end
    if #ids == 0 then return end
    table.sort(ids)
    snapshot.controlsSig = table.concat(ids, ",")
    local assigned = {}
    for _, row in ipairs(main.rows) do
        if row.kind == "goal" then
            for _, id in ipairs(ids) do
                if row.questID == id and not assigned[id] then
                    row.recoveryQuestID, assigned[id] = id, true
                    break
                end
            end
        end
    end
    for _, id in ipairs(ids) do
        if not assigned[id] then
            local title = NS.ResolveQuestTitle and NS.ResolveQuestTitle(id)
            main.rows[#main.rows + 1] = {
                text = "Missing quest · " .. (title or tostring(id)),
                kind = "goal",
                action = "info",
                questID = id,
                recoveryQuestID = id,
                hideActions = true,
            }
        end
    end
end

-- ============================================================
-- Profession rows and snapshot
-- ============================================================

-- APR stops building its window rows while hidden. Its route instructions
-- still own the quantities, trainer rules and rank text for the active step.
local function AppendProfessionRows(a, step, rows)
    local locale = LibStub and LibStub("AceLocale-3.0", true)
    local labels = locale and locale.GetLocale and locale:GetLocale("APR", true)
    local function append(text, action, key, kind, id, quest, complete)
        if not text then return end
        rows[#rows + 1] = {
            text = text,
            kind = "goal",
            fullHeight = true,
            status = complete and "complete" or "incomplete",
            action = action,
            objectiveKey = key,
            tooltipKind = kind,
            tooltipID = id,
            questID = quest
        }
    end
    if step.SkillGoal then
        local text, complete = R.Call(a, "GetSkillGoalStepText", step.SkillGoal)
        append(text, "learn", "SKILL_GOAL-SkillGoal", nil, nil, nil, complete)
    end
    local rule = step.LearnSkill
    if rule then
        local id = LearnSkillSpell(rule)
        append(R.Call(a, "GetRouteActionText", "LearnSkill", rule, true, nil, step),
            "learn", "LearnSkill-LearnSkill", "spell", id)
    end
    if step.LearnProfession then
        local name = R.Call(a, "GetSpellName", step.LearnProfession) or UNKNOWN or "?"
        local text = (labels and labels.LEARN_PROFESSION_DETAILS or "Learn %s"):format(name)
        append(R.Call(a, "GetTrainingStepText", text, step) or text, "learn",
            "LEARN_PROFESSION-" .. name, "spell", step.LearnProfession, nil,
            R.Call(a, "IsSpellKnown", step.LearnProfession))
    end
    for _, item in ipairs(step.BuyMerchant or {}) do
        local quantity = R.Call(a, "GetMerchantPurchaseQuantity", item) or item.quantity or 1
        local completedQuest = item.questID and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted
            and C_QuestLog.IsQuestFlaggedCompleted(item.questID)
        if quantity > 0 and not completedQuest then
            local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(item.itemID) or UNKNOWN or "?"
            append((labels and labels.BUY_ITEM or "Buy %d %s"):format(quantity, name), "buy",
                "BUY_ITEM_" .. name .. "-" .. name, "item", item.itemID, item.questID)
        end
    end
end

local function ReadSnapshot()
    hiddenProfessionStep = nil
    observedNativeStep = nil
    local a = GetAPR()
    if not IsLoaded() or type(a) ~= "table" then return { state = "absent" } end
    local id, index = a.ActiveRoute, GetCurrentStepIndex(a)
    if not id or not index then return { state = "empty" } end
    local profile = a.settings and a.settings.profile
    local state = profile and profile.enableAddon == false and "paused"
        or a.startupQuestStatePending and "loading" or "ready"
    local data = R.Call(a, "GetRouteData", id)
    local s = {
        state = state,
        runKey = EventRun(a, data),
        id = id,
        current = index,
        rawCurrent = index,
        title = P.NormalizeText(data and data.label) or id,
        steps = {}
    }
    if state ~= "ready" then return s end
    if s.runKey == "inactive" then
        s.state = "empty"; return s
    end
    local step = GetCurrentStep(a)
    observedNativeStep = step
    if not step then
        s.state = "loading"; return s
    end
    local presentation = APRPresentation.ResolveStep(a, step, data)
    local questFacts = {}
    s.questFactIDs = questFacts
    AddQuestFactID(questFacts, presentation.primaryQuestID)
    for _, id in ipairs(presentation.questIDs or {}) do AddQuestFactID(questFacts, id) end
    s.handoffAction = presentation.handoffAction
    s.handoffQuestIDs = s.handoffAction and presentation.questIDs or nil
    local details = (not profile or profile.currentStepShow ~= false) and
        R.Call(a.currentStep, "GetCurrentStepDetails", true) or nil
    local progress = details and details.progress or {}
    s.displayCurrent, s.total = progress.step or index, progress.total or 0
    local main = { title = s.title, ownerStepIndex = index, rows = {} }
    local contact = QuestContact(step, presentation)
    local attachedContact
    for _, entry in ipairs(details and details.questSteps or {}) do
        local action, status, questID, kind, id = RowFacts(a, step, entry, presentation)
        AddQuestFactID(questFacts, questID)
        local rows = R.Rows(NativeText(entry.text), nil, action, status)
        local native = a.currentStep.questsList and a.currentStep.questsList[entry.key]
        local nativeQuest = native and R.Scalar(native.questID)
        if contact and not attachedContact and #rows > 0 and questID == presentation.primaryQuestID
            and action == presentation.handoffAction then
            main.rows[#main.rows + 1] = contact
            attachedContact = true
        end
        for _, row in ipairs(rows) do
            row.tooltipKind, row.tooltipID = kind, id
            if native and (tonumber(nativeQuest) or R.Scalar(native.isScenario) == true) then
                row.hoverStepKey, row.hoverRoute, row.nativeQuest = index, s.id, nativeQuest
                row.isScenario = R.Scalar(native.isScenario) == true
            end
            row.objectiveKey, row.questID = entry.key, questID; main.rows[#main.rows + 1] = row
        end
        for _, sub in ipairs(entry.subSteps or {}) do
            AddQuestFactID(questFacts, sub.questID)
            for _, row in ipairs(R.Rows(NativeText(sub.text), nil, "complete")) do
                row.questID, row.objectiveKey = sub.questID, entry.key
                local subQuest = R.Scalar(sub.questID)
                if tonumber(subQuest) then
                    row.hoverStepKey, row.hoverRoute, row.subQuest = index, s.id, subQuest
                end
                main.rows[#main.rows + 1] = row
            end
        end
    end
    if #main.rows == 0 then
        local key = presentation.stepKey
        local profession = step.SkillGoal or step.LearnSkill or step.LearnProfession or step.BuyMerchant
        local professionPrimary = key == "SkillGoal" or key == "LearnSkill" or key == "LearnProfession" or
            key == "BuyMerchant"
        if not professionPrimary then
            local note = presentation.subtext
            if contact then note = nil end
            main.rows = R.Rows(presentation.title, note, actionNames[key] or "goal",
                presentation.achievementDone and "complete" or nil, nil, "instruction")
            if contact then table.insert(main.rows, 1, contact) end
        end
        for _, row in ipairs(main.rows) do
            if row.kind == "goal" then row.questID, row.questIDs = presentation.primaryQuestID, presentation.questIDs end
        end
        if profession then
            hiddenProfessionStep = step
            AppendProfessionRows(a, step, main.rows)
            if professionPrimary and presentation.subtext then
                for _, row in ipairs(R.Rows(nil, presentation.subtext)) do main.rows[#main.rows + 1] = row end
            end
        end
        if #main.rows == 0 then
            main.rows = R.Rows(presentation.title, presentation.subtext, "goal", nil, nil,
                "instruction")
        end
        if presentation.noteText then
            local auctionHouseWarning = rawget(_G, "ERR_PLAYER_IS_SELF_FOUND_CANNOT_USE_AUCTION_HOUSE")
            if (step.LootItems or step.SkillGoal) and step.SelfFoundNote == nil and data
                and a.CATEGORIES and data.category == a.CATEGORIES.Professions
                and a.EXPANSIONS and data.expansion == a.EXPANSIONS.Forever
                and auctionHouseWarning and R.Call(a, "IsSelfFoundCharacter") then
                main.rows[#main.rows + 1] = {
                    text = auctionHouseWarning,
                    kind = "tip",
                    purpose = "warning",
                    fullHeight = true
                }
            end
            for _, row in ipairs(R.NoteTips(presentation.noteText, presentation.title)) do
                main.rows[#main.rows + 1] = row
            end
        end
    else
        local primary = main.rows[#main.rows]
        local notes = {}
        for _, extra in ipairs(details and details.extraLines or {}) do
            if type(extra.text) == "string" and not (attachedContact and
                    P.SameText(NativeText(extra.text), presentation.subtext)) then
                -- APR also publishes mandatory waypoint and item commands in extraLines.
                local purpose = type(extra.key) == "string" and extra.key:match("^NOTE_%d+$") and "tip" or "instruction"
                for _, tip in ipairs(R.NoteTips(extra.text, primary.text, nil, purpose)) do notes[#notes + 1] = tip end
            end
        end
        if #notes > 0 then
            table.remove(main.rows)
            primary.tips = notes
            for _, tip in ipairs(notes) do tip.objectiveKey, tip.questID = primary.objectiveKey, primary.questID end
            for _, row in ipairs(P.GroupTipRows({ primary })) do
                main.rows[#main.rows + 1] = row
            end
        end
    end
    AddRecoveryRows(a, step, s, main)
    for _, item in ipairs(step.BuyMerchant or {}) do AddQuestFactID(questFacts, item.questID) end
    s.steps[1] = main
    for _, entry in ipairs(details and details.fillerSteps or {}) do
        AddQuestFactID(questFacts, entry.questID)
        s.steps[#s.steps + 1] = {
            title = "Along the way",
            ownerStepIndex = index,
            sticky = true,
            rows = R.Rows(NativeText(entry.text), nil, "complete")
        }
    end
    s.target = ExtractNativeTarget(a, step, index, presentation, data)
    if s.target then
        s.decorationSig = s.target.aprDestinationSource .. ":" .. tostring(s.target.aprTrainerID or "")
    end
    return s
end

local API = R.Create({
    key = PROVIDER, read = ReadSnapshot, changed = Changed, questHandoffs = true, observeQuestFacts = ObserveQuestFacts
})
NS.Internal.APRProvider = API
API.GetRuntime = GetAPR

-- APR's formatter owns the localized quest, storyline and scenario fields.
-- Resolve the native row at hover time so objective counts and text are live.
local function NativeTooltipRow(row)
    local a = GetAPR()
    if not a or a.ActiveRoute ~= row.hoverRoute or GetCurrentStepIndex(a) ~= row.hoverStepKey then return end
    local entries = a.currentStep and a.currentStep.questsList
    local native = entries and entries[row.objectiveKey]
    if native and type(a.AddQuestTooltipDetails) == "function" then
        if row.subQuest then
            for _, sub in ipairs(native.subTexts or {}) do
                if R.Scalar(sub.questID) == row.subQuest then return a, sub end
            end
        elseif R.Scalar(native.questID) == row.nativeQuest and
            (not native.GetScript or native:GetScript("OnEnter")) then
            return a, native
        end
    end
end

local function AppendQuestDetails(tooltip, row)
    local a, native = NativeTooltipRow(row)
    if a and native then
        a:AddQuestTooltipDetails(tooltip, R.Scalar(native.questID), {
            addHeader = false,
            isScenario = R.Scalar(native.isScenario),
            objectiveIndex = R.Scalar(native.objectiveIndex),
            objectiveText = R.PlainText(R.Scalar(native.objectiveText)),
        })
    end
end

function API.GetRowHoverTips(row)
    if NativeTooltipRow(row) then return nil, AppendQuestDetails end
end

function API.GetRowMenuAction(snapshot, row)
    local a = GetAPR()
    if not (a and row.recoveryQuestID and snapshot == API.GetSnapshot()
            and snapshot.id == a.ActiveRoute and snapshot.current == GetCurrentStepIndex(a)) then
        return
    end
    local context = R.Call(a, "CaptureStepContext")
    if context then
        return {
            provider = PROVIDER,
            label = "Recover Missing Quest",
            context = context,
            questID = row.recoveryQuestID,
            runKey = snapshot.runKey,
        }
    end
end

function API.GetRowActionState(action)
    local a = GetAPR()
    if InCombatLockdown() then return false, "Quest recovery is unavailable during combat." end
    if not (a and API.GetSnapshot().state == "ready" and action.runKey == API.GetSnapshot().runKey
            and (not action.runKey or action.runKey == EventRun(a, R.Call(a, "GetRouteData", a.ActiveRoute)))
            and R.Call(a, "IsStepContextCurrent", action.context)
            and CanRecover(a, GetCurrentStep(a), action.questID)) then
        return false, "This quest no longer needs recovery on the current APR step."
    end
    return true
end

function API.RunRowAction(action)
    local ok, reason = API.GetRowActionState(action)
    if not ok then return false, reason end
    local accepted, detail = R.Call(GetAPR(), "StartQuestRecovery", action.questID, action.context)
    if not accepted then
        return false, detail == "missing_pickup" and "APR could not find a pickup step for this quest."
            or "APR could not start quest recovery."
    end
    API.Schedule("APRQuestRecovery")
    return true
end

-- ============================================================
-- Guide target and actions
-- ============================================================

local function ExtractTarget()
    local s = API.GetSnapshot()
    return s.target, s.state ~= "ready" or s.target == nil
end

function API.RunAction(action, expectedGuide, expectedStep, _, expectedEpoch)
    local a, s = GetAPR(), API.GetSnapshot()
    if not a or not IsLoaded() then return false, "provider_unavailable" end
    if InCombatLockdown() then return false, "combat" end
    if action == "chooser" then
        if not a.RouteBrowser or type(a.RouteBrowser.Show) ~= "function" then return false, "chooser_unavailable" end
        local ok, result = pcall(a.RouteBrowser.Show, a.RouteBrowser)
        return ok and result ~= false, not ok and "chooser_failed" or nil
    end
    if action == "settings" then
        if not a.settings or type(a.settings.OpenSettings) ~= "function" then return false, "settings_unavailable" end
        a.settings:OpenSettings(a.title); return true
    end
    if action == "menu" then
        if not a.currentStep or type(a.currentStep.ShowHeaderMenu) ~= "function" then return false end
        a.currentStep:ShowHeaderMenu(UIParent); return true
    end
    if action == "active" or action == "route" then return API.Activate("APRViewerAction") end
    if expectedGuide and (s.id ~= expectedGuide or s.current ~= expectedStep or s.epoch ~= expectedEpoch
            or a.ActiveRoute ~= expectedGuide or GetCurrentStepIndex(a) ~= expectedStep) then
        return false, "stale"
    end
    if s.runKey and s.runKey ~= EventRun(a, R.Call(a, "GetRouteData", s.id)) then return false, "stale" end
    if s.state ~= "ready" then return false, "unavailable" end
    local method = ({ previous = "PreviousQuestStep", next = "SkipQuestStep", skip = "SkipQuestStep",
        complete = "SkipQuestStep", reload = "UpdateQuestAndStep" })[action]
    if not method or type(a[method]) ~= "function" then return false, "unsupported_action" end
    local ok, result = pcall(a[method], a)
    if not ok then return false, "action_failed" end
    API.Schedule("APRViewerAction")
    return result ~= false, action == "reload" and "Progress recheck requested." or nil
end

local function GetActivationToken()
    local APR = GetAPR()
    if type(APR) ~= "table" then
        return nil
    end
    return table.concat({
        tostring(APR.ActiveRoute or "-"),
        tostring(GetCurrentStepIndex(APR) or "-"),
    }, "\031", 1, 2)
end

local function HookFrameVisibility(schedule)
    local frame = rawget(_G, "CurrentStepScreenPanel")
    if frame and type(frame.HookScript) == "function" and not frame._awpAPRVisibilityHooked then
        frame:HookScript("OnShow", function() schedule("APRCurrentStepOnShow") end)
        frame:HookScript("OnHide", function() schedule("APRCurrentStepOnHide") end)
        frame._awpAPRVisibilityHooked = true
    end
end

local hooked = setmetatable({}, { __mode = "k" })
local function InstallHooks()
    local APR = GetAPR()
    if type(APR) ~= "table" then
        return
    end
    if Navigation then Navigation.Install(APR, guideAdapter) end

    local function scheduleFor(reason)
        return function()
            API.Schedule(reason)
        end
    end
    local function hook(owner, name, callback)
        if not owner or type(owner[name]) ~= "function" then return end
        local names = hooked[owner] or {}; hooked[owner] = names
        if names[name] then return end
        names[name] = true; hooksecurefunc(owner, name, callback)
    end
    for _, name in ipairs({ "UpdateStep", "UpdateNextStep", "ResetRoute", "UpdateQuestAndStep",
        "ActivateTemporaryRoute", "DiscardQuestRecovery" }) do
        hook(APR, name, scheduleFor("APR" .. name))
    end
    hook(APR, "ActivateRoute", function(a, route, reason)
        API.Schedule("APRActivateRoute")
        -- APR uses this reason only after the player confirms a quest-log
        -- suggestion and the new progress has been saved, including same-route jumps.
        if reason ~= "quest_log_suggestion" or type(route) ~= "string" or a.ActiveRoute ~= route then return end
        NS.ScheduleFollowedGuideSwitch(PROVIDER, "APRQuestLogRouteChoice", function()
            if GetAPR() ~= a or a.ActiveRoute ~= route then return false end
            local step = GetCurrentStepIndex(a)
            local snapshot = API.GetSnapshot()
            if snapshot.id ~= route or snapshot.current ~= step then
                -- A passive routing evaluation might already have been queued
                -- before APR publishes the snapshot for the selected chapter.
                snapshot = API.RefreshNow(true)
            end
            return snapshot.id == route and snapshot.current == step
        end)
    end)
    hook(APR.Arrow, "SetCoord", scheduleFor("APRArrowSetCoord"))
    hook(APR.EventRoutes, "Refresh", scheduleFor("APREventRefresh"))
    hook(APR, "SetRouteProgress", function(a, key, _, reason)
        if reason ~= "reset" or key ~= a.ActiveRoute then return end
        local route = a.RouteQuestStepList and a.RouteQuestStepList[key]
        if route and route.schedule then
            eventReset = eventReset + 1
            API.Schedule("APREventReset")
        end
    end)
    hook(APR.RouteCatalog, "ChangePath", function()
        -- Current native callers are route-browser actions. Merely adding a
        -- future route must not take ownership of the currently running guide.
        API.Schedule("APRRouteChoice", APR.ActiveRoute ~= API.GetSnapshot().id)
    end)
    HookFrameVisibility(function(reason) API.Schedule(reason) end)
end

-- ============================================================
-- Diagnostics and registration
-- ============================================================

local function FormatCoords(mapID, x, y)
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return "nil"
    end
    return string.format("%s@%.4f,%.4f", tostring(mapID), x, y)
end

local function FormatRawCoord(coord)
    if type(coord) ~= "table" or type(coord.x) ~= "number" or type(coord.y) ~= "number" then
        return "nil"
    end
    return string.format("%.2f,%.2f", coord.x, coord.y)
end

local function FormatQuestIDs(ids)
    if type(ids) ~= "table" or #ids == 0 then
        return "-"
    end
    local parts = {}
    for index = 1, #ids do
        parts[index] = tostring(ids[index])
    end
    return table.concat(parts, ",")
end

local function FormatDebugText(value)
    if value == nil then
        return "nil"
    end
    return tostring(value):gsub("\n", "\\n")
end

local function GetDebugLines(genericLines)
    local lines = {}
    local APR = GetAPR()
    if type(APR) ~= "table" then
        lines[#lines + 1] = "provider=apr loaded=false"
        return lines
    end

    local step, stepIndex = GetCurrentStep(APR)
    local fallbackMapID = GetRouteFallbackMapID(APR)
    local zoneHint = type(APR.GetPlayerParentMapID) == "function" and APR:GetPlayerParentMapID() or fallbackMapID
    local coord, coordMapID
    if type(step) == "table" and type(APR.GetStepCoord) == "function" then
        local ok, resolvedCoord, resolvedMapID = pcall(APR.GetStepCoord, APR, step, fallbackMapID, zoneHint)
        if ok then
            coord = resolvedCoord
            coordMapID = resolvedMapID
        end
    end

    local okTarget, target, suppressed = pcall(ExtractTarget)
    if not okTarget then
        target = nil
        suppressed = true
    end

    lines[#lines + 1] = table.concat({
        "apr",
        "loaded=" .. tostring(IsLoaded()),
        "version=" .. tostring(APR.version or "-"),
        "visibility=" .. tostring(GetVisibilityState()),
        "activeRoute=" .. tostring(APR.ActiveRoute or "-"),
        "event=" .. tostring(EventRun(APR, R.Call(APR, "GetRouteData", APR.ActiveRoute)) or "-"),
        "step=" .. tostring(stepIndex or "-"),
        "fallbackMap=" .. tostring(fallbackMapID or "-"),
        "zoneHint=" .. tostring(zoneHint or "-"),
        "coordMap=" .. tostring(coordMapID or "-"),
        "rawCoord=" .. FormatRawCoord(coord),
    }, " ")

    if type(target) == "table" then
        lines[#lines + 1] = table.concat({
            "aprTarget",
            "title=" .. FormatDebugText(target.title),
            "subtext=" .. FormatDebugText(target.subtext),
            "source=" .. tostring(target.source),
            "coords=" .. FormatCoords(target.mapID, target.x, target.y),
            "height=" .. tostring(target.navigationHeight or "-"),
            "destination=" .. tostring(target.aprDestinationSource or "-"),
            "trainer=" .. tostring(target.aprTrainerID or "-"),
            "questID=" .. tostring(target.semanticQuestID),
            "questIDs=" .. FormatQuestIDs(target.aprQuestIDs),
            "stepKey=" .. tostring(target.aprStepKey or "-"),
            "titleSource=" .. tostring(target.aprTitleSource or "-"),
            "subtextSource=" .. tostring(target.aprSubtextSource or "-"),
        }, " ")
    else
        lines[#lines + 1] = "aprTarget=nil suppressed=" .. tostring(suppressed)
    end

    local search = Navigation and Navigation.lastServiceSearch
    if search then
        lines[#lines + 1] = ("aprSearch service=%s status=%s callbacks=%d"):format(search.service,
            tostring(search.status), search.callbacks)
    end
    if type(genericLines) == "table" then
        for index = 1, #genericLines do
            lines[#lines + 1] = genericLines[index]
        end
    end
    return lines
end

local function FlightInstruction(target)
    local a, s = GetAPR(), API.GetSnapshot()
    if not a or s.state ~= "ready" or a.routeValidationPending or a.routeValidationFailed
        or not s.target or s.target.guideStepIdentity ~= target.guideStepIdentity then
        return
    end
    local step, index = GetCurrentStep(a)
    if not step or step ~= observedNativeStep or index ~= s.current or a.ActiveRoute ~= s.id then return end
    if step.UseFlightPath and s.target.aprStepKey == "UseFlightPath" and not step.GetFP then
        return step, tonumber(step.NodeID)
    end
    -- APR also emits live taxi guidance. Its service detours and discovery
    -- probes are separate from the current guide step.
    if Navigation and Navigation.GetGuideDestination(a) and R.Call(a.navigation, "IsNavigating") then
        local leg = R.Call(a.navigation, "GetActiveStep")
        if leg and leg.kind == "taxi" and not leg.discoverTaxiNode then return leg, tonumber(leg.toNodeID) end
    end
end

guideAdapter = {
    structuredPresentation = true,
    label = "Azeroth Pilot Reloaded",
    displayName = "APR",
    icon = "Interface\\AddOns\\APR\\APR-Core\\assets\\APR_logo.blp",
    iconTint = { r = 0.22, g = 0.75, b = 1, a = 1 },
    iconSize = 16,
    isLoaded = IsLoaded,
    getVisibilityState = GetVisibilityState,
    getActivationToken = GetActivationToken,
    getFlightInstruction = FlightInstruction,
    extractTarget = ExtractTarget,
    getDebugLines = GetDebugLines,
    installHooks = InstallHooks,
}
NS.RegisterGuideTargetProvider(PROVIDER, guideAdapter)

local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "SPELLS_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED",
    "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "CRITERIA_UPDATE", "SKILL_LINES_CHANGED" }) do
    watcher:RegisterEvent(
        event)
end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "APR" and addon ~= "AzerothWaypoint" then return end
    if event == "SKILL_LINES_CHANGED" then
        if not (hiddenProfessionStep and hiddenProfessionStep.SkillGoal) then return end
        professionRevision = professionRevision + 1
    elseif event == "SPELLS_CHANGED" and hiddenProfessionStep and (hiddenProfessionStep.LearnSkill or hiddenProfessionStep.LearnProfession) then
        professionRevision = professionRevision + 1
    elseif hiddenProfessionStep and hiddenProfessionStep.BuyMerchant then
        if event == "BAG_UPDATE_DELAYED" then
            professionRevision = professionRevision + 1
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            for _, item in ipairs(hiddenProfessionStep.BuyMerchant) do
                if addon == item.itemID then
                    professionRevision = professionRevision + 1; break
                end
            end
        end
    end
    if IsLoaded() then
        InstallHooks(); API.Schedule(event)
    end
end)
API.InstallHooks = InstallHooks
