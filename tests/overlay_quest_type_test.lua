local secret = {}
_G.issecretvalue = function(value) return value == secret end
_G.Enum = {
    QuestClassification = {
        Important = 0, Legendary = 1, Campaign = 2, Meta = 4, Recurring = 5, Normal = 7, WorldQuest = 10,
    },
    QuestFrequency = { Default = 0, Daily = 1, Weekly = 2, ResetByScheduler = 3 },
}

local classifications, ready, active, repeatable = {}, {}, {}, {}
local indices, rows, zygor = {}, {}, nil
local indexReads, rowReads = 0, 0
_G.C_QuestInfoSystem = { GetQuestClassification = function(id) return classifications[id] end }
_G.C_QuestLog = {
    GetLogIndexForQuestID = function(id)
        indexReads = indexReads + 1
        return indices[id]
    end,
    GetInfo = function(index)
        rowReads = rowReads + 1
        return rows[index]
    end,
    ReadyForTurnIn = function(id) return ready[id] end,
    IsOnQuest = function(id) return active[id] end,
    IsRepeatableQuest = function(id) return repeatable[id] end,
}

local overlay = { questTypeDetailsCache = {} }
_G.AzerothWaypointNS = { Internal = { WorldOverlay = overlay }, ZGV = function() return zygor end }
assert(loadfile("core/quest_data.lua"))()
assert(loadfile("world_overlay/assets/quest_type.lua"))()

local function SetFrequency(id, index, frequency)
    indices[id] = index
    rows[index] = { questID = id, frequency = frequency }
end

local function ExpectType(id, expectedType, expectedSource, expectedStatus)
    local details = overlay.ResolveQuestTypeDetails(id)
    assert(details.typeKey == expectedType and details.typeSource == expectedSource
        and details.statusPrefix == expectedStatus,
        ("Quest %d expected %s/%s/%s, got %s/%s/%s"):format(id, expectedType, expectedSource, expectedStatus,
            details.typeKey, details.typeSource, details.statusPrefix))
end

local frequencySource = "blizzard-quest-log-frequency"
local frequency = Enum.QuestFrequency
classifications[100] = Enum.QuestClassification.Normal
active[100], repeatable[100], ready[200] = true, true, true
SetFrequency(100, 2, frequency.Daily)
SetFrequency(200, 3, frequency.Weekly)
ExpectType(100, "Daily", frequencySource, "Incomplete")
ExpectType(200, "Weekly", frequencySource, "Complete")
ExpectType(100, "Daily", frequencySource, "Incomplete")
assert(indexReads == 2 and rowReads == 2, "Cached quest type reread the quest log")

local classificationsToPreserve = { "Campaign", "Important", "Legendary", "Meta", "Recurring", "WorldQuest" }
for i, class in ipairs(classificationsToPreserve) do
    local id = 300 + i
    classifications[id] = Enum.QuestClassification[class]
    SetFrequency(id, 10 + i, frequency.Daily)
    ExpectType(id, class, "blizzard-classification", "Available")
end
zygor = {
    dailyQuests = { [400] = true },
    QuestDB = { GuideForQuest = { [401] = { "DAILIES\\Weekly Quests" } } },
}
SetFrequency(400, 20, frequency.Weekly)
SetFrequency(401, 21, frequency.Daily)
ExpectType(400, "Daily", "zygor-daily", "Available")
ExpectType(401, "Weekly", "zygor-weekly", "Available")
assert(indexReads == 2 and rowReads == 2, "Higher-priority types read quest-log frequency")
zygor = nil

ExpectType(500, "Default", "default", "Available")
SetFrequency(500, 30, frequency.Weekly)
active[500] = true
ExpectType(500, "Default", "default", "Available")
overlay.InvalidateQuestTypeDetailsCache(500)
ExpectType(500, "Weekly", frequencySource, "Incomplete")

indices[501], indices[502], indices[503], indices[504] = secret, 0, 30, 31
rows[31] = secret
SetFrequency(505, 32, secret)
SetFrequency(506, 33, frequency.Default)
SetFrequency(507, 34, frequency.ResetByScheduler)
indices[508] = 999
indices[509], rows[35] = 35, { questID = secret, frequency = frequency.Daily }
for id = 501, 509 do ExpectType(id, "Default", "default", "Available") end

repeatable[510] = true
SetFrequency(510, 36, frequency.ResetByScheduler)
ExpectType(510, "Repeatable", "blizzard-repeatable", "Available")
SetFrequency(511, 37, frequency.Daily)
C_QuestLog.GetInfo = function() error("Quest log unavailable") end
ExpectType(511, "Default", "default", "Available")
overlay.InvalidateQuestTypeDetailsCache(511)
C_QuestLog.GetInfo = nil
ExpectType(511, "Default", "default", "Available")
overlay.InvalidateQuestTypeDetailsCache(511)
C_QuestLog.GetLogIndexForQuestID = nil
ExpectType(511, "Default", "default", "Available")

print("Overlay quest types preserve precedence and cache safe daily and weekly frequencies")
