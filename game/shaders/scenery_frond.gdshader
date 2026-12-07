shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Coconut fronds (scenery_library.gd tune_mesh): the source material, plus leaflets
// that never get thinner on screen than about a pixel. Each leaflet is a strip a few
// centimetres wide whose UV.x runs across it (the tangent points across it too).
// Beyond about 40 m at 1600x900 (80 m at 4K) a leaflet is narrower than a pixel, so
// it lands on some samples and frames and not others: with TAA the crown read as
// half transparent and smeared against the sky as the cab moved. Widening each strip
// to `min_pixels` on screen keeps its coverage solid; near trees are unchanged.
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 albedo_tint = vec3(1.0);
uniform float roughness = .72;
uniform float specular = .2;
uniform float normal_depth = .33;
uniform float leaflet_width = .06;  // metres, a typical source leaflet
uniform float min_pixels = 1.0;     // narrowest a leaflet may be drawn, in pixels
uniform float max_widen = .35;      // metres added at most (keeps far crowns from turning into blobs)
void vertex() {
 // Widened across the leaflet as it shows on screen (across its length and the
 // view ray), not across its own surface: the hanging leaflets of a drooping
 // frond are often seen edge-on, where widening the surface adds nothing.
 vec3 at=(MODELVIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
 float depth=max(-at.z,.1);
 // abs(): the projection's y scale is negative on Direct3D 12 (the renderer since R112),
 // which made `pixel` negative and switched the far-frond widening off.
 float pixel=2.0*depth/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
 float extra=min(max(min_pixels*pixel-leaflet_width*length(MODEL_MATRIX[0].xyz),0.0),max_widen);
 if(extra>0.0) {
  vec3 along=(MODELVIEW_MATRIX*vec4(BINORMAL,0.0)).xyz;
  vec3 across=cross(along,at);
  float size=length(across);
  if(size>1e-6) {
   across/=size;
   // Keep the side each edge already lies on, so the two edges never cross.
   if(dot(across,(MODELVIEW_MATRIX*vec4(TANGENT,0.0)).xyz)<0.0) across=-across;
   VERTEX+=inverse(mat3(MODELVIEW_MATRIX))*(across*(UV.x-.5)*extra);
  }
 }
}
void fragment() {
 ALBEDO=texture(albedo_texture,UV).rgb*albedo_tint;
 NORMAL_MAP=texture(normal_texture,UV).rgb;
 NORMAL_MAP_DEPTH=normal_depth;
 ROUGHNESS=roughness;
 SPECULAR=specular;
}
