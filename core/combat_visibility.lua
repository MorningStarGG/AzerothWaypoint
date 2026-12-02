-- ============================================================
-- World overlay combat visibility
-- ============================================================
--
-- The event state also covers the start of combat before lockdown changes.
-- TomTom and the secure travel button manage their own visibility.

local NS = _G.AzerothWaypointNS
local combatEventActive

function NS.IsWorldOverlayCombatHidden()
    return NS.ShouldHideWorldOverlayInCombat() and (combatEventActive
        or InCombatLockdown() == true or UnitAffectingCombat("player") == true)
end

function NS.SetWorldOverlayCombatActive(active)
    if combatEventActive == active then return end
    combatEventActive = active
    if not NS.ShouldHideWorldOverlayInCombat() then return end
    if active then
        NS.RefreshWorldOverlay()
    else
        NS.After(0, NS.RefreshWorldOverlay)
    end
end

local _, private = ...
if private and private.finishLoadGroup then private.finishLoadGroup("Core and appearance") end
