class_name TripAccess extends Resource

#Baked foot walks of fixed trip anchors, read by RouteMeasure in place of a grid search. An entry row is the walk
#between an anchor and one of its nearest road or foot network nodes, out of the anchor or into it; a pair row is the
#direct walk from one anchor to another. Each row holds one walk class (normal or exempt); a row with no walk records
#that no walk joins its ends. Each row also holds the block window its walk was searched in, with the snap reach of both ends,
#and a GATED flag when that window holds a wall gate corridor block. The wild pool lists the anchors LocationPoint draws
#a land region point from.
#The table is an index and its shards (TripAccessShard). The index, this resource, holds the md5 of the route network
#and connector files the rows were walked on, the anchors, the shard and the start flag of each anchor, the wild pool,
#and per shard its file, row count, pair row count and first row. A shard holds the rows of the anchors of one nation;
#it loads on its first use and stays held. An entry row lives in the shard of its anchor; a pair row in the shard of
#its start, and in the shard of its first anchor when both ends or neither are starts. Row indices run over the shards
#in shard order. A shard whose header or counts differ from the index switches the lookups off. A table made in memory
#holds its rows in one shard until split.

const DIR: String = MapData.BAKED_DIR + "trip_access/"
const INDEX_FILE: String = "index.res"
const SHARD_FILE: String = "shard_%d.res"
const LAYOUT: int = 4
#Most pool points of one land region.
const POOL_SIZE: int = 16
const POOL_NUMS: int = 3
#Pool point tiers: on a wild block, on a loose block that is not wild.
const TIER_WILD: int = 0
const TIER_LOOSE: int = 1
const HEAD: int = 5
const NUMS: int = 6
const OUTWARD: int = 1
const EXEMPT: int = 2
const PAIR: int = 4
const PART_SHIFT: int = 3
const GATED: int = 1 << 20
#Storage bits of a row: WALKED when a walk joins its ends, RAW when that walk is stored as points and running costs.
const WALKED: int = 1 << 21
const RAW: int = 1 << 22
const STORE_MASK: int = WALKED | RAW
const KEY_MASK: int = OUTWARD | EXEMPT | PAIR
#Window of a row added without one: every block, so any changed block meets it.
const ALL_BLOCKS: Rect2i = Rect2i(0, 0, 0x7FFF, 0x7FFF)
#A step byte holds the index of its direction in STEP_DIRS in the low DIR_BITS and its cost class above them.
const DIR_BITS: int = 3
const DIR_MASK: int = (1 << DIR_BITS) - 1
const CLASSES: int = 1 << (8 - DIR_BITS)
const STEP_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0),
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
#The row arrays of a shard, in the order a part of a bake lists them.
const ROW_KEYS: Array[String] = ["heads", "nums", "wins", "firsts", "step_ends", "stubs", "steps", "costs", "raw_ends",
	"pts", "w"]

@export var layout: int = LAYOUT
@export var net_md5: String = ""
@export var cuts_md5: String = ""
@export var anchors: PackedVector2Array = PackedVector2Array()
#Per pool point: region index, anchor index, tier.
@export var pool: PackedInt32Array = PackedInt32Array()
#Per anchor: the shard of its rows, 1 when it is a pair row start.
@export var shard_of: PackedByteArray = PackedByteArray()
@export var starts: PackedByteArray = PackedByteArray()
#Per shard: its file in the folder of the index, its rows, its pair rows and the index of its first row.
@export var shard_files: PackedStringArray = PackedStringArray()
@export var shard_rows: PackedInt32Array = PackedInt32Array()
@export var shard_pairs: PackedInt32Array = PackedInt32Array()
@export var shard_bases: PackedInt32Array = PackedInt32Array()

static var _loads: int = 0

var _anchor_of: Dictionary = {}
var _shards: Array[TripAccessShard] = [TripAccessShard.new()]
#Folder the index was loaded from, "" for a table made in memory.
var _dir: String = ""
var _off: bool = false
#First row of each shard, then the row total; empty until the next read.
var _bases: PackedInt32Array = PackedInt32Array()
#Row index inside the shard _held last returned, and that shard.
var _local: int = 0
var _last: int = 0
var _written: int = 0


