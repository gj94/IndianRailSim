extends RefCounted
const Journey := preload("res://game/journey_hud.gd")

func test_distance_is_metres_and_eta_is_in_game_minutes():
	var p:={scheduled=true,next_name="Kumbalam",distance_m=3127.4,estimated_seconds=124.0}
	return Journey.text(p)=="Kumbalam · 3,127 m · ~3 min"

func test_signal_wait_is_not_presented_as_a_promised_arrival_time():
	var p:={scheduled=true,next_name="Turavur",distance_m=470,estimated_seconds=32,waiting="Wait for K3"}
	return Journey.text(p)=="Turavur · 470 m · <1 min + signal wait"

func test_missing_route_and_missed_stop_never_format_infinity_as_minutes():
	var p:={scheduled=true,next_name="Alappuzha",distance_m=INF,estimated_seconds=INF}
	if Journey.text(p)!="Alappuzha · Awaiting route": return false
	p.missed=true
	return Journey.text(p)=="Alappuzha · Stop missed · F12 for options"

func test_no_schedule_and_completed_service_are_distinct():
	return Journey.text({scheduled=false})=="No scheduled stops" and Journey.text({scheduled=true,complete=true})=="All scheduled stops completed"

# The journey card (game/hud.gd) takes the same facts in pieces.
func test_the_card_names_the_station_apart_from_what_is_said_about_it():
	var p:={scheduled=true,next_name="Kumbalam",distance_m=3127.4,estimated_seconds=124.0}
	var card:=Journey.parts(p)
	if card.station!="Kumbalam" or card.label!="NEXT STOP": return "station and label: "+str(card)
	if card.detail!="3.1 km · about 3 min": return "detail: "+card.detail
	p.distance_m=470;p.estimated_seconds=32;p.waiting="Wait for K3"
	return true if Journey.parts(p).detail=="470 m · under a minute + signal wait" else "close in: "+Journey.parts(p).detail

func test_the_card_says_what_is_happening_at_a_platform():
	var card:=Journey.parts({scheduled=true,current="Alappuzha",passengers={phase="exchange",onboard=212,seconds=37.0}})
	if card.station!="Alappuzha" or card.label!="AT": return "station and label: "+str(card)
	return true if card.detail=="Passengers boarding · 212 aboard · 37 s" else "detail: "+card.detail

func test_the_card_never_shows_infinity_and_warns_of_a_missed_stop():
	var p:={scheduled=true,next_name="Alappuzha",distance_m=INF,estimated_seconds=INF}
	if Journey.parts(p).detail!="Awaiting route": return "no route: "+Journey.parts(p).detail
	p.missed=true
	var card:=Journey.parts(p)
	if not card.get("warn",false) or card.label!="MISSED": return "missed stop is not flagged: "+str(card)
	if Journey.parts({scheduled=false}).station!="": return "no schedule should name no station"
	return true
