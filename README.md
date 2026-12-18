# Dock O’Clock 0.4.8

Walk up to a pier or zeppelin tower in World of Warcraft: Forever. Nearby destinations and countdowns appear in a row at the top of the screen by default. When a dockmaster’s nameplate is visible, the same trip also appears above it. Click the minimap watch to see departures and arrivals across the world.

## Install

**Dock O’Clock works on its own.** It targets Forever 1.60.1, interface 16001.

1. Extract `DockOClock.zip` into `World of Warcraft\_forever_\Interface\AddOns\`. Check for `AddOns\DockOClock\DockOClock.toc`.
2. Start the game and enable Dock O’Clock in the AddOns list. For an update, try `/reload`. If the client misses new addon files, fully exit WoW and reopen it.

## Station board

**Left-click the pocket watch on the minimap** or type `/doclock board` to open or close the station board. Click **DEPARTURES** or **ARRIVALS** at the top to switch views. The active tab is underlined and saved for this character.

- **Departures** counts down to leaving the origin pier. A green **BOARDING** row means the vessel is at that pier.
- **Arrivals** counts down to docking at the destination pier. A green **ARRIVED 00:00** row stays at the top until the vessel leaves. On a circuit each row shows the next stop, so the boat from Menethil counts down to Southshore.

Both views cover 25 trips on 12 routes, including both Skycutters. The shortest countdowns appear first. A tilde marks an estimate, as in **SCHEDULED ~00:38**. When trips change order, every affected row flips and they share one roll sound. The clock at the top shows realm time.

Drag the watch around the minimap or drag the board to move it. Press Escape to close. Right-click the watch for board size and sound settings. If you leave the board open during a crossing, it returns in the same position and view after the loading screen with current countdowns.

## World map boards

Press **M** and open a zone, city or continent map. Each small board shows the destination and time until departure. A gold line points to the boarding spot. You can check a distant port while traveling, and you can still click and drag the map through the boards. The fully zoomed-out Azeroth overview stays clear.

The clock flips silently each second. Gold means scheduled, green means boarding, `~` marks an estimate and `--:--` means there’s no timing yet. A new timing updates the board while the map is open. At shared docks, the boards keep their positions as the departure order changes.

Open `/doclock settings` and use **Map board size** to resize just the map countdowns. Uncheck **Map boards** in the top row to hide them. Each character starts with map boards on at 100% and keeps the chosen size when you turn them off and back on.

## Boards near a transport

The screen board normally opens within 100 yards of a stop and stays through 115 yards. Nine departures have their own ranges.

- **Southshore to Auberdine** appears within 115 yards of the pier or Raul Sweete and stays visible until you’re more than 130 yards from both.
- **Menethil Harbor to Southshore** appears within 185 yards of the pier or Don Pompa and stays visible until you’re more than 200 yards from both.
- **Menethil Harbor to Theramore** appears within 220 yards of its pier and stays visible through 235 yards.
- **Theramore to Menethil Harbor** appears within 200 yards of Decedra Willham or the pier and stays visible until you’re more than 215 yards from both.
- **Feathermoon Stronghold to the Forgotten Coast** appears within 150 yards of the end of the island pier and stays visible through 165 yards. Jadenvis Seawatcher’s overhead board has its own range.
- **Undercity to Orgrimmar** and **Undercity to Grom’gol** each appear within 160 yards of their platform and stay visible through 175 yards.
- **Orgrimmar to Undercity** and **Orgrimmar to Grom’gol** each appear within 280 yards of their platform and stay visible through 295 yards.

The screen board works even at piers without a mapped attendant. At shared docks, the destinations sit side by side and shrink to fit if needed. You can click through them. Turning the camera leaves these countdowns in place.

Approach the shipmaster until the game makes the nameplate available. A name-only ElvUI plate works even with the health bar hidden. The billboard follows the visible name or the base plate. WoW and your nameplate addon control how far away the plate appears. Dock O’Clock leaves those settings alone.

Dockmaster boards, Auberdine Sentinel boards and individual signs with a saved location face you and shrink as you back away or zoom out. They use the NPC’s location and the camera zoom, field of view and nameplate position to estimate their size. No calibration or map pin is needed. Every row above the same NPC scales together. The addon caps the size at very close range and uses the saved overhead percentage if it cannot measure the view or locate the NPC.

If a billboard is missing, target the shipmaster and type `/doclock debug`. In Booty Bay look for NPC 9559, side a and an attached nameplate. If you see **no target plate**, move closer. A floating world name on its own gives the addon no frame to follow.

The destination and status roll into place over 2.75 seconds on approach. When both boards show the same trip, the screen board plays the sounds for both. Turning back to the attendant restores the current time immediately and quietly. Walk beyond the dock area and return for the full opening. With only the overhead board enabled, walking out of nameplate range and back is enough.

A new status takes 2.15 seconds. Each second, just the changing digits flip in 145 milliseconds. The mechanical sounds use the game's sound effects channel.

**Try it at the pier.** With a board visible, type `/doclock demo` to see a 13-second countdown and boarding example. The destination reads **DEMO ONLY** throughout. The real board returns automatically or immediately with `/doclock replay`. Sample times stay on the display and never enter observation history or sharing.

## Board size, position and sound settings

Type `/doclock settings` or go to **Settings → AddOns → Dock O’Clock**. Changes are saved per character. Use **Test roll** and **Test tick** to listen at close range anywhere.

- **Dockmaster boards** controls overhead boards, including custom NPC signs. Turning it off keeps your saved signs.
- **Screen board** controls the row of nearby countdowns. Both displays start enabled. You can turn either or both off and still collect timings and use the station board.
- **Map boards** controls the small departure countdowns on the world map.
- **All factions** starts on. At Grom’gol, for example, Alliance characters see both **Orgrimmar** and **Undercity**. Uncheck it to limit the screen, NPC and map boards to friendly and neutral routes. The station board has its own filters.
- **Station board size**, **Overhead board size**, **Screen board size** and **Map board size** adjust independently from 50% to 150% in 5% steps. All start at 100% on a new character. When upgrading, both overhead and screen boards keep your old small board size until you change them.
- **Screen position** moves the whole row at every stop. Enter whole UI units and click **Apply** or press Enter. X starts at the horizontal center, with negative values to the left and positive values to the right. Y measures down from the top. **Reset** restores X 0 and Y 52. If the row would run off the screen, it shifts to fit and returns to your saved position when there’s room.
- At 100%, each dockmaster board is about 4.6 yards wide. Try `/doclock billboard 75` for 3.45 yards. Use `/doclock billboard screen` for a fixed overhead size or `/doclock billboard world` to restore distance scaling. Both modes use the overhead percentage.
- **Play board sounds** mutes or restores all sounds while keeping the other selections.
- **Play countdown ticks** controls the countdown click. Uncheck it to keep just opening and status rolls.
- **Only tick on 5 and 0** clicks when the displayed seconds end in 5 or 0, including the change to a new minute. The station board follows the first running countdown, skipping vessels marked **ARRIVED**. The digits still flip every second. The default is one click per second.
- **Board volume** ranges from 0% to 100% in 10% steps. The default of 100% matches the original recordings. Each audible step changes the gain by 3 dB. Zero mutes playback.

**Sound gets quieter with distance.** Within 10 yards you hear the selected volume. From over 10 through 28 yards it drops by 6 dB, and beyond 28 yards it drops by 12 dB. Each clip uses its starting level until it ends or you mute it. The addon leaves WoW’s volume sliders alone.

Distance is measured horizontally from your character to the attendant’s mapped position. For signs over other NPCs or when your position is unavailable, the addon tries the NPC’s interaction ranges outside combat. The station board and billboards without distance information use the selected close-range level.

## Getting the first countdown

Dock O’Clock asks other players for missing times shortly after login and when you reach a dock. While it waits, it uses the last saved timing for that route on your realm. If the route is still empty and OneForAll is loaded, you’ll see an estimate marked with `~`. **NO TIMING** means no observation or estimate is available.

To teach it the route yourself, **stand still on deck for at least three seconds before departure and stay still for the first 12–15 seconds underway**. The addon compares your movement with the vessel’s departure direction and acceleration. One successful ride sets the clock for every stop on that route. Walking around, jumping, combat or restricted position data can interrupt detection.

**Dalaran ↔ Zephras Isle** uses the Alliance Skycutter at Valanaar Skydocks. In standalone mode you can also wait close to Arcanist Laurain in Dalaran or the High Order Dockmaster on Zephras Isle. Dock O’Clock can learn a fresh timing when it hears that attendant’s English arrival announcement for this route. Both directions use the same observation.

**Mulgore ↔ Zephras Isle** uses the separate Horde Skycutter. Brix Xizzix on Skywatcher Plateau shows **Zephras Isle**. The Windshapers Dockmaster on the island shows **Mulgore**. Alliance players can use **All factions** for the nearby boards and **Hostile** to include the route on the station board.

Ride either way to learn the timing. In standalone mode, the addon also listens for the Windshapers Dockmaster’s English announcement that the Mulgore Skycutter has just arrived. For a custom sign, use `/doclock sign mulgore` or `/doclock sign mulgore to zephras`.

**Confirmed countdowns keep running indefinitely.** Dock O’Clock saves the last known timing for each boat or zeppelin route on your realm. It recalculates the countdown from server time, even after a reload or days offline. A new ride corrects the clock immediately. If a server restart changes a schedule, the old prediction can be wrong until a correction arrives.

Type `/doclock sync` after a ride to check your local route count. Target the attendant and use `/doclock debug` to see how old the observation is.

## Sharing

**Standalone sharing is on by default.** Dock O’Clock exchanges sightings with other Dock O’Clock and [Voyager: Forever 1.0.3](https://www.curseforge.com/wow/addons/voyager-forever) users through guild, party, raid, instance group and nearby channels. It also sends your rides and requests to up to eight Battle.net friends online in WoW. These messages do not appear in chat. Type `/doclock sync off` to disable standalone sharing and keep learning from your own rides.

When you log in or reach a pier without timing, Dock O’Clock asks for every route missing a fresh, confirmed time. **Both addons exchange new rides over Battle.net.** Dock O’Clock can also answer requests from friends and groups. [Voyager 1.0.3 answers requests](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/GossipEngine.lua#L552-L591) through guild and nearby channels only.

Dock O’Clock passes on confirmed times under 45 minutes old. A nearby announcement allows up to three more relays. Hearing two other players announce the same time cancels a pending public repeat. If you reach another pier without hearing a relay of your ride, Dock O’Clock can repeat it there once.

Messages carry a route code, cycle offset, age and a short origin hash. Battle.net messages also name the realm ruleset, so that, for example, PvP and normal realms stay apart. The payload excludes player coordinates and names, although WoW identifies the sender to recipients. Public messages are limited to one every three minutes and six an hour. Traffic limits can delay delivery, especially after a nearby request.

In standalone mode, your own ride takes priority for **10 minutes** over guild members and Battle.net friends, and **45 minutes** over other players. After each window, a newer confirmed report can correct the countdown. A public or group correction needs two different senders with independent origins whose times agree within five seconds. A single report can provide an estimate for a route that lacks a confirmed time. It cannot replace a confirmed countdown.

If a compatible Voyager is also enabled on your character, Dock O’Clock uses Voyager’s API for timing and leaves observation and sharing to Voyager. This prevents duplicate broadcasts. Use Voyager’s sharing settings in that case. Dock O’Clock saves the cycle offsets available through Voyager’s `GetRouteState` so its board can keep counting if Voyager drops the sighting. These imported times stay out of standalone broadcasts.

### Nauticus Classic Resurrected

Dock O’Clock can pick up [Nauticus Classic Resurrected](https://www.curseforge.com/wow/addons/nauticusclassicresurrected) timings even if you don’t have Nauticus installed. It listens for compatible guild, party, raid and nearby addon messages. It also recognizes Nauticus traffic on its realm channel if WoW already delivers that channel to you. Dock O’Clock never joins the channel, sends Nauticus requests or changes chat settings. A countdown depends on hearing a report.

If you run Nauticus, Dock O’Clock can also read new updates from that addon. It skips the account-wide snapshot at login because it lacks a realm identifier. Use `/doclock sync` to check the listener and count the routes using Nauticus estimates. `/doclock sync off` stops new imports and keeps saved countdowns. With Voyager installed, Voyager still manages its own sharing.

**Nauticus estimates show a `~`.** They fill empty routes only, stay separate by realm and never enter outgoing messages. The normal Dock O’Clock and Voyager clocks take priority, including older saved observations. The two sources use different schedules. For example, the Horde Skycutter cycle is 347 seconds in Nauticus 1.5.5 and 320.417 seconds in Voyager 1.0.3. Each estimate uses its source’s own cycle and stops. Actual departures may differ.

### OneForAll Forever

When [OneForAll Forever](https://www.curseforge.com/wow/addons/oneforall-forever) is loaded, Dock O’Clock can estimate all 25 departures from its local timetable and the server clock. OneForAll fills gaps only where Dock O’Clock, Voyager and Nauticus have no timing. Even an older saved observation takes priority. A new timing replaces the estimate automatically.

OneForAll 6.17.0 lists a possible error of 4 to 25 seconds depending on the route, including **±25 seconds for both Skycutters**. Target the attendant and use `/doclock debug` to check the source and its estimated error. Use `/doclock sync` to see how many routes use OneForAll. These estimates keep working with sharing off. Dock O’Clock never saves or broadcasts them, and players running OneForAll alone don’t send them to you.

## Reading the overhead countdown

| Example | Meaning |
| --- | --- |
| **ARRIVES IN 01:24** | Gold. Wait at this pier. |
| **BOARD NOW 00:38** | Green. The schedule predicts 38 seconds left at this pier. Dock O’Clock cannot see the vessel itself. |
| **DEPARTED 04:12** | Red for five seconds after an observed departure. The clock shows time to the next arrival. |
| **NO TIMING --:--** | Gray. No usable time is available. |
| **LEAVES IN ~00:38** | Gray. The departure is an estimate. A tilde also marks estimated arrivals. |

Dock O’Clock checks all boats, zeppelins and Skycutters within 100 yards. A stop stays active through 115 yards to prevent flicker. At stops such as Stormwind Harbor, Auberdine and Rut’theran Village, the range check includes both the attendant and the ship’s boarding point. The nameplate can have a shorter range. Trams and flights are outside this addon.

## Auberdine piers

Thamarian shows three boards at the junction. The Stormwind ship docks about 150 yards away at the west pier. The south boat continues to Southshore after Menethil. Target Thamarian and type `/doclock debug` to check all three times.

Dock O’Clock also picks one visible Auberdine Sentinel (6086) near each of two guard posts. The **north** pair shows **Rut’theran Village** and the **south** pair shows **Menethil Harbor**. Existing individual signs for these departures work after the guards’ spawn IDs change. **Stormwind Harbor** stays on Thamarian unless you choose another NPC with `/doclock bind west`. To add the west pier board, target the Sentinel beside the Stormwind ship. The junction guard has a separate location.

The board can appear as soon as WoW shows a usable guard nameplate. When the game hides guard coordinates, Dock O’Clock uses the nearest guard post and remembers guards it recognizes during the visit. At the junction, two posts can be in nameplate range at once. The addon leaves nameplate settings untouched.

The Sentinel board scales with distance from the selected guard. If WoW hides the guard’s position, the board uses your saved placement or the mapped guard post. A west binding saved without coordinates uses the post beside the ship. The size estimate can be a few yards off when you stand close to a guard.

To prefer a particular guard, stand beside them, target them and use `/doclock bind north` or `/doclock bind south`. When the preferred guard is unavailable, the board can move to the other visible Sentinel at the same post. Use `/doclock unbind north` or `/doclock unbind south` to turn off that pier’s guard board until you bind it again.

## Signs over any NPC

Target an NPC anywhere and use `/doclock sign` to add a departure board. **Only the NPC you target gets the sign by default.** This works even when several guards share a creature ID.

**Stand beside the NPC when placing a sign.** Both `/doclock bind` and `/doclock sign` save the nearest QuestieDB spawn with the target’s creature ID within 10 yards of you. If QuestieDB is unavailable or has no match, the addon saves your position. Chat confirms which location it saved. Repeat the command beside the same NPC to refresh an existing sign. The `all` option covers many spawns and has no single location.

| Command | What it does |
| --- | --- |
| `/doclock sign` | At a dock, show the nearest stop over the target. |
| `/doclock sign ratchet` | Show the departure to Ratchet. Part of a stop's name works too, such as `orgrimmar to undercity`. |
| `/doclock sign 12` | Use stop 12 from `/doclock stops`. |
| `/doclock sign ratchet all` | Show the Ratchet departure over every NPC with the target’s creature ID. |

The old `only` suffix still works. If WoW hides the individual ID, try again when it is readable. A different login, layer or respawn can change the ID. Target the NPC and run `/doclock debug` to check for a mismatch. Away from the dock, a sign uses the saved timing for its route, the same as the station board.

Myizz Luckycatch (2834) has one known location in Stranglethorn Vale. If a saved sign exists for him, it follows him there when his individual ID changes. This does not add a default board to Myizz. Auberdine Sentinel signs for the local departures use the pier rules above.

Different departures stack above the same NPC. Each departure appears once, even if an individual sign, an `all` sign and the NPC’s regular board overlap. The entries stay separate in Settings. Remove just the `all` entry to keep the individual sign.

Turning the camera away and back restores the time quietly. Away from a mapped dockmaster, Dock O’Clock uses your movement from the last place you saw the sign to detect a return. When WoW hides your position, the board may return quietly after a walk.

Manage the list with `/doclock signs`, `/doclock unsign 2` (remove sign 2), `/doclock unsign` (remove the target's signs) and `/doclock signs clear`. Removing an `all` sign from a matching target removes it everywhere. The list is also in `/doclock settings`, where `<` and `>` change a sign's stop and **Remove** or **Clear all** delete signs. Signs are saved per character.

In **Settings → Dock O’Clock → Signs**, hover over **/doclock bind (?)** to see the three Auberdine commands and destinations. Repeat a command on a different NPC to move that board. Thamarian keeps all three.

Use `/doclock unbind west` to clear the west binding and leave separately placed signs intact. Changing a pier sign’s route in Settings turns it into an independent sign. Earlier sentinel picks carry over automatically.

**Updating from 0.4.3** preserves signs with an individual ID. Old default signs lacked that ID, so the addon removes them once and reports how many to place again. Use `/doclock unsign` with the sign number to remove one.

## Experimental sign at a location

**Slash commands only.** One optional sign per character. It starts off. Its face stays aligned with the pier, narrows as you move to one side and reads correctly from either side. It has no thickness or physical post. The location is private to this character and stays separate from NPC signs.

1. On flat ground outdoors, stand on a recognizable spot such as a plank seam. Face the direction you want to look when reading the sign. Use `/doclock world set ratchet`. No NPC or target is needed. A new placement replaces this character’s previous world sign.
2. With QuestieDB enabled, keep at least three nearby stationary NPC nameplates in view, preferably spread across the screen. Back up 8–12 yards and use `/doclock world debug`. **Live QuestieDB trio** lists the three NPC IDs used to estimate camera angles. You can skip `aim` while this is active.
3. Leave your character facing the same way, orbit the camera, then tilt up and down. Look for changing yaw and tilt in `/doclock world debug`. The sign stays at the spot you marked.

**Already have a sign?** Use `/doclock world auto`. The optional QuestieDB addon supplies spawn coordinates within 65 yards of the board. Dock O’Clock checks visible NPCs for movement, recorded patrols and ambiguous spawns. It compares three plate centers with their mapped positions on each frame. A count such as **2/3 usable plates** means it is still looking. The estimate can drift if the game shifts or stacks plates, the terrain slopes or the spawn coordinates are inaccurate.

**With fewer than three usable plates** the addon can still follow one mapped dock attendant (**live dock plate**). To calibrate manually after placing a sign, back straight up without rotating or tilting the camera. Point the cursor at the **original spot on the ground** and submit `/doclock world aim`. For an existing sign, aim twice at the same mark within two minutes, strafing about five yards between views. Keeping the same stationary NPC visible in both views can give you a **live learned plate**.

Dock O’Clock leaves navigation and nameplate settings alone. With no usable reference, automatic mode uses character heading and holds the most recent tilt, starting with your saved calibration. You can aim again after a camera change. Loading screens, reloads, new placements and `world off` clear temporary references. The saved calibration and location survive a reload.

| Command | Effect |
| --- | --- |
| `/doclock world set` | Place the closest active departure here. Add a name or number from `/doclock stops` to choose one anywhere. |
| `/doclock world auto` or `/doclock world fixed` | Use available nameplates to estimate camera angles automatically, or use character heading and the saved tilt. |
| `/doclock world aim` | Calibrate against the saved ground spot from at least four yards away and resume automatic tracking. |
| `/doclock world debug` | Show position, heading, zoom, field of view, sign location, visibility, camera estimates and the active NPCs or tracking fallback. |
| `/doclock world turn 45` | Rotate the sign by 45 degrees around its vertical axis. Negative angles work too. |
| `/doclock world height 2.1` or `/doclock world width 4.6` | Set the bottom edge above the marked ground (−2 to 15 yards) or face width (0.5 to 20 yards). |
| `/doclock world pitch 15` or `/doclock world yaw 0` | Set downward tilt (−80 to 80 degrees) or heading offset (−180 to 180 degrees). Both switch back to character tracking. |
| `/doclock world pivot 1.65` | Set the estimated height the camera pivots around (0 to 6 yards). Recalibrate afterward. |
| `/doclock world fov auto` or `/doclock world fov 90` | Estimate field of view from the game viewport and client lens setting or specify a horizontal angle (20 to 150 degrees). This leaves client settings untouched. |
| `/doclock world ref` or `/doclock world ref off` | Choose a specific stationary NPC as a camera reference or release it. |
| `/doclock world off` or `/doclock world on` | Hide or resume the saved sign. |
| `/doclock world clear` | Remove the location and calibration. `/doclock signs clear` affects NPC signs only. |

**Optional manual reference.** Stand at a stationary NPC’s feet, target it with its nameplate visible and type `/doclock world ref`. Step back a few yards and orbit the camera with the NPC in front of you. An optional height in yards, such as `/doclock world ref 2.4`, replaces the default estimate of 2.2 yards to the plate center. In this manual mode the sign hides if that particular spawn’s plate disappears or its coordinates are blocked. Use `/doclock world auto` to release the manual reference and resume automatic tracking.

**Field of view.** Automatic mode uses [Polestar’s Forever camera measurements](https://polestar.guide/docs/contributors/architecture/nav) to approximate the client setting as the diagonal angle of a 16:9 viewport. At the same height, wider displays show more of the scene on either side. The horizontal angle in `world debug` can therefore differ from the client setting. Recalibrate after changing the field of view or pivot height.

**Limits.** This is a perspective overlay. It can show through scenery. Character facing only approximates camera heading, and WoW may return zero for altitude. Slopes, camera collisions, shoulder offsets and shifted nameplates can cause drift. The sign hides beyond 65 horizontal yards, on other world maps, behind the camera or when almost edge-on. It uses the local departure when available and the saved timetable elsewhere. Without a timing it shows **NO TIMING**.

## Commands

| Command | What it does |
| --- | --- |
| `/doclock board` | Toggle the station board. |
| `/doclock screen on` or `/doclock screen off` | Show or hide the screen board near transports. The older `/doclock fallback` command also works. |
| `/doclock map on` or `/doclock map off` | Show or hide the world map departure boards. |
| `/doclock map 85` | Set map boards to 85% without changing their visibility. Accepts 50–150. |
| `/doclock factions on` or `/doclock factions off` | Include or hide opposing-faction routes on the screen, NPC and map boards. |
| `/doclock dockmasters on` or `/doclock dockmasters off` | Show or hide overhead NPC boards. |
| `/doclock world` | Show commands for the [experimental sign at a location](#experimental-sign-at-a-location). |
| `/doclock sign <stop> [all]` | Show the stop over the target. Add `all` for every NPC with the same creature ID. See [Signs over any NPC](#signs-over-any-npc). |
| `/doclock signs` or `/doclock signs clear` | List your signs, or remove them all. |
| `/doclock unsign 2` or `/doclock unsign` | Remove sign 2, or every sign on the target. |
| `/doclock stops` | List the stops with their numbers. |
| `/doclock bind west` or `/doclock unbind west` | Auberdine shortcut: show that pier over the targeted guard, or clear it. Also accepts `north` and `south`. |
| `/doclock replay` | Replay the opening on visible boards using current timing data. |
| `/doclock demo` | Run the labeled sample on visible boards, even when no timing is available. |
| `/doclock settings` | Open the visibility, size, position, sound and sign settings. |
| `/doclock station 85`, `/doclock billboard 115` or `/doclock screen 95` | Set the station, overhead or screen board size by percentage. All accept 50–150. |
| `/doclock anchor -120 85` or `/doclock anchor reset` | Center the screen row 120 units left of center and 85 down from the top, or restore its default position. |
| `/doclock billboard world` or `/doclock billboard screen` | Scale dockmaster boards with distance (default) or use a fixed screen size. |
| `/doclock sound` | Check sound, tick and volume settings. |
| `/doclock sound on` or `/doclock sound off` | Enable or mute board sounds while keeping your tick and volume preferences. |
| `/doclock tick on` or `/doclock tick off` | Enable or mute the countdown click while keeping the selected interval. |
| `/doclock tick 5` or `/doclock tick 1` | Click when the seconds end in 5 or 0, or click every second. A master mute stays in effect. |
| `/doclock volume 60` | Set the board volume to 60%. Values from 0 to 100 round to the nearest 10. |
| `/doclock sound all` | Play the opening, status changes and quiet countdown clicks. This is the default. |
| `/doclock sound board` | Play just the opening and status changes. |
| `/doclock test` | Print a sample countdown in chat. Repeat to cycle through five previews. The sixth call resets the sequence. |
| `/doclock debug` | Show the targeted creature’s ID, map, route, side, timing source and age, plate status and settings. Shows the board sizing mode and estimated camera depth when available, plus the sound level and distance from your character. |
| `/doclock sync` | Show who manages sharing and how many routes use Nauticus or OneForAll estimates. In standalone mode, show local and shared route counts plus messages sent and received this session, including requests. |
| `/doclock sync off` or `/doclock sync on` | Stop or resume standalone sharing and Nauticus imports. Local ride detection and saved countdowns continue. |
| `/doclock offset 26` | Move labels above the plate by 26 UI units. Range 0–100, default 18. |

Offset, minimap position, signs, sound and standalone sharing preferences are saved per character.

## Attendants

| Boarding location | Attendant and creature ID | Destination |
| --- | --- | --- |
| Booty Bay | [Grizzlowe 9559](https://zephras.com/forever/enUS/npc/9559/) | Ratchet |
| Ratchet | [Grimble 9558](https://zephras.com/forever/enUS/npc/9558/) | Booty Bay |
| Steamwheedle Port | [Wharfmaster Steamfizzle 260405](https://www.foreverwiki.net/w/Wharfmaster_Steamfizzle/) | Powderfuse Port |
| Powderfuse Port | [Sadi 260359](https://www.foreverwiki.net/w/Sadi/) | Steamwheedle Port |
| Stormwind Harbor | Idrieth Mossgrove 276318 | Auberdine |
| Auberdine | Thamarian 12656 | Rut’theran Village, Stormwind Harbor, Menethil Harbor |
| Rut’theran Village | Nessa Shadowsong 10118 | Auberdine |
| Anywhere | Any NPC you choose with `/doclock sign` | The stop you pick |
| Southshore | Raul Sweete 276316 | Auberdine, then Menethil Harbor |
| Menethil Harbor | [Don Pompa 12657](https://guide.wow4ever.se/en/npc/12657) | Southshore, then Auberdine |
| Menethil Harbor | [Adam Lind 12658](https://guide.wow4ever.se/en/npc/12658) | Theramore |
| Theramore | [Decedra Willham 12716](https://www.foreverwiki.net/w/Decedra_Willham/) | Menethil Harbor |
| Feathermoon Stronghold | [Jadenvis Seawatcher 3700](https://wowforever.gg/en/atlas/knowledge/npcs/jadenvis-seawatcher-n3700/) | The Forgotten Coast |
| The Forgotten Coast | [Zorbin Fandazzle 14637](https://pullcall.com/forever/db/npc/14637-zorbin-fandazzle) | Feathermoon Stronghold |
| Dalaran | Arcanist Laurain 256306 | Zephras Isle |
| Zephras Isle | High Order Dockmaster 275269 | Dalaran |
| Mulgore, Skywatcher Plateau | Brix Xizzix 262502 | Zephras Isle |
| Zephras Isle | Windshapers Dockmaster 275270 | Mulgore |
| Orgrimmar | [Frezza 9564](https://zephras.com/forever/enUS/npc/9564/) | Undercity |
| Orgrimmar | [Snurk Bucksquick 12136](https://zephras.com/forever/enUS/npc/12136/) | Grom’gol |
| Grom’gol | [Nez’raz 3149](https://zephras.com/forever/enUS/npc/3149/) | Orgrimmar |
| Grom’gol | [Squibby Overspeck 12137](https://zephras.com/forever/enUS/npc/12137/) | Undercity |
| Undercity | [Zapetta 9566](https://zephras.com/forever/enUS/npc/9566/) | Orgrimmar |
| Undercity | [Hin Denburg 3150](https://zephras.com/forever/enUS/npc/3150/) | Grom’gol |

The zeppelin pairings agree with [Blizzard's Classic route guide](https://worldofwarcraft.blizzard.com/en-us/news/23156366) and [Voyager's Forever services](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Data/TransportRoutes.lua). These pairings still need in-game validation. Timing collection and sharing also work at stops without a mapped attendant.

## Adding a verified stop

1. At the pier, verify the attendant and destination through dialogue or direct observation. Target the NPC and use `/doclock debug` to record the creature ID.
2. Find the matching service ID and side in `Paths.lua`. They match [Voyager's public API](https://github.com/realHachiDog/Voyager-Forever/wiki/Public-Lua-API). Use side `a` at `from` and `b` at `to`. A one-way service supports only `a`. An internal path ID is used for synchronization only.
3. In the addon's `Routes.lua`, add an entry to `attendants` following the existing pattern `[9559] = { "boat-bootybay-ratchet", "a" },`. The destination comes from the opposite endpoint. Leave uncertain stops unmapped.
4. Add a mock to `tests/voyager.lua` in the source checkout. After a reload, check the side and destination, then walk out of nameplate range and confirm the billboard disappears.

## Development

To check all 25 stops against OneForAll 6.17.0, set `ONEFORALL_SOURCE` to the OneForAll addon directory containing `MapLandmarks.lua` and `Data/TransportTimes.lua` before running the tests.

To include the Nauticus interoperability test, set `NAUTICUS_SOURCE` to the folder containing [NautComms.lua from 1.5.5](https://github.com/sam-k-taylor/NauticusClassicResurrected/blob/ddef085262519647e8a407fc217c9258c743dcc1/NautComms.lua). The suite runs its encoder against simulated addon and channel receivers.

From the project root, run `npm ci --ignore-scripts`, `npm test` and `.\scripts\Package.ps1`. Node, luaparse and Fengari are development tools only. For the optional cross-addon test, set `VOYAGER_SOURCE` to a local copy of [this Voyager revision](https://github.com/realHachiDog/Voyager-Forever/tree/5e89f60672f9faf30d05f286323771cb73831556) before running the tests. The package script checks the usual Forever client path if present. Use `-ClientExe` to specify another installation. See `VALIDATION.md` in the checkout for remaining live checks.

## Board artwork and audio

The game loads the two supplied TGA textures directly. To rebuild the original cabinet and letter shapes, run `node scripts/GenerateBoard.cjs` with Sharp 0.35.5 available.

The opening roll, status roll and countdown tick use excerpts of [Frankfurt Airport arrivals/departures split-flap board](https://freesound.org/people/iainmccurdy/sounds/546828/) by Iain McCurdy (iainmccurdy), licensed under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).

Dock O’Clock trims the recording, reduces low frequencies, balances the channels, adds fades and adjusts the volume. The opening and status rolls start at 143.654 and 139.805 seconds respectively. The tick is a quieter click from the opening. Each effect has 14 Ogg Vorbis versions for the volume slider and distance adjustments.

To rebuild the 42 Ogg files from the edited preview WAVs, use FFmpeg with libvorbis and run `.\scripts\GenerateSounds.ps1 -WavDirectory <folder> -OutputDirectory <new-folder>`. The source folder must contain `Frankfurt-Opening.wav` and `Frankfurt-Change.wav`. These development inputs are separate from the game installation.

The opening animation and sound levels use the pier points from `Paths.lua` with adjustments for Grizzlowe, Grimble, Sadi, Idrieth Mossgrove, Raul Sweete, Thamarian, Nessa Shadowsong, Don Pompa, Adam Lind, Decedra Willham and the four Skycutter attendants in `Routes.lua`. Locations were checked against QuestieDB Forever 1.1.15 and converted using the Forever map bounds. In Feralas, the overhead boards use [Jadenvis Seawatcher’s recorded position](https://www.wowforeverfriends.org/npcs/3700/) on the island and Zorbin Fandazzle’s on the mainland. The screen countdowns and map markers stay at their respective docks. No Questie installation is required.

## Route data credits

`OneForAll.lua` reads the timetable from Smoergi’s OneForAll Forever at runtime and follows its server clock rollover. OneForAll 6.17.0 credits Cloverdev’s Azeroth Tripview 1.16.3 for that timetable. Neither addon is bundled.

`NauticRoutes.lua` uses platform offsets and cycle lengths derived from [Nauticus Classic Resurrected 1.5.5](https://github.com/sam-k-taylor/NauticusClassicResurrected/blob/ddef085262519647e8a407fc217c9258c743dcc1/data.lua). `NauticWire.lua` reads its KWN4 messages using the protocol in [NautComms.lua](https://github.com/sam-k-taylor/NauticusClassicResurrected/blob/ddef085262519647e8a407fc217c9258c743dcc1/NautComms.lua), including Mikk’s StringHash. Copyright © 2020 psynct. The MIT license is in `NauticusLicense.txt`.

`Paths.lua` adapts the boat, zeppelin and Skycutter timing and position data from HachiDog's [Voyager: Forever 1.0.3](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Data/TransportRoutes.lua), which credits CMaNGOS and Polestar. The adaptation retains stop measurements, derives departure headings and omits full trajectories. The GPLv3 terms for that material are in `COPYING.txt`. The sharing rules in `Sync.lua` and `Ledger.lua` are ported from Voyager’s [GossipEngine](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/GossipEngine.lua), also GPLv3. All runtime Lua source is included in the ZIP.
