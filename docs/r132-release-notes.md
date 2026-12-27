# R132 - chaos mode (27 December 2026, local)

Everything in R131 (`docs/r131-release-notes.md`), with the change below. The timetable is the same made day:
**saves from R131, R130, R129 and R128 load.**

## Chaos on your route
Chosen on the page "The weather for your journey", in the row under the weather: **Off, Light, Steady, Full**. Full is about one
trouble for every 1.5 hours you drive, Steady one for every 3, Light one for every 4.5. Where and when is drawn anew for each journey. Off
unless you choose it; the last choice is remembered. Drive, ride or start in the depot. A save keeps its chaos.

| What | On the track | What you do |
|---|---|---|
| Track work | a gang at work on one track, banners, lamps, a lookout with a flag | wait or go slowly past |
| Signal stuck at red | the maintainer on the ladder, his helper with a flag | stop; go on with leave |
| Rockfall | rocks and earth on the track, men clearing it | wait, then slowly over the place |
| Flood | brown water over the rails | slowly through |
| Fallen tree | a tree across the track, sawn up and carried off | wait |
| Cattle | a herd on the line with its herdsman | whistle (H, or B on the pad), stop short |
| Stuck points | a pointsman with the crank, a fitter | wait for him, or take another platform |

- Each is over within 30 minutes at most, two are at least an hour apart, and none comes in the first 10 or last 12 minutes.
- The dispatcher plans round it, as for the troubles of "Things that go wrong". What it costs you is not counted against you.
- Settings in the pause menu can end the chaos of the journey. The report at the end lists what came.

## Other changes
- The time to the next stop reads "waiting" or "held until 07:13" while the train is held, and never thousands of minutes.

## What was tried
- **Six whole journeys at Full**, each against the same journey without chaos: five passed, one failed by our own measure of growing delays. Nothing unsafe, no jam; your longest single wait 12.1 minutes.
- **Every kind to the end of the day:** every train came home. 200 small test railways with all seven kinds: none locked up.
- **In this package:** every kind started; a save with a tree on the line loaded with the tree and the promised time as they were; a save from R131 loaded.
- **Frames:** the same drive with chaos switched on is as even as R131 (16.1 against 16.0 ms on average, 6 frames over 25 ms in both).

## Known
- On Full a long journey ends 11 to 64 minutes late, and the train right behind yours up to an hour. In the morning peak three or four more trains lose 30 to 40 minutes. On average the others stay near the timetable.
- One of six whole journeys at Full failed one of our own measures (delays still growing in the second hour), because of one train at night.
- Rocks fall almost only on the down track; from the up track you see them beside you.
- Cattle at night in the rain are hard to make out from where the train stops; the card says what it is.
- The minutes to the next stop may read too high close to stuck points.
- Trains that crawl into a station (on the ordinary day too) are mended by the second PC; with chaos on, a stopgap helps them already.

## To playtest
1. **Choose it:** any service, "The weather for your journey", the row "Chaos on your route". Try **Steady** on a drive of about three hours.
2. **The sounds:** nobody has listened to them yet. Saw, tamper, hammer, cattle bell, water at the wheels; and three bangs under the first train after track work or a rockfall. Too loud, too soft, wrong?
3. **Cattle at night:** can you make them out from where you stop? Whistle with H, or B on the pad: do they go sooner?
4. **Flood:** slowly through it with the head out, then from outside.
5. **Stuck points:** another platform than booked, or a wait for the man with the crank. Is it clear what you are to do?
6. **Save and load** while something is wrong.
7. **Settings, End the chaos:** is the line free again after a while?
8. **Full in the morning peak** (S067, 05:50): is it still fun to end an hour late?
