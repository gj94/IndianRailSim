# Loading in the new lines' regions (6 December 2026)

R107's start of V016 (3 km beyond Coimbatore Junction) took about 190 s in the packaged
game, the loading screen showing 6 of 144 nearby sections ready after 155 s. R106 took
88 s. This note records what that was and what the regional scenery costs.

## What the 150 seconds were: the missing elevation, not the regional code

R106 and R107 shipped without the new lines' 32 m elevation tiles
(`data/routes/kerala_palakkad|kerala_nilambur|kerala_guruvayur/elevation/*.bin` were not in the
export filter; fixed in d51beab2, and 4e7d57da makes `GeoData.height_at` fall back to the
horizon's grid where a tile is missing). In the package the ground beside the new lines
was at 0 m while the railway kept its surveyed height (about 420 m at Coimbatore), and
the earthworks graded from the formation down to sea level.

Measured headless (`tools/profile_regional_tiles.gd`, one tile beside the V016 start,
`tile:(139,-229)`, built on one thread):

| | whole tile | terrain stage | buildings and roads |
|---|---|---|---|
| from source (elevation present) | 10.1 s | 2.8 s | 3.5 s |
| as packaged (`--geo-script=` with the 32 m tiles hidden) | 61.1 s | 48.4 s | 7.4 s |

Six times the work in every tile near the start: the stage the loading screen waited on.
The regional code is a few per cent of a tile there and the same in both cases.

## What the regional code costs

The suspected one-time work is small: `scenery_regions.gd` reads the line files and
`ghat.json` in 65-100 ms (once, under its lock; afterwards 0.15 ms a call), `ghat_data.gd`
and `industry_view.gd` read `ghat.json` once each. `game/regional_warmup.gd` now reads all
three on a pool thread while the railway and world view are set up (one call in
`game/main.gd`), so no builder waits for them.

Per tile, with the regional switches on and off (`TRAIN_GAME_OLD_FLORA=1 TAMIL_LOOK_OFF=1
TRAIN_GAME_NO_GHAT_WORKS=1`), the first six tiles at the V016 start: 28.2 s on, 31.9 s off
(noise: the stages the regional code adds, `Flora.field` 4 ms, industry 4 ms, the forest
fill 30-230 ms, are about 2 % of a Coimbatore tile). Coimbatore's tiles are expensive
(1-11 s from source) because of OSM's dense city (`_building`) and the terrain, as dense
coast towns are: Kollam's tiles took 6-17 s in the same tool.

One regional hot spot was found and removed: in the ghat the elephant-proof trench looks
for a clear line 8 m wide (`elephant_works.gd`), and the vegetation clearance's `clear()`
asserts a radius of at most 6 m. From source every such test was a failed assertion, an
error and a backtrace: 1280 of them made `tile:(126,-202)` near Ettimadai take 18 s (the
ghat works 14.2 s of it). `ghat_works.track_clear` now runs the same test without the
assertion for wide radii: 0.12 s, the tile 4.1 s. A release build strips assertions, so the
package already built what it builds now; from source the failed assertion had broken
the trench up (136 m in that tile, 524 m now, as in the package).

## In the game

From source, with the elevation, 6 December 2026, nobody else on the PC:
`-- --service=V016 --ui-tour=.local/newday-ui/v016/tour.txt` printed "journey ready after
65.9 s" (R106: 87.7 s).

## The tool

```
<godot console> --headless --path . --script res://tools/profile_regional_tiles.gd -- [--at=x,z|CODE]
    [--serial=N] [--parallel=N --threads=K [--frame-ms=N]] [--kinds=...] [--tiles=x:z;x:z]
    [--summary] [--stages] [--geo-script=<file>]
```
Builds the railway and the world view as a journey does, then the nearby scenery jobs
(nearest first) one at a time and/or on several threads, printing the time of each;
`--summary` prints instances per kind and a hash of positions (to compare tile contents),
`--stages` the chunk's stage times when `geographic_scenery_chunk.gd` carries the
temporary `stage_times` marks (not committed). `--geo-script` swaps
`game/geographic_data.gd` for another source before anything loads it.
