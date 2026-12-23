-- ============================================================
-- Queue destinations and leg projections
-- ============================================================
--
-- Builds the queue window's destination and leg lists from the guide or manual
-- record that owns the route.

local NS = _G.AzerothWaypointNS
local state = NS.State
local Queue = NS.RouteQueueInternal
if type(Queue) ~= "table" then
    Queue = {}
    NS.RouteQueueInternal = Queue
end
function Queue.BuildProjectionEntryKey(queue, index, mapID, x, y, entryType)
    return table.concat({
        tostring(queue and queue.id or "-"),
        tostring(index or "-"),
        tostring(mapID or "-"),
        tostring(type(x) == "number" and string.format("%.5f", x) or "-"),
        tostring(type(y) == "number" and string.format("%.5f", y) or "-"),
        tostring(entryType or "-"),
    }, "\031", 1, 6)
end

function Queue.CopyGuidePresentationFields(entry, snapshot)
    if type(entry) ~= "table" or type(snapshot) ~= "table" then
        return
    end

    local title = Queue.TrimString(snapshot.mirrorTitle) or Queue.TrimString(snapshot.overlayTitle)
    if title then
        entry.title = title
    end

    entry.subtext = Queue.TrimString(snapshot.pinpointSubtext) or Queue.TrimString(snapshot.overlaySubtext)
    entry.semanticKind = Queue.TrimString(snapshot.semanticKind)
    entry.semanticQuestID = type(snapshot.semanticQuestID) == "number" and snapshot.semanticQuestID > 0
        and snapshot.semanticQuestID
        or nil
    entry.semanticTravelType = Queue.TrimString(snapshot.semanticTravelType)
    entry.iconHintKind = Queue.TrimString(snapshot.iconHintKind) or entry.semanticKind
    entry.iconHintQuestID = type(snapshot.iconHintQuestID) == "number" and snapshot.iconHintQuestID > 0
        and snapshot.iconHintQuestID
        or entry.semanticKind == "quest" and entry.semanticQuestID
        or nil
    entry.liveTravelType = Queue.TrimString(snapshot.liveTravelType)
    entry.guideProvider = Queue.TrimString(snapshot.guideProvider)
    entry.presentationContentSig = Queue.TrimString(snapshot.contentSig)
end

local guideSnapshots = setmetatable({}, { __mode = "k" })

