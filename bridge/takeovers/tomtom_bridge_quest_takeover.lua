-- ============================================================
-- Blizzard quest waypoints
-- ============================================================
--
-- Adopts selected quests and quest offers into manual routing and releases the
-- route when its quest is cleared.

local NS = _G.AzerothWaypointNS
local state = NS.State

NS.Internal = NS.Internal or {}

NS.Internal.BlizzardTakeovers = NS.Internal.BlizzardTakeovers or {}
local M = NS.Internal.BlizzardTakeovers

M.BlizzardKinds = M.BlizzardKinds or {}

state.bridgeQuestTakeover = state.bridgeQuestTakeover or {}

local quest = state.bridgeQuestTakeover

local GetActiveManualDestination = NS.GetActiveManualDestination
local GetGuideVisibilityState = NS.GetGuideVisibilityState
local ReadWaypointCoords = NS.ReadWaypointCoords
local Signature = NS.Signature

local QUEST_TAKEOVER_REFRESH_DELAY_SECONDS = 0.05
local QUEST_TAKEOVER_ADOPTION_RETRY_DELAY_SECONDS = 0.05
local QUEST_TAKEOVER_ADOPTION_RETRY_MAX_ATTEMPTS = 8
local QUEST_TAKEOVER_SOURCE_SUPERTRACK = "supertrack"
local QUEST_TAKEOVER_SOURCE_WATCH = "watch"
local QUEST_TAKEOVER_SOURCE_QUEST_OFFER = "quest_offer"
local BLIZZARD_VIGNETTE_KIND = "vignette"
local TASK_QUEST_RESOLUTION_SOURCES = {
    preferred_task_map = true,
    task_zone = true,
}


-- ============================================================
-- Quest identifiers and takeover sources
-- ============================================================

local function NormalizeQuestID(questID)
    if type(questID) == "number" and questID > 0 then
        return questID
    end
end

local function NormalizeQuestTakeoverSource(takeoverSource)
    if takeoverSource == QUEST_TAKEOVER_SOURCE_WATCH then
        return QUEST_TAKEOVER_SOURCE_WATCH
    end
    if takeoverSource == QUEST_TAKEOVER_SOURCE_QUEST_OFFER then
        return QUEST_TAKEOVER_SOURCE_QUEST_OFFER
    end
    return QUEST_TAKEOVER_SOURCE_SUPERTRACK
end

local function GetQuestOfferMapPinType()
    local mapPinTypes = type(Enum) == "table"
        and type(Enum.SuperTrackingMapPinType) == "table"
        and Enum.SuperTrackingMapPinType
        or nil
    local pinType = type(mapPinTypes) == "table" and mapPinTypes["QuestOffer"] or nil
    if type(pinType) == "number" then return pinType end
    return 1
end

local GetWaypointSignature = NS.GetWaypointSignatureForCoords

-- ============================================================
-- Quest resolution
-- ============================================================

local function ReadQuestCoords(entry)
    if type(entry) ~= "table" then return nil, nil end
    local x = type(entry.x) == "number" and entry.x or nil
    local y = type(entry.y) == "number" and entry.y or nil
    if x ~= nil and y ~= nil then return x, y end
    local position = entry.position
    if type(position) == "table" then
        x = type(position.x) == "number" and position.x or nil
        y = type(position.y) == "number" and position.y or nil
    end
    return x, y
end

local function FindQuestDestinationOnMap(mapID, questID, listProvider)
    if type(mapID) ~= "number" or mapID <= 0 or type(listProvider) ~= "function" then
        return nil
    end
    local ok, entries = pcall(listProvider, mapID)
    if not ok then return nil end
    if type(entries) ~= "table" then return nil end
    for _, info in ipairs(entries) do
        if type(info) == "table" and info.questID == questID then
            local x, y = ReadQuestCoords(info)
            if type(x) == "number" and type(y) == "number" then
                return mapID, x, y
            end
        end
    end
    return nil
end

local function FindTaskQuestDestinationOnMap(mapID, questID)
    if type(mapID) ~= "number" or mapID <= 0 or type(C_TaskQuest) ~= "table" then
        return nil
    end

    if type(C_TaskQuest.GetQuestLocation) == "function" then
        local ok, x, y = pcall(C_TaskQuest.GetQuestLocation, questID, mapID)
        if ok and type(x) == "number" and type(y) == "number" then
            return mapID, x, y
        end
    end

    if type(C_TaskQuest.GetQuestsOnMap) == "function" then
        return FindQuestDestinationOnMap(mapID, questID, C_TaskQuest.GetQuestsOnMap)
    end
end

local function ResolveQuestLineOfferTitle(info)
    if type(info) ~= "table" then return nil end
    local title = type(info.questName) == "string" and info.questName ~= "" and info.questName or nil
    if title then return title end
    title = type(info.questLineName) == "string" and info.questLineName ~= "" and info.questLineName or nil
    if title then return title end
    return type(info.name) == "string" and info.name ~= "" and info.name or nil
end

local function ReadQuestLineOfferDestination(mapID, questID, info)
    if type(mapID) ~= "number" or mapID <= 0 or type(info) ~= "table" or info.questID ~= questID then
        return nil
    end
    local x, y = ReadQuestCoords(info)
    if type(x) == "number" and type(y) == "number" then
        return mapID, x, y, ResolveQuestLineOfferTitle(info)
    end
end

local function FindQuestLineOfferDestinationOnMap(mapID, questID)
    if type(mapID) ~= "number" or mapID <= 0 or type(C_QuestLine) ~= "table" then
        return nil
    end

    if type(C_QuestLine.GetQuestLineInfo) == "function" then
        local ok, info = pcall(C_QuestLine.GetQuestLineInfo, questID, mapID)
        if ok then
            local rMapID, rX, rY, title = ReadQuestLineOfferDestination(mapID, questID, info)
            if type(rMapID) == "number" then return rMapID, rX, rY, title end
        end
    end

    if type(C_QuestLine.GetAvailableQuestLines) == "function" then
        local ok, questLines = pcall(C_QuestLine.GetAvailableQuestLines, mapID)
        if ok and type(questLines) == "table" then
            for _, info in ipairs(questLines) do
                local rMapID, rX, rY, title = ReadQuestLineOfferDestination(mapID, questID, info)
                if type(rMapID) == "number" then return rMapID, rX, rY, title end
            end
        end
    end

    if type(C_QuestLine.GetForceVisibleQuests) == "function" and type(C_QuestLine.GetQuestLineInfo) == "function" then
        local ok, questIDs = pcall(C_QuestLine.GetForceVisibleQuests, mapID)
        if ok and type(questIDs) == "table" then
            for _, forceVisibleQuestID in ipairs(questIDs) do
                if forceVisibleQuestID == questID then
                    local infoOK, info = pcall(C_QuestLine.GetQuestLineInfo, questID, mapID)
                    if infoOK then
                        local rMapID, rX, rY, title = ReadQuestLineOfferDestination(mapID, questID, info)
                        if type(rMapID) == "number" then return rMapID, rX, rY, title end
                    end
                end
            end
        end
    end
