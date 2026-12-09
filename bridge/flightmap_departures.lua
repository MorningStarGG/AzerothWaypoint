-- ============================================================
-- Guide flights - landing identity and observed departures
-- ============================================================
--
-- The planner owns the route to the guide goal. A walking itinerary may
-- approach a nearer master with a verified ticket. Node positions prove
-- location only. A previous offer suggests a visit, only the open window
-- can authorize a purchase. No slot, fare or pin survives that window.

local NS = _G.AzerothWaypointNS
local Window = NS.Internal.TaxiWindow
local origins, catalogs, knownNames = {}, {}, {}
local revision = 0

local function IndexName(index, name, node)
    if not name then return end
    local old = index[name]
    if old == nil then
        index[name] = node
    elseif old ~= node then
        index[name] = false
    end
end

function Window.InvalidateGuideFlightCatalog()
    catalogs = {}
    revision = revision + 1
end

local function Point(map, x, y)
    return type(map) == "number" and map > 0 and type(x) == "number" and x >= 0 and x <= 1
        and type(y) == "number" and y >= 0 and y <= 1
end

function Window.ObserveDepartures(window)
    if not window or window.departuresObserved or not window.sourceNodeID or not window.source then return end
    local map, x, y = NS.GetPlayerMapPosition()
    if not Point(map, x, y) or UnitOnTaxi and UnitOnTaxi("player") then return end
    local id = window.sourceNodeID
    local previous = origins[id]
    local serial = Window.GetOpenSerial(window.frame)
    local offers, count = {}, 0
    for _, node in ipairs(window.reachable) do
        -- A partially populated map cannot disprove a previously seen ticket.
        if not node.nodeID or window.reachableByID[node.nodeID] ~= node then return end
        offers[node.nodeID] = node.name
        count = count + 1
    end
    window.departuresObserved = true
    local changed = not previous or previous.title ~= window.source.name or count ~= previous.count
    for nodeID, name in pairs(offers) do
        if not previous or previous.offers[nodeID] ~= name then
            changed = true
            IndexName(knownNames, Window.NormalizeGuideFlightName(name), nodeID)
            IndexName(knownNames, Window.GuideSettlementName(name), nodeID)
        end
    end
    -- A redraw can happen after the player has moved away from the NPC.
    if previous and serial and previous.serial == serial then
        map, x, y = previous.mapID, previous.x, previous.y
    end
    if type(window.source.name) == "string" then
        IndexName(knownNames, Window.NormalizeGuideFlightName(window.source.name), id)
        IndexName(knownNames, Window.GuideSettlementName(window.source.name), id)
    end
    if not previous or changed or previous.mapID ~= map or previous.x ~= x or previous.y ~= y then
        origins[id] = {
            id = id,
            mapID = map,
            x = x,
            y = y,
            title = window.source.name,
            count = count,
            offers = offers,
            serial = serial
        }
        revision = revision + 1
    else
        previous.serial = serial
    end
    if NS.RecheckGuideBoardingOffer then NS.RecheckGuideBoardingOffer(window) end
end

-- The Blizzard map catalogue describes where nodes are. Read it on a guide
-- flight, and cache populated catalogues. Unavailable map data can arrive later.
local function Catalogue(map)
    if not map or not C_TaxiMap or not C_TaxiMap.GetTaxiNodesForMap then return end
    if catalogs[map] then return catalogs[map] end
    local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, map)
    if not ok or type(nodes) ~= "table" or not next(nodes) then return end
    local entries = { byID = {}, byName = {} }
    for _, n in ipairs(nodes) do
        local pos = n.position
        if n.nodeID and pos and Point(map, pos.x, pos.y) then
            local entry = { id = n.nodeID, title = n.name, mapID = map, x = pos.x, y = pos.y }
            entries.byID[n.nodeID] = entry
            if type(n.name) == "string" then
                IndexName(entries.byName, Window.NormalizeGuideFlightName(n.name), entry)
                IndexName(entries.byName, Window.GuideSettlementName(n.name), entry)
            end
        end
    end
    if next(entries.byID) then
        catalogs[map] = entries; return entries
    end
end

local function FindLanding(entries, id, name)
    if not entries then return end
    if id then return entries.byID[id] end
    local match = entries.byName[name]
    return match or nil, match == false
end

---@class AWPGuideFlightLanding
---@field id number?
---@field title string?
---@field mapID number
---@field x number
---@field y number

---@return AWPGuideFlightLanding?
function Window.GetGuideLanding(id, name, map, landingMap, x, y)
    if Point(landingMap, x, y) then return { id = id, title = name, mapID = landingMap, x = x, y = y } end
    name = Window.NormalizeGuideFlightName(name)
    if not id and not name then return end
    local continent = NS.GetMapContinentAncestor and NS.GetMapContinentAncestor(map)
    -- Validate names across the continent before preferring a finer zone coordinate.
    local global, ambiguous = FindLanding(Catalogue(continent), id, name)
    if ambiguous then return end
    if not id then
        local known = knownNames[name]
        if known == false or known and global and known ~= global.id then return end
        id = global and global.id or known
    end
    if id and origins[id] then return origins[id] end
    local zone, conflict = FindLanding(Catalogue(map), id, name)
    if conflict then return end
    if zone or global then return zone or global end
    local api = rawget(_G, "LibTaxiData_API")
    if id and api and api.GetNodeMapPosition then
        local ok, pos = pcall(api.GetNodeMapPosition, id, map)
        if ok and not pos and continent then ok, pos = pcall(api.GetNodeMapPosition, id, continent) end
        if ok and pos and Point(pos.mapID, pos.x, pos.y) then
            return { id = id, title = name, mapID = pos.mapID, x = pos.x, y = pos.y }
        end
    end
