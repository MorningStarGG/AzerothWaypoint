local f = dofile("tests/controller_fixture.lua")
local pad, nav = f.Pad, assert(rawget(_G, "SmartNavigation"))
local tracker = CreateFrame("Frame", nil, UIParent)
local guide = CreateFrame("Frame", nil, tracker)
guide.parentContainer = tracker
pad.RegisterWindow(guide, { manual = true, tracker = true })
local row = CreateFrame("Button", nil, guide)
local actions = 0
pad.RegisterControl(row, { id = "guide-row", more = function() actions = actions + 1 end })
f.active = tracker
nav:SelectButton(row)
f.Flush()
assert(pad.focus == row and pad.hint:IsShown() and f.overrides.PAD4)

local function Unexpected(_, method)
    error("AWP inspected a restricted object: " .. tostring(method), 2)
end

-- A secret reference cannot even be used to look up a method. The same
-- sentinel models a secret boolean returned by the client's access check.
local secret = setmetatable({}, { __index = Unexpected })
issecretvalue = function(value) return rawequal(value, secret) end
local function Deny(frame, result)
    frame.CanBeAccessedInContext = function() return result end
    frame.GetName, frame.GetParent, frame.IsVisible = Unexpected, Unexpected, Unexpected
end

local nativeQuest = CreateFrame("Button", nil, tracker)
local trade = CreateFrame("Frame", nil, UIParent)
local money = CreateFrame("Frame", nil, trade)
local gold = CreateFrame("EditBox", nil, money)
local silver = CreateFrame("EditBox", nil, money)
local copper = CreateFrame("EditBox", nil, money)
Deny(copper, false)
Deny(silver, secret)
Deny(money, false)
-- Even accessible foreign controls should cost only an identity lookup.
for _, control in ipairs({ nativeQuest, gold, silver, copper }) do
    control.GetParent, control.CanBeAccessedInContext = Unexpected, Unexpected
end
local function SelectNative(active, button)
    f.active = active
    nav:SelectButton(button)
    nav:TriggerEvent("SelectedButtonEnabledStateChanged")
    f.Flush()
    assert(f.selected == button and f.active == active)
end
SelectNative(tracker, nativeQuest)
assert(not pad.focus and not pad.hint:IsShown() and not f.overrides.PAD4)
local scans, writes, clears = f.scans, f.bindingWrites, f.bindingClears
local rebuilds, rebuild = 0, pad.Rebuild
pad.Rebuild = function(root)
    rebuilds = rebuilds + 1
    return rebuild(root)
end
for _, selection in ipairs({ gold, silver, copper, secret, copper }) do SelectNative(trade, selection) end
assert(rebuilds == 0 and scans == f.scans and writes == f.bindingWrites and clears == f.bindingClears)
pad.Rebuild = rebuild

-- A previously registered row can be recycled, detached, or become
-- inaccessible. Membership alone must never grant ownership or access.
row:SetParent(money)
SelectNative(trade, row)
assert(not pad.focus and not pad.Root(row) and not pad.CanFocus(row))
row:SetParent(guide)
Deny(money, secret)
local child = CreateFrame("Button", nil, money)
assert(not pad.Within(child, tracker) and not pad.CanFocus(child))
local wrapper = CreateFrame("Frame", nil, guide)
local wrapped = CreateFrame("Button", nil, wrapper)
wrapper.smartNavigationIgnored = true
assert(not pad.CanFocus(wrapped))
wrapper.smartNavigationIgnoredDontPropagate = true
assert(not pad.CanFocus(wrapper) and pad.CanFocus(wrapped))
local hiddenChild = CreateFrame("Button", nil, guide)
Deny(hiddenChild, secret)
hiddenChild.GetChildren = Unexpected
pad.Rebuild(guide)
assert(not pad.controls[hiddenChild])
f.active = money
pad.Diagnostics()

-- Neither global event may inspect the selection while input is disabled,
-- suspended for combat, or held by AWP's own modal.
local getCurrent = nav.GetCurrentButton
nav.GetCurrentButton = Unexpected
local function Notify()
    nav:TriggerEvent("SelectedButtonUpdated")
    nav:TriggerEvent("SelectedButtonEnabledStateChanged")
    f.Flush()
end
f.db.controllerEnabled = false; Notify(); f.db.controllerEnabled = true
f.combat = true; Notify(); f.combat = false
pad.modalActive = true; Notify(); pad.modalActive = nil
nav.GetCurrentButton = getCurrent

SelectNative(tracker, row)
assert(pad.focus == row and pad.hint:IsShown() and f.PressKey("PAD4") and actions == 1)
row:Disable()
Notify()
assert(not pad.focus and not f.overrides.PAD4, "An empty guide kept its disabled selection active")
row:Enable()
Notify()
assert(pad.focus == row and actions == 1 and f.PressKey("PAD4") and actions == 2)
print("Restricted trade fields, native quest rows, redocking, disabled controls and guide re-entry: passed")
