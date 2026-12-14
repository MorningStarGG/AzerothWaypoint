-- Each decision writes its guide's switch. An idle guide can still expose
-- the saved preference, and a missing settings owner is read-only.
local runtime = {
    questierouter = { db = { arrow = { shown = true } } },
    apr = { settings = { profile = { showArrow = true } } },
    rxp = { settings = { profile = { disableArrow = false } } },
    polestar = {}
}
local ready, routed, character = true, "apr", {}
local routingEnabled = true
local installed, loaded = {}, {}
local assist = { marker = true, autoTakeMode = "disabled" }
---@type table<string, any>
local I = { GetCharacterDB = function() return character end }
local NS = {
    Internal = I,
    IsWoWForever = function() return true end,
    IsAddonInstalled = function(name) return installed[name] == true end,
    IsAddonLoaded = function(name) return loaded[name] == true end,
    IsRoutingEnabled = function() return routingEnabled end,
    GetFlightMapAssistSettings = function() return assist end,
    Constants = { FLIGHT_MAP_AUTO_TAKE_DISABLED = "disabled" },
    GetActiveGuideProvider = function() return routed end,
    GetGuideTrackerViewerProviderSettings = function() return { enabled = true } end
}
_G.AzerothWaypointNS, _G.AzerothWaypointCharDB = NS, character
_G.InCombatLockdown = function() return false end
local z = { db = { profile = { arrowshow = true } } }
NS.ZGV = function() return z end
function z:SetOption(group, cmd)
    assert(group == "Navi" and (cmd == "arrowshow off" or cmd == "arrowshow on"))
    self.db.profile.arrowshow = cmd == "arrowshow on"
end

local d = { chardb = { [7] = true, [10] = false, [11] = false } }
_G.DugisGuideViewer = d
function d:UserSetting(k) return self.chardb[k] end

function d:SetDB(v, k)
    assert(k == 7 or k == 57); self.chardb[k] = v
end

local p = { ["nav.arrow"] = true, ["nav.useTomTomArrow"] = false, ["nav.arrowToFollower"] = false }
_G.PolestarDB = { settings = p }
runtime.polestar.Get = function(k) return p[k] end
runtime.polestar.Set = function(k, v)
    assert(k == "nav.arrowToFollower" or k == "nav.worldTrail" or k == "nav.castPrompt"); p[k] = v
end
local arrowUpdates, fires, refreshes = 0, 0, 0
local rxp = runtime.rxp
local profileName, hasWaypoint, paused = "Default", true, false
rxp.settings.GetSettingsDB = function() return profileName end
rxp.settings.profile.enableFPAutomation = true
local failArrowUpdate = false
rxp.UpdateArrowData = function()
    if failArrowUpdate then error("native rebuild failed") end
    arrowUpdates = arrowUpdates + 1
    rxp.arrowVisible = hasWaypoint and not paused and not rxp.settings.profile.disableArrow
end
runtime.apr.Arrow = { RefreshVisibility = function() refreshes = refreshes + 1 end }
function runtime.questierouter:Fire(event)
    assert(event == "SETTINGS_CHANGED"); fires = fires + 1
end

for key, field in pairs({ apr = "APRProvider", rxp = "RXPProvider", polestar = "PolestarProvider", questierouter = "QuestieRouterProvider" }) do
    local r = runtime[key]
    I[field] = {
        GetRuntime = function() return r end,
        GetSnapshot = function() return { state = ready and "ready" or "idle", id = "guide", target = true } end
    }
end
dofile("interface/overlap_review.lua")
dofile("interface/overlap_sources.lua")
local review = I.OverlapReview
local function find(id)
    for _, row in ipairs(review.Rows()) do if row.source.id == id then return row end end
