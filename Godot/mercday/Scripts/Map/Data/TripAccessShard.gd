class_name TripAccessShard extends Resource

#Rows of one part of the trip access table (TripAccess), with the layout and route md5 header of the table. A row names
#its anchors by their index in the anchors of the table, so every read and write takes those anchors. A walk is stored
#coded: its first block, the costs of its two end stubs and one byte per block step (direction and cost class); its end
#points are the anchor and the node or anchor of its row, and its points and running costs are rebuilt on read with the
#same float additions as the search. A walk that does not rebuild exactly is stored raw.

const DIR_BITS: int = TripAccess.DIR_BITS
const DIR_MASK: int = TripAccess.DIR_MASK
const PX: int = MapConst.BLOCK_PX
#Pixel offset of a step to the next block centre, by direction index of TripAccess.STEP_DIRS.
const STEP_PX: Array[Vector2] = [Vector2(PX, 0), Vector2(PX, PX), Vector2(0, PX), Vector2(-PX, PX), Vector2(-PX, 0),
	Vector2(-PX, -PX), Vector2(0, -PX), Vector2(PX, -PX)]

@export var layout: int = TripAccess.LAYOUT
@export var net_md5: String = ""
@export var cuts_md5: String = ""
#Per row: anchor index, node id (entry) or anchor index (pair), flags, minutes, index of its walk among the coded walks
#(RAW clear) or the raw walks (RAW set).
@export var heads: PackedInt32Array = PackedInt32Array()
#Per row: km, cost, then the FootCost.PARTS km in order; a part is present when its flag bit is set.
@export var nums: PackedFloat64Array = PackedFloat64Array()
#Per row: the first and the last block of its window, each x | y << 16 (x and y up to 0x7FFF).
@export var wins: PackedInt32Array = PackedInt32Array()
#Per coded walk: its first block packed as in wins, the end of its bytes in steps, its head and tail stub costs.
@export var firsts: PackedInt32Array = PackedInt32Array()
@export var step_ends: PackedInt32Array = PackedInt32Array()
@export var stubs: PackedFloat64Array = PackedFloat64Array()
@export var steps: PackedByteArray = PackedByteArray()
#Cost of a block step by cost class.
@export var costs: PackedFloat64Array = PackedFloat64Array()
#Per raw walk: the end of its points in pts and w.
@export var raw_ends: PackedInt32Array = PackedInt32Array()
@export var pts: PackedVector2Array = PackedVector2Array()
@export var w: PackedFloat32Array = PackedFloat32Array()

var _row_of: Dictionary = {}
var _class_of: Dictionary = {}
#costs padded with NAN to TripAccess.CLASSES entries, rebuilt when costs grows: a step of a class past costs sums to NAN.
var _vals: PackedFloat64Array = PackedFloat64Array()
var _vals_of: int = -1


#True when the header matches md5 and the arrays agree: every walk index and anchor index in range for anchor_count
#anchors, at most TripAccess.CLASSES cost classes.
func fits(md5: PackedStringArray, anchor_count: int) -> bool:
	return layout == TripAccess.LAYOUT and md5.size() == 2 and net_md5 != "" and net_md5 == md5[0] and cuts_md5 == md5[1] \
		and heads.size() == TripAccess.HEAD * row_count() and nums.size() == TripAccess.NUMS * row_count() \
		and wins.size() == 2 * row_count() and step_ends.size() == firsts.size() and stubs.size() == 2 * firsts.size() \
		and costs.size() <= TripAccess.CLASSES and w.size() == pts.size() and TripAccess.rising(step_ends, steps.size()) \
		and TripAccess.rising(raw_ends, pts.size()) and _rows_fit(anchor_count)


