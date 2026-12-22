class_name HoldbackScore extends RefCounted

#Cell values against an unseen enemy's predicted path: how many shots a cell gets at it while it comes, where to
#screen the shooters and where to hold back, plus the enemy damage helpers the hold-back facets read.

const NO_CELL := Vector3i(-1, -1, -1)
#Cheapest reachable cells a watcher tests besides its own.
const WATCH_CHECKS := 48
#Path cells between a screen and the shooter it covers, toward the enemy.
const SCREEN_GAP := 2
#Every SAMPLE_STEP-th path cell is tested for sight; each visible sample counts that many paces.
const SAMPLE_STEP := 2
#Paces from an ally a hold-back cell may lie.
const HOLD_ALLY_RANGE := 3
#Score per Move worth of paces a cell costs to reach.
const COST_WEIGHT := 0.5
#Hold-back score for an ally standing between the cell and the path.
const ALLY_COVER_BONUS := 1.0
#Rounds of enemy damage SelfDurability counts as fully durable.
const DURABLE_ROUNDS := 3.0
const FLOOR_PACES := 4
const WATCH_WEIGHTS: Dictionary = {"height_bonus": 0.5}


#Paces of the threat's path the merc sees from cell at height h, within its normal band and beyond the enemy's
#reach plus one Move. The count stops early once it cannot reach need paces.
static func sight_run(cell: Vector3i, h: int, merc: Battler, threat: Dictionary, state: BattleState,
		need: float = -1.0) -> int:
	return _run_over(_band_samples(cell, h, merc, threat, state), cell, h, merc, threat, state, need)


#Shots the merc fires while the enemy walks run paces in its sight.
static func shots(run: int, threat: Dictionary, merc: Battler) -> float:
	var enemy: Battler = threat.get("enemy") as Battler
	if enemy == null or merc == null or run <= 0:
		return 0.0
	var per_turn: int = floori(float(merc.max_ap()) / float(maxi(1, _attack_base(merc))))
	return float(run) / float(maxi(1, UnseenThreat.paces_per_round(enemy))) * float(per_turn)


#The intended range of a held ranged weapon, else the melee reach.
static func normal_band(merc: Battler) -> int:
	var w: WeaponData = merc.equipped_weapon
	if w != null and w.is_ranged:
		return int(WeaponArmorPerkLibrary.ranged_ranges(merc, w)["intended"])
	return WeaponArmorPerkLibrary.melee_reach(merc)


#Paces within which the enemy strikes after one Move.
static func danger_ring(enemy: Battler) -> int:
	return WeaponArmorPerkLibrary.melee_reach(enemy) + PaceBudget.pace_per_move(enemy)


#The cell that sees most shots of the nearest threat's path among the merc's own cell and its WATCH_CHECKS cheapest
#reach cells inside one turn of paces with the Attack AP held, as {cell, shots}; cell is NO_CELL without a threat.
static func best_watch(merc: Battler, state: BattleState) -> Dictionary:
	var hit: Variant = _cache_get(merc, state, "watch")
	if hit != null:
		return hit as Dictionary
	var result: Dictionary = _best_watch(merc, state)
	_cache_put(merc, state, "watch", result)
	return result


#The cell a Move Close toward the known cell ends on this turn and the shots it sees, as {cell, shots}.
static func approach_end(merc: Battler, state: BattleState) -> Dictionary:
	var hit: Variant = _cache_get(merc, state, "approach")
	if hit != null:
		return hit as Dictionary
	var result: Dictionary = _approach_end(merc, state)
	_cache_put(merc, state, "approach", result)
	return result


#A reachable cell beside the threat's path SCREEN_GAP cells ahead of the shooter nearest it, narrow spots first, as
#{cell, shots}; the own cell without shooters.
static func best_screen(merc: Battler, state: BattleState) -> Dictionary:
	var hit: Variant = _cache_get(merc, state, "screen")
	if hit != null:
		return hit as Dictionary
	var result: Dictionary = _best_screen(merc, state)
	_cache_put(merc, state, "screen", result)
	return result


