-- ============================================================
-- Zygor presentation snapshots
-- ============================================================
--
-- Builds the Zygor presentation snapshot from the selected facts, quest
-- context and travel state.

local NS = _G.AzerothWaypointNS
if not NS.IsZygorLoaded() then return end

local M = NS.Internal.GuideResolver
local P = M.Private

local FormatCoordinateSubtext = P.FormatCoordinateSubtext
local QUEST_ACTION_PRIORITY = P.QUEST_ACTION_PRIORITY
local HasVisibleDialogOrQuestCluster = P.HasVisibleDialogOrQuestCluster
local FindTrailingGuidanceTip = P.FindTrailingGuidanceTip
local SelectQuestObjectiveHelperActionFactForBlock = P.SelectQuestObjectiveHelperActionFactForBlock
local SelectPassiveSubtextFallback = P.SelectPassiveSubtextFallback
local FirstQuestIDInFacts = P.FirstQuestIDInFacts
local ResolveMatchedLiveFact = P.ResolveMatchedLiveFact
local BuildQuestPresentationContext = P.BuildQuestPresentationContext
local GetFactTooltipOrText = P.GetFactTooltipOrText

-- ============================================================
-- Live currentness helpers
-- ============================================================

local function GetLiveAnnotation(liveCurrentness, fact)
    if type(liveCurrentness) ~= "table" or type(fact) ~= "table" then
        return nil
    end

    local annotationsByIndex = liveCurrentness.annotationsByIndex
    if type(annotationsByIndex) ~= "table" then
        return nil
    end

    return annotationsByIndex[fact.index]
end

-- ============================================================
-- Secondary action fact selection
-- ============================================================

local function SelectSecondaryActionFact(actionFacts, titleText, anchorIndex, liveCurrentness, options)
    options = type(options) == "table" and options or nil
    local allowUnconfirmedTurnin = options and options.allowUnconfirmedTurnin == true
    local best
    local bestPriority
    local bestDistance

    for _, fact in ipairs(actionFacts) do
        local eligible = fact.text and fact.text ~= titleText
        if eligible and (fact.action == "turnin" or fact.action == "accept") then
            if allowUnconfirmedTurnin and fact.action == "turnin" then
                eligible = true
            else
                local annotation = GetLiveAnnotation(liveCurrentness, fact)
                eligible = annotation == nil or annotation.secondaryEligible ~= false
            end
        end

        if eligible then
            local priority = QUEST_ACTION_PRIORITY[fact.action] or math.huge
            local distance = math.abs((fact.index or 0) - (anchorIndex or 0))
            if best == nil
                or priority < bestPriority
                or (priority == bestPriority and distance < bestDistance)
                or (priority == bestPriority and distance == bestDistance and fact.index < best.index)
            then
                best = fact
                bestPriority = priority
                bestDistance = distance
            end
        end
    end

    return best
end

-- ============================================================
-- Semantic detection utilities
-- ============================================================

local function DetectExplicitTravelTypeForSemantics(action, rawArrowTitle, detailText, mapID, x, y)
    return NS.ClassifyTravelSemantics(action, mapID, x, y, rawArrowTitle, detailText)
end

-- ============================================================
-- Snapshot construction
-- ============================================================

local CommonPresentation = NS.Internal.GuidePresentation
local BuildSemanticInfo = CommonPresentation.BuildSemanticInfo
local UpdateSnapshotContentSig = CommonPresentation.UpdateSnapshotContentSig
local BuildSnapshot = CommonPresentation.BuildSnapshot

-- ============================================================
-- Subtext resolution
-- ============================================================

local function ResolveAlternateOrSubtext(facts, actionFacts, blockEnd, liveCurrentness)
    local liveFact, liveEntries = ResolveMatchedLiveFact(liveCurrentness, actionFacts)
    if liveFact and liveFact.text then
        return liveFact.text, "live_quest_match", liveFact.index, liveEntries
    end

    local liveEntriesOnly = liveEntries
    local firstAction = actionFacts[1]
    local allSameAction = true
    for i = 2, #actionFacts do
        if actionFacts[i].action ~= firstAction.action then
            allSameAction = false
            break
        end
    end

    if allSameAction and firstAction.action == "accept" then
        return "Accept Available Quest", "alternate_generic_accept", nil, liveEntriesOnly
    end
    if allSameAction and firstAction.action == "turnin" then
        return "Turn In Available Quest", "alternate_generic_turnin", nil, liveEntriesOnly
    end

    local trailingTip = FindTrailingGuidanceTip(facts, blockEnd)
    if trailingTip then
        return trailingTip, "alternate_tip", nil, liveEntriesOnly
    end

    return nil, nil, nil, liveEntriesOnly