end

local function SafeGetQuestUiMapID(questID, ignoreWaypoints)
    if type(GetQuestUiMapID) ~= "function" then return nil end
    if ignoreWaypoints == nil then
        local mapID = GetQuestUiMapID(questID)
        if type(mapID) == "number" then return mapID end
        return nil
    end
    local ok, mapID = pcall(GetQuestUiMapID, questID, ignoreWaypoints)
    if ok and type(mapID) == "number" then return mapID end
    return nil
end

local function ShouldPreferQuestOfferResolution(takeoverSource)
    -- Accepted quest routes and quest-offer pins can share a questID. Keep
    -- offer POI resolution exclusive to actual QuestOffer takeovers so a
    -- supertracked/tracked quest refresh cannot jump back to the giver pin.
    return NormalizeQuestTakeoverSource(takeoverSource) == QUEST_TAKEOVER_SOURCE_QUEST_OFFER
end

local function ResolveQuestDestination(questID, preferredMapID, takeoverSource)
    if type(questID) ~= "number" then return nil end
    local preferQuestOffer = ShouldPreferQuestOfferResolution(takeoverSource)

    if type(preferredMapID) == "number" and preferredMapID > 0 then
        if preferQuestOffer then
            local rMapID, rX, rY, title = FindQuestLineOfferDestinationOnMap(preferredMapID, questID)
            if type(rMapID) == "number" then
                return rMapID, rX, rY, "preferred_quest_offer", title
            end
        end

        if type(C_QuestLog) == "table" then
            local rMapID, rX, rY = FindQuestDestinationOnMap(preferredMapID, questID, C_QuestLog.GetQuestsOnMap)
            if type(rMapID) == "number" then return rMapID, rX, rY, "preferred_quest_map" end
        end
        if type(C_TaskQuest) == "table" then
            local rMapID, rX, rY = FindTaskQuestDestinationOnMap(preferredMapID, questID)
            if type(rMapID) == "number" then return rMapID, rX, rY, "preferred_task_map" end
        end
    end

    if type(C_QuestLog) == "table" then
        local mapID = SafeGetQuestUiMapID(questID, true)
        local rMapID, rX, rY = FindQuestDestinationOnMap(mapID, questID, C_QuestLog.GetQuestsOnMap)
        if type(rMapID) == "number" then return rMapID, rX, rY, "quest_ui_map_ignore_waypoints" end

        mapID = SafeGetQuestUiMapID(questID)
        rMapID, rX, rY = FindQuestDestinationOnMap(mapID, questID, C_QuestLog.GetQuestsOnMap)
        if type(rMapID) == "number" then return rMapID, rX, rY, "quest_ui_map" end
    end

    if type(C_TaskQuest) == "table" and type(C_TaskQuest.GetQuestZoneID) == "function" then
        local ok, taskMapID = pcall(C_TaskQuest.GetQuestZoneID, questID)
        taskMapID = ok and taskMapID or nil
        local rMapID, rX, rY = FindTaskQuestDestinationOnMap(taskMapID, questID)
        if type(rMapID) == "number" then return rMapID, rX, rY, "task_zone" end
    end

    if type(C_QuestLog) == "table" and type(C_QuestLog.GetNextWaypoint) == "function" then
        local mapID, x, y = C_QuestLog.GetNextWaypoint(questID)
        if type(mapID) == "number" and type(x) == "number" and type(y) == "number" then
            return mapID, x, y, "next_waypoint_fallback"
        end
    end

    local data = NS.Internal.QuestieData
    if data then return data.ResolveDestination(questID) end
    return nil
end

local function ResolveQuestTitle(questID)
    local sharedTitle = type(NS.ResolveQuestTitle) == "function" and NS.ResolveQuestTitle(questID) or nil
    if type(sharedTitle) == "string" and sharedTitle ~= "" then return sharedTitle end

    local title = type(C_QuestLog) == "table" and type(C_QuestLog.GetTitleForQuestID) == "function"
        and C_QuestLog.GetTitleForQuestID(questID)
        or nil
    if type(title) == "string" and title ~= "" then return title end
    title = type(C_TaskQuest) == "table" and type(C_TaskQuest.GetQuestInfoByQuestID) == "function"
        and C_TaskQuest.GetQuestInfoByQuestID(questID)
        or nil
    if type(title) == "string" and title ~= "" then return title end
    return "Quest " .. tostring(questID)
end

local function ResolveQuestTakeoverTitle(questID, fallbackTitle)
    if type(NS.ResolveQuestActionTitle) == "function" then
        local title = NS.ResolveQuestActionTitle(questID, fallbackTitle)
        if type(title) == "string" and title ~= "" then
            return title
        end
    end
    return fallbackTitle or ResolveQuestTitle(questID)
end

-- ============================================================
-- Quest destination identification
-- ============================================================

local function GetQuestIDForQuestBackedManual(destination)
    if type(destination) ~= "table" or destination.type ~= "manual" then return nil end
    local identity = type(destination.identity) == "table" and destination.identity or nil
    if type(identity) == "table" and identity.kind == "quest" then
        return NormalizeQuestID(identity.questID or destination.manualQuestID)
    end
    local manualQuestID = NormalizeQuestID(destination.manualQuestID)
    if manualQuestID then
        return manualQuestID
    end
end

local function GetQuestTakeoverSource(destination)
    if GetQuestIDForQuestBackedManual(destination) == nil then return nil end
    local identity = type(destination) == "table" and type(destination.identity) == "table" and destination.identity or
        nil
    local source = type(identity) == "table" and identity.questSource or nil
    return NormalizeQuestTakeoverSource(source)
