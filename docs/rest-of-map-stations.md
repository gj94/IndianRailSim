# Station modelling guide: Shoranur – Coimbatore, Nilambur branch, Guruvayur branch, Shoranur and Ernakulam chords

Research only, 4 December 2026. This file is for people building these stations in the game. It starts from the user's own notes (`train-game-stage2/.local/route-research/station-layouts.md` and `kozhikode-extension.md`). I checked those notes against Wikipedia (English and Malayalam), Onmanorama, The News Minute, DT Next, NBM&CW and erail.in.

## How to read this

- **Confidence labels.** **High** means a named source states it. **Med** means a source says it but is weak (a Wikipedia infobox with no citation, an aggregator, or one news report). **Low** means my inference or general knowledge. Low items must be checked before you build.
- **Not found** means I looked and found nothing. Never fill those gaps with a guess presented as fact.
- **Blocked sources.** India Rail Info, inkl (The Hindu mirror) and the OpenStreetMap Overpass API refused automated fetches this session (403 / 502), so they were skipped. India Rail Info figures here come from the user's earlier notes (marked "IRI (prior notes)").
- **Things no public source gives:**
  - loop counts and usable loop lengths;
  - line numbering;
  - platform lengths (except Melattur's "24-coach" platform);
  - which side of the tracks most station buildings stand.

  These live in the Station Working Rules and yard diagrams, which Southern Railway doesn't publish. **OSM is the practical source.** Run the repo's register mapping over the widened extract and compare with the counts here.
- **Rule of thumb for lengths (Low).** Where only a coach count is known: an ICF/LHB coach is about 22–24 m, so a "24-coach" platform is roughly 550–600 m. Main-line platforms on this route are mostly built for 24 coaches. Nilambur-branch halts have short, low platforms (Wikipedia, Nilambur–Shoranur line).

### Names in scripts: read this first

- Indian Railways nameboards in Kerala show Hindi, English and Malayalam. In Tamil Nadu they show Tamil, Hindi and English. Order and spelling vary from board to board.
- **I could not see any nameboard photo text.** The "Sourced" names below come from Wikipedia article titles (Malayalam, Tamil, Hindi). Those are *encyclopedia* spellings, and they often add "തീവണ്ടിനിലയം / தொடருந்து நிலையம் / रेलवे स्टेशन" ("railway station"), which I have stripped.
- Boards often differ in small ways. For example, the board form of Shoranur is commonly **ഷൊർണൂർ**, but Wikipedia writes **ഷൊറണൂർ**.
- Names marked *draft* are my own transliterations. They are **not** nameboard text. **Check every name against a current nameboard photo (Wikimedia Commons, the IRI gallery) before you texture a board.**

---

## A. Shoranur Jn – Coimbatore Jn (main line, double, electrified)

Line facts:

- **Track:** double and electrified throughout (Shoranur end 1996–97, Coimbatore end 1995–96; Wikipedia via prior notes). There are two exceptions:
  1. **About 1 km of single track** on the Shoranur triangle legs (section D).
  2. **The Walayar ghat.** From Kanjikode to Madukkarai the "double line" is really **two one-way single lines on separate alignments**, up to 2.5 km apart. They meet only at Kanjikode, Walayar, Ettimadai and Madukkarai. Line A (1861) is 39.05 km and line B (1974) is 42.05 km between Palakkad and Madukkarai (NGT committee report).
- **Elephant speed limits in the ghat:** 45 km/h at night (18:00–06:00) and 65 km/h by day for passenger trains; goods trains lower (NGT).
- **Distances** (IRI, prior notes): SRR 0 → PGT 44.2 → PTJ 94.0 → CBE 99.9 km.
- **Divisions:** Palakkad division runs as far as Madukkarai. Wikipedia puts Ettimadai and Madukkarai in Palakkad division. Podanur is in Salem division.
- **State border:** between Walayar (Kerala) and Ettimadai (Tamil Nadu).

| Code | Station | Malayalam / Tamil | Hindi | PF / tracks | Layout notes | Building | Conf. |
|---|---|---|---|---|---|---|---|
| SRR | Shoranur Jn | ഷൊറണൂർ ജങ്ക്ഷൻ (Wikipedia). Boards likely ഷൊർണൂർ ജംഗ്ഷൻ (*check*) | शोरनूर जंक्शन (*draft*) | 7 / 14 | PF 1–3 mainly for starting and terminating trains; PF 4–7 for long-distance expresses. Single terminal building on the **north** side. Four lifts serve the seven platforms; an FOB is under renovation. 4-way junction (see notes and section D). | Large junction. New Amrit Bharat entrance building, high-roof concourse, AC waiting hall on PF 1; old PF 4 structures to be demolished (Onmanorama, July 2025) | High (Wikipedia, Onmanorama) |
| MNUR | Mannanur | മണ്ണനൂർ (*draft*) | मन्नानूर (*draft*) | 2 / not found | 2 platforms (IRI, prior notes). NSG-6, 8 halting trains | Small roadside station (Low) | Med |
| OTP | Ottapalam | ഒറ്റപ്പാലം (Wikipedia) | ओट्टपालम (*draft*) | 2 / 4 | 2 platforms on the main lines plus 2 more tracks, so probably 2 loops (Low). Stops for some trains running via the B-cabin chord | Medium roadside station. **Murals of local history and culture painted in 2021** (Wikipedia). Upgrade works nearly complete (Onmanorama, Aug 2026) | Med |
| LDY | Lakkidi (IRI "Lakkiti") | ലക്കിടി (*draft*) | लक्किडी (*draft*) | 2 / 4 | Lakkidi level crossing was the last open LC on SRR–PGT (2025), so model a gated LC at the station | Small | Med |
| MNY | Mankara | മങ്കര (*draft*) | मंकरा (*draft*) | 2 / not found | Halt-grade (HG-3) | Halt | Med |
| PLL | Parli | പറളി (*draft*) | परली (*draft*) | 2 / not found | NSG-6 | Small | Med |
| PGT | Palakkad Jn (formerly Olavakkode) | പാലക്കാട് ജങ്ക്ഷൻ (Wikipedia) | पालक्काड़ जंक्शन (Wikipedia) | 5 / 13 | **PF 1–3:** trains towards Palakkad Town, Shoranur and Thrissur. **PF 4–5:** mainly trains towards Chennai (Wikipedia). **MEMU shed**, the first in Kerala, at Olavakkode. Divisional HQ. Pollachi branch (see notes) | Large junction and division HQ. No public architectural description found | High (counts and use); building not found |
| *PGTN* | *Palakkad Town (note only)* | – | – | 4 (1A, 1, 2, 3) / 5 | 4 km from PGT on the Pollachi branch (single, electrified, 110 km/h). A pit line for Vande Bharat / Amrit Bharat sets was due by Aug 2026; not confirmed done | – | Med |
| KJKD | Kanjikode | കഞ്ചിക്കോട് (*draft*) | कंजिकोड (*draft*) | 2 / 4 | **A and B lines diverge here** (NGT km 520.83). Industrial area (Low) | Small | High (NGT); Med (counts) |
| WRA | Walayar | വാളയാർ (Wikipedia); Tamil வாளையார் | वालयार (*draft*) | 2 / 4 | A and B lines meet here (NGT 509.59). Last station in Kerala | Small, forest setting | High / Med |
| ETMD | Ettimadai | எட்டிமடை (Wikipedia) | एट्टिमडै (Wikipedia) | 2 / 2 | A and B meet here (NGT 500.52). Two tracks fits one platform on each one-way line (Low). Serves the Amrita university campus. Elev. 313 m | Small | High (names, counts) |
| MDKI | Madukkarai | மதுக்கரை (Wikipedia) | मदुक्करै (*draft*) | 2 (Wikipedia) or 3 (IRI) / not found | A and B **rejoin for good** (NGT 495.58). The route diagram shows an **ACC cement plant** beside the station; a siding is likely (Low). Elev. 344 m | Small | Med |
| PTJ | Podanur Jn | போத்தனூர் சந்திப்பு (Wikipedia) | पोदनूर जंक्शन (*draft*) | 5 / 8 | Satellite junction of Coimbatore. **Pollachi line** leaves here; the Podanur–Irugur line lets trains bypass CBE (prior notes). Opened 1861/62. Was the HQ of Podanur division until 1956. **S&T Workshop** (since 1958; makes Q-series relays, point machines, block instruments; DT Next). ₹100 cr "second terminal" plan; ₹24 cr Amrit Bharat makeover about 80% done (NBM&CW, Aug 2025) | Old junction ("one of TN's oldest stations"). No architectural description found | High (counts, workshop); Med (rest) |
| CBE | Coimbatore Jn | கோயம்புத்தூர் சந்திப்பு (Wikipedia) | कोयम्बतूर जंक्शन (Wikipedia) | 6 side platforms / 15 | About 165 trains a day. Opened 1 Feb 1873 as a branch from Podanur. **2 pit lines (24 coaches)**, coaching complex "congested" (search summary, prior notes). Lines to Podanur/Shoranur, Irugur/Erode, Coimbatore North/Mettupalayam | Large city junction. Wikipedia has a 1930s aerial photo but no facade description. PPP redevelopment (₹692.65 cr) still at DPR stage | High (counts); facade **not found** |

### Notes for group A

- **Shoranur geometry** (Low; inferred from sources and coordinates, check OSM):
  - The station lies roughly east–west.
  - The **Thrissur and Palakkad lines both reach it from the east**. The **Kozhikode line leaves west**.
  - The **Nilambur branch** leaves towards the north-west. Vadanamkurissi (10°47′N 76°15′E) is north-west of SRR, so the branch probably diverges at the **west** end.
  - Consequences:
    - Kozhikode ↔ Palakkad and Kozhikode ↔ Thrissur trains run straight through.
    - **Thrissur ↔ Palakkad trains that call at SRR must reverse.** That is why long-distance trains use the B-cabin chord.
    - Nilambur trains to and from both Thrissur and Palakkad would run through without reversing, *if* the branch really leaves west.
- **Platform use at SRR:** the Venad Express terminates at Shoranur. It arrives about noon and leaves about 15:00, and an extension to Nilambur is planned (Onmanorama, Oct 2026). Expect it and the Nilambur shuttles on PF 1–3.
- **Pollachi branch at PGT** (Med):
  - Wikipedia says trains need a **loco reversal at PGT**.
  - The 66605 MEMU runs Coimbatore → PGT → Palakkad Town.
  - Together these suggest the branch leaves the **Coimbatore (east) end**. Trains from Shoranur reverse; trains from Coimbatore run straight on.
  - Example: the Amritha Express (Thiruvananthapuram–Madurai) reverses at PGT (general knowledge, Low).
- **Typical traffic:**
  - Through expresses from Kerala to Chennai, Bengaluru and the north. Five pairs moved to the chord in 2019 (section D).
  - Palakkad and Coimbatore MEMUs.
  - The 56604 Shoranur–Coimbatore passenger, which stops everywhere.
  - Freight on night paths, under the ghat limits.
  - Ottapalam: of about 50 trains a day each way, only 16–17 stop (Onmanorama, Aug 2026). Small halts get about 8–14 stoppers (IRI, prior notes).
- **Closed or abandoned stations you may show as ruins:** Bharathapuzha (BPZA), Palappuram (PLPM), Chullimada (CLMD, A line only). Kottekad (KTKU) has no platforms; it is a block point at most.

---

## B. Nilambur branch (Shoranur – Nilambur Road)

Line facts:

- **Track:** 66.1 km of **single** broad gauge.
- **Opened:** 1927 per English Wikipedia (Angadipuram 3 Feb, full line 26 Oct 1927). Malayalam Wikipedia and the station infoboxes say 1921. **The dates conflict**, so treat both as Med.
- **Electrification:** **electrified** and inspected 30 March 2024. Electric locos replaced diesel from **1 Jan 2025**, after the **Melattur traction substation** was commissioned (Wikipedia).
- **Line speed:** 85 km/h (English Wikipedia) or 90 km/h (Malayalam Wikipedia). Build to **85**, Med.
- **Service:** **8 trains a day each way** (erail.in lists 8 down and 7 up, with one up train missing from that list).
  - SRR → NIL in 1 h 30 min to 1 h 50 min, so trains average about 36–44 km/h including stops and crosses.
  - Down departures from SRR: 04:15 (16349 Rajya Rani Express), 07:05 (56607 from Palakkad), 09:10, 10:10 (16326 Kottayam–Nilambur Express), 14:20, 18:00, 19:10, 20:35 (66326 MEMU).
  - Up: the earliest is the 66325 MEMU, Nilambur 03:10 → Shoranur 04:20 (Onmanorama, Sept 2025). The 16325 Nilambur–Kottayam Express leaves about 15:10–15:15, and the 16350 Rajya Rani leaves in the evening.
  - There are **no trains between about 10:00 and 15:00** (Onmanorama, Oct 2026).
  - The Kottayam Express stops at only two of the ten intermediate stations (Onmanorama, Apr 2024).
- **Block working:** no source found. Expect token-less absolute block with block instruments on a single line (Low). A crossing is possible only where a station has a loop.
- **Character** (Wikipedia):
  - small buildings, and low, short platforms;
  - dense vegetation right up to the track;
  - teak and banyan trees, with banyan roots overhanging platforms;
  - at many stations the canopy completely covers the platform;
  - views of the Western Ghats at Nilambur Road;
  - the line was built for **Nilambur teak**.

| Code | Station | km | Malayalam (Malayalam Wikipedia) | Hindi | PF / tracks | Crossing? | Notes | Conf. |
|---|---|---:|---|---|---|---|---|---|
| SRR | Shoranur Jn | 0 | ഷൊറണൂർ ജങ്ക്ഷൻ | (see A) | – | yes | Branch trains likely use PF 1–3 (Low) | – |
| VDKS | Vadanamkurissi | 4.3 | വാടാനംകുറിശ്ശി | *draft* वाडानमकुरिश्शी | not found | no (Low) | Wikipedia's infobox photo is captioned "Vadanamkurishi gate", so there is a level crossing at the station | Med |
| VPZ | Vallapuzha | 10.4 | വല്ലപ്പുഴ | not found (check board) | 1 / 1 | **no** | Platform extended and raised (Lok Sabha answer, search summary) | Med |
| KZC | Kulukkallur | 14.0 | കുലുക്കല്ലൂർ | *draft* | 1 / 1 | **Being built**: 2nd platform under construction. ₹16.1 cr sanctioned (The Hindu, search summary) | Opened as a halt 17 Feb 1958 (Wikipedia text) | Med |
| CQA | Cherukara | 20.6 | ചെറുകര | *draft* | 1 / 1 | no | Locals want the Kottayam Express to stop here | Med |
| AAM | Angadippuram | 27.7 | അങ്ങാടിപ്പുറം | *draft* | 2 / 3 | **Yes** (Low–Med: 2 platforms and 3 tracks, and Wikipedia has a photo captioned "trains crossing") | Has an FOB, an office building, a waiting shed and an **FCI food godown**, so expect a goods siding (Low). Amrit Bharat works. Serves Perinthalmanna. Main intermediate stop | Med |
| PKQ | Pattikkad | 33.3 | not found | *draft* | 1 / 1 | no | Midway point. Larger waiting hall promised | Med |
| MLTR | Melattur | 40.5 | മേലാറ്റൂർ | *draft* | 1 → 2 | **Being built.** New **24-coach platform** done; crossing station "due next month" (Onmanorama, Oct 2026). ₹14.58 cr | "Antique station building, lot of trees", much of it lost to electrification works. Site of the **traction substation** | Med–High |
| TUV | Tuvvur | 46.9 | തുവ്വൂർ | *draft* | 1 / 1 | no | Platform extension under way for a MEMU stop | Med |
| TDPM | Thodiyapulam | 51.2 | തൊടിയപ്പുലം | *draft* | not found | no (Low) | – | Low |
| VNB | Vaniyambalam | 55.5 | വാണിയമ്പലം | *draft* | 2 / 2 | **Probably yes.** "Crossing-station construction" was inspected here in Jan 2025 (Onmanorama), and it has an FOB. The Wikipedia figure of 2 tracks looks out of date | Serves Wandoor. NSG-5 | Med |
| NIL | Nilambur Road | 66.1 | നിലമ്പൂർ റോഡ് | *draft* | 2 / 4 | Terminus (run-round possible on 4 tracks, Low) | 4 km from Nilambur town, on the Kozhikode–Ooty road. Amrit Bharat upgrade; an underpass at the station gate. The parcel service has ended | Med |

### Notes for group B

- **Crossing stations today** (Low–Med): **Angadippuram and Vaniyambalam**, plus the terminals. **Melattur** has probably just been commissioned or is about to be, and **Kulukkallur** is under construction. For a 2026 build, a safe model is loops at AAM, VNB and MLTR, with KZC as a later option. Average spacing is then about 20 km, which explains the 1.5 h runs.
- **Hindi names:** I found no source for any branch halt. "*draft*" in a Hindi cell means "not found: transliterate from a nameboard photo".
- **Buildings:** typical Kerala branch halt.
  - Low single-storey office with a sloping **tiled roof**, sometimes with laterite or whitewashed walls (general knowledge, Low).
  - Short low platform, no covered roof beyond the building verandah.
  - Trees give the shade. The tree canopy over the platform *is* the platform roof here, and it is the signature look of the line (Wikipedia).

---

## C. Guruvayur branch (Thrissur / Punkunnam – Guruvayur)

*As built (5 Dec 2026, `docs/guruvayur-line.md`): the mapped turnout 642 m north of Punkunnam on the Up (west) line with the mapped crossover to the Down line; Punkunnam unchanged (2 tracks); Amala Nagar a halt without a loop; Guruvayur 3 platform roads (third face reconstructed), fan and buffers where mapped, rakes standing on its roads.*

- **Track:** 23 km of **single** line, opened 9 Jan 1994, 90 km/h, **electrified** (WAP-4 and WAP-7 listed; electrification date not found). The OHE is being renewed for higher speeds (Kerala Kaumudi). Thiruvananthapuram division (Wikipedia, Guruvayur–Thrissur spur line).
- **Junction:** the branch leaves the main line at **Punkunnam**, about 2 km north of Thrissur. Official km 30.80 against Thrissur's 32.81 (prior notes).
  - Guruvayur is north-west of Thrissur, so trains from Ernakulam run Thrissur → Punkunnam → branch **without reversing**. Not stated by any source (Low), but consistent with the through times below.
  - Wikipedia gives Punkunnam only 2 tracks, so the **turnout is probably outside the platforms** (Low).
- **Halt:** **Amala Nagar** (AMLR) at about km 15–16 from Guruvayur, about 7–8 km from Thrissur. Wikipedia marks it as a halt. No other halt found.
- **Service:** **7 trains a day each way**, all daily (erail.in, down direction):
  - 56314 and 56318 Ernakulam–Guruvayur passengers;
  - 56115 and 56316 Thrissur–Guruvayur passengers;
  - 16127/16128 Chennai Egmore–Guruvayur Express;
  - 16327/16328 Madurai–Guruvayur Express;
  - 16341/16342 Guruvayur–Thiruvananthapuram Intercity.

  Thrissur–Guruvayur takes 30–66 min. Night arrivals (01:25, 23:14) and very early departures (03:25, 05:50) are typical, because these are temple-town trains. A daily evening 56115/56116 pair was (re)introduced in Jan 2026 (Onmanorama).
- **Guruvayur terminus:** **3 platforms and 4 tracks**, "for both passenger and shunting purpose" (Wikipedia). Infobox structure "Modern". Amrit Bharat money sanctioned (figures conflict: ₹5.11 cr, ₹10 cr, ₹12 cr).
  - **I found no source for a temple-style building.** Treat the "temple-style" idea as unverified. Use photos.

| Code | Station | km from TCR | Malayalam | Hindi | PF / tracks | Notes | Conf. |
|---|---|---:|---|---|---|---|---|
| TCR | Thrissur | 0 | – | – | 4 / 6 (prior notes) | Branch trains start or terminate here or pass through | Med |
| PNQ | Punkunnam (junction) | about 2 | പൂങ്കുന്നം (Wikipedia) | *draft* पूंकुन्नम | 2 / 2 | NSG-6, Thiruvananthapuram division. A suburban stop for Thrissur; all passengers and a few expresses stop. India Rail Info classes it as a junction | Med |
| AMLR | Amala Nagar (halt) | about 7–8 | *draft* അമല നഗർ | *draft* | not found (probably 1, Low) | Halt near Amala hospital (Low) | Low–Med |
| GUV | Guruvayur | 23 | ഗുരുവായൂർ (Wikipedia; the fetched text had a stray glyph) | *draft* गुरुवायूर | 3 / 4 | Terminus near the temple. Parking. Building "Modern" | Med |

---

## D. Junction cabins and chords

*As built for Ernakulam (5 Dec 2026, `docs/ernakulam-chord.md`): C is two junctions on plain line at the mapped turnouts (-906, -706) with the mapped crossover; the chord is double (two one-way lines on the mapped tracks); D cabin (ERSD) at its mapped node; the Kottayam leg single from its mapped turnout.*

### Shoranur B cabin and the triangle (SRRB)

- **Where:** B cabin is on the Thrissur line, **1.23 km from SRR** (official Thiruvananthapuram division map, prior notes). The chord runs from there to the Palakkad line **about 1 km east of SRR**. It is described as a "link line" bypassing SRR, with a long-standing demand for an island platform on it (Wikipedia, SRR).
- **Chord length:** not found. Estimate 1–1.5 km (Low).
- **A cabin (SRRA):** the Palakkad-side cabin at SRR (IRI, prior notes). Its km was not found.
- **Single legs:** the Thrissur–Shoranur and Palakkad–Shoranur routes are "single lane for more than one kilometre", and trains are held between Shoranur and Vallathol Nagar (Kerala Kaumudi, Aug 2024). Doubling of "the one-km triangle" is sanctioned: ₹67.39 cr, bridge first, with yard remodelling and electronic interlocking. Completion date unclear (Hindu and Kaumudi, via prior notes).
  - **Model the triangle legs as single** unless you are building a post-doubling scenario.
- **Trains using the chord (High):** from 1–5 April 2019 these were moved to "Shornur B line" (The News Minute, 4 Mar 2019):
  - 12511/12512 Raptisagar Express (Gorakhpur–Thiruvananthapuram)
  - 12521/12522 Barauni–Ernakulam
  - 22645/22646 Indore–Thiruvananthapuram Ahilyanagari
  - 22647/22648 Korba–Thiruvananthapuram
  - 13351/13352 Dhanbad–Alappuzha

  The article says "more than 10" trains but names only these. The **Sabari Express** joined in Jan 2024: its stops became Thrissur → Wadakkanchery → Ottapalam (Onmanorama, Sept 2023). Most chord trains have **no stop between Thrissur and Palakkad** (Onmanorama, Aug 2026).
- **Which trains reverse at SRR** (Low, from the geometry above): any Thrissur ↔ Palakkad train that *calls* at SRR. Before 2019 that included the trains above. No current list was found. Check NTES for trains with a long SRR halt (10 min or more) on a Thrissur–Palakkad path.
- **Signalling at the cabins:** not found.

### Ernakulam C cabin, D cabin and the chord (ERSC, ERSD)

From India Rail Info timetables in the user's prior notes, consistent with Onmanorama (May 2026):

- **C cabin (ERSC)** is about **1.0 km south of Ernakulam Town (ERN)**, on the main line into Ernakulam Jn (ERS). There the line splits: straight on to ERS, or onto the **chord to D cabin**.
- **D cabin (ERSD)** is about **2.5 km from ERS** on the Kottayam leg, which passes the diesel loco shed 0.5 km out of ERS. It is **1.7 km from C cabin** along the chord. From D cabin the Kottayam line runs 7.2 km to Tripunithura.
- **Use:** trains from the north to Kottayam **skip ERS** and call at Ernakulam Town instead. Example: the 12626 Kerala Express runs ERN → ERSC → ERSD → Tripunithura.
  - In May 2026 coastal trains diverted for ERS yard renewal ran "via Kottayam between Ernakulam Town and Kayamkulam", with extra stops at ERN, Kottayam and Chengannur. That is the chord in use.
- **Double or single:** IRI lists both cabins as "Double Electric-Line", so the chord is probably double (Low). Confirm on OSM.
- **Marshalling yard:** the Ernakulam marshalling yard (about 10 yard lines plus a coaching depot) may lie along this chord (Low).

| Cabin | Position | Function | Conf. |
|---|---|---|---|
| SRRB | Thrissur line, 1.23 km from SRR | Junction of the Thrissur line and the chord to the Palakkad line | High (position), Low (chord length) |
| SRRA | Palakkad side of SRR | Station cabin | Med |
| ERSC | About 1.0 km south of ERN | Main line to ERS / chord to ERSD | Med |
| ERSD | About 2.5 km from ERS on the Kottayam leg | ERS leg and chord join, line on to Kottayam | Med |

---

## What to check on OSM before building

1. **Shoranur:**
   - Does the Nilambur branch diverge at the west end and on the north side?
   - Do the Thrissur and Palakkad lines both enter from the east?
   - Where exactly does the B-cabin chord join the Palakkad line?
   - Where are the single-line sections?
2. **Palakkad Jn:** the Pollachi branch end, the position of the MEMU shed, and which side the building is on.
3. **Ghat stations** (KJKD, WRA, ETMD, MDKI): how the A and B lines arrange at each platform. ETMD's "2 tracks" suggests no loops.
4. **Coimbatore Jn:** the approach from Podanur and the exits to Irugur and Coimbatore North. Do any Kerala trains reverse there? (Not established.)
5. **Nilambur branch:** loops at AAM, VNB and MLTR (and KZC), and sidings at AAM (FCI).
6. **Punkunnam:** the turnout position and which side the branch leaves.
7. **Ernakulam:** whether the C–D chord is double, and where the marshalling yard is.

## Sources

Read this session (page opened):

- Wikipedia: [Nilambur–Shoranur line](https://en.wikipedia.org/wiki/Nilambur%E2%80%93Shoranur_line); [Malayalam version](https://ml.wikipedia.org/wiki/ഷൊറണൂർ_-_നിലമ്പൂർ_തീവണ്ടിപ്പാത); [Shoranur Jn](https://en.wikipedia.org/wiki/Shoranur_Junction_railway_station); [Palakkad Jn](https://en.wikipedia.org/wiki/Palakkad_Junction_railway_station); [Coimbatore Jn](https://en.wikipedia.org/wiki/Coimbatore_Junction_railway_station); [Podanur Jn](https://en.wikipedia.org/wiki/Podanur_Junction_railway_station); [Ottapalam](https://en.wikipedia.org/wiki/Ottapalam_railway_station); [Walayar](https://en.wikipedia.org/wiki/Walayar_railway_station); [Ettimadai](https://en.wikipedia.org/wiki/Ettimadai_railway_station); [Madukkarai](https://en.wikipedia.org/wiki/Madukkarai_railway_station); [Guruvayur](https://en.wikipedia.org/wiki/Guruvayur_railway_station); [Guruvayur–Thrissur spur line](https://en.wikipedia.org/wiki/Guruvayur%E2%80%93Thrissur_spur_line); [Punkunnam](https://en.wikipedia.org/wiki/Punkunnam_railway_station); [Angadipuram](https://en.wikipedia.org/wiki/Angadipuram_railway_station); [Melattur](https://en.wikipedia.org/wiki/Melattur_railway_station); [Nilambur Road](https://en.wikipedia.org/wiki/Nilambur_Road_railway_station); [Vadanamkurishi](https://en.wikipedia.org/wiki/Vadanamkurishi_railway_station); [Vaniyambalam](https://en.wikipedia.org/wiki/Vaniyambalam_railway_station); [Vallapuzha](https://en.wikipedia.org/wiki/Vallapuzha_railway_station); [Tuvvur](https://en.wikipedia.org/wiki/Tuvvur_railway_station); [Pattikkad](https://en.wikipedia.org/wiki/Pattikkad_railway_station); [Cherukara](https://en.wikipedia.org/wiki/Cherukara_railway_station); [Kulukkallur](https://en.wikipedia.org/wiki/Kulukkallur_railway_station)
- The News Minute, trains to skip Shoranur (Mar 2019): https://www.thenewsminute.com/kerala/over-10-long-distance-trains-skip-shoranur-station-kerala-april-97730
- Onmanorama:
  - Venad Express extension and Melattur crossing station (Oct 2026): https://www.onmanorama.com/news/kerala/2026/10/08/venad-express-extension-nilambur.html
  - Nilambur MEMU timing (Sept 2025): https://www.onmanorama.com/travel/travel-news/2025/09/22/nilambur-shoranur-memu-schedule-revised-morning-kannur-railway-train.amp.html
  - Nilambur Amrit Bharat works and crossing stations (Jan 2025): https://www.onmanorama.com/travel/travel-news/2025/01/11/kerala-shoranur-nilambur-amrit-bharat-railway-station.html
  - Kottayam Express stops (Apr 2024): https://onmanorama.com/travel/travel-news/2024/04/13/nilambur-kottayam-express-indian-railway-train-stops-66-kilometres.html
  - Shoranur renovation (Jul 2025): https://www.onmanorama.com/news/kerala/2025/07/26/new-look-shoranur-railway-station-renovation.html
- erail.in, trains between stations: https://erail.in/trains-between-stations/shoranur-jn-SRR/nilambur-road-NIL and https://erail.in/trains-between-stations/thrissur-TCR/guruvayur-GUV
- DT Next, Podanur S&T workshop (Apr 2018): https://www.dtnext.in/news/tamilnadu/podanur-rail-workshop-turns-60
- NBM&CW, Podanur as second terminal (Aug 2025): https://www.nbmcw.com/news/southern-railway-to-develop-podanur-station-as-second-terminal-for-coimbatore.html

Search summaries only (weaker):

- Ottapalam stoppers (Onmanorama, Aug 2026): https://www.onmanorama.com/news/kerala/2026/08/31/ottapalam-railway-station-news.html
- Sabari Express bypass (Onmanorama, Sept 2023): https://www.onmanorama.com/travel/travel-news/2023/09/18/sabari-express-shoranur-station-no-stop-january-2024.amp.html
- Kerala Kaumudi on the Shoranur single legs: https://keralakaumudi.com/web-news/en/2024/08/NMAN0520312/1.html
- Guruvayur evening passenger (Onmanorama, Jan 2026): https://www.onmanorama.com/news/kerala/2026/01/17/thrissur-guruvayur-train-rajeev-chandrasekhar.html
- Coimbatore PPP status: https://rsdebate.nic.in/bitstream/123456789/753544/1/PQ_266_13122024_U2183_p1569_p1572.pdf
- Ernakulam diversion (Onmanorama, May 2026): https://www.onmanorama.com/travel/travel-news/2026/05/09/train-services-through-ernakulam-junction-diverted-due-to-track-works-temporary-stops-announced.amp.html

From the user's prior notes (not re-fetched): NGT committee report on the Walayar lines, the Thiruvananthapuram division system map 2024, and India Rail Info station pages and timetables. Full URLs are in `station-layouts.md`, section 6.

Blocked this session: indiarailinfo.com (403), inkl.com (403), overpass-api.de (502).
