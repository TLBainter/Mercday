@tool
class_name MapAirLandings extends RefCounted
#Baked air landings (Baked/air_landings.json), one set keyed SET_ALL over the no-fly nations: a free mask of
#run-length rows over image px, the landings (one per free dock, see MapDocks) with their free component and foot
#reach flag, the free-region contour vertices and their visibility graph (each pair once), and one visibility row per
#landing. Number lists are unsigned varints in base64. clear() samples the line every STEP_PX and skips the all-free
#tile boxes around a sample.

const FILE: String = "air_landings.json"
const SET_ALL: String = "all"
const STEP_PX: float = 0.5
const TILE_PX: int = 8
const TILE_SHIFT: int = 3
#Samples next to the far end are tested first, so a line that leaves the free region there stops early.
const END_SAMPLES: int = 4
#Distance in px a jump stays short of the edge of a free box.
const BOX_GUARD_PX: float = 0.01

var _sets: Dictionary = {}


#One avoided set: the free mask and its components, the landings and the visibility data.
class AirSet extends RefCounted:
	var origin: Vector2i = Vector2i.ZERO
	var size: Vector2i = Vector2i.ZERO
	var cells: PackedByteArray = PackedByteArray()
	var runs: Array[PackedInt32Array] = []
	var run_comp: Array[PackedInt32Array] = []
	var comps: int = 0
	var tiles: PackedByteArray = PackedByteArray()
	var tw: int = 0
	var th: int = 0
	var vertices: PackedVector2Array = PackedVector2Array()
	var vertex_comp: PackedInt32Array = PackedInt32Array()
	var vertex_reach: PackedByteArray = PackedByteArray()
	var adj: Array[PackedInt32Array] = []
	var landings: Array[Dictionary] = []
	var rows: Array[PackedInt32Array] = []

	#True when the image px point p lies on a free mask cell.
	func free_at(p: Vector2) -> bool:
		var x: int = floori(p.x) - origin.x
		var y: int = floori(p.y) - origin.y
		return x >= 0 and y >= 0 and x < size.x and y < size.y and cells[y * size.x + x] != 0

	#Free component of the image px point p, or -1 off the free mask.
	func comp_at(p: Vector2) -> int:
		var x: int = floori(p.x) - origin.x
		var y: int = floori(p.y) - origin.y
		if x < 0 or y < 0 or x >= size.x or y >= size.y:
			return -1
		var row: PackedInt32Array = runs[y]
		for i: int in range(0, row.size(), 2):
			if x < row[i]:
				return -1
			if x < row[i + 1]:
				return run_comp[y][i >> 1]
		return -1

	#True when every sample of the image px line a..b taken every STEP_PX lies on a free mask cell.
	func clear(a: Vector2, b: Vector2) -> bool:
		var p: Vector2 = a - Vector2(origin)
		var q: Vector2 = b - Vector2(origin)
		var span: float = p.distance_to(q)
		var n: int = maxi(1, ceili(span / STEP_PX))
		for e: int in range(n, maxi(-1, n - END_SAMPLES - 1), -1):
			if not _free_local(p.lerp(q, float(e) / n)):
				return false
		var sx: int = size.x
		var sy: int = size.y
		var tl: PackedByteArray = tiles
		var cl: PackedByteArray = cells
		var w: int = tw
		var d: Vector2 = q - p
		var guard: float = BOX_GUARD_PX / maxf(span, 1e-6)
		var k: int = 0
		while k <= n:
			var c: Vector2 = p.lerp(q, float(k) / n)
			var x: int = floori(c.x)
			var y: int = floori(c.y)
			if x < 0 or y < 0 or x >= sx or y >= sy:
				return false
			var tx: int = x >> TILE_SHIFT
			var ty: int = y >> TILE_SHIFT
			var r: int = tl[ty * w + tx]
			if r == 0:
				if cl[y * sx + x] == 0:
					return false
				k += 1
				continue
			var lo: Vector2 = Vector2((tx - r + 1) * TILE_PX, (ty - r + 1) * TILE_PX)
			var hi: Vector2 = Vector2((tx + r) * TILE_PX, (ty + r) * TILE_PX)
			var s: float = INF
			if d.x > 0.0:
				s = (hi.x - p.x) / d.x
			elif d.x < 0.0:
				s = (lo.x - p.x) / d.x
			if d.y > 0.0:
				s = minf(s, (hi.y - p.y) / d.y)
			elif d.y < 0.0:
				s = minf(s, (lo.y - p.y) / d.y)
			k = maxi(k + 1, floori((s - guard) * n))
		return true

	func _free_local(c: Vector2) -> bool:
		var x: int = floori(c.x)
		var y: int = floori(c.y)
		return x >= 0 and y >= 0 and x < size.x and y < size.y and cells[y * size.x + x] != 0

	#Indices of the contour vertices the image px point p sees, ascending; empty when p is off the free mask.
	func row_of(p: Vector2) -> PackedInt32Array:
		var out: PackedInt32Array = PackedInt32Array()
		var c: int = comp_at(p)
		if c < 0:
			return out
		var verts: PackedVector2Array = vertices
		var vc: PackedInt32Array = vertex_comp
		for i: int in verts.size():
			if vc[i] == c and clear(p, verts[i]):
				out.append(i)
		return out


