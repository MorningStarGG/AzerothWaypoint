-- ============================================================
-- Shared constants and runtime state
-- ============================================================
--
-- Initializes shared constants and runtime state. Also owns chat output, churn
-- counters and debug hooks.

local NS = _G.AzerothWaypointNS

-- ============================================================
-- Namespace bootstrap
-- ============================================================

NS.Constants = NS.Constants or {}
NS.State = NS.State or {}
NS.Runtime = NS.Runtime or {}
NS.State.debugTrace = NS.State.debugTrace or {}

-- Performance profiling counters, reset at the start of each /awp churn run.
NS.State.churn = NS.State.churn or {
    active = false,
    startedAt = 0,
    duration = 0,
    startMem = 0,
    tickUpdate = 0,
    tickFromHook = 0,
    tickFromHeartbeat = 0,
    tickFromOther = 0,
    resolveHit = 0,
    resolveMiss = 0,
    resolveMissNoCache = 0,
    resolveMissStep = 0,
    resolveMissGoal = 0,
    resolveMissTargetSig = 0,
    resolveMissMap = 0,
    resolveMissCoord = 0,
    resolveMissKind = 0,
    resolveMissLegKind = 0,
    resolveMissRouteType = 0,
    resolveMissTitle = 0,
    resolveMissFactsEpoch = 0,
    resolveMissDialogEpoch = 0,
    resolveMissFactsDirty = 0,
    resolveMissFullDebug = 0,
    resolveMissOther = 0,
    buildFacts = 0,
    invalidateFacts = 0,
    invalidateDialog = 0,
    driverUpdate = 0,
    driverUpdateHidden = 0,
    driverVisuals = 0,
    nativeWorldOverlayUpdate = 0,
    extractWaypoint = 0,
    extractManual = 0,
    manualMapPinAreaHit = 0,
    manualMapPinAreaMiss = 0,
    manualMapPinTaxiHit = 0,
    manualMapPinTaxiMiss = 0,
    manualIdentityAreaHit = 0,
    manualIdentityAreaMiss = 0,
    manualIdentityTaxiHit = 0,
    manualIdentityTaxiMiss = 0,
    manualIdentityEmptyBase = 0,
    manualPersistCalls = 0,
    manualPersistRecordReuse = 0,
    manualPersistRecordBuild = 0,
    manualPersistEqualSkip = 0,
    manualPersistWrite = 0,
    manualPersistNoRecord = 0,
    routePlanAccept = 0,
    routePlanSkip = 0,
    routeBackendInvalidation = 0,
    routeBackendInvalidationSkip = 0,
    routeValidation = {},
    ensureHost = 0,
    resolveSettableTarget = 0,
    trySetHost = 0,
    setUserWaypointCall = 0,
    hostNotReady = 0,
    hostThrottled = 0,
    refreshWorldOverlay = 0,
    userWaypointUpdatedEvent = 0,
    phaseMemoryEnabled = false,
    phaseBridgeSetupKB = 0,
    phaseManualExtractKB = 0,
    phaseManualLookupKB = 0,
    phaseManualMapPinResolveKB = 0,
    phaseManualMapPinKeyKB = 0,
    phaseManualIdentityResolveKB = 0,
    phaseTargetKB = 0,
    phaseRouteKB = 0,
    phaseResolverKB = 0,
    phaseFinalizeKB = 0,
    phaseBridgeStatePrepKB = 0,
    phaseBridgeStatePersistKB = 0,
    phaseBridgeStateCompareKB = 0,
    phaseBridgePushKB = 0,
    phaseBridgeOverlayKB = 0,
    phaseWorldOverlayKB = 0,
    phaseNativeSyncKB = 0,
    phaseNativeUpdateKB = 0,
    peakMemKB = 0,
    samples = 0,
}

-- ============================================================
-- Constants
-- ============================================================

local C = NS.Constants

