local f = dofile("tests/polestar_integration_test.lua")
local NS, r = AzerothWaypointNS, f.runtime
local API, P = NS.Internal.PolestarProvider, NS.Internal.PolestarPresentation
local main = { id = "release/main", title = "Main", steps = {} }
local other = { id = "release/other", title = "Other", steps = {} }
local guide, active = main, 1
local tabs = { { guideId = main.id, title = main.title }, { guideId = other.id, title = other.title } }
local task = {
    index = 1,
    t = "collect",
    quest = 42,
    item = 100,
    text = "Collect Journal",
    status = "active",
    map = 1,
    x = 50,
    y = 50,
    progress = { cur = 2, max = 4 }
}
local wp = { stepIndex = 1, goalIndex = 1, map = 1, x = 50, y = 50 }
main.steps[1], other.steps[1] = { goals = { task } }, { goals = { task } }
r.Engine.GetGuide = function() return guide end
r.Engine.GetStepIndex = function() return 1 end
r.Engine.GetTabs = function() return tabs, active end
r.Engine.GetStepView = function() return { index = 1, goals = { task } } end
r.Engine.GetWaypoint = function() return wp end
r.Engine.GetAlong = function() return {} end
r.Engine.GetWhileHereList = function() return {} end
local function refresh()
    API.Schedule("release"); f.drain()
    return API.GetSnapshot(), f.provider.extractTarget()
end

local restricted = setmetatable({}, { __index = function() error("Restricted table indexed") end })
local secret = 93241
issecretvalue = function(value) return value == secret end
canaccesstable = function(value) return value ~= restricted end
assert(not P.Coordinates(r, restricted))
local copied = P.CopyGoal({ t = "collect", quest = secret, progress = { cur = secret, max = 10 } })
assert(copied.quest == nil and copied.progress.cur == nil)
local safeView = assert(P.SafeView({ index = 1, title = secret, goals = { task } }))
assert(safeView.title == nil and safeView.goals[1].text == "Collect Journal")
local s, target = refresh()
assert(target and target.semanticQuestID == 42)
task.progress.cur = secret
s = refresh()
assert(s.steps[1].rows[1].text == "Collect Journal")
task.progress.cur = 2
task.quest = secret
s, target = refresh()
assert(not target, "Restricted owner emitted a destination")
task.quest = 42
s, target = refresh()
assert(target and target.semanticQuestID == 42)
wp.x = secret
s, target = refresh()
assert(not target and s.destinationReason == "restricted_waypoint")
wp.x = 50
assert(select(2, refresh()))
wp = restricted
assert(not select(2, refresh()))
wp = { stepIndex = 1, goalIndex = 1, map = 1, x = 50, y = 50 }
assert(select(2, refresh()))

-- Native movement reranking publishes the selected spawn, even when the
-- guide and goal identity stay the same. Preserve native floor/area metadata.
wp.area, wp.r, wp.spot, wp.spots, wp.z = 40, 8, 1, { {}, {}, {} }, 17
f.fire("WAYPOINT_CHANGED"); f.drain()
target = assert(f.provider.extractTarget())
assert(target.navigationArea.spot == 1 and target.navigationArea.spotCount == 3)
wp.x, wp.z, wp.spot = 70, 22, 2
f.fire("WAYPOINT_CHANGED"); f.drain()
target = assert(f.provider.extractTarget())
assert(target.x == 0.7 and target.navigationHeight == 22 and target.navigationArea.spot == 2)
wp.area, wp.r, wp.spot, wp.spots = nil, nil, nil, nil
task.t, task.text = "rep", "Raise standing with Timbermaw"
f.fire("STEP_UPDATED"); f.drain()
assert(f.provider.extractTarget().title:find("Raise standing", 1, true))
task.status = "skipped"; f.fire("STEP_UPDATED"); f.drain()
assert(not f.provider.extractTarget())
task.status, task.t, task.text = "active", "collect", "Collect Journal"
task.progress.cur = 0
f.fire("STEP_UPDATED"); f.drain()
assert(f.provider.extractTarget() and API.GetSnapshot().steps[1].rows[1].text:find("0/4", 1, true))

-- Measure work before publication, because the signature already suppresses
-- identical snapshots after their presentation has been built.
local builds, originalBuild = 0, P.BuildStep
P.BuildStep = function(...)
    builds = builds + 1; return originalBuild(...)
end
local cached = false
C_Item.IsItemDataCachedByID = function(id) return id ~= 100 or cached end
C_Item.RequestLoadItemDataByID = function(id) assert(id == 100) end
task.text = "Collect Uncached Journal"
refresh()
local received, before = API.counters.received, builds
for _ = 1, 100 do
    f.sendFrameEvent("ITEM_DATA_LOAD_RESULT", 5000, true); f.drain()
end
assert(API.counters.received == received and builds == before)
cached, task.text = true, "Collect Journal"
f.sendFrameEvent("ITEM_DATA_LOAD_RESULT", 100, true); f.drain()
assert(builds == before + 1 and API.GetSnapshot().steps[1].rows[1].text:find("Collect Journal", 1, true))
received = API.counters.received
f.sendFrameEvent("ITEM_DATA_LOAD_RESULT", 100, true); f.drain()
assert(API.counters.received == received, "Resolved item still subscribed")

