# The sound mixer's screen (9 December 2026)

The user, 8 December 2026: "Can we improve the sound mix presentation in menu. A more intuitive
way for controller users to tweak them rather than so many button press." And of the design,
9 December: "allow the user to keep running the train under AI while mixing so they can get a
live idea. Only take up a small portion of the screen in the live preview option".

## What it replaced
One list of 30 rows (Back, master, 28 sounds) and a page a sound with Quieter, Louder, Mute and
Restore buttons, 2 dB a press. Frogs & crickets to -6 dB was 35 presses, and in a journey the
railway was paused and silent while it was done.

## The screen
`game/sound_mix_panel.gd`: one Control that draws itself and keeps its own selection (no child
controls, so focus cannot stray). `game/audio_menu.gd` says what is in each group and changes the
levels. Colours, faces, boxes, key caps and chips are `game/menu_theme.gd`'s.

- **Four groups as tabs** (`GROUPS`): Overall (master, the four listening presets, headphone
  cues, reduced dynamic range, your train's automatic horn), Train (traction, horn, brake hiss,
  brake squeal, buffer clank, wind), Track (rolling roar, clacks, curve screech, flange squeal
  at points, points clatter, wheel flats, bridges & crossings (`docs/structure-sounds.md`); in a journey also this train's track boost and second
  axle balance), Weather (rain, rain on roofs & glass, thunder, wind gusts, wipers, wet wheels &
  spray, frogs & crickets).
- **A row a sound**: its name, its level as a bar from -40 dB to +6 dB with a tick at 0 dB (the
  standard level), the figure, MUTED in gold when muted. The chosen row's description is below
  the list; the buttons are along the foot.
- **Layers** (`LAYERS_OF`): Rain and Rain on roofs & glass open to show their layers indented
  under them; closed at first.
- **The first row of a group moves all of it together** by shifting each saved level, so
  nothing new is saved and old mixes load as they are.

| | Controller | Keyboard | Mouse |
|---|---|---|---|
| Row | D-pad / left stick up, down | Up, Down | click, wheel |
| Level, 1 dB; held, it runs | left, right | Left, Right | drag the bar |
| Mute | X | M | click the hint |
| Standard level (0 dB, unmuted) | Y | R | click the hint |
| Layers, a switch, a preset | A | Enter | click the row |
| Group | LB, RB | Page Up / Down, Q / E | click the tab |
| Live preview / full mixer (journey) | View | L | click the hint |
| Back | B | Esc | click the hint |

A held level waits 0.35 s, then repeats from 0.13 s down to 0.03 s (`repeat_interval`): about
three seconds from the standard level to silence. A change is heard at once and written half a
second after the last one, and when the screen is left.

## In a journey: full, or live
The mixer opens as it was last used in the session (`live_wanted`).
- **Full**: the railway paused behind the usual shade, the mixer in the middle.
- **Live preview** (View / L): the journey runs on with the AI driving, the shade is gone and
  the mixer is 440 x 404 in the bottom right corner (12 % of a 1600 x 900 screen), so every
  change is heard as it is made. If you were driving, the train is handed to the AI; leaving the
  mixer from the live preview returns to the running journey with a notice that the AI is
  driving (A, or hold X on a controller, takes over). The arrow keys do not move the handle
  while the mixer is open.

`hud.modal` is `"sound_mix"`; the controller sends its buttons and the held direction to the
panel (`controller_input.gd`), Esc and B go back through `audio_menu.gd back()`.

## At Home
Settings & controls, Sound mixer: the same panel in the settings page (`home_preferences.gd`),
with no sound to hear. `launch.gd` gives it the buttons and the held stick or D-pad.

## Saved mixes
`user://audio.cfg` is unchanged: a level and a mute a sound. Tests: `tests/test_sound_mix_panel.gd`
(navigation, held levels, groups, layers, saving, an old file, the live preview),
`tests/test_sound_mixer.gd`.
