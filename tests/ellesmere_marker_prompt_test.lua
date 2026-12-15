-- Real review/shell/guide settings, simulated game frames and native options.
local f = dofile("tests/controller_fixture.lua")
local NS, frame = f.NS, f.FrameMethods
local I = NS.Internal
UIParent:SetSize(1024, 768)
function frame:UnregisterEvent(event) self.events[event] = nil end

function frame:GetStringWidth() return self:GetUnboundedStringWidth() end

function frame:LockHighlight() end

function frame:UnlockHighlight() end

_G.UISpecialFrames, _G.tinsert = {}, table.insert
StaticPopup_Visible = function() end
local reads, writes, overlayWrites, ignored, overlay, custom = 0, 0, 0, false, true, true
local enabled, legacy = true, false
local account, qt, profile, name = { enabled = true, size = 52 }, {}, { addons = { EllesmereUIQoL = {} } }, "Default"
local character = {}
local reloads, messages = {}, {}
local loadedAddons = { WaypointUI = true, ZygorWaypoint = true }
local enabledAddons = { WaypointUI = true, ZygorWaypoint = true }
local guid = "Player-91-00000001"
---@type string?
local playerGUID = guid
local apiWrites = 0
_G.UnitNameUnmodified = function() return "Fixture" end
_G.UnitGUID = function(unit)
    assert(unit == "player"); return playerGUID
end
_G.GetBuildInfo = function() return "fixture", "0", "date", f.forever and 16001 or 120105 end
_G.C_AddOns = {
    IsAddOnLoaded = function(id) return loadedAddons[id] == true end,
    DoesAddOnExist = function(id) return enabledAddons[id] ~= nil end,
    GetAddOnEnableState = function(id, characterID)
        if characterID ~= guid then return 2 end
        return enabledAddons[id] and 2 or 0
    end,
    EnableAddOn = function(id, characterID)
        assert(characterID == guid)
        enabledAddons[id], apiWrites = true, apiWrites + 1
    end,
    DisableAddOn = function(id, characterID)
        assert(characterID == guid)
        enabledAddons[id], apiWrites = false, apiWrites + 1
    end,
}
dofile("core/util.lua")
local tomtom = { profile = { arrow = { enable = true } } }
_G.CopyTable = function(value)
    local copy = {}; for k, v in pairs(value) do copy[k] = v end; return copy
end
AzerothWaypointCharDB = character
NS.GetTomTom = function() return tomtom end
NS.IsRoutingEnabled = function() return true end
NS.IsWorldOverlayEnabled = function() return overlay end
NS.SetWorldOverlaySetting = function(key, value)
    assert(key == "worldOverlayEnabled"); overlay = value; overlayWrites = overlayWrites + 1
