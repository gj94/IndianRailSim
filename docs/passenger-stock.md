# Passenger stock from gj94/Amrit-Bharat (R72)

Eighteen vehicles from the user's [gj94/Amrit-Bharat](https://github.com/gj94/Amrit-Bharat),
revision `6d8c599` ("Rework all passenger stock from drawings and photographs; add full
interiors"), pinned in `tools/ir_stock_sources.json`. Model ids start `ir_`.

| Vehicles | Ids |
|---|---|
| Electric locomotives | `ir_wap4`, `ir_wap5` |
| Diesel locomotives | `ir_wdm3a`, `ir_wdm3d`, `ir_wdp4`, `ir_wdp4b`, `ir_wdp4d` |
| LHB coaches | `ir_tejas_cc`, `ir_humsafar_3a`, `ir_garibrath_3a`, `ir_antyodaya_gs`, `ir_vistadome`, `ir_pantry`, `ir_eog`, `ir_ddeck` |
| Unit driving cars | `ir_emu_dmc`, `ir_memu_dmc`, `ir_demu_dpc` |

## Trains

Sixteen new families in `sim/stock/ported_stock.gd` (`CHOICES`), all in F9 solo fleet,
the Service Designer and `-- --fleet=<key>`.

| Key | Formation | Length | Top speed |
|---|---|---|---|
| `tejas` | WAP-5, power car, 12 chair cars, power car | 354 m | 160 km/h |
| `humsafar` | WAP-4, power car, 8 AC 3-tier, pantry, 8 AC 3-tier, power car | 475 m | 130 |
| `garibrath` | WAP-4, power car, 16 AC 3-tier, power car | 451 m | 130 |
| `antyodaya` | WDP-4D, power car, 16 general coaches, power car | 455 m | 130 |
| `ddeck` | WDP-4B, power car, 10 double-deck chair cars, power car | 309 m | 130 |
| `memu3` | 8 MEMU driving cars (four two-car units) | 178 m | 110 |
| `demu` | 6 DEMU power cars | 134 m | 110 |
| `emu` | 12 suburban EMU cars | 259 m | 110 |
| `lhb_wap4`, `lhb_wap5`, `lhb_wdp4`, `lhb_wdp4b`, `lhb_wdp4d` | that locomotive on the LHB rake | 546–551 m | 140 |
| `lhb_vista` | WDP-4D on the LHB rake, Vistadome in place of the last coach | 551 m | 140 |
| `icf_wdm3a`, `icf_wdm3d` | that locomotive on the ICF rake | 508–509 m | 110 |
| `icf_wag9`, `lhb_wag9` | WAG-9 goods locomotive on the ICF or LHB rake ([light engines](light-engines.md)) | 511, 549 m | 110, 140; book 100 |
| `wag9`, `wag12` | the goods locomotive alone, nobody aboard | 21, 39 m | 100, 120 |

- **Another locomotive, same booking:** the `lhb_*` and `icf_*` families take the mass,
  acceleration and speed of the WAP-7 rake they replace (`LOCO_VARIANTS`). Timetables do
  not change when the engine does. A test guards this.
- **Only driving cars are modelled for the units:** each unit is two driving cars back to
  back; units couple cab to cab. There is no walking between units.
- **Seats are the model's markers:** 80 per LHB coach, 44 in the Vistadome, 50 in the
  double-decker (lower deck), 14–18 per unit car. `Pax.CAPACITY` matches the manifest.
- **Units change ends (R); hauled rakes do not.**

## In the timetable

`tools/timetables/kerala_overtakes.gd` assigns the fleet:

- **LHB and ICF trains** rotate through the locomotives (`LHB_FLEET`, `ICF_FLEET`) by
  train number. K1 stays WAP-7 + ICF.
- **Named rakes** (`NAMED`) run a Tejas, Humsafar, Garib Rath, Antyodaya or Double Decker
  pair in place of LHB expresses.
- **Kottayam line stopping trains** are MEMUs and DEMUs (`K_UNITS`).
- **Booked performance:** a row's `booked` family is the one its path is timed for. Where it
  differs from the train that runs, the pack entry carries `booked` and `booked_rake`, and
  `sim/service_pack.gd` gives the train that family's mass, power, acceleration and top
  speed. It keeps its own length, formation and controls. The day therefore keeps every
  R71 time and running behaviour. The first R72 day, with these trains at their own
  performance and the units re-timed, stalled at Aroor in its full-day run.
- `--units-as-built` (author tool) lets the units use their own performance between the
  same booked times; that day was audited as an alternative.
- **The suburban EMU is not timetabled:** it is 3.8 m wide, built for Mumbai's
  clearances. It is available for solo drives.

## Interiors

- `tools/blender/bake_interior_walkways.py` and `exterior_door_census.py` have an `ir`
  family reading `.local/ir-normalized/` (written by `port_ir_stock.py`).
- **Floors:** `AB_Floor*` and `AB_Carpet` faces; locomotives use the deck height
  (`IR_LOCOS`).
- **Double-decker:** the walkable deck is the lower saloon (0.56 m), reached by stairs
  from each end. Headroom on the stairs is below standing height, so the walker has to
  crouch there; boarding passengers duck (`duck` in `passenger_paths.gd`). The upper deck
  is seated views only.
- **Doors:** LHB coaches and electric locomotives have door objects. Unit cars, the
  double-decker and diesel cabs have none, so `IR_DOORWAYS` lists the measured doorway
  positions.
- **Vistadome:** one vestibule; the observation end is closed and trails.

## Checks

- `tests/test_ir_stock.gd`: every family built from imported models, couplings, platform
  fit, booked performance, unit and rake rules, seats/doors/routes from the pinned revision.
- `tools/capture_ir_stock.gd [-- --only=tejas,memu3]`: front, side, rear, rake, cab,
  saloon and seat captures to `.local/ir-captures/` with draw cost.
- Draw cost, whole train in view: 830–1750 draw calls, 1.2–2.6 M triangles for the new
  fixed rakes (WAP-7 + LHB express: about 3.5 M triangles).
