-- ============================================================
-- AuroraGuide controls and navigation ownership
-- ============================================================
--
-- Recommendations belong to AuroraGuide. AWP consumes a published destination
-- and leaves quest selection, postponement and leveling progress in that addon.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end
local Source = NS.Internal.AuroraGuideSource
local Runtime = NS.Internal.GuideSourceRuntime
local KEY = "auroraguide"
local API = Runtime.Create({ key = KEY, read = Source.Read, routeFromDestination = true })
NS.Internal.AuroraGuideProvider = API
API.GetRuntime = Source.Runtime
API.GetRowHoverTips = Source.GetRowHoverTips
API.ChooserLabel = "Open Leveling Plan"
API.AutomaticLabel = "Resume Automatic Guidance"
function API.IsLoaded() return NS.IsAddonLoaded("AuroraGuide") end

local function Current(s)
    local r = Source.Runtime()
    if Source.Status(r) ~= "ready" or s.state ~= "ready" then return end
    local a = r.Planner.steps[1]
    if Source.ID(r, a) == s.taskKey then return r, a end
end
function API.HasActions(s)
    return not s.inFlight and not Source.InFlight() and Current(s) ~= nil
end

local function VisibleQuest(r, key)
    for _, a in ipairs(Source.Visible(r)) do
        if Source.ID(r, a) == key and type(a.qid) == "number" then return a.qid end
    end
end

local function RowQuest(d)
    if InCombatLockdown() then return nil, nil, "Unavailable during combat." end
    local s = API.GetSnapshot()
    local r = Current(s)
    if r and API.IsCurrent(d.guide, d.current, d.epoch) and d.origin == s.taskKey then
        local pinned = r.API.Guided()
        if d.expectedPin == nil or d.expectedPin == (pinned or false) then
            local id = VisibleQuest(r, d.task)
            if id and pinned ~= id and r.API.CanGuide(id) then return r, id end
        end
    end
    return nil, nil, "This quest is pinned or no longer available."
end

function API.GetRowActionState(d)
    local r, _, reason = RowQuest(d)
    return r ~= nil, reason
end

function API.RunRowAction(d)
    local r, id, reason = RowQuest(d)
    if not r then return false, reason end
    -- The public GuideTo also opens the native compass. SetPin is its native
    -- selection operation and respects a player's choice to hide the window.
    if r.Planner:SetPin(id) then
        API.Activate("AuroraGuideQuest")
        return true
    end
    return false
end

local function OpenCompass(r)
    if r.Companion and r.Companion.On() then
        r.Companion.ToggleBig(true)
    elseif not r.UI.frame or not r.UI.frame:IsShown() then
        r.API.Toggle()
    end
    return true
end

local function Button(r, a, index)
    if a ~= r.UI.current then return end
    local b = r.UI.actBtns and r.UI.actBtns[index]
    if b and b.enabled then return b end
end

-- DropTarget clears the planner's current goal or pin. The travel step is rebuilt
-- on each plan, but its underlying goal object or pinned quest ID survives.
local function ChosenTrip(r, step)
    local target = r.UI.TripTarget and r.UI.TripTarget(step)
    if not target then return end
    local owner
    if target.kind == "goal" then
        if target.goal == r.Planner.goal then owner = target.goal end
    elseif target.qid == r.API.Guided() then
        owner = target.qid
    end
    return target, owner
end

local function MutationLabel(a, action, button)
    if action == "later" then return button.label end
    if a.kind == "goal" then return "Clear Item Goal" end
    -- The native third button releases this pin. Use the shared label below.
    if a.pinned then return end
    if a.kind == "accept" and a.near and not (a.q and a.q.otherClass) then return "Report Quest Giver Missing" end
    if a.kind == "dungeon" then return a.dfocus and "End Dungeon Focus" or "Skip Dungeon and Its Quests" end
    if type(a.qid) == "number" then return "Skip This Quest" end
    return button.label
end

