-- ============================================================
-- Settings catalog
-- ============================================================
--
-- Defines the settings catalog used by the sidebar, previews, search and
-- guide-specific settings pages.

local NS = _G.AzerothWaypointNS
local C = NS.Constants

NS.Internal.Interface = NS.Internal.Interface or {}
NS.Internal.Interface.canvas = NS.Internal.Interface.canvas or {}

local M = NS.Internal.Interface.canvas
local Data = {}
M.Data = Data

local MEDIA_HELP = "Interface\\AddOns\\AzerothWaypoint\\media\\help\\"

Data.MEDIA_HELP = MEDIA_HELP
Data.ICON_PATH = "Interface\\AddOns\\AzerothWaypoint\\media\\icon.png"

Data.PREVIEW_IMAGE_SIZES = {
    [MEDIA_HELP .. "MainShot.tga"] = { w = 700, h = 389 },
    [MEDIA_HELP .. "ProfilesOverview.tga"] = { w = 411, h = 356 },
    [MEDIA_HELP .. "Starlight.tga"] = { w = 330, h = 150 },
    [MEDIA_HELP .. "Stealth.tga"] = { w = 330, h = 150 },
    [MEDIA_HELP .. "Waypoint.tga"] = { w = 353, h = 350 },
    [MEDIA_HELP .. "Navigator.tga"] = { w = 360, h = 235 },

    [MEDIA_HELP .. "Normal.tga"] = { w = 330, h = 120 },
    [MEDIA_HELP .. "MinimalMode.tga"] = { w = 330, h = 120 },
    [MEDIA_HELP .. "MinimalModeHideBG.tga"] = { w = 330, h = 120 },
    [MEDIA_HELP .. "MinimalModeHideBGColors.tga"] = { w = 330, h = 120 },

    [MEDIA_HELP .. "Pinpoint.tga"] = { w = 350, h = 267 },
    [MEDIA_HELP .. "PinpointPlaqueOff.tga"] = { w = 350, h = 267 },
    [MEDIA_HELP .. "PinpointOff.tga"] = { w = 350, h = 267 },

    [MEDIA_HELP .. "FullContext.tga"] = { w = 250, h = 129 },
    [MEDIA_HELP .. "IconOnly.tga"] = { w = 250, h = 129 },
    [MEDIA_HELP .. "ContextHidden.tga"] = { w = 250, h = 129 },

    [MEDIA_HELP .. "Beacon.tga"] = { w = 250, h = 171 },
    [MEDIA_HELP .. "BeaconOff.tga"] = { w = 250, h = 171 },
    [MEDIA_HELP .. "BaseOnly.tga"] = { w = 250, h = 171 },


    [MEDIA_HELP .. "ManualQueueAsk.tga"] = { w = 590, h = 236 },
    [MEDIA_HELP .. "TravelButton.tga"] = { w = 297, h = 102 },
    [MEDIA_HELP .. "AWP.tga"] = { w = 191, h = 266 },
    [MEDIA_HELP .. "AWPBomber.tga"] = { w = 192, h = 266 },
    [MEDIA_HELP .. "AWPModern.tga"] = { w = 192, h = 308 },
    [MEDIA_HELP .. "Alliance.tga"] = { w = 192, h = 302 },
    [MEDIA_HELP .. "Horde.tga"] = { w = 192, h = 302 },
    [MEDIA_HELP .. "Overlay.tga"] = { w = 782, h = 782 },
    [MEDIA_HELP .. "OverlayFade.tga"] = { w = 782, h = 782 },

    [MEDIA_HELP .. "WaypointFooterAll.tga"] = { w = 344, h = 207 },
    [MEDIA_HELP .. "WaypointFooterNone.tga"] = { w = 344, h = 207 },
    [MEDIA_HELP .. "WaypointFooterDestinationName.tga"] = { w = 344, h = 207 },
    [MEDIA_HELP .. "WaypointFooterArrivalTime.tga"] = { w = 344, h = 207 },
    [MEDIA_HELP .. "WaypointFooterDistance.tga"] = { w = 344, h = 207 },


    [MEDIA_HELP .. "TrackerViewer.tga"] = { w = 416, h = 253 },
    [MEDIA_HELP .. "TrackerViewerMulti.tga"] = { w = 303, h = 684 },
    [MEDIA_HELP .. "QuestieRouterViewer.tga"] = { w = 313, h = 562 },
    [MEDIA_HELP .. "QuestieRouterBanner.tga"] = { w = 321, h = 120 },
    [MEDIA_HELP .. "GuideActionsPanel.tga"] = { w = 158, h = 88 },
    [MEDIA_HELP .. "TrackerRoundedBorder.tga"] = { w = 394, h = 31 },
    [MEDIA_HELP .. "TrackerSquareBorder.tga"] = { w = 394, h = 31 },
    [MEDIA_HELP .. "TrackerNoProgress.tga"] = { w = 394, h = 31 },
    [MEDIA_HELP .. "TrackerAutoColor.tga"] = { w = 416, h = 159 },
    [MEDIA_HELP .. "TrackerWhiteColor.tga"] = { w = 416, h = 159 },

    [MEDIA_HELP .. "MinimapButton.tga"] = { w = 484, h = 433 },

    [MEDIA_HELP .. "ChatCountTitles.tga"] = { w = 587, h = 251 },
    [MEDIA_HELP .. "ChatStickyDisabled.tga"] = { w = 587, h = 149 },
    [MEDIA_HELP .. "ChatCountOnly.tga"] = { w = 587, h = 199 },
    [MEDIA_HELP .. "ChatColorWhite.tga"] = { w = 587, h = 251 },

    [MEDIA_HELP .. "FlightHighlight.tga"] = { w = 259, h = 384 },
    [MEDIA_HELP .. "TaxiList.tga"] = { w = 423, h = 341 },

}

Data.TWITCH_URL = "https://www.twitch.tv/MorningStarGG"
Data.ABOUT_SUMMARY =
"One navigation arrow for quests, guides, map pins and personal waypoints."
Data.ABOUT_DESCRIPTION = table.concat({
    "Follow quests and guides, find nearby services, organize waypoint queues and see your next destination in the game world.",
    "",
    "TomTom is the only required addon. Optional integrations add travel planning, guide Viewers, action buttons and UI styles. Save and share settings with Profiles.",
}, "\n")

Data.SECTION_DEFS = {
    { key = "about",     label = "About",         image = MEDIA_HELP .. "MainShot.tga",         desc = Data.ABOUT_SUMMARY },
    { key = "general",   label = "General",       image = MEDIA_HELP .. "MainShot.tga",         desc = "Route planning, flight assistance, waypoint queues, quest tracking, guide order and UI Style." },
    { key = "profiles",  label = "Profiles",      image = MEDIA_HELP .. "ProfilesOverview.tga", desc = "Create, switch, back up and selectively import settings profiles." },
    { key = "tomtom",    label = "TomTom Arrow",  image = MEDIA_HELP .. "Starlight.tga",        desc = "Choose an arrow style and adjust arrow and travel button sizes." },
    { key = "overlay",   label = "World Overlay", image = MEDIA_HELP .. "Overlay.tga",          desc = "Show or hide world markers, choose how they fade and customize destination icons.",            hasChildren = true, defaultExpanded = true },
    { key = "waypoint",  label = "Waypoint",      image = MEDIA_HELP .. "Waypoint.tga",         desc = "Customize the long-range marker, beacon, size, visibility and footer text.",                   parent = "overlay" },
    { key = "pinpoint",  label = "Pinpoint",      image = MEDIA_HELP .. "Pinpoint.tga",         desc = "Customize close-range guidance, destination plaques and arrival visibility.",                  parent = "overlay" },
    { key = "navigator", label = "Navigator",     image = MEDIA_HELP .. "Navigator.tga",        desc = "Off-screen destination arrow.",                                                                parent = "overlay" },
}
if NS.IsWoWForever and NS.IsWoWForever() then
    table.insert(Data.SECTION_DEFS, 4,
        {
            key = "controller",
            label = "Controller",
            image = MEDIA_HELP .. "TrackerViewer.tga",
            desc = "Navigate AWP with Forever's controller UI, configure optional bindings and check controller status."
        })
end

Data.ZYGOR_SECTION = {
    key = "zygor",
    label = "Zygor",
    image = MEDIA_HELP .. "Normal.tga",
    desc =
    "Customize Zygor's guide window, Tracker Viewer, guide actions and local chat output.",
}

Data.DUGI_SECTION = {
    key = "dugi",
    label = "Dugi",
    image = MEDIA_HELP .. "TrackerViewer.tga",
    desc = "Customize Dugi's Tracker Viewer, guide actions, original guide window and chat output.",
}

Data.POLESTAR_SECTION = {
    key = "polestar",
    label = "Polestar",
    image = MEDIA_HELP .. "TrackerViewerMulti.tga",
    desc = "Customize Polestar's Tracker Viewer, guide actions, original window and chat output on WoW Forever.",
}

