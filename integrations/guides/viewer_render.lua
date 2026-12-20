-- ============================================================
-- Guide Viewer row layout
-- ============================================================
--
-- Lays out guide rows, action decorations and tips and resets bindings when a
-- pooled row is reused.

local NS = _G.AzerothWaypointNS

NS.Internal = NS.Internal or {}
NS.Internal.GuideTrackerViewer = NS.Internal.GuideTrackerViewer or {}

local Common = NS.Internal.GuideTrackerViewer
local Host = Common.Host
local Styles = Common.Styles
local Render = {}
Common.Render = Render

-- Decorations take their vertical slot from a tracker block, but share the
-- header's horizontal bounds. Quest-row indentation remains owned by the host.
function Render.AnchorModuleDecoration(frame, module, block)
    local bounds = module.Header
    if frame._awpBlock == block and frame._awpDecorationBounds == bounds then return end
    frame._awpPositioning = true
    frame:ClearAllPoints()
    frame:SetPoint("TOP", block, "TOP", 0, 0)
    frame:SetPoint("LEFT", bounds, "LEFT", 0, 0)
    frame:SetPoint("RIGHT", bounds, "RIGHT", 0, 0)
    frame._awpBlock, frame._awpDecorationBounds = block, bounds
    frame._awpPositioning = nil
end

function Render.ReleaseModuleDecoration(frame)
    frame._awpPositioning = true
    frame:ClearAllPoints()
    frame._awpBlock, frame._awpDecorationBounds = nil, nil
    frame._awpPositioning = nil
end

local function AccessibleTooltip()
    local tooltip = _G.GameTooltip
    if tooltip and not tooltip:IsForbidden() then return tooltip end
end

local function HasTips(tips)
    return type(tips) == "table" and #tips > 0
end

local shownTipAnchor

-- Compose on hover. An inline note belongs to its own goal, a grouped
-- note is only visible in this tooltip and still needs to be included.
local sections = {
    { "warning", "Warnings" }, { "tip", "Tips and notes" }, { "availability", "Availability" },
    { "detail",  "Details" }, { "reason", "Why this step?" }, { "followup", "Leads to" },
}