end

local function GetQuestBackedManualSourceAddon(destination)
    if type(destination) ~= "table" then return nil end
    local sourceAddon = type(destination.sourceAddon) == "string" and destination.sourceAddon or nil
    if sourceAddon and sourceAddon ~= "" then return sourceAddon end
    local meta = type(destination.meta) == "table" and destination.meta or nil
    sourceAddon = type(meta) == "table" and type(meta.sourceAddon) == "string" and meta.sourceAddon or nil
    if sourceAddon and sourceAddon ~= "" then return sourceAddon end
end

local function GetQuestBackedManualResolutionSource(destination)
    if type(destination) ~= "table" then return nil end
    local identity = type(destination.identity) == "table" and destination.identity or nil
    local resolutionSource = type(identity) == "table" and identity.questResolutionSource or nil
    if type(resolutionSource) == "string" and resolutionSource ~= "" then return resolutionSource end

    local meta = type(destination.meta) == "table" and destination.meta or nil
    local metaIdentity = type(meta) == "table" and type(meta.identity) == "table" and meta.identity or nil
    resolutionSource = type(metaIdentity) == "table" and metaIdentity.questResolutionSource or nil
    if type(resolutionSource) == "string" and resolutionSource ~= "" then return resolutionSource end
end

local function GetQuestBackedManualPreferredMapID(destination)
    if type(destination) ~= "table" then return nil end
    local identity = type(destination.identity) == "table" and destination.identity or nil
    if type(identity) == "table" and type(identity.mapID) == "number" and identity.mapID > 0 then
        return identity.mapID
    end
    if type(destination.mapID) == "number" and destination.mapID > 0 then
        return destination.mapID
    end
end

local function GetActiveQuestBackedManual()
    local destination = GetActiveManualDestination and GetActiveManualDestination() or nil
    local questID = GetQuestIDForQuestBackedManual(destination)
    if not questID then return nil, nil, nil end
    return destination, questID, GetQuestTakeoverSource(destination)
end

-- ============================================================
-- State checks
-- ============================================================

local function IsCurrentGuideStepQuest(questID)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID then return false end
    local route = NS.GetActiveGuideRouteState and NS.GetActiveGuideRouteState()
    if route and route.semanticQuestID == normalizedQuestID then return true end
    local provider = NS.GetActiveGuideProvider and NS.GetActiveGuideProvider()
    if provider and provider ~= "zygor" then return false end
    local Z = NS.ZGV()
    local step = type(Z) == "table" and Z.CurrentStep or nil
    if type(step) ~= "table" or type(step.goals) ~= "table" then return false end
    for _, goal in ipairs(step.goals) do
        if type(goal) == "table" then
            local gqid = tonumber(goal.questid or 0) or nil
            if not gqid then
                local q = goal.quest
                if type(q) == "table" then
                    gqid = tonumber(q.id or q.questid or 0) or nil
                end
            end
            if gqid and gqid > 0 and gqid == normalizedQuestID then return true end
        end
    end
    return false
end

local function IsQuestStillActive(questID)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID or type(C_QuestLog) ~= "table" then return false end
    if type(C_QuestLog.IsOnQuest) == "function" then
        local ok, isOnQuest = pcall(C_QuestLog.IsOnQuest, normalizedQuestID)
        if ok then return isOnQuest == true end
    end
    if type(C_QuestLog.GetLogIndexForQuestID) == "function" then
        local ok, logIndex = pcall(C_QuestLog.GetLogIndexForQuestID, normalizedQuestID)
        if ok and type(logIndex) == "number" then return logIndex > 0 end
    end
    return false
end

local function IsTaskQuestResolutionSource(resolutionSource)
    return type(resolutionSource) == "string"
        and TASK_QUEST_RESOLUTION_SOURCES[resolutionSource] == true
        or false
end

local function IsQuestFlaggedCompleted(questID)
    if type(C_QuestLog) ~= "table" or type(C_QuestLog.IsQuestFlaggedCompleted) ~= "function" then
        return false
    end
    local ok, completed = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
    return ok and completed == true or false
end

local function GetTaskQuestProgress(questID)
    if type(C_TaskQuest) ~= "table" or type(C_TaskQuest.GetQuestProgressBarInfo) ~= "function" then
        return nil
    end
    local ok, progress = pcall(C_TaskQuest.GetQuestProgressBarInfo, questID)
    if ok and type(progress) == "number" then
        return progress
    end
end

local function GetTaskQuestTimeLeftSeconds(questID)
    if type(C_TaskQuest) ~= "table" or type(C_TaskQuest.GetQuestTimeLeftSeconds) ~= "function" then
        return nil
    end
    local ok, seconds = pcall(C_TaskQuest.GetQuestTimeLeftSeconds, questID)
    if ok and type(seconds) == "number" then
        return seconds
    end
end

local function GetTaskQuestTerminalClearReason(questID)
    if IsQuestFlaggedCompleted(questID) then
        return "task_completed"
    end

    local progress = GetTaskQuestProgress(questID)
    if type(progress) == "number" and progress >= 100 then
        return "task_completed"
    end

    local seconds = GetTaskQuestTimeLeftSeconds(questID)
    if type(seconds) == "number" and seconds <= 0 then
        return "task_expired"
    end
end

local function IsSuperTrackedQuestAutoClearEnabled()
    return type(NS.IsSuperTrackedQuestAutoClearEnabled) == "function"
        and NS.IsSuperTrackedQuestAutoClearEnabled()
        or false
end

local function IsQuestBackedManualArrivalAutoClearEnabled(destination)
    if GetQuestIDForQuestBackedManual(destination) == nil then return false end
    local source = GetQuestTakeoverSource(destination)
    return (source == QUEST_TAKEOVER_SOURCE_SUPERTRACK or source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER)
        and IsSuperTrackedQuestAutoClearEnabled()
end

local function IsTrackedQuestAutoRouteEnabled()
    return type(NS.IsTrackedQuestAutoRouteEnabled) == "function"
        and NS.IsTrackedQuestAutoRouteEnabled()
        or false
end

local function IsUntrackedQuestAutoClearEnabled()
    if type(NS.IsUntrackedQuestAutoClearEnabled) ~= "function" then
        return true
    end
    return NS.IsUntrackedQuestAutoClearEnabled() == true
end

