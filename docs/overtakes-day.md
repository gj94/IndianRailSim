# Coastal Overtakes day (Predictive V2 only)

An authored operating day built around passing, on the predictive (V2) dispatcher. Since 28 November 2026 it is the only day that ships; it was re-authored for the station crossovers (`docs/station-crossovers.md`), where a double-line station's roads form one shared pool for both directions.

## What runs

| Group | Pattern |
|---|---|
| Vande Bharat | 6 pairs, 16 cars, 130 km/h, daytime, on a clear road. Every one enters beyond Ernakulam and leaves beyond Nagercoil, or the reverse. Calls: ERS, ALLP, KYJ, QLN, TVC, NCJ. |
| Superfast | Night-heavy long-distance via Alappuzha, plus via-Kottayam workings. |
| Mail / express | Long-distance via Alappuzha, Thiruvananthapuram–south workings, Ernakulam–Thiruvananthapuram intercities, and via-Kottayam expresses. |
| Locals / MEMU | K1 (all stations, Ernakulam–Nagercoil, about 06:00), plus peak MEMUs on Ernakulam–Kayamkulam, Kayamkulam–Kollam, Kayamkulam/Kollam–Thiruvananthapuram and Thiruvananthapuram–Nagercoil. |

Since R71 the Kottayam line is on the map (`docs/kottayam-line.md`). Trains via Kottayam run from Ernakulam through Kottayam to Kayamkulam and on south; their journey names say "via Kottayam". Before R71 they started or ended at Kayamkulam. See "R71: both lines" below.

The day is authored for the game and is not a published Indian Railways timetable. Vande Bharat through running beyond Thiruvananthapuram is fictional.

## How it is built

`tools/timetables/kerala_overtakes.gd` lists the service pattern. `tools/timetables/path_planner.gd` books paths in precedence order: Vande Bharat, superfast, mail, local. Earlier departures go first within each class.

A later train never moves an earlier one. Instead it gets booked waits:
- **Overtakes:** a slower train waits in a platform loop until the faster one has passed.
- **Crossings:** on the single lines (Ernakulam–Ambalappuzha and Thiruvananthapuram–Eraniel), a train waits at a crossing station until the opposing train has cleared the block.
- **Headway:** a train keeps about three minutes behind the train ahead.

Where a train does not normally call at the waiting station, the planner books a technical halt.

The planner uses the real railway to decide where waiting is possible. It counts roads long enough for 16 cars that are reachable from the previous station and lead on to the next. An overtake needs a platform loop that is not the main line; a crossing only needs a second road.

Each train tries departure slots up to 90 minutes either side of its authored time, and keeps the best one. Every planned pass counts in a slot's favour, and booked waiting counts against it. Waiting beyond the class budget (VB 10, superfast 20, mail 40, local 60 min) counts four times over. K1 stays within 20 minutes of 06:00.

## R62: 130 km/h line, Vande Bharats fastest

**Line and train speeds.** The double line is cleared for 130 km/h and the single
line for 110 (`DOUBLE_LINE_SPEED`, `SINGLE_LINE_SPEED` in
`sim/layouts/kerala_coast.gd`), including station main roads, straight leads and
the main line past the crossovers. Turnouts (60), loops (35) and crossovers (30)
are unchanged. Every timetabled service carries a booked maximum speed
(`speed_limit_kmh`, `SPEED_CAP`): Vande Bharat 130, every other train 110.

**Vande Bharat stock.** A streamlined multiple unit: 0.6 of the aerodynamic drag
of a loco-hauled rake (`Train.drag_factor`) and 1.0 m/s² service braking (others
0.85). Acceleration is unchanged: 0–100 km/h in about 44 s against 120–160 s for
WAP-7 hauled rakes.

**Clear road.** A lower-ranked train must be at least 5.5 minutes (`VB_CLEAR`)
ahead of a planned Vande Bharat at every station it passes, otherwise it is
booked into a loop there until the VB has gone. Every other pair keeps the
three-minute headway in both directions (before R62 the planner only checked the
gap when the later train was behind, so a mail could be booked a minute in front
of a VB and check it at every signal). Single booked stands over 45 minutes
(`LONG_STAND`) cost extra when choosing a slot, and K1 is booked first among
the locals.

**Running times** are a share of each section's line speed, scaled for a train
capped below it (`RUNNING_SHARE`, double .927, single .856), plus slower running
through every curve and work site on the train's own line and the time lost
braking down to it and accelerating away (`docs/speed-restrictions.md`). A class
factor (`PACE`: VB 1.035, superfast 1.095, mail 1.04, local .96) comes from a
35-train calibration trial with the restrictions in place: Vande Bharats keep
about 5% recovery margin, other classes about 8%.

**Dispatcher estimates** (`sim/dispatch_prediction.gd` `cruise()`) assume 85% of
each train's own cap instead of a flat 90 km/h, so a VB closing on a 110 km/h
train is seen sooner.

**Single-line crossing stations.** Every halt on the single lines is now a
two-road crossing station with its own signals (`docs/speed-restrictions.md`);
stations that already had loops keep their mapped roads. This roughly halves the
longest single-line blocks (Kumbalam–Turavur was 15.6 km with no crossing place).

