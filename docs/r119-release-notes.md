# R119 — weather over the whole map (9 December 2026, local)

The railway, the day (Kerala Round the Clock, 448 services, R118's physics timetable) and the trains are
unchanged. Saves from R114-R118 load; a save made in R119 also holds its weather.

## Weather over the whole map
- **Rain is somewhere, not everywhere.** Showers 5-20 km across lasting 20-60 minutes, storms to 30 km lasting
  an hour or two, and broad sheets of steady rain drift over the map with the monsoon, in lines along the ghats
  and the shore and in clumps. You drive into a shower and out of it; a standing train has them pass over.
  The ground is as wet as the last hours of rain there made it.
- **Eight weathers over the whole map** beside the fixed levels (Clear .. Stormy, which stay one weather
  everywhere): Break in the monsoon, Scattered showers, Active monsoon, Heavy rain on the coast, Storms over
  the ghats, Widespread rain, Stormy night, Severe thunderstorms.
- **The sky shows where the weather is:** each rain area is cloud in its true direction, growing as you near
  it; lightning is inside the storms that carry it, and thunder comes from that direction, late by its distance.
- **Storms go properly dark.** Under the core of a big storm, noon falls to dusk (about 1.5 % of an overcast
  day's light), and platform lamps, windows, coach lights and level-crossing lamps come on.
- **The weather for your journey.** After choosing a service and Drive or Passenger, one screen shows the
  weather at each booked call and on the runs between, a sentence that says whether a storm crosses your
  journey, and the map with your train moving along its route. Y makes another weather map, X looks for one
  with a storm (or rain, a dry day, a mix) on your journey, LB / RB open six sliders (rain, strength,
  lightning, where, variety, speed). A starts. The same screen in the pause menu shows the rest of your service
  and changes the weather of the running journey.
- **Choosing it in the settings:** Graphics -> Light & shadow -> Weather: every weather on a map of the whole
  railway, playing through the day.
- **On the dispatcher's map and Explore by time:** the rain over the line, moving with the clock ("Rain: on").
- **Saves:** the weather varies from journey to journey and is the same after a load (its preset, seed and
  sliders are in your save).
- Presentation only: the simulation, the timetable and the trains' running do not read the weather.

## Rain
- Splashes on the ground follow the drops that land, only where water stands and never on the track bed.
- More standing water for the rain that falls.
- Water off platform roofs follows the rain now and drains within two minutes of it stopping.
- The Vande Bharat's long wipers stay when the glass dries.

## Trains at night
- Amrit Bharat, Tejas, Humsafar, Garib Rath, Antyodaya, Vistadome, double-deck, pantry and generator cars and
  the EMU, MEMU and DEMU show lit windows from outside at night, as ICF, LHB and Vande Bharat coaches do.

## Sound
- Locomotive cabs and head out: the ringing after each rail-joint clack is gone (a clack dies in 250 ms; it
  took 640).
- Brake squeal only in the last 5 km/h of a stop (it began at 22).
- Mixer, Train: "Horn: your own train", a level and mute for your train's horn alone.

## Camera
- Switching between a seat and head out on a moving train no longer leaves the camera behind.

## Development
- `` ` `` shows a console (the rain as it is now, wetness, the nearest rain areas, your train, the frame);
  `\` freezes the game with no menu.

## Known
- A storm seen from outside is dark slate, not yet the charcoal of a real one, and its leading shelf does not
  show; the horizon stays sharp under a distant storm.
- Roof-edge water is hard to see by day.
- Signals do not change brightness with the light.
- A custom timetable started from the service designer (F5) does not show the weather step; it takes the
  settings' weather.
- Under a storm core the frame costs what it does at night there (the lamps are lit): at Kayamkulam at
  2560x1440, 9.8 ms of GPU against 7.4 ms in fixed Stormy rain and 6.6 ms in clear weather.