end

local function ShouldPreferHeaderContextForNormalQuestSubtext(actionFacts)
    return type(actionFacts) == "table" and #actionFacts >= 2
end

local function ResolveNormalQuestSubtext(facts, actionFacts, anchorIndex, blockStart, blockEnd, presentationContext,
                                         targetMapID, targetX, targetY, targetSig, liveCurrentness)
    local mirrorTitle = presentationContext and presentationContext.titleText
    local resolvedHeaderFact = presentationContext and presentationContext.headerFact
    local headerReason = presentationContext and presentationContext.headerReason
    local preferHeaderContext = ShouldPreferHeaderContextForNormalQuestSubtext(actionFacts)
    local headerText = type(resolvedHeaderFact) == "table" and resolvedHeaderFact.text or nil

    if preferHeaderContext
        and type(headerText) == "string"
        and headerText ~= ""
        and headerText ~= mirrorTitle
        and type(headerReason) == "string"
    then
        return headerText, headerReason, resolvedHeaderFact
    end

    local secondaryFact = SelectSecondaryActionFact(actionFacts, mirrorTitle, anchorIndex, liveCurrentness)
    if secondaryFact and secondaryFact.text then
        return secondaryFact.text, "secondary_action", resolvedHeaderFact
    end

    if not preferHeaderContext
        and type(headerText) == "string"
        and headerText ~= ""
        and headerText ~= mirrorTitle
        and type(headerReason) == "string"
    then
        return headerText, headerReason, resolvedHeaderFact
    end

    local helperActionFact = SelectQuestObjectiveHelperActionFactForBlock(
        facts,
        blockStart,
        blockEnd,
        mirrorTitle,
        targetMapID,
        targetX,
        targetY,
        targetSig
    )
    local helperActionText = helperActionFact and GetFactTooltipOrText(helperActionFact)
    if type(helperActionText) == "string" and helperActionText ~= "" then
        return helperActionText, "actionable_helper_action_fallback", resolvedHeaderFact
    end

    local passiveText, passiveReason = SelectPassiveSubtextFallback(
        facts,
        blockStart,
        blockEnd,
        mirrorTitle
    )
    return passiveText, passiveReason, resolvedHeaderFact
end

-- ============================================================
-- Presentation fact helpers
-- ============================================================

local function ResolveSemanticQuestID(facts, actionFacts, semanticOwnerFact, currentGoalFact, matchedLiveGoalNum)
    local semanticQuestID = nil
    local matchedLiveFact = type(matchedLiveGoalNum) == "number" and type(facts) == "table" and facts
        [matchedLiveGoalNum] or nil
    if type(matchedLiveFact) == "table" then
        semanticQuestID = matchedLiveFact.questid
    end
    if type(semanticQuestID) ~= "number" or semanticQuestID <= 0 then
        semanticQuestID = semanticOwnerFact and semanticOwnerFact.questid
    end
    if type(semanticQuestID) ~= "number" or semanticQuestID <= 0 then
        semanticQuestID = currentGoalFact and currentGoalFact.questid
    end
    if type(semanticQuestID) ~= "number" or semanticQuestID <= 0 then
        semanticQuestID = FirstQuestIDInFacts(actionFacts)
    end
    return semanticQuestID
end

local function ResolveSemanticTravelType(semanticOwnerFact, mirrorTitle, pinpointSubtext)
    if type(semanticOwnerFact) ~= "table" then
        return nil
    end

    return DetectExplicitTravelTypeForSemantics(
        semanticOwnerFact.action,
        mirrorTitle,
        pinpointSubtext,
        semanticOwnerFact.mapID,
        semanticOwnerFact.x,
        semanticOwnerFact.y
    )
end

-- ============================================================
-- Main presentation entry point
-- ============================================================

