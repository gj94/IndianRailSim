# Rank lineside growth (5 December 2026)

Every photo of the Kerala lines (`docs/trackside-reference.md`) shows the railway's land
as rank grass and weeds 0.6-1.5 m tall right up to the ballast toe, bushes on the banks,
and a worn red-earth path beside the ballast. The game drew a mown lawn with a few tufts
and a narrow, even red strip. This note is what changed, and how it stays inside the
graphics card's budget (the user plays at 4K, 15-17 ms a frame in the cab): **nothing
new is drawn.** No new draw call, object, material or texture, and fewer triangles; the
same ground and the same grass patches look different.

## The ground: the railway's strip (`geographic_ground.gdshader`)

The ground shader did not know where the railway is. Now every detailed ground vertex
carries it in UV2 (`geographic_scenery_chunk.gd` `_strip_at`, `_strip_uv2_at`,
`_ground_quad`):

- `UV2.x` = signed metres from the middle of the formation, `UV2.y` = half the
  formation's width (outer track centre to outer track centre) + 1000.
- The reference alignment (`geo.segments`) gives the side and the offset; the outer
  tracks either side come from probing the actual running roads
  (`formation_support.nearest`) 25 m out on each side, cached per 8 m of alignment. So
  single lines, double lines with the alignment on one track, and station loops all
  give the distance beyond the outermost track.
- The offset is linear across a straight line, so the 8 m lattice interpolates it
  exactly (an interpolated *distance* would draw 8 m saw-teeth along the line); the 2 m
  shore and earthwork cells interpolate the lattice the same way.
- Beyond 60 m from the alignment `UV2.y` is 0 (no strip) but `UV2.x` keeps its sign, so
  a triangle between a near and a far vertex never interpolates through the line. Far
  tiles carry no UV2 (reads 0: no strip).
- Builder threads only: 65 x 65 alignment queries a tile (per 64 m block only the
  segments that can be nearest; a block wholly beyond the strip takes its nearest
  segment's side) plus a few probes: about 10 ms a tile, 80 ms at the worst junction
  tile (measured under load). `TRAIN_GAME_STRIP_DEBUG=1` prints `STRIP tile <origin> <ms>`.

From `r` = metres beyond the outer track centre the shader draws, in the branch that
only strip pixels take (one extra noise fetch there; the path's width comes from noise
already sampled):

- **The worn path.** Trodden murram in the cess shoulder's own colour
  (`track_shoulder.gdshader` `cess_soil`), from the shoulder's edge (about 3.3 m) out to
  3.3 + 0.15..2.9 m: wide where people walk, a ragged strip elsewhere; each side has
  its own noise, so usually one side is the footpath. Edges broken at 0.5-3 m scale.
- **Rank growth** to 16 m, fading out by 30 m (about the railway boundary): the lawn's
  green desaturated and darkened, drifts of yellowing grass and straw, dark shade in
  the clumps at 1-3 m scale, far fewer bald patches. Not under the garden canopy (the
  understorey keeps its own look). Banks and cut faces take the same growth colour.

## The grass patches (`coastal_groundcover.gd`)

Three quarters of the lawn's blades (`RANK_SHARE`; 864 / 216 / 54 triangles at the three
detail levels, were 1152 / 288 / 72), 3 triangles a blade, the same
2.8 m placement grid and clearance (`coastal_vegetation.gd`, unchanged). Each patch is
now four tussocks of tall arching blades plus a broad-leaved weed:

- tussocks 0.4-0.85 m (the patch's own .6-1.4 vertical scale takes them to about
  1.2 m, seed stalks to 1.5 m), blades fountaining out of the clump, 1.0-2.5 cm wide
  (rank guinea and elephant grass, not lawn), each tussock its own tone from deep green
  to yellowing and straw, dark at the foot;
- a quarter of the blades short (0.22-0.5 m) between the tussocks;
- one Chromolaena-like weed: broad leaves in whorls up a stem, the commonest lineside
  shrub-weed in Kerala;
- every detail level keeps every tussock (blade i belongs to tussock i % 5), so the
  hand-overs at 50 and 90 m keep the same clumps.

The footprint stays inside 1.9 m of the patch centre (was 1.9 m), so the clearance
checks hold: the track's structure gauge (3.15 m round every track centre plus the
patch's 2 m), signals and speed boards. Km posts stand at 3.0-3.6 m from the track
centre, inside the line of sight from the cab; grass starts beyond them.

`TRAIN_GAME_OLD_LINESIDE=1` draws the old lawn patch and no strip, for paired
measurements with the same build (`.local/night2/grass/ab.ps1`).

## Cost

Measured with `tools/look.gd --gpu --aa` at 1600x900 (see the night's notes for the
numbers): the first version (same triangles, taller grass) measured +0.2 ms GPU (+3-5%) in paired
runs at grass-heavy cab views; so the patch now has a quarter fewer blades (primitives
-1.5 to -2.6% in the cab views) and the strip one noise fetch less. Draw calls are
identical. Numbers in `.local/night2/grass/NOTES.md`.

## Not done / left

- The town railway strip has no grass patches: `coastal_vegetation.gd` plants none in
  town land-cover cells (6-8), and adding them costs triangles (about +6% primitives
  in a town cab view). The ground's rank colour and the path reach there.
- The cess tufts beside the ballast (`lineside_furniture_view.gd` `_build_cess`) are
  built on the main thread and were left alone.
- Shrub and reed models (`shrub`, `reeds` glb) are unchanged.
- **Road surfaces:** `geographic_scenery_chunk.gd` changed (ground UV2 only; no height,
  road, railway or precinct geometry moved). Regenerate them once with the rest of the
  night's changes as the main session plans.
