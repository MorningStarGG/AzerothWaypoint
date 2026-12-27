local replaceMethod = dofile("tests/replace_method.lua")
local NativePath = dofile("tests/native_path.lua")
-- Run from the addon root with Lua 5.1. Exercises the real host against the
-- installed Ellesmere renderer, with only WoW frame/game services simulated.
local function expect(value, message) if not value then error(message, 2) end end
local pending, allFrames, config = {}, {}, { customMaxHeight = 160, customScrollbar = "always" }
local function flush()
    local count = 0
    while #pending > 0 do
        count = count + 1; expect(count < 100, "Unbounded layout scheduling")
        table.remove(pending, 1)()
    end
end
local Frame = {}
Frame.__index = Frame
function Frame:SetParent(parent)
    if self.parent then
        for index, child in ipairs(self.parent.children) do
            if child == self then
                table.remove(self.parent.children, index); break
            end
        end
    end
    self.parent = parent
    if parent then parent.children[#parent.children + 1] = self end
end

function Frame:GetParent() return self.parent end

function Frame:GetChildren() return unpack(self.children) end

function Frame:GetNumChildren() return #self.children end

function Frame:GetObjectType() return self.kind end

function Frame:SetWidth(width) self.width = width end

function Frame:SetHeight(height) self.height = height end

function Frame:SetSize(width, height)
    self:SetWidth(width); self:SetHeight(height)
end

function Frame:GetWidth() return self.width or 0 end

function Frame:GetHeight()
    if self.kind == "ScrollFrame" then
        return math.max(0, self.parent:GetHeight() - 32 - (self.parent.hdrX or 0) - (self.parent.listGap or 0))
    end
    return self.height or 0
end

function Frame:GetSize() return self:GetWidth(), self:GetHeight() end

function Frame:SetPoint(...) self.points[#self.points + 1] = { ... } end

function Frame:ClearAllPoints() self.points = {} end

function Frame:GetPoint(index) return unpack(self.points[index] or {}) end

function Frame:GetNumPoints() return #self.points end

function Frame:SetScript(key, fn) self.scripts[key] = fn end

function Frame:GetScript(key) return self.scripts[key] end

function Frame:RegisterEvent(event) self.events[event] = true end

function Frame:UnregisterEvent(event) self.events[event] = nil end

function Frame:HookScript(key, fn)
    local original = self:GetScript(key)
    self:SetScript(key, function(...)
        if original then original(...) end; fn(...)
    end)
end

function Frame:Show() self.shown = true end

function Frame:Hide() self.shown = false end

function Frame:SetShown(value) if value then self:Show() else self:Hide() end end

function Frame:IsShown() return self.shown end

function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end

function Frame:IsProtected() return self.protected == true end

function Frame:IsMouseOver() return self.hovered == true end

function Frame:SetScrollChild(child)
    self.scrollChild = child; child:SetParent(self)
end

function Frame:GetScrollChild() return self.scrollChild end

function Frame:SetVerticalScroll(value) self.offset = value end

function Frame:GetVerticalScroll() return self.offset or 0 end

function Frame:GetEffectiveScale() return 1 end

function Frame:SetMouseMotionEnabled() end

local function create(kind, name, parent)
    local frame = setmetatable({ kind = kind, children = {}, scripts = {}, points = {}, events = {}, shown = true },
        Frame)
    allFrames[#allFrames + 1] = frame
    frame:SetParent(parent)
    if name then _G[name] = frame end
    return frame
end
local function fire(event)
    for _, frame in ipairs(allFrames) do if frame.events[event] then frame.scripts.OnEvent(frame, event) end end
end
_G.CreateFrame, _G.UIParent = create, create("Frame")
_G.wipe = function(tbl) for key in pairs(tbl) do tbl[key] = nil end end
_G.C_Timer = { After = function(_, callback) pending[#pending + 1] = callback end }
local hooks = 0
_G.hooksecurefunc = function(object, method, callback)
    hooks = hooks + 1
    local original = object[method]
    object[method] = function(...)
        local results = { original(...) }; callback(...); return unpack(results)
    end
end
local combat = false
_G.InCombatLockdown = function() return combat end
local cursorY = 100
_G.GetCursorPosition = function() return 0, cursorY end
local selected = true
local character = { ctCollapsed = {}, ctDoneOpen = {} }
_G.EllesmereUI = {
    _ModuleNS = { EllesmereUIQuestTracker = { UseCustomTracker = function() return selected end } },
    ReapplyOwnAnchor = function(key) expect(key == "EQT_Tracker", "Moved an unrelated frame") end,
    GetFontOutlineFlag = function() return "OUTLINE" end,
    GetFontUseShadow = function() return true end,
    CharData = function(field)
        assert(field == "questTracker"); return character
    end,
}
local root = create("Frame", "EUI_CustomQuestTracker", UIParent)
root:SetSize(260, 160)
create("Frame", nil, root) -- unanchored non-tracker child
local scroll = create("ScrollFrame", nil, root)
local quest = create("Frame", nil, scroll)
quest:SetSize(238, 80)
quest:SetPoint("TOPLEFT", scroll)
scroll:SetScrollChild(quest)
local bar = create("Frame", nil, root)
bar:SetWidth(3.0000224113464); bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT")
bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 5)
function bar:GetHeight() return math.max(0, scroll:GetHeight() - (self.points[2] and self.points[2][5] or 0)) end

local thumb = create("Frame", nil, bar)
thumb:SetHeight(20)
thumb:SetScript("OnMouseDown", function() end)
thumb:SetScript("OnMouseUp", function() end)
local visibilityWrites, thumbHeightWrites, thumbClears, thumbAnchors = 0, 0, 0, 0
function bar:Show()
    visibilityWrites = visibilityWrites + 1
    Frame.Show(self)
end

function bar:Hide()
    visibilityWrites = visibilityWrites + 1
    Frame.Hide(self)
end

function thumb:SetHeight(height)
    thumbHeightWrites = thumbHeightWrites + 1
    Frame.SetHeight(self, height)
end

function thumb:ClearAllPoints()
    thumbClears = thumbClears + 1
    Frame.ClearAllPoints(self)
end

function thumb:SetPoint(...)
    thumbAnchors = thumbAnchors + 1
    Frame.SetPoint(self, ...)
end

local function expectThumb(message)
    local viewport, content = scroll:GetHeight(), scroll:GetScrollChild():GetHeight()
    local track = bar:GetHeight()
    local height = math.min(track, math.max(20, track * viewport / content))
    local offset = -(track - height) * scroll:GetVerticalScroll() / (content - viewport)
    local point, relative, relativePoint, x, y = thumb:GetPoint(1)
    expect(thumb:GetHeight() == height and thumb:GetNumPoints() == 1
        and point == "TOP" and relative == bar and relativePoint == "TOP" and x == 0 and y == offset, message)
end

local interactionRefreshes, renders = 0, 0
local syncNativeButtons
local function nativeWheel(_, delta)
    -- These are intentionally quest-only calculations. The host must preserve
    -- the interaction work but replace their geometry, including empty quests.
    local range = math.max(0, quest:GetHeight() - scroll:GetHeight())
    bar:SetShown(range > 0)
    scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScroll() - delta * 40, range)))
    if range > 0 then
        thumb:SetHeight(40); thumb:ClearAllPoints(); thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    end
    interactionRefreshes = interactionRefreshes + 1
    if syncNativeButtons then syncNativeButtons() end
end
scroll:SetScript("OnMouseWheel", nativeWheel)
local originalRootHeight = root.SetHeight
local originalBarShown, originalThumbPoint = bar.SetShown, thumb.SetPoint
local nativeRefresh, lastQuestHeight = nil, 80
_G.EllesmereUIQuestTracker = {
    Cfg = function(key) return config[key] end,
    GetFont = function() return "EllesmereQuest.ttf" end,
    RefreshFonts = function() end,
    CustomListHeight = function(y) return EllesmereUI._unlockActive and 160 or math.min(24 + y + (y > 0 and 8 or 0), 160) end,
}
EllesmereUI._ModuleNS.EllesmereUIQuestTracker.EQT = EllesmereUIQuestTracker
EllesmereUI.RefreshQuestTrackerRows = function() C_Timer.After(0, function() assert(nativeRefresh)(lastQuestHeight) end) end
local forever = true
_G.AzerothWaypointNS = { Internal = {}, IsWoWForever = function() return forever end }
assert(loadfile("integrations/guides/viewer_custom_host.lua"))()
assert(loadfile("integrations/guides/viewer_ellesmere.lua"))()
local host = AzerothWaypointNS.Internal.GuideTrackerViewer.EllesmereHost
local target = host.GetContainer()
expect(host.IsSelected(), "Custom host not detected")
local styleChanges = 0
host.WatchViewerStyle(function() styleChanges = styleChanges + 1 end)
local matched = host.ReadViewerStyle().fonts
expect(matched.heading.file == "EllesmereQuest.ttf" and matched.heading.size == 12
    and matched.body.size == 10 and matched.body.sa == 1, "Did not read the real tracker namespace")
config.objectiveFontSize = 16
EllesmereUIQuestTracker.RefreshFonts()
expect(styleChanges == 1 and host.ReadViewerStyle().fonts.body.size == 16, "Did not observe the tracker font API")
config.objectiveFontSize = nil
selected = false; expect(not host.IsSelected(), "Selected custom host in skin-only mode"); selected = true
local function module(height, order)
    local result = create("Frame", nil, UIParent)
    result.uiOrder, result.fullHeight, result.updates = order, height, 0
    function result:SetContainer(value)
        self.parentContainer = value; self:SetParent(value)
    end

    function result:Update()
        self.updates = self.updates + 1
        self.isDirty = false; self:SetHeight(self.fullHeight)
        self:SetShown(self.fullHeight > 0)
        return self.fullHeight
    end

    return result
end
nativeRefresh = function(height)
    renders = renders + 1
    quest:SetWidth(238); quest:SetHeight(math.max(height, 1))
    lastQuestHeight = height
    root:SetHeight(EllesmereUIQuestTracker.CustomListHeight(height))
    nativeWheel(scroll, 0)
end
local a, b = module(70, 2), module(50, 2.1)
_G.EUI_CustomQuestTracker = nil
expect(not host:SetModuleContainer(a, target) and scroll:GetScrollChild() == quest,
    "Attachment before Ellesmere initialization modified content")
_G.EUI_CustomQuestTracker = root
expect(host:SetModuleContainer(a, target), "First module did not attach")
expect(host:SetModuleContainer(b, target), "Second module did not attach")
flush()
expect(scroll:GetScrollChild() ~= quest and quest:GetParent() == scroll:GetScrollChild(),
    "Quest content was not composed")
expect(target:GetParent() == scroll:GetScrollChild(), "Guides are outside the shared scrolling area")
expect(scroll:GetScrollChild():GetHeight() == 212 and root:GetHeight() == 160, "Combined height/max-height incorrect")
expect(a:GetPoint(1) == "TOPLEFT" and b.points[1][5] == -76, "Provider order/placement incorrect")
expect(quest.points[1][5] == -132, "Quest rows were not offset below the guides")
expect(bar:IsShown(), "Combined content did not get a scrollbar")
expectThumb("Initial attachment did not paint the thumb")
expect(math.abs(a.blockOffsetX - 27.4) < 0.001, "Guide text did not match the native quest title column")
combat = true
config.customQuestIcons = "none"
EllesmereUIQuestTracker.RefreshFonts(); flush()
expect(math.abs(a.blockOffsetX - 27.4) < 0.001, "Guide geometry changed in combat")
combat = false
fire("PLAYER_REGEN_ENABLED"); flush()
expect(a.blockOffsetX == 20, "Removing native icons did not retain the guide checkbox gutter")
config.customQuestIcons, config.titleFontSize = "dynamic", 16
EllesmereUIQuestTracker.RefreshFonts(); flush()
expect(math.abs(a.blockOffsetX - 32.6) < 0.001, "Guide text did not follow the resized native icon column")
local oldRenders, oldUpdates = renders, a.updates + b.updates
scroll:GetScript("OnMouseWheel")(scroll, -2)
local custom = AzerothWaypointNS.Internal.GuideTrackerViewer.CustomHost
scroll:SetVerticalScroll(15)
expect(scroll:GetVerticalScroll() == 15, "External scroll was overwritten")
custom.SetScrollOffset(scroll, 80)
expect(scroll:GetVerticalScroll() == 80, "Wheel clamped to Ellesmere's smaller quest-only range")
expect(renders == oldRenders and a.updates + b.updates == oldUpdates, "Scrolling rebuilt guide/quest content")
expect(interactionRefreshes >= 2, "Native item-button/click-overlay refresh was bypassed")
local itemLayer = create("Frame", nil, UIParent)
local held = create("Button", nil, itemLayer)
held.protected, held.questItem = true, true
EllesmereUIQuestTracker.CustomItemLayer = itemLayer
held:Show()
combat = true
scroll:SetVerticalScroll(10)
custom.SetScrollOffset(scroll, 17)
expect(scroll:GetVerticalScroll() == 80, "Combat scroll moved past an active secure item")
local heldInset = quest.points[1][5]
local heldUpdates = a.updates
a.fullHeight, a.isDirty = 105, true
target:MarkDirty(); flush()
expect(quest.points[1][5] == heldInset and a.updates == heldUpdates,
    "Guide reflow moved the quest item column during combat")
target:MarkDirty()
expect(#pending == 0, "Combat hold kept scheduling guide layouts")
held:Hide()
custom.SetScrollOffset(scroll, 12)
expect(scroll:GetVerticalScroll() == 12, "Combat blocked scrolling without a visible secure item")
combat = false
fire("PLAYER_REGEN_ENABLED"); flush()
expect(quest.points[1][5] == heldInset - 35 and a.updates == heldUpdates + 1,
    "Guide geometry did not recover after combat")
a.fullHeight, a.isDirty = 70, true
target:MarkDirty(); flush()
oldUpdates = a.updates + b.updates
custom.SetScrollOffset(scroll, 80)
local combinedContent, heightWrites = scroll:GetScrollChild(), 0
local originalCombinedHeight = combinedContent.SetHeight
function combinedContent:SetHeight(height)
    heightWrites = heightWrites + 1
    originalCombinedHeight(self, height)
end

local beforeInteractions = interactionRefreshes
local beforeVisibility, beforeHeight = visibilityWrites, thumbHeightWrites
local beforeClear, beforeAnchor = thumbClears, thumbAnchors
for index = 1, 100 do nativeRefresh(80) end
expect(heightWrites == 0 and #pending == 0, "Same-height quest renders touched combined geometry")
expect(visibilityWrites == beforeVisibility and thumbHeightWrites == beforeHeight and thumbClears == beforeClear
    and thumbAnchors == beforeAnchor, "Same-height quest renders repainted unchanged scrollbar geometry")
expect(interactionRefreshes == beforeInteractions + 100, "Quest renders skipped native interaction updates")
expect(a.updates + b.updates == oldUpdates, "Unchanged native refresh rebuilt guide rows")
expect(scroll:GetVerticalScroll() == 80, "Native refresh reset combined scroll position")
custom.SetScrollOffset(scroll, 70)
expect(thumbHeightWrites == beforeHeight and thumbClears == beforeClear + 1 and thumbAnchors == beforeAnchor + 1,
    "Changing the scroll offset did not move only the thumb")
expectThumb("Scrolling positioned the thumb incorrectly")
custom.SetScrollOffset(scroll, 80)
nativeRefresh(0)
expect(heightWrites == 1 and #pending == 0, "A quest-only height change queued a guide layout")
expect(scroll:GetScrollChild():GetHeight() == 132 and scroll:GetVerticalScroll() == 4,
    "Empty quest list broke guide content or clamping")
expectThumb("Content resize left the thumb geometry stale")
quest:SetWidth(230)
expect(#pending == 1, "A real native width change did not request layout")
flush()
expect(a:GetWidth() == 230 and b:GetWidth() == 230, "The guides did not receive the new native width")
quest:SetWidth(238); flush()
a.fullHeight, a.isDirty = 300, true
target:MarkDirty(); flush()
expect(scroll:GetScrollChild():GetHeight() == 362 and root:GetHeight() == 160, "Guide-only overflow incorrect")
scroll:GetScript("OnMouseWheel")(scroll, -2)
expect(scroll:GetVerticalScroll() == 84, "Guide-only scrolling clamped to zero")
-- A short tracker can have overflow even when the track has no usable drag
-- distance. Keep wheel scrolling and clamp the thumb to the visible track.
root:SetHeight(50)
root:GetScript("OnEnter")(root)
expect(thumb:GetHeight() == bar:GetHeight() and thumb:GetHeight() < 20,
    "A short scrollbar thumb exceeded the track")
local shortOffset = scroll:GetVerticalScroll()
thumb:GetScript("OnMouseDown")(thumb)
cursorY = cursorY - 10; thumb:GetScript("OnUpdate")(thumb)
expect(scroll:GetVerticalScroll() == shortOffset, "A full-track thumb moved with no drag distance")
thumb:GetScript("OnMouseUp")(thumb)
root:SetHeight(36)
root:GetScript("OnEnter")(root)
expect(not bar:IsShown() and custom.GetScrollRange(scroll) > 0, "A zero-height track broke the scroll range")
root:SetHeight(160)
root:GetScript("OnEnter")(root)
thumb:GetScript("OnMouseDown")(thumb)
local dragStart = scroll:GetVerticalScroll()
local travel = bar:GetHeight() - thumb:GetHeight()
cursorY = cursorY - travel * 0.25; thumb:GetScript("OnUpdate")(thumb)
expect(math.abs(scroll:GetVerticalScroll() - math.min(custom.GetScrollRange(scroll),
        dragStart + custom.GetScrollRange(scroll) * 0.25)) < 0.00001,
    "Thumb drag did not use the actual track height")
thumb:GetScript("OnMouseUp")(thumb)
config.customScrollbar = "hidden"; root:GetScript("OnEnter")(root)
expect(not bar:IsShown(), "Ignored Ellesmere hidden-scrollbar setting")
config.customScrollbar = "hover"; root.hovered = true; root:GetScript("OnEnter")(root)
expect(bar:IsShown(), "Hover scrollbar did not appear")
expectThumb("Showing the bar left the thumb geometry stale")
root.hovered = false; root:GetScript("OnLeave")(root)
expect(not bar:IsShown(), "Hover scrollbar did not disappear")
beforeVisibility = visibilityWrites
root:GetScript("OnLeave")(root)
expect(visibilityWrites == beforeVisibility, "An already-hidden hover bar hid again")
root:Hide(); expect(not target:IsVisible(), "Guide region ignored tracker visibility")
root:Show()
root:SetHeight(113); expect(root:GetHeight() == 113, "Intermediate fold height was overwritten")
EllesmereUI._unlockActive = true; nativeRefresh(0)
expect(root:GetHeight() == 160, "Unlock preview ignored configured height")
EllesmereUI._unlockActive = false
host.RemoveModule(a); flush()
expect(host:GetContainerForModule(a) == nil and host:GetContainerForModule(b) == target,
    "Removing one provider detached the other")
expect(root:GetHeight() == 88, "Combined region did not shrink after provider removal")
local hooked = hooks
host.RemoveModule(b); flush()
expect(scroll:GetScrollChild() == quest and quest:GetParent() == scroll, "Did not restore original quest content")
expect(root.SetHeight == originalRootHeight, "Did not restore native geometry methods")
expect(bar.SetShown == originalBarShown and thumb.SetPoint == originalThumbPoint,
    "Did not restore native scrollbar methods")
expect(scroll:GetScript("OnMouseWheel") == nativeWheel, "Did not restore original wheel callback")
expect(not target:IsShown() and host:GetContainerForModule(b) == nil, "Last detach retained visible guide content")
thumb:SetHeight(7)
thumb:ClearAllPoints()
thumb:SetPoint("BOTTOM", bar, "BOTTOM", 0, 12)
config.customScrollbar = "always"
expect(host:SetModuleContainer(a, target), "Reattachment failed"); flush()
expect(hooks == hooked and target:GetParent():IsShown(), "Reattachment duplicated hooks or left content hidden")
expectThumb("Reattachment retained native track geometry")
-- Detach with a pending callback and immediately reattach: old work is stale.
a.isDirty = true; target:MarkDirty(); host.RemoveModule(a)
host:SetModuleContainer(b, target); flush()
expect(host:GetContainerForModule(a) == nil and host:GetContainerForModule(b) == target,
    "Stale callback resurrected a detached provider")
host.RemoveModule(b); flush()

-- Later third-party hooks keep their place in the chain. Our retained
-- wrappers must become transparent once this host detaches.
host:SetModuleContainer(a, target); flush()
local savedScroll, savedThumbHeight, savedBarHide = scroll.SetVerticalScroll, thumb.SetHeight, bar.Hide
local laterScroll = function(self, value) return savedScroll(self, value) end
local laterHeight = function(self, value) return savedThumbHeight(self, value) end
local laterHide = function(self) return savedBarHide(self) end
scroll.SetVerticalScroll, thumb.SetHeight, bar.Hide = laterScroll, laterHeight, laterHide
host.RemoveModule(a); flush()
expect(scroll.SetVerticalScroll == laterScroll and thumb.SetHeight == laterHeight and bar.Hide == laterHide,
    "Detach removed another addon's later hook")
scroll:SetVerticalScroll(7); thumb:SetHeight(13); bar:Hide()
expect(scroll:GetVerticalScroll() == 7 and thumb:GetHeight() == 13 and not bar:IsShown(),
    "A retained inactive wrapper still controlled the native tracker")

-- Pools must belong to the guide module/block, never Blizzard's manager.
_G.ObjectiveTrackerManager = {
    AcquireFrame = function() error("Acquired from Blizzard's shared pool") end,
    ReleaseFrame = function() error("Released into Blizzard's shared pool") end,
}
_G.CreateFramePoolCollection = function()
    local pools = {}
    return {
        GetOrCreatePool = function(_, kind, parent, template)
            local pool = pools[template]
            if not pool then
                local free, active = {}, {}
                pool = {
                    Acquire = function()
                        local result = table.remove(free)
                        local isNew = result == nil
                        result = result or create(kind, nil, parent)
                        active[result] = true
                        return result, isNew
                    end
                }
                pool.Release = function(_, result)
                    expect(active[result], "Released an object to the wrong private pool")
                    active[result] = nil; free[#free + 1] = result; result:Hide(); result:ClearAllPoints()
                end
                pools[template] = pool
            end
            return pool
        end,
        Release = function(_, result) pools[result.template]:Release(result) end,
    }
end
host.PrepareModule(a)
a.blockTemplate, a.lineTemplate = "ObjectiveTrackerAnimBlockTemplate", "QuestObjectiveLineTemplate"
a.ContentsFrame = create("Frame", nil, a)
local block = a:AcquireFrame(a.blockTemplate)
block.parentModule, block.usedLines, block.id = a, {}, "step"
function block:GetExistingLine(key) return self.usedLines[key] end

local line = block:GetLine(1)
expect(line.parentBlock == block and line.used and line:GetParent() == block,
    "Private line initialization differs from native contract")
block:FreeLine(line)
expect(block:GetLine(2) == line and line.objectiveKey == 2, "Private line pool did not reuse its row")
function block:Free() for _, value in pairs(self.usedLines) do self:FreeLine(value) end end

a.usedBlocks = { [a.blockTemplate] = { step = block } }
a.RemoveBlockFromCache = function(_, value, fromFree)
    expect(value == block and fromFree, "Block cache removal contract changed")
end
a.OnFreeBlock = function() end
a:FreeBlock(block)
expect(a.usedBlocks[a.blockTemplate].step == nil and not block:IsShown(), "Private block was not freed")
expect(a:AcquireFrame(a.blockTemplate) == block, "Private module pool did not reuse its block")

-- Normal host selection: custom Ellesmere > Blizzard, KT still preferred.
local gw2Selected = false
local gw2 = { IsSelected = function() return gw2Selected end, RegisterReadyCallback = function() end }
AzerothWaypointNS.Internal.GuideTrackerViewer.GW2UIHost = gw2
assert(loadfile("integrations/guides/viewer_host.lua"))()
local sharedHost = AzerothWaypointNS.Internal.GuideTrackerViewer.Host
expect(sharedHost.GetHostID() == "ellesmere" and not sharedHost.IsBlizzardHost(), "Custom host selection failed")
expect(sharedHost.GetManager() == host and sharedHost.GetTrackerFrame() == target, "Selected the wrong manager/container")
local _, _, warning = sharedHost.GetDockingSupportStatus()
expect(not warning, "Custom Ellesmere host inherited Blizzard's native warning")
selected = false
expect(sharedHost.GetHostID() == "blizzard" and sharedHost.IsBlizzardHost(),
    "Skin-only mode did not retain native docking")
selected = true
_G.KT_ObjectiveTrackerFrame = create("Frame")
expect(sharedHost.GetHostID() == "kaliel" and not sharedHost.IsEllesmereHost(), "Ellesmere stole KT host priority")
_G.KT_ObjectiveTrackerFrame = nil

forever = false
selected = false
_G.ObjectiveTrackerFrame, _G.ObjectiveTrackerManager = create("Frame"), {}
expect(sharedHost.IsBlizzardHost() and sharedHost.GetTrackerFrame() == ObjectiveTrackerFrame
    and sharedHost.GetManager() == ObjectiveTrackerManager, "Retail skin-only lost Blizzard docking")
assert(loadfile("core/scheduling.lua"))()
_G.QuestObjectiveTracker = create("Frame", nil, ObjectiveTrackerFrame)
QuestObjectiveTracker:SetWidth(260)
local nativeGuide = create("Frame", nil, ObjectiveTrackerFrame)
nativeGuide.parentContainer = ObjectiveTrackerFrame
nativeGuide.MarkDirty = function(self) self.updates = (self.updates or 0) + 1 end
sharedHost.ApplyNativeModuleWidth(nativeGuide)
expect(nativeGuide:GetWidth() == 260, "Retail Viewer missed the permanent native quest width")
combat = true
QuestObjectiveTracker:SetWidth(310)
fire("EDIT_MODE_LAYOUTS_UPDATED"); flush()
expect(nativeGuide:GetWidth() == 260, "Native Viewer resized in combat")
combat = false
fire("PLAYER_REGEN_ENABLED"); flush()
expect(nativeGuide:GetWidth() == 310 and nativeGuide.updates == 1, "Native Viewer missed the deferred width")
fire("EDIT_MODE_LAYOUTS_UPDATED"); flush()
expect(nativeGuide.updates == 1, "Unchanged native width rebuilt the Viewer")
_G.issecretvalue = function(value) return value == 310 end
sharedHost.ApplyNativeModuleWidth(nativeGuide)
expect(nativeGuide:GetWidth() == 240, "A restricted quest width did not use the fallback")
_G.issecretvalue = nil
selected = true
expect(sharedHost.GetAttachmentAvailability() and sharedHost.IsEllesmereHost()
    and sharedHost.GetTrackerFrame() == target and sharedHost.GetManager() == host,
    "Retail custom tracker did not select the shared adapter")
expect(not select(3, sharedHost.GetDockingSupportStatus())
    and AzerothWaypointNS.GetObjectiveTrackerVisibilityStatus().frame == root,
    "Retail diagnostics lost the custom tracker")

assert(loadfile("integrations/guides/viewer_controller.lua"))()
local viewerController = AzerothWaypointNS.Internal.GuideTrackerViewer.CreateViewerController({
    isEnabled = function() return true end,
    createModule = function() return b end,
})
local retry
C_Timer.NewTicker = function(_, callback)
    retry = { callback = callback, Cancel = function(self) self.cancelled = true end }
    return retry
end
_G.EUI_CustomQuestTracker = nil
expect(not viewerController:Attach() and retry and scroll:GetScrollChild() == quest,
    "Retail login did not wait for the native viewport")
_G.EUI_CustomQuestTracker = root
retry.callback(retry); flush()
expect(viewerController:IsAttached() and retry.cancelled, "Retail login did not attach when the viewport arrived")
combat = true
viewerController:Detach()
expect(host:GetContainerForModule(b) == target, "Detached the Retail guide in combat")
combat = false
fire("PLAYER_REGEN_ENABLED"); flush()
expect(host:GetContainerForModule(b) == nil and scroll:GetScrollChild() == quest,
    "Leaving combat failed to restore the Retail viewport")
C_Timer.NewTicker = nil
combat = true
expect(not viewerController:Attach() and scroll:GetScrollChild() == quest, "Attached a new Retail viewport in combat")
combat = false
fire("PLAYER_REGEN_ENABLED"); flush()
expect(viewerController:IsAttached(), "Retail attachment did not resume after combat")
expect(
    not host.SupportsGuideOnlyVisibility() and select(2, sharedHost.GetDockingSupportStatus()):find("can hide", 1, true),
    "Missing sections check was not reported as a visibility limitation")
viewerController:Detach(); flush()
gw2Selected = true
selected = false
expect(sharedHost.GetHostID() == "gw2ui" and sharedHost.GetManager() == gw2,
    "Stock mode displaced the active dedicated tracker")
selected = true
_G.KT_ObjectiveTrackerFrame = create("Frame")
expect(sharedHost.GetHostID() == "kaliel", "Retail custom tracker changed Kaliel's priority")
_G.KT_ObjectiveTrackerFrame, gw2Selected, forever = nil, false, true

local originalChildren = replaceMethod(root, "GetChildren", function() error("test frame discovery failure") end)
expect(not sharedHost.TryRegisterOnce(host, b, target)
    and select(3, host.GetStatus()):find("test frame discovery failure"),
    "Registration swallowed its attachment error without retaining diagnostics")
root.GetChildren = originalChildren

-- An unsupported/protected hierarchy must remain completely untouched.
root.protected = true
expect(not host:SetModuleContainer(b, target) and scroll:GetScrollChild() == quest, "Modified a protected tracker")
root.protected = false
thumb.protected = true
expect(not host:SetModuleContainer(b, target) and scroll:GetScrollChild() == quest, "Modified a protected scrollbar")
thumb.protected = false
bar:ClearAllPoints(); bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT")
expect(not host:SetModuleContainer(b, target) and select(3, host.GetStatus()):find("scrollbar"),
    "Unsupported hierarchy did not expose its attachment failure")
bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 5)

-- Run the installed renderer's actual body to catch ordering assumptions.
local addonPath = NativePath(arg[1] or "forever", "EllesmereUIQuestTracker")
local file = io.open(addonPath .. "/EllesmereUIQuestTracker_Custom.lua", "r")
if file then
    local source = file:read("*a"); file:close()
    local body = assert(source:match("local function Render%(%)%s*(.-)\nend%s*\n%s*%-%- A fold"),
        "Installed Render body changed")
    local function noop() end
    local text = { SetText = function(self, value) self.value = value end }
    local sourceHeight, itemViewportHeight, itemScrollOffset = 0, nil, nil
    ---@type boolean|string, boolean
    local visibilitySetting, blocked = true, false
    local questLayouts = 0
    local environment = setmetatable({
        frame = root,
        child = quest,
        Cfg = EllesmereUIQuestTracker.Cfg,
        EQT = EllesmereUIQuestTracker,
        Ring = { Prey = { Begin = noop, End = noop } },
        EDGE = { Begin = noop, AnyItem = function() return false end },
        LIST_TOP = 19,
        FOCUS_GAP = 3,
        focus = {},
        SyncQuestCard = noop,
        HideOverlay = noop,
        HoverWanted = function() return false end,
        wipe = function(value) for key in pairs(value) do value[key] = nil end end,
        prevObj = {},
        timerEnd = {},
        GetTime = function() return 0 end,
        C_QuestLog = {
            GetQuestTimers = function() return {} end,
            GetNumQuestLogEntries = function() return 0, 0 end,
            GetMaxNumQuestsCanAccept = function() return 35 end
        },
        C_TradeSkillUI = { GetRecipesTracked = function() return {} end },
        BuildList = function() questLayouts = questLayouts + 1 end,
        CharDB = function() return character end,
        PAD = 8,
        BAR_GAP = 6,
        OBJ_IND = 10,
        HEADER_H = 24,
        HEIGHT_MIN = 100,
        DEF_HEIGHT = 450,
        DEF_WIDTH = 260,
        UNLOCK_KEY = "EQT_Tracker",
        order = {},
        lines = {},
        items = {},
        ZoneRGB = function() return 1, 1, 1 end,
        AddRecipes = function(y) return y + sourceHeight end,
        header = { count = text, toggle = text, fitToggle = noop },
        UpdateThumb = function() nativeWheel(scroll, 0) end,
        UpdateVisibility = noop,
        SyncFilterToggle = noop,
        KeepRows = function() return false end,
        ArmTick = noop,
        cdRegistered = false,
        SyncItems = function()
            itemViewportHeight = scroll:GetScrollChild():GetHeight()
            itemScrollOffset = scroll:GetVerticalScroll()
        end,
    }, { __index = _G })
    syncNativeButtons = environment.SyncItems
    local function LoadNative(code, name)
        return setfenv(assert(loadstring(code, name)), environment)()
    end
    local defaults = {}
    for _, name in ipairs({ "AddSections", "SectionsAny", "KeptVisible" }) do
        defaults[#defaults + 1] = assert(source:match("(function EQT%." .. name .. "%([^\n]+)"),
            "Installed Forever renderer missing " .. name)
    end
    LoadNative(table.concat(defaults, "\n"), "installed Ellesmere Forever defaults")
    LoadNative(assert(source:match("(EQT%.CustomListHeight = function%(y%).-\n    end)"),
        "Installed CustomListHeight changed"), "installed Ellesmere list height")
    EllesmereUIQuestTracker.FollowMaxH = function() end
    EllesmereUIQuestTracker.HeaderDockBegin = noop
    EllesmereUIQuestTracker.HeaderDockEnd = noop
    root.hdrX, root.keptPush, root.listGap = 0, 0, 0
    EllesmereUIQuestTracker.objFold = {}
    EllesmereUIQuestTracker.RefitChrome = noop
    local visibility = assert(source:match("function UpdateVisibility%(%)%s*(.-)\nend"))
    environment.Blocked = function() return blocked end
    EllesmereUI.EvalVisibility = function() return visibilitySetting end
    EllesmereUI.InvalidateMouseoverTarget = noop
    EllesmereUIQuestTracker.DB = function() return config end
    root.SetAlpha = function(self, value) self.alpha = value end
    environment.C_TradeSkillUI.GetRecipesTracked = function() return sourceHeight > 0 and { 42 } or {} end
    environment.UpdateVisibility = LoadNative("return function() " .. visibility .. " end",
        "installed Ellesmere visibility")
    local render = LoadNative("return function()\n" .. body .. "\nend", "installed Ellesmere Render")
    nativeRefresh = function() render() end
    environment.Queue = EllesmereUI.RefreshQuestTrackerRows
    local toggleCollapsed = assert(source:match("(local function ToggleCollapsed%(key, line%).-\nend)"))
    local headerClick = assert(source:match('header:SetScript%("OnClick", (function%(%) ToggleCollapsed%("all"%) end)%)'))
    LoadNative(toggleCollapsed .. "\nheaderClick = " .. headerClick, "installed Ellesmere header click")
    local complete
    local function NativeFold(frame, _, height, done, snap)
        complete = function()
            frame:SetHeight(height)
            done(frame)
        end
        return snap == nil
    end
    local motion = { Fold = NativeFold }
    local setters = setmetatable({}, {
        __newindex = function(list, index, setter)
            rawset(list, index, setter)
            setter(motion)
        end
    })
    EllesmereUI.Motion = { setters = setters }
    render(); flush()
    expect(not root:IsShown(), "Native tracker did not start empty")
    local nativeSections = EllesmereUIQuestTracker.SectionsAny
    host:SetModuleContainer(a, target); flush()
    expect(root:IsShown() and target:IsVisible() and host.SupportsGuideOnlyVisibility(),
        "An empty native tracker did not show the attached guide")
    blocked = true; environment.UpdateVisibility()
    expect(not target:IsVisible(), "Guide-only content overrode a native visibility restriction")
    blocked, visibilitySetting = false, "mouseover"
    environment.UpdateVisibility()
    expect(root:IsShown() and root.alpha == 0, "Guide-only content bypassed native mouseover opacity")
    visibilitySetting = true; environment.UpdateVisibility()
    expect(target:IsVisible() and root.alpha == 1, "Guide-only content stayed hidden after mouseover ended")
    local beforeLayouts = questLayouts
    a.isDirty = true; target:MarkDirty(); flush()
    expect(questLayouts == beforeLayouts, "Same-height guide update requested a native redraw")
    a.fullHeight, a.isDirty = 26, true; target:MarkDirty(); flush()
    expect(root:IsShown(), "Collapsed guide header counted as empty")
    a.fullHeight, a.isDirty = 300, true; target:MarkDirty(); flush()
    sourceHeight = 80
    render(); flush()
    custom.SetScrollOffset(scroll, 24)
    local previousOffset = scroll:GetVerticalScroll()
    expect(previousOffset > 0, "The populated tracker did not scroll")
    blocked = true; environment.UpdateVisibility()
    expect(not target:IsVisible(), "A populated tracker ignored native suppression")
    blocked = false; environment.UpdateVisibility()
    expect(target:IsVisible() and scroll:GetVerticalScroll() == previousOffset,
        "Restoring the tracker lost the guide or its scroll position")
    expect(scroll:GetScrollChild():GetHeight() == 386, "Actual renderer lost combined content height")
    -- Change the real header's placement while the combined viewport is
    -- scrolled. The extra header/clip pixels should reduce the viewport.
    root.bgHolder = create("Frame", nil, root)
    function root.bgHolder:SetAllPoints(frame)
        self:SetPoint("TOPLEFT", frame, "TOPLEFT"); self:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
    end

    root.bg, root.topLine = {}, create("Frame", nil, root)
    root.topLine.SetColorTexture = noop
    environment.scroll = scroll
    environment.header.text = { SetTextColor = noop }
    environment.header.toggle.SetTextColor = noop
    environment.header.SetHeight = function(self, h) self.height = h end
    environment.ShowBackground, environment.TintFilterToggle = noop, noop
    EllesmereUI.Gradient = { Solid = noop }
    EllesmereUIQuestTracker.GetLineRGB = function() return 1, 1, 1 end
    EllesmereUIQuestTracker.GetLineAlpha = function() return 1 end
    EllesmereUIQuestTracker.GetHeaderRGB = EllesmereUIQuestTracker.GetLineRGB
    EllesmereUIQuestTracker.ApplyChrome, EllesmereUIQuestTracker.KeptLook = noop, noop
    local applyBackground = LoadNative(assert(source:match("(local function ApplyBackground%(%)%s*.-\nend)"))
        .. "\nreturn ApplyBackground", "installed Ellesmere background")
    local oldRange, oldUpdates = custom.GetScrollRange(scroll), a.updates
    config.topLinePos = "below"
    applyBackground(); flush()
    expect(root.hdrX == 4 and root.listGap == 2 and environment.header.height == 28
        and scroll.points[#scroll.points][3] == -30, "Below-header clip did not follow the native divider")
    expect(custom.GetScrollRange(scroll) == oldRange + 6 and a.updates == oldUpdates,
        "New header spacing changed the guide rows or lost scroll range")
    custom.SetScrollOffset(scroll, custom.GetScrollRange(scroll))
    expectThumb("Below-header scroll thumb did not fit the track")
    config.topLinePos = "top"
    applyBackground(); flush()
    expect(root.hdrX == 0 and root.listGap == 0 and custom.GetScrollRange(scroll) == oldRange
        and scroll:GetVerticalScroll() == oldRange, "Removing the divider did not restore the viewport")
    custom.SetScrollOffset(scroll, 0)
    config.topLinePos = nil
    scroll:GetScript("OnMouseWheel")(scroll, -3)
    local offset = scroll:GetVerticalScroll()
    render(); flush()
    expect(scroll:GetVerticalScroll() == offset, "Actual renderer reset shared scrolling")
    sourceHeight = 0; render(); flush()
    expect(root:IsShown() and target:IsVisible(), "Removing the last native row hid the docked guide")
    sourceHeight = 40; render(); flush()
    expect(root:IsShown() and target:IsVisible(), "Docked guides did not follow the returning native tracker")
    sourceHeight = 0; render(); flush()
    expect(scroll:GetScrollChild():GetHeight() == 306, "Actual empty renderer discarded guide content")
    expect(itemViewportHeight == 306 and itemScrollOffset == scroll:GetVerticalScroll(),
        "Native item positioning saw stale shared geometry")

    local function ClickHeader()
        environment.headerClick()
        flush()
    end
    local function ExpectFolded()
        expect(character.ctCollapsed.all and root:IsVisible() and not target:IsVisible(),
            "Main header failed to fold the docked guides while keeping the tracker reachable")
        expect(environment.header.toggle.value == "+", "Fold did not retain the native expand sign")
        expect(root:GetHeight() == 24 and scroll:GetScrollChild():GetHeight() == 1 and not bar:IsShown()
            and custom.GetScrollRange(scroll) == 0, "Folded tracker kept the expanded list's geometry")
    end
    local tallHeight, expandedUpdates = a.fullHeight, a.updates
    local controllerLeaves = 0
    AzerothWaypointNS.Internal.Controller = {
        Leaving = function(module)
            expect(module == a and module:IsVisible(), "Controller focus was released after hiding the guide")
            controllerLeaves = controllerLeaves + 1
        end
    }
    scroll:GetScript("OnMouseWheel")(scroll, -3)
    thumb:GetScript("OnMouseDown")(thumb)
    ClickHeader(); ExpectFolded()
    expect(controllerLeaves == 1 and thumb:GetScript("OnUpdate") == nil, "Fold left active input on the hidden list")
    AzerothWaypointNS.Internal.Controller = nil
    expect(scroll:GetVerticalScroll() == 0 and a.updates == expandedUpdates and a.fullHeight == tallHeight,
        "Folding changed guide state or kept a stale scroll offset")
    local nativeRenders = questLayouts
    a.fullHeight, a.isDirty = 260, true
    target:MarkDirty(); flush()
    ExpectFolded()
    expect(questLayouts == nativeRenders, "Guide updates queued a native redraw while folded")
    ClickHeader()
    expect(target:IsVisible() and scroll:GetScrollChild():GetHeight() == 266 and a.updates == expandedUpdates + 1,
        "Unfold did not restore the cached guide layout")
    ClickHeader(); ExpectFolded()
    host.RemoveModule(a); flush()
    expect(not root:IsVisible() and character.ctCollapsed.all, "Detach changed the native fold preference")
    host:SetModuleContainer(a, target); flush(); ExpectFolded()
    ClickHeader()
    expect(target:IsVisible(), "Guide failed to reopen after attaching to an already folded tracker")
    a.fullHeight, a.isDirty = tallHeight, true
    target:MarkDirty(); flush()

    sourceHeight = 300 -- tracked professions stay in the list during a quest fold
    render(); flush()
    scroll:GetScript("OnMouseWheel")(scroll, -3)
    local previousOffset = scroll:GetVerticalScroll()
    local previousHeight, previousInset = scroll:GetScrollChild():GetHeight(), quest.points[1][5]
    held:Show(); combat = true
    ClickHeader()
    expect(character.ctCollapsed.all and not target:IsShown(), "Fold did not hide the guide during combat")
    expect(scroll:GetScrollChild():GetHeight() == previousHeight and quest.points[1][5] == previousInset
        and scroll:GetVerticalScroll() == previousOffset, "Fold moved a held secure quest item during combat")
    held:Hide(); combat = false
    fire("PLAYER_REGEN_ENABLED"); flush()
    local foldedRange = custom.GetScrollRange(scroll)
    expect(scroll:GetScrollChild():GetHeight() == sourceHeight and quest.points[1][5] == 0
        and not target:IsShown() and bar:IsShown() and foldedRange > 0, "Fold lost the remaining native sections")
    custom.SetScrollOffset(scroll, 0)
    itemScrollOffset = nil
    scroll:GetScript("OnMouseWheel")(scroll, -1)
    expect(scroll:GetVerticalScroll() == 40 and itemScrollOffset == 40 and itemViewportHeight == sourceHeight,
        "Folded scrolling failed to synchronize native buttons")
    thumb:GetScript("OnMouseDown")(thumb)
    cursorY = cursorY - 25
    thumb:GetScript("OnUpdate")(thumb)
    thumb:GetScript("OnMouseUp")(thumb)
    expect(scroll:GetVerticalScroll() > 40, "Thumb could not scroll the folded native list")
    custom.SetScrollOffset(scroll, foldedRange)
    expect(scroll:GetVerticalScroll() == foldedRange and itemScrollOffset == foldedRange,
        "Controller did not reach the bottom of the folded native list")
    host.RemoveModule(a); flush()
    expect(scroll:GetScrollChild() == quest and root:IsVisible() and character.ctCollapsed.all,
        "Detaching while folded removed native sections or changed the fold state")
    expect(host:SetModuleContainer(a, target)); flush()
    expect(not target:IsShown() and quest.points[1][5] == 0 and custom.GetScrollRange(scroll) == foldedRange,
        "Attaching while folded shifted native rows")
    ClickHeader()
    expect(target:IsVisible() and quest:GetHeight() == sourceHeight and quest.points[1][5] == -306,
        "Unfold did not restore native and guide geometry")

    -- 10.0.4 finishes a fold by repainting the scrollbar without re-rendering.
    local completion = source:match("FoldDone = function%(host%)%s*(.-)\nend")
    if completion then
        local function Bind(args, code)
            local fn = assert(loadstring("return function(" .. args .. ")\n" .. code .. "\nend"))
            setfenv(fn, environment)
            return fn()
        end
        environment.UpdateThumb = Bind("", assert(source:match("local function UpdateThumb%(%)%s*(.-)\nend")))
        environment.MaxScroll = function() return math.max(0, environment.contentH - environment.viewH) end
        environment.BarVisible = function() return true end
        environment.scroll, environment.track, environment.thumb = scroll, bar, thumb
        local foldDone = Bind("host", completion)
        assert(#setters == 1 and motion.Fold ~= NativeFold)

        -- The open viewport still clips the rows while the native motion owns
        -- the outer height. A main fold must hand that motion a header-only target.
        environment.M = motion
        EllesmereUIQuestTracker.FoldClick = function() return false end
        environment.KeepRows = function() return false end
        environment.FoldHeight = function(height) return motion.Fold(root, root:GetHeight(), height, foldDone) end
        motion.Folding = function() return true end
        sourceHeight = 0
        render(); flush()
        local openHeight = root:GetHeight()
        ClickHeader()
        expect(root:GetHeight() == openHeight and not target:IsVisible(), "AWP overwrote the animated native height")
        assert(complete)(); ExpectFolded()
        ClickHeader()
        assert(complete)()
        expect(root:GetHeight() == openHeight and target:IsVisible(), "Animated unfold did not restore the guide")
        environment.M = nil

        for _, height in ipairs({ 80, 180 }) do
            sourceHeight = height
            render(); flush()
            custom.SetScrollOffset(scroll, 190)
            assert(scroll:GetVerticalScroll() == 190 and 190 > environment.MaxScroll())
            local beforeLayouts, beforeGuides = questLayouts, a.updates
            assert(motion.Fold(root, 140, 160, foldDone))
            assert(complete)()
            expect(scroll:GetVerticalScroll() == 190, "Fold completion clamped to the native quest range")
            expect(questLayouts == beforeLayouts and a.updates == beforeGuides and #pending == 0,
                "Fold completion scheduled another render")
        end

        root:SetHeight(140)
        custom.SetScrollOffset(scroll, custom.GetScrollRange(scroll))
        assert(motion.Fold(root, 140, 160, foldDone))
        assert(complete)()
        expect(scroll:GetVerticalScroll() == custom.GetScrollRange(scroll), "Fold did not clamp to the combined range")
        expectThumb("Fold completion did not repaint the resized thumb")
        scroll:SetVerticalScroll(55)
        expect(scroll:GetVerticalScroll() == 55, "Fold completion swallowed a subsequent explicit scroll")

        assert(motion.Fold(root, 140, 160, function() error("native completion failed") end))
        local ok = pcall(assert(complete))
        assert(not ok)
        scroll:SetVerticalScroll(73)
        expect(scroll:GetVerticalScroll() == 73, "Failed completion left the fold marker active")

        assert(motion.Fold(root, 140, 160, foldDone))
        assert(complete)()
        setters[1](nil)
        assert(motion.Fold == NativeFold and scroll:GetVerticalScroll() == 73)
        setters[1](motion)
        assert(motion.Fold ~= NativeFold)
        assert(motion.Fold(root, 140, 160, foldDone))
        host.RemoveModule(a); flush()
        assert(motion.Fold == NativeFold and scroll:GetScrollChild() == quest)
        assert(complete)()
        assert(scroll:GetVerticalScroll() <= environment.MaxScroll())
        assert(host:SetModuleContainer(a, target)); flush()
        assert(#setters == 1 and motion.Fold ~= NativeFold)
    end

    -- Exercise the shared adapter with the Retail section dispatcher and
    -- kept-frame layout. Row data and Blizzard's frames are simulated.
    sourceHeight = 0
    host.RemoveModule(a); flush()
    expect(EllesmereUIQuestTracker.SectionsAny == nativeSections and not root:IsShown(),
        "Last detach did not restore the native empty-content decision")
    local function ReadNativeFile(name)
        local installed = assert(io.open(addonPath .. "/EllesmereUIQuestTracker_" .. name .. ".lua", "r"))
        local code = installed:read("*a")
        installed:close()
        return code
    end
    local sections = ReadNativeFile("Sections")
    local kept = ReadNativeFile("Kept")
    local sectionHeight = 110
    local popupQuestID, popupOpen = 12345, false
    local popupRow, popupBlock = create("Frame", nil, quest), create("Button", nil, UIParent)
    popupBlock.questID = popupQuestID
    function popupRow:GetTop()
        return scroll:GetVerticalScroll() + quest.points[1][5] - self.listY
    end

    function scroll:GetTop() return 0 end

    function scroll:GetBottom() return -self:GetHeight() end

    -- Run Ellesmere's pop-up layout and click placement with a simulated quest,
    -- row pool and Blizzard block. Other native sections keep their fixtures.
    environment._G = {
        EUI_CustomQuestTracker = root,
        QuestObjectiveTracker = { usedBlocks = { AutoQuestPopUpBlockTemplate = { popupBlock } } },
    }
    environment.POPUP_TEMPLATE = "AutoQuestPopUpBlockTemplate"
    environment.IsSecret = noop
    environment.keptShown = true
    environment.popRows = {}
    environment.GetNumAutoQuestPopUps = function() return popupOpen and 1 or 0 end
    environment.GetAutoQuestPopUp = function() return popupQuestID, "COMPLETE" end
    environment.Listed = function(id) return id == popupQuestID end
    environment.C_QuestLog.GetTitleForQuestID = function() return "A quest to turn in" end
    environment.C_QuestLog.IsQuestTask = function() return false end
    EllesmereUIQuestTracker.GetTitleRGB = function() return 1, 1, 1 end
    EllesmereUIQuestTracker.PopupRow = function(id) return environment.popRows[id] end
    EllesmereUIQuestTracker.KeptMouse = function(block, enabled) block.mouseEnabled = enabled end
    local popupSpan = 36
    popupRow.text = { SetTextColor = noop }
    environment.R = {
        Title = function(_, _, _, _, y)
            popupRow.listY = y
            return popupRow, y + 18, 1
        end
    }
    environment.PopLine = function(_, _, y) return y + 18 end
    environment.Close = function(_, y) return y end
    environment.Mark = function(row)
        row.spanW, row.spanH = 180, popupSpan
    end
    environment.NoClick = noop
    environment.scroll = scroll
    EllesmereUIQuestTracker.CustomRows = {
        Mark = function() return 1, held:IsVisible() and 1 or 0 end,
        InView = LoadNative("return " .. assert(source:match("InView = (function%(l%).-\n    end),")),
            "installed Ellesmere row clipping"),
    }
    environment.PlaceAllPopups = LoadNative(
        assert(kept:match("(local function PlacedAt%(.-local function PlaceAllPopups%(.-\nend)"))
        .. "\nreturn PlaceAllPopups", "installed Ellesmere pop-up click placement")
    local popupRefreshPending
    function EllesmereUIQuestTracker.KeptPopupsDirty()
        if popupRefreshPending then return end
        popupRefreshPending = true
        C_Timer.After(0, function()
            popupRefreshPending = nil
            environment.PlaceAllPopups()
        end)
    end

    EllesmereUIQuestTracker.KeptDirty = EllesmereUIQuestTracker.KeptPopupsDirty
    environment.Popups = LoadNative(assert(sections:match("(local function Popups%(.-\nend)"))
        .. "\nreturn Popups", "installed Ellesmere pop-up rows")
    local scrollTo = LoadNative(assert(source:match("(local function ScrollTo%(.-\nend)"))
        .. "\nreturn ScrollTo", "installed Ellesmere scroll callback")
    scroll:SetScript("OnMouseWheel", function(self, delta)
        scrollTo(self:GetVerticalScroll() - delta * 40)
    end)

    environment.listed = {}
    environment.Run = function(draw, y) return draw(y) end
    environment.Achievements = function(y)
        environment.anyRows = sectionHeight > 0
        return y + sectionHeight
    end
    local function NoRows(y) return y end
    for _, name in ipairs({ "Collections", "Activities", "Endeavors", "Steps", "Bonus", "WorldQuests" }) do
        environment[name] = NoRows
    end
    environment.SyncEvents = noop
    LoadNative(assert(sections:match("(function EQT%.AddSections%(.-\nend)"), "Installed AddSections changed"),
        "installed Ellesmere Retail section layout")
    LoadNative(assert(sections:match("(function EQT%.SectionsAny%([^\n]+)"), "Installed SectionsAny changed"),
        "installed Ellesmere Retail section visibility")
    sourceHeight = 0
    host:SetModuleContainer(a, target); flush()
    render(); flush()
    expect(root:IsVisible() and target:IsVisible() and quest:GetHeight() == sectionHeight,
        "Retail sections alone did not keep the combined tracker visible")
    expect(quest.points[1][5] == -306 and scroll:GetScrollChild():GetHeight() == 306 + sectionHeight,
        "Retail sections did not share scrolling below the guide")

    local baseRange, guideUpdates = custom.GetScrollRange(scroll), a.updates
    local originalOffset = scroll:GetVerticalScroll()
    local guideInset = -quest.points[1][5]
    popupOpen = true
    render(); flush()
    expect(EllesmereUIQuestTracker.PopupRow(popupQuestID) == popupRow
        and quest.points[1][5] == -guideInset
        and custom.GetScrollRange(scroll) == baseRange + popupRow.listY + popupSpan
        and scroll:GetVerticalScroll() == originalOffset,
        "Retail pop-up did not contribute to the native scroll range under the guide")
    expect(popupBlock.mouseEnabled == false, "Pop-up outside the viewport caught clicks")

    local popupTop = guideInset + popupRow.listY
    local visibleOffset = popupTop + popupSpan - scroll:GetHeight() + 20
    custom.SetScrollOffset(scroll, visibleOffset); flush()
    local _, popupAnchor = popupBlock:GetPoint(1)
    expect(popupBlock.mouseEnabled and popupAnchor == popupRow,
        "Scrolling to the pop-up did not align and enable its Blizzard click target")
    scroll:GetScript("OnMouseWheel")(scroll, 1); flush()
    expect(not popupBlock.mouseEnabled, "Scrolling the pop-up out of view left its click target enabled")
    scroll:GetScript("OnMouseWheel")(scroll, -1); flush()
    expect(popupBlock.mouseEnabled, "Scrolling back to the pop-up did not restore its click target")
    custom.SetScrollOffset(scroll, custom.GetScrollRange(scroll)); flush()
    expect(not popupBlock.mouseEnabled, "A partly clipped pop-up caught clicks")
    popupOpen = false
    render(); flush()
    expect(not EllesmereUIQuestTracker.PopupRow(popupQuestID) and not popupBlock.mouseEnabled
        and custom.GetScrollRange(scroll) == baseRange and scroll:GetVerticalScroll() == baseRange,
        "Removing the pop-up left its click target or scroll space behind")
    expect(a.updates == guideUpdates, "Changing native pop-up rows rebuilt the guide")

    local push = 0
    local deferred, refreshKeptFrames
    environment.sweep = {}
    environment.Measure = noop
    environment.Dock = function() return false end
    EllesmereUIQuestTracker.SkinKeptHeaders = noop
    -- The Retail native width cap and background union share a tracker
    -- rectangle. Execute the actual helpers with simulated screen bounds.
    LoadNative(assert(source:match("(function EQT%.ListWidth%(%)%s*.-\nend)")), "installed Ellesmere width cap")
    environment.WIDTH_MIN = 120
    UIParent:SetWidth(1000)
    local panelLeft = 740
    function root:GetLeft() return 650 end

    function root:GetRight() return self:GetLeft() + self:GetWidth() end

    environment.uL, environment.uT, environment.uB = panelLeft, 400, 350
    environment.PAD_L, environment.PAD_R, environment.PAD_B = 6, 11, 4
    environment.layer = create("Frame", nil, UIParent)
    environment.panel = create("Frame", nil, UIParent)
    environment.panel:Hide()
    environment.C_ChallengeMode = { IsChallengeModeActive = function() return false end }
    environment.BlizzardBox = function() return panelLeft, panelLeft + 200, 400, 400 end
    environment.Extend = LoadNative(assert(kept:match("(local function Extend%(.-\nend)")) .. "\nreturn Extend",
        "installed Ellesmere background extension")
    environment.ShowPanel = function() environment.panel:Show() end
    environment.Panels = LoadNative(assert(kept:match("(local function Panels%(.-\nend)")) .. "\nreturn Panels",
        "installed Ellesmere background merge")
    environment.keptShown = true
    environment.Push = function() return push end
    environment.follow = { on = false, due = true, known = nil, scratch = {}, pt = {} }
    EllesmereUI.EditModeOpen = function() return false end
    local follow = assert(kept:match("(local function Follow%(%)%s*.-\nend)"))
    environment.Follow = LoadNative(follow .. "\nreturn Follow", "installed Ellesmere preset layout")
    environment.MarkDirty = function() C_Timer.After(0, refreshKeptFrames) end
    environment.ns = { CombatQueue = { Defer = function(_, callback) deferred = callback end } }
    EllesmereUI.IsUnlockAnchored = function() return false end
    refreshKeptFrames = LoadNative("return function()\n"
        .. assert(kept:match("local function Flush%(%)%s*(.-)\nend"), "Installed kept-frame layout changed")
        .. "\nend", "installed Ellesmere kept-frame layout")
    local panelHeight = 225
    EllesmereUIQuestTracker.BlizzardPanel = function() return panelLeft, 400, 200, panelHeight end
    LoadNative(assert(kept:match("(function EQT%.Following%([^\n]+)")), "installed Ellesmere preset state")
    LoadNative(assert(kept:match("(function EQT%.FollowMaxH%(.-\nend)")), "installed Ellesmere preset height")
    local usesPreset = true
    environment.EQT.EditModeLayoutState = function(known)
        if usesPreset then known.custom = true end
        return usesPreset, usesPreset and "preset" or "custom"
    end
    environment.EQT.SyncPosition = function()
        local follows = environment.follow
        if follows.on then follows.x, follows.y, follows.h = panelLeft, 400, panelHeight end
        root:SetWidth(EllesmereUIQuestTracker.ListWidth())
        C_Timer.After(0, render)
    end
    refreshKeptFrames(); flush()
    expect(root:GetHeight() == 225, "Preset viewport ignored the cap supplied by Ellesmere")
    local beforePresetChange = custom.GetScrollRange(scroll)
    panelHeight, push = 175, 40
    refreshKeptFrames(); flush()
    expect(root:GetHeight() == 135 and custom.GetScrollRange(scroll) == beforePresetChange + 90,
        "Preset viewport did not account for native position and scenario changes")
    -- A wide tracker shares the kept background when Blizzard's left edge
    -- falls inside the tracker's bounds, even when the edges differ.
    expect(root.keptUp == 40 and root.keptRight == 41 and not environment.panel:IsShown(),
        "Wide tracker did not share the kept background")
    config.customWidth = 400
    refreshKeptFrames(); flush()
    expect(root:GetWidth() == 260 and a:GetWidth() == 238,
        "Unmoved tracker did not respect the screen width cap")
    panelLeft = 600
    refreshKeptFrames(); flush()
    expect(root:GetWidth() == 400 and a:GetWidth() == 378, "Guide width did not follow the widened native tracker")
    panelLeft, config.customWidth = 740, nil
    refreshKeptFrames(); flush()
    expect(root:GetWidth() == 260 and a:GetWidth() == 238, "Native width recovery did not reflow guides")
    usesPreset, push, environment.follow.due = false, 0, true
    refreshKeptFrames(); flush()
    expect(root:GetHeight() == 160, "Custom layout did not restore the native configured height")
    expect(root.keptUp == 0 and root.keptRight == 0, "Kept background did not return to its own bounds")
    local originalRange, updates = custom.GetScrollRange(scroll), a.updates
    custom.SetScrollOffset(scroll, originalRange)
    held:Show()
    combat, push = true, 60
    refreshKeptFrames()
    flush()
    expect(deferred == environment.MarkDirty and root.keptPush == 0 and custom.GetScrollRange(scroll) == originalRange,
        "Retail's kept-frame move ran while a secure item was held in combat")
    custom.SetScrollOffset(scroll, 125)
    expect(scroll:GetVerticalScroll() == originalRange, "Retail scrolled past a held secure item")
    combat = false
    deferred()
    flush()
    expect(root.keptPush == 60 and root:GetHeight() == 100
        and custom.GetScrollRange(scroll) == originalRange + 60 and scroll:GetVerticalScroll() == originalRange,
        "Retail viewport shrink broke the combined scroll range or position")
    custom.SetScrollOffset(scroll, custom.GetScrollRange(scroll))
    push = 0
    refreshKeptFrames()
    flush()
    expect(root.keptPush == 0 and root:GetHeight() == 160 and scroll:GetVerticalScroll() == originalRange,
        "Retail viewport recovery did not clamp to the combined range")
    render(); flush()
    expect(a.updates == updates and #pending == 0, "Native Retail layout rebuilt unchanged guide rows")
    held:Hide()
    -- A pooled Find Group button can first appear after the first combat
    -- check. The secure click overlay on the same layer has no marker.
    local overlay = create("Button", nil, itemLayer)
    overlay.protected = true
    local findGroup = create("Button", nil, itemLayer)
    findGroup.protected, findGroup.questItem = true, true
    config.customItemButtons = false
    custom.SetScrollOffset(scroll, 0)
    local oldInset, guideUpdates, rowRenders = quest.points[1][5], a.updates, questLayouts
    combat = true
    scroll:GetScript("OnMouseWheel")(scroll, -2)
    thumb:GetScript("OnMouseDown")(thumb)
    cursorY = cursorY - 30
    thumb:GetScript("OnUpdate")(thumb)
    thumb:GetScript("OnMouseUp")(thumb)
    custom.SetScrollOffset(scroll, 90)
    a.fullHeight, a.isDirty = a.fullHeight + 50, true
    target:MarkDirty(); flush()
    target:MarkDirty(); flush()
    expect(scroll:GetVerticalScroll() == 0 and quest.points[1][5] == oldInset and a.updates == guideUpdates,
        "AWP shifted a row with a fixed Find Group button in combat")
    findGroup:Hide()
    scroll:GetScript("OnMouseWheel")(scroll, -1)
    expect(scroll:GetVerticalScroll() == 40, "The separate quest-click overlay blocked scrolling")
    combat = false
    fire("PLAYER_REGEN_ENABLED"); flush()
    expect(quest.points[1][5] == oldInset - 50 and a.updates == guideUpdates + 1
        and questLayouts == rowRenders + 1, "Find Group combat hold did not settle with one native render")
    config.customItemButtons = nil
    sectionHeight = 300
    render(); flush()
    environment.M = motion
    local expandedHeight = root:GetHeight()
    ClickHeader()
    expect(root:GetHeight() == expandedHeight and not target:IsShown(),
        "AWP changed the viewport while native fold motion owned it")
    assert(complete)()
    expect(root:IsVisible() and not target:IsShown() and quest.points[1][5] == 0
        and scroll:GetScrollChild():GetHeight() == sectionHeight and custom.GetScrollRange(scroll) > 0,
        "Animated fold discarded scrollable Retail sections")
    ClickHeader()
    assert(complete)()
    expect(target:IsShown(), "Animated fold did not restore the guide")
    environment.M = nil
    sectionHeight = 0
    render(); flush()
    expect(root:IsVisible() and target:IsVisible(), "Removing Retail's last section hid the docked guide")
    local sectionsWithGuide = EllesmereUIQuestTracker.SectionsAny
    local function laterSections(...) return sectionsWithGuide(...) end
    EllesmereUIQuestTracker.SectionsAny = laterSections
    host.RemoveModule(a); flush()
    expect(not root:IsVisible() and EllesmereUIQuestTracker.SectionsAny == laterSections,
        "Detached guide kept the empty tracker visible or discarded a later wrapper")
    EllesmereUIQuestTracker.SectionsAny = nil
    -- Simulate a changed upstream renderer that no longer calls SectionsAny.
    local withoutSections = LoadNative("return function()\n"
        .. assert((body:gsub("and not EQT.SectionsAny%(%)", ""))) .. "\nend",
        "renderer without sections check")
    nativeRefresh = function() withoutSections() end
    host:SetModuleContainer(a, target); flush()
    expect(not host.SupportsGuideOnlyVisibility() and not root:IsShown() and host:GetContainerForModule(a) == target,
        "The missing content check prevented docking or overrode the native fallback")
    sourceHeight = 40; withoutSections(); flush()
    expect(root:IsShown() and target:IsVisible(), "Native content failed to show guides without the sections check")
    host.RemoveModule(a); flush()
end
print("Ellesmere combined layout, scroll interactions, provider lifecycle and restoration fixtures passed")
