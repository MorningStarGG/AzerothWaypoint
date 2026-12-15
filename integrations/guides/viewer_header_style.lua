-- ============================================================
-- Tracker header appearance
-- ============================================================
--
-- Reads the host tracker's header appearance and applies it to guide headers,
-- including pooled controls. Appearance matching reads the tracker style and
-- updates AWP controls. The tracker retains ownership of its native settings.

local NS = _G.AzerothWaypointNS

---@diagnostic disable: need-check-nil, undefined-field

NS.Internal = NS.Internal or {}
NS.Internal.GuideTrackerViewer = NS.Internal.GuideTrackerViewer or {}

local Common = NS.Internal.GuideTrackerViewer
local Host = Common.Host
local Appearance = NS.Internal.Appearance
local Style = {}
Common.HeaderStyle = Style

-- Kaliel's Tracker deliberately removes its private addon object from
-- AceAddon's registry.  Its already-styled native header regions are the
-- supported integration surface here: read their resolved scalar values and
-- apply those values to AWP-owned regions.  Never retain or reparent a KT
-- texture/font region and never write to KT's profile or native frames.
local baselines = setmetatable({}, { __mode = "k" })
local hookedRegions = setmetatable({}, { __mode = "k" })
local headerArtKeys = { "Background", "BG", "Top", "Bottom" }
local controlKeys = { "settingsBtn", "guideBtn", "prevBtn", "nextBtn" }
local hostAdapters = {
    gw2ui = Common.GW2UIHost,
    ellesmere = Common.EllesmereHost,
    daylight = Common.DaylightHost,
    questie = Common.QuestieHost,
    syling = Common.SylingHost,
}
local hostStyles, watchedHosts = {}, {}
local fontFields = { "file", "size", "flags", "sr", "sg", "sb", "sa", "sx", "sy" }
local fontRoles = { "toolbar", "heading", "body", "tip", "progress" }
local customOutline = { none = "", thin = "OUTLINE", thick = "THICKOUTLINE" }
local dividerFields = { "edge", "r", "g", "b", "a" }
local function SameFontMetrics(left, right)
    return left == right or left and right and left.file == right.file
        and left.size == right.size and left.flags == right.flags
end

local KT_MODULE_CANDIDATES = {
    "KT_QuestObjectiveTracker",
    "KT_CampaignQuestObjectiveTracker",
    "KT_WorldQuestObjectiveTracker",
    "KT_BonusObjectiveTracker",
    "KT_AchievementObjectiveTracker",
    "KT_ScenarioObjectiveTracker",
    "KT_AdventureObjectiveTracker",
    "KT_MonthlyActivitiesObjectiveTracker",
    "KT_InitiativeTasksObjectiveTracker",
    "KT_ProfessionsRecipeTracker",
    "KT_UIWidgetObjectiveTracker",
}

local function CopyValues(...)
    return { n = select("#", ...), ... }
end

local function IsNumber(value)
    return type(value) == "number"
end

local function ReadVertexColor(region)
    if not region or type(region.GetVertexColor) ~= "function" then return nil end
    local ok, r, g, b, a = pcall(region.GetVertexColor, region)
    if not ok or not IsNumber(r) or not IsNumber(g) or not IsNumber(b) then return nil end
    return { r = r, g = g, b = b, a = IsNumber(a) and a or 1 }
end

local function ApplyVertexColor(region, color, preserveAlpha)
    if not region or type(region.SetVertexColor) ~= "function" or type(color) ~= "table" then
        return false
    end
    local alpha = IsNumber(color.a) and color.a or 1
    if preserveAlpha and type(region.GetVertexColor) == "function" then
        local ok, _, _, _, currentAlpha = pcall(region.GetVertexColor, region)
        if ok and IsNumber(currentAlpha) then alpha = currentAlpha end
    end
    return pcall(region.SetVertexColor, region, color.r, color.g, color.b, alpha)
end

local function ReadTextColor(fontString)
    if not fontString or type(fontString.GetTextColor) ~= "function" then return nil end
    local ok, r, g, b, a = pcall(fontString.GetTextColor, fontString)
    if not ok or not IsNumber(r) or not IsNumber(g) or not IsNumber(b) then return nil end
    return { r = r, g = g, b = b, a = IsNumber(a) and a or 1 }
