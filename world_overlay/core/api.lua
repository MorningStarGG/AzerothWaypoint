local NS = _G.AzerothWaypointNS
local M = NS.Internal.WorldOverlay

local overlay = M.overlay
local target = M.target
local derived = M.derived
local transition = M.transition
local CONFIG = M.Config

local Signature = NS.Signature
local NormalizeText = M.NormalizeText
local RefreshSettingsSnapshot = M.RefreshSettingsSnapshot
local InvalidateFrameCacheEntry = M.InvalidateFrameCacheEntry
local InvalidateFrameVisualsOnly = M.InvalidateFrameVisualsOnly
local ApplyOverlayAdornmentStyleToAll = M.ApplyOverlayAdornmentStyleToAll
local EnsureDriverRoot = M.EnsureDriverRoot
local EnsureOverlayHooks = M.EnsureOverlayHooks
local InvalidateQuestTypeDetailsCache = M.InvalidateQuestTypeDetailsCache
local InvalidateQuestSubtextCache = M.InvalidateQuestSubtextCache
local InvalidateQuestIconSpecCache = M.InvalidateQuestIconSpecCache
local EnsureWaypointFrame = M.EnsureWaypointFrame
local EnsurePinpointFrame = M.EnsurePinpointFrame
local EnsureNavigatorFrame = M.EnsureNavigatorFrame
local HideAllFrames = M.HideAllFrames
local ResetFrameTextCaches = M.ResetFrameTextCaches
local ResetModeTransition = M.ResetModeTransition
local IsWaypointPinpointTransition = M.IsWaypointPinpointTransition
local StartModeTransition = M.StartModeTransition
local ClearNativeNavigationHost = M.ClearNativeNavigationHost
local ClearResolvedHostTarget = M.ClearResolvedHostTarget
local EnsureNativeNavigationHost = M.EnsureNativeNavigationHost
local RefreshResolvedHostTarget = M.RefreshResolvedHostTarget
local ResolveMode = M.ResolveMode
local RefreshNativeOverlayContent = M.RefreshNativeOverlayContent
local UpdateWaypointFrame = M.UpdateWaypointFrame
local UpdatePinpointFrame = M.UpdatePinpointFrame
local UpdateNavigatorFrame = M.UpdateNavigatorFrame
local RenderNativeOverlayVisuals = M.RenderNativeOverlayVisuals
local ApplySuperTrackedFrameVisibility = M.ApplySuperTrackedFrameVisibility
local ResetArrivalState = M.ResetArrivalState
local IsNativeSpecialTravelSuppressed = M.IsNativeSpecialTravelSuppressed

local function StartChurnPhase()
    if type(NS.ChurnPhaseStart) ~= "function" then
        return nil
    end
    return NS.ChurnPhaseStart()
end

local function EndChurnPhase(key, startedKB)
    if type(NS.ChurnPhaseEnd) == "function" then
        NS.ChurnPhaseEnd(key, startedKB)
    end
end

NS.InvalidateOverlaySettings = M.InvalidateOverlaySettings

local MODE_CONFIRM_WINDOW = {
    ["navigator->waypoint"] = 0.15,
    ["waypoint->navigator"] = 0.15,
    ["waypoint->pinpoint"] = 0.10,
    ["pinpoint->waypoint"] = 0.10,
}

-- Visible mode changes must remain stable for the same target. Hiding the
-- marker and showing it for the first time take effect on the current update.
local function ConfirmOverlayMode(previous, candidate)
    if candidate ~= previous and candidate ~= "hidden" and previous ~= "hidden" then
        local now = GetTime()
        if overlay.pendingMode ~= candidate or overlay.pendingModeSig ~= target.sig then
            overlay.pendingMode = candidate
            overlay.pendingModeSince = now
            overlay.pendingModeSig = target.sig
            return previous
        end
        local window = MODE_CONFIRM_WINDOW[previous .. "->" .. candidate] or 0
        if now - (overlay.pendingModeSince or 0) < window then return previous end
    end
    overlay.pendingMode = nil
    overlay.pendingModeSince = 0
    overlay.pendingModeSig = nil
    return candidate
end

