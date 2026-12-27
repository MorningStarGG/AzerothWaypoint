-- Exercise the installed minimap's visibility hooks, discovery, late pass and
-- profile refresh with AWP's own shortcut. Only frame layout is simulated.
local path = dofile("tests/native_path.lua")
local client = arg[1] or "forever"
local root = path(client, "EllesmereUIMinimap/")
local function source(file)
    local input = assert(io.open(root .. file .. ".lua", "r"))
    local content = input:read("*a")
    input:close()
    return content
end
local buttons, apply, flyout = source("EUI_Minimap_Buttons"), source("EUI_Minimap_Apply"), source("EUI_Minimap_Flyout")
local fixture = dofile("tests/daylight_fixture.lua")
local ns, frame = AzerothWaypointNS, getmetatable(UIParent)
ns.State = {}
local settings = { enabled = true, position = { point = "CENTER", relPoint = "CENTER", x = 8, y = 9 } }
ns.GetMinimapButtonSettings = function() return settings end
local saves = 0
ns.SetMinimapButtonSetting = function(_, value)
    saves = saves + 1; settings.position = value
end
local noop = function() end
for _, key in ipairs({ "SetFrameStrata", "SetClampedToScreen", "RegisterForClicks", "SetNormalTexture",
    "SetPushedTexture", "SetBlendMode" }) do frame[key] = noop end
function frame:SetMovable(value) self.movable = value end

function frame:RegisterForDrag(...) self.drag = { ... } end

function frame:StartMoving() self.moving = true end

function frame:StopMovingOrSizing() self.moving = false end

function frame:GetCenter() return 100, 100 end

function frame:UnregisterEvent(event) self.events[event] = nil end

function frame:IsObjectType(kind) return kind == self.objectType end

function frame:GetName() return self.name end

function frame:GetChildren()
    local children = {}
    for _, child in ipairs(fixture.frames) do
        if child:GetParent() == self then children[#children + 1] = child end
    end
    return unpack(children)
end

local create = CreateFrame
CreateFrame = function(kind, name, parent)
    local f = create(kind, name, parent)
    f.objectType, f.name = kind, name
    return f
end
Minimap = CreateFrame("Frame", "Minimap", UIParent)
local panel = CreateFrame("Frame", nil, UIParent)
panel:Hide()
local other = CreateFrame("Button", "AnotherAddonButton", Minimap)
other:SetSize(32, 32)
local cache, visible, row = {}, {}, {}
local mp = { enabled = true, ungroupedButtons = {} }
local toggle = CreateFrame("Button", nil, Minimap)
local EBS = { db = { profile = { minimap = mp } }, _HookAddonBtnTT = noop, _MapShape = function() return "circle" end }
local invalidations, layouts, builds = 0, 0, 0
local wipe = rawget(_G, "wipe")
local env = setmetatable({
    EBS = EBS,
    _G = _G,
    _addonVisible = visible,
    cachedAddonButtons = cache,
    flyoutOwnedFrames = {},
    flyoutBlacklist = {},
    flyoutPanel = panel,
    flyoutToggle = toggle,
    TEMP_DISABLED = {},
    addonButtonHooks = {},
    IsPinFrame = function() return false end,
    InvalidateFlyout = function() invalidations = invalidations + 1 end,
    QueueApplyAll = function() error("Unexpected full minimap rebuild") end,
    ns = { CombatQueue = {} },
    ADDON_NAME = "EllesmereUIMinimap",
}, { __index = _G })
local deferred
env.ns.CombatQueue.Defer = function(key, callback)
    assert(key == "LateButtons"); deferred = callback
end
env.IsUngrouped = function(btn) return btn == EBS._soloAddonButton or mp.ungroupedButtons[btn:GetName()] end
env.GetMinimapButtonLabel = function(btn) return btn:GetName() end
local function Load(code)
    return setfenv(assert(loadstring(code)), env)()
end
local function Extract(text, name)
    return assert(text:match("(local function " .. name .. "%(.-\nend)"), name)
end
-- Newer builds watch parent changes and release buttons outside the two scan roots.
-- Keep the native hooks in one chunk so they share their private tracking tables.
local releaseHooks = buttons:match("(local function ReleaseTakenButton.-)\nlocal function HideMinimapChild")
if releaseHooks then
    frame.SetScale = noop
    env.GetFFD = function() return {} end
    env.ClearFlyoutName, env.RestoreButtonDecorations, EBS._MODrop = noop, noop, noop
    env.flyoutSavedParents = {}
    env.gridButtons = {}
    env.InOpenGrid = Load(Extract(flyout, "InOpenGrid") .. "\nreturn InOpenGrid")
    env.WatchButtonParent, env.TrackAddonButton, env.addonButtonHooks = Load(
        releaseHooks .. "\nreturn WatchButtonParent, TrackAddonButton, addonButtonHooks")
end
for _, name in ipairs({ "HideMinimapChild", "GatherMinimapButtons", "HideAllMinimapButtons" }) do
    env[name] = Load(Extract(buttons, name) .. "\nreturn " .. name)
end
env.CollectFlyoutButtons = Load(Extract(flyout, "CollectFlyoutButtons") .. "\nreturn CollectFlyoutButtons")
Load(assert(apply:match("(function EBS%._SyncGroupToggle%(%)%s*.-\nend)")))
env.LayoutIndicatorFrames = function()
    layouts = layouts + 1
    wipe(row)
    for _, btn in ipairs(cache) do
        if visible[btn] and env.IsUngrouped(btn) then
            row[btn] = true
            btn:SetParent(Minimap)
            btn:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 1, 2)
            btn:SetMovable(false)
            btn:RegisterForDrag()
            btn:SetScript("OnDragStart", nil)
            btn:SetScript("OnDragStop", nil)
            EBS._suppressVisTrack = true
            btn:Show(); btn:SetAlpha(1)
            EBS._suppressVisTrack = false
        end
    end
