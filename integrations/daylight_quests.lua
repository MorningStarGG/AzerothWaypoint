-- ============================================================
-- DaylightUI quest menu
-- ============================================================
--
-- Adds the AWP routing action to DaylightUI's quest menu when its quest module
-- is ready.

local NS = _G.AzerothWaypointNS
local QuestRoutes = NS.Internal.BlizzardTakeovers

local function RouteID(quest)
    if not NS.IsRoutingEnabled() or type(quest) ~= "table" or canaccesstable and not canaccesstable(quest) then return end
    local id = quest.questID
    if issecretvalue and issecretvalue(id) or canaccessvalue and not canaccessvalue(id) then return end
    if type(id) == "number" and id > 0 and id < math.huge and id == math.floor(id) then return id end
end

local function RegisterQuestMenu()
    local daylight = rawget(_G, "DaylightUI")
    local api = daylight and daylight.API
    local plugin = api and type(api.For) == "function" and api.For("AzerothWaypoint")
    if not plugin or type(plugin.AddQuestMenu) ~= "function" then return false end

    return plugin.AddQuestMenu("route", {
        label = "Route with AzerothWaypoint",
        show = function(quest) return RouteID(quest) ~= nil end,
        onClick = function(quest)
            local id = RouteID(quest)
            if id then QuestRoutes.RouteQuestExplicitly(id) end
        end,
    })
end

if RegisterQuestMenu() or NS.IsAddonLoaded("DaylightUI") then return end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, addon)
    if addon ~= "DaylightUI" then return end
    self:UnregisterEvent("ADDON_LOADED")
    RegisterQuestMenu()
end)
