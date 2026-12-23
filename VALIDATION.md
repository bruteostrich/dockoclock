# Dock O’Clock 0.5.5 validation

## Voyager estimates and flight times

The simulated Feathermoon ferry stays on the board as its Voyager observation reaches two hours. The dock and captain boards show an estimated departure, the station and map stop indicating boarding, and a fresh observation restores confirmed status. A simulated three-hour-old report from Voyager 1.0.5 preserved a newer tentative time. With no other timing, the same report showed **Leaves in ~0:40**.

Flight tests check the 16 updated direct times against InFlight 12.1.005, including both factions for Summit of Eternity to Tainted Foothills. They also cover connections with a mix of timed legs and distance estimates.

## Tram station screen boards

Simulated rides cover both directions, each platform’s 80-yard boundary, missing coordinates and the tunnel between stations. Tests check both track labels through arrival and departure, the existing NPC arrows, a single opening sound and separate screen and NPC settings. The screen clock uses the same learned times as the matching NPC board. The new station behavior still needs an in-game check.

## Flight boards and route filters

Simulated flights cover booking, takeoff, intermediate stops, early landing, UI reloads, Frequent Flier and learning at the correct destination. The board rolls once as it crosses 30 seconds, including when a poll skips from 31 to 29. Tests cover muted flights, continued countdowns during the roll and dock audio after landing.

Settings tests cover migration from **All factions**, separate station filters and immediate map updates. The Menethil Harbor test checks that Theramore appears left of Southshore.

## OpenMap fix, 20 December 2026

The player confirmed the fix in game on WoW Forever live with OpenMap v0.8.19.2. The map module in 0.5.2 matches the file tested on live. OpenMap’s separate combat and controller views remain untested.

The map suite runs with a simulated OpenMap API and optionally with the installed `API.lua`. Simulated map geometry covers 23 mainland departures on the world view, zoom up to 192×, panning, cross-zone pins outside the underlying map, hover cleanup, faction filtering and switching back to the standard map. The separate Zephras Isle map still shows both island departures.

## In-game results from 0.5.1

Tested on WoW Forever 1.60.1.71542 (live) and 1.60.2.71567 (PTR) on 19 December 2026. The same package supports interfaces 16001 and 16002.

- All 76 files matched across the release candidate, live install and PTR install. The live playtest surfaced one range limitation. Monty and Nipsy’s tram boards need visible NPC nameplates, even though both timers run throughout the instance.
- PTR saves retained 29 locally verified departures after reloading. The table compares the observed time between departures from the same stop with the built-in timetable. For the two revised ferries, the average uses the longest uninterrupted series from one stop.

| PTR route | Departures logged | Observed circuit | Timetable |
| --- | ---: | ---: | ---: |
| Stormwind ↔ Auberdine | 15 | 247.52 s over 7 circuits | 247.51 s |
| Auberdine ↔ Rut’theran Village | 8 | 317.63 s over 3 circuits | 317.70 s |
| Menethil Harbor → Southshore → Auberdine → Menethil Harbor | 6 | 486.14–486.30 s on consecutive visits to two stops | 486.21 s |

The two revised ferries averaged within 0.1 seconds of their scheduled circuit lengths. A countdown marked `~` can still be off by several seconds before the first local ride. Long-term drift correction needs observations spanning at least 12 circuits.

On the PTR, WoW accepted 10 YELL requests and 18 reports with zero send failures. The log contained no incoming requests or reports. Delivery to a second player remains unverified.

## Automated checks

Run `npm ci --ignore-scripts` and `npm test` from the repository root. See [Development](README.md#development) for the optional addon sources.

- All 30 Lua modules passed the Lua 5.1 syntax check. All 50 suites passed, including 45 standard suites and five integrations with Voyager, Nauticus 1.5.6, OneForAll 6.19.1, QuestieDB 1.1.16 and OpenMap 0.8.19.2. The Voyager tests ran against both 1.0.3 and 1.0.5.
- The diagnostics test covers both slash commands, report selection, refreshing, copying controls, restricted data, closing the window and the original chat output.
- Captain countdowns were checked at each arrival and departure on both clients’ timetables. Simulated crossings cover a reload at sea, the return trip, a three-stop ship, custom captain bindings and independent visibility controls.
- Simulated drift at all 25 stops on both clients. Replaying a live save in memory through two 1.60.2 loads and back to 1.60.1 preserved nine timings and eight samples. Checked both old save formats, stale imports, fresh VYF1 reports, player IDs, restricted names, Hardcore and login recovery.
- The 1.60.1 clock uses 23 Tripview stops and the measured 378.5-second Horde Skycutter circuit. On 1.60.2, four ferry stops use estimates from the revised paths. All 20 simulated departures across those four stops were recognized. Older Nauticus clocks cannot replace the new ferry estimates or Mulgore.
- Tram playback detected all eight arrivals and departures within 0.5 seconds of the Azeroth Tripview reference. Live accuracy still needs checking.
- The local packager accepted both target versions in isolation and rejected unsupported versions and invalid interface headers.

## Earlier in-game results from 0.5.0

- The station board stayed open across an ocean crossing. When departure order changed, all affected rows flipped together with one roll sound.
- The Mulgore Skycutter averaged 378.5 seconds between departures. Flights took 102.80 seconds to Zephras Isle and 155.11 seconds back. The timetable assumes equal boarding windows of about 60 seconds at each dock.
- WoW rejected YELL with `InvalidChatType`. Once detection was enabled, `/doclock sync stats` showed **YELL unavailable** and no further YELL failures. Guild and Battle.net sends increased, but no player timing reports arrived.

## Remaining live checks

- [ ] **Ride a flight path twice.** Compare landing time with the initial estimate and the recorded time on the second ride. Check the 30-second roll with Flight sounds on and off. Verify an early stop leaves the full route time intact.

- [ ] **Check the Auberdine–Rut’theran captain board** with NPC 280602 in view. Check the switch from departure to arrival, the destination on the return trip, and the independent **Captain boards** checkbox.
- [ ] Open `/docklock debug` at a dock. Switch targets, click **Refresh** and copy the new reading with Ctrl+C. Check scrolling and copying **All reports**.
- [ ] **Check arrival times** at both ends of the revised Stormwind and Rut’theran ferries. Compare the initial server clock estimate with the countdown after a ride.
- [ ] **Compare the estimated departures to actual cast-off** at both Mulgore Skycutter docks. Check `/doclock sync` for routes using the server clock and `/doclock debug` for the source of an individual board.
- [ ] **Check calibration** with `/doclock calibration` after a ride and after reloading. Repeat from the same pier on two later trips spanning at least 12 circuits. Compare actual cast-off against the station board. A route that matches the reference should stay on that schedule.
- [ ] **Verify player sharing** with `/doclock sync stats` on two clients. Confirm that a ride reaches the other client, updates the route and survives `/reload`. Test simultaneous requests, relays, native compression and opt-out with Dock O’Clock and Voyager over guild, group and Battle.net. Retest YELL when supported.
- [ ] **Time the Skycutter** at both docks after a server restart. Confirm that a fresh ride corrects saved times and replaces estimates marked `~`.
- [ ] **Check tram arrows** from both station entrances. Ride each track, reload and use `/doclock tram` to verify the corrections at both stations.
- [ ] **Check overhead boards and sound** in the default UI and ElvUI. Verify nameplate scaling and saved signs. Turning the camera should stay quiet, returning to the pier should replay the opening and volume should fall with distance.
- [ ] **Check map labels** at crowded ports with Questie and Leatrix Maps. Test zoom, click-through and saved sizes. Moving the screen row should leave overhead boards in place and persist through a reload.
