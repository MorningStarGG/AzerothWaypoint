-- ============================================================
-- Queue map placement
-- ============================================================
--
-- Positions the queue tab and panel beside the map while accounting for
-- neighboring addon panels. Rescan for neighboring panels while the map is
-- open and reuse the last placement until its inputs change.

local NS = _G.AzerothWaypointNS
local M = NS.Internal.QueueUI
local MapHost = {}
M.MapHost = MapHost

local GAP = 8
local watched = setmetatable({}, { __mode = "k" })
local subscribed = false
local watchedMapzeroth
local watchedDaylightMapMove

local function GetMapzerothFrame()
    return rawget(_G, "MapzerothRebuildPanel")
end

local function GetJournal(questMap)
    local journal = rawget(_G, "DaylightUIQuestJournal")
    if not questMap or type(journal) ~= "table" or type(journal.GetParent) ~= "function" then return end

    -- Daylight uses the quest log as the parent in Gamepad mode and its own
    -- holder over that same log in mouse mode.
    local parent = journal:GetParent()
    if parent == questMap then return journal end
    local holder = rawget(_G, "DaylightUIQuestJournalHolder")
    if holder and parent == holder and questMap == rawget(_G, "QuestMapFrame") then return journal end
end

local function HasGW2MapSkin(worldMap)
    -- GW2_UI creates this edge when it skins the map and reuses it for side tabs.
    return worldMap ~= nil and rawget(_G, "GW2_ADDON") ~= nil and worldMap.gwBodyEdge ~= nil
end

function MapHost.UsesCompanion(worldMap, questMap)
    if HasGW2MapSkin(worldMap) then return true end
    local journal = NS.IsWoWForever() and GetJournal(questMap)
    -- Its holder can hide while another addon owns the selected tab. The
    -- journal's own shown state still reflects whether it is enabled.
    return journal and journal:IsShown() or false
end

function MapHost.UsesDetachedControls()
    if not NS.IsWoWForever() then return false end
    if InputUtil and type(InputUtil.IsGamepadUIEnabled) == "function" then
        local ok, enabled = pcall(InputUtil.IsGamepadUIEnabled)
        if ok then return enabled == true end
    end
    return type(GetCVar) == "function" and GetCVar("InputDeviceInterfaceStyle") == "1"
end

local function WatchFrame(frame, requestLayout, ...)
    if not frame or watched[frame] then return false end
    watched[frame] = true
    for index = 1, select("#", ...) do
        frame:HookScript(select(index, ...), requestLayout)
    end
    return true
end

local function WatchMapzeroth(requestLayout)
    WatchFrame(GetMapzerothFrame(), requestLayout, "OnShow", "OnHide", "OnSizeChanged")
    local addon = rawget(_G, "MapzerothAddon")
    local panel = addon and addon.Panel
    if not panel or panel == watchedMapzeroth or type(hooksecurefunc) ~= "function" then return end
    watchedMapzeroth = panel

    -- ============================================================
    -- Dock changes and map bounds
    -- ============================================================

    -- The frame is built on demand. Docking and scaling can also move a
    -- visible panel without an OnShow or a change in its unscaled size.
    local function DockChanged()
        if MapHost.UsesDetachedControls() then return end
        WatchFrame(GetMapzerothFrame(), requestLayout, "OnShow", "OnHide", "OnSizeChanged")
        requestLayout()
    end
    for _, method in ipairs({ "Reanchor", "SetDocked", "ApplyScale" }) do
        if type(panel[method]) == "function" then hooksecurefunc(panel, method, DockChanged) end
    end
end

local function WatchDaylightMapScale(worldMap, requestLayout)
    local daylight = rawget(_G, "DaylightUI")
    local skins = daylight and type(daylight.GetModule) == "function" and daylight:GetModule("Skins")
    local mapMove = skins and skins.ns and skins.ns.MapMove
    if not mapMove or mapMove == watchedDaylightMapMove or type(mapMove.Apply) ~= "function"
        or type(hooksecurefunc) ~= "function" then
        return
    end

    -- The resize grip changes the map's scale, leaving its local dimensions alone.
    local scale = worldMap:GetEffectiveScale()
    if pcall(hooksecurefunc, mapMove, "Apply", function()
            if not worldMap:IsVisible() then return end
            local current = worldMap:GetEffectiveScale()
            if current == scale then return end
            scale = current
            requestLayout()
        end) then
        watchedDaylightMapMove = mapMove
    end
