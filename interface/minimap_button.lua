-- ============================================================
-- Minimap button and menu
-- ============================================================
--
-- Builds the minimap menu and manages the button's tooltip, position and addon
-- compartment entry points.

local NS = _G.AzerothWaypointNS
local state = NS.State

state.minimapButton = state.minimapButton or {}
local minimapState = state.minimapButton

local ICON = "Interface\\AddOns\\AzerothWaypoint\\media\\icon_small.png"
local BUTTON_SIZE = 32
local SNAP_RADIUS_ADJ = -5

local function GetMinimapSettings()
    return type(NS.GetMinimapButtonSettings) == "function"
        and NS.GetMinimapButtonSettings()
        or { enabled = true }
end

local function EllesmereManages(button)
    local manages = rawget(_G, "_EBS_ManagesAddonButton")
    if button and type(manages) == "function" then
        local ok, owned = pcall(manages, button)
        if ok and owned == true then
            minimapState.ellesmereOwned = true
            return true
        end
    end
    return false
end

local function RelayoutEllesmere()
    local relayout = rawget(_G, "_EBS_RelayoutAddonButtons")
    if type(relayout) == "function" then relayout() end
end

local function CloseEllesmereFlyout()
    local ui = rawget(_G, "EllesmereUI")
    local module = ui and ui._ModuleNS and ui._ModuleNS.EllesmereUIMinimap
    if module and type(module.MinimapRowButtons) == "function" then
        local ok, _, _, _, panel = pcall(module.MinimapRowButtons)
        if ok and panel and panel:IsShown() then panel:Hide() end
    end
end

local function OpenOptions()
    if type(NS.OpenOptionsPanel) == "function" then
        NS.OpenOptionsPanel()
    end
end

local function OpenHelp()
    if type(NS.ShowHelp) == "function" then
        NS.ShowHelp("overview")
    end
end

local function OpenQueue()
    if type(NS.ShowQueuePanel) == "function" then
        NS.ShowQueuePanel({ forceQuestLog = true })
    end
end

local function CreateButton(root, text, callback, enabled)
    local item = root:CreateButton(text, callback)
    if item and item.SetEnabled then item:SetEnabled(enabled ~= false) end
    return item
end

local function AddDivider(root)
    if root.CreateDivider then root:CreateDivider() end
end

local guideCommands = {
    { "Make Active", "active" }, { "Route This Step", "route" },
    { "Next Step",   "next" }, { "Previous Step", "prev" }, { "Skip Step", "skip" },
    { "Mark Step Complete",        "complete" }, { "Choose Task", "tasks" },
    { "Return to Automatic Order", "automatic" }, { "Recheck Progress", "reload" },
    { "Current Guide Steps", "steps" }, { "Native Guide Menu", "menu" }, { "Native Settings", "settings" },
}

local function GuideAvailable(key)
    local provider = NS.GetGuideTrackerViewerProvider and NS.GetGuideTrackerViewerProvider(key)
    if not provider or not provider.controls then return end
    local available = provider.isAvailable
    if available then
        local ok, loaded = pcall(available)
        if not ok or not loaded then return end
    end
    return provider
end

-- ============================================================
-- Guide and service menus
-- ============================================================

local function AddGuideMenu(root, key, provider, anchor)
    local common = NS.Internal.GuideTrackerViewer
    local actions, controls = common.Actions, provider.controls
    local function Command(label, action)
        if type(controls[action]) ~= "function" then return end
        local enabled = actions.GetActionState(key, action)
        CreateButton(root, controls.menuLabels and controls.menuLabels[action] or label, function()
            local ok, reason = actions.Run(key, action, anchor)
            if not ok and reason then NS.Msg(reason) end
        end, enabled)
    end
    for _, entry in ipairs(guideCommands) do Command(entry[1], entry[2]) end
    if common.Tabs.Supports(key) then
        common.Tabs.AddMenu(key, root, anchor)
    else
        Command("Open New Guide...", "picker")
    end
    AddDivider(root)
    for _, option in ipairs({ { "enabled", "Show AWP Tracker Viewer" }, { "hideNative", "Hide Native Guide Frame" } }) do
        local field, label = option[1], option[2]
        root:CreateCheckbox(label, function()
            return NS.GetGuideTrackerViewerProviderSettings(key)[field] == true
        end, function()
            if not GuideAvailable(key) then return end
            local settings = NS.GetGuideTrackerViewerProviderSettings(key)
            NS.SetGuideTrackerViewerProviderSetting(key, field, not settings[field])
            NS.ApplyGuideTrackerViewerSettings(key)
        end)
    end
end

