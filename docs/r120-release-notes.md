# R120 — the land, stations, water and air answer the weather (9 December 2026, local)

The railway, the day (Kerala Round the Clock, 448 services) and the trains are unchanged. Nothing under
`sim/`, `tools/native/` or `data/` changed since R119. Saves from R114-R119 load.

## The weather on the ground
- **Every place has its own wetness.** A map of where rain fell and how long ago, shaped by slope, gives each
  surface its film, how dark the soil is, the water standing on it and the rain falling now. In R119
  everything in view wetted and dried together.
- **Land:** drains gather first; soil stays dark for hours; the kole paddy floods after the heaviest rain and
  holds it, plot by plot; cutting faces run with water.
- **Water:** rivers turn brown after hours of rain upstream; on the backwater the rain's edge shows as a
  line and a downpour beats it grey-white.
- **Stations:** roof water goes from drips to threads to a curtain to a broken sheet with the rain; gutters
  brim and downpipes pool; the floor stays dry under the roof but for a blown-in band; umbrellas go up one by
  one. Nothing splashes on the track bed.
- **Air:** rain veils over distant land, the storm wall with shelf and anvil, storm shade on the land,
  lightning lighting the rain around it.
- **Cost against R119** (quiet GPU, 2560x1440, High): clear at a station +0.07 ms, open country +0.24 to
  +0.32; heavy rain at a station +0.37; storm core in open country +1.17; steady rain +1.29.
- **Not in:** the rain front as a line on land (it shows on water and from above); rainbow, steam after
  rain, ground mist and hill cloud (switched off); rivers rising; an impact line where a curtain lands.

## Cameras
- **L3 at a head-out view** lets the camera go, still tied to the train (as before). **L3 again holds it
  where you left it** and the pad drives the train again; the right stick still turns the view and the left
  stick zooms. L3 once more moves it again.
- **A while moving that camera** lets it go of the train: the free camera, where it is (the AI drives).
  **L3 in the free camera** ties it to your train again from where it is.
- **The tied camera rides with the vehicle nearest it**, not the leading one: far back along the train it
  swung into the train and under the track on curves.

## The cab
- **Cab lamps: I on the keyboard, hold R3 + B on the pad.** Off, the cab is dark at night; small warm lamps
  over the desk light the instruments at night whether the ceiling lamps are on or not.

## Sound
- **The Train and Track levels of the mixer are kept for each kind of locomotive.** The mix you hear is the
  one of the locomotive (or motor coach) of the train you are aboard; change it in a journey and save, and
  every train led by that kind has it. A kind never changed starts from the mix set at Home. Master, the
  weather sounds and the switches are one for all.
- Other trains passing are heard through the mix of your own locomotive (they share its channels).

## For finding slow loads
- **Every step between pressing Drive and the paused journey coming into view is written to the game's log**
  (`%APPDATA%\Godot\app_userdata\Train Game\logs\godot.log`, lines beginning `LOAD`): seconds since the
  press, milliseconds since the line before, what happened; each scenery section as it is built and as it
  enters the world.
