# Dock O’Clock | Codex implementation brief

Build a World of Warcraft: Forever addon that shows a boat or zeppelin’s **destination and countdown above the NPC who serves that route**. A player walking onto a pier should know where to stand and whether to board without targeting anyone, opening a map, or typing a command.

Use **Dock O’Clock** as the working title and `DockOClock` as the folder and code name. Implement the addon, run the available tests, and return an installable ZIP with a short validation report. Work with the existing repository conventions if present.

## What the player sees

In Booty Bay, Grizzlowe’s nameplate gains two centered lines. The first says **Ratchet**. The second changes as the ship arrives and leaves. Standing at Ratchet, Grimble should show **Booty Bay** instead.

| Situation | Second line | Color |
|---|---|---|
| Waiting for the ship | Arrives in 1:24 | Gold |
| Ship at this pier | Board now · Leaves in 0:38 | Green |
| Just missed it | Departed · Next in 4:12 | Red for 5 seconds |
| Timing unavailable | Waiting for timing | Muted gray |

Times are illustrative. Format seconds as `m:ss`. Show “Departed” only after observing a boarding-to-waiting transition at that same stop. Skip it on login, reload, a data gap or a route change. Prefix an older estimate with `~` and avoid an unqualified boarding instruction when timing is stale.

- Keep text readable against water and sky with a thin dark outline. Use wording as well as color. Preserve the NPC’s name, title, health bar and click area.
- The text should follow the visible nameplate when the camera moves. Hide it immediately when the plate disappears or changes owner.
- Where there is no usable plate, show a compact on-screen list of nearby departures. Use a proposed 100-yard entry radius and 115-yard exit radius to prevent flicker. Remove each fallback row when its plate is available. Close the list when the player leaves. Include all relevant nearby piers at a shared dock.
- Keep routine operation silent. Leave the player’s nameplate preferences and Voyager settings untouched.

## Timing integration

