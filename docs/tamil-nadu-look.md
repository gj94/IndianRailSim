# Tamil Nadu's built look (and the works beside the Palakkad line)

From Walayar eastwards the Palakkad line is in Tamil Nadu, and until December 2026 its
towns were built like Kerala's coast: tiled Mangalore roofs, Kerala shop rows,
Kerala-style stations. This is what changed, and where (5 December 2026, agent `built`).

Where: `game/scenery_regions.gd` (`tamil_nadu`, `ghat_forest`). Where those return 0
nothing here draws anything, and the coast, Kottayam and Kozhikode lines build exactly
as in R106. `TAMIL_LOOK_OFF=1` builds the new lines' towns as R106 did, for
before/after pictures at one checkout.

## Houses (`game/tamil_towns.gd`, called from `game/kerala_homesteads.gd`)
A homestead plot in Tamil Nadu (blended over the border) becomes one of:
- **Town house**: flat RCC roof with a drip edge and a plastered parapet, a black
  plastic roof tank on a stand (now and then a blue or white one), a stair cabin or,
  more often, an **outside staircase** up one side; one to three storeys; strong
  colours (turquoise, pink, lime, orange, violet, yellow, blue) or bare cement; grilled
  windows under chajjas; a kolam at about half the doors.
- **Village house** (away from the towns): low, lime-washed with a red-ochre band, a
  Mangalore-tile or thatched gable roof carried forward over the **thinnai** (the raised
  front veranda on posts); about one in three with a cattle shed (thatch or tin) and a
  haystack.
Coimbatore (5.2 km round the junction) and Podanur (2.6 km) count as urban: town
houses only, and a second plot between the lane lattice's plots. Their gardens keep a
tree or two instead of Kerala's coconut garden. Drawn into the tile's architecture
batch: no new draw calls.

No homesteads where `ghat_forest` > 0.45 unless a station town is there (Walayar
station and its village stay).

## Towns (`game/kerala_towns.gd`)
Shop rows in Tamil Nadu: the same plan, Tamil Nadu colours, a parapet on the terrace,
roof tanks on most, corrugated tin over about half the shop fronts, **Tamil shop
names** on the boards and Tamil wall adverts on exposed side walls. Coimbatore's
centre gets four- and five-storey blocks. New town weights for the new lines'
stations: CBE 1.0 (city), PGT .55 (Olavakkode, a suburb), PTJ .62, GUV .62, OTP .5, MDKI .45, NIL .45, KJKD .4,
WRA .32, ETMD .28.

## Extras (`tamil_towns.gd extras`, called from `game/kerala_roadside.gd`)
- Tea stalls with a tin awning, a bench and "டீ ஸ்டால்".
- Wayside shrines: red-and-white striped walls, a three-tier painted vimana, kalasam.
- A painted **gopuram** (six tiers, ~18 m) in the towns now and then.
- **Godowns** along the line at Podanur and the approach to Coimbatore (30-70 m from
  the track, shutters to the railway); **textile mills** a little further out with a
  north-light (saw-tooth) roof, a 32 m brick chimney and "பஞ்சாலை" on the gable.
- Painted adverts on about a third of the compound walls.
- The **state border boards** (`ghat.json` `border_boards`, positions in
  `data/scenery/tn-border-boards.json`): on the driver's left, 5 m from the track,
  "தமிழ்நாடு / உங்களை அன்புடன் வரவேற்கிறது / WELCOME TO TAMIL NADU" (blue) eastbound and
  "കേരളത്തിലേക്ക് സ്വാഗതം / WELCOME TO KERALA" (green) westbound.
- Nilambur Road: teak log ricks by the station (within 650 m, 26-110 m from the line).

## Industry (`game/industry_view.gd`, two hook lines in `geographic_scenery_chunk.gd`)
Reads `data/routes/kerala_palakkad/ghat.json` `industry` once, on a builder thread.
- Cement works (look "grey: tall preheater...", area > 0.1 km², not quarries): Malabar
  Cements at Walayar, ACC at Madukkarai. Laid out 150 m or more from the railway: a
  78 m preheater tower with cyclone drums, the kiln on piers, cooler and raw mill
  blocks, five 42 m silos, the packing plant, conveyor galleries and a 90 m stack.
  Smaller cement-company parts near a works are that works.
- Every other site (area > 1500 m²): steel-portal sheds on a grid over the site (one
  per ~9000 m², up to nine), a stack on the big ones. "Solakkarai R F" is a reserve
  forest in the data and is skipped.
Each element is drawn by the tile its centre is in (near tiles: the architecture
batch; far-terrain patches: one simplified mesh per patch), and its footprint is
registered so homes keep out.

## Stations (`game/kerala_station_building.gd`, `game/station_nameboard.gd`)
- A station with `state` "TN" in Tamil Nadu (Ettimadai, Madukkarai, Podanur,
  Coimbatore) keeps the Southern Railway plan and colours, but takes a **Madras
  terrace** flat roof behind a plastered parapet with a white coping, a flat RCC slab
  over the platform veranda, and a flat porch with a stepped pediment carrying the
  clock, instead of Kerala's tiled hips and teak mukhappu gable. Call: Salem division's
  Tamil Nadu stations are flat-roofed (terrace) buildings; the tiled gable porch is a
  Kerala idiom.
- Boards: the sealed sign data already give Tamil, Hindi and English for the Tamil Nadu
  stations (Malayalam for Walayar, which is in Kerala), and the warm-up draws them. The
  Guruvayur branch's Hindi rows (GUV, AMLR) are double-encoded in the sealed line file
  and showed mojibake: `station_nameboard.gd HINDI_FIXES` holds गुरुवायूर and अमला नगर.
- Font: Nirmala UI (Windows 10/11 system font) has Tamil, Malayalam and Devanagari;
  `tests/test_tamil_nadu_look.gd` checks the board font has all three.

## The Madurai and Pollachi lines (December 2026)

- Beyond the lines' own reach (about 5 km) the plain is still dry: `sample()` takes the state's
  border and the plain's height there, so a free camera flown off the line near Kayathar no longer
  comes to Kerala's coconut groves (22 December 2026).
- The two lines count as Tamil Nadu's plain wherever `scenery_regions.gd on_extension` says the
  nearest line is one of theirs. Dryness follows the country, not the state: 1 at Tirunelveli,
  Madurai, Dindigul, Pollachi and Palani, 0 at Nagercoil (paddy and coconut), rising through the
  Aralvaimozhi gap. Coconut farms are planted on the Pollachi side only.
- Towns: Madurai, Tirunelveli, Dindigul and the others have weights in `kerala_towns.gd`
  (`NEW_TOWNS`) and `tamil_towns.gd`; halts get no mills or godowns.
- Back-to-back platforms up to 7 m apart are one island there (`station_platform_bands.gd
  ISLAND_GAP_EXTENSION`), and paths mapped along a platform are not laid again on the ballast
  (`geographic_road_surface.gd _along_the_track`).
- Boards: `game/station_board_names.gd`.

## Tamil on signs (`game/tamil_sign_words.gd`)
The words, with the English beside each, are drawn once by
`tools/make_tamil_sign_atlas.gd` (windowed Godot, its own HarfBuzz shaping, Nirmala UI
bold) into `assets/textures/tamil_signs.png` (1024², 2 x 16 cells, white on
transparent). `game/shaders/tamil_sign.gdshader` paints board colour and ink (cream on
dark boards, dark red on light ones); about half the boards light at night with the
house windows. One extra draw call per tile that has Tamil lettering. Change the list:
re-run the tool, then import.
