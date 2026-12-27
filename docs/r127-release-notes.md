# R127 — rain that builds up, trains that get wet, the lines to Madurai and Pollachi (23 December 2026, local)

Everything in R126 (`docs/r126-release-notes.md`), with the changes below. The timetable is still the
458 services of the long-haul day, but the railway is larger and the day was made again on it:
**saves from R126 and earlier do not load.** R126 stays installed for them.

## Rain (`docs/wet-weather.md`, `docs/weather.md`)
- **It builds up.** A rainy journey starts about three minutes into the rain. Roads, platforms and the earth
  beside the track go from first puddles to joined pools to a sheet, and dry back in stages. Ballast darkens
  over most of an hour and stays dark while the sleepers dry pale. No water stands on the track bed.
- **Light, medium, heavy and stormy** rain differ in fall, sheets on the gusts and haze over hard ground.
- **Every vehicle keeps its own rain:** first spots, streaks, streaming, then drying over minutes. Water slants
  with speed, pours off the coach ends when braking and runs down the windscreen. The sheltered side at a
  platform stays drier. The MEMU, DEMU, Tejas and other gj94 bodies, the Vande Bharat's sides and part of the
  WAP-7 had stayed dry in any rain; they are wet now.
- **A train passing a station** throws streaks and drops off its wheels, wets the platform edge and draws a low
  wake behind it; puddles shiver, umbrellas lean and the water off the roofs is torn sideways.
- **Rain no longer falls through station roofs.** A journey that began on a covered platform had rain under the
  roof until you had walked 14 m; R126 did too.
- **Trees keep their colour through a wet windscreen.** Broad-leaved trees, shrubs and the verge were black shapes
  from any cab in rain, in R126 too.
- Roof water close to the eye falls in fine threads, and the pale band it drew on the ballast is gone.

## Trains
- **The Vande Bharat is white.** Its side panels were modelled inside out and came out dark grey by day.

## The map (`docs/extension-plan.md`, `docs/tamil-nadu-look.md`)
- Two lines more, on the ground and on every screen: Nagercoil - Tirunelveli - Madurai - Dindigul, and
  Palakkad - Pollachi - Palani - Dindigul. **No train of the day uses them yet**; their stations are quiet.

## The dispatcher
- **A Vande Bharat is no longer left to follow a local** (`vb_not_behind`, `docs/new-day.md`).
- The day as it runs: all 458 finish, no events, the longest wait 33 min. Vande Bharats are 2.6 min late on
  average, the worst 15 (V010), 88% within ten minutes; R126 had 3.5, 27 (V008) and 94%. Without the rule the
  larger railway's day had 7.9, 34 and 75%.
- **Weak spot:** with K1 ten minutes late the rule does not help (81% within ten minutes, V008 49 min late at
  Thiruvananthapuram Central; R126 had 100%). Not traced yet.

## Benchmark
- The arrival is still the express M035 into Ernakulam Junction, now started at 15:05 (1.9 km out). Reports made
  before R127 do not compare.

## A journey's report and the logbook (other PC, `docs/journey-report.md`)
- A driven journey ends with a report: booked against real times, how it was driven, and who lost the time.
  Home has a Logbook that keeps them all.

## Sound (other PC, `docs/sound-loops.md`)
- Rain, wind, wipers, wet wheels, fans and the rush of speed play their whole recording; they had repeated its
  first fifth. The brake squeal's loops follow the same rule.

## Known
- Cost at 2560x1440 (RTX 4090 Laptop, 23 December): all the falling drops 0.1 ms; water on your own train 0.3 ms
  with the head out, 0.9 ms from outside; a train passing you 0.1 to 0.4 ms.
- Water threads look thick with the eye right against a Vande Bharat's side; threads on the MEMU can look like
  scratches. Platforms under a roof are dark in a storm, as in R126.
- People do not step back from a passing train's spray, and level crossings and bridges have no wake of their own.

## To playtest
1. **Rain with a train passing.** Explore by time, 11:55, stand at Ambalappuzha in Stormy and look to the right:
   V009 runs through at speed at 11:56:30.
   Do the spray, the wake and the puddles read as water?
2. **The build-up.** Drive K1 for half an hour in Heavy, then set Clear: puddles, joined pools, then drying.
3. **Your own train wet:** V009 head out in Heavy, looking back, then brake for Alappuzha: slanting streaks, water off
   the ends. Then from the outside view.
4. **The Vande Bharat by day**, dry: is it the right white?
5. **A journey's report:** K1 for a few stops, Pause, Journey report; then Home, Logbook.
6. **The new lines:** the dispatcher's map zoomed right out; stand at Madurai Junction; the free camera at Palani.
7. **The dispatcher:** V009 or V004 end to end. Do trains ahead of it stand aside?
8. **Sound:** a storm outside and in the cab. The wind is about 3 dB louder than before and swells now.