end

function MapHost.Watch(worldMap, questMap, requestLayout, onMapHide)
    if MapHost.UsesDetachedControls() then return end
    local forever = NS.IsWoWForever()
    local journal = forever and GetJournal(questMap) or nil
    local daylight = NS.Internal.Daylight
    local api = forever and daylight and daylight.GetAPI()
    if not worldMap or not (journal or api or HasGW2MapSkin(worldMap)) then return end

    if forever then WatchDaylightMapScale(worldMap, requestLayout) end
    if WatchFrame(worldMap, requestLayout, "OnSizeChanged") then
        worldMap:HookScript("OnHide", onMapHide)
        -- Map skins can move the map from a separate drag handle.
        if hooksecurefunc and worldMap.StopMovingOrSizing then
            pcall(hooksecurefunc, worldMap, "StopMovingOrSizing", requestLayout)
        end
    end
    WatchFrame(questMap, requestLayout, "OnShow", "OnHide", "OnSizeChanged")
    if questMap then
        WatchFrame(questMap.QuestsTab, requestLayout, "OnShow", "OnHide")
        WatchFrame(questMap.EventsTab, requestLayout, "OnShow", "OnHide")
        WatchFrame(questMap.MapLegendTab, requestLayout, "OnShow", "OnHide")
    end
    WatchFrame(journal, requestLayout, "OnShow", "OnHide")
    WatchFrame(rawget(_G, "SpokenPlacesPanel"), requestLayout, "OnShow", "OnHide", "OnSizeChanged")
    WatchFrame(rawget(_G, "SpokenPlacesPanelToggle"), requestLayout, "OnShow", "OnHide")
    WatchMapzeroth(requestLayout)

    if api and type(api.On) == "function" and not subscribed then
        local ok, handle = pcall(api.On, "SettingChanged", function(scope, path)
            if scope == "Quests" and path == "journal" then requestLayout() end
        end, "AzerothWaypoint")
        subscribed = ok and handle ~= nil
        if subscribed then pcall(api.On, "Login", requestLayout, "AzerothWaypoint") end
    end
end

-- Compare frames and screen bounds in UIParent units even when the map is scaled.
local function GetRect(frame, uiScale, rect)
    if not frame or not frame:IsVisible() then return end
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (left and right and top and bottom) then return end
    local scale = frame:GetEffectiveScale() / uiScale
    rect = rect or {}
    rect.left, rect.right, rect.top, rect.bottom = left * scale, right * scale, top * scale, bottom * scale
    return rect
end

local function Overlaps(rect, left, right, top, bottom)
    return rect.left < right and rect.right > left and rect.bottom < top and rect.top > bottom
end

local function IsReadable(frame)
    return type(frame) == "table" and (not frame.IsForbidden or not frame:IsForbidden())
end

-- A frame can have multiple parents/anchors leading to different branches.
-- A dependency on our controls wins over a map anchor to prevent feedback.
local function MapAttachment(frame, roots, own, seen, origin, depth)
    if own[frame] then return -1 end
    if roots[frame] then return 1 end
    if depth == 0 or not IsReadable(frame) or seen[frame] == origin then return 0 end
    seen[frame] = origin
    local parent = frame.GetParent and frame:GetParent()
    local match = parent ~= UIParent and MapAttachment(parent, roots, own, seen, origin, depth - 1) or 0
    if match < 0 then return match end
    for index = 1, frame.GetNumPoints and frame:GetNumPoints() or 0 do
        local _, anchor = frame:GetPoint(index)
        local branch = anchor ~= UIParent and MapAttachment(anchor, roots, own, seen, origin, depth - 1) or 0
        if branch < 0 then return branch end
        match = math.max(match, branch)
    end
    return match
end

