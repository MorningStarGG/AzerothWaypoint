-- Exercise the same profile, row projection and header binding used by the Viewers.
_G.AzerothWaypointNS = { IsWoWForever = function() return true end }
for _, file in ipairs({ "core/core", "core/routing_backends", "core/db_defaults", "core/db",
    "core/guide_settings", "integrations/guides/presentation", "integrations/guides/viewer_render" }) do
    assert(loadfile(file .. ".lua"))()
end
local NS = AzerothWaypointNS
local P, render = NS.Internal.GuidePresentation, NS.Internal.GuideTrackerViewer.Render
local get, set = NS.GetGuideTrackerViewerSettings, NS.SetGuideTrackerViewerProviderSetting
for _, provider in ipairs(NS.Constants.GUIDE_PROVIDERS) do
    assert(get(provider.key).inlineTips == true)
end
assert(not set("zygor", "inlineReasons", false))
local zygor = get("zygor")
local owner = { questID = 42, text = "Accept the quest", objectiveKey = "accept", interaction = {} }
local contact = { text = "Talk to the lookout", role = "heading" }
local tip, warning = { text = "Take the shortcut" }, { text = "Danger ahead", purpose = "warning" }
owner.tips = { tip, warning }
local rows = P.GroupTipRows({ contact, owner, { text = "Near your next stop", sectionGuidance = "reason", purpose = "reason" } })
for mask = 0, 7 do
    local notes, warnings, reasons = mask % 2 == 0, math.floor(mask / 2) % 2 == 0, mask < 4
    assert(set("auroraguide", "inlineTips", notes))
    assert(set("auroraguide", "inlineWarnings", warnings))
    assert(set("auroraguide", "inlineReasons", reasons))
    local settings = get("auroraguide")
    local result, section = P.ViewerRows(rows, settings)
    assert(result[1] == rows[1] and result[2].interaction == owner.interaction and result[2].questID == 42)
    assert(#result == 2 + (notes and 1 or 0) + (warnings and 1 or 0) + (reasons and 1 or 0))
    assert((section ~= nil) == (not reasons) and (not section or section[1] == rows[#rows]))
    if not warnings then
        assert(result[2].text == owner.text .. " (details)")
    elseif not notes then
        assert(result[2].text == owner.text .. " (1 tip)")
    else
        assert(result[2] == rows[2])
    end
    assert(P.ViewerRows(rows, settings) == result and get("zygor") == zygor)
    assert(#rows == 5 and rows[2].text == owner.text and not rows[2].tips)
end
local off = get("auroraguide")
local step = { { text = "Watch for the signal", sectionGuidance = "tip" } }
assert(P.ViewerRows(step, off) == step, "A note-only step lost its instruction")
local route = { text = "Cross the bridge", purpose = "instruction" }
local grouped = P.GroupTipRows({ { text = "Walk to camp", tips = { tip, route, { text = "Second" }, { text = "Third" } } } })
assert(#grouped == 2 and grouped[2] == route and grouped[1].text == "Walk to camp (3 tips)")
assert(P.ViewerRows(grouped, off) == grouped, "Grouped notes consumed a required direction")

local count, header = 0, {}
function header:HookScript(event, fn)
    self[event] = fn; count = count + 1
end

local block = { HeaderButton = header }
local visible = render.SectionRows(block, rows, off, "Current task")
assert(#visible == 2 and header._awpSectionTips[1] == rows[#rows])
render.ClearSectionTips(block)
assert(not header._awpSectionTips)
render.SectionRows(block, rows, off, "Next task")
assert(count == 2 and header._awpSectionTitle == "Next task", "Pooled header accumulated mouse hooks")
render.ClearSectionTips(block)
block._awpHiddenGuideTitle = true
local fallback = render.SectionRows(block, rows, off, "Current task")
assert(#fallback == 3 and fallback[3].guidanceOnly and fallback[3].tips[1] == rows[#rows])
print("Per-guide guidance settings, mixed placement, immutable rows and header reuse passed")