-- ============================================================
-- Supertrack getters
-- ============================================================

local function GetCurrentSuperTrackedQuestID()
    if type(C_SuperTrack) ~= "table" or type(C_SuperTrack.GetSuperTrackedQuestID) ~= "function" then
        return nil
    end
    return NormalizeQuestID(C_SuperTrack.GetSuperTrackedQuestID())
end

local function GetCurrentSuperTrackedMapPinID(expectedPinType)
    if type(C_SuperTrack) ~= "table" or type(C_SuperTrack.GetSuperTrackedMapPin) ~= "function" then
        return nil
    end
    local pinType, pinID = C_SuperTrack.GetSuperTrackedMapPin()
    if pinType == expectedPinType and type(pinID) == "number" and pinID > 0 then
        return pinID
    end
end

local function GetCurrentSuperTrackedQuestOfferID()
    return NormalizeQuestID(GetCurrentSuperTrackedMapPinID(GetQuestOfferMapPinType()))
end

local function IsQuestWatched(questID)
    if type(C_QuestLog) ~= "table" or type(C_QuestLog.GetQuestWatchType) ~= "function" then
        return nil
    end
    local ok, watchType = pcall(C_QuestLog.GetQuestWatchType, questID)
    if ok then return watchType ~= nil end
    return nil
end

-- ============================================================
-- Destination metadata
-- ============================================================

local function BuildQuestTakeoverMeta(questID, destMapID, destX, destY, takeoverSource, sourceAddon, resolutionSource,
                                      backendOverride)
    local normalizedSource = NormalizeQuestTakeoverSource(takeoverSource)
    return NS.BuildRouteMeta(NS.BuildQuestIdentity(questID, destMapID, destX, destY, {
        questSource = normalizedSource,
        questResolutionSource = type(resolutionSource) == "string" and resolutionSource or nil,
        sig = type(Signature) == "function" and Signature(destMapID, destX, destY) or nil,
    }), {
        manualQuestID = questID,
        sourceAddon = sourceAddon,
        backendOverride = backendOverride,
    })
end

-- ============================================================
-- Retry and adoption
-- ============================================================

local function CancelQuestAdoptionRetry(questID, source)
    local retry = quest.adoptionRetry
    if retry and (not questID or retry.questID == questID) and (not source or retry.source == source) then
        quest.adoptionRetry = nil
    end
end

-- Compare route intent, not its current carrier leg or publication source.
-- A pending replacement owns the decision even while the old queue is saved.
local function SameQuestRoute(record, questID, mapID, x, y, preferred)
    if type(record) ~= "table" then return false end
    local identity = record.identity
    local ownedQuest
    if type(identity) == "table" and identity.kind == "quest" then
        ownedQuest = identity.questID
    elseif record.type == "manual" then
        ownedQuest = record.manualQuestID
    else
        ownedQuest = record.semanticQuestID
    end
    if ownedQuest ~= questID then return false end
    local planning = NS.GetRoutePlanningStatus(record)
    local requested = record.backendOverride or planning and planning.preferred or NS.GetSelectedBackendID()
    if requested ~= preferred then return false end
    local map, px, py = NS.RoutePlanningCore.GetDestination(record)
    local wanted = GetWaypointSignature(mapID, x, y)
    return wanted ~= nil and wanted == GetWaypointSignature(map, px, py)
end

