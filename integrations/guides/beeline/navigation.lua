-- ============================================================
-- Beeline navigation ownership
-- ============================================================
--
-- Beeline's arrow driver also advances its guide. Yield at its native
-- navigation entry points and cloak only the visual arrow.

local NS = _G.AzerothWaypointNS
local Navigation = {}
NS.Internal.BeelineNavigation = Navigation

local installed = setmetatable({}, { __mode = "k" })
local active, cloak

---@return table?
local function Runtime()
    if not NS.IsWoWForever() or not NS.IsAddonLoaded("Beeline") then return end
    local r = rawget(_G, "Beeline")
    if type(r) == "table" and type(r.On) == "function" and type(r.Fire) == "function" then return r end
end
Navigation.GetRuntime = Runtime

local function Install(r)
    if installed[r] then return installed[r] end
    local marker, delegate, flights = r.GameNav, r.ShortestPath, r.AutoQuest
    if not marker or type(marker.Enabled) ~= "function" or not delegate or type(delegate.Target) ~= "function"
        or type(delegate.API) ~= "function" or type(delegate.Request) ~= "function"
        or not flights or type(flights.FlightFor) ~= "function" then
        return
    end
    local state = { nativeFlight = flights.FlightFor }
    local enabled, target = marker.Enabled, delegate.Target
    marker.Enabled = function(...)
        if not state.owned then return enabled(...) end
        return false
    end
    delegate.Target = function(...) if not state.owned then return target(...) end end
    state.flightGate = function(...)
        if not NS.OwnsNavigation() then return state.nativeFlight(...) end
    end
    flights.FlightFor = state.flightGate
    installed[r] = state
    return state
end

-- FlightFor only reads the trip. Calling the original reader here preserves
-- Beeline's own last-trip fallback without opening gossip or choosing a slot.
function Navigation.GuideFlight(r, step)
    local state = installed[r]
    local data = rawget(_G, "BeelineData")
    local shown = r.Engine.Shown()
    if state and data and data.steps and data.steps[shown] == step then return state.nativeFlight() end
end

function Navigation.FlightGateInstalled()
    local r = Runtime()
    return r and installed[r] and r.AutoQuest.FlightFor == installed[r].flightGate
end

local function UpdateArrow()
    local common = NS.Internal.GuideTrackerViewer
    if not common or not common.CreateNativeFrameCloak then return end
    if not cloak then
        cloak = common.CreateNativeFrameCloak({
            actionControls = true,
            resolve = function()
                local arrow = rawget(_G, "BeelineArrow")
                return arrow and { arrow } or {}, active ~= nil
            end
        })
    end
    cloak:Refresh()
end

local function ReleaseNativeMarker(r)
    -- Beeline's settings listener releases only the marker/focus it owns.
    -- Preserve its one-time CVar bookkeeping when invoking that cleanup.
    local db, cvar = r.db, r.db.gameNavCVar
    NS.WithInternalUserWaypointMutation(NS.WithInternalSuperTrackMutation, r.Fire, "FR_SETTINGS", "gameNav")
    db.gameNavCVar = cvar
end

local function ReleaseNativeJourney(r)
    local api = r.ShortestPath.API()
    if not api then return end
    local owner = r.name or "Beeline"
    local ok, stop = pcall(api.CurrentStop, owner)
    local stateOK, journey = false, nil
    if type(api.JourneyState) == "function" then stateOK, journey = pcall(api.JourneyState) end
    if (ok and stop) or (stateOK and type(journey) == "table" and journey.busy and journey.owner == owner) then
        NS.WithInternalUserWaypointMutation(NS.WithInternalSuperTrackMutation, api.Cancel, owner)
    end
end

function Navigation.RefreshOwnership()
    local r = Runtime()
    local state = r and Install(r)
    local wanted = state and NS.IsRoutingEnabled()
    if active and (active ~= r or not wanted) then
        local previous = active
        active = nil
        installed[previous].owned, installed[previous].cleanup = nil, nil
        if previous == r then installed[previous].resume = true end
        UpdateArrow()
    end
    if not r or not state then return false end
    if wanted and not active then
        active, state.owned, state.cleanup, state.resume = r, true, true, nil
    end
    if InCombatLockdown() then
        UpdateArrow(); return state.owned == true
    end
    if state.cleanup and r.db then
        state.cleanup = nil
        ReleaseNativeMarker(r)
        ReleaseNativeJourney(r)
    elseif state.resume then
        state.resume = nil
        r.ShortestPath.Request()
        if type(r.GameNav.Setup) == "function" then r.GameNav.Setup() end
    end
    UpdateArrow()
    return state.owned == true
end

function Navigation.IsOwned() return active ~= nil end
