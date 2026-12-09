-- ============================================================
-- Zygor tracker rows
-- ============================================================
--
-- Builds the Zygor goal rows for each tracker block and chooses a title for
-- sticky steps.

local NS = _G.AzerothWaypointNS
if not NS.IsZygorLoaded() then return end

---@diagnostic disable: need-check-nil, undefined-field

NS.Internal = NS.Internal or {}
NS.Internal.ZygorTrackerViewer = NS.Internal.ZygorTrackerViewer or {}

local Shared = NS.Internal.ZygorTrackerViewer
local Util = Shared.TrackerUtil
local Rows = {}
Shared.TrackerRows = Rows

local CommonPresentation = NS.Internal.GuidePresentation
local details = NS.Internal.GuideTrackerViewer.QuestDetails
if details then
    details.RegisterSource("zygor", function()
        local z = Shared.GetZygor and Shared.GetZygor()
        return z and z.CurrentGuide, z and z.CurrentStepNum
    end)
end
local guideRevisions = setmetatable({}, { __mode = "k" })
local nextRevision = 0
function Rows.GetGuideRevision(guide)
    if not guide then return end
    if not guideRevisions[guide] then
        nextRevision = nextRevision + 1; guideRevisions[guide] = nextRevision
    end
    return guideRevisions[guide]
end

local function ProfessionTooltip(goal)
    local action = goal.action
    if action == "create" and goal.spellid then return "spell", goal.spellid end
    if action == "firstcraft" then return "spell", goal.itemid end
    if action == "learn" then return "spell", goal.recipeid end
    if action == "craft" or action == "create" then return "item", goal.itemid end
    if action == "collect" or action == "get" or action == "buy" then
        if not goal.targets or #goal.targets == 1 then return "item", goal.targetid end
    end
end

-- Zygor's goal-type tooltip and waypoint are both local to the hovered
-- goal. Read them on hover so map lookups and progress reads stay off layout.
local function HasGoalPoint(goal)
    local map, x, y = goal.map, goal.x, goal.y
    return type(map) == "number" and type(x) == "number" and type(y) == "number"
        and not (issecretvalue and (issecretvalue(map) or issecretvalue(x) or issecretvalue(y)))
        and map > 0 and x >= 0 and x <= 1 and y >= 0 and y <= 1
end

local function HasGoalTooltip(z, goal)
    local definition = z and z.GOALTYPES and z.GOALTYPES[goal.action]
    return type(goal.GetTooltip) == "function" and definition and
        (definition.gettooltip or goal.blizztooltip and goal.achieveid)
end

