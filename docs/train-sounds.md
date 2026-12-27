# Train detail sounds (7 December 2026)

The user asked for "train sway physics, screech etc." to be improved without touching the
timetable, and approved five new sounds: brake squeal while stopping, flange squeal through
points, a distinct clatter through points, occasional wheel-flat thumps, and a buffer clank
as the slack runs in and out. All are presentation: nothing here is read by the simulation,
and the day's replays are unchanged.

Each has its own level and mute in the sound mixer (Pause -> Sound mixer, below the seven
sounds; `audio_preferences.gd` `DETAILS`, `audio_menu.gd` `DETAIL_ORDER`). They start at
0 dB, on. The Quiet / night preset sets brake squeal -4 dB and buffer clank -3 dB. In the
Approved track reference none of them plays. Home's own mixer page (`home_preferences.gd`)
still lists only the seven; the journey's mixer has all twelve.

| Mixer entry | Key | What it is | Where it is made |
|---|---|---|---|
| Brake squeal | `brake_squeal` | Blocks or pads making the wheels ring in the last few km/h of a stop | `stopping_audio.gd` |
| Flange squeal at points | `flange` | Flanges against the switch rails on the diverging road | `platform_audio.gd` (the curve-squeal voices) |
| Points clatter | `points` | The second hit at the crossing nose; the check rail's rub | `platform_audio.gd` |
| Wheel flats | `flats` | A thump once a wheel turn from a few coaches | `platform_audio.gd` (the clack scheduler) |
| Buffer clank | `buffers` | Buffers and couplings knocking as the slack runs in and out | `stopping_audio.gd`, from the ride's slack |

Stock rules (all in `game/train_detail_sound.gd`): ICF coaches have cast-iron/composite
blocks on the treads, screw couplings and side buffers; LHB-built coaches (LHB, Amrit
Bharat, the gj94 rakes) have axle discs and centre buffer couplers; Vande Bharat brakes on
its motors and then discs, with semi-permanent couplers; MEMU/EMU/DEMU cars have tread
blocks in close-coupled units; locomotives have tread blocks. Every draw (which coaches'
wheels squeal at a stop, which have a flat) is deterministic from the service id and the
coach (`Detail.draw`, a Murmur3 finaliser over the text's hash: String.hash alone gave
neighbouring coaches neighbouring numbers, so every coach drew alike).

## History: what was removed on 2 December, and why these are different

On 28 November `stopping_audio.gd` gained slack run-in, settle and run-out clanks (BBC
recordings of goods wagons being coupled), brake-application air and a brake-block grind
loop. On 2 December the user stopped the R89 build after hearing "ringing slack clanks at a
stop" and kept only the release hiss (`docs/progress.md`, 2 December morning;
`docs/enhanced-audio.md`, "The seven-sound mix"). What was wrong, measured on the clips:

- **They rang.** Each BBC clip carries a steel ring from the wagons in an open yard: a
  narrow peak near 1.25 kHz 48-57 dB over its neighbours for 100-300 ms after the knock,
  -24 to -33 dB under the peak (`clank-0.wav`). The new knocks
  (`assets/sounds/stopping/clank-buffer-*.wav`, `tools/audio-source/buffer_clanks.mjs`)
  have the ringing peaks notched out and their treble gone 30 dB within 60-80 ms; at
  100 ms the ring is 25-30 dB lower than before.
- **They were a script, three cascades at every stop** (run in under 2.2 m/s, a settle at
  the stand, run out on starting), whatever the stock. Now a knock plays only for a slack
  event of the ride's own chain of masses (`game/ride_slack.gd`, `vehicle_ride.gd`
  `buffer_hits`, the ride agent's work): when the couplings' play is taken up hard enough,
  and as hard as it was. ICF knocks; LHB's centre buffer couplers give a duller, softer
  knock (0.3); units and Vande Bharat none.
- **The grind was a loop of noise.** Brake squeal now is a wheel's tone (below).

## Bridges and crossings

A deck's roar and its knock under each clack: `docs/structure-sounds.md`.

## Brake squeal

Real tread-brake squeal is a wheel ringing at one of its own modes, driven by the block's
friction: a narrow tone that wanders a little and comes and goes in bursts, running
together into one scream as the train stops, and stopping dead with the wheels. A recorded
stop (BBC 07070203, analysis only, in `.local`) has tones at 2.47 kHz (with 1.57 and
0.93 kHz under it) and at 5.83-5.98 kHz, each 25-45 dB over the noise around it.

