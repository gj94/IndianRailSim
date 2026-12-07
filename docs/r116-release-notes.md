# R116: sounds checked against real recordings (7 December 2026)

The railway, the timetable and the day are R115's (Kerala Round the Clock 448; the day's seal is
unchanged). Saves from R115 load.

## Sounds mended against real recordings (`audio-check/README.md` in the source)
The weather and brake sounds were measured against real recordings (for analysis only: none is in
the game) and the gaps mended in the sounds themselves. The mixer levels are unchanged.
- **Brake squeal:** an ICF's tread brakes now also ring at about 1.6 kHz, the tone heard most in the
  recordings, and clip more gently.
- **Rain on the windscreen:** drops sit closer to the hiss of the water film instead of standing out
  as loud ticks, and no longer ring alike.
- **Rain on cab and coach roofs:** a patter you can hear drop by drop (several a second), brighter;
  it was a dull rumble.
- **Thunder:** near and far strikes brighter, less of a sub-bass boom; as loud as before.
- **Wet nights:** a croaking frog chorus by the paddies, calling in bouts as in a Kerala recording;
  the high rasp much quieter.

**Wants a listen:** the cab and a coach in heavy rain, a near and a far strike (Stormy), a wet night
by the paddies, an ICF train stopping.

## Benchmark
- The benchmark from Home now rides **V008, the Vande Bharat into Ernakulam Junction at 16:05**:
  4.1 km out, in without a stop, at its platform in about four minutes, with three trains standing
  there. R115's M108 was held 1.2 km out and found the station nearly empty.

## For timetable makers (from source only)
- **Timetable builder:** a separate small app for making timetables of your own
  (`tools\tt-builder.cmd`, from the project folder; not part of this package). It checks running
  times against the trains' own physics, dwells, platform clashes, single-line meets and headways,
  can simulate the services, and exports a service file the game imports (F5 service designer,
  Import, Play selected service). Guide: `tt-builder.md` in the source.
- The game lists days prepared with the builder only when started with
  `TRAIN_GAME_USER_TIMETABLES=1`; otherwise nothing changes.
