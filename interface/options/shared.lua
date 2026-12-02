-- ============================================================
-- Shared settings controls and values
-- ============================================================
--
-- Provides settings defaults, option lists and prompts used by the canvas and
-- addon commands.

local NS = _G.AzerothWaypointNS
local C = NS.Constants

NS.Internal.Interface = NS.Internal.Interface or {}
NS.Internal.Interface.options = NS.Internal.Interface.options or {}

local M = NS.Internal.Interface.options

local TWITCH_COPY_POPUP = "AWP_COPY_TWITCH_URL"
local RELOAD_RECOMMENDED_POPUP = "AWP_RELOAD_RECOMMENDED"
local NATIVE_TRACKER_WARNING_POPUP = "AWP_NATIVE_TRACKER_WARNING"
local Notices = NS.Internal.StartupNotices

local GetTomTom = NS.GetTomTom

local DB_DEFAULTS = NS.Internal.DBDefaults or {}
local DEFAULTS = {}
for key, value in pairs(DB_DEFAULTS) do
    DEFAULTS[key] = value
end
DEFAULTS.useCustomSkin = true
DEFAULTS.customSkin = C.SKIN_AWP_MODERN

M.DEFAULTS = DEFAULTS
M.rememberedCustomSkin = M.rememberedCustomSkin or DEFAULTS.customSkin

-- Return a fresh value so resetting a color never exposes the schema table.
function M.GetSettingDefault(key)
    local definition = NS.Internal.OverlaySettingDefs[key]
    local value = definition and definition.default
    if not definition then value = DEFAULTS[key] end
    if type(value) ~= "table" then return value end
    local copy = {}
    for field, component in pairs(value) do copy[field] = component end
    return copy
end

function M.SettingDefault(key)
    return function() return M.GetSettingDefault(key) end
end

function M.ViewerDefault(providerKey, suffix)
    for _, provider in ipairs(C.GUIDE_PROVIDERS) do
        if provider.key == providerKey then
            return M.SettingDefault("guideTrackerViewer" .. provider.suffix .. suffix)
        end
    end
end

function M.ActionDefault(key)
    return function() return NS.Internal.GuideActionDefaults[key] end
end

local GetStaticPopupPreferredIndex = Notices.PreferredIndex
local ShouldDeferStartupPopup = Notices.ShouldDefer
local RetryStartupPopup = Notices.Retry

