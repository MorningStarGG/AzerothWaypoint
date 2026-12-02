-- Exercise the actual review widgets with the installed-client provider fixtures.
local style = ... or "ellesmere"
local f, change
if style == "ellesmere" then
    local ctx = dofile("tests/ellesmere_chrome_test.lua")
    f, change = ctx.f, ctx.change
    f.flavor = "forever"
elseif style == "gw2ui" then
    f = assert(loadfile("tests/gw2ui_appearance_test.lua"))("forever").f
elseif style == "elvui" then
    local ctx = dofile("tests/elvui_fixture.lua")
    f = ctx.f
    f.Fire("PLAYER_LOGIN"); f.Flush()
else
    assert(style == "daylight")
    f = dofile("tests/daylight_fixture.lua")
    for _, path in ipairs({ "core/core.lua", "interface/appearance/controller.lua", "interface/appearance/visuals.lua",
        "interface/appearance/provider.lua", "interface/appearance/providers/daylight.lua" }) do dofile(path) end
    f.Fire("PLAYER_LOGIN"); f.Flush()
end
local I = AzerothWaypointNS.Internal
local a = I.Appearance
a.Select(style); f.Flush()
local Frame = getmetatable(UIParent)
local setPoint = Frame.SetPoint
function Frame:SetPoint(...)
    local point, relative, _, offset = ...
    if type(relative) == "table" and relative.label == self then
        if point == "LEFT" then self.leftInset = offset end
        if point == "RIGHT" then self.rightInset = -offset end
    end
    return setPoint(self, ...)
end

function Frame:SetJustifyH(value) self.justification = value end

function Frame:SetFrameStrata() end

function Frame:SetClampedToScreen() end

function Frame:SetJustifyV() end

function Frame:SetScrollChild(child) self.scrollChild = child end

function Frame:GetName() return self == rawget(_G, "AWPAddonOverlapReview") and "AWPAddonOverlapReview" or nil end

_G.UISpecialFrames, _G.tinsert = {}, table.insert
UIParent:SetSize(400, 640)
dofile("interface/framework/panels.lua")
dofile("interface/overlap_review.lua")
dofile("interface/options/overlap_window.lua")
local review = I.OverlapReview
local reads = 0
local source = {
    id = "sample",
    title = "A long provider waypoint setting",
    action = "Turn off this guide arrow",
    restore = "Turn on this guide arrow",
    addons = {},
    detail = ("A long explanation of this setting. "):rep(7),
    read = function()
        reads = reads + 1; return UIParent, true, false
    end
}
review.Register(source)
AzerothWaypointNS.IsWorldOverlayEnabled = function() return true end
review.Register({
    id = "marker",
    title = "Ellesmere world waypoint marker",
    restore = "Turn on Ellesmere marker",
    overlay = true,
    addons = {},
    detail = "Show Waypoints in the World is an Ellesmere account setting.",
    read = function()
        reads = reads + 1; return UIParent, false, true
    end
})
review.Open("settings")
local win = assert(rawget(_G, "AWPAddonOverlapReview"))
assert(win.shell.titleText:GetText() == "AWP Navigation Compatibility")
local group = win.groups[3]
group:GetScript("OnClick")(group)
local row = assert(win.views.sample)
local marker = assert(win.views.marker)
local function verifyChoices(wide)
    UIParent:SetWidth(wide and 900 or 400)
    win:GetScript("OnEvent")(win, "DISPLAY_SIZE_CHANGED")
    local first, second, last = unpack(marker.buttons)
    assert(#row.buttons == 1 and #marker.buttons == 3)
    assert(row.buttons[1]:GetWidth() == first:GetWidth(), "Single choices use a different column width")
    for _, button in ipairs(marker.buttons) do
        local label = button.label
        assert(label.justification == "CENTER" and label.leftInset == label.rightInset and label.leftInset >= 20)
        assert(label:GetWidth() == button:GetWidth() - label.leftInset - label.rightInset)
        assert(button:GetWidth() == first:GetWidth() and button:GetHeight() >= label:GetStringHeight() + 8)
    end
    assert(first.point[4] == 0 and last.point[4] == 0)
    if wide then
        assert(first.point[5] == second.point[5] and first:GetHeight() == second:GetHeight())
        assert(second.point[4] == first:GetWidth() + 6 and
        second.point[4] + second:GetWidth() == marker.detail:GetWidth())
    else
        assert(first:GetWidth() == marker.detail:GetWidth() and second.point[4] == 0)
        assert(second.point[5] <= first.point[5] - first:GetHeight())
    end
    assert(last.point[5] <= second.point[5] - second:GetHeight())
    local x, y, w = second.point[4], second.point[5], second:GetWidth()
    for _, selected in ipairs({ true, false }) do
        second:GetScript("OnClick")(second)
        assert(second.check:IsShown() == selected and second.point[4] == x and second.point[5] == y and
        second:GetWidth() == w)
    end
end
local function verify(expected)
    assert(a.GetEffectiveID() == expected)
    assert(win:IsShown() and row:IsVisible())
    for _, widget in ipairs({ win, row, win.apply, row.options.native, win.close }) do
        local record = assert(a.visuals[widget])
        assert(record.surface == "windows.options" and (not not record.applied) == (expected ~= "awp"),
            expected .. " " .. record.kind)
    end
    assert(row.detail.wrap and row.detail:GetHeight() >= row.detail:GetStringHeight() and row.detail:GetHeight() >= 26)
    local button = row.options.native
    assert(button:GetHeight() >= button.label:GetStringHeight() + 8)
    assert(row:GetHeight() >= -row.detail.point[5] + row.detail:GetHeight() + button:GetHeight())
    verifyChoices(true)
    verifyChoices(false)
    local before, widgets = reads, #f.frames
    a.Reflow(function() return true end)
    a.Reflow(function() return true end)
    assert(before == reads and #f.frames == widgets, "Visual refresh rebuilt widgets or read source settings")
end
verify(style)
if change then
    for _, look in ipairs({ "classic", "blizzard", "forever", "eui" }) do
        assert(change(look) == look)
        verify(style)
    end
end
a.Select("awp"); f.Flush(); verify("awp")
print("AWP Navigation Compatibility window, cards, controls, wrapping and reuse passed for " .. style)