-- Shared guide identity, target registration order remains owned by the TOC.
C.QUESTIEROUTER_VIEWER_MAX_TASKS = 14
C.GUIDE_VIEWER_COLOR_THEME = "theme"
C.GUIDE_VIEWER_GUIDANCE = {
    {
        key = "inlineTips",
        suffix = "InlineTips",
        purpose = "tip",
        label = "Show tips and notes inline",
        desc = "Show short guide notes beside the step. Turn this off to read them in the step tooltip."
    },
    {
        key = "inlineWarnings",
        suffix = "InlineWarnings",
        purpose = "warning",
        label = "Show warnings inline",
        desc = "Show the guide's warning notes under the step. Turn this off to read them in the step tooltip.",
        providers = { auroraguide = true, beeline = true, polestar = true }
    },
    {
        key = "inlineReasons",
        suffix = "InlineReasons",
        purpose = "reason",
        label = "Show recommendation reasons inline",
        desc =
        "Show why the guide recommends this step when it includes a reason. Turn this off to read it in the step tooltip.",
        providers = { auroraguide = true, polestar = true }
    },
}
C.GUIDE_VIEWER_TEXT_SIZES = {
    { key = "headingSize",  suffix = "HeadingSize",  role = "heading",  label = "Heading Text Size",         default = 14, min = 10, max = 20 },
    { key = "bodySize",     suffix = "BodySize",     role = "body",     label = "Goal Text Size",            default = 13, min = 9,  max = 24 },
    { key = "tipSize",      suffix = "TipSize",      role = "tip",      label = "Notes / Context Text Size", default = 12, min = 8,  max = 22 },
    { key = "progressSize", suffix = "ProgressSize", role = "progress", label = "Progress Text Size",        default = 11, min = 8,  max = 14 },
}
C.GUIDE_VIEWER_HEADER_BACKGROUNDS = { tracker = true, transparent = true, framed = true }
C.GUIDE_VIEWER_TEXT_STYLES = { tracker = true, default = true, custom = true }
C.GUIDE_VIEWER_TEXT_OUTLINES = { default = true, none = true, thin = true, thick = true }
C.GUIDE_VIEWER_TEXT_SHADOWS = { default = true, on = true, off = true }

C.GUIDE_PROVIDERS = {
    { key = "zygor",         label = "Zygor",         title = "Zygor Guides",           suffix = "Zygor",         module = "AwpZygorTrackerModule",         order = 2 },
    { key = "dugi",          label = "Dugi",          title = "Dugi Guides",            suffix = "Dugi",          module = "AwpDugiTrackerModule",          order = 2.1 },
    { key = "rxp",           label = "RestedXP",      title = "RestedXP Guides",        suffix = "RXP",           module = "AwpRXPTrackerModule",           order = 2.2, recentGuides = true },
    { key = "polestar",      label = "Polestar",      title = "Polestar",               suffix = "Polestar",      module = "AwpPolestarTrackerModule",      order = 2.3, forever = true },
    { key = "questierouter", label = "QuestieRouter", title = "QuestieRouter",          suffix = "QuestieRouter", module = "AwpQuestieRouterTrackerModule", order = 2.4, recentGuides = true, forever = true,     sourceViewer = true },
    { key = "apr",           label = "APR",           title = "Azeroth Pilot Reloaded", suffix = "APR",           module = "AwpAPRTrackerModule",           order = 2.5, sourceViewer = true },
    { key = "wowpro",        label = "WoWPro",        title = "WoWPro",                 suffix = "WoWPro",        module = "AwpWoWProTrackerModule",        order = 2.6, recentGuides = true, sourceViewer = true },
    { key = "beeline",       label = "Beeline",       title = "Beeline",                suffix = "Beeline",       module = "AwpBeelineTrackerModule",       order = 2.7, forever = true,      sourceViewer = true },
    { key = "auroraguide",   label = "AuroraGuide",   title = "AuroraGuide",            suffix = "AuroraGuide",   module = "AwpAuroraGuideTrackerModule",   order = 2.8, forever = true,      sourceViewer = true },
}
C.GUIDE_PROVIDER_BY_KEY = {}
for _, definition in ipairs(C.GUIDE_PROVIDERS) do C.GUIDE_PROVIDER_BY_KEY[definition.key] = definition end
C.GUIDE_ACTION_TYPES                          = {
    { key = "items",    label = "Items and Toys" }, { key = "spells", label = "Spells" },
    { key = "friendly", label = "Friendly Targets" }, { key = "hostile", label = "Hostile Targets" },
    { key = "extra", label = "Extra Actions" }, { key = "equipment", label = "Equipment" },
    { key = "pets",  label = "Pet Actions" }, { key = "helpers", label = "Guide Helpers" },
    { key = "cleanup", label = "Inventory Cleanup", default = false },
}

