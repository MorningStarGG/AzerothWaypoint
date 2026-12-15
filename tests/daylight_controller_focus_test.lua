local native = dofile("tests/guide_parity/native_function.lua")
local path = dofile("tests/native_path.lua")
local f = dofile("tests/controller_fixture.lua")
local NS, Pad, Frame = f.NS, f.Pad, f.FrameMethods
local Common = NS.Internal.GuideTrackerViewer
local nav, manager = SmartNavigation, GamepadMode.FrameControlsManager

function Frame:UnlockHighlight() end

assert(loadfile("interface/framework/panels.lua"))()
assert(loadfile("interface/controller/modal.lua"))()
assert(loadfile("integrations/guides/viewer_custom_host.lua"))()
assert(loadfile("integrations/guides/viewer_daylight.lua"))()

local holder = CreateFrame("Frame", "DaylightUIQuestTracker", UIParent)
local view = CreateFrame("ScrollFrame", nil, holder)
local content = CreateFrame("Frame", nil, view)
view:SetScrollChild(content)
local quest = CreateFrame("Button", nil, content)
local item = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
local tracker = { built = true, holder = holder, view = view, content = content, frames = { quest = quest } }
function tracker.Wanted() return true end

function tracker.SetHeight(height) tracker.contentHeight = height end

function tracker.PinnedHeight() return 0 end

function tracker.RefreshEdges() end

function tracker.PlaceControls() end

local ns = {
    Tracker = tracker,
    Items = { buttons = { [10] = item } },
    Layout = { Build = function() return {}, 300 end },
    Animate = { State = function() end, place = function() end },
    Scroll = { offset = 0, Move = function() end },
}
function tracker.Queue() tracker.SetHeight(select(2, ns.Layout.Build({}, { width = 240 }))) end

f.module = { enabled = true, ns = ns, db = { maxHeight = 400 } }

-- Execute the installed tracker setup and handoff against a simulated gamepad manager.
local gameTracker = CreateFrame("Frame", nil, UIParent)
local forgotten
local daylightPad = {
    Follow = function() end,
    Forget = function(frame) forgotten = frame end,
}
local padInput = assert(io.open(path("forever", "DaylightUI/Pad.lua"), "r"))
local padSource = padInput:read("*a"); padInput:close()
local managerStart = assert(padSource:find("local function manager()", 1, true))
local featuresEnd = assert(padSource:find("\nend", assert(padSource:find("function Pad.Features()", managerStart, true)),
true))
local padSetup = assert(loadstring(padSource:sub(managerStart, featuresEnd + 3)))
setfenv(padSetup, setmetatable({ Pad = daylightPad }, { __index = _G }))()
function daylightPad.FocusManual(frame)
    manager:FrameShown(frame)
    daylightPad.focused = frame
    daylightPad.hints = CreateFrame("Frame", nil, UIParent)
    daylightPad.hints.owner = frame
    nav:SetTargetButtonForFrame(frame, frame.padFirst())
    return true
end

DaylightUI.Pad, DaylightUI.L = daylightPad, { ["Use item"] = "Use item" }
local input = assert(io.open(path("forever", "DaylightUI_Quests/Tracker.lua"), "r"))
local source = input:read("*a"); input:close()
local first = assert(source:find("local padHandoffPending", 1, true))
local last = assert(source:find("function Tracker.Follow()", first, true))
local setup = assert(loadstring(source:sub(first, last - 1)))
setfenv(setup, setmetatable({
    DUI = DaylightUI,
    EventRegistry = false,
    ObjectiveTrackerFrame = gameTracker,
    Tracker = tracker,
    holder = holder,
    frames = tracker.frames,
    ns = ns,
    shown = { { kind = "quest", key = "quest", quest = { id = 10 } } },
}, { __index = _G }))()

local host = Common.DaylightHost
local container = host.GetContainer()
local function Guide(name, y)
    local module = CreateFrame("Frame", name, container)
    function module:Update()
        local height = Pad.ReserveHintSpace(self, 100)
        self:SetHeight(height)
        self.isDirty = false
        return height
    end

    function module:MarkDirty()
        self.isDirty = true; container:MarkDirty()
    end

    assert(host:SetModuleContainer(module, container))
    Pad.RegisterWindow(module, { manual = true, tracker = true, hintLayout = true })
    local row = CreateFrame("Button", nil, module)
    row.y = y
    Pad.RegisterControl(row, {
        id = name,
        more = function()
            NS.Internal.Menus.CreateContextMenu(row,
                function(_, menu) menu:CreateButton("Guide options", function() end) end)
        end
    })
    return module, row
end

