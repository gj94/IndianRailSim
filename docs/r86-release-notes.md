# R86 release notes (1 December 2026)

**This is the build to play.** R85 with one change to the driving HUD: the card under
the toolbar is now a drawing of the line ahead. The simulation, the timetable and the
map are R85's exactly; R73 to R85 saves load. R85 is kept beside it.

## The line ahead

The card that said "Next stop", a station and a line of text now shows the stations
coming, top to bottom, with your train as the blue dot at the top.

- **A numbered badge on the line is the road you take** through that station. **The thin
  strokes beside it are the station's other platform roads**, as you see them from the
  cab: a stroke left of the badge is a road on your left. One glance says which platform
  and how many there are.
- **Yellow badge:** you stop there. **Mint outline:** you run through.
- **Broken outline:** the dispatcher has not set your route that far. For a stop it is
  your booked road; for a station you run through it is the road expected, and it can
  change. The line turns from solid to dashed at the same place.
- **The next stop** is on the station's yellow nameboard, with the distance and the
  minutes to arrival.
- **Lateness is a colour.** The minutes, and the line from your train down to the next
  stop, are green on time or early, amber from one to five minutes late, red beyond.
  A small figure says by how much ("+4", "−2"). A red dot beside it means you are
  waiting on a signal or held by the dispatcher, so the time is not a promise.
- **At a platform:** the station's nameboard, one word (Boarding, Doors closing, Departs,
  Ready, Held) and a countdown.
- No more than two stations you run through are listed before the next stop; the rest
  are counted ("12 more"). The stop after next closes the list.
- Long names shorten the way the station boards do (Tvm, Jn) before they are ever cut.

The clock, the day and the fast-forward chip are at the foot of the card as before.
More in `guides/line-ahead-card.md`.

## Measured

From the R86 package on this PC, the slot 5 ride at 4K, one minute: median frame 21.4 ms
(47 fps), slowest 1% of frames 27.9 ms, 10 frames over 30 ms a minute (R85: 20.9 ms,
27.5 to 28.5 ms, 10 to 18). No long frame, no errors, clean exit.

The benchmark that followed came out slower than R85's in every view, by 0.3 to 1.6 ms
(Ernakulam 17.7 ms against 16.1), **including the paused views, where the new card does
no work at all**, and fast-forward asked for x16 reached x9.9 (R85 x13.1). That run
started straight after ten minutes of tests on every core, so the likeliest cause is a
hot PC, not the build, but it was measured once only: you asked for the build to ship
without a repeat. The first R86, built an hour earlier without the tests before it and
with a costlier card, had measured x13.0 and 16.8 ms at Ernakulam. If R86 feels slower
than R85 to you, say so and I will measure it cold.

## Known, not fixed in this build

- **Non-stop trains can be sent through a slow loop.** On the slot 5 journey the Vande
  Bharat ran through Thiruvananthapuram North on road 5 (35 km/h, with 25 km/h points
  either end) with the 100 km/h main beside it. The dispatcher chooses routes by length,
  and that loop is modelled a few metres shorter than the main. The card shows it
  honestly (a mint badge off to one side of the strokes). The fix belongs to the
  dispatcher rework on the other PC.
- **One freeze on quitting, not repeated.** A run from source stopped responding when
  told to quit after two minutes at x8 with a loading screen up. Three repeats left
  cleanly. If the game ever hangs when you quit to the desktop while fast-forwarding,
  tell me what was on screen.

## What to test

1. Board any journey. Is the card readable at a glance at 4K: the badge numbers, the
   strokes, the minutes?
2. Approach a station you stop at: is the yellow badge on the side the platform really
   is, and does its number match the platform you arrive at?
3. Watch a broken badge become solid when your route is set. If the dispatcher changes
   your platform, the number should change.
4. Run late (hold the train on the brake): the minutes and the line should go amber,
   then red, with "+N" beside them.
5. At a platform: Boarding or Departs with a countdown, then Ready or Held.
6. Is two stations plus "N more" the right amount, or would you rather have fewer rows?
