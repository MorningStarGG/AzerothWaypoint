-- ============================================================
-- Polestar Viewer
-- ============================================================
--
-- Renders Polestar's guide goals and nearby opportunities and connects their
-- rows to native guide actions.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end
local Common = NS.Internal.GuideTrackerViewer
local API, P = NS.Internal.PolestarProvider, NS.Internal.PolestarPresentation
if Common.QuestDetails then Common.QuestDetails.RegisterSource("polestar", API.GetSnapshot) end
if Common.Actions and API.GetRowActionState then
    Common.Actions.RegisterRowProvider("polestar", { available = API.GetRowActionState, run = API.RunRowAction })
end
local Host, Controls, Render = Common.Host, Common.Controls, Common.Render
local module, lastChatGuide, lastChatStep

local function Settings() return NS.GetGuideTrackerViewerSettings("polestar") end
local function Run(action, goal)
    local s = API.GetSnapshot()
    return API.Action(action, s.id, s.rawCurrent, goal)
end

local function OpenNativeMenu(anchor)
    local r = API.GetRuntime()
    local guide = r and r.UI and r.UI.GuideFrame
    local button = guide and guide.menuButton
    if button and type(button.GetScript) == "function" then
        local ok, onClick = pcall(button.GetScript, button, "OnClick")
        if ok and type(onClick) == "function" then
            -- A manually closed native window stops refreshing its step view.
            -- Refresh it on demand so the native menu's quest-pin entries are
            -- current, without showing the window or changing its preferences.
            local frame = guide.frame
            if frame and type(frame.IsShown) == "function" then
                local readable, shown = pcall(frame.IsShown, frame)
                if readable and not shown then
                    if type(guide.Render) ~= "function" or not pcall(guide.Render) then return Run("settings") end
                end
            end
            if pcall(onClick, anchor or module or UIParent, "LeftButton") then return true end
        end
    end
    return Run("settings")
end

local function CloseGuide(id)
    local r = API.GetRuntime()
    if not r or InCombatLockdown() then return false, "unavailable" end
    for i, tab in ipairs(P.Call(r.Engine, "GetTabs") or {}) do
        if tab.guideId == id then
            local ok, result = pcall(r.Engine.CloseTab, i)
            if ok and result ~= false then
                API.Schedule("close"); return true
            end
            return false, "native_close_failed"
        end
    end
    return false, "stale_guide"
