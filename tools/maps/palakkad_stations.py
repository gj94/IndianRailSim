"""Station corrections to lines/palakkad.json from the mapped track (6 December 2026).

Run after `palakkad_line.py plan` (it edits the line file in place and is safe to run
again): `python tools/maps/palakkad_stations.py [--check]`.

What it sets, and why (docs/palakkad-line-junctions.md, docs/palakkad-line.md):

- Podanur Jn: the running lines are the middle road (OSM 949367648, fed by the west
  Madukkarai track) for the Down and the east road (949367646, fed by the east Madukkarai
  track) for the Up, 4.24 m apart. The west road (550735697, "Podanur - Pollachi") and
  the road beyond it are Down-side loops, the road at +17.93 an Up-side loop. `plan`
  had taken the west road as the Down main (24.29 m from the Up), which made the
  station's crossovers 318 m long. The fans stand 100 m further north than the station
  node, about the middle of the mapped platforms.
- Kanjikode: the loop between the mains (635702909) is joined to the Up main (line A)
  at both ends on the map, so it is an Up loop; `plan` had it on the Down lane. The
  mapped east crossovers are built: their points on the Down line stand before line B
  leaves the main axis. The roads stand 30 m west of the station node (the mapped loops
  are further west, but a level crossing 372 m west must stay clear of the platforms).

The axis is not moved: it follows the middle road through Podanur as before.
"""
import json
import sys
from pathlib import Path

PATH = Path(__file__).resolve().parents[2] / 'data/routes/kerala_coast/lines/palakkad.json'


def road(op, way):
    return next(r for r in op['roads'] if r['osm_way'] == way)


def podanur(op):
    middle, east = road(op, 949367648), road(op, 949367646)
    west, far_west, far_east = road(op, 550735697), road(op, 128964731), road(op, 128974493)
    middle.update(road=1, lane='D', service='main', platform_side=-1,
                  evidence='OSM way 949367648 (main; mapped service=main): the middle road, fed by the west (Down) Madukkarai track 128964717 through 949367647; platform OSM [949367661]')
    east.update(road=2, lane='U', service='main', platform_side=1,
                evidence='OSM way 949367646 (main; mapped service=main): the east road, the east (Up) Madukkarai track 369420114 runs straight into it; platform OSM [949367662]')
    far_east.update(road=3, lane='U', service='loop', platform_side=-1)
    west.update(road=4, lane='D', service='loop', platform_side=1,
                evidence='OSM way 550735697 (loop; mapped service=main, name "Podanur - Pollachi"): the Pollachi line\'s road, reached from the Down line by crossover 633680002 and running on into the west Coimbatore track; platform OSM [949367661]')
    far_west.update(road=5, lane='D', service='loop', platform_side=-1)
    op['roads'] = [middle, east, far_east, west, far_west]
    # The mapped platforms stand from about 150 m south to 400 m north of the station node.
    op['yard_half_L'] = 736.0
    op['yard_half_R'] = 936.0
    op['yard_half_why'] = ('The roads keep the game\'s length (1,040 m beyond the 316 m ladder to the west road), '
                           'centred 100 m north of the station node, about the middle of the mapped platforms '
                           '(OSM 949367660-62, 150 m south to 400 m north of the node); the north crossovers '
                           'then end 1,181 m out, short of the Noyyal bridge (1,339 m).')
    op['running_lines_note'] = ('Down main the middle road, Up main the east road, as the Madukkarai tracks are mapped '
                                '(6 December 2026; before, the Down main was the west road, which is the Pollachi line\'s). '
                                'Not built: the Pollachi line (it would join road 4 at the south end) and the Coimbatore '
                                'Bypass to Irugur (it would leave road 2, the east road, at the north end).')
    op['geometry_scope'] = ('Road offsets and sides from the mapped tracks; throats reconstructed (the game\'s standard '
                            'crossover pair at each end, 100 m each between mains 4.24 m apart; mapped: 633680000/1 south, '
                            '633680012-16 north, 75-100 m); road numbers are game IDs, not official platform numbers.')


def kanjikode(op):
    loop = road(op, 635702909)
    loop.update(lane='U', evidence='OSM way 635702909 (loop; mapped service=siding): between the mains, joined to the Up main (line A, 891304501) at both ends')
    op['running_lines_note'] = ('Road 3, the loop between the mains, is an Up (westbound, line A) loop as mapped (6 December 2026; '
                                'before it was on the Down lane, which left westbound trains no loop).')
    # The mapped loops run from 850 m west of the station node to 150 m east of it; a level
    # crossing crosses them 372 m west of the node, and the game's platforms (640 m about
    # the middle of their roads) must stand clear of it. So the roads stand 30 m west of the
    # node, as far as the crossing lets them (platforms end 22 m short of it).
    op['yard_half_L'] = 550.0
    op['yard_half_R'] = 490.0
    op['yard_half_why'] = ('Mapped: the loops (OSM 635702906, 635702909) run from 850 m west of the station node to 110-150 m '
                           'east of it; a level crossing crosses all four roads 372 m west of the node. The roads keep 1,040 m '
                           'and stand 30 m west of the node: further west the platforms (640 m about the middle of the roads) '
                           'would stand over the crossing.')
    # The east crossovers (635702904/5, mapped 231 to 515 m east of the node): the Down
    # line's two points stand before line B leaves the main axis 720 m east (641 and 661 m),
    # the Up line's on line A itself (515 and 787 m).
    op['crossovers'] = ['L', 'R']
    op['crossovers_note'] = ('Crossovers at both ends, as mapped (west 635702907/8, east 635702904/5). At the east end the Down '
                             'line has its two points before line B leaves the main axis (720 m east of the node); the Up '
                             'line is line A, on the main axis throughout (6 December 2026; before, west only).')


def apply(data):
    for op in data['operations']['stations']:
        if op['code'] == 'PTJ':
            podanur(op)
        elif op['code'] == 'KJKD':
            kanjikode(op)
    return data


if __name__ == '__main__':
    raw = PATH.read_text(encoding='utf-8')
    out = json.dumps(apply(json.loads(raw)), ensure_ascii=False, separators=(',', ':')) + '\n'
    if '--check' in sys.argv:
        print('up to date' if out == raw else 'DIFFERS')
        sys.exit(0 if out == raw else 1)
    PATH.write_text(out, encoding='utf-8', newline='\n')
    print('written' if out != raw else 'unchanged')
