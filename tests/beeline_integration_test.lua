local path = dofile("tests/native_path.lua")
local root = path("forever", "Beeline/")
local f = dofile("tests/route_planning_fixture.lua")("direct", true)
local NS = f.NS
NS.GetWorldPositionFromMapCoords = function(_, x, y) return 0, x * 100, y * 100 end
assert(loadfile("core/util.lua"))()
NS.IsWoWForever = function() return true end
NS.IsAddonLoaded = function(name) return name == "Beeline" end
assert(loadfile("integrations/guides/presentation.lua"))()
assert(loadfile("integrations/guides/source_runtime.lua"))()
assert(loadfile("integrations/guides/beeline/navigation.lua"))()
assert(loadfile("integrations/guides/beeline/provider.lua"))()
local navigation, provider = NS.Internal.BeelineNavigation, NS.Internal.BeelineProvider

local native = {}
local function Load(file) assert(loadfile(root .. file))("Beeline", native) end
SlashCmdList = {}
LibStub = function()
    return { GetWorldCoordinatesFromZone = function(_, x, y, map) return x * 1000, y * 1000, map end }
end
Load("Core.lua")
Load("Util.lua")
local have = 1
local objectives = { { text = "Wolf slain", have = have, need = 5 }, { text = "Bear slain", have = 2, need = 3 } }
native.State = { Quest = function() return { on = true, objectives = objectives } end }
native.Jobs = { Inside = function() return false end }
Load("Engine.lua")
Load("Engine/Inserts.lua")
local engine = native.Engine
native.Card = {
    Describe = function(step) return step.text, step.detail or step.npc end,
    LocalTarget = function(_, name) return name end,
    OtherTargets = function() return { "Bear" } end,
}
native.db = { arrow = true, gameNav = true, autoFly = true, shortestPath = false, gameNavCVar = true }

local waypoint, writes, clears, taxis = nil, 0, 0, 0
local focus = 0
C_Map = {
    SetUserWaypoint = function(point)
        waypoint = point; writes = writes + 1
    end,
    ClearUserWaypoint = function()
        waypoint = nil; clears = clears + 1
    end,
    GetUserWaypoint = function() return waypoint end,
}
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function() end,
    GetSuperTrackedQuestID = function() return focus end,
    SetSuperTrackedQuestID = function(id) focus = id end
}
---@type string?
local journeyOwner = "Beeline"
local starts, cancels = 0, 0
ShortestPathForever = {
    API = {
        version = 2,
        CurrentStop = function(owner) return journeyOwner == owner and {} or nil end,
        Active = function() return journeyOwner ~= nil end,
        Ended = function() end,
        Subscribe = function() end,
        NavigateRoute = function()
            starts = starts + 1; return true
        end,
        Cancel = function(owner)
            assert(owner == "Beeline"); journeyOwner = nil; cancels = cancels + 1
        end,
    }
}
-- Navigation owns a real route in the suppression checks below. An idle
-- bridge releases the native flight button even if routing is enabled.
local navigationOwner = {}
NS.GetActiveAuthorityRecord = function() return navigationOwner end
TakeTaxiNode = function() taxis = taxis + 1 end
Load("UI/GameNav.lua")
Load("UI/ShortestPath.lua")
Load("AutoQuest.lua")
native.ShortestPath._Reset(true)
local liveTrip = { legs = { { how = "fly", toTaxi = "Goldshire" } } }
engine.TravelFor = function() return liveTrip end
native.AutoQuest.TaxiSlot = function() return 1 end

local wolf = { k = "obj", q = 123, o = 1, text = "Kill Wolf", target = "Wolf", item = 99, m = 1429, x = .4, y = .6, z = 30 }
local bear = { k = "obj", q = 123, o = 2, text = "Kill Bear", target = "Bear", m = 1429, x = .4, y = .6 }
local fly = { k = "fly", to = 1436, text = "Fly to Westfall" }
local turnin = { k = "turnin", q = 456, text = "Turn in Fields", npc = "Farmer", m = 1436, x = .51, y = .64 }
local route = { id = "main", title = "Test route", steps = { wolf, bear, fly, turnin } }
BeelineData = route
engine.current = 1

