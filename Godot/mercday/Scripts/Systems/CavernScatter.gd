class_name CavernScatter

const CHAMBER_PER_OBJECT := 10
const WIDE_TUNNEL_PER_OBJECT := 6
const NARROW_TUNNEL_PER_OBJECT := 8
const PILE_SPAN := 3
const BOULDER_SPAN := 4
const BOULDER_CLEARANCE := 4.0
const STALACTITE_CLEARANCE := 3.0
const STALACTITE_DROP := 2.0
const STALAGMITE_HEIGHT := 2.0
const ANCHOR_TRIES := 30

const CAVE_NAMES: Array[String] = ["Stalagmite", "Stalactite", "Column"]
const DROP_VARIANTS: Array[String] = ["Rock Spike", "Rock Spike:Specialized", "Rock Spike:Great"]
#Tunnel draw over CAVE_NAMES: stalactite 50, stalagmite 30, column 20.
const TUNNEL_WEIGHTS: Array[int] = [30, 50, 20]
#Chamber draw: 1..70 a cave scatter, 71..90 a rock pile, 91..100 a boulder.
const PILE_ROLL := 70
const BOULDER_ROLL := 90


#Highest step between two anchors of a guarded walk: the rise a walker takes without climbing.
const STEP_LIMIT := 1.0
#Anchors a detour around a cut part of the guarded walk may search before a full search runs.
const DETOUR_LIMIT := 400

#Guard state while place() runs for a body wider than one pace: anchor -> fits answers, the paces, the anchors
#whose body covers zone A, and the last walk found from zone B to zone A with each anchor's index on it.
static var _fit: Dictionary = {}
static var _paces: int = 1
static var _goal: Dictionary = {}
static var _walk: Array[Vector2i] = []
static var _walk_at: Dictionary = {}
#True when every open cell reached the entrances before any scatter was placed.
static var _joined_at_start: bool = false
#Route tunnel cells and the chamber cells beside them: a stalactite there leaves ROUTE_HEIGHT under it.
static var _keep_high: Dictionary = {}


#Scatters cave objects over a finished cavern; returns the number of objects placed. A solid pick that would keep a
#body of paces from walking between the two spawn zones is rolled back.
static func place(field: BattlefieldArea, paces: int = 1) -> int:
	if not field.is_cavern:
		return 0
	var protected: Dictionary = _protected_cells(field)
	var tally: Dictionary = {}
	_joined_at_start = _all_reach_entrances(field)
	_keep_high = _route_cells(field)
	_start_guard(field, paces)
	for ch: Dictionary in field.cavern_chambers:
		_fill_chamber(field, ch, protected, tally)
	for tunnel: Dictionary in field.cavern_tunnels:
		_fill_tunnel(field, tunnel, protected, tally)
	var total: int = 0
	for key: String in tally.keys():
		total += int(tally[key])
	field.generation_log.append("[CAVERN] scatters: %d (stalagmite %d, stalactite %d, column %d, pile %d, boulder %d)" % [
		total, int(tally.get("Stalagmite", 0)), int(tally.get("Stalactite", 0)), int(tally.get("Column", 0)),
		int(tally.get("Rock Pile", 0)), int(tally.get("Boulder", 0))])
	_fit = {}
	_goal = {}
	_set_walk([])
	_keep_high = {}
	_paces = 1
	return total


#Cells no scatter may take: water, the entrance mouths, both spawn zones and every sight lane cell.
static func _protected_cells(field: BattlefieldArea) -> Dictionary:
	var out: Dictionary = {}
	for cell: Vector2i in field.water_cells.keys():
		out[cell] = true
	for cell: Vector2i in field.entrance_cells:
		out[cell] = true
	for cell: Vector2i in field.spawn_zone_a.keys():
		out[cell] = true
	for cell: Vector2i in field.spawn_zone_b.keys():
		out[cell] = true
	out[field.spawn_center_a] = true
	out[field.spawn_center_b] = true
	for t: Dictionary in field.cavern_tunnels:
		if str(t.get("kind", "")) != "sight":
			continue
		for cell: Vector2i in (t["cells"] as Array[Vector2i]):
			out[cell] = true
		for cell: Vector2i in (t.get("lane", []) as Array):
			out[cell] = true
	return out


static func _route_cells(field: BattlefieldArea) -> Dictionary:
	var out: Dictionary = {}
	for t: Dictionary in field.cavern_tunnels:
		if not bool(t.get("route", false)):
			continue
		for cell: Vector2i in (t["cells"] as Array[Vector2i]):
			out[cell] = true
	for ch: Dictionary in field.cavern_chambers:
		var cells: Dictionary = ch["cells"] as Dictionary
		for cell: Vector2i in cells.keys():
			if out.has(cell):
				continue
			for d: Vector2i in PathCost.DIRS8:
				var nb: Vector2i = cell + d
				if out.has(nb) and not cells.has(nb):
					out[cell] = true
					break
	return out


