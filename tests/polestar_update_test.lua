local replaceMethod = dofile("tests/replace_method.lua")
local NativePath = dofile("tests/native_path.lua")
local f = assert(loadfile("tests/polestar_integration_test.lua"))()
local GetTime = assert(rawget(_G, "GetTime"))
local NS, r, backend = AzerothWaypointNS, f.runtime, f.backend
local api, P = NS.Internal.PolestarProvider, NS.Internal.PolestarPresentation
f.settings["nav.navRouting"] = false
local membership, plans = { [9173] = true }, {}
r.Nav.travel.PortalItems = function() return membership end
r.Nav.PlanRoute = function(value)
    plans[#plans + 1] = value
    return { { kind = "walk", from = { c = 1, wx = 0, wy = 0, map = 1 }, to = value.target } }
end
backend.PlanRoute(NS.record, 1, .85, .85, "Exact")
local context = assert(plans[1], "Polestar did not receive the planner inputs")
assert(context.items[9173] and context.items ~= membership, "Portal eligibility was not copied into planning")
local ok, haveItem = NS.validator(); assert(ok)
membership[9173] = nil
local valid, noItem = NS.validator()
assert(valid and haveItem ~= noItem and context.items[9173],
    "Portal eligibility change was missed or retained mutable data")
replaceMethod(r.Nav.travel, "PortalItems", function() error("inaccessible inventory") end)
assert(NS.validator() == false, "Failed portal inventory replaced the accepted fingerprint")
replaceMethod(r.Nav.travel, "PortalItems", function() return nil end)
assert(NS.validator(), "No gated portal items is a valid native result")

local from, to = { c = 1, wx = 0, wy = 0, map = 1 }, { c = 2, wx = 500, wy = 500, map = 2 }
replaceMethod(r.Nav, "PlanRoute",
    function() return { { kind = "airship", from = from, to = to, label = "Board the skycutter" } } end)
r.Compat.GetPlayerWorldPosition = function() return 1, 0, 0 end
backend.PlanRoute(NS.record, 2, .85, .85, "Exact quest")
local first = NS.record.currentLeg
assert(first.polestarKind == "airship" and first.routeTravelType == "airship" and first.activationCoords.x == 0)
assert(first.title == "Board the skycutter" and NS.record.legs[#NS.record.legs].x == .85)
backend.PollNavigationLeg(NS.record)
assert(NS.record.currentLeg == first, "Airship advanced at its departure dock")
replaceMethod(r.Compat, "GetPlayerWorldPosition", function() return 2, 500, 500 end)
NS.AdvanceActiveRouteLeg = function(record, leg, generation)
    assert(record.currentLeg == leg and record._routeAcceptedPlanGeneration == generation)
    record.currentLegIndex = record.currentLegIndex + 1
    record.currentLeg = record.legs[record.currentLegIndex]
    return true
end
backend.PollNavigationLeg(NS.record)
assert(NS.record.currentLeg ~= first, "Airship did not advance at its arrival dock")

-- Native text supplies positive/negative verbs; AWP must not manufacture
-- executable travel actions from ordinary equipment or aura goals.
local categories = {
    accept = "accept",
    turnin = "turnin",
    complete = "complete",
    abandon = "info",
    destroy = "info",
    deposit = "use",
    equip = "use",
    kill = "kill",
    collect = "collect",
    ["goto"] = "travel",
    talk = "talk",
    interact = "click",
    use = "use",
    sethome = "bind",
    hearth = "hearth",
    die = "travel",
    getfp = "learnflight",
    fly = "flight",
    enter = "travel",
    train = "learn",
    buy = "buy",
    auction = "buy",
    vendor = "buy",
    level = "level",
    money = "note",
    task = "note",
    note = "note",
    skill = "learn",
    learn = "learn",
    cast = "cast",
    buff = "cast",
    craft = "craft",
    spec = "learn",
    rep = "complete",
    explore = "travel",
    achieve = "achieve",
    wait = "note",
    way = "info",
    gather = "collect",
}
for verb, action in pairs(categories) do
    local fact = assert(P.Resolve(r, { t = verb, text = "Native instruction (keep this condition)", status = "active" }))
    assert(fact.action == action and fact.title == "Native instruction (keep this condition)", verb)
end
local file = assert(io.open(NativePath("forever", "Polestar/Core/Guides.lua"), "r"))
local nativeVerbs = file:read("*a"); file:close()
local required = assert(nativeVerbs:match("local REQUIRED = {(.-)\n}"))
for verb in required:gmatch("\n%s*([%a]+)%s*=") do assert(categories[verb], "New native goal verb needs review: " .. verb) end

local nativeView = r.Engine.GetStepView(1)
do
    local guide, view = r.Engine.GetGuide(), nativeView.goals[1]
    local oldSteps, status = guide.steps, view.status
    local record, clicked = {}, nil
    guide.steps = { { goals = { record } } }
    view.status, view.alternatives, view.spots = "active", 1, 3
    r.Engine.CycleCandidate = function(i, j)
        assert(i == 1 and j == 1); clicked = "target"; return 2
    end
    r.Engine.CycleSpot = function(i, j)
        assert(i == 1 and j == 1); clicked = "spot"; return 2
    end
    local s, row = api.GetSnapshot(), { stepIndex = 1, goalIndex = 1 }
    local target = assert(api.GetCycleAction(s, row))
    assert(target.label == "Next Target" and api.RunRowAction(target) and clicked == "target")
    view.alternatives = 0
    local spot = assert(api.GetCycleAction(s, row))
    assert(spot.label == "Next Spawn Spot" and not api.RunRowAction(target))
    assert(api.RunRowAction(spot) and clicked == "spot")
    guide.steps[1].goals[1] = {}
    assert(not api.RunRowAction(spot))
    view.status = "done"
    assert(not api.GetCycleAction(s, row))
    guide.steps, view.status, view.alternatives, view.spots = oldSteps, status, nil, nil
    r.Engine.CycleCandidate, r.Engine.CycleSpot = nil, nil
end
local viewReads, builds, getView, buildStep = 0, 0, r.Engine.GetStepView, P.BuildStep
r.Engine.GetStepView = function(index, shared)
    assert(shared == true, "Polestar's shared native view was not requested")
    viewReads = viewReads + 1; return getView(index)
end
P.BuildStep = function(...)
    builds = builds + 1; return buildStep(...)
end
api.Schedule("observe"); f.drain()
local saved = api.GetSnapshot()
local before = builds
for _ = 1, 200 do
    api.Schedule("unchanged"); f.drain()
end
assert(viewReads > 0 and builds == before and api.GetSnapshot() == saved,
    "Unchanged observations rebuilt normalized presentation")
nativeView.goals[1].npcName = "Localized NPC"
api.Schedule("native_update"); f.drain()
assert(api.GetSnapshot().target.subtext == "Talk to Localized NPC", "Native name change was not observed")
local refreshes = 0
f.provider.installHooks(function(_, intent)
    refreshes = refreshes + 1
    assert(intent and intent.presentationRefresh and not intent.explicit, "Name readiness changed navigation authority")
end)
f.drain()
local plain = r.UI.PlainGoalText
r.UI.PlainGoalText = function(goal) return goal.t == "accept" and "Localized quest ready" or plain(goal) end
f.fire("NAME_LEARNED"); f.drain()
assert(refreshes > 0 and api.GetSnapshot().target.title == "Localized quest ready",
    "Unchanged raw goal missed name readiness")
nativeView.goals[1].tickable = false
api.Schedule("native_update"); f.drain()
local handoffRows = api.GetSnapshot().steps[1].rows
assert(handoffRows[1].role == "heading" and handoffRows[1].text == "Talk to Localized NPC")
assert(handoffRows[2].goalIndex == nativeView.goals[1].index and handoffRows[2].tickable == false,
    "Checkbox change was lost")

local previous = r.Engine.GetStepView
replaceMethod(r.Engine, "GetStepView", function(index, shared)
    local view = previous(index, shared); view.why = "This step requires a profession you do not have."; return view
end)
f.settings["guideWindow.leftOut"] = true
local leftOut = { { quest = 123, title = "A missed quest", text = "Requires another quest first", kind = "pre" } }
r.Engine.LeftOutHere = function() return leftOut end
api.Schedule("native_update"); f.drain()
local rows = api.GetSnapshot().steps[1].rows
assert(rows[#rows].text == "1 left out here" and rows[#rows].tips[1].text:find("Requires another quest first", 1, true))
local copiedReason = rows[#rows].tips[1].text
leftOut[1].text = "Changed native explanation"
assert(rows[#rows].tips[1].text == copiedReason, "Native explanation table escaped into cached rows")
api.Schedule("native_update"); f.drain()
assert(api.GetSnapshot().steps[1].rows[#rows].tips[1].text:find("Changed native explanation", 1, true))
-- The hint and the work share a native goal. The route must own the work
-- even when the arrow's handoff coordinates change.
local getWaypoint = r.Engine.GetWaypoint
r.Engine.GetWaypoint = function()
    local wp = assert(getWaypoint(), "Fixture must have a waypoint to attach a hint")
    return {
        stepIndex = wp.stepIndex,
        goalIndex = wp.goalIndex,
        via = 3,
        map = 1,
        x = 22,
        y = 30,
        work = { map = 1, x = 75, y = 60, z = 18 },
        z = 4,
        keepHearth = true
    }
end
api.Schedule("hint"); f.drain()
local target = assert(api.GetSnapshot().target)
assert(target.x == .75 and target.y == .60 and target.approachX == .22
    and target.navigationHeight == 18 and target.approachHeight == 4 and target.keepBindReturn)

local riding = 11.2
r.Nav.travel.GroundSpeed = function(onFoot) return onFoot and 7 or riding end
r.Nav.BoundInn = function() return { c = 1, map = 1, wx = 400, wy = 400 } end
C_Item.GetItemCooldown = function() return GetTime() - 5, 90 end
local start = { c = 1, wx = 500, wy = 500, map = 1 }
replaceMethod(r.Nav, "PlanRoute", function(p)
    context = p
    if p.noHearth then return { { kind = "walk", from = start, to = p.target } } end
    return { { kind = "hearth", item = 6948, from = start, to = p.hearth, label = "Hearth to the inn" } }
end)
NS.record = { target = { keepBindReturn = true } }
backend.PlanRoute(NS.record, 1, .85, .85, "Work")
assert(context.speed == 11.2 and context.noHearth and context.hearthWait == 85)
assert(not NS.record.currentLeg.specialAction)
local valid, base = NS.validator(); assert(valid)
riding = 14
valid, haveItem = NS.validator(); assert(valid and base ~= haveItem)
NS.record = {}
backend.PlanRoute(NS.record, 1, .85, .85, "Work")
local hearthAction = NS.record.currentLeg.specialAction
assert(context.speed == 14 and hearthAction.readyAt == GetTime() + 85)
NS.ReadTravelCooldownDeadline = function(kind, id)
    assert(kind == "item" and id == 6948)
    return 0
end
assert(hearthAction.readCooldownEnd() == 0, "Polestar's planned wait cannot be rechecked")

-- Native profession models supply the rows and native commands own choices.
local getView, selectGoal = r.Engine.GetStepView, nil
local selectedWay
local pickup, shortage
replaceMethod(r.Engine, "GetStepView", function(i, shared)
    local view = getView(i, shared)
    view.goals = { { index = 1, t = "spec", text = "Gnomish Engineering", spell = 20219, status = "active" } }
    return view
end)
replaceMethod(r.Engine, "GetWaypoint", function() end)
r.Engine.GuideKind = function() return "profession" end
r.Engine.KindModel = function(region, view, kind)
    assert(kind == "profession" and view.index == 1)
    if region == "meter" then
        return {
            pair = {
                { name = "Mining", value = 100, max = 150 }, { name = "Engineering", value = 80, max = 150 },
            }
        }
    end
    if region == "choice" then
        return {
            covers = { 1 },
            options = {
                { name = "Gnomish Engineering", goalIndex = 1, spell = 20219 },
            }
        }
    end
    if region == "get" then
        return {
            bagShort = shortage,
            items = { {
                name = "Copper Bar",
                item = 2840,
                have = 3,
                need = 4,
                ways = pickup and { { way = pickup, goalIndex = 2, current = true } } or {
                    { way = "buy", goalIndex = 2 }, { way = "gather", goalIndex = 3 },
                }
            } }
        }
    end
end
r.Engine.ToggleGoal = function(_, goal)
    selectGoal = goal; return true
end
r.Materials = {
    SetWay = function(_, item, way)
        selectedWay = { item, way }; return true
    end
}
api.Schedule("profession"); f.drain()
local profession = api.GetSnapshot()
local byText = {}
for _, row in ipairs(profession.steps[1].rows) do byText[row.text] = row end
assert(byText["Mining 100/150"] and byText["Engineering 80/150"] and byText["Copper Bar 3/4"])
local spec = assert(byText["Gnomish Engineering"])
assert(spec.tooltipKind == "spell" and spec.tooltipID == 20219)
assert(api.RunRowAction(spec.interaction) and selectGoal == 1)
assert(api.RunRowAction(byText["Buy at the Auction House"].interaction) and selectedWay[1] == 2840
    and selectedWay[2] == "buy")
f.drain()
assert(api.GetSnapshot() == profession, "An unchanged profession observer rebuilt the Viewer")
local aimed
f.provider.installHooks(function() end)
r.Engine.AimGoal = function(step, goal)
    aimed = { step, goal }; return true
end
pickup, shortage = "bank", { need = 2, free = 1 }
f.fire("MATERIALS_CHANGED")
f.drain()
byText = {}
for _, row in ipairs(api.GetSnapshot().steps[1].rows) do byText[row.text] = row end
local bank = assert(byText["Take from your bank"]).interaction
local warning = assert(byText["Needs 2 bag slots (1 free)"])
assert(warning.purpose == "warning")
assert(api.RunRowAction(bank) and aimed[1] == 1 and aimed[2] == 2 and selectedWay[2] == "buy")
pickup = "mail"
assert(not api.RunRowAction(bank), "A stale bank row selected the new mail pickup")
f.fire("MATERIALS_CHANGED")
f.drain()
byText = {}
for _, row in ipairs(api.GetSnapshot().steps[1].rows) do byText[row.text] = row end
assert(api.RunRowAction(assert(byText["Take from your mail"]).interaction))
f.drain()
local visible, bagChecks = false, 0
api.IsViewerVisible = function() return visible end
r.KindCraft = {
    BagShortage = function(items)
        assert(#items == 1 and items[1].item == 2840)
        bagChecks = bagChecks + 1
        return shortage
    end
}
local before = api.counters.received
f.fire("BAG_UPDATE_DELAYED")
f.drain()
assert(bagChecks == 0)
visible = true
for _ = 1, 15 do f.fire("BAG_UPDATE_DELAYED") end
f.drain()
assert(bagChecks == 1 and api.counters.received == before, "Unchanged bag space refreshed the Viewer")
shortage = nil
f.fire("BAG_UPDATE_DELAYED")
f.drain()
assert(bagChecks == 2 and api.counters.received == before + 1 and not api.GetSnapshot().steps[1].bagSlotsNeeded)
before = api.counters.received
f.fire("SETTING_CHANGED", "nav.arrowGlow")
f.fire("SETTING_CHANGED", "nav.worldTrail")
f.drain()
assert(api.counters.received == before, "Changing navigation cosmetics refreshed guide text")

local search = NS.Internal.ServiceSearch
r.Nav.nearby.KINDS = { { key = "riding" }, { key = "battlemaster" } }
r.Codex = { IsLoaded = function() return true end }
r.Nav.nearby.Find = function(key)
    if key == "battlemaster" then return { map = 1, x = 45, y = 65, name = "Local battlemaster" } end
    assert(key == "riding")
    return { map = 1, x = 25, y = 40, name = "Eligible riding trainer" }
end
assert(search.Request(search.Query("riding"), "polestar"))
assert(NS.manual.title == "Eligible riding trainer")
assert(search.Request(search.Query("battlemaster"), "polestar"))
assert(NS.manual.title == "Local battlemaster")
print("Polestar update: native goals, continuation identity, riding, cooldown, and profession choices passed")
