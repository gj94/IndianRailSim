"""Focused geometry/grade regressions; no railway timetable simulation."""
import math
from pathlib import Path
import struct
import tempfile
import unittest
from road_surfaces import settle_dead_ends, lies_along, ways_on_track, Ground, propagate, water_edge_seeds, railway_edge_seeds, station_walkway, formation_grade, level_over_tracks, vertical_curves, high_joins, under_rail_bridges, fill_dips, no_steps, stop_at_the_line, shut_in, AIR_GRADE, steepen, cliffs, islands, beside
from road_network import build_road_network, junction_aprons, junction_seeds
from shapely.geometry import LineString, Point, box
from shapely.strtree import STRtree


class RoadProfilesTest(unittest.TestCase):
    def test_raised_junction_is_level_across_full_width_but_ground_roads_are_not_flattened(self):
        nodes,edges,contacts=build_road_network([
            ('main',dict(highway='residential'),LineString([(-12,0),(12,0)])),
            ('branch',dict(highway='residential'),LineString([(0,0),(0,18)]))])
        links={i:[] for i in range(len(nodes))}
        for _,_,a,b in edges:
            length=math.dist(nodes[a],nodes[b]);links[a].append((b,length));links[b].append((a,length))
        aprons=junction_aprons(nodes,edges,links,contacts,{'residential':4.5})
        self.assertEqual(len(aprons),1)
        base=[0]*len(nodes)
        self.assertEqual(junction_seeds(aprons,base,{}),{})
        seed={contacts[0]['node']:8}
        heights=propagate(nodes,links,base,seed)
        extra=junction_seeds(aprons,base,heights)
        heights=propagate(nodes,links,base,seed|extra)
        self.assertTrue(all(abs(heights[n]-8)<.00001 for n in aprons[0]))
        self.assertTrue(any(math.dist(nodes[n],(0,0))>=4.5 for n in aprons[0]))

    def test_adjacent_junction_aprons_merge_without_extending_to_other_level(self):
        nodes,edges,contacts=build_road_network([
            ('main',{},LineString([(-12,0),(24,0)])),
            ('one',{},LineString([(0,0),(0,12)])),
            ('two',{},LineString([(4,0),(4,-12)])),
            ('flyover',dict(layer='1',bridge='yes'),LineString([(0,-12),(0,0),(0,12)]))])
        links={i:[] for i in range(len(nodes))}
        for _,_,a,b in edges:
            length=math.dist(nodes[a],nodes[b]);links[a].append((b,length));links[b].append((a,length))
        regions=junction_aprons(nodes,edges,links,contacts,{})
        self.assertEqual(len(regions),1)
        flyover={n for way,_,a,b in edges if way=='flyover' for n in (a,b)}
        self.assertFalse(flyover & regions[0])

    def test_ground_junction_at_profile_boundary_keeps_a_single_cross_slope(self):
        # The approach reaches natural ground just before this junction. The
        # boundary itself has no uplift, but its road mesh is still profiled.
        self.assertEqual(junction_seeds([{0,1,2}],[16.5,15.7,17.0],{}),{})
        self.assertEqual(junction_seeds([{0,1,2}],[16.5,15.7,17.0],{3:15.6},{1}),{0:17.0,1:17.0})

    def network_heights(self, features, seed_way):
        nodes, edges, contacts = build_road_network(features)
        links = {i: [] for i in range(len(nodes))}
        for _, _, a, b in edges:
            length = math.dist(nodes[a], nodes[b])
            links[a].append((b, length)); links[b].append((a, length))
        seeds = {n: 8.0 for way, _, a, b in edges if way == seed_way for n in (a, b)}
        return nodes, edges, propagate(nodes, links, [0]*len(nodes), seeds), contacts

    def test_simplified_kumbalam_t_junction_shares_approach_height(self):
        features = [
            ('branch', {}, LineString([(2084.405,7729.302),(2089.415,7727.937)])),
            ('through', {}, LineString([(2066.215,7705.021),(2087.249,7733.095)]))]
        nodes, edges, heights, contacts = self.network_heights(features, 'branch')
        self.assertEqual(len(contacts), 1)
        self.assertAlmostEqual(contacts[0]['gap'], .001724477836, places=8)
        branch = {n for w, _, a, b in edges if w == 'branch' for n in (a,b)}
        through = {n for w, _, a, b in edges if w == 'through' for n in (a,b)}
        shared = branch & through
        self.assertEqual(len(shared), 1)
        self.assertEqual(heights[next(iter(shared))], 8)
        self.assertTrue(all(n in heights for n in through))
        reverse = self.network_heights(list(reversed(features)), 'branch')
        self.assertEqual(sorted((nodes[n], h) for n,h in heights.items()),
                         sorted((reverse[0][n], h) for n,h in reverse[2].items()))

    def test_junction_tolerance_does_not_connect_parallel_or_distant_roads(self):
        for other in ([(0,.01),(20,.01)], [(5,.021),(5,10)]):
            nodes, edges, heights, contacts = self.network_heights([
                ('main', {}, LineString([(-5,0),(25,0)])),
                ('other', {}, LineString(other))], 'main')
            self.assertFalse(contacts)
            self.assertTrue(all(n not in heights for w,_,a,b in edges if w=='other' for n in (a,b)))

    def test_grade_separation_includes_existing_vertices_and_subdivision_crossings(self):
        for over in ([(-6,0),(0,0),(6,0)], [(-6,0),(6,0)]):
            _, edges, heights, contacts = self.network_heights([
                ('over', dict(layer='1', bridge='yes'), LineString(over)),
                ('under', {}, LineString([(0,-6),(0,0),(0,6)]))], 'over')
            self.assertFalse(contacts)
            self.assertTrue(all(n not in heights for w,_,a,b in edges if w=='under' for n in (a,b)))
        _, edges, heights, _ = self.network_heights([
            ('horizontal', {}, LineString([(-6,0),(6,0)])),
            ('vertical', {}, LineString([(0,-6),(0,6)]))], 'horizontal')
        self.assertTrue(all(n not in heights for w,_,a,b in edges if w=='vertical' for n in (a,b)))

    def test_bridge_layer_transition_and_clipped_tile_seam_connect(self):
        _, edges, heights, _ = self.network_heights([
            ('bridge', dict(layer='1',bridge='yes'), LineString([(500,0),(512,0)])),
            ('ramp', {}, LineString([(512,0),(524,0)])),
            ('ramp', {}, LineString([(524,0),(536,0)]))], 'bridge')
        self.assertTrue(all(n in heights for w,_,a,b in edges if w=='ramp' for n in (a,b)))

    def test_low_embankment_and_cutting_rejoin_dem_without_changing_formation(self):
        for natural in (-2,12):
            for distance in (0,7,14):
                self.assertAlmostEqual(formation_grade(natural,5.15,distance,14),5)
            self.assertAlmostEqual(formation_grade(natural,5.15,100,14),natural)
        self.assertLess(formation_grade(-2,5.15,24,14),4)
        self.assertGreater(formation_grade(12,5.15,24,14),6)
        self.assertEqual(formation_grade(-4,8,0,14,True),-4)

    def test_a_path_on_the_track_is_no_overbridge_but_a_crossing_road_is(self):
        rails = [LineString([(x, 0), (x+10, 0)]) for x in range(0, 400, 10)]
        tree = STRtree(rails)
        self.assertTrue(lies_along((100, .5), (106, .7), 1, rails, tree))
        self.assertFalse(lies_along((100, 4), (106, 4), 1, rails, tree), "beside the track")
        self.assertFalse(lies_along((103, -3), (103, 3), 6.5, rails, tree), "straight across")
        self.assertFalse(lies_along((100, -3), (106, 3), 6.5, rails, tree), "across at 45 degrees")
        self.assertTrue(lies_along((100, 3.5), (106, 3.5), 1, rails, tree, 3.2), "close beside it: no clearance wanted")
        beside = [dict(a=0, b=1, width=1, line=LineString([(100, 3), (106, 3)]), beside=True)]
        self.assertEqual(railway_edge_seeds(beside, [0, 0], {0: 5, 1: 5}, tree, [(0, 0)]*len(rails)), {})
        path, street = {"highway": "path"}, {"highway": "secondary"}
        features = [("on", path, LineString([(50, .3), (300, .3)])),
                    ("off", path, LineString([(50, 6), (300, 6)])),
                    ("partly", path, LineString([(200, .3), (300, .3), (300, 300)])),
                    ("bridge", dict(street, bridge="yes"), LineString([(50, 0), (300, 0)])),
                    ("lane bridge", {"highway": "residential", "bridge": "yes"}, LineString([(50, .2), (64, .2)])),
                    ("walkway", dict(path, bridge="yes"), LineString([(100, 3.4), (214, 3.4)])),
                    ("lane over", {"highway": "residential", "bridge": "yes"}, LineString([(90, -8), (90, 8)])),
                    ("over", street, LineString([(150, -80), (150, 80)]))]
        self.assertEqual(set(ways_on_track(features, rails, tree)), {"on", "lane bridge", "walkway"})

    def test_a_branch_over_the_rails_that_goes_on_along_them_stays_on_the_ground(self):
        nodes = [(0, -100), (0, -50), (0, 0), (0, 50), (50, -50), (-50, -50)]
        links = {n: [] for n in range(6)}
        for a, b in ((1, 2), (2, 3), (1, 4), (1, 5)):
            links[a].append((b, math.dist(nodes[a], nodes[b])));links[b].append((a, math.dist(nodes[a], nodes[b])))
        base, heights = [0]*6, {1: 10, 2: 10, 3: 10}
        over = lambda p, q: min(p[1], q[1]) <= 0 <= max(p[1], q[1])
        self.assertEqual(settle_dead_ends(nodes, links, base, dict(heights), set(), over_rail=over), ({}, set(), set()))
        changed, detached, cut = settle_dead_ends(nodes, links, base, dict(heights), set(), over_rail=over, stubs={3})
        self.assertEqual((changed, detached, cut), ({}, {2, 3}, {(1, 2)}))
        # From a bridge's end it ramps down instead: no deck may end in the air.
        changed, detached, cut = settle_dead_ends(nodes, links, base, dict(heights), {1}, over_rail=over, stubs={3})
        self.assertEqual((changed, detached, cut), ({2: 5, 3: 0}, set(), set()))

    def test_only_duplicate_station_pedestrian_bridges_are_omitted(self):
        station = STRtree([box(0,0,100,30)])
        crossing = LineString([(50,-20),(50,50)])
        self.assertTrue(station_walkway(dict(highway="footway",bridge="yes"),crossing,station))
        self.assertTrue(station_walkway(dict(highway="path",bridge="yes"),crossing,station))
        self.assertFalse(station_walkway(dict(highway="trunk",bridge="yes"),crossing,station))
        self.assertFalse(station_walkway(dict(highway="footway"),crossing,station))
        self.assertFalse(station_walkway(dict(highway="footway",bridge="yes"),LineString([(500,0),(600,0)]),station))

    def test_connected_approach_tapers_but_unconnected_road_stays_unchanged(self):
        nodes = [(0,0),(20,0),(40,0),(60,0),(20,1)]
        links = {0:[(1,20)],1:[(0,20),(2,20)],2:[(1,20),(3,20)],3:[(2,20)],4:[]}
        h = propagate(nodes,links,[0]*5,{0:4},.075)
        self.assertAlmostEqual(h[1],2.5)
        self.assertAlmostEqual(h[2],1)
        self.assertNotIn(3,h)
        self.assertNotIn(4,h)

    def test_two_bridge_constraints_merge_without_a_height_step(self):
        links = {0:[(1,20)],1:[(0,20),(2,20)],2:[(1,20)]}
        h = propagate([(0,0),(20,0),(40,0)],links,[0]*3,{0:4,2:5},.075)
        self.assertAlmostEqual(h[1],3.5)
        for a, pairs in links.items():
            for b, distance in pairs:
                self.assertLessEqual(abs(h[a]-h[b])/distance,.075000001)

    def test_elevation_interpolation_handles_negative_tile_and_signed_samples(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp);(folder/"elevation").mkdir()
            values = [int(-100+x*2+z*3) for z in range(129) for x in range(129)]
            (folder/"elevation/-1_0.bin").write_bytes(b"\0"*4+struct.pack("<"+"h"*len(values),*values))
            ground = object.__new__(Ground);ground.source=folder;ground.tiles={}
            self.assertAlmostEqual(ground.dem(-4096+32*.25,32*.75),(-100+2*.25+3*.75)*.1)
            self.assertTrue(math.isfinite(ground.dem(-1,1)))

    def test_raised_road_corner_clears_water_after_centreline_leaves_bank(self):
        wet = [box(2,1.5,5,5)]
        edge = dict(a=0,b=1,width=4,line=LineString([(0,0),(6,0)]))
        self.assertFalse(edge["line"].intersects(wet[0]))
        extra = water_edge_seeds([edge],[0,0],{0:2,1:1.5},wet,[1],STRtree(wet))
        self.assertEqual(extra,{0:2.2,1:2.2})
        self.assertEqual(water_edge_seeds([edge],[0,0],{},wet,[1],STRtree(wet)),{})

    def test_existing_flyover_approach_clears_widened_track(self):
        edge = dict(a=0,b=1,width=4,line=LineString([(0,0),(6,0)]))
        rails = STRtree([LineString([(3,-10),(3,10)])])
        self.assertEqual(railway_edge_seeds([edge],[0,0],{0:4,1:3.5},rails,[(1,1)]),{0:10.6,1:10.6})
        self.assertEqual(railway_edge_seeds([dict(edge,lift=8.0)],[0,0],{0:4,1:3.5},rails,[(1,1)]),{0:9.0,1:9.0})
        self.assertEqual(railway_edge_seeds([edge],[0,0],{},rails,[(1,1)]),{})

    def chain(self, count, step=5, highway="secondary"):
        nodes = [(i*step, 0) for i in range(count)]
        links = {i: [(j, step) for j in (i-1, i+1) if 0 <= j < count] for i in range(count)}
        pairs = {i: [(i-1, i+1)] for i in range(1, count-1)}
        tags = {(a, b): dict(highway=highway) for a in links for b, _ in links[a]}
        return nodes, links, pairs, tags

    def test_the_deck_is_level_over_all_tracks_and_beyond(self):
        nodes, links, pairs, tags = self.chain(61)
        seeds, rail = {30: 9.6, 36: 10.0}, {}
        level_over_tracks([{30, 36}], nodes, links, pairs, tags, seeds, rail)
        self.assertTrue(set(range(28, 39)) <= set(seeds))
        self.assertEqual(set(seeds.values()), {10.0})

    def test_a_ramp_is_no_steeper_than_its_class_and_rounded(self):
        nodes, links, pairs, tags = self.chain(121)
        base, seeds = [0.0]*121, {n: 9.6 for n in range(57, 64)}
        grades = {k: .04 for k in tags}
        h = propagate(nodes, links, base, seeds, grades=grades)
        h.update(vertical_curves(links, base, h, tags))
        level = [h.get(n, 0) for n in range(121)]
        slope = [(b-a)/5 for a, b in zip(level, level[1:])]
        self.assertLessEqual(max(map(abs, slope)), .0401)
        self.assertGreaterEqual(min(level[57:64]), 9.6-1e-6)
        self.assertLess(max(abs(b-a) for a, b in zip(slope, slope[1:])), .025)

    def test_a_lane_does_not_join_a_ramp_high_up(self):
        nodes, links, pairs, tags = self.chain(121)
        nodes += [(330, 5)]
        links[66] = links[66]+[(121, 5)]
        links[121] = [(66, 5)]
        tags[66, 121] = tags[121, 66] = dict(highway="residential")
        base = [0.0]*122
        heights = {n: max(0, 9.6-.2*max(0, abs(n-60)-3)) for n in range(121)}
        self.assertEqual(high_joins(heights, base, links, pairs, tags, set(), set()), {(66, 121), (121, 66)})
        self.assertEqual(high_joins({66: 1.0}, base, links, pairs, tags, set(), set()), set())

    def test_a_road_under_a_railway_bridge_is_on_the_ground(self):
        nodes, links, pairs, tags = self.chain(61)
        base, heights = [0.0]*61, {n: 3.0 for n in range(10, 51)}
        low = under_rail_bridges(links, nodes, base, heights, set(), [(LineString([nodes[0], nodes[-1]]), Point(nodes[30]))])
        self.assertEqual(low[30], 0)
        self.assertLess(low[33], 1.2)
        self.assertNotIn(45, low)
        self.assertEqual(under_rail_bridges(links, nodes, base, heights, set(heights), [(LineString([nodes[0], nodes[-1]]), Point(nodes[30]))]), {})

    def test_a_bridge_has_no_dip_between_what_it_crosses(self):
        nodes, links, pairs, tags = self.chain(61)
        heights = {n: 5.0+(3.0 if n in (20, 30) else 0) for n in range(10, 45)}
        structure = {k for k in tags}
        out = fill_dips(heights, [0.0]*61, links, pairs, structure)
        self.assertEqual({out[n] for n in range(21, 30)}, {8.0})
        self.assertFalse(set(range(10, 20)) & set(out))

    def test_a_road_has_no_step(self):
        nodes, links, pairs, tags = self.chain(61)
        base = [0.0]*61
        # A deck of 5 m that ends without a ramp gets one.
        out = no_steps(nodes, links, base, {n: 5.0 for n in range(20, 31)}, set(), set())
        full = [out.get(n, 5.0 if 20 <= n <= 30 else 0.0) for n in range(61)]
        self.assertLess(max(abs(b-a) for a, b in zip(full, full[1:])), AIR_GRADE*5+.03)
        self.assertEqual(max(full), 5.0)
        # Beside a level crossing the raised road comes down instead.
        out = no_steps(nodes, links, base, {n: 5.0 for n in range(20, 31)}, {32}, set())
        self.assertAlmostEqual(out[30], 2*5*AIR_GRADE)
        self.assertNotIn(32, out)

    def test_a_street_with_no_bridge_and_no_gate_ends_before_the_track(self):
        nodes, links = [(0, -30), (0, 30), (0, 60)], {0: [(1, 60)], 1: [(0, 60), (2, 30)], 2: [(1, 30)]}
        rails = [LineString([(-50, 0), (50, 0)])]
        def cut(gates=(), under=None, bridge=False, kind="residential", over=lambda p: False, wide=()):
            edges = [dict(way="x", a=a, b=b, line=LineString([nodes[a], nodes[b]]), explicit=e, tags=dict(highway=kind)) for a, b, e in ((0, 1, False), (1, 2, bridge))]
            return [places for _, places in stop_at_the_line(edges, links, nodes, STRtree(rails), rails, set(gates), under, over, wide)]
        self.assertEqual(cut(), [[(0, 0)]])
        self.assertEqual(cut(gates=(0, 1)), [])
        self.assertEqual(cut(bridge=True), [])
        self.assertEqual(cut(kind="primary"), [])
        self.assertEqual(cut(under=STRtree([Point(0, 2)])), [])
        self.assertEqual(cut(kind="primary", wide={"x"}), [[(0, 0)]])     # an old road beside its bridge (wide_roads.py)
        self.assertEqual(cut(over=lambda p: abs(p.x) < 5), [])      # the railway is in a tunnel there

    def test_a_lane_that_leaves_a_bridge_end_comes_down_before_it_ends(self):
        # deck 0-1, the road goes on to 2, a lane of 80 m leaves the deck's end at 1
        nodes={0:(0,-50),1:(0,0),2:(0,200),**{10+i:(5*i,5) for i in range(1,17)}}
        links={n:[] for n in nodes};lane=[1]+[10+i for i in range(1,17)]
        for a,b in [(0,1),(1,2)]+list(zip(lane,lane[1:])):
            d=math.dist(nodes[a],nodes[b]);links[a].append((b,d));links[b].append((a,d))
        tags={(a,o):dict(highway='residential') for a in links for o,_ in links[a]};base={n:0.0 for n in nodes}
        for decks,ends_up in (((),True),([{0,1}],False)):
            grades={k:.05 for k in tags};seeds={0:7.0,1:7.0}
            steepen([],nodes,links,{1:[(0,2)]}|{b:[(a,c)] for a,b,c in zip(lane,lane[1:],lane[2:])},tags,base,seeds,grades,(),decks)
            heights=propagate(nodes,links,base,seeds,grades=grades)
            self.assertEqual(heights.get(26,0)>1,ends_up)
            self.assertLessEqual(max(grades.values()),AIR_GRADE+1e-9)

    def test_a_lane_ends_at_a_cliff_but_a_wide_road_goes_on(self):
        nodes={0:(0,0),1:(3,0),2:(6,0)}
        edge=lambda a,b,kind:dict(a=a,b=b,way=kind,length=3.0,tags=dict(highway=kind))
        base={0:0.0,1:5.0,2:5.2}
        self.assertEqual([e['way'] for e in cliffs([edge(0,1,'residential'),edge(1,2,'residential'),edge(0,1,'secondary')],nodes,base,{})],['residential'])

    def test_a_bridge_that_no_road_reaches_is_an_island(self):
        rails=STRtree([LineString([(0,-50),(0,50)])]);base={n:0.0 for n in range(5)}
        def edge(a,b,x,structure=False): return dict(a=a,b=b,way=str(a),structure=structure,line=LineString([(x,0),(x+10,0)]))
        edges=[edge(0,1,-15),edge(1,2,-5,True),edge(2,3,5),edge(3,4,15)]
        links={0:[(1,10)],1:[(0,10),(2,10)],2:[(1,10),(3,10)],3:[(2,10),(4,10)],4:[(3,10)]}
        up={0:9,1:9,2:9,3:9}
        self.assertEqual(len(islands(edges,links,base,up,{(3,4)},rails)),3)      # cut at the last piece: no way down
        self.assertEqual(islands(edges,links,base,up,set(),rails),[])
        self.assertTrue(beside((0,0),(10,0),(0,5),(10,6)));self.assertFalse(beside((0,0),(10,0),(5,-5),(5,5)))

    def test_a_scrap_of_road_between_tracks_is_left_out(self):
        nodes = [(0, 5), (40, 5), (0, 300), (0, 10)]
        links = {0: [(1, 40)], 1: [(0, 40)], 2: [(3, 290)], 3: [(2, 290)]}
        edges = [dict(a=a, b=b, length=n, explicit=False, tags=dict(highway="service")) for a, b, n in ((0, 1, 40), (2, 3, 290))]
        self.assertEqual(shut_in(edges, links, nodes, STRtree([LineString([(-50, 0), (90, 0)])])), [[edges[0]]])


if __name__ == "__main__":
    unittest.main()
