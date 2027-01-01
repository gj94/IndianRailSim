# The railway into Chennai, for the main PC

30 December 2026, branch `next/chennai`.

**On `next/chennai-day` (1 January 2027) this is otherwise:** the line is on by default and has its day, 917 trains with the new local in it; `TRAIN_GAME_CHENNAI_LINE=0` switches it off. `emu-ban.patch` is in. Patches still to apply:
`scenery-export.patch`, `emu-main-pc.patch`, `switched-off.patch`. The day, its voices and the known red tests: [record-917.md](record-917.md). Parts 3 to 7 below hold.

The line from Dindigul by Trichy, Villupuram and Tambaram to Chennai Egmore and Beach, its land and houses, and a new local train, on top of
R137 (ac835dc3). **Off by default, without a timetable of its own.** With the line off the railway and the day of 733 trains are R137's.

**Nothing here has been seen on a screen.** The PC it was made on runs the game without a window only: no picture, no frame rate, no sound was checked.

## 1. Turning it on

Set `TRAIN_GAME_CHENNAI_LINE=1` before the start, for the game from source, for tools and for tests alike. (In the code: `Kerala.chennai_line`.)

With the line on **the recorded day does not load**: its saved states belong to the railway without the line. So no departure, short
drive, custom service or saved game from the menu until there is a day with the line. To look at places and to drive, use the tools in 4 and 5.

The seal of the recorded day (line off) rests on 68 replays of ten minutes, all equal: about a third of the day, not every minute.

The tests about the line switch it on and off by themselves; run them without the variable. For R137's own tests on the new stations:
the variable, and `--whole-map` behind `--`.

## 2. Patches, in this order

They touch your files, so they are not applied. Each passes `git apply --check` on this branch.

| # | Patch | What | When |
|---|---|---|---|
| 1 | `docs/chennai/scenery-export.patch` | `export_presets.cfg`, `tools/build-windows.ps1`: puts the new map files into the build, and their licences | with the first build that is to have the line; harmless before, but the build grows |
| 2 | `docs/chennai/emu-main-pc.patch` | `game/launch.gd`: the new train's name in the list of trains | any time |
| - | `docs/chennai/emu-ban.patch` | lets the new local into a timetable | **not now**; with the new timetable |

## 3. Build steps

1. Import the assets once with the editor or `--headless --import`. Here the first import crashed after some minutes (segmentation fault); the second went through.
2. The night mirror of the new coaches. It draws, so it needs a window:
   ```
   <godot console> --path . --resolution 320x200 --script res://tools/bake_window_mirrors.gd -- --only=ir_chn_dmc,ir_chn_tc,ir_chn_tl
   <godot console> --headless --path . --import
   ```
   Until then `test_night_mirror.gd` fails (`ir_chn_dmc: run tools/bake_window_mirrors.gd`). That is expected. In the game these coaches then have plain glass at night, and the cab too.
3. Your usual build. `tools/prepare_railway.gd` makes the prepared railway for the switch as it is when it runs: leave the variable unset for a normal build.

## 4. The new local, to look at

It is in no timetable, and a test keeps it out until the ban is lifted. These need neither:

| What | Command (with the variable set; `<godot>` is the console build, all in a window) |
|---|---|
| Drive it, with other locals about | `<godot> --path . --resolution 1600x900 --script res://tools/ride_the_new_local.gd` |
| The same, the AI drives; another stretch | `... -- --ai --from=TBM --to=MSB --time=18:30` |
| Beside it in the rain | `... --script res://tools/look_body.gd -- --at=MBM --stock=emu_chn --aa` |
| The cab | `... --script res://tools/look_cab.gd -- --at=between:TBM-PRGL --stock=emu_chn` |
| Out of its window | `... --script res://tools/look_window.gd -- --at=between:TBM-PRGL --stock=emu_chn --coach=ir_chn_tc` |

The journey begins paused, as always. Once a day has the line, *Custom service* offers the train by itself.

