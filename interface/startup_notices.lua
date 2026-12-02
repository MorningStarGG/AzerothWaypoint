-- ============================================================
-- Startup notices
-- ============================================================
--
-- Coordinates the addon overlap review with startup help and other notices.

local NS = _G.AzerothWaypointNS
local Notices = {}
NS.Internal.StartupNotices = Notices

local popupNames = {
    "AWP_APPEARANCE_CHOICE",
    "AWP_NATIVE_TRACKER_WARNING",
}
local retries, afterReview = {}, {}

function Notices.PreferredIndex() return _G["STATICPOPUP_NUMDIALOGS"] or 4 end

function Notices.ShouldDefer(name)
    local review = NS.Internal.OverlapReview
    if review and review.IsOpen and review.IsOpen() then return true end
    local help = _G["AWPHelpFrame"]
    if help and help:IsShown() then return true, help end
    for _, other in ipairs(popupNames) do
        local frame = other ~= name and NS.Internal.Dialogs.Visible(other)
        if frame then return true, frame end
    end
    return false
end

function Notices.Retry(fn, attempt)
    attempt = tonumber(attempt) or 1
    if type(fn) ~= "function" then return false end
    local review = NS.Internal.OverlapReview
    if review and review.IsOpen and review.IsOpen() then
        afterReview[fn] = true
        return true
    end
    if attempt >= 8 then return false end
    local retry = retries[fn]
    if not retry then
        retry = {}
        retry.queue = NS.Internal.Scheduling.CreateCoalescer(function() fn(retry.attempt) end, 2)
        retries[fn] = retry
    end
    if not retry.queue.pending then retry.attempt = attempt + 1 end
    retry.queue:Request()
    return true
end

function Notices.ReviewClosed()
    for fn in pairs(afterReview) do
        afterReview[fn] = nil
        C_Timer.After(0, fn)
    end
end
