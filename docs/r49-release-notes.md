# R49: Lively dispatching

The dispatcher now ranks trains by category: Vande Bharat first, then superfast, mail/express, passenger locals and empty stock.
Slower trains are sidelined into a loop when a faster train would catch them before the next loop. A Vande Bharat gets the single line ahead of opposing slower trains where the waiting station has a spare road.
Each category has a limit on how long it can be held for higher-ranked trains. After that limit, the held train goes ahead.
Long waits for passenger trains are deliberate, as on Indian Railways.

All five timetables were re-run on this dispatcher with every train finishing and no safety events:

| Timetable | Services | Longest wait |
|---|---|---|
| Classic Standard 100 | 100 | 28 min |
| Classic Intensive 140 | 140 | 43 min |
| Predictive V2 Standard 100 | 100 | 30 min |
| Predictive V2 Intensive 140 | 140 | 28 min |
| Predictive V2 Coastal Network 179 (long waits) | 179 | 76 min |

The Network 179 day had 101 full-formation overtakes at 24 locations, both on a normal day and on a day with a ten-minute K1 delay. Its longest waits are mostly on the single-line chain between Neyyattinkara, Parassala and Kuzhithurai. These are measured AI outcomes, not guarantees for manual driving.

AI trains also take fewer decisions per second: the dispatcher plans once a second and drivers decide five times a second away from stops. That should give smoother frame rates on busy days. No new universal frame-rate claim is made.

## Try it

1. Start R49 and pick Coastal Network 179 on Home. Ride a local south of Thiruvananthapuram and watch for it being sidelined while an express or Vande Bharat passes.
2. Open the dispatcher view on a single line and check that a Vande Bharat gets through first, while other trains cross in turn.
3. Try Standard or Intensive and check passes look sensible and no train waits forever.
4. Save, return to Home and load. The journey should come back paused, as before.

Start a new journey to use the new timetables. Existing saves keep their own railway and timetable. Full ZIP downloads and incremental Update & Play v4 are supported.