local function CreateControlTextContainer()
    if Settings and type(Settings.CreateControlTextContainer) == "function" then
        return Settings.CreateControlTextContainer()
    end

    local data = {}
    return {
        Add = function(_, value, text)
            data[#data + 1] = { value = value, label = text, text = text }
        end,
        GetData = function()
            return data
        end,
    }
end

local function IsSelectableCustomSkin(key)
    return type(key) == "string"
        and key ~= C.SKIN_DEFAULT
        and key ~= "tomtom_default"
        and type(NS.HasArrowSkin) == "function"
        and NS.HasArrowSkin(key)
end

local function GetPreferredCustomSkin()
    if IsSelectableCustomSkin(M.rememberedCustomSkin) then
        return M.rememberedCustomSkin
    end
    if IsSelectableCustomSkin(DEFAULTS.customSkin) then
        return DEFAULTS.customSkin
    end
    if type(NS.GetRegisteredArrowSkins) == "function" then
        for _, key in ipairs(NS.GetRegisteredArrowSkins()) do
            if IsSelectableCustomSkin(key) then
                return key
            end
        end
    end

    return C.SKIN_DEFAULT
end

local function ShowCopyLinkPopup(url)
    if not StaticPopupDialogs[TWITCH_COPY_POPUP] then
        StaticPopupDialogs[TWITCH_COPY_POPUP] = {
            text = "Copy URL (Ctrl+C):",
            button1 = OKAY,
            hasEditBox = 1,
            editBoxWidth = 320,
            timeout = 0,
            whileDead = 1,
            hideOnEscape = 1,
            preferredIndex = GetStaticPopupPreferredIndex(),
            OnShow = function(self, data)
                local editBox = self.EditBox or self.editBox
                if not editBox then return end
                editBox:SetText(data or "")
                editBox:HighlightText()
                editBox:SetFocus()
            end,
            OnAccept = function(self)
                self:Hide()
            end,
            EditBoxOnEnterPressed = function(self)
                self:HighlightText()
            end,
            EditBoxOnEscapePressed = function(self)
                self:GetParent():Hide()
            end,
        }
    end

    NS.Internal.Dialogs.Show(TWITCH_COPY_POPUP, nil, nil, url)
end

-- ============================================================
-- Reload and integration prompts
-- ============================================================

local function ShowReloadRecommendedPopup(settingName)
    if not StaticPopupDialogs[RELOAD_RECOMMENDED_POPUP] then
        StaticPopupDialogs[RELOAD_RECOMMENDED_POPUP] = {
            text = "A reload is recommended after changing \"%s\".\n\nReload now?",
            button1 = RELOADUI or "Reload Now",
            button2 = "Not Now",
            timeout = 0,
            whileDead = 1,
            hideOnEscape = 1,
            preferredIndex = GetStaticPopupPreferredIndex(),
            OnAccept = function()
                ReloadUI()
            end,
        }
    end

    if NS.Internal.Dialogs.Visible(RELOAD_RECOMMENDED_POPUP) then
        return
    end

    NS.Internal.Dialogs.Show(RELOAD_RECOMMENDED_POPUP, settingName or "this setting")
end

local function ApplySkinAndScale()
    local tomtom = GetTomTom()
    NS.ApplyTomTomScalePolicy()
    NS.HookTomTomThemeBridge()
    if tomtom and type(tomtom.ShowHideCrazyArrow) == "function" then
        tomtom:ShowHideCrazyArrow()
    end
    NS.ApplyTomTomArrowSkin()
    if type(NS.RefreshSpecialActionButtonPresentation) == "function" then
        NS.RefreshSpecialActionButtonPresentation()
    end
end

local function RefreshViewerChromeMode()
    if type(NS.IsZygorLoaded) == "function" and not NS.IsZygorLoaded() then
        return
    end
    if type(NS.HookZygorViewerChromeMode) == "function" then
        NS.HookZygorViewerChromeMode()
    end
    if type(NS.RefreshZygorViewerChromeMode) == "function" then
        NS.RefreshZygorViewerChromeMode()
    end
end

local function CreateSkinOptions()
    local container = CreateControlTextContainer()
    local added = false

    if type(NS.GetRegisteredArrowSkins) == "function" then
        for _, key in ipairs(NS.GetRegisteredArrowSkins()) do
            if IsSelectableCustomSkin(key) then
                local def = NS.GetArrowSkin(key)
                container:Add(key, def and def.displayName or key)
                added = true
            end
        end
    end

    if not added then
        container:Add(C.SKIN_DEFAULT, "TomTom Default")
    end

    return container:GetData()
end

-- ============================================================
-- Guide viewer controls and tracker notices
-- ============================================================

local function CreateGuideStepBackgroundHoverOptions()
    local container = CreateControlTextContainer()
    container:Add(C.GUIDE_STEP_BACKGROUND_MODE_BG, "Hide Step Backgrounds")
    container:Add(C.GUIDE_STEP_BACKGROUND_MODE_BG_GOAL, "Hide Step Backgrounds + Line Colors")
    container:Add(C.GUIDE_STEP_BACKGROUND_MODE_NONE, "Disabled")
    return container:GetData()
end

local nativeTrackerWarningHandledThisSession = false

local function GetTrackerViewerHostObjects()
    local shared = NS.Internal and NS.Internal.GuideTrackerViewer
    return shared and shared.Host
end

local function IsNativeTrackerWarningRelevant()
    if nativeTrackerWarningHandledThisSession then return false end

    local settings = type(NS.GetGuideTrackerViewerSettings) == "function"
        and NS.GetGuideTrackerViewerSettings()
        or nil
    if not settings or settings.nativeDockWarningPopup == false then
        return false
    end

    local host = GetTrackerViewerHostObjects()
    if not host or type(host.IsBlizzardHost) ~= "function" or not host.IsBlizzardHost() then
        return false
    end
    local providers = type(NS.GetGuideTrackerViewerProviders) == "function" and NS.GetGuideTrackerViewerProviders() or {}
    for index = 1, #providers do
        local provider = type(NS.GetGuideTrackerViewerProvider) == "function"
            and NS.GetGuideTrackerViewerProvider(providers[index]) or nil
        if provider and type(provider.isAttached) == "function" and provider.isAttached() then return true end
    end
    return false
end

local function EnsureNativeTrackerWarningPopup()
    if StaticPopupDialogs[NATIVE_TRACKER_WARNING_POPUP] then return end

    StaticPopupDialogs[NATIVE_TRACKER_WARNING_POPUP] = {
        text = table.concat({
            "|cffffcc00Blizzard Native Tracker Docking Warning|r",
            "",
            "AzerothWaypoint's Tracker Viewer is currently docked into Blizzard's native Objective Tracker.",
            "",
            "This path is experimental because the modern Blizzard shared Objective Tracker can carry addon taint into the World Map. It may produce protected-action or secret-value errors, may stop working after a future WoW patch, and may eventually be removed from AWP.",
            "",
            "Use any supported custom tracker to avoid this docking path. See Tracker Viewer in AWP Help for the list.",
        }, "\n"),
        button1 = "Okay, remind me later",
        button2 = "Don't remind me again",
        timeout = 0,
        whileDead = 1,
        hideOnEscape = 0,
        showAlert = 1,
        preferredIndex = GetStaticPopupPreferredIndex(),
        OnCancel = function(_, _, reason)
            if reason ~= "clicked" then return end
            if type(NS.SetGuideTrackerViewerSetting) == "function" then
                NS.SetGuideTrackerViewerSetting("nativeDockWarningPopup", false)
            end
            if type(NS.Msg) == "function" then
                NS.Msg(
                    "Blizzard native Tracker Viewer popup disabled. It can be restored in Zygor > Tracker Viewer settings.")
            end
        end,
    }
end

function NS.MaybeShowNativeTrackerWarningPopup(attempt)
    if not IsNativeTrackerWarningRelevant() then return false end
    if NS.Internal.Dialogs.Visible(NATIVE_TRACKER_WARNING_POPUP) then
        nativeTrackerWarningHandledThisSession = true
        return true
    end
    if ShouldDeferStartupPopup(NATIVE_TRACKER_WARNING_POPUP) then
        return RetryStartupPopup(NS.MaybeShowNativeTrackerWarningPopup, attempt)
    end

    EnsureNativeTrackerWarningPopup()
    local dialog = NS.Internal.Dialogs.Show(NATIVE_TRACKER_WARNING_POPUP)
    if dialog then
        nativeTrackerWarningHandledThisSession = true
        return true
    end
    return RetryStartupPopup(NS.MaybeShowNativeTrackerWarningPopup, attempt)
end

local function CreateGuideTrackerViewerProgressStyleOptions()
    local container = CreateControlTextContainer()
    container:Add("square", "Square")
    container:Add("rounded", "Rounded")
    container:Add("none", "None")
    return container:GetData()
end

local function CreateGuideStepChatStickySummaryOptions()
    local container = CreateControlTextContainer()
    container:Add(C.ZYGOR_STEP_CHAT_STICKY_NONE, "Disabled")
    container:Add(C.ZYGOR_STEP_CHAT_STICKY_COUNT, "Count Only")
    container:Add(C.ZYGOR_STEP_CHAT_STICKY_TITLES, "Count + Titles")
    return container:GetData()
end

-- ============================================================
-- Routing and display choices
-- ============================================================

local function CreateRoutingBackendOptions()
    local function getAddOnInfo(name)
        if type(name) ~= "string" or name == "" then
            return nil
        end

        if type(C_AddOns) == "table" and type(C_AddOns.GetAddOnInfo) == "function" then
            local ok, addonName, title, notes, loadable, reason = pcall(C_AddOns.GetAddOnInfo, name)
            if ok and title ~= nil then
                return {
                    installed = true,
                    name = addonName or name,
                    title = title,
                    loadable = loadable,
                    reason = reason,
                }
            end
        end

        local getAddOnInfo = rawget(_G, "GetAddOnInfo")
        if type(getAddOnInfo) == "function" then
            local ok, addonName, title, notes, loadable, reason = pcall(getAddOnInfo, name)
            if ok and title ~= nil then
                return {
                    installed = true,
                    name = addonName or name,
                    title = title,
                    loadable = loadable,
                    reason = reason,
                }
            end
        end

        return { installed = false }
    end

    local function isAddOnInstalled(name)
        local info = getAddOnInfo(name)
        return info and info.installed == true
    end

    local function isAddOnLoaded(name)
        return type(NS.IsAddonLoaded) == "function" and NS.IsAddonLoaded(name) or false
    end

    local function FormatDependencyStatus(names, singleSuffix, pluralText)
        if #names == 1 then
            return names[1] .. " " .. singleSuffix
        end
        return pluralText
    end

    local function getAddOnGroupStatus(addonNames)
        local total = #(addonNames or {})
        local installed = 0
        local enabled = 0
        local loaded = 0
        local missingNames = {}
        local disabledNames = {}
        local unloadedNames = {}

        for _, addonName in ipairs(addonNames or {}) do
            if isAddOnInstalled(addonName) then
                installed = installed + 1
                if NS.IsAddonEnabledForCurrentCharacter(addonName) then
                    enabled = enabled + 1
                else
                    disabledNames[#disabledNames + 1] = addonName
                end
                if isAddOnLoaded(addonName) then
                    loaded = loaded + 1
                else
                    unloadedNames[#unloadedNames + 1] = addonName
                end
            else
                missingNames[#missingNames + 1] = addonName
            end
        end

        if installed == 0 then
            return "not_installed", "not installed", missingNames
        end
        if installed < total then
            return "partly_installed", FormatDependencyStatus(missingNames, "missing", "missing dependencies"),
                missingNames
        end
        if enabled == 0 then
            return "disabled", "disabled", disabledNames
        end
        if enabled < total then
            return "partly_disabled", FormatDependencyStatus(disabledNames, "disabled", "dependencies disabled"),
                disabledNames
        end
        if loaded == 0 then
            return "not_loaded", "not loaded", unloadedNames
        end
        if loaded < total then
            return "partly_loaded", FormatDependencyStatus(unloadedNames, "not loaded", "dependencies not loaded"),
                unloadedNames
        end
        return "unavailable", "unavailable", {}
    end

    local function isBackendAvailable(backendName)
        local backend = NS[backendName]
        return type(backend) == "table"
            and type(backend.IsAvailable) == "function"
            and backend.IsAvailable()
    end

    local function makeBackendOption(value, text, backendName, addonNames, reasons)
        local available = backendName == nil or isBackendAvailable(backendName)
        if available then
            return { value = value, text = text }
        end

        local statusKey, statusText, dependencyNames = getAddOnGroupStatus(addonNames)
        reasons = reasons or {}
        local reason = reasons[statusKey]
        if type(reason) == "function" then
            reason = reason(dependencyNames or {})
        end
        return {
            value = value,
            text = string.format("%s (%s)", text, statusText),
            disabled = true,
            disabledReason = reason
                or reasons.unavailable
                or (text .. " is not available for routing right now."),
        }
    end

    local catalog = NS.Internal.RoutingBackends
    local options = { makeBackendOption("direct", catalog.Label("direct")) }
    for _, entry in ipairs(catalog.entries) do
        if entry.id ~= "direct" and catalog.SupportsClient(entry) then
            options[#options + 1] = makeBackendOption(entry.id, entry.label, entry.objectKey,
                catalog.GetAddons(entry), entry.reasons)
        end
    end
    return options
end

local function CreateCombatHideModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.COMBAT_HIDE_MODE_DISABLED, "Disabled")
    container:Add(C.COMBAT_HIDE_MODE_TOMTOM, "TomTom + Travel Button")
    container:Add(C.COMBAT_HIDE_MODE_OVERLAY, "World Overlay")
    container:Add(C.COMBAT_HIDE_MODE_BOTH, "Both")
    return container:GetData()
end

local function CreateStartupHelpModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.STARTUP_HELP_MODE_ACCOUNT, "Account Wide")
    container:Add(C.STARTUP_HELP_MODE_CHARACTER, "Per Character")
    container:Add(C.STARTUP_HELP_MODE_DISABLED, "Disabled")
    return container:GetData()
end

local function CreateManualClickQueueModeOptions()
    local container = CreateControlTextContainer()
    local options = type(NS.GetManualClickQueueModeOptions) == "function" and NS.GetManualClickQueueModeOptions() or nil
    if type(options) == "table" then
        for index = 1, #options do
            local option = options[index]
            if type(option) == "table" and type(option.value) == "string" and type(option.label) == "string" then
                container:Add(option.value, option.label)
            end
        end
    end
    return container:GetData()
end

local function CreateFlightMapAutoTakeModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.FLIGHT_MAP_AUTO_TAKE_DISABLED, "Disabled")
    container:Add(C.FLIGHT_MAP_AUTO_TAKE_EXACT, "Exact Matches")
    container:Add(C.FLIGHT_MAP_AUTO_TAKE_STRONG, "Strong Matches")
    return container:GetData()
end

local function CreateFlightMapCatalogSideOptions()
    local container = CreateControlTextContainer()
    container:Add("auto", "Auto")
    container:Add("left", "Left")
    container:Add("right", "Right")
    return container:GetData()
end

local function CreateWorldOverlayInfoOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_INFO_ALL, "All")
    container:Add(C.WORLD_OVERLAY_INFO_DISTANCE, "Distance")
    container:Add(C.WORLD_OVERLAY_INFO_ARRIVAL, "Arrival Time")
    container:Add(C.WORLD_OVERLAY_INFO_DESTINATION, "Destination Name")
    container:Add(C.WORLD_OVERLAY_INFO_NONE, "None")
    return container:GetData()
