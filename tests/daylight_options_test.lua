local NativePath = dofile("tests/native_path.lua")
local native = dofile("tests/guide_parity/native_function.lua")
local f = assert(loadfile("tests/daylight_fixture.lua"))()
assert(loadfile("core/core.lua"))()
assert(loadfile("interface/appearance/controller.lua"))()
assert(loadfile("interface/appearance/visuals.lua"))()
assert(loadfile("interface/appearance/provider.lua"))()
assert(loadfile("interface/appearance/providers/daylight.lua"))()
f.Fire("PLAYER_LOGIN"); f.Flush()
local NS = AzerothWaypointNS
local d = NS.Internal.Daylight
local pages = f.settingsModule.options.pages
assert(#pages == 4)
local expectedTabs = { viewers = #NS.Constants.GUIDE_PROVIDERS, overlay = 4, windows = 5 }
local bySurface = {}
local expectedRows = 0
local settingsButton
local rowKeys = {}
for _, page in ipairs(pages) do
    local tabs = {}
    for _, group in ipairs(page.groups) do
        if group.surface then
            assert(type(group.tab) == "string" and #group.tab <= 16 and group.label ~= group.surfaceLabel)
            tabs[group.tab] = true
            bySurface[group.surface] = bySurface[group.surface] or {}
            bySurface[group.surface][group.label] = group
        end
        for _, item in ipairs(group.items) do
            assert(type(item.key) == "string" and not rowKeys[item.key], "Missing or duplicate Daylight row key")
            rowKeys[item.key] = true
            if item.type == "button" and page.id == "main" then
                assert(page.id == "main" and not settingsButton and item.text == "Open AWP Settings")
                settingsButton = item
            elseif item.type == "button" then
                assert(page.id == "viewers" and type(item.func) == "function")
                expectedRows = expectedRows + 1
            else
                expectedRows = expectedRows + 1
                assert(type(item.get) == "function" and type(item.set) == "function" and type(item.default) == "function")
                local value = item.default() -- Includes false defaults, these must not become nil.
                assert(value ~= nil)
            end
        end
    end
    if expectedTabs[page.id] then
        local n = 0; for _ in pairs(tabs) do n = n + 1 end
        assert(n == expectedTabs[page.id], "Missing native provider/surface tabs")
    end
end
assert(settingsButton)
assert(bySurface["guide.beeline"], "Beeline is missing from Daylight's Viewer settings")
local showing, opened, toggles, refreshes = true, 0, 0, 0
DaylightUI.OptionsPanel = {
    IsShown = function() return showing end,
    Toggle = function()
        toggles = toggles + 1; showing = not showing
    end,
    Refresh = function() refreshes = refreshes + 1 end,
}
NS.OpenOptionsPanel = function()
    assert(not showing); opened = opened + 1
end
settingsButton.func()
settingsButton.func()
assert(opened == 2 and toggles == 1, "Shortcut must close a visible host before opening AWP")
for surface, cards in pairs(bySurface) do
    local seen = {}
    for _, card in pairs(cards) do
        for i, item in ipairs(card.items) do
            if item.type ~= "button" then
                assert(not seen[item._awpSetting],
                    "Setting appears in more than one card: " .. surface .. " " .. item._awpSetting)
                seen[item._awpSetting] = true
                if item._awpSetting == "fontKey" then
                    assert(card.items[i - 1]._awpSetting == "fonts" and card.items[i - 1].label == "Apply selected font")
                    assert(item.desc:find("Apply selected font", 1, true))
                elseif item._awpSetting == "progressWidth" then
                    assert(card.items[i - 1]._awpSetting == "ownProgressWidth")
                end
                if item.disabled then assert(type(item.desc) == "string" and item.desc ~= "") end
            end
        end
    end
    assert(seen.enabled and seen.fonts and seen.fontKey and seen.colorSource)
    assert(seen.colors == (not surface:find("guide.", 1, true) and true or nil))
    for _, key in ipairs { "background", "border", "bevel", "ownOpacity", "opacity", "ownBorderWidth", "borderWidth" } do
        assert(not seen[key], "Removed shell control is still exposed: " .. surface .. " " .. key)
    end
    if surface:find("guide.", 1, true) == 1 then
        assert(cards.Header and cards["Buttons and progress"] and not cards.Panel)
        assert(#cards.Header.items == 2 and cards.Header.items[1]._awpSetting == "accentSource")
        assert(cards["Tracker Viewer appearance"] and not seen.header)
    else
        assert(not cards.Header and not cards["Buttons and progress"])
    end
    if cards.Panel then assert(#cards.Panel.items == 1 and cards.Panel.items[1]._awpSetting == "shell") end
end
local z = bySurface["guide.zygor"].Font.items
local other = d.GetSettings("guide.dugi").fonts
assert(z[1].set(false)); assert(z[2].disabled())
assert(z[1].set(true)); assert(not z[2].disabled())
assert(d.GetSettings("guide.dugi").fonts == other, "Provider settings crossed tabs")
assert(z[2].set("example")); assert(z[2].get() == "example")
local fresh = d.GetOptionGroups()
local found = false
for _, g in ipairs(fresh) do
    if g.surface == "guide.zygor" and g.label == "Font" then
        assert(g.items[2].get() == "example" and not g.items[2].disabled()); found = true
    end
end
assert(found, "AWP groups did not share the native page's saved values")
-- The AWP canvas consumes the same card/row definitions in the same order.
local labels = {}
local function record(label) labels[#labels + 1] = label end
NS.Internal.Interface = NS.Internal.Interface or {}
NS.Internal.Interface.canvas = {
    Widgets = {
        SectionHeader = function() end,
        Spacer = function() end,
        AddText = function() end,
        AddToggle = record,
        AddSlider = record,
        AddDropdown = record,
        AddColorRow = record,
        AddActionButton = function(label)
            record(label); return f.Frame()
        end,
        GetScrollChild = function() return UIParent end,
        GetCursorY = function() return 0 end,
        SetCursorY = function() end
    }
}
assert(loadfile("interface/options/canvas_data.lua"))()
assert(loadfile("interface/options/canvas_sections.lua"))()
local canvas = NS.Internal.Interface.canvas
local guideLoaded = true
NS.GetGuideTargetProvider = function(key)
    if key == "zygor" then return { isLoaded = function() return guideLoaded end } end
end
local _, sections = canvas.Data.BuildSections()
canvas.GetSection = function(key) return sections[key] end
local selectedPage, selectedSurface
canvas.SelectOptionsPage = function(page, surface)
    assert(canvas.GetSection(page))
    selectedPage, selectedSurface = page, surface
end
local guideShortcut = bySurface["guide.zygor"]["Tracker Viewer appearance"].items[1]
showing = true
guideShortcut.func()
assert(opened == 3 and toggles == 2 and selectedPage == "zygor.viewer" and not selectedSurface)
guideLoaded = false
_, sections = canvas.Data.BuildSections()
showing = true
guideShortcut.func()
assert(opened == 4 and toggles == 3 and selectedPage == "daylight.viewers" and selectedSurface == "guide.zygor")

-- The AWP redraw is deferred, but setting writes keep their live behavior.
f.Flush()
local apiRefreshes, lastSize = 0, nil
local function RecordRefresh()
    apiRefreshes = apiRefreshes + 1
    lastSize = d.GetSettings("guide.zygor").bodySize
end
f.api.RefreshOptions = RecordRefresh
local originalAfter = C_Timer.After
local delays = {}
C_Timer.After = function(delay, fn)
    delays[#delays + 1] = delay
    originalAfter(delay, fn)
end
showing = true
for size = 15, 24 do assert(d.SetSetting("guide.zygor", "bodySize", size)) end
assert(d.GetSettings("guide.zygor").bodySize == 24 and apiRefreshes == 0)
local panelTimers = 0
for _, delay in ipairs(delays) do
    if delay ~= 0 then
        panelTimers = panelTimers + 1; assert(delay == 0.05)
    end
end
assert(panelTimers == 1)
f.Flush()
assert(apiRefreshes == 1 and lastSize == 24 and refreshes == 0)
assert(d.SetSetting("guide.zygor", "bodySize", 20))
showing = false
f.Flush()
assert(apiRefreshes == 1 and refreshes == 0)
delays = {}
assert(d.SetSetting("guide.zygor", "bodySize", 21))
for _, delay in ipairs(delays) do assert(delay == 0, "Closed Daylight window scheduled a redraw") end
C_Timer.After = originalAfter

local expected, rowCount = {}, 0
for _, group in ipairs(fresh) do
    local key = group.surface or "overview"
    expected[key] = expected[key] or {}
    for _, item in ipairs(group.items) do expected[key][#expected[key] + 1] = item.label end
end
canvas.RenderAppearanceSection(sections.daylight)
assert(#labels == 1 and labels[1] == expected.overview[1])
rowCount = #labels
for _, key in ipairs({ "daylight.viewers", "daylight.overlay", "daylight.windows" }) do
    local section = sections[key]
    for _, choice in ipairs(section.choices) do
        labels = {}
        canvas.RenderAppearanceSection(section, choice.value)
        local rows = expected[choice.value]
        assert(labels[1] == section.picker and #labels == #rows + 1)
        for index, label in ipairs(rows) do assert(labels[index + 1] == label) end
        rowCount = rowCount + #rows
    end
end
assert(rowCount == expectedRows, "AWP and Daylight expose different row sets")
-- Validate against installed native code without including it in AWP.
local path = NativePath("forever", "DaylightUI/Options/Registry.lua")
local h = io.open(path)
if h then
    -- Daylight gives up controller focus before the close animation finishes.
    local nativeFrame = f.Frame()
    local released, finish
    local motion = {
        On = function() return true end,
        PickedWindowMotion = function() end,
    }
    local motionEnv = {
        Motion = motion,
        DUI = {
        Pad = {
                Leaving = function(frame)
                    assert(frame == nativeFrame); released = true
                end
            }
        },
        fadeKey = function(frame) return frame end,
        feel = function()
            return { Cancel = function() end, Run = function(_, _, _, _, _, _, _, done) finish = done end }
        end,
    }
    native("forever", "DaylightUI/Motion.lua", "Motion.Vanish", motionEnv)
    native("forever", "DaylightUI/Motion.lua", "Motion.Shown", motionEnv)
    DaylightUI.OptionsPanel = {
        IsShown = function() return motion.Shown(nativeFrame) end,
        Toggle = function() motion.Vanish(nativeFrame) end,
    }
    NS.OpenOptionsPanel = function()
        assert(released and nativeFrame:IsShown() and not motion.Shown(nativeFrame))
    end
    for _, shortcut in ipairs({ settingsButton, guideShortcut }) do
        released = false
        nativeFrame:Show()
        shortcut.func()
        finish()
        assert(not nativeFrame:IsShown())
    end

    local source = h:read("*a"); h:close()
    local at = assert(source:find('Options.RegisterSection("core"', 1, true))
    local dui = DaylightUI
    dui.L = setmetatable({}, { __index = function(_, key) return key end })
    dui.On = function() end; dui.Fire = function() end; dui.DB = { GENERAL_DEFAULTS = {} }
    assert(loadstring(source:sub(1, at - 1)))("DaylightUI", dui)
    assert(loadfile(NativePath("forever", "DaylightUI/Options/Groups.lua")))("DaylightUI", dui)
    local getModule = dui.GetModule
    dui.GetModule = function(self, name)
        if name == "AzerothWaypointAppearance" then return f.settingsModule end
        return getModule(self, name)
    end
    dui.Print = function(message) error(message) end
    dui.Options.RegisterSection("plugin:AzerothWaypoint", "AzerothWaypoint", 100)
    dui.Options.RegisterModule({
        name = "AzerothWaypointAppearance",
        section = "plugin:AzerothWaypoint",
        defaults = {},
        options = { pages = pages },
    })
    for _, page in ipairs(pages) do
        local errors = dui.Options.ValidatePage(page)
        assert(#errors == 0, table.concat(errors, "\n"))
    end
    assert(z[1].set(false)); assert(dui.Options.IsDisabled({}, z[2]))
    assert(z[1].set(true)); assert(not dui.Options.IsDisabled({}, z[2]))

    -- Run Daylight's own lazy row lookup and tab jump with minimal cards.
    local widgetsPath = NativePath("forever", "DaylightUI/Options/Widgets.lua")
    local widgetsFile = assert(io.open(widgetsPath))
    local widgets = widgetsFile:read("*a"); widgetsFile:close()
    local lookupStart = assert(widgets:find("    local function holds(item, key)", 1, true))
    local lookupEnd = assert(widgets:find("\n    return p\nend", lookupStart, true))
    local lookup = assert(loadstring(widgets:sub(lookupStart, lookupEnd - 1)))
    for _, area in ipairs({
        { surface = "guide.zygor",  tab = "Zygor", other = "guide.dugi" },
        { surface = "windows.help", tab = "Help",  other = "windows.queue" },
    }) do
        local hits = dui.Options.Search(area.tab .. " Apply selected font")
        assert(#hits == 1)
        local hit = hits[1]
        assert(hit.item.key == area.surface .. ".fonts" and hit.group.tab == area.tab)
        assert(dui.Options.Path(hit):find(area.tab .. " · Font", 1, true))
        assert(dui.Options.Saves(hit.page, hit.item) == nil)

        local page, slots = { cards = {}, tabs = true }, {}
        for _, group in ipairs(hit.page.groups) do slots[#slots + 1] = { group = group, tab = group.tab } end
        function page.SetTab(tab) page.tab = tab end

        function page.Build(tab)
            for _, slot in ipairs(slots) do
                if not slot.card and slot.tab == tab then
                    local card = { group = slot.group, tab = tab, rows = {}, Layout = function() end }
                    function card:IsShown() return page.tab == self.tab end

                    for _, item in ipairs(card.group.items) do
                        local row = f.Frame()
                        row.item = item
                        card.rows[#card.rows + 1] = row
                    end
                    slot.card = card
                    page.cards[#page.cards + 1] = card
                end
            end
        end

        page.Build(slots[1].tab)
        page.SetTab(slots[1].tab)
        setfenv(lookup, { p = page, slots = slots, ipairs = ipairs })()
        local panel, flashed = { JUMP_MARGIN = 4, Refresh = function() end }, nil
        local env = {
            Panel = panel,
            DUI = dui,
            current = hit.page.id,
            query = "",
            searching = function() return false end,
            pageFrames = { [hit.page.id] = page },
            scroll = f.Frame(),
            scrollView = 300,
            scrollRange = function() return 100 end,
            updateScrollBar = function() end,
            W = { Flash = function(rows) flashed = rows[1] end },
        }
        native("forever", "DaylightUI/Options/Panel.lua", "Panel.JumpTo", env)
        local rows = panel.JumpTo({ hit.item.key })
        assert(page.tab == area.tab and #rows == 1 and flashed == rows[1] and flashed.item == hit.item)

        local other = d.GetSettings(area.other).fonts
        assert(dui.Options.Set(hit.page, hit.item, false))
        assert(d.GetSettings(area.surface).fonts == false and d.GetSettings(area.other).fonts == other)
        assert(dui.Options.Set(hit.page, hit.item, true))
    end
    print("Installed Daylight page validation and font dependency passed")
end
f.Flush()
print("Daylight options: provider tabs, compact cards, adjacent dependencies, defaults and shared canvas rows passed")
