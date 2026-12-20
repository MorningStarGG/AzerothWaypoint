-- Use APR's real route declarations, locale, step resolution and training helpers.
local path = dofile("tests/native_path.lua")
local root = path("forever", "APR/")
local f = dofile("tests/daylight_fixture.lua")
for _, name in ipairs({ "core/core", "core/quest_data", "core/quest_text", "core/travel_types", "core/service_search",
    "integrations/guides/presentation", "integrations/guides/quest_selection", "integrations/guides/source_runtime",
    "integrations/guides/apr/apr_presentation", "integrations/guides/apr/navigation" }) do
    dofile(name .. ".lua")
end
local NS = AzerothWaypointNS
local adapter, publications = nil, 0
NS.IsAPRLoaded = function() return true end
NS.GetGuideTrackerViewerProviderSettings = function() return { enabled = true } end
NS.RegisterGuideTargetProvider = function(_, provider) adapter = provider end
NS.ScheduleGuideProviderEvaluation = function(_, _, intent)
    assert(not intent, "A passive update requested a guide switch")
    publications = publications + 1
end
C_Map = { GetBestMapForUnit = function() return 2395 end }
C_QuestLog = { IsOnQuest = function() return false end, IsQuestFlaggedCompleted = function() return false end }
dofile("integrations/guides/apr/apr_provider.lua")
local api, presentation = NS.Internal.APRProvider, NS.Internal.APRPresentation
local L = setmetatable({}, { __index = function(_, key) return key end })
local locale = { NewLocale = function() return L end, GetLocale = function() return L end }
LibStub = function() return locale end
local selfFound, now = true, 100
APR = {
    version = "v7.10.0",
    PlayerID = "player",
    RouteQuestStepList = {},
    EXPANSIONS = L,
    GAME_VERSIONS = L,
    CATEGORIES = L,
    PREFAB_TYPES = L,
    RACES = L,
    REPUTATION_TYPE = L,
    Classes = L,
    stepHandlers = {},
    currentStep = {},
    settings = { profile = { enableAddon = true, currentStepShow = false } },
    worldCoordinateConverter = {
        ConvertMapTrigger = function() return {} end,
        ConvertMapCoordinate = function(_, map, x, y) return { mapID = map, x = x, y = y } end
    },
    NavigationData = {
        profile = "retail",
        waypointOptions = { guideProviderID = "apr", finalDestination = true },
        env = { worldToMap = function(_, x, y, map) return map, x / 100, y / 100 end }
    },
    NavigationConstants = { Services = {} },
    Services = { _helpers = { Profile = function() return APR.NavigationData.profile end } }
}
APRData = { player = {} }
function APR:GetRouteSteps(key) return self.RouteQuestStepList[key].steps end

function APR:GetRouteData(key) return self.RouteQuestStepList[key] end

function APR:IsSelfFoundCharacter() return selfFound end

function APR:Contains(list, key) for _, v in ipairs(list or {}) do if v == key then return true end end end

function APR:CanAccessValue() return true end

function APR:GetScenarioStepTarget() end

function APR:GetRouteMapID() return 2395 end

function APR:GetPlayerMapPos(_, y, x) return x / 100, y / 100 end

function APR:GetPlayerParentMapID() return 2395 end

function APR:GetContinent() return 1 end

function APR:GetScenarioZoneInfo() end

function APR:GetMapInfoCached() return { name = "Silvermoon City" } end

function APR:IsInScenarioMap() return true end

function APR:IsStepContextCurrent() return true end

function APR:GetSpellName() return "Midnight Leatherworking" end

function APR.currentStep:AddQuestSteps() end

function GetServerTime() return now end

APR.Arrow = { SetCoord = function() end }
function APR:UpdateStep() end

local function read()
    APR:UpdateStep()
    f.Flush()
    assert(not api.lastError, api.lastError)
    return api.GetSnapshot()
end
local function selectRoute(key, index)
    APR.ActiveRoute = key
    APRData.player[key] = index
    APR.runtimeRouteStep = nil
