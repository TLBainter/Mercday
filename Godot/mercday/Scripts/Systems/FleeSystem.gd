class_name FleeSystem

#A losing merc whose flee value reaches the gate may break and run for the map edge; abandoners leave the party after it.

const _CONFIG := preload("res://Scripts/Actions/Resources/BattleConfig.tres")

static var enabled: bool = true
#Test hook: each entry is popped as the next d100 before any random roll.
static var forced_rolls: Array[int] = []
static var forced: Dictionary = {}   #merc -> true; kidnap forces flee with no gate, roll or Terrified
static var checks_rolled: int = 0
static var withdraws: int = 0
static var goal_cache: Dictionary = {}     #Battler -> {"round": int, "goal": Vector3i}
static var _immune_logged: Dictionary = {}  #Battler -> true
#A flee turn that ends with no goal or on the cell it began is stalled; this many in a row end the flee.
const STALL_LIMIT := 2
static var _flee_stall: Dictionary = {}     #Battler -> {"at": Vector3i, "h": int, "count": int}
static var _stalled_out: Dictionary = {}    #Battler -> true; stopped by stalling, rolls no new flee check this battle


static func reset() -> void:
	forced_rolls.clear()
	checks_rolled = 0
	withdraws = 0
	forced.clear()
	goal_cache.clear()
	_immune_logged.clear()
	_flee_stall.clear()
	_stalled_out.clear()
	enabled = true


static func begin_battle() -> void:
	goal_cache.clear()
	_immune_logged.clear()
	_flee_stall.clear()
	_stalled_out.clear()


static func _team_index(merc: Battler, state: BattleState) -> int:
	if state == null:
		return -1
	for i: int in range(state.teams.size()):
		if (state.teams[i] as Array).has(merc):
			return i
	return -1


#Percent of the team's summed maximum HP that is gone; escaped members are left out of both sums.
static func missing_percent(team: Array, state: BattleState) -> float:
	var total := 0.0
	var missing := 0.0
	for m: Variant in team:
		if not (m is Battler) or state.escaped.has(m):
			continue
		var merc := m as Battler
		var mx := maxf(1.0, float(merc.stats.get("maximum_hit_points", 0)))
		total += mx
		if merc.is_dead or merc.current_hp <= 0 or state.removed_from_field.has(merc):
			missing += mx
		else:
			missing += clampf(mx - float(merc.current_hp), 0.0, mx)
	return missing / maxf(1.0, total) * 100.0


static func swing(merc: Battler, state: BattleState) -> float:
	if state == null or state.teams.size() < 2:
		return 0.0
	var i := _team_index(merc, state)
	if i == -1:
		return 0.0
	return missing_percent(state.teams[i] as Array, state) - missing_percent(state.teams[1 - i] as Array, state)


#The flee value a merc must reach to roll: higher when the enemy team holds a monster.
static func gate(merc: Battler, state: BattleState) -> float:
	var i := _team_index(merc, state)
	if i != -1 and state.teams.size() >= 2:
		for m: Variant in state.teams[1 - i] as Array:
			if m is Monster:
				return _CONFIG.flee_gate_monster
	return _CONFIG.flee_gate


static func spread(merc: Battler, state: BattleState) -> float:
	var i := _team_index(merc, state)
	if i == -1:
		return 0.0
	var team := state.teams[i] as Array
	var count := 0
	for m: Variant in team:
		if m == merc or not (m is Battler):
			continue
		if is_fleeing(m as Battler) or state.escaped.has(m):
			count += 1
	return count / float(team.size()) * 100.0


#True when this turn is a flee turn: a merc already fleeing keeps running, or a new check sends it running.
static func start_of_turn(merc: Battler, state: BattleState, lines: Array[String]) -> bool:
	if state == null or not BattleState._is_alive(merc) or ConstStates.has_state(merc, ConstStates.DYING):
		return false
	if forced.has(merc) and merc.flee_intent:
		return true
	if merc.flee_intent:
		if ConstStates.has_state(merc, ConstStates.TERRIFIED):
			if _note_stall(merc, state) >= STALL_LIMIT:
				_end_stalled(merc, lines)
				return false
			state.clear_state_timer(merc, ConstStates.TERRIFIED)
			return true
		lines.append_array(stop(merc))
	if not enabled or not state.flee_enabled or _stalled_out.has(merc):
		return false
	var sheet := float(merc.stats.get("flee", 0.0))
	var sw := swing(merc, state)
	var v := sheet + sw
	if sw <= 0.0 or v < gate(merc, state):
		return false
	if StateEffects.is_immune(merc, ConstStates.TERRIFIED):
		if not _immune_logged.has(merc):
			_immune_logged[merc] = true
			lines.append("  FLEE IMMUNE: %s" % merc.merc_name)
		return false
	var sp := spread(merc, state)
	checks_rolled += 1
	var a := Dice.d100(forced_rolls)
	var head := "  FLEE CHECK: %s flee %.1f (sheet %.1f swing %.1f spread %.1f) d100 %d" % [
			merc.merc_name, v + sp, sheet, sw, sp, a]
	if float(a) > v + sp:
		lines.append(head + " -> stays")
		return false
	var b := Dice.d100(forced_rolls)
	var abandons := float(b) <= v / 2.0
	lines.append(head + " -> runs; d100 %d vs %.1f -> %s" % [b, v / 2.0, "deserts" if abandons else "will rejoin"])
	merc.flee_intent = true
	merc.flee_abandons = abandons
	merc.flee_escape_paces = 0
	var rm: Array[String] = ["interact"]
	var ok := StateCascade.apply_state(merc, ConstStates.TERRIFIED, ConstStates.get_source(merc, ConstStates.TERRIFIED),
			"", "engine:flee", rm)
	if not ok:
		_reset_flee_fields(merc)
		return false
	state.clear_state_timer(merc, ConstStates.TERRIFIED)
	_note_stall(merc, state)
	lines.append("  %s breaks and runs!" % BattleState.colored_name(merc, state))
	return true