-- Skin / theme identifiers
C.SKIN_DEFAULT                                = "default"
C.SKIN_AWP_MODERN                             = "awp_modern"
C.SKIN_STARLIGHT                              = "starlight"
C.SKIN_STEALTH                                = "stealth"
C.THEME_STARLIGHT                             = "awp-zyg-starlight"
C.THEME_STEALTH                               = "awp-zyg-stealth"

-- Scale and distance settings
C.SCALE_DEFAULT                               = 1.00
C.SCALE_MIN                                   = 0.60
C.SCALE_MAX                                   = 2.00
C.SCALE_STEP                                  = 0.05
C.MANUAL_CLEAR_DISTANCE_DEFAULT               = 10
C.MANUAL_CLEAR_DISTANCE_MIN                   = 5
C.MANUAL_CLEAR_DISTANCE_MAX                   = 100
C.MANUAL_CLEAR_DISTANCE_STEP                  = 1

-- Flight map assist auto-take modes
C.FLIGHT_MAP_AUTO_TAKE_DISABLED               = "disabled"
C.FLIGHT_MAP_AUTO_TAKE_EXACT                  = "exact"
C.FLIGHT_MAP_AUTO_TAKE_STRONG                 = "strong"

C.FLIGHT_MAP_AUTO_TAKE_MODES                  = {
    [C.FLIGHT_MAP_AUTO_TAKE_DISABLED] = true,
    [C.FLIGHT_MAP_AUTO_TAKE_EXACT] = true,
    [C.FLIGHT_MAP_AUTO_TAKE_STRONG] = true,
}

C.FLIGHT_MAP_CATALOG_FONT_SIZE_DEFAULT        = 14
C.FLIGHT_MAP_CATALOG_FONT_SIZE_MIN            = 10
C.FLIGHT_MAP_CATALOG_FONT_SIZE_MAX            = 18
C.FLIGHT_MAP_CATALOG_FONT_SIZE_STEP           = 1

-- Guide compact chrome step background modes
C.GUIDE_STEP_BACKGROUND_MODE_NONE             = "none"
C.GUIDE_STEP_BACKGROUND_MODE_BG               = "bg"
C.GUIDE_STEP_BACKGROUND_MODE_BG_GOAL          = "bg_goal"

C.GUIDE_STEP_BACKGROUND_MODES                 = {
    [C.GUIDE_STEP_BACKGROUND_MODE_NONE] = true,
    [C.GUIDE_STEP_BACKGROUND_MODE_BG] = true,
    [C.GUIDE_STEP_BACKGROUND_MODE_BG_GOAL] = true,
}

-- Zygor step chat sticky summary modes
C.ZYGOR_STEP_CHAT_STICKY_NONE                 = "none"
C.ZYGOR_STEP_CHAT_STICKY_COUNT                = "count"
C.ZYGOR_STEP_CHAT_STICKY_TITLES               = "titles"

C.ZYGOR_STEP_CHAT_STICKY_MODES                = {
    [C.ZYGOR_STEP_CHAT_STICKY_NONE] = true,
    [C.ZYGOR_STEP_CHAT_STICKY_COUNT] = true,
    [C.ZYGOR_STEP_CHAT_STICKY_TITLES] = true,
}

