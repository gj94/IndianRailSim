# Walayar ghat / Palakkad Gap: scenery research (Palakkad Jn to Coimbatore Jn)

Research notes for recreating the line in a 3D driving game. Every fact has a source. Facts marked **[uncertain]** are poorly sourced or conflict between sources. Facts marked **[OSM-derived]** I measured from OpenStreetMap geometry (Overpass API, data as of 2026-12-04). They are good enough for layout but are not survey-grade. Station layouts are covered separately in `stations.md`.

Short source keys used below:
- **[IRFCA]** Jimmy Jose, *Walayar Ghat Section* photo gallery, 2006. Pages: https://irfca.org/gallery/Trips/south/walayar_jimmy/?g2_page=1, `?g2_page=2`, `?g2_page=3`
- **[TNM21]** https://www.thenewsminute.com/article/two-railway-tracks-have-become-death-traps-wild-elephants-nilgiris-158764
- **[TNM22]** https://www.thenewsminute.com/article/elephant-deaths-not-possible-reduce-speed-trains-railways-tells-madras-hc-162033
- **[RG]** https://roundglasssustain.com/conservation/elephants-railway-tracks
- **[SF]** https://thesouthfirst.com/featured/another-elephant-killed-why-a-5-8-km-stretch-of-the-b-line-track-in-palakkad-is-a-death-trap/
- **[MONG]** https://india.mongabay.com/2018/01/let-the-jumbos-pass-avoiding-elephant-and-human-deaths-around-coimbatore/
- **[SNF]** https://www.sanctuarynaturefoundation.org/campaign/give-walayar%E2%80%99s-elephants-the-right-of-way
- **[DTE]** https://www.downtoearth.org.in/wildlife-biodiversity/ai-enabled-system-successful-in-preventing-elephant-train-collisions-on-kerala-tamil-nadu-border
- **[DTN26]** https://www.dtnext.in/news/tamilnadu/ai-based-alerts-aided-around-7k-safe-jumbo-crossings-in-coimbatore
- **[ETV26]** https://www.etvbharat.com/en/state/world-elephant-day-tragedy-mother-calf-killed-in-train-collision-on-tamil-nadu-kerala-border-calls-grow-for-ai-monitoring-enn26081301381
- **[OSM]** OpenStreetMap via the Overpass API (railway, waterway, landuse and NH544 ways in roughly 10.76–10.96 N, 76.60–76.99 E)

---

## 1. The two alignments (A line and B line)

