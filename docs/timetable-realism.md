# Timetable realism: halts, holds and slack (8 December 2026, `next/irslack`)

The brief: the physics day (R118, Kerala Round the Clock, 448 services) books 122 h of holds at 782
calls, 16 over 30 min and 6 over 45, many at small wayside stations. Find how Indian Railways books
time into a working timetable, audit the day against it, and give the planner a specification: what
kind a station is, the longest realistic booked hold by kind of station and class of train, where the
recovery allowance belongs, and what to do with a train whose path needs more waiting than that.

## What the real railway does

**Two timetables.** The public timetable shows commercial halts only. The working timetable (WTT),
used by crews and control, also shows technical halts (crew and loco change, banking), crossings on
single line and precedences (being overtaken); these are "indicated in the working timetable only"
and may change on the day [1]. In the public timetable a crossing or precedence is hidden inside the
running time of the section before the station where it happens.

**Halts.** Public timetables of Kerala trains (read from [5]-[9]):

- a stopping express or a MEMU books 1 min at every wayside station, 2 min at the larger stations
  (Kayamkulam, Chengannur, Aluva) and 3-5 min at the largest (Kollam, Kottayam, Thrissur 3; Ernakulam
  Junction and Town, Thiruvananthapuram Central, Shoranur 5);
- a Jan Shatabdi (an express of few calls) books 1-3 min, 5 at Ernakulam Junction;
- long halts are rare and only at major stations: a Kanyakumari-Mangaluru express books 35 min at
  Kozhikode, and long-distance trains change crew, engine or direction only at junctions and
  division headquarters [1].

**Recovery time.** Indian Railways books a train's running time above its minimum (at the maximum
permissible speed) as the normal running time (at the booked speed, about 10 % below the maximum
permissible speed on most zones) plus two allowances: the engineering allowance (EA), for speed
restrictions and track work, and the traffic recovery time (TRT), for occupied lines and blocks in
heavy traffic [1]. The Railway Board set the engineering time allowance at 6 min per 100 km on
sections below 130 km/h and 8 min per 100 km at 130 km/h and above (2023) [2]. Recovery time is
"usually allotted to the final section of the train's run within a railway division" [1], and slack
is placed on the approach to junctions and terminals, where it can be very large (the 6 km into
Chennai Central are booked 40-55 min for several expresses [1]).

The Kerala timetables show the same placement. Booked times against distance, on the runs into a
major station and elsewhere on the same train:

| Train (public timetable) | Run into a major station | Booked | A comparable run elsewhere |
|---|---|---|---|
| Kollam-Ernakulam MEMU via Kottayam [9] | Thrippunithura - Ernakulam Jn, 10 km | 60 min | Karunagappalli - Ochira, 8 km, 7 min |
| the same [9] | Chingavanam - Kottayam, 7 km | 38 min | Tiruvalla - Changanassery, 8 km, 9 min |
| Venad Express, south to north [5] | Thrippunithura - Ernakulam Town, 12 km | 27 min | Ettumanur - Piravom Road, 21 km, 21 min |
| the same [5] | Wadakkanchery - Shoranur (its end), 16 km | 67 min | Shoranur - Wadakkanchery the other way, 17 km, 20 min [6] |
| Venad Express, north to south [6] | Aluva - Ernakulam Town, 17 km | 55 min | Angamaly - Aluva, 9 km, 17 min |
| Parasuram Express [7] | Feroke - Kozhikode, 9 km (then a 35 min halt) | 53 min | Tanur - Parappanangadi, 8 km, 6 min |
| the same [7] | Neyyattinkara - Thiruvananthapuram Central, 18 km | 54 min | Kazhakuttam - Chirayinkeezh, 15 km, 11 min |
| Chennai-Guruvayur Express [8] | Cherthala - Ernakulam Jn, 33 km (single line) | 80 min | Kayamkulam - Haripad, 13 km, 13 min |
| the same [8] | Irinjalakuda - Thrissur, 24 km | 59 min | Aluva - Angamaly, 10 km, 10 min |

So a real train carries a few minutes of slack spread over its run and tens of minutes lumped before
the major stations and its terminal; on time it arrives early and waits for its booked departure
there (or is held outside the station when the platform is not free [1]).

