-- ============================================================
-- Flight time sources
-- ============================================================
--
-- Looks up recorded or estimated taxi times for destinations in the current
-- flight window. Reuse both recorded times and misses while the taxi-window
-- snapshot is current. A new snapshot clears those lookups.

local NS = _G.AzerothWaypointNS
local state = NS.State
local TaxiWindow = NS.Internal.TaxiWindow

state.flightMapTimes = state.flightMapTimes or {}

local times = state.flightMapTimes
local isForever = NS.IsWoWForever()
local ADVENTURE_LEGACY_TREE_ID = 1188
local FREQUENT_FLIER_NODE_ID = 110300

local function PositiveNumber(value)
    if type(value) == "number" and not (issecretvalue and issecretvalue(value))
        and value > 0 and value < math.huge then
        return value
    end
end

local function GetInFlight()
    local addon = rawget(_G, "InFlight")
    if type(addon) ~= "table" or type(addon.db) ~= "table" or type(addon.db.global) ~= "table" then
        return nil
    end
    return addon
end

local function GetPlayerFaction()
    if type(UnitFactionGroup) ~= "function" then
        return nil
    end
    local faction = UnitFactionGroup("player")
    if issecretvalue and issecretvalue(faction) or canaccessvalue and not canaccessvalue(faction) then return nil end
    if faction == "Alliance" or faction == "Horde" then
        return faction
    end
    return nil
end

local function ReadIndexed(tableValue, key)
    if type(tableValue) ~= "table" then
        return nil
    end
    return tableValue[key] or tableValue[tostring(key)]
end

local function GetDestinationTable(addon, sourceNodeID)
    sourceNodeID = tonumber(sourceNodeID)
    if not sourceNodeID then
        return nil
    end

    local faction = GetPlayerFaction()
    if not faction then
        return nil
    end

    local global = addon.db and addon.db.global
    if type(global) ~= "table" then
        return nil
    end

    local factionKey = type(addon.noFactionsZoneNodes) == "table"
        and addon.noFactionsZoneNodes[sourceNodeID]
        and "FactionslessZones"
        or faction
    local factionTable = global[factionKey]
    return ReadIndexed(factionTable, sourceNodeID)
end

local function ApplyInFlightFactor(addon, seconds, destinationNodeID)
    seconds = PositiveNumber(tonumber(seconds))
    if not seconds or type(addon.SpeedFactor) ~= "function" then return nil end
    local ok, value = pcall(addon.SpeedFactor, addon, destinationNodeID)
    local factor = ok and PositiveNumber(value)
    return factor and PositiveNumber(seconds * factor) or nil
end

local function LookupInFlightDirect(addon, sourceNodeID, destinationNodeID)
    local destinationTable = GetDestinationTable(addon, sourceNodeID)
    local seconds = ReadIndexed(destinationTable, destinationNodeID)
    return ApplyInFlightFactor(addon, seconds, destinationNodeID)
end

-- ============================================================
-- Taxi node and slot timing
-- ============================================================

local function GetNodeIDForSlot(window, slotIndex)
    local node = window.bySlot[tonumber(slotIndex)]
    return node and node.nodeID
end

