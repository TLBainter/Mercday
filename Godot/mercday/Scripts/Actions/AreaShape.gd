class_name AreaShape

#Area entries of a parse_target spec: the band that holds the actor, and membership for cones and cell blocks.
#Rings and blocks are measured in Paces on the battle grid; heights in Paces above the floor surface.

const MELEE_BANDS: Array[int] = [0, 5, 10]
const BREATH_BANDS: Array[int] = [0, 5, 10, 15]
const CLOUD_BANDS: Array[int] = [0, 25, 39, 60]
#Overlap a body span needs with an area's height range to count as inside.
const SPAN_EPS: float = 0.001


#Index of the last bound at or below value; -1 below the first bound.
static func band_index(value: int, bounds: Array[int]) -> int:
	var out: int = -1
	for i: int in range(bounds.size()):
		if value >= bounds[i]:
			out = i
	return out


static func band_value(actor: Battler, stat: String) -> int:
	return int(actor.stats.get(stat, 0))


#The "areas" entries of a spec; a spec with only an "area" entry gives that one.
static func entries(spec: Dictionary) -> Array:
	var areas: Array = spec.get("areas", [])
	if not areas.is_empty():
		return areas
	var area: Dictionary = spec.get("area", {})
	return [] if area.is_empty() else [area]


#The entry whose band holds the actor, the unbanded entry, or {} when the actor has no area.
static func active(actor: Battler, spec: Dictionary) -> Dictionary:
	for entry: Dictionary in entries(spec):
		var stat: String = String(entry.get("stat", ""))
		if stat == "":
			return entry
		var value: int = band_value(actor, stat)
		var hi: int = int(entry.get("hi", -1))
		if value >= int(entry.get("lo", 0)) and (hi < 0 or value <= hi):
			return entry
	return {}


#Paces from the user the shape reaches when it starts at the user.
static func reach_of(shape: Dictionary) -> float:
	match String(shape.get("shape", "")):
		"sphere":
			return float(shape.get("diameter", 0.0)) / 2.0
		"cone":
			return float(shape.get("length", 0))
		"rect":
			return float(maxi(int(shape.get("a", 0)), int(shape.get("b", 0))))
		"square", "cube":
			return float(int(shape.get("side", 0))) / 2.0
	return 0.0


#Cells of a cone from the apex along dir: ring d holds the d cells of Pace distance d nearest the aim direction.
#side (1 or -1) is the side of the aim line that wins a tie. Each entry is {"cell", "ring", "z_lo", "z_hi"}.
static func cone_cells(apex: Vector3, dir: Vector3, length: int, side: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var flat := Vector2(dir.x, dir.y)
	if flat.length_squared() < 0.000001:
		return out
	flat = flat.normalized()
	var origin := Vector2i(roundi(apex.x), roundi(apex.y))
	for d: int in range(1, length + 1):
		var ring: Array[Dictionary] = []
		for dx: int in range(-d, d + 1):
			for dy: int in range(-d, d + 1):
				if maxi(absi(dx), absi(dy)) != d:
					continue
				var v := Vector2(dx, dy)
				var cross: float = flat.x * v.y - flat.y * v.x
				var angle: float = snappedf(absf(flat.angle_to(v)), 0.000001)
				var on_side: int = 0 if absf(cross) < 0.000001 or signf(cross) == float(side) else 1
				ring.append({"cell": origin + Vector2i(dx, dy), "angle": angle, "side": on_side})
		ring.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a["angle"]), float(b["angle"])):
				return float(a["angle"]) < float(b["angle"])
			return int(a["side"]) < int(b["side"]))
		for i: int in range(d):
			out.append({"cell": ring[i]["cell"], "ring": d, "z_lo": apex.z - float(d) / 2.0,
				"z_hi": apex.z + float(d) / 2.0})
	return out


#True when a body cell of b lies in a cone cell and its body span overlaps that ring's height range.
static func in_cone(state: BattleState, b: Battler, cells: Array[Dictionary]) -> bool:
	var by_cell: Dictionary = {}
	for entry: Dictionary in cells:
		by_cell[entry["cell"]] = entry
	for cell: Vector2i in BattleFootprint.cells(state, b):
		if not by_cell.has(cell):
			continue
		var entry: Dictionary = by_cell[cell]
		if _span_overlaps(state, b, cell, float(entry["z_lo"]), float(entry["z_hi"])):
			return true
	return false


#Grid width and depth of a block shape, both ways round for a rect.
static func block_sizes(shape: Dictionary) -> Array[Vector2i]:
	if String(shape.get("shape", "")) == "rect":
		var a: int = int(shape.get("a", 1))
		var b: int = int(shape.get("b", 1))
		var out: Array[Vector2i] = [Vector2i(a, b)]
		if a != b:
			out.append(Vector2i(b, a))
		return out
	var side: int = int(shape.get("side", 1))
	return [Vector2i(side, side)]


#Height in Paces of a block: a cube is as high as its side, a rect or square 1 Pace.
static func block_height(shape: Dictionary) -> float:
	return float(int(shape.get("side", 1))) if String(shape.get("shape", "")) == "cube" else 1.0


#Every block of the shape that holds cell and none of the avoid cells, rows before columns.
static func placements(shape: Dictionary, cell: Vector2i, avoid: Array[Vector2i]) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for size: Vector2i in block_sizes(shape):
		for oy: int in range(size.y):
			for ox: int in range(size.x):
				var rect := Rect2i(cell - Vector2i(ox, oy), size)
				if out.has(rect) or avoid.any(func(c: Vector2i) -> bool: return rect.has_point(c)):
					continue
				out.append(rect)
	return out


#The block of side cells centered on a cell; an even side puts the cell on the upper-left of the centre four.
static func block_around(cell: Vector2i, side: int) -> Rect2i:
	var back: int = (side - 1) / 2
	return Rect2i(cell - Vector2i(back, back), Vector2i(side, side))


#True when a body cell of b lies in rect and its body span overlaps [z0, z0 + height].
static func in_box(state: BattleState, b: Battler, rect: Rect2i, z0: float, height: float) -> bool:
	for cell: Vector2i in BattleFootprint.cells(state, b):
		if rect.has_point(cell) and _span_overlaps(state, b, cell, z0, z0 + height):
			return true
	return false


#Body span [feet, feet + Size] of b at cell against [lo, hi].
static func _span_overlaps(state: BattleState, b: Battler, cell: Vector2i, lo: float, hi: float) -> bool:
	var feet: float = BattleFootprint.cell_point(state, b, cell).z
	return minf(hi, feet + float(b.unit_size())) - maxf(lo, feet) > SPAN_EPS
