# Cuttings and embankments

Added 26 November 2026, rendering only. The track, its heights and the simulation are unchanged.

## Where

The elevation data puts the cuttings where the real ones are: Thiruvananthapuram–Nagercoil. About 20% of that section is more than 5 m deep on both sides. The deepest are near Balaramapuram (km 217–218), Parassala (232–237), Kuzhithurai (241–244), Palliyadi (254) and Eraniel (259–262). North of Thiruvananthapuram the line is nearly flat. There, the embankments across the backwaters are the main earthworks.

SRTM measures tree tops, so some cuts may look a few metres deeper than they really are. A bare-earth source (FABDEM) would fix that; its host was unreachable on 26 November.

## Shape (`game/geographic_earthworks.gd`)

- **Cuttings:** the formation, then a 1.6 m side drain, then a cut face up to the land. Shallow cuts are 1:1.5 earth slopes; from about 8 m deep the face stands at 2:1, as laterite does. The crest is slightly rounded. Under 1–2.5 m deep, the old gentle blend is kept.
- **Embankments:** 1:2 side slopes with a lightly rounded top and toe.
- Depots, yards and bridges keep their previous grading.

## Geometry and look

- `game/geographic_formation_support.gd` marks the 8 m terrain cells along cuts deeper than 3 m and fills higher than 2.5 m (`earth_cells`). They are drawn at 2 m through the existing shoreline refinement, which stitches them to the 8 m grid. Steep cells next to a marked band are refined too. Marking takes about 0.9 s at load and covers about 98,000 cells.
- Marked cells get 2 m normals. Steep quads pass a laterite weight in vertex alpha (.975–1). `geographic_ground.gdshader` then draws the face with a triplanar soil texture, vertical water staining, horizontal banding, and grass and creepers on the crest and foot.

## Roads

A road crossing a cutting more than 5.5 m deep stays at land level on a deck (`cut_decks()` in `game/geographic_road_surface.gd`). The deck is at least 6.5 m above rail for the overhead wires, with 25 m approaches. The existing bridge renderer draws the slab, guardrails and piers, and keeps piers off the track. Shallower crossings stay level crossings.

## Checking

`tools/capture_earthworks.gd -- --km=217.7,236.9,243.3,254.5` captures a cab-height and an elevated view at each route kilometre. It also prints the marking time.

## Tunnels

OpenStreetMap tags six railway tunnels between Thiruvananthapuram and Nagercoil (`tunnel=yes` sections in `route.json`). `tools/maps/extract_tunnels.py` writes them to `data/terrain/tunnels.json`:

| km | Length | Between | Note |
|---|---|---|---|
| 217.97–218.18 | 210 m | Nemom–Balaramapuram | Thannivila Tunnel, opened 1979 ([Wikipedia list](https://en.wikipedia.org/wiki/List_of_rail_tunnels_in_Kerala)) |
| 236.78–236.98 | 201 m | Parassala–Kuzhithurai West | deepest cutting on the route |
| 243.27–243.41 | 137 m | Kuzhithurai West–Kuzhithurai | |
| 248.22–248.30 | 85 m | Kuzhithurai–Palliyadi | |
| 254.58–254.63 | 49 m | Palliyadi–Eraniel | |
| 263.79–263.82 | 28 m | Eraniel–Viranialur | in open ground on the old line; the new second line passes beside it |

The first check on 26 November missed these: it only counted the most common `tunnel` values, which were culverts.

`game/geographic_tunnels.gd` does the following:
- keeps the hill over each bore: at least 9.5 m of cover, or crown + 2 m;
- builds an arched bore with a smooth concrete lining (one track, or both where two running tracks pass together), with double-sided shadows so it is dark inside;
- builds laterite-masonry headwalls with a stone arch ring, pilasters, coping and a roof slab;
- hangs the overhead wire from the crown instead of masts.

The cover ramps up 12 m behind each headwall, beyond the diagonal of the 8 m terrain cells. Cells that would cut through the bore are left out (`Tunnels.hole()`), and the roof slab hides that opening from above. Headwalls span the real approach cutting; in open ground they only frame the bore. Roads over tunnels follow the hill and get no deck.

## Micro-relief

`GeoData.relief()` adds about a metre of natural undulation below the 32 m SRTM grid: low rises, hollows and old field banks. It is deterministic in absolute metres and fades out below 6 m elevation, so the sea, backwaters and Kuttanad paddies stay level. The ground shader also mutes the lawn green and mixes in leaf litter and dry blades.

## Tunnel acoustics and portal masonry (27 November 2026)

- `listening_space.tunnel_weight()` finds the listener's place on the followed train (nearest 25 m sample), converts it to chainage and ramps 0→1 over the first 15 m inside a bore. Rolling and air layers get louder (×1.45 inside a coach, ×1.7 outside or head-out) and brighter, and the room reverb grows larger and less damped. Traction is unchanged. Cost is about 0.2 ms a frame.
- Portals use `game/shaders/tunnel_masonry.gdshader`: coursed laterite blocks (0.6 × 0.3 m) with recessed mortar joints, plus a grey dressed-stone arch ring and pilasters (0.9 × 0.45 m), lit through world-space normals because the procedural meshes have no tangents.
