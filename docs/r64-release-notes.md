# R64: Lit Stations, Stronger Signals and a Cleaner Picture

A graphics fidelity pass, tuned for this PC (RTX 4090, 4K). Railway, timetable
and simulation are as in R63.

- **Stations lit from a distance:** every station now reads as a lit cluster at
  night from up to about 2.8 km. Platform fittings are drawn out to 1.3 km (was
  280 m), and nearby lamps actually light the platform floor and edge. The light
  pool is 48 lamps within 210 m (was 24 within 130 m).
- **Platform lamp posts:** galvanised twin-head LED posts run the full length of
  the open platform beyond the shelters, so platform ends are no longer dark.
- **Station frontages:** wall floodlights wash each station building at night.
- **Platform furniture:** hanging platform-number boards, coach-position
  indicators (lit at night) at major stations, tea stalls, drinking-water booths,
  and benches with paired green/blue bins between the lamp posts.
- **Signals:** the lit aspect keeps at least 7 pixels across at any distance, is
  brighter by day, and has a soft halo at night. A red at 600 m is now obvious.
- **Clouds:** clouds no longer break into hard-edged shards. The noise hash was
  not stable between neighbouring cells on the GPU; the same fix is applied to
  the ground, paddy, building, station and tunnel textures.
- **Platform shadows:** the overhead wires no longer cast stair-stepped shadow
  lines across platforms and ballast (a 12 mm wire 6 m up casts almost no
  shadow in reality).
- **Smoother detail hand-overs:** new *Temporal anti-aliasing* option (Display,
  on by default) steadies shimmering foliage and fences. Tree and lineside LOD
  hand-overs now blend over 10-16 m instead of 3-6 m. Costs about 1.5-2 ms per
  frame at 4K.
- **Overhead line beyond Ernakulam:** depot leads and diverging approaches no
  longer share one support with the main line, so the ~100 m portal girders
  spanning the open fields are gone; each track group has its own masts.
- **Drinking-water stands** are now low stainless trough cabinets with taps and
  a small blue sign.
- **Track shoulders:** the spilled-ballast strip beside the track now matches
  the ballast instead of reading as a bright white apron.

## What to playtest

1. Night, approaching a major station (e.g. Kayamkulam, Kollam): does the station
   show as a lit cluster from 1-2 km? Are the glows too strong or too weak?
2. On a platform at night: is the floor lit evenly enough? Are lamp posts, number
   boards and coach indicators in sensible places (not in anyone's way, not
   floating)?
3. Signals by day and at night from the cab: easy to read at a distance, not
   blown out up close?
4. Daytime: clouds clean? Any stair-stepped shadows left on platforms?
5. Trees and lineside objects while running: do they still pop or sparkle as
   they change detail? If TAA smears anything (signals, trains passing), say so
   and try it off in Settings > Display.
