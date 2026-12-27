local NS = _G.AzerothWaypointNS

NS.CHANGELOG_DATA = {
    {
        version = "5.3.3",
        sections = {
            {
                title = "Mapzeroth 2.1.0 on Forever and 2.8.0 on Retail",
                entries = {
                    { text = "On Forever, AWP follows Mapzeroth's **Automatic**, **Safest**, and **Fastest** walking routes. Changing **Offroading**, **Drops off ledges**, or terrain routing updates the current route. The same preferences apply to corpse runs.",                     level = 1 },
                    { text = "Walking guidance responds sooner when you stray from the path or miss a floor change. Repeated recalculations are limited while you remain off course.",                                                                                                     level = 1 },
                    { text = "Swimming segments now show swim instructions and an icon. On the final approach, the world marker and queue keep the destination's title and icon and show the swimming instruction underneath. The queue also tells you when the last steps are unmapped.", level = 1 },
                    { text = "Added guidance for the Arathi Highlands rowboats on Forever and the Winter Veil sleighs on Retail. AWP rechecks travel requirements before using a route and waits for arrival at the other end before advancing.",                                          level = 1 },
                    { text = "Mapzeroth diagnostics now show terrain availability, the requested and effective offroading settings, and counts for path calculations, cache hits, and loading waits.",                                                                                     level = 1 },
                }
            },
            {
                title = "WoW-Pro 2026.12.24.A",
                entries = {
                    { text = "Reloading a guide or reusing a row now invalidates old Viewer and controller actions, skip confirmations, and waypoint selections, even when the step number and coordinates match.",                                             level = 1 },
                    { text = "Valid guide choices in WoW-Pro's lists and dropdowns can activate navigation once the guide is ready. Rejected choices, background loads, and selections superseded by a newer navigation choice leave the current route alone.", level = 1 },
                    { text = "AWP checks the live flight step before offering or boarding a taxi. Completed, skipped, or replaced steps lose their boarding offers immediately, including when an older taxi leg is still in the route.",                       level = 1 },
                    { text = "**Back** can reopen a missing quest acceptance on a step with multiple quest IDs. When several earlier steps match, you can choose which one to reopen. Dependent steps may still be skipped.",                                   level = 1 },
                    { text = "**Skip** now rejects the final guide step and asks for confirmation again if the list of dependent steps changes.",                                                                                                               level = 1 },
                }
            },
            {
                title = "DaylightUI 3.1-3.3",
                entries = {
                    { text = "Added Retail beta support for DaylightUI styling, appearance profiles, and Guide Viewers. **Auto** selects DaylightUI when it is the only available style. Styling works independently of tracker docking.",                                  level = 1 },
                    { text = "Choose **Route with AzerothWaypoint** from a quest menu on either client. The action checks the quest ID again on click and preserves your watched quests. DaylightUI's automatic marker updates no longer count as manual waypoint clicks.", level = 1 },
                    { text = "On Retail, DaylightUI's automatic campaign handoff now preserves active and pending manual routes. Automatic quest routing also checks the active guide's destination, so matching steps from guides such as WoW-Pro are protected.",         level = 1 },
                    { text = "The World Map queue follows DaylightUI's map resizing on both clients and opens beside the map when its optional journal is shown.",                                                                                                          level = 1 },
                    { text = "Scrolling avoids extra heading placement before the Quests heading reaches its pinned position. Tracker status and refresh diagnostics now report attachment problems and heading placements.",                                               level = 1 },
                }
            },
            {
                title = "Ellesmere UI 10.2.5 and Minimap Dragging",
                entries = {
                    { text = "Restored standalone dragging after Ellesmere releases the AWP minimap button, including after hiding and re-enabling it on the button row or in the flyout.", level = 1 },
                    { text = "Minimap snapping now follows the visible edges of square, rectangular, and cropped maps. Round maps keep their circular snapping.",                           level = 1 },
                }
            },
            {
                title = "Compatibility and Testing",
                entries = {
                    { text = "Updated the integration list, Help, and walking guidance for Mapzeroth and DaylightUI. Appearance selection now reports missing styling capabilities when a provider is unavailable.",                                                          level = 1 },
                    { text = "Expanded tests for Mapzeroth terrain loading, swimming, travel requirements, and recovery, plus WoW-Pro guide changes, flight landing, and dependent skips.",                                                                                   level = 1 },
                    { text = "Updated native tracker and minimap tests to use the installed client builds. Added coverage for DaylightUI campaign handoffs and Retail scenarios, Ellesmere visibility and scroll restoration, and minimap dragging after ownership changes.", level = 1 },
                }
            },
        },
    },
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
}
