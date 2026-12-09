-- Exercise QuestieDB's actual publication and withdrawal paths. AWP should
-- read changed values after one refresh, including previously cached misses.
local nativePath = dofile("tests/native_path.lua")
local f = dofile("tests/daylight_fixture.lua")
local NS = AzerothWaypointNS
NS.ADDON_NAME = "AzerothWaypoint"
NS.IsAddonLoaded = function(name) return name == "QuestieDB" end
local overlay, updateQuest
local database = {
    config = { entityTypes = { { name = "Quest" } } },
    flavor = "forever",
    Meta = {
        normalize = { field = function(_, _, value) return value end },
        Quest = { keys = { name = 1 }, fieldCount = 1, types = { "string" }, names = { "name" } },
    },
    Quest = {
        SetOverlay = function(rows) overlay = rows end,
        Get = function(id, key) return key == "name" and overlay and overlay[id] and overlay[id][1] end,
    },
}
local registry = assert(loadfile(nativePath("forever", "QuestieDB/src/corrections/registry.lua")))("QuestieDB", database)
local registrar = registry.GetRegistrar("Provider")
rawset(_G, "GetLibQuestieDB", function() return database end)
hooksecurefunc = function(owner, key, hook)
    local original = owner[key]
    owner[key] = function(...)
        original(...); hook(...)
    end
end
Questie = { API = { RegisterForQuestUpdates = function(callback) updateQuest = callback end } }
C_QuestLog = { IsOnQuest = function() return false end }
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("integrations/external_waypoint_sources.lua"))()
assert(loadfile("integrations/questie.lua"))()
f.Fire("PLAYER_LOGIN")
f.Flush()
assert(NS.ResolveQuestTitle(10) == nil)
registrar.Set("Quest", "Learned", { [10] = { [1] = "Learned quest" } })
registrar.Set("Quest", "Learned", { [10] = { [1] = "Corrected quest" } })
assert(#f.pending == 1)
f.Flush()
assert(NS.ResolveQuestTitle(10) == "Corrected quest")
local other = NS.ResolveQuestPresentation(20, "Other")
local initial = NS.ResolveQuestPresentation(10, "Point")
updateQuest(10, 1)
updateQuest(10, 2)
assert(#f.pending == 1)
f.Flush()
assert(NS.ResolveQuestPresentation(10, "Point") ~= initial)
assert(NS.ResolveQuestPresentation(20, "Other") == other, "An unrelated quest lost its cached presentation")
registrar.Set("Quest", "Learned", nil)
f.Flush()
assert(NS.ResolveQuestTitle(10) == nil, "Withdrawing a correction kept its stale title")
registrar.RegisterRuntimeCorrection("Quest", "Late", function() return { [10] = { [1] = "Applied" } } end)
assert(#f.pending == 0 and NS.ResolveQuestTitle(10) == nil)
registrar.Apply()
f.Flush()
assert(NS.ResolveQuestTitle(10) == "Applied")
print("QuestieDB data corrections, withdrawals, registration/apply and per-quest progress invalidation passed")
