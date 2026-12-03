-- ============================================================
-- Addon overlap settings
-- ============================================================
--
-- Each reader identifies the live settings owner and the actual overlap.
-- A writer runs only for a reviewed choice. The review reads the owner and
-- outcome again before reporting success.

local NS = _G.AzerothWaypointNS
local I = NS.Internal
local Review = I.OverlapReview

local function GetZygorProfile()
    local Z = type(NS.ZGV) == "function" and NS.ZGV() or rawget(_G, "ZygorGuidesViewer") or rawget(_G, "ZGV")
    local profile = Z and Z.db and Z.db.profile or nil
    if type(profile) ~= "table" then
        return Z, nil
    end
    return Z, profile
end

local function SetZygorArrow(profile, enabled)
    local z = GetZygorProfile()
    if z.SetOption then z:SetOption("Navi", enabled and "arrowshow on" or "arrowshow off") end
    if profile.arrowshow ~= enabled then
        profile.arrowshow = enabled
        if z.Pointer then z.Pointer:UpdateArrowVisibility() end
    end
end

local function DugiSettings()
    local d = rawget(_G, "DugisGuideViewer")
    if not (d and d.chardb and d.UserSetting and d.SetDB) then return end
    local value = d:UserSetting(rawget(_G, "DGV_DUGIARROW") or 7)
    if value == nil then return end
    return d.chardb, value, NS.IsRoutingEnabled()
        and not d:UserSetting(rawget(_G, "DGV_TOMTOMARROW") or 11)
        and not d:UserSetting(rawget(_G, "DGV_CARBONITEARROW") or 10)
end

local function SetDugiArrow(_, enabled)
    local d = rawget(_G, "DugisGuideViewer")
    local key = rawget(_G, "DGV_DUGIARROW") or 7
    d:SetDB(enabled, key)
    local check = rawget(_G, "DGV.ChkBox" .. key)
    if check then check:SetChecked(enabled) end
    local arrow = d.Modules and d.Modules.DugisArrow
    local frame = rawget(_G, "DugisArrowFrame")
    if arrow and frame and d:IsModuleLoaded("DugisArrow") then
        frame:SetShown(enabled and arrow:getNumWaypoints() > 0 and not d:UserSetting(rawget(_G, "DGV_TOMTOMARROW") or 11)
            and not d:UserSetting(rawget(_G, "DGV_CARBONITEARROW") or 10))
        arrow:setArrowTexture()
    end
end

-- ============================================================
-- Native guide arrows
-- ============================================================

local function WatchMethod(id, get, method, relevant)
    local watched
    return function()
        local object = get()
        if object and object ~= watched and type(object[method]) == "function" then
            watched = object
            hooksecurefunc(object, method, function(...)
                if not relevant or relevant(...) then Review.Invalidate(id) end
            end)
        end
    end
end

local function NativeArrow(key, title, name, addons, legacyKey, read, set, detail, watch)
    Review.Register({
        id = key,
        title = title,
        addons = addons,
        read = read,
        set = set,
        watch = watch,
        detail = detail,
        action = "Turn off " .. name .. "'s arrow",
        restore = "Turn on " .. name .. "'s arrow",
        keep = "Keep both arrows",
        legacy = function() return AzerothWaypointCharDB and AzerothWaypointCharDB[legacyKey] end,
    })
end

NativeArrow("zygor", "Zygor Guides Viewer arrow", "Zygor", { ZygorGuidesViewer = true, ZygorGuidesViewerForever = true },
    "zygorArrowPromptShown", function()
        local z, profile = GetZygorProfile()
        if profile then
            return profile, profile.arrowshow ~= false, NS.IsRoutingEnabled(),
                z.db.GetCurrentProfile and z.db:GetCurrentProfile()
        end
    end, SetZygorArrow,
    "Zygor's built-in arrow can point to the same guide step as AWP's TomTom arrow. Its setting is Waypoint Arrow > Enable Waypoint Arrow in your Zygor profile.",
    WatchMethod("zygor", GetZygorProfile, "SetOption", function(_, _, cmd)
        return type(cmd) == "string" and (cmd == "arrowshow" or cmd:match("^arrowshow%s") ~= nil)
    end))

