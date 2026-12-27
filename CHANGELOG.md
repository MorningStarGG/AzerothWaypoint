# Changelog

## 5.3.3

This update adds swimming guidance and new travel connections for Mapzeroth, improves WoW-Pro step and flight handling, and brings DaylightUI support to Retail. It also fixes minimap dragging after Ellesmere releases the AWP button.

### Mapzeroth 2.1.0 on Forever and 2.8.0 on Retail

- On Forever, AWP follows Mapzeroth's **Automatic**, **Safest**, and **Fastest** walking routes. Changing **Offroading**, **Drops off ledges**, or terrain routing updates the current route. The same preferences apply to corpse runs.
- Walking guidance responds sooner when you stray from the path or miss a floor change. Repeated recalculations are limited while you remain off course.
- Swimming segments now show swim instructions and an icon. On the final approach, the world marker and queue keep the destination's title and icon and show the swimming instruction underneath. The queue also tells you when the last steps are unmapped.
- Added guidance for the Arathi Highlands rowboats on Forever and the Winter Veil sleighs on Retail. AWP rechecks travel requirements before using a route and waits for arrival at the other end before advancing.
- Mapzeroth diagnostics now show terrain availability, the requested and effective offroading settings, and counts for path calculations, cache hits, and loading waits.

### WoW-Pro 2026.12.24.A

- Reloading a guide or reusing a row now invalidates old Viewer and controller actions, skip confirmations, and waypoint selections, even when the step number and coordinates match.
- Valid guide choices in WoW-Pro's lists and dropdowns can activate navigation once the guide is ready. Rejected choices, background loads, and selections superseded by a newer navigation choice leave the current route alone.
- AWP checks the live flight step before offering or boarding a taxi. Completed, skipped, or replaced steps lose their boarding offers immediately, including when an older taxi leg is still in the route.
- **Back** can reopen a missing quest acceptance on a step with multiple quest IDs. When several earlier steps match, you can choose which one to reopen. Dependent steps may still be skipped.
- **Skip** now rejects the final guide step and asks for confirmation again if the list of dependent steps changes.

### DaylightUI 3.1–3.3

- Added Retail beta support for DaylightUI styling, appearance profiles, and Guide Viewers. **Auto** selects DaylightUI when it is the only available style. Styling works independently of tracker docking.
- Choose **Route with AzerothWaypoint** from a quest menu on either client. The action checks the quest ID again on click and preserves your watched quests. DaylightUI's automatic marker updates no longer count as manual waypoint clicks.
- On Retail, DaylightUI's automatic campaign handoff now preserves active and pending manual routes. Automatic quest routing also checks the active guide's destination, so matching steps from guides such as WoW-Pro are protected.
- The World Map queue follows DaylightUI's map resizing on both clients and opens beside the map when its optional journal is shown.
- Scrolling avoids extra heading placement before the Quests heading reaches its pinned position. Tracker status and refresh diagnostics now report attachment problems and heading placements.

### Ellesmere UI 10.2.5 and Minimap Dragging

- Restored standalone dragging after Ellesmere releases the AWP minimap button, including after hiding and re-enabling it on the button row or in the flyout.
- Minimap snapping now follows the visible edges of square, rectangular, and cropped maps. Round maps keep their circular snapping.

### Compatibility and Testing

- Updated the integration list, Help, and walking guidance for Mapzeroth and DaylightUI. Appearance selection now reports missing styling capabilities when a provider is unavailable.
- Expanded tests for Mapzeroth terrain loading, swimming, travel requirements, and recovery, plus WoW-Pro guide changes, flight landing, and dependent skips.
- Updated native tracker and minimap tests to use the installed client builds. Added coverage for DaylightUI campaign handoffs and Retail scenarios, Ellesmere visibility and scroll restoration, and minimap dragging after ownership changes.

## 5.3.2

This update improves guide integration with APR 7.10.0, Ellesmere UI 10.2.2, RestedXP 4.11.46, and Polestar 0.5.1. It also improves Guide Action icons across supported guides and adds quest timer and elite details to Tracker Viewer tooltips.

### Tracker Viewers and Guide Actions

- Zygor's vehicle exit button now uses Blizzard's vehicle exit icon. Missing or question-mark artwork uses the appropriate action icon or a category fallback across the Tracker Viewer, Guide Actions panel, and controller menu.
- Improved item, spell, equipment, extra action, pet, and pet battle icons when the guide supplies their identity. This includes AuroraGuide quest items, Polestar bag helpers, and WoWPro pet battle switches. Valid guide textures, sprite crops, atlases, and portraits are preserved.
- Uncached item and spell artwork can update when the corresponding data arrives. Pet and extra action artwork refreshes when relevant game events occur. Unrelated item and spell updates no longer trigger unnecessary action rebuilds, and repeated lookups reuse cached results.
- Hover over a single quest or focus it with a controller to see its elite status and remaining time when available. Reopen the tooltip to refresh the timer. Grouped quest rows and existing quest tooltips avoid incorrect or duplicate details.
- **Open Quest Details** remains available when only the guide's progress or destination changes and the original quest row is still valid.

### Azeroth Pilot Reloaded 7.10.0

- Training steps follow the trainer APR selects for the current lesson, with the corresponding NPC name, trainer icon, and location when available. Completed lessons release their destination, and elevation information is retained for navigation.
- Improved presentation of event scenarios, achievement progress (including Souvenir Seeker), dungeon entrance and exit instructions, and multi-line guide notes.
- On WoW Forever, the Tracker Viewer respects APR's Self-Found instructions and omitted trade activities. Profession steps can show the appropriate auction-house restriction warning.
- Hunters on Forever can use APR's pet trainer data through **Search Nearby** or `/awp search pet trainer`. Nearby searches reject outdated results if the player's location, phase, character, or navigation data changes while the search is running. Candidate filtering completes in fewer scheduled batches where supported.

### Ellesmere UI 10.2.2

- The AWP minimap button works with Ellesmere's Addon Buttons flyout and row layouts. It follows Ellesmere's positioning while managed, retains its settings and quick-menu clicks, and restores standalone positioning when released.
- Hiding the AWP shortcut respects Ellesmere's visibility and profile changes, including late addon discovery. Layout changes defer until combat ends when necessary.
- Docked Tracker Viewers use the actual scrollbar track height for the scroll thumb and dragging, keeping scrolling aligned with Ellesmere's tracker and scrollbar visibility settings.

### RestedXP 4.11.46

- Hover or focus an eligible turn-in row to see RestedXP's explicit guide reward choice when reward recommendations are enabled. The item name is shown when the matching reward dialog supplies it. Quest completion and reward selection still use the game's dialog.
- Recent guides and the native guide chooser respect client, guide availability, and mode restrictions, including MoP-only guides. AWP takes navigation ownership only after RestedXP confirms the selected guide loaded successfully.
- Improved safety when the game restricts access to guide steps, quest or NPC information, waypoints, and flight instructions. Missing or restricted data is handled without following an invalid destination or offering stale actions.
- Guide row caches account for current guide identity, reward choices, and active step changes. Quest contact matching also checks readable quest IDs and dialogue information before identifying acceptance or turn-in targets.

### Polestar 0.5.1 (WoW Forever)

- Improved navigation with Polestar's latest 3D walking data. When height is unavailable, AWP can use Polestar's tracked floor to identify a missed lift boarding and recover the route from the correct floor. Restricted position, flight, teleport, and travel data is handled safely.
- Destinations update when Polestar reranks a spawn as you move, even if the guide and goal stay the same. Guide menus and actions check the current goal and tab before targeting, cycling spawn locations, or making route choices.
- Improved guide switching from Polestar's compact, minimal, side, and other native tab layouts and guide menus. A successful explicit selection can activate AWP navigation, while routine native refreshes leave the current navigation owner in control.
- **Find players on this quest** follows Polestar's current Group Finder eligibility and native channel selection. Availability is checked again when you use the action.
- The Tracker Viewer guide menu offers **Clean up quest log** when Polestar has quests to review. This opens Polestar's own confirmation dialog.
- Hover or focus the matching turn-in row to read Polestar's reward recommendation reason while its reward panel is open and reward recommendations are enabled.
- The Flight Map Taxi List can use Polestar's learned flight-time estimates when recorded times are unavailable. Estimates are marked with a tilde (~), calculated together for reachable destinations where possible, and refreshed when flight recordings or talent changes affect them.
- Profession material prices refresh only when relevant values change and the Viewer is visible. Hidden Viewers catch up when reopened. Item-data updates are filtered to the current guide's dependencies, and unchanged presentation is reused to avoid unnecessary work.

### Compatibility and Testing

- Expanded diagnostics for guide-action artwork, APR event and trainer destinations, nearby service searches, RestedXP guide selection, and Polestar navigation and refresh state.
- Expanded regression coverage for the latest APR, Ellesmere, RestedXP, and Polestar releases, shared quest tooltips, and Guide Action icons. Updated the Questie 12.22 tracker focus test for its queued layout updates.

## 5.3.1

This update improves Questie patrol waypoints, keeps Waypoint Queues aligned when resizing DaylightUI's world map, and improves daily and weekly quest icons.

### Questie 12.21.0 (WoW Forever)

- Ctrl-clicking a patrol line now preserves the same quest, objective, and destination as clicking its matching Questie icon.
- Fixed incorrect quest information carrying over when Questie reuses map icons or multiple icons overlap.

### DaylightUI 3.0.1 (WoW Forever)

- The **Waypoint Queues** tab and docked panel follow the world map as you resize it. Queue names, destination details, and buttons adjust to the available space. Manually positioned panels stay where you placed them.
- Resizing the map no longer unnecessarily rebuilds queue contents.
- Tracker Viewers respond to relevant tracker and text size changes without refreshing when unrelated quest log settings change.

### World Overlay

- Daily and weekly quests can now use their corresponding icons when Blizzard's quest log identifies their frequency. Existing campaign, legendary, important, and other specialized quest icons retain priority.

### Compatibility and Testing

- Expanded RestedXP testing for walking loops, waypoint instructions, and Tracker Viewer presentation on Retail and WoW Forever.
- Updated Ellesmere UI 10.2 testing for quest pop-ups, scrolling, and clickable quest rows alongside docked Tracker Viewers.


## 5.3.0

This update adds dedicated Syling Tracker docking, adds support Ellesmere's new quest tracker on Retail, and gives each Tracker Viewer its own header and text style. Mapzeroth now uses its new ground paths on WoW Forever, and Polestar and DaylightUI support their latest versions.

### Tracker Viewers

- Choose **Header Background** for each guide. **Match Tracker** follows the docked tracker, **Transparent** removes the strip behind the controls, and **Framed** gives the controls a background.
- **Text Style** controls fonts and sizes independently of **Text Colors**. Match the tracker, use your selected UI Style, or choose **Custom** for your own font, outline, shadow, and four text sizes. Existing custom sizes carry over, and your custom settings stay saved when you switch styles.
- Guide text follows the docked tracker's font settings where available.
- The guide name and controls are centered as a single row. The name uses available space before shortening, and the progress and guide-menu tooltips show the full name when it does. Guide text and action buttons follow the host's usable width and quest columns as the tracker is resized.
- Added dedicated **Syling Tracker** docking. Choose where **AzerothWaypoint Guides** appears under Syling's **Contents Tracked**. The guides scroll with the tracker and can be shown without tracked quests. **Navigation Compatibility** can turn off Syling's TomTom integration so AWP controls the arrow.
- **Ellesmere UI 10.1.8** supports dedicated docking with EUI Quest Tracker on Retail and Forever. Guides can keep an otherwise empty tracker visible according to Ellesmere's visibility settings. On Retail, pending guide layout changes wait until combat ends when a visible **Find Group** or quest-item button would lose alignment.

### Mapzeroth 2.0.0 (WoW Forever) and 2.7.0 (Retail)

- On Forever, AWP follows Mapzeroth's new ground paths around obstacles and through tunnels or across bridges. Directions call out lifts, ledge drops, and gate crossings. Corpse runs use the fastest path.
- AWP waits for walking costs before choosing a route or comparing nearby services, reuses path geometry when it can, and resolves later walks from where you actually arrive. If ground data is missing, it can use Mapzeroth's route points. If a walk is blocked, AWP can try another Travel Planner.
- Both clients respect Mapzeroth's cooldown savings and Deeprun Tram settings. On Forever, the route also updates when you change **Safest**, **Fastest**, or **Drops off ledges**.
- Charged engineering transporters stay in the route even when they lead somewhere on the same map. The travel button becomes unavailable when the item has no charges left, even if it is still in your bags.
- Manual and guide routes replan once after you land if you took a different flight. Zone changes during a flight no longer trigger repeated searches.

