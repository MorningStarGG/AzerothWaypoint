local NativePath = dofile("tests/native_path.lua")
local source = assert(io.open(NativePath("forever", "Questie/Modules/Tracker/QuestieTracker.lua"), "r"))
local text = source:read("*a"); source:close()
local method = assert(text:match("(function QuestieTracker:UpdateHeight%(%)%s.-\nend)"),
    "Native tracker height method changed")
local writes = 0
local function Frame(height)
    return {
        height = height,
        GetHeight = function(self) return self.height end,
        SetHeight = function(self, value)
            self.height = value; writes = writes + 1
        end,
        GetTop = function() error("Native height depends on unresolved screen position") end,
        GetBottom = function() error("Native height depends on unresolved screen position") end
    }
end
local base, header, viewport, child = Frame(25), Frame(20), Frame(25), Frame(25)
viewport.ScrollChildFrame = child
local lines = {}
local pool = {
    GetCurrentLine = function() return lines[#lines] end,
    GetHighestIndex = function() return #lines end,
    GetLine = function(i) return lines[i] end
}
local tracker = {}
local questie = {
    db = {
        profile = { trackerFontSizeZone = 12, trackerHeightRatio = .35, TrackerHeight = 160, trackerHeaderEnabled = true },
        char = { isTrackerExpanded = true }
    }
}
local fn = assert(loadstring(method))
setfenv(fn, setmetatable({
    QuestieTracker = tracker,
    Questie = questie,
    trackerHeaderFrame = header,
    trackerBaseFrame = base,
    trackerQuestFrame = viewport,
    TrackerBaseFrame = {},
    TrackerLinePool = pool,
    GetScreenHeight = function() return 1000 end
}, { __index = _G }))
fn()
tracker:UpdateHeight()
assert(writes == 0, "Native empty expanded pass now writes geometry; review AWP's capture policy")
questie.db.char.isTrackerExpanded = false
tracker:UpdateHeight()
assert(writes == 3 and base.height == 35 and child.height == 35, "Native empty collapsed geometry contract changed")
questie.db.char.isTrackerExpanded = true
for _, height in ipairs({ 18, 23, 31 }) do
    local row = Frame(height); row.label = { GetStringHeight = function() return height end }; lines[#lines + 1] = row
end
lines[3].mode = "zone"
tracker:UpdateHeight()
assert(child.height == 72 and base.height == 112 and viewport.height == 72, "Native row-height sum changed")
local config = assert(loadfile(NativePath("forever", "QuestieDB/src/config.lua")))()
assert(config.minSupportedContract <= 4 and config.contractVersion >= 4,
    "Installed QuestieDB no longer supports AWP's consumer contract")
print("Installed Questie empty/expanded/collapsed and row-height contracts, and QuestieDB consumer contract 4 passed")

-- Exercise the installed lookup and distance resolver through AWP's fallback.
-- The quest is already loaded, as it would be for a tracked objective.
local questID, dungeonArea, entranceArea, outsideMap = 1234, 209, 130, 1421
local objective = { spawnList = { { Name = "Quest object", Spawns = { [entranceArea] = { { 60, 68 } } } } } }
local cachedQuest = {
    Objectives = { objective },
    SpecialObjectives = {},
    IsComplete = function() return 0 end,
}
local db = { QueryQuest = function() return nil end }
local loadNative = dofile("tests/guide_parity/native_function.lua")
loadNative("forever", "Questie/Database/QuestieDB.lua", "QuestieDB.GetQuest",
    { QuestieDB = db, _QuestieDB = { questCache = { [questID] = cachedQuest } } })

local modules = {
    QuestieDB = db,
    ZoneDB = {
        GetUiMapIdByAreaId = function(_, area)
            if area == entranceArea then return outsideMap end
        end,
        GetDungeonLocation = function(_, area)
            if area == dungeonArea then return { { entranceArea, 40, 70 } } end
        end,
    },
    QuestieLib = { Euclid = function(x, y, dx, dy) return math.sqrt((x - dx) ^ 2 + (y - dy) ^ 2) end },
    HBD = {
        GetPlayerWorldPosition = function() return 50, 60, 0 end,
        GetWorldCoordinatesFromZone = function(_, x, y, map)
            if map == outsideMap then return x * 100, y * 100, 0 end
        end,
    },
}
_G.QuestieLoader = {
    _modules = modules,
    CreateModule = function(_, name)
        modules[name] = {}; return modules[name]
    end,
    ImportModule = function(_, name) return assert(modules[name]) end,
}
_G.Questie = { API = { isReady = true }, Debug = function() end }
assert(loadfile(NativePath("forever", "Questie/Modules/Libs/DistanceUtils.lua")))()
_G.AzerothWaypointNS = {
    IsWoWForever = function() return true end,
    IsAddonLoaded = function(name) return name == "Questie" end,
    Internal = { QuestData = { Register = function() end, RequestRefresh = function() end } },
    RegisterExternalWaypointSource = function() end,
}
_G.CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
assert(loadfile("integrations/questie.lua"))()
local resolve = AzerothWaypointNS.Internal.QuestieData.ResolveDestination
local map, x, y, sourceName = resolve(questID)
assert(map == outsideMap and x == .60 and y == .68 and sourceName == "questie_live_destination",
    "AWP did not get the quest point through the installed Questie lookup")
objective.spawnList[1].Spawns = { [dungeonArea] = { { -1, -1 } } }
map, x, y = resolve(questID)
assert(map == outsideMap and x == .40 and y == .70, "AWP did not use Questie's dungeon entrance")
assert(resolve(questID + 1) == nil, "A missing Questie quest produced a point")
print("Installed Questie fallback for outdoor objectives, dungeon entrances and missing quests passed")
