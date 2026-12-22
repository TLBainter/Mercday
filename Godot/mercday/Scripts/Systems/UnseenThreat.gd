class_name UnseenThreat extends RefCounted

#What a party knows about enemies that are aware of it while nobody on the party sees them: the last known cell,
#whether the enemy is closing and its predicted path to the party. An unseen enemy's true cell is never read.

const NO_CELL := Vector3i(-1, -1, -1)
#Paces the anchor merc may move before a cached path is planned again.
const ANCHOR_SLACK := 2
#Paces one floor step counts as in the nearest-merc distance.
const FLOOR_PACES := 4


#Records a sighting of every enemy the merc sees.
static func note_sightings(merc: Battler, enemies: Array[Battler], state: BattleState) -> void:
	if state == null or state.battlefield == null or merc == null:
		return
	for e: Battler in enemies:
		if bool(LineOfSight.check(state, merc, e).get("visible", false)):
			record_sighting(e, state)


#Writes the enemy's cell and round; a new cell or a new round shifts the old entry to prev_cell and prev_round.
static func record_sighting(e: Battler, state: BattleState) -> void:
	var cell: Vector3i = state.pos3(e)
	var old: Dictionary = state.sightings.get(e, {}) as Dictionary
	var entry: Dictionary = {"cell": cell, "round": state.round_number, "prev_cell": NO_CELL, "prev_round": -1}
	if not old.is_empty():
		if (old["cell"] as Vector3i) == cell and int(old["round"]) == state.round_number:
			return
		entry["prev_cell"] = old["cell"]
		entry["prev_round"] = old["round"]
	state.sightings[e] = entry


#The cell the party last saw the enemy on, else the hunt spot cell for a hunted monster, else NO_CELL.
static func known_cell(enemy: Battler, state: BattleState) -> Vector3i:
	if state.sightings.has(enemy):
		return (state.sightings[enemy] as Dictionary)["cell"] as Vector3i
	if MonsterHunt.is_active(state) and state.hunt.has("spot_cell") \
			and (state.hunt.get("spot_monster") == enemy or MonsterHunt.is_hunted(state, enemy)):
		return state.hunt["spot_cell"] as Vector3i
	return NO_CELL


#During a hunt only a spotted party is known to a hunted monster; otherwise an enemy the party has sighted is aware.
static func is_aware(enemy: Battler, state: BattleState) -> bool:
	if MonsterHunt.is_active(state):
		return MonsterHunt.is_hunted(state, enemy) and not MonsterHunt.is_unspotted(state)
	return state.sightings.has(enemy)


#True when any living opponent of the enemy has line of sight to it.
static func party_sees(enemy: Battler, state: BattleState) -> bool:
	for a: Battler in state.get_enemies(enemy):
		if bool(LineOfSight.check(state, a, enemy).get("visible", false)):
			return true
	return false


#An enemy that cannot move never closes. An awake hunted monster closes while the party is unspotted; any other
#enemy closes when its last sighting brought it at least one pace nearer the party than the sighting before, until
#that sighting is stale.
static func closing(enemy: Battler, state: BattleState) -> bool:
	if ConstStates.has_state(enemy, ConstStates.ROOTED) or StateEffects.is_blocked(enemy, "action:move"):
		return false
	if MonsterHunt.is_unspotted(state) and MonsterHunt.is_hunted(state, enemy) \
			and not ConstStates.has_state(enemy, ConstStates.UNCONSCIOUS):
		return true
	var s: Dictionary = state.sightings.get(enemy, {}) as Dictionary
	if s.is_empty() or (s["prev_cell"] as Vector3i) == NO_CELL or is_stale(enemy, state):
		return false
	var party: Array[Battler] = state.get_enemies(enemy)
	return _nearest_dist(s["prev_cell"] as Vector3i, party, state) - _nearest_dist(s["cell"] as Vector3i, party, state) >= 1