#A reachable cell near an ally and off the threat's path, as far along from the known cell as possible, as
#{cell, shots}.
static func best_holdback(merc: Battler, state: BattleState) -> Dictionary:
	var hit: Variant = _cache_get(merc, state, "holdback")
	if hit != null:
		return hit as Dictionary
	var result: Dictionary = _best_holdback(merc, state)
	_cache_put(merc, state, "holdback", result)
	return result


#Expected damage the enemy deals m in one round with its held weapon; the better of Defend and Dodge reduces a hit.
static func dpr(enemy: Battler, m: Battler, _state: BattleState) -> float:
	if enemy == null or m == null:
		return 0.0
	var w: WeaponData = enemy.equipped_weapon
	var per_hit: float = PerkValuation.hit_chance(enemy, m, w) * PerkValuation.raw_damage(enemy, w, 0)
	var reduce: float = maxf(PerkValuation.expected_defense(m),
		CheckSystem.expected_successes(m, PerkValuation.dodge_check_def()))
	return float(swings_per_round(enemy)) * maxf(0.0, per_hit - reduce)


static func rounds_to_fall(enemy: Battler, m: Battler, state: BattleState) -> float:
	return float(maxi(0, m.current_hp)) / maxf(0.1, dpr(enemy, m, state))


#Rounds the merc lasts against the enemy over DURABLE_ROUNDS, clamped to 0..1.
static func durability(enemy: Battler, m: Battler, state: BattleState) -> float:
	return clampf(rounds_to_fall(enemy, m, state) / DURABLE_ROUNDS, 0.0, 1.0)


#Share of one round of enemy damage the merc's defence takes away.
static func avoidance(enemy: Battler, m: Battler, state: BattleState) -> float:
	if enemy == null or m == null:
		return 0.0
	var full: float = float(swings_per_round(enemy)) * PerkValuation.raw_damage(enemy, enemy.equipped_weapon, 0)
	return clampf(1.0 - dpr(enemy, m, state) / maxf(0.1, full), 0.0, 1.0)


static func swings_per_round(enemy: Battler) -> int:
	return maxi(1, actions_per_turn(enemy, _attack_base(enemy)))


#Actions of this base AP cost bought from full AP while each one costs one more than the last.
static func actions_per_turn(m: Battler, base_ap: int) -> int:
	var base: int = 1 if m is Monster and base_ap > 0 else base_ap
	var ap: int = m.max_ap()
	var n: int = 0
	var spent: int = 0
	while spent + base + n <= ap and base + n > 0:
		spent += base + n
		n += 1
	return n


#1 - exp(-wait / tau) with tau = max(1, 1.5 * eta); grows without a cap the longer the predicted arrival is overdue.
static func urgency(wait: float, eta: float) -> float:
	var tau: float = maxf(1.0, 1.5 * eta)
	return 1.0 - exp(-maxf(0.0, wait) / tau)


static func urgency_for(threat: Dictionary, state: BattleState) -> float:
	return urgency(float(state.round_number - int(threat.get("hold_since", state.round_number))),
		float(threat.get("hold_eta", 0.0)))