local function EstimateInFlightTime(addon, path)
    if not path or #path < 3 then
        return nil
    end

    local best = { [1] = 0 }
    for sourceIndex = 1, #path - 1 do
        local base = best[sourceIndex]
        if base then
            for destinationIndex = sourceIndex + 1, #path do
                local segment = LookupInFlightDirect(addon, path[sourceIndex], path[destinationIndex])
                if segment then
                    local total = PositiveNumber(base + segment)
                    if total and (not best[destinationIndex] or total < best[destinationIndex]) then
                        best[destinationIndex] = total
                    end
                end
            end
        end
    end

    return best[#path]
end

local function GetDaylightRecordedTime(addon, sourceNodeID, destinationNodeID)
    if type(addon) ~= "table" then return nil end
    local db = rawget(_G, "DaylightUIDB")
    local recorded = type(db) == "table" and db.flightTimes
    if type(recorded) == "table" then
        return PositiveNumber(recorded[sourceNodeID .. ">" .. destinationNodeID])
    end
end

local function GetAuroraRecordedTime(window, slotIndex, destinationNodeID)
    local addon = rawget(_G, "AuroraGuide")
    local db = type(addon) == "table" and addon.db
    if type(db) ~= "table" or type(db.flightTimes) ~= "table" or type(db.flightPts) ~= "table" then return end
    local from, to = window.source, window.reachableByID[destinationNodeID]
    if not from or not to or (slotIndex and to.slotIndex ~= slotIndex)
        or type(from.name) ~= "string" or type(to.name) ~= "string" then
        return
    end

    -- AuroraGuide saves the localized text before the first comma in each
    -- TaxiNodeName. A diverted flight can retain the original ticket's name.
    local origin, destination = from.name:match("^([^,]+)"), to.name:match("^([^,]+)")
    if not origin or not destination then return end
    local key = origin .. ">" .. destination
    local seconds, points = PositiveNumber(db.flightTimes[key]), db.flightPts[key]
    if not seconds or type(points) ~= "table" then return end
    local a, b = points.a, points.b
    if type(a) == "table" and type(b) == "table"
        and TaxiWindow.MatchesRecordedFlightMaster(origin, from.nodeID, a.m, a.x, a.y)
        and TaxiWindow.MatchesRecordedFlightMaster(destination, to.nodeID, b.m, b.x, b.y) then
        return seconds
    end
end

local function GetDaylightGuess(addon)
    if type(addon) ~= "table" or type(addon.GetModule) ~= "function" then return nil end
    local ok, module = pcall(addon.GetModule, addon, "QoL")
    local namespace = ok and type(module) == "table" and module.ns
    local flight = type(namespace) == "table" and namespace.Flight
    return type(flight) == "table" and type(flight.Guess) == "function" and flight.Guess or nil
end

local function EstimateDaylightTime(guess, path)
    local hops = {}
    for index = 1, #path - 1 do
        hops[index] = { path[index], path[index + 1] }
    end
    -- Supplying hops uses Daylight's bundled data without reading its live map state.
    local ok, seconds = pcall(guess, nil, nil, hops)
    return ok and PositiveNumber(seconds) or nil
end

local function GetEllesmereFlightData()
    local addon = rawget(_G, "EllesmereUI")
    if type(addon) ~= "table" then return nil end
    local timer, routes = addon._FlightTimer, addon._FlightTimerRoutes
    if type(timer) == "table" and type(timer.Get) == "function" then
        return timer.Get, type(routes) == "table" and routes or nil
    end
end

local function GetEllesmereRecordedTime(getSetting, path)
    local records = times.ellesmereRecords
    if records == nil then
        local ok, value = pcall(getSetting, "times")
        records = ok and type(value) == "table" and value or false
        times.ellesmereRecords = records
    end
    -- Ellesmere records the entire directed route at the speed without the perk.
    return records and PositiveNumber(records[table.concat(path, ":")]) or nil
end

-- ============================================================
-- Travel time estimates
-- ============================================================

local function EstimateEllesmereTime(routes, getSetting, path)
    local yards = 0
    for index = 1, #path - 1 do
        local length = PositiveNumber(routes[path[index] * 10000 + path[index + 1]])
        if not length then return nil end
        yards = yards + length
    end
    local speed = times.ellesmereSpeed
    if speed == nil then
        local ok, value = pcall(getSetting, "speed")
        speed = ok and PositiveNumber(value) or false
        times.ellesmereSpeed = speed
    end
    return speed and PositiveNumber(yards / speed) or nil
end

-- These sources supply times at base speed. Cache the character's perk
-- for the same taxi snapshot as the displayed times.
local function AdjustBaseFlightTime(seconds)
    local multiplier = times.frequentFlierMultiplier
    if not multiplier then
        multiplier = 1
        if C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo then
            local configID = PositiveNumber(C_Traits.GetConfigIDByTreeID(ADVENTURE_LEGACY_TREE_ID))
            local node = configID and C_Traits.GetNodeInfo(configID, FREQUENT_FLIER_NODE_ID)
            if node and PositiveNumber(node.activeRank) then multiplier = 1.2 end
        end
        times.frequentFlierMultiplier = multiplier
    end
    return seconds / multiplier
end

local function PolestarEstimate(window, slotIndex, from, to)
    local addon = rawget(_G, "Polestar")
    local maps, nav = addon and addon.Maps, addon and addon.Nav
    local node = window.reachableByID[to]
    if not maps or type(maps.EstimateFlight) ~= "function" or not node or node.slotIndex ~= slotIndex then return end
    local ok, seconds = pcall(function()
        local batch = times.polestarBatch
        if not batch then
            local faction = maps.Faction and maps.Faction() or 0
            local known = nav and nav.GetKnownTaxiNodes and nav.GetKnownTaxiNodes()
            batch = { faction = faction, known = known }
            -- FlightTimes is the same native search used by EstimateFlight.
            -- Price the known graph once for the open map's destinations.
            if nav and nav.travel and type(nav.travel.FlightTimes) == "function" and type(maps.FlightScale) == "function" then
                batch.costs = nav.travel.FlightTimes(from, faction, known)
                batch.scale = PositiveNumber(maps.FlightScale())
            end
            times.polestarBatch = batch
        end
        if batch.costs and batch.scale then
            local base = PositiveNumber(batch.costs[to])
            if base then return base * batch.scale end
        end
        -- The native single-target search also admits an unknown destination
        -- when the client offers it, a known-only batch cannot decide that case.
        return maps.EstimateFlight(from, to, batch.faction, batch.known)
    end)
    return ok and PositiveNumber(seconds) or nil
end

local function ResolveTaxiTime(window, slotIndex, sourceNodeID, destinationNodeID)
    local inFlight = GetInFlight()
    local path, seconds
    if inFlight then
        seconds = LookupInFlightDirect(inFlight, sourceNodeID, destinationNodeID)
        if seconds then return seconds, "InFlight", false end

        path = slotIndex and TaxiWindow.GetRouteNodePath(window, slotIndex, destinationNodeID)
        seconds = EstimateInFlightTime(inFlight, path)
        if seconds then return seconds, "InFlight", true end
    end
    if not isForever then return nil end

    local daylight = rawget(_G, "DaylightUI")
    local getSetting, routes = GetEllesmereFlightData()
    local pathRead = inFlight ~= nil
    local function route()
        if not pathRead and slotIndex then
            path = TaxiWindow.GetRouteNodePath(window, slotIndex, destinationNodeID)
            pathRead = true
        end
        return path
    end
    for _, source in ipairs(times.recordings) do
        if source == "DaylightUI" then
            seconds = GetDaylightRecordedTime(daylight, sourceNodeID, destinationNodeID)
        elseif source == "EllesmereUI" and getSetting and route() then
            seconds = GetEllesmereRecordedTime(getSetting, path)
            if seconds then seconds = AdjustBaseFlightTime(seconds) end
        elseif source == "AuroraGuide" then
            seconds = GetAuroraRecordedTime(window, slotIndex, destinationNodeID)
        elseif source == "Polestar" then
            local addon = rawget(_G, "Polestar")
            local maps = addon and addon.Maps
            local node = window.reachableByID[destinationNodeID]
            if maps and type(maps.LearnedFlight) == "function" and node and (not slotIndex or node.slotIndex == slotIndex) then
                local ok, duration = pcall(maps.LearnedFlight, sourceNodeID, destinationNodeID)
                seconds = ok and PositiveNumber(duration)
            end
        end
        if seconds then return seconds, source, false end
    end
    if not slotIndex then return end
    for _, source in ipairs(times.estimates) do
        if source == "DaylightUI" then
            local guess = GetDaylightGuess(daylight)
            if guess and route() then seconds = EstimateDaylightTime(guess, path) end
        elseif source == "FarstriderLib" then
            local farstrider = NS.RoutingBackend_Farstrider
            if farstrider and farstrider.HasTaxiTimes and farstrider.HasTaxiTimes() and route() then
                seconds = farstrider.GetTaxiTime(path)
            end
        elseif source == "Polestar" then
            seconds = PolestarEstimate(window, slotIndex, sourceNodeID, destinationNodeID)
            if seconds then return seconds, source, true end
        elseif routes and getSetting and route() then
            seconds = EstimateEllesmereTime(routes, getSetting, path)
        end
        if seconds then return AdjustBaseFlightTime(seconds), source, true end
    end
end

local recordingOrder = { "DaylightUI", "EllesmereUI", "AuroraGuide", "Polestar" }
local estimateOrder = { "DaylightUI", "FarstriderLib", "EllesmereUI", "Polestar" }
local styleNames = { daylight = "DaylightUI", ellesmere = "EllesmereUI" }
local guideNames = { auroraguide = "AuroraGuide", polestar = "Polestar" }

local function Priority()
    local appearance = NS.Internal.Appearance
    return styleNames[appearance and appearance.GetEffectiveID and appearance.GetEffectiveID()],
        guideNames[NS.GetActiveGuideProvider and NS.GetActiveGuideProvider()]
end

local function Ordered(defaults, first, second)
    local list = {}
    if first then list[#list + 1] = first end
    if second then list[#list + 1] = second end
    for _, name in ipairs(defaults) do
        if name ~= first and name ~= second then list[#list + 1] = name end
    end
    return list
end

local function ResetWindow(window)
    times.window, times.cache = window, window and {} or nil
    times.ellesmereRecords, times.ellesmereSpeed, times.frequentFlierMultiplier = nil, nil, nil
    times.polestarBatch = nil
    if window and isForever then
        times.style, times.guide = Priority()
        times.recordings = Ordered(recordingOrder, times.style, times.guide)
        times.estimates = Ordered(estimateOrder, times.style, times.guide == "Polestar" and "Polestar" or nil)
    end
end

function NS.RefreshFlightTimePriority()
    if not isForever or not times.window then return end
    local style, guide = Priority()
    if times.style == style and times.guide == guide then return end
    ResetWindow(times.window)
    if NS.RefreshFlightMapCatalog then NS.RefreshFlightMapCatalog({ refreshTimes = true }) end
end

function NS.GetFlightMapTaxiTime(slotIndex, destinationNodeID)
    local window = TaxiWindow.GetSnapshot()
    if not window then return nil end
    if times.window ~= window then ResetWindow(window) end

    slotIndex = tonumber(slotIndex)
    local slotNodeID = slotIndex and GetNodeIDForSlot(window, slotIndex)
    destinationNodeID = tonumber(destinationNodeID) or slotNodeID
    if not destinationNodeID or (slotNodeID and slotNodeID ~= destinationNodeID) then
        return nil
    end

    local sourceNodeID = window.sourceNodeID
    if not sourceNodeID or sourceNodeID == destinationNodeID then
        return nil
    end

    local cacheKey = tostring(destinationNodeID) .. ":" .. tostring(slotIndex)
    local cached = times.cache[cacheKey]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local seconds, provider, estimated = ResolveTaxiTime(window, slotIndex, sourceNodeID, destinationNodeID)
    local result = seconds and {
        seconds = math.max(1, math.floor(seconds + 0.5)),
        estimated = estimated,
        provider = provider,
        sourceNodeID = sourceNodeID,
        destinationNodeID = destinationNodeID,
    }
    times.cache[cacheKey] = result or false
    return result
end

-- ============================================================
-- Formatting and window lifetime
-- ============================================================

function NS.FormatFlightMapTaxiTime(info)
    if type(info) ~= "table" then
        return nil
    end
    local seconds = tonumber(info.seconds)
    if not seconds or seconds <= 0 then
        return nil
    end
    seconds = math.floor(seconds + 0.5)
    local prefix = info.estimated and "~" or ""
    if seconds >= 3600 then
        local hours = math.floor(seconds / 3600)
        local minutes = math.floor((seconds % 3600) / 60)
        return string.format("%s%dh %02dm", prefix, hours, minutes)
    end
    if seconds >= 60 then
        local minutes = math.floor(seconds / 60)
        local remainder = seconds % 60
        return string.format("%s%dm %02ds", prefix, minutes, remainder)
    end
    return string.format("%s%ds", prefix, seconds)
end

function NS.InitializeFlightMapTimes()
    if times.initialized then return end
    times.initialized = true
    local appearance = NS.Internal.Appearance
    if isForever and appearance and appearance.RegisterRefreshCallback then
        appearance.RegisterRefreshCallback("afterRefresh", NS.RefreshFlightTimePriority)
    end
    TaxiWindow.Subscribe(function(frame)
        if not frame then ResetWindow(nil) end
    end)
    if not isForever then return end
    local function invalidate()
        if not times.window then return end
        ResetWindow(times.window)
        if NS.RefreshFlightMapCatalog then NS.RefreshFlightMapCatalog({ refreshTimes = true }) end
    end
    local observed
    local function observePolestar()
        local addon = rawget(_G, "Polestar")
        if addon and addon ~= observed and type(addon.On) == "function" then
            local ok = pcall(addon.On, "FLIGHT_ENDED", invalidate)
            if ok then observed = addon end
        end
    end
    observePolestar()
    if CreateFrame then
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "ADDON_LOADED", "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE" }) do
            pcall(events.RegisterEvent, events, event)
        end
        events:SetScript("OnEvent", function(_, event, arg)
            if event == "ADDON_LOADED" then
                if arg == "Polestar" then observePolestar() end
            else
                invalidate()
            end
        end)
    end
end
