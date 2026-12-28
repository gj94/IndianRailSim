# The trains of the whole-map day

`tools/timetables/whole_map/catalogue.json`: 597 trains, each one way, for the planner to time.
The form is the one in the shared rules; nothing was added to a row.

| file (tools/timetables/whole_map) | what |
|---|---|
| `trains.txt` | the expresses, a pair a line: edit this |
| `locals.txt` | the stopping trains, one a line: edit this |
| `halts.txt` | the halts read for 86 real trains |
| `make_catalogue.py` | makes `catalogue.json` (a second); our own stopping trains stand in its `OWN` list |
| `check_catalogue.py` | checks it and prints the tables below (a second); `--legs` lists slack and tight stretches |
| `railway.py` | stations, single track, portals and running times, read from the game's data |

## What is in it
- 24 Vande Bharat, 152 superfast, 154 mail and express, 267 stopping trains.
- 145 `must`, 360 `want`, 92 `spare`: 505 trains without the spare ones.
- **Published 358, pattern 73, invented 166.**
  - published: a real train at the times read for it;
  - pattern: a real train moved (another uses its path on other days), joined to another or run on to a depot;
  - invented: no such train. 154 stopping trains and 12 Vande Bharats (6 pairs).
- All real daily trains found for the lines are there, except those under "Left out". Of the trains of some days a
  week many are: the day is fuller than any one real day (last but one column of the table).

## Sources, read 26 December 2026
- etrain.info, the lists `trains/<from>-to-<to>`, mostly both ways, for: Alappuzha, Ernakulam (Jn and Town), Kottayam, Kollam,
  Kayamkulam, Thiruvananthapuram, Nagercoil, Thrissur, Guruvayur, Shoranur, Nilambur, Kozhikode, Palakkad, Coimbatore,
  Pollachi, Palani, Dindigul, Karur, Tiruchchirappalli, Madurai, Virudhunagar, Manamadurai, Tuticorin, Tirunelveli,
  Tiruchendur and Tenkasi, each with its neighbours.
- etrain.info, `train/<name>-<number>/schedule`: the halts of the 86 trains in `halts.txt`.
- erail.in, Madurai to Tirunelveli: a second look at one stretch.
- indiarailinfo.com refused automated reading and was left alone.

How far to trust it:
- 1,404 times of the published rows were compared by script with the pages read. All were found (two of 66325 stand in
  its own timetable page, not in the lists).
- 509 times in all rows were **not** read: `sources.worked_out` names them by train and station. Most are a departure put a
  usual stand after the arrival that was read. A few are later than the real one because the game's line is slower.
- Times at portals are always worked out from the nearest station.
- Halts were read one way; the return is taken to call at the same places. Trains not in `halts.txt` call as their class does.
- The pages are a third party's copy of the railway's timetable, not the railway's own.

## Decisions
- **Several real trains share one path on different days.** One keeps its published time, the others are moved 10 to 60
  minutes ("pattern"), or are `spare`.
- **Real lengths.** The Guruvayur, Ananthapuri, Punalur and Tiruchchirappalli trains run through between Kerala and line A;
  the present day ended or lost them at Nagercoil. The Amritha runs by Palani to Rameswaram.
- **Vande Bharats**: 6 real pairs, 6 invented in their manner (Madurai - Mangaluru, Tirunelveli - Kannur, Thiruvananthapuram -
  Bengaluru, Thiruvananthapuram - Coimbatore, Mangaluru - Chennai, Coimbatore - Nagercoil).
- **Very long stopping trains**: Kozhikode - Nagercoil, Coimbatore - Kollam by night, Shoranur - Kollam, Coimbatore - Palakkad -
  Palani - Madurai - Tiruchendur, Tuticorin - Tiruchchirappalli, Thiruvananthapuram - Madurai, Nagercoil - Tiruchchirappalli.
- **No depot at Palakkad, Pollachi, Dindigul, Palakkad Town.** Real stopping trains that end there were joined up or run on
  (56113, 66623, 66605, 66606, 66609, 66610, 56717, 56718). Three rakes still stand overnight at Palakkad and four at Kottayam.
- **Every place sends out as many rakes of each stock as it takes in.** `pair` is the return working, or the rake's next one.
- Kept ids, in `sources.keep_ids`: K1 = `K1`, V001 = `20634`, M012 = `22504`, M014 = `12257`.