### Polestar 0.5.0 through 0.5.0.3 (WoW Forever)

- The Tracker Viewer shows bag-space warnings, bank and mail pickup instructions, and gathering areas when Polestar supplies them.
- Guide Actions follow **Lite Mode** and Polestar's current targeting and Group Finder rules. Hearthstone buttons follow the current actionable step.
- **Search Nearby** can use Polestar to find anvils, pet trainers, and friendly or neutral auction houses when available. Specific auction-house searches use providers that can distinguish them.
- With AWP following map waypoints, Ctrl-clicking the minimap through Polestar starts an AWP route. Ctrl-click the same spot again to clear that trip. AWP pauses Polestar's game waypoint marker while it owns navigation and restores when it releases control. **Navigation Compatibility** shows the current state.
- Polestar routes respect its Hearthstone setting and use measured walking costs sooner when comparing overland travel with flights. AWP reuses costs it already has and avoids repeating the full search when only the route's starting point needs updating.
- Flight Map Assist and Taxi List hover highlights follow reachable pins in **OpenMap**, including when the pins are rebuilt or the map view switches. Redrawing pins does not trigger another automatic flight selection.
- Pausing Polestar also pauses AWP's Polestar guide navigation and Guide Actions. When Polestar resumes, guide navigation can pick up at the latest step. Manual routes keep their place.
- When Polestar offers **Resume earlier steps**, you can select it from the Tracker Viewer. The guide can revisit unfinished steps while keeping completed quests.
- Polestar can choose a shorter walk across certain zone borders after checking the terrain. The current route stays in place while that check runs.

### DaylightUI 3.0 (WoW Forever)

- AWP's appearance settings are searchable in DaylightUI's rebuilt options window. Opening the corresponding AWP settings page from DaylightUI hands off controller focus to AWP.
- Appearance changes made in AWP update DaylightUI's open settings. Rapid slider and color changes are grouped so the page can refresh while you edit.

## 5.2.2

This update adds Mapzeroth's terrain-aware routes and bank search on WoW Forever, improves Polestar's elevator guidance, and keeps newer waypoint selections in control when Questie clears an old quest.

### Mapzeroth 1.9.0 and 2.6.0

- On WoW Forever, AWP follows Mapzeroth's terrain-aware paths around obstacles and keeps required approaches such as ramps. Changing **Safest** or **Fastest** in Mapzeroth updates the active route. If Mapzeroth reports a blocked path and cannot supply a detour, AWP tries another available Travel Planner.
- Mounted routes show riding instructions and a mount icon on the World Overlay. On Forever, AWP can update the route when Mapzeroth learns your riding speed. Mounting again at the same speed or boarding a flight path avoids an unnecessary recalculation.
- Fixed boat and zeppelin guidance so the route waits for the correct landing before continuing. This includes the Feathermoon ferry in both directions.
- On Forever, **Search Nearby > Bank** and `/awp search bank` can use Mapzeroth. It looks for a reachable bank for your faction and current phase, then uses your selected Travel Planner for directions.
- **Next Profession Rank** routes to the dungeon entrance when Mapzeroth identifies a trainer inside. The waypoint names the profession and dungeon when that information is available.

### Polestar 0.4.5.2 (WoW Forever)

- Improved elevator routing in Thunder Bluff and the Undercity. AWP uses Polestar's current lift-side information when available and refreshes the route from the correct side when it changes.
- The Tracker Viewer's **Find players on this quest** action follows Polestar's eligibility rules. AWP checks again when you select it, including if the quest is now ready to turn in or you've boarded a flight since opening the menu.

### Questie 12.20.0 and QuestieDB 1.1.14 (WoW Forever)

- Turning off the Questie tracker or clearing its focused quest releases the route that followed that focus. A newer destination or a waypoint you placed yourself can stay active. **Auto-Clear Untracked Quests** still controls cleanup when you untrack a quest.
- A queued destination stays selected while its route is being planned, even if removing an earlier quest shifts its position in the queue. If you remove the selected destination itself, its pending route is cancelled.
- Quest data updates refresh the route only when they affect the quest you're following or when the provider refreshes all quest data. A queued turn-in or quest removal still takes effect if a routine update arrives at the same time.
- Quest item instructions use the game's localized item name when it's cached and fall back to the database name when needed. A waypoint to an NPC or object that drops the item still tells you where to get it.

## 5.2.1

On WoW Forever, AWP can now use recorded flight times from AuroraGuide and Polestar, follow the exact place you choose in Questie's My Journey, and offer more of Polestar's guide controls directly in the Tracker Viewer. Many other smaller fixes and improvements for queues, guide icons, transient routing, and more.

### Flight Map Taxi List (WoW Forever)

- InFlight stays first. When it has no time for a flight or is not installed/enabled, AWP looks for a recording from your other installed sources. Hover over a flight to see which addon supplied its time. A tilde (~) marks an estimate.
- Polestar supplies times your character recorded for the same departure and landing. AuroraGuide shares recordings across characters. AWP checks both flight masters against the recorded locations so a flight that ended early cannot supply the time for the full trip.

### Polestar Tracker Viewer and Guide Actions (WoW Forever)

- Nearby suggestions now share one **While you're here** section. Choose **Route This Goal** to follow one, or **Not now** to dismiss just that suggestion. AWP switches routes only when Polestar accepts the suggestion and supplies its waypoint.
- Quest tooltips now include a **Leads to** section when Polestar has follow-up details. Hover over a quest row or focus it with a controller to see which quests it unlocks, along with the chain's final quest and reward when available.
- The guide menu offers Polestar's **Free mode**, **Group Finder**, and shopping list when available. On eligible rows you can find players on the same quest, choose a route option, or clear that choice. At the end of a guide, the Viewer offers Polestar's next action, such as starting the next guide, choosing a path, or undoing a skip.
- Steps for quests started by an item now show when to collect the item and when to use it from your bags. Guide Actions can show usable items beside their objectives, a button to target a rare, and a Hearthstone button when the guide calls for it.
- Escort waypoints show Polestar's instruction to stay close when the NPC is in sight. A warning from Polestar takes priority when one applies. Changing sound, scale, or trail appearance no longer rebuilds the guide text.

### Polestar Travel Planner and Nearby Services (WoW Forever)

- Walking routes now use Polestar's road danger information. When Polestar confirms that a direct walk outside a capital is unreachable, AWP can ask it for another route. Moving away from the route triggers fewer repeat searches, and AWP can reuse walking times it already measured from possible landings.
- Boat and zeppelin guidance can recover if you leave the ride early or board the wrong one. Staying aboard a looping route keeps the ride active as its next dock changes.
- **Search Nearby** can find battlemasters through Polestar's Codex. When AWP uses Polestar for a dungeon entrance, it can choose the door for the target NPC or object's wing when Polestar identifies it.
- **Navigation Compatibility** now covers Polestar's ground trail and travel button. You can keep the trail when Polestar is your Travel Planner and both destinations match. AWP flags it when the planner or destination differs, and flags the travel button when both addons have a travel action to show.

### AuroraGuide Tracker Viewer (WoW Forever)

- Choose **Drop target** from the current travel step's menu to stop a trip to loot, a library book, or a quest you pinned and return to your leveling plan. The action checks that you're still following the same target if your guide changes while the menu is open.

### Questie and QuestieDB (WoW Forever)

- Using **TomTom** on a quest page in **My Journey** keeps Questie's exact destination and shows the quest with the NPC or object you are going to. Waypoints from standalone NPC or object pages stay independent of the last quest you viewed.
- Selecting an objective from Questie's tracker or map keeps that objective's location and text. AWP shows live progress when Questie identifies the matching quest-log row. Quests that send you to the same spot stay distinct in your waypoint queue, including after a reload.
- Updated support for QuestieDB 1.1.12's contract 6. AWP picks up quest and location corrections when they are applied or withdrawn. Progress changes for an unrelated quest no longer redraw the active quest's World Overlay.

### RestedXP 4.11.43

- At the bank, the waypoint shows the next deposit or withdrawal. The Tracker Viewer shows the banker's name once for consecutive instructions and keeps item notes with the task.
- Target buttons now show when RestedXP will also send an **Assist**, **Attack**, or **Warning** ping. The label follows your RestedXP settings and party role.
- Choose **Review quests outside this RestedXP route...** in the Tracker Viewer menu to open RestedXP's quest cleanup. You choose which quests to abandon and confirm inside RestedXP.

### Waypoint Queues and Guide Actions

- Use **Delete Selected** to remove checked queues or **Remove Selected** to remove checked destinations inside a queue. Both buttons show how many are selected. Individual delete buttons are visible now on WoW Forever.
- Temporary TomTom waypoints from certain addons that were not intended to persist are now considered **Transient** for the current session. They no longer take over navigation after a reload or character switch.
- Target buttons use a speech bubble for friendly targets and a sword for hostile targets when the guide supplies no icon. Beeline's quest-item buttons now show the item's icon when available.

## 5.2.0

This update adds Beeline and AuroraGuide support on WoW Forever, improves guide-directed flights, and brings clearer quest instructions and tooltips to Tracker Viewers. It also expands Mapzeroth integration and fixes controller, World Overlay, and waypoint queue issues.

### Beeline (WoW Forever)

- Added a Tracker Viewer for Beeline's adaptive leveling routes, with progress, upcoming steps, notes, and supported quest-item and targeting buttons.
- Use **Preview This Step** to look ahead without changing guide progress, **Do This Step** to ask Beeline to follow that step, or **Return to Active Step** to leave the preview. Right-click a step for **Why This Step?**, **Show on Map**, and Beeline's complete, skip, or undo actions.
- Beeline side trips, such as class quests, can be started with **Do It Now** or dismissed. **Back to Plan** returns to the main leveling route. The guide menu can also show nearby hand-ins, dungeon details, and reasons for changing zones when Beeline provides them.

### AuroraGuide (WoW Forever)

- Added a Tracker Viewer for AuroraGuide, with progress, upcoming steps, notes, and supported quest-item and targeting buttons.
- Use **Choose Quest** to pin a visible recommendation or open the full **Leveling Plan**. You can also select **Guide to This Quest** from a quest row. **Resume Automatic Guidance** clears the pinned quest and returns to automatic ordering.
- Hover over recommendations to see their reasons, locations, and available quest details. Progress reflects completed quests, while AuroraGuide's **Preview** setting determines how many upcoming steps appear in the Tracker Viewer. **Compact** at the top of AuroraGuide's window shows only the current recommendation in both views.
- Use **Navigation Compatibility** to review AuroraGuide's arrow, automatic waypoint, and tracker visibility settings.

### Guide Flights and Navigation Compatibility

- If the selected Travel Planner recommends walking but the active guide calls for a flight, AWP can direct you to a known flight master, suggest a closer departure, and check the available flights before boarding. If the requested flight is unavailable, AWP replans toward the guide's destination.
- **Auto Take Flight Paths** can automatically take a guide-requested flight after verifying its departure and fare. **Exact** requires a confirmed flight node, **Strong** can also use a unique destination-name match. Hold Alt or Shift to choose the flight manually.
- When another guide manages automatic flights, AWP highlights the intended destination instead of selecting the flight itself.
- **Navigation Compatibility** now groups automatic flight settings for supported guides. While AWP controls navigation, Polestar and Beeline pause their own automatic flight selection. Beeline also pauses its automatic flight-map opening through flight-master dialogue. Their saved preferences resume when AWP releases navigation.
- Fixed a startup error caused by registering an unavailable flight-path event. Newly learned flight paths can also update a guide's departure options.

### Mapzeroth 1.8.0 and 2.5.0

- Selecting a result from Mapzeroth's **Quick Search** now hands the trip to AWP when AWP controls navigation. That trip uses Mapzeroth for route planning without changing your preferred Travel Planner.
- On WoW Forever, **Search Nearby** can use Mapzeroth's trainer-rank data to find someone who teaches your next profession rank. Eligible books and quest sources remain available when they teach that rank and your character meets their requirements.
- Fixed destinations near zone boundaries so Mapzeroth quests and waypoints retain a single arrival point, along with their original names and quest details.

### Tracker Viewer Improvements

