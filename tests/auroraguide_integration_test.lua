-- Drive the installed adapter at AuroraGuide's publication boundary. The
-- native-format matrix exercises its actual planner selector and describer.
local f = dofile("tests/guide_parity/fixture.lua").setup("forever", { stop = { quests = {} } })
local NS = f.NS
local function noop() end
_G.wipe = _G.wipe or function(t) for k in pairs(t) do t[k] = nil end end
local haveDB, ready, previews, nativeWrites, plans, reads = true, true, 1, 0, 0, 0
local routes, routeOn, owned = {}, true, true
local names = { [15] = "Warden", [16] = "Rat" }
local pt = { map = 1426, x = .3, y = .4 }
local function rec(kind, id, name)
    return { kind = kind, qid = id, name = name, pt = pt, q = {} }
end
local todo = rec("do", 201, "Rat Roundup")
todo.targetNpc, todo.texts = 16, { "Rats: 0/5" }
local turn = rec("turnin", 202, "Back to the Warden")
turn.who = "Warden"
turn.q.finishers = { { "npc", 15 } }
local other = rec("accept", 203, "Another Quest")
local objectives = { { text = "Rats: 0/5", have = 0, need = 5 } }
local r = {
    L = function(key)
        assert(key == "bei "); return "at "
    end,
    db = {},
    char = {},
    Player = { log = { [201] = { index = 3, objectives = objectives } }, RefreshLog = noop },
    DB = { Available = function() return haveDB end, NpcName = function(id) return names[id] end },
    Planner = {
        steps = { todo },
        queue = { todo, turn, other },
        progress = { done = 3, total = 10 },
        KeyOf = function(a) return a.kind .. ":" .. (a.qid or a.map) end,
        Describe = function(_, a)
            reads = reads + 1
            return {
                title = a.kind == "taxi" and "Flight to " .. a.qid or a.name,
                detail = a.who and ("at " .. a.who .. "  ·  +50 XP\nBring the key.") or a.texts and a.texts[1],
                verb = a.kind
            }
        end,
        SetPin = function(self, id)
            self.pin = id; return true
        end
    },
    API = {
        Ready = function() return ready end,
        _Computed = noop,
        CanGuide = function(id) return id ~= 203 end,
        OpenPlan = noop,
        OpenSettings = noop,
        Toggle = function() error("unexpected native window toggle") end
    },
    UI = {
        PreviewRows = function() return previews end,
        SetWaypoint = function(_, ...) nativeWrites = nativeWrites + 1 end,
        Update = noop,
        actBtns = { {}, { enabled = true, label = "Later" }, { enabled = true, label = "Skip" } }
    },
    QuestItem = { ItemFor = function() return nil end, Candidates = function() return { 808 } end },
}
r.API.Guided = function() return r.Planner.pin end
r.API.ClearGuide = function() r.Planner.pin = nil end
local selected = 0
---@type table<string, {guideProvider: string}>
local registered = {}
NS.SelectGuideProvider = function(key)
    assert(key == "auroraguide"); selected = selected + 1; return true
end
r.API.GuideTo = function(id)
    if r.API.CanGuide(id) then return r.Planner:SetPin(id) end
