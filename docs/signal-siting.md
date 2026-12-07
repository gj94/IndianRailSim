# Signal siting: where a signal's head stands and what carries it

On 7 December 2026 the user was at Turavur (TUVR). The dispatcher's map showed three starter
signals at the south end, but the 3D view showed only two. TUVR-S1, on the middle road, had
been pushed 7.4 m to its right, past road P3, onto TUVR-S3's post. A survey of the whole map
found 43 such pairs. The first fix moved posts 1.4 m apart, and the user rejected it: "This is
not how real life works." They added: "Indian Railways rules say that signals erected on the
right-hand side must have an arrow pointing to the line they apply to." This page sets out what
Indian Railways (IR) prescribes, with sources, and how the game sites signals from that.

Only the drawing changes. A signal's place on the railway (edge, s) is simulation data and is
sealed; nothing under `sim/`, `data/` or `tools/native/` is touched.

## What Indian Railways prescribes

### Which side, and how close

- **The left of, or above, the line it applies to.** The Indian Railway Signal Engineering
  Manual (IRSEM, version 3.0, 2021), para 7.1.5(b): "Signals shall normally be on the left of,
  or above the line to which they apply, unless authorized by special instructions to the
  contrary." IRISET's course notes S1 (2009), para 6.1, say the same: "normally on the left hand
  side or above the line".
- **Signals must not be mistaken for one another.** IRSEM 7.1.5(d)(ii) says signals shall be
  sited so as to avoid, as far as possible, "the aspect of one signal being mistaken for the
  aspect of another".
- **As close to the track as the gauge allows.**
  - IRSEM 19.2.1(b) puts the signal "as close to the track as permissible".
  - IRSEM 22.3.2 says no part of the post or its fittings may infringe the Schedule of
    Dimensions (SOD).
  - The SOD figures are in IRSEM Annexure 19-A2: 2360 mm from the track centre up to 3735 mm
    over rail on new works, and 1600 mm from 4610 to 6250 mm. The game keeps the stricter rule
    of `docs/lineside-clearance.md`: 2.36 m up to 4.42 m over rail, then 1.7 m.
  - IRSEM drawing 22-D4 (straight broad-gauge track, electrified) shows the post 2844 mm from
    the track centre and the signal unit's underside 4550 mm over rail.
  - The normal aspect stands at about 3.65 m (IRSEM 19.2.1(b)(i), 22.3.3(b)).

### Signals on the right-hand side, and the arrow

- **The rule.** IRSEM 7.1.5(c): "Where signals are erected on right hand side, they shall be
  provided with an arrow, pointing towards the applicable line." The user is right.
- **When it is allowed.** IRSEM 19.2.1(b)(iii): only "in exceptional circumstances and due to
  site constraints", with the prior approval of the competent authority. It has an arrow mark on
  a rectangular plate pointing to its track. The text says the plate has a white background.
- **The plate's design.** IRSEM drawing 19-D10, sheet 8, "Arrow Marker Retro Reflective Sheet",
  differs from that text:
  - a **red** retro-reflective plate, 275 x 130 mm;
  - a **white** arrow 255 mm long, its shaft 35 mm wide and its head swept back at 30 degrees;
  - high-intensity grade sheeting.

  The game follows the drawing, which is the dimensioned standard.
- **Where it goes.** No source says where on the post the plate goes.
- **Not a route indicator.** The arrow marker is a different thing from a route (direction)
  indicator, which IRSEM 7.1.17(a) gives to a signal reading to diverging routes.

### Brackets and gantries

- **Bracketed posts and gantries are IR fittings.** IRISET S1 7.15: "one signal can be provided
  for each line on a bracketed post or on a gantry". IRISET S1 6.2(b): "Where two or more lines
  diverge the signals shall be fixed on bracketed post, or gantry", with the main line's signal
  higher. IRSEM 7.1.5(b) counts "above the line" as a normal position, alongside the left.
