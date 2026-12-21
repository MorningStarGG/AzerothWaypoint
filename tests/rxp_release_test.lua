-- New RXP 4.11.46 integration contracts. The engine fixture loads the
-- installed native methods from both clients.
local f = dofile("tests/rxp_integration_test.lua")
local NS, r = AzerothWaypointNS, f.runtime
local API, P = NS.Internal.RXPProvider, NS.Internal.RXPPresentation
local loadNative = dofile("tests/guide_parity/native_function.lua")
local secretText, secretNumber, secretTable = "restricted fixture text", 93202, {}
issecretvalue = function(v) return v == secretText or v == secretNumber end
canaccessvalue = function(v) return not issecretvalue(v) end
canaccesstable = function(v) return v ~= secretTable end
-- Shared quest dialogue evidence also feeds RXP's multi-quest rows.
dofile("integrations/guides/quest_selection.lua")
local selection = NS.Internal.GuideQuestSelection
GetQuestID = function() return secretNumber end
selection.VisitDialog(function() error("Restricted quest ID became dialog evidence") end, "QUEST_COMPLETE")
C_GossipInfo = {
    GetActiveQuests = function() return secretTable end,
    GetAvailableQuests = function() return { { questID = 42, title = secretText } } end
}
local visits = 0
selection.VisitDialog(function(_, action, id, title)
    assert(action == "accept" and id == 42 and title == nil)
    visits = visits + 1
end, "GOSSIP_SHOW")
assert(visits == 1)
C_GossipInfo = nil
assert(not P.Text(r, secretText))
r.ReplaceNpcIds = function() return secretText end
assert(P.Text(r, "Public text") == "Public text")
r.ReplaceNpcIds = nil

local point = { tag = "goto", zone = 2405, x = 50, y = 50, arrow = true, textOnly = true }
local objective = {
    tag = "collect",
    text = secretText,
    rawtext = "Collect Journal",
    id = 100,
    count = secretNumber,
    numRequired = 4,
    questId = 9
}
local step = { index = 1, stepId = 654, active = true, elements = { point, objective } }
point.step, objective.step = step, step
local guide = { group = "Release", name = "Fixture", key = "Release|Fixture", steps = { step } }
r.currentGuide, r.RXPFrame.activeSteps = guide, { step }
r.GetGuideProgress = function() return 1 end
r.arrowFrame.element, r.activeWaypoints = point, { point }
NS.ResolveQuestTitle = function() return "Journal Quest" end
local function refresh()
    API.Schedule("release"); f.drain()
    return API.GetSnapshot(), f.provider.extractTarget()
end
local s, target = refresh()
assert(target and target.title == "Collect Journal")
assert(s.steps[1].rows[1].text == "Collect Journal", "Restricted count was displayed")
local reused = refresh()
assert(reused == s, "Restricted scalar rebuilt identical presentation")
objective.count = 2
s = refresh()
assert(s.steps[1].rows[1].text:find("2/4", 1, true))
objective.targets = secretTable
s = refresh()
assert(not s.steps[1].elements[2].npcID)
point.x = secretNumber
r.UpdateGotoSteps(); f.drain()
assert(not f.provider.extractTarget(), "Restricted coordinate retained a live destination")
local received = API.counters.received
for _ = 1, 100 do r.UpdateGotoSteps() end
f.drain()
assert(API.counters.received == received, "Restricted coordinates repeatedly scheduled refreshes")
point.x = 50
r.UpdateGotoSteps(); f.drain()
assert(f.provider.extractTarget(), "Readable waypoint failed to recover")
objective.questId = secretNumber
refresh()
assert(not f.provider.extractTarget(), "Restricted owner emitted a destination")
objective.questId = 9
r.UpdateGotoSteps(); f.drain()
assert(f.provider.extractTarget(), "Readable owner failed to recover")
step.elements = secretTable
refresh()
assert(not f.provider.extractTarget())
step.elements = { point, objective }
r.UpdateGotoSteps(); f.drain()
assert(f.provider.extractTarget())

local skill = { tag = "skill", text = "Cooking", skill = 185, level = 75 }
local skillStep = { index = 2, active = true, elements = { skill } }
r.GetSkillLevel = function() return secretNumber end
assert(P.ResolveStep(r, skillStep).rows[1].text == "Cooking")
r.GetSkillLevel = function() return 50 end
P.Invalidate("SKILL_LINES_CHANGED")
assert(P.ResolveStep(r, skillStep).rows[1].text == "Cooking 50/75")