function M.IsQuestRouteCurrent(questID, backendOverride)
    questID = NormalizeQuestID(questID)
    if not questID or not NS.IsRoutingEnabled() then return false end
    local mapID, x, y = ResolveQuestDestination(questID, nil, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
    if not mapID then return false end
    local record = state.routing.pendingManualAuthority or NS.RoutePlanningCore.GetActiveRecord()
    return SameQuestRoute(record, questID, mapID, x, y, backendOverride or NS.GetSelectedBackendID())
end

local function AdoptQuestAsManual(questID, takeoverSource, explicit, preferredMapID, sourceAddon, backendOverride,
                                  resolvedDestination)
    local desiredQuestID = NormalizeQuestID(questID)
    if not desiredQuestID then return false, "invalid_quest" end
    if not (state.init and state.init.playerLoggedIn) then return false, "not_ready" end
    if type(NS.IsRoutingEnabled) ~= "function" or not NS.IsRoutingEnabled() then
        return false, "routing_disabled"
    end
    if not explicit and UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then
        return false, "corpse_priority"
    end

    local desiredSource = NormalizeQuestTakeoverSource(takeoverSource)
    local pending = state.routing.pendingManualAuthority
    local destMapID, destX, destY, resolutionSource, resolvedTitle
    if resolvedDestination then
        destMapID, destX, destY = resolvedDestination.mapID, resolvedDestination.x, resolvedDestination.y
        resolutionSource, resolvedTitle = resolvedDestination.source, resolvedDestination.title
    else
        destMapID, destX, destY, resolutionSource, resolvedTitle =
            ResolveQuestDestination(desiredQuestID, preferredMapID, desiredSource)
    end
    if not (type(destMapID) == "number" and type(destX) == "number" and type(destY) == "number") then
        return false, "unresolved"
    end

    if not explicit and pending and SameQuestRoute(pending, desiredQuestID, destMapID, destX, destY,
            backendOverride or pending.backendOverride or NS.GetSelectedBackendID()) then
        return false, "already_current"
    end

    local isExplicit = explicit == true
    local baseTitle = type(resolvedTitle) == "string" and resolvedTitle ~= "" and resolvedTitle
        or ResolveQuestTitle(desiredQuestID)
    local title = ResolveQuestTakeoverTitle(desiredQuestID, baseTitle)
    local destination, activeQuestID, activeSource = GetActiveQuestBackedManual()
    if not pending and destination and activeQuestID == desiredQuestID then
        local activeBackendOverride = NS.GetRouteBackendOverride(destination.meta)
        if not isExplicit and not backendOverride then backendOverride = activeBackendOverride end
        local activeMapID, activeX, activeY = ReadWaypointCoords(destination)
        local activeTitle = type(destination) == "table" and destination.title or nil
        if GetWaypointSignature(activeMapID, activeX, activeY) == GetWaypointSignature(destMapID, destX, destY)
            and activeTitle == title
            and activeSource == desiredSource
            and activeBackendOverride == backendOverride
        then
            return false, "already_current"
        end
    end

    local accepted = NS.RequestManualRoute(
        destMapID, destX, destY, title,
        BuildQuestTakeoverMeta(desiredQuestID, destMapID, destX, destY, desiredSource, sourceAddon, resolutionSource,
            backendOverride),
        isExplicit and { clickContext = { source = desiredSource, explicit = true } } or { automaticQuestRoute = true }
    )
    if not accepted then return false, "route_rejected" end
    NS.Log(
        "Quest takeover route",
        tostring(desiredQuestID), tostring(destMapID), tostring(destX), tostring(destY),
        tostring(resolutionSource), tostring(desiredSource)
    )
    return true, "routed"
end

local function ShouldRetryQuestAdoption(questID, takeoverSource)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID then return false end
    if not (state.init and state.init.playerLoggedIn) then return false end
    if type(NS.IsRoutingEnabled) ~= "function" or not NS.IsRoutingEnabled() then return false end

    local desiredSource = NormalizeQuestTakeoverSource(takeoverSource)
    if desiredSource == QUEST_TAKEOVER_SOURCE_WATCH then
        if not IsTrackedQuestAutoRouteEnabled() or not IsQuestStillActive(normalizedQuestID) then
            return false
        end
        local watched = IsQuestWatched(normalizedQuestID)
        if watched == false then return false end
        return true
    end
    if desiredSource == QUEST_TAKEOVER_SOURCE_QUEST_OFFER then
        return GetCurrentSuperTrackedQuestOfferID() == normalizedQuestID
    end
    return GetCurrentSuperTrackedQuestID() == normalizedQuestID
end

local function ScheduleQuestAdoptionRetry(questID, takeoverSource, attempt, explicit, preferredMapID)
    local normalizedQuestID = NormalizeQuestID(questID)
    local desiredSource = NormalizeQuestTakeoverSource(takeoverSource)
    local nextAttempt = type(attempt) == "number" and attempt or 1
    local isExplicit = explicit == true

    if nextAttempt > QUEST_TAKEOVER_ADOPTION_RETRY_MAX_ATTEMPTS then return false end
    if not ShouldRetryQuestAdoption(normalizedQuestID, desiredSource) then return false end

    local retry = { questID = normalizedQuestID, source = desiredSource }
    local pendingAtRequest = state.routing.pendingManualAuthority
    local activeAtRequest = GetActiveManualDestination()
    quest.adoptionRetry = retry

    NS.After(QUEST_TAKEOVER_ADOPTION_RETRY_DELAY_SECONDS, function()
        if quest.adoptionRetry ~= retry then return end
        quest.adoptionRetry = nil
        local pending, active = state.routing.pendingManualAuthority, GetActiveManualDestination()
        if (pending and (pending ~= pendingAtRequest or not pending._automaticQuestRoute))
            or (active and active ~= activeAtRequest) then
            return
        end
        if not ShouldRetryQuestAdoption(normalizedQuestID, desiredSource) then return end

        local adopted, reason = AdoptQuestAsManual(normalizedQuestID, desiredSource, isExplicit, preferredMapID)
        if adopted or reason ~= "unresolved" then return end

        ScheduleQuestAdoptionRetry(normalizedQuestID, desiredSource, nextAttempt + 1, isExplicit, preferredMapID)
    end)

    return true
end

-- ============================================================
-- Clear helpers
-- ============================================================

local function RetireQuestRoute(destination, questID, clearReason, queueItemAlreadyRemoved)
    if not destination or destination ~= GetActiveManualDestination() then return false end
    NS.Log("Quest takeover clear", tostring(questID), clearReason)
    return NS.ClearManualRoute(clearReason, {
        preservePendingManualRoute = true,
        retireQueueItem = not queueItemAlreadyRemoved,
        queueFollowup = not queueItemAlreadyRemoved,
    })
end

local function ClearQuestOfferBackedManual(clearReason)
    local destination, questID, source = GetActiveQuestBackedManual()
    if not destination or source ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER then return false end
    return RetireQuestRoute(destination, questID, clearReason)
end

local function IsNativeSupertrackRoute(record, questID)
    local identity = record and record.identity
    return identity and identity.kind == "quest" and identity.questID == questID
        and identity.questSource == QUEST_TAKEOVER_SOURCE_SUPERTRACK and not GetQuestBackedManualSourceAddon(record)
end

local function RetireClearedSupertrack(questID)
    if not questID then return false end
    NS.ClearPendingGuideTakeover("quest", questID)
    CancelQuestAdoptionRetry(questID, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
    local active = GetActiveManualDestination()
    local pending = state.routing.pendingManualAuthority
    local cancelled = IsNativeSupertrackRoute(pending, questID) and pending._automaticQuestRoute
        and NS.CancelPendingManualRoute("quest_focus_cleared")
    if IsNativeSupertrackRoute(active, questID) and RetireQuestRoute(active, questID, "system") then return true end
    if cancelled then NS.RecomputeCarrier() end
    return cancelled == true
end

local function ClearSuperTrackedQuestIfCurrent(questID)
    if type(C_SuperTrack) ~= "table"
        or type(C_SuperTrack.GetSuperTrackedQuestID) ~= "function"
        or type(C_SuperTrack.SetSuperTrackedQuestID) ~= "function"
    then
        return
    end
    if NormalizeQuestID(C_SuperTrack.GetSuperTrackedQuestID()) ~= questID then return end
    NS.After(0, function()
        if NormalizeQuestID(C_SuperTrack.GetSuperTrackedQuestID()) == questID then
            if type(NS.WithInternalSuperTrackMutation) == "function" then
                NS.WithInternalSuperTrackMutation(C_SuperTrack.SetSuperTrackedQuestID, 0)
            else
                C_SuperTrack.SetSuperTrackedQuestID(0)
            end
        end
    end)
end

local function ClearSuperTrackedQuestOfferIfCurrent(questID)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID
        or type(C_SuperTrack) ~= "table"
        or type(C_SuperTrack.GetSuperTrackedMapPin) ~= "function"
        or type(C_SuperTrack.ClearSuperTrackedMapPin) ~= "function"
    then
        return
    end
    NS.After(0, function()
        if GetCurrentSuperTrackedQuestOfferID() == normalizedQuestID then
            if type(NS.WithInternalSuperTrackMutation) == "function" then
                NS.WithInternalSuperTrackMutation(C_SuperTrack.ClearSuperTrackedMapPin)
            else
                C_SuperTrack.ClearSuperTrackedMapPin()
            end
        end
    end)
end

-- ============================================================
-- Handlers
-- ============================================================

local function HandleSuperTrackedQuestIDChanged(questID, internal)
    local oldQuestID = quest.superTrackedQuestID
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID then
        -- The post-hook can run after another addon has already taken focus.
        local currentQuestID = GetCurrentSuperTrackedQuestID()
        quest.superTrackedQuestID = currentQuestID
        if internal or currentQuestID then return false end
        return RetireClearedSupertrack(oldQuestID)
    end
    quest.superTrackedQuestID = normalizedQuestID
    if internal then return false end

    local routing = state.routing
    local current = routing.pendingManualAuthority or routing.manualAuthority
    local identity = current and current.identity
    if identity and identity.questSource == QUEST_TAKEOVER_SOURCE_SUPERTRACK and identity.questID == questID
        and current.backendOverride == "mapzeroth" then
        return false
    end
    local explicit, source = NS.IsExplicitUserSupertrack()
    if source == "daylight_campaign" and current then return false end
    if explicit then
        local worldQuestTabContext = type(NS.GetWorldQuestTabQuestContext) == "function"
            and NS.GetWorldQuestTabQuestContext(normalizedQuestID)
            or nil
        local addonContext = worldQuestTabContext
            or (type(NS.GetGenericAddonBlizzardTakeoverContext) == "function"
                and NS.GetGenericAddonBlizzardTakeoverContext("supertrack"))
            or nil
        return NS.BeginPendingGuideTakeover({
            kind = "quest",
            questID = normalizedQuestID,
            preferredMapID = type(addonContext) == "table" and addonContext.mapID or nil,
            sourceAddon = type(addonContext) == "table" and addonContext.sourceAddon or nil,
        })
    end
    NS.ClearPendingGuideTakeover()
    if not IsTrackedQuestAutoRouteEnabled() then return false end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible"
        and IsCurrentGuideStepQuest(normalizedQuestID)
    then
        return false
    end
    local adopted, reason = AdoptQuestAsManual(normalizedQuestID, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
    if adopted then
        CancelQuestAdoptionRetry(); return true
    end
    if reason == "unresolved" then
        ScheduleQuestAdoptionRetry(normalizedQuestID, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
    end
    return false
end

local function HandleQuestOfferMapPinChanged(pinID, preferredMapID, explicit)
    local questID = NormalizeQuestID(pinID)
    if not questID then
        NS.ClearPendingGuideTakeover()
        CancelQuestAdoptionRetry()
        return false
    end
    if not explicit then NS.ClearPendingGuideTakeover() end
    if not explicit and not IsTrackedQuestAutoRouteEnabled() then return false end
    if explicit then
        return NS.BeginPendingGuideTakeover({
            kind = "quest_offer",
            questID = questID,
            preferredMapID = preferredMapID,
        })
    end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible" then
        return false
    end
    local adopted, reason = AdoptQuestAsManual(questID, QUEST_TAKEOVER_SOURCE_QUEST_OFFER, explicit, preferredMapID)
    if adopted then
        CancelQuestAdoptionRetry(); return true
    end
    if reason == "unresolved" then
        ScheduleQuestAdoptionRetry(questID, QUEST_TAKEOVER_SOURCE_QUEST_OFFER, nil, explicit, preferredMapID)
    end
    return false
end

local function HandleQuestWatchAdded(questID)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID or not IsTrackedQuestAutoRouteEnabled() then return false end
    if not IsQuestStillActive(normalizedQuestID) then return false end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible"
        and IsCurrentGuideStepQuest(normalizedQuestID)
    then
        return false
    end
    local adopted, reason = AdoptQuestAsManual(normalizedQuestID, QUEST_TAKEOVER_SOURCE_WATCH)
    if adopted then
        CancelQuestAdoptionRetry(); return true
    end
    if reason == "unresolved" then
        ScheduleQuestAdoptionRetry(normalizedQuestID, QUEST_TAKEOVER_SOURCE_WATCH)
    end
    return false
end

function M.RouteQuestExplicitly(questID, backendOverride)
    local adopted, reason = AdoptQuestAsManual(questID, QUEST_TAKEOVER_SOURCE_WATCH, true, nil, nil, backendOverride)
    if adopted or reason == "already_current" then
        NS.ClearPendingGuideTakeover()
        CancelQuestAdoptionRetry()
        return true
    end
    if reason == "unresolved" then
        NS.Msg("Could not find a destination for that quest.")
    elseif reason ~= "routing_disabled" then
        NS.Msg("Could not start a route to that quest.")
    end
    return false
end

function M.RouteFollowedQuest(questID, backendOverride, confirmed)
    questID = NormalizeQuestID(questID)
    if not questID or questID ~= GetCurrentSuperTrackedQuestID()
        or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (NS.IsInternalSuperTrackMutation and NS.IsInternalSuperTrackMutation()) then
        return false
    end
    if M.IsQuestRouteCurrent(questID, backendOverride) then return true end
    if not confirmed and GetGuideVisibilityState and GetGuideVisibilityState() == "visible"
        and IsCurrentGuideStepQuest(questID) then
        return false
    end

    local adopted, reason = AdoptQuestAsManual(questID, QUEST_TAKEOVER_SOURCE_SUPERTRACK, false, nil, nil,
        backendOverride)
    if adopted or reason == "already_current" then
        NS.ClearPendingGuideTakeover()
        CancelQuestAdoptionRetry()
        return true
    end
    if confirmed and reason == "unresolved" then NS.Msg("Could not find a destination for that quest.") end
    return false
end

local function HandleQuestWatchRemoved(questID)
    local normalizedQuestID = NormalizeQuestID(questID)
    if not normalizedQuestID or IsQuestWatched(normalizedQuestID) then return false end
    CancelQuestAdoptionRetry(normalizedQuestID, QUEST_TAKEOVER_SOURCE_WATCH)
    if not IsUntrackedQuestAutoClearEnabled() then return false end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible"
        and IsCurrentGuideStepQuest(normalizedQuestID)
    then
        return false
    end

    local activeDestination, activeQuestID = GetActiveQuestBackedManual()
    local pending = state.routing.pendingManualAuthority
    -- Leave the old active stop for normal queue follow-up when there is no replacement.
    local preserveActiveStop = not pending and activeQuestID == normalizedQuestID
    local removedQueued = type(NS.RemoveQuestBackedManualQueueItems) == "function"
        and NS.RemoveQuestBackedManualQueueItems(normalizedQuestID, {
            skipQueueID = preserveActiveStop and activeDestination.queueID or nil,
            skipQueueItemIndex = preserveActiveStop and activeDestination.queueItemIndex or nil,
        })
        or false

    local cancelled
    if pending and state.routing.pendingManualAuthority == pending
        and GetQuestIDForQuestBackedManual(pending) == normalizedQuestID
        and pending._automaticQuestRoute
        and GetQuestTakeoverSource(pending) ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER
    then
        cancelled = NS.CancelPendingManualRoute("quest_untracked")
    end
    if activeQuestID == normalizedQuestID
        and RetireQuestRoute(activeDestination, activeQuestID, "explicit", pending ~= nil) then
        return true
    end
    if cancelled then NS.RecomputeCarrier() end
    return removedQueued or cancelled == true
end

local function RefreshActiveQuestBackedManual(destination, activeQuestID, activeSource, eventName)
    if activeSource ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER and eventName == "QUEST_TURNED_IN" then
        return RetireQuestRoute(destination, activeQuestID, "quest_turned_in")
    end

    local preferredMapID = GetQuestBackedManualPreferredMapID(destination)
    local sourceAddon = GetQuestBackedManualSourceAddon(destination)
    local isExternalQuestPin = sourceAddon ~= nil
    local isActiveQuest = IsQuestStillActive(activeQuestID)
    local storedResolutionSource = GetQuestBackedManualResolutionSource(destination)
    local destMapID, destX, destY, resolutionSource, resolvedTitle =
        ResolveQuestDestination(activeQuestID, preferredMapID, activeSource)
    local hasResolvedDestination = type(destMapID) == "number"
        and type(destX) == "number"
        and type(destY) == "number"
    local isTaskQuestDestination = hasResolvedDestination and IsTaskQuestResolutionSource(resolutionSource)
    local isTaskQuestBackedManual = isTaskQuestDestination or IsTaskQuestResolutionSource(storedResolutionSource)

    if isTaskQuestBackedManual then
        local terminalClearReason = GetTaskQuestTerminalClearReason(activeQuestID)
        if terminalClearReason then
            return RetireQuestRoute(destination, activeQuestID, terminalClearReason)
        end
    end

    if activeSource ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER
        and eventName == "QUEST_REMOVED"
        and not isExternalQuestPin
        and not isTaskQuestBackedManual
    then
        return RetireQuestRoute(destination, activeQuestID, "quest_removed")
    end

    if activeSource == QUEST_TAKEOVER_SOURCE_WATCH and not isActiveQuest and not isTaskQuestBackedManual then
        return RetireQuestRoute(destination, activeQuestID, "quest_missing")
    end

    if activeSource ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER
        and not isExternalQuestPin
        and not isActiveQuest
        and not isTaskQuestBackedManual
    then
        return RetireQuestRoute(destination, activeQuestID, "quest_missing")
    end

    if not hasResolvedDestination then
        if activeSource ~= QUEST_TAKEOVER_SOURCE_QUEST_OFFER then
            if eventName == "QUEST_REMOVED" and not isTaskQuestBackedManual then
                return RetireQuestRoute(destination, activeQuestID, "quest_removed")
            end
            if not isExternalQuestPin and not isTaskQuestBackedManual then
                return RetireQuestRoute(destination, activeQuestID, "quest_unresolved")
            end
        end
        return false
    end

    if state.routing.pendingManualAuthority or destination ~= GetActiveManualDestination() then return false end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible"
        and IsCurrentGuideStepQuest(activeQuestID)
    then
        return false
    end
    return AdoptQuestAsManual(activeQuestID, activeSource, false, preferredMapID, sourceAddon, nil, {
        mapID = destMapID, x = destX, y = destY, source = resolutionSource, title = resolvedTitle,
    })
end

local function ScheduleActiveQuestBackedManualRefresh(eventName, eventQuestID)
    local destination, activeQuestID, activeSource = GetActiveQuestBackedManual()
    local normalizedEventQuestID = NormalizeQuestID(eventQuestID)
    if not destination or (normalizedEventQuestID and normalizedEventQuestID ~= activeQuestID) then return end
    -- A placed external pin already has an exact destination from the user.
    if destination.questContext and destination.identity and destination.identity.kind == "external_tomtom" then return end
    local scheduled = quest.refresh
    if scheduled and scheduled.destination == destination then
        if eventName == "QUEST_TURNED_IN" or (eventName == "QUEST_REMOVED" and scheduled.event ~= "QUEST_TURNED_IN") then
            scheduled.event = eventName
        end
        return
    end

    scheduled = { destination = destination, event = eventName }
    quest.refresh = scheduled
    NS.After(QUEST_TAKEOVER_REFRESH_DELAY_SECONDS, function()
        if quest.refresh ~= scheduled then return end
        quest.refresh = nil
        if GetActiveManualDestination() ~= destination then return end
        NS.SafeCall(RefreshActiveQuestBackedManual, destination, activeQuestID, activeSource, scheduled.event)
    end)
end

-- ============================================================
-- Public takeover handlers
-- ============================================================

function NS.IsCurrentGuideStepQuest(questID)
    return IsCurrentGuideStepQuest(questID)
end

function NS.GetQuestIDForQuestBackedManualDestination(destination)
    return GetQuestIDForQuestBackedManual(destination)
end

function NS.IsQuestBackedManualArrivalAutoClearEnabled(destination)
    return IsQuestBackedManualArrivalAutoClearEnabled(destination)
end

function NS.HandleRemovedBlizzardQuestDestination(destination, clearReason)
    local questID = GetQuestIDForQuestBackedManual(destination)
    if not questID then return false end
    if clearReason == "explicit" then
        local source = GetQuestTakeoverSource(destination)
        if source == QUEST_TAKEOVER_SOURCE_SUPERTRACK then
            ClearSuperTrackedQuestIfCurrent(questID)
        elseif source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER then
            ClearSuperTrackedQuestOfferIfCurrent(questID)
        end
    end
    return true
end

function NS.SeedSuperTrackedQuest()
    quest.superTrackedQuestID = GetCurrentSuperTrackedQuestID()
    return quest.superTrackedQuestID
end

function NS.SyncSuperTrackedQuestToManual()
    local questID = NS.SeedSuperTrackedQuest()
    if not IsTrackedQuestAutoRouteEnabled() then return false end
    if GetGuideVisibilityState and GetGuideVisibilityState() == "visible" then
        if not questID or IsCurrentGuideStepQuest(questID) then return false end
    end

    if questID then
        local adopted, reason = AdoptQuestAsManual(questID, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
        if adopted then
            CancelQuestAdoptionRetry(); return true
        end
        if reason == "unresolved" then
            ScheduleQuestAdoptionRetry(questID, QUEST_TAKEOVER_SOURCE_SUPERTRACK)
        end
        return false
    end

    local pending = state.routing.pendingManualAuthority
    local _, activeQuestID = GetActiveQuestBackedManual()
    return RetireClearedSupertrack(activeQuestID or GetQuestIDForQuestBackedManual(pending))
end

function NS.ScheduleActiveQuestBackedManualRefresh(eventName, eventQuestID)
    return ScheduleActiveQuestBackedManualRefresh(eventName, eventQuestID)
end

function NS.HandleSuperTrackedQuestIDChanged(questID, internal)
    return HandleSuperTrackedQuestIDChanged(questID, internal)
end

function NS.HandleQuestWatchAdded(questID)
    return HandleQuestWatchAdded(questID)
end

function NS.HandleQuestWatchRemoved(questID)
    return HandleQuestWatchRemoved(questID)
end

function NS.GetManualDestinationPersistenceIdentity(destination)
    if type(destination) ~= "table" or destination.type ~= "manual" then return nil end

    local identity = type(destination.identity) == "table" and destination.identity or nil
    if type(NS.ValidateRouteIdentity) == "function" and not NS.ValidateRouteIdentity(identity) then
        return nil
    end
    if type(identity) ~= "table" then return nil end

    if identity.kind == "quest" then
        local questID = NormalizeQuestID(identity.questID or destination.manualQuestID)
        if not questID then return nil end
        local source = NormalizeQuestTakeoverSource(identity.questSource)
        return {
            kind = source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER and "quest_offer" or "quest",
            questID = questID,
            questSource = source,
            questMapID = identity.mapID,
            questX = identity.x,
            questY = identity.y,
            mapPinKind = source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER and "quest_offer" or nil,
            mapPinType = source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER and GetQuestOfferMapPinType() or nil,
            mapPinID = source == QUEST_TAKEOVER_SOURCE_QUEST_OFFER and questID or nil,
        }
    end

    if identity.kind == "map_pin" then
        local mapPinInfo = type(destination.mapPinInfo) == "table" and destination.mapPinInfo or nil
        local kind = mapPinInfo and mapPinInfo.kind or identity.mapPinKind
        local atlas = mapPinInfo and mapPinInfo.atlas or identity.atlas
        return {
            kind = kind,
            mapPinKind = kind,
            mapPinType = mapPinInfo and mapPinInfo.mapPinType or identity.mapPinType,
            mapPinID = mapPinInfo and mapPinInfo.mapPinID or identity.mapPinID,
            icon = type(atlas) == "string" and {
                kind = "atlas",
                value = atlas,
                key = kind,
            } or nil,
        }
    end

    if identity.kind == "vignette" then
        local mapPinInfo = type(destination.mapPinInfo) == "table" and destination.mapPinInfo or nil
        local atlas = mapPinInfo and mapPinInfo.atlas or nil
        return {
            kind = BLIZZARD_VIGNETTE_KIND,
            vignetteGUID = identity.guid,
            vignetteID = identity.vignetteID,
            vignetteType = identity.vignetteType,
            searchKind = destination.searchKind,
            icon = type(atlas) == "string" and {
                kind = "atlas",
                value = atlas,
                key = BLIZZARD_VIGNETTE_KIND,
            } or nil,
        }
    end
end

-- ============================================================
-- Pin type registration
-- ============================================================

M.BlizzardKinds["quest"] = {
    onChanged = nil, -- adopted via SetSuperTrackedQuestID hook NS.HandleSuperTrackedQuestIDChanged
    resolvePending = function(pending)
        local mapID, x, y = ResolveQuestDestination(
            pending.questID,
            pending.preferredMapID,
            QUEST_TAKEOVER_SOURCE_SUPERTRACK
        )
        return mapID, x, y, pending.questID
    end,
    commitPending = function(pending)
        local adopted, reason = AdoptQuestAsManual(
            pending.questID,
            QUEST_TAKEOVER_SOURCE_SUPERTRACK,
            true,
            pending.preferredMapID,
            pending.sourceAddon
        )
        if adopted then
            CancelQuestAdoptionRetry(); return true
        end
        if reason == "unresolved" then
            ScheduleQuestAdoptionRetry(
                pending.questID,
                QUEST_TAKEOVER_SOURCE_SUPERTRACK,
                nil,
                true,
                pending.preferredMapID
            )
        end
        return false
    end,
    clearOnMapPinCleared = function()
        CancelQuestAdoptionRetry()
        return false
    end,
    startupSync = NS.SyncSuperTrackedQuestToManual,
}

M.BlizzardKinds["quest_offer"] = {
    onChanged = HandleQuestOfferMapPinChanged,
    resolvePending = function(pending)
        local mapID, x, y = ResolveQuestDestination(
            pending.questID,
            pending.preferredMapID,
            QUEST_TAKEOVER_SOURCE_QUEST_OFFER
        )
        return mapID, x, y, pending.questID
    end,
    commitPending = function(pending)
        local adopted, reason = AdoptQuestAsManual(
            pending.questID, QUEST_TAKEOVER_SOURCE_QUEST_OFFER, true, pending.preferredMapID, pending.sourceAddon
        )
        if adopted then
            CancelQuestAdoptionRetry(); return true
        end
        if reason == "unresolved" then
            ScheduleQuestAdoptionRetry(
                pending.questID, QUEST_TAKEOVER_SOURCE_QUEST_OFFER, nil, true, pending.preferredMapID
            )
        end
        return false
    end,
    clearOnMapPinCleared = function()
        CancelQuestAdoptionRetry()
        return ClearQuestOfferBackedManual("explicit")
    end,
    startupSync = nil,
}
