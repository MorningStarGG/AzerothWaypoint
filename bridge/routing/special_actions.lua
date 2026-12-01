-- ============================================================
-- Travel action button
-- ============================================================
--
-- Prepares the secure travel-action button and holds the active route while
-- its cast or equipment change completes.

local NS                                = _G.AzerothWaypointNS
local state                             = NS.State

-- ============================================================
-- state.routing — neutral routing state (shared with all backends)
-- ============================================================
--
-- Initialized here because special_actions.lua loads early relative to
-- the rest of bridge/*. The lightweight state-read accessors live in
-- core/util.lua so consumers (notably world_overlay/runtime/host.lua)
-- can bind them as file-local upvalues at load time without ordering
-- against bridge/*.

state.routing                           = state.routing or {
    manualAuthority             = nil, -- {mapID,x,y,title,sig,identity,meta,backend,createdAt,legs,currentLeg,specialAction}
    guideRouteState             = nil, -- {target = {mapID,x,y,title,kind="guide_goal"}, suppressed=false, legs, currentLeg, specialAction}
    carrierState                = nil, -- {mapID,x,y,title,sig,source="manual"|"guide",uid}
    manualQueues                = nil, -- {order={},byID={},activeQueueID=nil,nextID=1}
    transientQueueStack         = nil, -- { {id,kind="route",sourceType="transient_source",items={...},projection={...}} }
    queueUIState                = nil, -- {selectedKey=nil,detailsByKey={}}
    publishedQueueState         = nil, -- {queueKey=nil,signature=nil,uidByEntryKey={}}
    specialActionState          = nil, -- see Special Action Schema in PLAN
    presentationState           = nil, -- {carrierTitle,carrierStatus,overlayTitle,overlaySubtext,iconHint}
    specialActionPresented      = false,
    specialActionPresentedSig   = nil,

    cinematicActive             = false,
    pendingSpecialAction        = nil,   -- queued when in combat, applied on PLAYER_REGEN_ENABLED
    pendingSpecialActionClear   = false, -- queued when combat blocks secure-button cleanup
    specialActionCasting        = false, -- true while a click→cast is in flight, freezes route replans
    specialActionCastSeq        = 0,     -- monotonic seq, scopes safety-timer callbacks to a single click
    specialActionCastGUID       = nil,   -- castGUID captured at UNIT_SPELLCAST_START, scopes cast-end matching
    specialActionCastStartSeen  = false, -- true once UNIT_SPELLCAST_START fired for the current freeze
    specialActionCastDependency = nil,   -- numeric backend dependency associated with the clicked travel action
    lastPushedOverlaySig        = nil,
    lastPushedCarrierUID        = nil,

    selectedBackend             = nil, -- selected routing backend (resolved at boot)
}

-- ============================================================
-- Secure-action button (persistent SecureActionButtonTemplate)
-- ============================================================
--
-- One persistent secure frame, created lazily at first use. Never
-- reparented, never has protected attributes mutated in combat. When
-- specialActionState changes during combat, attribute application is
-- queued and replayed on PLAYER_REGEN_ENABLED.

local SECURE_PAYLOAD_ATTR               = {
    spell = "spell",
    item  = "item",
    toy   = "toy",
    macro = "macrotext",
}

local secureButton                      = nil
local secureButtonIcon                  = nil
local secureButtonBackdrop              = nil
local secureButtonHighlight             = nil
local secureButtonLabel                 = nil
local activeSecureAttributeKeys         = {}
local tomTomArrowStatusSuppressed       = false
local tomTomStatusSuppressionSubscribed = false
local tomTomCallbackOwner               = {}
local specialActionCombatHidden         = false
local specialActionCombatStateDriver    = false

local QUESTION_MARK_TEXTURE             = "Interface\\Icons\\INV_Misc_QuestionMark"
local ACTION_BUTTON_BASE_SIZE           = 56
local ACTION_BUTTON_MIN_SIZE            = 40
local TOMTOM_STATUS_FIELDS              = { "status", "tta", "eta" }

-- ============================================================
-- Special-action cast-freeze
-- ============================================================
--
-- Route replans are frozen for the duration of a special-action cast so a
-- transient side-effect of starting the cast (e.g. SPELL_UPDATE_COOLDOWN
-- firing as the GCD/cooldown begins, LibRover/Mapzeroth re-reporting
-- travel options) doesn't make the planner switch to an alternative leg
-- mid-cast.
--
-- The freeze is engaged synchronously by a PostClick hook on the secure
-- button — this fires before any of the resulting events (SPELL_UPDATE_*,
-- UNIT_SPELLCAST_*), which avoids the race where a cooldown-driven replan
-- runs before the cast even begins. Cast-end events (matched by castGUID
-- captured at UNIT_SPELLCAST_START) release it. Two safety timers cover
-- the no-op-click case (item on cooldown, OOR — no UNIT_SPELLCAST_START
-- arrives) and the stuck-cast case (events somehow don't resolve).

local CAST_NO_START_TIMEOUT_SECONDS     = 2.0
local CAST_MAX_DURATION_SECONDS         = 30.0
local OFFHAND_SLOT                      = 17
local EQUIPMENT_SLOTS                   = {
    INVTYPE_HEAD = 1,
    INVTYPE_NECK = 2,
    INVTYPE_SHOULDER = 3,
    INVTYPE_BODY = 4,
    INVTYPE_CHEST = 5,
    INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7,
    INVTYPE_FEET = 8,
    INVTYPE_WRIST = 9,
    INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11,
    INVTYPE_TRINKET = 13,
    INVTYPE_CLOAK = 15,
    INVTYPE_WEAPON = 16,
    INVTYPE_2HWEAPON = 16,
    INVTYPE_WEAPONMAINHAND = 16,
    INVTYPE_WEAPONOFFHAND = 17,
    INVTYPE_SHIELD = 17,
    INVTYPE_HOLDABLE = 17,
    INVTYPE_TABARD = 19,
}

local function ScheduleAfter(delay, fn)
    if type(NS.After) == "function" then
        NS.After(delay, fn)
    elseif type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(delay, fn)
    end
end

-- A planner can opt a selected action into waiting with an absolute deadline
-- and/or a reader returning a deadline, zero for ready, or nil for unknown.
-- Keep the live sample with the visible action, outside the accepted plan.
local cooldownAction, cooldownEnd, cooldownHeld
local cooldownTicker, pendingCooldownRefresh

local function PublicCooldownNumber(value)
    return type(value) == "number" and not (issecretvalue and issecretvalue(value))
        and not (canaccessvalue and not canaccessvalue(value))
        and value >= 0 and value < math.huge
end

function NS.TravelCooldownDeadline(start, duration)
    if not PublicCooldownNumber(start) or not PublicCooldownNumber(duration) then return end
    local deadline = start + duration
    if deadline >= math.huge then return end
    return start > 0 and duration > 0 and deadline > GetTime() and deadline or 0
end

function NS.ReadTravelCooldownDeadline(kind, id)
    if InCombatLockdown() or not PublicCooldownNumber(id) or id == 0 then return end
    if kind == "spell" then
        local read = C_Spell and C_Spell.GetSpellCooldown
        if type(read) ~= "function" then return end
        local ok, info = pcall(read, id)
        if not ok or issecretvalue and issecretvalue(info) or type(info) ~= "table" then return end
        local start, duration = info.startTime, info.duration
        local deadline = NS.TravelCooldownDeadline(start, duration)
        if deadline and duration <= 1.5 then return 0 end
        return deadline
    end
    if kind == "item" or kind == "toy" then
        local read = C_Item and C_Item.GetItemCooldown or C_Container and C_Container.GetItemCooldown
            or rawget(_G, "GetItemCooldown")
        if type(read) ~= "function" then return end
        local ok, start, duration = pcall(read, id)
        if not ok then return end
        return NS.TravelCooldownDeadline(start, duration)
    end
end

local function ActionWait(action)
    return action == cooldownAction and cooldownEnd and math.max(0, cooldownEnd - GetTime()) or 0
end

local function ActionIsWaiting(action)
    return action == cooldownAction and cooldownHeld == true
end

local function IsNormalizedActionClick(isDown)
    local useDown = false
    if type(C_CVar) == "table" and type(C_CVar.GetCVarBool) == "function" then
        local ok, value = pcall(C_CVar.GetCVarBool, "ActionButtonUseKeyDown")
        useDown = ok and value == true
    end
    return (isDown == true) == useDown
end

local function ReleaseSpecialActionCastFreeze(reason)
    local routing = state.routing
    if not routing.specialActionCasting then return end
    local dependency = routing.specialActionCastDependency
    routing.specialActionCasting = false
    routing.specialActionCastGUID = nil
    routing.specialActionCastStartSeen = false
    routing.specialActionCastDependency = nil
    if NS.ResumeDeferredRoutePlanning then NS.ResumeDeferredRoutePlanning() end
    local requested = false
    if reason == "post_cast" and dependency and NS.SignalPreferredRouteRecovery then
        NS.SignalPreferredRouteRecovery(nil, "travel_transition")
    end
    if reason == "post_cast" and dependency and type(NS.NotifyRouteTravelActionUsed) == "function" then
        requested = NS.NotifyRouteTravelActionUsed(dependency, "awp_travel_action_succeeded") == true
    end
    if not requested and type(NS.RequestRouteBackendStateValidation) == "function" then
        local record = routing.manualAuthority
        if not record then
            local guideState = type(NS.GetActiveGuideRouteState) == "function"
                and NS.GetActiveGuideRouteState()
                or routing.guideRouteState
            if guideState and guideState.target and not guideState.suppressed then
                record = guideState
            end
        end
        local backendID = type(record) == "table" and record.backend or nil
        if backendID == "mapzeroth" or backendID == "farstrider" or backendID == "polestar" or backendID == "dugi" then
            requested = NS.RequestRouteBackendStateValidation(
                backendID,
                reason or "post_cast",
                dependency and "selected_action" or "structural") == true
        end
    end
    if type(NS.FlushDeferredRouteBackendStateValidations) == "function" then
        NS.FlushDeferredRouteBackendStateValidations()
    end
    if not requested and type(NS.ScheduleActiveRouteRefresh) == "function" then
        NS.ScheduleActiveRouteRefresh(reason or "post_cast")
    end
end

local function EngageSpecialActionCastFreeze(dependency)
    local routing = state.routing
    routing.specialActionCasting = true
    routing.specialActionCastGUID = nil
    routing.specialActionCastStartSeen = false
    routing.specialActionCastDependency = dependency
    routing.specialActionCastSeq = (routing.specialActionCastSeq or 0) + 1
    local seq = routing.specialActionCastSeq

    -- No-cast safety: PostClick fired but no UNIT_SPELLCAST_START arrived
    -- within the window — treat the click as a no-op (OOC, OOR, on CD).
    ScheduleAfter(CAST_NO_START_TIMEOUT_SECONDS, function()
        local r = state.routing
        if r.specialActionCastSeq == seq
            and r.specialActionCasting
            and not r.specialActionCastStartSeen
        then
            ReleaseSpecialActionCastFreeze("no_cast_started")
        end
    end)

    -- Max-duration safety: cast events somehow never resolved. Shouldn't
    -- happen in practice, but better to thaw than to permanently lock.
    ScheduleAfter(CAST_MAX_DURATION_SECONDS, function()
        local r = state.routing
        if r.specialActionCastSeq == seq and r.specialActionCasting then
            ReleaseSpecialActionCastFreeze("cast_timeout")
        end
    end)
end

local function ResolveSpellTexture(spellIdentifier)
    local spellAPI = type(C_Spell) == "table" and C_Spell or nil
    local getSpellTexture = spellAPI and rawget(spellAPI, "GetSpellTexture") or nil
    if type(getSpellTexture) == "function" then
        local texture = getSpellTexture(spellIdentifier)
        if texture then
            return texture
        end
    end
    local legacyGetSpellTexture = rawget(_G, "GetSpellTexture")
    if type(legacyGetSpellTexture) == "function" then
        return legacyGetSpellTexture(spellIdentifier)
    end
    return nil
end

local function ResolveToyName(toy)
    if type(toy) == "string" and toy ~= "" then
        return toy
    end
    local toyID = tonumber(toy)
    if not toyID then
        return nil
    end
    if type(C_ToyBox) == "table" and type(C_ToyBox.GetToyInfo) == "function" then
        local _, toyName = C_ToyBox.GetToyInfo(toyID)
        if type(toyName) == "string" and toyName ~= "" then
            return toyName
        end
    end
    if type(C_Item) == "table" and type(C_Item.GetItemNameByID) == "function" then
        local itemName = C_Item.GetItemNameByID(toyID)
        if type(itemName) == "string" and itemName ~= "" then
            return itemName
        end
    end
    local getItemInfo = rawget(_G, "GetItemInfo")
    if type(getItemInfo) == "function" then
        local itemName = getItemInfo(toyID)
        if type(itemName) == "string" and itemName ~= "" then
            return itemName
        end
    end
    return nil
end

local function GetTomTomArrowFrame()
    return type(NS.GetTomTomArrow) == "function" and NS.GetTomTomArrow() or nil
end

local function IsCombatLocked()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function ClearSpecialActionCombatStateDriver(btn)
    if type(btn) ~= "table" or IsCombatLocked() then
        return
    end
    if specialActionCombatStateDriver and type(UnregisterStateDriver) == "function" then
        UnregisterStateDriver(btn, "visibility")
        specialActionCombatStateDriver = false
    end
end

local function ApplySpecialActionCombatStateDriver(btn)
    if type(btn) ~= "table" or IsCombatLocked() then
        return
    end
    if type(RegisterStateDriver) ~= "function" or type(UnregisterStateDriver) ~= "function" then
        return
    end

    -- Navigation can change in combat, but the armed payload cannot.
    if not specialActionCombatStateDriver then
        RegisterStateDriver(btn, "visibility", "[combat] hide; show")
        specialActionCombatStateDriver = true
    end
end

-- ============================================================
-- Equipping and restoring travel items
-- ============================================================

local function EquipmentLocation(itemID)
    local fn = type(C_Item) == "table" and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
    if type(fn) ~= "function" then return nil end
    local ok, _, _, _, location = pcall(fn, itemID)
    return ok and type(location) == "string" and location or nil
end

local function EquipmentSlot(itemID)
    return EQUIPMENT_SLOTS[EquipmentLocation(itemID) or ""]
end

function NS.CanExecuteRouteEquipmentItem(itemID)
    itemID = tonumber(itemID)
    if not itemID or not EquipmentSlot(itemID) then return false end
    local equip = type(C_Item) == "table" and C_Item.EquipItemByName or rawget(_G, "EquipItemByName")
    return type(equip) == "function"
end

local function EquippedItemID(slot)
    local fn = rawget(_G, "GetInventoryItemID")
    if type(fn) ~= "function" then return nil end
    local ok, itemID = pcall(fn, "player", slot)
    return ok and tonumber(itemID) or nil
end

local function IsItemEquipped(itemID)
    local fn = type(C_Item) == "table" and C_Item.IsEquippedItem or rawget(_G, "IsEquippedItem")
    if type(fn) ~= "function" then return false end
    local ok, equipped = pcall(fn, itemID)
    return ok and equipped == true
end

local function EquipItem(itemID, slot)
    local fn = type(C_Item) == "table" and C_Item.EquipItemByName or rawget(_G, "EquipItemByName")
    if type(fn) ~= "function" then return false end
    return pcall(fn, itemID, slot)
end

local function ClearEquipmentTransaction(transaction)
    if state.routing.equipmentTransaction == transaction then
        state.routing.equipmentTransaction = nil
    end
end

local function FinishEquipmentTransaction(transaction)
    ClearEquipmentTransaction(transaction)
    if NS.ResumeDeferredRoutePlanning then NS.ResumeDeferredRoutePlanning() end
    if type(NS.FlushDeferredRouteBackendStateValidations) == "function" then
        NS.FlushDeferredRouteBackendStateValidations()
    end
    if type(NS.FlushDeferredRouteActionRefresh) == "function" then
        NS.FlushDeferredRouteActionRefresh()
    end
end

local function RestoreEquipmentTransaction(transaction)
    if type(transaction) ~= "table" or state.routing.equipmentTransaction ~= transaction then return true end
    if IsCombatLocked() then
        transaction.restorePending = true
        return false
    end
    transaction.restorePending = nil
    local equipped = EquippedItemID(transaction.slot)
    if equipped ~= transaction.itemID then
        -- The player replaced AWP's item themselves. Their new choice wins,
        -- neither the main slot nor the offhand is ours to touch now.
        FinishEquipmentTransaction(transaction)
        return true
    end
    if transaction.previous then
        EquipItem(transaction.previous, transaction.slot)
    else
        local pickup = rawget(_G, "PickupInventoryItem")
        local backpack = rawget(_G, "PutItemInBackpack")
        if type(pickup) == "function" and type(backpack) == "function" then
            local ok = pcall(pickup, transaction.slot)
            if ok then pcall(backpack) end
        end
    end
    if transaction.twoHand and transaction.previousOffhand then
        EquipItem(transaction.previousOffhand, OFFHAND_SLOT)
    end
    FinishEquipmentTransaction(transaction)
    return true
end

function NS.IsRouteEquipmentTransactionActive()
    return type(state.routing.equipmentTransaction) == "table"
end

local function ActionConcernsEquipmentItem(action, itemID)
    if type(action) ~= "table" then return false end
    if action.executionType == "equip" and tonumber(action.itemID) == itemID then return true end
    local dependency = action.routeDependency
    return type(dependency) == "table" and dependency.kind == "item" and tonumber(dependency.id) == itemID
end

function NS.SyncRouteEquipmentTransaction(record, action)
    local transaction = state.routing.equipmentTransaction
    if type(transaction) ~= "table" then return true end
    if transaction.record == record and ActionConcernsEquipmentItem(action, transaction.itemID) then return false end
    return RestoreEquipmentTransaction(transaction)
end

function NS.CancelRouteEquipmentTransaction(record, ...)
    local transaction = state.routing.equipmentTransaction
    if type(transaction) ~= "table" or (record and transaction.record ~= record) then return true end
    return RestoreEquipmentTransaction(transaction)
end

local function ConfirmEquipmentTransaction(transaction)
    if state.routing.equipmentTransaction ~= transaction or transaction.advancing then return end
    if transaction.confirmed then
        -- A manual replacement ends our ownership of the slot. The backend
        -- can process its equipment change once the transaction releases.
        if not IsCombatLocked() and EquippedItemID(transaction.slot) ~= transaction.itemID then
            FinishEquipmentTransaction(transaction)
        end
        return
    end
    if EquippedItemID(transaction.slot) ~= transaction.itemID then return end
    transaction.confirmed = true
    transaction.advancing = true
    local advanced = type(NS.AdvanceActiveRouteAction) == "function"
        and NS.AdvanceActiveRouteAction(transaction.actionIdentity, transaction.planGeneration, "equipment_action")
    transaction.advancing = nil
    if not advanced then RestoreEquipmentTransaction(transaction) end
end

local function ExecuteEquipmentAction(action)
    if IsCombatLocked() or type(action) ~= "table" then return false end
    local itemID, slot = tonumber(action.itemID), EquipmentSlot(action.itemID)
    if not itemID or not slot then return false end
    local record = type(NS.GetActiveAuthorityRecord) == "function" and NS.GetActiveAuthorityRecord() or nil
    local identity = type(NS.GetRouteSpecialActionIdentity) == "function" and NS.GetRouteSpecialActionIdentity(action) or
        nil
    if type(record) ~= "table" or type(identity) ~= "string" then return false end
    local existing = state.routing.equipmentTransaction
    if type(existing) == "table" then
        if existing.record == record and existing.itemID == itemID and EquippedItemID(existing.slot) == itemID then
            ConfirmEquipmentTransaction(existing)
            return true
        end
        if not RestoreEquipmentTransaction(existing) then return false end
    end
    if IsItemEquipped(itemID) or EquippedItemID(slot) == itemID then
        return NS.AdvanceActiveRouteAction(identity, record._routeAcceptedPlanGeneration, "equipment_already_equipped") ==
            true
    end
    local location = EquipmentLocation(itemID)
    local transaction = {
        record = record,
        itemID = itemID,
        slot = slot,
        previous = EquippedItemID(slot),
        twoHand = location == "INVTYPE_2HWEAPON",
        previousOffhand = location == "INVTYPE_2HWEAPON" and EquippedItemID(OFFHAND_SLOT) or nil,
        actionIdentity = identity,
        planGeneration = record._routeAcceptedPlanGeneration,
    }
    state.routing.equipmentTransaction = transaction
    if not EquipItem(itemID, slot) then
        FinishEquipmentTransaction(transaction)
        return false
    end
    ScheduleAfter(0, function() ConfirmEquipmentTransaction(transaction) end)
    ScheduleAfter(2, function()
        if state.routing.equipmentTransaction == transaction and not transaction.confirmed
            and EquippedItemID(transaction.slot) ~= transaction.itemID
        then
            FinishEquipmentTransaction(transaction)
        end
    end)
    return true
end

-- ============================================================
-- Secure button and TomTom arrow visibility
-- ============================================================

local function GetOrCreateSecureButton()
    if secureButton then return secureButton end
    secureButton = CreateFrame("Button", "AWP_SpecialActionButton", UIParent, "SecureActionButtonTemplate")
    secureButton:SetSize(ACTION_BUTTON_BASE_SIZE, ACTION_BUTTON_BASE_SIZE)
    secureButton:Hide()
    secureButton:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    secureButton:SetFrameStrata("MEDIUM")
    secureButtonBackdrop = secureButton:CreateTexture(nil, "BACKGROUND")
    secureButtonBackdrop:SetAllPoints()
    secureButtonIcon = secureButton:CreateTexture(nil, "ARTWORK")
    secureButtonIcon:SetPoint("TOPLEFT", secureButton, "TOPLEFT", 2, -2)
    secureButtonIcon:SetPoint("BOTTOMRIGHT", secureButton, "BOTTOMRIGHT", -2, 2)
    secureButtonHighlight = secureButton:CreateTexture(nil, "HIGHLIGHT")
    secureButtonHighlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    secureButtonHighlight:SetBlendMode("ADD")
    secureButtonHighlight:SetPoint("TOPLEFT", secureButton, "TOPLEFT", 1, -1)
    secureButtonHighlight:SetPoint("BOTTOMRIGHT", secureButton, "BOTTOMRIGHT", -1, 1)
    secureButton:SetHighlightTexture(secureButtonHighlight)
    secureButtonLabel = secureButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    secureButtonLabel:SetPoint("TOP", secureButton, "BOTTOM", 0, -2)
    secureButtonLabel:SetWidth(180)
    secureButtonLabel:SetJustifyH("CENTER")
    if NS.Internal and NS.Internal.Appearance then
        NS.Internal.Appearance.Text(secureButtonLabel, "travel", "TEXT")
        NS.Internal.Appearance.Shell(secureButton, "travel", { secureButtonBackdrop })
    end
    secureButtonLabel:SetText("")
    secureButtonLabel:Hide()

    -- PostClick fires synchronously after the secure click handler — this is
    -- before SPELL_UPDATE_COOLDOWN / UNIT_SPELLCAST_START events for the
    -- triggered cast, which is exactly what we need to win the race against
    -- the backend's cooldown-driven replan.
    secureButton:HookScript("OnClick", function(_, button, isDown)
        if button == "LeftButton" and state.routing.specialActionPresented == true and IsNormalizedActionClick(isDown) then
            local action = state.routing.specialActionState
            if ActionIsWaiting(action) then return end
            if type(action) == "table" and action.executionType == "equip" then
                ExecuteEquipmentAction(action)
            else
                EngageSpecialActionCastFreeze(type(action) == "table" and action.routeDependency or nil)
            end
        end
    end)

    -- Right-click delegates to the TomTom arrow frame's OnClick handler so the
    -- native TomTom context menu appears (Clear waypoint, Lock arrow, etc.).
    -- OnMouseUp fires regardless of RegisterForClicks, so no secure handler runs.
    secureButton:HookScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            local arrowFrame = GetTomTomArrowFrame()
            if arrowFrame then
                local script = arrowFrame:GetScript("OnClick")
                if type(script) == "function" then
                    script(arrowFrame, "RightButton", false)
                end
            end
        end
    end)

    return secureButton
end

function NS.GetSpecialActionButton()
    return GetOrCreateSecureButton()
end

local function GetDisplayMode()
    local db = type(NS.GetDB) == "function" and NS.GetDB() or nil
    local mode = db and db.specialTravelDisplayMode or nil
    if mode == "companion_icon" then
        return mode
    end
    return "replace_arrow"
end

local function GetTomTomArrowProfile()
    local tomtom = _G["TomTom"]
    return tomtom and tomtom.db and tomtom.db.profile and tomtom.db.profile.arrow or nil
end

local function ResetSpecialActionPresentation()
    state.routing.specialActionPresented = false
    state.routing.specialActionPresentedSig = nil
end

local function RestoreTomTomArrowVisuals()
    if type(NS.SuppressTomTomArrowDisplay) == "function" then
        NS.SuppressTomTomArrowDisplay(false)
    end
end

local function ApplyTomTomArrowStatusSuppression()
    local frame = GetTomTomArrowFrame()
    if type(frame) ~= "table" then
        return
    end

    local shown = not tomTomArrowStatusSuppressed
    for _, key in ipairs(TOMTOM_STATUS_FIELDS) do
        local region = frame[key]
        if type(region) == "table" and type(region.SetShown) == "function" then
            region:SetShown(shown)
        end
    end
end

local function SubscribeTomTomStatusSuppression()
    if tomTomStatusSuppressionSubscribed then
        return
    end
    local tomtom = type(NS.GetTomTom) == "function" and NS.GetTomTom() or nil
    if type(tomtom) ~= "table" or type(tomtom.RegisterCallback) ~= "function" then
        return
    end
    tomTomStatusSuppressionSubscribed = true
    tomtom.RegisterCallback(tomTomCallbackOwner, "ArrowSettingsApplied", function()
        if tomTomArrowStatusSuppressed then
            ScheduleAfter(0, ApplyTomTomArrowStatusSuppression)
        end
    end)
end

local function SetTomTomArrowStatusVisible(visible)
    tomTomArrowStatusSuppressed = not visible
    SubscribeTomTomStatusSuppression()
    ApplyTomTomArrowStatusSuppression()
end

local function ParkSecureActionButton()
    local btn = secureButton
    if type(btn) ~= "table" or IsCombatLocked() then
        return
    end
    ClearSpecialActionCombatStateDriver(btn)
    if type(btn.Hide) == "function" then
        btn:Hide()
    end
    if type(btn.ClearAllPoints) == "function" then
        btn:ClearAllPoints()
    end
    if type(btn.SetParent) == "function" and UIParent then
        btn:SetParent(UIParent)
    end
    if type(btn.SetPoint) == "function" and UIParent then
        btn:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

local function HideSpecialActionVisuals()
    ResetSpecialActionPresentation()
    RestoreTomTomArrowVisuals()
    SetTomTomArrowStatusVisible(true)
    if secureButtonLabel then
        secureButtonLabel:SetText("")
        secureButtonLabel:Hide()
    end
    ParkSecureActionButton()
end

local function ClearSecureActionAttributes()
    local btn = secureButton
    if btn and not IsCombatLocked() then
        for key in pairs(activeSecureAttributeKeys) do
            btn:SetAttribute(key, nil)
            activeSecureAttributeKeys[key] = nil
        end
        btn:SetAttribute("type", nil)
        btn:SetAttribute("spell", nil)
        btn:SetAttribute("item", nil)
        btn:SetAttribute("toy", nil)
        btn:SetAttribute("macrotext", nil)
        btn:SetAttribute("unit", nil)
    end
end

-- ============================================================
-- Action icon, label and placement
-- ============================================================

local function IsAtlasLike(texture)
    return type(texture) == "string" and texture ~= "" and texture:find("[\\/]") == nil
end

local function IconIdentifier(value)
    if type(issecretvalue) == "function" and issecretvalue(value) then return nil end
    if type(value) == "string" and value ~= "" then return value end
    if type(value) == "number" and value > 0 and value < math.huge and value % 1 == 0 then return value end
end

local function ResolveActionTexture(action)
    if type(action) ~= "table" then
        return QUESTION_MARK_TEXTURE, false
    end

    local explicit = IconIdentifier(action.iconTexture)
    if explicit then
        return explicit, IsAtlasLike(explicit)
    end

    if action.secureType == "spell" then
        local identifier = IconIdentifier(action.spellID) or IconIdentifier(action.securePayload)
        if identifier then
            local ok, texture = pcall(ResolveSpellTexture, identifier)
            if ok and IconIdentifier(texture) then return texture, false end
        end
    end

    local item = nil
    if action.secureType == "item" or action.secureType == "toy" then
        item = IconIdentifier(action.itemID) or IconIdentifier(action.securePayload)
    elseif action.executionType == "equip" then
        item = IconIdentifier(action.itemID)
    end
    if item and type(C_Item) == "table" and type(C_Item.GetItemIconByID) == "function" then
        -- ItemInfo accepts IDs, names, item strings and links. Keep execution
        -- payloads intact, Polestar supplies "item:6948" plus a numeric itemID.
        local ok, texture = pcall(C_Item.GetItemIconByID, item)
        if ok and IconIdentifier(texture) then return texture, false end
    end

    return QUESTION_MARK_TEXTURE, false
end

local function ResolveActionText(action)
    if type(action) ~= "table" then
        return nil
    end
    return action.name or action.title or action.destinationName
end

local function ResolveDisplayTitle(action)
    local wait = ActionWait(action)
    if wait > 0 then
        local seconds = math.ceil(wait)
        return string.format("Wait %d:%02d, then %s", math.floor(seconds / 60), seconds % 60,
            ResolveActionText(action) or "")
    end
    if ActionIsWaiting(action) then return ResolveActionText(action) end
    local presentation = state.routing and state.routing.presentationState or nil
    if type(presentation) == "table" and type(presentation.carrierTitle) == "string" and presentation.carrierTitle ~= "" then
        return presentation.carrierTitle
    end
    return ResolveActionText(action)
end

local function EnsureTomTomTitleVisible()
    local frame = GetTomTomArrowFrame()
    local title = type(frame) == "table" and frame.title or nil
    if type(frame) ~= "table" or (type(frame.IsShown) == "function" and not frame:IsShown()) then
        return false
    end
    if type(title) ~= "table" then
        return false
    end
    local text = type(title.GetText) == "function" and title:GetText() or nil
    if type(text) ~= "string" or text == "" then
        return false
    end
    if type(title.SetShown) == "function" then
        title:SetShown(true)
    elseif type(title.Show) == "function" then
        title:Show()
    end
    if type(title.IsVisible) == "function" and not title:IsVisible() then
        return false
    end
    return true
end

local function SetSpecialActionLabel(action, visible)
    if not secureButtonLabel then
        return
    end
    if not visible then
        secureButtonLabel:SetText("")
        secureButtonLabel:Hide()
        return
    end
    local label = ResolveDisplayTitle(action)
    if type(label) == "string" and label ~= "" then
        secureButtonLabel:SetText(label)
        secureButtonLabel:Show()
    else
        secureButtonLabel:SetText("")
        secureButtonLabel:Hide()
    end
end

local function ApplyActionIconVisual(action)
    local btn = GetOrCreateSecureButton()
    local texture, useAtlas = ResolveActionTexture(action)
    if secureButtonIcon then
        if useAtlas and type(secureButtonIcon.SetAtlas) == "function" then
            secureButtonIcon:SetTexture(nil)
            secureButtonIcon:SetAtlas(texture, true)
        else
            secureButtonIcon:SetTexture(texture)
        end
    end
    btn:SetAlpha(1)
end

local function ApplyActionButtonScale(btn, anchorFrame)
    if type(btn) ~= "table" or type(anchorFrame) ~= "table" then
        return
    end
    local size = math.max(ACTION_BUTTON_BASE_SIZE, ACTION_BUTTON_MIN_SIZE)
    btn:SetSize(size, size)

    local parentScale = type(UIParent) == "table" and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local anchorScale = anchorFrame.GetEffectiveScale and anchorFrame:GetEffectiveScale() or parentScale
    local buttonScale = type(NS.GetSpecialTravelButtonScale) == "function" and NS.GetSpecialTravelButtonScale() or 1
    if type(parentScale) == "number" and parentScale > 0 and type(anchorScale) == "number" and anchorScale > 0 then
        btn:SetScale((anchorScale / parentScale) * buttonScale)
    end
end

local function ApplyActionLabelLayout(anchorFrame)
    if not secureButtonLabel then
        return
    end
    local title = type(anchorFrame) == "table" and anchorFrame.title or nil
    if type(title) == "table" and type(title.GetFontObject) == "function" then
        local fontObject = title:GetFontObject()
        if fontObject then
            secureButtonLabel:SetFontObject(fontObject)
        end
    end
    local profile = GetTomTomArrowProfile()
    local width = type(profile) == "table" and tonumber(profile.title_width) or nil
    local height = type(profile) == "table" and tonumber(profile.title_height) or nil
    local scale = type(profile) == "table" and tonumber(profile.title_scale) or nil
    secureButtonLabel:SetWidth(width or 180)
    if height and height > 0 then
        secureButtonLabel:SetHeight(height)
    end
    secureButtonLabel:SetScale(scale and scale > 0 and scale or 1)
end

local function PositionActionButton(btn, arrow, mode)
    -- A secure button anchored directly to TomTom restricts the arrow's own
    -- Show/Hide operations. Use the same screen position in UIParent instead.
    local x, y = arrow:GetCenter()
    if not x or not y then return false end
    local scale = arrow:GetEffectiveScale() / btn:GetEffectiveScale()
    local companion = mode == "companion_icon"
    x = companion and arrow:GetRight() or x
    y = companion and y or arrow:GetBottom()
    if not x or not y then return false end
    btn:ClearAllPoints()
    btn:SetPoint(companion and "LEFT" or "BOTTOM", UIParent, "BOTTOMLEFT",
        x * scale + (companion and 10 or 0), y * scale)
    return true
end

local observedArrow
local function FollowArrow(arrow)
    if not IsCombatLocked() and state.routing.specialActionPresented and arrow == observedArrow then
        PositionActionButton(secureButton, arrow, GetDisplayMode())
    end
end

local function AnchorActionButton(mode)
    local btn = GetOrCreateSecureButton()
    local arrowFrame = GetTomTomArrowFrame()
    if not arrowFrame then
        btn:Hide()
        return false
    end

    btn:SetParent(UIParent)
    ApplyActionButtonScale(btn, arrowFrame)
    ApplyActionLabelLayout(arrowFrame)
    btn:SetFrameLevel((arrowFrame:GetFrameLevel() or 1) + 10)
    if observedArrow ~= arrowFrame then
        observedArrow = arrowFrame
        arrowFrame:HookScript("OnDragStop", FollowArrow)
        arrowFrame:HookScript("OnSizeChanged", FollowArrow)
        if hooksecurefunc then hooksecurefunc(arrowFrame, "SetPoint", FollowArrow) end
    end
    return PositionActionButton(btn, arrowFrame, mode)
end

local function SetTomTomArrowVisible(visible)
    if type(NS.SuppressTomTomArrowDisplay) == "function" then
        NS.SuppressTomTomArrowDisplay(not visible)
    end
    SetTomTomArrowStatusVisible(visible)
end

local function IsActionInActivationRange(action)
    if type(action) ~= "table" then
        return false
    end
    local activationMode = action.activationMode
    if activationMode == "portable" then
        return true
    end
    local coords = action.activationCoords
    if type(coords) ~= "table" then
        return activationMode ~= "location"
    end
    if type(coords.mapID) ~= "number" or type(coords.x) ~= "number" or type(coords.y) ~= "number" then
        return activationMode ~= "location"
    end
    if type(NS.GetPlayerWaypointDistance) ~= "function" then
        return false
    end
    local distance = NS.GetPlayerWaypointDistance(coords.mapID, coords.x, coords.y)
    local radius = type(action.activationRadiusYards) == "number" and action.activationRadiusYards or 15
    return type(distance) == "number" and distance <= radius
end

local function ShowSecureActionVisuals(action)
    if type(action) ~= "table" then
        if not IsCombatLocked() then
            HideSpecialActionVisuals()
        end
        return
    end
    if IsCombatLocked() then
        state.routing.pendingSpecialAction = action
        state.routing.pendingSpecialActionClear = nil
        return
    end
    HideSpecialActionVisuals()
    if specialActionCombatHidden then
        state.routing.specialActionPresented = true
        state.routing.specialActionPresentedSig = action.sig
        return
    end
    if not IsActionInActivationRange(action) then
        return
    end

    local mode = GetDisplayMode()
    if not AnchorActionButton(mode) then
        return
    end
    local btn = GetOrCreateSecureButton()
    ApplySpecialActionCombatStateDriver(btn)
    ApplyActionIconVisual(action)
    SetTomTomArrowVisible(mode ~= "replace_arrow")
    SetSpecialActionLabel(action, ActionIsWaiting(action) or mode ~= "replace_arrow" or not EnsureTomTomTitleVisible())
    btn:Show()
    state.routing.specialActionPresented = true
    state.routing.specialActionPresentedSig = action.sig
end

function NS.RefreshSpecialActionButtonPresentation()
    local action = state.routing and state.routing.specialActionState or nil
    if state.routing.specialActionPresented == true and type(action) == "table" then
        ShowSecureActionVisuals(action)
    end
end

function NS.ApplySpecialActionCombatVisibility(hidden)
    specialActionCombatHidden = hidden and true or false

    local btn = secureButton
    if btn then
        if specialActionCombatHidden then
            if state.routing.specialActionPresented == true then
                ApplySpecialActionCombatStateDriver(btn)
            else
                ClearSpecialActionCombatStateDriver(btn)
            end
            if (type(InCombatLockdown) ~= "function" or not InCombatLockdown()) and secureButtonLabel then
                secureButtonLabel:SetText("")
                secureButtonLabel:Hide()
            end
            if type(InCombatLockdown) ~= "function" or not InCombatLockdown() then
                ParkSecureActionButton()
            end
        else
            if type(InCombatLockdown) ~= "function" or not InCombatLockdown() then
                if state.routing.specialActionPresented == true
                    and type(state.routing.specialActionState) == "table"
                then
                    NS.RefreshSpecialActionButtonPresentation()
                else
                    ClearSpecialActionCombatStateDriver(btn)
                    if secureButtonLabel then
                        secureButtonLabel:SetText("")
                        secureButtonLabel:Hide()
                    end
                    ParkSecureActionButton()
                end
            end
        end
    end
end

-- Show + activate. Caller has already armed secure attributes out of combat.
function NS.SpecialActionShowActive(action)
    ShowSecureActionVisuals(action)
end

-- ============================================================
-- Selected travel cooldown
-- ============================================================

local combatFrame = CreateFrame("Frame")

local function StopCooldownTicker()
    if cooldownTicker then
        cooldownTicker:Cancel(); cooldownTicker = nil
    end
end

local function ClearActionCooldown()
    StopCooldownTicker()
    if cooldownAction and type(cooldownAction.readCooldownEnd) == "function" then
        combatFrame:UnregisterEvent("BAG_UPDATE_COOLDOWN")
        combatFrame:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
    end
    cooldownAction, cooldownEnd, cooldownHeld, pendingCooldownRefresh = nil, nil, nil, nil
end

local function RefreshActionCooldown(action)
    local deadline
    if type(action.readCooldownEnd) == "function" then
        local ok, value = pcall(action.readCooldownEnd)
        if ok and PublicCooldownNumber(value) then deadline = value end
    elseif PublicCooldownNumber(action.readyAt) then
        deadline = action.readyAt
    end
    local now = GetTime()
    if deadline then
        cooldownHeld = deadline > now
        cooldownEnd = cooldownHeld and deadline or nil
    elseif cooldownEnd and cooldownEnd <= now then
        -- Retain the hold from a confirmed wait until we can read readiness.
        cooldownEnd = nil
    end
end

local function SelectActionCooldown(action)
    if cooldownAction == action then return end
    if cooldownAction then ClearActionCooldown() end
    local readyAt = PublicCooldownNumber(action.readyAt) and action.readyAt or nil
    local hasReader = type(action.readCooldownEnd) == "function"
    if not readyAt and not hasReader then return end
    cooldownAction = action
    if readyAt and readyAt > GetTime() then
        cooldownEnd, cooldownHeld = readyAt, true
    end
    if hasReader then
        if action.secureType ~= "spell" then combatFrame:RegisterEvent("BAG_UPDATE_COOLDOWN") end
        if action.secureType ~= "item" and action.secureType ~= "toy" then
            combatFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        end
    end
    RefreshActionCooldown(action)
end

local function UpdateCooldownTicker(action)
    if ActionWait(action) <= 0 then
        StopCooldownTicker(); return
    end
    if cooldownTicker or not (C_Timer and C_Timer.NewTicker) then return end
    local ticker
    ticker = C_Timer.NewTicker(1, function()
        if cooldownTicker ~= ticker then return end
        if state.routing.specialActionState ~= action or IsCombatLocked() then
            ClearActionCooldown()
        elseif ActionWait(action) > 0 then
            SetSpecialActionLabel(action, state.routing.specialActionPresented == true)
        else
            RefreshActionCooldown(action)
            NS.ApplySpecialAction(action)
        end
    end)
    cooldownTicker = ticker
end

local function ScheduleCooldownRefresh()
    local action = cooldownAction
    if not action or action ~= state.routing.specialActionState or not state.routing.specialActionPresented
        or state.routing.specialActionCasting or type(action.readCooldownEnd) ~= "function"
        or pendingCooldownRefresh or IsCombatLocked() then
        return
    end
    local function Refresh()
        if pendingCooldownRefresh ~= Refresh then return end
        pendingCooldownRefresh = nil
        if state.routing.specialActionState ~= action or state.routing.specialActionCasting or IsCombatLocked() then return end
        local previousEnd, previouslyHeld = cooldownEnd, cooldownHeld
        RefreshActionCooldown(action)
        if cooldownEnd ~= previousEnd or cooldownHeld ~= previouslyHeld then NS.ApplySpecialAction(action) end
    end
    pendingCooldownRefresh = Refresh
    ScheduleAfter(0, Refresh)
end

-- Removing the button does not end a cast the player already started.
-- Cast events and the click's safety timers release the planner.
function NS.DisarmSpecialActionButton()
    ClearActionCooldown()
    state.routing.pendingSpecialAction = nil
    if IsCombatLocked() then
        state.routing.pendingSpecialActionClear = true
        return
    end
    state.routing.pendingSpecialActionClear = nil
    ClearSecureActionAttributes()
    HideSpecialActionVisuals()
end

local function ApplyFunctionActionAttributes(btn, action)
    if type(btn) ~= "table" or type(action) ~= "table" or type(action.securePayload) ~= "function" then
        return false
    end
    local ok, attributes = pcall(action.securePayload)
    if not ok then
        if type(NS.Log) == "function" then
            NS.Log("Special action initfunc failed", tostring(attributes))
        end
        return false
    end
    if type(attributes) ~= "table" then
        if type(NS.Log) == "function" then
            NS.Log("Special action initfunc returned non-table", tostring(attributes))
        end
        return false
    end
    ClearSecureActionAttributes()
    for key, value in pairs(attributes) do
        btn:SetAttribute(key, value)
        activeSecureAttributeKeys[key] = true
    end
    return true
end

-- Apply a specialAction record. Combat-safe: defers protected attribute
-- writes when InCombatLockdown(). Non-secure route legs are ignored so
-- taxi/gossip/talk remain normal arrow targets.
function NS.ApplySpecialAction(action)
    if not action or not IsActionInActivationRange(action) then
        NS.DisarmSpecialActionButton()
        return
    end

    local isEquipmentAction = action.executionType == "equip" and tonumber(action.itemID) ~= nil
    local isFunctionAction = action.secureType == "function" and type(action.securePayload) == "function"
    local payloadAttr = SECURE_PAYLOAD_ATTR[action.secureType]
    if not isEquipmentAction and not isFunctionAction
        and (not payloadAttr or action.securePayload == nil or action.securePayload == "")
    then
        -- Defensive: secureType outside spell/item/toy/macro — treat as non-actionable.
        NS.DisarmSpecialActionButton()
        return
    end

    if IsCombatLocked() then
        state.routing.pendingSpecialAction = action
        state.routing.pendingSpecialActionClear = nil
        return
    end

    SelectActionCooldown(action)
    if ActionIsWaiting(action) then
        ClearSecureActionAttributes()
        ShowSecureActionVisuals(action)
        UpdateCooldownTicker(action)
        return
    end
    StopCooldownTicker()

    local btn = GetOrCreateSecureButton()
    if isEquipmentAction then
        ClearSecureActionAttributes()
        NS.SpecialActionShowActive(action)
        return
    end
    if isFunctionAction then
        if not ApplyFunctionActionAttributes(btn, action) then
            NS.DisarmSpecialActionButton()
            return
        end
        NS.SpecialActionShowActive(action)
        return
    end

    ClearSecureActionAttributes()

    -- Items: SecureCmdItemParse treats a bare numeric "item" attribute as a
    -- bag *slot*, which then crashes inside SecureTemplates' equippability
    -- check. Route itemIDs through a /use macro instead — works regardless
    -- of item caching, link availability, or bag location.
    if action.secureType == "item" then
        local itemID = tonumber(action.securePayload)
        if itemID then
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", "/use item:" .. itemID)
        else
            btn:SetAttribute("type", "item")
            btn:SetAttribute("item", tostring(action.securePayload))
        end
    elseif action.secureType == "toy" then
        local toyName = ResolveToyName(action.securePayload)
        if not toyName then
            if type(NS.Log) == "function" then
                NS.Log("Special action toy name unavailable", tostring(action.securePayload))
            end
            NS.DisarmSpecialActionButton()
            return
        end
        btn:SetAttribute("type", "toy")
        btn:SetAttribute("toy", toyName)
    else
        btn:SetAttribute("type", action.secureType)
        btn:SetAttribute(payloadAttr, action.securePayload)
    end
    if type(action.secureUnit) == "string" and action.secureUnit ~= "" then
        btn:SetAttribute("unit", action.secureUnit)
    end
    -- Do NOT touch the cast-freeze here. ApplySpecialAction is called
    -- from RecomputeCarrier on every backend-invalidation event (e.g.
    -- SPELL_UPDATE_COOLDOWN fired by the cast itself going on cooldown).
    -- Releasing the freeze here would cancel the very lock that PostClick
    -- just engaged and reopen the gate, causing the planner to swap the
    -- hearthstone leg for an alternative mid-cast. The freeze is owned
    -- by PostClick (engage) and the cast-end / safety-timer paths (release).
    NS.SpecialActionShowActive(action)
end

-- ============================================================
-- Combat re-arm + special-action cast tracking
-- ============================================================
--
-- The freeze itself is engaged by the PostClick hook on the secure button
-- (see GetOrCreateSecureButton). These events only handle release: we
-- capture castGUID at UNIT_SPELLCAST_START so a cast-end event releases
-- the freeze only for the cast that actually started after our click,
-- not for an unrelated /failed/ from a spell the player tries to queue
-- mid-cast.

local CAST_END_EVENTS = {
    UNIT_SPELLCAST_STOP         = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
    UNIT_SPELLCAST_SUCCEEDED    = true,
    UNIT_SPELLCAST_INTERRUPTED  = true,
    UNIT_SPELLCAST_FAILED       = true,
    UNIT_SPELLCAST_FAILED_QUIET = true,
}

combatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
combatFrame:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
combatFrame:RegisterEvent("PLAYER_LOGOUT")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
combatFrame:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
combatFrame:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    if event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
        ScheduleCooldownRefresh()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        StopCooldownTicker()
        pendingCooldownRefresh = nil
        if state.routing.specialActionPresented then
            state.routing.pendingSpecialAction = state.routing.specialActionState
            ResetSpecialActionPresentation()
            RestoreTomTomArrowVisuals()
            SetTomTomArrowStatusVisible(true)
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        local transaction = state.routing.equipmentTransaction
        if type(transaction) == "table" and transaction.restorePending then
            RestoreEquipmentTransaction(transaction)
        end
        local pending = state.routing.pendingSpecialAction
        if pending and pending == state.routing.specialActionState then
            state.routing.pendingSpecialAction = nil
            state.routing.pendingSpecialActionClear = nil
            if cooldownAction == pending then RefreshActionCooldown(pending) end
            NS.ApplySpecialAction(pending)
        elseif pending or state.routing.pendingSpecialActionClear then
            NS.DisarmSpecialActionButton()
        end
        if type(NS.FlushDeferredRouteBackendStateValidations) == "function" then
            NS.FlushDeferredRouteBackendStateValidations()
        end
        return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" then
        local transaction = state.routing.equipmentTransaction
        if type(transaction) == "table" and (tonumber(unit) == transaction.slot or tonumber(unit) == OFFHAND_SLOT) then
            ScheduleAfter(0, function() ConfirmEquipmentTransaction(transaction) end)
        end
        return
    end

    if event == "PLAYER_LOGOUT" then
        ClearActionCooldown()
        NS.CancelRouteEquipmentTransaction(nil, "logout")
        return
    end

    if unit ~= "player" then return end
    local routing = state.routing
    if event == "UNIT_SPELLCAST_SUCCEEDED"
        and not routing.specialActionCasting
        and type(spellID) == "number"
        and type(NS.NotifyRouteTravelSpellUsed) == "function"
    then
        NS.NotifyRouteTravelSpellUsed(spellID)
    end
    if not routing.specialActionCasting then return end

    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        -- Capture the castGUID of the cast that started after our PostClick.
        -- Cast-end events scope to this GUID so unrelated /failed/ events
        -- the player triggers (e.g. attempting another spell mid-cast)
        -- don't release the freeze prematurely.
        routing.specialActionCastStartSeen = true
        routing.specialActionCastGUID = castGUID
        return
    end

    if CAST_END_EVENTS[event] then
        local cachedGUID = routing.specialActionCastGUID
        -- cachedGUID == nil handles instant casts where SUCCEEDED fires
        -- without a preceding START (e.g. an instant teleport spell or toy).
        if cachedGUID == nil or cachedGUID == castGUID then
            ReleaseSpecialActionCastFreeze(event == "UNIT_SPELLCAST_SUCCEEDED" and "post_cast" or "cast_ended")
        end
    end
end)