end

-- A timing source may record where the player boarded and landed without
-- saving taxi node IDs. Require both the name and the position to identify
-- the node. A taxi-map pin's display coordinates cannot measure yards.
function Window.MatchesRecordedFlightMaster(name, nodeID, map, x, y)
    if not nodeID or not Point(map, x, y) or map % 1 ~= 0 then return false end
    local node = Window.GetGuideLanding(nil, name, map)
    if not node or node.id ~= nodeID then return false end
    local world, wx, wy = NS.GetWorldPositionFromMapCoords(map, x, y)
    if not world then return false end
    local other, nx, ny = NS.GetWorldPositionFromMapCoords(node.mapID, node.x, node.y)
    return world == other and (wx - nx) ^ 2 + (wy - ny) ^ 2 <= Window.FLIGHT_MASTER_RADIUS_YARDS ^ 2
end

-- Some guides use the same action for taxis and other travel. A known node
-- name or a unique live ticket establishes that their title names a master.
function Window.HasGuideLanding(name, map)
    local key = Window.NormalizeGuideFlightName(name)
    if not key then return false end
    if Window.GetGuideLanding(nil, name, map) then return true end
    local frame = Window.GetOpenFrame()
    local snapshot = frame and Window.GetSnapshot(frame)
    if not snapshot then return false end
    if not snapshot.guideNames then
        local names = {}
        for _, node in ipairs(snapshot.reachable) do
            IndexName(names, Window.NormalizeGuideFlightName(node.name), node)
            IndexName(names, Window.GuideSettlementName(node.name), node)
        end
        snapshot.guideNames = names
    end
    return type(snapshot.guideNames[key]) == "table"
end

local function APRSource(id, taxi, map)
    local node = taxi:GetNode(id)
    if not node or not taxi:IsFlightMasterCandidate(node) or not taxi:IsNodeAvailable(id) then return end
    local pos = taxi:GetNodeMapPosition(id, map)
    if pos and Point(pos.mapID, pos.x, pos.y) then
        return { id = id, title = taxi:GetNodeName(id), mapID = pos.mapID, x = pos.x, y = pos.y }
    end
end

-- APR records directed offers by character and dataset. Its separate taxi
-- module can be unavailable during startup, this source is optional.
local function ConsiderAPRDepartures(id, consider)
    local apr = rawget(_G, "APR")
    local taxi = apr and apr.taxiData
    local saved = rawget(_G, "APRData")
    local player = apr and type(saved) == "table" and saved[apr.PlayerID]
    local data = player and player.NavigationTaxi and taxi and taxi.GetSnapshotKey
        and player.NavigationTaxi[taxi:GetSnapshotKey()]
    if type(data) == "table" and type(data.offers) == "table" and apr:HasTaxiNode(id) and taxi:IsNodeAvailable(id) then
        local map = NS.GetPlayerMapID()
        for from, offers in pairs(data.offers) do
            local offer = type(offers) == "table" and offers[id]
            if not origins[from] and type(offer) == "table" and not offer.legacy
                and (type(offer.priceCopper) == "number" or offer.signature) and apr:HasTaxiNode(from) then
                consider(APRSource(from, taxi, map))
            end
        end
    end
end

local function Distance(point)
    local d = NS.GetPlayerWaypointDistance(point.mapID, point.x, point.y)
    if type(d) == "number" and not (issecretvalue and issecretvalue(d)) and d >= 0 and d < math.huge then return d end
end

-- ============================================================
-- Choose a departure for the current guide and player
-- ============================================================

function Window.FindGuideBoarding(record, intent, backendID)
    if not intent or intent.kind ~= "flight" or intent.routeEligible == false
        or not Window.GuideFlightsAllowed(record, backendID) or Window.GetOpenFrame() then
        return
    end
    local target = record.target
    local landing = Window.GetGuideLanding(intent.nodeID, intent.destinationName, target.mapID)
    local id = intent.nodeID or landing and landing.id
    if not id then return end
    if Point(intent.mapID, intent.x, intent.y) then landing = intent end
    local direct, authored = landing and Distance(landing), Distance(target)
    if not direct or not authored then return end
    -- A visit must save at least a normal arrival radius against both the
    -- landing and the guide goal when a flight is only part of the journey.
    local limit = math.min(direct, authored) - 15
    if limit <= 0 then return end
    local best, bestDistance
    local function consider(origin)
        if not origin or not origin.title or origin.id == id then return end
        local d = Distance(origin)
        if d and d < limit and (not bestDistance or d < bestDistance or d == bestDistance and origin.id < best.id) then
            best, bestDistance = origin, d
        end
    end
    for _, origin in pairs(origins) do
        if origin.offers[id] then consider(origin) end
    end
    pcall(ConsiderAPRDepartures, id, consider)
    return best, revision
end