-- Beeline counts uncached status evaluations. Even a finished stretch needs
-- its statuses for grouping, upcoming rows and the progress header.
native.char = { manualDone = {}, skipped = {} }
for index = 1, #route.steps do native.char.manualDone[engine.Key(index)] = true end
local statusBefore = engine.statusN
local completed = provider.RefreshNow(true)
assert(not provider.lastError, provider.lastError)
assert(completed.displayCurrent == 2 and completed.displayTotal == 2)
assert(engine.statusN - statusBefore == #route.steps, "Viewer rebuild recalculated Beeline step status")
native.char = nil
engine.Status = function() return "todo" end

f.routing = false
native.GameNav.Follow(wolf)
assert(writes == 1 and waypoint)
native.Fire("TAXIMAP_OPENED")
native.db.shortestPath = true
f.routing = true
assert(NS.GetGuideTargetProvider("beeline").installHooks())
assert(clears == 1 and cancels == 1 and not waypoint and native.db.gameNavCVar)
f.drain()
assert(taxis == 0 and starts == 0 and native.db.shortestPath and native.db.autoFly and native.db.arrow and
    native.db.gameNav)
journeyOwner = "player"
native.Fire("FR_STEP", 1)
native.Fire("TAXIMAP_OPENED")
f.drain()
assert(taxis == 0 and cancels == 1 and starts == 0 and journeyOwner == "player")

local snapshot = provider.GetSnapshot()
local adapter = NS.GetGuideTargetProvider("beeline")
local owner, _, landing = adapter.getFlightInstruction(snapshot.target)
assert(owner == wolf and landing == "Goldshire", "Live Beeline card lost its flight destination")
local previousTrip = liveTrip
liveTrip = nil
engine.lastTripStep, engine.lastTrip = wolf, { { how = "ride" }, { how = "fly", toTaxi = "Stored landing" } }
assert(select(3, adapter.getFlightInstruction(snapshot.target)) == "Stored landing")
engine.lastTripStep = bear
assert(not adapter.getFlightInstruction(snapshot.target), "Borrowed an earlier Beeline card's trip")
liveTrip, engine.lastTripStep, engine.lastTrip = previousTrip, nil, nil
navigationOwner = nil
assert(native.AutoQuest.FlightFor() == "Goldshire", "Idle navigation blocked a Beeline flight")
navigationOwner = {}
assert(snapshot.target.semanticQuestID == 123 and snapshot.target.navigationHeight == 30 and #snapshot.actions == 3)
assert(snapshot.steps[1].rows[1].text == "Kill Wolf 1/5" and snapshot.steps[1].rows[2].text == "Kill Bear 2/3")
assert(snapshot.actions[1].owner == snapshot.steps[1].rows[1].objectiveKey)
assert(snapshot.actions[3].owner == snapshot.steps[1].rows[2].objectiveKey)
local builds = 0
local describe = native.Card.Describe
native.Card.Describe = function(step)
    builds = builds + 1; return describe(step)
end
local evaluations, schedule = 0, NS.ScheduleGuideProviderEvaluation
NS.ScheduleGuideProviderEvaluation = function(...)
    evaluations = evaluations + 1
    return schedule(...)
end
objectives[1].have = 3
for _ = 1, 5 do native.Fire("FR_PROGRESS") end
f.drain()
assert(provider.GetSnapshot().steps[1].rows[1].text == "Kill Wolf 3/5" and builds == 0)
assert(evaluations == 0, "An objective count queued a routing evaluation")

engine.view = 2
native.Fire("FR_STEP", 2)
f.drain()
snapshot = provider.GetSnapshot()
assert(snapshot.current == 2 and snapshot.target.title == "Kill Wolf" and snapshot.steps[1].rows[1].hideActions)
engine.view, engine.current = nil, 3
native.Fire("FR_STEP", 3)
f.drain()
assert(provider.GetSnapshot().target.mapID == 1436 and provider.GetSnapshot().target.semanticQuestID == nil)
snapshot = provider.GetSnapshot()
assert(provider.RunAction("previous", snapshot.id, snapshot.current, nil, snapshot.epoch))
f.drain()
snapshot = provider.GetSnapshot()
assert(snapshot.current == 2 and snapshot.active == 3 and snapshot.target.mapID == 1436)
assert(provider.RunAction("next", snapshot.id, snapshot.current, nil, snapshot.epoch))
f.drain()
assert(provider.GetSnapshot().current == 3)
turnin.unknown = true
native.Fire("FR_SPOTS")
f.drain()
assert(not provider.GetSnapshot().target and provider.GetSnapshot().state == "ready")

f.routing = false
navigation.RefreshOwnership()
assert(journeyOwner == "player" and native.AutoQuest.FlightFor() == "Goldshire")
native.db.shortestPath = false
local foreign = UiMapPoint.CreateFromCoordinates(1429, .2, .3)
C_Map.SetUserWaypoint(foreign)
native.Fire("USER_WAYPOINT_UPDATED")
f.routing = true
navigation.RefreshOwnership()
assert(waypoint == foreign and clears == 1, "Claiming navigation cleared a foreign waypoint")

f.routing = false
navigation.RefreshOwnership()
journeyOwner = "Beeline"
f.combat, f.routing = true, true
navigation.RefreshOwnership()
assert(not native.AutoQuest.FlightFor() and cancels == 1, "Combat let a native flight start or ran handoff cleanup early")
f.combat = false
navigation.RefreshOwnership()
assert(cancels == 2 and journeyOwner == nil and waypoint == foreign)
-- The native hand-in scan owns the radius, distinct ready quests, minimum
-- count and XP rounding. Rendering a count-only update must not rescan it.
native.Travel = { OFFNET = 1 }
Load("Next.lua")
local ready = { [456] = true, [457] = true, [458] = true }
native.State.QuestReady = function(id) return ready[id] end
engine.QuestXP = function() return 415 end
BreakUpLargeNumbers = function(xp)
    assert(xp == 1250); return "1,250"
end
local scans, batch = 0, native.Next.Batch
native.Next.Batch = function(i)
    scans = scans + 1; return batch(i)
end
local hub = { id = "hub", title = "Hand-ins", steps = {} }
for i, id in ipairs({ 456, 457, 458, 456, 459 }) do
    hub.steps[i] = {
        k = "turnin",
        q = id,
        level = 21,
        npc = "Mayor",
        text = "Hand in " .. id,
        m = 1436,
        x = i == 5 and .8 or .5,
        y = .5
    }
end
ready[459] = true
BeelineData, engine.current, engine.view = hub, 1, nil
local function update(event)
    native.Fire(event); f.drain()
    assert(not provider.lastError, provider.lastError)
    return provider.GetSnapshot()
end
local function summary(s)
    for index, row in ipairs(s.steps[1].rows) do
        if row.text:find("Hand-in run here", 1, true) then
            assert(row.kind == "tip" and row.hideActions and not row.questID and not row.objectiveKey)
            assert(row.text == "Hand-in run here: 3 quests, about 1,250 XP")
            return index
        end
    end
end
assert(summary(update("FR_STEP")) == 3 and scans == 1)
local plans = evaluations
assert(summary(update("FR_PROGRESS")) and scans == 1 and evaluations == plans)
native.db.cardNotes = false
assert(not summary(update("FR_SETTINGS")) and scans == 1 and evaluations == plans)
native.db.cardNotes, engine.view = true, 2
assert(not summary(update("FR_STEP")) and scans == 1)
engine.view, ready[458] = nil, nil
assert(not summary(update("FR_STEP")) and scans == 2)
print("Beeline native progression, Viewer counts, actions and navigation ownership passed")

-- The clicked preview, the current card and its separate class/zone offers
-- deliberately describe different things. Exercise the actual menu callbacks.
NS.Internal.GuideTrackerViewer = NS.Internal.GuideTrackerViewer or {}
assert(loadfile("integrations/guides/viewer_actions.lua"))()
assert(loadfile("integrations/guides/beeline/controls.lua"))()
local callbacks, messages = {}, {}
local menu = {
    CreateButton = function(_, label, fn)
        callbacks[label] = fn
        return { SetEnabled = function() end, SetTooltip = function() end }
    end
}
StaticPopupDialogs = {}
NS.Internal.Dialogs = { Show = function(_, message)
    messages[#messages + 1] = message; return true
end }
local function open(row, scope)
    callbacks = {}
    provider.AddStepMenu(menu, provider.GetSnapshot(), row, nil, scope or (row and "context" or "header"))
    return callbacks
end
local trip, offerReads = { id = "class", title = "Call of Fire", special = true, steps = hub.steps }, 0
native.char = { skipped = {}, manualDone = {} }
local offer = { route = trip, text = "Call of Fire  2/5 done" }
native.Card.SpecialOffer = function()
    offerReads = offerReads + 1; return offer
end
native.Card.HideSpecial = function(value)
    assert(value == offer); offer = nil
end
native.EnterDungeonRoute = function(id)
    assert(id == trip.id); BeelineData = trip; native.Fire("FR_ROUTE_CHANGED")
end
native.LeaveDungeonRoute = function()
    BeelineData = hub; native.Fire("FR_ROUTE_CHANGED")
end
native.State.Position = function() return 1436 end
native.Card.ReadyShown = function() return { zone = "Mount Hyjal" } end
native.Explain = {
    Lines = function() error("A row borrowed the card's Mount Hyjal offer") end,
    GroundLong = function(i) return "Ground for step " .. i end,
}
local s = update("FR_SETTINGS")
local classRow = s.steps[1].rows[#s.steps[1].rows]
assert(classRow.offer == offer and not classRow.questID and not classRow.ownerStepIndex)
local scansBefore = offerReads
for _ = 1, 10 do update("FR_PROGRESS") end
assert(scansBefore == offerReads)
local active = s.active
local clicked
for _, row in ipairs(s.steps[1].rows) do
    if row.ownerStepIndex and row.ownerStepIndex ~= active and row.kind == "goal" then
        clicked = row; break
    end
end
assert(clicked)
local i = clicked.ownerStepIndex
local choices = open(clicked)
local oldMap = native.MapSpot
native.MapSpot = function(index)
    assert(index == i); return 1436, i
end
local point = hub.steps[i]
local priorMap = NS.Internal.GuideMapPreview
NS.Internal.GuideMapPreview = {
    Show = function(map, x, y)
        assert(map == 1436 and x == point.x and y == point.y); return true
    end
}
open(clicked)["Show on Map"]()
assert(not engine.view and provider.GetSnapshot().active == active)
native.MapSpot, NS.Internal.GuideMapPreview = oldMap, priorMap
choices["Why This Step?"]()
assert(messages[#messages]:find("Ground for step " .. i, 1, true))
IsShiftKeyDown = function() return true end
assert(not choices["Preview This Step"] and not choices["Do This Step"])
local primary = open(clicked, "primary")
assert(not primary["Skip This Step"] and not primary["Undo Beeline Action"])
primary["Preview This Step"](); f.drain()
assert(engine.view == i and provider.GetSnapshot().active == active and not native.char.want)
open()["Return to Active Step"](); f.drain()
assert(not engine.view)
local doThis, activate = engine.DoThis, provider.Activate
local accepted, activations = false, 0
engine.DoThis = function(index)
    assert(index == i); return accepted
end
provider.Activate = function()
    activations = activations + 1; return true
end
local follow = open(clicked, "primary")["Do This Step"]
follow()
assert(activations == 0)
accepted = true
follow()
assert(activations == 1 and not next(native.char.skipped))
engine.DoThis, provider.Activate = doThis, activate
local before = open(clicked)["Skip This Step"]
local skipped
engine.Skip = function(j) skipped = j end
before()
assert(skipped == i)
skipped = nil
hub.steps[i] = { k = "note", text = "Replacement" }
before()
assert(not skipped, "Old step action changed a replacement at the same index")
local savedOffer = open(classRow, "primary")["Do It Now"]
offer = { route = { id = "other" }, text = "A different trip" }
savedOffer(); assert(BeelineData == hub)
offer = classRow.offer
open(classRow, "primary")["Do It Now"](); f.drain()
assert(BeelineData == trip)
open()["Back to Plan"](); f.drain(); assert(BeelineData == hub)
classRow = provider.GetSnapshot().steps[1].rows[#provider.GetSnapshot().steps[1].rows]
open(classRow)["Dismiss This Offer"](); assert(offer == nil and BeelineData == hub)
print("Beeline exact-step previews, explanations, side trips and stale menu ownership passed")

-- Quest 871's shipped note repeats a generated hazard. Other notes may
-- wrap the hazard list with a character-specific reward or escort advice.
local attacks = {
    k = "accept",
    q = 871,
    npc = "Thork",
    detail = "from Thork",
    text = "Accept Disrupt the Attacks",
    warn = true,
    note = "Heads up: 51 elites around the objective, 52 elites around the objective, 52 elites around the objective"
}
BeelineData = { id = "barrens", title = "The Barrens", steps = { attacks } }
engine.current, engine.view = 1, nil
local cardNote
native.Card.Note = function(step) return cardNote or step.note end
local contextReads = 0
native.Explain.CardLine = function(i)
    assert(i == 1); contextReads = contextReads + 1
    return "For Disrupt the Attacks and 3 more quests at your level"
end
native.Pins = { NotYetText = function() return "Not yet - at level 12" end }
local function readCard(event)
    native.Fire(event)
    provider.RefreshNow()
    assert(not provider.lastError, provider.lastError)
    return provider.GetSnapshot()
end
local function warningRows()
    return readCard("FR_SPOTS").steps[1].rows
end
local rows = warningRows()
assert(#rows == 3 and rows[1].text == "Thork" and rows[2].text == attacks.text
    and rows[3].text == "Heads up: 51 or 52 elites around the objective")
assert(#rows[2].inlineTips == 1 and rows[2].inlineTips[1] == rows[3])
assert(rows[1].role == "heading" and rows[3].role == "support" and rows[2].sourceStep == attacks)
assert(not provider.GetRowHoverTips(rows[1]) and not provider.GetRowHoverTips(rows[3]) and contextReads == 0)
local facts = provider.GetRowHoverTips(rows[2])
assert(#facts == 2 and facts[1].text == "Not yet - at level 12" and facts[2].text:find("3 more quests", 1, true))
assert(contextReads == 1 and attacks.note:find("52 elites around the objective, 52", 1, true))
local reward = "Reward: Scout's Ring (upgrade for you, +2) - "
local instructions = " - Wait for the escort, then take the left path."
cardNote = reward .. "Heads up: drop rate ~20%, single-spawn target (respawn waits), "
    .. "drop rate ~10%, drop rate ~20%, single-spawn target (respawn waits)" .. instructions
rows = warningRows()
assert(rows[3].text == "Reward: Scout's Ring (upgrade for you, +2)"
    and rows[4].text == "Heads up: drop rate ~20% or ~10%, single-spawn target (respawn waits)"
    and rows[5].text == "Wait for the escort, then take the left path.")
local compact = NS.Internal.GuidePresentation.ViewerRows(rows, { inlineWarnings = false, inlineTips = false })
assert(#compact == 3 and compact[1].text == "Thork" and compact[2].tips[2].purpose == "warning"
    and compact[3].text == rows[5].text, "Moving Beeline advice to hover hid the native escort instruction")
cardNote = "Heads up: check the cave, then the ridge, then the cave"
assert(warningRows()[3].text == cardNote, "Rewrote authored prose as a hazard list")
cardNote = "from Thork"
assert(#warningRows() == 2, "Repeated the same detail as both the note and the contact")
print("Beeline distinct inline warnings, native reward notes and goal-only tooltips passed")

-- The solver's displayed card can be ahead of the plan. Grouped work and
-- filtered dungeon pickups must not consume an upcoming slot.
local sergra = {
    k = "accept",
    q = 844,
    npc = "Sergra Darkthorn",
    detail = "from Sergra Darkthorn",
    text = "Accept Plainstrider Menace",
    warn = true,
    note = "Heads up: 11 elites around the objective"
}
local upcomingRoute = { id = "crossroads", title = "The Barrens", steps = { wolf, bear, attacks, sergra, turnin } }
BeelineData, engine.current, engine.planned, engine.view = upcomingRoute, 4, 1, nil
native.db.showNext, cardNote = 2, nil
local cardGroups, nextRows = { [4] = { 1 } }, { 1, 3, 5, 2 }
engine.Group = function(index) return cardGroups[index] or {} end
local requestedBase, listReads = nil, 0
native.Card.NextRows = function(_, from, count)
    requestedBase, listReads = from, listReads + 1
    assert(count >= 4)
    return nextRows
end
local function rowByIndex(s, index)
    for _, row in ipairs(s.steps[1].rows) do
        if row.ownerStepIndex == index and row.kind == "goal" then return row end
    end
end
local function hasLine(s, value)
    for _, row in ipairs(s.steps[1].rows) do if row.text == value then return true end end
end
s = readCard("FR_STEP")
assert(requestedBase == 1 and s.steps[1].rows[1].text == sergra.npc and s.steps[1].rows[2].text == sergra.text
    and s.steps[1].rows[3].text == sergra.note)
local ahead = assert(rowByIndex(s, 3))
assert(ahead.hideActions and not ahead.inlineTips and hasLine(s, "Thork") and not hasLine(s, "from Thork"))
assert(ahead.tips[1].text == "Heads up: 51 or 52 elites around the objective" and not hasLine(s, ahead.tips[1].text))
assert(rowByIndex(s, 5) and not rowByIndex(s, 2) and not rowByIndex(s, 1).hideActions)
local reads = listReads
readCard("FR_PROGRESS"); assert(listReads == reads)
engine.view = 3
s = readCard("FR_STEP")
assert(requestedBase == 3 and s.active == 4 and s.steps[1].rows[1].text == "Thork")
assert(s.steps[1].rows[2].text == "Preview: Accept Disrupt the Attacks" and hasLine(s, ahead.tips[1].text))
assert(s.steps[1].rows[2].hideActions and s.actionStep == sergra)
engine.view = nil
native.Dungeon = {
    Inside = function() return "Test dungeon", 42 end,
    State = function(id)
        assert(id == 42); return { inside = { { q = 871 } } }
    end
}
s = readCard("FR_DUNGEON")
assert(rowByIndex(s, 3) and not rowByIndex(s, 5) and not rowByIndex(s, 2))
native.db.showNext = 0
s = readCard("FR_SETTINGS")
assert(rowByIndex(s, 1) and not rowByIndex(s, 3))
print("Beeline active contact, upcoming hover, preview, plan order, count and dungeon filtering passed")

-- A single visit may contain multiple distinct quest operations. Use the
-- native card's stop, including for untyped object names. Leaving a stop
-- and coming back starts a new heading even if both contacts have a name.
sergra.m, sergra.x, sergra.y = 1413, 52, 31
local visit = {
    sergra,
    {
        k = "turnin",
        q = 842,
        npc = sergra.npc,
        text = "Turn in Crossroads Conscription",
        detail = "to Sergra Darkthorn - walks a route, see the map",
        m = 1413,
        x = 52,
        y = 31
    },
    { k = "accept", q = 11, npc = "Wanted Poster",          text = "Accept A Bounty",       m = 1413, x = 52, y = 31 },
    { k = "accept", q = 12, npc = "Wanted Poster",          text = "Accept Another Bounty", m = 1413, x = 54, y = 35 },
    { k = "accept", q = 13, text = "Accept A Sealed Letter" },
    { k = "turnin", q = 14, npc = sergra.npc,               text = "Turn in Supplies",      m = 1413, x = 52, y = 31 },
}
BeelineData = { id = "visits", title = "The Barrens", steps = visit }
engine.current, engine.planned, engine.view = 1, 1, nil
cardGroups, nextRows = {}, { 2, 3, 4, 5, 6 }
native.Dungeon, native.db.showNext = nil, 5
s = readCard("FR_STEP")
local expected = { sergra.npc, sergra.text, sergra.note, visit[2].text, "walks a route, see the map",
    "Wanted Poster", visit[3].text, "Wanted Poster", visit[4].text, visit[5].text, sergra.npc, visit[6].text }
assert(#s.steps[1].rows == #expected)
for index, text in ipairs(expected) do assert(s.steps[1].rows[index].text == text, "Incorrect visit order at " .. index) end
for index, step in ipairs(visit) do
    local row = assert(rowByIndex(s, index))
    assert(row.questID == step.q and row.sourceStep == step)
end
assert(readCard("FR_PROGRESS").rowTextSource == s.rowTextSource, "A count update rebuilt the visit")
engine.view = 2
s = readCard("FR_STEP")
assert(s.steps[1].rows[1].text == sergra.npc and s.steps[1].rows[2].text == "Preview: " .. visit[2].text)
print("Beeline same-stop grouping, separate quest ownership, object, item, revisit and count reuse passed")
