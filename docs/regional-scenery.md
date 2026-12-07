# Regional scenery: vegetation and ground beside the new lines

Agent `flora`, 5 December 2026. The user, after R106: "give TN areas proper distinct TN look
and Ghats having Ghat like stuff". Before this, the Walayar ghat, the Tamil Nadu side, the
Nilambur teak country and the Palakkad plain all got the Kerala coast's coconut-and-banana
gardens and green ground.

## Where am I: `game/scenery_regions.gd`

The region contract of `.local/cosmetic/RULES.md`; every agent asks it, nothing else.
All functions take an absolute map position (the route alignment's frame, x east, z south)
and are safe on builder threads (data read once under a lock, read-only afterwards).

| Function | What it says | From |
|---|---|---|
| `tamil_nadu` | 0 Kerala .. 1 Tamil Nadu | the border line through the main line's crossing (`ghat.json` `state_border`, s 69,381 m) and line B's (where its forest turns from Kerala's kind to Tamil Nadu's, split 8 s 2,394.7 m); Tamil Nadu on Coimbatore's side; ±250 m blend; only near the Palakkad line east of about 61 km |
| `ghat_forest` | 0..1 inside the reserve forest belt | `ghat.json` `forest_stretches` on their axes (main, split 7-9), ±250 m blend at their ends (none where a leg starts or ends inside the forest), full to 1.3 km either side, gone by 2.2 km |
| `forest_kind` | the stretch's kind there | as above |
| `teak_country` | 0..1 | the Nilambur branch from about 37 km (Melattur) rising to full at 46 km (Tuvvur), to Nilambur; 2-3.2 km either side |
| `dry_plain` | 0..1 | the Palakkad line from about Parli (30 km) rising to 0.6 at Palakkad Jn (44 km), to 1 in Tamil Nadu |
| `on_new_lines` | within 3 km | Palakkad line and its line B legs, Nilambur and Guruvayur branches, Shoranur chord. **Not the Ernakulam chord**: it runs inside Ernakulam on the coast line and counts as coast |

Extras for this agent's modules: `sample` (all at once, one search), `polygon_kind` (the
`forest_polygons` map), `kind_info`, `forest_clearance`, `locate` (nearest point of each
new axis). A position is placed on a line by the nearest point of its axis (the line file's
`alignment`/`chainage`, decimated to 80 m, binned in 2 km cells); split legs map onto the
main axis's chainage linearly between their diverge and converge points. The line
switches (`Kerala.palakkad_line` ...) are honoured: with today's railway everything is 0.

## What grows: `game/regional_flora.gd`

Each scenery tile (and each far patch) takes a 5 x 5 lattice of region samples, 128 m
apart (`field`). On plain coast the lattice is empty and **every hook returns at once
without drawing a random number**: coast, Kottayam and Kozhikode tiles are built exactly
as in R106 (same placements, draw calls and primitives; checked at `between:KYJ-OCR` and
`QLN`). In a regional tile, each coast pick (`_planting`, `_corridor_groves`,
`_boundary_hedges`, the undergrowth, `_outer_canopy`, `_far_canopy`, the rank grass) goes
through `swap`, and `forest_fill` adds the forest.

- **Ghat forest** (`ghat.json` kinds; a mapped wood, land class 3, or a hillside more than
  about 15-40 m above the line counts as forest too in the dry country):
  - `kerala_deciduous`: teak 40 %, a tall broad crown (the neem model at 1.25: Terminalia,
    venteak, irul) 26 %, bamboo clumps 18 %, the broad scanned crowns in the far canopy;
    dense lantana (the shrub model, 1-2 m) under it.
  - `tn_dry_scrub`: Prosopis/Acacia scrub 50 %, Albizia/Anogeissus (neem model) 26 %,
    scattered teak and bamboo, 8 % open ground; cover 0.45 (`ghat.json`).
  - `teak_plantation`: teak on a 4.5 m grid.
  - **The clearance**: no tree whose trunk is nearer the track than `clearance_m` (15 m)
    + 3 m (crowns), no tall growth within it (lantana cut to 0.4-0.6 m, rank grass to 0.4 of
    its height). Beyond it the forest closes in: up to 320 model trees a tile within 70 m of
    the line, billboards beyond, on the slopes the terrain gives.
