"""Stage 1 of the railway into Chennai (docs/chennai/map.md): the double line from Tamaraipadi,
where line A ends, by Tiruchchirappalli and Vriddhachalam to Villupuram, and from there by
Chengalpattu and Tambaram to Chennai. Behind the switch `chennai_line`, off by default.

  python tools/maps/chennai_line.py villupuram [--upto CODE]   # the first line file and what is built with it

A line may be 380 km long (sim/line_frames.gd), so there are two files. Method: tools/maps/dindigul_line.py
plan() (the mapped track, the axis on the right-hand running line, stations from the mapped cross-section,
big stations laid whole from the map, `splits` where the two tracks run apart), eased by extension_junctions.py.
New here: the line starts end-on where its host's portal stood (a junction `kind: "continues"`), a
double stub from a plan, and a third running line beside the pair as a line of its own.

Needs chennai_survey.py extract (CHENNAI_WORK) and the elevation tiles of docs/chennai/map.md
(CHENNAI_DEM: the folder that holds N10E077.tif ... N13E080.tif). Not surveyed: made from map data.
"""
from __future__ import annotations
import heapq, math, os, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import chennai_survey as cs
import dindigul_line as dl
import extension_junctions as ej
import palakkad_line as pl
import numpy as np
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, Point

kr = dl.kr
LINES = Path(os.environ.get('CHENNAI_LINES', dl.COAST/'lines'))      # (another folder to try things in)
dl.LINES_DIR = LINES
SWITCH = 'chennai_line'
ATTRIBUTION = 'Map data © OpenStreetMap contributors, ODbL 1.0. Terrain: NASA/USGS SRTM GL1 via OpenTopography.'
# The start of a line that runs on from its host's end: STEM m beyond the host station's outermost
# points; the first EASE_ON m go over from the host's straight end onto the mapped track.
STEM, EASE_ON = 60.0, 800.0
# Indian broad gauge's sharpest curve; at 200 m (line A's) Trichy's throats move up to 37 m off the map.
EASE_RADIUS = 175.0
BLOCK_NOTE = 'Automatic signals are published for this stretch, their spacing is not: assumed.'
# (No `starters` where expresses share the track: the dispatcher asks a train that may stop at such a signal to fit the halt's road.)
PLATFORM_HALF = 300.0  # half a platform the map does not draw (sim/berth_clearance.gd platform_span)
HALT_HALF = 160.0       # half a suburban halt's road: the mapped platforms are 270 to 325 m long
THIRD_BLOCK = 500.0     # signal spacing on the third line and the suburban pair: ASSUMED (docs/chennai/map.md)
DEM = Path(os.environ.get('CHENNAI_DEM', cs.WORK/'srtm'))
OFFICIAL = dl.ROOT/'docs/chennai/official_km.json'

VILLUPURAM = dict(
    id='villupuram', slot=23, host='dindigul', host_station='TMP', split_slots=(24,),
    name='Tamaraipadi–Tiruchchirappalli–Vriddhachalam–Villupuram',
    anchors=['TMP', 'TPJ', 'ALU', 'VRI', 'VM'], beyond=['CGL'], line_speed_kmh=110, more=['chennai'],
    stand_clear=True,
    # A main with a loop on its other side: the way into that loop crosses it. A train waiting at the main's signal, 210 m in, stood
    # on the crossing and shut the loop (tests/test_chennai_line.gd test_trains_stand_clear_...). Behind it now.
    signals_in={('PUG', 1): dict(L=286.0, R=290.0)},
    gates_stay=('PUG',),     # (its 460 m platform is mapped, and does reach over the crossing at 214 m)
    # Which mapped ways are the two mains where the nearest pair would be the wrong one.
    running={'TPJ': dict(D=1455233970, U=109612558), 'GOC': dict(D=109612571, U=109612558), 'VRI': dict(D=721745693, U=721745690),
             # (Villupuram: the straight pair by platforms 1 and 2. The map's own main tag for the Up is on a road
             # 57 m aside; which road is meant for trains passing is not published, and nearly all call.)
             'VM': dict(D=182380083, U=182380279)},
    platforms={'TPJ': 8, 'GOC': 3, 'VRI': 4, 'VM': 7},
    large=('TPJ', 'GOC', 'VRI', 'VM'), depots=('TPJ',),
    # Stations laid whole: metres before and beyond the station point, the running lines' distance
    # apart at the ends, branches (tag, end, first station).
    plans={'TPJ': dict(clear={'DEPOT_LD_J': 60.0, 'DEPOT_RU_J': 60.0},     # (the shed ways: 5.3 m from the line there, and a train at the home signal stands 60 m off)
               stand_keep=(('1', 'b'), ('7', 'b')),     # (the through road and platform 1's loop join over 250 m, beside the platform: the two take one train between them)
               l_out=1550.0, r_out=1250.0, spacing=7.0, branches=[('P', 'L', 'KRMG'), ('K', 'R', 'TPE'), ('T', 'R', 'GOC')], reach=90, axis_wide=(-450.0, 1250.0, 130.0),
               # The Karur line has two legs: one from platform 1's side, one from the Down main, by which
               # platforms 1A, 2 and 3 reach it. They run 4-5 m apart from 590 m out and meet 773 m out, where the
               # line has turned 63 degrees away, more than a plan can hold; here they meet 652 m out.
               rejoin=[(1164922361, 5759698397, 1164920838)], exits={'K': 1164921790},
               # (the through road, platform 1's loop, platforms 3 and 2: their platforms reach past their north turnouts)
               limits={1455233970: (-400.0, 270.0), 100787186: (-439.0, 181.0), 109612558: (-406.0, 225.0), 1455233985: (-363.0, 288.0)}),
           'GOC': dict(l_out=900.0, r_out=900.0, spacing=7.0, branches=[('T', 'L', 'TPJ'), ('JD', 'R', 'MCJ'), ('JU', 'R', 'MCJ')]),
           # The Salem line's two legs meet 1431 m out. The map has no way at all between the Down and the Up side,
           # yet trains Chennai - Salem turn here every day: a pair of crossovers added at each end.
           # Trains Salem - Cuddalore (16529/30) and Chennai - Cuddalore turn here too: from the Up line, before the
           # Salem line leaves, one crossover to the Down line and one to the Cuddalore line beside it (assumed).
           'VRI': dict(l_out=900.0, r_out=1650.0, add_crossovers=True, links=[('XR2', 'RU', 960.0, 'RD', 1040.0), ('XR3', 'RU', 1120.0, 'BRN', 1270.0)], exits={'N': 5961921706}, spacing=6.0, branches=[('S', 'R', 'MKSP'), ('N', 'R', 'UMG')], reach=60,
               # Four platforms by Wikipedia, none on the map: the tracks leave room for two islands.
               faces={661323383: 1, 721745693: -1, 721745690: 1, 180080797: -1},
               limits={661323383: (-130.0, 500.0), 721745693: (-130.0, 500.0), 721745690: (-90.0, 540.0), 180080797: (-40.0, 560.0), 596119874: (-120.0, 560.0), 630413529: (45.0, 465.0),
                       630413535: (-90.0, 700.0), 630413534: (-60.0, 700.0), 630413533: (-40.0, 700.0)}),
           # The Cuddalore line runs beside the chord for the last 2 km; Puducherry's two legs meet 850 m out, 50 degrees round already (the plan ends there),
           # one of them after crossing the Cuddalore track on a diamond.
           'VM': dict(stand_more={('8', 'a'): -2.0, ('9', 'a'): -2.0}, l_out=1250.0, r_out=1250.0, spacing=6.0, branches=[('C', 'L', 'SXR'), ('P', 'L', 'VRA'), ('K', 'R', 'VKM')], reach=100,
               exits={'C': 5041930253, 'P': 5035643199, 'K': 5035112157}, slips=[1763094520, 1927222338], crossover_radius=270.0, even=[('VM', 'VKM', 353162468, 400.0, 20.0)], axis_wide=(-900.0, 900.0, 120.0))},
    # Third running lines between two plans: (id, slot, from, to, tag at both).
    thirds=[('ponmalai_third', 25, 'TPJ', 'GOC', 'T')],
    # As dindigul_line.STUB_LINES. (Slot 22 is line A's Vadipatti - Kodaikanal Road split, in line_overrides.)
    stubs=[('pudukkottai', 26, 'TPJ', 'KRMG', 'KRUR', 'P', 'Pudukkottai, Karaikkudi, Rameswaram (single)'),
           ('trichy_karur', 27, 'TPJ', 'TPE', 'TP', 'K', 'Karur, Erode (via Tiruchchirappalli Fort, single)'),
           ('thanjavur', 28, 'GOC', 'MCJ', 'TRB', 'JU', 'Thanjavur, Kumbakonam, Karaikal (double)'),
           ('vriddhachalam_salem', 29, 'VRI', 'MKSP', 'KKTI', 'S', 'Chinna Salem, Salem (single)'),
           ('vriddhachalam_cuddalore', 30, 'VRI', 'UMG', 'NVL', 'N', 'Neyveli, Cuddalore Port (single)'),
           ('villupuram_cuddalore', 31, 'VM', 'SXR', 'TUY', 'C', 'Cuddalore, Mayiladuthurai, Thanjavur (single)'),
           ('villupuram_katpadi', 32, 'VM', 'VKM', 'MMP', 'K', 'Tiruvannamalai, Katpadi (single)'),
           ('villupuram_puducherry', 33, 'VM', 'VRA', 'CBU', 'P', 'Puducherry (single)')])