Data.RXP_SECTION = {
    key = "rxp",
    label = "RestedXP Guides",
    image = MEDIA_HELP .. "TrackerViewer.tga",
    desc = "Customize RestedXP's Tracker Viewer, guide actions, original guide windows and chat output.",
}

Data.GUIDE_SECTIONS = {
    zygor = Data.ZYGOR_SECTION,
    dugi = Data.DUGI_SECTION,
    rxp = Data.RXP_SECTION,
    polestar = Data.POLESTAR_SECTION,
    questierouter = {
        key = "questierouter",
        label = "QuestieRouter",
        image = MEDIA_HELP .. "QuestieRouterViewer.tga",
        desc = "Customize QuestieRouter's Tracker Viewer, guide actions, original window and chat output on WoW Forever."
    }
}
for _, definition in ipairs(C.GUIDE_PROVIDERS) do
    if not Data.GUIDE_SECTIONS[definition.key] then
        Data.GUIDE_SECTIONS[definition.key] = {
            key = definition.key,
            label = definition.label,
            image = MEDIA_HELP .. "TrackerViewer.tga",
            desc = definition.title ..
                " settings for Tracker Viewer, guide actions, original guide controls and chat output."
        }
    end
end

Data.GUIDE_PAGES = {
    { id = "viewer",  label = "Tracker Viewer", desc = "Show this guide in your objective tracker and customize its header, progress, text colors and sizes." },
    { id = "actions", label = "Guide Actions",  desc = "Choose where guide action buttons appear and which types of actions are shown." },
    { id = "chat",    label = "Chat Output",    desc = "Choose how guide steps and sticky summaries appear in your own chat." },
}
for _, section in pairs(Data.GUIDE_SECTIONS) do section.hasChildren = true end

local appearancePages = {
    { id = "viewers", label = "Guide Viewers", picker = "Guide", desc = "Style each guide's Tracker Viewer independently." },
    { id = "overlay", label = "World Overlay", picker = "Area",  desc = "Style the plaque, navigation labels, or travel action controls." },
    { id = "windows", label = "AWP Windows",   picker = "Area",  desc = "Style AWP's options, queue, Taxi List, help, or settings search." },
}

-- ============================================================
-- Sidebar sections
-- ============================================================

