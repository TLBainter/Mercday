class_name ClimbAction extends ActionData

#A cavern walker whose flood holds this many cells or fewer is stranded and climbs down off its spot.
const STRANDED_REACH := 2
#Cells a cavern climb top must open onto, itself included, so a short dead-end ledge never counts as a landing.
const LANDING_ONWARD := 8

#Last climb picked by can_execute; to_decision_dict reads it back so the search runs once.
var _climb_found: Dictionary = {}


func can_execute(merc: Battler, ctx: Dictionary) -> bool:
	if not super.can_execute(merc, ctx):
		return false
	var state: BattleState = ctx.get("state")
	if state == null:
		return false
	var pace_c := ClimbExecutor.climb_pace_cost(merc)
	if ConstStates.has_state(merc, ConstStates.CLIMBING):
		if _is_climb_complete(merc, state):
			return false
		return ClimbExecutor.can_fund_climb(merc, state, action_name, pace_c)
	#Starting a climb needs a size that can grab and a steep tile nearby; in a cavern, a one-cell body as well.
	if int(merc.stats.get("size", 0)) <= 0:
		return false
	if merc.footprint_paces() > 1 and state.battlefield != null and state.battlefield.is_cavern:
		return false
	_climb_found = find_target(merc, state)
	if _climb_found.is_empty():
		return false
	var grab := int(merc.stats.get("size", 0))
	return ClimbExecutor.can_fund_climb(merc, state, action_name, grab * pace_c)


func to_decision_dict(merc: Battler, ctx: Dictionary) -> Dictionary:
	var result := super.to_decision_dict(merc, ctx)
	if ConstStates.has_state(merc, ConstStates.CLIMBING):
		result["climb_continuing"] = true
	else:
		result["climb_target_pos"] = _climb_found.get("pos", Vector2i(-1, -1)) as Vector2i
		var link: Dictionary = _climb_found.get("link", {}) as Dictionary
		if not link.is_empty():
			result["climb_link"] = link
		result["climb_down"] = bool(_climb_found.get("down", false))
	return result


#The climb this merc would start now: {} for none, else {pos, link, down}; link is empty for terrain.
static func find_target(merc: Battler, state: BattleState) -> Dictionary:
	if state == null or state.battlefield == null:
		return {}
	var field: BattlefieldArea = state.battlefield
	var merc_pos := state.get_position(merc)
	if merc_pos == Vector2i(-1, -1):
		return {}
	var cell := Vector3i(merc_pos.x, merc_pos.y, state.get_floor(merc))
	var routed: Dictionary = _route_target(merc, state, field, cell)
	if not routed.is_empty():
		return routed
	if field.is_cavern:
		var descent := cavern_descent(merc, state, cell)
		if not descent.is_empty():
			return descent
	if field.climb_links.has(cell):
		var up := _link_up(merc, state, field, cell)
		if not up.is_empty():
			var top: Vector3i = up["top"] as Vector3i
			return {"pos": Vector2i(top.x, top.y), "link": up, "down": false}
	if field.drop_links.has(cell):
		var down := _link_down(merc, state, field, cell)
		if not down.is_empty():
			var to: Vector3i = down["to"] as Vector3i
			return {"pos": Vector2i(to.x, to.y), "link": down, "down": true}
	var pick := find_climb_target(merc, state)
	if pick == Vector2i(-1, -1):
		return {}
	return {"pos": pick, "link": {}, "down": false}


