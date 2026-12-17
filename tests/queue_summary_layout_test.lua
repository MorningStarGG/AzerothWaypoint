local fixture = assert(loadfile("tests/daylight_fixture.lua"))()
local Frame = getmetatable(UIParent)
local setPoint = Frame.SetPoint
function Frame:SetPoint(point, ...)
    setPoint(self, point, ...)
    self.anchors = self.anchors or {}
    self.anchors[point] = { ... }
end

function Frame:ClearAllPoints() self.point, self.anchors = nil, nil end

function Frame:SetScrollChild() end

function Frame:SetJustifyV() end

function Frame:RegisterForClicks() end

function Frame:SetBlendMode() end

for _, file in ipairs({ "core/core", "interface/framework/panels", "interface/queue/state",
    "interface/queue/model", "interface/queue/widgets", "interface/queue/detail_view" }) do
    assert(loadfile(file .. ".lua"))()
end

local ns = AzerothWaypointNS
local queueUI = ns.Internal.QueueUI
local content = fixture.Frame(UIParent)
queueUI.ui.content = content
ns.Internal.Interface.Framework.StyleAttachedListScrollBar = function() end
queueUI.CreateDetailPage(content)

local page, panel, heading, details = content.detailPage, content.summaryPanel, content.detailMetaTitle,
    content.detailMeta
page:SetSize(340, 500)
page:Show()

