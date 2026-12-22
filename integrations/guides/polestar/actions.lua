-- ============================================================
-- Polestar guide actions
-- ============================================================
--
-- Collects native buttons and keeps quest items available when the guide
-- window is turned off in Polestar.

local NS = _G.AzerothWaypointNS
if not NS.IsWoWForever() then return end
local A = NS.Internal.GuideTrackerViewer.GuideActions
local API = NS.Internal.PolestarProvider
local P, Source = NS.Internal.PolestarPresentation, NS.Internal.GuideSourceRuntime
local frames, lastFrames, cloakFrames = {}, {}, {}
local placement = Source.CreateObservation()
local subscribedRuntime
local itemSelection, observedRare
local rowItems = {}
local bagObservation, bagRevision = Source.CreateObservation(), 0
local bagLabelRevision, bagLabel
local bagFields = { "bag", "slot", "id", "count", "into", "value", "link" }
local bagKinds = { "spare", "junk" }
local observedModels = setmetatable({}, { __mode = "k" })
local function Buttons(runtime) return runtime and runtime.QoL and runtime.QoL.Buttons end
local function TargetModelLoaded(model)
    local row = model:GetParent()
    if row and row.applied and row.npc and model.drawn == row.npc and A.NeedsModel("polestar") then A.Request("polestar") end
end
local function TargetArt(row)
    local model = row.Model
    if model and type(model.GetDisplayInfo) == "function" then
        if not observedModels[model] and type(model.HasScript) == "function" and model:HasScript("OnModelLoaded") then
            model:HookScript("OnModelLoaded", TargetModelLoaded)
            observedModels[model] = true
        end
        if row.face == "model" and row.npc and model.drawn == row.npc then
            return row.Mark, model:GetDisplayInfo()
        end
    end
    return row.face == "icon" and row.Face or row.Mark
end
local function NativeRevision(button)
    local r = API.GetRuntime()
    local buttons = Buttons(r)
    if not buttons then return end
    if button == buttons.rare then return button.applied end
    if button == buttons.hearth then return button.spellID and -button.spellID or button.itemID end
    if button ~= buttons.bag then return end
    bagObservation:Begin()
    for _, kind in ipairs(bagKinds) do
        local item = button[kind]
        for _, key in ipairs(bagFields) do bagObservation:Push(item and item[key]) end
    end
    local space = r.QoL and r.QoL.Space
    bagObservation:Push(space and P.Call(space, "Armed"))
    if bagObservation:Finish() then bagRevision = bagRevision + 1 end
    return bagRevision
end
local function Identity()
    local s = API.GetSnapshot()
    local r = API.GetRuntime()
    local p = NS.Internal.PolestarPresentation
    if s and s.state == "ready" and r and not P.Call(r, "PauseHides", "window") then
        local guide = p.Call(r.Engine, "GetGuide")
        return guide and guide.id, p.Call(r.Engine, "GetStepIndex")
    end
end
-- ============================================================
-- Quest item selection
-- ============================================================

local function CanSelectHiddenItem(r)
    return P.Call(r, "Get", "ui.shown") == false and P.Call(r, "Hidden") == false
        and P.Call(r, "PauseHides", "window") == false and P.Call(r.QoL, "On", "itemButton") == true
        and P.Call(r.Compat, "IsOnTaxi") == false
end

local function RequestItemRefresh()
    itemSelection = nil
    if A.NeedsModel("polestar") then A.Request("polestar") end
end

local function InvalidateItemSelection()
    if itemSelection or next(rowItems) then RequestItemRefresh() end
end

local function ItemOwner(guide, index, item)
    if not item then return index end
    local s = API.GetSnapshot()
    if s.id ~= guide or s.rawCurrent ~= index then return index end
    local owner
    for _, step in ipairs(s.steps or {}) do
        if step.index == index and not step.sticky and step.section ~= "nearby" then
            for _, row in ipairs(step.rows) do
                if row.objectiveKey and row.tooltipKind == "item" and row.tooltipID == item then
                    if owner then return index end
                    owner = row.objectiveKey
                end
            end
        end
    end
    return owner or index