end
env.BuildFlyoutContents = function()
    builds = builds + 1
    env.gridButtons = {}
    for _, btn in ipairs(env.CollectFlyoutButtons()) do
        env.gridButtons[btn] = true
        btn:SetParent(panel)
        btn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
        btn:RegisterForDrag()
        EBS._suppressVisTrack = true
        btn:Show(); btn:SetAlpha(1)
        EBS._suppressVisTrack = false
    end
end
_EBS_AddonVisible = visible
EllesmereUI = {
    _ModuleNS = {
        EllesmereUIMinimap = {
            MinimapRowButtons = function() return nil, nil, toggle, panel end
        }
    }
}
local late = assert(apply:match("(local cachedAddonButtons = I%.cachedAddonButtons.-)\n%-%- Set while Blizzard"))
env.I = { cachedAddonButtons = cache }
Load(late)
Load(assert(flyout:match("(_G%._EMIN_RefreshFlyout = function%(%)%s*.-\nend)")))
EBS._WatchLateButtons()
local manages = assert(rawget(_G, "_EBS_ManagesAddonButton"))
local relayout = assert(rawget(_G, "_EBS_RelayoutAddonButtons"))
local refreshFlyout = assert(rawget(_G, "_EMIN_RefreshFlyout"))
env.HideAllMinimapButtons() -- EUI initialized before AWP creates its button.
assert(loadfile("interface/minimap_button.lua"))()
mp.ungroupedButtons.AzerothWaypointMinimapButton = true
ns.RefreshMinimapButton()
local button = ns.State.minimapButton.button
fixture.Flush()
assert(manages(button) and visible[button] and row[button], "Late creation was missed")
assert((env.addonButtonHooks[button] == true) == (releaseHooks ~= nil), "Unexpected row visibility hook ownership")
settings.enabled = false
ns.RefreshMinimapButton(); fixture.Flush()
assert(not button:IsVisible() and not visible[button] and not row[button], "Ungrouped button kept its cached visibility")
settings.enabled = true
ns.RefreshMinimapButton(); fixture.Flush()
assert(row[button] and button:IsVisible())
mp.ungroupedButtons.AzerothWaypointMinimapButton = nil
relayout(); fixture.Flush()
assert(toggle:IsShown() and visible[button], "Grouping the button lost its enabled state")
panel:Show(); env.BuildFlyoutContents()
local before = layouts
ns.RefreshMinimapButton()
assert(button:GetParent() == panel and button.point[2] == panel and #fixture.pending == 0 and layouts == before,
    "Refreshing a managed button moved it or requested redundant layout")
