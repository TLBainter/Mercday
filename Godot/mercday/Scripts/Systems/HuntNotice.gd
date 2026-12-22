class_name HuntNotice extends RefCounted

#Notice contests while the hunt runs unspotted: a merc stepping within a monster's radius makes that monster roll
#Notice with two flaws, once per monster per Move action. The first such roll in a Move action has every living merc
#roll flat Grace; the group value is their mean successes rounded up and serves every monster rolled in that Move.
#A monster spots the party only with more successes than the group value; a tie stays hidden. A sleeping monster
#rolls too, with one more flaw for each point its cognition falls short of 5. A monster with no line of sight to the
#merc rolls with one more flaw, and a Blinded or Deafened monster with one more each; all of them stack.
#state.hunt["rolled_move"] maps a merc to {move, open, pairs, group}: the walk being rolled for, the monsters it
#rolled and the group roll {value, count}, empty until a monster rolls.

const NOTICE_FLAWS := 2
const SIGHT_FLAW := 1
const BLINDED_FLAW := 1
const DEAFENED_FLAW := 1
const SLEEP_COGNITION := 5


#Walk hook for one entered cell at height; true when the party is spotted there and the walk stops.
static func check_cell(merc: Battler, cell: Vector3i, height: int, state: BattleState, lines: Array[String],
		move_id: int) -> bool:
	if not _rolls_for(merc, state):
		return false
	var marks: Dictionary = state.hunt["rolled_move"]
	var entry: Dictionary = marks.get(merc, {})
	if int(entry.get("move", -1)) != move_id:
		entry = {"move": move_id, "open": true, "pairs": {}, "group": {}}
		marks[merc] = entry
	return _roll_in_range(merc, cell, height, state, lines, entry)


#End-of-move hook every walker reaches; rolls the monsters in range this move has not rolled yet.
static func check_end(merc: Battler, state: BattleState, lines: Array[String]) -> void:
	if not _rolls_for(merc, state):
		return
	var marks: Dictionary = state.hunt["rolled_move"]
	var entry: Dictionary = marks.get(merc, {})
	if not bool(entry.get("open", false)):
		entry = {"pairs": {}, "group": {}}
	marks.erase(merc)
	_roll_in_range(merc, state.pos3(merc), state.get_height(merc), state, lines, entry)


#True while the party is unspotted and a hunted monster looks for a Hidden merc: it cannot target that merc.
static func hides(state: BattleState, watcher: Battler, target: Battler) -> bool:
	return MonsterHunt.is_unspotted(state) and MonsterHunt.is_hunted(state, watcher) \
		and ConstStates.has_state(target, ConstStates.HIDDEN)


static func _rolls_for(merc: Battler, state: BattleState) -> bool:
	return merc != null and MonsterHunt.is_unspotted(state) and int(state._merc_team_index.get(merc, -1)) == 0 \
		and BattleState._is_alive(merc)


static func _roll_in_range(merc: Battler, cell: Vector3i, height: int, state: BattleState, lines: Array[String],
		entry: Dictionary) -> bool:
	if state.battlefield == null:
		return false
	var pairs: Dictionary = entry["pairs"]
	for m: Battler in state.teams[1]:
		if pairs.has(m) or not MonsterHunt.is_hunted(state, m) or not BattleState._is_alive(m):
			continue
		var dist: int = state.distance_from(cell, height, m)
		var r: int = MonsterHunt.radius(m)
		if dist > r:
			continue
		pairs[m] = true
		if (entry["group"] as Dictionary).is_empty():
			entry["group"] = group_roll(state)
		if contest(m, merc, state, entry["group"], dist, r, cell):
			MonsterHunt.spot(state, merc, lines, "notice", m)
			return true
	return false