NativeArrow("dugi", "Dugi Guides arrow", "Dugi", { DugisGuideViewerZ = true }, "dugiArrowPromptShown",
    DugiSettings, SetDugiArrow,
    "Dugi's built-in arrow can point to the same guide step as AWP's TomTom arrow. Dugi Arrow > Show Dugi Arrow controls it for this character.",
    WatchMethod("dugi", function() return rawget(_G, "DugisGuideViewer") end, "SetDB", function(_, _, key)
        return key == rawget(_G, "DGV_DUGIARROW") or key == rawget(_G, "DGV_TOMTOMARROW")
            or key == rawget(_G, "DGV_CARBONITEARROW")
    end))

local function GuideInUse(key)
    return NS.GetActiveGuideProvider() == key or NS.GetGuideTrackerViewerProviderSettings(key).enabled
end

local function Ready(key, snapshot)
    if not snapshot or snapshot.state ~= "ready" then return false end
    if key == "apr" then return snapshot.target ~= nil end
    return snapshot.id ~= nil
end

-- Both RestedXP choices belong to the same native settings profile.
local watchedRXP
local function WatchRXPSettings()
    local runtime = I.RXPProvider.GetRuntime()
    local settings = runtime and runtime.settings
    if not settings or watchedRXP == settings then return end
    watchedRXP = settings
    local function Changed()
        Review.Invalidate("rxp")
        Review.Invalidate("rxpFlight")
    end
    for _, method in ipairs({ "RefreshProfile", "CopyProfile", "ResetProfile" }) do
        if type(settings[method]) == "function" then hooksecurefunc(settings, method, Changed) end
    end
    local registry = LibStub and LibStub("AceConfigRegistry-3.0", true)
    if registry and runtime.title then
        local receiver = {}
        registry.RegisterCallback(receiver, "ConfigTableChange", function(_, name)
            if name == runtime.title then Changed() end
        end)
    end
end

local function WatchGuideSettings(key, runtime)
    if key == "questierouter" and runtime.On then
        runtime:On("SETTINGS_CHANGED", function() Review.Invalidate(key) end)
    elseif key == "polestar" and runtime.On then
        runtime.On("SETTING_CHANGED", function(path)
            if path == "" or path == "nav" or path == "nav.arrow" or path == "nav.arrowToFollower" or path == "nav.useTomTomArrow" then
                Review.Invalidate(key)
            end
        end)
    end
    if key == "rxp" then WatchRXPSettings() end
    local settings = runtime.settings
    local db = key == "apr" and settings and settings.db
    if db and db.RegisterCallback then
        -- AceDB keys callbacks by receiver, never replace the guide's own.
        local receiver = {}
        local function Changed() Review.Invalidate(key) end
        for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
            db.RegisterCallback(receiver, event, Changed)
        end
    end
end

local function SnapshotArrow(key, api, name, addon, legacy, settings, set, detail, action, restore, onLabel, offLabel)
    if not api then return end
    local ready, subscribed, observed
    local function Watch()
        local runtime = api.GetRuntime()
        if runtime and runtime ~= observed then
            observed = runtime
            WatchGuideSettings(key, runtime)
        end
        if subscribed then return end
        subscribed = true
        ready = Ready(key, api.GetSnapshot())
        api.Subscribe(function(snapshot)
            local value = Ready(key, snapshot)
            if value ~= ready then
                ready = value; Review.Invalidate(key)
            end
        end)
    end
    Review.Register({
        id = key,
        title = name .. " guide arrow",
        addons = { [addon] = true },
        watch = Watch,
        onLabel = onLabel,
        offLabel = offLabel,
        detail = detail,
        set = set,
        action = action or ("Turn off " .. name .. "'s arrow"),
        restore = restore or ("Turn on " .. name .. "'s arrow"),
        keep = onLabel and "Keep current setting" or "Keep both arrows",
        legacy = function() return AzerothWaypointCharDB and AzerothWaypointCharDB[legacy] end,
        read = function()
            local runtime = api.GetRuntime()
            if not runtime then return end
            local owner, enabled, scope, canOverlap = settings(runtime)
            if not owner then return end
            local eligible = canOverlap ~= false and NS.IsRoutingEnabled() and Ready(key, api.GetSnapshot())
            if eligible then
                if key == "apr" then eligible = NS.GetActiveGuideProvider() == key else eligible = GuideInUse(key) end
            end
            return owner, enabled == true, eligible, scope
        end,
    })
