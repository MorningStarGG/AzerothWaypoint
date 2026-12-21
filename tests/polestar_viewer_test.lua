local settings = { enabled = false, hideNative = false, ktHeaderStyle = {} }
local snapshot = {
    id = "forever/guide",
    title = "My guide",
    current = 5,
    rawCurrent = 7,
    epoch = 2,
    activeTab = 1,
    total = 20,
    done = 4,
    count = 20,
    state = "ready",
    tabs = {},
    steps = {
        {
            index = 7,
            rows = { {
                text = "Accept 'Journal'",
                goalIndex = 3,
                stepIndex = 7,
                tickable = true,
                status = "incomplete",
                kind = "goal",
                action = "accept"
            } }
        },
    }
}
local captured, actions = {}, {}
local factoryCount, attaches, dirty = 0, 0, 0
local Common = {}
local NS = { Internal = { GuideTrackerViewer = Common }, State = { routing = {} } }
local runtime = { Get = function() return false end }
_G.AzerothWaypointNS = NS
NS.IsWoWForever = function() return true end
_G.UIParent = {}
_G.InCombatLockdown = function() return false end
_G.StaticPopupDialogs = {}
_G.CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
NS.GetGuideTrackerViewerSettings = function(key)
    assert(key == "polestar"); return settings
end
NS.GetGuideTrackerViewerProviderSettings = NS.GetGuideTrackerViewerSettings
NS.IsRoutingEnabled = function() return true end
NS.GetActiveGuideProvider = function() return "dugi" end
NS.IsPolestarLoaded = function() return true end
NS.RegisterGuideTrackerViewerProvider = function(key, provider)
    assert(key == "polestar"); captured.provider = provider
