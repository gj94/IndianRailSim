# R88 release notes (1 December 2026)

**This is the build to play.** R87 with a better dispatcher and much lighter saves. The
graphics are R87's. **The operating day is a new one:** the same timetable, but trains
are held and released differently, so times through the day differ from R87's. Saves
from R73 to R87 load and carry on under the new rules. R87 is kept beside it.

## The dispatcher (the other PC's work, Job C Stage 1)

Four changes to how the dispatcher decides, and its work spread over several steps
instead of landing on one:

- **A held train is let go when its overtaker is itself standing.** This is what you saw
  at Thiruvananthapuram North: a stopping train was held 13 minutes on the main line for
  an express that was sitting through a long booked call, so your Vande Bharat was sent
  round the 35 km/h loop. The stopping train now leaves on time and the main is free.
- **A stopping train is put on a platform loop** when a faster train that does not call
  there is due through before it leaves.
- **Both ends of a single line are not filled at once.** A train is not let onto a single
  line if it would take the last road at the far station while that station is waiting
  to send a train back the other way. This removes a 22-minute standstill between
  Cherthala and Vayalar on a disturbed day.
- **No overtake hold while the overtaker has no road to be received on.**

Measured over the whole day, all 256 services, no events:

| | Before | R88 |
|---|---|---|
| Longest wait, normal day | 30.8 min | 23.5 min |
| Longest wait, with K1 ten minutes late | 51.8 min | 33.0 min |
| Waits of 15 minutes or more (normal / disturbed) | 8 / 16 | 4 / 6 |
| Mean delay at destination (normal) | 10.0 min | 8.6 min |
| Dispatcher's worst moments (99th percentile of a step) | 12.4 to 13.4 ms | 7.5 to 8.0 ms |

("Before" is R85 with the spread cycle and the first rule, as the other PC measured it.)
The day was made again on this PC and equals the other PC's call for call: 8,238 call
times, largest difference 0 seconds.

**Known:** three express or Vande Bharat waits of 12 to 17 minutes remain at single-line
crossings with passenger trains (V004 and S012 at Ezhupunna for Aroor; V006 short of
Cherthala). And a non-stop train can still be sent through a loop when its main line was
occupied at the moment its route was prepared, about 5 km out.

## Saves no longer stall the game

Every save and autosave worked out a fingerprint of the entire track layout before
writing: 1.8 seconds, on the main thread, each time. The layout never changes during a
journey. It is now worked out once per journey, and taking the copy that a save writes
costs about 0.09 seconds instead of 1.85. This is very likely the stutter you noticed at
each autosave. It has been measured in a test harness on a real 08:00 state of the day,
not yet in the game itself.

A new journey started from the service browser still pays the 1.8 seconds once, at its
first save. A journey loaded from a save does not.

## Measured

From the R88 package on this PC at 4K, once:
- **The slot 5 ride,** one minute, loaded from the existing save (made on the old day; it
  loaded and ran with no events): median frame 22.0 ms (45 fps), slowest 1% of frames
  29.2 ms, 12 frames over 30 ms a minute, longest frame 54 ms (R87: 21.5 ms, 28.4 ms, 14,
  74 ms). Half a millisecond slower in the middle, within what the same ride has varied
  by today; the traffic round the train is also different now.
- **Stations:** Ernakulam 16.7 ms, Shoranur 19.4, Kozhikode 19.9, Kottayam 19.8, each
  equal to its paused view. The same as R87 to within 0.4 ms.
- **Fast-forward** asked for x16 reached x11.5 (R87 x12.7), but the frames while doing so
  are far steadier: a typical frame took 32 ms where R87's took 128. That is the
  dispatcher's work being spread out.
- One line in the ride's log is an error from the sound system (the output device went
  away during loading; the PC is muted and was being streamed). Nothing from the game.

## What to test

1. **Autosave and quick save.** Ride for ten minutes with autosave on, and press quick
   save a few times. Is the hitch gone, or much shorter? The first save of a brand-new
   journey may still pause once.
2. **Load an old save** from R87 or earlier. It should load and carry on.
3. **Thiruvananthapuram North, evening, on the Vande Bharat** (your slot 5 journey is a
   new day now, so start V008 from the service browser around 17:30). Does it keep the
   main line?
4. **Explore by time and the service browser:** times of trains through the day have
   changed. Anything that looks impossible (a train in two places, a departure before
   its booked time) is worth telling me.
5. **Long waits:** if you sit more than about 15 minutes at a signal or platform, note
   the train, place and time.
6. Everything listed for R87 (tunnels in the evening, the station fixes).
