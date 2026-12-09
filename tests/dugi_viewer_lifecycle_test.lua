local combat = false
_G.InCombatLockdown = function() return combat end
local function expect(value, message) if not value then error(message, 2) end end
local settings = { enabled = true }
local created = {}
local creations, registered = 0, false
local hooks, hookCounts = {}, {}
local controls
_G.DugisGuideViewer, _G.DugisGuideUser = nil, { CurrentQuestIndex = 1 }
_G.CurrentTitle = "Native Guide"
local tickers = {}
_G.C_Timer = {
    After = function(_, fn) fn() end,
    NewTicker = function(_, callback)
        local timer = { tick = callback, Cancel = function(self) self.cancelled = true end }
        tickers[#tickers + 1] = timer
        return timer
    end
}
_G.CreateFrame = function()
    created.watcher = {
        events = {},
        RegisterEvent = function(self, event) self.events[event] = true end,
        UnregisterEvent = function(self, event) self.events[event] = nil end,
        SetScript = function(self, _, fn) self.onEvent = fn end
    }
    return created.watcher
end
_G.hooksecurefunc = function(object, method, fn)
    hooks[object] = hooks[object] or {}; hooks[object][method] = fn
    hookCounts[method] = (hookCounts[method] or 0) + 1
end
local manager = { GetContainerForModule = function() return nil end }
local common = {
    Host = {
        IsBlizzardHost = function() return not AzerothWaypointNS.Internal.GuideTrackerViewer.Host.IsKTLoaded() end,
        GetHostID = function() return AzerothWaypointNS.Internal.GuideTrackerViewer.Host.IsKTLoaded() and "kaliel" or
            "blizzard" end,
        IsKTLoaded = function() return false end,
        GetManager = function() return manager end,
        GetTrackerFrame = function() return {} end,
        IsActuallyRegistered = function() return registered end,
        TryRegisterOnce = function()
            registered = true; return true
        end,
    },
    Render = {},
    Controls = { Create = function(_, value) controls = value end },
    ModuleFactory = {
        Create = function()
            creations = creations + 1
            created.frame = {
                Show = function(self) self.shown = true end,
                Hide = function(self)
                    self.shown = false; registered = false
                end,
                MarkDirty = function(self) self.dirty = (self.dirty or 0) + 1 end
            }
            return created.frame
        end
    },
}
_G.AzerothWaypointNS = {
    Internal = {
        GuideTrackerViewer = common,
        DugiPresentation = {
            GetRelevantIndices = function() return {} end,
            Invalidate = function() end,
            RetainViewerSteps = function() end,
            SetRouteOwner = function() end,
        }
    },
    GetGuideTrackerViewerSettings = function() return settings end,
    RegisterGuideTrackerViewerProvider = function(_, value) created.provider = value end,
}
assert(loadfile("integrations/guides/presentation.lua"))()
assert(loadfile("integrations/guides/viewer_controller.lua"))()
assert(loadfile("integrations/guides/viewer_chat.lua"))()
assert(loadfile("integrations/guides/viewer_actions.lua"))()
assert(loadfile("integrations/guides/viewer_quest_details.lua"))()
assert(loadfile("interface/menus.lua"))()
assert(loadfile("core/scheduling.lua"))()
assert(loadfile("integrations/guides/viewer_native.lua"))()
assert(loadfile("tests/guide_tabs_fixture.lua"))()
assert(loadfile("integrations/guides/dugi/tabs.lua"))()
assert(loadfile("integrations/guides/dugi/viewer.lua"))()
local watcher = assert(created.watcher, "Dugi event listener missing")
local provider = assert(created.provider, "Dugi Viewer missing")
watcher.onEvent(watcher, "PLAYER_LOGIN")
watcher.onEvent(watcher, "ADDON_LOADED", "OtherAddon")
expect(#tickers == 0, "Absent Dugi started a readiness timer")
expect(watcher.events.ADDON_LOADED and not watcher.events.QUEST_LOG_UPDATE, "Absent viewer subscribed to progress")
expect(creations == 0 and not provider.isAttached(), "Saved enablement created a module with Dugi missing")
_G.DugisGuideViewer = {}
watcher.onEvent(watcher, "ADDON_LOADED", "DugisGuideViewerZ")
watcher.onEvent(watcher, "PLAYER_ENTERING_WORLD")
expect(#tickers == 1, "Late Dugi initialization did not share its readiness timer")
local on = true
local dugi = {
    firstGuideLoaded = true,
    actions = { "N" },
    quests1L = { "Step" },
    GuideOn = function() return on end,
    GetQuestStepText = function() return "Step" end,
    GetLastUsedStepIndex = function() return 450 end,
    SetPercentComplete = function() end,
    UpdateIconStatus = function() end,
    Modules = { Guides = { percentComplete = 42 } }
}
_G.DugisGuideViewer = dugi
tickers[1].tick()
expect(tickers[1].cancelled and creations == 1, "Ready Dugi did not attach and cancel the retry")
expect(not watcher.events.ADDON_LOADED and watcher.events.QUEST_LOG_UPDATE, "Ready viewer missed progress events")
watcher.onEvent(watcher, "PLAYER_ENTERING_WORLD")
local frame = assert(created.frame, "Late Dugi readiness did not create the module")
expect(creations == 1 and frame.shown and provider.isAttached(), "Late Dugi readiness did not attach the Viewer")
expect(not hooks[dugi].DisplayViewTab and not hooks[dugi].SetAllPercents and not hooks[dugi].FindNextUnchecked,
    "Viewer wrapped a coroutine-backed parser/progress scan")
dugi.SetPercentComplete = function() end
hooks[dugi].UpdateIconStatus()
local count = hookCounts.SetPercentComplete
hooks[dugi].UpdateIconStatus()
expect(count == 2 and hookCounts.SetPercentComplete == count,
    "Module reload did not rebind progress observation exactly once")
on = false
hooks[dugi].UpdateIconStatus()
expect(not frame.shown and not provider.isAttached(), "Dugi Off mode left its Viewer visible")
on = true
hooks[dugi].UpdateIconStatus()
expect(frame.shown and provider.isAttached() and creations == 1,
    "Mode restoration duplicated or failed to restore the module")
print("Dugi missing-addon, late readiness, mode lifecycle and safe hook rebinding passed")

expect(type(provider.controls.tabState) == "function" and type(provider.controls.closeAll) == "function",
    "Dugi did not register the shared tab operations")

local rows, entries, block = {}, {}, {}
function frame:GetBlock() return block end

function common.Controls.SetStepCheckbox() end

function common.Render.EnsureBlockHeight() end

function common.Render.WireTipTooltip() end

function common.Render.AddObjective(owner, index, row)
    local line = { EnableMouse = function() end, SetScript = function(self, _, fn) self.click = fn end }
    rows[index] = line
    common.QuestDetails.BindRow(line, owner, row, "dugi")
    return line
end

_G.MenuUtil = {
    CreateContextMenu = function(_, build)
        entries = {}
        local root = { SetTag = function() end, CreateTitle = function() end }
        function root:CreateButton(label, callback)
            local entry = { click = callback }
            function entry:SetEnabled(enabled) self.enabled = enabled end

            entries[label] = entry
            return entry
        end

        build(nil, root)
    end
}
common.Tabs.AddMenu = function() end
local state, readCount, skipped, restored, moves = { "U", "U", "U" }, 0, nil, nil, 0
dugi.actions, dugi.qid = { "A", "K", "R" }, { 101, 202, 101 }
function dugi:GetQuestState(index)
    readCount = readCount + 1; return state[index]
end

function dugi:SkipQuest(index)
    skipped = index; state[index] = "X"
end

function dugi:UnSkipQuest(index)
    restored = index; state[index] = "U"
end

dugi.Modules.Guides.MoveToNextQuest = function()
    moves = moves + 1; DugisGuideUser.CurrentQuestIndex = 2
end
local presentation = AzerothWaypointNS.Internal.DugiPresentation
presentation.GetRelevantIndices = function() return { 1, 2, 3 } end
presentation.ResolveStep = function(_, index)
    return {
        ownerStepIndex = index,
        facts = { action = dugi.actions[index], questID = dugi.qid[index], state = state[index] },
        rows = { { kind = "goal", questID = dugi.qid[index] } }
    }
end
hooks[dugi].SetPercentComplete()
frame:LayoutContents()
frame:LayoutContents()
expect(readCount == 0, "Idle layout read native skip state")
rows[2]:click("RightButton")
expect(entries["Skip This Quest"].enabled and entries["Open Quest Details"].enabled == false,
    "An unaccepted quest could not be skipped")
local skip = entries["Skip This Quest"].click
combat = true; skip(); combat = false
expect(not skipped, "Dugi skip applied in combat")
dugi.qid[2] = 303; skip(); dugi.qid[2] = 202
expect(not skipped, "A reused index skipped a different quest")
rows[2]._awpMoreMenu(rows[2])
entries["Skip This Quest"].click()
expect(skipped == 2 and state[1] == "U" and moves == 0 and DugisGuideUser.CurrentQuestIndex == 1,
    "Controller skipped the active step instead of its quest row")
hooks[dugi].SetPercentComplete()
frame:LayoutContents()
rows[2]:click("RightButton")
entries["Restore This Quest"].click()
expect(restored == 2 and state[2] == "U", "Restore lost the skipped quest's index")
hooks[dugi].SetPercentComplete()
frame:LayoutContents()
rows[3]:click("RightButton")
expect(entries["Skip This Step"] and not entries["Skip This Quest"], "Dugi used the quest ID to label a standalone step")
entries["Skip This Step"].click()
expect(skipped == 3 and moves == 0, "Skipping a standalone step moved the active quest")
hooks[dugi].SetPercentComplete()
frame:LayoutContents()
rows[1]:click("RightButton")
entries["Skip This Quest"].click()
expect(skipped == 1 and moves == 1 and DugisGuideUser.CurrentQuestIndex == 2,
    "Dugi did not advance after its active step was skipped")
print("Dugi exact row skip and restore, combat, controller menu and native progression passed")
