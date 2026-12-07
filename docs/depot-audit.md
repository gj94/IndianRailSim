# Depot audit for Job C Stage 2 (1 December 2026)

Read-only audit of the track as built in R85. Made by `tools/audit_depot_access.gd`,
which searches the track for each move without looking at signals or occupancy. It
tries every depot road against every platform road, in both directions, moving
forward only, and notes any metres run against a one-way road (1,314 of the map's
2,796 roads are one-way).

## The answer in three lines

1. **Every platform road can be reached from a depot road and back, in both
   directions, at all ten depot stations**, moving forward only and never against a
   one-way road. No reversal and no new points or roads are needed. That includes
   Kozhikode, Shoranur and Thrissur on the north line.
2. **None of those moves is signalled.** No depot road has a signal leading out of it,
   because today trains only ever run in. A move from a depot road meets its first
   signal at the far end of the platform, the platform's own starter. The station
   throat it crosses on the way in is not protected in that direction.
3. **So Stage 2 needs a signalling change: an exit signal at the outlet of each
   depot road used for starts, with its routes to the platform roads.** That changes
   the layout (signals are part of it), so it waits for your yes.

## Stations where services start or end on the map

Start and end counts are services that begin or finish on a platform. Services that
enter from beyond the map edge are left as they are and not counted here.

| Station | Depot groups (roads) | Starts: road, direction | Served best by (move length) | Ends |
|---|---|---|---|---|
| Thiruvananthapuram Central | LD 4, LU 4, RM 4 | P3 north 50, P1 south 14 | RM (2.2 km), LU (2.3 km) | P1 50, P2 14 |
| Ernakulam Jn | LU 4, LD 4, RK 4 | P4 28, P6 9, P5 4 north; P3 15, P1 1 south | RK (2.0-2.1 km), LD (2.7 km) | P2 44, P5 9, P6 4 |
| Kayamkulam Jn | LD, LU, RD, RU, 4 each | P3 south 13, P5 north 10 | LU (1.9 km), RD (2.1 km) | P1 10, P2 12 |
| Shoranur Jn | LD, LU, RD, RU, 4 each | P4 south 13, P3 north 6 | LU (2.2 km), RD (2.2 km) | P1 6, P2 6 |
| Kollam Jn | LD, LU, RD, RU, 4 each | P3 south 9, P4 north 9 | LU (3.8 km), RD (3.8 km) | P1 9, P2 9 |
| Nagercoil Jn | LD, LU, RD, RU, 4 each | P4 north 10 | RD (1.9 km) | P1 10 |
| Kozhikode | LD, LU, RD, RU, 4 each | P4 south 9 | LU (1.8 km) | P2 14 |
| Thrissur | LD, LU, RD, RU, 4 each | P4 south 6 | LU (1.8 km) | P2 10 |
| Alappuzha | LM 4, RM 4 | P3 north 5 | RM (1.9 km) | P1 5 |
| Kottayam | **no depot** | P3 north 5, P4 south 4 | none | P1 5, P2 4 |
| Aluva | no depot | P1 south 1 | none | none |
| Thiruvananthapuram North | LD, LU, RD, RU, 4 each | none | (all moves possible) | none |

"North" and "south" are the direction the service leaves in. Every combination of
depot group, platform road and direction is in `.local/depot-audit.json` when the
tool is run. All of them are possible forward moves with no one-way running, except
where a station has no depot.

## Platform to depot (today's empty working)

Every platform road reaches a depot road in both directions, forward only, at all ten
depot stations. That agrees with today's day: all 256 services finish and stable.

## Track change each station needs (for your yes)

- **Exit signals only, no new track:** one exit signal at the outlet of each stabling
  road in the thirteen groups that serve starts, reading towards the station, with
  routes over the existing points to the platform roads:
  - TVC: LU, RM
  - ERS: LD, RK
  - KYJ: LU, RD
  - SRR: LU, RD
  - QLN: LU, RD
  - NCJ: RD
  - CLT: LU
  - TCR: LU
  - ALLP: RM

  That is 52 signals. Signalling all 144 depot roads would also give every station a
  fallback group, at almost three times the count. Entering movements are unaffected,
  because the new signals face out.
- **What changes for players:** the layout signature changes, so R73 to R85 saves stop
  loading. The 3D world needs the new signal heads, the dispatcher's map needs them,
  and the prepared starts have to be re-made, all on the main PC.
- **Capacity to watch:** Thiruvananthapuram Central's south group RM (4 roads) would
  both receive the 50 services ending on P1 and send out the 50 starting on P3. Today
  finished trains leave for offstage storage ten minutes after stabling, which frees
  the road; starts would need the same storage to supply them. If the 4 roads prove
  too few at busy times, the fallback is the LD group or a 5-minute lead time.

## Kottayam (9 starts, 9 ends, no depot)

- **(a) Leave it as it is for now:** the 9 starting services keep appearing on their
  platform two minutes before departure, and the 9 ending services stay as today.
  This is recommended for Stage 2, because nothing else depends on it.
- **(b) A stabling group of 2 to 4 roads** off one end of the station, with its own
  lead, points and exit signals. That is new track: 3D world, map and prepared-starts
  work on the main PC.

Aluva has one start (AWY P1 south) and no depot. It is left as it is either way.

## Not checked here

Clearances and signal sighting are for the main PC's track work. So are the timings of
the empty moves under signals and how often the depot groups would be free at the
required times; the second will be measured in Stage 2's candidate day.
