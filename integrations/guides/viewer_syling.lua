-- ============================================================
-- Syling Tracker host
-- ============================================================
--
-- Syling lays out a single native content section. Guide modules, pools and
-- actions stay in the shared AWP container inside that section.

local NS = _G.AzerothWaypointNS
local Common = NS.Internal.GuideTrackerViewer
local Custom = Common.CustomHost
local Host = { moduleToContainerMap = {}, DetachWhileUnavailable = true }
Common.SylingHost = Host

local ADDON, CONTENT = "SylingTracker", "azerothWaypointGuides"
local DEFAULT_ORDER = 135  -- Above Syling's campaign and quest lists.
local QUEST_PIN_WIDTH = 26 -- QuestView reserves this for its point-of-interest button.
-- ObjectiveListView's padding plus the offset, width and text gap of a progress icon.
local OBJECTIVE_TEXT_INSET = 5 + 2 + 8 + 5
local callbacks, watched = {}, setmetatable({}, { __mode = "k" })
local api, content, container, eventModule
local viewerStyleChanged
local rawUI
local tracker, trackerID, scroll, scrollContent, scrollBar, mount, mountedTracker
local failure, unavailable, blizzardShown, combatPending, needsLayout, textInset, rightInset, appliedTextInset
local enteredWorld = false

local function Locked() return InCombatLockdown() == true end

local function NativeAPI()
    local addon = rawget(_G, ADDON)
    return addon and addon.API
end

-- Syling resolves the section and objective settings through their parent
-- settings. Read the same font descriptors used by its native quest rows.
local sectionFont = "quests.header.label.mediaFont"
local questFont = "quest.name.mediaFont"
local objectiveFont = "objective.progress.text.mediaFont"
local viewerFontSettings = {
    [sectionFont] = true,
    [questFont] = true,
    [objectiveFont] = true,
    ["content.header.label.mediaFont"] = true,
    ["objective.text.mediaFont"] = true,
}

local function ReadFont(setting)
    local font = api.GetUISetting(setting)
    if not font or not font.font then return end
    local file = api.GetMedia("font", font.font)
    if not file or file == "" then return end
    local flags = font.outline == "THICK" and "THICKOUTLINE" or font.outline == "NORMAL" and "OUTLINE" or ""
    if font.monochrome then flags = flags == "" and "MONOCHROME" or flags .. ",MONOCHROME" end
    return { active = true, file = file, size = font.height or 10, flags = flags }
end

function Host.ReadViewerStyle()
    if not api or not api.GetUISetting or not api.GetMedia then return end
    local body = ReadFont(objectiveFont)
    return {
        fonts = {
            toolbar = ReadFont(sectionFont),
            heading = ReadFont(questFont),
            body = body,
            tip = body,
            progress = body
        }
    }
end

function Host.WatchViewerStyle(changed) viewerStyleChanged = changed end

local function InvalidateTomTom()
    if NS.Internal.OverlapReview then NS.Internal.OverlapReview.Invalidate("sylingTomTom") end
end

local function Notify()
    for _, callback in ipairs(callbacks) do callback() end
end

local function Park()
    if not container or container:GetParent() == UIParent then return end
    container:Hide()
    container:ClearAllPoints()
    container:SetParent(UIParent)
end

-- ============================================================
-- Native content and mount lifecycle
-- ============================================================

---@class AWPSylingClassEnvironment
---@field inherit fun(frame: table)
---@field extend fun(view: table)
---@field OnViewUpdate function
---@field OnRelease function

---@class AWPSylingTypeEnvironment
---@field Namespace { GetNamespace: fun(path: string): table }
---@field class fun(name: string): fun(define: fun(env: AWPSylingClassEnvironment)): table

