# Chaos mode: the plan

Written 26 December 2026, before anything was built. **Decided since:** all five recommendations below are taken (the user: "Take reasonable decisions and proceed"); how the parts fit together is `docs/chaos-contract.md`. **Stuck points** (idea 2 of the second table) are in the first version too, at the user's word, 27 December. Checked against the code of R130. "Not verified" marks what is assumed.

## Summary

When a player chooses a service, the page before the start also asks how much chaos they want: **Off, Light, Steady or Full chaos** (one
for every 1.5 hours of their train's booked running time). Things then go wrong on the line ahead of them. The troubles are real for the whole railway: other trains wait, queue and run late too. Each can be seen: men at work, water over the rails, rocks, a fallen tree, cattle.

Most of the machinery exists. R129 built disruptions for the whole railway: 21 kinds, saved with the game, followed by the dispatcher,
with a card in the cab, a page at the desk and a part in the journey report. Three things are missing: **placing them on the player's own
route**, the **30-minute limit** (many kinds last longer), and **almost all of the drawing**.

**First version, six kinds:** line blocked by track work, signal stuck at red, rockfall or landslip, flooded track, tree across the line,
cattle on the line.

**The dispatcher:** when one track of a double line is blocked, it can hold trains at the station before and let them go afterwards. It
cannot send them past on the other track: every plain double-line track is one-way in this game. In one trial (section 4) a busy track was
shut for 22 minutes and slow for 8: nothing locked up, nothing was unsafe, three trains lost more than two minutes, the worst 25. That is
one trial, not a proof; the proof is a step of the work.

**Decisions for the user** (reasons in section 10):

| | Question | Recommended |
|---|---|---|
| 1 | Do the 30 minutes include the slow running after the line reopens? | Yes: everything is over in 30 |
| 2 | Blocked double line: hold trains, or also work them past on the other track? | Hold first; the other track as a project of its own later |
| 3 | On Full chaos, does a short service always get at least one? | Yes |
| 4 | With chaos chosen, does "Things that go wrong" in Settings also run? | No, chaos alone |
| 5 | May a flood show water over the ballast, against the rule "no standing water on the track bed"? | Yes, at the flood only |

No re-make of the day and no new snapshots are needed. As planned, no reseal either.

## 1. The kinds of chaos

Rules for all of them:

- **Never longer than 30 minutes**, from the first effect on a train to the last. What is left to look at (men packing up, rocks beside
  the track, a wet bank) may stay longer; it slows nobody.
- **Seen, not only told.** The driver is told by control or a caution order, then sees boards or a man with a flag, then the thing itself.
- **The player meets it, but not all of it.** It starts before they arrive, so they wait for the rest only: 12 minutes at most is the aim.

### First version

| Kind | What happens to trains | Lasts (min) | Where, and why there | State today |
|---|---|---|---|---|
| **Track work: line blocked** | One track of a double line is shut, then open at 20 km/h | shut 8-18, slow 6-12 | Double line where trains can wait at a station with two or more platform tracks and no single line next to it | New kind. The rules for the place, the closing and the reopening exist in `disruptions/kinds/rail_fracture.gd:35` (which itself lasts 50-70) |
| **Signal stuck at red** | Trains stop, get leave, pass at 15 km/h | 12-24 | Any main signal on the route, single line too | Exists, works (`signal_failed.gd:32`). No maintainer is drawn. Its 30-minute backstop needs the cap |
| **Rockfall or landslip** | Shut while men clear it, then 20 km/h | shut 10-20, slow 5-10 | Cuttings and the ghat, on double line as above | New kind on the same base as track work. Needs a table of cuttings (section 8) |
| **Flooded track** | 10-20 km/h through water; no closure at first | 15-30 | The low places: 159 pieces of track; all but 20 of the 458 services pass one | Part of `heavy_rain.gd` can be used (`lowest()` :73, `patrolman()` :181). That kind lasts 60-120, so this is a new, short one |
| **Tree across the line** | Shut while it is sawn up, then normal | shut 8-18 | Double line as above, where trees stand near; likelier in wind and rain | New kind, same base |
| **Cattle on the line** | Trains warned, slow to a crawl, whistle, may stop short | 10-25 | Open country, single line too | Exists (20-45, `animals_on_line.gd:72`). Not drawn; the horn is not joined to it |

### What each looks like

| Kind | Before | During | Afterwards | What the driver does |
|---|---|---|---|---|
| Track work | Caution order; yellow boards; a lookout with a red flag (lamp by night); bangs from the warning detonators | A gang with bars and a tamper, sleepers and ballast stacked, a generator and flood lamps by night | Gang stands clear and signals trains past; heaps stay | Stop at the signal, wait, then 20 km/h by the boards |
| Signal | Yellow, then a red that stays | A maintainer at the post or its case, ladder, hand lamp | He packs up and walks off | Stop, ask control (Y), pass at 15 km/h |
| Rockfall | Caution order; a patrolman with a red flag | Boulders and red earth on the track, men with bars and baskets | Rocks beside the track, a scar on the bank | Stop, wait, creep past |
| Flood | Rain or a burst canal bank; patrolman | Brown water over ballast and, at the deepest, up to the rail head; a marked gauge post; a wading patrolman | The water falls, mud and wet ballast remain | 10-20 km/h by the boards |
| Tree | Wind; caution order | Trunk and crown over the rails; men with a saw, sawdust | Cut logs beside the line | Stop, wait |
| Cattle | "Animals reported" on the card | A herd on the track, one man driving it off | They graze beside the line | Whistle (H), slow, stop short |

**How each ends:** work kinds when the men are done and clear; the flood when the water has fallen; cattle when they have walked off,
never while a train is upon them (the kind already guarantees it, `docs/disruptions/lineside.md`). At 30 minutes a central cap lifts
everything. It only ever lifts restrictions; that it is harmless in every stage of every kind must be tested.

### More ideas, ranked by value against work

| Rank | Idea | What it takes |
|---|---|---|
| 1 | **Crossing gate broken by a lorry**: walking pace over the road, gatemen flag trains through | Works today (20-45, cap it). Bent barrier, gatemen and waiting cars to draw |
| 2 | **Points stuck**: men wind them over by hand, trains are flagged through | Works today (25-50, cap it). A pointsman to draw. Station throats are where jams start: prove it first |
| 3 | **Rail buckled in the heat**: 20 km/h past men pouring water on it | Track-work base, hot dry afternoons. Cheap |
| 4 | **Fire in the grass or a rubbish heap, smoke over the line**: 30 km/h, whistle | New slow kind; smoke exists for kitchens |
| 5 | **Something in the wires**: electric trains coast past with the pantograph down; tower wagon | Works today (25-45, `wires_damaged.gd:36`). Tower wagon to model. Hard to keep under 30 |
| 6 | **People on the track** (a sit-in, a festival crowd near a station): stop short, then walking pace | New kind; crowd figures exist |
| 7 | **Train ahead stopped with a hot axle**: its crew walks along it | New; the traffic effect is that of `track_occupied` |
| 8 | **Bridge struck by a lorry**: 10 km/h until inspected | New slow kind |
| 9 | **Elephants on the ghat at night** | Kind exists; no elephant model |

Left out because they cannot honestly be over in 30 minutes: failed engine with relief engine (about an hour), new rail after a fracture,
long slow orders, a dead stretch of line in a storm.

**Single lines:** only signal, cattle and a flood at 20 km/h or more go there. A shut single line stops both directions, and earlier
trials showed why not: a 20 km/h order on the evening single line between Palliyadi and Eraniel cost 111 train-minutes and was still
growing when the trial ended (`docs/disruptions/slow.md:138`).

## 2. How often

| Level | Rate | Median service (2 h 52) | Longest (10 h 14) |
|---|---|---|---|
| Off | none | 0 | 0 |
| Light | one per 4.5 h | 0 or 1 | 2 or 3 |
| Steady | one per 3 h | 0 or 1 (1 nearly always) | 3 or 4 |
| **Full chaos** | **one per 1.5 h** | 1 or 2 (2 nearly always) | 6 or 7 |

- **Running time** is the booked time of the chosen service, first departure to last arrival. Pauses, time skips and delays do not add
  chaos: the number is fixed at the start.
- **The number:** booked time divided by the rate. The whole part is certain, the remainder is a chance. A 108-minute local on Full gets
  one, and a second with a chance of 1 in 5. The average is then exactly the stated rate.
- **Short services:** on Full there is always at least one. The other levels keep to the plain chance.
- **A 40-minute local:** none ships. Six services take under 30 minutes and the next take over an hour. A timetable the player makes may
  have one. Under 45 minutes: one at most, and only a kind that can be over in 15 minutes. On Full it always comes, on Light about one
  time in seven.
- **Spacing:** the journey is cut into as many equal parts as there are events, one in each, at a drawn moment. At least 60 minutes
  between two starts on Full, 90 on the others; the moments are drawn so that this holds. None in the first 10 minutes or the last 12.
  Only where a service is too short for the gap is the second one dropped.
- **The start page says it:** "About 2 on this service", never where.

## 3. Where, what and when: the drawing of lots

**The route is known.** The booked way of every service can be worked out in about 1.5 ms (all 458 in 0.7 s, measured). Behind the loading
screen the player's route becomes a list of possible places per kind. Then:

1. **Moment:** a drawn point in each part of the journey (section 2).
2. **Kind:** by weight, among those with a place near that moment. Weather counts: rain favours flood, rockfall and tree; heat favours the
   buckled rail. No kind twice running while another fits.
3. **Place:** drawn among the places the train is booked to pass within some 15 minutes of that moment.
4. **Start:** while the player's train is still some minutes away, by its real position, so that a late train meets it too. The minutes
   are drawn between 4 and two thirds of what the event will last: the player arrives before it ends, and trains ahead are caught first.

**Is there room?** Yes for most: 1,122 of the 1,380 km of double line are fit for a closure, and the median service has 60 % of its way on
such track. 38 services, mostly locals on single-line branches, have under 2 km of it and get signal, cattle and flood only.

**Fairness, checked again just before the start:**

- no train on the place or too close to stop at the signal before it, the player's above all (the existing code withdraws a set route only
  when no train is too near, `control.gd:361`);
