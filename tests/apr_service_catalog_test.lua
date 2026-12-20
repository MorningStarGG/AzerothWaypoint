-- Bound the work scheduled by a nearby search against both real APR catalogs.
-- Freeze the profiling clock to measure the operation limit independently of CPU speed.
local root = dofile("tests/native_path.lua")("forever", "APR/APR-Core/libs/LibAPRNavigation-1.0/")
local f = dofile("tests/daylight_fixture.lua")
for _, name in ipairs({ "core/core", "core/scheduling", "core/service_search", "integrations/guides/source_runtime",
    "integrations/guides/apr/navigation", "integrations/guides/apr/services" }) do
    dofile(name .. ".lua")
end
local NS = AzerothWaypointNS
local search = NS.Internal.ServiceSearch
local lib = { Instance = {}, BeginModule = function() return true end }
LibStub = function() return lib end
dofile(root .. "Services.lua")
dofile(root .. "Conditions.lua")
local character = { class = "HUNTER", faction = "Alliance", level = 80, mapID = 84 }
debugprofilestop = function() return 0 end
local published = 0
function NS.RequestManualRoute(_, _, _, _, meta)
    assert(meta.sourceAddon == "APR")
    published = published + 1
    return true
end

for _, client in ipairs({ "retail", "forever" }) do
    dofile(root .. "Data/" .. client .. "/Services.lua")
    local data = setmetatable({
        profile = client,
        config = {},
        env = { getCharacter = function() return character end, getSkillLevel = function() return 100 end },
        waypointOptions = { guideProviderID = "apr", finalDestination = true }
    }, { __index = lib.Instance })
    APR = { NavigationData = data }
    -- Simulate a single world to isolate the candidate phase from travel ranking.
    function APR:GetNavigationPlayerPosition() return { instanceID = 1, uiMapID = 84, x = .51, y = .47 } end

    function data:NormalizeLocation(point)
        point.instanceID = 1; return point
    end

    local function run(service, subject)
        local before = published
        assert(search.Request(search.Query(service, subject), "apr"))
        f.Flush()
        local stats = NS.Internal.APRNavigation.lastServiceSearch
        assert(stats.status == "ready" and published == before + 1)
        return stats.callbacks
    end
    local cold, warm = run("repair"), run("repair")
    assert(cold <= (client == "retail" and 12 or 30) and warm < cold)
    assert(run("trainer", "leatherworking") <= cold)
    if client == "forever" then assert(run("pettrainer") <= cold) end
    print("APR " .. client .. " repair search callbacks", cold, warm)
end
