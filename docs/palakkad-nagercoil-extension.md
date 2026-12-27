# Extending the map from Palakkad back to Nagercoil through Tamil Nadu

Research only, 11 December 2026. Nothing in either repository was changed. A companion to `kozhikode-extension.md` and `station-layouts.md` in this folder.

The ask: connect the game's Palakkad line back to Nagercoil through Tamil Nadu, so the map becomes a loop. Part 1 compares the possible routes and recommends one. Part 2 lists every station, junction and layout on it, in the style of `station-layouts.md`. Part 3 covers bridges and civil engineering. Part 4 is the dated list of works. Part 5 is the Nagercoil end. Part 6 is what the game needs, checked against the game repository as it stands today (R123, 10 December 2026). Part 7 lists decisions and an order of work.

**Marks used throughout.** **[V]** read in a source I opened. **[S]** seen only in a search-result summary. **[R]** read in the game repository. **[I]** my inference or arithmetic. **[?]** unverified, or sources disagree. **[G]** a suggestion for the game, not a fact.

## Summary

- **Recommended route: Palakkad Jn – Pollachi – Palani – Dindigul – Madurai – Virudhunagar – Vanchi Maniyachchi – Tirunelveli – Nagercoil Jn. Official length 470.97 km [V/I].** It leaves the Palakkad line the game already has, at Palakkad Jn, and rejoins the coast line at Nagercoil Jn. The loop it closes is Ernakulam – Shoranur – Palakkad – Pollachi – Madurai – Tirunelveli – Nagercoil – Thiruvananthapuram – Kollam – Ernakulam.
- **Track.** Single line for 179 km from Palakkad to Dindigul, then **double for 292 km** from Dindigul to Nagercoil. The last double-line pieces near Nagercoil and Tirunelveli opened in 2024–25. **The whole route is electrified**: Southern Railway declared its entire broad-gauge network electric in September 2026 [V]. No tunnels, no true ghat [I].
- **Stations.** **48 stations and halts between Palakkad Jn and Nagercoil Jn**, 50 counting both ends. Six are junctions: Pollachi, Dindigul, Madurai, Virudhunagar, Vanchi Maniyachchi and Tirunelveli. Madurai (7 platforms, 453-coach depot) and Tirunelveli (5 platforms, sixth being built, 270-coach depot) are big stations with pit lines [V].
- **Two reversals matter for the game.**
  - **At Palakkad Jn**, trains from the Shoranur side **reverse** to go to Pollachi. A 1.8 km Palakkad Town – Parli bypass was approved in February 2026 to end this, and isn't built [V]. **The game's own notes say the opposite** (`docs/palakkad-line-junctions.md` calls Shoranur to Pollachi "a straight run"); by the mapped track it describes, that reading looks wrong (see 2.6).
  - **At Nagercoil Jn**, the Tirunelveli and Thiruvananthapuram lines enter from the same end, so through trains either reverse or take a **0.90 km Nagercoil bypass** and call at Nagercoil Town instead [V/I]. The Kanniyakumari line leaves the other end, where the game's existing Nagercoil portal already is.
- **Bridges.** **No source publishes a bridge number, length or span arrangement for any bridge on this route.** That data lives in Southern Railway's internal bridge registers. What exists: the Madurai – Tuticorin doubling built **19 major and about 195–197 minor bridges**, and the Vanchi Maniyachchi – Nagercoil doubling planned **325 minor bridges** [V]. The big crossings are the **Vaigai** just north of Madurai (near certain), the **Thamirabarani** just south of Tirunelveli, the **Amaravathi** near Madathukulam and the **Vaippar** near Satur (probable) [I]. The game's pipeline already takes bridge lengths from OpenStreetMap spans, which is where real lengths will come from.
- **Terrain.** The route climbs from 84 m at Palakkad to a summit of about 394 m at Gomangalam, east of Pollachi, then falls gently to 133 m at Madurai and 38 m at Tirunelveli. It crosses a low saddle at about 95 m near North Panakudi and runs through the **Aralvaimozhi gap and the Muppandal wind farm** into Nagercoil [V/I]. Steepest average grade: about 1 in 143, below the Kerala–Tamil Nadu border [I].
- **Works under way.** Signalling for **130 km/h** on Dindigul – Tirunelveli and Tirunelveli – Thiruvananthapuram was sanctioned in April 2026. A final survey for **doubling Palakkad – Pollachi – Podanur** was approved in March 2026. A survey for **third and fourth lines Villupuram – Nagercoil (565 km, via Madurai and Tirunelveli)** was sanctioned in July 2026 [V]. None changes what to build now.
- **What the game needs (Part 6).** Read against the game's code today:
  - **It must be two lines, not one.** A line's axis must be under 380 km (`docs/rest-of-map.md`) [R]. Split at **Dindigul**: Dindigul – Nagercoil is 292 km of double line, Palakkad – Dindigul is 179 km of single line.
  - **It makes the game's first long ring of lines.** The chainage frames pick one fixed path between any two lines (`sim/line_frames.gd`) [R]. Round a 600 km ring, two paths can tie, and a position on the far side can be seen the long way round. This needs a look by whoever owns the frames before the ring is closed.
  - **About seven portals** for the lines that leave the route: to Podanur at Pollachi, Tiruchchirappalli and Karur at Dindigul, Rameswaram at Madurai, Tuticorin at Vanchi Maniyachchi, Tiruchendur and Tenkasi at Tirunelveli. The schema puts portals only at line ends, so each is a short stub line [R/I]. **Pollachi is a catch:** three single lines meet there, and the schema allows junctions only on double-line throats, so the Podanur link needs a schema change or waits [R].
  - **New terrain data: SRTM tile N09E078** (Madurai), and probably N10E078 for the horizon. Everything else is already downloaded [R/I].
  - **Size:** about 470 km more railway, roughly 60% more than today's map, about 7,000–8,000 new 512 m scenery tiles [I].
- **Suggested order (Part 7).** First **Dindigul – Madurai – Tirunelveli – Nagercoil**: double line, hangs off the coast only, and turns the Nagercoil portal's off-map Madurai and Tirunelveli trains into real running. Then **Palakkad – Pollachi – Dindigul**, the single line, which closes the ring.

**OpenStreetMap:** I couldn't reach OpenStreetMap, Overpass or Geofabrik from here, so this file has no track geometry. The game's pipeline reads the Geofabrik southern-zone extract, which covers all of Tamil Nadu [R]. Loops, platforms, bridge lengths and level crossings will come from it. As the game's own rule says, **the mapped track decides** where it disagrees with this file.

---

## Part 1. Which route

### 1.1 The candidates

| | **Route 1 (recommended)**: PGT – Pollachi – Palani – Dindigul – Madurai – Tirunelveli – NCJ | Route 2: via Coimbatore – Tiruppur – Erode – Karur – Dindigul | Route 3: via Podanur – Kinathukadavu – Pollachi, then Route 1 | Route 4a: via Erode – Karur – Tiruchchirappalli – Dindigul | Route 4b: via Kollam – Punalur – Sengottai – Tenkasi – Tirunelveli |
|---|---|---|---|---|---|
| **Length to NCJ** | **470.97 km** official (sum of division chainages); 471 by timetable [V/I] | about 588 km from PGT [I: PGT–CBE about 55 + CBE–NCJ 533 by the 16322 timetable]; 533 from CBE [V] | about 502 km from PGT; **about 459 km from CBE** [I] | about 96 km longer than Route 2 [I] | not a Palakkad-eastward route; Palaruvi Express PGT–Tuticorin is 537 km all the way round [V] |
| **Tracks** | PGT–POY single; POY–DG **single**; DG–MDU double (2007–10); MDU–TEN **double** (2020–23); TEN–NCJ **double** (2022–25) [V] | CBE–Erode double; **Erode–Karur single; Karur–DG single**; then double [V] | Podanur–POY single, then Route 1 [V] | Karur–TPJ single [S]; TPJ–DG double [V] | Kollam–Sengottai single, ghat with bankers; Sengottai–Tenkasi–TEN single [V/I] |
| **Electric** | Yes, throughout [V] | Yes [V] | Yes (Podanur–POY trial 20 Sept 2021) [V] | Yes | Yes since 31 Mar 2024 [V] |
| **Gauge history** | PGT–POY MG 1932, BG 16 Nov 2015; POY–Palani BG 9 Jan 2015; Palani–DG BG 2012; DG–MDU–TEN BG 1981/1993 [?]; TEN–NCJ built BG, opened 1981 [V] | Karur–DG BG 6 Aug 1988 [V] | Podanur–POY MG 1915, BG trains July 2017 [V] | | Punalur–Sengottai BG 31 Mar 2018 [V] |
| **Line speed** | PGT–POY 110; DG–POY 100 (110 proposed); DG–MDU 110; MDU–TEN 100–110; TEN–NCJ 100 or 110 [V/?]. 130 km/h signalling sanctioned for DG–TEN and TEN–TVC, Apr 2026 [V] | Erode–Karur–DG not found [?] | not found [?] | | 100, slow ghat [V] |
| **Daily through trains** | 16731/16732 Palakkad–Tiruchendur; 16343/16344 Amritha Express Thiruvananthapuram–Rameswaram via PGT–POY–DG–MDU; 22651/22652 Chennai–Palakkad via Karur–DG–Palani–POY; 16721/16722 Coimbatore–Madurai via POY [V] | 16321/16322 Coimbatore–Nagercoil (533 km, about 12 h) [V] | 16721/16722, 16765/16766 (2 a week), Coimbatore–Pollachi passengers [V] | Chennai trains, e.g. 20635/20636 Ananthapuri [V] | 16791/16792 Palaruvi Express [V] |
| **Divisions** | Palakkad to just past Pollachi; Madurai to Tirunelveli; Thiruvananthapuram from just south of Tirunelveli [V/?] | Palakkad, Salem, Madurai, Thiruvananthapuram [V] | Salem, Palakkad, Madurai [V] | Salem, Tiruchchirappalli, Madurai | Palakkad, Thiruvananthapuram, Madurai |

### 1.2 Why Route 1

1. **It's the shortest, by 117 km**, and it's the line that actually runs from Palakkad into Tamil Nadu's south. Palakkad's own trains to Tiruchendur and the Amritha Express to Rameswaram use it every day [V].
2. **It starts where the game already has track.** Palakkad Jn is built, and its roads 4 and 5 are the Pollachi line's roads, already laid and reached by a ladder (`docs/palakkad-line-junctions.md`) [R].
3. **It gives the game something new to drive and dispatch:** 179 km of single line with crossing stations, then 292 km of double line through two big junctions. The game has no long single line yet; Nilambur and Guruvayur are short branches [R/I].
4. **It's settled.** Every section is broad gauge, electric and, south of Dindigul, double. Route 2's single-line Erode–Karur–Dindigul middle is only now being doubled (target 2029–30) [V].
5. **Route 2 duplicates** what the game already has to Coimbatore and then runs 117 km further. Its one advantage, the Coimbatore–Nagercoil express, can be had from Route 1 later by adding the 40 km Podanur–Pollachi line (Route 3), which is already mapped into Podanur's west road in the game [R].
6. **Route 4b** (via Punalur and the Aryankavu tunnel) doesn't start from Palakkad at all. It would be its own loop off Kollam, with a real ghat, a 680 m tunnel (1903) and the 102.72 m Thirteen Arch bridge [V]. Worth a separate look one day; not this ask.

### 1.3 Distances along Route 1

Official chainages from the Railway Board and Southern Railway division maps (as on 1 April 2024), converted to km from Palakkad Jn [V/I]:

| Section | Official km | Notes |
|---|---:|---|
| PGT – POY | 57.87 | SR zonal map 2021 |
| POY – DG | 121.20 | MDU map. A second figure, 120.07, is the division boundary just short of Pollachi |
| DG – MDU | 62.05 | 432.90 → 494.95 on the Chennai "chord" chainage |
| MDU – MEJ | 127.66 | 494.95 → 622.61 |
| MEJ – TEN | 28.90 | |
| TEN – NCJ | 73.29 | 364.32 → 291.03 on the Ernakulam chainage. 70.70 km is the run to the division boundary |
| **Total** | **470.97** | India Rail Info's timetable km agree: TEN at 398, NCJ about 471 |

Conversions used below: Dindigul–Pollachi line, km from PGT = 179.07 − chainage. DG–MEJ, km = chainage − 253.83. MEJ–TEN, km = 368.78 + chainage. TEN–NCJ, km = 397.68 + (364.32 − chainage) [I].

Timetable km from PGT (16731) [V]: Palakkad Town 4, Pudunagaram 15, Kollengode 23, Muthalamada 31, Minatchipuram 42, Anaimalai Road 49, **Pollachi 58**, Gomangalam 73, **Udumalaipettai 87**, **Palani 121**, **Oddanchatram 146**, **Dindigul 179**, Ambaturai 190, Kodaikanal Road 201, Sholavandan 220, **Madurai 241**, Tirupparankundram 248, Tirumangalam 258, **Virudhunagar 284**, **Satur 311**, **Kovilpatti 333**, Kadambur 355, **Vanchi Maniyachchi 369**, Talaiyuthu 391, **Tirunelveli 398**. 16731 runs PGT 06:00 to TEN 13:25, about 54 km/h including stops [I].

The Ananthapuri Express (20635) runs TEN 650 → Nanguneri 678 → Valliyur 693 → Aralvaymoli 711 → **Nagercoil Town 727**, km from Chennai Egmore. It doesn't call at Nagercoil Jn (see Part 5) [V].

---

## Part 2. Stations, junctions and layouts

