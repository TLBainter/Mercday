class_name MonsterHunt extends RefCounted

#The opening of a battle against monsters: the party starts hidden at the entrance, the monster in its lair asleep
#or awake and unaware. Damage, an attack on an awake monster or a lost Notice contest spots the party and ends it.
#state.hunt holds {active, spotted, spotted_round, spot_cell, spot_monster, lair_center, lair_floor, asleep, slept,
#surprised_round, goals, wander, rolled_move}; an empty dictionary means no hunt runs.

const ORIGIN := "engine:hunt"
const SLEEP_CHANCE := 50
const SLEEP_CHANCE_IN_BAND := 90
#Diurnal kinds sleep from 20:00 to 7:00, nocturnal kinds from 6:00 to 22:00; [start hour, end hour).
const SLEEP_BANDS: Dictionary = {"diurnal": Vector2i(20, 7), "nocturnal": Vector2i(6, 22)}
#Paces around the lair centre an awake monster wanders over when the map has no lair chamber.
const WANDER_RADIUS := 4
#An awake monster heading to bed falls asleep this close to the lair centre, or anywhere in its lair area when
#it cannot step closer.
const BED_RADIUS := 1
#Rounds the unspotted hunt holds off the stalemate before the party's search finds the monster.
const HUNT_HOLD_ROUNDS := 20


static func is_active(state: BattleState) -> bool:
	return state != null and not state.hunt.is_empty() and bool(state.hunt.get("active", false))


#True while the hunt runs and nobody has spotted the party.
static func is_unspotted(state: BattleState) -> bool:
	return is_active(state) and not bool(state.hunt.get("spotted", false))


#Notice radius in paces: a quarter of the monster level, half with the Notice Circumstance, rounded down; never under 1.
static func radius(monster: Battler) -> int:
	var level: int = int(monster.stats.get("level", 1))
	if bool(monster.circumstance_flags.get(ConstCircumstances.NOTICE_COGNITION, false)):
		return maxi(1, level >> 1)
	return maxi(1, level >> 2)


static func is_hunted(state: BattleState, m: Battler) -> bool:
	return m is Monster and int(state._merc_team_index.get(m, -1)) == 1


static func in_sleep_band(kind: String, hour: int) -> bool:
	if hour < 0 or not SLEEP_BANDS.has(kind):
		return false
	var band: Vector2i = SLEEP_BANDS[kind]
	if band.x < band.y:
		return hour >= band.x and hour < band.y
	return hour >= band.x or hour < band.y


static func sleep_chance(kind: String, hour: int) -> int:
	if not SLEEP_BANDS.has(kind):
		return 0
	return SLEEP_CHANCE_IN_BAND if in_sleep_band(kind, hour) else SLEEP_CHANCE


#The hour before the kind's sleep starts.
static func near_bedtime(kind: String, hour: int) -> bool:
	if hour < 0 or not SLEEP_BANDS.has(kind):
		return false
	return hour == ((SLEEP_BANDS[kind] as Vector2i).x + 23) % 24


#Why the battle opens without a hunt; "" when it opens with one.
static func skip_reason(state: BattleState) -> String:
	if not state.hunt_opening:
		return "off"
	if state.teams.size() < 2 or (state.teams[1] as Array).is_empty():
		return "no enemies"
	for m: Battler in state.teams[1]:
		if not (m is Monster):
			return "a non-monster on the enemy side"
	if not state.rescue.is_empty():
		return "rescue"
	for m: Battler in state.teams[0]:
		if ConstStates.has_state(m, ConstStates.SURPRISED):
			return "the party is ambushed"
	return ""


#Opening step after spawn placement: hides the party, stores the lair centre and rolls each monster's sleep.
static func on_battle_start(state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	state.hunt = {}
	if not state.hunt_opening:
		return lines
	var has_monster: bool = false
	if state.teams.size() >= 2:
		for m: Battler in state.teams[1]:
			if m is Monster:
				has_monster = true
	if not has_monster:
		return lines
	var why: String = skip_reason(state)
	if why != "":
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("HUNT: no opening (%s)" % why)
		return lines
	var center: Vector3i = lair_center_of(state)
	var asleep: Array[Battler] = []
	state.hunt = {"active": true, "spotted": false, "spotted_round": -1, "lair_center": center,
		"asleep": asleep, "slept": 0, "surprised_round": {}, "goals": {}, "wander": {}, "rolled_move": {}}
	var hidden: int = 0
	var removal: Array[String] = []
	for m: Battler in state.teams[0]:
		if not BattleState._is_alive(m):
			continue
		StateCascade.apply_state(m, ConstStates.HIDDEN, null, "", ORIGIN, removal, true)
		hidden += 1
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: opening, lair (%d,%d) F%d, hour %s, %d mercs hidden" % [
			center.x, center.y, center.z, str(state.hour) if state.hour >= 0 else "unknown", hidden])
		EncounterLogger.log_verbose("STEALTH: the party starts hidden at the entrance")
	lines.append("[color=gray]The party slips in unseen; the lair lies ahead.[/color]")
	for m: Battler in state.teams[1]:
		if BattleState._is_alive(m):
			_roll_sleep(m as Monster, state, lines)
	return lines


