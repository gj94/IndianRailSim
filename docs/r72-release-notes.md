# R72 release notes (30 November 2026)

R71 plus **the reworked passenger stock from gj94/Amrit-Bharat**: 18 vehicles, 16 new train
families, on 118 of the day's 218 services.

## New trains

From revision `6d8c599` ("Rework all passenger stock from drawings and photographs; add
full interiors"). Full list and lengths: `docs/passenger-stock.md`.

- **Named rakes:** Tejas (WAP-5, 12 chair cars), Humsafar (WAP-4, 16 AC three-tier and a
  pantry), Garib Rath (WAP-4), Antyodaya (WDP-4D, general coaches) and a Double Decker
  (WDP-4B). Each runs between power cars.
- **Units:** three-phase MEMU (8 cars), DEMU (6 cars) and a suburban EMU (12 cars).
- **Other locomotives on the existing rakes:** WAP-4, WAP-5, WDP-4, WDP-4B and WDP-4D on
  the LHB rake; WDM-3A and WDM-3D on the ICF rake; and an LHB rake with a **Vistadome** in
  place of its last coach.
- All of them: cab view, walkable interiors and gangways, seats, boarding passengers,
  doors on the platform side, coach directory, engine and interior sound families.

## In the day

- **76 LHB and ICF trains change locomotive** (27 behind WDM-3A, 13 WDM-3D, 9 WAP-5,
  7 WAP-4, 7 WDP-4, 5 WDP-4B, 2 WDP-4D, 6 with the Vistadome). K1 stays WAP-7 + ICF.
- **18 expresses are named rakes:** 4 Tejas, 5 Humsafar, 4 Garib Rath, 3 Antyodaya and
  2 Double Decker, named so in the journey browser.
- **All 24 Kottayam-line stopping trains are units:** 18 MEMU, 6 DEMU.
- **Every train keeps its R71 times to the minute** (all 218, stop markers included).
- **In the timetable a new train runs to the performance of the rake it is booked as.**
  Another locomotive is identical to the WAP-7 it replaces anyway. A Tejas or Humsafar runs
  as the 22-coach LHB express its path was timed for, and a Kottayam MEMU as the stopping
  rake it replaces. In a solo drive (F9) each has its own performance.
- **Why:** the first R72 day let the named rakes and units run faster. Its full-day check
  stalled at Aroor at midday, on the coast single line, so the day was pinned back to the
  running behaviour R71 is proven on.

## Dispatcher: a standstill fixed

Pinning the day was not enough. Two more full-day runs stopped for good at single-line
stations (Turavur in the delayed day, Cherthala in the normal one), each time the same way:

- a train stands in the station and can only leave by the single line to the south;
- a train is already on that line coming towards it;
- another train is on the line from the north;
- both approaching trains are held outside to keep the last free road for each other.

Nothing could ever move. The dispatcher now receives the train whose arrival frees the
standing one (`_frees_a_standing_train` in `sim/dispatch_planner.gd`, with
`tests/test_standing_train_release.gd`). R71 has the same weakness: its two audited days
never met the situation, but a player's driving could. R72 carries the fix.
- **The suburban EMU is not timetabled** (3.8 m wide, built for Mumbai clearances). Drive it
  from F9 or the Service Designer.

Full-day check, both runs with zero safety events:

| Run | Completed | Longest wait | Real overtakes |
|---|---:|---:|---:|
| Normal day | 218 of 218 | 22 min (L078, M064) | 239 at 45 places (268 booked, 206 of those seen) |
| K1 delayed 10 min at 07:30 | 218 of 218 | 32 min | |

Three earlier attempts failed their full-day runs; see the two sections below.

## Journey browser

- Stock filter groups: ICF rakes, LHB rakes (whichever locomotive), Vande Bharat 8 and 16,
  Amrit Bharat, **named rakes**, **MEMU, DEMU and EMU**, **diesel-hauled**.
- Search finds trains by family or locomotive: "tejas", "wdp-4d", "vistadome", "demu", "diesel".

## Known limits

- **Timetabled MEMUs and named rakes accelerate like the heavier trains they replace** (see
  above). Their own, livelier performance is in F9 solo drives only.
- **Units are driving cars only:** each unit is two cars; there is no walking between units.
- **Double decker:** the walkable deck is the lower saloon. The stairs need crouching; the
  upper deck is not walkable.
- **Seats per coach** follow the models' seat markers (14–18 in a unit car), not real capacity.
- **Diesel locomotives use the electric locomotive sound.**
- Draw cost of a whole new rake in view is 830–1750 draw calls, more per vehicle than the
  LHB coaches. Report the frame rate with several of them in a station.

## Saves

The railway itself is unchanged from R71. Loading an R71 save in R72 is untested.

## What to test

1. **F9 → solo fleet:** drive a Tejas and a WDP-4D + LHB; check the cab eye position, and
   press R on the MEMU to change ends.
2. **Journey browser → "named rakes":** ride S013 (Humsafar, about 08:25 from the north) or
   M053 (Tejas, 12:04 from Ernakulam). Walk the train with V; look at the pantry car.
3. **Double decker** (M050, 05:25 from Thiruvananthapuram): sit downstairs, then walk to the
   end vestibule (crouch on the stairs).
4. **Vistadome** (M009, about 14:30 from the north, or S009 at 01:20): walk to the last coach and look back along the line.
5. **Kottayam line MEMU** (L083, 06:10 from Ernakulam): board at a platform and ride to Kottayam.
6. **Report:** liveries and weathering, anything clipping at platforms, doors that open on
   the wrong side, and frame rate at Ernakulam with the new stock present.
