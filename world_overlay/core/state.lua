local NS = _G.AzerothWaypointNS
local state = NS.State

NS.Internal = NS.Internal or {}
NS.Internal.WorldOverlay = NS.Internal.WorldOverlay or {}

local M = NS.Internal.WorldOverlay

-- Blizzard can return secret numbers from navigation and frame geometry.
-- Check before comparing, doing arithmetic, or caching a reading.
function M.IsReadableNavigationNumber(value)
    return type(value) == "number" and not (issecretvalue and issecretvalue(value))
end

-- A selected user waypoint can coexist with Blizzard's higher-priority corpse.
-- Only the highest-priority target owns the native navigation frame.
function M.CorpseOwnsNavigationFrame()
    local types = Enum and Enum.SuperTrackingType
    return types and types.Corpse ~= nil and C_SuperTrack and C_SuperTrack.GetHighestPrioritySuperTrackingType
        and C_SuperTrack.GetHighestPrioritySuperTrackingType() == types.Corpse or false
end

---@class AWPWorldOverlayTarget
---@field active boolean
---@field uid table?
---@field mapID number?
---@field x number?
---@field y number?
---@field title string?
---@field source string?
---@field kind string?
---@field sig string?
---@field contentSig string?
---@field contentSnapshot table?

---@class AWPWorldOverlayArrival
---@field seconds number
---@field lastDistance number?
---@field lastTime number?
---@field averageSpeed number?

---@class AWPWorldOverlayDerived
---@field distance number?
---@field mode string
---@field clamped boolean
---@field navFrame table?
---@field anchorFrame table?
---@field anchorX number?
---@field anchorY number?
---@field iconKey string?

-- ============================================================
-- State initialization
-- ============================================================

state.WorldOverlay = state.WorldOverlay or {
    target = {
        active = false,
        uid = nil,
        mapID = nil,
        x = nil,
        y = nil,
        title = nil,
        source = nil,
        kind = nil,
        sig = nil,
        contentSig = nil,
        contentSnapshot = nil,
    },
    arrival = {
        seconds = -1,
        lastDistance = nil,
        lastTime = nil,
        averageSpeed = nil,
    },
    derived = {
        distance = nil,
        mode = "hidden",
        clamped = false,
        navFrame = nil,
        anchorFrame = nil,
        anchorX = nil,
        anchorY = nil,
        iconKey = nil,
    },
    transition = {
        active = false,
        fromMode = "hidden",
        toMode = "hidden",
        elapsed = 0,
        duration = 0,
    },
    -- Frame references
    driver = nil,
    root = nil,
    waypoint = nil,
    pinpoint = nil,
    navigator = nil,
    -- Hover and update timing
    hovered = false,
    updateElapsed = 0,
    lastAnchorX = nil,
    lastAnchorY = nil,
    -- Host resolution cache
    resolvedHostTargetSig = nil,
    resolvedHostMapID = nil,
    resolvedHostX = nil,
    resolvedHostY = nil,
    resolvedHostWaypointSig = nil,
    -- Seeded host target / surrogate state
    seededHostMapID = nil,
    seededHostX = nil,
    seededHostY = nil,
    seededHostSig = nil,
    surrogateActive = false,
    surrogateTargetSig = nil,
    surrogateRealDistance = nil,
    lastSurrogateSeedAt = 0,
    lastSurrogateWorldX = nil,
    lastSurrogateWorldY = nil,
    -- Host position
    hostMapID = nil,
    hostX = nil,
    hostY = nil,
    routeProbeSig = nil,
    routeProbePlayerMapID = nil,
    routeProbeValid = nil,
    routeProbeMode = nil,
    lastEnsureSig = nil,
    lastEnsureMapID = nil,
    lastEnsureX = nil,
    lastEnsureY = nil,
    lastEnsureTime = 0,
    lastEnsurePlayerMapID = nil,
    -- Instance capability probe
    instanceCapabilityMapID = nil,
    instanceCapabilityKnown = false,
    instanceCapabilityAllowed = false,
    instanceCapabilityPending = false,
    instanceCapabilityLastProbeAt = 0,
    -- Rendering for a game-owned corpse frame
    usingCorpseFrame = false,
    corpseOverlayVisible = false,
    corpseFrameProof = nil,
    -- SuperTrackedFrame suppression
    suppressedSuperTrackedVisuals = nil,
    suppressedSuperTrackedVisualRootRef = nil,
    nextSuperTrackedDiscovery = nil,
    -- Navigation frame cache
    cachedNavFrame = nil,
    -- Special travel
    lastSpecialTravelAt = 0,
    lastSpecialTravelSig = nil,
    -- Content state
    contentDirty = true,
    lastContentRefresh = 0,
    cachedIconSpec = nil,
    cachedPinpointSubtext = nil,
    contentSnapshot = nil,
    questIconCache = {},
    questTypeDetailsCache = {},
    -- Host restore / context
    lastHostRestoreAt = 0,
    contextDisplayMode = nil,
    pinpointArrowsShown = nil,
    -- Navigator fade/clamp
    navFadeAlpha = 0,
    navFadeState = "hidden",
    navigatorClampActive = false,
    -- Pending mode
    pendingMode = nil,
    pendingModeSince = 0,
    pendingModeSig = nil,
    -- Arrival
    arrivalHideActive = false,
    -- Base offset (live value written by UpdateWaypointVisual each tick)
    currentBottomOffsetAdjust = 0,
}