function Data.BuildSections()
    local sections, byKey = {}, {}
    local function Add(section)
        sections[#sections + 1], byKey[section.key] = section, section
    end
    for _, section in ipairs(Data.SECTION_DEFS) do Add(section) end
    for _, definition in ipairs(C.GUIDE_PROVIDERS) do
        local provider = NS.GetGuideTargetProvider(definition.key)
        if provider and (not definition.forever or NS.IsWoWForever()) and provider.isLoaded() then
            local root = Data.GUIDE_SECTIONS[definition.key]
            Add(root)
            for _, page in ipairs(Data.GUIDE_PAGES) do
                Add({
                    key = root.key .. "." .. page.id,
                    parent = root.key,
                    label = page.label,
                    image = MEDIA_HELP .. (page.id == "actions" and "GuideActionsPanel.tga" or "TrackerViewer.tga"),
                    desc = page.desc
                })
            end
        end
    end
    for _, provider in ipairs(NS.Internal.Appearance.GetProviders()) do
        local options = provider.options
        if options and options.available() then
            Add({ key = provider.id, label = options.label, desc = options.desc, provider = provider, hasChildren = true })
            local pages = {}
            for _, page in ipairs(appearancePages) do
                local section = {
                    key = provider.id .. "." .. page.id,
                    parent = provider.id,
                    label = page.label,
                    desc = page.desc,
                    picker = page.picker,
                    provider = provider,
                    choices = {},
                    surfaces = {}
                }
                Add(section)
                pages[page.id] = section
            end
            for _, surface in ipairs(provider.GetOptionSurfaces()) do
                if not surface.forever or NS.IsWoWForever() then
                    local section = pages[surface.page]
                    local label = surface.guide and surface.tab or surface.label
                    local choices = section.choices
                    choices[#choices + 1] = { value = surface.key, text = label }
                    section.surfaces[surface.key] = label
                    if not section.defaultSurface and (not surface.guide or byKey[surface.key:sub(7)]) then
                        section.defaultSurface = surface.key
                    end
                end
            end
            if not pages.viewers.defaultSurface then pages.viewers.defaultSurface = pages.viewers.choices[1].value end
        end
    end
    return sections, byKey
end

Data.TRAVEL_PLANNER = {
    label = "Travel Planner",
    desc =
    "Choose how AWP plans routes. If your preferred planner is unavailable or can't plan a route, AWP can try another available planner and fall back to TomTom Direct.",
}

local SettingDescription = {
    ["Enable Routing"] =
    "Let AWP manage navigation from guides, quests, maps and waypoints. Turning this off returns routing to the original addons.",
    ["Follow ground paths while flying"] =
    "Keep walking steps while flying on your own. With this off, AWP skips ordinary walking points only when the planner confirms a flying shortcut. Required stops still apply.",
    ["Pinpoint Size"] = "Adjust the size of the close-range Pinpoint display.",
    ["Plaque Background Opacity"] =
    "Adjust the background opacity of Minimal, Forever, Blizzard, Classic, Clean and Modern independently. Reset restores the selected design's default. Text and the context diamond stay visible independently.",
    ["Plaque Border Opacity"] =
    "Adjust border opacity independently for supported plaque styles. Shadow and bevel strength follow the border. Background and text opacity stay independent.",
    ["Plaque Border Thickness"] =
    "Adjust border thickness from 1 to 8 pixels for Minimal, Clean and Modern. Padding around the text adjusts automatically. Reset restores the selected design's default.",
    ["Plaque Style"] =
    "Choose the destination plaque design. If your UI style replaces the plaque appearance, that style takes will override this setting.",
    ["Animate Plaque Effects"] = "Enable or disable glow, pulse and gem effects on plaque designs that support them.",
    ["Show Coordinate Fallback"] =
    "Show coordinates on the Pinpoint plaque when no other destination details are available.",
    ["Hide Step Backgrounds Until Mouseover"] =
    "Hide step backgrounds, or both backgrounds and goal line colors, until you move the mouse over the compacted guide window.",
    ["Viewer Text Size"] = "Adjust this part of the guide's text. Turn on Use custom Viewer text sizes to apply it.",
    ["Enable Guide Action Panel"] =
    "Show a movable panel for the current step's actions. Keep the guide addon's action features enabled. Prepared item and spell actions can remain usable in combat. Guide-specific helpers may need to wait until combat ends.",
    ["Show Actions Beside Steps"] =
    "Show action buttons beside the guide steps in Tracker Viewer outside combat. The separate action panel can still show prepared combat actions.",
    ["Hide Native Action Controls"] =
    "Hide the guide's own action buttons. Keep the AWP action panel or step buttons enabled if you still want to see them.",
}
Data.SETTING_DESCRIPTIONS = SettingDescription

Data.OPTION_PREVIEWS = {
    ["Show QuestieRouter Banner"] = {
        image = MEDIA_HELP .. "QuestieRouterBanner.tga",
        desc =
        "Show the zone artwork, guide title and completed-quest progress above QuestieRouter's tasks. Off by default.",
    },
    ["Enable Guide Action Panel"] = {
        image = MEDIA_HELP .. "GuideActionsPanel.tga",
        desc =
        "Show a movable action panel for this guide. Drag its title bar to move it. Each guide remembers its own position.",
    },
    ["Hide Dugi Native Guide Frame"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc =
        "Hide Dugi's floating guide window and model viewer without stopping the guide. Disable Dugi's Anchored Small Frame first.",
    },
    ["Use Custom Arrow Skin"] = {
        image = MEDIA_HELP .. "Stealth.tga",
        desc = "Replace TomTom's original arrow artwork with an AWP or supported guide skin.",
    },
    ["Arrow Skin"] = {
        image = MEDIA_HELP .. "Starlight.tga",
        desc = "Choose how the TomTom arrow looks. Zygor skins appear when Zygor is loaded.",
    },
    ["Hide During Combat"] = {
        image = MEDIA_HELP .. "Overlay.tga",
        desc =
        "Choose whether to hide the TomTom arrow, the world overlay or both during combat. The travel action button always hides during combat.",
    },
    ["Quick-Start Popup"] = {
        image = MEDIA_HELP .. "MainShot.tga",
        desc = "Show the first-time setup guide once per account, once per character, or never automatically.",
    },
    ["What's New Popup"] = {
        image = MEDIA_HELP .. "MainShot.tga",
        desc = "Show release notes after an update once per account, once per character, or never automatically.",
    },
    ["Enable 3D World Overlay"] = {
        image = MEDIA_HELP .. "Overlay.tga",
        desc = "Show or hide the in-world navigation markers. You can still use TomTom with the overlay off.",
    },
    ["Fade on Hover"] = {
        image = MEDIA_HELP .. "OverlayFade.tga",
        desc = "Reduce the visibility of the world overlay while the mouse is over it.",
    },
    ["Waypoint"] = {
        image = MEDIA_HELP .. "Waypoint.tga",
        desc = "Choose whether to show the long-range destination marker.",
    },
    ["Pinpoint Mode"] = {
        image = MEDIA_HELP .. "Pinpoint.tga",
        desc = "Choose the full close-range marker and plaque, the marker alone, or no close-range display.",
    },
    ["Plaque Style"] = {
        image = MEDIA_HELP .. "Pinpoint.tga",
        desc = SettingDescription["Plaque Style"],
    },
    ["Enable Navigator"] = {
        image = MEDIA_HELP .. "Navigator.tga",
        desc = "Show an arrow pointing toward the destination when it is outside your view.",
    },
    ["Manual Click Queue Behavior"] = {
        image = MEDIA_HELP .. "ManualQueueAsk.tga",
        desc =
        "Choose whether a new map waypoint, quest shortcut or single /way command creates a queue, replaces the active queue, appends a stop, or asks each time.",
    },
    ["Special Travel Button Scale"] = {
        image = MEDIA_HELP .. "TravelButton.tga",
        desc =
        "Adjust the size of the button that appears when a route needs a usable travel item, spell or similar action.",
    },
    ["Show Flight Map Route Marker"] = {
        image = MEDIA_HELP .. "FlightHighlight.tga",
        desc =
        "Highlight the intended flight destination when your route includes a flight path. Works on Retail and Forever.",
    },
    ["Auto Take Flight Paths"] = {
        image = MEDIA_HELP .. "FlightHighlight.tga",
        desc =
        "Automatically take a flight when it confidently matches your route. Off by default. Hold Alt to choose a flight manually this time.",
    },
    ["Show Flight Map Taxi List"] = {
        image = MEDIA_HELP .. "TaxiList.tga",
        desc =
        "Show reachable flights, fares, favorites, recent flights and the suggested destination in a searchable list beside the flight window. Times appear when available.",
    },
    ["Flight Map Taxi List Side"] = {
        image = MEDIA_HELP .. "TaxiList.tga",
        desc = "Choose a side of the flight window or hide the Taxi List. Auto picks the side with room.",
    },
    ["Flight Map Taxi List Text Size"] = {
        image = MEDIA_HELP .. "TaxiList.tga",
        desc = "Adjust the text size of flight rows in the Taxi List.",
    },
    ["Show Minimap Button"] = {
        image = MEDIA_HELP .. "MinimapButton.tga",
        desc = "Show the AWP minimap button for settings, Help, queues, nearby service searches and guide controls.",
    },
    ["Show Only Guide Steps Until Mouseover"] = {
        image = MEDIA_HELP .. "MinimalMode.tga",
        desc = "Keep Zygor's guide steps visible and reveal the rest of its window on mouseover.",
    },
    ["Show Native Docking Warning Popup"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
    },
    ["Tracker Viewer Progress Bar"] = {
        image = MEDIA_HELP .. "TrackerRoundedBorder.tga",
        desc = "Choose a square or rounded progress bar, or hide it.",
    },
    ["Tracker Viewer Text"] = {
        image = MEDIA_HELP .. "TrackerAutoColor.tga",
        desc =
        "Auto uses consistent contextual colors across guides, even with UI text-color matching enabled. Choose UI colors to use your selected UI style's text colors when available, or a preset or Custom for one fixed color.",
    },
    ["Match Kaliel Header Texture"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc = "Use Kaliel's selected header artwork or hidden-background setting.",
    },
    ["Match Kaliel Header Background Color"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc = "Use Kaliel's chosen header background color.",
    },
    ["Match Kaliel Header Font"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc = "Use Kaliel's header font, outline and shadow. Custom Viewer text sizes can override its size.",
    },
    ["Match Kaliel Header Text/Icon Color"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc = "Use Kaliel's title and collapse icon colors.",
    },
    ["Match Kaliel Header Button Color"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc = "Use Kaliel's header button color for the guide controls.",
    },
    ["Show Step in Chat on Step Change"] = {
        image = MEDIA_HELP .. "ChatCountTitles.tga",
        desc =
        "Show the current guide steps in your own chat when the step changes. Nothing is sent to other players.",
    },
    ["Chat Step Text"] = {
        image = MEDIA_HELP .. "ChatCountTitles.tga",
        desc = "Use contextual colors or choose one fixed color for guide steps in your own chat.",
    },
    ["Chat Sticky Summary"] = {
        image = MEDIA_HELP .. "ChatCountTitles.tga",
        desc =
        "Choose whether your chat includes a sticky summary, and whether it shows the count or titles. Polestar summarizes along-the-way goals.",
    },
    ["Hide Zygor's Native Frame"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc =
        "Hide Zygor's original guide window while keeping its guide progress, waypoints, guide picker and menus available.",
    },
    ["Hide RestedXP Native Guide Frames"] = {
        image = MEDIA_HELP .. "TrackerViewer.tga",
        desc =
        "Hide RestedXP's original guide windows without pausing the guide. Item, targeting, timer and party windows remain available.",
    },
}

Data.COLOR_OPTION_VALUE_PREVIEWS = {
    [C.WORLD_OVERLAY_COLOR_AUTO] = {
        desc = "Auto changes colors according to the destination, quest state, travel type or source addon.",
    },
}

Data.OPTION_VALUE_PREVIEWS = {
    ["Arrow Skin"] = {
        [C.SKIN_STARLIGHT] = { image = MEDIA_HELP .. "Starlight.tga", desc = "Zygor Starlight arrow skin." },
        [C.SKIN_STEALTH] = { image = MEDIA_HELP .. "Stealth.tga", desc = "Zygor Stealth arrow skin." },
        ["AWP"] = {
            image = MEDIA_HELP .. "AWP.tga",
            desc = "AWP arrow skin.",
        },
        ["AWP Bomber"] = {
            image = MEDIA_HELP .. "AWPBomber.tga",
            desc = "AWP Bomber arrow skin.",
        },
        ["AWP Modern"] = {
            image = MEDIA_HELP .. "AWPModern.tga",
            desc = "AWP Modern arrow skin.",
        },
        ["Alliance"] = {
            image = MEDIA_HELP .. "Alliance.tga",
            desc = "Alliance arrow skin.",
        },
        ["Horde"] = {
            image = MEDIA_HELP .. "Horde.tga",
            desc = "Horde arrow skin.",
        },
    },
    ["Hide Step Backgrounds Until Mouseover"] = {
        ["Disabled"] = {
            image = MEDIA_HELP .. "MinimalMode.tga",
            desc = "Keep normal step backgrounds and line colors while the guide window is compacted.",
        },
        ["Hide Step Backgrounds"] = {
            image = MEDIA_HELP .. "MinimalModeHideBG.tga",
            desc = "Hide step backgrounds until you move the mouse over the guide window.",
        },
        ["Hide Step Backgrounds + Line Colors"] = {
            image = MEDIA_HELP .. "MinimalModeHideBGColors.tga",
            desc = "Hide step backgrounds and goal line colors until you move the mouse over the guide window.",
        },
    },
    ["Auto Take Flight Paths"] = {
        [C.FLIGHT_MAP_AUTO_TAKE_DISABLED] = {
            image = MEDIA_HELP .. "FlightHighlight.tga",
            desc = "Choose every flight manually. AWP can still highlight the intended destination.",
        },
        [C.FLIGHT_MAP_AUTO_TAKE_EXACT] = {
            image = MEDIA_HELP .. "FlightHighlight.tga",
            desc =
            "Automatically take a flight only when the route's destination flight node matches a reachable flight.",
        },
        [C.FLIGHT_MAP_AUTO_TAKE_STRONG] = {
            image = MEDIA_HELP .. "FlightHighlight.tga",
            desc =
            "Automatically take exact matches or flights with a single nearby match. When the route supplies a destination name, that name must also match.",
        },
    },
    ["Flight Map Taxi List Side"] = {
        ["auto"] = {
            image = MEDIA_HELP .. "TaxiList.tga",
            desc =
            "Open the Taxi List on the side with available screen space and adjust its position as the flight window moves.",
        },
        ["left"] = {
            image = MEDIA_HELP .. "TaxiList.tga",
            desc = "Open the Taxi List on the left side of the flight window.",
        },
        ["right"] = {
            image = MEDIA_HELP .. "TaxiList.tga",
            desc = "Open the Taxi List on the right side of the flight window.",
        },
    },
    ["Tracker Viewer Progress Bar"] = {
        ["square"] = {
            image = MEDIA_HELP .. "TrackerSquareBorder.tga",
            desc = "Uses a square progress bar.",
        },
        ["rounded"] = {
            image = MEDIA_HELP .. "TrackerRoundedBorder.tga",
            desc = "Uses a rounded progress bar.",
        },
        ["none"] = {
            image = MEDIA_HELP .. "TrackerNoProgress.tga",
            desc = "Hides the progress bar.",
        },
    },
    ["Tracker Viewer Text"] = {
        [C.WORLD_OVERLAY_COLOR_AUTO] = {
            image = MEDIA_HELP .. "TrackerAutoColor.tga",
            desc =
            "Use consistent contextual colors for NPC headings, learning, warnings, completed objectives and skipped work. UI text-color matching does not override Auto.",
        },
        [C.WORLD_OVERLAY_COLOR_CUSTOM] = {
            image = MEDIA_HELP .. "TrackerWhiteColor.tga",
            desc = "Use your chosen custom text color. The preview shows white as an example.",
        },
    },
    ["Chat Step Text"] = {
        [C.WORLD_OVERLAY_COLOR_AUTO] = {
            image = MEDIA_HELP .. "ChatCountTitles.tga",
            desc = "Use contextual colors when displaying guide steps in your own chat.",
        },
        [C.WORLD_OVERLAY_COLOR_CUSTOM] = {
            image = MEDIA_HELP .. "ChatColorWhite.tga",
            desc =
            "Use your chosen custom color for guide steps in your own chat. The preview shows white as an example.",
        },
    },
    ["Chat Sticky Summary"] = {
        [C.ZYGOR_STEP_CHAT_STICKY_NONE] = {
            image = MEDIA_HELP .. "ChatStickyDisabled.tga",
            desc = "Omit the normal sticky summary from automatic and on-demand guide chat output.",
        },
        [C.ZYGOR_STEP_CHAT_STICKY_COUNT] = {
            image = MEDIA_HELP .. "ChatCountOnly.tga",
            desc = "Show only the number of active sticky steps or along-the-way goals in the normal chat summary.",
        },
        [C.ZYGOR_STEP_CHAT_STICKY_TITLES] = {
            image = MEDIA_HELP .. "ChatCountTitles.tga",
            desc =
            "Show the count and titles of active sticky steps or along-the-way goals in the normal chat summary.",
        },
    },
    ["Manual Click Queue Behavior"] = {
        ["ask"] = {
            image = MEDIA_HELP .. "ManualQueueAsk.tga",
            desc = "Ask whether to create a queue, replace the active queue or append the new waypoint.",
        },
    },
    ["Hide During Combat"] = {
        [C.COMBAT_HIDE_MODE_DISABLED] = { desc = "Keep the TomTom arrow and world overlay visible during combat. The travel action button still hides." },
        [C.COMBAT_HIDE_MODE_TOMTOM] = { desc = "Hide the TomTom arrow during combat and restore it afterward. The travel action button still hides." },
        [C.COMBAT_HIDE_MODE_OVERLAY] = { desc = "Hide the world overlay during combat and restore it afterward. The TomTom arrow stays visible. The travel action button still hides." },
        [C.COMBAT_HIDE_MODE_BOTH] = { desc = "Hide the TomTom arrow and world overlay during combat, then restore them afterward. The travel action button also hides." },
    },
    ["Quick-Start Popup"] = {
        [C.STARTUP_HELP_MODE_ACCOUNT] = { desc = "Shows the first-time quick-start guide once per account." },
        [C.STARTUP_HELP_MODE_CHARACTER] = { desc = "Shows the first-time quick-start guide once per character." },
        [C.STARTUP_HELP_MODE_DISABLED] = { desc = "Disables the automatic first-time quick-start guide on login." },
    },
    ["What's New Popup"] = {
        [C.STARTUP_HELP_MODE_ACCOUNT] = { desc = "Shows What's New once per addon update per account." },
        [C.STARTUP_HELP_MODE_CHARACTER] = { desc = "Shows What's New once per addon update per character." },
        [C.STARTUP_HELP_MODE_DISABLED] = { desc = "Disables automatic What's New popups after addon updates." },
    },
    ["Context Display"] = {
        [C.WORLD_OVERLAY_CONTEXT_DISPLAY_DIAMOND_ICON] = { image = MEDIA_HELP .. "FullContext.tga", desc = "Shows both the context diamond and destination icon." },
        [C.WORLD_OVERLAY_CONTEXT_DISPLAY_ICON_ONLY] = { image = MEDIA_HELP .. "IconOnly.tga", desc = "Shows the destination icon without the backing diamond." },
        [C.WORLD_OVERLAY_CONTEXT_DISPLAY_HIDDEN] = { image = MEDIA_HELP .. "ContextHidden.tga", desc = "Hides both the context diamond and destination icon." },
    },
    ["Waypoint"] = {
        [C.WORLD_OVERLAY_WAYPOINT_MODE_FULL] = { image = MEDIA_HELP .. "Waypoint.tga", desc = "Show the long-range destination marker." },
        [C.WORLD_OVERLAY_WAYPOINT_MODE_DISABLED] = { desc = "Hide the long-range destination marker." },
    },
    ["Footer Text"] = {
        [C.WORLD_OVERLAY_INFO_ALL] = { image = MEDIA_HELP .. "WaypointFooterAll.tga", desc = "Show the destination name, distance and estimated arrival time when available." },
        [C.WORLD_OVERLAY_INFO_DISTANCE] = { image = MEDIA_HELP .. "WaypointFooterDistance.tga", desc = "Shows only the distance." },
        [C.WORLD_OVERLAY_INFO_ARRIVAL] = { image = MEDIA_HELP .. "WaypointFooterArrivalTime.tga", desc = "Shows only the estimated arrival time." },
        [C.WORLD_OVERLAY_INFO_DESTINATION] = { image = MEDIA_HELP .. "WaypointFooterDestinationName.tga", desc = "Shows only the destination name." },
        [C.WORLD_OVERLAY_INFO_NONE] = { image = MEDIA_HELP .. "WaypointFooterNone.tga", desc = "Hides waypoint footer text." },
    },
    ["Beacon Style"] = {
        [C.WORLD_OVERLAY_BEACON_STYLE_BEACON] = { image = MEDIA_HELP .. "Beacon.tga", desc = "Show the vertical light beacon at the destination." },
        [C.WORLD_OVERLAY_BEACON_STYLE_BASE] = { image = MEDIA_HELP .. "BaseOnly.tga", desc = "Shows only the destination base marker." },
        [C.WORLD_OVERLAY_BEACON_STYLE_DISTANCE] = { image = MEDIA_HELP .. "Waypoint.tga", desc = "Show the full beacon at a distance, then switch to the ground marker as you approach." },
        [C.WORLD_OVERLAY_BEACON_STYLE_OFF] = { image = MEDIA_HELP .. "BeaconOff.tga", desc = "Hide the beacon and ground marker." },
    },
    ["Pinpoint Mode"] = {
        [C.WORLD_OVERLAY_PINPOINT_MODE_FULL] = { image = MEDIA_HELP .. "Pinpoint.tga", desc = "Show the close-range marker, information plaque and context icon." },
        [C.WORLD_OVERLAY_PINPOINT_MODE_NO_PLAQUE] = { image = MEDIA_HELP .. "PinpointPlaqueOff.tga", desc = "Show the close-range marker without the information plaque." },
        [C.WORLD_OVERLAY_PINPOINT_MODE_DISABLED] = { image = MEDIA_HELP .. "PinpointOff.tga", desc = "Hide the close-range destination display." },
    },
    ["Plaque Style"] = {
        [C.WORLD_OVERLAY_PLAQUE_FANTASY] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_FANTASY, desc = "Fantasy: the original illustrated pinpoint plaque." },
        [C.WORLD_OVERLAY_PLAQUE_MINIMAL] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_MINIMAL, desc = "A compact dark plaque with a fine border and subtle shading." },
        [C.WORLD_OVERLAY_PLAQUE_FOREVER] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_FOREVER, desc = "A bronze frame with angled corners. Available on both clients without an additional UI addon." },
        [C.WORLD_OVERLAY_PLAQUE_BLIZZARD] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_BLIZZARD, desc = "A silver frame with angled corners. Available on both clients without an additional UI addon." },
        [C.WORLD_OVERLAY_PLAQUE_CLASSIC] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_CLASSIC, desc = "A traditional game dialog border around a compact dark panel." },
        [C.WORLD_OVERLAY_PLAQUE_CLEAN] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_CLEAN, desc = "A rounded dark panel with a thin neutral border." },
        [C.WORLD_OVERLAY_PLAQUE_MODERN] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_MODERN, desc = "A rounded panel with a warm border, subtle bevel and soft shadow. No additional UI addon required." },
        [C.WORLD_OVERLAY_PLAQUE_GLOWING_GEMS] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_GLOWING_GEMS, desc = "A gemmed plaque with animated glow support." },
        [C.WORLD_OVERLAY_PLAQUE_HORDE] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_HORDE, desc = "A Horde-themed pinpoint plaque." },
        [C.WORLD_OVERLAY_PLAQUE_ALLIANCE] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_ALLIANCE, desc = "An Alliance-themed pinpoint plaque." },
        [C.WORLD_OVERLAY_PLAQUE_FUTURE] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_FUTURE, desc = "The original illustrated Modern design, now named Future." },
        [C.WORLD_OVERLAY_PLAQUE_STEAMPUNK] = { plaqueType = C.WORLD_OVERLAY_PLAQUE_STEAMPUNK, desc = "A brass steampunk pinpoint plaque." },
    },
}

