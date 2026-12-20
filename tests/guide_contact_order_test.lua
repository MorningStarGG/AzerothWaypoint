-- Read what the Tracker Viewer actually renders. A correct arrow title or
-- quest ID alone cannot detect a contact printed below its quest.
local fixture = dofile("tests/guide_parity/fixture.lua")
local adapters = dofile("tests/guide_parity/native_adapters.lua")
local handoff = dofile("tests/guide_parity/recommendation_handoff.lua")
local sources = {
    apr = "APRProvider",
    wowpro = "WoWProProvider",
    rxp = "RXPProvider",
    polestar = "PolestarProvider",
    questierouter = "QuestieRouterProvider"
}
local name = "Sergra Darkthorn"
local function scenario(kind)
    return {
        current = 1,
        stop = {
            kind = kind,
            structuredSubject = true,
            npc = name,
            quests = {
                { id = 844, name = "Plainstrider Menace", state = kind == "accept" and "available" or "ready" },
            }
        }
    }
end

local function check(section, questID, key)
    local function isContact(text)
        return text == name or text == "Talk to " .. name or text == "Turn in to " .. name
    end
    local contacts = isContact(section.title) and 1 or 0
    for _, row in ipairs(section.rows) do
        if row.questID == questID and row.kind == "goal" then
            assert(contacts == 1, key .. " expected one preceding contact for quest " .. questID)
            return
        end
        if isContact(row.text) then
            contacts = contacts + 1
            if row.contactID then
                assert(row.role == "heading" and row.hideActions and not row.questID and not row.objectiveKey,
                    key .. " presentation heading owns a quest action")
            end
        end
    end
    error(key .. " missing a quest row for " .. questID)
end

local function verify(key, kind, client)
    -- Release the previous native fixture before loading another guide's
    -- engine and replacing its private state in this Lua 5.1 process.
    collectgarbage("collect")
    local case = scenario(kind)
    local f = fixture.setup(client, case)
    local target = adapters[key](f, case, client)
    assert(target, client .. "/" .. key .. "/" .. kind .. " did not publish a target")
    local internal = f.NS.Internal
    local id = case.stop.quests[1].id
    local section
    if key == "zygor" then
        f.load("integrations/guides/viewer_styles")
        f.load("integrations/guides/zygor/viewer/shared")
        section = { rows = {} }
        internal.ZygorTrackerViewer.IterateRenderableGoalLines(f.native.runtime.CurrentStep,
            function(goal, text, _, rowKind)
                table.insert(section.rows, { text = text, kind = rowKind, questID = goal.questid })
            end, true)
    elseif key == "dugi" then
        section = internal.DugiPresentation.ResolveStep(f.native.runtime, 1)
    else
        local api = internal[sources[key]]
        if key == "apr" or key == "wowpro" then
            local first = api.GetSnapshot().steps[1].rows[1]
            assert(first.questID == id and first.kind == "goal", key .. " inferred a contact from a note alone")
            if key == "apr" then
                local step = APR:GetStep(1)
                step.RaidIcon = { { questID = id + 1, npcID = 1141 }, { questID = id, npcID = 1141, objectiveIndex = 1 } }
                APRData.NPCList = { [1141] = name }
                APR.settings = { profile = { currentStepShow = false } }
                api.RefreshNow()
                assert(api.GetSnapshot().steps[1].rows[1].questID == id,
                    "APR borrowed a marker from another quest or objective")
                table.insert(step.RaidIcon, { questID = id, npcID = 1141 })
                APR.settings.profile.currentStepShow = true
            else
                WoWPro.target = { [1] = "Someone else" }
                api.RefreshNow()
                assert(api.GetSnapshot().steps[1].rows[1].questID == id, "WoWPro borrowed a nearby target")
                WoWPro.target[1] = name
            end
            api.RefreshNow()
            assert(not api.lastError, api.lastError)
        end
        section = api.GetSnapshot().steps[1]
        -- For RestedXP the normal step has no visible section title. Only a
        -- sticky step promotes its title into its own Tracker Viewer block.
        if key == "rxp" then section = { rows = section.rows } end
    end
    check(section, id, client .. "/" .. key .. "/" .. kind)
end

for _, kind in ipairs({ "accept", "turnin" }) do
    for _, client in ipairs({ "retail", "forever" }) do
        for _, key in ipairs({ "zygor", "dugi", "rxp", "apr", "wowpro" }) do verify(key, kind, client) end
    end
    for _, key in ipairs({ "polestar", "questierouter" }) do verify(key, kind, "forever") end
    for _, key in ipairs({ "beeline", "auroraguide" }) do
        local case = scenario(kind)
        case.stop.quests[2] = { id = 842, name = "Crossroads Conscription", state = case.stop.quests[1].state }
        handoff(key, case, function(snapshot, quest) check(snapshot.steps[1], quest.id, key) end)
    end
end
print("Tracker Viewer contact and quest order verified across nine native providers on their supported clients")