local function DeclareSection(syling, ploop)
    local recyclable, view = syling.__UIElement__, syling.IView
    local section
    ploop(function(env)
        ---@cast env AWPSylingTypeEnvironment
        local ui = env.Namespace.GetNamespace("Scorpio.UI")
        assert(ui and ui.Frame and ui.GetRawUI and recyclable and view, "Syling Tracker's view types are unavailable")
        rawUI = ui.GetRawUI
        recyclable()
        section = env.class "AzerothWaypointSylingGuideSection" (function(definition)
            definition.inherit(ui.Frame)
            definition.extend(view)

            function definition.OnViewUpdate() end

            function definition.OnRelease(self)
                if mount ~= self then return end
                mount, mountedTracker = nil, nil
                if Locked() then combatPending = true else Park() end
            end
        end)
    end)
    return section
end

local function Unmount()
    if not mount then return end
    content:UnregisterTracker(mountedTracker)
end

local function Mount(height)
    if not mount then
        -- A late-loaded AWP can register after Syling has loaded its content
        -- list. Make sure the tracker knows to release our view on teardown.
        if not tracker:IsContentTracked(CONTENT) then tracker:TrackContent(CONTENT) end
        content:PrepareView(tracker)
        mount = content.Views[tracker]
        mountedTracker = tracker
        local frame = rawUI(mount)
        container:SetParent(frame)
        container:ClearAllPoints()
        container:SetPoint("TOPLEFT", frame)
        container:Show()
    end
    if mount:GetHeight() ~= height then mount:SetHeight(height) end
end

-- ============================================================
-- Shared Viewer layout and scrolling
-- ============================================================

