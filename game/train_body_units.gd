extends RefCounted
## The outside of the multiple units (MEMU, DEMU, suburban EMU) and the Vande Bharat driving
## car's nose, for the rain water on them (game/train_body_profiles.gd, which takes these as
## entries of its SHAPES). In the model's frame: rail top y = 0, length along z, the cab at -z.
## Measured from the models exported from the game (the train water lab's tools/measure_profile.gd,
## tools/side_map.gd, tools/front_profile.gd, 8 December 2026). In the game every car of a unit
## uses the one driving car's model (sim/stock/ported_stock.gd IR_UNITS), every other car turned.
##
## Keys besides those every entry has (section, z0, z1, ground), and besides the standard holes,
## doors, glass/glass_in and lips (game/train_body_profiles.gd):
##   strip: the rain strip along the cantrail and over the doors (MEMU and DEMU 3.23-3.30 m up,
##     2-4.5 cm proud; EMU 3.20-3.28 m): {height, out (its edge's half-width), spouts [[z, share],
##     ...]}. It takes the roof's water to where it sheds it, the car ends and the ends of the
##     drip mouldings over the doors, and above rain .85 it brims over from its edge along the car
##     (game/train_body_gutter.gd). A strip is a gutter for the side's water: only in a
##     cloudburst does the roof's water come over it, roof_share of it (as an ICF's gutter).
##   roof_share: the share of the roof's water that comes over the top of the strip of side (or
##     of a front) when it does (game/train_body_drops.gd roof_share).
##   front: the cab front or nose as a strip of its own: rows [[height, z of the face on the
##     centre line, half-width, how far the face falls back at that half-width], ...] from its
##     lower edge up, the ground under its lower edge, and its own roof_share (the roof's water
##     that comes forward over the top of the face). The half-width is where the face is still
##     within a few centimetres of the parabola: no drops are drawn round the corners, where
##     they would stand off the body.

## MEMU driving motor car (ir_memu_dmc, Kerala's everyday train): flat steel sides 1.628 m out,
## the lower edge 1.02 m up, two pairs of sliding doors a side, twelve barred windows 0.9 m wide
## (the lower half open behind bars, 1.97-2.40 m: holes; the upper half a pane 4.2 cm in from the
## skin, 2.40-2.75 m: glass), the doorways' steps (lips) and the footstep under the cab door, a flat cab front leaning back over the windscreens.
const MEMU := {
	section = [[1.02, 1.625], [1.10, 1.628], [3.22, 1.628]], z0 = -10.45, z1 = 10.5, ground = -0.19,
	roof_share = 0.5,
	holes = [[-8.40, -7.50, 1.97, 2.40, 0], [-7.25, -6.35, 1.97, 2.40, 0], [-3.92, -3.02, 1.97, 2.40, 0], [-2.77, -1.87, 1.97, 2.40, 0],
		[-1.63, -0.73, 1.97, 2.40, 0], [-0.47, 0.43, 1.97, 2.40, 0], [0.68, 1.58, 1.97, 2.40, 0], [1.83, 2.73, 1.97, 2.40, 0],
		[2.98, 3.88, 1.97, 2.40, 0], [4.13, 5.03, 1.97, 2.40, 0], [7.58, 8.48, 1.97, 2.40, 0], [8.73, 9.63, 1.97, 2.40, 0]],
	glass = [[-8.40, -7.50, 2.40, 2.75, 0], [-7.25, -6.35, 2.40, 2.75, 0], [-3.92, -3.02, 2.40, 2.75, 0], [-2.77, -1.87, 2.40, 2.75, 0],
		[-1.63, -0.73, 2.40, 2.75, 0], [-0.47, 0.43, 2.40, 2.75, 0], [0.68, 1.58, 2.40, 2.75, 0], [1.83, 2.73, 2.40, 2.75, 0],
		[2.98, 3.88, 2.40, 2.75, 0], [4.13, 5.03, 2.40, 2.75, 0], [7.58, 8.48, 2.40, 2.75, 0], [8.73, 9.63, 2.40, 2.75, 0],
		[-10.25, -9.60, 2.22, 2.98, 0, 0.028]],
	glass_in = 0.042,
	doors = [[-5.95, -4.65, 1.24, 3.25, 0], [5.75, 7.05, 1.24, 3.25, 0]],
	lips = [[-5.95, -4.65, 1.21, 1.653], [5.75, 7.05, 1.21, 1.653], [-10.45, -10.0, 0.80, 1.45]],
	strip = {height = 3.23, out = 1.66, spouts = [[-10.36, 1.0], [10.62, 1.0], [-6.00, 0.35], [-4.61, 0.35], [5.70, 0.35], [7.09, 0.35]]},
	front = {rows = [[0.72, -10.68, 1.45, 0.02], [1.00, -10.69, 1.45, 0.03], [2.10, -10.67, 1.45, 0.03],
		[2.20, -10.64, 1.45, 0.03], [3.20, -10.30, 1.45, 0.03], [3.30, -10.24, 1.42, 0.05], [3.40, -10.21, 1.35, 0.08],
		[3.50, -10.12, 1.30, 0.10], [3.60, -10.06, 1.20, 0.14], [3.70, -9.92, 1.05, 0.14]], ground = 0.0, roof_share = 0.5}}

