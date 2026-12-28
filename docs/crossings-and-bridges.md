# Level crossings and bridges, as the user's video shows them (agent crossings, 10 Dec 2026)

The user's own Kerala footage (`.local/scenery-agents/reference/`, private: frames 13, 14,
26, 27, 42, 43, 53, 54, 55) against the game's crossings and bridges. The crossings already
had RCC panels, check rails, booms, road lamps, height gauges, STOP lines, breakers, rumble
strips, warning signs, W/L boards and a gatekeeper's lodge (`level_crossing_view.gd`); the
bridges had their researched types (`docs/real-bridges.md`). What the footage showed and the
game lacked was added; nothing existing was duplicated (the white S&T cabinets by the
crossings are `pway_scenery.gd`'s, the water hyacinth `land_scenery.gd`'s).

Code: `game/crossing_dressing.gd` (crossings), `game/crossing_dressing_bridges.gd`
(bridges), `game/shaders/crossing_skirt.gdshader` (the boom grille), called from
`level_crossing_view.gd`, `geographic_bridges.gd` and `geographic_bridge_styles.gd`.
Shared files touched (one line each): `game/geographic_world.gd` (the two bridge
materials merged into the railway's), `game/geographic_railway_chunk.gd` (the bridge
boards' words added to the OHE chunk). Test: `tests/test_crossing_dressing.gd`.
No Blender models: everything is procedural geometry in the existing batches.
`TRAIN_GAME_NO_CROSSING_DRESSING=1` turns all of it off (the game then draws exactly what
it drew before, lodges included), for measuring.

## Level crossings

| Item | From the footage | Where |
|---|---|---|
| **Paver deck**: red-brown concrete paver blocks in stretcher bond, two or three rows across each band, a few grey blocks put back after repairs | Frame 27: brick-red blocks between and beside the rails | About 2 in 5 crossings (by site id); the rest keep the grey precast RCC panels |
| **Worn tar line** where the road's asphalt meets the deck's outer panels | Frames 26-27 | Every crossing |
| **Boom paint**: red and white, or black and yellow bands | Frame 27: black-yellow boom | About 1 in 3 black and yellow |
| **Counterweight**: a cast box on the short arm, larger than before | Frame 27 | Every boom |
| **Hanging skirt**: a grille of rods under the boom that stays upright while the boom lifts (a vertex shader swings each rod back by the boom's angle about the point it hangs from, as the parallelogram-linked skirts do) | Brief (IR lifting barriers) | Every boom; its own small mesh, no shadow, 260 m range |
| **Winch pedestal**: concrete plinth, cast body, crank wheel and handle, wire rope to the boom post | Brief | Beside each boom post, on the road side, 2 m out from the gate |
| **Timber slat fence**: dark, uneven, leaning slats on two rails and posts, a few missing, running along the railway from each gate post (3.5-4.6 m, short of pway_scenery.gd's cabinets; some gaps) | Frame 26 | Every crossing, 4 runs, 0.55 m beyond the fitted gate line (it never comes nearer the tracks than the gate) |
| **"Stop, look" board**: red-bordered white board, "നിൽക്കുക  നോക്കുക" / "STOP · LOOK · GO", on a black-and-white post | Brief | Each approach, 5.5 m beyond the barrier, on the traffic's left |
| **Gatekeeper's lodge only at busy gates** | Frames 26-27: no lodge | Primary and trunk roads, and 2 in 5 secondary roads (39 of the 344 sites; 136 have paver decks, 118 black-and-yellow booms); the lamp posts stay at every crossing |

Kept as they were: the RCC panels and check rails, flangeways and their rain water, the
booms' red retro-reflective discs, the twin flashing road lamps, the height gauge (4.67 m,
every line is electrified), STOP line and word, speed breaker, rumble strips, the warning
sign and the W/L boards. Queued road vehicles already stop 0.3 m behind the STOP line
(`road_traffic_lanes.gd`), so `geographic_road_traffic.gd` was not changed.

## Bridges

| Item | From the footage | Where |
|---|---|---|
| **Railing liveries** (tubular posts every 2 m, top and middle rails): white; green posts with a yellow top rail; all yellow | Frame 13 white (Ashtamudi Lake), frame 53 green/yellow, frame 55 yellow | Perumon (Ashtamudi) white; Aroor-Kumbalam yellow; the Tirunettur and Aroor bridges green; others by a roll on the bridge's chainage |
| **Trolley refuges**: walkway and railing step out 1 m for 2.5 m over a pier, on alternate sides, with a floor and brackets | Frame 13 | Every pier (each side every second pier) of styled plate-girder and PSC bridges, where the bay stays 3 m clear of every track |
| **Chevron end posts**: black and yellow blocks at each railing end | Frame 53 | Both ends of each railing, clear of tracks |
| **Guard rails** inside both running rails, 0.55 m from the track centre, 25 mm under the rail top, splayed together 7 m beyond each end | Brief (IR practice) | Every styled span (15 m and over) |
| **Bridge board**: yellow (cream at Ashtamudi, frame 14) on black-and-white striped posts: the water's name in Malayalam and English where known, and "BR. No. n" | Frame 14 | 7 m back from each end on the oncoming driver's left, spans of 15 m and over |
| **Abutments**: coping, splayed wing walls (stone at masonry-pier bridges), weep holes with stains run down from them | Brief | Each bridge end not over a road |
| **Bank protection**: rough stone pitching heaped at the abutment's foot, into the water | Brief | Each bridge end |
| **Steps** down the bank beside the abutment | Frame 14 | The named bridges of 100 m and over |
| **Water staining**: a dark band round each pier shaft at the water's level and a paler tide band over it | Brief, frames 13-14 | Every styled pier standing in water |
| **Inspection ladders** on the plate girders' outer faces by each pier | Frame 13 | Plate-girder bridges, alternate sides |
| **Cable pipes**: two grey pipes on brackets under one walkway | Brief | Styled plate-girder and PSC bridges, where no other line stands close |

### The distinctive bridge

Frames 13 and 14 are the **Perumon bridge over Ashtamudi Lake** (Kollam-Perinad): the
board at the approach reads "Ashtamudi Lake", and the map's bridge `243544524` (206 m,
OSM "Perumon Old Rail Bridge", `docs/real-bridges.md`) is that crossing. It was given the
footage's look: white tubular railings with refuges over the piers, a cream name board
("അഷ്ടമുടി കായൽ / ASHTAMUDI LAKE") on striped posts, steps down the bank, inspection
ladders on the girders. The yellow-railed backwater bridge of frames 54-55 is taken to be
the 928 m Aroor-Kumbalam backwater bridge (the long backwater crossing just south of
Ernakulam on the coastal line; not certain), and was given the yellow railings and the
Vembanad board. The grey steel bowstring arch of frames 42-43 is a road bridge over the
railway near Ernakulam; its place on the map was not clear, so it was not built.


## Round 2: structures over and under the line

`game/crossing_dressing_over.gd`, with one hook in `game/geographic_road_surface.gd`
`_bridge()` (shared file: the road renderer, not the road generator; its geometry and
`road-surfaces.json` are unchanged) and one in `geographic_bridges.gd` (mine).

| Item | Where |
|---|---|
| (Since 28 Dec the bridge itself, its barriers and piers come from `docs/road-bridges.md`.) **Solid parapet** (1.1 m) and the **OHE protection screen** on it (steel posts every 2 m, top rail, dark see-through mesh with heavier wires every 0.5 m), up to 2.2 m over the deck | Every road overbridge deck segment that passes over a track (the scenery's railway footprint, `vegetation_clearance`), both sides |
| **"അപകടം DANGER / 25000 VOLTS" plates** on the parapet face towards the trains | Over each track, both faces |
| **ROB number plate** (yellow, "ROB No. n", n from the road's way id) | On the girder face over the track, one face |
| **Soffit soot**: the deck's underside over the wires darkened | Over the tracks |
| **Rain streaks** down the girder faces (darker at the drip, fading), **pigeons' whitewash** runs under the coping | All overbridge deck segments over or within 4 m of the railway's footprint |
| **Painted advertisements** on the parapet: generic trades in Malayalam and English (wedding silks, tiles and sanitary, driving school, tuition centre, furniture), no names | About a third of the approach segments beside the railway |
| **Height-gauge portals** at road underpasses: yellow-and-black posts, red-and-white bar 0.3 m under the clear height (at most 4.5 m), "ഉയരം n മീ. HEIGHT n m" board readable both ways | On a road passing under a railway span of 60 m or less, 4 m beyond the bridge each way along the road itself; not on a bank track under a bridge over water, not where the clearance is over 6.5 m |

Footbridges: station footbridges belong to the station builders (`station_platform_civil.gd`)
and the map has no footbridges over the open line, so none were dressed. The steel
bowstring arch of frames 42-43: still not placed on the map with confidence (a road bridge
near Ernakulam; the footage does not say which), so not built.

Close-ups (`.local/night/crossings/tools/look_close.gd`, a copy of `tools/look.gd` with an
`eye` view at an absolute position and a `--lift=n` option that lets the stand-in train go
and saves the barriers rising): the Malayalam on the bridge board ("വേമ്പനാട് കായൽ"), the
stop-look board ("നിൽക്കുക  നോക്കുക") and the height boards renders shaped (conjuncts
and chillu letters, no boxes) with Nirmala UI, centred on the plates. The close-ups showed
the winch, the stop-look board and a lamp post standing on the road where the mapped road
widens or bends past the gates; they are now pushed off the road's mapped centre line
(`off_road()`).


Round 2 cost (same method, `--gpu`, off -> on):

| View | Draws | Primitives |
|---|---|---|
| ROB near Kayamkulam-Kollam (xz:30155.9,101260.6) from the cab, 40 m back | 3,523 -> 3,578 (+55) | +31 k |
| same, low beside the line | 3,040 -> 3,096 (+56) | +32 k |
| ROB in a cutting, Kottayam line (xz:25436.2,47294) from the cab, 40 m back | 3,072 -> 3,105 (+33) | +15 k |
| same, low | 3,033 -> 3,066 (+33) | +15 k |
| Road underpass, Kottayam line (xz:27624.5,33532.9), cab / low | +21 / +16 | +13 k / +10 k |

A view with an overbridge and a level crossing together stays within +150 draws. Most of the
overbridge draws are the plates' labels (one Label3D each) and the mesh surface.

Night (22:00, lc#12, gates closed and open): the road lamps flash and the boom's disc and the
boards show only in light that reaches them; nothing new glows. The barriers rising (frames
`.local/night/crossings/lift/`): the grille hangs straight down from the boom all the way up
and folds alongside it, clear of the deck; the counterweight swings down beside the post.

## Clearances

- Crossing dressing: nothing above the rail top within 3.2 m (`GATE_CLEAR`) of a track
  centre, at 90°, 55° and 35° to a double line (`test_fences_winches_and_boards_stand_clear_of_the_tracks`,
  and the existing `test_nothing_rises_into_the_train_path_on_a_skewed_double_line`).
- Bridge railings, refuges, chevrons, boards, pipes: 2.36 m (the structure gauge,
  `docs/lineside-clearance.md`) or more from every track centre on three real bridges
  (`test_bridge_dressing_keeps_the_structure_gauge`); the railings keep their old 3 m test.
  Guard rails stand inside the gauge by design, below the rail top and 15 cm inside the
  wheels' back faces.
- Determinism: same vertices every build; the same absolute places from two chunk origins.

## Measured cost

`tools/look.gd --gpu` at 1600x900, 10 Dec 2026, dressing on and off
(`TRAIN_GAME_NO_CROSSING_DRESSING=1`), back to back. Draw calls and primitives are exact;
the GPU milliseconds were taken while four other agents rendered, so they are not
comparable (measure them on a quiet PC with the switch).

| View | Draws off | Draws on | Primitives off | Primitives on |
|---|---:|---:|---:|---:|
| lc#138 (Kottayam line, skewed double line, traffic) from the road | 1,697 | 1,716 (+19) | 6,483,117 | 6,518,529 (+35 k) |
| lc#138 from the cab, 30 m back | 3,251 | 3,278 (+27) | 7,415,883 | 7,481,771 (+66 k) |
| lc#12 (coast line, paver deck) from the road | 2,257 | 2,272 (+15) | 9,761,280 | 9,854,334 (+93 k) |
| lc#12 from the cab, 30 m back | 3,209 | 3,229 (+20) | 8,573,851 | 8,665,497 (+92 k) |
| Aroor-Kumbalam north end from the cab, 30 m back | 1,315 | 1,357 (+42) | 2,195,948 | 2,243,906 (+48 k) |

Within the night's budget (+150 draws, +1.0 M primitives in a dense view). Per crossing:
two skirt meshes and the four board labels are the new draw calls; per railway chunk
with a bridge: the `span_paint` and `span_grime` surfaces and three labels per board.
The crossings' new pieces (fences, winches, boards, skirts) cast no shadow; the bridge
railings cast one as the steel railings they replace did.

## Built off the main thread (agent lcbuild, 10 Dec 2026, third shift)

A crossing used to be built on the main thread as it streamed in: 21-28 ms in that frame on
V011 (agent `perf`, `.local/night/perf/*-mainbuilds.txt`), then its six deferred pieces
(approaches, winches and boards, lodge, fences) one every sixth frame at 0.3-3 ms each.
Headless (`.local/night/lcbuild/lc_bench2.gd`) the build itself is 4-8 ms (the paver decks
the most) and the pieces 8-10 ms together; in the game the frame also paid the main map's
terrain samples and contention with the builders.

Now the whole crossing, deferred pieces included, is built by one of the world's builder
threads on that builder's own map data (`level_crossing_view.gd` `build_on_worker()`, from
`geographic_world.gd` `_worker`; `_on_main()` keeps every other lineside job on the main
thread), and is put in the world by the staged activation like a tile. The main thread
registers it when it is taken (`arrive()`): its barriers, road lamps and lamp posts are set
for the trains at once, so a crossing that arrives with a train near is closed from its
first frame (and `refresh()` does the same for any crossing it sees for the first time).
`TRAIN_GAME_LC_MAIN_THREAD=1` builds crossings on the main thread as before, for measuring.

Thread rules (`docs/thread-audit.md`): the builder writes only to nodes and dictionaries it
made; the result goes into `level_crossings` on the main thread; the groove-water and skirt
materials, the skirt's box template and the label font are made by `jobs()` on the main
thread before the builders start (`prepare()`), and a builder only reads them. The lineside
view's materials are read only. Tests: `tests/test_level_crossing_build.gd`.

Measured (logs and tools in `.local/night/lcbuild/`):

| | Before (main thread) | After (builder) |
|---|---:|---:|
| `lc_bench2.gd`, 13 crossings, D3D12 window: main-thread worst frame | 20.6 ms | 3.1 ms (the whole next frame) |
| same: main-thread sum over the 13 | 394 ms | 19.8 ms (add to tree ~1 ms, `arrive()` 0.05 ms each) |
| same, headless: worst frame / sum | 8.3 / 190 ms | 0.24 / 1.7 ms |
| V011 drive (`drive_probe`), the crossing's frame, stream share (`world`), run 1 / 2 | 14.3 / 16.8 ms (frame 22.7 / 26.2) | taken 0.8 / 0.7 ms, put in the world 3.7 / 2.8 ms (with that frame's other activations; activation's 2 ms budget) |
| its builder | - | 43 ms on a builder thread |

V011 meets one crossing in its first four minutes (lc:-56909:-141892, built ~138 s before
the train moves, while the benchmark's static view runs). `tools/look.gd` at lc#12 and lc#138
(road, cab, low; gates closed, open, 22:00): with road traffic off
(`TRAIN_GAME_ROAD_TRAFFIC=off`) the draw calls and primitives are identical in all 18 views;
with traffic on they differ by a few draws (the vehicles' places, as from run to run). The
pictures differ from each other no more than two runs of the old way do (wind, clouds).

Left: the crossing still enters the tree as one subtree (63-74 nodes, 45-55 meshes, ~1 ms on
D3D12). Merging each crossing's deferred pieces into one mesh per material would halve that
and save ~20 draw calls a crossing, but changes which pieces cast shadows; not done.

## How to look

`tools/look.gd -- --at=lc#12;lc#138;lc#57 --views=road,cab@30,low [--gates=open] [--time=22:00]`;
bridges: `--at=xz:34773.5,109900.8` (Perumon), `xz:1353.8,8934.5` (Aroor-Kumbalam middle),
`xz:1611.1,8571.4` (its north end), `xz:42428.5,130028.8` (Kappil), views `cab,low,side,aerial`.

## What the user should playtest

- Drive Ernakulam-Alappuzha over the Aroor-Kumbalam bridge (yellow railings, board,
  guard rails converging at the ends) and Kollam-Perinad over Perumon (white railings with
  refuges, cream Ashtamudi Lake board).
- Stop at a level crossing with the gates down: the boom's grille should hang straight as
  the boom rises; fences, the winch and the stop-look boards; quiet gates without a lodge.
- At night: nothing new should glow.

## Threads

Builders only read shared data: no span, crossing job or station Dictionary is written to
(the boards' words go into the chunk's own batch as metadata, then `attach_labels()` adds
them). The bridge materials (`span_paint`, `span_grime`) are made on the main thread in
`geographic_world.gd` `_make_materials()`. The boom skirt's ShaderMaterial is a static under
a Mutex (`crossing_dressing.gd` `skirt_material()`), made on the main thread by
`level_crossing_view.gd` `prepare()` before the builders start (crossings are built on
builders since the third shift: "Built off the main thread" above). No scenery-library model
kinds were added; lettering uses Label3D with the railway chunk's locked `label_font()` and
measures nothing.
