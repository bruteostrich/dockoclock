# Dock O’Clock 0.4.3 validation

15 December 2026 · **Automated checks passed. In-game testing is pending.**

## Checks run

- Reproduced a missing roll in 0.4.1 when the first departure moved behind two others. Sampled moving flap textures on both port names of all three changed rows, a stationary fourth row, repeated polls during the change, one shared sound and the final types, faction marks and times.
- Simulated leaving and reentering the world with the station open and closed. Verified that refresh and animation stop during loading, the same panel returns with fresh times, the filter and anchor survive, a departure during loading reorders correctly and closing the panel cancels restoration.

- Cross-checked Skycutter NPCs 256306 and 275269 with QuestieDB and the local Nauticus reference. Tested both service sides, the path 11398 request bit, ordinary dialogue, duplicate announcements, wrong speakers, restricted text, distance and the English arrival line at each stop. The approximate NPC locations only affect distance checks. Ride detection uses Voyager’s vessel coordinates.
- Checked station and overhead sizes separately, including the station screen limit, a scaled three-board stack, settings persistence and resizing without a second opening. Checked the untimed filter, rows moving into departure order and updates from a mock ride, guild report and Voyager API while the station stayed open. Verified clicks at 01:00 and 00:55 after an opening at 01:04 and a station click at 00:40.

- Confirmed 6086 for Auberdine Sentinels and 276316 for Raul Sweete through the installed QuestieDB. Checked Raul’s route against the local Spoken_Quests dialogue and Voyager’s three-stop circuit. Simulated Southshore from the town approach, an active countdown and the side-a diagnostic.
- Tested three chosen sentinels with the same NPC ID alongside Thamarian’s three boards. Checked duplicate assignments, an invalid target, changed spawn IDs, recycled nameplates, saved choices and clearing the assignments. Bindings use a separate display key with the same live timing state.
- Simulated signs over unmapped NPCs away from any dock: stop lookup by name, number and nearest dock; ambiguous names; one-NPC signs versus every NPC with an ID; stacked signs; removal by number, by target and all; reload persistence; migration of saved sentinel picks; and the settings list (paging, stepping a stop, Remove, Clear all). A mutation that drops off-dock rows fails the suite.
- Checked the minimap watch, round and square minimaps, dragging, click actions and the slash command without the minimap. Checked the station in an empty state and with all 23 departures, a cycle boundary, estimates, row reordering and closing during playback. Inspected the original 21-row composite using the flap atlas. Verified the optional five-second interval on the station and dock audio, settings persistence and mute behavior.
- Checked Thamarian (12656) against QuestieDB and Spoken_Quests dialogue at Auberdine (32.67, 42.11). Tested three stacked boards, one opening sound, separate clocks, a clipped top board, camera turns, reused plates and all three destinations in diagnostics. Verified the service directions against Voyager 1.0.3.
- Simulated returning to both ends of the Stormwind route after up to 30 days. Checked that failed, invalid, untimed and zero-second Voyager responses fall back to a saved cycle. A newer measurement can still arrive through the separate route query.
- Reproduced the missing Stormwind billboard in 0.3.6. The installed QuestieDB identifies NPC 276318 as Idrieth Mossgrove at Stormwind City (25.98, 54.33). Spoken_Quests dialogue confirms Auberdine. Tested approaching from the city 30 yards from Idrieth and 107 yards from the ship, with and without Voyager. Checked the untimed board, a shared boarding time for path 11616, distance, plate removal, the wrong NPC and the opposite pier.
- Checked the local Forever executable, version 1.60.1.71427. The package targets interface 16001.
- Reproduced the missed opening on 0.3.3 when Grizzlowe's plate disappeared 45 yards away and returned at 35 yards while the route stayed active. Checked repeated approaches, a 19–22–19 yard trip between polls, muted animation, a stationary token replacement near the edge, Voyager-only distance, and a faded plate at Steamwheedle Port without Voyager.
- Reproduced the repeat opening in 0.3.0 by turning away for four seconds in a simulated Booty Bay visit. Checked silent, immediate restoration after camera turns, clipping, fade, hidden plates, a replacement unit token and demo expiry. Checked the next countdown click, status roll, manual replay and a fresh opening after moving from 15 to 116 yards and back.
- Verified Steamwheedle and Powderfuse against the installed Forever creature cache, QuestieDB and the dialogue for IDs 260405 and 260359 in Spoken_Quests. The standalone regression test reproduced the missing Powderfuse Port billboard before the fix. It now checks both directions without prior timing, the wrong attendant, plate removal and the Steamwheedle diagnostic. The Voyager mock checks the two service sides and a timed departure.
- All 16 modules passed Lua 5.1 syntax checks. Ran 20 regular suites in Fengari using the existing Preflight Forever development dependencies. The simulated Booty Bay approach checks that no panel appears before the plate loads, after it disappears or when a saved preference previously enabled the list. The ElvUI tests cover a name-only frame, late ownership, blocked geometry and restricted identities.
- Verified all 42 encoded clips against their expected levels, with measured gain within 0.12 dB. Rebuilding them from the two edited WAVs in a temporary directory reproduced identical decoded audio samples.
- Checked the twelve attendant positions against the local QuestieDB Forever 1.1.15 spawn records and Forever 1.60.1.71091 map bounds. Rebuilt six quieter versions from the source WAVs. Decoded sample counts match the respective originals at 32 kHz stereo, and gains are within 0.02 dB of −6 and −12 dB.
- Checked the cabinet and letter textures in a local composite. Decoded the three Frankfurt excerpts and checked their levels and correspondence with the preview. The two rolls last 3.0 and 2.35 seconds. The soft click lasts about 0.16 seconds.
- The 21st suite loaded the unmodified route data, transit engine, public API, codec and [message handler from Voyager 1.0.3](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/GossipEngine.lua) into a separate Lua environment. The test supplied mock WoW APIs, timers, storage and transport. No messages were sent to real players.
- Verified ZIP checksums, temporary extraction, exactly one `DockOClock/DockOClock.toc` and all 63 packaged files against source.

