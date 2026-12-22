class_name DiveLanding

#A dive row: a flying creature drops onto a target's space, clears the space and lands at height 0.

const TAKE_OFF_META := &"dive_take_off"

#The struck space, or null when the user cannot dive on the target.
static func cell_for(merc: Battler, target: Battler, state: BattleState) -> Variant:
	if merc == null or target == null or state == null or not merc.is_flying() or state.get_height(merc) < 1:
		return null
	if target.is_dead or state.distance_to(merc, target) > 2 * int(merc.stats.get("pace", 0)):
		return null
	if state.battlefield != null and not bool(LineOfSight.check(state, merc, target).get("visible", true)):
		return null
	return state.pos3(target)


#Enhanced dice a dive gains: one per 2 height dived.
static func momentum_dice(merc: Battler, state: BattleState) -> int:
	return floori(state.get_height(merc) / 2.0)


#Creatures whose bodies overlap the user's footprint placed on the cell.
static func occupants(merc: Battler, cell: Vector3i, state: BattleState) -> Array[Battler]:
	var out: Array[Battler] = []
	var anchor := Vector2i(cell.x, cell.y)
	for m: Battler in state.positions.keys():
		if m == merc or m.off_field or m.is_dead or state.get_floor(m) != cell.z:
			continue
		if BattleFootprint.overlaps(anchor, merc.footprint_paces(), state.positions[m], m.footprint_paces()):
			out.append(m)
	return out


#Lands the user on the struck space after pushing every occupant clear, or beside it when one cannot be cleared.
static func land(merc: Battler, cell: Vector3i, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	var anchor := Vector2i(cell.x, cell.y)
	var from := state.get_position(merc)
	var dir := Vector2i(signi(anchor.x - from.x), signi(anchor.y - from.y))
	if dir == Vector2i.ZERO:
		dir = Vector2i(1, 0)
	var plan: Array = []
	var clear: bool = state.battlefield == null \
		or PathCost.body_fits(cell, state.battlefield, merc.unit_size(), merc.footprint_paces(), false)
	var in_way: Array[Battler] = []
	if clear:
		in_way = occupants(merc, cell, state)
	for m: Battler in in_way:
		var need: int = merc.footprint_paces()
		var push: Dictionary = {} if state.battlefield == null or ShoveResolver.is_rooted(m) \
			else ShoveResolver.walk_push(state, state.get_position(m), dir, need, cell.z, m)
		if push.is_empty() or int(push["paces"]) < need:
			clear = false
			break
		plan.append([m, push["cell"]])
	var spot: Variant = cell
	if clear:
		for entry: Array in plan:
			var m: Battler = entry[0]
			var to: Vector2i = entry[1]
			state.set_pos3(m, Vector3i(to.x, to.y, cell.z))
			lines.append("  %s is thrown clear!" % BattleState.colored_name(m, state))
	else:
		spot = beside(merc, cell, state)
	merc.active_states["aim_active"] = false
	#No ground space holds the body: the flyer pulls out of the dive and stays aloft.
	if spot == null and state.battlefield != null:
		return lines
	if spot != null:
		state.set_pos3(merc, spot as Vector3i)
	state.set_height(merc, 0)
	#A landed flyer takes off again at its next decision.
	var seen: Dictionary = state.get_meta(TAKE_OFF_META, {})
	seen.erase(merc)
	return lines


#Nearest cell next to the space where the user's body fits and overlaps nobody; null when none.
static func beside(merc: Battler, cell: Vector3i, state: BattleState) -> Variant:
	if state.battlefield == null:
		return null
	var reach: int = merc.footprint_paces() + 1
	var best: Variant = null
	var best_d: int = 1 << 30
	for dx: int in range(-reach, reach + 1):
		for dy: int in range(-reach, reach + 1):
			var c := Vector2i(cell.x + dx, cell.y + dy)
			if state.battlefield.clamp_position(c) != c or (dx == 0 and dy == 0):
				continue
			var at := Vector3i(c.x, c.y, cell.z)
			if not occupants(merc, at, state).is_empty():
				continue
			if not PathHelper.is_standable(at, state.battlefield, merc.unit_size()) \
					or not PathCost.body_fits(at, state.battlefield, merc.unit_size(), merc.footprint_paces(), false):
				continue
			var d: int = maxi(absi(dx), absi(dy))
			if d < best_d:
				best_d = d
				best = at
	return best


#A flier holding a dive row rises to height 1 at its first decision of the battle and after each dive landing,
#ceiling room allowing.
static func take_off(merc: Battler, state: BattleState) -> void:
	if state == null or not merc.is_flying() or merc.action_set == null:
		return
	var seen: Dictionary = state.get_meta(TAKE_OFF_META, {})
	if seen.has(merc):
		return
	seen[merc] = true
	state.set_meta(TAKE_OFF_META, seen)
	if state.get_height(merc) >= 1:
		return
	var has_dive := false
	for a: ActionData in merc.action_set.actions:
		if a != null and a.enabled and a.dive:
			has_dive = true
			break
	if not has_dive:
		return
	var field := state.battlefield
	if field != null:
		var pos := state.get_position(merc)
		var z := state.get_floor(merc)
		var ceil_e := PathCost.slab_above(pos, z, field)
		if ceil_e < PathCost.NO_CEILING and int(floor(ceil_e - field.cell_base_elevation(pos, z))) - merc.unit_size() < 1:
			return
	var oabs := state.absolute_height(merc)
	state.set_height(merc, 1)
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("ALTITUDE: %s h%d -> h%d reason=take_off" % [
			merc.merc_name, oabs, state.absolute_height(merc)])