static func _best_watch(merc: Battler, state: BattleState) -> Dictionary:
	var threat: Dictionary = _first_threat(merc, state)
	if threat.is_empty() or (threat["path"] as Array).is_empty():
		return _none()
	var enemy: Battler = threat["enemy"]
	var route: Array = threat["path"]
	var from: Vector3i = state.pos3(merc)
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	var ppm: float = float(maxi(1, PaceBudget.pace_per_move(merc)))
	var alt: int = state.get_height(merc)
	var ring: int = danger_ring(enemy)
	var per_pace: float = shots(SAMPLE_STEP, threat, merc) / float(SAMPLE_STEP)
	var best: Vector3i = from
	var best_shots: float = shots(sight_run(from, state.body_height(merc), merc, threat, state), threat, merc)
	var best_score: float = best_shots
	var best_rank: int = -1
	var cands: Array[Dictionary] = []
	for c: Vector3i in _open_cells(merc, state, reach, _turn_paces(merc, state), WATCH_CHECKS):
		if _near_path(c, route, ring):
			continue
		var rest: float = -COST_WEIGHT * float(reach[c]) / ppm \
			+ PathTargeter.score_candidate(c, from, merc, state, reach, {}, WATCH_WEIGHTS)
		var samples: Array[Vector3i] = _band_samples(c, alt, merc, threat, state)
		cands.append({"cell": c, "rank": cands.size(), "rest": rest, "samples": samples,
			"top": per_pace * float(samples.size() * SAMPLE_STEP) + rest})
	#Highest possible score first, so cells that cannot beat the best so far skip their sight checks.
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["top"]) != float(b["top"]):
			return float(a["top"]) > float(b["top"])
		return int(a["rank"]) < int(b["rank"]))
	for e: Dictionary in cands:
		if float(e["top"]) < best_score:
			break
		var rest: float = float(e["rest"])
		var need: float = (best_score - rest) / per_pace if per_pace > 0.0 else -1.0
		var c: Vector3i = e["cell"]
		var s: float = shots(_run_over(e["samples"], c, alt, merc, threat, state, need), threat, merc)
		var score: float = s + rest
		if score > best_score or (score == best_score and int(e["rank"]) < best_rank):
			best_score = score
			best = c
			best_shots = s
			best_rank = int(e["rank"])
	return {"cell": best, "shots": best_shots}


#The sampled path cells inside the merc's normal band and beyond the enemy's danger ring, seen from cell at height h.
static func _band_samples(cell: Vector3i, h: int, merc: Battler, threat: Dictionary,
		state: BattleState) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var enemy: Battler = threat.get("enemy") as Battler
	var route: Array = threat.get("path", []) as Array
	if enemy == null or merc == null or route.is_empty() or state.battlefield == null:
		return out
	var band: int = normal_band(merc)
	var inner: int = danger_ring(enemy)
	var t_h: int = state.body_height(enemy)
	for i: int in range(0, route.size(), SAMPLE_STEP):
		var c: Vector3i = route[i]
		var d: int = _sight_dist(state, cell, h, c, t_h)
		if d <= band and d > inner:
			out.append(c)
	return out


static func _run_over(samples: Array[Vector3i], cell: Vector3i, h: int, merc: Battler, threat: Dictionary,
		state: BattleState, need: float) -> int:
	if samples.is_empty():
		return 0
	var enemy: Battler = threat["enemy"]
	var t_h: int = state.body_height(enemy)
	var t_size: int = enemy.unit_size()
	var size: int = merc.unit_size()
	var run: int = 0
	var left: int = samples.size() * SAMPLE_STEP
	for c: Vector3i in samples:
		if need >= 0.0 and float(run + left) < need:
			break
		left -= SAMPLE_STEP
		if bool(LineOfSight.cell_to_cell(state, cell, h, size, c, t_h, t_size).get("visible", false)):
			run += SAMPLE_STEP
	return run


static func _approach_end(merc: Battler, state: BattleState) -> Dictionary:
	var threat: Dictionary = _first_threat(merc, state)
	if threat.is_empty():
		return _none()
	var from: Vector3i = state.pos3(merc)
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	var paces: int = _turn_paces(merc, state)
	var route: Array[Vector3i] = Pathfinder.find_path(from, threat["known_cell"] as Vector3i, state.battlefield,
		state.ally_passable_3d(merc), merc.fall_tolerance(), merc.is_flying(), true, int(merc.stats.get("size", 1)),
		state.get_height(merc))
	var end: Vector3i = from
	for c: Vector3i in route:
		if reach.has(c) and (reach[c] as int) < PathTargeter.JUMP_COST_OFFSET and (reach[c] as int) <= paces:
			end = c
	var h: int = state.body_height(merc) if end == from else state.get_height(merc)
	return {"cell": end, "shots": shots(sight_run(end, h, merc, threat, state), threat, merc)}


