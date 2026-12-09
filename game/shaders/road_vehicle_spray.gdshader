shader_type spatial;
// Spray thrown up behind road vehicles on wet roads (game/road_traffic_sim.gd writes one instance
// per vehicle, game/geographic_road_traffic.gd draws them; docs/wet-weather.md "Roads").
// The instance's basis: x the vehicle's width, y how high the spray rises, z (towards the back)
// how far it trails; INSTANCE_CUSTOM.r how thick it is (0..1, from the water on the road and the
// speed), .g the speed (m/s), .b a seed. A camera-facing card behind the vehicle, its mist
// drifting back and down in the shader. Lit by the scene (a soft grey in daylight, dark at night,
// lit only where a lamp reaches it): never a glow of its own.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert, specular_disabled;

varying float thick;
varying float speed;
varying float seed;
varying vec2 size;

float sh(vec2 p){ return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float sn(vec2 p){
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(sh(i),sh(i+vec2(1,0)),f.x),mix(sh(i+vec2(0,1)),sh(i+vec2(1)),f.x),f.y);
}

void vertex() {
	thick=INSTANCE_CUSTOM.r;
	speed=INSTANCE_CUSTOM.g;
	seed=INSTANCE_CUSTOM.b;
	vec3 wx=MODEL_MATRIX[0].xyz, wy=MODEL_MATRIX[1].xyz, wz=MODEL_MATRIX[2].xyz;
	float width=length(wx), height=length(wy), trail=length(wz);
	vec3 back=normalize(wz);
	// The cloud's middle: behind the vehicle, half the trail back, a third of its height up.
	vec3 centre=MODEL_MATRIX[3].xyz+back*trail*.5+vec3(0.0,height*.35,0.0);
	vec3 to_cam=CAMERA_POSITION_WORLD-centre;
	// Seen from behind or ahead: as wide as the vehicle; from the side: as long as the trail.
	vec3 flat_cam=normalize(vec3(to_cam.x,0.0,to_cam.z)+vec3(1e-4,0.0,0.0));
	float side=abs(dot(flat_cam,normalize(wx)));
	float w=mix(width*1.25,trail,side);
	size=vec2(w,height);
	vec3 right=normalize(cross(vec3(0.0,1.0,0.0),flat_cam));
	vec3 up=vec3(0.0,1.0,0.0);
	vec3 world=centre+right*VERTEX.x*w+up*(VERTEX.y*height);
	world+=flat_cam*.2;
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(1,0,0,0),vec4(0,1,0,0),vec4(0,0,1,0),vec4(world,1.0));
	VERTEX=vec3(0.0);
	NORMAL=flat_cam;
}

void fragment() {
	vec2 uv=UV; // x across 0..1, y 0 top .. 1 ground
	float h=1.0-uv.y;
	// Densest low and in the middle, thinning up and out; billowing, drifting back.
	float shape=smoothstep(0.0,.35,uv.x)*(1.0-smoothstep(.65,1.0,uv.x));
	float vertical=(1.0-smoothstep(.15,1.0,h))*smoothstep(0.0,.08,h+.02);
	vec2 q=vec2(uv.x*size.x,h*size.y)*1.6+vec2(seed*17.0,-TIME*max(speed*.18,1.0));
	float n=sn(q)*.55+sn(q*2.3+vec2(3.1,TIME*1.3))*.30+sn(q*5.1)*.15;
	float a=shape*vertical*smoothstep(.25,.75,n+.25*thick)*thick*.55;
	ALBEDO=vec3(.62,.64,.64);
	ROUGHNESS=1.0;
	ALPHA=clamp(a,0.0,.6);
	// Fade very near the eye (a spray a few cm from the lens is a grey sheet).
	ALPHA*=smoothstep(1.5,5.0,length(VERTEX));
}
