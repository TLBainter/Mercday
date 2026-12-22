class_name MapMoverKinds extends RefCounted
#Rules per posed mover kind, one row each: the travel modes it draws, its merc pool range, hit radius, ground rule,
#whether it camps on the night plan, whether it holds wait zones, its clearance before a no-stop span, whether a card
#layer draws it, and whether it is drawn while waiting.
#A kind without a row draws nothing: no pool slot, no hit radius, plain ground, no cards, not drawn while waiting.

enum Ground {PLAIN, DECK, RAIL, AIR}

#Gap in image px between foot party members, scaled with the walker card.
const FOOT_SPACING_PX: float = 2.5 * MapCardSpec.WALKER_SCALE
const HIT_PX_FOOT: float = 12.0 * MapCardSpec.WALKER_SCALE

const ROWS: Dictionary = {
	&"coach": {"modes": ["caravan", "horse"], "pool_lo": 0, "cap": MapVehicleConst.MERC_COACH_CAP,
		"hit_px": MapVehicleConst.HIT_PX_COACH, "ground": Ground.DECK, "camps": true, "night_plan": true,
		"cross_mult": MapVehicleConst.COACH_CROSSING_SPEED_MULT, "zones": true, "clear_px": MapVehicleConst.CAMP_CLEAR_PX,
		"cards": false, "draws_waiting": true},
	&"train": {"modes": ["train"], "pool_lo": MapVehicleConst.MERC_COACH_CAP, "cap": MapVehicleConst.MERC_TRAIN_CAP,
		"hit_px": MapVehicleConst.HIT_PX_TRAIN, "ground": Ground.RAIL, "camps": false, "night_plan": false,
		"zones": true, "clear_px": MapVehicleConst.CAMP_CLEAR_PX, "cards": false, "draws_waiting": true},
	&"airship": {"modes": ["airship"], "pool_lo": MapVehicleConst.MERC_COACH_CAP + MapVehicleConst.MERC_TRAIN_CAP,
		"cap": MapVehicleConst.MERC_AIRSHIP_CAP, "hit_px": MapVehicleConst.HIT_PX_AIRSHIP, "ground": Ground.AIR,
		"camps": false, "night_plan": false, "zones": false, "clear_px": MapVehicleConst.CAMP_CLEAR_PX, "cards": false,
		"draws_waiting": true},
	&"foot": {"modes": ["foot"], "pool_lo": MapVehicleConst.MERC_COACH_CAP + MapVehicleConst.MERC_TRAIN_CAP
		+ MapVehicleConst.MERC_AIRSHIP_CAP, "cap": MapVehicleConst.MERC_FOOT_CAP, "hit_px": HIT_PX_FOOT,
		"ground": Ground.DECK, "camps": true, "night_plan": true, "cross_mult": MapVehicleConst.FOOT_CROSSING_SPEED_MULT,
		"zones": false,
		"clear_px": MapVehicleConst.CAMP_CLEAR_PX, "cards": true, "draws_waiting": false},
}


static func has(kind: StringName) -> bool:
	return ROWS.has(kind)


#The kind a travel mode draws; empty for a mode no row lists.
static func kind_of(mode_key: String) -> StringName:
	for kind: StringName in ROWS:
		if (ROWS[kind]["modes"] as Array).has(mode_key):
			return kind
	return &""


static func pool_lo(kind: StringName) -> int:
	return int((ROWS.get(kind, {}) as Dictionary).get("pool_lo", 0))


static func pool_cap(kind: StringName) -> int:
	return int((ROWS.get(kind, {}) as Dictionary).get("cap", 0))


#The kind whose pool range holds pool_id; empty outside every range.
static func pool_kind(pool_id: int) -> StringName:
	for kind: StringName in ROWS:
		var lo: int = pool_lo(kind)
		if pool_id >= lo and pool_id < lo + pool_cap(kind):
			return kind
	return &""


static func hit_px(kind: StringName) -> float:
	return float((ROWS.get(kind, {}) as Dictionary).get("hit_px", 0.0))


#A Ground value.
static func ground(kind: StringName) -> int:
	return int((ROWS.get(kind, {}) as Dictionary).get("ground", Ground.PLAIN))


static func camps(kind: StringName) -> bool:
	return bool((ROWS.get(kind, {}) as Dictionary).get("camps", false))


static func night_plan(kind: StringName) -> bool:
	return bool((ROWS.get(kind, {}) as Dictionary).get("night_plan", false))


#Speed factor of a night-planned kind inside a no-rest span; 1.0 for a kind without one.
static func cross_mult(kind: StringName) -> float:
	return float((ROWS.get(kind, {}) as Dictionary).get("cross_mult", 1.0))


static func holds_zones(kind: StringName) -> bool:
	return bool((ROWS.get(kind, {}) as Dictionary).get("zones", false))


static func clear_px(kind: StringName) -> float:
	return float((ROWS.get(kind, {}) as Dictionary).get("clear_px", MapVehicleConst.CAMP_CLEAR_PX))


#True for a kind a card layer draws instead of the vehicle pools.
static func cards(kind: StringName) -> bool:
	return bool((ROWS.get(kind, {}) as Dictionary).get("cards", false))


#True for a kind drawn while it waits for its leg (at the hall or for the dawn).
static func draws_waiting(kind: StringName) -> bool:
	return bool((ROWS.get(kind, {}) as Dictionary).get("draws_waiting", false))
