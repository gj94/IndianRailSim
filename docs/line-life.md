# Life beside the line (agent linelife, 13 December 2026)

Between stations the land beside the line had houses, rank growth, fields and washing on the
lines, and nobody in it. From a window in Kerala you are never out of sight of somebody: a
gang standing clear in orange vests, a man walking the cess, children who stop and wave, a
woman with a load on her head waiting for the train to pass, a cow on a tether, goats, a
dog on business of its own. This adds them, moving, with no script per figure.

Code: `game/line_life.gd` (placement, props, nodes), `game/line_life_manager.gd` (the one
node), `game/shaders/line_life_figure.gdshader` (people), `game/shaders/line_life_animal.gdshader`
(animals), `game/shaders/line_life_ride.gdshader` (a ridden bicycle), `game/line_life_models.gd`
(generated). Models: `tools/blender/scenery_line_life.py` -> `assets/models/line_life/`.
Tests: `tests/test_line_life.gd`. Looking: `tools/line_life_gallery.gd`, `tools/line_life_window.gd`.
Hooks (one line each): `game/geographic_scenery_chunk.gd` `build()` after the village scenery;
`game/geographic_world.gd` `build()` with the other `prepare()` calls.

**Off switch:** `TRAIN_GAME_NO_LINE_LIFE=1` (read once when the script loads): nothing is
loaded, placed or run. `TRAIN_GAME_LINE_LIFE_DEBUG=1` prints every group as an `xz:` place for
`tools/look.gd` and each tile's counts; `TRAIN_GAME_LIFE_STATS=1` prints the manager's
main-thread time every 600 frames.

## What already existed (not duplicated)

