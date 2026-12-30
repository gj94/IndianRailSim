# Road life (agent roadlife, 13 December 2026)

The roads seen from the train, in use. The road traffic of 6 December
(`docs/road-traffic.md`) already drove cars, autos, two-wheelers, buses and lorries on the
mapped roads, kept left, gave way and stopped at level crossings. What a traveller saw of
it at a level crossing was almost nothing: the barriers come down with the train 700 m off,
the camera riding it has only just come within the traffic's reach, and in the 25 seconds
before the train is on the crossing one or two vehicles arrive (`.local/life/roadlife/base/`:
an empty gate at lc#12, one motorcycle at lc#138). Nobody walked a road, nobody waited for
a bus, nothing stood parked, and no gateman stood at any gate.

Code: `game/road_life.gd` (the switch, figures, the bicycle, riders' shapes, the flag, the
people's material), `game/road_life_sim.gd` (extends `road_traffic_sim.gd`; the node runs it
when road life is on: seeding, filtering, the gateman, walkers, bus stops, parked things),
`game/shaders/road_life_flag.gdshader`; hooks and fields in `road_traffic_sim.gd`, stops and
parked things per piece of road in `road_traffic_lanes.gd`, the stepping and the buffers in
`geographic_road_traffic.gd`, two new kinds and rounded riders in `road_vehicles.gd`, the
run-on in `road_vehicle.gdshader` and `road_vehicle_glow.gdshader`.

All of it is moved by the traffic's own worker step and drawn from its buffers: no node,
no script, no material per vehicle or person. `TRAIN_GAME_NO_ROAD_LIFE=1` (read once, in
`game/road_life.gd`) turns everything below off: the traffic is then the traffic of
6 December, stepped every frame as it was.

## What there is now

| What | Where | How |
|---|---|---|
| **The queue at a shut gate**: two-wheelers abreast across the road at the line (a little over the centre line on roads 5 m wide or more), then autos, cars, a mini-truck, a bus or a lorry in file, more two-wheelers squeezed between and beside them, a cyclist and people on foot at the tarmac's edge; brake lights on, engines trembling at idle, riders with the left foot down. Backs up along the road that leads to the gate where the approach is short | Every crossing the camera comes to while it is not open (warning or shut) | `road_life_sim.gd` `_seed_queues()`: each approach is filled once per closure, out of the camera's sight (beyond 300 m, or behind it), with what the road would have brought in the 2-5 minutes a gate is really shut before its train: road class, town, hour and the Light/Busy option decide how many (a state highway at 08:30: 20-28; a village lane at night: none). The same gate at the same half hour has the same queue. An approach already in sight fills by itself as before |
| **Two-wheelers filter to the front** of a queue that is already standing | Any shut crossing in sight | `_keep_side()`: a two-wheeler stopped behind something wider goes round it by the left edge where the road is wide enough, else by the right (at most a wheel over the centre line), and stands in that slot; `_beside()` lets vehicles clear of each other across the road stand and start abreast. When the gate opens they go first and ease back to their line |
| **The gateman** (in khaki): stands by the gate on the road's side of it, off the road; from the warning until the barriers are up again his arm is up with a **green flag** (it flutters in a vertex shader); at night a **green lamp** glows at his hand instead | Every level crossing (one man each) | `_write_life()`; the flag is one MultiMesh (`game/shaders/road_life_flag.gdshader`), the lamp a card in the existing lamp-glow MultiMesh |
| **People on foot**: walking the verges both ways (two files just off the tarmac, short of the electricity poles; out onto the road's edge round anything parked), fewer in rain, singly, in twos, schoolboys in groups of three to six at 08:00-09:30 and 15:30-16:45; nobody much after 22:30. They stop at a shut gate (seeded there too), come onto the tarmac's edge to cross the deck, and run off a crossing if the warning catches them on it | Roads that lie on the ground (not bridges or their approaches), not within 4.5 m of a track; within 330 m of the camera | They are entries of the traffic's own lanes (`Car.figure`), unseen by vehicles; drawn with `passenger_figures.gd`'s figures (middle detail to 42 m, low to 210 m) |
| **Cyclists** (a new vehicle kind, `cycle`): at the tarmac's edge at 12-17 km/h, unlit at night | Roads 5 m wide or more | Unseen by motor traffic, which passes them (they ride clear of a car's path on those roads) |
| **Bus stops**: 2-6 people wait on the verge (by the hour), turned to the road and the way the bus comes. KSRTC and private buses pull to the edge and call (about three in ten run by), stand 4-14 s while those waiting walk to the front door one after another, and go; traffic waits behind | A stop each way on the longer pieces of bus roads (district road and up, 5 m or wider), the two a little apart, clear of crossings | `road_traffic_lanes.gd` `_bus_stops()` (the same piece always has the same stops), `road_life_sim.gd` `_halt()`, `_bus_stops()` |
| **Before the shops**: motorcycles aslant in a row, by ones to threes (a riderless kind, `parked_bike`); two people talking, someone at a counter; a rank of three or four autos at the kerb; here and there a **goods lorry at the road's edge with two men at its tailboard**, which traffic goes round on its own side of the road and people on foot between it and the traffic | Where `kerala_towns.gd` builds its shop rows without gaps (town cores), roads on the ground | `road_traffic_lanes.gd` `_parked()`, `road_life_sim.gd` `_park()`, `_write_parked()` |
| **Riders** of motorcycles, scooters and bicycles, and the drivers of auto-rickshaws, are the new passengers (29 December 2026), as near as the near machine is drawn (70-80 m): hands on the grips, the left foot down when they wait, helmets open in front; half the scooters are ridden by women. They are drawn with the machine's own instance data. Farther off, and with `TRAIN_GAME_OLD_PEOPLE=1`, the rounded shapes of before | Everywhere | `road_life.gd` `RIDERS`, `riders()`, `helmet_mesh()`; `shaders/bike_people.gdshaderinc`; clips `sit_moto`, `sit_scoot`, `sit_ride` of `tools/blender/people/poses.py` |

People beside the road and parked things stand on the ground there, not at the road's
height (`road_traffic_lanes.gd` `_verges()`: the rendered ground 0.6 m beyond the tarmac at
each lane point, and under each parked thing; `road_traffic_sim.gd` `_foot()`).

The static things that were already there and are not duplicated: autos at a stand by a
village shop or bus shed (`village_scenery.gd`), the prepaid auto stand, the two-wheeler
shed and the taxis of a station forecourt (`station_forecourt.gd`), bus sheds, petty shops.

## Never on the track

- Nothing is seeded, spawned or parked beyond a crossing's stop line; the stop line holds
  walkers and cyclists exactly as it holds vehicles (the hard stop in `_drive()`).
- Someone on foot or a cyclist caught between the gates when the warning begins hurries
  (3.2 m/s, 5.5 m/s): the warning is at least 10 s of the train's running before the
  barriers move, the widest crossing is 13 m.
- Nobody walks, waits or parks where the verge would lie within 4.5 m of a track
  (`road_traffic_lanes.gd`, the lane's `walk`), nor beside a bridge's deck.
- The gateman stands on the road's side of his gate.
Tests: `tests/test_road_life.gd`.

## Cost

**Main thread.** Before, the traffic was stepped every frame: each frame handed the worker
a step and uploaded every non-empty MultiMesh buffer. Now (with road life) it is stepped
**ten times a second**; between steps the vertex shaders run every vehicle, lamp card and
walker on along its own heading by its speed times the traffic seconds since the step
(`run_age`; the speed rides in the instance data's spare bits: `road_vehicle.gdshader`,
`road_vehicle_glow.gdshader`; for the people a copy of `passenger_real.gdshader`'s text
(old figures; the new people have `passenger_road.gdshader`)
with two additions, made at start by `road_life.gd` `people_material()`, so that shader
stays read-only). A frame that starts no step sets five shader values and returns. The
worker's own load falls by the same factor (it was 2-13 ms of a core every frame in
Ernakulam; now that ten times a second). When the game runs fast the steps come sooner
(never more than 0.3 s of traffic between pictures).

Measured on K1 out of Kumbalam (07:19:18, head out of the cab, 100 s, 1600x900) with
`TRAIN_GAME_LIFE_STATS=1`, road life on and off, back to back: the traffic's own time in
`_process`, every frame from ten seconds after the first fill. Six other agents were
rendering on the PC, so the frame rate swung between runs (45 a second in the first pair's
"on" run, 9 in its "off" run; 51 and 64 in the second pair) and a thread often waited its turn with the clock running: the medians say
more than the averages, and none of it was measured on a quiet PC.

| Run | Average a frame | Median | 95th / 99th percentile | Worst | Steps |
|---|---:|---:|---:|---:|---|
| off (as before: a step every frame) | 0.113 ms | 0.098 ms | 0.187 / 0.282 ms | 1.67 ms | 763 in 763 frames; an upload 0.061 ms |
| on | 0.039 ms | 0.015 ms | 0.124 / 0.183 ms | 0.32 ms | 773 in 3,861 frames; an upload 0.086 ms |
| off, again an hour later (64 frames a second) | 0.084 ms | 0.079 ms | 0.114 / 0.175 ms | 0.54 ms | 5,467 in 5,467 frames; an upload 0.048 ms |
| on, the final code (51 frames a second) | 0.035 ms | 0.015 ms | 0.110 / 0.149 ms | 0.57 ms | 786 in 4,348 frames; an upload 0.081 ms |

So with everything on the main thread carries under half of what the traffic alone cost
before (0.035 against 0.084 ms a frame at 50-60 frames a second), under the 0.15 ms limit,
and no frame over 1 ms in those runs. Earlier pairs the
same night, taken with a filter that left out most frames (and before the per-frame shader
values were cut to those in view and unchanged buffers were skipped), gave on / off 0.072 /
0.094, 0.048 / 0.075, 0.028 / 0.042 ms, and once 0.092 / 0.048 ms with a 21 ms frame in the
"on" run that no part of the traffic accounts for (`.local/life/roadlife/ride/*.log`).
One later run (K1 from 07:16 for 230 s, the PC so loaded that the game drew under 3 frames a
second and every frame took about 270 ms) had one upload that took 2.96 s; its other 422
uploads had a median of 0.086 ms. An upload only hands buffers to the renderer and, when a
count has outgrown its MultiMesh, has the renderer make a larger one; nothing in it loops or
waits on the traffic's side, so the wait was in the renderer (seven games sharing the GPU).
Every MultiMesh now has room for sixteen from the start, so the first vehicle or person of a
kind coming into view makes nothing anew. To be looked at again on a quiet PC.
The same ride again afterwards (200 s through Ernakulam, 12 frames a second): 0.066 ms a
frame on average, median 0.029, 95th / 99th percentile 0.187 / 0.287 ms, worst 8.0 ms (a
frame that sent nothing: the clock ran while the thread waited), 790 uploads of 0.106 ms.
A buffer that is the very one of the step before (a queue standing at a gate, parked
things, people waiting) is not sent again.

**GPU.** New draws: the bicycle and the parked motorcycle (near and far each), up to 16 for
the people (8 figures at two levels of detail, only those in view), the flags. People cast
no shadows; parked things and cyclists cast them as vehicles do.

`tools/look.gd --gpu` at 1600x900, 08:30, road life on and off (`TRAIN_GAME_NO_ROAD_LIFE=1`),
13 December 2026, back to back (`.local/life/roadlife/gpu/`). Draw calls and primitives are
exact for the picture taken (the moving traffic differs a little from run to run); GPU
milliseconds were taken with six other agents rendering and are not comparable.

| View | Draws off | Draws on | Primitives off | Primitives on |
|---|---:|---:|---:|---:|
| lc#138 (shut, its queue) from the cab, 30 m back | 3,478 | 3,514 (+36) | 8,740,635 | 8,877,651 (+137 k) |
| lc#138 low beside the line | 3,516 | 3,555 (+39) | 9,074,116 | 9,217,916 (+144 k) |
| lc#138 from the air | 2,123 | 2,155 (+32) | 8,290,088 | 8,414,711 (+125 k) |
| A shop street in Thiruvananthapuram (xz:73020.4,163206.2: parked lorry, motorcycles, people) low | 2,387 | 2,405 (+18) | 6,071,453 | 6,124,731 (+53 k) |
| the same from the air | 743 | 758 (+15) | 3,454,207 | 3,496,335 (+42 k) |
| A bus stop by the line (xz:13061.2,66731.8) from the air | 2,174 | 2,186 (+12) | 7,874,310 | 7,874,582 |

Five alternated pairs with `--aa` at lc#138 later gave GPU medians from 4.3 to 39 ms for the
same picture, on and off alike (the two quietest: 4.98 on against 4.33 ms off, low beside
the line): the switch has to be measured on a quiet PC.
(The final code; an earlier pair gave +26 to +39 draws and +64 k to +141 k primitives in the
same views.) Within the night's budget (+120 draws, +0.8 M primitives).

## Sounds these things would need (for agent soundlife; none is made here)

- At a shut gate: engines idling (two-wheelers, autos' put-put, a bus's diesel), a horn or
  two from the back of the queue, the crossing's bell or hooter while the barriers move;
  when the gate opens: everything pulling away at once, horns.
- A bus at a stop: air brake hiss, the conductor's double bell or whistle, pulling away.
- Passing traffic on a road beside the line: two-wheeler buzz, auto, bus and lorry horns
  (musical air horns on private buses), a bicycle bell.
- The positions are in the traffic step's buffers (`sim.buffers`, `sim.occupied`,
  `lane.halts`), read on the main thread only after a step (`geographic_road_traffic.gd`).

