-- ============================================================
-- RestedXP guide presentation
-- ============================================================
--
-- Matches RestedXP waypoints to the owning guide element and resolves its
-- quest or interaction text.

local NS = _G.AzerothWaypointNS
local Common = NS.Internal.GuidePresentation
local P = {}
NS.Internal.RXPPresentation = P
local cache, cacheGuide, cacheGuideKey = {}, nil, nil
local rawFields = { "tag", "text", "rawtext", "tooltipText", "title", "questId", "obj", "objIndex", "id", "qty",
    "completed", "skip", "hidden", "textOnly", "optional", "hideTooltip",
    "requestFromServer", "zone", "arrowtext", "location", "url", "arrow", "reward" }
local actions = {
    daily = "accept", acceptmultiple = "accept", accept = "accept", turnin = "turnin", dailyturnin = "turnin",
    turninmultiple = "turnin", complete = "complete", scenario = "complete",
    collect = "collect", collectmultiple = "collect", buy = "buy", use = "use", usespell = "cast", cast = "cast",
    bankdeposit = "bank", bankwithdraw = "bank",
    gossip = "talk", gossipoption = "talk", treasure = "click", rare = "kill", kill = "kill", mob = "kill", target = "talk", trainer = "train", train = "train",
    ["goto"] = "goto", waypoint = "goto", groundgoto = "goto", flygoto = "goto", questgoto = "goto",
    questwaypoint = "goto", line = "goto", loop = "goto", fly = "fly", fp = "fpath",
    hs = "hearth", hsbatching = "hearth", home = "home", bindlocation = "home", zone = "goto", vehicle = "goto", exitvehicle = "goto", deathskip = "goto", enterScenario = "goto", leaveScenario = "goto",
}
local prefixes = { collect = "Collect", buy = "Buy", use = "Use", cast = "Cast", kill = "Kill", talk = "Talk to",
    train = "Train", goto = "Travel to", fly = "Fly to", fpath = "Get flight path", hearth = "Hearth to", home = "Set Hearth at" }
local travel = { goto = "travel", fly = "flight", fpath = "flight_path", hearth = "hearth", home = "bind" }
-- Presentation color/action is separate from structural ownership. An
-- enterScenario or zone instruction can use the travel palette without
-- becoming an empty coordinate node in the ownership search.
local coordinateTags = {
    ["goto"] = true, waypoint = true, groundgoto = true, flygoto = true,
    questgoto = true, questwaypoint = true, line = true, loop = true,
}
local multipleTags = { daily = true, acceptmultiple = true, dailyturnin = true, turninmultiple = true }

function P.Accessible(value)
    return not (issecretvalue and issecretvalue(value))
        and (not canaccessvalue or canaccessvalue(value))
        and (type(value) ~= "table" or not canaccesstable or canaccesstable(value))
end

function P.Public(value)
    if P.Accessible(value) then return value end
    return nil
end

local function Scalar(value)
    value = P.Public(value)
    if type(value) == "number" then
        if value == value and math.abs(value) < math.huge then return value end
    elseif type(value) == "string" or type(value) == "boolean" then return value end
end
P.Scalar = Scalar

local function String(value)
    value = P.Public(value)
    if type(value) == "string" then return value end
end

local function Number(value)
    value = Scalar(value)
    if type(value) ~= "number" and type(value) ~= "string" then return end
    local number = tonumber(value)
    if number and math.abs(number) < math.huge then return number end
end

---@return number?
function P.ID(value)
    local id = Number(value)
    if id and id > 0 and id % 1 == 0 then return id end
end

local stepFields = { "index", "stepId", "active", "completed", "skip", "hidden", "sticky", "loop", "disabled",
    "hidewindow", "hidetip", "completewith", "requires", "label" }
local ownerFields = { "tag", "questId", "obj", "objIndex", "id", "completed", "skip", "hidden",
    "textOnly", "optional", "hideTooltip", "hideText", "skipstep", "zone", "arrow", "parent", "step",
    "source", "anchor", "generated", "wpHash", "lowPrio", "radius", "dynamic", "activationRadius",
    "currentObjective", "persistent", "reverse", "flag", "flags", "requiredTurnIn" }

function P.FieldsAccessible(object, fields)
    if type(P.Public(object)) ~= "table" then return false end
    for _, field in ipairs(fields) do if not P.Accessible(object[field]) then return false end end
    return true
end

function P.StepHeaderReadable(step)
    return P.FieldsAccessible(step, stepFields) and P.Accessible(step.elements)
        and (step.elements == nil or type(step.elements) == "table")
end

function P.ElementReadable(element)
    if not P.FieldsAccessible(element, ownerFields) then return false end
    if multipleTags[element.tag] then
        if not P.Accessible(element.ids) then return false end
        if type(element.ids) == "table" then
            for _, id in ipairs(element.ids) do if not P.Accessible(id) then return false end end
        end
    end
    return true
end