**Basic arrangement.** Between Kanjikode and Podanur the railway is a "twin single line": two separately built single lines on different alignments, with no fixed up and down lines [IRFCA p3]. Wikipedia describes the two tracks as reuniting briefly at Walayar station and splitting again to join at Kanjikode (https://en.wikipedia.org/wiki/Palakkad_railway_division).

| | A line | B line |
|---|---|---|
| Built | 1861 [TNM21][SNF] | 1974 [TNM21][SNF]; IRFCA says "late 1960's" [IRFCA p1] **[uncertain]** |
| Palakkad–Podanur length | 48.26 km [TNM22] | 52.56 km [TNM22] (52.55 km in [TNM21]) |
| Reserve forest on line | ~17 km, Chullimada–Madukkarai [TNM21] | ~23 km, Kanjikode–Madukkarai [TNM21][SF] |
| Usual direction | Generally trains **towards Palakkad** (westbound) [RG] | Trains **towards Coimbatore** (eastbound) [RG] |
| Ruling gradient Walayar–Palakkad | 1 in 65, with 1 in 50 at one point [IRFCA p1] | 1 in 100 [IRFCA p1] |
| Position | South side, close to NH544 [OSM-derived] | North side, "closer to the ghat" (the northern hills) [RG][OSM-derived] |

- **Direction caveat.** [IRFCA] photographed trains in both directions on both lines and says there are no up and down lines. One November 2021 report puts an eastbound Mangaluru–Chennai train on the "A line" (https://www.thenewsminute.com/article/three-elephants-die-after-being-hit-train-near-coimbatore-158096). For the game, use A = westbound and B = eastbound as the normal pattern, and allow either line to be used in either direction. **[uncertain as a strict rule]**
- **Why B is gentler.** B was built later. It is longer and was cut through slopes to ease the grade [IRFCA p1]. [SNF] says it was built "by leveling and cutting through the steep mountain slopes". B also runs north–south along the course of the Walayar river in places [TNM21].

### Geometry [OSM-derived]

- **First divergence:** about 0.7 km east of Kanjikode station (station near 10.8003 N 76.7548 E). The split is at about 10.802 N 76.762 E, just after a pair of short bridges over the Velancheri Canal.
- **Kanjikode → Walayar.**
  - The B line swings north up to about 10.827 N. It is about 11.3 km long and runs 1.4–3.2 km from NH544.
  - The A line runs ENE through Chullimada station (10.8206 N 76.8039 E, elevation 178 m: https://en.wikipedia.org/wiki/Chullimada_railway_station). It is about 10.3 km long and runs 40–800 m from NH544.
  - The two lines are up to about **2.4 km apart**, typically 1.7–1.9 km.
- **Walayar station** (10.8468 N 76.8376 E): both lines pass through, about 25 m apart. Station facts: 2 platforms and 4 tracks; opened 1904; about 100 m from NH544 (https://en.wikipedia.org/wiki/Walayar_railway_station, https://en.wikipedia.org/wiki/Walayar).
- **Walayar → second rejoin.**
  - Heading toward Tamil Nadu, "Line B branches to the left while Line A branches right" [IRFCA p2].
  - The B line first loops north-west to about 10.865 N 76.830 E, then swings east along about 10.875 N. It is about 8 km long and runs up to 1.8 km from the A line and about 2.1 km from NH544.
  - The A line heads north-east. It crosses the Walayar river at the state border right beside the NH544 "Kerala–Tamil Nadu Border Bridge", skirts the Walayar reservoir shore within about 100–300 m, and is about 6.4 km long.
- **Second rejoin:** about 10.887 N 76.877 E, roughly 2 km west of Ettimadai. From there to Madukkarai the two tracks run side by side 5–15 m apart, like an ordinary double line. There is one short spread of about 130 m near 76.905–76.91 E.
- **Madukkarai → Podanur:** the lines separate again, up to about 1.9 km apart, and run to Podanur. [IRFCA] calls Podanur "the end of twin single line".
- **Overall:** Kanjikode → Madukkarai measures about 27 km by A and about 30 km by B. The official totals are 48.26 and 52.56 km [TNM22].
- **The "island".** [SNF] says the two lines enclose about 2 km² of forest "like an island" that holds water sources. OSM geometry suggests the enclosed areas are larger. **[uncertain]**

### Elevations / summit

Station and town elevations:
- Palakkad Jn: 84 m (https://en.wikipedia.org/wiki/Palakkad_Junction_railway_station)
- Kanjikode: 84 m (https://en.wikipedia.org/wiki/Kanjikode)
- Chullimada: 178 m (Wikipedia, above)
- Ettimadai station: 313 m (OSM node `ele`)
- Madukkarai town: 311 m (https://en.wikipedia.org/wiki/Madukkarai)
- Coimbatore Jn: 411 m (https://en.wikipedia.org/wiki/Coimbatore_Junction_railway_station)
- Shoranur Jn: 29 m (https://en.wikipedia.org/wiki/Shoranur_Junction_railway_station)

The gap floor is described as about 140 m (https://india.mongabay.com/2025/04/the-mountain-pass-that-is-a-morphologic-marvel-and-a-scientific-paradox-commentary/).

I found no published summit height. On these numbers the line climbs fairly steadily eastward, steepest between Kanjikode and Ettimadai. There is no pronounced summit, so model a climb from about 84 m to about 310 m by Ettimadai and Madukkarai, then a gentler rise to Coimbatore. **[uncertain]**

### Curves

- B "curves right from Walayar towards Palghat" [IRFCA p1].
- An observer at a 2018 incident site described about 3 km of straight track with a small curve [RG]. The line is not stated.
- Signals sit at "odd" points because of forest, turns and gradient [IRFCA p1].
- No published curve radii were found. Use the OSM geometry for curves.

### Speed limits

- **Sectional speed (whole line):** the Jolarpettai–Shoranur line is "Group B", up to 130 km/h (https://en.wikipedia.org/wiki/Jolarpettai%E2%80%93Shoranur_line). This is not the ghat speed.
- **Elephant restriction, night:** a permanent 45 km/h restriction from 18:00 to 06:00 on the vulnerable stretches of both lines.
  - On A it covers stretches including Madukkarai and Ettimadai.
  - On B it covers stretches including Kanjikode, Palakkad and Kottekad [TNM21].
  - Southern Railway told the Madras HC in March 2022 that it cannot go below 45 km/h because of the gradient [TNM22].
- **Day limit:** 65 km/h for express and goods trains [RG][SF].
- **Night goods trains:** 25 km/h [RG].
- **2006 photo:** a lineside board on the A line limits goods trains to 25 km/h [IRFCA p1].
- **November 2022 court order:** the Madras High Court ordered 30 km/h at night on Kanjikode–Walayar and threatened a night ban (https://www.onmanorama.com/travel/travel-news/2022/11/25/kanjikode-walayar-train-speed-restricted-due-to-recent-elephantp-deaths.html). Whether this is still in force is **[uncertain]**.
- **Exact km posts of the restriction boards:** not found. The figures "13.9 km of A, 19.41 km of B" appeared only in a search-engine summary that I could not verify. **[uncertain]**
- **Suggested game rule:** 65 km/h by day and 45 km/h from 18:00 to 06:00 from just east of Kanjikode to Madukkarai on both lines. Optionally use 30 km/h at night on Kanjikode–Walayar, and 25 km/h for goods at night.
- **Kilometre posts:** they count from Chennai Central [IRFCA p1]. B-line posts carry an "A" suffix, as in "km 505A/400" [DTNext, section 4]. The suffix is my reading of that notation. **[uncertain]**

---

## 2. Forest

- **Forest type.** The Walayar hill range is about 126 km² on the NW side of the gap and runs from about 60 to 1,700 m.
  - It is mainly **deciduous forest with drier elements**, then semi-evergreen forest (more above about 400 m), then grassland (above about 1,300 m).
  - It is described as among the most disturbed hill tracts in Palakkad district, with about 93 alien invasive taxa.
  - Source: https://scholar.uoc.ac.in/items/c02a9321-6965-4f44-a0d6-d9272ce56f8b
- **Teak plantations.** The deer park beside NH544 at Walayar (110 acres) is "mainly a teak plantation, started in 1997" (https://en.wikipedia.org/wiki/Walayar). Historic accounts say the Walayar forest was worked for railway fuel and teak poles. They name teak, rosewood, venghai (*Pterocarpus*), venteak (*Lagerstroemia*) and irul (*Xylia*) in the lower deciduous zone (Malabar Manual, https://victoriainstitutions.com/malabar/63). That is a 19th-century source.
- **Tamil Nadu side (Madukkarai range, Bolampatti Block I RF).**
  - Track-side invasive **Prosopis juliflora** (about 90 ha) and **Lantana camara** (about 50 ha) are being cleared (https://webjosh.com/article/invasive-shrubs-being-removed-for-better-view-of-wildlife-movement-across-rail-track-in-madukkarai-in-coimbatore-1711803389-26082).
  - The nearby Bolampatti Block II is rocky, steep terrain with dry grass (https://webjosh.com/article/fire-destroys-50-hectares-of-rocky-forest-terrain-near-coimbatore-firefighting-enters-third-day-1681359378-7709).
  - The landscape reads as **dry deciduous / scrub-thorn with lantana undergrowth**, getting drier toward Tamil Nadu. That is my inference **[uncertain]**.
- **Patchiness.** The railway runs along the foothills with high hills to the north and farmland to the south, through isolated forest patches rather than continuous forest [RG].
- **Lineside clearance.** Vegetation is cleared about **10–15 m each side** for loco-pilot visibility [TNM22]. Grass in open areas next to the track (which attracts elephants) is also cleared [RG].
- **Embankments.** At Madukkarai both tracks run on a raised earthen bund above the forest floor [MONG].
- **Density.** "The forest eat up the entire 20 coach train" (B line near Walayar). The B-line home signal stands "inside a thick forest" [IRFCA p1, p2].
- **Not found:** tree heights and a species list for the track corridor. A modelling suggestion, not a sourced fact: a teak / *Terminalia* / *Anogeissus* / *Albizia* canopy about 12–20 m tall, bamboo clumps, lantana shrub layer 1–3 m. **[uncertain, typical of Kerala dry deciduous forest, not verified here]**
- **Seasonal change.** Deciduous forest loses most of its leaves in the dry season (roughly Jan–May). The species list (teak and others) implies this, but I found no Walayar-specific phenology source. **[uncertain]**

---

## 3. Terrain

- **The gap.**
  - Width: about 32 km (https://en.wikipedia.org/wiki/Palakkad_Gap); 24–30 km in https://india.mongabay.com/2025/04/the-mountain-pass-that-is-a-morphologic-marvel-and-a-scientific-paradox-commentary/
  - It lies between the **Nilgiris to the north** and the **Anaimalai hills to the south** (Wikipedia).
  - The line hugs the northern side: the Walayar hills are the northern rim [MONG]. [TNM21] places both lines SE of the Siruvani hills.
  - Southward the view opens over plains and farmland [RG]. Nelliampathy and Anamalai should appear as distant blue ridges. That is geographic inference **[uncertain visually]**.
- **Geology.** The gap sits on the Precambrian Palghat–Cauvery shear zone of granulite-facies rocks (Wikipedia; Mongabay 2025). The area also has marble and limestone: Malabar Cements' limestone is in the Pandarathu valley on the north side of the gap, inside Walayar RF (https://en.wikipedia.org/wiki/Malabar_Cements_Limited).
  - Cutting colour and soil colour: no source found. Grey gneiss rock with reddish-brown soil is a reasonable guess **[uncertain]**.
  - Around Walayar station everything was coated **brown/grey with cement dust**: ballast, signal posts, an old water tank [IRFCA p2, 2006]. This may be less today **[uncertain]**.
- **Water** [OSM-derived unless cited]:
  - **Walayar river.** It is a tributary of the Kalpathipuzha (https://en.wikipedia.org/wiki/Walayar_Dam). The A line crosses it on a bridge that marks the Kerala–TN border, with "Welcome to Tamil Nadu" boards, right beside the NH544 border bridge [IRFCA p2]. OSM puts it at about 10.853 N 76.841 E, about 47 m long. Both lines also have short bridges (16–18 m) at the south end of Walayar station.
  - **Walayar dam and reservoir.** The dam was built 1953–64. It is 20.4 m high and 1,478 m long, with an 18.4 million m³ reservoir (Wikipedia). The reservoir lies **immediately east/north-east of Walayar station**, 100–300 m from the A line and 280–400 m from the B line near the station. The dam (about 10.838 N 76.856 E) is south of the lake.
  - **Kanjikode–Palakkad:** a roughly 170 m double-track bridge over an unnamed river at about 10.815 N 76.675 E, between Palakkad and Kottekad. It is probably part of the Kalpathipuzha system (Korayar?) **[uncertain name]**. Also smaller bridges over the Malampuzha Canal (about 10.810 N 76.657 E) and canals and streams near Kottekad.
  - The Kalpathy river runs near Palakkad Jn.
  - The **Bharathapuzha** runs alongside the Palakkad–Shoranur section (Wikipedia, Shoranur).
  - The **Noyyal** is near Coimbatore (OSM). The railway crossing point was not checked.
  - **Malampuzha dam** is north of Palakkad and is not on the line. Its irrigation canal crosses the line west of Kottekad.
  - B line: a short bridge over the Walayar Irrigation Canal at about 10.865 N 76.831 E. The Trivandrum–Korba Express was photographed "through a bridge on Line B" [IRFCA p3].
- **Madukkarai:** a 72–77 m bridge carries both lines over the Palghat road (SHU52) at about 10.900 N 76.939 E.

---

## 4. Railway structures

- **Elephant underpasses (Tamil Nadu, B line).**
  - **Underpass 1:** at **km 505A/400–500** on the B line, between Madukkarai and Ettimadai (https://www.dtnext.in/amp/story/news/tamilnadu/work-on-temporary-girders-for-elephant-underpass-at-b-line-track-over-2). Another report places it on the "B line between Ettimadai and Walayar" (https://www.dtnext.in/news/tamilnadu/safe-underpass-to-skip-rail-line-awaits-jumbos-731227), so the exact position is **[uncertain]**.
    - Size: about **6 m high × 18.3 m wide**, per search snippets of DT Next and The Hindu. I could not open the full pages, so this is **[uncertain-moderate]**.
    - Cost and build: Rs 7.49 crore. Temporary girders were launched 21 December 2022, later replaced by composite girders. It opened about August 2023.
  - **Underpass 2:** km 506/900–506A/00, also on the B line **[snippet only]**. [ETV26] says two "tunnels" exist between Walayar and Ettimadai on the B line.
  - [DTN26] says "six" underpasses along the B track. This conflicts with the other reports **[uncertain]**.
  - **Kerala side:** in November 2026 two more underpasses were planned "at suitable locations in Walayar", with sites not decided (https://www.onmanorama.com/news/kerala/2026/11/03/ai-alerts-underpasses-planned-to-make-walayar-tracks-safer-for-elephants.html). One under construction is mentioned on the Chavadi–Walayar stretch.
- **Ramps.** TN Forest built ramps on both sides of the B track in the Madukkarai–Walayar section [RG]. Project Kaliru built 3 ramps each side over a 250 m stretch, with 10 infrared tree sensors and one watchtower [MONG, 2018].
- **Fencing.**
  - Ground-level 12 V solar fence: 7.1 km on B and 3.2 km on A in Kerala [TNM21].
  - Hanging solar fences [TNM22].
  - Rail fence (old rails): 3 km on the B track in TN done, 4 km more proposed [DTN26].
  - Old-rail fences on the Kerala side [SF].
  - Elephant-proof trenches: about 12.4 km dug in 2016–17 in the Madukkarai area [MONG].
- **AI detection (TN, Madukkarai range).**
  - **12 towers** with **24 cameras** (thermal and normal) cover about **7 km**: 5 towers on A and 7 on B [DTN26][ETV26].
  - Towers are about **500 m apart** (TN government press release, via search snippet: https://kygcms.tn.gov.in/cms_migrated/document/press_release/pr090224_e_258.pdf).
  - Alerts trigger at about 30 m (100 ft) from the track. The control room is about 1 km from the Walayar border [DTE].
  - In service from late 2023 / Feb 2024.
  - **None on the Kerala side yet**, only planned (Onmanorama Nov 2026).
  - Tower height and design: not found **[uncertain]**.
- **Other.**
  - Solar lights between Kanjikode and Walayar.
  - Elephant-warning signboards, and drivers told to whistle continuously [TNM21].
  - A "honeybee" sound alarm at a **level crossing between Kanjikode and Walayar** [TNM21].
  - Watchers patrol at night (25 in the TN team) [DTN26].
- **Level crossings (OSM-derived).** Several at Walayar station (about 10.850 N 76.838 E), one near Kanjikode (76.743 and 76.751 E), one west of Kanjikode (76.730 E), around 10.875–10.883 N 76.863–76.870 E (between Walayar and Ettimadai), and one near Ettimadai/Madukkarai (10.899 N 76.900 E).
- **Electrification and signalling.**
  - 25 kV AC overhead. Erode–Palakkad was electrified 1996 and Palakkad–Shoranur 1995 (Palakkad division Wikipedia). Coimbatore Jn 1995–96 (Jolarpettai–Shoranur line Wikipedia).
  - Mast style: single-track masts on each separate single line (my inference from the twin-single-line layout). Portals or twin cantilevers where the two run together, Ettimadai–Madukkarai **[uncertain]**.
  - Signalling: colour-light; "Walayar Home Signal on Line A" and on Line B [IRFCA p2]. Derailers are fitted on both lines [IRFCA p1].
  - Block system: I found no evidence of automatic block on Palakkad–Podanur. Automatic signalling is approved only for Erode–Podanur (https://www.dtnext.in/news/tamilnadu/erode-podanur-section-to-get-auto-signalling-848396). Assume **absolute block** between stations **[uncertain]**.
  - The old Walayar cabin between the two lines was in use as a gangmen's rest room in 2006 [IRFCA p1].
- **Traffic.** About 130 trains a day on A+B [DTE]. Over 100 trains a day [SNF].

---

## 5. Lineside features

- **Kanjikode industrial area.** It lies mostly **south of the line**, between the railway and NH544 (OSM landuse).
  - Named plots, west → east: Instrumentation Ltd and the Fluidic Control Research Institute (about 76.723 E), Kingfisher/United Breweries (76.721 E), KOSO, Sinicon, Rubfila, Hindustan Petroleum depot (76.768 E), Arya Vaidya Pharmacy, Shastha and Bhoopathy steels (about 76.761 E), Kinfra textile park, BEML (76.783 E), BPCL (76.780 E), BPL Medical (10.813 N 76.798 E, near the A line).
  - There are also many abandoned quarry ponds north of the line around 76.76–76.79 E.
  - Wikipedia also lists ITI, Saint-Gobain, Pepsi, Marico, PPS Steel (https://en.wikipedia.org/wiki/Kanjikode). OSM does not locate ITI or Pepsi **[uncertain positions]**.
  - **Wind farms** around Kanjikode (https://en.wikipedia.org/wiki/Palakkad_Gap).
  - Ground-mounted solar plants at about 10.79 N 76.77 E (OSM).
  - Industrial sidings at Kanjikode: none confirmed.
- **Walayar.**
  - **Malabar Cements** (Kerala PSU, production since 1984, 6.6 lakh t/yr) sits inside Walayar forest. Its Pandarathu limestone quarry is north of the gap (Wikipedia).
  - The siding takes off at Walayar station: loop and shunting line on the left heading to TN, and another siding toward Coimbatore [IRFCA p1–p2]. It is about 5.6 km long and worked by the company's own diesel shunter (Southern Railway private sidings list, https://sr.indianrailways.gov.in/uploads/files/1738237693626-Electrified%20Assisted%20-%20Private%20Sidings.pdf, via snippet).
  - The factory is visible from the line and "competes with the mountains" behind the Line A home signal [IRFCA p2].
  - **Check posts.** Commercial tax (one of India's 10 biggest), motor vehicles, forest and excise check posts sit on NH544 at the border (https://en.wikipedia.org/wiki/Walayar). Expect long truck queues next to the A line.
- **NH544** (ex-NH47, four-lane) runs parallel on the **south side**. It is within about 40–350 m of the A line from Chullimada to Walayar and close to the station. It is about 2 km from the B line in the forest loops, and 0.5–2.6 km from both lines east of Ettimadai [OSM-derived].
- **Ettimadai.** Amrita Vishwa Vidyapeetham campus (https://en.wikipedia.org/wiki/Ettimadai). Ettimadai station lies between the hills and the highway [OSM].
- **Madukkarai.**
  - **ACC Madukkarai Cement Works**, about 1 Mt/yr (https://www.gem.wiki/ACC_Madukkarai_Cement_Plant). OSM marks an ACC quarry at about 10.924 N 76.951 E, about 2.5 km north of the line.
  - Spurs and sidings at Madukkarai station run around 76.931–76.957 E (OSM).
  - Mango orchards in the area (Madukkarai Wikipedia).
- **Podanur Jn.** 5 platforms and 8 tracks, opened 1862, former division HQ (https://en.wikipedia.org/wiki/Podanur_Junction_railway_station). It is where the twin single lines end.
- **Coimbatore approach.** Dense urban area. Coimbatore Jn has 6 platforms and 15 tracks, opened 1873 (Wikipedia).

---

## 6. Stations, brief look only

- **Shoranur Jn:** 29 m, the largest station in Kerala by area, 7 platforms, a banyan tree between platforms 2 and 3. Near the Bharathapuzha.
- **Ottapalam, Lakkidi, Mannanur, Mankara, Parli:** small stations on the Bharathapuzha valley double line. No details researched; see `stations.md`.
- **Palakkad Jn (Olavakkode):** 84 m, 5 platforms and 13 tracks, division HQ, MEMU shed.
- **Kottekad:** small station (OSM, 10.8162 N 76.6933 E).
- **Kanjikode:** local trains only.
- **Chullimada:** A line only, 2 tracks.
- **Walayar:** both lines plus the cement sidings.
- **Ettimadai:** both lines together.
- **Madukkarai:** both lines together plus sidings.
- **Podanur, Coimbatore:** see above.

---

## 7. Climate and light

- **Wind.** The gap funnels westerly winds, averaging 18–22 km/h, enough for wind farms (Wikipedia). Hot winds from Tamil Nadu warm eastern Kerala in summer (Mongabay 2025).
- **Temperatures.** At Walayar summer averages about 40 °C and winter about 20 °C (Wikipedia, Walayar).
- **Rainfall.** The Palakkad plains average about 2,200 mm (1916–2000; https://www.amrita.edu/publication/changing-rainfall-in-the-palakkad-plains-of-south-india/). Coimbatore is a rain-shadow city at roughly 700–1,000 mm, with October (the NE monsoon) the wettest month (sources conflict). Expect a visible **wet-green west, dry-brown east** gradient across the ghat.
- **Season colours** (inference from deciduous forest and the rainfall pattern) **[uncertain]**:
  - Jun–Nov: green.
  - Dec–Feb: drying, yellow grass.
  - Mar–May: largely leafless, grey-brown canopy, dusty, with burnt or dry grass patches. Fire on rocky slopes near Madukkarai in April 2023 supports this (webjosh fire report above).

---

## 8. Recreation checklist

1. **Twin single lines.** Run double track from Palakkad to about 0.7 km east of Kanjikode (about 10.802 N 76.762 E). There, split into the **B line (north, used eastbound)** and the **A line (south, used westbound)**. Allow running in either direction.
2. **Kanjikode–Walayar.** The B line loops up to 2.4 km north through forest with gentler grades of about 1:100, about 11.3 km. The A line runs straight-ish beside NH544 (south side, 40–800 m) through **Chullimada halt**, with grades up to 1:65 and 1:50 locally, about 10.3 km.
3. **Walayar station.** Both lines meet here, about 25 m apart, with 2 platforms and 4 tracks. Add short bridges at the south end, the old cabin between the lines, **level crossings** at the north end, and the **Malabar Cements siding** and loop on the north/left side going east. Coat the surroundings in **cement-dust brown** and place the cement plant and hills behind.
4. **Walayar reservoir.** Place it immediately NE/E of the station, with the A line skirting its shore (100–300 m) and the dam about 1 km SE.
5. **A line state-border bridge** over the Walayar river, about 1 km NE of the station, beside the NH544 Border Bridge. Add "Welcome to Tamil Nadu" / "Welcome to Kerala" boards and the **check-post truck queues** on NH544.
6. **B-line forest loop.** From Walayar, B goes NW then east along about 10.875 N, up to 1.8 km from A, deep in forest. Add a small canal bridge at about 10.865 N 76.831 E.
7. **Rejoin about 2 km west of Ettimadai** (about 10.887 N 76.877 E). Then run paired tracks 5–15 m apart on an **earthen embankment** through Ettimadai to Madukkarai.
8. **TN elephant zone, about 7 km, Walayar border → Ettimadai/Madukkarai.** Place **12 camera towers** (about 500 m apart, 7 on B and 5 on A), **rail fencing** (3 km on B), **ramps** on both sides of B, one **watchtower**, and **1–2 elephant underpasses** under B (about 18 m wide × 6 m high, composite girder) near km 505A–506A.
9. **Kerala elephant zone, Kanjikode–Walayar.** Low **solar fence** (7.1 km on B, 3.2 km on A), **hanging solar fence** sections, solar lamps, elephant warning boards, and one LC with a honeybee alarm. **No AI towers** (planned 2026 only).
10. **Lineside clearance.** Keep 10–15 m of cleared ground each side, then a wall of dry deciduous forest (teak and similar, 12–20 m **[uncertain]**) with dense lantana underbrush. Use isolated forest patches and farmland toward the south.
11. **Speed boards.** 65 km/h day and 45 km/h night (18:00–06:00) on both lines from Kanjikode to Madukkarai. Goods: 25 km/h at night. Optional 30 km/h night on Kanjikode–Walayar.
12. **Kanjikode industry** south of the line: steel works, BEML, Instrumentation Ltd, breweries and bottling, an HPCL/BPCL depot, solar farms. Add **wind turbines** on the ridges around Kanjikode and quarry ponds north of the line.
13. **Palakkad–Kanjikode.** About a 170 m river bridge near 76.675 E, a Malampuzha Canal bridge near 76.657 E, and Kottekad halt.
14. **Madukkarai.** Station sidings, an overbridge over Palghat road (about 75 m), and the **ACC cement works and quarry** 2–3 km north. Then the lines **split again** to Podanur.
15. **Podanur → Coimbatore.** End of the twin lines. Build up urban density to a large terminal-style junction (6 platforms) at 411 m.
16. **Backdrops.** High forested Walayar and Siruvani hills close to the **north** (the line hugs the foothills). Distant hazy Anamalai and Nelliampathy ridges far to the **south** across the flat gap.
17. **OHE and signals.** 25 kV with single-line masts on each separate line, colour-light signals placed at awkward spots in the forest, and derailers on both lines.

## In the game (6 December 2026)

Kanjikode's loop between the mains is line A's (westbound trains can be looped there). Walayar's
siding links between lines A and B (OSM 195337118, 380623508, 520249774, 520249773) are checked
against the map and not built: docs/palakkad-line-junctions.md, "Rebuilt on 6 December 2026".