end

local function CollectItem(builder, r, buttons, guide, index)
    local native = buttons.item
    if A.IsNativeVisible(native) then
        itemSelection = nil
        local item = Source.Scalar(native.itemID)
        A.Native(builder, native, "items", ItemOwner(guide, index, item), "Polestar guide item")
        return item
    elseif guide and index and NS.GetGuideActionSettings("polestar").types.items ~= false and CanSelectHiddenItem(r) then
        -- The native chooser handles open goals, owned quest items, quest-log
        -- items, and the current While You're Here suggestion.
        if not itemSelection or itemSelection.runtime ~= r or itemSelection.guide ~= guide or itemSelection.step ~= index then
            itemSelection = {
                runtime = r,
                guide = guide,
                step = index,
                item = Source.Scalar(P.Call(buttons, "ChooseQuestItem")),
            }
        end
        local item = itemSelection.item
        if type(item) == "number" and item > 0 and item < math.huge and item == math.floor(item) then
            A.Typed(builder, "item", "items", item, ItemOwner(guide, index, item), nil, "Polestar guide item")
            return item
        end
    else
        itemSelection = nil
    end
end

-- ============================================================
-- Native controls and model refresh
-- ============================================================

-- Only use items Polestar marks usable on the current row. Several rows can
-- name one item, so keep the native chooser's placement when one is prepared.
local function CollectRowItems(builder, r, guide, index, selected)
    for item in pairs(rowItems) do rowItems[item] = nil end
    local s = API.GetSnapshot()
    if not guide or s.id ~= guide or s.rawCurrent ~= index or NS.GetGuideActionSettings("polestar").types.items == false
        or P.Call(r, "Hidden") or P.Call(r, "PauseHides", "window") or P.Call(r.Compat, "IsOnTaxi") then
        return
    end
    local step = s.steps and s.steps[1]
    if not step or step.index ~= index or step.sticky then return end
    for _, row in ipairs(step.rows) do
        local item = row.usableItem
        if item and rowItems[item] == nil then
            local owned = (P.Call(r.Compat, "GetItemCount", item) or 0) > 0
            rowItems[item] = owned
            if item ~= selected and owned then
                A.Typed(builder, "item", "items", item, row.objectiveKey, nil, "Polestar guide item")
            end
        end
    end
end

local function GuideHearth(buttons)
    local hearth = buttons.hearth
    if not hearth or not hearth.itemID then return end
    local snapshot = API.GetSnapshot()
    local step = snapshot.steps and snapshot.steps[1]
    if step and step.index == snapshot.rawCurrent and not step.sticky and P.Call(buttons, "WantsHearth", step) then
        return
            hearth
    end
end

local function ReadFrames(buttons)
    local count = 0
    if buttons then
        if buttons.item then
            count = count + 1; frames[count] = buttons.item
        end
        if buttons.target then
            count = count + 1; frames[count] = buttons.target
        end
        if buttons.bag then
            count = count + 1; frames[count] = buttons.bag
        end
        if buttons.rare and buttons.rare.applied then
            count = count + 1; frames[count] = buttons.rare
        end
        local hearth = GuideHearth(buttons)
        if hearth then
            count = count + 1; frames[count] = hearth
        end
        if buttons.anchor then
            count = count + 1; frames[count] = buttons.anchor
        end
        if buttons.rows then
            for _, row in ipairs(buttons.rows) do
                count = count + 1; frames[count] = row
            end
        end
    end
    for index = count + 1, #frames do frames[index] = nil end
    return frames
