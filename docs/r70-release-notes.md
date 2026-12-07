# R70 release notes (30 November 2026)

R69 plus the **Amrit Bharat 2.0** push-pull rake, from the user's gj94/Amrit-Bharat
models at revision `7bda9a9`.

- **Formation:** WAP-5 + SLRD + 4 GS + 12 SL + 4 GS + SLRD + WAP-5. 565 m, which fits the
  600 m platforms. 130 km/h. **R** changes ends at a stand.
- **Where to find it:**
  - F9 → *Amrit Bharat 2.0* (or Escape → Traffic / solo fleet);
  - Service Designer stock choice;
  - journey browser filter (search "amrit", "wap-5" or "push-pull").
- **Loco:** streamlined cabs at both ends, with gauges and displays in each cab. Each WAP-5
  raises the pantograph trailing in the direction of travel.
- **Coaches:** orange-band livery, numbered saffron berths, barred windows that open (open-window
  acoustics), and walking through the gangways. The SLRD luggage room is closed off.
- **Weathering:** toned down from the source: dirt 35%, paint blotches at half contrast,
  panel waviness 30%.
- **Performance:** cheaper to draw than the WAP-7 + 22 LHB express in every measured view.
- **Not in the shipped timetable:** the 190-service Coastal Overtakes day is unchanged.

- **Distant AI trains are cheaper:**
  - beyond 300 m their wheelsets and couplers are no longer drawn (about 3 pixels at that range);
  - their bogies and wheels stop being animated.

  With four AI trains in view that saves about 1-1.5 ms per frame at 150-700 m, and
  nothing changes up close.

## What to test
1. **Drive it:** F9 → Amrit Bharat 2.0. Drive from the WAP-5 cab, and check the cab view
   and that the trailing pantograph is up on each loco.
2. **Change ends:** stop, press R, and drive back from the other WAP-5.
3. **Ride and walk:** press V and page through SLRD, GS and SL. Walk the aisle and through
   a gangway, and look out of the barred windows.
4. **Report:** frame rate, the livery shade and weathering level, cab eye height, and
   anything clipping.
