# The orange Vande Bharat

28 December 2026. The saffron and grey Vande Bharat chair-car train, 8 and 16 cars: `vb8o` and `vb16o`.
How the real train looks and where it runs in Kerala, how sure that is, and how it is made in the game.

**How sure each point is:** **[C] certain**: seen in two or more photographs, or in one clear one and stated in the press.
**[L] likely**: one picture or one source. **[G] guessed.** Photographs were looked at only; nothing of them is in the game.

## 1. In short
- It is the blue train's body in another paint, with small changes inside. So it is the blue train's models here too, with
  the paint, the lettering and the trim put on as each car is built. It costs 2.7 MB, not some 700.
- Same length, mass, power, brakes, doors, cab and sounds as `vb8` and `vb16`.
- The dress shown is the one of the trains built from early 2024 on. The very first orange train (24 September 2023,
  Kasaragod - Thiruvananthapuram) had a **silver-white lower nose, apron and lower cab side** and a dark blue name [C]. It is not made.

## 2. Which Kerala services run with it
| Service | Real trains | The orange train | Sure |
|---|---|---|---|
| Thiruvananthapuram - Kasaragod by **Kottayam** | 20633/20634 | since 10 January 2025, **20 cars** | [C] |
| Thiruvananthapuram - Kasaragod, later Mangaluru, by **Alappuzha** | 20631/20632 | 8 cars from 24 September 2023, on some days a blue one; taken away in September 2024; 16 cars, orange, from 22 May 2025; 20 cars since 9 September 2025 | [C] to 2024 and for May 2025; the colour of the 20-car train [L] |
| KSR Bengaluru - **Ernakulam** by Palakkad | 26651/26652 | 8 cars, orange, since November 2025; 16 cars since 17 August 2026 | [C] for the 8 cars; the colour of the 16-car train [G] |

For a timetable: all three may run with it. `vb16o` stands for the 16- and 20-car trains (the game has no 20-car
formation), `vb8o` for the Alappuzha train of 2023-24 and the Bengaluru train of 2025-26. No timetable uses it yet.

