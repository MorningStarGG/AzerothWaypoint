-- ============================================================
-- Ellesmere custom tracker host
-- ============================================================
--
-- Places AWP guide modules alongside Ellesmere's own quest list.
-- The custom host owns its registration and native frame access.
-- Ellesmere retains its saved settings.

local NS = _G.AzerothWaypointNS

NS.Internal = NS.Internal or {}
NS.Internal.GuideTrackerViewer = NS.Internal.GuideTrackerViewer or {}

local Custom = NS.Internal.GuideTrackerViewer.CustomHost
local Host = { moduleToContainerMap = {} }
NS.Internal.GuideTrackerViewer.EllesmereHost = Host
local container, state, attachmentFailure
local motionSetters, motionAPI
local observedSettings = setmetatable({}, { __mode = "k" })
local readyCallbacks = {}
local combatEvents, pendingLayout, pendingRegistration

local function TrackerAPI()
    local ui = rawget(_G, "EllesmereUI")
    local module = ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIQuestTracker
    return ui, module, module and module.EQT
end

function Host.IsSelected()
    local _, module = TrackerAPI()
    if not module or type(module.UseCustomTracker) ~= "function" then return false end
    local ok, custom = pcall(module.UseCustomTracker)
    return ok and custom == true
end

function Host.GetRoot() return rawget(_G, "EUI_CustomQuestTracker") end

function Host.ReadViewerStyle()
    local ui, _, eqt = TrackerAPI()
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
    local file = eqt.GetFont and eqt.GetFont()
    if file and file ~= "" then
        local flags = ui.GetFontOutlineFlag and ui.GetFontOutlineFlag("questTracker")
        local shadow = ui.GetFontUseShadow and (ui.GetFontUseShadow("questTracker") and 1 or 0)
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
                sy = shadow and -shadow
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
    local _, _, eqt = TrackerAPI()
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
    local height = s.content:GetHeight()
    return height > 1 and math.max(0, height - s.scroll:GetHeight()) or 0
end

local function WaitForCombat()
    if not pendingLayout and not pendingRegistration then combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