Same columns as `station-layouts.md` where the sources allow. "km" is from Palakkad Jn by official chainage where there is one, else India Rail Info's timetable km. Platform and track counts come from Wikipedia (W) and India Rail Info (IRI) and are **reported, not verified**. OSM will give the mapped roads.

### 2.1 Palakkad Jn – Pollachi Jn (Palakkad division; single, electric; MG 1932, closed 2008, BG 16 Nov 2015)

| # | Code | Station | km | Official | PF (W/IRI) | Tracks (W) | Halting trains (IRI) | Elevation | Notes |
|---|---|---|---:|---|---|---|---:|---|---|
| 1 | PGT | Palakkad Jn (Olavakkode) | 0 | 0.00 | 5 | 13 | – | 84 m (W) | Already in the game. Shoranur-side trains reverse here for Pollachi (2.6). MEMU shed |
| 2 | PGTN | Palakkad Town | 4 | – | 4 (1A, 1, 2, 3) | 5 | – | 84 m | Kerala. Rebuilt 2025. Pit line for Vande Bharat and Amrit Bharat sets under construction, due about Aug 2026 [V; finished? not found]. The approved Parli bypass would join here |
| 3 | PDGM | Pudunagaram | 15 | – | – | 3 | – | 114 m (IRI pdf, doubtful) | Kerala. Opened 1898 |
| 4 | VDK | Vadakannikapuram | about 20–21 [I] | – | 2 (totaltraininfo) | 1 | only the 56769 passenger stopped | – | Kerala. A one-track halt: no crossing here [I] |
| 5 | KLGD | Kollengode | 23 | – | – | – | – | – | Kerala. Amritha and 22651/22652 stop. Oottara level crossing nearby [V] |
| 6 | MMDA | Muthalamada | 31 | – | "PF 1, 2" in a timetable | – | – | 150 m (W) | Kerala. Probably a 2-platform crossing station [I] |
| 7 | MXM | Minatchipuram | 42 | – | – | – | – | 227 m (IRI pdf) | Kerala side of the border [I] |
| 8 | ANM | Anaimalai Road (S.G. Pudur) | 49 | – | – | – | – | 247 m | Tamil Nadu, Coimbatore district |
| 9 | POY | **Pollachi Jn** | 57.87 | 57.87 / DG 121.20 | 3 | 5 (3 platform lines, 1 stabling, 1 freight platform line) | 12 (2 start, 2 end) | 390 m (W) or about 293 m (town) [?] | Three single lines meet. NSG-5. Last Palakkad-division station |

No closed stations, cabins or block huts were found on this stretch [V].

### 2.2 Pollachi Jn – Dindigul Jn (Madurai division; single, electric)

Chainage runs from Dindigul (0.00) to Pollachi (121.20). The Palakkad/Madurai division boundary is at 120.07, about 59.0 km from PGT [V/I].

