# R73 release notes (30 November 2026)

R72 plus **the main line north of Ernakulam: Ernakulam Town, Aluva, Thrissur, Shoranur
and Kozhikode**. The map now runs 470 km from Kozhikode to Nagercoil, with the Kottayam loop.

## The line

- **192 km, 34 new stations, double line**, from the same map data as the rest. Kozhikode is
  the new north end; trains enter and leave the map 4.7 km beyond it.
- **Big stations:** Thrissur (4 platforms), Shoranur Junction (7), Kozhikode (4), with
  Aluva, Angamali, Chalakudi, Mulankunnathukavu, Tirur and Tanur at 3 and Vallathol Nagar at 4.
- **It runs straight on from Ernakulam Junction's north end.** Ernakulam Town is 1.8 km up
  the line, between the stabling yards.
- **Terrain:** from 4.5 m at Ernakulam to 61 m near Mullurkara, steepest 1.25%. Station
  heights are within 3 m of the published ones.
- **Scenery:** 3,081 map tiles (about 97,000 buildings, 42,000 road pieces), seven bridges
  over 150 m including the Periyar at Aluva, the Bharathapuzha before Shoranur and the
  Chaliyar at Feroke.
- **Speeds:** 130 km/h line. 92 curves post their own limits: a run of 80 km/h curves
  between Thrissur and Shoranur, 75 km/h into Kozhikode.
- **Stabling** at Thrissur, Shoranur and Kozhikode, so trains can start and end there.

## The day: Kerala Overtakes 256

- **256 services** (R72: 218).
- **Every R72 train keeps its times at and south of Ernakulam.** The 52 trains that used to
  appear just north of Ernakulam now run the line: 30 through the Kozhikode portal, the
  rest starting or ending at Kozhikode, Shoranur or Thrissur as their names say.
- **38 new trains** on the line itself: MEMUs and DEMUs Kozhikode–Shoranur,
  Shoranur–Ernakulam and Thrissur–Ernakulam, and three intercity pairs
  Kozhikode–Ernakulam (Double Decker, LHB, Tejas).
- A Vande Bharat takes about 2 h 10 min from Kozhikode to Ernakulam.
- Trains due at Ernakulam just after midnight join the day at the furthest station they
  can leave after 00:10.

Full-day check: normal and K1 +10 min runs, 256 of 256 each, zero safety events. Longest waits 39 min (L072 at Thiruvizha, on the coast single line) and 25 min; 249 real overtakes at 46 places. Both runs matched the earlier trial runs at every ten-minute mark.

## Not built

- Shoranur's lines to Palakkad and Nilambur and the B-cabin chord; the Guruvayur branch;
  the Vallarpadam line; the chord from the Kottayam line to Ernakulam Town.
- Station buildings on the new line; level-crossing gates.

## Simulation cost

- **The longer map costs about 40% more per step.** One 1/60 s step with the machine
  otherwise quiet, before the change below: 2.3 ms at 03:00, 4.7–4.8 ms with 46–50 trains
  (R72: 1.7 and 3.4 ms). One step in a hundred takes 8–23 ms.
- **One map-wide pass is gone.** The index of which track each locked route claims was
  rebuilt every step (0.9–1.0 ms on this map, whatever the traffic). It is now kept until a
  route changes. On the two-line map that took the mean step from 1.7 to 1.2 ms at 03:00
  and from 3.4 to 2.9 ms at 08:00, with an identical world state; it has not yet been
  timed on this map with the machine quiet.
- **The occasional hitch is the dispatcher:** its planning pass runs once a second and
  takes 20–25 ms in one step. Rarer steps of 200 ms and more come from a terminating
  train's search for a stabling road. Fixes for both are prototyped on
  `perf/kozhikode-speed` and are not in R73.

## Benchmark: now measures the real day

`Benchmark.ps1` used to measure a separate 32-service scenario at two stations, plus a
five-train fixture. That is removed. It now runs inside the shipped day at 08:00, with the
dispatcher live:

- a minute in the cab of the fastest running train;
- Ernakulam Junction, Shoranur, Kozhikode and Kottayam, still and live;
- fast-forward at ×8 and ×16, with the rate actually achieved.

The summary's first lines say what each run really rendered (the October "4K" run was
3028×1703). Results are not comparable with earlier benchmark ZIPs.
It has passed a windowless validation run (all 18 views, 256 services, 50 trains running);
it has not yet been captured on screen, so the first real run is also its first full test.

## Not compatible with R72

The railway changed, so **R72 saves and exported service files do not load in R73**.

## What to test

1. **Ride north from Ernakulam:** M072 (Double Decker, 06:40 to Kozhikode) or L120 (MEMU to
   Shoranur). Watch Ernakulam Town, the Periyar bridge at Aluva and the climb after Thrissur.
2. **Shoranur:** seven platforms; watch a MEMU terminate and go to the stabling roads.
3. **Kozhikode:** arrive on a through train and watch it leave the map northwards.
4. **A whole run:** V001 from beyond Kozhikode to Nagercoil, about 5 hours.
5. **Dispatcher (D):** the route strip now starts at Kozhikode; Ernakulam is at 196 km.
6. **Report:** frame rate north of Ernakulam, floating or sunk roads and buildings near the
   track, anything odd where the line meets Ernakulam, and long waits at Ernakulam.
7. **Benchmark at 4K:** run `Benchmark.ps1 -Resolution 4K` with the game window left
   focused, and send back the ZIP. Check the first lines of SUMMARY.txt say
   `RESOLUTION OK ... 3840x2160`.