## How to look

- `tools/look.gd -- --at=lc#138;lc#12 --views=road,cab@30,low,aerial` (the stand-in train
  shuts the gate; the queue is seeded while the place loads).
- `.local/life/roadlife/look_rl.gd` (a copy of look.gd for this work): views `win`, `win-`
  (a carriage window on the crossing, along the road each way), `over`, `gate`, `near..near4`,
  `close..close4`; `--run` lets the clock run, `--seq=<n> --every=<s>` takes a sequence,
  `--release` lets the train go first (the gate opens), `--stops` lists the bus stops,
  parked things and gatemen round the place for `--at=xz:`.
- `TRAIN_GAME_TRAFFIC_DEBUG=1`: the traffic's line every 2 s, each queue seeded
  ("ROADLIFE queue ...") and each gate's change; `TRAIN_GAME_LIFE_STATS=1`: the run's
  main-thread average and worst when the journey closes ("ROADLIFE STATS ...").

## What the user should playtest

1. Ride K1 from Ernakulam Junction (07:15) at a window or head out: the level crossings in
   the first kilometres and beyond Kumbalam should each have a queue behind both gates,
   two-wheelers at the front, somebody on foot at the edge, the gateman with his green flag.
2. Stop a train just past a crossing and watch the gates open: two-wheelers away first,
   then the file; a bus further back.