- Quest pickups and turn-ins now group related quests beneath their known contact, followed by directions and notes. Consecutive quests for the same visit can share a heading, while separate visits remain distinct.
- New **Tracker Viewer > Inline Guidance** options let you control whether short notes and tips appear directly in the Viewer or in tooltips. Beeline, AuroraGuide, and Polestar also have warning options, AuroraGuide and Polestar have recommendation-reason options. These settings are enabled by default.
- Hover over a row, or focus it with a controller, to read tooltips that organize warnings, tips, details, and recommendation reasons. Zygor can show its own goal tooltips, APR can show live quest details and objective counts, and RestedXP, Dugi, and Polestar can provide additional guide notes.
- **Polestar:** Quest-item buttons remain available in the Tracker Viewer and Guide Actions even when Polestar's native window is hidden. Eligible goals also offer **Next Target** and **Next Spawn Spot** on right-click.
- **QuestieRouter:** Skip a single quest from its row or all quests from a grouped task heading. Restore quests from the guide dropdown and add notes from the task menu. Map previews for current and upcoming tasks preserve the active waypoint and route in QuestieRouter and Beeline.
- Fixed a case where actions from an open Tracker Viewer menu could affect a different step if the guide advanced before the action was selected.

### Controller and UI Compatibility

- On WoW Forever, fixed controller errors when focus moves across restricted Blizzard controls, such as trade money fields. AWP now also checks the current selection before restoring guide focus or displaying action hints after a menu closes.
- Settings preview captions now use the full preview-column width, so longer names such as QuestieRouter fit beneath narrow screenshots. Updated in-game Help for Beeline, AuroraGuide, and the new Tracker Viewer options.

### World Overlay and Waypoint Queues

- Improved World Overlay handling when Blizzard restricts navigation distance or screen-position information, including in battlegrounds. Verified waypoints can still appear even when a distance label is unavailable.
- With DaylightUI 2.8 in, the waypoint queue opens beside the map and preserves the selected quest-log tab when not using a controller, even when DaylightUI temporarily hides its journal to display another addon's panel.
- Adjusted the world map's **Waypoint Queues** tab to avoid overlapping neighboring clickable or hover-sensitive controls, including transparent **Quests** and **Map Legend** tabs and Spoken's map button, in both mouse and controller modes.

### Performance

- AWP now starts each Travel Planner integration when its addon loads. Loading an unrelated addon no longer prompts AWP to recheck planners, guide actions, or the world map tab.
- Waypoint queues reuse unchanged route steps and TomTom pins. Moving around within the final waypoint's arrival radius no longer triggers repeated arrival updates. Leaving the area and returning still registers a new arrival.
- Tracker Viewers stay docked as guide progress changes and can update objective counts in place. When combat starts, AWP skips the extra redraw for guides that have no inline action buttons to hide. Click protection on Blizzard quest headers also reuses its existing buttons while those headers stay in place.
- On WoW Forever with a controller, the **Waypoint Queues** tab remembers nearby map buttons and checks for moved buttons in small batches. It also picks up tabs created after the map opens.
- The **Integrations** Help page builds its list the first time you open it, reducing work at login.

## 5.1.2

This update adds trainer and workshop icons to guide waypoints and improves integration with Kaliel's Tracker, Azeroth Pilot Reloaded, and RestedXP.

### Guide Destination Icons

- The World Overlay will now properly show the matching class, profession, or riding icon when a guide step identifies its trainer. Steps that lead to a known profession workshop can show its workshop icon.
- The icon updates when the guide moves to a different action at the same location. Quest objectives and travel legs keep their own icons. AWP uses the guide icon when it cannot identify the service.

### Kaliel's Tracker

- **Navigation Compatibility** can turn off Kaliel's optional TomTom integration so AWP can manage waypoints while your guides stay docked in Kaliel's Tracker. The change applies after a reload.
- Docked guides now attach when Kaliel's Tracker finishes loading and will stay in their configured order when you reorder Kaliel's own tracker sections.

### Azeroth Pilot Reloaded 7.9.2

- When you choose and confirm an APR route from the quest log while following a guide, AWP follows the selected APR step, including jumps within the same route. Active or pending manual routes keep control.

### RestedXP 4.11.42

- The Tracker Viewer uses RestedXP's native guide title. Hover over the progress bar or guide menu button to see the guide title and its group when available.

## 5.1.1

This update restores the corpse marker which was mistakenly blocked, updates RestedXP integration, and improves the Tracker Viewer, Taxi List, and minimap shortcuts.

### Corpse Navigation

- The World Overlay once again shows your corpse as soon as it becomes the active destination. Direct routes show it from the start. On routes with walking legs, TomTom guides you through each stop first.
- Turn on **World Overlay > Show Corpse Marker on Walking Path** to see where your body is while TomTom guides you along the route. The option is off by default.

### RestedXP 4.11.41

- Guide links appear as separate rows in the Tracker Viewer. Select **Copy Link** from the row menu to copy the URL.
- AWP can find the intended Hearthstone destination when a RestedXP step depends on several completed guide steps.
- **Navigation Compatibility** lets you turn off RestedXP's **Flight Path automation** when it overlaps with AWP's automatic flights. Changes to RestedXP's arrow visibility apply immediately from the same window.

### Questie (WoW Forever)

- Fixed the Questie fallback for followed quests so AWP can find a nearby quest destination when Blizzard does not provide one.

### Travel on WoW Forever

- Taxi List estimates from DaylightUI's bundled flight times and Farstrider now account for your character's Frequent Flier perk.
- Blackmaw Hold guidance now uses the entrance data available from your installed addons. With Polestar walking enabled, it can use the portal's floor when the entrance source supplies it.

### DaylightUI 2.6.1 (WoW Forever)

- **Navigate AWP Guides** moves directly to your guide when DaylightUI's quest tracker already has controller focus. You can keep moving between quests and guide rows in the same tracker.
- When DaylightUI shows **Select** and **Back**, AWP shows only the commands for the selected guide row, such as **More actions**.

### Interface and Client Support

- Swapped AWP's minimap click functions: Left-click the AWP minimap button to open settings. Right-click to open the quick menu.
- The Taxi List scrollbar starts below the search box, leaving the minimize button clear across UI styles.
- The Ellesmere custom tracker was optimized and now does less work updating its scrollbar when the thumb's size and position stay the same.
- Tracker Viewer notes, items, and spells now respects Blizzard's tooltip restrictions. Moving off a row only dismisses the tooltip it opened.
- Updated Retail compatibility to WoW 12.1.7.

### Internal Tooling

- Updated the in-game changelog generator to output cleaner layout and new flags to filter versions with or without the `--count` flag.
- Added Github action to package AWP cleanly for new releases.

## 5.1.0

This update adds Navigation Compatibility, Ellesmere UI 10 support, and improves guide tracking, quest waypoints, and travel on Retail and WoW Forever.

### Navigation Compatibility

- Open **Navigation Compatibility** at the bottom of AWP Settings or type `/awp compatibility`. The window brings guide arrows, duplicate world markers, and overlapping navigation addons into one review.
- Choose which features to keep, then select **Apply**. The review shows which choices require a reload, and you can revisit earlier choices at any time.
- Ellesmere hides docked guides when its custom tracker on Forever has no tracked quests. Turning off the custom tracker moves the guides to the next available tracker after a reload.

### Azeroth Pilot Reloaded (Retail and WoW Forever)

- AWP can use the resolved destination from APR 7.9, including its floor when known. APR's temporary Shift-click waypoints and destinations chosen through APR's nearby services can also route through AWP.
- Choose **Recover Missing Quest** from an eligible Tracker Viewer row to start APR's recovery route while keeping your original guide progress.
- **Search Nearby** can use APR's service data for vendors, repairs, flight masters, trainers, and other services. Your selected Travel Planner routes to the result.

### Polestar (WoW Forever)

- Profession steps in Tracker Viewer show skill ranks, specialization choices, material counts, and ways to get supplies. Choose among the options Polestar offers, with item and recipe tooltips where available.
- Targeting and ping buttons update when either mouse button's behavior changes, even if the guide stays on the same step.
- The World Overlay now tells you which object to click to pick up or turn in a quest. When the next quest uses the same object, AWP can update the quest details and keep the current walking route.
- **Search Nearby > Riding Trainer** can use Polestar to find a trainer your character can use.
- Walking guidance keeps the guide's destination and shows **Follow the approach** where the guide's approach matches the route. The approach advances as you walk past it.
- Polestar routing accounts for escort walking speed and can reconsider a route after measuring a longer walk than expected. It respects guide steps that tell you to save your Hearthstone or Astral Recall for later.

### Questie and QuestieDB (WoW Forever)

- Waypoints placed from Questie's loot-bag and cogwheel pins show where to get the quest-starting item or which object to interact with. The details carry over when you reuse a saved stop and updates as the quest progresses.
- For shared quests, AWP can name the turn-in NPC when QuestieDB's faction data identifies a single eligible recipient. If several recipients are still possible, AWP shows the generic turn-in instruction.

### Tracker Viewers

- **Zygor** shows recipe tooltips and skill progress. Eligible rows can open the profession window or craft the selected recipe through Zygor.
- **RestedXP** shows live skill ranks and material counts using the guide's current requirements, with item and spell tooltips where available.
- **Dugi Guides** shows skill ranks for required and optional profession steps, recognizes crafting steps, and adds item and recipe tooltips.
- **APR** shows skill goals, trainer instructions, and purchase quantities even when its native step window is hidden.
- **WoWPro** shows recipe and material details. Profession tracking IDs no longer appear as quest details.
- **QuestieRouter** keeps task selection and automatic-order options in sync with the current guide state.

### Mapzeroth (Retail and WoW Forever)

- Switching between AWP and Mapzeroth navigation clears pending quest routing from the previous navigator. Newly tracked quests still route or prompt according to your settings when their map location becomes available.
- Routes to cities such as Ironforge show a single arrival when the same destination is marked on the surrounding zone map. Walking directions and quest details carry through to the destination.

### Travel Action Cooldowns

- The travel button shows how long to wait when Polestar or Zygor chooses a Hearthstone or teleport that is on cooldown.
- The countdown also covers Dreamwalk on Dugi routes and the cooldown after equipping a teleport item on Mapzeroth routes. The button becomes usable when the selected action is ready.

### TomTom Arrow

- Use TomTom's **Waypoint Arrow > Hide during combat** for the arrow. AWP keeps your existing world overlay choice under **General > Hide World Overlay During Combat**. The travel button always hides during combat.
- Fixed **Replace Arrow**, the travel button now stays in place of the arrow when TomTom refreshes its settings or changes waypoints, including with the **Modern purple** theme.

### Dungeon and Delve Entrances

- In addition to Blizzard, Farstrider, and Mapzeroth, AWP can use verified entrances from Polestar on Forever and APR on both clients. AWP checks Blizzard, Farstrider, Polestar, Mapzeroth, then APR.
- Blackmaw Hold guidance can lead to the cave mouth before the portal. With Polestar walking enabled, the route can continue on the correct floor.

### Settings and UI

- AWP's quick menu stays open when GW2 UI closes its minimap drawer, so you can use **Search Nearby** and the guide submenus.
- Updated Ellesmere UI 10 support. The Forever custom tracker shares scrolling and folding between AWP guides and native rows, including quest-item buttons. AWP also follows Ellesmere's window background style changes.
- Improved button sizing, text wrapping, and style matching across settings, dialogs, profile management, and the Integrations page. Controller focus starts on the current choice in settings dropdowns when available.
- Settings, Help, and commands consistently use **Travel Planner**. Use `/awp planner` to see your preferred and active planners or choose a planner by name. Settings search also indexes additional UI style options.

### Performance and Diagnostics

- Combined repeated route checks so bursts of travel updates require less work. Mapzeroth checks each flight node it needs once per route validation pass.
- Reduced guide refreshes when unrelated quest data changes, and reduced repeated frame discovery for the map's queue panel and world waypoint display.
- Expanded diagnostics for route validation and waypoint activity, and refreshed regression fixtures for the supported guides, planners, and UI styles.

## 5.0.2

This update adds quest skipping to the Polestar and Dugi Tracker Viewers and makes skipped quests easier to read in Polestar.

### Polestar (WoW Forever)

- Right-click a quest row or use controller **More Actions** menu to skip it. Unrelated goals in the same step stay available, and Polestar applies its usual rules for dependent quests.
- Hover over a skipped step to see why it was skipped, or choose **Restore This Quest** from the row menu to bring back its instructions.
- **Skip Entire Step** is also available from the step header menu.
- Repeated travel instructions fold into the place heading when the guide moves on to other goals there. Hover over the heading to read the travel note.

### Dugi Guides (Retail and WoW Forever)

- Choose **Skip This Quest** or **Skip This Step** from the row menu. The action applies to the selected row, and a restore option is available if the skipped row is still visible.

## 5.0.1

This update improves Mapzeroth routing on both clients and Ellesmere UI integration on WoW Forever.

### Mapzeroth