#The baked index when its header matches the baked route files, else null. No shard is loaded.
static func load_baked(dir: String = DIR) -> TripAccess:
	var t: TripAccess = load_index(dir)
	return t if t != null and t.is_current() else null


#The index in dir with no shard loaded, null when it is absent or of another layout.
static func load_index(dir: String = DIR) -> TripAccess:
	var path: String = dir + INDEX_FILE
	if not ResourceLoader.exists(path):
		return null
	var t: TripAccess = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TripAccess
	if t == null or t.layout != LAYOUT:
		return null
	t._dir = dir
	t._shards.clear()
	t._shards.resize(t.shard_files.size())
	t._bases.clear()
	return t


#Shard files read since the session start.
static func shard_loads() -> int:
	return _loads


static func route_md5() -> PackedStringArray:
	return PackedStringArray([FileAccess.get_md5(RouteNetwork.BAKED_PATH),
		FileAccess.get_md5(MapData.BAKED_DIR + MapData.SHORTCUTS_FILE)])


#True when the header matches the baked route files, the per anchor and per shard arrays agree and every held shard
#fits the header.
func is_current() -> bool:
	var md5: PackedStringArray = route_md5()
	if layout != LAYOUT or net_md5 == "" or net_md5 != md5[0] or cuts_md5 != md5[1] or pool.size() % POOL_NUMS != 0:
		return false
	if _dir != "":
		var n: int = shard_files.size()
		if shard_of.size() != anchors.size() or starts.size() != anchors.size() or shard_rows.size() != n \
				or shard_pairs.size() != n or shard_bases.size() != n:
			return false
		var base: int = 0
		for s: int in n:
			if shard_bases[s] != base or shard_pairs[s] < 0 or shard_rows[s] < shard_pairs[s]:
				return false
			base += shard_rows[s]
		for s: int in shard_of:
			if s >= n:
				return false
	for sh: TripAccessShard in _shards:
		if sh != null and not sh.fits(md5, anchors.size()):
			return false
	return true


#True when ends never falls, starts at 0 or more and ends at last (an empty ends with last 0).
static func rising(ends: PackedInt32Array, last: int) -> bool:
	var prev: int = 0
	for e: int in ends:
		if e < prev:
			return false
		prev = e
	return prev == last


func stamp() -> void:
	var md5: PackedStringArray = route_md5()
	layout = LAYOUT
	net_md5 = md5[0]
	cuts_md5 = md5[1]
	for sh: TripAccessShard in _shards:
		if sh != null:
			sh.stamp(md5)


#True once a shard failed to load or fit: every lookup then finds nothing.
func is_off() -> bool:
	return _off


func shard_count() -> int:
	return _shards.size()


func loaded_shards() -> int:
	var n: int = 0
	for sh: TripAccessShard in _shards:
		n += 1 if sh != null else 0
	return n


#Shard s, read from its file on first use; null when s is out of range or the shard does not fit the index.
func shard(s: int) -> TripAccessShard:
	if _off or s < 0 or s >= _shards.size():
		return null
	if _shards[s] != null:
		return _shards[s]
	var path: String = _dir + shard_files[s]
	var sh: TripAccessShard = null
	if _dir != "" and ResourceLoader.exists(path):
		_loads += 1
		sh = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as TripAccessShard
	if sh == null or not sh.fits(PackedStringArray([net_md5, cuts_md5]), anchors.size()) \
			or sh.row_count() != shard_rows[s] or sh.pair_count() != shard_pairs[s] \
			or (sh.row_count() > 0 and _owner(sh.row_anchor(0), sh.row_other(0), sh.row_flags(0)) != s):
		_off = true
		return null
	_shards[s] = sh
	return sh


#Index of the first row of shard s.
func shard_base(s: int) -> int:
	_sync_bases()
	return _bases[s] if s >= 0 and s < _shards.size() else -1


