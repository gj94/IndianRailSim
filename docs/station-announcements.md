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

## The voice (placeholder)

The bank today is **English only, spoken by Windows' own voice** (Microsoft Zira, through
`System.Speech`): 257 clips, 6 MB. It is there so the system can be heard and judged, and is
meant to be replaced. Real Kerala stations announce in Malayalam, Hindi and English; the
game plays every language the bank holds, in the order Malayalam, Hindi, English, so adding
them is a matter of a voice backend and two text tables in `build_bank.py` (`LANGUAGES`,
`TEMPLATES`, `BACKENDS`), not of game code. Candidates looked at on 9 December 2026 (all
run on this PC's GPU; none downloaded yet):

| Model | Licence | Malayalam / Hindi / Indian English | Notes |
|---|---|---|---|
| AI4Bharat Indic Parler-TTS | Apache-2.0 | yes / yes / yes, named speakers | about 3.6 GB; gated: needs a Hugging Face login that accepted its terms |
| Maya 2 Native | Apache-2.0 | yes / yes / yes | about 5 GB, 9 GB VRAM; documented for Linux only |
| svara-TTS v1 | Apache-2.0 | yes / yes / yes | about 12 GB; inference code not published yet |
| Piper (`ml_IN` meera, arjun) | MIT repo, dataset terms unverified | Malayalam only | small, CPU, plainer |

Clips made by the Windows voice are for personal use, so they are **left out of the public
repository** (`.local/build-public-update.sh`); without a bank the announcer says nothing. To
make them on a Windows PC: `py -3 tools/announcements/build_bank.py` (needs the Python package
`imageio_ffmpeg`), then Godot `--import`.

## Limits

- Train numbers are the game's service ids (K1, S013), spelled out.
- A service whose name is not in the bank (a user timetable) is announced without its name.
- Through trains that do not stop are not announced.
- Tamil Nadu stations use the same languages as Kerala's.