-- Combat visibility modes

-- Startup help / What's New notification modes
C.STARTUP_HELP_MODE_ACCOUNT                   = "account"
C.STARTUP_HELP_MODE_CHARACTER                 = "character"
C.STARTUP_HELP_MODE_DISABLED                  = "disabled"

C.STARTUP_HELP_MODES                          = {
    [C.STARTUP_HELP_MODE_ACCOUNT] = true,
    [C.STARTUP_HELP_MODE_CHARACTER] = true,
    [C.STARTUP_HELP_MODE_DISABLED] = true,
}

-- Timing constants
C.UPDATE_INTERVAL_SECONDS                     = 0.35
C.FALLBACK_DEBOUNCE_SECONDS                   = 1.20
C.FALLBACK_CONFIRM_COUNT                      = 2
C.DEST_FALLBACK_SUPPRESS_RECENT_ARROW_SECONDS = 2.50
C.DEST_FALLBACK_SUPPRESS_MAP_MISMATCH_SECONDS = 25.00
C.ROUTE_RECALC_HOLD_SECONDS                   = 0.10

-- User waypoint coordinate constants
C.USER_WAYPOINT_COORD_BIAS                    = 1e-5
C.MAX_PARENT_MAP_DEPTH                        = 12
C.COORD_BOUNDS_EPSILON                        = 0.001

-- World overlay backend identifiers
C.WORLD_OVERLAY_BACKEND_NONE                  = "none"
C.WORLD_OVERLAY_BACKEND_NATIVE                = "native"

-- World overlay info mode identifiers
C.WORLD_OVERLAY_INFO_ALL                      = "all"
C.WORLD_OVERLAY_INFO_DISTANCE                 = "distance"
C.WORLD_OVERLAY_INFO_ARRIVAL                  = "arrival"
C.WORLD_OVERLAY_INFO_DESTINATION              = "destination"
C.WORLD_OVERLAY_INFO_NONE                     = "none"

-- World overlay context display identifiers
C.WORLD_OVERLAY_CONTEXT_DISPLAY_DIAMOND_ICON  = "diamond_icon"
C.WORLD_OVERLAY_CONTEXT_DISPLAY_ICON_ONLY     = "icon_only"
C.WORLD_OVERLAY_CONTEXT_DISPLAY_HIDDEN        = "hidden"

C.WORLD_OVERLAY_CONTEXT_DISPLAY_MODES         = {
    [C.WORLD_OVERLAY_CONTEXT_DISPLAY_DIAMOND_ICON] = true,
    [C.WORLD_OVERLAY_CONTEXT_DISPLAY_ICON_ONLY] = true,
    [C.WORLD_OVERLAY_CONTEXT_DISPLAY_HIDDEN] = true,
}

-- World overlay waypoint display mode identifiers
C.WORLD_OVERLAY_WAYPOINT_MODE_FULL            = "full"
C.WORLD_OVERLAY_WAYPOINT_MODE_DISABLED        = "disabled"

C.WORLD_OVERLAY_WAYPOINT_MODES                = {
    [C.WORLD_OVERLAY_WAYPOINT_MODE_FULL]     = true,
    [C.WORLD_OVERLAY_WAYPOINT_MODE_DISABLED] = true,
}

-- World overlay pinpoint display mode identifiers
C.WORLD_OVERLAY_PINPOINT_MODE_FULL            = "full"
C.WORLD_OVERLAY_PINPOINT_MODE_NO_PLAQUE       = "no_plaque"
C.WORLD_OVERLAY_PINPOINT_MODE_DISABLED        = "disabled"

C.WORLD_OVERLAY_PINPOINT_MODES                = {
    [C.WORLD_OVERLAY_PINPOINT_MODE_FULL]      = true,
    [C.WORLD_OVERLAY_PINPOINT_MODE_NO_PLAQUE] = true,
    [C.WORLD_OVERLAY_PINPOINT_MODE_DISABLED]  = true,
}

