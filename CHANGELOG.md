# Dock O’Clock

## 0.5.5

- Voyager imports keep counting after two hours with a `~` and no **BOARD NOW** prompt. Older Voyager estimates no longer replace newer tentative reports.
- Updated 16 direct flight estimates from InFlight 12.1.005, including Everlook to Tainted Foothills. Your recorded flights and matching Preflight Forever times still take priority.

## 0.5.4

- The screen board now shows **TRAM NEAR** or **TRAM FAR** inside both Deeprun Tram stations. The first track from the city entrance is always **NEAR**.
- The station countdown works without a visible nameplate and hides between stations. When Monty or Nipsy is visible, both boards share the same countdown and sound.

## 0.5.3

- Flight master rides now show a split-flap countdown that rolls at takeoff and again 30 seconds before landing. Flight board and Flight sounds both start on and can be turned off separately.
- Flight timers learn from completed rides, account for Frequent Flier and can use matching times from Preflight Forever. A `~` marks built-in estimates. Recorded flight times stay on your character.
- Friendly, Neutral and Hostile checkboxes replace All factions for nearby boards and map timers. Existing preferences carry over.
- At Menethil Harbor, the Theramore screen board appears to the left of Southshore.

## 0.5.2

- Fixed port timers disappearing on OpenMap when you zoom in or pan across a zone boundary. Timers now follow visible ports at every zoom level on the stitched map, including the whole-world view.
- OpenMap can hide its dock icons without hiding the countdowns. Hover over a timer for the route and timing details.

## 0.5.1

- **Captain boards** show the next destination, departure time at port and arrival time underway. All three ships at Auberdine have built-in boards, including Captain Undertow’s Menethil Harbor–Southshore–Auberdine circuit. Target another captain while docked and use `/doclock captain` to add them. A separate checkbox controls captain boards.
- Open `/docklock debug` or `/doclock debug` for copyable reports on your target, calibration, sharing, tram, signs and position. The original chat report is available with `/doclock debug chat`.
- The **Dockmaster boards** tooltip explains why these timers need a visible nameplate. A separate button in Settings lets you turn WoW’s friendly NPC nameplates on or off.
- One download now targets Forever 1.60.1 and the 1.60.2 PTR. The Stormwind and Rut’theran ferries automatically use the right path for each client. Their new estimated schedules start fresh while the old rides stay available on 1.60.1.
- Sharing can recognize a sender by character ID on 1.60.2, even with a hidden name. It retries after a restricted login and checks for Hardcore before exchanging Battle.net timings.
- World map boards now show just the departure timer. Hover over one for the route, docking and departure times, and timing source.
- Boats, zeppelins and Skycutters can now refine their circuit lengths from repeated rides and confirmed observations. Use `/doclock calibration` to check progress. The corrections apply to the station, screen, map and dockmaster boards.
- All 25 trips now have built-in server clock estimates marked with `~`, even without OneForAll. The Mulgore Skycutter keeps its measured 6:18.5 circuit. Saved rides and compatible calibration samples convert automatically on login or reload.
- Accepted player updates now correct small timing differences as well as larger ones. Shared observations remain compatible with Voyager. Fixed occasional extra seconds at boarding transitions.

## 0.5.0

### Station and world map

- Click **ARRIVALS** beside **DEPARTURES** to see when each vessel reaches its next stop. The station remembers your tab per character and shows **ARRIVED 00:00** while the vessel is docked.
- Open the world map to check silent departure boards beside the ports. They start on at 100%. Resize them in Settings or use `/doclock map 85` and `/doclock map off`.
- Estimated times now have a `~` beside the countdown. The station keeps its usual gold **SCHEDULED** and green **BOARDING** colors.
- The minimap watch and its background now fit inside the circular rim.

### Screen and dockmaster boards

- Ride each Deeprun Tram car to correct its timing at both stations. Stand still from before departure through arrival. Use `/doclock tram` to check the two tracks and `/doclock tram reset` to clear the corrections.
- Both city screen boards show **TRAM NEAR** or **TRAM FAR** above the arrival and boarding countdowns. Look within 50 yards of **66.25, 34.28** in Stormwind or 30 yards of **73.45, 50.45** in Ironforge. Lomac Gearstrip also shows the Ironforge board.
- Inside the Deeprun Tram, Monty and Nipsy show a countdown between two track arrows. Face down the tunnel from the entrance. Amber means approaching and green means boarding.
- Nearby countdowns appear at the top of the screen and above visible dockmaster nameplates. Both displays start on. Turn either off in Settings or use `/doclock screen off` or `/doclock dockmasters off`.
- Set the size of the station, map, screen and overhead boards independently from 50% to 150%. Screen and overhead boards both inherit your previous small board size.
- Move all nearby screen countdowns together with **Screen position** or `/doclock anchor -120 85`. Use **Reset** or `/doclock anchor reset` to return to the top center.
- Overhead boards shrink as you back away or zoom out. At 100% they appear about 4.6 yards wide. Use `/doclock billboard screen` for a fixed size or `/doclock billboard world` to restore distance scaling.
- **All factions** starts on for nearby and map boards. Alliance characters can see both Grom’gol zeppelins even when Voyager omits them. The station keeps its own filters.

