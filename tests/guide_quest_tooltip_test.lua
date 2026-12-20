local f = dofile("tests/daylight_fixture.lua")
dofile("integrations/guides/presentation.lua")
local common = AzerothWaypointNS.Internal.GuideTrackerViewer
common.Styles = {
    GetProviderKey = function(anchor) return anchor._awpGuideProvider end,
    StatusToRGB = function() return 1, 1, 1 end,
}
common.Controls = { SetStepCheckbox = function() end }
dofile("integrations/guides/viewer_quest_details.lua")
dofile("integrations/guides/viewer_render.lua")
local Q, render = common.QuestDetails, common.Render
local line, block = f.Frame(), f.Frame()
local lines, calls, shown = {}, 0, 0
local function add(_, text, right)
    lines[text] = (lines[text] or 0) + 1
    if text == TIME_REMAINING then assert(right == "13s") end
end
GameTooltip = {
    IsForbidden = function() return false end,
    SetOwner = function(self, owner)
        self.owner = owner; lines = {}
    end,
    IsOwned = function(self, owner) return self.owner == owner end,
    SetText = function(_, title) assert(title == "Quest A") end,
    AddLine = add,
    AddDoubleLine = add,
    SetItemByID = function(_, id)
        assert(id == 21); lines.item = 1
    end,
    SetHyperlink = function(_, link) lines[link] = 1 end,
    Show = function() shown = shown + 1 end,
    Hide = function(self) self.owner = nil end
}
ELITE, TIME_REMAINING = "Elite", "Time remaining"
SecondsToTime = function(seconds) return seconds .. "s" end
local hidden = {}
issecretvalue = function(v) return v == hidden end
canaccesstable = function(v) return not v.restricted end
local timers = { { questID = 33, questTimer = 100 }, { questID = 42, questTimer = 12.1 } }
C_QuestLog = {
    IsEliteQuest = function(id)
        assert(id == 42); return true
    end,
    GetQuestTimers = function()
        calls = calls + 1; return timers
    end,
}
local function wire(provider, row, resolve)
    render.ResetLineBindings(line)
    Q.BindRow(line, block, row, provider)
    render.WireTipTooltip(line, nil, row.tips, row.tooltipKind, row.tooltipID, resolve, row)
end
for _, provider in ipairs({ "apr", "zygor", "dugi", "rxp", "polestar", "wowpro", "questierouter", "beeline", "auroraguide" }) do
    local before = calls
    wire(provider, { questID = 42, text = "Quest A", kind = "goal" })
    assert(before == calls, "Quest timers were scanned during layout")
    assert(line:GetScript("OnEnter"), provider)(line)
    assert(lines[ELITE] == 1 and lines[TIME_REMAINING] == 1)
    line:GetScript("OnLeave")(line)
    render.FocusTooltip(line)
    render.FocusTooltip(line)
    assert(calls == before + 2 and lines[TIME_REMAINING] == 1)
    render.FocusTooltip(nil)
end
local s = { current = 1 }
Q.RegisterSource("apr", function() return s end)
wire("apr", { questID = 42, text = "Quest A", tips = { { text = ELITE } } },
    function() return nil, function(tip) tip:AddLine("APR objective") end end)
line:GetScript("OnEnter")(line)
assert(lines[ELITE] == 1 and lines[TIME_REMAINING] == 1 and lines["APR objective"] == 1)
s = { current = 2 }
line:GetScript("OnEnter")(line)
assert(not lines[TIME_REMAINING], "A stale row read quest details")
wire("rxp", { questID = 42, tooltipKind = "item", tooltipID = 21 })
line:GetScript("OnEnter")(line)
assert(lines.item and lines[ELITE] and lines[TIME_REMAINING])
local base = {}
s = { current = 2, rowTextSource = base, epoch = 3 }
wire("apr", { questID = 42, text = "Quest A" })
s = { current = 2, rowTextSource = base, epoch = 3 }
line:GetScript("OnEnter")(line)
assert(lines[TIME_REMAINING], "A progress-only update disabled the tooltip")
s.epoch = 4
line:GetScript("OnEnter")(line)
assert(not GameTooltip.owner)
wire("zygor", { questID = 42, text = "Quest A" }, function() return nil, nil, "quest:42" end)
C_QuestLog.ShouldDisplayTimeRemaining = function() return true end
line:GetScript("OnEnter")(line)
assert(lines["quest:42"] and not lines[ELITE] and not lines[TIME_REMAINING])
C_QuestLog.ShouldDisplayTimeRemaining = function() return false end
line:GetScript("OnEnter")(line)
assert(lines["quest:42"] and not lines[ELITE] and lines[TIME_REMAINING] == 1)
local before = calls
for _, row in ipairs({ { questIDs = { 42, 43 } }, { questID = 42, isScenario = true }, { questID = hidden },
    { questIDs = { restricted = true, 42 } }, { questIDs = hidden },
    { tooltipID = 21, tooltipKind = "item" }, { kind = "tip", questID = 42 } }) do
    wire("apr", row)
    render.FocusTooltip(line)
    render.FocusTooltip(nil)
    assert(calls == before, "Read a timer with no unambiguous quest")
end
wire("apr", { questID = 42, text = "Quest A" })
C_QuestLog.IsEliteQuest = function() return hidden end
local previous = shown
for _, bad in ipairs({ hidden, { restricted = true }, { hidden }, { { questID = hidden, questTimer = 42 } },
    { { questID = 42, questTimer = hidden } }, { { questID = 42, questTimer = 0 } },
    { { questID = 42, questTimer = math.huge } } }) do
    timers = bad
    line:GetScript("OnEnter")(line)
end
C_QuestLog.GetQuestTimers = function() error("unavailable") end
line:GetScript("OnEnter")(line)
C_QuestLog = nil
line:GetScript("OnEnter")(line)
assert(shown == previous and not GameTooltip.owner)
print("Quest timer, elite, hover, focus, restricted value and recycled row checks passed")