- Bank: `assets/sounds/brake_squeal/tread-0..3.wav` (2.47, 1.62, 4.12, 5.90 kHz, each with
  one or two weaker modes, lightly soft-clipped for the friction's harshness, over chattering block
  grit) and `disc-0..1.wav` (a pad hiss with a faint 7.35 / 6.25 kHz whistle). Seeded
  synthesis, `tools/audio-source/brake_squeal_bank.mjs`; periodic loops of 2^18 frames.
  Measured: the tone 36-40 dB over its neighbours, wandering +-0.8-1 %.
- Who squeals: each stop draws afresh which vehicles' wheels sing (ICF 80 %, LHB 45 %,
  VB 30 %, units 60 %, locomotive 50 %), with a level 0.55-1 and a pitch +-4 %.
- How loud by stock (`BRAKE_LEVEL`, linear): ICF 1, locomotive 0.3, unit 0.55, LHB disc
  0.2, Vande Bharat 0.07.
- When (`BRAKE_ONSET`): ICF from 22 km/h, loudest under 10; locomotive 16 -> 8; LHB discs
  10 -> 3.6; Vande Bharat 5 -> 1.8 km/h. Only with the brakes on: the handle's demand, or a
  clear deceleration (an AI's blended brake); never coasting.
- Heard from the three loudest wheels as heard where the listener is (level over distance
  to the nearer bogie, re-ranked every 0.2 s), 3D players under the train, filtered by the
  listening space as the track sound is (a sealed coach dulls it, an open ICF sleeper not).
  Riding in the train it is 2 dB louder (`ABOARD_DB`: it comes up through the floor and in
  at the windows of every coach around). In the real game, K1's middle coach at Cherthala:
  with its own wheels silent at that stop the squeal was 20 dB under the running noise
  (-42 to -46 dBFS); with them singing (and 4 dB, as first tried) it was -22 to -26 dBFS for
  20 s, as loud as the running noise at 95 km/h, so 2 dB.

## Flange squeal at points and the check rail's rub

The game's points already squeal through their lead curve, by the benchmark's curve
squeal: on the diverging road the tightest radius is about 350 m (median of the map's 991
points; 5 % under 192 m, a quarter over 487 m), a demand of 0.57-0.68 at 30 km/h. Added (`platform_audio.gd` `_turnout_contacts`,
`platform_acoustics.gd` `turnout_demand`): for each wheelset on the diverging road of points
(`track_contacts.gd` junctions; their `diverging` flag where the ride agent has set it), the
flange against the switch rail (from the toe, strongest to the heel, 40 % along the lead)
and the back of the flange on the check rail opposite the crossing nose (about 4.5 m).
Kept with the wheel poses in the history, so the squeal hears them when they happened. They
add to the curve's demand (`1-(1-curve)(1-flange)(1-check)`), need a little speed and grow
with it; the check rail's part is voiced lower (x0.78), duller and more chattering. Then the
stock: ICF and locomotives 1, units 0.85, LHB 0.8, Vande Bharat 0.65 (this applies to the
curve screech too). The flange part follows the "Flange squeal at points" level, the check
rail's the "Points clatter" level.

## Points clatter: the second hit at the nose

At a crossing a wheel running in facing drops off the wing rail just before it lands on
the nose; trailing, it leaves the nose and lands on the wing rail just after. The points
already had their eleven contacts per axle (`track_contacts.gd`; the nose `F` the
strongest). Added: a lighter second hit (0.5 of the nose's) of the same approved impact bank,
native pitch and full decay, 0.32 m from the nose: 38 ms before it at 30 km/h facing (after
it trailing), one thicker hit at speed. Scheduled with the nose's own hit, so it is exactly
as early or late (`_schedule_wing`); facing at a crawl, where the drop would come before the
nose was looked ahead for, it is started at most 15 ms late (inside the kernel's 21 ms lead,
so its hit is whole) and the gap is shorter.

## Wheel flats

A few vehicles run with a flat on one wheel (now and then two): ICF 5 % of coaches (no
wheel-slide protection), units 4 %, LHB 2 %, Vande Bharat 1.5 %, never a locomotive. The flat
strikes the rail once a wheel turn (2.87 m on a 915 mm wheel: 0.17 s at 60 km/h), by the
approved impact bank at native pitch, from that wheel's rail, timed from the shown odometer
and looked ahead as the joints are; its strength (0.5 of a joint's at most, by the flat's
size) grows with speed. One filter route per flat wheel while it turns.

## Buffer clank

`vehicle_ride.gd` `buffer_hits` (the ride agent): `{car, other, strength 0..1, kind
"run_in"|"run_out"}`, appended as the slack runs in (brakes applied from the front, the
rake closing up behind) and out (the locomotive taking up each coupling in turn). Read and
cleared every frame (also while the train is out of earshot, so the list never grows).
Played at the coupling between the two vehicles: buffing (run-in) on the darker knocks
(spectral centroid 0.7-1.3 kHz), drawing (run-out) on the brighter (1.9-4.8 kHz), centre
buffer couplers on the dull ones. Level `sqrt(strength)`, -3 dB at strength 1 (a coupling
closing at 0.35 m/s or more); a service brake's run-in (0.2-0.5) is a soft knock, well over
the rolling and under the clacks. Aboard the train it is carried by the structure (little
dulled); beyond 150 m it is not played. None in a train's first two seconds on the railway:
a journey started or loaded at speed has the ride's chain find the train's pull or brake
(a dev start at 95 km/h under power drew out 13 knocks in two seconds).

## Cost

Main thread, the sound sameness stretch (`tests/sound_sameness_scene.gd`, an ICF rake over
points onto a curve to a stand plus two MEMUs), warmed up: the listener's own train
1.085 -> 1.157 ms a frame and 1.100 -> 1.180 (+0.07-0.08 ms, mostly the flats' look-ahead),
the other trains +0.0-0.006 ms. The stopping sounds (`tools/capture_detail_sounds.gd`'s
own timing, an ICF stop and start with 50 slack events): 0.037 -> 0.076 ms a frame; their
squeal ranks its wheels every 0.2 s, not every frame. In all about 0.1 ms a frame for the
listener's own train. Two buses per train more (squeal; knocks only where the stock
knocks), bypassed while the train is out of earshot.

## Measured

Made-up railway (`tools/capture_detail_sounds.gd`, 100 ms / 1 s levels in dBFS on the
master, no clipping anywhere; `.local/agents-1207/sound/numbers.txt` has every row):

| Case | Result |
|---|---|
| ICF, 25 km/h to a stand, platform 3 m from the track | squeal's loudest second -24.7 (an ICF express passing at 90 km/h 2.5 m away: -23.9); tone 4.2 kHz 33 dB over its neighbours; heard from 18 km/h; gone 0.3 s after the stand |
| LHB / Vande Bharat, the same | -41.1 (16 dB under ICF, from 7 km/h) / -58.8 (34 dB under) |
| Aboard: ICF sleeper aisle / LHB AC 3-tier / Vande Bharat | -30.3 (1 dB under the running noise's loudest second) / -59.9 / -67.8 |
| ICF over points at 30 km/h, 3 m from the crossing nose | screech's loudest second -32.4 -> -30.5; 19 second hits; LHB -31.1, VB -37.0 |
| ICF over a crossover at 30 km/h | screech -33.0 -> -30.7; 35 second hits |
| A rake with three flat wheels at 60 km/h, trackside | clacks' loudest second -38.9 -> -33.9; the clack envelope repeats every 0.166-0.174 s (a wheel turn is 0.1725 s) |
| ICF brake application and start, the ride's slack | 50 slack events, 26 knocks within 150 m; aboard, knock peaks -21.9 against clack peaks -9.0 and rolling -43.5 |

The real game through the dev launcher (`tools/record_dev_sound.gd`), riding in the middle
coach: K1 (ICF) into Cherthala's loop at 34 km/h, squeal from 20.7 km/h for 22 s to the
stand at 07:39:40: -42 to -46 dBFS when its own coach's wheels did not sing, -22 to -26 when
they did (with 4 dB aboard; now 2), the dominant sound of the stop either way; 13 run-out knocks front to rear over 2.4 s as it starts at 07:47:34. M039 (LHB):
disc squeal from 8.9 km/h, -72 dBFS in its coach (inaudible); 21 dull knocks, peaks 25 dB
under the clacks. V002 (Vande Bharat): squeal under 3.4 km/h at -63 dBFS, no knocks. No
script errors in any run.

## Checks

- `tests/test_train_detail_sound.gd`: stock rules; the draws are fixed and shared out as
  meant; each sound's level and mute are kept and presets reset them; turnout demand needs
  speed; the second hit is WING_GAP/v before the nose's, only with the details; the diverging
  road squeals more, a Vande Bharat less than an ICF rake; a flat wheel strikes once a turn
  exactly; brake squeal by stock in the last few km/h, none coasting, none at the stand;
  buffer hits are played and cleared, none for a Vande Bharat.
- `platform_audio.gd` `details = false` gives the sound exactly as before: the sound
  sameness digest from before these changes matches frame for frame. The digest
  (`tests/sound_sameness.digest`) is written again with them on.
- Recordings: `tools/capture_detail_sounds.gd` (made-up railway, the game's own sound
  nodes, headless, the railway moved by the sound actually mixed so the two stay in step),
  `tools/record_dev_sound.gd` (the real game through the dev launcher, Movie Maker mode), and
  `tools/audio-comparison/detail_sounds.mjs` (levels, peaks, clipping, the squeal's tone, the
  flats' rhythm, an SVG level trace). Where to hear each on the shipped day:
  `tools/find_sound_spots.gd`.