end

local function CreateWorldOverlayColorModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_COLOR_AUTO, "Auto")
    container:Add(C.WORLD_OVERLAY_COLOR_CUSTOM, "Custom")
    container:Add(C.WORLD_OVERLAY_COLOR_BLUE, "Blue")
    container:Add(C.WORLD_OVERLAY_COLOR_CYAN, "Cyan")
    container:Add(C.WORLD_OVERLAY_COLOR_GOLD, "Gold")
    container:Add(C.WORLD_OVERLAY_COLOR_GRAY, "Gray")
    container:Add(C.WORLD_OVERLAY_COLOR_GREEN, "Green")
    container:Add(C.WORLD_OVERLAY_COLOR_PINK, "Pink")
    container:Add(C.WORLD_OVERLAY_COLOR_PURPLE, "Purple")
    container:Add(C.WORLD_OVERLAY_COLOR_RED, "Red")
    container:Add(C.WORLD_OVERLAY_COLOR_SILVER, "Silver")
    container:Add(C.WORLD_OVERLAY_COLOR_WHITE, "White")
    return container:GetData()
end

local function CreateWorldOverlayContextDisplayOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_CONTEXT_DISPLAY_DIAMOND_ICON, "Context Diamond + Icon")
    container:Add(C.WORLD_OVERLAY_CONTEXT_DISPLAY_ICON_ONLY, "Icon Only")
    container:Add(C.WORLD_OVERLAY_CONTEXT_DISPLAY_HIDDEN, "Hidden")
    return container:GetData()
