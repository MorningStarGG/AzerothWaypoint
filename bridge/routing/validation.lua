-- ============================================================
-- Route validation scheduling
-- ============================================================
--
-- Coalesce backend scans for the active route. Keep scans deferred during
-- combat or a travel action tied to a cast or equipment change. Requests for
-- the same accepted route share a deadline. Before validation runs, match the
-- record and plan generation to the queued request.

local NS = _G.AzerothWaypointNS
local state = NS.State
local Core = NS.RoutePlanningCore
local ROUTE_VALIDATION_COOLDOWN_WINDOW_SECONDS = 0.5

local ROUTE_VALIDATION_PRIORITY = {
    cooldown = 1,
    structural = 2,
    selected_action = 3,
}

local routeBackendValidators = {}
-- One slot per backend. Replacing a slot also invalidates its queued callback.
local requests = {}

local function IsCombatLocked()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function NoteRouteValidationChurn(backendID, key)
    local churn = state.churn
    if not churn or not churn.active then return end
    churn.routeValidation = churn.routeValidation or {}
    local counters = churn.routeValidation[backendID]
    if type(counters) ~= "table" then
        counters = {}
        churn.routeValidation[backendID] = counters
    end
    counters[key] = (tonumber(counters[key]) or 0) + 1
end

-- ============================================================
-- Validation request identity
-- ============================================================

local function CaptureValidationRequest(record, backendID, reason, requestClass)
    local mapID, x, y, title = Core.GetDestination(record)
    return {
        record = record,
        backendID = backendID,
        reason = reason,
        requestClass = requestClass,
        priority = ROUTE_VALIDATION_PRIORITY[requestClass] or ROUTE_VALIDATION_PRIORITY.structural,
        destinationSignature = Core.GetValidationDestinationSignature(record),
        mapID = mapID,
        x = x,
        y = y,
        title = title,
        sig = record.sig,
        planFingerprint = record.planFingerprint,
        planGeneration = record._routeAcceptedPlanGeneration,
    }
end

local function MatchesPlan(request, record)
    if not record or record ~= request.record then return false end
    if record.backend ~= request.backendID or record.planFingerprint ~= request.planFingerprint
        or record._routeAcceptedPlanGeneration ~= request.planGeneration then
        return false
    end
    local mapID, x, y, title = Core.GetDestination(record)
    if mapID == request.mapID and x == request.x and y == request.y and title == request.title
        and record.sig == request.sig then
        return true
    end
    -- Providers can return slightly different coordinates for the same point.
    return Core.GetValidationDestinationSignature(record) == request.destinationSignature
end

-- ============================================================
-- Validation and scheduling
-- ============================================================

local function ExecuteRouteBackendStateValidation(request)
    local backendID = request.backendID
    if not MatchesPlan(request, Core.GetActiveRecord()) then
        NoteRouteValidationChurn(backendID, "stale")
        return
    end

    local registration = routeBackendValidators[backendID]
    if type(registration) ~= "table" or type(registration.validator) ~= "function" then
        NoteRouteValidationChurn(backendID, "failed")
        return
    end

    NoteRouteValidationChurn(backendID, "executed")
    local callOK, scanOK, fingerprint = pcall(
        registration.validator,
        request.record,
        request.reason,
        request.requestClass)
    -- A validator may synchronously cause a route replacement during its scan.
    if not MatchesPlan(request, Core.GetActiveRecord()) then
        NoteRouteValidationChurn(backendID, "stale")
        return
    end
    if not callOK or scanOK ~= true or type(fingerprint) ~= "string" then
        NoteRouteValidationChurn(backendID, "failed")
        request.record._coreLastBackendValidationError = callOK and tostring(fingerprint or "no_fingerprint") or
            tostring(scanOK)
        request.record._coreLastBackendValidationErrorAt = Core.GetTime()
        return
    end

    local previous = request.record._routeBackendStateFingerprint
    request.record._routeBackendStateFingerprint = fingerprint
    request.record._coreLastBackendValidationError = nil
    request.record._coreLastBackendValidationAt = Core.GetTime()
    request.record._coreLastBackendValidationReason = request.reason
    if type(previous) ~= "string" or previous == fingerprint then
        return
    end

    NoteRouteValidationChurn(backendID, "stateChanged")
    NS.NoteRouteBackendInvalidated(backendID, backendID .. "_state_changed")
end

