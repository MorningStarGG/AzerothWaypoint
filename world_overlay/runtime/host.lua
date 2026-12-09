local NS = _G.AzerothWaypointNS
local M = NS.Internal.WorldOverlay
local overlay = M.overlay
local target = M.target
local derived = M.derived
local transition = M.transition
local _settings = M.settingsSnapshot
local CFG = M.Config
local Signature = NS.Signature
local NormalizeWaypointTitle = NS.NormalizeWaypointTitle

local Clamp01 = M.Clamp01
local IsReadableNavigationNumber = M.IsReadableNavigationNumber
local GetTargetDistance = M.GetTargetDistance
local UpdateArrivalState = M.UpdateArrivalState
local ResetModeTransition = M.ResetModeTransition
local ApplySuperTrackedFrameVisibility = M.ApplySuperTrackedFrameVisibility

local IsActiveSpecialActionPresenting = NS.IsActiveSpecialActionPresenting
local GetActiveSpecialActionSignature = NS.GetActiveSpecialActionSignature

local BuildUserWaypointPoint = NS.BuildUserWaypointPoint
local GetCurrentUserWaypoint = NS.GetCurrentUserWaypoint
local GetMapContinentAncestor = NS.GetMapContinentAncestor
local GetPlayerMapID = NS.GetPlayerMapID
local GetPlayerWorldDistance = NS.GetPlayerWorldDistance
local ResolveSettableUserWaypointTarget = NS.ResolveSettableUserWaypointTarget
local ResolveWorldSpaceSurrogateUserWaypoint = NS.ResolveWorldSpaceSurrogateUserWaypoint
local StabilizeCoordForUserWaypoint = NS.StabilizeCoordForUserWaypoint
local SharedUtilGlobal = rawget(_G, "SharedUtil")

local PINPOINT_TRANSITION_DURATION = CFG.PINPOINT_TRANSITION_DURATION
local CLAMP_THRESHOLD = CFG.CLAMP_THRESHOLD
local CLAMP_THRESHOLD_EXIT = CFG.CLAMP_THRESHOLD_EXIT
local CLAMP_MARGIN = 48
local CLAMP_MARGIN_EXIT = 80
local HOVER_FADE_ALPHA = CFG.HOVER_FADE_ALPHA
local HOVER_FADE_RESTORE = CFG.HOVER_FADE_RESTORE
local HOST_RESEED_COOLDOWN = 0.2
local SURROGATE_ENTER_DISTANCE = 2850
local SURROGATE_SEED_DISTANCE = 2650
local SURROGATE_EXIT_DISTANCE = 2450
local SURROGATE_RESEED_COOLDOWN = 0.5
local SURROGATE_RESEED_MIN_WORLD_DELTA = 25
local SURROGATE_NOTICE_COOLDOWN = 30
local SURROGATE_NATIVE_NAV_BOUNDS_TOLERANCE = 0.1
local INSTANCE_CAPABILITY_PROBE_COOLDOWN = 1.0
local SPECIAL_TRAVEL_SUPPRESS_HYSTERESIS = 2.0
local SAME_MAP_ROUTE_MATCH_TOLERANCE = 0.01
local ROUTE_MISMATCH_BLOCK_SECONDS = 1.0
local FRESH_HOST_ROUTE_SETTLE_SECONDS = 0.35
local CORPSE_FRAME_RETRY_SECONDS = 0.5
local CORPSE_MATCH_YARDS = 5

local FRESH_HOST_SETTLE_FAILURE_REASON = {
    same_map_missing_next_waypoint = true,
    cross_map_missing_next_waypoint = true,
    navigation_frame_destroyed = true,
}

local ClearNativeNavigationHost
local IsNativeNavigationHostReady
local ClearNativeRouteMismatchBlock
local surrogateNavigationNoticeLastAt

local function CallInternalUserWaypointMutation(fn, ...)
    if type(NS.WithInternalUserWaypointMutation) == "function" then
        return NS.WithInternalUserWaypointMutation(fn, ...)
    end
    return pcall(fn, ...)
end

-- ============================================================
-- Navigator state
-- ============================================================

local function ResetNavigatorClampState()
    overlay.navigatorClampActive = false
    derived.clamped = false
end

local function ResolveNavigatorClampState(anchorFrame, anchorX, anchorY)
    local wasClamped = overlay.navigatorClampActive == true
    local isClamped

    if anchorFrame and SharedUtilGlobal and type(SharedUtilGlobal.GetFrameDistanceFromScreenEdge) == "function" then
        local threshold = wasClamped and CLAMP_THRESHOLD_EXIT or CLAMP_THRESHOLD
        local edgeDistance = SharedUtilGlobal.GetFrameDistanceFromScreenEdge(anchorFrame)
        isClamped = not IsReadableNavigationNumber(edgeDistance) or edgeDistance < threshold
    else
        local left, bottom = UIParent:GetLeft() or 0, UIParent:GetBottom() or 0
        local right, top = UIParent:GetRight() or (left + UIParent:GetWidth()),
            UIParent:GetTop() or (bottom + UIParent:GetHeight())
        local margin = wasClamped and CLAMP_MARGIN_EXIT or CLAMP_MARGIN
        isClamped = not anchorX or not anchorY
            or anchorX <= left + margin or anchorX >= right - margin
            or anchorY <= bottom + margin or anchorY >= top - margin
    end

    overlay.navigatorClampActive = isClamped
    derived.clamped = isClamped
    return isClamped
end

local function IsWaypointPinpointTransition(fromMode, toMode)
    return (fromMode == "waypoint" and toMode == "pinpoint")
        or (fromMode == "pinpoint" and toMode == "waypoint")
end

local function StartModeTransition(fromMode, toMode)
    if not IsWaypointPinpointTransition(fromMode, toMode) then
        ResetModeTransition(toMode)
        return
    end

    if transition.active then
        if transition.fromMode == fromMode and transition.toMode == toMode then
            return
        end

        if transition.fromMode == toMode and transition.toMode == fromMode then
            local duration = transition.duration > 0 and transition.duration or PINPOINT_TRANSITION_DURATION
            local progress = Clamp01(transition.elapsed / duration)
            transition.fromMode = fromMode
            transition.toMode = toMode
            transition.duration = duration
            transition.elapsed = duration * (1 - progress)
            return
        end
    end

    transition.active = true
    transition.fromMode = fromMode
    transition.toMode = toMode
    transition.elapsed = 0
    transition.duration = PINPOINT_TRANSITION_DURATION
end

local function GetNavigatorAngle(y, x)
    return math.atan2(y, x)
end

-- ============================================================
-- Frame utilities
-- ============================================================

local function GetShownFrameCenter(frame)
    if not frame then
        return nil, nil
    end
    if not frame:IsShown() then
        return nil, nil
    end

    local x, y = frame:GetCenter()
    if not IsReadableNavigationNumber(x) or not IsReadableNavigationNumber(y) then
        return nil, nil
    end

    return x, y
end

local function UpdateCachedNavFrame()
    -- Nav frame is managed by NAVIGATION_FRAME_CREATED/DESTROYED events.
    -- This only returns the cached value, do not poll C_Navigation.GetFrame() here.
    return overlay.cachedNavFrame
end

local function HasActiveCachedNavFrame()
    local navFrame = overlay.cachedNavFrame or UpdateCachedNavFrame()
    if not navFrame then
        return false
    end

    return navFrame:IsShown() == true
end

local function HasUsableCachedNavTarget()
    if not HasActiveCachedNavFrame() then
        return false
    end

    if type(C_Navigation) ~= "table" then
        return true
    end

    if type(C_Navigation.HasValidScreenPosition) == "function" then
        local ok, hasValidScreenPosition = pcall(C_Navigation.HasValidScreenPosition)
        if ok and ((issecretvalue and issecretvalue(hasValidScreenPosition)) or hasValidScreenPosition ~= true) then
            return false
        end
    end

    if type(C_Navigation.GetDistance) == "function" then
        local ok, distance = pcall(C_Navigation.GetDistance)
        if ok and (not IsReadableNavigationNumber(distance) or distance <= 0) then
            return false
        end
    end

    return true