function Queue.ResolveGuideFinalProjectionSnapshot(record)
    if type(record) ~= "table" then
        return nil
    end

    local target = type(record.target) == "table" and record.target or nil
    local mapID = type(record.mapID) == "number" and record.mapID or target and target.mapID
    local x = type(record.x) == "number" and record.x or target and target.x
    local y = type(record.y) == "number" and record.y or target and target.y
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end

    local provider = Queue.TrimString(record.guideProvider) or Queue.TrimString(target and target.guideProvider)
    if provider ~= "zygor" or type(NS.ResolveGuideContentSnapshot) ~= "function" then
        local targetSemanticQuestID = target and rawget(target, "semanticQuestID") or nil
        local targetIconHintQuestID = target and rawget(target, "iconHintQuestID") or nil
        local title = Queue.TrimString(record.title)
            or Queue.TrimString(target and target.title)
            or Queue.TrimString(record.rawTitle)
            or Queue.TrimString(target and target.rawTitle)
            or "Guide step"
        local subtext = Queue.TrimString(record.subtext) or Queue.TrimString(target and target.subtext)
        local common = NS.Internal.GuidePresentation
        if common then subtext = common.DestinationSubtext(subtext, x, y) end
        local semanticKind = Queue.TrimString(record.semanticKind) or Queue.TrimString(target and target.semanticKind)
        local semanticQuestID = type(record.semanticQuestID) == "number" and record.semanticQuestID
            or type(targetSemanticQuestID) == "number" and targetSemanticQuestID or nil
        local iconHintKind = Queue.TrimString(record.iconHintKind) or Queue.TrimString(target and target.iconHintKind)
        local iconHintQuestID = type(record.iconHintQuestID) == "number" and record.iconHintQuestID
            or type(targetIconHintQuestID) == "number" and targetIconHintQuestID or nil
        local snapshot = guideSnapshots[record]
        if snapshot and snapshot.mapID == mapID and snapshot.x == x and snapshot.y == y
            and snapshot.guideProvider == provider and snapshot.mirrorTitle == title and snapshot.overlaySubtext == subtext
            and snapshot.semanticKind == semanticKind and snapshot.semanticQuestID == semanticQuestID
            and snapshot.iconHintKind == iconHintKind and snapshot.iconHintQuestID == iconHintQuestID then
            return snapshot
        end
        snapshot = {
            mapID = mapID,
            x = x,
            y = y,
            mirrorTitle = title,
            overlayTitle = title,
            overlaySubtext = subtext,
            pinpointSubtext = subtext,
            guideProvider = provider,
            semanticKind = semanticKind,
            semanticQuestID = semanticQuestID,
            iconHintKind = iconHintKind,
            iconHintQuestID = iconHintQuestID,
            routePresentationAllowed = true,
            contentSig = table.concat({
                tostring(provider or "guide"),
                tostring(mapID),
                tostring(type(x) == "number" and string.format("%.5f", x) or "-"),
                tostring(type(y) == "number" and string.format("%.5f", y) or "-"),
                tostring(title),
                tostring(subtext or ""),
            }, "\031", 1, 6),
        }
        guideSnapshots[record] = snapshot
        return snapshot
    end

    local snapshot = NS.ResolveGuideContentSnapshot({
        rawArrowTitle = Queue.TrimString(record.rawTitle) or Queue.TrimString(target and target.rawTitle) or
            Queue.TrimString(record.title),
        mapID = mapID,
        x = x,
        y = y,
        sig = Queue.GetWaypointSig(mapID, x, y),
        kind = "guide",
        legKind = "destination",
        source = Queue.TrimString(record.guideSource) or Queue.TrimString(target and target.source) or "guide",
    })
    if type(snapshot) ~= "table" or snapshot.routePresentationAllowed == false then
        return nil
    end
    return snapshot
end

-- ============================================================
-- Projection entries and route legs
-- ============================================================

function Queue.BuildProjectionEntry(queue, leg, index, record, entryType, projectionContext)
    local sourceMeta = type(record) == "table" and record.meta or nil
    local title = type(leg) == "table" and leg.title or nil
    if not title then
        title = type(record) == "table" and record.title or nil
    end
    local quest = entryType ~= "travel" and sourceMeta and sourceMeta.manualQuestID and NS.ResolveQuestPresentation
        and NS.ResolveQuestPresentation(sourceMeta.manualQuestID, record.title, record)
    if quest then title = quest.title or title end
    local walking = leg and leg.walkingDescription and NS.Internal.RouteWalkingPresentation.Resolve(record, leg,
        projectionContext and projectionContext.finalSnapshot)
    if walking and walking.title then title = walking.title end
    local entry = {
        key = Queue.BuildProjectionEntryKey(queue, index, leg and leg.mapID, leg and leg.x, leg and leg.y, entryType),
        mapID = leg and leg.mapID,
        x = leg and leg.x,
        y = leg and leg.y,
        title = title,
        subtext = walking and walking.subtext or quest and quest.subtext,
        entryType = entryType,
        routeLegKind = type(leg) == "table" and leg.routeLegKind or nil,
        routeTravelType = type(leg) == "table" and leg.routeTravelType or nil,
        plannerLegKind = type(leg) == "table" and leg.kind or nil,
        sourceAddon = type(sourceMeta) == "table" and sourceMeta.sourceAddon or nil,
        searchKind = type(sourceMeta) == "table" and sourceMeta.searchKind or nil,
        manualQuestID = type(sourceMeta) == "table" and sourceMeta.manualQuestID or nil,
        questContext = type(sourceMeta) == "table" and sourceMeta.questContext or nil,
        mapPinInfo = type(sourceMeta) == "table" and Queue.DeepCopy(sourceMeta.mapPinInfo) or nil,
        isHead = type(record) == "table" and tonumber(record.currentLegIndex) == index or false,
        isPassed = type(record) == "table" and tonumber(record.currentLegIndex) ~= nil
            and index < tonumber(record.currentLegIndex) or false,
        readOnly = true,
    }

    local identity = sourceMeta and sourceMeta.identity
    if entryType == "final_destination" and type(identity) == "table" and identity.destinationKind == "corpse" then
        entry.iconHintKind, entry.semanticKind = "corpse", "corpse"
    end

    if type(projectionContext) == "table" and projectionContext.source == "guide" then
        if entry.entryType == "final_destination" then
            Queue.CopyGuidePresentationFields(entry, projectionContext.finalSnapshot)
        end
        if entry.isHead == true then
            Queue.CopyGuidePresentationFields(entry, projectionContext.activePresentation)
        end
        entry.guideProvider = entry.guideProvider or Queue.TrimString(queue and queue.provider)
    end

    if walking and not walking.title then
        entry.movementInstruction = walking.subtext
        entry.subtext = walking.subtext
    end
    return entry
