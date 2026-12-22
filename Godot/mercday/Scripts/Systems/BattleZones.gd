class_name BattleZones

#Clouds left on the battlefield: a sphere around the cells the owner stood on when it used the row.
#A point is inside when its largest per-axis gap (x, y, elevation) from a stored point is within half the diameter.
#A Noxious cloud tests creatures that start a turn inside; a Dark cloud hides sight lines that touch it.
#Points are body points (cell x, cell y, elevation of the feet); distances are Paces.

const NOXIOUS := "noxious"
const DARK := "dark"
const LABELS: Dictionary = {NOXIOUS: "Noxious Cloud", DARK: "Dark Cloud"}
const EDGE := 0.001
const POISON_STATE := "Poisoned"
const POISON_DURATION := "1 Minute"
const POISON_TYPE := "Toxic"
#Failing the resist by this many successes or more also deals the direct Toxic point.
const POISON_DAMAGE_MARGIN := 2
const WIND_LINE := "  A strong wind scatters the clouds."


#The zone entry whose level band holds the actor, the unbanded entry, or {}.
static func active_token(actor: Battler, zones: Array) -> Dictionary:
	if actor == null:
		return {}
	return AreaShape.active(actor, {"areas": zones})


static func spawn(state: BattleState, owner: Battler, token: Dictionary, source: String,
		lines: Array[String]) -> Dictionary:
	if state == null or owner == null or token.is_empty():
		return {}
	var cells: Array[Vector3i] = []
	var points: Array[Vector3] = []
	var fl: int = state.get_floor(owner)
	for c: Vector2i in BattleFootprint.cells(state, owner):
		cells.append(Vector3i(c.x, c.y, fl))
		points.append(BattleFootprint.cell_point(state, owner, c))
	var life: String = String(token.get("life", ""))
	var expires: int = 0
	if life == "minutes":
		expires = StateInfliction.expiry_round(state,
			int(token.get("minutes", 0)) * StateInfliction.ROUNDS_PER_MINUTE)
	state.zone_serial += 1
	var kind: String = String(token.get("kind", ""))
	var zone: Dictionary = {"id": state.zone_serial, "kind": kind, "owner": owner, "source": source,
		"cells": cells, "points": points, "diameter": float(token.get("diameter", 0)),
		"height": state.body_height(owner), "life": life, "expires_round": expires,
		"born_round": state.round_number, "owner_turn_begun": false, "dark_memo": {}}
	state.zones.append(zone)
	if kind == DARK:
		state.dark_zone_count += 1
	lines.append("  %s releases a %s, %d Paces across." % [BattleState.colored_name(owner, state),
		String(LABELS.get(kind, source)), int(zone["diameter"])])
	return zone


static func radius(zone: Dictionary) -> float:
	return float(zone["diameter"]) * 0.5 + EDGE


static func contains(state: BattleState, zone: Dictionary, merc: Battler) -> bool:
	if state == null or merc == null or not state.positions.has(merc):
		return false
	var r: float = radius(zone)
	var near: bool = false
	for c: Vector2i in BattleFootprint.cells(state, merc):
		if _in_sphere(zone, BattleFootprint.cell_point(state, merc, c), r):
			near = true
			break
	return near and not _sight(state, zone, merc).is_empty()


