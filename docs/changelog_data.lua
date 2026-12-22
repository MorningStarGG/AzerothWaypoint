local NS = _G.AzerothWaypointNS

NS.CHANGELOG_DATA = {
    {
        version = "5.3.2",
        sections = {
            {
                title = "Tracker Viewers and Guide Actions",
                entries = {
                    { text = "Zygor's vehicle exit button now uses Blizzard's vehicle exit icon. Missing or question-mark artwork uses the appropriate action icon or a category fallback across the Tracker Viewer, Guide Actions panel, and controller menu.",                                                        level = 1 },
                    { text = "Improved item, spell, equipment, extra action, pet, and pet battle icons when the guide supplies their identity. This includes AuroraGuide quest items, Polestar bag helpers, and WoWPro pet battle switches. Valid guide textures, sprite crops, atlases, and portraits are preserved.", level = 1 },
                    { text = "Uncached item and spell artwork can update when the corresponding data arrives. Pet and extra action artwork refreshes when relevant game events occur. Unrelated item and spell updates no longer trigger unnecessary action rebuilds, and repeated lookups reuse cached results.",      level = 1 },
                    { text = "Hover over a single quest or focus it with a controller to see its elite status and remaining time when available. Reopen the tooltip to refresh the timer. Grouped quest rows and existing quest tooltips avoid incorrect or duplicate details.",                                        level = 1 },
                    { text = "**Open Quest Details** remains available when only the guide's progress or destination changes and the original quest row is still valid.",                                                                                                                                               level = 1 },
                }
            },
            {
                title = "Azeroth Pilot Reloaded 7.10.0",
                entries = {
                    { text = "Training steps follow the trainer APR selects for the current lesson, with the corresponding NPC name, trainer icon, and location when available. Completed lessons release their destination, and elevation information is retained for navigation.",                                                                            level = 1 },
                    { text = "Improved presentation of event scenarios, achievement progress (including Souvenir Seeker), dungeon entrance and exit instructions, and multi-line guide notes.",                                                                                                                                                                 level = 1 },
                    { text = "On WoW Forever, the Tracker Viewer respects APR's Self-Found instructions and omitted trade activities. Profession steps can show the appropriate auction-house restriction warning.",                                                                                                                                            level = 1 },
                    { text = "Hunters on Forever can use APR's pet trainer data through **Search Nearby** or `/awp search pet trainer`. Nearby searches reject outdated results if the player's location, phase, character, or navigation data changes while the search is running. Candidate filtering completes in fewer scheduled batches where supported.", level = 1 },
                }
            },
            {
                title = "Ellesmere UI 10.2.2",
                entries = {
                    { text = "The AWP minimap button works with Ellesmere's Addon Buttons flyout and row layouts. It follows Ellesmere's positioning while managed, retains its settings and quick-menu clicks, and restores standalone positioning when released.", level = 1 },
                    { text = "Hiding the AWP shortcut respects Ellesmere's visibility and profile changes, including late addon discovery. Layout changes defer until combat ends when necessary.",                                                                  level = 1 },
                    { text = "Docked Tracker Viewers use the actual scrollbar track height for the scroll thumb and dragging, keeping scrolling aligned with Ellesmere's tracker and scrollbar visibility settings.",                                                level = 1 },
                }
            },
            {
                title = "RestedXP 4.11.46",
                entries = {
                    { text = "Hover or focus an eligible turn-in row to see RestedXP's explicit guide reward choice when reward recommendations are enabled. The item name is shown when the matching reward dialog supplies it. Quest completion and reward selection still use the game's dialog.", level = 1 },
                    { text = "Recent guides and the native guide chooser respect client, guide availability, and mode restrictions, including MoP-only guides. AWP takes navigation ownership only after RestedXP confirms the selected guide loaded successfully.",                                  level = 1 },
                    { text = "Improved safety when the game restricts access to guide steps, quest or NPC information, waypoints, and flight instructions. Missing or restricted data is handled without following an invalid destination or offering stale actions.",                                level = 1 },
                    { text = "Guide row caches account for current guide identity, reward choices, and active step changes. Quest contact matching also checks readable quest IDs and dialogue information before identifying acceptance or turn-in targets.",                                        level = 1 },
                }
            },
            {
                title = "Polestar 0.5.1 (WoW Forever)",
                entries = {
                    { text = "Improved navigation with Polestar's latest 3D walking data. When height is unavailable, AWP can use Polestar's tracked floor to identify a missed lift boarding and recover the route from the correct floor. Restricted position, flight, teleport, and travel data is handled safely.",  level = 1 },
                    { text = "Destinations update when Polestar reranks a spawn as you move, even if the guide and goal stay the same. Guide menus and actions check the current goal and tab before targeting, cycling spawn locations, or making route choices.",                                                      level = 1 },
                    { text = "Improved guide switching from Polestar's compact, minimal, side, and other native tab layouts and guide menus. A successful explicit selection can activate AWP navigation, while routine native refreshes leave the current navigation owner in control.",                                level = 1 },
                    { text = "**Find players on this quest** follows Polestar's current Group Finder eligibility and native channel selection. Availability is checked again when you use the action.",                                                                                                                  level = 1 },
                    { text = "The Tracker Viewer guide menu offers **Clean up quest log** when Polestar has quests to review. This opens Polestar's own confirmation dialog.",                                                                                                                                           level = 1 },
                    { text = "Hover or focus the matching turn-in row to read Polestar's reward recommendation reason while its reward panel is open and reward recommendations are enabled.",                                                                                                                           level = 1 },
                    { text = "The Flight Map Taxi List can use Polestar's learned flight-time estimates when recorded times are unavailable. Estimates are marked with a tilde (~), calculated together for reachable destinations where possible, and refreshed when flight recordings or talent changes affect them.", level = 1 },
                    { text = "Profession material prices refresh only when relevant values change and the Viewer is visible. Hidden Viewers catch up when reopened. Item-data updates are filtered to the current guide's dependencies, and unchanged presentation is reused to avoid unnecessary work.",                level = 1 },
                }
            },
            {
                title = "Compatibility and Testing",
                entries = {
                    { text = "Expanded diagnostics for guide-action artwork, APR event and trainer destinations, nearby service searches, RestedXP guide selection, and Polestar navigation and refresh state.",                                        level = 1 },
                    { text = "Expanded regression coverage for the latest APR, Ellesmere, RestedXP, and Polestar releases, shared quest tooltips, and Guide Action icons. Updated the Questie 12.22 tracker focus test for its queued layout updates.", level = 1 },
                }
            },
        },
    },
    {
        version = "5.3.1",
        sections = {
            {
                title = "Questie 12.21.0 (WoW Forever)",
                entries = {
                    { text = "Ctrl-clicking a patrol line now preserves the same quest, objective, and destination as clicking its matching Questie icon.", level = 1 },
                    { text = "Fixed incorrect quest information carrying over when Questie reuses map icons or multiple icons overlap.",                    level = 1 },
                }
            },
            {
                title = "DaylightUI 3.0.1 (WoW Forever)",
                entries = {
                    { text = "The **Waypoint Queues** tab and docked panel follow the world map as you resize it. Queue names, destination details, and buttons adjust to the available space. Manually positioned panels stay where you placed them.", level = 1 },
                    { text = "Resizing the map no longer unnecessarily rebuilds queue contents.",                                                                                                                                                       level = 1 },
                    { text = "Tracker Viewers respond to relevant tracker and text size changes without refreshing when unrelated quest log settings change.",                                                                                          level = 1 },
                }
            },
            {
                title = "World Overlay",
                entries = {
                    { text = "Daily and weekly quests can now use their corresponding icons when Blizzard's quest log identifies their frequency. Existing campaign, legendary, important, and other specialized quest icons retain priority.", level = 1 },
                }
            },
            {
                title = "Compatibility and Testing",
                entries = {
                    { text = "Expanded RestedXP testing for walking loops, waypoint instructions, and Tracker Viewer presentation on Retail and WoW Forever.", level = 1 },
                    { text = "Updated Ellesmere UI 10.2 testing for quest pop-ups, scrolling, and clickable quest rows alongside docked Tracker Viewers.",     level = 1 },
                }
            },
        },
    },
    {
        version = "5.3.0",
        sections = {
            {
                title = "Tracker Viewers",
                entries = {
                    { text = "Choose **Header Background** for each guide. **Match Tracker** follows the docked tracker, **Transparent** removes the strip behind the controls, and **Framed** gives the controls a background.",                                                                                                                                         level = 1 },
                    { text = "**Text Style** controls fonts and sizes independently of **Text Colors**. Match the tracker, use your selected UI Style, or choose **Custom** for your own font, outline, shadow, and four text sizes. Existing custom sizes carry over, and your custom settings stay saved when you switch styles.",                                      level = 1 },
                    { text = "Guide text follows the docked tracker's font settings where available.",                                                                                                                                                                                                                                                                    level = 1 },
                    { text = "The guide name and controls are centered as a single row. The name uses available space before shortening, and the progress and guide-menu tooltips show the full name when it does. Guide text and action buttons follow the host's usable width and quest columns as the tracker is resized.",                                            level = 1 },
                    { text = "Added dedicated **Syling Tracker** docking. Choose where **AzerothWaypoint Guides** appears under Syling's **Contents Tracked**. The guides scroll with the tracker and can be shown without tracked quests. **Navigation Compatibility** can turn off Syling's TomTom integration so AWP controls the arrow.",                             level = 1 },
                    { text = "**Ellesmere UI 10.1.8** supports dedicated docking with EUI Quest Tracker on Retail and Forever. Guides can keep an otherwise empty tracker visible according to Ellesmere's visibility settings. On Retail, pending guide layout changes wait until combat ends when a visible **Find Group** or quest-item button would lose alignment.", level = 1 },
                }
            },
            {
                title = "Mapzeroth 2.0.0 (WoW Forever) and 2.7.0 (Retail)",
                entries = {
                    { text = "On Forever, AWP follows Mapzeroth's new ground paths around obstacles and through tunnels or across bridges. Directions call out lifts, ledge drops, and gate crossings. Corpse runs use the fastest path.",                                                                                             level = 1 },
                    { text = "AWP waits for walking costs before choosing a route or comparing nearby services, reuses path geometry when it can, and resolves later walks from where you actually arrive. If ground data is missing, it can use Mapzeroth's route points. If a walk is blocked, AWP can try another Travel Planner.", level = 1 },
                    { text = "Both clients respect Mapzeroth's cooldown savings and Deeprun Tram settings. On Forever, the route also updates when you change **Safest**, **Fastest**, or **Drops off ledges**.",                                                                                                                      level = 1 },
                    { text = "Charged engineering transporters stay in the route even when they lead somewhere on the same map. The travel button becomes unavailable when the item has no charges left, even if it is still in your bags.",                                                                                           level = 1 },
                    { text = "Manual and guide routes replan once after you land if you took a different flight. Zone changes during a flight no longer trigger repeated searches.",                                                                                                                                                   level = 1 },
                }
            },
            {
                title = "Polestar 0.5.0 through 0.5.0.3 (WoW Forever)",
                entries = {
                    { text = "The Tracker Viewer shows bag-space warnings, bank and mail pickup instructions, and gathering areas when Polestar supplies them.",                                                                                                                                                                                      level = 1 },
                    { text = "Guide Actions follow **Lite Mode** and Polestar's current targeting and Group Finder rules. Hearthstone buttons follow the current actionable step.",                                                                                                                                                                   level = 1 },
                    { text = "**Search Nearby** can use Polestar to find anvils, pet trainers, and friendly or neutral auction houses when available. Specific auction-house searches use providers that can distinguish them.",                                                                                                                      level = 1 },
                    { text = "With AWP following map waypoints, Ctrl-clicking the minimap through Polestar starts an AWP route. Ctrl-click the same spot again to clear that trip. AWP pauses Polestar's game waypoint marker while it owns navigation and restores when it releases control. **Navigation Compatibility** shows the current state.", level = 1 },
                    { text = "Polestar routes respect its Hearthstone setting and use measured walking costs sooner when comparing overland travel with flights. AWP reuses costs it already has and avoids repeating the full search when only the route's starting point needs updating.",                                                          level = 1 },
                    { text = "Flight Map Assist and Taxi List hover highlights follow reachable pins in **OpenMap**, including when the pins are rebuilt or the map view switches. Redrawing pins does not trigger another automatic flight selection.",                                                                                              level = 1 },
                    { text = "Pausing Polestar also pauses AWP's Polestar guide navigation and Guide Actions. When Polestar resumes, guide navigation can pick up at the latest step. Manual routes keep their place.",                                                                                                                               level = 1 },
                    { text = "When Polestar offers **Resume earlier steps**, you can select it from the Tracker Viewer. The guide can revisit unfinished steps while keeping completed quests.",                                                                                                                                                      level = 1 },
                    { text = "Polestar can choose a shorter walk across certain zone borders after checking the terrain. The current route stays in place while that check runs.",                                                                                                                                                                    level = 1 },
                }
            },
            {
                title = "DaylightUI 3.0 (WoW Forever)",
                entries = {
                    { text = "AWP's appearance settings are searchable in DaylightUI's rebuilt options window. Opening the corresponding AWP settings page from DaylightUI hands off controller focus to AWP.", level = 1 },
                    { text = "Appearance changes made in AWP update DaylightUI's open settings. Rapid slider and color changes are grouped so the page can refresh while you edit.",                            level = 1 },
                }
            },
        },
    },
    {
        version = "5.2.2",
        sections = {
            {
                title = "Mapzeroth 1.9.0 and 2.6.0",
                entries = {
                    { text = "On WoW Forever, AWP follows Mapzeroth's terrain-aware paths around obstacles and keeps required approaches such as ramps. Changing **Safest** or **Fastest** in Mapzeroth updates the active route. If Mapzeroth reports a blocked path and cannot supply a detour, AWP tries another available Travel Planner.", level = 1 },
                    { text = "Mounted routes show riding instructions and a mount icon on the World Overlay. On Forever, AWP can update the route when Mapzeroth learns your riding speed. Mounting again at the same speed or boarding a flight path avoids an unnecessary recalculation.",                                                    level = 1 },
                    { text = "Fixed boat and zeppelin guidance so the route waits for the correct landing before continuing. This includes the Feathermoon ferry in both directions.",                                                                                                                                                          level = 1 },
                    { text = "On Forever, **Search Nearby > Bank** and `/awp search bank` can use Mapzeroth. It looks for a reachable bank for your faction and current phase, then uses your selected Travel Planner for directions.",                                                                                                         level = 1 },
                    { text = "**Next Profession Rank** routes to the dungeon entrance when Mapzeroth identifies a trainer inside. The waypoint names the profession and dungeon when that information is available.",                                                                                                                           level = 1 },
                }
            },
            {
                title = "Polestar 0.4.5.2 (WoW Forever)",
                entries = {
                    { text = "Improved elevator routing in Thunder Bluff and the Undercity. AWP uses Polestar's current lift-side information when available and refreshes the route from the correct side when it changes.",                                           level = 1 },
                    { text = "The Tracker Viewer's **Find players on this quest** action follows Polestar's eligibility rules. AWP checks again when you select it, including if the quest is now ready to turn in or you've boarded a flight since opening the menu.", level = 1 },
                }
            },
            {
                title = "Questie 12.20.0 and QuestieDB 1.1.14 (WoW Forever)",
                entries = {
                    { text = "Turning off the Questie tracker or clearing its focused quest releases the route that followed that focus. A newer destination or a waypoint you placed yourself can stay active. **Auto-Clear Untracked Quests** still controls cleanup when you untrack a quest.", level = 1 },
                    { text = "A queued destination stays selected while its route is being planned, even if removing an earlier quest shifts its position in the queue. If you remove the selected destination itself, its pending route is cancelled.",                                           level = 1 },
                    { text = "Quest data updates refresh the route only when they affect the quest you're following or when the provider refreshes all quest data. A queued turn-in or quest removal still takes effect if a routine update arrives at the same time.",                            level = 1 },
                    { text = "Quest item instructions use the game's localized item name when it's cached and fall back to the database name when needed. A waypoint to an NPC or object that drops the item still tells you where to get it.",                                                    level = 1 },
                }
            },
        },
    },
    {
        version = "5.2.1",
        sections = {
            {
                title = "Flight Map Taxi List (WoW Forever)",
                entries = {
                    { text = "InFlight stays first. When it has no time for a flight or is not installed/enabled, AWP looks for a recording from your other installed sources. Hover over a flight to see which addon supplied its time. A tilde (~) marks an estimate.",                                 level = 1 },
                    { text = "Polestar supplies times your character recorded for the same departure and landing. AuroraGuide shares recordings across characters. AWP checks both flight masters against the recorded locations so a flight that ended early cannot supply the time for the full trip.", level = 1 },
                }
            },
            {
                title = "Polestar Tracker Viewer and Guide Actions (WoW Forever)",
                entries = {
                    { text = "Nearby suggestions now share one **While you're here** section. Choose **Route This Goal** to follow one, or **Not now** to dismiss just that suggestion. AWP switches routes only when Polestar accepts the suggestion and supplies its waypoint.",                                                                                              level = 1 },
                    { text = "Quest tooltips now include a **Leads to** section when Polestar has follow-up details. Hover over a quest row or focus it with a controller to see which quests it unlocks, along with the chain's final quest and reward when available.",                                                                                                       level = 1 },
                    { text = "The guide menu offers Polestar's **Free mode**, **Group Finder**, and shopping list when available. On eligible rows you can find players on the same quest, choose a route option, or clear that choice. At the end of a guide, the Viewer offers Polestar's next action, such as starting the next guide, choosing a path, or undoing a skip.", level = 1 },
                    { text = "Steps for quests started by an item now show when to collect the item and when to use it from your bags. Guide Actions can show usable items beside their objectives, a button to target a rare, and a Hearthstone button when the guide calls for it.",                                                                                          level = 1 },
                    { text = "Escort waypoints show Polestar's instruction to stay close when the NPC is in sight. A warning from Polestar takes priority when one applies. Changing sound, scale, or trail appearance no longer rebuilds the guide text.",                                                                                                                     level = 1 },
                }
            },
            {
                title = "Polestar Travel Planner and Nearby Services (WoW Forever)",
                entries = {
                    { text = "Walking routes now use Polestar's road danger information. When Polestar confirms that a direct walk outside a capital is unreachable, AWP can ask it for another route. Moving away from the route triggers fewer repeat searches, and AWP can reuse walking times it already measured from possible landings.", level = 1 },
                    { text = "Boat and zeppelin guidance can recover if you leave the ride early or board the wrong one. Staying aboard a looping route keeps the ride active as its next dock changes.",                                                                                                                                       level = 1 },
                    { text = "**Search Nearby** can find battlemasters through Polestar's Codex. When AWP uses Polestar for a dungeon entrance, it can choose the door for the target NPC or object's wing when Polestar identifies it.",                                                                                                       level = 1 },
                    { text = "**Navigation Compatibility** now covers Polestar's ground trail and travel button. You can keep the trail when Polestar is your Travel Planner and both destinations match. AWP flags it when the planner or destination differs, and flags the travel button when both addons have a travel action to show.",    level = 1 },
                }
            },
            {
                title = "AuroraGuide Tracker Viewer (WoW Forever)",
                entries = {
                    { text = "Choose **Drop target** from the current travel step's menu to stop a trip to loot, a library book, or a quest you pinned and return to your leveling plan. The action checks that you're still following the same target if your guide changes while the menu is open.", level = 1 },
                }
            },
            {
                title = "Questie and QuestieDB (WoW Forever)",
                entries = {
                    { text = "Using **TomTom** on a quest page in **My Journey** keeps Questie's exact destination and shows the quest with the NPC or object you are going to. Waypoints from standalone NPC or object pages stay independent of the last quest you viewed.",                                   level = 1 },
                    { text = "Selecting an objective from Questie's tracker or map keeps that objective's location and text. AWP shows live progress when Questie identifies the matching quest-log row. Quests that send you to the same spot stay distinct in your waypoint queue, including after a reload.", level = 1 },
                    { text = "Updated support for QuestieDB 1.1.12's contract 6. AWP picks up quest and location corrections when they are applied or withdrawn. Progress changes for an unrelated quest no longer redraw the active quest's World Overlay.",                                                    level = 1 },
                }
            },
            {
                title = "RestedXP 4.11.43",
                entries = {
                    { text = "At the bank, the waypoint shows the next deposit or withdrawal. The Tracker Viewer shows the banker's name once for consecutive instructions and keeps item notes with the task.",     level = 1 },
                    { text = "Target buttons now show when RestedXP will also send an **Assist**, **Attack**, or **Warning** ping. The label follows your RestedXP settings and party role.",                        level = 1 },
                    { text = "Choose **Review quests outside this RestedXP route...** in the Tracker Viewer menu to open RestedXP's quest cleanup. You choose which quests to abandon and confirm inside RestedXP.", level = 1 },
                }
            },
            {
                title = "Waypoint Queues and Guide Actions",
                entries = {
                    { text = "Use **Delete Selected** to remove checked queues or **Remove Selected** to remove checked destinations inside a queue. Both buttons show how many are selected. Individual delete buttons are visible now on WoW Forever.", level = 1 },
                    { text = "Temporary TomTom waypoints from certain addons that were not intended to persist are now considered **Transient** for the current session. They no longer take over navigation after a reload or character switch.",        level = 1 },
                    { text = "Target buttons use a speech bubble for friendly targets and a sword for hostile targets when the guide supplies no icon. Beeline's quest-item buttons now show the item's icon when available.",                            level = 1 },
                }
            },
        },
    },
    {
        version = "5.2.0",
        sections = {
            {
                title = "Beeline (WoW Forever)",
                entries = {
                    { text = "Added a Tracker Viewer for Beeline's adaptive leveling routes, with progress, upcoming steps, notes, and supported quest-item and targeting buttons.",                                                                                                                                        level = 1 },
                    { text = "Use **Preview This Step** to look ahead without changing guide progress, **Do This Step** to ask Beeline to follow that step, or **Return to Active Step** to leave the preview. Right-click a step for **Why This Step?**, **Show on Map**, and Beeline's complete, skip, or undo actions.", level = 1 },
                    { text = "Beeline side trips, such as class quests, can be started with **Do It Now** or dismissed. **Back to Plan** returns to the main leveling route. The guide menu can also show nearby hand-ins, dungeon details, and reasons for changing zones when Beeline provides them.",                    level = 1 },
                }
            },
            {
                title = "AuroraGuide (WoW Forever)",
                entries = {
                    { text = "Added a Tracker Viewer for AuroraGuide, with progress, upcoming steps, notes, and supported quest-item and targeting buttons.",                                                                                                                                                                                                             level = 1 },
                    { text = "Use **Choose Quest** to pin a visible recommendation or open the full **Leveling Plan**. You can also select **Guide to This Quest** from a quest row. **Resume Automatic Guidance** clears the pinned quest and returns to automatic ordering.",                                                                                           level = 1 },
                    { text = "Hover over recommendations to see their reasons, locations, and available quest details. Progress reflects completed quests, while AuroraGuide's **Preview** setting determines how many upcoming steps appear in the Tracker Viewer. **Compact** at the top of AuroraGuide's window shows only the current recommendation in both views.", level = 1 },
                    { text = "Use **Navigation Compatibility** to review AuroraGuide's arrow, automatic waypoint, and tracker visibility settings.",                                                                                                                                                                                                                      level = 1 },
                }
            },
            {
                title = "Guide Flights and Navigation Compatibility",
                entries = {
                    { text = "If the selected Travel Planner recommends walking but the active guide calls for a flight, AWP can direct you to a known flight master, suggest a closer departure, and check the available flights before boarding. If the requested flight is unavailable, AWP replans toward the guide's destination.",                                  level = 1 },
                    { text = "**Auto Take Flight Paths** can automatically take a guide-requested flight after verifying its departure and fare. **Exact** requires a confirmed flight node, **Strong** can also use a unique destination-name match. Hold Alt or Shift to choose the flight manually.",                                                                  level = 1 },
                    { text = "When another guide manages automatic flights, AWP highlights the intended destination instead of selecting the flight itself.",                                                                                                                                                                                                             level = 1 },
                    { text = "**Navigation Compatibility** now groups automatic flight settings for supported guides. While AWP controls navigation, Polestar and Beeline pause their own automatic flight selection. Beeline also pauses its automatic flight-map opening through flight-master dialogue. Their saved preferences resume when AWP releases navigation.", level = 1 },
                    { text = "Fixed a startup error caused by registering an unavailable flight-path event. Newly learned flight paths can also update a guide's departure options.",                                                                                                                                                                                     level = 1 },
                }
            },
            {
                title = "Mapzeroth 1.8.0 and 2.5.0",
                entries = {
                    { text = "Selecting a result from Mapzeroth's **Quick Search** now hands the trip to AWP when AWP controls navigation. That trip uses Mapzeroth for route planning without changing your preferred Travel Planner.",                                                level = 1 },
                    { text = "On WoW Forever, **Search Nearby** can use Mapzeroth's trainer-rank data to find someone who teaches your next profession rank. Eligible books and quest sources remain available when they teach that rank and your character meets their requirements.", level = 1 },
                    { text = "Fixed destinations near zone boundaries so Mapzeroth quests and waypoints retain a single arrival point, along with their original names and quest details.",                                                                                             level = 1 },
                }
            },
            {
                title = "Tracker Viewer Improvements",
                entries = {
                    { text = "Quest pickups and turn-ins now group related quests beneath their known contact, followed by directions and notes. Consecutive quests for the same visit can share a heading, while separate visits remain distinct.",                                                                                          level = 1 },
                    { text = "New **Tracker Viewer > Inline Guidance** options let you control whether short notes and tips appear directly in the Viewer or in tooltips. Beeline, AuroraGuide, and Polestar also have warning options, AuroraGuide and Polestar have recommendation-reason options. These settings are enabled by default.", level = 1 },
                    { text = "Hover over a row, or focus it with a controller, to read tooltips that organize warnings, tips, details, and recommendation reasons. Zygor can show its own goal tooltips, APR can show live quest details and objective counts, and RestedXP, Dugi, and Polestar can provide additional guide notes.",         level = 1 },
                    { text = "**Polestar:** Quest-item buttons remain available in the Tracker Viewer and Guide Actions even when Polestar's native window is hidden. Eligible goals also offer **Next Target** and **Next Spawn Spot** on right-click.",                                                                                     level = 1 },
                    { text = "**QuestieRouter:** Skip a single quest from its row or all quests from a grouped task heading. Restore quests from the guide dropdown and add notes from the task menu. Map previews for current and upcoming tasks preserve the active waypoint and route in QuestieRouter and Beeline.",                      level = 1 },
                    { text = "Fixed a case where actions from an open Tracker Viewer menu could affect a different step if the guide advanced before the action was selected.",                                                                                                                                                               level = 1 },
                }
            },
            {
                title = "Controller and UI Compatibility",
                entries = {
                    { text = "On WoW Forever, fixed controller errors when focus moves across restricted Blizzard controls, such as trade money fields. AWP now also checks the current selection before restoring guide focus or displaying action hints after a menu closes.", level = 1 },
                    { text = "Settings preview captions now use the full preview-column width, so longer names such as QuestieRouter fit beneath narrow screenshots. Updated in-game Help for Beeline, AuroraGuide, and the new Tracker Viewer options.",                        level = 1 },
                }
            },
            {
                title = "World Overlay and Waypoint Queues",
                entries = {
                    { text = "Improved World Overlay handling when Blizzard restricts navigation distance or screen-position information, including in battlegrounds. Verified waypoints can still appear even when a distance label is unavailable.",                         level = 1 },
                    { text = "With DaylightUI 2.8 in, the waypoint queue opens beside the map and preserves the selected quest-log tab when not using a controller, even when DaylightUI temporarily hides its journal to display another addon's panel.",                     level = 1 },
                    { text = "Adjusted the world map's **Waypoint Queues** tab to avoid overlapping neighboring clickable or hover-sensitive controls, including transparent **Quests** and **Map Legend** tabs and Spoken's map button, in both mouse and controller modes.", level = 1 },
                }
            },
            {
                title = "Performance",
                entries = {
                    { text = "AWP now starts each Travel Planner integration when its addon loads. Loading an unrelated addon no longer prompts AWP to recheck planners, guide actions, or the world map tab.",                                                                                                                                      level = 1 },
                    { text = "Waypoint queues reuse unchanged route steps and TomTom pins. Moving around within the final waypoint's arrival radius no longer triggers repeated arrival updates. Leaving the area and returning still registers a new arrival.",                                                                                     level = 1 },
                    { text = "Tracker Viewers stay docked as guide progress changes and can update objective counts in place. When combat starts, AWP skips the extra redraw for guides that have no inline action buttons to hide. Click protection on Blizzard quest headers also reuses its existing buttons while those headers stay in place.", level = 1 },
                    { text = "On WoW Forever with a controller, the **Waypoint Queues** tab remembers nearby map buttons and checks for moved buttons in small batches. It also picks up tabs created after the map opens.",                                                                                                                         level = 1 },
                    { text = "The **Integrations** Help page builds its list the first time you open it, reducing work at login.",                                                                                                                                                                                                                   level = 1 },
                }
            },
        },
    },
    {
        version = "5.1.2",
        sections = {
            {
                title = "Guide Destination Icons",
                entries = {
                    { text = "The World Overlay will now properly show the matching class, profession, or riding icon when a guide step identifies its trainer. Steps that lead to a known profession workshop can show its workshop icon.", level = 1 },
                    { text = "The icon updates when the guide moves to a different action at the same location. Quest objectives and travel legs keep their own icons. AWP uses the guide icon when it cannot identify the service.",        level = 1 },
                }
            },
            {
                title = "Kaliel's Tracker",
                entries = {
                    { text = "**Navigation Compatibility** can turn off Kaliel's optional TomTom integration so AWP can manage waypoints while your guides stay docked in Kaliel's Tracker. The change applies after a reload.", level = 1 },
                    { text = "Docked guides now attach when Kaliel's Tracker finishes loading and will stay in their configured order when you reorder Kaliel's own tracker sections.",                                          level = 1 },
                }
            },
            {
                title = "Azeroth Pilot Reloaded 7.9.2",
                entries = {
                    { text = "When you choose and confirm an APR route from the quest log while following a guide, AWP follows the selected APR step, including jumps within the same route. Active or pending manual routes keep control.", level = 1 },
                }
            },
            {
                title = "RestedXP 4.11.42",
                entries = {
                    { text = "The Tracker Viewer uses RestedXP's native guide title. Hover over the progress bar or guide menu button to see the guide title and its group when available.", level = 1 },
                }
            },
        },
    },
    {
        version = "5.1.1",
        sections = {
            {
                title = "Corpse Navigation",
                entries = {
                    { text = "The World Overlay once again shows your corpse as soon as it becomes the active destination. Direct routes show it from the start. On routes with walking legs, TomTom guides you through each stop first.", level = 1 },
                    { text = "Turn on **World Overlay > Show Corpse Marker on Walking Path** to see where your body is while TomTom guides you along the route. The option is off by default.",                                            level = 1 },
                }
            },
            {
                title = "RestedXP 4.11.41",
                entries = {
                    { text = "Guide links appear as separate rows in the Tracker Viewer. Select **Copy Link** from the row menu to copy the URL.",                                                                                                 level = 1 },
                    { text = "AWP can find the intended Hearthstone destination when a RestedXP step depends on several completed guide steps.",                                                                                                   level = 1 },
                    { text = "**Navigation Compatibility** lets you turn off RestedXP's **Flight Path automation** when it overlaps with AWP's automatic flights. Changes to RestedXP's arrow visibility apply immediately from the same window.", level = 1 },
                }
            },
            {
                title = "Questie (WoW Forever)",
                entries = {
                    { text = "Fixed the Questie fallback for followed quests so AWP can find a nearby quest destination when Blizzard does not provide one.", level = 1 },
                }
            },
            {
                title = "Travel on WoW Forever",
                entries = {
                    { text = "Taxi List estimates from DaylightUI's bundled flight times and Farstrider now account for your character's Frequent Flier perk.",                                                            level = 1 },
                    { text = "Blackmaw Hold guidance now uses the entrance data available from your installed addons. With Polestar walking enabled, it can use the portal's floor when the entrance source supplies it.", level = 1 },
                }
            },
            {
                title = "DaylightUI 2.6.1 (WoW Forever)",
                entries = {
                    { text = "**Navigate AWP Guides** moves directly to your guide when DaylightUI's quest tracker already has controller focus. You can keep moving between quests and guide rows in the same tracker.", level = 1 },
                    { text = "When DaylightUI shows **Select** and **Back**, AWP shows only the commands for the selected guide row, such as **More actions**.",                                                          level = 1 },
                }
            },
            {
                title = "Interface and Client Support",
                entries = {
                    { text = "Swapped AWP's minimap click functions: Left-click the AWP minimap button to open settings. Right-click to open the quick menu.",               level = 1 },
                    { text = "The Taxi List scrollbar starts below the search box, leaving the minimize button clear across UI styles.",                                     level = 1 },
                    { text = "The Ellesmere custom tracker was optimized and now does less work updating its scrollbar when the thumb's size and position stay the same.",   level = 1 },
                    { text = "Tracker Viewer notes, items, and spells now respects Blizzard's tooltip restrictions. Moving off a row only dismisses the tooltip it opened.", level = 1 },
                    { text = "Updated Retail compatibility to WoW 12.1.7.",                                                                                                  level = 1 },
                }
            },
            {
                title = "Internal Tooling",
                entries = {
                    { text = "Updated the in-game changelog generator to output cleaner layout and new flags to filter versions with or without the `--count` flag.", level = 1 },
                    { text = "Added Github action to package AWP cleanly for new releases.",                                                                          level = 1 },
                }
            },
        },
    },
    {
        version = "5.1.0",
        sections = {
            {
                title = "Navigation Compatibility",
                entries = {
                    { text = "Open **Navigation Compatibility** at the bottom of AWP Settings or type `/awp compatibility`. The window brings guide arrows, duplicate world markers, and overlapping navigation addons into one review.", level = 1 },
                    { text = "Choose which features to keep, then select **Apply**. The review shows which choices require a reload, and you can revisit earlier choices at any time.",                                                   level = 1 },
                    { text = "Ellesmere hides docked guides when its custom tracker on Forever has no tracked quests. Turning off the custom tracker moves the guides to the next available tracker after a reload.",                     level = 1 },
                }
            },
            {
                title = "Azeroth Pilot Reloaded (Retail and WoW Forever)",
                entries = {
                    { text = "AWP can use the resolved destination from APR 7.9, including its floor when known. APR's temporary Shift-click waypoints and destinations chosen through APR's nearby services can also route through AWP.", level = 1 },
                    { text = "Choose **Recover Missing Quest** from an eligible Tracker Viewer row to start APR's recovery route while keeping your original guide progress.",                                                             level = 1 },
                    { text = "**Search Nearby** can use APR's service data for vendors, repairs, flight masters, trainers, and other services. Your selected Travel Planner routes to the result.",                                        level = 1 },
                }
            },
            {
                title = "Polestar (WoW Forever)",
                entries = {
                    { text = "Profession steps in Tracker Viewer show skill ranks, specialization choices, material counts, and ways to get supplies. Choose among the options Polestar offers, with item and recipe tooltips where available.",      level = 1 },
                    { text = "Targeting and ping buttons update when either mouse button's behavior changes, even if the guide stays on the same step.",                                                                                              level = 1 },
                    { text = "The World Overlay now tells you which object to click to pick up or turn in a quest. When the next quest uses the same object, AWP can update the quest details and keep the current walking route.",                   level = 1 },
                    { text = "**Search Nearby > Riding Trainer** can use Polestar to find a trainer your character can use.",                                                                                                                         level = 1 },
                    { text = "Walking guidance keeps the guide's destination and shows **Follow the approach** where the guide's approach matches the route. The approach advances as you walk past it.",                                             level = 1 },
                    { text = "Polestar routing accounts for escort walking speed and can reconsider a route after measuring a longer walk than expected. It respects guide steps that tell you to save your Hearthstone or Astral Recall for later.", level = 1 },
                }
            },
            {
                title = "Questie and QuestieDB (WoW Forever)",
                entries = {
                    { text = "Waypoints placed from Questie's loot-bag and cogwheel pins show where to get the quest-starting item or which object to interact with. The details carry over when you reuse a saved stop and updates as the quest progresses.", level = 1 },
                    { text = "For shared quests, AWP can name the turn-in NPC when QuestieDB's faction data identifies a single eligible recipient. If several recipients are still possible, AWP shows the generic turn-in instruction.",                     level = 1 },
                }
            },
            {
                title = "Tracker Viewers",
                entries = {
                    { text = "**Zygor** shows recipe tooltips and skill progress. Eligible rows can open the profession window or craft the selected recipe through Zygor.",  level = 1 },
                    { text = "**RestedXP** shows live skill ranks and material counts using the guide's current requirements, with item and spell tooltips where available.", level = 1 },
                    { text = "**Dugi Guides** shows skill ranks for required and optional profession steps, recognizes crafting steps, and adds item and recipe tooltips.",   level = 1 },
                    { text = "**APR** shows skill goals, trainer instructions, and purchase quantities even when its native step window is hidden.",                          level = 1 },
                    { text = "**WoWPro** shows recipe and material details. Profession tracking IDs no longer appear as quest details.",                                      level = 1 },
                    { text = "**QuestieRouter** keeps task selection and automatic-order options in sync with the current guide state.",                                      level = 1 },
                }
            },
            {
                title = "Mapzeroth (Retail and WoW Forever)",
                entries = {
                    { text = "Switching between AWP and Mapzeroth navigation clears pending quest routing from the previous navigator. Newly tracked quests still route or prompt according to your settings when their map location becomes available.", level = 1 },
                    { text = "Routes to cities such as Ironforge show a single arrival when the same destination is marked on the surrounding zone map. Walking directions and quest details carry through to the destination.",                          level = 1 },
                }
            },
            {
                title = "Travel Action Cooldowns",
                entries = {
                    { text = "The travel button shows how long to wait when Polestar or Zygor chooses a Hearthstone or teleport that is on cooldown.",                                                                level = 1 },
                    { text = "The countdown also covers Dreamwalk on Dugi routes and the cooldown after equipping a teleport item on Mapzeroth routes. The button becomes usable when the selected action is ready.", level = 1 },
                }
            },
            {
                title = "TomTom Arrow",
                entries = {
                    { text = "Use TomTom's **Waypoint Arrow > Hide during combat** for the arrow. AWP keeps your existing world overlay choice under **General > Hide World Overlay During Combat**. The travel button always hides during combat.", level = 1 },
                    { text = "Fixed **Replace Arrow**, the travel button now stays in place of the arrow when TomTom refreshes its settings or changes waypoints, including with the **Modern purple** theme.",                                      level = 1 },
                }
            },
            {
                title = "Dungeon and Delve Entrances",
                entries = {
                    { text = "In addition to Blizzard, Farstrider, and Mapzeroth, AWP can use verified entrances from Polestar on Forever and APR on both clients. AWP checks Blizzard, Farstrider, Polestar, Mapzeroth, then APR.", level = 1 },
                    { text = "Blackmaw Hold guidance can lead to the cave mouth before the portal. With Polestar walking enabled, the route can continue on the correct floor.",                                                     level = 1 },
                }
            },
            {
                title = "Settings and UI",
                entries = {
                    { text = "AWP's quick menu stays open when GW2 UI closes its minimap drawer, so you can use **Search Nearby** and the guide submenus.",                                                                                              level = 1 },
                    { text = "Updated Ellesmere UI 10 support. The Forever custom tracker shares scrolling and folding between AWP guides and native rows, including quest-item buttons. AWP also follows Ellesmere's window background style changes.", level = 1 },
                    { text = "Improved button sizing, text wrapping, and style matching across settings, dialogs, profile management, and the Integrations page. Controller focus starts on the current choice in settings dropdowns when available.",   level = 1 },
                    { text = "Settings, Help, and commands consistently use **Travel Planner**. Use `/awp planner` to see your preferred and active planners or choose a planner by name. Settings search also indexes additional UI style options.",    level = 1 },
                }
            },
            {
                title = "Performance and Diagnostics",
                entries = {
                    { text = "Combined repeated route checks so bursts of travel updates require less work. Mapzeroth checks each flight node it needs once per route validation pass.", level = 1 },
                    { text = "Reduced guide refreshes when unrelated quest data changes, and reduced repeated frame discovery for the map's queue panel and world waypoint display.",    level = 1 },
                    { text = "Expanded diagnostics for route validation and waypoint activity, and refreshed regression fixtures for the supported guides, planners, and UI styles.",    level = 1 },
                }
            },
        },
    },
    {
        version = "5.0.2",
        sections = {
            {
                title = "Polestar (WoW Forever)",
                entries = {
                    { text = "Right-click a quest row or use controller **More Actions** menu to skip it. Unrelated goals in the same step stay available, and Polestar applies its usual rules for dependent quests.", level = 1 },
                    { text = "Hover over a skipped step to see why it was skipped, or choose **Restore This Quest** from the row menu to bring back its instructions.",                                                 level = 1 },
                    { text = "**Skip Entire Step** is also available from the step header menu.",                                                                                                                       level = 1 },
                    { text = "Repeated travel instructions fold into the place heading when the guide moves on to other goals there. Hover over the heading to read the travel note.",                                  level = 1 },
                }
            },
            {
                title = "Dugi Guides (Retail and WoW Forever)",
                entries = {
                    { text = "Choose **Skip This Quest** or **Skip This Step** from the row menu. The action applies to the selected row, and a restore option is available if the skipped row is still visible.", level = 1 },
                }
            },
        },
    },
    {
        version = "5.0.1",
        sections = {
            {
                title = "Mapzeroth",
                entries = {
                    { text = "Updated support for Mapzeroth 1.7.0 on WoW Forever and 2.4.0 on Retail. An earlier Mapzeroth quest trip can no longer replace your active AWP route when the quest objective moves. Explicit **Route with Mapzeroth** actions still work.", level = 1 },
                    { text = "Added **Search Nearby > Next Profession Rank** on WoW Forever. Find the trainer, book vendor, or quest giver for your next rank and get directions using your selected travel planner. Try `/awp search next rank first aid`.",             level = 1 },
                    { text = "Added Mapzeroth as a fallback for verified dungeon and raid entrances when Blizzard and Farstrider have no result. This includes entrance data for the five new Forever dungeons.",                                                         level = 1 },
                }
            },
            {
                title = "Ellesmere UI (WoW Forever)",
                entries = {
                    { text = "The Taxi List now uses Ellesmere UI 9.9.6's recorded time for the exact flight route when available, adjusted for Frequent Flier.",                                                                                                    level = 1 },
                    { text = "Reduced unnecessary tracker layout work when Ellesmere UI reorders quests by distance.",                                                                                                                                               level = 1 },
                    { text = "Added a startup prompt when AWP's World Overlay and Ellesmere UI's **Show Waypoints in the World** are both enabled. You can turn off Ellesmere's marker immediately, ask to be reminded later, or dismiss the reminder permanently.", level = 1 },
                }
            },
        },
    },
    {
        version = "5.0.0",
        sections = {
            {
                title = "Release Highlights",
                entries = {
                    { text = "**New guide integrations:** Dugi Guides, RestedXP, Polestar and QuestieRouter join the supported guide sources: Zygor, APR, and WoWPro. New independent Tracker Viewers for APR and WoWPro as well.", level = 1 },
                    { text = "**Controller support (WoW Forever):** Navigate guide steps, action panels, waypoint queues, settings, menus and dialogs using a controller.",                                                         level = 1 },
                    { text = "**Smarter travel routing:** New Dugi, Polestar and QuestieRouter routing backends, including support for walking routes, automatic planner fallback and route recovery.",                             level = 1 },
                    { text = "**Expanded quest support:** Improved quest details and objective progress, plus Questie and QuestieDB integration on Forever.",                                                                       level = 1 },
                    { text = "**Flight Map Assist:** Taxi List, route markers, hover highlights and optional automatic flight selection now support both clients. Added flight fare cost to the AWP Taxi List.",                    level = 1 },
                    { text = "**Guide Actions:** Optional movable action panels and inline item, spell and target controls for supported guides.",                                                                                  level = 1 },
                    { text = "**Expanded UI integration:** DaylightUI, Ellesmere UI, ElvUI and GW2 UI appearance matching, with automatic style selection and additional tracker integrations.",                                    level = 1 },
                    { text = "**New destination styles:** Additional pinpoint plaques with independent background, border and thickness controls.",                                                                                 level = 1 },
                    { text = "**Settings profiles:** Share, back up and import AWP settings across characters and supported clients.",                                                                                              level = 1 },
                }
            },
            {
                title = "Guide Integrations",
                entries = {
                    { text = "**Dugi Guides (Retail and Forever)**",                                                                                                                                                                                                                                  level = 1 },
                    { text = "Added guide navigation through the selected AWP routing backend, an independent Tracker Viewer, native guide controls and Find Nearest service search.",                                                                                                                level = 2 },
                    { text = "Added optional Dugi Taxi System routing for guide and manual destinations, including travel actions and wearable teleport items. Dugi's travel preferences are respected.",                                                                                             level = 2 },
                    { text = "Added six numbered guide slots, including multiple copies of a guide, using native tabs where available or AWP-managed slots when needed. Closing inactive slots preserves the current guide, opening a guide when all slots are full requires choosing one to close.", level = 2 },
                    { text = "Hiding Dugi's native guide frame also hides its companion model viewer. Both are restored when hiding is disabled or anchored mode is used.",                                                                                                                           level = 2 },
                    { text = "**RestedXP (Retail and Forever)**",                                                                                                                                                                                                                                     level = 1 },
                    { text = "Added guide navigation, an independent Tracker Viewer, native guide selection and settings, and six remembered recent guides with progress preserved.",                                                                                                                 level = 2 },
                    { text = "Supports native settings menus, including when the native guide window is hidden.",                                                                                                                                                                                     level = 2 },
                    { text = "Added native Back, Next and objective-skip controls, Go to Step, and guide reload without losing progress. Back can recover a missing quest from its earlier acceptance step or open Go to Step when the correct step is uncertain.",                                   level = 2 },
                    { text = "Respects RestedXP's pause settings and displays a paused message in the Viewer.",                                                                                                                                                                                       level = 2 },
                    { text = "**Polestar (WoW Forever)**",                                                                                                                                                                                                                                            level = 1 },
                    { text = "Added Polestar as both a guide source and an optional routing backend. Its backend can plan routes for any AWP destination.",                                                                                                                                           level = 2 },
                    { text = "Added an independent Tracker Viewer with access to Polestar's native guide menu, tabs, goal controls and settings, even when its native window is hidden.",                                                                                                             level = 2 },
                    { text = "Travel planning respects Polestar's own travel, class teleport, terrain walking and route-style preferences.",                                                                                                                                                          level = 2 },
                    { text = "Expanded travel support including airships, item-required portals, inventory-aware routing, probable flight paths and Astral Recall. Routes can use connections offered by the flight master you are talking to.",                                                      level = 2 },
                    { text = "Tracker Viewer shows Polestar's escort and group quest choices, escort notes and warnings about hard fights.",                                                                                                                                                          level = 2 },
                    { text = "Support for native buff, equipment, banking, training, reputation and achievement goals, along with material requirements, special hand-ins and quest explanations.",                                                                                                   level = 2 },
                    { text = "Displays Polestar's optional left-out quest summary and supports its bag-space helper, including spare-bag equipment and the native two-click junk deletion confirmation.",                                                                                             level = 2 },
                    { text = "Previewing steps with Back or Next won't interrupt an active manual waypoint. Explicit guide or goal selection will switch navigation.",                                                                                                                                level = 2 },
                    { text = "Uses Polestar's supported follower integration and offers a **Let AWP Show Navigation** prompt to avoid competing arrows without silently changing native preferences.",                                                                                                level = 2 },
                    { text = "**QuestieRouter (WoW Forever)**",                                                                                                                                                                                                                                       level = 1 },
                    { text = "Added QuestieRouter as a guide source, independent Tracker Viewer and selectable travel backend.",                                                                                                                                                                      level = 2 },
                    { text = "Supports dynamic task ordering, manual task selection, return to automatic order, native quest skipping and six remembered recent guides. Progress reflects completed quests rather than artificial linear steps.",                                                     level = 2 },
                    { text = "Displays quest titles, descriptions, objective progress and grouped notes. The Visible Tasks setting supports up to 14 tasks, including the current task.",                                                                                                             level = 2 },
                    { text = "Includes an optional native banner above guide tasks, disabled by default.",                                                                                                                                                                                            level = 2 },
                    { text = "Select a task from its heading or objective, or use **Choose Task** and **Return to Automatic Order** in the Viewer header.",                                                                                                                                           level = 2 },
                    { text = "Travel routing respects native walking and transport preferences, flight destinations, required crossings and exact final destinations. Optional navigation packs provide terrain walking directions.",                                                                 level = 2 },
                    { text = "Includes floor handling, instance entrance labels, native NPC and quest identification, and route updates when settings or travel data change.",                                                                                                                        level = 2 },
                    { text = "**Azeroth Pilot Reloaded and WoWPro (Retail and Forever)**",                                                                                                                                                                                                            level = 1 },
                    { text = "Added independent Tracker Viewers with the shared appearance, progress, tips, checkboxes, chat, native-window hiding and guide controls available to other providers.",                                                                                                 level = 2 },
                    { text = "APR uses its native Back, Skip and route browser. Loot and merchant steps now retain the correct associated quest in the Viewer, arrow, plaque and queue.",                                                                                                             level = 2 },
                    { text = "WoWPro Back can recover an earlier missing quest acceptance or offer earlier-step selection when needed. Dependent skips retain their confirmation.",                                                                                                                   level = 2 },
                    { text = "Added WoWPro's native Current Guide Steps window and guide selector, plus six remembered recent guides with progress restoration.",                                                                                                                                     level = 2 },
                    { text = "Preserved WoWPro's multi-point waypoint progression and prevented already completed points from reappearing.",                                                                                                                                                          level = 2 },
                }
            },
            {
                title = "Tracker Viewers and Guide Actions",
                entries = {
                    { text = "**Shared Tracker Viewers**",                                                                                                                                                                                                                                                                                                                                 level = 1 },
                    { text = "Expanded the common Viewer experience across supported guide addons, with independent appearance, progress, chat and visibility settings. Multiple guides can be displayed while only one controls navigation.",                                                                                                                                             level = 2 },
                    { text = "Added support for reordering guide Viewers under **General > Guide Viewer Order**. The order is saved in the active profile and also determines nearby service search priority.",                                                                                                                                                                            level = 2 },
                    { text = "Auto text colors now use consistent colors across guides for NPC headings, training and learning, warnings, completed objectives and skipped work. Added a **UI colors** option.",                                                                                                                                                                           level = 2 },
                    { text = "Added **Use custom Viewer text sizes** to each guide's Tracker Viewer settings, with separate heading, goal, notes/context and progress sizes. Existing sizes remain unchanged until enabled, fonts, outlines and shadows continue to follow the selected style. Rows resize to fit, and size overrides are included in guide profile imports and exports.", level = 2 },
                    { text = "Added **Hide Guide Addon Name**, **Hide Guide Title**, and **Compact Active Indicator** to each Tracker Viewer. Hidden names remain in the progress and guide-menu tooltips.",                                                                                                                                                                               level = 2 },
                    { text = "Improved header spacing, alignment, progress sizing, collapse controls and narrow-width layouts across tracker hosts. Inactive Viewers no longer reserve unnecessary active-indicator space.",                                                                                                                                                               level = 2 },
                    { text = "Improved step checkbox placement and spacing when guide titles are hidden.",                                                                                                                                                                                                                                                                                 level = 2 },
                    { text = "Added consistent local chat output options: none, count or titles for sticky summaries, full instructions, or sticky instructions only.",                                                                                                                                                                                                                    level = 2 },
                    { text = "Guide arrow recommendations are coordinated with other startup notices and change native settings only when explicitly accepted.",                                                                                                                                                                                                                           level = 2 },
                    { text = "**Guide Actions and quest details**",                                                                                                                                                                                                                                                                                                                        level = 1 },
                    { text = "Added independent movable action panels, optional inline action buttons and category filters for supported guides. Panels include drag handles and remember their positions separately.",                                                                                                                                                                    level = 2 },
                    { text = "Native action controls can be hidden independently of the AWP panel, inline buttons and native guide window. Inventory Cleanup is disabled by default and retains native confirmations.",                                                                                                                                                                    level = 2 },
                    { text = "Prepared item, spell and target actions can remain available during combat. If the guide changes, the panel indicates that an update is pending and applies the replacement after combat. Native helper actions remain subject to their original restrictions.",                                                                                             level = 2 },
                    { text = "Action buttons show native item, equipment, toy and spell tooltips, including supported tooltip-addon styling and comparisons.",                                                                                                                                                                                                                             level = 2 },
                    { text = "Added **Open Quest Details** to quest-related guide row and section menus. Sections containing several quests offer a choice, viewing details does not change guide progress, tracking or navigation.",                                                                                                                                                      level = 2 },
                    { text = "Guide actions remain separate from the travel button used for route-related items and spells.",                                                                                                                                                                                                                                                              level = 2 },
                    { text = "**Guide menus and commands**",                                                                                                                                                                                                                                                                                                                               level = 1 },
                    { text = "Expanded named guide commands, including guide switching, loading, local chat output, Viewer visibility, native-window visibility and safe window recovery. Unsupported native actions report that they are unavailable rather than changing unrelated settings.",                                                                                           level = 2 },
                    { text = "Removed the old Zygor Viewer shortcuts `/awp trackerviewer` and `/awp zygorviewer` and their aliases. Use `/awp zygor viewer` and `/awp zygor native` for their respective controls.",                                                                                                                                                                       level = 2 },
                    { text = "Moved Zygor's compact-window control to `/awp zygor compact on|off|toggle|status`.",                                                                                                                                                                                                                                                                         level = 2 },
                    { text = "The minimap menu now lists loaded guides in the configured Viewer order, including disabled Viewers, with provider-specific shortcuts and independent visibility controls. Added **Search Nearby** for browsing supported services.",                                                                                                                        level = 2 },
                    { text = "Added support for native guide transitions from Zygor guide-loading rows and Polestar's suggested alternative guides.",                                                                                                                                                                                                                                      level = 2 },
                    { text = "Background guide updates no longer take navigation away from another active guide or manual destination.",                                                                                                                                                                                                                                                   level = 2 },
                }
            },
            {
                title = "Controller Support (WoW Forever)",
                entries = {
                    { text = "Added shared controller navigation for guide Viewers, action panels, settings, waypoint queues, help, menus and dialogs.",                                                                                                                            level = 1 },
                    { text = "Guide toolbars and task rows support directional navigation, skipping disabled controls and decorative elements. Navigation between docked guide sections preserves the correct guide's actions and menu controls without making that guide active.", level = 1 },
                    { text = "Press the right stick on a focused task to use its available action or open a picker when multiple actions are available. Additional task actions remain available through menus.",                                                                   level = 1 },
                    { text = "Added three optional, unbound key bindings under **AzerothWaypoint**: Navigate AWP Guides, Open AWP Menu and Use Active Guide Action.",                                                                                                               level = 1 },
                    { text = "Added controller-friendly slider adjustment, numeric editing, paged dropdowns, color editing and guide reordering with confirm/cancel controls.",                                                                                                     level = 1 },
                    { text = "DaylightUI and GW2 UI controller scrolling respects visible tracker boundaries, pinned headers, scroll indicators and quest-item buttons.",                                                                                                           level = 1 },
                    { text = "Added a Controller settings page and `/awp controllerdiag` for diagnostics without changing the player's controller layout.",                                                                                                                         level = 1 },
                }
            },
            {
                title = "Navigation and Travel",
                entries = {
                    { text = "**Search Nearby**",                                                                                                                                                                                                                                                                  level = 1 },
                    { text = "Added shared nearby-service search through the minimap menu and `/awp search`. Available Zygor, Dugi and Polestar (Forever) integrations are checked in Guide Viewer Order, the first matching result uses the selected travel planner, even when that guide's Viewer is disabled.", level = 2 },
                    { text = "Browse supported vendor, profession, class, weapon master and workshop categories. Specific searches do not substitute unrelated services, and each guide's native Find Nearest menu remains provider-specific.",                                                                    level = 2 },
                    { text = "**Automatic route fallback and recovery**",                                                                                                                                                                                                                                          level = 1 },
                    { text = "If a travel planner fails, AWP now tries other available planners before falling back to TomTom Direct. Your selected backend remains preferred, intentional direct and walking settings are respected.",                                                                            level = 2 },
                    { text = "Existing guidance remains visible while a replacement route is calculated. AWP can return to the preferred planner automatically and announces successful fallback or recovery in chat.",                                                                                            level = 2 },
                    { text = "Recovery attempts are spaced out to avoid repeated searches while moving. After 100 yards of movement, retries use increasing 10/20/40/60-second delays, meaningful map or travel changes can trigger an earlier retry.",                                                            level = 2 },
                    { text = "Improved handling of loading, casts, equipment use, transport transitions and combat. Late results no longer replace cleared or superseded destinations.",                                                                                                                           level = 2 },
                    { text = "Added preferred/active planner information and per-backend fallback and recovery diagnostics.",                                                                                                                                                                                      level = 2 },
                    { text = "**Walking routes and destination guidance**",                                                                                                                                                                                                                                        level = 1 },
                    { text = "Added Mapzeroth road and capital-street walking routes on Forever, respecting its native Walking routes setting.",                                                                                                                                                                   level = 2 },
                    { text = "Improved fixed walking directions for Mapzeroth, Polestar and QuestieRouter. Ordinary route points advance when reached or passed nearby, including during fast mounted movement, while required crossings, floors and transport stops remain protected.",                           level = 2 },
                    { text = "Arrow, world marker and map pins advance together. Route updates preserve walking progress and exact destinations instead of returning to already passed points.",                                                                                                                   level = 2 },
                    { text = "Added recovery when leaving Mapzeroth roads or QuestieRouter paths, and Polestar lift boarding, departure and missed-landings.",                                                                                                                                                     level = 2 },
                    { text = "Added **Follow ground paths while flying**, disabled by default. On supported Retail routes, self-flight can bypass ground directions when the planner approves flight connectivity, landing restores walking guidance. Required stops remain intact.",                              level = 2 },
                    { text = "Walking instructions now name the destination when known, with quest or objective context underneath. Named lifts, stairs, passages and transport approaches retain their specific instructions.",                                                                                   level = 2 },
                    { text = "Improved consistency of walking labels across TomTom, plaques and queue details, including consecutive hand-ins at the same identified NPC.",                                                                                                                                        level = 2 },
                    { text = "**Travel actions and transport**",                                                                                                                                                                                                                                                   level = 1 },
                    { text = "Added distinct boat, airship and zeppelin icons across supported route planners, guides and world markers.",                                                                                                                                                                         level = 2 },
                    { text = "Improved travel-button icons for items, spells and Hearthstones, including Polestar's Hearthstone.",                                                                                                                                                                                 level = 2 },
                    { text = "Travel buttons hide during combat to prevent use of an action from an earlier route and return with the current action afterward.",                                                                                                                                                  level = 2 },
                    { text = "Switching destinations during a travel spell cast allows the cast to finish before deferred planning resumes.",                                                                                                                                                                      level = 2 },
                    { text = "Farstrider connecting flights identify the departure flight master and the final landing. Boat, zeppelin and Deeprun Tram legs advance at the receiving dock. Dungeon and raid exits advance when you leave the instance.",                                                          level = 2 },
                    { text = "Farstrider routes update when its travel data changes, including newly discovered Forever flight paths.",                                                                                                                                                                            level = 2 },
                    { text = "Routes to waypoints inside dungeons and raids can use Farstrider's verified entrance when Blizzard's entrance is unavailable.",                                                                                                                                                      level = 2 },
                    { text = "Polestar points toward the receiving dock once a ride is underway. Queue details show the estimated time remaining when available.",                                                                                                                                                 level = 2 },
                    { text = "Mapzeroth quest-follow requests reuse equivalent active routes, and corpse-trip resumption respects AWP routing without interfering with native previews.",                                                                                                                          level = 2 },
                }
            },
            {
                title = "Flight Map Assist (Retail and Forever)",
                entries = {
                    { text = "Extended the Taxi List, route marker, hover highlights and optional automatic flight selection to WoW Forever.",                                                                                                                       level = 1 },
                    { text = "InFlight timing works on both clients. On Forever, the Taxi List can also use DaylightUI's recorded or bundled times, then Farstrider or Ellesmere UI estimates.",                                                                     level = 1 },
                    { text = "Reachable destinations show their current fare in the Taxi List and tooltip.",                                                                                                                                                         level = 1 },
                    { text = "Automatic flight selection rechecks the route and departure flight master before boarding, including when the route changes as the flight map opens. A connecting ticket is selected when the flight map confirms the planned stops.", level = 1 },
                    { text = "Improved tooltip and hover-marker updates when the destination beneath the cursor changes.",                                                                                                                                           level = 1 },
                }
            },
            {
                title = "Quest, Map and Waypoint Improvements",
                entries = {
                    { text = "**Quest support and Questie (WoW Forever)**",                                                                                                                                                                                                     level = 1 },
                    { text = "Improved ordinary quest destinations with shared action information, objective progress and quest context across the arrow, overlay, plaque and queue.",                                                                                          level = 2 },
                    { text = "Optional QuestieDB data can enrich identified quests even when Questie is not running or the waypoint came from another source. Missing data retains normal Blizzard behavior.",                                                                  level = 2 },
                    { text = "Questie pins and tracker waypoints retain the correct quest and objective while preserving explicitly selected coordinates. Ready quest data can also fill missing destinations for existing automatic quest following.",                         level = 2 },
                    { text = "Added **Route with AzerothWaypoint** to DaylightUI's quest tracker and journal menus without changing watched quests.",                                                                                                                           level = 2 },
                    { text = "**Map waypoints and queues**",                                                                                                                                                                                                                    level = 1 },
                    { text = "Added export of all saved manual waypoints or the open queue as copyable TomTom commands.",                                                                                                                                                       level = 2 },
                    { text = "Improved map clicks near zone boundaries, including Forever QuestieRouter clicks, so destinations use the outdoor zone beneath the cursor when identifiable.",                                                                                    level = 2 },
                    { text = "Improved waypoint placement when map information becomes available late and preserved quest icons and NPC context on final walking approaches.",                                                                                                  level = 2 },
                    { text = "Switching between guides and manual waypoints now consistently honors the latest selection, even during route calculation or TomTom pin updates.",                                                                                                level = 2 },
                    { text = "Clearing a manual route after the guide has advanced now resumes the latest guide step through the selected planner.",                                                                                                                            level = 2 },
                    { text = "Original Ctrl-click map pins remain visible when a route starts with a Hearthstone or another travel action, removing the pin clears its manual route.",                                                                                          level = 2 },
                    { text = "Improved Forever Shift- and Alt-click handling with Zygor, Polestar and QuestieRouter, preventing duplicate or leftover waypoints.",                                                                                                              level = 2 },
                    { text = "TomTom's **Remove all waypoints** now cancels pending manual routes, including those cleared during combat.",                                                                                                                                     level = 2 },
                    { text = "Queue counts include collapsed sections, and empty queues display a properly spaced empty-state message. Wrapped queue names fit their rows.",                                                                                                    level = 2 },
                    { text = "**Combat navigation**",                                                                                                                                                                                                                           level = 1 },
                    { text = "Manual waypoints and current guide destinations can update during combat.",                                                                                                                                                                       level = 2 },
                    { text = "TomTom Direct, Farstrider, Mapzeroth and Dugi can plan during combat on both clients. Forever also supports combat planning with Zygor, QuestieRouter and Polestar. Retail Zygor displays direct guidance while waiting for its native planner.", level = 2 },
                    { text = "AWP rechecks destinations after combat when travel options were restricted. Interrupted QuestieRouter terrain searches resume from the current position when needed.",                                                                            level = 2 },
                    { text = "Clearing or replacing a route during combat no longer allows an outdated planning result to restore it afterward.",                                                                                                                               level = 2 },
                    { text = "**Corpse waypoints**",                                                                                                                                                                                                                            level = 1 },
                    { text = "Improved corpse recognition across all travel backends.",                                                                                                                                                                                         level = 2 },
                    { text = "Corpse routes remain temporary, preserve saved manual queues and clear with TomTom's normal corpse waypoint removal.",                                                                                                                            level = 2 },
                    { text = "Clearing a corpse waypoint while dead or ghosted clears the arrow, the interrupted guide or queue resumes on resurrection. New manual destinations remain available while ghosted.",                                                              level = 2 },
                    { text = "When Blizzard tracks the corpse, its world marker points to the body while TomTom can follow a walking route.",                                                                                                                                   level = 2 },
                }
            },
            {
                title = "UI Integrations and Appearance",
                entries = {
                    { text = "**Automatic appearance selection**",                                                                                                                                                                                                                  level = 1 },
                    { text = "AWP now automatically matches a supported UI addon when exactly one is ready. When several are available, a startup chooser offers each style and the original AWP appearance.",                                                                      level = 2 },
                    { text = "Supports DaylightUI, Ellesmere UI, ElvUI and GW2 UI, with DaylightUI limited to Forever. Only one provider styles AWP at a time.",                                                                                                                    level = 2 },
                    { text = "Explicit choices are remembered. Select **General > UI Style > Automatic** to restore automatic selection.",                                                                                                                                          level = 2 },
                    { text = "If the selected UI addon is unavailable, AWP temporarily restores its original appearance and offers available alternatives without discarding saved preferences. Escape dismisses the chooser for that session.",                                    level = 2 },
                    { text = "Styling remains independent of routing and tracker hosting. Tracker Viewer Auto colors remain contextual, even when UI text matching is enabled, choose UI colors to use the UI style instead.",                                                      level = 2 },
                    { text = "**Tracker hosting**",                                                                                                                                                                                                                                 level = 1 },
                    { text = "Added Questie tracker hosting on Forever, placing enabled guide Viewers above quests in its shared scrolling area. Fixed empty-tracker sizing when Viewers detach.",                                                                                  level = 2 },
                    { text = "Added GW2 UI tracker hosting on Retail and Forever, with independently collapsible guide sections above native quests.",                                                                                                                              level = 2 },
                    { text = "Improved DaylightUI and Ellesmere UI custom tracker spacing, guide widths, action placement and shared scrolling behavior. DaylightUI's native tracker opacity and mouseover fade also apply to guide sections.",                                     level = 2 },
                    { text = "Ellesmere UI supports guide Viewers on both clients. Dedicated tracker hosting is available on Forever. AWP uses Blizzard docking on Retail and on Forever when the custom tracker is off. AWP still selects Kaliel's Tracker first when available.", level = 2 },
                    { text = "Supported dedicated trackers avoid experimental Blizzard docking. The warning still applies when ElvUI or Ellesmere UI uses Blizzard's tracker.",                                                                                                     level = 2 },
                    { text = "**DaylightUI (WoW Forever)**",                                                                                                                                                                                                                        level = 1 },
                    { text = "Added DaylightUI styling for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.",                                                                                                                             level = 2 },
                    { text = "Independent appearance settings for guide Viewers, action panels, plaques, navigation labels and AWP windows.",                                                                                                                                       level = 2 },
                    { text = "Headers and panels use DaylightUI's full appearance, with independent border-width and background-opacity overrides for plaques and windows.",                                                                                                        level = 2 },
                    { text = "AWP's DaylightUI settings are shared between both settings windows.",                                                                                                                                                                                 level = 2 },
                    { text = "DaylightUI's minimap drawer stays open while AWP menus are in use and resumes its normal timeout afterward.",                                                                                                                                         level = 2 },
                    { text = "**Ellesmere UI (Retail and Forever)**",                                                                                                                                                                                                               level = 1 },
                    { text = "Added Ellesmere UI styling for the EUI, Blizzard, Classic and Forever looks for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.",                                                                          level = 2 },
                    { text = "Added independent styling controls for guide Viewers, action panels, navigation labels, plaques and AWP windows, with shared settings in Ellesmere UI's AzerothWaypoint section.",                                                                    level = 2 },
                    { text = "Added live search across the Ellesmere UI AzerothWaypoint settings pages, including setting descriptions, Clear Search and empty-result feedback. Search retains focus while results update.",                                                        level = 2 },
                    { text = "AWP's Ellesmere UI settings are shared between both settings windows.",                                                                                                                                                                               level = 2 },
                    { text = "Requires Blizzard Skins+ and its AzerothWaypoint addon skin. Preset changes follow Ellesmere UI's normal reload requirements.",                                                                                                                       level = 2 },
                    { text = "**ElvUI (Retail and Forever)**",                                                                                                                                                                                                                      level = 1 },
                    { text = "Added ElvUI styling for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.",                                                                                                                                  level = 2 },
                    { text = "Uses ElvUI's native fonts, media, controls and settings-widget styling, with improved sidebar buttons, sliders and close controls.",                                                                                                                  level = 2 },
                    { text = "AWP and ElvUI settings share appearance preferences for related ElvUI settings. ElvUI also provides shortcuts to AWP options, queue and help.",                                                                                                       level = 2 },
                    { text = "**GW2 UI (Retail and Forever)**",                                                                                                                                                                                                                     level = 1 },
                    { text = "Added GW2 UI styling with shared config in AWP settings and GW2 UI's AzerothWaypoint section.",                                                                                                                                                       level = 2 },
                    { text = "When the GW2 UI map skin is active, Waypoint Queues opens beside the map when space allows and keeps the quest pane accessible.",                                                                                                                     level = 2 },
                    { text = "Appearance and tracker updates preserve unchanged layouts and apply deferred changes after combat.",                                                                                                                                                  level = 2 },
                }
            },
            {
                title = "Arrow and Pinpoint Customization",
                entries = {
                    { text = "Added standalone **Minimal, Forever, Blizzard, Classic, Clean and Modern** plaques on Retail and Forever.",                                                                                                      level = 1 },
                    { text = "Forever uses a bronze frame, Blizzard a silver frame, Classic the traditional dialog border, Minimal a compact dark panel, Clean a rounded dark panel, and Modern a warm rounded design with bevel and shadow.", level = 1 },
                    { text = "Renamed the previous Modern plaque to **Future**, preserving its artwork and saved selection. The original Default plaque is now **Fantasy**.",                                                                  level = 1 },
                    { text = "Added independent background and border opacity for all six new standalone styles. Minimal, Clean and Modern also support 1-8 pixel border thickness with automatic text spacing.",                              level = 1 },
                    { text = "Plaque adjustments are remembered per style.",                                                                                                                                                                   level = 1 },
                }
            },
            {
                title = "Settings, Profiles and Help",
                entries = {
                    { text = "**Settings profiles and sharing**",                                                                                                                                                                        level = 1 },
                    { text = "Added a Profiles page with shared account defaults and optional per-character profile selection. Existing settings become the Default profile.",                                                           level = 2 },
                    { text = "Create, duplicate, rename and back up profiles, or export a copyable settings string for sharing across Retail and Forever.",                                                                              level = 2 },
                    { text = "Imports preview changes and unavailable integrations before saving a new profile or explicitly replacing an existing one.",                                                                                level = 2 },
                    { text = "Profiles include AWP appearance, preferences and frame positions. Queues, active navigation, guide progress and other addons' settings are not included. Queue's can be exported in AWP's Queue window.",  level = 2 },
                    { text = "In-game Help links jump directly to related pages and sections. On WoW Forever, you can follow them with a controller.",                                                                                   level = 2 },
                    { text = "**Settings usability**",                                                                                                                                                                                   level = 1 },
                    { text = "Added individual Reset controls for AWP settings on both clients, with or without appearance matching. Reset icons appear only when values differ from their defaults and show the default in a tooltip.", level = 2 },
                    { text = "Improved slider spacing, editable values, labels and NEW/UPDATED badges, including disabled settings and narrow layouts.",                                                                                 level = 2 },
                    { text = "Fixed settings refreshes interrupting dropdown clicks, slider drags or color editing.",                                                                                                                    level = 2 },
                    { text = "Updated in-game Help for guide controls, routing, UI Style, provider-specific commands and live plaque previews.",                                                                                         level = 2 },
                }
            },
            {
                title = "Performance, Stability and Diagnostics",
                entries = {
                    { text = "Reduced unnecessary guide progress scans, route searches, layout rebuilds and appearance refreshes when information has not changed.",                                                level = 1 },
                    { text = "Improved shared route and guide handling to prevent outdated results, empty guide queues, stale helper actions and inactive guide updates from interfering with current navigation.", level = 1 },
                    { text = "Improved startup handling for optional addons, late tracker initialization and appearance selection.",                                                                                level = 1 },
                    { text = "Deferred settings search and release-badge indexing, along with certain diagnostic setup, until first use.",                                                                          level = 1 },
                    { text = "Expanded `/awp mem` with startup file-group and initialization timings, and improved `/awp churn` cancellation and routing statistics.",                                              level = 1 },
                    { text = "Improved saved-settings validation, removing retired or unrecognized fields while preserving recognized queues, guide identities, positions and disabled-integration preferences.",   level = 1 },
                }
            },
        },
    },
}
