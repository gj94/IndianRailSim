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

## The ground water map (`game/weather_ground.gd`, 9 Dec 2026)
The overnight "land and stations in changing weather" work (the user: wetness should "depend
on a combination of rain intensity, duration, terrain topology"). Before it every surface in
view was equally wet (the camera's one number). Now a worker keeps, place by place round the
camera, what the rain that fell THERE has done, and every shader reads it through
`game/shaders/weather_ground.gdshaderinc` (its header is the reference; `weather_wet.gdshaderinc`
includes it):

| Channel | What | Rates |
| --- | --- | --- |
| r film | the surface's wetness | the first tenth of a millimetre of rain (heavy 15 s, light 3 min, a drizzle 8 min); dries e-folding 12 min on an overcast day, 7 in sun, 25 at night, slower on soaked soil and where water stands; a drizzle wets part way |
| g soil | saturation | e-folding 25 min at rain 1 (slower in lighter rain); dries 3.5 h overcast, 2 h sunny, 8 h at night |
| b standing water | the supply to stand or run | fills from the rain that cannot soak in (by its rate: next section; a quarter of it on dry ground: laterite and compacted ground shed a heavy shower at once; all of it saturated) over 4 min at rain 1; drains 15 min (dry soil) .. 75 min (saturated) |
| a rain now | at that place | |

What the model gives (tests/test_weather_ground.gd; film / soil / water): a 10-minute heavy
shower on dry ground .92 / .27 / .33 (a quarter of an hour later .37 / .25 / .20); an hour of
steady rain .85 / .70 / .67; three hours of downpour .96 / 1 / .94; an hour after the steady hour,
by day, .04 / .53 / .21 (at night wetter). (Medium and light rain since 28 December: next section.)

**Maps.** A near map of 128 x 128 texels of 64 m (8 km) and a far one of 64 x 64 of 1024 m
(65 km), RGBA8, on a fixed lattice of the field's frame (`weather_ground_map`, `_far`, their
`_frame`s: centre in scene coordinates, 1 / size, w = anything wet anywhere). The near map is
stepped from `WeatherField.grid()` every 0.5 s of play, the far every 4 s; when the camera has
gone 18 % of a map from its centre it shifts by whole texels and only the new strips are
replayed. A first map, a time skip (15 min or more) or a jump replays the last six hours (15,
5 and 1 minute steps, the rain over a step the mean of its ends). Beyond the maps, and with a
fixed level, every place has `weather_ground_here` (the camera's: wetness, soil, puddles, rain
as R119 had them). A change of weather drops the map and makes the new one; a running sampling
is let finish on its worker, never waited for.

**The shape of the land** (`game/weather_ground_land.gd`): from the terrain as drawn (the 32 m
DEM tiles, the micro-relief, and within 70 m of the railway its earthworks as
`GeographicData.ground_at` grades them), a near map of 256 x 8 m (2 km) and a far one of 256 x 64
m (16 km, the DEM alone): gather (hollows at 16 / 48 / 160 m near, 128 m / 384 m / 1.3 km far;
flats; slopes shed), flow (D8 accumulation, log area 200 m^2 .. 1 km^2, the far map's beyond the
near map's edge) and the downhill direction x sqrt(slope). The railway: the formation -0.85,
a cutting's side drains up to +0.95, an embankment's toe +0.6, under a bridge +0.45. Worked
out again (heights kept) when the camera has gone a quarter of a map: 0.3-0.7 s on a worker.

**On surfaces.** `wet_puddle` takes its amount from the map's standing water at that place and
adds `land_gather` to the caller's `gather` (none on slopes over about 1 in 5); puddles start in
the low spots, grow outward, join into sheets over .8 and shrink back the same way. Rings and
rain on open water (`wet_ripples*`, `wet_rain_on_water`) take the rain at that place, in the
proportion the caller asked of the camera's. The splash probe (`weather_rain_splash.gdshader`)
reads the same: splashes only where the map's water stands by the land's shape, and never on
the track bed (its track test stays).

**The sun** (`weather_sun`: xyz towards the sun, w the direct sun at the camera 0..1, from
`game/day_night.gd`'s sun as it lights the scene, so 0 at night and under a storm). The map's
film dries by it in the live steps (sun 7 min, overcast 12, night 25); `weather_sunlit(normal)`
and `ground_wetness_lit(xz, gather, normal)` let a surface dry sun-side first; AIR uses it for
steam and the rainbow.

**Graphics presets.** There is no weather key in the options: `weather_detail` (global, and
`WeatherGround.detail`) is 0 Performance, .5 Balanced, 1 High, 1.5 Epic, read from the options'
mesh detail that the presets set; the weather's dear parts draw only at `weather_detail >= 1.0`
or scale by it.

**Jumps and pictures.** A jump of the railway clock up to 15 minutes is stepped through a
minute at a time (the rain at each step's ends), longer ones replay the history; a change of
weather or a jump of the camera beyond the map replays it. `WeatherGround.map_ready` (static) is
true once what the shaders read holds the field's history at the camera's place and the clock
now (within 5 s) and the land maps cover the camera; picture tools wait for it (a `GROUNDREADY`
line is printed when it comes, and every change with `TRAIN_GAME_GROUND_LOG`). The wet node's
`override` (TRAIN_GAME_WET, `tools/look_wet.gd --wet`) is read every frame. A tool's stand-in
game (a root node with `world` and `cam`) is found by itself.

**Code.** `WeatherGround.at(scene_xz) -> Color(film, soil, water, rain)` and
`WeatherGround.land_at(scene_xz) -> Vector4(gather, flow, downhill x slope)`, any thread, from
the last published maps. `TRAIN_GAME_GROUND_LOG=<s>` prints costs and the values at the camera.

### Each strength of rain has its own pace and its own end (28 December 2026)
The user: "improving the realism of transition between wetness of the world across rain levels". The
model's numbers over time showed two faults. Light rain and a drizzle had wetted everything within a
minute or two, and two hours of light rain ended in the same flood as heavy rain. Now:

- **The film follows how much has fallen.** The rain in mm an hour (`rain_mm`: drizzle .4, light 1.8,
  medium 7.7, heavy 27, severe 89), and a tenth of a millimetre to darken a surface (our assumption).
- **Only rain the ground cannot take in stands** (`runoff_share`): the rain's rate against what soaks in,
  8 mm an hour into dry ground and 3.5 into soaked. FAO's irrigation manual
  (fao.org/3/s8684e/s8684e0a.htm, fao.org/4/r4082e/r4082e03.htm) calls under 15 low and over 50 high. We
  found no measured rate for a laterite verge in Kerala, so these two are a choice: low, as for trodden
  ground.

| Film / standing water after | 1 min | 5 min | 20 min | 1 h | 2 h |
| --- | --- | --- | --- | --- | --- |
| drizzle (.08) | .07 / 0 | .26 / 0 | .52 / 0 | .57 / 0 | .57 / 0 |
| light (.25) | .22 / 0 | .66 / 0 | .85 / .01 | .85 / .02 | .85 / .07 |
| medium (.5) | .61 / .01 | .85 / .05 | .85 / .18 | .85 / .55 | .85 / .79 |
| heavy (.75) | .89 / .04 | .90 / .16 | .90 / .50 | .90 / .87 | .90 / .92 |
| severe (1) | .99 / .06 | 1 / .25 | 1 / .71 | 1 / .93 | 1 / .95 |

A second shower fills faster: 5 minutes of heavy rain give .16 on dry ground, .36 on ground that had 20
minutes of it 40 minutes ago. The drying times are unchanged. They are estimates by eye: we looked for
measured ones for roads and ballast and found none (only that a dirty ballast bed took about 20 hours to
drain, rosap.ntl.bts.gov/view/dot/94696). The rain's factors are worked out once a step in a table, so
the map's worker takes no longer than before.

## Stages: how the wet builds up and goes (23 Dec 2026)
The user, playing: the weather effects are not "accumulative and satisfactory enough". Time-lapse
pictures from fixed cameras showed two minutes and ninety of heavy rain hardly told apart, for four
reasons: a journey began with all the water there could be; the film, full within seconds, drove
every surface's darkness and gloss; the puddles' line left ten minutes of heavy rain at about two
per cent cover, so the standing water in the map never reached the picture; and puddles were cut to
the film, so they vanished as the stone dried. Now each number of the map has its own look:

| Heavy rain for | film / soil / water | What is seen |
| --- | --- | --- |
| a minute | .89 / .03 / .04 | first drops dark on the dust, blotches joining (`wet_first_drops`), still matt |
| 5 min | .90 / .14 / .17 | dark; a sheen where the film joins (`film_sheet`); water in ruts and drains |
| 10-20 min | .90 / .26-.45 / .30-.52 | puddles in the low spots, then joining; the cess stands in patches; the ballast darkens |
| 40 min | .90 / .70 / .78 | sheets on platforms and roads, brown water along the earth cess |
| 90 min | .90 / .93 / .91 | the low places under brown water, the ballast near black, its toe washed with silt |
| 15 min dry | .51 / .87 / .73 | floors drying in patches round the pools; the sleepers going pale |
| an hour dry | .07 / .70 / .35 | shrunken puddles inside their tide lines and silt (`tide_mark`); pale dry sleepers on dark ballast |
| two hours | 0 / .53 / .11 | the silt, damp soil, the deepest drains |

All surfaces draw their puddles by one curve, `puddle_line(water)` in `weather_ground.gdshaderinc`;
a new one takes it from there. The high mark is remembered through the soil, so no new channel is
needed. On the **track bed** no water stands (the user's rule, `tests/test_land_wet.gd`): its stages are
how dark it is, by the soil and not the film: dulled in minutes, near black after most of an hour,
dark for an hour or two after while the sleepers dry pale on it. Standing water between the tracks
was made and looked at that night and is **off** (`track_water.gdshaderinc`
`TRACK_STANDING_WATER`), for the user to choose by the pictures.
**Splash haze** (`wet_splash_haze`): a downpour's drops burst on stone and asphalt into a thin layer
of spray. Its optical depth is its thickness over the cosine of the view, so the surface draws it
itself: nothing looking down, pale towards a platform's far end. Hard ground only, never the track.
`tools/weather_timelapse.gd` makes the pictures; `tests/test_weather_levels.gd` holds the stages.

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
collects; the threshold falls with the standing water (`puddle_line`): only drains below about .1,
low spots first, wide sheets after an hour. A soaked shore darkens round each. Water: near-mirror roughness, a flat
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

## Stations in the rain (9 Dec 2026, the STATION work)
**Water off roofs that reads by day.** Besides the drip lanes above, a third MultiMesh in
`weather_drips.gd` draws `game/shaders/weather_eave_sheet.gdshader` for every station edge within
140 m (pool 560 segments of 8 m), one instance per segment with three parts: the falling water
(a strip along the edge, 9 x 13 vertices bending along the fall with the throw off the edge, the
wind it picks up over about 1.3 s and a gust's sway running along the eave), the bed where it
lands (churned foam on a dark glossy band) and a low spray with splash flecks.
- By kind (`sheet_data()`): an unguttered sheet or tile eave shows nothing in light rain (the drips
  are the drips), separate bead threads in steady rain, a bead curtain in heavy rain and a broken
  sheet in a downpour; the big stations' guttered eaves (`Edges.GUTTER`) brim over in patches from
  heavy rain; spouts (hip corners, gutter ends) and downpipe shoes (`Edges.SHOE`, new: a pipe down
  two columns in three at the major stations, `station_platform_civil.gd shelters()`) pour a rope
  from a shower on. The amount scales with the roof that drains there (`Edges.add(..., catchment)`)
  and with the ground water map's rain over the roof against the camera's (a station beyond a
  shower's edge pours or stays dry by its own rain).
- The threads: corrugation pitch (7.6 cm) or tile channels, each its own width and fullness, a
  rope at the edge that necks within half a metre and breaks into drops with gaps lower down;
  closer than a few pixels they average to their coverage, and seen edge-on they stack (up to four
  layers). Their light: a darkening core (alpha) with the light above mirrored at the rims
  (emission from the top of the picture: the sky by day, the shed's underside under a roof), so a
  curtain is a little darker than a grey sky with silver edges and lighter than a dark shed; lamps
  and headlights glint off them through a custom `light()` capped well below a flare. (Sampling the
  scene behind each pixel for refraction showed the screen copy's blocks as a mosaic: dropped.)
- A car's roof under an edge cuts the fall (the cars within reach are passed to the shader), so the
  curtain over the track lands on the coach roofs, not inside the cab.
- Over the track the water lands on the ballast's top (.3 m over the datum), and there it leaves
  nothing of its own but the wet stones: no foam, no spray, no drip splashes (the user's rule:
  nothing splashes on rails, sleepers or ballast). Foam and spray are for platforms and ground.
- Timing: the roofs drain in railway time (`runoff()` stepped by the clock: fast-forward drains them
  faster), and after a jump of the clock (a time skip, a picture tool) the runoff follows the rain
  for 2 s, so nothing pours ten minutes after a storm (review 1, 9 Dec 2026: a white band on the
  ballast and a rope were still there; the runoff had drained in real seconds). Curtains, ropes,
  beds and spray follow the runoff alone (scaled between picks by the runoff now against then).
- A dry roof first takes the rain itself: about a quarter of a millimetre (our assumption) wets its sheets, laps and
  gutters before anything leaves the eave (`ROOF_TAKES`). A storm's water is off the roof within half a minute, light
  rain's after about five minutes, a drizzle's hardly ever.
- After the rain the eaves go on dripping slowly (`drip_tail()`: sparse slow single drops, gone some
  fifteen minutes after; never a flow, never a rope). Spouts and shoes pour only as the sheets' ropes.
- A spout's rope seen from a few metres: strands with gaps between them, narrower than the one drawn for the far side of the
  tracks, broken into pale clots of water a metre or two down (`ROPE_WHITE`). It keeps its top close to the eye; faded like a
  curtain it began in the open sky. Whole and a hand wide, it stood over the platform at Shoranur at 20:01 as a dark pillar.
- At night the water is seen where a lamp lights it, as glints (custom `light()`, capped); it has
  almost no albedo of its own, so it is never a lit sheet.
- Graphics presets (`WeatherGround.detail`): no sheets on Performance, the near 60 m and no spray on
  Balanced, 90 m on High, 140 m on Epic. Only segments in view (25 degrees to spare; re-picked after
  a 15 degree turn); threads within 40 m (beyond, their mean coverage), spray within 45 m, beds
  within 90 m, far edges in 24 m pieces; no screen read (the rims take the scene's reflections, the
  thread its ambient: a pale grey thread by day). REVIEW measured +0.48 ms at Kottayam in a storm at
  2560x1440 before these cuts.
- The coping's top is drawn in the platform finish (style 3, precast slabs), so it wets from the map
  under the floor's roof mask; the floor knows its shed's columns (UV2.x's fraction) for the
  downpipes' pools and runnels.
- People put umbrellas up one after another (2 to 30 s after the rain over each passes their mark).
- Main thread (review, 9 Dec 2026: bursts of 6-13 ms in a cab at 30 m/s): the eave edges' pick
  (lanes, sheets, the view cull, the nearest pouring water) runs on a worker and is written out 24
  segments a frame; the umbrellas' crowd is planned on a worker, updated five times a second and
  pushed to the renderer as one buffer only when it changed. No frame of it over 1 ms in a 30 m/s
  pass through Kottayam (`TRAIN_GAME_STATION_LOG=1` prints STATIONSLOW for any that is). `TRAIN_GAME_STATION_AB=<s>`,
  `TRAIN_GAME_STATION_SHEETS=0`, `TRAIN_GAME_STATION_LOG=1` (runoff, sheets, the ground at the camera).
- Sound: `WeatherDrips.pour` = the nearest pouring water weighted by its amount; `weather_audio.gd`
  places its runoff and eave layers on it and levels them by amount and distance (heard outside,
  under a shed, head-out and through a cab's shell).

**Platform floors** (`station_surface.gdshader`, the floor's vertex alpha = `eaves_code()`: the
face's width / 32, + .5 for guttered eaves, 0 on an island whose roof overhangs the copings): from
the ground water map at each place. Under the roof the floor stays dry but for a band past the eave
that widens with the rain (splash and spray, one to two metres in a downpour) and with the wind
blowing across the platform from that side (the eave's height x the wind / the drops' fall speed,
more in a gust), and after the rain dries from its inner edge as the film goes; polished stone wet
shows its film plainly (dark, and mirror-smooth while the film lasts); wet footprints carried in under the roof (fading with the film and further in); in heavy
rain a moving film sheets over the open floor towards the coping; puddles by the standing-water
supply, along the coping, the drip line and sagging bays; the open ends dry in patches. Face walls
(`station_boundary`) stream in heavy rain; walls of buildings run darker in longer and wider runs the
longer it rains (the map's soaking) and splash at their feet while it pours; furniture and the
yellow strip wet by the film.

**People** (`game/weather_umbrellas.gd`, presentation only): since 24 December the waiting crowd
goes in under the roof when it rains and comes out again after it, and steps back from a train that
throws spray (`game/platform_crowd_moves.gd`, `docs/people.md` "The crowd moves");
people still standing in the open put umbrellas up as the rain over them passes their own threshold (the
black Kerala umbrella mostly), a few pull a towel over their heads, under the roof nothing is held;
people getting on and off in the open (`passenger_crowd.gd` hands them over as `walkers`) do the
same; umbrellas fold slowly when it stops.

### What a wet floor mirrors by day (28 December 2026)

By day a pool under an eave stood as a flat white patch: it mirrored the sky, though a roof is over it. The
renderer hardly darkens a reflection by AO in daylight, so the shader takes it down with SPECULAR
(`station_surface.gdshader`, `shed_mirror`). It follows the mirrored ray to the roof's dark underside, out under the
far eave (what stands there is taken as dark up to about 15 degrees, a guess), or to a white column with its
painted bands. The eaves and columns are where `station_platform_civil.gd` builds them.

What stands on or beside the floor is in the mirror too (`game/weather_standing.gd`): the ten people nearest the
camera (waiting, walking, getting on) as upright posts, and the nearest road vehicles and cars of trains as walls (ten faces). Their
places go into rows 5-8 of the `weather_lights` texture, and `wet_standing()` in `weather_wet.gdshaderinc` takes the
sky's light out where they are in the way, for platform floors and for roads. It only darkens: no colours, soft edges
(on a road that is wet but not under water much softer: a dull film shows a bus as a vague dark patch, a pool as its shape)
that widen with the distance, broken by the ripples. Screen-space reflections were tried and left: they cost 1.05 ms at
4K and showed little more. Not in it: trees, houses, benches. It costs nothing in dry weather.

### Hard floors: from the first drops to the last damp joint (28 December 2026)

Tar and stone take in next to nothing, so they do not follow the soil beside them (`hard_film()`, `hard_water()` in
`weather_ground.gdshaderinc`):

- **First drops.** Near the camera single spots, as before. From some metres off they were finer than a pixel and the
  floor only grew evenly darker; now it darkens in cloudy patches that join (`wet_first_drops`).
- **Film.** Ten to twenty minutes of light rain close to a dull sheen on tar and stone. A drizzle's film never closes.
- **Water.** Three quarters of an hour of light rain leaves small pools in the hollows of a hard floor, which go with the
  film. A drizzle never makes one.
- **Drying** (`wet_drying`): high spots go pale first, on a road the wheel tracks; hollows, joints and the edges stay
  dark longest. Tar keeps nothing of the damp that the soil beside it holds for hours, but at its edges and hollows.
- **Walls** (`wall_held`): the runs under eaves and copings that long rain has soaked into plaster and masonry stay dark
  for an hour or two after the film and its shine have gone (stations, boundary walls, houses, tunnel mouths). Plain
  concrete and brick (`weather_soak.gd`, porosity over about .5) do the same; paint and metal dry with the film.

The pace of all this is our judgement of what looks right, set against the ground's own timing; it is not measured.

Buses: `night` rises by day in heavy rain, because drivers put their lamps on. The tubes inside a bus followed it, and
its windows became white panels. The tubes now follow the real dark (`dark` in `road_vehicle.gdshader`).

### Plain things in the rain (28 December 2026)

Many things beside the track were made with plain materials of their own and stayed dry in a downpour. Their makers
now hand them to `game/weather_soak.gd` with a porosity (0 paint and metal, 1 soil), and `weather_wet.gd` darkens and
glosses them with the camera's wetness, as it does the shared materials: signal posts, plinths and number plates,
speed board posts, lineside boards and cabinets, everything of the level crossings, platform lamp posts, bridge paint
and grime, buffer stops, the moss on a tunnel's roof. A new plain material that stands outdoors: `Soak.add(material, porosity)`.
Four shaders take the wetness themselves: the brick of tunnel mouths (soaks dark in runs), shop and house boards,
speed board plates, stock in the yards (dark, glossy, the glass unchanged). Bridge-end walls and mast brackets already
used the shared materials. The lining inside a tunnel stays dry. People and animals by the line now
dry with the film too; they used to be dry in one step when the rain eased.

## A train goes past in the rain (23 Dec 2026, the PASSING work)

A train running through a station on a wet track throws the water about, and everything near it
answers. One description of the trains nearby drives all of it.

**The field** (`game/weather_passing.gd`, `game/shaders/weather_passing.gdshaderinc`): up to three
running trains near the camera, each with its nose, tail, way, bend, speed and strength (the square
of the speed over 30 m/s, times the water there is to lift: the rain now and what stands on the
ground). Scripts read `trains` and `air_at(p)`; shaders `passing_air(p)`, `passing_beside()`,
`passing_water_slope(xz)`, `passing_push(xz)`, `passing_wash(xz)`, all behind `passing_any()`, a uniform
branch: dry weather or no train costs nothing. The air: a push outwards at the nose, a layer
dragged along beside the train that thickens towards the tail, a wake that closes in behind.
Shader globals: `passing_state`, `passing_0/1/2`, `passing_wash_map`. A jump of the floating origin is
not movement, and slots keep their place on the map.

**Spray** (`game/weather_spray.gd`, `weather_spray_plume.gdshader`, `weather_spray_drops.gdshader`,
`weather_spray_wheels.gdshader`):
- The nose lays a slot every 1.25 m (within 95 m of the eye; from a coach far down the train, 88 m
  ahead of the eye), the tail closes it. The vertex shader works everything out from those two
  times. Each slot is drawn twice:
  - *mist* (`plume`): flat ribbons drawn out along the track, density falling with the height over the
    rail (e-fold .3-.4 m beside the train, .6-1 m in the wake), torn into holes higher up and gone 1 to
    2.6 s after the tail; behind the tail the wake rolls low over the track, most of it falls out in
    2 s and the last shreds drift off on the wind within 12 s. (The first version was round puffs up
    to the windows: it read as steam.)
  - *drops* (`drops`): bursts of 3-4 mm streaks off the wheels, higher ones here and there that clear a
    platform's edge, and the nose's throw, on real paths (9.8 m/s2), down within a second. Added light,
    marked for temporal anti-aliasing as the rain is: unmarked, a burst hung in the air for a third of
    a second while the train went on. Their picture: `assets/weather/spray_drops.res`
    (`tools/make_spray_drops.gd`).
- By preset: Performance the drops and the wheels only; Balanced fewer wake ribbons; High and Epic all.
- Low streaks of water off the wheels of every bogie within 75 m. Rain alone still splashes nothing
  on the track (the user's rule).
- A train that stops throws less and less and leaves no wake; its brakes steam for half a minute.
- Mist and drops are lit at their corners, not at each pixel: tens of ribbons lie over one another, and every
  lamp of a station worked out for each was most of the cost. The nodes' `sorting_offset` puts them
  among the other transparent things by their distance to the track (their boxes span the map).

- Cost at 2560x1440 in a storm, High: +.13 ms at the nose, +.25 to +.38 ms just behind the tail;
  main thread about .1 ms a train.

**What answers**: puddles shiver, with a pulse running out from the nose; a ragged band of floor
behind the coping is wetted through a third of a second after the nose, stands as a sheet, runs off
and dries over a quarter of an hour (the wash map: 128 m of 1 m cells round the camera, so its reader
fades out by 58 m); the platform's face runs with water; eave curtains and drips are pushed out,
torn and dragged along, then swing back; umbrellas lean and flap; the falling rain bends with the air.

**Crossings and bridges** (24 December 2026). A slot knows what it lies on, each side
(`weather_spray.gd _walls()`, a code in the slot's colour; `game/structure_field.gd deck_at()`, the
same field the sound reads):
- *A level crossing*: a film on a hard road and full flangeways give more to throw. The nose's throw
  goes lower and nearly twice as far, the mist beside the wheels is denser, and what lands wets the
  road beside the rails (the wash map, 5.5 m out): it stands as a sheet, runs off and dries. The
  road's puddles shiver and are pushed aside, and the flangeways are emptied by the wheels and
  fill again (`scenery_road.gdshader`, `crossing_water.gdshader`).
- *An open steel bridge*: no bed to hold water, so less than half the spray at the wheels.
- *Any bridge* with more than 0.8 m under it sheds water (`weather_shed.gdshader`, a second multimesh of
  200 slots): between the sleepers and off the girders and footways of an open deck, over the kerb
  and in streams from the spouts of a concrete one, on real paths down to the river (where the drops
  mark the water) or the ground. It starts under the nose and dies away over some 7 s after the tail.
  A deck that carries both lines sheds from its open side only.
Cost at 2560x1440 in a storm, High, all of a passing train's water on against off: beside or under a
bridge +.06 to +.08 ms with the train on it and +.15 to +.17 just behind the tail; at a crossing
+.26 and +.31 ms. Dry weather: nothing drawn, one hidden node more.
The interface of the field (`trains`, `air_at()`, the shader functions) is unchanged.

**Roof runoff over the track** (`weather_eave_sheet.gdshader`): where it lands on the bed nothing is
drawn (23 Dec 2026). The strip there was meant as a darker wet line; it was light grey, and on stones
that rain now darkens it lay along the rail as a white band, with or without a train.
The falling water itself, near the eye: the beads belong to the threads alone, each in its own phase
(they were laid over the sheet between them too, and cut it into upright slabs of glass one pitch
wide); the edge-on thickening is only for threads too fine to tell apart; and within 9 m a thread
is thinner and made of strands.

**Tools**: `tools/film_passing.gd` runs one train past a platform and saves nine moments of each view
(its header lists the views; `--stop`, `--soak=<minutes of rain>`, `--gpu`; `--serve` keeps the window
and re-reads the shaders for each new request; `--at=lc#<n>` or `--at=edge:<EDGE>:<s>` a crossing or a bridge, with the views gate, gate-low, below, below-far, deck; `--meet` a second train, `--preset=` the graphics
preset, `--env=`, `--gi=off`, `--walk=` for the light). It settles the bounced light (SDFGI) once
before its first film: the voxels are made as the camera arrives, which in a tool is before the
station's roofs have streamed in, and daylight then falls through them, a third too bright. With
bounced light on, `ambient_light_energy` does nothing near the camera; `sdfgi_energy` does. `TRAIN_GAME_PASSING_LOG=1` prints the trains and the
main thread's cost; `TRAIN_GAME_NO_PASSING=1` switches it all off for a comparison. Tests:
`tests/test_weather_passing.gd`.

## Rivers, backwaters and the sea; roads and crossings (9 Dec 2026, the WATER work)
Open water and roads answer the ground water map (`weather_ground(xz)`, above) place by place
and over time. Presentation only; clear weather draws nothing new (every block behind
`weather_ground_any() > 0`).

**The water's mesh** (`game/geographic_water_surface.gd`, called by the chunk's `_water` and by
`game/geographic_stream_surface.gd`): every vertex carries its kind (`COLOR.a`: pond, backwater,
canal, river, stream ribbon, river ribbon, canal ribbon, sea; untagged water over 2 ha and
"canals" over 6 ha are backwaters), the way it flows (`COLOR.rg`, from the nearest mapped
waterway within 130 m, OSM ways run downstream; rivers preferred) and, for ribbons, the place
across (`COLOR.b`). Near the railway (detailed tiles) each shore gets a **flood margin**: a strip
5-22 m wide draped on the rendered ground just under it (`water_margin` surface and material,
`geographic_water_margin.gdshader`), pulled back onto the shore line (no area) until the water
rises; then each vertex stands at the water's level or under its ground, whichever is lower, and
the fragments where the ground is above the level are discarded: the waterline climbs the real
bank. Streams' ribbons get margins either side that open as they spread in spate. A culvert's
outfall (`game/trackside_details.gd`) gets a short stream ribbon flowing away from the line.

**Flood and silt** (`water_state()` in `game/shaders/geographic_water.gdshaderinc`, mirrored in
`game/weather_water.gd` for tests): rivers from the land upstream (the Ghats are east: the map's
standing water `b` and soil `g` at 3, 9 (twice) and 18 km east), flood = .45 b + .55 g, silt =
1.3 b + .8 g; streams from where they are (scaled by the ground's flow accumulation), canals .6
of a river, backwaters .35, ponds from their own standing water, the sea not at all. So a ten
minute shower barely stirs a river (.25), a steady hour lifts it to about .65, three hours of
downpour to a full spate, and it is still half up two hours after and brown for longer. Rises in
a full flood: rivers 2.6 m, canals 1, backwaters .6, ponds .35.

**What it looks like**: silt turns the water laterite brown (rough, a weaker mirror); running
water is drawn in its own frame and carried downstream by a flow map (two copies half a cycle
apart, 7 s), with boils, a few foam lines that converge and break into flecks, and water hyacinth
and wrack drifting on a flood (far off, the foam's average). The rain now at each place puts rings
and the matte grey of a downpour on the water (a shower's edge crossing a backwater shows), gusts
darken and roughen it in patches running downwind, a squall's wind on open water under a
downpour, whitecaps from about 8 m/s, and the sea a westerly swell and surf on the margin in a
storm. Bridge piers (`game/weather_water_piers.gd`: the bridge builders hand them over; the 12
nearest the camera go to the material twice a second) get a cushion against the upstream face, a
foam collar and a wake of eddies shed from alternate sides. Lamps reflect only while the surface
still keeps an image; foam is grey at night.

**Roads** (`scenery_road.gdshader`): film, standing water, rain and drying per place; water
standing at the verges, in ruts and potholes and in the land's hollows (`land_gather`); in heavy
rain a rippled sheet runs along the edges and the ruts and drops bounce off the film; brown
puddles on earth lanes. **Road vehicles** (`game/road_traffic_sim.gd`,
`game/geographic_road_traffic.gd`): spray behind each moving vehicle (`road_vehicle_spray.gdshader`,
lit by the scene, thick with the water on the road and the speed), headlights on in heavy rain
by day (.45 of night), the headlight pools dimmer on a wet road and each lamp's streak in the wet
road towards the camera (`road_vehicle_glow.gdshader` `streak`). **Level crossings**
(`game/level_crossing_view.gd`, `crossing_water.gdshader`): water rises in the flangeways; a passing train throws it out (above).

Pictures: `TRAIN_GAME_WATER=<standing water>,<soil>[,<rain>]` forces the ground the water answers,
here and upstream (with `tools/look_wet.gd --wet=...`). Tests: `tests/test_weather_water.gd`.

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
  came from the lab; several differ on purpose since 23 December 2026, below).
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
  - 1/2/3 simulations at once and the drop count by "Other train detail distance";
  - the work is spread (28 December 2026): the look for trains, a group's plan, its shares and the
    carrying over of the slow values take turns, one of them a frame. A leader or a source is set up
    in steps (`begin_setup()`, `setup_step()`), then a source's materials one a frame. The share of
    the drops a car's side shows is worked out once a side (it was once a node, some 350 nodes at a
    busy platform, four times a second: 6 to 10 ms a time while the trains get wet) and written a
    car's side a frame. A car near you gets its simulated water a few frames later than before (up
    to about a second for a whole train);
  - nothing here may ask the renderer for a value in play: `get_instance_shader_parameter()` and
    `get_shader_uniform_list()` wait for the render thread. A copy asked 22 times and took 4 ms in
    the windowed game, 0.3 ms headless. The place on the body is now read from the node's meta
    `body_place`, the uniforms' names are looked up once a shader.
  A dressed car has meta `train_body_water`: `train_air.w` gets +2 and the body shader leaves
  its own running drops out; `weather_drips.gd` hangs nothing (roof edge, corner spouts, door
  mouldings) from a model with a shape unless its profile has `roof_streams = true`; the
  LHB-bodied ir_ cars have no gutter, and the ICF gutter edge is 1.643 m out, 3.385 m up. (Shelter under platform roofs:
  "A train's water history" below.)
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

### A train's water history (23 December 2026)
The user, 22 December: "I still don't find the weather effects accumulative and satisfactory
enough especially when it comes to water physics on train body". Until then every vehicle was as
wet as the ground at the camera, and past about 8 m a train in a downpour looked dry.

**What each vehicle remembers** (`game/train_wetness.gd`, pure sums, `tests/test_train_wetness.gd`;
stepped by `game/weather_train_water.gd` in railway seconds, any step, so a time skip and
fast-forward come out right): how wet its two sides and roof are, how much runs down each side,
what stands on the roof, how far the rain has washed each side, how much dirt the wheels have
thrown up it.
- Rain wets the roof in under a minute, the windward side next, the lee side last; running water
  builds over one to three minutes and goes on for minutes after the rain; the body then dries by
  its speed, the sun and the hour, last under the gutter, below the windows, at the ends and low.
- A side under a platform roof gets none of the rain (`sheds()` reads the roofs' extents, once a
  map, on a worker), and nothing falls in a tunnel.
- Kept for trains within 420 m and always for your own; with changing weather a train first seen
  is taken back 20 minutes along its way through the weather field, so it arrives as wet as the
  shower it came through left it. A wet train in a dry place stays wet (`train_film.w`).
- Written as instance uniforms `train_film` (12), `train_flow` (11), `train_dirt` (10), at most
  about 0.15 ms of writing a frame and only what changed; global `train_sky` (rgb the sky's light, w 0 in clear
  weather: nothing below runs then).

**The body** (`shaders/train_streams.gdshaderinc`, shared by `train_wet.gdshaderinc`,
`fleet_surface.gdshader` and `door_cut_body.gdshader`): first drops as dark spots, streaks from
the top down, then threads of running water in uneven lanes fed in surges, joining into a broken
sheet in a downpour; slanted by the air. The lanes double in width as they fall under a few
pixels, so a coach still streams across a yard. Dark paint shows them by the sky in them, pale
paint by a darker line beside a lighter one. Two finds: the gj94 bodies with textured paint (MEMU,
DEMU, Tejas, Humsafar, Amrit Bharat...) had no rain in their shader at all, and a Vande Bharat's
side sheets were modelled inside out (the outer one faced inwards), so its baked sky light called
them indoors and only its roof and skirts got wet; part of a WAP-7's side is baked as in shade
and stayed dry too. The wet shader takes the outermost sheet
seen from outside as the skin, whichever way it faces. The Vande Bharat's sheets themselves have
been turned since (23 December, `docs/train-fidelity.md` "Sides turned the right way out").
`stock_wear.gdshaderinc` takes the
washing (clean streaks, then a clean side) and the brown wheel spray on the lower panels.

**The roof.** Water standing on it tips with the train's acceleration (a damped swing, 2.6 s):
braking pours it off the forward end of every coach, starting off the rear end
(`train_body_spouts.gd` `roof_ends`; an ICF's corner spouts of that end run fuller), some goes
over the shoulders, and in the cab it comes down the windscreen (`glass_drops.gd` `roof_pour`).
`shaders/train_roof_mist.gdshader`: rain bursting on the roofs, a ragged haze a hand high along
the roofline within 240 m (one ribbon a vehicle, set on the roof's outline in the vertex stage).

**The simulated drops** follow the same history: `body_keep` thins a side's share of the shared
drops (a sheltered or lee side, the first minute of a shower), and what still runs after the rain
feeds them as a light rain that dwindles (`weather_body_water.gd` `seep()`).

These files now differ from the train water lab's on purpose: `train_body_water.gd`,
`train_body_drops.gd`, `train_body_spouts.gd`, `weather_train_water.gd`, `train_wet.gdshaderinc`,
`train_body_drop/fall.gdshader`, `train_body_holes.gdshaderinc`. Do not copy the lab's over them.

**Presets.** The roof haze, the thin threads close by and the crests of the sheet are High's and
Epic's (`weather_detail`); everything else is drawn at every preset.

**Work a frame.** Vehicles take turns (eight a frame, all trains together) and the values are written for at
most about 0.15 ms a frame. `TRAIN_GAME_TRAIN_WET_AB=<seconds>` prints the frame with
and without all wet shading of the trains and the roof haze, and this script's own time. (Give it
a start after the journey is in view, and 2,160 frames before the run ends.)

`tools/look_body.gd` drives a real rake past a camera with a scripted speed, rain and clock (its
header has the options), for pictures and films of water building, pouring and drying.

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

## The land in the rain (LAND, night of 8-9 December 2026)
The terrain, the lineside, the cuttings, the fields and the plants take the ground water map
(`weather_ground.gdshaderinc`: film, soil, standing water, rain now, place by place), so a
shower's edge crosses the land as a front and how long and how hard it has rained shows.
Helpers in `game/shaders/land_wet.gdshaderinc` (ground) and `land_plant.gdshaderinc` (plants:
it includes only the map, because `weather_wet.gdshaderinc`'s functions take parameters named
`albedo` and `roughness`, uniforms of some plant shaders). Every block sits behind
`weather_ground_any()`: nothing in clear weather.

- **Wetting and drying** (`land_wetness`): shown as smoothstep(0, .5, film), so half a film
  already reads as plainly wet (the same curve on ballast and sleepers). The wet front does not
  yet show as a line on the land: a standing film at the kole (severe 8) shows the ground in view
  darkening almost together, the map's 64 m texels being wider than the edge; a steeper curve
  (.08-.45) changed nothing visible and was taken back; the film value broken into 2-8 m patches part-way
  (the front's edge and the drying are never a ruled line); drying is led by the land:
  crowns, slopes and `gather` < 0 first, hollows and soaked soil last. Near the eye the first
  drops are dark spots (one cell in 8 a metre holds a 1-3 cm drop once the film passes its
  seed) until the film joins up.
- **By soil** (`geographic_ground.gdshaderinc`): laterite, the murram path and cut faces soak a
  deep red-brown (x .50/.44/.40, redder), grey coastal sand only x .8, grass x .8 with a sheen;
  saturated soil a shade darker still. Glossiness is held back (grass roughness .56, earth .36-.42,
  slopes .62): a film on a bank seen at a grazing angle is a sheen, not a mirror of the sky.
- **Mud**: bare earth and the trodden cess path in saturated soil go soft and glossy (.16) with
  water lying along the path.
- **Standing water** (`land_puddle`): as `wet_puddle`, from the place's own supply; turbid brown
  where much water stands; rings by the rain at the place.
- **Track bed** (`track_ballast`, `track_concrete`, `track_rail`, on the map since round three):
  ballast darker with glossy stone tops and matte gaps, laterite dust on the shoulders to dark
  red mud, the cess side darkest; PSC sleepers soak unevenly (blotches), a film on the crown while
  it rains, water in the rail seats from the supply; rail heads a film from the place's film.
  Never standing water on the bed.
- **Sun-side drying**: once the rain at a place has stopped, faces in direct sun dry first
  (GROUND's `weather_sunlit`, a bias in `land_wetness`).
- **Side drains** (ground): an earth ditch about 7 m out of the outer track, 0.6-1.6 m wide,
  silted up in stretches; it fills with the supply and runs brown along the railway (the way
  along the strip from the derivatives of `UV2.x`; downhill by the ground's slope, or by a broad
  noise on the level), faster and fuller with more water: a soaked darker margin on both banks,
  water darker towards the banks (lying lower than them), glossy and broken into moving streaks
  by its ripples (one pale band read as a dirt path), faster and frothy down its middle; only
  damp, its bed is dark mud.
- **Drain and pools among the plants** (28 December 2026, `verge_carpet.gdshader`): the raised carpet
  of weeds hid the ground's puddles, and where it stopped at the drain it left a cut-out strip. Now the
  carpet goes down into the drain and lies thin on its bed, so the edge is leaves. Dry, it is a shallow
  ditch of dark earth and litter; in rain brown water rises in it and stays below the banks. In low
  places brown water rises between the weeds: soft growth goes under, grass and stems stand out of it.
  Carpet and ground ask the same function where the land lies low (`land_verge_gather`: the land's own
  hollows, the verge's wet hollows, the drain's strip; a bank sheds, but only two fifths as much as the
  land map says). The wet hollows decide: they fill deep (up to 28 cm) and the ground round them stays
  out of the water. Worked out for nine places, 4 to 22 m from the outer track: 0 to 14 % of the ground
  under water after 10 minutes of heavy rain, 4 to 42 % after an hour, 2 to 31 % 20 minutes after it,
  0 to 7 % 2 hours after.
- **The water lies level** with its shore, a finger over the drawn ground, and the growth sinks into it
  by the depth. (Raised by the depth it stood up like a dune.) Seen low it mirrors the bushes behind it,
  dark, and the sky only above them (`land_pool_mirror`); small ripples from the air break the mirror up
  (`land_pool_air`). The bare ground beside the plants asks the same function with the same weights and
  has the same water colour; before, the water ended in a jagged line where the plants ended.
  What it costs (4K, median GPU, xz:2919,30104, the place with the most pools we found): an hour into
  heavy rain +.14 ms from the cab and +.31 from the coach window, half an hour after it under +.1, dry
  within the scatter. Where a pool is deep enough that no leaf reaches out, the leaf textures are not
  read; without that it was +.66 and +1.13. The ripples end between 25 and 35 m from the eye. (Tried and
  left out: a grey sheen on wet stones and leaves, +.34 to +.40 ms and hardly visible.)
- **Single plants in a pool** (`verge_growth.gdshader`) stand with their feet under it by its depth: the
  water cuts the stems and the grass, creeping leaves go under.
- **Under a crown** (`crown_shelter.gdshaderinc`, docs/trees.md) the leaves keep the first minutes of
  rain: the ground and the carpet there get less film, drops and water till the crown is full, and after
  the rain the puddles under it go on ringing while it drips (`land_under_crown`). Within 26 to 42 m of
  the eye only.
- **The first drops** (`land_wetness`): single dark spots near the eye, more and wider ones, then patches
  of 2 to 8 m closing round them. Before, all the ground darkened evenly.
- **Drying**: the tops of the ballast stones first, the bed between them hours later; red earth (all that
  is drawn red), the drain's bed and the foot of its banks stay dark as long as their soil is soaked.
  The silt mark (`tide_mark`) shows only while some of the water that left it is still about: after light
  rain there was none, and the red shoulder used to dry paler than before the rain.
- **Canopy drips**: under the trees the puddles keep ringing for a while after the rain (fewer as
  the film drains). Falling drops from the canopy are not drawn (no tree positions reach the
  ground shader; an emitter would need the scenery's tree list).
- **Banana leaves** near the eye: water beads on the blade, sliding off towards the tip.
- **Culvert inlets**: where WATER's list (`weather_culverts.gdshaderinc`) has an inlet near the
  railway strip and the drain is filling, a churning brown pool round the mouth with foam, pulled
  towards it (High and up).
- **Timing**: drains, cut faces and banks answer the rain now on wet ground within minutes (the
  catchment's runoff), and run on from the standing water while it drains; a face sheds at once.
- **Presets**: the cut-face flow, the drains' moving surface and the running sheets on banks need
  `weather_detail >= 1` (High and up; Epic reaches further); darkening, films, mud, puddles, the
  paddy's water and the plants are on every preset.
- **Puddle rims**: the mirror only where the water is whole (cube of the coverage), a darker
  soaked shore fading out round it; a part-wet rim at mid roughness read as a pale decal edge.
- **Running water on slopes** (`land_runoff`): threads that wander, converge and surge down
  banks and embankments in heavy rain (threads through grass, a sheet over bare earth, brown
  where it thickens). The direction is the slope's; turned patterns are drawn for 12 snapped
  directions and the two nearest blended, so nothing swirls where the slope turns. Threads
  narrower than a pixel become a film. Out to about 280 m.
- **Cut faces** (`land_face_flow`; within 80 m on High, 200 m on Epic; crisp glossy cores within
  10-25 m): water down laterite faces (ground) and the ghat's gneiss and
  masonry (`ghat_rock.gdshader`) along each face's own fall line (its horizontal direction from
  the normal, 16 snapped directions blended): two families of wandering threads that join and
  split, beginning and ending at places fixed to the face, mostly darker-than-face wet streaks
  with a thin glossy core and surges (pale froth on rock only within about 30 m), more where
  GROUND's `land_flow` feeds it, none on overhangs, a sheet in a downpour; at least 1.5 pixels
  wide so far threads stay solid. (A first version in straight evenly spaced lanes in world z
  read as diagonal hatching on oblique faces.)
- **The ghat's lined drains**: `ghat_earthworks.gd` writes the drain floor's downhill direction
  in UV.y (2 + pi + radians); the floor fills with brown water running along the cut.
- **Paddy** (`kerala_paddy.gdshader`): the bunded plots hold the water: the level is the larger of
  the standing water (x 2.2: the low corners show water within minutes of heavy rain, the plots are
  full by about half an hour) and the soaked soil (x .75); each bunded plot has its own floor (its
  seed and `land_gather`), so some plots are full and some only glistening mud; ragged grassy and
  muddy margins; so a kole field stays a sheet for hours
  after the rain. The plots fill from their low spots and join into sheets mirroring the sky
  (roughness .05) with the bunds standing out; each plot fills from its own low side (fixed by
  its seed), spreads along the rows and joins, and falls back the same way; seedlings stand out
  of it as scattered ragged clumps near by (rows, then a regular grid of hills, ruled the water
  like corduroy and a pegboard) and as a green haze far off, a ripening crop hides more of it;
  muddier water along the bunds; the wind's wavelets in gusty patches; stubble fields
  become sheets with the straw standing out; bund flanks go under from half full, verges stand in
  water when it is high; crop and bunds darken and shine; rain rings and the matte dimpled sheet
  on all of it; lamps reflected at night.
- **Plants** (foliage, scanned leaves, coconut fronds and palette parts, banana, the TF3 sway
  plants, billboards): darker (x .76) and glossier (roughness .40, specular .44: a soaked leaf by
  the track takes the headlight as a soft sheen, not a flash), weighed down a little by the water
  and knocked by drops at their own moments in heavy rain; the sway 30-40 % larger in rain. The
  film per vertex from the map at the plant (a billboard at its root).
- **Night**: every wet ground surface reflects the lamps list (`wet_light_reflections`) as
  before; puddles and drains keep their ambient damped (`wet_puddle_ambient`).
- Pictures: `tools/land_look.gd` (look_wet.gd's places and views at several ground states in one
  run: `--states=name:film,soil,supply,rain[,sky preset[,game level]];...` (the level brings rain
  in the air and splashes), `--swap=` to see a working copy of a shader in the real scenery,
  `--ab=<dirA>,<dirB>` an alternating GPU A/B of two shader folders in one run).
  Places used: Walayar ghat cutting `xz:56579,-95701`, coast cutting by a tunnel
  `xz:108735,191118`, `between:KYJ-OCR`, paddy beside the line `xz:-24548,-96844` (the game has
  no paddy near the line between Kayamkulam and Ochira).
- Cost (A/B in one run, 2560x1440, TAA, `tools/land_look.gd --ab`, the switch in
  `.local/weather-ground/ab-switches.md`): heavy rain KYJ-OCR cab +0.5 ms, paddy cab 0.0 ms,
  clear weather 0.0 ms; the ghat in a downpour measured +0.9 to +2.2 ms with other agents' windows
  rendering (noise about 1.5 ms) before the cuts of round four (8 face directions, faces within
  190 m, rock lamp glints within 90 m, High-only parts); REVIEW's quiet-window number is the one
  to trust.
