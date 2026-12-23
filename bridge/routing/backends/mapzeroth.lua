-- ============================================================
-- Mapzeroth routing backend
-- ============================================================
--
-- Translates Mapzeroth's travel graph and walking paths into AWP legs.
-- AWP owns navigation while routing is enabled, including quest and
-- corpse handoffs. Mapzeroth still chooses the itinerary.

local NS = _G.AzerothWaypointNS

-- ============================================================
-- Walking state and required planner methods
-- ============================================================

local Private = {}
local Walking = NS.Internal.RouteWalking
local Ground = NS.Internal.MapzerothGround
local routeRevision = 0
local WALK_RECOVERY = { interval = 2, retrySeconds = 15, retryDistance = 25 }
local GROUND_RECOVERY = { interval = 8, retrySeconds = 15, retryDistance = 25 }
local CLICK_TRAVEL = { rowboat = "ship", sleigh = "sleigh" }
Private.walkCounters = { expanded = 0, points = 0, failed = 0 }

local REQUIRED = {
    { "GetPlayerStart" },
    { "PlaceAt" },
    { "GetPlayerContext" },
    { "GetKnownTeleports" },
    { "GetFlightSpeedMultiplier" },
    { "MeetsRequirements" },
    { "Journey",                 "Build" },
    { "Journey",                 "PlanEntry" },
    { "World",                   "GetNode" },
    { "World",                   "LivePhases" },
    { "TravelGraph",             "Build" },
    { "HasNodeName" },
}

local NAVIGATION_REQUIRED = {
    { "Panel",          "StartRoute" }, { "Panel", "RouteToQuest" }, { "Panel", "RouteToEntry" },
    { "WaypointPrompt", "OnWaypointChanged" }, { "WaypointPrompt", "ShowQuest" },
    { "WaypointPrompt", "Answer" }, { "WaypointPrompt", "IsQuestShown" },
    { "WaypointPrompt", "Hide" }, { "WaypointPrompt", "Settle" },
    { "WaypointPrompt", "OnQuestChanged" }, { "WaypointPrompt", "OnQuestSpotChanged" },
    { "WaypointPrompt", "Following" }, { "WaypointPrompt", "PickQuest" }, { "WaypointPrompt", "OnTripStarted" },
    { "Options", "Get" },
    { "Corpse",  "Lead" }, { "GetCorpseTarget" }, { "QuestArrow", "Route" },
    { "Navigator",  "Resume" }, { "Navigator", "Stop" }, { "MultiRoute", "Run" },
    { "Navigation", "IsActive" },
}

-- Forever ships the router in the main addon. Its continent packs can
-- be missing or disabled independently of these required methods.
local GROUND_REQUIRED = {
    { "NavGround", "Active" }, { "NavGround", "Covers" }, { "NavGround", "Ensure" },
    { "NavGround", "QueryOpts" }, { "NavGround", "HubSpot" }, { "NavGround", "Sliced" },
    { "NavGround",   "Route" }, { "NavGround", "Tick" },
    { "TravelGraph", "WorldPosition" }, { "Navigation", "MapPoint" },
}

local ROUTE_OPTION_KEYS = {
    "loadingScreenTax", "maxCooldown", "assumeFlightsFound", "routeMode", "reagentSaving",
    "cooldownSaving", "avoidTram",
}
local GROUND_OPTION_KEYS = { "groundMode", "groundDrops", "groundRouter", "groundRough" }
local ROUTE_OPTION = {}
for _, key in ipairs(ROUTE_OPTION_KEYS) do ROUTE_OPTION[key] = true end
for _, key in ipairs(GROUND_OPTION_KEYS) do ROUTE_OPTION[key] = "ground" end

local function Addon()
    return rawget(_G, "MapzerothAddon")
end

local function AddonVersion()
    local api = rawget(_G, "C_AddOns")
    local getMetadata = type(api) == "table" and api.GetAddOnMetadata or rawget(_G, "GetAddOnMetadata")
    if type(getMetadata) ~= "function" then return nil end
    local ok, value = pcall(getMetadata, "Mapzeroth", "Version")
    return ok and type(value) == "string" and value or nil
end

local function IsLoaded()
    local api = rawget(_G, "C_AddOns")
    local fn = type(api) == "table" and api.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
    if type(fn) ~= "function" then return Addon() ~= nil end
    local ok, loaded = pcall(fn, "Mapzeroth")
    return ok and loaded == true
end

local function IsInstalled()
    local api = rawget(_G, "C_AddOns")
    local fn = type(api) == "table" and api.GetAddOnInfo or rawget(_G, "GetAddOnInfo")
    if type(fn) ~= "function" then return IsLoaded() or Addon() ~= nil end
    local ok, name = pcall(fn, "Mapzeroth")
    return ok and name ~= nil
end

local function ResolvePath(root, path)
    local value = root
    for index = 1, #path do
        value = type(value) == "table" and value[path[index]] or nil
    end
    return value
end

---@param addon table
---@param contract string[][]
local function MissingCapability(addon, contract)
    for _, path in ipairs(contract) do
        if type(ResolvePath(addon, path)) ~= "function" then return table.concat(path, ".") end
    end
end

local function MissingPlannerCapability(addon)
    local missing = MissingCapability(addon, REQUIRED) or MissingCapability(addon, NAVIGATION_REQUIRED)
    if missing then return missing end
    if addon.RULESET == "forever" or addon.NavGround then return MissingCapability(addon, GROUND_REQUIRED) end
end

function Private.GetCompatibilityStatus()
    local status = {
        installed = IsInstalled(),
        loaded = IsLoaded(),
        version = AddonVersion(),
    }
    local addon = Addon()
    if not status.loaded then
        status.compatible = false
        status.missing = "loaded addon"
        status.reason = "Mapzeroth is not loaded."
        return status
    end
    if type(addon) ~= "table" then
        status.compatible = false
        status.reason = "Mapzeroth is loaded, but its addon object is unavailable."
        status.missing = "MapzerothAddon"
        return status
    end
    status.missing = MissingPlannerCapability(addon)
    if status.missing then
        status.compatible = false
        status.reason = "Mapzeroth is missing required capability " .. status.missing .. "."
        return status
    end
    status.compatible = true
    status.reason = nil
    return status
end

local function Accessible(value)
    local secret = rawget(_G, "issecretvalue")
    if type(secret) == "function" then
        local ok, result = pcall(secret, value)
        if not ok or result == true then return false end
    end
    local canAccess = rawget(_G, "canaccessvalue")
    if type(canAccess) == "function" then
        local ok, result = pcall(canAccess, value)
        if not ok or result ~= true then return false end
    end
    return true
end

local function Scalar(value)
    if not Accessible(value) then return nil end
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then return value end
    return nil
end

local function Call(object, method, ...)
    local fn = type(object) == "table" and object[method] or nil
    if type(fn) ~= "function" then return false, "missing " .. tostring(method) end
    local ok, a, b, c, d, e, f = pcall(fn, object, ...)
    if not ok then return false, tostring(a) end
    return true, a, b, c, d, e, f
end

local function CopyPoint(point)
    if type(point) ~= "table" then return nil end
    local id, mapID, x, y = Scalar(point.id), Scalar(point.mapID), Scalar(point.x), Scalar(point.y)
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number"
        or x ~= x or y ~= y or x < 0 or x > 1 or y < 0 or y > 1 then
        return nil
    end
    return { id = id, mapID = mapID, x = x, y = y }
end

