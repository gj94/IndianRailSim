# Permanent-way lineside scenery (agent pway, 9 Dec 2026)

The railway's own working clutter beside an Indian Railways main line, which the game
lacked between its km posts, location boxes and level crossings: the track maintainers'
huts with their painted boards and their rest shelters, heaps of ballast tipped on the
cess, rows of white S&T cabinets standing in the grass and the railway's boundary pillars.
Code: `game/pway_scenery.gd` (one hook in `game/geographic_scenery_chunk.gd`, after
`trackside_details.gd`). Models: `tools/blender/scenery_pway.py`. Lettering:
`tools/make_pway_atlas.gd` -> `assets/textures/pway/pway_letters.png`. Test:
`tests/test_pway.gd`.

## What was already there (not duplicated)

Km posts, gradient posts, grey location boxes behind signals, cess grass and cable route
markers (`lineside_furniture_view.gd`); W/L whistle boards and the gatekeeper's lodge at
mapped level crossings (`level_crossing_view.gd`); culverts, boundary walls and
post-and-wire fences, sleeper stacks, released rails and LC relay huts
(`trackside_details.gd`); the ghat's own gang huts, ballast, gradient boards and
catch-water drains (`ghat_*.gd`); yards (`yard_scenery.gd`). No neutral-section boards: the
overhead layout has no neutral sections, so boards would be false. Bridges are the other
PC's (no bridge plates or refuges here).

## What was added

