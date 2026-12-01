-- ============================================================
-- Zygor profession goals
-- ============================================================
--
-- The row menu and action icon share the same native operation. Generic
-- Goal:OnClick also clears manual waypoints and cycles the map destination.

local NS = _G.AzerothWaypointNS
local P = {}
NS.Internal.ZygorProfessions = P

function P.Available(z, goal)
    if InCombatLockdown() then return false, "Profession actions are unavailable during combat." end
    if (goal.IsVisible and not goal:IsVisible()) or (goal.IsComplete and goal:IsComplete()) then
        return false, "The guide action changed."
    end
    if goal.action == "create" then
        local native = z.GOALTYPES and z.GOALTYPES.create
        if not (native and native.onclick and z.Professions and z.Professions.KnowsRecipe and z.Professions:KnowsRecipe(goal.spellid)) then
            return false, "Recipe is not learned."
        end
        return true
    end
    if not (C_TradeSkillUI and C_TradeSkillUI.OpenTradeSkill) then return false, "Profession is unavailable." end
    local id = goal.skillparent or goal.skill
    if goal.action == "openskill" then
        local skill = z.Professions and z.Professions:GetSkill(goal.tradeskill)
        id = skill and (skill.parentskillID or skill.skillID)
    end
    if type(id) ~= "number" or id <= 0 then return false, "Profession is unavailable." end
    return true, nil, id
end

function P.Run(z, goal)
    local available, reason, id = P.Available(z, goal)
    if not available then return false, reason end
    if goal.action == "create" then
        z.GOALTYPES.create.onclick(goal)
    elseif goal.skillparent and z.GOALTYPES and z.GOALTYPES[goal.action] and z.GOALTYPES[goal.action].onclick then
        z.GOALTYPES[goal.action].onclick(goal)
    else
        C_TradeSkillUI.OpenTradeSkill(id)
    end
    return true
end
