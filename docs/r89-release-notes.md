# R89 release notes (2 December 2026)

**This is the build to play.** R88 with coach doors that open and close, closed and marked
rear ends, a new sound for the track matched to a real recording, and a pared-down mix of
seven sounds, each with its own control. The operating day,
the dispatcher and the track layout are R88's: **saves from R73 to R88 load and carry
on.** R88 is kept beside it.

## Coach doors and the last vehicle

- **Side doors move.** ICF and LHB coaches swing their own door leaves into the
  vestibule; Vande Bharat plug doors step out and slide along the body; the Amrit Bharat,
  Tejas, Humsafar, Garib Rath, Antyodaya, pantry and double-decker coaches swing theirs in;
  MEMU, DEMU and EMU doors part into the wall. They start and stop gently. Before, a hole
  grew in the middle of the door and a flat panel swung outwards.
- **The rear of a train is closed and marked**, as on Indian Railways: the last coach's
  gangway is shut, with a tall yellow X on the end and a small red LV board by the right
  buffer. A gangway behind the engine is shut with a steel door. Vande Bharat and the
  unit trains end in cabs and carry neither.

## The sound of the track

- **From the platform or beside the line:** matched, band by band, to a phone recording of
  a WAP-4 and ICF coaches passing a rail joint at 90 km/h, 2 m away. The clacks are brighter
  and crack like the recording's, then die away fast instead of trailing a faint hiss; the
  rolling sound has the right hiss on top; the locomotive's clacks are heavier and darker
  than the coaches' and run together into one thud per bogie, as in the recording. The
  rhythm is unchanged: 3-3 for the loco, then da-dum . da-dum for each coach.
- **Aboard:** the clacks keep that character, heard through the coach. Non-AC coaches
  (general, sleeper and second sitting, ICF, LHB and Amrit Bharat; Antyodaya; the unit
  trains) ride with their windows open, so the wheels come in plainly anywhere in the
  saloon, not only at a window seat; a sealed AC coach is now clearly quieter and duller
  than a sleeper (it was the same).

## Seven sounds, nothing else

The game now makes only these, and the sound mixer (Esc → Sound, or Home → Settings →
Sound mixer) lists them on one page, each with its own level and mute:

| Sound | What it is |
|---|---|
| Traction | the locomotive's or motor coach's motors, with their cooling fans |
| Rolling roar | wheels on the rails |
| Clacks | each axle over a rail joint or through points |
| Curve screech | wheels and flanges on curves |
| Wind | the air around your own train, and the draught in an open gangway |
| Brake hiss | the brakes released, coach by coach, before a train moves off |
| Horn | yours and other trains' |

**Removed:** the random metallic "rattles" that rang like a plucked string; the coupler
slack clanks when braking and starting; the brake-application air and the brake-block
grind at walking pace; the joint thumps through the floor; the coach ventilation hum;
footsteps, door and "clearance" cues; the air blast and rail singing of passing trains;
the locomotive's air compressor. Mixer levels you set before for these are ignored; your
levels for the seven sounds are kept.

## Measured

In `docs/builds.md`.

## What to test

1. **A station platform as an express passes without stopping**, and walk along the
   platform: clear clacks, loco triplets then coach pairs, no hiss trailing them.
2. **Ride in a sleeper or general coach**, in the aisle and at a window, then in an AC
   3-tier: the open coach loud and clear, the AC coach muffled.
3. **Doors at a stop** on an ICF, an LHB, a Vande Bharat and a MEMU, from the platform
   and from inside.
4. **The rear of a departing ICF or LHB train**: closed end, yellow X, red LV board.
5. **Load an old save** from R87 or R88.
6. The R88 list still applies (autosave stutter, Thiruvananthapuram North in the evening).