## DEMU power car (ir_demu_dpc): the MEMU's shell; four radiator grilles behind the cab, one pair
## of doors forward of the saloon and one aft; its cab front leans back less than the MEMU's.
const DEMU := {
	section = [[1.02, 1.625], [1.10, 1.628], [3.22, 1.628]], z0 = -10.45, z1 = 10.5, ground = -0.19,
	roof_share = 0.5,
	holes = [[-0.35, 0.55, 1.97, 2.40, 0], [0.80, 1.70, 1.97, 2.40, 0], [1.95, 2.85, 1.97, 2.40, 0], [3.10, 4.00, 1.97, 2.40, 0],
		[4.25, 5.15, 1.97, 2.40, 0], [7.58, 8.48, 1.97, 2.40, 0], [8.73, 9.63, 1.97, 2.40, 0], [-8.68, -7.32, 1.80, 3.10, 0],
		[-7.02, -5.65, 1.80, 3.10, 0], [-5.35, -4.00, 1.80, 3.10, 0], [-3.70, -2.35, 1.80, 3.10, 0]],
	glass = [[-0.35, 0.55, 2.40, 2.75, 0], [0.80, 1.70, 2.40, 2.75, 0], [1.95, 2.85, 2.40, 2.75, 0], [3.10, 4.00, 2.40, 2.75, 0],
		[4.25, 5.15, 2.40, 2.75, 0], [7.58, 8.48, 2.40, 2.75, 0], [8.73, 9.63, 2.40, 2.75, 0], [-10.22, -9.62, 2.22, 2.97, 0, 0.028]],
	glass_in = 0.042,
	doors = [[-2.20, -1.00, 1.24, 3.25, 0], [5.80, 7.00, 1.24, 3.25, 0]],
	lips = [[-2.20, -1.00, 1.21, 1.653], [5.80, 7.00, 1.21, 1.653], [-10.45, -10.0, 0.80, 1.45]],
	strip = {height = 3.23, out = 1.66, spouts = [[-10.36, 1.0], [10.62, 1.0], [-2.25, 0.35], [-0.95, 0.35], [5.75, 0.35], [7.05, 0.35]]},
	front = {rows = [[0.72, -10.68, 1.45, 0.02], [1.00, -10.69, 1.45, 0.03], [2.10, -10.67, 1.45, 0.03],
		[2.20, -10.66, 1.45, 0.03], [3.20, -10.47, 1.45, 0.03], [3.30, -10.42, 1.42, 0.05], [3.40, -10.40, 1.35, 0.08],
		[3.50, -10.32, 1.30, 0.10], [3.60, -10.27, 1.20, 0.14], [3.70, -10.15, 1.05, 0.14]], ground = 0.0, roof_share = 0.5}}

