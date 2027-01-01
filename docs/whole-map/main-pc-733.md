# Hand-over to the main PC: the day of 733 trains

Written on PC A on 28 December 2026, brought up to date on 29 December: **the day is recorded and sealed** (`record-733.md`, "How it went"). **R136 (61d465a6) is merged in**, so the base is R136. Under `sim/` the code is that of eb96aef9; R136 changed nothing there. `main-pc.md` and `main-pc.patch` are of the 582-train day and are done with.
Times marked * are estimates.

## What is new since R136 (61d465a6)

- **The timetable, edition 8: 733 services** (582 before): 26 Vande Bharats, 190 superfasts, 236 mails, 281 locals; 193 stations. Notes: `planner.md`, `services.md`.
- **Light engines** (names ending in "Light engine"), WAG-9 and WAG-12B, with the working cabs of R135 (both are in `CHOICES` and `LOCOMOTIVES` now, which R136's notes still miss): `docs/light-engines.md`.
- **The orange Vande Bharat**, `vb16o` and `vb8o`: `docs/vb-orange.md`. To the simulation it is the white one.
- **The dispatcher**, 19 files under `sim/`: `dispatch.md`. Among them the end of the half-second stops of R134 to R136 while a train waits to start (R136 has nothing against them).
- **Dispatcher's plan map**: open line is no longer drawn and named as a platform.
- **Tools** for making and checking a timetable (`tools/whole_map/`), and 11 new test files (435 in all with R136's three).
- **Not changed:** `data/routes/`, the map, `tools/native/`, the save format.

## In this order

| | Step | Command | Time | Graphics card |
|---|---|---|---|---|
| 1 | Merge. R136 is in this branch already (one conflict, in `docs/assets.md`: both sides kept), so this is a fast-forward. If main has moved past 61d465a6: an ordinary merge; see "If main has moved" | `git fetch origin && git merge origin/next/tt4-join` | 5 min | no |
| 2 | **The two patches, in this order.** Tried one on top of the other on this branch with R136 in it: both go in cleanly. **Without the first the game freezes** in a light engine on V, then Page Down | `git apply docs/whole-map/main-pc-goods-engines.patch`<br>`git apply docs/vb-orange-main-pc.patch` | 1 min | no |
| 3 | The saved states, `next-tt4-day`, 972 MB | `node tools/day-release.mjs fetch`, then `node tools/day-release.mjs check` (must say `next-tt4-day: 1138 states in place`). It checks the SHA-256 before it takes the old day's states away. Release `next-tt4-day` on gj94/Train-Game-Work, one file, `next-tt4-day-1.tar`; the commands were tried on PC A in a separate folder with the old day in it | download, then half a minute | no |
| 4 | Is the seal good here? | `node tools/reseal-day.mjs --check` must say sealed; `node tools/verify-timetable-variants.mjs` | 1 min | no |
| 5 | Import the new models and pictures | `<godot> --headless --path . --import` | 5 min* | no |
| 6 | **The voices** (below) | | 30 min* | **yes** |
| 7 | README.md: 582 becomes 733 (lines 11 and 64); CLAUDE.md names no number any more; `docs/cabs/wag9.md` and `wag12b.md` no longer need to say that the player cannot get there | | 10 min* | no |
| 8 | All tests, 435 files | `powershell -File tools\run-tests-parallel.ps1`; `node --test tests/day_seal.test.mjs tests/pack_day.test.mjs tools/audio-source/coach-rattle.test.mjs` | about 3 h* of one process | no |
| 9 | The screen checks (below) | | 1.5 h of a person* | **yes** |
| 10 | Build | as always | | shaders |

- **The native library need not be built again**: its sources are those of R135 and R136.
- **Resealing: no**, as long as `sim/`, `data/routes/kerala_coast`, the timetable and `tools/native/railcore/src` stay as merged. The two patches touch only `game/`.

### If main has moved

Changes in `game/`, pictures and sounds do no harm to the day. If `sim/` or the native sources changed: `node tools/reseal-day.mjs --jobs=N` replays 64 stretches and seals again (17 min 39 s with four processes on PC A). If it says the day is another, or if `data/routes/` changed, the day has to be recorded again.

## The voices

**1,172 clips**: 150 train numbers and 143 names, each in Malayalam, Tamil, Hindi and English; about 74 minutes of speech. 4,108 of the 5,280 needed are there. Light engines (6 trains) are not announced and need none; the test leaves them out as the game does.
92 clips of the bank are no longer used; they may stay. Commands: `docs/station-announcements.md` (`build_bank.py --need`, `--jobs --new`, `--suspects`, `--finish --new`), with `art/timetables/kerala-round-the-clock.json` as the day's pack.

26 words were missing in Malayalam, Hindi or Tamil and are written now (24 entries in `tools/announcements/texts.py`). **Nobody who speaks the languages has read or heard them.**

**34 more for the 917-train day into Chennai** (31 December 2026), written the same way and also **read and heard by nobody who speaks the languages**. "Not sure" names the languages whose spelling most needs a look:

| Word | Malayalam | Hindi | Tamil | Not sure |
|---|---|---|---|---|
| Aluva | ആലുവ | आलुवा | ஆலுவா |  |
| Arakkonam | ആരക്കോണം | अरक्कोणम | அரக்கோணம் | Malayalam |
| Ariyalur | അരിയലൂർ | अरियलूर | அரியலூர் | Malayalam |
| Beach | ബീച്ച് | बीच | கடற்கரை |  |
| Boat | ബോട്ട് | बोट | போட் | Tamil |
| Chalakudi | ചാലക്കുടി | चालकुडी | சாலக்குடி | Hindi |
| Chengalpattu | ചെങ്കൽപട്ട് | चेंगलपट्टु | செங்கல்பட்டு | Malayalam |
| Chengannur | ചെങ്ങന്നൂർ | चेंगन्नूर | செங்கன்னூர் | Tamil |
| Cholan | ചോളൻ | चोलन | சோழன் | Malayalam, Hindi |
| EMU | ഇ എം യു | ई एम यू | இ எம் யூ | Malayalam, Hindi, Tamil |
| Empty | ഒഴിഞ്ഞ | खाली | காலி | Malayalam, Hindi, Tamil |
| Ernakulam | എറണാകുളം | एर्णाकुलम | எர்ணாகுளம் |  |
| Guduvancheri | ഗുഡുവാഞ്ചേരി | गुडुवांचेरी | கூடுவாஞ்சேரி | Malayalam, Hindi |
| Idappally | ഇടപ്പള്ളി | इडप्पल्ली | இடப்பள்ளி | Tamil |
| Kanchipuram | കാഞ്ചീപുരം | कांचीपुरम | காஞ்சிபுரம் |  |
| Karaikkudi | കാരൈക്കുടി | कारैक्कुडी | காரைக்குடி | Malayalam |
| Kovilpatti | കോവിൽപ്പട്ടി | कोविलपट्टी | கோவில்பட்டி |  |
| Kuttippuram | കുറ്റിപ്പുറം | कुट्टिप्पुरम | குற்றிப்புரம் | Tamil |
| Local | ലോക്കൽ | लोकल | லோக்கல் | Tamil |
| Mannai | മന്നൈ | मन्नै | மன்னை | Malayalam, Hindi |
| Mannargudi | മന്നാർഗുഡി | मन्नारगुडी | மன்னார்குடி | Malayalam |
| Melmaruvattur | മേൽമരുവത്തൂർ | मेलमरुवत्तूर | மேல்மருவத்தூர் |  |
| Pallavan | പല്ലവൻ | पल्लवन | பல்லவன் |  |
| Rockfort | റോക്ക്ഫോർട്ട് | रॉकफोर्ट | மலைக்கோட்டை | Malayalam |
| Salem | സേലം | सेलम | சேலம் |  |
| Sethu | സേതു | सेतु | சேது |  |
| Thanjavur | തഞ്ചാവൂർ | तंजावुर | தஞ்சாவூர் |  |
| Tindivanam | തിണ്ടിവനം | तिंडिवनम | திண்டிவனம் | Malayalam |
| Tirumalpur | തിരുമാൽപൂർ | तिरुमालपुर | திருமால்பூர் | Malayalam |
| Tiruppadiripuliyur | തിരുപ്പാതിരിപ്പുലിയൂർ | तिरुप्पादिरिपुलियूर | திருப்பாதிரிப்புலியூர் | Malayalam, Hindi |
| Uzhavan | ഉഴവൻ | उळवन | உழவன் | Malayalam, Hindi |
| Villupuram | വില്ലുപുരം | विल्लुपुरम | விழுப்புரம் | Hindi |
| Virudhunagar | വിരുദുനഗർ | विरुदुनगर | விருதுநகர் | Malayalam |
| Vriddhachalam | വൃദ്ധാചലം | वृद्धाचलम | விருத்தாசலம் |  |

"Beach" is said கடற்கரை in Tamil and "Rockfort" மலைக்கோட்டை, as the places are called there; "EMU" is spelled out; "Empty" (an empty rake's run) is translated.

## Saved games

- **Saves from R134, R135 and R136 still load** (R136 changed neither the map nor the format; tried with states of R134's day). Same map, same format. Such a save goes on **with its own 582 trains**, not with the new timetable. Tried without a screen: three saved states of the old day (08:20, 12:30, 18:30)
  load with this code and run on for 10 minutes. Not tried: a player's own save file, and what the service browser and the boards show in one.
- Saves from before R134 are of another map and do not load; that is so since R134.
- To say to players: start a new day to get the new trains.

## To look at on a screen

Nothing here has been seen on a screen. Most important first.

1. **Frame rate at the fullest times** (`--benchmark-day=HH:MM`), against R136: **18:30** (126 trains booked at once, the most) and **10:20** (up to 140 at once in the trial days).
2. **The former stutter times**, with the trace on, in a train near the place. Looked for: a stop of about half a second, once a second.

   | Day | Times |
   |---|---|
   | R134 to R136 | 06:29 to 06:36, 08:26 to 08:36, 12:20 to 12:30, 15:06 to 15:16, 18:10 to 18:20 |
   | First drafts of this one | 08:00 to 08:10, 12:00 to 12:20, 15:10 to 15:30, 17:50 to 18:00, 21:20 to 21:30 |

   Mended in 02ca8405 and 68dc584c; without a screen the entries over 100 ms went from 578, 601 and 360 to 9, 0 and 0 in three of the draft's spells (`dispatch.md`).
   Also look at the first step of the simulation after a start at a time, which R136's notes give as 222 to 240 ms (L217 at 21:10). Here, without a screen and after the game's own warm-up, the first step took 26 to 29 ms at 21:10, 18:30, 10:20 and 08:00. The old day was not
   measured the same way, so this is no proof that it is gone.
3. **Light engines:** V, then Page Down (must not freeze); the cabs of WAG-9 and WAG-12B at both ends: gauges, handles, standing up, both side doors; a light engine seen passing.
4. **The orange train**, seven points in `docs/vb-orange.md` section 6: nose and platform side; the side at 5, 50 and 150 m and the far form at about 200 m; the colours in sun, cloud and rain; a door opening; night; inside both classes;
   whether the first one to come into view makes a long frame.
5. **The dispatcher's plan map:** platform names right at every station, above all where the next station's code begins with P (once "PPKQ_M0" stood there); no platform on open line.
6. **The service browser:** every train has its rake's name (without the patches 14 rakes have none); light engines are listed as such.
7. **Announcements** of some new trains in all four languages.
8. What is left of `game.md`, "To look at on a PC with a graphics card".

## Red on purpose

`test_station_announcements.gd`, `test_the_shipped_bank_says_every_service_of_the_day_in_each_language`, until step 6. Any other red test is a fault. (An earlier version of this page was wrong here: until 29 December the test asked for light
engines too and would have stayed red with all voices made.)

**All tests on PC A.** On the recorded day before R136 was merged (432 files): 3,169 passed, 7 failed. Four of the seven were tests that still described the old day or left something out, one is the voices, one was the build's shader
starts (below), one waited for the short drives. Afterwards, on this branch with R136 in it, 87 files were run again, each alone: those R136 added or changed, all that had failed, the 29 that read the day, and those about trains and walking. 690 of 691 tests pass; **red is only the voices.**
`test_light_engines` and `test_ir_stock` had been green only when another file had put the goods engines' floors in place before; they do it themselves now. R136's seven Python tests in `tools/maps/` were not run (PC A has neither shapely nor numpy).

## The build's starts for the shader cache

`tools/gather-shader-cache.mjs` plays 13 starts to gather the shaders. Ten named trains or times of the old day and would have stopped the build at its end; they are chosen anew. A script looked at all 13: the train exists,
is on the railway at that time, has the same rake and number of vehicles as the old one, and the view and weather are unchanged. **Nobody has played them: PC A has no graphics card for it. Please play them once before the build.**

| Start | Old day | New day | Train of the new day | Where |
|---|---|---|---|---|
| junction-rain | M061 13:05 | M094 12:36 | Hyderabad - Kollam Junction Sabarimala Special, `icf`, 23 vehicles | Ernakulam Town 8 min to Kottayam in 40 min |
| junction-night-storm | S117 21:25 | S132 20:42 | Patna - Ernakulam Junction Patna Superfast Express, `lhb`, 23 vehicles | Aluva 3 min to Ernakulam Town in 11 min |
| outside-day | V005 07:27 | V009 10:13 | Mangaluru Central - Chennai Central Vande Bharat, `vb8`, 8 vehicles | Shoranur Junction 6 min to Palakkad Junction in 23 min |
| passenger | M132 21:25 | S149 20:02 | Ernakulam Junction - Hazrat Nizamuddin Millennium Superfast Express, `lhb`, 23 vehicles | Ernakulam Junction 4 min to Ernakulam Town in 2 min |
| kottayam-line-rain | S046 10:40 | M054 10:15 | Hubballi - Kollam Junction Hubballi Special, `lhb`, 23 vehicles | Changanassery 3 min to Tiruvalla in 4 min |
| ghat | V012 10:50 | V012 10:50 | KSR Bengaluru - Ernakulam Junction Vande Bharat, `vb8`, 8 vehicles | Coimbatore Junction 5 min to Palakkad Junction in 40 min |
| memu-morning | L019 06:38 | L021 06:38 | Kollam Junction - Ernakulam Junction MEMU, `memu3`, 8 vehicles | Ettumanur 4 min to Kuruppanthara in 3 min |
| humsafar-dusk | S100 18:13 | S114 18:05 | Gandhidham - Tirunelveli Junction Gandhidham Humsafar Express, `humsafar`, 20 vehicles | Thrissur 38 min to Ernakulam Town in 15 min |
| backwaters-outside | K1 08:20 | K1 08:20 | Ernakulam Junction - Nagercoil Junction Passenger, `icf`, 21 vehicles | stands at Karunagapalli |
| madurai-night | M096 19:30 | M168 20:51 | New Jalpaiguri - Nagercoil Junction Amrit Bharat Express, `ab2`, 24 vehicles | Madurai Junction 18 min to Virudhunagar Junction in 9 min |
| pollachi-line | S102 17:50 | S059 08:55 | Chennai Egmore - Palakkad Junction Chennai Egmore Palakkad Express, `lhb`, 23 vehicles | Udumalaippettai 12 min to Pollachi Junction in 12 min |
| chaos-day | K1 07:40 | K1 07:40 | Ernakulam Junction - Nagercoil Junction Passenger, `icf`, 21 vehicles | Karuvatta 2 min to Haripad in 6 min |
| chaos-night-rain | S111 21:20 | S141 22:27 | Thiruvananthapuram Central - Silchar Aronai Express, `lhb`, 23 vehicles | Ernakulam Town 0 min to Aluva in 15 min |

Differences: `memu-morning` is at Ettumanur, not Chingavanam (same line); `pollachi-line` runs the other way between Udumalaippettai and Pollachi, in daylight; K1's two are further south than in the old day. None of the 13 shows an orange
train or a light engine: one start of each (`vb16o`, `wag9`, `wag12`) is worth adding. One example in a comment no longer works: `tools/record_weather_sound.gd` names V011 at 21:30, which has ended by then.

## Still open

- The day is called "Kerala & Tamil Nadu 733" unless the user says otherwise.
- V012 and V020 (26651 and 26652, KSR Bengaluru - Ernakulam) are recorded as white trains.