local function BuildQuestPresentationSnapshot(rawArrowTitle, facts, actionFacts, anchorIndex, blockStart, blockEnd,
                                              headerFact, currentGoalFact, targetMapID, targetX, targetY, targetSig,
                                              liveCurrentness, mirrorTitleOverride, showCoordinateFallback)
    if type(actionFacts) ~= "table" or #actionFacts == 0 then
        return nil
    end

    local presentationContext = BuildQuestPresentationContext(
        rawArrowTitle,
        facts,
        actionFacts,
        blockStart,
        blockEnd,
        headerFact,
        currentGoalFact,
        targetMapID,
        targetX,
        targetY,
        targetSig,
        mirrorTitleOverride
    )
    if type(presentationContext) ~= "table" then
        return nil
    end

    local clusterKind = presentationContext.clusterKind or "normal"
    local mirrorTitle = presentationContext.titleText or mirrorTitleOverride or rawArrowTitle
    local resolvedHeaderFact = presentationContext.headerFact

    local pinpointSubtext
    local subtextReason
    local matchedLiveGoalNum
    local liveEntries = {}
    local liveMatchedReason = nil

    if clusterKind == "alternate_or_choice" then
        pinpointSubtext, subtextReason, matchedLiveGoalNum, liveEntries = ResolveAlternateOrSubtext(facts, actionFacts,
            blockEnd, liveCurrentness)
        if type(liveCurrentness) == "table" then
            liveMatchedReason = liveCurrentness.matchedLiveReason
        end
    else
        pinpointSubtext, subtextReason, resolvedHeaderFact = ResolveNormalQuestSubtext(
            facts,
            actionFacts,
            anchorIndex,
            blockStart,
            blockEnd,
            presentationContext,
            targetMapID,
            targetX,
            targetY,
            targetSig,
            liveCurrentness
        )
        if type(liveCurrentness) == "table" then
            liveEntries = liveCurrentness.entries or liveEntries
            liveMatchedReason = liveCurrentness.matchedLiveReason
        end
    end

    if not pinpointSubtext and showCoordinateFallback then
        pinpointSubtext = FormatCoordinateSubtext(targetX, targetY)
        if pinpointSubtext then
            subtextReason = "coordinate_fallback"
        end
    end

    local ambiguous = clusterKind == "alternate_or_choice" and matchedLiveGoalNum == nil
    local semanticQuestID
    if not ambiguous then
        semanticQuestID = ResolveSemanticQuestID(facts, actionFacts, presentationContext.semanticOwnerFact,
            currentGoalFact, matchedLiveGoalNum)
    end
    local semanticTravelType = ResolveSemanticTravelType(
        presentationContext.semanticOwnerFact,
        mirrorTitle,
        pinpointSubtext
    )
    local snapshot = BuildSnapshot(
        rawArrowTitle,
        mirrorTitle,
        pinpointSubtext,
        clusterKind,
        subtextReason,
        resolvedHeaderFact,
        matchedLiveGoalNum,
        BuildSemanticInfo("quest", semanticTravelType, semanticQuestID)
    )
    if ambiguous then snapshot.iconHintKind = "quest" end

    return snapshot, {
        headerFact = resolvedHeaderFact,
        headerReason = presentationContext.headerReason,
        titleOwnerFact = presentationContext.titleOwnerFact,
        titleOwnerReason = presentationContext.titleOwnerReason,
        semanticOwnerFact = presentationContext.semanticOwnerFact,
        liveEntries = liveEntries,
        matchedLiveGoalNum = matchedLiveGoalNum,
        liveMatchedReason = liveMatchedReason,
    }
end

-- ============================================================
-- Route presentation policy
-- ============================================================

local function IsFallbackRoutePresentationAllowed(snapshot, context, currentGoalNum, facts)
    if type(snapshot) ~= "table" or snapshot.clusterKind ~= "non_actionable_fallback" then
        return true
    end

    local hasDialogOrQuestCluster = HasVisibleDialogOrQuestCluster(facts)
    if snapshot.subtextReason == "non_actionable_header_fallback" then
        if type(context) == "table" and context.kind == "route" and context.legKind == "destination" then
            return true
        end
        return not hasDialogOrQuestCluster
    end

    return true
end

local function ApplyRoutePresentationPolicy(snapshot, context, currentGoalNum, facts)
    return CommonPresentation.ApplyRoutePolicy(snapshot, context,
        IsFallbackRoutePresentationAllowed(snapshot, context, currentGoalNum, facts))
end

-- ============================================================
-- Exports
-- ============================================================

P.SelectSecondaryActionFact = SelectSecondaryActionFact
P.DetectExplicitTravelTypeForSemantics = DetectExplicitTravelTypeForSemantics
P.BuildSemanticInfo = BuildSemanticInfo
P.UpdateSnapshotContentSig = UpdateSnapshotContentSig
P.BuildSnapshot = BuildSnapshot
P.BuildQuestPresentationSnapshot = BuildQuestPresentationSnapshot
P.IsFallbackRoutePresentationAllowed = IsFallbackRoutePresentationAllowed
P.ApplyRoutePresentationPolicy = ApplyRoutePresentationPolicy
