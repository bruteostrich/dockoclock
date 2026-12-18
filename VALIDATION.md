# Dock O’Clock 0.5.0 validation

Tested on 18 December 2026 with WoW Forever 1.60.1.71542 (interface 16001). **Timing delivery between two live clients remains unverified.**

## Automated checks

Run `npm ci --ignore-scripts` and `npm test` from the repository root. See [Development](README.md#development) for the optional addon sources.

- All 27 Lua modules passed the Lua 5.1 syntax check. The final build passed 37 standard suites and the Nauticus, OneForAll and QuestieDB integration tests. Voyager 1.0.3 interoperability passed on an earlier 0.5.0 build.
- Tests cover all 25 departures on 12 routes, ride detection, saved timings, sharing and cooldowns, board animations, map placement, settings and sound.
- Tram playback detected all eight arrivals and departures within 0.5 seconds of the Azeroth Tripview reference. Live accuracy still needs checking.
- All 75 files in the local ZIP matched the build inputs. The GitHub release adds `CHANGELOG.md` for 76 files under `DockOClock/`.

## In-game results

- The station board stayed open across an ocean crossing. When departure order changed, all affected rows flipped together with one roll sound.
- The Mulgore Skycutter averaged 378.5 seconds between departures. Flights took 102.80 seconds to Zephras Isle and 155.11 seconds back. The timetable assumes equal boarding windows of about 60 seconds at each dock.
- WoW rejected YELL with `InvalidChatType`. Once detection was enabled, `/doclock sync stats` showed **YELL unavailable** and no further YELL failures. Guild and Battle.net sends increased, but no player timing reports arrived.

## Remaining live checks

- [ ] **Verify player sharing** with `/doclock sync stats` on two clients. Confirm that a ride reaches the other client, updates the route and survives `/reload`. Test simultaneous requests, relays, native compression and opt-out with Dock O’Clock and Voyager over guild, group and Battle.net. Retest YELL when supported.
- [ ] **Time the Skycutter** at both docks after a server restart. Confirm that a fresh ride corrects saved times and replaces estimates marked `~`.
- [ ] **Check tram arrows** from both station entrances. Ride each track, reload and use `/doclock tram` to verify the corrections at both stations.
- [ ] **Check overhead boards and sound** in the default UI and ElvUI. Verify nameplate scaling and saved signs. Turning the camera should stay quiet, returning to the pier should replay the opening and volume should fall with distance.
- [ ] **Check map labels** at crowded ports with Questie and Leatrix Maps. Test zoom, click-through and saved sizes. Moving the screen row should leave overhead boards in place and persist through a reload.