fixture.Fire("PLAYER_ENTERING_WORLD"); fixture.Flush()
assert(button.point[2] == panel and layouts == before, "World entry rebuilt an unchanged open flyout")
settings.position = nil
ns.RefreshMinimapButton()
assert(button.point[2] == panel, "Reset moved the flyout button")
settings.enabled = false
ns.RefreshMinimapButton()
assert(not button:IsVisible() and not visible[button], "The open flyout overrode Hide")
if releaseHooks then assert(visible[button] == nil and not manages(button)) end
panel:Show()
refreshFlyout()
fixture.Flush()
assert(not button:IsVisible() and #env.CollectFlyoutButtons() == 0, "Profile refresh revealed a disabled button")
assert(row[other] and not toggle:IsShown(), "Removing AWP left the remaining button in a group")
settings.enabled = true
ns.RefreshMinimapButton()
fixture.Flush()
panel:Show(); env.BuildFlyoutContents()
assert(button:IsVisible() and visible[button] and button.point[2] == panel, "Re-enable failed")
mp.ungroupedButtons[button:GetName()] = true
relayout()
fixture.Flush()
assert(row[button] and button:GetParent() == Minimap and not button:GetScript("OnDragStart"))
local rowPoint = button.point
ns.RefreshMinimapButton()
assert(button.point == rowPoint, "Refresh moved the ungrouped row")
fixture.combat = true
settings.enabled = false
ns.RefreshMinimapButton()
assert(button:GetParent() == Minimap and visible[button], "Moved the managed button during combat")
assert(ns.GetMinimapButtonStatus():find("waiting for combat to end", 1, true))
relayout()
fixture.Flush()
assert(deferred, "Native late layout did not wait for combat")
fixture.combat = false
fixture.Fire("PLAYER_REGEN_ENABLED"); fixture.Flush()
deferred(); fixture.Flush()
assert(not button:IsVisible() and not visible[button] and not row[button])
assert(not ns.GetMinimapButtonStatus():find("waiting", 1, true))
settings.enabled = true
ns.RefreshMinimapButton(); fixture.Flush()
assert(row[button] and button:IsVisible())
-- The native late scan can reclaim the button without an AWP refresh.
if releaseHooks then assert(not ns.State.minimapButton.ellesmereOwned and not button:GetScript("OnDragStart")) end
mp.enabled = false
settings.position = { point = "CENTER", relPoint = "CENTER", x = 18, y = 19 }
ns.RefreshMinimapButton(); fixture.Flush()
assert(button:GetParent() == Minimap and button.point[2] == UIParent and button.point[4] == 18
    and button.movable and button.drag[1] == "LeftButton" and button:GetScript("OnDragStart"),
    "Standalone ownership did not restore position and dragging")
local clicks = 0
local function shortcut() clicks = clicks + 1 end
ns.OpenOptionsPanel, ns.ShowMinimapButtonMenu = shortcut, shortcut
button:GetScript("OnDragStart")(button)
button:GetScript("OnDragStop")(button)
button:GetScript("OnClick")(button, "LeftButton")
button:GetScript("OnClick")(button, "RightButton")
assert(clicks == 0 and button._awpSuppressClick, "The drag release opened a shortcut")
fixture.Flush()
assert(saves == 1 and not button.moving)
local dragStart = button:GetScript("OnDragStart")
ns.RefreshMinimapButton(); fixture.Flush()
assert(button:GetScript("OnDragStart") == dragStart and not button._awpSuppressClick)
button:GetScript("OnClick")(button, "LeftButton")
button:GetScript("OnClick")(button, "RightButton")
assert(clicks == 2)
assert(ns.GetMinimapButtonStatus() == "shown")
-- Simulate a later module activation with a genuinely new button discovery
-- and verify that AWP's addon-loaded callback requests the native late pass.
mp.enabled = true
visible[button] = nil
mp.ungroupedButtons[button:GetName()] = nil
fixture.Fire("ADDON_LOADED", "EllesmereUIMinimap")
fixture.Flush()
panel:Show(); env.BuildFlyoutContents()
assert(manages(button) and button.point[2] == panel)
print("Ellesmere " .. client .. " minimap ownership, native visibility hooks, late discovery, profiles and combat passed")
