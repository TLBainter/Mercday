class_name TargetSpec

#Target picking for effect rows from an ActionTokens.parse_target spec, measured in paces.
#Range and reach use the Chebyshev distance of BattleState.distance_to; a sphere holds every creature with a body
#cell point whose largest per-axis gap (x, y, elevation) from the centre is within diameter/2 paces.

const AIM_KEEP: int = 3


#Paces the row reaches: reach when it names one, a Pace ring, else range; -1 when nothing limits it.
#A point row centered on the actor with no range reaches as far as its shape.
static func limit_of(actor: Battler, spec: Dictionary) -> int:
	var reach: String = String(spec.get("reach", ""))
	if reach == "weapon":
		return WeaponArmorPerkLibrary.get_effective_melee_range(actor)
	if reach != "":
		return reach.to_int()
	var pace_ring: int = int(spec.get("range_pace", 0))
	if pace_ring > 0:
		return pace_ring * int(actor.stats.get("pace", 0))
	var range_i: int = int(spec.get("range", -1))
	if range_i < 0 and String(spec.get("pick", "")) == "point" and String(spec.get("area_from", "")) == "self":
		var shape: Dictionary = AreaShape.active(actor, spec)
		if not shape.is_empty():
			return ceili(AreaShape.reach_of(shape))
	return range_i


#Attack kind for state modifiers: melee for reach rows, ranged for range, Pace ring and point rows.
static func attack_kind(spec: Dictionary) -> String:
	if String(spec.get("reach", "")) != "":
		return "melee"
	if int(spec.get("range", -1)) >= 0 or int(spec.get("range_pace", 0)) > 0 or String(spec.get("pick", "")) == "point":
		return "ranged"
	return "melee"


#True when the creature is inside the row's limit and outside its minimum range and, for a seen row, in sight.
#A held row names only creatures the actor is grappling.
static func can_target(actor: Battler, target: Battler, spec: Dictionary, state: BattleState) -> bool:
	if target == null or target.is_dead:
		return false
	if not ShapeshiftSystem.recognizes(actor, target):
		return false
	if bool(spec.get("held", false)) and ConstStates.get_source(target, ConstStates.GRAPPLED) != actor:
		return false
	var limit: int = limit_of(actor, spec)
	var dist: int = state.distance_to(actor, target)
	if limit >= 0 and dist > limit:
		return false
	if target != actor and dist < int(spec.get("min_range", 0)):
		return false
	if bool(spec.get("seen", false)) and target != actor:
		return bool(LineOfSight.check(state, actor, target)["visible"])
	return true


#Creatures the pick may name, nearest first: enemies, allies or both sides.
static func creature_pool(actor: Battler, spec: Dictionary, state: BattleState) -> Array[Battler]:
	var raw: Array[Battler] = []
	var pick: String = String(spec.get("pick", ""))
	if pick == "enemy" or pick == "creature":
		var blocked: Array[Battler] = StateEffects.blocked_targets(actor)
		for e: Battler in state.get_enemies(actor):
			if not blocked.has(e):
				raw.append(e)
	if pick == "ally" or pick == "creature":
		raw.append_array(state.get_allies(actor))
	var out: Array[Battler] = []
	for c: Battler in raw:
		if can_target(actor, c, spec, state):
			out.append(c)
	out.sort_custom(func(a: Battler, b: Battler) -> bool: return state.distance_to(actor, a) < state.distance_to(actor, b))
	return out


#The point a body occupies for area tests: its cell and its altitude above the floor surface.
static func body_point(state: BattleState, b: Battler) -> Vector3:
	var p: Vector2i = state.get_position(b)
	var elev: float = 0.0
	if state.battlefield != null:
		elev = state.battlefield.cell_base_elevation(p, state.get_floor(b)) + float(state.body_height(b))
	return Vector3(p.x, p.y, elev)


#The shape the row uses now: the actor's band entry, else the plain "area" entry.
static func shape_of(actor: Battler, spec: Dictionary) -> Dictionary:
	var shape: Dictionary = AreaShape.active(actor, spec)
	return shape if not shape.is_empty() else spec.get("area", {})


