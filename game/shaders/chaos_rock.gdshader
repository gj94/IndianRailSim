shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// What has come down from a cutting (game/chaos/rockfall.gd, docs/chaos-nature.md): blocks of laterite and gneiss
// (loose = true) and the red earth they lie in (loose = false). Both go by one number, `done`: each thing has its own
// moment at which it is taken off the track, and moves by itself then; no script moves anything.
//   blocks: INSTANCE_CUSTOM = its moment, then how far it goes (metres, the scene's own axes); COLOR its stone
//   earth:  UV metres (across, along); UV2 how high it lies now and at the end; CUSTOM0.x its moment;
//           CUSTOM0.yzw the slope at the end (its normal), NORMAL the one at first
uniform bool loose = false;
uniform float done = 0.0;
uniform sampler2D earth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://game/shaders/land_wet.gdshaderinc"
varying vec3 at;           // on the block itself, metres: its grain goes with it
varying vec3 at_n;
varying vec3 world_at;
varying vec3 world_n;
varying vec4 stone;
varying float thin;        // of the earth: how much lies here

void vertex() {
	if (loose) {
		stone = COLOR;
		float t = clamp((done - INSTANCE_CUSTOM.x) / .035, 0.0, 1.0);
		t = t * t * (3.0 - 2.0 * t);
		vec3 go = INSTANCE_CUSTOM.yzw;
		mat3 own = mat3(MODEL_MATRIX);
		vec3 p = own * VERTEX, n = normalize(own * NORMAL);
		at = VERTEX * length(own[0]); at_n = NORMAL;
		float way = length(go.xz);
		if (way > .01) {
			// Levered over and over, as far as it is round.
			vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), go));
			float turn = t * way / max(length(own[0]) * .8, .15), c = cos(turn), s = sin(turn);
			p = p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
			n = n * c + cross(axis, n) * s + axis * dot(axis, n) * (1.0 - c);
			p += go * t + vec3(0.0, .22 * sin(t * PI), 0.0);
		}
		world_at = MODEL_MATRIX[3].xyz + p; world_n = n;
		VERTEX = inverse(own) * p;
		NORMAL = normalize(transpose(own) * n);
	} else {
		// Dug away in bites, not everywhere at once.
		float t = smoothstep(CUSTOM0.x - .05, CUSTOM0.x + .05, done);
		thin = mix(UV2.x, UV2.y, t);
		VERTEX.y += thin;
		NORMAL = normalize(mix(NORMAL, CUSTOM0.yzw, t));
		world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; world_n = NORMAL;
		at = vec3(UV.x, VERTEX.y, UV.y); at_n = NORMAL; stone = vec4(0.0);
	}
}

vec4 on_faces(sampler2D tex, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0)); w /= w.x + w.y + w.z;
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

void fragment() {
	float footprint = length(fwidth(world_at));
	vec3 colour; float rough = .93, height = 0.0, hollow = 1.0;
	float up = world_n.y;
	if (loose) {
		vec3 p = at + stone.a * 7.0;
		vec4 broad = on_faces(noise_tex, p * .45, at_n), fine = on_faces(noise_tex, p * 1.9, at_n);
		if (stone.a < .62) {
			// Laterite: rust red to ochre, pitted like a sponge, pale clay in the pits' rims.
			float pit = smoothstep(.62, .78, fine.a) * (1.0 - smoothstep(.01, .05, footprint));
			colour = mix(vec3(.120, .046, .025), vec3(.26, .125, .062), smoothstep(.3, .75, broad.b));
			colour = mix(colour, vec3(.33, .235, .16), smoothstep(.66, .85, broad.a) * .5);
			colour *= mix(.8, 1.15, fine.b) * (1.0 - .6 * pit);
			height = -pit * .02 + broad.b * .05; hollow = 1.0 - .4 * pit;
		} else {
			// Gneiss: grey, banded, clean where it broke, red earth in its hollows.
			float band = sin(dot(p, vec3(2.1, 5.3, 1.7)) + broad.b * 6.0) * .5 + .5;
			colour = mix(vec3(.17, .165, .155), vec3(.34, .325, .30), band * .5 + broad.b * .5) * mix(.82, 1.14, fine.a);
			height = broad.b * .04; rough = .85;
		}
		colour *= stone.rgb * 2.0;
		// The earth it came down in, on its top and about its foot.
		float dust = smoothstep(.35, .95, up * .6 + broad.b * .8) * .75;
		colour = mix(colour, vec3(.135, .056, .030), dust);
	} else {
		if (thin < .004) discard;
		vec2 uv = mix(at.xz, vec2(at.z, at.y), smoothstep(.55, .85, 1.0 - abs(up))) / 1.9;
		vec4 broad = texture(noise_tex, at.xz * .13), clod = texture(noise_tex, at.xz * .8);
		colour = texture(earth_tex, uv).rgb * mix(vec3(.62, .50, .44), vec3(1.05, .80, .64), smoothstep(.3, .75, broad.b));
		colour *= mix(.72, 1.12, clod.b);
		height = clod.b * .09 + clod.a * .02;
		// Thin at its edge: broken into crumbs over the stones.
		if (thin < .07 && thin / .07 < clod.a * 1.3 - .15) discard;
		hollow = mix(.65, 1.0, smoothstep(.25, .6, clod.b));
	}
	ALBEDO = colour; ROUGHNESS = rough; SPECULAR = .28; AO = hollow; AO_LIGHT_AFFECT = .5;
	if (footprint < .12) {
		vec3 dpdx = dFdx(VERTEX), dpdy = dFdy(VERTEX);
		vec3 r1 = cross(dpdy, NORMAL), r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad * (1.0 - smoothstep(.03, .12, footprint)));
	}
	if (weather_ground_any() > 0.0) {
		vec4 gw = land_water(world_at.xz);
		float wet = land_wetness(world_at.xz, gw, (up - .5) * .5, footprint);
		float porous = loose && stone.a >= .62 ? .45 : 1.0;
		ALBEDO *= mix(1.0, wet_darkening(porous), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(.42, .55, porous), wet);
		SPECULAR = mix(SPECULAR, .4, wet);
		float dist = length(world_at - CAMERA_POSITION_WORLD);
		if (dist < 60.0) EMISSION = wet * (1.0 - smoothstep(40.0, 60.0, dist)) * wet_light_reflections(VERTEX, NORMAL, VIEW_MATRIX, ROUGHNESS);
	}
}