- Updated support for Mapzeroth 1.7.0 on WoW Forever and 2.4.0 on Retail. An earlier Mapzeroth quest trip can no longer replace your active AWP route when the quest objective moves. Explicit **Route with Mapzeroth** actions still work.
- Added **Search Nearby > Next Profession Rank** on WoW Forever. Find the trainer, book vendor, or quest giver for your next rank and get directions using your selected travel planner. Try `/awp search next rank first aid`.
- Added Mapzeroth as a fallback for verified dungeon and raid entrances when Blizzard and Farstrider have no result. This includes entrance data for the five new Forever dungeons.

### Ellesmere UI (WoW Forever)

- The Taxi List now uses Ellesmere UI 9.9.6's recorded time for the exact flight route when available, adjusted for Frequent Flier.
- Reduced unnecessary tracker layout work when Ellesmere UI reorders quests by distance.
- Added a startup prompt when AWP's World Overlay and Ellesmere UI's **Show Waypoints in the World** are both enabled. You can turn off Ellesmere's marker immediately, ask to be reminded later, or dismiss the reminder permanently.

## 5.0.0

A major update expanding AzerothWaypoint into a more complete navigation and guide experience across Retail and WoW Forever. This release introduces new guide and routing integrations, controller support on Forever, expanded appearance customization, shared guide actions, settings profiles, and improvements to travel and waypoint management.

### Release Highlights

- **New guide integrations:** Dugi Guides, RestedXP, Polestar and QuestieRouter join the supported guide sources: Zygor, APR, and WoWPro. New independent Tracker Viewers for APR and WoWPro as well.
- **Controller support (WoW Forever):** Navigate guide steps, action panels, waypoint queues, settings, menus and dialogs using a controller.
- **Smarter travel routing:** New Dugi, Polestar and QuestieRouter routing backends, including support for walking routes, automatic planner fallback and route recovery.
- **Expanded quest support:** Improved quest details and objective progress, plus Questie and QuestieDB integration on Forever.
- **Flight Map Assist:** Taxi List, route markers, hover highlights and optional automatic flight selection now support both clients. Added flight fare cost to the AWP Taxi List.
- **Guide Actions:** Optional movable action panels and inline item, spell and target controls for supported guides.
- **Expanded UI integration:** DaylightUI, Ellesmere UI, ElvUI and GW2 UI appearance matching, with automatic style selection and additional tracker integrations.
- **New destination styles:** Additional pinpoint plaques with independent background, border and thickness controls.
- **Settings profiles:** Share, back up and import AWP settings across characters and supported clients.

### Guide Integrations

- **Dugi Guides (Retail and Forever)**
  - Added guide navigation through the selected AWP routing backend, an independent Tracker Viewer, native guide controls and Find Nearest service search.
  - Added optional Dugi Taxi System routing for guide and manual destinations, including travel actions and wearable teleport items. Dugi's travel preferences are respected.
  - Added six numbered guide slots, including multiple copies of a guide, using native tabs where available or AWP-managed slots when needed. Closing inactive slots preserves the current guide, opening a guide when all slots are full requires choosing one to close.
  - Hiding Dugi's native guide frame also hides its companion model viewer. Both are restored when hiding is disabled or anchored mode is used.

- **RestedXP (Retail and Forever)**
  - Added guide navigation, an independent Tracker Viewer, native guide selection and settings, and six remembered recent guides with progress preserved.
  - Supports native settings menus, including when the native guide window is hidden.
  - Added native Back, Next and objective-skip controls, Go to Step, and guide reload without losing progress. Back can recover a missing quest from its earlier acceptance step or open Go to Step when the correct step is uncertain.
  - Respects RestedXP's pause settings and displays a paused message in the Viewer.

- **Polestar (WoW Forever)**
  - Added Polestar as both a guide source and an optional routing backend. Its backend can plan routes for any AWP destination.
  - Added an independent Tracker Viewer with access to Polestar's native guide menu, tabs, goal controls and settings, even when its native window is hidden.
  - Travel planning respects Polestar's own travel, class teleport, terrain walking and route-style preferences.
  - Expanded travel support including airships, item-required portals, inventory-aware routing, probable flight paths and Astral Recall. Routes can use connections offered by the flight master you are talking to.
  - Tracker Viewer shows Polestar's escort and group quest choices, escort notes and warnings about hard fights.
  - Support for native buff, equipment, banking, training, reputation and achievement goals, along with material requirements, special hand-ins and quest explanations.
  - Displays Polestar's optional left-out quest summary and supports its bag-space helper, including spare-bag equipment and the native two-click junk deletion confirmation.
  - Previewing steps with Back or Next won't interrupt an active manual waypoint. Explicit guide or goal selection will switch navigation.
  - Uses Polestar's supported follower integration and offers a **Let AWP Show Navigation** prompt to avoid competing arrows without silently changing native preferences.

- **QuestieRouter (WoW Forever)**
  - Added QuestieRouter as a guide source, independent Tracker Viewer and selectable travel backend.
  - Supports dynamic task ordering, manual task selection, return to automatic order, native quest skipping and six remembered recent guides. Progress reflects completed quests rather than artificial linear steps.
  - Displays quest titles, descriptions, objective progress and grouped notes. The Visible Tasks setting supports up to 14 tasks, including the current task.
  - Includes an optional native banner above guide tasks, disabled by default.
  - Select a task from its heading or objective, or use **Choose Task** and **Return to Automatic Order** in the Viewer header.
  - Travel routing respects native walking and transport preferences, flight destinations, required crossings and exact final destinations. Optional navigation packs provide terrain walking directions.
  - Includes floor handling, instance entrance labels, native NPC and quest identification, and route updates when settings or travel data change.

- **Azeroth Pilot Reloaded and WoWPro (Retail and Forever)**
  - Added independent Tracker Viewers with the shared appearance, progress, tips, checkboxes, chat, native-window hiding and guide controls available to other providers.
  - APR uses its native Back, Skip and route browser. Loot and merchant steps now retain the correct associated quest in the Viewer, arrow, plaque and queue.
  - WoWPro Back can recover an earlier missing quest acceptance or offer earlier-step selection when needed. Dependent skips retain their confirmation.
  - Added WoWPro's native Current Guide Steps window and guide selector, plus six remembered recent guides with progress restoration.
  - Preserved WoWPro's multi-point waypoint progression and prevented already completed points from reappearing.

### Tracker Viewers and Guide Actions

- **Shared Tracker Viewers**
  - Expanded the common Viewer experience across supported guide addons, with independent appearance, progress, chat and visibility settings. Multiple guides can be displayed while only one controls navigation.
  - Added support for reordering guide Viewers under **General > Guide Viewer Order**. The order is saved in the active profile and also determines nearby service search priority.
  - Auto text colors now use consistent colors across guides for NPC headings, training and learning, warnings, completed objectives and skipped work. Added a **UI colors** option.
  - Added **Use custom Viewer text sizes** to each guide's Tracker Viewer settings, with separate heading, goal, notes/context and progress sizes. Existing sizes remain unchanged until enabled, fonts, outlines and shadows continue to follow the selected style. Rows resize to fit, and size overrides are included in guide profile imports and exports.
  - Added **Hide Guide Addon Name**, **Hide Guide Title**, and **Compact Active Indicator** to each Tracker Viewer. Hidden names remain in the progress and guide-menu tooltips.
  - Improved header spacing, alignment, progress sizing, collapse controls and narrow-width layouts across tracker hosts. Inactive Viewers no longer reserve unnecessary active-indicator space.
  - Improved step checkbox placement and spacing when guide titles are hidden.
  - Added consistent local chat output options: none, count or titles for sticky summaries, full instructions, or sticky instructions only.
  - Guide arrow recommendations are coordinated with other startup notices and change native settings only when explicitly accepted.

- **Guide Actions and quest details**
  - Added independent movable action panels, optional inline action buttons and category filters for supported guides. Panels include drag handles and remember their positions separately.
  - Native action controls can be hidden independently of the AWP panel, inline buttons and native guide window. Inventory Cleanup is disabled by default and retains native confirmations.
  - Prepared item, spell and target actions can remain available during combat. If the guide changes, the panel indicates that an update is pending and applies the replacement after combat. Native helper actions remain subject to their original restrictions.
  - Action buttons show native item, equipment, toy and spell tooltips, including supported tooltip-addon styling and comparisons.
  - Added **Open Quest Details** to quest-related guide row and section menus. Sections containing several quests offer a choice, viewing details does not change guide progress, tracking or navigation.
  - Guide actions remain separate from the travel button used for route-related items and spells.

- **Guide menus and commands**
  - Expanded named guide commands, including guide switching, loading, local chat output, Viewer visibility, native-window visibility and safe window recovery. Unsupported native actions report that they are unavailable rather than changing unrelated settings.
  - Removed the old Zygor Viewer shortcuts `/awp trackerviewer` and `/awp zygorviewer` and their aliases. Use `/awp zygor viewer` and `/awp zygor native` for their respective controls.
  - Moved Zygor's compact-window control to `/awp zygor compact on|off|toggle|status`.
  - The minimap menu now lists loaded guides in the configured Viewer order, including disabled Viewers, with provider-specific shortcuts and independent visibility controls. Added **Search Nearby** for browsing supported services.
  - Added support for native guide transitions from Zygor guide-loading rows and Polestar's suggested alternative guides.
  - Background guide updates no longer take navigation away from another active guide or manual destination.

### Controller Support (WoW Forever)

- Added shared controller navigation for guide Viewers, action panels, settings, waypoint queues, help, menus and dialogs.
- Guide toolbars and task rows support directional navigation, skipping disabled controls and decorative elements. Navigation between docked guide sections preserves the correct guide's actions and menu controls without making that guide active.
- Press the right stick on a focused task to use its available action or open a picker when multiple actions are available. Additional task actions remain available through menus.
- Added three optional, unbound key bindings under **AzerothWaypoint**: Navigate AWP Guides, Open AWP Menu and Use Active Guide Action.
- Added controller-friendly slider adjustment, numeric editing, paged dropdowns, color editing and guide reordering with confirm/cancel controls.
- DaylightUI and GW2 UI controller scrolling respects visible tracker boundaries, pinned headers, scroll indicators and quest-item buttons.
- Added a Controller settings page and `/awp controllerdiag` for diagnostics without changing the player's controller layout.

### Navigation and Travel

- **Search Nearby**
  - Added shared nearby-service search through the minimap menu and `/awp search`. Available Zygor, Dugi and Polestar (Forever) integrations are checked in Guide Viewer Order, the first matching result uses the selected travel planner, even when that guide's Viewer is disabled.
  - Browse supported vendor, profession, class, weapon master and workshop categories. Specific searches do not substitute unrelated services, and each guide's native Find Nearest menu remains provider-specific.

- **Automatic route fallback and recovery**
  - If a travel planner fails, AWP now tries other available planners before falling back to TomTom Direct. Your selected backend remains preferred, intentional direct and walking settings are respected.
  - Existing guidance remains visible while a replacement route is calculated. AWP can return to the preferred planner automatically and announces successful fallback or recovery in chat.
  - Recovery attempts are spaced out to avoid repeated searches while moving. After 100 yards of movement, retries use increasing 10/20/40/60-second delays, meaningful map or travel changes can trigger an earlier retry.
  - Improved handling of loading, casts, equipment use, transport transitions and combat. Late results no longer replace cleared or superseded destinations.
  - Added preferred/active planner information and per-backend fallback and recovery diagnostics.

- **Walking routes and destination guidance**
  - Added Mapzeroth road and capital-street walking routes on Forever, respecting its native Walking routes setting.
  - Improved fixed walking directions for Mapzeroth, Polestar and QuestieRouter. Ordinary route points advance when reached or passed nearby, including during fast mounted movement, while required crossings, floors and transport stops remain protected.
  - Arrow, world marker and map pins advance together. Route updates preserve walking progress and exact destinations instead of returning to already passed points.
  - Added recovery when leaving Mapzeroth roads or QuestieRouter paths, and Polestar lift boarding, departure and missed-landings.
  - Added **Follow ground paths while flying**, disabled by default. On supported Retail routes, self-flight can bypass ground directions when the planner approves flight connectivity, landing restores walking guidance. Required stops remain intact.
  - Walking instructions now name the destination when known, with quest or objective context underneath. Named lifts, stairs, passages and transport approaches retain their specific instructions.
  - Improved consistency of walking labels across TomTom, plaques and queue details, including consecutive hand-ins at the same identified NPC.

