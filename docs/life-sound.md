# The sound of an inhabited railway (agent soundlife, 13 December 2026)

The user, 13 December 2026: "make the railway and overall visible world more active ... Think
from the perspective of an Indian railway traveler". The game had the train's sound, the
weather, a wet night's frogs and the station announcements. This is the rest of what a
traveller hears: people, animals, roads and villages.

**Nobody has listened to any of it.** Every judgement here is from numbers: spectrograms
against descriptions of the real sound, levels against the game's own mix, event rates,
the pitch of a bell as a train passes it. What is unverified by ear is listed under "Not
verified"; the constants to adjust are named under "To adjust by ear".

## What you hear

| Where | What |
|---|---|
| **On a platform** | The crowd: a few people talking, and the crowd proper, which grows as a train runs in and is fullest while one stands (by the hour, the station's size and the trains; quiet at a halt where the platform draws no staff or sellers). **Vendors calling** "chaaya, chaaya, kaapi", "vada, vada ... pazhampori", "vellam", "pathram", "kadala", "biriyani, oonu" (Tamil calls at the stations whose boards are Tamil): newspapers in the morning, meals at meal times, roasted nuts from the afternoon, tea, snacks and water all day. Where the platform draws its tea and snack sellers (`docs/platform-life.md`) the call comes from the man you see: the tea man calls tea and coffee, the snack man snacks, the same man the same voice, often beside a standing train, now and then without one. Where that feature is off, a vendor walks the length of the standing train past you, so the call comes up and goes away. The tea man's glasses and urn. Somewhere along the station a luggage trolley rattling over the paving and a porter's "vazhi, vazhi!" (20 to 55 m off: none is drawn moving). The tea stall's glasses. Small birds singing in the trees (a magpie-robin's whistled phrase, a bulbul, a tailorbird: many at first light, a few through the day, some as they roost). Crows on the roof, sparrows and mynas in the trusses, pigeons cooing and clattering up when a train runs in, a kite whistling overhead, a dog. Autos and cars hooting in the forecourt. **The guard's whistle** as a locomotive-hauled train starts away (units get the bell code in the cab, so none). |
| **A platform at night** | A few low voices, no birds, no trolley; a seller calls seldom; a far dog; the **tube lights' hum** near a lamp; crickets on a dry night. |
| **From the train between stations** (plain head out, at an open door or window; faint and dull in an AC coach or a closed cab) | A **level crossing's bell** while its gates are shut, the **horns** of the waiting traffic (scooters, autorickshaws, cars, a bus or lorry on a main road), an engine idling, a bicycle bell, and a burst of horns as the gates open: all swept past with the Doppler shift of your own speed. Children shouting "tata!" at the train, a dog barking at it, a goat, a cyclist's bell: a little ahead and to one side, so the train runs up to them and leaves them behind. By day crows, a kite, a koel (mornings and late afternoons), small birds singing when the train is slow or standing, a cow, a kitchen's pressure cooker at meal times; at first light a cock; morning and evening a temple's bell, a church's bell. At night dogs, and on a dry night crickets (a wet night's frogs and crickets are the weather's own). |
| **Inside a coach** (passenger views, walking the train) | Fellow passengers talking (louder on the run: people speak up), the ceiling fans of a non-AC coach, a cough, a phone that rings and is answered, a neighbour saying something you can follow, a tea vendor coming through the aisle past you. In **AC classes** no fans, the talk 9 dB quieter, little from outside. At night the talk nearly gone and someone snoring a few berths away. |
| **In a cab** | Nothing of its own; the world outside through the shell. |

Under an announcement everything here drops 9 dB (and a vendor waits longer between calls).
In a tunnel nothing is heard from outside. Paused, loading, fast-forwarding or with the
Approved track reference chosen, nothing plays.

**In the bank but not played** unless `TRAIN_GAME_LIFE_SOUND_EXTRAS=1`: a far loudspeaker's
tune (morning and evening), a festival's drums across the fields (evenings) and a crying
baby in the coach. They are the three likeliest to be wrong and nobody has heard them; the
brief said to leave the tune out if it could not be made well, and that cannot be told here.

Left out on purpose: a call to prayer or any chant (a prayer), any real song, hymn, jingle,
brand or voice; a station bell or gong (it could not be confirmed here as current practice
at Kerala's stations, where the public address announces trains).

## The mixer

Three levels under **Overall**, each with mute (`audio_preferences.gd DETAILS`, saved in
`user://audio.cfg`): **Platform life** `life` (vendors, crowd, trolley, tea stall, whistle,
tube lights), **Lineside life** `life_line` (birds and animals, crossings, villages; the birds
at a station too), **Fellow passengers** `life_coach`.

Buses: `LifeSound` (sends to the train output and its limiter; the ducking is its volume),
under it `LifeOutside` (everything outside the listener's vehicle: its volume and low-pass
are the shell's, from `listening_space.gd`, as the weather's are) and `LifeInside`.

## How it works (`game/life_sound.gd`)

One node for the journey (`main.gd`, one line). **Twelve players in all**, made once: six
one-shots, two placed loops (a crossing's bell, an idling engine, a snorer, a loudspeaker or
drums, tube lights, crickets: the two most important wanted), two crowd beds at the two
nearest platform screens, the coach's talk and its fans. So never more than twelve voices.

- **Twice a second**, by turns, it looks at the station (the one the boards hold live) and
  the platform's sellers if that feature is running, or at the trains standing there or
  coming in (from `train_views`) and the nearest level crossing within 420 m with its state
  (`level_crossing_view.gd crossing_state`, the gates' own rule). A pass later it starts
  what is due, so looking and starting never fall in the same frame.
- **Ten times a second** it sets the buses (shell, ducking), the beds, the placed loops, walks
  the vendors and moves each playing sound to where it is.
- **Every frame**, only while a sound rides with a coach or is being swept past by a moving
  train: its position and its pitch (`listening_space.gd doppler`). Otherwise nothing.
- A voice is free when its sound's length has run on the game's own clock (so a pause holds
  it, and tests run faster than real time).
- Positions are kept absolute and given to the players minus the floating origin, so a
  rebase moves nothing.
- The lineside between stations is a grid of 256 m cells in absolute map coordinates
  (`cell_sound`): by a hash of the cell three in four have one possible sound at a fixed spot
  in the cell; it sounds when the listener comes within range, at the right hour and weather
  (`cell_plays`), at most once in two minutes a cell and one new sound every 3 to 7 s. It
  does not look at the scenery: a temple's bell may ring where no temple is drawn, and the
  children who shout are not the children `docs/line-life.md` draws.
- The platform's sellers are read from `platform_life_manager.gd` by name only (`_near`,
  `actors` and their count, `role`, `pos`, `person_seed`): if that changes or is switched off the calls fall
  back to this file's own walking vendors. Nothing else depends on another feature.
- The bank's files are read by the loader's threads after the journey starts (reading the
  156 files took the main thread 0.8 to 1.1 s on a busy PC); a sound not yet in is not played.

**Off switch:** `TRAIN_GAME_NO_LIFE_SOUND=1` (read once when the script loads): the node is
not made. It is **on by default**, as the weather's sounds were when nobody had heard them;
to keep it off until the user has, make `DEFAULT_ON` in `life_sound.gd` false
(`TRAIN_GAME_LIFE_SOUND=1` then switches it on for a run). The user took synthesised
"random sounds" out of the game on 2 December (ringing clanks, coach rattles "like a plucked
string", the coach's ventilation hum): the bells, glasses and fans here are the nearest
things to those, so they are kept low and each group has its mute.

`TRAIN_GAME_LIFE_STATS=1` prints the average and the worst frame every 20 s, and the first
few frames over 0.5 ms with what took the time.

Four things about Godot's sound found on the way (they matter for anything else that uses
`AudioStreamPlayer3D` or looped WAVs):

- **Starting a Vorbis stream costs the main thread about 0.7 ms** (the decoder's set-up); a
  WAV 0.02 ms. So the bank is WAV.
- **`attenuation_filter_cutoff_hz` goes by the level, not the distance**, `volume_db`
  included: a player at -25 dB had 15 dB taken off a 5 kHz cricket at 12 m. It is switched
  off here (20500 Hz).
- **`max_db` caps volume and nearness together**: left at its default a vendor half a metre
  away was 14 dB over his level. Each player's `max_db` is its `volume_db`.
- **A looped WAV's `loop_end` is in frames, and the game's WAVs are stored as QOA**:
  `data.size() / 2` is then a fifth of the length. `weather_audio.gd wave()`,
  `audio_layers.gd wave()` and `stopping_audio.gd` set it that way: the rain's 10.9 s beds
  loop their first 2.2 s, the wind's 5.5 s its first 1.1 s. Measured: `rain-drops` played
  alone through `weather_audio.gd wave()` repeats itself every 2.206 s (105,892 frames at
  48 kHz, which is its packed size over four). **Not changed** (not this agent's files):
  `roundi(stream.get_length() * stream.mix_rate)` is the length.

## The sounds (`assets/sounds/life/`, 156 files, 24 MB)

No recordings, no downloads, no real voices (`docs/assets.md`).

- **Synthesised** (`tools/life-sound/synth_life.py`, numpy and scipy, seeded). What each was
  built to be, and what the file measures (`tools/life-sound/inspect_life.py`):

  | Sound | Built as | Measured |
  |---|---|---|
  | House crow | a harsh "kaa": a pulse train on 480-640 Hz with every other period weaker (roughness), arching up then falling, through 1.25, 1.9 and 2.9 kHz; two to four caws | 88 % of the energy 1-3 kHz, centroid 1.7 kHz, 0.25-0.4 s a caw |
  | Koel | a whistled "ku-oo" sliding from 0.76 to 1.2 kHz, five to seven calls, each a little higher and louder | pitch 1.24 kHz, 95 % voiced, 86 % 1-3 kHz |
  | Street dog | barks of 0.13-0.2 s, pitch falling from about 450 to 250 Hz, formants 0.62, 1.25, 2.4 kHz; in twos and threes | centroid 1.1 kHz, half below 1 kHz |
  | Sparrows, mynas | chirps of 35-90 ms sweeping in 3-5.2 kHz, a few fuller notes at 1.7-2.6 kHz | 76 % 3-8 kHz, about ten a second |
  | Pigeons; their wings | "gu-gu-groo" on 400-450 Hz; wing claps nine to twelve a second, thinning | 99 % under 1 kHz; nine claps a second |
  | Small songbirds | a magpie-robin's phrase of five to eight whistled notes sliding between 2.2 and 4.6 kHz; a bulbul's three or four quick notes at 1.9-2.9 kHz; a tailorbird's two-note chip at 4.2-5 kHz six times a second | pitch 3.0-3.2 kHz, 2.4 kHz, 4 kHz; 79-99 % voiced |
  | Kite | a shrill whistle near 3.5 kHz breaking into a falling whinny of nine to fourteen notes | pitch 3.1 kHz, 81 % 3-8 kHz |
  | Cock, cow, goat | three short rising notes and a long one that climbs, holds and falls hoarse; a low nasal note that opens (115-150 Hz); a note on 380-480 Hz shaking nine to eleven times a second | pitch 726 Hz; 156 Hz; 412 Hz |
  | Crickets (dry night) | five field crickets, each three or four 18 ms pulses at 26-34 a second, 4.3-5.2 kHz, over a far shimmer | all of it 3-8 kHz, centroid 4.8 kHz |
  | Crossing bell | a hammer on a steel gong nine times a second, partials from 1.18 kHz | 92 % 1-3 kHz, strokes 9 a second |
  | Horns | a narrow pulse train (the diaphragm) through a 1.7-3.6 kHz resonance: scooter 410-470 Hz, auto 560-640 Hz, car two notes a third apart on 340-430 Hz, bus 300-325 Hz, lorry 250-275 Hz | pitch 457, 607, 307 Hz; harmonic stacks to 8 kHz |
  | Idling engines | firing pulses through an exhaust's resonances: motorcycle 11 a second, auto 17, bus 27 | 84-91 % under 300 Hz |
  | Bicycle bell | "tring-tring", the striker rattling round a 2.15 kHz dome | 75 % 1-3 kHz |
  | Trolley | iron wheels' rumble (60-420 Hz), a click and a rattle of the frame at each 0.6 m slab joint at walking pace, a squeak | 4.7 knocks a second |
  | Tea glasses, urn | a spoon in a glass (2.3-2.9 kHz), glasses set down, a steel urn's lid and tea running | pitch 2.7 kHz; urn 290 Hz |
  | Guard's whistle | a pea whistle about 3 kHz, the pea trilling it some 40 times a second | pitch 3.0-3.1 kHz |
  | Tube lights; fan | chokes: 100 Hz and its harmonics; a three-blade fan at 390 rpm: the air, each blade passing, the motor's hum, a ticking cage | pitch 100 Hz; 82 % under 1 kHz |
  | Phones | invented marimba figures and a plain trill: no real ringtone | |
  | Baby; snore; cough | wails on 430-540 Hz, rising and falling, hoarse at the top; the palate fluttering 26-34 times a second on the breath in; bursts | pitch 505 Hz; 91 % under 300 Hz |
  | Pressure cooker | a rising hiss and a 3.3-3.9 kHz shriek, sputtering down | pitch 3.6 kHz |
  | Temple bell; church bell | a brass hand bell rung steadily and a hanging bell struck three times; one bell tolling with hum, prime, tierce, quint, nominal | |
  | Festival drums | a line of high, hard drum strokes, a bass side, hand cymbals on the beat, quickening: a rhythm only | nine strokes a second |
  | Loudspeaker melody | an invented slow pentatonic line on a reed-like voice over a drone and a hand drum, 380-3200 Hz as through a horn speaker. It quotes no song, hymn or prayer and has no words | |

- **Spoken** by AI4Bharat Indic Parler-TTS (Apache-2.0, the installed model the announcements
  use; `tools/life-sound/render_calls.py`): twelve vendor calls by three synthetic men's voices
  in two takes each, three porter's shouts, children's "tata!" (women's voices raised a fourth
  and layered three or four deep), and 43 sentences of small talk in Malayalam, Tamil, Hindi
  and English by nine voices. `tools/life-sound/build_life_bank.py` leaves out takes whose
  length does not fit their text or that are mostly unvoiced, lifts the calls 2.5 semitones
  and hardens them (a shouted voice has more at 1-4 kHz), draws out the last voiced stretch
  of every second take 1.7 times ("chaayeee"; the other take stays as spoken), groups a man's takes by what he
  sells (tea and coffee: six takes; fried snacks: four), and **layers the babble**: 26 voices
  for a platform's talk, 60 for a crowd, 18 for a coach, 5 for the night, each at its own
  distance (level and low-pass), pitch and moment, wrapped round the loop, with people
  shifting and sandals under them. No sentence can be followed in it; eight sentences are
  also kept whole for the neighbour in the coach.
  One more check on the 75 takes kept, since nobody can hear them: the islands of sound in
  each (60 ms of quiet between) against the words of its text. 66 are within half to 1.6
  times the word count; the six "kaapi" takes have two islands a word (the stop in
  "kaappi"), three others one island more or fewer than that range. No take is one unbroken
  noise or a string of fragments; what the words sound like is still unheard.
- Every file is levelled to -20 dBFS over its sounding part, peak at most -1.5 dBFS; the
  game's levels (`KIND` in `life_sound.gd`) sit on top.
- WAV, 16 bit, mono: the calls 22.05 kHz, the babble and other dull sounds 16 kHz, the rest
  32 kHz (Godot stores them as QOA: about 5 MB in memory).

To make them again:

```
C:\TrainGameTTS\venv\Scripts\python.exe tools/life-sound/render_calls.py     # GPU, 5 minutes; only when nobody plays
C:\TrainGameTTS\venv\Scripts\python.exe tools/life-sound/synth_life.py
C:\TrainGameTTS\venv\Scripts\python.exe tools/life-sound/build_life_bank.py
```

then Godot `--import`.

## Levels

Set against the game's own mix (`docs/weather-sounds.md`): a coach's running sound about A
-28 dBFS, the station's announcements about -37 (their loudest second -28), a storm's rain in
the open -34, light rain -45. All A-weighted RMS in dBFS on the master; nothing clips.

**The life sounds alone** (`tools/capture_life_sounds.gd`, headless, the node run by hand):

| Scene | Average | Loudest second | Quietest second |
|---|---|---|---|
| Platform, a train standing 4 m away, 09:00 (crowd, two vendors, birds, trolley, glasses) | -42.4 | -33.6 | -54.1 |
| Platform, no train, 09:00 | -44.2 | -39.6 | -55.4 |
| The same under an announcement | -52.6 | -48.7 | |
| Platform at 02:00 (low voices, tube lights, crickets) | -56.9 | -52.8 | -61.6 |
| Standing 15 m from a shut crossing (bell, engine, horns) | -33.0 | -27.7 | -36.6 |
| Riding past it at 90 km/h, 6 m from the gate, head out | -39.0 | -29.6 | |
| In a sleeper coach at a stand, 11:00 (talk, fans, a vendor through, a phone) | -44.7 | -38.5 | -52.3 |
| The same on the run (people speak up) | -40.7 | -36.3 | -49.6 |
| In an AC coach | -45.8 | -38.5 (a phone) | -65.9 |
| In a sleeper at 01:30 (fans, someone snoring) | -49.3 | -48.5 | -53.9 |
| The lineside head out at 90 km/h, 08:00 | -51.3 | -35.0 (children) | silent |
| The same at a sleeper's window | -58.3 | -45.6 | silent |
| The same from an AC coach | -72.4 | -60.6 | silent |
| The lineside at 22:30 (crickets, a dog) | -53.1 | -41.7 | -58.5 |

The crossing's bell passed at 90 km/h was read back from that recording: 1266 Hz coming up
(x1.073), 1180 Hz abeam, 1094 Hz going away (x0.927): the Doppler shift of 25 m/s.

**In the real game** (`tools/record_life_sound.gd`, the development launcher, Movie Maker
lockstep; Kerala Long Haul, K1 at Ernakulam Junction, 07:13-07:17):

| Recording | Life | Train | Announcements | Master |
|---|---|---|---|---|
| On foot on platform 1, 80 s, four trains standing | -40.8 (loudest second -32.9) | -87 | -38.3 (loudest second -28.5) | -37.1 |
| In K1's middle coach (non-AC, with ceiling fans), standing, 27 s | -43.3 | -60.4 | | -43.2 |
| The same, drawing out to 60 km/h, 55 s | -42.6 | -31.3 | | -31.0 |
| The same, running at 60-79 km/h past three shut crossings, 88 s | -40.5 | -25.6 | | -25.5 |
| Head out of K1's cab at 75-87 km/h, 130 s, past a shut crossing | -45.1 (loudest second -29.3, the bell abeam) | -23.4 | | -23.0 |

- **On the platform** the platform's own sellers were found (four or five within 75 m) and
  did the calling: 21 calls in 80 s from two men (a tea man, a nut seller; since then each
  waits about twice as long between calls), 3 sparrows, 2
  crows, pigeons and their wings, 7 clinks of glasses, a trolley with a shout, 4 horns from
  the forecourt, a dog. The announcement for K1 began 47 s in: the life sounds went from
  about -41 to -50 under it.
- **In the coach** at a stand the life sounds are the sound of the scene; on the run they sit
  15 dB under the train's: the train is never masked. As K1 started the guard whistled; in
  the 88 s after, three crossings' bells, 16 horns, a bicycle bell, three koels and two dogs
  were started, and inside a phone, its answer, two coughs and a vendor through the aisle.
- The platform again with the final code, 60 s: life -40.7, announcements -40.1 (loudest
  second -28.5), 17 calls, a kite, the rest as before.
- **The same platform at 23:30**, 45 s: life -47.9 (its loudest second -34.9, a seller's
  call close by), the tube lights' hum and the crickets from the first second, a far dog,
  four calls from two sellers. (Since then one seller's voice at night, not two, and longer
  between his calls.)
- **The platform at 06:10** (the last build), 40 s: life -40.7; six phrases of birdsong (a
  robin, a tailorbird), eight calls from two sellers, crows, sparrows, pigeons and their
  wings, a far trolley, glasses, a guard's whistle as a train started.
- **Head out** in the 130 s: the crossing's bell and an idling engine, six horns, three
  koels, two crows and one group of children: now and then, as meant.
- **A Vande Bharat's chair car** (V011 at 07:00, 108 km/h, through a station and on), 50 s:
  life -53.3 against the train's -28.2: 25 dB under, quiet as an AC coach is. Inside, a
  neighbour's sentence and a cough; of the eleven sounds started outside, none above -46.

## Cost

- **GPU: none.** No draw calls, no primitives, no textures.
- **Main thread**: `TRAIN_GAME_LIFE_STATS=1` in the real game, Movie Maker at 30 frames a
  second, **with seven or eight other Godot instances running on the PC** (the other
  agents'), so every figure is an upper bound:

  | Run (final code unless said) | Frames | Average | Worst |
  |---|---|---|---|
  | Ernakulam Junction platform 1 at 07:13, four trains standing, five sellers near | 2,560 | 0.039 ms | 0.34 ms |
  | The same at 23:30 | 2,030 | 0.038 ms | 2.1 ms |
  | V011's chair car at 108 km/h, through a station | 1,980 | 0.040 ms | 0.45 ms |
  | Head out of K1 at 75-87 km/h past a shut crossing | 4,820 | 0.040 ms | 0.44 ms |
  | Ernakulam Junction platform 1 again, the last build but for the birdsong | 1,970 | 0.043 ms | 0.43 ms |
  | The same at 06:10, the last build (birdsong) | 1,820 | 0.038 ms | 0.32 ms |
  | K1's coach standing at Ernakulam and drawing out, the last build | 3,350 | 0.040 ms | 0.38 ms |
  | The same once more, 90 s | 3,890 | 0.038 ms | 0.52 ms |
  | K1's coach from Ernakulam to 79 km/h, three crossings (an earlier build: looking for trains and starting events in one frame) | 6,100 | 0.064 ms | 2.6 ms |
  | Everything due at once, by hand, sixty frames a second (the test) | 10,800 | 0.006-0.018 ms | 0.3-0.6 ms; 1.05, 1.8 and 3.0 ms in three of some twenty-five runs |

  The median frame is 0.009 ms (most frames do nothing); the ten-a-second pass is 0.1-0.2
  ms. The frames over 1 ms: one in the pass that looks for trains (the earlier build), one
  in the pass that starts events (1.1 ms, normally 0.02-0.2), one in the mixing pass (2.1 ms,
  normally 0.1): three stalls in three different pieces of code in about 28,400 frames. A
  fixed 14 microsecond loop timed on the same PC at the same hour spiked to 0.3-0.5 ms within
  20,000 turns, so these look like the PC and not a piece of this code; that is a reading,
  not a proof. Since the earlier build, looking and starting are a pass apart, the station's
  screens are asked for once (after a rebase the boards work them out again: milliseconds)
  and trains are looked for half as often.
  Since looking and starting were set a pass apart, no frame passed 0.52 ms in seven of the
  eight runs made (20,400 frames); the eighth has the two stalls at night.
  **To be measured on a quiet PC**: the average is well inside 0.10 ms; that no frame ever
  passes 1 ms could not be shown tonight.
  Once, as the journey loads: 16-18 ms to read the level crossings' places, three buses and
  twelve players made.
- **Mixer**: at most twelve voices, usually three to seven (two crowd beds, a call or two, a
  bird); three buses, one low-pass. Nothing plays where nothing is near.
- **Memory**: the bank is about 5 MB (QOA), read once by the loader's threads.
- **Disk**: 24 MB of WAV (the brief's limit was 25).

## Not verified

- **By ear, anything.** In particular the spoken calls: whether a call sounds like a vendor's
  sing-song or like someone reading, and whether every word is said right. The only checks
  were each take's length against its text, how much of it is voiced and its level range.
- The synthesised animals and people (crow, dog, cock, cow, goat, baby, snore, cough) were
  built to spectral descriptions; they may sound synthetic. The loudspeaker melody and the
  festival drums may not read as what they are meant to be, and a synthetic baby may grate:
  those three are not played unless `TRAIN_GAME_LIFE_SOUND_EXTRAS=1`. Listen to
  `assets/sounds/life/loudspeaker-melody.wav`, `melam.wav` and `baby-0.wav` before switching
  them on for good (`extras` in `life_sound.gd`).
- Loop seams: not heard. By numbers, the step across each of the fourteen loops' wrap is
  within the file's own sample-to-sample steps (the largest, the platform's talk, 1.1 times
  its 99th-percentile step) and nothing sharper than the file itself sits at the seam.
- The audio thread on a real sound device: every recording here was Movie Maker or the Dummy
  driver. Twelve QOA voices are a small load beside the train's own, but no underrun count
  was taken.
- The balance against the train at speed in the real game on speakers.

## To adjust by ear

`KIND` in `game/life_sound.gd` (each kind's level, the distance at which it is that loud, how
far it carries), `TALK_DB`, `TALK_AC_DB`, `FAN_DB`, `DUCK_DB`; the shares in `cell_sound()`
and the hours in `cell_plays()`; the intervals in `_events()` (each `_chance(key, low, high)`
is seconds between two of a kind); a vendor's pause between calls in `_walk()`.


## What to listen to (the user is the only ear)

**Fastest: the bank by itself.** `tools/life-sound/audition.py` strings every sound together
by kind into nine WAVs (nine minutes in all) in `.local/life/soundlife/audition/`, each with
a text file saying which sound plays when: `1-vendors-malayalam.wav` (53 takes),
`2-vendors-tamil.wav`, `3-shouts-children-neighbours.wav`, `4-crowd-and-coach-talk.wav`,
`5-birds-and-animals.wav` (29), `6-road-and-crossing.wav`, `7-platform-things.wav`,
`8-in-the-coach.wav`, `9-village.wav`. A take or a sound that is wrong can be named from the
text file and left out (delete its WAV and its entry is skipped) or made again.

In the game, from the project folder (`docs/dev-launcher.md`):

1. `tools/dev-launch.ps1 -Service K1 -Time 07:13 -View "platform:Ernakulam Junction:1"`: on
   foot on platform 1. The crowd; the tea man and the snack man you can see calling (walk up
   to one: the call is where he is); crows, sparrows, glasses, a trolley and "vazhi, vazhi!",
   horns from the forecourt. At 07:14 the announcement for K1: everything drops under it.
   K1 leaves at 07:15: the guard's whistle from the rear of the train.
2. `tools/dev-launch.ps1 -Service K1 -Time 07:14 -View passenger:middle`: in K1's
   non-AC coach. Fans, talk, a cough, a phone and its answer, the vendors outside the window, a tea
   vendor through the aisle. About a minute and a half after the start the first level
   crossing: its bell rising, then falling as you pass, horns behind.
3. The same with `-View headout`: the crossing plain; children shouting, a dog, a cow.
4. `tools/dev-launch.ps1 -Service V011 -Time 07:00 -View passenger:middle`: a Vande
   Bharat's chair car (V011 runs 06:00-08:18 in this day). Quiet talk, no fans, almost
   nothing from outside.
5. `tools/dev-launch.ps1 -Time 23:30 -View "platform:Ernakulam Junction:1"`: the station at
   night. Low voices, the tube lights' hum under a lamp, crickets (dry weather), a far dog.
   In a sleeper of a night express (pick one running after 23:00 in the service browser,
   Alt+2): fans and someone snoring.
6. The mixer, Overall: Platform life, Lineside life, Fellow passengers. Mute each in turn.
7. If the vendors' calls sound wrong (read rather than called, a garbled word): say which
   (the files are `assets/sounds/life/call-*.wav`, two takes of each call for each of three
   voices) and they can be spoken again with other seeds or descriptions
   (`tools/life-sound/render_calls.py`).

## Tools and checks

- `tests/test_life_sound.gd` (19): the bank on disk (present, levelled, under 25 MB, loops,
  vendors in both languages); twelve players; the off switch; silence with nothing around;
  vendors walk past a standing train calling (the call comes within 8 m and goes beyond 18 m);
  the platform's own sellers do the calling where they exist, tea man tea, snack man snacks,
  each call where its man is; what is sold goes by the hour; Tamil stations call in Tamil; the platform at night; the guard's
  whistle for a hauled train only; a closed crossing rings, its pitch rises coming up and
  falls past it, traffic hoots, a burst on opening, the bell stops, and no burst when another
  crossing becomes the nearest; small birds sing at first light, a little by day, not at night and not from a train at speed; the bell takes a player from a lesser loop; the lineside's
  cells (fixed by place, by hour, rain and speed; "now and then" at 90 km/h); the shell;
  inside a coach by day, AC, night, and that what is in the coach rides with it; ducking under
  an announcement; never more than twelve voices and the cost with everything due at once; the
  mixer's three levels, saved, and a muted group starts nothing.
- `tools/capture_life_sounds.gd`: the life sounds alone, headless, fourteen scenes.
- `tools/record_life_sound.gd`: the real game through the development launcher in Movie
  Maker lockstep: the master, the train's buses summed, the announcements and the life buses
  to WAVs, and a timeline of what started.
- `tools/life-sound/audition.py`: the bank strung together by kind, to listen to.
- `tools/life-sound/levels.py <file.wav>`: A-weighted levels of a recording and its buses,
  what started when. `tools/life-sound/inspect_life.py`: spectrogram sheets with pitch,
  centroid and band shares.
