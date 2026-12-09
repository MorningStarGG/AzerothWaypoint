-- Exercise the shared presentation and native frame lifecycle without a client.
assert(loadfile("tests/addon_load_order_test.lua"))()
local ns = AzerothWaypointNS
local m, routing = ns.Internal.WorldOverlay, ns.State.routing
local now, ghost, canSet = 100, true, false
---@type number?, number
local corpseX, corpseY = .77, .59
local distance, corpseReads, hostWrites = 100, 0, 0
---@type number?, number?
local nextX, nextY
local userPoint, tracked
local mapID = 1426
Enum.SuperTrackingType = { Corpse = 1, UserWaypoint = 2 }
local priority = Enum.SuperTrackingType.Corpse

GetTime = function() return now end
UnitIsDeadOrGhost = function() return ghost end
IsInInstance = function() return false end
IsIndoors = function() return false end
CreateVector2D = function(x, y) return { x = x, y = y } end
UiMapPoint = { CreateFromVector2D = function(map, position) return { uiMapID = map, position = position } end }
C_Map = {
    GetBestMapForUnit = function() return mapID end,
    GetMapInfo = function() return { mapType = 3, parentMapID = 0 } end,
    CanSetUserWaypointOnMap = function() return canSet end,
    HasUserWaypoint = function() return userPoint ~= nil end,
    GetUserWaypoint = function() return userPoint end,
    SetUserWaypoint = function(point)
        hostWrites = hostWrites + 1; userPoint = point
    end,
    ClearUserWaypoint = function()
        hostWrites = hostWrites + 1; userPoint = nil
    end,
}
C_SuperTrack = {
    GetHighestPrioritySuperTrackingType = function() return priority end,
    IsSuperTrackingUserWaypoint = function() return tracked end,
    SetSuperTrackedUserWaypoint = function(value)
        hostWrites = hostWrites + 1; tracked = value
    end,
}
C_DeathInfo = {
    GetCorpseMapPosition = function(map)
        assert(map == mapID)
        corpseReads = corpseReads + 1
        if corpseX then return { x = corpseX, y = corpseY } end
    end
}
local screenX = 320
local frame = {
    IsShown = function() return true end,
    GetCenter = function() return screenX, 280 end,
}
C_Navigation = {
    GetFrame = function() return frame end,
    HasValidScreenPosition = function() return true end,
    GetDistance = function() return distance end,
    GetNextWaypointForMap = function() return nextX, nextY end,
}
function UIParent:GetLeft() return 0 end

function UIParent:GetBottom() return 0 end

function UIParent:GetRight() return 1000 end

function UIParent:GetTop() return 800 end

SuperTrackedFrame = CreateFrame("Frame", nil, UIParent)
local stockIcon = SuperTrackedFrame:CreateTexture()
stockIcon:SetAlpha(.8)
function stockIcon:IsObjectType(kind) return kind == "Texture" end

function SuperTrackedFrame:GetRegions() return stockIcon end

TomTomCrazyArrow = CreateFrame("Frame", nil, UIParent)
ns.State.init.playerLoggedIn = true

-- Keep host selection, mode selection, artwork suppression and content
-- resolution real. Capture the existing renderer's input without drawing UI.
local updateNavigator = m.UpdateNavigatorFrame
for _, name in ipairs({ "EnsureWaypointFrame", "EnsurePinpointFrame", "EnsureNavigatorFrame",
    "ApplyOverlayAdornmentStyleToAll", "HideAllFrames", "RenderNativeOverlayVisuals" }) do
    m[name] = function() end
end
local drawnIcon, drawnTitle
local function capture(icon, title) drawnIcon, drawnTitle = icon, title end
m.UpdateWaypointFrame, m.UpdatePinpointFrame = capture, capture
m.UpdateNavigatorFrame = function(icon) capture(icon, m.target.title) end
assert(loadfile("world_overlay/core/api.lua"))()
ns.InitializeNativeWorldOverlay = m.EnsureDriverRoot
local setting = "worldOverlayShowCorpseDuringWalking"
assert(ns.GetWorldOverlaySetting(setting) == false)

