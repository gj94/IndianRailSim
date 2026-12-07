@tool
extends CompositorEffect
## Rain through temporal anti-aliasing (docs/weather.md).
##
## Godot's TAA (taa_resolve.glsl, after Spartan Engine) blends a sixteenth of the new frame
## into the history, less still where the new frame differs much from it ("reduce
## flickering"), and transparent things write no motion. A raindrop's streak is somewhere
## else every frame, so under TAA it showed at about 1 % of its brightness: rain was
## invisible with the game's default anti-aliasing.
##
## The rain's shaders mark their pixels: they draw with subtractive blending, negated light
## and an alpha of 1.5, which adds their light to the colour as before but drives the colour
## buffer's alpha below zero (opaque surfaces leave 1, the sky 0, additive transparents more;
## nothing else lowers it below zero). After the transparent pass and before TAA, this
## effect finds those pixels and
## gives them a motion that reprojects off the screen, so TAA takes this frame's colour
## there (game/shaders: weather_rain_streak, weather_splash_draw). Elsewhere TAA works as
## before. Costs one full-screen compute pass (a few hundredths of a millisecond) while it
## rains and TAA or FSR 2 is on; otherwise it is disabled.
const SOURCE := """
#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D colour;
layout(rg16f, set = 0, binding = 1) uniform image2D motion;
layout(push_constant, std430) uniform Params { vec2 size; float threshold; float debug; } params;
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	if (p.x >= int(params.size.x) || p.y >= int(params.size.y)) return;
	vec4 c = imageLoad(colour, p);
	if (params.debug > 1.5) { imageStore(colour, p, vec4(vec3(clamp(c.a, 0.0, 2.0) * .25), 1.0)); return; }
	if (c.a < -params.threshold) {
		imageStore(motion, p, vec4(-4.0, -4.0, 0.0, 0.0));
		imageStore(colour, p, params.debug > 0.5 ? vec4(4.0, 0.0, 4.0, 1.0) : vec4(c.rgb, 1.0));
	}
}
"""
var rd: RenderingDevice
var shader: RID
var pipeline: RID
var failed := false
## Development (--weather-taa-debug): marked pixels drawn magenta.
var debug := 0

func _init() -> void:
	effect_callback_type=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors=true
	access_resolved_color=true
	enabled=false

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and rd!=null:
		if shader.is_valid():rd.free_rid(shader)

func _setup() -> bool:
	if failed:return false
	if pipeline.is_valid():return true
	rd=RenderingServer.get_rendering_device()
	if rd==null:failed=true;return false
	var source:=RDShaderSource.new()
	source.language=RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute=SOURCE
	var spirv:=rd.shader_compile_spirv_from_source(source)
	if not spirv.compile_error_compute.is_empty():
		push_error("weather_rain_taa: "+spirv.compile_error_compute);failed=true;return false
	shader=rd.shader_create_from_spirv(spirv)
	if not shader.is_valid():failed=true;return false
	pipeline=rd.compute_pipeline_create(shader)
	return pipeline.is_valid()

func _render_callback(callback_type: int, render_data: RenderData) -> void:
	if callback_type!=EFFECT_CALLBACK_TYPE_POST_TRANSPARENT or not _setup():return
	var buffers: RenderSceneBuffersRD=render_data.get_render_scene_buffers()
	if buffers==null:return
	var size: Vector2i=buffers.get_internal_size()
	if size.x==0 or size.y==0:return
	if not buffers.has_texture("render_buffers","velocity"):return
	for view in buffers.get_view_count():
		var colour: RID=buffers.get_color_layer(view)
		var motion: RID=buffers.get_velocity_layer(view)
		if not colour.is_valid() or not motion.is_valid():continue
		var a:=RDUniform.new();a.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE;a.binding=0;a.add_id(colour)
		var b:=RDUniform.new();b.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE;b.binding=1;b.add_id(motion)
		var set:=UniformSetCacheRD.get_cache(shader,0,[a,b])
		var push:=PackedFloat32Array([size.x,size.y,.05,float(debug)]).to_byte_array()
		var list:=rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,pipeline)
		rd.compute_list_bind_uniform_set(list,set,0)
		rd.compute_list_set_push_constant(list,push,push.size())
		rd.compute_list_dispatch(list,(size.x+7)/8,(size.y+7)/8,1)
		rd.compute_list_end()
