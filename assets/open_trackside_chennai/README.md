# Open trackside data: the railway into Chennai

Houses and trees beside the lines Tamaraipadi - Trichy - Villupuram - Chennai Beach, for rendering only. Made by `tools/maps/chennai_trackside.py`
from the sources below, all **changed**: footprints turned into rectangles, moved off roads, tracks and
each other, given a kind, a front and a number of storeys (from the measured height where there is one); the canopy raster turned into single trees
with a kind, and into cover grids; the coconut map read as a share of palms. See
`docs/open-trackside-data.md`.

- **Buildings:** Google, [Open Buildings v3](https://sites.research.google/gr/open-buildings/), offered under
  CC BY 4.0 or ODbL 1.0; used here under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Building heights:** Google, [Open Buildings 2.5D Temporal](https://sites.research.google/gr/open-buildings/temporal/), 2023.
  Accessed 29 December 2026. [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Tree cover and heights:** Meta and World Resources Institute (WRI) - 2026. Version 2 High Resolution
  Canopy Height Maps (CHMv2). Source imagery for CHM © 2016 Vantor. Accessed 29 December 2026.
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Coconut palms:** Descals, A. (2023), [High-resolution global map of closed-canopy coconut
  palm](https://doi.org/10.5281/zenodo.8128183), Zenodo. Accessed 29 December 2026.
  [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- **Roads, water, tracks, platforms and the buildings' uses** that decided what was moved, dropped or
  called what: map data **© OpenStreetMap contributors**,
  [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). As far as the result is a database
  derived from OpenStreetMap it is offered under ODbL 1.0, like `data/routes/`.

No warranty is given, and none of the sources endorses this use.
