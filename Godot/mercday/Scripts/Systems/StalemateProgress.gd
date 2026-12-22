class_name StalemateProgress

#Progress that keeps the no-target stalemate count from rising: a battler getting closer to its nearest enemy
#than it has been since the last attack, or a runner with a reachable flee goal.

static var _closest: Dictionary = {}   #Battler -> int, nearest enemy distance since the last rebase


static func reset() -> void:
	_closest.clear()


#Takes the present distances as the marks to beat.
static func rebase(state: BattleState) -> void:
	_closest.clear()
	closed_in(state)


#True when some battler stands closer to its nearest enemy than its mark; the marks move to the new distances.
static func closed_in(state: BattleState) -> bool:
	var closer := false
	for team: Array in state.teams:
		for m: Battler in team:
			if not BattleState._is_alive(m) or m.off_field:
				continue
			var d := _nearest_enemy(m, state)
			if d < 0:
				continue
			if _closest.has(m) and d < int(_closest[m]):
				closer = true
			if not _closest.has(m) or d < int(_closest[m]):
				_closest[m] = d
	return closer


#True while a fleeing battler holds a goal it can walk to this round.
static func flee_under_way(state: BattleState) -> bool:
	for team: Array in state.teams:
		for m: Battler in team:
			if not BattleState._is_alive(m) or m.off_field or not FleeSystem.is_fleeing(m):
				continue
			var tier := FleeGoal.goal_tier(m, state)
			if tier == 1 or tier == 2:
				return true
	return false


static func _nearest_enemy(m: Battler, state: BattleState) -> int:
	var best := -1
	for foe: Battler in state.get_enemies(m):
		if foe.off_field:
			continue
		var d := state.distance_to(m, foe)
		if best < 0 or d < best:
			best = d
	return best
