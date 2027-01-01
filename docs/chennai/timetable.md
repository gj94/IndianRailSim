# The day with the line to Chennai Beach (agent `timetable`, from 29 December 2026)

Branch `next/chn-timetable`, cut from f03f0d23. **Status: Friday planned with the real train and tried in the morning (section 5); the full day follows.** The recorded 733-train day is not touched.
Marks: **[c]** counted from data, **[w]** worked out, **[a]** assumed.

Sources: this repository's day (`kerala-whole-map-8.json`), agent `lines` (`lines-trains.md/.csv`), agent `suburban` (`suburban-*.csv`). The two agents' CSV files come from
erail.in, which states no licence: they are read where they are, and no table copied from them is kept here. Scripts: `C:\w\appdata\chn-timetable\work\a5.py` ... `a9.py`, `md.py`.

## 1. How many

| Part | Services |
|---|---:|
| The 733-train day | 733 |
| - made-up trains beyond Dindigul taken out (section 3) | -14 |
| second halves: trains that leave at Trichy for Thanjavur and come back at Villupuram, two services each | +20 |
| real daily trains that run only north of Dindigul (44 trains, 3 pairs of them by Thanjavur in two halves) | +50 |
| locals of the South line, a weekday (Beach, Egmore, Tambaram, Guduvancheri, Chengalpattu and beyond to Arakkonam), among them 4 through trains of the North line cut at Beach | +222 |
| **Plan R** | **1,011** of 1,024 |
| not in it: 65 daily trains that only cross at Trichy, Vriddhachalam or Villupuram | 65 |
| not in it: 44 trains of some days north of Dindigul (56 services), 14 crossing ones | 70 |

**Corrected 29 Dec:** the first report said 1,022. It counted the 4 through trains twice, an assumed 40415 (which could not be read, now left out), and 6 empty EMU runs (now needless, section 2). Eight numbers of the research's list are the same train under its number of January 2027: not counted twice.

**Everything together would be 1,160 services: over 1,024.** R fits with 13 to spare. `MAX_SERVICES` would have to go up for the crossing trains.

### Trains at once (most in any minute of the hour, counted as a run counts them: rake out 21 min before, home 23 min after; the turning EMUs until they have turned) [w]

| Hour | 733 day | R without the north-only trains | **R** | R without the 66 specials | R without trains of one day a week |
|---:|---:|---:|---:|---:|---:|
| 6 | 119 | 152 | 161 | 145 | 133 |
| 8 | 130 | 167 | 176 | 163 | 149 |
| 10 | 136 | 173 | 180 | 164 | 146 |
| 13 | 130 | 160 | 162 | 146 | 119 |
| 16 | 134 | 172 | 181 | 163 | 131 |
| 18 | 137 | 182 | **195** | 178 | 148 |
| 19 | 138 | 176 | 187 | 171 | 142 |
| 20 | 136 | 176 | **185** | 169 | 140 |
| 21 | 131 | 161 | 169 | 154 | 123 |
| Services | 733 | 972 | 1,022 | 952 | 832 |

**The 160 of engine.md at 20:00 left something out:** it adds the locals to today's trains, but our own 140 trains beyond Dindigul now stay on the map three to six hours longer. That alone is 20 - 25 trains at once more.
A day in which every train of some days runs only on its days (three draws by lot) has about 815 services and 145 - 149 at once at the most: it is the running of all weekly and seasonal trains on one day that makes the number, not Chennai.

### One real weekday [w]
Every train of some days runs only if that is its day (`runs.txt`; 5 services without published days by lot; every seasonal train taken as in season). Season dates are not applied.

| | Mon | Tue | Wed | Thu | **Fri** | Sat | Sun |
|---|---:|---:|---:|---:|---:|---:|---:|
| Services | 811 | 792 | 776 | 807 | **817** | 792 | 790 |
| of them trains of some days | 98 | 75 | 63 | 91 | **100** | 77 | 73 |
| of them specials (numbers with 0) | 9 | 16 | 3 | 9 | **14** | 6 | 9 |
| Most at once | 149 | 146 | 144 | 152 | **149** | 143 | 141 |

Friday is the best: most services, most trains of some days, 14 of the 66 specials. By the hour, from 0 to 23: 35 43 47 57 77 105 131 139 145 146 143 134 129 119 119 126 137 141 149 145 143 128 121 114.

