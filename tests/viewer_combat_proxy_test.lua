local f = assert(loadfile("tests/daylight_fixture.lua"))()
local common = AzerothWaypointNS.Internal.GuideTrackerViewer
ObjectiveTrackerFrame = f.Frame()
common.Host = {
    IsKTLoaded = function() return false end,
    GetTrackerFrame = function() return ObjectiveTrackerFrame end,
}

local headers = {}
for i = 1, 10 do headers[i] = { HeaderButton = f.Frame() } end
for _, block in ipairs(headers) do
    block.HeaderButton.GetFrameStrata = function(self) return self.strata or "MEDIUM" end
end
QuestObjectiveTracker = {
    EnumerateActiveBlocks = function(_, visit)
        for _, block in ipairs(headers) do visit(block) end
    end,
}
CampaignQuestObjectiveTracker = QuestObjectiveTracker
local writes = {}
local create = CreateFrame
CreateFrame = function(kind, ...)
    local frame = create(kind, ...)
    frame.UnregisterAllEvents = function(self) self.events = {} end
    if kind == "Button" then
        frame.RegisterForClicks = function() end
        frame.SetFrameStrata = function(self, strata) self.strata = strata end
        for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetFrameLevel", "SetFrameStrata", "Show", "Hide" }) do
            local original = frame[method]
            frame[method] = function(self, ...)
                writes[method] = (writes[method] or 0) + 1
                return original(self, ...)
            end
        end
    end
    return frame
end
assert(loadfile("integrations/guides/viewer_combat_proxy.lua"))()
local proxy = common.CombatProxy
proxy.Install("questierouter")
proxy.Install("zygor")
f.combat = true
f.Fire("PLAYER_REGEN_DISABLED")
assert(writes.SetPoint == 20 and writes.Show == 10)
writes = {}
for i = 1, 50 do proxy.Refresh() end
assert(next(writes) == nil, "Idle combat refresh wrote to an overlay")
headers[2].HeaderButton:SetFrameLevel(11)
proxy.Refresh()
assert(writes.SetFrameLevel == 1 and not writes.SetPoint)
headers[2].HeaderButton.strata = "HIGH"
proxy.Refresh()
assert(writes.SetFrameStrata == 1 and writes.SetFrameLevel == 2)
headers[1].HeaderButton = f.Frame()
headers[10].HeaderButton:Hide()
proxy.Refresh()
assert(writes.SetPoint == 2 and writes.Hide == 1, "Reused and hidden native quest headers did not update")
writes = {}
proxy.Uninstall("questierouter")
proxy.Refresh()
assert(proxy.IsInstalled() and next(writes) == nil)
f.combat = false
f.Fire("PLAYER_REGEN_ENABLED")
assert(writes.Hide == 9)
proxy.Uninstall("zygor")
assert(not proxy.IsInstalled() and writes.Hide == 9)
print("Native combat overlays reuse stable headers and follow header pool changes")
