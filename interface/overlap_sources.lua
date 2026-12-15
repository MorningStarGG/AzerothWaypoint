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
        Review.CarrierChanged = function(previous, current)
            if not current or not previous or previous.backend ~= current.backend or previous.finalMapID ~= current.finalMapID
                or previous.finalX ~= current.finalX or previous.finalY ~= current.finalY then
                Review.Invalidate("polestarTrail")
            end
            if (previous and previous.hasTravelAction or false) ~= (current and current.hasTravelAction or false) then
                Review.Invalidate("polestarCast")
            end
        end
        local function CastChanged()
            local carrier = NS.State and NS.State.routing and NS.State.routing.carrierState
            if carrier and carrier.hasTravelAction then Review.Invalidate("polestarCast") end
        end
        runtime.On("WAYPOINT_CHANGED", function()
            Review.Invalidate("polestarTrail")
            CastChanged()
        end)
        runtime.On("ROUTE_CHANGED", CastChanged)
        runtime.On("ROUTE_ADVANCED", CastChanged)
        runtime.On("GUIDE_SHOWN", CastChanged)
        runtime.On("POLESTAR_HIDDEN", CastChanged)
        runtime.On("POLESTAR_PAUSED", CastChanged)
        runtime.On("MODE_CHANGED", function()
            Review.Invalidate("polestarFlight")
            Review.Invalidate("polestarTrail")
            Review.Invalidate("polestarCast")
        end)
        runtime.On("SETTING_CHANGED", function(path)
            if path == "" or path == "qol" or path == "qol.flightAutoTake" then Review.Invalidate("polestarFlight") end
            if path == "" or path == "nav" or path == "nav.worldTrail" then Review.Invalidate("polestarTrail") end
            if path == "" or path == "nav" or path == "nav.gameMarker" then Review.Invalidate("polestarGameMarker") end
            if path == "" or path == "nav" or path == "nav.castPrompt" or path == "nav.arrow" or path == "ui.shown" then
                Review.Invalidate("polestarCast")
            end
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
        local function Changed()
            Review.Invalidate(key)
            Review.Invalidate(key .. "Flight")
        end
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

-- ============================================================
-- Guide flight automation
-- ============================================================
-- The same readers drive the review and the last check before a guide
-- ticket is purchased. Only reviewed choices write native preferences.
local flightSelectors = {}
local function FlightSetting(key, name, addons, read, set, detail, watch, yieldMethod, labels)
    local source = {
        id = key .. "Flight",
        title = name .. " automatic flights",
        addons = addons,
        read = function()
            local owner, enabled, scope, pause = read()
            if owner and type(enabled) == "boolean" then
                local settings = NS.GetFlightMapAssistSettings()
                return owner, enabled, NS.IsRoutingEnabled() and settings.marker
                    and settings.autoTakeMode ~= NS.Constants.FLIGHT_MAP_AUTO_TAKE_DISABLED
                    and not pause and not (yieldMethod and yieldMethod()), scope, nil, pause
            end
        end,
        set = set,
        detail = detail,
        watch = watch,
        action = labels and labels.pause or "Turn off " .. name .. " automatic flights",
        restore = labels and labels.resume or "Turn on " .. name .. " automatic flights",
        keep = "Keep " .. name .. " automatic flights"
    }
    Review.Register(source)
    flightSelectors[#flightSelectors + 1] = { read = read, yields = yieldMethod }
end

local function NativeRuntime(field)
    local api = I[field]
    return api and api.GetRuntime and api.GetRuntime()
end

-- Install once on the native automatic entry point. The player's map click,
-- Polestar's step key and WoWPro's other NPC interactions stay independent.
local function AutomaticGate(runtime, method, shouldYield)
    local wrapped
    local function install()
        local object = runtime()
        if not object or type(object[method]) ~= "function" or object[method] == wrapped then return end
        local native = object[method]
        wrapped = function(...)
            if NS.OwnsNavigation() and (not shouldYield or shouldYield()) then return false end
            return native(...)
        end
        object[method] = wrapped
    end
    return install, function()
        local object = runtime()
        return wrapped ~= nil and object and object[method] == wrapped and (not shouldYield or shouldYield())
    end
end

local function PolestarFlight()
    local r = NativeRuntime("PolestarProvider")
    return r and r.QoL and r.QoL.Flight
end
local installPolestar, polestarYields = AutomaticGate(PolestarFlight, "AutoTake")

FlightSetting("polestar", "Polestar", { Polestar = true }, function()
        local r = NativeRuntime("PolestarProvider")
        local db = rawget(_G, "PolestarDB")
        if r and db and r.Get and PolestarFlight() then
            return db.settings, r.Get("qol.flightAutoTake"),
                r.Profiles and r.Profiles.Active and r.Profiles.Active(),
                r.LiteMode and r.LiteMode() and "Paused in Lite Mode" or nil
        end
    end, function(_, enabled) NativeRuntime("PolestarProvider").Set("qol.flightAutoTake", enabled) end,
    "Polestar waits while AWP has a route. Its saved automatic flight setting applies again when AWP releases navigation. You can still open the flight map and use Polestar's step key.",
    installPolestar, polestarYields)

FlightSetting("beeline", "Beeline", { Beeline = true }, function()
        local r = NativeRuntime("BeelineProvider")
        if r and r.db then return r.db, r.db.autoFly end
    end, function(db, enabled)
        db.autoFly = enabled
        NativeRuntime("BeelineProvider").Fire("FR_SETTINGS", "autoFly")
    end,
    "The setting inside Beeline Take route flights controls Beeline's automatic flight and Automatically opening the flight map. Both wait while AWP owns a route. Your Beeline setting applies again afterward.",
    nil, function() return I.BeelineNavigation and I.BeelineNavigation.FlightGateInstalled() end)

local competing =
" When enabled, this addon can take its own flight. AWP only marks guide-suggested flights so you can choose."
FlightSetting("zygor", "Zygor", { ZygorGuidesViewer = true, ZygorGuidesViewerForever = true }, function()
        local z, p = GetZygorProfile()
        if p then return p, p.autotaxi, z.db.GetCurrentProfile and z.db:GetCurrentProfile() end
    end, function(_, enabled) GetZygorProfile():SetOption("Automation", enabled and "autotaxi on" or "autotaxi off") end,
    "Changes Automatically take suggested flight paths in the current Zygor profile." .. competing,
    WatchMethod("zygorFlight", GetZygorProfile, "SetOption", function(_, _, cmd)
        return type(cmd) == "string" and cmd:match("^autotaxi") ~= nil
    end))

local function DugiFlightSetting()
    local d = rawget(_G, "DugisGuideViewer")
    local key = rawget(_G, "DGV_AUTOFLIGHTPATHSELECT")
    if d and d.chardb and key ~= nil and type(d.UserSetting) == "function" and type(d.SetDB) == "function" then
        return d, key
    end
end

FlightSetting("dugi", "Dugi", { DugisGuideViewerZ = true }, function()
        local d, key = DugiFlightSetting()
        if d then return d.chardb, d:UserSetting(key) end
    end, function(owner, enabled)
        local d, key = DugiFlightSetting()
        if d and d.chardb == owner then d:SetDB(enabled, key) end
    end,
    "Changes Auto Select Flight Path under Dugi Arrow for this character." .. competing,
    WatchMethod("dugiFlight", function() return rawget(_G, "DugisGuideViewer") end, "SetDB",
        function(_, _, key) return key == rawget(_G, "DGV_AUTOFLIGHTPATHSELECT") end))

FlightSetting("apr", "APR", { APR = true }, function()
        local r = NativeRuntime("APRProvider")
        local p = r and r.settings and r.settings.profile
        if p then return p, p.autoFlight, r.settings.GetCurrentProfile and r.settings:GetCurrentProfile() end
    end, function(p, enabled) p.autoFlight = enabled end,
    "Changes automatic flight selection in the current APR profile." .. competing)

if I.RXPProvider then
    FlightSetting("rxp", "RestedXP", { RXPGuides = true }, function()
            local r = I.RXPProvider.GetRuntime()
            local settings = r and r.settings
            local p = settings and settings.profile
            if p then return p, p.enableFPAutomation, settings.GetSettingsDB and settings.GetSettingsDB() end
        end, function(p, enabled) p.enableFPAutomation = enabled end,
        "Changes Flight Path automation in the current RestedXP profile." .. competing, WatchRXPSettings)
end

local function WoWProMayBoard()
    local character = I.GetCharacterDB()
    return not character or not character.holdWoWProFlights
end
local installWoWPro, wowproYields = AutomaticGate(function() return rawget(_G, "WoWPro") end,
    "TakeTaxi", function() return not WoWProMayBoard() end)
FlightSetting("wowpro", "WoWPro", { WoWPro = true }, function()
        local runtime = rawget(_G, "WoWPro")
        local saved = rawget(_G, "WoWProCharDB")
        if runtime and type(runtime.TakeTaxi) == "function" and type(saved) == "table" and saved.AutoSelect then
            return I.GetCharacterDB(), WoWProMayBoard()
        end
    end, function(character, enabled) character.holdWoWProFlights = not enabled or nil end,
    "While WoWPro AutoSelect is on, choose whether WoWPro can board while AWP has a route. This character's choice leaves WoWPro's quest and NPC automation available." ..
    competing,
    installWoWPro, wowproYields, {
        pause = "Pause WoWPro flights while AWP navigates",
        resume = "Allow WoWPro flights while AWP navigates",
    })

function I.GuideFlightConflict()
    for _, selector in ipairs(flightSelectors) do
        local ok, _, enabled, _, pause = pcall(selector.read)
        if not ok then return true end
        if enabled and not pause and not (selector.yields and selector.yields()) then return true end
    end
    return false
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

local function PolestarDisplay(id, path, name, detail, available, overlaps, addons)
    Review.Register({
        id = id,
        title = "Polestar " .. name,
        forever = true,
        addons = addons,
        settingsAddon = id == "polestarTrail" and "Polestar_GroundTrail" or "Polestar",
        detail = detail,
        action = "Turn off Polestar's " .. name,
        restore = "Turn on Polestar's " .. name,
        keep = "Keep Polestar's " .. name,
        read = function()
            local r = I.PolestarProvider.GetRuntime()
            local db = rawget(_G, "PolestarDB")
            if not (r and db and db.settings and r.Get and r.Set and available(r)) then return end
            local enabled = r.Get(path)
            local pause = r.LiteMode and r.LiteMode() and "Paused in Lite Mode" or nil
            if id == "polestarGameMarker" then
                enabled = I.PolestarProvider.GetSavedNavigationOption(path)
                pause = I.PolestarProvider.GetFollowerStatus() and "Paused while AWP navigates" or nil
            end
            if type(enabled) ~= "boolean" then return end
            local carrier = NS.State and NS.State.routing and NS.State.routing.carrierState
            return db.settings, enabled, not pause and carrier and NS.IsRoutingEnabled() and overlaps(r, carrier),
                r.Profiles and r.Profiles.Active and r.Profiles.Active(), nil, pause
        end,
        set = function(_, enabled) I.PolestarProvider.GetRuntime().Set(path, enabled) end,
    })
end

PolestarDisplay("polestarTrail", "nav.worldTrail", "ground trail",
    "Polestar draws a trail to its own target. You can keep it when following the same route. The trail has limited calibration while AWP owns the game's pin, and can lead elsewhere when the planner or destination differs.",
    function(r)
        return r.WorldTrail and NS.IsAddonEnabledForCurrentCharacter("Polestar_GroundTrail")
    end, function(r, carrier)
        local point = I.PolestarPresentation.Call(r.Nav, "GetTarget")
        if not point then return false end
        local map, x, y = I.PolestarPresentation.Coordinates(r, point.work or point)
        return carrier.backend ~= "polestar" or map ~= carrier.finalMapID or not x or not y or not carrier.finalX or
            not carrier.finalY
            or math.abs(x - carrier.finalX) > .0001 or math.abs(y - carrier.finalY) > .0001
    end, { Polestar = true, Polestar_GroundTrail = true })

PolestarDisplay("polestarCast", "nav.castPrompt", "travel button",
    "Polestar can show a button for its next Hearthstone or teleport while AWP shows the travel action for your route. This changes the button beside Polestar's arrow. Its step key and guide action buttons have separate settings.",
    function(r) return r.Nav and r.Nav.prompts end,
    function(r) return NS.State.routing.specialActionState ~= nil and r.Nav.prompts.Wanted() ~= nil end,
    { Polestar = true })

PolestarDisplay("polestarGameMarker", "nav.gameMarker", "game waypoint marker",
    "Polestar's Show the way with the game's marker setting is paused while AWP owns navigation. Your preference applies again when AWP releases navigation.",
    function(r) return r.Nav and type(r.Nav.LightMarker) == "function" end,
    function() return false end, { Polestar = true })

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

local sylingAddon = "SylingTracker"

Review.Register({
    id = "sylingTomTom",
    title = "Syling Tracker TomTom integration",
    settingsAddon = sylingAddon,
    addons = { [sylingAddon] = true, TomTom = true },
    action = "Turn off Syling Tracker's TomTom integration",
    restore = "Turn on Syling Tracker's TomTom integration",
    keep = "Keep Syling Tracker's TomTom integration",
    reload = true,
    detail =
    "Syling Tracker can set the TomTom arrow when a tracked quest changes. Turning this off lets AWP control the arrow and keeps the tracker available. Reloading clears any arrow waypoint Syling Tracker already added.",
    read = function()
        local addon, syling = rawget(_G, sylingAddon), rawget(_G, "Syling")
        local api = addon and addon.API
        if not api or not api.GetSetting or not api.SetSetting or not syling then return end
        local settings = syling(sylingAddon).SavedVariables
        if not settings or not settings.GetCurrentProfile then return end
        return api, api.GetSetting("enableTomTom"), NS.IsRoutingEnabled(), settings.GetCurrentProfile()
    end,
    set = function(api, enabled) api.SetSetting("enableTomTom", enabled) end,
})

-- These account settings also apply when AuroraGuide is used without AWP.
local function AuroraSetting(key, title, label, detail, default, tracker)
    local function Owner()
        local r = rawget(_G, "AuroraGuide")
        if r then return r[tracker and "Tracker" or "UI"] end
    end
    local method = tracker and "Apply" or "ApplySettings"
    local id = "aurora_" .. key
    Review.Register({
        id = id,
        title = title,
        forever = true,
        addons = { AuroraGuide = true },
        detail = detail,
        action = "Turn off " .. label,
        restore = "Turn on " .. label,
        keep = "Keep " .. label,
        watch = WatchMethod(id, Owner, method),
        read = function()
            local r, owner = rawget(_G, "AuroraGuide"), Owner()
            if not r or not r.db or not owner or not owner[method] then return end
            local value = r.db[key]
            if value == nil then value = default end
            local eligible = NS.IsRoutingEnabled()
            if tracker then
                eligible = false
                for _, guide in ipairs(NS.GetGuideTrackerViewerOrder()) do
                    if NS.GetGuideTrackerViewerProviderSettings(guide).enabled then
                        eligible = true; break
                    end
                end
            end
            return r.db, value == true, eligible
        end,
        set = function(db, enabled)
            db[key] = enabled
            local owner = Owner()
            owner[method](owner)
        end,
    })
end

AuroraSetting("arrow", "AuroraGuide compass arrow", "AuroraGuide's compass arrow",
    "Show Arrow in AuroraGuide's display settings controls its compass and detached arrow. TomTom can point to the same step.",
    true)
AuroraSetting("autoWaypoint", "AuroraGuide automatic waypoints", "automatic AuroraGuide waypoints",
    "AuroraGuide can place a map waypoint when its step changes. Automatic placement waits while AWP owns navigation. You can still place a waypoint yourself.",
    false)
AuroraSetting("hideTracker", "AuroraGuide tracker hiding", "AuroraGuide tracker hiding",
    "Hide Quest Tracker in AuroraGuide's display settings can hide the tracker that holds your AWP guides. Turn it off to keep that tracker visible.",
    false, true)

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
    title = "Ellesmere custom quest tracker",
    addons = { EllesmereUIQuestTracker = true },
    detail =
    "Guide Viewers share Ellesmere's custom tracker when it is enabled. Turning it off moves your guides to the next available tracker, including Blizzard's experimental docking.",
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
        local e = UI()
        local module = e and e._ModuleNS and e._ModuleNS.EllesmereUIQuestTracker
        local eqt = rawget(_G, "EllesmereUIQuestTracker")
        local qt = eqt and eqt.DB and eqt.DB()
        if qt and qt ~= eqt._tmpDB and module and module.SetCustomTrackerWanted then
            local host = hosts.EllesmereHost
            local status, count, failure = host.GetStatus()
            local running = module.UseCustomTracker()
            local selected = running and hosts.Host.IsEllesmereHost()
            local hidesGuides = selected and status == "attached" and count > 0 and
            not host.SupportsGuideOnlyVisibility()
            local note = selected and (failure or (hidesGuides and "Guides hide when this tracker is empty")) or nil
            return qt, module.CustomTrackerWanted(qt),
                hidesGuides or (selected and failure ~= nil),
                e.GetActiveProfileName(), running, note
        end
    end,
    set = function(qt, enabled) UI()._ModuleNS.EllesmereUIQuestTracker.SetCustomTrackerWanted(qt, enabled) end,
})