#The baked landings, or null when the file is missing or unreadable.
static func load_baked(path: String = MapData.BAKED_DIR + FILE) -> MapAirLandings:
	var doc: Variant = MapData.read_json(path)
	if not (doc is Dictionary) or not ((doc as Dictionary).get("sets", null) is Dictionary):
		return null
	var out: MapAirLandings = MapAirLandings.new()
	var sets: Dictionary = (doc as Dictionary)["sets"]
	for key: Variant in sets:
		out._sets[String(key)] = decode_set(sets[key] as Dictionary)
	return out


#Set key for a hall in any home nation: SET_ALL, the one set every hall flies over.
func set_key(_home_nation: int) -> String:
	return SET_ALL


func has_set(key: String) -> bool:
	return _sets.has(key)


func air_set(key: String) -> AirSet:
	return _sets.get(key, null) as AirSet


#Landings of a set: {kind, pos (image px), comp, reach, ref}; kind is dock and ref the settlement id of the dock.
func landings(key: String) -> Array[Dictionary]:
	var s: AirSet = air_set(key)
	var none: Array[Dictionary] = []
	return s.landings if s != null else none


#True when the image px line a..b stays on free mask cells of the set.
func clear(key: String, a: Vector2, b: Vector2) -> bool:
	var s: AirSet = air_set(key)
	return s != null and s.clear(a, b)


#Free component of the image px point p, or -1 off the free mask.
func component(key: String, p: Vector2) -> int:
	var s: AirSet = air_set(key)
	return s.comp_at(p) if s != null else -1


#Contour vertices seen from a hall at image px p, ascending.
func hall_row(key: String, p: Vector2) -> PackedInt32Array:
	var s: AirSet = air_set(key)
	return s.row_of(p) if s != null else PackedInt32Array()


#Visibility row of landing i: the contour vertices it sees.
func landing_row(key: String, i: int) -> PackedInt32Array:
	var s: AirSet = air_set(key)
	if s == null or i < 0 or i >= s.landings.size():
		return PackedInt32Array()
	return s.rows[i]


#Shortest air path in image px from a to b over the vertex graph of the set: [a, b] when the line is clear, empty when
#either end is off the free mask or no path joins them.
func air_path(key: String, a: Vector2, b: Vector2) -> PackedVector2Array:
	var s: AirSet = air_set(key)
	if s == null or not s.free_at(a) or not s.free_at(b) or s.comp_at(a) != s.comp_at(b):
		return PackedVector2Array()
	if s.clear(a, b):
		return PackedVector2Array([a, b])
	return path_over(s, a, s.row_of(a), b, s.row_of(b))


#Shortest path from a to b where a sees the vertices of row_a and b those of row_b; empty when none joins them.
static func path_over(s: AirSet, a: Vector2, row_a: PackedInt32Array, b: Vector2,
		row_b: PackedInt32Array) -> PackedVector2Array:
	var nv: int = s.vertices.size()
	var dist: PackedFloat64Array = PackedFloat64Array()
	dist.resize(nv + 1)
	dist.fill(INF)
	var par: PackedInt32Array = PackedInt32Array()
	par.resize(nv + 1)
	par.fill(-1)
	var goal: PackedFloat64Array = PackedFloat64Array()
	goal.resize(nv)
	goal.fill(INF)
	for v: int in row_b:
		goal[v] = s.vertices[v].distance_to(b)
	var heap: RouteHeap = RouteHeap.new()
	for v: int in row_a:
		dist[v] = a.distance_to(s.vertices[v])
		par[v] = -1
		heap.push(dist[v], v)
	var done: PackedByteArray = PackedByteArray()
	done.resize(nv)
	while not heap.is_empty():
		var u: int = heap.pop()
		if u == nv:
			break
		if done[u] != 0:
			continue
		done[u] = 1
		if not is_inf(goal[u]) and dist[u] + goal[u] < dist[nv]:
			dist[nv] = dist[u] + goal[u]
			par[nv] = u
			heap.push(dist[nv], nv)
		for v: int in s.adj[u]:
			var w: float = dist[u] + s.vertices[u].distance_to(s.vertices[v])
			if w < dist[v]:
				dist[v] = w
				par[v] = u
				heap.push(w, v)
	if par[nv] < 0:
		return PackedVector2Array()
	var chain: PackedVector2Array = PackedVector2Array([b])
	var at: int = par[nv]
	while at >= 0:
		chain.append(s.vertices[at])
		at = par[at]
	chain.append(a)
	chain.reverse()
	return chain


