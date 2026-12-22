class_name BattleFootprint

#Grid cells a combatant covers: a circle of footprint_paces() cells across around its anchor cell.
#An even diameter puts the anchor on the upper-left of the four centre cells. A 1-pace body is its anchor alone.

#Cells per footprint the sight tests sample, nearest the other party first.
const LOS_SAMPLES := 12

#Diameter -> Array[Vector2i] offsets, offset set and perimeter offsets.
static var _offsets: Dictionary = {}
static var _offset_sets: Dictionary = {}
static var _perimeters: Dictionary = {}


#Offsets from the anchor of every cell a body of `paces` diameter covers; the anchor offset comes first.
static func offsets(paces: int) -> Array[Vector2i]:
	var d := maxi(1, paces)
	if _offsets.has(d):
		return _offsets[d]
	var out: Array[Vector2i] = [Vector2i.ZERO]
	var lo := (d - 1) / 2
	var hi := d / 2
	var c := 0.5 if d % 2 == 0 else 0.0
	var r2 := (d / 2.0) * (d / 2.0)
	for dy: int in range(-lo, hi + 1):
		for dx: int in range(-lo, hi + 1):
			if dx == 0 and dy == 0:
				continue
			if (dx - c) * (dx - c) + (dy - c) * (dy - c) <= r2 + 0.001:
				out.append(Vector2i(dx, dy))
	var as_set: Dictionary = {}
	for o: Vector2i in out:
		as_set[o] = true
	var rim: Array[Vector2i] = []
	for o: Vector2i in out:
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not as_set.has(o + s):
				rim.append(o)
				break
	_offsets[d] = out
	_offset_sets[d] = as_set
	_perimeters[d] = rim
	return out


#Largest offset along either axis from the anchor.
static func extent(paces: int) -> int:
	return maxi(1, paces) / 2


static func cells_at(anchor: Vector2i, paces: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for o: Vector2i in offsets(paces):
		out.append(anchor + o)
	return out


#Cells the battler covers now on its own floor.
static func cells(state: BattleState, b: Battler) -> Array[Vector2i]:
	return cells_at(state.get_position(b), b.footprint_paces())


static func covers_at(anchor: Vector2i, paces: int, cell: Vector2i) -> bool:
	if paces <= 1:
		return anchor == cell
	offsets(paces)
	return (_offset_sets[paces] as Dictionary).has(cell - anchor)


#True when two bodies on one floor share a cell.
static func overlaps(a: Vector2i, a_paces: int, b: Vector2i, b_paces: int) -> bool:
	if a_paces <= 1 and b_paces <= 1:
		return a == b
	if maxi(absi(a.x - b.x), absi(a.y - b.y)) > extent(a_paces) + extent(b_paces):
		return false
	if a_paces <= 1:
		return covers_at(b, b_paces, a)
	if b_paces <= 1:
		return covers_at(a, a_paces, b)
	for o: Vector2i in offsets(mini(a_paces, b_paces)):
		var cell: Vector2i = (a if a_paces <= b_paces else b) + o
		if covers_at(b if a_paces <= b_paces else a, maxi(a_paces, b_paces), cell):
			return true
	return false


#The battler's cell closest to `from` by grid distance, straight-line distance breaking ties.
static func nearest_cell(state: BattleState, b: Battler, from: Vector2i) -> Vector2i:
	return nearest_cell_at(state.get_position(b), b.footprint_paces(), from)


#Flat grid distance between the nearest cells of two bodies anchored at a and b, found the way nearest_pair does.
static func edge_gap(a: Vector2i, a_paces: int, b: Vector2i, b_paces: int) -> int:
	var cb := nearest_cell_at(b, b_paces, a)
	var ca := nearest_cell_at(a, a_paces, cb)
	cb = nearest_cell_at(b, b_paces, ca)
	return Pathfinder.chebyshev2(ca, cb)


#The cell of a body anchored at `anchor` closest to `from` by grid distance, straight-line distance breaking ties.
static func nearest_cell_at(anchor: Vector2i, paces: int, from: Vector2i) -> Vector2i:
	if paces <= 1:
		return anchor
	var best := anchor
	var best_key := Vector2i(Pathfinder.chebyshev2(anchor, from), (anchor - from).length_squared())
	for o: Vector2i in offsets(paces):
		var cell := anchor + o
		var key := Vector2i(Pathfinder.chebyshev2(cell, from), (cell - from).length_squared())
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best = cell
			best_key = key
	return best


#[a cell, b cell] closest across the two bodies; the anchors when both are 1 pace.
static func nearest_pair(state: BattleState, a: Battler, b: Battler) -> Array[Vector2i]:
	var pa := state.get_position(a)
	var pb := state.get_position(b)
	var out: Array[Vector2i] = [pa, pb]
	if a.footprint_paces() <= 1:
		out[1] = nearest_cell(state, b, pa)
	elif b.footprint_paces() <= 1:
		out[0] = nearest_cell(state, a, pb)
	else:
		out[1] = nearest_cell(state, b, pa)
		out[0] = nearest_cell(state, a, out[1])
		out[1] = nearest_cell(state, b, out[0])
	return out


#Rim cells of the battler nearest `toward`, at most LOS_SAMPLES of them; the anchor alone for a 1-pace body.
static func sample_cells(state: BattleState, b: Battler, toward: Vector2i) -> Array[Vector2i]:
	var anchor := state.get_position(b)
	var paces := b.footprint_paces()
	var out: Array[Vector2i] = []
	if paces <= 1:
		out.append(anchor)
		return out
	offsets(paces)
	for o: Vector2i in _perimeters[paces] as Array[Vector2i]:
		out.append(anchor + o)
	out.sort_custom(func(x: Vector2i, y: Vector2i) -> bool:
		return (x - toward).length_squared() < (y - toward).length_squared())
	if out.size() > LOS_SAMPLES:
		out.resize(LOS_SAMPLES)
	return out


#The body point over one cell of the battler: cell x, y and the body's elevation over that cell.
static func cell_point(state: BattleState, b: Battler, cell: Vector2i) -> Vector3:
	var elev := float(state.body_height(b))
	if state.battlefield != null:
		elev += state.battlefield.cell_base_elevation(cell, state.get_floor(b))
	return Vector3(cell.x, cell.y, elev)


#The body point of the battler's cell closest to `center`.
static func nearest_point(state: BattleState, b: Battler, center: Vector3) -> Vector3:
	var anchor := state.get_position(b)
	var best := Vector3.ZERO
	var best_d := INF
	for o: Vector2i in offsets(b.footprint_paces()):
		var p := cell_point(state, b, anchor + o)
		var dist := p.distance_to(center)
		if dist < best_d:
			best = p
			best_d = dist
	return best
