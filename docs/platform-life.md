# Platform life (agent platformlife, 13 December 2026)

A platform had people who stand, sit and shift their weight (`docs/people.md`). What a
traveller in Kerala remembers of a platform is the people who work it and what a train does
to them. That is what this adds, on by default:

| Who / what | What they do |
|---|---|
| **Station master** (white shirt and trousers; every station that is not a halt) | Waits a few metres along from the station building, hands behind his back. When a train comes within 650 m he walks out to two steps from the edge. To a train that **runs through**, and to one that **pulls out**, he holds out a **green flag** (a **green hand lamp** at night), turned towards it, until its last coach has passed; the flag streams in the train's wind. A train booked to stop gets no flag while it runs in. Then he walks back. |
| **Pointsman** (khaki; small and town stations whose platform runs on more than 60 m beyond the office) | Stands near the far end of the same platform and does as the master does: out to the edge for a train, the green flag (the lamp at night) to one that runs through or pulls out. |
| **Tea seller** (steel can with a tap in the left hand, paper cups hooked on it), **snack seller** (cane basket on the head, one hand up to steady it) and, at big stations, a **drinks seller** (a blue bucket of water bottles and coloured drinks) | Walk a beat of up to 64 m along the platform, 1 to 1.6 m from the edge, weaving round whoever waits there; long waits at the ends, short stops on the way where they turn to the people waiting. When a train **runs in** they stop and watch it. Along a train that **stands** they go from window to window: a few metres, stop and face the coach for three to six seconds, on again, and back along it. |
| **Porters** (red shirt, dark lungi; two at a major station, one at a town station) | Wait near the station building with the last load at their feet. When a train stands at their platform they walk to it, a suitcase and a bag come down onto the head (right hand up to steady it), they carry it back and set it down. While they wait, a fast train sends them a pace back past the load, eyes on it, and home again after it. Each porter's case and bag have colours of their own. |
| **Drinking-water tap** (every station but halts, where there is room) | A cement stand with a steel trough, two brass taps, a blue enamel plate, a tumbler, wet floor in front, against the back of the main platform; somebody stands at it drinking from a glass. (The station's own water stand needs a wider platform than any on the map.) |
| **Passengers strolling** (one to four) | Ordinary passengers (a woman in a sari, an office-goer with his bag, an old man...) walk a stretch of up to 44 m further back than the sellers and stand a long while at each end. They stop and watch a train that runs in. |
| **People seeing somebody off** (one to five) | Stand near the edge. They watch the train that stands, and when it pulls out they turn after it and **wave** for about ten seconds. |
| **Refreshment trolley** (two at a major station, one at a town station, one at a third of the small ones) | A steel trolley against the back of the platform: glazed shelves of packets, jars and bottles on the counter, a tea urn, bananas hung at one end, a red, yellow and green band round its roof (no lettering). Its **keeper** stands at the urn end, a **buyer** in front; some buyers hold a glass of tea. (The station's own kiosk and tea stall need platforms wider than any on the map, so until now no platform sold anything.) |
| **Dog** (one, two at a major station) | Asleep against the back of the platform or by a column row: the ribs rise and fall, an ear flicks, the tail thumps now and then. Four coats. |
| **Stray dog on its feet** (one at major and town stations, at half the small ones) | Trots a stretch of the main platform near its back (legs in diagonal pairs by the distance covered, head up, tail waving), stands a while looking about, trots back. Stops for a train that runs in. |
| **Crows** | In twos and threes on the open ends of the platforms: look about, peck, hop a step. They **fly up** when a train moves on their track or when you walk to within 4.5 m, and come back after half a minute. Others sit along the ridges of the sheds. |
| **Pigeons** | On the tie beams under the sheds, in ones, twos and threes: blue-grey, plump, looking about. They stay. |
| **Parcel trolley** (major and town stations) | A four-wheel platform trolley loaded with cartons, sacks and a bundle, near the station building. |
| **People asleep at night** (two to nine) | From 21:30 to 05:30, along the back of the platforms under the sheds, in twos and threes: on a cloth, under a sheet in one of six colours, head on a bag, chappals beside them; the chest rises and falls. Gone by day. |
| **Moths round the lamps** | At night a small cloud of moths circles under each lamp head of every other lamp post on the open platforms. |
| **Station clock** | The hands show the railway's time (they stood at three o'clock). The clock now hangs on an arm beside its column: on the column's own axis its two faces were inside the column and could not be read. |
| **Ceiling fans under the sheds** | The blades turn, each at its own speed; one in five is switched off. |

Nobody is at a through halt; a halt has no station master.

**Off switch:** `TRAIN_GAME_NO_PLATFORM_LIFE=1` (read once when the scripts load): no people,
animals or trolley; the clock shows three o'clock and the fans stand still, as before.
`TRAIN_GAME_LIFE_STATS=1` prints the manager's cost every ten seconds, which station is awake,
each time a flag goes up or down, a porter sets off for a train, and a seller starts or stops
working along one.

## How it knows about trains

`game/platform_life_manager.gd` reads, four times a second, the trains the game is drawing
within 2.2 km of the camera (`main.gd` `train_views`: the scene positions of each train's first
and last vehicle and three between), each one's speed (`Train.speed`), the track edges it
stands on (`Train.path`: a train is on a platform road when that road is among them, with no
measuring) and the station of the call it is running towards
(`Train.timetable.stops[index].block`, when not `at_stop`). Which trains are near is looked up
once a second (the day has hundreds). It changes nothing: nothing under
`sim/` is touched and no train, signal or passenger knows these people exist. A train with
no timetable (a solo drive) counts as running through.

- flag: a moving train that is not booked to stop here, from 240 m off and closing until its
  tail has gone by; so also a train that has just started from the platform. Only for trains
  within 45 m across of where the master stands (at a big junction the far platforms' trains
  get none).
- sellers, strollers and porters: a train standing on their own platform road, where it
  overlaps their beat; one that moves there makes sellers and strollers stop and watch.
- wavers: a train that stood on their road abreast of them and then moves.
- crows: a train moving at more than 2 m/s on their platform's road alongside them (9 m/s for
  those on the shed ridges); the camera within 4.5 m of one on the ground.

