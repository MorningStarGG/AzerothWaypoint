local NativePath = dofile("tests/native_path.lua")
local f = assert(loadfile("tests/polestar_integration_test.lua"))()
local NS, r = AzerothWaypointNS, f.runtime
local api = NS.Internal.PolestarProvider
local Common = { Tabs = { Supports = function() return false end } }
NS.Internal.GuideTrackerViewer = Common
assert(loadfile("integrations/guides/viewer_actions.lua"))()
local function Source(client, file)
    local handle = assert(io.open(NativePath(client, file), "r")); local text = handle:read("*a"); handle:close(); return
    text
end
local native = Source("forever", "Polestar/UI/GuideFrame.lua")
local body = assert(native:match("(local LEVEL_BACK =.-function GF%.GoLevel%([^)]+%).-\n\tend)"),
    "Native leveling helpers changed; review contract")
local guide = r.Engine.GetGuide()
local view = r.Engine.GetStepView(1)
guide.category, guide.steps = "Class", { { goals = { { t = "level", level = 20 } } } }
view.goals[1] = { index = 1, t = "level", level = 20, text = "Reach level 20", status = "active" }
view.goals[2] = nil
local list = { { guideId = guide.id, title = guide.title }, { guideId = "leveling", title = "Leveling" } }
local tab = 1
r.Engine.GetTabs = function() return list, tab end
local chosen, started
r.Engine.SelectTab = function(index) chosen = index end
r.Engine.StartGuide = function() started = true end
r.Engine.StartingGuide = function() return "leveling" end
r.Guides = { Get = function(id) if id == "leveling" then return { id = id, title = "Leveling", category = "Leveling" } end end }
r.Compat.GetPlayerInfo = function() return { level = 10 } end
local gf = r.UI.GuideFrame
gf.ClassReturn = function() return nil end
assert(loadstring("local GF,ns,Engine=...; " .. body))(gf, r, function() return r.Engine end)
Common.Actions.RegisterRowProvider("polestar", { available = api.GetRowActionState, run = api.RunRowAction })
f.fire("GUIDE_CHANGED"); f.drain()
local function Descriptor()
    for _, row in ipairs(api.GetSnapshot().steps[1].rows) do if row.interaction then return row.interaction end end