- **Tamil Nadu side** (Walayar to Coimbatore): 45 % fewer trees near the line, 65 % fewer
  in the canopy (open country); coconuts become palmyra (55-85 %), neem/tamarind or thorn
  scrub; bananas mostly go (irrigated plots only); broad Kerala crowns become neem; hedges
  become Prosopis; the rank grass becomes dry straw-coloured tussocks; no rice: fields are
  drawn as dry plots.
- **Palakkad plain**: palmyra the signature tree (coconuts turn palmyra at about 0.45),
  some neem; paddy kept (the rice bowl), palmyra lines on the bunds (the coast's bund palms
  swapped).
- **Nilambur branch** (Tuvvur to Nilambur): teak 62 % of the picks it takes, bamboo,
  rubber (the teak model narrower); planted teak and rubber blocks (noise, some hectares)
  in rows (teak 4.5 m, rubber 6 x 3.5 m); paddy stays open.
- **Guruvayur branch, the chords**: coast-like, untouched.

### The plants (`tools/blender/scenery_regional.py`)

Original procedural geometry, vertex-coloured `bark`/`leaves` surfaces, eight-view impostor
atlases of 256 px views (1024 x 512), one model level each plus the billboard hand-over of
`scenery_lod.gd` (no engine fade, `docs/detail-hand-over.md`).

| Plant | Triangles | Based on |
|---|---|---|
| `palmyra_palm` | 1.3 k | Borassus flabellifer: 15-18 m straight dark trunk swollen at the foot, round head of about 34 stiff pleated fan leaves on long stalks, a few dry leaves hanging |
| `neem_tree` | 5.4 k | neem / tamarind: short stout trunk, dense rounded dark crown 9-10 m |
| `thorn_scrub` | 2.6 k | Prosopis juliflora / Acacia: several crooked stems, open flat-topped crown of fine foliage, 3.5-4.5 m |
| `teak_tree` | 2.5 k | teak: tall straight trunk, high crown of very large leaves, some brown |
| `bamboo_clump` | 8.7 k | Bambusa bambos: about 24 arching culms 11-14 m with leaf sprays |

`docs/walayar-ghat.md` (forest types, species, the 10-15 m clearance, lantana, the drier
Tamil Nadu side, Madukkarai's scrub) and `ghat.json` `forest_kinds` set the forest; the
Tamil Nadu and Palakkad choices follow how the Coimbatore and Palakkad countryside is
generally described and photographed (palmyra rows on field bunds, Prosopis on waste land
and boundaries, red and black-cotton soils, open dry fields); no photographs were
downloaded or copied.

## The ground

`game/geographic_world.gd` `_make_materials` makes `materials.ground_dry`: the ground's own
finish with `game/shaders/geographic_ground_regional.gdshader`, which is
`geographic_ground.gdshaderinc` with `REGIONAL` defined (the coast's
`geographic_ground.gdshader` is the same include without it: the same shader code as
before). Regional tiles put their ground in that surface with CUSTOM0 per vertex
(`regional_flora.gd` `ground`): r dry grass (Palakkad about 0.3, Tamil Nadu about 0.95),
g black-cotton soil share (broad noise patches over the Tamil Nadu plain, red soil
between), b forest floor (leaf litter; not inside the clearance), a fallow (Tamil Nadu
fields: ploughed and fallow plots on red or black soil, the rest dry crops). The vertex
tint opens from the coast's garden shade to paler open ground. Far beyond, the canopy
colour the ground takes at 0.7-1.8 km turns olive-brown in the dry country.

## Not done / next

- Madukkarai's limestone quarry dust on the ground.
- Season (the deciduous forest leafless and grey-brown in March-May).
- The palmyra crown still reads a little flat underneath at close range.
- Homestead gardens (`game/kerala_homesteads.gd`, not this agent's) still plant coconut and
  banana round the houses in Tamil Nadu.
