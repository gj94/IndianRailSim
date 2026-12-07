# The overnight sounds against real recordings (7 December 2026, other PC)

The main PC's new sound files of R113 and R114 (brake squeal, buffer knocks, rain, rain on glass
and roofs, wipers, thunder, the night chorus; all synthesised) compared with real recordings,
by measurement and by spectrogram. The files compared are the raw bank in `assets/sounds/`, not
the game's mix: in play they are levelled, filtered by the listening space and triggered by
events, so a difference here is a question to check in the game, not a verdict on what is heard.

**Recordings used** (analysis only; none is in the repository; on the other PC under
`C:\w\shared\audio-ref`): Wikimedia Commons, full files: *Frog croaking after rain, Kerala*;
*Night Chorus of Frogs and Toads in Niger Delta*; *Heavy Rain in Summer*; *Heavy rain in
Glenshaw, PA* (band-limited to about 4 kHz: its spectrum is not used for brightness); *Rain on a
veranda*; *Dion-Bouton, regen op het linnen autodak* (rain on a canvas car roof); *Very close
thunder cracks*; *Thunder Small Rumble-Car-Large Crack-Rain*; *GO Train arrives at Guildwood GO
Station*. Freesound previews (128 kbit/s MP3, so nothing above about 16 kHz): train stops and
squeal 51229, 181868, 23641, 61009, 596501, *train station Rajasthan* 94012, *Kerala train*
31950, Indian diesel train starting 403888; couplings 198605, 750751; rain heard in a car 339489,
833923, 658646; wipers 327389, 668988, 818302, 635928, 171371.

**Limits**: few recordings per sound, from many places and microphones; car interiors carry
engine and road rumble (compared above 300 Hz only); small microphones under-record the lowest
octaves (thunder); the squeal recordings mix brake squeal with flange squeal on curves.

Tools: `tools/audio-reference/compare.py` and `compare2.py` (numpy, scipy, Pillow;
`compare.py <assets/sounds> <decoded recordings, mono 48 kHz WAV> <out>`). Numbers:
`report.txt`, `report2.txt`. Pictures: the numbered PNGs here (game on top, recordings below).

## Findings