end
local function native(file) dofile(root .. file .. ".lua") end
native("APR-Core/locales/enUS")
native("APR-Core/utils/StepUtils")
native("APR-Core/features/questing/RouteActions")
native("APR-Core/features/navigation/services/ServiceSearch")
native("APR-Core/features/questing/EventRoutes")
native("APR-Core/features/questing/StepTravelHandlers")
local skips = 0
function APR:SkipQuestStep() skips = skips + 1 end

function APR:SetRouteProgress(key, index) APRData.player[key] = index end

api.InstallHooks()

local function notes()
    local total, suppressed, changed = 0, 0, 0
    local function visit(step)
        if step.SelfFoundNote ~= nil then
            total = total + 1
            local note = APR:GetStepNote(step)
            local result = presentation.ResolveStep(APR, step)
            if not note then
                suppressed = suppressed + 1
                assert(not result.subtext or not result.subtext:find("Auction House", 1, true))
            elseif result.stepKey == "Note" then
                local lines = APR:ResolveStepTextList(note)
                if lines[1].text ~= APR:ResolveStepTextList(step.Note)[1].text then changed = changed + 1 end
                assert(result.title == lines[1].text, result.title)
            end
        end
        for _, value in pairs(step) do if type(value) == "table" then visit(value) end end
    end
    for line in io.lines(root .. "Routes/RouteList_Camelot.xml") do
        local file = line:match('file="(Routes/Forever/.-%.lua)"')
        if file then
            local input = assert(io.open(root .. file, "rb"))
            local source = input:read("*a")
            input:close()
            if source:find("SelfFoundNote", 1, true) then assert(loadstring(source, "@" .. file))() end
        end
    end
    for _, route in pairs(APR.RouteQuestStepList) do visit(route) end
    print("APR Self-Found overrides, suppressed notes, replaced titles", total, suppressed, changed)
    assert(total >= 71 and suppressed >= 18 and changed >= 4)
    local key = "Forever-Alliance-Badlands"
    for i, step in ipairs(APR:GetRouteSteps(key)) do
        if step.SelfFoundNote then
            selectRoute(key, i); break
        end
    end
    local s = read()
    assert(not s.target.title:find("Auction House", 1, true))
    assert(not s.steps[1].rows[1].text:find("Auction House", 1, true))
    selfFound = false
    assert(read().target.title:find("Auction House", 1, true))
    selfFound = true
end
local function training()
    native("Routes/Midnight/Midnight-Eversong-Woods")
    local key = "2393-Eversong-Woods"
    for i, step in ipairs(APR:GetRouteSteps(key)) do
        if step.LearnProfession == 471012 then
            selectRoute(key, i); break
        end
    end
    assert(not read().target)
    local point = { uiMapID = 2393, instanceID = 1, x = 60, y = 40, z = 128 }
    APR.Services.training = {
        profile = "retail",
        step = APR:GetCurrentStep(),
        context = {},
        target = point,
        coord = { mapID = 2393, x = 40, y = 60, z = 128 },
        record = { npcID = 243500, service = "trainer", name = "Talmar", skill = 165, expansion = 11 }
    }
    local s = read()
    assert(s.target and s.target.navigationHeight == 128, "Late trainer position was missed")
    local text = s.steps[1].rows[1].text
    assert(text:find("Talmar") and text:find("Silvermoon City"), text)
    assert(s.target.destinationServiceIcon == "npc_trainer_leatherworking")
    local debug = table.concat(adapter.getDebugLines(), " ")
    assert(debug:find("version=v7.10.0") and debug:find("destination=trainer") and debug:find("trainer=243500")
        and debug:find("height=128"), debug)
    APR.Services.training.record.name = "Other trainer"
    assert(read().steps[1].rows[1].text:find("Other trainer"))
    APR.navigation = { destination = point, _routedStepContext = {} }
    assert(read().target.navigationHeight == 128)
    APR.IsSpellKnown = function() return true end
    api.Schedule("SPELLS_CHANGED")
    assert(not read().target, "Already learned profession kept its target")
    APR.IsSpellKnown = nil
    api.Schedule("SPELLS_CHANGED")
    assert(read().target)
    APR.navigationGeometryRevision = 1
    assert(not read().target, "Stale trainer survived a geometry change")
    APR.Services.training, APR.navigation = nil, nil
    native("Routes/Forever/Alliance/Forever_Alliance_Duskwood")
    APR.NavigationData.profile = "forever"
    key = "Forever-Alliance-Duskwood"
    for i, step in ipairs(APR:GetRouteSteps(key)) do
        if step.LearnSkill and step.LearnSkill.pet then
            selectRoute(key, i); break
        end
    end
    LOCALIZED_CLASS_NAMES_MALE, PET = { HUNTER = "Hunter" }, "Pet"
    APR.Services.training = {
        profile = "forever",
        geometry = 1,
        step = APR:GetCurrentStep(),
        context = {},
        target = point,
        record = { service = "pet", name = "Pet Master", class = "HUNTER" }
    }
    s = read()
    text = s.steps[1].rows[1].text
    assert(text:find("Hunter") and text:find("Pet Master") and text:find("\nPet\n"), text)
    assert(s.target.destinationServiceIcon == "gossip_hunter")
    APR.Services.training = nil
    assert(not read().target)
    APR.NavigationData.profile = "retail"
