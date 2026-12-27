extends RefCounted
## Services for the Nagercoil-Madurai-Dindigul and Palakkad-Pollachi-Dindigul lines
## (24 Dec 2026, docs/extension-plan.md section 13), added to the long-haul day: its 458
## trains keep their names, times and roads, and these are planned round them by
## tools/author_extension_services.gd. Kinds of train, far ends, calling patterns and rough
## hours follow what runs on the real lines; the times are newly authored. Not a
## published Indian Railways timetable.
##
## Rows in the ROUTES form of kerala_long_haul.gd (kerala_overtakes.gd, "Route rows"):
## [category, label, stock, waypoints, stops, outward departures, return departures, first
## end's name, last end's name]. A tenth value names the family that runs where it is not
## the booked one (the named rakes, timed as the LHB rake they are).
## The rows are only ever added to at the end: the trains are numbered by them.
const A_SF := ["VLY","TEN","CVP","SRT","VPT","MDU","DG"]
const A_MAIL := ["VLY","NNN","TEN","MEJ","CVP","SRT","VPT","TMQ","MDU","SDN","KQN","DG"]
const A_VB := ["TEN","CVP","VPT","MDU","DG"]
const B_MAIL := ["PTJ","CNV","PGT","PGTN","KLGD","POY","UDT","PLNI","ODC","DG"]
const ROUTES := [
	# Vande Bharats: Chennai-Nagercoil, Chennai-Tirunelveli, Madurai-Bengaluru.
	["vb","Vande Bharat","vb16",["NCJ","TEN","VPT","MDU","DG","@TMP"],A_VB,["14:20"],["10:35"],"","Chennai Egmore"],
	["vb","Vande Bharat","vb16",["TEN","VPT","MDU","DG","@TMP"],A_VB,["06:05"],["19:05"],"","Chennai Egmore"],
	["vb","Vande Bharat","vb8",["MDU","DG","@TMP"],["DG"],["05:15"],["20:30"],"","KSR Bengaluru"],
	# Superfasts: the night trains to Chennai, the two day trains from Madurai, Coimbatore by night.
	["superfast","Kanniyakumari Superfast Express","lhb",["@S","NCJ","TEN","VPT","MDU","DG","@TMP"],A_SF,["18:05"],["00:10"],"Kanniyakumari","Chennai Egmore"],
	["superfast","Nellai Superfast Express","lhb",["TEN","VPT","MDU","DG","@TMP"],A_SF,["20:40"],["03:00"],"","Chennai Egmore"],
	["superfast","Pearl City Superfast Express","lhb",["@PYM","MEJ","VPT","MDU","DG","@TMP"],A_SF,["20:55"],["02:20"],"Tuticorin","Chennai Egmore"],
	["superfast","Pandian Superfast Express","lhb",["MDU","DG","@TMP"],["KQN","DG"],["21:35"],["03:55"],"","Chennai Egmore"],
	["superfast","Vaigai Superfast Express","icf",["MDU","DG","@TMP"],["SDN","KQN","DG"],["06:40"],["19:45"],"","Chennai Egmore"],
	["superfast","Tejas Express","lhb",["MDU","DG","@TMP"],["KQN","DG"],["15:00"],["11:05"],"","Chennai Egmore","tejas"],
	["superfast","Coimbatore Superfast Express","lhb",["NCJ","TEN","VPT","MDU","DG","@KUTR"],A_SF,["21:40"],["23:50"],"","Coimbatore"],
	["superfast","Chennai Superfast Express","lhb",["PGT","POY","PLNI","DG!","@KUTR"],["POY","UDT","PLNI"],["15:10"],["04:25"],"","Chennai Central"],
	# Mails and expresses.
	["mail","Coimbatore Express","icf",["NCJ","TEN","VPT","MDU","DG","@KUTR"],A_MAIL,["07:35"],["12:50"],"","Coimbatore"],
	["mail","Bengaluru Express","lhb",["NCJ","TEN","VPT","MDU","DG","@KUTR"],A_MAIL,["19:15"],["03:30"],"","KSR Bengaluru"],
	["mail","Mysuru Express","icf",["@PYM","MEJ","VPT","MDU","DG","@KUTR"],A_MAIL,["17:15"],["06:35"],"Tuticorin","Mysuru"],
	["mail","Chendur Express","icf",["@PCO","TEN","VPT","MDU","DG","@TMP"],A_MAIL,["21:20"],["00:40"],"Tiruchendur","Chennai Egmore"],
	["mail","Cape Howrah Express","lhb",["@S","NCJ","TEN","VPT","MDU","DG","@TMP"],A_MAIL,["06:05"],["16:20"],"Kanniyakumari","Howrah"],
	["mail","Amrit Bharat Express","lhb",["NCJ","TEN","VPT","MDU","DG","@TMP"],A_MAIL,["11:15"],["14:05"],"","New Jalpaiguri","ab2"],
	["mail","Rameswaram Express","icf",["@MES","MDU","DG","@TMP"],["MDU","KQN","DG"],["18:10"],["04:40"],"Rameswaram","Tirupati"],
	["mail","Tiruchendur Express","icf",["PGT","POY","PLNI","DG","MDU","VPT","TEN","@PCO"],B_MAIL + A_MAIL,["05:20"],["12:35"],"","Tiruchendur"],
	["mail","Coimbatore Express","icf",["MDU","DG","PLNI","POY","PTJ","CBE"],B_MAIL + ["KQN","SDN"],["07:20"],["14:20"],"",""],
	# Stopping trains of the main line.
	["local","Passenger","icf",["TEN","VPT","MDU","DG","@KUTR"],"all",["06:20"],["15:50"],"","Erode"],
	["local","Passenger","icf",["NCJ","TEN"],"all",["06:35","10:25","17:35"],["07:00","13:20","18:30"],"",""],
	["local","MEMU","memu3",["TEN","VPT","MDU"],"all",["09:10","15:55"],["06:10","16:35"],"",""],
	["local","MEMU","memu3",["MDU","DG","@TMP"],"all",["08:00","12:40","18:20"],["07:10","10:05","17:20"],"","Tiruchirappalli"],
	# The Pollachi line's stopping trains. Pollachi and Palakkad have no depot: a rake from
	# Coimbatore changes ends at Pollachi and runs on to Palakkad Jn.
	["local","MEMU","memu3",["CBE","PTJ","POY!","PGT"],"all",["05:50","17:20"],["09:05","18:10"],"",""],
	["local","MEMU","memu3",["CBE","PTJ","POY","PLNI","DG","MDU"],"all",["09:20"],["11:30"],"",""],
	["local","Passenger","icf",["PGT","POY","PLNI","DG","MDU"],"all",["12:10"],["17:05"],"",""],
	# Branch trains, on the map as far as the branch's portal.
	["local","Passenger","icf",["TEN","@PCO"],"all",["07:10","10:00","16:10","18:55"],["08:15","11:55","14:50","19:50"],"","Tiruchendur"],
	["local","Passenger","icf",["TEN","@TYT"],"all",["06:45","09:50","13:45","18:20"],["08:35","12:30","15:45","20:20"],"","Sengottai"],
	# Tuticorin trains run to Madurai: Maniyachchi's Tuticorin road has no way out towards Tirunelveli.
	["local","MEMU","memu3",["@PYM","MEJ","VPT","MDU"],"all",["08:20","19:20"],["07:35","18:00"],"Tuticorin",""],
	["local","Passenger","icf",["MDU","@MES"],"all",["06:50","12:30","18:10"],["09:40","14:30","20:10"],"","Rameswaram"]]