- **Travel actions and transport**
  - Added distinct boat, airship and zeppelin icons across supported route planners, guides and world markers.
  - Improved travel-button icons for items, spells and Hearthstones, including Polestar's Hearthstone.
  - Travel buttons hide during combat to prevent use of an action from an earlier route and return with the current action afterward.
  - Switching destinations during a travel spell cast allows the cast to finish before deferred planning resumes.
  - Farstrider connecting flights identify the departure flight master and the final landing. Boat, zeppelin and Deeprun Tram legs advance at the receiving dock. Dungeon and raid exits advance when you leave the instance.
  - Farstrider routes update when its travel data changes, including newly discovered Forever flight paths.
  - Routes to waypoints inside dungeons and raids can use Farstrider's verified entrance when Blizzard's entrance is unavailable.
  - Polestar points toward the receiving dock once a ride is underway. Queue details show the estimated time remaining when available.
  - Mapzeroth quest-follow requests reuse equivalent active routes, and corpse-trip resumption respects AWP routing without interfering with native previews.

### Flight Map Assist (Retail and Forever)

- Extended the Taxi List, route marker, hover highlights and optional automatic flight selection to WoW Forever.
- InFlight timing works on both clients. On Forever, the Taxi List can also use DaylightUI's recorded or bundled times, then Farstrider or Ellesmere UI estimates.
- Reachable destinations show their current fare in the Taxi List and tooltip.
- Automatic flight selection rechecks the route and departure flight master before boarding, including when the route changes as the flight map opens. A connecting ticket is selected when the flight map confirms the planned stops.
- Improved tooltip and hover-marker updates when the destination beneath the cursor changes.

### Quest, Map and Waypoint Improvements

- **Quest support and Questie (WoW Forever)**
  - Improved ordinary quest destinations with shared action information, objective progress and quest context across the arrow, overlay, plaque and queue.
  - Optional QuestieDB data can enrich identified quests even when Questie is not running or the waypoint came from another source. Missing data retains normal Blizzard behavior.
  - Questie pins and tracker waypoints retain the correct quest and objective while preserving explicitly selected coordinates. Ready quest data can also fill missing destinations for existing automatic quest following.
  - Added **Route with AzerothWaypoint** to DaylightUI's quest tracker and journal menus without changing watched quests.

- **Map waypoints and queues**
  - Added export of all saved manual waypoints or the open queue as copyable TomTom commands.
  - Improved map clicks near zone boundaries, including Forever QuestieRouter clicks, so destinations use the outdoor zone beneath the cursor when identifiable.
  - Improved waypoint placement when map information becomes available late and preserved quest icons and NPC context on final walking approaches.
  - Switching between guides and manual waypoints now consistently honors the latest selection, even during route calculation or TomTom pin updates.
  - Clearing a manual route after the guide has advanced now resumes the latest guide step through the selected planner.
  - Original Ctrl-click map pins remain visible when a route starts with a Hearthstone or another travel action, removing the pin clears its manual route.
  - Improved Forever Shift- and Alt-click handling with Zygor, Polestar and QuestieRouter, preventing duplicate or leftover waypoints.
  - TomTom's **Remove all waypoints** now cancels pending manual routes, including those cleared during combat.
  - Queue counts include collapsed sections, and empty queues display a properly spaced empty-state message. Wrapped queue names fit their rows.

- **Combat navigation**
  - Manual waypoints and current guide destinations can update during combat.
  - TomTom Direct, Farstrider, Mapzeroth and Dugi can plan during combat on both clients. Forever also supports combat planning with Zygor, QuestieRouter and Polestar. Retail Zygor displays direct guidance while waiting for its native planner.
  - AWP rechecks destinations after combat when travel options were restricted. Interrupted QuestieRouter terrain searches resume from the current position when needed.
  - Clearing or replacing a route during combat no longer allows an outdated planning result to restore it afterward.

- **Corpse waypoints**
  - Improved corpse recognition across all travel backends.
  - Corpse routes remain temporary, preserve saved manual queues and clear with TomTom's normal corpse waypoint removal.
  - Clearing a corpse waypoint while dead or ghosted clears the arrow, the interrupted guide or queue resumes on resurrection. New manual destinations remain available while ghosted.
  - When Blizzard tracks the corpse, its world marker points to the body while TomTom can follow a walking route.

### UI Integrations and Appearance

- **Automatic appearance selection**
  - AWP now automatically matches a supported UI addon when exactly one is ready. When several are available, a startup chooser offers each style and the original AWP appearance.
  - Supports DaylightUI, Ellesmere UI, ElvUI and GW2 UI, with DaylightUI limited to Forever. Only one provider styles AWP at a time.
  - Explicit choices are remembered. Select **General > UI Style > Automatic** to restore automatic selection.
  - If the selected UI addon is unavailable, AWP temporarily restores its original appearance and offers available alternatives without discarding saved preferences. Escape dismisses the chooser for that session.
  - Styling remains independent of routing and tracker hosting. Tracker Viewer Auto colors remain contextual, even when UI text matching is enabled, choose UI colors to use the UI style instead.

- **Tracker hosting**
  - Added Questie tracker hosting on Forever, placing enabled guide Viewers above quests in its shared scrolling area. Fixed empty-tracker sizing when Viewers detach.
  - Added GW2 UI tracker hosting on Retail and Forever, with independently collapsible guide sections above native quests.
  - Improved DaylightUI and Ellesmere UI custom tracker spacing, guide widths, action placement and shared scrolling behavior. DaylightUI's native tracker opacity and mouseover fade also apply to guide sections.
  - Ellesmere UI supports guide Viewers on both clients. Dedicated tracker hosting is available on Forever. AWP uses Blizzard docking on Retail and on Forever when the custom tracker is off. AWP still selects Kaliel's Tracker first when available.
  - Supported dedicated trackers avoid experimental Blizzard docking. The warning still applies when ElvUI or Ellesmere UI uses Blizzard's tracker.

- **DaylightUI (WoW Forever)**
  - Added DaylightUI styling for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.
  - Independent appearance settings for guide Viewers, action panels, plaques, navigation labels and AWP windows.
  - Headers and panels use DaylightUI's full appearance, with independent border-width and background-opacity overrides for plaques and windows.
  - AWP's DaylightUI settings are shared between both settings windows.
  - DaylightUI's minimap drawer stays open while AWP menus are in use and resumes its normal timeout afterward.

- **Ellesmere UI (Retail and Forever)**
  - Added Ellesmere UI styling for the EUI, Blizzard, Classic and Forever looks for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.
  - Added independent styling controls for guide Viewers, action panels, navigation labels, plaques and AWP windows, with shared settings in Ellesmere UI's AzerothWaypoint section.
  - Added live search across the Ellesmere UI AzerothWaypoint settings pages, including setting descriptions, Clear Search and empty-result feedback. Search retains focus while results update.
  - AWP's Ellesmere UI settings are shared between both settings windows.
  - Requires Blizzard Skins+ and its AzerothWaypoint addon skin. Preset changes follow Ellesmere UI's normal reload requirements.

- **ElvUI (Retail and Forever)**
  - Added ElvUI styling for guide Viewers, action panels, plaques, navigation labels, travel controls and AWP windows.
  - Uses ElvUI's native fonts, media, controls and settings-widget styling, with improved sidebar buttons, sliders and close controls.
  - AWP and ElvUI settings share appearance preferences for related ElvUI settings. ElvUI also provides shortcuts to AWP options, queue and help.

- **GW2 UI (Retail and Forever)**
  - Added GW2 UI styling with shared config in AWP settings and GW2 UI's AzerothWaypoint section.
  - When the GW2 UI map skin is active, Waypoint Queues opens beside the map when space allows and keeps the quest pane accessible.
  - Appearance and tracker updates preserve unchanged layouts and apply deferred changes after combat.

### Arrow and Pinpoint Customization

- Added standalone **Minimal, Forever, Blizzard, Classic, Clean and Modern** plaques on Retail and Forever.
- Forever uses a bronze frame, Blizzard a silver frame, Classic the traditional dialog border, Minimal a compact dark panel, Clean a rounded dark panel, and Modern a warm rounded design with bevel and shadow.
- Renamed the previous Modern plaque to **Future**, preserving its artwork and saved selection. The original Default plaque is now **Fantasy**.
- Added independent background and border opacity for all six new standalone styles. Minimal, Clean and Modern also support 1–8 pixel border thickness with automatic text spacing.
- Plaque adjustments are remembered per style.

### Settings, Profiles and Help

- **Settings profiles and sharing**
  - Added a Profiles page with shared account defaults and optional per-character profile selection. Existing settings become the Default profile.
  - Create, duplicate, rename and back up profiles, or export a copyable settings string for sharing across Retail and Forever.
  - Imports preview changes and unavailable integrations before saving a new profile or explicitly replacing an existing one.
  - Profiles include AWP appearance, preferences and frame positions. Queues, active navigation, guide progress and other addons' settings are not included. Queue's can be exported in AWP's Queue window.
  - In-game Help links jump directly to related pages and sections. On WoW Forever, you can follow them with a controller.

- **Settings usability**
  - Added individual Reset controls for AWP settings on both clients, with or without appearance matching. Reset icons appear only when values differ from their defaults and show the default in a tooltip.
  - Improved slider spacing, editable values, labels and NEW/UPDATED badges, including disabled settings and narrow layouts.
  - Fixed settings refreshes interrupting dropdown clicks, slider drags or color editing.
  - Updated in-game Help for guide controls, routing, UI Style, provider-specific commands and live plaque previews.

### Performance, Stability and Diagnostics

- Reduced unnecessary guide progress scans, route searches, layout rebuilds and appearance refreshes when information has not changed.
- Improved shared route and guide handling to prevent outdated results, empty guide queues, stale helper actions and inactive guide updates from interfering with current navigation.
- Improved startup handling for optional addons, late tracker initialization and appearance selection.
- Deferred settings search and release-badge indexing, along with certain diagnostic setup, until first use.
- Expanded `/awp mem` with startup file-group and initialization timings, and improved `/awp churn` cancellation and routing statistics.
- Improved saved-settings validation, removing retired or unrecognized fields while preserving recognized queues, guide identities, positions and disabled-integration preferences.

## 4.2.0
- **WoW Forever support**
  - Added WoW Forever to the same addon package as Retail, with shared SavedVariables names and capability-based feature checks.
  - Added client-flavor detection that uses the bounded Forever interface range instead of project IDs.
  - Updated quest-watch handling to the current `C_QuestLog.GetQuestWatchType` contract and removed the obsolete Mapzeroth `LEARNED_SPELL_IN_TAB` listener.

- **Support and diagnostics**
  - Added client flavor and Forever integration availability to `/awp status`, updated integration cards, and documented both installation paths and the client support matrix.
  - Generalized the experimental Blizzard Tracker Viewer warning to the modern shared Objective Tracker and World Map taint boundary on both supported clients.

- **Options and help**
  - Updated and added search tags for options inside addon settings that were lacking or missing tags.

## 4.1.4
- **TomTom 4.4 compatibility**
  - Updated AWP's carrier and queue waypoints to use TomTom 4.4's new `minimap`, `world`, and zero clear-distance options, removing obsolete waypoint fields.
  - Arrow settings, theme, and target observation now use TomTom's public callbacks. Target changes retain AWP's next-frame skin refresh, while duplicate refresh requests are combined without changing arrival/navigation state tracking.
  - `/awp repair` now restores TomTom's clear distance through `profile.persistence.cleardistance`.

## 4.1.3
- **Mapzeroth 2.x compatibility**
  - Updated the existing routing backend for Mapzeroth 2.x
  - Added complete Mapzeroth 2.x `equip` route support through equip, confirm, use, and restore transaction.
  - AWP restores prior main-hand and offhand equipment only when its own teleport item is still equipped, defers restoration through combat, and never overwrites a later manual gear change.
  - Route validation and same-target replanning remain held through the equip/use sequence so an item's equip cooldown cannot discard the selected route before use.

- **InFlight integration updates**
  - InFlight timing now uses the current combined `SpeedFactor` API, including Frequent Flier exactly once.

## 4.1.2
- **Native Tracker Viewer support status**
  - Blizzard native docking remains available at order 2, but is now explicitly experimental because WoW 12.1's shared Objective Tracker and World Map execution can retain AWP taint and later report protected-action or secret-value errors.
  - Native docking may stop working entirely after a future WoW patch and may be removed from AWP in favor of Kaliel's Tracker-only docking. Kaliel's Tracker is the recommended tracker viewer and is selected automatically whenever it is installed and loaded.
  - Tracker Viewer settings, help, and `/awp status` now report the active tracker viewer and its support status.
  - Added a startup warning when Tracker Viewer attaches to Blizzard's native tracker. **Okay, remind me later** repeats it next login/reload, **Don't remind me again** disables it account-wide, and the Tracker Viewer settings can restore it.

