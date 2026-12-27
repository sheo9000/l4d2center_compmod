# CompMod v2.5

CompMod is L4D2Center’s competitive Versus configuration for Left 4 Dead 2.

Install it on top of [L4D2-Competitive-Rework](https://github.com/SirPlease/L4D2-Competitive-Rework).

## Scoring

CompMod calculates the same bonus as ZoneMod. It applies the bonus through the defib penalty to avoid rounding down to a multiple of four.

## Tank frustration

ZoneMod freezes Tank frustration for 4 seconds every time survivors retreat 7% of the map. CompMod grants 1 second per 210 flow units, so the same retreat distance earns the same freeze time on every map. This effectively stops Tank frustration from draining while survivors keep retreating at full green-health speed.

Install the included `l4d2_tankrage` plugin and translation file after Competitive Rework. CompMod sets `l4d2_tankrage_distance` to `210` and `l4d2_tankrage_freezetime` to `1.0`. Leaving distance at its default of `0` keeps ZoneMod's original Tank handling and percentage rule using `l4d2_tankrage_flowpercent`.

## Smoker

Smoker damage applies gradually, -1 HP every 0.2 seconds instead of -5 HP every second.

After one second of dragging, the Smoker deals 5 HP. If choking starts before that hit, the Smoker skips it for the rest of the grab and deals 1 HP after 0.2 seconds of choking.

After either opening, damage continues at 1 HP every 0.2 seconds.

The infected team gets a hit notification on the first damage tick of each grab and at most once per second afterward. This doesn't match the real tick frequency, to avoid ugly sound spam.

CompMod includes a modified `l4d2_smoker_drag_damage_interval` plugin. Install it after Competitive Rework. Set `tongue_damage_sound_interval` to the minimum number of seconds between notifications. CompMod uses `1.0`. The plugin default of `0` shows every hit.

## SMGs

CompMod keeps the silenced SMG, Pump and Chrome settings from ZoneMod 2.9–2.9.1b. Uzi was slightly buffed.
The Uzi gains less spread per shot (0.20° instead of 0.22°) and retains slightly more damage every 500 Source units (79% instead of 78%).

The silenced SMG deals more damage up close. When firing continuously while standing still, the Uzi’s tighter spread gives it higher estimated DPS beyond about 600 Source units.

| Setting | Uzi | Silenced SMG |
| --- | ---: | ---: |
| Damage per bullet | 22 | 25 |
| Added spread per shot | 0.20° | 0.25° |
| Base damage retained per 500 Source units | 79% | 81% |
| Maximum range (Source units) | 2,500 | 2,200 |
| Reload time | 1.9 s | 2.24 s |

![Estimated DPS by distance, excluding reloads. The Uzi overtakes the silenced SMG at about 607 Source units.](docs/smg-dps.svg)

The graph averages a full magazine aimed at the torso across nine infected types. Misses count as zero damage.

CompMod replaces MP5 spawns with silenced SMGs. The default replacement for the Desert Rifle is the Uzi, but map filters can allow either SMG.

## Behavior of common infected

The [CI pathing extension](addons/sourcemod/scripting/extensions/ci_pathing/extension.cpp) makes common infected avoid active map fires, including scripted fires. If fire blocks every route, commons may wait at the edge until the flames go out.

Molotovs and gas cans are unaffected.

## Map fixes

- **[Fatal Freight, map 4](cfg/stripper/compmod/maps/l4d2_ff04_plant.cfg)** — The event door disappears 3 seconds after survivors press the button, so a stuck door can’t block the route.
- **[Diescraper Redux, map 4](cfg/stripper/compmod/maps/l4d2_diescraper4_top_361.cfg)**
  - When a Tank spawns on the helipad, the wind stops for at least 8 seconds, giving the Tank time to get off the pad.
  - Invisible barriers above the sloped glass prevent stuck Tanks from being teleported outside the map. The barriers block survivors and special infected but let bullets pass through.
- **[Front of Survivors, map 4](cfg/stripper/compmod/maps/fos1m4_moors.cfg)** — An invisible barrier prevents survivors from crouching under the fence to enter the large field. Infected, bullets, and objects can still pass through the gap.

## Credits

The CompMod configuration is adapted from ZoneMod by Sir, with contributions from Visor, Jahze, ProdigySim, Vintik, CanadaRox, Blade, Tabun, Jacob, Forgetest, and A1m. The configuration is licensed under CC BY-SA.