| # | Code | Station | km | Official (DG → PGT) | PF | Tracks | Halting | Elevation | Notes |
|---|---|---|---:|---|---|---|---:|---|---|
| 10 | GMGM | Gomangalam | 73.50 | 105.57 | – | – | – | 394 m | Code GMGM (IRI's pdf says GMG). **Probable summit of the route** [I] |
| 11 | UDT | Udumalaipettai | 87.04 | 92.03 | 3 | – | 14 | 371 m | NSG-5. Tiruppur district |
| 12 | MVRD | Maivadi Road | 96.57 | 82.50 | – | – | – | 334 m | 16721/16722 stop |
| 13 | MDKM | Madathukulam (H) | 99.78 | 79.29 | – | – | – | 305 m | **Halt** on the official map. Probably near the Amaravathi crossing [I] |
| 14 | PPTR | Pushpattur | 106.89 | 72.18 | – | – | – | 332 m | |
| 15 | PLNI | **Palani** | 120.77 | 58.30 | 3 | 7 | 16 | 322 m | NSG-4. Pilgrim town (Murugan temple on the hill). **Amrit Bharat station inaugurated 11 Oct 2026** [V] |
| 16 | CHPT | Chatrappatti | 136.28 | 42.79 | – | – | – | 301 m | |
| 17 | ODC | Oddanchatram | 146.23 | 32.84 | – | – | – | 300 m | |
| 18 | API | Akkaraippatti | 168.36 | 10.71 | – | – | – | 254 m | |
| 19 | DG | **Dindigul Jn** | 179.07 | 0.00 / chord 432.90 | 5 | – | 116 (3 start, 3 end) | 280–287 m | NSG-3. Four lines meet (2.6) |

The stop list is confirmed by two all-stations timetables (16721/16722 and 56769) [V]. **Block sections between Pollachi and Dindigul [I]:** POY–GMGM 15.6 km, GMGM–UDT 13.5, UDT–MVRD 9.5, MVRD–PPTR 10.3 (with the MDKM halt between), PPTR–PLNI 13.9, PLNI–CHPT 15.5, CHPT–ODC 10.0, **ODC–API 22.1 km, the longest**, API–DG 10.7. Which stations have crossing loops isn't published; OSM will show it. If ODC–API has no loop between, it will be the capacity limit of the single line [I].

### 2.3 Dindigul Jn – Madurai Jn (Madurai division; double, electric)

| # | Code | Station | km | Chord ch. | PF | Tracks | Halting | Elevation | Notes |
|---|---|---|---:|---|---|---|---:|---|---|
| 19 | DG | Dindigul Jn | 179.07 | 432.90 | 5 | – | 116 | 280 m | |
| 20 | ABI | Ambaturai | 190.19 | 444.02 | – | – | – | – | |
| 21 | KQN | Kodaikanal Road | 201.02 | 454.85 | – | – | – | 238 m | Station for the Kodaikanal hills. Dates from 1875 |
| 22 | VDP | Vadippatti | 212.09 | 465.92 | – | – | – | 192 m | |
| 23 | SDN | Sholavandan | 219.83 | 473.66 | – | – | – | 165 m | Amrit Bharat station (Sept 2025 list) |
| 24 | SER | Samayanallur | 228.62 | 482.45 | – | – | – | – | |
| 25 | KON | Kudal Nagar | 237.37 | 491.20 | – | – | – | – | Madurai suburb. Goods and stabling role [?]. North bank of the Vaigai |
| 26 | MDU | **Madurai Jn** | 241.12 | 494.95 | 7 | 11 | 86 (23 start, 24 end) | 133 m | NSG-2. See 2.7 |

### 2.4 Madurai Jn – Tirunelveli Jn (Madurai division; double, electric)

| # | Code | Station | km | Official | PF | Tracks | Halting | Elevation | Notes |
|---|---|---|---:|---|---|---|---:|---|---|
| 27 | TDN | Tirupparankundram | 247.80 | 501.63 | – | – | – | 145 m | NSG-5. Yard remodelled with Madurai's |
| 28 | TMQ | Tirumangalam | 258.44 | 512.27 | – | – | – | 129 m | NSG-5 |
| – | SVK | Sivarakottai | about 268 [I] | not on the official map | 0 (RailYatri) | – | none | – | **Status unknown**: a code but no trains. Probably closed or a block station. Leave out [G] |
| 29 | KGD | Kalligudi | 272.89 | 526.72 | – | – | – | – | NSG-6 |
| 30 | VPT | **Virudunagar Jn** | 284.30 | 538.13 "Chord" / 621.85 "Main" | 4 | 7 | 100 | 101 m | The two chainages are distance labels (via Dindigul or via Manamadurai), not two tracks [I] |
| 31 | TY | Tulukapatti | 299.62 | 553.45 | – | – | – | – | |
| 32 | SRT | Satur | about 310 | code only on the map | 2 | – | 58 | – | Stands on the Vaippar [I] |
| 33 | NLL | Nalli | 320.92 | 574.75 | – | – | none stopping | – | Probably a block or crossing station only [I] |
| 34 | CVP | Kovilpatti | 332.48 | 586.31 | 3 | 4 | – | 90 m | NSG-4. Opened 1876 |
| 35 | KPM | Kumarapuram | 342.96 | 596.79 | – | – | – | – | |
| 36 | KDU | Kadambur | 354.79 | 608.62 | – | – | – | 90 m | Has a PF "3A" [V] |
| 37 | MEJ | **Vanchi Maniyachchi Jn** | 368.78 | 622.61 | 3 (IRI) / 4 (W) | 6 | 20 | 70 m | Tuticorin branch leaves here; 0.74 km MEJ bypass (2.6). "Large curve toward the Tirunelveli end"; most trains pass at about 90 km/h [V] |
| 38 | NRK | Naraikkinar | 375.56 | MEJ + 6.78 | – | – | – | 50 m | |
| 39 | GDN | Gangaikondan | 383.17 | MEJ + 14.39 | – | – | – | – | Tirunelveli's goods work moved here [V] |
| 40 | TAY | Talaiyuthu | 390.88 | MEJ + 22.10 | – | – | – | 47 m | |
| 41 | TEN | **Tirunelveli Jn** | 397.68 | MEJ + 28.90; ERS 364.32 | 5 (sixth being built) | 8 | 60 (22 start, 25 end) | 38 m | NSG-2 or -3. See 2.7 |

Wikipedia says the Madurai–Tirunelveli line has 18 stations and lists 14. The official map gives the 16 above, plus SVK with unknown status [V/?].

### 2.5 Tirunelveli Jn – Nagercoil Jn (Madurai division to the boundary at 361.73, then Thiruvananthapuram division; double, electric; opened 1981)

| # | Code | Station | km | ERS ch. | Cat. | Elevation | Notes |
|---|---|---|---:|---|---|---|---|
| 41 | TEN | Tirunelveli Jn | 397.68 | 364.32 | NSG-2 | 38 m | |
| 42 | MP | Melappalaiyam | 401.28 | 360.72 | HG-3 halt | – | East bank of the Thamirabarani [V]. TEN–MP second line opened Jul 2025 |
| 43 | SGLM | Sengulam | 412.42 | 349.58 | NSG-6 | – | No passenger stops found. Probably a crossing/block station [I] |
| 44 | NNN | Nanguneri | 425.77 | 336.23 | NSG-5 | 71 m | |
| 45 | VLY | Valliyur | 439.81 | 322.19 | NSG-4/5 | 91 m | 3 platforms |
| 46 | NPK | North Panakudi | 447.51 | 314.49 | NSG-6 | 95 m | **Southern summit** [I] |
| 47 | KVLK | Kaval Kinaru (H) | 451.56 | 310.44 | halt | – | Mouth of the Aralvaimozhi gap. Missing from Wikipedia's list |
| 48 | AAY | Aralvaymoli | 458.10 | 303.90 | NSG-6 | 79 m | Muppandal wind farm around it |
| 49 | THX | Tovalai (H) | 461.35 | 300.65 | HG-3 halt | 63 m | |
| 50 | NCJ | **Nagercoil Jn** | 470.97 | 291.03 | NSG-3 | 11 m (IRI) or 38 m (W) | Already in the game. Part 5 |

Beyond NCJ, already in the game: Nagercoil Town (NJT), 5.04 km toward Thiruvananthapuram. Kanniyakumari is 15.51 km the other way [V].

### 2.6 Junctions and how trains run through them

| Junction | km | Lines | How trains run | Source |
|---|---:|---|---|---|
| **Palakkad Jn (PGT)** | 0 | Shoranur (west), Coimbatore (east), Pollachi (via Palakkad Town, single) | **Shoranur-side trains reverse here for Pollachi.** The Amritha Express halts 20 min (a locomotive reversal). The 1.80 km Palakkad Town – Parli bypass (Rs 163.57 crore, approved 9 Feb 2026) is "aimed at eliminating engine reversals at Palakkad Junction" and should save 40–44 min per passenger train [V]. A train from the Coimbatore side probably runs straight through onto the Pollachi line [I] | Onmanorama 9 Feb 2026; IRI Amritha timetable; earlier research Part 3.5 |
| **Pollachi Jn (POY)** | 57.87 | Palakkad (W), Podanur/Coimbatore (N), Dindigul (E); all single | No reversal Palakkad ↔ Dindigul (22651) or Coimbatore ↔ Dindigul (16722). So the Palakkad and Podanur lines enter from the same end, and Palakkad ↔ Coimbatore via Pollachi would reverse [I] | RailYatri 22651, 16722 |
| **Dindigul Jn (DG)** | 179.07 | Tiruchchirappalli (NE, double), Karur (N, single), Madurai (S, double), Palani (W, single) | Palani → Madurai runs through (16731, 16722). **Karur → Palani reverses** (22651 flagged). So the Palani and Karur lines enter at the north end [I] | RailYatri 22651, 16722 |
| **Madurai Jn (MDU)** | 241.12 | Dindigul (N), Virudhunagar (S), Bodinayakanur (W, electrified Jul 2025), Manamadurai/Rameswaram (SE via Madurai East) | Through. Since the 2023 remodel: electronic interlocking with simultaneous reception and despatch at both ends; shunting kept off the running lines [V] | railwaysyearbook 2023 |
| **Virudunagar Jn (VPT)** | 284.30 | Madurai (N), MEJ (S), Tenkasi via Sivakasi and Rajapalayam (W, single), Manamadurai via Aruppukkottai (NE, single) | Through | MDU map |
| **Vanchi Maniyachchi Jn (MEJ)** | 368.78 | Virudhunagar (N), Tirunelveli (S), Tuticorin (E, double since 2023) | Through for Madurai → Tirunelveli. The map lists a **0.74 km "MEJ bypass"** joining the Tirunelveli side to the Tuticorin side, probably so Tirunelveli ↔ Tuticorin trains needn't reverse [I] | MDU map; IRI |
| **Tirunelveli Jn (TEN)** | 397.68 | MEJ (N), Nagercoil (S), Tenkasi (W, 72.02 km), Tiruchendur (E, 61.57 km, via Palayamkottai) | Madurai → Nagercoil through (16127, 12633). Tenkasi ↔ Madurai probably reverse [I] | Wikipedia; RailYatri |
| **Nagercoil Jn (NCJ)** | 470.97 | Tirunelveli, Thiruvananthapuram, Kanniyakumari | Tirunelveli and Thiruvananthapuram lines share one end; Kanniyakumari leaves the other. Part 5 | TVC map; timetables |

**The game's notes disagree at Palakkad.** `docs/palakkad-line-junctions.md` (6 December) reads the mapped Pollachi line as leaving Palakkad Jn's **west** end, towards Shoranur, joining the two Up-side roads at their west end and then curving south to Palakkad Town. From that it concludes "Shoranur to Pollachi is a straight run, and Coimbatore to Pollachi would mean reversing" [R]. But a line that leaves the west end heading west can only be reached straight from the **east**: a train arriving from Shoranur (from the west) has to back out the way it came. That matches the reversal at Palakkad that the press, the timetables and the bypass all describe. **So I think the geometry in that doc is right and its conclusion is the wrong way round** [I]. Check on the mapped track before building. `docs/reversing.md` repeats it ("at Palakkad Jn trains for Palakkad Town and Pollachi") without saying which way [R].

### 2.7 The big stations

**Palakkad Jn (PGT).** Already built: five roads on the mapped tracks, with roads 4 and 5 (+23.1 m, +28.7 m) being the Pollachi line's own roads, reached from the Up lane by a 302 m ladder at 25 km/h [R]. In reality Pollachi trains start and finish there [R/V]. The Pollachi line leaves by two west-end crossovers (OSM 554711453, 554711452) [R].

**Palakkad Town (PGTN).** 4 platforms (1A, 1, 2, 3), 5 tracks; single line both ways. Rebuilt 2025. A pit line for Vande Bharat and Amrit Bharat sets was due about August 2026 [V; completion not found]. The approved 1.8 km link to Parli would make it a junction [V].

**Pollachi Jn (POY).** 3 platforms; 5 tracks: 3 platform lines, 1 stabling line, 1 freight platform line [V]. All three lines single and electric. Opened 1890 (the Podanur line); BG 2015–17. "Railway Board to restore Pollachi Junction to pre-broad-gauge level" was a headline seen only in search [S]; its content is unknown.

**Palani (PLNI).** 3 platforms, 7 tracks [V]. Several loops for a single line, probably to handle pilgrim specials [I]. New station building opened 11 Oct 2026 under Amrit Bharat (Rs figure not found) [V].

**Dindigul Jn (DG).** 5 platforms; the fifth was built behind the booking office about 2014–15 [V]. Double to Tiruchchirappalli and Madurai; single to Karur and Palani. Amrit Bharat works Rs 22.71 crore [V]. Remodelling DPR tendered [V].

**Madurai Jn (MDU).** 7 platforms, 11 tracks [V]. Remodelled in 2023: platform 7 added, platform 6 extended from 445 m to 610 m for 24-coach rakes, separate Up and Down lines through the station, shunting separated, electronic interlocking [V]. **Coaching depot: 453 coaches, 4 pit lines** (I–III hold 26 coaches, IV holds 24), on the **west** side; an accident relief train with a 140 t crane [V]. Old metre-gauge lines became goods lines [V]. Amrit Bharat redevelopment Rs 347.47 crore, due November 2026; whether it finished isn't known [V/?].

**Virudunagar Jn (VPT).** 4 platforms, 7 tracks; NSG-3; 100 halting trains [V]. Amrit Bharat Rs 30.55 crore [V].

**Vanchi Maniyachchi Jn (MEJ).** 4 platforms (W) or 3 (IRI), 6 tracks; the 0.74 km bypass towards Tuticorin [V/I].

**Tirunelveli Jn (TEN).** 5 side platforms, 8 tracks; **platform 6 and yard remodelling** under Amrit Bharat (Rs 92.8 crore, 60% done in Nov 2025, target Feb 2026; finished? not found) [V/?]. **Coaching depot: 270 coaches including a Vande Bharat rake, 3 pit lines** of 26 coaches [V]. Goods work moved to Gangaikondan [V]. Over the yard runs the **Thiruvalluvar bridge**, a two-tier road bridge about 800 m long with 25 spans (13 bowstring arches of 30.30 m and 12 RCC spans of 11.72 m), opened 1972 [V]. A strong landmark for the game [G].

**Nagercoil Jn (NCJ).** Already in the game. 4 platforms, 12 tracks (W); 13 mapped roads at the game's transect [R]. Coaching depot (opened 1979): 485 coaches, 4 platforms, 3 pit lines, 4 stabling lines, 2 sick lines [V]. Platforms 2 and 3 are an island [V].

### 2.8 Depots and sheds on the route

- **Coaching depots:** Madurai (453 coaches, 4 pit lines), Tirunelveli (270, 3 pit lines), Nagercoil (485, 3 pit lines, already a depot station in the game) [V/R].
- **Stabling:** a stabling line at Pollachi [V]; Palakkad Town's new pit line [V/?].
- **Locomotive sheds:** none found on the route [V]. The nearest are off-route [I].
- **Goods:** Gangaikondan (Tirunelveli's goods), Kudal Nagar (Madurai goods and stabling) [V/?]. Freight platform line at Pollachi [V].

---
## Part 3. Bridges and civil engineering

### 3.1 What can and can't be known

**No source on the open web gives a bridge number, length, span arrangement or girder type for any bridge between Palakkad and Nagercoil.** That data sits in Southern Railway's bridge registers, track charts and the Commissioner of Railway Safety's inspection reports, none of which are published. Press reports of CRS inspections name the section and the date, never the bridges [V]. So this part gives:

- every hard fact that exists: bridge counts by project, dates, speeds, flood damage, one named road bridge;
- the river crossings the line **must** make, worked out from river courses and station positions, each with a confidence;
- how the game gets real lengths anyway.

**How the game gets real bridge lengths.** The Palakkad line's generator already reads OSM `bridge=yes` ways and builds deck spans from them; the Palakkad line got 15 mapped bridges that way (`docs/palakkad-line.md`, `docs/real-bridges.md`) [R]. OSM in South India usually maps the large river bridges and many minor ones, with start and end points accurate to a few metres, but rarely the span arrangement [I]. So the new lines get lengths and positions from OSM, and span counts stay a guess unless someone finds photos [G].

### 3.2 River crossings in route order

Confidence: **H** near certain, **M** probable, **L** possible. km from PGT. "n/f" = not found.

| # | River | Between | ≈ km | Conf. | Facts | Doubled? |
|---|---|---|---:|---|---|---|
| 1 | Kalpathy / Kannadi streams (Bharathapuzha system) | PGT – PGTN – Pudunagaram | 2–15 | M | n/f. Streams drain north-west to the Bharathapuzha [I] | Single. Doubling only at survey stage (FLS approved Mar 2026) |
| 2 | Gayathripuzha headwaters | Kollengode – Muthalamada | 23–31 | M | n/f. The Gayathripuzha rises around Muthalamada and Kollengode [I] | Single |
| 3 | Aliyar and the PAP canals | Minatchipuram – Anaimalai Road – Pollachi | 42–58 | M | n/f. Pollachi "sits on the banks of the Aliyar" (Wikipedia) [V]. The Parambikulam–Aliyar Project canals cross the plain here [I] | Single |
| 4 | Palar / Uppar (Amaravathi basin) | Pollachi – Gomangalam – Udumalaipettai | 58–87 | L | n/f. East of the summit the drainage turns to the Cauvery basin [I] | Single |
| 5 | **Amaravathi** | Udumalaipettai – **Madathukulam** – Pushpattur | 90–105 | M | n/f. The Amaravathi flows north from its dam past Kallapuram and Kaniyur; the line runs west–east across it, so it must cross once, probably near Madathukulam. **Likely the longest bridge between Pollachi and Dindigul** [I] | Single |
| 6 | Shanmuganadhi | Pushpattur – Palani | 110–121 | M | n/f. Flows past Palani (Wikipedia, Amaravathi tributaries) [V/I] | Single |
| 7 | Nanganji / Kodavanar headwaters | Palani – Oddanchatram – Akkaraippatti – Dindigul | 121–179 | M | n/f. Rise in the Palani hills (Wikipedia) [V/I] | Single |
| 8 | Sirumalai streams (Vaigai basin) | Dindigul – Ambaturai – Kodaikanal Road | 179–201 | M | n/f | Double |
| 9 | Marudhanadhi / Manjalar | Kodaikanal Road – Vadippatti – Sholavandan | 201–220 | L | n/f | Double |
| 10 | **Vaigai** | **Kudal Nagar – Madurai Jn** | 238–241 | **H** | n/f. Kudal Nagar is on the north bank, Madurai Jn south of the river, so the line crosses the Vaigai just north of the station. The **Sellur road overbridge** (level crossing 363) is on this approach [S]. A slide deck says Madurai's Vaigai railway bridges date from 1985 and 1995, naming none [S] | Double: probably two parallel bridges [I] |
| 11 | Gundar headwaters / Kamandala Nadhi | Tirupparankundram – Tirumangalam – Kalligudi | 248–273 | L | n/f | Second line 2021–23 |
| 12 | Kowsika / Arjuna | Kalligudi – Virudhunagar – Tulukapatti | 273–300 | L | n/f | Second line 2021 |
| 13 | **Vaippar** | **Satur – Nalli** (just south of Satur) | 312–315 | M | n/f. Satur stands on the Vaippar, which flows east to the sea; the line must cross it. **Probably one of the bigger "major bridges" of the Madurai–Tuticorin doubling** [I] | Second line 2021–23 |
| 14 | Uppodai / Karamaniyar streams | Kovilpatti – Kadambur – Vanchi Maniyachchi | 333–369 | L | n/f | First doubled stretch, 2020 |
| 15 | Unnamed bridge, possibly the **Chittar** | **Talaiyuthu – Gangaikondan** | 384–391 | **Fact for the bridge**; M that it's the Chittar | **17–19 Dec 2023 floods: earth slip on a bridge approach bank, ballast washed out; restored in about a day** (DT Next 19 Dec 2023) [V]. The Chittar joins the Thamirabarani near Tirunelveli from the north-west, so this is a likely candidate [I] | Double |
| 16 | **Thamirabarani** | **Tirunelveli Jn – Melappalaiyam** | 398–401 | M | n/f. Melappalaiyam is on the river's **east bank** (Wikipedia) and TEN on the town side, so the Nagercoil line almost certainly crosses within 2 km of TEN [I]. The line was built new as broad gauge, opened 8 Apr 1981, so the bridge has no metre-gauge predecessor [V]. **TEN – Melappalaiyam (3.6 km) was one of the last stretches doubled, dedicated 26 Jul 2025**; a new river bridge would explain why [V/I] | Double since Jul 2025 |
| 17 | Pachaiyar | Melappalaiyam – Sengulam – Nanguneri | 402–426 | M | n/f. Rises in the Kalakkad forests, joins the Thamirabarani near Tharuvai (Wikipedia) [V/I] | Double since Feb 2024 |
| 18 | Nambiyar / Hanumanadhi / Karumeniyar | Nanguneri – Valliyur – Panakudi | 426–448 | M | n/f. Seasonal rivers off Mahendragiri with sudden monsoon floods [I] | Double since 2022–24 |
| 19 | Streams through the Aralvaimozhi gap | Panakudi – Kaval Kinaru – Aralvaymoli – Tovalai | 448–461 | L | n/f | Double since 2022–25 |
| 20 | **Pazhayar** and the Nanjil Nadu channels | Tovalai – Nagercoil Jn | 461–471 | M | n/f. The Pazhayar flows through Nagercoil [I] | Double since Jul 2025 |

**Off the route but next to it, for the stub lines:**
- **Thamirabarani on the Tiruchendur branch**, near Tirunelveli. Built 1922 for metre gauge; piers strengthened in 1978; **girders replaced with prestressed concrete Feb–Jun 2015 at over Rs 8 crore** (Business Standard / PTI, 8 Aug 2015) [V]. The Tiruchendur line opened 1923, 60 km, single, electric, 110 km/h [V].
- **Tiruchendur branch, Dec 2023:** embankment washed out over about 1 km between Srivaikuntam and Seydunganallur; the worst gap was **400 m long and 3–7 m deep**, rails hanging in the air; engineers called it worse than 1992 [V].
- **Tuticorin branch, Dec 2023:** floodwater above danger level at **9 bridges** between Tattaparai and Milavittan [V].

### 3.3 Bridge counts by project (the only published numbers)

| Section | Work | Major | Minor | Source |
|---|---|---:|---:|---|
| Madurai – Vanchi Maniyachchi – Tuticorin (160 km) | Doubling 2018–23, RVNL | **19** | **195** (Metro Rail News Sept 2022) or **197** (Rail Analysis Jan 2024); 205 at planning | [V] |
| Vanchi Maniyachchi – Tirunelveli – Nagercoil (102 km) | Doubling 2018–25 | n/f | **325** (planning figure, IRI blog about 2019) | [V] |
| Villupuram – Dindigul (not on route, for scale) | Doubling to 2018 | 50 | 600 | Kollidam 870 m and Cauvery 600 m are the longest [V] |

About 30 km of the Madurai–Tuticorin project is the Tuticorin branch, so the main line from Madurai to Vanchi Maniyachchi probably has **15–17 of the 19 major bridges** [I]. "Major" on Indian Railways means a bridge with a total waterway of 18 m or more, or a clear span of 12 m or more; most are well under 100 m [I, from IR definitions, not checked against a source this time].

**Likely bridge types [I]:** minor bridges on the 1981 broad-gauge line and the 2008–15 conversions are mostly RCC slabs and box culverts. Major ones are prestressed-concrete or steel plate girders of 12.2–30.5 m spans on masonry or concrete piers. The 2018–25 doubling bridges are mostly PSC girders or RCC boxes beside the old bridge. None of this is confirmed for any one bridge here.

### 3.4 Gradients, summits and the Aralvaimozhi gap

**There is no ghat on this route** and no published ruling gradient for any section. The averages below are worked from station elevations (India Rail Info, Wikipedia), so treat them as a shape, not a figure for signs [I].

| Stretch | Rise / fall | Distance | Average grade [I] |
|---|---:|---:|---|
| PGT (84 m) → Pudunagaram (114) | +30 m | 15 km | 1 in 500 |
| Pudunagaram → Muthalamada (150) | +36 m | 16 km | 1 in 440 |
| Muthalamada → Minatchipuram (227) | +77 m | 11 km | **1 in 143, the steepest stretch** |
| Minatchipuram → Anaimalai Road (247) | +20 m | 7 km | 1 in 350 |
| Anaimalai Road → Pollachi (about 293) | +46 m | 9 km | 1 in 196 |
| Pollachi → **Gomangalam (394), summit** | +101 m | 15 km | 1 in 149 |
| Gomangalam → Udumalaipettai (371) → Palani (322) | −72 m | 48 km | 1 in 670 down |
| Palani → Oddanchatram (300) → Dindigul (280) | −42 m | 58 km | about 1 in 1,400 |
| Dindigul → Kodaikanal Road (238) | −42 m | 22 km | 1 in 520 |
| Kodaikanal Road → Sholavandan (165) | −73 m | 19 km | **1 in 260, down off the Dindigul plateau into the Vaigai valley** |
| Sholavandan → Madurai (133) | −32 m | 21 km | 1 in 650 |
| Madurai → Tirunelveli (38) | −95 m | 157 km | 1 in 1,650 (black-cotton plain) |
| Tirunelveli → Valliyur (91) → **North Panakudi (95), southern summit** | +57 m | 50 km | 1 in 880 |
| North Panakudi → Aralvaymoli (79) → Tovalai (63) → Nagercoil (11 or 38) | −57 to −84 m | 24 km | 1 in 300–420 |

**The western watershed.** The line climbs out of the Palakkad Gap onto the Pollachi plateau and crosses the divide between the west-flowing Bharathapuzha and the east-flowing Amaravathi–Cauvery around Pollachi and Gomangalam, about 390 m up [I]. In the 2015 safety trial trains ran Pollachi – Palakkad Town at about 100 km/h average, and in 2014 Pollachi – Palani took under an hour non-stop, so nothing on the climb restricts speed much [V]. Pollachi's elevation conflicts: 390 m on the station infobox and 293 m for the town. A 1 in 63 climb from Anaimalai Road to 390 m is implausible, so 293–300 m is the better figure for the station [I].

**The Aralvaimozhi gap.** A low gap at the southern end of the Western Ghats, between the Mahendragiri massif and the Kanniyakumari hills; historically the Travancore frontier, with a fort taken in 1809 (Wikipedia) [V]. The railway goes **through** it, not over it: stations stay between 63 and 95 m, with the saddle near North Panakudi [I]. The **Muppandal wind farm**, about 1,500 MW and often called Asia's largest single-site wind farm, lies in Aralvaimozhi panchayat, because the gap funnels the south-west monsoon wind [V]. No wind speed restriction for trains was found [V]. For the game: rows of turbines on both sides from about Kaval Kinaru to Tovalai, and the Mahendragiri hills (ISRO's propulsion complex is on them) as the backdrop [G].

**Other landmarks for the scenery [G]:** Palani's hill temple (Murugan) beside the line; Dindigul's rock fort; the Sirumalai hills between Dindigul and Kodaikanal Road with the Palani hills to the west; Madurai's Meenakshi temple towers south of the station; the Thiruvalluvar two-tier bridge over Tirunelveli yard; Mahendragiri and the turbines at Aralvaimozhi.

### 3.5 Tunnels and cuttings

**No tunnels** on Palakkad – Nagercoil [I, fairly confident: no source mentions one, and the terrain doesn't call for one]. The tunnels near Nagercoil are on the Thiruvananthapuram side, already in the game's coast line [V/R].

No notable cuttings were found in sources. Likely places for cuttings [I]: the climb from Muthalamada to Minatchipuram (the steepest grade, through laterite foothills), the descent from Kodaikanal Road to Sholavandan past the Sirumalai foothills, and the narrowest part of the Aralvaimozhi gap. OSM may tag `cutting=yes` on some ways; the terrain step will show the rest [G].

### 3.6 Speeds

| Section | Speed | Source |
|---|---|---|
| Palakkad Jn – Pollachi | Maximum **110 km/h**; 2015 trial averaged about 100 | Wikipedia; covaipost 2015 [V] |
| Pollachi – Palani | Trial maximum **120 km/h** (Nov 2014). The working speed is reported as 100, with 110 proposed | blog; A notes [V/?] |
| Dindigul – Madurai | 110 km/h | [V] |
| Madurai – Tirunelveli | 100 km/h (Wikipedia, probably old); doubling trials at **120 km/h** (Tattaparai – MEJ, 2020) | [V] |
| Tirunelveli – Nagercoil | 100 km/h (Wikipedia), 110 (SR, Jan 2023), 90 on the new Valliyur–Aralvaimozhi line when it opened in 2022 | [V/?] |
| Dindigul – Tirunelveli and Tirunelveli – Thiruvananthapuram | **Double distant signalling for 130 km/h sanctioned**, Rs 37.14 crore (220 km) and Rs 29.42 crore (142 km), Apr 2026 | DT Next [V] |

**Permanent speed restrictions:** none published. Likely places [I]: turnouts at the junctions (PGT, POY, DG, MDU, VPT, MEJ, TEN, NCJ; typically 15–30 km/h), the curve into Pollachi where three lines meet, the "large curve" at Vanchi Maniyachchi (trains pass at about 90 km/h) [V], the Vaigai and Thamirabarani bridge approaches, and the reverse curves through the Aralvaimozhi gap. For the game, speed signs come from curve radius as on the existing lines (`docs/route-extension-plan.md`: game speeds 130/110 with curve limits) [R/G].

### 3.7 Level crossings, road bridges and underbridges

- **No unmanned level crossings remain.** Madurai division planned to close all 376 of its unmanned crossings (about 2012); Indian Railways removed every unmanned crossing on broad-gauge running lines by **31 Jan 2019**, and built 11,945 road over- and underbridges in 2014–24 (Lok Sabha, 24 Jul 2024) [V]. So every crossing left is manned and interlocked, with gates.
- **Named crossings and road bridges [V/S]:**
  - Palakkad: Olavakkode, Robinson Road and Yakkara Road gates; the **G.B. Junction road overbridge** at Palakkad Town, which replaced the Shakunthala Junction crossing [V].
  - Kollengode: the **Oottara** gate [V].
  - Madurai: the **Sellur road overbridge** at crossing 363 (Kudal Nagar – Madurai), with a new arm opened about Nov 2023 [S].
  - Tirunelveli: the **Thiruvalluvar bridge**, about 800 m, 25 spans (13 bowstring arches of 30.30 m, 12 RCC spans of 11.72 m), opened 1972, a two-tier road bridge over the yard [V].
  - Tiruchendur branch: crossings 4 (Kulavanigarpuram) and 6 (Thiyagarajanagar), where road bridges are asked for [V].
- **Counts per section:** not published anywhere I could reach. OSM tags `railway=level_crossing` nodes, so the game's features step can count and place them as it does on the Palakkad line [R/G].
- **Wildlife:** no elephant strikes found on Palakkad – Pollachi; it runs through farmland, with Anaimalai Tiger Reserve 10–15 km south of Pollachi [I]. The elephant problem is on the Walayar main line, already in the game (45 km/h at night, 13 deaths in five years to 2021) [V/R].

### 3.8 The Kerala – Tamil Nadu border

- Muthalamada (km 31) and Minatchipuram (km 42) are in Kerala; Anaimalai Road (km 49) and Pollachi are in Tamil Nadu [V].
- **So the border crosses the line between Minatchipuram and Anaimalai Road**, probably 1–3 km east of Minatchipuram near the Meenakshipuram – Gopalapuram road check post [I].
- Deccan Chronicle (Aug 2015) said "22 km of the route lies in Tamil Nadu", which would put the border near km 36 [V]. I weigh that lower, since both Kerala stations are well documented [I].
- The railway division boundary is not the state border: Palakkad division runs to just past Pollachi, Madurai division from there to Melappalaiyam, and Thiruvananthapuram division from just south of Tirunelveli to Nagercoil and beyond [V].

---

## Part 4. Works, past and planned, with dates

Built works are "as built" in the game; planned works are left out until opened, per `docs/route-extension-plan.md` [R].

| Date | Work | Section | km | Status | Source |
|---|---|---|---:|---|---|
| 1875–76 | Metre gauge opens (South Indian Railway main line) | Trichy – Dindigul – Madurai – Tirunelveli | – | – | Wikipedia [V] |
| 1898 or 1932 [?] | Metre gauge opens | Palakkad – Pollachi – Dindigul | – | – | Wikipedia (two dates) [V] |
| 8 Apr 1981 | New broad-gauge line opens | Tirunelveli – Nagercoil | 73 | – | Wikipedia [V] |
| 1981 or 1993 [?] | Broad gauge | Madurai – Tirunelveli (built alongside the metre gauge) | 157 | – | Wikipedia vs SR timeline [V/?] |
| 2007–10 | Doubling | Dindigul – Madurai | 62 | Done | Lok Sabha 22 Apr 2010 [V] |
| 2012 | Broad gauge services | Dindigul – Palani | 58 | Open | SR timeline [V] |
| Dec 2012 – Aug 2013 | Electrification | Tirunelveli – Nagercoil | 75 | Done | [V] |
| Aug 2013 | Electrification | Dindigul – Virudhunagar | 105 | Done | [V] |
| 3 Jan 2015 | Electrification complete | Madurai – Tirunelveli | 157 | Done | Wikipedia [V] |
| 9 Jan 2015 | Broad gauge services | Palani – Pollachi | 63 | Open | Wikipedia [V] |
| 16 Nov 2015 | Broad gauge services | Pollachi – Palakkad | 58 | Open | Wikipedia [V] |
| Mar / Jul 2017 | Broad gauge | Podanur – Pollachi | 40 | Safety check 24 Mar; trains Jul | Wikipedia [V] |
| 2 Aug 2017 | Cabinet sanction | Madurai – Vanchi Maniyachchi – Tuticorin 160; Vanchi Maniyachchi – Tirunelveli – Nagercoil 102; Thiruvananthapuram – Kanniyakumari 86.56 | 349 | Sanctioned | Indian Infrastructure [V] |
| Mar 2020 | Doubling | Kadambur – Vanchi Maniyachchi – Gangaikondan; MEJ – Tattaparai | 45 | Safety check 9–11 Mar | RailPost [V] |
| Mar 2021 | Doubling | Tirumangalam – Tulukapatti – Virudhunagar | about 26 [I] | Safety check 19–20 Mar | RailPost [V] |
| Sept 2021 | Electrification | Podanur – Pollachi | 40 | Trial 20 Sept | Wikipedia [V] |
| about Mar 2022 | Electrification | Palani – Pollachi – Palakkad Town | about 117 [I] | Safety check | webjosh (page down) [S] |
| 29 Apr 2022 | Doubling | Valliyur – Aralvaymoli | 18.29 | Open, 90 km/h | Navjeevan Express [V] |
| 13–24 Sept 2022 | Electrification | Dindigul – Palani | 58 | Electric trains 24 Sept | Wikipedia [V] |
| 7 Mar 2023 | Doubling | Tirupparankundram – Tirumangalam | 17.20 | Done | DT Next [V] |
| 24 Mar 2023 | Doubling | Nanguneri – Melappalaiyam | about 20 [I] | Safety check | DT Next [V] |
| 25 Apr 2023 | Dedication | Dindigul – Palani – Palakkad electrified | 179 | Dedicated | businessminutes [V] |
| 13 Jul 2023 | Doubling complete | Madurai – Vanchi Maniyachchi – Tuticorin | 160 | Done | Swarajya [V] |
| 17–19 Dec 2023 | Flood damage | Talaiyuthu – Gangaikondan bridge approach; Tiruchendur and Tuticorin branches | – | Repaired | DT Next; The Hindu via inkl [V] |
| 28 Feb 2024 | Dedication | Vanchi Maniyachchi – Tirunelveli; Melappalaiyam – Aralvaymoli | 86 | Dedicated, Rs 1,477 crore | Rail Analysis [V] |
| 1 Apr 2024 | Doubling | Nagercoil Town – Nagercoil Jn 4.33; Nagercoil Jn – Kanniyakumari 14.93 | 19.26 | Commissioned | TVC map; Construction World [V] |
| 26 Jul 2025 | Dedication | **Aralvaymoli – Nagercoil Jn 12.87; Tirunelveli – Melappalaiyam 3.6** (last double pieces); Madurai – Bodinayakanur electrification 90 | – | Dedicated, Rs 283 crore for the doubling | Indian Infrastructure; WION [V] |
| 9 Feb 2026 | Approval | **Palakkad Town – Parli bypass, 1.80 km, Rs 163.57 crore**, to end reversals at Palakkad Jn | 1.80 | Approved, not built | Onmanorama [V] |
| Mar 2026 | Survey | Palakkad – Pollachi – Podanur doubling, final location survey | about 98 [I] | Approved | Swarajya [V] |
| Mar 2026 | Doubling | Eraniel – Nagercoil Town | 13.37 | Commissioned | Construction World; Onmanorama [V] |
| Apr 2026 | 130 km/h signalling | Trichy – Dindigul, **Dindigul – Tirunelveli**, **Tirunelveli – Thiruvananthapuram**, Thiruvananthapuram – Kayamkulam | 564+ | Sanctioned, Rs 92.31 crore | DT Next [V] |
| Jul 2026 | Doubling | Erode – Karur | 67 | Under way | DT Next [V] |
| 31 Jul 2026 | Survey | **Third and fourth lines Villupuram – Nagercoil, 565 km via Ariyalur, Trichy, Madurai and Tirunelveli**; also Villupuram – Thanjavur 193 km and Madurai – Rameswaram 113 km doubling | – | Survey sanctioned | Indian Infrastructure [V] |
| Sept 2026 | Electrification | Entire Southern Railway broad-gauge network (5,068 km) | – | Complete | DT Next [V] |
| Sept 2026 | Doubling | Salem – Karur – Dindigul | 159 | Sanctioned, Rs 2,241.67 crore, target 2029–30 | DT Next [V] |
| 11 Oct 2026 | Amrit Bharat | Palani station | – | Inaugurated | DT Next [V] |
| target Feb 2026 | Amrit Bharat | Tirunelveli Jn, platform 6 and yard | – | 60% in Nov 2025; finish not found | [V/?] |
| target Nov 2026 | Amrit Bharat | Madurai Jn, Rs 347.47 crore | – | Finish not found | DT Next [V/?] |
| about Aug 2026 | Pit line | Palakkad Town, for Vande Bharat and Amrit Bharat sets | – | Finish not found | [V/?] |
| Nov – Dec 2026 | Engineering works | 22651 Chennai – Palakkad short-terminated at Pollachi or Palakkad Town | – | Temporary | Onmanorama 24 Nov 2026 [V] |
| 2028–29 | Doubling | Thiruvananthapuram – Kulitturai – Eraniel, last single stretch on the coast | 53.93 | Under way | Construction World [V] |

**What changes the game's model [I]:**
- **Nothing on the recommended route is mid-build in a way that changes track.** Palakkad – Dindigul stays single; Dindigul – Nagercoil is double and finished.
- **The Parli bypass** would change Palakkad Jn's junction (Shoranur-side trains would no longer reverse). It's approved, not built, so leave it out and model the reversal [G].
- **The Palakkad – Pollachi – Podanur doubling** is a survey only; years away.
- **130 km/h signalling** suits the game's 130 km/h top speed on double line [R]. Since it's sanctioned, not commissioned, the honest model today is 110 [G].
- The game's OSM snapshot is 6 Oct 2026 [R]. Anything opened since (Palani station, 11 Oct) is cosmetic.

---

## Part 5. The Nagercoil end

### 5.1 How the real junction works

From the Thiruvananthapuram division map (2024) [V]: Nagercoil Jn (NCJ) is at 291.03 on the Ernakulam chainage, Nagercoil Town (NJT) at 285.99, Kanniyakumari 15.51 km beyond NCJ, Tirunelveli 73.29 km. A separate **"Nagercoil bypass line, 0.90 km"** is listed.

Evidence that the bypass is a chord that lets trains avoid NCJ [V]:
1. The Ananthapuri Express (20635), Chennai – Guruvayur (16127) and Tirunelveli – Bilaspur (22620) run **Tirunelveli → Nagercoil Town with no stop at NCJ** (India Rail Info, RailYatri, TAG 2025 table 86).
2. Aralvaymoli → Nagercoil Town is 16 km (20635) or 17.25 km (16127) by timetable. Via NCJ it would be 12.87 + 5.04 = 17.91 km. The shorter figures fit a chord [I].
3. Wikipedia's Nagercoil Town page: trains stopping there "avoid loco and rake reversals at Nagercoil Junction".
4. A public petition (opinion) asks that trains stop at NJT and not "unnecessarily enter NCJ"; it says a special that didn't enter NCJ saved about an hour.
5. Trains Tirunelveli → Kanniyakumari (12633) and Thiruvananthapuram → Kanniyakumari (Island Express) call at NCJ with **no reversal flagged** [V].

**Conclusion [I, strongly supported, not drawn in any source]:** NCJ is the corner of a triangle. **The Tirunelveli line and the Thiruvananthapuram line both come into NCJ from its north end; the Kanniyakumari line leaves the south end.** Trains between Tirunelveli and Thiruvananthapuram either enter NCJ and reverse, or take the 0.90 km bypass and call at Nagercoil Town. Whether the bypass is single or double wasn't found; it's electric like everything else [V].

### 5.2 What the game has at Nagercoil today

From the repository [R]:
- NCJ sits on the coast line (slot 0) at the register's 276.71 km (official 291.03), with Nagercoil Town 5.04 km toward Thiruvananthapuram.
- It's a double-line station with standard crossovers and **a portal at its far end**, no lead. NCJ is a depot station (`DEPOT_STATIONS`) with exits `["RD"]`.
- The station register gives 13 mapped roads at the transect; Wikipedia gives 4 platforms and 12 tracks.
- **One portal stands for everything beyond NCJ.** `kerala_network.gd` sends every train to Tirunelveli, Madurai, Chennai, Kanniyakumari, Tiruchchirappalli, Tuticorin, Rameswaram and Velankanni out through the single `NCJ_PORTAL_D/U`.
- So today a Chennai-bound Ananthapuri goes out the same way as a Kanniyakumari train, which is the wrong end for Chennai if the real topology above is right.

### 5.3 What the extension changes at Nagercoil [G]

1. **NCJ becomes a junction on the coast line.** The Tirunelveli line joins at NCJ's **Thiruvananthapuram-side throat** (both lines enter from the north). The existing portal at the far end then stands for **Kanniyakumari only**.
2. **The Nagercoil bypass, 0.90 km**, becomes a small chord line from the Tirunelveli line to the coast line between NCJ and NJT. Through trains (Ananthapuri, Guruvayur Express, Madurai passengers) use it and call at NJT. It needs its own slot and two junctions, as the Shoranur chord has [R].
3. **NCJ gets reversals** for trains that call there between Tirunelveli and Thiruvananthapuram (16321/16322 Coimbatore – Nagercoil terminates there; others call and reverse). The game already models reversals (`docs/reversing.md`, `sim/reversal.gd`: reverse minutes, and 15 min to run a locomotive round on a hauled rake) [R].
4. **Check the cabin room.** Each cabin needs `yard_half + 245 m` clear each side [R]. NCJ to NJT is 5.04 km, which is room enough, but the bypass junction will be close to NJT; the cabin positions may need moving [I].
5. **Timetable effect.** Every train the game now sends out of the NCJ portal to Madurai, Tirunelveli, Chennai, Trichy, Tuticorin, Rameswaram or Velankanni instead runs onto the new line and leaves the map at a new portal much further away (Part 6.5). This is the part of the change that touches the most existing services [I].

---
## Part 6. What the game needs

Read against `gj94/train-game`, branch `codex/port-indian-rail-assets`, at R123 (10 December 2026). Nothing there was changed. File names are the repository's.

### 6.1 Where the game stands

- **Lines built [R]:** the coast (slot 0, about −197 to +280 km, Kozhikode continuation included), Kottayam (1), **Palakkad, Shoranur – Coimbatore (2)**, Nilambur (3), Guruvayur (4), the Shoranur chord (5), the Ernakulam chord (6 and 10), and the three Walayar ghat B-line legs (7–9). Slots 11 and up are free.
- **The Palakkad line** is 100.77 km on its own axis, generated by `tools/maps/palakkad_line.py` from the Geofabrik southern-zone extract: 1,683 scenery tiles of 512 m, 154 elevation tiles of 4,096 m plus 39 shared, about 45 MB, 15 mapped bridges (`docs/palakkad-line.md`).
- **At Palakkad Jn**, the Pollachi line's own two roads (4 and 5) are already laid, reached by a 302 m ladder at 25 km/h, but the Pollachi line itself is "not built (portals ... lead's call)" (`docs/palakkad-line.md`, `docs/palakkad-line-junctions.md`).
- **At Podanur**, the game's Down loop road 4 is the Podanur – Pollachi line's mapped road (OSM way 550735697). That line isn't built either.
- **At Nagercoil**, one portal stands for all of Tamil Nadu (Part 5.2).
- **The day is sealed**: line files and the 479-service day are generated together (`docs/r123-release-notes.md`), so any new line means re-making the day.

### 6.2 It has to be two lines

The schema gives each line its own axis in a slot 400 km apart, and **a line must be shorter than 380 km** (`docs/rest-of-map.md`) [R]. Palakkad – Nagercoil is 471 km, so it can't be one line. Where to split:

| Split at | Line A | Line B | For | Against |
|---|---|---|---|---|
| **Dindigul (recommended)** | Nagercoil – Dindigul, **292 km, double**, plus a few km past Dindigul to the Trichy portal | Palakkad – Dindigul, **179 km, single** | Each line is one kind of railway. Dindigul is already where four lines meet, so its north throat is a junction anyway. Line A can be built first on its own (7.2) | Line B's far end needs line A to exist |
| Madurai | Nagercoil – Madurai, 230 km | Palakkad – Madurai, 241 km | Lines more even | Line B mixes single and double; Madurai's junction gets busier; Dindigul ends up mid-line with two stub lines on it anyway |

With the Dindigul split [G]:
- **Line A** (`kerala_dindigul` or similar, slot 11): `requires: [""]` (the coast). Junction at its start on the coast at **NCJ's Thiruvananthapuram-side throat**. Terminus at its far end: a **portal a few km past Dindigul on the Trichy line**. Stations NCJ … TEN … MEJ … VPT … MDU … DG.
- **Line B** (`kerala_pollachi`, slot 12): `requires: ["palakkad", line A]`; both are lower slots, as the schema requires [R]. Junction at its start on the Palakkad line at **PGT's west (Shoranur-side) throat**, `single: true`. Junction at its end on line A at **DG's north throat**, `single: true`. Stations PGT … POY … PLNI … DG.
- **The Nagercoil bypass** (slot 13): a line with no stations between two cabins, as the schema allows ("a chord between two cabins") [R]. One cabin on the coast between NJT and NCJ, one on line A between NCJ and Tovalai (9.94 km of double line, room enough).
- Stub lines for the portals (6.5) take the next slots.

### 6.3 The junctions, one by one

| Junction | Host line and throat | Joining line | Notes [G unless marked] |
|---|---|---|---|
| **Palakkad Jn** | Palakkad line (double), **west throat** | Line B, single | The mapped Pollachi line leaves the west end (`docs/palakkad-line-junctions.md`) [R]. Shoranur-side trains run in, stop and **reverse** out onto line B; Coimbatore-side trains run straight through (2.6). Set reverse minutes accordingly; 15 min for a locomotive run-round on hauled rakes (`sim/reversal.gd`) [R]. Fix the "straight run" claim in the junctions doc first |
| **Pollachi Jn** | Line B (single) | Podanur line, single | **The schema can't do this today: junctions sit on double throats only** (`docs/rest-of-map.md`) [R]. Pollachi is three single lines. See 6.5 and Part 7 |
| **Dindigul Jn** | Line A (double), **north throat** | Line B (Palani, single) and the Karur stub (single) | Several junctions on one throat lane chain outwards in slot order [R], so the two singles can both join. Palani → Madurai runs straight through; Karur → Palani reverses (2.6) |
| **Madurai Jn** | Line A, south-east throat | Rameswaram stub via Madurai East (single); Bodinayakanur stub, west (single, optional) | Depot station: 453 coaches, 4 pit lines, on the west side [V] |
| **Virudunagar Jn** | Line A | Tenkasi via Rajapalayam; Manamadurai via Aruppukkottai (both single, optional) | Few trains; could be left as plain stations at first |
| **Vanchi Maniyachchi Jn** | Line A, east side | Tuticorin stub (double) | The 0.74 km MEJ bypass lets Tirunelveli ↔ Tuticorin trains avoid reversing [V/I]. Could be a second small chord, or left out |
| **Tirunelveli Jn** | Line A | Tiruchendur stub (east, single); Tenkasi stub (west, single) | Depot station: 270 coaches, 3 pit lines [V] |
| **Nagercoil Jn** | Coast, Thiruvananthapuram-side throat | Line A, double | NCJ portal becomes Kanniyakumari only. Bypass chord as above |

### 6.4 The ring of lines, and why it needs a look first

`sim/line_frames.gd` gives each observer a path to every other axis: "**Fewest links: breadth first, lower slots first**" [R]. Between two axes joined more than once (Kottayam, the Walayar split), the position on the host decides which link applies (the "Kottayam rule") [R]. That works for a line with both ends on the same line.

Line B makes a ring of **four different axes**: coast (0) – Palakkad (2) – line B (12) – line A (11) – coast. On a ring, two paths of equal length can tie, and the code takes the lower slot. Seen from the coast near Nagercoil, line B is two links away through Palakkad and two links away through line A; breadth first through slot 2 comes first, so **a train on line B near Dindigul would be seen by way of Palakkad**, about 600 km of railway round, instead of by way of Dindigul and line A, about 300 km [I, from reading the code, not run]. Whatever the frames feed (distances ahead, the native copy in `RailTrack::network_seen`) would then be wrong for that pair.

The Shoranur triangle (coast, Palakkad, chord) is already a small ring of three axes, so some case of this is handled or harmless today; I didn't check how [I]. The Nagercoil bypass makes a second small triangle. **Before line B is built, whoever owns the frames should decide how a ring picks its path**, for example by position thresholds round the ring as the Kottayam rule does on one host. That's why line A comes first (7.2): it adds no ring of its own except the small bypass triangle.

### 6.5 Portals and stub lines

Portals sit only at line ends, so each branch that leaves the route is a short stub line of its own, ending in a portal (`docs/rest-of-map.md`) [R/I].

| Where | Leads to | Tracks | Trains it carries (examples) | Needed? |
|---|---|---|---|---|
| Line A's far end, past DG | Trichy, Chennai | double | Chennai trains via Trichy: Pandian, Vaigai, Ananthapuri (20635/20636), Nellai, Chennai – Guruvayur (16127/16128) [V/I] | Yes |
| DG north | Karur, Erode, Coimbatore | single | 22651/22652 Chennai – Palakkad (reverses at DG); 16321/16322 Coimbatore – Nagercoil [V] | Yes |
| **POY north** | Podanur, Coimbatore | single | 16721/16722 Coimbatore – Madurai; 16765/16766; Coimbatore – Pollachi passengers [V] | Yes, but blocked by the schema (single host). Or build the whole 39.81 km Podanur – Pollachi line later, joining Podanur's mapped road 4 [R/I]; that makes a second ring |
| MDU south-east | Manamadurai, Rameswaram | single [?] | 16343/16344 Amritha Express to Rameswaram [V] | Yes |
| MDU west | Bodinayakanur | single | few | Optional |
| VPT west and north-east | Tenkasi; Aruppukkottai – Manamadurai | single | few | Optional |
| MEJ east | Tuticorin | double | Tuticorin trains (Pearl City, Mysuru – Tuticorin) [I] | Yes |
| TEN east | Tiruchendur | single | 16731/16732 Palakkad – Tiruchendur, 60 km, 110 km/h [V] | Yes |
| TEN west | Tenkasi, Sengottai | single | Tenkasi trains [I] | Probably |
| NCJ south (exists) | Kanniyakumari | double | Kanniyakumari trains | Already built |

`boundary_services.gd` would list the new portals (`network_portals`), and `kerala_network.gd`'s single list of southern destinations would split by portal: Chennai and Trichy past Dindigul, Rameswaram at Madurai, Tuticorin at MEJ, Tiruchendur and Tenkasi at Tirunelveli, Kanniyakumari at NCJ [R/G].

### 6.6 Terrain, scenery and data

- **SRTM tiles [R/I].** Already downloaded: N08E076, N08E077, N09E076, N09E077, N10E075, N10E076, N10E077, N11E075, N11E076, N11E077. **Needed new: N09E078** (Madurai and Kudal Nagar are east of 78°E). **Probably N10E078** for the Trichy stub and the horizon east of Dindigul. These are free public downloads, but the user approved each earlier download, so ask first [G].
- **OSM.** The game's pipeline uses the Geofabrik southern-zone extract, which covers Tamil Nadu [R]. I couldn't reach OSM from here, so no way ids or mapped road counts are in this file.
- **Map projection.** The game uses UTM zone 43N with origin (642000, 1102000) [R]. Madurai lies in zone 44, but staying on zone 43 is fine: the scale factor at Madurai is about 1.00104, against 1.00049 at Nagercoil, about 1 m in a km [I]. The coast's bounding box in `kerala_route.py` stops at 77.60°E [R], so the new lines need their own generator bounds, as `palakkad_line.py` has [I].
- **Where things land on the game map** (km, x east, z south, from my own projection of approximate coordinates; NCJ from the station register) [I]:

| Station | x | z |
|---|---:|---:|
| Palakkad Jn | 37.6 | −92.1 |
| Pollachi | 78.0 | −77.0 |
| Palani | 133.8 | −54.0 |
| Dindigul | 184.3 | −44.6 |
| Madurai | 199.2 | 3.9 |
| Tirunelveli | 156.0 | 135.2 |
| Nagercoil Jn | 127.3 | 197.6 |

  So the map grows about 160 km east of today's furthest point. The floating origin handles the distance [R].
- **Tamil Nadu look.** `game/scenery_regions.gd` decides Tamil Nadu scenery with a single straight border near Walayar and only near the lines it lists (Palakkad, Nilambur, Guruvayur, Shoranur chord) [R]. The new lines need adding, and a real border: line B crosses between Minatchipuram and Anaimalai Road (3.8), and **Kanniyakumari district (NJT, NCJ) is in Tamil Nadu but drawn in the Kerala look today** [R/I]. The Tamil Nadu station style (flat Madras-terrace roofs) already exists for state "TN" [R].
- **Packaging.** New line roots must be added to `export_presets.cfg`'s include filter, or the packaged ground falls to 0 m (`docs/map-edges.md`) [R].
- **Size [I].** At the Palakkad line's density (about 16.7 scenery tiles per km): **about 7,400–8,000 new scenery tiles, about 180–260 MB**, and up to about 900 elevation tiles, stubs included. The map goes from about 780 km of line to about 1,250 km, roughly 60% more.

### 6.7 Timetable and depots

- **New depot stations [G]:** Madurai (453 coaches, 4 pit lines) and Tirunelveli (270, 3 pit lines), added to `DEPOT_STATIONS` with exits [R/V].
- **Through trains that run the whole new route today [V]:** 16731/16732 Palakkad – Tiruchendur; 16343/16344 Amritha Express (Thiruvananthapuram – Rameswaram via Palakkad, reversing there, then Pollachi, Dindigul, Madurai); 22651/22652 Chennai – Palakkad (Karur – Dindigul – Palani – Pollachi); 16721/16722 Coimbatore – Madurai via Pollachi.
- **Trains on the southern half [V]:** 20635/20636 Ananthapuri and 16127/16128 Chennai – Guruvayur (via the Nagercoil bypass and Nagercoil Town); 16321/16322 Coimbatore – Nagercoil (via Erode and Karur); 12633/12634 Chennai – Kanniyakumari.
- **Halting trains per station (India Rail Info) [V]:** Dindigul 116, Virudunagar 100, Madurai 86, Tirunelveli 60, Satur 58, Nagercoil 25, Vanchi Maniyachchi 20, Palani 16, Udumalaipettai 14, Pollachi 12. These are a rough guide to how busy each place is.
- **Single line capacity [I].** Pollachi – Dindigul blocks run 9.5 to 22.1 km between likely crossing stations. If Oddanchatram – Akkaraippatti (22.1 km) has nothing between, it will set the line's capacity. OSM will show which stations have loops.
- **The day has to be re-made** with the new lines, as every line before them was [R].

### 6.8 What the existing docs get wrong or leave open [R/I]

1. `docs/palakkad-line-junctions.md`: "Shoranur to Pollachi is a straight run, Coimbatore to Pollachi would mean reversing." By the geometry the same doc describes, and by every outside source, it's the other way round (2.6).
2. `docs/palakkad-line.md` leaves the Pollachi branch at Palakkad and the Pollachi and Irugur lines at Podanur unbuilt, "the lead's call". This plan is that call.
3. The NCJ portal stands for Kanniyakumari, Tirunelveli and Madurai at once, though in reality they leave NCJ from opposite ends (Part 5).
4. Line schema: no junction on a single-line throat (Pollachi).
5. Frames: no rule for a ring of different axes (6.4).

---

## Part 7. Decisions for the lead, and an order of work

### 7.1 Decisions [G]

1. **The route.** Via Pollachi and Dindigul (recommended), or via Coimbatore and Erode.
2. **The split.** Dindigul (recommended) or Madurai.
3. **Palakkad Jn.** Model today's reversal for Shoranur-side trains (recommended, since the Parli bypass isn't built), and correct the junctions doc.
4. **Pollachi.** Extend the schema with a junction on a single throat (recommended, so Coimbatore – Madurai trains can run), or leave the Podanur link out for now and lose those trains.
5. **The ring.** Change the frames so a ring picks its path by position, before line B goes in.
6. **Nagercoil.** Build the 0.90 km bypass as a chord line (recommended), or have every through train enter NCJ and reverse.
7. **Which stubs.** At least Trichy, Karur, Rameswaram, Tuticorin and Tiruchendur. Bodinayakanur, the two Virudhunagar branches and Tenkasi are optional.
8. **Speeds.** 110 km/h on line A until the 130 km/h signalling is commissioned (recommended), or 130 now.
9. **The Tamil Nadu border** for scenery: a real polygon rather than the straight Walayar line, and Kanniyakumari district inside it.
10. **Downloads.** SRTM N09E078, and probably N10E078.