static func _fill_chamber(field: BattlefieldArea, ch: Dictionary, protected: Dictionary, tally: Dictionary) -> void:
	var pool: Array = (ch["cells"] as Dictionary).keys()
	var count: int = int(pool.size() / float(CHAMBER_PER_OBJECT))
	for _i: int in range(count):
		var roll: int = randi_range(1, 100)
		var placed: bool = false
		if roll > BOULDER_ROLL:
			placed = _place_block(field, "Boulder", BOULDER_SPAN, BOULDER_CLEARANCE, pool, protected, tally)
		elif roll > PILE_ROLL:
			placed = _place_block(field, "Rock Pile", PILE_SPAN, 1.0, pool, protected, tally)
		if not placed:
			_place_cave(field, CAVE_NAMES[randi_range(0, CAVE_NAMES.size() - 1)], pool, protected, tally)


static func _fill_tunnel(field: BattlefieldArea, tunnel: Dictionary, protected: Dictionary, tally: Dictionary) -> void:
	var cells: Array = tunnel["cells"] as Array[Vector2i]
	var wide: bool = int(tunnel.get("width", 1)) >= 2
	var per: int = WIDE_TUNNEL_PER_OBJECT if wide else NARROW_TUNNEL_PER_OBJECT
	var count: int = int(cells.size() / float(per))
	for _i: int in range(count):
		var obs_name: String = "Stalactite"
		if wide:
			obs_name = CAVE_NAMES[WeightedTable.pick_index(TUNNEL_WEIGHTS)]
		_place_cave(field, obs_name, cells, protected, tally)


#One 1x1 cave object on a free cell of the pool; solid picks that cut the cavern in two are rolled back.
static func _place_cave(field: BattlefieldArea, obs_name: String, pool: Array,
		protected: Dictionary, tally: Dictionary) -> bool:
	var data: ObstacleData = DataManager.get_obstacle_by_name(obs_name)
	if data == null:
		return false
	var hanging: bool = obs_name == "Stalactite"
	var cell: Vector2i = _free_cell(field, pool, protected, STALACTITE_CLEARANCE if hanging else 1.0,
		_keep_high if hanging else {})
	if cell.x < 0:
		return false
	var obs: Dictionary = {"pos": cell, "size": data.size, "data": data, "floor": 0, "cell_type": "terrain",
		"drop_variant": DROP_VARIANTS[randi_range(0, DROP_VARIANTS.size() - 1)]}
	if hanging:
		obs["hanging"] = true
		obs["restore_clearance"] = field.clearance(cell)
		obs["height"] = STALACTITE_DROP
		_attach(field, obs)
		field.cavern_ceiling[cell] = float(field.cavern_ceiling[cell]) - STALACTITE_DROP
		_tally(tally, obs_name)
		return true
	obs["height"] = STALAGMITE_HEIGHT if obs_name == "Stalagmite" else field.clearance(cell)
	_attach(field, obs)
	var solid: Array[Vector2i] = [cell]
	if not _connected(field, solid) or not _body_route_kept(field, solid):
		_detach(field, [obs])
		return false
	_tally(tally, obs_name)
	return true


#A square footprint carrying one obstacle dict per cell, the exterior convention for grown objects.
static func _place_block(field: BattlefieldArea, obs_name: String, span: int, need: float,
		pool: Array, protected: Dictionary, tally: Dictionary) -> bool:
	var data: ObstacleData = DataManager.get_obstacle_by_name(obs_name)
	if data == null or pool.is_empty():
		return false
	for _try: int in range(ANCHOR_TRIES):
		var anchor: Vector2i = pool[randi_range(0, pool.size() - 1)] as Vector2i
		if not _block_free(field, anchor, span, need, protected):
			continue
		var added: Array[Dictionary] = []
		var taken: Array[Vector2i] = []
		for dy: int in range(span):
			for dx: int in range(span):
				var obs: Dictionary = {"pos": Vector2i(anchor.x + dx, anchor.y + dy), "size": data.size,
					"data": data, "floor": 0, "cell_type": "terrain"}
				added.append(obs)
				taken.append(obs["pos"] as Vector2i)
				_attach(field, obs)
		if _connected(field, taken) and _body_route_kept(field, taken):
			_tally(tally, obs_name)
			return true
		_detach(field, added)
	return false


static func _block_free(field: BattlefieldArea, anchor: Vector2i, span: int, need: float,
		protected: Dictionary) -> bool:
	for dy: int in range(span):
		for dx: int in range(span):
			var cell := Vector2i(anchor.x + dx, anchor.y + dy)
			if not _usable(field, cell, protected):
				return false
			if field.clearance(cell) < need - CavernGenerator.EPS:
				return false
	return true