end

local function CreateWorldOverlayBeaconStyleOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_BEACON_STYLE_BEACON, "Beacon")
    container:Add(C.WORLD_OVERLAY_BEACON_STYLE_BASE, "Base Only")
    container:Add(C.WORLD_OVERLAY_BEACON_STYLE_DISTANCE, "Distance Based")
    container:Add(C.WORLD_OVERLAY_BEACON_STYLE_OFF, "Off")
    return container:GetData()
end

local function CreateWorldOverlayWaypointModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_WAYPOINT_MODE_FULL, "Enabled")
    container:Add(C.WORLD_OVERLAY_WAYPOINT_MODE_DISABLED, "Disabled")
    return container:GetData()
end

local function CreateWorldOverlayPinpointModeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_PINPOINT_MODE_FULL, "Full")
    container:Add(C.WORLD_OVERLAY_PINPOINT_MODE_NO_PLAQUE, "Plaque Off")
    container:Add(C.WORLD_OVERLAY_PINPOINT_MODE_DISABLED, "Disabled")
    return container:GetData()
end

local function CreateWorldOverlayPlaqueTypeOptions()
    local container = CreateControlTextContainer()
    container:Add(C.WORLD_OVERLAY_PLAQUE_FANTASY, "Fantasy")
    container:Add(C.WORLD_OVERLAY_PLAQUE_MINIMAL, "Minimal")
    container:Add(C.WORLD_OVERLAY_PLAQUE_FOREVER, "Forever")
    container:Add(C.WORLD_OVERLAY_PLAQUE_BLIZZARD, "Blizzard")
    container:Add(C.WORLD_OVERLAY_PLAQUE_CLASSIC, "Classic")
    container:Add(C.WORLD_OVERLAY_PLAQUE_CLEAN, "Clean")
    container:Add(C.WORLD_OVERLAY_PLAQUE_MODERN, "Modern")
    container:Add(C.WORLD_OVERLAY_PLAQUE_GLOWING_GEMS, "Glowing Gems")
    container:Add(C.WORLD_OVERLAY_PLAQUE_HORDE, "Horde")
    container:Add(C.WORLD_OVERLAY_PLAQUE_ALLIANCE, "Alliance")
    container:Add(C.WORLD_OVERLAY_PLAQUE_FUTURE, "Future")
    container:Add(C.WORLD_OVERLAY_PLAQUE_STEAMPUNK, "Steampunk")
    return container:GetData()
