# R75 release notes (30 November 2026)

R74 with train sound taking less of the main thread. Nothing in the simulation, timetable
or map changed; R73 and R74 saves load.

## Why train sound was expensive

The R73 benchmark showed sound control costing 7.2 ms a frame at Ernakulam with live
traffic, more than the simulation. The cause is how thorough it is: every train within
2.2 km of the camera has every axle located every frame, each one's next rail joint
predicted, a rolling voice per bogie positioned, and curve squeal evaluated per bogie with
the sound's travel time solved by iteration. A 22-coach train has 94 axles and 47 bogies and
cost 2.8-5.1 ms a frame on its own, whether it was beside you or two kilometres away.

## What changed

Measured with `tools/profile_station_audio.gd` (the shipped day at 08:00, four trains with
sound near Ernakulam, no rendering):

| Step | ms per frame | What you hear |
|---|---:|---|
| R74 | 9.8 | |
| Squeal skipped on track that has been straight for the whole five-second history | | Identical: its level there is exactly zero |
| Joint look-ahead without building an object per axle | | Identical |
| A standing train's axles not located again | | Identical |
| Squeal travel time solved to 0.1 ms instead of 0.00001 ms | 6.7 | No audible difference expected |
| Trains other than yours controlled every 2nd frame beyond 200 m | | Should be inaudible: listen for it |
| Trains other than yours make no rolling, joint or squeal sound beyond 400 m | 2.6 | A deliberate change: see below |

Your own train, the train the microphone follows and anything within 200 m are still
controlled every frame. Rail-joint timing does not get coarser at a distance: contacts are
still timed within each interval and predicted ahead.

## Other trains beyond 400 m

Another train's rolling, rail joints and squeal now fade out between 300 m and 400 m and
are not computed beyond that; at 300 m they were already about 40 dB below a train passing
beside you. **Its horn and its engine sound are separate and unchanged**, so a distant
train is still heard hooting and humming.

Distances are from where you are listening: the camera, so your seat when you ride in the
last coach, not the locomotive. They are measured to the nearest part of the other train.
A train meeting yours is therefore heard as engine and horn first, then its wheels and
joints fading in over the last 400 m (about seven seconds at a 200 km/h closing speed),
and they fade out the same way after its tail has gone.

The mixing of the voices themselves runs on the audio thread and is unchanged.

## What to test

1. **Ride in the last coach** and let a train meet you: engine and horn first, then its
   wheels and joints as it passes your window, receding after the tail. Does the track
   sound arrive and leave smoothly, or do you notice it switching in around 300-400 m?
2. **Stand on a platform at Ernakulam** while other trains arrive, leave and pass. Is 400 m
   the right place for the track sound of other trains to stop, or should it carry further
   on a quiet platform?
3. **Curve squeal:** ride a slow train into Ernakulam or through a station's points. It
   should start and stop as before.
4. **A standing train beside you, then departing:** rolling and joints should begin cleanly.
5. **F10** shows the sound's share of the frame, if you want to compare with R74.
