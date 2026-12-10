-- ============================================================
-- RestedXP guide actions
-- ============================================================
--
-- Reads RestedXP action frames and target actions for the shared guide action
-- controls.

local NS = _G.AzerothWaypointNS
local A = NS.Internal.GuideTrackerViewer.GuideActions
local API = NS.Internal.RXPProvider

-- RestedXP owns widget creation. Resolve the live widgets on refresh so a
-- window created after login or rebuilt by RestedXP is picked up immediately.
local function ActionWindows()
    local runtime = API.GetRuntime()
    if runtime then
        return runtime.activeItemWindow, runtime.targeting and runtime.targeting.activeTargetWindow
    end
end

local function Identity()
    local s = API.GetSnapshot()
    local r = API.GetRuntime()
    local g = r and r.currentGuide
    if s and s.state == "ready" and g and type(g.group) == "string" and type(g.name) == "string" then
        return g.group .. "||" .. g.name, NS.Internal.RXPPresentation.Call(r, "GetGuideProgress")
    end
end
local function Frames()
    local items, targets = ActionWindows()
    local out = {}
    A.AppendNativeControls(out, items and items.frame)
    A.AppendNativeControls(out, targets and targets.frame)
    return out
end

local pingSuffix = { Assist = " (Assist ping)", Attack = " (Attack ping)", Warning = " (Warning ping)" }

local function Target(builder, button, category, owner)
    if not A.IsNativeVisible(button) then return end
    local name = button.targetData and NS.Internal.GuideSourceRuntime.Scalar(button.targetData.name)
    if type(name) ~= "string" then name = nil end
    local macro = NS.Internal.GuideSourceRuntime.Scalar(button:GetAttribute("macrotext"))
    -- Only RXP's exact unmarked target action is a standard target binding.
    -- Marking, callbacks and any other procedure retain the native helper.
    if name and not button:GetScript("PreClick") and not button:GetScript("PostClick")
        and macro == "/cleartarget\n/targetexact " .. name then
        builder:Emit("target", category, name, "Target " .. name, nil, owner, button, nil, button.icon)
    else
        -- The prepared binding already reflects RXP's settings and party role.
        local command, ping
        if type(macro) == "string" then
            command, ping = macro:match("^(.*)\n/ping %[@target,exists%] (%a+)$")
        end
        command = pingSuffix[ping] and command or macro
        local followUnit = type(command) == "string" and
        command:match("^/cleartarget\n/target %[@(party%d+)%]\n/follow %1$")
        local label = followUnit and (name and "Follow " .. name or "Follow Party Leader")
            or name and "Target " .. name or "RestedXP target helper"
        if pingSuffix[ping] then label = label .. pingSuffix[ping] end
        A.Native(builder, button, category, owner, label)
    end
end
A.Register("rxp", {
    stepActions = true,
    identity = Identity,
    subscribe = API.Subscribe,
    frames = Frames,
    describe = function()
        local s = API.GetSnapshot(); return s and s.title, s and s.current
    end,
    collect = function()
        local guide, index = Identity()
        local builder = A.CreateBuilder("rxp", guide, index)
        local items, targets = ActionWindows()
        if items then
            for _, button in ipairs(items.buttonList) do
                A.Native(builder, button, button.macro and "helpers" or button.spell and "spells" or "items", index,
                    button.name)
            end
        end
        if targets then
            for _, button in ipairs(targets.friendlyTargetButtons) do Target(builder, button, "friendly", index) end
            for _, button in ipairs(targets.enemyTargetButtons) do Target(builder, button, "hostile", index) end
        end
        return builder:Finish()
    end,
    install = function()
        local native = API.GetRuntime()
        A.Observe("rxp", native, "UpdateItemFrame")
        A.Observe("rxp", native and native.targeting, "UpdateTargetFrame")
    end,
})
