# Detailed ICF and LHB coaches

See the 14 October [train fidelity pass](train-fidelity.md) for the additional
vertex occlusion, shadow-proxy visibility fix and fixed ceiling lighting. These
retain the source geometry and material graphs described here.

The seven classes in each family now use the user's detailed v02 masters from
`gj94/transport-fever-3-mods`, checkpoint
`e209ff54ff5cd00bb0761761bdbe124cac6bf7cd` on
`backup/coach-detail-overnight`. The source marks this as WIP: coach geometry and
portable exchange checks are complete, while its high-sample gallery is still
being finished. This port uses the actual Blender masters, not preview images.

The fourteen coach masters retain 13,682,319 evaluated source triangles
(6,256,163 ICF and 7,426,156 LHB). Each family includes 1A, 2A, 3A, 2S, CC, SL
and GS. ICF retains the selected
conventional screw-coupled, self-generating branch, class-specific window
arrangements and underfloor equipment. LHB retains its detailed FIAT bogies,
CBC equipment, recessed roof HVAC, class-specific upholstery and service areas.
The game's selectable fleet remains WAP-7 + ICF, WAP-7 + LHB, VB8 and VB16.

Every visible source mesh, curve and text object under the vehicle root is
evaluated into the closest-detail mesh. Fixed parts merge within their rigid
mechanism; wheels and brake discs turn with axles, and fixed brake/suspension
parts stay with the bogie. Materials retain authored colours, procedural finish
inputs and original marking pixels through the existing graph translator.
Extra source coordinates remain full precision. Real-time noise, transparency,
lighting and reflections differ from Blender Cycles; this is not pixel-identical
path tracing.

Performance uses engine-generated distance LODs, interior distance visibility,
shared materials and separate simplified shadow geometry. Those shadow meshes
never replace the visible close-up master. No raw photo references, source
gallery images or authoring scripts are shipped as game assets.

Vehicle pitch, wheelbase and wheel diameter match the existing simulation
datums, preserving axle/joint sound timing. Couplers, doors, shutters and
interior fittings are visual/static; dynamic coupler tension/compression and
operating coach doors are not implemented. ICF source screw links depict their
authored hanging state; WAP-7 transition hardware is not a certified coupling
model.

## Rebuild and verify

`tools/coach_v02_sources.json` pins source paths and Git blob hashes. Download
with `tools/fetch_port_sources.mjs` to `.local/coach-v02-source`, then run
`tools/blender/port_tf3_assets.py` in background Blender with selected `icf_*`
and `lhb_*` IDs. The existing WAP-7 and VB pins remain separate. The converter
never saves over source masters and disables their embedded scripts.

The material compiler stages shader definitions in `.local/<id>-materials.json`;
install them with Godot MCP, then rescan/import. Close the editor, run
`python tools/configure_coach_imports.py`, then import again. This disables mesh
compression so authored material coordinates stay full precision, enables marking
mipmaps and disables name-suffix processing. In particular, `_alpha` in the LHB
glass material is an authored identifier, not a Godot import instruction.

Checks: `tools/check_coach_port.py` verifies glTF geometry, shader presence, texture hashes,
mechanical datums and capacities; `tools/blender/check_coach_sources.py` performs
a separate read-only census of every visible source object and evaluated triangle.
Native asset checks exercise train articulation and audio geometry on straight
and curved track. `tools/check_coach_detail.gd` reviews all fourteen classes through
the actual adapter in exterior, aisle and seat views. `tools/check_coach_traffic.gd`
exercises the Kerala scene, first/middle/last coach controls and audio
axle geometry, and records native frame times. Run these two with a graphics device;
they save review images under `.local/`. Required simulation tests remain
`tests/run_tests.gd`.
Pass `-- --vb-ec` to the native detail check to review the three updated VB EC
masters in the same way.

Playtest: F9 selects ICF or LHB. V enters a passenger view; PgUp/PgDn walks
through the current service's coaches, Home switches aisle/seat and arrow keys change bays.
Inspect 1A privacy walls, 2A curtains, folded sleeper berths, CC chairs, GS benches,
window openings, exterior class lettering and underframe running gear. Alt+1/2/3
still selects the first, middle or trailing passenger coach on a traffic service.

R10 replaces the demonstration rakes with [full-length service profiles](rakes.md).
Every ICF coach remains blue. LHB exterior body paint is red across classes;
the runtime override changes only three RGB inputs in the original Class_livery
shader, retaining grey panels, markings, interiors and all surface detail.

## Light thrown back from floor and seats (28 December 2026)

The undersides of the berths were pure black at midday. The ceiling lamps hang above them, no
window looks at them, and the baked occlusion takes the sky's light away there.
`ReturnedLight` in `game/ported_train_view.gd` stands for what the floor and the seats throw
back: one weak light from straight below, without shadow, on the interior layer only.