end

SnapshotArrow("apr", I.APRProvider, "APR", "APR", "aprArrowPromptShown", function(r)
        local p = r.settings and r.settings.profile
        if p then
            return p, p.showArrow ~= false,
                r.settings.db and r.settings.db.GetCurrentProfile and r.settings.db:GetCurrentProfile()
        end
    end, function(p, enabled)
        p.showArrow = enabled
        local arrow = I.APRProvider.GetRuntime().Arrow
        if arrow then arrow:RefreshVisibility() end
    end,
    "Azeroth Pilot Reloaded can show its own arrow alongside TomTom for the current route step. Arrow > Show Arrow controls it in your APR profile.")

SnapshotArrow("rxp", I.RXPProvider, "RestedXP", "RXPGuides", "rxpArrowPromptShown", function(r)
        local p = r.settings and r.settings.profile
        if p and type(r.UpdateArrowData) == "function" then
            return p, not p.disableArrow, r.settings.GetSettingsDB()
        end
    end, function(p, enabled)
        local runtime = I.RXPProvider.GetRuntime()
        local previous = p.disableArrow
        p.disableArrow = not enabled
        local ok = pcall(runtime.UpdateArrowData)
        if not ok then p.disableArrow = previous end
        return ok
    end,
    "RestedXP can show its own arrow alongside TomTom for the current guide step. Turning it off here selects Hide waypoint arrow in your RestedXP profile.")

if I.RXPProvider then
    Review.Register({
        id = "rxpFlight",
        title = "RestedXP Flight Path automation",
        addons = { RXPGuides = true },
        watch = WatchRXPSettings,
        detail =
        "RestedXP can board a flight for its current guide step, and AWP can board for your active route. This changes Flight Path automation in your RestedXP profile. You can still choose a flight yourself.",
        action = "Turn off RestedXP Flight Path automation",
        restore = "Turn on RestedXP Flight Path automation",
        keep = "Keep both settings",
        read = function()
            local runtime = I.RXPProvider.GetRuntime()
            local settings = runtime and runtime.settings
            local profile = settings and settings.profile
            if not profile or type(profile.enableFPAutomation) ~= "boolean" then return end
            local flight = NS.GetFlightMapAssistSettings()
            local eligible = NS.IsRoutingEnabled() and flight.marker
                and flight.autoTakeMode ~= NS.Constants.FLIGHT_MAP_AUTO_TAKE_DISABLED
            return profile, profile.enableFPAutomation, eligible, settings.GetSettingsDB()
        end,
        set = function(profile, enabled) profile.enableFPAutomation = enabled end,
    })
end

SnapshotArrow("questierouter", I.QuestieRouterProvider, "QuestieRouter", "QuestieRouter",
    "questieRouterArrowPromptShown", function(q)
        if q.db and q.db.arrow then return q.db.arrow, q.db.arrow.shown end
    end, function(arrow, enabled)
        arrow.shown = enabled
        I.QuestieRouterProvider.GetRuntime():Fire("SETTINGS_CHANGED")
    end,
    "This shows or hides QuestieRouter's own arrow for all characters. AWP can still follow the guide through TomTom. Type /qr settings and look for Arrow under Window, arrow and target, or use /qr arrow to toggle it directly.")

