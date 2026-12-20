-- ============================================================
-- APR waypoint handoff
-- ============================================================
--
-- APR owns its guide, navigation controller and arrow. AWP reads an
-- authored goal or a resolved guide destination, and owns explicit detours
-- through the same transient route lifecycle as other native map waypoints.

local NS = _G.AzerothWaypointNS
local R = NS.Internal.GuideSourceRuntime
local Navigation = {}
NS.Internal.APRNavigation = Navigation

local installed = setmetatable({}, { __mode = "k" })
local detours = setmetatable({}, { __mode = "k" })
local installedData

function Navigation.GetData(a)
    local data = a and a.NavigationData
    local options = data and data.waypointOptions
    if options and options.guideProviderID == "apr" and options.finalDestination and data.env then
        return data
    end
end

-- APR positions have UnitPosition's axis order. Ask APR to project the
-- point with its own world and map IDs before offering it to AWP.
function Navigation.Project(data, point)
    if type(point) ~= "table" or issecretvalue and issecretvalue(point) then return end
    local map, x, y
    if point.space == "map" then
        map, x, y = point.uiMapID or point.mapID, point.x, point.y
    elseif data.env.worldToMap then
        local ok
        ok, map, x, y = pcall(data.env.worldToMap, point.instanceID, point.x, point.y, point.uiMapID)
        if not ok then return end
    end
    map, x, y = R.Scalar(map), R.Scalar(x), R.Scalar(y)
    if type(map) == "number" and map > 0 and map < math.huge and map % 1 == 0
        and type(x) == "number" and x >= 0 and x <= 1 and type(y) == "number" and y >= 0 and y <= 1 then
        return map, x, y
    end
end

-- APR supplies access-checked entries with world positions. The caller
-- verifies the exterior map against the interior's actual game map.
function Navigation.FindEntrance(interiorMap, instanceID, validate)
    local data = Navigation.GetData(rawget(_G, "APR"))
    if not data or not data.GetEntranceForMap or not data.GetEntranceForInstance then return end
    local function project(position, kind)
        local mapID, x, y = Navigation.Project(data, position)
        if not mapID or not validate(mapID, x, y, instanceID) then return end
        return { mapID = mapID, x = x, y = y, travelType = kind, navigationHeight = R.Scalar(position.z) }
    end
    local function resolve(entry)
        if type(entry) ~= "table" or entry.reviewStatus ~= "confirmed"
            or entry.instanceID ~= instanceID or not NS.IsInstanceRouteTravelType(entry.kind) then
            return
        end
        local portal = project(entry.position, entry.kind)
        if not portal then return end
        local approach = entry.approach and entry.approach[1]
        local mouth = approach and data.ResolvePosition and project(data:ResolvePosition(approach, {}), entry.kind)
        if mouth and mouth.mapID == portal.mapID and (mouth.x ~= portal.x or mouth.y ~= portal.y) then
            return mouth, portal
        end
        return portal
    end
    local function lookup(single, all, id)
        local entry = single(data, id)
        local entrance, portal = resolve(entry)
        if entrance or not entry or not all then return entrance, portal end
        for _, alternate in ipairs(all(data, id) or {}) do
            if alternate.id ~= entry.id then
                entrance, portal = resolve(alternate)
                if entrance then return entrance, portal end
            end
        end
    end
    local entrance, portal = lookup(data.GetEntranceForMap, data.GetEntrancesForMap, interiorMap)
    if entrance then return entrance, portal end
    return lookup(data.GetEntranceForInstance, data.GetEntrancesForInstance, instanceID)
end

function Navigation.GetServiceTitle(record, fallback)
    local title = record and record.name or fallback
    local expansion = record and record.service == "trainer" and record.expansion
    local name = type(expansion) == "number" and rawget(_G, "EXPANSION_NAME" .. expansion)
    return title and name and (title .. " (" .. name .. ")") or title
end

function Navigation.GetGuideDestination(a)
    local nav = a and a.navigation
    if not Navigation.GetData(a) or not nav or not nav.destination or nav.worldLoading then return end
    if a.Services and a.Services.GetStep and a.Services:GetStep() then return end
    local context = nav._routedStepContext or nav.waypointDestinationContext
    if context and a.IsStepContextCurrent and a:IsStepContextCurrent(context) then return nav.destination end
end

