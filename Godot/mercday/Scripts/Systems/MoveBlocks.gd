class_name MoveBlocks

#Goals and targets a mover cannot close on, and how long each block holds.

static var _blocked_path_goals: Dictionary = {}


#Raises the round a goal cell stays blocked through; a later round already stored is kept.
static func _raise_blocked(key: Vector3i, level: int) -> void:
	if (_blocked_path_goals.get(key, 0) as int) < level:
		_blocked_path_goals[key] = level


#Records this round that the mover cannot close on move_target; record_target false marks only the merc.
static func _mark_blocked(merc: MercenaryData, move_target: MercenaryData, state: BattleState,
		record_target: bool = true) -> void:
	if record_target:
		var blocked: Dictionary = state.movement_blocked.get(merc, {}) as Dictionary
		blocked[move_target] = state.round_number
		state.movement_blocked[merc] = blocked
	merc.active_states["_move_blocked_round"] = state.round_number


#In-bounds cells of the eight around center, in DIRS8 order.
static func _ring8(center: Vector3i, field: BattlefieldArea) -> Array[Vector3i]:
	var ring: Array[Vector3i] = []
	for d: Vector2i in PathCost.DIRS8:
		var c := Vector3i(center.x + d.x, center.y + d.y, center.z)
		if not field.in_bounds_xy(c.x, c.y):
			continue
		ring.append(c)
	return ring


#True when the mover can only strike in melee: no weapon, a melee weapon, or a ranged weapon with an empty chamber.
static func _melee_only(merc: MercenaryData) -> bool:
	var w: WeaponData = merc.equipped_weapon
	if w == null:
		return true
	if w.is_throwable:
		return false
	return not w.is_ranged or merc.ammo_loaded <= 0


#True when the shooter's chamber is empty but its inventory still holds the loaded ammo type.
static func _carries_ammo(merc: MercenaryData) -> bool:
	var w: WeaponData = merc.equipped_weapon
	if w == null or not w.is_ranged or merc.ammo_loaded > 0:
		return false
	return int(merc.ammo_inventory.get(merc.ammo_loaded_type, 0)) > 0


#Records that the mover cannot close on a target above it and logs the one MOVE UNREACHABLE line.
static func _mark_unreachable(merc: MercenaryData, move_target: MercenaryData, state: BattleState,
		reach: int, gap: int) -> void:
	var reloadable := _carries_ammo(merc)
	_mark_blocked(merc, move_target, state, not reloadable)
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("MOVE UNREACHABLE: %s under %s h%d dist=%d reach=%d%s" % [
			merc.merc_name, move_target.merc_name, state.absolute_height(move_target), gap, reach,
			" reloadable" if reloadable else ""])


#True while a stored move block still holds; a target now inside melee reach may be picked again.
static func move_block_holds(merc: MercenaryData, target: MercenaryData, state: BattleState,
		marked_round: int) -> bool:
	if merc == null or target == null or state == null:
		return true
	if marked_round >= state.round_number:
		return true
	var mp := state.get_position(merc)
	var tp := state.get_position(target)
	if mp == Vector2i(-1, -1) or tp == Vector2i(-1, -1):
		return true
	var reach := WeaponArmorPerkLibrary.melee_reach(merc)
	if maxi(absi(mp.x - tp.x), absi(mp.y - tp.y)) > reach:
		return true
	return absi(state.absolute_height(target) - state.absolute_height(merc)) > reach
