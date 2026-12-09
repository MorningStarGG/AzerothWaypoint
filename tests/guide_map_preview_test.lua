local internal = {}
AzerothWaypointNS = { Internal = internal }
local shown, map, combat, disabled, pinsAdded, removes, hooks = false, nil, false, false, 0, 0, 0
local marker, owner, onHide
InCombatLockdown = function() return combat end
Enum = { GameRule = { WorldMapDisabled = 1 } }
C_GameRules = { IsGameRuleActive = function() return disabled end }
C_Map = { OpenWorldMap = function(id) shown, map = true, id end }
WorldMapFrame = {
    IsShown = function() return shown end,
    HookScript = function(_, event, callback)
        assert(event == "OnHide"); hooks, onHide = hooks + 1, callback
    end,
}
local function noop() end
CreateFrame = function()
    return {
        SetSize = noop,
        EnableMouse = function(_, enabled) assert(not enabled) end,
        Hide = noop,
        CreateTexture = function() return { SetAllPoints = noop, SetAtlas = noop } end,
    }
end
LibStub = function(lib)
    assert(lib == "HereBeDragons-Pins-2.0")
    return {
        AddWorldMapIconMap = function(_, ref, icon, id, x, y)
            assert(id == map and x == 0 and y == 1 and (not marker or icon == marker))
            pinsAdded, owner, marker = pinsAdded + 1, ref, icon
            return true
        end,
        RemoveWorldMapIcon = function(_, ref, icon)
            assert(ref == owner and icon == marker)
            removes = removes + 1
        end,
    }
end
assert(loadfile("integrations/guides/viewer_map.lua"))()
local show = internal.GuideMapPreview.Show
assert(show(1) and pinsAdded == 0)
assert(show(2, 0, 1) and pinsAdded == 1)
combat = true
assert(not show(3) and map == 2 and removes == 0)
combat, disabled = false, true
assert(not show(3) and map == 2 and removes == 0)
disabled = false
assert(not show(3, 0) and map == 2)
assert(show(4) and map == 4 and removes == 1)
assert(show(5, 0, 1) and pinsAdded == 2 and hooks == 1)
onHide()
onHide()
assert(removes == 2)
print("Guide map preview uses one map-only pin and respects client restrictions")