## Most trains at once on the platforms of the new lines' terminals.
const GENERAL_TERMINALS := {"MDU": 5, "TEN": 4}
## Junction links of the new lines and stubs (the form of kerala_overtakes.gd JUNCTION_LINKS).
const LINKS := [["PGT","PGTN",3900.0,50.0,-1,1], ["API","DG",10300.0,70.0,1,-1], ["POY","CVM",11600.0,80.0,-1,1], ["CIM","PTJ",8300.0,70.0,1,1],
	["DG","KUTR",9600.0,60.0,1,1], ["MDU","MES",3800.0,45.0,-1,1], ["MEJ","PYM",6200.0,70.0,-1,1], ["TEN","PCO",5400.0,50.0,-1,1], ["TEN","TYT",3200.0,45.0,-1,1]]
## Single-track sections the planner's pairs of neighbouring stations do not carry.
const SINGLE_PAIRS := [["API","DG"], ["CIM","PTJ"]]
## Stations a train must call at on its way out by the portal beside them. The rule that
## finds a receiving road at the end of a single line (sim/receiving_berths.gd) takes a stop
## at the portal PCO_PORTAL_D for the train's last call at PCO, finds no platform on the
## portal, and holds the train at the last station for ever (Chendur Express at Tirunelveli,
## 77.9 minutes, trial of 24 Dec 2026). A call at the station itself is found first.
const GATES := ["PCO", "TYT", "MES", "PYM", "KUTR"]
## Expresses' stands at the lines' large stations, seconds.
const STANDS := {"TEN": 240.0, "MDU": 300.0, "DG": 180.0}
## Platforms that alone lead on: [station, the next or previous station, platform numbers].
## Booked on the stop, so a rake from the depot or a train sent to another road keeps to
## them; round the ring of lines every other road "leads on" too, by a few hundred kilometres.
const ONLY_FROM := [["TEN","TYT",[3,4,5]], ["MDU","MES",[2,3,4,5]], ["MEJ","PYM",[4]], ["PGT","PGTN",[4]], ["PTJ","CIM",[4]]]
## Expresses of the day that end south of Nagercoil today and really come from or go to
## Madurai, Tirunelveli or beyond Dindigul (--extend): [service, category, the way beyond
## Nagercoil Jn from the far end inwards, calls]. They change ends at Nagercoil Jn, as the
## real ones do; from there on north their calls, roads and times stay the day's own. The
## Guruvayur Express southbound (M138) stays as it is: it is at Nagercoil at 05:59 next
## morning and would lengthen the recorded day by two hours.
const EXTENDED := [
	["V009","vb",["MDU","VPT","TEN","NCJ"],A_VB], ["V010","vb",["MDU","VPT","TEN","NCJ"],A_VB],
	["V013","vb",["TEN","NCJ"],A_VB], ["V014","vb",["TEN","NCJ"],A_VB],
	["S069","superfast",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_SF], ["S070","superfast",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_SF],
	["M137","mail",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_MAIL],
	["M141","mail",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_MAIL], ["M142","mail",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_MAIL],
	["M143","mail",["MDU","VPT","TEN","NCJ"],A_MAIL], ["M144","mail",["MDU","VPT","TEN","NCJ"],A_MAIL],
	["M145","mail",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_MAIL], ["M146","mail",["@TMP","DG","MDU","VPT","TEN","NCJ"],A_MAIL],
	["M147","mail",["MDU","VPT","TEN","NCJ"],A_MAIL], ["M148","mail",["MDU","VPT","TEN","NCJ"],A_MAIL],
	["M149","mail",["TEN","NCJ"],A_MAIL], ["M150","mail",["TEN","NCJ"],A_MAIL]]
