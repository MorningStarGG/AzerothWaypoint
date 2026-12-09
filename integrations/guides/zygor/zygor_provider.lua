-- ============================================================
-- Zygor guide provider
-- ============================================================
--
-- Registers Zygor's guide target and maps explicit goal clicks to guide
-- selection in AWP.

local NS = _G.AzerothWaypointNS
if not NS.IsZygorLoaded() then return end

local state = NS.State

local PROVIDER = "zygor"
local EXPLICIT_GUIDE_REASSERT_DELAYS = { 0, 0.05 }
local explicitGuideActivationSerial = 0
local destinationCache

local function TrimText(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then
        return nil
    end
    return value
end

local function GetZygor()
    return type(NS.ZGV) == "function" and NS.ZGV() or rawget(_G, "ZygorGuidesViewer")
end

local function IsLoaded()
    return type(NS.IsZygorLoaded) == "function" and NS.IsZygorLoaded() or GetZygor() ~= nil
end

local function GetVisibilityState()
    if not IsLoaded() then return "absent" end
    if state.routing.cinematicActive then return "hidden" end

    local Z = GetZygor()
    if not Z or not Z.Frame then return "absent" end
    if not Z.CurrentGuide or not Z.CurrentStep then return "absent" end

    if Z.Frame.IsVisible and Z.Frame:IsVisible() then return "visible" end
    return "hidden"
end

local function ResolveServiceIcon(zygor, target, goal)
    if type(goal) ~= "table" then return end
    local search = NS.Internal.ServiceSearch
    local common = NS.Internal.GuidePresentation
    if not search or not search.ZygorServiceMatches then return end
    if goal.action == "trainer" then
        local npcID, class = tonumber(goal.npcid), search.PlayerClass()
        if npcID and class and search.ZygorServiceMatches(zygor, "class", class, npcID) then
            return common.ClassTrainerIcon(class)
        end
        return
    elseif goal.action == "learnspell" or goal.action == "learnmount" then
        return common.TrainingSpellIcon(tonumber(goal.spellid))
    elseif goal.action ~= "skillmax" and goal.action ~= "learn" and goal.action ~= "create" then
        return
    end

    local skill = goal.skill
    local profession = common.Profession(skill, tonumber(goal.recipeid or goal.spellid))
    if not profession and type(skill) == "string" then
        -- Zygor's expansion skill names are keys in its own profession data.
        for id, data in pairs(zygor.Professions and zygor.Professions.tradeskills or {}) do
            for _, line in pairs(data.subs or {}) do
                if line.name == skill then
                    profession = common.Profession(id); break
                end
            end
            if profession then break end
        end
    end
    if goal.action == "skillmax" then return common.ProfessionIcon(profession) end
    local workshop = goal.action == "create"
    if profession and search.ZygorServiceMatches(zygor, workshop and "workshop" or "trainer", profession,
            tonumber(goal.npcid), target.mapID, target.x, target.y) then
        return common.ProfessionIcon(profession, workshop)
    end
end

local function ExtractTarget()
    if type(NS.ExtractGuideRouteTargetFromZygor) ~= "function" then
        return nil, false
    end

    local target = NS.ExtractGuideRouteTargetFromZygor()
    if not NS.IsValidGuideRouteTarget(target) then
        return nil, true
    end
    target.kind = target.kind or "guide_goal"
    target.guideProvider = PROVIDER
    local Z = GetZygor()
    local facts, dialog = NS.GetGuideResolverCacheToken()
    local cached = destinationCache
    local step = Z.CurrentStep
    local sameOrigin = cached and cached.step == step and cached.source == target.source
    local index = sameOrigin and cached.index
        or type(target.source) == "string" and tonumber(target.source:match("^step%.goal#(%d+)$"))
    local goal = index and step and step.goals and step.goals[index]
    local action, npc, skill, spell, recipe
    if goal then action, npc, skill, spell, recipe = goal.action, goal.npcid, goal.skill, goal.spellid, goal.recipeid end
    if not cached or cached.step ~= Z.CurrentStep or cached.catalog ~= Z.NPCData or cached.source ~= target.source
        or cached.goalAction ~= action or cached.npc ~= npc or cached.skill ~= skill or cached.spell ~= spell or cached.recipe ~= recipe
        or cached.map ~= target.mapID or cached.x ~= target.x
        or cached.y ~= target.y or cached.title ~= target.title or cached.facts ~= facts or cached.dialog ~= dialog then
        cached = {
            step = Z.CurrentStep,
            catalog = Z.NPCData,
            source = target.source,
            index = index,
            goalAction = action,
            action = action,
            npc = npc,
            skill = skill,
            spell = spell,
            recipe = recipe,
            map = target.mapID,
            x = target.x,
            y = target.y,
            title = target.title,
            facts =
                facts,
            dialog = dialog
        }
        local context = NS.ResolveGuideContentSnapshot({
            rawArrowTitle = target.title,
            mapID = target.mapID,
            x = target.x,
            y = target.y,
            kind = "guide",
            legKind = "destination",
            source = target.source
        })
        if context then
            cached.name, cached.kind, cached.action, cached.purpose = context.destinationName, context.destinationKind,
                context.destinationAction, context.destinationPurpose
        end
        if not context or context.semanticKind ~= "quest" and context.semanticKind ~= "travel" then
            cached.serviceIcon = ResolveServiceIcon(Z, target, goal)
        end
        destinationCache = cached
    end
    target.destinationName, target.destinationKind, target.destinationAction, target.destinationPurpose = cached.name,
        cached.kind, cached.action, cached.purpose
    target.destinationServiceIcon = cached.serviceIcon
    target.authoredFlight = goal and (action == "fly" or goal.temporary and (action == "goto" or action == "talk")) or
        nil
    return target, false
end

local function GetActivationToken()
    local Z = GetZygor()
    local guide = type(Z) == "table" and Z.CurrentGuide or nil
    if type(guide) ~= "table" then
        return nil
    end

    local step = type(Z.CurrentStep) == "table" and Z.CurrentStep or nil
    return table.concat({
        tostring(guide.title or guide.guid or guide.name or guide),
        tostring(step and (step.num or step.stepnum) or Z.CurrentStepNum or "-"),
    }, "\031", 1, 2)
end

-- ============================================================
-- Clicked goal destinations
-- ============================================================

local function CallTextMethod(target, methodName, ...)
    if type(target) ~= "table" or type(target[methodName]) ~= "function" then
        return nil
    end
    local ok, value = pcall(target[methodName], target, ...)
    if ok then
        return TrimText(value)
    end
    return nil
end

local function GetClickedGuideGoalTitle(goal)
    local step = type(goal) == "table" and goal.parentStep or nil
    return CallTextMethod(goal, "GetText", true, false, false)
        or TrimText(goal and goal.title)
        or TrimText(goal and goal.header)
        or TrimText(goal and goal.tooltip)
        or CallTextMethod(step, "GetWayTitle")
        or CallTextMethod(step, "GetTitle")
        or TrimText(step and step.title)
        or "Guide step"
end

local function BuildGuideTargetFromClickedGoal(goal)
    if type(goal) ~= "table" or goal.force_noway == true then
        return nil
    end
    local step = goal.parentStep
    if type(step) == "table"
        and type(step.IsCurrentlySticky) == "function"
        and step:IsCurrentlySticky()
    then
        return nil
    end

    local marker = type(goal.mapmarker) == "table" and goal.mapmarker or nil
    local mapID = goal.map or goal.mapid or goal.mapID or marker and (marker.map or marker.mapid or marker.mapID)
    local x = goal.x or marker and marker.x
    local y = goal.y or marker and marker.y
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end

    return {
        mapID = mapID,
        x = x,
        y = y,
        title = GetClickedGuideGoalTitle(goal),
        source = type(goal.num) == "number" and ("step.goal#" .. tostring(goal.num)) or "step.goal",
        kind = "guide_goal",
        guideProvider = PROVIDER,
    }
end

local function PushExplicitGuideTarget(fallbackTarget)
    NS.UpdateGuideTarget(PROVIDER, fallbackTarget, false, {
        explicit = true,
        reason = "guide_goal_click",
    })
    if type(NS.RecomputeCarrier) == "function" then
        NS.RecomputeCarrier()
    end
end

local function ActivateGuideTargetFromExplicitGoalClick(goal)
    local fallbackTarget = BuildGuideTargetFromClickedGoal(goal)
    if not NS.IsValidGuideRouteTarget(fallbackTarget) then
        return false
    end

    explicitGuideActivationSerial = explicitGuideActivationSerial + 1
    local serial = explicitGuideActivationSerial

    PushExplicitGuideTarget(fallbackTarget)

    if type(NS.After) == "function" then
        for index = 1, #EXPLICIT_GUIDE_REASSERT_DELAYS do
            NS.After(EXPLICIT_GUIDE_REASSERT_DELAYS[index], function()
                if serial ~= explicitGuideActivationSerial then
                    return
                end
                PushExplicitGuideTarget(fallbackTarget)
            end)
        end
    end
    return true
end

local function HookExplicitGuideGoalClicks(Z)
    local goalProto = type(Z) == "table" and type(Z.GoalProto) == "table" and Z.GoalProto or nil
    if not goalProto or goalProto._awpExplicitGuideClickHooked or type(goalProto.OnClick) ~= "function" then
        return
    end
    hooksecurefunc(goalProto, "OnClick", function(goal, button)
        if button ~= nil and button ~= "LeftButton" then
            return
        end
        ActivateGuideTargetFromExplicitGoalClick(goal)
    end)
    goalProto._awpExplicitGuideClickHooked = true
end

local function GetTimeSafe()
    return type(GetTime) == "function" and GetTime() or 0
end

local function ShouldBlockHiddenGuideAutoLoad(special)
    if type(NS.GetGuideVisibilityState) ~= "function" or NS.GetGuideVisibilityState(PROVIDER) ~= "hidden" then
        return false
    end

    local takeover = state.bridgeTakeover
    if type(takeover) == "table"
        and type(takeover.blockHiddenGuideLoadsUntil) == "number"
        and takeover.blockHiddenGuideLoadsUntil > GetTimeSafe()
    then
        return true
    end

    if type(special) == "string" and special ~= "" then
        return true
    end

    return type(NS.IsExplicitUserSupertrack) == "function" and NS.IsExplicitUserSupertrack() or false
end

local function HookHiddenGuideAutoLoadGuard(Z)
    local tabs = type(Z) == "table" and type(Z.Tabs) == "table" and Z.Tabs or nil
    if not tabs or tabs._awpHiddenGuideAutoLoadGuarded or type(tabs.LoadGuideToTab) ~= "function" then
        return
    end

    local originalLoadGuideToTab = tabs.LoadGuideToTab
    tabs.LoadGuideToTab = function(self, guide, step, special, ...)
        local notifiedGuideLoad = false
        local explicitSupertrack = type(NS.IsExplicitUserSupertrack) == "function"
            and NS.IsExplicitUserSupertrack()
            or false
        local pendingTakeover = type(NS.HasPendingGuideTakeover) == "function"
            and NS.HasPendingGuideTakeover()
            or false
        if type(special) == "string" and special ~= ""
            and (explicitSupertrack or pendingTakeover)
            and type(NS.NotifyPendingGuideTakeoverGuideLoad) == "function"
        then
            notifiedGuideLoad = NS.NotifyPendingGuideTakeoverGuideLoad("LoadGuideToTab", special) == true
        end
        if ShouldBlockHiddenGuideAutoLoad(special) then
            if type(NS.Log) == "function" then
                NS.Log("Hidden Zygor guide auto-load blocked", tostring(special or "-"))
            end
            return false
        end
        local result = originalLoadGuideToTab(self, guide, step, special, ...)
        if notifiedGuideLoad and type(NS.HandlePendingGuideTakeoverSignal) == "function" then
            NS.HandlePendingGuideTakeoverSignal("LoadGuideToTab")
        end
        return result
    end
    tabs._awpHiddenGuideAutoLoadGuarded = true
end

-- ============================================================
-- Guide refresh and registration
-- ============================================================

local function ScheduleZygorPresentationRefresh(reason)
    if type(NS.MarkGuideResolverFactsDirty) == "function" then
        NS.MarkGuideResolverFactsDirty(reason or "zygor_goal_progress")
    end
    if type(NS.ScheduleActiveGuidePresentationRefresh) == "function" then
        NS.ScheduleActiveGuidePresentationRefresh(reason or "zygor_goal_progress")
    end
end

local function InstallHooks(schedule)
    local Z = GetZygor()
    if not Z then
        return
    end

    local function guideIdentity()
        local guide = Z.CurrentGuide
        return type(guide) == "table" and (guide.title or guide.guid or guide.name) or nil
    end

    HookExplicitGuideGoalClicks(Z)
    HookHiddenGuideAutoLoadGuard(Z)
    if type(NS.InstallZygorBlizzardIconGuideSignalHook) == "function" then
        NS.InstallZygorBlizzardIconGuideSignalHook()
    end

    local function scheduleFor(reason, opts)
        return function()
            schedule(reason, opts)
        end
    end

    local function scheduleGuideStateChanged(reason)
        -- Restoring tabs and automatic chapter changes also change identity.
        -- Loading flags and identity changes cannot establish user intent.
        schedule(reason)
        if type(NS.After) == "function" then
            NS.After(0.05, function()
                schedule((reason or "guide_changed") .. "_settled")
            end)
        end
    end

    local function selectClickedGuide(guide, reason)
        local current = Z.CurrentGuide
        local identity = type(guide) == "table" and (guide.title or guide.guid or guide.name) or nil
        if current and (guide == current or identity and identity == guideIdentity())
            and type(NS.SelectGuideProvider) == "function" then
            NS.SelectGuideProvider(PROVIDER, reason)
        end
    end
    if type(Z.GuideMenu) == "table" and type(Z.GuideMenu.ActivateGuide) == "function" then
        hooksecurefunc(Z.GuideMenu, "ActivateGuide", function(_, guide)
            selectClickedGuide(guide, "ZygorGuidePickerSelection")
        end)
    end
    if type(Z.Tabs) == "table" and type(Z.Tabs.HandleClick) == "function" then
        hooksecurefunc(Z.Tabs, "HandleClick", function(tab)
            selectClickedGuide(tab and tab.guide, "ZygorNativeTabSelection")
        end)
    end

    if type(Z.SetCurrentStep) == "function" then
        hooksecurefunc(Z, "SetCurrentStep", scheduleFor("SetCurrentStep"))
    end
    if type(Z.FocusStep) == "function" then
        hooksecurefunc(Z, "FocusStep", scheduleFor("FocusStep"))
    end
    if type(Z.GoalProgress) == "function" then
        hooksecurefunc(Z, "GoalProgress", scheduleFor("GoalProgress"))
    end
    if type(Z.Tabs) == "table" and type(Z.Tabs.LoadGuideToTab) == "function" then
        hooksecurefunc(Z.Tabs, "LoadGuideToTab", function() scheduleGuideStateChanged("LoadGuideToTab") end)
    end
    if type(Z.Tabs) == "table"
        and type(Z.Tabs.RemoveTab) == "function"
        and not Z.Tabs._awpGuideRemoveTabHooked
    then
        hooksecurefunc(Z.Tabs, "RemoveTab", function()
            scheduleGuideStateChanged("RemoveTab")
        end)
        Z.Tabs._awpGuideRemoveTabHooked = true
    end
    if type(Z.AddMessageHandler) == "function" then
        pcall(Z.AddMessageHandler, Z, "LIBROVER_TRAVEL_REPORTED", function()
            schedule("LIBROVER_TRAVEL_REPORTED")
        end)
        pcall(Z.AddMessageHandler, Z, "GUIDE_CHANGED", function()
            scheduleGuideStateChanged("GUIDE_CHANGED")
        end)
        pcall(Z.AddMessageHandler, Z, "ZGV_GOAL_PROGRESS", function()
            ScheduleZygorPresentationRefresh("ZGV_GOAL_PROGRESS")
        end)
        pcall(Z.AddMessageHandler, Z, "ZGV_GOAL_COMPLETED", function()
            ScheduleZygorPresentationRefresh("ZGV_GOAL_COMPLETED")
        end)
        pcall(Z.AddMessageHandler, Z, "ZGV_GOAL_UNCOMPLETED", function()
            ScheduleZygorPresentationRefresh("ZGV_GOAL_UNCOMPLETED")
        end)
        pcall(Z.AddMessageHandler, Z, "ZGV_STEP_CHANGED", function()
            ScheduleZygorPresentationRefresh("ZGV_STEP_CHANGED")
        end)
    end
    if Z.Frame and type(Z.Frame.HookScript) == "function" then
        Z.Frame:HookScript("OnShow", scheduleFor("GuideFrameOnShow"))
        Z.Frame:HookScript("OnHide", scheduleFor("GuideFrameOnHide"))
    end
end

NS.RegisterGuideTargetProvider(PROVIDER, {
    label = "Zygor",
    displayName = "Zygor",
    icon = NS.GetZygorAssetPath("Skins\\addon-icon.tga"),
    iconTint = { r = 0.996, g = 0.38, b = 0, a = 1 },
    iconSize = 16,
    isLoaded = IsLoaded,
    getVisibilityState = GetVisibilityState,
    getActivationToken = GetActivationToken,
    getFlightInstruction = function(target)
        local z, cached = GetZygor(), destinationCache
        if not z or not cached or cached.step ~= z.CurrentStep or cached.source ~= target.source then return end
        local goals = cached.step and cached.step.goals
        local selected = goals and goals[cached.index]
        if not selected then return end
        for _, goal in ipairs(goals) do
            if goal.action == "fly" and (goal == selected or goal.sub_goto == selected or goal.sub_talk == selected)
                and not goal.hidden and goal.landing and (not goal.IsVisible or goal:IsVisible())
                and not (goal.IsComplete and goal:IsComplete()) then
                return goal, nil, goal.landing, goal.map, goal.x, goal.y
            end
        end
    end,
    extractTarget = ExtractTarget,
    installHooks = InstallHooks,
})
