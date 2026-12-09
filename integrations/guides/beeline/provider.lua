-- ============================================================
-- Beeline guide provider
-- ============================================================
--
-- Beeline owns step selection and completion. Read the active destination
-- separately from the card's preview and its native travel instructions.

local NS = _G.AzerothWaypointNS
local R = NS.Internal.GuideSourceRuntime
local P = NS.Internal.GuidePresentation
local Navigation = NS.Internal.BeelineNavigation
local KEY = "beeline"

local function Call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function Runtime()
    local r = Navigation.GetRuntime()
    local engine = r and r.Engine
    if engine and type(engine.CardAt) == "function" and type(engine.Shown) == "function"
        and type(engine.Key) == "function" and type(engine.ReadPass) == "function" then
        return r
    end
end

local function IsLoaded() return Runtime() ~= nil end

local function Route()
    local route = rawget(_G, "BeelineData")
    if type(route) == "table" and type(route.steps) == "table" then return route end
end

local function RouteID(route) return route and (route.id or route.title) end

local actionKinds = {
    accept = "accept",
    turnin = "turnin",
    ["goto"] = "travel",
    fly = "travel",
    hearth = "hearth",
    fp = "travel",
    bind = "bind",
    train = "train",
    grind = "kill",
    bonus = "collect",
    note = "note",
}
local npcKinds = { accept = true, turnin = true, fp = true, bind = true, train = true }
local function StepAction(step)
    if step.k == "obj" then return step.loot and "collect" or step.target and "kill" or "complete" end
    return actionKinds[step.k] or "goal"
end

-- ============================================================
-- Snapshot construction
-- ============================================================

local function Describe(r, step)
    local title, detail = Call(r.Card and r.Card.Describe, step)
    if step.k == "accept" and step.item and not step.npc and type(detail) == "string" then
        detail = detail:gsub(" %(the icon above the card%)$", "")
    end
    return R.PlainText(title) or R.PlainText(step.text) or R.PlainText(step.name) or "Beeline step",
        R.PlainText(detail)
end