end
local d = assert(Descriptor(), "Native LevelBack suggestion was not presented")
assert(d.target == "leveling" and Common.Actions.RunRowAction(d) and chosen == 2)
assert(#list == 2 and list[1].guideId == guide.id, "Waiting guide tab was closed")
list[2] = nil; f.fire("STEP_UPDATED"); f.drain()
d = assert(Descriptor()); assert(Common.Actions.RunRowAction(d) and started,
    "Closed leveling guide did not use native StartGuide")
view.goals[1].status = "done"
assert(not Common.Actions.RunRowAction(d), "Completed hold ran a retained return action")
view.goals[1].status = "active"
local old = d
f.fire("GUIDE_CHANGED"); f.drain()
assert(not Common.Actions.RunRowAction(old), "Guide reload reused a stale leveling action")

-- Run the installed whole-quest action with a multi-goal step. Only the
-- selected quest should change in the persisted skips and next Viewer read.
local engineSource = Source("forever", "Polestar/Core/Engine.lua")
local engine = r.Engine
local skipQuest = assert(engineSource:match("(function Engine%.SkipQuest%([^\n]*\n.-\nend)"))
local isQuestSkipped = assert(engineSource:match("(function Engine%.IsQuestSkipped%([^\n]*\n.-\nend)"))
local questSkipped = assert(engineSource:match("(function Own%.questSkipped%([^\n]*\n.-\nend)"))
local saved, notifications = {}, {}
local routeOptions
local function evaluate()
    for _, goal in ipairs(view.goals) do
        goal.status = saved.skippedQuests and saved.skippedQuests[goal.quest] and "skipped" or "active"
        goal.unavailable = goal.status == "skipped" and "skipped" or nil
    end
    f.fire("STEP_UPDATED")
end
local nativeAPI = {
    CharState = function() return saved end,
    Names = { Quest = function() end },
    Fire = function(event, id) notifications[#notifications + 1] = { event, id } end,
}
assert(loadstring("local Engine, Own, ns, guide, refreshPlayer, evaluate = ...; local placing; "
    .. questSkipped .. "\n" .. skipQuest .. "\n" .. isQuestSkipped))(engine, {}, nativeAPI, guide, function() end,
        evaluate)
local readSkip, skipReads = engine.IsQuestSkipped, 0
engine.IsQuestSkipped = function(id)
    skipReads = skipReads + 1; return readSkip(id)
end
view.goals[1] = { index = 1, t = "accept", quest = 111, text = "Lost in the Shadows", status = "active" }
view.goals[2] = { index = 2, t = "accept", quest = 222, text = "Other quest", status = "active" }
view.goals[3] = { index = 3, t = "click", text = "Read the attack plan", status = "active" }
guide.steps[1].goals = view.goals
local combat, skippedSteps, activation = false, 0, 0
engine.Skip = function()
    skippedSteps = skippedSteps + 1; return 1
end
InCombatLockdown = function() return combat end
NS.SelectGuideProvider = function() activation = activation + 1 end
f.provider.installHooks(function(_, options) routeOptions = options end)
local function questAction()
    local s = api.GetSnapshot()
    for _, row in ipairs(s.steps[1].rows) do
        if row.questID == 111 then return assert(api.GetQuestSkipAction(s, row)), row end
    end
    error("Fixture quest row disappeared")
end
f.fire("STEP_UPDATED"); f.drain()
f.fire("STEP_UPDATED"); f.drain()
assert(skipReads == 0, "Polestar probed quest skip state during a tracker refresh")
local initialManualRoute = NS.manual
local skipAction = questAction()
assert(skipAction.label == "Skip This Quest")
tab = 2
assert(not Common.Actions.RunRowAction(skipAction) and not saved.skippedQuests, "Stale tab skipped a quest")
tab, combat = 1, true
assert(not Common.Actions.RunRowAction(skipAction) and not saved.skippedQuests, "Combat applied a retained skip")
combat = false
view.goals[1].quest = 333
assert(not Common.Actions.RunRowAction(skipAction) and not saved.skippedQuests, "Reused goal skipped a different quest")
view.goals[1].quest = 111
assert(Common.Actions.RunRowAction(skipAction))
f.drain()
assert(saved.skippedQuests[111] and not saved.skippedQuests[222] and skippedSteps == 0)
assert(view.goals[2].status == "active" and view.goals[3].status == "active", "Quest skip swept unrelated goals")
assert(NS.manual == initialManualRoute and activation == 0 and routeOptions and routeOptions.presentationRefresh
    and not routeOptions.explicit, "Quest skip requested guide navigation ownership")
assert(not Common.Actions.RunRowAction(skipAction), "A saved skip can be applied twice")
local restoreAction, skippedRow = questAction()
assert(restoreAction.label == "Restore This Quest" and skippedRow.skippedQuest)
engine.Next()
assert(not Common.Actions.RunRowAction(restoreAction) and saved.skippedQuests[111],
    "A menu from the previous step could restore the quest")
engine.Prev()
f.drain()
local reopenedRestore = questAction()
assert(Common.Actions.RunRowAction(reopenedRestore))
f.drain()
assert(not saved.skippedQuests and notifications[1][1] == "PLAYER_SKIPPED_QUEST"
    and notifications[2][1] == "PLAYER_UNSKIPPED_QUEST" and notifications[2][2] == 111)
assert(not api.GetQuestSkipAction(api.GetSnapshot(), skippedRow), "A stale summary offered to skip the quest again")
print("Polestar native single-quest skip and restore preserved other goals, the manual route, and native undo")

-- Run the installed Goal:OnClick method on each client. AWP dispatches its
-- loadguide action to native tabs, including the requested starting step.
for _, client in ipairs({ "retail", "forever" }) do
    local addon = client == "forever" and "ZygorGuidesViewerForever" or "ZygorGuidesViewer"
    local src = Source(client, addon .. "/Goal.lua")
    local method = assert(src:match("(function Goal:OnClick%(button%).-\nend)"))
    local Goal, z = {}, { GOALTYPES = { loadguide = {} }, CurrentGuide = { title = "Waiting" }, CurrentStep = { num = 1 }, CurrentStickies = {} }
    local loaded, step, nexts, menus
    z.Tabs = { LoadGuideToTab = function(_, id, index) loaded, step = id, index end }
    Goal.IsViableDressup = function() return false end
    IsShiftKeyDown = function() return false end
    assert(loadstring("local Goal,ZGV=...; " .. method))(Goal, z)
    local goal = setmetatable({ action = "loadguide", loadguide = "Next Guide", loadguidestep = 7 }, { __index = Goal })
    z.CurrentStep.goals = { goal }
    NS.IsZygorLoaded = function() return true end
    local shared = {
        GetZygor = function() return z end,
        TrackerUtil = { GetStepNum = function(s) return s and s.num end, IsConfirmGoal = function() return false end },
        TrackerControls = { ZygorNext = function() nexts = true end, ShowContextMenu = function() menus = true end },
        IterateRenderableGoalLines = function(_, callback) callback(goal, "Load next guide", "active", "goal") end
    }
    NS.Internal.ZygorTrackerViewer = shared
    Common.Render = { WireTipTooltip = function() end }
    Common.Controls = {}
    assert(loadfile("integrations/guides/zygor/viewer/tracker_rows.lua"))()
    assert(loadfile("integrations/guides/zygor/viewer/tracker_render.lua"))()
    local row = shared.TrackerRows.BuildDockedGoalRows(z.CurrentStep)[1]
    local line = { scripts = {}, EnableMouse = function() end, SetScript = function(self, key, fn) self.scripts[key] = fn end }
    shared.TrackerRender.WireGoalLineClick(line, {}, nil, nil, nil, row.interaction)
    line.scripts.OnMouseUp(line, "RightButton"); assert(menus and not loaded)
    line.scripts.OnMouseUp(line, "LeftButton")
    assert(loaded == "Next Guide" and step == 7 and not nexts,
        "Native guide transition used generic Next or lost its target")
    loaded = nil; goal.loadguidestep = 8
    line.scripts.OnMouseUp(line, "LeftButton"); assert(not loaded, "Retained action changed its native starting step")
    goal.loadguidestep = 7; goal.loadguide = "Different Guide"
    line.scripts.OnMouseUp(line, "LeftButton"); assert(not loaded, "Reused goal changed a retained action's destination")
    goal.loadguide = "Next Guide"; z.CurrentGuide = { title = "Waiting" }
    line.scripts.OnMouseUp(line, "LeftButton"); assert(not loaded, "Reopened guide with same title reused a stale action")

    assert(loadfile("integrations/guides/zygor/professions.lua"))()
    local nativeCreate = assert(src:match("GOALTYPES%['create'%] = {.-onclick = (function%(self%).-\n\tend),"))
    z.GOALTYPES.create = { onclick = assert(loadstring("local ZGV=...; return " .. nativeCreate))(z) }
    local crafted, learned = nil, true
    z.PerformTradeSkillGoal = function(_, current) crafted = current end
    z.Professions = { GetRecipe = function() return {} end, KnowsRecipe = function() return learned end }
    goal = {
        action = "create",
        num = 1,
        spellid = 2330,
        spell = "Minor Healing Potion",
        OnClick = function() error("Crafting dispatched to generic waypoint selection") end
    }
    z.CurrentStep.goals = { goal }
    row = shared.TrackerRows.BuildDockedGoalRows(z.CurrentStep)[1]
    assert(row.tooltipKind == "spell" and row.tooltipID == 2330 and row.interaction.label == "Craft Minor Healing Potion")
    local d = row.interaction
    assert(Common.Actions.RunRowAction(d) and crafted == goal and NS.manual == initialManualRoute)
    crafted, learned = nil, false
    assert(not Common.Actions.RunRowAction(d) and not crafted)
    learned, combat = true, true
    assert(not Common.Actions.RunRowAction(d) and not crafted)
    combat, goal.spellid = false, 2337
    assert(not Common.Actions.RunRowAction(d) and not crafted)
    goal.action, goal.skill, goal.skilllevel, goal.count = "skillmax", "Alchemy", 150, nil
    local skill = { level = 32, max = 75 }
    z.Professions.GetSkill = function() return skill end
    row = shared.TrackerRows.BuildDockedGoalRows(z.CurrentStep)[1]
    assert(row.text:find("75/150", 1, true) and not row.interaction)
    local opened
    C_TradeSkillUI = { OpenTradeSkill = function(id) opened = id end }
    goal.action, goal.tradeskill = "openskill", "Alchemy"
    skill = { skillID = 2485, parentskillID = 171 }
    d = shared.TrackerRows.BuildDockedGoalRows(z.CurrentStep)[1].interaction
    assert(Common.Actions.RunRowAction(d) and opened == 171)
    skill = { placeholder = true }
    opened = nil
    assert(not Common.Actions.RunRowAction(d) and not opened)
end
print(
"Shared row dispatch exercises native Polestar LevelBack/GoLevel and both clients' Zygor loadguide methods with stale-owner rejection")