Data.SEARCH_FILTERS = {
    { value = "all",          text = "All Settings" },
    { value = "new",          text = "New Settings",     desc = "Settings added in this version." },
    { value = "updated",      text = "Updated Settings", desc = "Existing settings changed in this version." },
    { value = "navigation",   text = "Navigation Flow",  desc = "Routing, queues, personal waypoints and quest tracking." },
    { value = "visual",       text = "Visual Markers",   desc = "World markers, destination plaques, off-screen indicators and the TomTom arrow." },
    { value = "sizing",       text = "Size & Opacity",   desc = "Text sizes, scale, distance, opacity, position and height controls." },
    { value = "styles",       text = "Colors & Styles",  desc = "Skins, colors, plaques, context display, and text styling." },
    { value = "integrations", text = "Integrations",     desc = "Guide addons, travel planners, objective trackers, UI styles, flight timing and other addon support." },
}

Data.OPTION_PREVIEWS["Hide Polestar Native Guide Frame"] = {
    image = MEDIA_HELP .. "TrackerViewer.tga",
    desc =
    "Hide Polestar's original guide window without stopping the guide. Its picker, settings and item controls remain available.",
}

-- ============================================================
-- Tracker and integration availability
-- ============================================================

function Data.HasKalielHeaderSettings()
    return type(NS.IsAddonLoaded) == "function" and NS.IsAddonLoaded("!KalielsTracker")
        and rawget(_G, "KT_ObjectiveTrackerFrame") ~= nil