### Who goes first if room is needed
In this order, ten services and one more: Z59A/B, Z57A/B, X-MDVTPJ and X-TPJMDV (Madurai - Dindigul, beside the real 76835/6, 16867/8 and 56717/8), 06109R, S-TENKCG and S-KCGTEN (another Humsafar pair of 12 trains), 07436/07435.

### Saved state [w]
Today 0.16 MB for every finished train (from 37.6 MB at 08:30 and 88.3 at 18:30). R: about 99 MB at 18:30, 125 at 23:00, 137 when the last trains are in; the most is 160. With the passenger lists of finished trains dropped (engine.md) about 40.

## 2. Rakes and where they stand

### EMUs, with `forms`
**186 of the 222 locals go out again as another by `forms`; 26 rakes begin the day on the map, 10 trains come in from beyond it** [c: freshest rake first, 5 minutes to turn]. That order matters: with the
rake that came first going first, as suburban.md 2.6 has it, a rake stands 43 minutes at Beach and blocks a platform; with the freshest first 87 of the 93 turns at Beach take 20 minutes or less.

| Station | Rakes at the start | at the end | Turning in platforms, most | Lying by: night / most by day | Yard roads |
|---|---:|---:|---:|---|---:|
| Beach | 6 | 5 | 2 | 6 / **5 (10:45 - 18:30: 3 to 5)** | 1 |
| Egmore | 1 | 2 (1 with 40415) | 1 | 2 / 3 | 0 |
| Tambaram | 12 | 14 | 2 | **14 / 13 (12:00 - 15:00)** | 9 |
| Guduvancheri | 0 | 1 | 1 | 1 / 0 | 0 |
| Chengalpattu | 7 | 4 | 2 | **7 / 2** | 1 |
| together | 26 | 26 | | 26 / 19 | 11 |

What does not fit, counted strictly (one rake a road, nothing vanishes):
> The figures below were made before Beach had road 9 and its second siding; what they changed is in section 5, "How all 222 locals got in".

- **By day 19 EMUs lie by at about 13:00 and there are 11 roads**: 4 too many at Tambaram, up to 4 at Beach. The six fast morning trains of the main pair make the crowd at Beach. They can lie on roads 1 and 4, but
  road 1 is also the road to Royapuram. The first report sent three rakes back empty to Tambaram. **Taken out: no source says such runs exist there.** Then Beach is one road short by day: with rakes lying on roads 1 and 2 and in the siding, a third one comes to roads 6 and 7 at almost every arrival from
  10:15 to 16:00 (published times). Road 4 would be that place, but on this map it cannot be entered from Egmore. Asked of `map` through the lead, 29 Dec.
- **By night 26 rakes, 11 roads.** Beach: siding and all five platform roads hold 6, and nothing passes to Royapuram between about 23:00 and 05:30, so it just fits, with three of the rakes brought in over the main pair (from the suburban
  pair only 6 and 7 are reached). Chengalpattu: siding and five of its seven roads hold 6 (two must stay free for 16 night expresses), one short. Tambaram: 9 in the shed, 14 wanted; roads 10 and 11 make 11, **three short**.
- **The day does not repeat in the game.** A world begins at 00:00 with an empty map and each service runs once; there is no second morning. So nothing stands overnight at the start: a rake comes out of a yard, or appears in its platform three minutes before it leaves.
  At the end of the day a rake that finds no yard road goes looking over the whole map (`depot_workings.gd` `choose`): that is how an EMU gets to Trichy. A rake can be told to stay only by station (`stable_in_place`), not by train.
  **Wanted: a mark on the service, for instance `"stays": true` on its last stop: the rake is stabled where it ended.** 12 trains need it (5 Beach, 2 Egmore, 1 Guduvancheri, 4 Chengalpattu). It is a change in sim/, not mine.

Tambaram's real shed starts twelve rakes a day [c, timetable], more than the nine roads laid. Taking the game's "in depot storage" there as the inside of the shed is therefore true to life, and the 733 day does the same at Madurai and Kollam. At Beach and Chengalpattu it is not: no shed is there.

### Express rakes, at the worst hour, by kind of rake [w]

| | R | with all 53 made-up trains | Yard roads |
|---|---:|---:|---:|
| Egmore, 14:15 | 19 | 23 | 8, four of them long enough |
| Tambaram, 08:30 - 13:30 | 12 | 13 | 4 |

The trains come in from 4 to 12 and go out from 13 to 24 o'clock: `forms` cannot help much, since what stands there are the night trains' rakes. In life they go to Gopalsamy Nagar's pits and to Tambaram's. In the game they do what
rakes do at Madurai: ten minutes in the yard, then away. **Counted strictly 11 rakes too many at Egmore and 8 at Tambaram; with the game's storage each yard road only has to pass its rakes on**, about four an hour at Egmore from 5 to 8 (four long roads, some 25 minutes each: possible, not tried).