func _rows_fit(anchor_count: int) -> bool:
	for r: int in row_count():
		var h: int = r * TripAccess.HEAD
		var bits: int = heads[h + 2]
		if heads[h] < 0 or heads[h] >= anchor_count or ((bits & TripAccess.PAIR) != 0
				and (heads[h + 1] < 0 or heads[h + 1] >= anchor_count)):
			return false
		if (bits & TripAccess.WALKED) == 0:
			continue
		var at: int = heads[h + 4]
		if at < 0 or at >= (raw_ends.size() if (bits & TripAccess.RAW) != 0 else firsts.size()):
			return false
	return true


func stamp(md5: PackedStringArray) -> void:
	layout = TripAccess.LAYOUT
	net_md5 = md5[0]
	cuts_md5 = md5[1]


func row_count() -> int:
	@warning_ignore("integer_division")
	var n: int = heads.size() / TripAccess.HEAD
	return n


func pair_count() -> int:
	var n: int = 0
	for r: int in row_count():
		n += 1 if (heads[r * TripAccess.HEAD + 2] & TripAccess.PAIR) != 0 else 0
	return n


func raw_count() -> int:
	return raw_ends.size()


#Points of every walk of the shard.
func point_count() -> int:
	return pts.size() + steps.size() + 3 * firsts.size()


func row_anchor(r: int) -> int:
	return heads[r * TripAccess.HEAD]


func row_other(r: int) -> int:
	return heads[r * TripAccess.HEAD + 1]


func row_flags(r: int) -> int:
	return heads[r * TripAccess.HEAD + 2] & ~TripAccess.STORE_MASK


func row_minutes(r: int) -> int:
	return heads[r * TripAccess.HEAD + 3]


func row_nums(r: int) -> PackedFloat64Array:
	return nums.slice(r * TripAccess.NUMS, (r + 1) * TripAccess.NUMS)


func has_walk(r: int) -> bool:
	return (heads[r * TripAccess.HEAD + 2] & TripAccess.WALKED) != 0


func is_raw(r: int) -> bool:
	return (heads[r * TripAccess.HEAD + 2] & TripAccess.RAW) != 0


func walk_size(r: int) -> int:
	if not has_walk(r):
		return 0
	var at: int = heads[r * TripAccess.HEAD + 4]
	if is_raw(r):
		return raw_ends[at] - (raw_ends[at - 1] if at > 0 else 0)
	return step_ends[at] - (step_ends[at - 1] if at > 0 else 0) + 3


func window(r: int) -> Rect2i:
	var lo: Vector2i = _unpack(wins[2 * r])
	return Rect2i(lo, _unpack(wins[2 * r + 1]) - lo + Vector2i.ONE)


func gated(r: int) -> bool:
	return (heads[r * TripAccess.HEAD + 2] & TripAccess.GATED) != 0


#The row arrays by TripAccess.ROW_KEYS.
func row_arrays() -> Dictionary:
	var out: Dictionary = {}
	for key: String in TripAccess.ROW_KEYS:
		out[key] = get(key)
	return out


#Takes the row arrays of rows (as row_arrays gives them).
func set_row_arrays(rows: Dictionary) -> void:
	for key: String in TripAccess.ROW_KEYS:
		set(key, rows[key])
	_row_of.clear()
	_class_of.clear()
	_vals_of = -1


#Index of the row of anchor a and node or anchor b with the key bits of flags, -1 when none.
func row_of(a: int, b: int, flags: int) -> int:
	_index()
	return int(_row_of.get(Vector4i(a, b, flags & TripAccess.KEY_MASK, 0), -1))