end

local sharedGuideOptions = {
    {
        id = "enabled",
        page = "viewer",
        label = "Enable Tracker Viewer",
        desc =
        "Show this guide's steps inside your objective tracker. Dedicated tracker integrations are recommended. Blizzard docking is experimental.",
        tags =
        "enable show guide steps dock embedded objective quest tracker kaliel blizzard experimental dedicated custom host gw2 daylight questie ellesmere",
        zygorAdded = "4.1.0",
        zygorUpdated = "4.2.0"
    },
    {
        id = "hideProviderName",
        page = "viewer",
        label = "Hide Guide Addon Name",
        desc =
        "Hide the addon name beside this Viewer's controls. The name remains in the progress and guide-menu tooltips.",
        tags = "hide guide provider name addon label header compact spacing tooltip hover"
    },
    {
        id = "hideGuideTitle",
        page = "viewer",
        label = "Hide Guide Title",
        desc =
        "Hide the current guide's title. The title remains in the progress and guide-menu tooltips. Guide switching stays in the menu.",
        tags = "hide guide title heading name header compact spacing tooltip hover"
    },
    {
        id = "compactActiveIndicator",
        page = "viewer",
        label = "Compact Active Indicator",
        desc =
        "Use a small green dot in place of the Active label when multiple Viewers are enabled. Narrow headers use the dot automatically.",
        tags = "active green dot navigation indicator header compact"
    },
    {
        id = "nativeWarning",
        page = "viewer",
        label = "Show Native Docking Warning Popup",
        desc =
        "Show a warning about blocked actions after login or reload when a Tracker Viewer uses Blizzard's Objective Tracker.",
        tags = "blizzard native docking warning popup taint risk reminder login reload",
        zygorAdded = "4.1.2"
    },
    {
        id = "progressStyle",
        page = "viewer",
        label = "Tracker Viewer Progress Bar",
        desc = "Choose a square or rounded progress bar, or hide it.",
        tags = "progress bar square rounded border percent header step completion",
        zygorAdded = "4.1.0"
    },
    {
        id = "textColorMode",
        page = "viewer",
        label = "Tracker Viewer Text",
        desc =
        "Auto uses consistent contextual colors across guides, even with UI text-color matching enabled. Choose UI colors to use your selected UI style's text colors when available, or a preset or Custom for one fixed color.",
        tags =
        "contextual semantic theme UI colors settings tint text palette training npc auto style fixed preset custom warning completed skipped learning headings",
        zygorAdded = "4.1.0",
        zygorUpdated = "5.0.0"
    },
    {
        id = "customTextSizes",
        page = "viewer",
        label = "Use custom Viewer text sizes",
        desc =
        "Set heading, goal, notes/context and progress text sizes independently for this guide. Turn off to use inherited tracker or UI sizes. Font, outline and shadow stay the same.",
        tags =
        "font text size scale heading goal body notes context progress readability typography inherited override custom slider UI style"
    },
    {
        id = "ktHeaderTexture",
        page = "viewer",
        label = "Match Kaliel Header Texture",
        desc = "Use Kaliel's selected header artwork or hidden-background setting.",
        tags = "kaliel kt header texture artwork sprites background",
        requiresKaliel = true,
        zygorAdded = "4.1.1"
    },
    {
        id = "ktHeaderBackgroundColor",
        page = "viewer",
        label = "Match Kaliel Header Background Color",
        desc = "Use Kaliel's chosen header background color.",
        tags = "kaliel kt header background colors border class",
        requiresKaliel = true,
        zygorAdded = "4.1.1"
    },
    {
        id = "ktHeaderFont",
        page = "viewer",
        label = "Match Kaliel Header Font",
        desc = "Use Kaliel's header font, outline and shadow. Custom Viewer text sizes can override its size.",
        tags = "kaliel kt header font face size outline shadow",
        requiresKaliel = true,
        zygorAdded = "4.1.1"
    },
    {
        id = "ktHeaderTextIconColor",
        page = "viewer",
        label = "Match Kaliel Header Text/Icon Color",
        desc = "Use Kaliel's title and collapse icon colors.",
        tags = "kaliel kt header text icon collapse indicator color",
        requiresKaliel = true,
        zygorAdded = "4.1.1"
    },
    {
        id = "ktHeaderButtonColor",
        page = "viewer",
        label = "Match Kaliel Header Button Color",
        desc = "Use Kaliel's header button color for the guide controls.",
        tags = "kaliel kt header button color controls",
        requiresKaliel = true,
        zygorAdded = "4.1.1"
    },
    {
        id = "chatOutputOnChange",
        page = "chat",
        label = "Show Step in Chat on Step Change",
        desc =
        "Show the current guide steps in your own chat when the step changes. Nothing is sent to other players.",
        tags = "chat step announce output local on step change",
        zygorAdded = "4.1.0"
    },
    {
        id = "chatTextColorMode",
        page = "chat",
        label = "Chat Step Text",
        desc = "Use contextual colors or choose one fixed color for guide steps in your own chat.",
        tags = "chat local contextual text color tint custom fixed",
        zygorAdded = "4.1.0"
    },
    {
        id = "chatStickySummary",
        page = "chat",
        label = "Chat Sticky Summary",
        desc =
        "Choose whether your chat includes a sticky summary, and whether it shows the count or titles. Polestar summarizes along-the-way goals.",
        tags = "chat sticky stickies count titles summary local output",
        zygorAdded = "4.1.0"
    },
}
Data.GUIDE_OPTIONS = {}
for _, option in ipairs(sharedGuideOptions) do Data.GUIDE_OPTIONS[option.id] = option end
Data.OPTION_PREVIEWS[Data.GUIDE_OPTIONS.nativeWarning.label].desc = Data.GUIDE_OPTIONS.nativeWarning.desc

Data.OPTION_PREVIEWS[Data.GUIDE_OPTIONS.enabled.label] = {
    image = MEDIA_HELP .. "TrackerViewer.tga",
    desc = Data.GUIDE_OPTIONS.enabled.desc,
}

Data.UI_STYLE = {
    label = "UI Style",
    desc =
    "Match your UI or choose AWP for its original look. Automatic uses the only available UI style or asks you to choose when several are available. If your selected addon is unavailable, AWP uses its own look and remembers your choice. Each Tracker Viewer and area keeps its own settings."
}
Data.GUIDE_VIEWER_ORDER = {
    label = "Guide Viewer Order",
    desc =
    "Drag guides into the order you want them to appear in the tracker. Search Nearby checks supported guide addons in the same order."
}
Data.FLIGHT_ROUTE_MARKER = {
    label = "Show Flight Map Route Marker",
    desc =
    "Highlight the intended flight destination when your route includes a flight path. Works on Retail and Forever."
}

-- ============================================================
-- Setting options
-- ============================================================