| Sound | Verdict | What the measurements say |
|---|---|---|
| Brake squeal (tread, disc) | **close, one gap** | Game tones 2.45, 3.15, 4.15, 5.95 kHz (disc 7.35) are all inside the range the recordings show (1.0-7.8 kHz). But the commonest main tone in the recordings is **1.2-1.9 kHz** (6 of 8, including both Indian ones: Kerala train 1.55 kHz, Rajasthan 1.65 kHz), and the bank has no tread tone there (tread-0 has 1.55 kHz only as a weak mode). The files are tonal in 100 % of frames and 27-29 dB over their neighbourhood; real squeal comes and goes (tonal in a part of the stop) at 20-27 dB, and shows one to three lines, where tread-0 shows a comb of harmonics up the whole band (the soft clip). Check in the game that the bursts and gaps come from the runtime. |
| Buffer knocks (`clank-buffer-*`) | **the ring fix holds** | The strongest line 100-300 ms after the hit is 26-40 dB under the hit (the removed BBC clanks: 3-8 dB). Knocks decay 20 dB in 14-68 ms; the coupling recordings' hits take 84-136 ms and their body sits lower (a hard freight slam: 330 Hz centroid; game dull 750-1,280 Hz, sharp 1.3-3.8 kHz). The recordings are heavier stock hitting harder than passenger slack, so this is a weak hint at most: perhaps a little more body and length for ICF. |
| Rain outdoors (`rain-hiss`, drops, puddles, canopy) | **plausible** | `rain-hiss` is brighter (centroid 3.75 kHz) than the full-band recordings (veranda 1.5 kHz, summer rain 1.1 kHz), but in play it is mixed with the drop layers (1.6-1.7 kHz). `canopy-drum` has a sheet's resonant lines under 3 kHz, as the veranda recording does. Nothing to change without listening in the game. |
| Rain on the cab glass (`cab-glass`) | **drops stand out too much** | 19 impacts a second at a median **34 dB over the bed**; real rain on a windscreen 1.5-6 a second at 9-10 dB, on a canvas car roof 16 a second at 11 dB. Every drop also carries the same set of partials (horizontal stripes in each drop's bar; the two channels are 0.91 correlated at no lag, so it is not a downmix comb). `cab-glass-dense` is nearer (29 a second at 13 dB). Suggest a lower drop-to-bed ratio (about 10-15 dB), more small drops, and some variation of each drop's resonance. |
| Rain on roofs (`cab-roof`, `coach-roof`) | **much duller than any recording** | Centroid about 600 Hz above 300 Hz, nothing above 4 kHz (-48 to -51 dB), under one audible impact a second: a rumble. Rain heard in cars has audible drop ticks (centroid 0.75-3.7 kHz, 4-12 kHz only 5-18 dB down). A coach under its ceiling panels may be dull, but a locomotive cab's steel roof is close overhead: suggest audible ticks in `cab-roof` at least, and more 1-4 kHz. |
| Wipers | **good match** | Swish centroid 3.5 kHz (a recording: 3.45 kHz); motor 640 Hz (recordings 630-870 Hz); the stroke cycles measured in the recordings (0.85-1.55 s) match the game's 0.92 s fast and 1.5 s slow. |
| Thunder | **much more bass than the recordings** | Game centroid 59-165 Hz with nearly all energy under 100 Hz; the recordings 263-550 Hz, 50-100 Hz share 7-11 dB down. Microphones under-record the lowest octave, so the truth is between, but the crack and upper roll (200 Hz-2 kHz) look weak in the bank. Rise times (near 0.06-0.28 s) and decays (1.6-3.5 s to -30 dB) are in the recordings' range. Check on laptop speakers and headphones: much of the bank may be inaudible there. |
| Night chorus (frogs, crickets) | **different balance from the Kerala recording** | The game's strongest component is at **3.0 kHz** (the rasping layer), with more energy under 200 Hz than either recording (-10.5 dB against -32 to -34 dB). The Kerala recording, frogs after rain, is a croak at about **0.72 kHz** with its harmonics, nearly all energy 200-1,600 Hz, calls about 1.7 a second (game 1.2); the Niger Delta chorus centres on 1.1 kHz with more upper energy. One recording of one place, but it suggests a stronger croak layer around 0.6-0.8 kHz, less of the 3 kHz rasp, and a cleaner low end. |

## After the fixes (7 December 2026, 12:00-13:30, other PC)

The user asked for the gaps above to be mended and the comparison run again. Only the sound
bank changed (the generators `tools/audio-source/weather_bank.mjs` and
`brake_squeal_bank.mjs`, and the files they write); no game code. Numbers: `after/report.txt`,
`after/report2.txt`; pictures of the changed sounds in `after/`.

| Sound | What changed | Before | After | Recordings |
|---|---|---|---|---|
| Brake squeal | `tread-1` now rings at 1.62 kHz (2.38 and 0.99 kHz under it; it was 3.18 kHz); the soft clip is gentler on all four (drive 1.0-1.2, was 1.3-1.8) | main tones 2.45, 3.15, 4.15, 5.95 kHz; 26-29 dB over the neighbours | 2.45, **1.65**, 4.15, 5.95 kHz; 26-29 dB | commonest 1.2-1.9 kHz; 20-27 dB |
| `cab-glass` | smaller drops (amplitude 0.04-0.2), sixteen patches of glass with six modes each (was four), so the drops no longer all ring alike, a 0.6-7 kHz wash under them | 19 impacts/s at **34 dB** over the bed; centroid 2.67 kHz; channels 0.91 correlated | 35/s at **15 dB**; 1.95 kHz; 0.77 | windscreen 3.7/s at 9 dB, canvas roof 16/s at 11 dB; 0.75-2.1 kHz |
| `cab-roof` | four or five larger drops a second tick through (1.2-4.2 kHz), the panel modes up to 2.6 kHz, the muffling filter opened (5.2 kHz) | centroid 572 Hz; 4-12 kHz -48 dB; 0.9 ticks/s | 785 Hz; -30 dB; **4.6/s at 11.5 dB** | rain heard in cars 1.5-6/s at 9-10 dB; 0.75-3.7 kHz; -5 to -18 dB |
| `coach-roof` | the same, softer and fewer (under its false ceiling) | 615 Hz; -51 dB; 0.7/s | 690 Hz; -35 dB; 3.5/s at 10 dB | as above |
| Thunder, near | shorter N-waves, more of the low channel's crackle, less muffled echo tails | centroid 84-165 Hz; 50-100 Hz share -0.8 to -2.1 dB | **164-297 Hz**; -2.1 to -4.3 dB | 263-550 Hz; -7 to -11 dB |
| Thunder, far | shorter N-waves, less muffled tails | 59-72 Hz | 67-84 Hz | (recordings are near strikes) |
| Night chorus | a croaking frog at 0.6-0.8 kHz (one near, calling through most of the 10.9 s loop at 1.5-2 a second; three farther in short bouts); the 3 kHz rasp much quieter; two high-passes at 240 Hz | main carrier **2.99 kHz**; 1.2 calls/s; 50-250 Hz -10.5 dB | **0.68 kHz**; **1.7 calls/s**; -23.6 dB (under 160 Hz now cleaner than the recording; what is left is the bullfrogs' own 200-250 Hz) | Kerala: 0.72 kHz, 1.7/s, -33.6 dB |

**Levels.** The beds keep -20 dBFS RMS (the sparse ones peak-limited lower), so the game's
layer gains are unchanged. Each thunder file is now levelled to the A-weighted level it had
before (new `aDb` option in the generator, within 0.3 dB), so `thunder_voice`'s level law, fitted
to A-weighted levels, still holds and only the timbre changed; the near files' peaks are now
-2.3 to -5.9 dBFS (were -1). A-weighted, the roofs and glass moved under 1 dB (cab roof -29.1, was
-28.2; coach roof -28.6, was -28.9; glass -34.2, was -33.9) and the chorus 0.6 dB (-22.8, was -23.4).
`near_m` of every thunder file is unchanged (381, 541, 678, 820, 1043 m).

**Left as it was.** Rain outdoors and the buffer knocks (no clear case). The squeal's bursts and
gaps come from the runtime (`stopping_audio.gd`), not the files: still to be heard in the game.
Thunder stays darker than the recordings (small microphones under-record the lowest octave, so
the truth is between); the windscreen has more impacts a second than the one windscreen recording
(fewer than the canvas roof's at a similar height over the bed); the chorus's croaks carry more
of their harmonics than the Kerala frog's. All are for the ear in the game.

**Tests.** The full suite with the bank re-imported: every sound test passes (`test_weather_audio`,
`test_train_detail_sound`, `test_stopping_audio`, `test_sound_sameness` and the rest).

The sounds are the main PC's work: these files want a listen in the game (cab and coach in heavy
rain, a near and a far strike, a wet night by the paddies, an ICF stop) before they are kept.
`tools/audio-reference/chorus_check.py` measures the chorus alone against the Kerala recording.
