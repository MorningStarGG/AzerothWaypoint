-- ============================================================
-- Polestar guide presentation
-- ============================================================
--
-- Builds Polestar step rows from native goals and adds nearby opportunities
-- when the guide supplies them.

local NS = _G.AzerothWaypointNS
local Common = NS.Internal.GuidePresentation
local Source = NS.Internal.GuideSourceRuntime
local EMPTY = {}
local P = {}
NS.Internal.PolestarPresentation = P

function P.Accessible(value)
    return not (issecretvalue and issecretvalue(value))
        and (not canaccessvalue or canaccessvalue(value))
        and (type(value) ~= "table" or not canaccesstable or canaccesstable(value))
end

function P.Public(value)
    if P.Accessible(value) then return value end
    return nil
end

function P.Table(value)
    if type(P.Public(value)) == "table" then return value end
    return nil
end

function P.Scalar(value)
    local scalar = Source.Scalar(P.Public(value))
    if type(scalar) == "number" and math.abs(scalar) == math.huge then return nil end
    return scalar
end

function P.FieldsReadable(value, fields)
    if not P.Table(value) then return false end
    for _, key in ipairs(fields) do if not P.Accessible(value[key]) then return false end end
    return true
end

function P.Call(object, method, ...)
    local fn = P.Table(object) and P.Public(object[method])
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

function P.Text(value)
    return Source.PlainText(P.Public(value))
end

local coordinateFields = { "map", "x", "y", "f", "z", "c", "wx", "wy" }
function P.Coordinates(runtime, point)
    if not P.FieldsReadable(point, coordinateFields) then return nil end
    local map, x, y
    if point.f then
        map, x, y = P.Call(runtime.Nav, "LiveCoords", point)
    elseif point.map and point.x and point.y then
        map, x, y = point.map, point.x, point.y
    elseif point.c and point.wx and point.wy and point.map then
        x, y = P.Call(runtime.Compat, "WorldToMap", point.c, point.wx, point.wy, point.map)
        map = point.map
    end
    if not P.Accessible(map) or not P.Accessible(x) or not P.Accessible(y) then return nil end
    if type(map) ~= "number" or map <= 0 or map >= math.huge or type(x) ~= "number" or type(y) ~= "number"
        or x ~= x or y ~= y or x < 0 or y < 0 or x > 100 or y > 100 then return nil end
    return map, x / 100, y / 100
end

