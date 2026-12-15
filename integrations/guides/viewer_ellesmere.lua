-- ============================================================
-- Ellesmere custom tracker host
-- ============================================================
--
-- Places AWP guide modules alongside Ellesmere's own quest list on Forever.
-- The custom host owns its registration and native frame access.
-- Ellesmere retains its saved settings.

local NS = _G.AzerothWaypointNS

NS.Internal = NS.Internal or {}
NS.Internal.GuideTrackerViewer = NS.Internal.GuideTrackerViewer or {}

local Custom = NS.Internal.GuideTrackerViewer.CustomHost
local Host = { moduleToContainerMap = {} }
NS.Internal.GuideTrackerViewer.EllesmereHost = Host
local container, state, attachmentFailure, geometryEvents
local motionSetters, motionAPI
local observedSettings = setmetatable({}, { __mode = "k" })

function Host.IsSelected()
    local eui = rawget(_G, "EllesmereUI")
    local ns = eui and eui._ModuleNS and eui._ModuleNS.EllesmereUIQuestTracker
    if not ns or type(ns.UseCustomTracker) ~= "function" then return false end
    local ok, custom = pcall(ns.UseCustomTracker)
    if not ok or custom ~= true then return false end
    -- The Retail development tracker also mutes Blizzard's tracker. Keep
    -- it out of both docking paths until the released Retail host is tested.
    if not NS.IsWoWForever() then
        return false, "Tracker Viewer docking is unavailable with Ellesmere UI's Retail development tracker."
    end
    return true
end

function Host.GetRoot() return rawget(_G, "EUI_CustomQuestTracker") end

local function StyleAPI()
    local ui = rawget(_G, "EllesmereUI")
    return ui, ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIQuestTracker
end

function Host.ReadViewerStyle()
    local ui, eqt = StyleAPI()
    local style = { transparent = true }
    if not eqt or not eqt.Cfg then return style end
    if eqt.Cfg("showTopLine") ~= false and eqt.GetLineRGB and eqt.GetLineAlpha then
        local r, g, b = eqt.GetLineRGB()
        style.divider = {
            r = r,
            g = g,
            b = b,
            a = eqt.GetLineAlpha(),
            edge = eqt.Cfg("topLinePos") == "below" and "BOTTOM" or "TOP"
        }
    end
    if eqt.GetFont and ui.GetFontOutlineFlag and ui.GetFontUseShadow then
        local file, flags = eqt.GetFont(), ui.GetFontOutlineFlag("questTracker")
        local shadow = ui.GetFontUseShadow("questTracker") and 1 or 0
        local function Font(size)
            return {
                active = true,
                viewerShadow = true,
                file = file,
                size = size,
                flags = flags or "",
                sr = 0,
                sg = 0,
                sb = 0,
                sa = shadow,
                sx = shadow,
                sy = -shadow
            }
        end
        local objective = Font(eqt.Cfg("objectiveFontSize") or 10)
        style.fonts = {
            toolbar = Font(eqt.Cfg("headerFontSize") or 13),
            heading = Font(eqt.Cfg("titleFontSize") or 12),
            body = objective,
            tip = objective,
            progress = objective,
        }
    end
    return style
end

function Host.WatchViewerStyle(changed)
    local _, eqt = StyleAPI()
    if not eqt or not hooksecurefunc then return end
    for _, method in ipairs({ "RefreshFonts", "ApplyBackground" }) do
        if type(eqt[method]) == "function" then hooksecurefunc(eqt, method, changed) end
    end
    if type(rawget(_G, "_EQT_RefreshAll")) == "function" then hooksecurefunc("_EQT_RefreshAll", changed) end
end

local function Config(s, key, default)
    local value = s.eqt.Cfg(key)
    if value == nil then return default end
    return value
end

local function SavePoints(frame)
    local points = {}
    for index = 1, frame:GetNumPoints() do points[index] = { frame:GetPoint(index) } end
    return points
end

local function RestorePoints(frame, points)
    frame:ClearAllPoints()
    for index = 1, #points do frame:SetPoint(unpack(points[index])) end
end

local function ScrollRange(s)
    return math.max(0, s.content:GetHeight() - s.scroll:GetHeight())
end