local visible = false
local copper = 120
API.IsViewerVisible = function() return visible end
r.Engine.GuideKind = function() return "profession" end
r.Engine.KindModel = function(region)
    if region == "get" then
        return {
            items = { {
                item = 100,
                name = "Journal",
                need = 4,
                have = 2,
                ways = { { way = "buy", goalIndex = 1, toGet = 2, copper = copper, priceFrom = "test" } }
            } }
        }
    end
end
r.Materials = { Price = function() return copper, { source = "test" } end }
refresh()
received, before = API.counters.received, builds
copper = 140
for _ = 1, 100 do
    f.fire("MATERIALS_PRICES"); f.drain()
end
assert(builds == before and API.counters.received == received)
visible = true
API.RefreshDeferredPresentation(); f.drain()
assert(builds == before + 1)
before = builds
copper = 160
for _ = 1, 100 do f.fire("MATERIALS_PRICES") end
f.drain()
assert(builds == before + 1, "Price burst was not coalesced")
before = builds
for _ = 1, 100 do
    f.fire("MATERIALS_PRICES"); f.drain()
end
assert(builds == before, "Unchanged native prices rebuilt the profession model")
copper = 180
for _ = 1, 100 do
    f.fire("MATERIALS_PRICES", 999); f.drain()
end
assert(builds == before, "Irrelevant price updates rebuilt the profession model")
received = API.counters.received
for _, setting in ipairs({ "ui.compactTip", "ui.minimalGoals", "guideWindow.tabStyle", "theme.layout" }) do f.fire(
    "SETTING_CHANGED", setting) end
f.drain()
assert(received == API.counters.received, "Native layout settings invalidated AWP guide content")
r.Engine.GuideKind = function() return "leveling" end
refresh()
before = builds
f.fire("MATERIALS_PRICES"); f.drain()
assert(builds == before)

-- Read the installed reward reporting method with a quest-bound cached verdict.
task.t, task.text, task.progress = "turnin", "Return Journal", nil
local report = { frame = {}, quest = 42, fromLog = false, summary = "upgrade - gain meets threshold" }
local native = {
    Rewards = {},
    ns = { LiteMode = function() return false end },
    rewardsFrame = function() return report.frame end,
    numChoices = function() return 2 end,
    choiceButtons = function() return { true, true } end,
    panelQuest = function() return report.quest end,
    reportPick = report
}
dofile("tests/guide_parity/native_function.lua")("forever", "Polestar/QoL/Rewards.lua", "Rewards.ReportPick", native)
r.QoL = { On = function() return true end, Rewards = native.Rewards }
local questID = 42
GetQuestID = function() return questID end
local rewardRow = refresh().steps[1].rows[1]
local function hasReward(row)
    for _, detail in ipairs(row.resolveHover and row.resolveHover(row) or {}) do
        if detail.text:find("Reward pick:", 1, true) then return true end
    end
end
assert(hasReward(rewardRow))
questID = 43; assert(not hasReward(rewardRow))
questID = 42; task.status = "done"; assert(not hasReward(rewardRow))
task.status = "active"
r.QoL.On = function() return false end; assert(not hasReward(rewardRow))

-- Native selection events remain passive, copied menu callbacks verify the
-- expected tab identity and native selection before activating the provider.
local selections = 0
NS.SelectGuideProvider = function() selections = selections + 1 end
r.Engine.SelectTab = function(index)
    active, guide = index, tabs[index].guideId == main.id and main or other
    f.fire("GUIDE_CHANGED")
end
local function button(index)
    return { psIndex = index, HookScript = function(self, _, fn) self.click = fn end }
end
local side, edge, switch = button(2), button(1), {}
local frame = r.UI.GuideFrame
frame.TabStyleFrames = function() return { side = { tabs = { side } }, edge = { tabs = { edge } }, switch = switch } end
frame.RenderTabStyle = function() end
frame.TabListItems = function()
    return { { onClick = function() r.Engine.SelectTab(1) end }, { onClick = function() r.Engine.SelectTab(2) end } }
end
r.Widgets = { ShowMenu = function(_, items) return items end }
f.provider.installHooks(function() end)
r.Engine.SelectTab(2); f.drain()
assert(selections == 0)
side.click(side, "LeftButton"); assert(selections == 1)
local menu = frame.TabListItems()
menu[1].onClick(); assert(selections == 2 and active == 1)
local stale = frame.TabListItems()
tabs[1], tabs[2] = tabs[2], tabs[1]
stale[2].onClick(); assert(selections == 2)
tabs[1], tabs[2] = tabs[2], tabs[1]
local choices = r.Widgets.ShowMenu(switch, { { heading = true },
    { onRemove = function() end, onClick = function() r.Engine.SelectTab(1) end },
    { onRemove = function() end, onClick = function() r.Engine.SelectTab(2) end } })
choices[3].onClick(); assert(selections == 3 and active == 2)
print("Polestar 0.5.1 restricted values, deferred refreshes, native reward reasons and tab ownership passed")
