local make = assert(loadfile("tests/route_planning_fixture.lua"))()
local f = make("direct", true)
local NS = f.NS
local mapID, x, y, questID = 1412, .25, .50, 10

NS.IsAddonLoaded = function(name) return name == "Questie" end
Questie = { API = { isReady = true } }
C_QuestLog = {
    GetTitleForQuestID = function() return "The Hunt" end,
    IsOnQuest = function() return false end,
    ReadyForTurnIn = function() return false end,
}
for _, name in ipairs({ "state", "items", "routing", "policy" }) do
    assert(loadfile("bridge/routing/queues/" .. name .. ".lua"))()
end
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("integrations/external_waypoint_sources.lua"))()
assert(loadfile("integrations/questie.lua"))()

local uid = {}
TomTom = {
    AddWaypoint = function(_, map, px, py, opts)
        uid[1], uid[2], uid[3], uid.title, uid.from = map, px, py, opts.title, opts.from
        return uid
    end
}
assert(loadfile("bridge/routing/carrier_tomtom.lua"))()
NS.InstallExternalTomTomHooks()

local function Click(starterType)
    GetMouseFoci = function()
        return { {
            UiMapID = mapID,
            x = x * 100,
            y = y * 100,
            data = {
                Id = questID,
                QuestData = { Id = questID },
                Type = "available",
                StarterType = starterType,
                Name = "Supply Crate"
            }
        } }
    end
    TomTom:AddWaypoint(mapID, x, y, { title = "Supply Crate", from = "Questie" })
    f.drain()
    local record = assert(NS.GetManualAuthority())
    assert(record.mapID == mapID and record.x == x and record.y == y and record.backend == "direct")
    return record
end

local first = Click("itemFromObject")
assert(NS.ResolveQuestPresentation(questID, first.title, first).subtext == "Get the quest item from Supply Crate")
local second = Click("Object")
assert(second.queueID == first.queueID)
assert(NS.ResolveQuestPresentation(questID, second.title, second).subtext == "Interact with Supply Crate")
local saved = assert(f.db.manualQueues.byID[second.queueID]).items[1].meta.questContext
assert(saved.starterKind == "object" and saved.starterName == "Supply Crate")
assert(NS.RestoreManualQueues())
local restored = assert(NS.RouteQueueInternal.GetManualQueueState().byID[second.queueID]).items[1].meta.questContext
assert(restored.starterKind == "object" and restored.starterName == "Supply Crate")

print("Questie starter waypoint handoff, queue reuse and restoration passed")
