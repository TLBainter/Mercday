class_name HuntGoal extends RefCounted

#While the party is unspotted and no merc sees a monster, Move Close walks each merc toward the lair centre plus its
#own offset of up to OFFSET paces per axis, rolled on a free standable cell. The goal is rolled again once the merc
#arrives within ARRIVED paces of it, or when the merc still stands where its last blind Move Close began.

const OFFSET := 3
const ARRIVED := 1
const ROLL_TRIES := 16


static func adjust_decision(merc: Battler, decision: Dictionary, state: BattleState, _turn: Dictionary,
		_lines: Array[String]) -> Dictionary:
	if merc == null or not MonsterHunt.is_unspotted(state) or String(decision.get("action_name", "")) != "Move Close":
		return decision
	if int(state._merc_team_index.get(merc, -1)) != 0 or party_sees_monster(state) or decision.has("watch"):
		return decision
	var goal: Vector3i = goal_for(merc, state)
	if goal == PathTargeter.NO_CELL:
		return decision
	if not state.hunt.has("stands"):
		state.hunt["stands"] = {}
	var stands: Dictionary = state.hunt["stands"]
	var here: Vector3i = state.pos3(merc)
	if arrived(merc, goal, state) or stands.get(merc, PathTargeter.NO_CELL) == here:
		(state.hunt["goals"] as Dictionary).erase(merc)
		goal = goal_for(merc, state)
	stands[merc] = here
	var out: Dictionary = decision.duplicate()
	out["goal_cell"] = goal
	return out


#True when any living merc has line of sight to any living hunted monster.
static func party_sees_monster(state: BattleState) -> bool:
	for a: Battler in state.teams[0]:
		if not BattleState._is_alive(a):
			continue
		for m: Battler in state.teams[1]:
			if MonsterHunt.is_hunted(state, m) and BattleState._is_alive(m) \
					and bool(LineOfSight.check(state, a, m).get("visible", false)):
				return true
	return false


#True when the merc stands within ARRIVED paces of goal on its floor.
static func arrived(merc: Battler, goal: Vector3i, state: BattleState) -> bool:
	var here: Vector3i = state.pos3(merc)
	return here.z == goal.z and maxi(absi(here.x - goal.x), absi(here.y - goal.y)) <= ARRIVED


#The merc's blind goal near the lair centre, rolled on a free standable cell away from the merc and kept until
#adjust_decision rolls it again.
static func goal_for(merc: Battler, state: BattleState) -> Vector3i:
	var center: Vector3i = state.hunt.get("lair_center", PathTargeter.NO_CELL) as Vector3i
	if center == PathTargeter.NO_CELL:
		return center
	var goals: Dictionary = state.hunt["goals"]
	if goals.has(merc):
		return goals[merc] as Vector3i
	var goal := center
	var near := center
	var found := false
	for i: int in range(ROLL_TRIES):
		var cell := _roll_cell(center, state)
		if not _free_standable(cell, merc, state):
			continue
		if not arrived(merc, cell, state):
			goal = cell
			found = true
			break
		near = cell
	if not found:
		goal = near
	goals[merc] = goal
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: %s heads for lair (%d,%d) F%d, goal (%d,%d)" % [
			merc.merc_name, center.x, center.y, center.z, goal.x, goal.y])
	return goal


static func _roll_cell(center: Vector3i, state: BattleState) -> Vector3i:
	var cell := Vector3i(center.x + randi_range(-OFFSET, OFFSET), center.y + randi_range(-OFFSET, OFFSET), center.z)
	var field: BattlefieldArea = state.battlefield
	if field != null:
		cell.x = clampi(cell.x, 0, field.width - 1)
		cell.y = clampi(cell.y, 0, field.length - 1)
	return cell


static func _free_standable(cell: Vector3i, merc: Battler, state: BattleState) -> bool:
	var field: BattlefieldArea = state.battlefield
	if field == null:
		return true
	return PathHelper.is_standable(cell, field, int(merc.stats.get("size", 1))) and not state.is_position_occupied(Vector2i(cell.x, cell.y), merc, cell.z)
