# Looped sounds

`game/sound_loop.gd` `over()` is the one place a WAV is made to loop. `tests/test_sound_loops.gd`
plays every looped sound through the engine's mixer and fails if one loops short, steps at its
join, or is looped anywhere else in `game/`.

## The fault (until 22 December 2026)

The loop's end was `data.size() / 2`, right for 16-bit PCM only. The journey and weather banks are
imported as QOA (`compress/mode=2`, about 3.2 bits a sample), so the 4 journey loops and the 19
weather loops played their first fifth over and over. The brake squeals, the rolling bed and the
curve squeals are PCM and played whole; the fourteen life loops had their right length. Those, too,
ended one frame past the sound (next section).

## What the engine does (Godot 4.7.2, measured)

- Loop points are frames, for mono and stereo and every format. Any frame will do in QOA: it has
  no block limit (tried at a block's edge, inside a block and in the last, part-filled block).
- It plays `loop_end` itself and then goes on from the frame after `loop_begin`. So the loop is
  `loop_end - loop_begin` frames long and the end frame stands for the first.
- A `loop_end` equal to the length plays one frame from past the sound: silence in PCM, rubbish in QOA.

So `over()` gives PCM its first frame again at the end (in memory; an exact join), and ends a QOA
sound on its last frame (one frame short: 1/48,000 s). `fan-wap`, `fan-vb`, `rush` and `wake` end
2,400 frames early (`audio_layers.gd OVERLAP`): `journey-sounds.mjs` blended their last 50 ms into
their start, so the start joins that point, not the end of the file.

## The joins

The 45 looped files `over()` serves were measured on the audio as the engine decodes it (the three
traction tones made in code only by the test): the step at the join, the sharpest
thing within 2 ms of it over 2 kHz, and the level 10, 50 and 250 ms each side. None needed a
crossfade and no file was changed.

- Step: at most 1.4 times the biggest step within 0.1 s (the wiper motor, the platform's talk); before, 22 times
  for the wind's roar and 3.4 for the coach roof.
- Over 2 kHz, every join is under or at the 99th percentile of the same sound's own moments.
- Level: no fade in or out is baked in. Sparse sounds differ each side of the join because a drop
  or a frog's call falls there. The fans, rush and wake dip up to 2 dB for about 50 ms at the start (the
  blend); the old loop had it every 1.2 s, now it comes every 6 s.
- QOA is rougher in its first few samples. In the wind's roar, the smoothest bed, that is a peak
  28 dB under the sound; in the hissing ones it lies within their own noise.

## What changed to the ear

Nobody has listened to it since. Level: the loop's mean, old to new. Range: quietest and
loudest quarter-second of the loop (dBFS, before the game's own levels).

| Sound | Repeats every, s | Mean, dB | Range before | Range now |
|---|---|---|---|---|
| wind-roar | 1.1 -> 5.5 | **+3.2** | -25..-22 | -25..-17 |
| wind-rustle | 1.1 -> 5.5 | -1.2 | -21..-19 | -26..-16 |
| cab-glass-dense (spatter) | 1.1 -> 5.5 | +1.4 | -37..-35 | -38..-30 |
| night-chorus | 2.2 -> 10.9 | -1.3 | -33..-16 | -38..-16 |
| cab-roof | 1.1 -> 5.5 | -0.8 | -23..-20 | -26..-20 |
| cab-glass | 1.1 -> 5.5 | -0.7 | -36..-33 | -38..-30 |
| rain-hiss | 2.2 -> 10.9 | +0.7 | -22..-20 | -22..-19 |
| coach-roof | 1.1 -> 5.5 | -0.6 | -23..-19 | -24..-17 |
| rain-drops | 2.2 -> 10.9 | -0.3 | -30..-25 | -42..-24 |
| rain-puddles | 1.1 -> 5.5 | -0.3 | -31..-26 | -38..-23 |
| rain-drips | 1.1 -> 5.5 | -0.4 | -62..-27 | -63..-22 |
| eave-drips | 1.1 -> 5.5 | +0.1 | -32..-24 | -61..-22 |
| canopy-drops | 1.1 -> 5.5 | +0.3 | -41..-24 | -41..-20 |
| canopy-drum | 2.2 -> 10.9 | +0.3 | -21..-19 | -22..-18 |
| canopy-runoff | 1.1 -> 5.5 | -0.3 | -21..-19 | -23..-17 |
| wheel-hiss | 0.55 -> 2.7 | -0.4 | -20..-19 | -21..-19 |
| spray-wash | 1.1 -> 5.5 | -0.1 | -21..-19 | -21..-19 |
| wiper-motor | 0.28 -> 1.4 | -0.1 | -20 | -20 |
| wiper-swish | 0.55 -> 2.7 | -0.1 | -20 | -21..-20 |
| fan-wap, fan-vb | 1.2 -> 5.95 | 0 | -32..-31, -29 | -33..-31, -29 |
| rush, wake | 1.2 -> 5.95 | 0 | -23, -32..-31 | -23, -34..-30 |

## The curve squeals

`game/platform_audio.gd shared_squeal_waves()` goes through `over()` as well since 22 December 2026 (it
set its own points before and played one frame of silence every 5.5 s). The squeal itself is as it
was: `test_the_curve_squeals_loop_whole` plays each of the eight files twice through the engine and
compares every frame, first pass with the file and second pass with the first.

## The wind breathed (found and cured 24 December 2026)

The wind's two beds swell by 8 and 9 dB inside their 5.5 s. When a fifth of them looped that was a
flutter; whole, it became a breath in and out every 5.5 s, exactly alike each time (the level's
correlation with itself 5.5 s later: 1.00). Each is now two voices at different pitches, 3 dB down
each (`roar2`, `rustle2`): the same mean level (-32.3 dB(A) in a stormy gust, before and after), the
swell's standard deviation 2.2 -> 1.5 dB, and it does not repeat. The other uneven beds (drops,
drips, the frogs) are single drops and calls and already wander in pitch.

## The audit of 24 December 2026

By measurement; nobody has listened. The mean levels of every place and rain in
`docs/weather-sounds.md` came out within 0.5 dB of the figures from before the repair in heavy rain and
storms, and up to 1.5 dB lower in light and medium rain in a cab and at a coach window (sparse drops).
No recording peaked above -3.8 dBFS (thunder at 400 m), and every looped sound joins without a step
(the tests). No level was changed.
