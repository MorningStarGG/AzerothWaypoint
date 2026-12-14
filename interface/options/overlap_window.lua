-- ============================================================
-- AWP Navigation Compatibility
-- ============================================================
--
-- The window owns tentative choices until Apply. Each native setting and
-- option keeps its own widget so refreshes cannot redirect controller focus.

local I = AzerothWaypointNS.Internal
local Review, FW = I.OverlapReview, I.Interface.Framework
local window
local sections = { "Needs attention", "Previously reviewed", "No overlap", "Unavailable" }
local instructions = "Choose the settings you want to change, then select Apply. Closing discards your selections."
local choiceLayout = { minWidth = 216, minHeight = 24, maxColumns = 2 }
local footerLayout = { minWidth = 110, minHeight = 24, align = "RIGHT" }
-- Reserve the checkmark's space on both sides so selecting a choice keeps its caption centered.
local choiceButtonOptions = { labelInsetLeft = 23, labelInsetRight = 23 }

local function Button(parent, caption, click, options)
    local button = FW.CreatePanelButton(parent, options)
    button:SetDisplayText(caption)
    button:SetScript("OnClick", click)
    return button
end

local function Label(parent, role)
    local label = parent:CreateFontString(nil, "OVERLAY",
        role == "TITLE" and "GameFontNormal" or "GameFontHighlightSmall")
    label:SetJustifyH("LEFT")
    label:SetJustifyV("TOP")
    I.Appearance.Text(label, nil, role, "shell")
    return label
end