-- A newly created tab changes its parent's child count. An existing frame
-- can also be reanchored without a notification. Revisit those candidates
-- in slices and periodically reconcile membership for equal-count swaps.
local function IsMapNeighbor(scan, frame)
    return IsReadable(frame) and type(frame.IsVisible) == "function"
        and (not frame.GetObjectType or frame:GetObjectType() ~= "GameTooltip")
        and (not frame.GetFrameStrata or frame:GetFrameStrata() ~= "TOOLTIP")
        and MapAttachment(frame, scan.roots, scan.own, scan.seen, scan.visit, 12) == 1
end

local function InspectNeighbor(observation, scan, frame)
    scan.visit = scan.visit + 1
    local ok, matches = pcall(IsMapNeighbor, scan, frame)
    local attached
    if ok and matches then attached = scan.members[frame] end
    observation.neighbors[frame] = attached
end

local function DiscoverDetachedNeighbors(observation, worldMap, questMap, tab, panel, force, poll)
    local scan = observation.discovery
    if not scan or scan.world ~= worldMap or scan.quest ~= questMap
        or scan.border ~= worldMap.BorderFrame or scan.mini ~= worldMap.MiniBorderFrame then
        if scan and scan.world == worldMap and scan.quest == questMap and not (force or poll) then return end
        scan = {
            world = worldMap,
            quest = questMap,
            border = worldMap.BorderFrame,
            mini = worldMap.MiniBorderFrame,
            roots = { [worldMap] = true },
            own = { [tab] = true },
            counts = {},
            members = {},
            cursor = 1,
            seen = setmetatable({}, { __mode = "k" }),
            visit = 0,
            polls = 0
        }
        if questMap then scan.roots[questMap] = true end
        if scan.border then scan.roots[scan.border] = true end
        if scan.mini then scan.roots[scan.mini] = true end
        if panel then scan.own[panel] = true end
        observation.discovery, observation.neighbors = scan, {}
        force = true
    end

    local refresh = force
    if poll then
        scan.polls = scan.polls + 1
        refresh = refresh or scan.polls >= 8 or scan.counts[UIParent] ~= UIParent:GetNumChildren()
        for root in pairs(scan.roots) do
            if scan.counts[root] ~= root:GetNumChildren() then refresh = true end
        end
    end
    if refresh then
        scan.polls = 0
        local members, list, chrome = {}, {}, {}
        if worldMap.BlackoutFrame then chrome[worldMap.BlackoutFrame] = true end
        for root in pairs(scan.roots) do
            if root.FrameGlow then chrome[root.FrameGlow] = true end
        end
        local function Collect(parent, attached)
            local children = { parent:GetChildren() }
            scan.counts[parent] = #children
            for _, child in ipairs(children) do
                if not (scan.roots[child] or scan.own[child] or chrome[child]) then
                    members[child] = attached
                    list[#list + 1] = child
                end
            end
        end
        for root in pairs(scan.roots) do Collect(root, true) end
        Collect(UIParent, false)
        local previous = scan.members
        scan.members, scan.list = members, list
        for frame in pairs(observation.neighbors) do
            if members[frame] == nil then observation.neighbors[frame] = nil end
        end
        for frame, attached in pairs(members) do
            if force or previous[frame] ~= attached then InspectNeighbor(observation, scan, frame) end
        end
    end
    if poll and not force then
        for frame in pairs(observation.neighbors) do InspectNeighbor(observation, scan, frame) end
    end
    if not force then
        local list = scan.list
        local budget = math.min(32, math.ceil(#list / 32))
        for i = 1, budget do
            if scan.cursor > #list then scan.cursor = 1 end
            local frame = list[scan.cursor]
            scan.cursor = scan.cursor + 1
            if observation.neighbors[frame] == nil then InspectNeighbor(observation, scan, frame) end
        end
    end
end

-- ============================================================
-- Detached neighbors and available space
-- ============================================================

local function SurroundsMap(rect, map)
    return rect.left <= map.left + GAP and rect.right >= map.right - GAP
        and rect.bottom <= map.bottom + GAP and rect.top >= map.top - GAP
end

-- A map skin can remove all the art while the tab still receives clicks or
-- hover. Both map layouts must leave that hit area available.
local function ReadObstacle(frame, uiScale, rect)
    if not IsReadable(frame) then return end
    if frame:GetEffectiveAlpha() <= 0 and not frame:IsMouseClickEnabled() and not frame:IsMouseMotionEnabled() then return end
    rect = GetRect(frame, uiScale, rect)
    if rect and rect.right > rect.left and rect.top > rect.bottom
        and rect.left > -math.huge and rect.right < math.huge
        and rect.bottom > -math.huge and rect.top < math.huge then
        return rect
    end
end

local function DetachedObstacles(observation, map, edge, uiScale)
    local neighbors, rects, obstacles = observation.neighbors, observation.obstacleRects, observation.obstacles
    local mapzeroth = GetMapzerothFrame()
    local count, changed = 0, false
    for frame, attached in pairs(neighbors) do
        local previous = rects[frame]
        if not previous then
            previous = {}; rects[frame] = previous
        end
        local left, right, top, bottom = previous.left, previous.right, previous.top, previous.bottom
        local ok, rect = pcall(ReadObstacle, frame, uiScale, previous)
        -- Skins can add their own surrounds as children or detached frames.
        -- Their full bounds cover the map even when only the rim is painted.
        local included = false
        if ok and rect and rect.bottom < map.top and rect.top > map.bottom
            and not SurroundsMap(rect, map)
            and (not attached or rect.left < map.left or rect.right > edge or frame == mapzeroth) then
            included = true
            count = count + 1
            obstacles[count] = rect
            if left ~= rect.left or right ~= rect.right or top ~= rect.top or bottom ~= rect.bottom then
                changed = true
            end
        end
        if (previous.included == true) ~= included then changed = true end
        previous.included = included
    end
    for index = count + 1, #obstacles do obstacles[index] = nil end
    return changed or count ~= observation.obstacleCount, count
end

local function FreeTabTop(rects, left, width, height, top, bottom)
    while top - height >= bottom do
        local nextTop = top
        for _, rect in ipairs(rects) do
            if Overlaps(rect, left, left + width, top, top - height) then
                nextTop = math.min(nextTop, rect.bottom - GAP)
            end
        end
        if nextTop == top then return top end
        top = nextTop
    end
end

local function LargestStrip(rects, left, right, top, bottom)
    local blocks = {}
    for _, rect in ipairs(rects) do
        if Overlaps(rect, left, right, top, bottom) then blocks[#blocks + 1] = rect end
    end
    table.sort(blocks, function(a, b) return a.left < b.left end)
    local bestLeft, bestWidth = left, 0
    for _, rect in ipairs(blocks) do
        local width = rect.left - GAP - left
        if width > bestWidth then bestLeft, bestWidth = left, width end
        left = math.max(left, rect.right + GAP)
    end
    if right - left > bestWidth then return left, right - left end
    return bestLeft, bestWidth
end

local function PlaceAt(frame, anchor, rect, left, top, uiScale)
    local scale = frame:GetEffectiveScale() / uiScale
    local x, y = (left - rect.left) / scale, (top - rect.top) / scale
    local point, relative, target, oldX, oldY = frame:GetPoint(1)
    if point == "TOPLEFT" and relative == anchor and target == "TOPLEFT"
        and math.abs((oldX or 0) - x) < 0.01 and math.abs((oldY or 0) - y) < 0.01 then
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
end

local function FitPanel(panel, width, height, floating)
    if math.abs(panel:GetWidth() - width) >= 0.01 or math.abs(panel:GetHeight() - height) >= 0.01 then
        panel:SetSize(width, height)
    end
    if panel:IsClampedToScreen() ~= floating then panel:SetClampedToScreen(floating) end
end

local function FollowMapLayer(frame, map, level)
    local strata = map:GetFrameStrata()
    if frame:GetFrameStrata() ~= strata then frame:SetFrameStrata(strata) end
    if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
end

function MapHost.PlaceStandalone(panel)
    local scale = UIParent:GetEffectiveScale()
    local screen = GetRect(UIParent, scale)
    if not screen then return end
    local width = math.min(400, screen.right - screen.left - 2 * GAP)
    local height = math.min(650, screen.top - screen.bottom - 2 * GAP)
    if width <= 0 or height <= 0 then return end
    FollowMapLayer(panel, UIParent, 10)
    FitPanel(panel, width, height, true)
    if not panel._awpMoved then
        PlaceAt(panel, UIParent, screen, (screen.left + screen.right - width) / 2,
            (screen.top + screen.bottom + height) / 2, scale)
    end
end

local function PlaceDetachedTab(tab, worldMap, screen, map, insideLeft, insideRight, edge, obstacles, uiScale)
    local scale = worldMap:GetEffectiveScale() / uiScale
    if tab:GetScale() ~= scale then tab:SetScale(scale) end
    local width, height = tab:GetWidth() * scale, tab:GetHeight() * scale
    local bottom = math.max(map.bottom, screen.bottom)
    local preferredTop = math.min(map.top - 60, screen.top)
    local left, top
    local columns = { edge, map.left - width }
    if insideRight - width >= insideLeft then columns[3] = insideRight - width end
    for _, column in ipairs(columns) do
        if column >= screen.left and column + width <= screen.right then
            top = FreeTabTop(obstacles, column, width, height, preferredTop, bottom)
            if top then
                left = column; break
            end
        end
    end
    if not left or not top then
        tab:Hide(); return
    end
    PlaceAt(tab, worldMap, map, left, top, uiScale)
    if not tab:IsShown() then tab:Show() end
    return { left = left, right = left + width, top = top, bottom = top - height }
end

-- ============================================================
-- Fitting and anchoring the panel
-- ============================================================

local function FitDock(obstacles, left, width, minimum, maximum, top, bottom, direction)
    while left >= minimum and left + width <= maximum do
        local nextLeft = left
        for _, rect in ipairs(obstacles) do
            if Overlaps(rect, left, left + width, top, bottom) then
                if direction == 1 then
                    nextLeft = math.max(nextLeft, rect.right + GAP)
                else
                    nextLeft = math.min(nextLeft, rect.left - GAP - width)
                end
            end
        end
        if nextLeft == left then return left end
        left = nextLeft
    end
end

local function ReadLayoutRect(bounds, key, frame, uiScale)
    local rect = bounds[key]
    if not rect then
        rect = {}; bounds[key] = rect
    end
    local left, right, top, bottom = rect.left, rect.right, rect.top, rect.bottom
    local current = GetRect(frame, uiScale, rect)
    local valid = current ~= nil
    local changed = rect.valid ~= valid or (valid
        and (rect.left ~= left or rect.right ~= right or rect.top ~= top or rect.bottom ~= bottom))
    rect.valid = valid
    return current, changed
end

local function ObserveLayoutInputs(inputs, ...)
    local changed = false
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        if inputs[index] ~= value then
            inputs[index] = value
            changed = true
        end
    end
    return changed
end

function MapHost.LayoutDetached(worldMap, questMap, tab, host, panelOpen, observation, rediscover, poll)
    if not observation.bounds then
        observation.bounds, observation.inputs = {}, {}
        observation.obstacleRects, observation.obstacles = {}, {}
    end
    local uiScale = UIParent:GetEffectiveScale()
    local bounds = observation.bounds
    local screen, screenChanged = ReadLayoutRect(bounds, "screen", UIParent, uiScale)
    local map, mapChanged = ReadLayoutRect(bounds, "map", worldMap, uiScale)
    if not screen or not map then
        tab:Hide(); return
    end
    DiscoverDetachedNeighbors(observation, worldMap, questMap, tab, host, rediscover, poll)
    for frame, rect in pairs(observation.obstacleRects) do
        if observation.neighbors[frame] == nil then
            if rect.included then observation.obstacleCount = nil end
            observation.obstacleRects[frame] = nil
        end
    end

    local quest, questChanged = ReadLayoutRect(bounds, "quest", questMap, uiScale)
    local canvas, canvasChanged = ReadLayoutRect(bounds, "canvas", worldMap.ScrollContainer, uiScale)
    canvas = canvas or map
    local edge = math.max(map.right, quest and quest.right or map.right)
    local obstaclesChanged, obstacleCount = DetachedObstacles(observation, map, edge, uiScale)
    observation.obstacleCount = obstacleCount
    local level = math.max(worldMap:GetFrameLevel(), questMap and questMap:GetFrameLevel() or 0) + 10
    local inputsChanged = ObserveLayoutInputs(observation.inputs, worldMap, questMap, tab, host, panelOpen,
        uiScale, worldMap:GetEffectiveScale(), worldMap:GetFrameStrata(), level, tab:GetWidth(), tab:GetHeight(),
        host._awpDragging, host._awpMoved)
    if not (inputsChanged or screenChanged or mapChanged or questChanged or canvasChanged or obstaclesChanged) then
        return observation.floating
    end

    local insideLeft = math.max(canvas.left, screen.left + GAP)
    local insideRight = math.min(canvas.right, screen.right - GAP)
    if quest and quest.left > canvas.left and Overlaps(quest, canvas.left, insideRight, canvas.top, canvas.bottom) then
        insideRight = quest.left - GAP
    end
    local obstacles = observation.obstacles
    observation.floating = nil
    FollowMapLayer(tab, worldMap, level)
    local tabRect = PlaceDetachedTab(tab, worldMap, screen, map, insideLeft, insideRight, edge, obstacles, uiScale)
    if not panelOpen then return end
    if tabRect then obstacles[#obstacles + 1] = tabRect end

    FollowMapLayer(host, worldMap, level)
    if host._awpDragging or host._awpMoved then
        observation.floating = true
        return true
    end
    local minimum, maximum = screen.left + GAP, screen.right - GAP
    local width = math.min(math.max(quest and (quest.right - quest.left) or 360, 320), maximum - minimum)
    local height = math.min(map.top - map.bottom, screen.top - screen.bottom - 2 * GAP)
    if width <= 0 or height <= 0 then return end
    local top = math.min(math.max(map.top, screen.bottom + height + GAP), screen.top - GAP)
    local bottom = top - height
    local left = FitDock(obstacles, edge + GAP, width, minimum, maximum, top, bottom, 1)
        or FitDock(obstacles, map.left - GAP - width, width, minimum, maximum, top, bottom, -1)
    if left then
        FitPanel(host, width, height, false)
        PlaceAt(host, worldMap, map, left, top, uiScale)
        observation.floating = false
        return false
    end

    local stripLeft, stripWidth = LargestStrip(obstacles, insideLeft, insideRight, top, bottom)
    if stripWidth >= math.min(width, 320) then
        width = math.min(width, stripWidth)
        FitPanel(host, width, height, true)
        PlaceAt(host, UIParent, screen, stripLeft + (stripWidth - width) / 2, top, uiScale)
    else
        MapHost.PlaceStandalone(host)
    end
    observation.floating = true
    return true
end

local function CollectSideTabs(worldMap, questMap, tab, panel, edge, uiScale)
    local roots = { [worldMap] = true }
    if worldMap.BorderFrame then roots[worldMap.BorderFrame] = true end
    if questMap then roots[questMap] = true end
    local own = { [tab] = true }
    if panel then own[panel] = true end
    local tabs, seen, reach = {}, {}, edge.right
    local spoken = rawget(_G, "SpokenPlacesPanel")
    local mapzeroth = GetMapzerothFrame()
    for parent in pairs(roots) do
        for _, child in ipairs({ parent:GetChildren() }) do
            if not own[child] and not roots[child] and child ~= spoken and child ~= mapzeroth then
                local ok, rect = pcall(ReadObstacle, child, uiScale)
                if ok and rect and rect.left >= edge.right - 12 and rect.right > edge.right
                    and rect.top - rect.bottom < (edge.top - edge.bottom) / 2
                    and rect.bottom < edge.top and rect.top > edge.bottom
                then
                    reach = math.max(reach, rect.right)
                    -- A tab anchored to ours moves with us. The same tab may
                    -- instead be anchored to the legend and occupy its own slot.
                    local readable, attachment = pcall(MapAttachment, child, roots, own, seen, child, 12)
                    if not readable or attachment ~= -1 then tabs[#tabs + 1] = rect end
                end
            end
        end
    end
    return tabs, reach
end

function MapHost.Layout(worldMap, questMap, tab, panel)
    local uiScale = UIParent:GetEffectiveScale()
    local screen = GetRect(UIParent, uiScale)
    local map = GetRect(worldMap, uiScale)
    if not screen or not map then return end

    FollowMapLayer(tab, worldMap, math.max(worldMap:GetFrameLevel(), questMap:GetFrameLevel()) + 10)
    local quest = GetRect(questMap, uiScale)
    local canvas = GetRect(worldMap.ScrollContainer, uiScale) or map
    local canvasLeft = math.max(canvas.left, screen.left + GAP)
    local canvasRight = math.min(canvas.right, screen.right - GAP)
    if quest and quest.left > canvasLeft
        and Overlaps(quest, canvasLeft, canvasRight, canvas.top, canvas.bottom) then
        canvasRight = quest.left - GAP
    end
    local edge = {
        right = math.max(map.right, quest and quest.right or map.right),
        top = map.top,
        bottom = map.bottom,
    }
    local tabs, reach = CollectSideTabs(worldMap, questMap, tab, panel, edge, uiScale)
    local scale = tab:GetEffectiveScale() / uiScale
    local tabWidth, tabHeight = tab:GetWidth() * scale, tab:GetHeight() * scale
    local tabLeft = edge.right
    local tabTop = FreeTabTop(tabs, tabLeft, tabWidth, tabHeight, math.min(edge.top - 60, screen.top),
        math.max(edge.bottom, screen.bottom))
    if not tabTop or tabLeft + tabWidth > screen.right then
        tabLeft = math.max(screen.left, canvasRight - tabWidth)
        tabTop = math.min(math.max((canvas.top + canvas.bottom + tabHeight) / 2, screen.bottom + tabHeight), screen.top)
    else
        reach = math.max(reach, tabLeft + tabWidth)
    end
    PlaceAt(tab, worldMap, map, tabLeft, tabTop, uiScale)

    if not panel then return end
    if panel._awpDragging or panel._awpMoved then return true end
    local width = quest and (quest.right - quest.left) or 360
    width = math.min(math.max(width, 320), screen.right - screen.left - 2 * GAP)
    local height = math.min(map.top - map.bottom, screen.top - screen.bottom - 2 * GAP)
    if width <= 0 or height <= 0 then return end
    local top = math.min(math.max(map.top, screen.bottom + height + GAP), screen.top - GAP)
    local spoken = GetRect(rawget(_G, "SpokenPlacesPanel"), uiScale)
    local mapzerothFrame = GetMapzerothFrame()
    local mapzeroth = mapzerothFrame and mapzerothFrame:GetParent() == worldMap and GetRect(mapzerothFrame, uiScale)
    local docks = { spoken or false, mapzeroth or false }
    local left = reach + GAP
    -- Clearing one dock can put the queue in the way of the other. Each
    -- adjustment moves right, while our anchor stays relative to the map.
    local previousLeft
    repeat
        previousLeft = left
        for _, rect in ipairs(docks) do
            if rect and Overlaps(rect, left, left + width, top, top - height) then
                left = rect.right + GAP
            end
        end
    until left == previousLeft
    if left + width > screen.right - GAP then
        left = map.left - GAP - width
    end

    local floating = (worldMap.IsMaximized and worldMap:IsMaximized()) or left < screen.left + GAP
    if floating then
        -- In a narrow layout Mapzeroth can dock inside the map. Center an
        -- automatically placed queue in the largest remaining strip.
        if mapzeroth and Overlaps(mapzeroth, canvasLeft, canvasRight, top, top - height) then
            local before, after = mapzeroth.left - GAP, mapzeroth.right + GAP
            if before > canvasLeft and before - canvasLeft >= canvasRight - after then
                canvasRight = before
            elseif after < canvasRight then
                canvasLeft = after
            end
        end
        if canvasRight > canvasLeft then width = math.min(width, canvasRight - canvasLeft) end
    end
    local parent = floating and UIParent or worldMap
    if panel:GetParent() ~= parent then panel:SetParent(parent) end
    local panelScale = uiScale / parent:GetEffectiveScale()
    if panel:GetScale() ~= panelScale then panel:SetScale(panelScale) end
    FollowMapLayer(panel, worldMap, worldMap:GetFrameLevel() + 10)
    FitPanel(panel, width, height, floating)
    if floating then
        left = math.max(canvasLeft, (canvasLeft + canvasRight - width) / 2)
        PlaceAt(panel, UIParent, screen, left, top, uiScale)
    else
        PlaceAt(panel, worldMap, map, left, top, uiScale)
    end
    return floating
end
