extends RefCounted
## The sealed windows of the air-conditioned coaches (ICF, LHB, Vande Bharat) from outside by day (docs/window-mirrors.md):
## tinted and mirroring, so the pane shows the sky and what is inside only dimly. At dusk it turns round and the lit room
## shows, as before. From inside (onboard_glass) nothing changes. The gj94 stock has such glass from game/fleet_surface.gd.
##
## A window is two or four faces of glass one behind the other, and every one is drawn: each takes its part of the whole.
const FACES := {"icf_1a": 2, "icf_2a": 2, "icf_3a": 2, "icf_cc": 2, "lhb_1a": 4, "lhb_2a": 4, "lhb_3a": 4, "lhb_cc": 4}
const LAST := " EMISSION += train_window_glow(onboard_glass)"

const UNIFORMS := """
uniform vec4 sealed_across;        // how far across the coach a point lies, from the authored one
uniform float sealed_share = 0.5;  // of the whole pane, this face
"""
const CODE := """
 {
  float across=dot(sealed_across.xyz,author_position)+sealed_across.w;
  vec3 looks=mat3(author_from_mesh)*(transpose(mat3(MODEL_MATRIX))*(mat3(INV_VIEW_MATRIX)*VIEW));
  // The near side only, seen from outside: through the far side the land shows as it did.
  if(!onboard_glass && abs(across)>1.3 && across*dot(sealed_across.xyz,looks)>0.0) {
   float day=1.0-clamp(train_night_glow/1.8,0.0,1.0);
   float whole=mix(0.84,0.97,pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),5.0));
   ALBEDO=mix(ALBEDO,vec3(0.24,0.27,0.28),day); METALLIC=mix(METALLIC,0.95,day); AO=mix(AO,1.0,day);
   ALPHA=mix(ALPHA,1.0-pow(1.0-whole,sealed_share),day);
  }
 }
"""

static var _made := {}
static var _lock := Mutex.new()

static func faces(key: String, role: String) -> int:
	if key.begins_with("vb_"): return 2 if role.ends_with("_VB02_glass") else 0
	return int(FACES.get(key, 0)) if "_GLASS" in role else 0

static func place(material: ShaderMaterial, model_from_author: Transform3D, count: int) -> void:
	var b := model_from_author.basis
	material.set_shader_parameter("sealed_across", Vector4(b.x.x, b.y.x, b.z.x, model_from_author.origin.x))
	material.set_shader_parameter("sealed_share", 1.0 / count)

static func variant(source: Shader) -> Shader:
	_lock.lock()
	var made: Shader = _made.get(source)
	if made == null:
		var code := source.code
		assert(code.count(LAST) == 1 and code.contains("void vertex() {"), "Glass of another form: " + source.resource_path)
		made = Shader.new()
		made.code = code.replace("void vertex() {", UNIFORMS + "void vertex() {").replace(LAST, CODE + LAST)
		_made[source] = made
	_lock.unlock()
	return made