function API.RunAction(action, id, index, requested, epoch, expectedOwner)
    if InCombatLockdown() then return false, "Unavailable during combat." end
    local r = Source.Runtime()
    if not (r and r.API) then return false end
    if action == "chooser" or action == "tasks" then
        if not r.API.OpenPlan then return false end
        r.API.OpenPlan()
        return true
    end
    if action == "menu" or action == "settings" then
        if not r.API.OpenSettings then return false end
        r.API.OpenSettings()
        return true
    end
    if action == "open" and r.API.Toggle and r.UI then return OpenCompass(r) end
    local s = API.GetSnapshot()
    local live, a = Current(s)
    if not live or not API.IsCurrent(id, index, epoch) or requested and requested ~= s.taskKey then
        return false, "AuroraGuide's recommendation changed."
    end
    if action == "active" or action == "route" then return API.Activate("AuroraGuideViewer") end
    if action == "reload" then
        r.Recompute(true); return true
    end
    local grounded = not s.inFlight and not Source.InFlight()
    local target, owner = ChosenTrip(r, a)
    if action == "dropTarget" then
        if grounded and target and owner and owner == expectedOwner then return r.UI:DropTarget(target) end
        return false, "AuroraGuide's chosen target changed or is unavailable."
    end
    if action == "automatic" and s.pinned and r.API.Guided() == s.pinned then
        if grounded and target and owner == s.pinned then return r.UI:DropTarget(target) end
        r.API.ClearGuide(); return true
    end
    if grounded and not target then
        if action == "skip" and Button(r, a, 3) then
            r.UI:SkipCurrent(); return true
        end
        if action == "later" and Button(r, a, 2) then
            r.UI:LaterButton(); return true
        end
    end
    return false, "Open AuroraGuide to review its current recommendation."
end

function API.AddTaskMenu(root, snapshot, row)
    local s = snapshot or API.GetSnapshot()
    local r, a = Current(s)
    local function Add(label, action, buttonIndex, expectedOwner)
        local pin = r and r.Planner.pin
        root:CreateButton(label, function()
            if action ~= "open" then
                local live, step = Current(s)
                if not live or live.Planner.pin ~= pin then return end
                if buttonIndex then
                    local b = Button(live, step, buttonIndex)
                    if not b or MutationLabel(step, action, b) ~= label then return end
                end
            end
            API.RunAction(action, s.id, s.current, s.taskKey, s.epoch, expectedOwner)
        end):SetEnabled(not InCombatLockdown())
    end
    Add("Open AuroraGuide", "open")
    if not r then return end
    if not s.inFlight and not Source.InFlight() and (not row or row.ownerStepIndex == 1) then
        local target, owner = ChosenTrip(r, a)
        if target then
            if owner then Add("Drop target", "dropTarget", nil, owner) end
            if owner and owner == s.pinned then return end
        else
            for i = 2, 3 do
                local b = Button(r, a, i)
                if b then
                    local action = i == 2 and "later" or "skip"
                    local label = MutationLabel(a, action, b)
                    if label then Add(label, action, i) end
                end
            end
        end
    end
    if s.pinned and r.API.Guided() == s.pinned then Add(API.AutomaticLabel, "automatic") end
end

function API.AddQuestChoices(root, s)
    if InCombatLockdown() then return end
    local r = Source.Runtime()
    if not (r and r.API) then return end

    -- Use the published Viewer order. Only the clicked choice needs a fresh
    -- check that it is still visible in AuroraGuide's live plan.
    local seen = {}
    if Current(s) and r.API.Guided() == s.pinned then
        for _, section in ipairs(s.steps) do
            local id = section.questID
            if id and not seen[id] and id ~= s.pinned then
                seen[id] = true
                if r.API.CanGuide(id) then
                    local label = r.DB.QuestName and Runtime.PlainText(r.DB.QuestName(id)) or section.title
                    local choice = {
                        guide = s.id,
                        current = s.current,
                        epoch = s.epoch,
                        origin = s.taskKey,
                        task = section.taskKey,
                        expectedPin = s.pinned or false,
                    }
                    root:CreateButton(label, function()
                        local ok, reason = API.RunRowAction(choice)
                        if not ok and reason and NS.Msg then NS.Msg(reason) end
                    end)
                end
            end
        end
    end
    if r.API.OpenPlan then
        root:CreateButton(API.ChooserLabel, function() API.RunAction("chooser") end)
    end
end

-- Aurora's flight graph uses flight-master NPC IDs. Its saved flight names
-- are indexed by zone. Verify a named Blizzard landing against the actual
-- flight leg before exposing a ticket to the shared boarding policy.
local function Flight(target)
    local s = API.GetSnapshot()
    local r, a = Current(s)
    if not r or not a or a.kind ~= "fly" or s.inFlight or Source.InFlight()
        or not a.route or not r.Travel or not target or not s.target
        or target.guideStepIdentity ~= s.target.guideStepIdentity then
        return
    end
    local ride = r.Travel.FirstRide(a.route)
    if not ride or ride.how ~= "fly" or not ride.to then return end
    local pt = ride.to.pt
    if not pt or not Source.ValidPoint(pt) then return end
    local map, x, y = pt.map, pt.x, pt.y
    local names = r.char and r.char.fpNames
    local name = names and names[ride.to.zone or map]
    local window = NS.Internal.TaxiWindow
    local node = name and window and window.GetGuideLanding(nil, name, map)
    if not node or not node.id then return end
    local distance = r.Nav.Between(pt, { map = node.mapID, x = node.x, y = node.y })
    if distance and distance >= 0 and distance <= window.FLIGHT_MASTER_RADIUS_YARDS then
        return s.taskKey, node.id, node.title, map, x, y
    end
