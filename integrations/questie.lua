-- ============================================================
-- Questie and QuestieDB integration
-- ============================================================
--
-- Supplies quest and entity data and carries the player's Questie selection
-- through its native TomTom action.

local NS = _G.AzerothWaypointNS
local onForever = NS.IsWoWForever()
local Data = { label = "QuestieDB", counters = { queries = 0, failed = 0 } }
NS.Internal.QuestieData = Data
local database, contractRequested
local questContext
local hooked = setmetatable({}, { __mode = "k" })
local entityKinds = { Npc = true, Object = true, Item = true }
local roleKinds = { "Npc", "Object", "Item" }
local factionFields = { "friendlyToFaction" }
local starterKinds = { itemFromMonster = "item", itemFromObject = "item", Object = "object" }

local function Call(owner, name, ...)
    if type(owner) ~= "table" or type(owner[name]) ~= "function" then return nil end
    local ok, a, b, c = pcall(owner[name], ...)
    if ok then return a, b, c end
    Data.counters.failed = Data.counters.failed + 1
end
local function ID(value)
    return type(value) == "number" and not (issecretvalue and issecretvalue(value))
        and value > 0 and value < math.huge and value % 1 == 0 and value or nil
end
local function AcquireDatabase()
    if contractRequested then return end
    local getLibrary = rawget(_G, "GetLibQuestieDB")
    if type(getLibrary) == "function" then
        contractRequested = true
        database = getLibrary(6, NS.ADDON_NAME)
    end
end
if onForever then AcquireDatabase() end
local function Questie()
    if not onForever or not NS.IsAddonLoaded("Questie") then return end
    local q = rawget(_G, "Questie")
    if q and q.API and q.API.isReady == true then return q end
end
function Data.GetLoadedModule(name)
    local loader = rawget(_G, "QuestieLoader")
    -- ImportModule creates empty modules. Never manufacture readiness.
    local entry = loader and loader._modules and loader._modules[name]
    return type(entry) == "table" and entry or nil
end

function Data.GetStatus()
    return {
        questieLoaded = NS.IsAddonLoaded("Questie"),
        questieReady = Questie() ~= nil,
        databaseLoaded = NS.IsAddonLoaded("QuestieDB"),
        databaseReady = database ~= nil
    }
end

function Data.GetQuestName(id)
    local db = database
    if not db or not ID(id) then return end
    Data.counters.queries = Data.counters.queries + 1
    local name = Call(db.Quest, "Get", id, "name")
    return type(name) == "string" and name ~= "" and name or nil
end

local function GetFactionFinisher(db, npcs)
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local opposing = faction == "Alliance" and "H" or faction == "Horde" and "A"
    if not opposing then return end

    local eligible
    for _, npc in ipairs(npcs) do
        -- GetAll distinguishes a known unrestricted NPC from a missing record.
        local record = Call(db.Npc, "GetAll", npc, factionFields)
        if type(record) ~= "table" or record.n ~= #factionFields then return end
        local restriction = record[1]
        if restriction ~= opposing then
            if (restriction ~= nil and restriction ~= "A" and restriction ~= "H" and restriction ~= "AH")
                or eligible then
                return
            end
            eligible = npc
        end
    end
    return eligible
end

