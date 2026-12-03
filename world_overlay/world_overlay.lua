local NS = _G.AzerothWaypointNS
local C = NS.Constants
local state = NS.State
local native = NS.Internal.WorldOverlay

---@class AWPCorpseOverlayDestination
---@field mapID number
---@field x number
---@field y number
---@field title string
---@field routeGoalMapID number
---@field routeLegKind "destination"
---@field sourceAddon string?
---@field mirrorTitle string
---@field semanticKind "corpse"
---@field iconHintKind "corpse"
---@field iconHint "corpse"
---@field contentSig string?
---@field overlaySig string

---@class AWPWorldOverlaySnapshot
---@field routeLegKind string?
---@field corpseDestination AWPCorpseOverlayDestination?

---@class AWPWorldOverlayState
---@field backend string
---@field uid table?
---@field mapID number?
---@field x number?
---@field y number?
---@field title string?
---@field source string?
---@field kind string?
---@field contentSnapshot AWPWorldOverlaySnapshot?

-- ============================================================
-- State initialization
-- ============================================================

state.worldOverlay = state.worldOverlay or {
    backend = C.WORLD_OVERLAY_BACKEND_NONE,
    uid = nil,
    mapID = nil,
    x = nil,
    y = nil,
    title = nil,
    source = nil,
    kind = nil,
    contentSnapshot = nil,
}

---@type AWPWorldOverlayState
local overlay = state.worldOverlay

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

-- ============================================================
-- Internal helpers
-- ============================================================

local function ResolveBackend()
    if not NS.IsWorldOverlayEnabled() then
        return C.WORLD_OVERLAY_BACKEND_NONE
    end
    if type(NS.IsWorldOverlayCombatHidden) == "function" and NS.IsWorldOverlayCombatHidden() then
        return C.WORLD_OVERLAY_BACKEND_NONE
    end

    return C.WORLD_OVERLAY_BACKEND_NATIVE
end

local function ClearNativeBackend()
    NS.ClearNativeWorldOverlay()
end

local function ApplyCurrentTarget()
    local phase = StartChurnPhase()
    local backend = ResolveBackend()
    if overlay.backend ~= backend then
        if overlay.backend == C.WORLD_OVERLAY_BACKEND_NATIVE then
            ClearNativeBackend()
        end
        overlay.backend = backend
    end

    if backend == C.WORLD_OVERLAY_BACKEND_NONE then
        ClearNativeBackend()
        EndChurnPhase("phaseWorldOverlayKB", phase)
        return
    end

    if not (overlay.uid and overlay.mapID and overlay.x and overlay.y) then
        if backend == C.WORLD_OVERLAY_BACKEND_NATIVE then
            ClearNativeBackend()
        end
        EndChurnPhase("phaseWorldOverlayKB", phase)
        return
    end

    local snapshot = overlay.contentSnapshot
    local corpseOwnsFrame = snapshot and snapshot.corpseDestination and native.CorpseOwnsNavigationFrame()
    local corpse = snapshot and corpseOwnsFrame and (snapshot.routeLegKind == "destination"
        or NS.GetWorldOverlaySetting("worldOverlayShowCorpseDuringWalking")) and snapshot.corpseDestination or nil

    if not corpseOwnsFrame and type(C_Map) == "table" and type(C_Map.CanSetUserWaypointOnMap) == "function"
        and not C_Map.CanSetUserWaypointOnMap(overlay.mapID)
    then
        ClearNativeBackend()
        EndChurnPhase("phaseWorldOverlayKB", phase)
        return
    end

    -- Continent/world/cosmic maps are too coarse for interior locations.
    -- Farstrider can supply continent-level mapIDs (e.g. Eastern Kingdoms = 13)
    -- for indoor destinations like the Wizard's Sanctum, those coordinates have
    -- nav geometry outdoors but the destination is inside, so the overlay fires
    -- incorrectly. Suppress it whenever the leg map is continent-or-higher AND
    -- the player is currently indoors.
    local mapID = corpse and corpse.mapID or overlay.mapID
    if type(NS.IsMapContinentOrHigher) == "function"
        and NS.IsMapContinentOrHigher(mapID)
        and type(IsIndoors) == "function" and IsIndoors()
    then
        ClearNativeBackend()
        EndChurnPhase("phaseWorldOverlayKB", phase)
        return
    end

    if backend == C.WORLD_OVERLAY_BACKEND_NATIVE then
        NS.InitializeNativeWorldOverlay()
        if corpse then
            NS.SyncNativeWorldOverlay(corpse, mapID, corpse.x, corpse.y, corpse.title, overlay.source, "corpse", corpse,
                true)
        else
            NS.SyncNativeWorldOverlay(overlay.uid, mapID, overlay.x, overlay.y, overlay.title, overlay.source,
                overlay.kind, snapshot)
        end
    end
    EndChurnPhase("phaseWorldOverlayKB", phase)
end

-- ============================================================
-- Public API
-- ============================================================

function NS.GetWorldOverlayBackend()
    return ResolveBackend()
end

function NS.InitializeWorldOverlay()
    overlay.backend = ResolveBackend()
    if overlay.backend == C.WORLD_OVERLAY_BACKEND_NATIVE then
        NS.InitializeNativeWorldOverlay()
    else
        ClearNativeBackend()
    end
end

function NS.RefreshWorldOverlay()
    local churn = NS.State.churn
    if churn.active then
        churn.refreshWorldOverlay = churn.refreshWorldOverlay + 1
    end
    ApplyCurrentTarget()
end

function NS.SyncWorldOverlay(uid, mapID, x, y, title, source, kind, contentSnapshot)
    overlay.uid = uid
    overlay.mapID = mapID
    overlay.x = x
    overlay.y = y
    overlay.title = title
    overlay.source = source
    overlay.kind = kind
    overlay.contentSnapshot = contentSnapshot
    ApplyCurrentTarget()
end

function NS.ClearWorldOverlay()
    overlay.uid = nil
    overlay.mapID = nil
    overlay.x = nil
    overlay.y = nil
    overlay.title = nil
    overlay.source = nil
    overlay.kind = nil
    overlay.contentSnapshot = nil
    ApplyCurrentTarget()
end

local _, private = ...
if private and private.finishLoadGroup then private.finishLoadGroup("Sources and overlay") end