end

local function ResolvePlacementAnchor()
    local navFrame = overlay.cachedNavFrame or UpdateCachedNavFrame()
    local navX, navY = GetShownFrameCenter(navFrame)
    if navX and navY then
        return navFrame, navFrame, navX, navY
    end

    return navFrame, nil, nil, nil
end

local function GetRootScreenOrigin()
    local root = overlay.root
    if root then
        local left, bottom = root:GetLeft(), root:GetBottom()
        if left and bottom then
            return left, bottom
        end
    end

    return UIParent:GetLeft() or 0, UIParent:GetBottom() or 0
end

-- ============================================================
-- Waypoint utilities
-- ============================================================

local function IsSameWaypoint(mapA, xA, yA, mapB, xB, yB)
    if type(mapA) ~= "number" or type(mapB) ~= "number" or mapA ~= mapB then
        return false
    end
    if type(xA) ~= "number" or type(yA) ~= "number" or type(xB) ~= "number" or type(yB) ~= "number" then
        return false
    end

    local epsilon = 1e-5
    return math.abs(xA - xB) <= epsilon and math.abs(yA - yB) <= epsilon
end

function M.MatchesNavigationHost(carrierSig, mapID, x, y)
    return carrierSig ~= nil and overlay.hostTargetSig == carrierSig
        and IsSameWaypoint(overlay.hostMapID, overlay.hostX, overlay.hostY, mapID, x, y)
end

-- ============================================================
-- Instance capability
-- ============================================================

local function SetInstanceCapability(mapID, allowed, pending)
    overlay.instanceCapabilityMapID = mapID
    overlay.instanceCapabilityKnown = allowed ~= nil
    overlay.instanceCapabilityAllowed = allowed == true
    overlay.instanceCapabilityPending = pending == true
    overlay.instanceCapabilityLastProbeAt = GetTime()
end

local function ClearInstanceCapability()
    overlay.instanceCapabilityMapID = nil
    overlay.instanceCapabilityKnown = false
    overlay.instanceCapabilityAllowed = false
    overlay.instanceCapabilityPending = false
    overlay.instanceCapabilityLastProbeAt = 0
end

local function ResetInstanceCapabilityForMap(mapID)
    if type(mapID) ~= "number" or overlay.instanceCapabilityMapID ~= mapID then
        return
    end

    ClearInstanceCapability()
end

local function GetCurrentInstanceCapability(mapID)
    if type(mapID) ~= "number" then
        return nil, false
    end
    if overlay.instanceCapabilityMapID ~= mapID then
        return nil, false
    end

    if overlay.instanceCapabilityKnown then
        return overlay.instanceCapabilityAllowed == true, overlay.instanceCapabilityPending == true
    end

    return nil, overlay.instanceCapabilityPending == true
end

local function CanProbeInstanceCapability(mapID)
    if type(mapID) ~= "number" then
        return false
    end

    local _, pending = GetCurrentInstanceCapability(mapID)
    if pending then
        return false
    end

    local now = GetTime()
    if overlay.instanceCapabilityMapID == mapID
        and (now - (overlay.instanceCapabilityLastProbeAt or 0)) < INSTANCE_CAPABILITY_PROBE_COOLDOWN
    then
        return false
    end

    return true
end

local function IsCurrentMapInstanceWaypointCapable(targetMapID)
    if not select(1, IsInInstance()) then
        return true
    end
    if type(targetMapID) ~= "number" then
        return false
    end

    local allowed = GetCurrentInstanceCapability(targetMapID)
    return allowed == true
end

-- ============================================================
-- Host waypoint management
-- ============================================================

local function TrySetNativeWaypoint(mapID, x, y, label, title)
    if not (type(mapID) == "number" and type(x) == "number" and type(y) == "number") then
        return false
    end
    if type(C_Map.SetUserWaypoint) ~= "function" then
        return false
    end

    local currentMapID, currentX, currentY = GetCurrentUserWaypoint()
    if IsSameWaypoint(mapID, x, y, currentMapID, currentX, currentY) then
        NS.Log(label, tostring(mapID), tostring(x), tostring(y), title or "", "existing")
        return true
    end

    local waypointPoint = BuildUserWaypointPoint(mapID, x, y)
    if not waypointPoint then
        return false
    end

    local churn = NS.State.churn
    if churn and churn.active then
        churn.setUserWaypointCall = churn.setUserWaypointCall + 1
    end
    local ok = CallInternalUserWaypointMutation(C_Map.SetUserWaypoint, waypointPoint)
    if not ok then
        return false
    end

    currentMapID, currentX, currentY = GetCurrentUserWaypoint()
    if IsSameWaypoint(mapID, x, y, currentMapID, currentX, currentY) then
        NS.Log(label, tostring(mapID), tostring(x), tostring(y), title or "", "confirmed")
        return true
    end

    -- Blizzard may apply the user waypoint and create the navigation frame on a later
    -- event tick. Treat a successful SetUserWaypoint call as a pending success and let
    -- USER_WAYPOINT_UPDATED / NAVIGATION_FRAME_CREATED complete the state transition.
    NS.Log(label, tostring(mapID), tostring(x), tostring(y), title or "", "pending")
    return true
end

local function TrySetNativeHostWaypoint(mapID, x, y, title)
    local churn = NS.State.churn
    if churn and churn.active then
        churn.trySetHost = churn.trySetHost + 1
    end
    return TrySetNativeWaypoint(mapID, x, y, "Native overlay host set", title)
end

local function StopTrackingUserWaypoint()
    if C_SuperTrack.IsSuperTrackingUserWaypoint() then
        if type(NS.WithInternalSuperTrackMutation) == "function" then
            NS.WithInternalSuperTrackMutation(C_SuperTrack.SetSuperTrackedUserWaypoint, false)
        else
            C_SuperTrack.SetSuperTrackedUserWaypoint(false)
        end
    end
end

local function SetClickedWaypoint(click)
    if TrySetNativeWaypoint(click.mapID, click.x, click.y, "Blizzard map click")
        and IsSameWaypoint(click.mapID, click.x, click.y, GetCurrentUserWaypoint()) then
        StopTrackingUserWaypoint()
    end
end

-- The user waypoint and the navigation host share one Blizzard slot. When a
-- leg releases it, the selected map click resumes at its original map point.
local function ReleaseUserWaypoint(mapID, x, y)
    StopTrackingUserWaypoint()
    -- Untracking can dispatch events. A different waypoint installed by a
    -- listener now owns the slot.
    if not IsSameWaypoint(mapID, x, y, GetCurrentUserWaypoint()) then return end
    local routing = NS.State.routing
    local click = NS.GetWorldMapClickIdentity(routing.pendingManualAuthority or routing.manualAuthority)
    if click then
        SetClickedWaypoint(click)
    else
        CallInternalUserWaypointMutation(C_Map.ClearUserWaypoint)
    end
end

function M.OnManualAuthorityChanged(previous, current, releasedPending)
    local click = NS.GetWorldMapClickIdentity(current)
    local previousClick = NS.GetWorldMapClickIdentity(previous)
    if not click and not previousClick then return end
    local mapID, x, y = GetCurrentUserWaypoint()
    if IsSameWaypoint(overlay.hostMapID, overlay.hostX, overlay.hostY, mapID, x, y) then
        local carrier = NS.State.routing.carrierState
        if not current and carrier and carrier.authority == previous
            and M.MatchesNavigationHost(carrier.sig, mapID, x, y) then
            ClearNativeNavigationHost()
        end
        return
    end
    -- On rollback a different addon may already have replaced the parked
    -- click. Only restore the previous destination while we own this slot.
    if releasedPending and mapID and (not previousClick
            or not IsSameWaypoint(previousClick.mapID, previousClick.x, previousClick.y, mapID, x, y)) then
        return
    end
    if click then
        SetClickedWaypoint(click)
    elseif IsSameWaypoint(previousClick.mapID, previousClick.x, previousClick.y, mapID, x, y) then
        ReleaseUserWaypoint(mapID, x, y)
    end
end