local function GoalHover(row)
    local goal, z = row.hoverGoal, Shared.GetZygor()
    local tips = {}
    if row.hoverTips then
        for _, tip in ipairs(row.hoverTips) do tips[#tips + 1] = tip end
    end
    local link
    if HasGoalTooltip(z, goal) then
        local ok, text, hyperlink = pcall(goal.GetTooltip, goal)
        if ok then
            if type(text) == "string" and text ~= "" then
                tips[#tips + 1] = { text = text, kind = "tip", status = "passive", purpose = "detail" }
            end
            link = hyperlink
        end
    end
    if HasGoalPoint(goal) then
        local zone = z and z.GetMapNameByID and z.GetMapNameByID(goal.map)
        local coords = string.format("%.1f, %.1f", goal.x * 100, goal.y * 100)
        local location = zone and zone ~= "nil" and (zone .. "  " .. coords) or coords
        tips[#tips + 1] = { text = "Location", right = location, kind = "tip", status = "passive", purpose = "detail" }
    end
    return tips, nil, link
end

local function Interaction(step, goal)
    local action = goal.action
    local label
    if action == "create" and goal.spellid then
        local name = goal.spell or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(goal.spellid))
        label = name and ("Craft " .. name) or "Craft Recipe"
    elseif (action == "craft" or action == "firstcraft") and goal.skill then
        label = "Open Profession"
    elseif action == "openskill" and goal.tradeskill then
        label = "Open Profession"
    elseif action ~= "confirm" and action ~= "loadguide" then
        return
    end
    local z = Shared.GetZygor and Shared.GetZygor()
    local guide = z and z.CurrentGuide
    if not guide then return end
    local goals, index = step.goals, goal.num
    if not goals then return end
    if goals[index] ~= goal then
        index = nil
        for i, candidate in ipairs(goals) do
            if candidate == goal then
                index = i; break
            end
        end
    end
    if not index then return end
    return {
        provider = "zygor",
        action = action,
        guide = guide.title,
        revision = Rows.GetGuideRevision(guide),
        step = Util.GetStepNum(step),
        goal = index,
        label = label,
        recipe = goal.spellid or goal.itemid,
        skill = goal.tradeskill or goal.skill,
        parentSkill = goal.skillparent,
        quantity = goal.count,
        rank = goal.skilllevel,
        target = goal.loadguide,
        targetStep = goal.loadguidestep
    }
end

-- ============================================================
-- Renderable Zygor row model + sticky-step title handling
-- ============================================================

local function BuildDockedGoalRows(step)
    local groupedRows = {}
    local currentRow
    local z = Shared.GetZygor()
    local tipsBelow = z and z.db and z.db.profile and z.db.profile.tooltipsbelow

    -- Tracker Viewer owns row colors. Strip Zygor's inline color markup here
    -- before AddObjective/SetTextColor apply AWP's tracker color rules.
    Shared.IterateRenderableGoalLines(step, function(goal, text, status, kind)
        if kind == "tip" then
            if currentRow then
                currentRow.tips = currentRow.tips or {}
                currentRow.tips[#currentRow.tips + 1] = {
                    text = text,
                    status = status,
                    kind = kind,
                    goal = goal,
                    useFullHeight = true,
                }
            else
                groupedRows[#groupedRows + 1] = {
                    text = text,
                    sectionGuidance = "tip",
                    status = status,
                    kind = kind,
                    goal = goal,
                    useFullHeight = true,
                }
            end
            return
        end

        local questID = goal.questid or (type(goal.quest) == "table" and (goal.quest.id or goal.quest.questid) or nil)
        if issecretvalue and issecretvalue(questID) then questID = nil end
        local tooltipKind, tooltipID = ProfessionTooltip(goal)
        if not tooltipID and type(goal.itemid) == "number" and not (issecretvalue and issecretvalue(goal.itemid))
            and goal.itemid > 0 then
            tooltipKind, tooltipID = "item", goal.itemid
        end
        -- GetText already supplies totals on many steps. For cap and
        -- craft-to-rank goals, use the profession record Zygor evaluates.
        if (goal.action == "skillmax" or goal.action == "create" and not goal.count) and goal.skilllevel and goal.skill then
            local skill = z.Professions and z.Professions:GetSkill(goal.skill)
            if skill and not skill.placeholder then
                local field = goal.action == "skillmax" and "max" or "level"
                text = CommonPresentation.WithProgress(text, skill[field], goal.skilllevel)
            end
        end
        currentRow = {
            text = text,
            status = status,
            kind = kind,
            goal = goal,
            questID = tonumber(questID),
            tooltipKind = tooltipKind,
            tooltipID = tooltipID,
            confirmGoal = Util.IsConfirmGoal(goal) and goal or nil,
            interaction = Interaction(step, goal),
            useFullHeight = true,
            tips = {},
        }
        local tip = CommonPresentation.NormalizeText(goal.tooltip)
        if tip and not CommonPresentation.SameText(tip, text) then
            local note = { text = tip, kind = "tip", status = status, useFullHeight = true }
            if tipsBelow then currentRow.tips[1] = note else currentRow.hoverTips = { note } end
        end
        if HasGoalPoint(goal) or HasGoalTooltip(z, goal) then
            currentRow.hoverGoal, currentRow.resolveHover = goal, GoalHover
        end
        groupedRows[#groupedRows + 1] = currentRow
    end, true)

    return CommonPresentation.GroupTipRows(groupedRows)
end

local function BuildDockedGoalRowsWithStickyContext(Z, step, activeStickies)
    if type(step) ~= "table" or not step.is_sticky or type(Z) ~= "table" or type(activeStickies) ~= "table" then
        return BuildDockedGoalRows(step)
    end

    local previousStickies = Z.CurrentStickies
    Z.CurrentStickies = activeStickies
    local ok, rows = pcall(BuildDockedGoalRows, step)
    Z.CurrentStickies = previousStickies

    if ok and type(rows) == "table" then return rows end
    if type(NS.Log) == "function" then
        NS.Log("Zygor sticky tracker row render failed", tostring(rows))
    end
    return {}
end

local function NormalizeStickyTitle(text)
    text = Util.TrimText(text)
    if not text then return nil end
    text = text:gsub("|T.-|t", "")
    text = text:gsub("^%-+%s*", "")
    while text:match("^Sticky:%s*") do
        text = text:gsub("^Sticky:%s*", "")
    end
    text = text:gsub("%s*%(%d+%s+tips?%)$", "")
    text = text:gsub("%s*%(details%)$", "")
    text = text:gsub("_", " ")
    text = text:gsub("%s+", " "):match("^%s*(.-)%s*$")
    return text ~= "" and text:lower() or nil
end

local function CleanStickyTitleForDisplay(text)
    text = Util.TrimText(text)
    if not text then return nil end
    text = text:gsub("|T.-|t", "")
    text = text:gsub("^%-+%s*", "")
    while text:match("^Sticky:%s*") do
        text = text:gsub("^Sticky:%s*", "")
    end
    text = text:gsub("_", " ")
    text = text:gsub("%s+", " "):match("^%s*(.-)%s*$")
    return text ~= "" and text or nil
end

local function IsExplicitStickyTitle(text)
    text = Util.TrimText(text)
    if not text then return false end
    text = text:gsub("|T.-|t", "")
    text = text:gsub("^%-+%s*", "")
    return text:match("^Sticky:%s*") ~= nil
end

local function GetStickyStepHeaderText(step, rows)
    local rowTitle
    if type(rows) == "table" then
        for _, row in ipairs(rows) do
            rowTitle = Util.TrimText(row and row.text)
            if rowTitle then break end
        end
    end

    local title
    if IsExplicitStickyTitle(rowTitle) then
        title = rowTitle
    else
        title = Util.CallStepString(step, "GetTitle")
            or Util.CallStepString(step, "GetWayTitle")
            or Util.TrimText(step and step.title)
        local label = Util.TrimText(step and step.label)

        -- Zygor can expose the implementation label as the title for sticky
        -- steps. Prefer the first rendered row when the title looks like an
        -- internal label, but keep human-readable labels.
        if not title or title:find("_", 1, true) then
            title = rowTitle or title
        end
        title = title or label or rowTitle
    end

    title = CleanStickyTitleForDisplay(title)
    if not title then
        local stepNum = Util.GetStepNum(step)
        title = stepNum and ("Step " .. tostring(stepNum)) or "Step"
    end

    return "Sticky: " .. title
end

local function PromoteStickyHeaderRow(rows, headerText)
    if type(rows) ~= "table" then return rows end

    local headerKey = NormalizeStickyTitle(headerText)
    if not headerKey then return rows end

    local promoted = false
    local filtered = {}
    for _, row in ipairs(rows) do
        local rowKey = NormalizeStickyTitle(row and (row.tooltipTitle or row.text))
        if not promoted and (rowKey == headerKey or IsExplicitStickyTitle(row and row.text)) then
            promoted = true
            if row.tips or row.hoverTips or row.resolveHover or row.tooltipID then
                local proxy = CommonPresentation.PromoteHeaderRow({ row }, row.tooltipTitle or row.text)
                if proxy[1] then filtered[#filtered + 1] = proxy[1] end
            end
        else
            filtered[#filtered + 1] = row
        end
    end

    return promoted and filtered or rows
end

Rows.BuildDockedGoalRows = BuildDockedGoalRows
Rows.BuildDockedGoalRowsWithStickyContext = BuildDockedGoalRowsWithStickyContext
Rows.GetStickyStepHeaderText = GetStickyStepHeaderText
Rows.PromoteStickyHeaderRow = PromoteStickyHeaderRow
