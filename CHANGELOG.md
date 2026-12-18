# Dock O’Clock

## Unreleased

- Jadenvis Seawatcher (3700) at Feathermoon Stronghold now shows the ferry to the Forgotten Coast. The screen countdown opens within 150 yards of the island pier end and clears beyond 165 yards.
- Zorbin Fandazzle (14637) on the Forgotten Coast now shows the return ferry to Feathermoon Stronghold. The mainland screen countdown keeps its usual dock range.
- Added silent split-flap departure clocks beside ports on zone and continent maps. They start enabled at 100%. Adjust **Map board size** from 50% to 150% or uncheck **Map boards** to hide them. The same controls work with `/doclock map 85` and `/doclock map off`.
- Both zeppelin countdowns outside Orgrimmar now appear on screen within 280 yards of their platforms and stay visible through 295 yards.
- **Screen board size** and **Overhead board size** now adjust independently. Both keep your previous small board size when you upgrade.
- Set **Screen position** in Settings to move all nearby countdowns together. Use **Reset** to return to the top center. You can also use `/doclock anchor -120 85` and `/doclock anchor reset`.
- Both Undercity zeppelin countdowns now appear on screen within 160 yards of their respective platforms and stay visible through 175 yards.
- In Southshore the Auberdine screen countdown opens within 115 yards of Raul Sweete or the pier and stays visible through 130 yards.
- At Menethil Harbor the Southshore screen countdown now opens within 185 yards of Don Pompa or the boarding point and stays visible through 200 yards.
- At Menethil Harbor the Theramore countdown now appears on screen within 220 yards of its pier. It stays visible through 235 yards.
- At Theramore the Menethil Harbor countdown now appears on screen within 200 yards of Decedra Willham or the pier and stays visible through 215 yards. Overhead boards keep their usual range.
- Nessa Shadowsong (10118) now shows the boat to Auberdine in Rut’theran Village. The countdown activates near both Nessa and the ship.
- `/doclock bind` and individual `/doclock sign` placements now save the nearest matching QuestieDB spawn within 10 yards of you, falling back to your position. Repeat the command to refresh the location used for board sizing.
- Fixed reversed scaling at Auberdine’s west pier. Existing west Sentinel bindings without coordinates use the guard by the ship. A saved placement at the junction still works there.
- Auberdine Sentinel boards now shrink as you back away or zoom out, just like the other dockmaster boards. The fixed screen size option still works.
- Removed the 28-yard limit on Auberdine Sentinel boards. Guards can show their board from nameplate range, and Dock O’Clock remembers the junction guard during the visit.
- Added **All factions** beside **Dockmaster boards** and **Screen board**. It starts on, so Alliance characters can see both Grom’gol zeppelins even when Voyager omits them. The station board keeps its own filters.
- Auberdine now picks one visible Sentinel per north and south pier by location, including after a login or layer change. Thamarian keeps all three boards. The west pier gets an extra board only if you bind one.
- Saved Myizz Luckycatch signs now follow him across spawn ID changes in Stranglethorn Vale. `/doclock debug` explains when an individual sign has a different or unavailable spawn ID.
- Restored the screen board near transports. It stays visible when the same countdown appears over a dockmaster. Both displays start on and have separate checkboxes in Settings. Use `/doclock screen off` or `/doclock dockmasters off` to hide one.
- Clipped the minimap watch and its background to a circle so the corners stay inside the rim.
- Click **ARRIVALS** beside **DEPARTURES** on the station board to see countdowns to the destination pier. The board remembers the selected tab per character and shows **ARRIVED 00:00** while the vessel is docked.
- Fixed missing Skycutter boards over the Windshapers Dockmaster (275270) and Brix Xizzix (262502) when a nearby service list filters out Horde routes. The station board still uses your faction filters.
- Moved the Signs help text above the list so it stays inside Settings. Hover over **/doclock bind (?)** for the three Auberdine pier commands and destinations.
- Added boards for Don Pompa and Adam Lind at Menethil Harbor and Decedra Willham at Theramore.
- World signs can now estimate camera yaw and tilt from three visible stationary NPCs near the saved location. With QuestieDB enabled, use `/doclock world auto` and check `/doclock world debug` for the three NPC IDs.
- The station board marks estimates with just a `~` before the countdown. Estimated trips keep the usual gold **SCHEDULED** or green **BOARDING** status and matching digits.
- Dockmaster boards now appear about 4.6 yards wide at 100%. They shrink as you back away or zoom out. Use `/doclock billboard screen` for the previous sizing or `/doclock billboard world` to switch back.
- Removed map pin tracking from experimental world signs. They can estimate live tilt automatically from a mapped dock attendant or learn a stationary NPC’s position from two views. If the reference disappears, automatic tracking keeps the last tilt.
- Added optional OneForAll Forever estimates for all 25 departures. The boards show a `~` when no other timing is available. These estimates stay local and never override saved times. Use `/doclock sync` to check the route count.

## 0.4.8

- Added the Horde Skycutter between Mulgore and Zephras Isle. The station now covers 25 departures on 12 routes. Both Skycutters have separate clocks.
- Added boards for the Windshapers Dockmaster and Brix Xizzix, plus ride detection, English arrival detection at the Windshapers dock and Voyager-compatible sharing for the Horde route.
- Dock O’Clock can fill missing countdowns from Nauticus Classic Resurrected 1.5.5. Estimates use the Nauticus timetable, appear with a gray `~` and never replace or relay Dock O’Clock or Voyager records.
- Use `/doclock sync` to check the listener and estimate count. `/doclock sync off` also stops new Nauticus imports.

## 0.4.7

- Adjusted automatic field of view for the game viewport to reduce sideways drift when turning away from a world sign, especially on ultrawide displays. Existing placements work. Repeat `/doclock world aim` to update the calibration.
- Added `/doclock world pin` to estimate live camera tilt and heading from a tracked map pin in view. The sign keeps its saved location. Use `/doclock world pin off` to return to fixed tilt.
- `/doclock world debug` shows the tracking mode, viewport proportions and effective horizontal field of view. Manual field of view settings still use horizontal degrees.

## 0.4.6

- Added a slash-only experiment for one fixed location per character. Stand at the spot, use `/doclock world set ratchet`, then back up and calibrate with `/doclock world aim`.
- The cabinet, lettering and moving flaps follow the same perspective. The optional `/doclock world ref` estimates camera angles from a stationary NPC while keeping the sign at its saved coordinates.
- Use `/doclock world debug` to inspect the estimates and visibility, or `/doclock world clear` to remove the experiment. Existing NPC signs and settings stay separate.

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