## For the planner
- **Do not hold a train to every published time.** Real timetables carry far more slack than the owner's rules allow (16729
  takes 171 minutes from Tirunelveli to Nagercoil, the game about 60). Keep the time near the middle of the journey and let the ends
  move, further than `move` says if needed. `check_catalogue.py --legs` lists the stretches.
- 12601/2, 12685/6 and 18190 call at Podanur, not Coimbatore. In the game they pass through Coimbatore Junction.
- Halts at the gate stations of the stubs (PCO, TYT, MES, PYM, KUTR) are only given where the real train has them. The
  candidate gave every express one because of a dispatcher fault; if that fault is still there, add them.
- "all" means every station with a platform in use; Tirunettur (TNU) has none.
- Take from the `spare` rows last on the two coast single lines.

## What the single lines can carry
The checker takes each section between two crossing places, the running time of every train over it and 3 minutes for the
crossing. A usual planning limit for mixed traffic on a single line is about 60% of the day (a rule of thumb, not measured here).
- **Ernakulam - Ambalappuzha**: the tightest section is Kumbalam - Turavur, about 14 minutes. 60% is 50 trains. The list has 47
  without spares (57%) and 63 with them (75%); today's day runs 66. Expresses by Alappuzha are 14 each way, 17 today.
- **Thiruvananthapuram - Nagercoil**: Eraniel - Kuzhiturai is tightest. 60% is 51 trains; the list has 58 without spares (66%) and 66
  with them (76%); today's day runs 78.
- **Palakkad/Podanur - Pollachi - Dindigul**: 18 to 20 trains, 26% of the day at most, about twice the real number. The evening is the full part.
- **Nilambur**: the real 16 trains take 48%. It has no room for more than two or three.
- Guruvayur, Karur, Rameswaram, Tiruchendur, Tenkasi: under a third of the day.
The last figure of each line ("meets") counts opposing trains that would be in one section together at the listed times: each needs
a shift of some minutes or a wait. That is the planner's work, and the list does not prove that it comes out.

## How many run at once
At the listed times 142, but those times are padded. With a tenth over the running time: 110 with every row, 97 without the
spare ones (aim: 135 at most). This is an estimate without waits for other trains.

## Left out, or cut short, because the map has no line there
- Kollam - Punalur - Sengottai: 16791/2, 16327/8, 16361/2, 16729/30 and 56705/6 start or end at Kollam.
- Virudhunagar - Sivakasi - Sengottai: 12661/2 and 16101/2 are spare rows that end at Madurai; 16847/8 and 20681/2 are out.
- Madurai - Bodinayakkanur: 20601/2 is a spare row that ends at Madurai.
- 56110 and 56114 (Pollachi - Coimbatore) are not rows of their own: Pollachi has no depot. The rakes of 56113 and 66623 go back to
  Coimbatore instead, at other hours. 56772 (Sengottai - Madurai) is out.
- 20683/4 (by Virudhunagar - Manamadurai) and 22629/30 (leaves by Karur and comes back by Coimbatore) are out.
Three more stub portals (Kollam east, Virudhunagar west, Madurai west) would give these trains their real ends.

