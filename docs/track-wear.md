# Track wear: the permanent way as the driver sees it (agent track, 10 Dec 2026)

The scenery beside the line was rebuilt on 9-10 December; the track itself, which the
driver stares at for the whole journey, was still one clean grey ballast with a ruled edge,
identical pale sleepers, rails of one colour and a flat cess. This pass makes it look used,
road by road, **in colour only**: nothing moves. Every vertex of the bed, rails, tongues and
crossings, every sleeper, clip, fishplate and stone, and every joint, gap, point and contact
(`game/track_contacts.gd`, the sound's contact metadata) is exactly where it was; a test
builds a turnout with the wear on and off and compares them.

Code: `game/track_wear.gd` (what each road and sleeper looks like, pure functions of the
road's own read-only data), `game/shaders/track_wear.gdshaderinc` (the shared switch and an
arithmetic noise), the wear blocks in `game/shaders/track_ballast.gdshader`,
`track_concrete.gdshader`, `track_rail.gdshader` and `track_shoulder.gdshader`, the colour
plumbing in `game/track_view.gd` (and `game/track_detail.gd` for the distant sleepers), the
mast foot in `game/geographic_ohe_layout.gd` `_mast()`. Test: `tests/test_track_wear.gd`.

**Off switch:** `TRAIN_GAME_NO_TRACK_WEAR=1` (old vertex and instance colours, no UV2 on the
bed, the shaders' `track_wear` uniform at 0, no fouling marks, the old one-piece masts).

## What each road carries

`track_wear.gd` reads only the road's id, line speed, length, end nodes and chainage, so the
chunk workers share nothing (no static tables, no locks; see `docs/thread-audit.md`) and a
chunk built twice looks the same.

| Number | From | Values |
|---|---|---|
| **use** (how much runs over it) | line speed | running lines (60 km/h and over) 1; crossovers (30) .62; loops (35) .42; ladders (25) .30; sidings (15) .10; depot, yard, stabling roads .08 |
| **standing** (where trains wait with brakes on and drip oil) | platform roads `<CODE>_P<n>`, the last 300 m into a station | 1 over the middle of a platform road, fading out 260-430 m from its middle; up to .35 on the approach |
| **switch grease** | the switch's toe and heel (`track_contacts.gd` junctions) | 1 from just ahead of the toe to the heel, fading 2 m past it |
| **seed** per sleeper | road id and position, integer-mixed | 0..1, stable |
| **chainage** | the road's chainage (UV2.x on the bed) | metres along the route, so long stretches line up across a double line and never follow the floating origin |

The bed carries `COLOR = (use, standing, grease, side)` and `UV2 = (chainage, road seed)`;
alpha `side` is 0 on a side where the bed runs on into a neighbouring track's (no toe or cess
there). Sleepers carry `(tone, use, seed, standing*.6 or 1 on a slide-chair bearer)` instead
of a grey tone. Rails carry `(running-surface mask, use, standing)`.

## What it looks like

**Ballast** (`track_ballast.gdshader`)
- Lengths of 50-150 m along the chainage: on running lines some are freshly screened, paler
  grey-white granite; others fouled darker and browner with fines and laterite dust. Loops,
  sidings and platform roads are fouled all through.
- The four-foot darkens with brake-block dust and oil in drips along it, a little on every
  road and most where trains stand (platform roads), less on the approach.
- Round the rails of a switch, black grease from the slide chairs.
- The toe: the stones sink into the cess dust along a ragged edge (two noise scales), instead
  of the ruled line where the slope met the cess.
- Weeds through the stones on loops, ladders and sidings: small scattered tufts with soft
  broken edges, dull olive and dry brown (hue 76-90, saturation about .4, value about .35,
  as the verge's greens), thickest on the shoulder and thinning towards the rails; only in
  the cribs (masked off every sleeper by the road's s and the sleeper pitch) and off the rail
  feet; hardly any over the middle of a platform road; a few at the toe of a running line,
  never in its crib. (First version, fixed the same morning: yellow-green blotches painted
  flat across sleepers and ballast.)

**Cess** (`track_shoulder.gdshader`): the spilled ballast frays into the path in tongues, and
single stones lie out on the cess. In metres along the road, never the origin.

**Sleepers** (`track_concrete.gdshader`)
- One in thirty a recent replacement, paler and clean; one in twenty-five with a hair crack
  across the crown inside a rail seat; a tone of its own (+-10 %) for each.
- Brake dust down the middle, brown-black, light on the open line and heavy on platform roads;
  an irregular oil stain on about a third of the sleepers where trains stand.
- Shadows under each ERC clip and under the rail foot on the pad.
- Slide-chair bearers in a switch: black, glossy grease round the chairs.
- More laterite dust film on loop and siding sleepers.

**Rails** (`track_rail.gdshader`)
- The polished running band is the middle of the head (about 25-35 mm of the 72 mm head),
  as bright as the road is used: running lines bright, loops half, sidings rusted over.
- Webs and feet: fresh orange rust where little runs, dark brown under brake dust on the
  running lines and at platforms, in lengths along the rail. Switch tongues take their road's
  use too.
- The existing wet shine (the weather uniforms) now follows the band: a bright film on a used
  head, dull on a rusty siding head.

**Turnouts** (`track_view.gd`): already drawn and unchanged: the switch tongues, stretcher,
drive and detection rods, the electric point machine on extended bearers with its cable duct
and earth strap, slide chairs, check rails and the cast crossing. Added: the **fouling mark**,
a small white-painted concrete block with a black cap midway between the two roads where
their centres are 4265 mm apart (`fouling_point()`; its top 80 mm under the rail top), drawn
in the point machine's own batch (no draw call); slide-chair grease (above). Point rodding
is not drawn because the machines are electric (no mechanical rodding runs).

**OHE masts** (`geographic_ohe_layout.gd` `_mast()`): the galvanising has gone rust-brown
over the foot (0.45-0.9 m, varying mast to mast) and a dull grey band above it. Number plates,
anchor masts with balance-weight stacks and their guide tubes already existed.

## Cost

Measured with `tools/look.gd --gpu` at 1600x900 (TUVR, between EZP and TUVR, the TUVR
loop and the TUVR points), before and after; see the table in "Measured" below.

Shader work per pixel (the ballast and sleepers cover a large share of the cab view):

| Shader | Added texture lookups | Added arithmetic noise |
|---|---|---|
| ballast | 2 (the bed's own roughness map, the world's noise texture: no new texture) | 2 one-dimensional value noises |
| cess | 2 (its own noise texture) | 0 |
| sleepers | 0 | 0 (hash from the instance colour) |
| rails | 0 | 1 value noise |

No new textures, no new materials, no new draw calls; the fouling marks add 24 triangles
per switch and the mast feet 72 per mast (its three parts in three lengths each).

## Measured

`tools/look.gd --gpu`, 1600x900, cab views, 10 Dec (other agents rendering at the same time,
so only draw calls and primitives are comparable; GPU ms must be taken on a quiet PC with
`TRAIN_GAME_NO_TRACK_WEAR=1` against the default):

| View | Draws before / after | Primitives before / after |
|---|---|---|
| between EZP and TUVR, 12:00 | 2971 / 2971 | 13,385,570 / 13,388,954 (+3.4 k) |
| TUVR platform road, 12:00 | 3358 / 3358 | 6,805,432 / 6,811,480 (+6.0 k) |
| TUVR loop (P3), 12:00 | 3370 / 3370 | 7,071,947 / 7,077,995 (+6.0 k) |
| TUVR, 22:00 | 3747 / 3747 | 11,390,634 / 11,395,962 (+5.3 k) |
| TUVR points (P3 toe, from the lead), 12:00 | 3465 / 3465-3475 | 8,223,994 / 8,229,826-8,238,922 (+6-15 k) |

The added primitives are the mast feet (two more boxes per mast part) and the fouling marks.
The points view varied by 10 draws between two identical "after" runs (streaming); the
track itself adds none.

With `TRAIN_GAME_NO_TRACK_WEAR=1` the same views give exactly the old primitive counts
(6,805,432 at TUVR, 7,071,947 on the loop, 11,390,634 at night) and pictures within the
run-to-run noise of the old ones (mean difference 0.3-1.7 of 255 at the stations, against
3.2-7.8 with the wear on).

## Pictures

`.local/night/track/best/` (before above, after below, the same camera):
`1-plain-line.png`, `2-station-platform-roads.png`, `3-loop.png`, `4-turnout.png`,
`5-night-station.png`. Full frames in `before/` and `after3/`. **Not taken:** the rain
picture through the dev launcher: with four agents rendering, the journey's scenery was
still loading after the launcher's 240 s limit and it photographed the loading screen.

## Rebuild / check

- Tests: `--filter=track_wear` (7), and `track` (65), `lineside_clearance` (11), `ohe` (20),
  `ride_profiles` (11) and `audio_cost` (5), which build the contact layout; all pass.
  `--filter=contact`, `points` and `switch` match no test file.
- Shaders: `tools/check_wet_shaders.gd` compiles every track shader with a renderer.
- Look: `tools/look.gd -- --at="between:EZP-TUVR;TUVR;edge:TUVR_P3:520" --views=cab`;
  compare with `TRAIN_GAME_NO_TRACK_WEAR=1`.

## What to playtest

- Drive K1 out of Aroor: platform roads darker in the four-foot, with oil on the sleepers;
  the loop beside the platform weedier and its rails rustier than the main.
- The open line: lengths of paler fresh ballast and browner fouled ballast; the edge of the
  ballast against the cess no longer a ruled line.
- Points: grease round the switch, the white fouling mark between the roads.
- Rain (dev launcher `--dev-weather=heavy`): the main line's rail heads shine, siding heads stay dull.
- Anything that flickers or swims at speed (the weed clusters and the stretch noise are in
  road metres and should hold still).