- nothing else of chaos going on, and the station before has a free road for the queue;
- not on a busy single line; `Places.keeps_a_way` and `clear_of` (`places.gd:209`, `:223`) must agree;
- if not: the next place along the route, up to ten minutes further on; after that it is dropped and noted in the log. **Better one too
  few than a locked railway.**

**The seed:** new for each journey, kept in the save. The same save always plays the same chaos. **Restart keeps the level and draws
anew**, so a replay differs. A developer option `--chaos-seed=` repeats one.

Passenger rides and depot starts get the same choice. If the player moves to another train, chaos stays with the service they chose.

## 4. The dispatcher

### What it does today with a blocked track

- Closed track is refused to every route (`disruptions/control.gd:522`, `:540`, asked from `sim/rail_world.gd:798`). Trains wait at the
  station before; when it opens they follow each other out.
- Stations with crossovers let a train reach any platform from either track, so a waiting train need not block the others
  (`docs/station-crossovers.md`).
- The place rule asks for two or more platform tracks and no single line beside (`rail_fracture.gd:35-40`).

### What it cannot do

**It cannot run trains the wrong way over the other track.** Every plain double-line track has one allowed direction
(`sim/track_graph.gd:138`, copied into the native core at `sim/native_core.gd:89`), no signals face the other way, and possible routes are
worked out once and kept (`sim/rail_world.gd:672`). The documents say it plainly: "plain-line blocks stay one-way"
(`docs/station-crossovers.md:28`).

