-- ============================================================
-- APR nearby services
-- ============================================================
--
-- Queries APR's loaded service data through its cancellable library job.
-- AWP's search owns the request and publishes only the selected destination.

local NS = _G.AzerothWaypointNS
local Search = NS.Internal.ServiceSearch
local Navigation = NS.Internal.APRNavigation
local R = NS.Internal.GuideSourceRuntime

local serviceNames = {
    repair = "repair",
    innkeeper = "inn",
    flightmaster = "flight",
    mailbox = "mailbox",
    banker = "bank",
    auctioneer = "auction",
    stable = "stable",
    vendor = "vendor",
    trainer = "trainer",
    class = "class",
    pettrainer = "pet",
    weapon = "weapon",
}
local professions = Search.ProfessionSkillLines
local nativeServices, professionKeys = {}, {}
for key, service in pairs(serviceNames) do nativeServices[service] = key end
for key, id in pairs(professions) do professionKeys[id] = key end

local function Runtime()
    local apr = rawget(_G, "APR")
    local data = Navigation.GetData(apr)
    if data and (data.profile == "retail" or data.profile == "forever") and data.CreateServiceSearch
        and data.GetServiceLocations and data.ServiceMatches then
        return apr, data
    end
end

local function FlightData(apr)
    local taxi = apr.taxiData
    if taxi and taxi.GetAllNodes and taxi.IsNodeAvailable and taxi.GetNodeWorldPosition then return taxi end
end

local function CanSearchPet(data, character)
    return data.profile == "forever" and character.class == "HUNTER"
end

local cachedData, cachedRecords, cachedTaxi, cachedGeneration, cachedQueries
local function Capabilities()
    local apr, data = Runtime()
    if not data then return end
    local records = data:GetServiceLocations()
    local taxi, generation = FlightData(apr), Search.Generation()
    if data == cachedData and records == cachedRecords and taxi == cachedTaxi and generation == cachedGeneration then
        return cachedQueries
    end
    local result, seen = {}, {}
    local character = data.env.getCharacter and data.env.getCharacter() or {}
    local function add(service, subject)
        local key = service .. ":" .. tostring(subject or "")
        if seen[key] then return end
        seen[key] = true
        local query = Search.Query(service, subject)
        if query then result[#result + 1] = query end
    end
    local nativeQuery = {}
    for _, record in ipairs(records or {}) do
        local service = nativeServices[record.service]
        nativeQuery.service = record.service
        if service and (service ~= "pettrainer" or CanSearchPet(data, character))
            and data:ServiceMatches(record, nativeQuery, character) == true then
            if service == "class" then
                add(service, character.class)
            else
                add(service)
                if service == "trainer" and professionKeys[record.skill] then
                    add(service, professionKeys[record.skill])
                elseif service == "weapon" and record.skill then
                    add(service, record.skill)
                end
            end
        end
    end
    if taxi then add("flightmaster") end
    cachedData, cachedRecords, cachedTaxi, cachedGeneration, cachedQueries = data, records, taxi, generation, result
    return result
end

local function ToPoint(data, result, query)
    local point, record = result.target, result.record
    local mapID, x, y = Navigation.Project(data, point)
    if not mapID then return end
    return {
        mapID = mapID,
        x = x,
        y = y,
        title = Navigation.GetServiceTitle(record, query.label),
        meta = { sourceAddon = "APR", searchKind = query.service, navigationHeight = R.Scalar(point.z) }
    }
end

local function Find(query, complete)
    local service = serviceNames[query.service]
    local apr, data = Runtime()
    if not data or not service then return end
    local character = data.env.getCharacter and data.env.getCharacter() or {}
    if service == "pet" and not CanSearchPet(data, character) then return end
    if query.classToken and query.classToken ~= character.class then return end
    local skill = professions[query.profession] or query.weaponLine
    if query.profession and not skill then return end
    local start = R.Call(apr, "GetNavigationPlayerPosition")
    if not start then return end
    local startX, startY = R.Scalar(start.x), R.Scalar(start.y)
    if type(startX) ~= "number" or type(startY) ~= "number" then return end
    local constants = apr.NavigationConstants and apr.NavigationConstants.Services
    local maxDistance = constants and constants.SEARCH_REPLAN_DISTANCE_YARDS or 100
    local taxi = FlightData(apr)
    local geometry, profile, player = apr.navigationGeometryRevision, data.profile, apr.PlayerID
    local nav = apr.navigation
    local speed, ceiling, speedAt, speedFor, flight
    if nav and nav.GetWalkingSpeedModel then speed, ceiling, speedAt, speedFor, flight = nav:GetWalkingSpeedModel(start) end
    local job = data:CreateServiceSearch({
        query = { service = service, skill = skill },
        character = character,
        start = start,
        nearestByCoordinates = true,
        batchTerrainWork = data.profile == "forever",
        adapter = apr.NavigationAdapter,
        flightProvider = taxi,
        taxiData = apr.taxiData,
        clock = debugprofilestop,
        budget = GetMoney and GetMoney() or 0,
        walkSpeed = speed,
        walkingSpeedCeiling = ceiling,
        walkSpeedAt = speedAt,
        walkSpeedFor = speedFor,
        flight = flight,
    })
    if not job or job.status ~= "planning" then return end
    local stats = { service = service, callbacks = 0, status = "planning" }
    Navigation.lastServiceSearch = stats
    local cancelled = false
    local function Cancel()
        cancelled = true
        if stats.status == "planning" then stats.status = "cancelled" end
        if job.status == "planning" then job:Cancel() end
    end
    local function Advance()
        if cancelled then return end
        if Runtime() ~= apr or apr.NavigationData ~= data or apr.PlayerID ~= player or data.profile ~= profile
            or apr.navigationGeometryRevision ~= geometry then
            stats.status = "stale"
            complete(nil); return
        end
        -- Indexing and filtering are cheap. Keep the smaller slice for route
        -- ranking and for older libraries without an identifiable phase.
        stats.callbacks = stats.callbacks + 1
        local limit = job.phase == "candidate" and debugprofilestop and 512 or 64
        local ok, status, result = pcall(job.Step, job, limit, 1.5)
        stats.status = ok and status or "error"
        if ok and status == "planning" then
            C_Timer.After(0, Advance)
        elseif ok and status == "ready" and result then
            local current = R.Call(apr, "GetNavigationPlayerPosition")
            local observed = data.env.getCharacter and data.env.getCharacter() or {}
            local x, y = current and R.Scalar(current.x), current and R.Scalar(current.y)
            if not current or type(x) ~= "number" or type(y) ~= "number"
                or current.instanceID ~= start.instanceID or current.uiMapID ~= start.uiMapID
                or current.floor ~= start.floor or current.accessKey ~= start.accessKey
                or current.region ~= start.region or current.terrainPhase ~= start.terrainPhase
                or apr.navigationGeometryRevision ~= geometry
                or (x - startX) ^ 2 + (y - startY) ^ 2 > maxDistance ^ 2
                or observed.faction ~= character.faction or observed.class ~= character.class or observed.level ~= character.level then
                stats.status = "stale"
                complete(nil)
            else
                complete(ToPoint(data, result, query))
            end
        else
            complete(nil)
        end
    end
    C_Timer.After(0, Advance)
    return "pending", Cancel
end

Search.Register("apr", { label = "APR", GetCapabilities = Capabilities, Find = Find })