#Shard of row r, -1 when r is out of range.
func row_shard(r: int) -> int:
	_sync_bases()
	for s: int in _shards.size():
		if r < _bases[s + 1]:
			return s if r >= _bases[s] else -1
	return -1


func row_count() -> int:
	_sync_bases()
	return _bases[_bases.size() - 1]


func pair_count() -> int:
	var n: int = 0
	for s: int in _shards.size():
		if _shards[s] != null:
			n += _shards[s].pair_count()
		elif s < shard_pairs.size():
			n += shard_pairs[s]
	return n


#Raw walks of every shard (reads every shard).
func raw_count() -> int:
	var n: int = 0
	for s: int in _shards.size():
		var sh: TripAccessShard = shard(s)
		n += sh.raw_count() if sh != null else 0
	return n


#Points of every walk of the table (reads every shard).
func point_count() -> int:
	var n: int = 0
	for s: int in _shards.size():
		var sh: TripAccessShard = shard(s)
		n += sh.point_count() if sh != null else 0
	return n


func row_anchor(r: int) -> int:
	var sh: TripAccessShard = _held(r)
	return sh.row_anchor(_local) if sh != null else -1


#Node id of entry row r, the other anchor index of pair row r.
func row_other(r: int) -> int:
	var sh: TripAccessShard = _held(r)
	return sh.row_other(_local) if sh != null else -1


#Key, part and GATED bits of row r.
func row_flags(r: int) -> int:
	var sh: TripAccessShard = _held(r)
	return sh.row_flags(_local) if sh != null else 0


func row_minutes(r: int) -> int:
	var sh: TripAccessShard = _held(r)
	return sh.row_minutes(_local) if sh != null else 0


#km, cost and the FootCost.PARTS km of row r.
func row_nums(r: int) -> PackedFloat64Array:
	var sh: TripAccessShard = _held(r)
	return sh.row_nums(_local) if sh != null else PackedFloat64Array()


func has_walk(r: int) -> bool:
	var sh: TripAccessShard = _held(r)
	return sh != null and sh.has_walk(_local)


func is_raw(r: int) -> bool:
	var sh: TripAccessShard = _held(r)
	return sh != null and sh.is_raw(_local)


#Points of the walk of row r, 0 when no walk joins its ends.
func walk_size(r: int) -> int:
	var sh: TripAccessShard = _held(r)
	return sh.walk_size(_local) if sh != null else 0


#Index of anchor p, adding it when absent; a new anchor goes to shard 0 and is not a start.
func add_anchor(p: Vector2) -> int:
	_index()
	if _anchor_of.has(p):
		return int(_anchor_of[p])
	anchors.append(p)
	shard_of.append(0)
	starts.append(0)
	_anchor_of[p] = anchors.size() - 1
	return anchors.size() - 1


#Index of anchor p, -1 when it is no anchor or the lookups are off.
func anchor_index(p: Vector2) -> int:
	if _off:
		return -1
	_index()
	return int(_anchor_of.get(p, -1))


#Adds anchor p as a pool point of region r with tier.
func add_pool_point(r: int, p: Vector2, tier: int) -> void:
	pool.append_array([r, add_anchor(p), tier])


func pool_count() -> int:
	@warning_ignore("integer_division")
	var n: int = pool.size() / POOL_NUMS
	return n