#Cells in high need ROUTE_HEIGHT plus a stalactite drop.
static func _free_cell(field: BattlefieldArea, pool: Array, protected: Dictionary, need: float,
		high: Dictionary = {}) -> Vector2i:
	var free: Array[Vector2i] = []
	var high_need: float = maxf(need, float(CavernGenerator.ROUTE_HEIGHT) + STALACTITE_DROP)
	for cell: Vector2i in pool:
		var cell_need: float = high_need if high.has(cell) else need
		if _usable(field, cell, protected) and field.clearance(cell) >= cell_need - CavernGenerator.EPS:
			free.append(cell)
	if free.is_empty():
		return Vector2i(-1, -1)
	return free[randi_range(0, free.size() - 1)]


static func _usable(field: BattlefieldArea, cell: Vector2i, protected: Dictionary) -> bool:
	if protected.has(cell) or field.rock_cells.has(cell) or field.is_water(cell):
		return false
	return field.get_obs(cell, 0).is_empty()


static func _attach(field: BattlefieldArea, obs: Dictionary) -> void:
	field.add_obstacle(obs, field.obs_key(obs["pos"] as Vector2i, 0))


static func _detach(field: BattlefieldArea, added: Array[Dictionary]) -> void:
	for obs: Dictionary in added:
		field.obstacles.erase(obs)
		field._obs_map.erase(field.obs_key(obs["pos"] as Vector2i, 0))


#True while every cell a merc may stand on still reaches the entrances after solid cells are added. When the
#cavern started out joined and the open cells around the new solid still join one another, the full flood is skipped.
static func _connected(field: BattlefieldArea, solid: Array[Vector2i]) -> bool:
	if field.entrance_cells.is_empty():
		return true
	if _joined_at_start and _ring_joined(field, solid):
		return true
	return _all_reach_entrances(field)


static func _all_reach_entrances(field: BattlefieldArea) -> bool:
	if field.entrance_cells.is_empty():
		return true
	var reach: Dictionary = CavernGenerator.reachable_from(field, field.entrance_cells)
	for y: int in range(field.length):
		for x: int in range(field.width):
			var cell := Vector2i(x, y)
			if field.rock_cells.has(cell) or field.is_obstacle(cell, 0):
				continue
			if not reach.has(cell):
				return false
	return true


#True when the open cells touching the solid cells reach one another without leaving that ring, so any walk that
#crossed the solid cells can go around them.
static func _ring_joined(field: BattlefieldArea, solid: Array[Vector2i]) -> bool:
	var taken: Dictionary = {}
	for cell: Vector2i in solid:
		taken[cell] = true
	var ring: Dictionary = {}
	for cell: Vector2i in solid:
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = cell + d
			if taken.has(nb) or ring.has(nb) or not field.in_bounds_xy(nb.x, nb.y):
				continue
			if field.rock_cells.has(nb) or field.is_obstacle(nb, 0):
				continue
			ring[nb] = true
	if ring.size() <= 1:
		return true
	var first: Vector2i = ring.keys()[0] as Vector2i
	var seen: Dictionary = {first: true}
	var queue: Array[Vector2i] = [first]
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = curr + d
			if seen.has(nb) or not ring.has(nb):
				continue
			if not CavernGenerator._walkable_step(curr, nb, field):
				continue
			seen[nb] = true
			queue.append(nb)
	return seen.size() == ring.size()


#Turns the body guard on for a body wider than one pace and finds a first walk between the spawn zones; the guard
#stays off, with a log line, when the zones are not joined for that body to begin with.
static func _start_guard(field: BattlefieldArea, paces: int) -> void:
	_fit = {}
	_goal = {}
	_set_walk([])
	_paces = 1
	if paces <= 1 or field.spawn_zone_a.is_empty() or field.spawn_zone_b.is_empty():
		return
	_paces = paces
	for cell: Vector2i in field.spawn_zone_a.keys():
		for o: Vector2i in BattleFootprint.offsets(paces):
			_goal[cell - o] = true
	_set_walk(_find_walk(field))
	if _walk.is_empty():
		field.generation_log.append("[CAVERN] spawn zones not joined for a %d-pace body before scatter" % paces)
		_fit = {}
		_goal = {}
		_paces = 1


static func _set_walk(walk: Array) -> void:
	_walk.assign(walk)
	_walk_at = {}
	for i: int in range(_walk.size()):
		_walk_at[_walk[i]] = i