#Every living creature inside the area that its origin reaches; allies count only when the row hits allies.
#A sphere holds the actor except when it centers on it; a cone or block never holds the actor.
#A sphere from the actor's own body measures from the actor's body cell nearest each creature.
#aim carries "cells" for a cone, "rect" and "cell" for a block, and "keep", a creature the area always holds, cover or not.
static func area_members(actor: Battler, spec: Dictionary, state: BattleState, center: Vector3,
		aim: Dictionary = {}) -> Array[Battler]:
	var shape: Dictionary = shape_of(actor, spec)
	var kind: String = String(shape.get("shape", "sphere"))
	var allies_hit: bool = bool(spec.get("allies_hit", true))
	var from_self: bool = String(spec.get("area_from", "")) == "self"
	var pool: Array[Battler] = []
	pool.append_array(state.get_enemies(actor))
	if allies_hit:
		pool.append_array(state.get_allies(actor))
		if kind == "sphere" and not from_self and not actor.is_dead:
			pool.append(actor)
	if kind != "sphere":
		pool.erase(actor)
	var out: Array[Battler] = []
	var keep: Battler = aim.get("keep") as Battler
	match kind:
		"cone":
			var cells: Array[Dictionary] = []
			cells.assign(aim.get("cells", []))
			for b: Battler in pool:
				if b == keep or AreaShape.in_cone(state, b, cells):
					out.append(b)
		"rect", "square", "cube":
			var rect: Rect2i = aim.get("rect", Rect2i(Vector2i(roundi(center.x), roundi(center.y)), Vector2i.ONE))
			var z0: float = center.z
			if aim.has("cell") and state.battlefield != null:
				var c: Vector3i = aim["cell"]
				z0 = state.battlefield.cell_base_elevation(Vector2i(c.x, c.y), c.z)
			for b: Battler in pool:
				if b == keep or AreaShape.in_box(state, b, rect, z0, AreaShape.block_height(shape)):
					out.append(b)
		_:
			var radius: float = float(shape.get("diameter", 0.0)) / 2.0
			var wide_self: bool = from_self and actor.footprint_paces() > 1
			var froms: Array[Vector3] = [center]
			if wide_self:
				froms = _body_points(state, actor)
			for b: Battler in pool:
				if b == keep or _sphere_gap(state, b, froms) <= radius + 0.001:
					out.append(b)
	var cell: Vector3i = aim.get("cell", Vector3i(roundi(center.x), roundi(center.y), state.get_floor(actor)))
	var origin: Dictionary = AreaCover.origin_of(actor, shape, spec, cell)
	var reached: Array[Battler] = AreaCover.filter(state, actor, out, origin, bool(spec.get("area_through", false)), false)
	if keep != null and out.has(keep) and not reached.has(keep):
		reached.push_front(keep)
	return reached


#Least largest per-axis gap in paces between a body cell point of b and any of the points froms.
static func _sphere_gap(state: BattleState, b: Battler, froms: Array[Vector3]) -> float:
	var best: float = INF
	for p: Vector3 in _body_points(state, b):
		for from: Vector3 in froms:
			best = minf(best, maxf(maxf(absf(p.x - from.x), absf(p.y - from.y)), absf(p.z - from.z)))
	return best


static func _body_points(state: BattleState, b: Battler) -> Array[Vector3]:
	var anchor: Vector2i = state.get_position(b)
	var out: Array[Vector3] = []
	for o: Vector2i in BattleFootprint.offsets(b.footprint_paces()):
		out.append(BattleFootprint.cell_point(state, b, anchor + o))
	return out


#Enemies in the area less the allies it would catch. The actor counts as one ally while its HP is over twice the
#most one hit can take from it (DefenseSystem.pain_cap), as two while over that cap, and spoils the area (0) below.
static func area_score(actor: Battler, members: Array[Battler], state: BattleState) -> int:
	var score: int = 0
	for b: Battler in members:
		if b == actor:
			var cap: int = DefenseSystem.pain_cap(actor, actor)
			if cap <= 0 or actor.current_hp <= cap:
				return 0
			score -= 1 if actor.current_hp > 2 * cap else 2
		else:
			score += 1 if state.are_opponents(actor, b) else -1
	return score


#The enemy in range (and sight for a seen row) whose sphere, centered on its body cell nearest the actor, scores
#best; {} when none scores above 0. "cell" is that body cell and "center" the sphere's center.
static func best_point(actor: Battler, spec: Dictionary, state: BattleState) -> Dictionary:
	var limit: int = limit_of(actor, spec)
	var seen: bool = bool(spec.get("seen", false))
	var best: Dictionary = {}
	for e: Battler in state.get_enemies(actor):
		var near: Vector2i = BattleFootprint.nearest_cell(state, e, state.get_position(actor))
		var cell := Vector3i(near.x, near.y, state.get_floor(e))
		if limit >= 0 and state.distance_from(cell, 0, actor) > limit:
			continue
		if seen and not bool(LineOfSight.check_cell(state, actor, cell, 1)["visible"]):
			continue
		var center: Vector3 = BattleFootprint.cell_point(state, e, near)
		var members: Array[Battler] = area_members(actor, spec, state, center, {"cell": cell})
		var score: int = area_score(actor, members, state)
		if score > 0 and (best.is_empty() or score > int(best["score"])):
			best = {"cell": cell, "center": center, "members": members, "score": score}
	return best