#An AirSet over the free runs of each mask row (x0, x1 pairs in mask px), with components and the tile boxes.
static func mask_set(origin: Vector2i, size: Vector2i, runs: Array[PackedInt32Array]) -> AirSet:
	var s: AirSet = AirSet.new()
	s.origin = origin
	s.size = size
	s.runs = runs
	var img: Image = Image.create(size.x, size.y, false, Image.FORMAT_L8)
	for y: int in runs.size():
		var row: PackedInt32Array = runs[y]
		for i: int in range(0, row.size(), 2):
			img.fill_rect(Rect2i(row[i], y, row[i + 1] - row[i], 1), Color.WHITE)
	s.cells = img.get_data()
	_label(s)
	_tile_boxes(s)
	return s


#8-connected components of the free runs, numbered in row-major order of their first run.
static func _label(s: AirSet) -> void:
	var base: PackedInt32Array = PackedInt32Array()
	var total: int = 0
	for row: PackedInt32Array in s.runs:
		base.append(total)
		total += row.size() >> 1
	var up: PackedInt32Array = PackedInt32Array()
	up.resize(total)
	for i: int in total:
		up[i] = i
	for y: int in range(1, s.runs.size()):
		var a: PackedInt32Array = s.runs[y - 1]
		var b: PackedInt32Array = s.runs[y]
		var i: int = 0
		var j: int = 0
		while i < a.size() and j < b.size():
			if a[i] <= b[j + 1] and b[j] <= a[i + 1]:
				_join(up, base[y - 1] + (i >> 1), base[y] + (j >> 1))
			if a[i + 1] < b[j + 1]:
				i += 2
			else:
				j += 2
	var ids: Dictionary = {}
	s.run_comp.clear()
	for y: int in s.runs.size():
		var out: PackedInt32Array = PackedInt32Array()
		for r: int in s.runs[y].size() >> 1:
			var root: int = _find(up, base[y] + r)
			if not ids.has(root):
				ids[root] = ids.size()
			out.append(int(ids[root]))
		s.run_comp.append(out)
	s.comps = ids.size()


static func _find(up: PackedInt32Array, i: int) -> int:
	var r: int = i
	while up[r] != r:
		r = up[r]
	while up[i] != r:
		var n: int = up[i]
		up[i] = r
		i = n
	return r


static func _join(up: PackedInt32Array, a: int, b: int) -> void:
	var ra: int = _find(up, a)
	var rb: int = _find(up, b)
	if ra != rb:
		up[maxi(ra, rb)] = mini(ra, rb)


#Per tile the Chebyshev distance in tiles to the nearest tile holding a blocked cell (the mask edge counts as one),
#capped at 255: a tile at distance r is the centre of a free box of 2r - 1 tiles a side.
static func _tile_boxes(s: AirSet) -> void:
	s.tw = (s.size.x + TILE_PX - 1) >> TILE_SHIFT
	s.th = (s.size.y + TILE_PX - 1) >> TILE_SHIFT
	var tw: int = s.tw
	var th: int = s.th
	var d: PackedInt32Array = PackedInt32Array()
	d.resize(tw * th)
	for ty: int in th:
		for tx: int in tw:
			d[ty * tw + tx] = mini(mini(tx + 1, tw - tx), mini(ty + 1, th - ty))
	for y: int in s.size.y:
		var row: PackedInt32Array = s.runs[y]
		var x: int = 0
		var off: int = (y >> TILE_SHIFT) * tw
		for i: int in range(0, row.size() + 1, 2):
			var end: int = row[i] if i < row.size() else s.size.x
			for t: int in range(x >> TILE_SHIFT, ((end - 1) >> TILE_SHIFT) + 1 if end > x else x >> TILE_SHIFT):
				d[off + t] = 0
			if i < row.size():
				x = row[i + 1]
	if (s.size.x & (TILE_PX - 1)) != 0 or (s.size.y & (TILE_PX - 1)) != 0:
		for ty: int in th:
			for tx: int in tw:
				if (tx + 1) * TILE_PX > s.size.x or (ty + 1) * TILE_PX > s.size.y:
					d[ty * tw + tx] = 0
	for ty: int in th:
		for tx: int in tw:
			var j: int = ty * tw + tx
			var v: int = d[j]
			if tx > 0:
				v = mini(v, d[j - 1] + 1)
			if ty > 0:
				v = mini(v, d[j - tw] + 1)
				if tx > 0:
					v = mini(v, d[j - tw - 1] + 1)
				if tx < tw - 1:
					v = mini(v, d[j - tw + 1] + 1)
			d[j] = v
	for ty: int in range(th - 1, -1, -1):
		for tx: int in range(tw - 1, -1, -1):
			var j: int = ty * tw + tx
			var v: int = d[j]
			if tx < tw - 1:
				v = mini(v, d[j + 1] + 1)
			if ty < th - 1:
				v = mini(v, d[j + tw] + 1)
				if tx < tw - 1:
					v = mini(v, d[j + tw + 1] + 1)
				if tx > 0:
					v = mini(v, d[j + tw - 1] + 1)
			d[j] = v
	s.tiles.resize(tw * th)
	for j: int in d.size():
		s.tiles[j] = mini(d[j], 255)