- **Gantries are for exceptional cases.** Railway Board letter No. 2023/Safety(Inquiries)/16/2
  of 12.12.2023:
  - gantries only in "exceptional circumstances" and under special instructions, decided by
    the signal sighting committee;
  - a standard design: RDSO drawing SDO/S&T/Signal Gantry (4 Tracks)/1020 of 28.06.2023;
  - signals hung from OHE booms only as a last resort;
  - "extreme left/right" signals only where neither relocation nor a gantry is feasible.
- **Offset brackets.** IRSEM 22.3.1 allows offset brackets where OHE masts spoil the view, and
  22.3.4(c) mounts a signal on an offset bracket where a portal's drop arm stands in rear of it.
- **Where a gantry's heads hang.** The IRSEM annexure sketch of a gantry signal (Eastern Central
  Railway) shows the head hanging **between two tracks**, about 2.3-2.4 m from each track
  centre, its bottom **4.8 m over rail**. It is not over a track, where the OHE runs.
- **Height over the line.** The contact wire is normally 5.60 m over rail (IRSEM 22.2.5). Foot
  bridges over 25 kV lines are at least 6250 mm (SOD, as quoted in IRICEN's notes).
- **Heads that share a post.** Where several shunt signals share one post, the topmost applies
  to the extreme left line, and so on (IRISET S1 7.3(c)). Where lines converge, IRSEM 7.1.17(b)
  says "the signals shall be fixed on separate posts" unless special instructions say otherwise.

### Starters, number plates

- **Starters.** IRSEM 7.1.14(c): one starter for each converging line, "so placed as to protect
  the adjacent running line or lines". That is about where the starter stands along the line,
  not across it. No source found sets a rule for starters on platforms, or for widening track
  centres to make room for a post. Station-yard track centres are 4265 mm on existing works and
  5300 mm on new works (SOD).
- **Number plates.** A signal number plate is black on white, retro-reflective (IRSEM
  19.2.2(e),(i)), 230 x 153 mm with 100 mm characters (drawing 19-D10, sheets 6-7). No source
  says where on the post it goes.

## What the game does (`game/signal_post_place.gd`)

Each signal gets one placement, decided in this order. Distances are from track centres, and
heights are over rail level (the graph's track reference plus 0.5 m).

1. **Left post.** The post stands **2.9 m to the left** of its own road and is clear of every
   track by 2.9 m (2.36 m plus half the 1.01 m backplate, whose foot is 4.04 m over rail). This
   is the normal IR position (7.1.5(b)), close to drawing 22-D4's 2844 mm.
2. **Left tall post.** Where the left six-foot is 5.3-5.8 m wide, the post stands **2.65 m to
   the left** and its head is raised 0.5 m. The backplate's foot is then 4.53 m over rail, as in
   drawing 22-D4's 4550 mm, so only the post and its ladder need 2.36 m (2.65 m with the
   ladder's half-width).
3. **Group on posts.** Same-direction signals side by side across parallel roads (starters,
   homes) where one has no room on its left keep posts when each has a left post, or when one
   alone stands on its right with the arrow. This is worked out left to right.
4. **Gantry.** Otherwise one gantry spans the group's roads, and every head of the group hangs
   from it **to the left of its own road**, in the six-foot, as in the annexure sketch:
   - Each head's foot is 5.04 m over rail. Its number plate (and arrow) hang under it and stay
     above 4.42 m.
   - Each head stands at least 2.1 m from every track centre (the SOD's 1.6 m above 4.61 m plus
     half the backplate) and is never nearer another road than its own.
   - Where a road's left six-foot is too narrow even for that (roads closing in: 3.3-3.8 m at
     LDY, MDKI and MNUR), or the neighbour's head already hangs there, the head hangs on the
     **right** of its road with the arrow. Left to right, each head takes its left place first.
   - The beam's underside is 7.6 m over rail, at least 0.7 m over the catenary (6.6 m at
     supports, 6.9 m at overlaps). The beam stands behind the heads, from 0.3 to 1.0 m beyond
     them along the road, with a walkway and hand rail on top.
   - The lattice uprights stand on concrete blocks, 2.9 m clear of every track and of other
     signals' posts, and at least 1.25 m beyond the outermost head.
   - The first signal of the group by id builds the structure. Every head hangs on the beam's
     line, square across that signal's road.
