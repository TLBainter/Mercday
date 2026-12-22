class_name FootCost extends RefCounted
#Foot price of one walked step, as km weighted by ground: on path x1 at any rise, off path flat, up one terrace or down
#one terrace. A party exempt from climbing pays the flat price up and down. A rise of MAX_RISE + 1 or more off path
#is impassable for every party. Minutes come from the weighted km at the foot rate.

const OFF_FLAT: float = 2.0
const OFF_UP: float = 8.0
const OFF_DOWN: float = 4.0
const MAX_RISE: int = 1
const ON: String = "on"
const FLAT: String = "flat"
const UP: String = "up"
const DOWN: String = "down"
const PARTS: Array[String] = [ON, FLAT, UP, DOWN]


#Weighted km of a step of km length; INF when the rise cannot be walked.
static func step_cost(km: float, on_path: bool, rise: int, exempt: bool) -> float:
	var m: float = step_mult(on_path, rise, exempt)
	if is_inf(m):
		return INF
	return km * m


#Weight per km of a step: 1 on path at any rise, INF off path beyond MAX_RISE, else the off path price of the rise.
static func step_mult(on_path: bool, rise: int, exempt: bool) -> float:
	if on_path:
		return 1.0
	if absi(rise) > MAX_RISE:
		return INF
	if rise == 0 or exempt:
		return OFF_FLAT
	return OFF_UP if rise > 0 else OFF_DOWN


#Part key of a step: ON, FLAT, UP, DOWN, or "" when impassable.
static func kind_of(on_path: bool, rise: int) -> String:
	if on_path:
		return ON
	if absi(rise) > MAX_RISE:
		return ""
	if rise > 0:
		return UP
	return DOWN if rise < 0 else FLAT


static func mult(kind: String, exempt: bool) -> float:
	match kind:
		ON:
			return 1.0
		FLAT:
			return OFF_FLAT
		UP:
			return OFF_FLAT if exempt else OFF_UP
		DOWN:
			return OFF_FLAT if exempt else OFF_DOWN
	return INF


#Weighted km of a route decomposition {on, flat, up, down} in km; one stored route prices both party classes.
static func price(parts: Dictionary, exempt: bool) -> float:
	var total: float = 0.0
	for kind: String in PARTS:
		total += float(parts.get(kind, 0.0)) * mult(kind, exempt)
	return total