**Precedence.** Mail and express trains take precedence over ordinary passenger trains, but local
passenger and MEMU trains are often given precedence over long-distance trains because they serve
commuters [3]. In Kerala the holding of other trains for Vande Bharat drew public complaints in
2023-2025: passengers reported holds of up to 45 min (a MEMU at a coast single-line station; the Palaruvi
Express stopped for a Vande Bharat to overtake it), and the railway said the regulation had come down
"from 40 minutes to 15-20 minutes" [10][11]. A booked precedence of more than about 20 min is
treated as an abuse, not as a normal booking.

**Zero-based timetabling.** The 2020-21 zero-based timetable, built with IIT Bombay, re-planned paths
from scratch, rationalised stoppages and reviewed the time allowances and slack [12][13]; the aim
was faster journeys with the slack kept where it is needed, not spread everywhere.

## The day against it (R118, on paper)

Booked holds (`booked_wait_minutes`) in the pack, by length (the station kinds are those defined
below, worked out by `physics_booking.majors` and the planner's `world_stations` for R118's railway;
majors here: Kozhikode, Shoranur, Vallathol Nagar, Thrissur, Ernakulam Jn, Alappuzha, Kayamkulam,
Kollam, Thiruvananthapuram North and Central, Nagercoil, Kottayam, Coimbatore, Guruvayur):

| | 0-5 | 5-10 | 10-15 | 15-30 | 30-45 | 45+ | calls | hours |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| all | 257 | 279 | 135 | 95 | 10 | 6 | 782 | 122.1 |
| local | 125 | 138 | 93 | 58 | 10 | 3 | 427 | 73.3 |
| mail | 106 | 126 | 29 | 28 | 0 | 3 | 292 | 40.0 |
| superfast | 20 | 10 | 13 | 8 | 0 | 0 | 51 | 7.5 |
| Vande Bharat | 6 | 5 | 0 | 1 | 0 | 0 | 12 | 1.2 |
| at a major station | 39 | 41 | 17 | 12 | 0 | 1 | 110 | 15.4 |
| at a loop station | 175 | 201 | 106 | 81 | 10 | 5 | 578 | 96.3 |
| at a wayside station | 31 | 36 | 11 | 1 | 0 | 0 | 79 | 9.1 |
| at a halt | 12 | 1 | 1 | 1 | 0 | 0 | 15 | 1.3 |

Against the caps below: 242 holds are over their cap (135 at loops, 13 at majors, and all 94 at
wayside stations and halts, whose cap is 0), 31.4 h of hold beyond the caps; 18 trains have more than
two holds over 10 min (K1 149 min in 14 holds, L002 145 in 10, L089 125 in 6, M136 110 in 12).

The 50 holds over 20 min, by what they are for (the planner's conflicts at each, from the lead's
`baseline-paper-R118.md`):

| What | Holds (min) | Would the real railway book it? |
|---|---|---|
| A local overtaken by a flight of expresses at a loop | L045 53 (six trains), L167 35, L026 34, L194 30 (two Vande Bharats), L164 30, L043 29, L156 28, L009 26, L157 26, L020 24, L054 24, L022 23, L034 23, L053 23, L019 22, L012 21, L105 21 | The kind, yes (a WTT precedence at a station with a loop); the length, no: 15-20 min is the ceiling. Split over two loops, or start the local behind the flight. |
| A crossing (or two) on single line | L209 43, L206 38 (at its first call), L088 40 and 33, L082 40, M004 28, M075 27, L003 26, L006 26, L068 26, L089 26, L066 25, L005 25, M013 23, M005 21 | The kind, yes; the length only where two or three opposing trains cross at one station (up to about 20 min); one crossing of 38-43 min, no. |
| A mail or superfast held behind a slower train it may not pass (`headway`, `overtake_earlier`) | M132 75, M143 54, M068 25, M136 25, S048 25, M129 24 and 21, M131 24, M147 24, M136 23 | No. The faster train takes precedence or the slower one is timed after it. |
| Waiting for a platform at the next station (`capacity`) | L089 57, K1 34 and 21, L002 33, L012 32, S002 24 (a superfast) | No. That is a timetable conflict to be removed by retiming, not a booked halt. |
| Held where the two trains' ways have not yet met | M149 59 (Kayamkulam, for a Vande Bharat that catches it beyond Ernakulam by another line) | No. |
| Several of the above at a terminal approach | L076 50 (two crossings, an overtake, a platform) | No. |