| Suite | Cases checked |
| --- | --- |
| Observer | Simulated all 23 outbound legs. Rejected walking, taxis, swimming, jumps, teleports, restricted positions, motion gaps and ambiguous bearings. |
| Display | Read both halves of each letter from the texture coordinates. Checked folding, staggered rolls, 01:00 to 00:59, both long port names, sample expiry, live restoration and frame reuse. |
| Audio | Checked SFX paths, timing, shared towers, interrupted playback, mute, rolls only, missing APIs and unusable handles. |
| Options | Mocked the Settings page, checkboxes, three sliders and preview buttons. Checked muted preferences across reloads, legacy modes, rounding, invalid input, closing the page and slash controls without the Settings API. |
| Distance | Checked 90 audible slider, distance and clip combinations, zero volume, 10 and 28 yard boundaries, both axes, movement between sounds, camera turns, shared towers, invalid coordinates, combat and interaction checks on recycled plates. |
| Standalone | Eleven paths, the three-stop circuit, both directions, cycle wraparound, timing corrections, realm separation and continued countdowns at 45 minutes, two hours and one week |
| Sync and peers | Three separate Dock O’Clock clients, requests, delayed replies, opt-out, malformed packets, throttles and mocked decompression |
| Relays | Eleven paths across multiple six-route packets, mixed hop limits, request contention, repeated departures 167 seconds apart, expired and invalid reports, three-minute and hourly public limits |
| Trust | Local priority through 599 seconds for guild and friends and 2,699 seconds for others, newer corrections at both boundaries, independent public reports, unknown origins, matching refreshes and two-week-old records |
| Battle.net | Event arguments, invalid IDs, combat, failed sends, eight-friend limit, ruleset matching and Dock O’Clock requests and replies |
| Voyager interoperability | Guild requests and replies, public and Battle.net sightings in both directions, mismatched rulesets, 115 timing comparisons within one second of Voyager and both Booty Bay–Ratchet countdowns a day after removal of Voyager’s sighting |
| Timing, plates, Voyager adapter and integration | Login with and without Voyager, no duplicate local messaging, age and transition rules, one billboard per visible stop, no detached panels, chat previews, world changes and reloads |

## Remaining in-game checks

Leave the station open during a crossing with a loading screen. Check the returning board’s position, filter and countdowns. Watch the next departure move down the list and verify that every affected row rolls once, with one shared sound. Close the board and confirm it stays closed through another crossing.

Left-click the minimap watch. Check the known departures, move the panel and close it with Escape. Verify right-click opens size and sound settings and the watch can move around the minimap. Check that `/doclock tick 5` clicks at displayed seconds ending in 5 and 0. On the large board, follow the first countdown.

