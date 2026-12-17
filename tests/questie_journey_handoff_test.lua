-- Run the installed Journey row builders and tracker menu through AWP's real
-- TomTom hook and manual queues. Stub the quest records and the game UI.
local nativePath = dofile("tests/native_path.lua")
local loadMethod = dofile("tests/guide_parity/native_function.lua")
local function LoadQuestie(file)
    return assert(loadfile(nativePath("forever", "Questie/" .. file)))()
end
local f = dofile("tests/route_planning_fixture.lua")("direct", true)
local NS = f.NS
local mapID, areaID = 1412, 215
local ready, eligible, published, mapClicks = false, true, 0, 0
local quest = { Id = 10, Starts = { GameObject = { 52 } }, Finisher = { NPC = { 77 } } }
local npc = {
    id = 77,
    name = "The Hunter",
    minLevel = 10,
    maxLevel = 10,
    spawns = { [areaID] = { { 25, 50 }, { 60, 67 } } }
}
local object = { id = 52, name = "Supply Crate", spawns = { [areaID] = { { 33, 41 } } } }
local controlDown, shiftDown = true, false
local pinScripts = {}
local pinCallbacks = {
    _QuestieFrame = pinScripts,
    WaypointHover = {},
    WorldMapFrame = { IsShown = function() return true end },
    IsModifierKeyDown = function() return controlDown or shiftDown end,
    IsControlKeyDown = function() return controlDown end,
    IsShiftKeyDown = function() return shiftDown end,
    ChatEdit_GetActiveWindow = function() end,
}
loadMethod("forever", "Questie/Modules/FramePool/QuestieFrame.lua", "_QuestieFrame.OnClick", pinCallbacks)
loadMethod("forever", "Questie/Modules/Map/Waypoints/WaypointHover.lua", "WaypointHover.Click", pinCallbacks)
local nativePinClick = pinScripts.OnClick
local display = { enrichment = quest, Objectives = {} }
local objectives = { { text = "Wolves slain: 1/6" }, { text = "Hides collected: 2/4" } }
local function Noop() end
local function Empty() return {} end
local function Name(id) return id == 10 and "The Hunt" or "Gathering Supplies" end
local function Position() return { 25, 50 }, areaID, npc.name end
local function OpenMap() mapClicks = mapClicks + 1 end
local validObjectives = {}
local modules = {
    QuestieFrame = { private = pinScripts },
    l10n = function(text) return text end,
    JourneyIcon = { ARROW = "arrow", HIDDEN = "hidden", MAP = "map", Set = Noop },
    JourneyQuestCategories = {
        Get = function() return "log" end,
        GetStatus = Noop,
        ChoosePrerequisite = Noop,
        GetStartIcon = function() return "start" end,
        GetCompleteIcon = function() return "end" end,
    },
    QuestieDB = {
        GetNPC = function(_, id) if id == npc.id then return npc end end,
        GetObject = function(_, id) if id == object.id then return object end end,
        IsDoableVerbose = function() return true, nil, nil, {} end,
        QueryQuestSingle = function(_, field) if field == "questLevel" or field == "requiredLevel" then return 10 end end,
        IsDailyQuest = Noop,
        IsWeeklyQuest = Noop,
        IsMonthlyQuest = Noop,
        IsRepeatable = Noop,
        IsDungeonQuest = Noop,
        IsRaidQuest = Noop,
        IsPvPQuest = Noop,
        GetNextQuestInChain = Noop,
    },
    QuestieLib = { GetColoredQuestName = function(_, id) return Name(id) end, GetEffectiveQuestLevel = Noop, GetRankMarkup = Noop },
    QuestieJourneyUtils = { CreateObjectiveText = function() return "" end },
    QuestieMap = { GetFramesForQuest = Empty },
    QuestieCorrections = { hiddenQuests = {} },
    QuestieQuest = { HideQuest = OpenMap },
    QuestiePopup = { Dialogs = {} },
    QuestieReputation = { GetReputationReward = Noop },
    QuestXP = { GetQuestLogRewardXP = Noop },
    JourneyNeededFor = { GetQuestIds = Empty, GetQuestItemIds = Empty },
    JourneyPrerequisites = { GetAllOf = Empty, GetOneOf = Empty, GetForFaction = Empty },
    JourneyRawData = { AddRows = Noop },
    JourneyDetails = { AddSection = Noop, GetFactText = tostring },
    JourneyLinks = { Link = function(row) return row end, GetQuestSteps = function() return {}, {} end, GetItemSteps = Empty },
    JourneyNameColors = { Npc = function(_, name) return name end, Object = tostring },
    ManualNotes = { GetMap = function() return mapID end, IsShown = Noop, OpenMap = OpenMap, Show = OpenMap },
    ZoneDB = {
        GetUiMapIdByAreaId = function(_, area)
            assert(area == areaID); return mapID
        end,
        GetZoneName = tostring
    },
    DistanceUtils = { GetNearestObjective = Position, GetNearestSpawnForQuest = Position },
    TrackerUtils = { IsTomTomAvailable = function() return true end },
    TrackerData = { GetQuest = function(id) return id == quest.Id and display or nil end },
    TrackerMapEligibility = {
        RefreshAndGetCapabilities = function(id, original)
            if eligible and id == quest.Id and original == quest then
                return display, { canNavigateQuest = true, objectives = validObjectives }
            end
        end
    },
}
QuestieLoader = {
    _modules = modules,
    ImportModule = function(_, key)
        modules[key] = modules[key] or {}; return modules[key]
    end,
    CreateModule = function(self, key) return self:ImportModule(key) end,
}
Questie = {
    API = { isReady = true },
    icons = {},
    Colorize = function(_, text) return text end,
    db = { char = { hidden = {}, journey = {} }, profile = { showQuestIDs = {} } }
}
NS.IsAddonLoaded = function(name) return name == "Questie" end
strtrim, UnitLevel = tostring, function() return 10 end
C_QuestLog = {
    GetTitleForQuestID = Name,
    IsOnQuest = function() return true end,
    ReadyForTurnIn = function() return ready end,
    GetQuestObjectives = function() return objectives end
}
local uid = {}
TomTom = {
    AddWaypoint = function(_, map, x, y, opts)
        published = published + 1
        uid[1], uid[2], uid[3], uid.title, uid.from = map, x, y, opts.title, opts.from
        return uid
    end,
    RemoveWaypoint = Noop,
}
for _, method in ipairs({ "TrackerUtils:SetTomTomTarget", "TrackerUtils.SetQuestTomTomTarget" }) do
    loadMethod("forever", "Questie/Modules/Tracker/TrackerUtils.lua", method, modules)