### Ports and NPC signs

- Added ferry boards over Jadenvis Seawatcher at Feathermoon Stronghold and Zorbin Fandazzle on the Forgotten Coast. The island screen board opens within 150 yards of the pier end.
- Added boards for Nessa Shadowsong in Rut’theran Village, Don Pompa and Adam Lind at Menethil Harbor and Decedra Willham at Theramore. Fixed missing Skycutter boards over the Windshapers Dockmaster and Brix Xizzix.
- Extended screen countdown ranges to 280 yards outside Orgrimmar, 160 at Undercity, 115 at Southshore and 200 at Theramore. At Menethil Harbor, the Theramore countdown starts at 220 yards and Southshore at 185.
- Auberdine now picks one visible Sentinel at each of the north and south piers by location. Thamarian keeps all three boards. Use `/doclock bind west` to add a board at the west ship. Sentinel boards now use nameplate range and scale correctly at the west pier.
- `/doclock bind` and individual `/doclock sign` placements use the nearest matching QuestieDB spawn within 10 yards, falling back to your position. Repeat the command to refresh the location.
- Saved Myizz Luckycatch signs follow him across spawn ID changes in Stranglethorn Vale. `/doclock debug` reports missing or mismatched spawn IDs.

### Timings and sharing

- Updated the Mulgore–Zephras Isle Skycutter to a measured 6:18.5 circuit with about one minute at each dock. Existing sightings with a recognizable arrival or departure carry over.
- OneForAll Forever can supply estimates for all 25 departures. Dock O’Clock uses them only when no other timing is available and never shares them.
- Use `/doclock sync stats` to see received reports, accepted timings, delayed replies and each channel’s last send error across sessions. `/doclock sync reset` clears the character’s totals and keeps saved timings.
- Nearby sends wait for WoW to report YELL support. On Forever 1.60.1, **YELL unavailable** is expected. Guild, group and Battle.net sharing continue independently.
- Fixed missed replies when players request timings at the same time. Eligible replies wait for the channel cooldown and share a packet when possible.

## 0.4.8

- Added the Horde Skycutter between Mulgore and Zephras Isle. The station now covers 25 departures on 12 routes. Both Skycutters have separate clocks.
- Added boards for the Windshapers Dockmaster and Brix Xizzix, plus ride detection, English arrival detection at the Windshapers dock and Voyager-compatible sharing for the Horde route.
- Dock O’Clock can fill missing countdowns from Nauticus Classic Resurrected 1.5.5. Estimates use the Nauticus timetable, appear with a gray `~` and never replace or relay Dock O’Clock or Voyager records.
- Use `/doclock sync` to check the listener and estimate count. `/doclock sync off` also stops new Nauticus imports.

## 0.4.5

- Each NPC shows one board per departure even when individual, pier, `all` and built-in boards overlap. Saved signs remain separately removable.
- Editing a pier sign’s route in Settings clears its old binding. The upgrade also repairs saved signs whose routes no longer match their piers.
- Custom signs reopen after walking away and returning. A stationary camera turn restores the current time quietly, even if WoW gives the same guard a different nameplate token.
- `/doclock debug` identifies the targeted guard’s board when multiple guards share a creature ID.
- A correction to a lower station countdown animates immediately. Only the first departure drives the tick sound.
- Added the source and CC BY 4.0 license for Iain McCurdy’s Frankfurt Airport recording to the packaged README.

## 0.4.4

- `/doclock sign <stop>` now selects only the targeted NPC. Add `all` to cover every NPC with the same creature ID. Existing commands ending in `only` still work.
- The addon preserves individual signs and converts earlier Auberdine sentinel picks to pier bindings. It removes ambiguous signs that lack an individual ID and reports the count once.
- Moving or clearing an Auberdine binding leaves custom signs for that route intact. Invalid removal commands leave the list unchanged.

## 0.4.3

- Departures board: Friendly, Neutral and Hostile filters. Routes for the other faction start hidden.
- Sharing with Battle.net friends, relaying of confirmed times between players and a repeat at the next pier, following Voyager: Forever’s sharing rules.
- Split-flap departures board, minimap button, sounds, Skycutter and Auberdine pier support.