-- Run RXP's actual choice helper. Its native owner map and the active
-- authored row must agree, even if the user's UI has changed since layout.
local turnin = { tag = "turnin", questId = 42, text = "Journal Quest", reward = 2, step = step }
step.elements = { point, turnin }
r.settings.profile.enableQuestChoiceRecommendation = true
r.questTurnIn, r.disabledQuests = { [42] = turnin }, {}
for _, client in ipairs({ "retail", "forever" }) do
    loadNative(client, "RXPGuides/RXPGuides.lua", "addon.GetStepQuestReward", { addon = r })
    local reads = 0
    local dialog, count, dialogQuest, item = false, 3, 42, "Journal Reward"
    QuestFrameRewardPanel = { IsShown = function() return dialog end }
    GetQuestID = function() return dialogQuest end
    GetNumQuestChoices = function()
        reads = reads + 1; return count
    end
    GetQuestItemInfo = function(kind, index)
        assert(kind == "choice" and index == 2); return item
    end
    GetQuestReward = function() error("AWP attempted to select a reward") end
    local function row()
        local snapshot = refresh()
        return snapshot.steps[1].rows[1]
    end
    turnin.reward = 2
    local authored = row()
    assert(reads == 0 and authored.resolveHover)
    local function hint(current)
        local details = current.resolveHover and current.resolveHover(current)
        return details and details[#details] and details[#details].text
    end
    assert(hint(authored) == "Guide reward choice 2" and reads == 0)
    C_QuestLog = { IsOnQuest = function() return false end }
    assert(not hint(authored), "Abandoned quest retained its reward hint")
    C_QuestLog.IsOnQuest = function() return true end
    assert(hint(authored) == "Guide reward choice 2" and reads == 0)
    dialog = true
    assert(hint(authored) == "Guide reward choice 2 - Journal Reward" and reads == 1)
    dialogQuest = 99
    assert(hint(authored) == "Guide reward choice 2" and reads == 1)
    dialogQuest, count = 42, 1
    assert(not hint(authored))
    count = secretNumber
    assert(not hint(authored))
    count, item = 3, secretText
    assert(hint(authored) == "Guide reward choice 2")
    r.settings.profile.enableQuestChoiceRecommendation = false
    assert(not hint(authored))
    r.settings.profile.enableQuestChoiceRecommendation = true
    r.questTurnIn[42] = {}
    assert(not hint(authored))
    r.questTurnIn[42] = turnin
    turnin.reward = nil
    assert(r.GetStepQuestReward(42) == 0 and not hint(authored) and not row().resolveHover)
    turnin.reward = secretNumber
    assert(not row().resolveHover)
    turnin.reward = 2
    local fresh = row()
    assert(hint(fresh) and not hint(authored), "Old reward row retained its binding")
    turnin.completed = true
    assert(not hint(fresh) and not row().resolveHover)
    turnin.completed = nil
    C_QuestLog = nil
end

-- Confirm native selection against the processed guide, never just pcall's
-- success flag. Keep rejected choices and opaque native no-ops passive.
local accepted = { group = "Release", name = "Valid", key = "Release|Valid", steps = { step } }
local closed = { group = "Release", name = "Disabled", disabled = true, steps = { step } }
local incompatible = { group = "Release", name = "MoP", mop = true, steps = { step } }
local active = { group = "Release", name = "Inactive", steps = { step } }
local catalog = {
    ["Release||Valid"] = accepted,
    ["Release||Disabled"] = closed,
    ["Release||MoP"] = incompatible,
    ["Release||Inactive"] = active
}
r.GetGuideTable = function(id) return catalog[id] end
r.IsGuideActive = function(g) return g ~= active end
r.player.hardcore = false
loadNative("forever", "RXPGuides/GuideLoader.lua", "addon.IsGuideSelectable", { addon = r })
local calls = 0
local function processed(self, g)
    calls = calls + 1
    self.currentGuide = {}
    for k, v in pairs(g) do self.currentGuide[k] = v end
end
r.LoadGuide = processed
NS.SelectGuideProvider("dugi")
for _, id in ipairs({ "Release||Disabled", "Release||MoP", "Release||Inactive", "missing" }) do
    assert(not API.SwitchGuide(id))
end
assert(calls == 0 and NS.GetActiveGuideProvider() == "dugi")
assert(API.SwitchGuide("Release||Valid")); f.drain()
assert(NS.GetActiveGuideProvider() == "rxp")
local before = r.currentGuide
assert(API.SwitchGuide("Release||Valid")); f.drain()
assert(r.currentGuide ~= before)
NS.SelectGuideProvider("dugi")
r.LoadGuide = function() end
assert(not API.SwitchGuide("Release||Valid")); f.drain()
assert(NS.GetActiveGuideProvider() == "dugi")
r.LoadGuide = function(self) self.currentGuide = self.emptyGuide end
local ok, reason = API.SwitchGuide("Release||Valid")
assert(not ok and reason == "guide_load_failed")
f.drain()
assert(not API.GetSnapshot().id and NS.GetActiveGuideProvider() == "dugi")
assert(table.concat(f.provider.getDebugLines(), " "):find("guideSelection=guide_load_failed"))
GetQuestID, QuestFrameRewardPanel, C_GossipInfo = nil, nil, nil
print("RXP restricted values, reward ownership and native selection validation passed")