## 3. The 53 trains beyond Dindigul with no real train behind them

Rule: a real train of the same way and hour makes ours needless; a made-up one stays where it gives a rake kind or a journey the owner asked for, and ends where such a train would.
Every kind of rake keeps four trains or more after this.

| Ours | From - to | Proposal | Why |
|---|---|---|---|
| S-NCJMAS, S-MASNCJ | Nagercoil - Egmore, Garib Rath | **out** | Kanniyakumari Express and the weekly 12667/8 run then |
| S-TENMAS, S-MASTEN | Tirunelveli - Egmore | **out** | Nellai Express |
| S-TCNTBM, S-TBMTCN | Tiruchendur - Tambaram | **out** | Chendur Express |
| 0634, 0634R | Thiruvananthapuram - Egmore, a special of 2006 | **out** | no such train today; S-TVCMAS shows the way |
| S-MASPLK, S-PLKMAS | Egmore - Palakkad | **out** | the real one, 22651/2, is in the day by Karur |
| S-NCJHWH, S-HWHNCJ | Nagercoil - Howrah | **out** | the real 12665/6 is there |
| S-TVCMAS, S-MASTVC | Thiruvananthapuram - Egmore, Humsafar | stays, ends at Egmore | asked for by the owner |
| V-TNMAS, V-MASTN | Tuticorin - Egmore, Vande Bharat | **out** (first meant to stay) | only one of the pair finds a path (`OUT` in `chennai.py`) |
| D-MDUMAS, D-MASMDU | Madurai - Egmore, double decker | stays, ends at Egmore | a day train; one of three pairs of its kind |
| S-MDUPDY, S-PDYMDU | Madurai - Puducherry | stays, by the chord to Villupuram, turns there, out towards Puducherry | the way is there |
| S-TENKCG, S-KCGTEN | Tirunelveli - Kacheguda, Humsafar | stays, leaves at Trichy for Karur | as the real 16353/4 |
| 07436, 07435 | Nagercoil - Kacheguda, a real special of 2025 | stays, by the chord to Villupuram, out towards Katpadi | as the real special 07687/8; its own way beyond Trichy was not read |
| 06109R | Madurai - Tambaram, return of a real special | stays, ends at Tambaram | |
| S-TPJPLK, S-PLKTPJ | Trichy - Palakkad | stays, ends at Trichy | an intercity |
| S-TPJTCN, S-TCNTPJ | Trichy - Tiruchendur | stays, ends at Trichy | an intercity |
| X-TPJNCK, X-NCKTPJ, X-TPJNCJ, X-NCJTPJ | Trichy - Nagercoil, stopping | stays, ends at Trichy | locals over the full length |
| X-TNTPJ, X-TPJTN | Tuticorin - Trichy, stopping | stays, ends at Trichy | the same |
| Z42A/B, Z43A/B, Z60A/B, X-MDUTPJ, X-TPJMDU | Madurai - Trichy MEMU | stay, end at Trichy | one about every two to three hours |
| 56717, 56718 | Madurai - Dindigul in life | **end at Dindigul** | as in life; possible now with `forms` |
| X-MDVTPJ, X-TPJMDV, Z57A/B, Z59A/B | Madurai - Trichy MEMU | **end at Dindigul** | only two real stopping pairs run Trichy - Dindigul (76835/6, 16867/8); they come in instead |
| Z58A, Z58B | Madurai - Trichy MEMU | **out** | the least needed of these |

29 long-distance trains: 12 out, 17 stay. 24 stopping trains: 2 out, 8 end at Dindigul, 14 end at Trichy.

## 4. Marked, not confirmed

- Guruvayur (16127/8), Kollam Mail (16101/2), Boat Mail (16751/2), Kanniyakumari weekly (12667/8), Madurai weekly (22623/4) start and end at **Tambaram** in today's data. The railway called it a measure during the works; no official source was read.
- 16128 does not pass Dindigul or Madurai in today's data; the day sends it that way, as it does now.
- The end at Beach of the four through trains from the North line: the suburban pair does not reach the road to Royapuram.