-- World overlay beacon style identifiers
C.WORLD_OVERLAY_BEACON_STYLE_BEACON           = "beacon"
C.WORLD_OVERLAY_BEACON_STYLE_BASE             = "base"
C.WORLD_OVERLAY_BEACON_STYLE_DISTANCE         = "distance"
C.WORLD_OVERLAY_BEACON_STYLE_OFF              = "off"

C.WORLD_OVERLAY_BEACON_STYLES                 = {
    [C.WORLD_OVERLAY_BEACON_STYLE_BEACON]   = true,
    [C.WORLD_OVERLAY_BEACON_STYLE_BASE]     = true,
    [C.WORLD_OVERLAY_BEACON_STYLE_DISTANCE] = true,
    [C.WORLD_OVERLAY_BEACON_STYLE_OFF]      = true,
}

-- World overlay plaque type identifiers
C.WORLD_OVERLAY_PLAQUE_FANTASY                = "Fantasy"
C.WORLD_OVERLAY_PLAQUE_GLOWING_GEMS           = "GlowingGems"
C.WORLD_OVERLAY_PLAQUE_HORDE                  = "HordePlaque"
C.WORLD_OVERLAY_PLAQUE_ALLIANCE               = "AlliancePlaque"
C.WORLD_OVERLAY_PLAQUE_FUTURE                 = "ModernPlaque"
C.WORLD_OVERLAY_PLAQUE_STEAMPUNK              = "SteamPunkPlaque"
C.WORLD_OVERLAY_PLAQUE_MINIMAL                = "Minimal"
C.WORLD_OVERLAY_PLAQUE_FOREVER                = "Forever"
C.WORLD_OVERLAY_PLAQUE_BLIZZARD               = "Blizzard"
C.WORLD_OVERLAY_PLAQUE_CLASSIC                = "Classic"
C.WORLD_OVERLAY_PLAQUE_CLEAN                  = "Clean"
C.WORLD_OVERLAY_PLAQUE_MODERN                 = "Modern"

C.WORLD_OVERLAY_PLAQUE_TYPES                  = {
    [C.WORLD_OVERLAY_PLAQUE_FANTASY]      = true,
    [C.WORLD_OVERLAY_PLAQUE_GLOWING_GEMS] = true,
    [C.WORLD_OVERLAY_PLAQUE_HORDE]        = true,
    [C.WORLD_OVERLAY_PLAQUE_ALLIANCE]     = true,
    [C.WORLD_OVERLAY_PLAQUE_FUTURE]       = true,
    [C.WORLD_OVERLAY_PLAQUE_STEAMPUNK]    = true,
    [C.WORLD_OVERLAY_PLAQUE_MINIMAL]      = true,
    [C.WORLD_OVERLAY_PLAQUE_FOREVER]      = true,
    [C.WORLD_OVERLAY_PLAQUE_BLIZZARD]     = true,
    [C.WORLD_OVERLAY_PLAQUE_CLASSIC]      = true,
    [C.WORLD_OVERLAY_PLAQUE_CLEAN]        = true,
    [C.WORLD_OVERLAY_PLAQUE_MODERN]       = true,
}

-- One source for style defaults, only styles with separated artwork expose overrides.
C.PLAQUE_APPEARANCE_DEFAULTS                  = {
    Minimal = { backgroundOpacity = 85, borderOpacity = 100, borderThickness = 1 },
    Forever = { backgroundOpacity = 85, borderOpacity = 100 },
    Blizzard = { backgroundOpacity = 85, borderOpacity = 100 },
    Classic = { backgroundOpacity = 85, borderOpacity = 100 },
    Clean = { backgroundOpacity = 92, borderOpacity = 50, borderThickness = 1 },
    Modern = { backgroundOpacity = 85, borderOpacity = 100, borderThickness = 4 },
}
C.PLAQUE_APPEARANCE_FIELDS                    = {
    backgroundOpacity = { min = 0, max = 100, step = 1 },
    borderOpacity = { min = 0, max = 100, step = 1 },
    borderThickness = { min = 1, max = 8, step = 1 },
}