end

-- ============================================================
-- Native publication and automatic waypoint ownership
-- ============================================================

local hooked
local function Install()
    local r = Source.Runtime()
    if not r or r == hooked or not (r.API and r.API._Computed and r.UI and r.UI.SetWaypoint
            and r.Player and r.Player.RefreshLog) then
        return
    end
    hooked = r
    local native = r.UI.SetWaypoint
    r.UI.SetWaypoint = function(self, silent, ...)
        if not NS.IsRoutingEnabled() then return native(self, silent, ...) end
        if silent then
            if NS.OwnsNavigation() then return end
            -- The tagged native publication is a guide update at startup,
            -- including when there is no active AWP route yet.
            return native(self, silent, ...)
        end
        -- Aurora's manual button points to the displayed recommendation,
        -- which can be a flight master. Preserve that exact selection.
        local a = self.current
        local pt = a and a.pt
        if not a or not pt or not Source.ValidPoint(pt) then return end
        local d = r.Planner:Describe(a)
        local meta = NS.BuildRouteMeta(NS.BuildManualIdentity(pt.map, pt.x, pt.y), {
            sourceAddon = KEY,
            sourceAddonIconKey = "auroraguide_guide",
            queueSourceType = "transient_source",
            manualQuestID = type(a.qid) == "number" and a.qid or nil,
        })
        return NS.RequestManualRoute(pt.map, pt.x, pt.y, d.title or "AuroraGuide", meta,
            { clickContext = { source = "auroraguide_waypoint", explicit = true } })
    end
    hooksecurefunc(r.API, "_Computed", function()
        Source.InvalidateDescriptions()
        API.Schedule("recommendations")
    end)
    -- DaylightUI's quest menu uses this explicit operation. Aurora's own
    -- automatic pins also call Planner:SetPin and must never select a guide.
    if r.API.GuideTo then
        hooksecurefunc(r.API, "GuideTo", function(id)
            if NS.IsRoutingEnabled() and type(id) == "number" and r.API.Guided() == id then
                API.Activate("AuroraGuideQuest")
            end
        end)
    end
    hooksecurefunc(r.Player, "RefreshLog", function()
        if r.Player.logChanged or r.Player.logCountsChanged then API.Schedule("objectives") end
    end)
    local preview, showWhy
    if r.UI.Update then
        hooksecurefunc(r.UI, "Update", function()
            if not r.db then return end
            local n, why = Source.PreviewCount(r), r.db.showWhy ~= false
            if n ~= preview or why ~= showWhy then
                preview, showWhy = n, why
                API.Schedule("display")
            end
        end)
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    events:RegisterEvent("PLAYER_CONTROL_LOST")
    events:RegisterEvent("PLAYER_CONTROL_GAINED")
    events:SetScript("OnEvent", function(_, event, itemID)
        if event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
            local s = API.GetSnapshot()
            if s.state == "ready" and s.inFlight ~= Source.InFlight() then API.Schedule("taxi") end
            return
        end
        local a = r.Planner and r.Planner.steps and r.Planner.steps[1]
        if a and a.kind == "do" then
            if event == "GET_ITEM_INFO_RECEIVED" then
                local candidates = r.QuestItem and r.QuestItem.Candidates
                if not candidates or not a.qid or Source.Status(r) ~= "ready" then return end
                local relevant = false
                for _, id in ipairs(candidates(a.qid)) do
                    if itemID == id then
                        relevant = true; break
                    end
                end
                if not relevant then return end
            end
            API.Schedule("item")
        end
    end)
    API.Schedule("ready")
end

NS.RegisterExternalWaypointSource(KEY, {
    displayName = "AuroraGuide", iconKey = "auroraguide_guide", guideProvider = KEY, transient = true, aliases = { "AuroraGuide" },
})
NS.RegisterGuideTargetProvider(KEY, {
    label = "AuroraGuide",
    icon = "Interface\\AddOns\\AuroraGuide\\Media\\icon",
    structuredPresentation = true,
    isLoaded = API.IsLoaded,
    hasGuide = function() return API.GetSnapshot().state == "ready" end,
    getVisibilityState = function() return API.GetSnapshot().state == "ready" and "visible" or "absent" end,
    getActivationToken = function() return API.GetSnapshot().taskKey end,
    getFlightInstruction = Flight,
    extractTarget = function()
        local s = API.GetSnapshot()
        if Current(s) then return s.target, s.target == nil end
        return nil, true
    end,
    installHooks = Install,
})
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "PLAYER_LOGIN" or addon == "AuroraGuide" or addon == "AzerothWaypoint" or addon == "QuestieDB" then
        Install()
        API.Schedule("load")
    end
end)
