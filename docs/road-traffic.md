# Road traffic (6 December 2026)

Moving traffic on the map's own roads round the camera: cars, autos, two-wheelers, KSRTC
and private buses, lorries and mini-trucks. They keep left, follow each other, give way
at junctions and queue at level crossings while the barriers are down. Presentation
only: nothing here changes the railway, and the railway is read only the way the level
crossings already read it.

Since 13 December 2026 road life is built on it (`docs/road-life.md`): queues standing at
shut gates, the gateman, people on foot, cyclists, bus stops, parked things; and with it the
traffic is stepped ten times a second and run on between steps in the vertex shaders
(`TRAIN_GAME_NO_ROAD_LIFE=1` gives what is described below, a step every frame).

## Files
- `game/geographic_road_traffic.gd` (node `RoadTraffic` under the world root, created by
  `geographic_world.gd` `build()`; not headless): hands the camera and the crossings'
  states to the simulation, runs it on a worker thread, uploads one buffer per
  MultiMesh, starts the lane builds. The graphics option sets `level`.
- `game/road_traffic_lanes.gd`: the lanes of one 512 m tile, built on a worker thread.
- `game/road_traffic_sim.gd`: lanes, vehicles, junctions, crossings; writes the buffers.
- `game/road_vehicles.gd`: the vehicles, built in code (no imported models), near and far
  meshes; `game/shaders/road_vehicle.gdshader` (paint, accent, lamps) and
  `road_vehicle_glow.gdshader` (night lamp flares and headlight pools).
- `game/level_crossing_view.gd`: `crossing_state()` (open / warning / closed),
  `trains_of()`, the barriers held up while a vehicle is still on the crossing.
- Tools: `tools/traffic_showroom.gd` (all vehicles on a plain road, a few seconds),
  `tools/probe_traffic_lanes.gd` (the lanes round a place and why roads got none).
- Test: `tests/test_road_traffic.gd`.

## Where vehicles drive
Only where `geographic_road_surface.gd` draws a road, at the same heights:
- the mapped ways of classes trunk (NH), primary (SH), secondary (MDR), tertiary,
  unclassified, residential and living street (with their links); not service ways,
  tracks, footways or paths;