function Data.GetRoleEntity(id, action)
    local db = database
    if not db or not ID(id) then return end
    Data.counters.queries = Data.counters.queries + 1
    local kind, entity
    if action == "accept" or action == "turnin" then
        local owners = Call(db.Quest, "Get", id, action == "accept" and "startedBy" or "finishedBy")
        if type(owners) == "table" then
            local count, seen = 0, {}
            local finishers = action == "turnin" and {} or nil
            for index, category in ipairs(roleKinds) do
                local values = owners[index]
                for _, value in ipairs(type(values) == "table" and values or {}) do
                    local key = ID(value) and category .. value
                    if key and not seen[key] then
                        seen[key] = true
                        count, kind, entity = count + 1, category, value
                        if finishers and category == "Npc" then finishers[#finishers + 1] = value end
                    end
                end
            end
            if count > 1 then
                -- Non-NPC recipients still compete with any eligible NPC.
                local finisher = finishers and #finishers == count and GetFactionFinisher(db, finishers)
                if finisher then return "Npc", finisher end
                return nil, nil, "ambiguous"
            end
            if count ~= 1 then kind, entity = nil, nil end
        end
    end
    return kind, entity
end

function Data.GetEntityName(kind, entity)
    local db = database
    if not db or not ID(entity) or not entityKinds[kind] then return end
    Data.counters.queries = Data.counters.queries + 1
    local name = Call(db[kind], "Get", entity, "name")
    if type(name) ~= "string" or name == "" then return end
    return name
end

local trainerCache = {}
function Data.IsTrainer(npcID)
    if not ID(npcID) then return end
    local db = database
    local flags = db and db.Enum and db.Enum.npcFlags
    local trainer = flags and flags.TRAINER
    if type(trainer) ~= "number" or not bit or not bit.band then return end
    if trainerCache.db == db and trainerCache.npcID == npcID then return trainerCache.result end
    Data.counters.queries = Data.counters.queries + 1
    local value = Call(db.Npc, "Get", npcID, "npcFlags")
    if type(value) == "number" and not (issecretvalue and issecretvalue(value)) then
        trainerCache.db, trainerCache.npcID, trainerCache.result = db, npcID, bit.band(value, trainer) ~= 0
        return trainerCache.result
    end
end

NS.Internal.QuestData.Register("questie", Data)

-- ============================================================
-- Pin destinations and click context
-- ============================================================

function Data.ResolveDestination(id)
    if not Questie() or not ID(id) then return end
    local db, distances, zones = Data.GetLoadedModule("QuestieDB"), Data.GetLoadedModule("DistanceUtils"),
        Data.GetLoadedModule("ZoneDB")
    local q = Call(db, "GetQuest", id)
    local spawn, area
    if q then spawn, area = Call(distances, "GetNearestSpawnForQuest", q) end
    if type(spawn) ~= "table" or not ID(area) then return end
    local map = Call(zones, "GetUiMapIdByAreaId", zones, area)
    local x, y = spawn[1], spawn[2]
    if ID(map) and type(x) == "number" and type(y) == "number" and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
        return map, x / 100, y / 100, "questie_live_destination"
    end
end

local objectiveKinds = { monster = "Npc", object = "Object", item = "Item" }

local function ObjectiveContext(id, objective, index, pinType, targetID)
    local context = { questID = id, selection = "objective" }
    if objective and objective.questId and objective.questId ~= id then return context end
    if objective and (objective.isSpecial or index == 0) then index = objective.RealObjectiveIndex end
    context.objectiveIndex = ID(index)
    context.objectiveType = objective and objective.Type or pinType
    context.entityKind = objectiveKinds[context.objectiveType]
    context.entityID = objective and ID(objective.Id)
    -- An item-drop pin can identify its dropping NPC as the target.
    if not context.entityID and context.objectiveType ~= "item" then context.entityID = ID(targetID) end
    return context
end

local function ReadPinContext(frame)
    local d = frame.data
    if type(d) ~= "table" or type(d.QuestData) ~= "table" or not ID(d.Id) or d.QuestData.Id ~= d.Id then return end
    local objective = d.ObjectiveData
    if d.Type ~= "available" and d.Type ~= "complete" and (objective or d.ObjectiveIndex ~= nil) then
        return ObjectiveContext(d.Id, objective, d.ObjectiveIndex, d.Type, d.ObjectiveTargetId)
    end
    local starterKind = d.Type == "available" and starterKinds[d.StarterType] or nil
    local starterName = starterKind and NS.Internal.QuestData.Name(d.Name) or nil
    if starterName and starterName:find("MissingName (", 1, true) == 1 then starterName = nil end
    return {
        questID = d.Id,
        action = d.Type == "available" and "accept" or d.Type == "complete" and "turnin" or nil,
        starterKind = starterName and starterKind or nil,
        starterName = starterName
    }
end

local function PinContext(map, x, y)
    if type(GetMouseFoci) ~= "function" then return end
    for _, frame in ipairs(GetMouseFoci()) do
        ---@cast frame any
        if frame.UiMapID == map and type(frame.x) == "number" and type(frame.y) == "number"
            and math.abs(frame.x / 100 - x) < 0.000001 and math.abs(frame.y / 100 - y) < 0.000001 then
            local context = ReadPinContext(frame)
            if context then return context end
        end
    end
end

-- TrackerMenu hands its callback the original objective. The tracker's current
-- display record maps it to a Blizzard log row. Synthetic source items have no
-- NativeIndex, and special objectives use a separate, optional row reference.
local function TrackerObjectiveContext(click)
    local objective = click.objective
    local tracker = Data.GetLoadedModule("TrackerData")
    local display = tracker and tracker.GetQuest and tracker.GetQuest(click.questID)
    local index
    if display and display.enrichment == click.quest and not objective.isSpecial then
        for _, row in ipairs(display.Objectives) do
            if row.enrichment == objective then
                index = row.NativeIndex
                break
            end
        end
    end
    return ObjectiveContext(click.questID, objective, index)
end

NS.RegisterExternalWaypointSource("questie", {
    displayName = "Questie",
    aliases = { "Questie" },
    stackMatches = { "interface\\addons\\questie\\" },
    iconKey = "questie",
    resolveMetadata = function(map, x, y)
        if not Questie() then return false end
        if questContext ~= nil then
            if questContext and questContext.pinMap then
                return questContext.pinMap == map and questContext.pinX == x and questContext.pinY == y and questContext or
                false
            end
            if questContext and questContext.objective then return TrackerObjectiveContext(questContext) end
            return questContext
        end
        return PinContext(map, x, y) or false
    end,
})

-- ============================================================
-- Map, tracker and Journey TomTom actions
-- ============================================================

local function FinishClick(previous, ok, ...)
    questContext = previous
    if not ok then error((...), 0) end
    return ...
end

local function WithContext(context, callback, ...)
    local previous = questContext
    questContext = context
    return FinishClick(previous, pcall(callback, ...))
end

local function BindAction(context, callback)
    return function(...) return WithContext(context, callback, ...) end
end

local function InstallPinActions()
    local frames = Data.GetLoadedModule("QuestieFrame")
    local scripts = frames and frames.private
    if type(scripts) ~= "table" or type(scripts.OnClick) ~= "function" or hooked[scripts] then return end
    local original = scripts.OnClick
    -- Questie's pool binds this handler when creating each icon. Patrol clicks
    -- call it with the path's owner while the cursor is still over the canvas.
    scripts.OnClick = function(frame, button, ...)
        if not IsControlKeyDown() then return original(frame, button, ...) end
        local map, x, y = frame.UiMapID, frame.x, frame.y
        if not ID(map) or type(x) ~= "number" or type(y) ~= "number" then
            return original(frame, button, ...)
        end
        local context = ReadPinContext(frame)
        if context then context.pinMap, context.pinX, context.pinY = map, x / 100, y / 100 end
        return WithContext(context or false, original, frame, button, ...)
    end
    hooked[scripts] = true
end

local function InstallTrackerActions()
    local tracker = Data.GetLoadedModule("TrackerUtils")
    if tracker and type(tracker.SetQuestTomTomTarget) == "function" and not hooked[tracker] then
        local original = tracker.SetQuestTomTomTarget
        tracker.SetQuestTomTomTarget = function(id, ...)
            return WithContext(ID(id) and { questID = id } or false, original, id, ...)
        end
        hooked[tracker] = true
    end
    local menu = Data.GetLoadedModule("TrackerMenu")
    if menu and type(menu.addTomTomOptionForObjective) == "function" and not hooked[menu] then
        local add = menu.addTomTomOptionForObjective
        menu.addTomTomOptionForObjective = function(entries, quest, objective)
            local before = #entries
            add(entries, quest, objective)
            local entry = entries[before + 1]
            if #entries == before + 1 and entry and type(entry.func) == "function" and ID(quest.Id) then
                entry.func = BindAction({ questID = quest.Id, quest = quest, objective = objective }, entry.func)
            end
        end
        hooked[menu] = true
    end
end

-- Questie rebuilds these row models on refresh and rebinds pooled buttons.
-- Only its footer's TomTom action carries this context. An entity page shares
-- the same footer but has no owning quest, even when TomTom reuses its UID.
local function InstallJourneyActions(moduleName, questPage)
    local page, icons = Data.GetLoadedModule(moduleName), Data.GetLoadedModule("JourneyIcon")
    if not page or hooked[page] or type(page.GetRows) ~= "function" or not (icons and icons.ARROW) then return end
    local getRows = page.GetRows
    page.GetRows = function(subject, ...)
        local rows = getRows(subject, ...)
        local footer = rows[#rows]
        if footer and footer.type == "footer" then
            for _, button in ipairs(footer.buttons) do
                if button.icon == icons.ARROW and button.text == "TomTom" and type(button.onClick) == "function" then
                    local id = questPage and ID(subject.Id)
                    button.onClick = BindAction(id and { questID = id, selection = "place" } or false, button.onClick)
                    break
                end
            end
        end
        return rows
    end
    hooked[page] = true
end

-- ============================================================
-- Data readiness and correction publication
-- ============================================================

local Request = NS.Internal.QuestData.RequestRefresh
local function Install()
    InstallPinActions()
    local q = rawget(_G, "Questie")
    local api = q and q.API
    if api and not hooked[api] then
        hooked[api] = true
        if type(api.RegisterOnReady) == "function" then
            pcall(api.RegisterOnReady, function()
                Install(); Request()
            end)
        end
        if type(api.RegisterForQuestUpdates) == "function" then pcall(api.RegisterForQuestUpdates, Request) end
    end
    if Questie() then
        InstallTrackerActions()
        InstallJourneyActions("JourneyQuestDetails", true)
        InstallJourneyActions("JourneyEntityDetails", false)
    end
    AcquireDatabase()
    local db = database
    if db and not hooked[db] then
        hooked[db] = true
        if db.l10n and type(db.l10n.onLocaleChanged) == "table" then
            table.insert(db.l10n.onLocaleChanged, function() Request() end)
        end
        -- All contract-6 writers publish through the affected entity, including
        -- registrar.Set and withdrawals. Registration alone changes no reads.
        for _, kind in ipairs({ "Quest", "Npc", "Item", "Object" }) do
            local entity = db[kind]
            if entity and type(entity.SetOverlay) == "function" then
                hooksecurefunc(entity, "SetOverlay", function()
                    if kind == "Npc" then trainerCache.db = nil end
                    Request()
                end)
            end
        end
    end
end
if not onForever then return end
-- Install before Questie's login work allocates the icon pool.
InstallPinActions()
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED"); watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "Questie" and addon ~= "QuestieDB" and addon ~= "AzerothWaypoint" then return end
    Install(); Request()
end)
