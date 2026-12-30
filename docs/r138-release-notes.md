# R138 - new passengers (31 December 2026, local)

Everything in R137 (`docs/r137-release-notes.md`), with the changes below. The day, the timetable and the simulation are the same: saved games from R134 to R137 load.

## The people are new, all of them
- **Built from the start** (`docs/people.md`): 19 heads and 8 outfits, each standing and seated, mixed anew for every person. Real proportions, skin, hair and cloth in place of the old round figures.
- **Heads:** nine women, eight men, two children; plaits, buns, loose hair, two headscarves, a prayer cap, beards and moustaches, grey hair, a bald man, spectacles.
- **Clothes:** shirt with mundu, lungi or trousers, office shirt tucked in, T-shirt with jeans, sari, churidar with shawl, school uniform. Colours, stripes, checks and prints differ from person to person.
- **They move with real joints:** walk, wait, sit in many ways, look at a phone, read a newspaper, doze, hold an umbrella in the rain.

## Where they are
- **In the trains:** at their places in all 33 kinds of coach, back on the backrest, feet on the floor. In MEMU, EMU and DEMU people used to sit in the air; in ten kinds of coach their feet were up to 6 cm off.
- **In the doors:** a hand on the rail, leaning out, or sitting on the step.
- **At the stations:** on benches, on the floor by the wall, at stalls and taps; the station master in white, porters in red, the pointsman in khaki, stall keepers and sweepers.
- **On the train's staff:** the crew behind the windscreen, the guard with the green flag.
- **By the line and on the roads:** walkers, gangs at the speed restrictions, riders of motorcycles and scooters with helmets who put a foot down at the gate, cyclists, drivers of auto-rickshaws.

## Smoother
- Some coaches no longer make the game wait for the graphics side while they are built. R137 did it for each coach with plain glass, dozens of times when a train arrived.

## Mended
- **A rare crash on foot:** while the way round a station was being worked out, just after stepping onto its platform, the game could stop. R137 has it too.

## Known
- The new people cost 0.2 to 0.5 ms a frame at a platform or looking back along the train, and about half a gigabyte more video memory: `docs/builds.md` has the figures.
- One crash, on 30 December, in a run from source with an earlier state of this version (in the cab, heavy rain, a minute into play), is not explained. The same start did not repeat it in sixteen runs.
- Short hair seen from right behind looks like a smooth cap with a hard lower edge.
- Beyond 14 m people cast no sun shadow.
- At noon, nearer than a metre, the edge of a shadow on a face or shirt can show small steps.
- In a stride a little of the leggings shows at the churidar's knee, and the hem of the sari trails somewhat far behind.
- The gang that repairs the line in the chaos mode is still the old one.
