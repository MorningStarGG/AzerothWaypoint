local path = dofile("tests/native_path.lua")
local addon = "!KalielsTracker"
local initialized, moved = addon .. ".TRACKER_INITIALIZED", addon .. ".MODULES_ORDER_CHANGED"

local function Check(client)
    local f = dofile("tests/daylight_fixture.lua")
    local NS = AzerothWaypointNS
    local I = NS.Internal
    for _, file in ipairs({ "core/core", "core/util", "core/routing_backends", "core/db_defaults", "core/db",
        "core/guide_settings", "interface/overlap_review", "interface/overlap_sources" }) do
        dofile(file .. ".lua")
    end
    AzerothWaypointDB = { routingBackend = "direct" }
    local awpProfile = NS.ApplyDBDefaults()
    AzerothWaypointCharDB = {}
    I.GetCharacterDB = function() return AzerothWaypointCharDB end
    local kalielLoaded = true
    C_AddOns = {
        IsAddOnLoaded = function(name) return name == addon and kalielLoaded or name == "TomTom" end,
        GetAddOnMetadata = function(name, field)
            assert(name == addon and field == "Title")
            return "Kaliel's Tracker"
        end,
    }
    NS.IsAddonInstalled = function(name) return name == addon end
    NS.IsAddonEnabledForCurrentCharacter = function(name) return name == addon end
    tContains = function(values, wanted)
        for _, value in ipairs(values) do if value == wanted then return true end end
    end
    LibStub, KalielsTrackerDB = nil, {}
    tinsert, tremove, strlenutf8 = table.insert, table.remove, string.len
    UnitFactionGroup = function() return "Alliance" end
    UnitClass = function() return "Mage", "MAGE" end
    UnitRace = function() return "Human", "Human" end
    UnitNameUnmodified = function() return "Test" end
    GetLocale = function() return "enUS" end
    GetRealmName = function() return "Test Realm" end
    GetCurrentRegion = function() return 1 end
    GetCurrentRegionName = function() return "US" end
    local function Native(relative) return assert(loadfile(path(client, addon .. "/" .. relative))) end
    Native("Libs/LibStub/LibStub.lua")()
    Native("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")()
    Native("Libs/AceDB-3.0/AceDB-3.0.lua")()
    local ace = LibStub("AceDB-3.0")
    ace:New({}, { profile = { addonTomTom = true } })
    local database = ace:New("KalielsTrackerDB", { profile = { addonTomTom = false } }, true)
    assert(I.GetKalielTrackerDB() == database)

    local owners = { "Another addon" }
    TomTom = {
        IsFeatureSuppressed = function(_, feature)
            assert(feature == "poi"); return #owners > 0, owners
        end
    }
    local function Row()
        for _, row in ipairs(I.OverlapReview.Rows()) do
            if row.source.id == "kalielTomTom" then return row end
        end
        error("Kaliel compatibility row missing")
    end
    assert(Row().enabled == false and Row().running == false)
    assert(Row().choices[1].label == "Turn on Kaliel's TomTom integration")
    database.profile.addonTomTom = true
    owners[2] = "Kaliel's Tracker"
    assert(Row().active and Row().running)
    awpProfile.routingEnabled = false
    assert(not Row().active and Row().running)
    awpProfile.routingEnabled = true
    local stale = Row()
    stale.choice = "native"
    database:SetProfile("Different profile")
    assert(not I.OverlapReview.Apply({ stale }) and not Row().reviewed and not database.profile.addonTomTom)
    database:SetProfile("Default")
    local keep = Row()
    keep.choice = "keep"
    local applied, _, reload = I.OverlapReview.Apply({ keep })
    assert(applied and not reload and Row().reviewed and Row().enabled)
    local waypoint = { stype = 1, id = 2, type = 3, mapID = 4, extra = true }
    database.char.waypoint = waypoint
    local turnOff = Row()
    turnOff.choice = "native"
    f.combat = true
    assert(not I.OverlapReview.Apply({ turnOff }) and Row().enabled)
    f.combat = false
    applied, _, reload = I.OverlapReview.Apply({ turnOff })
    assert(applied and reload == turnOff.source.title and not Row().enabled and Row().running)
    assert(not waypoint.stype and not waypoint.id and not waypoint.type and waypoint.mapID == 0 and waypoint.extra)
    owners[2] = nil
    assert(not Row().running)
    local turnOn = Row()
    turnOn.choice = "native"
    applied, _, reload = I.OverlapReview.Apply({ turnOn })
    assert(applied and reload == turnOn.source.title and Row().enabled and not Row().running)
    kalielLoaded = false
    assert(Row().unavailable == "unloaded" and #Row().choices == 0)
    kalielLoaded = true

    local callbacks = {}
    EventRegistry = {
        RegisterCallback = function(_, event, callback, owner) callbacks[event] = { callback, owner } end,
        UnregisterCallback = function(_, event, owner)
            assert(callbacks[event][2] == owner); callbacks[event] = nil
        end,
    }
    local layouts, pendingRetries, attachments = 0, 0, 0
    C_Timer.NewTicker = function()
        pendingRetries = pendingRetries + 1
        return { Cancel = function() pendingRetries = pendingRetries - 1 end }
    end
    local native, quest, journey = { uiOrder = 1 }, { uiOrder = 2 }, { uiOrder = 3 }
    KT_TestNative, KT_TestQuest, KT_TestJourney = native, quest, journey
    database.profile.modulesOrder = { "KT_TestNative", "KT_TestQuest", "KT_TestJourney" }
    local container = f.Frame()
    container.init, container.modules = true, { native, quest, journey }
    function container:MarkDirty()
        assert(self.needsSorting)
        layouts = layouts + 1
        table.sort(self.modules, function(a, b) return a.uiOrder < b.uiOrder end)
        self.needsSorting = false
    end

    KT_ObjectiveTrackerFrame = container
    local scrollChild, child = nil, f.Frame()
    _G[addon .. "Frame"] = { Scroll = { GetScrollChild = function() return scrollChild end }, Child = child }
    dofile("integrations/guides/viewer_host.lua")
    dofile("integrations/guides/viewer_controller.lua")
    local viewer = I.GuideTrackerViewer
    local guide = f.Frame()
    guide._awpGuideProvider, guide.isCollapsed = "zygor", true
    local controller = viewer.CreateViewerController({
        providerKey = "zygor",
        isEnabled = function() return true end,
        createModule = function() return guide end,
        onAttach = function() attachments = attachments + 1 end,
    })
    assert(not controller:Attach() and pendingRetries == 1 and layouts == 0)
    assert(not callbacks[addon .. ".INIT"] and callbacks[initialized])
    scrollChild = child
    callbacks[initialized][1]()
    assert(not callbacks[initialized] and controller:IsAttached() and attachments == 1 and pendingRetries == 0)
    assert(container.modules[3] == guide and guide.uiOrder > quest.uiOrder and guide.uiOrder < journey.uiOrder)

    local modules = {}
    local kaliel = { db = database, NewSubsystem = function() return modules end }
    function kaliel:SendSignal(event)
        callbacks[addon .. "." .. event][1]()
    end

    Native("Core/System/Subsystems/Modules.lua")(addon, kaliel)
    modules:Init()
    kaliel.Module_Move(3, "up")
    assert(layouts == 2 and container.modules[2] == journey and container.modules[3] == guide
        and container.modules[4] == quest and attachments == 1 and guide.isCollapsed)
    kaliel.Module_Move(2, "down")
    assert(layouts == 3 and container.modules[2] == quest and container.modules[3] == guide
        and container.modules[4] == journey and attachments == 1)
    viewer.Host.RefreshGuideOrder()
    dofile("integrations/guides/viewer_host.lua")
    assert(viewer.Host.IsKTReady() and not callbacks[initialized] and layouts == 3)
    KT_ObjectiveTrackerFrame = nil
    assert(viewer.Host.GetHostID() == "blizzard" and viewer.Host.IsKTReady())
end

Check("retail")
Check("forever")
print("Kaliel compatibility, startup and native module ordering passed on Retail and Forever")