#The best aim of the row's active shape: {"score", "members", "cell", "aim", "aims"}, {} when none scores above 0.
#A cone is tried toward each enemy in reach on both sides; a block is tried at every placement over an enemy body cell
#within the row's limit. On a reach row that cell is in reach and the block lies within reach plus its depth. Ties go to the aim whose centre is nearest the actor; "aims" holds the best three distinct aims.
#preferred, when given, is kept in every aim and is the picked-only fallback when no block scores.
#A preferred creature the row cannot target yields the best aim over every enemy instead.
static func best_aim(actor: Battler, spec: Dictionary, state: BattleState, preferred: Battler = null) -> Dictionary:
	var shape: Dictionary = shape_of(actor, spec)
	var kind: String = String(shape.get("shape", ""))
	if kind == "" or kind == "sphere":
		if String(spec.get("area_from", "")) == "self":
			var own: Array[Battler] = area_members(actor, spec, state, body_point(state, actor))
			var own_score: int = area_score(actor, own, state)
			return {} if own_score <= 0 else {"score": own_score, "members": own, "aim": {}, "aims": [],
				"cell": Vector3i(state.get_position(actor).x, state.get_position(actor).y, state.get_floor(actor))}
		var best: Dictionary = best_point(actor, spec, state)
		if not best.is_empty():
			best["aim"] = {"cell": best["cell"]}
			best["aims"] = [best["aim"]]
		return best
	var me: Vector2i = state.get_position(actor)
	var floor_i: int = state.get_floor(actor)
	var keep_aim: Dictionary = {} if preferred == null else {"keep": preferred}
	var found: Array[Dictionary] = []
	if kind == "cone":
		var length: int = int(shape.get("length", 0))
		for e: Battler in state.get_enemies(actor):
			if state.distance_to(actor, e) > length:
				continue
			var pair: Array[Vector2i] = BattleFootprint.nearest_pair(state, actor, e)
			var apex: Vector3 = BattleFootprint.cell_point(state, actor, pair[0])
			var to: Vector2i = pair[1] - pair[0]
			for side: int in [1, -1]:
				var aim: Dictionary = keep_aim.duplicate()
				var cells: Array[Dictionary] = AreaShape.cone_cells(apex, Vector3(to.x, to.y, 0), length, side)
				if state.get_height(actor) >= 1:
					_tilt_cone(cells, apex.z, BattleFootprint.cell_point(state, e, pair[1]).z, maxi(absi(to.x), absi(to.y)))
				aim["cells"] = cells
				aim["dir"] = to
				aim["side"] = side
				_add_aim(found, actor, spec, state, apex, aim, Vector2(pair[0] - me) + Vector2(to) / 2.0)
	else:
		var limit: int = limit_of(actor, spec)
		var whole_reach: bool = String(spec.get("reach", "")) != ""
		var avoid: Array[Vector2i] = BattleFootprint.cells(state, actor)
		var picks: Array[Battler] = []
		picks.assign(state.get_enemies(actor) if preferred == null else [preferred])
		for e: Battler in picks:
			if state.get_floor(e) != floor_i:
				continue
			var holds: Array[Vector2i] = BattleFootprint.cells(state, e)
			if preferred != null:
				holds = [BattleFootprint.nearest_cell(state, e, me)] as Array[Vector2i]
			for c: Vector2i in holds:
				if whole_reach and limit >= 0 and _rect_far(Rect2i(c, Vector2i.ONE), avoid) > limit:
					continue
				for rect: Rect2i in AreaShape.placements(shape, c, avoid):
					var gap: int = _rect_far(rect, avoid) - _rect_depth(rect) if whole_reach else _rect_gap(rect, me)
					if limit >= 0 and gap > limit:
						continue
					var aim: Dictionary = keep_aim.duplicate()
					aim["rect"] = rect
					aim["cell"] = Vector3i(c.x, c.y, floor_i)
					var mid: Vector2 = Vector2(rect.position) + Vector2(rect.size - Vector2i.ONE) / 2.0
					_add_aim(found, actor, spec, state, Vector3(c.x, c.y, 0.0), aim, mid - Vector2(me))
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if not is_equal_approx(float(a["near"]), float(b["near"])):
			return float(a["near"]) < float(b["near"])
		return int(a["order"]) < int(b["order"]))
	if found.is_empty() or int(found[0]["score"]) <= 0:
		if preferred == null:
			return {}
		if state.are_opponents(actor, preferred) and can_target(actor, preferred, spec, state):
			if kind == "cone":
				return {}
			var p: Vector2i = state.get_position(preferred)
			return {"score": 1, "members": [preferred] as Array[Battler], "aims": [],
				"cell": Vector3i(p.x, p.y, state.get_floor(preferred)), "aim": {"keep": preferred}}
		return best_aim(actor, spec, state)
	var out: Dictionary = found[0].duplicate()
	var aims: Array = []
	var seen_keys: Dictionary = {}
	for entry: Dictionary in found:
		if aims.size() >= AIM_KEEP:
			break
		var a: Dictionary = entry["aim"]
		var key: String = "%s|%s|%s" % [str(a.get("rect", "")), str(a.get("dir", "")), str(a.get("side", ""))]
		if not seen_keys.has(key):
			seen_keys[key] = true
			aims.append(a)
	out["aims"] = aims
	return out