#The climb a route stopped this walker at the foot of: {} when none stands, the link is gone or the
#landing is taken. It outranks the nearest-enemy tests because the route already weighed the trip.
static func _route_target(merc: Battler, state: BattleState, field: BattlefieldArea,
		cell: Vector3i) -> Dictionary:
	var row: Dictionary = state.climb_route(merc)
	if row.is_empty():
		return {}
	if state.is_sunk(merc) or merc.is_flying():
		return {}
	var link: Dictionary = row["link"] as Dictionary
	if link.is_empty():
		return {}
	var merc_size := merc.unit_size()
	if not vault_ok(link, field, merc_size):
		return {}
	var down: bool = bool(row["down"])
	var end: Vector3i = (link["to"] if down else link["top"]) as Vector3i
	if down:
		if PathCost.drop_link(cell, end, field).is_empty():
			return {}
	elif PathCost.climb_link(cell, end, field).is_empty():
		return {}
	if state.is_position_occupied(Vector2i(end.x, end.y), merc, end.z):
		return {}
	return {"pos": Vector2i(end.x, end.y), "link": link, "down": down}


#Nearest enemy by 2D Chebyshev distance from pos: {"merc", "dist"}; dist is huge when none is left.
static func _nearest_enemy(merc: Battler, state: BattleState, pos: Vector2i) -> Dictionary:
	var best: Battler = null
	var best_d: int = 1 << 30
	for enemy: Battler in state.get_enemies(merc):
		var epos := state.get_position(enemy)
		if epos == Vector2i(-1, -1):
			continue
		var d := maxi(abs(pos.x - epos.x), abs(pos.y - epos.y))
		if d < best_d:
			best_d = d
			best = enemy
	return {"merc": best, "dist": best_d}


#The climb down off a cavern dead spot: when the walker's flood holds STRANDED_REACH cells or fewer, the
#neighbour cell nearest the nearest enemy that sits lower (any open cell, off a rock top) and can be walked off.
#{} when the walker is not stranded or no such cell stands.
static func cavern_descent(merc: Battler, state: BattleState, cell: Vector3i) -> Dictionary:
	var field: BattlefieldArea = state.battlefield
	if merc.is_flying() or state.is_sunk(merc):
		return {}
	if ReachCache.reachable_for(merc, state).size() > STRANDED_REACH:
		return {}
	var here := Vector2i(cell.x, cell.y)
	var on_rock: bool = field.rock_cells.has(here)
	var here_h := field.surface_height(here)
	var foe_pos := Vector2i(-1, -1)
	var near := _nearest_enemy(merc, state, here)
	if near["merc"] != null:
		foe_pos = state.get_position(near["merc"] as Battler)
	var best := Vector2i(-1, -1)
	var best_d: int = 1 << 30
	for d: Vector2i in PathCost.DIRS8:
		var nb := here + d
		if not on_rock and field.surface_height(nb) >= here_h - 0.5:
			continue
		if not cavern_landing_ok(merc, state, Vector3i(nb.x, nb.y, cell.z), here):
			continue
		var dist: int = 0 if foe_pos == Vector2i(-1, -1) else maxi(absi(nb.x - foe_pos.x), absi(nb.y - foe_pos.y))
		if dist < best_d:
			best_d = dist
			best = nb
	if best == Vector2i(-1, -1):
		return {}
	return {"pos": best, "link": {}, "down": true}


#True when a cavern climb may end on top: open dry ground the climber can stand on and walk on from, without
#stepping back onto origin, to LANDING_ONWARD cells, so the climb never leaves it on a rock top or in a pocket.
static func cavern_landing_ok(merc: Battler, state: BattleState, top: Vector3i, origin: Vector2i) -> bool:
	var field: BattlefieldArea = state.battlefield
	var top2 := Vector2i(top.x, top.y)
	if not field.in_bounds_xy(top.x, top.y) or field.rock_cells.has(top2) or field.is_water(top2):
		return false
	var merc_size := merc.unit_size()
	if not PathHelper.is_standable(top, field, merc_size):
		return false
	if state.is_position_occupied(top2, merc, top.z):
		return false
	var passable := state.ally_passable_3d(merc)
	var tol := merc.fall_tolerance()
	var seen: Dictionary = {top: true}
	var queue: Array[Vector3i] = [top]
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector3i = queue[qi]
		qi += 1
		for nb: Vector3i in PathCost.neighbors(curr, field):
			if seen.has(nb) or Vector2i(nb.x, nb.y) == origin:
				continue
			if PathCost.cell_pace_cost(curr, nb, field, passable, tol, false, true, merc_size, 0) < 0:
				continue
			seen[nb] = true
			if seen.size() >= LANDING_ONWARD:
				return true
			queue.append(nb)
	return false