function P.Paragraphs(value)
    local paragraphs = {}
    if type(P.Public(value)) ~= "string" then return paragraphs end
    value = value:gsub("\r\n", "\n")
    for paragraph in (value .. "\n\n"):gmatch("(.-)\n[ \t]*\n") do
        local text = P.Text(paragraph)
        if text then paragraphs[#paragraphs + 1] = text end
    end
    return paragraphs
end

local actions = {
    accept = "accept", turnin = "turnin", complete = "complete", collect = "collect",
    kill = "kill", interact = "click", use = "use", cast = "cast", talk = "talk",
    goto = "travel", explore = "travel", fly = "flight", flight = "flight",
    taxi = "flight", boat = "ship", zeppelin = "zeppelin", airship = "airship", tram = "tram",
    hearth = "hearth", sethome = "bind", train = "learn", craft = "craft",
    buy = "buy", auction = "buy", vendor = "buy", die = "travel", enter = "travel",
    getfp = "learnflight", task = "note", note = "note",
    level = "level", money = "note", wait = "note", abandon = "info", destroy = "info",
    deposit = "use", equip = "use", buff = "cast", skill = "learn", learn = "learn", spec = "learn",
    rep = "complete", achieve = "achieve", way = "info", gather = "collect",
}
local travel = { travel = "travel", flight = "taxi", ship = "ship", zeppelin = "zeppelin", airship = "airship",
    tram = "travel", hearth = "hearth", bind = "inn", learnflight = "taxi" }
local fields = { "index", "step", "group", "t", "status", "text", "verb", "subject", "subjectKind", "detail", "level",
    "note", "map", "x", "y", "f", "z", "quest", "oi", "npc", "npcName", "item", "spell", "object",
    "tickable", "ticked", "folded", "header", "optional", "specState", "wayState", "startsQuest", "starterNote", "unavailable", "unavailableText",
    "noticeText", "hearthText", "purposeText", "keptGreyText", "directText", "lost", "starterOf", "useItem", "entrance", "escort", "carriedTo",
    "xpLeft", "readyXp", "handInFirst", "dismissed", "alternatives", "spots", "spread", "exact" }
local nestedFields = { "objectiveLines", "progress", "starter", "source", "party", "lvl", "rewards" }
local rowActions = { travel = "goto", flight = "fly", ship = "ferry", zeppelin = "ferry", airship = "ferry", tram = "ferry", bind = "home", learnflight = "fpath" }
local instructionHelpers = { "SourceLine", "StarterLine", "GroupLine", "EscortLine", "FinderLine", "CarriedLine", "MaterialsLine" }

local materialFields = { "bank", "mail", "toGet", "price", "listed", "age" }
local rewardLists = { "choices", "items" }
local groupFields = { "kind", "id", "name", "map" }
local viewFields = { "index", "title", "note", "why", "travel", "chosen", "skipped", "live", "along", "label", "section", "focus", "current" }
local viewOwnerFields = { "index", "skipped", "live", "along", "section", "focus", "current" }
local ownerFields = { "index", "step", "group", "t", "status", "quest", "oi", "npc", "item", "spell", "object",
    "map", "x", "y", "f", "z", "unavailable", "tickable", "ticked", "folded", "header", "optional", "useItem",
    "specState", "wayState", "appeared", "here", "alternatives", "spots" }

function P.OwnerReadable(goal)
    return P.FieldsReadable(goal, ownerFields)
end

-- Native views are normally public. Copy only an affected record, preserving
-- the native indices and omitting values the client does not allow us to read.
local function ReadableTree(value, depth)
    if not P.Accessible(value) then return false end
    if type(value) == "table" and depth > 0 then
        for key, child in pairs(value) do
            if not P.Accessible(key) or not ReadableTree(child, depth - 1) then return false end
        end
    end
    return true
end

local function CopyReadable(value, depth)
    if not P.Accessible(value) then return nil end
    if type(value) ~= "table" or depth == 0 then return value end
    local copy = {}
    for key, child in pairs(value) do
        if P.Accessible(key) then copy[key] = CopyReadable(child, depth - 1) end
    end
    return copy
end

function P.SafeGoal(goal)
    if not P.OwnerReadable(goal) then return nil end
    if ReadableTree(goal, 4) then return goal end
    return CopyReadable(goal, 4)
end

function P.SafeView(view)
    if not P.FieldsReadable(view, viewOwnerFields) or not P.Table(view.goals) then return nil end
    if ReadableTree(view, 5) then return view end
    local copy = CopyReadable(view, 5)
    if type(copy) ~= "table" or type(copy.goals) ~= "table" then return nil end
    for index, goal in ipairs(view.goals) do
        if not P.OwnerReadable(goal) then copy.goals[index] = { index = index, status = "na" } end
    end
    return copy
end

local function ObserveScalars(observation, values)
    if not P.Table(values) then observation:Push(nil); return end
    for key, value in pairs(values) do
        if P.Scalar(key) ~= nil and P.Scalar(value) ~= nil then
            observation:Push(key); observation:Push(value)
        end
    end
    observation:Push("end_scalars")
end

-- ============================================================
-- Change detection for native goals
-- ============================================================

-- The same bounded fields used by CopyGoal, read without allocating copies.
-- No native view/table survives this observation or the subsequent refresh.
function P.ObserveGoal(observation, goal, checked)
    if not checked then goal = P.SafeGoal(goal) end
    if not goal then observation:Push("restricted_goal"); return end
    for _, key in ipairs(fields) do observation:Push(goal[key]) end
    for _, key in ipairs(nestedFields) do ObserveScalars(observation, goal[key]) end
    local starter = goal.starter
    ObserveScalars(observation, starter and starter.source)
    for _, objective in ipairs(goal.objectiveLines or EMPTY) do
        observation:Push(objective.text); observation:Push(objective.cur); observation:Push(objective.max)
    end
    local rewards = goal.rewards
    for _, key in ipairs(rewardLists) do
        for _, item in ipairs(rewards and rewards[key] or EMPTY) do ObserveScalars(observation, item) end
        observation:Push("end_rewards")
    end
    local material = goal.materials
    for _, key in ipairs(materialFields) do observation:Push(material and material[key]) end
    for index = 1, 2 do
        local alt = material and material.alts and material.alts[index]
        observation:Push(alt and alt.name); observation:Push(alt and alt.count)
    end
end

function P.ObserveStep(observation, view, checked)
    if not checked then view = P.SafeView(view) end
    for _, key in ipairs(viewFields) do observation:Push(view and view[key]) end
    -- Group order and membership are display inputs even when the goals and
    -- their coordinates have not changed. Never retain the native group table.
    for _, group in ipairs(view and view.groups or EMPTY) do
        for _, key in ipairs(groupFields) do observation:Push(group[key]) end
        for _, index in ipairs(group.goals or EMPTY) do observation:Push(index) end
        observation:Push("end_group")
    end
    observation:Push("end_groups")
    for _, goal in ipairs(view and view.goals or EMPTY) do
        P.ObserveGoal(observation, goal, true)
    end
    observation:Push("end_step")
end

function P.CopyGoal(goal)
    goal = P.Table(goal) or EMPTY
    local copy = {}
    for _, key in ipairs(fields) do
        copy[key] = P.Scalar(goal[key])
    end
    for _, key in ipairs(nestedFields) do
        if P.Table(goal[key]) then
            local data = {}
            for k, v in pairs(goal[key]) do
                if P.Scalar(k) ~= nil then data[k] = P.Scalar(v) end
                if key == "objectiveLines" and type(P.Scalar(k)) == "number" and P.Table(v) then
                    data[k] = { text = P.Scalar(v.text), cur = P.Scalar(v.cur), max = P.Scalar(v.max) }
                elseif key == "starter" and P.Scalar(k) == "source" and P.Table(v) then
                    local source = {}
                    for name, value in pairs(v) do
                        if P.Scalar(name) ~= nil then source[name] = P.Scalar(value) end
                    end
                    data.source = source
                end
            end
            copy[key] = data
        end
    end
    if P.Table(goal.materials) then
        ---@type table<string, any>
        local material = { alts = {} }
        for _, key in ipairs({ "bank", "mail", "toGet", "price", "listed", "age" }) do
            local value = P.Scalar(goal.materials[key])
            if type(value) == "number" then material[key] = value end
        end
        material.bank, material.mail, material.toGet = material.bank or 0, material.mail or 0, material.toGet or 0
        for index = 1, math.min(2, P.Table(goal.materials.alts) and #goal.materials.alts or 0) do
            local alt = goal.materials.alts[index]
            if P.Table(alt) and type(P.Scalar(alt.name)) == "string" and type(P.Scalar(alt.count)) == "number" then
                material.alts[#material.alts + 1] = { name = alt.name, count = alt.count }
            end
        end
        copy.materials = material
    end
    return copy
end

-- ============================================================
-- Goal and step presentation
-- ============================================================

function P.Resolve(runtime, goal, group)
    local action = actions[goal.t] or "note"
    local title = P.Text(P.Call(runtime.UI, "PlainGoalText", goal)) or P.Text(goal.text)
    if not title then
        title = P.Text((goal.verb or "") .. " " .. (goal.subject or ""))
    end
    if not title then return nil end
    if type(goal.objectiveLines) == "table" and #goal.objectiveLines > 0 then
        local objectives = {}
        for _, objective in ipairs(goal.objectiveLines) do
            if P.Text(objective.text) then
                local text = P.Text(objective.text)
                if type(objective.cur) == "number" and type(objective.max) == "number" and objective.max > 0 then
                    text = string.format("%d/%d %s", objective.cur, objective.max, text)
                end
                objectives[#objectives + 1] = text
            end
        end
        if #objectives > 0 then title = table.concat(objectives, ", ") end
    elseif goal.progress and type(goal.progress.cur) == "number" and type(goal.progress.max) == "number" and goal.progress.max > 0 then
        title = string.format("%s (%d/%d)", title, goal.progress.cur, goal.progress.max)
    end
    local context, source
    local groupKind = group and group.kind
    local groupName = group and P.Text(group.name)
    local npcName = P.Text(goal.npcName) or (groupKind == "npc" and groupName or nil)
    local handoff = action == "accept" or action == "turnin"
    -- The native group identifies the actor. Direct hand-in text describes
    -- quest-log behavior, and a folded starter still tells you to get the item.
    local objectName = handoff and not npcName and not goal.starterOf
        and groupKind == "object" and groupName or nil
    local candidates = {}
    local function add(text)
        for _, paragraph in ipairs(P.Paragraphs(text)) do candidates[#candidates + 1] = paragraph end
    end
    if handoff and npcName and not goal.starterOf then
        add("Talk to " .. npcName)
    end
    add(goal.detail); add(goal.note); add(goal.unavailableText); add(goal.noticeText)
    add(goal.hearthText); add(goal.purposeText); add(goal.keptGreyText); add(goal.directText)
    for _, method in ipairs(instructionHelpers) do add(P.Call(runtime.UI, method, goal)) end
    if goal.useItem then add("Use " .. goal.useItem) end
    local notes, seen = {}, {}
    local location = groupKind == "here" and groupName or nil
    for _, text in ipairs(candidates) do
        local clean = Common.TrimLocationSuffix(text, location)
        if clean and not Common.LocationOnly(clean, location) and not Common.RepeatsAction(clean, title, location)
            and not seen[clean:lower()] then
            seen[clean:lower()] = true
            notes[#notes + 1] = { text = clean, kind = "tip", status = "passive", fullHeight = true }
        end
    end
    if objectName then
        local click = objectName:lower():match("^the%s") and "Click " or "Click the "
        context, source = click .. objectName, "native_quest_object"
    elseif notes[1] then
        context, source = notes[1].text, "native_instruction"
    end
    return { title = title, context = context, action = action, travelType = travel[action],
        destinationName = npcName or objectName or location,
        destinationKind = npcName and "npc" or groupKind,
        questID = goal.quest, status = goal.status == "done" and "complete" or goal.status == "skipped" and "skipped" or "incomplete",
        tips = notes, titleSource = "native_goal", contextSource = source,
        suppression = not context and #candidates > 0 and "repeated_or_location" or nil }
end

function P.GoalFacts(runtime, view, goal)
    goal = P.SafeGoal(goal)
    if not goal then return end
    local reading = P.SafeGoal(P.Call(runtime.UI, "ReadingGoal", view, goal)) or goal
    local copied = P.CopyGoal(reading)
    return copied, P.Resolve(runtime, copied, view.groups and view.groups[goal.group]), reading
end

-- Native profession rows own the choices and counts they cover. Keep the
-- regular guide rows for work the native models do not cover.
function P.ProfessionRows(runtime, view, step, guide, epoch)
    local engine = runtime.Engine
    local rows, covered = {}, {}
    local function model(region)
        local result = P.Table(P.Call(engine, "KindModel", region, view, "profession"))
        if result and not ReadableTree(result, 5) then result = nil end
        for _, index in ipairs(result and result.covers or EMPTY) do covered[index] = true end
        return result
    end
    local function row(text, status, kind, id, detail)
        if not text or text == "" then return end
        local entry = { text = text, kind = "goal", action = "learn", status = status,
            fullHeight = true, hideActions = true, tooltipKind = kind, tooltipID = id,
            hoverTips = detail and { { text = detail, kind = "tip", status = "passive" } } or nil }
        rows[#rows + 1] = entry
        return entry
    end
    local meter = model("meter")
    if meter then
        for _, skill in ipairs(meter.pair or { meter }) do
            local name = P.Text(skill.name)
            if name then
                local text = skill.learned == false and (name .. " (not learned)")
                    or Common.WithProgress(name, skill.value, skill.max)
                row(text, "passive").role = "heading"
            end
        end
    end
    local choice = model("choice")
    if choice then
        local known
        for _, option in ipairs(choice.options or EMPTY) do known = known or option.state == "known" end
        row(P.Text(choice.title) or "Choose a specialization", "passive").role = "heading"
        for _, option in ipairs(choice.options or EMPTY) do
            local state = option.state == "known" and "Learned" or option.state == "picked" and "Selected"
                or known and "Locked"
            local name = P.Text(option.name)
            local entry = name and row(state and (name .. " (" .. state .. ")") or name,
                option.state == "known" and "complete" or "incomplete", "spell", option.spell, P.Text(option.note))
            if entry and not known then
                entry.interaction = { provider = "polestar", action = "profession_spec", guide = guide,
                    step = view.index, goal = option.goalIndex, epoch = epoch }
            end
        end
        if choice.skip then
            local entry = row(P.Text(choice.skip.text), choice.skip.on and "complete" or "incomplete")
            if entry and not known then
                entry.interaction = { provider = "polestar", action = "profession_spec", guide = guide,
                    step = view.index, goal = choice.skip.goalIndex, epoch = epoch }
            end
        end
        row(P.Text(choice.note), "passive")
    end
    local get = model("get")
    local shortage = get and get.bagShort
    if shortage then
        local language = runtime.L or EMPTY
        local key = "Needs %d bag slots (%d free)"
        local warning = row((language[key] or key):format(shortage.need, shortage.free), "warning")
        warning.kind, warning.role, warning.purpose = "info", "support", "warning"
    end
    step.bagSlotsNeeded, step.bagSlotsFree = shortage and shortage.need, shortage and shortage.free
    if get then
        step.materialBagItems = {}
        for _, item in ipairs(get.items or EMPTY) do
            local material = {
                item = item.item, need = item.need, have = item.have, done = item.done,
            }
            for _, way in ipairs(item.ways or EMPTY) do
                if way.way == "buy" then
                    material.buy = true
                    material.priceCount, material.priceCopper, material.priceSource = way.toGet, way.copper, way.priceFrom
                    break
                end
            end
            step.materialBagItems[#step.materialBagItems + 1] = material
        end
    end
    local function addAreas(areas)
        for _, area in ipairs(areas and areas.list or EMPTY) do
            local kinds = area.kinds
            local name = P.Text(area.name or area.place or area.zone)
            if name then
                row(name, "passive", nil, nil, P.Text(kinds and (kinds.all or kinds.words or kinds.short)))
            end
        end
    end
    for _, item in ipairs(get and get.items or EMPTY) do
        local name = P.Text(item.name)
        if name then row(Common.WithProgress(name, item.have, item.need),
            item.done and "complete" or "incomplete", "item", item.item).role = "heading" end
        for _, way in ipairs(item.ways or EMPTY) do
            local pickup = way.way == "bank" and "Take from your bank" or way.way == "mail" and "Take from your mail"
            local label = pickup or P.Text(way.verb) or (way.way == "buy" and "Buy at the Auction House"
                or way.way == "vendor" and "Buy from a vendor" or "Gather")
            label = (runtime.L and runtime.L[label]) or label
            if way.npc and P.Text(way.npc) then label = label .. " · " .. P.Text(way.npc) end
            if way.current and #item.ways > 1 then label = label .. " (selected)" end
            local entry = row(label, item.done and "complete" or "incomplete", "item", item.item)
            if not item.done then
                entry.interaction = { provider = "polestar", action = "profession_material", guide = guide,
                    step = view.index, goal = way.goalIndex, epoch = epoch, item = item.item, way = way.way }
            end
            if way.current and not item.done then addAreas(way.areas) end
        end
    end
    -- Gathering-only models add details to the existing goal rows.
    if not get then
        local areas = P.Table(P.Call(engine, "KindModel", "areas", view, "profession"))
        if areas and not ReadableTree(areas, 5) then areas = nil end
        if areas then addAreas(areas.areas) end
    end
    for _, original in ipairs(step.rows) do
        if not (original.goalIndex and covered[original.goalIndex]) then rows[#rows + 1] = original end
    end
    step.rows = rows
end

local function CanShowGoal(goal)
    return goal and not goal.folded and goal.status ~= "na"
end

local function DuplicateTravelHeader(view, group)
    local header, hasOpenGoal
    for _, index in ipairs(group.goals or EMPTY) do
        local goal = view.goals[index]
        if CanShowGoal(goal) and not goal.unavailable and goal.status ~= "skipped" then
            if goal.header then
                if not header and goal.t == "goto" and not goal.entrance and goal.index ~= view.current then
                    header = goal
                end
            elseif goal.status ~= "done" and goal.t ~= "note" then
                hasOpenGoal = true
            end
        end
    end
    if hasOpenGoal then return header end
end

local function SkippedQuestRow(runtime, view, goal, questID)
    local title = P.Text(P.Call(runtime.Names, "Quest", questID))
        or (goal.subjectKind == "quest" and P.Text(goal.subject))
        or P.Text(P.Call(runtime.UI, "QuestTitle", questID))
        or ("Quest " .. questID)
    local skipped = P.Text(runtime.L and runtime.L.skipped) or "skipped"
    local stepIndex = goal.step or view.index
    local reason = P.Text(goal.unavailableText)
        or P.Text(runtime.L and runtime.L["You skipped this quest"]) or "You skipped this quest"
    return {
        text = title .. " (" .. skipped .. ")", status = "skipped", kind = "goal",
        skippedQuest = true, hideActions = true, useFullHeight = true,
        questID = questID, goalIndex = goal.index, stepIndex = stepIndex,
        objectiveKey = "skipped_quest:" .. tostring(stepIndex) .. ":" .. questID,
        tooltipTitle = title, hoverTips = { { text = reason, kind = "tip", status = "passive" } }
    }
end

-- GoalDetail and GoalSubline join native fields with a middle dot. Compare
-- complete fields so an inline note can be omitted without losing a separate
-- level requirement, optional marker or direction in the same native detail.
local function ExtraGoalDetails(detail, subline, contactLine)
    if type(detail) ~= "string" or detail == subline then return end
    local extra
    local separator = "  ·  "
    local visible = {}
    if type(subline) == "string" then
        for part in (subline .. separator):gmatch("(.-)" .. separator) do
            local text = P.Text(part)
            if text then visible[text] = true end
        end
    end
    for part in (detail .. separator):gmatch("(.-)" .. separator) do
        local text = P.Text(part)
        if text and not visible[text] and not Common.SameText(text, contactLine) then
            extra = extra or {}
            extra[#extra + 1] = { text = text, kind = "tip", status = "passive", purpose = "detail" }
        end
    end
    return extra
end

local function AddQuestFollowups(row, lines)
    local r = row.hoverRuntime
    if not r or P.Call(r.Unlocks, "Ready") ~= true then return end
    local formatted = P.Call(r.UI, "UnlockLines", row.questID, {})
    if type(formatted) ~= "table" or not formatted[1] then return end

    -- Polestar labels the first pair and leaves later follow-up labels empty.
    -- Use that first label as a heading and keep the chain and reward fields.
    local heading = P.Text(Source.Scalar(formatted[1].left))
    for index, line in ipairs(formatted) do
        local text = P.Text(Source.Scalar(line.right))
        if text then
            local label = index > 1 and P.Text(Source.Scalar(line.left))
            lines[#lines + 1] = {
                text = label or text, right = label and text or nil, heading = heading,
                kind = "tip", status = "passive", purpose = "followup",
            }
        end
    end
end

local function GoalHover(row)
    local goal, ui = row.hoverGoal, row.hoverUI
    local lines = {}
    for _, tip in ipairs(row.hoverTips or EMPTY) do lines[#lines + 1] = tip end
    local function AddIdentity(label, value)
        if not value or row.text:find(value, 1, true) then return end
        for _, list in ipairs({ lines, row.inlineTips or EMPTY, row.tips or EMPTY }) do
            for _, tip in ipairs(list) do if tip.text:find(value, 1, true) then return end end
        end
        lines[#lines + 1] = { text = label, right = value, kind = "tip", status = "passive", purpose = "detail" }
    end
    if goal and goal.quest and goal.t ~= "accept" and goal.t ~= "turnin" then
        AddIdentity("Quest", P.Text(P.Call(ui, "QuestTitle", goal.quest)))
    end
    AddIdentity("NPC", row.hoverNPC)
    if goal and goal.map and goal.x and goal.y then
        -- Polestar omits continent coordinates that would be misleading inside
        -- or outside an instance. Its formatter owns that choice.
        local location = P.Text(P.Call(ui, "PlaceLocation", goal))
        if location then
            lines[#lines + 1] = { text = "Location", right = location, kind = "tip", status = "passive", purpose = "detail" }
        end
    end
    AddQuestFollowups(row, lines)
    local api = NS.Internal.PolestarProvider
    local binding = row.rewardBinding
    local r = binding and row.hoverRuntime
    local s = r and api and api.GetSnapshot()
    if s and s.rewardBinding == binding and api.GetRuntime() == r and s.id == binding.id and s.epoch == binding.epoch
        and s.activeTab == binding.tab and s.rawCurrent == binding.current
        and not (InCombatLockdown and InCombatLockdown())
        and P.Public(P.Call(r, "LiteMode")) ~= true
        and (P.Public(P.Call(r.QoL, "On", "rewardHighlight")) == true
            or P.Public(P.Call(r.QoL, "On", "rewardAutoPick")) == true) then
        local quest = P.Scalar(row.questID)
        local nativeGuide = P.Table(P.Call(r.Engine, "GetGuide"))
        local _, tab = P.Call(r.Engine, "GetTabs")
        local live
        if row.hereSerial then
            for _, candidate in ipairs(P.Table(P.Call(r.Engine, "GetWhileHereList")) or EMPTY) do
                candidate = P.SafeGoal(candidate)
                if candidate and candidate.appeared == row.hereSerial and candidate.step == row.stepIndex
                    and candidate.index == row.goalIndex then live = candidate; break end
            end
        else
            local view = P.SafeView(P.Call(r.Engine, "GetStepView", row.stepIndex, true))
            live = view and P.SafeGoal(view.goals[row.goalIndex])
        end
        if type(quest) == "number" and quest > 0 and nativeGuide and P.Public(nativeGuide.id) == binding.id and P.Public(tab) == binding.tab
            and P.Public(P.Call(r.Engine, "GetStepIndex")) == binding.current
            and live and live.t == "turnin" and live.quest == quest and live.status ~= "done"
            and live.status ~= "skipped" and live.status ~= "na" and not live.unavailable
            and P.Scalar(P.Call(_G, "GetQuestID")) == quest
            and (not QuestInfoFrame or P.Public(QuestInfoFrame.questLog) ~= true) then
            local detail = P.Text(P.Call(r.QoL.Rewards, "ReportPick"))
            if detail and detail ~= "Reward pick: not evaluated" then
                lines[#lines + 1] = { text = detail, kind = "tip", status = "passive", purpose = "detail" }
            end
        end
    end
    return lines
end

function P.SetQuestFollowupHover(runtime, row, goal)
    local quest = Source.Scalar(row.questID)
    if runtime.Unlocks and type(runtime.Unlocks.Ready) == "function"
        and runtime.UI and type(runtime.UI.UnlockLines) == "function"
        and type(quest) == "number" and quest > 0 and quest < math.huge and quest % 1 == 0
        and not (goal.t == "turnin" and goal.status == "done") then
        row.hoverRuntime, row.resolveHover = runtime, GoalHover
    end
    if goal.t == "turnin" and goal.status ~= "done" and goal.status ~= "skipped" and not goal.unavailable
        and type(quest) == "number" and quest > 0 and quest % 1 == 0
        and runtime.QoL and runtime.QoL.Rewards and type(runtime.QoL.Rewards.ReportPick) == "function" then
        row.hoverRuntime, row.resolveHover, row.rewardHint = runtime, GoalHover, true
    end
end

function P.BuildStep(runtime, view, sticky)
    local step = { index = view.index, title = P.Text(view.title), sticky = sticky, rows = {}, goals = {} }
    local emitted, skippedByQuest, skippedRows = {}, {}, {}
    local previousContact
    local groupStart = 1
    local function addGoal(goal, group, groupTitle, foldedHeader)
        if not CanShowGoal(goal) or emitted[goal] then return end
        emitted[goal] = true
        local copied, fact, reading = P.GoalFacts(runtime, view, goal)
        if not fact or not copied or not reading then return end
        copied.fact = fact
        step.goals[#step.goals + 1] = copied
        -- Only a direct quest skip has an undo for this quest. Polestar also
        -- uses the skipped status for unavailable and blocked objectives.
        local questID = goal.unavailable == "skipped" and Source.Scalar(goal.quest)
        if type(questID) == "number" and questID > 0 and questID % 1 == 0 then
            previousContact = nil
            if not skippedByQuest[questID] then
                skippedByQuest[questID] = true
                skippedRows[#skippedRows + 1] = SkippedQuestRow(runtime, view, goal, questID)
            end
            return
        end
        -- Navigation facts deliberately retain their NPC context. The tracker
        -- uses the native reading flow instead: main instruction, visible
        -- subline, and hover detail have distinct ownership.
        local title = P.Text(P.Call(runtime.UI, "GoalLine", reading)) or fact.title
        local nativeSubline = P.Public(P.Call(runtime.UI, "GoalSubline", reading, group and group.map))
        if not runtime.UI or type(runtime.UI.GoalSubline) ~= "function" then
            nativeSubline = reading.unavailableText or reading.note
        end
        local subline = P.Text(nativeSubline)
        local detail = P.Public(P.Call(runtime.UI, "GoalDetail", reading)) or reading.detail
        if foldedHeader then
            local hover = ExtraGoalDetails(detail, nativeSubline)
            if subline then
                hover = hover or {}
                table.insert(hover, 1, { text = subline, kind = "tip", status = "passive" })
            end
            return hover
        end
        local unavailable = goal.unavailable and goal.unavailable ~= "skipped"
        local owner = goal.step or view.index
        local contact, contactLine, contactName
        if (fact.action == "accept" or fact.action == "turnin") and not goal.starterOf and not goal.starter
            and fact.destinationKind == "npc" and fact.destinationName then
            local label = "Talk to " .. fact.destinationName
            contactName = fact.destinationName
            local formatKey = fact.action == "turnin" and "at %s" or "from %s"
            contactLine = (runtime.L and runtime.L[formatKey] or formatKey):format(contactName)
            if not Common.SameText(groupTitle, fact.destinationName) and not Common.SameText(groupTitle, label) then
                contact = Common.QuestContactHeading(label, goal.npc or fact.destinationName,
                    goal.x and goal.y and goal.map or group, goal.x, goal.y)
                local preceding = #step.rows >= groupStart and step.rows[#step.rows]
                if not Common.SameQuestContact(previousContact, contact)
                    and not (preceding and preceding.action == "talk" and Common.SameText(preceding.text, label)) then
                    step.rows[#step.rows + 1] = contact
                end
            end
            if Common.IsQuestContactLine(subline, fact.action, contactName)
                or Common.SameText(subline, contactLine) then subline = nil end
        end
        previousContact = contact
        local rowItems = runtime.UI and runtime.UI.RowItems
        local item, usable = P.Call(rowItems, "Of", reading)
        item, usable = P.Scalar(item), P.Scalar(usable)
        local itemOwner = (usable or not rowItems and goal.t == "use" and goal.item) and owner and goal.index and not unavailable
            and (goal.status == "active" or goal.status == "pending") and ("goal:" .. owner .. ":" .. goal.index) or nil
        local goalRow = { text = title, status = unavailable and "warning" or fact.status, kind = "goal",
            action = rowActions[fact.action] or fact.action, questID = fact.questID,
            goalIndex = goal.index, stepIndex = owner,
            objectiveKey = itemOwner, actionStepOwner = itemOwner and owner or nil,
            usableItem = itemOwner and item or nil,
            wayChoice = goal.t == "way" and (goal.wayState or "open") or nil,
            tickable = goal.tickable, ticked = goal.ticked, hoverTips = ExtraGoalDetails(detail, nativeSubline, contactLine),
            tooltipTitle = title, useFullHeight = true,
            tooltipKind = goal.spell and "spell" or goal.item and "item",
            tooltipID = goal.spell or goal.item }
        local npc = goal.npc and P.Text(goal.npcName or (goal.subjectKind == "npc" and goal.subject))
        if npc and not contactName and not Common.SameText(groupTitle, npc) then goalRow.hoverNPC = npc end
        if goalRow.hoverNPC or copied.map and copied.x and copied.y
            or copied.quest and copied.t ~= "accept" and copied.t ~= "turnin" then
            goalRow.hoverGoal, goalRow.hoverUI, goalRow.resolveHover = copied, runtime.UI, GoalHover
        end
        P.SetQuestFollowupHover(runtime, goalRow, goal)
        step.rows[#step.rows + 1] = goalRow
        if subline and subline ~= title then
            -- A native subline can combine progress, contacts and directions.
            -- Move it to hover only when the complete line is identified advice.
            local purpose
            if unavailable or subline == P.Text(reading.noticeText) then purpose = "warning"
            elseif subline == P.Text(reading.purposeText) then purpose = "reason"
            elseif subline == P.Text(reading.note) then purpose = "tip" end
            local support = { text = subline, kind = "tip", role = "support", purpose = purpose or "instruction",
                status = unavailable and "warning" or "passive", fullHeight = true }
            goalRow.inlineTips = { support }
            step.rows[#step.rows + 1] = support
        end
    end
    for groupIndex, group in ipairs(view.groups or EMPTY) do
        previousContact = nil
        local start = #step.rows
        groupStart = start + 1
        local name = P.Text(P.Call(runtime.UI, "GroupName", view, group)) or P.Text(group.name)
        local header = name and group.kind == "here" and groupIndex == view.focus and DuplicateTravelHeader(view, group)
        local headingTips
        for _, index in ipairs(group.goals or EMPTY) do
            local goal = view.goals[index]
            if header and goal == header then
                headingTips = addGoal(goal, group, name, true)
            else
                addGoal(goal, group, name)
            end
        end
        if name and #step.rows > start and (headingTips or name ~= step.rows[start + 1].text) then
            table.insert(step.rows, start + 1, { text = name, kind = "tip", role = "heading",
                status = "passive", fullHeight = true, hoverTips = headingTips, tooltipTitle = headingTips and name })
        end
    end
    -- Native nearby views and a step that has no groups still retain the
    -- exact goal/step identities. Do not infer extra objectives from metadata.
    previousContact = nil
    groupStart = #step.rows + 1
    for _, goal in ipairs(view.goals or EMPTY) do addGoal(goal) end
    for _, row in ipairs(skippedRows) do step.rows[#step.rows + 1] = row end
    local groups = {}
    local notes = P.Paragraphs(view.note)
    local why = P.Text(view.why)
    local context = why or P.Text(view.travel) or P.Text(view.chosen)
    if context then groups[#groups + 1] = { text = context, kind = "tip", status = "passive", fullHeight = true,
        sectionGuidance = why and "reason" or nil, purpose = why and "reason" or "instruction" } end
    if #notes >= 3 then
        local tips = {}
        for _, text in ipairs(notes) do tips[#tips + 1] = { text = text, kind = "tip", status = "passive" } end
        groups[#groups + 1] = { text = "Guide notes", kind = "tip", status = "passive", tips = tips, sectionGuidance = "tip" }
    else
        for _, text in ipairs(notes) do groups[#groups + 1] = { text = text, kind = "tip", status = "passive",
            fullHeight = true, sectionGuidance = "tip" } end
    end
    for _, row in ipairs(Common.GroupTipRows(groups)) do step.rows[#step.rows + 1] = row end
    return step
end

-- ============================================================
-- Omitted goal tips
-- ============================================================

function P.AddLeftOut(step, entries)
    if not step or not entries or #entries == 0 then return end
    local tips = {}
    for _, entry in ipairs(entries) do
        local title, reason = P.Text(entry.title), P.Text(entry.text)
        if title or reason then
            tips[#tips + 1] = { text = title and reason and (title .. ": " .. reason) or title or reason,
                kind = "tip", status = "passive" }
        end
    end
    if #tips > 0 then step.rows[#step.rows + 1] = { text = #tips .. " left out here", kind = "tip",
        status = "passive", tooltipTitle = "Left out here", tips = tips, fullHeight = true } end
end