- **Blizzard quest tracker taint cleanup and mitigation**
  - Removed the Scenario aura/cooldown replacement shims completely. AWP no longer replaces `ShouldShowMawBuffs` or `ScenarioSpellButtonMixin.UpdateCooldown`.
  - Retained the two narrow risk reductions that tested cleanly: AWP stays at order 2 without assigning Blizzard's `hasDisplayPriority` field, and guide refreshes no longer force a redundant synchronous full-tracker update.
  - Retained the Blizzard-only combat proxy for tracked Quest and Campaign Quest headers. It reports that the action is unavailable in combat and leaves Blizzard's normal click behavior untouched outside combat.

- **Known Blizzard native quest tracker limitation**
  - Clicking a native tracked quest out of combat can still transfer AWP taint into reusable `WorldMapFrame.mapID` and `mapArtID` state. A later map open during combat may report `SetPassThroughButtons` or `SetPropagateMouseClicks` even though the keybind for world map still opens the map.
  - The combat proxy mitigates the tracker-click path only while combat-locked, it does not make Blizzard native docking taint-free. No map-pin, quest-handler, World Map, or Blizzard container functions are patched.

## 4.1.1
- **Kaliel's Tracker header styling**
  - Added five independent, opt-in settings to match Kaliel's header texture, background color, font, title/collapse-icon color, and AWP header-button color. Every setting defaults off and restores AWP's original appearance when disabled.

- **Mapzeroth and Farstrider routing performance**
  - Cooldown events no longer run backend capability scans or route planning during combat. Repeated combat events are combined into one validation after combat ends.
  - Out-of-combat cooldown bursts are combined into one fixed validation window, while inventory, toy, spellbook, and hearthstone changes remain responsive.
  - Accepted routes now retain numeric travel-action dependencies so selected spells and items can be checked separately from full route discovery.
  - Failed or inaccessible backend state scans no longer fall through into unnecessary replans.
  - `/awp churn` now reports per-backend validation, coalescing, combat deferral, state-change, failure, stale-work, and dependency-check counts.

- **Objective tracker freeze in scenario content**
  - Fixed Blizzard's objective tracker locking up while the Tracker Viewer is docked into it. In delves, vaults, incursions and other scenario content, Blizzard's scenario tracker reads aura and spell-cooldown data that the 12.1 client withholds from addon-influenced code. When that read failed it aborted the tracker's module layout partway, so quests, world quests, campaign and achievement blocks all stopped updating.
  - Tracker Viewer now wraps the two affected Blizzard entry points for exactly as long as it is docked, falling back to a safe result only when the original call actually fails, and restores Blizzard's originals the moment the viewer is disabled. Behavior is unchanged whenever the original call succeeds.

- **Performance fixes**
  - Guide step updates no longer force a second full objective tracker layout on every goal-progress tick.

## 4.1.0d
- **Kaliel's Tracker compatibility**
  - Fixed a Kaliel's Tracker 8.7.x error when Tracker Viewer attached and the tracker attempted to collapse its header before the expected header icon existed.
  - Tracker Viewer now creates the Kaliel-compatible header structure before applying Kaliel's header behavior, preserving its styling and click-to-collapse interaction without writing into Kaliel's private module settings.
  - Tracker Viewer now waits for Kaliel's deferred initialization to finish before attaching, including late-load and reload handling.

## 4.1.0c
- **Patch 12.1 Compatibility**
  - Bumped TOC to patch 12.1.0.
  - Blizzard moved `GetNextWaypointForMap` from `C_SuperTrack` to `C_Navigation` in 12.1. AWP now calls it from its new location.
  - That call sits on the 3D world overlay's route validation path, which runs 20 times per second while a waypoint is tracked. On 12.1 it raised a silent Lua error on every pass, which could stop the 3D overlay from drawing and raise CPU use for as long as a waypoint was active.

## 4.1.0b
- **Blizzard Quest POI Routing**
  - Fixed supertracked Blizzard quest POIs that could jump from the clicked active quest destination back to a quest-offer or quest-giver location after opening the map or refreshing quest-log data.
  - Active supertracked and tracked quest refreshes now resolve through active quest/task destination data. Actual quest-offer pins still use quest-offer resolution.

## 4.1.0a
- **TOC BUMP**
  - Bumped TOC to patch 12.0.7

## 4.1.0
- **Zygor Tracker Viewer**
  - Added a new Tracker Viewer, an optional Zygor guide display that docks the current guide cleanly into the objective tracker instead of requiring Zygor's full-size native viewer.
  - Tracker Viewer supports both Blizzard's Objective Tracker and Kaliel's Tracker.
  - The Zygor tracker header shows the guide title, previous/next step buttons, guide switching, Zygor menu/settings access, and square, rounded, or hidden progress bar styles.
  - Added contextual Tracker Viewer text colors for accept, turn-in, complete, travel, kill, talk, use, and tip rows, plus an option to force all tracker step text to a selected color.
  - Long Zygor tip blocks collapse by section in Tracker Viewer when a single step contains many tips, with hover tooltips for collapsed rows so large steps, such as raid-mechanic instructions, do not overflow the tracker.
  - Active Zygor sticky steps display as separate grouped tracker blocks above the current guide step in Tracker Viewer.
  - Confirm rows such as `Click Here to Continue` can be clicked to continue to the next Zygor step in Tracker Viewer mode.
  - When no Zygor guide is loaded, Tracker Viewer shows a message that opens Zygor's guide picker.

- **Zygor native viewer controls**
  - Added `Hide Zygor's Native Frame` as a Zygor option, so users can visually hide Zygor's full-size viewer.
  - Native Zygor viewer hiding cloaks and moves the viewer off screen while keeping Zygor's guide engine, active guide state, waypoints, guide picker, and settings available.
  - Added open-guide switching, current-guide closing, guide picker, Zygor guide menu, and Zygor settings actions for users who keep Zygor's native viewer hidden.
  - Added macro-friendly `/awp zygor` guide controls for next, previous, skip, guide picker, guide loading by title, menu, settings, open-guide list, guide switching, and guide closing.
  - Added `/awp zygor reset` to recover a lost or glitched native Zygor viewer. It unhides the viewer and resets Zygor's own window back to its default position. This is intended as a recovery option if the native viewer ever becomes inaccessible.
  - Added optional local chat-frame step display for the current Zygor step on step change, including step percentage, contextual or selected text colors, and sticky step summaries.
  - Added `/awp zygor output` to show the current Zygor step in your own chat frame with step percentage, contextual or selected text colors, and sticky step summaries.

- **Native minimap button**
  - Added an AzerothWaypoint minimap button.
  - Left-click opens the AWP quick menu, right-click opens AWP settings, dragging supports minimap-edge snapping near the minimap and free-floating placement when pulled away.
  - Minimap button position and visibility can be controlled with `/awp minimap show|hide|toggle|reset|status`.
  - Added addon compartment support with the same quick menu, tooltip, and settings access so users can still reach the same AWP menu when the minimap button is hidden.
  - The minimap quick menu includes Tracker Viewer toggle, Zygor native viewer toggle, Zygor guide controls, Open AWP Settings, Open Help, Open Queue, reset position, and hide button actions.

- **Flight Map Assist**
  - Added Flight Map Assist, which can highlight the intended flight path destination when the active AWP route includes a matched taxi leg.
  - Added an optional AWP taxi list attached to the flight map, with route destination, favorites, recent flights, current-zone flights, search, and reachable destinations grouped by zone.
  - The taxi list can auto-attach to the side with available screen space, update its side when the flight map is moved, center against the visible map area, and resize based on content.
  - Taxi list text-size option for adjusting font readability in the list of destinations.
  - Taxi list rows can take reachable flights, toggle favorites, and pulse the matching map node on hover.
  - When InFlight is installed and has matching timing data, the AWP taxi list can show exact or estimated flight times without importing or copying InFlight's database.
  - Zygor / LibRover taxi legs carry exact Blizzard taxi node metadata for precise flight map matching.
  - Mapzeroth `flightpath` legs now normalize to AWP taxi route legs, allowing strict visible coordinate/name matching where available.
  - Added opt-in `Auto Take Flight Paths` modes for exact matches or strong matches. This is disabled by default, and holding `Alt` suppresses it for the current flight-map interaction.
  - Added `/awp flightassist marker on|off|toggle|status`, `/awp flightassist auto disabled|exact|strong|status`, and `/awp flightassist catalog on|off|toggle|reset|status`.

- **Queue panel access**
  - `/awp queue`, `/awp queue list`, and the minimap button's Open Queue action now force the quest-log side panel open for that interaction so the AWP queue tab is visible even when the user's normal world-map quest log panel is hidden.
  - The forced queue-open path does not change saved user map or quest-log settings. It behaves like an explicit quest-log open only for the requested queue display action.

- **Objective tracker diagnostics**
  - Added objective tracker visibility diagnostics that prefer Kaliel's Tracker when present and fall back to Blizzard's ObjectiveTrackerFrame.
  - `/awp status` now reports the objective tracker viewer, hard-hidden state, opacity state, Tracker Viewer state, Zygor native viewer state, local chat-frame step-display state, Flight Map Assist and Taxi List state, and minimap button state.
  - AWP now warns after login or reload when Tracker Viewer is enabled but the active objective tracker is hard-hidden, or when it appears transparent due to tracker opacity or mouseover behavior.

- **Options and help**
  - Added Zygor options for Enable Tracker Viewer, Hide Zygor's Native Frame, Tracker Viewer Progress Bar, Tracker Viewer Text, Show Step in Chat Frame on Step Change, Chat-Frame Step Text, and Chat-Frame Sticky Summary.
  - Added General > Routing options for Show Flight Map Route Marker, Auto Take Flight Paths, Show Flight Map Taxi List, Flight Map Taxi List Side, and Flight Map Taxi List Text Size.
  - Added General > Interface > Show Minimap Button.
  - Added a bottom-tab Integrations page in AWP options and a matching Help page that explain supported addons, route backends, Blizzard sources, and what AWP uses each for.
  - Updated option previews and help media for Tracker Viewer, tracker progress bar styles, tracker text colors, and the minimap button.
  - Reorganized in-game help to give Zygor Integration its own page and added a dedicated Zygor Tracker Viewer page.
  - Added minimap button documentation to the Options and Customization help page.
  - Updated command help for `/awp trackerviewer`, `/awp zygorviewer`, `/awp zygor`, and `/awp minimap`.
  - In-game help page text is now selectable. Drag-select any command or text and press Ctrl+C to copy it.

- **Text rendering fixes**
  - Escaped literal pipe characters in help text so command examples such as `on|off|toggle` display correctly instead of being interpreted as WoW markup.
  - Escaped literal pipe characters in chat diagnostics while preserving valid WoW color, atlas, texture, and hyperlink escapes.
  - Tracker Viewer rows now strip Zygor inline color markup before applying AWP tracker colors, preventing stale Zygor styling from leaking into docked step rows.

- **General Fixes**
  - Closing all Zygor guide tabs now invalidates AWP's guide route state so the last guide waypoint is cleared instead of lingering after Zygor has no active guide.
  - `/awp zygor output` labels the active step with a "Current step:" header and uses a clear indent hierarchy, so the active step's objectives don't blend into the sticky block displayed above them.
  - Throttled the surrogate navigation point chat notice to once every 30 seconds while preserving the existing once-per-waypoint guard.
  - Removed the duplicate AWP prefix from the surrogate navigation point notice.

- **Developer reference material**
  - Added RestedXP reference documentation and template files for future guide-provider work.
  - Added Dugi folder for future guide-provider work.

## 4.0.1b
- **Native overlay long-distance routing**
  - Improved surrogate navigation point selection for far-away world overlay targets by projecting through the real world map, trying target/player map lineage candidates, validating round trips, and logging clearer failure reasons.
  - Avoided replacing the real target with a surrogate when Blizzard's native navigation can already resolve the target map directly.
  - Cleared unavailable surrogate hosts instead of falling back to an unroutable original target, preventing repeated native-navigation retries and hidden overlay churn on unsupported long-distance routes.
  - Added a short settle window after setting the native navigation host so transient missing-waypoint or frame-destroyed events do not immediately mark a fresh route probe as failed.
  - Added a one-time in-game notice when AWP uses an intermediate navigation point because Blizzard may not reliably supertrack the requested target at the current distance.

- **Manual route cancellation**
  - Pending manual routes with planned legs can now present through TomTom before the strict route transaction is fully committed.
  - Removing TomTom's active waypoint while a strict manual route is still pending now cancels the pending manual queue transaction cleanly instead of treating it like a committed manual authority.
  - Manual arrival checks now run only for committed manual authority routes, avoiding arrival cleanup against pending transactions.

