local path = dofile("tests/native_path.lua")
local f = dofile("tests/polestar_integration_test.lua")
local NS, runtime = AzerothWaypointNS, f.runtime
local P, Source = NS.Internal.PolestarPresentation, NS.Internal.GuideSourceRuntime
local function noop() end
local L = setmetatable({}, { __index = function(_, k) return k end })
local native = {
    L = L,
    Quoted = function(value) return string.format("%q", value) end,
    Compat = setmetatable({ MapName = function(id) return id == 1455 and "Ironforge" or "Test zone" end },
        { __index = runtime.Compat }),
    Theme = { Hex = function() return "ffffffff" end },
    RegisterDefaults = noop,
    RegisterEvent = noop,
    Get = noop,
    On = noop,
    Thousands = tostring,
    MoneyText = tostring
}
assert(loadfile(path("forever", "Polestar/UI/UI.lua")))("Polestar", native)
assert(loadfile(path("forever", "Polestar/UI/RowItems.lua")))("Polestar", native)
runtime.UI = native.UI
local unlockReads, unlockReady, hasFollowups = 0, false, true
native.Unlocks = {
    Ready = function() return unlockReady end,
    For = function(id)
        unlockReads = unlockReads + 1
        assert(id == 77 or id == 99, "Follow-ups used a different goal's quest")
        if not hasFollowups then return end
        return {
            next = {
                { title = "La suite",        part = 2,        of = 3 },
                { title = "Une autre quête", giver = "Honoré" },
                { title = "Troisième quête" }, { title = "Quatrième quête" }, { title = "Cinquième quête" },
            },
            last = { title = "La fin", part = 3, rewards = { xp = 300 } },
        }
    end
}
runtime.Unlocks = native.Unlocks
L["Leads to"] = "Débloque"
L["Chain ends with"] = "Dernière quête"
L["Final reward"] = "Récompense finale"

-- The installed authored hub, not six unrelated synthetic quests. Native
-- Engine grouping and native UI reading helpers are both exercised below.
local original = Polestar
local guide, durotar, dunMorogh
Polestar = setmetatable({
    RegisterGuide = function(g)
        if g.id == "forever/horde/tauren/01-mulgore" then guide = g end
        if g.id == "forever/horde/troll/01-durotar" then durotar = g end
        if g.id == "forever/alliance/dwarf/01-dun-morogh" then dunMorogh = g end
    end
}, { __index = function() return noop end })
assert(loadfile(path("forever", "Polestar_Guides_Horde/Guides.lua")))()
assert(loadfile(path("forever", "Polestar_Guides_Alliance/Guides.lua")))()
Polestar = original
assert(guide, "Installed Tauren guide missing")
C_QuestLog = {
    IsOnQuest = function(q) return q == 833 end,
    IsQuestFlaggedCompleted = function(q) return q == 773 or q == 775 or q == 861 end,
    ReadyForTurnIn = function() return false end,
    GetQuestObjectives = function() return {} end,
    GetTitleForQuestID = function(q) return tostring(q) end
}
local makeEngine = dofile("tests/guide_parity/polestar.lua")
local engine = makeEngine({}, guide, "forever")
local hubIndex
for i, step in ipairs(guide.steps) do
    if #step.goals == 6 and step.goals[3].quest == 775 then
        hubIndex = i; break
    end
