-- Standalone Lua 5.1 fixture test for AWP's equip/use/restore transaction.

local function expect(value, message)
    if not value then error(message or "expectation failed", 2) end
end

local inventory = { [13] = 111 }
local combat = false
local eventFrame

local function region()
    local object = {}
    local noop = function() end
    for _, name in ipairs({
        "SetAllPoints", "SetPoint", "SetTexture", "SetAtlas", "SetBlendMode", "SetWidth", "SetHeight",
        "SetScale", "Show", "Hide", "SetFontObject", "SetJustifyH", "SetShown",
        "SetAlpha",
    }) do object[name] = noop end
    object.SetText = function(self, value) self.text = value end
    object.GetText = function(self) return self.text or "Route" end
    object.IsVisible = function() return true end
    return object
end

local function frame()
    ---@type table<string, table|function>
    local object = { hooks = {}, scripts = {}, attributes = {}, events = {} }
    local noop = function() end
    for _, name in ipairs({
        "SetSize", "Hide", "Show", "RegisterForClicks", "SetFrameStrata", "SetHighlightTexture",
        "ClearAllPoints", "SetParent", "SetPoint", "SetScale", "SetFrameLevel",
        "RegisterUnitEvent", "SetAlpha",
    }) do object[name] = noop end
    object.CreateTexture = function() return region() end
    object.CreateFontString = function(self)
        self.label = region()
        return self.label
    end
    object.RegisterEvent = function(self, name) self.events[name] = true end
    object.UnregisterEvent = function(self, name) self.events[name] = nil end
    object.HookScript = function(self, name, fn) self.hooks[name] = fn end
    object.SetScript = function(self, name, fn) self.scripts[name] = fn end
    object.GetScript = function(self, name) return self.scripts[name] end
    object.SetAttribute = function(self, key, value)
        assert(not combat, "secure payload changed during combat")
        self.attributes[key] = value
    end
    object.GetFrameLevel = function() return 1 end
    object.GetEffectiveScale = function() return 1 end
    object.GetCenter = function() return 100, 100 end
    object.GetBottom = function() return 80 end
    object.GetRight = function() return 120 end
    return object
end

_G.UIParent = frame()
_G.RegisterStateDriver = function(btn, _, rule)
    assert(not combat); btn.visibility = rule
end
_G.UnregisterStateDriver = function(btn)
    assert(not combat); btn.visibility = nil
end
_G.InCombatLockdown = function() return combat end
_G.C_CVar = { GetCVarBool = function() return false end }
_G.C_Item = {
    GetItemInfoInstant = function(itemID)
        if itemID == 222 then return itemID, nil, nil, "INVTYPE_TRINKET" end
    end,
    EquipItemByName = function(itemID, slot) inventory[slot] = itemID end,
    GetItemIconByID = function() return 12345 end,
}
_G.GetInventoryItemID = function(_, slot) return inventory[slot] end
_G.PickupInventoryItem = function(slot) inventory[slot] = nil end
_G.PutItemInBackpack = function() end
_G.CreateFrame = function()
    local created = frame()
    if not eventFrame then eventFrame = created end
    return created
end

local record = { _routeAcceptedPlanGeneration = 3 }
local advanced = 0
local after = function(_, fn) fn() end
_G.AzerothWaypointNS = {
    State = {},
    After = function(delay, fn) after(delay, fn) end,
    GetDB = function() return {} end,
    GetTomTomArrow = function()
        local arrow = frame()
        arrow.title = region()
        return arrow
    end,
    SuppressTomTomArrowDisplay = function() end,
    GetActiveAuthorityRecord = function() return record end,
    GetRouteSpecialActionIdentity = function() return "equip/222" end,
    AdvanceActiveRouteAction = function(identity, generation)
        if identity == "equip/222" and generation == 3 then
            advanced = advanced + 1; return true
        end
        return false
    end,
    FlushDeferredRouteBackendStateValidations = function() end,
    FlushDeferredRouteActionRefresh = function() end,
}

assert(loadfile("bridge/routing/special_actions.lua"))()
local NS = _G.AzerothWaypointNS
local event = eventFrame.scripts.OnEvent
local equipAction = {
    executionType = "equip",
    itemID = 222,
    semanticKind = "equip",
    activationMode = "portable",
    routeDependency = { kind = "item", id = 222 },
    name = "Equip teleport trinket",
}
local useAction = {
    secureType = "item", securePayload = 222, routeDependency = { kind = "item", id = 222 },
}