To add it ("single-line working"), a stretch between two stations with crossovers would become one block for both directions, with written
leave for each train, a rule for whose turn it is, and the forecasts and jam-avoidance taught that it is a single line for now. That is
work in the most delicate part of `sim/` and the native core: larger than all the rest of this plan together, and a reseal at the very
least.

**Recommendation: hold and release.** On a real railway, setting up single-line working takes about as long as our longest closure, so
holding is also what one would see (general knowledge, not verified against a rule book).

### How bad does it get?

In its busiest 30 minutes of the day a double-line piece sees about five trains one way (median 5, most 7; in 15 minutes 3 and 4). So a
closure of 18 minutes stops three or four trains, five at worst.

**One trial**, 26 December: Kayamkulam-Ochira, the busiest stretch that may be closed, from 17:30; shut for 22 minutes, 20 km/h for 8; 340
trains followed for 48 minutes, against the same window without it:

| | |
|---|---|
| Unsafe events, trains stuck at the end | 0, 0 |
| Trains more than 2 minutes later than without | 3: L035 25 min, S038 8, M060 8 |
| Lateness added, all trains | 39 minutes |
| Longest stand | 27 minutes (L035) |
| Over on time | at 30.0 minutes exactly |
| Computing | the same speed as without |
| **Longest single step when it began** | **43 ms** (usual step 0.8 ms) |