5. **Right post with the arrow.** A signal standing alone whose left has no room gets a post
   2.9 m (or 2.65 m tall) to the **right**. The post is clear of every track, nearer its own
   road than any other, and on no other signal's place.
   - It carries IRSEM drawing 19-D10's arrow marker, pointing left to its road: a red
     retro-reflective plate with a white arrow, directly **under the signal unit**, facing the
     driver.
   - The plate is drawn as wide as the game's number plate (0.5 x 0.236 m, 1.8 times real).
   - At night it is dark until a headlight finds it (the speed boards' sheeting,
     `game/shaders/speed_board_plate.gdshader`).
6. **Bracket.** A signal standing alone with no room for a post on either side hangs its head
   to the left of its road (else to its right, with the arrow) at gantry height. An arm
   carries it from a post at the nearest clear place (IRSEM 22.3.1 and 22.3.4(c) offset
   brackets; IRISET's "bracketed post").
   - An arm longer than 6.5 m becomes a signal bridge for the one head, with an upright each
     side, as the overhead line's own portals beyond 6.5 m.
   - Where no second upright fits within 12 m, the arm stays a cantilever with a tie from the
     post's top: KYJ-N1 and KYJ-N3 at Kayamkulam's relaid north end, about 10 m over two roads.

In every placement:
- **No two heads, posts or uprights stand within 1.2 m of each other** in plan.
- **A right-side head always carries the arrow.**
- **Room is measured over the whole post, not only at its centre.** That is the length a post
  takes along the road, its head in front and its ladder 0.6 m behind. Where roads converge,
  the room 0.6 m along is less than at the post: TCR_OLR_U0-H's ladder.
- **Every head and structure is clear of every track's gauge** (`docs/lineside-clearance.md`).
- **The decision is deterministic.** It runs once on a pool thread, like the old sides
  (`game/geographic_world.gd _place_signals`).
- **Only the drawing changes.** The sealed simulation data (edge, s) is not touched.

The drawing is `game/signal_mount.gd`, used by `game/world_view.gd _build_signal`:
- the post or the hangers;
- the head (`game/signal_asset.gd`, with no ladder when hung);
- the number plate and the arrow;
- the structure, one mesh in two surfaces (galvanised steel and concrete).

## What it gives (7 December 2026, the whole map)

`tools/survey_signal_posts.gd` (10 s headless; `--list`, `--at=TUVR,HAD`) on 2,004 signals:

| Placement | Signals |
|---|---|
| Left post | 1,732 |
| Left tall post | 142 |
| Right post with the arrow | 46 |
| Hung from a gantry | 76, on 21 gantries |
| Bracket | 8 |

- **Gantries:**
  - TUVR, HAD, KJKD, MAKM, OTP, PLL, PRND, LDY, MDKI and MNUR (one or both ends);
  - STKT's north end;
  - the ERS and SRR depot exits.
- **Right-hand heads with the arrow on gantries:** LDY-S1, LDY-N4, MDKI-N1, MDKI-N2, MDKI-N4,
  MDKI-S3, MNUR-S1 and the depot exits.
- **Violations: 0.** Every head is beside its own line (left, or right with the arrow) or hung
  left of it, none is nearer another line than its own, no two stand within 1.2 m, and every
  post and upright is clear of every track.
- **Gauge, vertex by vertex** (`tools/survey_lineside_clearance.gd --kinds=signal`, the
  streamer's own builder, 8.2 million vertices): **0 in any gauge**.
- **Before** (the first rule): 43 pairs of posts stood inside each other, and many signals
  stood on the right of their road with no arrow.

Pictures are in `.local/sigsite/`:
- TUVR from each road's cab: `TUVR_P*_830-0730-cab25/cab60`;
- `save3-cab.png` and `save3-headout.png`, the user's save: K1's S3 green, S1 and S2 red beside
  it;
- HAD, MDKI and KJKD gantries;
- ALLP and MDKI arrows close up (`*-cab12`);
- KYJ's cantilever;
- the same places at 22:00.

## Where practice varies, and the calls made

- **Gantry before several right-hand posts.** IRSEM ranks "above the line" with the left side,
  and the right side as the exception. The Board's 2023 letter treats gantries as exceptional
  too. Where a station's starters stand side by side and more than one would need the right side
  (or one has no post at all), the game puts all of them on one gantry, each head left of its
  road where there is room. One row of heads in road order is the clearest reading for a driver
  (IRSEM 7.1.5(d)(ii)). One right-hand post with its arrow among left posts is kept: ALLP, CBE,
  ERS, KZT, NYY, PGT, PTJ, SRTL, TCR, TVC and WRA.
- **The arrow plate's colour.** The 19.2.1 text says a white background; drawing 19-D10 says red
  with a white arrow. The game follows the drawing.
- **The arrow's place** is not prescribed. It goes under the head, where the driver is already
  looking. On a hung head it goes under the number plate.
- **Head height on gantries.** The annexure sketch has the head's bottom at 4.8 m. The game's
  heads hang at 5.04 m so their number plate and arrow fit under them above 4.42 m.
- **New-works gauge.** The game uses the new-works clearances everywhere. On existing works IR
  allows 2135 mm, which would let posts into the 4.5 m six-foots the game must bridge instead.
- **Main line heads higher** (IRISET S1 6.2(b), for diverging homes): not done. The game's data
  does not mark which road is the main line, and all heads on a gantry hang at one height.
- **A junction's route indicator** on a hung head rises in front of the gantry's beam (HAD,
  MDKI). The beam is behind the heads, so they do not meet.
- **OHE masts.** IRSEM 22.3.1(a) keeps OHE masts 30 m in front of a signal and 10 m beyond it.
  The game's overhead line does not know where signals stand, so a mast can be near a gantry.
  Not changed here.

## Sources

Read directly:
- IRSEM 2021, chapter 7 (text): https://mycbt.in/storage/documents/71hM8iUmGTUTOOheMx8bxsgmQXnxDtm0O2st5Daq.pdf
  (7.1.5, 7.1.14, 7.1.17)
- IRSEM drawing 19-D10 (markers; sheet 8 is the arrow marker), Agra Division S&T:
  https://drive.google.com/file/d/1IAuN-VjUd4s2r3ZyqemJgjz7LfoBOwvW/view
- IRISET S1, Basics of Signal Engineering (2009): https://cse.iitkgp.ac.in/~chitta/CRR/sigDocs/S1-basics.pdf
  (6.1, 6.2(b), 7.3(c), 7.15)

Read on page scans, which cannot be searched as text:
- IRSEM 2021, chapters 16-22: https://online.fliphtml5.com/aecqp/xxzj/ (19.2.1, 19.2.2,
  22.2.4-22.2.7, 22.3.1-22.3.4, drawing 22-D4, the gantry annexure sketch)
- IRSEM 2021, appendix II drawings: https://online.fliphtml5.com/aecqp/jyrb/
- Railway Board letter 2023/Safety(Inquiries)/16/2 of 12.12.2023 on gantry signals:
  https://drive.google.com/file/d/1B66-ZPor0A79BbKImv8sOsJNuqvRTA8N/view
- Agra Division S&T index: https://sites.google.com/view/agcsignal/technical-contents/signalling-assets/signals
- IRICEN, SOD explained: https://rskr.irimee.in/sites/default/files/SOD-EXPLANATION.pdf
- IRFCA signalling FAQ: https://irfca.org/faq/faq-signal.html

The Railway Board's own copies on indianrailways.gov.in refused connections. Photographs of
Kerala stations were not found.