local function EnsureActiveModeFrames(mode, prevMode)
    if transition.active then
        if transition.fromMode == "waypoint" or transition.toMode == "waypoint" then
            EnsureWaypointFrame()
        end
        if transition.fromMode == "pinpoint" or transition.toMode == "pinpoint" then
            EnsurePinpointFrame()
        end
    elseif mode == "waypoint" then
        EnsureWaypointFrame()
    elseif mode == "pinpoint" then
        EnsurePinpointFrame()
    end

    if mode == "navigator" or prevMode == "navigator" or overlay.navFadeState ~= "hidden" then
        EnsureNavigatorFrame()
    end
end

function NS.InitializeNativeWorldOverlay()
    -- Eagerly create all overlay frames at init time so SetPropagateMouseClicks
    -- and other protected methods are never called from inside a secure callback.
    M.EnsureFrames()
end

function NS.RefreshSuperTrackedFrameSuppression()
    if type(EnsureOverlayHooks) == "function" then
        EnsureOverlayHooks()
    end
    ApplySuperTrackedFrameVisibility()
end

function NS.InvalidateNativeOverlayQuestCaches(questID)
    if type(InvalidateQuestTypeDetailsCache) == "function" then
        InvalidateQuestTypeDetailsCache(questID)
    end
    if type(InvalidateQuestIconSpecCache) == "function" then
        InvalidateQuestIconSpecCache(questID)
    end
    if type(InvalidateQuestSubtextCache) == "function" then
        InvalidateQuestSubtextCache(questID)
    end

    -- The quest caches above also serve queues and future destinations. Only
    -- repaint a known quest destination when one of its own quest IDs changed.
    local snapshot = target.contentSnapshot or overlay.contentSnapshot
    if questID and snapshot and (snapshot.manualQuestID or snapshot.iconHintQuestID or snapshot.semanticQuestID)
        and questID ~= snapshot.manualQuestID and questID ~= snapshot.iconHintQuestID
        and questID ~= snapshot.semanticQuestID then
        return false
    end
    overlay.contentDirty = true
    M.frameCacheDirty = true
    overlay.cachedIconSpec = nil
    overlay.cachedPinpointSubtext = nil
    overlay.lastContentRefresh = 0
    ResetFrameTextCaches()
end

function NS.ClearNativeWorldOverlay()
    overlay.usingCorpseFrame = false
    overlay.corpseOverlayVisible = false
    overlay.corpseFrameProof = nil
    ClearNativeNavigationHost()
    ClearResolvedHostTarget()
    ResetModeTransition("hidden")
    target.active = false
    target.uid = nil
    target.mapID = nil
    target.x = nil
    target.y = nil
    target.title = nil
    target.source = nil
    target.kind = nil
    target.sig = nil
    target.contentSig = nil
    target.contentSnapshot = nil
    overlay.hovered = false
    derived.distance = nil
    derived.mode = "hidden"
    derived.clamped = false
    derived.navFrame = nil
    derived.anchorFrame = nil
    derived.anchorX = nil
    derived.anchorY = nil
    overlay.navigatorClampActive = false
    overlay.lastAnchorX = nil
    overlay.lastAnchorY = nil
    overlay.pendingMode = nil
    overlay.pendingModeSince = 0
    overlay.pendingModeSig = nil
    overlay.arrivalHideActive = false
    overlay.contentDirty = true
    M.frameCacheDirty = true
    overlay.lastContentRefresh = 0
    overlay.cachedIconSpec = nil
    overlay.cachedPinpointSubtext = nil
    overlay.contentSnapshot = nil
    overlay.navFadeAlpha = 0
    overlay.navFadeState = "hidden"
    overlay.updateElapsed = 0
    ResetFrameTextCaches()
    ResetArrivalState()
    if not overlay.root then
        return
    end
    HideAllFrames()
    if overlay.driver then
        overlay.driver:Hide()
    end
    overlay.root:Hide()
    ApplySuperTrackedFrameVisibility()
end

