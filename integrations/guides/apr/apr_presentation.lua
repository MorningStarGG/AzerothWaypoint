-- ============================================================
-- APR guide presentation
-- ============================================================
--
-- Resolves APR pickup, turn-in and objective data into the instructions
-- displayed for each step.

local NS = _G.AzerothWaypointNS

NS.Internal = NS.Internal or {}
NS.Internal.APRPresentation = NS.Internal.APRPresentation or {}

local M = NS.Internal.APRPresentation

local DEFAULT_ACTION_ORDER = {
    "ExitTutorial", "PickUp", "DropQuest", "Qpart", "QpartPart", "Treasure", "Group", "Done",
    "Scenario", "EnterInstance", "LeaveInstance", "EnterScenario", "DoScenario", "LeaveScenario",
    "SetHS", "UseHS", "UseDalaHS", "UseGarrisonHS", "UseItem", "UseSpell", "GetFP", "UseFlightPath",
    "TakePortal", "LearnProfession", "LearnSkill", "SkillGoal", "BuyMerchant", "LootItems", "WarMode", "Grind",
    "Achievement", "RouteCompleted",
    "Waypoint", "DroppableQuest", "GossipOptionIDs", "Note",
}

local ACTION_ORDER_EXTRAS = {
    "SetHS", "Waypoint", "DroppableQuest", "GossipOptionIDs", "Button", "SpellButton",
}

local QUEST_SCALAR_ACTIONS = {
    DropQuest = true,
    ExitTutorial = true,
    SetHS = true,
    UseHS = true,
    UseDalaHS = true,
    UseGarrisonHS = true,
    UseFlightPath = true,
    WarMode = true,
    Waypoint = true,
    GroupTask = true,
    LeaveQuest = true,
}
local ACTION_ALIASES = { PickUpDB = "PickUp", DoneDB = "Done", QpartDB = "Qpart" }