function NS.ShowMinimapButtonMenu(anchorFrame)
    local util = rawget(_G, "MenuUtil")
    if not util or not util.CreateContextMenu then
        OpenOptions(); return
    end
    local function Generate(anchor, root)
        root:SetTag("MENU_AWP_MINIMAP")
        root:CreateTitle("AzerothWaypoint")
        local active = NS.GetActiveGuideProvider and NS.GetActiveGuideProvider()
        local activeProvider = active and GuideAvailable(active)
        if activeProvider then
            local submenu = root:CreateButton("Active Guide: " .. activeProvider.displayName)
            AddGuideMenu(submenu, active, activeProvider, anchor)
        end
        -- Other loaded guides follow Viewer order, including hidden Viewers.
        for _, key in ipairs(NS.GetGuideTrackerViewerOrder and NS.GetGuideTrackerViewerOrder() or {}) do
            if key ~= active then
                local provider = GuideAvailable(key)
                if provider then AddGuideMenu(root:CreateButton(provider.displayName), key, provider, anchor) end
            end
        end
        local search = NS.Internal.ServiceSearch
        local services = search and search.GetCatalog()
        if services and #services > 0 then
            local function AddSearchEntries(parent, entries)
                for _, entry in ipairs(entries) do
                    if entry.children then
                        AddSearchEntries(parent:CreateButton(entry.label), entry.children)
                    else
                        local query = entry.query
                        parent:CreateButton(entry.label, function() search.Request(query) end)
                    end
                end
            end
            AddSearchEntries(root:CreateButton("Search Nearby"), services)
        end
        AddDivider(root)
        local pad = NS.Internal.Controller
        if pad and pad.Enabled() then
            root:CreateButton("Navigate AWP Guides", function() pad.NavigateGuides() end)
            root:CreateButton("Navigate Guide Action Panels", function() pad.NavigateGuides(true) end)
        end
        root:CreateButton("Open AWP Settings", OpenOptions)
        root:CreateButton("Open Help", OpenHelp)
        root:CreateButton("Open Queue", OpenQueue)
        root:CreateButton("Reset Minimap Button Position", function() NS.ResetMinimapButtonPosition() end)
        root:CreateButton("Hide Minimap Button", function() NS.SetMinimapButtonEnabled(false) end)
    end
    NS.Internal.MinimapMenus.Open(anchorFrame, Generate)
end

-- ============================================================
-- Tooltip and button position
-- ============================================================