The last line matters. The game was made smooth in R130, with no step over 15 ms; a 43 ms step is a visible hitch each time chaos strikes.
The likely cause is that all 3,300 signals and all known roads are looked at again (`control.gd:329-357`); not verified. **Mending it
belongs to the first step of the work.** Measured without a window while another program was measuring on the same PC.

### What keeps it from locking up

No single thing guarantees it. Together: the limits on the place, one event at a time, the 30-minute cap, the check just before the start,
and the "drop it" rule. Behind them stands the existing record: whole days with up to four troubles at once, all 458 trains home, nothing
unsafe; and 435 tries to lock small made-up lines, none locked, though one train there waited 114 minutes (`docs/disruptions/README.md`).

One more guard, new: if a train that chaos holds has stood 25 minutes, the line opens at once at 20 km/h ("cleared early"). It costs one
check a second and only while something is going on.

### How to prove it

All without a window, on the second PC. Measured here: 2.7 s of computing per simulated minute.

| Run | How many | Passes when | Computing time |
|---|---|---|---|
| **A. Lots only**: plans drawn, nothing run | all 458 services x 20 seeds x 3 levels | rate within 5 %, spacing kept, no forbidden place | minutes |
| **B. Real journeys**: one service on Full, start to end and an hour after | 48: every class, line and three-hour block, half of them in the rush | see below | about 10 h in all; 2 h with six at once |
| **C. Hard days**: a whole day with 20 services' chaos in it, far apart (harder than play ever is; the tool runs the 20 plans side by side) | 23, so that every service has its turn | see below | 1-1.5 h each; a night with six at once |
| **D. Small lines**: the existing lock-up tool with the new kinds | 200 | none locked | not measured |
| **E. Bad driving**: B with the player's train ignoring the card, or stopping for ten minutes | 8 | the same | about 2 h in all |

(The times for six at once assume they do not slow each other much: not verified.)

**It passes when:** every train finishes; no unsafe event; no stand over 45 minutes (a normal day has 34, "A bad day" 59); the other
trains' mean lateness rises by under 1 minute in B; an hour after each event, trains are within 5 minutes of the undisturbed day. One
undisturbed day serves as comparison for all. A failure is fixed by a rule for the place, not by an exception for one station.

## 5. Saves

**What is stored.** Disruptions are already an optional part of a save (`sim/world_snapshot.gd:116`, `:226`): each running event with its
place, stage, times, effects and random state (`control.gd:631`). Chaos adds one more optional part there:

```
chaos = { level, seed, service, planned, events: [ { part, kind, place, start_when_away, state } ... ] }
```

`state` is waiting, begun, over or dropped. The whole plan is in the save, places included, so a loaded game goes on exactly as it would
have.

- **Old saves load.** The part is missing, so there is no chaos. The save version stays.
- **New saves in an older build** are refused with a clear message (it does not know the mode). As with every new feature.
- **Kind names are for ever.** A save naming an unknown kind is refused (`control.gd:652`), so no kind is renamed.
- **Autosave, manual save, recovery save** all use the same capture. Nothing to add, no extra autosave.
- **Time skip** runs the real simulation, so chaos happens during it. Going back restores it (`sim/skip_history.gd:30`, `:50`). "Skip to
  next event" should stop when chaos begins ahead of the player: a small addition.
