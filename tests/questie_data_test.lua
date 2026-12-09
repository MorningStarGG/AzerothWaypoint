local f = assert(loadfile("tests/daylight_fixture.lua"))()
local NS, loaded = AzerothWaypointNS, {}
NS.IsAddonLoaded = function(name) return loaded[name] == true end
local onQuest, ready = true, false
---@type string?
local name = "The Hunt"
local objectives = { { text = "Wolves slain: 2/6", finished = false } }
C_QuestLog = {
    GetTitleForQuestID = function() return name end,
    IsOnQuest = function() return onQuest end,
    ReadyForTurnIn = function() return ready end,
    GetQuestObjectives = function() return objectives end
}
hooksecurefunc = function(owner, key, hook)
    local original = owner[key]; owner[key] = function(...)
        local a = original(...); hook(...); return a
    end
end
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("integrations/external_waypoint_sources.lua"))()
assert(loadfile("integrations/questie.lua"))()
local data = NS.Internal.QuestieData
local owner = { questContext = { objectiveIndex = 1, entityKind = "Npc", entityID = 77, objectiveType = "monster" } }
local s = NS.ResolveQuestPresentation(10, "Quest", owner)
assert(s.title == "Wolves slain: 2/6" and s.subtext == nil)
for _ = 1, 100 do assert(NS.ResolveQuestPresentation(10, "Quest", owner) == s) end
assert(data.counters.queries == 0)
loaded.Questie = true; Questie = { API = { isReady = false } }
assert(not data.GetStatus().questieReady and not data.GetStatus().databaseReady)
assert(NS.ResolveQuestPresentation(10, "Quest", owner) == s)
loaded.QuestieDB = true
local database = {
    l10n = { onLocaleChanged = {} },
    Quest = {
        SetOverlay = function() end,
        Get = function(_, key)
            if key == "name" then
                return "Localized Quest"
            elseif key == "finishedBy" then
                return { { 77 } }
            elseif key == "startedBy" then
                return { { 77, 78 } }
            end
        end
    },
    Npc = { SetOverlay = function() end, Get = function(id, key) return key == "name" and
        (id == 77 and "The Hunter" or "Other") end }
}
NS.ADDON_NAME = "AzerothWaypoint"
local requests = 0
rawset(_G, "GetLibQuestieDB", function(version, addon, handler)
    assert(version == 6 and addon == NS.ADDON_NAME and handler == nil)
    requests = requests + 1
    return database
end)
f.Fire("ADDON_LOADED", "QuestieDB")
f.Fire("PLAYER_LOGIN")
f.Flush()
assert(requests == 1 and #database.l10n.onLocaleChanged == 1)
loaded.Questie = false
assert(data.GetStatus().databaseReady and not data.GetStatus().questieReady)
do
    local original, bits = database.Npc.Get, bit
    bit = { band = function(value, flag) return math.floor(value / flag) % 2 * flag end }
    database.Enum = { npcFlags = { TRAINER = 16 } }
    local calls = 0
    local trainerFlags = 18
    database.Npc.Get = function(id, key)
        assert(key == "npcFlags"); calls = calls + 1
        return id == 77 and trainerFlags or id == 78 and 2 or nil
    end
    for _ = 1, 10 do assert(data.IsTrainer(77) == true) end
    assert(calls == 1 and data.IsTrainer(78) == false and data.IsTrainer(79) == nil)
    assert(data.IsTrainer(77))
    trainerFlags = 0
    database.Quest.SetOverlay({})
    assert(data.IsTrainer(77), "A non-NPC correction discarded the trainer cache")
    database.Npc.SetOverlay({})
    assert(data.IsTrainer(77) == false, "Trainer flags stayed stale after NPC publication")
    database.l10n.onLocaleChanged[1]("deDE")
    assert(#f.pending == 1)
    f.Flush()
    database.Npc.Get, bit = original, bits
end
name, ready = nil, true; NS.InvalidateQuestPresentation(10)
s = NS.ResolveQuestPresentation(10, "Quest", {})
assert(s.title == "Turn in 'Localized Quest'" and s.subtext == "Talk to The Hunter")
onQuest, ready = false, false
local offer = { questContext = { action = "accept" } }
NS.InvalidateQuestPresentation(10)
s = NS.ResolveQuestPresentation(10, "Quest", offer)
assert(s.title == "Accept 'Localized Quest'" and s.subtext == nil, "Ambiguous starter was guessed")
database.Npc.Get = function() error("unavailable") end
offer.questContext.entityKind, offer.questContext.entityID = "Npc", 77
NS.InvalidateQuestPresentation(10)
assert(NS.ResolveQuestPresentation(10, "Quest", offer).subtext == nil)
loaded.Questie = true
Questie.API.isReady = true
QuestieLoader = {
    _modules = {
        QuestieDB = {
            GetQuest = function(id, ...)
                assert(id == 10 and select("#", ...) == 0, "Questie's GetQuest takes only a quest ID")
                return { Id = id }
            end
        },
        DistanceUtils = { GetNearestSpawnForQuest = function() return { 0, 50 }, 215, "Hunter" end },
        ZoneDB = { GetUiMapIdByAreaId = function() return 1412 end }
    }
}
local m, x, y = data.ResolveDestination(10)
assert(m == 1412 and x == 0 and y == .5, "Live destination conversion failed")
GetMouseFoci = function()
    return { {
        UiMapID = 1412,
        x = 25,
        y = 50,
        data = { Id = 10, QuestData = { Id = 10 }, Type = "monster", ObjectiveIndex = 1, ObjectiveTargetId = 77, ObjectiveData = { Type = "monster" } }
    } }
end
local uid = {}
NS.CaptureExternalWaypointMetadata("Questie", uid, 1412, .25, .5)
assert(NS.GetExternalWaypointMetadata(uid).objectiveIndex == 1)
local stale = {}; NS.CaptureExternalWaypointMetadata("Questie", stale, 1412, .5, .5)
assert(NS.GetExternalWaypointMetadata(stale) == nil, "Unrelated pin metadata was adopted")
local extra = { questId = 10, Index = 65, isSpecial = true, RealObjectiveIndex = 2 }
GetMouseFoci = function()
    return { {
        UiMapID = 1412,
        x = 25,
        y = 50,
        data = {
            Id = 10, QuestData = { Id = 10 }, ObjectiveIndex = 0, ObjectiveData = extra }
    } }
end
uid.title = "Scout the camp"
NS.CaptureExternalWaypointMetadata("Questie", uid, 1412, .25, .5)
assert(NS.GetExternalWaypointMetadata(uid).objectiveIndex == 2)
extra.RealObjectiveIndex = nil
NS.CaptureExternalWaypointMetadata("Questie", uid, 1412, .25, .5)
local unlinked = NS.GetExternalWaypointMetadata(uid)
assert(unlinked.objectiveIndex == nil and unlinked.selection == "objective" and unlinked.selectedName == uid.title)
GetMouseFoci = function()
    return { {
        UiMapID = 1412,
        x = 25,
        y = 50,
        data = {
            Id = 10,
            QuestData = { Id = 10 },
            Type = "item",
            ObjectiveIndex = 1,
            ObjectiveTargetId = 77,
            ObjectiveData = { Type = "item", Id = 99 }
        }
    } }
end
local droppedItem = {}; NS.CaptureExternalWaypointMetadata("Questie", droppedItem, 1412, .25, .5)
assert(NS.GetExternalWaypointMetadata(droppedItem).entityID == 99, "Dropping NPC became item identity")
local finishers = { { 77, 78 } }
---@type table<number, table?>
local npcFactions = { [77] = { "A", n = 1 }, [78] = { "H", n = 1 } }
local faction, factionReads = "Alliance", 0
UnitFactionGroup = function(unit)
    assert(unit == "player"); return faction
end
database.Quest.Get = function(_, key)
    if key == "finishedBy" then return finishers end
end
database.Npc = {
    Get = function(id) return id == 77 and "The Hunter" or "Other" end,
    GetAll = function(id, fields)
        assert(#fields == 1 and fields[1] == "friendlyToFaction")
        factionReads = factionReads + 1
        return npcFactions[id]
    end,
}
local function CheckFinisher(expected)
    local kind, entity, reason = data.GetRoleEntity(10, "turnin")
    if expected then
        assert(kind == "Npc" and entity == expected)
    else
        assert(kind == nil and entity == nil and reason == "ambiguous")
    end
end
CheckFinisher(77)
faction = "Horde"
CheckFinisher(78)
faction = "Alliance"
npcFactions[77] = { "AH", n = 1 }
CheckFinisher(77)
npcFactions[77] = { n = 1 }
CheckFinisher(77)
npcFactions[77] = nil
CheckFinisher(nil)
npcFactions[77], npcFactions[78] = { "A", n = 1 }, { "A", n = 1 }
CheckFinisher(nil)
npcFactions[78] = { "H", n = 1 }
finishers = { { 77, 78 }, { 51 } }
CheckFinisher(nil)
finishers = { { 77, 78 } }
faction = "Neutral"
CheckFinisher(nil)
faction = "Alliance"
finishers = { { 78 } }
local reads = factionReads
CheckFinisher(78)
assert(factionReads == reads, "A single recipient does not need a faction lookup")
finishers = { { 77, 78 } }
name, onQuest, ready = "The Hunt", true, true
NS.InvalidateQuestPresentation(10)
local turnin = {}
local presentation = NS.ResolveQuestPresentation(10, "The Hunt", turnin)
assert(presentation.subtext == "Talk to The Hunter")
reads = factionReads
for _ = 1, 100 do assert(NS.ResolveQuestPresentation(10, "The Hunt", turnin) == presentation) end
assert(factionReads == reads, "Cached presentation reread NPC faction data")
NS.Internal.GuideQuestSelection = {
    GetVerifiedQuestActor = function() return 78, "Other" end,
    GetDialogRevision = function() return 1 end
}
assert(NS.ResolveQuestPresentation(10, "The Hunt", turnin).subtext == "Talk to Other")
assert(factionReads == reads, "Live quest dialogue did not take precedence")
turnin.questContext = { questID = 10, action = "turnin", entityKind = "Npc", entityID = 77 }
assert(NS.ResolveQuestPresentation(10, "The Hunt", turnin).subtext == "Talk to The Hunter")

local function CaptureStarter(starterType, sourceName)
    GetMouseFoci = function()
        return { {
            UiMapID = 1412,
            x = 25,
            y = 50,
            data = { Id = 10, QuestData = { Id = 10 }, Type = "available", StarterType = starterType, Name = sourceName }
        } }
    end
    local pin = {}
    NS.CaptureExternalWaypointMetadata("Questie", pin, 1412, .25, .5)
    return assert(NS.GetExternalWaypointMetadata(pin))
end

NS.Internal.GuideQuestSelection = nil
onQuest, ready = false, false
NS.InvalidateQuestPresentation(10)
local waypoint = { questContext = CaptureStarter("itemFromMonster", " Timber Wolf ") }
presentation = NS.ResolveQuestPresentation(10, "The Hunt", waypoint)
assert(presentation.title == "Accept 'The Hunt'" and presentation.subtext == "Get the quest item from Timber Wolf")
waypoint.questContext.starterName = "Forest Wolf"
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Get the quest item from Forest Wolf")
waypoint.questContext = CaptureStarter("itemFromObject", "Supply Crate")
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Get the quest item from Supply Crate")
waypoint.questContext.starterKind = "object"
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Interact with Supply Crate")
waypoint.questContext = CaptureStarter("Object", "Ancient Tablet")
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Interact with Ancient Tablet")
assert(CaptureStarter("Object", "MissingName (o_51)").starterName == nil)
assert(CaptureStarter("itemFromObject", nil).starterName == nil)
assert(CaptureStarter(nil, "Quest Giver").starterName == nil)
onQuest = true
NS.InvalidateQuestPresentation(10)
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Wolves slain: 2/6")
ready = true
NS.InvalidateQuestPresentation(10)
assert(NS.ResolveQuestPresentation(10, "The Hunt", waypoint).subtext == "Talk to The Hunter")

-- A refused named contract remains optional throughout the session. Even
-- when the deprecated global exists, continue to the next quest provider.
local refused = dofile("tests/daylight_fixture.lua")
local ns = AzerothWaypointNS
ns.ADDON_NAME = "AzerothWaypoint"
ns.IsAddonLoaded = function(key) return key == "QuestieDB" end
local refusals = 0
rawset(_G, "GetLibQuestieDB", function(version, addon)
    assert(version == 6 and addon == ns.ADDON_NAME)
    refusals = refusals + 1
    return nil, "contract refused"
end)
rawset(_G, "LibQuestieDB", { Quest = { Get = function() return "Wrong contract" end } })
C_QuestLog = {}
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("integrations/external_waypoint_sources.lua"))()
assert(loadfile("integrations/questie.lua"))()
ns.Internal.QuestData.Register("btwquests", { GetQuestName = function() return "Fallback" end })
refused.Fire("ADDON_LOADED", "QuestieDB")
refused.Fire("PLAYER_LOGIN")
refused.Flush()
assert(refusals == 1 and not ns.Internal.QuestieData.GetStatus().databaseReady and ns.ResolveQuestTitle(10) == "Fallback")

print("questie_data_test: passed")