local function Finite(value)
    return Accessible(value) and type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function GraphPoint(addon, point, maps)
    local copy = CopyPoint(point)
    local world = type(point.world) == "table" and point.world
    local wx, wy, c
    if world then
        wx, wy, c = Scalar(world.x), Scalar(world.y), Scalar(world.continent)
    elseif addon.TravelGraph and type(addon.TravelGraph.WorldPosition) == "function" then
        local ok
        ok, wx, wy, c = pcall(addon.TravelGraph.WorldPosition, point)
        if not ok then return end
    end
    if not Finite(wx) or not Finite(wy) or not Finite(c) then return end
    if not copy and addon.Navigation and type(addon.Navigation.MapPoint) == "function" then
        for _, mapID in ipairs(maps) do
            local ok, x, y = pcall(addon.Navigation.MapPoint, point, mapID)
            if ok and Finite(x) and Finite(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                copy = { mapID = mapID, x = x, y = y }; break
            end
        end
    end
    if not copy then return end
    copy.wx, copy.wy, copy.c, copy.anchor = wx, wy, c, not world
    copy.required = false
    if copy.anchor then
        local milestoneOK, milestone = Call(addon.World, "IsMilestone", copy.id)
        local containerOK, container = Call(addon.World, "GetNodeContainer", copy.id)
        local indoorOK, indoor = Call(addon.World, "GetFlag", containerOK and container, "indoor")
        copy.required = milestoneOK and Scalar(milestone) == true or indoorOK and Scalar(indoor) == true
            or Scalar(point.interior) == true or Scalar(point.kind) == "entrance"
    end
    return copy
end

-- ============================================================
-- Walking geometry and source data
-- ============================================================

local function CopyWalkingPoints(addon, path, maps)
    local points = {}
    for index, point in ipairs(path) do
        if type(point) ~= "table" then return end
        local copy = GraphPoint(addon, point, maps)
        local last = points[#points]
        if not copy or last and copy.c ~= last.c then
            return
        end
        if last and last.wx == copy.wx and last.wy == copy.wy then
            if copy.anchor then
                copy.required = copy.required or last.required
                points[#points] = copy
            end
        else
            local before = points[#points - 1]
            if before and not last.anchor then
                local ax, ay = last.wx - before.wx, last.wy - before.wy
                local bx, by = copy.wx - last.wx, copy.wy - last.wy
                if math.abs(ax * by - ay * bx) < 0.000001 and ax * bx + ay * by >= 0 then points[#points] = nil end
            end
            points[#points + 1] = copy
        end
    end
    if #points < 2 then return end
    points[1].required, points[#points].required = true, true
    return points
end

-- Retail routes already contain their graph points. On Forever only the
-- active walk needs a mesh query, so keep later sections as endpoints.
local function CopyWalkingPath(addon, step, copy)
    local path = step.path
    if type(path) ~= "table" or #path < 2 or #path > 8192 then return end
    -- Keep every route map ahead of continent fallbacks. Otherwise the
    -- first parent can swallow the rest of a cross-zone walk.
    local maps, seen = {}, {}
    local function AddMap(id)
        if Finite(id) and id > 0 and not seen[id] then
            seen[id], maps[#maps + 1] = true, id
            return true
        end
    end
    for _, point in ipairs(path) do
        if type(point) ~= "table" then
            Private.walkCounters.failed = Private.walkCounters.failed + 1
            return
        end
        AddMap(Scalar(point.mapID))
    end
    local routeMaps = #maps
    if C_Map and type(C_Map.GetMapInfo) == "function" then
        for i = 1, routeMaps do
            local id = maps[i]
            for _ = 1, 16 do
                local ok, info = pcall(C_Map.GetMapInfo, id)
                id = ok and type(info) == "table" and Scalar(info.parentMapID) or nil
                if not AddMap(id) then break end
            end
        end
    end
    if addon.NavGround and #copy.path == #path then
        local first, last = copy.path[1], copy.path[#copy.path]
        first.nocache, last.nocache = true, true
        copy.ground = Ground.Section(addon, copy.path, maps, routeMaps)
        if copy.ground then return end
    end
    local points = CopyWalkingPoints(addon, path, maps)
    if not points then
        Private.walkCounters.failed = Private.walkCounters.failed + 1
        return
    end
    Private.walkCounters.expanded = Private.walkCounters.expanded + 1
    Private.walkCounters.points = Private.walkCounters.points + #points
    return points
end

local SOURCE_FIELDS = {
    "id", "name", "method", "spellID", "itemID", "toy", "to", "cost", "cooldown",
    "equipSeconds", "equipCooldown", "loadingScreens", "consumable", "sharedCooldown", "faction", "charges",
}
local CONTEXT_STATE_FIELDS = {
    "faction", "class", "race", "raceID", "level", "loadingScreenTax", "maxCooldown", "money", "hearthNode",
    "ghost", "ghostSpeed",
}

local function CopySource(source)
    if type(source) ~= "table" then return nil end
    local copy = {}
    for index = 1, #SOURCE_FIELDS do
        local key = SOURCE_FIELDS[index]
        local value = Scalar(source[key])
        if value ~= nil then copy[key] = value end
    end
    if type(source.toList) == "table" then
        copy.toList = {}
        for index = 1, #source.toList do
            local value = Scalar(source.toList[index])
            if value ~= nil then copy.toList[#copy.toList + 1] = value end
        end
    end
    return copy
end

-- A native direct flight edge proves more than a flyable-map flag: the
-- graph already excludes walls and incompatible phases. Copy only its proof.
local function AirborneProof(addon, step, session, points)
    local graph = session and session.graph
    local path = step.path
    if not graph or type(graph.adjacency) ~= "table" or not points
        or type(path) ~= "table" or #path < 2 then
        return
    end
    local from, to = path[1], path[#path]
    local fromID, toID = Scalar(from.id), Scalar(to.id)
    if type(fromID) ~= "string" or type(toID) ~= "string" or Scalar(from.mapID) ~= Scalar(to.mapID) then return end
    local approved = false
    for _, edge in ipairs(graph.adjacency[fromID] or {}) do
        if Scalar(edge.to) == toID and Scalar(edge.method) == "fly" and edge.inPhase == nil then
            approved = true; break
        end
    end
    if not approved then return end
    local containerPath
    for _, point in ipairs(path) do
        local ok, container = Call(addon.World, "GetNodeContainer", Scalar(point.id))
        if not ok or not container then
            ok, container = Call(addon.World, "GetContainerForMap", Scalar(point.mapID),
                graph.phase)
        end
        if not ok or type(container) ~= "table" or type(Scalar(container.path)) ~= "string" then return end
        local flyOK, fly = Call(addon.World, "GetFlag", container, "fly")
        local indoorOK, indoor = Call(addon.World, "GetFlag", container, "indoor")
        local phaseOK, phase = Call(addon.World, "GetPhase", container)
        local milestoneOK, milestone = Call(addon.World, "IsMilestone", Scalar(point.id))
        if not flyOK or Scalar(fly) ~= true or not indoorOK or Scalar(indoor) ~= false or not phaseOK or phase ~= nil
            or not milestoneOK or milestone == true or containerPath and containerPath ~= container.path then
            return
        end
        containerPath = container.path
    end
    for index = 2, #points - 1 do if points[index].required then return end end
    return { mapID = Scalar(from.mapID), container = containerPath }
end

local FOREVER_SANCTUM_OUTER = "ENTRANCE_SW_WIZARDS_SANCTUM_OUTER"
local FOREVER_SANCTUM_INNER = "ENTRANCE_SW_WIZARDS_SANCTUM_INNER"

local function IsForeverDoorway(from, to)
    return from == FOREVER_SANCTUM_OUTER and to == FOREVER_SANCTUM_INNER
        or from == FOREVER_SANCTUM_INNER and to == FOREVER_SANCTUM_OUTER
end

local function CopyStep(step, addon, session)
    if type(step) ~= "table" then return nil end
    local copy = {
        method = Scalar(step.method),
        nodeID = Scalar(step.nodeID),
        fromID = Scalar(step.fromID),
        seconds = Scalar(step.seconds),
        name = Scalar(step.name),
        text = Scalar(step.text),
        clickPortal = Scalar(step.clickPortal) == true or nil,
        approx = Scalar(step.approx) == true or nil,
        source = CopySource(step.source),
        mounted = type(step.iconSource) == "table" and Scalar(step.iconSource.mounted) == true or nil,
    }
    if type(step.via) == "table" then
        copy.via = {}
        for index = 1, #step.via do
            local value = Scalar(step.via[index])
            if value ~= nil then copy.via[#copy.via + 1] = value end
        end
    end
    if type(step.path) == "table" then
        copy.path = {}
        for index = 1, #step.path do
            local node = step.path[index]
            local point = CopyPoint(node)
            if point then
                point.kind, point.interior = Scalar(node.kind), Scalar(node.interior)
                copy.path[#copy.path + 1] = point
            end
        end
    end
    if copy.method == "walk" then
        copy.walking = CopyWalkingPath(addon, step, copy)
        if copy.walking then copy.walking.airborne = AirborneProof(addon, step, session, copy.walking) end
    end
    return type(copy.method) == "string" and copy or nil
end

-- The "readable" native plan can merge the doorway into a walk or hide
-- its zero-cost step. Recover that exact edge from the same plan's raw
-- itinerary. Refine each side independently of the required crossing.
local function CopyPlanSteps(plan, addon, session, forever)
    local steps, doors = {}, nil
    if forever and type(plan.raw) == "table" then
        for _, edge in ipairs(plan.raw) do
            if type(edge) == "table" and Scalar(edge.method) == "walk" then
                local from, to = Scalar(edge.from), Scalar(edge.to)
                if to and IsForeverDoorway(from, to) then
                    doors = doors or {}
                    doors[to] = from
                end
            end
        end
    end
    local function Add(step)
        local copy = CopyStep(step, addon, session)
        if copy then steps[#steps + 1] = copy end
    end
    local function AddDoorway(from, to)
        Add({ method = "walk", fromID = from, nodeID = to })
        if doors then doors[to] = nil end
    end
    for _, step in ipairs(type(plan.steps) == "table" and plan.steps or {}) do
        if type(step) == "table" and doors and Scalar(step.method) == "walk" then
            local from = Scalar(step.fromID)
            if from and doors[from] then AddDoorway(doors[from], from) end
            local path = step.path
            local first = 1
            if type(path) == "table" then
                for i = 2, #path do
                    local left, right = path[i - 1], path[i]
                    left = type(left) == "table" and Scalar(left.id)
                    right = type(right) == "table" and Scalar(right.id)
                    if right and doors[right] == left and IsForeverDoorway(left, right) then
                        if i - 1 > first then
                            local segment = {}
                            for j = first, i - 1 do segment[#segment + 1] = path[j] end
                            Add({
                                method = "walk",
                                fromID = from,
                                nodeID = left,
                                path = segment,
                                iconSource = step.iconSource
                            })
                        end
                        AddDoorway(left, right)
                        first, from = i, right
                    end
                end
            end
            if first == 1 then
                Add(step)
                if IsForeverDoorway(from, Scalar(step.nodeID)) then doors[step.nodeID] = nil end
            elseif first < #path then
                local segment = {}
                for j = first, #path do segment[#segment + 1] = path[j] end
                Add({
                    method = "walk",
                    fromID = from,
                    nodeID = step.nodeID,
                    path = segment,
                    name = step.name,
                    text = step.text,
                    iconSource = step.iconSource,
                })
            end
        else
            if doors and type(step) == "table" then
                local from = Scalar(step.fromID)
                if from and doors[from] then AddDoorway(doors[from], from) end
            end
            Add(step)
        end
    end
    if doors then
        local goal = Scalar(plan.goal)
        if goal and doors[goal] then AddDoorway(doors[goal], goal) end
    end
    return steps
end

-- State validation runs on noisy game events, so it must remain bounded. Do
-- not build Mapzeroth's graph here: even with its geometry cache, Build()
-- creates thousands of adjacency entries, and serializing those entries made
-- one validation allocate tens of megabytes. This streaming digest covers the
-- inputs that decide graph membership and costs without retaining per-edge
-- strings or tables.
local HASH_MOD_A = 2147483647
local HASH_MOD_B = 2147483629

-- ============================================================
-- Travel state fingerprints
-- ============================================================

local function NewStateHash()
    return { a = 5381, b = 52711, fields = 0 }
end

local function FeedText(hash, value)
    local text = value == nil and "" or tostring(value)
    for index = 1, #text do
        local byte = string.byte(text, index)
        hash.a = (hash.a * 33 + byte) % HASH_MOD_A
        hash.b = (hash.b * 65599 + byte) % HASH_MOD_B
    end
    hash.a = (hash.a * 33 + 255) % HASH_MOD_A
    hash.b = (hash.b * 65599 + 255) % HASH_MOD_B
    hash.fields = hash.fields + 1
end

local function FeedValue(hash, value)
    if not Accessible(value) then
        FeedText(hash, "secret")
        return
    end
    local kind = type(value)
    FeedText(hash, kind)
    if kind == "string" or kind == "number" or kind == "boolean" then
        FeedText(hash, value)
    end
end

local function FeedPoint(hash, label, point)
    FeedText(hash, label)
    FeedValue(hash, type(point) == "table" and point.id or nil)
    FeedValue(hash, type(point) == "table" and point.mapID or nil)
    FeedValue(hash, type(point) == "table" and point.x or nil)
    FeedValue(hash, type(point) == "table" and point.y or nil)
end

local function FeedFunctionResult(hash, label, fn, ...)
    FeedText(hash, label)
    if type(fn) ~= "function" then
        FeedText(hash, "missing")
        return true
    end
    local ok, value = pcall(fn, ...)
    if not ok then return false, tostring(value) end
    FeedValue(hash, value)
    return true
end

local function FeedAvailableTravelActions(hash, addon, ctx)
    local ok, abilities = Call(addon, "GetKnownTeleports", ctx)
    if not ok or type(abilities) ~= "table" then
        return false, tostring(abilities or "travel abilities unavailable")
    end
    FeedText(hash, "available")
    FeedValue(hash, #abilities)
    for index = 1, #abilities do
        local entry = abilities[index]
        if type(entry) ~= "table" then return false, "invalid travel ability" end
        FeedValue(hash, index)
        FeedValue(hash, entry.to)
        FeedValue(hash, entry.cost)
        FeedValue(hash, entry.method)
        FeedValue(hash, entry.loadingScreens)
        FeedValue(hash, entry.bias)
        local source = type(entry.ability) == "table" and entry.ability or nil
        for fieldIndex = 1, #SOURCE_FIELDS do
            FeedValue(hash, source and source[SOURCE_FIELDS[fieldIndex]] or nil)
        end
        local destinations = type(source) == "table" and source.toList or nil
        if type(destinations) == "table" then
            FeedValue(hash, #destinations)
            for destinationIndex = 1, #destinations do
                FeedValue(hash, destinations[destinationIndex])
            end
        else
            FeedValue(hash, 0)
        end
    end
    return true
end

local function FeedMovementState(hash, addon, ctx)
    local abilities = type(addon.Abilities) == "table" and addon.Abilities or nil
    local forms = abilities and abilities.GroundForms or nil
    FeedText(hash, "groundForms")
    if type(forms) == "table" then
        FeedValue(hash, #forms)
        for index = 1, #forms do
            local form = forms[index]
            if type(form) == "table" then
                local ok, reason = FeedFunctionResult(hash, "formKnown", ctx.knowsSpell, form.spellID)
                if not ok then return false, reason end
                local talents = form.talents
                if type(talents) == "table" then
                    for talentIndex = 1, #talents do
                        local talent = talents[talentIndex]
                        ok, reason = FeedFunctionResult(hash, "talentRank", ctx.talentRank, talent and talent.spellID)
                        if not ok then return false, reason end
                    end
                end
            end
        end
    else
        FeedValue(hash, 0)
    end
    if type(addon.GetGroundSpeed) == "function" then
        local ok, speed, source = Call(addon, "GetGroundSpeed", nil, ctx)
        if not ok then return false, speed end
        FeedText(hash, "groundSpeed")
        FeedValue(hash, speed)
        FeedValue(hash, type(source) == "table" and (Scalar(source.mounted) == true and "mounted"
            or Scalar(source.spellID)) or nil)
    end
    local ok, multiplier = Call(addon, "GetFlightSpeedMultiplier", ctx)
    if not ok then return false, tostring(multiplier or "flight speed unavailable") end
    FeedText(hash, "flightSpeed")
    FeedValue(hash, multiplier)
    return true
end

local function FeedPhaseState(hash, addon, ctx)
    local world = addon.World
    if type(world) ~= "table" or type(world.LivePhases) ~= "function" then return false, "phase API unavailable" end
    local ok, phases = pcall(world.LivePhases, world, ctx.mapArtID, ctx.questCompleted)
    if not ok or type(phases) ~= "table" then return false, tostring(phases or "phase state unavailable") end
    local groups = {}
    for group in pairs(phases) do groups[#groups + 1] = group end
    table.sort(groups, function(a, b) return tostring(a) < tostring(b) end)
    FeedText(hash, "phases")
    FeedValue(hash, #groups)
    for index = 1, #groups do
        local group = groups[index]
        FeedValue(hash, group)
        FeedValue(hash, phases[group])
    end
    return true
end

local function FeedTaxiNodeState(hash, ctx, seen, id)
    if id ~= nil and seen[id] then return true end
    if id ~= nil then seen[id] = true end
    FeedValue(hash, id)
    local ok, reason = FeedFunctionResult(hash, "flightFound", ctx.flightNodeFound, id)
    if not ok then return false, reason end
    return FeedFunctionResult(hash, "flightUsable", ctx.flightUsable, id)
end

local function FeedAuthoredEdgeState(hash, addon, ctx)
    local edges = type(addon.Edges) == "table" and addon.Edges or {}
    -- Node eligibility and fares are live, but each fact is shared by all
    -- flight edges using that node during this snapshot.
    local taxiNodes, taxiOrigins = {}, {}
    FeedText(hash, "authoredEdges")
    FeedValue(hash, #edges)
    for index = 1, #edges do
        local edge = edges[index]
        if type(edge) ~= "table" then return false, "invalid authored edge" end
        local ok, available = true, true
        if edge.requirements ~= nil then
            ok, available = pcall(addon.MeetsRequirements, addon, edge.requirements, ctx)
            if not ok then return false, tostring(available) end
            FeedText(hash, "requirements")
            FeedValue(hash, index)
            FeedValue(hash, available == true)
        end
        if edge.method == "taxi" then
            FeedText(hash, "taxi")
            FeedValue(hash, index)
            FeedValue(hash, edge.from)
            FeedValue(hash, edge.to)
            local reason
            ok, reason = FeedTaxiNodeState(hash, ctx, taxiNodes, edge.from)
            if not ok then return false, reason end
            ok, reason = FeedTaxiNodeState(hash, ctx, taxiNodes, edge.to)
            if not ok then return false, reason end
            local origin = edge.from
            if origin == nil or not taxiOrigins[origin] then
                if origin ~= nil then taxiOrigins[origin] = true end
                ok, reason = FeedFunctionResult(hash, "fareFactor", ctx.fareFactor, origin)
                if not ok then return false, reason end
            end
        end
    end
    return true
end

local function BuildStateFingerprint(addon, ctx)
    if type(addon) ~= "table" or type(ctx) ~= "table" then return nil, "state unavailable" end
    local hash = NewStateHash()
    FeedText(hash, "mapzeroth3")
    FeedValue(hash, addon.World and addon.World.generation)
    for index = 1, #CONTEXT_STATE_FIELDS do
        local key = CONTEXT_STATE_FIELDS[index]
        FeedText(hash, key)
        FeedValue(hash, ctx[key])
    end
    FeedPoint(hash, "hearthPlace", ctx.hearthPlace)
    FeedPoint(hash, "campPlace", ctx.campPlace)

    local options = addon.Options
    for index = 1, #ROUTE_OPTION_KEYS do
        local key = ROUTE_OPTION_KEYS[index]
        local ok, reason = FeedFunctionResult(hash, "option:" .. key, options and options.Get, options, key)
        if not ok then return nil, reason end
    end

    if addon.NavGround then
        for _, key in ipairs(GROUND_OPTION_KEYS) do
            local ok, reason = FeedFunctionResult(hash, "option:" .. key, options.Get, options, key)
            if not ok then return nil, reason end
        end
    end
    local ok, reason = FeedAvailableTravelActions(hash, addon, ctx)
    if not ok then return nil, reason end
    ok, reason = FeedMovementState(hash, addon, ctx)
    if not ok then return nil, reason end
    ok, reason = FeedPhaseState(hash, addon, ctx)
    if not ok then return nil, reason end
    ok, reason = FeedAuthoredEdgeState(hash, addon, ctx)
    if not ok then return nil, reason end

    return string.format("mz2:%08x:%08x:%d", hash.a, hash.b, hash.fields)
end

local function BuildContext(addon)
    local ok, ctx = Call(addon, "GetPlayerContext")
    if not ok or type(ctx) ~= "table" then return nil, ctx or "player context unavailable" end
    local upstreamEquippable = ctx.isEquippable
    local upstreamEquipped = ctx.isEquipped
    local upstreamHasItem = ctx.hasItem
    local function IsUpstreamEquippable(itemID)
        if type(upstreamEquippable) ~= "function" then return false end
        local success, value = pcall(upstreamEquippable, itemID)
        return success and value == true
    end
    local function IsUpstreamEquipped(itemID)
        if type(upstreamEquipped) ~= "function" then return false end
        local success, value = pcall(upstreamEquipped, itemID)
        return success and value == true
    end
    ctx.isEquippable = function(itemID)
        return IsUpstreamEquippable(itemID)
            and type(NS.CanExecuteRouteEquipmentItem) == "function"
            and NS.CanExecuteRouteEquipmentItem(itemID) == true
    end
    ctx.hasItem = function(itemID)
        local owns = false
        if type(upstreamHasItem) == "function" then
            local success, value = pcall(upstreamHasItem, itemID)
            owns = success and value == true
        end
        if not owns then return false end
        if IsUpstreamEquippable(itemID) and not IsUpstreamEquipped(itemID)
            and (type(NS.CanExecuteRouteEquipmentItem) ~= "function" or not NS.CanExecuteRouteEquipmentItem(itemID))
        then
            return false
        end
        return true
    end
    return ctx
end

local function WalkMode(addon, ctx)
    local nav = Ground.Active(addon)
    if nav and ctx then
        local ok, opts = Call(nav, "QueryOpts", ctx)
        if ok and type(opts) == "table" then return Scalar(opts.mode) end
    end
    if nav then
        local ok, mode = Call(addon and addon.Options, "WalkMode")
        if ok and type(Scalar(mode)) == "string" then return mode end
    end
    local ok, mode = Call(addon and addon.Options, "Get", "routeMode")
    return ok and Scalar(mode) or nil
end

-- Only these authored edges need a second eligibility read at publication.
-- Index them once per world build, rather than scanning all flight edges.
local clickEdgeSource, clickEdgeGeneration, clickEdges
local function ClickTravelKey(method, from, to)
    return tostring(method) .. "|" .. tostring(from) .. "|" .. tostring(to)
end

local function ClickTravelState(addon, ctx)
    if not addon or not addon.World then return end
    local edges, generation = addon.Edges, addon.World.generation
    if not clickEdges or clickEdgeSource ~= edges or clickEdgeGeneration ~= generation then
        clickEdgeSource, clickEdgeGeneration, clickEdges = edges, generation, {}
        for _, edge in ipairs(edges or {}) do
            if CLICK_TRAVEL[edge.method] then clickEdges[#clickEdges + 1] = edge end
        end
    end
    local parts, allowed = {}, {}
    if #clickEdges == 0 then return "", allowed end
    ctx = ctx or BuildContext(addon)
    if not ctx then return end
    for _, edge in ipairs(clickEdges) do
        local key = ClickTravelKey(edge.method, edge.from, edge.to)
        local ok, value = Call(addon, "MeetsRequirements", edge.requirements, ctx)
        local available = ok and Scalar(value) == true
        parts[#parts + 1] = key .. ":" .. tostring(available)
        if available then allowed[key] = true end
    end
    return table.concat(parts, ";"), allowed
end

-- ============================================================
-- Planner nodes and route context
-- ============================================================

function Private.ResolveNode(nodeID)
    local status = Private.GetCompatibilityStatus()
    if not status.compatible or type(nodeID) ~= "string" then return nil end
    local addon = Addon()
    local ok, node = Call(addon.World, "GetNode", nodeID)
    if not ok or type(node) ~= "table" then return nil end
    local copy = CopyPoint(node)
    if not copy then return nil end
    copy.kind = Scalar(node.kind)
    copy.container = Scalar(node.container)
    copy.interior = Scalar(node.interior)
    return copy
end

local function UnavailableCooldown() return math.huge end

function Private.PlanRoute(request)
    if type(request) ~= "table" then return false, nil, { code = "invalid_request", message = "Invalid route request." } end
    local combat = InCombatLockdown and InCombatLockdown()
    local status = Private.GetCompatibilityStatus()
    if not status.compatible then
        return false, nil,
            { code = "incompatible", message = status.reason, missing = status.missing }
    end
    local addon = Addon()
    local okStart, start, startReason = Call(addon, "GetPlayerStart")
    if not okStart or type(start) ~= "table" then
        return false, nil,
            { code = "missing_start", message = tostring(startReason or start or "No player start position.") }
    end
    local ctx, contextReason = BuildContext(addon)
    if not ctx then return false, nil, { code = "context", message = tostring(contextReason) } end
    if combat then
        -- Native ability selection treats an unknown cooldown as ready. Limit
        -- only this search's portable actions while keeping the world graph.
        ctx.cooldownRemaining, ctx.itemCooldownRemaining = UnavailableCooldown, UnavailableCooldown
    end
    local okPlace, destination = Call(addon, "PlaceAt", request.mapID, request.x, request.y, "AWP")
    if not okPlace or type(destination) ~= "table" then
        return false, nil, { code = "unsupported_destination", message = "Mapzeroth cannot place this destination." }
    end
    -- PlaceAt rounds the node ID. Independent clicks in the same cell still
    -- need their own projection and should stay out of Mapzeroth's node cache.
    destination.nocache = true
    local clickTravelState = ClickTravelState(addon, ctx)
    local okSession, session, buildReason = Call(addon.Journey, "Build", ctx, start, { destination })
    if not okSession or type(session) ~= "table" then
        return false, nil,
            { code = "build", message = tostring(buildReason or session or "Mapzeroth graph build failed.") }
    end
    if request.job and Ground.WaitForPrices(request.job) then return "pending" end
    local entry = {
        name = request.title or "Route",
        nodeID = destination.id,
        nodeIDs = { destination.id },
        dest =
            destination
    }
    local okPlan, plan, hint = Call(addon.Journey, "PlanEntry", session, entry)
    if not okPlan then return false, nil, { code = "planner", message = tostring(plan) } end
    if type(plan) ~= "table" then
        return false, nil, { code = "no_path", message = tostring(hint or plan or "Mapzeroth found no path.") }
    end
    local steps = CopyPlanSteps(plan, addon, session, NS.IsWoWForever and NS.IsWoWForever() and not ctx.ghost)
    if #steps == 0 then return false, nil, { code = "empty_steps", message = "Mapzeroth returned no usable steps." } end
    local fingerprint, fingerprintReason = NS.RouteSpecials.COMBAT_TRAVEL_STATE, nil
    if not combat then fingerprint, fingerprintReason = BuildStateFingerprint(addon, ctx) end
    if not fingerprint then
        return false, nil, { code = "snapshot", message = tostring(fingerprintReason or "State snapshot failed.") }
    end
    return true, {
        runtime = addon,
        worldGeneration = addon.World.generation,
        steps = steps,
        context = request.job and ctx,
        start = CopyPoint(start),
        destination = CopyPoint(destination),
        cost = Scalar(plan.cost),
        fare = Scalar(plan.fare),
        stateFingerprint = fingerprint,
        clickTravelState = clickTravelState,
        ghost = ctx.ghost == true,
        routeMode = WalkMode(addon, ctx),
    }
end

function Private.SnapshotState()
    if type(InCombatLockdown) == "function" and InCombatLockdown() then return false, "combat" end
    local status = Private.GetCompatibilityStatus()
    if not status.compatible then return false, status.reason end
    local addon = Addon()
    local ctx, contextReason = BuildContext(addon)
    if not ctx then return false, contextReason end
    local fingerprint, fingerprintReason = BuildStateFingerprint(addon, ctx)
    if not fingerprint then return false, fingerprintReason end
    return true, fingerprint
end

function Private.RegisterOptionsCallback(callback)
    if Private._optionsCallbackRegistered or type(callback) ~= "function" then return false end
    local status = Private.GetCompatibilityStatus()
    local addon = Addon()
    if not status.compatible or type(addon.Options) ~= "table" or type(addon.Options.OnChange) ~= "function" then return false end
    local ok = pcall(addon.Options.OnChange, addon.Options, function(key)
        if ROUTE_OPTION[key] == true or ROUTE_OPTION[key] == "ground" and addon.NavGround then callback(key) end
    end)
    if ok then Private._optionsCallbackRegistered = true end
    return ok
end

function Private.IsMakeCampSpell(spellID)
    local addon = Addon()
    if type(addon) ~= "table" or type(addon.IsMakeCamp) ~= "function" then return false end
    local ok, result = pcall(addon.IsMakeCamp, addon, spellID)
    return ok and result == true
end

local RouteSpecials = NS.RouteSpecials or {}

-- Route translation consumes only the copied values produced by the private
-- compatibility helpers above, mutable Mapzeroth objects never leave here.
-- Even a same-map trip may use a transporter or have a walk pending
-- after a crossing. Keep the route Mapzeroth priced for that destination.
local backend = { id = "mapzeroth", counters = Private.walkCounters, preserveItinerary = true }
NS.RoutingBackend_Mapzeroth = backend
local walkingStates = setmetatable({}, { __mode = "k" })

local MOVEMENT_ADVANCE_YARDS = 55
local DESTINATION_ARRIVAL_YARDS = 15
local COORD_EPSILON = 0.0005
local MAGE_TOWER_NODE = "STORMWIND_MAGE_TOWER_ENTRANCE"
local function ForeverSanctumCrossing(step)
    local sanctum = RouteSpecials.Sanctum
    if not sanctum then return end
    local from, to = step.fromID, step.nodeID
    if IsForeverDoorway(from, to) then
        return sanctum.ForeverDoorway(from == FOREVER_SANCTUM_OUTER)
    end
    if step.method == "portal" and from == "PORTAL_DALARAN_STORMWIND" and to == "PORTAL_STORMWIND_DALARAN" then
        return sanctum.ForeverPortalArrival()
    end
end
local SANCTUM_NODES = {
    STORMWIND_PORTAL_ROOM_LOWER = true,
    STORMWIND_PORTAL_ROOM_UPPER = true,
    STORMWIND_DARK_PORTAL_BL_NPC = true,
}
local MOVEMENT = { walk = true, fly = true, phaseswitch = true }
local TRANSPORT = { ship = true, zeppelin = true, tram = true, transition = true }

local function IsCombatLocked()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function CoordsMatch(aMap, ax, ay, bMap, bx, by, epsilon)
    if type(RouteSpecials.CoordsMatch) == "function" then
        return RouteSpecials.CoordsMatch(aMap, ax, ay, bMap, bx, by, epsilon or COORD_EPSILON)
    end
    return aMap == bMap and type(ax) == "number" and type(ay) == "number"
        and type(bx) == "number" and type(by) == "number"
        and math.abs(ax - bx) <= (epsilon or COORD_EPSILON)
        and math.abs(ay - by) <= (epsilon or COORD_EPSILON)
end

function backend.GetCompatibilityStatus()
    return Private.GetCompatibilityStatus()
end

function backend.GetReadiness()
    if not IsLoaded() then return "unavailable", "mapzeroth_not_loaded" end
    local addon = Addon()
    if type(addon) ~= "table" then return "unavailable", "mapzeroth_missing_addon" end
    local missing = MissingPlannerCapability(addon)
    if missing then return "unavailable", "mapzeroth_missing_" .. missing end
    if type(addon.World.generation) == "number" and addon.World.generation > 0 then return "ready" end
    if type(addon.World.Build) == "function" then return "waiting", "mapzeroth_world_initializing" end
    return "unavailable", "mapzeroth_missing_world_builder"
end

function backend.IsAvailable()
    return backend.GetReadiness() == "ready"
end

local observedWorlds = setmetatable({}, { __mode = "k" })
function backend.InstallReadinessHooks(notify)
    local addon = Addon()
    local world = addon and addon.World
    if not world or observedWorlds[world] or type(world.Build) ~= "function" then return end
    hooksecurefunc(world, "Build", notify)
    observedWorlds[world] = true
end

local function Accept(record, legs, reason)
    return RouteSpecials.CompletePlan(record, "mapzeroth", "success", legs, reason)
end

local function ReportFailure(record, reason)
    return RouteSpecials.CompletePlan(record, "mapzeroth", "failed", nil, reason)
end

local function BuildPlanningRequest(record, mapID, x, y, title)
    local request = { mapID = mapID, x = x, y = y, title = title }
    local intent = type(NS.ResolveInstanceRouteIntent) == "function"
        and NS.ResolveInstanceRouteIntent(mapID, x, y, title, record.target or record) or nil
    local entrance = type(intent) == "table" and intent.entrance or nil
    if type(intent) == "table" and type(entrance) == "table" and type(entrance.mapID) == "number"
        and type(entrance.x) == "number" and type(entrance.y) == "number"
    then
        request.mapID, request.x, request.y = entrance.mapID, entrance.x, entrance.y
        request.title = title or intent["instanceName"]
        request.instanceRouteIntent = intent
        request.reason = "mapzeroth_instance_entrance_plan"
    else
        request.reason = "mapzeroth_plan"
    end
    request.final = { mapID = mapID, x = x, y = y, title = title }
    local metadata = type(record.destination) == "table" and record.destination
        or type(record.target) == "table" and record.target or record
    request.finalMetadata = type(metadata) == "table" and metadata or nil
    return request
end

local function ResolvePoint(nodeID, fallback)
    local node = Private.ResolveNode(nodeID)
    return node or (type(fallback) == "table" and fallback or nil)
end

-- ============================================================
-- Translating route steps
-- ============================================================

local function StepEndpoints(step, result)
    local path = type(step.path) == "table" and step.path or nil
    local source = path and path[1] or ResolvePoint(step.fromID, result.start)
    local destination = path and path[#path] or ResolvePoint(step.nodeID, result.destination)
    return source, destination
end

local function IsSanctumNode(nodeID)
    return SANCTUM_NODES[nodeID] == true
        or (type(nodeID) == "string" and nodeID:match("^STORMWIND_.+_PORTAL$") ~= nil)
end

local function EnsureMageTowerEntry(legs)
    local node = Private.ResolveNode(MAGE_TOWER_NODE)
    local mapID, x, y
    if node then
        mapID, x, y = node.mapID, node.x, node.y
    elseif type(RouteSpecials.GetMageTowerEntryFallback) == "function" then
        mapID, x, y = RouteSpecials.GetMageTowerEntryFallback()
    end
    if type(RouteSpecials.EnsureMageTowerEntryBeforeWizardsSanctumLeg) == "function" then
        RouteSpecials.EnsureMageTowerEntryBeforeWizardsSanctumLeg(legs, "mapzeroth", mapID, x, y)
    end
end

local function MakeSpecialAction(step, activationCoords, previousStep)
    local source = step.source
    if type(source) ~= "table" then return nil end

    local itemID = tonumber(source.itemID)
    local requiresCharges = source.charges == true or nil
    if step.method == "equip" then
        if not itemID then return nil end
        return {
            semanticKind = "equip",
            executionType = "equip",
            itemID = itemID,
            name = step.text or step.name,
            destinationName = step.name,
            activationMode = "portable",
            sourceBackend = "mapzeroth",
            routeDependency = { kind = "item", id = itemID, requiresCharges = requiresCharges },
        }
    end
    local secureType, payload
    local spellID = tonumber(source.spellID)
    if itemID and source.toy == true then
        secureType, payload = "toy", itemID
    elseif itemID then
        secureType, payload = "item", itemID
    elseif spellID then
        secureType, payload = "spell", spellID
    end
    if not secureType then return nil end
    local dependencyKind = secureType == "spell" and "spell" or secureType == "toy" and "toy" or "item"
    local action = {
        semanticKind = step.method == "hearthstone" and "hearthstone" or "teleport",
        secureType = secureType,
        securePayload = payload,
        name = step.text or step.name,
        destinationName = step.name,
        activationMode = activationCoords and "location" or "portable",
        activationCoords = activationCoords,
        activationRadiusYards = 15,
        sourceBackend = "mapzeroth",
        routeDependency = { kind = dependencyKind, id = payload, requiresCharges = requiresCharges },
    }
    -- The native journey has already priced putting on this exact item.
    local equip = previousStep and previousStep.method == "equip" and previousStep.source
    if itemID and secureType == "item" and step.method == "teleport" and type(equip) == "table"
        and tonumber(equip.itemID) == itemID and Finite(equip.equipSeconds) and equip.equipSeconds > 0 then
        action.readCooldownEnd = function()
            if C_Item and C_Item.IsEquippedItem and C_Item.IsEquippedItem(itemID) then
                return NS.ReadTravelCooldownDeadline("item", itemID)
            end
        end
    end
    return action
end

local function TravelType(method, request, isEntrance)
    if isEntrance and request.instanceRouteIntent then return request.instanceRouteIntent.travelType end
    if method == "taxi" then return "taxi" end
    if method == "portal" then return "portal" end
    if method == "hearthstone" then return "hearth" end
    if method == "teleport" or method == "equip" then return method end
    if CLICK_TRAVEL[method] then return CLICK_TRAVEL[method] end
    if TRANSPORT[method] then return method end
    return "travel"
end

local function StepToLeg(step, result, request, crossing, previousStep)
    local method = step.method
    local clickTravel = CLICK_TRAVEL[method] ~= nil
    local transport = TRANSPORT[method] or clickTravel
    local sourcePoint, destinationPoint
    if transport then
        local path = step.path
        sourcePoint = path and path[1]
        destinationPoint = path and path[#path]
        if not sourcePoint or sourcePoint.id ~= step.fromID then sourcePoint = ResolvePoint(step.fromID, sourcePoint) end
        if not destinationPoint or destinationPoint.id ~= step.nodeID then
            destinationPoint = ResolvePoint(step.nodeID, destinationPoint)
        end
        if not sourcePoint or not destinationPoint or CoordsMatch(sourcePoint.mapID, sourcePoint.x, sourcePoint.y,
                destinationPoint.mapID, destinationPoint.x, destinationPoint.y, COORD_EPSILON) then
            return nil, "transport_endpoints"
        end
    else
        sourcePoint, destinationPoint = StepEndpoints(step, result)
    end
    local point = (method == "portal" or method == "taxi" or transport or method == "equip") and sourcePoint or
        destinationPoint
    if crossing or (method == "teleport" or method == "hearthstone") and sourcePoint then
        point = sourcePoint
    end
    if type(point) ~= "table" or type(point.mapID) ~= "number" or type(point.x) ~= "number" or type(point.y) ~= "number" then return nil end
    local activationCoords = sourcePoint and { mapID = sourcePoint.mapID, x = sourcePoint.x, y = sourcePoint.y } or nil
    if method == "teleport" or method == "hearthstone" or method == "equip" then activationCoords = nil end
    local isEntrance = request.instanceRouteIntent and destinationPoint
        and
        CoordsMatch(destinationPoint.mapID, destinationPoint.x, destinationPoint.y, request.mapID, request.x, request.y,
            0.025)
    local leg = {
        mapID = point.mapID,
        x = point.x,
        y = point.y,
        -- Click-to-travel uses portal progression, with a proven landing.
        -- Unlike a ferry, waiting at its source does not lock replanning.
        kind = clickTravel and "portal" or method,
        routeLegKind = "carrier",
        title = step.text or step.name or request.title,
        source = "mapzeroth",
        routeTravelType = TravelType(method, request, isEntrance),
        arrivalRadius = MOVEMENT[method] and MOVEMENT_ADVANCE_YARDS or 15,
        activationCoords = activationCoords,
        specialAction = MakeSpecialAction(step, activationCoords, previousStep),
        mapzerothNodeID = step.nodeID,
        mapzerothFromID = step.fromID,
    }
    if crossing then
        if method == "walk" then
            leg.kind, leg.arrivalRadius = "entrance", 15
            leg.title = crossing.title
        end
        RouteSpecials.Sanctum.SetCrossing(leg, crossing)
    end
    if method == "taxi" then
        leg.taxi = {
            sourceNodeID = type(step.fromID) == "string" and tonumber(step.fromID:match("^TAXI_(%d+)$")) or nil,
            nodeID = type(step.nodeID) == "string" and tonumber(step.nodeID:match("^TAXI_(%d+)$")) or nil,
            operator = "mapzeroth",
            final = false,
        }
    elseif transport then
        leg.transportDestination = destinationPoint
        leg.arrivalRadius = clickTravel and 15 or 55
    end
    return leg
end

local function AppendWalkingLegs(legs, step, endpoint, nextStep, target)
    local points = step.walking
    if step.ground then
        endpoint.activationCoords = nil
        endpoint.arrivalRadius = DESTINATION_ARRIVAL_YARDS
        if not step.resolved then
            endpoint.mapzerothGround = step.ground
            endpoint.routeGeometryKey = "pending_ground"
        end
    end
    local addon = Addon()
    local ok, named = Call(addon, "HasNodeName", step.nodeID)
    local approach = nextStep and nextStep.method ~= "walk"
    local first, last = step.path and step.path[1], step.path and step.path[#step.path]
    local crossing = first and last and type(first.mapID) == "number" and type(last.mapID) == "number"
        and first.mapID ~= last.mapID
    if step.mounted then endpoint.routeTravelType = "ride" end
    NS.Internal.RouteWalkingPresentation.Describe(endpoint, "path", endpoint,
        (ok and named or approach or crossing) and step.name or nil,
        (ok and named or approach or crossing) and step.text or nil, step.mounted)
    for _, leg in ipairs(NS.Internal.RouteWalking.BuildFixedLegs(points, endpoint, "mapzeroth",
        "Follow the path", target)) do legs[#legs + 1] = leg end
end

local function ApplyFinalMetadata(leg, request)
    local metadata = request.finalMetadata
    if type(metadata) ~= "table" then return end
    for _, key in ipairs({ "areaPoiID", "journalInstanceID", "guideProvider", "rawTitle", "sourceKind" }) do
        local value = metadata[key]
        if type(value) == "string" or type(value) == "number" or type(value) == "boolean" then leg[key] = value end
    end
end

-- PlaceAt can project a destination onto a city or neighboring zone. Only
-- the actual terminal movement to that placed node may represent both points.
local function IsProjectedDestination(leg, request, placed)
    local final = request.final
    if not leg or not placed or leg.mapID == final.mapID or leg.mapID ~= placed.mapID
        or placed.id == nil or leg.mapzerothNodeID ~= placed.id
        or (leg.kind ~= "walk" and leg.kind ~= "fly")
        or leg.arrivalGate or leg.sanctumCrossing or leg.specialAction or request.instanceRouteIntent
        or (request.finalMetadata and request.finalMetadata.navigationHeight ~= nil)
        or not RouteSpecials.SameWalkingEndpoint(leg, placed) then
        return false
    end
    local mapType = Enum and Enum.UIMapType and Enum.UIMapType.Zone
    if not mapType or not C_Map or not C_Map.GetMapInfo or not C_Map.GetMapInfoAtPosition then return false end
    local parent = C_Map.GetMapInfo(final.mapID)
    if not parent or parent.mapType ~= mapType then return false end
    local child = C_Map.GetMapInfoAtPosition(final.mapID, final.x, final.y)
    local city = child and child.mapType == mapType and child.mapID == placed.mapID
    local zone = not city and NS.ResolveMapClickDestination
        and NS.ResolveMapClickDestination(final.mapID, final.x, final.y)
    return (city or zone == placed.mapID) and RouteSpecials.SameWalkingEndpoint(leg, final, nil, nil, true)
end

local function AppendExactDestination(legs, request, placed)
    local final, last = request.final, legs[#legs]
    local sameEndpoint = type(last) == "table" and not last.sanctumCrossing and not last.transportDestination
        and (last.kind == "walk"
            and RouteSpecials.SameWalkingEndpoint(last, final)
            or last.kind ~= "walk" and CoordsMatch(last.mapID, last.x, last.y, final.mapID, final.x, final.y, COORD_EPSILON))
    local projected = not sameEndpoint and IsProjectedDestination(last, request, placed)
    if sameEndpoint or projected then
        last.routeLegKind = "destination"
        last.title = final.title or last.title
        if MOVEMENT[last.kind] then
            last.routeTravelType = nil
            if projected or last.kind == "walk" then last.mapID, last.x, last.y = final.mapID, final.x, final.y end
            if projected then last.arrivalRadius = DESTINATION_ARRIVAL_YARDS end
        end
        ApplyFinalMetadata(last, request)
        return
    end
    local leg = RouteSpecials.MakeDestinationLeg("mapzeroth", final.mapID, final.x, final.y, final.title or request
        .title)
    leg.routeTravelType = request.instanceRouteIntent and request.instanceRouteIntent.travelType or nil
    leg.arrivalRadius = DESTINATION_ARRIVAL_YARDS
    ApplyFinalMetadata(leg, request)
    legs[#legs + 1] = leg
end

local function MarkFinalTaxiLegs(legs)
    for index = 1, #legs do
        local taxi = legs[index].taxi
        if taxi and (not legs[index + 1] or not legs[index + 1].taxi) then taxi.final = true end
    end
end


local function PublishPlan(record, request, result)
    local legs, sanctumQueued = {}, false
    local forever = NS.IsWoWForever and NS.IsWoWForever()
    local needsSanctumEntry = not forever and not result.ghost
        and type(RouteSpecials.PlayerNeedsWizardsSanctumEntry) == "function"
        and RouteSpecials.PlayerNeedsWizardsSanctumEntry(result.start) or false
    for index = 1, #result.steps do
        local step = result.steps[index]
        local sanctum = not forever and (IsSanctumNode(step.nodeID) or IsSanctumNode(step.fromID))
        local crossing = forever and not result.ghost and ForeverSanctumCrossing(step) or nil
        if sanctum and needsSanctumEntry and not sanctumQueued then
            EnsureMageTowerEntry(legs); sanctumQueued = true
        end
        local leg, failure = StepToLeg(step, result, request, crossing, result.steps[index - 1])
        if failure then return ReportFailure(record, "mapzeroth_" .. failure .. "_fallback") end
        if leg then
            if not result.ghost and sanctum and type(RouteSpecials.MakeWizardsSanctumArrivalGate) == "function" then
                leg.arrivalGate = RouteSpecials.MakeWizardsSanctumArrivalGate()
            end
            if step.method == "walk" and not crossing then
                AppendWalkingLegs(legs, step, leg, result.steps[index + 1], record.target)
            else
                legs[#legs + 1] = leg
            end
        end
    end
    if #legs == 0 then return ReportFailure(record, "mapzeroth_invalid_steps_fallback") end
    AppendExactDestination(legs, request, result.destination)
    MarkFinalTaxiLegs(legs)
    record.backend = "mapzeroth"
    record._mapzerothRouteMode = result.routeMode
    local accepted = Accept(record, legs, request.reason)
    if accepted then record._routeBackendStateFingerprint = result.stateFingerprint end
    return accepted
end

-- ============================================================
-- Planning and walking progress
-- ============================================================

local function FinishWalk(step, points, reason)
    if not points then
        Private.walkCounters.failed = Private.walkCounters.failed + 1
        if reason ~= "off_mesh" and reason ~= "no_data" then return false end
        -- Missing coverage is different from a known obstruction. Keep
        -- the ordered graph anchors when the mesh cannot answer.
        local section = step.ground
        points = CopyWalkingPoints(Addon(), section.path, section.maps)
    end
    if points then
        Private.walkCounters.expanded = Private.walkCounters.expanded + 1
        Private.walkCounters.points = Private.walkCounters.points + #points
    end
    step.walking, step.resolved = points, true
    return true
end

local function PlanRoute(record, mapID, x, y, title, job)
    if type(record) ~= "table" or type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return false end
    local status = backend.GetCompatibilityStatus()
    if not status.compatible then
        return ReportFailure(record, "mapzeroth_incompatible_fallback")
    end
    if job and IsCombatLocked() then
        return RouteSpecials.CompletePlan(record, "mapzeroth", "deferred", nil, "combat")
    end
    if job and job.optionRevision ~= routeRevision then
        if job.optionRevision ~= nil and not job.restarted then
            job.restarted, job.passes, job.loadPasses, job.drawLoadPasses = true, 0, 0, 0
        end
        job.optionRevision = routeRevision
    end
    local request = BuildPlanningRequest(record, mapID, x, y, title)
    request.job = job
    local ok, result, failure = Private.PlanRoute(request)
    if ok == "pending" then return "pending" end
    if not ok or type(result) ~= "table" then
        local code = type(failure) == "table" and failure.code or "planner"
        if code == "no_path" and IsCombatLocked() then
            return RouteSpecials.CompletePlan(record, "mapzeroth", "deferred", nil, "combat")
        end
        return ReportFailure(record, "mapzeroth_" .. tostring(code) .. "_fallback")
    end
    local steps = result.steps
    local last = steps[#steps]
    if last.ground and not request.instanceRouteIntent and last.nodeID == result.destination.id then
        local height, continent = RouteSpecials.GetNavigationHeight(record)
        if continent == last.ground.to.c then last.ground.height = height end
    end
    local first = steps[1]
    local function Restart(reason)
        if not job or job.restarted then return ReportFailure(record, reason) end
        job.restarted, job.passes, job.loadPasses, job.drawLoadPasses = true, 0, 0, 0
        return job.retry()
    end
    local function Publish()
        local addon = Addon()
        if addon ~= result.runtime or addon.World.generation ~= result.worldGeneration then
            return ReportFailure(record, "mapzeroth_world_changed")
        end
        local state, allowed = ClickTravelState(addon)
        if state ~= result.clickTravelState or not allowed then
            return Restart("mapzeroth_transport_requirements_changed")
        end
        for _, step in ipairs(steps) do
            if CLICK_TRAVEL[step.method] and not allowed[ClickTravelKey(step.method, step.fromID, step.nodeID)] then
                return Restart("mapzeroth_transport_requirements_changed")
            end
        end
        return PublishPlan(record, request, result)
    end
    if not job or not first.ground then return Publish() end
    local revision = routeRevision
    job.drawCurrent = function()
        local addon = Addon()
        return revision == routeRevision and addon == result.runtime and addon.World.generation == result
            .worldGeneration
            and Ground.Active(addon) == job.nav
    end
    Ground.Draw(job, Addon(), first.ground, result.context, function(points, reason)
        if IsCombatLocked() then
            return RouteSpecials.CompletePlan(record, "mapzeroth", "deferred", nil, "combat")
        end
        local addon = Addon()
        if addon ~= result.runtime or addon.World.generation ~= result.worldGeneration then
            return ReportFailure(record, "mapzeroth_world_changed")
        end
        if revision ~= routeRevision or Ground.Moved(addon, first.ground, result.start) then
            return Restart("mapzeroth_origin_changed")
        end
        if not FinishWalk(first, points, reason) then return ReportFailure(record, "mapzeroth_" .. reason .. "_fallback") end
        return Publish()
    end)
    return "pending"
end

function backend.BeginPlan(attempt)
    local nav = Ground.Active(Addon())
    local job
    if nav then
        job = { nav = nav }
        attempt.groundJob = job
        job.current = function()
            if attempt:IsCurrent() then return true end
            -- The coordinator also retires a superseded geometry attempt.
            attempt:Complete({ status = "failed", reason = "geometry_obsolete" })
            return false
        end
        job.failed = function(reason)
            if NS.Debug then NS.Debug("Mapzeroth ground query failed", reason) end
            return ReportFailure(attempt.record, "mapzeroth_ground_fallback")
        end
        job.retry = function()
            return PlanRoute(attempt.record, attempt.mapID, attempt.x, attempt.y, attempt.title, job)
        end
    end
    return PlanRoute(attempt.record, attempt.mapID, attempt.x, attempt.y, attempt.title, job)
end

function backend.CancelPlan(attempt)
    if attempt.groundJob then
        Ground.Cancel(attempt.groundJob); attempt.groundJob = nil
    end
end

local function ReleaseWalk(record)
    local state = walkingStates[record]
    if state and state.job then Ground.Cancel(state.job) end
    Walking.CancelRecovery(state)
    walkingStates[record] = nil
end

function backend.AdoptPlan(attempt, owner)
    ReleaseWalk(owner)
    owner._routeBackendStateFingerprint = attempt.record._routeBackendStateFingerprint
    owner._mapzerothRouteMode = attempt.record._mapzerothRouteMode
end

function backend.ReleasePlan(record)
    ReleaseWalk(record)
end

function backend.WantsNavigationProgress(record)
    local leg = record.currentLeg
    return record.backend == "mapzeroth" and leg and (leg.fixedWalkingGeometry or leg.mapzerothGround ~= nil)
end

function backend.CanRetainOutdoorWalk(record)
    local walk = record.currentLeg and record.currentLeg.walking
    return walk and walk.to.ground == true
end

function backend.ReadNavigationProgress(record)
    local ok, map, x, y = pcall(NS.GetPlayerMapPosition)
    if not ok then return end
    local leg = record and record.currentLeg
    local point = leg and leg.walking and leg.walking.to
    if point and point.ground then return map, x, y, Ground.Height(point.c) end
    return map, x, y
end

function backend.CanAdvanceLeg(record, leg)
    if leg.mapzerothGround then return false end
    local walk = leg.walking
    if not walk or not walk.to.ground then return true end
    local state = walkingStates[record]
    local z
    if state and state.leg == leg then z = state.z else z = Ground.Height(walk.to.c) end
    return Ground.CanAdvance(walk, z)
end

function backend.CanFlyWalkingSection(record, group)
    local proof = group.airborne
    if not proof or IsCombatLocked() then return false end
    local addon = Addon()
    local startOK, start = Call(addon, "GetPlayerStart")
    if not startOK or type(start) ~= "table" or Scalar(start.mapID) ~= proof.mapID then return false end
    local containerOK, container = Call(addon.World, "GetContainerForMap", proof.mapID)
    if not containerOK or type(container) ~= "table" or Scalar(container.path) ~= proof.container then return false end
    local flyOK, fly = Call(addon.World, "GetFlag", container, "fly")
    local indoorOK, indoor = Call(addon.World, "GetFlag", container, "indoor")
    local phaseOK, phase = Call(addon.World, "GetPhase", container)
    return flyOK and Scalar(fly) == true and indoorOK and Scalar(indoor) == false and phaseOK and phase == nil
end

function backend.StopNavigationProgress(record, generation)
    local s = walkingStates[record]
    if s and (s.generation == nil or s.generation == generation) then
        ReleaseWalk(record)
    end
end

-- ============================================================
-- Walks after a transport or a required crossing
-- ============================================================

-- Do not load a future continent or replace the itinerary while travelling.
-- Refine just the active edge from the actual landing, keeping the rest.
local function RefineWalk(record, leg, state)
    if state.job or record._corePlanning or UnitOnTaxi and UnitOnTaxi("player") then return end
    local generation, revision = record._routeAcceptedPlanGeneration, routeRevision
    local addon = Addon()
    local worldGeneration = addon and addon.World and addon.World.generation
    local job = { nav = Ground.Active(addon) }
    state.job = job
    job.drawCurrent = function()
        return revision == routeRevision and addon == Addon() and addon.World.generation == worldGeneration
            and Ground.Active(addon) == job.nav
    end
    local function Current()
        return walkingStates[record] == state and state.job == job and record.currentLeg == leg
            and record._routeAcceptedPlanGeneration == generation and NS.IsActiveRouteRecord(record, false)
    end
    local function Replan()
        if not Current() then return end
        state.job = nil
        NS.ScheduleActiveRouteRefresh("mapzeroth_ground_changed")
    end
    job.current, job.failed = Current, Replan
    local function Start()
        local section = job.nav and Ground.FromPlayer(addon, leg.mapzerothGround)
        local ctx = section and BuildContext(addon)
        if not ctx then return Replan() end
        Ground.Draw(job, addon, section, ctx, function(points, reason)
            if IsCombatLocked() or NS.Internal.RouteProgress.IsBlocked(record)
                or UnitOnTaxi and UnitOnTaxi("player") then
                state.job = nil
                NS.RequestRouteNavigationProgress(record, "mapzeroth_ground_resume")
                return
            end
            if addon ~= Addon() or addon.World.generation ~= worldGeneration or Ground.Active(addon) ~= job.nav
                or revision ~= routeRevision or Ground.Moved(addon, section) then
                return Replan()
            end
            local step = { ground = section }
            if not FinishWalk(step, points, reason) then return Replan() end
            local endpoint = {}
            for key, value in pairs(leg) do endpoint[key] = value end
            endpoint.mapzerothGround, endpoint.routeGeometryKey = nil, nil
            if endpoint.walkingDescription then
                local d = endpoint.walkingDescription
                NS.Internal.RouteWalkingPresentation.Describe(endpoint, d.mode, endpoint, d.name, d.instruction,
                    d.mounted)
            end
            local replacements = Walking.BuildFixedLegs(step.walking, endpoint, "mapzeroth", "Follow the path",
                record.target)
            if not NS.ReplaceActiveRouteLegs(record, leg, generation, replacements) then return Replan() end
            state.job = nil
            NS.RecomputeCarrier()
        end)
    end
    if not pcall(Start) then Replan() end
end

function backend.PollNavigationLeg(record, sampled, map, x, y, z, observedAt)
    local leg = record and record.currentLeg
    local walk = leg and leg.walking
    local state = walkingStates[record]
    if not (walk or leg and leg.mapzerothGround) or IsCombatLocked() or NS.State.routing.specialActionCasting
        or NS.IsRouteEquipmentTransactionActive and NS.IsRouteEquipmentTransactionActive()
        or not NS.IsActiveRouteRecord(record, false) then
        if state then state.progressAt, state.offPathAt, state.lastRejection = nil, nil, "no_eligible_segment" end
        return false
    end
    if not sampled then map, x, y, z = backend.ReadNavigationProgress(record) end
    if not state then
        state = {}; walkingStates[record] = state
    end
    if state.job and (state.job.cancelled or state.leg ~= leg or state.generation ~= record._routeAcceptedPlanGeneration) then
        Ground.Cancel(state.job)
        state.job = nil
    end
    if state.leg ~= leg or state.generation ~= record._routeAcceptedPlanGeneration then state.offPathAt = nil end
    state.leg, state.generation, state.z = leg, record._routeAcceptedPlanGeneration, z
    if leg.mapzerothGround then
        RefineWalk(record, leg, state)
        return false
    end
    if not map or not x or not y then
        state.progressAt, state.offPathAt = nil, nil; return false
    end
    local ok, c, wx, wy = pcall(NS.GetWorldPositionFromMapCoords, map, x, y)
    if not ok or c ~= walk.to.c or not Finite(wx) or not Finite(wy) then
        state.progressAt, state.offPathAt = nil, nil; return false
    end
    local nextLeg = record.legs[(record.currentLegIndex or 1) + 1]
    local nextWalk = nextLeg and nextLeg.walking
    if walk.to.transition and Ground.PassedExit(state, record, walk, wx, wy, z) then
        return NS.AdvanceActiveRouteLeg(record, leg, state.generation, "mapzeroth_" .. walk.to.transition .. "_exit")
    end
    if not walk.required and nextWalk and nextWalk.group == walk.group and not nextLeg.specialAction
        and Walking.Progress(state, record, c, wx, wy, z, observedAt) then
        return true
    end
    local nav = walk.to.ground and Ground.Active(Addon())
    local radius = nav and Finite(nav.OFF_LINE) and nav.OFF_LINE > 0 and nav.OFF_LINE or 60
    local reason = Walking.Deviation(walk, c, wx, wy, z, radius)
    if nav and reason == "off_path" and Walking.Deviation(walk, c, wx, wy, z, math.huge) == "wrong_floor" then
        reason = "wrong_floor"
    end
    if not reason then
        state.offPathAt = nil
        Walking.CancelRecovery(state); return false
    end
    local earliestAt
    local policy = nav and GROUND_RECOVERY or WALK_RECOVERY
    if nav and reason == "off_path" then
        state.offPathAt = state.offPathAt or GetTime()
        earliestAt = state.offPathAt + 1.5
        if record._mapzerothLastGroundRecoveryAt then
            earliestAt = math.max(earliestAt, record._mapzerothLastGroundRecoveryAt + policy.interval)
        end
    else
        state.offPathAt = nil
    end
    local ticket = Walking.BeginRecovery(state, record, c, wx, wy, z, policy, reason, earliestAt)
    if ticket then
        ticket.cancel = function() NS.CancelRouteGeometryRefresh(record, ticket) end
        local started = NS.RequestRouteGeometryRefresh(record, ticket, function(success, failure)
            Walking.CompleteRecovery(state, ticket, success, failure)
        end, function()
            local m, px, py, pz = backend.ReadNavigationProgress(record)
            if not m or not px or not py then return false end
            local valid, cc, xx, yy = pcall(NS.GetWorldPositionFromMapCoords, m, px, py)
            return valid and Walking.OriginMatches(ticket, cc, xx, yy, pz, 25)
        end)
        if started and nav then record._mapzerothLastGroundRecoveryAt = GetTime() end
        if not started then Walking.CompleteRecovery(state, ticket, false, "planner_busy") end
    end
    return false
end

function backend.Clear(record, reason)
    if type(record) ~= "table" then return end
    ReleaseWalk(record)
    record._mapzerothLastGroundRecoveryAt = nil
    NS.ClearAcceptedRoutePlan(record, reason or "mapzeroth_clear")
end

function backend.GetWalkingDiagnostics()
    local c = Private.walkCounters
    local record = NS.GetActiveAuthorityRecord and NS.GetActiveAuthorityRecord()
    local leg = record and record.currentLeg
    local s = record and walkingStates[record]
    local distance = leg and NS.GetPlayerWaypointDistance and NS.GetPlayerWaypointDistance(leg.mapID, leg.x, leg.y)
    local addon = Addon()
    local routeMode = WalkMode(addon)
    return string.format(
            "walking=%s crossing=%s expanded=%d points=%d failed=%d leg=%s radius=%s required=%s distance=%s lastMoveAge=%s advance=%s rejected=%s mode=%s acceptedMode=%s caughtUp=%s movementLimit=%s",
            leg and leg.mapzerothGround and "pending" or leg and leg.walking and leg.walking.to.ground and "mesh" or
            "graph",
            tostring(leg and leg.walking and (leg.walking.to.transition or leg.walking.to.departure)),
            c.expanded, c.points, c.failed, tostring(record and record.currentLegIndex),
            tostring(leg and leg.arrivalRadius),
            tostring(leg and leg.walking and leg.walking.required), tostring(distance),
            tostring(s and s.progressAt and GetTime() - s.progressAt), tostring(record and record._coreLastAdvanceReason),
            tostring(Walking.ProgressReason(record, s)), tostring(routeMode),
            tostring(record and record._mapzerothRouteMode),
            tostring(s and s.lastAdvanced), tostring(s and s.movementAllowance)) .. " recovery="
        .. tostring(s and s.walkRecovery and s.walkRecovery.reason) .. " " .. Ground.GetDiagnostics()
end

local function ValidateState()
    if IsCombatLocked() then return false, "combat" end
    if type(NS.IsRouteEquipmentTransactionActive) == "function" and NS.IsRouteEquipmentTransactionActive() then
        return false, "equipment transaction"
    end
    return Private.SnapshotState()
end

function backend.OnPlanInvalidated(reason)
    if type(NS.RequestRouteBackendStateValidation) ~= "function" then return false end
    local requestClass = (reason == "SPELL_UPDATE_COOLDOWN" or reason == "BAG_UPDATE_COOLDOWN") and "cooldown" or
        "structural"
    return NS.RequestRouteBackendStateValidation("mapzeroth", reason or "mapzeroth_invalidated", requestClass)
end

local wasGhost = false

local function IsGhost()
    return UnitIsGhost and UnitIsGhost("player") and true or false
end

function backend.OnLifeStateChanged()
    local ghost = IsGhost()
    if wasGhost == ghost then return end
    wasGhost = ghost
    routeRevision = routeRevision + 1
    backend.OnPlanInvalidated("mapzeroth_ghost_changed")
end

local nativeAddon
local ownsNativeNavigation = false
local ownershipGeneration = 0
local installedGuards = setmetatable({}, { __mode = "k" })

-- ============================================================
-- Native navigation ownership
-- ============================================================

local function NativeMayResume(addon, generation)
    return nativeAddon == addon and not ownsNativeNavigation and generation == ownershipGeneration
end

-- Quick Search rows may represent several entrances or inns. Price just the
-- row's candidates before AWP plans and owns the trip to the chosen point.
local function ResolveSearchEntry(addon, entry, job)
    if type(entry) ~= "table" or entry.hostile or type(entry.name) ~= "string" or entry.name == "" then return end
    local nodeIDs = type(entry.nodeIDs) == "table" and entry.nodeIDs or { entry.nodeID }
    local points, ids = {}, {}
    for _, id in ipairs(nodeIDs) do
        local ok, node = Call(addon.World, "GetNode", id)
        local point = ok and CopyPoint(node)
        if point and point.mapID > 0 and point.mapID < math.huge and point.mapID % 1 == 0 and not ids[id] then
            point.id = id
            points[#points + 1], ids[id] = point, true
        end
    end
    if #points == 0 then return end
    if #nodeIDs == 1 then return points[1] end

    local startOK, start = Call(addon, "GetPlayerStart")
    local ctx = startOK and start and BuildContext(addon)
    if not ctx then return end
    if IsCombatLocked() then
        ctx.cooldownRemaining, ctx.itemCooldownRemaining = UnavailableCooldown, UnavailableCooldown
    end
    local built, session = Call(addon.Journey, "Build", ctx, start)
    if not built or not session then return end
    if job and Ground.WaitForPrices(job) then return end
    local priced, costs = Call(addon.Journey, "CostsTo", session, ids)
    if not priced or type(costs) ~= "table" then return end
    local best, bestCost
    for _, point in ipairs(points) do
        local cost = costs[point.id]
        if Finite(cost) and cost >= 0 and (not bestCost or cost < bestCost) then best, bestCost = point, cost end
    end
    return best
end

local function Pack(...) return { n = select("#", ...), ... } end

local function QuestFollowSuppressed()
    return (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (NS.IsInternalSuperTrackMutation and NS.IsInternalSuperTrackMutation())
end

local function RunQuestPrompt(guard, mode, callback, ...)
    local previous = guard.questPickMode
    if previous == mode then return callback(...) end
    guard.questPickMode = mode
    local ok, result = pcall(callback, ...)
    guard.questPickMode = previous
    if not ok then error(result, 0) end
    return result
end

local function IsNewNativeHandIn(following)
    if not following or not C_SuperTrack or not C_SuperTrack.GetSuperTrackedQuestID
        or not C_QuestLog or not C_QuestLog.IsQuestFlaggedCompleted then
        return false
    end
    local questID = C_SuperTrack.GetSuperTrackedQuestID()
    return questID and questID ~= 0 and questID ~= following.questID
        and C_QuestLog.IsQuestFlaggedCompleted(following.questID)
end

local function InstallQuestPromptGuards(addon, guard)
    local prompt = addon.WaypointPrompt
    local questChanged, questSpotChanged, pickQuest = prompt.OnQuestChanged, prompt.OnQuestSpotChanged, prompt.PickQuest
    prompt.PickQuest = function(self, questID, mode, ...)
        local pickMode = guard.questPickMode or mode
        if pickMode ~= "off" then return pickQuest(self, questID, pickMode, ...) end
    end
    prompt.OnQuestChanged = function(self, ...)
        local mode
        if ownsNativeNavigation and QuestFollowSuppressed() then
            mode = "off"
        elseif guard.oldHandInAt then
            local following, _, handedInAt = self:Following()
            if handedInAt == guard.oldHandInAt and not IsNewNativeHandIn(following) then
                mode = addon.Options:Get("autoQuestRoute")
            end
        end
        local result = RunQuestPrompt(guard, mode, questChanged, self, ...)
        if guard.oldHandInAt and select(3, self:Following()) ~= guard.oldHandInAt then guard.oldHandInAt = nil end
        return result
    end
    prompt.OnQuestSpotChanged = function(self, ...)
        local following, waiting = self:Following()
        local stale = waiting and waiting == guard.oldWaiting
        -- Mapzeroth can still resolve a fresh selection while AWP owns the
        -- route. Its earlier native trip and deferred picks have expired.
        if ownsNativeNavigation and (following or not waiting or stale) then return end
        if stale and not following then return end
        return RunQuestPrompt(guard, stale and "off" or nil, questSpotChanged, self, ...)
    end
end

local function InstallNativeNavigationGuards(addon)
    if installedGuards[addon] then return true end
    local missing = MissingCapability(addon, NAVIGATION_REQUIRED)
    if missing then return false, missing end
    local guard = {}
    installedGuards[addon] = guard
    local panel, prompt, navigator = addon.Panel, addon.WaypointPrompt, addon.Navigator
    local startRoute, nativeFollow = panel.StartRoute, panel.RouteToQuest
    panel.StartRoute = function(...)
        if ownsNativeNavigation then
            NS.Msg("AWP routing is active. Turn it off to start a trip in Mapzeroth's navigator.")
            return
        end
        return startRoute(...)
    end
    panel.RouteToQuest = function(self, questID, ...)
        if not ownsNativeNavigation then return nativeFollow(self, questID, ...) end
        return NS.Internal.BlizzardTakeovers.RouteFollowedQuest(questID, "mapzeroth")
    end
    local routeToEntry = panel.RouteToEntry
    panel.RouteToEntry = function(self, entry, ...)
        if not ownsNativeNavigation then return routeToEntry(self, entry, ...) end
        local search = NS.Internal.ServiceSearch
        search.Cancel()
        local revision, generation = search.Revision(), ownershipGeneration
        local function Publish(point)
            if not ownsNativeNavigation or generation ~= ownershipGeneration or search.Revision() ~= revision then
                return false
            end
            if not point then
                NS.Msg("Could not find a usable destination for that Mapzeroth search result.")
                return false
            end
            point.title = entry.name
            point.meta = { sourceAddon = "Mapzeroth" }
            return search.Publish(point, "mapzeroth")
        end
        local function Lookup(job)
            if search.Revision() == revision and generation == ownershipGeneration then
                return ResolveSearchEntry(addon, entry, job)
            end
        end
        local point = Ground.Search(addon, Lookup, Publish)
        return point == "pending" or Publish(point)
    end

    local waypointChanged = prompt.OnWaypointChanged
    prompt.OnWaypointChanged = function(...)
        if ownsNativeNavigation then return end
        return waypointChanged(...)
    end
    InstallQuestPromptGuards(addon, guard)
    local showQuest, answer = prompt.ShowQuest, prompt.Answer
    local offeredQuestID
    prompt.ShowQuest = function(self, quest, ...)
        if ownsNativeNavigation and (QuestFollowSuppressed()
                or NS.Internal.BlizzardTakeovers.IsQuestRouteCurrent(quest.questID, "mapzeroth")) then
            return
        end
        offeredQuestID = quest.questID
        return showQuest(self, quest, ...)
    end
    prompt.Answer = function(self, choice, ...)
        if ownsNativeNavigation and choice == "route" and self:IsQuestShown() then
            local questID = offeredQuestID
            offeredQuestID = nil
            self:Hide()
            return NS.Internal.BlizzardTakeovers.RouteFollowedQuest(questID, "mapzeroth", true)
        end
        return answer(self, choice, ...)
    end

    local nativeLead = addon.Corpse.Lead
    addon.Corpse.Lead = function(self, with, ...)
        if not ownsNativeNavigation then return nativeLead(self, with, ...) end
        if not IsGhost() or (IsInInstance and IsInInstance()) then return false end
        local target = addon:GetCorpseTarget()
        if not target then return false end
        local title = addon.L and addon.L.PICK_CORPSE or CORPSE or "Corpse"
        return NS.RequestCorpseRoute(target.mapID, target.x, target.y, title, "Mapzeroth",
            with == "tomtom" and "direct" or "mapzeroth")
    end
    local routeToQuest = addon.QuestArrow.Route
    addon.QuestArrow.Route = function(questID, ...)
        if not ownsNativeNavigation then return routeToQuest(questID, ...) end
        return NS.Internal.BlizzardTakeovers.RouteQuestExplicitly(questID, "mapzeroth")
    end

    -- Resume can outlive the native corpse trip. Protect its completion,
    -- before the native callback starts navigation or commits UI changes.
    -- Other MultiRoute jobs (including previews) retain their own lifecycle.
    local run, resume = addon.MultiRoute.Run, navigator.Resume
    addon.MultiRoute.Run = function(self, work, done, ...)
        local generation = guard.resumeGeneration
        if generation == nil then return run(self, work, done, ...) end
        return run(self, work, function(...)
            if NativeMayResume(addon, generation) then return done(...) end
        end, ...)
    end
    navigator.Resume = function(self, ...)
        if not NativeMayResume(addon, ownershipGeneration) then return false end
        local previous = guard.resumeGeneration
        guard.resumeGeneration = ownershipGeneration
        local result = Pack(pcall(resume, self, ...))
        guard.resumeGeneration = previous
        if not result[1] then error(result[2], 0) end
        return unpack(result, 2, result.n)
    end
    return true
end

function backend.RefreshNativeNavigationOwnership()
    local addon = Addon()
    if type(addon) ~= "table" then
        if nativeAddon ~= nil then
            ownershipGeneration = ownershipGeneration + 1
            nativeAddon, ownsNativeNavigation = nil, false
        end
        return
    end
    local enabled = NS.IsRoutingEnabled()
    if nativeAddon ~= addon then
        ownershipGeneration = ownershipGeneration + 1
        nativeAddon, ownsNativeNavigation = addon, false
    end
    local installed, missing = InstallNativeNavigationGuards(addon)
    if not installed then
        local reason = "Mapzeroth's current navigation contract is missing " .. missing .. ". Update Mapzeroth."
        if backend._nativeContractError ~= reason then NS.Msg(reason) end
        backend._nativeContractError = reason
        return false, reason
    end
    backend._nativeContractError = nil
    if ownsNativeNavigation == enabled then return true end
    ownershipGeneration = ownershipGeneration + 1
    ownsNativeNavigation = enabled
    -- OnTripStarted clears the followed trip. The prompt keeps its pending
    -- pick and hand-in window separately, so retire those at this boundary.
    local guard = installedGuards[addon]
    local _, waiting, handedInAt = addon.WaypointPrompt:Following()
    guard.oldWaiting, guard.oldHandInAt = waiting, handedInAt
    if enabled then
        Call(addon.WaypointPrompt, "Hide")
        local ok, active = Call(addon.Navigation, "IsActive")
        if ok and active then Call(addon.Navigator, "Stop") end
        -- An arrived trip has no replan target for Stop to report. Clear its
        -- remembered quest even if there was no active navigator to stop.
        Call(addon.WaypointPrompt, "OnTripStarted", nil)
    else
        local ok, questShown = Call(addon.WaypointPrompt, "IsQuestShown")
        if ok and questShown then Call(addon.WaypointPrompt, "Hide") end
        Call(addon.WaypointPrompt, "Settle")
    end
    return true
end

local function OnRouteOptionChanged(key)
    routeRevision = routeRevision + 1
    backend.OnPlanInvalidated("MAPZEROTH_OPTION_" .. key)
end

local EVENTS = {
    "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_EQUIPMENT_CHANGED", "SPELLS_CHANGED",
    "NEW_TOY_ADDED", "HEARTHSTONE_BOUND", "TAXIMAP_OPENED", "TAXIMAP_CLOSED",
    "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "SKILL_LINES_CHANGED", "UPDATE_FACTION",
    "PLAYER_MONEY", "CALENDAR_UPDATE_EVENT_LIST",
    "ZONE_CHANGED_NEW_AREA", "SPELL_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED",
}

function backend.Initialize()
    if backend._eventFrame then return end
    wasGhost = IsGhost()
    if type(NS.RegisterRouteBackendStateValidator) == "function" then
        NS.RegisterRouteBackendStateValidator("mapzeroth", ValidateState, NS.ProbeRouteTravelDependency)
    end
    local frame = CreateFrame("Frame")
    backend._eventFrame = frame
    for index = 1, #EVENTS do pcall(frame.RegisterEvent, frame, EVENTS[index]) end
    local observeMount, mountRoute
    if NS.IsWoWForever and NS.IsWoWForever() and NS.Internal.Scheduling then
        observeMount = NS.Internal.Scheduling.CreateCoalescer(function()
            local record = NS.GetActiveAuthorityRecord()
            local observed = mountRoute
            mountRoute = nil
            if record and record == observed and record.backend == "mapzeroth"
                and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) then
                backend.OnPlanInvalidated("mapzeroth_riding_changed")
            end
        end, 1)
        frame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    end
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", function(_, event, _, _, spellID)
        if event == "PLAYER_REGEN_ENABLED" then return end
        if event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
            local record = NS.GetActiveAuthorityRecord()
            if observeMount and record and record.backend == "mapzeroth" and IsMounted
                and IsMounted() and not (UnitOnTaxi and UnitOnTaxi("player")) then
                mountRoute = record
                observeMount:Request()
            end
            return
        end
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if Private.IsMakeCampSpell(spellID) then backend.OnPlanInvalidated("mapzeroth_camp_changed") end
            return
        end
        backend.OnPlanInvalidated(event)
    end)
    backend.RefreshNativeNavigationOwnership()
    Private.RegisterOptionsCallback(OnRouteOptionChanged)
end