end
local view = assert(engine.Engine.GetStepView(assert(hubIndex)))
assert(#view.goals == 6 and #view.groups == 4, "Native hub structure changed; review fixture")
local shown = P.BuildStep(runtime, view, false)
assert(#shown.goals == 6, "Completed goals were collapsed")
local order, headings = {}, {}
for _, row in ipairs(shown.rows) do
    if row.kind == "goal" then
        order[#order + 1] = row.goalIndex
        assert(row.stepIndex == hubIndex and not row.tips, "Lost original owner or injected navigation tips")
    elseif row.role == "heading" then
        headings[#headings + 1] = row.text
        assert(not row.goalIndex and not row.questID, "Heading acquired a goal")
    end
    assert(not row.text:find("Talk to ", 1, true), "Injected NPC objective survived")
end
assert(table.concat(order, ",") == "1,2,3,4,5,6")
assert(#headings == 4 and headings[1] == headings[4] and headings[1] ~= headings[2],
    "Visits were merged across field work")
assert(shown.rows[#shown.rows].text == P.Text(view.note), "Step note moved into a goal or following section")

-- The shipped Ironforge turn-in owns its own map point. A native detail
-- joins the hand-in contact and the author note, both already in the viewer.
do
    local authored
    for _, step in ipairs(assert(dunMorogh).steps) do
        for _, g in ipairs(step.goals) do
            if g.t == "turnin" and g.quest == 6391 then
                authored = g; break
            end
        end
        if authored then break end
    end
    assert(authored and authored.npc == 4256 and authored.note)
    local name, note = authored.npcName,
        authored.note:gsub("{npc:4256}", authored.npcName):gsub("{object:32372}", "Great Forge")
    local handin = {
        t = authored.t,
        quest = authored.quest,
        npc = authored.npc,
        npcName = name,
        map = authored.map,
        x = authored.x,
        y = authored.y,
        index = 1,
        group = 1,
        status = "active",
        text = "Turn in " .. authored.title,
        detail = "at " .. name,
        note = note
    }
    local placeReads, placeLocation = 0, native.UI.PlaceLocation
    native.UI.PlaceLocation = function(g)
        placeReads = placeReads + 1; return placeLocation(g)
    end
    local rows = P.BuildStep(runtime,
        { index = 1, goals = { handin }, groups = { { kind = "npc", name = name, goals = { 1 } } } }).rows
    assert(rows[1].text == name and rows[2].questID == 6391 and rows[3].text == note and placeReads == 0)
    local facts = rows[2].resolveHover(rows[2])
    assert(placeReads == 1 and #facts == 1 and facts[1].text == "Location"
        and facts[1].right == P.Text(placeLocation(authored)), "Lost the native location or repeated the contact/note")
    local hidden = NS.Internal.GuidePresentation.ViewerRows(rows, { inlineTips = false })
    assert(#hidden == 2 and hidden[2].tips[1].text == note and #hidden[2].resolveHover(hidden[2]) == 1)
    handin.detail = "at " .. name .. ", from level 14"
    assert(P.BuildStep(runtime, { index = 1, goals = { handin } }).rows[2].hoverTips[1].text == handin.detail)
    native.UI.PlaceLocation = placeLocation
end

-- An objective can name neither its quest nor its NPC. Keep both facts on
-- that objective, including locations where native UI only supplies a name.
do
    local goal = {
        t = "kill",
        index = 1,
        text = "Clear the road",
        quest = 100,
        npc = 200,
        npcName = "Roadwarden",
        map = 12,
        x = 25,
        y = 30,
        status = "active"
    }
    local ui = setmetatable({
        QuestTitle = function(id)
            assert(id == 100); return "Safe Passage"
        end,
        PlaceLocation = function() return "Outside the instance" end
    }, { __index = native.UI })
    local r = setmetatable({ UI = ui }, { __index = runtime })
    local view = { index = 1, goals = { goal } }
    local row = P.BuildStep(r, view).rows[1]
    local facts = row.resolveHover(row)
    assert(#facts == 3 and facts[1].right == "Safe Passage" and facts[2].right == "Roadwarden"
        and facts[3].right == "Outside the instance")
    goal.note = "Speak to Roadwarden for Safe Passage."
    row = P.BuildStep(r, view).rows[1]
    assert(#row.resolveHover(row) == 1 and row.resolveHover(row)[1].text == "Location")
end

-- Let the installed Engine build the real mixed escort and attack-plan step.
do
    local durotarIndex
    for i, step in ipairs(assert(durotar, "Installed Durotar guide missing").steps) do
        if step.goals[1].quest == 99123 and step.goals[2] and step.goals[2].t == "goto" then
            durotarIndex = i; break
        end
    end
    assert(durotarIndex, "Kolkar Crag escort step missing")
    local onQuest, completed = C_QuestLog.IsOnQuest, C_QuestLog.IsQuestFlaggedCompleted
    C_QuestLog.IsOnQuest = function(q) return q == 786 end
    C_QuestLog.IsQuestFlaggedCompleted = function() return false end
    local desert = makeEngine({}, durotar, "forever")
    C_QuestLog.IsOnQuest, C_QuestLog.IsQuestFlaggedCompleted = onQuest, completed
    desert.Compat.GetMapName = function() return "Durotar" end
    desert.Compat.MapToWorld = function(_, x, y) return 1, x * 10, y * 10 end
    desert.Names.Localised = function() return false end
    local char = desert.CharState()
    char.groupQuests, char.skippedQuests = {}, { [99123] = true }
    for i = 1, 25 do
        if debug.getupvalue(desert.Engine.GetStepIndex, i) == "current" then
            debug.setupvalue(desert.Engine.GetStepIndex, i, durotarIndex)
            break
        end
    end
    local live = assert(desert.Engine.GetStepView(durotarIndex))
    local travel = live.goals[2]
    assert(travel.header and not travel.quest and travel.group == live.focus and live.current ~= travel.index,
        "Native travel heading contract changed")
    local readingStep = P.BuildStep(runtime, live)
    local skipRow, place, attackPlans = nil, nil, 0
    for _, row in ipairs(readingStep.rows) do
        if row.questID == 99123 then
            assert(not skipRow, "More than one skipped escort row")
            skipRow = row
        elseif row.questID == 786 then
            assert(not skipRow and row.status ~= "skipped", "An attack plan was folded or displaced")
            attackPlans = attackPlans + 1
        elseif row.role == "heading" then
            assert(not place, "The skipped quest left behind an empty NPC heading")
            place = row
        end
        assert(row.goalIndex ~= travel.index and not row.text:find("Free ", 1, true), "Travel note stayed inline")
    end
    assert(skipRow and skipRow.text == "Lost in the Shadows (skipped)" and skipRow.status == "skipped"
        and skipRow.hideActions and skipRow.goalIndex == 1 and skipRow.stepIndex == durotarIndex
        and skipRow.hoverTips[1].text == "You skipped this quest", "The compact row lost its restore identity or reason")
    assert(attackPlans == 3 and place and place.hoverTips and place.hoverTips[1].text:find(P.Text(travel.note), 1, true)
        and readingStep.rows[#readingStep.rows].text == P.Text(live.note),
        "Shared directions or attack plans disappeared")

    local function showsTravel(step)
        for _, row in ipairs(step.rows) do
            if row.goalIndex == travel.index then return true end
        end
        return false
    end
    local observe = Source.CreateObservation()
    observe:Begin(); P.ObserveStep(observe, live); assert(observe:Finish())
    live.current = travel.index
    observe:Begin(); P.ObserveStep(observe, live); assert(observe:Finish(), "Travel target failed to invalidate the view")
    assert(showsTravel(P.BuildStep(runtime, live)), "The current travel goal was hidden")
    live.current = nil
    local focus = live.focus
    live.focus = 1
    observe:Begin(); P.ObserveStep(observe, live); assert(observe:Finish(), "Focus failed to invalidate the view")
    assert(showsTravel(P.BuildStep(runtime, live)), "A travel goal in another group was hidden")
    live.focus = focus
    for i = 4, 6 do live.goals[i].status = "done" end
    assert(showsTravel(P.BuildStep(runtime, live)), "The only remaining open goal was hidden")
    live.goals[4].status, travel.entrance = "active", true
    assert(showsTravel(P.BuildStep(runtime, live)), "A dungeon entrance was hidden")

    char.skippedQuests = nil
    local restored = P.BuildStep(runtime, assert(desert.Engine.GetStepView(durotarIndex)))
    local escortRows = 0
    for _, row in ipairs(restored.rows) do
        if row.questID == 99123 and not row.skippedQuest then escortRows = escortRows + 1 end
    end
    assert(escortRows == 2, "Restore failed to bring back the native escort instructions")
end

local function goal(index, t, text, detail)
    return { index = index, t = t, text = text, detail = detail, status = "active" }
end
local accept = goal(1, "accept", "Accept a quest", "from the WANTED poster, from level 14")
local work = goal(2, "kill", "Kill mobs", "for the quest")
work.progress, work.note = { cur = 2, max = 8 }, "Stay on the ridge."
local finish = goal(3, "turnin", "Turn in a quest", "at the poster")
finish.status = "skipped"
local sample = {
    index = 19,
    title = "Ridge",
    goals = { accept, work, finish },
    groups = {
        { kind = "object", name = "WANTED poster", goals = { 1 } },
        { kind = "here",   goals = { 2 } }, { kind = "object", name = "WANTED poster", goals = { 3 } },
        { kind = "npc", name = "Empty", goals = {} } }
}
local rows = P.BuildStep(runtime, sample).rows
assert(#rows == 7 and rows[1].text == "WANTED poster" and rows[6].text == "WANTED poster")
assert(rows[2].hoverTips[1].text:find("from level 14", 1, true), "Qualifier lost on hover")
assert(rows[4].text:find("2/8", 1, true) and rows[5].text == work.note and rows[5].role == "support")
assert(rows[7].status == "skipped", "Skipped goal disappeared or lost styling")
work.source = { name = "Ridge mobs", kind = "npc" }
work.noticeText, work.xpLeft, work.readyXp = "Check the quest", 120, 50
work.t = "collect"
local subline = P.BuildStep(runtime, sample).rows[5].text
assert(subline:find("Check the quest", 1, true) and subline:find("120 XP to go", 1, true)
    and subline:find("hand them in first", 1, true) and subline:find("Ridge mobs", 1, true),
    "Native warning, XP or source instruction was lost")
work.source, work.noticeText, work.xpLeft, work.readyXp = nil, nil, nil, nil
accept.unavailable, accept.unavailableText = "pre", "Requires the prior quest"
rows = P.BuildStep(runtime, sample).rows
assert(rows[3].text == "Requires the prior quest" and rows[3].status == "warning",
    "Prerequisite warning was treated as a direct quest skip")
accept.unavailable = nil
work.note = string.rep("Long instructions. ", 30)
assert(P.BuildStep(runtime, sample).rows[5].text == P.Text(work.note), "Long instruction was truncated")
work.folded = true; finish.status = "na"
local filtered = P.BuildStep(runtime, sample)
assert(#filtered.goals == 1 and #filtered.rows == 2, "Empty/native-excluded groups were rendered")

-- ReadingGoal merges a starter without borrowing its accept's row identity.
local starter = goal(1, "collect", "Collect a scroll", "A scroll")
starter.starterOf, starter.item, starter.starter = 2, 501, { item = "Scroll", held = false }
local merged = goal(2, "accept", "Accept the scroll quest")
merged.folded, merged.note, merged.quest, merged.subject = true, "Read it in your bags.", 77, "The Scroll"
local reading = P.BuildStep(runtime, { index = 22, goals = { starter, merged } })
assert(#reading.goals == 1 and reading.rows[1].text == starter.text and reading.rows[1].goalIndex == 1
    and reading.rows[1].questID == 77 and reading.rows[2].text:find(merged.note, 1, true))

assert(not reading.rows[1].usableItem, "The collect row offered an item before it was obtained")
starter.folded, merged.folded = true, false
merged.item, merged.starter = 501, { item = "Scroll", held = true }
reading = P.BuildStep(runtime, { index = 22, goals = { starter, merged } })
assert(#reading.goals == 1 and reading.rows[1].usableItem == 501 and reading.rows[1].goalIndex == 2
    and reading.rows[1].questID == 77, "The bag accept lost its own item, quest or goal")
local bagRow = reading.rows[1]
assert(bagRow.tooltipID == 501 and bagRow.tooltipKind == "item")
local function followups(row)
    local result = {}
    for _, tip in ipairs(row.resolveHover(row)) do
        if tip.purpose == "followup" then result[#result + 1] = tip end
    end
    return result
end
assert(#followups(bagRow) == 0 and unlockReads == 0, "Unready index was queried on hover")
unlockReady = true
local chain = followups(bagRow)
assert(#chain == 7 and chain[1].heading == "Débloque" and chain[1].text:find("La suite", 1, true))
assert(chain[2].text:find("Honoré", 1, true) and chain[5].text == "+1 more")
assert(chain[6].text == "Dernière quête" and chain[6].right:find("La fin", 1, true))
assert(chain[7].text == "Récompense finale" and chain[7].right == "300 XP")
assert(unlockReads == 1, "A single hover queried follow-ups repeatedly")
hasFollowups = false
assert(#followups(bagRow) == 0)
hasFollowups = true

-- Cache ownership covers same-coordinate group and metadata changes, while
-- native reading helpers are never called for unchanged observations.
local api, builds = NS.Internal.PolestarProvider, 0
local getView = runtime.Engine.GetStepView
runtime.Engine.GetStepView = function() return sample end
local build = P.BuildStep
P.BuildStep = function(...)
    builds = builds + 1; return build(...)
end
api.Schedule("reading"); f.drain()
local snapshot, before = api.GetSnapshot(), builds
for _ = 1, 100 do
    api.Schedule("unchanged"); f.drain()
end
assert(builds == before and api.GetSnapshot() == snapshot, "Unchanged refresh rebuilt reading rows")
assert(unlockReads == 2, "Guide refreshes read the follow-up index")
sample.groups[1].name = "Another poster"
api.Schedule("label"); f.drain()
assert(api.GetSnapshot() ~= snapshot and api.GetSnapshot().steps[1].rows[1].text == "Another poster")
snapshot = api.GetSnapshot()
sample.groups[1].goals, sample.groups[3].goals = { 3 }, { 1 }
finish.status = "active"
api.Schedule("membership"); f.drain()
assert(api.GetSnapshot() ~= snapshot and api.GetSnapshot().steps[1].rows[2].goalIndex == 3)
snapshot = api.GetSnapshot()
accept.detail = "Different hover detail"
api.Schedule("hover"); f.drain()
assert(api.GetSnapshot().signature ~= snapshot.signature, "Hover-only change did not invalidate publication")
snapshot = api.GetSnapshot()
accept.map, accept.x, accept.y = 1455, 50.85, 26.35
api.Schedule("hover_point"); f.drain()
assert(api.GetSnapshot() ~= snapshot, "A newly available hover location did not publish")
snapshot = api.GetSnapshot()
accept.x = 51.5
api.Schedule("hover_point_moved"); f.drain()
assert(api.GetSnapshot() ~= snapshot, "A coordinate-only change retained the old location")
local hint = "Timer warning"
native.Timed = { LimitText = function() return hint end, Badge = noop }
f.fire("QUEST_TIMER"); f.drain()
snapshot = api.GetSnapshot(); hint = "Timer changed"
f.fire("QUEST_TIMER"); f.drain()
assert(api.GetSnapshot().signature ~= snapshot.signature, "Native timer helper change was cached")
runtime.Engine.GetStepView, P.BuildStep = getView, build
local nearby = goal(8, "turnin", "Turn in the nearby quest", "at Cairne Bloodhoof")
nearby.step, nearby.appeared, nearby.quest = 51, 17, 99
nearby.hereTip, nearby.hereSub = "Hand this in while nearby", "Step 51"
runtime.Engine.GetWhileHereList = function() return { nearby } end
api.Schedule("nearby"); f.drain()
local here = api.GetSnapshot().steps[#api.GetSnapshot().steps]
assert(here.section == "nearby" and here.rows[1].goalIndex == 8 and here.rows[1].stepIndex == 51
    and here.rows[1].hereSerial == 17 and here.rows[1].hoverTips[1].text == nearby.hereTip and
    here.rows[2].text == nearby.hereSub,
    "Nearby goal lost native identity or quest context")
local nearbyHover = here.rows[1].resolveHover(here.rows[1])
assert(nearbyHover[1].text == nearby.hereTip and nearbyHover[2].heading == "Débloque" and unlockReads == 3,
    "Nearby follow-ups displaced the original hint")
local observation = Source.CreateObservation()
observation:Begin(); P.ObserveStep(observation, sample); assert(observation:Finish())
observation:Begin(); P.ObserveStep(observation, sample); assert(not observation:Finish())
accept.rewards = { items = { { item = 1, itemName = "Reward" } } }
observation:Begin(); P.ObserveStep(observation, sample); assert(observation:Finish())
accept.rewards.items[1].itemName = "Different reward"
observation:Begin(); P.ObserveStep(observation, sample); assert(observation:Finish())

local tab, answer, escort = 1, nil, true
---@type number?
local question = 901
local e = runtime.Engine
local originalTabs = e.GetTabs
e.GetTabs = function() return originalTabs(), tab end
e.GetLiveStep = e.GetStepIndex
e.GroupQuestion = function()
    return question, "The escort", escort and { escort = true, text = "About 12 minutes" } or nil
end
e.AnswerGroup = function(id, value)
    assert(id == question)
    answer, question = value, nil
end
local function currentRows()
    api.Schedule("quest_choice"); f.drain()
    return api.GetSnapshot().steps[1].rows
end
local rowsWithChoice = currentRows()
assert(rowsWithChoice[2].text == "About 12 minutes" and rowsWithChoice[3].text == "Do it")
local stale = rowsWithChoice[3].interaction
tab = 2
assert(not api.RunRowAction(stale) and not answer, "A recycled tab answered the old question")
assert(api.RunRowAction(currentRows()[3].interaction) and answer == "do")
question, escort = 902, false
local groupRows = currentRows()
assert(groupRows[2].text == "Do it with a group")
assert(api.RunRowAction(groupRows[3].interaction) and answer == "skip")
runtime.UI.StepMark = function() return "group", "Elites at your level" end
assert(currentRows()[1].text == "Elites at your level")
rawset(_G, "Polestar", nil)
api.Schedule("runtime_unavailable"); f.drain()
assert(api.GetSnapshot().state ~= "ready", "Missing runtime left stale reading content")
print(
    "Native Polestar hub grouping, full goals, inline/hover reading, warnings, starter identity and bounded cache invalidation passed")