#Notice flaws for the monster: two, plus SLEEP_COGNITION less its cognition while it sleeps in the hunt.
static func notice_flaws(monster: Battler, state: BattleState) -> int:
	if not (state.hunt.get("asleep", []) as Array).has(monster):
		return NOTICE_FLAWS
	return NOTICE_FLAWS + maxi(0, SLEEP_COGNITION - int(monster.stats.get("cognition", 0)))


#Flat Grace for every living merc on the party side: {value, count}, value the mean successes rounded up.
static func group_roll(state: BattleState) -> Dictionary:
	var successes: Array[int] = []
	for b: Battler in state.teams[0]:
		if BattleState._is_alive(b):
			successes.append(int(CheckSystem.make_check(b, CheckSystem.grace_def(0))["successes"]))
	return {"value": group_value(successes), "count": successes.size()}


#Mean of the success counts rounded up; 0 for none.
static func group_value(successes: Array[int]) -> int:
	if successes.is_empty():
		return 0
	var total: int = 0
	for n: int in successes:
		total += n
	return ceili(float(total) / successes.size())


#True when the monster's Notice successes beat the group value; a tie favours the mercs.
static func spots(monster_successes: int, value: int) -> bool:
	return monster_successes > value


#Flaw parts for the monster noticing the merc at cell (NO_CELL: where the merc stands).
static func flaw_parts(monster: Battler, merc: Battler, state: BattleState,
		cell: Vector3i = PathTargeter.NO_CELL) -> Dictionary:
	return {
		"base": NOTICE_FLAWS,
		"sleep": notice_flaws(monster, state) - NOTICE_FLAWS,
		"sight": 0 if monster_sees(monster, merc, state, cell) else SIGHT_FLAW,
		"blinded": BLINDED_FLAW if ConstStates.has_state(monster, ConstStates.BLINDED) else 0,
		"deafened": DEAFENED_FLAW if ConstStates.has_state(monster, ConstStates.DEAFENED) else 0,
	}


static func flaw_total(parts: Dictionary) -> int:
	var total: int = 0
	for k: String in ["base", "sleep", "sight", "blinded", "deafened"]:
		total += int(parts.get(k, 0))
	return total


static func flaw_text(parts: Dictionary) -> String:
	return "base %d, sleep %d, no sight %d, blinded %d, deafened %d" % [int(parts.get("base", 0)),
		int(parts.get("sleep", 0)), int(parts.get("sight", 0)), int(parts.get("blinded", 0)),
		int(parts.get("deafened", 0))]


#True when the monster has line of sight to the merc, or to the cell the merc is entering when one is given.
static func monster_sees(monster: Battler, merc: Battler, state: BattleState,
		cell: Vector3i = PathTargeter.NO_CELL) -> bool:
	if cell == PathTargeter.NO_CELL:
		return bool(LineOfSight.check(state, monster, merc).get("visible", false))
	return bool(LineOfSight.check_cell(state, monster, cell, merc.unit_size()).get("visible", false))


#The monster's Notice less its flaws against the group Grace value; true when the monster spots the party.
static func contest(monster: Battler, merc: Battler, state: BattleState, group: Dictionary, dist: int = 0,
		r: int = 0, cell: Vector3i = PathTargeter.NO_CELL) -> bool:
	var parts: Dictionary = flaw_parts(monster, merc, state, cell)
	var flaws: int = flaw_total(parts)
	var nd: Dictionary = CheckSystem.notice_def()
	nd["flaws"] = flaws
	var got: int = int(CheckSystem.make_check(monster, nd)["successes"])
	var value: int = int(group.get("value", 0))
	var spotted: bool = spots(got, value)
	if EncounterLogger.is_active():
		EncounterLogger.log_verbose(("HUNT NOTICE: %s Notice-%d [%s] %ds vs group Grace %d from %d mercs (tie hides)"
			+ " for %s at %d/%d paces -> %s") % [monster.merc_name, flaws, flaw_text(parts), got, value,
			int(group.get("count", 0)), merc.merc_name, dist, r, "spotted" if spotted else "unseen"])
	return spotted