static func _best_screen(merc: Battler, state: BattleState) -> Dictionary:
	var from: Vector3i = state.pos3(merc)
	var threat: Dictionary = _first_threat(merc, state)
	if threat.is_empty() or (threat["path"] as Array).is_empty():
		return _none()
	var route: Array = threat["path"]
	var shooter_idx: int = -1
	var shooter_gap: int = 1 << 30
	for ally: Battler in state.get_allies(merc):
		var w: WeaponData = ally.equipped_weapon
		if w == null or not w.is_ranged:
			continue
		var near: Vector2i = _nearest_index(state.pos3(ally), route)
		if near.y < shooter_gap:
			shooter_gap = near.y
			shooter_idx = near.x
	if shooter_idx < 0:
		return {"cell": from, "shots": 0.0}
	var target: int = maxi(0, shooter_idx - SCREEN_GAP)
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	var ppm: float = float(maxi(1, PaceBudget.pace_per_move(merc)))
	var best: Vector3i = from
	var best_score: float = _screen_score(from, route, target, state) if _beside_path(from, route, target) else -INF
	for c: Vector3i in _open_cells(merc, state, reach, _turn_paces(merc, state), -1):
		if not _beside_path(c, route, target):
			continue
		var score: float = _screen_score(c, route, target, state) - float(reach[c]) / ppm
		if score > best_score:
			best_score = score
			best = c
	return {"cell": best, "shots": 0.0}


static func _best_holdback(merc: Battler, state: BattleState) -> Dictionary:
	var from: Vector3i = state.pos3(merc)
	var threat: Dictionary = _first_threat(merc, state)
	if threat.is_empty() or (threat["path"] as Array).is_empty():
		return _none()
	var route: Array = threat["path"]
	var on_path: Dictionary = {}
	for c: Vector3i in route:
		on_path[c] = true
	var allies: Array[Battler] = state.get_allies(merc)
	var reach: Dictionary = ReachCache.reachable_for(merc, state)
	var ppm: float = float(maxi(1, PaceBudget.pace_per_move(merc)))
	var best: Vector3i = from
	var best_score: float = _holdback_score(from, route, allies, state)
	for c: Vector3i in _open_cells(merc, state, reach, _turn_paces(merc, state), -1):
		if on_path.has(c) or not _near_ally(c, allies, state):
			continue
		var score: float = _holdback_score(c, route, allies, state) - float(reach[c]) / ppm
		if score > best_score:
			best_score = score
			best = c
	return {"cell": best, "shots": 0.0}


#Cheaper cells first: walk-reachable within paces, free, standable and not an ally's move goal; limit < 0 keeps all.
static func _open_cells(merc: Battler, state: BattleState, reach: Dictionary, paces: int, limit: int) -> Array[Vector3i]:
	var field: BattlefieldArea = state.battlefield
	var from: Vector3i = state.pos3(merc)
	var flying: bool = merc.is_flying()
	var merc_size: int = int(merc.stats.get("size", 1))
	var foot: int = merc.footprint_paces()
	var held: Dictionary = {}
	for ally: Battler in state.get_allies(merc):
		if state.move_goals.has(ally):
			held[state.move_goals[ally]] = true
	var cells: Array[Vector3i] = []
	for key: Variant in reach.keys():
		var c: Vector3i = key as Vector3i
		var cost: int = reach[c] as int
		if c == from or cost >= PathTargeter.JUMP_COST_OFFSET or cost > paces or held.has(c):
			continue
		cells.append(c)
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var ca: int = reach[a] as int
		var cb: int = reach[b] as int
		if ca != cb:
			return ca < cb
		return a.x < b.x if a.x != b.x else (a.y < b.y if a.y != b.y else a.z < b.z))
	var out: Array[Vector3i] = []
	for c: Vector3i in cells:
		if limit >= 0 and out.size() >= limit:
			break
		if state.is_position_occupied(Vector2i(c.x, c.y), merc, c.z):
			continue
		if not PathTargeter._goal_standable(c, field, flying, merc_size, foot):
			continue
		out.append(c)
	return out


static func _turn_paces(merc: Battler, state: BattleState) -> int:
	return int(PaceBudget.turn_paces(merc, state, _attack_base(merc))["paces"])


static func _attack_base(m: Battler) -> int:
	return 1 if m is Monster else AutoBattle.ATTACK_BASE_AP


static func _first_threat(merc: Battler, state: BattleState) -> Dictionary:
	var list: Array[Dictionary] = UnseenThreat.threats(merc, state)
	return {} if list.is_empty() else list[0]