Seen in the game (K1 from Ernakulam, 13 December, the stats' own lines): `ERS master: flag up
07:15:08` as K1 pulls out; `TNU master: flag up 07:18:44`, `TNU pointsman: flag up 07:18:57`,
`TNU master: flag down 07:19:13` as it runs through Tirunettur; `KUMM snack: works along a
standing train 07:23:03`; `KUMM master: flag up`, `KUMM pointsman: flag up 07:24:26` as it
leaves Kumbalam; at Ernakulam `porter: goes to train L131` twice and the sellers working
along the trains at the main platform.

## How it is built

- `game/platform_life_plan.gd` — who and where, plain data from the railway alone, the same
  every time for a station. It runs inside the station's build on a worker thread (the hook is
  one line in `geographic_railway_chunk.gd` after the luggage) and in tests headless. Everybody
  is planned on the walker's own map (`platform_navigation.gd`): never inside a column, bench,
  stall, stair, waiting passenger or bag, never nearer than 0.9 m to the edge; a beat is cut
  where the floor is taken and steps from lane to lane (at most 0.8 m sideways in a metre) round
  people. The master's spot, the porters' waiting places, the trolleys and the sleepers are
  kept clear of the walkers' beats, and no seller crosses between the master and the edge.
  Nobody who stands, and nothing, is planned within 2.6 m along the platform of where a
  player on foot is put down (`trackside_start.gd platform_spot` on each platform,
  `railway_times.gd station_spot` for the station): in the first game run the
  master showed his flag from exactly where the player stood.
- `game/platform_life.gd` — one node per station (`PlatformLife`, under the station's root, so
  it streams and rebases with it). It has no `_process`. Batches are made one a frame as the
  camera approaches (`build_some`), people as the railway's figures in four MultiMeshes per
  figure kind (full, mid, low, shadow-only low mesh: the crowd's own distances and slack), what
  they carry as one instance each in a MultiMesh per kind.
- `game/platform_life_manager.gd` — the only node that runs: it adds itself to the tree's
  root when the first station enters the scene. Each frame: stations within 270 m of their
  people are awake (usually one, often none); awake stations `think` at 4 Hz (trains, level of
  detail a third of the people at a time, crows a fifth at a time) and `step` every frame, which
  touches only people who are walking, turning or moving an arm: a person who stands is
  written once and then skipped, a seller waiting at the end of the beat is skipped until the
  wait is over, a walker beyond 10 m is moved every second frame, beyond 25 m every third,
  beyond 60 m every fifth, behind the camera every sixth.
- `game/platform_life_figures.gd` — the staff as figures: the railway's MPFB people under a
  material of their own (`passenger_figures.gd` `variant()`, new): whites for the master, khaki for the pointsman, red
  shirts and dark lungis for porters, a left arm that hangs still because it carries a can or
  a bag, and another raised-arm pose. The shader's `hold_pose` (the arm that holds an umbrella)
  became a uniform with the old value as its default, so everybody else is drawn exactly as
  before; the master's holds the flag out, a porter's and a snack seller's reaches up to the
  load on the head. `hand()` works out where that puts a fist, as the shader turns the arm.
  **Since 29 December 2026** all of them are the new people (`docs/people.md`, "People who work"); the above is what is
  drawn with `TRAIN_GAME_OLD_PEOPLE=1`, and for a role whose clothes are not made yet.
- `game/platform_life_props.gd` + `game/shaders/platform_life_prop.gdshader` — flag, lamp, tea
  can, bucket of bottles, basket, head load, glass, dog asleep, dog on its feet, crow, parcel trolley, refreshment trolley, water tap, sleeper, moths, clock hand, fan rotor: made in code
  (36-1014 triangles, vertex colours, no textures), one material. The shader flutters the
  flag, lights the lamp's lens, breathes the dog, runs the crows (looking, pecking, hopping,
  taking off with beating wings and coming back, all from the time it was startled), turns
  the fans, sends the moths round their lamps, lets the sleepers breathe and sets the clock's
  hands from the railway's time of day. None of that costs the
  main thread anything.
- Walking uses the people's own rules (`docs/people.md`): the gait phase advances by the
  distance covered over the stride drawn, pace and stride ease together, so feet stay planted
  (tested to 4 mm a frame at 30 Hz); headings turn through corners and about-turns go round.
- Time is the railway's (`world.time`): pause freezes everybody, fast-forward speeds them up.

`station_dressing.gd` leaves the clock's hands and the fan blades to this feature when it is on
(`LIVE`), and hangs the clock 0.46 m to the track side of its column (`CLOCK_ARM`).

## Threads (docs/thread-audit.md)

The plan runs on the station builder: it reads the graph and the station (as the crowd plan
and the walker's map do) and writes only its own return value; no static is written
(`_dressed`, `off`, `LIVE`, `log_events` are set when their scripts load, on the main thread,
and only read). The node is added to the station's detached root, like the waiting crowd.
The manager reads the game's trains on the main thread, as the passenger crowd does each
frame; while a time skip runs (a worker steps the railway then) it reads nothing and the
platforms stand still behind the skip's screen.
Meshes, materials and figure variants are made on the main thread only (the manager warms
one prop mesh a frame at start; `Figures.variant()` takes the figures' lock).

## Cost

**Builder threads.** Planning a station takes 4 to 14 ms at a halt or a wayside station and
27 to 76 ms at a major one (measured headless on the loaded PC), inside that station's build
on its worker; it was 190 ms before the walker's obstacles were sorted into cells.

**Main thread.** Nothing runs for a station out of reach (270 m beyond its people). For the
station the camera is at, the manager costs, per frame:

| Measured | Average | Worst frame |
|---|---|---|
| Headless, the station's own work (`think` four times a second + `step` every frame, 6000 frames at 60 Hz), Ernakulam Jn (23 people), no train / a train standing / a train through | 0.013 / 0.019 / 0.018 ms | 0.48 ms |
| The same at Thiruvananthapuram Central, Kottayam | 0.014 to 0.021 ms | 0.39 ms |
| The same at Kumbalam (8 people) | 0.003 to 0.004 ms | 0.26 ms |
| Headless again at 10:06 with everything in (24 people at the big three: the drinks sellers and the dog on its feet added), the PC busy with seven agents: Ernakulam Jn, Thiruvananthapuram Central, Kottayam | 0.021 to 0.039 ms | 0.30 to 0.80 ms |
| The same at Kumbalam | 0.006 to 0.008 ms | 0.24 ms |
| In the game on foot at Ernakulam Jn, 07:10 (`TRAIN_GAME_LIFE_STATS=1`; 23 people, 5 trains near, 4 to 11 people busy), the game at 21 to 37 frames a second | 0.063 to 0.094 ms | 0.35 to 0.49 ms |
| The same place at 10:10 with everything in (24 people, 3 to 10 busy), the game at 36 to 54 frames a second, eleven ten-second windows | 0.044 to 0.073 ms | 0.24 to 0.37 ms |
| The same place at 09:38 with the PC overloaded (the game at 4 to 5 frames a second, each pose written taking 11 to 12 microseconds instead of 2 to 3) | 0.081 to 0.132 ms (0.11 to 0.18 in the first seconds after loading, 12 people walking) | 0.28 to 0.98 ms |
| The same, riding K1 out of Ernakulam (33 frames a second) | 0.069 to 0.076 ms | 0.29 to 0.37 ms |
| In the game on foot at Kumbalam with K1 calling (7 to 12 frames a second, the PC overloaded) | 0.045 to 0.052 ms | 0.11 to 0.15 ms |
| Riding K1 at four times speed from Ernakulam through Tirunettur to Kumbalam (26 to 30 frames a second): between stations | 0.003 ms | 0.04 ms |
| The same ride: passing Tirunettur and standing at Kumbalam (6 and 8 people) | 0.044 to 0.045 ms | 0.50 to 0.53 ms |
| The same ride: the frames in which a station's batches are made ahead of the train | | 0.36 to 0.60 ms a step |

Per frame at Ernakulam in the game: about 0.006 ms looking at the trains, 0.015 ms thinking,
0.04 to 0.055 ms moving people (8 to 13 microseconds for each pose written: four to six calls
to the renderer). Looking and thinking happen four times a second, and never more often than
every sixth frame, so at a low frame rate their share of a frame does not grow without limit
(one run at 12 frames a second with 11 people walking averaged 0.113 ms; before that bound, 6
to 8 frames a second gave 0.15 ms). The first frame a station is in reach when a journey
starts there builds all its batches at once (9 to 110 ms, on the loading screen); approached
along the line they are made one a frame beforehand (the things sixty a frame), each step
under 0.6 ms, and waking the finished station costs 0.04 ms. While scenery
streams in, the frame's first call to the renderer carries out the renderer work the builders
queued (up to 1.7 s in one overloaded fast-forward run): the stats line times that apart
("not this node's"). The stats' own event lines are printed with the ten-second line, outside
the timing (a print inside it cost 4 to 8 ms).

Outside the manager's own figure: the six staff materials (master, pointsman, porter, two
sellers' figures, the woman who waves) are figures like the rest, so the people's clock
(`passenger_figures.gd set_time`, once a frame from the passenger crowd) sets six more
shader values a frame once they exist, about 0.01 ms.

A next step, if the cost of moving people matters: write each batch's instances as one
buffer a frame instead of two calls a person.

(Seven agents were running Godot on this PC all night, so every timing here includes time the
process was not running; the headless figures were the same to within a factor of two between
runs.) What it is made of: a person who stands costs nothing after being written once; a
walker costs 2 to 3 microseconds a frame headless and about 15 in the game; the trains near the camera are
counted once a second and read four times a second.
Building a station's batches is spread one batch a frame from 350 m before the people come
into reach, and the prop meshes are made one a frame when the game starts.

**GPU.** `tools/look_platform_life.gd --gpu --aa`, 1600x900, `TRAIN_GAME_NO_PLATFORM_LIFE=1`
against on, back to back (13 December 2026, about 09:35, with everything described here; GPU milliseconds were 4 to 50 ms
either way with other agents rendering and say nothing):

| View | Draw calls off / on | Primitives off / on | Added |
|---|---|---|---|
| Ernakulam Jn, on platform 1, 6 m from the master | 3349 / 3409 | 10,699,608 / 10,809,584 | +60, +110 k |
| Ernakulam Jn, aerial | 2159 / 2193 | 7,528,581 / 7,572,862 | +34, +44 k |
| Ernakulam Jn, 5 m from the refreshment trolley | 3163 / 3223 | 9,035,746 / 9,162,033 | +60, +126 k |
| Kumbalam, 6 m from the master | 3567 / 3608 | 8,867,443 / 8,930,191 | +41, +63 k |
| Kumbalam, aerial | 2132 / 2153 | 9,080,906 / 9,098,205 | +21, +17 k |
| Kumbalam, 5 m from the refreshment trolley | 3473 / 3514 | 9,099,604 / 9,182,392 | +41, +83 k |

At most +60 draw calls and +0.13 M primitives (budget +120 and +0.8 M). The people are the
cost: a figure within 16 m is 12 to 20 thousand triangles, as in the waiting crowd. A first
version drew every person in every batch of their figure (hidden ones as zero-size instances):
+77 draw calls and +207 k at Ernakulam; now each batch draws exactly the people at its level
of detail and an empty batch is not drawn. No new textures; two shaders' worth of materials
(the people's own shader, the prop shader).

## Looking at it

`tools/look_platform_life.gd` (its header has the usage): `tools/look.gd` with views that
stand beside a master, seller, porter, waver, dog, crow, trolley, fan or clock hand, a
stand-in train of boxes that runs through, stands, runs in or pulls out on that person's
road, a camera that follows a walker, and contact sheets of consecutive frames:

```
<godot> --path . --resolution 1600x900 --script res://tools/look_platform_life.gd -- --at=ERS --views=life-master@3.2_-1.3 --train=through --lead=15 --shots=12 --every=.8 --cell=640
```

Tests: `tests/test_platform_life.gd`, 18 (plan deterministic and on free floor at every
large station; what a big station has; no life at through halts, no master at halts; nobody
where a player on foot is put down; the master flags a through train and goes back, and keeps
the flag down for a stopping one; a seller works along a standing train without sliding feet;
a porter fetches a load and sets it down; a train is known by the road it stands on; crows
go up from a walker and from a train; people who only stand, and sellers who wait, cost
nothing; each batch draws only the people in reach; the builder's hook on worker threads gives
the main thread's plan; props are small).

## References

No photographs were fetched tonight. The things were judged against what a traveller on these
lines knows and against two frames of the user's own video (`.local/scenery-agents/reference/`,
private): 45 (Ernakulam: a flat hand cart loaded with packs of bottled water outside the
station master's office: the parcel trolley's place and load) and 07 (Kollam: a stall with red,
yellow and green signage under the shed: the refreshment trolley's band). Those frames show
platforms that are nearly empty between trains, so the numbers are kept small: 24 working or
strolling people at the largest stations, 8 at a wayside station (over the whole map: 83
masters, 69 pointsmen, 197 sellers, 53 porters, 150 strollers, 187 wavers, 65 trolleys with
their keepers, 83 taps, 104 dogs, 339 sleepers).

## Sounds these would need (not made: sound is another agent's)

- Tea seller: the call ("chaaya, chaaya... kaappi"), every ten seconds or so while he walks,
  quicker along a standing train; the clink of the can's lid.
- Snack seller: his call ("vada, vada... pazhampori").
- Drinks seller: his call ("vellam, vellam... cool drinks"), bottles knocking in the bucket.
- Water tap: water running into the steel trough, a tumbler set down.
- Pigeons: cooing under the sheds by day.
- Dog on its feet: claws on the paving close up.
- Station master: nothing for the flag; a hand bell or the station bell before a departure
  would go with him walking out.
- Porters: sandals slapping at a fast walk; the thump of the load set down.
- Crows: caws on the ground, a burst of wing beats and alarm calls when they go up from a
  train, caws from the shed roof.
- Dog: nothing asleep (a single bark at a passing train would be enough).
- Ceiling fans: a low hum under the sheds, louder near a fan that turns fast.
- Refreshment trolley: steel glasses, a kettle hiss.
- People asleep at night: nothing (the station should be quieter then).

## Known limits

- The flag is shown only to trains within 45 m across of the master (so not to trains at the
  far platforms of a big junction) and only by the master: no guard on the train answers it
  (people on trains are another agent's).
- Sellers walk their beat and stop at windows, but nothing changes hands: nobody on the train
  leans out for a glass of tea.
- Porters only fetch from a train (they walk to it empty and come back loaded); the load
  appears on the porter's head while he stands at the train, and the load left at his feet goes
  when he next walks off.
- Wavers stay where they are after the train has gone.
- A seller pauses for a train only when its engine reaches him, not as it comes into sight.
- The staff are the men's figures: no woman porter, seller or station master.
- Nobody is planned at SRRA, SRRB and ERSD (no populated platform there).
- The dog on its feet is a simple model (a body, four two-piece legs, a head): right at
  platform distances, plain close up. `STRAYS` in `platform_life_plan.gd` leaves it out.
- The walker on foot passes through sellers, porters, the trolleys, dogs and sleepers (they
  are not on the walker's map; the waiting crowd is).
- The stand-in train of `tools/look_platform_life.gd` is a row of boxes; the real train is
  only in the game runs.

## Playtest

1. Ride K1 from Ernakulam Junction (07:15) and look out on the station-building side: as it
   pulls out the master at Ernakulam shows his flag; at Tirunettur (07:18, K1 runs through) the
   master in white outside his office and the pointsman in khaki at the far end both hold out
   a green flag; at Kumbalam (07:23) get down, or watch from the door: the snack seller comes
   along the train, and when it starts the master and the pointsman flag it away.
2. At night the same: green hand lamps. After 21:30 people sleep under sheets along the back
   of the bigger stations' platforms; moths circle the lamps of the open platform.
3. Ernakulam Junction, Thiruvananthapuram Central, Kozhikode, Coimbatore: walk a platform. A tea
   seller with a steel can, a snack seller with a basket on his head and a drinks seller with a
   bucket of bottles walk up and down; when a train stands they work along it, stopping at the
   windows. Porters in red wait near the station building and go to the train, coming back with
   a suitcase and a bag on the head, and set it down.
4. When a train pulls out, look along the platform for the one or two people waving after it.
5. The refreshment trolley against the back of the platform with its keeper and a buyer; the
   drinking-water tap with somebody drinking; the loaded parcel trolley near the office.
6. Passengers strolling along the platform; a dog trotting along the back of it; another asleep
   by the wall or a column, its ribs moving.
7. Walk up to the crows at the open end of a platform: they fly up; stand back and they return.
   Watch them go up from an arriving train. Crows along the shed ridges, pigeons on the beams
   underneath.
8. Look up under a shed: fans turning at different speeds, and the clock on its arm showing
   the railway's time (pause and fast-forward: the hands follow).
9. Among the waiting crowd: the people who stand with their hands behind their backs.
10. Frame rate at a big station should be what it was; `TRAIN_GAME_NO_PLATFORM_LIFE=1` to compare.

## Pictures (`.local/life/platformlife/`, not committed)

- `game/tnu-trackside.png`, `game/tnu-trackside2.png` — in the game: the master at Tirunettur
  holds out the flag, and K1 runs through past him (07:18:47, 07:18:56).
- `game/kumm-final3.png` — in the game, on foot at Kumbalam as K1 pulls out.
- `game/tnu-rain.png` — the same run-through at Tirunettur in heavy rain: the master under the
  shed with his flag out.
- `final/life-KUMM-life-master3.4_-1.3-sheet0.png` and `-sheet1.png` — 24 frames: the master
  waits with his hands behind his back, the flag goes out, the train passes.
- `r12/life-KUMM-life-pointsman4_-1.2-sheet0.png` — the pointsman by the starter signal.
- `final/life-TVC-life-snack4_-1.0-sheet0.png` — Thiruvananthapuram Central: the snack seller
  at a standing train, a passenger strolling past.
- `r3/life-ERS-life-tea1_3.2-sheet0.png` — the tea seller's walk, from the side.
- `r3/life-ERS-life-porter4.5_0.9-sheet1.png` — a porter carries a load back and sets it down.
- `r5/CLT-1200-life-stall5_-1.0.png` — Kozhikode: the refreshment trolley on an island platform.
- `r14/KUMM-1200-life-tap2.6_-1.7.png` — the water tap and the trolley's bananas.
- `final2/life-ALLP-life-stray1.6_-2.8-sheet1.png` — the dog trots along Alappuzha's platform.
- `r8/life-ERS-life-crow.405.5_0.3-sheet0.png` — crows go up.
- `r10/ERS-2200-life-moths3.5_0.5.png`, `r4n/life-ERS-life-master3.2_-1.3-sheet0.png`,
  `r7n/ERS-2300-life-sleeper.43.5_-1.4.png`, `final-night/KUMM-2300-life-master4_-1.2.png` — night:
  moths, the green lamp, a sleeper, the clock at eleven.

## Stations with no trains (22 December 2026)

A station no train of the loaded day calls at is open but quiet (`game/station_calls.gd`): the
station master, the pointsman, a stray dog and the birds, and at most two people sheltering on
the benches. No waiting crowd or luggage, sellers, trolleys, porters, strollers, wavers or
sleepers; one auto at the stand and no taxis; no murmur, hooting or tea glasses; nothing announced.

Which stations those are is read from the timetables of all the day's trains, never from a list,
so a station fills when a day with a call there is loaded. It is settled once for each railway,
when the scenery is built: a service added or deleted during play changes the platforms
at the next load. A station with calls is exactly as before, however long until its next train.
A railway with no timetable (tests, tools) has its people everywhere; `tools/look.gd --day` reads
the shipped day first. Tests: `tests/test_station_calls.gd`, `test_station_forecourt.gd`.
