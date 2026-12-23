-- ============================================================
-- Mapzeroth - ground prices and active walking sections
-- ============================================================
--
-- Journey builds a usable graph before the continent and its walk costs
-- have finished loading. Let Mapzeroth run those jobs on its own budget.
-- AWP owns only the continuation and the converted points of an active walk.

local NS = _G.AzerothWaypointNS
local Ground = {}
NS.Internal.MapzerothGround = Ground
local stats = { cacheHits = 0, draws = 0, priceWaits = 0, loadWaits = 0 }

local function Finite(value)
    return type(value) == "number" and not (issecretvalue and issecretvalue(value))
        and value == value and math.abs(value) < math.huge
end

function Ground.Active(addon)
    local nav = addon and addon.NavGround
    return nav and type(nav.Active) == "function" and nav:Active() and nav or nil
end

-- ============================================================
-- Native work queue
-- ============================================================

function Ground.Cancel(job)
    if not job then return end
    job.cancelled = true
    if job.timer then
        job.timer:Cancel(); job.timer = nil
    end
end

local function Schedule(job, work, done, name)
    local function Fail(reason)
        if job.cancelled then return end
        Ground.Cancel(job)
        job.failed(reason)
    end
    local function Alive()
        if job.cancelled then return false end
        if not job.current then return true end
        local ok, active = pcall(job.current)
        if not ok then
            Fail(active); return false
        end
        if not active then Ground.Cancel(job) end
        return active
    end
    local function Finish(value, reason)
        if job.cancelled then return end
        -- Leave the native coroutine before rebuilding the graph. Its job
        -- remains at the front of the queue until the callback returns.
        NS.After(0, function()
            if not Alive() then return end
            if job.timer then
                job.timer:Cancel(); job.timer = nil
            end
            local ok, err = pcall(done, value, reason)
            if not ok then Fail(err) end
        end)
    end
    job.timer = C_Timer.NewTimer(15, function() Fail("ground_timeout") end)
    local ok, err = pcall(job.nav.Sliced, job.nav, work, Finish, Fail, name, Alive)
    if not ok then Fail(err) end
end

local function Barrier() return true end

-- First the continent/variant, then hub and spot prices. A variant may
-- have to wait for another load already running on that continent.
function Ground.WaitForPrices(job)
    if not job then return false end
    local nav = job.nav
    if nav.Pending and nav:Pending() == 0 then return false end
    -- Queue diagnostics are an optimization. Only Sliced orders our
    -- continuation behind the native jobs, including an in-progress load.
    local waiting, loading = true, false
    if nav.JobNames then
        waiting = false
        for _, name in ipairs(nav:JobNames()) do
            if name == "load" then
                waiting, loading = true, true
            elseif name == "hubs" or name == "prices" then
                waiting = true
            end
        end
        if not waiting then return false end
    end
    local field = loading and "loadPasses" or "passes"
    if (job[field] or 0) >= 2 then
        -- Do not loop while the player moves or publish provisional prices.
        Ground.Cancel(job)
        job.failed("ground_prices_pending")
        return true
    end
    job[field] = (job[field] or 0) + 1
    stats.priceWaits = stats.priceWaits + 1
    Schedule(job, Barrier, job.retry, "awp_prices")
    return true
end

-- A grouped picker result and a nearby service both rank candidates by
-- Journey cost. Keep single hits and warm lookups synchronous.
function Ground.Search(addon, find, complete)
    local nav = Ground.Active(addon)
    if not nav or not complete then return find() end
    local job = { nav = nav }
    job.failed = function() complete(nil, "Mapzeroth could not price this search.") end
    local generation = addon.World and addon.World.generation
    job.retry = function()
        if rawget(_G, "MapzerothAddon") ~= addon or Ground.Active(addon) ~= nav
            or (addon.World and addon.World.generation) ~= generation then
            Ground.Cancel(job)
            return job.failed()
        end
        local point, reason = find(job)
        if not job.timer and not job.cancelled then complete(point, reason) end
    end
    local point, reason = find(job)
    if job.cancelled or job.timer then return "pending", function() Ground.Cancel(job) end end
    return point, reason