## 5. The draft
**How it is made.** `tools/export_plan_model.gd` exports the railway with `TRAIN_GAME_CHENNAI_LINE=1` (its junction links come from the line files). `tools/timetables/whole_map/chennai.py` makes the rows: ours run on along their real way,
the 53 as in section 3, real daily trains north of Dindigul, the suburban trains. It reads the two agents' lists where they are; **its output holds their times and stays in the scratch folder.** Every service is in one set (`--sets=`):
local, north, daily, someday, weekly, special, made. `forms` links only two trains of the set `local`, so any other set can go without breaking a rake's day.
`plan.mjs` keeps the trains of edition 8 whose rows are the same and lays the others down among them; it knows `forms` (two trains, one road, the turn between them).

Assumed (no source says so):
- **40903 and 49007 go down the main pair in the evening**, as the nine morning fasts come up it. The pair of 40903 is open in the list. The list books 49007 on the suburban pair, but has it leave Beach after the stopping train 40557
  and be before it at Tambaram; one track does not allow that. The rake of 40903 lies on road 2 at Beach all day. 49007 starts on road 4, where trains can only start: the rake that came as 49006 cannot get there on this map and goes to a siding.
- **The rake of 40904 goes on from Beach by Royapuram**, as a west line train; some of those start at Beach. Six rakes come up the main pair in the morning and one goes down it: without this one lies at Beach all day that has no place.
- 40401 - 40418, all-stations trains in the list, run without a stop on the main pair, which has no platforms there on this map. They are about half an hour quicker than the list; that is shared between their two ends.
- 49001 - 49008 are one air-conditioned rake.
- **40415** (Egmore - Tambaram, "19:xx") runs in life, but its times could not be read: it runs as 40417, half an hour earlier (19:00). With it nine locals come into Egmore and nine go out, as in the list of numbers. So there are **223 locals**.
- **The third line** Chengalpattu - Guduvancheri, one track worked both ways, is used towards Chennai until noon and away from it after, by the trains that call at none of the halts it passes (`past` in a row). The halts have no platform on it:
  216 of the 223 locals call at all of them and cannot use it; 40802, 40903 and 40904 can. Which way the real railway works it was not found.
- 66056's rake goes out from Tambaram again as 66045 (list: in 08:25, out 09:45). That it is the same rake is inferred, as for 66052 - 66051 and 20628 - 20627 over the night at Egmore.

### The real train, and the time at a halt
The locals run as `emu_chn` (docs/chennai/emu.md). Beach - Tambaram Sanatorium, all stops, without other trains:

| | Minutes |
|---|---:|
| Published list | 50 |
| `emu_chn`, 60 s at each halt | 55.9 |
| `emu_chn`, 30 s at each halt [w] | 47.9 |
| the old `emu`, 60 s | 54.3 |

The research says the trains really stand about 30 s (inferred there). With two doors to a coach they stood 68 to 88 s in the game (281 halts, middle 76). Since 663f06c2 each coach has its real doorways, and a small halt takes
35 to 40 s from standing to moving (docs/chennai/emu.md). **Booked now: 42 s** (`dwellOf` in `settings.mjs`; the planner counts in steps of 6 s), 120 s at the large stations.

### What the planner has to know about a wide train
The suburban train is 3.66 m wide. `tools/export_plan_model.gd` writes a second list of close tracks (`fouling_wide`, 362 places) and `wide` for every kind of rake; the planner enters every train at these places and asks them when one of the two is wide
(`apart()` in `planner.mjs`; test: two expresses may, an EMU and an express may not, two EMUs may not, standing and running through).

### How all 222 locals got in
Laid down one after another like the expresses, 207 to 219 had a path, some of them half an hour from their time. What was wrong, in the order of what it brought:
1. **Beach had two roads where suburban trains turn.** With road 9 and the second siding (f664f6b9) a third.
2. **The list keeps its reserve before Tambaram (11 minutes towards Beach, 5 the other way) and before the ends (6 at Beach, 10 at Chengalpattu).** Our trains run 12 to 13 minutes quicker over the whole way, so they left the gaps the list has for them.
   A row now has `on_time`: the train starts at its minute, and stands at Tambaram until its minute, ten at the most.
3. **A local may go 12 minutes from its time and no farther** (`farthest`), and each minute costs. Before, it took the place of the next.
4. **At Beach the freshest rake goes out first**; what is over lies in the sidings. The other way round each of the roads was held 37 minutes.
5. **`close.mjs`**: trains lifted in small groups and laid down in another order, two rakes exchanging their next trains. From 214 to 222.
6. The rule for stations with a yard but few roads (one rake at a time) held up Chengalpattu's 5, 6 and 7, which its two few roads have nothing to do with.