function P.StepReadable(step)
    if not P.StepHeaderReadable(step) then return false end
    for _, element in ipairs(step.elements or {}) do
        if not P.ElementReadable(element) then return false end
    end
    return true
end

local function QuestCandidates(element)
    if not multipleTags[element.tag] or type(P.Public(element.ids)) ~= "table" then return nil end
    local ids, seen = {}, {}
    for _, value in ipairs(element.ids) do
        local id = P.ID(value)
        if id and not seen[id] then
            seen[id], ids[#ids+1] = true, id
        end
    end
    return #ids > 0 and ids or nil
end
local function NoNativeQuestState() end

function P.Call(object, name, ...)
    object = P.Public(object)
    local fn = object and object[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

function P.Text(rxp, value)
    value = String(value)
    if not value then return nil end
    value = String(P.Call(rxp.settings, "ReplaceColors", value)) or value
    value = String(P.Call(rxp.locale, "Get", value)) or value
    value = String(P.Call(rxp, "ReplaceNpcIds", value)) or value
    value = value:gsub("|[cC]%x%x%x%x%x%x%x%x", ""):gsub("|cRXP_[A-Z]+_", ""):gsub("|[rR]", "")
        :gsub("|[Tt][^|]-|[tT]", ""):gsub("|A[^|]-|a", ""):gsub("|H.-|h(.-)|h", "%1")
        :gsub("npc:([^:]+):%d+", "%1"):gsub("::%d+", ""):gsub("\\n", "\n")
    return value:match("^%s*(.-)%s*$") ~= "" and value:match("^%s*(.-)%s*$") or nil
end

local function CoordinateText(rxp, element, text)
    if not coordinateTags[element.tag] then return false end
    if not text then return true end
    -- RXP generates this exact shape for radius-based gotos without authored
    -- text. Use its localized prefix instead of an English-only heuristic.
    local prefix = String(P.Call(rxp.locale, "Get", "Go to")) or "Go to"
    return text:sub(1, #prefix) == prefix
        and text:sub(#prefix + 1):match("^%s+[%d.]+,%s*[%d.]+%s+%([^)]*%)$") ~= nil
end

local function SingleID(values)
    local id
    if type(P.Public(values)) ~= "table" then return nil end
    for key in pairs(values) do
        if id then return nil end
        id = P.ID(key)
        if not id then return nil end
    end
    return id
end

local unitFields = { "targets", "mobs", "unitscan", "unitlist" }
local function UnitValues(element)
    for _, key in ipairs(unitFields) do
        local values = element[key]
        if not P.Accessible(values) then return nil, false end
        if values then return values, true end
    end
    return nil, true
end

local function UnitID(element)
    local values = UnitValues(element)
    local first = type(values) == "table" and Scalar(values[1])
    if type(first) == "string" then first = first:gsub("^%+", "") end
    return P.ID(first)
end

-- ============================================================
-- Native unit and quest facts
-- ============================================================

local function UnitName(element)
    local values = UnitValues(element)
    local name = type(values) == "table" and #values == 1 and String(values[1])
    if not name then return nil end
    name = name:gsub("^%+", "")
    return not tonumber(name) and name or nil
end

local function UnitCount(element)
    local values, accessible = UnitValues(element)
    if not accessible or type(values) == "table" and not P.Accessible(values[1]) then
        return 2 -- unknown identity cannot establish a single contact
    end
    return type(values) == "table" and #values or 0
end

local function Identity(rxp, element)
    local item, spell = SingleID(element.activeItems), SingleID(element.activeSpells)
    if element.tag == "usespell" then spell, item = spell or item, nil end
    if element.tag == "cast" and type(P.Public(element.ids)) == "table" and #element.ids == 1 then spell = P.ID(element.ids[1]) end
    return UnitID(element), item, spell, UnitName(element)
end

local function VisibleSkill(element)
    local text = String(element.text)
    return (element.tag == "skill" or element.tag == "maxskill") and Scalar(element.skill)
        and not element.hidden and not element.hideTooltip and not element.skipstep and text and text ~= ""
end

local function GuideLink(element)
    if element.tag ~= "link" then return end
    local url = String(element.url)
    if type(url) == "string" and url:match("^https?://[^/%?#%s]+") and not url:find("[%c%s|]") then return url end
end

local function SkillRank(rxp, element)
    if type(rxp.GetSkillLevel) == "function" then
        local skill, max = Scalar(element.skill), Scalar(element.useMaxValue)
        if skill == nil or not P.Accessible(element.useMaxValue) then return end
        local ok, rank = pcall(rxp.GetSkillLevel, skill, max)
        rank = ok and Scalar(rank)
        if type(rank) == "number" and rank >= 0 then return rank end
    end
end

local function ElementTooltip(element)
    local text = String(element.tooltip)
    if text and element.tag ~= "link"
        and not tonumber(text) then return text end
end

local function Matches(record, rxp, step)
    if not record or record.dirty or record.step ~= step or record.title ~= String(step.title) or record.sticky ~= step.sticky
        or record.completed ~= step.completed or record.stepID ~= step.stepId or record.arrowtext ~= String(step.arrowtext)
        or #record.raw ~= #(step.elements or {}) then return false end
    for index, element in ipairs(step.elements or {}) do
        local previous = record.raw[index]
        if previous.tooltip ~= ElementTooltip(element) then return false end
        if actions[element.tag] == "collect" and (previous.count ~= Number(element.count) or previous.numRequired ~= Number(element.numRequired)
            or previous.hideText ~= element.hideText or previous.itemList ~= String(element.ids)) then return false end
        if element.tag == "skill" or element.tag == "maxskill" then
            if previous.skill ~= Scalar(element.skill) or previous.level ~= Number(element.level)
                or previous.reverseLogic ~= Scalar(element.reverseLogic) or previous.skipstep ~= element.skipstep
                or previous.useMaxValue ~= Scalar(element.useMaxValue) then return false end
            if record.checkSkills and VisibleSkill(element) and previous.rank ~= SkillRank(rxp, element) then return false end
        end
        for _, field in ipairs(rawFields) do if previous[field] ~= Scalar(element[field]) then return false end end
        local ids = multipleTags[element.tag] and type(element.ids) == "table" and element.ids
        local old = previous.candidateInput
        if ids then
            if not old or #ids ~= #old then return false end
            for i, id in ipairs(ids) do if old[i] ~= id then return false end end
        elseif old then return false end
        if previous.parentIndex then
            if element.parent ~= step.elements[previous.parentIndex] then return false end
        elseif type(element.parent) == "table" and element.parent.step == step then return false end
        local npc, item, spell, name = Identity(rxp, element)
        if previous.npcID ~= npc or previous.activeItem ~= item or previous.activeSpell ~= spell
            or previous.npcName ~= name or previous.npcCount ~= UnitCount(element) then return false end
    end
    record.checkSkills = nil
    return true
end

-- The guide authors a choice number, while the game supplies the item name
-- only for the matching reward dialog. All reads happen on hover/focus.
local function RewardHint(rxp, guide, step, element, record, index, ordinal, questID, choice)
    if cacheGuide ~= guide or P.Public(rxp.currentGuide) ~= guide or cache[index] ~= record
        or not P.StepHeaderReadable(step) or not step.active or step.skip or step.completed
        or type(P.Public(guide.steps)) ~= "table" or guide.steps[index] ~= step
        or not step.elements or P.Public(step.elements[ordinal]) ~= element
        or not P.ElementReadable(element) or element.completed or element.skip or element.hidden
        or element.tag ~= "turnin" or P.ID(element.questId) ~= questID or P.ID(element.reward) ~= choice then return end
    local profile = P.Public(rxp.settings and rxp.settings.profile)
    local turnins = P.Public(rxp.questTurnIn)
    local disabled = P.Public(rxp.disabledQuests)
    if type(profile) ~= "table" or P.Public(profile.enableQuestChoiceRecommendation) ~= true
        or type(turnins) ~= "table" or P.Public(turnins[questID]) ~= element
        or not P.Accessible(rxp.disabledQuests)
        or disabled and (type(disabled) ~= "table" or not P.Accessible(disabled[questID]) or disabled[questID]) then return end
    local nativeChoice, owner = P.Call(rxp, "GetStepQuestReward", questID)
    if P.ID(nativeChoice) ~= choice or P.Public(owner) ~= element then return end
    local detail = "Guide reward choice " .. choice
    local panel = rawget(_G, "QuestFrameRewardPanel")
    local frame = rawget(_G, "QuestFrame")
    local info = rawget(_G, "QuestInfoFrame")
    local showing = P.Public(P.Call(panel, "IsShown", panel)) or
        info and P.Public(info.chooseItems) and P.Public(P.Call(frame, "IsShown", frame))
    local matchingDialog = showing and P.ID(P.Call(_G, "GetQuestID")) == questID
    if not matchingDialog and C_QuestLog and type(C_QuestLog.IsOnQuest) == "function"
        and P.Public(P.Call(C_QuestLog, "IsOnQuest", questID)) ~= true then return end
    if matchingDialog then
        local count = P.ID(P.Call(_G, "GetNumQuestChoices"))
        if not count or count <= 1 or choice > count then return end
        local name = String(P.Call(_G, "GetQuestItemInfo", "choice", choice))
        if name and name ~= "" then detail = detail .. " - " .. name end
    end
    return { text = detail, kind = "tip", status = "passive", purpose = "detail" }
end

local function Name(rxp, kind, id)
    if not id then return nil end
    if kind == "quest" then
        -- RXP.GetQuestName may expand quest-log headers. Use AWP's safe query.
        return P.Text(rxp, P.Call(NS, "ResolveQuestTitle", id))
    end
    return P.Text(rxp, P.Call(rxp, kind == "npc" and "GetNpcName"
        or kind == "item" and "GetItemName" or "GetSpellInfo", id))
end

local function QuestActionMatches(text, verb, name)
    return verb and (Common.SameText(text, verb .. " " .. name)
        or Common.SameText(text, verb .. " '" .. name .. "'")
        or Common.SameText(text, verb .. ' "' .. name .. '"')) or false
end

local function RepeatedQuestAction(text, action, name)
    if not name or action ~= "accept" and action ~= "turnin" then return false end
    local verb = action == "accept" and "Accept" or "Turn in"
    local nativeVerb
    if action == "accept" then nativeVerb = rawget(_G, "ACCEPT")
    else nativeVerb = rawget(_G, "TURN_IN_QUEST") end
    text = Common.WithoutCoordinates(text)
    return Common.SameText(text, name) or QuestActionMatches(text, verb, name) or QuestActionMatches(text, nativeVerb, name)
end

local function ShowsContact(action)
    return action == "accept" or action == "turnin" or action == "bank"
end

local function Context(rxp, title, authored, location, npc, action, questName)
    local tips, seen, suppression = {}, {}, nil
    if npc and ShowsContact(action) then
        tips[1] = { text = "Talk to " .. npc, status = "incomplete", kind = "tip", colorRole = "npc", action = "talk",
            purpose = "instruction", fullHeight = true }
        seen[Common.NormalizeText(tips[1].text):lower()] = true
    end
    for paragraph in ((authored or "") .. "\n\n"):gmatch("(.-)\n%s*\n") do
        local text = P.Text(rxp, paragraph)
        local removed
        text, removed = Common.TrimLocationSuffix(text, location)
        if removed then suppression = text and "location_suffix" or "location_only" end
        if text and RepeatedQuestAction(text, action, questName) then text, suppression = nil, "repeated_quest_action"
        elseif text and Common.RepeatsAction(text, title, location) then text, suppression = nil, "repeated_action" end
        if text and npc and (Common.SameText(text, npc) or Common.SameText(text, "Speak to " .. npc)) then text = "Talk to " .. npc end
        local key = text and Common.NormalizeText(text):lower()
        if key and not seen[key] then
            seen[key] = true
            tips[#tips + 1] = { text = text, status = "incomplete", kind = "tip", action = action, fullHeight = true }
        end
    end
    return tips, suppression
end

-- ============================================================
-- Presentation cache
-- ============================================================

function P.Invalidate(event, id)
    local changed = false
    for _, record in pairs(cache) do
        if event == "SKILL_LINES_CHANGED" then
            if record.hasSkill then record.checkSkills, changed = true, true end
        elseif not event or event == "UNIT_NAME_UPDATE" or record.dependencies[id] then
            record.dirty = true
            changed = true
        end
    end
    return changed
end

function P.Retain(indices)
    for index in pairs(cache) do if not indices[index] then cache[index] = nil end end
end

function P.ResolveStep(rxp, step)
    local guide = P.Public(rxp.currentGuide)
    local key = guide and (String(guide.key) or String(guide.group) and String(guide.name)
        and (guide.group .. "||" .. guide.name))
    if cacheGuide ~= guide or cacheGuideKey ~= key then cache, cacheGuide, cacheGuideKey = {}, guide, key end
    if not P.StepReadable(step) then
        local index = type(P.Public(step)) == "table" and Scalar(step.index)
        if index then cache[index] = nil end
        return nil, false
    end
    local index = step.index or "tip"
    local existing = cache[index]
    if Matches(existing, rxp, step) then return existing.result, false end
    local record = { step = step, title = String(step.title), sticky = step.sticky, completed = step.completed, stepID = step.stepId,
        arrowtext = String(step.arrowtext), raw = {}, dependencies = {} }
    local result = { index = step.index, stepID = step.stepId, title = P.Text(rxp, step.title), sticky = step.sticky == true,
        completed = step.completed == true, rows = {}, elements = {} }
    local groups, linkedNPC, linkedPoint, ordinals = {}, {}, {}, {}
    local linkedNames, linkedSubjects, ambiguousSubjects = {}, {}, {}
    for ordinal, element in ipairs(step.elements or {}) do ordinals[element] = ordinal end
    local groupMap, waypoint, previousContact, lastGoalTips
    local visitStart = 1
    local precedingAction, bankVisits, bankVisit
    for _, element in ipairs(step.elements or {}) do
        local action = actions[element.tag]
        -- RXP can put one .target after several deposits/withdrawals. Share
        -- only this run's implicit target, explicit parent links stay per goal.
        if action == "bank" then
            if not element.hidden and not element.hideTooltip and not element.textOnly and String(element.text) then
                bankVisits = bankVisits or {}
                bankVisit = bankVisit or {}
                bankVisits[element] = bankVisit
            else
                action = nil
            end
        elseif action then
            bankVisit = nil
        end
        local npc = UnitID(element)
        local name = UnitName(element)
        local owner = type(element.parent) == "table" and element.parent
            or element.tag == "target" and (bankVisits and bankVisits[precedingAction] or precedingAction)
        if owner then
            local subject = npc or name
            if UnitCount(element)>1 or subject and linkedSubjects[owner] and linkedSubjects[owner]~=subject then
                ambiguousSubjects[owner] = true
            end
            if subject then linkedSubjects[owner] = subject end
        end
        if npc and owner then linkedNPC[owner] = npc end
        if name and owner then linkedNames[owner] = name end
        if element.zone and type(element.parent) == "table" then linkedPoint[element.parent] = element end
        if coordinateTags[element.tag] then precedingAction = nil
        elseif action and element.tag ~= "target" and element.tag ~= "mob" then precedingAction = element end
    end
    for ordinal, element in ipairs(step.elements or {}) do
        if coordinateTags[element.tag] then
            waypoint, previousContact, lastGoalTips, visitStart = element, nil, nil, #groups + 1
        end
        if element.zone and (element.arrow or actions[element.tag] == "goto") then groupMap = element.zone end
        local raw = {}
        for _, field in ipairs(rawFields) do raw[field] = Scalar(element[field]) end
        raw.tooltip = ElementTooltip(element)
        if actions[element.tag] == "collect" then
            raw.count, raw.numRequired = Number(element.count), Number(element.numRequired)
            raw.hideText, raw.itemList = element.hideText, String(element.ids)
        end
        if element.tag == "skill" or element.tag == "maxskill" then
            raw.skill, raw.level, raw.reverseLogic = Scalar(element.skill), Number(element.level), Scalar(element.reverseLogic)
            raw.skipstep, raw.useMaxValue = element.skipstep, Scalar(element.useMaxValue)
            if VisibleSkill(element) then record.hasSkill, raw.rank = true, SkillRank(rxp, element) end
        end
        raw.npcID, raw.activeItem, raw.activeSpell, raw.npcName = Identity(rxp, element)
        raw.npcCount = UnitCount(element)
        raw.parentIndex = ordinals[element.parent]
        raw.questCandidates = QuestCandidates(element)
        if multipleTags[element.tag] and type(element.ids) == "table" then
            raw.candidateInput = {}; for i, id in ipairs(element.ids) do raw.candidateInput[i] = id end
        end
        record.raw[ordinal] = raw
        local action = actions[element.tag] or "note"
        local text = P.Text(rxp, element.text)
        if action ~= "bank" then
            text = text or P.Text(rxp, element.rawtext) or P.Text(rxp, element.title) or P.Text(rxp, element.tooltipText)
        elseif not (bankVisits and bankVisits[element]) or not text then
            -- Bank directives without a visible instruction only drive RXP's automation.
            action, text = "note", nil
        end
        local coordinateOnly = CoordinateText(rxp, element, text)
        local questID = P.ID(element.questId)
        if raw.questCandidates then
            -- Native multi-quest directives repeatedly assign questId while
            -- examining candidates. The last assignment is not an owner.
            local selector = NS.Internal.GuideQuestSelection
            questID = selector and selector.Select(action, raw.questCandidates, #raw.questCandidates > 1,
                NoNativeQuestState, rxp, true) or nil
        end
        local itemID = (action == "collect" or action == "buy") and P.ID(element.id) or raw.activeItem
        local spellID = raw.activeSpell or action == "cast" and P.ID(element.id)
        local questName = Name(rxp, "quest", questID)
        local subject = questName
        local title = text
        local titleSource = title and (coordinateOnly and "generated_coordinate_text" or "authored_text") or "none"
        if action == "talk" and not title and (raw.npcID or raw.npcName) then
            local name = Name(rxp, "npc", raw.npcID) or P.Text(rxp, raw.npcName)
            if name then title = "Talk to " .. name; titleSource = "localized_identity" end
        end
        if subject and (action == "accept" or action == "turnin") then
            title = (action == "accept" and "Accept '" or "Turn in '") .. subject .. "'"
            titleSource = "localized_identity"
        elseif raw.questCandidates then
            title = action == "accept" and "Accept Available Quest" or "Turn In Available Quest"
            titleSource = "unresolved_quest_alternative"
        elseif (action == "complete" or action == "goto") and questID and NS.ResolveQuestObjectiveText then
            local ok, objective = pcall(NS.ResolveQuestObjectiveText, questID, P.ID(element.obj or element.objIndex))
            local localized = ok and P.Text(rxp, objective)
            if localized then title = localized; titleSource = "localized_objective" end
        elseif itemID or spellID then
            subject = Name(rxp, itemID and "item" or "spell", itemID or spellID)
            if subject then title = (prefixes[action] or "Use") .. " "
                .. ((Number(element.qty) or 1) > 1 and tostring(Number(element.qty)) .. " " or "") .. subject end
            if subject then titleSource = "localized_identity" end
        end
        if title and title:find("%*quest%*") then
            title = P.Text(rxp, element.rawtext)
            titleSource = title and "authored_text" or "none"
        end
        local linked = linkedPoint[element]
        local map = element.zone or linked and linked.zone or groupMap
        local mapInfo = type(map) == "number" and P.Public(P.Call(C_Map, "GetMapInfo", map))
        local location = type(mapInfo) == "table" and String(mapInfo.name) or nil
        local concise, locationRemoved = Common.TrimLocationSuffix(title, location)
        if concise and locationRemoved then
            title, titleSource = concise, titleSource .. "_without_location"
        end
        local contactOwner = element
        if action == "bank" and raw.npcCount == 0 and not linkedSubjects[element] and not ambiguousSubjects[element] then
            contactOwner = bankVisits[element]
        end
        local linkedID, linkedName = linkedNPC[contactOwner], linkedNames[contactOwner]
        local npcID = raw.npcID or linkedID
        local npc = Name(rxp, "npc", npcID) or P.Text(rxp, raw.npcName or linkedName)
        local verifiedName = raw.npcCount <= 1 and not ambiguousSubjects[contactOwner] and npc or nil
        local conflictingTarget = npc and ShowsContact(action) and (raw.npcID and linkedID and raw.npcID ~= linkedID
            or linkedName and not Common.SameText(npc, linkedName)
            or raw.npcName and not Common.SameText(npc, raw.npcName))
        if action == "bank" then
            if conflictingTarget then verifiedName = nil end
            npc = verifiedName
        end
        local authored = actions[element.tag] ~= "bank" and P.Text(rxp, element.rawtext) or text
        local tips, suppression = Context(rxp, title, authored, location, npc, action, questName)
        local fact = { ordinal = ordinal, action = action, title = title, tips = tips, suppression = suppression,
            tag = element.tag, role = coordinateTags[element.tag] and "waypoint" or action == "note" and "instruction" or "action",
            coordinateOnly = coordinateOnly, titleSource = titleSource,
            contextSource = #tips > 0 and "distinct_instruction" or "none", questID = questID,
            questCandidates = raw.questCandidates, itemID = itemID, spellID = spellID, npcID = npcID,
            npcName = verifiedName,
            objectiveIndex = P.ID(element.obj or element.objIndex), textOnly = element.textOnly, completed = element.completed,
            skip = element.skip, hidden = element.hidden, location = location,
            flightDestination = element.tag == "fly" and P.Text(rxp, element.location) or nil,
            semanticKind = (questID or raw.questCandidates) and "quest" or travel[action] and "travel" or "guide",
            semanticTravelType = travel[action] }
        result.elements[ordinal] = fact
        for _, id in ipairs(raw.questCandidates or {}) do record.dependencies[id] = true end
        for _, id in ipairs({ questID or false, itemID or false, spellID or false, npcID or false }) do
            if id then record.dependencies[id] = true end
        end
        local link = GuideLink(element)
        if link and title and not element.hidden then
            previousContact, lastGoalTips = nil, nil
            groups[#groups + 1] = { text = title, kind = "goal", action = "note", fullHeight = true,
                linkURL = link, hideActions = true, objectiveKey = "link:" .. index .. ":" .. ordinal }
        elseif title and not element.hidden and not element.hideTooltip and element.tag ~= "link" and not (element.tag == "target" and not text)
            and not (action == "collect" and (element.hideText or raw.numRequired == 0 and not raw.text))
            and not ((element.tag == "skill" or element.tag == "maxskill") and not P.Text(rxp, element.text))
            and not (element.parent and not text and (raw.npcID or raw.npcName)) then
            -- A successful bank operation sets both flags. A manual checkbox only sets skip.
            local skipped = element.skip and not (action == "bank" and element.completed)
            local status = not element.textOnly and (skipped and "skipped" or element.completed and "complete") or "incomplete"
            local viewerTips = tips
            local preceding
            if #groups >= visitStart then preceding = groups[#groups] end
            if npc and ShowsContact(action) then
                -- Context retains the contact for the arrow. The Viewer
                -- shows a verified actor once, before this visit's actions.
                viewerTips = {}
                local contact
                if fact.npcName and not conflictingTarget then
                    contact = Common.QuestContactHeading("Talk to " .. fact.npcName, npcID or fact.npcName,
                        linked and coordinateTags[linked.tag] and linked or waypoint)
                    -- Some banking visits name the banker just before the goto.
                    local beforePoint = action == "bank" and step.elements[ordinal - 1] == waypoint and step.elements[ordinal - 2]
                    if not preceding and beforePoint and beforePoint.textOnly and not beforePoint.tag
                        and Common.SameText(P.Text(rxp, beforePoint.text), contact.text) then
                        preceding = groups[#groups]
                    end
                    if preceding and (preceding.action == "note" or preceding.action == "talk")
                        and Common.SameText(Common.WithoutCoordinates(preceding.text), contact.text) then
                        preceding.colorRole = "npc"
                    else
                        -- Text-only instructions can be folded into the
                        -- previous goal. Move just its trailing contact.
                        local priorTips = preceding and preceding.tips
                        local last = priorTips and priorTips[#priorTips]
                        if preceding and priorTips and last and Common.SameText(Common.WithoutCoordinates(last.text), contact.text) then
                            -- Keep the authored instruction available to the
                            -- route resolver when moving it in the Viewer.
                            if priorTips == lastGoalTips then
                                preceding.tips = {}
                                for i = 1, #priorTips - 1 do preceding.tips[i] = priorTips[i] end
                            else
                                table.remove(priorTips)
                            end
                        end
                        if not Common.SameQuestContact(previousContact, contact) then groups[#groups + 1] = contact end
                    end
                end
                for i = 2, #tips do
                    if not contact or not Common.IsQuestContactLine(tips[i].text, action, fact.npcName) then
                        viewerTips[#viewerTips + 1] = tips[i]
                    end
                end
                previousContact = contact
            elseif action ~= "note" or not element.textOnly then
                previousContact = nil
            end
            local row = { text = title, status = status, kind = "goal", action = action,
                fullHeight = true, tips = viewerTips, questID = questID, questIDs = raw.questCandidates }
            if raw.tooltip then
                local detail = P.Text(rxp, raw.tooltip)
                if detail and not Common.SameText(detail, title) then
                    row.hoverTips = { { text = detail, kind = "tip", status = "passive", purpose = "detail" } }
                end
            end
            local reward = element.tag == "turnin" and questID and status == "incomplete" and not element.textOnly
                and P.ID(raw.reward)
            if reward then
                row.resolveHover = function(currentRow)
                    local hint = RewardHint(rxp, guide, step, element, record, index, ordinal, questID, reward)
                    if not hint then return currentRow.hoverTips end
                    local details = {}
                    for _, tip in ipairs(currentRow.hoverTips or {}) do details[#details + 1] = tip end
                    details[#details + 1] = hint
                    return details
                end
            end
            if VisibleSkill(element) then
                row.action = "learn"
                if not raw.reverseLogic then row.text = Common.WithProgress(title, raw.rank, raw.level) end
            elseif action == "collect" and raw.count and (raw.numRequired or 0) > 0 then
                -- RestedXP has already accounted for bank, quest and skill
                -- conditions. Its effective requirement can differ from qty.
                local label = subject and ("Collect " .. subject) or title
                row.text = Common.WithProgress(label, raw.count, raw.numRequired)
            end
            if itemID and not (type(raw.itemList) == "string" and raw.itemList:find("%d+%D+%d+")) then
                row.tooltipKind, row.tooltipID = "item", itemID
            elseif spellID then row.tooltipKind, row.tooltipID = "spell", spellID
            elseif element.tag == "train" and P.ID(element.id) then row.tooltipKind, row.tooltipID = "spell", P.ID(element.id) end
            if row.action == "note" and element.textOnly and preceding and not preceding.linkURL then
                local tip = { text = title, kind = "tip", status = "incomplete", fullHeight = true }
                preceding.tips[#preceding.tips + 1] = tip
                if lastGoalTips and lastGoalTips ~= preceding.tips then lastGoalTips[#lastGoalTips + 1] = tip end
            else
                groups[#groups + 1], lastGoalTips = row, tips
            end
        end
    end
    result.rows = Common.GroupTipRows(groups)
    result.title = result.title or (groups[1] and groups[1].text) or "Guide step"
    record.result = result; cache[index] = record
    return result, true
end

-- ============================================================
-- Target presentation
-- ============================================================

-- Native arrow labels often identify an NPC, while the owning objective says
-- what to do there. Preserve the objective as the primary action and select
-- distinct interaction/procedure text separately, using the same cached facts
-- that feed the Viewer. An arrow label remains primary for a bare waypoint.
function P.ResolveTargetPresentation(rxp, step, waypoint, resolved, fact, waypointOrdinal)
    local arrow = P.Text(rxp, waypoint.arrowtext)
    local arrowSource = arrow and "waypoint_arrowtext" or nil
    if not arrow then
        arrow = P.Text(rxp, step.arrowtext)
        arrowSource = arrow and "step_arrowtext" or nil
    end
    local previous = fact.presentation
    if previous and previous.arrow == arrow and previous.arrowSource == arrowSource
        and previous.waypointOrdinal == waypointOrdinal then return previous end
    local primaryAction = fact.role == "action" and fact.title ~= nil
    local title = primaryAction and fact.title or arrow or fact.title
    local titleSource = primaryAction and fact.titleSource or arrowSource or fact.titleSource
    local context, contextSource
    local function consider(text, source)
        text = Common.TrimLocationSuffix(text, fact.location)
        if not context and text and not Common.RepeatsAction(text, title, fact.location) then
            context, contextSource = text, source
        end
    end
    for _, tip in ipairs(fact.tips) do consider(tip.text, fact.contextSource) end
    if primaryAction then consider(arrow, arrowSource) end
    -- A preceding authored instruction within this waypoint's objective group
    -- can explain the interaction (e.g. kill a named enemy to collect an item).
    -- Do not cross another action or borrow text from another waypoint group.
    if waypointOrdinal and fact.ordinal and waypointOrdinal < fact.ordinal then
        for index = fact.ordinal - 1, waypointOrdinal + 1, -1 do
            local support = resolved.elements[index]
            local element = step.elements[index]
            local companion = element.textOnly and (element.tag == "use" or element.tag == "usespell")
            if support.role == "waypoint" or (support.role == "action" and support.action ~= "talk" and not companion) then break end
            if support.tag ~= "link" and not support.hidden and not support.skip and not support.completed then
                consider(support.title, "preceding_instruction")
            end
        end
    end
    if fact.questCandidates and #fact.questCandidates > 1 then
        local interaction, quest = Common.DescribeQuestAlternative(fact.action, fact.questID and title or nil, arrow or context)
        if interaction then title, context = interaction, quest end
    end
    previous = { title = title, context = context, titleSource = titleSource,
        contextSource = contextSource or "none", arrow = arrow, arrowSource = arrowSource,
        waypointOrdinal = waypointOrdinal }
    fact.presentation = previous
    return previous
end

-- The common classifier uses the selected destination, not another waypoint's
-- location. Memoize its result on AWP-owned facts so unchanged refreshes do
-- not repeat coordinate/POI checks.
function P.ResolveTravelType(fact, mapID, x, y, title, context)
    if not fact.semanticTravelType then return nil end
    local previous = fact.navigation
    if previous and previous.mapID == mapID and previous.x == x and previous.y == y
        and previous.title == title and previous.context == context then return previous.value end
    local value = P.Call(NS, "ClassifyTravelSemantics", fact.action, mapID, x, y, title, context)
        or fact.semanticTravelType
    fact.navigation = { mapID = mapID, x = x, y = y, title = title, context = context, value = value }
    return value
end

local function MatchesObjective(element, fact, questID, objectiveIndex)
    return fact and fact.tag ~= "link" and (fact.title or fact.role == "action" and (fact.questID or fact.itemID or fact.spellID))
        and not element.completed and not element.skip and not element.hidden
        and (not questID or tonumber(element.questId) == questID)
        and (not objectiveIndex or tonumber(element.obj or element.objIndex) == objectiveIndex)
end

-- ============================================================
-- Waypoint grouping
-- ============================================================

local function StartsWaypointGroup(element, fact, questID, objectiveIndex)
    return not fact.coordinateOnly or type(element.parent) == "table"
        or tonumber(element.questId) ~= questID
        or tonumber(element.obj or element.objIndex) ~= objectiveIndex
end

function P.OwnerOrdinal(step, waypoint, resolved)
    if not P.ElementReadable(waypoint) or not resolved then return nil, "restricted_waypoint" end
    local source = waypoint
    for _ = 1, 8 do
        local ancestor = source.source or source.anchor
        if type(ancestor) ~= "table" then break end
        if not P.ElementReadable(ancestor) then return nil, "restricted_waypoint_owner" end
        source = ancestor
    end
    local at, ownerIndex
    local owner = type(waypoint.parent) == "table" and waypoint.parent or source.parent
    if type(owner) == "table" and not P.ElementReadable(owner) then return nil, "restricted_waypoint_owner" end
    for index, element in ipairs(step.elements or {}) do
        if element == waypoint or element == source then at = index end
        if element == owner and element.tag ~= "link" then ownerIndex = index end
    end
    if ownerIndex then return ownerIndex, "linked_objective", at end
    if not at then return nil, "unassociated_waypoint" end
    local selected = resolved.elements[at]
    if selected.title and selected.titleSource == "localized_objective" then return at, "waypoint_objective", at end
    if selected.title and not selected.coordinateOnly then return at, "authored_waypoint", at end
    local questID = tonumber(source.questId)
    local objectiveIndex = tonumber(source.obj or source.objIndex)
    local instruction, interaction
    for index = at + 1, #step.elements do
        local element, fact = step.elements[index], resolved.elements[index]
        if fact.role == "waypoint" then
            -- Consecutive unlabeled gotos/line points can lead to one action.
            -- Keep the selected coordinates, only share that action's text.
            if instruction or interaction or StartsWaypointGroup(element, fact, questID, objectiveIndex) then break end
        elseif MatchesObjective(element, fact, questID, objectiveIndex) then
            if fact.role == "action" then
                -- RXP's .use/.usespell directives expose buttons and are
                -- explicitly textOnly. They explain an objective, they are
                -- not a completion condition that can take its ownership.
                if element.textOnly and (element.tag == "use" or element.tag == "usespell") then instruction = instruction or index
                elseif fact.action == "talk" then interaction = interaction or index
                else return index, "following_objective", at end
            else instruction = instruction or index end
        end
    end
    if interaction then return interaction, "following_objective", at end
    if instruction then return instruction, "following_instruction", at end
    for index = at - 1, 1, -1 do
        local element, fact = step.elements[index], resolved.elements[index]
        if fact.role == "waypoint" then break end
        if MatchesObjective(element, fact, questID, objectiveIndex) then
            return index, "preceding_objective", at
        end
    end
    return at, "waypoint", at
end