local function BaseOptions()
    return {
        { key = "profiles", label = "Settings Profiles", desc = "Create, duplicate and manage profiles. Use the account default or choose a different profile for this character.",        added = "5.0.0", tags = "profile profiles account character default duplicate rename delete switch layout" },
        { key = "profiles", label = "Import",            desc = "Review a settings string, select the sections to import, and create or update a profile. Layout is excluded by default.", added = "5.0.0", tags = "profile import restore paste settings string share" },
        { key = "profiles", label = "Export",            desc = "Copy a profile as a settings string for backup or sharing between Retail and Forever.",                                   added = "5.0.0", tags = "profile export backup copy share settings string" },
        {
            key = "general",
            label = Data.GUIDE_VIEWER_ORDER.label,
            desc = Data.GUIDE_VIEWER_ORDER.desc,
            added = "5.0.0",
            tags = "guide viewer tracker provider order reorder drag sorting top bottom nearby service search priority"
        },
        { key = "general", label = "Reset individual settings", desc = "Restore one changed setting to its default without resetting your profile. Hover Reset to see the default.", added = "5.0.0",                                             tags = "reset default defaults restore undo settings options daylight per setting" },
        { key = "about",   label = "About",                     desc = Data.ABOUT_SUMMARY,                                                                                           tags = "addon overview information features navigation help" },
        { key = "general", label = "Enable Routing",            desc = SettingDescription["Enable Routing"],                                                                         added = "3.0.0",                                             updated = "4.0.0",                                                                 note = "Added navigation management and selectable travel planners in v4.", tags = "route routing navigation ownership enable disable on off" },
        {
            key = "general",
            label = Data.TRAVEL_PLANNER.label,
            desc = Data.TRAVEL_PLANNER.desc,
            scopes = { navigation = true, integrations = true },
            added = "4.0.0",
            updated = "5.0.0",
            note = "Available planners depend on which addons and travel data you have on this client.",
            tags =
                "routing backend route planner travel backend direct tomtom farstrider mapzeroth zygor polestar questierouter dugi taxi system " ..
                "forever retail fallback recovery preferred retry walking roads streets terrain road preference astral recall escort follower pathfinding route calculation",
        },
        { key = "general",      label = "Follow ground paths while flying",          desc = SettingDescription["Follow ground paths while flying"],                                                                                       added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "walking flying flight skyriding mounted ground roads terrain path shortcut progression required stops retail forever" },
        { key = "general",      label = Data.FLIGHT_ROUTE_MARKER.label,              desc = Data.FLIGHT_ROUTE_MARKER.desc,                                                                                                                added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "flight map flightmap taxi flight path taxi node marker route zygor librover mapzeroth farstrider fly fp inflight auto automatic" },
        { key = "general",      label = "Auto Take Flight Paths",                    desc = Data.OPTION_PREVIEWS["Auto Take Flight Paths"].desc,                                                                                          added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "flight map flightmap taxi flight path auto take exact strong disabled zygor librover mapzeroth farstrider alt suppress fly fp" },
        { key = "general",      label = "Show Flight Map Taxi List",                 desc = Data.OPTION_PREVIEWS["Show Flight Map Taxi List"].desc,                                                                                       added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "flight map flightmap taxi flight path list catalog favorites recent current zone search route destination fly fp" },
        { key = "general",      label = "Flight Map Taxi List Side",                 desc = Data.OPTION_PREVIEWS["Flight Map Taxi List Side"].desc,                                                                                       added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "flight map flightmap taxi flight path list catalog side left right auto destination fly fp" },
        { key = "general",      label = "Flight Map Taxi List Text Size",            desc = Data.OPTION_PREVIEWS["Flight Map Taxi List Text Size"].desc,                                                                                  added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "flight map flightmap taxi flight path list catalog text size font destination readable readability" },
        { key = "general",      label = "Hide During Combat",                        desc = Data.OPTION_PREVIEWS["Hide During Combat"].desc,                                                                                              added = "4.0.0b",                                                                                                                                                                                                                                                                                                                                       tags = "combat hide tomtom arrow travel button special action overlay world overlay both disabled" },
        { key = "general",      label = "Quick-Start Popup",                         desc = Data.OPTION_PREVIEWS["Quick-Start Popup"].desc,                                                                                               added = "4.0.0b",                                                                                                                                                                                                                                                                                                                                       tags = "help popup login startup account character disabled first time quick start overview guide" },
        { key = "general",      label = "What's New Popup",                          desc = Data.OPTION_PREVIEWS["What's New Popup"].desc,                                                                                                added = "4.0.0b",                                                                                                                                                                                                                                                                                                                                       tags = "whats new changelog popup login startup account character disabled updates release notes" },
        { key = "general",      label = "Show Minimap Button",                       desc = Data.OPTION_PREVIEWS["Show Minimap Button"].desc,                                                                                             added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "minimap minimapbutton button addon compartment addoncompartment icon broker ldb databroker quick menu settings help queue zygor tracker viewer show hide toggle reset search nearby services vendor repair trainer mailbox" },
        { key = "general",      label = "Manual Click Queue Behavior",               desc = Data.OPTION_PREVIEWS["Manual Click Queue Behavior"].desc,                                                                                     added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        note = "Adds explicit create, replace, append, and ask behavior for map clicks.",                                                                                                                                                   tags = "create new queue replace active append ask prompt map click quest shortcut /way itinerary" },
        { key = "general",      label = "Preserve Imported and Multi-Stop Queues",   desc = "When using Replace Active, keep imported and multi-stop queues saved at their current stop and navigate to the new destination separately.", added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "preserve protect pause replace active imported import ttpaste multi stop manual queue waypoint" },
        { key = "general",      label = "Auto-Clear Manual Waypoints on Arrival",    desc = "Automatically clear a manual destination when you reach it, not at intermediate travel steps.",                                              added = "2.3.0",                                                                                                                                                                                                                                                                                                                                        tags = "manual waypoint queue arrival destination automatic clear remove complete" },
        { key = "general",      label = "Manual Waypoint Clear Distance",            desc = "Choose how close you must be to a manual destination before it clears automatically.",                                                       added = "2.3.0",                                                                                                                                                                                                                                                                                                                                        tags = "manual waypoint arrival radius range yards threshold clear remove distance" },
        { key = "general",      label = "Auto-Route Tracked Quests",                 desc = "Automatically route newly tracked quests without interrupting a guide that is currently directing navigation.",                              added = "3.1.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Updated to protect the active guide while following tracked quests.",                                                                                                                              tags = "quest tracked tracking watched watch automatic route blizzard guide authority protected" },
        { key = "general",      label = "Auto-Clear Untracked Quests",               desc = "Remove matching quest routes and queue entries when you stop tracking a quest.",                                                             added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "quest tracking untracking queue clear" },
        { key = "general",      label = "Auto-Clear Supertracked Quests on Arrival", desc = "Clear the route to a supertracked quest when you reach its destination.",                                                                    added = "3.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "quest supertrack supertracked arrival destination automatic clear remove complete blizzard" },
        { key = "general",      label = "Adopt Waypoints from Unknown Addons",       desc = "Allow supported waypoint requests from addons that do not have a dedicated AWP integration.",                                                added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "addon allowlist blocklist worldquesttab" },
        { key = "general",      label = "Detected Addon Callers",                    desc = "Review addons that have requested waypoints and choose whether to allow or block them.",                                                     added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "addon allowlist blocklist" },
        { key = "general",      label = "Addon Allowlist",                           desc = "Enter addon folder names that AWP may accept waypoints from through general addon support.",                                                 added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "addon allowlist allow" },
        { key = "general",      label = "Addon Blocklist",                           desc = "Enter addon folder names that AWP should ignore through general addon support.",                                                             added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "addon blocklist block" },
        { key = "tomtom",       label = "Use Custom Arrow Skin",                     desc = Data.OPTION_PREVIEWS["Use Custom Arrow Skin"].desc,                                                                                           added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added support for more arrow skins.",                                                                                                                                                              tags = "zygor starlight stealth" },
        { key = "tomtom",       label = "Arrow Skin",                                desc = Data.OPTION_PREVIEWS["Arrow Skin"].desc,                                                                                                      added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Lists available arrow skins, including Zygor skins when installed.",                                                                                                                               tags = "tomtom default zygor starlight stealth awp awp bomber awp modern alliance horde" },
        { key = "tomtom",       label = "TomTom Arrow Scale",                        desc = "Make the custom TomTom arrow larger or smaller.",                                                                                            added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Moved into the v4 arrow skin settings.",                                                                                                                                                           tags = "zygor arrow scale" },
        { key = "tomtom",       label = "Special Travel Button Scale",               desc = Data.OPTION_PREVIEWS["Special Travel Button Scale"].desc,                                                                                     added = "4.0.0",                                                                                                                                                                                                                                                                                                                                        note = "Adds a scale control for the special travel button.",                                                                                                                                                                       tags = "travel action button hearthstone portal item spell" },
        { key = "overlay",      label = "Enable 3D World Overlay",                   desc = Data.OPTION_PREVIEWS["Enable 3D World Overlay"].desc,                                                                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay 3d marker in world waypoint show hide toggle enable disable" },
        { key = "overlay",      label = "Fade on Hover",                             desc = Data.OPTION_PREVIEWS["Fade on Hover"].desc,                                                                                                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay 3d mouse mouseover hover fade transparency alpha" },
        { key = "overlay",      label = "Context Display",                           desc = "Show the context diamond and destination icon, just the icon, or neither.",                                                                  added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "context diamond + icon context diamond icon icon only hidden" },
        { key = "overlay",      label = "Context Diamond",                           desc = "Change the context diamond color.",                                                                                                          added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "overlay",      label = "Icons",                                     desc = "Change overlay icon color.",                                                                                                                 added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "waypoint",     label = "Waypoint",                                  desc = Data.OPTION_PREVIEWS["Waypoint"].desc,                                                                                                        added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "enabled disabled" },
        { key = "waypoint",     label = "Waypoint Size",                             desc = "Adjust the size of the world waypoint marker.",                                                                                              added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay marker scale frame large small sizing" },
        { key = "waypoint",     label = "Waypoint Min Size",                         desc = "Set the smallest size the waypoint marker can reach as its size adjusts with distance.",                                                     added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay marker scale minimum min dynamic clamp distance sizing" },
        { key = "waypoint",     label = "Waypoint Max Size",                         desc = "Set the largest size the waypoint marker can reach as its size adjusts with distance.",                                                      added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay marker scale maximum max dynamic clamp distance sizing" },
        { key = "waypoint",     label = "Waypoint Opacity",                          desc = "Change waypoint marker opacity.",                                                                                                            added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "waypoint",     label = "Vertical Offset",                           desc = "Move the waypoint marker up or down.",                                                                                                       added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay marker height position up down vertical z offset" },
        { key = "waypoint",     label = "Beacon Style",                              desc = "Show the full light beacon, only the ground marker, switch between them by distance, or hide both.",                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay beam marker beacon base only distance based off disabled style" },
        { key = "waypoint",     label = "Beacon Base Distance",                      desc = "Choose how close you must be before the distance-based beacon switches to the ground marker.",                                               added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay beacon base only switch range threshold yards distance" },
        { key = "waypoint",     label = "Beacon Opacity",                            desc = "Change beacon opacity.",                                                                                                                     added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "waypoint",     label = "Base Vertical Offset",                      desc = "Move the ground marker up or down.",                                                                                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay beacon base only height position up down vertical z offset" },
        { key = "waypoint",     label = "Use Meters instead of Yards",               desc = "Show distances in meters instead of yards in the world overlay.",                                                                            added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay distance units metric meters metres yards measurement" },
        { key = "waypoint",     label = "Footer Text",                               desc = "Choose whether the waypoint footer shows the destination name, distance, estimated arrival time, all details or nothing.",                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "all distance arrival time destination name none" },
        { key = "waypoint",     label = "Info Text Size",                            desc = "Adjust the size of the waypoint footer text.",                                                                                               added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "world overlay footer font text scale destination distance arrival time sizing" },
        { key = "waypoint",     label = "Info Text Opacity",                         desc = "Adjust the visibility of the waypoint footer text.",                                                                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "waypoint",     label = "Distance/Arrival Time Opacity",             desc = "Adjust the visibility of distance and arrival time text.",                                                                                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "waypoint",     label = "Waypoint Text",                             desc = "Change waypoint footer text color.",                                                                                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "waypoint",     label = "Beacon",                                    desc = "Change 3D beacon color.",                                                                                                                    added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "pinpoint",     label = "Pinpoint Mode",                             desc = Data.OPTION_PREVIEWS["Pinpoint Mode"].desc,                                                                                                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "full plaque off no plaque disabled box dialog popup overhead" },
        { key = "pinpoint",     label = "Show Pinpoint At",                          desc = "Choose how close you must be before the overlay switches to the Pinpoint marker.",                                                           added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "close range switch threshold radius yards marker display distance" },
        { key = "pinpoint",     label = "Hide Pinpoint At",                          desc = "Choose how close you must be before the Pinpoint marker disappears. This does not clear the route.",                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "arrival range threshold radius yards marker hide disappear complete distance" },
        { key = "pinpoint",     label = "Pinpoint Size",                             desc = SettingDescription["Pinpoint Size"],                                                                                                          added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "close range marker scale large small sizing world overlay" },
        { key = "pinpoint",     label = "Pinpoint Opacity",                          desc = "Change pinpoint opacity.",                                                                                                                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "pinpoint",     label = "Plaque Background Opacity",                 desc = SettingDescription["Plaque Background Opacity"],                                                                                              added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "plaque panel background fill middle opacity alpha transparent transparency style default" },
        { key = "pinpoint",     label = "Plaque Border Opacity",                     desc = SettingDescription["Plaque Border Opacity"],                                                                                                  added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "plaque frame border trim rim outline shadow bevel opacity alpha transparent transparency" },
        { key = "pinpoint",     label = "Plaque Border Thickness",                   desc = SettingDescription["Plaque Border Thickness"],                                                                                                added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "plaque frame border rim outline thickness width size pixels padding minimal clean modern" },
        { key = "pinpoint",     label = "Plaque Style",                              desc = SettingDescription["Plaque Style"],                                                                                                           added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "5.0.0",                                                                                                                                                                                                                  tags = "fantasy default minimal minimalist forever blizzard classic clean modern future compact dark rounded chamfer bronze silver shell border gradient glowing gems horde alliance steampunk steam punk" },
        { key = "pinpoint",     label = "Animate Plaque Effects",                    desc = SettingDescription["Animate Plaque Effects"],                                                                                                 added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "animation animated pulse glow gems effects on off enable disable style" },
        { key = "pinpoint",     label = "Show Destination Info",                     desc = "Show the title inside the pinpoint plaque.",                                                                                                 added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "title name label target text plaque marker show hide" },
        { key = "pinpoint",     label = "Show Extended Info",                        desc = "Show quest or guide context in the plaque.",                                                                                                 added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "quest guide context objective details subtext plaque marker show hide" },
        { key = "pinpoint",     label = "Show Coordinate Fallback",                  desc = SettingDescription["Show Coordinate Fallback"],                                                                                               added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "coords coordinates map position x y fallback text plaque marker show hide" },
        { key = "pinpoint",     label = "Show Pinpoint Arrows",                      desc = "Show the animated downward arrows that point to the destination.",                                                                           added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "chevrons arrows downward direction animation marker show hide" },
        { key = "pinpoint",     label = "Base Pinpoint Height",                      desc = "Move the close-range marker up or down.",                                                                                                    added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "marker height position up down vertical z offset world overlay" },
        { key = "pinpoint",     label = "Camera Pinpoint Height",                    desc = "Adjust how the close-range marker's height changes with the camera angle.",                                                                  added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "marker height position camera pitch angle dynamic vertical z offset" },
        { key = "pinpoint",     label = "Pinpoint Title",                            desc = "Change pinpoint title color.",                                                                                                               added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "pinpoint",     label = "Pinpoint Subtext",                          desc = "Change pinpoint subtext color.",                                                                                                             added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "pinpoint",     label = "Pinpoint Plaque",                           desc = "Change pinpoint plaque color.",                                                                                                              added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "pinpoint",     label = "Animated Parts",                            desc = "Change plaque gem and glow colors.",                                                                                                         added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "pinpoint",     label = "Chevrons",                                  desc = "Change pinpoint chevron colors.",                                                                                                            added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "navigator",    label = "Enable Navigator",                          desc = Data.OPTION_PREVIEWS["Enable Navigator"].desc,                                                                                                added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "offscreen off screen arrow direction indicator show hide toggle enable disable" },
        { key = "navigator",    label = "Navigator Size",                            desc = "Make the off-screen direction arrow larger or smaller.",                                                                                     added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "offscreen off screen arrow scale large small sizing" },
        { key = "navigator",    label = "Navigator Opacity",                         desc = "Change navigator opacity.",                                                                                                                  added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "transparency transparent alpha visibility" },
        { key = "navigator",    label = "Navigator Distance",                        desc = "Move the navigator closer to or farther away from the screen center.",                                                                       added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "offscreen off screen arrow position radius center near far offset" },
        { key = "navigator",    label = "Navigator Dynamic Distance",                desc = "Automatically adjust the arrow's distance from the screen center as you zoom the camera.",                                                   added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "offscreen off screen arrow position radius camera zoom automatic adaptive" },
        { key = "navigator",    label = "Navigator Arrow",                           desc = "Change navigator arrow color.",                                                                                                              added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        updated = "4.0.0",                                                                                                                                                                                                                  note = "Added contextual Auto colors and the Gray preset.",                                                                                                                                                tags = "color tint auto blue custom cyan gold gray green pink purple red silver white" },
        { key = "zygor",        label = "Show Only Guide Steps Until Mouseover",     desc = Data.OPTION_PREVIEWS["Show Only Guide Steps Until Mouseover"].desc,                                                                           added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "zygor guide viewer compact minimal mode mouseover collapse hide controls current step" },
        { key = "zygor",        label = "Hide Step Backgrounds Until Mouseover",     desc = SettingDescription["Hide Step Backgrounds Until Mouseover"],                                                                                  added = "3.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "hide step backgrounds hide step backgrounds + line colors line colors goal lines disabled mouseover zygor" },
        { key = "zygor",        label = "Hide Zygor's Native Frame",                 desc = Data.OPTION_PREVIEWS["Hide Zygor's Native Frame"].desc,                                                                                       added = "4.1.0",                                                                                                                                                                                                                                                                                                                                        tags = "tracker viewer hide native guide zygor frame viewer window fullsize big main visual cloak hidden minimap menu" },
        { key = "dugi",         label = "Hide Dugi Native Guide Frame",              desc = Data.OPTION_PREVIEWS["Hide Dugi Native Guide Frame"].desc,                                                                                    added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "dugi hide native floating guide frame model viewer npc preview cloak restore anchored small frame objective tracker safe runtime" },
        { key = "integrations", label = "Integrations",                              desc = "See supported addons, what they add to AWP, their load status and available download links.",                                                tags = "addons integrations tomtom zygor dugi dugisguideviewer restedxp rxp rxpguides polestar apr wowpro farstrider mapzeroth inflight kaliel kalielstracker objective tracker worldquesttab handynotes silverdragon rarescanner blizzard questierouter questie questiedb btwquests daylightui ellesmere elvui gw2_ui appearance compatibility timing" },
        { key = "release",      label = "Release Notes",                             desc = "Recent changes and version notes.",                                                                                                          tags = "changelog whats new updates versions history patch notes" },
        { key = "polestar",     label = "Open Polestar Settings",                    desc = "Open Polestar's settings to configure travel routes, class teleports, terrain walking and walking style.",                                   added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "polestar forever backend routing travel class teleports walk real paths terrain navigation roads safe route style settings walking packs" },
        { key = "polestar",     label = "Hide Polestar Native Guide Frame",          desc = Data.OPTION_PREVIEWS["Hide Polestar Native Guide Frame"].desc,                                                                                added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "polestar forever native frames hide cloak engine pause" },
        { key = "rxp",          label = "Hide RestedXP Native Guide Frames",         desc = Data.OPTION_PREVIEWS["Hide RestedXP Native Guide Frames"].desc,                                                                               added = "5.0.0",                                                                                                                                                                                                                                                                                                                                        tags = "restedxp rxp native frames hide cloak engine pause" },
    }
end

-- The settings window shares this catalog between search and release badges.
local cachedOptions, markersByPage
function Data.GetOptions()
    if cachedOptions then return cachedOptions, markersByPage end
    local options = BaseOptions()
    if not NS.IsWoWForever() then
        for index = #options, 1, -1 do
            local entry = options[index]
            if entry.key == "polestar" then
                table.remove(options, index)
            else
                if entry.tags then entry.tags = entry.tags:gsub(" polestar", ""):gsub(" questierouter", "") end
            end
        end
    end

    local guideActions = NS.Internal.GuideTrackerViewer and NS.Internal.GuideTrackerViewer.GuideActions
    for _, definition in ipairs(C.GUIDE_PROVIDERS) do
        if not definition.forever or NS.IsWoWForever() then
            for _, size in ipairs(C.GUIDE_VIEWER_TEXT_SIZES) do
                options[#options + 1] = {
                    key = definition.key,
                    page = "viewer",
                    label = size.label,
                    desc =
                        SettingDescription["Viewer Text Size"],
                    tags = definition.key .. " tracker viewer font text size heading goal body notes context progress"
                }
            end
            for _, option in ipairs(sharedGuideOptions) do
                local zygor = definition.key == "zygor"
                options[#options + 1] = {
                    key = definition.key,
                    page = option.page,
                    label = option.label,
                    desc = option.desc,
                    tags = definition.key .. " " .. option.tags,
                    requiresKaliel = option.requiresKaliel,
                    added = zygor and option.zygorAdded or "5.0.0",
                    updated = zygor and option.zygorUpdated or nil,
                    note = zygor and option.id == "enabled" and "Blizzard tracker docking is experimental." or nil
                }
            end
            for _, option in ipairs({
                { "Enable Guide Action Panel",         SettingDescription["Enable Guide Action Panel"] },
                { "Show Actions Beside Steps",         SettingDescription["Show Actions Beside Steps"] },
                { "Hide Native Action Controls",       SettingDescription["Hide Native Action Controls"] },
                { "Reset Guide Action Panel Position", "Restore this guide's action panel to its default position." },
            }) do
                options[#options + 1] = {
                    key = definition.key,
                    page = "actions",
                    label = option[1],
                    desc = option[2],
                    added = "5.0.0",
                    tags = definition.key ..
                        " guide viewer action panel inline buttons item toy spell target friendly hostile equipment pet extra helper cleanup combat secure native hide filters"
                }
            end
            if guideActions and guideActions.HasGroupedActions(definition.key) then
                options[#options + 1] = {
                    key = definition.key,
                    page = "actions",
                    label = "Grouped Actions Position",
                    desc =
                    "Choose whether step-wide action buttons appear above or below the objectives. Below is the default.",
                    added = "5.0.0",
                    tags = definition.key ..
                        " tracker viewer guide actions icons grouped position placement center above below objective"
                }
            end
            for _, category in ipairs(C.GUIDE_ACTION_TYPES) do
                local label = category.label
                options[#options + 1] = {
                    key = definition.key,
                    page = "actions",
                    label = "Show " .. label,
                    desc = "Filter " .. label:lower() .. " in this guide's action panel and inline buttons only.",
                    added = "5.0.0",
                    tags = definition.key .. " guide viewer action panel inline button category filter " .. label:lower()
                }
            end
            if definition.key == "apr" or definition.key == "wowpro" or definition.key == "questierouter" then
                options[#options + 1] = {
                    key = definition.key,
                    label = "Hide Native Guide Frame",
                    desc =
                    "Hide the original guide window while keeping the guide running. Some embedded actions must be available through AWP first, unless you explicitly hide the original action controls.",
                    added = "5.0.0",
                    tags = definition.key .. " guide addon hide native window frame"
                }
                options[#options + 1] = {
                    key = definition.key,
                    label = "Open " .. definition.label .. " Guide Browser",
                    desc = "Open the addon's native guide browser.",
                    tags = "guide selector chooser picker route"
                }
            end
            if definition.key == "questierouter" then
                options[#options + 1] = {
                    key = definition.key,
                    label = "Visible Tasks",
                    desc =
                    "Choose how many current and upcoming QuestieRouter tasks appear in the Viewer (up to 14, with one shown by default).",
                    added = "5.0.0",
                    tags = "questierouter guide tracker steps upcoming current task count"
                }
                options[#options + 1] = {
                    key = definition.key,
                    label = "Show QuestieRouter Banner",
                    desc = Data.OPTION_PREVIEWS["Show QuestieRouter Banner"].desc,
                    added = "5.0.0",
                    tags = "questie questierouter zone banner artwork picture header title quests progress static"
                }
            end
        end
    end

    local overviewLabels = {
        ["Show Only Guide Steps Until Mouseover"] = true,
        ["Hide Step Backgrounds Until Mouseover"] = true,
        ["Hide Zygor's Native Frame"] = true,
        ["Hide Dugi Native Guide Frame"] = true,
        ["Hide RestedXP Native Guide Frames"] = true,
        ["Hide Polestar Native Guide Frame"] = true,
        ["Hide Native Guide Frame"] = true,
        ["Open Polestar Settings"] = true,
        ["Open APR Guide Browser"] = true,
        ["Open WoWPro Guide Browser"] = true,
        ["Open QuestieRouter Guide Browser"] = true,
    }
    for _, entry in ipairs(options) do
        if Data.GUIDE_SECTIONS[entry.key] and not entry.page and not overviewLabels[entry.label] then
            entry.page = "viewer"
        end
    end

    options[#options + 1] = {
        key = "general",
        label = Data.UI_STYLE.label,
        desc = Data.UI_STYLE.desc,
        added = "5.0.0",
        tags =
        "appearance provider theme style skin automatic default popup chooser multiple daylight ellesmere elvui gw2_ui gw2ui gw2 classic modern forever blizzard"
    }
    for _, provider in ipairs(NS.Internal.Appearance.GetProviders()) do
        if provider.options then
            options[#options + 1] = {
                key = provider.id,
                label = "Enable " .. provider.label .. " Styling",
                desc = provider.options.desc,
                added = "5.0.0",
                tags = provider.id ..
                    " appearance theme skin fonts text colors header buttons progress plaque panels reset"
            }
        end
    end

    local markers = {}
    for _, entry in ipairs(options) do
        if entry.added or entry.updated or entry.note then
            local page = entry.page and entry.key .. "." .. entry.page or entry.key
            local rows = markers[page]
            if not rows then
                rows = {}
                markers[page] = rows
            end
            if not rows[entry.label] then rows[entry.label] = entry end
        end
    end
    cachedOptions, markersByPage = options, markers
    return options, markers
end