**The locals alone: 222 of 222, none in another's way; half within 1 minute of their published time, nine in ten within 6, the farthest 12** (starts; the main pair's fasts are measured from the shared time). That was with the old `emu`. **With the real train, 60 s halts and 40415: 223 of 223, within 1, 7 and 12 minutes; with 42 s halts and the rule for wide trains (r2): 223 of 223, within 0, 5 and 12.**

**Among the expresses** (`close.mjs` on a whole day): the locals are laid down again among the other trains; when one has no path, some of the expresses that go the same way at that time are moved with it, and none of those may be lost.
What helped most was the third line: before the planner knew it, 64 expresses followed the locals from halt to halt.

### Roads a rake may end on
A row can name them (`platforms`), and `chennai.py` fills them in from the map's own links and the table of the yards:

| Station | A rake that turns at the platform | A rake from or to the yard |
|---|---|---|
| Beach | 6, 7, 9; from the main pair 1 (out on either pair) or 2 (main pair only); 4 for starts alone | siding between the pairs: 6, 7, 9; western siding: 9 |
| Egmore | 1, 2, 3, 6, 7, 9; hauled 1, 2, 3, 6, 9; never 4, 5, 8 | hauled the same; no yard for EMUs: first in, first out, and the last one stands on road 7 till the next morning |
| Tambaram, from Beach | 1, 9, 10, 11 | 10, 11 |
| Tambaram, from Egmore | 4: of 2, 4, 6, which it can reach, the only one that leads back | none |
| Tambaram, hauled | | 2, 4, 6 |
| Chengalpattu | 5, 6, 7 | 5, 6 |

### Two days
- **All days together** (every train of some days on the one day), and **one real weekday, Friday** (`--weekday=Fr`): a train runs if that is its day in `runs.txt`; one whose days were not read, by lot. All 222 locals run on a Friday.
- **On the way when the day begins** (`--under-way=<plan>`, set `under way`): the game's day begins empty at 00:00, so a night train that comes to the new line after midnight is missing there on the first day.
  A copy (key + `Y`) starts at the first call it leaves after midnight. On Friday only the trains that ran on Thursday have one. In the full day the trains of one day a week have none, for want of room.

### Friday, filled (plan hD, the plan now)
The owner decided on 29 December 2026: Friday, its quiet hours filled with **real trains that run on other days of the week**, no made-up trains for the gaps.

**How it is made**, all in `tools/timetables/whole_map/`; rows and plans stay in the scratch folder because they hold times read elsewhere:
1. `weekday.py own`: 27 Friday trains that had been shifted to be clear of another day's train get their published times back; 190 candidates of other days, each with its running days.
2. `plan.mjs --set=realFar:3`, then `nearer.mjs`: published times first. `close.mjs`: the locals.
3. `weekday.py copies`: trains of Thursday evening that are on the way at midnight start where they are then, now on every line.
4. `fill.mjs`: a candidate is taken at most 15 minutes from its published time, and pushes nobody more than 5 minutes farther from his. South of Dindigul first.
5. `meet.mjs`: made-up trains already in the day move to where real ones pass them; `--ease` takes them out of the fullest minutes.
6. `waits.mjs`: what every booked wait is for; those for nothing go. `test_fill.py` checks the result against the Friday before.

| | |
|---|---:|
| Services (limit 1,024) | 915: Vande Bharat 24, superfast 165, mail and express 214, locals 512, of them 223 suburban |
| Real trains of other days in it | 63 of 190; the others have no path within 15 minutes of their published time, mostly because a Friday train has it |
| Copies under way at midnight | 37; 16349 and 16127 found no path, 16629 stood in the way of 12685 |
| Most at once, as a run counts them | 146 at 09:00, over 145 for 3 minutes; between start and end 131 |
| Overtakes, for each train | 622, 0.68; without the suburban trains 0.85 |
| Booked waits | 75.6 h; none over 15 min at a small station, none over 20 at a major one |

By hour, as a run counts them, 00 - 23: 64 76 81 83 96 109 133 139 145 146 141 141 127 119 125 135 143 142 145 145 142 137 126 121.

**What the waits are for** (`waits.mjs`): overtakes 56.8 h, somebody met farther on, where the train would have to stand instead, 8.3, a train ahead 6.0, a crossing on single line 4.5, nothing 0.1. Before the fill it was 58.3 h, of them 42.0 for overtakes.

