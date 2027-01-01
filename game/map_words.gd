extends RefCounted
## What the map is, in words, from the lines that are built: Home's subtitle and places,
## the F1 text's account of the railway, and each line's name. One place, so a new line is
## named everywhere the game describes the map.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

## Line names by id (the line files' `id`; a split's id is `<line>:<n>`).
const LINES := {"": "Kottayam line", "kottayam": "Kottayam line", "palakkad": "Palakkad line", "nilambur": "Nilambur line",
	"guruvayur": "Guruvayur line", "shoranur_chord": "Shoranur chord", "ernakulam_chord": "Ernakulam chord",
	"ernakulam_chord_up": "Ernakulam chord", "dindigul": "Madurai line", "nagercoil_bypass": "Nagercoil bypass",
	"karur": "Karur line", "manamadurai": "Manamadurai line", "tuticorin": "Tuticorin line",
	"tiruchendur": "Tiruchendur line", "tenkasi": "Tenkasi line", "pollachi": "Pollachi line", "podanur": "Podanur branch",
	"villupuram": "Trichy line", "chennai": "Chennai line", "beach_suburban": "Chennai suburban line",
	"ponmalai_third": "Ponmalai third line", "chengalpattu_third": "Chengalpattu third line", "singaperumal_third": "Chengalpattu third line",
	"guduvancheri_third": "Tambaram third line", "pudukkottai": "Pudukkottai line", "trichy_karur": "Karur line", "thanjavur": "Thanjavur line",
	"vriddhachalam_salem": "Salem line", "vriddhachalam_cuddalore": "Cuddalore line", "villupuram_cuddalore": "Cuddalore line",
	"villupuram_katpadi": "Katpadi line", "villupuram_puducherry": "Puducherry line", "chengalpattu_arakkonam": "Arakkonam line"}

static func line_name(id: String) -> String:
	var name: String = LINES.get(id.get_slice(":", 0), id.get_slice(":", 0).capitalize())
	return name + (" (B line)" if ":" in id else "")

static func _on(name: String) -> bool:
	return Kerala.branch_lines and Kerala.switch_on(name)

static func subtitle() -> String:
	var north := "Kozhikode and Coimbatore" if _on("palakkad_line") else "Kozhikode"
	var south := " to Nagercoil"
	if _on("dindigul_line"): south += ", Madurai and Chennai" if _on("chennai_line") else " and Madurai"
	return north + south + ". One living railway."

static func places() -> Array:
	var out := ["Kozhikode"]
	if _on("palakkad_line"): out.append_array(["Coimbatore", "Palakkad"])
	if _on("pollachi_line"): out.append("Pollachi")
	out.append_array(["Shoranur", "Ernakulam", "Kottayam", "Thiruvananthapuram", "Nagercoil"])
	if _on("dindigul_line"): out.append_array(["Tirunelveli", "Madurai", "Dindigul"])
	if _on("dindigul_line") and _on("chennai_line"): out.append_array(["Trichy", "Villupuram", "Chennai"])
	return out

## The railway of `world` in one sentence.
static func way(world: RailWorld) -> String:
	var text := "Ernakulam Jn → Alappuzha → Kayamkulam → Kollam → Thiruvananthapuram Central → Nagercoil Jn"
	if world.scenery.has("north"): text = "Kozhikode → Shoranur → Thrissur → " + text
	if not world.scenery.has("lines"): return text
	text += ", and the inland line from Ernakulam through Kottayam to Kayamkulam"
	var built := {}
	for line: Dictionary in world.scenery.get("lines", []): built[str(line.get("id", ""))] = true
	var more := []
	if built.has("palakkad"): more.append("Shoranur → Palakkad → Coimbatore")
	if built.has("nilambur"): more.append("the Nilambur branch")
	if built.has("guruvayur"): more.append("the Guruvayur branch")
	if not more.is_empty(): text += ". Also " + ", ".join(more)
	more.clear()
	if built.has("dindigul"): more.append("Nagercoil → Tirunelveli → Virudhunagar → Madurai → Dindigul")
	if built.has("villupuram"): more.append("Dindigul → Trichy → Villupuram → Chengalpattu → Tambaram → Chennai Egmore and Beach")
	if built.has("pollachi"): more.append("Palakkad → Pollachi → Palani → Dindigul, with Pollachi → Podanur")
	if not more.is_empty():
		text += ". In Tamil Nadu: " + "; ".join(more)
		if not served(world, ["dindigul", "pollachi", "podanur"]): text += " (no trains are timetabled there yet: walk the platforms, or look round from Explore by time)"
	return text

## Does a train of `world`'s day call at a station of one of these lines?
static func served(world: RailWorld, lines: Array) -> bool:
	var roads := {}
	for station: Dictionary in world.stations:
		if str(station.get("line", "")) in lines:
			for road: String in station.get("platform_tracks", []): roads[road] = true
	for train: Train in world.trains.values():
		var timetable = train.timetable if train.timetable != null else train.completed_timetable
		if timetable != null and timetable.stops.any(func(stop): return roads.has(stop.block)): return true
	return false