- inside the railway corridor (220 m, where roads are drawn), not over mapped water, not
  down a cliff or across a steep bank (except within 45 m of a level crossing, as drawn),
  and not into the railway's boundary where the map has no crossing (the same
  `geographic_road_reservations.gd` clip on a metre-wide strip along the lane). A gap of up
  to 12 m in the drawn road (a ditch, a culvert's banks) is driven across;
- heights from the rendered ground's 8 m triangles plus the ribbon's 7 cm, the bridge and
  approach profiles, decks over cuttings, and over a level crossing its own deck and
  ramps (`level_crossing_view.gd` `_deck()`, points every metre there).
- Ways are cut where another way joins; each piece gives a lane each way, kept left of the
  centre line by a quarter of the road's width (0.95-2.4 m). Two-wheelers ride 0.75 m
  further left. Lanes stop short of a junction by half the road's width plus 1.5 m;
  vehicles cross it on a curve.

## How they drive
- Intelligent driver model: free speed by road (NH 56 km/h, SH 49, MDR 41, ODR 34, lanes
  25; less in towns) and kind (autos and lorries slower, private buses faster), bends
  taken at 2.2 m/s² sideways, headway 1.1 s, 2 m standstill gap (1.2 for two-wheelers).
- Junctions: when exactly two pieces of the best road class meet there, they are the major
  road and pass; everyone else gives way to them and to each other, one at a time. After
  14 s a waiting driver pushes out.
- Where a road ends (the railway's fence, a cliff), vehicles turn round there, or leave if
  more than 150 m from the camera; at the edge of the loaded lanes they leave.
- Kinds by road class and hour: buses and lorries only on roads 5 m wide or more of
  tertiary class and up; at night (22-05) fewer two-wheelers and autos, twice the lorries.
  In Tamil Nadu private buses stand in for KSRTC's.
- Numbers: vehicles per km each way at the busiest hour, NH 34, SH 24, MDR 15, ODR 8,
  lanes 3.5, times 0.8 (village) to 1.4 (city core, `kerala_towns.gd` intensity), plus up to 6-10 in a
  town's core (`TOWN_EXTRA`), times the
  hour (`HOURLY`: 6 % at 03:00, 100 % at 08:00 and 17:00), times the option (Light 0.5).
  At most 420 (Busy) within 720 m of the camera; new vehicles appear only out of sight (beyond 300 m, or
  behind the camera beyond 90 m). After a jump of the camera or the clock the roads are
  filled and run 30 s at once (on the worker: about 2 s for 300 vehicles), so queues already stand at closed crossings. A vehicle the
  camera stands in (a free camera on the road) is not drawn.

## Level crossings
`crossing_state()` gives STATE_WARNING from 10 s of the train's running (at least 120 m)
before the barriers close (NEAR, 700 m): the road lamps flash and traffic stops at the
STOP line; vehicles already past the line clear the crossing. STATE_CLOSED brings the
barriers down; while a vehicle is still between them, the barriers wait (6 s of the railway's clock at most).
After the barriers are up, the first driver moves off 1.2 s later. A vehicle never enters
a crossing whose far side has no room for it (the vehicle beyond it is within a length of
the far barrier and slow). Crossings whose barriers are not built yet (far from the
camera) are treated as built ones would move.

## Cost
- Main thread: the crossings' states every 150 ms (read from the built crossings, which
  read the trains every sixth frame; traffic never reads the trains itself) and one
  renderer call a MultiMesh a frame (the buffer; the shown count only when it changes).
  When nothing moves (paused, a still picture) there is no step and no upload.
- The step (moving every vehicle, writing the buffers) runs on a worker thread, one step
  a frame, at most 0.25 s of traffic a step, so fast-forward costs no more; the frame
  never waits for it (a step still running keeps last frame's picture). Lane builds run
  two at a time on worker threads, with their own copy of the route data, and are kept
  for 48 tiles.
- GPU: one MultiMesh per kind near (casting shadows) and far (not), the glow cards and
  the headlight pools at night: at most 22 draws plus shadow passes. Near meshes 410-690
  triangles, far 40-82. No lights, no per-vehicle nodes or materials; SDFGI ignores them.
## Measuring
`TRAIN_GAME_ROAD_TRAFFIC=off|light|busy` sets the level for a run (look.gd); the option in
the menu overrides it. `TRAIN_GAME_TRAFFIC_DEBUG=1` prints every 2 s: lanes, vehicles,
tiles, the worker's step time and the main thread's time, its worst and its parts
(upload, crossing states, task). With rendering on the main thread (runs from source),
the first renderer call of a frame runs what other threads queued for it; the debug
measurement flushes that first, so it is not counted as traffic.

## Measured (6 December 2026, 1600x900, a GPU shared with five other runs: ms are noisy)
- look.gd --gpu, traffic off -> busy, 09:00: draws lc#150 cab 3613 -> 3648, aerial 2421 -> 2458;
  ERS cab 3264 -> 3278, aerial 2069 -> 2092; CLT cab 2834 -> 2859, aerial 1600 -> 1630
  (+0.4 to +1.9 %); primitives +0.06 to +0.3 %.
- The game's benchmark (V001 into Ernakulam Jn, 220-330 vehicles round the camera), off ->
  busy: draws +9 to +20 per case (+0.2-0.4 %), primitives +0.02-0.3 %; frame, GPU and main
  medians no worse (the busy run was the quieter one).
- Main thread, traffic's own time (TRAFFIC_DEBUG): 0.05 ms on average while driving into
  Ernakulam, 0.07-0.14 ms in a frame that uploads; x8 and x16 the same. Worker step 2-6 ms
  for 200-330 vehicles; the first fill (30 s of traffic) about 2 s on the worker.