- **What is drawn is never saved.** It is made from the event's stage and times, so a loaded flood stands at the right height.
- **(Tested 27 December: not in the shipped game, whose boards come ready made from `data/prepared/scenery.bin`; only a run from source without a matching file has it, 8 boards of 2,099. Nothing to mend.)** One known fault: a game loaded during a slow order shows the lowered speed on the permanent boards (R129 notes, "Known").
  Chaos would show it often.

**Test:** for each kind, save and load in each phase (planned, warned, shut, slow, just over), run on, compare to the last digit with the
run that was not saved. `tests/disruption_trial.gd` does this already. Once, also during a time skip.

**Settings during a chaos journey:** "Things that go wrong" would replace the running choice today (`disruption_choice.gd:35`). It must
read "Chaos: Steady, for this journey", with only "End the chaos" on offer.

## 6. Why nothing has to be made again

- The day and its snapshots hold the railway **without** any disruption. Chaos is switched on after the service's prepared state has been
  loaded, as "Things that go wrong" is now (`game/disruption_screens.gd:54-60`).
- The simulation asks about disruptions only when there are any (`sim/rail_world.gd:401`, `:564`, `:798`, `:939`).
- A re-make is needed for changed railway data, timetable, save format or intended behaviour of the day (`docs/day-seal.md`). This plan
  has none of these.
- A **reseal** (64 replays, 5 minutes) is needed only when a file in `sim/` or the native core changes. The plan keeps to `disruptions/`,
  `game/`, `persistence/` and `tools/`. Two things could force one: mending the 43 ms step, if the cause turns out to lie in `sim/`; and
  the skip that stops at chaos (`sim/skip_to_event.gd`). `reseal-day.mjs --check` tells.
- **New tables (cuttings) must not go into `data/routes/kerala_coast/`**: every file there is sealed. They go to `data/scenery/`, and into
  the package's list of files (`export_presets.cfg:10`), or the built game will not find them.

## 7. The screens

**Choosing.** On "The weather for your journey", the page before a chosen service starts, for driving, riding and depot starts
(`game/launch.gd:541`). One row: **Chaos on your route: Off / Light / Steady / Full**, a sentence under it, and "About 2 on this service".
The last choice is remembered, but the first time it is Off. It is not offered in Explore by time, short drives or the benchmark: the user
asked for it only when choosing a service, and those pages are separate. Restart carries the level over (`game/main.gd:1729`).

**In the cab.** The existing card: what is wrong, the speed, how far, what to do, "until about". Answer with Y or A. New: words for the
new kinds, and a small mark on the line-ahead card. Nothing says "chaos" in the cab; there it is simply the railway.

**At the desk.** The page "Wrong now" and the amber marks work for any kind. New: how many trains it holds. Announcements to
passengers and on platforms exist too; they need words for the new kinds.

**Journey report.** "What went wrong" exists and never charges the driver for the delay. New: the level, how many came and how many were
dropped, trains held on the whole railway, and how the player handled each: speed kept, whistle sounded, time from "clear" to moving.

## 8. Drawing it

Today nothing of a disruption is drawn except dark signals.

**One new part, `game/chaos_view.gd`**, a child of the world beside the work sites (`game/geographic_world.gd:232`). It reads plain rows
("gang here, this stage, since then") that each kind gives through its `scene()`; four kinds have one already. It knows no rules of the
railway, and the simulation does not know it.