local function ProbeRouteDependencies(request)
    local record, backendID = request.record, request.backendID
    local probe = routeBackendValidators[backendID].dependencyProbe
    local dependencies = record._routeTravelDependencies
    if not probe or not dependencies then return false end

    local states = record._routeTravelDependencyStates or {}
    local updates
    for index = 1, #dependencies do
        local dependency = dependencies[index]
        NoteRouteValidationChurn(backendID, "dependencyChecked")
        local ok, result = pcall(probe, record, dependency)
        if not ok or (result ~= "ready" and result ~= "unavailable") then
            NoteRouteValidationChurn(backendID, "dependencyUnknown")
        else
            local key = dependency.key or Core.DependencyKey(dependency.kind, dependency.id)
            if states[key] ~= result then
                updates = updates or {}
                updates[key] = result
            end
        end
    end

    if not updates or requests[backendID] ~= request or not MatchesPlan(request, Core.GetActiveRecord())
        or dependencies ~= record._routeTravelDependencies then
        return false
    end
    local changed = false
    for key, result in pairs(updates) do
        if states[key] then
            changed = true
            NoteRouteValidationChurn(backendID, "dependencyChanged")
        end
        states[key] = result
    end
    record._routeTravelDependencyStates = states
    return changed
end

local function RunValidation(request, probeOnly)
    local backendID = request.backendID
    if requests[backendID] ~= request or (probeOnly and not request.probePending) then return end
    if not MatchesPlan(request, Core.GetActiveRecord()) then
        requests[backendID] = nil
        NoteRouteValidationChurn(backendID, "stale")
        return
    end
    local combat = IsCombatLocked()
    if combat or Core.IsActionTransactionLocked() then
        request.deferred = true
        if combat then NoteRouteValidationChurn(backendID, "combatDeferred") end
        return
    end

    if request.probePending then
        request.probePending = false
        local changed = ProbeRouteDependencies(request)
        if requests[backendID] ~= request then return end
        if changed then
            request.requestClass = "selected_action"
        elseif probeOnly then
            return
        end
    end
    requests[backendID] = nil
    ExecuteRouteBackendStateValidation(request)
end

local function ScheduleValidationRequest(request, delay)
    request.deferred = false
    NS.After(delay, function() RunValidation(request, false) end)
end

local function QueueDependencyProbe(request)
    if request.probePending then return end
    request.probePending = true
    if not request.deferred and request.priority == ROUTE_VALIDATION_PRIORITY.cooldown then
        NS.After(0, function() RunValidation(request, true) end)
    end
end

-- ============================================================
-- Registration and route invalidation
-- ============================================================

function NS.RegisterRouteBackendStateValidator(backendID, validator, dependencyProbe)
    if type(backendID) ~= "string" or backendID == "" or type(validator) ~= "function" then
        return false
    end
    routeBackendValidators[backendID] = {
        validator = validator,
        dependencyProbe = type(dependencyProbe) == "function" and dependencyProbe or nil,
    }
    return true
end

-- Clear only the route being replaced. Another route can use the same backend.
function NS.CancelRouteBackendStateValidations(backendID, record)
    local request = requests[backendID]
    if request and request.record == record then
        requests[backendID] = nil
        NoteRouteValidationChurn(backendID, "coalesced")
    end
end

function NS.RequestRouteBackendStateValidation(backendID, reason, requestClass)
    NS.SignalPreferredRouteRecovery(backendID, reason)
    local record = Core.GetActiveRecord()
    local registration = routeBackendValidators[backendID]
    if type(record) ~= "table" or record.backend ~= backendID or not registration then
        return false
    end

    requestClass = ROUTE_VALIDATION_PRIORITY[requestClass] and requestClass or "structural"
    NoteRouteValidationChurn(backendID, "requested")

    local combatLocked = IsCombatLocked()
    local blocked = combatLocked or Core.IsActionTransactionLocked() == true
    local dependencies = record._routeTravelDependencies
    local needsProbe = requestClass == "cooldown" and registration.dependencyProbe and dependencies and #dependencies > 0

    local previous = requests[backendID]
    if previous then
        if MatchesPlan(previous, record) then
            local priority = ROUTE_VALIDATION_PRIORITY[requestClass]
            NoteRouteValidationChurn(backendID, "coalesced")
            if previous.priority >= priority and previous.deferred == blocked then
                -- Keep the first deadline for a burst of equal or lower priority events.
                if needsProbe then QueueDependencyProbe(previous) end
                return true
            end
            needsProbe = needsProbe or previous.probePending
            if previous.priority > priority then
                requestClass, reason = previous.requestClass, previous.reason
            end
        else
            NoteRouteValidationChurn(backendID, "stale")
        end
    end

    local incoming = CaptureValidationRequest(record, backendID, reason or "backend_state", requestClass)
    requests[backendID] = incoming
    if blocked then
        incoming.deferred = true
        if combatLocked then NoteRouteValidationChurn(backendID, "combatDeferred") end
    else
        local delay = incoming.requestClass == "cooldown" and ROUTE_VALIDATION_COOLDOWN_WINDOW_SECONDS or 0
        ScheduleValidationRequest(incoming, delay)
    end
    if needsProbe then QueueDependencyProbe(incoming) end
    return true
end

function NS.FlushDeferredRouteBackendStateValidations()
    if IsCombatLocked() or Core.IsActionTransactionLocked() then return false end
    local flushed = false
    for _, request in pairs(requests) do
        if request.deferred then
            ScheduleValidationRequest(request, 0)
            flushed = true
        end
    end
    return flushed
end