`geographic_life.gd`: still cattle, egrets and goats 30-320 m out and still villagers at house
doors (the older procedural models, the scenery library's batches). `work_sites.gd`: the gangs
at the timetable's engineering restrictions (nodes with a script). `village_scenery.gd`:
yards, washing, shops. Platforms and station forecourts are `platformlife`'s, roads and level
crossings `roadlife`'s, birds and boats `skywater`'s. Everything here is new people and
animals on the railway's own land, the fields and the yards, and all of it moves.

## Who is there

| Who | Where | What they do |
|---|---|---|
| **Permanent-way gang**: five to eight trackmen in orange vests with two pale bands, a crowbar each, and a mate standing by | On the cess (3.4-3.9 m from the nearest track centre), in about half of every 4 km of line, not within 260 m of a station, on a bridge, at a level crossing, by a culvert or a gang hut | Work bent, lifting and driving their bars, until the traveller is about 200 m off; then straighten, stand at ease with the bar planted and turn their heads to the train as it passes |
| **Lookouts**: one about 45 m off each end of the gang, hand flag on a short staff | On the cess, facing the way a train would come | The flag hangs by the leg; with a train within about 450 m the arm goes straight out from the shoulder, green flag hanging from the staff, until it has gone |
| **Keyman** walking his beat: vest, long-handled hammer | The cess path, one in about each 4.7 km, a 44 m beat | Walks (feet planted: the gait's phase comes from the distance), in rain under an umbrella, at night with a hand lamp that shines |
| **Children and grown-ups who wave** (one to four, mostly children) | Half on the trodden cess path, half 4-10 m back in a patch of verge kept bare | Turn their whole body to the train when it is within 100-200 m and wave: grown-ups lift one arm, children often both, and some jump |
| **People waiting to cross**: a load on the head (a sack, a cloth bundle, a basket, a steel pot), a child, a man with his bicycle on its stand (it goes home when he does) | The edge of the cess | Stand, shift their weight, watch the train go by; one hand steadies the load; some hold an umbrella up against the sun |
| **People walking beside the line**, some with a load on the head | The cess path, 36 m at a time | Walk; under an umbrella in rain, and some under one against the sun |
| **Schoolchildren**: two to five, boys with their bags and girls, strung out along 40 m | The cess path, in settled country (a fifth of the 150 m draws there) | Walk to school and home: out only from about 07:30 to 09:30 and 15:30 to 17:00 by the railway's clock |
| **A man on a bicycle** | The cess path, 64 m at a time | Rides (a seated figure on the roadster of `scenery_line_life.py`; `line_life_ride.gdshader` moves the bicycle by the rider's own rule) |
| **Two or three people standing about** | The cess path | Stand turned to each other; look round at the train |
| **Lads on a wall**: one to three, mostly boys, the odd grown-up | Sitting on a compound wall that backs onto the line (the walls of `trackside_details.gd`, 12-13.6 m out; about one run of wall in seven), legs dangling on the railway's side | Sit and watch; six in ten lift a hand and wave as the train passes |
| **Field workers**: three to seven in a ragged row | In paddy 24-210 m from the line, on an absolute 96 m lattice (one cell in three; one more in ten has two to four buffalo or cattle turned out to graze) | Bent double, hands working at the ground; one straightens now and then; a few look up at the train. By nearly half the groups somebody comes along the bund with a load on the head |
| **Round the houses** (15 % of houses 17-120 m from the line; another 12 % have hens, a dog, or a goat or cow tied by the house) | On the side of the house towards the line | A woman sweeping the yard with a long broom; one to three children playing, one of them running up and down the yard; one or two people on a plank bench; somebody come out to watch the train (a third wave) |
| **At the water** (a draw for each 14 m of bank within 150 m of the line, at most four a tile) | The bank of a pond, canal or backwater | A woman beating clothes; an angler with a bamboo rod, lifting it when something bites; one to three bathers, mostly children, waist-deep and splashing; a child watching the water |
| **Cattle on a tether**: a cow or two, a cow and calf, a buffalo in the wet hollows | A patch of the verge 7-11 m from the line, grazed bare, a stake and a coil of rope beside; also by houses | Graze head down, lift the head now and then, swish the tail |
| **Goats**: three to six, some kids, and whoever minds them with a stick on the cess path | The verge, and by houses | Browse; tails flick |
| **Somebody leading a cow or two, or driving a few goats** | The cess path, 32 m at a time | Walk together: the animals keep the walker's pace a few metres ahead (the same seed and rule in both shaders) |
| **Dogs** | Trotting 30 m of the cess path; standing by houses | Trot; turn the head to the train; out at night and in rain too |
| **Hens** (and a cock) | House yards | Peck about |

Density follows the land: a draw every 150 m of line and side whose chance rises with the
houses within 130 m (12 % in open country, 67 % in settled), yards by the houses themselves,
paddy workers only in paddy. On the coast line south of Ernakulam that is somebody about
every 150-250 m of travel on each side, a gang every several kilometres.

**The day:** people come out between six and seven in the morning and go in between half
past five and half past six in the evening by the railway's clock, each at their own time
(and in any case as it gets dark), except the keyman with his lamp, the dogs and some of
the people on benches, who are out at night too.
**Rain** (where it is raining, from the ground water map): everybody goes in except those
who carry an umbrella (the keyman, some of those waiting, walking, standing and watching),
who put it up, and the cattle, goats tied by houses and dogs, whose coats darken; clothes
wet as on the platforms.

## How it works

- **No script per figure, one node.** Placement runs on the scenery tile builders (worker
  threads) and adds MultiMesh nodes to the tile. The only node with `_process` is
  `line_life_manager.gd`: once a frame it writes the camera's position and the people's
  clock into two global shader parameters (`line_life_eye`, `line_life_clock`), and every
  36 s of railway time the hour of the day into a third (`line_life_hour`, for who is out
  only at certain hours). They are added at run time, not in `project.godot`, and none is
  written while nothing has changed (standing still, paused). The clock is the railway's
  (so a pause freezes everybody and fast-forward hurries them; the wall clock in the tools).
- **People** are the MPFB figures of `docs/people.md` (six standing, three seated: the same
  meshes, atlases and vertex colours, read through `passenger_figures.gd`, nothing of it
  changed) with their own materials on `line_life_figure.gdshader`. That shader takes the
  limb turning, the walk with planted feet and the light from `passenger_real.gdshader` and
  adds what people beside a railway do: ten poses chosen by the instance's data (stand, wave,
  field work, gang work, lookout, sweep, wash, carry a load, play, angle), a path walked, run
  or ridden from the clock, the turn of head or body towards the eye, the hi-visibility vest, going in at
  night and in rain.
- **Props** (crowbar, hammer, stick, flag, umbrella and parasol, hand lamp, broom, rod, sack,
  bundle, basket, pot) are small meshes made in code at start-up, one per figure, carrying the vertex
  colours of the arm or head that holds them and drawn with the same instance data: the
  shader moves them exactly as it moves that arm or head, so a flag stays in the hand
  whatever the arm does. Each is modelled in the pose it is used in and taken back to the
  rest pose through the inverse of the shader's arm (`arm_posed`, `arm_rest`).
- **Since 29 December 2026 the people are the new ones** (`docs/people.md`, "Beside the line"): a head and an outfit, two nodes a level where
  there was one, on `passenger_line.gdshader`; what they do and when is `line_people.gdshaderinc`, by the same rules and the same
  instance data as before. Props hang on the bone of the hand. The above is for `TRAIN_GAME_OLD_PEOPLE=1` and for figures without
  clothes of their own yet (the schoolboy). `somebody()` gives one of them alone: the gangs at the temporary speed restrictions (`work_sites.gd`).
- **Animals** (`scenery_line_life.py`): chains of metaballs along the bones, meshed and
  reduced (cow 1176 triangles, buffalo 1208, goat 796, dog 656, hen 372), with plain horns,
  ears and combs; a roadster bicycle (644; on its stand, and with the stand up for a rider),
  a plank bench and a tether stake. Their joints and coats reach the game as a generated
  script (`game/line_life_models.gd`), so no file has to be added to the export. Each vertex says which part it is (body, neck and head, tail, a leg) and
  how far it follows that part's joint; `line_life_animal.gdshader` lowers the head to graze,
  swishes the tail, swings the legs along a path, makes a hen peck, and gives each animal a
  coat (six per kind, piebald patches on some) from its seed.
- **Levels of detail** by the engine's visibility ranges on each group's node: the full
  figure within 11 m, 2800 triangles to 52 m, 700 beyond to 270 m (gangs, lookouts and the
  keyman 460 m). Groups are small (a gang is batches of three) so the distance is the
  group's. A group that no track comes near (a yard, a field, a bank) has only the levels
  it can be seen at from the nearest track, so most groups are one or two nodes, not three. Shadows from the two nearer levels only.
- **Deterministic:** every draw is a hash of absolute chainage (bins along the reference
  alignment, as `pway_scenery.gd`) or of absolute map position (houses, the paddy lattice,
  bank points). Nothing reads or advances the tile's random sequence. A rebuilt tile and a
  rebased origin give the same people in the same places (`test_a_rebuilt_tile_is_identical`).
- **Clearances:** nobody stands nearer a track centre than the tracks' 3.15 m envelope plus
  0.1 m (the gauge asks 2.36 m, `docs/lineside-clearance.md` asks 1.75 m of people); a
  walker's whole path is checked every 4 m, and against the straight line the shader walks.
  Cattle and goats keep 5.5 m and more. Nobody stands between tracks (a
  place with another track within 14 m further out is refused), nor in a tunnel. Off bridges, level crossings (the permanent way's
  `busy` list), station sites (110 m; gangs 260 m), roads, buildings, village yards' own
  things (the tile's occupancy), water, platforms; not on the Walayar ghat.
- **The verge keeps off them, and nothing else changes:** each standing place is added to
  the tile's `pway_placed` list (the permanent way's own, which `verge_growth.gd` reads), so
  the rank growth leaves a 2.6 m disc bare round it. Head-high growth hid anybody placed in
  it, so people near the line stand on the trodden cess path or where the verge's own
  fields say the ground is most cleared (`_clearing`). Nothing is added to the tile's
  occupancy: the first version did, and that changed the planting (in one cab view +0.9 M
  primitives, none of them people). With the discs the trees and the planting are exactly
  what they are with the switch off.
- **Threads:** figures, materials, props and animal models are loaded and made on the main
  thread in `prepare()` before the builders start and are read-only after (`make_read_only`);
  builders only read them and build their own nodes. No shared container is written from a
  builder.

## Sounds these would need (for `soundlife`)

None is made here. In order of what a traveller would hear: children shouting and calling
as the train passes (wavers; brief, Doppler-shifted, only at low speed or stopped); the
ring of a crowbar or beater on ballast and rail from a gang heard from a stopped or crawling
train, and the lookout's whistle before the train reaches them; a dog barking at the train;
a cow lowing, goats bleating, a cock crowing at dawn and hens; the slap of wet cloth on a
washing stone; a broom on a swept yard; a bicycle bell at a foot crossing.

## Rebuild

```
"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" --background --factory-startup --python tools/blender/scenery_line_life.py
<godot> --headless --path . --import
<godot> --headless --path . --script res://tests/run_tests.gd -- --filter=line_life
<godot> --path . --resolution 1600x900 --script res://tools/line_life_gallery.gd -- --set=gang --eye=near
```

## Cost

**Main thread** (`TRAIN_GAME_LIFE_STATS=1`, a journey through the dev launcher): the manager
averages **0.001-0.008 ms a frame**, worst frame 0.016-0.062 ms (0.21 ms once, in the
first window after a start). It is two global shader parameters a frame and a third now and then. Start-up: `prepare()`
takes 0.24-0.5 s on the main thread behind the loading screen (nine figures the game loads
anyway for its passengers, the animal models, the props). No node is made on the main
thread after that: the people are part of each scenery tile, built on its builder thread
(15-240 ms of a builder's time a tile, a quarter of it finding the walls, measured with seven agents' work running) and
attached with it.

**GPU** (`tools/look.gd --gpu --aa --time=08:30`, 1600 x 900, `TRAIN_GAME_NO_LINE_LIFE=1`
for off, runs alternated on, off, on, off, 13 December 2026 with the finished code; seven
agents were rendering, so the milliseconds swung between 6 and 190 from run to run and say
nothing; draws and primitives are exact, and the two runs of each agreed):

| View (cab 30 m before the place; low beside the track) | Off: draws / primitives | On: draws / primitives | Change |
|---|---|---|---|
| Kottayam line, a gang of seven with its lookouts (xz:25214,46055), cab | 3596 / 9.382 M | 3627-3636 / 9.442-9.452 M | +31 to +40 draws, +60 to +70 thousand |
| the same, low | 3748 / 9.914 M | 3783-3793 / 9.997-10.008 M | +35 to +45, +84 to +94 thousand |
| Coast line, settled, two cows on the verge (xz:1547,19370), cab | 3461 / 11.902 M | 3481-3485 / 11.918-11.920 M | +20 to +24, +16 to +18 thousand |
| the same, low | 3450 / 12.764 M | 3469-3470 / 12.780 M | +19 to +20, +16 thousand |
| Kozhikode line, Kallayi-Feroke, cab | 2754 / 10.309 M | 2770 / 10.317-10.318 M | +16, +7 to +9 thousand |
| the same, low | 2765 / 10.950 M | 2781-2783 / 10.957-10.959 M | +16 to +18, +7 to +10 thousand |
| Palakkad line, Palakkad-Parli, cab | 3601 / 16.567 M | 3607-3610 / 16.570-16.571 M | +6 to +9, +3 to +4 thousand |
| the same, low | 3521 / 14.807 M | 3527-3530 / 14.810-14.811 M | +6 to +9, +3 to +4 thousand |

So at most +45 draws and +0.09 M primitives in the densest view found (budget +120 and
+0.8 M). A last pair with the frozen code at 10:05, when the GPU happened to be
quieter (5-9 ms a frame), gave the same counts and, on / off: the gang 5.09 / 6.20 ms (cab)
and 5.27 / 5.53 (low), the cows 5.52 / 6.13 and 5.60 / 6.35, Palakkad 9.05 / 8.14 and
8.43 / 7.32, Kozhikode 5.98 / 11.74 and 5.93 / 10.66: no cost that shows above the noise. In the one pair of runs taken while the GPU was quiet (an earlier version, the
gang view) it was 5.32 ms on against 5.40 ms off: inside the noise; to be measured
properly on a quiet PC. Shadows: only the two nearer levels of people (within 52 m) and
the cattle cast one. Textures: none new but one 16 x 8 palette for the props.

## Tests

`tests/test_line_life.gd` (13 tests, about 2 s, headless): a synthetic double line across
25 tiles with a station, houses, compound walls and paddy. Everybody appears and is sparse;
nobody (nor either end of a walker's path) within 3.24 m of a track centre; trackmen on the
cess, at rail level, in vests; cattle and goats 5.5 m and more out; nobody in the station
site, off their tile or in the boundary wall's line; wall sitters on the walls at the
walls' height; field workers in paddy and yard people off railway land; schoolchildren and nobody else carry the school-hours flag; a rebuilt tile is
identical; the instance data is what the shaders read; the switch leaves everybody out;
a prop taken to the rest pose and posed again comes back to where it was.

## Looking at them

- `tools/line_life_gallery.gd`: the figures on a bare floor (`--set=people|gang|animals|walk|yard`,
  `--eye=near|mid|far`, `--night`, `--rain`), a few seconds.
- `tools/line_life_window.gd`: `tools/look.gd` with its film taken from a passenger's window
  seat, looking out to one side (`--window=left|right`): how the life beside the line is
  mostly seen. `tools/look.gd --film` is the cab.
- `TRAIN_GAME_LINE_LIFE_DEBUG=1` prints `LINELIFE <who> xz:<x>,<z>` for every group as
  tiles build; `TRAIN_GAME_LINE_LIFE_GANG_BIN=700` puts a gang in about half of every 700 m.

## Judged against

The user's own video frames (`.local/scenery-agents/reference/`, private) show the land the
people stand in: rank growth to the cess, walls, yards, ponds; they hold almost no people
(a person on a bridge parapet), so the people follow what is on every Kerala journey:
- Gangs and their look-out men, hand signals: Indian Railways Permanent Way Manual, the
  chapters on gangs and on protection of track
  (https://indianrailways.gov.in/railwayboard/uploads/codesmanual/IRPWM/PermanentWayManualCh2_data.htm);
  IRFCA gallery, gangmen (https://irfca.org/gallery/GeneralScenes/Gangmen.jpg.html).
- Keymen and patrolmen, the monsoon and night patrol with lamp and flags: the same manual,
  the chapters on patrolling and on trolleys and lamps
  (https://indianrailways.gov.in/railwayboard/uploads/codesmanual/IRPWM/PermanentWayManualCh10_data.htm ,
  https://indianrailways.gov.in/railwayboard/uploads/codesmanual/IRPWM/PermanentWayManualCh11_data.htm):
  a white hand-signal lamp at night, flags by day; lookout men posted to warn a gang of an
  approaching train. The on-ground staff in pictures: Google Arts & Culture, "Everyday
  Heroes" (https://artsandculture.google.com/story/2wWB51Zv8rLtJA).
- Cattle: the Vechur and the crossbreds of Kerala are small, light-boned cattle with short
  horns; goats the Malabari; buffalo in the wet land.

## Known limits

- Reactions are to the camera, not to trains: a gang does not stand clear for a train you
  are not on, and it stands clear for a free camera too.
- People on a path walk (or ride) it one way and fade out and in at its ends; nobody turns
  round. A rider's legs go up and down from the hip only; his wheels do not turn.
- The seated figures are the passengers' (adults); the lads on the walls are those, smaller.
  Children out of school (playing, bathing, minding goats) are the grown-ups' figures made
  small, because the one child figure carries a school bag; right at 10 m, not close up.
- Animals are low-poly (300-1200 triangles) with no texture: right at 8 m and beyond from a
  moving train, plain if a train stops beside one. Legs bend only at the hip and shoulder.
- No sound (see the list above). Nobody on roads or at level crossings (`roadlife`), on
  platforms (`platformlife`) or in boats (`skywater`).
- The planting does not know where people in yards and fields stand (nothing is added to
  the tile's occupancy, so that the planting stays as it was): now and then somebody
  stands in a garden shrub. Near the line the verge is kept off them.
- A wall sitter trusts `trackside_details.gd` to have built its wall where its rule says.
- No toddy tapper, swing, well or tea-shop reader yet.

## What the user should playtest

1. Ride in a window seat (V, or passenger view) on the coast line south of Ernakulam at
   line speed: somebody every few hundred metres; children who turn and wave with one or
   both arms; lads on a compound wall; a cow or two grazing in a bare patch with a stake;
   goats and whoever minds them; a woman with a load on her head waiting at the cess.
2. From the cab: a keyman in an orange vest walking the cess; some kilometres on, a
   lookout's green flag held straight out, then the gang standing clear with their bars,
   heads following the train. Slow to a crawl past them.
3. Through paddy (Kuttanad, the Kottayam line south of Kottayam, the Palakkad plain):
   rows of people bent in the fields, somebody on the bund with a load, buffalo grazing.
4. By ponds and canals: a woman beating clothes, an angler with a rod, children bathing.
5. Start a journey at 08:15 and another at noon: children with school bags walk the cess
   path in the first, not in the second.
6. Dusk to night: people go in one by one; the keyman goes on with a lamp; dogs stay out.
7. Heavy rain: the land empties except the keyman and a few others under black umbrellas,
   and the cattle.
8. Pause: everybody freezes with the passengers; fast-forward hurries them. Frame rate: F10
   with and without `TRAIN_GAME_NO_LINE_LIFE=1`.