end
local function professions()
    native("Routes/Forever/Professions/Forever_Profession_fishing_cooking")
    local key = "Forever-Alliance-Profession-fishing-cooking"
    for i, step in ipairs(APR:GetRouteSteps(key)) do
        if step.SkillGoal and step.Note then
            selectRoute(key, i); break
        end
    end
    function APR:GetSkillGoalStepText(rule) return "Cooking " .. rule.rank, false end

    ERR_PLAYER_IS_SELF_FOUND_CANNOT_USE_AUCTION_HOUSE = "Auction House unavailable"
    local rows = read().steps[1].rows
    assert(rows[1].text:find("Cooking") and rows[2].purpose == "warning" and rows[3].kind == "tip")
    selfFound = false
    assert(read().steps[1].rows[2].purpose ~= "warning")
    selfFound = true
end
local function souvenirs()
    native("APR-Core/utils/BuyMerchantUtils")
    native("Routes/Midnight/Midnight-Souvenirs")
    C_Item = { GetItemInfo = function(id) return "Souvenir " .. id end }
    function APR:GetCollectionItemCount(id) return id == 276748 and 1 or 0 end

    local complete
    function GetAchievementInfo(id) return id, "Souvenir Seeker", nil, false end

    function GetAchievementCriteriaInfoByID(_, id) return "Criterion " .. id, nil, id == complete end

    for _, key in ipairs({ "2352-Midnight-Souvenir-Seeker-Founders-Point", "2351-Midnight-Souvenir-Seeker-Razorwind-Shores" }) do
        selectRoute(key, 1)
        complete = APR:GetCurrentStep().BuyMerchant[1].Achievement.criteriaID
        local s, buys = read(), 0
        for _, row in ipairs(s.steps[1].rows) do
            if row.action == "buy" then
                buys = buys + 1
                assert(row.tooltipID == 276749 and not row.questID)
            end
        end
        assert(buys == 1 and s.target and not s.target.semanticQuestID)
        selectRoute(key, 2)
        local goal = read().target
        assert(goal.aprStepKey == "Achievement" and not goal.semanticQuestID)
        complete = APR:GetCurrentStep().Achievement.criteriaID
        assert(goal.title == "Criterion " .. complete)
        api.Schedule("CRITERIA_UPDATE")
        assert(read().steps[1].rows[1].status == "complete")
    end