#Stores leg (a RouteMeasure walk leg, empty for no walk) as the row of anchor a and node or anchor b, searched in the
#block window win; gated marks a window that holds a wall gate corridor block. The walk is coded when its points and
#running costs rebuild exactly from the stub and step costs of the walk ground with every gate closed, else raw.
func add_row(anchors: PackedVector2Array, a: int, b: int, flags: int, leg: Dictionary, win: Rect2i, gated_win: bool) -> void:
	_index()
	var parts: Dictionary = leg.get("parts", {})
	var bits: int = (flags & TripAccess.KEY_MASK) | (TripAccess.GATED if gated_win else 0)
	for k: int in FootCost.PARTS.size():
		bits |= (1 << (TripAccess.PART_SHIFT + k)) if parts.has(FootCost.PARTS[k]) else 0
	var at: int = 0
	if not leg.is_empty():
		bits |= TripAccess.WALKED
		var code: Dictionary = _code(anchors, a, b, flags, leg)
		if code.is_empty():
			bits |= TripAccess.RAW
			at = _add_raw(leg["pts"] as PackedVector2Array, leg["w"] as PackedFloat32Array)
		else:
			at = firsts.size()
			firsts.append(int(code["first"]))
			stubs.append_array(code["stubs"] as PackedFloat64Array)
			steps.append_array(code["steps"] as PackedByteArray)
			step_ends.append(steps.size())
	_add_head(a, b, bits, int(leg.get("minutes", 0)), at)
	nums.append_array([float(leg.get("km", 0.0)), float(leg.get("cost", 0.0))])
	for kind: String in FootCost.PARTS:
		nums.append(float(parts.get(kind, 0.0)))
	var hi: Vector2i = win.end - Vector2i.ONE
	wins.append_array([_pack(win.position), _pack(hi)])


#Appends row r of src with the same anchor and node or anchor indices, its walk stored as src stores it.
func copy_row(anchors: PackedVector2Array, src: TripAccessShard, r: int) -> void:
	_index()
	var h: int = r * TripAccess.HEAD
	var bits: int = src.heads[h + 2]
	var at: int = 0
	if (bits & TripAccess.WALKED) != 0:
		var sa: int = src.heads[h + 4]
		var code: PackedByteArray = PackedByteArray()
		if (bits & TripAccess.RAW) == 0:
			var from: int = src.step_ends[sa - 1] if sa > 0 else 0
			code = src.steps.slice(from, src.step_ends[sa])
			for i: int in code.size():
				var k: int = _class(src.costs[code[i] >> DIR_BITS])
				if k < 0:
					code = PackedByteArray()
					bits |= TripAccess.RAW
					break
				code[i] = (code[i] & DIR_MASK) | (k << DIR_BITS)
		if (bits & TripAccess.RAW) != 0:
			var walk: Array = src.walk_of(anchors, r)
			at = _add_raw(walk[0] as PackedVector2Array, walk[1] as PackedFloat32Array)
		else:
			at = firsts.size()
			firsts.append(src.firsts[sa])
			stubs.append_array(src.stubs.slice(2 * sa, 2 * sa + 2))
			steps.append_array(code)
			step_ends.append(steps.size())
	_add_head(src.heads[h], src.heads[h + 1], bits, src.heads[h + 3], at)
	nums.append_array(src.nums.slice(r * TripAccess.NUMS, (r + 1) * TripAccess.NUMS))
	wins.append_array(src.wins.slice(2 * r, 2 * r + 2))


#Walk leg of row r off node na to node nb: empty when no walk joins its ends.
func leg_of(anchors: PackedVector2Array, r: int, na: int, nb: int) -> Dictionary:
	var h: int = r * TripAccess.HEAD
	var bits: int = heads[h + 2]
	if (bits & TripAccess.WALKED) == 0:
		return {}
	var walk: Array = walk_of(anchors, r)
	var row_pts: PackedVector2Array = walk[0]
	var n: int = r * TripAccess.NUMS
	var parts: Dictionary = {}
	for k: int in FootCost.PARTS.size():
		if (bits & (1 << (TripAccess.PART_SHIFT + k))) != 0:
			parts[FootCost.PARTS[k]] = nums[n + 2 + k]
	return {"mode": &"off", "rate_key": RouteMeasure.FOOT_KEY, "km": nums[n], "minutes": heads[h + 3],
		"from_node": na, "to_node": nb, "from_img": row_pts[0], "to_img": row_pts[row_pts.size() - 1],
		"pts": row_pts, "w": walk[1], "parts": parts, "cost": nums[n + 1]}