NS.State.routing.specialActionState = equipAction
NS.ApplySpecialAction(equipAction)
local button = NS.GetSpecialActionButton()
button.hooks.OnClick(button, "LeftButton", false)
expect(inventory[13] == 222 and advanced == 1, "equip was not confirmed and advanced exactly once")
expect(NS.IsRouteEquipmentTransactionActive(), "transaction ended before the item-use leg")
event(eventFrame, "PLAYER_EQUIPMENT_CHANGED", 13)
expect(advanced == 1 and inventory[13] == 222, "A repeated equip event advanced or ended the transaction")
expect(NS.SyncRouteEquipmentTransaction(record, useAction) == false, "item-use leg did not retain transaction")
NS.SyncRouteEquipmentTransaction(record, nil)
expect(inventory[13] == 111 and not NS.IsRouteEquipmentTransactionActive(), "prior equipment was not restored")

inventory[13] = 111
NS.State.routing.specialActionState = equipAction
NS.ApplySpecialAction(equipAction)
button.hooks.OnClick(button, "LeftButton", false)
inventory[13] = 333
event(eventFrame, "PLAYER_EQUIPMENT_CHANGED", 13)
expect(inventory[13] == 333 and not NS.IsRouteEquipmentTransactionActive(),
    "Manual equipment change was overwritten or kept the transaction locked")

inventory[13] = 111
NS.State.routing.specialActionState = equipAction
NS.ApplySpecialAction(equipAction)
button.hooks.OnClick(button, "LeftButton", false)
combat = true
expect(NS.SyncRouteEquipmentTransaction(record, nil) == false and inventory[13] == 222,
    "restoration was not deferred during combat")
combat = false
eventFrame.scripts.OnEvent(eventFrame, "PLAYER_REGEN_ENABLED")
expect(inventory[13] == 111 and not NS.IsRouteEquipmentTransactionActive(), "combat-deferred restoration failed")

-- Clearing the route removes the button while the player's actual cast continues.
local timers, refreshes = {}, 0
after = function(delay, fn) timers[delay] = fn end
NS.ScheduleActiveRouteRefresh = function() refreshes = refreshes + 1 end
local routing = NS.State.routing
local function travelClick()
    routing.specialActionState = useAction
    NS.ApplySpecialAction(useAction)
    button.hooks.OnClick(button, "LeftButton", false)
    assert(routing.specialActionCasting)
end
travelClick()
event(eventFrame, "UNIT_SPELLCAST_START", "player", "travel-1")
routing.specialActionState = nil
NS.DisarmSpecialActionButton()
expect(routing.specialActionCasting and not routing.specialActionPresented and not button.attributes.type,
    "route teardown released the live travel cast")
event(eventFrame, "UNIT_SPELLCAST_FAILED", "player", "another-spell")
expect(routing.specialActionCasting and refreshes == 0, "unrelated cast ended travel")
event(eventFrame, "UNIT_SPELLCAST_SUCCEEDED", "player", "travel-1")
expect(not routing.specialActionCasting and refreshes == 1, "travel completion did not release planning once")
local oldTimeout = timers[30]
travelClick()
NS.DisarmSpecialActionButton()
oldTimeout()
expect(routing.specialActionCasting, "old timeout released the next click")
timers[2]()
expect(not routing.specialActionCasting and refreshes == 2, "a click without a cast kept planning frozen")

routing.specialActionState = useAction
NS.ApplySpecialAction(useAction)
assert(button.visibility == "[combat] hide, show")
combat = true
event(eventFrame, "PLAYER_REGEN_DISABLED")
assert(not routing.specialActionPresented and routing.pendingSpecialAction == useAction)
routing.specialActionState = nil
NS.DisarmSpecialActionButton()
combat = false
event(eventFrame, "PLAYER_REGEN_ENABLED")
assert(not button.attributes.type and not button.visibility and not routing.pendingSpecialAction)

-- The last charge can disappear while the transporter stays in the bag.
do
    local charged = {
        secureType = "item",
        securePayload = 222,
        routeDependency = { kind = "item", id = 222, requiresCharges = true }
    }
    local available = true
    NS.RouteItemHasCharges = function(id)
        assert(id == 222); return available
    end
    assert(not eventFrame.events.BAG_UPDATE_DELAYED)
    routing.specialActionState = charged
    NS.ApplySpecialAction(charged)
    assert(button.attributes.macrotext == "/use item:222" and eventFrame.events.BAG_UPDATE_DELAYED)
    available = false
    event(eventFrame, "BAG_UPDATE_DELAYED")
    assert(not button.attributes.type and not routing.specialActionPresented)
    available = true
    event(eventFrame, "BAG_UPDATE_DELAYED")
    assert(button.attributes.macrotext == "/use item:222" and routing.specialActionPresented)
    routing.specialActionState = nil
    NS.DisarmSpecialActionButton()
    assert(not eventFrame.events.BAG_UPDATE_DELAYED)