function NS.GetDefaultPlaqueType()
    return NS.IsWoWForever() and C.WORLD_OVERLAY_PLAQUE_FOREVER or C.WORLD_OVERLAY_PLAQUE_BLIZZARD
end

-- World overlay color mode identifiers
C.WORLD_OVERLAY_COLOR_AUTO = "auto"
C.WORLD_OVERLAY_COLOR_GRAY = "gray"
C.WORLD_OVERLAY_COLOR_GOLD = "gold"
C.WORLD_OVERLAY_COLOR_WHITE = "white"
C.WORLD_OVERLAY_COLOR_SILVER = "silver"
C.WORLD_OVERLAY_COLOR_CYAN = "cyan"
C.WORLD_OVERLAY_COLOR_BLUE = "blue"
C.WORLD_OVERLAY_COLOR_GREEN = "green"
C.WORLD_OVERLAY_COLOR_RED = "red"
C.WORLD_OVERLAY_COLOR_PURPLE = "purple"
C.WORLD_OVERLAY_COLOR_PINK = "pink"
C.WORLD_OVERLAY_COLOR_CUSTOM = "custom"

C.WORLD_OVERLAY_COLOR_MODES = {
    [C.WORLD_OVERLAY_COLOR_AUTO] = true,
    [C.WORLD_OVERLAY_COLOR_GRAY] = true,
    [C.WORLD_OVERLAY_COLOR_GOLD] = true,
    [C.WORLD_OVERLAY_COLOR_WHITE] = true,
    [C.WORLD_OVERLAY_COLOR_SILVER] = true,
    [C.WORLD_OVERLAY_COLOR_CYAN] = true,
    [C.WORLD_OVERLAY_COLOR_BLUE] = true,
    [C.WORLD_OVERLAY_COLOR_GREEN] = true,
    [C.WORLD_OVERLAY_COLOR_RED] = true,
    [C.WORLD_OVERLAY_COLOR_PURPLE] = true,
    [C.WORLD_OVERLAY_COLOR_PINK] = true,
    [C.WORLD_OVERLAY_COLOR_CUSTOM] = true,
}

C.WORLD_OVERLAY_COLOR_PRESETS = {
    [C.WORLD_OVERLAY_COLOR_GRAY] = { r = 0.89, g = 0.89, b = 0.89 },
    [C.WORLD_OVERLAY_COLOR_GOLD] = { r = 0.95, g = 0.84, b = 0.44 },
    [C.WORLD_OVERLAY_COLOR_WHITE] = { r = 1.00, g = 1.00, b = 1.00 },
    [C.WORLD_OVERLAY_COLOR_SILVER] = { r = 0.78, g = 0.82, b = 0.88 },
    [C.WORLD_OVERLAY_COLOR_CYAN] = { r = 0.72, g = 0.93, b = 1.00 },
    [C.WORLD_OVERLAY_COLOR_BLUE] = { r = 0.38, g = 0.74, b = 1.00 },
    [C.WORLD_OVERLAY_COLOR_GREEN] = { r = 0.42, g = 0.90, b = 0.55 },
    [C.WORLD_OVERLAY_COLOR_RED] = { r = 1.00, g = 0.35, b = 0.35 },
    [C.WORLD_OVERLAY_COLOR_PURPLE] = { r = 0.78, g = 0.58, b = 1.00 },
    [C.WORLD_OVERLAY_COLOR_PINK] = { r = 0.94, g = 0.55, b = 0.82 },
}

NS.Runtime.debug = NS.Runtime.debug == true

-- ============================================================
-- Core utilities
-- ============================================================

local _joinBuf = {}