#True when the new solid cells leave a body of the guard paces a walk between the spawn zones. A solid off the
#last walk found keeps it; one on it first tries a short detour around the cut part, then a new search.
static func _body_route_kept(field: BattlefieldArea, solid: Array[Vector2i]) -> bool:
	if _walk.is_empty():
		return true
	if not field.is_obstacle(solid[0], 0):
		return true
	var lo: int = 1 << 30
	var hi: int = -1
	for cell: Vector2i in solid:
		for o: Vector2i in BattleFootprint.offsets(_paces):
			var anchor: Vector2i = cell - o
			if bool(_fit.get(anchor, false)):
				_fit[anchor] = false
			if _walk_at.has(anchor):
				var at: int = int(_walk_at[anchor])
				lo = mini(lo, at)
				hi = maxi(hi, at)
	if hi < 0:
		return true
	var walk: Array[Vector2i] = _detour(field, lo - 1, hi + 1)
	if walk.is_empty():
		walk = _find_walk(field)
	if not walk.is_empty():
		_set_walk(walk)
		return true
	for cell: Vector2i in solid:
		for o: Vector2i in BattleFootprint.offsets(_paces):
			_fit.erase(cell - o)
	return false


#The walk with the anchors between indices a and b replaced by a detour of fitting anchors from walk[a] to any
#anchor at index b or later; empty when a or b falls off the walk or DETOUR_LIMIT anchors find none.
static func _detour(field: BattlefieldArea, a: int, b: int) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if a < 0 or b >= _walk.size():
		return none
	var start: Vector2i = _walk[a]
	var came: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var qi: int = 0
	while qi < queue.size() and qi < DETOUR_LIMIT:
		var curr: Vector2i = queue[qi]
		qi += 1
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = curr + d
			if came.has(nb) or not field.in_bounds_xy(nb.x, nb.y):
				continue
			var at: int = int(_walk_at.get(nb, -1))
			if at >= 0 and at < a:
				continue
			if absf(field.surface_height(nb) - field.surface_height(curr)) > STEP_LIMIT + CavernGenerator.EPS:
				continue
			if not _fits(field, nb):
				continue
			came[nb] = curr
			if at >= b:
				var mid: Array[Vector2i] = []
				var back: Vector2i = curr
				while back != start:
					mid.push_front(back)
					back = came[back] as Vector2i
				var out: Array[Vector2i] = _walk.slice(0, a + 1)
				out.append_array(mid)
				out.append_array(_walk.slice(at))
				return out
			queue.append(nb)
	return none


#True when a body of the guard paces fits at anchor; answers are kept in _fit until a solid changes them.
static func _fits(field: BattlefieldArea, anchor: Vector2i) -> bool:
	if _fit.has(anchor):
		return bool(_fit[anchor])
	var ok: bool = _body_open(field, anchor, _paces)
	_fit[anchor] = ok
	return ok


#Every cell of a body of paces at anchor is open floor, off any solid obstacle, and level with the anchor within one.
static func _body_open(field: BattlefieldArea, anchor: Vector2i, paces: int) -> bool:
	var base: float = field.surface_height(anchor)
	for o: Vector2i in BattleFootprint.offsets(paces):
		var cell: Vector2i = anchor + o
		if not field.in_bounds_xy(cell.x, cell.y) or field.rock_cells.has(cell) or field.jagged_cells.has(cell):
			return false
		if field.is_obstacle(cell, 0):
			return false
		if absf(field.surface_height(cell) - base) > 1.0 + CavernGenerator.EPS:
			return false
	return true


#Breadth-first walk over fitting anchors from those in spawn zone B to one whose body covers zone A, with steps
#a walker takes without climbing; returns the anchors of that walk in order, empty when none exists.
static func _find_walk(field: BattlefieldArea) -> Array[Vector2i]:
	var came: Dictionary = {}
	var queue: Array[Vector2i] = []
	for cell: Vector2i in field.spawn_zone_b.keys():
		if _fits(field, cell):
			came[cell] = cell
			queue.append(cell)
	var qi: int = 0
	while qi < queue.size():
		var curr: Vector2i = queue[qi]
		qi += 1
		if _goal.has(curr):
			var walk: Array[Vector2i] = [curr]
			while came[curr] != curr:
				curr = came[curr] as Vector2i
				walk.push_front(curr)
			return walk
		for d: Vector2i in PathCost.DIRS8:
			var nb: Vector2i = curr + d
			if came.has(nb) or not field.in_bounds_xy(nb.x, nb.y):
				continue
			if absf(field.surface_height(nb) - field.surface_height(curr)) > STEP_LIMIT + CavernGenerator.EPS:
				continue
			if not _fits(field, nb):
				continue
			came[nb] = curr
			queue.append(nb)
	var none: Array[Vector2i] = []
	return none


static func _tally(tally: Dictionary, obs_name: String) -> void:
	tally[obs_name] = int(tally.get(obs_name, 0)) + 1