local function ProbeInstanceWaypointCapability(targetMapID, targetX, targetY, title)
    if not CanProbeInstanceCapability(targetMapID) then
        local allowed = GetCurrentInstanceCapability(targetMapID)
        return allowed == true
    end

    SetInstanceCapability(targetMapID, nil, true)

    local ok = TrySetNativeHostWaypoint(targetMapID, targetX, targetY, title)
    if not ok then
        SetInstanceCapability(targetMapID, false, false)
        return false
    end

    local currentMapID, currentX, currentY = GetCurrentUserWaypoint()

    if IsSameWaypoint(targetMapID, targetX, targetY, currentMapID, currentX, currentY) then
        SetInstanceCapability(targetMapID, true, false)
        return true
    end

    return false
end

local function ClearResolvedHostTarget()
    overlay.resolvedHostTargetSig = nil
    overlay.resolvedHostMapID = nil
    overlay.resolvedHostX = nil
    overlay.resolvedHostY = nil
    overlay.resolvedHostWaypointSig = nil
end

local function RefreshResolvedHostTarget(force)
    if not target.active then
        ClearResolvedHostTarget()
        return nil, nil, nil, nil
    end

    if not force
        and overlay.resolvedHostTargetSig == target.sig
        and type(overlay.resolvedHostMapID) == "number"
        and type(overlay.resolvedHostX) == "number"
        and type(overlay.resolvedHostY) == "number"
    then
        return overlay.resolvedHostMapID, overlay.resolvedHostX, overlay.resolvedHostY, overlay.resolvedHostWaypointSig
    end

    local resolvedMapID = target.mapID
    local resolvedX = target.x
    local resolvedY = target.y

    local settableMapID, settableX, settableY = ResolveSettableUserWaypointTarget(resolvedMapID, resolvedX, resolvedY)
    if type(settableMapID) == "number" and type(settableX) == "number" and type(settableY) == "number" then
        resolvedMapID = settableMapID
        resolvedX = settableX
        resolvedY = settableY
    end

    resolvedX = StabilizeCoordForUserWaypoint(resolvedX)
    resolvedY = StabilizeCoordForUserWaypoint(resolvedY)

    if type(resolvedMapID) ~= "number" or type(resolvedX) ~= "number" or type(resolvedY) ~= "number" then
        ClearResolvedHostTarget()
        overlay.resolvedHostTargetSig = target.sig
        return nil, nil, nil, nil
    end

    overlay.resolvedHostTargetSig = target.sig
    overlay.resolvedHostMapID = resolvedMapID
    overlay.resolvedHostX = resolvedX
    overlay.resolvedHostY = resolvedY
    overlay.resolvedHostWaypointSig = Signature(resolvedMapID, resolvedX, resolvedY)
    return resolvedMapID, resolvedX, resolvedY, overlay.resolvedHostWaypointSig
end

local function GetStableTargetWaypoint()
    return RefreshResolvedHostTarget(false)
end

local function ClearSurrogateRejection()
    overlay.surrogateRejectedTargetSig = nil
    overlay.surrogateRejectedPlayerMapID = nil
end

local function ClearSeededHostTarget()
    overlay.seededHostMapID = nil
    overlay.seededHostX = nil
    overlay.seededHostY = nil
    overlay.seededHostSig = nil
    overlay.surrogateActive = false
    overlay.surrogateTargetSig = nil
    overlay.surrogateRealDistance = nil
    overlay.lastSurrogateSeedAt = 0
    overlay.lastSurrogateWorldX = nil
    overlay.lastSurrogateWorldY = nil
    ClearSurrogateRejection()
    ClearNativeRouteMismatchBlock()
end

local function IsSurrogateRejectionFresh(targetSig, playerMapID)
    if overlay.surrogateRejectedTargetSig ~= targetSig then
        return false
    end
    return overlay.surrogateRejectedPlayerMapID == playerMapID
end

local function RecordSurrogateRejection(targetSig, playerMapID)
    overlay.surrogateRejectedTargetSig = targetSig
    overlay.surrogateRejectedPlayerMapID = playerMapID
end

local function SkipUnavailableSurrogateHost(playerMapID)
    if type(ClearNativeNavigationHost) == "function" then
        ClearNativeNavigationHost()
    else
        ClearSeededHostTarget()
    end
    RecordSurrogateRejection(target.sig, playerMapID)
    return nil, nil, nil, nil
end

local function SetSeededHostTarget(mapID, x, y, realDistance, isSurrogate, surrogateWorldX, surrogateWorldY)
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        ClearSeededHostTarget()
        return nil, nil, nil, nil
    end

    local sig = Signature(mapID, x, y)
    local wasSurrogate = overlay.surrogateActive == true
    local previousSeedSig = overlay.seededHostSig
    local previousTargetSig = overlay.surrogateTargetSig
    local previousEverActiveSig = overlay.surrogateEverActiveForSig

    overlay.seededHostMapID = mapID
    overlay.seededHostX = x
    overlay.seededHostY = y
    overlay.seededHostSig = sig
    overlay.surrogateRealDistance = realDistance

    if isSurrogate then
        local now = GetTime()
        overlay.surrogateActive = true
        overlay.surrogateTargetSig = target.sig
        overlay.surrogateEverActiveForSig = target.sig
        overlay.lastSurrogateSeedAt = now
        overlay.lastSurrogateWorldX = surrogateWorldX
        overlay.lastSurrogateWorldY = surrogateWorldY
        if not wasSurrogate or previousTargetSig ~= target.sig then
            NS.Log(
                "Native overlay surrogate activated",
                tostring(mapID),
                tostring(x),
                tostring(y),
                target.title or "",
                tostring(realDistance)
            )
            if previousEverActiveSig ~= target.sig
                and (
                    not surrogateNavigationNoticeLastAt
                    or now - surrogateNavigationNoticeLastAt >= SURROGATE_NOTICE_COOLDOWN
                )
            then
                surrogateNavigationNoticeLastAt = now
                NS.Msg(
                    "Using an intermediate navigation point because Blizzard may not reliably supertrack the requested waypoint from this distance.")
            end
        elseif previousSeedSig ~= sig then
            NS.Log(
                "Native overlay surrogate reseeded",
                tostring(mapID),
                tostring(x),
                tostring(y),
                target.title or "",
                tostring(realDistance)
            )
        end
    else
        overlay.surrogateActive = false
        overlay.surrogateTargetSig = nil
        overlay.lastSurrogateSeedAt = 0
        overlay.lastSurrogateWorldX = nil
        overlay.lastSurrogateWorldY = nil
        if wasSurrogate then
            NS.Log(
                "Native overlay surrogate released",
                tostring(mapID),
                tostring(x),
                tostring(y),
                target.title or "",
                tostring(realDistance)
            )
        end
    end

    return mapID, x, y, sig
end

local function ShouldUseSurrogateHost(realDistance)
    if type(realDistance) ~= "number" or realDistance <= 0 then
        return false
    end

    if overlay.surrogateActive and overlay.surrogateTargetSig == target.sig then
        return realDistance > SURROGATE_EXIT_DISTANCE
    end

    return realDistance > SURROGATE_ENTER_DISTANCE
end

local function ResolveRealTargetDistance(targetMapID, targetX, targetY)
    local realDistance = type(derived.distance) == "number" and derived.distance or GetTargetDistance()
    if type(realDistance) == "number" and realDistance > 0 then
        return realDistance
    end

    local sourceMapID = type(target.mapID) == "number" and target.mapID or targetMapID
    local sourceX = type(target.x) == "number" and target.x or targetX
    local sourceY = type(target.y) == "number" and target.y or targetY
    realDistance = GetPlayerWorldDistance and GetPlayerWorldDistance(sourceMapID, sourceX, sourceY)
    if type(realDistance) == "number" and realDistance > 0 then
        return realDistance
    end

    if overlay.surrogateActive and overlay.surrogateTargetSig == target.sig then
        return overlay.surrogateRealDistance
    end
end