-- The plan packs append a comma-separated hazard list to some notes. Keep
-- each distinct value and the order of the hazards. Reward text and authored
-- instructions on either side of the list belong to the guide.
local function CompactHazards(list)
    local order, groups = {}, {}
    for clause in (list .. ", "):gmatch("(.-), ") do
        local elites = clause:match("^(%d+) elites around the objective$")
        local rate = clause:match("^drop rate (~%d+%%)$")
        local key = elites and "elites" or rate and "drop" or clause
        local value = elites or rate
        if not value and clause ~= "single-spawn target (respawn waits)" and clause ~= "escort (can fail)"
            and clause ~= "few loot spots for many items" then
            return list
        end
        local values = groups[key]
        if not values then
            values = {}
            groups[key] = values
            order[#order + 1] = key
        end
        if value and not values[value] then
            values[value] = true
            values[#values + 1] = value
        end
    end
    for i, key in ipairs(order) do
        if key == "elites" then
            order[i] = table.concat(groups[key], " or ") .. " elites around the objective"
        elseif key == "drop" then
            order[i] = "drop rate " .. table.concat(groups[key], " or ")
        end
    end
    return table.concat(order, ", ")
end

local function StepNote(r, step)
    local note = type(step.warn) == "string" and step.warn or Call(r.Card and r.Card.Note, step) or step.note
    if type(note) ~= "string" or not step.warn then return note end
    local start = note:match("^Heads up: ()") or note:match(" %- Heads up: ()")
    if not start then return note end
    local finish = note:find(" - ", start, true) or #note + 1
    local list = note:sub(start, finish - 1)
    if not list:find(", ", 1, true) then return note end
    return note:sub(1, start - 1) .. CompactHazards(list) .. note:sub(finish)
end

local function GetDestination(r, route, index, step)
    if step.k == "hearth" or Call(r.Dungeon and r.Dungeon.Inside) then return end
    local _, pin = Call(r.MapSpot, index)
    local goal = pin and route.steps[pin]
    if step.k == "fly" and pin == index and step.to and step.m ~= step.to then goal = nil end
    if not goal and step.k ~= "fly" then goal = Call(r.Arrow and r.Arrow.GameSpot, step) end
    if not goal then return end
    local map, x, y = R.Scalar(goal.m), R.Scalar(goal.x), R.Scalar(goal.y)
    if type(map) ~= "number" or map <= 0 or map >= math.huge or map % 1 ~= 0
        or type(x) ~= "number" or x < 0 or x > 1 or type(y) ~= "number" or y < 0 or y > 1 then
        return
    end
    local title, detail = Describe(r, step)
    local questID = R.Scalar(step.q)
    if type(questID) ~= "number" or questID <= 0 then questID = nil end
    local questName = questID and r.Util and R.PlainText(Call(r.Util.QuestTitle, questID, step.name)) or
        R.PlainText(step.name)
    if questName and (step.k == "accept" or step.k == "turnin") then
        title = (step.k == "accept" and "Accept '" or "Turn in '") .. questName .. "'"
        if step.npc and (detail == "from " .. step.npc or detail == "to " .. step.npc) then
            detail = "Talk to " .. step.npc
        end
    end
    local note = R.PlainText(step.note)
    if note and (not detail or step.k == "obj" and detail == questName) then detail = note end
    local kind = questID and "quest" or "guide"
    local target = {
        mapID = map,
        x = x,
        y = y,
        title = title,
        rawTitle = title,
        subtext = detail,
        kind = "guide_goal",
        guideProvider = KEY,
        source = "beeline.step",
        guideStepIdentity = RouteID(route) .. "\031" .. tostring(Call(r.Engine.Key, index) or index),
        semanticKind = kind,
        semanticQuestID = questID,
        iconHintKind = kind,
        iconHintQuestID = questID,
    }
    local name = npcKinds[step.k] and R.PlainText(step.npc) or R.PlainText(step.target)
    P.SetDestinationContext(target, name, name and "npc" or nil, StepAction(step), questID, title, questName)
    if step.k == "train" then target.destinationServiceIcon = P.ClassTrainerIcon() end
    local height = R.Scalar(goal.z)
    if type(height) == "number" and math.abs(height) < math.huge and NS.GetWorldPositionFromMapCoords then
        local continent = NS.GetWorldPositionFromMapCoords(map, x, y)
        if type(continent) == "number" then target.navigationHeight, target.navigationContinent = height, continent end
    end
    return target
end

local function TargetName(r, step)
    local name = R.PlainText(step.target or (npcKinds[step.k] and step.npc))
    return R.PlainText(Call(r.Card and r.Card.LocalTarget, step, name)) or name
end

local function BuildActions(r, route, index, group)
    local step = route.steps[index]
    local out, seen, owners, names = {}, {}, {}, {}
    local function Add(kind, category, payload, at)
        if payload and not seen[payload] then
            seen[payload] = true
            local owner = tostring(Call(r.Engine.Key, at) or at)
            out[#out + 1] = { kind = kind, category = category, payload = payload, owner = owner }
            return true
        end
    end
    local item = step.k ~= "bonus" and R.Scalar(step.item) or nil
    if not item and r.db and r.db.cardItemQuests ~= false then
        local offer = Call(r.ItemQuests and r.ItemQuests.Current)
        item = offer and R.Scalar(offer.item)
    end
    local name = TargetName(r, step)
    if type(item) == "number" then Add("item", "items", item, index) end
    Add("target", step.k == "obj" and "hostile" or "friendly", name, index)
    for _, at in ipairs(group) do
        local other = route.steps[at]
        local who = other and TargetName(r, other)
        if who and not owners[who] then owners[who], names[#names + 1] = at, who end
    end
    local remaining = r.Card and r.Card.EXTRA_TARGETS or 3
    local function AddExtra(who)
        if remaining > 0 and Add("target", "hostile", who, owners[who] or index) then remaining = remaining - 1 end
    end
    for _, who in ipairs(Call(r.Card and r.Card.OtherTargets, step, name) or {}) do
        AddExtra(R.PlainText(who))
    end
    for _, who in ipairs(names) do AddExtra(who) end
    return out
end

-- The displayed card and its grouped objectives have room for instructions.
-- A handoff's native contact can also be an object. Keep its name neutral
-- and retain any separate instruction attached to the native contact line.
local function StepRows(r, step, index, upcoming, browsing)
    local title, detail = Describe(r, step)
    if P.SameText(detail, title) then detail = nil end
    local note = StepNote(r, step)
    local tips = R.NoteTips(note, title, step.npc)
    -- The native plan marks the entire note with warn=true, including
    -- reward text before its hazard and escort directions after it.
    if step.warn then
        local classified = {}
        for _, tip in ipairs(tips) do
            local prefix, hazard = tip.text:match("^(.-) %- (Heads up: .+)$")
            if prefix then
                classified[#classified + 1] = { text = prefix, kind = "tip", status = "passive", fullHeight = true }
            end
            local warning, after = (hazard or tip.text):match("^(Heads up: .-) %- (.+)$")
            tip.purpose, tip.text = "warning", warning or hazard or tip.text
            classified[#classified + 1] = tip
            if after then
                classified[#classified + 1] = {
                    text = after,
                    kind = "tip",
                    status = "passive",
                    purpose = "instruction",
                    fullHeight = true
                }
            end
        end
        tips = classified
    end
    for n = #tips, 1, -1 do
        if P.SameText(tips[n].text, detail) then table.remove(tips, n) end
    end
    local contact
    if step.k == "accept" or step.k == "turnin" then
        local name = R.PlainText(step.npc)
        if name then
            local stop = step.x and step.y and step.m
            contact = P.QuestContactHeading(name, name, stop, step.x, step.y)
            local prefix = (step.k == "accept" and "from " or "to ") .. name
            if P.SameText(detail, prefix) or P.SameText(detail, name) then
                detail = nil
            elseif detail and detail:sub(1, #prefix + 3) == prefix .. " - " then
                detail = detail:sub(#prefix + 4)
            end
        end
    end
    local inlineDetail = detail and (not upcoming or contact)
    if detail and not inlineDetail then
        table.insert(tips, 1, { text = detail, kind = "tip", status = "passive" })
    end
    local status = Call(r.Engine.Status, index)
    local key = Call(r.Engine.Key, index)
    local skipped = r.char and r.char.skipped and r.char.skipped[key]
    local rows = P.GroupTipRows({ {
        text = title,
        kind = "goal",
        action = StepAction(step),
        fullHeight = true,
        status = skipped and "skipped" or status == "done" and "complete" or "incomplete",
        tips = not upcoming and tips or nil,
    } })
    local heading = rows[1]
    heading.ownerStepIndex, heading.questID = index, R.Scalar(step.q)
    heading.hideActions, heading.objectiveKey = upcoming or browsing, tostring(key or index)
    heading.hoverStepKey, heading.sourceStep = key or index, step
    if upcoming and #tips > 0 then heading.tips = tips end
    if inlineDetail then
        table.insert(rows, 2,
            { text = detail, kind = "tip", status = "passive", purpose = "instruction", fullHeight = true })
    end
    if #rows > 1 then
        local inline = {}
        for n = 2, #rows do
            local row = rows[n]
            row.role, row.hideActions = "support", true
            inline[#inline + 1] = row
        end
        heading.inlineTips = inline
    end
    return rows, contact
end

local revision, identityRevision = 0, 0
---@type table?
local structure
local function Invalidate() revision = revision + 1 end

-- The native side-trip picker walks the route packs. Objective counters, card
-- previews and solver step notifications do not change which pack is eligible.
local offerCache
local function ReadOffer(r, route, refresh)
    if r.Engine.view or route.dungeon or not r.Card or not r.Card.SpecialOffer then return end
    local _, inside = Call(r.Dungeon and r.Dungeon.Inside)
    if inside then return end
    local map = Call(r.State and r.State.Position)
    if refresh or not offerCache or offerCache.route ~= route or offerCache.map ~= map then
        offerCache = { route = route, map = map, offer = Call(r.Card.SpecialOffer) }
    end
    return offerCache.offer, map
end

-- The native card filters its list through its displayed dungeon frame.
-- Read the same eligible pickups from the dungeon model even if the card is hidden.
local function DungeonPickups(r)
    if r.Engine.view or r.Demo and r.Demo.active then return end
    local _, id = Call(r.Dungeon and r.Dungeon.Inside)
    if not id then return end
    local state = Call(r.Dungeon.State, id)
    local pickups = {}
    for _, entry in ipairs(state and state.inside or {}) do pickups[entry.q] = true end
    return pickups
end

local function FillStructure(r, base)
    local route, active, shown = base.route, base.active, base.shown
    local activeStep = active and route.steps[active]
    local group = shown and Call(r.Engine.Group, shown) or {}
    if activeStep then
        local activeGroup = shown == active and group or Call(r.Engine.Group, active) or {}
        base.target = GetDestination(r, route, active, activeStep)
        base.actions = BuildActions(r, route, active, activeGroup)
        local sig = { tostring(active), tostring(Call(r.Engine.Key, active)) }
        for _, action in ipairs(base.actions) do
            sig[#sig + 1] = action.kind .. ":" .. action.owner .. ":" .. tostring(action.payload)
        end
        base.controlsSig = table.concat(sig, "\031")
    end
    if not shown or not route.steps[shown] then return end
    local seen = {}
    local browsing = shown ~= active
    local previousContact
    local function Add(index, upcoming)
        local step = route.steps[index]
        if seen[index] or not step then return false end
        seen[index] = true
        local rows, contact = StepRows(r, step, index, upcoming, browsing)
        if index == shown and browsing then rows[1].text = "Preview: " .. rows[1].text end
        if contact and not P.SameQuestContact(previousContact, contact) then
            base.rows[#base.rows + 1] = contact
        end
        previousContact = contact
        for _, row in ipairs(rows) do
            row.sourceRoute = route
            base.rows[#base.rows + 1] = row
            if step.k == "obj" and row == rows[1] then base.objectives[#base.rows] = step end
        end
        return true
    end
    Add(shown, false)
    if browsing then previousContact = nil end
    -- The native batch describes the active hand-in, even if subsequent cards
    -- share its location. Keep it in the cached layout with the step's notes.
    if shown == active and activeStep.k == "turnin" and not r.Engine.view and r.db and r.db.cardNotes ~= false then
        local batch = Call(r.Next and r.Next.Batch, active)
        if batch then
            local xp = BreakUpLargeNumbers and BreakUpLargeNumbers(batch.xp) or tostring(batch.xp)
            base.rows[#base.rows + 1] = {
                text = ("Hand-in run here: %d quests, about %s XP"):format(batch.n, xp),
                sectionGuidance = "tip",
                kind = "tip",
                role = "support",
                action = "info",
                status = "passive",
                hideActions = true,
                fullHeight = true,
            }
        end
    end
    for _, index in ipairs(group) do Add(index, false) end
    local count = r.db and tonumber(r.db.showNext) or 3
    count = math.max(0, math.min(5, math.floor(count)))
    if count > 0 then
        -- Beeline's card takes eight candidates from the plan and fills the
        -- configured number after excluding grouped goals and outdoor work.
        local planned = Call(r.Engine.PlanAt) or shown
        local upcoming = Call(r.Card and r.Card.NextRows, shown, planned, 8) or Call(r.Engine.Upcoming, planned, 8) or {}
        local inside = DungeonPickups(r)
        for _, index in ipairs(upcoming) do
            local step = route.steps[index]
            if (not inside or step and step.k == "accept" and inside[step.q]) and Add(index, true) then
                count = count - 1
                if count == 0 then break end
            end
        end
    end
    local offer, map = ReadOffer(r, route)
    if offer and offer.route and offer.route.id and R.PlainText(offer.text) then
        base.controlsSig = (base.controlsSig or "") .. "\031offer:" .. tostring(offer.route.id) .. ":" .. tostring(map)
        -- Beeline's nearby line includes a sampled distance. This row refreshes
        -- on offer changes, so display the zone relationship without that sample.
        local name = R.PlainText(offer.route.dungeonName or offer.route.title)
        base.rows[#base.rows + 1] = {
            text = offer.near and name and (name .. " · side trip nearby") or R.PlainText(offer.text),
            kind = "goal",
            action = "info",
            status = "passive",
            objectiveKey = "offer:" .. offer.route.id,
            hideActions = true,
            offer = offer,
            offerMap = map,
        }
    end
    base.done, base.total = Call(r.Engine.LegProgress)
end

local function BuildStructure(r, route, active, shown)
    local base = {
        route = route,
        list = route.steps,
        gen = route.steps._gen,
        revision = revision,
        active = active,
        shown = shown,
        rows = {},
        objectives = {}
    }
    -- Grouping, upcoming rows and leg progress ask about the same steps.
    -- Beeline shares their status for the duration of this build.
    r.Engine.ReadPass(function() FillStructure(r, base) end)
    return base
end

local function ReadSnapshot()
    local r, route = Runtime(), Route()
    if not r then return { state = "absent" } end
    local id = RouteID(route)
    if type(id) ~= "string" then return { state = "empty", message = "Open Beeline to choose a route." } end
    local active, shown = Call(r.Engine.CardAt), Call(r.Engine.Shown)
    if not shown or not route.steps[shown] then
        return { id = id, sourceRoute = route, state = "empty", message =
        "Beeline has no active step. Open its route browser to continue." }
    end
    local base = structure
    if not base or base.route ~= route or base.list ~= route.steps or base.gen ~= route.steps._gen
        or base.active ~= active or base.shown ~= shown then
        identityRevision = identityRevision + 1
        base = BuildStructure(r, route, active, shown)
    elseif base.revision ~= revision then
        base = BuildStructure(r, route, active, shown)
    end
    structure = base
    local rows = {}
    for index, row in ipairs(base.rows) do
        local step = base.objectives[index]
        local objective = step and Call(r.Engine.ObjectiveFor, step)
        local need = objective and R.Scalar(objective.need)
        if objective and type(need) == "number" and need > 0 then
            local projected = {}
            for k, v in pairs(row) do projected[k] = v end
            projected.text = P.WithProgress(row.text, R.Scalar(objective.have), need)
            rows[index] = projected
        else
            rows[index] = row
        end
    end
    local done, total = R.Scalar(base.done), R.Scalar(base.total)
    return {
        state = "ready",
        id = id,
        title = R.PlainText(route.title) or "Beeline",
        current = shown,
        total = #route.steps,
        active = active,
        sourceRoute = route,
        sourceList = route.steps,
        sourceGeneration = route.steps._gen,
        sourceStep = route.steps[shown],
        actionStep = active and route.steps[active],
        actions = base.actions,
        controlsSig = identityRevision .. "\031" .. (base.controlsSig or ""),
        steps = { { ownerStepIndex = shown, rows = rows } },
        target = base.target,
        rowTextSource = base.rows,
        fraction = type(done) == "number" and type(total) == "number" and total > 0 and done / total or nil,
        displayCurrent = done,
        displayTotal = total,
    }
end

-- Preview changes and objective counts are Viewer updates. Only changes to
-- the active destination or guide availability should wake routing.
local API = R.Create({ key = KEY, read = ReadSnapshot, routeFromDestination = true })
NS.Internal.BeelineProvider = API
API.GetRuntime, API.IsLoaded, API.GetStepNote = Runtime, IsLoaded, StepNote

-- ============================================================
-- Native controls and refresh events
-- ============================================================

local nativeActions = {
    previous = "Back",
    next = "Forward",
    complete = "MarkDone",
    skip = "Skip",
    undo = "Undo",
    reload = "Refresh"
}

local function Open(fn, page)
    if type(fn) ~= "function" then return false, "Beeline's window is unavailable." end
    fn(page)
    return true
end

local function Current(r, snapshot)
    local route = Route()
    return route and snapshot.sourceRoute == route and snapshot.sourceList == route.steps
        and snapshot.sourceGeneration == route.steps._gen and snapshot.sourceStep == route.steps[snapshot.current]
        and Call(r.Engine.Shown) == snapshot.current and Call(r.Engine.CardAt) == snapshot.active
end

API.IsCurrentCard, API.ReadOffer = Current, ReadOffer

function API.RunAction(action, id, index, _, epoch)
    local r, snapshot = Runtime(), API.GetSnapshot()
    if not r or InCombatLockdown() then return false end
    if action == "chooser" then return Open(r.Window and r.Window.Toggle, "zones") end
    if action == "steps" then return Open(r.Window and r.Window.Toggle, "route") end
    if action == "settings" or action == "menu" then return Open(r.Options and r.Options.Open, "card") end
    if not API.IsCurrent(id, index, epoch) or not Current(r, snapshot) or Call(r.Engine.Busy) then
        return false, "Beeline's step changed or is updating."
    end
    if action == "active" or action == "route" then
        if not snapshot.active then return false, "Beeline has no active step." end
        return API.Activate("BeelineViewer")
    end
    local method = nativeActions[action] and r.Engine[nativeActions[action]]
    if type(method) ~= "function" then return false end
    if action == "next" and index == snapshot.active then return false, "You are already on Beeline's active step." end
    method(index)
    return true
end

local subscribed = setmetatable({}, { __mode = "k" })
local function Install()
    local r = Runtime()
    if not r then return false end
    if not subscribed[r] then
        subscribed[r] = true
        local function OfferChanged()
            offerCache = nil
            Invalidate()
            API.Schedule("beeline_offers")
        end
        for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP",
            "ZONE_CHANGED_NEW_AREA" }) do
            r.On(event, OfferChanged)
        end
        if r.Card and type(r.Card.HideSpecial) == "function" then hooksecurefunc(r.Card, "HideSpecial", OfferChanged) end
        for _, event in ipairs({ "FR_LOADED", "FR_ROUTE_CHANGED", "FR_STEP", "FR_STEP_DONE", "FR_STATE", "FR_SPOTS",
            "FR_SETTINGS", "FR_DUNGEON" }) do
            local reason = event
            r.On(reason, function()
                if reason == "FR_LOADED" then Navigation.RefreshOwnership() end
                if reason == "FR_SETTINGS" or reason == "FR_ROUTE_CHANGED" or reason == "FR_DUNGEON" then offerCache = nil end
                Invalidate(); API.Schedule(reason)
            end)
        end
        r.On("FR_PROGRESS", function() API.Schedule("FR_PROGRESS") end)
        r.On("QUEST_POI_UPDATE", function()
            local step = API.GetSnapshot().actionStep
            if step and step.unknown then
                Invalidate(); API.Schedule("QUEST_POI_UPDATE")
            end
        end)
    end
    Navigation.RefreshOwnership()
    API.Schedule("ready")
    return true
end

NS.RegisterGuideTargetProvider(KEY, {
    label = "Beeline",
    icon = "Interface\\AddOns\\Beeline\\Media\\logo",
    structuredPresentation = true,
    isLoaded = IsLoaded,
    hasGuide = function() return API.GetSnapshot().id ~= nil end,
    getVisibilityState = function() return API.GetSnapshot().state == "ready" and "visible" or "absent" end,
    getActivationToken = function()
        local s = API.GetSnapshot()
        return s.target and s.target.guideStepIdentity or s.id
    end,
    getFlightInstruction = function(target)
        local r, s = Runtime(), API.GetSnapshot()
        if not r or s.state ~= "ready" or s.active ~= s.current or not s.actionStep or not s.target
            or s.target.guideStepIdentity ~= target.guideStepIdentity or r.Engine.CardAt() ~= s.active
            or r.Engine.Shown() ~= s.active or Route() ~= s.sourceRoute then
            return
        end
        local name = Navigation.GuideFlight(r, s.actionStep)
        if name then return s.actionStep, nil, name end
    end,
    extractTarget = function()
        if not Navigation.IsOwned() then return nil, true end
        local s = API.GetSnapshot()
        return s.target, s.target == nil
    end,
    installHooks = Install,
})

if NS.IsWoWForever() then
    local watcher = CreateFrame("Frame")
    for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED" }) do watcher:RegisterEvent(event) end
    watcher:SetScript("OnEvent", function(_, event, addon)
        if event == "ADDON_LOADED" and addon ~= "Beeline" and addon ~= "AzerothWaypoint" then return end
        Install()
    end)
end
