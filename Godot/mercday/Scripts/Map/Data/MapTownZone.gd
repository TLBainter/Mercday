class_name MapTownZone extends RefCounted
#Distance in image px from a point to the nearest city or capital element block: a building or street block of
#occupancy, or a fort_occ block, whose settle_owner byte belongs to a city or capital. One byte per block holds the
#chessboard block gap to the nearest element (0 on an element), as a filter; dist_px is exact over the element blocks
#of a bounded window round the point. from_map reads the gap grid from Baked/town_zone.res and builds it from the raw
#block grids when that file is missing or does not match.

const ZONE_PX: float = 10.0
const BAND_PX: float = 12.0
#Information band read by planners that look further out than the run-on band.
const WIDE_BAND_PX: float = 22.0
#Path w within which a point counts as on a zone run, and the w gap at which a run end counts as the path end.
const EXIT_EPS: float = 1e-4
const EXIT_SNAP: float = 0.01
#dist_px reads INF past CAP_BLOCKS * BLOCK_PX image px.
const CAP_BLOCKS: int = 12
const FAR: int = 255
#Side in blocks of the tiles the build scans for owner bytes; at least CAP_BLOCKS + 1 so a one tile pad covers the cap.
const TILE: int = 16
const OWNER_FILE: StringName = &"settle_owner"
const OCC_FILE: StringName = &"occupancy"
const FORT_FILE: StringName = &"fort_occ"
const BAKED_KEY: String = "town_zone"
const BAKED_PATH: String = MapData.BAKED_DIR + BAKED_KEY + ".res"
const META_CAP: StringName = &"cap_blocks"
const META_ELEMENTS: StringName = &"element_count"
const META_FORT: StringName = &"fort_count"

static var _cached: MapTownZone = null

var width: int = 0
var height: int = 0
var element_count: int = 0
var fort_count: int = 0
#True when the gap grid came from the baked file.
var baked: bool = false
#Milliseconds of the last from_map: file load, and the element and distance pass (0 on the baked path).
var load_ms: int = 0
var pass_ms: int = 0

var _gap: PackedByteArray = PackedByteArray()
#Owner byte per block, from build or read once from the settle_owner grid; empty when neither has it.
var _owner: PackedByteArray = PackedByteArray()
var _owner_read: bool = false
var _cap_px: float = float(CAP_BLOCKS * MapConst.BLOCK_PX)


static func load_default() -> MapTownZone:
	if _cached == null:
		_cached = from_map()
	return _cached


#Drops the cached zone so the next load_default builds it again (after a bake).
static func reset() -> void:
	_cached = null


#Owner byte b -> 1 when settlements.json row b - 1 is a city or capital.
static func city_table(records: Array) -> PackedByteArray:
	var t: PackedByteArray = PackedByteArray()
	t.resize(256)
	for b: int in range(1, 256):
		var i: int = MapSettlements.index_from_pick(b)
		if i < records.size() and records[i] is Dictionary:
			t[b] = 1 if MapClimate.CITY_KINDS.has(String((records[i] as Dictionary).get("kind", ""))) else 0
	return t


#The zone of the baked map: the gap grid at baked_path when it loads, else a build from the raw block grids.
static func from_map(baked_path: String = BAKED_PATH) -> MapTownZone:
	var z: MapTownZone = from_baked(baked_path)
	return z if z != null else build_from_map()


#The zone held by a gap grid image written by to_image; null when the file is missing, is not an L8 image, or its size
#differs from the block grid (MapConst.BLOCKS_X by BLOCKS_Y) or its cap from CAP_BLOCKS.
static func from_baked(path: String) -> MapTownZone:
	var t0: int = Time.get_ticks_msec()
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not (res is Image):
		return null
	var img: Image = res
	if img.get_format() != Image.FORMAT_L8 or img.is_empty() or int(img.get_meta(META_CAP, -1)) != CAP_BLOCKS:
		return null
	if img.get_width() != MapConst.BLOCKS_X or img.get_height() != MapConst.BLOCKS_Y:
		return null
	var z: MapTownZone = MapTownZone.new()
	z.width = img.get_width()
	z.height = img.get_height()
	z._gap = img.get_data()
	z.element_count = int(img.get_meta(META_ELEMENTS, 0))
	z.fort_count = int(img.get_meta(META_FORT, 0))
	z.baked = true
	z.load_ms = Time.get_ticks_msec() - t0
	return z


