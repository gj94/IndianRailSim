# Station announcements

9 December 2026, the user: "we need a train announcement service in stations".

At the station you are at (on the platform, or aboard a train standing or passing within
about 420 m of its platform speakers) the public address announces, once each:

| When | Says |
|---|---|
| A train on its way in is about 2½ minutes out | "... is arriving shortly on platform number N" |
| A train arrived that nobody heard announced (you walked in, or loaded a save) | "... has arrived on platform number N" |
| A train at the platform is about a minute from leaving | "... is ready to leave from platform number N" |
| A train 10 minutes or more late is within 15 minutes of its booked time | "... is running late by about N minutes. The inconvenience caused is deeply regretted." |

Each begins with a chime and "May I have your attention please. Train number K, 1, the
Express, from A to B ...". The platform is the one the boards show (the real one once the
train stands there). At most three announcements wait; older ones are dropped. Nothing is
said while paused or fast-forwarding, and what came due meanwhile is not saved up.

It comes from the three speakers nearest you (they hang where the information screens
do), through a loudspeaker-and-shed sound (the `StationPA` bus: 420 Hz - 3.6 kHz, a little
overdrive, a short reverb). Inside a cab or coach it is 13 dB quieter and duller. The mixer
has **Station announcements** (level and mute) under Overall.

## Parts

- `game/station_announcements.gd`: what is due (from `game/station_board.gd` rows, so the
  boards and the voice agree) and which clips say it. Pure, no scene tree, nothing in
  `sim/`.
- `game/station_announcer.gd`: the node in the journey that queues and plays them.
  `TRAIN_GAME_ANNOUNCE_LOG=1` prints an `ANNOUNCE` line for each one started.
- `assets/sounds/announcements/`: the clip bank and `bank.json` (languages, sentence
  templates, the clip of each service name).
- `tools/announcements/build_bank.py`: writes the script from the shipped day's service
  names, speaks it, trims and levels the clips (mono 32 kHz Vorbis) and writes `bank.json`.
  Then `--import`.
- Tests: `tests/test_station_announcements.gd`.

## The voice

Since 11 December 2026 the bank is spoken by **AI4Bharat Indic Parler-TTS** (Apache-2.0), in
the women's voices the user chose: **Anjali** (Malayalam), **Divya** (Hindi), **Mary** (Indian
English) and **Jaya** (Tamil). 2,881 clips, 90 MB. Kerala's stations say Malayalam, Hindi,
English; stations whose own name board is in Tamil (eleven: Coimbatore, Podanur, Ettimadai,
Madukkarai, Nagercoil and the stations beyond Parassala) say Tamil, Hindi, English.

A sentence is four whole phrases, so the voice keeps its melody: the attention call, the
train's number (`id_<ID>`, one clip for each of the day's services), the service's name
and a tail that carries the platform (arriving, arrived, departing x 12) or
the lateness (12 steps). What each says is in `tools/announcements/texts.py`.

**When the day's services change** only what is missing is spoken:

```
py -3 tools/announcements/build_bank.py --need [--pack=art/timetables/kerala-whole-map.json]   # what the day needs that the bank has not
py -3 tools/announcements/build_bank.py --jobs --new           # the script of the missing clips only
C:\TrainGameTTS\venv\Scripts\python.exe tools/announcements/render_indic.py
py -3 tools/announcements/build_bank.py --suspects [--drop]
py -3 tools/announcements/build_bank.py --finish --new         # add them, bank.json and texts.json
```

`--pack=` asks for a day before it is installed. A service's name keeps its clip's number for good
(a new name gets one never used), `texts.json` keeps what each recording says, and `--need` also names
the words no list has a Malayalam, Tamil or Hindi form for: put them into `texts.py` first.
A number or a name without a clip is left out of the sentence ("May I have your attention please.
Train number L, 2, 3, 2 ... is arriving shortly on platform number 1"), so a day can be tried before
its clips are spoken. `tools/test_announcement_bank.py` tests the numbering.

To make all of it again (another voice):

```
py -3 tools/announcements/build_bank.py --jobs
C:\TrainGameTTS\venv\Scripts\python.exe tools/announcements/render_indic.py     # GPU; resumable
py -3 tools/announcements/build_bank.py --suspects [--drop]    # clips whose length does not fit their text
py -3 tools/announcements/build_bank.py --finish               # trim, level, encode, bank.json
```

then Godot `--import`. `C:\TrainGameTTS` holds the Python environment (PyTorch with CUDA,
`parler-tts`); the model is gated on Hugging Face and needs a login that accepted its
terms. 2,880 clips took about 70 minutes on the RTX 4090; three came out too short and were
spoken again with another seed. Nobody but the user can judge the pronunciation: the only
automatic check is each clip's length against its text. `.local/announcements/render-when-idle.sh`
renders in chunks only while the game is not running.

`--voice=sapi` still builds an English-only bank with Windows' own voice (no GPU). The
public repository's build script (`.local/build-public-update.sh`) still leaves the clips
out; with an Apache-2.0 voice they may go in once the user has heard and approved them.

## The Madurai and Pollachi lines

Their stations are announced in Tamil, Hindi and English like the other Tamil stations. The
Tamil and Hindi forms of 49 station names are in `game/station_board_names.gd`: transliterated
for this project, not checked by a reader of either script; so are the 55 places and train names
the whole-map day adds to `texts.py` (26 December 2026). They want a native ear. A station where no
train of the day calls says "No trains call at this station today" on its boards and card.

## Limits

- Train numbers are the game's service ids (K1, S013), said as a letter and digits.
- A service that is not in the bank (a user timetable) is announced without its number and name: attention, then the platform.
- Through trains that do not stop are not announced.
- Three joins a sentence: the voice's pitch may step between the phrases.