## 5. What to look at, and where to measure

With the variable set: `<godot> --path . --script res://tools/look.gd -- --at=<code>`, a camera on or over the platforms.

| Place | What should be there |
|---|---|
| Mambalam (`MBM`, `XMBM`) | two wide islands under roofs, four tracks; houses clear of the tracks; the suburban bridge 90 m from the middle |
| Kodambakkam (`MKK`), both ends | the tracks laid anew, houses and trees beside them |
| Guduvancheri (`GI`) | platform 3 on its west side; platform 1 narrowing over 16 m beside the next track |
| Chengalpattu (`CGL`) 1, north end | the floor narrows to a strip beside the points, no slab over the rails |
| Villupuram (`VM`) 8, its low end | no floor for the first 12 m; the bridge without a mast in its stair |
| Beach (`MSB`) 6 | the platform tapers over 208 m, no roof or bench over the next track |
| Egmore (`MS`) | half the stair of the station's bridge hangs beside platform 8, which ends 15 m before it |
| Tambaram (`TBM`) | the bridge over nine platforms, 260 m from the middle |
| Kattangulathur (`CTM`) | the building beyond the third line, not on it |
| Urappakkam (`UPM`) or Guindy (`GDY`) | two platforms back to back with a gap of 7 to 12 m; in life one wide island. How bad does it look? |

More places, by side, in [scenery.md](scenery.md), "To look at on the main PC".

**Frame rate:** six places, densest first, in the same part of scenery.md, each against Madurai in the same run.

## 6. Known to be missing

- **With the line on, autosave and custom service are not tested**, because no recorded day exists for it. With the line off their tests pass.
- **No timetable** for the line, so no traffic on it but the locals that `ride_the_new_local.gd` makes up.
- **Not seen and not measured:** no picture, no frame rate, no sound of the new line or train. See 5.
- **Night mirror** of the new coaches: step 2 in part 3. Until then one known failing test.
- **Egmore, Central, the temples, the Rock Fort and the MRTS viaduct** have no models of their own (scenery.md, "Left out, and why").
- **The yards are smaller than in life**: room for 12 locals where at least 31 stand in the morning, 8 expresses at Egmore, 4 at Tambaram (map.md).
- **Assumed, not known:** the platforms at Vriddhachalam and Ponmalai, six crossovers at Vriddhachalam, how dry the land is along the line.
- **Platform ends nobody can reach:** Villupuram 8 (first 15 m), Ponmalai 2 (last 29 m), Chengalpattu 1 (last 10 m).
- **No way to the street** at Egmore, Saint Thomas Mount and the halts that are one island in life (Urappakkam, Pallavaram, Meenambakkam, Guindy, Mambalam, Kodambakkam). At the halts the only way led over the tracks, so it was left out.
- **A hidden signal at Singaperumal Koil:** the footbridge hides SKL-S3 for 38 m, S2 for 42 m and N2 for 28 m in the last 300 m. No better place within 110 m.
- One type of new local only; the older one of ICF is not built (emu.md).

## 7. What changed in shared files

None of the files reserved for you is touched; for those see the patches in 2.
`git diff --name-status ac835dc3 -- sim game tools | grep "^M"` lists them all.