#A cone from a flyer slopes its axis from the apex to the aim feet level reached at ring `run`; each ring stays d high.
static func _tilt_cone(cells: Array[Dictionary], apex_z: float, aim_z: float, run: int) -> void:
	var slope: float = (aim_z - apex_z) / float(maxi(run, 1))
	for entry: Dictionary in cells:
		var d: int = int(entry["ring"])
		var mid: float = apex_z + slope * float(d)
		entry["z_lo"] = mid - float(d) / 2.0
		entry["z_hi"] = mid + float(d) / 2.0


static func _add_aim(found: Array[Dictionary], actor: Battler, spec: Dictionary, state: BattleState, center: Vector3,
		aim: Dictionary, offset: Vector2) -> void:
	var members: Array[Battler] = area_members(actor, spec, state, center, aim)
	var cell: Vector3i = aim.get("cell", Vector3i(state.get_position(actor).x, state.get_position(actor).y,
		state.get_floor(actor)))
	found.append({"score": area_score(actor, members, state), "members": members, "aim": aim, "cell": cell,
		"near": offset.length(), "order": found.size()})


#Largest Chebyshev distance from a block cell to the nearest of the actor's cells: every block cell lies within it.
static func _rect_far(rect: Rect2i, body: Array[Vector2i]) -> int:
	var far: int = 0
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var near: int = 1 << 30
			for c: Vector2i in body:
				near = mini(near, maxi(absi(x - c.x), absi(y - c.y)))
			far = maxi(far, near)
	return far


#Cells a block reaches past the reach of a body it stands against: its thinner side less one.
static func _rect_depth(rect: Rect2i) -> int:
	return mini(rect.size.x, rect.size.y) - 1


#Chebyshev gap in cells between a block and a cell.
static func _rect_gap(rect: Rect2i, cell: Vector2i) -> int:
	var gx: int = maxi(0, maxi(rect.position.x - cell.x, cell.x - (rect.end.x - 1)))
	var gy: int = maxi(0, maxi(rect.position.y - cell.y, cell.y - (rect.end.y - 1)))
	return maxi(gx, gy)


#What the row would hit now: {"targets", "hits", "point", "aim", "has_area"}; hits is empty when nothing qualifies.
#preferred is tried first among the picked creatures. A point row whose actor is in no band hits the nearest enemy.
static func resolve(actor: Battler, spec: Dictionary, state: BattleState, preferred: Battler = null) -> Dictionary:
	var shape: Dictionary = shape_of(actor, spec)
	var out: Dictionary = {"targets": [] as Array[Battler], "hits": [] as Array[Battler], "point": null, "aim": {},
		"has_area": not shape.is_empty()}
	var targets: Array[Battler] = out["targets"]
	var pick: String = String(spec.get("pick", ""))
	match pick:
		"self":
			targets.append(actor)
		"point":
			if not out["has_area"]:
				var single: Dictionary = spec.duplicate()
				single["pick"] = "enemy"
				var near: Array[Battler] = creature_pool(actor, single, state)
				if not near.is_empty():
					targets.append(near[0])
					(out["hits"] as Array[Battler]).append(near[0])
				return out
			var best: Dictionary = best_aim(actor, spec, state)
			if best.is_empty():
				return out
			out["point"] = best["cell"]
			out["aim"] = best["aim"]
			(out["hits"] as Array[Battler]).assign(best["members"])
			return out
		"enemy", "ally", "creature":
			var pool: Array[Battler] = creature_pool(actor, spec, state)
			if preferred != null and pool.has(preferred):
				pool.erase(preferred)
				pool.push_front(preferred)
			for c: Battler in pool:
				if targets.size() >= int(spec.get("count", 1)):
					break
				targets.append(c)
	if targets.is_empty():
		return out
	if not out["has_area"]:
		(out["hits"] as Array[Battler]).assign(targets)
		return out
	if String(shape.get("shape", "sphere")) != "sphere" and targets[0] != actor:
		var aimed: Dictionary = best_aim(actor, spec, state, targets[0])
		if not aimed.is_empty():
			out["aim"] = aimed["aim"]
			out["point"] = aimed["cell"]
			(out["hits"] as Array[Battler]).assign(aimed["members"])
		return out
	var center: Battler = actor if String(spec.get("area_from", "")) == "self" else targets[0]
	(out["hits"] as Array[Battler]).assign(area_members(actor, spec, state, body_point(state, center)))
	return out