#Stalled flee turns in a row, counting the one just ended: it had no goal, or the merc is where it began it.
#Only a goal computed during that turn counts. Banking paces on the map edge is progress, not a stall.
static func _note_stall(merc: Battler, state: BattleState) -> int:
	var at := state.pos3(merc)
	var h := state.get_height(merc)
	var prev: Variant = _flee_stall.get(merc)
	var count := 0
	if prev is Dictionary and not FleeGoal.on_edge(merc, state):
		var last: Dictionary = prev as Dictionary
		var cached: Variant = goal_cache.get(merc)
		var no_goal: bool = cached is Dictionary 			and int((cached as Dictionary).get("round", -1)) >= int(last.get("round", 0)) 			and int((cached as Dictionary).get("tier", -1)) == 0
		var still: bool = last["at"] == at and int(last["h"]) == h
		if no_goal or still:
			count = int(last["count"]) + 1
	_flee_stall[merc] = {"at": at, "h": h, "count": count, "round": state.round_number}
	return count


#Ends a flee that stalled out: Terrified from the flee clears and the merc fights from here on.
static func _end_stalled(merc: Battler, lines: Array[String]) -> void:
	if is_flee_terrified(merc):
		StateCascade.remove_state(merc, ConstStates.TERRIFIED)
	lines.append("  FLEE STALLED: %s has nowhere to run and turns to fight" % merc.merc_name)
	lines.append_array(stop(merc))
	_stalled_out[merc] = true


static func is_flee_terrified(merc: Battler) -> bool:
	for src: Dictionary in StateSources.state_sources(merc, ConstStates.TERRIFIED):
		if str(src.get("kind", "")) == "engine" and str(src.get("name", "")) == "flee":
			return true
	return false


static func is_fleeing(merc: Battler) -> bool:
	return merc != null and merc.flee_intent \
		and (forced.has(merc) or ConstStates.has_state(merc, ConstStates.TERRIFIED))


static func hold(merc: Battler, state: BattleState) -> void:
	if state != null and is_fleeing(merc):
		state.clear_state_timer(merc, ConstStates.TERRIFIED)


static func _reset_flee_fields(merc: Battler) -> void:
	merc.flee_intent = false
	merc.flee_abandons = false
	merc.flee_escape_paces = 0


static func stop(merc: Battler) -> Array[String]:
	_reset_flee_fields(merc)
	goal_cache.erase(merc)
	_flee_stall.erase(merc)
	forced.erase(merc)
	var out: Array[String] = ["  FLEE ENDED: %s" % merc.merc_name]
	return out


static func escaping_bonus(enemy: Battler, state: BattleState) -> float:
	if state == null or not is_fleeing(enemy):
		return 0.0
	if not AuraTactics.is_aura_source(enemy) and not state.priority_targets.has(enemy):
		return 0.0
	return minf(1.25, 0.5 + 0.05 * float(enemy.flee_escape_paces))


static func pursuit_paces(enemy: Battler, state: BattleState) -> float:
	return escaping_bonus(enemy, state) * float(_CONFIG.flee_pursuit_paces)


static func has_better_quarry(cur: Battler, valid: Array, state: BattleState) -> bool:
	if state == null:
		return false
	var own := escaping_bonus(cur, state)
	for other: Variant in valid:
		if other is Battler and other != cur and escaping_bonus(other as Battler, state) > own:
			return true
	return false


static func clear_merc(merc: Battler) -> void:
	if is_flee_terrified(merc):
		StateCascade.remove_state(merc, ConstStates.TERRIFIED)
	merc.off_field = false
	_reset_flee_fields(merc)
	forced.erase(merc)
	merc.advantage_immune = false