| Where | What |
|---|---|
| `sim/layouts/kerala_coast.gd`, `sim/line_frames.gd` | the switch and the new line files; crossovers between two lines side by side |
| `sim/side_line.gd` (new), `dispatch_planner.gd`, `priority_dispatch.gd` | which of three or four tracks a train takes. **Commit e8c5ddce**: its tables are finished before other threads can see them, because R137 builds a second railway on a thread |
| `sim/yard_turn.gd`, `shunt.gd`, `depot_starts.gd`, `depot_workings.gd` | rakes that change ends at a platform to reach a yard |
| `sim/turnround.gd` (new), `service_pack.gd`, `service_lifecycle.gd`, `receiving_berths.gd` | a rake that ends goes out again as another service. Only where a timetable says `forms`; today's does not |
| `sim/fouling.gd`, `track_fouling.gd`, `berth_clearance.gd` | tracks too close for a wide train; the new local is 3.66 m wide |
| `sim/passenger_service.gd`, `sim/stock/ported_stock.gd` | the new coaches, with four doorways a side in the trailers; two-door coaches keep their figures |
| `game/scenery_tables.gd` (new) and its callers: gates, horn boards, road traffic, bridges, open trackside, life sound | read the new line's tables beside today's, only with the switch on |
| `game/train_*`, `coach_*`, `weather_*`, `cab*`, `window_bars_data.gd` | lines for the new coaches |
| `game/custom/consists.gd`, `page.gd` | *Custom service* offers the new local only when its line is on |
| `game/station_*`, `platform_*` | floors end where the next track begins, ways between platforms, a building moved off a track: only with the switch on. With it off, buildings, sheds, furniture, walls, walking ground and the people on the platforms are the same as in R137 at all 199 stations: R137 was run beside it and both were compared by hash |
| 58 of R137's test files | mostly last lines: those like `return ok or "text"` could never fail. They can now, and hold; one hid a wrong figure for the Amrit Bharat's WAP5 (6ad26c21) |

**R137's own suburban EMU** (`ir_emu_dmc`) has no rain drops on its window bars, as in R137; the new coaches have them. The list `WITHOUT` in
`tools/find_window_bars.gd` keeps it so when the table is written again.

**Script errors in six passing tests:** test_lively_dispatch, test_performance_streaming, test_priority_dispatch, test_render_budget,
test_stream_lookahead and test_walking_interactions print script errors, with the switch off. By their place in the code they come from the incomplete made-up worlds in
R137's own tests. R137 itself was not run to compare.

**`tools/test-road-surface-gate.mjs` fails:** its made-up folder lacks `kerala_inland`. It is R137's own and unchanged. The real check, `tools/verify-road-surfaces.mjs`, passes.

## 8. Tests

Every test file in a process of its own, without a window.

| Round | Commit | Files | Passed | Failed |
|---|---|---|---|---|
| Full suite, line off | 8352fc60 | 471 | 3,493 | 1 |
| Whole map, line off | 8352fc60 | 52 | 369 | 37 |
| Whole map, line on | 8352fc60 | 52 | 360 | 46 |
| After the last mend (sellers at Beach 6): station, platform and Chennai files, line off | 028d9480 | 42 | 334 | 0 |
| The same, whole map, line off and line on alike | 028d9480 | 13 | 83 | 26 |

Of the 46, one was a real fault, the mended one; 45 are in the table below. After 028d9480 only notes changed. Also good: the seal, the road heights, the patches, 2 node and 17 Python test files.

**Known failures**

| Test | With | Why |
|---|---|---|
| `test_night_mirror` (1) | line off or on | the new coaches lack their night mirror until step 2 in part 3 is done |
| `test_autosave_capture` (6), `test_custom_launch` (1), `test_custom_service` (1) | `--whole-map`, line on | they load the recorded day, which belongs to the railway without the line |
| 36 tests in 9 files | `--whole-map`, line off or on | **R137 fails the same 36 with the same words**; it was run beside this branch to compare. They were written for the old small railway: 28 break off at once, most because their made-up train does not fit at Ernakulam on the whole map; the other 8 look for a train, a place or a measure of that railway |

So on the whole map many tests of walking (`test_station_walk`: 14) say nothing, neither for the old stations nor for the new ones. The new stations were walked with `tools/check_station_walk.gd` instead (stations.md).

**Tests of R137 that hid a failure because they could not fail:** two, both errors in the test and both mended: the power of the Amrit Bharat's WAP5
(`test_cab_ab2_wap5`), and a wait that needs a game older than a minute (`test_stream_lookahead`).