function NS.SyncNativeWorldOverlay(uid, mapID, x, y, title, source, kind, contentSnapshot, useCorpseFrame)
    local phase = StartChurnPhase()
    EnsureDriverRoot()
    ApplyOverlayAdornmentStyleToAll()
    local nextSig = uid ~= nil and type(mapID) == "number" and type(x) == "number" and type(y) == "number" and
        Signature(mapID, x, y) or nil
    local sigChanged = nextSig ~= target.sig
    local normalizedTitle = NormalizeText(title) or title
    local nextContentSig = type(contentSnapshot) == "table" and contentSnapshot.contentSig or nil
    useCorpseFrame = useCorpseFrame == true
    local anchorChanged = useCorpseFrame ~= overlay.usingCorpseFrame
    local targetChanged = sigChanged or anchorChanged
        or normalizedTitle ~= target.title
        or source ~= target.source
        or kind ~= target.kind
    local contentChanged = nextContentSig ~= target.contentSig
    if targetChanged then
        if sigChanged and nextSig ~= nil
            and type(overlay.lastSpecialTravelSig) == "string"
            and overlay.lastSpecialTravelSig ~= nextSig
        then
            -- Release old special-travel hysteresis when the overlay has already
            -- moved on to a different target.
            overlay.lastSpecialTravelAt = 0
            overlay.lastSpecialTravelSig = nil
        end
        ResetModeTransition(derived.mode)
        overlay.navigatorClampActive = false
        overlay.lastAnchorX = nil
        overlay.lastAnchorY = nil
        overlay.pendingMode = nil
        overlay.pendingModeSince = 0
        overlay.pendingModeSig = nil
        overlay.arrivalHideActive = false
        overlay.lastLogSig = nil
        overlay.lastLogMode = nil
        overlay.lastLogReason = nil
        overlay.contentDirty = true
        M.frameCacheDirty = true
        M.cachedDistance = nil
        M.cachedDistanceTime = 0
        if sigChanged or anchorChanged then
            derived.mode = "hidden"
            overlay.corpseOverlayVisible = false
            if anchorChanged or useCorpseFrame then ResetArrivalState() end
        end
        ResetFrameTextCaches()
    end
    if contentChanged then
        overlay.contentDirty = true
        M.frameCacheDirty = true
        ResetFrameTextCaches()
    end
    overlay.usingCorpseFrame = useCorpseFrame
    target.active = uid ~= nil and type(mapID) == "number" and type(x) == "number" and type(y) == "number"
    target.uid = uid
    target.mapID = mapID
    target.x = x
    target.y = y
    target.title = normalizedTitle
    target.source = source
    target.kind = kind
    target.sig = nextSig
    target.contentSig = nextContentSig
    target.contentSnapshot = contentSnapshot
    overlay.contentSnapshot = contentSnapshot
    if target.active and not useCorpseFrame then
        if sigChanged or overlay.resolvedHostTargetSig ~= target.sig then
            RefreshResolvedHostTarget(true)
        end
    else
        ClearResolvedHostTarget()
    end
    overlay.hovered = false
    overlay.updateElapsed = 0
    if overlay.driver then
        if target.active then
            overlay.driver:Show()
        else
            overlay.driver:Hide()
        end
    end
    if target.active and targetChanged and not IsNativeSpecialTravelSuppressed() then
        EnsureNativeNavigationHost()
    end
    NS.UpdateNativeWorldOverlay()
    EndChurnPhase("phaseNativeSyncKB", phase)
end

function NS.RefreshNativeWorldOverlay()
    local phase = StartChurnPhase()
    if not target.active then
        NS.ClearNativeWorldOverlay()
        EndChurnPhase("phaseNativeSyncKB", phase)
        return
    end
    EnsureDriverRoot()
    ApplyOverlayAdornmentStyleToAll()
    overlay.updateElapsed = 0
    if overlay.driver and not overlay.driver:IsShown() then
        overlay.driver:Show()
    end
    overlay.contentDirty = true
    M.frameCacheDirty = true
    if not IsNativeSpecialTravelSuppressed() then
        EnsureNativeNavigationHost()
    end
    NS.UpdateNativeWorldOverlay()
    EndChurnPhase("phaseNativeSyncKB", phase)
end

