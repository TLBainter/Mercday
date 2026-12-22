class_name MapVehicleGround extends RefCounted
#Vehicle ground y by kind: trains on the rail_profile y, coaches on road bridge deck
#tops with the hump, everything else on the caller's base y (MapPicker.surface_y).

const RAIL_SNAP_PX: float = 3.0
const RAIL_CELL: float = 16.0
const DECK_CELL: float = 32.0
const BW: float = PixelKitBridges.BW
const DECK_SLACK: float = 1.0
const TIE_Y: float = 0.01

static var _cached: MapVehicleGround = null
static var _tried: bool = false

var _ra: PackedVector2Array = PackedVector2Array()
var _rb: PackedVector2Array = PackedVector2Array()
var _rya: PackedFloat32Array = PackedFloat32Array()
var _ryb: PackedFloat32Array = PackedFloat32Array()
var _rail_grid: Dictionary = {}
var _bo: PackedVector2Array = PackedVector2Array()
var _bu: PackedVector2Array = PackedVector2Array()
var _blen: PackedFloat32Array = PackedFloat32Array()
var _bdeck: PackedFloat32Array = PackedFloat32Array()
var _bhump: PackedFloat32Array = PackedFloat32Array()
var _deck_grid: Dictionary = {}

static func load_default() -> MapVehicleGround:
	if not _tried:
		_tried = true
		var prof: Variant = MapData.read_json(MapData.BAKED_DIR + "rail_profile.json")
		var br: Variant = MapData.read_json(MapData.BAKED_DIR + "bridge_list.json")
		if prof is Dictionary or br is Dictionary:
			_cached = from_docs(prof as Dictionary if prof is Dictionary else {}, br as Dictionary if br is Dictionary else {})
	return _cached

static func reset() -> void:
	_cached = null
	_tried = false

#profile: rail_profile.json (lines of flat image px pts and one y per sample); bridges: bridge_list.json.
static func from_docs(profile: Dictionary, bridges: Dictionary) -> MapVehicleGround:
	var out: MapVehicleGround = MapVehicleGround.new()
	for line: Variant in profile.get("lines", []):
		var ld: Dictionary = line as Dictionary if line is Dictionary else {}
		var pts: PackedFloat32Array = PackedFloat32Array(ld.get("pts", []) as Array)
		var ys: PackedFloat32Array = PackedFloat32Array(ld.get("y", []) as Array)
		for k: int in mini(pts.size() >> 1, ys.size()) - 1:
			var a: Vector2 = Vector2(pts[k * 2], pts[k * 2 + 1])
			var b: Vector2 = Vector2(pts[k * 2 + 2], pts[k * 2 + 3])
			_insert(out._rail_grid, Rect2(a, Vector2.ZERO).expand(b).grow(RAIL_SNAP_PX), RAIL_CELL, out._ra.size())
			out._ra.append(a)
			out._rb.append(b)
			out._rya.append(ys[k])
			out._ryb.append(ys[k + 1])
	for rec: Variant in bridges.get("bridges", []):
		var bd: Dictionary = rec as Dictionary if rec is Dictionary else {}
		var pts: PackedFloat32Array = PackedFloat32Array(bd.get("pts", []) as Array)
		if pts.size() < 2:
			continue
		var box: Rect2 = Rect2(Vector2(pts[0], pts[1]), Vector2.ZERO)
		for j: int in pts.size() >> 1:
			box = box.expand(Vector2(pts[j * 2], pts[j * 2 + 1]))
		_insert(out._deck_grid, box.grow(BW + DECK_SLACK), DECK_CELL, out._bo.size())
		out._bo.append(Vector2(pts[0], pts[1]))
		out._bu.append(Vector2(float(bd.get("ux", 1.0)), float(bd.get("uz", 0.0))).normalized())
		out._blen.append(float(bd.get("len", 0.0)))
		out._bdeck.append(float(bd.get("deck_y", 0.0)))
		out._bhump.append(float(bd.get("hump_max", 0.0)))
	return out

static func _insert(grid: Dictionary, box: Rect2, cell: float, idx: int) -> void:
	for cy: int in range(floori(box.position.y / cell), floori(box.end.y / cell) + 1):
		for cx: int in range(floori(box.position.x / cell), floori(box.end.x / cell) + 1):
			var key: Vector2i = Vector2i(cx, cy)
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			var list: PackedInt32Array = grid[key]
			list.append(idx)
			grid[key] = list

func rail_count() -> int:
	return _ra.size()

func bridge_count() -> int:
	return _bo.size()

#Profile y of the nearest rail segment within RAIL_SNAP_PX of img (ties within TIE_Y px take the higher y); NAN none.
func rail_y(img: Vector2) -> float:
	var best_d: float = INF
	var out: float = NAN
	for k: int in _rail_grid.get(Vector2i(floori(img.x / RAIL_CELL), floori(img.y / RAIL_CELL)), PackedInt32Array()):
		var t: float = MapSpace.seg_t(img, _ra[k], _rb[k])
		var d: float = img.distance_to(_ra[k] + (_rb[k] - _ra[k]) * t)
		if d > RAIL_SNAP_PX:
			continue
		var y: float = lerpf(_rya[k], _ryb[k], t)
		if d < best_d - TIE_Y or (absf(d - best_d) <= TIE_Y and y > out):
			best_d = minf(d, best_d)
			out = y
	return out

#Highest road bridge deck top (deck_y plus the hump) under img; -INF off every deck.
func deck_y(img: Vector2) -> float:
	var out: float = -INF
	for k: int in _deck_grid.get(Vector2i(floori(img.x / DECK_CELL), floori(img.y / DECK_CELL)), PackedInt32Array()):
		var rel: Vector2 = img - _bo[k]
		var along: float = rel.dot(_bu[k])
		if along < 0.0 or along > _blen[k] or absf(_bu[k].cross(rel)) > BW + DECK_SLACK:
			continue
		var top: float = _bdeck[k] + _bhump[k] * sin(PI * along / _blen[k]) if _blen[k] > 0.0 else _bdeck[k]
		out = maxf(out, top)
	return out

#Ground y for a mover of kind at img by its MapMoverKinds ground rule; base is the plain ground y there. Rail heights
#never reach a deck mover; an air mover without a pose height flies at AIRSHIP_ALT_Y.
func y_at(img: Vector2, kind: StringName, base: float) -> float:
	match MapMoverKinds.ground(kind):
		MapMoverKinds.Ground.AIR:
			return MapVehicleConst.AIRSHIP_ALT_Y
		MapMoverKinds.Ground.RAIL:
			var r: float = rail_y(img)
			return base if is_nan(r) else r
		MapMoverKinds.Ground.DECK:
			return maxf(base, deck_y(img))
	return base

#y_at on decks, or base unchanged when there are no decks; an air mover without a pose height flies at AIRSHIP_ALT_Y.
static func lift(decks: MapVehicleGround, img: Vector2, kind: StringName, base: float) -> float:
	if MapMoverKinds.ground(kind) == MapMoverKinds.Ground.AIR:
		return MapVehicleConst.AIRSHIP_ALT_Y
	return decks.y_at(img, kind, base) if decks != null else base