end

local function ApplyTextColor(fontString, color)
    if not fontString or type(fontString.SetTextColor) ~= "function" or type(color) ~= "table" then
        return false
    end
    return pcall(fontString.SetTextColor, fontString,
        color.r, color.g, color.b, IsNumber(color.a) and color.a or 1)
end

local function CapturePoints(region)
    if not region or type(region.GetNumPoints) ~= "function" or type(region.GetPoint) ~= "function" then
        return nil
    end
    local okCount, count = pcall(region.GetNumPoints, region)
    if not okCount or not IsNumber(count) then return nil end
    local points = {}
    for index = 1, count do
        local okPoint, point, relativeTo, relativePoint, x, y = pcall(region.GetPoint, region, index)
        if okPoint and point then
            points[#points + 1] = { point, relativeTo, relativePoint, x, y }
        end
    end
    return points
end

local function RestorePoints(region, points)
    if not region or type(points) ~= "table" or type(region.ClearAllPoints) ~= "function"
        or type(region.SetPoint) ~= "function"
    then
        return
    end
    pcall(region.ClearAllPoints, region)
    for index = 1, #points do
        local point = points[index]
        pcall(region.SetPoint, region, point[1], point[2], point[3], point[4], point[5])
    end
end

local function CaptureBackgroundTexture(texture)
    if not texture then return nil end
    local snapshot = { points = CapturePoints(texture) }
    if type(texture.IsShown) == "function" then
        local ok, shown = pcall(texture.IsShown, texture)
        if ok then snapshot.shown = not not shown end
    end
    if snapshot.shown == nil then snapshot.shown = true end
    if type(texture.GetWidth) == "function" then
        local ok, width = pcall(texture.GetWidth, texture)
        if ok and IsNumber(width) then snapshot.width = width end
    end
    if type(texture.GetHeight) == "function" then
        local ok, height = pcall(texture.GetHeight, texture)
        if ok and IsNumber(height) then snapshot.height = height end
    end
    if type(texture.GetAtlas) == "function" then
        local ok, atlas = pcall(texture.GetAtlas, texture)
        if ok then snapshot.atlas = atlas end
    end
    if type(texture.GetTexture) == "function" then
        local ok, value = pcall(texture.GetTexture, texture)
        if ok then snapshot.texture = value end
    end
    if type(texture.GetTexCoord) == "function" then
        local ok, a, b, c, d, e, f, g, h = pcall(texture.GetTexCoord, texture)
        if ok then snapshot.texCoord = CopyValues(a, b, c, d, e, f, g, h) end
    end
    return snapshot
end

local function SetShown(region, shown)
    if shown then
        if type(region.Show) == "function" then pcall(region.Show, region) end
    elseif type(region.Hide) == "function" then
        pcall(region.Hide, region)
    end
end

local function RestoreBackgroundTexture(texture, snapshot)
    if not texture or type(snapshot) ~= "table" then return end
    if snapshot.atlas and type(texture.SetAtlas) == "function" then
        pcall(texture.SetAtlas, texture, snapshot.atlas, false)
    elseif type(texture.SetTexture) == "function" then
        pcall(texture.SetTexture, texture, snapshot.texture)
    end
    if snapshot.texCoord and type(texture.SetTexCoord) == "function" then
        pcall(texture.SetTexCoord, texture, unpack(snapshot.texCoord, 1, snapshot.texCoord.n))
    end
    if IsNumber(snapshot.width) and IsNumber(snapshot.height) and type(texture.SetSize) == "function" then
        pcall(texture.SetSize, texture, snapshot.width, snapshot.height)
    end
    RestorePoints(texture, snapshot.points)
    SetShown(texture, snapshot.shown)
end

local function CaptureFont(fontString)
    if not fontString or type(fontString.GetFont) ~= "function" then return nil end
    local ok, file, size, flags = pcall(fontString.GetFont, fontString)
    if not ok or not file or not IsNumber(size) then return nil end
    local snapshot = { file = file, size = size, flags = flags }
    if type(fontString.GetShadowColor) == "function" then
        local okShadow, r, g, b, a = pcall(fontString.GetShadowColor, fontString)
        if okShadow and IsNumber(r) and IsNumber(g) and IsNumber(b) then
            snapshot.shadowColor = { r, g, b, IsNumber(a) and a or 1 }
        end
    end
    if type(fontString.GetShadowOffset) == "function" then
        local okOffset, x, y = pcall(fontString.GetShadowOffset, fontString)
        if okOffset and IsNumber(x) and IsNumber(y) then snapshot.shadowOffset = { x, y } end
    end
    return snapshot
end

function Style.ReadFont(sample)
    local font = CaptureFont(sample)
    if not font then return end
    local r, g, b, a = unpack(font.shadowColor or {})
    local x, y = unpack(font.shadowOffset or {})
    return {
        active = true,
        viewerShadow = true,
        file = font.file,
        size = font.size,
        flags = font.flags,
        sr = r,
        sg = g,
        sb = b,
        sa = a,
        sx = x,
        sy = y
    }
end

local function ApplyFontSnapshot(fontString, snapshot)
    if not fontString or type(snapshot) ~= "table" or type(fontString.SetFont) ~= "function" then
        return false
    end
    local ok = pcall(fontString.SetFont, fontString, snapshot.file, snapshot.size, snapshot.flags)
    if not ok then return false end
    if snapshot.shadowColor and type(fontString.SetShadowColor) == "function" then
        pcall(fontString.SetShadowColor, fontString, unpack(snapshot.shadowColor))
    end
    if snapshot.shadowOffset and type(fontString.SetShadowOffset) == "function" then
        pcall(fontString.SetShadowOffset, fontString, unpack(snapshot.shadowOffset))
    end
    return true
end

local function CollectButtonTextures(module)
    local controls = module and module._awpControls
    if type(controls) ~= "table" then return {} end
    local textures, seen = {}, {}
    local getters = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }
    for _, key in ipairs({ "settingsBtn", "guideBtn", "nextBtn", "prevBtn" }) do
        local button = controls[key]
        if button then
            for _, region in ipairs(button._awpButtonTintRegions or {}) do
                if not seen[region] then
                    seen[region] = true
                    textures[#textures + 1] = region
                end
            end
            for index = 1, #getters do
                local getter = button[getters[index]]
                if type(getter) == "function" then
                    local ok, texture = pcall(getter, button)
                    if ok and texture and not seen[texture] then
                        seen[texture] = true
                        textures[#textures + 1] = texture
                    end
                end
            end
        end
    end
    return textures
end

-- ============================================================
-- Header appearance snapshots
-- ============================================================

function Style.CaptureBaseline(module)
    if not module or baselines[module] then return baselines[module] end
    local header = module.Header
    if not header then return nil end
    local title = header.Text or header.HeaderText
    local buttonTextures = CollectButtonTextures(module)
    local buttonColors = {}
    for index = 1, #buttonTextures do
        buttonColors[buttonTextures[index]] = ReadVertexColor(buttonTextures[index])
    end
    local baseline = {
        header = header,
        title = title,
        icon = header.Icon,
        background = header.Background,
        texture = CaptureBackgroundTexture(header.Background),
        backgroundColor = ReadVertexColor(header.Background),
        font = CaptureFont(title),
        titleColor = ReadTextColor(title),
        iconColor = ReadVertexColor(header.Icon),
        buttonTextures = buttonTextures,
        buttonColors = buttonColors,
        applied = {},
    }
    baselines[module] = baseline
    return baseline
end

local function IsUsableSourceHeader(header, targetHeader)
    return header and header ~= targetHeader and header.Background
        and (header.Text or header.HeaderText)
end

local function FindKTSourceHeader(module)
    local targetHeader = module and module.Header
    local container = rawget(_G, "KT_ObjectiveTrackerFrame")
    local modules = container and container.modules
    if type(modules) == "table" then
        for index = 1, #modules do
            local candidate = modules[index]
            local header = candidate and candidate ~= module and candidate.Header or nil
            if IsUsableSourceHeader(header, targetHeader) then return header end
        end
    end
    for index = 1, #KT_MODULE_CANDIDATES do
        local candidate = rawget(_G, KT_MODULE_CANDIDATES[index])
        local header = candidate and candidate ~= module and candidate.Header or nil
        if IsUsableSourceHeader(header, targetHeader) then return header end
    end
    return nil
end

local function FindKTButtonTexture()
    local frame = rawget(_G, "!KalielsTrackerFrame")
    local button = frame and frame.MinimizeButton
    if not button or type(button.GetNormalTexture) ~= "function" then return nil, nil end
    local okTexture, texture = pcall(button.GetNormalTexture, button)
    if not okTexture or not texture then return nil, nil end

    -- KT intentionally turns this texture white while it is hovered.  That is
    -- transient button state, not the configured button color. Keep the last
    -- applied AWP color until KT's OnLeave restores the resolved color.
    if type(button.IsMouseOver) == "function" then
        local okMouse, mouseOver = pcall(button.IsMouseOver, button)
        if okMouse and mouseOver then return texture, nil end
    end
    return texture, ReadVertexColor(texture)
end

-- ============================================================
-- Kaliel's Tracker header style
-- ============================================================

local function ResolveKTAppearance(module)
    local sourceHeader = FindKTSourceHeader(module)
    if not sourceHeader then return nil end
    local sourceTitle = sourceHeader.Text or sourceHeader.HeaderText
    local buttonTexture, buttonColor = FindKTButtonTexture()
    return {
        texture = CaptureBackgroundTexture(sourceHeader.Background),
        backgroundColor = ReadVertexColor(sourceHeader.Background),
        font = CaptureFont(sourceTitle),
        textIconColor = ReadTextColor(sourceTitle),
        buttonColor = buttonColor,
        sourceBackground = sourceHeader.Background,
        sourceTitle = sourceTitle,
        sourceButtonTexture = buttonTexture,
    }
end

local function ApplyResolvedTexture(baseline, snapshot)
    local texture = baseline.background
    if not texture or type(snapshot) ~= "table" then return false end
    if not snapshot.shown then
        SetShown(texture, false)
        return true
    end
    if snapshot.atlas and type(texture.SetAtlas) == "function" then
        pcall(texture.SetAtlas, texture, snapshot.atlas, false)
    elseif type(texture.SetTexture) == "function" then
        pcall(texture.SetTexture, texture, snapshot.texture)
    else
        return false
    end
    if snapshot.texCoord and type(texture.SetTexCoord) == "function" then
        pcall(texture.SetTexCoord, texture, unpack(snapshot.texCoord, 1, snapshot.texCoord.n))
    end
    if IsNumber(snapshot.width) and IsNumber(snapshot.height) and type(texture.SetSize) == "function" then
        pcall(texture.SetSize, texture, snapshot.width, snapshot.height)
    end

    -- Preserve the source's layout shape, but anchor every copied point to
    -- AWP's own header. This is the boundary that prevents cross-frame
    -- attachment to a KT-owned native module.
    if type(snapshot.points) == "table" and type(texture.ClearAllPoints) == "function"
        and type(texture.SetPoint) == "function"
    then
        pcall(texture.ClearAllPoints, texture)
        for index = 1, #snapshot.points do
            local point = snapshot.points[index]
            pcall(texture.SetPoint, texture, point[1], baseline.header, point[3], point[4], point[5])
        end
    end
    SetShown(texture, true)
    return true
end

local function ApplyTextIconColor(baseline, color)
    if type(color) ~= "table" then return false end
    local applied = ApplyTextColor(baseline.title, color)
    if baseline.icon then
        applied = ApplyVertexColor(baseline.icon, color, false) or applied
    end
    return applied
end

local function ApplyButtonColor(baseline, color)
    if type(color) ~= "table" then return false end
    local applied = false
    for index = 1, #baseline.buttonTextures do
        applied = ApplyVertexColor(baseline.buttonTextures[index], color, true) or applied
    end
    return applied
end

local function RestoreFacet(baseline, facet)
    if facet == "texture" then
        RestoreBackgroundTexture(baseline.background, baseline.texture)
    elseif facet == "backgroundColor" then
        ApplyVertexColor(baseline.background, baseline.backgroundColor, false)
    elseif facet == "font" then
        ApplyFontSnapshot(baseline.title, baseline.font)
    elseif facet == "textIconColor" then
        ApplyTextColor(baseline.title, baseline.titleColor)
        ApplyVertexColor(baseline.icon, baseline.iconColor, false)
    elseif facet == "buttonColor" then
        for texture, color in pairs(baseline.buttonColors) do
            ApplyVertexColor(texture, color, false)
        end
    end
    baseline.applied[facet] = nil
end

local sourceRefreshQueue = NS.Internal.Scheduling.CreateCoalescer(function()
    Style.RefreshAll()
end)

-- ============================================================
-- Source changes and refresh
-- ============================================================

local function ScheduleSourceRefresh() sourceRefreshQueue:Request() end

local function HookRegionMethods(region, methods)
    if not region or type(hooksecurefunc) ~= "function" then return end
    local hooked = hookedRegions[region]
    if not hooked then
        hooked = {}
        hookedRegions[region] = hooked
    end
    for index = 1, #methods do
        local method = methods[index]
        if not hooked[method] and type(region[method]) == "function" then
            local ok = pcall(hooksecurefunc, region, method, ScheduleSourceRefresh)
            if ok then hooked[method] = true end
        end
    end
end

local function InstallKTSourceHooks(values)
    if type(values) ~= "table" then return end
    HookRegionMethods(values.sourceBackground, {
        "SetTexture", "SetAtlas", "SetTexCoord", "SetVertexColor",
        "ClearAllPoints", "SetPoint", "SetSize", "SetWidth", "SetHeight",
        "SetShown", "Show", "Hide",
    })
    HookRegionMethods(values.sourceTitle, {
        "SetFont", "SetTextColor", "SetShadowColor", "SetShadowOffset",
    })
    HookRegionMethods(values.sourceButtonTexture, { "SetVertexColor" })
end

local function RefreshBaseline(module)
    local baseline = module and (baselines[module] or Style.CaptureBaseline(module)) or nil
    if not baseline then return false end

    local settings = type(NS.GetGuideTrackerViewerSettings) == "function"
        and NS.GetGuideTrackerViewerSettings(module._awpGuideProvider)
        or nil
    local enabled = settings and settings.ktHeaderStyle or {}
    local ktActive = Host and type(Host.IsKTLoaded) == "function" and Host.IsKTLoaded()
    local values = ktActive and ResolveKTAppearance(module) or nil
    if values then InstallKTSourceHooks(values) end

    local function applyFacet(facet, value, apply)
        if not enabled[facet] or not ktActive then
            if baseline.applied[facet] then RestoreFacet(baseline, facet) end
        elseif value ~= nil and apply(value) then
            baseline.applied[facet] = true
        end
    end

    applyFacet("texture", values and values.texture, function(value)
        return ApplyResolvedTexture(baseline, value)
    end)
    applyFacet("backgroundColor", values and values.backgroundColor, function(value)
        return ApplyVertexColor(baseline.background, value, false)
    end)
    applyFacet("font", values and values.font, function(value)
        return ApplyFontSnapshot(baseline.title, value)
    end)
    applyFacet("textIconColor", values and values.textIconColor, function(value)
        return ApplyTextIconColor(baseline, value)
    end)
    applyFacet("buttonColor", values and values.buttonColor, function(value)
        return ApplyButtonColor(baseline, value)
    end)
    return true
end

-- ============================================================
-- Tracker Viewer background and typography
-- ============================================================

local fallbackStyle = {}
local function SameFields(left, right, keys)
    if left == right then return true end
    if not left or not right then return false end
    for _, key in ipairs(keys) do
        if left[key] ~= right[key] then return false end
    end
    return true
end

local function SameTrackerFonts(left, right)
    if left == right then return true end
    for _, role in ipairs(fontRoles) do
        if not SameFields(left and left[role], right and right[role], fontFields) then
            return false
        end
    end
    return true
end

local dirtyHosts = {}
local trackerRefresh = NS.Internal.Scheduling.CreateCoalescer(function()
    if InCombatLockdown and InCombatLockdown() then
        Appearance.deferred = true
        return
    end
    Style.RefreshTrackerStyles()
end)

local function ReadTrackerStyle(id)
    local adapter = hostAdapters[id]
    if not adapter or not adapter.ReadViewerStyle then return fallbackStyle end
    if InCombatLockdown and InCombatLockdown() then return hostStyles[id] or fallbackStyle end
    if not watchedHosts[id] then
        watchedHosts[id] = true
        adapter.WatchViewerStyle(function()
            dirtyHosts[id] = true
            trackerRefresh:Request()
        end)
    end
    if not hostStyles[id] or dirtyHosts[id] then
        dirtyHosts[id] = nil
        local ok, nextStyle = pcall(adapter.ReadViewerStyle)
        if not ok or not nextStyle then nextStyle = fallbackStyle end
        local previous = hostStyles[id]
        if previous and nextStyle ~= fallbackStyle then
            if SameTrackerFonts(previous.fonts, nextStyle.fonts) then nextStyle.fonts = previous.fonts end
            if SameFields(previous.divider, nextStyle.divider, dividerFields) then nextStyle.divider = previous.divider end
        end
        if not previous or previous.fonts ~= nextStyle.fonts or previous.divider ~= nextStyle.divider
            or previous.transparent ~= nextStyle.transparent then
            hostStyles[id] = nextStyle
        end
    end
    return hostStyles[id]
end

local function RefreshViewerStyle(module, baseline)
    local settings = NS.GetGuideTrackerViewerProviderSettings and
        NS.GetGuideTrackerViewerProviderSettings(module._awpGuideProvider)
    local tracker = ReadTrackerStyle(module._awpViewerStyleHost)
    local mode = settings and settings.headerBackground or "tracker"
    baseline.headerMode = mode == "tracker" and (tracker.transparent and "tracker" or "inherit") or mode
    baseline.headerDivider = tracker.divider
    local textStyle = settings and settings.textStyle or "tracker"
    local matched = textStyle == "tracker" and tracker.fonts or nil
    local host = module._awpViewerStyleHost
    -- These hosts already supply the baseline through their native text renderer.
    baseline.matchNative = textStyle == "tracker" and (host == "blizzard" or host == "kaliel")
    local family = textStyle == "custom" and settings.textFont or nil
    local outline = textStyle == "custom" and settings.textOutline or nil
    local shadowMode = textStyle == "custom" and settings.textShadow or nil
    baseline.viewerTracker = tracker
    if baseline.textStyle == textStyle and baseline.viewerFonts == matched and baseline.fontFamily == family
        and baseline.fontOutline == outline and baseline.fontShadow == shadowMode then
        return
    end
    baseline.textStyle = textStyle
    baseline.viewerFonts, baseline.fontFamily, baseline.fontOutline, baseline.fontShadow = matched, family, outline,
        shadowMode
    baseline.customFont = nil
    if textStyle == "custom" then
        local shadow = shadowMode == "on" and 1 or shadowMode == "off" and 0 or nil
        local font = {
            viewerShadow = true,
            file = Appearance.GetViewerFontFile(family),
            flags = customOutline[outline],
            sr = shadow and 0,
            sg = shadow and 0,
            sb = shadow and 0,
            sa = shadow,
            sx = shadow,
            sy = shadow and -shadow
        }
        baseline.customFont = font
    end
end

function Style.ResolveFont(module, role, fallback)
    local baseline = baselines[module]
    if not baseline then return fallback end
    return baseline.viewerFonts and baseline.viewerFonts[role] or fallback, baseline.matchNative
end

function Style.GetCustomFont(module)
    local baseline = baselines[module]
    return baseline and baseline.customFont
end

function Style.HasTrackerTypography(module)
    local baseline = baselines[module]
    return baseline and baseline.textStyle ~= nil and not baseline.matchNative
end

function Style.SetHost(module, id)
    if module._awpViewerStyleHost == id then return end
    module._awpViewerStyleHost = id
    Style.Refresh(module)
end

function Style.UpdateSettings(module)
    if not module then return end
    if InCombatLockdown and InCombatLockdown() then
        if not Appearance then return end
        local baseline = Style.CaptureBaseline(module)
        if baseline then
            baseline.pendingSettings = true
            Appearance.deferred = true
        end
        return
    end
    Style.ApplyAppearance(module)
    if module.MarkDirty then module:MarkDirty() end
end

function Style.ApplyAppearance(module)
    if not Appearance or not module or not module._awpGuideProvider then return end
    local baseline = Style.CaptureBaseline(module)
    if not baseline then return end
    RefreshViewerStyle(module, baseline)
    local surface = "guide." .. module._awpGuideProvider
    local header = module.Header
    if header then
        Appearance.Tag(header, surface)
        Appearance.Text(header.Text or header.HeaderText, surface, "ACCENT", "enabled", "toolbar")
        if not baseline.artwork then
            baseline.artwork = {}
            for _, key in ipairs(headerArtKeys) do
                local region = header[key]
                if region and region.GetAlpha then baseline.artwork[#baseline.artwork + 1] = region end
            end
        end
        Appearance.StyleGuideHeader(header, surface, baseline.artwork, baseline.headerMode, baseline.headerDivider)
        local collapse = header.MinimizeButton
        if collapse and type(module.IsCollapsed) == "function" then
            if Appearance.visuals[collapse] then
                Appearance.UpdateVisual(collapse)
            else
                local art = { collapse:GetNormalTexture(), collapse:GetPushedTexture(), collapse:GetHighlightTexture() }
                Appearance.RegisterVisual(collapse, {
                    kind = "button",
                    surface = surface,
                    facet = "controls",
                    requiresDisclosureSkin = true,
                    disclosureRegions = art,
                    getCollapsed = function() return module:IsCollapsed() end
                })
                hooksecurefunc(header, "SetCollapsed", function() Appearance.UpdateVisual(collapse) end)
            end
        end
    end
    local controls = module._awpControls
    if controls then
        for _, key in ipairs(controlKeys) do
            if controls[key] then Appearance.StyleButton(controls[key], surface) end
        end
        Appearance.Text(controls.counter, surface, "VALUE", "progress")
        if controls.progressBar then Appearance.StyleProgress(controls.progressBar, surface) end
    end
    if Common.Controls then Common.Controls.RefreshAppearance(module) end
end

function Style.Refresh(module)
    module = module or rawget(_G, "AwpZygorTrackerModule")
    if not RefreshBaseline(module) then return false end
    Style.ApplyAppearance(module)
    return true
end

function Style.RefreshAll()
    local refreshed = false
    for module in pairs(baselines) do
        if Style.Refresh(module) then refreshed = true end
    end
    return refreshed
end

function Style.RefreshTrackerStyles()
    if not next(dirtyHosts) then return end
    for module, baseline in pairs(baselines) do
        local id = module._awpViewerStyleHost
        local tracker = id and (dirtyHosts[id] or hostStyles[id] ~= baseline.viewerTracker) and ReadTrackerStyle(id)
        if tracker and tracker ~= baseline.viewerTracker then
            local previousFonts = baseline.viewerFonts
            Style.ApplyAppearance(module)
            if previousFonts ~= baseline.viewerFonts then
                local metricChanged = false
                for _, role in ipairs(fontRoles) do
                    local before = previousFonts and previousFonts[role]
                    local after = baseline.viewerFonts and baseline.viewerFonts[role]
                    if not SameFontMetrics(before, after) then
                        metricChanged = true; break
                    end
                end
                if metricChanged and module.MarkDirty then
                    module:MarkDirty()
                elseif Appearance.RefreshModuleText then
                    Appearance.RefreshModuleText(module)
                end
            end
        end
    end
end

if Appearance then
    Appearance.RegisterRefreshCallback("beforeVisuals", function()
        for module, baseline in pairs(baselines) do
            RefreshBaseline(module)
            RefreshViewerStyle(module, baseline)
        end
    end)
    Appearance.RegisterRefreshCallback("afterVisuals", function()
        local registry = Common.Registry
        if not registry then return end
        for _, provider in pairs(registry.providers) do
            local module = provider.moduleName and rawget(_G, provider.moduleName)
            if module then
                Style.ApplyAppearance(module)
                if module.MarkDirty then module:MarkDirty() end
            end
        end
    end)
    Appearance.RegisterRefreshCallback("afterRefresh", function()
        Style.RefreshTrackerStyles()
        for module, baseline in pairs(baselines) do
            if baseline.pendingSettings then
                baseline.pendingSettings = nil
                Style.UpdateSettings(module)
            end
        end
    end)
end

-- Retain the published Zygor entry point, shared ownership lives in this adapter.
function NS.RefreshZygorTrackerViewerHeaderStyle() return Style.RefreshAll() end