#Pool points of region r in bake order.
func pool_points(r: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in pool_count():
		if pool[k * POOL_NUMS] == r:
			out.append(anchors[pool[k * POOL_NUMS + 1]])
	return out


#Tiers of the pool points of region r, in the order of pool_points(r).
func pool_tiers(r: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for k: int in pool_count():
		if pool[k * POOL_NUMS] == r:
			out.append(pool[k * POOL_NUMS + 2])
	return out


#Stores leg (a RouteMeasure walk leg, empty for no walk) as the row of anchor a and node or anchor b in the shard that
#owns it, searched in the block window win; gated marks a window that holds a wall gate corridor block.
func add_row(a: int, b: int, flags: int, leg: Dictionary, win: Rect2i = ALL_BLOCKS, gated_win: bool = false) -> void:
	var sh: TripAccessShard = shard(_owner(a, b, flags))
	if sh != null:
		sh.add_row(anchors, a, b, flags, leg, win, gated_win)
		_bases.clear()


#Appends row r of shard src (anchor indices of this table) to the shard that owns it, its walk stored as src stores it.
func copy_row(src: TripAccessShard, r: int) -> void:
	var sh: TripAccessShard = shard(_owner(src.row_anchor(r), src.row_other(r), src.row_flags(r)))
	if sh != null:
		sh.copy_row(anchors, src, r)
		_bases.clear()


#This table split into one shard per key of keys (one key per anchor); start flags the pair row starts. Rows
#keep their order inside each shard.
func split(keys: PackedInt32Array, start: PackedByteArray) -> TripAccess:
	var out: TripAccess = TripAccess.new()
	out.layout = layout
	out.net_md5 = net_md5
	out.cuts_md5 = cuts_md5
	out.anchors = anchors.duplicate()
	out.pool = pool.duplicate()
	var ids: Array[int] = []
	for id: int in keys:
		if not ids.has(id):
			ids.append(id)
	ids.sort()
	out._shards.clear()
	for id: int in ids:
		out.shard_files.append(SHARD_FILE % id)
		out._shards.append(TripAccessShard.new())
	for a: int in anchors.size():
		out.shard_of.append(ids.find(keys[a]) if a < keys.size() else 0)
		out.starts.append(start[a] if a < start.size() else 0)
	for r: int in row_count():
		var sh: TripAccessShard = _held(r)
		out.copy_row(sh, _local)
	for s: int in out._shards.size():
		out.shard_rows.append(out._shards[s].row_count())
		out.shard_pairs.append(out._shards[s].pair_count())
		out.shard_bases.append(out.shard_base(s))
		out._shards[s].stamp(PackedStringArray([net_md5, cuts_md5]))
	return out


#Saves every shard and then the index into dir and removes the other .res files there; "" on success, else why not. A
#file whose stored values equal the ones to save is left as it is; written_files() counts the files written.
func save_to(dir: String) -> String:
	_written = 0
	if shard_files.size() != _shards.size():
		return "table is not split"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for s: int in _shards.size():
		var sh: TripAccessShard = shard(s)
		var err: Error = _save_changed(sh, dir + shard_files[s]) if sh != null else ERR_UNAVAILABLE
		if err != OK:
			return "cannot save %s (error %d)" % [dir + shard_files[s], err]
	var top: Error = _save_changed(self, dir + INDEX_FILE)
	if top != OK:
		return "cannot save %s (error %d)" % [dir + INDEX_FILE, top]
	for f: String in DirAccess.get_files_at(dir):
		if f.get_extension() == "res" and f != INDEX_FILE and not shard_files.has(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + f))
	return ""


#Files the last save_to wrote.
func written_files() -> int:
	return _written


#Saves res compressed at path unless the resource stored there holds the same script values.
func _save_changed(res: Resource, path: String) -> Error:
	var old: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) \
		if ResourceLoader.exists(path) else null
	if old != null and old.get_script() == res.get_script():
		var same: bool = true
		for p: Dictionary in res.get_property_list():
			var usage: int = int(p["usage"])
			if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 and (usage & PROPERTY_USAGE_STORAGE) != 0:
				same = same and var_to_bytes(old.get(p["name"])) == var_to_bytes(res.get(p["name"]))
		if same:
			return OK
	_written += 1
	return ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)


func has_row(a: int, b: int, flags: int) -> bool:
	return row_of(a, b, flags) >= 0


#Index of the row of anchor a and node or anchor b with the key bits of flags, -1 when none is baked.
func row_of(a: int, b: int, flags: int) -> int:
	if _off or a < 0:
		return -1
	var s: int = _owner(a, b, flags)
	var sh: TripAccessShard = shard(s)
	var r: int = sh.row_of(a, b, flags) if sh != null else -1
	return r + shard_base(s) if r >= 0 else -1