#Zones of kind ("" for any) that hold merc, lowest id first.
static func zones_holding(state: BattleState, merc: Battler, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null:
		return out
	for zone: Dictionary in state.zones:
		if (kind == "" or String(zone["kind"]) == kind) and contains(state, zone, merc):
			out.append(zone)
	return out


#The owner's turn begins: its turn_start clouds end, its turn_end clouds last until this turn ends.
static func on_turn_begin(state: BattleState, merc: Battler, lines: Array[String]) -> void:
	if state == null:
		return
	for zone: Dictionary in state.zones.duplicate():
		if zone["owner"] != merc:
			continue
		match String(zone["life"]):
			"turn_start":
				_remove(state, zone, lines)
			"turn_end":
				zone["owner_turn_begun"] = true


static func on_turn_start(state: BattleState, merc: Battler, lines: Array[String]) -> void:
	if state == null or merc == null or merc.is_dead:
		return
	var zone: Dictionary = noxious_zone_for(state, merc)
	if zone.is_empty():
		return
	if StateEffects.is_immune(merc, POISON_STATE) and toxic_immune(merc):
		return
	var spec: Dictionary = poison_resist()
	var result: Dictionary = StateInfliction.resist_check(merc, spec, POISON_STATE, 0,
		cover_enhancements(state, zone, merc), null, zone["owner"])
	resolve_noxious(state, zone, merc, result, lines)


#The lowest id noxious zone holding merc that merc does not own; {} when none.
static func noxious_zone_for(state: BattleState, merc: Battler) -> Dictionary:
	for zone: Dictionary in zones_holding(state, merc, NOXIOUS):
		if zone["owner"] != merc:
			return zone
	return {}


static func toxic_immune(merc: Battler) -> bool:
	return DefenseSystem.damage_modifier_for(merc, POISON_TYPE) == "immune"


#The Vigor resist of the Poisoned row.
static func poison_resist() -> Dictionary:
	var spec: Dictionary = StateInfliction.parse_resist(String(ConstStates.inflict_default(POISON_STATE).get("inflict", "")))
	return spec if not spec.is_empty() else {"type": "resist", "stat": "vigor", "trial": 2, "attempt": ""}


#One Enhanced die when the cloud reaches merc only past partial cover.
static func cover_enhancements(state: BattleState, zone: Dictionary, merc: Battler) -> int:
	return 1 if String(_sight(state, zone, merc).get("cover", "none")) == "partial" else 0


#Applies a rolled Noxious resist: a pass logs, a miss lands Poisoned, a miss by two also deals one Toxic point.
static func resolve_noxious(state: BattleState, zone: Dictionary, merc: Battler, result: Dictionary,
		lines: Array[String]) -> void:
	var spec: Dictionary = poison_resist()
	var owner: Battler = zone["owner"]
	var successes: int = int(result.get("successes", 0))
	if bool(result.get("passed", false)):
		lines.append("  %s resists the %s! [Resist %s: %d]" % [BattleState.colored_name(merc, state),
			LABELS[NOXIOUS], String(spec["stat"]).capitalize(), successes])
		return
	if int(spec["trial"]) - successes >= POISON_DAMAGE_MARGIN:
		lines.append_array(CombatApplicator.deal_direct(owner, merc, 1, POISON_TYPE, state, LABELS[NOXIOUS]))
	if merc.is_dead or StateEffects.is_immune(merc, POISON_STATE):
		return
	var removal: Array[String] = []
	StateInfliction.land_state(merc, POISON_STATE, owner, POISON_DURATION,
		String(ConstStates.inflict_default(POISON_STATE).get("remove", "")), removal, 1, state, lines)


#The owner's turn ends: turn_end clouds whose owner has begun a turn since they were made end.
static func on_turn_end(state: BattleState, merc: Battler, lines: Array[String]) -> void:
	if state == null:
		return
	for zone: Dictionary in state.zones.duplicate():
		if zone["owner"] == merc and String(zone["life"]) == "turn_end" and bool(zone["owner_turn_begun"]):
			_remove(state, zone, lines)


static func on_round_end(state: BattleState, lines: Array[String]) -> void:
	if state == null:
		return
	for zone: Dictionary in state.zones.duplicate():
		var life: String = String(zone["life"])
		var owner: Battler = zone["owner"]
		if life == "minutes":
			if int(zone["expires_round"]) > 0 and state.round_number >= int(zone["expires_round"]):
				_remove(state, zone, lines)
		elif owner != null and owner.is_dead and int(zone["born_round"]) < state.round_number:
			_remove(state, zone, lines)
	if state.wind_strong and not state.zones.is_empty() and state.battlefield != null \
			and not state.battlefield.is_interior_map and not state.battlefield.is_cavern:
		var quiet: Array[String] = []
		disperse(state, "", quiet)
		lines.append(WIND_LINE)


#Removes every zone of kind ("" for all); one line per zone; returns how many were removed.
static func disperse(state: BattleState, kind: String, lines: Array[String]) -> int:
	if state == null:
		return 0
	var count: int = 0
	for zone: Dictionary in state.zones.duplicate():
		if kind == "" or String(zone["kind"]) == kind:
			_remove(state, zone, lines)
			count += 1
	return count


static func _remove(state: BattleState, zone: Dictionary, lines: Array[String]) -> void:
	if not state.zones.has(zone):
		return
	state.zones.erase(zone)
	if String(zone["kind"]) == DARK:
		state.dark_zone_count = maxi(0, state.dark_zone_count - 1)
	var owner: Battler = zone["owner"]
	lines.append("  The %s of %s clears." % [String(LABELS.get(String(zone["kind"]), zone["source"])),
		BattleState.colored_name(owner, state) if owner != null else "an unknown creature"])


static func set_wind(state: BattleState, strong: bool) -> void:
	if state != null:
		state.wind_strong = strong


#Enemies and allies of the actor a cloud made now would hold: {"enemies", "allies"}.
static func preview(state: BattleState, actor: Battler, token: Dictionary) -> Dictionary:
	var out: Dictionary = {"enemies": 0, "allies": 0}
	if state == null or actor == null or token.is_empty():
		return out
	var cells: Array[Vector3i] = []
	var points: Array[Vector3] = []
	var fl: int = state.get_floor(actor)
	for c: Vector2i in BattleFootprint.cells(state, actor):
		cells.append(Vector3i(c.x, c.y, fl))
		points.append(BattleFootprint.cell_point(state, actor, c))
	var zone: Dictionary = {"cells": cells, "points": points, "diameter": float(token.get("diameter", 0)),
		"height": state.body_height(actor)}
	for b: Battler in state.get_enemies(actor):
		if not b.is_dead and contains(state, zone, b):
			out["enemies"] += 1
	for b: Battler in state.get_allies(actor):
		if b != actor and not b.is_dead and contains(state, zone, b):
			out["allies"] += 1
	return out


#True when the segment from a to b starts in, ends in or crosses a dark cell of any dark zone.
static func line_dark(state: BattleState, a: Vector3, b: Vector3) -> bool:
	if state == null or state.dark_zone_count <= 0 or state.battlefield == null:
		return false
	for zone: Dictionary in state.zones:
		if String(zone["kind"]) != DARK:
			continue
		var r: float = radius(zone)
		var touches: bool = false
		for q: Vector3 in zone["points"]:
			if _segment_gap(q, a, b) <= r:
				touches = true
				break
		if not touches:
			continue
		var fl: int = (zone["cells"] as Array)[0].z if not (zone["cells"] as Array).is_empty() else 0
		var steps: int = maxi(1, ceili(a.distance_to(b)))
		for i: int in range(steps + 1):
			var p: Vector3 = a.lerp(b, float(i) / float(steps))
			if _in_sphere(zone, p, r) and _reached(state, zone, Vector3i(roundi(p.x), roundi(p.y), fl)):
				return true
	return false


#True when the cloud fills cell: its surface point lies in the sphere and the cloud reaches it.
static func cell_dark(state: BattleState, zone: Dictionary, cell: Vector3i) -> bool:
	if state == null or state.battlefield == null:
		return false
	var c2 := Vector2i(cell.x, cell.y)
	var p := Vector3(cell.x, cell.y, state.battlefield.cell_base_elevation(c2, cell.z))
	return _in_sphere(zone, p, radius(zone)) and _reached(state, zone, cell)


static func _in_sphere(zone: Dictionary, p: Vector3, r: float) -> bool:
	for q: Vector3 in zone["points"]:
		if _gap(p, q) <= r:
			return true
	return false


#Largest per-axis distance in Paces between two points, the same measure as a sphere area.
static func _gap(p: Vector3, q: Vector3) -> float:
	var d: Vector3 = (p - q).abs()
	return maxf(d.x, maxf(d.y, d.z))


#Least per-axis gap from q to the segment a..b: the gap is convex and piecewise linear along the segment,
#so its minimum lies at an end or where one axis term crosses zero or meets another.
static func _segment_gap(q: Vector3, a: Vector3, b: Vector3) -> float:
	var d: Vector3 = q - a
	var e: Vector3 = b - a
	var ts: Array[float] = [0.0, 1.0]
	for i: int in range(3):
		if e[i] != 0.0:
			ts.append(d[i] / e[i])
		for j: int in range(i + 1, 3):
			if e[i] != e[j]:
				ts.append((d[i] - d[j]) / (e[i] - e[j]))
			if e[i] != -e[j]:
				ts.append((d[i] + d[j]) / (e[i] + e[j]))
	var best: float = INF
	for t: float in ts:
		best = minf(best, _gap(q, a + e * clampf(t, 0.0, 1.0)))
	return best


#A cell the cloud reaches from a stored cell: open sight with no unbroken window between; memoised per los_version.
static func _reached(state: BattleState, zone: Dictionary, cell: Vector3i) -> bool:
	var memo: Dictionary = zone.get("dark_memo", {})
	var key: String = "%d,%d,%d|%d" % [cell.x, cell.y, cell.z, state.battlefield.los_version]
	if memo.has(key):
		return bool(memo[key])
	var hit: bool = false
	for from: Vector3i in zone["cells"]:
		if from == cell:
			hit = true
			break
		var sight: Dictionary = LineOfSight.geometric(state, from, int(zone.get("height", 0)), 1, cell, 0, 1)
		if bool(sight.get("visible", false)) and (sight.get("windows", []) as Array).is_empty():
			hit = true
			break
	memo[key] = hit
	zone["dark_memo"] = memo
	return hit


#The best open sight from the stored cells to merc's body, {} when the cloud does not reach it.
#Unbroken windows stop a cloud; darkness does not, so the raw geometric result is used.
static func _sight(state: BattleState, zone: Dictionary, merc: Battler) -> Dictionary:
	if state.battlefield == null:
		return LineOfSight.clear_result()
	var fl: int = state.get_floor(merc)
	var body: Array[Vector2i] = BattleFootprint.cells(state, merc)
	var best: Dictionary = {}
	for from: Vector3i in zone["cells"]:
		if from.z == fl and body.has(Vector2i(from.x, from.y)):
			return LineOfSight.clear_result()
		for c: Vector2i in body:
			var sight: Dictionary = LineOfSight.geometric(state, from, int(zone.get("height", 0)), 1,
				Vector3i(c.x, c.y, fl), state.body_height(merc), merc.unit_size())
			if not bool(sight.get("visible", false)) or not (sight.get("windows", []) as Array).is_empty():
				continue
			if String(sight.get("cover", "none")) == "none":
				return sight
			if best.is_empty():
				best = sight
	return best
