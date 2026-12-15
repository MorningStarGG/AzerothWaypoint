-- Exercise the shared host and layout with Syling's content lifecycle.
local timers, frames, handlers = {}, {}, {}
local combat, loggedIn, forever = false, false, arg[1] ~= "retail"
C_Timer = {
    After = function(_, callback) timers[#timers + 1] = callback end,
    NewTicker = function() error("Syling tracker readiness must be event driven") end,
}
function InCombatLockdown() return combat end

function IsLoggedIn() return loggedIn end

local function Drain()
    local passes = 0
    while #timers > 0 do
        passes = passes + 1
        assert(passes < 10, "Syling repeatedly queued the same work")
        local batch = timers
        timers = {}
        for _, callback in ipairs(batch) do callback() end
    end
end

local Frame = {}
function Frame:RegisterEvent(event) self.events[event] = true end

function Frame:UnregisterEvent(event) self.events[event] = nil end

function Frame:SetScript(name, callback) self.scripts[name] = callback end

function Frame:SetParent(parent)
    assert(not combat); self.parent = parent
end

function Frame:GetParent() return self.parent end

function Frame:Hide() self.shown = false end

function Frame:Show() self.shown = true end

function Frame:IsShown() return self.shown end

function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end

function Frame:SetPoint() end

function Frame:ClearAllPoints() end

function Frame:SetWidth(width) self.width = width end

function Frame:GetWidth() return self.width end

function Frame:SetHeight(height) self.height, self.heightWrites = height, self.heightWrites + 1 end

function Frame:GetHeight() return self.height end

function Frame:IsForbidden() return false end

function Frame:IsProtected() return false end

function Frame:GetVerticalScrollRange() return 100 end

function Frame:HookScript(name, callback)
    assert(not self.scripts[name]); self.scripts[name] = callback
end

function CreateFrame(_, name, parent)
    local frame = setmetatable({
        events = {},
        scripts = {},
        width = 0,
        height = 0,
        heightWrites = 0,
        parent = parent,
        shown = true
    }, { __index = Frame })
    if name then _G[name] = frame end
    frames[#frames + 1] = frame
    return frame
end

local function Fire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end
local function Emit(event, ...) if handlers[event] then handlers[event](...) end end
UIParent = CreateFrame("Frame")

local Common, settings, trackers = {}, {}, {}
local questIcon, questIconSide = true, "LEFT"
local showBlizzard, starts, lookups, releases, registrations, layouts = false, 0, 0, 0, 0, 0
local tomtomByProfile, profile = { default = true, alternate = true }, "default"
local declaration, content
local function Section()
    local frame = CreateFrame("Frame")
    function frame:Release() declaration.OnRelease(self) end

    return frame
end
function PLoop(define)
    local env = setmetatable({
        Namespace = {
            GetNamespace = function(path)
                assert(path == "Scorpio.UI"); return { Frame = Frame, GetRawUI = function(frame) return frame end }
            end
        },
        class = function()
            return function(classBody)
                declaration = setmetatable({
                    inherit = function(frame) assert(frame == Frame) end,
                    extend = function(view) assert(view == "IView") end
                }, { __index = _G })
                setfenv(classBody, declaration)(declaration)
                return { Acquire = Section }
            end
        end
    }, { __index = _G })
    setfenv(define, env)(env)
end

function Syling(name)
    assert(name == "SylingTracker")
    return {
        IView = "IView",
        __UIElement__ = function() end,
        SavedVariables = { GetCurrentProfile = function() return profile end }
    }
end

function Scorpio(name)
    assert(name == "AzerothWaypoint.SylingTracker")
    return { RegisterEvent = function(_, event, handler) handlers[event] = handler end }
end

local function NewTracker(id, tracked)
    settings[id] = { enabled = true, contentsTracked = tracked }
    local tracker = CreateFrame("Frame", nil, UIParent)
    tracker.id, tracker.scroll, tracker.child = id, CreateFrame("ScrollFrame"), CreateFrame("Frame")
    tracker.child.width = 280
    tracker.bar = {
        value = 0,
        GetScrollPercentage = function(bar) return bar.value end,
        SetScrollPercentage = function(bar, value, trigger)
            assert(trigger == false); bar.value = value
        end
    }
    function tracker:GetScrollFrame() return self.scroll end

    function tracker:GetScrollContent() return self.child end

    function tracker:GetScrollBar() return self.bar end

    function tracker:IsContentTracked() return self.tracked end

    function tracker:TrackContent(key)
        Emit("SylingTracker_TRACK_CONTENT", self, key)
        self.tracked = true
    end

    trackers[id] = tracker
    return tracker
end

local fonts = {
    ["quests.header.label.mediaFont"] = { font = "Section", height = 15 },
    ["quest.name.mediaFont"] = { font = "Quest", height = 11, outline = "THICK", monochrome = true },
    ["objective.progress.text.mediaFont"] = { font = "Goal", height = 13, outline = "NORMAL" },
}
local API = {
    GetUISetting = function(setting)
        if setting == "quest.enablePOI" then return questIcon end
        if setting == "quest.poiLocation" then return questIconSide end
        return fonts[setting]
    end,
    GetMedia = function(kind, name)
        assert(kind == "font"); return name .. ".ttf"
    end,
    GetTracker = function(id)
        lookups = lookups + 1; return trackers[id]
    end,
    IterateTrackers = function()
        return coroutine.wrap(function()
            for id in pairs(trackers) do if id ~= "main" then coroutine.yield(id) end end
        end)
    end,
    GetTrackerSettingWithDefault = function(id, key)
        return settings[id] and settings[id][key]
    end,
    GetSetting = function(setting)
        if setting == "enableTomTom" then return tomtomByProfile[profile] end
        assert(setting == "showBlizzardObjectiveTracker")
        return showBlizzard
    end,
    SetSetting = function(setting, value)
        assert(setting == "enableTomTom")
        tomtomByProfile[profile] = value
    end,
    GetContent = function() return content end,
    RegisterContent = function(config)
        starts = starts + 1
        assert(config.id == "azerothWaypointGuides" and config.order == 135)
        content = { Views = {}, Enabled = true }
        function content:PrepareView(tracker)
            assert(not combat and not self.Enabled and next(self.Views) == nil)
            local frame = config.viewClass.Acquire()
            frame.Order = settings[tracker.id].contentsOrder or config.order
            frame:SetParent(tracker.child)
            self.Views[tracker] = frame
            registrations = registrations + 1
        end

        function content:UnregisterTracker(tracker)
            local frame = assert(self.Views[tracker])
            frame:Release()
            self.Views[tracker] = nil
            releases = releases + 1
        end
    end,
}

AzerothWaypointNS = {
    Internal = { GuideTrackerViewer = Common },
    After = C_Timer.After,
    IsWoWForever = function() return forever end,
    IsAddonLoaded = function(name) return name == "SylingTracker" and SylingTracker ~= nil end,
    GetGuideTrackerViewerSortOrder = function() return 2 end,
    Log = function(...) error(table.concat({ ... }, " ")) end,
    MaybeShowNativeTrackerWarningPopup = function() error("Blizzard warning shown for Syling") end,
}
Common.CombatProxy = {
    Install = function() error("Blizzard proxy installed for Syling") end,
    Uninstall = function() end
}
ObjectiveTrackerManager = { SetModuleContainer = function() error("Viewer registered with Blizzard") end }
ObjectiveTrackerFrame = CreateFrame("Frame")
for _, path in ipairs({ "core/scheduling.lua", "integrations/guides/viewer_custom_host.lua",
    "integrations/guides/viewer_syling.lua", "integrations/guides/viewer_host.lua",
    "integrations/guides/viewer_controller.lua" }) do dofile(path) end

local Host, SylingHost = Common.Host, Common.SylingHost
Fire("ADDON_LOADED", "Unrelated")
assert(starts == 0 and #timers == 0 and Host.IsBlizzardHost())
SylingTracker = { API = API }
Fire("ADDON_LOADED", "SylingTracker")
assert(Host.GetHostID() == "syling" and starts == 1)
local fontUpdates = 0
SylingHost.WatchViewerStyle(function() fontUpdates = fontUpdates + 1 end)
local matched = SylingHost.ReadViewerStyle().fonts
assert(matched.toolbar.file == "Section.ttf" and matched.toolbar.size == 15)
assert(matched.heading.file == "Quest.ttf" and matched.heading.flags == "THICKOUTLINE,MONOCHROME")
assert(matched.body.flags == "OUTLINE" and matched.tip == matched.body and matched.progress == matched.body)
Emit("SylingTracker_UI_SETTING_CHANGED", "quest.name.textColor")
assert(fontUpdates == 0)
fonts["objective.progress.text.mediaFont"].height = 17
Emit("SylingTracker_UI_SETTING_CHANGED", "objective.text.mediaFont")
assert(fontUpdates == 1 and SylingHost.ReadViewerStyle().fonts.body.size == 17)
fonts["quest.name.mediaFont"] = nil
Emit("SLT_PROFILE_CHANGED")
assert(fontUpdates == 2 and not SylingHost.ReadViewerStyle().fonts.heading)
local main = NewTracker("main", true)
local alpha = NewTracker("alpha", true)
NewTracker("beta", true)
loggedIn = true
Fire("PLAYER_ENTERING_WORLD")
Drain()

local rows, enabled = true, true
local viewer = Common.CreateViewerController({
    providerKey = "polestar",
    isEnabled = function() return enabled end,
    createModule = function()
        local module = CreateFrame("Frame", nil, SylingHost.GetContainer())
        function module:SetContainer(parent) self:SetParent(parent) end

        function module:IsDisplayable() return rows end

        function module:MarkDirty()
            self.isDirty = true; SylingHost.UpdateAll()
        end

        function module:Update()
            layouts = layouts + 1
            self.isDirty = false
            return rows and 60 or 0
        end

        return module
    end
})
assert(viewer:Attach())
Drain()
local section = assert(content.Views[main])
assert(registrations == 1 and section:GetHeight() == 60 and SylingHost.GetRoot() == main)
assert(viewer.module:IsVisible() and viewer:IsAttached())
assert(viewer.module.blockOffsetX == 46, "Guide text stopped at the quest pin instead of the objective text column")

local styleModule = CreateFrame("Frame")
styleModule._awpGuideProvider, styleModule.Header = "zygor", CreateFrame("Frame")
local appearance = { Tag = function() end, Text = function() end, StyleGuideHeader = function() end }
AzerothWaypointNS.Internal.Appearance = appearance
local afterRefresh
function appearance.RegisterRefreshCallback(phase, callback)
    if phase == "afterRefresh" then afterRefresh = callback end
end

dofile("integrations/guides/viewer_header_style.lua")
local style = Common.HeaderStyle
local reflows = 0
styleModule.MarkDirty = function() reflows = reflows + 1 end
style.SetHost(styleModule, "syling")
local fallback = { size = 14 }
assert(style.ResolveFont(styleModule, "body", fallback).size == 17
    and style.ResolveFont(styleModule, "heading", fallback) == fallback)
fonts["objective.progress.text.mediaFont"].height = 18
for _ = 1, 10 do Emit("SylingTracker_UI_SETTING_CHANGED", "objective.text.mediaFont") end
Drain()
assert(style.ResolveFont(styleModule, "body").size == 18 and reflows == 1)
Emit("SLT_PROFILE_CHANGED")
Drain()
assert(reflows == 1, "An unchanged profile font reflowed the Viewer")
combat = true
fonts["objective.progress.text.mediaFont"].height = 16
Emit("SylingTracker_UI_SETTING_CHANGED", "objective.text.mediaFont")
Drain()
assert(appearance.deferred and style.ResolveFont(styleModule, "body").size == 18 and reflows == 1)
combat = false
afterRefresh()
assert(style.ResolveFont(styleModule, "body").size == 16 and reflows == 2)

local count = lookups
local oldLayouts, writes = layouts, section.heightWrites
Fire("ADDON_LOADED", "Unrelated")
Emit("SylingTracker_TRACKER_SETTING_UPDATED", "contentsTracked", "main", true, "quests")
Drain()
assert(lookups == count and layouts == oldLayouts and section.heightWrites == writes)
Emit("SylingTracker_TRACKER_SETTING_UPDATED", "contentsOrder", "main", 110, "azerothWaypointGuides")
settings.main.contentsOrder = 110
Drain()
assert(section.Order == 110 and layouts == oldLayouts)
if forever then
    main.scroll.scripts.OnVerticalScroll(main.scroll, 60)
    assert(main.bar.value == 0.6)
else
    assert(not main.scroll.scripts.OnVerticalScroll)
end

main.child.width = 310
main.child.scripts.OnSizeChanged(main.child, 310)
Drain()
assert(layouts == oldLayouts + 1 and section.heightWrites == writes)
questIconSide = "RIGHT"
Emit("SylingTracker_UI_SETTING_CHANGED", "quest.poiLocation")
Drain()
assert(viewer.module.blockOffsetX == 20 and viewer.module:GetWidth() == 284 and layouts == oldLayouts + 2)
questIcon = false
Emit("SylingTracker_UI_SETTING_CHANGED", "quest.enablePOI")
Drain()
assert(viewer.module.blockOffsetX == 20 and viewer.module:GetWidth() == 310 and layouts == oldLayouts + 3)
questIcon, questIconSide, combat = true, "LEFT", true
Emit("SylingTracker_UI_SETTING_CHANGED", "quest.enablePOI")
Drain()
assert(viewer.module.blockOffsetX == 20 and layouts == oldLayouts + 3)
combat = false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(viewer.module.blockOffsetX == 46)
rows = false
viewer:MarkDirty()
Drain()
assert(next(content.Views) == nil and releases == 1 and viewer:IsAttached())
rows = true
viewer:MarkDirty()
Drain()
assert(content.Views[main] and registrations == 2)

local function SelectMain(tracked)
    settings.main.contentsTracked = tracked
    Emit("SylingTracker_TRACKER_SETTING_UPDATED", "contentsTracked", "main", tracked, "azerothWaypointGuides")
end
combat = true
SelectMain(false)
Drain()
assert(content.Views[main] and not content.Views[alpha])
combat = false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(content.Views[alpha] and not content.Views[main] and SylingHost.GetRoot() == alpha)

settings.alpha.enabled, settings.beta.enabled = false, false
Emit("SLT_PROFILE_CHANGED", "alternate", "default")
Drain()
assert(next(content.Views) == nil and not viewer:IsAttached())
local id, reason, warning = Host.GetDockingSupportStatus()
assert(id == "syling" and reason:find("Contents Tracked", 1, true) and not warning)
SelectMain(true)
Drain()
assert(viewer:IsAttached() and content.Views[main])

combat, enabled = true, false
viewer:Detach()
assert(content.Views[main])
combat = false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(next(content.Views) == nil and registrations == releases)

local NS = AzerothWaypointNS
NS.IsRoutingEnabled = function() return true end
NS.IsAddonInstalled = NS.IsAddonLoaded
local function NoOtherAddon() return false end
NS.IsAddonEnabledForCurrentCharacter = NoOtherAddon
dofile("interface/overlap_review.lua")
dofile("interface/overlap_sources.lua")
local Review = NS.Internal.OverlapReview
local function SylingRow()
    for _, row in ipairs(Review.Rows()) do if row.source.id == "sylingTomTom" then return row end end
end
local row = assert(SylingRow())
assert(row.enabled and row.scope == "default")
row.choice = "native"
profile = "alternate"
assert(not Review.Apply({ row }) and tomtomByProfile.default and tomtomByProfile.alternate)
row = assert(SylingRow())
row.choice = "native"
local applied, problem, reload = Review.Apply({ row })
assert(applied and not problem and reload == "Syling Tracker TomTom integration")
assert(tomtomByProfile.default and not tomtomByProfile.alternate)
print("Syling tracker placement, lifecycle and compatibility passed on " .. (forever and "Forever" or "Retail"))
