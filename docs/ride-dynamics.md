# Sprung-body ride motion

Cab, head-out, passenger and walking cameras move with their vehicle's body. Wheels and
bogies stay exactly on the track; only the body moves on its springs. Everything here is
presentation: the simulation's trains, speeds, braking and timetable never see it (the day's
seal is unchanged). The pure solver is `sim/ride_dynamics.gd` (one body); the rake driver is
`game/vehicle_ride.gd`; the numbers per stock are in `game/ride_profiles.gd`; slack along a
hauled train is `game/ride_slack.gd`.

R9 gave every vehicle one generic restrained ride. Since 7 December 2026 each stock family
rides on its own suspension, points feel like points, curves are felt as the cant leaves them,
track quality follows the line, ICF bogies hunt at speed, and the slack runs in and out along
screw- and centre-buffer-coupled trains.

## The model

Each body has six damped modes on its secondary suspension: lateral, bounce, fore-aft, pitch,
yaw, roll. Each is solved exactly over a sub-step (one per 1/55 s, so one per frame at 60 fps),
forced by:

- **Track irregularity** met at the two bogie centres: band-limited noise tables (vertical
  level, alignment, cross-level; wavelengths about 6-120 m, the band that moves a body on its
  springs at line speeds), the same spatial defect for every car. Bounce and sway come from
  the mean of the two bogies, pitch and yaw from their difference. Amplitude grows with speed
  and with the track's roughness (below).