local function HoldsSecureButtons(s)
    if not InCombatLockdown() then return false end
    local layer = s.eqt.CustomItemLayer
    if not layer or not layer:IsVisible() then return false end

    -- Both native button pools use this layer and marker. The separate
    -- quest-click overlay has no marker. Pools only grow during the session.
    local count = layer:GetNumChildren()
    if s.itemLayer ~= layer or s.itemLayerChildren ~= count then
        s.itemLayer, s.itemLayerChildren = layer, count
        local buttons = s.secureButtons
        wipe(buttons)
        for _, child in ipairs({ layer:GetChildren() }) do
            if not (child.IsForbidden and child:IsForbidden()) and child.questItem and child:IsProtected() then
                buttons[#buttons + 1] = child
            end
        end
    end
    for _, button in ipairs(s.secureButtons) do
        if button:IsVisible() then return true end
    end
    return false
end

local function IsTrackerFolded(s)
    -- The native header owns its per-character fold state. Read it during
    -- the native render, before Ellesmere computes the viewport height.
    if not s.character and s.charData then s.character = s.charData("questTracker") end
    local collapsed = s.character and s.character.ctCollapsed
    return collapsed and collapsed.all == true or false
end

local function PaintScroll(s)
    local range = ScrollRange(s)
    local track = math.max(0, s.bar:GetHeight())
    local mode = Config(s, "customScrollbar", "always")
    local shown = range > 0 and track > 0 and mode ~= "hidden"
        and (mode ~= "hover" or s.root:IsMouseOver() or s.dragging == true)
    if shown ~= s.bar:IsShown() then
        if shown then s.originalBarShow(s.bar) else s.originalBarHide(s.bar) end
    end
    local clamped = math.max(0, math.min(s.position, range))
    if clamped ~= s.position and HoldsSecureButtons(s) then
        WaitForCombat()
        pendingLayout = true
        s.scrollClampPending = true
        return
    end
    s.scrollClampPending = nil
    s.position = clamped
    if s.scroll:GetVerticalScroll() ~= s.position then
        s.painting = true
        s.scroll:SetVerticalScroll(s.position)
        s.painting = false
    end
    if not shown then return end

    local view = s.scroll:GetHeight()
    local height = math.min(track, math.max(20, track * view / math.max(s.content:GetHeight(), 1)))
    local offset = -(track - height) * s.position / range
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
    if HoldsSecureButtons(s) then return end
    s.position = math.max(0, math.min(position, ScrollRange(s)))
    s.syncingItems = true
    s.originalWheel(s.scroll, 0)
    s.syncingItems = false
    PaintScroll(s)
end

local function PositionContent(s)
    local inset = s.folded and 0 or s.guideHeight
    local listHeight = s.questHeight + inset
    local height = math.max(1, listHeight)
    local resize = s.content:GetHeight() ~= height
    local reanchor = s.questInset ~= inset
    if (resize or reanchor) and HoldsSecureButtons(s) then
        -- Resizing the scroll child can clamp even without a scroll request.
        WaitForCombat()
        pendingLayout, s.contentPending = true, true
        return
    end
    s.contentPending = nil
    s.appliedListHeight = listHeight
    if resize then s.content:SetHeight(height) end
    if reanchor then
        s.questInset = inset
        s.quest:ClearAllPoints()
        s.quest:SetPoint("TOPLEFT", s.content, "TOPLEFT", 0, -inset)
    end
    PaintScroll(s)
    return reanchor
end

local function ReadNativeLayout(s, height)
    local folded = IsTrackerFolded(s)
    local questHeight = height > 1 and height or 0
    local foldChanged = folded ~= s.folded
    if foldChanged then
        s.folded = folded
        if folded then
            if s.dragging then
                s.dragging = false
                s.thumb:SetScript("OnUpdate", nil)
            end
            local pad = NS.Internal.Controller
            if pad and pad.Leaving then
                for _, module in ipairs(container.modules) do pad.Leaving(module) end
            end
            container:Hide()
        else
            container:Show()
        end
    end
    if foldChanged or questHeight ~= s.questHeight then
        s.questHeight = questHeight
        PositionContent(s)
    end
end

local function Layout(s)
    if state ~= s then return end
    s.scheduled = false
    local width = s.quest:GetWidth()
    -- Reflow can push the native rows and their separately anchored buttons.
    -- Providers can still update counts in place without requesting layout.
    if InCombatLockdown() and (s.width ~= width or s.appliedTextInset ~= s.textInset or HoldsSecureButtons(s)) then
        WaitForCombat()
        pendingLayout = true
        return
    end
    s.width = width
    s.appliedTextInset = s.textInset
    if s.content:GetWidth() ~= width then s.content:SetWidth(width) end
    local height = Custom.Layout(container, width, s.textInset)
    local previousHeight = s.guideHeight
    s.guideHeight = height
    local contentPending = s.contentPending
    local insetChanged
    if height ~= previousHeight or contentPending then
        insetChanged = PositionContent(s)
    end
    if insetChanged or contentPending or (previousHeight > 0) ~= (height > 0) then
        s.refreshRows()
    elseif s.scrollClampPending then
        SetScroll(s, s.position)
    end
end

local function ScheduleLayout()
    local s = state
    if not s or s.scheduled or pendingLayout and InCombatLockdown() then return end
    s.scheduled = true
    C_Timer.After(0, function() Layout(s) end)
end

combatEvents = CreateFrame("Frame")
combatEvents:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    local rebuild, notify = pendingLayout, pendingRegistration
    pendingLayout, pendingRegistration = nil, nil
    if rebuild then ScheduleLayout() end
    if notify then
        for _, callback in ipairs(readyCallbacks) do callback() end
    end
end)

function Host.IsLayoutLocked()
    if not InCombatLockdown() then return false end
    WaitForCombat()
    pendingRegistration = true
    return true
end