**South of Dindigul, beside the 733-train day:** 0.73 overtakes a train (471) against 0.83 (611) and 0.61 on Friday before; three trains with ten or more against seven. The lead accepted that on 29 December: real times come before overtakes.

**Made-up trains far from where they were:** the Tejas T-MAQCBE leaves at 05:07 (was 08:33), the special 01019R at 20:54 (was 17:09). Both may stay.

**Left as it is: 12667** (Tambaram - Nagercoil) runs 58 minutes behind its place, behind the evening locals. With everybody beside it moved by at most 3 minutes no path nearer to its time was found (up to 40 tries for each step).

### Trials in the game
| Trial | Trains | Finished | Longest wait | What it showed |
|---|---:|---:|---:|---|
| 05:00 - 11:00, no yards yet | 100 | 100 | - | the plan holds; no proof, rakes were taken away |
| 04:30 - 11:00, yards of cc9c4910 | 95 | 84 | 8.1 min | eight rakes went to another station's yard |
| 16:00 - 22:00, yards of cc9c4910 | | | 120 min | jam at Egmore: an empty rake (M108) waited on road 1 for the booked time of an empty run reckoned at 36 km/h |
| 04:00 - 07:00, locals alone, real train | 21 | 21 | 1.2 min | latest 0.6 min |
| **04:30 - 11:00, Friday, 0bf2db2d, real train** | 97 | 96 | 12.6 min, a rake in Tambaram's shed at the start of the window | no unsafe event, no rake to another yard |
| Dindigul - Villupuram, 08:00 - 13:00 / 19:30 - 23:30 / 00:20 - 05:00 | 21 / 21 / 21 | all | 2.1 / 0.9 / 3.1 | late at the end 0.2 at most |
| the last one with four trains 10, 15, 20, 30 min late | 21 | 21 | 2.7 | they win back 10, 15, 7 and 13 min; one other train is held 5 min and is on time at its end |
| Trivandrum - Eraniel - Tirunelveli, 03:30 - 08:30 / 08:30 - 13:00 / 16:00 - 21:00 | 23 / 25 / 31 | all | 0.1 / 0.1 / 2.1 | |
| Thrissur, Kozhikode, Nilambur, Coimbatore round Shoranur, 03:30 - 08:30 / 16:00 - 21:00 | 49 / 64 | all | 5.8 / 21.0 | evening: the Kannur Intercity waits 21 min before Shoranur, the Nilambur - Kottayam Express 14 |
| Dindigul - Madurai - Tirunelveli, 03:30 - 08:30 / 16:00 - 21:00 | 40 / 45 | all | 1.4 / 5.0 | |
| Plan hD: Dindigul - Villupuram, 07:00 - 14:00 | 28 | 28 | 0.1 | |
| the same with four trains 10, 15, 20, 30 min late | 28 | 28 | 7.5 | late at the end 0, 3.3, 9.4, 12.6; three locals held 6 to 8 min on the way are on time at their ends |
| Plan hD: round Shoranur, 16:00 - 22:30 | 80 | 80 | 15.6 | the Nilambur - Kottayam Express at Melattur, at the start of the window only: |
| the same, 14:30 - 18:30 | 62 | 62 | 3.9 | it is not held at all |

All but those of plan hD are from the plan before the rule for wide trains (fr11). None had an unsafe event.

**Counting what the rule for wide trains holds up:** `tools/whole_map/watch_wide.gd` (`wide_count.gd`), a run with the usual options. `tests/test_wide_count.gd`: it finds the wait and the route taken back where there must be one, and nothing where there must be none. "0 looks" means that nothing was counted. First window on the real line: hD, Chennai, 07:00 - 08:45, 34 trains, 718 looks (9.7 s of work): two empty rakes that leave Tambaram's shed wait 80 s (for L075) and 60 s (for L085) while an EMU stands beside the way out (TBM_TM4_4); no route taken back; no unsafe event. The dispatcher gave "waits for a free platform" as its own reason, so the rule had a part in these waits but was perhaps not the only cause.

**A window must not cut a train off at a junction.** Two windows jammed (Shoranur, Tirunelveli) because a train that runs on to a branch ended there in the window; the game then keeps it outside until its rake could leave again. With the branch in the window both finish.

In the Friday trial on 0bf2db2d, late at the end: locals (76) middle 0.0, most 1.6 min; mail and express (8) most 1.2; superfast (12) most 1.9; on the way a local 7.0 min at Urapakkam. The one not finished is a rake 1.6 m short of its mark in Egmore's yard road 4: the
yard takes a rake that leaves 5 m free at each end, the driver stops 7 m before a buffer. Told to the lead for `map`.
**Not proved by it:** the rule for wide trains was not in force; trains that run on over the edge of the piece are cut there; the evening is still to be tried.