CHENNAI = dict(
    id='chennai', slot=34, host='villupuram', host_station='VM', split_slots=(35, 36, 37),
    name='Villupuram–Chengalpattu–Tambaram–Chennai Beach',
    anchors=['VM', 'CGL', 'TBM'], beyond=['MBM'], last='MSB',
    signals_in={('MYP', 2): dict(L=295.0, R=295.0), ('OLA', 2): dict(L=252.0, R=252.0)},     # (as at Punggudi)
    # From Tambaram on the Up line is followed by its ways, one after the other: the eastern track of the express pair.
    onward=[30970582, 1080320428, 1080320431, 240340264, 240340257, 1270466101, 1270466100, 240340269, 240340277, 273409336, 235820884, 240340266, 240340324, 240340267,
            1267319779, 1267319780, 240340323, 1501519008, 1501519016, 1501686593, 217960170, 1119268915],
    # North of Egmore the fourth track (opened 1 March 2026) is drawn with loose ends, and between Fort and Beach on top
    # of the other main track. Joined, and laid 4.6 m beside it. North of Beach the Up line from Royapuram and the
    # platform's track lie in one line with 169 m between them that the map leaves out: joined (assumed).
    # At Kodambakkam the eastern express track (273409336) ends 57 m short of its next piece; the siding beside it does not.
    joins=[(2438964279, 2438964276), (13746287112, 2197614555), (13746287102, 13747795018), (13747795033, 1109158662), (2272694914, 10236494446)],
    # The link from there to the Down line is drawn into a siding that lies on top of that line: to the line itself.
    rejoins=[(2272694914, 2272694916, 2272694918)], respace=[(1501686593, 102545509, 4.6, 13747795012)],
    # Two platform roads the map draws 3.4 and 3.6 m apart, too near for two trains: 4.6 m.
    spread=[(513178130, 992165960, 4.6), (513178130, 513027405, 4.6), (209558567, 209558574, 4.6)], right={'VM': 1, 'CGL': 2, 'TBM': 1}, line_speed_kmh=110,
    # Chengalpattu: south of it two tracks, north of it three. The Down main is the straight western track, the
    # Up main the straight way on of the southern Up line (its platform road is the second from the west).
    # (Padalam and Ottivakkam: the two running lines go 34 and 28 m apart round the station.)
    running={'PTM': dict(D=549325235, U=523863362), 'OV': dict(D=523849099, U=131854634), 'CGL': dict(D=24284325, U=661546306),
             # Three tracks to Tambaram, from the west: line 3 (worked both ways), line 1 (here Down) and line 2 (Up). At
             # Tambaram the main pair stands at platforms 5 and 8.
             'SKL': dict(D=86665391, U=96724085), 'GI': dict(D=992165955, U=992165957), 'TBM': dict(D=992165952, U=30970582),
             **{c: dict(D=86665391, U=96724085) for c in ('PWU', 'MMNK', 'CTM', 'POTI')}, **{c: dict(D=86665382, U=457314256) for c in ('UPM', 'VDR', 'PRGL')},
             # Mambalam: the suburban pair, an island, the express pair and its island (four tracks, four platforms).
             'MBM': dict(D=240340259, U=273409336),
             'MS': dict(D=209558566, U=209558556), 'MSB': dict(D=217960169, U=217960170)},
    third_ways=(96944714, 992165953, 992165954, 551165452, 240340276, 240340229),     # (line 3, no road of the stations between; the suburban pair at Mambalam)
    platforms={'CGL': 8, 'SKL': 5, 'GI': 5, 'TBM': 8, 'MS': 9, 'MSB': 6}, large=('CGL', 'TBM', 'MS', 'MSB'), long_halts=('MBM',),
    # Stations of the suburban pair only (the express pair has no booked call there), and Park Town on the MRTS, which is not laid.
    suburban_only=('TBMS', 'CMP', 'PV', 'TLM', 'MN', 'PZA', 'STM', 'GDY', 'SP', 'MKK', 'NBK', 'MSC', 'MPK', 'MSF', 'MPKT'), depots=(),
    # None is mapped at these; where the map has them on this stretch, the pair stands at one island platform between its
    # tracks: assumed here too (Kattangulathur's tracks leave room only outside them).
    faces={c: {86665391: 1, 96724085: -1} for c in ('POTI',)} | {c: {86665382: 1, 457314256: -1} for c in ('UPM', 'VDR')},
    dense_after='CGL', not_open=('KKBT',),     # Kilambakkam: built, no train calls yet (opening expected March 2027)
    plans={
           # (The map draws the eastern tracks' way south up to 110 m short of the Up line, 8 m beside it: joined.)
           'CGL': dict(joins=[(1120109113, 5306312914)], even=[('CGL', 'RDY', 4148556118, 260.0)], l_out=1450.0, r_out=1300.0, spacing=6.0, branches=[('A', 'R', 'RDY'), ('T', 'R', 'PWU')], reach=70),
           # The map has no crossover between the three lines from 1.2 km north of Chengalpattu to Tambaram, only loops on
           # the eastern two. A third line that serves both ways is of no use without: assumed at the two stations with
           # loops, at each end a pair between lines 1 and 2 and a pair between lines 3 and 1.
           # (Its mapped loop leaves 439 m between points on the Up line: an express stands back over them, the crossovers lie clear of it.)
           'SKL': dict(stands_back=(96724085,), l_out=1100.0, r_out=1360.0, spacing=7.0, branches=[('T', 'L', 'PWU'), ('V', 'R', 'MMNK')], reach=60,
               links=[('XL0', 'LD', -520.0, 'LU', -605.0), ('XL1', 'LU', -630.0, 'LD', -715.0), ('XL2', 'BRT', -870.0, 'LD', -740.0), ('XL3', 'LD', -1030.0, 'BRT', -900.0),
                      ('XR0', 'RD', 720.0, 'RU', 805.0), ('XR1', 'RU', 830.0, 'RD', 915.0), ('XR2', 'RD', 940.0, 'BRV', 1080.0), ('XR3', 'BRV', 1110.0, 'RD', 1250.0)]),
           'CTM': dict(l_out=500.0, r_out=650.0, spacing=6.0, branches=[], reach=40, limits={552901075: (-150.0, 330.0)}, faces={86665391: -1, 96724085: 1}),
           # (Mambalam: the express pair is 5 m apart south of it, 11 m at its island, 5 m again in the north.)
           'MBM': dict(l_out=550.0, r_out=700.0, spacing=6.0, branches=[], reach=12, limits={}),
           # (Guduvancheri: an island between line 3 and the Down line, one between that and the loop, a platform east of the Up
           # line: five faces as published; none is mapped, their places seen on an aerial picture.)
           'GI': dict(faces={992165953: 1, 992165955: (-1, 1), 552901088: -1, 992165957: 1}, l_out=1450.0, r_out=1080.0, spacing=7.0, branches=[('V', 'L', 'POTI'), ('W', 'R', 'UPM')], reach=60, limits={552901088: (-480.0, 202.0), 992165955: (-480.0, 250.0)},
               links=[('XL0', 'LD', -766.0, 'LU', -851.0), ('XL1', 'LU', -876.0, 'LD', -961.0), ('XL2', 'BRV', -1180.0, 'LD', -1050.0), ('XL3', 'LD', -1340.0, 'BRV', -1210.0),
                      ('XR0', 'RD', 393.0, 'RU', 483.0), ('XR1', 'RU', 508.0, 'RD', 593.0), ('XR2', 'RD', 665.0, 'BRW', 795.0), ('XR3', 'BRW', 825.0, 'RD', 955.0)]),
           # (The last crossover, between the two suburban tracks, 20 and 27 m nearer than mapped: 28 m before the suburban pair's first platform
           # the western track would swing out 3 m too sharply.)
           'TBM': dict(earlier=[(1703320412, 1936490883, 20.0, 5050099315), (1703320414, 362187764, 27.0, 5050099315)], l_out=900.0, r_out=1552.0, spacing=8.0, branches=[('W', 'L', 'PRGL'), ('SD', 'R', 'TBMS'), ('SU', 'R', 'TBMS')], reach=110,
               # The four suburban roads stand at two islands that end 39 m before the station point (517515607 and 605): platforms 1 to 4
               # from the west. North of them road 1 is the way into the car shed.
               limits={517515634: (-384.0, -39.0), 517515612: (-384.0, -39.0), 517515626: (-382.0, -39.0), 30751727: (-382.0, -39.0)}, islands={517515634: 1, 517515612: -1, 517515626: 1, 30751727: -1}),
           # Egmore: the express yard. Three roads end at buffers. North of it the map joins the new track to nothing: here
           # to platform 4's road, with a pair of crossovers between the two main tracks (assumed).
           'MS': dict(stand_more={('6', 'b'): .5}, l_out=1200.0, r_out=900.0, spacing=6.0, branches=[], reach=60, limits={209558564: (-285.0, 370.0), 209558558: (-245.0, 315.0), 209558568: (-250.0, 315.0)}, bays=(209558574, 209558567, 209558573),
               links=[('XR0', 'RD', 560.0, 'RU', 645.0), ('XR1', 'RU', 670.0, 'RD', 755.0)]),
           # Beach: both pairs in one station, as the map has them joined there. The suburban roads begin at the platform's
           # southern edge, north of the two crossovers where their trains turn; the westernmost, drawn as a siding, runs
           # along the platform's western edge and is one of them. (The platform is one outline round
           # three roads: which face lies at which road is read from its shape.)
           # (Road 4 lies beside or across the way to roads 1 and 2 for its first 525 m.)
           'MSB': dict(farther={('4', 'a'): 540.0}, wide_rounds=4, earlier=[(5895473263, 2272694833, 14.5, 2272694830), (13943559207, 5895473267, 22.0, 5895473263)], crossover_radii={'M1': 330.0}, l_out=1010.0, r_out=690.0, spacing=5.0, branches=[('QD', 'L', 'MSF'), ('QU', 'L', 'MSF')], reach=60, limits={1529861875: (-54.0, 283.0), 1529861877: (-54.0, 283.0), 1529861878: (-53.0, 283.0)}, faces={217960169: -1, 217960170: 1, 1529861878: 1, 1529861877: -1, 1529861875: 1, 1529861874: 1}, bays=(1529861878, 1529861877, 1529861875, 1529861874))},
    beside=[('TBM', 'R', 'TBMS', 'S', (517515634, 158079118)), ('MSB', 'L', 'MSF', 'Q', (209558510, 23297084))],
    # The suburban pair, a line of its own beside the express pair. XMBM and XMS are its parts of Mambalam and Egmore.
    suburban=dict(id='beach_suburban', slot=42, name='Tambaram–Chennai Beach: the suburban pair', a='TBM', b='MSB', tags=('S', 'Q'),
        stations=['TBMS', 'CMP', 'PV', 'TLM', 'MN', 'PZA', 'STM', 'GDY', 'SP', 'XMBM', 'MKK', 'NBK', 'MSC', 'XMS', 'MPK', 'MSF'], beside={'XMBM': 'MBM', 'XMS': 'MS'}, both_sides=('MPK',), half={'TBMS': 152.0}),
    yard_speed=[('TBM', 50.0)],
    # Two crossovers the map lacks, without which no full-length rake can be stabled (assumed; aerial pictures are too coarse to tell):
    # Egmore's coaching yard is joined only to the way to the short platforms 4, 5 and 8, and at Tambaram nothing leads from the Down
    # line, on which trains from the south end, to the platforms on the coach yard's side. (station, id, metres and lateral of each end)
    yard_crossovers=[('MS', 'Y0', (-535.0, -0.3), (-627.0, 6.2)), ('TBM', 'Y0', (-665.0, -5.9), (-575.0, -1.7))],
    # Yards where rakes stand between trains, from the mapped tracks (docs/chennai/map.md, "Yards"). `at`: where on `track` (lateral
    # there) the way in leaves a station road, metres from the station point; `ways`: the yard's tracks, kept as far as they lead
    # to one of `roads` (or the `neck`); `toward`: the way a rake runs into the roads.
    yards=[
        # Egmore's coaching yard at Chetpet, south of the station: the five roads that join at its north end, and three that join a track
        # whose north end the map leaves loose 40 m short of the way in, heading for it: joined to it (assumed).
        dict(station='MS', group='CY', name='Egmore coaching yard', stock='hauled+sets', at=-701.0, lat=1.8, toward=-1, turn=True, loose=((-787.0, 7.7), 1491784495, -757.0),
             ways=(1491784495, 1491784496), roads=(235814797, 235814800, 28295525, 235814791, 235814793, 235810833, 235810834, 209558560),
             # (Drawn straight from turnout to turnout, these two stay 2 to 3.7 m apart for 240 m: 4.2 m from 70 m on.)
             apart=[(235814797, 235814800, 4.2)], stand={235814797: 103.0, 235814800: 75.0, 235814793: 90.0}, onward={235814800: 28295523}, cut={235814793: -1500.0, 28295525: -1512.0, 209558560: -1575.0}),
        # Tambaram's EMU car shed, west of the suburban roads: nine of the ten roads that join at its south end, where road 1 leads in.
        # (Way 32254249's own road is drawn 1 m from road 1's track 850 m out: left out.)
        dict(station='TBM', group='ES', name='Tambaram EMU car shed', stock='emu', at=135.0, lat=-75.6, toward=1, turn=True, until=1221.0,
             apart=[(517545946, 551165442, 4.25)], stand={551165442: 59.0},
             ways=(517515620, 32254249), roads=(517545945, 551165444, 551165443, 551165442, 517545946, 517515620, 551165439, 517545949, 551165440)),
        # Tambaram's coach yard, east of the station: in and out by the neck beside the Up line.
        dict(station='TBM', group='CY', name='Tambaram coaching yard', stock='hauled+sets', at=753.0, lat=-0.3, toward=-1, neck=551165457, later=30.0,
             ways=(552901094, 552901099, 552901096, 551165457, 551165459, 552901092), roads=(552901091, 551165459, 552901092, 552901093)),
        # Beach: the siding between the two pairs.
        dict(station='MSB', group='SD', name='Chennai Beach siding', stock='emu', at=-205.0, lat=-34.3, toward=-1, turn=True, ways=(), roads=(217960168,), stand={217960168: 65.0}),
        # The one west of it, out of which a rake runs straight into the platform's western road.
        dict(station='MSB', group='SW', name='Chennai Beach western siding', stock='emu', at=-58.8, lat=-40.8, toward=-1, turn=True, over=(1529861878,), before=True, ways=(), roads=(217960163,), stand={217960163: 69.0}),
        # Chengalpattu: the siding south of the station, which a train that ends there runs on into.
        dict(station='CGL', group='SD', name='Chengalpattu siding', stock='units', at=-750.0, lat=8.7, toward=-1, ways=(), roads=(549325223,), stand={549325223: 51.0})],
    thirds=[], relief=[('chengalpattu_third', 39, 'CGL', 'SKL', 'T'), ('singaperumal_third', 40, 'SKL', 'GI', 'V'), ('guduvancheri_third', 41, 'GI', 'TBM', 'W')], stubs=[('chengalpattu_arakkonam', 38, 'CGL', 'RDY', 'VB', 'A', 'Kanchipuram, Arakkonam (single)')])


def smooth(x): x = np.clip(x, 0, 1); return x*x*(3-2*x)


