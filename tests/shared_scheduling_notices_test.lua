local timers, visible, shown, help = {}, {}, {}, false
_G.AzerothWaypointNS = { Internal = {} }
_G.C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay, fn } end }
_G.StaticPopupDialogs = {}
_G.StaticPopup_Visible = function(name) return visible[name] end
_G.StaticPopup_Show = function(name)
    visible[name] = true; shown[#shown + 1] = name; return {}
end
_G.AWPHelpFrame = { IsShown = function() return help end }
_G.InCombatLockdown = function() return false end
assert(loadfile("core/scheduling.lua"))()
local Scheduling = AzerothWaypointNS.Internal.Scheduling
local flushed, intent = 0, false
local queue = Scheduling.CreateCoalescer(function()
    flushed = flushed + 1; assert(intent)
end)
assert(queue:Request())
for _ = 1, 1000 do assert(not queue:Request()) end
intent = true
assert(#timers == 1, "Duplicates allocated timers")
timers[1][2](); assert(flushed == 1 and not queue.pending)
queue:Request(); queue:Cancel(); queue:Request()
timers[2][2](); assert(flushed == 1, "Cancelled callback executed newer work")
timers[3][2](); assert(flushed == 2)
timers = {}
assert(loadfile("interface/menus.lua"))()
assert(loadfile("interface/startup_notices.lua"))()
local N = AzerothWaypointNS.Internal.StartupNotices
help = true
local calls = 0
local function retry(attempt)
    if help then N.Retry(retry, attempt) else calls = calls + 1 end
end
retry(); retry()
assert(#timers == 1 and N.ShouldDefer("AWP_APPEARANCE_CHOICE"))
help = false; timers[1][2]()
assert(calls == 1)
visible.AWP_NATIVE_TRACKER_WARNING = true
assert(N.ShouldDefer("AWP_APPEARANCE_CHOICE") and not N.ShouldDefer("AWP_NATIVE_TRACKER_WARNING"))
help, timers = true, {}
retry()
local i = 1
while timers[i] do
    timers[i][2](); i = i + 1; assert(i <= 8)
end
assert(#timers == 7)
print("Coalescing, cancellation and non-overlap notice arbitration passed")