local function ShowTooltip(owner)
    if not _G.GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("AzerothWaypoint", 1, 1, 1)
    if NS.VERSION then
        GameTooltip:AddLine("v" .. tostring(NS.VERSION), 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Left-click: AWP settings", 0, 1, 0)
    GameTooltip:AddLine("Right-click: quick menu", 0, 1, 0)
    if owner == minimapState.button then
        GameTooltip:AddLine(EllesmereManages(owner) and "Position managed by Ellesmere UI" or "Drag: move button",
            0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

local function HideTooltip()
    if _G.GameTooltip then GameTooltip:Hide() end
end

local function ApplyDefaultPosition(button)
    button:ClearAllPoints()
    button:SetPoint("CENTER", _G.Minimap or _G.UIParent, "BOTTOMLEFT", 16, 16)
end

local function ApplySavedPosition(button)
    local settings = GetMinimapSettings()
    local pos = settings.position
    button:ClearAllPoints()
    if type(pos) == "table" and pos.point then
        button:SetPoint(pos.point, _G.UIParent, pos.relPoint or "CENTER", pos.x or 0, pos.y or 0)
    else
        ApplyDefaultPosition(button)
    end
end

local function SaveButtonPosition(button)
    if type(NS.SetMinimapButtonSetting) ~= "function" then return end
    if not button or type(button.GetCenter) ~= "function" or not _G.UIParent then return end
    local bx, by = button:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not bx or not by or not ux or not uy then
        NS.SetMinimapButtonSetting("position", nil)
        return
    end
    NS.SetMinimapButtonSetting("position", {
        point = "CENTER",
        relPoint = "CENTER",
        x = bx - ux,
        y = by - uy,
    })
end

local FinishDrag
local function SnapRadius(minimap, width, dx, dy, distance)
    local mapWidth, mapHeight = minimap:GetWidth(), minimap:GetHeight()
    local getShape = rawget(_G, "GetMinimapShape")
    local shape = type(getShape) == "function" and getShape()
    if shape ~= "SQUARE" and (shape == "ROUND" or mapWidth == mapHeight) then
        return (mapWidth + width) / 2
    end
    -- Ellesmere crops a square canvas to 4:3 using symmetric hit insets.
    if minimap.GetHitRectInsets then
        local left, right, top, bottom = minimap:GetHitRectInsets()
        mapWidth = mapWidth - math.max(0, left or 0) - math.max(0, right or 0)
        mapHeight = mapHeight - math.max(0, top or 0) - math.max(0, bottom or 0)
    end
    if mapWidth <= 0 or mapHeight <= 0 then return (minimap:GetWidth() + width) / 2 end
    -- Intersect the cursor ray with the first edge reached by the button.
    return distance / math.max(2 * math.abs(dx) / (mapWidth + width), 2 * math.abs(dy) / (mapHeight + width))
end

local function UpdateDragPosition(button)
    if EllesmereManages(button) then
        FinishDrag(button, true); return
    end
    local minimap = _G.Minimap
    if not minimap or type(minimap.GetCenter) ~= "function" then return end

    local width = button:GetWidth()
    local x, y = minimap:GetCenter()
    local scale = minimap:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    if not x or not y or not mx or not my or not scale or scale == 0 then return end

    mx = mx / scale
    my = my / scale
    local dx, dy = mx - x, my - y
    local dist = (dx * dx + dy * dy) ^ 0.5
    if dist == 0 then return end

    local radius = SnapRadius(minimap, width, dx, dy, dist)
    local radMin = radius + SNAP_RADIUS_ADJ
    local radSnap = radius + width * 0.2
    local radPull = radius + width * 0.7
    local radFree = radius + width
    local radClamp

    if dist <= radSnap then
        button._awpSnapped = true
        radClamp = radMin
    elseif dist < radPull and button._awpSnapped then
        radClamp = radMin
    elseif dist < radFree and button._awpSnapped then
        radClamp = radMin + (dist - radPull) / 2
    else
        button._awpSnapped = false
    end

    if radClamp then
        dx = dx / (dist / radClamp)
        dy = dy / (dist / radClamp)
        button:ClearAllPoints()
        button:SetPoint("CENTER", minimap, "CENTER", dx, dy)
    end
end

FinishDrag = function(button, cancel)
    if button:GetScript("OnUpdate") ~= UpdateDragPosition then return end
    button:SetScript("OnUpdate", nil)
    button:StopMovingOrSizing()
    if cancel ~= true and not EllesmereManages(button) then SaveButtonPosition(button) end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, function()
            if button:GetScript("OnUpdate") ~= UpdateDragPosition then button._awpSuppressClick = false end
        end)
    else
        button._awpSuppressClick = false
    end
end

local function StartDrag(button)
    if EllesmereManages(button) then return end
    button._awpSuppressClick = true
    button:StartMoving()
    button:SetScript("OnUpdate", UpdateDragPosition)
end

local function EnableStandaloneDrag(button)
    button:SetMovable(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", StartDrag)
    button:SetScript("OnDragStop", FinishDrag)
end

-- ============================================================
-- Minimap button and compartment callbacks
-- ============================================================

local function HandleShortcutClick(anchor, mouseButton)
    HideTooltip()
    if mouseButton == "RightButton" then
        NS.ShowMinimapButtonMenu(anchor)
    else
        OpenOptions()
    end
end

local function CreateMinimapButton()
    if minimapState.button then return minimapState.button end

    local parent = _G.Minimap or _G.UIParent
    local button = CreateFrame("Button", "AzerothWaypointMinimapButton", parent)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local normal = button:CreateTexture(nil, "ARTWORK")
    normal:SetTexture(ICON)
    normal:SetAllPoints(button)
    button:SetNormalTexture(normal)
    button.icon = normal

    local pushed = button:CreateTexture(nil, "ARTWORK")
    pushed:SetTexture(ICON)
    pushed:SetAllPoints(button)
    pushed:SetVertexColor(0.75, 0.75, 0.75)
    button:SetPushedTexture(pushed)

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture(ICON)
    highlight:SetAllPoints(button)
    highlight:SetBlendMode("ADD")
    highlight:SetVertexColor(1, 1, 1, 0.35)
    button:SetHighlightTexture(highlight)

    button:SetScript("OnClick", function(self, mouseButton)
        if self._awpSuppressClick then return end
        HandleShortcutClick(self, mouseButton)
    end)
    EnableStandaloneDrag(button)
    button:SetScript("OnHide", FinishDrag)
    button:SetScript("OnEnter", ShowTooltip)
    button:SetScript("OnLeave", HideTooltip)

    minimapState.button = button
    ApplySavedPosition(button)
    return button
end

local events
local refreshPending
local function EnsureEvents()
    if events then return end
    events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:SetScript("OnEvent", function(self, event, addon)
        if event == "PLAYER_REGEN_ENABLED" then
            self:UnregisterEvent(event)
            NS.RefreshMinimapButton()
        elseif minimapState.button and (event == "PLAYER_ENTERING_WORLD" or addon == "EllesmereUIMinimap") then
            if refreshPending or not minimapState.ellesmereOwned
                and type(rawget(_G, "_EBS_RelayoutAddonButtons")) ~= "function" then
                return
            end
            refreshPending = true
            C_Timer.After(0, function()
                refreshPending = nil
                -- The minimap already discovers buttons on world entry.
                if event == "ADDON_LOADED" then RelayoutEllesmere() end
                if EllesmereManages(minimapState.button) or minimapState.ellesmereOwned then
                    NS.RefreshMinimapButton()
                end
            end)
        end
    end)
end

local function RestoreStandaloneButton(button)
    button:SetParent(_G.Minimap or UIParent)
    if button.SetFixedFrameStrata then button:SetFixedFrameStrata(false) end
    if button.SetFixedFrameLevel then button:SetFixedFrameLevel(false) end
    button:SetFrameStrata("MEDIUM")
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetHitRectInsets(0, 0, 0, 0)
    button.icon:ClearAllPoints()
    button.icon:SetAllPoints(button)
    button.icon:SetTexCoord(0, 1, 0, 1)
    EnableStandaloneDrag(button)
    minimapState.ellesmereOwned, minimapState.parked = nil, nil
end

function NS.RefreshMinimapButton()
    EnsureEvents()
    -- A managed button may be anchored to an addon-owned flyout. Any
    -- reparenting or layout request during combat must wait.
    if InCombatLockdown and InCombatLockdown() then
        minimapState.pendingCombat = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    minimapState.pendingCombat = nil
    local created = not minimapState.button
    local button = CreateMinimapButton()
    local managed = EllesmereManages(button)
    local enabled = GetMinimapSettings().enabled ~= false
    local changed = minimapState.enabled ~= enabled
    minimapState.enabled = enabled
    if managed then
        FinishDrag(button, true)
        local visible = rawget(_G, "_EBS_AddonVisible")
        local visibilityChanged = type(visible) == "table" and visible[button] ~= enabled
        if not enabled then
            if not minimapState.parked then
                CloseEllesmereFlyout()
                local parking = minimapState.parking
                if not parking then
                    parking = CreateFrame("Frame", nil, UIParent)
                    parking:Hide()
                    minimapState.parking = parking
                end
                -- The profile refresh can Show every button still in the
                -- flyout, even an excluded one. Leave the native scan roots.
                button:SetParent(parking)
                button:ClearAllPoints()
                button:SetPoint("CENTER", parking, "CENTER")
                minimapState.parked = true
                button:Hide()
                changed = true
            end
        elseif minimapState.parked then
            button:SetParent(_G.Minimap or UIParent)
            ApplySavedPosition(button)
            minimapState.parked = nil
            button:Show()
            changed = true
        elseif visibilityChanged then
            button:Show()
        end
        -- Explicit preference changes must also reach a row button, which
        -- may never have had the grouped button's Show/Hide hooks installed.
        if type(visible) == "table" and visible[button] ~= nil then visible[button] = enabled end
        if changed or visibilityChanged then RelayoutEllesmere() end
        return
    end

    local released = minimapState.ellesmereOwned or minimapState.parked
    if released then
        RestoreStandaloneButton(button)
    elseif enabled and (not button:GetScript("OnDragStart") or not button:GetScript("OnDragStop")) then
        -- A native rescan can reclaim the button after parking and remove
        -- its drag scripts without AWP observing that intermediate ownership.
        EnableStandaloneDrag(button)
    end
    if button:GetScript("OnUpdate") ~= UpdateDragPosition then ApplySavedPosition(button) end
    if enabled then
        button:Show()
        if released then button:SetAlpha(1) end
    else
        button:Hide()
    end
    if created or changed or released then RelayoutEllesmere() end
end

function NS.GetMinimapButtonStatus()
    local settings = GetMinimapSettings()
    local status = settings.enabled and "shown" or "hidden"
    if EllesmereManages(minimapState.button) then status = status .. " (Ellesmere UI)" end
    if minimapState.pendingCombat then status = status .. " (waiting for combat to end)" end
    return status
end

function AzerothWaypoint_OnAddonCompartmentEnter(_, buttonFrame)
    ShowTooltip(buttonFrame)
end

function AzerothWaypoint_OnAddonCompartmentLeave()
    HideTooltip()
end

function AzerothWaypoint_OnAddonCompartmentClick(_, mouseButton, buttonFrame)
    HandleShortcutClick(buttonFrame, mouseButton)
end