#The gap grid as an L8 image with the cap and counts as metadata, the form the baker writes.
func to_image() -> Image:
	var img: Image = Image.create_from_data(width, height, false, Image.FORMAT_L8, _gap)
	img.set_meta(META_CAP, CAP_BLOCKS)
	img.set_meta(META_ELEMENTS, element_count)
	img.set_meta(META_FORT, fort_count)
	return img


#One byte per block: the chessboard gap to the nearest element, 0 on an element, FAR where no element is near.
func gap_grid() -> PackedByteArray:
	return _gap


#The zone built from the baked occupancy, settle_owner, fort_occ and settlements files; empty (every point INF) when a
#grid is missing.
static func build_from_map() -> MapTownZone:
	var t0: int = Time.get_ticks_msec()
	var grids: Array[PackedByteArray] = []
	var size: Vector2i = Vector2i.ZERO
	for key: StringName in [OCC_FILE, OWNER_FILE, FORT_FILE]:
		var img: Image = MapData.baked_image(key)
		if img == null or (size != Vector2i.ZERO and img.get_size() != size):
			return build(PackedByteArray(), PackedByteArray(), PackedByteArray(), 0, 0, PackedByteArray())
		size = img.get_size()
		grids.append(img.get_data())
	var parsed: Variant = MapData.read_json(MapData.BAKED_DIR + MapSettlements.JSON_FILE)
	var rows: Array = (parsed as Dictionary).get("settlements", []) if parsed is Dictionary else []
	var t1: int = Time.get_ticks_msec()
	var out: MapTownZone = build(grids[0], grids[1], grids[2], size.x, size.y, city_table(rows))
	out.load_ms = t1 - t0
	out.pass_ms = Time.get_ticks_msec() - t1
	return out


#Grids are width * height block bytes; a fort grid of the wrong size reads as no fort ground. city maps an owner byte to
#1 for a city or capital.
static func build(occ: PackedByteArray, owner: PackedByteArray, fort: PackedByteArray, bw: int, bh: int,
		city: PackedByteArray) -> MapTownZone:
	var z: MapTownZone = MapTownZone.new()
	var n: int = bw * bh
	if n <= 0 or occ.size() != n or owner.size() != n or city.size() < 256:
		return z
	z.width = bw
	z.height = bh
	z._owner = owner
	var has_fort: bool = fort.size() == n
	z._gap.resize(n)
	z._gap.fill(FAR)
	var tw: int = ceili(float(bw) / float(TILE))
	var th: int = ceili(float(bh) / float(TILE))
	var hot: PackedByteArray = z._owner_tiles(owner, city, tw, th)
	var pad: PackedByteArray = PackedByteArray()
	pad.resize(tw * th)
	for ty: int in th:
		for tx: int in tw:
			if hot[ty * tw + tx] == 0:
				continue
			for yy: int in range(maxi(ty - 1, 0), mini(ty + 2, th)):
				for xx: int in range(maxi(tx - 1, 0), mini(tx + 2, tw)):
					pad[yy * tw + xx] = 1
	var spans: Array[PackedInt32Array] = []
	for ty: int in th:
		spans.append(_tile_spans(hot, ty, tw, bw))
	for y: int in bh:
		var row: int = y * bw
		var sp: PackedInt32Array = spans[_tile_row(y)]
		for k: int in range(0, sp.size(), 2):
			for j: int in range(row + sp[k], row + sp[k + 1]):
				if city[owner[j]] == 0:
					continue
				var o: int = occ[j]
				var on_fort: bool = has_fort and fort[j] != 0
				if o == WalkGround.OCC_BUILDING or o == WalkGround.OCC_STREET or on_fort:
					z._gap[j] = 0
					z.element_count += 1
					if on_fort:
						z.fort_count += 1
	var pad_spans: Array[PackedInt32Array] = []
	for ty: int in th:
		pad_spans.append(_tile_spans(pad, ty, tw, bw))
	z._chessboard(pad_spans)
	return z


