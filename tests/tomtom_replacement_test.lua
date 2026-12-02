-- Exercise the installed TomTom arrow and the AWP secure travel button together.
local NativePath = dofile("tests/native_path.lua")
local root = NativePath("forever", "TomTom/modules/crazy_arrow/")
local fixture = dofile("tests/daylight_fixture.lua")
local NS = AzerothWaypointNS
assert(loadfile("core/core.lua"))()
assert(loadfile("core/util.lua"))()

local function noop() end
local frame = assert(getmetatable(UIParent))
for _, method in ipairs({ "SetMovable", "SetClampedToScreen", "RegisterForDrag", "RegisterForClicks",
    "SetFrameStrata", "SetScale", "SetBlendMode" }) do frame[method] = noop end
frame.RegisterUnitEvent = frame.RegisterEvent
frame.GetEffectiveScale = function() return 1 end
frame.GetCenter = function() return 100, 100 end
frame.GetBottom = function() return 80 end
frame.GetRight = function() return 120 end
frame.SetAttribute = function(self, key, value)
    assert(not fixture.combat, "secure payload changed during combat")
    self.attributes = self.attributes or {}
    self.attributes[key] = value
end

local profile = {
    enable = true,
    theme = "modern-purple",
    scale = 1,
    title_scale = 1,
    alpha = .65,
    hideDuringPetBattles = true
}
local tomtom = { profile = { arrow = profile }, L = setmetatable({}, { __index = function(_, key) return key end }) }
TomTom = tomtom
tomtom.db = { profile = tomtom.profile }
---@type table<string, function>?
local module
local messages, callbacks = {}, {}
tomtom.private = { AddModule = function(value) module = value end, AddSettingsSection = noop }
function tomtom:RegisterMessage(event, callback) messages[event] = callback end

