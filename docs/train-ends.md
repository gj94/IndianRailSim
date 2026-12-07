# The ends of a train, drawn: last-vehicle marks, tail lamps, run-rounds

Faults pass, 6 December 2026 (`game/coach_ends.gd`, `game/run_round_view.gd`,
`game/ported_train_view.gd`, `game/shaders/tail_lamp_lens.gdshader`). Drawing only:
nothing the simulation reads changed.

## The last vehicle

Indian Railways mark the last vehicle so that staff can see the train has passed complete:
by day the painted X and the LV board, by night (and in practice all the time) a red
tail lamp; RDSO SPN 200 is the battery LED flasher, one per train, on an L-bracket on the
last vehicle.

| Stock | Rear as drawn |
|---|---|
| Hauled rakes (ICF, LHB, gj94 coaches, EOG cars) | The closed gangway end in the end's colour, the yellow X, the **LV board black on yellow** (the board as IR describe it; the red one drawn before vanished on red LHB/EOG ends), the **LED flasher** low on the left: dark case, red lens flashing about once a second (lit LEDs by day, glare at night) |
| MEMU, DEMU, EMU driving cars, Vande Bharat DTC, a trailing push-pull WAP-5 | The cab's own red tail lamps lit, steady (the models' *RedLamp* / *tail_lens* lenses, positions in `BUILT_IN_TAIL`, measured by `tools/measure_tail_lamps.gd`); no X, no board |
| Anything else (a light engine) | The plain red glare at buffer height, as before |

The white lamps of a cab (the gj94 models' emissive *headlamp* surfaces, the Vande Bharat
cab's `VB02_emissive` cluster) are lit **only on the car that leads**. Before, a MEMU or a
Vande Bharat showed its white head and marker lamps at the rear, by day and night, and
the inner cabs of a MEMU (coupled cab to cab) faced each other lit.

The marks go on whichever end trails as the train is drawn (`ported_train_view.gd
tail_end_shown`, `CoachEnds.show_tail`): after a change of ends, and after a run-round.

## A run-round

The simulation reverses a hauled train at its call in one step (`sim/reversal.gd`,
`docs/reversing.md`): the path turns, the head is at the old tail, the leading cab is kept
and the dwell holds the train for the 15-minute turn. Before, the view drew that step at
once: the locomotive jumped to the other end and every coach was mirrored in place.

Now (AI trains; `ported_train_view.run_rounds_drawn`):

- **The coaches stay where they stood**, in the same order and facing on the ground. After
  an odd number of run-rounds the rake is drawn mirrored within the formation, the
  locomotive turned (it leads with its other cab: the driver's eye, head-out view,
  headlights and pantographs follow `_direction`).
- **The locomotive runs round** (`game/run_round_view.gd`): uncouples (90 s), runs on clear
  of the points ahead, reverses over a crossover onto another road, runs back past the
  whole rake, crosses back behind it (2-3 reversals, 30 s each to change cab), sets back
  and couples on (75 s), then the coupled train eases back the locomotive's length to
  where the simulation has it, and stands for the brake test. 15 km/h, faster (to 30) when
  the way round is long for the turn's time. The way is searched on the track graph with
  the points set as needed and either way along a road (shunting moves); a road with
  another train on it only when there is no other way. Found at every Ernakulam and
  Shoranur platform road tried (1.4-2.6 km, 11-14 min, `tests/test_run_round_view.gd`).
- The LV marks and the flasher stay on the old tail until the locomotive is on, then move
  to the new last coach (the guard's job).
- The view poses the train every frame while it runs round (a `RunRound` node under the
  train: main.gd stops posing a train that has stood three seconds).

To look at one: `tools/look_run_round.gd -- --service=M136 --stop=9 --from=08:40` loads the
day's time state, runs the railway on until the service has turned and takes pictures through
the turn (over the train, over the locomotive) and of its rear as it leaves.

Not simulated, as before: no road is reserved for the light engine, other trains are not
stopped for it, and the player's own train (R at a booked reversal) is not animated.