#Tiles holding an owner byte the city table marks; rows with no owner byte at all are skipped natively.
func _owner_tiles(owner: PackedByteArray, city: PackedByteArray, tw: int, th: int) -> PackedByteArray:
	var hot: PackedByteArray = PackedByteArray()
	hot.resize(tw * th)
	for y: int in height:
		var a: int = y * width
		var line: PackedByteArray = owner.slice(a, a + width)
		if line.count(0) == width:
			continue
		var ty: int = _tile_row(y)
		for tx: int in tw:
			if hot[ty * tw + tx] != 0:
				continue
			var x0: int = tx * TILE
			var x1: int = mini(x0 + TILE, width)
			var cell: PackedByteArray = line.slice(x0, x1)
			if cell.count(0) == x1 - x0:
				continue
			for b: int in cell:
				if city[b] != 0:
					hot[ty * tw + tx] = 1
					break
	return hot


#[x_from, x_to) block runs of the marked tiles of tile row ty.
static func _tile_spans(tiles: PackedByteArray, ty: int, tw: int, width: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var tx: int = 0
	while tx < tw:
		if tiles[ty * tw + tx] == 0:
			tx += 1
			continue
		var a: int = tx
		while tx < tw and tiles[ty * tw + tx] != 0:
			tx += 1
		out.append(a * TILE)
		out.append(mini(tx * TILE, width))
	return out


#Two raster passes of the 8 neighbour unit chamfer, exact chessboard gaps within the padded tiles; capped at FAR.
func _chessboard(spans: Array[PackedInt32Array]) -> void:
	var w: int = width
	for y: int in height:
		var sp: PackedInt32Array = spans[_tile_row(y)]
		var up: bool = y > 0
		for k: int in range(0, sp.size(), 2):
			for x: int in range(sp[k], sp[k + 1]):
				var j: int = y * w + x
				var g: int = _gap[j]
				if g == 0:
					continue
				if x > 0:
					g = mini(g, _gap[j - 1] + 1)
				if up:
					g = mini(g, _gap[j - w] + 1)
					if x > 0:
						g = mini(g, _gap[j - w - 1] + 1)
					if x < w - 1:
						g = mini(g, _gap[j - w + 1] + 1)
				_gap[j] = mini(g, FAR)
	for y: int in range(height - 1, -1, -1):
		var sp: PackedInt32Array = spans[_tile_row(y)]
		var down: bool = y < height - 1
		for k: int in range(sp.size() - 2, -1, -2):
			for x: int in range(sp[k + 1] - 1, sp[k] - 1, -1):
				var j: int = y * w + x
				var g: int = _gap[j]
				if g == 0:
					continue
				if x < w - 1:
					g = mini(g, _gap[j + 1] + 1)
				if down:
					g = mini(g, _gap[j + w] + 1)
					if x > 0:
						g = mini(g, _gap[j + w - 1] + 1)
					if x < w - 1:
						g = mini(g, _gap[j + w + 1] + 1)
				_gap[j] = mini(g, FAR)


static func _tile_row(y: int) -> int:
	return floori(float(y) / float(TILE))


#Chessboard block gap of block (bx, by) to the nearest element block, FAR past the cap or off the grid.
func gap_blocks(bx: int, by: int) -> int:
	if bx < 0 or by < 0 or bx >= width or by >= height:
		return FAR
	var g: int = _gap[by * width + bx]
	return g if g <= CAP_BLOCKS else FAR


#Exact image px distance from p to the nearest element block rectangle, 0 inside one; INF past the cap (CAP_BLOCKS * BLOCK_PX).
func dist_px(p: Vector2) -> float:
	return _block_px(p, _nearest(p))


#Settlement index (settlements.json row) of the owner of the element block nearest p, -1 when p is outside the zone.
func owner_at(p: Vector2) -> int:
	var at: int = _nearest(p)
	return _owner_of(at) if _block_px(p, at) <= ZONE_PX else -1


#Settlement index of the owner byte of block at, -1 for -1 or without an owner grid.
func _owner_of(at: int) -> int:
	var own: PackedByteArray = _owner_grid()
	return MapSettlements.index_from_pick(own[at]) if at >= 0 and at < own.size() else -1


#True when element blocks a and b have one owner, so a band stretch between them may join their zone runs.
func _same_owner(a: int, b: int) -> bool:
	var o: int = _owner_of(a)
	return o >= 0 and o == _owner_of(b)


#True when zone points a and b lie nearest element blocks of one owner, so a band stretch between them joins their runs.
func joins(a: Vector2, b: Vector2) -> bool:
	return _same_owner(_nearest(a), _nearest(b))


#Image px distance from p to the rectangle of element block at, INF for -1 or past the cap.
func _block_px(p: Vector2, at: int) -> float:
	if at < 0:
		return INF
	var s: float = float(MapConst.BLOCK_PX)
	var x: int = at % width
	var y: int = at / width
	var dx: float = maxf(maxf(float(x) * s - p.x, 0.0), p.x - float(x + 1) * s)
	var dy: float = maxf(maxf(float(y) * s - p.y, 0.0), p.y - float(y + 1) * s)
	var d: float = sqrt(dx * dx + dy * dy)
	return d if d <= _cap_px else INF


#Block index of the element block nearest p, -1 when none lies within the scan reach.
func _nearest(p: Vector2) -> int:
	var s: float = float(MapConst.BLOCK_PX)
	var bx: int = floori(p.x / s)
	var by: int = floori(p.y / s)
	var near: int = -1
	if width <= 0 or height <= 0:
		return near
	var reach: int = CAP_BLOCKS + 1
	var g: int = _gap[clampi(by, 0, height - 1) * width + clampi(bx, 0, width - 1)]
	if g > reach:
		return near
	var off: bool = bx < 0 or by < 0 or bx >= width or by >= height
	var r: int = reach if off else mini(reach, ceili(float(g) * sqrt(2.0)) + 1)
	var best: float = INF
	for y: int in range(maxi(by - r, 0), mini(by + r + 1, height)):
		var dy: float = maxf(maxf(float(y) * s - p.y, 0.0), p.y - float(y + 1) * s)
		if dy * dy >= best:
			continue
		var row: int = y * width
		for x: int in range(maxi(bx - r, 0), mini(bx + r + 1, width)):
			if _gap[row + x] != 0:
				continue
			var dx: float = maxf(maxf(float(x) * s - p.x, 0.0), p.x - float(x + 1) * s)
			if dx * dx + dy * dy < best:
				best = dx * dx + dy * dy
				near = row + x
	return near


func _owner_grid() -> PackedByteArray:
	if _owner.is_empty() and not _owner_read:
		_owner_read = true
		var img: Image = MapData.baked_image(OWNER_FILE)
		if img != null and img.get_width() == width and img.get_height() == height:
			_owner = img.get_data()
	return _owner


func zone(p: Vector2) -> bool:
	return dist_px(p) <= ZONE_PX


func band(p: Vector2) -> bool:
	var d: float = dist_px(p)
	return d > ZONE_PX and d <= BAND_PX


func wide_band(p: Vector2) -> bool:
	var d: float = dist_px(p)
	return d > ZONE_PX and d <= WIDE_BAND_PX


#[w_from, w_to] runs of the path inside the zone, walked at 1 px steps with w interpolated along each segment. A stretch
#between two zone runs whose samples all stay within BAND_PX joins them into one run when the last zone sample before it
#and the first one after it lie nearest element blocks of one owner (owner_at).
func zone_spans(pts: PackedVector2Array, w: PackedFloat32Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var start: float = NAN
	var last: float = 0.0
	var last_at: int = -1
	var gap: bool = false
	for s: Vector3 in _walk(pts, w):
		var p: Vector2 = Vector2(s.x, s.y)
		var at: int = _nearest(p)
		var d: float = _block_px(p, at)
		if d <= ZONE_PX:
			if gap and not _same_owner(last_at, at):
				out.append(Vector2(start, last))
				start = NAN
			if is_nan(start):
				start = s.z
			last = s.z
			last_at = at
			gap = false
		elif not is_nan(start) and d > BAND_PX:
			out.append(Vector2(start, last))
			start = NAN
			gap = false
		elif not is_nan(start):
			gap = true
	if not is_nan(start):
		out.append(Vector2(start, last))
	return out


#End of the zone run of spans that holds w (closed at both ends), total when that run ends within EXIT_SNAP of it; w
#when no run holds w.
static func zone_exit(spans: PackedVector2Array, w: float, total: float) -> float:
	var s: Vector2 = _run_of(spans, w)
	if is_nan(s.x):
		return w
	return total if total - s.y <= EXIT_SNAP else maxf(s.y, w)


#True when w lies in a zone run of spans, closed at both ends within EXIT_EPS.
static func in_run(spans: PackedVector2Array, w: float) -> bool:
	return not is_nan(_run_of(spans, w).x)


#spans widened outward to the 1 / per_unit grid: each start floored and each end ceiled, as a stored halt w lies on it.
static func snap_out(spans: PackedVector2Array, per_unit: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for s: Vector2 in spans:
		out.append(Vector2(floorf(s.x * per_unit) / per_unit, ceilf(s.y * per_unit) / per_unit))
	return out


static func _run_of(spans: PackedVector2Array, w: float) -> Vector2:
	for s: Vector2 in spans:
		if w >= s.x - EXIT_EPS and w <= s.y + EXIT_EPS:
			return s
	return Vector2(NAN, NAN)


#[w entering the band, w of the first zone point] for each run of band points (over ZONE_PX, up to BAND_PX) that is
#followed directly by a zone point; a band run that leaves without reaching the zone gives no span, and a band run
#that follows a zone point without passing BAND_PX gives one only when the zone points on its two sides have different
#owners, since zone_spans joins the runs of one owner across it.
func approach_spans(pts: PackedVector2Array, w: PackedFloat32Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var start: float = NAN
	var from: float = NAN
	var joined: bool = false
	var last_at: int = -1
	for s: Vector3 in _walk(pts, w):
		var p: Vector2 = Vector2(s.x, s.y)
		var at: int = _nearest(p)
		var d: float = _block_px(p, at)
		if d <= ZONE_PX:
			if not is_nan(start):
				out.append(Vector2(start, s.z))
			elif not is_nan(from) and not _same_owner(last_at, at):
				out.append(Vector2(from, s.z))
			start = NAN
			from = NAN
			joined = true
			last_at = at
			continue
		joined = joined and d <= BAND_PX
		if d > BAND_PX:
			start = NAN
			from = NAN
		elif joined:
			from = s.z if is_nan(from) else from
		elif is_nan(start):
			start = s.z
	return out


#Path samples (x, y, w) at steps of at most 1 px, both ends of every segment included once.
static func _walk(pts: PackedVector2Array, w: PackedFloat32Array) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if pts.is_empty() or w.size() != pts.size():
		return out
	out.append(Vector3(pts[0].x, pts[0].y, w[0]))
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var steps: int = maxi(1, ceili(a.distance_to(b)))
		for k: int in range(1, steps + 1):
			var t: float = float(k) / float(steps)
			var q: Vector2 = a.lerp(b, t)
			out.append(Vector3(q.x, q.y, lerpf(w[i - 1], w[i], t)))
	return out