### Mambalam without its third road (plan hE, the plan until the new export)
Three trains of hD stood on road 3, each to be overtaken (16159N, 16865, 40417). With the road shut in the model all 915 have a path; overtakes 618 (were 622); 12637 goes 13 min farther from its published time (10 to 23), 12693 4, 16159N 3; waits 75.5 h, 0.1 for nothing. The game accepts it (915 services).

### On the final track (plan hF; map 2911040b, signature 2eafa2ff)
All 915 services, accepted by the game. Against hE: 618 overtakes as before, 75.4 h of waits, 0.1 for nothing, 141 trains at once in the plan. 913 trains came over as they were. 56717 (Dindigul - Madurai) leaves at 08:10, was 07:42, and is 7 min from its published time;
the made-up special 06109R leaves at 08:49, was 09:29. The Vande Bharat 20666 runs 6 s longer to Trichy and leaves there so much later (`kept.mjs` passes up to a minute on to the next longer stop). No real train farther from its published time by more than a minute.

| Trial round Chennai, `emu_chn`, the rule in force | Trains | Finished | Longest wait | Waits with the rule in it | Longest of them | Wide trains past such a place |
|---|---:|---:|---:|---:|---:|---:|
| 04:30 - 11:00 | 103 | 103 | 13.5 (a rake in the shed at the start) | 7 | 100 s | 469 |
| 08:30 - 14:00 | 86 | 86 | 14.9 | 6 | 120 s | 436 |
| 11:45 - 14:45 | 33 | 33 | 15.0 | 5 | 120 s | 140 |
| 16:00 - 22:00 | 107 | 107 | 14.6 (a rake in the shed) | 6 | 120 s | 516 |

No unsafe event, no route taken back, and never two trains side by side or two routes at once where the list forbids it (looked for every 10 s from the trains' own places). Every rake that turns at Tambaram 10/11 or Beach leaves again within 0.5 min of its time. Later away: 40084 from Tambaram 1 (1.4 min), 40415 and 40417 from Egmore (3.3 and 3.6), 40552 from Chengalpattu (3.9), 40202 from Guduvancheri (5.0). The Humsafar's rake is put away on Egmore's road 4. No rake to a far yard; at midday 13 EMUs come home to Tambaram for 9 shed roads, and the platforms take the rest.
In the first and the last trial one ended rake stands where nobody needs the road (40021 on Tambaram 11, 66055 on Villupuram 7).
**A case for the rule, not for the plan:** 40804 (Tirumalpur - Beach) stands 15 min at Guduvancheri, 12:50 to 13:05, for the Vande Bharat V006, though it would be at Tambaram at 13:07 and off to the suburban pair at 13:10.6, the Vande Bharat at 13:15.

**The seven days** are ready, not run: `python tools/whole_map/disturbed_days.py accept <pack> <out> --jobs=4`. `railway-2eafa2ff.json` names the switch the game needs.

### The first try of the seven days, and plan hG (the plan now)
All four days begun on hF jammed at Beach: from 11:07 the express 22632, in by Beach's portal, waited for road 2, where 40802's rake stood from 09:29 for 40903 at 18:25. The planner had booked it over road 1; the portal's track leads to road 2 only. The windows had cut 40802 from its next train, so they could not show it.
- `export_plan_model.gd` writes for each portal the roads its track leads to (`reach`), the planner keeps to them (`door`). Only Beach has roads that a portal does not reach; three trains were wrong: 22632, 12652, 16358T.
- 40802's rake runs on through the portal to stand beyond Beach and comes back for 40903 (assumed, as for 40904).
- hG: 915 services, accepted, 617 overtakes. Farther from their published time: 12652 7 min, 12634 6, 16159N 2, 22632 2, 56112 1. Local 56717 (a pattern, no published time) leaves Dindigul at 08:35, when it has a rake; 08:10 above was wrong.
- `standing.py` asks the plan alone: 172 rakes stand between two trains, 11 of them over an hour, and no train is booked on such a road or has no other way. On hF it finds the three trains.
- **Chennai for the whole day** (03:30 to midnight, 302 trains, 166 rakes with their next trains): all at their ends, no unsafe event, longest wait 15.7 min. The rule for wide trains had a part in 21 waits, the longest 2.5 min; no route taken back, nothing forbidden in 1,427 passages.

### The test days on hG (30 December, the first two; the rest is still to come)
| Day | Trains at their ends | Unsafe events, stand-stills | Longest wait | Over their limit | Overtakes made | Most at once |
|---|---:|---:|---|---|---:|---:|
| usual2: 12 trains 6 to 20 min late | 915 | 0 | 22.5 min, Kollam Junction | none | 599 | 148 |
| knot: three trains held to meet at close places on single line | 915 | 0 | 21.8 min, Madurai East | 22503 (31.8 min) and 16649 (40.6), both held 25 min on purpose | 593 | 148 |

Both runs say `ok=false`: the empty rakes of the MEMUs 66055 and 56112 stand near Villupuram, on VM_P8 and MYP_P5, since no yard within 100 km that the track leads to takes them. **Such a day can be neither recorded nor
installed:** the recorder, `install_overtake_day.mjs` and the build gate all ask for every train finished, and a train is finished only when its rake is in a yard or off the map. So it is mended in the plan (next section).

**calm** on hG: 915 at their ends, no unsafe event, longest wait 21.8 min (56716), nobody over his limit, the same two rakes left. **evening** on hG jammed at 03:16 (869 of 915): at about 02:09 the game sent the rake of 56112 from
Villupuram 5 to stand aside on Mundiyampakkam 6; road 5 was held by the rake of 66055, so the rule took road 6, where the dispatcher lets no train end; it was held at the home signal and stood on the
running line, with 12638, 12634 and 12662 behind it. Mended by `map` in ec57e328 (next/chn-map), not in the test days on hG and in the first ones on hH.

### The plan hH (30 December): two rakes at Villupuram, and 56716 at Madurai
917 services: hG and two empty runs. No existing train starts or ends more than 6 min elsewhere, none is more than 1 min farther from its published time.
- **66055 and 56112 end at Villupuram.** In reality their rakes stay the night and leave as 66056 and 56111 at about 05:00, but the game's day has no second morning, and no MEMU is published out of Villupuram after
  20:41. Chengalpattu's yard road opens only towards Tambaram, so a train from Villupuram cannot get into it; the nearest yard that takes them is Tambaram, 160 km. So each rake runs empty 8 km to Valavanur and on to Puducherry (portal
  `@VRA`), at 20:53 and 22:56, with the lowest priority. **Assumed:** Puducherry has a MEMU shuttle with Villupuram, but no source says that these rakes go there.
