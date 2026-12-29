// The pictures of far houses and trees: the body of scenery_impostor.gdshader and tree_card.gdshader.
// No shadows received: a card is flat, so a model's or a neighbour's shadow lay on it
// in horizontal bands (the leaf layers of the casters), the dark streaks on broadleaf
// billboards. The bake already holds each crown's own shading.
uniform sampler2D colour_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float centre_y = 5.0;
uniform float palettes = 1.0;
uniform bool blend_views = false;
uniform float view_count = 8.0;
uniform float atlas_columns = 4.0;
uniform sampler2D window_mask : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_window_mask = false;
uniform float window_night = 0.0;
uniform float window_occupancy = .7;
uniform float world_motion = 0.0; // agent motion (docs/world-motion.md): houses light up a few at a time at dusk
// Trees: the leaf tint their meshes use (scenery_library.gd tune_foliage),
// applied to green texels only so trunks keep their bark colour.
uniform vec3 albedo_tint = vec3(1.0);
uniform bool foliage = false;
// The surface response of the model the picture was baked from (banana blades are
// waxy and catch the sky; most crowns are matt).
uniform float surface_roughness = .88;
uniform float surface_specular = .18;
uniform float cover_edge = .24;
uniform vec3 wood_tint = vec3(1.0);
uniform float surface_through = .18; // light that comes through the leaves, as their model has it
// The trees of game/tree_models.gd: light through the leaves as a share of what they throw back (leaf_light.gdshaderinc),
// and what of the light is left where a crown stands in its own shadow, which a card cannot take.
uniform float leaf_through = 0.0;
uniform float own_shadow = 1.0;
// With the sun behind them their models glow towards the eye (leaf_light.gdshaderinc crown_forward).
uniform float against_sun = .8;
// Their leaves' normals look out of the crown on both faces, so none may be turned round to the eye below.
uniform bool outward = false;
// One point of a picture is the mean of many leaves, some of which face a high sun: how far its normal leans to the sky.
uniform float skyward = 0.0;
// Broadleaf crowns: how far the normal leans out of the crown's middle, as their
// models' leaves do (scenery_scanned_leaf.gdshader crown_share), so both shade alike.
uniform float crown_share = 0.0;
uniform float building_wear = 0.0;
// Hand-over from the full model (scenery_lod.gd). Each billboard carries, in the
// MultiMesh's per-instance data: g where its model batch ends, b how far a tree
// stands from the point that batch is measured from, a which distance setting
// scales the range (0: a billboard with no model, far canopy). The global holds
// the player's distance factors (x vegetation, y building), the hysteresis of a
// model level (z) and the band over which one billboard appears (w), in metres.
global uniform vec4 detail_hand_over;
// How far from the eye every tree has its model (game/near_trees.gd): beyond, for some frames after a jump of the
// camera, the billboards stand in for models that are still being made.
global uniform float near_trees_radius;
varying flat float appear;
varying flat float view_index;
varying flat float next_view;
varying flat float view_blend;
varying flat float palette_index;
varying flat float home_seed;
varying mat3 object_rotation;
varying vec3 object_scale;
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/crown_wet.gdshaderinc"
#ifdef WEED
#include "res://game/shaders/weed.gdshaderinc"
#endif
varying flat float plant_wet; // the film on the crown (land_wet.gdshaderinc)
varying flat float crown_sky; // how much lighter or darker cloud and rain make the crown (crown_wet.gdshaderinc)
void vertex() {
 vec3 origin=MODEL_MATRIX[3].xyz;
 // Distant houses take the film too (house_wear.gdshaderinc house_wet), so a wet street does
 // not brighten where the near model hands over at 220 m (wetqa, 10 Dec 2026).
 plant_wet=foliage || building_wear>0.0 ? land_plant_wet(origin).x : 0.0;
 if(foliage) plant_wet=crown_leaf_wet(vec2(plant_wet,0.0),.8,INSTANCE_CUSTOM.x,length(origin-CAMERA_POSITION_WORLD));
 crown_sky=foliage ? crown_shade(plant_wet,crown_weather.x)*(outward ? 1.0+.1*crown_weather.x : 1.0) : 1.0; // (as measured beside the models)
 if(leaf_through>0.0) {
  float against=max(dot(normalize(origin-CAMERA_POSITION_WORLD),weather_sun.xyz),0.0)*clamp(weather_sun.w,0.0,1.0);
  crown_sky*=1.0+against_sun*against*(1.0-.45*against);
 }
 vec3 to_camera=normalize(vec3(CAMERA_POSITION_WORLD.x-origin.x,0.0,CAMERA_POSITION_WORLD.z-origin.z));
 vec3 right=normalize(cross(vec3(0,1,0),to_camera));
 float scale_x=length(MODEL_MATRIX[0].xyz);
 float scale_y=length(MODEL_MATRIX[1].xyz);
 float scale_z=length(MODEL_MATRIX[2].xyz);
 float object_yaw=atan(MODEL_MATRIX[2].x,MODEL_MATRIX[2].z);
 float angle=atan(to_camera.x,to_camera.z)-object_yaw;
 float horizontal_scale=length(vec2(scale_x*cos(angle),scale_z*sin(angle)));
 angle=atan(scale_z*sin(angle),scale_x*cos(angle));
 float frame=mod(angle/(2.0*PI)*view_count+view_count,view_count);
 view_index=blend_views ? floor(frame) : mod(floor(frame+.5),view_count);
 next_view=mod(view_index+1.0,view_count);
 view_blend=blend_views ? smoothstep(0.0,1.0,fract(frame)) : 0.0;
 palette_index=min(palettes-1.0,floor(INSTANCE_CUSTOM.x*palettes));
 home_seed=INSTANCE_CUSTOM.x;
#ifdef WEED
 // The pictures' rows are its dresses; as wide as its model, drawn in, is on the whole.
 palette_index=min(palettes-1.0,float(weed_dress_of(MODEL_MATRIX)));
 horizontal_scale*=1.0-.19*weed_warp;scale_y*=1.0-.10*weed_warp;
#endif
 object_scale=vec3(scale_x,scale_y,scale_z);
 object_rotation=mat3(normalize(MODEL_MATRIX[0].xyz),normalize(MODEL_MATRIX[1].xyz),normalize(MODEL_MATRIX[2].xyz));
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(right*horizontal_scale,0),vec4(0,scale_y,0,0),vec4(to_camera*horizontal_scale,0),vec4(origin,1));
 appear=1.0;
 if(INSTANCE_CUSTOM.a>.5) {
  float factor=INSTANCE_CUSTOM.a<1.5 ? detail_hand_over.x : (INSTANCE_CUSTOM.a<2.5 ? detail_hand_over.y : 1.0);
  float margin=detail_hand_over.z*factor;
  float whole=max(INSTANCE_CUSTOM.g*factor-margin-INSTANCE_CUSTOM.b,0.0);
  float gone=INSTANCE_CUSTOM.g*factor+margin+INSTANCE_CUSTOM.b;
  float eye_distance=length(CAMERA_POSITION_WORLD-origin);
  if(whole>0.0) appear=smoothstep(max(whole-abs(detail_hand_over.w),0.0),whole,eye_distance);
  if(INSTANCE_CUSTOM.a<1.5 && eye_distance>near_trees_radius) appear=1.0;
  // While the model may still stand, the billboard is drawn a crown's radius
  // nearer the eye at the same place on screen (a scaling about the eye), so it
  // covers the model instead of slicing through its middle. Not yet appearing:
  // scaled to nothing, no pixels at all.
  float lead=abs(VERTEX.x)*horizontal_scale*(1.0-smoothstep(gone,gone+15.0,eye_distance));
  float nearer=appear>0.0 ? 1.0-lead/max(eye_distance,lead+1.0) : 0.0;
  MODELVIEW_MATRIX[0].xyz*=nearer;MODELVIEW_MATRIX[1].xyz*=nearer;
  MODELVIEW_MATRIX[2].xyz*=nearer;MODELVIEW_MATRIX[3].xyz*=nearer;
 }
}
vec2 atlas_uv(float index,vec2 coordinates,float palette,float count) {
 float rows=ceil(view_count/atlas_columns);
 vec2 tile=vec2(mod(index,atlas_columns),rows-1.0-floor(index/atlas_columns));
 tile.y+=palette*rows;
 return (clamp(coordinates,vec2(.0015),vec2(.9985))+tile)/vec2(atlas_columns,rows*count);
}
void fragment() {
 // Appearing over the model: a fixed screen pattern (interleaved gradient
 // noise) lets through the share of pixels the hand-over has reached.
 // With a temporal anti-aliasing (the band is negative in the global then) the
 // pattern moves on every frame and the anti-aliasing blends it into a smooth
 // cross-fade; a pattern fixed to the screen stayed a visible screen door that the
 // crown slid behind. Without one, a fixed pattern sparkles less than a moving one.
 vec2 pattern_at=FRAGCOORD.xy;
 if(detail_hand_over.w<0.0) pattern_at+=5.588238*mod(floor(TIME*60.0),64.0);
 if(appear<1.0 && appear<=fract(52.9829189*fract(dot(pattern_at,vec2(.06711056,.00583715))))) discard;
 vec2 uv=atlas_uv(view_index,UV,palette_index,palettes);
 vec4 first=texture(colour_atlas,uv);
 vec2 uv_next=atlas_uv(next_view,UV,palette_index,palettes);
 vec4 second=vec4(0.0);
 vec4 colour=first;
 if(blend_views) {
  second=texture(colour_atlas,uv_next);
  // Premultiplied blending prevents dark borders around differently shaped
  // crowns. Alpha-to-coverage softens the silhouette through each turn.
  float alpha=mix(first.a,second.a,view_blend);
  colour=vec4(mix(first.rgb*first.a,second.rgb*second.a,view_blend)/max(alpha,.0001),alpha);
 }
 // Empty atlas background needs neither lighting nor normal/window samples.
 // Preserve partially covered pixels for alpha-to-coverage at leaf edges.
 if(colour.a<.0001) discard;
 vec3 normal_first=texture(normal_atlas,uv).rgb*2.0-1.0;
 vec3 local_normal=normal_first;
 if(blend_views) {
  vec3 normal_second=texture(normal_atlas,uv_next).rgb*2.0-1.0;
  local_normal=mix(normal_first*first.a,normal_second*second.a,view_blend);
 }
 ALBEDO=colour.rgb;
 float leafy=1.0;
 if(foliage) {
  leafy=smoothstep(.0,.06,colour.g-max(colour.r,colour.b)*.92);
  // (By its hue, not by how light it is: a mango's dark leaves were taken for wood, half as light as their model.)
  if(leaf_through>0.0) leafy=smoothstep(.0,.16,1.0-max(colour.r,colour.b)*.92/max(colour.g,.0001));
#ifdef WEED
  leafy=1.0; // (what is brown on them is dead leaves, lit as the green ones are)
#endif
  ALBEDO*=mix(wood_tint,albedo_tint,leafy);
  // Per-tree variety: a little lighter/darker and yellower/bluer.
  ALBEDO*=mix(.86,1.1,home_seed)*mix(vec3(1.04,1.0,.9),vec3(.94,1.0,1.06),fract(home_seed*7.31));
 }
 // Distant houses (game/building_impostors.gd): the average of the near model's
 // monsoon wear (house_wear.gdshaderinc), so the hand-over at 220 m does not brighten.
 if(building_wear>0.0) {
  float tile_red=smoothstep(.04,.14,colour.r-max(colour.g,colour.b)*1.12);
  ALBEDO*=mix(vec3(1.0),mix(vec3(.72,.70,.66),vec3(.50,.44,.50),tile_red),min(building_wear,1.0));
 }
 if(has_window_mask && window_night>0.0) {
  vec2 window_uv=atlas_uv(view_index,UV,0.0,1.0);
  float mask=texture(window_mask,window_uv).r;
  if(blend_views) mask=mix(mask,texture(window_mask,atlas_uv(next_view,UV,0.0,1.0)).r,view_blend);
  float lit=window_night*smoothstep(home_seed-.055,home_seed+.055,window_occupancy);
  if(world_motion>0.0) lit*=smoothstep(home_seed*.72,home_seed*.72+.10,window_night)/window_night;
  // Rooms (cells of the billboard) dark or lit to their own level; about half
  // the lit ones cool-white tube light, as on the drawn houses.
  vec2 cell=floor(UV*vec2(3.0,2.0));
  float room=fract(sin(dot(cell,vec2(12.9898,78.233))+home_seed*91.7)*43758.5453);
  lit*=step(.18,room)*mix(.85,1.2,room);
  vec3 warmth=mix(vec3(1.0,.64,.30),vec3(.86,1.02,1.2),step(.5,fract(home_seed*5.71+room*3.17)));
  EMISSION=warmth*lit*2.8*mask;
 }
 ALPHA=colour.a;
 ALPHA_SCISSOR_THRESHOLD=cover_edge;
 ALPHA_ANTIALIASING_EDGE=.18;
 ALPHA_TEXTURE_COORDINATE=uv*vec2(textureSize(colour_atlas,0));
 vec3 normal=normalize((VIEW_MATRIX*vec4(object_rotation*normalize(local_normal/object_scale+vec3(.000001)),0)).xyz);
 // The bake stores each leaf's front normal whichever side of the leaf the camera
 // saw: every leaf seen from behind came out lit as if facing away (dark), and the
 // layered, roughly level leaves of a broadleaf crown turned into dark horizontal
 // streaks. A surface seen in the picture faces the eye, so turn those round.
 NORMAL=!outward && dot(normal,VIEW)<0.0 ? -normal : normal;
 if(skyward>0.0) NORMAL=normalize(mix(NORMAL,VIEW_MATRIX[1].xyz,skyward*leafy));
 if(crown_share>0.0) {
  vec2 out_of_crown=vec2(UV.x-.5,.5-UV.y)*2.0;
  NORMAL=normalize(mix(NORMAL,vec3(out_of_crown,sqrt(max(1.0-dot(out_of_crown,out_of_crown),.2))),crown_share));
 }
 ROUGHNESS=surface_roughness;
 SPECULAR=surface_specular;
 BACKLIGHT=leaf_through>0.0 ? vec3(1.12,1.10,.55)*(leaf_through*leafy) : (foliage ? ALBEDO : colour.rgb)*surface_through;
 ALBEDO*=own_shadow*crown_sky;
 if(plant_wet>0.0 && !foliage){
  // A wet house from afar: the plaster's darkening (porosity .8) and some gloss, on average.
  ALBEDO*=mix(1.0,.66,plant_wet);
  ROUGHNESS=mix(ROUGHNESS,.45,plant_wet);
 } else if(plant_wet>0.0){
  // A wet crown from afar: darker, with a soft sheen (docs/wet-weather.md "The land in the rain").
  ROUGHNESS=mix(ROUGHNESS,min(ROUGHNESS,.55),plant_wet);
  SPECULAR=mix(SPECULAR,.32,plant_wet);
 }
}
