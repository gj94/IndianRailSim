extends RefCounted
## What was decided about custom services, each in this one place (docs/custom-service.md).
const Precedence := preload("res://sim/precedence.gd")

## A leg's least time is the run under all green times this, up to the next whole minute.
const SPARE := 1.05
## Whether any train may have a priority of the Vande Bharat's group (it gets a warning line).
const HIGH_PRIORITY_FOR_ALL := true
## The journey begins at the platform, at most this long before a departure it was not yet clear for.
const LATEST_ENTRY := 60.0
## The state a journey starts from is at least this long before the departure (seconds).
const EARLIEST_STATE := 120.0

## Minutes a stop is given when it is added.
const STAND := 2
const STAND_HALT := 1
const STAND_MAJOR := 5
const MOST_STAND := 240
## Most stops, the start and the end among them.
const MOST_STOPS := 60
## A service is over within this many minutes of its departure.
const LONGEST := 24 * 60

## Kinds of service: the priority each gives, the highest speed it is run at, and how the
## railway's boards and dispatcher call it (sim/boundary_services.gd). As the running day has them.
const TYPES := [
	{id = "vb", name = "Vande Bharat", priority = 95},
	{id = "superfast", name = "Superfast", priority = 75},
	{id = "mail", name = "Mail / Express", priority = 55},
	{id = "local", name = "Passenger", priority = 30},
]

static func type_of(id: String) -> Dictionary:
	for row: Dictionary in TYPES:
		if row.id == id: return row
	return TYPES[1]

static func priority(plan: Dictionary) -> int:
	var own := int(plan.get("priority", 0))
	return most_priority(plan, own) if own > 0 else int(type_of(str(plan.get("type", ""))).priority)

static func most_priority(plan: Dictionary, value: int) -> int:
	var top := 100 if HIGH_PRIORITY_FOR_ALL or str(plan.get("rake", "")).begins_with("vb") else int(Precedence.TIERS[0].floor) - 1
	return clampi(value, 1, top)

## What a priority does, in the groups the dispatcher goes by.
static func priority_words(value: int) -> String:
	return ["Every other train gives way to yours, whatever its speed.", "Goes before mail, passenger and empty trains.",
		"Goes before passenger and empty trains.", "Goes before empty trains only.", "Gives way to every other train."][Precedence.tier_index(value)]

static func is_high(value: int) -> bool: return Precedence.tier_index(value) == 0