end
NS.HasDismissedEllesmereMarkerPrompt = function() return legacy end
NS.GetWaypointUIPromptVersion = function() return nil end
NS.VERSION = "current"
NS.Msg = function(message) messages[#messages + 1] = message end
I.GetCharacterDB = function() return character end
I.Profiles = { GetSelection = function() return "awp-default" end }
I.GuideTrackerViewer.Host = { IsEllesmereHost = function() return custom end }
local guidesKeepTrackerVisible = false
I.GuideTrackerViewer.EllesmereHost = {
    GetStatus = function() return "attached", 1 end,
    SupportsGuideOnlyVisibility = function() return guidesKeepTrackerVisible end,
}
EllesmereUIQuestTracker = { DB = function() return qt end }
local wanted = true
local qr = { state = "loading" }
local listener
I.QuestieRouterProvider = {
    GetRuntime = function() end, GetSnapshot = function() return qr end, Subscribe = function(fn) listener = fn end,
}
---@type {enabled:boolean, size:number}?
local ownConfig
EllesmereUI = {
    _InGameNavigation = {
        Get = function()
            reads = reads + 1; return enabled
        end,
        Set = function(value)
            assert(not f.combat); writes = writes + 1; if not ignored then enabled = value end
        end
    },
    _ModuleNS = {
        EllesmereUIQuestTracker = {
            CustomTrackerWanted = function(db)
                assert(db == qt); return wanted
            end,
            UseCustomTracker = function() return custom end,
            SetCustomTrackerWanted = function(db, value)
                assert(db == qt); wanted = value
            end
        }
    },
    QoLExtrasGet = function(key)
        assert(key == "waypointArrow"); return ownConfig or account
    end,
    QoLExtrasSet = function(_, v) ownConfig = v end,
    _applyWaypointArrow = function() end,
    GetActiveProfileData = function() return profile end,
    GetActiveProfileName = function() return name end,
}
f.controller = false
dofile("interface/appearance/controller.lua")
dofile("interface/appearance/visuals.lua")
dofile("interface/framework/panels.lua")
dofile("interface/menus.lua")
dofile("interface/startup_notices.lua")
dofile("interface/overlap_review.lua")
dofile("interface/overlap_sources.lua")
dofile("interface/options/overlap_window.lua")
I.Interface.options = {
    RefreshWorldOverlay = function() end,
    ShowReloadRecommendedPopup = function(list)
        reloads[#reloads + 1] =
            list
    end
}
local review = I.OverlapReview
local function byID(rows, id)
    for _, row in ipairs(rows) do if row.source.id == id then return row end end
end
local function click(button) button:GetScript("OnClick")(button) end
local function reviewWindow() return rawget(_G, "AWPAddonOverlapReview") end
local function view(id)
    local found = assert(reviewWindow()).views[id]
    return found and found.row and found
end
assert(not reviewWindow())
f.combat = true; review.Start(); f.Flush()
assert(not reviewWindow() and writes == 0 and reads == 0)
AWPHelpFrame = CreateFrame("Frame"); AWPHelpFrame:Show()
f.combat = false; review.Wake(); f.Flush(); assert(not reviewWindow())
AWPHelpFrame:Hide(); f.Flush()
local win = assert(reviewWindow())
assert(win:IsShown() and win.close.label:GetText() == "Remind me later" and not win.apply:IsEnabled() and writes == 0)
local marker = assert(view("ellesmereMarker")); click(marker.buttons[1]); assert(win.apply:IsEnabled() and writes == 0)
local previousRows = win.rows
review.Invalidate("ellesmereMarker"); f.Flush()
assert(win.rows == previousRows and marker.row.choice == "native", "Unchanged review redrew or lost staged choices")
local beforeAddonChange = reads
enabledAddons.ZygorWaypoint = nil; review.Invalidate("zygorWaypoint"); f.Flush()
assert(not view("zygorWaypoint") and view("ellesmereMarker").row.choice == "native",
    "Changed availability discarded a different choice")
enabledAddons.ZygorWaypoint = true; review.AddonLoaded("ZygorWaypoint"); f.Flush()
assert(view("zygorWaypoint") and view("ellesmereMarker") == marker and marker.row.choice == "native")
assert(reads == beforeAddonChange, "Updating a visible addon row reread the marker")
f.controller = true; assert(f.Pad.Enter(win, view("ellesmereMarker").buttons[1]))
assert(f.selected == view("ellesmereMarker").buttons[1] and f.Pad.Back(win))
f.controller = false; f.Flush(); assert(enabled and not win:IsShown())
local baseline = reads
for _ = 1, 1000 do listener(qr) end
assert(#f.pending == 0 and reads == baseline, "Unchanged snapshots scheduled overlap work")
qr.state, qr.id = "ready", "guide"; listener(qr); f.Flush()
assert(reads == baseline and not win:IsShown(), "Guide readiness scanned unrelated settings")
legacy = true; review.Open()
assert(win.close.label:GetText() == "Close" and not win.groups[2].expanded); click(win.groups[2])
marker = assert(view("ellesmereMarker")); assert(marker.row.reviewed and not marker.row.choice)
click(marker.buttons[1]); ignored = true
local tracker = view("ellesmereTracker"); click(tracker.buttons[1])
click(win.apply); assert(enabled and writes == 1 and not wanted and #reloads == 1 and #messages > 0 and not win:IsShown())
ignored = false; review.Open()
local arrow = view("ellesmereArrow")
click(arrow.buttons[1]); profile = { addons = { EllesmereUIQoL = {} } }; name = "Other"; click(win.apply)
assert(ownConfig == nil and win:IsShown() and not win.apply:IsEnabled(), "A stale decision wrote into the new profile")
arrow = view("ellesmereArrow"); click(arrow.buttons[1]); click(win.apply)
local saved = assert(EllesmereUI.QoLExtrasGet("waypointArrow"))
assert(account.enabled and saved.enabled == false and saved.size == 52 and account ~= saved)
review.Open(); click(view("ellesmereMarker").buttons[2]); click(view("waypointUI").buttons[2]); click(win.apply)
assert(not overlay and overlayWrites == 1 and enabled and enabledAddons.WaypointUI)
overlay = true; review.Open()
click(view("ellesmereMarker").buttons[1]); click(view("zygorWaypoint").buttons[1]); click(view("waypointUI").buttons[1])
f.combat = true; click(win.apply); assert(enabled and writes == 1 and enabledAddons.WaypointUI)
f.combat = false; click(win.apply)
assert(not enabled and not enabledAddons.WaypointUI and not enabledAddons.ZygorWaypoint and #reloads == 2)
enabled = true; legacy = false; review.Open(); click(view("ellesmereMarker").buttons[3]); click(win.apply)
assert(enabled and byID(review.Rows(), "ellesmereMarker").reviewed)
custom = false
local function selectOption(id, key)
    local current = assert(view(id))
    local button = assert(current.options[key])
    assert(button:IsVisible(), "hidden option: " .. id .. " " .. key)
    click(button)
end
review.Open("settings")
local trackerRow = assert(byID(win.rows, "ellesmereTracker"))
assert(not trackerRow.enabled and not trackerRow.active and trackerRow.running == false)
assert(not view("ellesmereTracker"):IsVisible() and not win.groups[3].expanded)
click(win.groups[3]); selectOption("ellesmereTracker", "native"); click(win.apply)
assert(wanted and not custom and #reloads == 3, "Detached tracker did not offer a reversible setting")
custom = true; assert(byID(review.Rows(), "ellesmereTracker").reviewed,
    "Restoring the tracker prompted to disable it after reload")
custom = false
loadedAddons.WaypointUI = nil; review.Open()
assert(view("waypointUI") and view("waypointUI").row.enabled == false, "Disabled WaypointUI vanished after reload")
click(win.groups[3]); selectOption("waypointUI", "switch")
click(win.groups[2]); selectOption("ellesmereMarker", "keep")
local before = overlayWrites; click(win.apply)
assert(win:IsShown() and not enabledAddons.WaypointUI and overlay and overlayWrites == before
    and win.info:GetText():find("different AWP overlay settings", 1, true), "Conflicting overlay choices wrote settings")
selectOption("ellesmereMarker", "keep"); click(win.apply)
assert(enabledAddons.WaypointUI and not overlay and overlayWrites == before + 1 and #reloads == 4)
-- Restore the shared display once, explicitly keeping both enabled.
review.Open(); click(win.groups[3]); selectOption("waypointUI", "overlay"); click(win.apply)
assert(overlay and byID(review.Rows(), "waypointUI").reviewed)
-- Restoring a marker while keeping AWP's display acknowledges that choice.
enabled = false; review.Open(); click(win.groups[3]); selectOption("ellesmereMarker", "native"); click(win.apply)
assert(enabled and overlay and byID(review.Rows(), "ellesmereMarker").reviewed)
-- Stale choices veto the whole batch before the first setter.
review.Open(); click(win.groups[2]); selectOption("ellesmereMarker", "native")
click(win.groups[3]); selectOption("ellesmereArrow", "native"); profile = { addons = { EllesmereUIQoL = {} } }; name =
"Third"
local beforeWrites = writes; click(win.apply); assert(win:IsShown() and enabled and writes == beforeWrites)
click(win.close)
custom = true; assert(not byID(review.Rows(), "ellesmereTracker").reviewed,
    "A new profile inherited another profile's decision")
f.forever = false; assert(not byID(review.Rows(), "ellesmereMarker") and byID(review.Rows(), "ellesmereArrow"))
guidesKeepTrackerVisible = true
local retailTracker = assert(byID(review.Rows(), "ellesmereTracker"))
assert(retailTracker.running and not retailTracker.active,
    "Working guide-only docking prompts Retail users to turn it off")
assert(retailTracker.choices[1].native == false, "Retail lost the manual tracker choice")
assert(f.Pad.windows[win], "The review was not registered for Forever controller navigation")
-- Unavailable guide settings still identify the native switch. An install
-- with both Zygor package names must report the one that is enabled/loaded.
enabledAddons.ZygorGuidesViewer, enabledAddons.ZygorGuidesViewerForever, enabledAddons.DugisGuideViewerZ = false, true,
    false
review.Open("settings")
click(win.groups[4])
local zygor, dugi = assert(view("zygor")), assert(view("dugi"))
assert(zygor.title:GetText() == "Zygor Guides Viewer arrow" and
    zygor.detail:GetText():find("Waypoint Arrow > Enable Waypoint Arrow", 1, true))
assert(dugi.title:GetText() == "Dugi Guides arrow" and
dugi.detail:GetText():find("Dugi Arrow > Show Dugi Arrow", 1, true))
assert(zygor.status:GetText() == "Addon enabled but not loaded" and
    dugi.status:GetText() == "Addon disabled for this character")
assert(view("zygorWaypoint").title:GetText():find("older version of AWP", 1, true))
loadedAddons.ZygorGuidesViewerForever = true
review.AddonLoaded("ZygorGuidesViewerForever"); f.Flush()
assert(zygor.status:GetText() == "Setting unavailable" and #zygor.buttons == 0 and
    zygor.detail:GetText():find("addon is loaded", 1, true))
loadedAddons.ZygorGuidesViewerForever, enabledAddons.ZygorGuidesViewerForever = nil, false
review.Open()
assert(zygor.status:GetText() == "Addon disabled for this character" and #zygor.buttons == 0)
assert(apiWrites == 3, "Only the selected addon choices should change enable state")
playerGUID = nil
assert(not NS.SetAddonEnabledForCurrentCharacter("ZygorWaypoint", true) and apiWrites == 3,
    "A per-character choice cannot write without the player's GUID")
print("Overlap window, controller registration, lazy offers, native ownership, stale choices and batched reloads passed")
