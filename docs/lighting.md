# Lighting (28 November 2026 rework)

The user found lighting the weakest part of the game ("looks like 2001"). This
rework changes presentation only; simulation, timetables and saves are untouched.

## Day
- **Sky** (`game/shaders/day_night_sky.gdshader`): an art-directed tropical sky
  driven by solar elevation. Humid pale horizon and blue zenith at noon, a golden glow
  toward a low sun, sunset reds, blue hour, then night with moon and stars.
  Procedural cumulus sits on a fixed dome, so paused skies stay cached. The old
  Poly Haven photo is no longer sampled (the uniform remains for compatibility).
- **Sun** (`game/day_night.gd`): colour follows the atmosphere by elevation
  (`sun_colour()`). Peak energy is 2.4; a low sun is weaker and orange. Day ambient is
  0.8 of the sky, so shade stays cooler and darker than sun.
- **Global illumination**: SDFGI (4 cascades, 0.25 m cells, half-resolution, fewest
  probe rays) gives sky occlusion under roofs, canopies and trees, and sunlight
  bouncing off ground and walls. Graphics setting "Global illumination".
- **Haze**: volumetric fog for the near 160 m (humid air, sun shafts, beams and lamp
  halos), with depth fog beyond. Graphics setting "Volumetric haze".
- **Bloom**: soft-light blend, small blur levels only and an HDR threshold of 2.6, so
  only lamps, headlights and glints bloom. A wider blur or the "screen" blend smeared
  over-bright SDFGI reflections on white coach roofs into huge streaks.

## Night
- Moonlight 0.22; denser night haze (0.0045) so beams read.
- **Station lamps** (`game/station_lighting.gd`): pools of light (15 m range,
  attenuation 1.7, energy 6.5, whiter LED colour) instead of one even tan wash, with
  glowing lenses.
- **Headlight** (`game/train_night_lights.gd`): a narrow 13° main beam reaching 320 m,
  with a shadow map at night only. The beam lights the haze and the lens glows when
  seen from ahead. Energy scales from 12% by day to full at night. Cab, coach and
  walking-torch lights never light the haze (`light_volumetric_fog_energy = 0`), or
  the cab fogs up.
- **Lit coach windows**: the global `train_night_glow` drives a warm emission on coach
  glass (`train_window_glow()` in `game/shaders/train_occlusion.gdshaderinc`). It is
  installed into the generated coach shaders by `tools/install_train_occlusion_shaders.py`
  and enabled per glass material (`window_glow`) by `game/authored_vehicle_materials.gd`.
  The glass is transparent, so the glow fades to 15% within about 12 m. Otherwise
  a train alongside the cab veils the windscreen.
- **Window light on the lineside**: each passenger coach projects two decals of
  window-shaped light onto ballast, verges and platforms (fade 110-160 m).

## Cost
Same PC, High preset, uncapped (`tools/capture_lighting.gd`), GPU ms at noon:
cab 7.8 to about 8.1-8.8, coach 6.8 to 7.3-8.0, lineside 7.5 to 8.0, platform 3.3 to 3.6.
The headlight shadow map by day was the biggest cost (+2.5 ms in the cab), so it now
renders only at night. SSAO quality went from Ultra to High and SSIL from Ultra to Low:
with SDFGI, Ultra SSIL added little.

## Review tool
`tools/capture_lighting.gd -- --output=res://.local/lighting/x [--views=cab,lineside,platform,coach,overview] [--hours=7.5,12,17.4,18.55,22] [--no-sdfgi --no-volfog --no-ssil --no-ssao --no-glow]`
(windowed Godot) captures the same views at each hour and reports GPU time.
