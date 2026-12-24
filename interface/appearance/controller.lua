-- ============================================================
-- UI Style selection
-- ============================================================
--
-- Chooses the active UI Style and owns its lifecycle. The controller selects a
-- provider, then refreshes or restores the registered controls as their
-- effective style changes.

local NS = _G.AzerothWaypointNS
NS.Internal = NS.Internal or {}
local Appearance = {
    texts = setmetatable({}, { __mode = "k" }),
    shells = setmetatable({}, { __mode = "k" }),
    moduleTexts = setmetatable({}, { __mode = "k" })
}
NS.Internal.Appearance = Appearance

local providers, providerOrder = {}, {}
-- Feature owners can adjust their baseline and layout around a UI style application.
local refreshCallbacks = { beforeVisuals = {}, afterVisuals = {}, afterRefresh = {} }
local refreshPending = false
local loggedIn, automaticID, choiceOffered = false, "awp", false
local availableChoices, readyProviders, unavailableReasons = {}, {}, {}
local effectiveID, fallbackReason, missingChoicePending = "awp", nil, false
local offeredChoiceKey
local CHOICE_POPUP = "AWP_APPEARANCE_CHOICE"

function Appearance.RegisterProvider(provider)
    providers[provider.id] = provider
    providerOrder[#providerOrder + 1] = provider
end

function Appearance.RegisterRefreshCallback(phase, callback)
    local callbacks = refreshCallbacks[phase]
    callbacks[#callbacks + 1] = callback
end

function Appearance.RunRefreshCallbacks(phase)
    for _, callback in ipairs(refreshCallbacks[phase]) do
        local ok, message = pcall(callback)
        if not ok then
            if geterrorhandler then
                geterrorhandler()(message)
            else
                error(message, 0)
            end
        end
    end
end

function Appearance.GetPreference()
    local id = NS.GetDB().appearanceProvider
    return (id == "awp" or providers[id]) and id or "auto"
end

-- ============================================================
-- Style selection
-- ============================================================

function Appearance.GetSelectedID()
    local id = Appearance.GetPreference()
    return id == "auto" and automaticID or id
end

function Appearance.GetEffectiveID() return effectiveID end

local function ProviderLabel(id)
    return id == "auto" and "Automatic" or providers[id] and providers[id].label or "AWP"
end

function Appearance.GetSelectionStatus()
    local text = "Selected: " ..
        ProviderLabel(Appearance.GetPreference()) .. ", using: " .. ProviderLabel(effectiveID) .. "."
    return fallbackReason and text .. " " .. fallbackReason or text
end

local function SyncSelection(id)
    local changed = false
    for _, provider in ipairs(providerOrder) do
        local settings, enabled = provider.GetSettings(), provider.id == id
        if settings.enabled ~= enabled then
            settings.enabled = enabled; changed = true
        end
    end
    return changed
end

local function RefreshOptions()
    for _, provider in ipairs(providerOrder) do if provider.RefreshOptions then provider.RefreshOptions() end end
end

local function AvailableProviders()
    local available, ready, reasons = {}, {}, {}
    for _, provider in ipairs(providerOrder) do
        local ok, api, reason = pcall(provider.GetAPI)
        if ok and api then
            available[#available + 1] = provider; ready[provider.id] = true
        elseif ok and type(reason) == "string" then
            reasons[provider.id] = reason
        end
    end
    return available, ready, reasons
end

local function SelectedAddonAbsent()
    local provider = providers[Appearance.GetPreference()]
    return provider and provider.addonName and not NS.IsAddonLoaded(provider.addonName)
end

local function SelectChoice(data, index)
    if Appearance.GetPreference() ~= data.preference then return end
    local id = data[index]
    if not id then return end
    if id ~= "awp" then
        local provider = providers[id]
        local ok, api = pcall(provider.GetAPI)
        if not ok or not api then
            Appearance.RequestRefresh(); return
        end
    end
    Appearance.Select(id, true)
end

-- Readiness is evaluated on coalesced startup/UI signals, never in visual
-- updates. A late UI initialization can therefore join the automatic choice.
local function RequestChoice(attempt)
    local visible = choiceOffered and StaticPopup_Visible and NS.Internal.Dialogs.Visible(CHOICE_POPUP)
    if choiceOffered and not visible then return end
    local preference = Appearance.GetPreference()
    local missing = preference ~= "auto" and SelectedAddonAbsent()
    local available = availableChoices
    if missing then
        if readyProviders[preference] or #available == 0 then return end
    elseif preference ~= "auto" or #available < 2 then
        return
    end
    local notices = NS.Internal.StartupNotices
    if InCombatLockdown() then
        Appearance.deferred = true
        return notices.Retry(RequestChoice, attempt)
    end
    if notices.ShouldDefer(CHOICE_POPUP) then
        return notices.Retry(RequestChoice, attempt)
    end
    local ids = { preference = preference }
    for index, provider in ipairs(available) do ids[index] = provider.id end
    ids[#ids + 1] = "awp"
    local choiceKey = preference .. ":" .. table.concat(ids, ",")
    if visible and offeredChoiceKey == choiceKey then return end
    if visible then NS.Internal.Dialogs.Hide(CHOICE_POPUP) end
    local text = missing and (ProviderLabel(preference)
            .. " is your selected UI style. While that addon is unavailable, AzerothWaypoint uses its own look. Which UI style would you like to use?"
            .. "\n\nEscape keeps your saved selection and uses AWP's look for this session.")
        or
        "Several supported UI styles are available. Which should AzerothWaypoint match?\n\nYou can change this in General > UI Style. Escape keeps AWP's original appearance for this session."
    local dialog = {
        text = text,
        button1 = available[1].label,
        button2 = available[2] and available[2].label or "Use AWP Style",
        button3 = #available == 2 and "Use AWP Style" or nil,
        OnAccept = function(_, data) SelectChoice(data, 1) end,
        OnCancel = function(_, data, reason) if reason == "clicked" then SelectChoice(data, 2) end end,
        OnAlt = function(_, data) SelectChoice(data, 3) end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = notices.PreferredIndex(),
    }
    if #available > 2 then
        dialog.button1, dialog.button2 = "Choose UI Style", "Use AWP Style"
        dialog.OnCancel = function(_, data, reason) if reason == "clicked" then SelectChoice(data, #data) end end
        dialog.OnAccept = function(_, data)
            NS.Internal.Menus.CreateContextMenu(UIParent, function(_, menu)
                menu:CreateTitle("AzerothWaypoint UI Style")
                for index, id in ipairs(data) do
                    local choice = index
                    menu:CreateButton(ProviderLabel(id), function() SelectChoice(data, choice) end)
                end
            end)
        end
    end
    StaticPopupDialogs[CHOICE_POPUP] = dialog
    if NS.Internal.Dialogs.Show(CHOICE_POPUP, nil, nil, ids) then
        choiceOffered, offeredChoiceKey = true, choiceKey
    else
        choiceOffered = false
        notices.Retry(RequestChoice, attempt)
    end
end

local function ScheduleMissingChoice()
    if missingChoicePending or choiceOffered and not NS.Internal.Dialogs.Visible(CHOICE_POPUP) then return end
    missingChoicePending = true
    -- Give login and late addon initialization a chance to finish first.
    C_Timer.After(1, function()
        missingChoicePending = false; RequestChoice()
    end)
end

function Appearance.GetProviders() return providerOrder end

function Appearance.Select(id, fromChoice)
    if id ~= "auto" and id ~= "awp" and not providers[id] then return false end
    NS.GetDB().appearanceProvider = id
    if not fromChoice and NS.Internal.Dialogs.Visible(CHOICE_POPUP) then NS.Internal.Dialogs.Hide(CHOICE_POPUP) end
    if id ~= "auto" then
        SyncSelection(id)
    else
        choiceOffered = false
    end
    RefreshOptions()
    Appearance.RequestRefresh()
    return true
end

-- ============================================================
-- Deferred refresh and provider access
-- ============================================================

local function FlushProviderRefresh()
    refreshPending = false
    if InCombatLockdown and InCombatLockdown() then
        Appearance.deferred = true; return
    end
    local preference = Appearance.GetPreference()
    if loggedIn then availableChoices, readyProviders, unavailableReasons = AvailableProviders() end
    if preference == "auto" then
        local available = availableChoices
        automaticID = #available == 1 and available[1].id or "awp"
        if SyncSelection(automaticID) then RefreshOptions() end
        if loggedIn and #available > 1 then
            RequestChoice()
        elseif StaticPopup_Hide then
            NS.Internal.Dialogs.Hide(CHOICE_POPUP)
        end
    elseif SyncSelection(Appearance.GetSelectedID()) then
        RefreshOptions()
    end
    local selectedID = Appearance.GetSelectedID()
    local selected = readyProviders[selectedID] and providers[selectedID] or nil
    effectiveID = selected and selectedID or "awp"
    fallbackReason = nil
    if providers[selectedID] and not selected then
        fallbackReason = SelectedAddonAbsent() and (ProviderLabel(selectedID) .. " is not loaded or is disabled.")
            or unavailableReasons[selectedID]
            or (ProviderLabel(selectedID) .. " appearance is not ready, check its integration settings.")
        if loggedIn and #availableChoices > 0 and SelectedAddonAbsent() then ScheduleMissingChoice() end
    end
    if StaticPopup_Visible and NS.Internal.Dialogs.Visible(CHOICE_POPUP) and preference ~= "auto" and not SelectedAddonAbsent() then
        NS.Internal.Dialogs.Hide(CHOICE_POPUP)
    end
    local previous = Appearance.provider
    if previous and previous ~= selected then previous.Apply(false) end
    Appearance.provider = selected
    if selected then selected.Apply(true) end
    if previous and not selected then Appearance.Refresh() end
    if selected and selected.lastError then effectiveID, fallbackReason = "awp", selected.lastError end
    if Appearance.FlushDeferredVisuals then Appearance.FlushDeferredVisuals() end
    Appearance.RunRefreshCallbacks("afterRefresh")
end

function Appearance.RequestRefresh(provider)
    if provider and Appearance.GetPreference() ~= "auto"
        and provider ~= Appearance.provider and Appearance.GetSelectedID() ~= provider.id
        and (Appearance.GetPreference() == "awp" or effectiveID ~= "awp") then
        return
    end
    if refreshPending then
        if provider then provider.counters.coalesced = provider.counters.coalesced + 1 end
        return
    end
    refreshPending = true
    C_Timer.After(0, FlushProviderRefresh)
end

local function Delegate(method, ...)
    local provider = Appearance.provider
    if provider then return provider[method](...) end
end

function Appearance.IsEnabled(...) return Delegate("IsEnabled", ...) or false end

function Appearance.GetRGB(...) return Delegate("GetRGB", ...) end

function Appearance.GetFont(...) return Delegate("GetFont", ...) end

local function SharedFontMedia()
    return LibStub and LibStub("LibSharedMedia-3.0", true)
end

local stockViewerFonts = {
    { value = "stock:standard", text = "Game standard",    font = "STANDARD_TEXT_FONT" },
    { value = "stock:unit",     text = "Game unit names",  font = "UNIT_NAME_FONT" },
    { value = "stock:damage",   text = "Game damage text", font = "DAMAGE_TEXT_FONT" },
}

function Appearance.GetViewerFontChoices()
    local choices = { { value = "default", text = "Default font" } }
    for _, choice in ipairs(stockViewerFonts) do choices[#choices + 1] = choice end
    local media = SharedFontMedia()
    local names = media and media.List and media:List("font")
    for _, name in ipairs(names or {}) do
        if name ~= "default" then choices[#choices + 1] = { value = name, text = name } end
    end
    return choices
end

function Appearance.GetViewerFontFile(name)
    for _, choice in ipairs(stockViewerFonts) do
        if name == choice.value then return rawget(_G, choice.font) end
    end
    local media = name ~= "default" and SharedFontMedia()
    return media and media.Fetch and media:Fetch("font", name, true) or nil
end

function Appearance.GetProgressWidth(...) return Delegate("GetProgressWidth", ...) end

function Appearance.GetAPI(...) return Delegate("GetAPI", ...) end

function Appearance.StyleOptionHighlight(...) return Delegate("StyleOptionHighlight", ...) end

function Appearance.GetProviderChoices()
    local choices = { { value = "auto", text = "Automatic (match available UI)" }, { value = "awp", text = "AWP" } }
    for _, provider in ipairs(providerOrder) do
        local ok, api = pcall(provider.GetAPI)
        if ok and api or Appearance.GetPreference() == provider.id then
            choices[#choices + 1] = {
                value = provider.id,
                text = provider.label ..
                    (ok and api and "" or " (unavailable)")
            }
        end
    end
    return choices
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
local appearanceAddons = { DaylightUI = true, EllesmereUI = true, EllesmereUIBlizzardSkin = true, ElvUI = true, GW2_UI = true }
events:SetScript("OnEvent", function(_, event, addon)
    if event == "PLAYER_LOGIN" then
        loggedIn = true; Appearance.RequestRefresh()
    elseif event == "ADDON_LOADED" then
        if loggedIn and appearanceAddons[addon] then Appearance.RequestRefresh() end
    elseif Appearance.deferred then
        Appearance.deferred = nil; Appearance.RequestRefresh()
    end
end)

-- ============================================================
-- Surface ownership and font restoration
-- ============================================================

-- Explicitly registered AWP surfaces only. No discovery walk through foreign UI.
function Appearance.Tag(frame, surface) if frame then frame._awpAppearanceSurface = surface end end

function Appearance.FindSurface(frame)
    while frame do
        if frame._awpAppearanceSurface then return frame._awpAppearanceSurface end
        frame = frame.GetParent and frame:GetParent()
    end
end

local function FindModule(frame)
    while frame do
        if frame._awpGuideProvider and type(frame.usedBlocks) == "table" then return frame end
        frame = frame.GetParent and frame:GetParent()
    end
end

local EMPTY_FONT = {}
local viewerDefaultSizes = {}
for _, definition in ipairs(NS.Constants and NS.Constants.GUIDE_VIEWER_TEXT_SIZES or {}) do
    viewerDefaultSizes[definition.role] = definition.default
end
local viewerShadowFonts, viewerShadowFontCount = {}, 0
local function ViewerShadowFont(alpha, x, y)
    if not CreateFont then return end
    local byAlpha = viewerShadowFonts[alpha]
    local byX = byAlpha and byAlpha[x]
    local font = byX and byX[y]
    if not font then
        if not byAlpha then
            byAlpha = {}; viewerShadowFonts[alpha] = byAlpha
        end
        if not byX then
            byX = {}; byAlpha[x] = byX
        end
        viewerShadowFontCount = viewerShadowFontCount + 1
        font = CreateFont("AWPViewerShadowFont" .. viewerShadowFontCount)
        byX[y] = font
        font:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
        font:SetShadowColor(0, 0, 0, alpha)
        font:SetShadowOffset(x, y)
    end
    return font
end

local function FontChanged(text, record, file, size, flags)
    return file ~= record.appliedFile or size ~= record.appliedSize or flags ~= record.appliedFlags
        or record.appliedObject ~= nil and text:GetFontObject() ~= record.appliedObject
end

local function CaptureFont(text, record, file, size, flags)
    record.file, record.size, record.flags = file, size, flags
    if record.owner and text.GetFontObject then
        local current = text:GetFontObject()
        if not record.appliedObject or current ~= record.appliedObject then record.fontObject = current end
    end
    if text.GetShadowColor then record.sr, record.sg, record.sb, record.sa = text:GetShadowColor() end
    if text.GetShadowOffset then record.sx, record.sy = text:GetShadowOffset() end
end

local function RestoreFont(text, record)
    if not record.fontApplied then return end
    local r, g, b, a
    if text.GetTextColor then r, g, b, a = text:GetTextColor() end
    -- Viewer shadow templates are applied only to owned FontStrings.
    if record.appliedObject and record.fontObject and text:GetFontObject() == record.appliedObject then
        text:SetFontObject(record.fontObject)
    end
    record.appliedObject = nil
    if record.file then text:SetFont(record.file, record.size, record.flags) end
    if record.sr and text.SetShadowColor then text:SetShadowColor(record.sr, record.sg, record.sb, record.sa) end
    if record.sx and text.SetShadowOffset then text:SetShadowOffset(record.sx, record.sy) end
    if r and text.SetTextColor then text:SetTextColor(r, g, b, a) end
    record.fontApplied = nil
end

function Appearance.ApplyText(text, record)
    local beforeFile, beforeSize, beforeFlags = text:GetFont()
    if record.owner and FindModule(text) ~= record.owner then
        if record.fontApplied and not FontChanged(text, record, beforeFile, beforeSize, beforeFlags) then
            RestoreFont(text, record)
        end
        Appearance.texts[text] = nil
        local index = Appearance.moduleTexts[record.owner]
        if index then index[text] = nil end
        return
    end
    local provider = Appearance.provider
    if record.fontApplied and FontChanged(text, record, beforeFile, beforeSize, beforeFlags) then
        -- The owning renderer applied a new baseline (for example KT restyling).
        record.fontApplied = nil
        if record.appliedObject and text:GetFontObject() ~= record.appliedObject then record.appliedObject = nil end
    end
    if not record.fontApplied then CaptureFont(text, record, beforeFile, beforeSize, beforeFlags) end
    local sizeRole = record.kind == "toolbar" and "heading" or record.kind
    local font = provider and provider.GetFont(record.surface, sizeRole)
    local viewerKey = record.surface and record.surface:match("^guide%.(.+)$")
    local viewerSize = record.owner and viewerKey and viewerDefaultSizes[sizeRole]
    local common = NS.Internal.GuideTrackerViewer
    local styles = record.owner and viewerKey and common and common.HeaderStyle
    if styles and styles.ResolveFont then
        local matchNative
        font, matchNative = styles.ResolveFont(record.owner, record.kind, font)
        if matchNative and record.size and record.size >= 6 then
            font, viewerSize = nil, nil
        end
    end
    local custom = styles and styles.GetCustomFont and styles.GetCustomFont(record.owner)
    local override = record.owner and viewerKey and NS.GetGuideTrackerViewerTextSize
        and NS.GetGuideTrackerViewerTextSize(viewerKey, record.kind)
    local fileName, currentSize, flags = beforeFile, beforeSize, beforeFlags
    if (font and font.active or override or viewerSize) and record.size then
        font = font or EMPTY_FONT
        local size = font.customSizes and font.sizes[sizeRole] or font.size
        -- Custom hosts reuse Blizzard's templates. Their inherited line font
        -- can be muted globally even while this Viewer still needs its text.
        if viewerSize and (not size or size < 6) then size = viewerSize end
        size = override or math.max(6, (size or record.size) * (font.scale or 1))
        local file = sizeRole == "heading" and font.headingFile or font.file
        local outline = custom and custom.flags or font.flags
        local shadow = custom and custom.sa ~= nil and custom or font
        local shadowFont
        if record.fontObject and shadow.viewerShadow and text.SetFontObject and type(shadow.sa) == "number" then
            shadowFont = record.shadowSource == shadow and record.shadowObject
                or ViewerShadowFont(shadow.sa, shadow.sx or 0, shadow.sy or 0)
            record.shadowSource, record.shadowObject = shadow, shadowFont
        end
        if record.appliedObject ~= shadowFont then
            if text:GetFontObject() == record.appliedObject or shadowFont then
                local r, g, b, a = text:GetTextColor()
                text:SetFontObject(shadowFont or record.fontObject)
                text:SetTextColor(r, g, b, a)
                fileName, currentSize, flags = text:GetFont()
            end
            record.appliedObject = shadowFont
        end
        file = custom and custom.file or file or record.file or STANDARD_TEXT_FONT
        outline = outline or record.flags
        if fileName ~= file or currentSize ~= size or flags ~= outline then
            text:SetFont(file, size, outline)
            fileName, currentSize, flags = text:GetFont()
        end
        local sr, sg, sb, sa = shadow.sr, shadow.sg, shadow.sb, shadow.sa
        local sx, sy = shadow.sx, shadow.sy
        if not sr then sr, sg, sb, sa = record.sr, record.sg, record.sb, record.sa end
        if not sx then sx, sy = record.sx, record.sy end
        if sr and text.GetShadowColor and text.SetShadowColor then
            local r, g, b, a = text:GetShadowColor()
            if r ~= sr or g ~= sg or b ~= sb or a ~= sa then text:SetShadowColor(sr, sg, sb, sa) end
        end
        if sx and text.GetShadowOffset and text.SetShadowOffset then
            local x, y = text:GetShadowOffset()
            if x ~= sx or y ~= sy then text:SetShadowOffset(sx, sy) end
        end
        record.appliedFile, record.appliedSize, record.appliedFlags = fileName, currentSize, flags
        record.fontApplied = true
    elseif record.fontApplied then
        RestoreFont(text, record)
        fileName, currentSize, flags = text:GetFont()
    end
    if record.role and text.SetTextColor then
        local r, g, b
        if provider then r, g, b = provider.GetRGB(record.surface, record.role, record.colorFacet) end
        if r then
            if text.GetTextColor then
                local cr, cg, cb, ca = text:GetTextColor()
                if not record.colorApplied or cr ~= record.appliedR or cg ~= record.appliedG or cb ~= record.appliedB then
                    record.r, record.g, record.b, record.a = cr, cg, cb, ca
                end
            end
            text:SetTextColor(r, g, b, record.a or 1)
            record.appliedR, record.appliedG, record.appliedB = r, g, b
            record.colorApplied = true
        elseif record.colorApplied then
            text:SetTextColor(record.r, record.g, record.b, record.a)
            record.colorApplied = nil
        end
    end
    return fileName ~= beforeFile or currentSize ~= beforeSize or flags ~= beforeFlags
end

function Appearance.RefreshModuleText(module)
    local index = Appearance.moduleTexts[module]
    if not index then return end
    for text, record in pairs(index) do Appearance.ApplyText(text, record) end
end

function Appearance.Text(text, surface, role, colorFacet, kind)
    if not text or not text.GetFont then return end
    local record = Appearance.texts[text]
    surface = surface or record and record.surface or Appearance.FindSurface(text)
    if not surface then return end
    if not record then
        record = {}
        Appearance.texts[text] = record
    end
    record.surface, record.role, record.colorFacet = surface, role, colorFacet or "colors"
    record.kind = kind or ((role == "TITLE" or role == "ACCENT") and "heading"
        or role == "LABEL" and "tip" or role == "VALUE" and "progress" or "body")
    local module = FindModule(text)
    if module then
        if record.owner and record.owner ~= module then
            local previous = Appearance.moduleTexts[record.owner]
            if previous then previous[text] = nil end
        end
        local index = Appearance.moduleTexts[module]
        if not index then
            index = setmetatable({}, { __mode = "k" }); Appearance.moduleTexts[module] = index
        end
        record.owner, index[text] = module, record
    end
    return Appearance.ApplyText(text, record)
end

-- Native/KT pools can hand a freed AWP row to another module. Restore its
-- appearance before leaving our update, and stop tracking that pooled object.
function Appearance.PruneModule(module)
    local index = Appearance.moduleTexts[module]
    if not index then return end
    for text, record in pairs(index) do
        local parent = text.GetParent and text:GetParent()
        local line = parent and parent.parentBlock and parent
        local block = parent and (parent.parentBlock or parent.parentModule and parent.id and parent)
        local unused = FindModule(text) ~= module
        if block then
            local used = module.usedBlocks and module.usedBlocks[block.template]
            unused = unused or not used or used[block.id] ~= block
            if line then unused = unused or not block.usedLines or block.usedLines[line.objectiveKey] ~= line end
        end
        if unused then
            if record.fontApplied and not FontChanged(text, record, text:GetFont()) then RestoreFont(text, record) end
            if record.colorApplied and text.SetTextColor then text:SetTextColor(record.r, record.g, record.b, record.a) end
            Appearance.texts[text], index[text] = nil, nil
        end
    end
end

function Appearance.Restore()
    for text, record in pairs(Appearance.texts) do
        RestoreFont(text, record)
        if record.colorApplied then
            text:SetTextColor(record.r, record.g, record.b, record.a)
            record.colorApplied = nil
        end
    end
    if Appearance.RestoreVisuals then Appearance.RestoreVisuals() end
end

function Appearance.Refresh()
    for text, record in pairs(Appearance.texts) do Appearance.ApplyText(text, record) end
    if Appearance.RefreshVisuals then Appearance.RefreshVisuals() end
end