end
for _, id in ipairs({ "zygor", "dugi", "apr", "rxp", "questierouter", "polestar" }) do
    local on = assert(find(id))
    assert(on.enabled and on.active, id)
    if id == "polestar" then
        assert(on.choices[1].label == "Hide Polestar's arrow while followed")
        assert(on.source.onLabel == "May show while followed")
    elseif id == "questierouter" then
        assert(on.source.detail:find("/qr settings", 1, true) and on.source.detail:find("/qr arrow", 1, true))
    end
    on.choice = "native"
    local ok, problem = review.Apply({ on })
    assert(ok and not problem, id)
    local off = assert(find(id))
    assert(off.enabled == false and not off.active, id)
    if id == "polestar" then
        assert(p["nav.arrowToFollower"] and p["nav.arrow"] and not p["nav.useTomTomArrow"])
        assert(off.choices[1].label == "Allow Polestar's arrow while followed")
        assert(off.source.offLabel == "Hides while followed")
    end
    off.choice = "native"
    ok, problem = review.Apply({ off })
    local restored = assert(find(id))
    assert(ok and not problem and restored.enabled and restored.reviewed, id)
end
assert(p["nav.arrow"] and not p["nav.useTomTomArrow"] and not p["nav.arrowToFollower"])
assert(not d.chardb[10] and not d.chardb[11])
assert(arrowUpdates == 2 and rxp.arrowVisible and fires == 2 and refreshes == 2)
paused = true
for _, enabled in ipairs({ false, true }) do
    local arrow = assert(find("rxp"))
    arrow.choice = "native"
    assert(review.Apply({ arrow }) and rxp.settings.profile.disableArrow == not enabled)
    assert(not rxp.arrowVisible, "Arrow setting bypassed native pause")
end
failArrowUpdate = true
local failedArrow = assert(find("rxp"))
failedArrow.choice = "native"
assert(not review.Apply({ failedArrow }) and not rxp.settings.profile.disableArrow,
    "Failed visibility update left an unapplied preference saved")
failArrowUpdate = false

assert(not find("rxpFlight").active, "Native automation alone triggered an overlap")
assist.autoTakeMode = "exact"
assist.marker = false
assert(not find("rxpFlight").active, "Auto-take offered a conflict with Flight Map Assist off")
assist.marker, routingEnabled = true, false
assert(not find("rxpFlight").active, "Auto-take offered a conflict with AWP routing off")
routingEnabled = true
local flight = assert(find("rxpFlight"))
assert(flight.active and flight.choices[2].label == "Keep RestedXP automatic flights")
flight.choice = "keep"
assert(review.Apply({ flight }) and rxp.settings.profile.enableFPAutomation and find("rxpFlight").reviewed)
flight = find("rxpFlight")
flight.choice = "native"
profileName = "Other"
assert(not find("rxpFlight").reviewed and not review.Apply({ flight }) and rxp.settings.profile.enableFPAutomation,
    "A stale RestedXP profile selection changed flight automation")
flight = find("rxpFlight")
flight.choice = "native"
assert(review.Apply({ flight }) and not rxp.settings.profile.enableFPAutomation
    and assist.marker and assist.autoTakeMode == "exact" and not rxp.settings.profile.disableArrow,
    "Only the native flight setting should change")
flight = find("rxpFlight")
flight.choice = "native"
assert(review.Apply({ flight }) and rxp.settings.profile.enableFPAutomation)
-- Every enabled independent selector yields a manual guide offer. The
-- scoped WoWPro setting controls taxi selection alone, including restoration.
rxp.settings.profile.enableFPAutomation = false
assert(not find("dugiFlight"), "Dugi exposed an unavailable flight setting")
_G.DGV_AUTOFLIGHTPATHSELECT = 57
d.chardb[57] = true
local dugiFlight = find("dugiFlight")
assert(dugiFlight.enabled and I.GuideFlightConflict())
dugiFlight.choice = "native"
assert(review.Apply({ dugiFlight }) and d.chardb[57] == false and d.chardb[7] and not I.GuideFlightConflict(),
    "The Dugi flight choice changed another setting or left the conflict active")