local function PaintScroll(s)
    local range = ScrollRange(s)
    s.position = math.max(0, math.min(s.position, range))
    if s.scroll:GetVerticalScroll() ~= s.position then
        s.painting = true
        s.scroll:SetVerticalScroll(s.position)
        s.painting = false
    end
    local mode = Config(s, "customScrollbar", "always")
    local shown = range > 0 and mode ~= "hidden"
        and (mode ~= "hover" or s.root:IsMouseOver() or s.dragging == true)
    if shown ~= s.bar:IsShown() then
        if shown then s.originalBarShow(s.bar) else s.originalBarHide(s.bar) end
    end
    if not shown then return end

    local view = s.scroll:GetHeight()
    local height = math.min(view, math.max(20, view * view / math.max(s.content:GetHeight(), 1)))
    local offset = -(view - height) * s.position / range
    if height ~= s.thumbHeight then
        s.originalThumbHeight(s.thumb, height)
        s.thumbHeight = height
    end
    if offset ~= s.thumbOffset then
        s.originalThumbClear(s.thumb)
        s.originalThumbPoint(s.thumb, "TOP", s.bar, "TOP", 0, offset)
        s.thumbOffset = offset
    end
end

-- ============================================================
-- Viewport and container
-- ============================================================

-- The original wheel callback also hides the quest-click overlay and updates
-- Ellesmere's separately positioned secure item buttons. Keep that callback
-- in the path (with zero wheel delta), while supplying our combined offset.
local function SetScroll(s, position)
    if state ~= s then return end
    -- Native item proxies occupy consecutive slots and stay at their last
    -- screen position in combat. Scrolling is safe when none are visible.
    local first = s.eqt.CustomItemButtons and s.eqt.CustomItemButtons[1]
    if InCombatLockdown() and first and first:IsVisible() then return end
    s.position = math.max(0, math.min(position, ScrollRange(s)))
    s.syncingItems = true
    s.originalWheel(s.scroll, 0)
    s.syncingItems = false
    PaintScroll(s)
end

local function PositionContent(s)
    s.content:SetHeight(math.max(1, s.questHeight + s.guideHeight))
    -- Guides precede quests, existing quest row anchors remain relative to
    -- Ellesmere's own content frame, including recipe rows and item buttons.
    if s.questInset ~= s.guideHeight then
        s.questInset = s.guideHeight
        s.quest:ClearAllPoints()
        s.quest:SetPoint("TOPLEFT", s.content, "TOPLEFT", 0, -s.guideHeight)
    end
    PaintScroll(s)
end

local function Layout(s)
    if state ~= s then return end
    s.scheduled = false
    local width = s.quest:GetWidth()
    if InCombatLockdown() and (s.width ~= width or s.appliedTextInset ~= s.textInset) then
        geometryEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    s.width = width
    s.appliedTextInset = s.textInset
    if s.content:GetWidth() ~= width then s.content:SetWidth(width) end
    local height = Custom.Layout(container, width, s.textInset)
    if s.questInset == nil or height ~= s.guideHeight then
        s.guideHeight = height
        PositionContent(s)
        s.refreshRows()
    end
end

local function ScheduleLayout()
    local s = state
    if not s or s.scheduled then return end
    s.scheduled = true
    C_Timer.After(0, function() Layout(s) end)
end

local function UpdateTextInset(s)
    -- EQT's custom quest title starts after the focus icon and its overhang.
    local titleSize = Config(s, "titleFontSize", 12)
    local inset = Config(s, "customQuestIcons", "blizzard") ~= "none" and (titleSize + 6) * 1.3 - 2 + 6 or 0
    if s.textInset ~= inset then
        s.textInset = inset
        ScheduleLayout()
    end
end

function Host.GetContainer()
    if container then return container end
    container = CreateFrame("Frame", "AwpEllesmereGuideContainer", UIParent)
    container:Hide()
    container.modules = {}
    container.MarkDirty = ScheduleLayout
    container.IsCollapsed = function() return false end
    container.ForceExpand = ScheduleLayout
    container.RemoveModule = function(_, module) Host.RemoveModule(module) end
    return container
end

local function FindFrames(root)
    local scroll, bar, thumb
    local children = { root:GetChildren() }
    for index = 1, #children do
        local child = children[index]
        if child:GetObjectType() == "ScrollFrame" and child:GetScrollChild() then
            if scroll then return end
            scroll = child
        end
    end
    if not scroll then return end
    for index = 1, #children do
        local child = children[index]
        local top, bottom
        for pointIndex = 1, child:GetNumPoints() do
            local point, relative, relativePoint = child:GetPoint(pointIndex)
            if relative == scroll then
                if point == "TOPRIGHT" and relativePoint == "TOPRIGHT" then top = true end
                if point == "BOTTOMRIGHT" and relativePoint == "BOTTOMRIGHT" then bottom = true end
            end
        end
        local candidate = child:GetChildren()
        -- Frame dimensions are floating point under UI scaling. Identify the
        -- track by its anchors and drag thumb, never an exact pixel width.
        if top and bottom and child:GetNumChildren() == 1 and candidate
            and type(candidate:GetScript("OnMouseDown")) == "function"
            and type(candidate:GetScript("OnMouseUp")) == "function"
        then
            if bar then return end
            bar = child
            thumb = candidate
        end
    end
    if bar and thumb then return scroll, scroll:GetScrollChild(), bar, thumb end