- **56716 waited 22 min at Madurai East** although its platform, Madurai 2, was empty: the game lets a train from there end only on Madurai 5, and 20636 and then 12638 stood there. The planner counts such roads as second best only.
  Now 56716 has platform 5, 20636 platform 3 and 12638 platform 4 (22:17 instead of 22:22). 22605 at Tirunelveli had the same fault and has platform 2.
- **`rakes_end.py <model> <pack> <plan>`** asks this of every plan before a day is run: has each rake without a next train a yard within 100 km that the track leads to, that takes its kind and length and has a free road, also 15 min
  early or late; and does it end on a road the game lets it end on. On hG it finds both rakes, 56716 and 22605; on hH nothing at fault in 519 rakes. Eight more trains are booked on a road the game changes by itself; it had one free each time. Tests: `test_rakes_end.py`.
- The day report (`trial_board.py`) has a line of its own for rakes left on a road, with `ok=false`, and such a day counts as one with a fault.

### How near to the published times
Laid down with nobody else on the line, a real train is 31 min from its published time somewhere on the way (middle of 333): the published times hold more reserve than ours. The rest is the plan's doing (`alone50.mjs`, scratch):

| Real trains (not the locals) | First Friday plan (fr11) | Now (hD), the same trains |
|---|---:|---:|
| more than 15 min farther than alone | 91 | 31 |
| more than 30 min farther | 29 | 6 |
| middle of the journey more than 30 min off | 45 | 9 |
| overtakes in the day | 447 | 622 |

With the 27 restored and the added ones there are 423 real trains: 34 and 7.

What did it: `realFar`, a price for each minute beyond 10 (0 by default, so that the 733-train day stays as it is); real trains are no longer sent into empty hours; the made-up trains are laid down after the real ones; `nearer.mjs` for the last ones.

## 6. Open
See the list for the next version in `docs/whole-map/planner.md`: order at Eraniel and Walayar, M045 at Kozhikode, Vande Bharat expected too early (with 40804 at Guduvancheri, 15 min, 12:50, section 5), last roads the rule refuses.