- **Adopted Blizzard waypoint stability**
  - Blizzard supertrack-clear suppression now applies to every adopted user waypoint publish, not only manual ask-mode clicks, so AWP-adopted waypoints are less likely to be cleared immediately after adoption.

## 4.0.1a
- **SilverDragon waypoint adoption taint fix**
  - Removed the SilverDragon-specific deferred TomTom adoption path. SilverDragon waypoints now adopt synchronously through the same `RouteExternalTomTomWaypoint` path other external sources already use.

- **Special travel button combat safety**
  - Disarm requests that arrive during combat lockdown are now queued onto `PLAYER_REGEN_ENABLED` via a new `pendingSpecialActionClear` flag, mirroring the existing `pendingSpecialAction` re-apply, instead of partially clearing protected attributes mid-combat.
  - Centralized the out-of-combat secure-button reset into `ParkSecureActionButton` — clear state driver, hide, clear points, reparent to `UIParent`, recenter — so every cleanup site takes the same safe sequence.
  - `ShowSecureActionVisuals` now defers the whole presentation update during combat lockdown rather than running `HideSpecialActionVisuals` partway through.

## 4.0.1
- **HandyNotes integration**
  - Added HandyNotes — including plugins such as MapNotes and HandyNotes_TheWarWithin — as a recognized transient external waypoint source, adopted from both `C_Map.SetUserWaypoint` and `TomTom:AddWaypoint` calls.
  - Added a generic HandyNotes icon spec used for adopted HandyNotes waypoints.
  - MapNotes pin clicks now reverse-map the HandyNotes plugin iterator's icon path back to one of the existing AWP icons (portal, travel, inn, dungeon, delve, profession trainer, vendor, mailbox, banker, auctioneer, barber, transmog, stable master) so the overlay reflects the kind of pin that was clicked.
  - Snapshotted the open tooltip's first line at right-click time so the "Set map waypoint" option in HandyNotes plugins preserves the node label even though `C_Map.SetUserWaypoint` itself accepts no title. Captured text is cleaned of inline icon textures, atlas escapes, and hyperlink wrappers before use.
  - Plugin OnClick hooks are installed at login and on every subsequent `RegisterPluginDB`, so HandyNotes plugins that load after AWP are still covered.
  - Per-source icon resolver framework: `RegisterExternalWaypointSource` accepts an optional `resolveIconKey(mapID, x, y)` callback, and `NS.ResolveExternalWaypointIconKey` threads the result through meta, authority record (and persistence), queue items, and presentation snapshot — including both content signatures — so per-call icon overrides cache-bust correctly.
  - `/awp waytype` now also prints `sourceAddonIconKey=` so the resolved icon hint can be inspected.

- **Routing fixes**
  - Fallback route outcomes are no longer treated as failures even for strict route records, so the fallback completes instead of rolling back the pending manual queue transaction.

- **WhoWhere search adoption**
  - Zygor WhoWhere search results are now adopted as transient manual routes via `RequestManualRoute` instead of only being tagged, so the search result's title flows through to the overlay. A per-adoption serial guards against stale results when the search changes mid-frame.

- **Help frame**
  - Replaced the static page X / N indicator with a clickable dropdown that lists every help page by name. The dropdown closes when the help frame is hidden.

## 4.0.0d
- **TomTom combat visibility**
  - Replaced the secure-parent host approach with a root-frame alpha cloak so TomTom's full crazy arrow stack (textures and text) hides together without calling protected hide/show paths.
  - Disabled mouse input on the cloaked arrow, skipping the call when the arrow is protected during combat lockdown to avoid blocked-action errors.
  - Restored the arrow through TomTom's own `ShowHideCrazyArrow()` path after combat ends.
  - Kept `[combat] hide, show` secure visibility scoped to the special travel button only.
  - Fixed Hide During Combat's disabled state so it no longer creates or briefly reparents TomTom's arrow into the secure combat visibility host.

- **TomTom arrow-skin protected-call safety**
  - Only resizes TomTom's root arrow frame when dimensions actually change.
  - Skips root-size writes only when in combat lockdown AND the arrow frame is protected, so out-of-combat resizes always proceed.

- **External waypoint adoption**
  - Deferred SilverDragon TomTom waypoint adoption to the next frame.
  - Deduped matching Blizzard user-waypoint publishes from the same secure click.

## 4.0.0c
- **Routing fixes**
  - Restricted third-party POIButton supertrack calls to the addon adoption controls instead of treating them as native Blizzard POI clicks.
  - Fixed task-zone and world-quest-style supertracked POIs being cleared as missing when they are valid map tasks but not normal quest-log entries.
  - Added task-zone and world-quest-style cleanup for explicit completion, full progress, and expiry signals.
  - Fixed RareScanner popup waypoint clicks being adopted more than once from a single click by treating the mouse-down publish as a transient duplicate while preserving normal clear and removal behavior.
  - Fixed registered external waypoint sources that publish both TomTom and Blizzard user-waypoint signals in one action, such as SilverDragon, from creating duplicate AWP route adoptions.
  - Preserved named TomTom waypoint titles when a matching nameless Blizzard user-waypoint signal follows in the same external-addon publish burst.
  - Fixed arrival auto-clear for transient external TomTom waypoint routes by validating active transient queues as well as persistent manual queues.

## 4.0.0b
- **Routing and combat visibility**
  - Added Hide During Combat with options for Disabled, TomTom + Travel Button, World Overlay, and Both.
  - TomTom combat hiding uses a secure visibility wrapper so the TomTom arrow and special travel button can be hidden during combat without protected-frame errors.
  - Added player control lost/gained route refresh handling so taxi and flightpath start/end events replan the active route and recompute the TomTom carrier.
  - Added separate Quick-Start Popup and What's New Popup settings, each with account-wide, per-character, and disabled modes. Quick-start defaults to per-character, What's New defaults to account-wide.

- **Compatibility fixes**
  - Added a WorldQuestTab click fallback for bonus objectives and other non-world-quest entries that have valid quest coordinates but do not emit Blizzard waypoint or supertrack signals.
  - Added transparency, transparent, alpha, and visibility tags to the opacity options so searching transparency will find the opacity controls.
  - Prevented transient external waypoint sources such as RareScanner and SilverDragon from opening the manual queue placement prompt.
  - Renamed addon waypoint adoption list internals and wording to Allowlist/Blocklist.
  - Fixed update detection for lettered hotfix versions such as 4.0.0a to 4.0.0b.

## 4.0.0a

- **Compatibility fixes**
  - Fixed the native world overlay failing to load when Zygor Guides Viewer is disabled or unavailable.
  - Removed an accidental hard dependency on Zygor guide-resolver helpers from the shared world overlay presentation layer.
  - Added safe fallback helpers for overlay text normalization, coordinate subtext, guide-goal visibility, quest IDs, goal coordinates, and goal actions.
  - Guarded Zygor canonical-goal handling so APR, WoWPro, manual routing, queues, and non-Zygor routing backends can initialize normally without Zygor.

## 4.0.0

- **AzerothWaypoint rename and v4 reset**
  - AzerothWaypoint replaces ZygorWaypoint across the addon TOC, namespace, media paths, help text, settings text, chat output, and `/awp` command surface.
  - Legacy v1/v2/v3 SavedVariables migration/repair paths were removed. `ApplyDBDefaults` now fills and normalizes the new database shape instead of carrying old upgrade logic.
  - Startup detects an old `ZygorWaypoint` addon still loaded/installed and warns about the conflict. `StartZygorWaypointConflictReminders` repeats a reminder until the old addon is disabled/removed.
  - TomTom is the only required dependency. Zygor Guides Viewer, APR, WoWPro, Mapzeroth, FarstriderLib, FarstriderLibData, and WorldQuestTab are optional integrations.

- **Startup prompts and first-run guidance**
  - Added a Zygor arrow conflict prompt: when Zygor's own Waypoint Arrow is enabled, AWP offers a one-click "Turn Off Zygor Arrow" action or a decline option.
  - The Zygor arrow prompt is delayed at startup so it does not collide with other startup popups.

- **Guide provider system**
  - Replaced the old Zygor-only guide path with a guide provider dispatcher.
  - Added built-in providers for:
    - Zygor Guides Viewer.
    - Azeroth Pilot Reloaded.
    - WoWPro.
  - Providers register label, icon, tint, size, visibility, extraction, activation token, hooks, and debug behavior through the provider API.
  - Guide provider state is tracked separately per provider, with active-provider persistence and passive guide queue projection.
  - Explicit guide activation can switch the active guide provider while manual/transient route authority remains higher priority.
  - Guide queues can exist for providers that are visible but not currently controlling the active route.
  - Provider and presentation files are loaded from the TOC, but provider-specific code exits early when the source addon is not loaded/enabled.

- **Zygor integration**
  - Preserved Zygor parity including:
    - Zygor guide resolver.
    - Canonical target extraction.
    - LibRover-backed routing backend.
    - Zygor POI takeover.
    - Compact viewer chrome.
    - Starlight and Stealth arrow themes.
  - Moved Zygor POI support out of `bridge/takeovers/tomtom_bridge_zygor_poi_takeover.lua` into `integrations/guides/zygor/zygor_poi.lua`.
  - Zygor provider code now participates in the same provider arbitration system as APR and WoWPro.
  - Zygor guide presentation continues to use the existing resolver, facts, live context, presentation context, snapshots, cases, scans, and resolution modules.

- **APR integration**
  - Added APR provider support under `integrations/guides/apr/`.
  - Extracts active step, route coordinates, title, visibility, activation token, and guide queue projection.
  - APR coordinates are treated as APR world-space coordinates, not 0-100 map percentages.
  - Added `apr_presentation.lua` for actionable APR overlay titles:
    - `Accept 'Quest Name'`
    - `Turn in 'Quest Name'`
    - exact objective text for progress steps when available.
  - Multi-quest pickup/turn-in steps select one actionable quest title at a time instead of cramming multiple quest names into one title.
  - APR helper text uses `ExtraLineText`, `ExtraLineText2`, and APR text/locale resolution helpers.
  - Quest-backed APR steps set quest semantics and quest icon hints only when a real quest ID is found.
  - Added APR debug output for action key, quest IDs, primary quest ID, title source, subtext source, final title, final subtext, and coordinates.
  - Added `integrations/guides/apr/APR-Route-Syntax.md` as local implementation reference material.

- **WoWPro integration**
  - Added WoWPro provider support under `integrations/guides/wowpro/`.
  - Extracts active step index, guide ID, map ID, coordinate strings, visibility, and queue projection.
  - WoWPro coordinates are parsed as 0-100 percentages and converted to AWP's 0-1 coordinate format.
  - Multi-coordinate WoWPro steps choose the final destination target used by WoWPro's own routing logic.
  - Added `wowpro_presentation.lua` for actionable WoWPro overlay titles:
    - accept steps.
    - turn-in steps.
    - completion/progress steps.
    - note/instruction steps.
    - travel, use, and loot actions.
  - Completion steps can use the WoWPro note as title while objective progress becomes subtext, such as `1/6 Blackrock Worg slain`.
  - Quest progress subtext prefers WoWPro objective data and falls back to shared Blizzard quest helpers.
  - WoWPro TomTom and `C_Map.SetUserWaypoint` signals are handled as guide provider input, not generic manual queue adoption.
  - Added WoWPro debug output for action, raw step, note, QO data, quest IDs, primary quest ID, title/subtext sources, final title, and final subtext.
  - Added `integrations/guides/wowpro/WoWPro-Syntax.md` as local implementation reference material.

- **Routing backends**
  - Routing is now planned by selectable backends instead of being tied directly to one guide addon.
  - Added four routing backends:
    - TomTom Direct: always-available single-leg fallback.
    - Farstrider: FarstriderLib/FarstriderLibData routing with portals, boats, zeppelins, items, spells, and availability invalidation.
    - Mapzeroth: Mapzeroth graph routing with travel nodes and instance entrance support.
    - Zygor: LibRover-backed routing for Zygor users.
    - TomTom Direct: always-available single-leg fallback. PURE TomTom, no pathfinding.
  - First-run backend priority is Zygor > Farstrider > Mapzeroth > TomTom Direct.
  - Invalid or unavailable backend selections fall back to Direct.
  - The backend dropdown exposes backend availability and disabled/missing states.
  - Route signatures include guide provider/source details so identical coordinates from different providers do not merge into the wrong authority state.
  - Added backend-specific fallback handling for missing planners, no-path results, empty plans, timeout fallbacks, and direct fallback legs.