local authority = {
    identity = ns.BuildCorpseIdentity(mapID, corpseX, corpseY),
    title = "My Corpse",
    sourceAddon =
    "TomTom"
}
local function publish(role, x, y, title)
    local uid = {}
    routing.tomTomArrowTarget = uid
    local carrier = {
        authority = authority,
        source = "manual",
        uid = uid,
        title = title,
        kind = role == "destination" and "corpse" or "route",
        routeLegKind = role,
        sig = ns.Signature(mapID, x, y),
        finalMapID = mapID,
        finalX = .77,
        finalY = .59
    }
    local snapshot = ns.ResolvePresentation(carrier)
    ns.SyncWorldOverlay(uid, mapID, x, y, snapshot.overlayTitle, carrier.source, carrier.kind, snapshot)
    return snapshot
end
local function verifyCorpse(mode)
    assert(m.derived.mode == mode and m.derived.anchorFrame == frame and m.derived.distance == distance)
    assert(drawnIcon == m.Config.ICON_SPECS.corpse and drawnTitle == "My Corpse" and stockIcon:GetAlpha() == 0)
    assert(hostWrites == 0, "The read-only corpse overlay wrote to the native user waypoint")
end

-- Direct to the corpse after a reload, including a map that refuses user waypoints.
publish("destination", .77, .59, "My Corpse")
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
ns.OnNativeNavFrameCreated()
verifyCorpse("waypoint")
local seen = corpseReads
for _ = 1, 10 do ns.UpdateNativeWorldOverlay() end
assert(corpseReads == seen, "Repeated layout queried a verified corpse")

-- The stock marker only yields while TomTom visibly owns the walking leg.
local walking = publish("carrier", .71, .56, "Follow the path")
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == 0)
TomTomCrazyArrow:Hide()
ns.UpdateNativeWorldOverlay()
assert(stockIcon:GetAlpha() == .8)
TomTomCrazyArrow:Show()
routing.tomTomArrowTarget = {}
ns.UpdateNativeWorldOverlay()
assert(stockIcon:GetAlpha() == .8, "An unrelated TomTom arrow hid the stock corpse marker")

ns.SetWorldOverlaySetting(setting, true)
assert(ns.Internal.CopyProfileSettings(ns.GetDB())[setting] == true)
ns.RefreshWorldOverlay()
verifyCorpse("waypoint")
local walkUID = ns.State.worldOverlay.uid
assert(walking.carrierTitle == "Follow the path" and m.target.x == .77 and m.target.y == .59)
assert(ns.State.worldOverlay.kind == "route" and ns.State.worldOverlay.x == .71 and m.target.uid ~= walkUID)
local messages = {}
ns.Msg = function(message) messages[#messages + 1] = message end
ns.Internal.Interface.commands.handleWaytype("")
assert(messages[1]:find("kind=corpse", 1, true) and messages[2]:find("x=0.77", 1, true))

local nextWalking = publish("carrier", .74, .58, "Follow the road")
assert(nextWalking.corpseDestination == walking.corpseDestination and corpseReads == seen)
verifyCorpse("waypoint")
screenX = 10
ns.UpdateNativeWorldOverlay()
now = now + .16
ns.UpdateNativeWorldOverlay()
verifyCorpse("navigator")
screenX = 320
ns.SetWorldOverlaySetting(setting, false)
ns.RefreshWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == 0)
distance, now = 20, now + 1
publish("destination", .77, .59, "My Corpse")
verifyCorpse("pinpoint")

-- A restricted number still has numeric type in WoW. Simulate that at the
-- API boundary and verify the next readable update recovers normally.
local restrictedNumber = 19.875
local restrictNavigation = true
issecretvalue = function(value) return restrictNavigation and value == restrictedNumber end
distance, now = restrictedNumber, now + .16
assert(m.GetTargetDistance() == nil and m.cachedDistance == nil, "Restricted distance entered the overlay cache")
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
distance, now = 20, now + .16
ns.UpdateNativeWorldOverlay()
verifyCorpse("pinpoint")