- **Curves**: the lateral acceleration the cant does not balance. Indian Railways cants a
  curve for a speed below its limit (taken as 80% of the edge's limit), at most 165 mm on
  1750 mm; turnouts and roads of 50 km/h or less carry none. So a main-line curve at line
  speed is felt as its deficiency only, and a turnout's curve pulls in full, with no
  transition, the moment the body reaches it. The body shifts out by `shift` per m/s² and
  rolls out by its flexibility coefficient (`roll_coeff`, roll per g).
- **Traction and braking**: fore-aft shift and a little pitch.
- **Contacts**: every axle crossing a rail joint or a piece of point hardware (the same
  contacts the sound and rendered rail gaps use, `game/track_contacts.gd`) gives the body a
  vertical, pitch and roll impulse; point contacts can also turn the bogie sideways (below).
  Impulses are applied at the frame's end, carried forward by the time since the wheel struck.
- **Hunting** and **slack**, below.

### Families

| Family | Vehicles | Bounce / lateral / roll Hz | Damping (lateral, bounce, roll) | Notes |
|---|---|---|---|---|
| ICF | `icf_*` | 1.3 / 0.9 / 0.8 | .16 / .25 / .18 | Coil springs, swing-link bolster (a ~0.3 m pendulum: 0.9 Hz lateral), dashpots, no anti-roll bar: most sway, most roll on curves (flexibility .26), hunts from about 95 km/h |
| LHB | `lhb_*`, `ab2_*`, the gj94 LHB-built rakes (Tejas, Humsafar, Garib Rath, Antyodaya, double decker, Vistadome, EOG, pantry) | 1.1 / 0.8 / 1.0 | .33 / .30 / .33 | FIAT bogie: flexicoil secondary with vertical, lateral and yaw dampers and an anti-roll bar. About half the ICF's motion; hunts only lightly, above 125 km/h |
| Vande Bharat | `vb_*` | 1.0 / 0.75 / 1.1 | .45 / .42 / .45 | Air springs, anti-roll bar: small, quickly damped motion; no hunting |
| Units | MEMU, EMU, DEMU driving cars | 1.15 / 0.85 / 1.15 | .38 / .35 / .38 | Air-sprung three-phase stock; a little more than Vande Bharat |
| Locomotives | WAP-7, WAP-4/5, WAG | 2.0 / 1.5 / 1.6 | .22 / .25 / .25 | Co-Co flexicoil, stiff: small displacements, fast and sharp (the highest accelerations) |
| Diesels | WDM-3A/3D, WDP-4/4B/4D | 1.9 / 1.4 / 1.5 | .18 / .20 / .20 | As locomotives, rougher (ALCO trimount bogies) |

Amplitudes between families follow their ride indices. Sperling's index goes as
Wz ∝ (a³/f)^0.1, so accelerations go as Wz^(10/3): ICF about 3.25, LHB about 2.5 gives an
LHB body roughly half the ICF's motion on the same track; Vande Bharat a little less again.
The frequencies are typical published values for each kind of suspension (secondary
suspensions are designed around 1 Hz); the amplitudes are authored within those ratios and
checked in the traces below. These are not measured values of any one coach.

### Points

Each point contact keeps its sound fields (`strength`, position, kind) unchanged and gains
two ride fields in `game/track_contacts.gd`: `ride`, the vertical knock the body feels, and
`kick`, a lateral turn of the wheelset. Each junction also knows which road turns away
(`diverging`, from the two roads' offset from the trunk at the crossing) and its entry angle.

| Contact | Diverging road | Straight road |
|---|---|---|
| Switch toe (`SW`) | knock .35; kick = the road's entry angle (at least a curved switch's 0°20'), throwing the body outward | knock .3; a small kick |
| Crossing nose (`F`) | knock 1.8 (a plain joint is 1.0): the wheel drops across the gap onto the nose | knock 1.35 |
| Check rail (`CH`) | knock .75; nudge away from the nose | knock .7; smaller nudge |
| Other joints and welds | as the sound's strength | as the sound's strength |

A kick turns the bogie at speed: the body takes part of that sideways velocity at its centre
and yaws about it (front bogie one way, the rear the other), and rolls with it; each axle of
the bogie carries its share. On top, the track through the assembly is rougher: 1.3 times on
the straight road, 1.8 times on a diverging road. Through a crossover the two turnouts' kicks
and curves come in opposite hands: the body's S.

### Track quality

`RideProfiles.quality(edge)`: 1 on running lines at 105 km/h and over; 1.08 to 1.2 on slower
lines; 1.35 for 40-55 km/h roads; 1.5 for loops and sidings (35 km/h and under); 1.75 in
depots and yards; 1.35 at engineering work sites. Curve restrictions are not counted (the
track is main-line track). The older branches: Shoranur-Nilambur Road 1.5, Guruvayur 1.3
(by the station codes their edges are named from; `tests/test_ride_profiles.gd` holds the
codes to `data/routes/kerala_coast/lines/*.json`). Joints are untouched (the sound uses them).

### Hunting

ICF bogies (worn profiles, no yaw dampers) snake at speed: Klingel's kinematic wavelength for
a wheelset is λ = 2π √(r·d / 2k) (wheel radius r, gauge d, conicity k); for a rigid bogie it is
longer by √(1 + (a/b)²) (half wheelbase a, half the contact-point spacing b). With 915 mm
wheels, broad gauge, the ICF's 2.9 m wheelbase and a worn conicity of about 0.2 that is
about 17-20 m: 1.4-1.6 Hz at 100 km/h. The game adds a lateral, yaw and roll snake of that
wavelength above the family's onset (ICF 95 km/h, growing over 30 km/h; LHB lightly above
125; locomotives lightly above about 105; none on Vande Bharat or units), front and rear
bogie each in their own phase, its strength coming and going with the track.

### Slack

Hauled rakes (`RideProfiles.coupling`): ICF screw couplings with side buffers (30 mm free play,
then a 45 mm buffer/draw-gear spring, then solid); LHB AAR-H tightlock centre buffer couplers
(4 mm, a stiffer, friction-damped 15 mm draft gear). Vande Bharat, the units and Amrit Bharat (semi-permanent
couplers) have none.

`game/ride_slack.gd` is a chain of masses in the train's own frame. The locomotive's tractive
effort builds over 0.8 s and pulls on the locomotive only; a brake application is 30% the
locomotive's own (regenerative/dynamic, at once) and 70% the air brakes, which apply from the
front (brake pipe at about 250 m/s, cylinders filling over 0.25 s). Uniform forces cancel; the
rigid motion is removed, so on average the chain stays where the simulation puts the train.
Starting takes up the play coupling by coupling down the train (the rear coaches snatch
hardest); braking runs the rake in on the locomotive from the front. Each vehicle's change of
velocity reaches its body's fore-aft mode (×1.5 for the person's own give).

After a reset (a train appearing near the camera, a jump, a change of ends, fast forward)
the chain is put straight into the steady state of what the train is doing (drawn out under
power, buffed up under the brakes, in its play when coasting) for 1.5 s while the train's
acceleration reading settles, so no burst of knocks follows; a reset at a stand ends that at
once, so the start that follows is a real one (`tests/test_ride_profiles.gd`).