end
local function ReadCloakFrames()
    for index = #cloakFrames, 1, -1 do cloakFrames[index] = nil end
    -- Polestar anchors separate UIParent buttons together. Their 3D portraits
    -- are child frames and need their own alpha, even when the row is cloaked.
    for _, root in ipairs(ReadFrames(Buttons(API.GetRuntime()))) do
        A.AppendNativeControls(cloakFrames, root)
    end
    return cloakFrames
end
local function PlacementChanged()
    local collect = A.NeedsModel("polestar")
    if not collect and not NS.GetGuideActionSettings("polestar").hideNative then return end
    local buttons = Buttons(API.GetRuntime())
    local changed = false
    placement:Begin()
    for index, frame in ipairs(ReadFrames(buttons)) do
        if lastFrames[index] ~= frame then lastFrames[index], changed = frame, true end
        if collect and frame ~= buttons.anchor then
            local shown = A.IsNativeVisible(frame)
            placement:Push(shown)
            if shown then
                placement:Push(frame.itemID)
                placement:Push(frame.spellID)
                placement:Push(frame.applied)
                placement:Push(frame.kind)
                placement:Push(frame.face)
                placement:Push(frame.npc)
                -- Polestar prepares separate targeting macros for left and right clicks.
                placement:Push(frame:GetAttribute("type"))
                placement:Push(frame:GetAttribute("macrotext"))
                placement:Push(frame:GetAttribute("type2"))
                placement:Push(frame:GetAttribute("macrotext2"))
                placement:Push(frame:GetAttribute("useOnKeyDown"))
                if frame == buttons.bag then placement:Push(NativeRevision(frame)) end
            end
        end
    end
    for index = #lastFrames, #frames + 1, -1 do lastFrames[index], changed = nil, true end
    if placement:Finish() or changed then A.Request("polestar") end
