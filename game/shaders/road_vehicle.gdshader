shader_type spatial;
// Road vehicles (game/road_vehicles.gd, game/geographic_road_traffic.gd), one MultiMesh per
// kind and detail level. Vertex colour alpha is the surface class (road_vehicles.gd CLASS
// consts / 15); INSTANCE_CUSTOM.rgb is the vehicle's paint, .a its accent index (0-15)
// plus 16 while it brakes, plus 32 while it stands with its engine running, plus 64 times its speed in sixteenths of a metre a second: the
// traffic is stepped ten times a second (docs/road-life.md) and between steps each vehicle
// runs on along its own length by its speed times `run_age` (seconds of traffic since the step
// the buffer is of), here in the vertex shader. Lamps glow from the material's `night` (0 day .. 1 night):
// emissive surfaces only, no lights.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float night : hint_range(0.0, 1.0) = 0.0;
// How dark it really is: `night` also rises by day in heavy rain, when drivers put their lamps on. The tubes in a
// bus, which light its windows up as white panels at night, are hardly seen by day.
uniform float dark : hint_range(0.0, 1.0) = 0.0;
uniform float run_age = 0.0;
// Reads only the camera's wetness, never a place's: no ground or land map sampler bound.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"

const vec3 ACCENTS[16] = vec3[16](vec3(.035,.035,.035), vec3(.93,.72,.07), vec3(.10,.42,.20), vec3(.90,.89,.84),
	vec3(.70,.07,.05), vec3(.09,.22,.62), vec3(.42,.06,.10), vec3(.86,.80,.62),
	vec3(.55,.12,.40), vec3(.95,.45,.06), vec3(.25,.55,.70), vec3(.45,.40,.32),
	vec3(.62,.64,.62), vec3(.80,.18,.25), vec3(.20,.30,.20), vec3(.60,.30,.15));

varying flat float surface;
varying flat float braking;
varying vec3 tone;
// Road grime (docs/house-weathering.md): dust thrown up from the road on the lower
// body, rain runs under the windows, a dusty roof and faded paint; buses' open windows
// with some canvas shutters let down. 0 is the clean look (TRAIN_GAME_NO_HOUSE_WEAR=1).
uniform float grime = 1.0;
varying vec3 body_pos;
varying vec3 body_normal;
varying flat float grime_seed;
varying flat vec3 body_paint;
float g_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float g_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
	return mix(mix(g_hash(i), g_hash(i + vec2(1, 0)), f.x), mix(g_hash(i + vec2(0, 1)), g_hash(i + vec2(1)), f.x), f.y);
}

