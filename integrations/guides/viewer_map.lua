-- ============================================================
-- Tracker Viewer map previews
-- ============================================================
--
-- One temporary map icon belongs to the open map. Browsing a guide location
-- leaves the player's waypoint, supertracking and active route intact.

local NS = _G.AzerothWaypointNS
local preview = {}
NS.Internal.GuideMapPreview = preview
local icon, pins, placed

local function Clear()
    if placed then
        placed = false
        pins:RemoveWorldMapIcon(preview, icon)
        icon:Hide()
    end
end

function preview.Show(mapID, x, y)
    if type(mapID) ~= "number" or mapID <= 0 or InCombatLockdown() then return false end
    local rule = Enum.GameRule and Enum.GameRule.WorldMapDisabled
    if rule and C_GameRules and C_GameRules.IsGameRuleActive(rule) then return false end
    if not C_Map or not C_Map.OpenWorldMap then return false end
    local zoneOnly = x == nil and y == nil
    if not zoneOnly and (type(x) ~= "number" or type(y) ~= "number"
            or not (x >= 0 and x <= 1 and y >= 0 and y <= 1)) then
        return false
    end
    Clear()
    C_Map.OpenWorldMap(mapID)
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return false end
    if zoneOnly then return true end
    if not icon then
        pins = LibStub("HereBeDragons-Pins-2.0", true)
        if not pins then return false end
        icon = CreateFrame("Frame", nil, UIParent)
        icon:SetSize(24, 24)
        icon:EnableMouse(false)
        local art = icon:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetAtlas("Waypoint-MapPin-Tracked")
        WorldMapFrame:HookScript("OnHide", Clear)
    end
    placed = pins:AddWorldMapIconMap(preview, icon, mapID, x, y)
    return placed
end
