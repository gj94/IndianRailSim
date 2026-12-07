# R59: Driving Cab Lighting

Everything in R58 (stopping sounds, curve squeal, coach interiors), plus the WAP-7 cab.

- **By day** the cab is lit by its windscreen: daylight falls on the desk and bounces up
  onto the ceiling and walls. Before, the ceiling and walls were black around a bright
  windscreen.
- **At night** the cab lamp sits below its diffuser and casts soft shadows: switches,
  gauges and the brake handle now have depth, and the light falls off across the
  ceiling. By day the lamp is nearly off, as in a real cab.
- **Wear:** the cab interior has grime blotches, scuffed lower panels, a darker floor
  and run marks on the walls, instead of clean, uniform enamel.
- Cost: about 0.5 ms more GPU time in the cab by day; nothing outside the cab.

Only the WAP-7 cab (K1 and other loco-hauled trains) is reworked. MEMU and Vande Bharat
driving cabs are unchanged.

## Try it
1. Drive K1 at morning, noon, golden hour and night. Does the cab still look flat?
2. Look at the desk at night: soft shadows from the switches and handles?
3. Anything too bright, blotchy or oddly dark?