end
LoadQuestie("Modules/Tracker/LinePool/TrackerMenu.lua")
local entityPage = LoadQuestie("Modules/Journey/Details/JourneyEntityDetails.lua")
local questPage = LoadQuestie("Modules/Journey/Details/JourneyQuestDetails.lua")
for _, name in ipairs({ "state", "items", "routing", "policy" }) do
    assert(loadfile("bridge/routing/queues/" .. name .. ".lua"))()
end
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("core/quest_text.lua"))()
assert(loadfile("integrations/external_waypoint_sources.lua"))()
assert(loadfile("integrations/questie.lua"))()
local boundPinClick = assert(pinScripts.OnClick)
assert(boundPinClick ~= nativePinClick, "Questie icons allocated before login would miss the click context")
assert(loadfile("bridge/routing/carrier_tomtom.lua"))()
NS.InstallExternalTomTomHooks()
f.event("ADDON_LOADED", "AzerothWaypoint")
f.drain()
assert(pinScripts.OnClick == boundPinClick, "Questie's icon script was wrapped twice")
local function Follow(callback)
    local count = published
    callback()
    assert(published == count + 1)
    f.drain()
    local record = assert(NS.GetManualAuthority())
    assert(record.mapID == uid[1] and record.x == uid[2] and record.y == uid[3])
    return record
end
local function Presentation(record)
    return NS.ResolveQuestPresentation(record.manualQuestID, record.title, record)