#[points, running costs] of the walk of walked row r.
func walk_of(anchors: PackedVector2Array, r: int) -> Array:
	var h: int = r * TripAccess.HEAD
	var at: int = heads[h + 4]
	if (heads[h + 2] & TripAccess.RAW) != 0:
		var start: int = raw_ends[at - 1] if at > 0 else 0
		return [pts.slice(start, raw_ends[at]), w.slice(start, raw_ends[at])]
	if _vals_of != costs.size():
		_vals = costs.duplicate()
		_vals.resize(TripAccess.CLASSES)
		for k: int in range(costs.size(), TripAccess.CLASSES):
			_vals[k] = NAN
		_vals_of = costs.size()
	var bits: int = heads[h + 2]
	var p: Vector2 = anchors[heads[h]]
	var q: Vector2 = anchors[heads[h + 1]] if (bits & TripAccess.PAIR) != 0 else RouteMeasure.node_img(heads[h + 1])
	if (bits & (TripAccess.PAIR | TripAccess.OUTWARD)) == 0:
		var swap: Vector2 = p
		p = q
		q = swap
	return replay(p, q, _unpack(firsts[at]), steps, step_ends[at - 1] if at > 0 else 0, step_ends[at], _vals,
		stubs[2 * at], stubs[2 * at + 1])


