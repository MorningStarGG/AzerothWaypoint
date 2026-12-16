-- Exercise the shipped planners through the coordinator. The map API in a
-- headless run uses Polestar's zone rectangles for Forever, never its plans.
local NativePath = dofile("tests/native_path.lua")
local function No() return false end
local function Zero() return 0 end
local function Vector(x, y) return { GetXY = function() return x, y end } end

local function InstallMaps(forever)
    local zones
    if forever then
        assert(loadfile(NativePath("forever", "Polestar/Nav/TravelData.lua")))("Polestar", {
            Nav = {
                RegisterTravelData = function() end,
                RegisterCrossings = function(data) zones = data.zones end,
            }
        })
    else
        -- Both Retail landmarks are on the same map.
        zones = { [84] = { top = 0, bottom = 1000, left = 0, right = 1000, c = 0 } }
    end
    CreateVector2D = Vector
    C_Map = {
        GetWorldPosFromMapPos = function(id, vec)
            local b = zones[id]
            if not b then return end
            local x, y = vec:GetXY()
            return b.c, Vector(b.top + (b.bottom - b.top) * y, b.left + (b.right - b.left) * x)
        end,
        GetMapPosFromWorldPos = function(c, vec, id)
            local b = zones[id]
            if not b or b.c ~= c then return end
            local x, y = vec:GetXY()
            return id, Vector((y - b.left) / (b.right - b.left), (x - b.top) / (b.bottom - b.top))
        end,
        GetMapInfo = function(id) return { name = tostring(id), mapID = id } end,
    }
end

local function Run(client, toc)
    local root = NativePath(client, "Mapzeroth/")
    local forever = client == "forever"
    local loads = 0
    local addon = { RULESET = forever and "forever" or "modern" }
    local ctx = {
        faction = "Alliance",
        level = 35,
        class = "WARRIOR",
        race = "Human",
        knowsSpell = No,
        questCompleted = No,
        isEquipped = No,
        hasItem = No,
        flightUsable = No,
        flightNodeFound = No,
        mapArtID = Zero,
        loadingScreenTax = 10,
        holidayActive = No,
        isEquippable = No,
        talentRank = Zero,
        professionSkill = Zero,
        cooldownRemaining = Zero,
        hasToy = No,
        itemCooldownRemaining = Zero,
        reputationReaction = Zero,
        fareFactor = function() return 1 end,
    }
    CreateFrame, C_Timer, C_Map, MapzerothRebuildDB = nil, nil, nil, nil
    debugprofilestop = function() return os.clock() * 1000 end
    UnitFactionGroup = function() return ctx.faction end
    GetLocale = function() return "enUS" end
    GetBuildInfo = function() return nil, nil, nil, forever and 16001 or 120107 end
    C_TaxiMap = { GetTaxiNodesForMap = function() return {} end }
    C_AddOns = {
        IsAddOnLoaded = function() return true end,
        LoadAddOn = function(name)
            loads = loads + 1
            local base = NativePath(client, name .. "/")
            for line in io.lines(base .. name .. ".toc") do
                if line:match("%.lua$") then assert(loadfile(base .. line))() end
            end
        end,
    }
    for line in io.lines(root .. toc) do
        if line == "MapRoute.lua" then break end
        if line:match("%.lua$") and not line:find("Locales\\") and line ~= "ErrorTag.lua" then
            assert(loadfile(root .. line:gsub("\\", "/")))("Mapzeroth", addon)
        end
    end
    addon.World:Build()
    InstallMaps(forever)
    local nav = addon.NavGround
    assert((nav ~= nil) == forever)
    local plans, draws, last = 0, 0, nil
    local nativePlan = addon.Journey.PlanEntry
    addon.Journey.PlanEntry = function(self, ...)
        plans = plans + 1
        return nativePlan(self, ...)
    end
    if nav then
        assert(nav:Active())
        nav.manual = true
        local route = nav.Route
        nav.Route = function(self, ...)
            if ctx.ghost then
                local opts = select(4, ...)
                assert(opts.mode == "fastest" and opts.drops.tier == nav:QueryOpts(ctx).drops.tier)
            end
            draws = draws + 1
            last = route(self, ...)
            return last
        end
    end
    local f = dofile("tests/route_planning_fixture.lua")("mapzeroth", forever)
    MapzerothAddon = dofile("tests/mapzeroth_navigation_fixture.lua")(addon)
    addon.GetPlayerContext = function() return ctx end
    dofile("bridge/routing/backends/mapzeroth_ground.lua")
    dofile("bridge/routing/backends/mapzeroth.lua")
    local function Trip(a, b, warm)
        local from, to = assert(addon.World:GetNode(a)), assert(addon.World:GetNode(b))
        f.map = from.mapID
        C_Map.GetBestMapForUnit = function() return from.mapID end
        C_Map.GetPlayerMapPosition = function() return Vector(from.x, from.y) end
        f.NS.GetPlayerMapPosition = function() return from.mapID, from.x, from.y end
        local before, queries = plans, draws
        local record = f.start(to.mapID, to.x, to.y, "Report")
        f.drain(0)
        for _ = 1, 6 do
            if not nav or nav:Pending() == 0 then break end
            nav:Drain()
            f.drain(0)
        end
        assert(record.backend == "mapzeroth" and not record._coreRoutePending and plans == before + 1)
        local legs = record.legs
        assert(legs[#legs].title == "Report" and legs[#legs].routeLegKind == "destination")
        if not nav then return end
        assert(nav:Pending() == 0 and draws == queries + (warm and 0 or 1))
        if a == "DOCK_RUTTHERAN" then
            local gate = legs[#legs - 1]
            assert(gate.kind == "transition" and gate.mapID == from.mapID)
            assert(gate.transportDestination.mapID == to.mapID and legs[#legs].mapzerothGround)
            return
        end
        assert(last.status == "ok" and #legs >= #last.points - 1 and #legs > 2)
        local jumps = 0
        for _, leg in ipairs(legs) do
            local w = assert(leg.walking)
            assert(w.to.ground and w.to.z)
            if w.to.transition then
                jumps = jumps + 1
                assert(w.required and w.from.required and w.from.departure == w.to.transition)
            end
        end
        assert(jumps == #last.jumps)
    end
    if forever then
        Trip("DOCK_VALANAAR", "DOCK_ZEPHRAS_ALLIANCE")
        Trip("TAXI_2", "TAXI_4")
        Trip("TAXI_22", "TAXI_23")
        assert(last.lifts > 0 and last.drops > 0)
        Trip("TAXI_22", "TAXI_23", true)
        Trip("DOCK_RUTTHERAN", "PORTAL_DARNASSUS_RUTTHERAN")
        -- The same walk as a ghost must use its own drop and speed rules.
        ctx.ghost, ctx.ghostSpeed = true, 8.2
        Trip("TAXI_22", "TAXI_23")
        assert(loads == 3)
    else
        Trip("STORMWIND_HARBOR", "STORMWIND_MAGE_TOWER_ENTRANCE")
        assert(loads == 0 and draws == 0)
    end
    print(client, "Mapzeroth plans", plans, "ground loads", loads, "draws", draws)
end

Run("retail", "Mapzeroth_Mainline.toc")
Run("forever", "Mapzeroth_Forever.toc")