What the real railway would recognise in the day: the 1-2 min calls, the 5-10 min precedences at
loop stations (536 of the 782 holds are 10 min or less), single crossings of 5-15 min, and the
longer halts at major stations. What it would not: holds at wayside stations and halts at all
(94 calls, 10.4 h: a train standing on a running main of a two-road station blocks that line), the
same train held at four to fourteen places (18 trains), mails held behind locals, and any booked
hold for a platform that is not free.

## The specification

### Kinds of station (generic: from the railway the sim builds and the timetable; never a list of names)

| Kind | Rule | On R118's railway |
|---|---|---|
| halt | no road a train can stand on aside the main in either direction (no loop with a platform face), or a through halt | 41 (cabins included) |
| wayside | two roads on double line, each the running main of its direction: a train can call but cannot be passed except on the other line's main | 18 |
| loop | the dispatcher's loop (`kerala_overtakes.world_stations` `pass_loop`, `priority_dispatch.next_loop`): three platform roads or more, or every road serving both directions (a crossing station on single line) | 62 |
| major | a station with three platform faces or more that is a junction of lines (three neighbouring stations or more in the railway's road model, a cabin between seen through), the end of the railway (one neighbouring station at most), or has a depot; and any station with six faces or more (`physics_booking.majors`) | 14 |

The rule for major is in `tools/timetables/physics_booking.gd` (`majors`, `neighbours`), read from
the checks' road-level model (`tools/tt_builder/check/network.gd`), so it follows the map when it
grows. A timetable test may be added by the planner where it helps: a loop station where at least
half of the mail, express and superfast trains passing call is an "express station" (books 2 min
calls; overtakes there count as at a major).

### The longest booked hold (minutes beyond the train's dwell)

| | local / MEMU | mail / express | superfast / Vande Bharat |
|---|---:|---:|---:|
| ordinary call (no hold): halt / wayside / loop / major | 0 / 0 / 0 / up to 5 | 0 / 0 / 0 / up to 5 | 0 / 0 / 0 / up to 3 |
| long halt for slack, reversal or a crew change: major only | 20 | 15 | 10 |
| being overtaken: halt / wayside | 0 / 0 | 0 / 0 | 0 / 0 |
| being overtaken: loop | 15 | 10 | 5 |
| being overtaken: major | 20 | 15 | 10 |
| crossing on single line: loop, one opposing train | 10 | 10 | 5 |
| crossing on single line: loop, two or more opposing trains | 15 | 15 | 10 |
| crossing on single line: major | 15 | 15 | 10 |

And for each journey:

- at most two holds over 10 min;
- all booked holds (the slack before major stations not counted) at most 15 % of the journey's
  running time for a local, 10 % for a mail, 5 % for a superfast or Vande Bharat;
- never held twice for the same faster train, and never held behind a slower train (a mail behind a
  local): the faster train is given the precedence or the slower one is timed after it;
- never a booked hold for a platform that is not free ahead (a capacity conflict is retimed);
- a flight of fast trains passing within the cap counts as one precedence; a longer flight is split
  over two loops.

### Where the slack goes

Today the whole 7 % allowance is spread over every run, so a train on time is a few seconds early
at every call and almost never "arrives early and waits" (the lead's trials: only 3.4-3.7 % of
calls arrive more than 1 min ahead of booking). The real railway spreads a small engineering
allowance and lumps the traffic recovery time before major stations and terminals. The setting
(`physics_booking.gd slack`, off by default):

- `spread`: the share of the technical minimum booked on every run (proposed 0.04, about the
  engineering allowance: 4 % of a 60 min run is 2.4 min);
- `major_seconds`: seconds more on every run that ends at a call at a major station, booked on the
  arrival there (proposed 120 s). The departure from the major station is its arrival plus its
  dwell, as before, so in the pack the booked arrival is 2 min later than the train needs; a train on
  time arrives about 2 min before it and waits for its booked departure, and a late one recovers
  there.

With the majors of R118's railway 14-40 km apart this keeps about the same total allowance as the
7 % spread (see the paper figures below). Trials: `--slack=<spread>,<seconds>` on the author tool's
command line (read by `physics_booking.gd` itself); a day books it from `BOOKING.slack` with one line
next to `booker.mode` in `kerala_overtakes.gd plan()`: `booker.set_slack(booking.get("slack", {}))`
(for the planner or the lead to add; not added on this branch).

### A path that needs more waiting than the caps

In this order:

1. **Split it**: two precedences at two loops, each within its cap, never at a halt or wayside
   station (the planner's `_hold_node` already takes the latest loop before the catch; take the loop
   before that for the first train of the flight).
2. **Take it at a major station on the way** as a long halt within the long-halt cap: the train
   arrives early there anyway with the slack above.
3. **Move the start**: later, behind the fast train or flight (the planner's `caught_start`, up to
   20-30 min), or earlier, ahead of it. No departure is fixed for its own sake: K1 (the Ernakulam
   Junction-Nagercoil Junction passenger) may be retimed like any other train when that makes the
   day more realistic (the user, 8 December).
4. **Give the faster train the precedence** where a mail is behind a local (plan the mails among the
   day's own by precedence, not by phase).
5. **Cut or shorten the service** where a local would need three or more precedences in 50 km, or a
   crossing over the cap on a branch with one loop: end it at the major station before the stretch,
   or drop it (the user allows cutting a few trains on an overloaded stretch).

The number of overtakes is not a target to protect (the user, 8 December): an overtake the real
railway would not book (at a wayside station or a halt, a mail behind a local, a third precedence of
the same local) is dropped, not moved, if no realistic place is left. The day should still be lively
(overtakes at loops and major stations, crossings on the single lines) with no pointless holds.

## Paper figures

Authored side by side on R118's code and moves (`-- --slack=<spread>,<seconds>`); booked holds by
the audit above; quick checks by `tools/check_day_pack.gd`:

| Variant | Booked holds | Over 30 / 45 min | Over the caps (excess) | Trains with 3+ holds over 10 min | Planned overtakes | Unresolved | Too fast / meets / headway |
|---|---:|---|---|---:|---:|---:|---|
| off (R118) | 122.1 h at 782 | 16 / 6 | 242 (31.4 h) | 18 | 603 | 12 | 0 / 0 / 5 |
| 7 % spread, 0 s (slack on, same booking) | identical pack (byte for byte) | | | | | | |
| 6 % spread, 60 s | 145.3 h at 797 | 35 / 17 | 286 (49.2 h) | 26 | 604 | 10 | 0 / 13 / 3 |
| 5 % spread, 90 s | 142.7 h at 778 | 28 / 19 | 258 (50.5 h) | 21 | 648 | 16 | 0 / 8 / 12 |
| 4 % spread, 120 s (proposed) | 157.6 h at 788 | 54 / 32 | 286 (61.5 h) | 33 | 660 | 18 | 0 / 11 / 19 |
| 3 % spread, 180 s | 145.5 h at 759 | 34 / 20 | 268 (50.6 h) | 28 | 640 | 16 | 0 / 16 / 12 |

`--check` with the setting off: REPRODUCED. Runs booked too fast stay 0 in every variant. But on
R118's moves every variant books more and longer holds, more unresolved trains and single-line meets:
as with the floor mode (above in `docs/new-day.md`), any change of running times moves every conflict
of a plan whose departures are tuned to the old times, and the planner's holds grow without a cap
(the worst new holds are platform-capacity holds at terminals and on the coast single line, e.g. 135
min at Thiruvananthapuram North in the 4 % / 120 s variant). The slack placement is therefore not
proposed on its own: it stays off, and should be tried again only on top of the planner's caps by kind
(this specification) and its fixes, when a re-timed day is authored anyway. Its paper figures will
then be judged with the caps in force, and its effect in trials by the share of calls at major
stations where a train arrives early and waits for its time.

## Speed limits of passenger and MEMU trains (8 December 2026, evening)

The question: would capping the game's passenger trains at 90 km/h and its EMU and MEMU locals at
80 km/h be realistic? Web research only, plus the pack and the code on paper.

### What the real railway allows

- **There is no class-wide cap for passenger trains below the coaches' or the section's limit.** A
  train's maximum permissible speed is the lowest of its stock's speed certificate, the locomotive's
  and the section's; its booked speed is set about 10 % below the maximum permissible speed (12.5 %
  on Northern Railway), and crews may run at the maximum permissible speed [1]. Zonal railways may
  introduce broad-gauge trains up to 110 km/h on their own authority [14].
- **ICF coach rakes (ordinary passenger trains, any engine):** 110 km/h; the all-coil ICF coaches
  were cleared for 110 km/h by RDSO speed certificate MC/SPD/BG/110-130 (1981) [15]. Older or
  special stock is lower (a 100/105 km/h row for ICF and RCF coaches appears in a freight corridor
  RTI table [16]). The engine (WAP-4, WAP-7, WDM-3A) does not lower this.
- **MEMUs:** the conventional (DC traction motor) MEMUs have a maximum permitted speed of 105 km/h
  and a design speed of 110 km/h; the third-generation (three-phase) MEMUs a design speed of 110 km/h;
  ICF's newer MEMUs are built for 110-130 km/h [17]. RDSO issued a final speed certificate for 110
  km/h for a MEMU type in July 2024 after trials (as summarised in Railway Board papers and press [18]).
- **DEMUs:** older 700 hp DEMUs 100 km/h; a railway meeting record notes 1600 hp DEMUs held to 75 km/h
  and asks for 100-110 [19] (the zone is not clear from the record).
- **Suburban EMUs** (not in Kerala): 100-110 km/h on the suburban sections; press reports of raising
  them to 110 km/h [18].

### What limits trains in Kerala: the sections

- In 2022 most Kerala routes were "D group" routes, 100 km/h at most; Thiruvananthapuram-Kayamkulam
  was to go from 100 to 110, Kayamkulam-Turavur and Turavur-Ernakulam to 110, Ernakulam-Shoranur
  from 80 to 90, then 130 and later 160 in later phases [20][21]. The Alappuzha route and
  Shoranur-Mangaluru were re-grouped to "B group" (130 km/h) to be upgraded; the Kottayam route was
  left out of that project for its curves and bridges [20]. Shoranur-Mangaluru and Podanur-Shoranur
  were being raised from 110 to 130 with targets of March 2025 and March 2026 [21]; in August 2025 the
  Thiruvananthapuram division still spoke of reaching 100-110 km/h across the state [21].
- The Nilambur branch's line speed is given as 85 km/h [22]; the Guruvayur branch is a short
  single line at similar speeds.

So in Kerala a local is held to 80-110 km/h by the sections, not by a rule for its class; where a
section allows more, the coaches (110) and MEMUs (105-110) set the limit.

### Real section times of local trains (public timetables)

| Train | Stretch | Booked | Calls between | Average |
|---|---|---:|---:|---:|
| Kollam-Ernakulam MEMU via Kottayam [9] | Kollam - Kayamkulam, 41 km | 58 min | 5 | 42 km/h |
| the same | Kayamkulam - Chengannur, 20 km | 24 min | 2 | 50 km/h |
| the same | Tiruvalla - Changanassery, 8 km (start to stop) | 9 min | 0 | 53 km/h |
| the same | Kollam - Thrippunithura, 146 km (before the lump into Ernakulam) | 244 min | 22 | 36 km/h |
| Kollam-Kanyakumari MEMU [23] | Kollam - Kazhakuttam, 51 km | 65 min | 12 | 47 km/h |
| the same | Kappil - Edavai, 3 km (start to stop) | 3 min | 0 | 58 km/h |
| the same | Thiruvananthapuram Central - Nagercoil Town, 66 km | 87 min | 11 | 46 km/h |
| Shoranur-Nilambur Road passenger [24] | 66 km | 95 min | about 10 | 42 km/h |

A start-to-stop run of 3 km in 3 min (58 km/h average) needs a top speed of about 80 km/h with a
MEMU's acceleration and braking; 8 km in 9 min needs only about 60. The public times carry slack, so
the trains reach 90-110 where the section allows, but the bookings themselves would be met at 80.

### What the game uses now

- **Stock** (`sim/stock/ported_stock.gd configure`): ICF rakes 110 km/h (any engine); LHB rakes
  140; the IR rakes 130 (Tejas 160); three-phase MEMU (`memu3`) and DEMU (`demu`) 110; Vande Bharat
  180.
- **Class cap** (`tools/timetables/kerala_overtakes.gd SPEED_CAP`, written to every service as
  `speed_limit_kmh` and used by the booker, `physics_booking.sim_train`): local 110, mail 110,
  superfast 110, Vande Bharat 130.
- **The pack (R118):** locals 226 (memu3 92, ICF loco-hauled 116, DEMU 18), all 110 km/h; mails 150
  and superfasts 56 at 110 (ICF and LHB); Vande Bharats 16 at 130.
- **The sections:** the railway's tracks are 130 km/h over about 540 km of edge (both lines
  counted), 100-125 km/h over about 410 km, 80-95 km/h over about 290 km, the rest lower (loops,
  yards, junctions). Much of the main line is thus faster than Kerala's sections are today
  (100-110), so a local in the game reaches its 110 more often than a real one would.