static func _none() -> Dictionary:
	return {"cell": NO_CELL, "shots": 0.0}


static func _near_path(c: Vector3i, route: Array, ring: int) -> bool:
	for p: Vector3i in route:
		if _flat_dist(c, p) <= ring:
			return true
	return false


#Index of the path cell nearest c and its distance, as Vector2i(index, distance).
static func _nearest_index(c: Vector3i, route: Array) -> Vector2i:
	var best := Vector2i(-1, 1 << 30)
	for i: int in range(route.size()):
		var d: int = _flat_dist(c, route[i] as Vector3i)
		if d < best.y:
			best = Vector2i(i, d)
	return best


static func _beside_path(c: Vector3i, route: Array, target: int) -> bool:
	for i: int in range(mini(target + 1, route.size())):
		if _flat_dist(c, route[i] as Vector3i) == 1:
			return true
	return false


#Minus the path cells between the cell and the target index, plus one per blocked neighbour.
static func _screen_score(c: Vector3i, route: Array, target: int, state: BattleState) -> float:
	var gap: int = 1 << 30
	for i: int in range(mini(target + 1, route.size())):
		gap = mini(gap, absi(target - i) + _flat_dist(c, route[i] as Vector3i) - 1)
	return -float(gap) + float(_blocked_neighbours(c, state))


static func _blocked_neighbours(c: Vector3i, state: BattleState) -> int:
	var field: BattlefieldArea = state.battlefield
	var n: int = 0
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nb := Vector3i(c.x + dx, c.y + dy, c.z)
			if not field.in_bounds_xy(nb.x, nb.y) or not PathHelper.is_standable(nb, field, 1):
				n += 1
	return n


#How far along the path from the known cell the cell lies, plus a bonus for an ally nearer the path within reach.
static func _holdback_score(c: Vector3i, route: Array, allies: Array[Battler], state: BattleState) -> float:
	var near: Vector2i = _nearest_index(c, route)
	var score: float = float(near.x + near.y)
	for ally: Battler in allies:
		var ap: Vector3i = state.pos3(ally)
		if _flat_dist(ap, c) <= HOLD_ALLY_RANGE and _nearest_index(ap, route).y < near.y:
			score += ALLY_COVER_BONUS
			break
	return score


static func _near_ally(c: Vector3i, allies: Array[Battler], state: BattleState) -> bool:
	for ally: Battler in allies:
		if _flat_dist(state.pos3(ally), c) <= HOLD_ALLY_RANGE:
			return true
	return false


static func _flat_dist(a: Vector3i, b: Vector3i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y)) + absi(a.z - b.z) * FLOOR_PACES


#Sight distance from a stance at cell with height h to a body at c with height t_h.
static func _sight_dist(state: BattleState, cell: Vector3i, h: int, c: Vector3i, t_h: int) -> int:
	var field: BattlefieldArea = state.battlefield
	var ea: float = field.cell_base_elevation(Vector2i(cell.x, cell.y), cell.z) + float(h)
	var eb: float = field.cell_base_elevation(Vector2i(c.x, c.y), c.z) + float(t_h)
	return maxi(maxi(absi(cell.x - c.x), absi(cell.y - c.y)), int(round(absf(ea - eb))))


#A result kept for the merc while the round and its cell stay the same.
static func _cache_get(merc: Battler, state: BattleState, kind: String) -> Variant:
	var slot: Dictionary = state.watch_cache.get(merc, {}) as Dictionary
	if slot.is_empty() or int(slot["round"]) != state.round_number or (slot["pos"] as Vector3i) != state.pos3(merc):
		return null
	return (slot["result"] as Dictionary).get(kind)


static func _cache_put(merc: Battler, state: BattleState, kind: String, result: Dictionary) -> void:
	var slot: Dictionary = state.watch_cache.get(merc, {}) as Dictionary
	if slot.is_empty() or int(slot["round"]) != state.round_number or (slot["pos"] as Vector3i) != state.pos3(merc):
		slot = {"round": state.round_number, "pos": state.pos3(merc), "result": {}}
		state.watch_cache[merc] = slot
	(slot["result"] as Dictionary)[kind] = result