end
local function transitions()
    native("APR-Core/utils/DungeonUtils")
    native("Routes/Forever/Dungeons/Alliance/Forever_Alliance_Dungeons_Deadmines")
    function APR:GetDungeonDefinition(id) if id == "DM" then return { name = "The Deadmines" } end end

    INSTANCE, ENTER_DUNGEON = "Instance", "Enter %s"
    local key = "Forever-Alliance-Dungeons-Deadmines"
    selectRoute(key, 56)
    local entrance = read().target
    assert(entrance and entrance.mapID == 1415 and entrance.title:find("Deadmines"))
    assert(not entrance.semanticQuestID, "The dungeon inherited a filler quest")
    selectRoute(key, 57)
    assert(not read().target, "An interior NoArrow step kept the entrance active")
    local project = APR.GetPlayerMapPos
    APR.GetPlayerMapPos = function(_, map)
        assert(map == 2022); return .48, .52
    end
    local activeQuest
    C_QuestLog.IsOnQuest = function(id) return id == activeQuest end
    C_QuestLog.ReadyForTurnIn = C_QuestLog.IsOnQuest
    for _, faction in ipairs({ "Alliance", "Horde" }) do
        native("Routes/ExilesReach/ExilesReach_" .. faction)
        key = "1409-Exile's Reach - " .. faction:sub(1, 1)
        local steps = APR:GetRouteSteps(key)
        for i = #steps - 2, #steps - 1 do
            selectRoute(key, i)
            activeQuest = steps[i].Done and steps[i].Done[1]
            local target = read().target
            assert(target and target.mapID == 2022 and target.semanticQuestID == (steps[i].PickUp or steps[i].Done)[1])
        end
        selectRoute(key, #steps)
        assert(not read().target)
    end
    APR.GetPlayerMapPos = project
end
local function events()
    native("Routes/Events/AqirInvasions")
    local key = "Event-AqirInvasions-8747"
    selectRoute(key, 1)
    APR.EventRoutes.active[key] = 200
    APR.EventRoutes.pois = { [8747] = { x = 51.2, y = 42.1 } }
    APR.stepHandlers.RenderScenarioTravel(APR:GetCurrentStep())
    local first = read()
    assert(first.target and first.target.x == .512)
    local before = publications
    assert(read() == first and publications == before)
    APR.EventRoutes.pois[8747].x = 44.2
    local moved = read()
    assert(moved ~= first and math.abs(moved.target.x - .442) < .00001, "Event point was cached")
    assert(APR:GetCurrentStep().Coord.x == 51.2, "A guide read rewrote APR's step")
    APR:GetRouteData(key).label = "Aqir Invasion - Site 4"
    local second = read()
    assert(second ~= moved)
    assert(second.target.title:find("Site 4") and second.steps[1].rows[1].text:find("Site 4"))
    assert(not second.target.semanticQuestID)
    now = 201
    assert(not api.RunAction("skip", key, 1, nil, second.epoch))
    assert(not read().target and adapter.getVisibilityState() == "absent")
    APR.EventRoutes.active[key] = 300
    assert(read().target and api.GetSnapshot().epoch ~= second.epoch)
    assert(not api.RunAction("skip", key, 1, nil, second.epoch))
    local resumed = api.GetSnapshot()
    APR:SetRouteProgress(key, 1, "reset")
    f.Flush()
    assert(api.GetSnapshot().epoch ~= resumed.epoch)
    assert(not api.RunAction("skip", key, 1, nil, resumed.epoch))
    key = "Event-AqirInvasions-8740"
    selectRoute(key, 1)
    APR.EventRoutes.active[key] = 300
    APR.EventRoutes.pois[8740] = { x = 60, y = 39 }
    assert(math.abs(read().target.x - .5706) < .00001, "A live POI replaced an authored location")
    APR:GetCurrentStep().Coord = { x = 50, y = 49, z = 68 }
    assert(read().target.navigationHeight == 68)
    native("Routes/Events/WinterVeil")
    key = "Event-WinterVeil-Daily-A"
    selectRoute(key, 1)
    APR.EventRoutes.active[key] = 300
    APR.EventRoutes.saved = { [key] = { start = 100, deadline = 300 } }
    local daily = read()
    assert(daily.target.semanticQuestID == 7043)
    APR.EventRoutes.active[key], APR.EventRoutes.saved[key].deadline = 400, 400
    assert(not api.RunAction("skip", key, 1, nil, daily.epoch))
    assert(read().epoch ~= daily.epoch)
    key = "Event-WinterVeil-Daily-H"
    selectRoute(key, 1)
    APR.EventRoutes.active[key] = 400
    local horde = read()
    assert(horde.id == key and horde.target.semanticQuestID == APR:GetCurrentStep().PickUp[1])
    assert(skips == 0 and api.RunAction("skip", key, 1, nil, horde.epoch) and skips == 1)
end
local failures = {}
for _, test in ipairs({ notes, training, professions, souvenirs, events, transitions }) do
    local ok, reason = pcall(test)
    if not ok then failures[#failures + 1] = reason end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("Installed APR notes, trainers, professions, souvenirs, events, dungeons and starting routes passed")