local function ShouldReevaluateNativeHost(hostReady, realDistance)
    if not hostReady then
        return true
    end

    if overlay.lastEnsureSig ~= target.sig then
        return true
    end

    local playerMapID = GetPlayerMapID()
    if overlay.lastEnsurePlayerMapID ~= playerMapID then
        return true
    end

    if overlay.surrogateActive and overlay.surrogateTargetSig == target.sig then
        if not ShouldUseSurrogateHost(realDistance) then
            return true
        end

        if overlay.seededHostSig == nil then
            return true
        end

        local now = GetTime()
        if (now - (overlay.lastSurrogateSeedAt or 0)) < SURROGATE_RESEED_COOLDOWN then
            return false
        end

        if type(realDistance) ~= "number" or type(overlay.surrogateRealDistance) ~= "number" then
            return true
        end

        return math.abs(realDistance - overlay.surrogateRealDistance) >= SURROGATE_RESEED_MIN_WORLD_DELTA
    end

    if IsSurrogateRejectionFresh(target.sig, playerMapID) then
        return false
    end

    return ShouldUseSurrogateHost(realDistance)
end

local function IsTargetWithinNativeNavReach(targetMapID)
    -- Project the player's world position into the target's UI map. If both
    -- coords land within [0,1] (± tolerance), Blizzard's native nav can route
    -- the original waypoint without help — overriding with a surrogate would
    -- yank the host closer to the starting map for no benefit. Returns
    -- false on any API hiccup so we stay conservative and keep the surrogate.
    if type(targetMapID) ~= "number" then
        return false
    end
    if type(C_Map) ~= "table" or type(C_Map.GetMapPosFromWorldPos) ~= "function"
        or type(CreateVector2D) ~= "function"
    then
        return false
    end

    local playerMapID, playerX, playerY = NS.GetPlayerMapPosition()
    if type(playerMapID) ~= "number" or type(playerX) ~= "number" or type(playerY) ~= "number" then
        return false
    end

    local pWMap, pWX, pWY = NS.GetWorldPositionFromMapCoords(playerMapID, playerX, playerY)
    if type(pWMap) ~= "number" or type(pWX) ~= "number" or type(pWY) ~= "number" then
        return false
    end

    local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, pWMap, CreateVector2D(pWX, pWY), targetMapID)
    if not ok or type(pos) ~= "table" or type(pos.x) ~= "number" or type(pos.y) ~= "number" then
        return false
    end

    local low = -SURROGATE_NATIVE_NAV_BOUNDS_TOLERANCE
    local high = 1 + SURROGATE_NATIVE_NAV_BOUNDS_TOLERANCE
    return pos.x >= low and pos.x <= high and pos.y >= low and pos.y <= high
end

local _surrogateDiagLastSig
local _surrogateDiagLastPlayerMap

local function _SurrogateDiagSafeMapInfo(mapID)
    if type(C_Map) ~= "table" or type(C_Map.GetMapInfo) ~= "function" or type(mapID) ~= "number" then
        return nil
    end
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    if ok then return info end
end
local function _SurrogateDiagSafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, res = pcall(fn, ...)
    if ok then return res end
end
local function _SurrogateDiagFmt(v)
    if type(v) ~= "number" then return "-" end
    return string.format("%.3f", v)
end
local function _SurrogateDiagProject(worldMapID, worldX, worldY, preferredMapID)
    if type(C_Map) ~= "table" or type(C_Map.GetMapPosFromWorldPos) ~= "function"
        or type(CreateVector2D) ~= "function"
        or type(worldMapID) ~= "number"
        or type(worldX) ~= "number" or type(worldY) ~= "number"
    then
        return nil, nil, nil
    end
    local vec = CreateVector2D(worldX, worldY)
    local ok, id, pos
    if type(preferredMapID) == "number" then
        ok, id, pos = pcall(C_Map.GetMapPosFromWorldPos, worldMapID, vec, preferredMapID)
    else
        ok, id, pos = pcall(C_Map.GetMapPosFromWorldPos, worldMapID, vec)
    end
    if not ok then return nil, nil, nil end
    local x, y
    if pos then
        x, y = pos.x, pos.y
    end
    return id, x, y
end

local function LogSurrogateDecisionDiagnostic(targetMapID, targetX, targetY, realDistance)
    if not NS.Runtime.debug then return end
    -- Only fire near/above the surrogate-trigger threshold so we don't burn the gate
    -- on stale derived.distance values from a previous route step.
    if type(realDistance) ~= "number" or realDistance <= SURROGATE_ENTER_DISTANCE then
        return
    end

    local playerMapID = GetPlayerMapID()
    if _surrogateDiagLastSig == target.sig and _surrogateDiagLastPlayerMap == playerMapID then
        return
    end
    _surrogateDiagLastSig = target.sig
    _surrogateDiagLastPlayerMap = playerMapID

    local playerInfo = _SurrogateDiagSafeMapInfo(playerMapID)
    local targetInfo = _SurrogateDiagSafeMapInfo(targetMapID)
    local playerContinent = GetMapContinentAncestor(playerMapID)
    local targetContinent = GetMapContinentAncestor(targetMapID)

    local playerMapPosID, playerX, playerY = NS.GetPlayerMapPosition()
    local pWMap, pWX, pWY
    if type(playerMapPosID) == "number" and type(playerX) == "number" and type(playerY) == "number" then
        pWMap, pWX, pWY = NS.GetWorldPositionFromMapCoords(playerMapPosID, playerX, playerY)
    end
    local tWMap, tWX, tWY = NS.GetWorldPositionFromMapCoords(targetMapID, targetX, targetY)

    -- Player world pos projected into target's map (preferred=targetMapID).
    -- If pInT_x/y land within [0,1], Blizzard sees the player as "inside" the target's map bounds.
    local pInT_id, pInT_x, pInT_y = _SurrogateDiagProject(pWMap, pWX, pWY, targetMapID)
    -- Target world pos projected into player's map.
    local tInP_id, tInP_x, tInP_y = _SurrogateDiagProject(tWMap, tWX, tWY, playerMapID)
    -- Player world pos resolved with no preferred map — which map does Blizzard naturally pick?
    local pNat_id = _SurrogateDiagProject(pWMap, pWX, pWY, nil)
    -- Target world pos resolved with no preferred map.
    local tNat_id = _SurrogateDiagProject(tWMap, tWX, tWY, nil)

    local canSetTarget = _SurrogateDiagSafeCall(C_Map and C_Map.CanSetUserWaypointOnMap, targetMapID)
    local canSetPlayer = _SurrogateDiagSafeCall(C_Map and C_Map.CanSetUserWaypointOnMap, playerMapID)
    local flyable = _SurrogateDiagSafeCall(IsFlyableArea)
    local inInstance, instanceType = nil, nil
    if type(IsInInstance) == "function" then
        local ok, a, b = pcall(IsInInstance)
        if ok then inInstance, instanceType = a, b end
    end

    NS.Log(
        "Surrogate diag",
        "dist=" .. string.format("%.1f", realDistance),
        "p=" .. tostring(playerMapID),
        "pType=" .. tostring(playerInfo and playerInfo.mapType or "-"),
        "pParent=" .. tostring(playerInfo and playerInfo.parentMapID or "-"),
        "pCont=" .. tostring(playerContinent or "-"),
        "pCanSet=" .. tostring(canSetPlayer),
        "t=" .. tostring(targetMapID),
        "tType=" .. tostring(targetInfo and targetInfo.mapType or "-"),
        "tParent=" .. tostring(targetInfo and targetInfo.parentMapID or "-"),
        "tCont=" .. tostring(targetContinent or "-"),
        "tCanSet=" .. tostring(canSetTarget),
        "flyable=" .. tostring(flyable),
        "inInst=" .. tostring(inInstance),
        "instType=" .. tostring(instanceType or "-"),
        "pWMap=" .. tostring(pWMap or "-"),
        "pWXY=" .. _SurrogateDiagFmt(pWX) .. "/" .. _SurrogateDiagFmt(pWY),
        "tWMap=" .. tostring(tWMap or "-"),
        "tWXY=" .. _SurrogateDiagFmt(tWX) .. "/" .. _SurrogateDiagFmt(tWY),
        "pNat=" .. tostring(pNat_id or "-"),
        "tNat=" .. tostring(tNat_id or "-"),
        "pInT=" .. tostring(pInT_id or "-") .. "@" .. _SurrogateDiagFmt(pInT_x) .. "," .. _SurrogateDiagFmt(pInT_y),
        "tInP=" .. tostring(tInP_id or "-") .. "@" .. _SurrogateDiagFmt(tInP_x) .. "," .. _SurrogateDiagFmt(tInP_y)
    )
