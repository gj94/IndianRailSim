# R71 release notes (30 November 2026)

R70 plus **a second line: Ernakulam–Kottayam–Kayamkulam**, and the operating day
re-authored across both lines.

## The Kottayam line

- **112.8 km, 17 new stations, double line**, from the same map data as the coast:
  Tripunithura, Chottanikkara Road, Mulanturutti, Kanjiramittam, Piravom Road, Vaikom Road,
  Kaduturutti, Kuruppanthara, Ettumanur, Kumaranallur, **Kottayam** (6 platforms),
  Chingavanam, Changanassery, Tiruvalla, Chengannur, Cheriyanad and Mavelikara.
- **It leaves Ernakulam Junction from the north end**, curving east, and joins Kayamkulam
  at its north end. The research notes said the south end of Ernakulam; the mapped track
  says north, and the game follows the map. A train between the coast line and the Kottayam
  line reverses at Ernakulam.
- **Scenery:** terrain, 1,780 map tiles of buildings, roads and water, 37 bridges, overhead
  wires, kilometre posts and mast plates counting from Ernakulam. The laterite cutting south
  of Kottayam is open (the old tunnels are not built).
- **Speeds:** 130 km/h line. Curves post their own limits; the slowest is 65 km/h at Kottayam,
  and 70 km/h on the curve out of Ernakulam.
- **Stations** use the standard platforms, shelters and nameboards. There are no station
  buildings on this line yet.

## The day: Kerala Overtakes 218

- **218 services, 65 via Kottayam** (R70: 190, none on the line).
- Expresses and superfasts "via Kottayam" used to appear at Kayamkulam. They now start or end
  at Ernakulam and run the whole line (one early southbound train still joins at Kayamkulam).
- **New:** four Amrit Bharat Expresses Ernakulam–Kottayam–Kayamkulam (M067–M070), and
  all-stations MEMUs Ernakulam–Kottayam, Kottayam–Kollam and Ernakulam–Kayamkulam via Kottayam.
- **Every coast train keeps its R70 times to the minute.** K1 still leaves Ernakulam at 06:00.
  The Kottayam legs are attached to the unchanged Kayamkulam times.
- Earlier train numbers are unchanged; new ones are added at the end of each series.

Full-day check, both runs with zero safety events:

| Run | Completed | Longest wait | Real overtakes |
|---|---:|---:|---:|
| Normal day | 218 of 218 | 23 min (M059) | 235 at 44 places (268 booked, 204 of those seen) |
| K1 delayed 10 min at 07:30 | 218 of 218 | 21 min | |

Two earlier attempts at this day failed their delayed run with a 45-minute stall at
Ernakulam. The cause was a stabling fan removed to make room for the junction; it is back,
set out beyond the curve.

## Dispatcher

- Distances between a train and a station, a call or another train are now measured through
  the junction that joins their lines (`sim/line_frames.gd`). Before, the dispatcher assumed
  one line with one distance axis.
- Both junctions are single-lead, outside the station crossovers, so every platform at
  Ernakulam and Kayamkulam reaches the Kottayam line.
- **Normal day:** all 65 trains using the line completed. They arrived a median 6 minutes
  late (worst 40); the other 153 trains a median 9 (worst 59).
- **Waiting on the line:** the longest wait of a train using it was 14 minutes (median 2).
- **At the junctions:** of 112 moves onto the line, half got their route within 2 seconds
  and 90% within 3 minutes. The longest, 17 minutes, was a train held at Ernakulam for an
  overtake. Four trains waited at a home signal coming off the line, at most 166 seconds.

## Simulation cost as the map grows

`tools/benchmark_map_growth.gd` restores the day at four clock times and times one
simulated minute of ordinary serial simulation (i9-13980HX, one 1/60 s step).

| | Coast alone (R70) | Two lines (R71) | Change |
|---|---:|---:|---:|
| Stations | 56 | 73 | +30% |
| Track | 699 km | 944 km | +35% |
| Signals | 734 | 1,004 | +37% |
| Build the railway | 1.5 s | 2.1 s | +45% |

| Clock | Trains | Mean step | 99th percentile |
|---|---:|---:|---:|
| 03:00 | 11 → 13 | 1.9 → 2.4 ms | 5.8 → 7.0 ms |
| 08:00 | 30 → 40 | 3.3 → 4.6 ms | 15.7 → 18.9 ms |
| 13:00 | 34 → 42 | 2.6 → 5.5 ms | 11.3 → 30.7 ms |
| 18:00 | 28 → 40 | 2.1 → 5.1 ms | 8.5 → 29.3 ms |

- **Still well inside a frame on average:** 5.5 ms of a 16.7 ms frame at the busiest hour.
- **The spikes grew more than the mean:** one step in a hundred now takes about 30 ms at
  midday (was 11). That is the dispatcher's planning pass, and it is what a player would
  feel as an occasional hitch.
- **Caveat:** the two-line figures were taken while five other full-day simulations were
  running on the same machine, the coast figures with fewer. Part of the increase is that.
- **What grows with the map rather than with trains:** two bookkeeping passes run over
  every signalled route each step whatever the traffic (`reservation_index` about 1.0 ms,
  `route_release` about 0.3 ms, together a quarter of the step). On the coast alone they
  cost 0.5 ms at 03:00; with the second line 0.9 ms.
- **Looking ahead to Kozhikode** (about 1,465 signals, +46%): those two passes would reach
  about 2 ms a step and the mean about 7–8 ms with 55 trains. Making them incremental
  (update only the routes that changed) is the first optimisation to do; it was left
  alone for R71 because it touches the interlocking.

## Screens

- **Dispatcher map:** the Kottayam line is its own strip after Nagercoil, labelled with
  kilometres from Ernakulam. The two junctions are not drawn joined yet.
- **Service Designer:** a service via Kottayam that starts or ends at Ernakulam gets that one
  stop reversed automatically.

## Not compatible with R70

The railway changed, so **R70 saves and exported service files do not load in R71**.

## Not in R71

- Station buildings on the Kottayam line; level-crossing gates.
- The C Cabin chord (trains from the north via Kottayam without entering Ernakulam Junction).
- Kottayam-line Vande Bharats.

## What to test

1. **Ride or drive the line.** In the journey browser search "via Kottayam" or "Amrit
   Bharat". M067 (about 06:55 from Ernakulam) is an Amrit Bharat; L083 is the first
   Ernakulam–Kottayam MEMU.
2. **Leave Ernakulam northwards** and watch the junction: the train takes the crossovers, the
   lead and then the curve east.
3. **Kottayam:** six platforms, the cutting to the south, and trains passing each other.
4. **Arrive at Kayamkulam** from the Kottayam side and carry on south with the coast traffic.
5. **Dispatcher (D):** pan right past Nagercoil to find the Kottayam line strip.
6. **Report:** frame rate on the new line against the coast, anything floating, sunk or
   clipping near the two junctions, and any train that waits a long time at a junction.