Each impact is listed for the sound in `vehicle_ride.buffer_hits`:
`{car = formation index ahead of the coupling, other = the one behind, strength = 0..1,
kind = "run_in" | "run_out"}` (at most 64 kept; the reader clears it).

## Settings and comfort

**Graphics -> Trains & passengers -> Ride motion**: Realistic (default), Gentle (half) or Off
(bodies stay on the track and nothing is worked out). The cameras ride with the body as
before (`game/camera_rig.gd` is unchanged); Gentle is the comfort choice.

## Cost

One integration a frame for every body (two sub-steps below about 55 fps); each profile's
spring terms worked out once an update; impulses applied at the frame's end rather than
splitting the frame at every contact; the irregularity tables (3 × 4096 floats) made on the
thread that builds the contact layout at start-up. Measured headless with the game's own
train view (`tools/ride_trace.gd --parts`), old and new interleaved three times on a busy PC
and divided by an unchanged part of the same update (the view's track walk): the ride costs
about 5% less than R112's (its bodies about 7% less). Quiet-moment medians: a 23-vehicle ICF
express 383-411 µs a frame (R112: 372-460), an 8-car Vande Bharat 144-146 µs (R112: 139-140).
In a windowed run (ICF L080 into Ernakulam Jn, 08:13-08:14, head out, several trains within
120 m) every train's ride together: median 0.69 ms, 95th percentile 1.24 ms, on a PC shared
with two other agents' runs.

## Tools

- `tools/ride_trace.gd`: drives a rake of each family over real track (Ernakulam Jn's
  points straight at 90 km/h, a turnout diverging and a crossover at 30 km/h, plain main line
  at 60 and 100 km/h, braking from 60 and starting to 40 km/h), headless with the game's own
  train view, and writes the viewpoint's motion against the rigid pose as CSV, with the cost.
  `--ride-script=` drives an earlier copy of the ride for comparison.
- `tools/ride_trace_svg.py <old> <new> <svg>`: old-against-new SVGs and a summary table
  (peak/RMS displacement, and acceleration as felt).
- `tools/ride_route_log.gd -- --clock=08:10 --train=L080`: the points a service runs over from
  a prepared time, straight or diverging, facing or trailing, with clock and speed.

## Validation

`tests/test_ride_dynamics.gd` (rest, impulse direction, speed, traction/braking, frame-rate
repeatability, curves, pause/reset, 32x stability), `tests/test_ride_sway_rake.gd` (the rake's
shared terms give each body's own numbers), `tests/test_ride_profiles.gd` (every vehicle has a
family; branch codes match the route files; quality by line and use; ICF > LHB > VB on the same
track; curve roll order; the diverging kick; ICF hunts and VB never; point contacts keep their
sound fields; slack runs in from the front and out from the locomotive, CBC softer than screw;
Ride motion Off). `tools/check_ride_playable.gd` (36 checks on the real formations).

## Sources

- Ride index ICF about 3.25-3.5, LHB about 2.5-2.75 (lower is smoother): IRIMEE, *LHB Salient
  Features* (rskr.irimee.in); railemployeeinfo1, *Riding index* (RDSO's Third Criteria
  Committee Report for the method).
- FIAT bogie: yaw, lateral and vertical dampers, nested secondary springs: IRIMEE / RCF, *FIAT
  bogie* (rskr.irimee.in/sites/default/files/fiat%20bogie.pdf). Secondary suspensions near
  1 Hz: rail vehicle dynamics literature (e.g. Politecnico di Milano papers on secondary
  suspension modelling).
- Klingel's formula: Wikipedia, *Hunting oscillation*. Bogie wavelength factor √(1+(a/b)²):
  standard rail-vehicle dynamics (Wickens; Iwnicki, *Handbook of Railway Vehicle Dynamics*).
- Turnouts: 1 in 12 lead radius 441.36 m, 1 in 8½ 232.26 m (52 kg, BG), curved switch angle
  0°20'0": IRI Pune, *Layout Calculations*; IRPWM.
- Couplers: LHB AAR-H tightlock, 2 mm between heads; jerks from head slack, draft gear wear and
  response: IRIMEE, *Advantages of CBC*. ICF screw coupling with side buffers: Wikipedia,
  *Buffers and chain coupler*. Amrit Bharat semi-permanent couplers: Wikipedia, *LHB coach*.
- Cant 165 mm, deficiency 75 mm: IRPWM (as `sim/layouts/kerala_coast.gd` uses for curve limits).