end

-- Another addon may hook a method while the host is active. If its wrapper
-- keeps ours in the chain after detach, ours must become a transparent call.
local function GuardMethod(s, original, active)
    return function(...)
        if state == s then return active(...) end
        if original then return original(...) end
    end
end

local function RestoreMethod(object, key, replacement, original)
    if object[key] == replacement then object[key] = original end
end

-- ============================================================
-- Native fold completion
-- ============================================================

local function CompleteFold(root, done)
    local s = state
    if not s or s.root ~= root then return done(root) end

    -- FoldDone repaints the native scrollbar without writing the quest
    -- child's height, so the usual render marker cannot identify its clamp.
    local previous = s.finishingFold
    s.finishingFold = true
    local ok, err = pcall(done, root)
    s.finishingFold = previous
    if not ok then error(err, 0) end
end

local function SetTrackerMotion(s, motion)
    if s.motion == motion then return end
    if s.motion then RestoreMethod(s.motion, "Fold", s.foldWrapper, s.originalFold) end
    s.motion, s.foldWrapper, s.originalFold = nil, nil, nil
    local original = motion and motion.Fold
    if type(original) ~= "function" then return end

    local function Fold(root, fromHeight, toHeight, done, snap)
        if state == s and s.foldWrapper == Fold and root == s.root and type(done) == "function" then
            return original(root, fromHeight, toHeight, function(host) CompleteFold(host, done) end, snap)
        end
        return original(root, fromHeight, toHeight, done, snap)
    end
    s.motion, s.foldWrapper, s.originalFold = motion, Fold, original
    motion.Fold = Fold
end