end

do
    local now, reads, tickerCount, refreshCount = 100, 0, 0, 0
    ---@type number|nil
    local deadline = 110
    local tick, ticker, refresh
    _G.GetTime = function() return now end
    after = function(delay, fn)
        assert(delay == 0); refresh, refreshCount = fn, refreshCount + 1
    end
    _G.C_Timer = {
        NewTicker = function(seconds, callback)
            assert(seconds == 1)
            tickerCount = tickerCount + 1
            ticker = { Cancel = function(self) self.cancelled = true end }
            tick = callback
            return ticker
        end
    }
    local function Show(action)
        routing.specialActionState = action
        NS.ApplySpecialAction(action)
    end
    local waiting = {
        secureType = "item",
        securePayload = 222,
        name = "Use teleport trinket",
        readCooldownEnd = function()
            assert(not combat)
            reads = reads + 1
            return deadline
        end
    }
    Show(waiting)
    assert(not button.attributes.type and reads == 1 and tickerCount == 1)
    assert(button.label:GetText() == "Wait 0:10, then Use teleport trinket")
    for _ = 1, 32 do NS.ApplySpecialAction(waiting) end
    now = now + 1
    tick()
    assert(reads == 1 and tickerCount == 1 and refreshes == 2)
    assert(button.label:GetText() == "Wait 0:09, then Use teleport trinket")
    assert(eventFrame.events.BAG_UPDATE_COOLDOWN and not eventFrame.events.SPELL_UPDATE_COOLDOWN,
        "The selected item subscribed to unrelated cooldown events")
    deadline = 113
    for _ = 1, 32 do event(eventFrame, "BAG_UPDATE_COOLDOWN") end
    assert(refresh and reads == 1 and refreshCount == 1)
    refresh()
    assert(reads == 2 and tickerCount == 1, "Cooldown events did not coalesce")
    now = 110
    tick()
    assert(reads == 2 and not button.attributes.type, "The old deadline armed the extended action")

    deadline, now = nil, 113
    tick()
    assert(reads == 3 and ticker.cancelled and not button.attributes.type, "Unknown expiry armed the action")
    assert(button.label:GetText() == "Use teleport trinket")
    deadline = 0
    event(eventFrame, "BAG_UPDATE_COOLDOWN")
    refresh()
    assert(reads == 4 and button.attributes.macrotext == "/use item:222")
    deadline = 125
    event(eventFrame, "BAG_UPDATE_COOLDOWN")
    refresh()
    assert(reads == 5 and tickerCount == 2 and not button.attributes.type)

    local beforeCombat = tick
    combat = true
    event(eventFrame, "PLAYER_REGEN_DISABLED")
    beforeCombat()
    event(eventFrame, "BAG_UPDATE_COOLDOWN")
    assert(ticker.cancelled and reads == 5)
    combat, deadline, now = false, 0, 123
    event(eventFrame, "PLAYER_REGEN_ENABLED")
    assert(reads == 6 and button.attributes.macrotext == "/use item:222", "Combat exit did not reread readiness")

    deadline = 129
    event(eventFrame, "BAG_UPDATE_COOLDOWN"); refresh()
    local oldTick, oldTicker = tick, ticker
    event(eventFrame, "BAG_UPDATE_COOLDOWN")
    local staleRefresh = refresh
    Show({ secureType = "item", securePayload = "item:6948" })
    staleRefresh(); oldTick()
    assert(oldTicker.cancelled and button.attributes.item == "item:6948" and reads == 7,
        "A retired cooldown affected the replacement action")
    Show(waiting)
    assert(reads == 8 and not button.attributes.type)
    NS.DisarmSpecialActionButton()
    tick()
    assert(ticker.cancelled and reads == 8 and not button.attributes.type and refreshes == 2,
        "Clearing a wait left work behind or requested a route")
    assert(not eventFrame.events.BAG_UPDATE_COOLDOWN, "Clearing a wait left its event subscription")

    local readable = true
    C_Item.GetItemCooldown = function(id)
        assert(id == 222); return readable and 120 or {}, 9
    end
    assert(NS.ReadTravelCooldownDeadline("item", 222) == 129)
    C_Spell = { GetSpellCooldown = function() return { startTime = 123, duration = 1.5 } end }
    assert(NS.ReadTravelCooldownDeadline("spell", 193753) == 0)
    readable = false
    assert(NS.ReadTravelCooldownDeadline("item", 222) == nil)
end

print("equipment_action_test: ok")