- **Section times of the game's locals (R118 pack, without booked holds, median):** Kollam -
  Kazhakuttam 74.8 min (12 calls; real MEMU 65), Kollam - Kayamkulam 49.5 (5 calls; real 58 with
  slack), Kayamkulam - Chengannur 20.5 (real 24), Thiruvananthapuram Central - Nagercoil Junction
  83.5 (real 87 to Nagercoil Town), Shoranur - Nilambur Road 94.8 (real 95). The game's locals already
  run about as slowly as the real ones, or slower (they include ICF rakes behind diesel engines and
  the 7 % allowance; real calls are 1 min, as here).

### Recommendation

- **90 km/h for all passenger trains and 80 km/h for all EMU and MEMU locals is not realistic as a
  class rule.** No such rule exists; the coaches are good for 110 and MEMUs for 105-110, and the
  real limit is the section's. A class cap of 80 would make MEMUs slower than the loco-hauled
  passenger trains, the opposite of the real railway (MEMUs accelerate faster and are the faster
  locals).
- **Realistic generic caps by stock**, if a cap by stock is wanted: ICF loco-hauled passenger 110
  (100 where the engine is an older diesel, as a choice of realism, not a rule); conventional MEMU
  105; three-phase MEMU 110; newer MEMUs 110 (130 only where certified and the section allows);
  DEMU 100; mail and express by their coaches (ICF 110, LHB 130 on these sections); Vande Bharat 130.
  That is today's game but for DEMUs (110 -> 100).