end

-- ============================================================
-- Walk endpoints and heights
-- ============================================================

function Ground.Height(continent)
    if not UnitPosition then return end
    local ok, _, _, z, instance = pcall(UnitPosition, "player")
    if ok and Finite(instance) and instance == continent and Finite(z) and z ~= 0 then return z end
end

local function Endpoint(addon, point)
    local x, y, c = addon.TravelGraph.WorldPosition(point)
    if not Finite(c) or not Finite(x) or not Finite(y) then return end
    return { id = point.id, x = x, y = y, c = c }
end

function Ground.Moved(addon, section, startPoint)
    local start = addon:GetPlayerStart()
    local now = start and Endpoint(addon, start)
    local a = startPoint and Endpoint(addon, startPoint) or section.from
    if not now or now.c ~= a.c or (now.x - a.x) ^ 2 + (now.y - a.y) ^ 2 > 25 ^ 2 then return true end
    local z = section.startHeight and Ground.Height(a.c)
    return z and math.abs(z - section.startHeight) > 10 or false
end

function Ground.FromPlayer(addon, section)
    local start = addon:GetPlayerStart()
    local a = start and Endpoint(addon, start)
    if a and a.c == section.to.c then
        return {
            from = a,
            to = section.to,
            maps = section.maps,
            routeMaps = section.routeMaps,
            height = section.height,
            path = section.path
        }
    end
end