#True when the last sighting is more than FleeSystem.STALL_LIMIT rounds past the predicted arrival from its cell.
static func is_stale(enemy: Battler, state: BattleState) -> bool:
	var s: Dictionary = state.sightings.get(enemy, {}) as Dictionary
	if s.is_empty():
		return false
	var eta: float = 0.0
	var cached: Dictionary = state.threat_paths.get(enemy, {}) as Dictionary
	if not cached.is_empty() and (cached["from"] as Vector3i) == (s["cell"] as Vector3i):
		eta = float(cached["eta"])
	return state.round_number - int(s["round"]) > ceili(eta) + FleeSystem.STALL_LIMIT


#Aware, unseen, closing enemies with a known cell, as {enemy, known_cell, path, eta, hold_since, hold_eta}, nearest
#by path length first. An enemy the party sees loses its hold_since mark.
static func threats(merc: Battler, state: BattleState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null or state.battlefield == null or merc == null:
		return out
	for e: Battler in state.get_enemies(merc):
		if not is_aware(e, state):
			continue
		if party_sees(e, state):
			state.hold_since.erase(e)
			continue
		var known: Vector3i = known_cell(e, state)
		if known == NO_CELL or not closing(e, state):
			continue
		var p: Dictionary = path(e, state)
		if not state.hold_since.has(e):
			state.hold_since[e] = {"round": state.round_number, "eta": float(p.get("eta", 0.0))}
		var mark: Dictionary = state.hold_since[e]
		out.append({"enemy": e, "known_cell": known, "path": p.get("path", [] as Array[Vector3i]),
			"eta": float(p.get("eta", 0.0)), "hold_since": int(mark["round"]), "hold_eta": float(mark["eta"])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _path_len(a) < _path_len(b))
	return out


#Predicted path from the known cell to the party merc nearest it, as {round, from, anchor, path, eta}; {} without a
#known cell. Kept until the known cell changes or the anchor merc moves ANCHOR_SLACK paces.
static func path(enemy: Battler, state: BattleState) -> Dictionary:
	var known: Vector3i = known_cell(enemy, state)
	if known == NO_CELL or state.battlefield == null:
		return {}
	var anchor: Battler = null
	var best: int = 1 << 30
	for a: Battler in state.get_enemies(enemy):
		var d: int = _dist(known, state.pos3(a))
		if d < best:
			best = d
			anchor = a
	if anchor == null:
		return {}
	var anchor_cell: Vector3i = state.pos3(anchor)
	var cached: Dictionary = state.threat_paths.get(enemy, {}) as Dictionary
	if not cached.is_empty() and (cached["from"] as Vector3i) == known \
			and _dist(cached["anchor"] as Vector3i, anchor_cell) < ANCHOR_SLACK:
		return cached
	var fp: int = MoverRouting.footprint
	var bp: int = MoverRouting.burrow_pace
	MoverRouting.footprint = enemy.footprint_paces()
	MoverRouting.burrow_pace = MoverRouting.burrow_pace_for(enemy, false)
	var route: Array[Vector3i] = Pathfinder.find_path(known, anchor_cell, state.battlefield, {}, 1.0,
		enemy.is_flying(), true, int(enemy.stats.get("size", 1)), 0)
	MoverRouting.footprint = fp
	MoverRouting.burrow_pace = bp
	var length: int = route.size() - 1 if not route.is_empty() else _dist(known, anchor_cell)
	var entry: Dictionary = {"round": state.round_number, "from": known, "anchor": anchor_cell, "path": route,
		"eta": float(length) / float(maxi(1, paces_per_round(enemy)))}
	state.threat_paths[enemy] = entry
	return entry


#Paces the mover covers in one turn of Moves bought from its full AP.
static func paces_per_round(m: Battler) -> int:
	return PaceBudget.pace_per_move(m) * maxi(1, HoldbackScore.actions_per_turn(m, AutoBattle.MOVE_BASE_AP))


static func _path_len(t: Dictionary) -> int:
	var p: Array = t["path"]
	return p.size() if not p.is_empty() else 1 << 30


static func _nearest_dist(cell: Vector3i, party: Array[Battler], state: BattleState) -> int:
	var best: int = 1 << 30
	for a: Battler in party:
		best = mini(best, _dist(cell, state.pos3(a)))
	return best


static func _dist(a: Vector3i, b: Vector3i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) + absi(a.z - b.z) * FLOOR_PACES