end
NS.Internal.PolestarProvider = {
    GetRuntime = function() return runtime end,
    GetSnapshot = function() return snapshot end,
    GetRowActionState = function() return true end,
    GetCycleAction = function() end,
    RunRowAction = function(action)
        actions[#actions + 1] = action; return true
    end,
    GetQuestSkipAction = function(s, row)
        if row.questID then
            return {
                provider = "polestar",
                action = "skip_quest",
                label = row.skippedQuest and "Restore This Quest" or "Skip This Quest",
                current = s.rawCurrent,
                step = row.stepIndex,
                quest = row.questID,
                restore = row.skippedQuest
            }
        end
    end,
    Subscribe = function(fn) captured.listener = fn end,
    SubscribeProgress = function(fn) captured.progress = fn end,
    Action = function(...)
        actions[#actions + 1] = { ... }; return true
    end,
}
Common.Host = { GetHostID = function() return "ellesmere" end }
Common.CreateNativeFrameCloak = function() return { Apply = function() end, IsApplied = function() return false end } end
Common.ModuleFactory = {
    Create = function(config)
        assert(config.uiOrder == 2.3 and config.providerKey == "polestar")
        factoryCount = factoryCount + 1
        local f = { blocks = {} }
        function f:GetBlock(key)
            self.blocks[key] = self.blocks[key] or { HeaderText = {}, height = 0 }
            return self.blocks[key]
        end

        function f:LayoutBlock() end

        return f
    end
}
Common.Controls = {
    Create = function(f, config) f.buttons = config end,
    SetModuleHeader = function(_, key) assert(key == "polestar") end,
    Update = function(_, current, total, percent, _, details)
        assert(current == 5 and total == 20 and percent == 20)
        assert(details.lines[1] == "Step 5 of 20" and details.lines[2] == "4 of 20 steps done")
    end,
    UpdateProgress = function(_, current, total, percent, details)
        assert(current == 5 and total == 20 and percent == 25)
        assert(details.lines[2] == "5 of 20 steps done")
        captured.paintedProgress = true
    end,
    SetBlockHeaderText = function(block, text) block.text = text end,
    SetStepCheckbox = function(block, _, binding) block.checkbox = binding end,
}
assert(loadfile("integrations/guides/presentation.lua"))()
assert(loadfile("integrations/guides/source_runtime.lua"))()
assert(loadfile("integrations/guides/polestar/polestar_presentation.lua"))()
assert(loadfile("integrations/guides/viewer_render.lua"))()
Common.Render = {
    SectionRows = Common.Render.SectionRows,
    EnsureBlockHeight = function(block, minimum) block.height = block.height or minimum end,
    AddObjective = function(block, index, row)
        block.rows = block.rows or {}
        local line = { row = row, scripts = {} }
        function line:SetScript(event, callback) self.scripts[event] = callback end

        function line:EnableMouse(enabled) self.mouseEnabled = enabled end

        block.rows[index] = line; return line
    end,
    WireTipTooltip = function() end,
}
Common.CreateViewerController = function(config)
    local controller = {}
    function controller:Attach()
        attaches = attaches + 1; captured.module = config.createModule()
    end

    function controller:Detach() end

    function controller:MarkDirty() dirty = dirty + 1 end

    function controller:IsAttached() return captured.module ~= nil end

    return controller
end
assert(loadfile("integrations/guides/viewer_chat.lua"))()
assert(loadfile("integrations/guides/viewer_actions.lua"))()
assert(loadfile("interface/menus.lua"))()
assert(loadfile("interface/startup_notices.lua"))()
assert(loadfile("integrations/guides/polestar/viewer.lua"))()
local registered = assert(captured.provider, "Polestar Viewer missing")
registered.applySettings()
assert(factoryCount == 0, "Viewer enabled by default")
settings.enabled = true
registered.applySettings()
assert(factoryCount == 1, "Enabled Viewer not constructed")
local module = assert(captured.module, "Polestar did not attach its module")
local listener = assert(captured.listener, "Polestar did not subscribe to guide changes")
module:LayoutContents()
local block = module.blocks.AwpPolestarStep1
assert(block.text == "My guide" and block.checkbox and block.checkbox.tooltip == "Skip Entire Step",
    "Active step lost its skip checkbox")
assert(not block.rows[1].row.checkbox, "Competing per-goal checkbox introduced")
assert(block.rows[1].mouseEnabled, "Goal actions did not enable mouse input")
module.buttons.onNext()
assert(actions[1][1] == "next", "Next incorrectly completes or skips")
local a, d = attaches, dirty
snapshot.done = 5
captured.progress(snapshot)
assert(captured.paintedProgress and attaches == a and dirty == d, "Progress dirtied the Viewer")
snapshot.done = 4
listener(snapshot, false)
assert(attaches == a and dirty == d, "Unchanged update dirtied or reattached Viewer")
assert(NS.GetPolestarTrackerViewerStatus().host == "ellesmere")
local entries
_G.MenuUtil = {
    CreateContextMenu = function(_, generator)
        entries = {}
        local root = {}
        function root:CreateTitle() end

        function root:CreateDivider() end

        function root:SetEnabled() end

        function root:CreateRadio(label, _, callback)
            entries[label] = callback; return self
        end

        function root:CreateButton(label, callback)
            entries[label] = callback or true; return self
        end

        generator(nil, root)
    end
}
-- Shared buttons pass both the anchor and mouse button to callbacks.
module.buttons.onMenu(module, "LeftButton")
assert(type(entries["Make Polestar Active"]) == "function" and entries["Route Selected Goal"]
    and entries["Skip Entire Step"], "Header click was mistaken for the guide-only menu flag")
entries["Make Polestar Active"]()
assert(actions[#actions][1] == "active", "Make Active did not reach the provider action")
module:OnBlockHeaderClick(block, "LeftButton")
assert(entries["Make Polestar Active"] and entries["Open New Guide..."] and not entries["Skip Entire Step"],
    "Guide-title menu omitted Make Active or lost its guide-only layout")
module:OnBlockHeaderClick(block, "RightButton")
assert(entries["Make Polestar Active"] and entries["Skip Entire Step"], "Right-click actions menu was incomplete")
entries["Skip Entire Step"]()
local headerAction = actions[#actions]
assert(headerAction.action == "skip_step" and headerAction.step == 7 and headerAction.epoch == 2,
    "Header used display numbering or lost the epoch")
block.checkbox.onClick()
local checkboxAction = actions[#actions]
assert(checkboxAction ~= headerAction and checkboxAction.action == headerAction.action
    and checkboxAction.guide == headerAction.guide and checkboxAction.step == headerAction.step
    and checkboxAction.tab == headerAction.tab and checkboxAction.epoch == headerAction.epoch,
    "Checkbox did not dispatch the same scoped skip as the header menu")
-- The cog uses the actual native handler, anchored to the AWP button. Native
-- menu state/toggling stays native even when its guide window is cloaked.
local anchor, owner, open, renders = {}, nil, false, 0
local shown = true
local guide = {
    frame = { IsShown = function() return shown end },
    Render = function() renders = renders + 1 end
}
local nativeClick = function(button)
    assert(button == anchor, "Native menu anchored to the hidden guide window")
    owner, open = button, not open
end
guide.menuButton = {
    GetScript = function(_, event)
        assert(event == "OnClick"); return nativeClick
    end
}
runtime.UI = { GuideFrame = guide }
a = #actions
assert(module.buttons.onSettings(anchor) and owner == anchor and open and renders == 0, "Cog did not open native menu")
module.buttons.onSettings(anchor)
assert(not open and renders == 0 and #actions == a, "Cog lost native toggle behavior or opened options instead")
shown = false
module.buttons.onSettings(anchor)
assert(open and renders == 1 and not shown and #actions == a,
    "Closed native window was shown or its menu used stale step data")
guide.menuButton.GetScript = function() return function() error("native menu unavailable") end end
module.buttons.onSettings(anchor)
assert(actions[#actions][1] == "settings", "Native menu failure did not preserve access to settings")
guide.menuButton = nil
module.buttons.onSettings(anchor)
assert(actions[#actions][1] == "settings", "Late native initialization left the cog unusable")
guide.menuButton = { GetScript = function() return nativeClick end }
module.buttons.onSettings(anchor)
assert(not open, "Late-ready native menu was not detected")
print("Polestar shared Viewer lifecycle and controls passed")

-- Menu and command closures share live identity resolution, not a stale index.
local tabs = { { guideId = "first" }, { guideId = "second" }, { guideId = "third" } }
runtime.Engine = { GetTabs = function() return tabs end, CloseTab = function(index) table.remove(tabs, index) end }
NS.Internal.PolestarPresentation.Call = function(object, key, ...)
    if object and object[key] then return object[key](...) end
end
NS.Internal.PolestarProvider.Schedule = function() end
snapshot.tabs = { { id = "first", title = "First" }, { id = "second", title = "Second" }, { id = "third", title = "Third" } }
module:OnBlockHeaderClick(block, "LeftButton")
local closeFromMenu = entries.Second
assert(type(closeFromMenu) == "function")
assert(registered.controls.close({ id = "first" }) == true)
closeFromMenu()
assert(#tabs == 1 and tabs[1].guideId == "third", "Menu closed stale tab index after command close")
assert(registered.controls.close({ id = "second" }) == false, "Repeated close claimed success")
assert(registered.controls.close({ id = "third" }) == true and #tabs == 0)
print("Polestar actual command/menu close parity and stale identity rejection passed")

-- The recommendation changes only the explicit follower preference.
_G.AzerothWaypointCharDB = {}
local changed = {}
PolestarDB = { settings = {} }
runtime.Set = function(key, value) changed[key] = value end
runtime.Get = function(key) return changed[key] or key == "nav.arrow" end
NS.IsAddonInstalled = function() return false end
dofile("interface/overlap_review.lua")
dofile("interface/overlap_sources.lua")
local review = NS.Internal.OverlapReview
local polestar
for _, row in ipairs(review.Rows()) do if row.source.id == "polestar" then polestar = row end end
assert(polestar and polestar.active and not next(changed))
polestar.choice = "native"
assert(review.Apply({ polestar }))
assert(changed["nav.arrowToFollower"] == true and changed["nav.arrow"] == nil and changed["nav.useTomTomArrow"] == nil)
print("Polestar arrow recommendation preserves native arrow preferences")

-- Hover metadata is separate from authored tips and never acquires the
-- original goal's route/checkoff action on a heading or supporting line.
Common.Render.WireTipTooltip = function(line, title, tips, _, _, _, row)
    line.hoverTitle, line.hoverTips = title, tips or row and row.hoverTips
end
local tab, raw, opened, enabled = 1, 7, 0, true
runtime.Engine = {
    GetGuide = function() return { id = snapshot.id } end,
    GetTabs = function() return {}, tab end,
    GetStepIndex = function() return raw end,
    GetStepView = function() return { goals = { [3] = { quest = 31, t = "kill" } } } end
}
snapshot.steps = { {
    index = 7,
    rows = {
        { text = "Lorekeeper",               role = "heading", kind = "tip" },
        { text = "Accept quest",             kind = "goal",    stepIndex = 7, goalIndex = 3, questID = 31, hoverTips = { { text = "from Lorekeeper" } } },
        { text = "Bring the required items", role = "support", kind = "tip" },
    }
}, {
    index = 7,
    sticky = true,
    section = "nearby",
    rows = {
        { text = "Turn in a nearby quest", kind = "goal", stepIndex = -2, goalIndex = 45, questID = 45, hereSerial = 26 },
    }
} }
module:LayoutContents()
block = module.blocks.AwpPolestarStep1
assert(block._awpOwnerStepIndex == 7 and not block.rows[1].mouseEnabled and not block.rows[3].mouseEnabled)
module:OnBlockHeaderClick(module.blocks.AwpPolestarStep2, "RightButton")
assert(not entries["Skip Entire Step"] and not module.blocks.AwpPolestarStep2.checkbox,
    "Nearby header could skip the active step")
local nearbyLine = module.blocks.AwpPolestarStep2.rows[1]
nearbyLine.scripts.OnMouseUp(nearbyLine, "LeftButton")
assert(actions[#actions][1] == "here" and actions[#actions][3] == 7 and actions[#actions][4] == 26)
nearbyLine.scripts.OnMouseUp(nearbyLine, "RightButton")
entries["Route This Goal"]()
assert(actions[#actions][1] == "here" and actions[#actions][4] == 26)
nearbyLine._awpMoreMenu(nearbyLine)
entries["Not now"]()
assert(actions[#actions][1] == "dismiss_here" and actions[#actions][4] == 26)
assert(block.rows[2].hoverTips == snapshot.steps[1].rows[2].hoverTips and block.rows[2].mouseEnabled)
block.rows[2].scripts.OnMouseUp(block.rows[2], "LeftButton")
assert(actions[#actions][1] == "route" and actions[#actions][3] == 7 and actions[#actions][4] == 3)
local line = block.rows[2]
line.scripts.OnMouseUp(line, "RightButton")
assert(entries["Skip This Quest"] and not entries["Skip Entire Step"], "Quest menu included an entire step skip")
local skip = entries["Skip This Quest"]
line._awpMoreMenu(line)
entries["Skip This Quest"]()
assert(actions[#actions].action == "skip_quest" and actions[#actions].quest == 31,
    "Controller More Actions lost the quest identity")
line._awpMoreMenu = nil
local count = #actions
skip()
assert(#actions == count, "A recycled row's menu skipped a quest")
snapshot.steps[1].rows = {
    { text = "Kolkar Crag", kind = "tip", role = "heading", hoverTips = { { text = "Travel note" } } },
    {
        text = "Escort (skipped)",
        kind = "goal",
        skippedQuest = true,
        questID = 31,
        stepIndex = 7,
        goalIndex = 3,
        status = "skipped",
        hideActions = true,
        tickable = true
    },
}
module:LayoutContents()
assert(block.rows[1].mouseEnabled and block.rows[1].hoverTips[1].text == "Travel note"
    and not block.rows[1].scripts.OnMouseUp, "The folded heading could not show notes or acquired an action")
line = block.rows[2]
line.scripts.OnMouseUp(line, "LeftButton")
assert(#actions == count, "Selecting a skipped quest issued a route")
line.scripts.OnMouseUp(line, "RightButton")
assert(entries["Restore This Quest"] and not entries["Route This Goal"] and not entries["Mark Goal Complete"],
    "The skipped quest did not offer a restore-only action")
line._awpMoreMenu(line)
entries["Restore This Quest"]()
assert(actions[#actions].restore and actions[#actions].quest == 31, "Controller lost restore after compaction")
-- Native choices can change between opening the tracker menu and pressing
-- a button. Recheck the live tab, guide, step and native option at dispatch.
local logged, ready, taxi, instance = true, false, false, false
runtime.Compat = {
    IsQuestReadyForTurnIn = function(q)
        assert(q == 31); return ready
    end,
    IsOnTaxi = function() return taxi end,
}
IsInInstance = function() return instance end
runtime.GroupFinder = {
    MenuItems = function() return enabled and { { text = "Group Finder", onClick = function() opened = opened + 1 end } } end,
    RowWanted = function(g) return enabled and g and g.t == "kill" end,
    QuestMenuWanted = function(q)
        assert(q == 31); return logged
    end,
    FindFor = function(q)
        assert(q == 31); opened = opened + 1
    end
}
module.buttons.onMenu(module, "LeftButton")
local picker = assert(entries["Group Finder"])
tab = 2; picker(); assert(opened == 0)
tab, enabled = 1, false; picker(); assert(opened == 0)
enabled = true; picker(); assert(opened == 1)
snapshot.steps[1].rows = { { text = "Kill mobs", kind = "goal", goalIndex = 3, stepIndex = 7, questID = 31 } }
module:LayoutContents()
line = block.rows[1]; line._awpMoreMenu(line)
local findGroup = assert(entries["Find players on this quest"])
raw = 8; findGroup(); assert(opened == 1)
raw = 7; findGroup(); assert(opened == 2)
local function unavailable()
    findGroup()
    assert(opened == 2, "Old menu started an unavailable Group Finder search")
    line._awpMoreMenu(line)
    assert(not entries["Find players on this quest"], "Menu offered an unavailable Group Finder search")
end
logged = false; unavailable()
logged, ready = true, true; unavailable()
ready, taxi = false, true; unavailable()
taxi, instance = false, true; unavailable()
module.buttons.onMenu(module, "LeftButton")
assert(entries["Group Finder"], "Group Finder panel disappeared while searching was paused")
instance = false
local viewedStep
runtime.Engine.GetStepView = function(step)
    viewedStep = step
    return { goals = { [3] = { quest = 31, t = "kill" } } }
end
snapshot.steps[1].rows[1].stepIndex = 8
module:LayoutContents()
line = block.rows[1]; line._awpMoreMenu(line)
assert(entries["Find players on this quest"] and viewedStep == 8, "An open preview quest lost its explicit search")
entries["Find players on this quest"]()
assert(opened == 3 and viewedStep == 8)
local lite = false
runtime.GroupFinder.RowWanted = function(g) return not lite and g.t == "accept" and g.escort end
runtime.Engine.GetStepView = function()
    return { goals = { [3] = { quest = 31, t = "accept", escort = true } } }
end
logged = false
line.scripts.OnMouseUp(line, "RightButton")
local escort = assert(entries["Find players on this quest"], "An unaccepted escort lost native Group Finder eligibility")
escort()
assert(opened == 4)
lite = true
escort()
line._awpMoreMenu(line)
assert(opened == 4 and not entries["Find players on this quest"], "Lite mode allowed an old Group Finder action")
local cleanup, candidates = 0, { { quest = 42 } }
runtime.RoutePlan = {
    Unneeded = function(noFromGuide)
        assert(noFromGuide == true); return candidates
    end
}
runtime.UI = runtime.UI or {}
runtime.UI.ShowQuestRoom = function() cleanup = cleanup + 1 end
module.buttons.onMenu(module, "LeftButton")
local clean = assert(entries["Clean up quest log"])
candidates = {}; clean(); assert(cleanup == 0)
candidates = { { quest = 42 } }; clean(); assert(cleanup == 1)
tab = 2; clean(); assert(cleanup == 1, "Stale cleanup menu opened for another tab")
tab = 1
do
    local ended, combat, resumed, started = true, false, 0, 0
    snapshot.state, snapshot.rawCurrent, snapshot.resumeEarlier = "complete", 0, true
    raw = 0
    InCombatLockdown = function() return combat end
    runtime.Engine.EndedOpen = function() return ended end
    runtime.Engine.ResetProgress = function(...)
        assert(select("#", ...) == 0, "Resume unexpectedly reset all guide progress")
        resumed = resumed + 1
    end
    runtime.Engine.NextGuide = function() return "next" end
    runtime.Guides = { Get = function() return { title = "Next Guide" } end }
    runtime.Engine.StartNext = function(id)
        assert(id == snapshot.id); started = started + 1
    end
    module:LayoutContents()
    local status = module.blocks.AwpPolestarStatus.rows[1]
    assert(status.row.text == "Resume earlier steps" and status.hoverTips[1].text:find("manual check%-offs"),
        "The completion row did not explain what can be reset")
    status.scripts.OnMouseUp(status, "RightButton")
    local resume = assert(entries["Resume earlier steps"])
    local nextGuide = assert(entries["Start Next Guide"])
    local selectRow = function() status.scripts.OnMouseUp(status, "LeftButton") end
    tab = 2; resume(); selectRow(); nextGuide()
    tab, combat = 1, true; resume(); selectRow()
    module:LayoutContents()
    assert(module.blocks.AwpPolestarStatus.rows[1].row.text == "Resume earlier steps",
        "A combat layout hid the completion action after combat")
    combat, ended = false, false; resume(); selectRow()
    assert(resumed == 0 and started == 0, "A stale or combat click changed guide progress")
    ended = true; resume(); selectRow(); nextGuide()
    assert(resumed == 2 and started == 1, "A valid completion action did not call Polestar")
    ended, snapshot.resumeEarlier = false, false
    module:LayoutContents()
    assert(module.blocks.AwpPolestarStatus.rows[1].row.text == "Start Next Guide")
end
print("Polestar grouped viewer hover, exact goal click ownership and native menu choices passed")
