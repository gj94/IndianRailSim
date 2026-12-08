# R118 — the day booked from the trains' physics, two dispatcher rules (8 December 2026, local)

The map, trains, sounds and visuals are R117's. Kerala Round the Clock still has 448 services, but it is a new
day: the other PC's physics timetable and two dispatcher rules, made and shipped together. Saves from
R114-R117 load, and carry on with the day they were saved in.

## The timetable
- **Booked times come from each train's own running.** Every run between stations is booked from the technical
  minimum of the train that works it, plus an allowance, in place of a share of line speed. Trains keep their
  booking far more often: 40-43 % of services end within 5 minutes of it (31 % on R117's day), and no run is
  booked faster than its train can make it.
- **Some departures move.** 108 of the 448 services leave at other times than in R117, 24 of them by a quarter
  of an hour or more (L191 leaves at 16:30, not 16:05; L033 at 12:19, not 11:55). The service browser shows
  the new times.
- **Booked journey times change** for nearly every service: 212 are booked longer and 195 shorter, 3 minutes
  longer on average. K1 still leaves Ernakulam Jn at 06:50 and is now booked 8 h 30 min to Nagercoil
  (7 h 59 min before).
- More overtakes happen where they are booked: 544 on the normal day (509 before).

## The dispatcher
- **A local stands for a train behind it only as long as that train would otherwise lose** before the next
  place it could pass (`overtake_loss`). The long evening stands at Angamaly and Chalakudi and those at
  Kadakavur and Kazhakuttam are gone.
- **A planned crossing on the coast single line is given up** once it has held a train outside it for more
  than 10 minutes, unless its incoming train is already on its approach (`crossing_outsider_wait`).

## Waits (one full day each, made on the main PC with checkpoints)
| | R117's day | R118 |
|---|---|---|
| Normal day: longest wait; calls over 10 / 20 / 30 min | 26.2 min; 89 / 6 / 0 | 29.7 min; 58 / 3 / 0 |
| Delayed day (K1 held 10 min): the same | 35.8 min; 79 / 9 / 2 | 27.6 min; 48 / 4 / 0 |

All 448 services finish on both days with no safety events. The normal day's longest single wait is 3.5
minutes longer than before (M101 at Mayyanad, late at night); everything else is as good or better.