Compare Arcanist Laurain and the High Order Dockmaster with the actual Skycutter. Check the standalone English arrival announcement and a separate ride. Enable **Show untimed routes** and check that the two stops move into the countdown list. Compare both size sliders and check scaling in ElvUI.

Target a different Auberdine Sentinel for each of `/doclock bind north`, `/doclock bind west` and `/doclock bind south`. Verify that the neighboring guards stay blank and that Thamarian’s stack stays intact. Test a reload, camera turn and `/doclock unbind west`. At Southshore, check Raul’s Auberdine countdown against the actual vessel.

In a city, target an innkeeper and type `/doclock sign ratchet`. Check that the board appears with the saved countdown, then add `/doclock sign orgrimmar to undercity only` to one guard and confirm the guard next to it stays blank. Open `/doclock settings`, step a sign with `<` and `>`, remove one, and reload.

At Thamarian in Auberdine, check the top, middle and bottom boards against the north, west and south ships. Leave enough space above the nameplate for all three boards. Compare the Stormwind countdown after a crossing with the actual return departure.

Approach Idrieth Mossgrove from the city side of Stormwind Harbor. Confirm the board above her nameplate reads Auberdine. Target her and check `/doclock debug` for 276318 and side a.

Revisit a known route after 45 minutes and again after two hours. Check the age with `/doclock debug` and confirm the board still shows a normal countdown and boarding prompt after a reload. Check for timing changes after a server restart and compare the next ride with the old prediction.

After `/reload`, type `/doclock settings`. Verify all three checkboxes, three sliders and preview buttons at your UI scale. Disable ticking, mute and unmute, then reload to verify the tick choice and volume persist. Check that animations continue while muted.

Near the same visible attendant, compare `/doclock replay` up close, at about 18 yards and beyond 28 yards where plate settings allow. Check `/doclock debug` with the attendant targeted. During `/doclock demo`, walk away and listen for quieter clicks without a second opening. Actual client playback and perceived levels remain unverified.

Stand still at the dock and turn the camera away for several seconds. When you turn back, the current time should already be visible without an opening roll. Walk a few yards beyond nameplate range, then come back twice. Check that the board plays its opening once on each approach, even with the route still active.

The addon infers movement from distance samples. Within the active dock area it looks for at least 2 yards of outward movement from the closest visible point, a missing or faded plate and a return at least half a yard closer than the farthest hidden reading. If player coordinates are unavailable, comparable Voyager pier readings can substitute. Very small movements or a lack of comparable readings can restore the time silently.

After `/reload`, check a visible attendant with `/doclock replay` and `/doclock demo`. Verify texture orientation, readable lettering at your UI scale, sound level, click timing, the 13-second return to live data and silence on leaving. Test `/doclock sound board`, `/doclock sound off` and `/doclock sound all`.

1. With Voyager disabled, stand still on deck before departure and through 12–15 seconds of travel. Check `/doclock sync` for the local observation. Compare subsequent arrivals at both ends of Booty Bay–Ratchet and at the shared towers. Reload and check persistence.
2. Test two clients with Dock O’Clock, then replace one with Voyager 1.0.3. Compare each direction of sharing through guild, group and nearby channels. Check actual delivery, cooldowns, opt-out and uncertainty indicators.
3. At Steamwheedle Port in Tanaris (67.6, 23.2), check that Wharfmaster Steamfizzle shows Powderfuse Port. At Powderfuse Port in Riverglades (79.7, 54.0), check that Sadi shows Steamwheedle Port. Walk out of nameplate range to confirm that the board disappears.
4. Check the remaining attendants, camera edges, combat restrictions, click-through and departure notices in the default UI and ElvUI. No separate departure panel should appear.
5. With a Battle.net friend online in WoW on the same ruleset, ride once and check that the friend receives the timing. Use two standalone Dock O’Clock clients to check requests at login. Voyager 1.0.3 only answers requests through guild and nearby channels. Check that a nearby third client hears a relay from a guild member, and that a ride nobody relayed is repeated once at the next pier.

## Coverage gaps

The player confirmed the Grizzlowe billboard worked up close in 0.2.1. Version 0.4.3 still needs an in-game check. Synthetic movement cannot verify actual deck positions, acceleration or server timing. Live addon channel availability, native compression and delivery between players, including Battle.net friends, remain unverified. At stops without mapped attendants the station board shows known departures.