- It is a directional light, not lamps at seat height. A lamp would light the near berths
  and leave the next bay dark, and every neighbour coach would need its own. This one is the same all
  along the rake, so nothing changes when you walk into the next coach.
- `returned_day` 0.22, `returned_night` 0.10. By day it is mostly window light; at night it is
  the lamps' own light, and more of it makes the coach look flat.
- It has a sheen (`light_specular` 1.5): the undersides of the LHB berths are satin steel and
  show nothing else of a light. They stay darker than the blue ICF ones.
- It is on in every coach of a hauled rake. It is off in locomotives and in the units (MEMU,
  EMU, DEMU, Vande Bharat), which have no berths and look as before.

## The saloon's lamps in dark weather (28 December 2026)

The lamps went by the hour alone. In heavy rain at 10:20 an AC coach was nearly black: a cloudy sky sends little light
in past the curtains, and the lamps stood at the faint level of a bright day. Now they also go by how dark the cloud
makes it (`saloon_lamps()` in `game/ported_train_view.gd`): as before under a clear or closed dry sky, a little up in light
rain, full from heavy rain on. Cab lamps still go by the hour and the tunnel: a driver has them off by day.

At night the bays of the LHB coaches were black from the top berth down. The two middle ceiling lamps throw shadows, and
nothing put back the light that walls and berths throw into them. At a platform it did not show, because the platform's
own lamps come in. Their shadow now takes six tenths of the light in coaches with berths (`berth_shadow`). Measured at
21:00 in open country on a wall in the berth's shadow, in linear light: 3A .001 before, .031 now; SL .003 before, .093
now. A wall in the lamps' own light stays as it was (.09 and .18). Units have no berths and keep full shadows.

## Windows of the MEMU and the other plain-glass coaches (28 December 2026)

Where a doorway is cut out of a body, the body's plain materials become shader materials
(`passenger_portals.gd as_shader_material`), its glass too. The game then no longer knew it
as glass. From inside, the upper window panes of a MEMU stayed dark sheets by day and plain
cream sheets at night (the glow meant for people outside). From outside they kept the light
of the moment the train was made. The glass now carries its mark along (`plain_glass`,
`lit_window`): it is cleared for the coach you are in, and its glow follows the night.
The second windscreen and the side windows of the unit cabs were dark for the same reason and
are clear now. A toilet's frosted pane stays frosted.

## Lettering (29 December 2026)

Signs are geometry: each letter is a small flat piece in the baked model. In the LHB coaches forty of them read
backwards: WC on the toilet doors, LINEN in the 1A, and the class over the saloon doors at both ends. They were so in
the source masters. Two more faults came up:

- In the gj94 coaches (Amrit Bharat, Antyodaya, Garib Rath, Humsafar, Tejas, Vistadome), the generator car, the EMU, MEMU and
  DEMU, some signs had their only faces towards the wall: EXIT over the end doors was an empty green plate, half of the
  berth numbers were empty blue ones.
- In the ICF 1A the names of the cabins and coupés hung in the open doorway, below the header they belong on, and read
  backwards from inside. The numbers of the bays in the ICF 2A, 3A and Sleeper hung in the open side of the bay. The names
  are on the header now, and the numbers on the ends of the partitions, as in the LHB coaches.

`tools/blender/lettering.py` finds lettering in every surface of every vehicle, by comparing each small piece with letters
as they are and mirrored, and asks from which side it can be seen. With `--mend` it mirrors, turns or moves the line in
place in the baked files. **After a new port from the masters run it again with `--mend`**, or the faults come back.
What was changed stands in each model (`extras.lettering`) and in the catalogue. `tests/test_lettering.gd` reads the signs of
25 coaches. Left as they are, because nobody can see them: PANTRY / STORAGE in the Vande Bharat (between two walls), SPEED
RECORDER on its desk (behind the gauge), CAB 1 and CAB 2 in the WAP-7 (behind the lining).

### Hindi

The gj94 masters set their Hindi with Blender's text object, which puts one letter behind the other. Devanagari needs
more: a short i stands before its consonant, letters without a vowel join the next one, signs above and below sit on
their letter. On the noses of the EMU, MEMU and DEMU the font had no Devanagari at all, and the words were a row of nine
empty boxes, six and three: as many as "भारतीय रेल" has letters and signs, and the same words stand on the coaches.

`tools/hindi_words.gd` shapes the words with Godot's text server and keeps their outlines in
`tools/blender/hindi_words.json`. `tools/blender/hindi_lettering.py` sets each word again in the masters' way, lays both
pictures over every line of letters, and so knows which word a line is and how it was set; with `--mend` it puts the
shaped word in its place, with the same letter height, foot, middle, depth and material. Only the class
names of the Garib Rath and the pantry car come down 3 cm: the gutter cut off their tops. **After a new port run it with
`--mend` too.** What was changed stands under `hindi` in `extras.lettering` and in the catalogue.
`tests/test_lettering.gd` looks for rows of empty boxes in all gj94 and Vande Bharat models.
