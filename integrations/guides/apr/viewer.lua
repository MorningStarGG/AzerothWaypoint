-- ============================================================
-- APR Viewer
-- ============================================================
--
-- Connects APR guide hooks and viewer settings to the shared source viewer.

local NS = _G.AzerothWaypointNS
local viewer = NS.Internal.GuideTrackerViewer.SourceViewer.Register({
    key = "apr",
    addon = "APR",
    api = NS.Internal.APRProvider,
    isLoaded = NS.IsAPRLoaded,
    skipHeader = true,
    frames = function()
        local frames = {}
        for _, name in ipairs({ "CurrentStepScreenPanel", "FillersScreenPanel" }) do
            local frame = rawget(_G, name)
            if frame then frames[#frames + 1] = frame end
        end
        return frames
    end,
})
NS.GetAPRTrackerViewerStatus = viewer.GetStatus