#Centre of the monster bodies on the first monster's floor; the anchor is the body centre. On a cavern where the
#first monster stands in the lair chamber it is that chamber's centre, the area the unaware monster wanders.
static func lair_center_of(state: BattleState) -> Vector3i:
	var sum := Vector2i.ZERO
	var n: int = 0
	var lair_floor: int = 0
	var first := Vector2i(-1, -1)
	for m: Battler in state.teams[1]:
		if not (m is Monster):
			continue
		var p: Vector3i = state.pos3(m)
		if n == 0:
			lair_floor = p.z
			first = Vector2i(p.x, p.y)
		sum += Vector2i(p.x, p.y)
		n += 1
	if n == 0:
		return PathTargeter.NO_CELL
	var field: BattlefieldArea = state.battlefield
	if field != null and field.is_cavern and field.spawn_zone_b.has(first):
		return Vector3i(field.spawn_center_b.x, field.spawn_center_b.y, lair_floor)
	return Vector3i(roundi(sum.x / float(n)), roundi(sum.y / float(n)), lair_floor)


static func _roll_sleep(m: Monster, state: BattleState, lines: Array[String]) -> void:
	var chance: int = sleep_chance(m.sleep, state.hour)
	var roll: int = randi_range(1, 100) if chance > 0 else 0
	var sleeps: bool = chance > 0 and roll <= chance
	if sleeps:
		_fall_asleep(m, state)
		lines.append("  %s sleeps in its lair." % BattleState.colored_name(m, state))
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: %s %s (sleep %s, chance %d%%, roll %s)" % [
			m.merc_name, "asleep" if sleeps else "awake, unaware", m.sleep, chance,
			str(roll) if chance > 0 else "none"])


static func _fall_asleep(m: Battler, state: BattleState) -> void:
	var removal: Array[String] = []
	StateCascade.apply_state(m, ConstStates.UNCONSCIOUS, null, "", ORIGIN, removal, true)
	var asleep: Array = state.hunt["asleep"]
	if not asleep.has(m):
		asleep.append(m)
	state.hunt["slept"] = int(state.hunt["slept"]) + 1


#Ends the opening once: Hidden ends for everyone and every sleeping monster wakes; by and watcher may be null.
#A sighting by a watcher that by does not recognize, such as a disguised creature, is ignored.
#spot_cell is the watcher's cell at spot time, or the lair centre when no watcher is known.
static func spot(state: BattleState, by: Battler, lines: Array[String], reason: String,
		watcher: Battler = null) -> void:
	if not is_unspotted(state):
		return
	if by != null and watcher != null and not ShapeshiftSystem.recognizes(by, watcher):
		return
	var by_merc: bool = by != null and int(state._merc_team_index.get(by, -1)) == 0
	if by_merc and watcher == null:
		watcher = _first_monster(state)
	state.hunt["spotted"] = true
	state.hunt["spotted_round"] = state.round_number
	state.hunt["spot_monster"] = watcher
	state.hunt["spot_cell"] = state.pos3(watcher) if watcher != null else state.hunt.get("lair_center", Vector3i.ZERO)
	for team: Array in state.teams:
		for m: Battler in team:
			if ConstStates.has_state(m, ConstStates.HIDDEN):
				StateInfliction.remove_noted(m, ConstStates.HIDDEN, state, "cause")
	var asleep: Array = state.hunt["asleep"]
	for m: Battler in asleep.duplicate():
		_wake(m, state, lines)
	asleep.clear()
	if by_merc and watcher != null:
		lines.append("  %s notices %s!" % [BattleState.colored_name(watcher, state),
			BattleState.colored_name(by, state)])
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: spotted by %s (%s), round %d" % [
			by.merc_name if by != null else "nobody", reason, state.round_number])
		EncounterLogger.log_verbose("STEALTH: Hidden ends for every merc")


static func _first_monster(state: BattleState) -> Battler:
	for m: Battler in state.teams[1]:
		if m is Monster and BattleState._is_alive(m):
			return m
	return null