local function ObserveMotion(s, ui)
    local setters = ui.Motion and ui.Motion.setters
    if type(setters) ~= "table" then return end
    if motionSetters ~= setters then
        motionSetters, motionAPI = setters, nil
        -- Ellesmere feeds new subscribers immediately when animations are on.
        setters[#setters + 1] = function(motion)
            if motionSetters ~= setters then return end
            motionAPI = motion
            if state then SetTrackerMotion(state, motion) end
        end
    end
    SetTrackerMotion(s, motionAPI)
end

-- ============================================================
-- Layout and scroll handling
-- ============================================================

local function IgnoreGeometry() end

local function Start()
    if state then return true end
    local root = Host.GetRoot()
    local eqt = rawget(_G, "EllesmereUIQuestTracker")
    local ui = rawget(_G, "EllesmereUI")
    if not root or not eqt or not ui or type(eqt.CustomListHeight) ~= "function"
        or type(ui.RefreshQuestTrackerRows) ~= "function" then
        return false, "Waiting for Ellesmere's custom tracker initialization."
    end
    local scroll, quest, bar, thumb = FindFrames(root)
    if not scroll or not quest or not bar or not thumb or type(scroll:GetScript("OnMouseWheel")) ~= "function" then
        return false, "Ellesmere's quest viewport or scrollbar could not be identified."
    end
    if root:IsProtected() or scroll:IsProtected() or quest:IsProtected() then
        return false, "Ellesmere's tracker or quest viewport is protected."
    end
    local container = Host.GetContainer()
    if not geometryEvents then
        geometryEvents = CreateFrame("Frame")
        geometryEvents:SetScript("OnEvent", function(self, event)
            self:UnregisterEvent(event)
            ScheduleLayout()
        end)
    end
    local content = container._awpCombinedContent
    if not content then
        content = CreateFrame("Frame", nil, scroll)
        container._awpCombinedContent = content
    end
    local s = {
        root = root,
        eqt = eqt,
        scroll = scroll,
        quest = quest,
        bar = bar,
        thumb = thumb,
        content = content,
        questHeight = quest:GetHeight() > 1 and quest:GetHeight() or 0,
        guideHeight = 0,
        position = scroll:GetVerticalScroll(),
        questParent = quest:GetParent(),
        questPoints = SavePoints(quest),
        refreshRows = ui.RefreshQuestTrackerRows,
        listHeight = eqt.CustomListHeight,
        originalBarShown = bar.SetShown,
        originalBarShow = bar.Show,
        originalBarHide = bar.Hide,
        originalThumbHeight = thumb.SetHeight,
        originalThumbClear = thumb.ClearAllPoints,
        originalThumbPoint = thumb.SetPoint,
        originalWheel = scroll:GetScript("OnMouseWheel"),
        originalDown = thumb:GetScript("OnMouseDown"),
        originalUp = thumb:GetScript("OnMouseUp"),
        originalUpdate = thumb:GetScript("OnUpdate"),
    }
    state = s
    content:SetParent(scroll)
    content:Show()
    content:SetSize(quest:GetWidth(), math.max(quest:GetHeight(), 1))
    scroll:SetScrollChild(content)
    quest:SetParent(content)
    container:SetParent(content)
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT")
    container:Show()

    -- These substitutions are confined to this unprotected addon-owned
    -- viewport. Ellesmere's private quest-only scroll calculations still run,
    -- but cannot overwrite the combined geometry or clamp to the quest range.
    -- The native fold, unlock preview and anchor all ask this one function for
    -- their target. Intermediate animation heights remain entirely native.
    s.heightWrapper = GuardMethod(s, s.listHeight, function(height)
        return s.listHeight(height + s.guideHeight)
    end)
    eqt.CustomListHeight = s.heightWrapper
    s.releaseScroll = Custom.RegisterScrollOwner(scroll, {
        GetRange = function() return ScrollRange(s) end,
        GetOffset = function() return s.position end,
        SetOffset = function(position) SetScroll(s, position) end,
        ConsumeLayoutClamp = function()
            -- A render writes the quest child's height, then UpdateThumb
            -- writes its quest-only clamp once. Wheel synchronization runs the
            -- same clamp inline. Fold completion can repaint without a render.
            if s.syncingItems or s.painting then return true end
            local pending = s.nativeClamp
            s.nativeClamp = false
            return s.finishingFold or pending
        end,
    })
    local function Paint() if not s.syncingItems then PaintScroll(s) end end
    s.barShownWrapper = GuardMethod(s, s.originalBarShown, Paint)
    s.barShowWrapper = GuardMethod(s, s.originalBarShow, Paint)
    s.barHideWrapper = GuardMethod(s, s.originalBarHide, Paint)
    bar.SetShown, bar.Show, bar.Hide = s.barShownWrapper, s.barShowWrapper, s.barHideWrapper
    s.thumbHeightWrapper = GuardMethod(s, s.originalThumbHeight, IgnoreGeometry)
    s.thumbClearWrapper = GuardMethod(s, s.originalThumbClear, IgnoreGeometry)
    s.thumbPointWrapper = GuardMethod(s, s.originalThumbPoint, IgnoreGeometry)
    thumb.SetHeight, thumb.ClearAllPoints, thumb.SetPoint = s.thumbHeightWrapper, s.thumbClearWrapper,
        s.thumbPointWrapper
    s.wheelWrapper = GuardMethod(s, s.originalWheel, function(_, delta) SetScroll(s, s.position - delta * 40) end)
    scroll:SetScript("OnMouseWheel", s.wheelWrapper)
    s.drag = GuardMethod(s, s.originalUpdate, function(self)
        local _, cursorY = GetCursorPosition()
        local free = scroll:GetHeight() - self:GetHeight()
        if free > 0 then
            SetScroll(s, s.startScroll + (s.startY - cursorY / self:GetEffectiveScale()) * ScrollRange(s) / free)
        end
    end)
    s.down = GuardMethod(s, s.originalDown, function(self)
        local _, cursorY = GetCursorPosition()
        s.startY, s.startScroll, s.dragging = cursorY / self:GetEffectiveScale(), s.position, true
        self:SetScript("OnUpdate", s.drag)
    end)
    s.up = GuardMethod(s, s.originalUp, function(self)
        s.dragging = false
        self:SetScript("OnUpdate", nil)
        PaintScroll(s)
    end)
    thumb:SetScript("OnMouseDown", s.down)
    thumb:SetScript("OnMouseUp", s.up)
    thumb:SetScript("OnUpdate", nil)

    -- Hooks persist on WoW frames, so install once and consult current state.
    if not quest._awpEllesmereHooks then
        quest._awpEllesmereHooks = true
        hooksecurefunc(quest, "SetHeight", function(self, height)
            local active = state
            if not active or active.quest ~= self then return end
            local questHeight = height > 1 and height or 0
            if active.questHeight ~= questHeight then
                active.questHeight = questHeight
                PositionContent(active)
            end
            active.nativeClamp = true
        end)
        hooksecurefunc(quest, "SetWidth", function(self, width)
            if state and state.quest == self and state.width ~= width then ScheduleLayout() end
        end)
        local function RefreshHover(self)
            if state and state.root == self then PaintScroll(state) end
        end
        root:HookScript("OnEnter", RefreshHover)
        root:HookScript("OnLeave", RefreshHover)
    end
    ObserveMotion(s, ui)
    if not observedSettings[eqt] then
        observedSettings[eqt] = true
        local function RefreshInset()
            if state and state.eqt == eqt then UpdateTextInset(state) end
        end
        for _, method in ipairs({ "RefreshCustom", "RefreshFonts" }) do
            if type(eqt[method]) == "function" then hooksecurefunc(eqt, method, RefreshInset) end
        end
    end
    UpdateTextInset(s)
    return true
end

-- ============================================================
-- Restoring the native tracker
-- ============================================================

local function Stop()
    local s = state
    if not s then return end
    state = nil
    geometryEvents:UnregisterEvent("PLAYER_REGEN_ENABLED")
    SetTrackerMotion(s, nil)
    s.releaseScroll()
    RestoreMethod(s.eqt, "CustomListHeight", s.heightWrapper, s.listHeight)
    RestoreMethod(s.bar, "SetShown", s.barShownWrapper, s.originalBarShown)
    RestoreMethod(s.bar, "Show", s.barShowWrapper, s.originalBarShow)
    RestoreMethod(s.bar, "Hide", s.barHideWrapper, s.originalBarHide)
    RestoreMethod(s.thumb, "SetHeight", s.thumbHeightWrapper, s.originalThumbHeight)
    RestoreMethod(s.thumb, "ClearAllPoints", s.thumbClearWrapper, s.originalThumbClear)
    RestoreMethod(s.thumb, "SetPoint", s.thumbPointWrapper, s.originalThumbPoint)
    if s.scroll:GetScript("OnMouseWheel") == s.wheelWrapper then s.scroll:SetScript("OnMouseWheel", s.originalWheel) end
    if s.thumb:GetScript("OnMouseDown") == s.down then s.thumb:SetScript("OnMouseDown", s.originalDown) end
    if s.thumb:GetScript("OnMouseUp") == s.up then s.thumb:SetScript("OnMouseUp", s.originalUp) end
    if s.thumb:GetScript("OnUpdate") == s.drag or s.thumb:GetScript("OnUpdate") == nil then
        s.thumb:SetScript("OnUpdate", s.originalUpdate)
    end
    container:Hide()
    container:SetParent(UIParent)
    s.quest:SetParent(s.questParent)
    s.scroll:SetScrollChild(s.quest)
    RestorePoints(s.quest, s.questPoints)
    s.content:Hide()
    s.scroll:SetVerticalScroll(math.min(s.position, math.max(0, s.questHeight - s.scroll:GetHeight())))
    s.refreshRows()
end

Host.PrepareModule = Custom.PrepareModule

function Host:GetContainerForModule(module) return self.moduleToContainerMap[module] end

function Host:SetModuleContainer(module, target)
    if target ~= Host.GetContainer() then return false end
    local started, reason = Start()
    if not started then
        attachmentFailure = reason; return false, reason
    end
    if self.moduleToContainerMap[module] == target then return true end
    Custom.Add(self, target, module)
    if #target.modules == 1 and NS.Internal.OverlapReview then NS.Internal.OverlapReview.Invalidate("ellesmereTracker") end
    attachmentFailure = nil
    module.isDirty = true
    ScheduleLayout()
    return true
end

local function RemoveModule(_, module)
    Custom.Remove(Host, container, module)
    if #container.modules == 0 then
        Stop()
        if NS.Internal.OverlapReview then NS.Internal.OverlapReview.Invalidate("ellesmereTracker") end
    else
        ScheduleLayout()
    end
end

function Host.RemoveModule(module) RemoveModule(container, module) end

function Host.UpdateAll() ScheduleLayout() end

function Host.GetStatus()
    return state and "attached" or "waiting", state and #container.modules or 0, attachmentFailure
end

function Host.NoteAttachmentFailure(reason) attachmentFailure = tostring(reason) end