function M.InvalidateCorpseFrameProof()
    overlay.corpseFrameProof = nil
end

-- The slower driver tick positions and populates the active frames. Drawing
-- once at zero elapsed applies the new layout without advancing animation time.
local function UpdateVisibleMode(mode, prevMode)
    EnsureActiveModeFrames(mode, prevMode)

    RefreshNativeOverlayContent(false)
    local iconSpec = overlay.cachedIconSpec or CONFIG.ICON_SPECS.guide
    local pinpointSubtext = overlay.cachedPinpointSubtext
    if transition.active then
        if transition.fromMode == "waypoint" or transition.toMode == "waypoint" then
            UpdateWaypointFrame(iconSpec, target.title)
        end
        if transition.fromMode == "pinpoint" or transition.toMode == "pinpoint" then
            UpdatePinpointFrame(iconSpec, target.title, pinpointSubtext)
        end
    elseif mode == "waypoint" then
        UpdateWaypointFrame(iconSpec, target.title)
    elseif mode == "pinpoint" then
        UpdatePinpointFrame(iconSpec, target.title, pinpointSubtext)
    elseif mode == "navigator" then
        UpdateNavigatorFrame(iconSpec)
        ResetModeTransition("navigator")
    else
        return
    end
    RenderNativeOverlayVisuals(0)
end

function NS.UpdateNativeWorldOverlay()
    local phase = StartChurnPhase()

    if not target.active then
        NS.ClearNativeWorldOverlay()
        EndChurnPhase("phaseNativeUpdateKB", phase)
        return
    end
    EnsureDriverRoot()
    RefreshSettingsSnapshot()
    ApplyOverlayAdornmentStyleToAll()
    if M.frameCacheDirty then
        InvalidateFrameCacheEntry("waypoint")
        InvalidateFrameCacheEntry("pinpoint")
        InvalidateFrameCacheEntry("navigator")
        M.frameCacheDirty = false
    end
    local prevMode = derived.mode
    local mode = ConfirmOverlayMode(prevMode, ResolveMode())
    derived.mode = mode
    overlay.corpseOverlayVisible = overlay.usingCorpseFrame and mode ~= "hidden"
    if mode ~= prevMode then
        local isNavWaypoint = (prevMode == "navigator" and mode == "waypoint")
            or (prevMode == "waypoint" and mode == "navigator")
        local isWaypointPinpoint = IsWaypointPinpointTransition(prevMode, mode)

        if isNavWaypoint then
            InvalidateFrameVisualsOnly("waypoint")
            InvalidateFrameVisualsOnly("navigator")
        elseif isWaypointPinpoint then
            InvalidateFrameVisualsOnly("waypoint")
            InvalidateFrameVisualsOnly("pinpoint")
        else
            InvalidateFrameCacheEntry("waypoint")
            InvalidateFrameCacheEntry("pinpoint")
            InvalidateFrameCacheEntry("navigator")
        end

        if isWaypointPinpoint then
            StartModeTransition(prevMode, mode)
        else
            ResetModeTransition(mode)
        end
    end
    if mode == "hidden" then
        ResetModeTransition("hidden")
        derived.navFrame = nil
        derived.anchorFrame = nil
        derived.anchorX = nil
        derived.anchorY = nil
        HideAllFrames()
        overlay.root:Hide()
        ApplySuperTrackedFrameVisibility(true)
        EndChurnPhase("phaseNativeUpdateKB", phase)
        return
    end

    UpdateVisibleMode(mode, prevMode)
    ApplySuperTrackedFrameVisibility(true)
    EndChurnPhase("phaseNativeUpdateKB", phase)
end

function NS.UpdateNativeOverlayVisuals(elapsed)
    if not target.active and not transition.active then
        return
    end
    RefreshSettingsSnapshot()
    RenderNativeOverlayVisuals(elapsed or 0)
end

-- Swaps the pinpoint plaque in-place without creating or orphaning any frames.
-- Safe to call at runtime (e.g. from the options panel setter).
function NS.SwapNativePinpointPlaque(plaqueType)
    if M.SwapPinpointPlaqueType then
        M.SwapPinpointPlaqueType(plaqueType)
    end
end
