# R128 - a quick start, no more hitches when trains come in, the day re-made (25 December 2026, local)

Everything in R127 (`docs/r127-release-notes.md`), with the changes below. The timetable is still the 458
services of the long-haul day, but the day was made again with a changed dispatcher:
**saves from R127 and earlier do not load.** R127 stays installed for them.

## Starting (`docs/load-time.md`, `docs/first-start.md`)
- **The railway and the scenery are laid out by the build**, not by your PC at every start. Files and the
  graphics card's programs are got ready while Home is on the screen.
- From the press of Start to a playable service (4K, rain): **12 s** (M069 at Tripunithura) to **19-23 s** (M130 at
  Ernakulam Town in a storm). R127 43 s for M069.
- The very first time, or after a new graphics driver: **50 to 60 s** (R127 151 s); 32 s with 20 s spent on Home first.
- Home itself is there 4 s after the icon, 7 s the very first time.
- **A crash as the loading screen lifted** (one first start in seven of a trial package) is gone, and a start that left some things
  undrawn for the whole journey.

## Driving (`docs/train-hitches.md`)
- **No more hitches when a train comes alongside or new scenery comes in.** The last two minutes of M130 into
  Ernakulam Junction in a storm: the longest frame 41 ms (81 before), none over 50 ms (5 before).
- **The beat of a hitch every 0.4 s** while a train stands at a platform in the rain is gone.
- **Pictures that stood still** in the first drive on a new installation, up to 2.2 s, are gone.

## The dispatcher (other PC, `docs/new-day.md`)
- **Vande Bharats run on time:** all 16 within 10 minutes (88% in R127), 1.3 min late on average (2.6), the worst
  5 (15). All trains together 11% less late. The longest wait 31 min (33).
- **A day that could stand still at Palliyadi** (K1 fifteen minutes late) no longer does.

## Sound (`docs/structure-sounds.md`)
- Girder bridges roar, concrete ones are duller, level crossings clatter; road bridges, roofs and trains
  alongside throw the sound back. Its own slider in the mixer.

## People and trackside (`docs/people.md`, `docs/open-trackside-data.md`)
- Hair in strands, clothes that hang, faces that can be read at night. The crowd steps back from a fast train and
  goes under the roof, or puts up umbrellas, when rain comes.
- Between Kollam and Kayamkulam 40 km of houses and trees stand where open building and canopy data have them.

## Benchmark
- The arrival is now the express M069 into Ernakulam Junction at 13:10, with three trains standing there.
  Reports made before R128 do not compare.

## Known
- **The map's origin moves** with the camera, at most once a kilometre: one frame of about 35 ms.
- **The first train of a kind** in a journey can cost up to three frames of 25 to 40 ms.
- **The first drive on a new installation**, or after a new driver: a few seconds of frames of 70 to 145 ms as the first
  train comes alongside. Not again after that.
- With K1 fifteen minutes late, V016 comes in 31 min late behind S016.

## To playtest
1. **The start:** Home, then a journey: at once, and again after ten seconds on Home.
2. **Trains alongside:** M130 from 21:24 into Ernakulam Junction in Stormy, head out, looking at the trains.
3. **Perumon girder** at 10:57, beside the line and aboard S016.
4. **S016 or K1 between Kollam and Kayamkulam**, from the cab and a window seat: the new houses and trees.
5. **Thiruvananthapuram platform 3** as rain starts; Ernakulam Junction platform 1 with a train running through.
6. **V008, V010 or V014** end to end: do trains ahead stand aside?