- **Routing engine rewrite**
  - Replaced the old monolithic bridge sync model with modular `bridge/routing/` files.
  - Added explicit routing layers:
    - Authority: current manual/guide ownership and persisted manual route state.
    - Identity: normalized metadata for manual routes, map pins, quests, area POIs, vignettes, taxis, dig sites, housing plots, Zygor POIs, and external callers.
    - Backend: pluggable route planning.
    - Carrier: TomTom Arrow synchronization.
    - Presentation: shared title, subtext, icon hint, semantic kind, and route leg display data.
  - Persistent active-route source now survives reload/login when possible.
  - Route environment tracking captures zone, real zone, subzone, minimap zone, indoor state, and route gate matching.
  - The v3 TickUpdate heartbeat is no longer the primary route driver, v4 routing reacts through explicit evaluator and invalidation paths. Cleaner and more efficient.
  - Improved TomTom carrier synchronization, external clear detection, route invalidation, and guide visibility hooks.

- **Special travel actions**
  - Added route legs for items, spells, toys, hearthstones, and similar travel actions.
  - Added a secure special travel button that replaces the arrow when the current route leg requires a clickable action.
  - Added combat-safe secure attribute handling.
  - Added route replan suppression while a special action is being prepared or clicked.
  - Added Special Travel Button Scale in the TomTom Arrow options section.
  - Added special travel button preview metadata and help media.

- **Manual queues**
  - Added queue modules under `bridge/routing/queues/` for state, items, routing, policy, projection, and snapshots.
  - Added persistent manual queues with stable queue IDs, labels, active item index, item metadata, and route restoration.
  - Added destination queues for multi-destination manual-click flows.
  - Added route queues for single route-like entries.
  - Added transient queues for short-lived external sources such as SilverDragon, RareScanner, and gossip-style (such as guard directions) transient destinations.
  - Added guide-projected queues so active guide destinations appear in the queue panel even when another source controls the route.
  - Manual queues stay listed when guide routing is active.
  - Guide queues stay listed when a manual queue is active.
  - `StopUsingManualQueue` lets a queue stop controlling the active route without deleting that queue.
  - Queue follow-up advances to the next queued destination after clear/arrival.
  - Imported `/ttpaste` and similar multi-waypoint batches are always stored and routed as ordered AWP queues.

- **Queue UI**
  - Added a waypoint queue side tab on the world map.
  - Added queue list view, detail view, summary panel, scrollable rows, and queue sections.
  - Queue sections include transient queues, manual queues, and user guide queues.
  - Added queue activation, queue deactivation, queue clearing, destination activation, destination removal, final-destination focus, import support, and quest-log switching.
  - Added per-row delete icons
  - Added checkbox multi-select for queues and destinations.
  - Added bulk delete icons inside the panel/detail borders.
  - Added context menus for queue rows and destination rows.
  - Guide queues are read-only.
  - Added `/awp queue` commands for panel/open/show, list/ls, use, clear, remove/rm, move, import/paste/ttpaste, and help.

- **Manual click queue prompt**
  - Added Manual Click Queue Behavior with Create New Queue, Replace Active, Append, and Ask.
  - Default mode is `replace`.
  - Unknown/invalid saved mode values normalize to `create`.
  - Ask mode opens a prompt so each manual destination can be placed as a new queue, replacement, or appended to the existing queue.
  - Ask mode is integrated with user waypoint and map pin takeover flows.
  - Added help/preview/search metadata for the prompt and behavior values.

- **Blizzard, TomTom, and addon takeovers**
  - Expanded takeover coverage for:
    - User waypoints.
    - Quests and supertracked quests.
    - Area POIs.
    - Vignettes.
    - Taxi destinations.
    - Gossip POIs.
    - Dig sites.
    - Housing plots.
  - Added shared Blizzard takeover core handling for map pin changed/cleared behavior and adoption retries.
  - Added quest-backed manual metadata for quest ID, quest state, quest type, world quest type, source addon, semantic kind, and icon hints.
  - Improved presentation for available, incomplete, complete, repeatable, world quest, dungeon, raid, delve, racing, and travel targets.
  - Improved tracked, untracked, supertracked, removed, and turned-in quest cleanup behavior for both active routes and queue items.
  - Added unknown addon waypoint adoption controls with a toggle, allowlist, blocklist, recent caller list, and chat commands.

- **WorldQuestTab integration**
  - Added `integrations/worldquesttab_takeover.lua`.
  - WorldQuestTab quest pin clicks now route through the v4 routing pipeline.
  - Captures title, quest ID, map, coordinates, source addon, and quest context from WorldQuestTab where available.
  - Falls back to Blizzard quest APIs when WorldQuestTab data is not ready.

- **External waypoint source registry**
  - Added `integrations/external_waypoint_sources.lua`.
  - Added metadata descriptors for SilverDragon and RareScanner.
  - Centralized external source normalization, display names, transient behavior, stack/path matching, and icon keys.
  - Replaced scattered SilverDragon/RareScanner checks in routing, queues, presentation, and world overlay content with registry helpers.
  - Persisted source keys remain lowercase.

- **World overlay architecture**
  - Renamed the internal namespace to `NS.Internal.WorldOverlay`.
  - Split the former `world_overlay/native/` folder into:
    - `world_overlay/core/`
    - `world_overlay/assets/`
    - `world_overlay/pinpoint/`
    - `world_overlay/presentation/`
    - `world_overlay/runtime/`
  - Split API, config, state, icons, quest types, colors, content, frames, host, render, plaques, and plaque animation into focused modules.
  - Moved shared textures from `media/world-overlay/waypoint/` to `media/world-overlay/`.
  - Moved plaque textures into `media/world-overlay/plaques/`.

- **World overlay presentation**
  - Moved icon specs and quest type handling into `world_overlay/assets/`.
  - Moved color and content presentation into `world_overlay/presentation/`.
  - Fixed atlas/texture carryover by resetting texture coordinates before applying atlas icons in `world_overlay/presentation/content.lua`.
  - Added Gray as a neutral preset.
  - Waypoint footer text defaults to Gray, while Auto uses contextual icon/spec tint.
  - Removed the old None color option because it because it was identical to White which we already offered.
  - Color dropdown options are alphabetized and include Auto, Custom, Blue,  Cyan, Gold, Gray, Green, Pink, Purple, Red, Silver, and White.
  - Added shared Auto dropdown preview text explaining contextual target hints.
  - Added icon/tint support for gossip services, external sources, quest families, world quests, racing quests, dungeons, raids, delves, portals, taxis, inns, route legs, and travel actions.
  - Available quest POIs no longer show in-progress objective subtext before the quest is accepted.
  - Quest objective text refresh now uses shared quest helpers and cache invalidation.

- **Pinpoint, waypoint, and navigator**
  - Moved plaque assets into the plaque media folder.
  - Added help media for overlay base/fade, navigator, small navigator, pinpoint, pinpoint off, pinpoint plaque off, and all footer modes.
  - Improved display state cleanup around waypoint, pinpoint, navigator, arrival, and hidden transitions.

- **TomTom arrow skins**
  - Added a TomTom arrow skin framework system in `core/arrowskins.lua`.
  - Added AWP, AWP Bomber, AWP Modern, Alliance, and Horde skins.
  - Each new skin ships nav, arrival, and specular assets as appropriate.
  - Kept Starlight and Stealth Zygor mirror skins when Zygor is loaded.
  - Added skin preset support for single-image custom arrows, TomTom classic/modern layouts, and Zygor mirror/full sprite layouts.
  - Added per-skin options previews.
  - Fixed preview key collisions for skins with spaces/custom IDs.
  - Preserved the last selected custom skin when toggling Use Custom Arrow Skin off and on.

- **Options UI**
  - Replaced the old options panel with a custom options panel under `interface/options/`.
  - Added About, General, TomTom Arrow, World Overlay, Waypoint, Pinpoint, Navigator, and conditional Zygor sections.
  - Added option search, filters, release notes, preview pane, dropdown value previews, and reusable widgets.
  - Added image previews for option sections, arrow skins, Zygor compact/background modes, manual queue prompts, overlay enable/fade states, context display variants, waypoint/beacon/footer modes, pinpoint modes, plaque styles, navigator, and special travel button scale.
  - Added search metadata for settings/sub-options that were rendered in `canvas_sections.lua` but not discoverable from `Data.OPTIONS`.
  - Added Detected Addon Callers UI with allow/deny controls.
  - The options window remembers its on-screen position.
  - Added a new Zygor arrow conflict prompt.

- **Help, screenshots, and documentation**
  - Refreshed help pages for Overview, Arrow and Guide, World Overlay, Waypoint and Navigator, Pinpoint and Plaque, Customization, Commands, and What's New.
  - Added help screenshots for AWP arrow skins, Zygor arrow/guide modes, manual queue prompts, queue UI list/detail views, Blizzard POI and SilverDragon adoption, options panels, overlay base/fade states, context display variants, waypoint/beacon/footer modes, navigator, pinpoint modes, plaque styles, and special travel buttons.
  - Replaced old ZWP option media with AWP option and options-general media.

- **Commands and aliases**
  - Added `/awp backend direct|zygor|mapzeroth|farstrider`.
  - Added `/awp queue ...` with `panel`, `open`, `show`, `list`, `ls`, `use`, `clear`, `remove`, `rm`, `move`, `import`, `paste`, `ttpaste`, and `help`.
  - Added `/awp untrackclear` and `/awp untrackedclear`.
  - Added `/awp addontakeover`, `/awp unknownaddons`, and `/awp addonwaypoints`.
  - Added/expanded diagnostics:
    - `/awp routedump` / `/awp routecheck`
    - `/awp routeenv` / `/awp routenv` / `/awp envroute`
    - `/awp traveldiag` / `/awp tdiag`
    - `/awp churn`
    - `/awp churnmem` / `/awp churnphases`
    - `/awp resolvercases` / `/awp resolvercase`
    - `/awp stepdebug`
    - `/awp waytype`
    - `/awp plaque` / `/awp pinpoint`
  - Added/kept aliases:
    - `/awp options` / `/awp config`
    - `/awp manualclear` / `/awp autoclear`
    - `/awp trackroute` / `/awp trackedroute`
    - `/awp questclear` / `/awp superquestclear`
    - `/awp compact` / `/awp guidechrome` / `/awp guidehover`
    - `/awp help` / `/awp tour`
    - `/awp changelog` / `/awp whatsnew` / `/awp whatnew` / `/awp new`
  - Existing status, debug, diag, mem, skin, scale, routing, cleardistance, search, and repair commands continue under `/awp`.

- **Diagnostics**
  - Expanded `/awp waytype` for live overlay target inspection and preview targets.
  - Added source-aware waytype output for guide provider, quest hints, source addon, icon source, atlas/texture, tint, route leg, quest type, and quest status.
  - Expanded route diagnostics with active source, backend, selected backend, carrier source, carrier kind, route legs, route outcome, current special action, and route environment.
  - Expanded churn diagnostics with resolver hits/misses, manual metadata lookup, route plan accept/skip counts, backend invalidations, driver updates, world overlay updates, host sync, and optional phase memory.
  - Expanded guide diagnostics for Zygor, APR, and WoWPro provider-specific output.

- **Quest text and presentation helpers**
  - Added `core/quest_text.lua`.
  - Added shared quest helpers for:
    - quest titles.
    - exact indexed objective text.
    - first unfinished objective or ready-to-turn-in text.
  - Updated world overlay content to reuse shared quest helpers while preserving cache behavior.
  - Shared quest text helpers are now used by takeovers and guide presentation layers instead of duplicating Blizzard quest API calls.
  - Quest cache invalidation now reacts to quest accepted, removed, turned in, completed, progress, gossip, and quest log update flows.

- **Search and repair**
  - Preserved `/awp search` support for services, profession trainers, profession workshops, vendor fallback, repair fallback, and aliases but only functions when Zygor is installed and enabled.
  - Updated command/help text for the renamed addon and v4 routing backend behavior.
  - Kept `/awp repair` for current TomTom/Zygor external setting repair where relevant.
  - Removed old pre-v4 SavedVariables migration behavior from repair/default application.

- **Stability and polish**
  - Improved reload/login behavior so the last controlling source is restored where possible.
  - Fixed untrack-clear behavior so queue items are not removed when the setting is disabled.
  - Added external clear detection and queue preservation for manual, transient, and guide-backed routes.
  - Reduced icon flicker/stale state when switching between addon POIs, gossip POIs, quest pins, atlas icons, texture icons, and route icons.
  - Improved TomTom Arrow suppression for WoWPro and other guide-provider signals to reduce protected-function taint risk.
  - Added guards so APR, WoWPro, and Zygor can retake route authority after another provider was active.
  - Improved title/subtext mirroring so provider presentation flows through the carrier and overlay consistently.