SnapshotArrow("polestar", I.PolestarProvider, "Polestar", "Polestar", "polestarArrowPromptShown",
    function(r)
        local db = rawget(_G, "PolestarDB")
        return db and db.settings, not r.Get("nav.arrowToFollower"),
            r.Profiles and r.Profiles.Active and r.Profiles.Active(),
            r.Get("nav.arrow") or r.Get("nav.useTomTomArrow") or false
    end, function(_, native) I.PolestarProvider.GetRuntime().Set("nav.arrowToFollower", not native) end,
    "Polestar can hide its own arrow while AWP or another addon shows its destination. If you allow Polestar's arrow while followed and its arrow is enabled, you may see two arrows. AWP can follow Polestar either way. In Polestar settings, find Let a following addon show the way under Guide > Arrow & routes > Other waypoints.",
    "Hide Polestar's arrow while followed", "Allow Polestar's arrow while followed", "May show while followed",
    "Hides while followed")

-- ============================================================
-- Waypoint displays and tracker availability
-- ============================================================

local kalielAddon = "!KalielsTracker"

Review.Register({
    id = "kalielTomTom",
    title = "Kaliel's Tracker TomTom integration",
    settingsAddon = kalielAddon,
    addons = { [kalielAddon] = true, TomTom = true },
    action = "Turn off Kaliel's TomTom integration",
    restore = "Turn on Kaliel's TomTom integration",
    keep = "Keep Kaliel's TomTom integration",
    reload = true,
    detail =
    "Kaliel's TomTom integration can clear Blizzard tracking when AWP's arrow changes targets. Turn it off to give AWP control and keep using Kaliel's Tracker. This changes the current Kaliel profile.",
    read = function()
        if not NS.IsAddonLoaded(kalielAddon) then return end
        local tomtom = NS.GetTomTom()
        if not tomtom or type(tomtom.IsFeatureSuppressed) ~= "function" then return end
        local database = I.GetKalielTrackerDB()
        local profile = database and database.profile
        local title = C_AddOns.GetAddOnMetadata(kalielAddon, "Title")
        if not profile or type(profile.addonTomTom) ~= "boolean" or type(title) ~= "string" or title == "" then return end
        local _, owners = tomtom:IsFeatureSuppressed("poi")
        if type(owners) ~= "table" then return end
        local running = not not tContains(owners, title)
        return profile, profile.addonTomTom, NS.IsRoutingEnabled(), database:GetCurrentProfile(), running
    end,
    set = function(profile, enabled)
        local database = I.GetKalielTrackerDB()
        if not database or database.profile ~= profile then return false end
        profile.addonTomTom = enabled
        local waypoint = not enabled and database.char and database.char.waypoint
        if type(waypoint) == "table" then
            waypoint.stype, waypoint.id, waypoint.type, waypoint.mapID = nil, nil, nil, 0
        end
    end,
})

local function AddonChoice(id, name, detail, active, overlay, legacy, afterDisable)
    Review.Register({
        id = id,
        title = id == "zygorWaypoint" and "ZygorWaypoint (older version of AWP)" or name,
        addons = { [name] = true },
        detail = detail,
        action = "Disable " .. name,
        restore = "Enable " .. name,
        keep = overlay and "Keep both world markers" or "Keep both addons enabled",
        overlay = overlay,
        legacy = legacy,
        afterDisable = afterDisable,
        reload = true,
        read = function()
            if NS.IsAddonInstalled(name) then
                return name, NS.IsAddonEnabledForCurrentCharacter(name), active(), nil, NS.IsAddonLoaded(name)
            end
        end,
        set = function(_, enabled) return NS.SetAddonEnabledForCurrentCharacter(name, enabled) end,
    })
end
AddonChoice("zygorWaypoint", "ZygorWaypoint",
    "ZygorWaypoint was AzerothWaypoint's original addon name. If both copies are enabled, both try to control navigation. Disable the old copy for this character to use AWP.",
    function() return true end)
AddonChoice("waypointUI", "WaypointUI",
    "WaypointUI and AWP both display world waypoints. The addon choice applies to this character.",
    NS.IsWorldOverlayEnabled, true, function() return NS.GetWaypointUIPromptVersion() ~= nil end,
    NS.MarkPendingOverviewReplayForCurrentCharacter)

local function UI() return rawget(_G, "EllesmereUI") end

local function Marker()
    local ui = UI()
    return ui and ui._InGameNavigation
end