#An AirSet from one stored set of the file.
static func decode_set(doc: Dictionary) -> AirSet:
	var org: Array = doc.get("origin", [0, 0])
	var dim: Array = doc.get("size", [0, 0])
	var size: Vector2i = Vector2i(int(dim[0]), int(dim[1]))
	var flat: PackedInt32Array = unpack(String(doc.get("mask", "")))
	var runs: Array[PackedInt32Array] = []
	var at: int = 0
	for y: int in size.y:
		var row: PackedInt32Array = PackedInt32Array()
		var count: int = flat[at] if at < flat.size() else 0
		at += 1
		var x: int = 0
		for r: int in count:
			x += flat[at]
			row.append(x)
			x += flat[at + 1]
			row.append(x)
			at += 2
		runs.append(row)
	var s: AirSet = mask_set(Vector2i(int(org[0]), int(org[1])), size, runs)
	var xy: PackedInt32Array = unpack(String(doc.get("vertices", "")))
	for i: int in range(0, xy.size() - 1, 2):
		s.vertices.append(Vector2(s.origin) + Vector2(xy[i] + 0.5, xy[i + 1] + 0.5))
	s.vertex_comp = unpack(String(doc.get("vertex_comp", "")))
	var reach: PackedInt32Array = unpack(String(doc.get("vertex_reach", "")))
	for v: int in reach:
		s.vertex_reach.append(v)
	var upper: Array[PackedInt32Array] = unpack_rows(String(doc.get("graph", "")), s.vertices.size())
	var lower: Array[Array] = []
	for i: int in upper.size():
		lower.append([])
	for i: int in upper.size():
		for j: int in upper[i]:
			lower[j].append(i)
	for i: int in upper.size():
		var row: PackedInt32Array = PackedInt32Array(lower[i])
		row.append_array(upper[i])
		s.adj.append(row)
	for row: Variant in doc.get("landings", []):
		var a: Array = row
		s.landings.append({"kind": String(a[0]), "pos": Vector2(float(a[1]), float(a[2])), "comp": int(a[3]),
			"reach": int(a[4]) != 0, "ref": String(a[5])})
	s.rows = unpack_rows(String(doc.get("rows", "")), s.landings.size())
	return s


#Rows of ascending indices stored as a count and the gaps between them, the first counted from -1.
static func unpack_rows(text: String, count: int) -> Array[PackedInt32Array]:
	var flat: PackedInt32Array = unpack(text)
	var out: Array[PackedInt32Array] = []
	var at: int = 0
	for i: int in count:
		var row: PackedInt32Array = PackedInt32Array()
		var n: int = flat[at] if at < flat.size() else 0
		at += 1
		var v: int = -1
		for k: int in n:
			v += flat[at] + 1
			row.append(v)
			at += 1
		out.append(row)
	return out


#Rows packed for unpack_rows: each row ascending.
static func pack_rows(rows: Array[PackedInt32Array]) -> String:
	var flat: PackedInt32Array = PackedInt32Array()
	for row: PackedInt32Array in rows:
		flat.append(row.size())
		var v: int = -1
		for x: int in row:
			flat.append(x - v - 1)
			v = x
	return pack(flat)


#Non-negative ints as unsigned LEB128 varints in base64.
static func pack(values: PackedInt32Array) -> String:
	var b: PackedByteArray = PackedByteArray()
	for v: int in values:
		var x: int = v
		while x >= 0x80:
			b.append((x & 0x7F) | 0x80)
			x >>= 7
		b.append(x)
	return Marshalls.raw_to_base64(b)


static func unpack(text: String) -> PackedInt32Array:
	var b: PackedByteArray = Marshalls.base64_to_raw(text)
	var out: PackedInt32Array = PackedInt32Array()
	var x: int = 0
	var shift: int = 0
	for c: int in b:
		x |= (c & 0x7F) << shift
		if c < 0x80:
			out.append(x)
			x = 0
			shift = 0
		else:
			shift += 7
	return out