Target Forever 1.60.1, interface `16001`. Check the installed build before packaging. Use [Voyager: Forever](https://www.curseforge.com/wow/addons/voyager-forever) as the timing provider for the first release. It derives estimates from route schedules and observations. Keep Voyager separately installed and declare `## OptionalDeps: VoyagerForever` so Dock O’Clock can still load diagnostics when Voyager is absent.

**Important correction to the earlier example.** In Voyager 1.0.3, `GetNextArrival` returns **six Lua values**. Its README example implies a table. The implementation can also return numeric placeholder times when `isTimed` is false. Always check that flag first.

```lua
-- Example after confirming that Voyager API v1 is available.
local api = _G.VoyagerForeverAPI
local arrival, departure, timed, tier, routeId, age =
    api:GetNextArrival("boat-bootybay-ratchet", "a")
```

1. At login check the API object, methods and `api:GetAPIVersion()`. If unavailable or incompatible, give one actionable message, disable live timers and retain preview and diagnostics. Never invent a schedule.
2. Use `api:GetAllServices()` to validate service IDs and directions. Side `"a"` means waiting at the first endpoint, `"b"` at the other. Respect one-way services. The returned `routeId` identifies an internal path and cannot substitute for the service ID.
3. Query `api:GetNextArrival(serviceId, side)` once per active stop each second. For a timed result, positive arrival means waiting. Zero arrival with positive departure means boarding **at that stop**. At zero departure, clear the boarding prompt and refresh. With missing, invalid or untimed data, clear previous numbers immediately. Treat ages of 2,700 seconds or more as stale, consistent with Voyager 1.0.3.
4. Use `api:GetLocalDepartures()` for proximity and fallback rows. Filter to boats and zeppelins by kind and distance. Check the installed version for field changes. Refresh on zone changes and periodically as the player moves. Avoid per-frame scans. Voyager’s timetable and calibration callbacks can trigger an immediate refresh.
5. Isolate Voyager calls in one module. Keep timing logic, route mappings and rendering separate. Leave schedule calibration, peer messaging, map icons, trams and flight tracking to Voyager.

## First NPC mappings

These are starting points from Forever player sightings and NPC dialogue, cross-checked against Voyager’s service definitions. Verify them in the live client. The NPC links lead to the underlying records.

| NPC and creature ID | Boarding location | Display destination | Voyager service ID | Side |
|---|---|---|---|---|
| [Grizzlowe · 9559](https://zephras.com/forever/enUS/npc/9559/) | Booty Bay | Ratchet | `boat-bootybay-ratchet` | a |
| [Grimble · 9558](https://zephras.com/forever/enUS/npc/9558/) | Ratchet | Booty Bay | `boat-bootybay-ratchet` | b |
| [Frezza · 9564](https://zephras.com/forever/enUS/npc/9564/) | Orgrimmar tower | Undercity | `zeppelin-orgrimmar-undercity` | a |
| [Snurk Bucksquick · 12136](https://zephras.com/forever/enUS/npc/12136/) | Orgrimmar tower | Grom’gol | `zeppelin-orgrimmar-gromgol` | a |
| [Nez’raz · 3149](https://zephras.com/forever/enUS/npc/3149/) | Grom’gol | Orgrimmar | `zeppelin-orgrimmar-gromgol` | b |

Keep mappings in an editable data file keyed by creature ID and stop. Add other verified boat and zeppelin attendants as evidence permits. Use the fallback for unmapped stops, including Stormwind Harbor to Auberdine until its attendant is verified. Never assign a route to an arbitrary nearby NPC.

## Nameplate implementation

- Handle `NAME_PLATE_UNIT_ADDED` and `NAME_PLATE_UNIT_REMOVED`. Reconcile existing plates on entering the world and after reload. Use `C_NamePlate.GetNamePlateForUnit(unitToken)` to locate an accessible plate.
- Read `UnitGUID(unitToken)` only when permitted. Guard secret values with `issecretvalue` when available before comparing, parsing or logging. For a readable Creature GUID, extract the sixth field as the numeric NPC ID. Allow neutral shipmasters. Cross-check the stop against the player’s location.
- Anchor an addon-owned, mouse-transparent frame with two `FontString` objects above the plate. Reuse frames. Clear anchors, bindings and text before recycling. Skip forbidden plates and fall back safely if a token changes, a GUID is restricted or no plate is visible.
- Provide `/doclock test` to cycle clearly labeled mock states without traveling, and `/doclock debug` for the targeted NPC’s readable ID, map, service, side, data age and provider status. Keep preview data separate from live data. Support a vertical offset and fallback toggle saved across reloads.

## Acceptance checks

| Test | Expected result |
|---|---|
| Mock `84, 122, true` then `0, 38, true` | Arrival 1:24 changes to boarding with 0:38 left. |
| Mock `68, 83, false`, missing data or stale data | No false live countdown or green boarding instruction. |
| Walk between the two Orgrimmar masters | Each shows its own destination. Both can appear simultaneously. |
| Visit both ends of Booty Bay–Ratchet | Destination reverses and timing matches the correct side in Voyager. |
| Hide friendly plates, pan away, leave range, then return | Fallback appears only when needed. No duplicate or orphaned labels. |
| Reload, change zones, reuse a unit token or disable Voyager | No Lua errors, unrelated NPC labels or frozen countdowns. |

Deliver the Lua source, TOC, README, mock tests and `DockOClock.zip`. Extracting the ZIP under `World of Warcraft\_forever_\Interface\AddOns\` must produce exactly one `DockOClock\DockOClock.toc` path. Document the Voyager dependency, friendly NPC plate setting, commands and how to add a verified stop. Report tests run, remaining in-game checks and coverage gaps separately. Do not claim client testing unless it was performed.

## Implementation references

- [Voyager API guide](https://github.com/realHachiDog/Voyager-Forever/wiki/Public-Lua-API) and the reviewed [API implementation](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/PublicAPI.lua), [timing engine](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Core/TransitEngine.lua) and [service definitions](https://github.com/realHachiDog/Voyager-Forever/blob/5e89f60672f9faf30d05f286323771cb73831556/Data/TransportRoutes.lua).
- [Nameplate API](https://warcraft.wiki.gg/wiki/API_C_NamePlate.GetNamePlateForUnit), [UnitGUID restrictions](https://warcraft.wiki.gg/wiki/API_UnitGUID) and [NameplateTitles](https://www.curseforge.com/wow/addons/nameplatetitles), a Forever example of adding text to a nameplate.