local function Layout()
    if not tracker or not container or (not mount and #container.modules == 0) then return end
    local width = scrollContent:GetWidth() - rightInset
    if width <= 0 then return end
    local hasRows
    if Locked() and (appliedTextInset ~= textInset or container._awpLayoutWidth ~= width) then
        combatPending = true; return
    end
    if needsLayout or container._awpLayoutWidth ~= width or appliedTextInset ~= textInset then
        needsLayout = false
        Custom.Layout(container, width, textInset)
        appliedTextInset = textInset
    end
    for _, module in ipairs(container.modules) do
        if module:IsShown() and module:IsDisplayable() then
            hasRows = true; break
        end
    end
    if Locked() and (not mount or not hasRows) then
        combatPending = true; return
    end
    if hasRows then Mount(container:GetHeight()) else Unmount() end
end

local layout = NS.Internal.Scheduling.CreateCoalescer(Layout)

local function MarkDirty()
    needsLayout = true
    if tracker then layout:Request() end
end

local function UpdateTextInset()
    local hasIcon = api.GetUISetting and api.GetUISetting("quest.enablePOI") == true
    local rightIcon = hasIcon and api.GetUISetting("quest.poiLocation") == "RIGHT"
    -- Match the objective text column. Quest titles can be centered and
    -- completed objectives use a wider icon, so use the progress row as the reference.
    local left = OBJECTIVE_TEXT_INSET + (hasIcon and not rightIcon and QUEST_PIN_WIDTH or 0)
    local right = rightIcon and QUEST_PIN_WIDTH or 0
    if textInset == left and rightInset == right then return end
    textInset, rightInset = left, right
    MarkDirty()
end

local function WatchViewport(frame, child)
    if not watched[child] then
        watched[child] = true
        child:HookScript("OnSizeChanged", function(self, width)
            if self == scrollContent and container and container._awpLayoutWidth ~= width - rightInset then
                layout:Request()
            end
        end)
    end
    if watched[frame] or not (NS.IsWoWForever and NS.IsWoWForever()) then return end
    watched[frame] = true
    -- Controller focus can set the physical offset directly. Sync the thumb
    -- only if the native wheel and scrollbar handlers did not already set it.
    frame:HookScript("OnVerticalScroll", function(self, offset)
        if self ~= scroll or not mount then return end
        local range = self:GetVerticalScrollRange()
        local percentage = range > 0 and offset / range or 0
        if scrollBar:GetScrollPercentage() ~= percentage then scrollBar:SetScrollPercentage(percentage, false) end
    end)
end

-- ============================================================
-- Placement and readiness
-- ============================================================

local function Eligible(id)
    if api.GetTrackerSettingWithDefault(id, "enabled") == false
        or api.GetTrackerSettingWithDefault(id, "contentsTracked", CONTENT) ~= true then
        return
    end
    return api.GetTracker(id)
end

local function FindTracker()
    local main = Eligible("main")
    if main then return main, "main" end
    local selected, selectedID
    -- Read enablement through the settings API. The iterator's filtering in
    -- 2.14.7 assumes every profile already has a tracker settings table.
    for id in api.IterateTrackers(false, true) do
        if not selectedID or id < selectedID then
            local candidate = Eligible(id)
            if candidate then selected, selectedID = candidate, id end
        end
    end
    return selected, selectedID
end

local function Reconcile()
    if Locked() then
        combatPending = true; return false
    end
    if failure or not content then return false end
    local oldTracker, oldID, oldBlizzard, oldReason = tracker, trackerID, blizzardShown, unavailable
    blizzardShown = api.GetSetting("showBlizzardObjectiveTracker") == true
    UpdateTextInset()
    tracker, trackerID = FindTracker()
    unavailable = nil
    local viewport = tracker and tracker:GetScrollFrame()
    local child = viewport and tracker:GetScrollContent()
    scroll = viewport and rawUI(viewport)
    scrollContent = child and rawUI(child)
    scrollBar = tracker and tracker:GetScrollBar()
    if tracker and (not scroll or not scrollContent or not scrollBar or scroll:IsForbidden() or scroll:IsProtected()) then
        tracker, trackerID, scroll, scrollContent, scrollBar = nil, nil, nil, nil, nil
        unavailable = "Syling Tracker's guide layout is unavailable."
    end
    if enteredWorld and not tracker and not unavailable then
        unavailable = "Enable AzerothWaypoint Guides under Contents Tracked in Syling Tracker."
    end
    if tracker ~= oldTracker or trackerID ~= oldID then
        Unmount()
        Park()
    end
    if tracker then
        WatchViewport(scroll, scrollContent)
        if mount and mountedTracker == tracker then
            local order = tonumber(api.GetTrackerSettingWithDefault(trackerID, "contentsOrder", CONTENT)) or
                DEFAULT_ORDER
            if mount.Order ~= order then mount.Order = order end
        elseif container and #container.modules > 0 then
            layout:Request()
        end
    end
    if tracker ~= oldTracker or trackerID ~= oldID or blizzardShown ~= oldBlizzard or unavailable ~= oldReason then
        Notify()
        return true
    end
    return false
end

local placement = NS.Internal.Scheduling.CreateCoalescer(Reconcile)

local function OnContentTracked(_, id)
    if id == CONTENT then placement:Request() end
end

local function Initialize()
    api = NativeAPI()
    local scorpio, syling, ploop = rawget(_G, "Scorpio"), rawget(_G, "Syling"), rawget(_G, "PLoop")
    if not api or not scorpio or not syling or not ploop then
        error("Syling Tracker's content API is unavailable.")
    end
    assert(api.GetContent and api.RegisterContent and api.IterateTrackers
        and api.GetTracker and api.GetTrackerSettingWithDefault and api.GetSetting,
        "Syling Tracker's content API is unavailable.")

    local section = DeclareSection(syling(ADDON), ploop)
    api.RegisterContent({ id = CONTENT, name = "AzerothWaypoint Guides", order = DEFAULT_ORDER, viewClass = section })
    content = api.GetContent(CONTENT)
    assert(content and content.PrepareView and content.UnregisterTracker and content.Views,
        "Syling Tracker's content lifecycle is unavailable.")
    -- Syling still exposes the section in Contents Tracked. Keep automatic
    -- views disabled so AWP can mount only the selected tracker, and only
    -- when it has something to display. Native untracking owns pool release.
    content.Enabled = false

    eventModule = scorpio("AzerothWaypoint.SylingTracker")
    for _, event in ipairs({ "SylingTracker_TRACKER_CREATED", "SylingTracker_TRACKER_DELETED" }) do
        eventModule:RegisterEvent(event, function() placement:Request() end)
    end
    eventModule:RegisterEvent("SylingTracker_TRACKER_SETTING_UPDATED", function(setting, _, _, id)
        if setting == "enabled" or (setting == "contentsTracked" or setting == "contentsOrder") and id == CONTENT then
            placement:Request()
        end
    end)
    eventModule:RegisterEvent("SylingTracker_TRACK_CONTENT", OnContentTracked)
    eventModule:RegisterEvent("SylingTracker_UNTRACK_CONTENT", OnContentTracked)
    eventModule:RegisterEvent("SylingTracker_SETTING_CHANGED", function(setting)
        if setting == "showBlizzardObjectiveTracker" then
            placement:Request()
        elseif setting == "enableTomTom" then
            InvalidateTomTom()
        end
    end)
    eventModule:RegisterEvent("SylingTracker_UI_SETTING_CHANGED", function(setting)
        if setting == "quest.enablePOI" or setting == "quest.poiLocation" then UpdateTextInset() end
        if viewerStyleChanged and viewerFontSettings[setting] then viewerStyleChanged() end
    end)
    eventModule:RegisterEvent("SLT_PROFILE_CHANGED", function()
        if viewerStyleChanged then viewerStyleChanged() end
        placement:Request()
        InvalidateTomTom()
    end)
end

-- ============================================================
-- Viewer host interface
-- ============================================================

function Host.IsSelected()
    if not api and not failure then return false end
    return tracker ~= nil or not enteredWorld or blizzardShown ~= true
end

function Host.GetRoot() return tracker and rawUI(tracker) end

function Host.GetAvailability()
    if Locked() then
        combatPending = true; return false, "Waiting for combat to end.", true
    end
    if failure then return false, failure, false end
    if tracker then return true end
    if unavailable then return false, unavailable, false end
    return false, "Waiting for Syling Tracker to load its trackers.", true
end

function Host.GetContainer()
    if not container then
        container = CreateFrame("Frame", "AwpSylingGuideContainer", UIParent)
        container:Hide()
        container.modules = {}
        container.IsCollapsed = function() return false end
        container.MarkDirty, container.ForceExpand = MarkDirty, MarkDirty
        container.RemoveModule = function(self, module)
            Custom.Remove(Host, self, module)
            MarkDirty()
        end
    end
    return container
end

function Host.IsLayoutLocked()
    if not Locked() then return false end
    combatPending = true
    return true
end

function Host:GetContainerForModule(module) return self.moduleToContainerMap[module] end

function Host:SetModuleContainer(module, target)
    if target ~= Host.GetContainer() or not tracker or Host.IsLayoutLocked() then return false end
    if Custom.Add(self, target, module) then MarkDirty() end
    return true
end

function Host.UpdateAll() MarkDirty() end

function Host.RegisterReadyCallback(callback) callbacks[#callbacks + 1] = callback end

function Host.NoteAttachmentFailure(reason)
    if NS.Log then NS.Log("Syling Tracker attachment:", tostring(reason)) end
end

local events = CreateFrame("Frame")
local function Start(lateLoad)
    events:UnregisterEvent("ADDON_LOADED")
    enteredWorld = lateLoad and IsLoggedIn() or false
    local ok, reason = pcall(Initialize)
    if not ok then
        failure = "Syling Tracker's guide content is unavailable."
        if NS.Log then NS.Log("Syling Tracker initialization:", tostring(reason)) end
        Notify()
        return
    end
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    Reconcile()
    if not enteredWorld then events:RegisterEvent("PLAYER_ENTERING_WORLD") end
end

events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon == ADDON then Start(true) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent(event)
        enteredWorld = true
        placement:Request()
    elseif combatPending then
        combatPending = nil
        if not mount then Park() end
        local notified = Reconcile()
        layout:Request()
        if not notified then Notify() end
    end
end)

if NativeAPI() or NS.IsAddonLoaded(ADDON) then Start() else events:RegisterEvent("ADDON_LOADED") end