#Row index of the entry walk between anchor a and node id, -1 when none is baked.
func entry_row(a: int, id: int, outward: bool, exempt: bool) -> int:
	return row_of(a, id, (OUTWARD if outward else 0) | (EXEMPT if exempt else 0))


#Row index of the direct walk from anchor a to anchor b, -1 when none is baked.
func pair_row(a: int, b: int, exempt: bool) -> int:
	return row_of(a, b, PAIR | (EXEMPT if exempt else 0))


#Block window row r was searched in.
func window(r: int) -> Rect2i:
	var sh: TripAccessShard = _held(r)
	return sh.window(_local) if sh != null else ALL_BLOCKS


func gated(r: int) -> bool:
	var sh: TripAccessShard = _held(r)
	return sh == null or sh.gated(_local)


#True when the walk leg holds an up or down part, the parts the exempt class prices differently.
static func climbs(leg: Dictionary) -> bool:
	var parts: Dictionary = leg.get("parts", {}) as Dictionary
	return float(parts.get(FootCost.UP, 0.0)) > 0.0 or float(parts.get(FootCost.DOWN, 0.0)) > 0.0


#Walk leg between anchor a and node id: null when no row is baked, empty when no walk joins them.
func entry_leg(a: int, id: int, outward: bool, exempt: bool) -> Variant:
	return leg_of(entry_row(a, id, outward, exempt), -1 if outward else id, id if outward else -1)


#Direct walk leg from anchor a to anchor b off node na to node nb: null when no row is baked, empty when none joins.
func pair_leg(a: int, b: int, exempt: bool, na: int, nb: int) -> Variant:
	return leg_of(pair_row(a, b, exempt), na, nb)


#Walk leg of row r off node na to node nb: null for r out of range, empty when no walk joins its ends. A walk whose
#running cost reads NAN (a step of an unknown cost class) switches the lookups off and reads null.
func leg_of(r: int, na: int, nb: int) -> Variant:
	var sh: TripAccessShard = _held(r)
	if sh == null:
		return null
	var leg: Dictionary = sh.leg_of(anchors, _local, na, nb)
	if not leg.is_empty() and is_nan((leg["w"] as PackedFloat32Array)[-1]):
		_off = true
		return null
	return leg


#Shard index of the row of anchor a and node or anchor b with flags.
func _owner(a: int, b: int, flags: int) -> int:
	return _flag(shard_of, owner_anchor(a, b, flags, starts))


#Anchor whose shard holds the row of anchor a and node or anchor b with flags: b for a pair row from a non-start
#anchor to a start anchor, else a.
static func owner_anchor(a: int, b: int, flags: int, start: PackedByteArray) -> int:
	if (flags & PAIR) != 0 and _flag(start, a) == 0 and _flag(start, b) != 0:
		return b
	return a


static func _flag(bytes: PackedByteArray, i: int) -> int:
	return bytes[i] if i >= 0 and i < bytes.size() else 0


#The shard holding row r with _local set to the row inside it; null when r is out of range or the shard is off.
func _held(r: int) -> TripAccessShard:
	_sync_bases()
	if _last < _shards.size() and r >= _bases[_last] and r < _bases[_last + 1] and _shards[_last] != null and not _off:
		_local = r - _bases[_last]
		return _shards[_last]
	for s: int in _shards.size():
		if r < _bases[s + 1]:
			if r < _bases[s]:
				return null
			_local = r - _bases[s]
			_last = s
			return shard(s)
	return null


func _sync_bases() -> void:
	if _bases.size() == _shards.size() + 1:
		return
	_bases.clear()
	var base: int = 0
	for s: int in _shards.size():
		_bases.append(base)
		if _shards[s] != null:
			base += _shards[s].row_count()
		elif s < shard_rows.size():
			base += shard_rows[s]
	_bases.append(base)


func _index() -> void:
	if _anchor_of.size() == anchors.size():
		return
	_anchor_of.clear()
	for i: int in anchors.size():
		_anchor_of[anchors[i]] = i