local function FormatControlCharForChat(char)
    if char == "\r" or char == "\n" or char == "\t" then
        return " "
    end

    local byte = string.byte(char)
    if byte == 31 then
        return "<US>"
    end

    return string.format("<0x%02X>", byte or 0)
end

local function IsAlphaNumeric(ch)
    return ch ~= "" and ch:match("[%w_]") ~= nil
end

local function IsValidChatEscape(text, index)
    local code = text:sub(index + 1, index + 1)
    local after = text:sub(index + 2, index + 2)

    if code == "C" or code == "c" then
        return text:sub(index + 2, index + 9):match("^%x%x%x%x%x%x%x%x$") ~= nil
    elseif code == "R" or code == "r" then
        return not IsAlphaNumeric(after)
    elseif code == "A" then
        return after == ":"
    elseif code == "a" then
        return not IsAlphaNumeric(after)
    elseif code == "T" or code == "H" or code == "K" or code == "N" then
        return true
    elseif code == "t" or code == "h" or code == "k" or code == "n" then
        return not IsAlphaNumeric(after)
    end

    return false
end

local function EscapeLiteralPipesForChat(value)
    local out = {}
    local i = 1
    local len = #value

    while i <= len do
        local ch = value:sub(i, i)
        if ch ~= "|" then
            out[#out + 1] = ch
            i = i + 1
        else
            local nextCh = value:sub(i + 1, i + 1)
            if nextCh == "|" then
                out[#out + 1] = "||"
                i = i + 2
            elseif IsValidChatEscape(value, i) then
                out[#out + 1] = "|"
                i = i + 1
            else
                out[#out + 1] = "||"
                i = i + 1
            end
        end
    end

    return table.concat(out)
end

function NS.SanitizeDiagnosticText(value)
    value = tostring(value)
    value = value:gsub("[%c]", FormatControlCharForChat)
    return EscapeLiteralPipesForChat(value)
end

local function JoinArgs(...)
    local n = select("#", ...)
    for i = 1, n do
        _joinBuf[i] = NS.SanitizeDiagnosticText(select(i, ...))
    end
    local result = table.concat(_joinBuf, " ", 1, n)
    for i = 1, n do
        _joinBuf[i] = nil
    end
    return result
end

function NS.Msg(...)
    if not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99[AWP]|r " .. JoinArgs(...))
end

function NS.Log(...)
    if not NS.Runtime.debug or not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cff99ccff[AWP-DBG]|r " .. JoinArgs(...))
end

function NS.ChurnPhaseStart()
    local churn = NS.State and NS.State.churn
    if not (churn and churn.active and churn.phaseMemoryEnabled) then
        return nil
    end
    if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then
        return nil
    end
    UpdateAddOnMemoryUsage()
    return tonumber(GetAddOnMemoryUsage(NS.ADDON_NAME)) or 0
end

function NS.ChurnPhaseEnd(key, startedKB)
    if type(key) ~= "string" or type(startedKB) ~= "number" then
        return
    end
    local churn = NS.State and NS.State.churn
    if not (churn and churn.active and churn.phaseMemoryEnabled) then
        return
    end
    if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then
        return
    end

    UpdateAddOnMemoryUsage()
    local delta = (tonumber(GetAddOnMemoryUsage(NS.ADDON_NAME)) or startedKB) - startedKB
    if delta <= 0 then
        return
    end

    churn[key] = (tonumber(churn[key]) or 0) + delta
    local peakKey = key .. "Peak"
    if delta > (tonumber(churn[peakKey]) or 0) then
        churn[peakKey] = delta
    end
    local countKey = key .. "Count"
    churn[countKey] = (tonumber(churn[countKey]) or 0) + 1
end

function NS.BumpChurnCounter(key, amount)
    if type(key) ~= "string" or key == "" then
        return
    end

    local churn = NS.State and NS.State.churn
    if type(churn) ~= "table" or churn.active ~= true then
        return
    end

    local delta = tonumber(amount) or 1
    churn[key] = (tonumber(churn[key]) or 0) + delta
end

function NS.ZGV()
    return _G["ZygorGuidesViewer"] or _G["ZGV"]
end

function NS.After(delay, fn)
    C_Timer.After(delay, fn)
end

function NS.SetDebugEnabled(enabled)
    NS.Runtime.debug = enabled and true or false
end

function NS.ToggleDebug()
    NS.Runtime.debug = not NS.Runtime.debug
    return NS.Runtime.debug
end

-- ============================================================
-- Debug hooks
-- ============================================================

local function GetDebugTraceStack()
    local ok, stack = pcall(debugstack, 4, 3, 0)
    if not ok or type(stack) ~= "string" or stack == "" then
        return nil
    end

    stack = stack:gsub("[\r\n]+", " | ")
    return stack
end

function NS.LogSuperTrackTrace(label, ...)
    if not NS.Runtime.debug then
        return
    end

    local stack = GetDebugTraceStack()
    if stack then
        NS.Log(label, ..., stack)
    else
        NS.Log(label, ...)
    end
end

function NS.InstallSuperTrackDebugHooks()
    local trace = NS.State.debugTrace
    if trace.installed then
        return
    end
    trace.installed = true

    if C_SuperTrack then
        if type(C_SuperTrack.SetSuperTrackedUserWaypoint) == "function" then
            hooksecurefunc(C_SuperTrack, "SetSuperTrackedUserWaypoint", function(enabled)
                NS.LogSuperTrackTrace("SetSuperTrackedUserWaypoint", tostring(enabled))
            end)
        end

        if type(C_SuperTrack.SetSuperTrackedQuestID) == "function" then
            hooksecurefunc(C_SuperTrack, "SetSuperTrackedQuestID", function(questID)
                NS.LogSuperTrackTrace("SetSuperTrackedQuestID", tostring(questID))
            end)
        end

        if type(C_SuperTrack.SetSuperTrackedMapPin) == "function" then
            hooksecurefunc(C_SuperTrack, "SetSuperTrackedMapPin", function(pinType, pinID)
                NS.LogSuperTrackTrace("SetSuperTrackedMapPin", tostring(pinType), tostring(pinID))
            end)
        end

        if type(C_SuperTrack.ClearSuperTrackedMapPin) == "function" then
            hooksecurefunc(C_SuperTrack, "ClearSuperTrackedMapPin", function()
                NS.LogSuperTrackTrace("ClearSuperTrackedMapPin")
            end)
        end

        if type(C_SuperTrack.SetSuperTrackedContent) == "function" then
            hooksecurefunc(C_SuperTrack, "SetSuperTrackedContent", function(trackableType, trackableID)
                NS.LogSuperTrackTrace("SetSuperTrackedContent", tostring(trackableType), tostring(trackableID))
            end)
        end

        if type(C_SuperTrack.SetSuperTrackedVignette) == "function" then
            hooksecurefunc(C_SuperTrack, "SetSuperTrackedVignette", function(vignetteGUID)
                NS.LogSuperTrackTrace("SetSuperTrackedVignette", tostring(vignetteGUID))
            end)
        end

        if type(C_SuperTrack.ClearAllSuperTracked) == "function" then
            hooksecurefunc(C_SuperTrack, "ClearAllSuperTracked", function()
                NS.LogSuperTrackTrace("ClearAllSuperTracked")
            end)
        end
    end

    if C_Map then
        if type(C_Map.SetUserWaypoint) == "function" then
            hooksecurefunc(C_Map, "SetUserWaypoint", function(uiMapPoint)
                local mapID = uiMapPoint and uiMapPoint.uiMapID or nil
                NS.LogSuperTrackTrace("SetUserWaypoint", tostring(mapID))
            end)
        end

        if type(C_Map.ClearUserWaypoint) == "function" then
            hooksecurefunc(C_Map, "ClearUserWaypoint", function()
                NS.LogSuperTrackTrace("ClearUserWaypoint")
            end)
        end
    end
end
