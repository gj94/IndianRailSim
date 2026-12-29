// Where the screen copy has a hole. Soft-edged leaves (alpha_to_coverage: scenery_scanned_leaf,
// scenery_impostor, verge_growth) are drawn in the transparent pass, after the copy that water on
// glass bends (hint_screen_texture) is taken; their depth is written before it, so neither the
// ground nor the sky is there either: the copy is exactly black, and every broad-leaved tree, shrub
// and verge plant was a black shape through a wet windscreen (23 Dec 2026). They are in the picture
// itself by the time the glass is drawn, so where the copy has a hole the glass lets the picture
// through instead (its alpha drops), and keeps only its own shading and lights.
// The copy's smaller sizes hold a patch of numbers below nothing beside very large ones, some frames, among the leaves. Nobody sees
// the patch itself, but wet glass blooms with what it reads there, and it was a white blot for a frame (29 Dec 2026): GLASS_CLEAN
// takes such a sample for a hole.
// Macros, not functions: the engine does not take the screen copy as a function's argument.
#define GLASS_HOLE_AT(copy, at) (dot(textureLod(copy, at, 0.0).rgb, vec3(1.0)) < 1e-5 ? 1.0 : 0.0)
// The share of a blurred sample (`reach` in uv round `at`) that is hole.
#define GLASS_HOLE(copy, at, reach) ((GLASS_HOLE_AT(copy, at) * 2.0 \
	+ GLASS_HOLE_AT(copy, (at) + vec2((reach).x, 0.0)) + GLASS_HOLE_AT(copy, (at) - vec2((reach).x, 0.0)) \
	+ GLASS_HOLE_AT(copy, (at) + vec2(0.0, (reach).y)) + GLASS_HOLE_AT(copy, (at) - vec2(0.0, (reach).y))) / 6.0)
#define GLASS_CLEAN(colour) (min(min(colour.r, colour.g), colour.b) > -0.001 && dot(colour, vec3(1.0)) < 600.0 ? max(colour, vec3(0.0)) : vec3(0.0))