## 3. Outside
| Part | How it is | Sure |
|---|---|---|
| Roof, shoulder, all passenger doors | orange. Air conditioners grey, horns and vents black | [C] |
| Ground colour of the sides | charcoal, nearly black | [C] |
| Windows | one black glass band over panes and pillars. No bright frame round any of them: the emergency window is told by its notice alone. (The blue model has a metal frame there; it is painted black.) | [C] |
| The long panel between the doors | a **brown-grey** (taupe), both ends leaning alike: the top towards the rear of the car, the bottom towards the cab | [C] |
| Orange band | under the windows, inside that panel: INDIAN RAILWAYS at the rear, a round badge, the same in Hindi in front | [C] |
| Above the windows | the car's number in orange, four leaning orange stripes, the destination display in a dark field, then taupe again: a short patch on the driving car, a long strip on the others | [C] |
| Small marks by the doors | the flag with a white card; a "75" with a waving flag and two yellow lines | [C]; their exact words [G] |
| Cab side | charcoal, a leaning taupe panel with the white Make in India roundel; the orange band runs through the crew's door and arches over the name in white with a curve and a flag stripe; charcoal below | [C] |
| Crew's door | bare metal frame, a long rail on either side, PILOT / TRAIN MANAGER above, a flag and a green lamp | [C] |
| Nose | orange brows and lower nose with a seam down the middle, taupe-grey round the black windscreen, a dark panel with a round badge, charcoal apron with a silver lip | [C] |
| Bogies and equipment | dark grey, as on the blue train | [C] |
| The end by the gangway | charcoal; the small orange corner low beside the last door | [L] |
| Bellows between the cars | light blue-grey. (The real one covers the whole end of the car; the model's covers the passage only) | [C] |
| Car numbers 241561 ... 241569 | of the right series, not of one real train | [G] |

**The taupe.** Measured in the sunlit photograph the panels are about 70/60/51 to 83/69/58 (red/green/blue, of 255): a
brown-grey, warmer than "grey" suggests. The first pictures came out greener than that (75/70/59), from the paint and from the
green field beside the track. The paint was made less green, the field sandy: now 89/73/59 in full sun, 68/62/57 in the half
shade. Photographs differ among themselves; the last word is a look on the screen.

## 4. Inside
From one photographed report of a new train, checked with the list of 25 changes ICF gave the press in 2023.

| Part | Change from the blue train | Sure |
|---|---|---|
| Chair car seats | the same blue with specks; a light blue smooth headrest; the back in one grey shell | [C] |
| Executive seats | the chair car's blue instead of charcoal and red; sky-blue headrest | [L] |
| Pocket nets | grey-blue | [L] |
| Toilets | white seat ring; basin and counter in one piece, pinkish beige, and deeper (one photograph, beside the blue train's). The colour is made; the depth and the wide, curved counter are not | [L] |
| Side panels, ceiling, floor, lights | no difference seen: left alone | [L] |
| Cab | the press speaks of one colour for the desk; the pictures show much the same desk. **Left as it is** | [G] |

Known and not made: harder recline and softer cushions, better sockets, less transparent blinds, clear covers over the
extinguishers, a changed talk-back unit, bottle ring and footrest details.

## 5. How it is made
- `sim/stock/ported_stock.gd`: the two kinds; `ORANGE` names the blue one each is like. Every vehicle of the formation says `dress = "orange"`.
- `game/orange_vande_bharat.gd`: puts the lettering on a car and gives each material that differs an orange twin. The blue
  train's materials are never touched. Wear, dirt, rain, shadows, occlusion, windows at night, doors and cut-outs are the blue car's own.
- `game/shaders/vb_orange_paint.gdshaderinc`: the paint, by where a point lies on the car. `game/orange_vande_bharat.json`: where the panels lie on each car, and which material gets what.
- `assets/models/ported/vb_orange_marks.glb`: lettering and marks, from `tools/blender/build_vb_orange_marks.py`. Drawn there with
  shapes and with the PC's Arial and Nirmala; the lion, the badges and the flags are plain drawings of our own, not the official artwork.
- **Far away**: the blue train's skins with their own colours, `far/<car>_orange_colour.png`. Made without a window; run it
  again when the paint, the marks or the blue far pictures change: the three commands at the head of `tools/vb_orange_charts.gd`.
- **Pictures**: `tools/blender/vb_orange_scene.py -- <nose|side|side_dtc|train|chair|executive|toilet|cab> <file.png>`. It reads the
  same models, paint rules and data as the game, but the light is Blender's and there is no wear on them; the cab picture
  shows the desk of the car's own model, which the game replaces with the working one.
- **For the main PC**: `docs/vb-orange-main-pc.patch` (its names in the service list, `game/launch.gd`). After
  `docs/whole-map/main-pc-goods-engines.patch`, if both are wanted. Without it the list shows "vb8o".
- Tests: `tests/test_orange_vande_bharat.gd`; the shaders are really compiled there, also without a window.

**Copies of a material** go through `game/material_copy.gd`. Godot's `duplicate()` loses a transform given to a shader, in the
copy and in the source. Until 29 December 2026 the paint therefore took height for length: each car was half orange, half grey,
and its inside walls were orange. The far form was right, for it is made from the paint file without the game's materials.
The same fault let the ceiling strips of the LHB coaches glow at one end only.

**What it costs:** 2.7 MB in the built game (lettering 0.9, far colours 1.8), 2.6 MB in the repository. In memory, beside a
blue 16-car train, a second train in orange added 13 MB in all (its 16 cars' nodes, 307 materials, 8 more shaders; measured
without a screen, so without the graphics card's share). Nothing while no orange train is about.

**The day's seal:** `sim/stock/ported_stock.gd` is one of the files a prepared day is sealed with (`docs/day-seal.md`). The orange
kinds change no train of any timetable, but after merging this the shipped day must be **resealed by a replay**
(`tools/reseal-day.mjs`), as after any change under `sim/`. That is not a remake.

## 6. To look at on a screen
Seen on 29 December 2026: the side at 10 m by day, and the inside by day and night. The rest in this order:
1. The nose from the platform by day: where the orange, the grey and the charcoal meet; the name and the curve on the cab side.
2. The side at 5, 50 and 150 m: no flicker of the lettering on the paint (it stands 6.5 mm off the wall), no jump in colour where the far form takes over (about 200 m).
3. The tone of the taupe and of the orange in sun, in cloud and in rain.
4. A door opening: leaf orange, nothing left hanging in the doorway.
5. At night: the lit windows; the dark sides under platform lamps.
6. Inside, both classes: the edge between headrest and back, and which way the grey shell looks in each half of the car.
7. The first orange train to come into view: a longer frame while its shaders are made?

## 7. Sources
Wikimedia Commons, photographs: *Mini Vande Bharat Saffron-Grey livery*; *Blue-White and Saffron-Grey Vande Bharat Express
trains*; *New Jalpaiguri Patna Saffron Grey Mini Vande Bharat Transet* (4 March 2024); *Ernakulam Vande Bharat Express*;
*Bengaluru - Ernakulam Vande Bharat Express*; *Thiruvananthapuram Kasaragod Vande Bharat Express (via Alappuzha) - 1st Rake*.
railpictures.net 841480, 841917, 864324, 894522.
Services: onmanorama.com, 21 September 2023; 19 November and 31 December 2024; 3 January and 1 to 9 November 2025; 16 and
17 August 2026. English Wikipedia's articles on the three services.
Inside: Team-BHP thread 279812; the 25 changes in swarajyamag.com (July 2023) and ixigo.com (story 1181339).
IRFCA was searched too; nothing on this dress was found there.
