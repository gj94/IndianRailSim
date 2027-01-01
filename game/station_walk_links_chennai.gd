extends RefCounted
## The rows of station_walk_links.gd and station_platform_civil.gd (PLACES) for the railway into Chennai
## (docs/chennai/stations.md), in the same words. "map": the open map shows a footbridge there. "guess": nothing is known, a
## footbridge where an express of the day calls, else a foot crossing.
## Fourteen more halts here are one island between two tracks. They have no second platform to go to and no row, as
## Veli, Varalaruppudi Halt and the like on the older lines.
const HALTS := {
	"UPM": ["bridge", "map"], "PV": ["bridge", "map"], "MN": ["bridge", "map"], "STM": ["bridge", "map"],
	"GDY": ["bridge", "map"], "XMBM": ["bridge", "map"], "MKK": ["bridge", "map"], "MPK": ["bridge", "map"],
	"TPTN": ["bridge", "guess"], "BXS": ["bridge", "guess"], "PNDM": ["bridge", "guess"], "VRT": ["bridge", "guess"],
	"TZD": ["bridge", "guess"],
	"AYR": ["crossing", "guess"], "CII": ["crossing", "guess"], "SMDM": ["crossing", "guess"], "UKV": ["crossing", "guess"],
	"KTTR": ["crossing", "guess"], "VER": ["crossing", "guess"], "ICHG": ["crossing", "guess"], "NMO": ["crossing", "guess"],
	"PCLM": ["crossing", "guess"], "KSGL": ["crossing", "guess"], "ACK": ["crossing", "guess"], "PQM": ["crossing", "guess"],
	"PTM": ["crossing", "guess"], "OV": ["crossing", "guess"], "TRX": ["crossing", "guess"],
}

## The station's footbridge stands where the open map has one, if every stair lands on its platform there (else at the nearest
## place where it does): [metres past the middle of platform 1, its stairs run the other way]. Elsewhere it is at the usual 60 m.
const PLACES := {
	"MPA": [173.0, false], "GOC": [132.0, false], "LLI": [178.0, false], "VM": [-56.0, true], "VVN": [-38.0, false],
	"MTL": [45.0, false], "TPE": [60.0, true], "SKL": [30.0, true], "TMV": [74.0, false], "CGL": [108.0, false], "CTM": [-30.0, false], "GI": [118.0, false],
	"TBM": [-260.0, true], "MS": [-28.0, true], "MSB": [-111.0, false],
	"UPM": [-24.0, false], "PV": [-128.0, false], "MN": [62.0, false], "STM": [-20.0, false], "GDY": [-36.0, false],
	"XMBM": [-90.0, true], "MKK": [-116.0, false], "MPK": [-47.0, true],
}