**Services.** Six VB pairs (two added), a midday superfast pair across the map,
a midday superfast pair to Thiruvananthapuram, two daytime mail pairs, a Kottayam
express pair, five Ernakulam–Alappuzha MEMU pairs, a midday express each way on
both single lines, and more
Ernakulam–Kayamkulam, Kayamkulam–Kollam and Thiruvananthapuram–Nagercoil locals:
190 services, 212 planned overtakes at 37 stations, no unresolved conflicts, no
booked stand over 45 minutes. K1 now runs Ernakulam–Nagercoil in 414 minutes
(R61: 475). A few R61 locals were retimed where curves and work sites left no
path. New services are appended to the pattern, so existing train numbers (K1,
V001–V008 …) are unchanged.

Running times are calibrated on measured trial runs: unimpeded trains needed about 0.85 of the old shared allowance. The booking uses 0.9, keeping a small recovery margin.

## R71: both lines

The day now has **218 services, 65 of them via Kottayam**:

| Group | Pattern |
|---|---|
| Express / superfast via Kottayam | The 19 pairs that used to appear at Kayamkulam now start or end at Ernakulam and run the whole line. One early southbound train still joins at Kayamkulam: its Ernakulam departure would fall before midnight. |
| Amrit Bharat Express via Kottayam | 2 pairs, Ernakulam–Kottayam–Kayamkulam, on the Amrit Bharat push-pull rake. |
| Kottayam MEMUs | Ernakulam–Kottayam (5 pairs), Kottayam–Kollam (4 pairs), Ernakulam–Kayamkulam via Kottayam (3 pairs). All stations. |
| Coast line | **Every coast train keeps its R70 booked times, to the minute.** |

**Why the coast is pinned.** The first R71 plan booked all 218 trains afresh. Most coast trains moved by a few minutes, and the delayed-day check then failed: a superfast stood 45 minutes at Ernakulam behind a run of northbound trains on the single line. Small changes at Ernakulam snowball on that single line (see "Stabling fans" in `docs/kottayam-line.md`). The dispatcher is proven against R70's crossing pattern there, so R71 keeps it (`plan_pinned` in `tools/timetables/kerala_overtakes.gd`):
1. The 190 R70 trains are booked first, in R70's order. Their plans come out as R70's.
2. Each via-Kottayam train then gains a leg on the Kottayam line, attached to its unchanged Kayamkulam time. Southbound legs arrive at Kayamkulam about five minutes early; northbound legs leave two minutes after arriving.
3. The line's own trains are booked last. Nothing booked later can move anything booked earlier.

The Amrit Bharat expresses turn back at Kayamkulam for that reason: booked last, they could not pass the coast's locals on the way to Thiruvananthapuram.

`author_overtake_timetable.gd --free` books every train afresh instead (the first plan). `--coast-services` books R70's pattern alone, with nothing on the Kottayam line.

Calls via Kottayam: expresses at Tripunithura, Piravom Road, Ettumanur, Kottayam, Changanassery, Tiruvalla, Chengannur and Mavelikara; superfasts at Kottayam, Tiruvalla and Chengannur.

A train via Kottayam leaves Ernakulam from the north end and reverses sense there. In a service file its Ernakulam stop has the opposite `direction` to its other stops.

**No Kottayam-line Vande Bharat and no trains from the north via Kottayam yet.** Every Vande Bharat still runs portal to portal on the coast. Trains from beyond Ernakulam cannot reach the Kottayam line without reversing; the chord that lets them skip Ernakulam Junction comes with the line to Shoranur.

The planner (`path_planner.gd`) gained three things for this:
- a train may list every station on its path instead of running between two chainages;
- a hop through a junction is timed on the second line's own axis;
- two trains that ran by different lines between shared stations are not counted as having overtaken each other.

New train numbers are appended, so K1 and every earlier number keep their trains and times. K1 leaves at 06:00 as before.

**Stabling at Ernakulam.** Trains from Kottayam that end at Ernakulam face the coast single line. Their stabling roads leave from the station's south throat on the east side, clear of the single line; the old fan that hung off the single line itself is not built (`_line_depot` in `sim/layouts/kerala_coast.gd`). Via-Kottayam trains use the Up-side platforms at Ernakulam.

## Rebuilding

```
& $g --headless --path . --script res://tools/author_overtake_timetable.gd      # writes the pack and plan
& $g --headless --path . --script res://tools/author_overtake_timetable.gd -- --check
```

The pack is `art/timetables/kerala-coast-overtakes-v2.json`. The planned passes are in `art/timetables/kerala-coast-overtakes-plan.json`.

Prepare and install the day:

```
& $g --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-coast-overtakes-v2.json --output=res://.local/overtakes/final --predictive --network --lively --snapshots
& $g --headless --path . --script res://tools/prepare_timetable_variant.gd -- --pack=res://art/timetables/kerala-coast-overtakes-v2.json --output=res://.local/overtakes/final_delayed --predictive --network --lively --delay=600 --delay-at=27000
node tools/install_overtake_day.mjs .local/overtakes/final .local/overtakes/final_delayed data/timetables/overtakes_v2
node tools/summarize_overtake_run.mjs .local/overtakes/final art/timetables/kerala-coast-overtakes-plan.json
```

The installer requires both runs to complete every service with zero safety events, every Vande Bharat to run boundary to boundary, and at least 80 real overtakes at 12 or more stations. Long waits are recorded, not gated.

The authoring code lives in `tools/` rather than `sim/`. Prepared timetables fingerprint every file under `sim/`, so adding files there would make the other installed days stale.
