-- ============================================================
-- Walking leg descriptions
-- ============================================================
--
-- Builds walking instructions from planner metadata and the live route
-- destination. Display text stays separate from navigation fingerprints.

local NS = _G.AzerothWaypointNS
NS.Internal = NS.Internal or {}
local Display = {}
NS.Internal.RouteWalkingPresentation = Display

function Display.Describe(leg, mode, endpoint, name, instruction, mounted)
    leg.walkingDescription = {
        mode = mode, endpoint = endpoint, name = name, instruction = instruction, mounted = mounted,
    }
end

local function Final(leg, description)
    local endpoint = description.endpoint
    return leg.routeLegKind == "destination" or endpoint and endpoint.routeLegKind == "destination"
end

function Display.Resolve(record, leg, guideSnapshot)
    local description = leg and leg.walkingDescription
    local destination = leg and leg.routeLegKind == "destination"
    if not description or destination and description.mode ~= "swim" then return end
    local common = NS.Internal.GuidePresentation
    local target = record.target or record
    local identity = record.identity or record.meta and record.meta.identity
    local corpse = identity and identity.destinationKind == "corpse"
    local context = guideSnapshot and guideSnapshot.destinationPurpose and guideSnapshot or target
    local questID = record.manualQuestID or record.meta and record.meta.manualQuestID
    local quest = not corpse and questID and NS.ResolveQuestPresentation and
        NS.ResolveQuestPresentation(questID, record.title, record)
    local purpose
    if not corpse then
        purpose = common.NormalizeText(context.destinationPurpose)
            or quest and quest.title or common.NormalizeText(record.title or target.title)
    end
    local name = description.name
    local final = Final(leg, description)
    if final then
        name = corpse and "your corpse" or context.destinationName or name
        if not name and not questID and record.authority ~= "guide" and record.type ~= "guide" then name = purpose end
    else
        name = name or description.endpoint and description.endpoint.destinationName
    end
    local old = leg._walkingDisplay
    local action = context.destinationAction or quest and quest.action
    local step = target.guideStepIdentity
    if old and old.mode == description.mode and old.instruction == description.instruction and old.final == final
        and old.destination == destination
        and old.name == name and old.purpose == purpose
        and old.action == action and old.step == step and old.approach == leg.guideApproach
        and old.mounted == description.mounted then
        return old.value
    end
    local title = description.instruction
    if not title then
        local prefix = leg.guideApproach and "Follow the approach" or description.mode == "road" and "Follow the road" or
            description.mode == "crossing" and "Follow the crossing" or "Follow the path"
        if description.mode == "swim" then
            title = name and "Swim toward " .. name or "Swim along the path"
        elseif description.mounted and name then
            title = "Ride to " .. name
        elseif description.mounted then
            title = description.mode == "road" and "Ride along the road" or "Ride along the path"
        elseif name then
            title = prefix .. " toward " .. name
        elseif final and (action == "accept" or action == "turnin") then
            title = prefix .. " to the quest giver"
        else
            title = prefix
        end
    end
    local subtext = purpose
    if common.SameText(title, purpose) or common.SameText(name, purpose) then subtext = nil end
    -- Keep a final quest/corpse/destination title and icon, with the swimming
    -- instruction underneath it until the player reaches that destination.
    if destination then
        subtext, title = name and "Swim to " .. name or "Swim to the destination", nil
        if description.instruction then subtext = description.instruction end
    end
    local value = { title = title, subtext = subtext }
    leg._walkingDisplay = {
        mode = description.mode,
        instruction = description.instruction,
        final = final,
        destination = destination,
        name = name,
        purpose = purpose,
        action = action,
        step = step,
        approach = leg.guideApproach,
        mounted = description.mounted,
        value = value
    }
    return value
end