static func _wake(m: Battler, state: BattleState, lines: Array[String]) -> void:
	(state.hunt["asleep"] as Array).erase(m)
	if not ConstStates.has_state(m, ConstStates.UNCONSCIOUS):
		return
	if not StateInfliction.remove_noted(m, ConstStates.UNCONSCIOUS, state, "cause"):
		return
	if BattleState._is_alive(m):
		lines.append("  %s wakes!" % BattleState.colored_name(m, state))
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("WAKE: %s wakes (round %d)" % [m.merc_name, state.round_number])


#Damage of 1 or more on a monster while the party is unspotted: the party is spotted and the monster, if it still
#stands, is Surprised for the rest of the round. attacker may be null.
static func on_damaged(defender: Battler, attacker: Battler, state: BattleState) -> Array[String]:
	var lines: Array[String] = []
	if defender == null or not is_unspotted(state) or not is_hunted(state, defender):
		return lines
	var was_asleep: bool = (state.hunt["asleep"] as Array).has(defender)
	spot(state, attacker, lines, "damage")
	_surprise(defender, state, lines, "asleep" if was_asleep else "unaware")
	return lines


#An attack made on an awake monster while the party is unspotted, hit or miss: the party is spotted and the
#monster is Surprised. A sleeping monster wakes only through damage. atk is the attack roll result.
static func on_attacked(attacker: Battler, target: Battler, state: BattleState, atk: Dictionary = {}) -> Array[String]:
	var lines: Array[String] = []
	if target == null or not is_unspotted(state) or not is_hunted(state, target):
		return lines
	if attacker != null and int(state._merc_team_index.get(attacker, -1)) == 1:
		return lines
	if bool(atk.get("no_los", false)) or bool(atk.get("no_ammo", false)):
		return lines
	if (state.hunt["asleep"] as Array).has(target):
		return lines
	spot(state, attacker, lines, "attack")
	_surprise(target, state, lines, "attacked")
	return lines


static func _surprise(m: Battler, state: BattleState, lines: Array[String], why: String) -> void:
	if m.is_dead or m.off_field or not BattleState._is_alive(m) or ConstStates.has_state(m, ConstStates.DYING):
		return
	if ConstStates.has_state(m, ConstStates.UNCONSCIOUS):
		StateInfliction.remove_noted(m, ConstStates.UNCONSCIOUS, state, "damage")
	var removal: Array[String] = []
	StateCascade.apply_state(m, ConstStates.SURPRISED, null, "", ORIGIN, removal, true)
	(state.hunt["surprised_round"] as Dictionary)[m] = state.round_number
	lines.append("  %s is surprised!" % BattleState.colored_name(m, state))
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("WAKE: %s wakes Surprised (%s, round %d)" % [m.merc_name, why, state.round_number])


#Surprised from the hunt lasts the rest of the round it landed in.
static func end_of_round(state: BattleState) -> void:
	_clear_surprised(state, state.round_number + 1)


#Clears any hunt Surprised left from an earlier round.
static func on_round_start(state: BattleState) -> void:
	_clear_surprised(state, state.round_number)


static func _clear_surprised(state: BattleState, before_round: int) -> void:
	if not is_active(state):
		return
	var marks: Dictionary = state.hunt["surprised_round"]
	for key: Variant in marks.keys():
		if int(marks[key]) >= before_round:
			continue
		var m: Battler = key as Battler
		marks.erase(key)
		if m != null and ConstStates.has_state(m, ConstStates.SURPRISED) \
				and StateInfliction.remove_noted(m, ConstStates.SURPRISED, state, "time") \
				and EncounterLogger.is_active():
			EncounterLogger.log_verbose("HUNT: Surprised ends on %s" % m.merc_name)


#The unspotted hunt keeps the battle running while nobody attacks, for HUNT_HOLD_ROUNDS rounds; after that the
#party's search finds the first monster and the fight starts.
static func suspends_stalemate(state: BattleState) -> bool:
	if not is_unspotted(state):
		return false
	if state.round_number < HUNT_HOLD_ROUNDS:
		return true
	var lines: Array[String] = []
	spot(state, null, lines, "search", _first_monster(state))
	if EncounterLogger.is_active():
		for line: String in lines:
			EncounterLogger.log_line(line)
	return false


#Turn hook for a monster: true when the hunt took the turn. A monster still Surprised from the hunt loses it;
#an awake unaware monster wanders its lair or beds down.
static func start_of_turn(m: Battler, state: BattleState, lines: Array[String]) -> bool:
	if not is_active(state) or not is_hunted(state, m):
		return false
	if (state.hunt["surprised_round"] as Dictionary).has(m) and ConstStates.has_state(m, ConstStates.SURPRISED):
		lines.append("  %s is surprised and cannot act!" % BattleState.colored_name(m, state))
		return true
	if bool(state.hunt["spotted"]):
		return false
	unaware_turn(m, state, lines)
	return true


