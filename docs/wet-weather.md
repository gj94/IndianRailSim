# Wet weather: surfaces, puddles, drips, wet trains

Night of 7-8 December 2026 (the monsoon pass; the user: "Water should form puddles, drip
from platform coverings, coach edges, etc."). Presentation only: nothing here is read by
the railway, the timetable, adhesion or saves. Rain, sky and the weather levels are
`docs/weather.md` (the rain agent's `game/weather_driver.gd`); windscreens and windows are
the glass work; this page is everything that gets wet.

## What drives it
`game/weather_state.gd` (written by the weather driver every frame): `wetness` (surfaces,
rises within a minute or two of rain, dries slowly), `puddles` (standing water, lags
wetness), `rain` (0..1, for ripples and drips), `wind`.

`game/weather_wet.gd` (made by `game/geographic_world.gd` `build()`, so the game and
`tools/look.gd` both have it) turns those into shader globals every frame:

| Global | What |
| --- | --- |
| `weather_wetness` (float) | how wet surfaces are (the driver writes it too; same value) |
| `weather_water` (vec4) | x standing water, y rain rate, zw the floating origin's x, z |
| `weather_lights` (sampler2D, 16 x 3 float) | the light sources wet surfaces reflect (below) |

`TRAIN_GAME_WET=<wetness>,<puddles>,<rain>` overrides the weather for tests and pictures.

Clear weather costs nothing new: every wet block in every shader sits behind
`weather_wetness > 0.0` (a uniform branch), the drips draw no instances, the reflection
list is empty.

## Surfaces (`game/shaders/weather_wet.gdshaderinc`)
Soaked finishes darken by porosity (water fills the pores: soil, laterite, raw concrete
most, granite and cement floors less, paint and metal hardly) and turn glossy:

- **Ground** (`geographic_ground.gdshaderinc`): laterite and sand dark, grass glistening;
  standing water in the cess path and the side drain a few metres out
  (the railway strip's `UV2`), on trodden paths and bare earth and in open low ground (a
  broad noise); a meadow floods as a patchwork among the grass, not a mirror.
- **Roads** (`scenery_road.gdshader`): dark wet asphalt whose grain breaks lamps into
  streaks; puddles along both edges, in the wheel ruts of village lanes, potholes on earth
  and gravel lanes; forecourt asphalt in its dips. Only on level road.
- **Platforms, forecourts, roofs** (`station_surface.gdshader`): the floor under a shed
  stays nearly dry except a band from the coping (rain blowing in, the eaves' drip line,
  passengers) that widens with the rain, about 1 m in a shower to 3 m in a storm; the open ends are wet with puddles along the coping and in
  sagging bays. Sheet roofs: water threads running down the corrugation valleys.
- **Track** (`track_ballast`, `track_concrete`, `track_rail`, `track_shoulder`): ballast
  darker with a film on every stone (glints in a headlight), PSC sleepers soaked darker and
  only softly sheened (porous; glossier they read as white paint under station lamps) with
  water in the rail-seat hollows, rail heads a wet film that keeps a broad bright sheen (a
  true mirror reflected only the black sky and went darker than dry), webs and feet dark
  glossy brown; the cess path slick red-brown with puddles.
- **Walls and buildings** (`station_boundary`, `kerala_station_building`,
  `station_furniture`): lime plaster darkens in runs below the eaves, Mangalore tiles go a
  deep wet red-brown, granite, timber and floors darken and shine; undersides stay dry.
- **Plain scenery materials** (StandardMaterial3D: platform copings and bridges in
  concrete, masonry, painted steel, the overhead line): darker and glossier, from
  `weather_wet.gd` `wet_standard_materials()` when the wetness changes by 2 %.

**Puddles** (`wet_puddle`): three octaves of value noise in world metres plus the floating
origin's phase (exact: the origin is a multiple of 1024 m and every frequency times 1024 is
whole), so puddles stay put when the origin moves. A `gather` bias lifts where water
collects; the threshold falls with `puddles`: none below about .1, low spots first, wide
sheets in a storm. A soaked shore darkens round each. Water: near-mirror roughness, a flat
normal, darker bed. At night the ambient a mirror gets (SDFGI's blurred bounce and the
fog-lit sky, which read as a grey film) is damped so puddles stay black and show the lamps.

**Ripples** (`wet_ripples`): two staggered layers of cells (3 and 4 a metre), one drop
per cell per cycle at its own place and moment; more cells carry drops as the rain gets
heavier, and rings come faster. Faded before the rings get thinner than a pixel (about
15-20 m). A faint film of rings on wet level surfaces outside puddles too.

## Lamps in the wet: the reflections (`game/weather_reflections.gd`)
**The choice:** analytic reflections of a short list of light sources, evaluated only in
the wet surface shaders. Screen-space reflections were tried first (look_wet.gd `--ssr`):
they changed almost nothing at night, because the glow sprites, lamp lenses and signal
lenses are drawn after the opaque pass SSR reads, and the station's real spot lights only
reflect where their downward cones reach the mirror point (a lamp 30 m away has its mirror
point well outside its cone). So:

- Every 0.25 s the node picks the 16 brightest sources as seen from the camera: station
  fittings and lamp posts (`station_lighting.gd` groups; at night), street lights, the lit
  lens of every built signal (by day too, fainter), drawn trains' head and tail lamps.
- They go into `weather_lights` (row 0 position and radius, row 1 radiance, row 2 x the
  night), positions rewritten every frame (trains move, the origin shifts).
- `wet_light_reflections()` adds, for each, a GGX lobe integrated over the source's disc
  (clamped so a mirror shows the lamp at its own brightness) times Fresnel: a puddle shows
  a sharp image that the ripples break up, wet asphalt and platforms the long streaks of a
  night street (GGX stretches them towards the eye at grazing angles by itself), ballast a
  scatter of glints through its normal map, rail heads the signal's colour along them.
- The same reflections on wet trains (`train_wet.gdshaderinc`, `fleet_surface.gdshader`):
  soft sheens of the platform lamps on the film, sharp sparks in the beads.
- A train's own headlight beam: its specular (.25 dry, `train_night_lights.gd`, so dry rail
  heads shine back without glare) rises to 1 when soaked (`wet_beam()`), so the rails and the
  wet bed glisten in it.