local function NaturalDetailsHeight(text)
    local _, size = text:GetFont()
    local lines = 0
    for line in text:GetText():gmatch("[^\n]+") do
        lines = lines + math.ceil(#line * size * 0.5 / text:GetWidth())
    end
    return lines * size
end
-- Model text measurement when the font string has a finite height.
function details:GetStringHeight()
    return math.min(NaturalDetailsHeight(self), self:GetHeight())
end

local destination = { mapID = 1412, x = 0.51, y = 0.42, title = "Mulgore 51, 42" }
local queue = {
    id = "manual:1",
    kind = "destination_queue",
    sourceType = "manual_click",
    items = { destination },
    projection = { derivedEntries = { destination } }
}
local function Render()
    queueUI.RenderDetailPage(queue, "manual", {})
end

local function CheckLayout()
    local bodyAnchor = details.anchors.TOPLEFT
    assert(bodyAnchor[1] == heading and bodyAnchor[2] == "BOTTOMLEFT" and bodyAnchor[4] < 0)
    assert(panel.anchors.BOTTOMLEFT[1] == page and panel.anchors.BOTTOMLEFT[2] == "BOTTOMLEFT")
    local headingTop = -heading.anchors.TOPLEFT[4]
    local bodyBottom = headingTop + heading:GetStringHeight() - bodyAnchor[4] + details:GetHeight()
    assert(panel:GetHeight() > bodyBottom, "Queue summary lost its bottom padding")
    local routeTop = content.detailHeader:GetHeight() - content.routePanel.anchors.TOPLEFT[4]
    local routeBottom = page:GetHeight() - panel:GetHeight() - content.routePanel.anchors.BOTTOMLEFT[4]
    assert(routeBottom - routeTop >= 48, "Summary covered the route viewport")
end

Render()
CheckLayout()
assert(details:GetText() ==
    "Type: Destination Queue\nSource: manual_click\nRoute Steps: 1\nQueued Destinations: 1\nFinal: Mulgore 51, 42")
local shortHeight = panel:GetHeight()
destination.title = string.rep("Azeroth ", 12) .. "Camp"
Render()
CheckLayout()
assert(panel:GetHeight() > shortHeight and details:GetHeight() >= NaturalDetailsHeight(details))

local wideHeight = panel:GetHeight()
local owner = { backend = "polestar" }
ns.State.routing = { activeQueueKey = queue.id }
ns.GetActiveAuthorityRecord = function() return owner end
ns.GetRoutingBackend = function()
    return {
        GetNavigationStatus = function(record)
            assert(record == owner); return "partial", "An enemy town on the planned walk"
        end
    }
end
Render(); CheckLayout()
assert(details:GetText():find("The last steps here aren't mapped", 1, true) and
    details:GetText():find("Hostile town:", 1, true))
ns.State.routing.activeQueueKey = "another-queue"
Render(); CheckLayout()
assert(not details:GetText():find("Walking:", 1, true), "Another queue inherited active walking qualifications")
page:SetWidth(220)
page:GetScript("OnSizeChanged")(page)
CheckLayout()
assert(panel:GetHeight() > wideHeight and details:GetHeight() >= NaturalDetailsHeight(details))

local normalFontHeight = panel:GetHeight()
heading:SetFont("Fixture.ttf", 20, "")
details:SetFont("Fixture.ttf", 17, "")
Render()
CheckLayout()
assert(panel:GetHeight() > normalFontHeight and details:GetHeight() >= NaturalDetailsHeight(details))

content.bulkDeleteButton = fixture.Frame(content)
content.bulkDeleteButton:SetSize(136, 24)
content.bulkDeleteButton.GetFontString = function(self) return self end
content:SetWidth(250)
ns.RemoveQueueItems = function() end
ns.ClearQueuesByID = function() end
queueUI.SetQueueSelected("manual:1", true)
queueUI.SetQueueSelected("manual:2", true)
queueUI.UpdateBulkDeleteButton(nil, nil, "list")
assert(content.bulkDeleteButton:GetText() == "Delete Selected (2)" and not content.bulkDeleteButton.queueKey)
content.clearButton = fixture.Frame(content)
content.clearButton:SetSize(60, 24)
content.useButton = fixture.Frame(content)
content.useButton:SetSize(96, 24)
queueUI.SetQueueItemSelected(queue.id, 1, true)
queueUI.UpdateBulkDeleteButton(queue, "manual", "detail")
assert(content.bulkDeleteButton:GetText() == "Remove Selected (1)" and content.bulkDeleteButton.queueKey == queue.id)
assert(queueUI.ReflowFooterButtons(true, true) == 54, "Narrow footer did not wrap")
assert(content.bulkDeleteButton.anchors.BOTTOMLEFT[4] > content.clearButton.anchors.BOTTOMLEFT[4])
Render()
CheckLayout()
local summaryWidth = details:GetWidth()
queueUI.UpdateBulkDeleteButton(queue, "guide", "detail")
assert(not content.bulkDeleteButton:IsShown(), "Guide detail inherited the queue selection")
Render()
assert(details:GetWidth() == summaryWidth, "Footer selection changed the summary width")

local rowTitle = string.rep("Long destination name ", 5)
content.detailScroll:SetWidth(320)
queueUI.RenderDetailPage(queue, "manual", {
    { rowType = "destination", title = rowTitle, detail = "Near the crossroads" },
})
local routeRow = content.detailRows[1]
local routeHeight = routeRow:GetHeight()
content.detailScroll:SetWidth(200)
queueUI.ReflowDetailPage()
assert(routeRow:GetHeight() > routeHeight and routeRow.title:GetText() == rowTitle)
assert(content.detailChild:GetHeight() == routeRow:GetHeight() + 2)
content.detailScroll:SetWidth(320)
queueUI.ReflowDetailPage()
assert(routeRow:GetHeight() == routeHeight and content.detailRows[1] == routeRow)

local nativeCreateTexture = Frame.CreateTexture
function Frame:CreateTexture(...)
    local texture = nativeCreateTexture(self, ...)
    self.testIcon = texture
    return texture
end

for _, atlas in ipairs({ "128-RedButton-Delete", "common-icon-delete", false }) do
    local checks = 0
    C_Texture = {
        GetAtlasInfo = function(key)
            checks = checks + 1
            if key == atlas then return {} end
        end
    }
    assert(loadfile("interface/queue/widgets.lua"))()
    local removedRow
    local row = fixture.Frame(content)
    local button = queueUI.CreateRowDeleteButton(row, "Delete queue", function(value) removedRow = value end)
    local previousChecks = checks
    queueUI.CreateRowDeleteButton(row, "Remove destination", function() end)
    assert(checks == previousChecks, "Delete atlas availability was queried again")
    local icon = button.testIcon
    if atlas then
        assert(icon.atlas == atlas)
    else
        assert(icon.textureFile == "Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
    end
    button:GetScript("OnClick")(button)
    assert(removedRow == row)
end
Frame.CreateTexture = nativeCreateTexture

page:SetHeight(240)
page:GetScript("OnSizeChanged")(page)
CheckLayout()
assert(details:GetHeight() < NaturalDetailsHeight(details), "Short window did not bound the summary")
page:SetHeight(500)
page:GetScript("OnSizeChanged")(page)
CheckLayout()
assert(details:GetHeight() >= NaturalDetailsHeight(details), "Summary stayed truncated after growing the window")

print("Queue summary layout: title spacing, wrapped details, font changes, bulk deletion and viewport bounds passed")