- **If the aim is that locals feel slower,** the realistic lever is the sections: Kerala's main lines
  are 100-110 km/h today (Ernakulam-Shoranur 90, the Kottayam route lower in places, the branches
  80-85), while the game books 130 over much of its main line. Lowering the sections affects every
  class alike, as on the real railway.
- **What 90 / 80 would do to the timetable (estimate on paper, not authored):** a start-to-stop run
  of 4 km (the locals' usual spacing) takes about 187 s at a 110 cap, 206 s at 90 (+10 %) and 220 s
  at 80 (+18 %), with 0.5 m/s² acceleration and 0.6 m/s² braking. On longer runs and 130 km/h
  sections the loss is larger. The locals' booked journeys (mean 122 min) would lengthen by roughly
  10-20 min, they would be caught by expresses more often (more precedences and longer holds at the
  loops), and the game's locals would become slower than the real ones on the stretches compared
  above (Kollam - Kazhakuttam about 85 min against the real 65). Not recommended.

## Sources

1. IRFCA, Indian Railways FAQ, Railway Operations I (working timetable, technical halts, recovery
   time EA and TRT, minimum and normal running time): https://irfca.org/faq/faq-ops.html
2. Railway Board (Civil Engineering), Engineering Time Allowance letter, 11 August 2023 (6 and
   8 min per 100 km), as summarised in search results; the PDF could not be fetched:
   https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/CE_II/2023/Engineering%20time%20allowance%20ETA%2011_08_23.pdf
3. IRFCA, Indian Railways FAQ, Railway Operations III (control, precedence of trains, local trains
   given precedence): https://irfca.org/faq/faq-ops3.html
4. Hansen and Pachl, Railway Timetabling and Operations (regular allowance 3-7 % in Europe), as cited
   in National Academies, Operating Margin and Recovery Factor Practices for Travel Time Estimation
   and Rail Scheduling (2026): https://www.nationalacademies.org/read/29463/chapter/3
5. RailYatri, 16302 Venad Express timetable: https://www.railyatri.in/time-table/16302
6. RailYatri, 16301 Venad Express timetable: https://www.railyatri.in/time-table/16301
7. RailYatri, 16650 Parasuram Express timetable: https://www.railyatri.in/time-table/16650
8. RailYatri, 16127 Chennai Egmore-Guruvayur Express timetable: https://www.railyatri.in/time-table/16127
   (and 12076 Jan Shatabdi: https://www.railyatri.in/time-table/12076)
9. Total Train Info, 66300 Kollam-Ernakulam MEMU via Kottayam (timetable of 2019):
   https://www.totaltraininfo.com/train/66300/schedule
10. Onmanorama, 28 October 2023, on Vande Bharat and the regulation of other trains in Kerala:
    https://www.onmanorama.com/travel/travel-news/2023/10/28/vande-bharat-affecting-kerala-rail-traffic.html
11. Onmanorama, 12 August 2024, Palaruvi Express held for Vande Bharat:
    https://www.onmanorama.com/news/kerala/2024/08/12/vande-bharat-delays-palaruvi-express-passengers-protest-ernakulam.html
12. Deccan Herald, Railways to introduce zero-based timetable:
    https://www.deccanherald.com/india/railways-to-introduce-zero-based-timetable-around-6000-stoppages-may-be-scrapped-865177.html
13. The Hitavada, 19 June 2020, Railways fine tuning zero based time table:
    https://www.thehitavada.com/Encyc/2020/6/19/Railways-fine-tuning-zero-based-time-table-to-speed-up-movement-of-trains.html

14. Railway Board, Civil Engineering Policy Circular No. 6 (2023), zonal introduction of trains up to
    110 km/h on broad gauge (as summarised in search results):
    https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/2024/Policy%20Circular%20No_%206%20-%202023.pdf
15. Railway Board letter citing RDSO speed certificate MC/SPD/BG/110-130 of 20.01.1981 for ICF
    all-coil coaches (as summarised in search results): https://indianrailways.gov.in/railwayboard/
16. DFCCIL RTI reply with a table of rolling stock speeds (as summarised in search results; column
    headings not seen): https://dfccil.com/upload/RTI-947-r_A8J6.pdf
17. Wikipedia, MEMU: https://en.wikipedia.org/wiki/MEMU
18. Swarajya, local trains to move at 110 km/h, and Railway Board papers on an RDSO final speed
    certificate of 27.07.2024 (as summarised in search results):
    https://swarajyamag.com/news-brief/need-for-speed-soon-local-trains-will-move-at-110-kmph-to-help-reduce-travel-time-for-passengers
19. Minutes of a railway users' meeting on DEMU speeds (as summarised in search results):
    https://st2.indiarailinfo.com/kjfdsuiemjvcya4/0/7/8/5/4260785/25/minutesmeeting120116391820.pdf
20. Onmanorama, 6 October 2022, Railways to upgrade speed to 130 km/h in Kerala:
    https://www.onmanorama.com/news/kerala/2022/10/06/railways-upgrade-speed-130-kilometers.html
21. Kerala Kaumudi, Kerala Rail News and Rail Analysis reports on speed enhancement, 2022-2025 (as
    summarised in search results): https://keralarailnews.com/1826/speed-enhancement-works-in-progress-in-kerala
22. Wikipedia, Nilambur-Shoranur line: https://en.wikipedia.org/wiki/Nilambur%E2%80%93Shoranur_line
23. Total Train Info, 66304 Kollam-Kanyakumari MEMU (timetable of 2019):
    https://www.totaltraininfo.com/train/66304/schedule
24. Ixigo, 56323 Shoranur-Nilambur Road passenger (as summarised in search results):
    https://www.ixigo.com/trains/56323

Public timetables change; the figures above are as the pages gave them when read (8 December 2026).
