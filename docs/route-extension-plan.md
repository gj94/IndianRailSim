# Route extension plan (from gj94/route-research-, 30 November 2026)

Source: `kozhikode-extension.md` and `station-layouts.md` in
[gj94/route-research-](https://github.com/gj94/route-research-) at `681ff87`. Part 5 there
is the combined plan; this file is how we execute it.

## Status (30 November 2026)

| Milestone | State |
|---|---|
| M0 baseline, M1 lines and junctions | **Done.** The coast alone still builds R70's railway (same layout signature) |
| M2 Kottayam geometry and scenery | **Done.** 112.8 km, 17 stations, 37 bridges, 1,780 scenery tiles |
| M3 playable | **Done** |
| M4 day re-authored on both lines | **Done** for R71: 218 services, 65 on the Kottayam line |
| M5 North (Kozhikode) | **Done** for R73: 192 km, 34 stations, terrain and scenery, a 256-service day. See `docs/kozhikode-line.md` |
| M6 Palakkad Gap, M7 polish | Not started |

M5 differs from the plan in three ways:
- **No new axis:** the mapped line runs straight on from Ernakulam's throat, so the coast
  chainage simply continues below zero (the plan's option C, a separate line, was not needed).
- **Ernakulam–Kozhikode only for now:** Shoranur is a seven-platform through station. Its
  Palakkad and Nilambur lines, the B-cabin chord and the C–D chord at Ernakulam wait for M6.
- **Stabling was added** at Kozhikode, Shoranur and Thrissur.

How it was built, and where it differs from this plan: `docs/kottayam-line.md`. Two things
changed against the plan below:
- **The line leaves Ernakulam's north end**, not the south end as the research notes say. The
  mapped track decided it. Trains between the two lines reverse at Ernakulam.
- **The Kottayam tunnels are not built.** The mapped path uses them; the game draws that
  stretch as an open cutting.

## The end state

| Extension | What it adds |
|---|---|
| **Kottayam loop** | ERS–Kottayam–KYJ, 114.8 km, 17 stations |
| **North** | ERS–Thrissur–Shoranur–Kozhikode, 193 km, 34 stations |
| **Palakkad Gap** | Shoranur–Palakkad–Coimbatore, 100 km + the second ghat line, 13 stations |

Together that's about 705 km and 120 stations, 2.5× today's map.

All three need the same core change. The layout must know **several lines joined at
junctions**, with portals at line ends. Today it knows one main line with a portal at each end
of the map.

## Order (milestones)

**M0. Preconditions** (tonight, 30 min)
1. Work on branch `route/lines-and-kottayam`.
2. Record today's baseline (tests, Coastal Overtakes audit numbers, key captures) so the refactor
   can be proved neutral.
3. Note the known harness failures (`check_scenery_playable`, 3 walking checks) so they aren't
   mistaken for regressions.

**M1. Lines and junctions, no new track** (tonight, the core refactor)
1. `kerala_coast.gd`'s main line becomes **line 0** with its current chainage. Nothing on the
   coast moves.
2. New layout concepts:
   - lines (each with its own chainage axis);
   - junction nodes (a line's end joins another line at a chainage, on the up or down side);
   - per-line sections, blocks and curve zones;
   - portals at any line end.
3. Services get a **line path** (which line between which junctions). With only line 0 it's
   implicit, so every existing service file still loads.
4. `WORKS` speed restrictions move into data keyed by line and chainage.
5. **Proof of no change:**
   - all tests pass;
   - Coastal Overtakes still verifies;
   - a 2-hour replay from a prepared start matches the recorded railway states exactly.

   This is the gate for everything after it.

**M2. Kottayam loop geometry and scenery** (tonight, mostly batch pipeline time)
1. `kerala_route.py` learns more than one line:
   - a second anchor list (ERS, TRTR, PVRD, ETM, KTYM, CGY, TRVL, CNGR, MVLK, KYJ) giving
     `route_kottayam.json`;
   - its own terrain, sections, features and 512 m tiles. The bands only overlap near ERS and KYJ.
2. Run the existing station operations, corrections and register tooling for the 17 new stations
   (from the research tables and `station-layouts.md`).
3. **Junctions:**
   - ERS south throat (coast / Kottayam split);
   - KYJ north throat (rejoin);
   - D Cabin recorded for the future C-cabin chord.
4. **Structures:**
   - bridges from OSM spans (Meenachil, Kodoor and others);
   - Kottayam's two old tunnels as scenery shunting lines beside the rock cutting (the game's first
     tunnels), with the passenger line through the cutting;
   - Kottayam depot leads.

**M3. Kottayam loop playable** (tonight / morning)
1. Make a small authored test timetable on the loop so it can be driven without re-authoring the
   shipped day: a Kottayam MEMU, an express ERS→KTYM→KYJ, and opposing traffic.
2. Station models: the coastal station family for halts. Simple authored frontages for Kottayam,
   Chengannur and Tiruvalla come later.
3. Checks:
   - geography captures at every new station;
   - F10 performance at Kottayam vs TUVR;
   - route tests extended to line 1.
4. **Milestone to show you in the morning:** drive ERS → Kottayam → KYJ.

**M4. Re-author the operating day with the loop** (after you decide the traffic question below)
1. Split the service families by line.
2. Full-day and delayed audits (about 1.5–3 h of compute).
3. Regenerate the prepared starts and times, then ship as R71.

**M5. North** (later sessions)
1. Download SRTM N10E075, N10E076, N11E075 and N11E076.
2. Widen `BBOX` and add level crossings to the extract.
3. ERS→Shoranur as its own line from ERS (via ERN and C Cabin). The C–D chord comes with it.
4. **Shoranur:** a 7-platform, 14-track yard, the B-cabin chord with its single legs, and a
   Nilambur portal.
5. Shoranur→Kozhikode with the CLT north portal.

**M6. Palakkad Gap** (later sessions)
1. PGT yard with the Pollachi portal and reversal.
2. The Walayar ghat as two one-way single lines on their real alignments.
3. Elephant time-of-day limits.
4. CBE east portal, with Tamil Nadu station styles.

**M7. Across everything**
1. Long bridges: Bharathapuzha, Periyar, Chaliyar, Kadalundi.
2. Authored frontages, level-crossing gates and the Western Ghats horizon.
3. A performance pass.
4. One network-wide re-authored day.

## Decisions (defaults used unless you say otherwise)

| # | Question | Default (research recommendation) |
|---|---|---|
| 1 | Which first | **Kottayam loop**: no downloads, and the coast's chainage doesn't move |
| 2 | Track model | **Linear lines joined at junction nodes**, not a full arbitrary graph |
| 3 | Chainage | **One axis per line**. The coast keeps today's; the north becomes its own line from ERS (option C) |
| 4 | Extend in place or new route id | **In place, on a branch**. Ship only when the day is re-authored |
| 5 | Line speeds | **Keep the game's 130/110** for now; real limits become a data option later |
| 6 | Signalling | **1 km automatic blocks everywhere**, as today |
| 7 | Kottayam tunnels | **Scenery shunting lines**; the passenger line uses the cutting |
| 8 | Traffic split (needed for M4, not tonight) | *Your call:* realistic (most long-distance trains via Kottayam, which thins the coast) or keep the coast busy |
| 9 | OSM snapshot | **Keep 6 October 2026** for consistency |
| 10 | Closed or odd stations | Leave out |
| 11 | Works in progress | As built |

## Guard rails for unattended work
- **Commits:** each step is committed on the branch. Nothing is pushed, and the shipped
  `codex/port-indian-rail-assets` branch is untouched.
- **Stop rule:** if M1 can't be proven behaviour-neutral, stop there and report rather than
  build on it.
- **Prepared data:** regenerated only at M4. No fingerprint refreshes for real track changes.
- **Long jobs:** audits run in the background. Disk is checked before large pipeline steps (E: has 187 GB free).
- **Progress:** logged in `docs/progress.md` as it goes, with a morning summary.