### 7.2 Order of work [G]

**Stage A: Dindigul – Madurai – Tirunelveli – Nagercoil (line A).**
1. Download N09E078 (and N10E078) with the user's yes.
2. Extract the OSM corridor for NCJ – DG plus a few km past DG towards Trichy and Karur; plan stations, roads, bridges and level crossings from it, as `palakkad_line.py` does.
3. Line A file with its NCJ junction and Trichy portal; NCJ's portal now Kanniyakumari only.
4. The Nagercoil bypass chord with its two cabins.
5. Stubs: Karur at DG, Rameswaram at MDU, Tuticorin at MEJ, Tiruchendur (and Tenkasi) at TEN.
6. Scenery, terrain, horizon, the Tamil Nadu look, packaging filter.
7. Depots at MDU and TEN; move the southern services from the NCJ portal to the new portals; re-make the day.

Stage A adds 292 km of double line, two big junction stations and the busiest southern trains, with no new ring beyond the small bypass triangle.

**Stage B: Palakkad – Pollachi – Dindigul (line B).**
1. Settle the frames rule for rings (decision 5) and the Pollachi junction (decision 4).
2. Extract and plan PGT – DG (179 km single, 17 stations and halts).
3. Line B with its two `single: true` junctions; the reversal at PGT for Shoranur-side trains.
4. The Podanur stub at Pollachi (or the full 39.81 km Podanur – Pollachi line, which joins Podanur's mapped road 4 and makes a second ring).
5. Through trains: Palakkad – Tiruchendur, Amritha, Chennai – Palakkad, Coimbatore – Madurai; re-make the day.

Stage B closes the loop: a train can leave Ernakulam, run to Shoranur and Palakkad, reverse, cross the Pollachi plateau, descend to Madurai and Tirunelveli, pass the Muppandal turbines and come home past Thiruvananthapuram and Kollam.

---

## Where sources disagree, and what wasn't found

**Disagreements [?]:**
1. Pollachi elevation: 390 m (station infobox) or about 293 m (town). I use about 293–300 m.
2. Nagercoil Jn elevation: 11 m (India Rail Info) or 38 m (Wikipedia).
3. The Kerala–Tamil Nadu border: between Minatchipuram and Anaimalai Road (geography) or "22 km of the route in Tamil Nadu" (Deccan Chronicle 2015).
4. Tirunelveli – Nagercoil length: 73.29 km (chainage), 70.7 km to the division boundary, 74 km (timetable), 75 route-km (electrification).
5. Tirunelveli – Melappalaiyam: about 1.0 km by map posts, "3.6 km" in the doubling press release (probably including yard and bridge works).
6. Madurai – Tirunelveli doubling complete: March 2023 (Wikipedia) or July 2023 (ministry).
7. Palakkad – Pollachi line first opened 1898 or 1932; broad-gauge conversion said to finish April 2015, October 2015 or 2016 (services began 16 Nov 2015).
8. Madurai – Tirunelveli broad gauge: 1981 or 1993.
9. Madurai – Tuticorin minor bridges: 195, 197 or 205.
10. Tirunelveli – Nagercoil speed: 90, 100 or 110 km/h.
11. Pollachi – Dindigul division boundary: "just after Pollachi" (120.07) or possibly at Gomangalam.
12. NJT – NCJ and NCJ – Kanniyakumari: 4.33 and 14.93 km (project lengths) or 5.04 and 15.51 km (chainage).
13. Palakkad Jn: the game's junctions doc reads the run the other way round from all outside sources (2.6).

**Not found anywhere I could reach:**
- Any bridge number, length, span arrangement or girder type on the route.
- Ruling gradients and curve radii; permanent speed restrictions.
- Level crossing counts per section.
- Which Pollachi – Dindigul stations have crossing loops, and platform counts for most small stations.
- Whether the Nagercoil bypass is single or double.
- Whether Madurai's and Tirunelveli's Amrit Bharat works, and Palakkad Town's pit line, are finished.
- Sivarakottai's status.
- Track geometry of any kind: OpenStreetMap, Overpass and Geofabrik weren't reachable from here.

---
## Sources

Merged from the three research passes behind this file and my own reading, with repeats removed. A page listed under "read in full" was opened; a fact taken only from a search summary is marked [S] in the text.

### Pages I opened myself (addresses not kept, so named by publication and date)

- Onmanorama, 9 Feb 2026: approval of the 1.80 km Palakkad Town – Parli bypass, Rs 163.57 crore, "aimed at eliminating engine reversals at Palakkad Junction"; detention cut of 40–44 min per passenger train and up to 120 min per goods train.
- Onmanorama, 24 Nov 2026: Palakkad division schedule changes; 22651 short-terminated at Pollachi or Palakkad Town, Nov–Dec 2026.
- inkl (The Hindu), Amritha Express diversion notice (no mention of the reversal).
- Business Standard (PTI), 8 Aug 2015: Thamirabarani bridge on the Tiruchendur branch, girders replaced Feb–Jun 2015.
- Indian Infrastructure, 31 Jul 2026: survey sanctioned for Villupuram – Nagercoil third and fourth lines (565 km), Villupuram – Thanjavur (193 km) and Madurai – Rameswaram doubling (113 km).

### Read in full (page or file opened)

- https://en.wikipedia.org/wiki/Madurai%E2%80%93Tirunelveli_line
- https://en.wikipedia.org/wiki/Nagercoil%E2%80%93Tirunelveli_line
- https://en.wikipedia.org/wiki/Nagercoil_Junction_railway_station
- https://en.wikipedia.org/wiki/Nagercoil_Town_railway_station
- https://en.wikipedia.org/wiki/Kanniyakumari_District_Railway
- https://en.wikipedia.org/wiki/Island_Express_(train)
- https://en.wikipedia.org/wiki/Ananthapuri_Express
- https://en.wikipedia.org/wiki/Palani_railway_station
- https://en.wikipedia.org/wiki/Pollachi_Junction_railway_station
- https://en.wikipedia.org/wiki/Dindigul_Junction_railway_station
- https://en.wikipedia.org/wiki/Coimbatore%E2%80%93Pollachi_line
- https://en.wikipedia.org/wiki/Palakkad%E2%80%93Pollachi_line
- https://en.wikipedia.org/wiki/Timeline_of_Southern_Railway_zone
- https://en.wikipedia.org/wiki/Amritha_Express
- https://en.wikipedia.org/wiki/Chennai%E2%80%93Palakkad_Superfast_Express
- https://en.wikipedia.org/wiki/Palaruvi_Express
- https://en.wikipedia.org/wiki/Kollam%E2%80%93Sengottai_Chord_Line
- https://en.wikipedia.org/wiki/Karur_Junction_railway_station
- https://en.wikipedia.org/wiki/Kovilpatti_railway_station
- https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/SystemMaps/2024/SR%20TVC%20Divn%20Map%202024.pdf
- https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/SystemMaps/2024/SR%20MDU%20Divn%20Map%202024.pdf
- https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/SystemMaps/2024/SR%20SA%20Divn%20Map%202024.pdf
- https://sr.indianrailways.gov.in/cris//uploads/files/1748432253622-System%20Map%202025%20Signed.pdf
- https://indianrailways.gov.in/railwayboard/uploads/directorate/coaching/TAG_2025/85.pdf
- https://indianrailways.gov.in/railwayboard/uploads/directorate/coaching/TAG_2025/86.pdf
- https://indiarailinfo.com/train/pdf/palakkad-jn-tiruchendur-express-16731/22132/42/3800
- https://indiarailinfo.com/train/pdf/coimbatore-nagercoil-express-16322/2678/40/801
- https://d.indiarailinfo.com/train/pdf/mettupalayam-tuticorin-express-16765/223017/792/2548
- https://d.indiarailinfo.com/train/pdf/ananthapuri-sf-express-20635/8072/792/59
- https://www.railpost.in/crs-inspects-doubling-and-electrification-projects-in-madurai-division/
- https://www.railpost.in/crs-to-conduct-speed-trials-in-madurai-division-for-doubling-sections/
- https://indianinfrastructure.com/2025/07/29/centre-inaugurates-various-rail-sections-in-tamil-nadu/
- https://indianinfrastructure.com/2017/08/12/cabinet-approves-doubling-of-lines-with-electrification-in-tamil-nadu/
- https://swarajyamag.com/infrastructure/transforming-tamil-nadus-rail-infra-indian-railways-completes-160-km-madurai-tuticorin-doubling-project
- https://swarajyamag.com/amp/story/news-brief/centre-approves-final-survey-for-doubling-palakkadpollachipodanur-rail-line-report
- https://news.railanalysis.com/?p=65435
- https://www.inkl.com/news/first-phase-of-doubling-project-in-southern-districts-commissioned
- https://navjeevanexpress.com/?p=89825
- https://navjeevanexpress.com/s-rly-to-increase-maximum-permissible-speed-of-trains-in-key-routes-in-tn
- https://konkanrailway.com/en/node/4337
- https://www.dtnext.in/tamilnadu/2023/03/09/normal-train-traffic-restored-in-madurai-2
- https://www.dtnext.in/tamilnadu/2023/03/22/sr-to-inspect-works-at-t-puram-division-tomorrow
- https://www.dtnext.in/amp/story/news/tamilnadu/changes-in-train-services-to-facilitate-engineering-works-at-nagercoil-717391
- https://www.dtnext.in/news/tamilnadu/southern-railway-completes-electrification-of-entire-5068-km-broad-gauge-network
- https://www.dtnext.in/news/tamilnadu/electrification-of-erodetiruchy-railway-line-completed
- https://www.dtnext.in/news/tamilnadu/railways-sanctions-rs-224167-crore-for-salem-karur-dindigul-doubling
- https://www.dtnext.in/news/tamilnadu/7-years-on-lok-sabha-confirms-erodekarur-doubling
- https://www.dtnext.in/news/tamilnadu/arakkonam-hosur-and-salem-dindigul-rail-expansions-get-cabinet-nod
- https://www.dtnext.in/amp/story/news/tamilnadu/pollachi-under-single-div-will-boost-development
- https://www.dtnext.in/news/tamilnadu/southern-railway-approves-signalling-works-for-130-kmh-operations
- https://www.dtnext.in/amp/story/news/tamilnadu/southern-railways-revises-maximum-permissible-speed
- https://www.dtnext.in/news/tamilnadu/5-redeveloped-railway-stations-1-new-line-3-robs-inaugurated
- https://www.dtnext.in/amp/story/news/tamilnadu/16-amrit-bharat-stations-in-tn-to-be-inaugurated-in-september-842889
- https://www.dtnext.in/news/tamilnadu/madurai-station-redevelopment-to-be-completed-by-nov-2026-854599
- https://www.onmanorama.com/travel/travel-news/2026/03/29/nagarcoil-eraniel-railway-line-commissioning-trains-cancelled.amp.html
- https://onmanorama.com/travel/travel-news/2024/03/20/trains-rescheduled-tamil-nadu-aralvaimozhi-nagercoil-kanyakumari.html
- https://www.onmanorama.com/travel/travel-news/2026/03/11/pm-modi-flags-off-palakkad-pollachi-train-timings.amp.html
- https://www.onmanorama.com/travel/travel-news/2020/07/31/railways-chennai-madurai-train-time.html
- https://www.onmanorama.com/travel/travel-news/2024/08/07/punalur-sengottai-route-electrification-train-kottayam.html
- https://www.constructionworld.in/transport-infrastructure/metro-rail-and-railways-infrastructure/thiruvananthapuram-kanyakumari-third-line-dpr-due-by-march-2027/98421
- https://www.constructionworld.in/transport-infrastructure/metro-rail-and-railways-infrastructure/pm-to-inaugurate-rs-10.3-billion-rail-projects-in-tamil-nadu/76800
- https://www.wionews.com/india-news/pm-modi-inaugurates-new-terminal-of-thoothukudi-airport-among-projects-worth-over-rs-4-900-crore-1753553456038/amp
- https://www.nbmcw.com/news/railway-launches-rs-3-618-cr-lines.html
- https://indianemployees.com/cabinet-decision/details/construction-of-doubling-of-line-with-electrification-between-madurai-vanchi-and-maniyachchi-tuticorin
- https://irctcnewsgroup.blogspot.com/2017/08/three-important-projects-for-southern.html
- https://www.businessminutes.in/2023/04/pm-dedicated-electrified-dindigul.html
- https://railenquiry.in/forum/dindigul-virudhunagar-electrified-railway-line-inspected-pt-175578
- https://railenquiry.in/forum/dindigul-palani-bg-section-to-be-opened-for-traffic-soon-pt-21750
- https://railenquiry.in/forum/madurai-to-chennai-second-rail-line-ready-pt-895660
- https://indiarailinfo.com/blog/post/1965936
- https://news.justkerala.in/?p=408
- https://zeenews.india.com/news/tamil-nadu/trial-run-begins-on-virudhunagar-dindigul-electrified-track_870733.html
- https://eparlib.nic.in/bitstream/123456789/581087/1/85603.pdf (Lok Sabha, 22 Apr 2010)
- https://eparlib.nic.in/bitstream/123456789/582461/1/86853.pdf (Lok Sabha, 6 May 2010)
- https://eparlib.sansad.in/bitstream/123456789/745131/1/11024.pdf
- https://eparlib.sansad.in/bitstream/123456789/2992493/1/3497.pdf
- https://eparlib.sansad.in/bitstream/123456789/3022203/1/AU1989_ClhVWz.pdf (Lok Sabha, 11 Feb 2026)
- https://eparlib.sansad.in/bitstream/123456789/741717/1/7926.pdf
- https://eparlib.nic.in/bitstream/123456789/1471441/1/10657.pdf
- https://www.oneindia.com/chennai/tamil-nadu-railways-from-rameswaram-dhanushkodi-to-new-lines-what-is-the-status-of-key-rail-projec-7993121.html
- https://www.projectstoday.com/News/Redevelopment-of-Madurai-Junction-near-completion-under-Amrit-Bharat-Scheme
- https://www.change.org/p/drm-tvc-railnet-gov-in-gm-sr-railnet-gov-in-to-stop-trains-at-nagercoil-town-njt-and-prevent-unnecessary-entering-nagercoil-junction/u/22324421 (opinion)
- https://www.change.org/p/drm-tvc-railnet-gov-in-gm-sr-railnet-gov-in-to-stop-trains-at-nagercoil-town-njt-and-prevent-unnecessary-entering-nagercoil-junction/u/17662610 (opinion)
- SR zonal map 2021: https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/pdf/2021/SR%20Zonal%20Railway%20Full%20Map.pdf
- 16721: https://srv6.indiarailinfo.com/train/pdf/coimbatore-madurai-intercity-express-16721/5194/41/788
- 06642: https://srv1.indiarailinfo.com/train/pdf/tirunelveli-nagercoil-express-special-06642/171048/797/801
- 06641: https://indiarailinfo.com/train/pdf/nagercoil-tirunelveli-passenger-06641/171039/801/798
- 06344 (Amritha): https://indiarailinfo.com/train/pdf/amritha-express-via-palakkad-town-special-06344cov/132820/788/59
- NCJ: https://d.indiarailinfo.com/station/tips/station-tips-nagercoil-junction-ncj/801?tp=15&tt=0
- POY: https://srv23.indiarailinfo.com/station/blog/muthalamada-mmda/4803
- MDU: https://d.indiarailinfo.com/station/map/790
- DG: https://srv23.indiarailinfo.com/station/map/788?a=1 ; https://srv21.indiarailinfo.com/station/tips/788/0
- TEN: https://d.indiarailinfo.com/station/timeline/797/0
- VPT: https://srv4.indiarailinfo.com/station/blog/792/1
- MEJ: https://srv4.indiarailinfo.com/station/tips/796?tp=15&tt=0
- PLNI: https://d.indiarailinfo.com/station/blog/palani-plni/4807
- UDT: https://d.indiarailinfo.com/station/news/4805
- SRT: https://srv21.indiarailinfo.com/station/news/kovilpatti-cvp/793 (the page is Satur despite the URL)
- VLY: https://d.indiarailinfo.com/station/blog/pettai-pea/799 ; https://d.indiarailinfo.com/station/gallery/799/800
- erail 16731: https://erail.in/train-enquiry/16731
- etrain 16731: https://etrain.info/train/Pgt-Tcn-Exp-16731/schedule ; https://etrain.info/train/Pgt-Tcn-Exp-16731/map
- confirmtkt: https://www.confirmtkt.com/train-running-status/16731 ; https://www.confirmtkt.com/train-schedule/56769-PLNI-TCN-PASSR
- railmitra: https://www.railmitra.com/train-schedule/56769
- Travelkhana 56769 (all-stations list): https://www.travelkhana.com/travelkhana/utilities/train-stations/56769
- Live status pages: 22651 https://www.railyatri.in/live-train-status/22651 ; 16722 https://www.railyatri.in/live-train-status/16722 ; 16343 https://www.railyatri.in/live-train-status/16343 ; 16127 https://www.railyatri.in/live-train-status/16127 ; 22620 https://www.railyatri.in/live-train-status/22620 ; 12633 https://www.railyatri.in/live-train-status/12633 ; 16525 https://www.railyatri.in/live-train-status/16525 ; 16846 https://www.railyatri.in/live-train-status/16846-Tirunelveli%20-%20Erode%20Express%20(UnReserved) ; 16723 https://www.railyatri.in/live-train-status/16723 (expired, no data)
- Station pages: VDK https://www.railyatri.in/stations/vadakannikapurm-vdk ; NLL https://www.railyatri.in/stations/nalli-nll ; SVK https://www.railyatri.in/stations/sivarakottai-svk
- totaltraininfo VDK: https://www.totaltraininfo.com/station/vdk/
- Stations, Palakkad to Dindigul: https://en.wikipedia.org/wiki/Vadakannikaapuram_railway_station ; https://en.wikipedia.org/wiki/Pudunagaram_railway_station ; https://en.wikipedia.org/wiki/Palakkad_Junction_railway_station ; https://en.wikipedia.org/wiki/Palakkad_Town_railway_station ; https://en.wikipedia.org/wiki/Pollachi_Junction_railway_station ; https://en.wikipedia.org/wiki/Palani_railway_station ; https://en.wikipedia.org/wiki/Dindigul_Junction_railway_station
- Stations, Kodai Road to Nagercoil: https://en.wikipedia.org/wiki/Kodaikanal_Road_railway_station ; https://en.wikipedia.org/wiki/Madurai_Junction_railway_station ; https://en.wikipedia.org/wiki/Virudhunagar_Junction_railway_station ; https://en.wikipedia.org/wiki/Kovilpatti_railway_station ; https://en.wikipedia.org/wiki/Vanchi_Maniyachchi_Junction_railway_station ; https://en.wikipedia.org/wiki/Tirunelveli_Junction_railway_station ; https://en.wikipedia.org/wiki/Nagercoil_Junction_railway_station ; https://en.wikipedia.org/wiki/Nagercoil_Town_railway_station
- Division and towns: https://en.wikipedia.org/wiki/Madurai_railway_division ; https://en.wikipedia.org/wiki/Udumalaipettai (town; no station data) ; https://en.wikipedia.org/wiki/Valliyur_railway_station (town page; no station data)
- SR Mechanical overview (coaching depots, pit lines): https://sr.indianrailways.gov.in/cris//uploads/files/1711602931996-Mechanical_overview.pdf
- Remodel: https://railwaysyearbook.com/2023/03/06/madurai-railway-yard-remodelling-work-nearing-completion/
- Forum (2012): https://railenquiry.in/forum/madurai-madurai-matters-yard-re-modelling-at-madurai-railway-junction-pt-23078
- Palakkad Town–Parli bypass: https://www.onmanorama.com/news/kerala/2026/02/09/kerala-railway-projects-approved.html
- Amritha diversion debate: https://inkl.com/news/calls-grow-louder-to-divert-amritha-express-to-coimbatore-from-palakkad
- https://en.wikipedia.org/wiki/Palakkad–Pollachi_line
- https://d.indiarailinfo.com/blog/post/1511357/0 (Palakkad LC closure, G.B. Jn ROB)
- https://www.deccanchronicle.com/150817/nation-current-affairs/article/pollachi-broad-gauge-awaits-green-signal (22 km in TN)
- https://en.wikipedia.org/wiki/Aralvaimozhi
- https://www.wikiwand.com/en/articles/Nagercoil%E2%80%93Tirunelveli_line
- https://d.indiarailinfo.com/blog/post/4343207 (205 and 325 minor bridges)
- https://www.indianemployees.com/cabinet-decision/details/cabinet-approves-construction-of-doubling-of-line-with-electrification-between-vanchi-maniyachchi-nagercoil-via-tirunelveli
- https://www.dtnext.in/news/tamilnadu/heavy-rainfall-in-south-tamil-nadu-disrupts-lives-throws-train-services-haywire-755415 (Dec 2023 flood damage)
- https://inkl.com/news/damage-beneath-railway-tracks-on-tirunelveli-tiruchendur-section-found-to-be-extensive-following-floods
- https://dgl-pgt-kollengode-thrissur.blogspot.com/ and https://dgl-pgt-kollengode-thrissur.blogspot.com/2014/11/b.html
- https://www.business-standard.com/article/pti-stories/inspection-of-broad-gauge-line-on-nov-24-25-114112101088_1.html
- https://en.wikipedia.org/wiki/Oddanchatram_railway_station
- https://indiarailinfo.com/station/map/aralvaymozhi-aay/800 (AAY 79 m)
- https://d.indiarailinfo.com/station/timeline/4803/0 (Pollachi elevation revision)
- https://www.slideshare.net/srengasamy/bridges-in-vaigai-river
- https://en.wikipedia.org/wiki/Albert_Victor_Overbridge
- https://www.deccanchronicle.com/current-affairs/260116/madurai-track-doubling-gains-pace.html
- https://en.wikipedia.org/wiki/Amaravati_River
- https://en.wikipedia.org/wiki/Vaigai
- https://en.wikipedia.org/wiki/Thamirabarani_River
- https://en.wikipedia.org/wiki/Transport_in_Tirunelveli (Thiruvalluvar bridge)
- https://en.wikipedia.org/wiki/Tirunelveli_Junction_railway_station
- https://en.wikipedia.org/wiki/Melapalayam (east bank of the Thamirabarani)
- https://wikiwand.com/en/Tirunelveli%E2%80%93Tiruchendur_line
- https://eparlib.nic.in/bitstream/123456789/1047174/1/8141.pdf (Tiruchendur-line LCs 4 and 6)
- https://eparlib.sansad.in/bitstream/123456789/3021360/1/5136.pdf
- https://eparlib.nic.in/bitstream/123456789/2980855/1/AU362_CPViKo.pdf (unmanned LCs eliminated 31 Jan 2019)
- https://metrorailnews.in/ministry-of-railways-to-boost-connectivity-between-pearl-temple-cities/ (19 major, 195 minor)
- https://news.railanalysis.com/?p=63955 (19 major, 197 minor)
- https://news.railanalysis.com/?p=65307 (RVNL Milavittan / Tuticorin tender)
- https://railsamachar.com/english/?p=625 (Villupuram–Dindigul bridge counts)
- https://irfca.org/gallery/Trips/south/mgremini
- https://www.magzter.com/fr/stories/newspaper/The-New-Indian-Express-Tiruchy/PM-TO-DEDICATE-RAILWAY-PROJECTS-WORTH-1030-CR
- https://navjeevanexpress.com/?p=96845 (Dindigul–Palani electrification inspection)
- https://en.wikipedia.org/wiki/Palakkad_Junction_railway_station (84 m)
- https://en.wikipedia.org/wiki/Madurai_Junction_railway_station
- https://en.wikipedia.org/wiki/Udumalaipettai_railway_station (1,208 ft)
- https://en.wikipedia.org/wiki/Pollachi (293 m, Aliyar)
- https://en.wikipedia.org/wiki/Meenakshipuram,_Palakkad
- https://en.wikipedia.org/wiki/Palakkad_Gap (140 m, 32 km wide)
- https://en.wikipedia.org/wiki/Muthalamada_railway_station (150 m, Kerala)
- https://en.wikipedia.org/wiki/Palakkad_railway_division
- https://www.covaipost.com/?p=11820 (CRS Oct 2015, Pollachi–Palakkad Town)
- https://www.dtnext.in/amp/story/news/tamilnadu/southern-railway-approves-signalling-works-for-130-kmh-operations
- https://thenewsminute.com/amp/story/tamil-nadu/elephant-deaths-not-possible-reduce-speed-trains-railways-tells-madras-hc-162033 (A/B lines, 45 km/h)
- https://science.thewire.in/politics/government/train-collision-kills-three-more-elephants-on-kanjikode-madukkarai-line/
- https://zeenews.india.com/news/tamil-nadu/madurai-to-close-all-376-unmanned-level-crossings_783423.html
- https://en.bharatpedia.org/wiki/Cauvery_Bridge,_Erode (double-track rail bridge Erode–Cauvery stn)
- https://en.wikipedia.org/wiki/Cauvery_railway_station
- https://en.wikipedia.org/wiki/Noyyal
- https://en.wikipedia.org/wiki/Erode%E2%80%93Palani_line (157 bridges estimated on the proposed line)
- https://www.tattamangalam.com/newsite/?p=2050
- https://kaweah.freedombox.rocks/kiwix/wikipedia_en_all_maxi_2023-10/Palakkad-Pollachi_line (Wikipedia mirror)
- https://www.railyatri.in/stations/north-panakudi-npk ; https://www.railyatri.in/stations/valliyur-vly
- https://financedept.tn.gov.in/en/my-documents/2020/07/Publication_No_59.pdf (no route ROBs found)
- https://sr.indianrailways.gov.in/cris//uploads/files/1732268337466-No.PUB-MAS-2021-12-23.pdf (not relevant: Tiruvalam bridge)
- https://sr.indianrailways.gov.in/cris//uploads/files/1710743888080-2008%202009%20GENERAL%20MANAGERS%20ANNUAL%20REPORT-2008-2009.pdf (nothing route-specific in the readable part)
- https://pib.gov.in/PressReleasePage.aspx?PRID=2209846 and https://www.pib.gov.in/PressReleasePage.aspx?PRID=2118895 (Pamban only)
- https://d1jmc0u14z2tmp.cloudfront.net/uploads/download_audit_report/2015/Union_Performance_Railways_Status_Work_Report_48_2015.pdf (CAG; readable part not relevant)

### Seen only as search summaries (not opened)

- https://www.dtnext.in/news/tamilnadu/trial-run-on-podanurpollachi-line-held-after-electrification-works
- https://constrofacilitator.com/pm-modi-dedicates-dindigul-palakkad-electrified-section/
- https://www.constructionworld.in/transport-infrastructure/metro-rail-and-railways-infrastructure/madurai-tuticorin-doubling-rail-project-complete/42569
- https://www.dtnext.in/amp/story/news/tamilnadu/thiruvananthapuram-nagercoil-third-line-moves-ahead-as-sr-floats-final-survey-tender
- https://www.businesstoday.in/india/story/southern-railway-achieves-100-electrification-across-5068-km-broad-gauge-network-555923-2026-09-16
- https://indianinfrastructure.com/2025/12/08/work-on-redevelopment-of-madurai-junction-railway-station-project-to-complete-by-november-2026/
- https://www.dtnext.in/amp/story/news/tamilnadu/stalled-madurai-thoothukudi-rail-project-revived
- https://www.dtnext.in/amp/story/news/tamilnadu/madurai-railway-division-plans-infra-upgrade-tiruchy-tirunelveli-corridor-to-get-kavach-system
- https://inkl.com/news/railways-to-increase-speed-of-trains-on-kollam-sengottai-route
- https://www.deccanchronicle.com/151117/nation-current-affairs/article/palakkad-pollachi-train-chugs-after-7-years
- https://en.wikipedia.org/wiki/Erode%E2%80%93Tiruchirappalli_line
- https://indianrailways.gov.in/railwayboard/uploads/directorate/civil_engg/SystemMaps/2024/SR%20TPJ%20Divn%20Map%202024.pdf
- Nagercoil–Eraniel second line commissioning, 2026: https://www.onmanorama.com/travel/travel-news/2026/03/29/nagarcoil-eraniel-railway-line-commissioning-trains-cancelled.html
- Keralakaumudi article on Chennai–Kanniyakumari doubling (page empty when fetched): https://keralakaumudi.com/en/kerala/general/26-years-of-wait-coming-to-an-end-this-large-railway-development-project-will-benefit-kerala-too-travel-time-to-be-reduced-by-hours-doubling-of-the-chennai-kanniyakumari-railway-line-1284092
- SR Mechanical Booklet (robots error): https://sr.indianrailways.gov.in/cris//uploads/files/1711602833180-Mechanical Booklet .pdf
- https://www.processregister.com/Koodal-Madurai_Near_Sellur_Rob_Lc_No_363/Project/pid5893.htm (Sellur ROB = LC 363)
- https://webjosh.com/article/ministers-inaugurate-additional-arm-for-sellur-rail-over-bridge-1700836696-16941
- https://www.youtube.com/watch?v=_3T43iI0CHQ ("Tiruchendur Tirunelveli Passenger passing thro Thamirabarani River towards Tirunelveli Junction"; fetch rate-limited)
- https://www.onmanorama.com/news/kerala/2026/08/13/elephant-calf-killed-train-collision-near-walayar-border.html ; https://www.onmanorama.com/news/kerala/2024/05/07/wild-elephant-killed-train-palakkad.html
- https://www.railyatri.in/stations/madattukulam-mdkm (Madathukulam station, code MDKM)
- https://www.business-standard.com/article/pti-stories/safety-clearance-for-pollachi-palakkad-bg-line-115100801324_1.html

### Tried and could not read

- Opened but the page was down (maintenance) or empty: https://webjosh.com/article/inspection-of-dindigul-palani-electrified-railway-line-underway-1663054629-6616 ; https://www.webjosh.com/article/commissioner-of-railway-safety-inspects-newly-electrified-palani-%E2%80%93-pollachi-%E2%80%93-palakkad-town-railway-section-1646670410-13250 ; https://keralakaumudi.com/en/news/kerala/general/trains-to-run-faster-railways-finally-implementing-passengers-long-pending-demand-1536884
- CRS inspection of newly electrified Palani–Pollachi–Palakkad Town section (page was down; the date comes only from a number in the URL): https://www.webjosh.com/article/commissioner-of-railway-safety-inspects-newly-electrified-palani-%E2%80%93-pollachi-%E2%80%93-palakkad-town-railway-section-1646670410-13250
- https://sr.indianrailways.gov.in/view_detail.jsp?... (robots error) · https://www.tnhighways.tn.gov.in/... Policy Note PDF (robots error; host blocked by the proxy) · https://www.scribd.com/document/686798086/monsoon-instruction (no content without sign-in) · https://www.webjosh.com/article/speed-trial-conducted-on-double-track-1689091394-8177 (site under maintenance).

### Game repository (read only, `gj94/train-game`, branch `codex/port-indian-rail-assets`, R123)

- `docs/route-extension-plan.md`, `docs/rest-of-map.md`, `docs/handover-2026-12-04-rest-of-map.md`, `docs/rest-of-map-stations.md`
- `docs/palakkad-line.md`, `docs/palakkad-line-junctions.md`, `docs/palakkad-gap-scenery.md`, `docs/walayar-ghat.md`
- `docs/kottayam-line.md`, `docs/kozhikode-line.md`, `docs/new-line-dispatch.md`, `docs/junctions-research.md`
- `docs/reversing.md`, `docs/real-bridges.md`, `docs/map-edges.md`, `docs/regional-loading.md`, `docs/tamil-nadu-look.md`, `docs/progress.md`
- `docs/r122-release-notes.md`, `docs/r123-release-notes.md`
- `sim/line_frames.gd`, `sim/layouts/kerala_coast.gd`, `sim/boundary_services.gd`, `sim/kerala_network.gd`, `game/scenery_regions.gd`
- `data/routes/kerala_coast/station-register.csv`; the repository tree

### Earlier research in this folder

- `kozhikode-extension.md` (format, and Part 3.5 on the Pollachi branch reversal), `station-layouts.md` (format)