end
local function PrintChat(s, mode)
    if not s.id then return false, "no_guide" end
    local model = Common.Chat.FromSnapshot(s)
    model.label, model.summaryLabel, model.summaryUnit = "Polestar", "Along the way", "goals"
    for i, step in ipairs(model.stickies) do
        model.stickies[i] = { title = step.title, rows = step.rows, count = #(step.goals or {}) }
    end
    return Common.Chat.Output("polestar", model, mode)
end

-- ============================================================
-- Guide choices and menus
-- ============================================================

local function Guides(root)
    local s = API.GetSnapshot()
    if #s.tabs == 0 then root:CreateTitle("No open guides") end
    for _, tab in ipairs(s.tabs) do
        root:CreateRadio(tab.title, function() return API.GetSnapshot().id == tab.id end,
            function() API.SelectTab(tab.id) end)
    end
    root:CreateButton("Open New Guide...", function() Run("chooser") end)
    if #s.tabs > 0 then
        local close = root:CreateButton("Close Open Guide")
        for _, tab in ipairs(s.tabs) do
            close:CreateButton(tab.title, function() CloseGuide(tab.id) end)
        end
    end
end

local function Nearest(root)
    local r = API.GetRuntime()
    local nearby = r and r.Nav and r.Nav.nearby
    local function add(parent, entry)
        parent:CreateButton(entry.label, function()
            if InCombatLockdown() then return end
            API.FindNearest(entry.key, entry.line, entry.label)
        end)
    end
    for _, entry in ipairs(P.Call(nearby, "MenuItems") or {}) do
        if entry.separator then
            root:CreateDivider()
        elseif entry.page or entry.weapons then
            local page = root:CreateButton(entry.label)
            for _, item in ipairs(entry.page or entry.weapons) do
                add(page, { label = item.label, key = item.key or entry.key, line = item.line })
            end
        else
            add(root, entry)
        end
    end
end

local function StepSkipAction(s, step)
    if s.state ~= "ready" or (step ~= nil and step ~= s.rawCurrent) then return end
    return {
        provider = "polestar",
        action = "skip_step",
        guide = s.id,
        epoch = s.epoch,
        tab = s.activeTab,
        current = s.rawCurrent,
        step = s.rawCurrent,
        label = "Skip Entire Step",
        detail = "Skips every remaining goal in this Polestar step."
    }
end

-- Native menu items are built only when opened. Resolve the same choice
-- again on click because guide progress and Free mode can change underneath it.
local function CurrentMenuOwner(s)
    if InCombatLockdown() then return end
    local r = API.GetRuntime()
    local e = r and r.Engine
    local guide = P.Call(e, "GetGuide")
    local _, tab = P.Call(e, "GetTabs")
    local current = P.Call(e, "GetStepIndex")
    if not P.Accessible(guide) or not P.Accessible(tab) or not P.Accessible(current) then return end
    guide = P.Table(guide)
    if guide and not P.Accessible(guide.id) then return end
    if e and (guide and guide.id) == s.id and tab == s.activeTab and API.GetSnapshot().epoch == s.epoch
        and (current or 0) == s.rawCurrent then
        return r
    end
end

local function AddNativeChoices(root, resolve, alreadyShown)
    for _, entry in ipairs(P.Table(resolve()) or {}) do
        local label = P.Table(entry) and P.Public(entry.text)
        if type(label) == "string" and label ~= alreadyShown and P.Accessible(entry.disabled) and not entry.disabled and type(P.Public(entry.onClick)) == "function" then
            root:CreateButton(label, function()
                for _, live in ipairs(P.Table(resolve()) or {}) do
                    if P.Table(live) and P.Public(live.text) == label and P.Accessible(live.disabled) and not live.disabled and type(P.Public(live.onClick)) == "function" then
                        return live
                            .onClick()
                    end
                end
            end)
        end
    end
end

local RESUME_DETAIL =
"This can clear manual check-offs and skips from your last quest progress onward. Completed quests stay completed."

local function ResumeEarlierLabel(s)
    if s.state ~= "complete" or not s.resumeEarlier then return end
    local r = API.GetRuntime()
    return (r and r.L and r.L["Resume earlier steps"]) or "Resume earlier steps"
end

local function ResumeEarlier(s)
    local r = CurrentMenuOwner(s)
    if r and P.Call(r.Engine, "EndedOpen") == true then P.Call(r.Engine, "ResetProgress") end
end

local function CompletionChoice(s)
    if s.state ~= "complete" then return end
    local r = CurrentMenuOwner(s)
    if not r then return end
    local e, L = r.Engine, r.L or {}
    local blocked = P.Call(e, "SkippedOut")
    if blocked then
        local fix = blocked.reward and blocked.reward.fix
        if fix and fix.kind == "unskip" and r.UI and type(r.UI.UnskipLeftOut) == "function" then
            return L["Unskip it"] or "Unskip it", function() r.UI.UnskipLeftOut(fix) end,
                table.concat({ fix.guide or "", fix.step or "", fix.goal or "", fix.quest or "" }, ":")
        elseif blocked.step and type(e.Unskip) == "function" then
            return L["Undo the skip"] or "Undo the skip", function() e.Unskip(blocked.step) end, blocked.step
        end
        return
    end
    if P.Call(r.Free, "IsGuide", s.id) and type(r.Free.Stop) == "function" then
        return L["Turn off Free mode"] or "Turn off Free mode", r.Free.Stop, s.id
    end
    local from = P.Call(e, "PendingRouteChoice")
    if from and from == s.id and r.UI and type(r.UI.ShowRouteChoice) == "function" then
        return L["Choose your path"] or "Choose your path", function() r.UI.ShowRouteChoice(from) end, from
    end
    local guide = P.Call(e, "GetGuide")
    local lookup = guide and guide.lookup
    local dungeons = r.UI and r.UI.DungeonsSection
    if lookup and lookup.kind == "pickup" and dungeons and type(dungeons.HandIn) == "function" then
        local plan = P.Call(r.Dungeons, "HandinPlan", lookup.id)
        if plan and (#plan.hand + #plan.unfinished + #plan.inside + #plan.unplaced > 0) then
            return L["Hand in the quests"] or "Hand in the quests", function() dungeons.HandIn(lookup.id) end, lookup.id
        end
    end
    local nextID = P.Call(e, "NextGuide", s.id)
    local nextGuide = nextID and P.Call(r.Guides, "Get", nextID)
    if nextGuide and type(e.StartNext) == "function" then
        return "Start " .. (nextGuide.title or nextID), function() e.StartNext(s.id) end, nextID
    end
end

local function Menu(anchor, titleOnly, step)
    if not MenuUtil or not MenuUtil.CreateContextMenu then return Run("chooser") end
    local s = API.GetSnapshot()
    NS.Internal.Menus.CreateContextMenu(anchor or module or UIParent, function(_, root)
        root:CreateTitle("Polestar")
        if not titleOnly and Common.QuestDetails then Common.QuestDetails.AddMenu(root, anchor) end
        root:CreateButton("Make Polestar Active", function() Run("active") end)
        if not titleOnly then
            root:CreateButton("Route Selected Goal", function()
                local r = API.GetRuntime()
                local wp = r and P.Call(r.Engine, "GetWaypoint")
                if wp then API.Action("route", API.GetSnapshot().id, wp.stepIndex, wp.goalIndex) end
            end)
            local skip = StepSkipAction(s, step)
            if skip then Common.Actions.AddRowMenuEntry(root, skip) end
            root:CreateButton("Recheck Guide", function() Run("recheck") end)
            root:CreateButton("Open Polestar Settings", function() Run("settings") end)
            local nearest = root:CreateButton("Find Nearest", function() return MenuResponse.Open end)
            Nearest(nearest)
            root:CreateDivider()
        end
        local completionLabel
        if s.state == "complete" then
            local resume = ResumeEarlierLabel(s)
            if resume then
                local item = root:CreateButton(resume, function() ResumeEarlier(s) end)
                if item.SetTooltip then
                    item:SetTooltip(function(tooltip) tooltip:AddLine(RESUME_DETAIL, 1, 1, 1, true) end)
                end
            end
            local label, _, id = CompletionChoice(s)
            completionLabel = label
            if label then
                root:CreateButton(label, function()
                    local now, run, key = CompletionChoice(s)
                    if run and now == label and key == id then run() end
                end)
            end
        end
        AddNativeChoices(root, function()
            local r = CurrentMenuOwner(s)
            return r and P.Call(r.GroupFinder, "MenuItems")
        end)
        AddNativeChoices(root, function()
            local r = CurrentMenuOwner(s)
            if not r or not r.UI or type(r.UI.ShowQuestRoom) ~= "function" or P.Call(r, "LiteMode") == true then return end
            local quests = P.Table(P.Call(r.RoutePlan, "Unneeded", true))
            if quests and #quests > 0 then
                return { { text = "Clean up quest log", onClick = function() r.UI.ShowQuestRoom() end } }
            end
        end)
        AddNativeChoices(root, function()
            local r = CurrentMenuOwner(s)
            return r and P.Call(r.Free, "MenuItems")
        end, completionLabel)
        AddNativeChoices(root, function()
            local r = CurrentMenuOwner(s)
            local item = r and P.Call(r.UI and r.UI.AuctionBuys, "ShoppingMenuItem")
            return item and { item }
        end)
        Guides(root)
    end)
end

-- ============================================================
-- Tracker rows and layout
-- ============================================================

local function WireLine(line, row, snapshot)
    local tips = row.tips
    Render.WireTipTooltip(line, row.tooltipTitle or row.text, tips, row.tooltipKind, row.tooltipID, nil, row)
    if row.interaction and Common.Actions then
        local more = row.interaction.action == "level_return" and function(anchor) Menu(anchor) end or nil
        Common.Actions.BindRowAction(line, row.interaction, more)
        return
    end
    line:SetScript("OnMouseUp", nil)
    line:EnableMouse(row.hereSerial ~= nil or row.goalIndex ~= nil and row.stepIndex ~= nil
        or row.tooltipID ~= nil or row.hoverTips ~= nil or row.resolveHover ~= nil or type(tips) == "table" and #tips > 0)
    if not row.hereSerial and (not row.goalIndex or not row.stepIndex) then
        if Common.QuestDetails then Common.QuestDetails.WireRow(line) end
        return
    end
    local guide, step, goal, epoch = snapshot.id, row.stepIndex, row.goalIndex, snapshot.epoch
    local function route()
        if row.hereSerial then return API.Action("here", guide, snapshot.rawCurrent, row.hereSerial, epoch) end
        return API.Action("route", guide, step, goal, epoch)
    end
    local function openMenu(anchor)
        if not MenuUtil then return end
        NS.Internal.Menus.CreateContextMenu(anchor, function(_, root)
            if Common.QuestDetails then Common.QuestDetails.AddMenu(root, anchor) end
            if not row.skippedQuest then
                if row.hereSerial then
                    root:CreateButton("Route This Goal", route)
                    root:CreateButton("Not now", function()
                        if CurrentMenuOwner(snapshot) then
                            API.Action("dismiss_here", guide, snapshot.rawCurrent, row.hereSerial, epoch)
                        end
                    end)
                    local skip = API.GetQuestSkipAction(snapshot, row)
                    if skip then Common.Actions.AddRowMenuEntry(root, skip, anchor) end
                    return
                end
                if not row.wayChoice then root:CreateButton("Route This Goal", route) end
                local cycle = API.GetCycleAction(snapshot, row)
                if cycle then Common.Actions.AddRowMenuEntry(root, cycle, anchor) end
                if row.wayChoice then
                    root:CreateButton(row.wayChoice == "picked" and "Clear choice" or "Choose this way", function()
                        if CurrentMenuOwner(snapshot) then API.Action("way", guide, step, goal, epoch, row.wayChoice) end
                    end)
                elseif row.tickable then
                    root:CreateButton(row.ticked and "Undo Manual Checkoff" or "Mark Goal Complete",
                        function() API.Action("toggle", guide, step, goal, epoch) end)
                end
            end
            if row.questID then
                local function liveQuest()
                    local r = CurrentMenuOwner(snapshot)
                    local view = r and P.SafeView(P.Call(r.Engine, "GetStepView", step, true))
                    local entry = view and view.goals and P.SafeGoal(view.goals[goal])
                    if entry and entry.quest == row.questID then return r, entry end
                end
                AddNativeChoices(root, function()
                    local r = liveQuest()
                    return r and P.Call(r.Free, "RowItems", row.questID)
                end)
                AddNativeChoices(root, function()
                    local r, entry = liveQuest()
                    local finder = r and r.GroupFinder
                    local questID = row.questID
                    local inInstance = IsInInstance and IsInInstance()
                    local ready = r and P.Call(r.Compat, "IsQuestReadyForTurnIn", questID)
                    local taxi = r and P.Call(r.Compat, "IsOnTaxi")
                    if not r or not entry or not finder or type(finder.FindFor) ~= "function"
                        or P.Public(P.Call(finder, "RowWanted", entry)) ~= true
                        or (entry.t ~= "accept" and P.Public(P.Call(finder, "QuestMenuWanted", questID)) ~= true)
                        or not P.Accessible(ready) or ready or not P.Accessible(taxi) or taxi
                        or not P.Accessible(inInstance) or IsInInstance and inInstance ~= false then
                        return
                    end
                    local label = "Find players on this quest"
                    return { { text = r.L and r.L[label] or label, onClick = function() finder.FindFor(questID) end } }
                end)
            end
            local skip = API.GetQuestSkipAction(snapshot, row)
            if skip then Common.Actions.AddRowMenuEntry(root, skip, anchor) end
        end)
    end
    Common.Actions.BindRowMenu(line, openMenu, not row.skippedQuest and not row.wayChoice and route or nil)
end

NS.OpenPolestarViewerMenu = Menu

local function Progress(s)
    if not s.id then return end
    local lines = {}
    if s.current > 0 and s.total > 0 then
        lines[#lines + 1] = string.format("Step %d of %d", s.current, s.total)
    end
    local percent = 0
    if s.count and s.count > 0 then
        local done = s.done or 0
        percent = done * 100 / s.count
        lines[#lines + 1] = string.format("%d of %d steps done", done, s.count)
        lines[#lines + 1] = "Progress includes skipped steps and steps completed out of order."
    end
    return percent, { title = "Guide progress", lines = lines }
end

local function Layout(self)
    if API.RefreshDeferredPresentation then API.RefreshDeferredPresentation() end
    local s = API.GetSnapshot()
    Controls.SetModuleHeader(self, "polestar", "Polestar")
    local percent, details = Progress(s)
    Controls.Update(self, s.current, s.total, percent, s, details)
    if s.state ~= "ready" then
        local block = self:GetBlock("AwpPolestarStatus")
        if not block then
            self.hasContents = false; return
        end
        Controls.SetBlockHeaderText(block, s.state == "loading" and "Polestar (loading guide...)"
            or s.state == "complete" and "Polestar (guide complete)" or "Polestar (no guide selected)")
        Controls.SetStepCheckbox(block, block.HeaderText, nil)
        local resume = ResumeEarlierLabel(s)
        local label, _, choiceID = CompletionChoice(s)
        local line = Render.AddObjective(block, 1,
            { text = resume or label or "Click here to select a guide.", kind = "goal", action = "note", fullHeight = true })
        if line then
            Render.WireTipTooltip(line, resume, resume and { { text = RESUME_DETAIL, kind = "tip" } })
            local function selectCompletion()
                if resume then return ResumeEarlier(s) end
                if not label then return Run("chooser") end
                local now, action, id = CompletionChoice(s)
                if action and now == label and id == choiceID then action() end
            end
            Common.Actions.BindRowMenu(line, function(anchor) Menu(anchor) end, selectCompletion)
        end
        block.height = math.max(block.height or 0, 42)
        self:LayoutBlock(block); self.hasContents = true; return
    end
    local settings = Settings()
    for ordinal, step in ipairs(s.steps) do
        local block = self:GetBlock("AwpPolestarStep" .. ordinal)
        if block then
            block.parentModule = self
            block._awpOwnerStepIndex = step.index
            block._awpPolestarStep = not step.sticky and step.index or false
            Controls.SetBlockHeaderText(block, step.section == "nearby" and "While you're here"
                or step.sticky and ("Along the way: " .. (step.title or s.title or "Goals")) or s.title,
                step.section ~= "nearby" and not step.sticky)
            local skip = StepSkipAction(s, block._awpPolestarStep)
            Controls.SetStepCheckbox(block, block.HeaderText, skip and {
                checked = false,
                tooltip = skip.label,
                detail = skip.detail,
                onClick = function()
                    local ok, reason = Common.Actions.RunRowAction(skip)
                    if not ok and reason and NS.Msg then NS.Msg(reason) end
                end,
            } or nil)
            local rows = Render.SectionRows(block, step.rows, settings, step.title or s.title)
            for i, row in ipairs(rows) do
                local line = Render.AddObjective(block, i, row)
                if line then WireLine(line, row, s) end
            end
            Render.EnsureBlockHeight(block, #rows > 0 and 28 or 22)
            self:LayoutBlock(block)
        end
    end
    self.hasContents = true
end

-- ============================================================
-- Tracker module lifecycle
-- ============================================================

local function CreateModule()
    if module then return module end
    module = Common.ModuleFactory.Create({
        host = Host,
        providerKey = "polestar",
        name = "AwpPolestarTrackerModule",
        headerText = "Polestar",
        uiOrder = 2.3
    })
    if not module then return end
    Controls.Create(module, {
        settingsTooltip = "Polestar menu",
        menuTooltip = "Polestar guides and actions",
        previousTooltip = "Preview previous step",
        nextTooltip = "Preview next step",
        onSettings = OpenNativeMenu,
        onMenu = function(anchor) Menu(anchor) end,
        onPrevious = function() Run("previous") end,
        onNext = function() Run("next") end
    })
    function module:LayoutContents() Layout(self) end

    if module.HookScript then
        module:HookScript("OnShow", function()
            if API.RefreshDeferredPresentation then API.RefreshDeferredPresentation() end
        end)
    end

    function module:OnBlockHeaderClick(block, button)
        Menu(block, button == "LeftButton", block._awpPolestarStep or false)
    end

    if Common.HeaderStyle then
        Common.HeaderStyle.CaptureBaseline(module); Common.HeaderStyle.Refresh(module)
    end
    return module
end
local controller = Common.CreateViewerController({
    providerKey = "polestar",
    host = Host,
    createModule = CreateModule,
    isEnabled = function() return Settings().enabled and NS.IsPolestarLoaded() end
})

local cloak = Common.CreateNativeFrameCloak({
    resolve = function()
        local frame = rawget(_G, "PolestarGuideFrame")
        return frame and { frame } or {}, Settings().hideNative and API.GetRuntime() ~= nil
    end
})
local function Apply()
    local s = Settings()
    if s.enabled and API.GetRuntime() then controller:Attach() else controller:Detach() end
    if API.RefreshDeferredPresentation then API.RefreshDeferredPresentation() end
    local frame = rawget(_G, "PolestarGuideFrame")
    cloak:Apply(frame and { frame } or {}, s.hideNative and API.GetRuntime() ~= nil)
    if module and Common.HeaderStyle then Common.HeaderStyle.Refresh(module) end
end

API.Subscribe(function(s, changed)
    if changed then
        Apply()
        controller:MarkDirty()
        local settings = NS.GetGuideTrackerViewerProviderSettings("polestar")
        if settings.chatOutputOnChange and s.id and (lastChatGuide ~= s.id or lastChatStep ~= s.rawCurrent) then
            lastChatGuide, lastChatStep = s.id, s.rawCurrent
            PrintChat(s)
        end
    end
end)
API.SubscribeProgress(function(s)
    if module and controller:IsAttached() then
        local percent, details = Progress(s)
        Controls.UpdateProgress(module, s.current, s.total, percent, details)
    end
end)
function API.IsViewerVisible()
    return controller:IsAttached() and module and module:IsVisible()
        and not (module.IsCollapsed and module:IsCollapsed())
end

NS.GetPolestarTrackerViewerStatus = function()
    return {
        enabled = Settings().enabled,
        attached = controller:IsAttached(),
        moduleCreated = module ~= nil,
        host = Host.GetHostID(),
        state = API.GetSnapshot().state,
        nativeHidden = cloak:IsApplied()
    }
end
local commandControls = {
    hasGuide = function()
        local s = API.GetSnapshot()
        return s.id ~= nil and s.state == "ready"
    end,
    next = function() return Run("next") end,
    prev = function() return Run("previous") end,
    skip = function() return Run("skip") end,
    complete = function() return Run("complete") end,
    active = function() return Run("active") end,
    route = function()
        local r = API.GetRuntime()
        local waypoint = r and P.Call(r.Engine, "GetWaypoint")
        return waypoint and API.Action("route", API.GetSnapshot().id, waypoint.stepIndex, waypoint.goalIndex) or false
    end,
    reload = function() return Run("recheck") end,
    picker = function() return Run("chooser") end,
    settings = function() return Run("settings") end,
    menu = function() return OpenNativeMenu(UIParent) end,
    guides = function()
        local s, out = API.GetSnapshot(), {}
        for _, tab in ipairs(s.tabs) do out[#out + 1] = { id = tab.id, label = tab.title, active = s.id == tab.id } end
        return out
    end,
    switch = function(entry) return API.SelectTab(entry.id) end,
    close = function(entry) return CloseGuide(entry.id) end,
    load = function(query)
        local r, catalog = API.GetRuntime(), {}
        if not r.Guides or type(r.Engine.OpenTab) ~= "function" then return false, "loader_unavailable" end
        for _, guide in ipairs(P.Call(r.Guides, "List") or {}) do
            catalog[#catalog + 1] = { id = guide.id, label = P.Text(guide.title or guide.name) or guide.id }
        end
        local id, reason = Common.Actions.ResolveGuide(query or "", catalog)
        if not id then return false, reason end
        local ok, result = pcall(r.Engine.OpenTab, id, true)
        if ok and type(result) == "number" then
            API.Activate(); return true
        end
        return false
    end,
    output = function(mode) return PrintChat(API.GetSnapshot(), mode) end,
    reset = function()
        NS.SetGuideTrackerViewerProviderSetting("polestar", "hideNative", false)
        NS.ApplyGuideTrackerViewerSettings("polestar")
        local r = API.GetRuntime()
        if type(r.Set) ~= "function" then return false, "window_reset_unavailable" end
        local ok, result = pcall(r.Set, "ui.pos", nil); return ok and result ~= false
    end,
}
NS.RegisterGuideTrackerViewerProvider("polestar",
    {
        displayName = "Polestar",
        controls = commandControls,
        moduleName = "AwpPolestarTrackerModule",
        applySettings = Apply,
        refresh = function() controller:MarkDirty() end,
        isAvailable = NS.IsPolestarLoaded,
        isAttached = function() return controller:IsAttached() end
    })
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_REGEN_ENABLED" }) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Polestar" then return end
    Apply()
end)