| Item | Where | How it is drawn |
|---|---|---|
| **Gang (track maintainers') tool hut**: cream plastered brick, Indian-red dado, flat RCC slab with drip and low parapet, a chajja over a steel door with hasp and padlock, a barred window with an open green shutter, a wooden bench under the board, a tool rack (crowbars, shovels, a pick, ballast beaters) against the end wall, a blue water drum | One in about each 4.2 km bin (four bins in five, a few nearby places tried) along every running line off the Walayar ghat; its front (the bench) 1 m beyond the tracks' envelope (about 4.3 m from the outer track's centre), its back inside the railway boundary (where `trackside_details.gd` may stand a compound wall); dry, flat ground near rail level; not on or within 40 m of a bridge, inside a station (35 m), within 75 m of a level crossing or by a culvert, sleeper stack or rails of `trackside_details.gd` | Model `pway_gang_hut` (1,920 triangles), the scenery library's instanced batches |
| **Hut board** facing the line: black-bordered white board, "GANG NO.n", "ഗ്യാങ് ഹട്ട്", "SSE/P.WAY/&lt;code&gt;" (the section engineer's headquarters: the nearest station) | On every hut | Glyph quads from a 1024 x 512 atlas, one surface per tile (`ghat_sign.gdshader` with this atlas; no light of its own at night) |
| **Gang rest shelter**: concrete floor, four old 52 kg rails stood on end, rail purlins, a sloping galvanised sheet roof with its corrugations, a low plastered back wall, a concrete bench, a clay water pot, a tiffin carrier | Beside about half the huts | Model `pway_rest_shelter` (680 triangles) |
| **Ballast heaps**: loose mounds 4-8 m long, 2.4-3.4 m wide, 0.7-1.1 m high, fitted to the ground | 1-2 near most huts, and 1-2 in one 1.8 km bin in three along the open line; toe 0.45 m beyond the envelope (3.6 m from the track centre, just off the cess path) | The tile's own track-bed gravel surface (`materials.ballast`, the same gravel as the track bed) |
| **S&T cabinets**: rows of 1-5 white cabinets (0.5 x 0.7 m, 1.0-1.25 m tall) on concrete plinths, two door leaves to the line, a rain cap, standing in the grass with no fence | In one 1.3 km bin in about two along the open line, and by three in four level crossings (11-17 m from the road, on the side away from the relay hut); face 3.9 m from the track centre | Boxes in the tile's merged detail surface (no new draw call) |
| **Railway boundary pillars**: whitewashed concrete, 0.6 m out of the ground, a tarred top, "RB" on the face to the line, leaning a few degrees | Every 42 m on the railway land boundary (12-13.6 m out, `trackside_details.gd`'s own line and runs) wherever that file draws no compound wall or fence; not on bridges, at stations, in water, on roads or down steep banks | Boxes in the merged detail surface; letters in the sign surface |

Everything is seeded from route chainage only (bins and a well-mixed integer hash:
`trackside_details.gd`'s hash runs in streaks over small consecutive bins), so a rebuilt
tile shows the same things; nothing reads or advances the chunk's random sequence or adds
to its occupancy, so the planting is unchanged. Only the route's reference alignment is
used: near bridge ends the running roads are indexed too with the same chainage, which gave
every hut there a twin. `TRAIN_GAME_NO_PWAY=1` leaves it all out;
`TRAIN_GAME_PWAY_DEBUG=1` prints each hut, shelter, cabinet row and some heaps as `xz:`
places for `tools/look.gd`.

## Judged against the user's own video (9 Dec)

The reference frames from the user's Kerala trip (`.local/scenery-agents/reference/`, private)
changed two things: the ballast stockpile beside the line is a loose grey dome about 3 m
wide and 1 m high in the scrub (frame 15), not the measured flat-topped stack first built;
and white relay / junction cabinets stand in rows straight in the tall grass, unfenced,
everywhere along the line and by the level crossings (frames 12, 20, 27, 34, 57), so they
were added. The frames show no gang hut; the huts are kept few (one in 4-5 km) and modest.

## Clearances

The structure gauge (`docs/lineside-clearance.md`) asks 2.36 m from the track centre up to
4.42 m. Hut and shelter corners keep at least 1.0 m beyond the tracks' 3.15 m envelope
(4.15 m); heaps 0.45 m beyond it (3.6 m) and at most 1.1 m high; cabinets 0.45 m beyond it
(their face 3.9 m); pillars 12 m out. The scenery's track clearance (`vegetation_clearance`)
also holds the signals, boards and OHE masts, so nothing stands on them.
`tests/test_pway.gd` builds 25 tiles of a synthetic double line with a station and
homesteads and checks: huts, heaps, pillars and cabinets appear; no hut or shelter corner
within 4.0 m and no heap or lettering vertex within 3.55 m of a track (off the cess path
too), no detail in the 3.6 m envelope above 3 m; nothing in the station; no pillar in a
compound wall; a rebuilt tile is identical; the switch leaves everything out.

## References

- The user's video frames (private, not in the repository), listed above.
- IRFCA gallery, gangmen and their tool box: https://irfca.org/gallery/GeneralScenes/Gangmen.jpg.html ,
  https://irfca.org/gallery/Misc/mhc_box.jpg.html
- Caravan, the track maintainers' huts: https://caravanmagazine.in/labour/track-maintainer-deaths-indian-railways
- Indian Railways Permanent Way Manual, Chapter 2 (gangs, beats, the SSE/P.Way's charge):
  https://indianrailways.gov.in/railwayboard/uploads/codesmanual/IRPWM/PermanentWayManualCh2_data.htm
- Ballast stack measurement on the cess: https://nwr.indianrailways.gov.in/uploads/files/1742297422425-123.pdf
- Boundary marks (Railways Act s.13), fencing policy:
  https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/2025/Policy%20guidelines%20for%20providing%20safety%20fencing%20along%20the%20track.pdf

## Cost (tools/look.gd --gpu, 1600 x 900, cab view 25 m before the place)

Before = `TRAIN_GAME_NO_PWAY=1`. Two runs each, alternated (9 Dec 2026, other agents'
windows sometimes rendering at the same time):

| Place | Before: GPU ms (median), draws, primitives | After: GPU ms, draws, primitives |
|---|---|---|
| Gang hut and shelter, coast line by Kayamkulam (`xz:25276,84394`) | 7.59 / 6.99, 3975 / 3928, 13.369 M / 13.365 M | 6.87 / 6.90, 3939 / 3939, 13.377 M / 13.375 M |
| Cabinets and heaps by Alappuzha (`xz:3002,52599`) | 5.69 / 5.38, 2816 / 2798, 10.235 M / 10.234 M | 5.18 / 10.79*, 2799 / 2799, 10.238 M / 10.238 M |
| Kottayam (`KTYM`) | 8.29* / 5.01, 3389 / 3346, 9.556 M / 9.555 M | 4.54 / 4.66, 3346 / 3342, 9.555 M / 9.541 M |

(* a run with another agent's window rendering at the same time.) Primitives: +8,000 to
+10,000 where a hut is in view, +2,500 by cabinets and heaps, nothing measurable elsewhere;
the GPU time is inside the run-to-run noise (well under the 0.4 ms budget); draw counts
differ by tile streaming, not by these (one sign surface per tile with lettering, two
library batches per tile with a hut). An earlier pair of runs measured +6 ms at the hut, twice;
it did not hold: a "models only" run gave 14.2 ms and the full build straight after it
6.88 ms, and the alternated runs above show nothing. Most likely other GPU work at the
time; noted here so it can be checked again on a quiet PC. No new shadow casters for the
small things (cabinets, pillars, heaps and lettering are in surfaces that already existed or
cast none); the hut and shelter cast shadows like every scenery building.

## How to rebuild

- Models (background Blender; take `.local/scenery-agents/import.lock` while other agents run):
  `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/blender/build_scenery.py -- --only=pway_gang_hut,pway_rest_shelter`
  (writes the .glb files, the .blend masters in `art/scenery/`, and merges the manifest
  entries), then `--headless --path . --import`.
- Atlas (windowed): `<godot> --path . --resolution 1024x512 --script res://tools/make_pway_atlas.gd`.
- Test: `--headless --path . --script res://tests/run_tests.gd -- --filter=test_pway`.

## What to playtest

- Ride the coast line between Kayamkulam and Kollam and the Palakkad line: a cream gang
  hut with a red dado every few kilometres, sometimes with its rail-post shelter beside it;
  grey ballast heaps on the cess; rows of white cabinets in the grass, often by level
  crossings; small white "RB" pillars far out where no wall is.
- At a stop next to a hut, read its board from a window (GANG NO., Malayalam, SSE/P.WAY).
- At night: nothing of these glows; the hut shows in the headlight.

## Not done

- Fouling marks: the scenery tiles see the alignment, not the points; they would belong in
  the lineside furniture jobs (`lineside_furniture_view.gd`, not this agent's).
- Concrete cable troughing: Indian Railways buries signalling cable along the open line (the
  route markers are drawn); troughs belong to station yards and were left out.
- Neutral-section and pantograph boards: no neutral sections in the overhead layout.
- Litter in the cess (the video shows it everywhere): not railway-owned, left to the
  scenery agent who owns the cess dressing.