function Host.RegisterReadyCallback(callback) readyCallbacks[#readyCallbacks + 1] = callback end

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

local function IsForbidden(frame)
    return frame.IsForbidden and frame:IsForbidden()
end

local function FindFrames(root)
    local scroll, bar, thumb
    local children = { root:GetChildren() }
    for index = 1, #children do
        local child = children[index]
        if not IsForbidden(child) and child:GetObjectType() == "ScrollFrame" and child:GetScrollChild() then
            if scroll then return end
            scroll = child
        end
    end
    if not scroll then return end
    for index = 1, #children do
        local child = children[index]
        if not IsForbidden(child) then
            local top, bottom
            for pointIndex = 1, child:GetNumPoints() do
                local point, relative, relativePoint = child:GetPoint(pointIndex)
                if relative == scroll then
                    if point == "TOPRIGHT" and relativePoint == "TOPRIGHT" then top = true end
                    if point == "BOTTOMRIGHT" and relativePoint == "BOTTOMRIGHT" then bottom = true end
                end
            end
            if top and bottom and child:GetNumChildren() == 1 then
                -- Identify the track by its anchors and drag thumb. Frame
                -- dimensions can differ slightly under UI scaling.
                local candidate = child:GetChildren()
                if candidate and not IsForbidden(candidate) and type(candidate:GetScript("OnMouseDown")) == "function"
                    and type(candidate:GetScript("OnMouseUp")) == "function" then
                    if bar then return end
                    bar, thumb = child, candidate
                end
            end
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
    local ui, _, eqt = TrackerAPI()
    -- The controller retries if the selected native tracker has yet to mount.
    if not root then return false end
    if not eqt or not ui or type(eqt.CustomListHeight) ~= "function" or type(eqt.Cfg) ~= "function"
        or type(ui.RefreshQuestTrackerRows) ~= "function" then
        return false, "Ellesmere's custom tracker layout is incompatible."
    end
    if IsForbidden(root) or root:IsProtected() then
        return false, "Ellesmere's custom tracker cannot be modified."
    end
    local scroll, quest, bar, thumb = FindFrames(root)
    if not scroll or not quest or not bar or not thumb or type(scroll:GetScript("OnMouseWheel")) ~= "function" then
        return false, "Ellesmere's quest viewport or scrollbar could not be identified."
    end
    if IsForbidden(quest) or scroll:IsProtected() or quest:IsProtected() or bar:IsProtected() or thumb:IsProtected() then
        return false, "Ellesmere's quest viewport or scrollbar cannot be modified."
    end
    local container = Host.GetContainer()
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
        charData = ui.CharData,
        questHeight = quest:GetHeight() > 1 and quest:GetHeight() or 0,
        guideHeight = 0,
        secureButtons = {},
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
    s.folded = IsTrackerFolded(s)
    state = s
    content:SetParent(scroll)
    content:Show()
    content:SetSize(quest:GetWidth(), math.max(quest:GetHeight(), 1))
    scroll:SetScrollChild(content)
    quest:SetParent(content)
    container:SetParent(content)
    container:ClearAllPoints()
    container:SetPoint("TOPLEFT")
    container:SetShown(not s.folded)

    -- These substitutions are confined to this unprotected addon-owned
    -- viewport. Ellesmere's private quest-only scroll calculations still run,
    -- but cannot overwrite the combined geometry or clamp to the quest range.
    -- The native fold, unlock preview and anchor all ask this one function for
    -- their target. Intermediate animation heights remain entirely native.
    s.heightWrapper = GuardMethod(s, s.listHeight, function(height)
        -- Keep the applied viewport while a content update is deferred.
        -- Ellesmere also passes other heights, including its maximum cap.
        if s.contentPending and height == s.questHeight then
            return s.listHeight(s.appliedListHeight)
        end
        return s.listHeight(height + (s.questInset or 0))
    end)
    eqt.CustomListHeight = s.heightWrapper
    -- Ellesmere checks this in its own renderer before applying visibility.
    -- Report our cached layout height alongside its native content.
    s.sectionsAny = eqt.SectionsAny
    if type(s.sectionsAny) == "function" then
        s.sectionsWrapper = GuardMethod(s, s.sectionsAny, function(...)
            if s.guideHeight > 0 then return true end
            return s.sectionsAny(...)
        end)
        eqt.SectionsAny = s.sectionsWrapper
    end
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
        local free = bar:GetHeight() - self:GetHeight()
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
    PositionContent(s)

    -- Hooks persist on WoW frames, so install once and consult current state.
    if not quest._awpEllesmereHooks then
        quest._awpEllesmereHooks = true
        hooksecurefunc(quest, "SetHeight", function(self, height)
            local active = state
            if not active or active.quest ~= self then return end
            ReadNativeLayout(active, height)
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
    pendingLayout = nil
    if not pendingRegistration then combatEvents:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    SetTrackerMotion(s, nil)
    s.releaseScroll()
    RestoreMethod(s.eqt, "CustomListHeight", s.heightWrapper, s.listHeight)
    if s.sectionsWrapper then RestoreMethod(s.eqt, "SectionsAny", s.sectionsWrapper, s.sectionsAny) end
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
    if target ~= Host.GetContainer() or Host.IsLayoutLocked() then return false end
    local started, reason = Start()
    if not started then
        if reason then Host.NoteAttachmentFailure(reason) end
        return false, reason
    end
    if self.moduleToContainerMap[module] == target then return true end
    Custom.Add(self, target, module)
    attachmentFailure = nil
    if #target.modules == 1 and NS.Internal.OverlapReview then NS.Internal.OverlapReview.Invalidate("ellesmereTracker") end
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

function Host.SupportsGuideOnlyVisibility()
    if state then return state.sectionsWrapper ~= nil and state.eqt.SectionsAny == state.sectionsWrapper end
    local eqt = rawget(_G, "EllesmereUIQuestTracker")
    return eqt ~= nil and type(eqt.SectionsAny) == "function"
end

function Host.NoteAttachmentFailure(reason)
    reason = tostring(reason)
    if reason == attachmentFailure then return end
    attachmentFailure = reason
    if NS.Internal.OverlapReview then NS.Internal.OverlapReview.Invalidate("ellesmereTracker") end
end