end
A.Register("polestar", {
    stepActions = true,
    placementEvents = true,
    identity = Identity,
    isActionCurrent = function(action)
        local r = API.GetRuntime()
        if P.Call(r, "LiteMode") then return false end
        local buttons = Buttons(r)
        if itemSelection and buttons and itemSelection.runtime == r
            and itemSelection.item == action.payload and not A.IsNativeVisible(buttons.item) then
            return true
        end
        if not rowItems[action.payload] or not r or (P.Call(r.Compat, "GetItemCount", action.payload) or 0) <= 0 then return false end
        local s = API.GetSnapshot()
        local step = s.steps and s.steps[1]
        if step and step.index == action.step and not step.sticky then
            for _, row in ipairs(step.rows) do
                if row.objectiveKey == action.owner and row.usableItem == action.payload then return true end
            end
        end
        return false
    end,
    nativeRevision = NativeRevision,
    subscribe = function(refresh)
        API.Subscribe(function(_, changed) if changed then refresh() end end)
    end,
    frames = ReadCloakFrames,
    describe = function()
        local s = API.GetSnapshot(); return s.title, s.current
    end,
    collect = function()
        local guide, index = Identity()
        local builder = A.CreateBuilder("polestar", guide, index)
        local r = API.GetRuntime()
        local buttons = not (P.Call(r, "LiteMode") or P.Call(r, "PauseHides", "window")) and Buttons(r) or nil
        if buttons then
            local selected = CollectItem(builder, r, buttons, guide, index)
            CollectRowItems(builder, r, guide, index, selected)
            local targetCategory
            for _, row in ipairs(buttons.rows or {}) do
                if row.applied then
                    local category = row.kind == "mob" and "hostile" or "friendly"
                    if not targetCategory then
                        targetCategory = category
                    elseif targetCategory ~= category then
                        targetCategory = "helpers"; break
                    end
                end
            end
            A.Native(builder, buttons.target, targetCategory or "helpers", index, "Polestar target helper")
            for _, row in ipairs(buttons.rows or {}) do
                if row.applied and A.IsNativeVisible(row) then
                    local icon, portrait = TargetArt(row)
                    A.Native(builder, row, row.kind == "mob" and "hostile" or "friendly", index, "Target " .. row
                        .applied, nil, icon, portrait)
                end
            end
            if buttons.rare and buttons.rare.applied then
                if observedRare ~= buttons.rare and buttons.rare.HookScript then
                    observedRare = buttons.rare
                    observedRare:HookScript("PostClick", function(_, _, down)
                        if not down and A.NeedsModel("polestar") then A.Request("polestar") end
                    end)
                end
                A.Native(builder, buttons.rare, "helpers", index, "Target " .. buttons.rare.applied)
            end
            local hearth = GuideHearth(buttons)
            if hearth then A.Native(builder, hearth, "items", index, "Use Hearthstone") end
            local bag = buttons.bag
            if bag and (bag.spare or bag.junk) then
                local item = bag.spare or bag.junk
                local revision = NativeRevision(bag)
                if bagLabelRevision ~= revision then
                    local name = Source.PlainText(item.link) or (item.id and ("item " .. item.id)) or "item"
                    local space = r.QoL and r.QoL.Space
                    local armed = space and P.Call(space, "Armed")
                    bagLabel = bag.spare and ("Equip spare bag: " .. name)
                        or armed and ("Press again to delete: " .. name) or
                        ("Bag space: " .. name .. " (press twice to delete)")
                    bagLabelRevision = revision
                end
                A.Native(builder, bag, "helpers", index, bagLabel, nil, nil, nil, nil, "item", item.id)
            end
        else
            itemSelection = nil
            for item in pairs(rowItems) do rowItems[item] = nil end
        end
        return builder:Finish()
    end,
    install = function()
        local r = API.GetRuntime()
        if not r or r == subscribedRuntime then return end
        subscribedRuntime = r
        itemSelection = nil
        P.Call(r, "On", "QUEST_BUTTONS_PLACED", PlacementChanged)
        P.Call(r, "On", "QOL_TARGET_MARK_CHANGED", PlacementChanged)
        P.Call(r, "On", "MODE_CHANGED", RequestItemRefresh)
        P.Call(r.QoL, "OnStep", InvalidateItemSelection)
        P.Call(r, "On", "WHILE_HERE_CHANGED", InvalidateItemSelection)
        P.Call(r, "On", "QUESTDB_LOADED", InvalidateItemSelection)
        for _, event in ipairs({ "GUIDE_SHOWN", "POLESTAR_HIDDEN", "POLESTAR_PAUSED" }) do
            P.Call(r, "On", event, RequestItemRefresh)
        end
        P.Call(r, "On", "SETTING_CHANGED", function(path)
            if path == "ui.shown" or path == "ui" or path == "qol.itemButton" or path == "qol" or path == "" then
                RequestItemRefresh()
            end
        end)
        P.Call(r, "RegisterEvent", "BAG_UPDATE_DELAYED", function()
            if itemSelection then return RequestItemRefresh() end
            if not next(rowItems) or not A.NeedsModel("polestar") then return end
            for item, wasOwned in pairs(rowItems) do
                local owned = (P.Call(r.Compat, "GetItemCount", item) or 0) > 0
                if owned ~= wasOwned then return RequestItemRefresh() end
            end
        end)
        P.Call(r, "RegisterEvent", "PLAYER_CONTROL_LOST", InvalidateItemSelection)
        P.Call(r, "RegisterEvent", "PLAYER_CONTROL_GAINED", RequestItemRefresh)
        -- Polestar already filters repeated quest-log events against the
        -- active step's quests and its While You're Here suggestion.
        local _, onLog = P.Call(r.QoL, "Coalesce", InvalidateItemSelection)
        if onLog then
            P.Call(r, "RegisterEvent", "QUEST_LOG_UPDATE", function()
                if not itemSelection then return end
                if A.NeedsModel("polestar") then onLog() else itemSelection = nil end
            end)
        end
    end,
})