void vertex() {
	surface = floor(COLOR.a * 15.0 + .5);
	float code = mod(INSTANCE_CUSTOM.a, 64.0);
	VERTEX.z -= floor(INSTANCE_CUSTOM.a / 64.0) * .0625 * run_age;
	// 32: standing with its engine running (road life): the body trembles at idle, and a
	// two-wheeler's rider has the left foot down (surface 11 is that shin).
	float standing = step(31.5, code);
	code -= 32.0 * standing;
	if (standing > .5) {
		float seed = fract(dot(INSTANCE_CUSTOM.rgb, vec3(12.989, 78.233, 37.719)) * 43.758);
		VERTEX.y += .0016 * sin(TIME * (48. + 14. * seed) + seed * 40.) * step(.35, VERTEX.y);
		if (surface == 11.0 && VERTEX.y < .55) {
			VERTEX.y = .035;
			VERTEX.x -= .17;
			VERTEX.z -= .06;
		}
	}
	braking = step(15.5, code);
	int accent = int(mod(floor(code + .5), 16.0));
	vec3 colour = COLOR.rgb;
	if (surface == 1.0) {
		colour *= INSTANCE_CUSTOM.rgb;
	} else if (surface == 2.0) {
		colour *= ACCENTS[accent];
	}
	tone = colour;
	body_pos = VERTEX;
	body_normal = NORMAL;
	grime_seed = fract(dot(INSTANCE_CUSTOM.rgb, vec3(12.989, 78.233, 37.719)) * 43.758);
	body_paint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 albedo = tone;
	float rough = .78;
	float metal = 0.;
	float spec = .45;
	vec3 glow = vec3(0.);
	if (surface == 1. || surface == 2.) {
		// Painted panels: glossy, a little dulled by road dust.
		rough = .36;
		spec = .55;
	} else if (surface == 3.) {
		albedo = vec3(.018, .024, .028);
		rough = .05;
		spec = .9;
	} else if (surface == 4.) {
		albedo = vec3(.82);
		rough = .15;
		spec = .8;
		glow = vec3(1., .92, .76) * night * 6.;
	} else if (surface == 5.) {
		rough = .25;
		glow = vec3(1., .05, .02) * (night * 1.8 + braking * (1.2 + night * 2.));
	} else if (surface == 6.) {
		rough = .93;
		spec = .2;
	} else if (surface == 7.) {
		metal = .75;
		rough = .32;
	} else if (surface == 8.) {
		rough = .62;
		spec = .35;
	} else if (surface == 9.) {
		rough = .3;
		glow = vec3(1., .45, .05) * night * .5;
	} else if (surface == 10.) {
		// A bus's windows: tube lights inside at night.
		albedo = vec3(.02, .026, .03);
		rough = .08;
		spec = .8;
		glow = vec3(.75, .88, .80) * (dark * .55 + (1. - dark) * night * .03);
		if (grime > 0. && abs(body_normal.x) > .7) {
			// Kerala buses run with their side windows open: seat backs in the lower
			// part, and a canvas shutter let down here and there.
			float bay = floor((body_pos.z + 20.) / 1.10);
			float shutter = step(g_hash(vec2(bay, sign(body_pos.x) + grime_seed * 7.)), .22);
			float seat = step(fract((body_pos.y - 1.38) / .98), .34);
			albedo = mix(albedo, vec3(.16, .05, .05) * (.8 + .4 * g_hash(vec2(bay, 3.))), seat * grime);
			// The shutters are the body's colour (aluminium, painted), duller.
			albedo = mix(albedo, body_paint * .55 * (.85 + .3 * g_noise(body_pos.zy * 6.)) * (.8 + .2 * step(.5, fract(body_pos.y * 9.))), shutter * grime);
			rough = mix(rough, .7, max(seat, shutter) * grime);
			spec = mix(spec, .3, max(seat, shutter) * grime);
			glow *= 1. - shutter * grime;
		}
	}
	if (grime > 0. && surface != 4. && surface != 5. && surface != 9. && surface != 10.) {
		float dirty = mix(.35, 1., grime_seed) * grime;
		// Dust thrown up from the road, thickest low down, in blotches.
		float low = 1. - smoothstep(.12, 1.05, body_pos.y);
		float dust = low * (.65 + .35 * g_noise(body_pos.zy * vec2(2.2, 5.))) * dirty;
		// Mud splashed up behind the wheels along the sill.
		float splash = (1. - smoothstep(.10, .80, body_pos.y)) * (.6 + .4 * g_noise(body_pos.zy * vec2(3.0, 8.))) * dirty;
		// Rain runs and dust tide marks down the painted sides.
		float runs = smoothstep(.62, .85, g_noise(vec2(body_pos.z * 7., body_pos.y * .6))) * step(.4, body_pos.y);
		float top = smoothstep(.6, .9, body_normal.y);
		if (surface == 1. || surface == 2.) {
			// Sun-faded paint: chalkier and greyer.
			float lum = dot(albedo, vec3(.3, .59, .11));
			albedo = mix(albedo, vec3(lum) * 1.05, .22 * dirty);
			albedo = mix(albedo, albedo * vec3(.62, .60, .55), runs * .45 * dirty);
			rough = mix(rough, .62, dirty * .6);
		}
		albedo = mix(albedo, vec3(.40, .34, .26), clamp(dust * .85 + top * .30 * dirty, 0., .8));
		albedo = mix(albedo, vec3(.20, .16, .12), splash * .5);
		rough = mix(rough, .9, dust);
		spec = mix(spec, .3, dust);
		if (surface == 3.) albedo = mix(albedo, vec3(.30, .27, .22), top * .4 * dirty);
	}
	if (weather_wetness > 0.0 && surface != 4. && surface != 5.) {
		// Rain (docs/wet-weather.md): wet paint and glass glossier, tyres and grime darker.
		float porous = surface == 6. || surface == 8. ? 1.0 : 0.0;
		albedo *= mix(1.0, mix(.86, .6, porous), weather_wetness);
		rough = mix(rough, mix(.08, .35, porous), weather_wetness);
		spec = mix(spec, .6, weather_wetness);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = glow;
}