## Suburban EMU motor car (ir_emu_dmc): wider (1.837 m out), three wide doorways a side that
## stand open (no doors), the lower edge 1.00 m up.
const EMU := {
	section = [[1.00, 1.835], [1.08, 1.837], [3.18, 1.837]], z0 = -10.0, z1 = 10.1, ground = -0.19,
	roof_share = 0.5,
	holes = [[-7.65, -6.80, 1.97, 2.40, 0], [-3.92, -3.07, 1.97, 2.40, 0], [-2.77, -1.92, 1.97, 2.40, 0], [-1.63, -0.77, 1.97, 2.40, 0],
		[1.78, 2.63, 1.97, 2.40, 0], [2.93, 3.78, 1.97, 2.40, 0], [4.07, 4.93, 1.97, 2.40, 0], [7.40, 8.28, 1.97, 2.40, 0],
		[8.53, 9.43, 1.97, 2.40, 0], [-5.95, -4.45, 1.21, 3.22, 0], [-0.25, 1.25, 1.21, 3.22, 0], [5.45, 6.95, 1.21, 3.22, 0]],
	glass = [[-7.65, -6.80, 2.40, 2.75, 0], [-3.92, -3.07, 2.40, 2.75, 0], [-2.77, -1.92, 2.40, 2.75, 0], [-1.63, -0.77, 2.40, 2.75, 0],
		[1.78, 2.63, 2.40, 2.75, 0], [2.93, 3.78, 2.40, 2.75, 0], [4.07, 4.93, 2.40, 2.75, 0], [7.40, 8.28, 2.40, 2.75, 0],
		[8.53, 9.43, 2.40, 2.75, 0], [-9.91, -9.31, 2.22, 2.97, 0, 0.03]],
	glass_in = 0.044,
	lips = [[-5.95, -4.45, 1.18, 1.86], [-0.25, 1.25, 1.18, 1.86], [5.45, 6.95, 1.18, 1.86]],
	strip = {height = 3.20, out = 1.86, spouts = [[-10.06, 1.0], [10.36, 1.0], [-6.00, 0.35], [-4.40, 0.35], [-0.30, 0.35], [1.30, 0.35], [5.40, 0.35], [7.00, 0.35]]},
	front = {rows = [[0.72, -10.38, 1.45, 0.02], [0.90, -10.38, 1.70, 0.07], [2.10, -10.34, 1.70, 0.05],
		[2.20, -10.31, 1.70, 0.05], [3.20, -10.07, 1.70, 0.05], [3.30, -10.01, 1.65, 0.07], [3.40, -9.99, 1.55, 0.10],
		[3.50, -9.91, 1.45, 0.12], [3.60, -9.85, 1.30, 0.20], [3.70, -9.68, 1.10, 0.20]], ground = 0.0, roof_share = 0.5}}

## The Chennai suburban EMU (ir_chn_*), written from the coaches' own layout
## (tools/blender/chennai_emu/layout.py): sides 1.829 m out, open doorways 1.25 m wide, windows in
## pairs with the lower half open. The motor coach's middle doorway is shut by a louvred leaf.
const CHENNAI_MOTOR := {
	section = [[0.96, 1.831], [1.00, 1.829], [3.18, 1.829]], z0 = -10.0, z1 = 10.2, ground = -0.19,
	roof_share = 0.5,
	holes = [[-6.01, -5.21, 1.96, 2.41, 0], [-4.97, -4.17, 1.96, 2.41, 0], [-1.61, -0.81, 1.96, 2.41, 0], [-0.57, 0.23, 1.96, 2.41, 0], [2.99, 3.79, 1.96, 2.41, 0],
		[4.03, 4.83, 1.96, 2.41, 0], [7.59, 8.39, 1.96, 2.41, 0], [8.63, 9.43, 1.96, 2.41, 0], [-3.61, -2.36, 1.21, 3.16, 0], [5.59, 6.84, 1.21, 3.16, 0]],
	glass = [[-6.01, -5.21, 2.45, 2.89, 0], [-4.97, -4.17, 2.45, 2.89, 0], [-1.61, -0.81, 2.45, 2.89, 0], [-0.57, 0.23, 2.45, 2.89, 0], [2.99, 3.79, 2.45, 2.89, 0],
		[4.03, 4.83, 2.45, 2.89, 0], [7.59, 8.39, 2.45, 2.89, 0], [8.63, 9.43, 2.45, 2.89, 0], [-9.19, -8.75, 2.29, 2.95, 0, 0.02]],
	glass_in = 0.024,
	lips = [[-3.61, -2.36, 1.185, 1.849], [5.59, 6.84, 1.185, 1.849]],
	strip = {height = 3.21, out = 1.859, spouts = [[-10.12, 1.0], [10.34, 1.0], [-3.66, 0.35], [-2.31, 0.35], [5.54, 0.35], [6.89, 0.35]]},
	front = {rows = [[1.00, -10.33, 1.60, 0.01], [1.25, -10.36, 1.60, 0.01], [2.00, -10.36, 1.60, 0.01], [2.30, -10.34, 1.60, 0.01], [2.60, -10.32, 1.60, 0.01],
		[2.90, -10.29, 1.60, 0.01], [3.20, -10.26, 1.60, 0.01], [3.42, -10.21, 1.50, 0.01], [3.55, -10.09, 1.30, 0.01]], ground = 0.0, roof_share = 0.5}}