WoWProCharDB = { AutoSelect = true }
local calls, owns = 0, true
WoWPro = { TakeTaxi = function() calls = calls + 1 end }
NS.OwnsNavigation = function() return owns end
review.AddonLoaded("WoWPro")
local wow = assert(find("wowproFlight"))
assert(wow.enabled and I.GuideFlightConflict())
wow.choice = "native"
assert(review.Apply({ wow }) and WoWProCharDB.AutoSelect and not I.GuideFlightConflict())
WoWPro.TakeTaxi()
assert(calls == 0, "WoWPro boarded while paused")
owns = false
WoWPro.TakeTaxi()
assert(calls == 1, "WoWPro stayed paused after AWP released the route")
wow = find("wowproFlight")
wow.choice = "native"
assert(review.Apply({ wow }) and I.GuideFlightConflict())
ready = false
local idle = assert(find("apr"))
assert(idle.enabled and not idle.active and #idle.choices == 1)
runtime.apr.settings = nil
installed.APR = true
NS.IsAddonEnabledForCurrentCharacter = function() return true end
local unloaded = assert(find("apr"))
assert(not unloaded.owner and unloaded.enabled == nil and #unloaded.choices == 0 and unloaded.unavailable == "unloaded")
-- A manual route can use the Polestar planner and still have a different
-- destination than its native guide. The player owns both display switches.
do
    local target = { map = 12, x = 40, y = 60 }
    local cast, lite, follower
    I.PolestarPresentation = {
        Call = function(obj, key) return obj[key]() end,
        Coordinates = function(_, t) return t.map, t.x / 100, t.y / 100 end
    }
    runtime.polestar.Nav = {
        GetTarget = function() return target end,
        LightMarker = function() end,
        prompts = { Wanted = function() return cast end }
    }
    runtime.polestar.LiteMode = function() return lite end
    I.PolestarProvider.GetSavedNavigationOption = function(path) return p[path] end
    I.PolestarProvider.GetFollowerStatus = function() return follower end
    runtime.polestar.WorldTrail = {}
    p["nav.worldTrail"], p["nav.castPrompt"], p["nav.gameMarker"] = true, true, true
    local carrier = { finalMapID = 12, finalX = .4, finalY = .6, backend = "polestar" }
    NS.State = { routing = { carrierState = carrier } }
    assert(not find("polestarTrail").active and not find("polestarCast").active)
    carrier.finalX = .3
    local trail = assert(find("polestarTrail"))
    assert(trail.active and p["nav.worldTrail"])
    lite = true
    local paused = assert(find("polestarTrail"))
    assert(paused.enabled and not paused.active and paused.pause == "Paused in Lite Mode")
    lite, follower = false, true
    local marker = assert(find("polestarGameMarker"))
    assert(marker.enabled and not marker.active and marker.pause == "Paused while AWP navigates")
    follower = false
    assert(find("polestarGameMarker").enabled and not find("polestarGameMarker").pause)
    trail.choice = "keep"
    assert(review.Apply({ trail }) and p["nav.worldTrail"])
    carrier.finalX, carrier.backend = .4, "direct"
    assert(find("polestarTrail").active)
    target = nil
    assert(not find("polestarTrail").active)
    cast = "item"
    assert(not find("polestarCast").active)
    NS.State.routing.specialActionState = {}
    local action = assert(find("polestarCast"))
    assert(action.active)
    action.choice = "native"
    assert(review.Apply({ action }) and not p["nav.castPrompt"] and p["nav.worldTrail"] and p["nav.arrow"])
end
-- A native tracker preference can hide another provider's docked Viewer.
installed.AuroraGuide, loaded.AuroraGuide = true, true
NS.GetGuideTrackerViewerOrder = function() return { "auroraguide", "polestar" } end
NS.GetGuideTrackerViewerProviderSettings = function(k) return { enabled = k == "polestar" } end
local appearance, tracker = 0, 0
_G.AuroraGuide = {
    db = { hideTracker = true },
    Tracker = { Apply = function() tracker = tracker + 1 end },
    UI = { ApplySettings = function() appearance = appearance + 1 end }
}
for _, spec in ipairs({ { "arrow", true }, { "autoWaypoint", false }, { "hideTracker", true } }) do
    local id = "aurora_" .. spec[1]
    local row = assert(find(id))
    assert(row.enabled == spec[2], id)
    if spec[1] == "hideTracker" then assert(row.active) end
    row.choice = "native"
    assert(review.Apply({ row }) and AuroraGuide.db[spec[1]] == not spec[2])
end
assert(appearance == 2 and tracker == 1)
AuroraGuide.Tracker = nil
assert(not find("aurora_hideTracker").owner)
print("Guide overlap settings round trip through each native switch, idle and unavailable states stay distinct")