end

local function GetSeededHostWaypoint(force)
    local targetMapID, targetX, targetY = RefreshResolvedHostTarget(force)
    if type(targetMapID) ~= "number" or type(targetX) ~= "number" or type(targetY) ~= "number" then
        ClearSeededHostTarget()
        return nil, nil, nil, nil
    end

    local realDistance = ResolveRealTargetDistance(targetMapID, targetX, targetY)
    LogSurrogateDecisionDiagnostic(targetMapID, targetX, targetY, realDistance)
    if not ShouldUseSurrogateHost(realDistance) then
        ClearSurrogateRejection()
        return SetSeededHostTarget(targetMapID, targetX, targetY, realDistance, false)
    end

    -- Fix for cases like Shattrath→Hellfire: if
    -- the player projects into the target's map rect, native nav handles the
    -- original waypoint directly and the surrogate would be a downgrade. Gated
    -- on "a surrogate has NEVER been active for this target," not the live state —
    -- if the surrogate was needed at any point during the journey (e.g.
    -- Bel'ameth→Valdrakken), letting the existing surrogate machinery keep
    -- driving the host preserves turn-around continuity after the natural
    -- distance-based release at the destination.
    if IsTargetWithinNativeNavReach(targetMapID)
        and overlay.surrogateEverActiveForSig ~= target.sig
    then
        ClearSurrogateRejection()
        return SetSeededHostTarget(targetMapID, targetX, targetY, realDistance, false)
    end

    local playerMapID = GetPlayerMapID()
    if IsSurrogateRejectionFresh(target.sig, playerMapID) then
        return SkipUnavailableSurrogateHost(playerMapID)
    end

    local targetContinent = GetMapContinentAncestor(targetMapID)
    local playerContinent = GetMapContinentAncestor(playerMapID)
    if targetContinent and playerContinent and targetContinent ~= playerContinent then
        NS.Log(
            "Native overlay surrogate projection unavailable",
            tostring(target.mapID),
            tostring(target.x),
            tostring(target.y),
            target.title or "",
            tostring(realDistance),
            "reason=continent_mismatch",
            "p=" .. tostring(playerMapID) .. "/" .. tostring(playerContinent),
            "t=" .. tostring(targetMapID) .. "/" .. tostring(targetContinent)
        )
        return SkipUnavailableSurrogateHost(playerMapID)
    end

    local surrogateSourceMapID = type(target.mapID) == "number" and target.mapID or targetMapID
    local surrogateSourceX = type(target.x) == "number" and target.x or targetX
    local surrogateSourceY = type(target.y) == "number" and target.y or targetY
    local surrogateMapID, surrogateX, surrogateY, _, surrogateWorldX, surrogateWorldY,
    surrogateFailureReason, surrogateFailureA, surrogateFailureB, surrogateFailureC, surrogateFailureD =
        ResolveWorldSpaceSurrogateUserWaypoint(
            surrogateSourceMapID,
            surrogateSourceX,
            surrogateSourceY,
            SURROGATE_SEED_DISTANCE,
            targetMapID
        )

    if type(surrogateMapID) ~= "number" or type(surrogateX) ~= "number" or type(surrogateY) ~= "number" then
        local wasFreshRejection = overlay.surrogateRejectedTargetSig == target.sig
            and overlay.surrogateRejectedPlayerMapID == playerMapID
        RecordSurrogateRejection(target.sig, playerMapID)
        if not wasFreshRejection and (not overlay.surrogateActive or overlay.surrogateTargetSig ~= target.sig) then
            NS.Log(
                "Native overlay surrogate projection unavailable",
                tostring(target.mapID),
                tostring(target.x),
                tostring(target.y),
                target.title or "",
                tostring(realDistance),
                "reason=" .. tostring(surrogateFailureReason or "-"),
                tostring(surrogateFailureA or "-"),
                tostring(surrogateFailureB or "-"),
                tostring(surrogateFailureC or "-"),
                tostring(surrogateFailureD or "-")
            )
        end
        return SkipUnavailableSurrogateHost(playerMapID)
    end

    ClearSurrogateRejection()

    surrogateX = StabilizeCoordForUserWaypoint(surrogateX)
    surrogateY = StabilizeCoordForUserWaypoint(surrogateY)

    local surrogateSig = Signature(surrogateMapID, surrogateX, surrogateY)
    if overlay.surrogateActive and overlay.surrogateTargetSig == target.sig then
        if surrogateSig == overlay.seededHostSig then
            overlay.surrogateRealDistance = realDistance
            return overlay.seededHostMapID, overlay.seededHostX, overlay.seededHostY, overlay.seededHostSig
        end

        local now = GetTime()
        if (now - (overlay.lastSurrogateSeedAt or 0)) < SURROGATE_RESEED_COOLDOWN then
            overlay.surrogateRealDistance = realDistance
            return overlay.seededHostMapID, overlay.seededHostX, overlay.seededHostY, overlay.seededHostSig
        end

        if type(overlay.lastSurrogateWorldX) == "number" and type(overlay.lastSurrogateWorldY) == "number" then
            local dx = surrogateWorldX - overlay.lastSurrogateWorldX
            local dy = surrogateWorldY - overlay.lastSurrogateWorldY
            if math.sqrt(dx * dx + dy * dy) < SURROGATE_RESEED_MIN_WORLD_DELTA then
                overlay.surrogateRealDistance = realDistance
                return overlay.seededHostMapID, overlay.seededHostX, overlay.seededHostY, overlay.seededHostSig
            end
        end
    end

    return SetSeededHostTarget(
        surrogateMapID,
        surrogateX,
        surrogateY,
        realDistance,
        true,
        surrogateWorldX,
        surrogateWorldY
    )
end

local function GetRouteValidationTargetForPlayerMap(playerMapID)
    if type(playerMapID) ~= "number" or not target.active then
        return nil, nil, nil
    end

    local seededMapID, seededX, seededY = overlay.seededHostMapID, overlay.seededHostX, overlay.seededHostY
    if playerMapID == seededMapID then
        return seededMapID, seededX, seededY
    end

    if overlay.surrogateActive then
        return nil, nil, nil
    end

    if playerMapID == target.mapID then
        return target.mapID, target.x, target.y
    end

    local hostMapID, hostX, hostY = RefreshResolvedHostTarget(false)
    if playerMapID == hostMapID then
        return hostMapID, hostX, hostY
    end

    return nil, nil, nil
end

-- ============================================================
-- Route validation
-- ============================================================

local function FormatModeTraceValue(value)
    if value == nil then
        return "nil"
    end
    if type(value) == "number" then
        return string.format("%.4f", value)
    end
    return tostring(value)
end

local function LogResolveModeDecision(mode, reason, ...)
    if not NS.Runtime.debug then
        return
    end
    if reason == "clamped" or reason == "clamped_navigator_disabled" then
        return
    end

    local sig = target.sig or "nil"
    if overlay.lastLogSig == sig
        and overlay.lastLogMode == mode
        and overlay.lastLogReason == reason then
        return
    end

    overlay.lastLogSig = sig
    overlay.lastLogMode = mode
    overlay.lastLogReason = reason

    local messageParts = {
        "Native overlay mode",
        tostring(mode or "nil"),
        tostring(reason or "nil"),
    }
    for i = 1, select("#", ...) do
        messageParts[#messageParts + 1] = FormatModeTraceValue(select(i, ...))
    end
    NS.Log(unpack(messageParts))
end

local function GetSameMapRouteEquivalenceReason(validationX, validationY, nextX, nextY, waypointDescription)
    if target.kind ~= "route" then
        return
    end

    local normalizedTargetTitle = NormalizeWaypointTitle(target.title)
    local normalizedWaypointDescription = NormalizeWaypointTitle(waypointDescription)

    if not overlay.surrogateActive
        and type(normalizedTargetTitle) == "string"
        and normalizedTargetTitle ~= ""
        and normalizedTargetTitle == normalizedWaypointDescription
    then
        return "same_map_route_title_match"
    end

    if type(validationX) ~= "number" or type(validationY) ~= "number"
        or type(nextX) ~= "number" or type(nextY) ~= "number"
    then
        return
    end

    local dx = validationX - nextX
    local dy = validationY - nextY
    if (dx * dx + dy * dy) <= (SAME_MAP_ROUTE_MATCH_TOLERANCE * SAME_MAP_ROUTE_MATCH_TOLERANCE) then
        return "same_map_route_near_match"
    end
end

local function GetNativeHostRouteValidation()
    if not target.active then
        return false, "inactive", nil, nil, nil, nil
    end
    local playerMapID = GetPlayerMapID()
    if type(playerMapID) ~= "number" then
        return false, "no_player_map", nil, nil, nil, nil
    end

    local nextX, nextY, waypointDescription = C_Navigation.GetNextWaypointForMap(playerMapID)
    if not IsReadableNavigationNumber(nextX) or not IsReadableNavigationNumber(nextY) then
        nextX, nextY = nil, nil
    end
    if issecretvalue and issecretvalue(waypointDescription) then waypointDescription = nil end
    local validationMapID, validationX, validationY = GetRouteValidationTargetForPlayerMap(playerMapID)
    local navUsable = HasUsableCachedNavTarget()
    if type(validationMapID) == "number" then
        if type(nextX) ~= "number" or type(nextY) ~= "number" then
            if navUsable then
                return true, "same_map_no_next_waypoint", playerMapID, nextX, nextY, waypointDescription
            end
            return false, "same_map_missing_next_waypoint", playerMapID, nextX, nextY, waypointDescription
        end

        local exactMatch = IsSameWaypoint(playerMapID, nextX, nextY, validationMapID, validationX, validationY)
        if exactMatch then
            return true, "same_map_exact_match", playerMapID, nextX, nextY, waypointDescription
        end

        local routeEquivalenceReason = GetSameMapRouteEquivalenceReason(
            validationX,
            validationY,
            nextX,
            nextY,
            waypointDescription
        )
        if routeEquivalenceReason then
            return true, routeEquivalenceReason, playerMapID, nextX, nextY, waypointDescription
        end

        return false, "same_map_next_waypoint_mismatch", playerMapID, nextX, nextY, waypointDescription
    end

    local valid = type(nextX) == "number" and type(nextY) == "number" and waypointDescription ~= nil
    if valid then
        return true, "cross_map_has_next_waypoint", playerMapID, nextX, nextY, waypointDescription
    end

    -- Some routed cross-map legs keep a live navigation frame even when
    -- GetNextWaypointForMap(playerMapID) does not report a player-map waypoint.
    if navUsable then
        return true, "cross_map_nav_frame_fallback", playerMapID, nextX, nextY, waypointDescription
    end

    return false, "cross_map_missing_next_waypoint", playerMapID, nextX, nextY, waypointDescription
end

local function IsNativeHostRouteValid()
    local valid = GetNativeHostRouteValidation()
    return valid
end

local function MarkNativeRouteProbe(valid, playerMapID)
    overlay.routeProbeSig = target.sig
    overlay.routeProbePlayerMapID = playerMapID
    overlay.routeProbeValid = valid == true
end

ClearNativeRouteMismatchBlock = function()
    overlay.routeMismatchBlockSig = nil
    overlay.routeMismatchBlockPlayerMapID = nil
    overlay.routeMismatchBlockReason = nil
    overlay.routeMismatchBlockAt = nil
end

local function MarkNativeRouteMismatchBlock(reason, playerMapID)
    overlay.routeMismatchBlockSig = target.sig
    overlay.routeMismatchBlockPlayerMapID = playerMapID
    overlay.routeMismatchBlockReason = reason
    overlay.routeMismatchBlockAt = GetTime()
end

local function IsNativeRouteMismatchBlocked()
    if overlay.routeMismatchBlockSig ~= target.sig then
        return false
    end
    if GetTime() - (overlay.routeMismatchBlockAt or 0) >= ROUTE_MISMATCH_BLOCK_SECONDS then
        ClearNativeRouteMismatchBlock()
        return false
    end
    local playerMapID = GetPlayerMapID()
    return type(playerMapID) == "number" and overlay.routeMismatchBlockPlayerMapID == playerMapID
end

local function IsNativeHostRouteProbeBlocked()
    if HasUsableCachedNavTarget() then
        return false
    end

    if overlay.routeProbeValid ~= false or overlay.routeProbeSig ~= target.sig then
        return false
    end

    local playerMapID = GetPlayerMapID()
    return type(playerMapID) == "number" and overlay.routeProbePlayerMapID == playerMapID
end

local function IsFreshNativeHostRouteSettle(reason)
    if FRESH_HOST_SETTLE_FAILURE_REASON[reason] ~= true then
        return false
    end
    if overlay.lastEnsureSig ~= target.sig then
        return false
    end
    return (GetTime() - (overlay.lastEnsureTime or 0)) < FRESH_HOST_ROUTE_SETTLE_SECONDS
end

local function ShouldThrottleNativeHostEnsure(targetMapID, targetX, targetY)
    local now = GetTime()
    if overlay.lastEnsureSig ~= target.sig then
        return false
    end
    if not IsSameWaypoint(targetMapID, targetX, targetY, overlay.lastEnsureMapID, overlay.lastEnsureX, overlay.lastEnsureY) then
        return false
    end

    return (now - (overlay.lastEnsureTime or 0)) < HOST_RESEED_COOLDOWN
end

local function RecordNativeHostEnsure(targetMapID, targetX, targetY)
    overlay.lastEnsureSig = target.sig
    overlay.lastEnsureMapID = targetMapID
    overlay.lastEnsureX = targetX
    overlay.lastEnsureY = targetY
    overlay.lastEnsureTime = GetTime()
    overlay.lastEnsurePlayerMapID = GetPlayerMapID()
end

local function IsNativeHostFullySatisfied(targetMapID, targetX, targetY)
    local currentMapID, currentX, currentY = GetCurrentUserWaypoint()

    local hostMatches = IsSameWaypoint(targetMapID, targetX, targetY, overlay.hostMapID, overlay.hostX, overlay.hostY)
    local userWaypointMatches = IsSameWaypoint(targetMapID, targetX, targetY, currentMapID, currentX, currentY)
    local superTracked = C_SuperTrack.IsSuperTrackingUserWaypoint()

    return hostMatches and userWaypointMatches and superTracked
end

local function IsNativeSpecialTravelSuppressed()
    local specialTravelSig = GetActiveSpecialActionSignature()
    local active = IsActiveSpecialActionPresenting()
    if active then
        overlay.lastSpecialTravelAt = GetTime()
        overlay.lastSpecialTravelSig = specialTravelSig
        return true
    end
    return GetTime() - (overlay.lastSpecialTravelAt or 0) < SPECIAL_TRAVEL_SUPPRESS_HYSTERESIS
end

-- ============================================================
-- Navigation host lifecycle
-- ============================================================

local function YieldToCorpseNavigation()
    if not M.CorpseOwnsNavigationFrame() then return false end
    if overlay.hostMapID then ClearNativeNavigationHost() end
    return true
end

local function MatchesCorpsePosition(mapID, x, y, expectedX, expectedY)
    if not IsReadableNavigationNumber(x) or not IsReadableNavigationNumber(y) or (x == 0 and y == 0)
        or not IsReadableNavigationNumber(expectedX) or not IsReadableNavigationNumber(expectedY) then
        return false
    end
    if IsSameWaypoint(mapID, x, y, mapID, expectedX, expectedY) then return true end
    local worldID, wx, wy = NS.GetWorldPositionFromMapCoords(mapID, x, y)
    local expectedID, ex, ey = NS.GetWorldPositionFromMapCoords(mapID, expectedX, expectedY)
    if not worldID or worldID ~= expectedID then return false end
    local dx, dy = wx - ex, wy - ey
    return dx * dx + dy * dy <= CORPSE_MATCH_YARDS * CORPSE_MATCH_YARDS
end

local function VerifyCorpsePosition(playerMapID)
    local getCorpse = C_DeathInfo and C_DeathInfo.GetCorpseMapPosition
    if type(getCorpse) ~= "function" then return false end
    local ok, position = pcall(getCorpse, target.mapID)
    if not ok then return false end
    local x, y = NS.Internal.ReadMapPositionCoords(position)
    if not MatchesCorpsePosition(target.mapID, x, y, target.x, target.y) then return false end

    -- Some clients return no next map point for the corpse. A point they do
    -- report must still lead to the body before we can label the frame.
    local getNextWaypoint = C_Navigation.GetNextWaypointForMap
    if playerMapID and type(getNextWaypoint) == "function" then
        local nextX, nextY = getNextWaypoint(playerMapID)
        -- An unreadable point cannot confirm that the frame leads to the corpse.
        if issecretvalue and (issecretvalue(nextX) or issecretvalue(nextY)) then return false end
        if type(nextX) == "number" and type(nextY) == "number" and (nextX ~= 0 or nextY ~= 0) then
            if playerMapID ~= target.mapID then
                x, y = NS.ProjectWaypointOntoMap(target.mapID, x, y, playerMapID)
            end
            return MatchesCorpsePosition(playerMapID, nextX, nextY, x, y)
        end
    end
    return true
end

local function IsCorpseFrameVerified()
    if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or not HasUsableCachedNavTarget() then
        return false
    end
    local playerMapID = GetPlayerMapID()
    local proof = overlay.corpseFrameProof
    if not proof or proof.destination ~= target.contentSnapshot or proof.frame ~= overlay.cachedNavFrame
        or proof.playerMapID ~= playerMapID then
        proof = { destination = target.contentSnapshot, frame = overlay.cachedNavFrame, playerMapID = playerMapID }
        overlay.corpseFrameProof = proof
    end
    if proof.verified then return true end
    local now = GetTime()
    if not proof.retryAt or now >= proof.retryAt then
        proof.verified = VerifyCorpsePosition(playerMapID)
        proof.retryAt = now + CORPSE_FRAME_RETRY_SECONDS
    end
    return proof.verified == true
end

local function EnsureNativeNavigationHost()
    local churn = NS.State.churn
    if churn and churn.active then
        churn.ensureHost = churn.ensureHost + 1
    end
    if not target.active then
        return false
    end
    if YieldToCorpseNavigation() or overlay.usingCorpseFrame then return false end
    if IsNativeSpecialTravelSuppressed() then
        ClearNativeNavigationHost()
        return false
    end

    -- Cheap gates first: bail before running the expensive seeded-host resolution
    -- remap when the probe is blocked or we're inside the reseed cooldown for the
    -- same target signature.
    if IsNativeHostRouteProbeBlocked() then
        return false
    end
    if IsNativeRouteMismatchBlocked() then
        return false
    end

    local nowForSig = GetTime()
    if overlay.lastEnsureSig == target.sig
        and (nowForSig - (overlay.lastEnsureTime or 0)) < HOST_RESEED_COOLDOWN
    then
        if churn and churn.active then
            churn.hostThrottled = churn.hostThrottled + 1
        end
        return IsNativeNavigationHostReady()
    end

    local targetMapID, targetX, targetY = GetSeededHostWaypoint(false)
    if not (type(targetMapID) == "number" and type(targetX) == "number" and type(targetY) == "number") then
        return false
    end

    if not IsCurrentMapInstanceWaypointCapable(targetMapID) then
        if not ProbeInstanceWaypointCapability(targetMapID, targetX, targetY, target.title) then
            return false
        end
    end

    if IsNativeHostFullySatisfied(targetMapID, targetX, targetY) then
        overlay.hostTargetSig = target.sig
        RecordNativeHostEnsure(targetMapID, targetX, targetY)
        ApplySuperTrackedFrameVisibility()
        return true
    end

    if ShouldThrottleNativeHostEnsure(targetMapID, targetX, targetY) then
        if churn and churn.active then
            churn.hostThrottled = churn.hostThrottled + 1
        end
        return IsNativeNavigationHostReady()
    end

    RecordNativeHostEnsure(targetMapID, targetX, targetY)

    if not TrySetNativeHostWaypoint(targetMapID, targetX, targetY, target.title) then
        ClearNativeNavigationHost()
        NS.Log("Native overlay host unavailable", tostring(target.mapID), tostring(target.x), tostring(target.y))
        return false
    end

    overlay.hostTargetSig = target.sig
    overlay.hostMapID = targetMapID
    overlay.hostX = targetX
    overlay.hostY = targetY
    overlay.routeProbeSig = nil
    overlay.routeProbePlayerMapID = nil
    overlay.routeProbeValid = nil

    if not C_SuperTrack.IsSuperTrackingUserWaypoint() then
        if type(NS.WithInternalSuperTrackMutation) == "function" then
            NS.WithInternalSuperTrackMutation(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        else
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
        NS.Log("Native overlay host supertrack", "true")
        if not C_SuperTrack.IsSuperTrackingUserWaypoint() then
            -- Map immediately rejected the supertrack — it does not support user waypoint
            -- navigation. Clear the host state we just recorded and block further retries
            -- until the player changes maps or the target changes.
            ClearNativeNavigationHost()
            local playerMapID = GetPlayerMapID()
            if type(playerMapID) == "number" then
                MarkNativeRouteProbe(false, playerMapID)
            end
            NS.Log("Native overlay host supertrack rejected — map unsupported, probe blocked")
            return false
        end
    end

    ApplySuperTrackedFrameVisibility()
    return true
end

ClearNativeNavigationHost = function()
    local hostMapID, hostX, hostY = overlay.hostMapID, overlay.hostX, overlay.hostY
    overlay.hostTargetSig = nil
    overlay.hostMapID = nil
    overlay.hostX = nil
    overlay.hostY = nil
    overlay.lastEnsurePlayerMapID = nil
    ClearSeededHostTarget()
    ResetNavigatorClampState()
    overlay.routeProbeSig = nil
    overlay.routeProbePlayerMapID = nil
    overlay.routeProbeValid = nil
    if not (type(hostMapID) == "number" and type(hostX) == "number" and type(hostY) == "number") then
        return
    end

    local currentMapID, currentX, currentY = GetCurrentUserWaypoint()
    if not IsSameWaypoint(hostMapID, hostX, hostY, currentMapID, currentX, currentY) then
        return
    end

    ReleaseUserWaypoint(hostMapID, hostX, hostY)
    NS.Log("Native overlay host released", tostring(hostMapID), tostring(hostX), tostring(hostY))
    ApplySuperTrackedFrameVisibility()
end

-- Called by NAVIGATION_FRAME_CREATED event: WoW has a routable path to target.
function NS.OnNativeNavFrameCreated()
    overlay.cachedNavFrame = C_Navigation.GetFrame()
    overlay.corpseFrameProof = nil
    overlay.routeProbeSig = nil
    overlay.routeProbePlayerMapID = nil
    overlay.routeProbeValid = nil
    if M.CorpseOwnsNavigationFrame() or overlay.usingCorpseFrame then
        NS.UpdateNativeWorldOverlay()
        return
    end
    local targetMapID, targetX, targetY = GetSeededHostWaypoint(false)
    if target.active and type(targetMapID) == "number" then
        SetInstanceCapability(targetMapID, true, false)
    end
    if target.active and overlay.cachedNavFrame then
        if not IsNativeHostFullySatisfied(targetMapID, targetX, targetY) then
            EnsureNativeNavigationHost()
        else
            ApplySuperTrackedFrameVisibility()
        end
        NS.UpdateNativeWorldOverlay()
    end
end

-- Called by NAVIGATION_FRAME_DESTROYED event: no routable path, hide everything.
function NS.OnNativeNavFrameDestroyed()
    overlay.cachedNavFrame = nil
    overlay.corpseFrameProof = nil
    -- On resurrection the priority can change before the corpse frame is
    -- destroyed. Its disappearance says nothing about the next user waypoint.
    if not overlay.hostMapID or M.CorpseOwnsNavigationFrame() or overlay.usingCorpseFrame then
        NS.UpdateNativeWorldOverlay()
        return
    end
    local targetMapID = GetSeededHostWaypoint(false)
    if target.active and type(targetMapID) == "number" then
        local allowed, pending = GetCurrentInstanceCapability(targetMapID)
        if pending then
            SetInstanceCapability(targetMapID, false, false)
        elseif allowed == nil then
            ResetInstanceCapabilityForMap(targetMapID)
        end
    end
    local deferFailedProbe = target.active and IsFreshNativeHostRouteSettle("navigation_frame_destroyed")
    ClearNativeNavigationHost()
    local playerMapID = GetPlayerMapID()
    if target.active and type(playerMapID) == "number" and not deferFailedProbe then
        MarkNativeRouteProbe(false, playerMapID)
    end
    NS.UpdateNativeWorldOverlay()
end

IsNativeNavigationHostReady = function()
    local hostMapID, hostX, hostY = overlay.hostMapID, overlay.hostX, overlay.hostY
    if not (type(hostMapID) == "number" and type(hostX) == "number" and type(hostY) == "number") then
        return false
    end

    return C_SuperTrack.IsSuperTrackingUserWaypoint()
end

-- ============================================================
-- Mode resolution
-- ============================================================

local function ExitHidden(reason, ...)
    ResetNavigatorClampState()
    overlay.arrivalHideActive = false
    LogResolveModeDecision("hidden", reason, ...)
    return "hidden"
end

local function ConfirmUserWaypointHost()
    local hostReady = IsNativeNavigationHostReady()
    local shouldReevaluateHost = not IsNativeHostRouteProbeBlocked()
        and ShouldReevaluateNativeHost(hostReady, derived.distance)
    if shouldReevaluateHost then
        EnsureNativeNavigationHost()
        hostReady = IsNativeNavigationHostReady()
    end
    if not hostReady then
        local churn = NS.State.churn
        if churn and churn.active then
            churn.hostNotReady = churn.hostNotReady + 1
        end
        return nil, ExitHidden("host_not_ready", overlay.hostMapID, overlay.hostX, overlay.hostY)
    end

    -- No nav frame means WoW cannot route to this target — stay hidden.
    if not overlay.cachedNavFrame then
        return nil, ExitHidden("no_nav_frame", target.mapID, target.x, target.y)
    end

    local routeValid, routeReason, playerMapID, nextX, nextY, waypointDescription = GetNativeHostRouteValidation()
    local deferFailedProbe = not routeValid and IsFreshNativeHostRouteSettle(routeReason)
    if type(playerMapID) == "number" and not deferFailedProbe then
        MarkNativeRouteProbe(routeValid, playerMapID)
    end
    if not routeValid then
        if routeReason == "same_map_next_waypoint_mismatch" then
            MarkNativeRouteMismatchBlock(routeReason, playerMapID)
        end
        return nil, ExitHidden("route_invalid", routeReason, playerMapID, nextX, nextY, waypointDescription,
            target.mapID, target.x, target.y)
    end
    ClearNativeRouteMismatchBlock()
    return true
end

local function ResolveMode()
    local corpseOwnsFrame = YieldToCorpseNavigation()
    if not target.active or not UIParent:IsShown() then
        return ExitHidden(not target.active and "inactive_target" or "ui_hidden")
    end
    if corpseOwnsFrame then
        if not overlay.usingCorpseFrame then return ExitHidden("corpse_owns_frame") end
        if not IsCorpseFrameVerified() then return ExitHidden("corpse_frame_unverified") end
    elseif overlay.usingCorpseFrame then
        return ExitHidden("corpse_tracking_ended")
    end

    derived.distance = GetTargetDistance()
    UpdateArrivalState(derived.distance)

    if IsNativeSpecialTravelSuppressed() then
        ClearNativeNavigationHost()
        return ExitHidden("special_travel")
    end

    if not corpseOwnsFrame then
        local ready, mode = ConfirmUserWaypointHost()
        if not ready then return mode end
    end

    local navFrame, anchorFrame, anchorX, anchorY = ResolvePlacementAnchor()
    if corpseOwnsFrame and (not anchorX or not anchorY) then return ExitHidden("corpse_anchor_unavailable") end
    derived.navFrame = navFrame
    derived.anchorFrame = anchorFrame

    if not anchorX or not anchorY then
        anchorX, anchorY = overlay.lastAnchorX, overlay.lastAnchorY
    else
        overlay.lastAnchorX, overlay.lastAnchorY = anchorX, anchorY
    end
    derived.anchorX, derived.anchorY = anchorX, anchorY

    local hideBase = _settings.worldOverlayHideDistance
    local hideThreshold = hideBase
    if type(derived.distance) == "number" and derived.distance <= hideThreshold then
        overlay.arrivalHideActive = true
        LogResolveModeDecision("hidden", "hide_distance", derived.distance, hideThreshold)
        return "hidden"
    end
    overlay.arrivalHideActive = false

    local navFrameForClamp = derived.anchorFrame
    local isClamped = ResolveNavigatorClampState(navFrameForClamp, anchorX, anchorY)

    if isClamped then
        if _settings.worldOverlayNavigatorShow and anchorX and anchorY then
            LogResolveModeDecision("navigator", "clamped", anchorX, anchorY, derived.distance)
            return "navigator"
        end
        LogResolveModeDecision("hidden", "clamped_navigator_disabled", anchorX, anchorY)
        return "hidden"
    end

    local pinpointBase = _settings.worldOverlayPinpointDistance
    local pinpointThreshold = pinpointBase
    if type(derived.distance) == "number" and derived.distance <= pinpointThreshold then
        if _settings.worldOverlayPinpointMode == "disabled" then
            LogResolveModeDecision("hidden", "pinpoint_disabled", derived.distance, pinpointThreshold)
            return "hidden"
        end
        LogResolveModeDecision("pinpoint", "within_pinpoint_distance", derived.distance,
            pinpointThreshold)
        return "pinpoint"
    end

    if _settings.worldOverlayWaypointMode == "disabled" then
        LogResolveModeDecision("hidden", "waypoint_disabled", derived.distance)
        return "hidden"
    end
    LogResolveModeDecision("waypoint", "default", derived.distance)
    return "waypoint"
end

local function GetHoverMultiplier()
    if overlay.hovered and _settings.worldOverlayFadeOnHover then
        return HOVER_FADE_ALPHA
    end
    return HOVER_FADE_RESTORE
end

M.IsWaypointPinpointTransition = IsWaypointPinpointTransition
M.StartModeTransition = StartModeTransition
M.GetNavigatorAngle = GetNavigatorAngle
M.GetShownFrameCenter = GetShownFrameCenter
M.UpdateCachedNavFrame = UpdateCachedNavFrame
M.ResolvePlacementAnchor = ResolvePlacementAnchor
M.GetRootScreenOrigin = GetRootScreenOrigin
M.IsSameWaypoint = IsSameWaypoint
M.TrySetNativeHostWaypoint = TrySetNativeHostWaypoint
M.GetStableTargetWaypoint = GetStableTargetWaypoint
M.ClearResolvedHostTarget = ClearResolvedHostTarget
M.RefreshResolvedHostTarget = RefreshResolvedHostTarget
M.IsNativeSpecialTravelSuppressed = IsNativeSpecialTravelSuppressed
M.IsNativeHostRouteValid = IsNativeHostRouteValid
M.IsNativeNavigationHostReady = IsNativeNavigationHostReady
M.EnsureNativeNavigationHost = EnsureNativeNavigationHost
M.ResolveMode = ResolveMode
M.GetHoverMultiplier = GetHoverMultiplier
M.ClearNativeNavigationHost = ClearNativeNavigationHost
M.IsCurrentMapInstanceWaypointCapable = IsCurrentMapInstanceWaypointCapable
M.ProbeInstanceWaypointCapability = ProbeInstanceWaypointCapability
