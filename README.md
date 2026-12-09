# CompMod v2.3

CompMod is L4D2Center’s competitive Versus configuration for Left 4 Dead 2.

Install it on top of [L4D2-Competitive-Rework](https://github.com/SirPlease/L4D2-Competitive-Rework).

## Scoring

Each survivor’s bonus depends on three things.

- Current health counts at face value, including temporary HP.
- Carrying pills adds 50 HP.
- Each remaining incap adds 30 HP.

A survivor starts with 100 HP, pills and two remaining incaps, for a total of 210 HP. A black-and-white survivor with 210 temporary HP and no pills would have the same bonus.

Taking damage, using pills and getting incapped have no separate penalties. The bonus changes as your health, inventory and remaining incaps change. This includes temporary HP bleeding away over time.

## Tank frustration

ZoneMod freezes Tank frustration for 4 seconds every time survivors retreat 7% of the map. CompMod grants 1 second per 220 flow units, so the same retreat distance earns the same freeze time on every map. This effectively stops Tank frustration from draining while survivors keep retreating at full green-health speed.

Each threshold counts once per fight, even if another Tank spawns or changes hands. Once all Tanks are dead, the next Tank starts a new fight with fresh thresholds.

Install the included `l4d2_tankrage` plugin and translation file after Competitive Rework. CompMod sets `l4d2_tankrage_distance` to `220` and `l4d2_tankrage_freezetime` to `1.0`. Leaving distance at its default of `0` keeps ZoneMod's original Tank handling and percentage rule using `l4d2_tankrage_flowpercent`.

## Smoker

Smoker damage applies gradually, -1 HP every 0.2 seconds instead of -5 HP every second.

After one second of dragging, the Smoker deals 5 HP. If choking starts before that hit, the Smoker skips it for the rest of the grab and deals 1 HP after 0.2 seconds of choking.

After either opening, damage continues at 1 HP every 0.2 seconds, even when switching between dragging and choking.

The infected team gets a hit notification on the first damage tick of each grab and at most once per second afterward. This doesn't match the real tick frequency, to avoid ugly sound spam.

CompMod includes a modified `l4d2_smoker_drag_damage_interval` plugin. Install it after Competitive Rework. Set `tongue_damage_sound_interval` to the minimum number of seconds between notifications. CompMod uses `1.0`. The plugin default of `0` shows every hit.

## SMGs

CompMod keeps the silenced SMG, Pump and Chrome settings from ZoneMod 2.9–2.9.1b. The Uzi gains less spread per shot (0.20° instead of 0.22°) and retains slightly more damage every 500 Source units (79% instead of 78%).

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

## Credits

The CompMod configuration is adapted from ZoneMod by Sir, with contributions from Visor, Jahze, ProdigySim, Vintik, CanadaRox, Blade, Tabun, Jacob, Forgetest, and A1m. The configuration is licensed under CC BY-SA.