| Needed | From what exists | New |
|---|---|---|
| Gang, lookouts, flags, tools, heaps | `game/work_sites.gd` (whole gangs at 9 places), `game/line_life.gd` (moving figures, helmets, vests) | Chaos gangs work in rain and at night, unlike the others |
| Maintainer, patrolman, gateman | the same figures | Poses: on a ladder, sawing, wading |
| Boards for a temporary speed limit | `SlowOrders.boards()` gives the places (`disruptions/slow_orders.gd:223`) | The boards themselves |
| Rocks and earth | boulders of the ghat (`game/ghat_earthworks.gd:280`) | A heap of earth, a scar on the bank |
| Table of cuttings | the ground's height beside the track (`geographic_data.gd:372`) | A tool that finds them, once |
| Water | ripples and rain rings of the wet-weather shaders | **A water surface of its own over the track**, level, brown, rails showing through, rising and falling; a wake at the wheels later |
| Tree | trees of the scenery | Laid across the track, with a cut version |
| Cattle | cow models, moving animals of `line_life.gd` | Walking on and off by the kind's clock |
| Tamper, generator, flood lamps, saw | nothing found | Made in Blender by script |
| Detonators, whistle, saw, generator, shouts, lowing | `game/life_sound.gd` places sounds | Sounds to synthesise |

All new models and sounds are our own. Anything taken from outside needs a confirmed free licence and a line in `docs/assets.md`; nothing
is bought.

**Water and the old rule.** The user's rule is that ballast looks wet without puddles (`game/shaders/track_water.gdshaderinc:10`, held by
`tests/test_land_wet.gd:42`). The flood does not touch it: it is a separate surface at one place, for one event.

**Night.** A gang has two flood lamps on a generator: two real lights without shadows, the rest only glows. Lookouts and patrolmen carry
lamps instead of flags. A tree or rocks with nobody there yet are seen in the headlight only: fine, because the signal before them is red.
**Rain.** The gang wears capes; the flood shows rings. Every event must be looked at in clear, rain and storm, by day and night.

**What it may cost** (targets, not measurements):

- nothing at all with chaos off; no scene file is even loaded;
- within 2.5 km of an event: under 0.2 ms a frame of script and 0.5 ms of drawing;
- figures move in the shader, not by script. The work sites look at every train at every site five times a second (`work_sites.gd:222`);
  fine for nine sites, not to be copied;
- **no hitch when it appears.** Everything of the journey's kinds is made and drawn once behind the loading screen, then placed a few
  pieces a frame while over 2.5 km away. `docs/train-hitches.md` has the rules.

Measured in the package, not from source: the event's first appearance, driving past it, and the queue in a rainstorm.

## 9. The work

Sizes: S up to 200 lines, M up to 600, L more. The writing is quick for an agent; the hours go into the runs of section 4, the pictures
and the user's playtests. Each step is tested and committed by itself.

| Step | What | Files | Size | Tests |
|---|---|---|---|---|
| **0** | Agree the rows between simulation and drawing, the names of the kinds, the chaos part of the save | this folder of docs | S | - |
| **1** | **Core**: mode `chaos`, levels, lots, places, start by distance, cap, save; the 43 ms step mended | `disruptions/chaos.gd` (new), `control.gd` | L | rates, spacing, same seed same plan, cap, saving in every phase, old save loads, no step over 15 ms |
| **2** | **Kinds I**: common base "blocked line"; track work, tree; signal and cattle under the cap | `disruptions/blocked_line.gd`, `disruptions/kinds/*` | M | each kind to its end, twice, saved in the middle |
| **3** | **Kinds II**: rockfall with the table of cuttings; flood | `disruptions/kinds/*`, `tools/find_cuttings.gd`, `data/scenery/` | M | the same; the places looked at with `tools/look.gd` |
| **4** | **Proof tools** and runs A to E | `tools/chaos_*.gd` | M | they are the test |
| **5** | **Choosing and screens** | `launch.gd`, `weather_prompt.gd`, `disruption_choice.gd`, `disruption_screens.gd`, `main.gd` (restart, horn), report | M | `tools/check_disruption_screens.gd` extended; pictures of the pages |
| **6** | **View I**: frame, gangs, boards, lookouts, maintainer, cattle | `game/chaos_view.gd`, `game/chaos/*`, one line in `geographic_world.gd` | L | nothing made with chaos off; pictures by day, night, rain |
| **7** | **View II**: water, rocks, tree | `game/chaos/*`, one shader | L | the same; the flood's height by its clock |
| **8** | **Models and sounds** | `tools/blender/`, `assets/` | M | licence list, size, look |
| **9** | Joining: full test run, frame times in the package, build, list for the playtest | - | S | full run on the native core; benchmark with and without |

