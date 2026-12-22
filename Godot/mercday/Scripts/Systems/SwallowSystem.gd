class_name SwallowSystem

#A Size 10 or more creature swallows a Grappled creature of Size 4 or less: the target leaves the field until a
#Break Free check frees it or the swallower dies, and every target still held is released alive after the battle.

const MIN_SWALLOWER_SIZE: int = 10
const MAX_TARGET_SIZE: int = 4
const ENGINE_NAME: String = "swallow"
const REACH: int = 1

static var _held: Dictionary = {}  #target Battler -> {"by": swallower Battler, "state": BattleState}


static func can_swallow(swallower: Battler, target: Battler, state: BattleState) -> bool:
	if swallower == null or target == null or state == null or swallower == target:
		return false
	if not BattleState._is_alive(swallower) or not BattleState._is_alive(target) or _held.has(swallower):
		return false
	if int(swallower.stats.get("size", 1)) < MIN_SWALLOWER_SIZE or int(target.stats.get("size", 1)) > MAX_TARGET_SIZE:
		return false
	return ConstStates.has_state(target, ConstStates.GRAPPLED) and state.are_opponents(swallower, target)


static func in_reach(swallower: Battler, target: Battler, state: BattleState) -> bool:
	return can_swallow(swallower, target, state) and state.distance_to(swallower, target) <= REACH


#The opponent in reach with the most HP left the swallower can take now; null when there is none.
static func target_in_reach(swallower: Battler, state: BattleState) -> Battler:
	var best: Battler = null
	for t: Battler in state.get_enemies(swallower):
		if in_reach(swallower, t, state) and (best == null or t.current_hp > best.current_hp):
			best = t
	return best


#Takes the target off the field inside the swallower; Grappled ends, since the hold is now the swallow.
static func swallow(swallower: Battler, target: Battler, state: BattleState, lines: Array[String]) -> bool:
	if not can_swallow(swallower, target, state):
		return false
	StateCascade.remove_state(target, ConstStates.GRAPPLED)
	target.off_field = true
	_held[target] = {"by": swallower, "state": state}
	lines.append("  %s swallows %s!" % [BattleState.colored_name(swallower, state), BattleState.colored_name(target, state)])
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("SWALLOW: %s swallows %s" % [swallower.merc_name, target.merc_name])
	return true


static func holder_of(target: Battler) -> Battler:
	var rec: Dictionary = _held.get(target, {})
	return rec.get("by", null) as Battler


static func is_swallowed(target: Battler) -> bool:
	return _held.has(target)


#The held target rolls the Break Free contest against its swallower; a win frees it.
static func break_free(target: Battler, state: BattleState, lines: Array[String]) -> bool:
	var swallower: Battler = holder_of(target)
	if swallower == null:
		return false
	var duel: Dictionary = CheckSystem.opposed_check(target, swallower, SpecialActionSystem.break_free_def(),
		SpecialActionSystem.break_free_def())
	var won: bool = bool(duel["a_wins"])
	lines.append("  BREAK FREE: %s %d successes vs %s %d -> %s" % [
		BattleState.colored_name(target, state), int((duel["a"] as Dictionary)["successes"]),
		BattleState.colored_name(swallower, state), int((duel["b"] as Dictionary)["successes"]),
		"breaks free" if won else "stays swallowed"])
	if won:
		release(target, state, lines)
	return won


#Every target held in this battle rolls its Break Free once.
static func on_round_start(state: BattleState, lines: Array[String]) -> void:
	for target: Battler in _targets_in(state):
		if _held.has(target):
			break_free(target, state, lines)


#Returns the target to the field at its last cell.
static func release(target: Battler, state: BattleState, lines: Array[String]) -> void:
	if not _held.has(target):
		return
	_held.erase(target)
	target.off_field = false
	lines.append("  %s is free of the swallow!" % BattleState.colored_name(target, state))


static func on_holder_death(dead: Battler, state: BattleState, lines: Array[String]) -> void:
	for target: Battler in _targets_in(state):
		if holder_of(target) == dead:
			release(target, state, lines)


#Releases every target still held in this battle; called once the battle has ended.
static func release_all(state: BattleState, lines: Array[String]) -> void:
	for target: Battler in _targets_in(state):
		release(target, state, lines)


static func _targets_in(state: BattleState) -> Array[Battler]:
	var out: Array[Battler] = []
	for target: Battler in _held:
		if (_held[target] as Dictionary).get("state") == state:
			out.append(target)
	return out
