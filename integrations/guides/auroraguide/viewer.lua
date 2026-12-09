-- ============================================================
-- AuroraGuide Tracker Viewer and secure actions
-- ============================================================
--
-- The native compass and its optional companion are display surfaces. Item
-- and target bindings come from the recommendation, including while hidden.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end
local Common = NS.Internal.GuideTrackerViewer
local API = NS.Internal.AuroraGuideProvider
local A, KEY = Common.GuideActions, "auroraguide"

local function Identity()
    local s = API.GetSnapshot()
    if API.HasActions(s) then return s.id, s.current end
end

local function ActionFrames()
    local r, frames = API.GetRuntime(), {}
    local qi = r and r.QuestItem
    if qi and qi.Panel then frames[#frames + 1] = qi.Panel() end
    if qi and qi.TargetPanel then frames[#frames + 1] = qi.TargetPanel() end
    frames[#frames + 1] = rawget(_G, "AuroraGuideTargetButton")
    return frames
end

A.Register(KEY, {
    identity = Identity,
    frames = ActionFrames,
    describe = function()
        local s = API.GetSnapshot()
        local step = s.displayCurrent and math.min(s.displayCurrent + 1, s.total)
        return s.title, step
    end,
    subscribe = function(refresh)
        local previous
        API.Subscribe(function(s)
            if s.controlsSig ~= previous then
                previous = s.controlsSig; refresh()
            end
        end)
    end,
    collect = function()
        local id, index = Identity()
        local s = API.GetSnapshot()
        local builder = A.CreateBuilder(KEY, id, index)
        if id then
            for _, a in ipairs(s.actions) do
                builder:Emit(a.kind, a.category, a.payload,
                    a.kind == "item" and "Use quest item" or "Target " .. a.payload,
                    nil, a.owner, nil, nil, nil, nil, nil, nil, s.controlsSig)
            end
        end
        return builder:Finish()
    end,
    isActionCurrent = function(a)
        local s = API.GetSnapshot()
        -- Shared actions already verified the current guide and step via Identity.
        return a.boundGoal == s.controlsSig
    end,
})

local viewer = Common.SourceViewer.Register({
    key = KEY,
    addon = "AuroraGuide",
    api = API,
    isLoaded = API.IsLoaded,
    dynamicTasks = true,
    headerActions = {
        left = {
            atlas = "common-search-magnifyingglass",
            tooltip = "Choose Quest",
            command = "tasks",
            menu = function(root, snapshot)
                root:CreateTitle("Choose Quest")
                API.AddQuestChoices(root, snapshot)
            end,
            enabled = function(snapshot) return snapshot and snapshot.state == "ready" and not InCombatLockdown() end,
        },
        right = {
            atlas = "common-icon-rotateleft",
            tooltip = API.AutomaticLabel,
            action = "automatic",
            enabled = function(snapshot)
                return snapshot and snapshot.state == "ready" and snapshot.pinned and not InCombatLockdown()
            end,
        },
    },
    chooserLabel = API.ChooserLabel,
    taskLabel = "Guide to This Quest",
    nativeTaskControls = true,
    cloakFloatingControls = true,
    frames = function()
        local r, frames = API.GetRuntime(), {}
        if r and r.UI then
            frames[#frames + 1] = r.UI.frame
            frames[#frames + 1] = r.UI.arrowFrame
        end
        frames[#frames + 1] = rawget(_G, "AuroraGuideCompanion")
        return frames
    end,
})
NS.GetAuroraGuideTrackerViewerStatus = viewer.GetStatus