- Cost: 16 texel pairs and a few dozen ALU per wet pixel; nothing when dry. The texture is
  uploaded only when the list or a position changes.

## Drips and runoff (`game/weather_drips.gd`, `game/shaders/weather_drip.gdshader`)
Station builders hand over their roof edges while they build
(`game/weather_drip_edges.gd`, behind a mutex: stations build on worker threads), in
route metres, once per edge (a station built again adds nothing):

- `station_platform_civil.gd` `shelters()`: both eaves of every shed piece, falling 5.04 m
  to the floor or about 6.5 m past the coping to the track bed; the big stations' curved
  sheets have gutters, so their eaves only drip and the water pours from the shed corners
  (spouts). `bridge()`: both edges of the footbridge deck.
- `kerala_station_building.gd`: every tiled eave (hip roofs, lean-to verandas falling to
  the platform, porch gables) and the corners where hips pour.
- `station_precinct_view.gd` `tea_shop()`: the front edge of a forecourt tea stall's sheet.
- Coaches and locos: both cantrail gutters and the four corners, and on coaches the drip
  mouldings over the doors near each end, while the train stands or creeps (fading out by
  15 km/h). Sizes from the formation (`ported_train_view.gd`: the model and its pitch) and
  Indian Railways' standard dimensions, so no mesh is visited; other views fall back to the
  car's mesh bounds once per model. A sloping nose has no gutter (`weather_drips.gd` `NOSES`:
  the Vande Bharat's driving car 3.3 m from its cab end, the WAP-5s 2.4-2.6 m): at roof height
  over the nose it poured from the air in front of the windscreen (7 Dec 2026).

