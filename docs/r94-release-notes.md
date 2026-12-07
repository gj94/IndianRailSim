# R94 release notes (3 December 2026)

**This is the build to play.** R93 with junction route indicators on the signals,
brighter and better-made signals, Assists, and stops that count anywhere the whole
train is on the platform. The operating day is R93's, the same to the second.

## Junction route indicators (feathers)

Signals at junctions now carry their route indicators: a thick black bar with five white
lamps, rising from the top of the head at 45 degrees, level or 135 degrees, towards
the side the route turns to. The bar lights while the signal is off for a route
that takes a facing point to the diverging road. It stays dark on the straight road.

## Signals

The aspects are brighter. The lit lens fills more of its glass, and the hoods are smoother
and shallower.

## Assists

Every driving aid on the HUD can now be switched on or off: Home → Settings → Assists, or
Esc → Assists during a journey (on a pad: Settings → Assists). A change applies at once.
There are three presets: Realistic (the default), Everything off and Everything on.

- **On by default:** speed, the speed limit, how far it is to the next limit change, how far
  it is to the next signal, and the line-ahead card.
- **Off by default:** the next limit's value, the overspeed alarm, the next signal's colour,
  the feather on the card, gradient, booked platform side, the buffer warning, the
  reason you are held at a red signal (and the card's held marks), the proceed-signal
  notification, key hints, and whole train on the platform.

The strip closes up around anything you hide. With the line-ahead card off, only the clock stays.
If you had turned off a Journey-tools switch, it starts off in Assists too.

## Stopping at a platform

A stop you drive now counts **anywhere the whole train is on the platform**, not only at the
stop mark. Stopping short of that is not a stop yet, so you can creep up. Stopping past it
counts as missed.

**Whole train on the platform** (an assist, off by default): while your train is on the booked
platform road, a bar under the strip shows the platform and your train on it. It reads gold
"Not all on" and turns green "Whole train on" exactly when a stop there would count.

## What to test

1. Settings → Assists: try each preset and a few single aids, from Home and in a journey.
2. Turn on "Whole train on the platform" and make a manual stop. It should turn green when
   the last coach is in. Stop short (not counted yet) and overrun (missed).
3. The feathers and signals at Kollam and Kayamkulam.
4. An R93 save.
