# Night

How the railway looks after dark, and why (night pass, 5 December 2026). The
reference is cab-view night footage of electric trains in Kerala: a long narrow
beam down the track, rails, sleepers and ballast shining in it, boards and signal
posts flashing back, the nearest lineside catching a little spill, the country
beyond black, and other trains' headlights seen as dazzling points from far off.

## The headlight (`game/train_night_lights.gd`)
Two spot lights per lit cab end, as before, but shaped differently:

- **Main beam**: a 12 degree cone (half angle) dipped 0.7 degrees, shaped by a
  projector image made once at start (`_beam_pattern`, 64 x 64): a hot core under
  2 degrees either side of the axis, a faint shoulder to 5, a cut-off about 1.5
  degrees above the axis (nothing climbs the trees) and less light into the near
  ground. Energy 105 bright, 35 dim (was 42 / 14 over a 34 degree cone). Specular
  .25, so the rail heads shine back.
- **Flood**: 40 degree half angle dipped 38 degrees, so its top edge is about level
  with the lamp and it never reaches the tree crowns; range 75 m; a soft, centre
  weighted cone (`spot_angle_attenuation` 5.0). Energy 13. No shadow.

Godot 4.7 quirks found on the way (both checked in small test scenes):
- A spot light's **projector only lights anything while the light casts a
  shadow**. With no shadow the lamp gives no light at all. So the projector is on
  only when the beam casts its shadow: at night (`night > .3`) and within 140 m of
  the camera (the shadow's own fade distance). Otherwise the beam is a plain
  5 degree cone (`_shape`, `set_near`; the train view checks the distance of its
  lit lamp once a frame).
- `spot_angle_attenuation` works the other way round from the docs' wording: a
  **larger value gives a softer, centre-weighted cone**; at .2 the edge is a hard
  line.

Retro-reflective boards (`game/shaders/speed_board_plate.gdshader`) answer any
non-directional light near the eye, so they still flash back in the narrower beam.

## Train lamps seen from outside (`game/shaders/train_lamp_glare.gdshader`)
One additive, camera-facing, depth-tested sprite shader for:
- the headlight's glare on a drawn train (the `HeadlightGlare` child of the lamp),
- the red tail lamp on the outer end of the last vehicle (`tail_lamp`, shown by
  `game/ported_train_view.gd`; flashes about once a second, as IR LED tail lamps do),
- the lamps of trains too far away to be drawn (`game/far_train_lights.gd`).

The sprite keeps at least 22 px (tail lamp 13 px) on screen at night and dims with
distance instead of shrinking away; it is brightest head-on and nothing from behind.
A lamp beyond the camera's far plane is drawn at 97 % of it along its own line of
sight, the same size on screen. Lamps are dark by day, as the lens always was.

### Far lamps (`game/far_train_lights.gd`)
A node made by `game/day_night.gd` that binds itself to the running game (current
scene's `world`, `train_views`, `wv`). Every 0.5 s it finds the active trains without
a drawn model within 9 km (one track position each); every 0.1 s it places a
headlight and a tail lamp for each of at most 32 of them in one MultiMesh. A train
that gets a model (loads at 3.2 km, `traffic_presentation.gd`) shows its own lamps
with the same shader, so nothing jumps.

Before: an oncoming train's lamp existed only once its model had loaded (3.2 km),
popped in with it, and was a 1.1 m quad with no minimum size: under a pixel beyond
about 0.9 km at 1600 x 900 (about 2 km at 4K); its light faded out at 450-600 m.

## Signals (`game/signal_lens.gdshader`, `game/signal_asset.gd`)
The lens is unshaded, so what shows is its ALBEDO (its EMISSION line does nothing in
unshaded mode). Under the AgX tonemapper a saturated colour goes pale as it
brightens (emissive patches, `.local/night2/night2/agx_probe.png`): red turns orange
above about .8 and salmon by 1.5; yellow and green go pale above about 1.2. The lens
had a 22 % white LED centre at level 1.0, so a red aspect showed an orange-pink
middle at night. At night (`night_k`) the white centre goes and each aspect takes
its own level, where it keeps its colour: green 1.05, yellow 1.1, red .8
(`NIGHT_LEVELS`). By day (night_k = 0) the formula is the old one. Route feathers
keep the defaults (white lamps: level 1 and the white centre). Red is a little less
luminous than before, but red; yellow reads amber, not white-gold.

Not done: the lens takes the depth and volumetric fog like everything else, so a
signal at 1 km is dimmer than at 400 m (still clearly red, amber or green).
`fog_disabled` on a lit-only copy of the shader would fix that, at the cost of a far
lit lens by day standing out of the haze.

## Stations (`game/station_lighting.gd`, `game/shaders/night_point_glow.gdshader`)
Lamp posts on the open platform beyond the shed are now dimmer (4.5) than the
fittings under it (6): pools under the shed, dimmer open ends.

Far glows: every platform fitting and post lamp has a camera-facing additive glow
point out to 2.8 km (one MultiMesh, as before). The old glow (`lamp_glow.gdshader`,
now unused) fell to a sixth of its strength by 1.5 km with a narrow core: about one
dim pixel at 500 m, so a station read dark from a few hundred metres.
`night_point_glow` holds 7.5 px, a broader core, and falls off as (160/d)^.35,
never below .45; the glows come on with the station lamps (fully by mid-twilight).
No real light is added: the pool of real spot lights is unchanged (48, within 210 m).

## Street lights (`game/station_lighting.gd`)
Glow points only (no pole, no light, nothing by day), in the same glow batch, each
with its own colour (instance colour): three quarters cool-white LED (most Kerala
street lights are LED now), a quarter warm sodium. Placed when the railway is built:
- at every level crossing: one by the gate; on 55 % of crossings (village and town
  roads) lamps 16, 48 and 80 m along the road each side, alternating sides; on the
  rest one each side at 22 m;
- along each station forecourt's outer edge and down its access roads (every 30 m).

Not done: street lights along town roads away from stations and crossings. Town
roads are known only to the tile builder (`game/kerala_towns.gd`), where lamps would
go into the tile's own batch.

Note for `tools/look.gd`: it never rebases the coordinate origin, and the glow
batch's bounds reach 100 km either side of it, so in a run with several places far
apart the glows of the later places are culled. Look at one place per run for night
lights.

## Houses and towns: rooms and tube light
3D houses (`game/shaders/night_window.gdshader`): not every room of a lived-in house
is lit: 3 m cells of the house model are dark (about a third) or lit to their own
level.

Town shop-houses and the GDScript-built houses (`scenery_architecture.gdshader`,
glass category): room by room (3.2 m across, a storey high) about a quarter dark,
the rest at their own level (.6 to 1). Building billboards (`scenery_impostor.gdshader`,
window block only) do the same in 3 x 2 cells of the billboard, fewer dark (a fifth,
.7 to 1): a far house is often one cell, and a third dark left whole hillsides black.

About half of the lit rooms are cool-white tube light now (was 17 %), chosen per
room, in all three window shaders, and half the porch lamps
(`residential_lighting.gd` `warmth`).

## Relay huts (not built, `game/trackside_details.gd` is not a lighting file)
A weak warm lamp over the relay hut door would go in `_hut()`, after the door box,
as a small glass-category box in the tile's own batch (it lights with the windows):
`c.batch.box(KIND,o+basis*Vector3(1.34,2.38,.4),Vector3(.05,.08,.20),_c(1,.80,.55,GLASS),basis)`
(GLASS = 4/15, as in `kerala_towns.gd`).

## Tools
- `tools/night_light_count.gd`: `tools/look.gd` with a `LOOKLIGHTS` line after each
  `LOOKGPU` (omni and spot lights on and in view, and how many cast shadows).
- `tools/night_signals.gd`: the same for signals: `--at=sig:<id>`, views with an
  aspect letter (`cab@1000r`, `cab@400y`, `cab@80g`, `cab@80f` = clear with a route
  feather), every signal forced to that aspect; `--list-signals` lists signals with a
  straight last kilometre (running lines are one-way: it walks back against the
  traffic itself).
- `tools/night_trains.gd`: the same with trains: `--train=<stock>` standing at the
  place, `--oncoming=<m>,...` on the other line facing the camera, `--far-only` for
  far lamps alone.