end
NS.RegisterExternalWaypointSource = function(k, spec) registered[k] = spec end
NS.OwnsNavigation = function() return owned end
NS.IsRoutingEnabled = function() return routeOn end
NS.BuildManualIdentity = function(map, x, y) return { mapID = map, x = x, y = y } end
NS.BuildRouteMeta = function(_, data) return data end
NS.RequestManualRoute = function(map, x, y, title, meta, opts)
    routes[#routes + 1] = { map, x, y, title, meta, opts }
    return true
end
NS.ScheduleGuideProviderEvaluation = function() plans = plans + 1 end
local slotQuest, count = 201, 1
C_QuestLog.GetInfo = function() return { questID = slotQuest } end
GetQuestLogSpecialItemInfo = function() return "|Hitem:808:0|h[Flute]|h" end
GetItemCount = function() return count end

AuroraGuide = r
f.load("integrations/guides/auroraguide/source")
f.load("integrations/guides/auroraguide/provider")
local api = NS.Internal.AuroraGuideProvider
local adapter = NS.GetGuideTargetProvider("auroraguide")
local function snapshot()
    assert(not api.lastError, api.lastError)
    return api.GetSnapshot()
end
local function publish()
    r.API._Computed()
    f.flush()
    return snapshot()
end
adapter.installHooks()
adapter.installHooks()
f.flush()
local s = snapshot()
assert(s.state == "ready" and #s.steps == 2 and s.steps[2].preview and s.fraction == .3)
assert(s.steps[2].title == "Talk to Warden" and s.steps[2].rows[2].text == "+50 XP" and
    s.steps[2].rows[3].text == "Bring the key.")
assert(registered.auroraguide.guideProvider == "auroraguide" and s.target.semanticQuestID == 201)
assert(#s.actions == 2 and s.actions[1].payload == 808 and s.actions[2].payload == "Rat")
assert(s.actions[1].owner and s.actions[2].owner == s.actions[1].owner and not r.UI.frame)
local function rowFor(key)
    for _, row in ipairs(snapshot().steps[1].rows) do if row.objectiveKey == key then return row end end
end
assert(rowFor(s.actions[1].owner), "single objective did not own the item button")
local baseline, describes = plans, reads
local readCount = api.counters.read
objectives[1].text, objectives[1].have = "Rats: 1/5", 1
r.Player.logCountsChanged = true
for i = 1, 5 do r.Player:RefreshLog() end
f.flush()
assert(api.counters.read == readCount + 1 and reads == describes and plans == baseline)
assert(rowFor(s.actions[1].owner).text:find("1/5", 1, true))
slotQuest = 999
f.frame.Fire("BAG_UPDATE_DELAYED")
f.flush()
assert(#snapshot().actions == 1 and snapshot().actions[1].payload == "Rat", "used another quest log slot")
count, slotQuest = 0, 201
f.frame.Fire("BAG_UPDATE_DELAYED")
f.flush()
assert(#snapshot().actions == 1)
count = 1
objectives[2] = { text = "Return to the tunnels" }
f.frame.Fire("BAG_UPDATE_DELAYED")
f.flush()
assert(snapshot().actions[1].payload == 808 and not snapshot().actions[1].owner and not snapshot().actions[2].owner,
    "ambiguous quest actions attached to one objective")

local function descriptor()
    local current = snapshot()
    return {
        guide = current.id,
        current = current.current,
        epoch = current.epoch,
        origin = current.taskKey,
        task = current.steps[2].taskKey
    }
end
local d = descriptor()
assert(api.GetRowActionState(d))
r.Planner.queue = { other }
assert(not api.RunRowAction(d) and not r.Planner.pin, "stale preview changed the plan")
r.Planner.queue = { turn }
assert(api.RunRowAction(d) and r.Planner.pin == 202)
local selections = selected
r.Planner:SetPin(201)
assert(selected == selections, "automatic pin took navigation ownership")
r.API.GuideTo(203)
assert(selected == selections, "rejected Daylight quest selection took ownership")
r.API.GuideTo(202)
assert(selected == selections + 1, "explicit native quest selection was lost")
r.Planner.pin = nil
r.db.compact = true
r.UI:Update()
f.flush()
assert(#snapshot().steps == 1)
r.db.compact = false
r.UI:Update()
f.flush()
assert(#snapshot().steps == 2)

local menu, root, skipped, choices = {}, {}, 0, {}
function root:CreateButton(label, click)
    choices[#choices + 1] = label
    menu[label] = click
    return { SetEnabled = noop }
end

r.UI.current = other
api.AddTaskMenu(root, snapshot(), snapshot().steps[1])
assert(not menu["Skip This Quest"], "exposed a stale native skip control")
r.UI.current, r.UI.SkipCurrent = todo, function() skipped = skipped + 1 end
api.AddTaskMenu(root, snapshot(), snapshot().steps[1])
menu["Skip This Quest"]()
assert(skipped == 1)
r.Planner.steps[1] = turn
menu["Skip This Quest"]()
assert(skipped == 1)
s = publish()
assert(s.steps[1].title == "Talk to Warden" and s.target.subtext == "Talk to Warden")

local boarding = { map = 1426, x = .12, y = .21 }
local landing = { map = 1455, x = .9, y = .8 }
local ride = { how = "fly", to = { pt = landing, id = 9001, zone = 1455 } }
local flight = {
    kind = "fly",
    name = "Fly to Ironforge",
    map = 1455,
    npc = 15,
    pt = boarding,
    route = { legs = { ride } },
    forStep = turn
}
r.Planner.steps, r.UI.current = { flight, turn }, flight
r.Travel = { FirstRide = function() return ride end }
r.Nav = { Between = function(a, b) return a.map == b.map and math.abs(a.x - b.x) * 1000 or math.huge end }
local landX = landing.x
f.load("core/scheduling")
f.load("bridge/flightmap_window")
NS.Internal.TaxiWindow.GetGuideLanding = function(_, name)
    return { id = 6, title = name, mapID = landing.map, x = landX, y = landing.y }
end
s = publish()
assert(s.target.semanticQuestID == 202 and s.target.x == pt.x and s.target.x ~= boarding.x)
assert(not adapter.getFlightInstruction(s.target), "zone-only landing became a ticket")
r.char.fpNames = { [1455] = "Ironforge, Dun Morogh" }
local owner, node = adapter.getFlightInstruction(s.target)
assert(owner == s.taskKey and node == 6 and node ~= ride.to.id)
landX = .1
assert(not adapter.getFlightInstruction(s.target), "wrong master in the same zone")
flight.forStep = other
assert(not adapter.extractTarget() and not adapter.getFlightInstruction(s.target),
    "stale flight owner at the same departure")
r.UI:SetWaypoint(true)
assert(nativeWrites == 0 and #routes == 0)
r.UI:SetWaypoint()
assert(#routes == 1 and routes[1][2] == boarding.x and routes[1][5].sourceAddon == "auroraguide" and
    routes[1][6].clickContext.explicit)
owned = false
r.UI:SetWaypoint(true)
assert(nativeWrites == 1 and #routes == 1)
routeOn = false
r.UI:SetWaypoint()
assert(nativeWrites == 2 and #routes == 1)
r.Planner.steps = {}
assert(publish().state == "empty" and not adapter.extractTarget())
ready = false
assert(publish().state == "loading")
haveDB = false
assert(publish().state == "unavailable" and snapshot().message:find("QuestieDB"))
local nativeReady = r.API.Ready
r.API.Ready = nil
assert(publish().state == "unavailable" and snapshot().message:find("recommendation API"))
r.API.Ready = nativeReady
-- Materialize real shared actions with both native panels uncreated. Verify
-- the secure model's item binding and owner checks, independently of rendering.
ready, haveDB, routeOn = true, true, true
r.Planner.steps, r.Planner.queue = { todo }, {}
objectives[2] = nil
s = publish()
local common = NS.Internal.GuideTrackerViewer
common.CreateNativeFrameCloak = function() return { Refresh = noop } end
local viewerSpec
common.SourceViewer = {
    Register = function(spec)
        viewerSpec = spec
        assert(#spec.frames() == 0); return { GetStatus = noop }
    end
}
NS.GetGuideActionSettings = function() return {} end
f.load("integrations/guides/guide_actions")
f.load("integrations/guides/auroraguide/viewer")
local actions = common.GuideActions
local controls = actions.providers.auroraguide
local savedItemAPI = C_Item
C_Item = { GetItemIconByID = function(id) if id == 808 then return 555 end end }
local model = controls.collect()
C_Item = savedItemAPI
assert(#controls.frames() == 0 and #model.actions == 2)
local use, target = model.actions[1], model.actions[2]
assert(use.kind == "item" and use.payload == 808 and use.tooltipID == 808 and rowFor(use.owner))
assert(use.icon == 555 and use.iconLookupID == 808, "AuroraGuide lost a known quest-item icon")
assert(target.kind == "target" and target.payload == "Rat" and target.category == "hostile")
assert(actions.IsCurrent("auroraguide", use))
local flying = false
UnitOnTaxi = function() return flying end
local flightPlans = plans
flying, r.UI.taxiDest = true, "Ironforge"
assert(not actions.IsCurrent("auroraguide", use) and adapter.extractTarget().semanticQuestID == 201)
f.frame.Fire("PLAYER_CONTROL_LOST")
f.flush()
assert(snapshot().inFlight and #snapshot().actions == 0 and snapshot().steps[1].rows[1].text == "Flight to Ironforge")
flying = false
f.frame.Fire("PLAYER_CONTROL_GAINED")
f.flush()
assert(not snapshot().inFlight and #snapshot().actions == 2 and plans == flightPlans)
r.Planner.steps = { turn }
assert(not actions.IsCurrent("auroraguide", use), "stale item allowed before deferred refresh")
s = publish()
model = controls.collect()
assert(#model.actions == 1 and model.actions[1].payload == "Warden" and rowFor(model.actions[1].owner))

local duplicate = rec("turnin", 201, "Another recommendation for Rat Roundup")
local questNames = { [201] = "Rat Roundup", [202] = "Back to the Warden" }
r.DB.QuestName = function(id) return questNames[id] end
r.Planner.steps, r.Planner.queue = { todo }, { todo, duplicate, other, turn }
r.Planner.progress, previews = { done = 0, total = 14 }, 4
local choose, automatic = viewerSpec.headerActions.left, viewerSpec.headerActions.right
local opened, combat = 0, false
r.API.OpenPlan = function() opened = opened + 1 end
InCombatLockdown = function() return combat end
root.CreateTitle = noop
local function openChoices()
    menu, choices = {}, {}
    choose.menu(root, snapshot())
    return table.concat(choices, "|")
end
s = publish()
assert(s.displayCurrent == 0 and s.fraction == 0 and s.total == 14)
r.Planner.progress.done = 1
s = publish()
assert(s.displayCurrent == 1 and s.fraction == 1 / 14)
assert(choose.enabled(s) and not automatic.enabled(s))
local previouslySelected = selected
assert(openChoices() == "Rat Roundup|Back to the Warden|Open Leveling Plan")
assert(selected == previouslySelected and opened == 0, "Opening the menu changed AuroraGuide")
menu["Open Leveling Plan"]()
assert(opened == 1)
local chooseWarden = assert(menu["Back to the Warden"])
r.Planner.pin = 201
chooseWarden()
assert(r.Planner.pin == 201 and selected == previouslySelected, "A stale choice replaced a newer pin")
r.Planner.pin = nil
r.Planner.steps[1] = flight
chooseWarden()
assert(not r.Planner.pin, "A stale choice survived a recommendation change")
r.Planner.steps[1] = todo
combat = true
assert(not choose.enabled(s) and openChoices() == "")
chooseWarden()
assert(not r.Planner.pin, "Selecting a quest during combat changed the pin")
combat = false
chooseWarden()
assert(r.Planner.pin == 202 and selected == previouslySelected + 1)
todo.pinned, r.UI.current = true, todo
s = publish()
assert(automatic.enabled(s) and automatic.tooltip == "Resume Automatic Guidance")
assert(openChoices() == "Rat Roundup|Open Leveling Plan", "The picker offered the already pinned quest")
menu, choices = {}, {}
api.AddTaskMenu(root, s, s.steps[1])
assert(table.concat(choices, "|") == "Open AuroraGuide|Later|Resume Automatic Guidance")
local resume = assert(menu[automatic.tooltip])
combat = true
assert(not automatic.enabled(s))
resume()
assert(r.Planner.pin == 202)
combat = false
resume()
assert(not r.Planner.pin and not automatic.enabled(publish()))
todo.pinned = nil
r.Planner.steps, r.db.compact = { flight }, true
publish()
assert(openChoices() == "Open Leveling Plan", "Compact travel lost access to the full leveling plan")
menu["Open Leveling Plan"]()
assert(opened == 2)

local travel = rec("travel", nil, "Travel to The Barrens")
travel.map = 1411
travel.pt = { map = 1411, x = .455, y = .115 }
travel.texts = { "Now: Walk to Durotar\nRoute: Durotar to The Barrens" }
travel.solo, travel.soloText = "solo", "On the way"
r.Nav.ZoneName = function(map) return map == 1411 and "Durotar" or "Dun Morogh" end
r.Planner.steps, r.Planner.queue = { travel }, { todo }
r.db.compact, previews = false, 1
todo.q.lvl, todo.q.xp = 10, 650
local reasonReads, travelReason = 0, "right here"
local questReasons = { "First reason", "Second reason" }
r.Planner.Why = function(_, a)
    reasonReads = reasonReads + 1
    return a == travel and { travelReason } or questReasons
end
s = publish()
local travelRow, questPreviewRow = s.steps[1].rows[1], s.steps[2].rows[1]
assert(travelRow.hoverStepKey and s.steps[1].rows[2].text == "Now: Walk to Durotar"
    and s.steps[1].rows[3].text == "Route: Durotar to The Barrens")
assert(not travelRow.tips and reasonReads == 0, "Travel or preview reasons were read during snapshot refresh")
local travelTips = assert(api.GetRowHoverTips(travelRow))
assert(travelTips[1].text == "On the way" and travelTips[2].purpose == "reason" and travelTips[2].text == "right here"
    and travelTips[3].text == "Durotar" and travelTips[3].right == "45.5, 11.5")
assert(api.GetRowHoverTips(travelRow) == travelTips and reasonReads == 1)
local questTips = assert(api.GetRowHoverTips(questPreviewRow))
assert(questTips[3].text == "Quest level 10" and questTips[3].right == "650 XP" and reasonReads == 2)
local routeCount = plans
travelReason = "nearby"
s = publish()
assert(plans == routeCount and reasonReads == 2 and api.GetRowHoverTips(travelRow)[2].text == "nearby",
    "New hover information did not refresh independently of routing")
r.Planner.steps, r.Planner.queue = { todo }, {}
assert(api.GetRowHoverTips(travelRow) == nil, "An old row used the next recommendation's details")
s = publish()
assert(not s.steps[1].rows[1].tips and s.steps[1].rows[#s.steps[1].rows].text == "Second reason")
questReasons[3] = "Third reason"
s = publish()
local questRow = s.steps[1].rows[1]
assert(questRow.tips and #questRow.tips == 3 and questRow.text:find("(details)", 1, true))
local cachedReads = reasonReads
assert(api.GetRowHoverTips(questRow)[3].text == "Third reason" and reasonReads == cachedReads,
    "The hover recalculated reasons already used for visible tips")
-- On chosen trips both native transport buttons can discard the destination.
-- Their labels and UI.current are only refreshed while the compass is shown.
local drops = 0
r.UI.TripTarget = function(a)
    if a.forStep and (a.forStep.kind == "goal" or a.forStep.pinned) then return a.forStep end
end
r.UI.DropTarget = function(_, targetStep)
    assert(targetStep == r.Planner.steps[1].forStep)
    drops = drops + 1
    r.Planner.goal, r.Planner.pin = nil, nil
    r.Planner.steps = { todo }
    r.API._Computed()
    return true
end
local function tripMenu(leg, chosen, compassShown)
    local step = { kind = leg, map = landing.map, name = "Travel", pt = boarding, forStep = chosen }
    r.Planner.steps, r.Planner.queue = { step }, {}
    r.UI.current = compassShown and step or nil
    r.UI.actBtns[2].label = r.UI.TripTarget(step) and "Drop target" or "Later"
    r.UI.actBtns[3].label = leg == "usehearth" and "No hearthstone" or "I'd rather walk"
    s = publish()
    menu, choices = {}, {}
    api.AddTaskMenu(root, s, s.steps[1])
    return menu["Drop target"]
end
local goalStep = { kind = "goal", map = landing.map, pt = landing, name = "Chosen item" }
for _, kind in ipairs({ "farm", "library", "pin" }) do
    for _, leg in ipairs({ "travel", "fly", "usehearth" }) do
        for _, shown in ipairs({ true, false }) do
            turn.pinned = kind == "pin"
            r.Planner.pin = turn.pinned and turn.qid or nil
            r.Planner.goal = kind ~= "pin" and { kind = kind, item = 809 } or nil
            goalStep.goal = r.Planner.goal
            local drop = assert(tripMenu(leg, turn.pinned and turn or goalStep, shown))
            assert(table.concat(choices, "|") == "Open AuroraGuide|Drop target")
            drop()
            f.flush()
            assert(snapshot().taskKey == r.Planner.KeyOf(todo) and not r.Planner.goal and not r.Planner.pin)
        end
    end
end
assert(drops == 18)
turn.pinned, r.Planner.pin = true, turn.qid
tripMenu("fly", turn, false)
assert(automatic.enabled(s) and api.RunAction("automatic", s.id, s.current, s.taskKey, s.epoch))
assert(drops == 19 and not r.Planner.pin)
turn.pinned = nil
tripMenu("fly", turn, true)
assert(menu["I'd rather walk"] and not menu["Drop target"])
local ordinarySkip = menu["I'd rather walk"]
local oldSkips = skipped
ordinarySkip()
assert(skipped == oldSkips + 1)

goalStep.goal = { kind = "library", item = 809, bookQid = 701 }
r.Planner.goal = goalStep.goal
local oldDrop = assert(tripMenu("fly", goalStep, false))
menu, choices = {}, {}
api.AddTaskMenu(root, s, { ownerStepIndex = 2 })
assert(not menu["Drop target"], "Preview offered a mutation for the current trip")
ordinarySkip()
combat = true
oldDrop()
combat, flying = false, true
api.AddTaskMenu(root, s, s.steps[1])
assert(not menu["Drop target"], "Offered to drop a target after boarding")
oldDrop()
flying = false
assert(drops == 19 and skipped == oldSkips + 1)
goalStep.goal.bookQid = 702
oldDrop()
assert(drops == 19, "An old menu dropped a different book at the same departure")
oldDrop = assert(tripMenu("fly", goalStep, false))
r.Planner.goal = { kind = "library", item = 809, bookQid = 702 }
oldDrop()
assert(drops == 19, "An old menu cleared a replacement goal before publication")
print("AuroraGuide recommendations, hover details, hidden actions, chosen trips, ownership and flight proof passed")
