# Dock O’Clock 0.4.3

Walk up to a pier or zeppelin tower in World of Warcraft: Forever. The destination and countdown appear above the attendant’s visible nameplate. You don't need to target them. When the plate disappears, so does the billboard. Click the minimap watch to see departures across the world.

## Install

**Dock O’Clock works on its own.** It targets Forever 1.60.1, interface 16001.

1. Extract `DockOClock.zip` into `World of Warcraft\_forever_\Interface\AddOns\`. Check for `AddOns\DockOClock\DockOClock.toc`.
2. Start the game and enable Dock O’Clock in the AddOns list. For an update, try `/reload`. If the client misses new addon files, fully exit WoW and reopen it.

## Station board

**Left-click the pocket watch on the minimap** or type `/doclock board` to open or close the departures board. Drag the watch around the minimap or drag the board to move it. Press Escape to close. Right-click the watch for board size and sound settings. If you leave the board open during a crossing, it returns in the same position after the loading screen with current countdowns. Closing it keeps it closed.

Every known boat, zeppelin and Dalaran Skycutter departure appears in order of time left **until departure**, including both ends of a crossing and each stop on a circuit. When a departure moves down the list, every row that changes service flips to its new destination and time. They share one roll sound. The clock at the top shows realm time. Green means the timetable predicts boarding. A gray tilde marks an unconfirmed estimate. The list also includes other factions’ services and stops without mapped attendants.

Use **Friendly**, **Neutral** and **Hostile** at the bottom of the board to choose which routes appear. Friendly and neutral routes are shown, and routes for the other faction start hidden. These choices are saved per character. Check **Show untimed routes** to see every departure in the selected groups. This option starts off and is saved per character. Stops without a timing appear below the countdowns as **NO TIMING --:--**. When a new ride, another player or Voyager supplies a timing, the rows update and move into departure order automatically.

## Seeing the billboard

Approach the shipmaster until the game makes the nameplate available. A name-only ElvUI plate works even with the health bar hidden. The billboard follows the visible name or the base plate. WoW and your nameplate addon control how far away the plate appears. Dock O’Clock leaves those settings alone.

If a billboard is missing, target the shipmaster and type `/doclock debug`. In Booty Bay look for NPC 9559, side a and an attached nameplate. If you see **no target plate**, move closer. A floating world name on its own gives the addon no frame to follow.

The destination and status roll into place over 2.75 seconds on approach. Turn the camera away and back while standing still and the current time appears immediately and quietly. Walk away until the attendant’s plate disappears or fades, then come back to see the opening again. You can stay within the dock’s 115-yard timing area.

A new status takes 2.15 seconds. Each second, just the changing digits flip in 145 milliseconds. The mechanical sounds use the game's sound effects channel.

**Try it at the pier.** With a board visible, type `/doclock demo` to see a 13-second countdown and boarding example. The destination reads **DEMO ONLY** throughout. The real board returns automatically or immediately with `/doclock replay`. Sample times stay on the display and never enter observation history or sharing.

## Board size and sound settings

Type `/doclock settings` or go to **Settings → AddOns → Dock O’Clock**. Changes are saved per character. Use **Test roll** and **Test tick** to listen at close range anywhere.

- **Station board size** and **Overhead board size** adjust independently from 50% to 150% in 5% steps. Both start at 100%. The station board automatically shrinks to fit your screen when needed.
- **Play board sounds** mutes or restores all sounds while keeping the other selections.
- **Play countdown ticks** controls the countdown click. Uncheck it to keep just opening and status rolls.
- **Only tick on 5 and 0** clicks when the displayed seconds end in 5 or 0, including the change to a new minute. The station board follows the first departure in the list. The digits still flip every second. The default is one click per second.
- **Board volume** ranges from 0% to 100% in 10% steps. The default of 100% matches the original recordings. Each audible step changes the gain by 3 dB. Zero mutes playback.

**Sound gets quieter with distance.** Within 10 yards you hear the selected volume. From over 10 through 28 yards it drops by 6 dB, and beyond 28 yards it drops by 12 dB. Each clip uses its starting level until it ends or you mute it. The addon leaves WoW’s volume sliders alone.

Distance is measured horizontally from your character to the attendant’s mapped position. For signs over other NPCs or when your position is unavailable, the addon tries the NPC’s interaction ranges outside combat. The station board and billboards without distance information use the selected close-range level.

## Getting the first countdown

Dock O’Clock asks other players for missing times shortly after login and when you reach a dock. While it waits, it uses the last saved timing for that route on your realm. **NO TIMING** means the route has no usable live or saved observation. A route's repeating schedule alone cannot tell you where its vessel is right now.

To teach it the route yourself, **stand still on deck for at least three seconds before departure and stay still for the first 12–15 seconds underway**. The addon compares your movement with the vessel’s departure direction and acceleration. One successful ride sets the clock for every stop on that route. Walking around, jumping, combat or restricted position data can interrupt detection.

**Dalaran ↔ Zephras Isle** uses the Alliance Skycutter at Valanaar Skydocks. In standalone mode you can also wait close to Arcanist Laurain in Dalaran or the High Order Dockmaster on Zephras Isle. Dock O’Clock can learn a fresh timing when it hears that attendant’s English arrival announcement for this route. Both directions use the same observation.

**Confirmed countdowns keep running indefinitely.** Dock O’Clock saves the last known timing for each boat or zeppelin route on your realm. It recalculates the countdown from server time, even after a reload or days offline. A new ride corrects the clock immediately. If a server restart changes a schedule, the old prediction can be wrong until a correction arrives.

Type `/doclock sync` after a ride to check your local route count. Target the attendant and use `/doclock debug` to see how old the observation is.

## Sharing

**Standalone sharing is on by default.** Dock O’Clock exchanges sightings with other Dock O’Clock and [Voyager: Forever 1.0.3](https://www.curseforge.com/wow/addons/voyager-forever) users through guild, party, raid, instance group and nearby channels. It also sends your rides and requests to up to eight Battle.net friends online in WoW. These messages do not appear in chat. Type `/doclock sync off` to disable standalone sharing and keep learning from your own rides.

When you log in or reach a pier without timing, Dock O’Clock asks for every route missing a fresh, confirmed time. **Both addons exchange new rides over Battle.net.** Dock O’Clock can also answer requests from friends and groups. [Voyager 1.0.3 answers requests](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/GossipEngine.lua#L552-L591) through guild and nearby channels only.

Dock O’Clock passes on confirmed times under 45 minutes old. A nearby announcement allows up to three more relays. Hearing two other players announce the same time cancels a pending public repeat. If you reach another pier without hearing a relay of your ride, Dock O’Clock can repeat it there once.

Messages carry a route code, cycle offset, age and a short origin hash. Battle.net messages also name the realm ruleset, so that, for example, PvP and normal realms stay apart. The payload excludes player coordinates and names, although WoW identifies the sender to recipients. Public messages are limited to one every three minutes and six an hour. Traffic limits can delay delivery, especially after a nearby request.

In standalone mode, your own ride takes priority for **10 minutes** over guild members and Battle.net friends, and **45 minutes** over other players. After each window, a newer confirmed report can correct the countdown. A public or group correction needs two different senders with independent origins whose times agree within five seconds. A single report can provide a gray estimate for a route that lacks a confirmed time. It cannot replace a confirmed countdown.

If a compatible Voyager is also enabled on your character, Dock O’Clock uses Voyager’s API for timing and leaves observation and sharing to Voyager. This prevents duplicate broadcasts. Use Voyager’s sharing settings in that case. Dock O’Clock saves the cycle offsets available through Voyager’s `GetRouteState` so its board can keep counting if Voyager drops the sighting. These imported times stay out of standalone broadcasts.

## Reading the countdown

| Example | Meaning |
| --- | --- |
| **ARRIVES IN 01:24** | Gold. Wait at this pier. |
| **BOARD NOW 00:38** | Green. The schedule predicts 38 seconds left at this pier. Dock O’Clock cannot see the vessel itself. |
| **DEPARTED 04:12** | Red for five seconds after an observed departure. The clock shows time to the next arrival. |
| **NO TIMING --:--** | Gray. No usable time is available. |
| **LEAVES IN ~00:38** | Gray. The sighting is unconfirmed. A tilde also marks estimated arrivals. |

Dock O’Clock checks neutral and faction-appropriate boats, zeppelins and the Dalaran Skycutter within 100 yards. A stop stays active through 115 yards to prevent flicker. At Stormwind Harbor and Auberdine, the range check includes both the attendant and the ship’s boarding point. The nameplate can have a shorter range. The Mulgore Skycutter, trams and flights are outside this addon.

## Auberdine piers

Thamarian shows three boards at the junction. The Stormwind ship docks about 150 yards away at the west pier. The south boat continues to Southshore after Menethil. Target Thamarian and type `/doclock debug` to check all three times.

## Signs over any NPC

You can put a departure board over **any NPC, anywhere**, for any stop. Target the NPC and type `/doclock sign` followed by the stop:

| Command | What it does |
| --- | --- |
| `/doclock sign` | At a dock, show the nearest stop over the target. |
| `/doclock sign ratchet` | Show the departure to Ratchet. Part of a stop's name works too, such as `orgrimmar to undercity`. |
| `/doclock sign 12` | Use stop 12 from `/doclock stops`. |
| `/doclock sign ratchet only` | Show it over this one NPC only. Use this for guards and other NPCs that share an ID. |

Without `only`, the sign appears over every NPC with that creature ID. Add more than one sign to the same NPC and the boards stack. Away from the dock, a sign uses the saved timing for its route, the same as the station board.

Manage the list with `/doclock signs`, `/doclock unsign 2` (remove sign 2), `/doclock unsign` (remove the target's signs) and `/doclock signs clear`. The list is also in `/doclock settings`, where `<` and `>` change a sign's stop and **Remove** or **Clear all** delete signs. Signs are saved per character. A sign limited to one NPC uses its individual ID, so select it again if that ID changes after a respawn.

The old Auberdine commands still work. `/doclock bind west` (or `north`, `south`) puts that pier's sign over the targeted guard only, and `/doclock unbind west` removes it. Earlier guard picks become signs automatically.

## Commands

| Command | What it does |
| --- | --- |
| `/doclock board` | Toggle the station board. |
| `/doclock sign <stop>` | Put a board for that stop over the targeted NPC. Add `only` for this one NPC. See [Signs over any NPC](#signs-over-any-npc). |
| `/doclock signs` or `/doclock signs clear` | List your signs, or remove them all. |
| `/doclock unsign 2` or `/doclock unsign` | Remove sign 2, or every sign on the target. |
| `/doclock stops` | List the stops with their numbers. |
| `/doclock bind west` or `/doclock unbind west` | Auberdine shortcut: show that pier over the targeted guard, or clear it. Also accepts `north` and `south`. |
| `/doclock replay` | Replay the opening on visible boards using current timing data. |
| `/doclock demo` | Run the labeled sample on visible boards, even when no timing is available. |
| `/doclock settings` | Open the board size sliders, sound controls and test buttons. |
| `/doclock station 85` or `/doclock billboard 115` | Set the station or overhead size by percentage. Both accept 50–150. |
| `/doclock sound` | Check sound, tick and volume settings. |
| `/doclock sound on` or `/doclock sound off` | Enable or mute board sounds while keeping your tick and volume preferences. |
| `/doclock tick on` or `/doclock tick off` | Enable or mute the countdown click while keeping the selected interval. |
| `/doclock tick 5` or `/doclock tick 1` | Click when the seconds end in 5 or 0, or click every second. A master mute stays in effect. |
| `/doclock volume 60` | Set the board volume to 60%. Values from 0 to 100 round to the nearest 10. |
| `/doclock sound all` | Play the opening, status changes and quiet countdown clicks. This is the default. |
| `/doclock sound board` | Play just the opening and status changes. |
| `/doclock test` | Print a sample countdown in chat. Repeat to cycle through five previews. The sixth call resets the sequence. |
| `/doclock debug` | Show the targeted creature’s ID, map, route, side, timing source and age, plate status and settings. For an active stop, show the sound level and estimated distance when available. |
| `/doclock sync` | Show who manages sharing. In standalone mode, show local and shared route counts plus messages sent and received this session, including requests. |
| `/doclock sync off` or `/doclock sync on` | Stop or resume standalone sending and receiving. Local ride detection and saved countdowns continue. |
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
| Anywhere | Any NPC you choose with `/doclock sign` | The stop you pick |
| Southshore | Raul Sweete 276316 | Auberdine, then Menethil Harbor |
| Dalaran | Arcanist Laurain 256306 | Zephras Isle |
| Zephras Isle | High Order Dockmaster 275269 | Dalaran |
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

From the project root, run `npm ci --ignore-scripts`, `npm test` and `.\scripts\Package.ps1`. Node, luaparse and Fengari are development tools only. For the optional cross-addon test, set `VOYAGER_SOURCE` to a local copy of [this Voyager revision](https://github.com/realHachiDog/Voyager-Forever/tree/5e89f60672f9faf30d05f286323771cb73831556) before running the tests. The package script checks the usual Forever client path if present. Use `-ClientExe` to specify another installation. See `VALIDATION.md` in the checkout for remaining live checks.

## Board artwork and audio

The game loads the two supplied TGA textures directly. To rebuild the original cabinet and letter shapes, run `node scripts/GenerateBoard.cjs` with Sharp 0.35.5 available.

The three sound effects in this local test build are edited excerpts of the supplied Frankfurt Airport split-flap recording credited to Iain McCurdy. The opening and status rolls start at 143.654 and 139.805 seconds respectively. The countdown uses one quieter click from the opening. Each effect has 14 levels that combine the slider and distance adjustments. Redistribution terms for the recording have yet to be verified.

To rebuild the 42 Ogg files from the edited preview WAVs, use FFmpeg with libvorbis and run `.\scripts\GenerateSounds.ps1 -WavDirectory <folder> -OutputDirectory <new-folder>`. The source folder must contain `Frankfurt-Opening.wav` and `Frankfurt-Change.wav`. These development inputs are separate from the game installation.

The opening animation and sound levels use the pier points from `Paths.lua` with adjustments for Grizzlowe, Grimble, Sadi, Idrieth Mossgrove, Raul Sweete, Thamarian and the two Skycutter attendants in `Routes.lua`. Locations were checked against QuestieDB Forever 1.1.15 and converted using the Forever map bounds. No Questie installation is required.

## Route data credits

`Paths.lua` adapts the boat, zeppelin and Skycutter timing and position data from HachiDog's [Voyager: Forever 1.0.3](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Data/TransportRoutes.lua), which credits CMaNGOS and Polestar. The adaptation retains stop measurements, derives departure headings and omits full trajectories. The GPLv3 terms for that material are in `COPYING.txt`. The sharing rules in `Sync.lua` and `Ledger.lua` are ported from Voyager’s [GossipEngine](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/GossipEngine.lua), also GPLv3. All runtime Lua source is included in the ZIP.