function tomtom.RegisterCallback(_, event, callback)
    callbacks[event] = callbacks[event] or {}
    callbacks[event][#callbacks[event] + 1] = callback
end

local publicEvents = {
    TOMTOM_ARROW_SETTINGS_APPLIED = "ArrowSettingsApplied",
    TOMTOM_ARROW_THEME_CHANGED = "ArrowThemeChanged",
    TOMTOM_ARROW_TARGET_CHANGED = "ArrowTargetChanged"
}
function tomtom:FireMessage(event, ...)
    if messages[event] then messages[event](event, ...) end
    local public = publicEvents[event]
    for _, callback in ipairs(callbacks[public] or {}) do callback(public, ...) end
end

local function resolver() return function() return 0, 1, 0, 1, 0 end end
tomtom.GetSpriteRotateTexCoordsResolver, tomtom.GetSpriteAnimationTexCoordsResolver = resolver, resolver
function tomtom:ColorGradient() return 1, 0, 0 end

local petBattle, overlayOption, skin = false, false, "default"
C_PetBattles = { IsInBattle = function() return petBattle end }
UnitAffectingCombat = function() return fixture.combat end
NS.GetSkinChoice = function() return skin end
NS.ShouldHideWorldOverlayInCombat = function() return overlayOption end
local overlayHidden, overlayRefreshes, visibilityRule
overlayRefreshes = 0
NS.RefreshWorldOverlay = function()
    overlayHidden = NS.IsWorldOverlayCombatHidden()
    overlayRefreshes = overlayRefreshes + 1
end
RegisterStateDriver = function(_, kind, rule)
    assert(not fixture.combat and kind == "visibility" and rule == "[combat] hide; show")
    visibilityRule = rule
end
UnregisterStateDriver = function()
    assert(not fixture.combat); visibilityRule = nil
end

for _, name in ipairs({ "themes", "theme_modern_tinted", "crazy_arrow" }) do
    assert(loadfile(root .. name .. ".lua"))("TomTom", tomtom)
end
assert(loadfile("core/arrowskins.lua"))()
assert(loadfile("core/combat_visibility.lua"))()
assert(loadfile("bridge/routing/special_actions.lua"))()
NS.HookTomTomThemeBridge()
local arrowModule = assert(module)
arrowModule:OnEnable()
local arrow = assert(rawget(_G, "TomTomCrazyArrow"))
local button = NS.GetSpecialActionButton()
local first = { name = "First travel action", secureType = "item", securePayload = "item:6948" }
local nextAction = { name = "Current travel action", secureType = "item", securePayload = "item:110560" }
local function selectAction(action)
    NS.State.routing.specialActionState = action
    NS.ApplySpecialAction(action)
end
local function replaced()
    assert(arrow:GetAlpha() == 0 and not arrow:IsMouseEnabled() and button:IsShown(), "Replacement exposed the arrow")
end
tomtom:SetCrazyArrow({ 1, .1, .1 }, 15, "First waypoint")
assert(tomtom.CrazyArrowThemeHandler:GetActiveTheme() == "modern-purple" and arrow:IsShown())
selectAction(first)
replaced()

profile.alpha, profile.noclick = .35, true
arrowModule:OnSettingChanged()
replaced() -- The callback must restore the mask before the queued skin refresh.
tomtom:SetCrazyArrow({ 1, .2, .2 }, 15, "Second waypoint")
fixture.Fire("ZONE_CHANGED_NEW_AREA")
replaced()
skin = "awp_stock"
NS.ApplyTomTomArrowSkin()
replaced()
skin = "default"
NS.ApplyTomTomArrowSkin()
fixture.Flush()
replaced()
assert(tomtom.CrazyArrowThemeHandler:GetActiveTheme() == "modern-purple")

fixture.db.specialTravelDisplayMode = "companion_icon"
NS.RefreshSpecialActionButtonPresentation()
assert(button:IsShown() and arrow:IsShown() and arrow:GetAlpha() == .35 and not arrow:IsMouseEnabled())
fixture.db.specialTravelDisplayMode = "replace_arrow"
NS.RefreshSpecialActionButtonPresentation()
petBattle = true
tomtom:ShowHideCrazyArrow()
NS.DisarmSpecialActionButton()
assert(not arrow:IsShown() and arrow:GetAlpha() == .35 and not arrow:IsMouseEnabled())
petBattle = false
profile.noclick = false
tomtom:ShowHideCrazyArrow()
assert(arrow:IsShown() and arrow:IsMouseEnabled())

for _, hideArrow in ipairs({ false, true }) do
    for _, hideOverlay in ipairs({ false, true }) do
        profile.hideInCombat, overlayOption = hideArrow, hideOverlay
        selectAction(first)
        replaced()
        assert(visibilityRule, "A prepared button had no secure combat visibility rule")
        overlayRefreshes = 0
        NS.SetWorldOverlayCombatActive(true)
        assert(NS.IsWorldOverlayCombatHidden() == hideOverlay, "Combat entry used the wrong overlay preference")
        fixture.combat = true
        button:Hide() -- Simulate the secure driver's [combat] result.
        fixture.Fire("PLAYER_REGEN_DISABLED")
        assert(arrow:IsShown() == not hideArrow and arrow:GetAlpha() == .35 and arrow:IsMouseEnabled())
        selectAction(nextAction)
        assert(not button:IsShown() and button.attributes.item == first.securePayload)
        fixture.combat = false
        NS.SetWorldOverlayCombatActive(false)
        fixture.Fire("PLAYER_REGEN_ENABLED")
        fixture.Flush()
        replaced()
        assert(button.attributes.item == nextAction.securePayload, "Combat exit restored a stale action")
        assert(overlayRefreshes == (hideOverlay and 2 or 0))
        if hideOverlay then assert(overlayHidden == false) end
        NS.DisarmSpecialActionButton()
        assert(arrow:IsShown() and arrow:GetAlpha() == .35 and arrow:IsMouseEnabled())
    end
end
print(
"TomTom replacement survives refreshes, themes and retargeting, with independent combat controls and native restoration")