function Ground.Section(addon, path, maps, routeMaps)
    local nav = Ground.Active(addon)
    if not nav or not nav:Covers(path[1]) then return end
    local a, b = Endpoint(addon, path[1]), Endpoint(addon, path[#path])
    if a and b and a.c == b.c then return { from = a, to = b, maps = maps, routeMaps = routeMaps, path = path } end
end

local function Project(addon, section, p, lastMap)
    local wx, wy, z = p[1], p[2], p[3]
    if not Finite(wx) or not Finite(wy) or not Finite(z) then return end
    local c = section.to.c
    local node = { world = { continent = c, x = wx, y = wy } }
    for i = lastMap and 0 or 1, #section.maps do
        local map = i == 0 and lastMap or section.maps[i]
        if i == 0 or map ~= lastMap then
            local x, y = addon.Navigation.MapPoint(node, map)
            if Finite(x) and Finite(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                return { c = c, wx = wx, wy = wy, z = z, mapID = map, x = x, y = y, ground = true },
                    i <= section.routeMaps and map or nil
            end
        end
    end
    if NS.ResolveUserWaypointMapCoordsFromWorldPosition then
        local map, x, y = NS.ResolveUserWaypointMapCoordsFromWorldPosition(wx, wy, section.maps[1], c)
        if Finite(map) and Finite(x) and Finite(y) and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            return { c = c, wx = wx, wy = wy, z = z, mapID = map, x = x, y = y, ground = true }
        end
    end
end

-- NavGround coalesces points within .01 yards in XY, even when their
-- heights differ. Restore both decks from the ordered jump records.
local function SameXY(a, b)
    return (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 <= .01 ^ 2
end

-- Native edge kinds identify the movement at each end of the link.
local LINKS = {
    [1] = { kind = "drop", entry = "Go to the edge of the drop", exit = "Drop to the path below" },
    [2] = { kind = "lift", entry = "Board the lift", exit = "Ride the lift to the landing" },
    [3] = { kind = "passage", entry = "Enter the doorway", exit = "Continue through the doorway" },
    [4] = { kind = "passage", entry = "Enter the passage", exit = "Continue through the passage" },
}

local function Convert(addon, nav, section, result)
    if result.status == "no data" then return nil, "no_data" end
    if result.status == "start off the mesh" or result.status == "goal off the mesh" then
        return nil, "off_mesh"
    end
    if result.status ~= "ok" then return nil, "blocked_walk" end
    local points, jumps, index, lastMap = {}, result.jumps, 1, nil
    local function Add(xyz)
        local point, preferred = Project(addon, section, xyz, lastMap)
        if not point then return end
        -- Native sw describes the segment leaving this point.
        point.swim = Finite(xyz.sw) and xyz.sw >= .5 or nil
        points[#points + 1], lastMap = point, preferred
        return point
    end
    local i = 1
    while i <= #result.points do
        local p = result.points[i]
        local point = Add(p)
        if not point then return nil, "ground_projection" end
        while jumps[index] and SameXY(p, jumps[index][1]) do
            local jump = jumps[index]
            local link = LINKS[jump[3]]
            if not link then return nil, "ground_transition" end
            point.z, point.required, point.departure = jump[1][3], true, link.kind
            point.swim = nil
            point.instruction = link.entry
            point = Add(jump[2])
            if not point then return nil, "ground_projection" end
            point.required, point.transition = true, link.kind
            point.instruction = link.exit
            if result.points[i + 1] and SameXY(result.points[i + 1], jump[2]) then
                i = i + 1
                local swim = result.points[i].sw
                point.swim = Finite(swim) and swim >= .5 or nil
            elseif SameXY(p, jump[2]) then
                point.swim = Finite(p.sw) and p.sw >= .5 or nil
            end
            p, index = jump[2], index + 1
        end
        nav.Tick()
        i = i + 1
    end
    if index <= #jumps then return nil, "ground_transition" end
    if #points < 2 then return nil, "off_mesh" end
    -- The final movement may itself be a jump, or the mesh may end well
    -- short of the requested spot. Do not overwrite that landing with the
    -- title and coordinates of the exact guide or manual destination.
    local last = points[#points]
    local goal = section.to
    if last.transition or (goal.x - last.wx) ^ 2 + (goal.y - last.wy) ^ 2 > 4 ^ 2 then
        last.required = true
        last.swim = nil -- The exact-destination connector has no mesh proof.
        local target = section.path[#section.path]
        points[#points + 1] = {
            c = goal.c,
            wx = goal.x,
            wy = goal.y,
            mapID = target.mapID,
            x = target.x,
            y = target.y,
            z = section.height,
            ground = true,
        }
    end
    points[1].required, points[#points].required = true, true
    return points
end

-- ============================================================
-- Active section refinement
-- ============================================================

-- Cache a single immutable projection for a repeated query. A guide may
-- insert an approach in its own array, never in the cached one.
local cached
local function CopyPoints(points)
    local copy = {}
    for i, point in ipairs(points) do copy[i] = point end
    return copy
end

function Ground.Draw(job, addon, section, ctx, callback)
    if job.drawCurrent and not job.drawCurrent() then return callback(nil, "ground_obsolete") end
    local nav = job.nav
    local a, b = section.from, section.to
    local opts = nav:QueryOpts(ctx)
    local rough = Finite(opts.rough) and opts.rough or 0
    local continent = nav:Ensure(a.c, true, rough)
    stats.continent = a.c
    stats.requestedRough = rough
    if not continent then
        stats.terrain = "loading"
        stats.effectiveRough = nil
        if (job.drawLoadPasses or 0) < 2 and (not nav.Pending or nav:Pending() > 0) then
            job.drawLoadPasses = (job.drawLoadPasses or 0) + 1
            stats.loadWaits = stats.loadWaits + 1
            Schedule(job, Barrier, function() Ground.Draw(job, addon, section, ctx, callback) end, "awp_load")
        else
            stats.terrain = "unavailable"
            local pending = nav.Pending and nav:Pending() > 0
            callback(nil, pending and "ground_load_pending" or "no_data")
        end
        return
    end
    local ax, ay = nav.HubSpot(continent, a, a.x, a.y)
    local bx, by = nav.HubSpot(continent, b, b.x, b.y)
    local variant = continent.rough and continent.rough[rough]
    local effective = rough == 0 and 0 or variant and rough or 0
    stats.effectiveRough = effective
    stats.terrain = rough ~= 0 and variant == false and "variant_unavailable" or "ready"
    opts.z, opts.zb = Ground.Height(a.c), section.height
    section.startHeight = opts.z
    local key = table.concat({ a.c, ax, ay, bx, by, b.x, b.y, section.path[#section.path].mapID,
        tostring(opts.z), tostring(opts.zb),
        tostring(opts.level), tostring(opts.faction), opts.mode, tostring(opts.drops.tier),
        tostring(rough), tostring(effective), tostring(addon.World.generation), section.routeMaps,
        table.concat(section.maps, ",") }, "|")
    if cached and cached.key == key and cached.nav == nav and cached.variant == variant then
        stats.cacheHits = stats.cacheHits + 1
        return callback(CopyPoints(cached.points))
    end
    Schedule(job, function()
        if job.drawCurrent and not job.drawCurrent() then return nil, "ground_obsolete" end
        stats.draws = stats.draws + 1
        local result = nav:Route(continent, { ax, ay }, { bx, by }, opts)
        if job.cancelled then return end
        return Convert(addon, nav, section, result)
    end, function(points, reason)
        if points then
            cached = { key = key, nav = nav, variant = variant, points = points }
            points = CopyPoints(points)
        end
        callback(points, reason)
    end, "line")
end

function Ground.GetDiagnostics()
    return string.format(
        "terrain=%s continent=%s requestedRough=%s effectiveRough=%s draws=%d cacheHits=%d priceWaits=%d loadWaits=%d",
        tostring(stats.terrain), tostring(stats.continent), tostring(stats.requestedRough),
        tostring(stats.effectiveRough),
        stats.draws, stats.cacheHits, stats.priceWaits, stats.loadWaits)
end

-- ============================================================
-- Floor and crossing checks
-- ============================================================

-- A lift may move almost vertically. XY arrival on the boarding deck
-- cannot complete the ride. Where player height is missing, require
-- movement down the path *after* the exit before releasing the stop.
function Ground.CanAdvance(walk, z)
    local to = walk.to
    local vertical = to.transition == "lift" or to.transition == "drop"
    if not z or not to.z then return not vertical end
    local tolerance = 10
    if vertical then
        local rise = math.abs(to.z - walk.from.z)
        tolerance = math.min(5, math.max(1, rise * .4))
        if IsFalling and IsFalling() then return false end
    end
    return math.abs(z - to.z) <= tolerance
end

function Ground.PassedExit(state, record, walk, x, y, z)
    if z and not Ground.CanAdvance(walk, z) or IsFalling and IsFalling() then
        state.exitWalk = nil
        return false
    end
    -- Dense turns just beyond the landing can be less than a yard
    -- apart. Look only down the contiguous path to the next stop.
    local index, distance = record.currentLegIndex, 0
    local progress
    if (x - walk.from.wx) ^ 2 + (y - walk.from.wy) ^ 2 > 6 ^ 2 then
        for i = index + 1, math.min(index + 16, #record.legs) do
            local w = record.legs[i].walking
            if not w or w.group ~= walk.group or w.to.transition or distance > 25 then break end
            local dx, dy = x - w.from.wx, y - w.from.wy
            local along = dx * w.ux + dy * w.uy
            if along >= 0 and along <= w.length and distance + along > 4
                and math.abs(dx * w.uy - dy * w.ux) <= 4 then
                progress = distance + along
                break
            end
            if w.required then break end
            distance = distance + w.length
        end
    end
    local confirmed = progress and state.exitWalk == walk and progress > state.exitAlong
    state.exitWalk, state.exitAlong = progress and walk, progress
    return confirmed
end