const CHENNAI_TRAILER := {
	section = [[0.96, 1.831], [1.00, 1.829], [3.18, 1.829]], z0 = -10.2, z1 = 10.2, ground = -0.19,
	roof_share = 0.5,
	holes = [[-9.74, -8.94, 1.96, 2.41, 0], [-6.21, -5.41, 1.96, 2.41, 0], [-5.17, -4.37, 1.96, 2.41, 0], [-1.61, -0.81, 1.96, 2.41, 0], [-0.57, 0.23, 1.96, 2.41, 0],
		[2.99, 3.79, 1.96, 2.41, 0], [4.03, 4.83, 1.96, 2.41, 0], [7.59, 8.39, 1.96, 2.41, 0], [8.63, 9.43, 1.96, 2.41, 0], [-8.21, -6.96, 1.21, 3.16, 0],
		[-3.61, -2.36, 1.21, 3.16, 0], [0.99, 2.24, 1.21, 3.16, 0], [5.59, 6.84, 1.21, 3.16, 0]],
	glass = [[-9.74, -8.94, 2.45, 2.89, 0], [-6.21, -5.41, 2.45, 2.89, 0], [-5.17, -4.37, 2.45, 2.89, 0], [-1.61, -0.81, 2.45, 2.89, 0], [-0.57, 0.23, 2.45, 2.89, 0],
		[2.99, 3.79, 2.45, 2.89, 0], [4.03, 4.83, 2.45, 2.89, 0], [7.59, 8.39, 2.45, 2.89, 0], [8.63, 9.43, 2.45, 2.89, 0]],
	glass_in = 0.024,
	lips = [[-8.21, -6.96, 1.185, 1.849], [-3.61, -2.36, 1.185, 1.849], [0.99, 2.24, 1.185, 1.849], [5.59, 6.84, 1.185, 1.849]],
	strip = {height = 3.21, out = 1.859, spouts = [[-10.34, 1.0], [10.34, 1.0], [-8.26, 0.35], [-6.91, 0.35], [-3.66, 0.35], [-2.31, 0.35], [0.94, 0.35], [2.29, 0.35], [5.54, 0.35], [6.89, 0.35]]}}

## The Vande Bharat driving car's nose (vb_dtc): upright and well rounded in plan below the
## windscreen (to 2.1 m), the windscreen leaning back about 50 degrees from 2.2 to 3.3 m, then
## the roof's nose. Its lower edge is the fairing 0.75 m up.
const VB_NOSE := {rows = [[0.75, -11.50, 1.10, 0.22], [1.00, -11.73, 1.25, 0.25], [1.20, -11.78, 1.40, 0.22],
	[1.60, -11.78, 1.40, 0.22], [1.80, -11.75, 1.45, 0.15], [2.10, -11.67, 1.45, 0.10], [2.20, -11.63, 1.45, 0.10],
	[2.40, -11.42, 1.45, 0.12], [2.60, -11.14, 1.40, 0.15], [2.80, -10.89, 1.40, 0.22], [3.00, -10.64, 1.40, 0.20],
	[3.20, -10.40, 1.40, 0.22], [3.40, -10.25, 1.20, 0.30], [3.60, -9.88, 1.20, 0.25], [3.80, -9.51, 1.05, 0.20],
	[3.95, -9.15, 0.90, 0.22]], ground = 0.0}