end
local function Footer(page, ...)
    local rows = page.GetRows(...)
    local footer = rows[#rows]
    assert(footer.type == "footer")
    return footer.buttons
end

-- A quest in the log leads to its finisher even while progress is incomplete.
-- Neither opening the map nor hiding a quest publishes a waypoint.
local buttons = Footer(questPage, quest)
buttons[1].onClick()
local _, showMap = entityPage.GetPlace("npc", npc)
showMap()
assert(published == 0 and mapClicks == 2)
local first = Follow(buttons[2].onClick)
local p = Presentation(first)
assert(first.manualQuestID == quest.Id and first.x == .25 and first.y == .50)
assert(p.title == "The Hunt" and p.subtext == npc.name and p.action == nil)
-- Refresh the same-looking footer through Journey's actual pooled-button path.
local details = LoadQuestie("Modules/Journey/Details/JourneyDetails.lua")
local function FooterButton()
    return {
        Text = { SetText = Noop, GetStringWidth = function() return 32 end },
        GetWidth = function() return 60 end,
        SetWidth = Noop,
        SetPoint = Noop,
        Show = Noop,
    }
end
local pooled = FooterButton()
local previousRows = questPage.GetRows(quest)
local view = {
    rows = { previousRows[#previousRows] },
    footer = { SetShown = Noop, buttons = { FooterButton(), pooled } }
}
local nextRows = questPage.GetRows({ Id = 11, Finisher = quest.Finisher })
details.SetRows(view, { nextRows[#nextRows] }, true)
local second = Follow(pooled.onClick)
assert(second.manualQuestID == 11 and Presentation(second).title == "Gathering Supplies")
assert(second.queueID ~= first.queueID or second.queueItemIndex ~= first.queueItemIndex)
assert(NS.RestoreManualQueues())
local saved = f.db.manualQueues.byID[second.queueID].items[second.queueItemIndex].meta
assert(saved.manualQuestID == 11 and saved.questContext.selectedName == npc.name)

-- A different page publishes through the same UID. An unrelated map pin can
-- still be under the pointer when a keyboard or controller activates Journey.
GetMouseFoci = function()
    return { {
        UiMapID = mapID,
        x = 25,
        y = 50,
        data = { Id = 10, Type = "available", QuestData = { Id = 10 } }
    } }
end
for _, target in ipairs({ { "npc", npc }, { "object", object } }) do
    local record = Follow(Footer(entityPage, target[1], target[2].id, Noop)[2].onClick)
    assert(NS.GetExternalWaypointMetadata(uid) == nil and record.manualQuestID == nil)
end
modules.JourneyQuestCategories.Get = function() return "available" end
local starter = Follow(Footer(questPage, quest)[2].onClick)
assert(starter.x == .33 and starter.y == .41 and Presentation(starter).subtext == object.name)
object.spawns = {}
assert(#Footer(questPage, quest) == 1 and published == 5, "Invented a destination without a spawn")

-- Native eligibility owns stale-menu rejection, and its data snapshot owns
-- the correspondence between a tracker objective and the live quest-log row.
local function Objective(source, nativeIndex)
    display.Objectives = { { enrichment = source, NativeIndex = nativeIndex } }
    validObjectives[source] = true
    local entries = {}
    modules.TrackerMenu.addTomTomOptionForObjective(entries, quest, source)
    return entries[1].func
end
local ordinary = Objective({ questId = 10, Index = 1, Type = "monster" }, 2)
local chosen = Follow(ordinary)
assert(chosen.questContext.objectiveIndex == 2 and Presentation(chosen).title == objectives[2].text)
local special = Objective({ questId = 10, Index = 65, isSpecial = true, RealObjectiveIndex = 2 })
local linked = Follow(special)
assert(linked.questContext.objectiveIndex == 2 and Presentation(linked).subtext == "The Hunt")
for _, source in ipairs({ { questId = 10, isSpecial = true, Index = 65 }, { questId = 10, Index = 1 } }) do
    local unlinked = Follow(Objective(source))
    assert(unlinked.questContext.objectiveIndex == nil and Presentation(unlinked).title == npc.name)
end
objectives[2] = nil
local missing = Follow(special)
assert(Presentation(missing).objectiveIndex == nil and Presentation(missing).title == npc.name)
eligible = false
local count = published
ordinary()
assert(published == count)
eligible = true
local wide = Follow(function() assert(modules.TrackerUtils.SetQuestTomTomTarget(quest.Id, quest)) end)
assert(wide.manualQuestID == quest.Id and Presentation(wide).subtext == objectives[1].text)
ready = true
NS.InvalidateQuestPresentation(quest.Id)
assert(Presentation(wide).title == "Turn in 'The Hunt'")
modules.DistanceUtils.GetNearestSpawnForQuest = function() error("native click failed") end
local ok, reason = pcall(modules.TrackerUtils.SetQuestTomTomTarget, quest.Id, quest)
assert(not ok and reason:find("native click failed", 1, true))
GetMouseFoci = Empty
local generic = Follow(function() modules.TrackerUtils:SetTomTomTarget(npc.name, areaID, 25, 50) end)
assert(generic.manualQuestID == nil, "A failed click leaked its quest into the next waypoint")

-- The native icon factory binds OnClick once. A patrol forwards through that
-- same script, and a pooled icon can represent a different objective later.
IsControlKeyDown = pinCallbacks.IsControlKeyDown
local pin = {
    UiMapID = mapID,
    x = 25,
    y = 50,
    data = {
        Id = 10,
        Type = "monster",
        QuestData = quest,
        Name = npc.name,
        ObjectiveIndex = 1,
        ObjectiveData = { questId = 10, Type = "monster", Id = npc.id }
    },
    GetScript = function(_, event)
        assert(event == "OnClick"); return boundPinClick
    end,
}
local function ClickPatrol()
    Questie.db.char._tom_waypoint = nil
    pinCallbacks.WaypointHover.Click("LeftButton")
end
Questie.db.char._tom_waypoint = nil
GetMouseFoci = function() return { pin } end
local direct = Follow(function() boundPinClick(pin, "LeftButton") end)
assert(direct.manualQuestID == 10 and direct.questContext.objectiveIndex == 1)
pinCallbacks.hoveredOn, pinCallbacks.hovered = "map", { owner = pin, data = pin.data }
GetMouseFoci = function() return { pinCallbacks.WorldMapFrame } end
local patrol = Follow(ClickPatrol)
assert(patrol.manualQuestID == direct.manualQuestID and patrol.x == direct.x and patrol.y == direct.y)
assert(patrol.questContext.objectiveIndex == 1 and patrol.questContext.entityID == npc.id
    and patrol.questContext.objectiveType == "monster" and patrol.questContext.selection == "objective")

-- A recycled icon must be rejected for the old patrol and read at the moment
-- it is clicked for the new one. The native toggle still clears the waypoint.
pin.data = { Id = 11, Type = "monster", QuestData = { Id = 11 }, Name = npc.name, ObjectiveIndex = 2 }
count = published
ClickPatrol()
assert(published == count, "Reused icon accepted a stale patrol click")
pinCallbacks.hovered.data = pin.data
local recycled = Follow(ClickPatrol)
assert(recycled.manualQuestID == 11 and recycled.questContext.objectiveIndex == 2)
pinCallbacks.WaypointHover.Click("LeftButton")
assert(published == count + 1 and Questie.db.char._tom_waypoint == false, "Native waypoint toggle changed")

-- Non-quest icons must clear the previous handoff's metadata even on a reused
-- TomTom UID, including when some other quest icon is under the pointer.
GetMouseFoci = function()
    return { { UiMapID = mapID, x = 25, y = 50, data = { Id = 10, QuestData = quest } } }
end
pin.data = { Type = "manual", Name = npc.name }
pinCallbacks.hovered.data = pin.data
assert(Follow(ClickPatrol).manualQuestID == nil and NS.GetExternalWaypointMetadata(uid) == nil)
-- The click context expires before the next waypoint publisher runs.
GetMouseFoci = Empty
assert(Follow(function() modules.TrackerUtils:SetTomTomTarget(npc.name, areaID, 60, 67) end).manualQuestID == nil)
count, controlDown, shiftDown = published, false, false
ClickPatrol()
assert(published == count, "Plain map click published a waypoint")
print("Installed Questie Journey, tracker and patrol clicks preserve their TomTom handoff and queue identity")