local function TooltipNotes(title, row, details, tips, facts)
    if not HasTips(details) and not HasTips(tips) and not facts then return end
    local seen, groups = {}, {}
    local count = 0
    local function Include(text, right)
        local plain = NS.Internal.GuidePresentation.NormalizeText(text)
        local key = plain and plain:lower()
        if key and right and text ~= TIME_REMAINING then key = key .. "\031" .. right end
        if not key or seen[key] then return false end
        seen[key] = true
        return true
    end
    Include(title)
    if row then
        Include(row.text)
        for _, tip in ipairs(row.inlineTips or {}) do Include(tip.text) end
    end
    local function Collect(lines, genericDetails)
        for _, tip in ipairs(lines or {}) do
            if (genericDetails == nil or (tip.purpose == "detail") == genericDetails) and Include(tip.text, tip.right) then
                local purpose = tip.purpose or "tip"
                if purpose == "instruction" then purpose = "detail" end
                local group = groups[purpose]
                if not group then
                    group = {}
                    groups[purpose], count = group, count + 1
                end
                group[#group + 1] = tip
            end
        end
    end
    if HasTips(tips) and HasTips(details) then
        -- A provider may repeat an authored note in its full description, or
        -- provide the meaning of a plain tip (for example, a recommendation reason).
        Collect(details, false)
        Collect(tips)
        Collect(details, true)
    else
        Collect(HasTips(tips) and tips or details)
    end
    if facts then Collect(facts) end
    return count > 0 and groups or nil, count
end

local function ShowTooltip(tooltip, anchor, title, tips, details, method, id, append, row)
    local native = method and type(tooltip[method]) == "function"
    local questLink = native and method == "SetHyperlink" and (id:match("^quest:") or id:find("|Hquest:", 1, true))
    local facts = row and Common.QuestDetails and Common.QuestDetails.TooltipFacts(anchor, row, questLink)
    local notes, count = TooltipNotes(title, row, details, tips, facts)
    if not native and not notes and not append then
        if shownTipAnchor == anchor then
            shownTipAnchor = nil
            if tooltip:IsOwned(anchor) then tooltip:Hide() end
        end
        return
    end
    tooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    if native then tooltip[method](tooltip, id) else tooltip:SetText(title or "Guide notes", 1, 0.82, 0.2) end
    if append then append(tooltip, row) end
    if notes then
        local provider = not native and Styles.GetProviderKey(anchor)
        local spaced = native or append
        for _, section in ipairs(sections) do
            local purpose = section[1]
            local group = notes[purpose]
            if group then
                if spaced then tooltip:AddLine(" ") end
                spaced = true
                if count > 1 or purpose == "reason" or purpose == "availability" or purpose == "warning"
                    or purpose == "followup" then
                    local label = purpose == "reason" and row and row.reasonLabel
                        or purpose == "followup" and group[1].heading or section[2]
                    tooltip:AddLine(label, 1, 0.82, 0.2)
                end
                for _, tip in ipairs(group) do
                    local r, g, b = 1, 1, 1
                    if not native then
                        r, g, b = Styles.StatusToRGB(tip.status, tip.kind, tip.goal or tip.action, provider,
                            tip.colorRole)
                    end
                    if tip.right then
                        tooltip:AddDoubleLine(tip.text, tip.right, r, g, b, r, g, b)
                    else
                        tooltip:AddLine(tip.text, r, g, b, true)
                    end
                end
            end
        end
    end
    shownTipAnchor = anchor
    tooltip:Show()
end

function Render.ShowTipGroupTooltip(anchor, title, tips)
    if not HasTips(tips) then return end
    local tooltip = AccessibleTooltip()
    if tooltip then ShowTooltip(tooltip, anchor, title, tips) end
end

local tooltipSetters = { item = "SetItemByID", spell = "SetSpellByID" }
local function OnTipEnter(line)
    local tooltip = AccessibleTooltip()
    if not tooltip then return end
    local resolve = line._awpResolveTips
    local row = line._awpTipRow
    local details, append, link
    if resolve then details, append, link = resolve(row) elseif row then details = row.hoverTips end
    local method, id = tooltipSetters[line._awpTipKind], line._awpTipID
    if type(link) == "string" and link ~= "" then method, id = "SetHyperlink", link end
    ShowTooltip(tooltip, line, line._awpTipTitle, line._awpTips, details, method, id, append, row)
end

local function OnTipLeave(line)
    if shownTipAnchor == line then shownTipAnchor = nil end
    local tooltip = AccessibleTooltip()
    if tooltip and tooltip:IsOwned(line) then tooltip:Hide() end
end

function Render.WireTipTooltip(line, title, tips, kind, id, resolve, row)
    if not line or type(line.SetScript) ~= "function" then return end
    resolve = resolve or row and row.resolveHover
    local typed = type(id) == "number" and id > 0 and tooltipSetters[kind] ~= nil
    line._awpTipKind, line._awpTipID = typed and kind or nil, typed and id or nil
    local extra = row and HasTips(row.hoverTips)
    local quest = Common.QuestDetails and Common.QuestDetails.HasTooltipQuest(line, row)
    line._awpResolveTips, line._awpTipRow = resolve, (resolve or extra or quest or HasTips(tips)) and row or nil
    if typed or HasTips(tips) or resolve or extra or quest then
        -- Recycled objective lines start with mouse input disabled. A
        -- tooltip-only row needs hover without capturing the host's clicks.
        if line.EnableMouseMotion then line:EnableMouseMotion(true) end
        line._awpTipTitle, line._awpTips = title or quest and row.text, tips
        line:SetScript("OnEnter", OnTipEnter)
        line:SetScript("OnLeave", OnTipLeave)
    else
        line._awpTipTitle, line._awpTips = nil, nil
        line:SetScript("OnEnter", nil)
        line:SetScript("OnLeave", nil)
    end
end

-- A task-wide note belongs to the block's own heading. Hosts can collapse
-- that heading or omit its mouse target, keep a readable details row then.
local function SectionEnter(button)
    if button._awpSectionTips then Render.ShowTipGroupTooltip(button, button._awpSectionTitle, button._awpSectionTips) end
end

-- Tracker hosts differ in whether controller focus synthesizes mouse hover.
-- Use the same tooltip once per focus change and release only our own owner.
local focusedTipAnchor
function Render.FocusTooltip(anchor)
    if focusedTipAnchor and focusedTipAnchor ~= anchor and shownTipAnchor == focusedTipAnchor then
        OnTipLeave(focusedTipAnchor)
    end
    focusedTipAnchor = nil
    if not anchor or not (anchor._awpSectionTips or anchor._awpTipKind or anchor._awpTipRow or anchor._awpTips) then return end
    focusedTipAnchor = anchor
    local tooltip = AccessibleTooltip()
    if not tooltip or shownTipAnchor == anchor and tooltip:IsOwned(anchor) then return end
    if anchor._awpSectionTips then SectionEnter(anchor) else OnTipEnter(anchor) end
end

function Render.ClearSectionTips(block)
    local button = block.HeaderButton
    if button and button._awpSectionTips then
        if shownTipAnchor == button then OnTipLeave(button) end
        button._awpSectionTitle, button._awpSectionTips = nil, nil
    end
end

function Render.SectionRows(block, rows, settings, title)
    local visible, tips = NS.Internal.GuidePresentation.ViewerRows(rows, settings)
    if not tips then return visible end
    local button = block.HeaderButton
    if button and button.HookScript and not block._awpHiddenGuideTitle and title and title ~= "" then
        button._awpSectionTitle, button._awpSectionTips = title, tips
        if not button._awpSectionHooks then
            button:HookScript("OnEnter", SectionEnter)
            button:HookScript("OnLeave", function(self) if shownTipAnchor == self then OnTipLeave(self) end end)
            button._awpSectionHooks = true
        end
        return visible
    end
    local result = {}
    for i, row in ipairs(visible) do result[i] = row end
    result[#result + 1] = {
        text = "Step details",
        tooltipTitle = title,
        tips = tips,
        kind = "tip",
        hideActions = true,
        guidanceOnly = true,
        status = "passive"
    }
    return result, visible
end

-- ============================================================
-- Row styling and bindings
-- ============================================================

function Render.ApplyLineColor(line, status, kind, action)
    local text = line and (line.Text or line.text or line)
    if type(text) ~= "table" or type(text.SetTextColor) ~= "function" then return end
    local style = Styles.GetTrackerColorStyle(status, kind, action, Styles.GetProviderKey(line), line._awpColorRole)
    pcall(text.SetTextColor, text, style.r, style.g, style.b)
    text.colorStyle = style
end

function Render.ForceFullHeightWrap(line, block, text, reflowRole, fullHeight)
    if not (Host.IsKTLoaded() or reflowRole) or not line or not line.Text then return end
    local fontString = line.Text
    local oldHeight = type(line.GetHeight) == "function" and line:GetHeight() or 0
    if fullHeight ~= false and type(fontString.SetWordWrap) == "function" then fontString:SetWordWrap(true) end
    if type(fontString.SetMaxLines) == "function" then fontString:SetMaxLines(fullHeight == false and 2 or 0) end
    if type(fontString.SetHeight) == "function" then fontString:SetHeight(0) end
    fontString:SetText(text or "")
    local height = type(fontString.GetStringHeight) == "function" and fontString:GetStringHeight() or 0
    if type(height) ~= "number" or height <= 0 then return end
    height = math.ceil(height)
    if type(line.SetHeight) == "function" then line:SetHeight(height) end
    if type(block.height) == "number" then block.height = block.height + height - oldHeight end
end

-- Only scripts installed on AWP-rendered rows are ours to reset. Native host
-- scripts on a freshly acquired line remain untouched.
function Render.ResetLineBindings(line)
    if not line then return end
    if Common.QuestDetails then Common.QuestDetails.Clear(line) end
    if Common.GuideActions then Common.GuideActions.ReleaseRow(line) end
    if line._awpGuideBindings then
        if shownTipAnchor == line then OnTipLeave(line) end
        if type(line.SetScript) == "function" then
            line:SetScript("OnMouseUp", nil)
            line:SetScript("OnEnter", nil)
            line:SetScript("OnLeave", nil)
        end
        if type(line.EnableMouse) == "function" then line:EnableMouse(false) end
    end
    line._awpGuideBindings = true
    line._awpMoreMenu = nil
    line._awpTipKind, line._awpTipID = nil, nil
    line._awpTipTitle, line._awpTips = nil, nil
    line._awpResolveTips, line._awpTipRow = nil, nil
    Common.Controls.SetStepCheckbox(line, line.Text, nil)
end

function Render.AddObjective(block, lineIndex, row)
    if type(block) ~= "table" or type(block.AddObjective) ~= "function" then return nil end
    local actions = Common.GuideActions
    if actions and type(block.GetExistingLine) == "function" then
        actions.ReleaseRow(block:GetExistingLine(lineIndex))
    end
    row = type(row) == "table" and row or {}
    local decorative = row.role == "heading" or row.role == "support"
    local colorRole = row.colorRole or (row.role == "heading" and "heading" or nil)
    local showActions = actions and not row.hideActions
    local fullHeight = row.fullHeight == true or row.useFullHeight == true
    local key = Styles.GetProviderKey(block)
    local owner = row.objectiveKey or row.ownerStepIndex or row.stepIndex or block._awpOwnerStepIndex
    local firstWithoutTitle = block._awpHiddenGuideTitle and not block._awpFirstLine
    local strip = showActions and actions.LayoutLeadingStepStrip(block, key, row.actionStepOwner or owner)
    if strip and firstWithoutTitle then
        strip:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
        block.height = math.max(0, (block.height or 0) - (block.parentModule.lineSpacing or 4))
    end
    local style = Styles.GetTrackerColorStyle(row.status or "incomplete", row.kind or "goal", row.action, key, colorRole)
    local ok, line = pcall(block.AddObjective, block, lineIndex, row.text or "", nil,
        fullHeight, nil, style)
    if not ok then return nil end
    local reflowRole = line and (row.role ~= nil or line._awpDisplayRole ~= nil)
    Render.ResetLineBindings(line)
    if line and firstWithoutTitle then
        block._awpFirstLine = line
        if not strip then
            line:SetPoint("TOPLEFT", block, "TOPLEFT", 0, 0)
            block.height = math.max(0, (block.height or 0) - (block.parentModule.lineSpacing or 4))
        end
    end
    local fontChanged
    if line then
        line._awpDisplayRole = row.role
        line._awpColorRole = colorRole
        -- A decorative line owns layout space, never the step's checkbox or
        -- goal actions. Hidden guide titles still anchor those to a real row.
        if block._awpHiddenGuideTitle and not block._awpFirstObjective and not decorative then
            block._awpFirstObjective, block._awpFirstObjectiveHasCheckbox = line, row.checkbox ~= nil
            local check = block._awpCheck
            if check and check._awpBinding then Common.Controls.SetStepCheckbox(block, line, check._awpBinding) end
        end
        line._awpGuideProvider = key
        if Common.QuestDetails and not decorative then Common.QuestDetails.BindRow(line, block, row, key) end
        if NS.Internal.Appearance and line._awpGuideProvider then
            fontChanged = NS.Internal.Appearance.Text(line.Text, "guide." .. line._awpGuideProvider, nil, nil,
                row.role == "heading" and "heading" or row.kind == "tip" and "tip" or "body")
        end
    end
    -- Heading fonts can differ in height. Measure after applying the role,
    -- including when a pooled heading becomes a normal objective again.
    if fullHeight or reflowRole or fontChanged then
        Render.ForceFullHeightWrap(line, block, row.text, reflowRole or fontChanged, fullHeight)
    end
    if line and showActions and not decorative and (row.kind == "goal" or row.kind == nil) then
        actions.BindRow(line, key, owner, block.parentModule, block, row.actionStepOwner)
    end
    local pad = NS.Internal.Controller
    if line and pad and pad.BindGuideRow then pad.BindGuideRow(line, key, owner, row.actionStepOwner, decorative) end
    Render.ApplyLineColor(line, row.status or "incomplete", row.kind or "goal", row.action)
    if line then
        Common.Controls.SetStepCheckbox(line, line.Text, not decorative and row.checkbox or nil)
        if line.Dash then
            if row.checkbox or decorative then line.Dash:Hide() else line.Dash:Show() end
        end
    end
    return line
end

function Render.EnsureBlockHeight(block, minimum)
    block.height = math.max(block.height or 0, block._awpHiddenGuideTitle and 1 or minimum)
end
