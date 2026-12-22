class_name MovementDecider

const _WEIGHTS := preload("res://Scripts/Actions/Resources/AIWeightsConfig.tres")
const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")


#Moves a walk may buy this turn and the AP it holds back for an Attack the walk could set up.
#A Move Close by a blind shooter walks to a sight cell of move_target (nearest enemy when null) and holds the AP
#when that cell is reachable this turn with the AP held and cheaper than the ring; goal_cell is NO_CELL otherwise.
static func plan_moves(mover: Battler, enemies: Array, state: BattleState, action_name: String = "",
		move_target: Battler = null) -> Dictionary:
	var weapon := mover.equipped_weapon
	var reach := WeaponEvaluator.melee_reach_for(mover, weapon) if weapon != null and not weapon.is_ranged else 1
	var free: Dictionary = PaceBudget.turn_paces(mover, state, 0)
	var reserve := 0
	var goal := PathTargeter.NO_CELL
	if not enemies.is_empty():
		var near: Dictionary = nearest_enemy(mover, enemies, state)
		var attack_ap := state.get_cost(mover, "Attack", _CONFIG.attack_base_ap)
		if action_name == "Move Close":
			var target: Battler = move_target if move_target != null else near["merc"] as Battler
			goal = _sight_goal(mover, target, state, int(PaceBudget.turn_paces(mover, state, attack_ap)["paces"]))
		if goal != PathTargeter.NO_CELL or int(near["dist"]) <= int(free["paces"]) + reach:
			reserve = attack_ap
	var plan: Dictionary = PaceBudget.turn_paces(mover, state, reserve)
	if int(plan["paces"]) <= 0:
		plan = free
		reserve = 0
	var moves_allowed := int(plan["moves"])
	if int(plan["pool"]) <= 0:
		moves_allowed = maxi(1, moves_allowed)
	return {"paces": int(plan["paces"]), "pool": int(plan["pool"]), "moves_allowed": moves_allowed,
		"reserve_ap": reserve, "goal_cell": goal}


#Normal (no-penalty) weapon range of a shooter that can fire but cannot see target, 0 for no cap; -1 for anyone else.
static func blind_shot_range(mover: Battler, target: Battler, state: BattleState) -> int:
	var weapon := mover.equipped_weapon
	if target == null or state.battlefield == null or not WeaponEvaluator.is_ranged_usable(mover, weapon):
		return -1
	if bool(LineOfSight.check(state, mover, target)["visible"]):
		return -1
	return int(_normal_band(mover, weapon)["range"])


#The range band a shot carries no range flaw in, as {"range", "band"}: intended, or extended when no flaw applies.
static func _normal_band(mover: Battler, weapon: WeaponData) -> Dictionary:
	var bands := WeaponArmorPerkLibrary.ranged_ranges(mover, weapon)
	var flawless := WeaponArmorPerkLibrary.has_weapon_passive(mover, "weapon_passive:ignore_flaw_extended_range")
	if bool(mover.active_states.get("shotgun_overcharged", false)) or (int(bands["intended"]) > 0 and not flawless):
		return {"range": maxi(0, int(bands["intended"])), "band": "intended"}
	return {"range": maxi(0, int(bands["extended"])), "band": "extended"}


#Sight cell a blind shooter walks to: reachable within paces and cheaper than the ring on target; NO_CELL otherwise.
#A roof post the shooter scored comes first, so no sight cell is taken then.
static func _sight_goal(mover: Battler, target: Battler, state: BattleState, paces: int) -> Vector3i:
	var shot := blind_shot_range(mover, target, state)
	if shot < 0 or RoofPostScore.goal_cell(mover, state) != PathTargeter.NO_CELL:
		return PathTargeter.NO_CELL
	var pick: Dictionary = PathTargeter.best_sight_cell(mover, target, state, shot)
	var cell: Vector3i = pick["cell"]
	if cell == PathTargeter.NO_CELL or int(pick["cost"]) > paces:
		return PathTargeter.NO_CELL
	var ring := PathTargeter.ring_cost(mover, target, state)
	if ring >= 0 and int(pick["cost"]) >= ring:
		return PathTargeter.NO_CELL
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("MOVE SIGHT GOAL: %s near %s toward (%d,%d) F%d range=%d band=%s score=%.2f cost=%d" % [
			mover.merc_name, target.merc_name, cell.x, cell.y, cell.z, shot,
			_normal_band(mover, mover.equipped_weapon)["band"], float(pick["score"]), int(pick["cost"])])
	return PathTargeter._set_goal(mover, target, cell, state)


#Paces the mover can walk while keeping the AP of an Attack in reserve; at least 1.
static func sight_pace(mover: Battler, state: BattleState, attack_base_ap: int) -> int:
	return maxi(1, int(PaceBudget.turn_paces(mover, state,
		state.get_cost(mover, "Attack", attack_base_ap))["paces"]))


#Cheapest reachable cell within pace from which the target can be seen.
static func find_flanking_cell(mover: Battler, target: Battler, state: BattleState) -> Vector2i:
	if state.battlefield == null:
		return Vector2i(-1, -1)
	var pace := sight_pace(mover, state, _CONFIG.attack_base_ap)
	var mover_size: int = mover.unit_size()
	var reach: Dictionary = ReachCache.reachable_for(mover, state)
	var mover_floor := state.get_floor(mover)
	var best := Vector2i(-1, -1)
	var best_cost := 0
	for cell: Vector3i in reach.keys():
		var cost: int = reach[cell] as int
		if cost <= 0 or cost > pace or cell.z != mover_floor:
			continue
		if best != Vector2i(-1, -1) and cost >= best_cost:
			continue
		if state.is_position_occupied(Vector2i(cell.x, cell.y), mover, cell.z):
			continue
		if not (LineOfSight.check_from(state, cell, 0, mover_size, target)["visible"] as bool):
			continue
		best = Vector2i(cell.x, cell.y)
		best_cost = cost
	return best



static func is_in_danger(merc: Battler) -> bool:
	return merc.hp_ratio() <= _WEIGHTS.danger_hp_ratio


#Nearest enemy of enemies, or null when enemies is empty.
static func closest_enemy(
		mover: Battler,
		enemies: Array,
		state: BattleState) -> Battler:
	if enemies.is_empty():
		return null
	var best: Battler = nearest_enemy(mover, enemies, state)["merc"] as Battler
	return best if best != null else enemies[0]


#Closest enemy by grid distance and that distance: {"merc", "dist"}; max_dist below 0 means no cap.
#use_2d measures the flat Chebyshev distance and ignores elevation.
static func nearest_enemy(mover: Battler, enemies: Array, state: BattleState,
		max_dist: int = -1, use_2d: bool = false) -> Dictionary:
	var best: Battler = null
	var best_dist := 999999
	for enemy: Battler in enemies:
		var d := state.distance_2d(mover, enemy) if use_2d else state.distance_to(mover, enemy)
		if max_dist >= 0 and d > max_dist:
			continue
		if d < best_dist:
			best_dist = d
			best = enemy
	return {"merc": best, "dist": best_dist}
