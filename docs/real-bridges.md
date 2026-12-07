# Real bridges (researched bridge types)

The map's 198 rail bridges were all drawn by one generic builder: a 1.35 m concrete
slab on wall piers. Since 3 December 2026 every span of 15 m and more is drawn as what the real bridges
are built as: 14 researched one by one, 140 by their line section's researched pattern.
The 44 spans under 15 m (culverts) keep the generic slab. Display only: track, speed
limits and the operating day are unchanged.

- **Data:** `data/terrain/bridge_types.json`, keyed by the bridge's first
  OpenStreetMap way id. Each running line (D, U, or M on single line) gets its own
  single-track bridge: double-line crossings are usually two bridges of different ages.
  A platform road on a bridge (Feroke, Piravom Road) takes its station's record of the
  line it serves; ladder roads (`XLD0`, `XRU1`) their line letter.
- **Builder:** `game/geographic_bridge_styles.gd`, called from
  `game/geographic_bridge_deck.gd` for a styled span; every other span keeps the
  generic deck exactly. Piers stand on a span grid from the bridge start, so both
  bridges of a pair line up.
- **Types:** steel deck plate girders with an open deck (web stiffeners, cross frames,
  walkways), steel through Warren trusses (Feroke), prestressed concrete T-girders and
  box girders (ballasted, kerbs, pipe railings). Piers: stone masonry with cutwaters,
  twin round columns with cap beam and pile cap, portal frames, cylinder pairs,
  hammerheads, walls. Paint: Indian Railways aluminium-grey, blue at Piravom Road.
- **Fitting the terrain:** the game's ground under a bridge is the 32 m survey and the
  span's water level, often nearer the deck than the real river bed. Girders keep
  their researched depth where there is room and are made shallower (to 1.0-1.1 m)
  where the ground or water would meet them.

## The bridges done (13 spans)

| Bridge | Length | Built as (evidence) |
|---|---:|---|
| Aroor-Kumbalam (backwater) | 928 m | PSC girders, ~30 m, twin columns (photos) |
| Tirunettur x2, Aroor (same 1989 coastal line) | 187-197 m | as Aroor-Kumbalam (by line) |
| Kuttippuram (Bharathapuzha) | 341 m | two bridges: steel plate girders on cylinder pairs / masonry (OSM beam, photos) |
| Shoranur (Bharathapuzha) | 298 m | two bridges: steel plate girders on tall masonry piers with cutwaters (photos) |
| Kadalundi river x2 | 282 m, 200 m | old steel plate girders on masonry; new PSC box 33 x 20.011 m (bridge board) |
| Aluva, Thuruth (Periyar) | 263 m | steel plate girders on portal piers / masonry (photos) |
| Feroke (Chaliyar) | 255 m | steel through trusses on cylinder pairs; PSC on hammerheads (photos) |
| Kappil, Paravur (backwaters) | 212 m, 187 m | steel plate girders on laterite masonry; PSC box alongside (photos) |
| Perumon (Ashtamudi Lake) | 206 m | steel plate girders, open deck, masonry piers (OSM name, photos) |
| Piravom Road (Muvattupuzha) | 199 m | blue steel plate girders on capped piers; PSC alongside (photos) |

Span lengths not on a bridge board are estimated from photos against coach length
(standard 18.3 / 24.4 / 30.5 m spans). Which line of a pair is the older bridge is not
verified. Photos were reference only (Google Images: Trainspo, Flickr, YouTube and
Facebook stills, Alamy and Dreamstime previews; Wikimedia Commons); no pixels are used.

## The other spans: by line section (140 spans)

Each section was built, and later doubled, in one era. A photo sample per section shows
its pattern; on a double line the older bridge is drawn on U and the doubling-era bridge
on D (not verified per crossing).

| Section | Spans | Older bridge | Doubling-era bridge | Sampled at |
|---|---:|---|---|---|
| Kozhikode-Shoranur (1861) | 8 | grey plate girders, masonry | PSC box, wall piers | Kadalundi, Feroke, Kuttippuram |
| Shoranur-Ernakulam (1902) | 32 | grey plate girders, masonry | grey plate girders, portal piers | Shoranur, Aluva, Chalakudy river |
| Ernakulam-Ambalappuzha (1989, single) | 16 | PSC girders, twin columns | - | Aroor-Kumbalam |
| Ambalappuzha-Kayamkulam (1992) | 11 | grey plate girders, round columns | PSC girders | Karuvatta |
| Kayamkulam-Kollam (1958) | 8 | PSC girders | blue plate girders, hammerheads | Munroturuttu (Kallada), Perumon |
| Kollam-Thiruvananthapuram (1918) | 12 | grey plate girders, laterite masonry | PSC box | Kappil, Paravur |
| Thiruvananthapuram-Nagercoil (1979, single) | 17 | grey plate girders, tall masonry | (doubling not on the map) | Kuzhithurai (Thamirabarani) |
| Ernakulam-Kottayam-Kayamkulam (MG 1956, BG 1976, doubled 2021) | 36 | grey plate girders, masonry | PSC girders, hammerheads | Kottayam (Meenachil, Kodoor), Piravom Road |

Doubling-era steel girders are painted blue (Piravom Road, Munroturuttu); older ones
aluminium-grey. Section spans use the standard 18.3 m (steel) or 20 m (PSC) span.
OpenStreetMap had a structure tag on only two of the map's bridges.

## Still open

- Which line of a pair is the older bridge, per crossing (one look at each in satellite
  imagery would settle it).
- A real span arrangement where a bridge board was not found (most spans are estimated).
- In-game look: checked here only with a CPU preview of the generated geometry.