-- ============================================================
-- Module state
-- ============================================================

M.overlay = state.WorldOverlay
M.target = M.overlay.target
M.arrival = M.overlay.arrival
M.derived = M.overlay.derived
M.transition = M.overlay.transition
M.questIconCache = M.overlay.questIconCache
M.questTypeDetailsCache = M.overlay.questTypeDetailsCache
M.fontStringTextCache = setmetatable({}, { __mode = "k" })
M.settingsSnapshot = {}

local overlay = M.overlay
local _settings = M.settingsSnapshot
M.frameCache = { waypoint = {}, pinpoint = {}, navigator = {} }
M.settingsDirty = true
M.frameCacheDirty = true

-- ============================================================
-- Frame cache invalidation
-- ============================================================

local function InvalidateFrameVisuals(entry)
    entry.scale = nil
    entry.alpha = nil
    entry.beaconAlpha = nil
    entry.beaconMaskScale = nil
    entry.beaconStyle = nil
    entry.beaconColumnFadeAlpha = nil
    entry.contextScale = nil
    entry.contextIconOffsetY = nil
    entry.beaconFrameOffsetY = nil
    entry.footerOffsetY = nil
    entry.anchorRef = nil
    entry.anchorX = nil
    entry.anchorY = nil
    entry.angle = nil
    entry.currentPositionX = nil
    entry.currentPositionY = nil
    entry.currentAngle = nil
end

local function InvalidateFrameCacheEntry(key)
    local entry = M.frameCache[key]
    if entry then
        InvalidateFrameVisuals(entry)
        entry.iconSpecRef = nil
        entry.contentTitle = nil
        entry.contentSubtext = nil
        entry.contentShowDest = nil
        entry.contentShowExt = nil
        entry.panelWidth = nil
        entry.layoutWidth = nil
    end
end

local function InvalidateFrameVisualsOnly(key)
    local entry = M.frameCache[key]
    if entry then
        InvalidateFrameVisuals(entry)
    end
end

-- ============================================================
-- Settings snapshot
-- ============================================================

local function RefreshSettingsSnapshot()
    if not M.settingsDirty then
        return
    end

    local getWorldOverlaySetting = NS.GetWorldOverlaySetting
    local defs = NS.Internal.OverlaySettingDefs

    for key in pairs(defs) do
        _settings[key] = getWorldOverlaySetting(key)
    end

    _settings.plaqueAppearance = NS.GetPlaqueAppearance(_settings.worldOverlayPinpointPlaqueType)
    M.settingsDirty = false
end

-- ============================================================
-- Exports
-- ============================================================

local function unpackCoords(values)
    return values[1], values[2], values[3], values[4]
end

function M.InvalidateOverlaySettings()
    M.settingsDirty = true
    M.frameCacheDirty = true
    overlay.contentDirty = true
    overlay.contextDisplayMode = nil
    overlay.pinpointArrowsShown = nil
end

M.InvalidateFrameCacheEntry = InvalidateFrameCacheEntry
M.InvalidateFrameVisualsOnly = InvalidateFrameVisualsOnly
M.RefreshSettingsSnapshot = RefreshSettingsSnapshot
M.unpackCoords = unpackCoords