local function TrimText(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then
        return nil
    end
    return value
end

local function NormalizeID(value)
    if type(value) ~= "number" and type(value) ~= "string" then return nil end
    local id = tonumber(value)
    if id and id > 0 and id < math.huge and id == math.floor(id) then
        return id
    end
end

local function NormalizeGenericTitle(value)
    value = TrimText(value)
    if not value then
        return nil
    end
    value = value:gsub("%%s", ""):gsub("%s*:%s*$", "")
    return TrimText(value)
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, result = pcall(fn, ...)
    if ok then
        return result
    end
end

local function AddUnique(list, seen, value)
    local id = NormalizeID(value)
    if id and not seen[id] then
        seen[id] = true
        list[#list + 1] = id
    end
    return id
end

local function GetStepString(APR, step)
    if type(APR) ~= "table" or type(APR.GetStepString) ~= "function" then
        return nil, nil
    end
    local ok, text, key = pcall(APR.GetStepString, APR, step)
    if ok then
        return TrimText(text), key
    end
end

-- ============================================================
-- Step action order
-- ============================================================

local function BuildActionOrder(APR)
    local order = {}
    local seen = {}

    local function add(key)
        if type(key) == "string" and key ~= "Note" and not seen[key] then
            seen[key] = true
            order[#order + 1] = key
        end
    end

    local main = type(APR) == "table" and type(APR.mainStepOptions) == "table" and APR.mainStepOptions or
        DEFAULT_ACTION_ORDER
    for index = 1, #main do
        add(main[index])
    end

    local secondary = type(APR) == "table" and type(APR.secondaryStepOptions) == "table" and APR.secondaryStepOptions or
        nil
    if type(secondary) == "table" then
        for index = 1, #secondary do
            add(secondary[index])
        end
    end

    for index = 1, #ACTION_ORDER_EXTRAS do
        add(ACTION_ORDER_EXTRAS[index])
    end

    if not seen.Note then
        order[#order + 1] = "Note"
    end
    return order
end

local function DetectStepKey(APR, step, fallbackKey, note)
    if type(step) ~= "table" then
        return fallbackKey
    end
    local order = BuildActionOrder(APR)
    for index = 1, #order do
        local key = order[index]
        if step[key] ~= nil then
            if key ~= "Note" then
                return ACTION_ALIASES[key] or key
            end
        end
    end
    if note then
        return "Note"
    end
    return fallbackKey
end

local function GetArrayQuestIDs(value)
    local ids = {}
    local seen = {}
    if type(value) == "table" then
        for index = 1, #value do
            AddUnique(ids, seen, value[index])
        end
    else
        AddUnique(ids, seen, value)
    end
    return ids
end

local function GetNestedQuestID(value)
    if type(value) == "table" then
        return NormalizeID(value.questID or value.Qid)
    end
    return NormalizeID(value)
end

local function IsQuestCompleted(questID)
    questID = NormalizeID(questID)
    if not questID or type(C_QuestLog) ~= "table" or type(C_QuestLog.IsQuestFlaggedCompleted) ~= "function" then
        return false
    end
    local ok, completed = pcall(C_QuestLog.IsQuestFlaggedCompleted, questID)
    return ok and completed == true
end

local function IsQuestActive(APR, questID)
    questID = NormalizeID(questID)
    if not questID then
        return false
    end
    if type(APR) == "table" and type(APR.ActiveQuests) == "table" and APR.ActiveQuests[questID] ~= nil then
        return true
    end
    if type(C_QuestLog) == "table" and type(C_QuestLog.IsOnQuest) == "function" then
        local ok, active = pcall(C_QuestLog.IsOnQuest, questID)
        if ok then
            return active == true
        end
    end
    return false
end

local function ResolveQuestTitle(questID)
    if type(NS.ResolveQuestTitle) ~= "function" then
        return nil
    end
    return NS.ResolveQuestTitle(questID)
end

local function QuotedQuestTitle(action, questTitle)
    questTitle = TrimText(questTitle)
    if not questTitle then
        return nil
    end
    return action .. " '" .. questTitle .. "'"
end

local function NativeQuestState(apr, id)
    local entry = apr.ActiveQuests and apr.ActiveQuests[id]
    if not entry then return end
    local status = type(entry) == "table" and entry.status
    if status and apr.QUEST_STATUS then return true, status == apr.QUEST_STATUS.COMPLETE end
    return true
end

local function BuildQuestHandoff(apr, step, action)
    local pickup = action == "accept"
    local variants = step[pickup and "PickUpDB" or "DoneDB"]
    local ids = GetArrayQuestIDs(variants or step[pickup and "PickUp" or "Done"])
    local alternatives = variants ~= nil and #ids > 1
    local id = NS.Internal.GuideQuestSelection.Select(action, ids, alternatives, NativeQuestState, apr, true)
    local name = id and ResolveQuestTitle(id)
    if not id and alternatives then
        for index, questID in ipairs(ids) do
            local candidate = ResolveQuestTitle(questID)
            if not candidate or (index > 1 and candidate ~= name) then
                name = nil; break
            end
            name = candidate
        end
    end
    local verb = pickup and "Accept" or "Turn in"
    local title = QuotedQuestTitle(verb, name)
    local source = pickup and "pickup" or "done"
    local noun = (alternatives or #ids == 1) and " quest" or " quests"
    return title or verb .. noun, source .. (title and "QuestTitle" or "Fallback"), id, ids
end

local function NormalizeObjectiveList(value)
    local list = {}
    if type(value) == "table" then
        for _, objectiveIndex in pairs(value) do
            local id = NormalizeID(objectiveIndex)
            if id then
                list[#list + 1] = id
            end
        end
    else
        local id = NormalizeID(value)
        if id then
            list[#list + 1] = id
        end
    end
    table.sort(list)
    return list
end

-- ============================================================
-- Objective selection and progress
-- ============================================================

local function FirstObjectiveList(value)
    if type(value) ~= "table" then
        return nil
    end
    return value[1] or value["1"] or select(2, next(value))
end

local function SelectQpartDBQuest(APR, qpartDB)
    local ids = GetArrayQuestIDs(qpartDB)
    for index = 1, #ids do
        local questID = ids[index]
        if IsQuestCompleted(questID) or IsQuestActive(APR, questID) then
            return questID, ids
        end
    end
    for index = 1, #ids do
        local questID = ids[index]
        if ResolveQuestTitle(questID) then
            return questID, ids
        end
    end
    return ids[1], ids
end

local function GetQpartEntries(APR, step, field)
    local entries = {}
    local ids = {}
    local seen = {}
    local qpart = type(step) == "table" and step[field] or nil

    if field == "Qpart" and type(step.QpartDB) == "table" then
        local questID, dbIDs = SelectQpartDBQuest(APR, step.QpartDB)
        for index = 1, #dbIDs do
            AddUnique(ids, seen, dbIDs[index])
        end
        local objectives = NormalizeObjectiveList(FirstObjectiveList(qpart))
        if questID then
            for index = 1, #objectives do
                entries[#entries + 1] = { questID = questID, objectiveIndex = objectives[index] }
            end
        end
        return entries, ids
    end
    if type(qpart) ~= "table" then return entries, ids end

    for rawQuestID, objectives in pairs(qpart) do
        local questID = AddUnique(ids, seen, rawQuestID)
        if questID then
            local objectiveList = NormalizeObjectiveList(objectives)
            for index = 1, #objectiveList do
                entries[#entries + 1] = { questID = questID, objectiveIndex = objectiveList[index] }
            end
        end
    end

    table.sort(entries, function(a, b)
        if a.questID == b.questID then
            return (a.objectiveIndex or 0) < (b.objectiveIndex or 0)
        end
        return (a.questID or 0) < (b.questID or 0)
    end)
    return entries, ids
end

local function IsObjectiveComplete(APR, questID, objectiveIndex)
    if IsQuestCompleted(questID) then
        return true
    end
    local active = type(APR) == "table" and type(APR.ActiveQuests) == "table" and APR.ActiveQuests[questID] or nil
    local objective = active and type(active.objectives) == "table" and active.objectives[objectiveIndex] or nil
    local completeStatus = type(APR) == "table" and type(APR.QUEST_STATUS) == "table" and APR.QUEST_STATUS.COMPLETE or
        "COMPLETE"
    return type(objective) == "table" and objective.status == completeStatus
end

local function ResolveAPRProgressText(APR, questID, objectiveIndex)
    if type(APR) ~= "table" or type(APR.GetQuestTextForProgressBar) ~= "function" then
        return nil
    end
    return TrimText(SafeCall(function()
        return APR:GetQuestTextForProgressBar(questID, objectiveIndex)
    end))
end

local function ResolveAPRActiveObjectiveText(APR, questID, objectiveIndex)
    local questData = type(APR) == "table" and type(APR.ActiveQuests) == "table" and APR.ActiveQuests[questID] or nil
    local objective = questData and type(questData.objectives) == "table" and questData.objectives[objectiveIndex] or nil
    return type(objective) == "table" and TrimText(objective.text) or nil
end

local function ResolveObjectiveTitle(APR, questID, objectiveIndex, genericTitle)
    local text = ResolveAPRProgressText(APR, questID, objectiveIndex)
    if text then
        return text, "aprProgressText"
    end

    text = ResolveAPRActiveObjectiveText(APR, questID, objectiveIndex)
    if text then
        return text, "aprActiveObjective"
    end

    if type(NS.ResolveQuestObjectiveText) == "function" then
        text = NS.ResolveQuestObjectiveText(questID, objectiveIndex)
        if text then
            return text, "blizzardObjective"
        end
    end

    local questTitle = ResolveQuestTitle(questID)
    text = QuotedQuestTitle("Complete", questTitle)
    if text then
        return text, "questTitleFallback"
    end

    return NormalizeGenericTitle(genericTitle) or "APR step", "aprGenericFallback"
end

local function BuildQpartTitle(APR, step, field, genericTitle)
    local entries, ids = GetQpartEntries(APR, step, field)
    local fallbackEntry = entries[1]
    for index = 1, #entries do
        local entry = entries[index]
        if not IsObjectiveComplete(APR, entry.questID, entry.objectiveIndex) then
            local title, source = ResolveObjectiveTitle(APR, entry.questID, entry.objectiveIndex, genericTitle)
            return title, source, entry.questID, ids
        end
    end

    if fallbackEntry then
        local title, source = ResolveObjectiveTitle(APR, fallbackEntry.questID, fallbackEntry.objectiveIndex,
            genericTitle)
        return title, source, fallbackEntry.questID, ids
    end

    return NormalizeGenericTitle(genericTitle) or "APR step", "aprGenericFallback", ids[1], ids
end

local function ResolveItemName(itemID)
    itemID = NormalizeID(itemID)
    if itemID and type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
        return TrimText(SafeCall(C_Item.GetItemInfo, itemID))
    end
end

local function ResolveSpellName(spellID)
    spellID = NormalizeID(spellID)
    if not spellID or type(C_Spell) ~= "table" or type(C_Spell.GetSpellInfo) ~= "function" then
        return nil
    end
    local info = SafeCall(C_Spell.GetSpellInfo, spellID)
    if type(info) == "table" then
        return TrimText(info.name)
    end
    return TrimText(info)
end

local function FormatGenericNameTitle(genericTitle, name, fallback)
    name = TrimText(name)
    local rawTitle = TrimText(genericTitle)
    if rawTitle and name and rawTitle:find("%s", 1, true) then
        local ok, formatted = pcall(string.format, rawTitle, name)
        if ok then
            return TrimText(formatted)
        end
    end
    genericTitle = NormalizeGenericTitle(rawTitle)
    if genericTitle and name then
        return genericTitle .. " " .. name
    end
    return genericTitle or fallback
end

-- ============================================================
-- Item use and authored notes
-- ============================================================

local function BuildUseItemTitle(step, genericTitle)
    local data = type(step.UseItem) == "table" and step.UseItem or nil
    local questID = data and NormalizeID(data.questID) or nil
    local title = FormatGenericNameTitle(genericTitle, ResolveItemName(data and data.itemID), "Use item")
    return title, "useItem", questID, questID and { questID } or {}
end

local function BuildUseSpellTitle(step, genericTitle)
    local data = type(step.UseSpell) == "table" and step.UseSpell or nil
    local questID = data and NormalizeID(data.questID) or nil
    local title = FormatGenericNameTitle(genericTitle, ResolveSpellName(data and data.spellID), "Use spell")
    return title, "useSpell", questID, questID and { questID } or {}
end

local function StepNote(APR, step)
    -- A nil result can deliberately suppress a trade instruction.
    if APR and APR.GetStepNote then return SafeCall(APR.GetStepNote, APR, step) end
    return step.Note
end

local function NoteLines(APR, note)
    if not note then return end
    local resolved = SafeCall(APR and APR.ResolveStepTextList, APR, note)
    local lines = {}
    for _, entry in ipairs(resolved or (type(note) == "table" and note or { note })) do
        local text
        if resolved then
            text = entry.text
        else
            text = SafeCall(APR and APR.ResolveStepText, APR, entry) or entry
        end
        lines[#lines + 1] = TrimText(text)
    end
    return lines
end

local function ParseButtonQuestIDs(value)
    local ids = {}
    local seen = {}
    if type(value) == "table" then
        for key in pairs(value) do
            local questID = type(key) == "string" and key:match("^(%d+)%-?%d*$") or key
            AddUnique(ids, seen, questID)
        end
    end
    table.sort(ids)
    return ids
end

local function ExtractQuestIDsForStep(APR, step, stepKey)
    if type(step) ~= "table" then
        return {}
    end
    if stepKey == "PickUp" then
        return GetArrayQuestIDs(step.PickUpDB or step.PickUp)
    elseif stepKey == "Done" then
        return GetArrayQuestIDs(step.DoneDB or step.Done)
    elseif stepKey == "Qpart" then
        local _, ids = GetQpartEntries(APR, step, "Qpart")
        return ids
    elseif stepKey == "QpartPart" then
        local _, ids = GetQpartEntries(APR, step, "QpartPart")
        return ids
    elseif stepKey == "LeaveQuests" then
        return GetArrayQuestIDs(step.LeaveQuests)
    elseif stepKey == "Button" or stepKey == "SpellButton" then
        return ParseButtonQuestIDs(step[stepKey])
    end

    local ids = {}
    local seen = {}
    -- Read ownership from the displayed action only. Companion buttons,
    -- conditions and Fillers can concern entirely different quests.
    local value = stepKey and step[stepKey]
    if stepKey == "Scenario" then
        -- Native scenario rows are keyed by criteria/scenario IDs. questID=1
        -- is APR's sentinel, not a quest association.
        local id = GetNestedQuestID(value)
        if id and id > 1 then ids[1] = id end
        return ids
    end
    if type(value) == "table" then
        AddUnique(ids, seen, GetNestedQuestID(value))
        if stepKey == "LootItems" or stepKey == "BuyMerchant" then
            for _, item in ipairs(value) do
                if type(item) == "table" then AddUnique(ids, seen, GetNestedQuestID(item)) end
            end
        end
    elseif QUEST_SCALAR_ACTIONS[stepKey] then
        AddUnique(ids, seen, value)
    end
    return ids
end

-- APR's loot rows use item IDs, and merchant rows use BUY_ITEM_<name>, in
-- their native questID field. Bind those exact native identities to the
-- action's entries, neither representation is itself a quest ID.
function M.ResolveMerchantItem(step, nativeQuestID, rowKey)
    local match
    for _, item in ipairs(step.BuyMerchant or {}) do
        local name = ResolveItemName(item.itemID)
        if name and (nativeQuestID == "BUY_ITEM_" .. name or rowKey == "BUY_ITEM_" .. name .. "-" .. name) then
            if match and (match.itemID ~= item.itemID or match.questID ~= item.questID) then return nil end
            match = item
        end
    end
    return match
end

function M.ResolveRowQuestID(step, stepKey, nativeQuestID, rowKey)
    if stepKey == "Scenario" then
        local id = GetNestedQuestID(step.Scenario)
        return id and id > 1 and id or nil
    end
    local id = NormalizeID(nativeQuestID) or NormalizeID(rowKey)
    if not id and type(rowKey) == "string" then id = NormalizeID(rowKey:match("^(%d+)%-")) end
    if stepKey == "BuyMerchant" then
        local item = M.ResolveMerchantItem(step, nativeQuestID, rowKey)
        return GetNestedQuestID(item)
    end
    if stepKey ~= "LootItems" then return id end
    local questID
    for _, item in ipairs(step[stepKey] or {}) do
        if type(item) == "table" then
            local matched = id and NormalizeID(item.itemID) == id
            if matched then
                local owner = GetNestedQuestID(item)
                if not owner or questID and questID ~= owner then return nil end
                questID = owner
            end
        end
    end
    return questID
end

local function ResolveStepText(APR, value)
    if value == nil or type(APR) ~= "table" or type(APR.ResolveStepText) ~= "function" then
        return nil
    end
    local text = SafeCall(function()
        local resolved = APR:ResolveStepText(value)
        return resolved
    end)
    text = TrimText(text)
    if text and text ~= tostring(value) then
        return text
    end
    return text and type(value) == "string" and text or nil
end

local function BuildSubtext(APR, step)
    if type(step) ~= "table" then
        return nil, nil
    end

    local lines = {}
    local extra = {}
    for key, value in pairs(step) do
        if type(key) == "string" and key:match("^ExtraLineText%d*$") then
            extra[#extra + 1] = { key = key, value = value }
        end
    end
    table.sort(extra, function(a, b) return a.key < b.key end)

    for index = 1, #extra do
        local text = ResolveStepText(APR, extra[index].value)
        if text then
            lines[#lines + 1] = text
        end
    end

    local legacy = ResolveStepText(APR, step.ExtraLine)
    if legacy then
        lines[#lines + 1] = legacy
    end

    if #lines == 0 then
        return nil, nil
    end
    return table.concat(lines, "\n"), "aprExtraLineText"
end

-- ============================================================
-- Step presentation
-- ============================================================

function M.ResolveStep(APR, step, route)
    if type(step) ~= "table" then
        return {
            title = "APR step",
            rawTitle = "APR step",
            questIDs = {},
            titleSource = "missingStep",
        }
    end

    local genericTitle, genericKey = GetStepString(APR, step)
    local note = StepNote(APR, step)
    if not note and genericKey == "Note" then genericTitle, genericKey = nil, nil end
    local notes = NoteLines(APR, note)
    local stepKey = DetectStepKey(APR, step, genericKey, note)
    local title, titleSource, primaryQuestID, questIDs, achievementDone

    if stepKey == "PickUp" then
        title, titleSource, primaryQuestID, questIDs = BuildQuestHandoff(APR, step, "accept")
    elseif stepKey == "Done" then
        title, titleSource, primaryQuestID, questIDs = BuildQuestHandoff(APR, step, "turnin")
    elseif stepKey == "Qpart" then
        title, titleSource, primaryQuestID, questIDs = BuildQpartTitle(APR, step, "Qpart", genericTitle)
    elseif stepKey == "QpartPart" then
        title, titleSource, primaryQuestID, questIDs = BuildQpartTitle(APR, step, "QpartPart", genericTitle)
    elseif stepKey == "UseItem" then
        title, titleSource, primaryQuestID, questIDs = BuildUseItemTitle(step, genericTitle)
    elseif stepKey == "UseSpell" then
        title, titleSource, primaryQuestID, questIDs = BuildUseSpellTitle(step, genericTitle)
    elseif stepKey == "Note" then
        title, titleSource = notes and notes[1], "note"
        questIDs = {}
    elseif stepKey == "DoScenario" and route and route.schedule and route.schedule.areaPoiID then
        title, titleSource = TrimText(route.label), "event"
    elseif (stepKey == "EnterInstance" or stepKey == "LeaveInstance")
        and type(step[stepKey]) == "table" and step[stepKey].dungeonKey and APR and APR.GetDungeonTravelText then
        title = TrimText(SafeCall(APR.GetDungeonTravelText, APR, step))
        titleSource = title and "dungeon" or "aprGeneric"
    elseif stepKey == "Achievement" and APR and APR.IsAchievementStepComplete then
        local ok, done, text = pcall(APR.IsAchievementStepComplete, APR, step)
        if ok and not (issecretvalue and (issecretvalue(done) or issecretvalue(text))) then
            title, achievementDone = TrimText(text), done == true
        end
        titleSource = title and "achievement" or "aprGeneric"
    elseif stepKey == "Scenario" then
        title = TrimText(SafeCall(APR.GetScenarioCriteriaProgressText, APR, step.Scenario))
        titleSource = title and "nativeScenarioCriteria" or "aprGeneric"
        questIDs = ExtractQuestIDsForStep(APR, step, stepKey)
        primaryQuestID = questIDs[1]
    else
        questIDs = ExtractQuestIDsForStep(APR, step, stepKey)
        primaryQuestID = questIDs[1]
        for _, questID in ipairs(questIDs) do
            if not IsQuestCompleted(questID) then
                primaryQuestID = questID; break
            end
        end
        title = NormalizeGenericTitle(genericTitle) or "APR step"
        titleSource = genericTitle and "aprGeneric" or "fallback"
    end

    title = TrimText(title) or NormalizeGenericTitle(genericTitle) or "APR step"
    questIDs = questIDs or {}
    if #questIDs == 0 then
        questIDs = ExtractQuestIDsForStep(APR, step, stepKey)
    end
    if stepKey ~= "PickUp" and stepKey ~= "Done" then
        primaryQuestID = NormalizeID(primaryQuestID) or questIDs[1]
    end

    local subtext, subtextSource = BuildSubtext(APR, step)
    local firstNote = notes and notes[1] == title and 2 or 1
    local noteText = notes and #notes >= firstNote and table.concat(notes, "\n", firstNote) or nil
    if noteText and (stepKey == "Note" or step.SelfFoundNote ~= nil) then
        subtext = subtext and subtext .. "\n" .. noteText or noteText
        subtextSource = "aprNote"
        noteText = nil
    end
    local handoff = stepKey == "PickUp" and "accept" or stepKey == "Done" and "turnin" or nil
    local variants = handoff == "accept" and step.PickUpDB or handoff == "turnin" and step.DoneDB
    local common = NS.Internal.GuidePresentation
    if common and variants and #questIDs > 1 then
        local chosen = primaryQuestID and QuotedQuestTitle(handoff == "accept" and "Accept" or "Turn in",
            ResolveQuestTitle(primaryQuestID))
        local interaction, quest = common.DescribeQuestAlternative(handoff, chosen, subtext)
        if interaction then title, subtext = interaction, quest end
    end
    return {
        title = title,
        rawTitle = title,
        subtext = subtext,
        noteText = noteText,
        achievementDone = achievementDone,
        stepKey = stepKey,
        questIDs = questIDs,
        primaryQuestID = primaryQuestID,
        handoffAction = handoff,
        titleSource = titleSource or "fallback",
        subtextSource = subtextSource,
    }
end
