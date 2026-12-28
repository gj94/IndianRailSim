# Model-to-billboard hand-over (4 December 2026)

Trees and houses near the line are full models; farther off each is one card showing a
baked picture of it (a billboard). This note is how one hands over to the other.

## What was wrong

The hand-over used Godot's visibility-range fade (`VISIBILITY_RANGE_FADE_SELF`). Our
comments called it a dither. It is not: Godot fades by alpha. While an object is in its
fade band the renderer moves it into the transparent pass
(`render_forward_clustered.cpp`: `fade_alpha < 0.999` forces the alpha pass), and a
material that normally writes depth does not write it there. So for the 10-16 m a batch
of trees spent in a band:

- its trees drew over each other in batch order, not by distance (no depth);
- the model and the billboard of the same trees drew over each other in whatever order
  the sort gave that frame;
- it had no ambient occlusion and no depth pre-pass, so its lighting changed;
- the billboard shader sets `ALPHA`, which replaces the engine's fade value, so the
  billboard never faded at all: it was fully there for the whole band.

That is the flicker on lineside trees as they changed between billboard and model. It
was the same on every renderer.

## What happens now (`game/scenery_lod.gd`)

Nothing that hands over fades through the engine, so nothing leaves the opaque pass.

- **Model levels** (`Lod.level`): a tree's LOD0/LOD1/LOD2 and a house's model switch
  outright, with 2 m of hysteresis so a level does not chatter at its distance. Between two levels the ranges
  overlap by up to 1 m (`Lod.joined`): the engine shows a hidden node only once it is its margin inside its range, so
  with a plain margin a batch first seen right at a joint had no level drawn at all.
- **Billboard** (`Lod.billboard`, `Lod.hand_over`): appears tree by tree over 12 m of
  that tree's own distance from the eye, through a fixed screen pattern in
  `scenery_impostor.gdshader`. Each billboard carries its batch's model end and reach
  in the MultiMesh's per-instance data, and the shader reads the player's distance
  factors from the `detail_hand_over` shader global. (The first version used an
  instance uniform on each batch: Godot allows those on about 4,000 objects, the map
  has more billboard batches, and the rest logged "Too many instances using shader
  instance variables" and got no hand-over.) While the model may
  still stand, the billboard is drawn a crown's radius nearer the eye at the same place
  on screen, so it covers the model rather than cutting through its middle.
- A model batch is measured from its centre and goes all at once; its trees stand up to
  `reach` (at most about 45 m) nearer or farther than that. The billboard of every tree
  is whole before the batch can go: `whole = model end - hysteresis - reach`. A tree
  therefore becomes a billboard at about 150-175 m (lineside trees, model end 190 m),
  the same for every tree, instead of anywhere between 145 and 235 m by batch.
- A short-range kind (banana clumps at 85 m, the older broadleaf trees at 75 m) would
  then show billboards from 40 m, where their flatness shows. Its batches keep their
  models until their nearest plant is at the kind's own range (`Lod.model_end`): no
  plant turns into a billboard nearer than its range, or 110 m, whichever is less.
- The vegetation and building distance settings move the hand-over with the model
  (`graphics_options.gd` sets the shader global in `apply`, and each billboard batch's
  own start in `apply_geometry`).
- The trees of `game/tree_models.gd` have no model batches in a tile any more: `game/near_trees.gd` makes the near ones as the
  camera comes (`docs/trees.md`), and the tile holds their billboards alone. The hand-over is the same. A second shader global,
  `near_trees_radius`, says how far out every model is made. Beyond it the billboards show, however near: only for some frames
  after a jump of the camera.
- Kinds with no billboard (rice tufts, grass, small furniture) still fade out through
  the engine at the end of their range: small, soft, and a hard edge would show.

- The pattern: with a temporal anti-aliasing (TAA, or FSR 2) the band in the
  `detail_hand_over` global is negative and the billboard's pattern moves every frame
  (`scenery_lod.gd` `set_distance` reads the viewport once the settings are applied),
  so the anti-aliasing blends it into a cross-fade; a pattern fixed to the screen
  stayed a faint screen door the crown slid behind. With no temporal AA the pattern
  stays fixed (a moving one would sparkle).

## Tree looks across the hand-over (5 December 2026)

- Coconut fronds (`scenery_frond.gdshader`, set in `scenery_library.gd` `tune_mesh`):
  each 6 cm leaflet is widened across its screen direction to about a pixel beyond
  ~40 m. Sub-pixel leaflets made the crowns half transparent and smeared against the
  sky under TAA.
- Billboards and the scanned broadleaf leaves (rain tree, mango, `tree_small_02`)
  take no sun shadows: their level leaf layers shadowed each other through a shadow
  map coarser than a leaf (dark horizontal streaks), and on a flat card the casters'
  bands lay across the picture. Broadleaf leaves and their billboards also lean the
  normal out of the crown (`crown_share` .6), so leaf layers do not read as stripes.
- Billboard normals face the eye (the bake stored leaf fronts seen from behind).
- The banana billboard keeps its true colour and takes the model's waxy blade
  response (roughness .51, specular .5): the model read pale beside a flat green card.

Tests: `tests/test_detail_hand_over.gd`. To see it in motion:
`tools/look.gd -- --at=between:KYJ-OCR --views=cab --aa --film=120`.