Drawn as the rain is (`game/weather_rain_taa.gd`, the rain agent's): subtractive blending of
negated light, which adds the light as `blend_add` would and lowers the colour buffer's alpha,
so the rain's compositor pass lets TAA take this frame's colour there; under TAA a drop that
is somewhere else every frame otherwise fades to almost nothing.

One MultiMesh instance per edge segment (at most 8 m): 48 lanes x 4 drops + a splash per
lane live in one mesh, and the vertex shader moves everything (gravity, the fall to the
ground, the splash after each landing, wind drift). Light rain: a few lanes drip slowly;
heavier rain: more lanes, faster; a downpour: broken streams (up to four drops in flight
per lane). Spouts pour from moderate rain. The amount is the roofs' runoff (`runoff()`): the rain
now, a few seconds behind as it gathers and draining over a minute or two once it stops, however long the ground stays wet. Drops answer the scene's lights from any side (custom `light()`, no N.L): bright
in lamplight at night, faint grey streaks by day; a far drop is kept a pixel and a third wide
(its light shared over the streak) so it glints rather than flickers. Station edges within 48 m are re-picked
every 0.5 s or after 4 m of camera movement (pool 480 segments), coaches within 45 m every
frame (pool 160).

## Wet trains
- **Detailed stock** (ICF, LHB, Vande Bharat, WAP-7: the generated ported shaders): every
  one ends its fragment with `AO = train_ambient_visibility(COLOR.rg);`. In
  `train_occlusion.gdshaderinc` that name is now a macro for `train_wet_visibility()`
  (`train_wet.gdshaderinc`), which also takes the colour, roughness, specular and normal
  written so far. (Godot's preprocessor expands a macro in the whole text, so the original
  function is renamed `train_sky_visibility()`.) Outside only: the baked sky visibility
  (`COLOR.g`, under .45 inside the shell, the bogies and under the frame) masks it, so
  saloons and cabs never get wet. Parts with no bake (white: the WAP-7's gauge faces,
  legends and instrument glass) and the cab's own finishes are named in
  `train_material_finish.gd` `DRY_INSIDE` and set `train_wet_outside = false`. Glass and polished metal (roughness under ~.15) are left to
  the windows' own shaders. Paint darker and deeper in colour, a grimy roof darker still,
  a glossy film running down the sides in moving threads, beads of rain on the sides
  within about 10 m, the threads standing proud of the paint.
- **Other stock** (`fleet_surface.gdshader`: MEMU, gj94 units, plain-colour models): the
  same darkening, threads and clear coat; the running gear stays as it is.
- **Simulated water on the body** (8-9 Dec 2026, from the train water lab,
  `E:/ClaudeWS/train-water-lab`): on every family with a measured side in
  `game/train_body_profiles.gd` (Vande Bharat, ICF, LHB and the gj94 LHB-bodied cars, units,
  locomotives) clear drops bead, run down (back at speed) and leave the body as drops, broken
  streams, an ICF's corner spouts, a unit's rain-strip shedding (`train_body_*.gd`,
  `shaders/train_body_*`; those, `weather_train_water.gd` and `shaders/train_wet.gdshaderinc`
  are the lab's, kept byte-identical: `tools/compare-with-game.ps1 -Copy` in the lab).
  `game/weather_body_water.gd` (game only) dresses the trains near the camera:
  - one simulation per train and simulated shape (a `train_body_water.gd` "leader" under the
    nearest car's model, handed on as the train or the camera moves, never seen itself); cars
    that differ only in what is drawn (holes, doors, glass, lips, rails) share it;
  - every car within 60 m draws copies of the leader's nodes, its parts' too (a locomotive's
    cab fronts and hoods), with the same `body_place`; a car standing the other way round is
    mirrored along its length (its water runs back with the air) and its openings with it;
  - materials: the leader's own for cars of its drawn shape, else a "source" per drawn shape,
    door state and (asymmetric openings only) turn, its slow uniforms carried over at 10 Hz and
    the time since the step every frame; sources are pooled for the next train;
  - cab fronts only on an outer end, trailing spray only on the last car, doors from the
    passengers (sim/passenger_service.gd side), sky light from the game's haze, night from
    day_night;
  - under TAA/FSR 2 every drop and falling-water material has a mark pass made from the
    shader's own code (unshaded, subtractive, alpha 1.5) for `weather_rain_taa.gd`: without it
    TAA blended the drops away;
  - 1/2/3 simulations at once and the drop count by "Other train detail distance".
  A dressed car has meta `train_body_water`: `train_air.w` gets +2 and the body shader leaves
  its own running drops out; `weather_drips.gd` hangs nothing (roof edge, corner spouts, door
  mouldings) from a model with a shape unless its profile has `roof_streams = true`; the
  LHB-bodied ir_ cars have no gutter, and the ICF gutter edge is 1.643 m out, 3.385 m up. Not yet: shelter under platform roofs
  (a car's side under a canopy gets the full rain).
  Known oddity, not the layer's: in `.local/water-game-shots/s_vb_night_open_4m.png` (9 Dec)
  a wide pale column with sharp edges crosses the whole frame, sky to ballast; four reshoots of
  the same view (with the layer, the volumetric fog, the beams and the drips each off) never
  showed it. Most likely a rain streak of the near rain layer passing a few centimetres from the
  eye: the near rain should fade drops that close (`game/weather_rain.gd`, another day).
  Development: `TRAIN_GAME_BODY_WATER_LOG=1` (what is dressed, timings, slow frames and a dump
  of the light and uniforms every 5 s), `TRAIN_GAME_BODY_WATER_DEBUG=solid` (drops red),
  `TRAIN_GAME_BODY_WATER_EYE=car,side,off,up,along,look[,notaa]` (a camera beside a car of your
  train, for close pictures with tools/dev-launch.ps1), `TRAIN_GAME_BODY_WATER_SCRIPT=res://...`
  (a script extending train_body_water.gd for the leaders, e.g. one that times them),
  `TRAIN_GAME_BODY_WATER_OFF=all` or a list of `falls,spray,fronts,drops,marks,beams,drips,volfog`
  (that part not drawn), and an eye field `walk<m/s>` (the eye walks in from 260 m).
- **Road vehicles** (`road_vehicle.gdshader`): paint and glass glossier, tyres darker.

## Tools and tests
- `tools/look_wet.gd`: `tools/look.gd` with `--wet=<w>,<p>,<r>`, `--weather=<preset>`,
  `--ssr`, `--coaches=<model,...>` (a standing rake in its detailed finish beside the
  platform, for wet stock and gutter drips without a timetable), and views `platform`,
  `platform-open`, `platform@<m>`, `forecourt`. The game's levels as `--wet`: light
  0.7,0.05,0.25; medium 0.8,0.38,0.5; heavy 0.9,0.81,0.75; stormy 1,1,1.
- `TRAIN_GAME_WET_AB=<seconds>` (any game run, e.g. through the dev launcher): from then,
  12 rounds of 90 frames with all of this off, then on; prints `WETAB` lines with the median
  GPU ms of each, draw calls, primitives and the worst main-thread ms of each part.
- `tools/check_wet_shaders.gd`: compiles every touched shader and one of each train shader
  text, wet and dry (windowed; look for `SHADER ERROR`).
- `tests/test_wet_weather.gd`: eaves handed over at the right height and kept once, drip
  pool limits and rates by rain, the globals, every train shader through the hook, insides
  kept dry, every wet block behind the dry early-out.

## Direct3D 12 notes (found by the rain agent, 8 Dec 2026)
- `smoothstep` with its edges reversed returned garbage (negative values among it): write
  `1.0 - smoothstep(a, b, x)` with a < b. Checked in every shader here.
- `PROJECTION_MATRIX[1][1]` is negative: take `abs()` before using it as a pixel scale.

- A train's lamp glints in the wet by the way it points (`weather_reflections.gd lamp_facing`):
  in full head on, not at all pointing away. Your own train's headlights, offered regardless,
  laid a white sheet over the wet ballast ahead (7 December 2026).