3. The same at night: headlights and brake lights in the queue, lit bus windows, the
   gateman's green lamp.
4. A road beside the line near a town at 08:30 or 16:00: schoolboys in groups on the verge,
   people at a bus stop, a bus calling; shop fronts with motorcycles outside.
5. Options > Graphics > Road traffic "Light" halves all of it; "Off" removes it.

## Left

- The walkers' figures have no girl in uniform and nobody carries an umbrella in rain.
- Walkers and cyclists do not see vehicles and are not seen by them; on a road narrower
  than 5 m a bus overhangs the verge by a hand's width where someone may be walking.
- A queue seeded behind a gate whose lane is short backs up at most three pieces of road.
- Electricity poles (36 m lattice, one side) are not known to the traffic: a parked
  motorcycle can stand against one.
- Parked motorcycles, the lorry, the autos' rank and the people before the shops stand
  wherever the town's rule builds a continuous shop row; where a plot was not clear and no
  shop was built they stand before an empty verge.
- A bus stop emptied by a bus fills again only once the camera is 235 m away.
- Not checked: main-thread and GPU milliseconds on a quiet PC; a level crossing seen close
  in rain (the ride in heavy rain ran without errors, headlights on, but the picture was
  too dark to judge the queue); the look of the queue from a passenger seat (the
  `passenger:middle` view looks down the coach); roads on the Kozhikode, Kottayam and
  Palakkad lines beyond lc#138 (Kottayam line), though nothing is particular to a line.

**The new people on the roads, 4K, High, one run each (30 December 2026), GPU median new / old:** lc#138 from the road 10.56 / 10.05 ms,
from the cab 11.38 / 11.31; lc#20 from the road 12.31 / 11.73, from the cab 12.75 / 12.38; open line between KYJ and OCR 14.04 / 14.28.
