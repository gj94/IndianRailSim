# R50: Coastal Overtakes

A new optional timetable, **Predictive V2 · Coastal Overtakes**, built around passing. It runs only on the predictive (V2) dispatcher. The other five timetables are unchanged.

- 144 trains: 8 Vande Bharat, 26 superfast, 56 mail/express and 54 locals/MEMUs.
- Every Vande Bharat is a 16-car rake that runs the whole line, entering beyond Ernakulam and leaving beyond Nagercoil, or the reverse.
- The Kottayam line is not on the map. Trains via Kottayam start or end at Kayamkulam and share the double line to Thiruvananthapuram.
- Slower trains have booked waits in platform loops where a faster train is planned to pass them. On the single lines, expresses get short crossing halts.

Measured AI runs, on a normal day and with K1 ten minutes late:

| | Coastal Overtakes |
|---|---|
| Trains finished | 144 of 144 |
| Safety events | 0 |
| Overtakes | 128 at 22 stations |
| Longest wait | 32 min |
| Longest Vande Bharat wait | 17 min |

The busiest passing stations are Kadakavur, Thiruvananthapuram North, Kazhakuttam, Kollam and Varkala. These are AI outcomes, not guarantees for manual driving.

The day adds about 1.1 GB to the download.

## Try it

1. Start R50 and pick Coastal Overtakes on Home.
2. Ride a local between Kollam and Thiruvananthapuram. Watch it wait in a loop while an express or Vande Bharat passes.
3. Drive a Vande Bharat end to end and check it is rarely held.
4. Open the dispatcher view on the Ernakulam–Ambalappuzha single line and check trains cross in turn.

Start a new journey to use the new timetable. Existing saves keep their own railway and timetable. Full ZIP downloads and incremental Update & Play v4 are supported.