screenX = restrictedNumber
local navigator = CreateFrame("Frame", nil, UIParent)
function navigator:SetPoint() error("The navigator used a restricted frame center") end

m.overlay.navigator = navigator
updateNavigator(m.Config.ICON_SPECS.corpse)
m.overlay.navigator = nil
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
screenX = 320
ns.UpdateNativeWorldOverlay()
verifyCorpse("pinpoint")

nextX, nextY = restrictedNumber, corpseY
m.InvalidateCorpseFrameProof()
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
nextX, nextY, now = corpseX, corpseY, now + .51
ns.UpdateNativeWorldOverlay()
verifyCorpse("pinpoint")
restrictNavigation = false

-- Native redirect, missing corpse coordinates, and a disappearing frame.
nextX, nextY = .5, .5
m.InvalidateCorpseFrameProof()
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
nextX, nextY, corpseX = nil, nil, nil
m.InvalidateCorpseFrameProof()
ns.UpdateNativeWorldOverlay()
seen = corpseReads
corpseX = .77
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "hidden" and corpseReads == seen)
now = now + .51
ns.UpdateNativeWorldOverlay()
verifyCorpse("pinpoint")
ns.OnNativeNavFrameDestroyed()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8 and hostWrites == 0)
ns.OnNativeNavFrameCreated()
verifyCorpse("pinpoint")

-- Disabling the overlay, clearing its route, or replacing the corpse must
-- restore Blizzard's marker and leave its waypoint slot alone.
ns.SetWorldOverlaySetting("worldOverlayEnabled", false)
ns.RefreshWorldOverlay()
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8)
ns.SetWorldOverlaySetting("worldOverlayEnabled", true)
ns.RefreshWorldOverlay()
verifyCorpse("pinpoint")
ns.SyncWorldOverlay({}, mapID, .5, .5, "Unrelated", "manual", "manual")
assert(m.derived.mode == "hidden" and stockIcon:GetAlpha() == .8 and hostWrites == 0)
ns.ClearWorldOverlay()
assert(not m.target.active and stockIcon:GetAlpha() == .8)

-- If the client allows a user waypoint to own the frame while ghosted,
-- the existing travel overlay can still follow the active walking leg.
canSet, priority, distance = true, Enum.SuperTrackingType.UserWaypoint, 100
now = now + 1
publish("carrier", .71, .56, "Follow the path")
assert(userPoint and userPoint.position.x == ns.StabilizeCoordForUserWaypoint(.71)
    and tracked and m.derived.mode == "waypoint")
assert(drawnTitle == "Follow the path" and hostWrites == 2 and not m.overlay.corpseOverlayVisible)

-- A resurrected player's guide uses the same user-waypoint path.
ghost, now = false, now + 1
ns.SyncWorldOverlay({}, mapID, .5, .5, "Guide after resurrection", "guide", "guide")
assert(userPoint and userPoint.position.x == ns.StabilizeCoordForUserWaypoint(.5)
    and tracked and m.derived.mode == "waypoint")
assert(hostWrites == 3 and not m.overlay.corpseOverlayVisible)

-- An exact user waypoint can still use its readable placement even when the
-- navigation distance is unavailable. It recovers distance on the next read.
nextX, nextY = userPoint.position.x, userPoint.position.y
restrictNavigation = true
distance, now = restrictedNumber, now + .16
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "waypoint" and m.derived.distance == nil and hostWrites == 3)
distance, now = 100, now + .16
ns.UpdateNativeWorldOverlay()
assert(m.derived.mode == "waypoint" and m.derived.distance == 100 and hostWrites == 3)
print("Corpse and waypoint modes, restricted navigation values, and native artwork restoration passed")