**Side by side.** After step 0:

- *Agent A* (either PC, no window): 1, then 2 and 3.
- *Agent B* (main PC): 5, against a made-up plan until 1 is ready.
- *Agent C* (main PC): 6 and 7, against made-up rows. *Agent D*: 8.
- *Second PC*: 4. Run A needs step 1; B to E need step 2, and again after 3.

They share no files, with two exceptions: 5 alone edits `main.gd`, 6 alone edits `geographic_world.gd`. The second PC works on a branch
`next/chaos-proof` and does not change the core; what it finds goes to agent A.

**The first thing to play** is 1 + 2 + 5 with step 6's gang: track work, signal, tree and cattle, the tree still a plain log. That shows
whether chaos is fun before water and rocks are built. Later: ideas 1 to 4 of section 1, each one kind file and one view file.

## 10. Risks, and what only the user can decide

| Risk | Answer |
|---|---|
| A jam at a place no trial covered | The rules of the place, dropping, the 25-minute guard, runs B and C |
| A hitch when chaos begins or comes into view | The 43 ms step mended first; everything drawn ahead; measured in the package |
| It is boring: standing at a red for 12 minutes | The player meets the last part; something to see while waiting; time skip stays allowed. **Playtest this first** |
| It is always the same | Six kinds, no repeats running, weather; more kinds are cheap |
| Looks wrong close up (figures in the track, water through a coach) | Pictures from cab, head-out and side for every kind; clearance rules of the work sites |

**Decisions**

1. **Do the 30 minutes include the slow running afterwards?** *Yes.* The cap is then one simple promise, and trials show the queue needs
   the time after it. If no: closures could last 30 and the slow part 10 more.
2. **Working trains past on the other track?** *Not in the first version.* Holding works in the one trial and is right for closures this
   short. Later, as a project of its own, if waiting turns out to be the weak point.
3. **Full chaos always gives at least one, even on a short service?** *Yes.* Whoever picks the top level wants to see something. It means
   a 40-minute service gets more than one per 1.5 hours.
4. **Chaos alone, or together with "Things that go wrong"?** *Alone.* Two sources at once break the spacing, and the proof would have to
   cover both.
5. **Water over the ballast at a flood?** *Yes, there only.* A flood without it is not a flood; elsewhere the rule stays.

Settled here unless the user objects: the level names; Off at first; restart draws new chaos; passenger rides and depot starts have the
choice too.

## What was checked, and what was not

**Measured for this plan** (without a window, on the shipped day): lengths and traffic of all tracks, the route of every service, places
fit for a closure, the one closure trial. **Read in the code:** every line cited. **Taken from earlier documents, not run again:**
whole-day results, lock-up tries, the Palliyadi-Eraniel trial, the reseal's five minutes.

**Not verified:** the cause of the 43 ms step; more than one closure; any closure with a player who drives badly; how well six runs share
a PC; the drawing costs; how many cuttings there are; whether waiting is fun.

## Decided by the user, 27 December 2026

- "It's okay if trains get affected by a decent amount because of chaos." The trials fail on anything unsafe, a train that never finishes, a jam, a stand over 45 minutes that the undisturbed twin does not have, or delays that still grow two hours after; single late trains are only counted.
- **After chaos mode:** the creeping arrivals are mended in the normal game (`sim/automatic_control.gd` `arrival_target()` and `rail_track.cpp`) and the day is made afresh.

## For after R132

- Rockfalls: of 165 pieces of line with a cutting in the list, all but 4 are down tracks, though the banks are on both sides (Kallayi to Feroke, for one). A train on the up line never has rocks on its own track.
- Letting a train past a failed signal takes one step of 9 to 18 ms (PC loaded): one decision of the dispatcher, not to be split without touching `sim/`.
- Runs to the end of the day: none planned with cattle yet.
- Once, in one ride: `geographic_road_traffic.gd:227`, "Index p_surface = 0 is out of bounds". Not from chaos, cause not found.