end

-- Keep the last immutable projection for each live route. Providers can
-- edit an accepted leg in place, so compare its display inputs as well as
-- the active index. Never store cache bookkeeping in a saved queue.
local routeCache = setmetatable({}, { __mode = "k" })
local futurePins = setmetatable({}, { __mode = "k" })
local function InputsChanged(inputs, ...)
    local changed = false
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if inputs[i] ~= value then inputs[i], changed = value, true end
    end
    return changed
end

local function PresentationChanged(inputs, s)
    if not s then
        return InputsChanged(inputs, false)
    end
    return InputsChanged(inputs, true, s.mirrorTitle, s.overlayTitle, s.pinpointSubtext, s.overlaySubtext,
        s.semanticKind, s.semanticQuestID, s.semanticTravelType, s.iconHintKind, s.iconHintQuestID,
        s.liveTravelType, s.guideProvider, s.contentSig, s.destinationPurpose, s.destinationName, s.destinationAction)
end

local function SameData(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if not SameData(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function ObserveRoute(queue, record, context)
    local cache = routeCache[record]
    if not cache then
        cache = { inputs = {}, legs = {}, active = {}, final = {} }
        routeCache[record] = cache
    end
    local target, meta = record.target or record, record.meta
    local identity = meta and meta.identity
    local questID = record.manualQuestID or meta and meta.manualQuestID
    local quest = questID and NS.ResolveQuestPresentation and NS.ResolveQuestPresentation(questID, record.title, record)
    local changed = InputsChanged(cache.inputs, queue and queue.id, queue and queue.provider,
        record.mapID, record.x, record.y, record.title, record.currentLegIndex, record.authority, record.type,
        target.destinationPurpose, target.destinationName, target.destinationAction, target.guideStepIdentity,
        target.title,
        record.identity and record.identity.destinationKind, identity and identity.destinationKind,
        meta and meta.sourceAddon, meta and meta.searchKind, meta and meta.manualQuestID, meta and meta.questContext,
        questID, quest and quest.title, quest and quest.subtext, quest and quest.action, context and context.source)
    if PresentationChanged(cache.active, context and context.activePresentation) then changed = true end
    if PresentationChanged(cache.final, context and context.finalSnapshot) then changed = true end
    local pin = meta and meta.mapPinInfo
    if not SameData(cache.pin, pin) then cache.pin, changed = Queue.DeepCopy(pin), true end
    local legs = record.legs
    local count = legs and #legs or 0
    for index = 1, count do
        local leg = type(legs[index]) == "table" and legs[index]
        local inputs = cache.legs[index]
        if not inputs then
            inputs = {}
            cache.legs[index], changed = inputs, true
        end
        local desc = leg and leg.walkingDescription
        local endpoint = desc and desc.endpoint
        if InputsChanged(inputs, leg and leg.mapID, leg and leg.x, leg and leg.y, leg and leg.title,
                leg and leg.routeLegKind, leg and leg.routeTravelType, leg and leg.kind, leg and leg.guideApproach,
                desc ~= nil, desc and desc.mode, desc and desc.name, desc and desc.instruction,
                endpoint and endpoint.routeLegKind, endpoint and endpoint.destinationName) then
            changed = true
        end
    end
    for i = #cache.legs, count + 1, -1 do cache.legs[i], changed = nil, true end
    return cache, changed
end

function Queue.BuildRouteProjection(queue, record, projectionContext)
    projectionContext = type(projectionContext) == "table" and projectionContext or nil
    if projectionContext and projectionContext.source == "guide" and type(projectionContext.finalSnapshot) ~= "table" then
        projectionContext.finalSnapshot = Queue.ResolveGuideFinalProjectionSnapshot(record)
    end

    local cache, changed
    if type(record) == "table" then
        cache, changed = ObserveRoute(queue, record, projectionContext)
        if cache.projection and not changed then return cache.projection end
        cache.projection = nil
    end
    local projection = {
        kind = "route",
        entries = {},
        headIndex = tonumber(type(record) == "table" and record.currentLegIndex) or 1,
        updatedAt = Queue.GetTimeSafe(),
    }

    local pins = {}
    futurePins[projection] = pins
    if type(record) ~= "table" then
        return projection
    end

    local finalMapID = record.mapID
    local finalX = record.x
    local finalY = record.y
    local finalTitle = record.title

    if type(record.legs) == "table" then
        for index = 1, #record.legs do
            local leg = record.legs[index]
            if type(leg) == "table"
                and type(leg.mapID) == "number"
                and type(leg.x) == "number"
                and type(leg.y) == "number"
            then
                local entryType = leg.routeLegKind == "carrier" and "travel" or "final_destination"
                if entryType ~= "travel"
                    and not Queue.SameWaypointCoords(leg.mapID, leg.x, leg.y, finalMapID, finalX, finalY)
                    and index < #record.legs
                then
                    entryType = "destination"
                end
                projection.entries[#projection.entries + 1] = Queue.BuildProjectionEntry(queue, leg, index, record,
                    entryType, projectionContext)
            end
        end
    end

    local lastEntry = projection.entries[#projection.entries]
    if type(finalMapID) == "number"
        and type(finalX) == "number"
        and type(finalY) == "number"
        and (
            type(lastEntry) ~= "table"
            or not Queue.SameWaypointCoords(lastEntry.mapID, lastEntry.x, lastEntry.y, finalMapID, finalX, finalY)
        )
    then
        projection.entries[#projection.entries + 1] = Queue.BuildProjectionEntry(queue, {
            mapID = finalMapID,
            x = finalX,
            y = finalY,
            title = finalTitle,
            routeLegKind = "destination",
            routeTravelType = nil,
            kind = "destination",
        }, #projection.entries + 1, record, "final_destination", projectionContext)
    end

    for _, entry in ipairs(projection.entries) do
        if not entry.isHead and not entry.isPassed then
            pins[#pins + 1] = entry
        end
    end
    cache.projection = projection
    return projection
end

function Queue.BuildDestinationQueueProjection(queue, record, activeItemIndex, reachedItem)
    local routeProjection = Queue.BuildRouteProjection(queue, record)
    local cache = record and routeCache[record]
    local previous = cache and cache.destination
    activeItemIndex = activeItemIndex or tonumber(queue and queue.activeItemIndex) or 1
    local items = queue and queue.items
    if previous and not reachedItem and not cache.reachedItem and previous.derivedEntries == routeProjection.entries
        and previous.activeItemIndex == activeItemIndex and #previous.items == (items and #items or 0) then
        local same = true
        for index, entry in ipairs(previous.items) do
            local item = items[index]
            if type(item) ~= "table" or entry.mapID ~= item.mapID or entry.x ~= item.x or entry.y ~= item.y
                or entry.title ~= item.title or entry.queueID ~= queue.id then
                same = false; break
            end
        end
        if same then return previous end
    end
    local projection = {
        kind = "destination_queue",
        items = {},
        derivedEntries = {},
        publishedEntries = {},
        activeItemIndex = activeItemIndex,
        updatedAt = Queue.GetTimeSafe(),
    }

    queue = type(queue) == "table" and queue or nil
    if queue and type(queue.items) == "table" then
        for index = 1, #queue.items do
            local item = queue.items[index]
            if type(item) == "table" then
                projection.items[#projection.items + 1] = {
                    key = Queue.BuildProjectionEntryKey(queue, index, item.mapID, item.x, item.y, "destination"),
                    queueID = queue.id,
                    queueItemIndex = index,
                    mapID = item.mapID,
                    x = item.x,
                    y = item.y,
                    title = item.title,
                    entryType = "destination",
                    readOnly = false,
                    isActive = index == projection.activeItemIndex,
                }
            end
        end
    end

    projection.derivedEntries = routeProjection.entries
    for index, entry in ipairs(futurePins[routeProjection]) do
        projection.publishedEntries[index] = entry
    end
    if queue and type(queue.items) == "table" then
        for index = 1, #queue.items do
            local item = queue.items[index]
            if type(item) == "table" and item ~= reachedItem and index ~= projection.activeItemIndex then
                projection.publishedEntries[#projection.publishedEntries + 1] = {
                    key = Queue.BuildProjectionEntryKey(queue, index, item.mapID, item.x, item.y, "destination"),
                    queueID = queue.id,
                    queueItemIndex = index,
                    mapID = item.mapID,
                    x = item.x,
                    y = item.y,
                    title = item.title,
                    entryType = "destination",
                    readOnly = false,
                    isTopLevel = true,
                }
            end
        end
    end
    futurePins[projection] = projection.publishedEntries
    if cache then cache.destination, cache.reachedItem = projection, reachedItem end
    return projection
end

-- ============================================================
-- Active queue selection
-- ============================================================

function Queue.ResolveActiveQueueReference()
    local stack = Queue.GetTransientQueueStack()
    if #stack > 0 then
        return stack[#stack], "transient"
    end

    local manualQueue = Queue.GetActiveNonTransientManualQueue()
    if type(manualQueue) == "table" then
        return manualQueue, "manual"
    end

    local guideQueue = Queue.GetActiveGuideQueue()
    local guideProj = guideQueue and guideQueue.projection
    local guideEntries = type(guideProj) == "table" and guideProj.entries or nil
    if type(guideEntries) == "table" and #guideEntries > 0 then
        return guideQueue, "guide"
    end

    return nil, nil
end

function Queue.ClearGuideQueueProjection(provider)
    if provider then
        local guideQueue = Queue.GetGuideQueueByProvider(provider)
        if type(guideQueue) == "table" then
            guideQueue.projection = nil
        end
        Queue.RefreshQueueUI()
        return
    end

    local guideQueues = Queue.GetGuideQueueList()
    for index = 1, #guideQueues do
        guideQueues[index].projection = nil
    end
    Queue.RefreshQueueUI()
end

function NS.ClearGuideQueueProjection(provider)
    Queue.ClearGuideQueueProjection(provider)
end

-- ============================================================
-- Publishing guide and manual projections
-- ============================================================

local function SyncGuideProjection(authority, activePresentation, activate)
    if type(authority) ~= "table" then
        return nil
    end

    Queue.EnsureQueueState()

    local target = type(authority.target) == "table" and authority.target or nil
    local provider = Queue.NormalizeGuideProviderKey(authority.guideProvider)
        or Queue.NormalizeGuideProviderKey(target and target.guideProvider)
        or Queue.NormalizeGuideProviderKey(state.routing and state.routing.activeGuideProvider)
        or "zygor"
    local guideQueue = Queue.EnsureGuideQueue(provider)
    local projection = Queue.BuildRouteProjection(guideQueue, authority, {
        source = "guide",
        activePresentation = activePresentation,
    })
    local changed = guideQueue.projection ~= projection
    guideQueue.projection = projection
    if activate then
        local routing = state.routing
        changed = changed or routing.activeQueueProjection ~= projection or routing.activeQueueKey ~= guideQueue.id
        routing.activeQueueProjection, routing.activeQueueKey = projection, guideQueue.id
    end
    if changed then Queue.RefreshQueueUI() end
    return projection
end

function NS.SyncGuideQueueProjection(authority, opts)
    return SyncGuideProjection(authority, type(opts) == "table" and opts.activePresentation or nil, false)
end

function NS.SyncAuthorityQueueProjection(authority, source)
    Queue.EnsureQueueState()

    if source == "guide" and type(authority) == "table" then
        return SyncGuideProjection(authority, state.routing.presentationState, true)
    end

    local queue = source == "manual" and type(authority) == "table" and type(authority.queueID) == "string"
        and Queue.GetQueueByID(authority.queueID)
    if type(queue) ~= "table" then
        local changed = state.routing.activeQueueProjection or state.routing.activeQueueKey
        state.routing.activeQueueProjection = nil
        state.routing.activeQueueKey = nil
        if changed then Queue.RefreshQueueUI() end
        return nil
    end

    local authorityItemIndex = Queue.FindQueueItemIndexForRecord(queue, authority, authority.queueItemIndex)
        or tonumber(authority.queueItemIndex)
        or queue.activeItemIndex
        or 1
    local indexChanged = authority.queueItemIndex ~= authorityItemIndex
    authority.queueItemIndex = authorityItemIndex
    local pending = authority._corePendingManualRoute
    local transaction = authority._corePendingQueueTransaction
    local reachedItem = pending and transaction and transaction.reachedItem
    if not pending and queue.activeItemIndex ~= authorityItemIndex then
        queue.activeItemIndex = authorityItemIndex
        if not authority.queueIsTransient then Queue.PersistManualQueues() end
    end
    local projection
    if queue.kind == "destination_queue" then
        projection = Queue.BuildDestinationQueueProjection(queue, authority, authorityItemIndex, reachedItem)
    else
        projection = Queue.BuildRouteProjection(queue, authority)
    end
    local switched = state.routing.activeQueueProjection ~= projection or state.routing.activeQueueKey ~= queue.id
    state.routing.activeQueueProjection = projection
    state.routing.activeQueueKey = queue.id
    if not reachedItem and (queue.projection ~= projection or indexChanged or switched) then
        queue.projection = projection
        Queue.RefreshQueueUI()
    end
    if not pending then
        local db = NS.GetDB and NS.GetDB()
        local saved = db and db.manualAuthority
        if indexChanged or saved and saved.backend ~= authority.backend then Queue.PersistManualAuthorityIfAvailable() end
    end
    return projection
end

function NS.GetActiveQueueProjection()
    return Queue.EnsureQueueState().activeQueueProjection
end

function NS.GetActiveQueuePublishedEntries()
    local routing = Queue.EnsureQueueState()
    local projection = routing.activeQueueProjection
    if type(projection) ~= "table" then
        return nil, nil
    end

    if futurePins[projection] then return futurePins[projection], routing.activeQueueKey, projection end
    if projection.kind == "destination_queue" then return projection.publishedEntries, routing.activeQueueKey end

    local entries = {}
    for index = 1, #(projection.entries or {}) do
        local entry = projection.entries[index]
        if type(entry) == "table" and entry.isHead ~= true and entry.isPassed ~= true then
            entries[#entries + 1] = entry
        end
    end
    return entries, routing.activeQueueKey
end
