# R91 release notes (2 December 2026)

**This is the build to play.** R90 with a new operating day: trains come out of their
depots to start, the dispatcher chooses routes by running time, and a few stations have
their tracks and platforms put right. **Saves from R73 to R90 do not load in R91** (the
track layout changed); start a new journey. R90 is kept beside it for old saves.

## Trains start from their depots

- At the nine stations with signalled depot roads (Thiruvananthapuram Central, Ernakulam
  Junction, Kayamkulam, Shoranur, Kollam, Nagercoil, Kozhikode, Thrissur, Alappuzha),
  a service starting there no longer appears on its platform out of nowhere. Its rake
  comes out of the depot 12 to 30 minutes before departure, on a depot exit signal
  (56 new ones), to the platform on its own departure side, and leaves from there.
  211 of the day's 256 services now start this way; Kottayam and Aluva, which have no
  depot, are as before.
- A train ending at one of these stations takes a platform that keeps its outgoing line
  free.

## A better-run day

The other PC's dispatcher work (Job C), checked here call for call:

| | R90 day | R91 day |
|---|---|---|
| Longest passenger wait, normal day / K1 delayed 10 min | 23.5 / 33.0 min | 23.0 / 25.3 min |
| Longest wait for a Vande Bharat / superfast / mail | | 6.8 / 7.6 / 16.2 min |
| Real overtakes | 247 at 49 places | 255 at 49 places |

- **Routes are chosen by running time, not length**, so a fast train is no longer sent
  round a slow loop because it was a few metres shorter (Thiruvananthapuram North).
- **No crossing holds a train more than 10 minutes beyond its own stop** (the Cherthala
  knot that once held a train 50 minutes).
- **Automatic routes left set along a single line are cleared when the line is locked the
  other way** (a fault that could stall the day at Thiruvananthapuram Central).
- **Timetable:** at the six two-road stations between single lines south of Ernakulam
  (Vayalar, Aroor, Ezhupunna, Tiruvizha, Kalavur, Tumboli) no call is longer than 5
  minutes; the trains concerned (24) arrive that much earlier further on. Departures from
  their origins are unchanged.

## Tracks and platforms put right

- **Shoranur:** platforms 5 and 7 now share a proper island (road 7 moved out 7 m).
- **Dhanuvachapuram:** the loop is laid as an island beside platform 1.
- **Kozhikode, Vallathol Nagar, Thrissur and Tiruvalla:** road 4 has a second platform
  face, towards the station building.

## What to test

1. **Start a journey at a depot station** (Thiruvananthapuram Central or Ernakulam
   Junction): watch the rake come out of the depot, stop at the exit signal, run to its
   platform and leave on time.
2. **The dispatcher's map at a depot station:** the depot exit signals and the rakes
   coming out.
3. **Shoranur, platforms 5 and 7**, and **Dhanuvachapuram's island**.
4. **A run down the single lines south of Ernakulam** (Aroor to Alappuzha): no long holds.
5. Everything from R90 still applies: frame rate, shimmer, the road beside the line at
   Wadakkanchery.