#Block centres of the coded walk of row r, block by block from its first block (empty for a raw or no walk).
func walk_centres(r: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var h: int = r * TripAccess.HEAD
	if (heads[h + 2] & TripAccess.STORE_MASK) != TripAccess.WALKED:
		return out
	var at: int = heads[h + 4]
	var blk: Vector2i = _unpack(firsts[at])
	out.append((Vector2(blk) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX))
	for i: int in range(step_ends[at - 1] if at > 0 else 0, step_ends[at]):
		blk += TripAccess.STEP_DIRS[steps[i] & DIR_MASK]
		out.append((Vector2(blk) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX))
	return out


#Start and end point of the walk of the row of anchor a and node or anchor b with flags.
static func _ends(anchors: PackedVector2Array, a: int, b: int, flags: int) -> PackedVector2Array:
	var p: Vector2 = anchors[a]
	if (flags & TripAccess.PAIR) != 0:
		return PackedVector2Array([p, anchors[b]])
	var n: Vector2 = RouteMeasure.node_img(b)
	return PackedVector2Array([p, n]) if (flags & TripAccess.OUTWARD) != 0 else PackedVector2Array([n, p])


#{first, stubs, steps} of leg coded for the row of anchor a and node or anchor b with flags; empty when the leg does
#not rebuild to its points and running costs or needs more than TripAccess.CLASSES cost classes.
func _code(anchors: PackedVector2Array, a: int, b: int, flags: int, leg: Dictionary) -> Dictionary:
	var lp: PackedVector2Array = leg.get("pts", PackedVector2Array()) as PackedVector2Array
	var lw: PackedFloat32Array = leg.get("w", PackedFloat32Array()) as PackedFloat32Array
	var n: int = lp.size()
	if n < 3 or lw.size() != n or a < 0 or a >= anchors.size() \
			or ((flags & TripAccess.PAIR) != 0 and (b < 0 or b >= anchors.size())):
		return {}
	var ends: PackedVector2Array = _ends(anchors, a, b, flags)
	if lp[0] != ends[0] or lp[n - 1] != ends[1]:
		return {}
	var c: PackedFloat64Array = RouteMeasure.leg_costs(leg, (flags & TripAccess.EXEMPT) != 0, 0)
	if c.size() != n - 1:
		return {}
	var vals: PackedFloat64Array = PackedFloat64Array()
	var code: PackedByteArray = PackedByteArray()
	code.resize(n - 3)
	var first: Vector2i = MapSpace.img_to_block(lp[1])
	var prev: Vector2i = first
	for i: int in range(2, n - 1):
		var blk: Vector2i = MapSpace.img_to_block(lp[i])
		var d: int = TripAccess.STEP_DIRS.find(blk - prev)
		var k: int = vals.find(c[i])
		if k < 0:
			vals.append(c[i])
			k = vals.size() - 1
		if d < 0 or k >= TripAccess.CLASSES:
			return {}
		code[i - 2] = d | (k << DIR_BITS)
		prev = blk
	if first.x < 0 or first.y < 0 or first.x > 0x7FFF or first.y > 0x7FFF:
		return {}
	var got: Array = replay(lp[0], lp[n - 1], first, code, 0, code.size(), vals, c[0], c[1])
	if got[0] != lp or got[1] != lw:
		return {}
	for i: int in code.size():
		var k: int = _class(vals[code[i] >> DIR_BITS])
		if k < 0:
			return {}
		code[i] = (code[i] & DIR_MASK) | (k << DIR_BITS)
	return {"first": _pack(first), "stubs": PackedFloat64Array([c[0], c[1]]), "steps": code}


#[points, running costs] of the walk from p to q over the block steps code[from..to) off block first: the block
#centres in order, each the last plus the pixel offset of its step, and the running cost summed in float as the search
#sums it from the head stub, each step cost by class from vals (which holds every class a step names) and the tail stub.
static func replay(p: Vector2, q: Vector2, first: Vector2i, code: PackedByteArray, from: int, to: int,
		vals: PackedFloat64Array, head: float, tail: float) -> Array:
	var n: int = to - from + 3
	var out_p: PackedVector2Array = PackedVector2Array()
	var out_w: PackedFloat32Array = PackedFloat32Array()
	out_p.resize(n)
	out_w.resize(n)
	out_p[0] = p
	var at: Vector2 = (Vector2(first) + Vector2(0.5, 0.5)) * float(MapConst.BLOCK_PX)
	out_p[1] = at
	var run: float = head
	out_w[1] = run
	var k: int = 2
	for i: int in range(from, to):
		var s: int = code[i]
		at += STEP_PX[s & DIR_MASK]
		run += vals[s >> DIR_BITS]
		out_p[k] = at
		out_w[k] = run
		k += 1
	out_p[k] = q
	out_w[k] = run + tail
	return [out_p, out_w]


#Cost class of cost c, added when absent; -1 when every class is taken.
func _class(c: float) -> int:
	if _class_of.size() != costs.size():
		_class_of.clear()
		for k: int in costs.size():
			_class_of[costs[k]] = k
	if _class_of.has(c):
		return int(_class_of[c])
	if costs.size() >= TripAccess.CLASSES:
		return -1
	costs.append(c)
	_class_of[c] = costs.size() - 1
	return costs.size() - 1


func _add_raw(walk_pts: PackedVector2Array, walk_w: PackedFloat32Array) -> int:
	pts.append_array(walk_pts)
	w.append_array(walk_w)
	raw_ends.append(pts.size())
	return raw_ends.size() - 1


func _add_head(a: int, b: int, bits: int, minutes: int, at: int) -> void:
	_row_of[Vector4i(a, b, bits & TripAccess.KEY_MASK, 0)] = row_count()
	heads.append_array([a, b, bits, minutes, at])


static func _pack(b: Vector2i) -> int:
	return clampi(b.x, 0, 0x7FFF) | (clampi(b.y, 0, 0x7FFF) << 16)


static func _unpack(v: int) -> Vector2i:
	return Vector2i(v & 0xFFFF, (v >> 16) & 0xFFFF)


func _index() -> void:
	if _row_of.size() == row_count():
		return
	_row_of.clear()
	for r: int in row_count():
		var h: int = r * TripAccess.HEAD
		_row_of[Vector4i(heads[h], heads[h + 1], heads[h + 2] & TripAccess.KEY_MASK, 0)] = r
