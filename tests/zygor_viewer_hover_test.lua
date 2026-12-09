-- Exercise each installed Zygor Goal:GetTooltip through AWP's row model.
local path = dofile("tests/native_path.lua")
local fixture = dofile("tests/guide_parity/fixture.lua")
local adapters = dofile("tests/guide_parity/native_adapters.lua")
for _, client in ipairs({ "retail", "forever" }) do
    local scenario = {
        current = 1,
        stop = {
            kind = "turnin",
            npc = "Golnir",
            quests = {
                { id = 6391, name = "Ride to Ironforge", state = "ready" }
            }
        }
    }
    local f = fixture.setup(client, scenario)
    adapters.zygor(f, scenario)
    local z = f.native.runtime
    f.load("integrations/guides/viewer_styles")
    f.load("integrations/guides/zygor/viewer/shared")
    local shared = f.NS.Internal.ZygorTrackerViewer
    shared.TrackerUtil = { IsConfirmGoal = function() return false end }
    f.load("integrations/guides/zygor/viewer/tracker_rows")
    local build = shared.TrackerRows.BuildDockedGoalRows
    local addon = client == "retail" and "ZygorGuidesViewer" or "ZygorGuidesViewerForever"
    local file = assert(io.open(path(client, addon .. "/Goal.lua"), "r"))
    local method = assert(file:read("*a"):match("(function Goal:GetTooltip%(%).-\nend)"))
    file:close()
    local Goal, reads = {}, 0
    z.GOALTYPES = {
        turnin = {},
        achieve = {},
        goldcollect = {
            gettooltip = function()
                reads = reads + 1; return "40% of demand"
            end
        }
    }
    assert(loadstring("local Goal, GOALTYPES, GetAchievementLink = ...; " .. method))(Goal, z.GOALTYPES,
        function(id) return "achievement:" .. id end)
    z.GetMapNameByID = function(id)
        assert(id == 1455); reads = reads + 1; return "Ironforge"
    end
    z.db = { profile = { tooltipsbelow = false } }
    local function goal(action, text, fields)
        fields = fields or {}
        fields.action, fields.GetText, fields.GetTooltip = action, function() return text end, Goal.GetTooltip
        return fields
    end
    local step = {
        goals = {
            goal("turnin", "Ordinary turn-in", { questid = 1738 }),
            goal("turnin", "Ride to Ironforge",
                { tooltip = "Find him in the Great Forge.", map = 1455, x = 0.51, y = 0.26 }),
            goal("goldcollect", "Collect supplies"), goal("achieve", "Earn an achievement",
            { blizztooltip = true, achieveid = 42 }),
            goal("turnin", "Deliver a parcel", { itemid = 44 }), goal("turnin", "Party goal", { grouprole = true })
        }
    }
    local rows = build(step)
    assert(#rows == 6 and reads == 0 and not rows[1].resolveHover and not rows[1].hoverTips and not rows[1].tooltipID)
    local details = rows[2].resolveHover(rows[2])
    assert(reads == 1 and #details == 2 and details[1].text == step.goals[2].tooltip
        and details[2].text == "Location" and details[2].right:find("Ironforge  51.0, 26.0", 1, true))
    assert(rows[3].resolveHover(rows[3])[1].text == "40% of demand" and reads == 2)
    assert(select(3, rows[4].resolveHover(rows[4])) == "achievement:42")
    assert(rows[5].tooltipKind == "item" and rows[5].tooltipID == 44)
    assert(not rows[6].resolveHover, "Advertised a Zygor-only group-share gesture")
    local presentation = f.NS.Internal.GuidePresentation
    local sticky = presentation.PromoteHeaderRow({ rows[2] }, rows[2].text)[1]
    assert(sticky.resolveHover(sticky)[2].right == details[2].right and not sticky.goal)
    z.db.profile.tooltipsbelow = true
    rows = build(step)
    assert(#rows == 7 and rows[2].inlineTips[1] == rows[3] and #rows[2].resolveHover(rows[2]) == 1)
    local hidden = presentation.ViewerRows(rows, { inlineTips = false })
    assert(#hidden == 6 and hidden[2].tips[1].text == step.goals[2].tooltip and #hidden[2].resolveHover(hidden[2]) == 1)
end
print("Zygor goal-owned tips, locations, native tooltips and inline preferences passed on Retail and Forever")
