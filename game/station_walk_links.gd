extends RefCounted
## How a person gets from one platform to the next at each station (docs/walking.md).
##
## A station with loops always had a footbridge (station_platform_civil.gd). The 37 halts on
## plain double track had nothing between their two platforms; what each has now is below, with
## where that comes from:
##   map    the open map shows it there (a footbridge, or a path that crosses the line on the level)
##   guess  nothing is known: a footbridge where an express of the day calls, else a foot
##          crossing of concrete slabs past the end of the platforms' ramps
const HALTS := {
	"TVP": ["bridge", "map"], "VLY": ["bridge", "map"],
	"KDTY": ["crossing", "map"], "KFQ": ["crossing", "map"], "KPTM": ["crossing", "map"],
	"ETMD": ["crossing", "map"], "MQO": ["crossing", "map"],
	"PNQ": ["bridge", "guess"], "DINR": ["bridge", "guess"], "IRP": ["bridge", "guess"],
	"MYY": ["bridge", "guess"], "KFI": ["bridge", "guess"], "EVA": ["bridge", "guess"],
	"CRY": ["bridge", "guess"], "KXP": ["bridge", "guess"], "CYN": ["bridge", "guess"],
	"NNN": ["bridge", "guess"], "SGLM": ["bridge", "guess"], "MP": ["bridge", "guess"],
	"TAY": ["bridge", "guess"], "KGD": ["bridge", "guess"],
	"MUC": ["crossing", "guess"], "NYI": ["crossing", "guess"], "KRAN": ["crossing", "guess"],
	"CWR": ["crossing", "guess"], "KVTA": ["crossing", "guess"], "AMY": ["crossing", "guess"],
	"PGZ": ["crossing", "guess"], "KFE": ["crossing", "guess"], "MNY": ["crossing", "guess"],
	"THX": ["crossing", "guess"], "DYS": ["crossing", "guess"], "IVL": ["crossing", "guess"],
	"NLL": ["crossing", "guess"], "SVK": ["crossing", "guess"], "KYR": ["crossing", "guess"],
	"VO": ["crossing", "guess"],
}

## Houses of the open map that would stand in a footbridge (tools/check_station_walk_sight.gd finds
## them): not drawn (geographic_scenery_chunk.gd).
const BUILDINGS_IN_THE_WAY := [
	"a2410428452", "a2410429984",   # Kaniyapuram
	"a2391988716",                  # Thiruvananthapuram Pettah
	"a2590716066",                  # Alappuzha
	"a2377028450",                  # Kollam Junction
	"a2392808136", "a2392960202",   # Thiruvananthapuram North
	"a2370505498", "a2370505582",   # Kottayam
	"a761236836",                   # Walayar
	"a1514648848", "a1514648838",   # Madurai Junction
	"a428324564",                   # Mambalam
	"a422870980",                   # Chennai Park (a roof over the platforms)
]

## "bridge" or "crossing". (A station with one platform is asked too; it then has no bridge for
## want of a second stair, and no crossing for want of a second platform.)
static func kind(station: Dictionary) -> String:
	if not station.get("through_halt", false): return "bridge"
	return halts().get(String(station.get("code", "")), ["crossing", "guess"])[0]

## These and those of the railway into Chennai (docs/chennai/stations.md), whose halts are there with its switch alone.
static var _all: Dictionary = HALTS.merged(preload("res://game/station_walk_links_chennai.gd").HALTS)
static func halts() -> Dictionary: return _all