## The tables
```
Trains a day over each corridor, both ways together (vb/sf/mail/local). * = single line
                                   this list              present day (458)      candidate (550)        real, average day      without spare
Kozhikode - Shoranur                134  10/46/57/21       133  10/36/66/21       133  10/36/66/21        60  3/20/32/5         108
Shoranur - Thrissur                 202  14/84/77/27       213  14/58/116/25      213  14/58/116/25       91  5/32/47/7         158
Thrissur - Ernakulam                218  14/84/82/38       231  14/58/118/41      231  14/58/118/41       97  5/32/52/8         170
Ernakulam - Kottayam                127  8/34/52/33        139  8/32/74/25        139  8/32/74/25         59  2/16/29/12        113
Kottayam - Kayamkulam               123  8/34/51/30        133  8/32/72/21        133  8/32/72/21         59  2/16/28/13        111
Ernakulam - Alappuzha *              63  4/26/20/13         66  4/12/26/24         66  4/12/26/24         35  2/9/17/7           47
Alappuzha - Ambalappuzha *           55  4/24/16/11         58  4/10/20/24         58  4/10/20/24         29  2/7/13/7           39
Kayamkulam - Kollam                 170  12/58/67/33       185  12/42/92/39       185  12/42/92/39        82  3/23/41/15        142
Kollam - Thiruvananthapuram         152  12/58/53/29       194  12/42/96/44       194  12/42/96/44        73  3/25/36/9         126
Thiruvananthapuram - Nagercoil *     66  4/14/19/29         78  4/2/42/30          78  4/2/42/30          30  0/7/12/11          58
Shoranur - Palakkad                 148  8/70/50/20        143  8/42/80/13        143  8/42/80/13         73  2/31/31/9         118
Palakkad - Coimbatore               142  8/70/42/22        136  8/42/78/8         136  8/42/78/8          69  2/31/27/9         114
Shoranur - Nilambur *                16  0/0/4/12           16  0/0/4/12           16  0/0/4/12           16  0/0/4/12           16
Thrissur - Guruvayur *               14  0/0/6/8            14  0/0/4/10           14  0/0/4/10           14  0/0/6/8            14
Nagercoil - Tirunelveli              80  8/26/26/20          0  0/0/0/0            37  6/6/19/6           30  2/14/12/2          68
Tirunelveli - Madurai               104  8/30/42/24          0  0/0/0/0            49  6/10/23/10         43  3/20/20/0          96
Madurai - Dindigul                  130  8/48/52/22          0  0/0/0/0            57  6/16/23/12         64  5/31/26/2         112
Palakkad - Pollachi *                16  0/2/8/6             0  0/0/0/0            10  0/2/2/6            10  0/2/5/3            14
Pollachi - Palani *                  20  0/2/14/4            0  0/0/0/0            10  0/2/4/4             9  0/2/7/0            18
Palani - Dindigul *                  20  0/2/14/4            0  0/0/0/0            10  0/2/4/4             9  0/2/7/0            18
Pollachi - Podanur *                 12  0/0/6/6             0  0/0/0/0             8  0/0/2/6             6  0/0/3/3            12

This list by the hour of passing
                                    0  1  2  3  4  5  6  7  8  9 10 11 12 13 14 15 16 17 18 19 20 21 22 23
Kozhikode - Shoranur                2  4  3  5  5  4  7  6  7  7  6  5  4  5  5  3  6  8  8  8  3  3 12  8
Shoranur - Thrissur                13 11  6  2  6  3  9  9 10  7 10  6 15  7  9 10  7 11  5  6 10  9 13  8
Thrissur - Ernakulam                9  7 10  5  2  8  7 10 11  9 13  9  4 12 12  8 11 12  8 12 10  9 10 10
Ernakulam - Kottayam                6  2  3  5  4  2  5  3  7  7  7  5  4  6  3 13  6  6  6  8  5  7  3  4
Kottayam - Kayamkulam               5  2  1  8  3  4  3  4  7  7  4  5  5  4  6 12  5  6  8 10  6  4  1  3
Ernakulam - Alappuzha *             1  2  1  2  2  2  0  6  4  1  2  4  6  2  6  0  4  2  4  3  3  2  2  2
Alappuzha - Ambalappuzha *          0  0  2  2  3  2  3  2  2  2  3  4  2  6  0  1  4  3  2  4  1  6  0  1
Kayamkulam - Kollam                 0  4  5  3  9  7  8  9  5  4  6 11  8  6 10  9 10 10 14  9  8  7  6  2
Kollam - Thiruvananthapuram         1  2  6  2  4  8  6  8  5  4  8  7  6 10  5  7  8 15 12  8  6  7  5  2
Thiruvananthapuram - Nagercoil *    1  0  0  2  0  4  2  3  1  4  5  4  4  3  4  3  4  4  3  7  3  2  0  3
Shoranur - Palakkad                11 11  6  4  3  5  4  7  6  6  5 10  5  8  4  2  9  2  9  5  4  8  5  9
Palakkad - Coimbatore              10  6 10  6  4  2  6  7  6  4  7  9  4  4  6  5  4  6  5  4  6  6  8  7
Shoranur - Nilambur *               0  0  0  0  2  0  1  1  1  1  1  1  0  0  1  0  1  1  1  1  1  1  1  0
Thrissur - Guruvayur *              0  1  0  1  0  1  1  1  1  1  0  1  0  1  0  0  0  0  1  0  1  1  0  2
Nagercoil - Tirunelveli             3  3  3  3  1  4  5  6  5  4  0  4  4  3  3  2  2  5  4  4  2  3  4  3
Tirunelveli - Madurai               3  8  4  3  5  3  3  6  3  9  4  6  2  2  3  3  6  5  4  5  4  3  6  4
Madurai - Dindigul                  8  9  8  5  3  2  6  5  6  3  5  7  4  4  5  4  6  6  5  4  6  8  4  7
Palakkad - Pollachi *               0  0  1  0  2  0  1  0  2  0  1  0  0  0  0  0  1  0  1  1  1  2  2  1
Pollachi - Palani *                 1  0  0  0  3  0  3  0  1  1  1  0  0  0  1  0  1  2  1  2  1  1  1  0
Palani - Dindigul *                 0  1  0  2  0  1  1  2  1  1  0  1  1  0  0  0  0  3  3  1  0  1  1  0
Pollachi - Podanur *                0  0  0  0  0  2  1  0  0  1  1  1  0  0  0  2  2  0  0  0  0  2  0  0

Trains running at once: most 142 at 19:15; by the hour 102 98 93 90 84 102 127 128 123 120 126 126 120 108 110 125 130 137 139 142 133 125 117 110
  with 10% of slack only, all: most 110; by the hour 79 72 71 61 62 72 94 101 101 96 98 93 88 83 83 98 106 110 109 99 95 93 87 82
  with 10% of slack only, without the spare ones: most 97; by the hour 64 59 58 53 55 68 89 92 91 81 79 73 70 66 71 81 89 97 96 85 79 79 74 67

Single track: the section with the most of the day taken on each stretch, trains by it, minutes taken
(running time + 3 minutes a train), share of the day, of its fullest three hours, and pairs of opposing
trains that would meet inside a section at the listed times (each needs a few minutes' shift or a wait)
  Ernakulam - Ambalappuzha         KUMM-TUVR: 63 trains, 1081 min, 75% of the day, 118% of three hours; room for 50 at 60% of the day; meets on the whole stretch 90
                                   without the spare ones: 47 trains, 57% of the day
  Thiruvananthapuram - Nagercoil   ERL-KZT: 66 trains, 1099 min, 76% of the day, 125% of three hours; room for 51 at 60% of the day; meets on the whole stretch 92
                                   without the spare ones: 58 trains, 66% of the day
  dindigul                         NBPB-NCJ: 58 trains, 518 min, 36% of the day, 62% of three hours; room for 96 at 60% of the day; meets on the whole stretch 10
                                   without the spare ones: 50 trains, 31% of the day
  guruvayur                        GUV-PNQ: 14 trains, 320 min, 22% of the day, 50% of three hours; room for 37 at 60% of the day; meets on the whole stretch 2
                                   without the spare ones: 14 trains, 22% of the day
  kottayam                         ERN-ERSD: 96 trains, 838 min, 58% of the day, 81% of three hours; room for 98 at 60% of the day; meets on the whole stretch 16
                                   without the spare ones: 84 trains, 50% of the day
  nilambur                         AAM-SRR: 16 trains, 700 min, 48% of the day, 87% of three hours; room for 19 at 60% of the day; meets on the whole stretch 11
                                   without the spare ones: 16 trains, 48% of the day
  palakkad                         SRR-SRRA: 52 trains, 409 min, 28% of the day, 42% of three hours; room for 109 at 60% of the day; meets on the whole stretch 3
                                   without the spare ones: 46 trains, 25% of the day
  podanur                          CNV-POY: 12 trains, 291 min, 20% of the day, 52% of three hours; room for 35 at 60% of the day; meets on the whole stretch 4
                                   without the spare ones: 12 trains, 20% of the day
  pollachi                         API-ODC: 20 trains, 384 min, 26% of the day, 74% of three hours; room for 44 at 60% of the day; meets on the whole stretch 15
                                   without the spare ones: 18 trains, 24% of the day
  tiruchendur                      PCO-TEN: 16 trains, 183 min, 12% of the day, 31% of three hours; room for 75 at 60% of the day; meets on the whole stretch 2
                                   without the spare ones: 16 trains, 12% of the day
```
