extends RefCounted
## Plainer words than "Yes" and "No" for the questions kinds ask the desk, by what is asked
## (`what` of run.ask()). A kind that has its own says them itself (choices(), disruption_facts.gd).
const WORDS := {
	wind = {yes = "Yes, wind them over", no = "No, leave them"},
	work = {yes = "Yes, they may have it", no = "No, trains first"},
	relief = {yes = "Send the engine", no = "Send fitters by road"},
	clear = {yes = "Yes, take it off", no = "No, keep it on"},
	signal_to_maintainer = {yes = "Yes, no trains past it", no = "No, between trains"}}

func usable() -> bool: return true

func driver(_w: RailWorld, _id: String) -> Array: return []

func choices(_w: RailWorld, request: Dictionary) -> Dictionary: return WORDS.get(str(request.what), {})
