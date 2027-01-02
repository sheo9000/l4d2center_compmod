# CompMod v2.5

CompMod is L4D2Center’s competitive Versus configuration for Left 4 Dead 2.

Install it on top of [L4D2-Competitive-Rework](https://github.com/SirPlease/L4D2-Competitive-Rework).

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

Compared with [ZoneMod 2.9.2b](https://github.com/SirPlease/L4D2-Competitive-Rework/blob/19c5021cc3de2d9d05ee004663f308e03364d4d9/cfg/cfgogl/zonemod/shared_settings.cfg#L309-L327), CompMod’s Uzi deals more damage per bullet and has a longer range, but loses damage faster over distance and takes longer to reload. The silenced SMG deals less damage up close and retains more damage over distance. Both SMGs gain less spread per shot.

| Setting | ZoneMod Uzi | CompMod Uzi | ZoneMod silenced SMG | CompMod silenced SMG |
| --- | ---: | ---: | ---: | ---: |
| Damage per bullet | 20 | 22 | 27 | 25 |
| Added spread per shot | 0.22° | 0.20° | 0.30° | 0.25° |
| Damage retained per 500 Source units | 83% | 79% | 65% | 81% |
| Maximum range (Source units) | 2,000 | 2,500 | 2,200 | 2,200 |
| Reload time | 1.7 s | 1.9 s | 2.24 s | 2.24 s |

The silenced SMG has higher sustained DPS up close in both mods. With reload time included, the Uzi overtakes it at about 284 Source units in ZoneMod and 381 in CompMod.

![Sustained DPS including reloads for the Uzi and silenced SMG in ZoneMod (dashed lines) and CompMod (solid lines).](docs/smg-dps.svg)

The graph assumes you stand still, aim at the torso and fire each 50-round magazine until empty. It divides the expected damage per magazine by 3.125 seconds of firing plus a full reload. Damage is averaged across nine infected types, with misses counting as zero.

ZoneMod includes the MP5 in its SMG pool and uses it as the default replacement for the Desert Rifle. CompMod replaces MP5 spawns with silenced SMGs and Desert Rifles with Uzis. Map filters can allow either CompMod SMG.

## Behavior of common infected

The [CI pathing extension](addons/sourcemod/scripting/extensions/ci_pathing/extension.cpp) makes common infected avoid active map fires, including scripted fires. If fire blocks every route, commons may wait at the edge until the flames go out.

Molotovs and gas cans are unaffected.

## Map fixes

- **[Diescraper Redux, map 4](cfg/stripper/compmod/maps/l4d2_diescraper4_top_361.cfg)**
  - When a Tank spawns on the helipad, the wind stops for at least 8 seconds, giving the Tank time to get off the pad.
  - Invisible barriers above the sloped glass prevent stuck Tanks from being teleported outside the map. The barriers block survivors and special infected but let bullets pass through.
- **[Front of Survivors, map 4](cfg/stripper/compmod/maps/fos1m4_moors.cfg)** — An invisible barrier prevents survivors from crouching under the fence to enter the large field. Infected, bullets, and objects can still pass through the gap.

## Credits

The CompMod configuration is adapted from ZoneMod by Sir, with contributions from Visor, Jahze, ProdigySim, Vintik, CanadaRox, Blade, Tabun, Jacob, Forgetest, and A1m. The configuration is licensed under CC BY-SA.