end

local function RefreshWorldOverlay()
    NS.RefreshWorldOverlay()
end

local function FormatWorldOverlayDistance(value)
    local yards = tonumber(value) or 0
    if NS.GetWorldOverlaySetting("worldOverlayUseMeters") then
        local meters = yards * 0.9144
        if meters >= 1000 then
            return string.format("%.1f km", meters / 1000)
        end
        return string.format("%d m", meters + 0.5)
    end

    return string.format("%d yd", yards + 0.5)
end

local function CopyColorTable(value, fallback)
    fallback = fallback or C.WORLD_OVERLAY_COLOR_PRESETS[C.WORLD_OVERLAY_COLOR_GOLD] or { r = 0.95, g = 0.84, b = 0.44 }
    if type(value) ~= "table" then
        return {
            r = fallback.r or 1,
            g = fallback.g or 1,
            b = fallback.b or 1,
        }
    end

    return {
        r = tonumber(value.r ~= nil and value.r or value[1]) or fallback.r or 1,
        g = tonumber(value.g ~= nil and value.g or value[2]) or fallback.g or 1,
        b = tonumber(value.b ~= nil and value.b or value[3]) or fallback.b or 1,
    }
end

M.GetPreferredCustomSkin = GetPreferredCustomSkin
M.ShowCopyLinkPopup = ShowCopyLinkPopup
M.ShowReloadRecommendedPopup = ShowReloadRecommendedPopup
M.ApplySkinAndScale = ApplySkinAndScale
M.RefreshViewerChromeMode = RefreshViewerChromeMode
M.CreateSkinOptions = CreateSkinOptions
M.CreateGuideStepBackgroundHoverOptions = CreateGuideStepBackgroundHoverOptions
M.CreateGuideTrackerViewerProgressStyleOptions = CreateGuideTrackerViewerProgressStyleOptions
M.CreateGuideStepChatStickySummaryOptions = CreateGuideStepChatStickySummaryOptions
M.CreateRoutingBackendOptions = CreateRoutingBackendOptions
M.CreateCombatHideModeOptions = CreateCombatHideModeOptions
M.CreateStartupHelpModeOptions = CreateStartupHelpModeOptions
M.CreateManualClickQueueModeOptions = CreateManualClickQueueModeOptions
M.CreateFlightMapAutoTakeModeOptions = CreateFlightMapAutoTakeModeOptions
M.CreateFlightMapCatalogSideOptions = CreateFlightMapCatalogSideOptions
M.CreateWorldOverlayInfoOptions = CreateWorldOverlayInfoOptions
M.CreateWorldOverlayColorModeOptions = CreateWorldOverlayColorModeOptions
function M.CreateGuideTrackerViewerColorModeOptions()
    local options = CreateWorldOverlayColorModeOptions()
    table.insert(options, 2, { value = "theme", text = "UI colors" })
    return options
end

M.CreateWorldOverlayContextDisplayOptions = CreateWorldOverlayContextDisplayOptions
M.CreateWorldOverlayBeaconStyleOptions = CreateWorldOverlayBeaconStyleOptions
M.CreateWorldOverlayPlaqueTypeOptions = CreateWorldOverlayPlaqueTypeOptions
M.CreateWorldOverlayWaypointModeOptions = CreateWorldOverlayWaypointModeOptions
M.CreateWorldOverlayPinpointModeOptions = CreateWorldOverlayPinpointModeOptions
M.RefreshWorldOverlay = RefreshWorldOverlay
M.FormatWorldOverlayDistance = FormatWorldOverlayDistance
M.CopyColorTable = CopyColorTable
