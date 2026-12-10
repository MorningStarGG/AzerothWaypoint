-- ============================================================
-- Beeline Viewer and guide actions
-- ============================================================
--
-- Build secure controls from the active step so they also work when the
-- original card is hidden or the player is browsing earlier steps.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end
local Common = NS.Internal.GuideTrackerViewer
local API = NS.Internal.BeelineProvider
local A = Common.GuideActions
local KEY = "beeline"

local function Identity()
    local s = API.GetSnapshot()
    local r, route = API.GetRuntime(), rawget(_G, "BeelineData")
    if s.state ~= "ready" or not r or route ~= s.sourceRoute or route.steps ~= s.sourceList
        or route.steps._gen ~= s.sourceGeneration or not s.active or route.steps[s.active] ~= s.actionStep
        or r.Engine.CardAt() ~= s.active then
        return
    end
    return s.id, s.active
end

local function NativeControls()
    local frames = {}
    local function Add(name)
        local frame = rawget(_G, name)
        if frame then frames[#frames + 1] = frame end
    end
    Add("BeelineItemButton"); Add("BeelineTargetButton")
    local r = API.GetRuntime()
    local extra = r and r.Card and r.Card.EXTRA_TARGETS or 0
    for index = 1, extra do Add("BeelineTargetButton" .. (index + 1)) end
    return frames
end

A.Register(KEY, {
    identity = Identity,
    subscribe = function(refresh)
        local signature
        API.Subscribe(function(s)
            local current = s.controlsSig
            if current == signature then return end
            signature = current
            refresh()
        end)
    end,
    describe = function()
        local s = API.GetSnapshot()
        return s.title, s.active
    end,
    collect = function()
        local guide, index = Identity()
        local s = API.GetSnapshot()
        local builder = A.CreateBuilder(KEY, guide, index)
        if guide then
            for _, action in ipairs(s.actions or {}) do
                if action.kind == "item" then
                    A.Typed(builder, "item", action.category, action.payload, action.owner, nil, "Use quest item", nil,
                        s.controlsSig)
                elseif action.kind == "target" then
                    builder:Emit("target", action.category, action.payload, "Target " .. action.payload,
                        nil, action.owner, nil, nil, nil, nil, nil, nil, s.controlsSig)
                end
            end
        end
        return builder:Finish()
    end,
    isActionCurrent = function(action) return action.boundGoal == API.GetSnapshot().controlsSig end,
    frames = NativeControls,
})

local viewer = Common.SourceViewer.Register({
    key = KEY,
    addon = "Beeline",
    api = API,
    isLoaded = API.IsLoaded,
    guideSteps = true,
    cloakFloatingControls = true,
    headerActions = {
        left = {
            action = "previous",
            tooltip = "Preview Previous Step",
            enabled = function(s) return s.state == "ready" and s.current > 1 end
        },
        right = {
            action = "next",
            tooltip = "Return Toward Active Step",
            enabled = function(s) return s.state == "ready" and s.current ~= s.active end
        },
    },
    frames = function()
        local card = rawget(_G, "BeelineCard")
        return card and { card } or {}
    end,
})
NS.GetBeelineTrackerViewerStatus = viewer.GetStatus