-- Reading APR's current lesson must never start or cancel its trainer search.
function Navigation.PeekTraining(a, step, destination)
    local services = a and a.Services
    if not services or not step or not (step.LearnSkill or step.LearnProfession) then return end
    if services.PeekTraining then
        local owner = R.Call(services, "PeekTraining", step)
        if owner and owner.step == step and owner.target then return owner end
        return
    end
    -- Older APR versions expose only the owner and the resolved destination.
    local training = services and services.training
    local point = training and training.target
    if not point or not destination or not step or training.step ~= step
        or not R.Call(services, "IsTrainingCurrent", training) then
        return
    end
    if point == destination or (point.x == destination.x and point.y == destination.y
            and point.instanceID == destination.instanceID and point.uiMapID == destination.uiMapID) then
        return training
    end
end

local function CurrentDetour(token)
    return detours[token] == true
end

local function ForgetDetour(token)
    detours[token] = nil
end

local function PublishDetour(data, point, title)
    if point and data.NormalizePhaseWaypoint then point = data:NormalizePhaseWaypoint(point) or point end
    local map, x, y = Navigation.Project(data, point)
    if not map then return false end
    local token = {}
    detours[token] = true
    local native = NS.Internal.NativeMapWaypoints
    local accepted = native.Adopt("APR", token, CurrentDetour, ForgetDetour, map, x, y, title, R.Scalar(point.z))
    if not accepted then
        ForgetDetour(token)
        return false
    end
    return true
end

local function RoutingEnabled()
    return NS.IsRoutingEnabled and NS.IsRoutingEnabled() == true
end

function Navigation.RefreshOwnership()
    if not installedData then return end
    if RoutingEnabled() then
        if installedData.ReleaseWaypoints then installedData:ReleaseWaypoints(false) end
    elseif installedData.RefreshWaypointUI then
        installedData:RefreshWaypointUI()
    end
end

function Navigation.Install(a, adapter)
    local data = Navigation.GetData(a)
    local service = a.Services
    if not data or installed[data] or InCombatLockdown() or not service or not service.Start or not service.StartWaypoint
        or not service.Cancel or not service.RestoreWaypoint or not NS.Internal.NativeMapWaypoints then
        return
    end
    installed[data], installedData = true, data

    -- The library's automatic AWP output registers a replacement provider
    -- and clears guide state on release. Disconnect that path on this APR
    -- instance, including when APR connected before our ADDON_LOADED hook.
    local bridge = data.waypointAzeroth
    if bridge and NS.GetGuideTargetProvider("apr") == bridge.adapter then
        NS.RegisterGuideTargetProvider("apr", adapter)
    end
    data.env.getAzerothWaypointAPI = function() return nil end
    local getWaypointUI = data.env.getWaypointUIAPI
    data.env.getWaypointUIAPI = function()
        if RoutingEnabled() then return end
        if getWaypointUI then return getWaypointUI() end
        return rawget(_G, "WaypointUIAPI")
    end
    if RoutingEnabled() then Navigation.RefreshOwnership() end

    local start, startWaypoint, cancel, restore = service.Start, service.StartWaypoint, service.Cancel,
        service.RestoreWaypoint
    service.StartWaypoint = function(self, point)
        if not RoutingEnabled() then return startWaypoint(self, point) end
        local profile = a.settings and a.settings.profile
        local native = NS.Internal.NativeMapWaypoints
        if not profile or not profile.enableAddon or not a.navigation or a.navigation.worldLoading
            or UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") or not native.APRClickAvailable() then
            return false
        end
        if not PublishDetour(data, point, "APR waypoint") then return false end
        if self.active then cancel(self) end
        self:CancelSearch()
        self:CancelTraining()
        native.APRClickAccepted()
        return true
    end
    service.Start = function(self, record, point, ...)
        if not RoutingEnabled() then return start(self, record, point, ...) end
        if record.waypoint or not PublishDetour(data, point, Navigation.GetServiceTitle(record, "APR service")) then
            return false
        end
        if self.active then cancel(self) end
        return true
    end
    service.RestoreWaypoint = function(self)
        if not RoutingEnabled() then return restore(self) end
    end
    service.Cancel = function(self, ...)
        if next(detours) and RoutingEnabled() then
            for token in pairs(detours) do ForgetDetour(token) end
            NS.Internal.NativeMapWaypoints.Changed()
        end
        return cancel(self, ...)
    end
end