local function Anchor(frame, relative, x, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", relative, "TOPLEFT", x, -y)
end

local function RefreshSelection(f)
    local count = 0
    for _, row in ipairs(f.rows) do
        if row.choice then count = count + 1 end
    end
    local enabled = count > 0
    if f.apply:IsEnabled() ~= enabled then
        f.apply:SetEnabled(enabled)
        if I.Controller then I.Controller.Request(f) end
    end
end

local function MakeRow(parent)
    local view, content = FW.CreateInsetCard(parent)
    view.content, view.options, view.buttons = content, {}, {}
    view.title, view.status, view.detail = Label(content, "TITLE"), Label(content, "LABEL"), Label(content, "TEXT")
    return view
end

local function SettingText(row)
    local detail = row.source.detail
    if row.unavailable == "disabled" then return "Addon disabled for this character", detail end
    if row.unavailable == "unloaded" then return "Addon enabled but not loaded", detail end
    if row.unavailable == "unreadable" then
        return "Setting unavailable",
            detail .. " The addon is loaded, but AWP can't read its setting."
    end
    local state = row.enabled and "On" or "Off"
    if row.source.onLabel then state = row.enabled and row.source.onLabel or row.source.offLabel end
    if row.enabled and row.pause then state = row.pause end
    if row.source.overlay then
        detail = detail ..
            (row.overlay and " AWP world overlay is on" or " AWP world overlay is off") .. " in your AWP profile."
    end
    if row.source.reload then
        if row.running ~= nil and row.running ~= row.enabled then state = state .. " (reload pending)" end
        detail = detail .. " Changes to this setting take effect after a reload."
    end
    return state, detail
end

local function LayoutRow(view, width, y)
    view:SetWidth(width)
    Anchor(view, window.content, 0, y)
    local inner = math.max(1, width - 24)
    local statusW = math.min(math.ceil(view.status:GetUnboundedStringWidth()) + 1, math.floor(inner * 0.4))
    Anchor(view.title, view.content, 12, 10)
    Anchor(view.status, view.content, 12 + inner - statusW, 10)
    view.status:SetJustifyH("RIGHT")
    local header = math.max(FW.MeasureParagraph(view.title, inner - statusW - 10),
        FW.MeasureParagraph(view.status, statusW))
    local top = 16 + header
    Anchor(view.detail, view.content, 12, top)
    top = top + FW.MeasureParagraph(view.detail, inner)
    if #view.buttons > 0 then
        top = top + 8
        top = top + FW.LayoutPanelButtons(view.buttons, view.detail, inner, view.detail:GetHeight() + 8, choiceLayout)
    end
    view:SetHeight(top + 12)
    return view:GetHeight()
end

local function GroupOf(row)
    if not row.owner then return 4 end
    if row.active then return row.reviewed and 2 or 1 end
    return 3
end

-- Reflow uses the rows already read. Changing a font, expanding a section or
-- resizing the screen must never reread another addon's settings.
local function Layout(f)
    if not f.rows then return end
    local width = math.max(1, math.min(640, UIParent:GetWidth() - 16))
    local inner = math.max(1, width - 52)
    f:SetWidth(width)
    f.content:SetWidth(inner)
    local y = 0
    for i, group in ipairs(f.groups) do
        group:SetShown(group.count > 0)
        if group.count > 0 then
            Anchor(group, f.content, 0, y)
            local text = sections[i] .. " (" .. group.count .. ")"
            if i ~= 1 then text = (group.expanded and "− " or "+ ") .. text end
            if group.label:GetText() ~= text then
                if i == 1 then group.label:SetText(text) else group:SetDisplayText(text) end
            end
            group:SetWidth(inner)
            group:SetHeight(FW.MeasureParagraph(group.label, inner - 18, 16) + 10)
            y = y + group:GetHeight() + 6
            for _, row in ipairs(f.rows) do
                if GroupOf(row) == i then
                    local view = f.views[row.source.id]
                    view:SetShown(group.expanded)
                    if group.expanded then y = y + LayoutRow(view, inner, y) + 7 end
                end
            end
        end
    end
    f.content:SetHeight(math.max(1, y))
    local footerH = FW.LayoutPanelButtons(f.footerButtons, f.footerAnchor, width - 36, 0, footerLayout) + 20
    f.shell.footerFrame:SetHeight(footerH)
    local fixed = f.shell.titleFrame:GetHeight() + footerH + FW.MeasureParagraph(f.info, width - 32)
        + 36 + (f._awpControllerHintHeight or 0)
    local height = math.min(fixed + y, UIParent:GetHeight() - 16, 540)
    f:SetHeight(height)
    f.scroll:SetVerticalScroll(math.min(f.scroll:GetVerticalScroll(), math.max(0, y - math.max(1, height - fixed))))
end

local function Select(button)
    local view = button.view
    local row = view.row
    if not row then return end
    local previous = row.choice
    if previous then view.options[previous].check:Hide() end
    row.choice = previous ~= button.key and button.key or nil
    button.check:SetShown(row.choice ~= nil)
    if window.message then
        window.message = nil
        window.info:SetText(instructions)
        Layout(window)
    end
    RefreshSelection(window)
end

local function ConfigureRow(view, row)
    view.row = row
    view.title:SetText(row.source.title)
    local state, detail = SettingText(row)
    view.status:SetText(state)
    view.detail:SetText(detail)
    for _, button in ipairs(view.buttons) do button.available = false end
    wipe(view.buttons)
    for _, option in ipairs(row.choices) do
        local button = view.options[option.key]
        if not button then
            button = Button(view.content, "", Select, choiceButtonOptions)
            button.key, button.view = option.key, view
            button.check = button:CreateTexture(nil, "OVERLAY")
            button.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            button.check:SetSize(16, 16)
            button.check:SetPoint("LEFT", 4, 0)
            view.options[option.key] = button
        end
        if button.label:GetText() ~= option.label then button:SetDisplayText(option.label) end
        button.check:SetShown(row.choice == option.key)
        button.available = true
        view.buttons[#view.buttons + 1] = button
    end
    for _, button in pairs(view.options) do button:SetShown(button.available) end
end

local function Apply()
    local f = window
    local applied, problem, reload = Review.Apply(f.rows)
    if problem then
        f.message = problem
        Review.Open("refresh")
        f.info:SetText(problem)
        Layout(f)
    end
    if reload then
        if problem then AzerothWaypointNS.Msg(problem) end
        f:Hide()
        I.Interface.options.ShowReloadRecommendedPopup(reload)
    elseif applied and not problem then
        f:Hide()
    end
end

local function Build()
    local f = CreateFrame("Frame", "AWPAddonOverlapReview", UIParent)
    f:Hide()
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetPoint("CENTER")
    f:EnableMouse(true)
    f.shell = FW.CreatePanelShell(f,
        { title = "AWP " .. Review.label, surface = "windows.options", onClose = function() f:Hide() end })
    f.info = Label(f.shell.bodyFrame, "TEXT")
    Anchor(f.info, f.shell.bodyFrame, 14, 10)
    f.scroll = CreateFrame("ScrollFrame", nil, f.shell.bodyFrame, "UIPanelScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", f.info, "BOTTOMLEFT", 0, -12)
    f.scroll:SetPoint("BOTTOMRIGHT", -34, 4)
    FW.StyleScrollBar(f.scroll)
    f.content = CreateFrame("Frame", nil, f.scroll)
    f.content:SetHeight(1)
    f.scroll:SetScrollChild(f.content)
    f.views, f.groups = {}, {}
    for i = 1, #sections do
        local group
        if i == 1 then
            group = CreateFrame("Frame", nil, f.content)
            group.label = Label(group, "TITLE")
            Anchor(group.label, group, 4, 5)
        else
            group = Button(f.content, "", function(self)
                self.expanded = not self.expanded
                Layout(f)
                if I.Controller then I.Controller.Request(f) end
            end, { justifyH = "LEFT" })
        end
        f.groups[i] = group
    end
    f.footerAnchor = CreateFrame("Frame", nil, f.shell.footerFrame)
    f.footerAnchor:SetSize(1, 1)
    Anchor(f.footerAnchor, f.shell.footerFrame, 16, 10)
    f.apply = Button(f.shell.footerFrame, "Apply", Apply)
    f.close = Button(f.shell.footerFrame, "Close", function() f:Hide() end)
    f.footerButtons = { f.apply, f.close }
    I.Appearance.RegisterReflow(f, Layout)
    f:SetScript("OnEvent", Layout)
    f:HookScript("OnShow", function()
        f:RegisterEvent("DISPLAY_SIZE_CHANGED")
        f:RegisterEvent("UI_SCALE_CHANGED")
    end)
    f:HookScript("OnHide", function()
        f:UnregisterEvent("DISPLAY_SIZE_CHANGED")
        f:UnregisterEvent("UI_SCALE_CHANGED")
        f.rows, f.origin, f.message = nil, nil, nil
        for _, view in pairs(f.views) do view.row = nil end
        I.StartupNotices.ReviewClosed()
        Review.Wake()
    end)
    tinsert(UISpecialFrames, f:GetName())
    return f
end

function Review.OpenRows() return window and window.rows end

function Review.IsOpen() return window and window:IsShown() end

function Review.ShowWindow(rows, origin)
    if not window then window = Build() end
    local f = window
    local previous = f.rows
    if previous then
        local changed = #previous ~= #rows
        for index, row in ipairs(rows) do
            if row ~= previous[index] then
                changed = true; break
            end
        end
        if not changed then return end
    else
        f.origin = origin
        f.close:SetDisplayText(origin == "startup" and "Remind me later" or "Close")
        for i, group in ipairs(f.groups) do group.expanded = i == 1 end
        f.scroll:SetVerticalScroll(0)
    end
    f.rows = rows
    f.info:SetText(f.message or (#rows == 0 and "No supported overlapping features found."
        or instructions))
    for _, group in ipairs(f.groups) do group.count = 0 end
    local present = {}
    for _, row in ipairs(rows) do
        local group = f.groups[GroupOf(row)]
        group.count = group.count + 1
        local id = row.source.id
        local view = f.views[id] or MakeRow(f.content)
        f.views[id], present[id] = view, true
        if view.row ~= row then ConfigureRow(view, row) end
    end
    for id, view in pairs(f.views) do
        if not present[id] then
            view.row = nil; view:Hide()
        end
    end
    Layout(f)
    RefreshSelection(f)
    f:Show()
    if I.Controller then I.Controller.Request(f) end
end
