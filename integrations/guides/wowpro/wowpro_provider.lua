-- ============================================================
-- WoW-Pro guide provider
-- ============================================================
--
-- Reads WoW-Pro's active guide and unchecked step and passes viewer commands
-- to its native guide controls.

local NS = _G.AzerothWaypointNS

local PROVIDER = "wowpro"
local Presentation = NS.Internal.WoWProPresentation
local R = NS.Internal.GuideSourceRuntime
local P = NS.Internal.GuidePresentation
local explicitOwner, pointState, publishingGuide, publishingIndex
local pointRevision, compilation = 0, 0
local playerSteps = {}
local waypointOwners = setmetatable({}, { __mode = "k" })

local function TrimText(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then
        return nil
    end
    return value
end

local function GetWoWPro()
    return rawget(_G, "WoWPro")
end

local function IsLoaded()
    return type(NS.IsWoWProLoaded) == "function" and NS.IsWoWProLoaded() or type(GetWoWPro()) == "table"
end

local function GetCurrentGuideID(WoWPro)
    local db = rawget(_G, "WoWProDB")
    local char = type(db) == "table" and db.char or nil
    local guideID = type(char) == "table" and char.currentguide or nil
    if type(guideID) == "string" and guideID ~= "" and type(WoWPro.Guides) == "table" and type(WoWPro.Guides[guideID]) == "table" then
        return guideID
    end
    return nil
end

local function IsGuideLoaded(WoWPro)
    return WoWPro and WoWPro.GuideLoaded ~= nil and WoWPro.GuideLoaded ~= false
end

local function GetVisibilityState()
    local WoWPro = GetWoWPro()
    if not IsLoaded() or type(WoWPro) ~= "table" or not GetCurrentGuideID(WoWPro) or not IsGuideLoaded(WoWPro) then
        return "absent"
    end
    local frame = WoWPro.MainFrame or WoWPro.GuideFrame
    if frame and type(frame.IsShown) == "function" then
        return frame:IsShown() and "visible" or "hidden"
    end
    return "visible"
end

local function GetCurrentStepIndex(WoWPro)
    return tonumber(WoWPro.ActiveStep)
end

local function SourceLine(w, index)
    return w.restrictionSource and w.restrictionSource[index] or index
end

local function StepIdentity(w, id, index)
    return id .. "\031" .. compilation .. "\031" .. index .. "\031" .. SourceLine(w, index)
end

local function StepFinished(id, index)
    local saved = rawget(_G, "WoWProCharDB")
    local progress = saved and saved.Guide and saved.Guide[id]
    return progress and (progress.completion and progress.completion[index]
        or progress.skipped and progress.skipped[index])
end

local function FlightEligible(w, id, index)
    return IsGuideLoaded(w) and w.GuideUpdated ~= false and w.action[index] == "F"
        and GetCurrentStepIndex(w) == index and (not w.ActiveStepIndex or w.ActiveStepIndex() == index)
        and not StepFinished(id, index)
end

local function ParseFirstCoordPair(coords)
    coords = TrimText(coords)
    if not coords or coords == "PLAYER" then
        return nil, nil
    end
    local first = coords:match("^%s*([^;]+)")
    if not first then
        return nil, nil
    end
    local sx = first:match("^%s*([^,|]+)")
    local sy = first:match(",%s*([^|]+)")
    local x = tonumber(sx)
    local y = tonumber(sy)
    if not x or not y or x < 0 or y < 0 or x > 100 or y > 100 then
        return nil, nil
    end
    return x / 100, y / 100
end

-- ============================================================
-- Step coordinates and target
-- ============================================================

local function ResolveStepMapID(WoWPro, guideID, stepIndex)
    local zone = type(WoWPro.zone) == "table" and WoWPro.zone[stepIndex] or nil
    zone = zone or (WoWPro.Guides and WoWPro.Guides[guideID] and WoWPro.Guides[guideID].zone)
    local mapID = nil
    if zone and type(WoWPro.ValidZone) == "function" then
        local ok, _, resolvedMapID = pcall(WoWPro.ValidZone, WoWPro, zone)
        if ok and type(resolvedMapID) == "number" and resolvedMapID > 0 then
            mapID = resolvedMapID
        end
    end
    if type(mapID) ~= "number" and type(WoWPro.GetZoneText) == "function" then
        local ok, _, resolvedMapID = pcall(WoWPro.GetZoneText)
        if ok and type(resolvedMapID) == "number" and resolvedMapID > 0 then
            mapID = resolvedMapID
        end
    end
    return mapID
end

local function GetPoints(w, guideID, index, mapID)
    local coords = w.map and w.map[index]
    local identity = StepIdentity(w, guideID, index)
    if pointState and pointState.identity == identity and pointState.coords == coords and pointState.mapID == mapID then
        return pointState
    end
    pointState = { identity = identity, coords = coords, mapID = mapID, points = {} }
    if type(coords) == "string" and not playerSteps[index] and coords ~= "PLAYER" then
        for pair in coords:gmatch("[^;]+") do
            local x, y = ParseFirstCoordPair(pair)
            if x and y then pointState.points[#pointState.points + 1] = { mapID = mapID, x = x, y = y } end
        end
    end
    return pointState
end

local function ExtractNativeTarget(WoWPro, guideID, stepIndex, presentation)
    if WoWPro.action[stepIndex] == "F" and not FlightEligible(WoWPro, guideID, stepIndex) then return nil, true end
    local coords = type(WoWPro.map) == "table" and WoWPro.map[stepIndex] or nil
    local x, y, mapID
    local zone = WoWPro.zone and WoWPro.zone[stepIndex]
    if coords == "PLAYER" or playerSteps[stepIndex] or type(zone) == "string" and zone:match(";player$") then
        return nil, true
    else
        x, y = ParseFirstCoordPair(coords)
        mapID = ResolveStepMapID(WoWPro, guideID, stepIndex)
    end
    local points = GetPoints(WoWPro, guideID, stepIndex, mapID)
    local selected = points.selected
    if not selected or selected.removed then
        selected = nil
        local best
        for _, point in ipairs(points.points) do
            if not point.removed then
                local distance = WoWPro.waypcomplete and WoWPro.waypcomplete[stepIndex] == 1
                    and NS.GetPlayerWaypointDistance and
                    R.Scalar(NS.GetPlayerWaypointDistance(point.mapID, point.x, point.y))
                if not selected or distance and (not best or distance < best) then selected, best = point, distance end
                if not (WoWPro.waypcomplete and WoWPro.waypcomplete[stepIndex] == 1) then break end
            end
        end
        points.selected = selected
    end
    if selected then
        x, y, mapID = selected.x, selected.y, selected.mapID
    elseif #points.points > 0 then
        return nil, true
    end
    if not x and WoWPro.QID and (WoWPro.action[stepIndex] == "C" or WoWPro.action[stepIndex] == "T") then
        local questID = presentation.primaryQuestID
        if questID and type(C_QuestLog) == "table" and C_QuestLog.GetNextWaypoint then
            local ok, m, px, py = pcall(C_QuestLog.GetNextWaypoint, questID)
            if ok then mapID, x, y = R.Scalar(m), R.Scalar(px), R.Scalar(py) end
        end
    end
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return nil, true
    end

    local rawTitle, questID = presentation.rawTitle, presentation.primaryQuestID
    local title = presentation.title or rawTitle or "WoWPro step"
    local handoff = presentation.handoffAction
    local kind = (questID or handoff) and "quest" or nil
    local target = {
        mapID = mapID,
        x = x,
        y = y,
        title = title,
        rawTitle = rawTitle or title,
        subtext = presentation.subtext,
        authoredFlight = WoWPro.action[stepIndex] == "F" or nil,
        source = "wowpro.step#" .. tostring(stepIndex),
        kind = "guide_goal",
        guideProvider = PROVIDER,
        guideStepIdentity = StepIdentity(WoWPro, guideID, stepIndex),
        semanticKind = kind,
        semanticQuestID = questID,
        iconHintKind = kind,
        iconHintQuestID = questID,
    }
    NS.Internal.GuidePresentation.SetDestinationContext(target, nil, nil, handoff, questID, title)
    if not kind then
        local common = NS.Internal.GuidePresentation
        local action = WoWPro.action[stepIndex]
        local spell = WoWPro.spell and WoWPro.spell[stepIndex]
        local prof = WoWPro.prof and WoWPro.prof[stepIndex]
        local line = type(prof) == "string" and prof:match("^[^;]+;(%d+)")
        if action == "=" and type(spell) == "string" then
            local subject, id = spell:match("^(.-);(%d+)$")
            local icon = common.TrainingSpellIcon(tonumber(id))
            -- WoWPro's SPELL tuple names the subject of the learning step.
            -- An arbitrary recipe is also learnable from books and vendors.
            if icon and (icon == common.ProfessionIcon(common.Profession(subject)) or icon == "npc_trainer_riding") then
                target.destinationServiceIcon = icon
            end
        elseif action == "=" and WoWPro.recipe then
            local recipe = tonumber(WoWPro.recipe[stepIndex])
            if recipe then
                target.destinationServiceIcon = common.KnownProfessionServiceIcon(
                    common.Profession(tonumber(line), recipe), target)
            end
        elseif action == "M" then
            local craft = WoWPro.craft and WoWPro.craft[stepIndex]
            local recipe = type(craft) == "string" and craft:match("^(%d+)")
            if recipe then
                target.destinationServiceIcon = common.KnownProfessionServiceIcon(
                    common.Profession(tonumber(line), tonumber(recipe)), target, true)
            end
        end
    end
    return target, false
end

local actionNames = {
    A = "accept",
    a = "accept",
    T = "turnin",
    t = "turnin",
    C = "complete",
    K = "kill",
    l = "collect",
    B = "buy",
    U = "use",
    R = "goto",
    P = "goto",
    b = "ferry",
    F = "fly",
    f = "fpath",
    H = "hearth",
    h = "home",
    N = "info"
}
local observation = R.CreateObservation()
local destinationFields = { "action", "QID", "step", "note", "target", "questtext", "sobjective", "map", "zone",
    "waypcomplete" }
local professionFields = { "prof", "craft", "mats", "item", "recipe", "spell", "note" }
local missingMaterialNames, materialRevision = {}, 0

local function ObserveProfessionRow(w, index)
    if not index then return end
    for _, field in ipairs(professionFields) do observation:Push(w[field] and w[field][index]) end
    local loot = w.lootitem and w.lootitem[index]
    local item = tonumber(w.item and w.item[index])
    if item and loot and loot[item] and w.C_Item_GetItemCount then
        observation:Push(w.C_Item_GetItemCount(item))
    end
end

-- ============================================================
-- Changes and snapshot reuse
-- ============================================================

local function Changed()
    local w = GetWoWPro()
    local guideID = w and GetCurrentGuideID(w)
    local saved = rawget(_G, "WoWProCharDB")
    local progress = saved and saved.Guide and saved.Guide[guideID]
    local profession = guideID and w.Guides[guideID].guidetype == "Profession"
    observation:Begin()
    observation:Push(guideID); observation:Push(w and w.GuideLoaded)
    observation:Push(w and w.GuideUpdated)
    observation:Push(w and w.ActiveStep); observation:Push(w and w.stepcount)
    observation:Push(w and w.UserCollapsed)
    observation:Push(w and w.GuideFrame and w.GuideFrame.IsVisible and w.GuideFrame:IsVisible())
    observation:Push(w and type(w.IsEnabled) == "function" and w:IsEnabled())
    observation:Push(pointRevision)
    if profession then observation:Push(materialRevision) end
    if explicitOwner and (not guideID or explicitOwner.identity ~= StepIdentity(w, guideID, explicitOwner.index)
            or StepFinished(guideID, explicitOwner.index)) then
        explicitOwner = nil
    end
    local owner = guideID and (explicitOwner and explicitOwner.index or w.ActiveStep)
    if guideID then
        observation:Push(SourceLine(w, w.ActiveStep))
        observation:Push(SourceLine(w, owner))
        if w.action and w.action[owner] == "F" then observation:Push(FlightEligible(w, guideID, owner)) end
        observation:Push(progress and progress.completion and progress.completion[owner])
        observation:Push(progress and progress.skipped and progress.skipped[owner])
        for _, key in ipairs(destinationFields) do
            observation:Push(w[key] and w[key][owner])
        end
        if profession then ObserveProfessionRow(w, owner) end
    end
    for _, row in ipairs(w and w.rows or {}) do
        observation:Push(row.index)
        observation:Push(SourceLine(w, row.index))
        observation:Push(w.QID and w.QID[row.index])
        observation:Push(w.questtext and w.questtext[row.index])
        if profession and row.index ~= owner and (not row.IsShown or row:IsShown()) then
            ObserveProfessionRow(w,
                row.index)
        end
        observation:Push(progress and progress.completion and progress.completion[row.index])
        observation:Push(progress and progress.skipped and progress.skipped[row.index])
        for _, field in ipairs({ "step", "note", "track" }) do
            observation:Push(row[field] and type(row[field].GetText) == "function" and row[field]:GetText())
        end
        observation:Push(row.check and row.check:GetChecked())
    end
    return observation:Finish()
end

local function Expand(w, text)
    if type(text) ~= "string" then return nil end
    if type(w.ExpandMarkup) == "function" then
        local ok, expanded = pcall(w.ExpandMarkup, text)
        if ok and type(expanded) == "string" then text = expanded end
    end
    return text:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
end

local function ProfessionRow(w, index, row)
    local action = w.action[index]
    local item = tonumber(w.item and w.item[index])
    local craft = w.craft and w.craft[index]
    if action == "M" and type(craft) == "string" then
        row.action, row.tooltipKind, row.tooltipID = "craft", "spell", tonumber(craft:match("^(%d+)"))
    elseif action == "=" then
        local spell = w.spell and w.spell[index]
        row.action, row.tooltipKind = "learn", "spell"
        row.tooltipID = tonumber(w.recipe and w.recipe[index]) or
            (type(spell) == "string" and tonumber(spell:match(";(%d+)$")) or nil)
    elseif item and (action == "l" or action == "B" or action == "U") then
        row.tooltipKind, row.tooltipID = "item", item
        local loot = w.lootitem and w.lootitem[index]
        if action == "l" and loot and loot[item] and w.C_Item_GetItemCount then
            row.text = P.WithProgress(row.text, w.C_Item_GetItemCount(item), loot[item])
        end
    end
end

-- WoW-Pro's profession module writes the detailed crafting note when it
-- paints a native row. A guide can publish the recipe before that happens.
local function CraftNote(w, index)
    if w.action[index] ~= "M" then return end
    local craft = w.craft and w.craft[index]
    local quantity = type(craft) == "string" and craft:match("^%d+%s+(%d+)$")
    if not quantity then return end
    local materials = {}
    for item, count in (w.mats and w.mats[index] or ""):gmatch("(%d+)%s+(%d+)") do
        local id = tonumber(item)
        local name = w.C_Item_GetItemInfo and w.C_Item_GetItemInfo(id)
        if not name and id then missingMaterialNames[id] = true end
        materials[#materials + 1] = ("%s × %s"):format(count, name or ("Item " .. item))
    end
    local text = "Craft up to " .. quantity
    if #materials > 0 then text = text .. "\nPer craft: " .. table.concat(materials, ", ") end
    return text
end

local waypointQuestID
local ObserveQuestFacts = R.CreateQuestFactObserver(function(push, id)
    local w = GetWoWPro()
    local entry = w.QuestLog and w.QuestLog[id]
    push(type(entry) == "table")
    if type(entry) == "table" then
        push(entry.complete)
        local lines = entry.leaderBoard
        push(lines and #lines)
        for index, text in ipairs(lines or {}) do
            push(text)
            push(entry.ocompleted and entry.ocompleted[index])
            push(entry.ncompleted and entry.ncompleted[index])
        end
    end
    if id == waypointQuestID and C_QuestLog and C_QuestLog.GetNextWaypoint then
        local map, x, y = C_QuestLog.GetNextWaypoint(id)
        push(map); push(x); push(y)
    end
end)

local function ReadSnapshot()
    waypointQuestID = nil
    for id in pairs(missingMaterialNames) do missingMaterialNames[id] = nil end
    local w = GetWoWPro()
    if not IsLoaded() or type(w) ~= "table" then return { state = "absent" } end
    local id, index = GetCurrentGuideID(w), GetCurrentStepIndex(w)
    if not id then return { state = "empty" } end
    local guide = w.Guides[id]
    local module = R.Call(w, "GetModule", guide.guidetype, true)
    local state = (type(w.IsEnabled) == "function" and not w:IsEnabled())
        or module and type(module.IsEnabled) == "function" and not module:IsEnabled() or w.UserCollapsed
        or w.GuideFrame and w.GuideFrame.IsVisible and not w.GuideFrame:IsVisible()
    local s = {
        id = id,
        runKey = compilation,
        sourceLine = SourceLine(w, index),
        controlsSig = tostring(SourceLine(w, index)),
        state = state and "paused" or (not IsGuideLoaded(w) or w.GuideUpdated == false) and "loading" or "ready",
        title = R.Call(w, "GetGuideName", id) or guide.name or guide.zone or id,
        current = index or 0,
        total = tonumber(w.stepcount) or 0,
        steps = {}
    }
    if s.state ~= "ready" or not index then return s end
    local saved = rawget(_G, "WoWProCharDB")
    local progress = saved and saved.Guide and saved.Guide[id] or {}
    local indices, seen = { index }, { [index] = true }
    for _, row in ipairs(w.rows or {}) do
        if row.index and not seen[row.index] and (not row.IsShown or row:IsShown()) then
            indices[#indices + 1] = row.index; seen[row.index] = true
        end
    end
    table.sort(indices)
    local main = { title = s.title, ownerStepIndex = index, rows = {} }
    s.steps[1] = main
    local owner = explicitOwner and explicitOwner.index or index
    local questFacts = {}
    s.questFactIDs = questFacts
    local function ObserveRowQuestIDs(i)
        for _, questID in ipairs(Presentation.CollectQuestIDs(w.QID and w.QID[i])) do questFacts[questID] = true end
    end
    if not seen[owner] then ObserveRowQuestIDs(owner) end
    local destination = Presentation.ResolveStep(w, owner, true, guide.guidetype)
    if (w.action[owner] == "C" or w.action[owner] == "T") and not ParseFirstCoordPair(w.map and w.map[owner]) then
        waypointQuestID = destination.primaryQuestID
    end
    s.handoffAction = destination.handoffAction
    s.handoffQuestIDs = s.handoffAction and destination.questIDs or nil
    local previousContact, previousIndex
    for _, i in ipairs(indices) do
        ObserveRowQuestIDs(i)
        local presentation = i == owner and destination or Presentation.ResolveStep(w, i, false, guide.guidetype)
        local status = progress.skipped and progress.skipped[i] and "skipped"
            or progress.completion and progress.completion[i] and "complete" or "incomplete"
        local note = Expand(w, w.note and w.note[i])
        local craftInstruction = guide.guidetype == "Profession" and (not note or note == "")
        if craftInstruction then note = CraftNote(w, i) end
        local action = actionNames[w.action[i]] or "goal"
        local title, contact = presentation.title, nil
        local name = presentation.handoffAction and w.target and R.PlainText(w.target[i])
        local first, rest
        if name and note then first, rest = note:gsub("\\n", "\n"):match("^([^\r\n]+)[\r\n]*(.*)$") end
        if name and P.IsQuestContactLine(first, action, name) then
            if P.SameText(title, first) then title = presentation.subtext end
            local x, y = ParseFirstCoordPair(w.map and w.map[i])
            local stop = x and y and (w.zone and w.zone[i] or guide.zone)
            contact = P.QuestContactHeading("Talk to " .. name, name, stop, x, y)
            note = rest
        end
        local rows = R.Rows(title, note, action, status, nil, craftInstruction and "instruction" or nil)
        for _, row in ipairs(rows) do
            row.ownerStepIndex, row.questID = i, presentation.primaryQuestID
            if row.kind == "goal" then
                row.questIDs = presentation.questIDs
                if guide.guidetype == "Profession" then ProfessionRow(w, i, row) end
            end
        end
        if w.sticky and w.sticky[i] == true and i ~= index then
            if contact then table.insert(rows, 1, contact) end
            previousContact, previousIndex = nil, nil
            s.steps[#s.steps + 1] = { title = presentation.title, ownerStepIndex = i, sticky = true, rows = rows }
        else
            if contact and (previousIndex ~= i - 1 or not P.SameQuestContact(previousContact, contact)) then
                main.rows[#main.rows + 1] = contact
            end
            previousContact, previousIndex = contact, i
            for _, row in ipairs(rows) do main.rows[#main.rows + 1] = row end
        end
    end
    s.target = ExtractNativeTarget(w, id, owner, destination)
    local fraction, display = R.Call(w, "GetGuideProgress", id)
    if type(display) == "string" then
        s.displayCurrent, s.displayTotal = tonumber(display:match("^(%d+)")), tonumber(display:match("/(%d+)$"))
    end
    fraction = R.Scalar(fraction)
    s.fraction = type(fraction) == "number" and fraction or nil
    return s
end

local API = R.Create({
    key = PROVIDER, read = ReadSnapshot, changed = Changed, questHandoffs = true, observeQuestFacts = ObserveQuestFacts
})
NS.Internal.WoWProProvider = API
API.GetRuntime = GetWoWPro
local function LiveSnapshot(w, s)
    return w and s.state == "ready" and IsGuideLoaded(w) and w.GuideUpdated ~= false
        and s.runKey == compilation and GetCurrentGuideID(w) == s.id and GetCurrentStepIndex(w) == s.current
        and s.sourceLine == SourceLine(w, s.current)
end

function API.GetStepIdentity(index)
    local w, s = GetWoWPro(), API.GetSnapshot()
    if index and LiveSnapshot(w, s) then return StepIdentity(w, s.id, index) end
end

local function LiveFlight(target)
    local w, s = GetWoWPro(), API.GetSnapshot()
    return target ~= nil and LiveSnapshot(w, s) and s.target ~= nil and
        s.target.guideStepIdentity == target.guideStepIdentity
        and target.guideStepIdentity == StepIdentity(w, s.id, s.current) and FlightEligible(w, s.id, s.current)
end

local function ExtractTarget()
    local s = API.GetSnapshot()
    if not LiveSnapshot(GetWoWPro(), s) or s.target and s.target.authoredFlight and not LiveFlight(s.target) then
        return nil, true
    end
    return s.target, s.state ~= "ready" or s.target == nil
end

function API.ObserveTomTom(event, uid)
    if type(uid) ~= "table" then return end
    for i = 1, 3 do if type(R.Scalar(uid[i])) ~= "number" then return end end
    local w = GetWoWPro()
    local id = w and GetCurrentGuideID(w)
    local index = publishingIndex or explicitOwner and explicitOwner.index or w and w.ActiveStep
    if not id or not index then return end
    local identity = StepIdentity(w, id, index)
    local owner = waypointOwners[uid]
    if owner and owner ~= identity then
        if event == "removed" then waypointOwners[uid] = nil end
        return
    end
    if event == "added" or event == "selected" then
        waypointOwners[uid] = identity
    elseif event == "removed" then
        waypointOwners[uid] = nil
    end
    local points = GetPoints(w, id, index, ResolveStepMapID(w, id, index))
    for _, point in ipairs(points.points) do
        if point.mapID == uid[1] and math.abs(point.x - uid[2]) < 0.00001 and math.abs(point.y - uid[3]) < 0.00001 then
            if event == "removed" then
                if not point.removed then
                    point.removed = true; pointRevision = pointRevision + 1
                end
                if points.selected == point then points.selected = nil end
            elseif event == "added" and publishingGuide == id and publishingIndex == index then
                if point.removed then
                    point.removed = nil; pointRevision = pointRevision + 1
                end
            elseif event == "selected" then
                if points.selected ~= point then
                    points.selected = point; pointRevision = pointRevision + 1
                end
            end
        end
    end
    API.Schedule("WoWProWaypoint" .. event)
end

local function MissingAcceptance(w, index)
    local kind = w.action[index]
    if (kind ~= "C" and kind ~= "T" and kind ~= "t") or not C_QuestLog then return end
    local raw = w.QID and w.QID[index]
    local ids = Presentation.CollectQuestIDs(raw)
    local missing = {}
    for _, id in ipairs(ids) do
        local ok, active = pcall(C_QuestLog.IsOnQuest, id)
        local checked, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
        if not ok or not checked then return end
        active, done = R.Scalar(active), R.Scalar(done)
        if active == false and done == false and not (w.QuestLog and w.QuestLog[id]) then
            missing[id] = true
        elseif type(raw) == "string" and raw:find("^", 1, true) then
            return
        end
    end
    if not next(missing) then return end
    local match
    for earlier = index - 1, 1, -1 do
        if w.action[earlier] == "A" or w.action[earlier] == "a" then
            for _, id in ipairs(Presentation.CollectQuestIDs(w.QID and w.QID[earlier])) do
                if missing[id] then
                    if match then return end
                    match = earlier
                    break
                end
            end
        end
    end
    return match
end

local function RequestSkip(s, list)
    API.pendingSkip = { guide = s.id, step = s.current, epoch = s.epoch, generation = s.generation, text = list }
    return false, "confirm_skip", list == "" and "No dependent steps remain." or list
end

function API.RunAction(action, expectedGuide, expectedStep, requested, expectedEpoch)
    local w, s = GetWoWPro(), API.GetSnapshot()
    if not w or not IsLoaded() then return false, "provider_unavailable" end
    if InCombatLockdown() then return false, "combat" end
    if action == "chooser" then
        if not w.GuideList or type(w.ToggleWindow) ~= "function" then return false, "chooser_unavailable" end
        w:ToggleWindow(1); return true
    end
    if action == "steps" then
        if not GetCurrentGuideID(w) or not IsGuideLoaded(w)
            or not w.CurrentGuideFrame or type(w.ToggleWindow) ~= "function" then
            return false, "guide_unavailable"
        end
        w:ToggleWindow(2); return true
    end
    if action == "settings" then
        if type(w.InterfaceOptionsFrame_OpenToCategory) ~= "function" then return false, "settings_unavailable" end
        w.InterfaceOptionsFrame_OpenToCategory("Options"); return true
    end
    if action == "menu" then
        if type(w.EasyMenu) ~= "function" or not w.DropdownMenu then return false end
        w.EasyMenu(w.DropdownMenu, nil, "cursor", 0, 0, "MENU"); return true
    end
    if s.state ~= "ready" then return false, "unavailable" end
    if not LiveSnapshot(w, s) or expectedGuide and not API.IsCurrent(expectedGuide, expectedStep, expectedEpoch) then
        return false, "The guide step changed. Open the controls again."
    end
    if action == "active" or action == "route" then return API.Activate("WoWProViewerAction") end
    local index = s.current
    if action == "waypoint" then
        if type(w.MapPoint) ~= "function" then return false, "waypoint_unavailable" end
        for rowIndex, row in ipairs(w.rows or {}) do
            if row.index == requested and (not row.IsShown or row:IsShown()) then
                w:MapPoint(rowIndex); return true, "Waypoint requested."
            end
        end
        return false, "stale_row"
    end
    if action == "reload" then
        w:LoadGuide(); API.Schedule("WoWProRecheck"); return true, "Progress recheck requested."
    end
    if action == "close" then
        if not SlashCmdList or type(SlashCmdList.WOWPRO) ~= "function" then return false end
        w:RemoveMapPoint(); SlashCmdList.WOWPRO("load-guide"); API.Schedule("WoWProClosed"); return true
    end
    if action == "previous" then
        requested = requested or MissingAcceptance(w, index)
        if not requested then return false, "choose_step", index - 1 end
        action = "goto"
    end
    if action == "goto" then
        if type(requested) ~= "number" or requested ~= math.floor(requested) or requested < 1 or requested >= index then
            return
                false, "invalid_step"
        end
        w.UnSkipStep(requested); API.Schedule("WoWProReopened"); return true,
            "Selected step reopened. Dependent steps may still be skipped."
    end
    if action == "skip" then
        API.pendingSkip = nil
        if w.action[index] == "D" then return false, "WoW-Pro cannot skip the final guide step." end
        local list = w.SkipStep(index, true)
        if type(list) == "string" and list ~= "" then return RequestSkip(s, list) end
        w.SkipStep(index, false)
    elseif action == "next" or action == "complete" then
        w.CompleteStep(index, "AWP manual completion", nil, "Manual")
    else
        return false, "unsupported_action"
    end
    API.Schedule("WoWProViewerAction"); return true, "Step update requested."
end

-- ============================================================
-- Guide controls and hooks
-- ============================================================

function API.ConfirmSkip(request)
    local w, s = GetWoWPro(), API.GetSnapshot()
    if InCombatLockdown() or not request or request ~= API.pendingSkip or not API.IsCurrent(request.guide, request.step, request.epoch)
        or request.generation ~= s.generation or not LiveSnapshot(w, s) or w.action[request.step] == "D" then
        return false, "The guide step changed. Open the controls again."
    end
    API.pendingSkip = nil
    local list = w.SkipStep(request.step, true)
    if not LiveSnapshot(w, s) then return false, "The guide step changed. Open the controls again." end
    if (list or "") ~= request.text then return RequestSkip(s, list or "") end
    w.SkipStep(request.step, false); API.Schedule("WoWProSkipConfirmed"); return true
end

local function GetActivationToken()
    local WoWPro = GetWoWPro()
    if type(WoWPro) ~= "table" then
        return nil
    end
    return table.concat({
        tostring(GetCurrentGuideID(WoWPro) or "-"),
        tostring(GetCurrentStepIndex(WoWPro) or "-"),
    }, "\031", 1, 2)
end

local function HookFrameVisibility(WoWPro, schedule)
    local frames = { WoWPro.MainFrame, WoWPro.GuideFrame }
    for index = 1, #frames do
        local frame = frames[index]
        if frame and type(frame.HookScript) == "function" and not frame._awpWoWProVisibilityHooked then
            frame:HookScript("OnShow", function() schedule("WoWProFrameOnShow") end)
            frame:HookScript("OnHide", function() schedule("WoWProFrameOnHide") end)
            frame._awpWoWProVisibilityHooked = true
        end
    end
end

local hooked = setmetatable({}, { __mode = "k" })
local messageOwner = {}
local pendingChoice, menuChoice

local function NavigationRevision()
    local search = NS.Internal.ServiceSearch
    return search and search.Revision and search.Revision()
end

local function CheckChoice(s)
    local choice = pendingChoice
    if not choice then return end
    local w = GetWoWPro()
    if w ~= choice.runtime or GetCurrentGuideID(w) ~= choice.id or NavigationRevision() ~= choice.revision
        or NS.GetActiveGuideProvider and NS.GetActiveGuideProvider() ~= choice.provider then
        pendingChoice = nil
    elseif LiveSnapshot(w, s) and s.id == choice.id then
        pendingChoice = nil
        API.Activate("WoWProNativeGuideChoice")
    end
end
API.Subscribe(CheckChoice)

local function SelectGuide(w, id)
    if w ~= GetWoWPro() or not id or GetCurrentGuideID(w) ~= id then return end
    pendingChoice = {
        runtime = w,
        id = id,
        revision = NavigationRevision(),
        provider = NS.GetActiveGuideProvider and NS.GetActiveGuideProvider()
    }
    CheckChoice(API.GetSnapshot())
    if pendingChoice then API.Schedule("WoWProGuideChoicePending") end
end

local function HookGuideList(WoWPro)
    local list = WoWPro.GuideList and WoWPro.GuideList.scrollBox
    if not list or type(list.SelectListItem) ~= "function" then return end
    local names = hooked[list] or {}; hooked[list] = names
    if names.SelectListItem then return end
    names.SelectListItem = true
    hooksecurefunc(list, "SelectListItem", function(self, index)
        if self ~= list or not WoWPro.GuideList or WoWPro.GuideList.scrollBox ~= list then return end
        local entry = self.guides and self.guides[index]
        if entry then SelectGuide(WoWPro, entry.GID) end
    end)
end

local function InstallHooks()
    local WoWPro = GetWoWPro()
    if type(WoWPro) ~= "table" then
        return
    end

    local function scheduleFor(reason)
        return function()
            API.Schedule(reason)
        end
    end
    local names = hooked[WoWPro] or {}; hooked[WoWPro] = names
    for _, name in ipairs({ "UpdateGuideReal", "RowUpdate", "CompleteStep", "AutoCompleteQuestUpdate" }) do
        if type(WoWPro[name]) == "function" and not names[name] then
            names[name] = true; hooksecurefunc(WoWPro, name, scheduleFor("WoWPro" .. name))
        end
    end
    if type(WoWPro.LoadGuide) == "function" and not names.LoadGuide then
        names.LoadGuide = true
        hooksecurefunc(WoWPro, "LoadGuide", function(self, id)
            if self ~= WoWPro or self ~= GetWoWPro() then return end
            pendingChoice = nil
            if menuChoice then menuChoice.id = id end
            API.Schedule("WoWProLoadGuide")
        end)
    end
    if type(WoWPro.RegisterMessage) == "function" and not names.messages then
        names.messages = true
        WoWPro.RegisterMessage(messageOwner, "WoWPro_PostLoadGuide", function()
            compilation = compilation + 1
            API.pendingSkip = nil
            playerSteps, explicitOwner, pointState = {}, nil, nil
            for index, coords in pairs(WoWPro.map or {}) do if coords == "PLAYER" then playerSteps[index] = true end end
            pointRevision = pointRevision + 1; API.Schedule("WoWProGuideCompiled")
        end)
        WoWPro.RegisterMessage(messageOwner, "WoWPro_PostUpdateGuide", function() API.Schedule("WoWProGuideUpdated") end)
    end
    if type(WoWPro.GuideTabFrame_RowOnClick) == "function" and not names.GuideTabFrame_RowOnClick then
        names.GuideTabFrame_RowOnClick = true
        hooksecurefunc(WoWPro, "GuideTabFrame_RowOnClick", function(row)
            if row then SelectGuide(WoWPro, row.GID) end
        end)
    end
    if type(WoWPro.CreateGuideList) == "function" and not names.CreateGuideList then
        names.CreateGuideList = true
        hooksecurefunc(WoWPro, "CreateGuideList", function() HookGuideList(WoWPro) end)
    end
    HookGuideList(WoWPro)
    if type(WoWPro.BuildGuideInMenuList) == "function" and not names.BuildGuideInMenuList then
        names.BuildGuideInMenuList = true
        hooksecurefunc(WoWPro, "BuildGuideInMenuList", function()
            local function copy(menu)
                local out = {}
                for index, entry in ipairs(menu or {}) do
                    local item = {}; out[index] = item
                    for key, value in pairs(entry) do item[key] = value end
                    if entry.menuList then item.menuList = copy(entry.menuList) end
                    if type(entry.func) == "function" then
                        local original = entry.func
                        item.func = function(...)
                            local previous, choice = menuChoice, {}
                            menuChoice = choice
                            local ok, result = pcall(original, ...)
                            menuChoice = previous
                            if not ok then error(result, 0) end
                            SelectGuide(WoWPro, choice.id)
                            return result
                        end
                    end
                end
                return out
            end
            WoWPro.GuideMenuList = copy(WoWPro.GuideMenuList)
        end)
    end
    if type(WoWPro.MapPoint) == "function" and not names.MapPoint then
        names.MapPoint = true
        local original = WoWPro.MapPoint
        -- Mapping is synchronous and non-yielding, the parser and loader are
        -- never wrapped. Scope publication ownership across its native calls.
        WoWPro.MapPoint = function(self, row, ...)
            local id = GetCurrentGuideID(self)
            local index = row and self.rows and self.rows[row] and self.rows[row].index or self.ActiveStep
            if self.map and self.map[index] == "PLAYER" then playerSteps[index] = true end
            if row and id and index then explicitOwner = { identity = StepIdentity(self, id, index), index = index } end
            if explicitOwner and (not id or explicitOwner.identity ~= StepIdentity(self, id, explicitOwner.index)
                    or not row and index ~= API.GetSnapshot().current) then
                explicitOwner = nil
            end
            local previousGuide, previousIndex = publishingGuide, publishingIndex
            publishingGuide, publishingIndex = id, index
            local ok, result = pcall(original, self, row, ...)
            publishingGuide, publishingIndex = previousGuide, previousIndex
            if not ok then error(result, 0) end
            if row then API.Activate("WoWProExplicitWaypoint") else API.Schedule("WoWProMapPoint") end
            return result
        end
    end
    HookFrameVisibility(WoWPro, function(reason) API.Schedule(reason) end)
end

-- ============================================================
-- Diagnostics and registration
-- ============================================================

local function FormatCoords(mapID, x, y)
    if type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return "nil"
    end
    return string.format("%s@%.4f,%.4f", tostring(mapID), x, y)
end

local function GetDebugLines(genericLines)
    local lines = {}
    local WoWPro = GetWoWPro()
    if type(WoWPro) ~= "table" then
        lines[#lines + 1] = "provider=wowpro loaded=false"
        return lines
    end

    local guideID = GetCurrentGuideID(WoWPro)
    local stepIndex = GetCurrentStepIndex(WoWPro)
    local coords = type(WoWPro.map) == "table" and stepIndex and WoWPro.map[stepIndex] or nil
    local parsedX, parsedY = ParseFirstCoordPair(coords)
    local mapID = guideID and stepIndex and ResolveStepMapID(WoWPro, guideID, stepIndex) or nil
    local presentation = type(Presentation) == "table"
        and type(Presentation.ResolveStep) == "function"
        and guideID and stepIndex
        and Presentation.ResolveStep(WoWPro, stepIndex, false, WoWPro.Guides[guideID].guidetype)
        or nil
    local okTarget, target, suppressed = pcall(ExtractTarget)
    if not okTarget then
        target = nil
        suppressed = true
    end

    lines[#lines + 1] = table.concat({
        "wowpro",
        "loaded=" .. tostring(IsLoaded()),
        "visibility=" .. tostring(GetVisibilityState()),
        "guide=" .. tostring(guideID or "-"),
        "guideLoaded=" .. tostring(IsGuideLoaded(WoWPro)),
        "activeStep=" .. tostring(WoWPro.ActiveStep or "-"),
        "step=" .. tostring(stepIndex or "-"),
        "zone=" .. tostring(type(WoWPro.zone) == "table" and stepIndex and WoWPro.zone[stepIndex] or "-"),
        "mapID=" .. tostring(mapID or "-"),
        "rawCoords=" .. tostring(coords or "-"),
        "parsed=" .. FormatCoords(mapID, parsedX, parsedY),
    }, " ")
    local saved = rawget(_G, "WoWProCharDB")
    local progress = saved and saved.Guide and saved.Guide[guideID]
    lines[#lines + 1] = table.concat({
        "wowproSelection",
        "explicitStep=" .. tostring(explicitOwner and explicitOwner.index or "-"),
        "inZone=" .. tostring(WoWPro.inzone and stepIndex and WoWPro.inzone[stepIndex] or "-"),
        "zone=" .. tostring(type(GetZoneText) == "function" and GetZoneText() or "-"),
        "subzone=" .. tostring(type(GetSubZoneText) == "function" and GetSubZoneText() or "-"),
        "completed=" .. tostring(progress and progress.completion and progress.completion[stepIndex] or false),
        "skipped=" .. tostring(progress and progress.skipped and progress.skipped[stepIndex] or false),
        "why=" .. tostring(WoWPro.why and stepIndex and WoWPro.why[stepIndex] or "-"),
    }, " ")

    if type(presentation) == "table" then
        lines[#lines + 1] = table.concat({
            "wowproPresentation",
            "action=" .. tostring(presentation.action or "-"),
            "rawStep=" .. tostring(presentation.rawStep or "-"),
            "note=" .. tostring(presentation.rawNote or "-"),
            "questtext=" .. tostring(presentation.rawQuestText or "-"),
            "questIDs=" ..
            tostring(type(presentation.questIDs) == "table" and table.concat(presentation.questIDs, ",") or "-"),
            "primaryQuestID=" .. tostring(presentation.primaryQuestID or "-"),
            "primaryQuestSource=" .. tostring(presentation.primaryQuestSource or "-"),
            "titleSource=" .. tostring(presentation.titleSource or "-"),
            "subtextSource=" .. tostring(presentation.subtextSource or "-"),
        }, " ")
    end

    if type(target) == "table" then
        lines[#lines + 1] = table.concat({
            "wowproTarget",
            "title=" .. tostring(target.title),
            "subtext=" .. tostring(target.subtext),
            "source=" .. tostring(target.source),
            "coords=" .. FormatCoords(target.mapID, target.x, target.y),
            "questID=" .. tostring(target.semanticQuestID),
        }, " ")
    else
        lines[#lines + 1] = "wowproTarget=nil suppressed=" .. tostring(suppressed)
    end

    if type(genericLines) == "table" then
        for index = 1, #genericLines do
            lines[#lines + 1] = genericLines[index]
        end
    end
    return lines
end

NS.RegisterGuideTargetProvider(PROVIDER, {
    structuredPresentation = true,
    label = "WoWPro",
    displayName = "WoWPro",
    icon = "Interface\\AddOns\\WoWPro\\Textures\\TriRing.tga",
    iconTint = { r = 0.8, g = 0.78, b = 0.95, a = 1 },
    iconSize = 16,
    isLoaded = IsLoaded,
    getVisibilityState = GetVisibilityState,
    getActivationToken = GetActivationToken,
    isFlightCurrent = LiveFlight,
    getFlightInstruction = function(target)
        local w, s = GetWoWPro(), API.GetSnapshot()
        if not LiveFlight(target) then return end
        local name = w.step[s.current]
        -- Only F is an authored flight. WoWPro also tries the title of a
        -- boat step at a taxi window, Booty Bay, for example, has both.
        -- The live ticket matcher resolves names against the current offers.
        if type(name) == "string" and name ~= "" then return w.Guides[s.id], nil, name end
    end,
    extractTarget = ExtractTarget,
    getDebugLines = GetDebugLines,
    installHooks = InstallHooks,
})

NS.RegisterExternalWaypointSource(PROVIDER, {
    displayName = "WoWPro",
    aliases = { "WoWPro", "WoW-Pro" },
    stackMatches = { "interface\\addons\\wowpro\\", "wowpro\\" },
    guideProvider = PROVIDER,
    transient = true,
    onTomTomWaypoint = API.ObserveTomTom
})
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED",
    "SCENARIO_UPDATE", "SCENARIO_CRITERIA_UPDATE", "CRITERIA_UPDATE" }) do watcher:RegisterEvent(event) end
watcher:SetScript("OnEvent", function(_, event, addon)
    if event == "ADDON_LOADED" and addon ~= "WoWPro" and addon ~= "AzerothWaypoint" then return end
    if event == "GET_ITEM_INFO_RECEIVED" and missingMaterialNames[addon] then materialRevision = materialRevision + 1 end
    if IsLoaded() then
        InstallHooks(); API.Schedule(event)
    end
end)
API.InstallHooks = InstallHooks