def host_end(cfg):
    host = dl.read(LINES/f"{cfg['host']}.json")
    st = next(s for s in host['stations'] if s['code'] == cfg['host_station']); op = next(o for o in host['operations']['stations'] if o['code'] == cfg['host_station'])
    al = np.asarray(host['alignment']); ch = np.asarray(host['chainage'])
    if op.get('plan'): outer = abs(next(k[0] for t in op['plan']['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == op['plan']['outer']['RU'])-st['s'])
    else:   # (the Down line's outermost point; at an R end the Up line's is one crossover further)
        outer = pl.throat_extent(op['roads'], op['through'], ['L', 'R'])['R']+(0 if op['through'] else pl.kl_ladder(op['roads'][0]['offset'], op['roads'][1]['offset']))
    return host, st, al, ch, outer


def axis_from_host(cfg, C, nodes):
    """The mapped route from the join on: (points, other_s, height there, km there, the host's axis)."""
    host, st, al, ch, outer = host_end(cfg)
    other_s = round(st['s']+outer+STEM, 3); xz = al[:, [0, 2]]
    end = xz[-1]; t = xz[-1]-xz[-2]; t /= np.linalg.norm(t)
    def on_host(s):
        if s <= ch[-1]: return np.array([np.interp(s, ch, xz[:, 0]), np.interp(s, ch, xz[:, 1])])
        return end+t*(s-ch[-1])
    raw = pl.resample(C.polyline(nodes)); k = LineString(raw).project(Point(on_host(other_s)))
    raw = pl.resample(raw[int(np.searchsorted(pl.chain_of(raw), k)):])
    y = float(np.interp(other_s, ch, al[:, 1]))   # (Kerala.point: level beyond the last point)
    return raw, other_s, y, float(st['km'])+(other_s-st['s'])/1000, on_host


def onto_host(axis, on_host, other_s):
    c = pl.chain_of(axis); w = smooth(c/EASE_ON)[:, None]
    return np.array([on_host(other_s+s) if s < EASE_ON else q for s, q in zip(c, axis)])*(1-w)+axis*w


_new = [-100000]


def split_edge(C, a, b, q):
    """A new graph node at q on the mapped segment a-b."""
    _new[0] -= 1; n = _new[0]; P = C.points; P[n] = tuple(q); w = C.segments[min(a, b), max(a, b)]
    for u, v in ((a, b), (b, a)): C.graph[u] = [x for x in C.graph[u] if x[0] != v]
    for u in (a, b):
        d = math.dist(P[u], q)*(5.0 if w['tags'].get('service') else 1.0)
        C.graph[u].append((n, d)); C.graph[n].append((u, d)); C.segments[min(u, n), max(u, n)] = w
    return n


def tracks_abreast(C, p, t, reach=12.0):
    """The running tracks crossing the line through p square to the direction t: [(lateral, a, b, point)]."""
    P = C.points; n = np.array([-t[1], t[0]]); found = []
    for a in C.running:
        if math.dist(P[a], p) > 400: continue
        for b, _ in C.graph[a]:
            w = C.segments.get((min(a, b), max(a, b)))
            if w is None or w['tags'].get('service') or b not in P: continue
            fa = float(np.dot(np.subtract(P[a], p), t)); fb = float(np.dot(np.subtract(P[b], p), t))
            if fa == fb or fa*fb > 0: continue
            f = fa/(fa-fb); q = np.asarray(P[a])*(1-f)+np.asarray(P[b])*f; lat = float(np.dot(q-p, n))
            if abs(lat) < reach and all(abs(lat-x[0]) > 1 for x in found): found.append((lat, a, b, q))
    return sorted(found, key=lambda x: x[0])


def node_on(C, row):
    _, a, b, q = row
    for n in (a, b):
        if math.dist(q, C.points[n]) < .5: return n
    return split_edge(C, a, b, q)


def direction(axis, chain, s):
    t = np.subtract(dl.pl_point(axis, chain, s+1), dl.pl_point(axis, chain, s-1)); return t/np.linalg.norm(t)


def trace_right(C, anchors, right, clear=1300.0, step=2000.0):
    """The mapped route on the Up running line all the way: the shortest one, then again through a
    point on the Up track every `step` m of plain line, which is `right[code]` tracks to the right of
    the shortest route after station `code` (the shortest way changes tracks as it likes)."""
    nodes = cs.trace(C, anchors); R = dl.Route(C.polyline(nodes)); st = sorted((R.frame(s['point'])[0], c) for c, s in C.stations.items() if abs(R.frame(s['point'])[1]) < 150)
    first, last = (R.frame(C.stations[c]['point'])[0] for c in (anchors[0], anchors[-1])); out = [nodes[0]]; state = (None, nodes[0]); count = 0; passed = 0
    for s in np.arange(first+clear, last-clear, step):
        for x, c in st:
            if x <= s and c in right: count = right[c]
        if min(abs(x-s) for x, _ in st) < 700: continue
        p = R.xy(s); t = np.subtract(R.xy(s+2), R.xy(s-2)); t = t/np.linalg.norm(t); rows = tracks_abreast(C, np.array(p), t, 45.0)
        i = min(range(len(rows)), key=lambda k: abs(rows[k][0])); k = i+count
        if k >= len(rows) or rows[k][0]-rows[i][0] > 30: continue
        n = node_on(C, rows[k]); way = cs.search(C, state, {n}); out += way; state = (out[-2], out[-1]); passed += 1
    end = C.stations[anchors[-1]]['point']; near = C.tree.query(end)[0]+40; out += cs.search(C, state, {C.running[i] for i in C.tree.query_ball_point(end, near)})
    print(f'traced on the Up line through {passed} points', flush=True)
    return out


def join(C, a, b):
    """Two loose ends of the map as one track."""
    w = C.segments[next((min(a, m), max(a, m)) for m, _ in C.graph[a])]; d = math.dist(C.points[a], C.points[b])
    C.graph[a].append((b, d)); C.graph[b].append((a, d)); C.segments[min(a, b), max(a, b)] = w


def respace(C, way, beside, spacing, last):
    """The nodes of `way`, from its southern end to the node `last`, not nearer than `spacing` right of the way `beside`."""
    from shapely.strtree import STRtree
    W = {w['id']: w for w in C.rails}; axis = pl.resample(np.asarray(W[beside]['points'], float)); chain = pl.chain_of(axis); most = 0.0
    nodes = W[way]['nodes']; k = nodes.index(last); near = lambda n: math.dist(C.points[n], axis[0]); part = set(nodes[k:] if near(nodes[-1]) < near(nodes[0]) else nodes[:k+1])
    for m, n in enumerate(nodes):
        if n not in part: continue
        s, lat, t = pl.on_axis(axis, chain, C.points[n])
        if lat < spacing: C.points[n] = W[way]['points'][m] = [float(x) for x in np.asarray(C.points[n])+np.array([-t[1], t[0]])*(spacing-lat)]; most = max(most, spacing-lat)
    C.rail_lines = [LineString(w['points']) for w in C.rails]; C.rail_index = STRtree(C.rail_lines)
    print(f'way {way} moved to {spacing} m beside {beside}: {most:.1f} m at most', flush=True)


def spread(C, way, beside, spacing):
    """The nodes of `way` that lie 2.5 m to `spacing` off the way `beside`, on whichever side: `spacing` off it. Not its
    joints, nor where the two come together."""
    from shapely.strtree import STRtree
    W = {w['id']: w for w in C.rails}; axis = pl.resample(np.asarray(W[beside]['points'], float)); chain = pl.chain_of(axis); most = 0.0
    for m, n in enumerate(W[way]['nodes']):
        s, lat, t = pl.on_axis(axis, chain, C.points[n])
        if len(C.graph[n]) == 2 and 2.5 < abs(lat) < spacing and 5 < s < chain[-1]-5:
            C.points[n] = W[way]['points'][m] = [float(x) for x in np.asarray(C.points[n])+np.array([-t[1], t[0]])*np.sign(lat)*(spacing-abs(lat))]; most = max(most, spacing-abs(lat))
    C.rail_lines = [LineString(w['points']) for w in C.rails]; C.rail_index = STRtree(C.rail_lines)
    print(f'way {way} moved to {spacing} m beside {beside}: {most:.1f} m at most', flush=True)


def points_clear(op):
    """The points of crossovers added to a plan are clear from where the two tracks lie dl.APART from each other (8 m more for the
    points' own curve), not from the builder's flat 195 m; and a starting signal before them stands 10 m farther. With the flat
    distance a train waiting at its signal on Singaperumal Koil's road 4 shut the way round it, and stood for ever against the train
    that came off the third line and could go nowhere else."""
    plan = op['plan']; at = {k[2]: k for t in plan['tracks'] for k in t['knots'] if len(k) > 2}
    for c in plan['crossovers']:
        a, b = at[c['a']], at[c['b']]; far = abs(a[1]-b[1])
        if far < dl.APART: continue
        for n in (c['a'], c['b']): plan['clearance'].setdefault(n, min(195.0, math.ceil(abs(a[0]-b[0])*dl.APART/far+8)))
    for name, r in plan['roads'].items():
        for i, end in enumerate('ab'):
            if r[end] in plan['clearance'] and r[end][:2] in ('XL', 'XR'): r['signals'][i] = max(r['signals'][i], plan['clearance'][r[end]]+10.0)


def stand_clear(op, near=4.1, reach=320.0, farther={}, more={}, keep=()):
    """The signals at a road's two ends back to where the next track is `near` metres away: a train that waits at one
    stands in nobody's way (two EMUs side by side need 3.96 m, and a little more on a curve). `farther`: (road, end) to look farther along. (A plan's `clearance` only knows the track that leaves at the road's own last points.)"""
    plan = op['plan']; K = {k[2]: k for t in plan['tracks'] for k in t['knots'] if len(k) > 2}; shapes = []
    for t in plan['tracks']: k = np.array([q[:2] for q in t['knots']], float); shapes.append((t['id'], k[:, 0], k[:, 1]))
    for x in plan['crossovers']:
        a, b = sorted((K[x['a']][:2], K[x['b']][:2])); s = np.linspace(a[0], b[0], 21); shapes.append(('X'+x['id'], s, a[1]+(b[1]-a[1])*smooth((s-a[0])/max(1.0, b[0]-a[0]))))
    for name, r in plan['roads'].items():
        own = next(q for q in shapes if q[0] == r['track']); a, b = sorted((K[r['a']][0], K[r['b']][0]))
        for i, (end, way) in enumerate(((a, 1), (b, -1))):
            d = np.arange(0.0, farther.get((name, 'ab'[i]), min(reach, (b-a)*.45)), 2.5); s = end+way*d; y = np.interp(s, own[1], own[2]); far = 0.0
            for q in shapes:
                if q[0] == own[0]: continue
                on = (s >= q[1][0]) & (s <= q[1][-1]) & (np.abs(np.interp(s, q[1], q[2])-y) < near)
                if on.any(): far = max(far, float(d[on].max()))
            need = round(far+(11.0 if (name, 'ab'[i]) in farther else 8.0), 1)
            if (name, 'ab'[i]) in keep: continue
            need += more.get((name, 'ab'[i]), 0.0)
            if far > 0 and need > r['signals'][i]: print(f"  {op['code']} road {name}, {'south' if way > 0 else 'north'} end: signal {r['signals'][i]:.0f} -> {need:.0f} m from its points", flush=True); r['signals'][i] = need


def trace_onward(C, nodes, last, ways, before=1500.0):
    """`nodes` as far as `before` metres short of station `last`, then along each of `ways` in turn."""
    W = {w['id']: w for w in C.rails}; R = dl.Route(C.polyline(nodes)); s = R.frame(C.stations[last]['point'])[0]-before
    c = pl.chain_of(C.polyline(nodes)); out = nodes[:int(np.searchsorted(c, s))]; state = (out[-2], out[-1])
    for w in ways:
        seq = W[w]['nodes']; goal = seq[len(seq)//2]
        if goal in out[-3:]: continue
        way = cs.search(C, state, {goal}); out += way; state = (out[-2], out[-1])
    return out


def exits_of_thirds(cfg, C, axis, chain, at, codes, exits, paths):
    for tid, slot, a, b, tag in cfg['thirds']:
        if b not in codes: continue
        sa, sb = at[a]+cfg['plans'][a]['r_out'], at[b]-cfg['plans'][b]['l_out']
        assert sb-sa > 250, (tid, 'no room between the plans', sb-sa)
        ends = []
        for s in (sa, sb):
            rows = tracks_abreast(C, np.array(dl.pl_point(axis, chain, s)), direction(axis, chain, s))
            right = [r for r in rows if r[0] > 2.5]; assert right, (tid, 'no third track at', s, [r[0] for r in rows])
            ends.append(node_on(C, right[0]))
            print(f"{tid}: running tracks beside the axis at {s:.0f}: {[round(r[0], 1) for r in rows]}", flush=True)
        mid = C.path(C.points[ends[0]], C.points[ends[1]])
        exits[a, tag], exits[b, tag] = ends; paths[a, tag] = mid; paths[b, tag] = mid[::-1]


def exits_of_relief(cfg, C, axis, chain, at, codes, exits, paths):
    """Where a third line on the Down side (between two stations of the pair) leaves a plan: its own
    track abreast of the plan's end."""
    for lid, slot, a, b, tag in cfg.get('relief', []):
        for code, end in ((a, 'R'), (b, 'L')):
            if code not in codes or code not in cfg['plans']: continue
            pc = cfg['plans'][code]; s = at[code]+(pc['r_out'] if end == 'R' else -pc['l_out'])
            rows = tracks_abreast(C, np.array(dl.pl_point(axis, chain, s)), direction(axis, chain, s), 30.0)
            u = min(range(len(rows)), key=lambda k: abs(rows[k][0])); assert u >= 2, (lid, code, 'no third track', [r[0] for r in rows])
            n = node_on(C, rows[u-2]); other = C.stations[b if code == a else a]['point']; back = C.path(C.points[n], C.stations[code]['point']); out = C.path(C.points[n], other)
            exits[code, tag] = n; paths[code, tag] = back[::-1]+out[1:]
            if a in codes and b in codes and code == b: mid = [exits[a, tag]]+cs.search(C, (None, exits[a, tag]), {n}); assert mid[-1] == n; paths[a, tag] = mid; paths[b, tag] = mid[::-1]
            print(f"{lid}: at {code}'s {end} end, tracks {[round(r[0], 1) for r in rows]}, the third at {rows[u-2][0]:+.1f}", flush=True)


def exits_beside(cfg, C, axis, chain, at, codes, exits, paths):
    """A pair that runs on beside the main pair (Tambaram - Beach): its two tracks, named by their
    OSM ways, square to the axis at the plan's end."""
    for code, end, first, tag, ways in cfg.get('beside', []):
        if code not in codes: continue
        pc = cfg['plans'][code]; s = at[code]+(pc['r_out'] if end == 'R' else -pc['l_out'])
        rows = tracks_abreast(C, np.array(dl.pl_point(axis, chain, s)), direction(axis, chain, s), 45.0); there = {C.segments[min(r[1], r[2]), max(r[1], r[2])]['id']: r for r in rows}
        for lane, way in zip('DU', ways):
            assert way in there, (code, way, 'not at the plan end', {k: round(r[0], 1) for k, r in there.items()})
            n = node_on(C, there[way]); goals = {C.running[i] for i in C.tree.query_ball_point(C.stations[first]['point'], 60.0)}; fwd = cs.search(C, (None, n), goals);   # (its own track there)
            back = cs.search(C, (fwd[0], n), {C.nearest(C.stations[code]['point'])})
            exits[code, tag+lane] = n; paths[code, tag+lane] = back[::-1]+[n]+fwd
        print(f"{code} {end} end: tracks {[(k, round(r[0], 1)) for k, r in there.items()]}, the suburban pair on {ways}", flush=True)


def exits_of_double(C, axis, chain, at, code, first, d_tag, u_tag, exits, paths, clear=24.0):
    """A double line's own two tracks where they are clear of the main line, abreast of one another."""
    P = C.points; fr = lambda n: pl.on_axis(axis, chain, P[n])[:2]
    path = C.path(C.stations[code]['point'], C.stations[first]['point'])
    a = next(n for n in path if abs(fr(n)[0]-at[code]) < 1500 and abs(fr(n)[1]) > clear)
    i = path.index(a); t = np.subtract(P[path[i+1]], P[path[i-1]]); t /= np.linalg.norm(t)
    rows = tracks_abreast(C, np.array(P[a]), t, 9.0); assert len(rows) == 2, (code, first, 'not two tracks', [r[0] for r in rows])
    for row, tag in zip(rows, (d_tag, u_tag)):
        n = node_on(C, row); out = C.path(P[n], C.stations[first]['point']); back = C.path(P[n], C.stations[code]['point'])
        exits[code, tag] = n; paths[code, tag] = back[::-1]+out[1:]
    print(f"{code} - {first}: two tracks {rows[1][0]-rows[0][0]:.1f} m apart leave {fr(a)[0]-at[code]:.0f} m beyond the station point", flush=True)


def plan_ends(C, axis, chain, code, at_s, pc):
    """The Down and Up running lines square to the axis at a plan's two ends, as graph nodes."""
    out = {}
    for end, s in (('L', at_s-pc['l_out']), ('R', at_s+pc['r_out'])):
        rows = tracks_abreast(C, np.array(dl.pl_point(axis, chain, s)), direction(axis, chain, s), 15.0)
        u = min(rows, key=lambda r: abs(r[0])); d = min((r for r in rows if r[0] < u[0]-2.5), key=lambda r: abs(r[0]-u[0]+pc['spacing']), default=None)
        assert d, (code, end, 'one running track', [r[0] for r in rows])
        out[end+'D'], out[end+'U'] = node_on(C, d), node_on(C, u)
        print(f"{code} {end} end: running tracks {[round(r[0], 1) for r in rows]}, Down {d[0]:+.1f}, Up {u[0]:+.1f}", flush=True)
    return out


def rejoin(C, frm, was, to):
    """The mapped track from node `frm` on to `was` runs to `to` instead (a meeting laid nearer)."""
    w = C.segments.pop((min(frm, was), max(frm, was))); C.segments[min(frm, to), max(frm, to)] = w
    old = math.dist(C.points[frm], C.points[was]); cost = next(c for m, c in C.graph[frm] if m == was)/old*math.dist(C.points[frm], C.points[to])
    for n, m in ((frm, was), (was, frm)): C.graph[n] = [e for e in C.graph[n] if e[0] != m]
    C.graph[frm].append((to, cost)); C.graph[to].append((frm, cost))


def even_out(C, code, first, turnout, length, toe=0.0, sigma=20.0):
    """A branch curve drawn with a few uneven corners: from its `turnout` on for `length` m along the
    mean of the drawn line (Gaussian, `sigma` m), so that its curve is the drawn one's on average,
    with a point every 8 m. `toe`: the turnout that many metres earlier on the track it leaves,
    where the drawn curve, carried on, comes from (the map puts a turnout at the first corner)."""
    P = C.points; path = C.path(C.stations[code]['point'], C.stations[first]['point']); i = path.index(turnout)
    if toe:
        a, b = path[i-1], turnout; d = math.dist(P[a], P[b]); assert d > toe+5, (code, first, 'no room for the turnout', d)
        q = split_edge(C, a, b, np.asarray(P[b])+(np.asarray(P[a])-P[b])*toe/d); n = path[i+1]; w = C.segments.pop((min(b, n), max(b, n)))
        for u, v in ((b, n), (n, b)): C.graph[u] = [x for x in C.graph[u] if x[0] != v]
        d = math.dist(P[q], P[n]); C.graph[q].append((n, d)); C.graph[n].append((q, d)); C.segments[min(q, n), max(q, n)] = w; path = path[:i]+[q]+path[i+1:]
    c = pl.chain_of(np.array([P[n] for n in path[i:]], float)); k = int(np.searchsorted(c, length+5*sigma))
    if k < len(c) and c[k-1] < length+5*sigma-30:     # (the map's next point lies far on: one more where the evening ends)
        u, v = path[i+k-1], path[i+k]; q = split_edge(C, u, v, np.asarray(P[u])+(np.asarray(P[v])-P[u])*(length+5*sigma-c[k-1])/(c[k]-c[k-1])); path = path[:i+k]+[q]+path[i+k:]; c = np.insert(c, k, length+5*sigma); k += 1
    part = path[i:i+k]; c = c[:k]
    line = LineString([P[n] for n in part]); fine = np.arange(0, line.length, 2.0); xy = np.array([line.interpolate(x).coords[0] for x in fine])
    even = gaussian_filter1d(np.concatenate([2*xy[0]-xy[1:101][::-1], xy, 2*xy[-1]-xy[-101:-1][::-1]]), sigma/2.0, axis=0)[100:-100]; most = 0.0
    def on_even(x):
        f = min(1.0, max(0.0, (length-x)/(3*sigma))); q = np.array([np.interp(x, fine, even[:, m]) for m in (0, 1)]); return np.asarray(line.interpolate(x).coords[0])*(1-f)+q*f
    for n, x in list(zip(part, c))[1:]:
        q = on_even(x); most = max(most, math.dist(q, P[n])); P[n] = tuple(q)
    for a, b, x0, x1 in zip(part, part[1:], c, c[1:]):
        for x in np.linspace(x0, x1, int((x1-x0)//8)+1)[1:-1] if x1 <= length else []: a = split_edge(C, a, b, on_even(x))
    print(f'{code} - {first}: branch curve evened out, points moved {most:.1f} m at most, turnout {toe:.0f} m earlier', flush=True)


def slip(C, x, half=12.0):
    """A diamond crossing as a double slip: a plan holds no node with four tracks, so the two tracks
    that cross at a shallow angle share a piece of `half`*2 metres, a turnout at each end. It
    blocks the same trains as the diamond; the ways from one track to the other come with it."""
    p = np.array(C.points[x]); nb = [m for m, _ in C.graph[x]]; assert len(nb) == 4, (x, nb)
    far = [(np.array(C.points[m])-p)/np.linalg.norm(np.array(C.points[m])-p) for m in nb]; t = far[0]
    side = [1 if float(f@t) > 0 else -1 for f in far]; assert sum(side) == 0, (x, side)
    t = sum(f*s for f, s in zip(far, side)); t /= np.linalg.norm(t); w = C.segments[min(x, nb[0]), max(x, nb[0])]; ends = {}
    for s in (1, -1): _new[0] -= 1; ends[s] = _new[0]; C.points[ends[s]] = tuple(p+t*half*s); C.graph[ends[s]] = []
    for m, s in zip(nb, side):
        C.segments[min(m, ends[s]), max(m, ends[s])] = C.segments.pop((min(m, x), max(m, x))); d = math.dist(C.points[m], C.points[ends[s]])
        C.graph[m] = [e for e in C.graph[m] if e[0] != x]+[(ends[s], d)]; C.graph[ends[s]].append((m, d))
    a, b = ends[1], ends[-1]; C.segments[min(a, b), max(a, b)] = w; C.graph[a].append((b, 2*half)); C.graph[b].append((a, 2*half)); C.graph[x] = []


def build(cfg, upto=None):
    cs.setup(); dl.SWITCH, dl.LINE_ID = SWITCH, cfg['id']
    C = cs.corridor(); C.stations = {k: v for k, v in C.stations.items() if not k.startswith('?')}
    RA = dl._Rails(C); P = C.points; official = dl.read(OFFICIAL)['stations']
    kr.CACHE = DEM; dem = kr.Elevation(); pl.RUNNING.update(cfg['running'])
    for x in cfg.get('respace', []): respace(C, *x)
    for x in cfg.get('spread', []): spread(C, *x)
    for x in cfg.get('joins', []): join(C, *x)
    for x in cfg.get('rejoins', []): rejoin(C, *x)
    nodes = trace_right(C, cfg['anchors']+cfg['beyond'], cfg['right']) if cfg.get('right') else cs.trace(C, cfg['anchors']+cfg.get('beyond', []))
    if cfg.get('onward'): nodes = trace_onward(C, nodes, cfg['anchors'][-1], cfg['onward'])
    RR = dl.Route(C.polyline(nodes)); along = lambda c: RR.frame(C.stations[c]['point'])
    codes = [c for c in dl._station_list(C, RR) if abs(along(c)[1]) < 150 and along(c)[0] > along(cfg['host_station'])[0]+1000 and c not in cfg.get('not_open', ()) and c not in cfg.get('suburban_only', ())]
    codes = codes[:codes.index(cfg.get('last', cfg['anchors'][-1]))+1]
    if upto: codes = codes[:codes.index(upto)+1]
    print('stations', len(codes), ' '.join(codes), flush=True)
    for pc in cfg['plans'].values():
        for ends_ in pc.get('rejoin', []): rejoin(C, *ends_)
        for x in pc.get('slips', []): slip(C, x)
        for was, toward, m, frm in pc.get('earlier', []):      # (a turnout `m` metres nearer along its track)
            a = np.asarray(C.points[was], float); b_ = np.asarray(C.points[toward], float); rejoin(C, frm, was, split_edge(C, was, toward, a+(b_-a)*m/math.dist(a, b_)))
        for a_, b_ in pc.get('joins', []): join(C, a_, b_)
        for x in pc.get('even', []): even_out(C, *x)
    raw, other_s, y0, km0, on_host = axis_from_host(cfg, C, nodes)
    # (track beyond the last station for its portal, from the mapped line even where the route ends)
    last_at = LineString(raw).project(Point(C.stations[codes[-1]]['point'])); total = pl.chain_of(raw)
    linear = pl.resample(raw[:int(np.searchsorted(total, min(total[-1], last_at+dl.BEYOND+cfg['plans'].get(codes[-1], {}).get('r_out', 0))))+1])
    lchain = pl.chain_of(linear); lline = LineString(linear)
    at = {c: lline.project(Point(C.stations[c]['point'])) for c in codes}

    runs, _ = dl.stretches(C, RR); sp_raw = []; split_zone = []
    for sp in dl.splits_on(C, RR, runs, set(nodes)):
        a_, b_ = sorted((lline.project(Point(P[sp['nodes'][0]])), lline.project(Point(P[sp['nodes'][-1]]))))
        if b_ >= lchain[-1]-1 or any(at[c]-1500 < a_ < at[c]+1500 for c in cfg['plans'] if c in at): continue
        sp_raw.append(sp); split_zone.append((a_-300, b_+300))

    # ---- the axis on the right-hand running line (U)
    plans = {c: p for c, p in cfg['plans'].items() if c in codes}
    zones = [(at[c]-plans[c]['l_out']-100, at[c]+plans[c]['r_out']+100) if c in plans else (at[c]-700, at[c]+700) for c in codes]+split_zone
    shift = dl.u_shift(RA, linear, zones)
    if cfg.get('onward'): shift = shift*(1-smooth((lchain-at[cfg['anchors'][-1]])/300))      # (traced on the Up line itself from there on)
    axis = pl.apply_shift(linear, shift); T = pl.Transect(RA, axis); bumps = np.zeros(len(axis))
    for c in codes:
        if c in plans: continue      # (laid whole: its tracks lie where they lie beside the axis)
        cand = [t for t in T(at[c], dl.PAIR_WIDE+2)[0] if t['service'] == 'main' and t['parallel'] > .94]
        mains = sorted(t['offset'] for t in cand)
        pairs = [(abs(b-a-pl.SPACING)+.2*abs(b), b) for a, b in zip(mains, mains[1:]) if 3.0 <= b-a <= dl.PAIR_WIDE]
        u0 = min(pairs)[1] if pairs else min(mains, key=abs, default=0.0)
        given = [t['offset'] for t in cand if t['way'] == cfg['running'].get(c, {}).get('U')]
        if given: u0 = given[0]
        uway = next(t['way'] for t in cand if t['offset'] == u0) if cand else None
        near = np.where(np.abs(lchain-at[c]) < 900)[0]; meas = {}
        for i in near[::4]:
            hit = [t['offset'] for t in T(lchain[i], 40.0)[0] if t['way'] == uway]
            if hit: meas[i] = min(hit, key=lambda o: abs(o-u0))
        ks = np.array(sorted(meas)); want = np.interp(near, ks, [meas[k] for k in ks]) if meas else np.full(len(near), u0)
        w = smooth(np.clip(1-np.abs(lchain[near]-at[c])/900, 0, 1)*2.5); bumps[near] = bumps[near]*(1-w)+want*w
    axis = gaussian_filter1d(pl.apply_shift(axis, bumps), 8.0, axis=0, mode='nearest')
    for c, p in plans.items():
        # Through a station laid whole the axis is only what its tracks are measured from: where the
        # running line turns sharply it goes round more widely (roads 100 m aside bend with it).
        if not p.get('axis_wide'): continue
        lo, hi, sigma = p['axis_wide']; ac = pl.chain_of(axis); x0 = LineString(axis).project(Point(C.stations[c]['point']))
        w = smooth((ac-x0-lo)/200)*smooth((x0+hi-ac)/200); wide = gaussian_filter1d(axis, sigma/5.0, axis=0, mode='nearest')
        moved = np.linalg.norm(wide-axis, axis=1)*w; axis = pl.resample(axis+(wide-axis)*w[:, None]); lchain = pl.chain_of(axis)
        print(f'{c}: axis up to {moved.max():.1f} m off the running line; sharpest {np.abs(pl.radii(axis[(lchain > x0+lo) & (lchain < x0+hi)])).min():.0f} m', flush=True)
    axis = onto_host(axis, on_host, other_s); chain = pl.chain_of(axis); line = LineString(axis)
    at = {c: line.project(Point(C.stations[c]['point'])) for c in codes}; centred = {}
    for c in codes:
        mid = dl.platform_centre(C, axis, chain, c, at[c])
        if mid is not None and abs(mid-at[c]) > 25: centred[c] = round(mid-at[c], 1); at[c] = mid
    print('centred on their mapped platforms (m):', centred, flush=True)
    # A platform the map does not draw is assumed 600 m long; it cannot lie across a level crossing. Where one would, the station is
    # moved along until its platform ends before the crossing, on the side where the map has the station.
    gates = [line.project(Point(n['point'])) for n in C.d['nodes'] if n['tags'].get('railway') == 'level_crossing' and line.distance(Point(n['point'])) < 15]; moved = {}; under = {}
    for c in codes:
        if c in plans or c in cfg.get('gates_stay', ()): continue
        lo = max((g for g in gates if g < at[c]), default=-math.inf); hi = min((g for g in gates if g > at[c]), default=math.inf)
        h = HALT_HALF if at[c] > at.get(cfg.get('dense_after'), math.inf) and c not in cfg.get('long_halts', ()) else PLATFORM_HALF
        if lo < at[c]-h-1 and hi > at[c]+h+1: continue
        if hi-lo < 2*h+4: under[c] = [round(g-at[c]) for g in (lo, hi)]; continue
        room = min(12.0, (hi-lo)/2-h); mid = min(max(at[c], lo+h+room), hi-h-room); moved[c] = round(mid-at[c], 1); at[c] = mid
    print('moved clear of level crossings (m):', moved, '; no room between two crossings:', under, flush=True)
    T = pl.Transect(RA, axis)
    print(f'plan length {chain[-1]/1000:.3f} km; largest shift {np.abs(shift+bumps).max():.1f} m; joins {cfg["host"]} at {other_s:.1f}', flush=True)
    rail, ground = pl.rail_profile(axis, dem, cap=dl.GRADE_CAP, pins=((0, y0), (20, y0)))
    covered = float(np.mean(ground != 0)); grade = np.diff(rail)/np.maximum(np.diff(chain), 1e-6)
    print(f'rail {rail.min():.1f}..{rail.max():.1f} m; steepest {np.abs(grade).max()*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)

    exits = {}; paths = {}
    exits_of_thirds(cfg, C, axis, chain, at, codes, exits, paths); exits_of_relief(cfg, C, axis, chain, at, codes, exits, paths); exits_beside(cfg, C, axis, chain, at, codes, exits, paths)
    for x in cfg['stubs']:
        if x[2] in codes and len(x[5]) == 2 and (x[2], x[5]) not in exits: exits_of_double(C, axis, chain, at, x[2], x[3], x[5][0]+'D', x[5][0]+'U', exits, paths)

    # ---- stations
    b_ways = set().union(*[set(sp['ways_all']) for sp in sp_raw]) if sp_raw else set(); third_ways = set(cfg.get('third_ways', ()))
    stations = []; operations = []; signs = {}; throat_out = {}; down_lateral = {}
    for code in codes:
        s_ = C.stations[code]; d = line.distance(Point(s_['point'])); assert d < 150, (code, d)
        tags = s_['tags']; name = s_['name'] or code; local = tags.get('name:ta', ''); km = round(km0+at[code]/1000, 3); platforms = cfg['platforms'].get(code, 2)
        draft = not local and bool(official.get(code, {}).get('name_ta')) or 'name:ta' in cs.NAMES.get(code, {}); local = local or official.get(code, {}).get('name_ta', '')
        mains = [t for t in T(at[code], 40.0)[0] if t['service'] == 'main' and t['parallel'] > .94]
        u_t = min(mains, key=lambda t: abs(t['offset']))
        d_t = sorted([t for t in mains if -dl.PAIR_WIDE < t['offset']-u_t['offset'] < -3.0], key=lambda t: abs(t['offset']-u_t['offset']+pl.SPACING))
        roads, goods, info = pl.station_roads(T, code, at[code], platforms, b_ways | (set() if code in plans else third_ways) | ({d_t[0]['way']} if d_t and code not in pl.RUNNING else set()), plans.get(code, {}).get('reach', 60))
        if code not in plans and any(q['osm_way'] in third_ways for q in roads):
            # The third line runs past: a line of its own, no road of this station.
            roads = [q for q in roads if q['osm_way'] not in third_ways]
            for i, q in enumerate(roads): q['road'] = i+1
        given = plans.get(code, {}).get('faces') or cfg.get('faces', {}).get(code)
        if given:
            # Which side of which mapped track a platform stands (assumed: none is mapped there).
            for q in roads:
                side = given.get(q['osm_way'], 0); q.pop('platform_sides', None)
                if isinstance(side, tuple): q['platform_sides'] = list(side); side = side[0]
                q.update(platform_side=side, platform_width=3.43 if side else 0.0, evidence=q['evidence'].split('; platform')[0]+('; platform assumed where the tracks leave room for the published count' if side else ''))
            count = sum(len(v) if isinstance(v, tuple) else 1 for v in given.values())
            info.update(faces=count, reconstructed_faces=sorted(given)); assert count == platforms and len(given) == sum(q['platform_side'] != 0 for q in roads), (code, given, [q['osm_way'] for q in roads])
        beside_ = plans.get(code, {}).get('islands', {})
        if beside_:
            # Platforms mapped short of the station point, where the cross-section does not see them: read from their outlines.
            for q in roads:
                if q['osm_way'] in beside_: q.pop('platform_sides', None); q.update(platform_side=beside_[q['osm_way']], platform_width=3.43, evidence=q['evidence'].split('; platform')[0]+'; platform OSM, short of the station point')
            assert set(beside_) <= {q['osm_way'] for q in roads}, code
            info['mapped_faces'] += len(beside_); info['faces'] = sum(q['platform_side'] != 0 for q in roads); info['reconstructed_faces'] = [w for w in info['reconstructed_faces'] if w not in beside_]
        dl.lane_faces(roads, info); mapped_end = {}
        if code in plans:
            pc = plans[code]
            for r in roads: r['offset'] = round(r['offset']+info['u_shift'], 2)
            ex = {**pc.get('exits', {}), **{t: n for (c, t), n in exits.items() if c == code}}; brs = [b for b in pc['branches'] if b[0] in ex or b[2] in C.stations]
            for tag, _, _ in brs:
                dl.PLAN_BRANCH_LINES[code, tag] = ([x[0] for x in cfg['thirds']+cfg.get('relief', []) if tag == x[4] and code in x[2:4]]
                    + [x[0] for x in cfg['stubs'] if x[2] == code and x[5][0] == tag[0] and len(x[5]) == len(tag)]
                    + ([cfg['suburban']['id']] if cfg.get('suburban') and len(tag) == 2 and tag[0] in cfg['suburban']['tags'] else []))[0]
            if os.environ.get('CHENNAI_ONLY') and code not in os.environ['CHENNAI_ONLY'].split(','): continue   # (to look at one station)
            ends = plan_ends(C, axis, chain, code, at[code], pc)
            near = slice(max(0, int(np.searchsorted(chain, at[code]-9000))), int(np.searchsorted(chain, at[code]+9000)))   # (the whole axis is slow to measure from)
            # (Its yards are no way through a station: one the map joins at both ends, or a siding whose dead end lies near a running track.)
            shut = {w for y in cfg.get('yards', []) if y['station'] == code for w in y['ways']+y['roads']+((y['neck'],) if y.get('neck') else ())}; away = [(a, b) for (a, b), g in C.segments.items() if g['id'] in shut]; put_back = []
            for a, b in away:
                for n, m in ((a, b), (b, a)): put_back += [(n, x) for x in C.graph[n] if x[0] == m]; C.graph[n] = [x for x in C.graph[n] if x[0] != m]
            plan, tails, kept = dl.station_plan(C, axis[near], chain[near], code, at[code], roads, pc['l_out'], pc['r_out'], brs, pc['spacing'], paths={t: p for (c, t), p in paths.items() if c == code}, exits=ex, limits=pc.get('limits'), ends=ends, add_pairs=pc.get('add_crossovers', False), links=pc.get('links', ()), bays=pc.get('bays', ()), as_apart=True)
            for n, x in put_back: C.graph[n].append(x)
            if pc.get('crossover_radius'): plan['crossover_radius'] = pc['crossover_radius']   # (the tracks they join are not parallel)
            if pc.get('crossover_radii'): plan['crossover_radii'] = pc['crossover_radii']
            for t in plan['tracks']:
                for n, v in t.get('line_end', {}).items():
                    if len(n) == 4: v[1] = n[-1]
            roads = kept; mapped_end = dict(plan=plan)
            for q in roads:
                if q['osm_way'] in pc.get('stands_back', ()): q['stands_back'] = True     # (sim/berth_clearance.gd passes)
            for tag, end, first in brs: dl.THROAT_INFO.setdefault(code, {})[first] = dict(end=end, tag=tag, plan=True, start=tails[tag][1][0], node=tails[tag][0], first=first, tail=tails[tag][1])
            print(f"{code} laid whole as mapped: {len(plan['tracks'])} tracks, {len(plan['crossovers'])} crossovers, roads {sorted(plan['roads'], key=int)} (left out {plan['roads_left_out']}); "
                  f"added {plan['added_crossovers']}; no way for {plan['missing_ways']}", flush=True)
        through = len(roads) <= 2; throat_out[code] = pl.throat_extent(roads, through, ['L', 'R'])
        down_lateral[code] = next(float(r['offset']) for r in roads if r['lane'] == 'D' and r['service'] == 'main')
        klass = 'large' if code in cfg['large'] else ('halt' if s_['kind'] == 'halt' or through else 'roadside')
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s_['id'], lon=s_['ll'][0], lat=s_['ll'][1], s=round(at[code], 3), distance=round(d, 2),
            point=[float(x) for x in s_['point']], height=round(float(np.interp(at[code], chain, rail)), 2), km=km, km_from_beach_official=official.get(code, {}).get('official_km'),
            osm_kind=s_['kind'], halt=through, major=code in cfg['large'], line=cfg['id'], state='TN', **{'class': klass}))
        for (c, n), ends_ in cfg.get('signals_in', {}).items():     # (metres from the road's ends; read by _platform_roads)
            if c == code: next(q for q in roads if q['road'] == n)['signals'] = ends_
        operations.append(dict(code=code, through=through, roads=roads, goods_lines=goods, passenger_open=True, **mapped_end, **(dict(half_m=HALT_HALF) if through and code not in cfg.get('long_halts', ()) and at[code] > at.get(cfg.get('dense_after'), math.inf) else {}), register_platforms=platforms,
            register_code=code, register_name=name, register_km=round(km, 2), mapped_platform_faces=info['mapped_faces'], platform_faces=info['faces'],
            reconstructed_faces=info['reconstructed_faces'], osm_transect=info['transect'],
            source='OSM 2026-10-01 cross-section at the station (palakkad_line.station_roads)' + ('' if code in cfg['platforms'] else '; two platforms assumed'),
            geometry_scope='Road offsets and sides from the mapped tracks; throats reconstructed unless `plan`; road numbers are game IDs, not official platform numbers.'))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=tags.get('name:hi', ''), display_code=code, script='Tamil', hindi_checked=False, **(dict(local_name_draft=True) if draft else {}))
        print(f"{code:5} {at[code]/1000:8.3f} km  faces mapped {info['mapped_faces']} total {info['faces']}  " +
            ' '.join(f"{r['road']}:{r['lane']}{'M' if r['service'] == 'main' else 'L'}{r['offset']:+.1f}{'P' if r['platform_side'] or r.get('platform_sides') else ''}" for r in roads) + f"  h {stations[-1]['height']:.0f}", flush=True)
    order = [s['code'] for s in stations]
    assert all(a['s'] < b['s'] for a, b in zip(stations, stations[1:])), order
    assert len(sp_raw) <= len(cfg['split_slots']), ('more splits than slots', len(sp_raw))
    splits = [one_split(C, RA, dem, axis, chain, rail, line, at, order, throat_out, down_lateral, sp, slot) for sp, slot in zip(sp_raw, cfg['split_slots'])]

    # ---- sections
    by = {(x['a'], x['b']): x for x in splits}; sections = []; short = {o['code'] for o in operations if 'half_m' in o}
    half = lambda c: HALT_HALF if c in short else 500
    for a, b in zip([cfg['host_station']]+order, order):
        start = 0.0 if a == cfg['host_station'] else at[a]+half(a); end = at[b]-half(b); offs = []
        for s in np.arange(max(start, EASE_ON), max(end, start+1), 100.0):
            if any(x['diverge_s'] <= s <= x['converge_s'] for x in splits): continue
            left = [t['offset'] for t in T(s, dl.PAIR_WIDE+2)[0] if t['service'] == 'main' and -dl.PAIR_WIDE < t['offset'] < -3.0 and t['parallel'] > .97]
            if left: offs.append(max(left))
        spacing = round(float(-np.median(offs)), 2) if offs else pl.SPACING
        sec = dict(a=a, b=b, start=round(start, 3), end=round(end, 3), tracks=2, parallel_offset=-spacing, down_offset=-spacing, up_offset=0, line=cfg['id'], measured_spacing_m=spacing if offs else None)
        if at[b] > at.get(cfg.get('dense_after'), math.inf): sec.update(block_m=THIRD_BLOCK, block_note=BLOCK_NOTE)
        if (a, b) in by:
            x = by[a, b]; sec.update(split=dict(lane='D', slot=x['slot'], diverge_s=x['diverge_s'], converge_s=x['converge_s']), note='Two single lines: U on this axis, D on its own mapped alignment (splits).')
        sections.append(sec)

    spans, bridges = pl.spans_on(RA, nodes, line); lcs = level_crossings(C, line, splits)
    junction = dict(end='start', station=cfg['host_station'], throat='R', kind='continues', other_s=other_s, other_lateral=0.0, heading=1, tag='C', single=False,
        note=f"The host line ends in a portal beyond {cfg['host_station']}; with this line built the two tracks run on instead: {STEM:.0f} m from the station's outermost points along its own straight end, then this axis.")
    result = dict(id=cfg['id'], name=cfg['name'], slot=cfg['slot'], switch=SWITCH, requires=[cfg['host']], companions=[], length_m=round(float(chain[-1]), 3), source=C.d['source'], source_snapshot='2026-10-01',
        speed_zones=[dict(start=round(at[c]-plans[c]['l_out'], 1), end=round(at[c]+plans[c]['r_out'], 1), limit=v, source='The yard: assumed, docs/chennai/map.md') for c, v in cfg.get('yard_speed', []) if c in plans],
        line_speed_kmh=cfg['line_speed_kmh'], line_speed_note='No speed is mapped; as line A until a published one is taken.',
        lanes=dict(D='towards Chennai, increasing chainage', U='towards Tamaraipadi', note='Game lanes, left-hand running.'),
        junctions=[junction], terminus=dict(kind='portal', station=order[-1], end='R', beyond_m=dl.BEYOND, portal_s=round(float(chain[-1]), 3), depot=False, toward='the next stage towards Chennai'),
        depots=[dict(station=c) for c in cfg['depots'] if c in order], splits=splits, stations=stations, sections=sections, spans=spans, bridges=bridges,
        curves=pl.curves(axis, chain, 110), gradients=pl.gradients(rail, chain), level_crossings=lcs, operations=dict(stations=operations), signs=signs,
        profile=dict(method='SRTM GL1 25th percentile over 400 m, 225 m Gaussian, +1.2 m, grade-limited; pinned to the host line at the join', grade_cap=dl.GRADE_CAP, steepest=round(float(np.abs(grade).max()), 5), terrain_coverage=round(covered, 3)),
        reconstruction=dict(axis=f"The mapped track (OSM), laterally shifted onto the right-hand running line (U), 40 m plan smoothing; the first {EASE_ON:.0f} m go over from the host's straight end. Not surveyed."),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(axis, rail)], chainage=[round(float(s), 3) for s in chain], attribution=ATTRIBUTION)
    problems = dl.check(result)
    for p in problems: print('CHECK:', p, flush=True)
    assert not [p for p in problems if p.startswith('ERROR')], 'self-check failed'
    companions = [third_line(cfg, C, result, x, paths) for x in cfg['thirds']+cfg.get('relief', []) if x[3] in codes and x[2] in cfg['plans'] and x[3] in cfg['plans']]
    if cfg.get('suburban') and cfg['suburban']['b'] in codes: companions.append(suburban(cfg, C, RA, result, paths, exits))
    dl.STUB_LINES = [x for x in cfg['stubs'] if x[2] in codes]; dl.DOUBLE_STUBS = {x[0] for x in cfg['stubs'] if len(x[5]) == 2}
    built, skipped = dl.stubs(result, C, RA); assert not skipped, skipped
    for x in dl.STUB_LINES:
        if len(x[5]) == 2: double_end(result, x[0], x[2], x[5][0]+'D', x[5][0]+'U')
        if x[0] in cfg.get('temporary', ()):
            f = dl.read(LINES/f'{x[0]}.json'); t = f['terminus']
            f.update(temporary=True, temporary_note='A stand-in so that the station it leaves can be laid whole: ends at buffers, no portal, no trains. The real line takes its place.', terminus=dict(kind='buffer', station=t['station'], end='R', buffer_m=300.0))
            kr.write_json(LINES/f'{x[0]}.json', f)
    result['companions'] = companions+built+[x for x in cfg.get('more', []) if (LINES/f'{x}.json').exists()]
    lines = {p.stem: dl.read(p) for p in LINES.glob('*.json')}; lines[cfg['id']] = result
    ej.EASE_RADIUS = EASE_RADIUS; ej.DENSE_SLOPE = .4; ej.BOUNDED, ej.ALONG = True, 3e5; ends_apart(result, lines, companions); frame_ends(result, lines); ej.ease(result, lines); widen(result, lines, {k: v['wide_rounds'] for k, v in cfg['plans'].items() if 'wide_rounds' in v}); third_after(cfg, result, companions)
    if cfg.get('yards') and not os.environ.get('NO_YARDS'): result['yards'] = yards(cfg, C, result)
    for o in result['operations']['stations']:
        if 'plan' in o: o['plan']['clearance'].update(cfg['plans'][o['code']].get('clear', {}))
        if 'plan' in o and (cfg.get('spread') or cfg.get('stand_clear')): points_clear(o); stand_clear(o, farther=cfg['plans'][o['code']].get('farther', {}), more=cfg['plans'][o['code']].get('stand_more', {}), keep=cfg['plans'][o['code']].get('stand_keep', ()))
    kr.write_json(LINES/f"{cfg['id']}.json", result)
    print(f"wrote {cfg['id']}.json: {chain[-1]/1000:.3f} km, {len(stations)} stations, {len(splits)} splits, {len(bridges)} bridges, {len(lcs)} level crossings; with {result['companions']}", flush=True)
    return result


WIDTH = 4.3      # metres between two tracks of a station: two EMUs side by side, 3.66 m wide, need 3.96


# Where tracks pass each other nearer than 2.9 m without meeting, and are not taken for a pair of points (roads 7 and 8 there: 2.87 m).
# Elsewhere every such place is at points.
PASS_BY = ('VM',)


def too_near(plan, width=WIDTH, pass_by=False):
    """Where two of a plan's tracks run side by side nearer than WIDTH for longer than their points need: [track, track, s, distance], every 5 m."""
    T = [(t['id'], np.array([k[:2] for k in t['knots']], float)) for t in plan['tracks']]; out = []
    for i, (a, A) in enumerate(T):
        for b, B in T[i+1:]:
            lo, hi = max(A[0, 0], B[0, 0]), min(A[-1, 0], B[-1, 0])
            if hi-lo < 30: continue
            g = np.arange(lo, hi, 5.0); d = np.interp(g, B[:, 0], B[:, 1])-np.interp(g, A[:, 0], A[:, 1])
            low = np.r_[False, np.abs(d) <= 2.9, False]; joined = np.zeros(len(g), bool)
            for s0, s1 in zip(np.nonzero(low[1:] & ~low[:-1])[0], np.nonzero(~low[1:] & low[:-1])[0]): joined[s0:s1] = not pass_by or np.abs(d[s0:s1]).min() < 1.5
            near = np.r_[False, ~joined & (np.abs(d) < width-.05), False]
            for s0, s1 in zip(np.nonzero(near[1:] & ~near[:-1])[0], np.nonzero(~near[1:] & near[:-1])[0]):
                meets = [k for k in (s0-1, s1) if 0 <= k < len(g) and joined[k]]     # (towards points: the first 25 m are theirs)
                rows = [(a, b, float(g[k]), float(d[k])) for k in range(s0, s1) if all(abs(k-m) > 5 for m in meets)]
                if len(rows) > 4: out.append(rows)     # (20 m and more)
    return out


def ends_apart(result, lines, companions):
    """Two lines that leave a plan side by side WIDTH apart from its end on: the western one is moved, over the plan's last
    150 m and, if it is a line of its own, over that line's first 60 m (from where on `beside` keeps it so)."""
    axis = np.asarray(result['alignment'])[:, [0, 2]]; chain = np.asarray(result['chainage']); done = set()
    for o in result['operations']['stations']:
        plan = o.get('plan')
        for e in (0, -1) if plan else ():
            far = (min if e == 0 else max)(t['knots'][e][0] for t in plan['tracks']); row = sorted((t for t in plan['tracks'] if abs(t['knots'][e][0]-far) < 1), key=lambda t: -t['knots'][e][1])
            for east, west in zip(row, row[1:]):
                lack = WIDTH-(east['knots'][e][1]-west['knots'][e][1]); name = west['knots'][e][2]
                if not .02 < lack < WIDTH-2.9: continue
                lid, lane = west.get('line_end', {}).get(name, (None, None))
                if lid is not None and lid not in companions: print(f"  {o['code']}: {lid} leaves {WIDTH-lack:.2f} m from the next track; not made here, left"); continue
                for k in west['knots']: k[1] = round(k[1]-lack*float(1-smooth(abs(k[0]-far)/150)), 3)
                print(f"WIDE {o['code']} plan end {'south' if e == 0 else 'north'}, {name} ({lid or result['id']}): {WIDTH-lack:.2f} -> {WIDTH:.2f} m from the track east of it", flush=True)
                if lid is None or (lid, e) in done: continue
                done.add((lid, e)); f = lines[lid]; pts = np.asarray(f['alignment'], float); j = next(j for j in f['junctions'] if j['station'] == o['code'] and name in j['nodes'].values()); back = slice(None, None, -1) if j['end'] == 'end' else slice(None)
                q = pts[back][:, [0, 2]]; c = pl.chain_of(q)
                for i in range(int(np.searchsorted(c, 60.0))):
                    s = pl.on_axis(axis, chain, q[i])[0]; n = beside_axis(axis, chain, s, 1.0)-dl.pl_point(axis, chain, s); q[i] -= n*lack*float(1-smooth(c[i]/60))
                pts[back] = np.stack([q[:, 0], pts[back][:, 1], q[:, 1]], 1); f['alignment'] = np.round(pts, 3).tolist()
                kr.write_json(LINES/f'{lid}.json', f)


def widen(result, lines, more={}):
    """The tracks of the stations laid whole WIDTH apart where they run side by side: moved by decimetres, and eased again.
    `more`: stations where trains meet on a sharp curve and swing out: so many rounds more, for a decimetre more."""
    for o in result['operations']['stations']:
        plan = o.get('plan')
        if not plan: continue
        eased = dict(plan.get('eased', {})); was = {t['id']: np.array([k[:2] for k in t['knots']], float) for t in plan['tracks']}; first = too_near(plan, pass_by=o['code'] in PASS_BY)
        for step in range(3+more.get(o['code'], 0)):
            ej.EASE_RADIUS = EASE_RADIUS*1.15; ej.WIDE = 30.0 if step < 3 else 150.0; width = WIDTH if step < 3 else WIDTH+.1; rows = too_near(plan, width, o['code'] in PASS_BY)     # (a little gentler than the first time: bends add up)
            if not rows: break
            plan['apart'] = [[a, b, s, math.copysign(width, d)] for r in rows for a, b, s, d in r]
            ej.ease(dict(result, operations=dict(stations=[o])), lines); plan.pop('apart')
        ej.EASE_RADIUS = EASE_RADIUS
        if eased: plan['eased'] = eased
        for r in first:
            a, b = r[0][:2]; gap = lambda K: min(abs(np.interp(q[2], K[b][:, 0], K[b][:, 1])-np.interp(q[2], K[a][:, 0], K[a][:, 1])) for q in r)
            now = {t['id']: np.array([k[:2] for k in t['knots']], float) for t in plan['tracks']}; s = np.arange(r[0][2]-60, r[-1][2]+60, 5.0)
            moved = {x: round(float(np.abs(np.interp(s, now[x][:, 0], now[x][:, 1])-np.interp(s, was[x][:, 0], was[x][:, 1])).max()), 2) for x in (a, b)}
            at0 = next(x['s'] for x in result['stations'] if x['code'] == o['code']); road = lambda x: next((n for n, q in plan['roads'].items() if q['track'] == x), '-')
            print(f"WIDE {o['code']} tracks {a} (road {road(a)}) and {b} (road {road(b)}), {r[0][2]-at0:.0f} to {r[-1][2]-at0:.0f} m: {gap(was):.2f} -> {gap(now):.2f} m apart, moved {moved}", flush=True)


def beside_axis(axis, chain, s, lat):
    a, b = (dl.pl_point(axis, chain, s+d) for d in (-2.0, 2.0)); t = (b-a)/np.linalg.norm(b-a)
    return dl.pl_point(axis, chain, s)+lat*np.array([-t[1], t[0]])


def yard_tree(C, spec, root_xz, fr, code_s):
    """The yard's mapped tracks as a tree from the node where they leave the station: [(parent, child, way, points)], each edge
    from a turnout to the next (or to a road's far end). Tracks that lead to none of its roads are left off."""
    use = set(spec['ways']) | set(spec.get('over', ())) | set(spec['roads']) | ({spec['neck']} if spec.get('neck') else set()); adj = {}
    for (a, b), g in C.segments.items():
        stop = spec.get('cut', {}).get(g['id'])
        if stop is not None and min((fr(C.points[n])[0]-code_s-stop)*spec['toward'] for n in (a, b)) > 0: continue     # (past the road's end)
        if g['id'] in use and any(x[0] == b for x in C.graph[a]): adj.setdefault(a, []).append((b, g['id'])); adj.setdefault(b, []).append((a, g['id']))
    root = min(adj, key=lambda n: math.dist(C.points[n], root_xz)); assert math.dist(C.points[root], root_xz) < 25, (spec['name'], math.dist(C.points[root], root_xz))
    # Shortest way to each node; a segment on none of them closes a loop, and the road on it ends there.
    dist = {root: 0.0}; back = {}; heap = [(0.0, root)]
    while heap:
        d, n = heapq.heappop(heap)
        if d > dist[n]: continue
        for m, w in adj[n]:
            e = d+math.dist(C.points[n], C.points[m])
            if e < dist.get(m, math.inf)-1e-6: dist[m] = e; back[m] = (n, w); heapq.heappush(heap, (e, m))
    kids = {}
    for m, (n, w) in back.items(): kids.setdefault(n, []).append((m, w))
    edges = []
    def walk(parent, first, way):
        pts = [parent, first]; ways = {way}
        while len(kids.get(pts[-1], [])) == 1: m, w = kids[pts[-1]][0]; pts.append(m); ways.add(w)
        below = [walk(pts[-1], m, w) for m, w in kids.get(pts[-1], [])]; mine = len(edges)
        edges.append(dict(a=parent, b=pts[-1], ways=ways, last=way if len(ways) == 1 else back[pts[-1]][1], pts=[C.points[n] for n in pts], leaf=not below)); return mine
    for m, w in kids.get(root, []): walk(root, m, w)
    return root, edges


def yards(cfg, C, result):
    """`yards` of the line's file (kerala_coast.gd _yard and _shunt_yard) from cfg['yards'], and the points where they leave the station
    as nodes of its plan. A road the map joins at both ends is a dead end here, cut short where another track comes near."""
    from shapely.geometry import LineString as L, Point as Q
    axis = np.asarray(result['alignment'], float)[:, [0, 2]]; chain = np.asarray(result['chainage'], float); rail = np.asarray(result['alignment'], float)[:, 1]
    at = {s['code']: s['s'] for s in result['stations']}; out = []; near = 3.75; laid = {}
    for code, xid, *two in cfg.get('yard_crossovers', []):
        if code not in at: continue
        plan = next(o['plan'] for o in result['operations']['stations'] if o['code'] == code); ends = []
        for i, (ds, lat) in enumerate(two):
            s = at[code]+ds; tid, lat0 = track_at(plan, s, lat); ends.append(xid+'ab'[i]); put_knot(plan, tid, ends[-1], s, lat0); plan['clearance'][ends[-1]] = 70.0; two[i] = (s, lat0)
        plan['crossovers'].append(dict(id=xid, a=ends[0], b=ends[1])); plan['added_crossovers'].append(xid)
        print(f"{code}: crossover {xid} added, {abs(two[0][0]-two[1][0]):.0f} m long for {abs(two[0][1]-two[1][1]):.1f} m between the tracks", flush=True)
    for spec in cfg.get('yards', []):
        code = spec['station']
        if code not in at: continue
        plan = next(o['plan'] for o in result['operations']['stations'] if o['code'] == code); s0 = at[code]+spec['at']; m = slice(int(np.searchsorted(chain, at[code]-3000)), int(np.searchsorted(chain, at[code]+3000)))
        fr = lambda p: pl.on_axis(axis[m], chain[m], p)[:2]
        shape = {t['id']: np.array([k[:2] for k in t['knots']], float) for t in plan['tracks']}
        tid, lat0 = track_at(plan, s0, spec['lat'])
        name = 'Y'+spec['group']; put_knot(plan, tid, name, s0, lat0); xz = lambda s, lat: beside_axis(axis[m], chain[m], s, lat)
        if spec.get('loose'):     # (a loose end, the way it heads for, and where it meets that way)
            (ds, lat), way, there = spec['loose']; end = min((n for n in C.points if len(C.graph[n]) == 1), key=lambda n: math.dist(C.points[n], xz(at[code]+ds, lat)))
            a, b = next((a, b) for (a, b), g in C.segments.items() if g['id'] == way and b in [x[0] for x in C.graph[a]] and (fr(C.points[a])[0]-at[code]-there)*(fr(C.points[b])[0]-at[code]-there) < 0)
            u = (at[code]+there-fr(C.points[a])[0])/(fr(C.points[b])[0]-fr(C.points[a])[0]); new = split_edge(C, a, b, np.asarray(C.points[a])*(1-u)+np.asarray(C.points[b])*u); join(C, end, new)
            print(f"  {spec['name']}: a loose end joined over {math.dist(C.points[end], C.points[new]):.0f} m", flush=True)
        by_ends = {frozenset((tuple(C.points[a]), tuple(C.points[b]))): g['id'] for (a, b), g in C.segments.items()}
        root, tree = yard_tree(C, spec, xz(s0, lat0), fr, at[code])
        roads = [e for e in tree if e['leaf'] and e['last'] in spec['roads']]; neck = [e for e in tree if e['leaf'] and spec.get('neck') in e['ways'] and e not in roads]
        # (The neck is the leaf farthest on: its way may have another end in the yard.)
        if spec.get('neck'): neck = [max(neck, key=lambda e: fr(e['pts'][-1])[0]*-spec['toward'])]
        ends = roads+neck; keep = []
        parent = {e['b']: e for e in tree}
        for e in ends:
            while e is not None and e not in keep: keep.append(e); e = parent.get(e['a'])
        # Edges whose turnout has gone with a track left off run on into the next.
        while True:
            for e in keep:
                on = [q for q in keep if q['a'] == e['b']]
                if len(on) == 1: q = on[0]; e['pts'] = e['pts']+q['pts'][1:]; e['b'] = q['b']; e['road'] = q in roads; e['neck'] = q in neck; e['last'] = q['last']; keep.remove(q); roads = [e if r is q else r for r in roads]; neck = [e if r is q else r for r in neck]; break
            else: break
        assert len(roads) == len(spec['roads']), (spec['name'], [r['last'] for r in roads])
        for e in keep:
            long = {}
            for a, b in zip(e['pts'], e['pts'][1:]): w = by_ends.get(frozenset((tuple(a), tuple(b)))); long[w] = long.get(w, 0)+math.dist(a, b)
            e['last'] = max(long, key=long.get)
            if e in roads and e['last'] in spec.get('onward', {}):     # (its track beyond the turnout where the map's way ends)
                way = next(w for w in C.rails if w['id'] == spec['onward'][e['last']])['nodes']; own = next(w for w in C.rails if w['id'] == e['last'])['nodes']; k = next(i for i, n in enumerate(way) if n in own); more = max((way[:k+1][::-1], way[k:]), key=lambda q: fr(C.points[q[-1]])[0]*spec['toward']); e['pts'] = e['pts']+[C.points[n] for n in more if n != e['b']]
        if spec.get('later'):     # (the roads part from the neck that much farther on: on the map they meet it at 17 degrees, sharper than any turnout)
            q = neck[0]; node = q['a']; s = np.r_[0, np.cumsum([math.dist(a, b) for a, b in zip(q['pts'], q['pts'][1:])])]; n = int(np.searchsorted(s, spec['later'])); u = (spec['later']-s[n-1])/(s[n]-s[n-1])
            there = tuple(np.asarray(q['pts'][n-1])*(1-u)+np.asarray(q['pts'][n])*u); first = q['pts'][:n]+[there]
            for e in keep:
                if e is q: e['pts'] = [there]+e['pts'][n:]; e['a'] = 'later'
                elif e['a'] == node: e['pts'] = first[::-1]+e['pts'][1:]; e['a'] = 'later'
                elif e['b'] == node: e['pts'] = e['pts']+first[1:]; e['b'] = 'later'
        for e in keep: e['xz'] = rounded(np.array(pl.resample(np.asarray(e['pts'], float), 5.0))); e['s'] = np.r_[0, np.cumsum(np.linalg.norm(np.diff(e['xz'], axis=0), axis=1))]
        # Each track leaves its turnout along the track that leads to it (the map draws straight pieces that meet at up to 12 degrees).
        unit = lambda v: v/np.linalg.norm(v)
        a0, b0 = (xz(s0+d, float(np.interp(s0+d, shape[tid][:, 0], shape[tid][:, 1]))) for d in (-3.0, 3.0)); heading = {root: unit(b0-a0)}
        for e in sorted(keep, key=lambda e: sum(1 for _ in chain_to(e, keep))):
            on = heading[e['a']]; first = unit(e['xz'][min(2, len(e['xz'])-1)]-e['xz'][0]); on = on if float(np.dot(on, first)) > 0 else -on
            if e['s'][-1] < 20.0:
                # (Two turnouts a few metres apart: the second stands straight on from the first.)
                moved = e['xz'][0]+on*e['s'][-1]-e['xz'][-1]; e['xz'] = np.array([e['xz'][0]+on*x for x in e['s']]); heading.setdefault(e['b'], on)
                for q in keep:
                    if q['a'] == e['b']: q['xz'] = q['xz']+moved*(1-smooth(q['s']/LEAVES))[:, None]
                continue
            if e['s'][-1] < LEAVES:
                # (A short piece between two turnouts: one even curve from the direction of the first to its own at the second.)
                u = (e['s']/e['s'][-1])[:, None]; far = unit(e['xz'][-1]-e['xz'][-3]); p0, p1 = e['xz'][0], e['xz'][-1]; long = math.dist(p0, p1)
                e['xz'] = (2*u**3-3*u**2+1)*p0+(u**3-2*u**2+u)*on*long+(3*u**2-2*u**3)*p1+(u**3-u**2)*far*long; heading.setdefault(e['b'], far)
                continue
            turn = math.atan2(first[0]*on[1]-first[1]*on[0], float(np.dot(first, on))); reach = min(max(LEAVES, 700.0*abs(math.tan(turn))), e['s'][-1]*.95); side = np.array([-first[1], first[0]]); inside = e['s'] < reach; x = e['s'][inside]
            e['xz'][inside] += (math.tan(turn)*x*(1-x/reach)**2)[:, None]*side; e['s'] = np.r_[0, np.cumsum(np.linalg.norm(np.diff(e['xz'], axis=0), axis=1))]
            heading.setdefault(e['b'], unit(e['xz'][-1]-e['xz'][-2]))
        for e in keep:
            stop = spec.get('cut', {}).get(e['last'], spec.get('until')) if e in roads else None
            far = [i for i, p in enumerate(e['xz']) if stop is not None and (fr(p)[0]-at[code]-stop)*spec['toward'] > 0]
            if far: e['xz'] = e['xz'][:far[0]]; e['s'] = e['s'][:far[0]]
        for way, other, gap in spec.get('apart', []):
            e, o = (next(q for q in keep if q['last'] == w) for w in (way, other)); line = L(o['xz'])
            for i, p in enumerate(e['xz']):
                q = np.array(line.interpolate(line.project(Q(p))).coords[0]); d = float(np.linalg.norm(p-q)); want = gap*float(smooth(e['s'][i]/70.0))
                if .3 < d < want: e['xz'][i] = q+(p-q)/d*want
        main = [np.array([xz(s, float(np.interp(s, k_[:, 0], k_[:, 1]))) for s in np.arange(max(k_[0, 0], s0-1800), min(k_[-1, 0], s0+1800), 5.0)]) for k_ in shape.values() if k_[-1, 0] > s0-1800 and k_[0, 0] < s0+1800]
        lines = {id(e): L(e['xz']) for e in keep}; station = [L(q) for q in main if len(q) > 1]+[L(axis[m])]+laid.get(code, [])
        for e in keep:
            others = [v for i, v in lines.items() if i != id(e)]+station; d = np.array([min(o.distance(Q(p)) for o in others) for p in e['xz']])
            half = e['s'][-1]*.5; low = e['s'][(d < near) & (e['s'] < half)]; e['clear'] = round(float(low.max())+5 if len(low) else 5.0, 1)
            if e in roads or e in neck:
                high = e['s'][(d < near) & (e['s'] >= half)]; stop = float(high.min())-5 if len(high) else e['s'][-1]; n = int(np.searchsorted(e['s'], stop, 'right')); e['full'] = float(e['s'][-1]); e['xz'] = e['xz'][:n]; e['s'] = e['s'][:n]; e['least'] = round(float(d[:n][e['s'] >= e['clear']].min()), 2)
        names = {root: '@%s_%s' % (code, name)}; nodes = {}; rows = []; clearance = {}
        def node3(p): s, lat = fr(p); return [round(float(p[0]), 3), round(float(np.interp(s, chain, rail)), 3), round(float(p[1]), 3), round(float(s), 3), round(float(lat), 3)]
        keep.sort(key=lambda e: fr(e['pts'][0])[0]*spec['toward']); g = 0
        for e in keep:
            if e in roads or e in neck: continue
            g += 1; names[e['b']] = 'G%d' % g; nodes['G%d' % g] = node3(e['xz'][-1])
        # The way from the station to the neck, along which a rake runs the other way than into the roads.
        to_neck = []; e = neck[0] if neck else None
        while e is not None: to_neck.append(e); e = next((q for q in keep if q['b'] == e['a']), None)
        for i, e in enumerate(keep):
            pts = [node3(p)[:3] for p in e['xz']]; near_, far_ = names[e['a']], names.get(e['b'])
            if e in roads: idn = 'ROAD_%d' % (1+sum(q in roads for q in keep[:i])); far_ = 'E%d' % (1+sum(q in roads for q in keep[:i])); nodes[far_] = node3(e['xz'][-1])
            elif e in neck: idn = 'NECK'; far_ = 'N'; nodes['N'] = node3(e['xz'][-1])
            else: idn = 'LEAD_%s' % far_[1:]
            on = spec['toward'] if e not in to_neck else -spec['toward']; row = dict(id=idn, a=near_, b=far_, points=pts, kmh=15.0) if on > 0 else dict(id=idn, a=far_, b=near_, points=pts[::-1], kmh=15.0)
            # (`stand`: where a rake waits clear of a track that comes near again beyond its points; found by the test above.)
            if e in roads: row.update(road=True, osm_way=e['last'], exit_offset=max(e['clear']+6, spec.get('stand', {}).get(e['last'], 0.0)))
            if e in neck: row.update(neck=True, osm_way=spec['neck'], exit_offset=e['clear']+6)
            rows.append(row); clearance[near_] = max(clearance.get(near_, 20.0), e['clear'])
            if e in roads or e in neck: print(f"  {spec['name']} {idn} (way {e['last']}): {e['s'][-1]:.0f} m of {e['full']:.0f} m, clear of its points after {e['clear']:.0f} m, nearest other track {e['least']:.1f} m", flush=True)
        plan['clearance'][name] = max(20.0, clearance.pop(names[root]))
        if spec.get('before'):     # (a yard that leads away from the end of a road: a train standing before its points is in nobody's way)
            plan.setdefault('standing', {})[name] = 20.0
            for r in plan['roads'].values():
                for i, end in enumerate('ab'):
                    if r[end] == name: r['signals'][i] = 30.0; r['platform'][i] = round(max(r['platform'][0], s0+30.0) if end == 'a' else min(r['platform'][1], s0-30.0), 3)
        y = dict(station=code, group=spec['group'], name=spec['name'], slot=cfg['slot'], stock=spec['stock'], direction=spec['toward'], turnout=names[root], buffer_stops=True, nodes=nodes, edges=rows, clearance=clearance,
            source='OSM 2026-10-01: the mapped yard tracks; a road joined at both ends on the map is a dead end here (docs/chennai/map.md, "Yards")')
        if neck: y.update(shunt=True, exit_offset=0, neck_exit_offset=neck[0]['clear']+6)
        else: y.update(join=names[root][1:], turn=bool(spec.get('turn')))
        out.append(y); laid.setdefault(code, []).extend(L(e['xz']) for e in keep)
    return out


LEAVES = 60.0     # metres (more for a wide angle) in which a yard's track goes over from the direction of its turnout to its own


def chain_to(e, edges):
    while e is not None: yield e; e = next((q for q in edges if q['b'] == e['a']), None)


def rounded(xz, sigma=3.5):
    """A mapped line (a point every 5 m) with its corners rounded, its ends where they are."""
    k = min(14, len(xz)-1)
    if k < 2: return xz
    pad = np.vstack([2*xz[0]-xz[k:0:-1], xz, 2*xz[-1]-xz[-2:-k-2:-1]]); out = gaussian_filter1d(pad, sigma, axis=0, mode='nearest')[k:-k]; out[0], out[-1] = xz[0], xz[-1]
    return out


def track_at(plan, s, lat, within=1.3):
    """The plan's track that runs past (s, lat): (id, its own lateral there)."""
    rows = [(t['id'], np.array([k[:2] for k in t['knots']], float)) for t in plan['tracks']]
    tid, y = min(((i, float(np.interp(s, k[:, 0], k[:, 1]))) for i, k in rows if k[0, 0] < s < k[-1, 0]), key=lambda q: abs(q[1]-lat))
    assert abs(y-lat) < within, (s, lat, tid, y); return tid, y


def put_knot(plan, tid, name, s, lat):
    """A named point on a plan's track: the road there ends at it."""
    t = next(t for t in plan['tracks'] if t['id'] == tid); ks = [k for k in t['knots'] if len(k) > 2 or abs(k[0]-s) > 3]; named = [k for k in ks if len(k) > 2]
    before = [k for k in named if k[0] < s][-1]; after = [k for k in named if k[0] > s][0]; assert min(s-before[0], after[0]-s) > 14.5, (name, before, after)
    t['knots'] = sorted(ks+[[round(s, 3), round(lat, 3), name]], key=lambda k: k[0])
    for r in plan['roads'].values():
        if r['track'] == tid and r['a'] == before[2] and r['b'] == after[2]: r['b' if sum(r['platform'])/2 < s else 'a'] = name


def move_knot(plan, name, s, lat):
    """A plan's end node at (s, lat), the plain knots next to it kept clear."""
    tr = next(t for t in plan['tracks'] if name in t.get('line_end', {})); k = next(k for k in tr['knots'] if len(k) > 2 and k[2] == name)
    off = math.hypot(s-k[0], lat-k[1]); first = tr['knots'][0] is k; k[0], k[1] = round(float(s), 3), round(float(lat), 3)
    tr['knots'] = [q for q in tr['knots'] if q is k or len(q) > 2 or (q[0] > k[0]+8 if first else q[0] < k[0]-8)]
    return off


def frame_ends(result, lines):
    """Each plan's end on a single branch, at the (s, lateral) from which the game finds the branch's
    own first point again. A square foot on the axis differs from it by the axis' turn between two
    points times the lateral: metres where a branch has gone 100 m aside, which the last few metres
    of track would have to make up."""
    axis = np.asarray(result['alignment'])[:, [0, 2]]; chain = np.asarray(result['chainage']); head = ej._headings(axis, chain); moved = {}
    for op in result['operations']['stations']:
        for tr in op.get('plan', {}).get('tracks', []):
            for name, (lid, lane) in tr.get('line_end', {}).items():
                if lane != 'M' or lid not in lines: continue
                other = lines[lid]; j = next(j for j in other['junctions'] if j['station'] == op['code'] and j['nodes'].get('M') == name)
                q = np.asarray(other['alignment'])[0 if j['end'] == 'start' else -1][[0, 2]]
                k = next(k for k in tr['knots'] if len(k) > 2 and k[2] == name); s, lat = k[0], k[1]
                for _ in range(40):
                    h = float(np.interp(s, chain, head)); n = np.array([-math.sin(h), math.cos(h)]); d = q-np.array([np.interp(s, chain, axis[:, i]) for i in (0, 1)])-n*lat
                    s += .5*float(d@np.array([math.cos(h), math.sin(h)])); lat += float(d@n)
                assert np.linalg.norm(d) < .02, (op['code'], name, 'no point on the axis', float(np.linalg.norm(d)))
                moved[op['code'], name] = round(math.hypot(s-k[0], lat-k[1]), 2); move_knot(op['plan'], name, s, lat); j['other_s'], j['other_lateral'] = k[0], round(k[1], 2)
                kr.write_json(LINES/f'{lid}.json', other)
    print('branch ends moved onto the game\'s frame (m):', moved, flush=True)


def double_end(result, sid, code, d_tag, u_tag):
    """A double stub's two tracks begin at plan nodes: the Up at its axis' start, the Down beside it."""
    stub = dl.read(LINES/f'{sid}.json'); axis = np.asarray(result['alignment'])[:, [0, 2]]; chain = np.asarray(result['chainage'])
    plan = next(o for o in result['operations']['stations'] if o['code'] == code)['plan']; section = stub['sections'][0]; section['start'] = 0.0
    al = np.asarray(stub['alignment'])[:, [0, 2]]; t = al[2]-al[0]; t /= np.linalg.norm(t); n = np.array([-t[1], t[0]])
    for name, lat in (('BR'+d_tag, section['down_offset']), ('BR'+u_tag, 0.0)):
        s, l, _ = pl.on_axis(axis, chain, al[0]+n*lat)
        print(f'  {code} {name}: {move_knot(plan, name, s, l):.1f} m from its mapped node', flush=True)
    j = stub['junctions'][0]; j['nodes'] = {'D': 'BR'+d_tag, 'U': 'BR'+u_tag}; j['single'] = False
    j['note'] = f"The line's own two tracks end at {code}'s plan nodes BR{d_tag} (Down) and BR{u_tag} (Up)."
    kr.write_json(LINES/f'{sid}.json', stub)


LEAST = 4.3      # (metres between two lines side by side; tracks nearer than about 3.9 m lock each other under EMUs, 3.66 m wide)


def west_of_all(result):
    """Where the westernmost track of the line as the game lays it runs: [chainage], [lateral]. (Between stations its Down
    track keeps one spacing, the mapped one wanders.)"""
    at = {s['code']: s['s'] for s in result['stations']}; s = np.arange(0.0, float(result['chainage'][-1]), 5.0); west = np.zeros(len(s))
    def low(a, b, v): m = (s >= a) & (s <= b); west[m] = np.minimum(west[m], v if np.isscalar(v) else v[m])
    road = {o['code']: next((q['offset'] for q in o['roads'] if q['lane'] == 'D'), 0.0) for o in result['operations']['stations'] if 'plan' not in o}
    ends = {(o['code'], e): next(((k[0], k[1]) for t in o['plan']['tracks'] for k in (t['knots'][e],) if k[2:] and k[2] == ('RD' if e else 'LD')), None) for o in result['operations']['stations'] if 'plan' in o for e in (0, -1)}
    for q in result['sections']:
        # (from a halt's road to the open line's spacing the game goes within the first block, and back within the last)
        block = (q['end']-q['start'])/math.ceil((q['end']-q['start'])/q.get('block_m', 1000.0)); y = np.full(len(s), float(q['down_offset']))
        for code, away in ((q['a'], s-q['start']), (q['b'], q['end']-s)):
            if code in road: y += (road[code]-q['down_offset'])*(1-smooth(away/block))
        for code, e, way in ((q['a'], -1, 1), (q['b'], 0, -1)):     # (from a plan's end likewise)
            if ends.get((code, e)):
                away = (s-ends[code, e][0])*way; on = away >= 0; y[on] += (ends[code, e][1]-q['down_offset'])*(1-smooth(away[on]/block))
        low(q['start'], q['end'], y)
    for o in result['operations']['stations']:
        x = at[o['code']]
        if 'plan' in o:
            for t in o['plan']['tracks']:
                k = np.array([k[:2] for k in t['knots']], float)
                if not any(str(n).startswith('BR') for n in t.get('line_end', {})): low(k[0, 0], k[-1, 0], np.interp(s, k[:, 0], k[:, 1]))
        else: low(x-o.get('half_m', 600.0), x+o.get('half_m', 600.0), min([q['offset'] for q in o['roads']]))
    return s, west


def beside(result, pts, keep=60.0):
    """A line beside the main line, `pts`, nowhere nearer than LEAST to its westernmost track: moved west where the map
    brings it nearer, and back over 60 m. Its two ends, at a station laid whole, stay. Returns the points and how far each was moved."""
    from scipy.ndimage import maximum_filter1d
    axis = np.asarray(result['alignment'])[:, [0, 2]]; chain = np.asarray(result['chainage']); s, west = west_of_all(result)
    fr = np.array([pl.on_axis(axis, chain, p)[:2] for p in pts]); c = pl.chain_of(pts); g = np.arange(0.0, c[-1], 5.0)
    if np.median(fr[:, 1]) > 0: return pts, np.zeros(len(pts))     # (it runs east of the main line)
    need = np.interp(g, c, np.maximum(0.0, fr[:, 1]-np.interp(fr[:, 0], s, west)+LEAST)); move = gaussian_filter1d(maximum_filter1d(need, 25), 6.0)
    move = np.interp(c, g, move)*smooth(np.minimum(c, c[-1]-c)/keep)
    t = np.gradient(pts, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
    return pts-np.stack([-t[:, 1], t[:, 0]], 1)*move[:, None], move


def moved_text(chain, move):
    """The stretches moved by more than half a metre, for the notes."""
    on = move > .5; out = []; i = 0
    while i < len(on):
        if on[i]:
            j = i
            while j+1 < len(on) and on[j+1]: j += 1
            out.append(f'{chain[i]/1000:.1f}-{chain[j]/1000:.1f} km {move[i:j+1].max():.1f} m'); i = j
        i += 1
    return ', '.join(out) or 'nowhere'


def third_line(cfg, C, result, spec, paths):
    tid, slot, a, b, tag = spec
    axis = np.asarray(result['alignment'])[:, [0, 2]]; chain = np.asarray(result['chainage']); rail = np.asarray(result['alignment'])[:, 1]
    pts = pl.resample(C.polyline(paths[a, tag])); c = pl.chain_of(pts)
    pts = pts+(dl.gaussian_smooth(pts)-pts)*smooth(np.minimum(c, c[-1]-c)/60)[:, None]; pts, move = beside(result, pts); print(f'  {tid} moved west of the map: {moved_text(pl.chain_of(pts), move)}'); c = pl.chain_of(pts)
    fr = [pl.on_axis(axis, chain, p)[:2] for p in pts]; y = np.interp([f[0] for f in fr], chain, rail)
    js = [dict(end=e, station=st, throat=th, lane='U', kind='plan', nodes=dict(M='BR'+tag), other_s=round(float(f[0]), 3), other_lateral=round(float(f[1]), 2), heading=1, tag=tag, single=True)
          for e, st, th, f in (('start', a, 'R', fr[0]), ('end', b, 'L', fr[-1]))]
    ops = {o['code']: o for o in result['operations']['stations']}
    for st, f in ((a, fr[0]), (b, fr[-1])): move_knot(ops[st]['plan'], 'BR'+tag, *f)
    kr.write_json(LINES/f'{tid}.json', dict(id=tid, name=f"{C.stations[a]['name']}–{C.stations[b]['name']}: the third running line", slot=slot, switch=SWITCH, requires=[cfg['id']], parallel=dict(host=cfg['id']), length_m=round(float(c[-1]), 3), source=C.d['source'],
        line_speed_kmh=cfg['line_speed_kmh'], stations=[], operations=dict(stations=[]), signs={}, junctions=js,
        sections=[dict(a=a, b=b, start=0.0, end=round(float(c[-1]), 3), tracks=1, parallel_offset=0, line=tid, block_m=THIRD_BLOCK, block_note=BLOCK_NOTE if cfg.get('dense_after') else 'Signal spacing assumed: no published figure found.')], spans=[], bridges=[], curves=[], gradients=[], terminus={},
        reconstruction=dict(axis='The mapped third running track beside the pair, worked both ways (assumed: the map gives no direction).'),
        alignment=[[round(float(p[0]), 3), round(float(h), 3), round(float(p[1]), 3)] for p, h in zip(pts, y)], chainage=[round(float(x), 3) for x in c], attribution=ATTRIBUTION))
    print(f'third line {tid} slot {slot}: {c[-1]:.0f} m', flush=True)
    return tid


def suburban(cfg, C, RA, result, paths, exits):
    """The second pair beside the first (docs/chennai/engine.md, `parallel`): a double line of its own from one
    station laid whole to the other, on its own mapped tracks, its stopping places halts with short roads."""
    sub = cfg['suburban']; sid, a, b, (ta, tb) = sub['id'], sub['a'], sub['b'], sub['tags']; P = C.points
    axis0 = np.asarray(result['alignment'])[:, [0, 2]]; chain0 = np.asarray(result['chainage']); rail0 = np.asarray(result['alignment'])[:, 1]; legs = {}
    for lane in 'DU':
        full = paths[a, ta+lane]; i = full.index(exits[a, ta+lane]); goal = exits[b, tb+lane]
        legs[lane] = [full[i]]+cs.search(C, (full[i-1], full[i]), {goal}); assert legs[lane][-1] == goal
    def even(nodes):
        pts = pl.resample(C.polyline(nodes)); c = pl.chain_of(pts); return pts+(dl.gaussian_smooth(pts)-pts)*smooth(np.minimum(c, c[-1]-c)/60)[:, None]
    axis = even(legs['U']); chain = pl.chain_of(axis); down = even(legs['D'])
    rows = np.array([pl.on_axis(axis, chain, q)[:2] for q in down[::2]]); rows[:, 0] /= chain[-1]      # (the Down track beside the mapped Up track: both move together)
    axis, move = beside(result, axis); chain = pl.chain_of(axis); print(f'  {sid} moved west of the map: {moved_text(chain, move)}'); line = LineString(axis); rows[:, 0] *= chain[-1]; o = np.argsort(rows[:, 0]); lat = lambda s: float(np.interp(s, rows[o, 0], rows[o, 1]))
    fr = [pl.on_axis(axis0, chain0, p)[0] for p in axis[::4]]; rail = np.interp(np.interp(chain, chain[::4], fr), chain0, rail0); km0 = result['stations'][[s['code'] for s in result['stations']].index(a)]
    print(f"{sid}: {chain[-1]:.0f} m, Down track {rows[:, 1].min():.1f}..{rows[:, 1].max():.1f} m", flush=True)
    real = {x: x for x in sub['stations']} | sub['beside']; official = dl.read(OFFICIAL)['stations']; stations = []; ops = []; signs = {}; half = lambda c: 0.0 if c in (a, b) else sub.get('half', {}).get(c, HALT_HALF)
    for code in sub['stations']:
        st = C.stations[real[code]]; s0 = line.project(Point(st['point'])); own = []; other = []
        for w in C.platforms:
            f = [pl.on_axis(axis, chain, q)[:2] for q in w['points']] if math.dist(w['points'][0], st['point']) < 700 else []
            if not f: continue
            mid = float(np.mean([x[1] for x in f])); s_ = float(np.mean([x[0] for x in f])); d = lat(s_)
            if d-7 < mid < 7 and max(x[0] for x in f)-min(x[0] for x in f) < 700: (own if d < mid < 0 else other).append((min(x[0] for x in f), max(x[0] for x in f), mid))
        use = own or other; s = (min(x[0] for x in use)+max(x[1] for x in use))/2 if use else s0; d = round(lat(s), 2); wide = round(min(3.43, max(0.0, abs(d)-4.1)), 2)
        island = wide >= 1.5; roads = []
        for road, lane, off, inner in ((1, 'D', d, 1), (2, 'U', 0.0, -1)):
            sides = [inner] if island else [-inner]
            if code in sub['both_sides'] and lane == 'D': sides = [-1, 1]
            q = dict(offset=off, road=road, lane=lane, service='main', platform_side=sides[0], platform_width=wide if island else 3.43, evidence='OSM track; '+('mapped platform' if use else 'platform assumed, none mapped'))
            if len(sides) > 1: q['platform_sides'] = sides
            roads.append(q)
        tags = st['tags']; name = st['name']; local = tags.get('name:ta', ''); km = round(km0['km']+(fr[int(np.searchsorted(chain[::4], s)) if s < chain[-4] else -1]-km0['s'])/1000, 3); draft = not local and bool(official.get(real[code], {}).get('name_ta'))
        local = local or official.get(real[code], {}).get('name_ta', '')
        stations.append(dict(code=code, name=name, local_name=local, osm_id=st['id'], lon=st['ll'][0], lat=st['ll'][1], s=round(s, 3), distance=round(float(line.distance(Point(st['point']))), 2), point=[float(x) for x in st['point']],
            height=round(float(np.interp(s, chain, rail)), 2), km=km, km_from_beach_official=official.get(real[code], {}).get('official_km'), osm_kind=st['kind'], halt=True, major=False, line=sid, state='TN', **{'class': 'halt'}, **(dict(beside=real[code]) if real[code] != code else {})))
        ops.append(dict(code=code, through=True, half_m=half(code), starters=True, roads=roads, goods_lines=[], passenger_open=True, register_platforms=2, register_code=real[code], register_name=name, register_km=round(km, 2),
            mapped_platform_faces=len(use), platform_faces=2, reconstructed_faces=[] if use else ['both'], source='OSM 2026-10-01: the suburban pair\'s two tracks and the platforms beside them'))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=tags.get('name:hi', ''), display_code=real[code], script='Tamil', hindi_checked=False, **(dict(local_name_draft=True) if draft else {}))
        print(f"  {code:5} {s/1000:7.3f} km  Down {d:+.1f}  platform {'%.0f m' % (max(x[1] for x in use)-min(x[0] for x in use)) if use else 'none mapped'} {'island' if island else 'outside'}; {s-s0:+.0f} m from its point", flush=True)
    assert all(x['s'] < y['s'] for x, y in zip(stations, stations[1:])), [(x['code'], x['s']) for x in stations]
    order = [(a, 0.0)]+[(x['code'], x['s']) for x in stations]+[(b, float(chain[-1]))]; sections = []
    for (c0, s0), (c1, s1) in zip(order, order[1:]):
        lo, hi = s0+half(c0), s1-half(c1); assert hi-lo > 15, (sid, c0, c1, 'no room between', hi-lo)
        x = lat(0.0) if c0 == a else lat(float(chain[-1])) if c1 == b else float(np.median([lat(q) for q in np.arange(lo, hi+1, 20.0)])); x = round(min(x, -LEAST), 2)
        sections.append(dict(a=c0, b=c1, start=round(lo, 3), end=round(hi, 3), tracks=2, parallel_offset=x, down_offset=x, up_offset=0, line=sid, block_m=THIRD_BLOCK, block_note=BLOCK_NOTE))
    ends = []
    plans = {o['code']: o['plan'] for o in result['operations']['stations'] if o['code'] in (a, b)}
    for end, st, throat, tag, i, x in (('start', a, 'R', ta, 0, sections[0]['down_offset']), ('end', b, 'L', tb, -1, sections[-1]['down_offset'])):
        t = axis[2]-axis[0] if i == 0 else axis[-1]-axis[-3]; t = t/np.linalg.norm(t); n = np.array([-t[1], t[0]]); at = {}
        for lane, off in (('D', x), ('U', 0.0)):
            s, l, _ = pl.on_axis(axis0, chain0, axis[i]+n*off); at[lane] = (s, l); print(f"  {st} BR{tag}{lane}: {move_knot(plans[st], 'BR'+tag+lane, s, l):.1f} m from its mapped node", flush=True)
        ends.append(dict(end=end, station=st, throat=throat, lane='U', kind='plan', nodes=dict(D='BR'+tag+'D', U='BR'+tag+'U'), other_s=round(at['U'][0], 3), other_lateral=round(at['U'][1], 2), heading=1, tag=tag, single=False))
    spans, bridges = pl.spans_on(RA, legs['U'], line)
    kr.write_json(LINES/f'{sid}.json', dict(id=sid, name=sub['name'], slot=sub['slot'], switch=SWITCH, requires=[cfg['id']], parallel=dict(host=cfg['id']), length_m=round(float(chain[-1]), 3), source=C.d['source'], source_snapshot='2026-10-01',
        line_speed_kmh=100, line_speed_note='Assumed: the fastest suburban sets are allowed 100 to 110 km/h.', stations=stations, operations=dict(stations=ops), signs=signs, junctions=ends, sections=sections, spans=spans, bridges=bridges,
        curves=pl.curves(axis, chain, 100), gradients=pl.gradients(rail, chain), terminus={}, reconstruction=dict(axis='The mapped eastern track of the suburban pair (game lane U); the western one stands at its measured distance, stretch by stretch.'),
        alignment=[[round(float(p[0]), 3), round(float(h), 3), round(float(p[1]), 3)] for p, h in zip(axis, rail)], chainage=[round(float(x), 3) for x in chain], attribution=ATTRIBUTION))
    return sid


def third_after(cfg, result, companions):
    """A third line's junction points as the eased plans have its ends."""
    ops = {o['code']: o for o in result['operations']['stations']}
    for tid in companions:
        f = dl.read(LINES/f'{tid}.json')
        for j in f['junctions']:
            k = next(k for t in ops[j['station']]['plan']['tracks'] for k in t['knots'] if len(k) > 2 and k[2] == j['nodes'].get('M', j['nodes'].get('U'))); j['other_s'], j['other_lateral'] = k[0], round(k[1], 2)
        kr.write_json(LINES/f'{tid}.json', f)


def one_split(C, RA, dem, axis, chain, rail, line, at, order, throat_out, down_lateral, sp, slot):
    """The D lane on its own axis between two stations (dindigul_line.py plan, splits)."""
    P = C.points; pts = C.polyline(sp['nodes'])
    if line.project(Point(pts[0])) > line.project(Point(pts[-1])): pts = pts[::-1]
    leg = pl.resample(pts); lc = pl.chain_of(leg)
    leg = leg+(gaussian_filter1d(leg, 8.0, axis=0, mode='nearest')-leg)*smooth(np.minimum(lc, lc[-1]-lc)/150)[:, None]
    ds, _, _ = pl.on_axis(axis, chain, leg[0]); ce, _, _ = pl.on_axis(axis, chain, leg[-1]); ends = {}
    a = max((c for c in order if at[c] < ds), key=lambda c: at[c]); b = min((c for c in order if at[c] > ce), key=lambda c: at[c])
    need_d = at[a]+throat_out[a]['R']+pl.SPLIT_MARGIN; need_c = at[b]-throat_out[b]['L']-pl.SPLIT_MARGIN
    if ds < need_d: leg, ends['diverge'] = pl.blend_end(axis, chain, leg, need_d, down_lateral[a])
    if ce > need_c:
        rev, ends['converge'] = pl.blend_end(axis, chain, leg[::-1], need_c, down_lateral[b], backwards=True); leg = rev[::-1]
    # The leg begins and ends running along the axis (the lane before it does): where the mapped track
    # is already at an angle at the first point it is counted as separate, it eases over from before it.
    for key in ('diverge', 'converge'):
        if key in ends: continue
        L_ = leg if key == 'diverge' else leg[::-1]; s0, lat0, _ = pl.on_axis(axis, chain, L_[0])
        t_axis = direction(axis, chain, s0)*(1 if key == 'diverge' else -1); d = L_[4]-L_[0]; turn = math.degrees(math.atan2(d[0]*t_axis[1]-d[1]*t_axis[0], float(d@t_axis)))
        if abs(turn) < 0.3: continue
        s_new = max(need_d, s0-250.0) if key == 'diverge' else min(need_c, s0+250.0)
        out, ends[key] = pl.blend_end(axis, chain, L_, s_new, down_lateral[a if key == 'diverge' else b], backwards=key == 'converge'); ends[key]['turn_deg'] = round(turn, 2)
        leg = out if key == 'diverge' else out[::-1]
    if ends:
        leg = pl.resample(leg)
        if np.linalg.norm(leg[-1]-leg[-2]) < 1.0: leg = np.delete(leg, -2, axis=0)
    lc = pl.chain_of(leg); ds, d_lat, _ = pl.on_axis(axis, chain, leg[0]); ce, c_lat, _ = pl.on_axis(axis, chain, leg[-1])
    brail, _ = pl.rail_profile(leg, dem, cap=dl.GRADE_CAP, pins=((0, float(np.interp(ds, chain, rail))), (len(leg)-1, float(np.interp(ce, chain, rail)))))
    ll = LineString(leg); bspans, bbridges = pl.spans_on(RA, [n for n in sp['nodes'] if ll.distance(Point(P[n])) < 15], ll); sep = max(line.distance(Point(q)) for q in leg[::10])
    print(f"split {a}-{b} slot {slot}: {lc[-1]:.0f} m against {ce-ds:.0f} m, apart up to {sep:.0f} m; ends {ends}", flush=True)
    return dict(lane='D', a=a, b=b, slot=slot, real_line='the second line on its own alignment', diverge_s=round(ds, 3), converge_s=round(ce, 3), diverge_lateral=round(d_lat, 2), converge_lateral=round(c_lat, 2),
        length_m=round(float(lc[-1]), 3), main_length_m=round(ce-ds, 3), max_separation_m=round(float(sep), 1), osm_ways=sorted(sp['ways_all']),
        alignment=[[round(float(q[0]), 3), round(float(y), 3), round(float(q[1]), 3)] for q, y in zip(leg, brail)], chainage=[round(float(x), 3) for x in lc], spans=bspans, bridges=bbridges,
        curves=pl.curves(leg, lc, 110), gradients=pl.gradients(brail, lc), rail_range_m=[round(float(brail.min()), 1), round(float(brail.max()), 1)], **(dict(reconstructed_ends=ends) if ends else {}))


def level_crossings(C, line, splits):
    rows = []; legs = [('main', line)]+[(f"split{x['slot']}", LineString(np.asarray(x['alignment'])[:, [0, 2]])) for x in splits]
    for n in C.d['nodes']:
        if n['tags'].get('railway') != 'level_crossing': continue
        q = Point(n['point'])
        for on, l in legs:
            if l.distance(q) < 15 and 0 < l.project(q) < l.length: rows.append(dict(s=round(l.project(q), 1), osm_id=n['id'], on=on))
    rows.sort(key=lambda r: (r['on'], r['s'])); out = []
    for x in rows:
        if out and out[-1]['on'] == x['on'] and x['s']-out[-1]['s'] < 25: out[-1]['osm_ids'].append(x['osm_id']); continue
        out.append(dict(s=x['s'], on=x['on'], osm_ids=[x['osm_id']], status='mapped in OSM; open or closed not known'))
    return out


if __name__ == '__main__':
    build(dict(villupuram=VILLUPURAM, chennai=CHENNAI)[sys.argv[1]], sys.argv[sys.argv.index('--upto')+1] if '--upto' in sys.argv else None)