#True when the link's vault cell is absent or low enough for this climber to cross.
static func vault_ok(link: Dictionary, field: BattlefieldArea, merc_size: int) -> bool:
	var vault: Vector3i = link["vault"] as Vector3i
	if vault.x < 0:
		return true
	var obs: Dictionary = field.get_obs(Vector2i(vault.x, vault.y), vault.z)
	return obs.is_empty() or PathCost.can_vault(obs, merc_size)


#The climb link out of cell this merc wants to take up, fewest paces first; {} for none.
static func _link_up(merc: Battler, state: BattleState, field: BattlefieldArea,
		cell: Vector3i) -> Dictionary:
	if state.is_sunk(merc) or merc.is_flying():
		return {}
	var links: Array = field.climb_links_at(cell)
	if links.is_empty():
		return {}
	var cell2 := Vector2i(cell.x, cell.y)
	var near := _nearest_enemy(merc, state, cell2)
	var foe: Battler = near["merc"] as Battler
	var foe_floor: int = state.get_floor(foe) if foe != null else cell.z
	var foe_high: bool = foe != null and foe_floor > cell.z
	var foe_roof: bool = foe != null and field.is_roof_footing(state.get_position(foe), foe_floor)
	#The one roof link the post score picked for this unit this turn; (-1,-1,-1) when it wants none.
	var post_top: Vector3i = RoofPostScore.post_top(merc, state)
	var merc_size := merc.unit_size()
	var best: Dictionary = {}
	for link: Dictionary in links:
		var kind: String = String(link["kind"])
		var top: Vector3i = link["top"] as Vector3i
		var wanted: bool = false
		if foe_high:
			wanted = (kind == "roof" and foe_roof) or (kind != "roof" and foe_floor == top.z)
		if not wanted and kind == "roof" and top == post_top:
			wanted = true
		if not wanted:
			continue
		if not vault_ok(link, field, merc_size):
			continue
		if state.is_position_occupied(Vector2i(top.x, top.y), merc, top.z):
			continue
		if best.is_empty() or int(link["paces"]) < int(best["paces"]):
			best = link
	return best


#The drop link out of cell this merc would rather climb down than fall, fewest paces first; {} for none.
static func _link_down(merc: Battler, state: BattleState, field: BattlefieldArea,
		cell: Vector3i) -> Dictionary:
	if cell.z < 1 or merc.is_flying():
		return {}
	var links: Array = field.drop_links.get(cell, []) as Array
	if links.is_empty():
		return {}
	var near := _nearest_enemy(merc, state, Vector2i(cell.x, cell.y))
	var foe: Battler = near["merc"] as Battler
	if foe == null or state.get_floor(foe) >= cell.z:
		return {}
	if WeaponEvaluator.is_ranged_focused(merc) and bool(LineOfSight.check(state, merc, foe).get("visible", true)):
		return {}
	var merc_size := merc.unit_size()
	var tol := merc.fall_tolerance()
	var best: Dictionary = {}
	for link: Dictionary in links:
		var paces: int = int(link["paces"])
		#A drop the walker accepts and survives cheaply is left to movement.
		if not PathCost.prefers_down_climb(paces, tol, merc.current_hp):
			continue
		if not vault_ok(link, field, merc_size):
			continue
		var to: Vector3i = link["to"] as Vector3i
		if state.is_position_occupied(Vector2i(to.x, to.y), merc, to.z):
			continue
		if best.is_empty() or paces < int(best["paces"]):
			best = link
	return best