static func unaware_turn(m: Battler, state: BattleState, lines: Array[String]) -> void:
	var center: Vector3i = state.hunt["lair_center"]
	var kind: String = (m as Monster).sleep if m is Monster else "none"
	if near_bedtime(kind, state.hour):
		_bed_turn(m, state, center, lines)
		return
	var goals: Dictionary = state.hunt["wander"]
	var goal: Vector3i = goals.get(m, PathTargeter.NO_CELL) as Vector3i
	if goal == PathTargeter.NO_CELL or goal == state.pos3(m):
		goal = _wander_goal(m, state, center)
		goals[m] = goal
	if goal == PathTargeter.NO_CELL or _short_move(m, state, goal, lines) == 0:
		goals.erase(m)
		lines.append("  %s keeps still, unaware." % BattleState.colored_name(m, state))
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("HUNT: %s keeps still, unaware" % m.merc_name)
		return
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: %s wanders its lair toward (%d,%d) F%d" % [
			m.merc_name, goal.x, goal.y, goal.z])


#Within the hour before its sleep starts the monster walks to the lair centre and falls asleep there.
static func _bed_turn(m: Battler, state: BattleState, center: Vector3i, lines: Array[String]) -> void:
	var walked: int = 0
	if _bed_distance(m, state, center) > BED_RADIUS:
		walked = _short_move(m, state, center, lines)
	var dist: int = _bed_distance(m, state, center)
	if dist <= BED_RADIUS or (walked == 0 and _in_lair_area(state, state.pos3(m), center)):
		_fall_asleep(m, state)
		lines.append("  %s beds down in its lair and falls asleep." % BattleState.colored_name(m, state))
		if EncounterLogger.is_active():
			EncounterLogger.log_verbose("HUNT: %s falls asleep at the lair centre (hour %d)" % [m.merc_name, state.hour])
		return
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose("HUNT: %s heads to the lair centre to sleep (%d paces left)" % [m.merc_name, dist])


static func _bed_distance(m: Battler, state: BattleState, center: Vector3i) -> int:
	var p: Vector3i = state.pos3(m)
	if p.z != center.z:
		return 9999
	return maxi(absi(p.x - center.x), absi(p.y - center.y))


#The lair chamber on caverns; elsewhere the cells within WANDER_RADIUS of the lair centre.
static func _in_lair_area(state: BattleState, cell: Vector3i, center: Vector3i) -> bool:
	if cell.z != center.z:
		return false
	var field: BattlefieldArea = state.battlefield
	if field != null and field.is_cavern and not field.spawn_zone_b.is_empty():
		return field.spawn_zone_b.has(Vector2i(cell.x, cell.y))
	return maxi(absi(cell.x - center.x), absi(cell.y - center.y)) <= WANDER_RADIUS


static func _wander_goal(m: Battler, state: BattleState, center: Vector3i) -> Vector3i:
	if state.battlefield == null:
		return PathTargeter.NO_CELL
	var reach: Dictionary = ReachCache.reachable_for(m, state)
	var own: Vector3i = state.pos3(m)
	var options: Array[Vector3i] = []
	for key: Variant in reach.keys():
		var cell: Vector3i = key as Vector3i
		if cell == own or int(reach[key]) >= PathTargeter.JUMP_COST_OFFSET:
			continue
		if _in_lair_area(state, cell, center):
			options.append(cell)
	if options.is_empty():
		return PathTargeter.NO_CELL
	return options[randi() % options.size()]


#One Move action's paces toward the goal; returns the cells walked.
static func _short_move(m: Battler, state: BattleState, goal: Vector3i, lines: Array[String]) -> int:
	if state.battlefield == null or state.pos3(m) == goal:
		return 0
	if StateEffects.is_blocked(m, "action:move") or PaceBudget.pace_per_move(m) <= 0:
		return 0
	var path: Array[Vector3i] = RescueWalk.path_to(m, state, goal)
	if path.size() < 2:
		return 0
	if state.get_pace_pool(m) <= 0:
		if not state.can_afford(m, state.get_cost(m, "Move Close", AutoBattle.MOVE_BASE_AP)):
			return 0
		PaceBudget.buy_move(m, state, "Move Close")
	var pace: int = state.get_pace_pool(m)
	if pace <= 0:
		return 0
	return RescueWalk.walk(m, state, path, mini(pace, path.size() - 1), lines).size()