Review.Register({
    id = "ellesmereMarker",
    forever = true,
    title = "Ellesmere world waypoint marker",
    addons = { EllesmereUIForeverEssentials = true },
    overlay = true,
    action = "Turn off Ellesmere marker",
    restore = "Turn on Ellesmere marker",
    keep = "Keep both world markers",
    detail =
    "Ellesmere can draw a marker over your tracked destination alongside AWP's world overlay. Show Waypoints in the World in Forever Essentials controls the Ellesmere marker account-wide.",
    legacy = NS.HasDismissedEllesmereMarkerPrompt,
    watch = WatchMethod("ellesmereMarker", Marker, "Set"),
    read = function()
        local marker = NS.IsWoWForever() and Marker()
        if marker and marker.Set then
            local enabled = marker.Get("enabled")
            if type(enabled) == "boolean" then return marker, enabled, NS.IsWorldOverlayEnabled() end
        end
    end,
    set = function(marker, enabled) marker.Set(enabled) end,
})

Review.Register({
    id = "ellesmereArrow",
    title = "Ellesmere Waypoint Arrow",
    settingsAddon = "EllesmereUIQoL",
    addons = { EllesmereUIQoL = true, TomTom = true },
    detail =
    "Ellesmere's movable arrow and TomTom can both point to your tracked destination. Waypoint Arrow in Ellesmere Quality of Life controls it for your current profile.",
    action = "Turn off Ellesmere arrow",
    restore = "Turn on Ellesmere arrow",
    keep = "Keep both arrows",
    watch = WatchMethod("ellesmereArrow", UI, "_applyWaypointArrow"),
    read = function()
        local e = UI()
        if not (e and e._applyWaypointArrow and e.QoLExtrasSet and e.GetActiveProfileData) then return end
        local config = e.QoLExtrasGet("waypointArrow")
        local profile = e.GetActiveProfileData()
        local qol = profile and profile.addons and profile.addons.EllesmereUIQoL
        if not qol then return end
        local t = NS.GetTomTom()
        local eligible = NS.IsRoutingEnabled() and t and t.profile and t.profile.arrow and t.profile.arrow.enable
        return qol, config and config.enabled == true or false, eligible, e.GetActiveProfileName()
    end,
    set = function(_, enabled)
        local e = UI()
        local config = CopyTable(e.QoLExtrasGet("waypointArrow") or {})
        config.enabled = enabled
        e.QoLExtrasSet("waypointArrow", config)
        e._applyWaypointArrow()
    end,
})

Review.Register({
    id = "ellesmereTracker",
    forever = true,
    title = "Ellesmere custom quest tracker",
    addons = { EllesmereUIQuestTracker = true },
    detail =
    "Ellesmere hides docked guides when its tracker is empty. Turning off its custom tracker moves your guides to the next available tracker, including Blizzard's experimental docking.",
    watch = WatchMethod("ellesmereTracker", function()
        local e = UI()
        return e and e._ModuleNS and e._ModuleNS.EllesmereUIQuestTracker
    end, "SetCustomTrackerWanted"),
    action = "Turn off Ellesmere tracker",
    restore = "Turn on Ellesmere tracker",
    keep = "Keep Ellesmere tracker",
    reload = true,
    read = function()
        local hosts = I.GuideTrackerViewer
        if not NS.IsWoWForever() then return end
        local e = UI()
        local module = e and e._ModuleNS and e._ModuleNS.EllesmereUIQuestTracker
        local eqt = rawget(_G, "EllesmereUIQuestTracker")
        local qt = eqt and eqt.DB and eqt.DB()
        if qt and qt ~= eqt._tmpDB and module and module.SetCustomTrackerWanted then
            local status, count = hosts.EllesmereHost.GetStatus()
            return qt, module.CustomTrackerWanted(qt),
                hosts.Host.IsEllesmereHost() and status == "attached" and count > 0,
                e.GetActiveProfileName(), module.UseCustomTracker()
        end
    end,
    set = function(qt, enabled) UI()._ModuleNS.EllesmereUIQuestTracker.SetCustomTrackerWanted(qt, enabled) end,
})