local zygor, firstRow = Guide("TestZygor", 200)
local questierouter, secondRow = Guide("TestQuestieRouter", 100)
Common.GuideActions = {
    models = {},
    GetTrailingPadding = function() return 0 end,
    CreateButton = function(parent, _, _, name)
        return CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    end,
    Bind = function() end,
}
local activeGuide = "zygor"
NS.GetActiveGuideProvider = function() return activeGuide end
NS.GetGuideTrackerViewerOrder = function() return { "questierouter", "zygor" } end
NS.GetGuideTrackerViewerProvider = function(key)
    return { moduleName = key == "zygor" and "TestZygor" or "TestQuestieRouter" }
end
assert(loadfile("integrations/guides/controller.lua"))()
f.Flush()

f.controller = false
manager.focusedFrame, manager.shownFrames = gameTracker, {}
tracker.SetupPad()
assert(holder.padFirst and not daylightPad.Features() and not host.HasControllerHints(zygor, holder))
tracker.PadHandoff(); f.Flush()
assert(f.active ~= holder and not forgotten, "Tracker took focus while controller mode was off")
f.controller = true
assert(daylightPad.Features())
tracker.PadHandoff(); f.Flush()
assert(f.active == holder and f.selected == quest and forgotten == gameTracker)
assert(holder.padKeys[1].secure(quest).clickbutton == item and not holder.padKeys[1].secure(firstRow),
    "Daylight quest-item X did not stay with the native quest")

native("forever", "DaylightUI/Pad.lua", "Pad.HintList", {
    Pad = daylightPad,
    manager = function() return manager end,
    stop = function() return nav:GetCurrentButton() end,
    entriesOf = function(frame) return frame.padKeys end,
    acts = function(entry, row) return not entry.secure or entry.secure(row) ~= nil end,
    tabsOf = function() return {} end,
    key = function(_, fallback) return fallback end,
    L = { Select = "Select", Back = "Back" },
})
local lifecycle = #f.lifecycle
Pad.NavigateGuides(); f.Flush()
assert(f.active == holder and Pad.focus == firstRow and f.activeScroll == view and #f.lifecycle == lifecycle,
    "The shortcut replaced Daylight's tracker focus instead of selecting its docked guide")
local hostHints = daylightPad.HintList(holder)
assert(#hostHints == 2 and hostHints[1][1][1] == "PAD1" and hostHints[2][1][1] == "PAD2")
assert(Pad.hint.text:GetText() == Pad.Glyph("PAD4") .. " More actions", "AWP duplicated the host's Select and Back")
local writes, clears, layouts, scans = f.bindingWrites, f.bindingClears, host.counters.layouts, f.scans
Pad.NavigateGuides(); f.Flush()
assert(f.active == holder and Pad.focus == firstRow and #f.lifecycle == lifecycle
    and f.bindingWrites == writes and f.bindingClears == clears and host.counters.layouts == layouts and f.scans == scans,
    "An unchanged shortcut repeated binding, layout or focus work")

assert(f.PressKey("PAD4") and Pad.modalActive)
activeGuide = "questierouter"
Pad.NavigateGuides(); f.Flush()
assert(Pad.modalActive and f.selected == firstRow, "Guide shortcut moved focus behind a modal")
assert(f.PressKey("PAD2")); f.Flush()
assert(not Pad.modalActive and f.active == holder and Pad.focus == firstRow and #f.lifecycle == lifecycle,
    "Back did not restore the guide within Daylight's tracker")
Pad.NavigateGuides(); f.Flush()
assert(f.active == holder and Pad.focus == secondRow and #f.lifecycle == lifecycle)
assert(Pad.Navigate(secondRow, "UP") == firstRow, "Native tracker focus could not cross guides")

daylightPad.hints.gone = true
Pad.InvalidateBindings(); f.Flush()
assert(Pad.hint.text:GetText():find(" Select", 1, true), "A retiring host bar suppressed AWP hints")
daylightPad.hints.gone = nil
daylightPad.hints.owner = gameTracker
Pad.InvalidateBindings(); f.Flush()
assert(Pad.hint.text:GetText():find(" Back", 1, true), "Another window's footer suppressed AWP hints")
daylightPad.hints.owner = holder

secondRow:Hide(); firstRow:Hide()
nav:SelectButton(quest); f.Flush()
Pad.NavigateGuides(); f.Flush()
assert(f.active == holder and f.selected == quest and #f.lifecycle == lifecycle,
    "An empty guide took focus from the native tracker")
secondRow:Show()
Pad.Request(questierouter); f.Flush()
f.Combat(true)
Pad.NavigateGuides(); f.Flush()
assert(f.active == holder and f.selected == quest and #f.lifecycle == lifecycle, "Combat shortcut moved focus")
f.Combat(false); f.Flush()
manager:FrameHidden(holder); f.Flush()
Pad.NavigateGuides(); f.Flush()
assert(f.active == questierouter and Pad.focus == secondRow and Pad.hint.text:GetText():find(" Select", 1, true),
    "Standalone guide navigation lost its own controller footer")
print("Daylight Gamepad tracker entry, guide focus, hint ownership, menus and combat passed")