static func find_climb_target(merc: Battler, state: BattleState) -> Vector2i:
	if state == null or state.battlefield == null:
		return Vector2i(-1, -1)
	var field: BattlefieldArea = state.battlefield
	var merc_pos := state.get_position(merc)
	if merc_pos == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	var merc_h := field.surface_height(merc_pos)
	#From the bottom of a pool the wall is the whole depth, and only a dry cell ends the climb.
	if state.is_sunk(merc):
		merc_h = field.get_terrain_height(merc_pos)
		for wd: Vector2i in PathCost.DIRS8:
			var wet_nb := merc_pos + wd
			if not field.in_bounds_xy(wet_nb.x, wet_nb.y):
				continue
			if field.is_water(wet_nb) or field.rock_cells.has(wet_nb):
				continue
			if field.clearance(wet_nb) < 1.0:
				continue
			if not PathHelper.is_standable(Vector3i(wet_nb.x, wet_nb.y, 0), field, 1):
				continue
			if state.is_position_occupied(wet_nb, merc, state.get_floor(merc)):
				continue
			if field.get_terrain_height(wet_nb) - merc_h <= 0.5:
				continue
			return wet_nb
		return Vector2i(-1, -1)
	for d: Vector2i in PathCost.DIRS8:
		var nb := merc_pos + d
		if not field.in_bounds_xy(nb.x, nb.y):
			continue
		var nb_h := field.get_terrain_height(nb)
		if nb_h <= merc_h + 0.1 and not field.reserved_corridor_cells.has(nb):
			#A building wall is climbed through its links, never hopped.
			if wall_hop(field, nb):
				nb_h = merc_h + 2.0
		var h_diff := nb_h - merc_h
		if h_diff <= 0.5:
			continue
		if state.is_position_occupied(nb, merc, state.get_floor(merc)):
			continue
		if field.is_cavern and not cavern_landing_ok(merc, state, Vector3i(nb.x, nb.y, state.get_floor(merc)), merc_pos):
			continue
		if not perch_in_play(merc, state, nb, h_diff):
			continue
		return nb
	return Vector2i(-1, -1)


#True when a merc's perch rise paces above its cell keeps the fight going: some enemy flies, shoots or reaches
#that high from the foot, or the merc can shoot an enemy from it. A creature's climb is never held back here.
static func perch_in_play(merc: Battler, state: BattleState, perch: Vector2i, rise: float) -> bool:
	if merc is Monster:
		return true
	var foes: Array[Battler] = []
	for e: Battler in state.get_enemies(merc):
		if e != null and not e.is_dead and not e.off_field and state.get_position(e) != Vector2i(-1, -1):
			foes.append(e)
	if foes.is_empty():
		return true
	for e: Battler in foes:
		if e.is_flying() or CreatureValue.attacks_at_range(e):
			return true
		if int(round(rise)) <= WeaponArmorPerkLibrary.melee_reach(e):
			return true
	if not CreatureValue.attacks_at_range(merc):
		return false
	if MoveBlocks._melee_only(merc) and not MoveBlocks._carries_ammo(merc):
		return false
	var w: WeaponData = merc.equipped_weapon
	var reach: int = w.ranged_extended_range if w != null else 0
	if reach <= 0:
		return true
	for e: Battler in foes:
		var ep := state.get_position(e)
		if maxi(absi(ep.x - perch.x), absi(ep.y - perch.y)) <= reach:
			return true
	return false


#True when the cell holds a free-standing wall a climber may hop: never one of a building footprint.
static func wall_hop(field: BattlefieldArea, cell: Vector2i) -> bool:
	if field.in_footprint(cell):
		return false
	var obs := field.get_obs(cell, 0)
	return not obs.is_empty() and obs.get("cell_type", "") == "wall"


func _is_climb_complete(merc: Battler, state: BattleState) -> bool:
	var cd := state.get_climbing_data(merc)
	return int(cd.get("current_h", 0)) >= int(cd.get("target_h", 0))
