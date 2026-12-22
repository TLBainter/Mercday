class_name TripAccessCases extends RefCounted

#Trip access table cases for --trip-tests: the baked rows equal fresh searches, a stale header turns the table off, a
#missing row falls back to the search, and a row whose window meets a patch, the hall reserve or an open gate is
#searched while the others serve. Leaves the baked table switched on, no patch or hall standing and the caches reset.

const SAMPLE_ANCHORS: int = 50
const SAMPLE_PAIRS: int = 20
const FOOT_PAIRS: int = 10
const MEMO_OFFSET: Vector2 = Vector2(9.0, -7.0)
const MEMO_LIMIT: int = 100000
const STALE_DIR: String = "user://trip_access_stale/"
#Real map counts of the wild pool: pool points, land regions with a full pool, land regions with none and pool points
#on loose blocks.
const POOL_POINTS: int = 1078
const POOL_FULL: int = 66
const POOL_EMPTY: int = 5
const POOL_LOOSE: int = 1
const JOBS_DIR: String = "user://trip_access_jobs_test/"
const REUSE_DIR: String = "user://trip_access_reuse_test/"
#Jobs of the baked table and the jobs one changed block in the window of the first windowed row turns stale.
const REUSE_JOBS: int = 1390
const REUSE_STALE: int = 30
const JOB_ROWS: int = 44
const JOB_PAIR_ROWS: int = 12
const JOB_POINTS: int = 11793
const CODED_SAMPLE: int = 40
#Byte stops of the table folder and of its largest file, row read stops in microseconds.
const FOLDER_STOP: int = 2000000
const FILE_STOP: int = 100000
const READ_MEAN_US: float = 20.0
const READ_LONG_US: float = 200.0
#Millisecond stops of the index load and of the slowest shard first use (file load and the key build of its first
#lookup), each the best of LOAD_TRIES fresh loads; static memory stops in MB of the index and of the index with every
#shard read.
const LOAD_TRIES: int = 3
const INDEX_MS: float = 3.0
const FIRST_USE_MS: float = 6.0
const INDEX_MB: float = 0.1
const SHARDS_MB: float = 8.0
#Real map counts of the shards: shard files, pair rows whose ends lie in two shards and those of them owned by their
#second anchor.
const SHARDS: int = 23
const CROSS_PAIRS: int = 7068
const CROSS_SECOND: int = 3444
#Real map counts of the baked rows: rows with a walk, rows stored raw and the points of the longest walk.
const CODED_WALKED: int = 27788
const CODED_RAW: int = 0
const CODED_LONGEST: int = 1043
#Land regions of regions.json and the regions whose record points the entry walk cases read.
const LAND_REGIONS: int = 74
const RECORD_REGIONS: PackedStringArray = ["Ridge Mpevan", "Effarswyd"]
const REGIONS_FILE: String = "regions.json"


static func run(res: Dictionary) -> void:
	_case_shard_keys(res)
	_case_coded_file(res)
	var t: TripAccess = TripAccess.load_baked()
	TestFixtures.check(res, "the baked trip access table loads and its header matches the baked route files",
		t != null and t.row_count() > 0, "anchors %d rows %d pair rows %d" % [t.anchors.size(), t.row_count(),
		t.pair_count()] if t != null else "missing or stale")
	if t == null:
		return
	_case_stale(res, t)
	_case_shards(res, t)
	_case_damaged(res, t)
	_case_one_shard(res, t)
	_case_replay_centres(res, t)
	_case_pool(res, t)
	_case_entry_rows(res, t)
	_case_foot_rows(res, t)
	_case_foot_target(res, t)
	_case_foot_patch(res, t)
	_case_foot_pins(res, t)
	_case_pair_rows(res, t)
	_case_coded_rows(res, t)
	_case_coded_raw(res, t)
	_case_jobs(res, t)
	_case_reuse_windows(res, t)
	_case_reuse_node(res, t)
	_case_reuse_save(res, t)
	_case_missing_row(res, t)
	_case_limited_rows(res, t)
	_case_patch_rows(res, t)
	_case_hall_rows(res, t)
	_case_gated_rows(res, t)
	_case_record_anchors(res, t)
	_case_record_gated(res, t)
	_case_filter_cost(res, t)
	_case_walk_memo(res, t)
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()


#A stale index loads as null; a stale shard behind a current index switches the lookups off on its first use.
static func _case_stale(res: Dictionary, t: TripAccess) -> void:
	var dir: String = STALE_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stale: TripAccess = TripAccess.load_index()
	stale.net_md5 = "0"
	var saved: bool = ResourceSaver.save(stale, dir + TripAccess.INDEX_FILE) == OK
	var loaded: TripAccess = TripAccess.load_baked(dir)
	RouteMeasure.use_trip_access(true, stale)
	var off: bool = RouteMeasure.trip_access() == null
	RouteMeasure.use_trip_access(true)
	TestFixtures.check(res, "a table whose route network md5 differs loads as null and turns the lookups off",
		saved and loaded == null and off and RouteMeasure.trip_access() != null, "saved %s loaded %s off %s" % [saved,
		loaded != null, off])
	var s: int = t.row_shard(0)
	var file: String = t.shard_files[s]
	var sh: TripAccessShard = ResourceLoader.load(TripAccess.DIR + file, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as TripAccessShard
	sh.net_md5 = "0"
	saved = ResourceSaver.save(TripAccess.load_index(), dir + TripAccess.INDEX_FILE) == OK \
		and ResourceSaver.save(sh, dir + file) == OK
	var front: TripAccess = TripAccess.load_baked(dir)
	RouteMeasure.use_trip_access(true, front)
	var on: bool = RouteMeasure.trip_access() != null
	var r: int = front.row_of(t.row_anchor(0), t.row_other(0), t.row_flags(0)) if front != null else 0
	var dead: bool = front != null and front.is_off() and r == -1 and RouteMeasure.trip_access() == null \
		and front.anchor_index(t.anchors[t.row_anchor(0)]) == -1
	RouteMeasure.use_trip_access(true)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	TestFixtures.check(res, "shards: a stale header on index or shard switches the lookups off", saved and on and dead
		and RouteMeasure.trip_access() != null, "saved %s on %s row %d off %s" % [saved, on, r, dead])


#A step of a cost class the shard does not hold switches the lookups off on its read and an entry lookup falls back to
#a search; a row added to a loaded shard moves the first row of the next shard; a table that was never split does not
#save.
static func _case_damaged(res: Dictionary, t: TripAccess) -> void:
	var idx: TripAccess = TripAccess.load_baked()
	var sh: TripAccessShard = idx.shard(1) if idx != null and idx.shard_count() > 2 else null
	var r: int = -1
	for k: int in sh.row_count() if sh != null else 0:
		var h: int = k * TripAccess.HEAD
		if (sh.heads[h + 2] & TripAccess.STORE_MASK) == TripAccess.WALKED and sh.walk_size(k) > 3 \
				and (sh.row_flags(k) & TripAccess.PAIR) == 0:
			r = k
			break
	var copied: bool = false
	if r >= 0:
		var next: int = idx.shard_base(2)
		idx.copy_row(sh, 0)
		copied = idx.shard_base(2) == next + 1 and idx.row_count() == t.row_count() + 1
	var dead: bool = false
	var searched: bool = false
	if r >= 0 and sh.costs.size() < TripAccess.CLASSES:
		var entries: Array[int] = []
		for k: int in sh.row_count():
			if (sh.heads[k * TripAccess.HEAD + 2] & TripAccess.STORE_MASK) != TripAccess.WALKED or sh.walk_size(k) <= 3:
				continue
			var at: int = sh.heads[k * TripAccess.HEAD + 4]
			var from: int = sh.step_ends[at - 1] if at > 0 else 0
			sh.steps[from] = (sh.costs.size() << TripAccess.DIR_BITS) | (sh.steps[from] & TripAccess.DIR_MASK)
			if (sh.row_flags(k) & TripAccess.PAIR) == 0:
				entries.append(k)
		RouteMeasure.use_trip_access(true, idx)
		var walks: Array[Dictionary] = []
		for k: int in entries.slice(0, SAMPLE_ANCHORS):
			for mask: int in [RouteEdge.MODE_FOOT, TripPlanner.ROAD_MASK]:
				if not idx.is_off():
					walks = RouteMeasure.entry_walks(idx.anchors[sh.row_anchor(k)],
						(sh.row_flags(k) & TripAccess.OUTWARD) != 0, (sh.row_flags(k) & TripAccess.EXEMPT) != 0, mask)
		searched = not walks.is_empty() and idx.is_off() and RouteMeasure.trip_access() == null
		RouteMeasure.use_trip_access(true)
		dead = idx.leg_of(idx.shard_base(1) + r, -1, -1) == null and idx.is_off()
	var unsplit: String = TripAccess.new().save_to(STALE_DIR)
	TestFixtures.check(res, "shards: an unknown step cost class switches the lookups off, an added row moves the bases",
		r >= 0 and copied and searched and dead and unsplit == "table is not split",
		"row %d copied %s searched %s off %s save '%s'" % [r, copied, searched, dead, unsplit])


#Every row key of each shard is found through the index in that shard and in no other; shard row and pair row counts
#match the index; every pair row lives in the shard of its start (of its first anchor when both or neither are starts).
static func _case_shards(res: Dictionary, t: TripAccess) -> void:
	var bad: Array[String] = []
	var rows: int = 0
	var cross: int = 0
	var cross_b: int = 0
	for s: int in t.shard_count():
		var sh: TripAccessShard = t.shard(s)
		if sh == null:
			bad.append("shard %d off" % s)
			continue
		rows += sh.row_count()
		for r: int in sh.row_count():
			var a: int = sh.row_anchor(r)
			var b: int = sh.row_other(r)
			var flags: int = sh.row_flags(r)
			var holders: int = 0
			for o: int in t.shard_count():
				var other: TripAccessShard = t.shard(o)
				holders += 1 if other != null and other.row_of(a, b, flags) >= 0 else 0
			if (t.row_of(a, b, flags) != t.shard_base(s) + r or holders != 1) and bad.size() < 5:
				bad.append("shard %d row %d found %d in %d shards" % [s, r, t.row_of(a, b, flags), holders])
			if (flags & TripAccess.PAIR) == 0:
				continue
			var owner: int = t.shard_of[b] if t.starts[a] == 0 and t.starts[b] != 0 else t.shard_of[a]
			if t.shard_of[a] != t.shard_of[b]:
				cross += 1
				cross_b += 1 if owner == t.shard_of[b] else 0
			if owner != s and bad.size() < 5:
				bad.append("pair row %d of shard %d owned by %d" % [r, s, owner])
	print("trip access shards: %d shards, %d rows, %d pair rows across two shards, %d of them owned by their second anchor"
		% [t.shard_count(), rows, cross, cross_b])
	TestFixtures.check(res, "shards: every row key of the merged table is found through the index in exactly one shard",
		bad.is_empty() and rows == t.row_count() and t.shard_count() == SHARDS, "%d shards %d of %d rows %s" % [
		t.shard_count(), rows, t.row_count(), str(bad)])
	TestFixtures.check(res, "shards: a pair row across two shards reads from the shard of its start (%d rows)"
		% CROSS_PAIRS, bad.is_empty() and cross == CROSS_PAIRS and cross_b == CROSS_SECOND,
		"%d cross, %d by second anchor" % [cross, cross_b])


#A synthetic table of two nations: eight anchors on a line in nation 3 owning rows past BakeTripAccess.SHARD_BYTES, one
#anchor there with no row, two anchors in nation 1 whose rows pass the cap only through the walk of one row, and a pair
#row owned by its start. The keys cut each nation into parts under the cap or of one anchor, never mix nations, run from
#0 without gaps, repeat on a second call and name one shard file per key.
static func _case_shard_keys(res: Dictionary) -> void:
	var table: TripAccess = TripAccess.new()
	var nation: PackedInt32Array = PackedInt32Array()
	var start: PackedByteArray = PackedByteArray()
	for i: int in 11:
		table.add_anchor(Vector2(10.0 * i, 5.0) if i < 9 else Vector2(500.0, 10.0 * i))
		nation.append(3 if i < 9 else 1)
		start.append(1 if i == 7 else 0)
	var est: PackedInt32Array = PackedInt32Array()
	est.resize(11)
	for a: int in 11:
		var n: int = 1500 if a < 8 else (10 if a > 8 else 0)
		for k: int in n:
			table.add_row(a, k, TripAccess.OUTWARD if k % 2 == 1 else 0, {})
		est[a] += n * BakeTripAccess.ROW_BYTES
	table.add_row(9, 7, TripAccess.PAIR, {})
	est[7] += BakeTripAccess.ROW_BYTES
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(BakeTripAccess.SHARD_BYTES)
	pts.fill(Vector2(-1.0, -1.0))
	var w: PackedFloat32Array = PackedFloat32Array()
	w.resize(pts.size())
	table.add_row(9, 10, 0, {"pts": pts, "w": w})
	var walked: int = table.row_count() - 1
	est[9] += BakeTripAccess.ROW_BYTES + BakeTripAccess.WALK_BYTES + table.walk_size(walked) - 3
	var keys: PackedInt32Array = BakeTripAccess.shard_keys(table, nation, start)
	var again: PackedInt32Array = BakeTripAccess.shard_keys(table, nation, start)
	var bad: Array[String] = []
	var part_est: Dictionary = {}
	var part_n: Dictionary = {}
	var part_nation: Dictionary = {}
	for a: int in keys.size():
		var key: int = keys[a]
		part_est[key] = int(part_est.get(key, 0)) + est[a]
		part_n[key] = int(part_n.get(key, 0)) + (1 if est[a] > 0 else 0)
		if part_nation.get(key, nation[a]) != nation[a]:
			bad.append("key %d mixes nations" % key)
		part_nation[key] = nation[a]
	var count: int = part_est.size()
	for key: int in count:
		if not part_est.has(key):
			bad.append("key %d missing" % key)
		elif int(part_est[key]) > BakeTripAccess.SHARD_BYTES and int(part_n[key]) > 1:
			bad.append("key %d holds %d bytes" % [key, int(part_est[key])])
	var split: TripAccess = table.split(keys, start)
	var named: bool = split.shard_count() == count and split.row_count() == table.row_count()
	for key: int in split.shard_count():
		named = named and split.shard_files[key] == TripAccess.SHARD_FILE % key
	TestFixtures.check(res, "shard keys: a nation over the byte cap splits into parts under it, one key per nation part",
		keys.size() == 11 and bad.is_empty() and keys == again and count == 5 and keys[9] == 0 and keys[10] == 1
		and keys[8] == keys[0] and keys[0] != keys[7] and table.has_walk(walked) and named,
		"keys %s %s named %s" % [str(keys), str(bad), named])


#A fresh index holds no shard; one entry lookup of an anchor reads exactly the shard of that anchor.
static func _case_one_shard(res: Dictionary, t: TripAccess) -> void:
	var fresh: TripAccess = TripAccess.load_baked()
	var loads: int = TripAccess.shard_loads()
	var held: int = fresh.loaded_shards() if fresh != null else -1
	var r: int = t.shard_base(t.shard_count() - 1)
	while r < t.row_count() - 1 and (t.row_flags(r) & TripAccess.PAIR) != 0:
		r += 1
	var a: int = t.row_anchor(r)
	var got: int = fresh.row_of(a, t.row_other(r), t.row_flags(r)) if fresh != null else -1
	var after: int = fresh.loaded_shards() if fresh != null else -1
	TestFixtures.check(res, "shards: reading one anchor loads one shard", held == 0 and after == 1 and got == r
		and TripAccess.shard_loads() - loads == 1 and fresh.shard(t.shard_of[a]) != null and fresh.loaded_shards() == 1,
		"held %d then %d row %d of %d loads %d" % [held, after, got, r, TripAccess.shard_loads() - loads])


#Every pool point is an anchor at the center of a block of its land region, wild for tier 0 and loose for tier 1, with
#entry rows out of it and into it.
static func _case_pool(res: Dictionary, t: TripAccess) -> void:
	var dirs: Dictionary = {}
	for r: int in t.row_count():
		var bits: int = t.row_flags(r)
		if (bits & TripAccess.PAIR) == 0:
			var a: int = t.row_anchor(r)
			dirs[a] = int(dirs.get(a, 0)) | (1 if (bits & TripAccess.OUTWARD) != 0 else 2)
	var ids: PackedByteArray = _baked_bytes("region_id.res")
	var wild: PackedByteArray = _baked_bytes("wild_mask.res")
	var per: Dictionary = {}
	var loose: int = 0
	var bad: Array[String] = []
	for k: int in t.pool_count():
		var r: int = t.pool[k * TripAccess.POOL_NUMS]
		var a: int = t.pool[k * TripAccess.POOL_NUMS + 1]
		var tier: int = t.pool[k * TripAccess.POOL_NUMS + 2]
		per[r] = int(per.get(r, 0)) + 1
		loose += 1 if tier == TripAccess.TIER_LOOSE else 0
		var p: Vector2 = t.anchors[a] if a >= 0 and a < t.anchors.size() else Vector2(-1, -1)
		var b: Vector2i = MapSpace.img_to_block(p)
		var j: int = b.y * MapConst.BLOCKS_X + b.x
		var bit: int = LocationPoint.BIT_WILD if tier == TripAccess.TIER_WILD else LocationPoint.BIT_LOOSE
		var fits: bool = j >= 0 and j < ids.size() and j < wild.size() and ids[j] == r + 1 \
			and (wild[j] & bit) != 0 and p == Vector2(b) * MapConst.BLOCK_PX + Vector2.ONE * (MapConst.BLOCK_PX * 0.5)
		if (not fits or r < LocationPoint.WATER_REGIONS or int(dirs.get(a, 0)) != 3) and bad.size() < 5:
			bad.append("region %d anchor %d %s tier %d rows %d fits %s" % [r, a, str(p), tier, int(dirs.get(a, 0)), fits])
	var full: int = 0
	var empty: int = 0
	for r: int in range(LocationPoint.WATER_REGIONS, MapRegion.load_default().count()):
		full += 1 if int(per.get(r, 0)) == TripAccess.POOL_SIZE else 0
		empty += 1 if int(per.get(r, 0)) == 0 else 0
	var over: bool = per.values().any(func(n: Variant) -> bool: return int(n) > TripAccess.POOL_SIZE)
	print("trip access pool: %d points, %d full regions, %d empty regions, %d loose points" % [t.pool_count(), full,
		empty, loose])
	TestFixtures.check(res, "access: every pool point is an anchor with rows in both directions (%d points)"
		% t.pool_count(), t.pool_count() == POOL_POINTS and full == POOL_FULL and empty == POOL_EMPTY
		and loose == POOL_LOOSE and not over and bad.is_empty(), "points %d full %d empty %d loose %d %s" % [
		t.pool_count(), full, empty, loose, str(bad)])


static func _baked_bytes(file: String) -> PackedByteArray:
	var path: String = MapData.BAKED_DIR + file
	var img: Image = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Image \
		if ResourceLoader.exists(path) else null
	return img.get_data() if img != null else PackedByteArray()


#Every entry row of the sampled anchors, both directions and classes, against the search with the table off.
static func _case_entry_rows(res: Dictionary, t: TripAccess) -> void:
	var bad: Array[String] = []
	var anchors: int = 0
	var walks: int = 0
	for a: int in _spread(t.anchors.size(), SAMPLE_ANCHORS):
		anchors += 1
		var p: Vector2 = t.anchors[a]
		for outward: bool in [true, false]:
			for exempt: bool in [false, true]:
				RouteMeasure.use_trip_access(true)
				var baked: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1,
					{}, 0)
				RouteMeasure.use_trip_access(false)
				var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1,
					{}, 0)
				walks += fresh.size()
				var why: String = _same_walks(baked, fresh)
				if why == "":
					why = _same_rows(t, a, outward, exempt, fresh)
				if why != "" and bad.size() < 5:
					bad.append("%s out %s exempt %s: %s" % [str(p), outward, exempt, why])
	RouteMeasure.use_trip_access(true)
	TestFixtures.check(res, "every entry row of %d sampled anchors equals a fresh search (node, cost, leg points)"
		% SAMPLE_ANCHORS, anchors > 0 and walks > 0 and bad.is_empty(), "%d anchors %d walks %s" % [anchors, walks,
		str(bad)])


#"" when the row of anchor a for every nearest road node off its point equals the fresh walk to that node, or is empty
#where the search found none; else the first node that differs.
static func _same_rows(t: TripAccess, a: int, outward: bool, exempt: bool, fresh: Array[Dictionary]) -> String:
	var by_node: Dictionary = {}
	for e: Dictionary in fresh:
		by_node[int(e["node"])] = e["leg"]
	var p: Vector2 = t.anchors[a]
	for id: int in RouteMeasure.nearest_foot_nodes(MapData.routes(), p, TripPlanner.ROAD_MASK):
		if RouteMeasure.node_img(id) == p:
			continue
		var row: Variant = t.entry_leg(a, id, outward, exempt)
		if not (row is Dictionary):
			return "node %d no row" % id
		var why: String = _same_leg(row as Dictionary, by_node.get(id, {}) as Dictionary)
		if why != "":
			return "node %d row %s" % [id, why]
	return ""


#Every foot entry row of the sampled anchors, both directions and classes, against the search with the table off.
static func _case_foot_rows(res: Dictionary, t: TripAccess) -> void:
	var bad: Array[String] = []
	var held: Dictionary = {false: 0, true: 0}
	var anchors: int = 0
	for a: int in _spread(t.anchors.size(), SAMPLE_ANCHORS):
		anchors += 1
		var p: Vector2 = t.anchors[a]
		for outward: bool in [true, false]:
			for exempt: bool in [false, true]:
				RouteMeasure.use_trip_access(true)
				var baked: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, RouteEdge.MODE_FOOT, -1, {}, 0)
				RouteMeasure.use_trip_access(false)
				var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, RouteEdge.MODE_FOOT, -1, {}, 0)
				var why: String = _same_walks(baked, fresh)
				if why == "":
					why = _same_foot_rows(t, a, outward, exempt, fresh, held)
				if why != "" and bad.size() < 5:
					bad.append("%s out %s exempt %s: %s" % [str(p), outward, exempt, why])
	RouteMeasure.use_trip_access(true)
	TestFixtures.check(res, "access: every foot row equals a fresh walk (%d sampled anchors, both directions, both classes)"
		% SAMPLE_ANCHORS, anchors > 0 and int(held[false]) > 0 and int(held[true]) > 0 and bad.is_empty(),
		"%d anchors, %d normal rows, %d exempt rows %s" % [anchors, int(held[false]), int(held[true]), str(bad)])


#"" when the row of anchor a for every nearest foot node off its point equals the fresh walk to that node, or is empty
#where the search found none; an exempt row may be missing where the normal walk climbs neither up nor down. Counts the
#rows compared in held by class.
static func _same_foot_rows(t: TripAccess, a: int, outward: bool, exempt: bool, fresh: Array[Dictionary],
		held: Dictionary) -> String:
	var by_node: Dictionary = {}
	for e: Dictionary in fresh:
		by_node[int(e["node"])] = e["leg"]
	var p: Vector2 = t.anchors[a]
	for id: int in RouteMeasure.nearest_foot_nodes(MapData.routes(), p):
		if RouteMeasure.node_img(id) == p:
			continue
		var row: Variant = t.entry_leg(a, id, outward, exempt)
		if not (row is Dictionary):
			var normal: Variant = t.entry_leg(a, id, outward, false)
			if exempt and normal is Dictionary and not TripAccess.climbs(normal as Dictionary):
				continue
			return "node %d no row" % id
		var why: String = _same_leg(row as Dictionary, by_node.get(id, {}) as Dictionary)
		if why != "":
			return "node %d row %s" % [id, why]
		held[exempt] = int(held[exempt]) + 1
	return ""


#A foot measure from a point off the table to an anchor more than DIRECT_BLOCKS blocks away walks no grid at the anchor
#end with the table on, searches with the table off and no list held, and both give the same minutes.
static func _case_foot_target(res: Dictionary, t: TripAccess) -> void:
	var a: int = _foot_anchor(t, false)
	var q: Vector2 = t.anchors[a] if a >= 0 else Vector2.ZERO
	var qb: Vector2i = RouteMeasure.snap_block(q)
	var p: Vector2 = Vector2(-1.0, -1.0)
	var best: float = INF
	for k: int in t.anchors.size():
		var s: Vector2 = t.anchors[k] + Vector2(0.5, 0.5)
		var sb: Vector2i = RouteMeasure.snap_block(s)
		var d: float = Vector2(sb - qb).length()
		if a >= 0 and sb.x >= 0 and qb.x >= 0 and d > RouteMeasure.DIRECT_BLOCKS + 1 and d < best \
				and t.anchor_index(s) < 0:
			best = d
			p = s
	if p.x < 0.0:
		TestFixtures.check(res, "access: a foot measure to an anchor target searches no grid at the target end", false,
			"no anchor with every inward foot row walked and a start beyond the direct reach")
		return
	var on: Array = _target_walks(p, q, true)
	var off: Array = _target_walks(p, q, false, false)
	var warm_off: Array = _target_walks(p, q, false)
	TestFixtures.check(res, "access: a foot measure to an anchor target searches no grid at the target end",
		bool(on[2]) and bool(off[2]) and bool(warm_off[2]) and int(on[0]) == 0 and int(off[0]) > 0
		and int(on[1]) == int(off[1]) and int(on[1]) == int(warm_off[1]),
		"%s to %s searches on %d off %d warm off %d, minutes %d/%d/%d" % [str(p), str(q), int(on[0]), int(off[0]),
		int(warm_off[0]), int(on[1]), int(off[1]), int(warm_off[1])])


#[grid walks searched, minutes, found] of the normal foot measure from p to q, gates closed, after a measure that warms
#the walks out of p when warm; on switches the table.
static func _target_walks(p: Vector2, q: Vector2, on: bool, warm: bool = true) -> Array:
	RouteMeasure.use_trip_access(on)
	RouteMeasure.reset()
	if warm:
		RouteMeasure.foot(p, p + Vector2(1.0, 0.0), false, false, 0)
	var before: int = RouteMeasure.walk_searches()
	var r: Dictionary = RouteMeasure.foot(p, q, false, false, 0)
	var searched: int = RouteMeasure.walk_searches() - before
	RouteMeasure.use_trip_access(true)
	return [searched, int(r["minutes"]), bool(r["ok"]) and String(r["reason"]) == ""]


#A trail patch block inside a foot row window of an anchor makes its foot entry walks search, equal to a fresh search on
#the patched ground; with no patch they walk no grid.
static func _case_foot_patch(res: Dictionary, t: TripAccess) -> void:
	var a: int = _foot_anchor(t, true)
	if a < 0:
		TestFixtures.check(res, "access: a patched block in a foot row window forces the search", false, "no anchor")
		return
	var p: Vector2 = t.anchors[a]
	var r: int = -1
	for id: int in RouteMeasure.nearest_foot_nodes(MapData.routes(), p):
		if r < 0 and RouteMeasure.node_img(id) != p:
			r = t.entry_row(a, id, true, false)
	var link: Array = _free_cell(p)
	var inside: bool = r >= 0 and not link.is_empty() and t.window(r).has_point(Vector2i(int(link[0]), int(link[1])))
	var clear: int = _foot_searches(p)
	MapTrailPatch.apply([{"cells": link}])
	var patched: int = _foot_searches(p)
	var same: String = _served_vs_fresh(p, true, false, 0, RouteEdge.MODE_FOOT)
	MapTrailPatch.clear()
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	TestFixtures.check(res, "access: a patched block in a foot row window forces the search",
		inside and clear == 0 and patched > 0 and same == "", "%s cell %s inside %s searches clear %d patched %d %s" % [
		str(p), str(link), inside, clear, patched, same])


#Grid walks searched by the outward normal foot entry walks of p with the table on and the caches reset.
static func _foot_searches(p: Vector2) -> int:
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	var before: int = RouteMeasure.walk_searches()
	RouteMeasure.entry_walks(p, true, false, RouteEdge.MODE_FOOT, -1, {}, 0)
	return RouteMeasure.walk_searches() - before


#First sampled anchor whose normal foot row of the given direction to each nearest foot node off its point holds a walk,
#-1 when none.
static func _foot_anchor(t: TripAccess, outward: bool) -> int:
	var net: RouteNetwork = MapData.routes()
	for i: int in _spread(t.anchors.size(), SAMPLE_ANCHORS):
		var held: int = 0
		var walked: bool = true
		for id: int in RouteMeasure.nearest_foot_nodes(net, t.anchors[i]):
			if RouteMeasure.node_img(id) == t.anchors[i]:
				continue
			var leg: Variant = t.entry_leg(i, id, outward, false)
			walked = walked and leg is Dictionary and not (leg as Dictionary).is_empty()
			held += 1
		if walked and held > 1:
			return i
	return -1


#Foot measures between sampled anchor pairs, both classes, gates closed: the same result with the table on and off.
static func _case_foot_pins(res: Dictionary, t: TripAccess) -> void:
	var picks: PackedInt32Array = _spread(t.anchors.size(), 2 * FOOT_PAIRS)
	var bad: Array[String] = []
	var found: int = 0
	var measured: int = 0
	for k: int in range(0, picks.size() - 1, 2):
		var p: Vector2 = t.anchors[picks[k]]
		var q: Vector2 = t.anchors[picks[k + 1]]
		for exempt: bool in [false, true]:
			var on: Dictionary = _foot_of(p, q, exempt, true)
			var off: Dictionary = _foot_of(p, q, exempt, false)
			measured += 1
			found += 1 if bool(off["ok"]) else 0
			var same: bool = bool(on["ok"]) == bool(off["ok"]) and int(on["minutes"]) == int(off["minutes"]) \
				and String(on["reason"]) == String(off["reason"])
			var why: String = _same_legs(on["legs"], off["legs"]) if same else "result"
			if why != "" and bad.size() < 5:
				bad.append("%s to %s exempt %s: %d/%d min %s" % [str(p), str(q), exempt, int(on["minutes"]),
					int(off["minutes"]), why])
	TestFixtures.check(res, "access: foot measures equal with the table on and off",
		measured > 0 and found > 0 and bad.is_empty(),
		"%d measures, %d found %s" % [measured, found, str(bad)])


#"" when both leg lists hold the same legs in order, else the first leg that differs.
static func _same_legs(a: Array, b: Array) -> String:
	if a.size() != b.size():
		return "legs %d vs %d" % [a.size(), b.size()]
	for i: int in a.size():
		var why: String = _same_leg(a[i] as Dictionary, b[i] as Dictionary)
		if why != "":
			return "leg %d %s" % [i, why]
	return ""


static func _foot_of(p: Vector2, q: Vector2, exempt: bool, on: bool) -> Dictionary:
	RouteMeasure.use_trip_access(on)
	RouteMeasure.reset()
	var r: Dictionary = RouteMeasure.foot(p, q, false, exempt, 0)
	RouteMeasure.use_trip_access(true)
	return r


#entry_walks with a limit and floors on a sampled anchor: every node the table serves is in the searched list with the
#same leg; the node given floor 0 at the limit of its own minutes is served and the one whose floor leaves it a minute
#short is not.
static func _case_limited_rows(res: Dictionary, t: TripAccess) -> void:
	var p: Vector2 = Vector2.ZERO
	var walked: Array[Dictionary] = []
	RouteMeasure.use_trip_access(false)
	for a: int in _spread(t.anchors.size(), SAMPLE_ANCHORS):
		walked.clear()
		for e: Dictionary in RouteMeasure.entry_walks(t.anchors[a], true, false, TripPlanner.ROAD_MASK, -1, {}, 0):
			if not (e["leg"] as Dictionary).is_empty():
				walked.append(e)
		if walked.size() > 1:
			p = t.anchors[a]
			break
	if walked.size() < 2:
		RouteMeasure.use_trip_access(true)
		TestFixtures.check(res, "a limited entry walk serves only searched rows", false, "no anchor with two walks")
		return
	var n0: int = int(walked[0]["node"])
	var n1: int = int(walked[1]["node"])
	var limit: int = int(walked[0]["leg"]["minutes"])
	var floors: Dictionary = {n0: 0, n1: limit - int(walked[1]["leg"]["minutes"]) + 1}
	RouteMeasure.reset()
	var searched: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK, limit, floors, 0)
	RouteMeasure.use_trip_access(true)
	var served: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK, limit, floors, 0)
	var bad: Array[String] = []
	var has_n0: bool = false
	for e: Dictionary in served:
		has_n0 = has_n0 or int(e["node"]) == n0
		if int(e["node"]) == n1:
			bad.append("node %d served past its floor" % n1)
		var why: String = "not searched"
		for f: Dictionary in searched:
			if int(f["node"]) == int(e["node"]):
				why = _same_leg(e["leg"], f["leg"])
				break
		if why != "":
			bad.append("node %d %s" % [int(e["node"]), why])
	TestFixtures.check(res, "a limited entry walk with floors serves only searched rows with the same leg",
		has_n0 and bad.is_empty(), "%s limit %d served %d searched %d %s" % [str(p), limit, served.size(),
		searched.size(), str(bad)])


#Row windows under a trail patch: with a patch block far from every row of an anchor the rows serve (a raised copy shows
#they do) and the walks equal a fresh search; with a patch block inside a row window the row is skipped and the walks
#equal the fresh search on the patched ground; once the patch clears the next revision serves the rows again.
static func _case_patch_rows(res: Dictionary, t: TripAccess) -> void:
	var a: int = _walked_anchor(t)
	if a < 0:
		TestFixtures.check(res, "a trail patch skips only the rows whose window it meets", false, "no anchor")
		return
	var p: Vector2 = t.anchors[a]
	var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(MapData.routes(), p, TripPlanner.ROAD_MASK)
	var raised: TripAccess = _one_anchor(t, a, ids, 0)
	var span: Rect2i = _anchor_span(t, a, ids)
	var far_link: Array = _far_cell(t, span)
	var near_link: Array = _free_cell(p)
	var near_in: bool = not near_link.is_empty() and t.window(t.entry_row(a, ids[0], true, false)).has_point(
		Vector2i(int(near_link[0]), int(near_link[1])))
	MapTrailPatch.apply([{"cells": far_link}])
	var far_raised: bool = _serves(raised, p)
	var far_same: String = _served_vs_fresh(p, true, false, 0)
	MapTrailPatch.apply([{"cells": near_link}])
	var near_raised: bool = _serves(raised, p)
	var near_same: String = _served_vs_fresh(p, true, false, 0)
	MapTrailPatch.clear()
	var after_raised: bool = _serves(raised, p)
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	TestFixtures.check(res, "a trail patch far from every row of an anchor leaves its rows served and equal to a fresh search",
		not far_link.is_empty() and far_raised and far_same == "", "%s far %s raised %s %s" % [str(p), str(far_link),
		far_raised, far_same])
	TestFixtures.check(res, "a trail patch block inside a row window skips the row and the search equals a fresh one",
		near_in and not near_raised and near_same == "", "%s near %s in %s raised %s %s" % [str(p), str(near_link),
		near_in, near_raised, near_same])
	TestFixtures.check(res, "the revision a trail clear raises serves the rows again",
		after_raised and RouteMeasure.trip_access() != null, "raised %s" % after_raised)


#A guild hall reserve over an anchor skips its rows and the walks equal a fresh search; the rows serve once it clears.
#Prints the rows kept and skipped with the hall at the guild home.
static func _case_hall_rows(res: Dictionary, t: TripAccess) -> void:
	var a: int = _walked_anchor(t)
	var home: Vector2 = LocationPointCases.home_px()
	if a < 0 or GuildHallState.is_placed() or home.x < 0.0:
		TestFixtures.check(res, "a hall reserve over an anchor skips its rows", false, "no anchor, home or a hall stands")
		return
	var p: Vector2 = t.anchors[a]
	var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(MapData.routes(), p, TripPlanner.ROAD_MASK)
	var raised: TripAccess = _one_anchor(t, a, ids, 0)
	GuildHallState.place({"origin": Vector2i(p) - MapTerrainPatch.RESERVE_PX / 2})
	var over_raised: bool = _serves(raised, p)
	var over_same: String = _served_vs_fresh(p, true, false, 0)
	GuildHallState.clear()
	var clear_raised: bool = _serves(raised, p)
	GuildHallState.place({"origin": Vector2i(home) - MapTerrainPatch.RESERVE_PX / 2})
	var at_home: Vector2i = RouteMeasure.access_row_counts(t, 0)
	GuildHallState.clear()
	var none: Vector2i = RouteMeasure.access_row_counts(t, 0)
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	TestFixtures.check(res, "a hall reserve over an anchor skips its rows, the search equals a fresh one, a clear serves them",
		not over_raised and over_same == "" and clear_raised, "%s raised %s/%s %s" % [str(p), over_raised,
		clear_raised, over_same])
	TestFixtures.check(res, "with the hall reserve at the guild home some rows are skipped and the rest kept",
		at_home.x > 0 and at_home.y > 0 and none.y == 0, "home %s kept %d skipped %d, no hall kept %d skipped %d" % [
		str(home), at_home.x, at_home.y, none.x, none.y])


#A GATED row serves while every gate is closed and is skipped while one is open, where the walks equal a fresh search
#under those gate bits.
static func _case_gated_rows(res: Dictionary, t: TripAccess) -> void:
	var gated: int = 0
	var pick: int = -1
	for r: int in t.row_count():
		if t.gated(r):
			gated += 1
			if pick < 0 and (t.row_flags(r) & TripAccess.PAIR) == 0:
				pick = r
	var open: int = (1 << MapWallGates.count()) - 1
	if pick < 0 or open <= 0:
		TestFixtures.check(res, "a GATED entry row serves only while every gate is closed", false,
			"%d gated rows, %d gates" % [gated, MapWallGates.count()])
		return
	var a: int = t.row_anchor(pick)
	var outward: bool = (t.row_flags(pick) & TripAccess.OUTWARD) != 0
	var exempt: bool = (t.row_flags(pick) & TripAccess.EXEMPT) != 0
	var p: Vector2 = t.anchors[a]
	var raised: TripAccess = _one_anchor_dir(t, a, outward, exempt)
	RouteMeasure.use_trip_access(true, raised)
	var closed: bool = _raised_walks(p, outward, exempt, 0)
	RouteMeasure.use_trip_access(true, raised)
	var opened: bool = _raised_walks(p, outward, exempt, open)
	RouteMeasure.use_trip_access(true)
	var same: String = _served_vs_fresh(p, outward, exempt, open)
	RouteMeasure.reset()
	TestFixtures.check(res, "a GATED entry row serves while every gate is closed and is searched while one is open",
		closed and not opened and same == "", "%d gated rows, %s out %s exempt %s closed %s open %s %s" % [gated,
		str(p), outward, exempt, closed, opened, same])


#Row filter cost: every row of the table read once with a trail patch standing near an anchor, then again from the
#verdict cache; prints the mean microseconds of each pass.
static func _case_filter_cost(res: Dictionary, t: TripAccess) -> void:
	var link: Array = _free_cell(t.anchors[0])
	MapTrailPatch.apply([{"cells": link}])
	var t0: int = Time.get_ticks_usec()
	var first: Vector2i = RouteMeasure.access_row_counts(t, 0)
	var cold_us: float = float(Time.get_ticks_usec() - t0) / maxf(1.0, float(t.row_count()))
	t0 = Time.get_ticks_usec()
	var again: Vector2i = RouteMeasure.access_row_counts(t, 0)
	var warm_us: float = float(Time.get_ticks_usec() - t0) / maxf(1.0, float(t.row_count()))
	MapTrailPatch.clear()
	RouteMeasure.reset()
	TestFixtures.check(res, "the row filter reads a row in under 100 us with a patch standing, cached or not",
		not link.is_empty() and first == again and first.y > 0 and cold_us < 100.0 and warm_us < 100.0,
		"kept %d skipped %d, first %.2f us, cached %.2f us per row" % [first.x, first.y, cold_us, warm_us])


#True when every walked entry of p, outward and normal class, comes from the raised table (cost one above the search).
static func _serves(raised: TripAccess, p: Vector2) -> bool:
	RouteMeasure.use_trip_access(true, raised)
	var ok: bool = _raised_walks(p, true, false, 0)
	RouteMeasure.use_trip_access(true)
	return ok


static func _raised_walks(p: Vector2, outward: bool, exempt: bool, gates: int) -> bool:
	RouteMeasure.reset()
	var served: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1, {}, gates)
	RouteMeasure.use_trip_access(false)
	RouteMeasure.reset()
	var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1, {}, gates)
	RouteMeasure.use_trip_access(true)
	if served.is_empty() or served.size() != fresh.size():
		return false
	for i: int in served.size():
		if not (fresh[i]["leg"] as Dictionary).is_empty() and float(served[i]["cost"]) != float(fresh[i]["cost"]) + 1.0:
			return false
	return true


#"" when entry_walks of p under the baked table equal those with the table off, else the first difference.
static func _served_vs_fresh(p: Vector2, outward: bool, exempt: bool, gates: int,
		mask: int = TripPlanner.ROAD_MASK) -> String:
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	var served: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, mask, -1, {}, gates)
	RouteMeasure.use_trip_access(false)
	RouteMeasure.reset()
	var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, outward, exempt, mask, -1, {}, gates)
	RouteMeasure.use_trip_access(true)
	return _same_walks(served, fresh)


#First anchor whose outward normal row to each of its nearest road nodes holds a walk, -1 when none.
static func _walked_anchor(t: TripAccess) -> int:
	var net: RouteNetwork = MapData.routes()
	for i: int in t.anchors.size():
		var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, t.anchors[i], TripPlanner.ROAD_MASK)
		var held: bool = ids.size() > 1
		for id: int in ids:
			var leg: Variant = t.entry_leg(i, id, true, false)
			held = held and leg is Dictionary and not (leg as Dictionary).is_empty()
		if held:
			return i
	return -1


#Union of the windows of the outward normal rows of anchor a to ids.
static func _anchor_span(t: TripAccess, a: int, ids: PackedInt32Array) -> Rect2i:
	var span: Rect2i = Rect2i()
	for id: int in ids:
		var win: Rect2i = t.window(t.entry_row(a, id, true, false))
		span = win if not span.has_area() else span.merge(win)
	return span


#A free cell near the first anchor that lies at least 64 blocks off span; empty when none.
static func _far_cell(t: TripAccess, span: Rect2i) -> Array:
	var wide: Rect2i = span.grow(64)
	for p: Vector2 in t.anchors:
		if wide.has_point(MapSpace.img_to_block(p)):
			continue
		var link: Array = _free_cell(p)
		if not link.is_empty() and not wide.has_point(Vector2i(int(link[0]), int(link[1]))):
			return link
	return []


#A table of anchor a alone holding every row of one direction and class from t, each cost raised by 1, windows and
#GATED flags kept.
static func _one_anchor_dir(t: TripAccess, a: int, outward: bool, exempt: bool) -> TripAccess:
	var out: TripAccess = TripAccess.new()
	out.stamp()
	out.add_anchor(t.anchors[a])
	var flags: int = (TripAccess.OUTWARD if outward else 0) | (TripAccess.EXEMPT if exempt else 0)
	for id: int in RouteMeasure.nearest_foot_nodes(MapData.routes(), t.anchors[a], TripPlanner.ROAD_MASK):
		var r: int = t.row_of(a, id, flags)
		if r < 0:
			continue
		var leg: Dictionary = (t.leg_of(r, -1, -1) as Dictionary).duplicate()
		if not leg.is_empty():
			leg["cost"] = float(leg["cost"]) + 1.0
		out.add_row(0, id, flags, leg, t.window(r), t.gated(r))
	return out


#[bx, by, RoutePaint.DIRT] of the first block near p above MapTerrainPatch.MIN_LEVEL with no trail; empty when none.
static func _free_cell(p: Vector2) -> Array:
	var level: PackedByteArray = MapData.level_bytes()
	var img: Image = MapData.baked_image(&"trail_mask")
	var trail: PackedByteArray = img.get_data() if img != null else PackedByteArray()
	var w: int = MapData.block_level().get_width()
	var o: Vector2i = MapSpace.img_to_block(p)
	for r: int in 30:
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var c: Vector2i = o + Vector2i(dx, dy)
				var j: int = c.y * w + c.x
				if c.x >= 0 and c.y >= 0 and c.x < w and j < level.size() and j < trail.size() \
						and (level[j] & WalkGround.LEVEL_BITS) >= MapTerrainPatch.MIN_LEVEL and trail[j] == RoutePaint.NONE:
					return [c.x, c.y, RoutePaint.DIRT]
	return []


#Sampled pair rows, read from the table and through point_walk, against the walk with the table off; at least one
#sampled row holds a walk.
static func _case_pair_rows(res: Dictionary, t: TripAccess) -> void:
	var rows: PackedInt32Array = PackedInt32Array()
	var first_walked: int = -1
	for r: int in t.row_count():
		if (t.row_flags(r) & TripAccess.PAIR) != 0:
			rows.append(r)
			if first_walked < 0 and t.has_walk(r):
				first_walked = r
	var sample: PackedInt32Array = PackedInt32Array()
	for k: int in _spread(rows.size(), SAMPLE_PAIRS):
		sample.append(rows[k])
	if first_walked >= 0 and not sample.has(first_walked):
		sample.append(first_walked)
	var bad: Array[String] = []
	var walked: int = 0
	for r: int in sample:
		var a: int = t.row_anchor(r)
		var b: int = t.row_other(r)
		var p: Vector2 = t.anchors[a]
		var q: Vector2 = t.anchors[b]
		var exempt: bool = (t.row_flags(r) & TripAccess.EXEMPT) != 0
		var row: Variant = t.pair_leg(a, b, exempt, -1, -1)
		RouteMeasure.use_trip_access(true)
		var served: Dictionary = RouteMeasure.point_walk(p, q, -1, -1, exempt, -1, 0)
		RouteMeasure.use_trip_access(false)
		var fresh: Dictionary = RouteMeasure.point_walk(p, q, -1, -1, exempt, -1, 0)
		var why: String = "no row" if not (row is Dictionary) else _same_leg(row as Dictionary, fresh)
		if why == "":
			why = _same_leg(served, fresh)
		if why == "" and not fresh.is_empty():
			walked += 1
		if why != "" and bad.size() < 5:
			bad.append("%s to %s exempt %s: %s" % [str(p), str(q), exempt, why])
	RouteMeasure.use_trip_access(true)
	TestFixtures.check(res, "sampled pair rows equal a fresh point walk and at least one holds a walk",
		not sample.is_empty() and walked > 0 and bad.is_empty(), "%d of %d pair rows, %d walked %s" % [sample.size(),
		rows.size(), walked, str(bad)])


#The baked folder: under FOLDER_STOP bytes, each file under FILE_STOP. Prints the bytes of each file, the index load and
#shard first use milliseconds, the static memory of the index and of every shard, and the microseconds of a row read:
#the best mean of 3 reads of every row and the best of 10 reads of the longest row.
static func _case_coded_file(res: Dictionary) -> void:
	var sizes: PackedStringArray = PackedStringArray()
	var bytes: int = 0
	var largest: int = 0
	for file: String in DirAccess.get_files_at(TripAccess.DIR):
		var f: FileAccess = FileAccess.open(TripAccess.DIR + file, FileAccess.READ)
		var n: int = f.get_length() if f != null else 0
		sizes.append("%s %d" % [file, n])
		bytes += n
		largest = maxi(largest, n)
	var mem0: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var t: TripAccess = null
	var index_ms: float = INF
	var index_mb: float = 0.0
	var mem_mb: float = 0.0
	var first: PackedFloat64Array = PackedFloat64Array()
	for k: int in LOAD_TRIES:
		var t1: int = Time.get_ticks_usec()
		var tk: TripAccess = TripAccess.load_baked()
		index_ms = minf(index_ms, (Time.get_ticks_usec() - t1) / 1000.0)
		if k == 0:
			t = tk
			index_mb = (Performance.get_monitor(Performance.MEMORY_STATIC) - mem0) / 1048576.0
			first.resize(tk.shard_count() if tk != null else 0)
			first.fill(INF)
		for s: int in mini(first.size(), tk.shard_count() if tk != null else 0):
			t1 = Time.get_ticks_usec()
			var sh0: TripAccessShard = tk.shard(s)
			if sh0 != null and sh0.row_count() > 0:
				tk.row_of(sh0.row_anchor(0), sh0.row_other(0), sh0.row_flags(0))
			first[s] = minf(first[s], (Time.get_ticks_usec() - t1) / 1000.0)
		if k == 0:
			mem_mb = (Performance.get_monitor(Performance.MEMORY_STATIC) - mem0) / 1048576.0
	var first_ms: float = 0.0
	for ms: float in first:
		first_ms = maxf(first_ms, ms)
	var t0: int = 0
	var mean_us: float = INF
	var long_us: float = INF
	var rows: int = t.row_count() if t != null else 0
	if rows > 0:
		var longest: int = 0
		for r: int in rows:
			longest = r if t.walk_size(r) > t.walk_size(longest) else longest
		for k: int in 3:
			t0 = Time.get_ticks_usec()
			for r: int in rows:
				t.leg_of(r, -1, -1)
			mean_us = minf(mean_us, float(Time.get_ticks_usec() - t0) / rows)
		for k: int in 10:
			t0 = Time.get_ticks_usec()
			t.leg_of(longest, -1, -1)
			long_us = minf(long_us, float(Time.get_ticks_usec() - t0))
	print("trip access files: %s, total %d bytes" % [", ".join(sizes), bytes])
	print("trip access load: index %.2f ms, shard first use %.2f ms at most, static memory %.3f MB index, %.1f MB all"
		% [index_ms, first_ms, index_mb, mem_mb] + " shards, row read %.1f us mean, %.1f us longest row" % [mean_us, long_us])
	TestFixtures.check(res, "shards: the folder is under %d bytes and each file under %d bytes" % [FOLDER_STOP, FILE_STOP],
		t != null and bytes > 0 and bytes < FOLDER_STOP and largest < FILE_STOP, "%d bytes, largest %d" % [bytes, largest])
	TestFixtures.check(res, "shards: the index loads in under %.0f ms and each shard in under %.0f ms on first use"
		% [INDEX_MS, FIRST_USE_MS], t != null and index_ms < INDEX_MS and first_ms < FIRST_USE_MS,
		"%.2f ms, %.2f ms" % [index_ms, first_ms])
	TestFixtures.check(res, "shards: the index holds under %.1f MB of static memory and the index with every shard read"
		% INDEX_MB + " under %.0f MB" % SHARDS_MB, t != null and index_mb < INDEX_MB and mem_mb < SHARDS_MB,
		"%.3f MB, %.1f MB" % [index_mb, mem_mb])
	TestFixtures.check(res, "coded: a row reads in under %.0f us on average" % READ_MEAN_US, mean_us < READ_MEAN_US,
		"%.1f us" % mean_us)
	TestFixtures.check(res, "coded: the longest row reads in under %.0f us" % READ_LONG_US, long_us < READ_LONG_US,
		"%.1f us" % long_us)
	var held: bool = false
	var padded: bool = false
	var sh: TripAccessShard = null
	for s: int in t.shard_count() if t != null else 0:
		sh = t.shard(s) if sh == null or sh.firsts.is_empty() else sh
	if sh != null and not sh.firsts.is_empty():
		var bad: TripAccessShard = sh.duplicate() as TripAccessShard
		var md5: PackedStringArray = PackedStringArray([t.net_md5, t.cuts_md5])
		var r: int = 0
		while r < bad.row_count() - 1 and not (bad.has_walk(r) and not bad.is_raw(r)):
			r += 1
		var fits: bool = bad.fits(md5, t.anchors.size())
		var at: int = bad.heads[r * TripAccess.HEAD + 4]
		bad.heads[r * TripAccess.HEAD + 4] = bad.firsts.size()
		held = fits and bad.has_walk(r) and not bad.fits(md5, t.anchors.size())
		bad.heads[r * TripAccess.HEAD + 4] = at
		bad.costs = PackedFloat64Array()
		var walk: Array = bad.walk_of(t.anchors, r)
		var ww: PackedFloat32Array = walk[1]
		bad.costs.resize(TripAccess.CLASSES + 1)
		padded = bad.fits(md5, t.anchors.size()) == false and is_nan(ww[ww.size() - 1])
	TestFixtures.check(res, "coded: a walk index outside its arrays fails the header check", held)
	TestFixtures.check(res, "coded: a class past the cost table reads NAN and a table over %d classes fails the header"
		% TripAccess.CLASSES + " check", padded)


#Every coded row of every shard rebuilds the block centres of its steps bit for bit from the stepped pixel offsets.
static func _case_replay_centres(res: Dictionary, t: TripAccess) -> void:
	var rows: int = 0
	var bad: Array[String] = []
	for s: int in t.shard_count():
		var sh: TripAccessShard = t.shard(s)
		for r: int in sh.row_count() if sh != null else 0:
			var centres: PackedVector2Array = sh.walk_centres(r)
			if centres.is_empty():
				continue
			rows += 1
			var got: PackedVector2Array = sh.walk_of(t.anchors, r)[0]
			if got.slice(1, got.size() - 1) != centres and bad.size() < 5:
				bad.append("shard %d row %d" % [s, r])
	TestFixtures.check(res, "coded: every coded row rebuilds its block centres bit for bit (%d rows)" % rows,
		rows > 0 and bad.is_empty(), str(bad))


#A spread sample of the walked rows and the longest row, each read from the table against a fresh search with the
#table off: the same points and w.
static func _case_coded_rows(res: Dictionary, t: TripAccess) -> void:
	var walked: PackedInt32Array = PackedInt32Array()
	var longest: int = -1
	for r: int in t.row_count():
		if t.has_walk(r):
			walked.append(r)
			if longest < 0 or t.walk_size(r) > t.walk_size(longest):
				longest = r
	var sample: PackedInt32Array = PackedInt32Array()
	for k: int in _spread(walked.size(), CODED_SAMPLE):
		sample.append(walked[k])
	if longest >= 0 and not sample.has(longest):
		sample.append(longest)
	var bad: Array[String] = []
	RouteMeasure.use_trip_access(false)
	RouteMeasure.reset()
	for r: int in sample:
		var fresh: Dictionary = _fresh_leg(t, r)
		var row: Dictionary = t.leg_of(r, -1, -1) as Dictionary
		var same: bool = not fresh.is_empty() and row["pts"] == fresh["pts"] and row["w"] == fresh["w"]
		if not same and bad.size() < 5:
			bad.append("row %d raw %s points %d/%d" % [r, t.is_raw(r), t.walk_size(r),
				(fresh.get("pts", PackedVector2Array()) as PackedVector2Array).size()])
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	print("trip access coded: %d walked rows, %d raw, longest row %d with %d points" % [walked.size(), t.raw_count(),
		longest, t.walk_size(longest) if longest >= 0 else 0])
	TestFixtures.check(res, "coded: %d sampled baked rows and the longest rebuild to the points and w of a fresh search"
		% CODED_SAMPLE, sample.size() >= CODED_SAMPLE and bad.is_empty(), "%d rows %s" % [sample.size(), str(bad)])
	var most: int = t.walk_size(longest) if longest >= 0 else 0
	TestFixtures.check(res, "coded: %d walked rows, %d raw, the longest walk %d points"
		% [CODED_WALKED, CODED_RAW, CODED_LONGEST],
		walked.size() == CODED_WALKED and t.raw_count() == CODED_RAW and most == CODED_LONGEST,
		"%d walked, %d raw, longest %d" % [walked.size(), t.raw_count(), most])


#The walk of row r of t searched again with the table off; empty when none.
static func _fresh_leg(t: TripAccess, r: int) -> Dictionary:
	var flags: int = t.row_flags(r)
	var exempt: bool = (flags & TripAccess.EXEMPT) != 0
	var p: Vector2 = t.anchors[t.row_anchor(r)]
	if (flags & TripAccess.PAIR) != 0:
		return RouteMeasure.point_walk(p, t.anchors[t.row_other(r)], -1, -1, exempt, -1, 0)
	for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
		for e: Dictionary in RouteMeasure.entry_walks(p, (flags & TripAccess.OUTWARD) != 0, exempt, mask, -1, {}, 0):
			if int(e["node"]) == t.row_other(r):
				return e["leg"] as Dictionary
	return {}


#A walked row of t added to a table as it is and with one w value moved: the first is coded, the second stored raw,
#and both read back equal to the leg added.
static func _case_coded_raw(res: Dictionary, t: TripAccess) -> void:
	var r: int = -1
	for k: int in t.row_count():
		if r < 0 and t.has_walk(k) and not t.is_raw(k):
			r = k
	if r < 0:
		TestFixtures.check(res, "coded: a leg that cannot be coded is stored raw and reads back equal", false, "no coded row")
		return
	var leg: Dictionary = (t.leg_of(r, -1, -1) as Dictionary).duplicate(true)
	var bent: Dictionary = leg.duplicate(true)
	var bw: PackedFloat32Array = bent["w"] as PackedFloat32Array
	bw[1] += 0.25
	bent["w"] = bw
	var out: TripAccess = TripAccess.new()
	out.anchors = t.anchors.duplicate()
	var flags: int = t.row_flags(r) & TripAccess.KEY_MASK
	out.add_row(t.row_anchor(r), t.row_other(r), flags, leg, t.window(r), t.gated(r))
	out.add_row(t.row_anchor(r), t.row_other(r), flags ^ TripAccess.EXEMPT, bent, t.window(r), t.gated(r))
	var coded: String = _same_leg(out.leg_of(0, -1, -1) as Dictionary, leg)
	var raw: String = _same_leg(out.leg_of(1, -1, -1) as Dictionary, bent)
	TestFixtures.check(res, "coded: a leg that cannot be coded is stored raw and reads back equal",
		not out.is_raw(0) and out.is_raw(1) and coded == "" and raw == "", "row %d raw %s %s, bent raw %s %s" % [r,
		out.is_raw(0), coded, out.is_raw(1), raw])


#Up to count indices spread over 0..size-1 in rising order without repeats.
static func _spread(size: int, count: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for k: int in mini(size, count):
		out.append(floori(float(k) * float(size) / float(mini(size, count))))
	return out


#A table that lacks one node row of an anchor searches every walk of it; with every row held it serves the rows.
static func _case_missing_row(res: Dictionary, t: TripAccess) -> void:
	var net: RouteNetwork = MapData.routes()
	var a: int = -1
	var ids: PackedInt32Array = PackedInt32Array()
	for i: int in t.anchors.size():
		ids = RouteMeasure.nearest_foot_nodes(net, t.anchors[i], TripPlanner.ROAD_MASK)
		var held: bool = ids.size() > 1
		for id: int in ids:
			var leg: Variant = t.entry_leg(i, id, true, false)
			held = held and leg is Dictionary and not (leg as Dictionary).is_empty()
		if held:
			a = i
			break
	if a < 0:
		TestFixtures.check(res, "a missing row falls back to the search", false, "no anchor with every row walked")
		return
	var p: Vector2 = t.anchors[a]
	RouteMeasure.use_trip_access(false)
	var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK, -1, {}, 0)
	var part: TripAccess = _one_anchor(t, a, ids, 1)
	var full: TripAccess = _one_anchor(t, a, ids, 0)
	RouteMeasure.use_trip_access(true, part)
	var missing: String = _same_walks(RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK, -1, {}, 0), fresh)
	RouteMeasure.use_trip_access(true, full)
	var served: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK, -1, {}, 0)
	RouteMeasure.use_trip_access(true)
	var raised: bool = served.size() == fresh.size() and not served.is_empty() \
		and float(served[0]["cost"]) == float(fresh[0]["cost"]) + 1.0
	TestFixtures.check(res, "a missing row falls back to the search and a held row is served without one",
		part.entry_leg(0, ids[0], true, false) == null and missing == "" and raised, "%s %s raised %s" % [str(p),
		missing, raised])


#A table of anchor a alone holding its outward normal rows from node ids[skip] on, each cost raised by 1.
static func _one_anchor(t: TripAccess, a: int, ids: PackedInt32Array, skip: int) -> TripAccess:
	var out: TripAccess = TripAccess.new()
	out.stamp()
	out.add_anchor(t.anchors[a])
	for k: int in range(skip, ids.size()):
		var leg: Dictionary = (t.entry_leg(a, ids[k], true, false) as Dictionary).duplicate()
		leg["cost"] = float(leg["cost"]) + 1.0
		out.add_row(0, ids[k], TripAccess.OUTWARD, leg, t.window(t.entry_row(a, ids[k], true, false)))
	return out


static func _same_walks(a: Array[Dictionary], b: Array[Dictionary]) -> String:
	if a.size() != b.size():
		return "size %d vs %d" % [a.size(), b.size()]
	for i: int in a.size():
		if int(a[i]["node"]) != int(b[i]["node"]) or float(a[i]["cost"]) != float(b[i]["cost"]):
			return "entry %d node %d/%d cost %f/%f" % [i, int(a[i]["node"]), int(b[i]["node"]), float(a[i]["cost"]),
				float(b[i]["cost"])]
		var why: String = _same_leg(a[i]["leg"], b[i]["leg"])
		if why != "":
			return "entry %d %s" % [i, why]
	return ""


#"" when both legs hold the same keys and values, else the first key that differs.
static func _same_leg(a: Dictionary, b: Dictionary) -> String:
	if a.size() != b.size():
		return "keys %s vs %s" % [str(a.keys()), str(b.keys())]
	for k: Variant in a:
		if not b.has(k) or typeof(a[k]) != typeof(b[k]) or a[k] != b[k]:
			return "key %s" % str(k)
	return ""


#Two starts within RouteMeasure.DIRECT_BLOCKS of each other and the anchor nearest the first, baked as 1, 2 and 3 job
#slices in this process, each slice on reset measure caches as in its own worker process: every merge holds the same
#arrays and each row equals the baked row of its key; the pair rows the two starts share sit in both parts of the 2
#slice bake and once in its merge; a missing or short part fails it.
static func _case_jobs(res: Dictionary, t: TripAccess) -> void:
	var spots: PackedVector2Array = _job_anchors(t)
	if spots.size() < 3:
		TestFixtures.check(res, "jobs: two starts within reach of each other and a third anchor are found", false,
			"found %d" % spots.size())
		return
	var spec: Dictionary = TripAccessJobs.make_spec(_bare(spots), PackedInt32Array([0, 1]), BakeTripAccess.gate_blocks())
	var net: RouteNetwork = MapData.routes()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(JOBS_DIR))
	RouteMeasure.use_trip_access(false)
	var merged: Array[TripAccess] = []
	var errs: Array[String] = []
	var in_parts: int = 0
	var faults: Array[String] = []
	for count: int in [1, 2, 3]:
		TripAccessJobs.clear_dir(JOBS_DIR)
		for k: int in count:
			RouteMeasure.reset()
			TripAccessJobs.write_var(TripAccessJobs.part_path(JOBS_DIR, k), TripAccessJobs.bake_slice(spec, k, count, net))
		var m: TripAccess = _bare(spots)
		errs.append(TripAccessJobs.merge(m, spec, JOBS_DIR, count))
		merged.append(m)
		if count == 2:
			for k: int in count:
				var part: Dictionary = TripAccessJobs.read_var(TripAccessJobs.part_path(JOBS_DIR, k))
				in_parts += _key_rows(part.get("heads", PackedInt32Array()) as PackedInt32Array, 0, 1, TripAccess.PAIR)
			faults = _part_faults(spec, spots)
	RouteMeasure.use_trip_access(true)
	TripAccessJobs.clear_dir(JOBS_DIR)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(JOBS_DIR))
	var one: TripAccess = merged[0]
	var differs: Array[String] = []
	for i: int in range(1, merged.size()):
		differs.append_array(_differing_arrays(merged[i], one))
	var same: bool = "".join(errs) == "" and errs.size() == 3 and differs.is_empty() and one.row_count() == JOB_ROWS \
		and one.pair_count() == JOB_PAIR_ROWS and one.point_count() == JOB_POINTS
	var bad: String = _jobs_vs_baked(t, one)
	print("trip access jobs: %d rows, %d pair rows, %d points over 3 anchors" % [one.row_count(), one.pair_count(),
		one.point_count()])
	TestFixtures.check(res, "jobs: a small anchor set baked as 1, 2 and 3 slices merges to the same table",
		same and bad == "", "merge %s rows %d %d %d differ %s %s" % [str(errs), one.row_count(),
		merged[1].row_count(), merged[2].row_count(), str(differs), bad])
	var once: bool = true
	for key: Vector3i in [Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 1), Vector3i(1, 0, 1)]:
		var flags: int = TripAccess.PAIR | (TripAccess.EXEMPT if key.z == 1 else 0)
		once = once and _key_rows(merged[1].shard(0).heads, key.x, key.y, flags) == 1
	var keys: Dictionary = {}
	for r: int in merged[1].row_count():
		keys[Vector3i(merged[1].row_anchor(r), merged[1].row_other(r), merged[1].row_flags(r) & TripAccess.KEY_MASK)] = true
	TestFixtures.check(res, "jobs: a start pair couple shared by two starts is stored once",
		in_parts == 2 and once and keys.size() == merged[1].row_count(), "in parts %d once %s keys %d rows %d" % [
		in_parts, once, keys.size(), merged[1].row_count()])
	TestFixtures.check(res, "jobs: a damaged, short or missing part fails the step", faults.size() == 4
		and not faults.has(""), str(faults))
	_case_reuse_merge(res, spec, one, net)


#Merge results of the 2 slice parts in JOBS_DIR with part 0 holding job row ends that fall, then a walked row whose
#walk offset lies past its walk arrays (array sizes kept both times), then part 1 cut short by its last job and removed.
static func _part_faults(spec: Dictionary, spots: PackedVector2Array) -> Array[String]:
	var out: Array[String] = []
	var first: String = TripAccessJobs.part_path(JOBS_DIR, 0)
	var whole: Dictionary = TripAccessJobs.read_var(first)
	var fall: Dictionary = whole.duplicate(true)
	var row_ends: PackedInt32Array = fall.get("ends", PackedInt32Array()) as PackedInt32Array
	if row_ends.size() > 1:
		row_ends[0] = row_ends[1] + 1
	fall["ends"] = row_ends
	out.append(_damaged_merge(spec, spots, first, fall) if row_ends.size() > 1 else "")
	var far: Dictionary = whole.duplicate(true)
	var heads: PackedInt32Array = far.get("heads", PackedInt32Array()) as PackedInt32Array
	var walked: int = -1
	for h: int in range(0, heads.size(), TripAccess.HEAD):
		if walked < 0 and (heads[h + 2] & TripAccess.WALKED) != 0:
			walked = h
	if walked >= 0:
		heads[walked + 4] = heads.size() + 1
	far["heads"] = heads
	out.append(_damaged_merge(spec, spots, first, far) if walked >= 0 else "")
	TripAccessJobs.write_var(first, whole)
	var path: String = TripAccessJobs.part_path(JOBS_DIR, 1)
	var part: Dictionary = TripAccessJobs.read_var(path)
	var ends: PackedInt32Array = part.get("ends", PackedInt32Array()) as PackedInt32Array
	part["ends"] = ends.slice(0, ends.size() - 1)
	TripAccessJobs.write_var(path, part)
	var short: TripAccess = _bare(spots)
	var why: String = TripAccessJobs.merge(short, spec, JOBS_DIR, 2)
	out.append(why if short.row_count() == 0 else "rows added")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var missing: TripAccess = _bare(spots)
	why = TripAccessJobs.merge(missing, spec, JOBS_DIR, 2)
	out.append(why if missing.row_count() == 0 else "rows added")
	return out


#Merge result of the 2 slice parts in JOBS_DIR with part stored at path; "rows added" when the merge took rows.
static func _damaged_merge(spec: Dictionary, spots: PackedVector2Array, path: String, part: Dictionary) -> String:
	TripAccessJobs.write_var(path, part)
	var m: TripAccess = _bare(spots)
	var why: String = TripAccessJobs.merge(m, spec, JOBS_DIR, 2)
	return why if m.row_count() == 0 else "rows added"


#Names of the row arrays of a and b whose bytes differ.
static func _differing_arrays(a: TripAccess, b: TripAccess) -> Array[String]:
	var out: Array[String] = []
	var keys: Array[String] = ["anchors", "pool"]
	for key: String in keys:
		if var_to_bytes(a.get(key)) != var_to_bytes(b.get(key)):
			out.append(key)
	for key: String in TripAccess.ROW_KEYS:
		if var_to_bytes(a.shard(0).get(key)) != var_to_bytes(b.shard(0).get(key)):
			out.append(key)
	return out


static func _bare(spots: PackedVector2Array) -> TripAccess:
	var out: TripAccess = TripAccess.new()
	for p: Vector2 in spots:
		out.add_anchor(p)
	return out


static func _key_rows(heads: PackedInt32Array, a: int, b: int, flags: int) -> int:
	var n: int = 0
	for h: int in range(0, heads.size(), TripAccess.HEAD):
		n += 1 if heads[h] == a and heads[h + 1] == b and (heads[h + 2] & TripAccess.KEY_MASK) == flags else 0
	return n


#The two pair row starts of the baked table nearest each other within RouteMeasure.DIRECT_BLOCKS, then the anchor
#nearest the first; empty when no two starts are that close.
static func _job_anchors(t: TripAccess) -> PackedVector2Array:
	var starts: PackedVector2Array = PackedVector2Array()
	BakeTripAccess.anchor_points(MapData.routes(), MapAirLandings.load_baked(), starts)
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	for i: int in starts.size():
		for j: int in range(i + 1, starts.size()):
			var d: float = _block_gap(starts[i], starts[j])
			if d > 0.0 and d <= RouteMeasure.DIRECT_BLOCKS and d < best_d and t.anchor_index(starts[i]) >= 0 \
					and t.anchor_index(starts[j]) >= 0:
				best_d = d
				best = Vector2i(i, j)
	if best.x < 0:
		return PackedVector2Array()
	var out: PackedVector2Array = PackedVector2Array([starts[best.x], starts[best.y]])
	var near: int = -1
	var near_d: float = INF
	for a: int in t.anchors.size():
		var d: float = _block_gap(out[0], t.anchors[a])
		if d > 0.0 and d < near_d and not out.has(t.anchors[a]):
			near_d = d
			near = a
	if near >= 0:
		out.append(t.anchors[near])
	return out


#Snapped block distance of p and q, INF when either does not snap.
static func _block_gap(p: Vector2, q: Vector2) -> float:
	var pb: Vector2i = RouteMeasure.snap_block(p)
	var qb: Vector2i = RouteMeasure.snap_block(q)
	return INF if pb.x < 0 or qb.x < 0 else Vector2(pb - qb).length()


#"" when every row of m equals the row of the baked table t with the same anchors, node and key bits: flags, minutes,
#numbers, window and leg; else the first row that differs.
static func _jobs_vs_baked(t: TripAccess, m: TripAccess) -> String:
	for r: int in m.row_count():
		var bits: int = m.row_flags(r)
		var a: int = t.anchor_index(m.anchors[m.row_anchor(r)])
		var b: int = t.anchor_index(m.anchors[m.row_other(r)]) if (bits & TripAccess.PAIR) != 0 else m.row_other(r)
		var tr: int = t.row_of(a, b, bits)
		if tr < 0:
			return "row %d: no baked row" % r
		var why: String = _same_leg(t.leg_of(tr, -1, -1) as Dictionary, m.leg_of(r, -1, -1) as Dictionary)
		if t.row_flags(tr) != bits or t.row_minutes(tr) != m.row_minutes(r) or t.window(tr) != m.window(r) \
				or t.row_nums(tr) != m.row_nums(r) or why != "":
			return "row %d: baked row %d differs %s" % [r, tr, why]
	return ""


#A changed block inside a row window marks the job of that row stale; a job whose windows all miss the tile of the
#changed block is kept; only the jobs with a window on that tile go stale. The sample is SAMPLE_SHARE of the kept jobs.
static func _case_reuse_windows(res: Dictionary, t: TripAccess) -> void:
	var spec: Dictionary = {"anchors": t.anchors, "starts": _start_list(t)}
	var rows: Array[PackedInt32Array] = TripAccessJobs.job_rows(t, spec)
	var w: int = MapConst.BLOCKS_X
	var level: PackedByteArray = MapTestFixtures.baked_bytes("block_level")
	var tiles: PackedByteArray = TripAccessJobs.tile_digests({"block_level": level}, w, MapConst.BLOCKS_Y)
	var inputs: PackedByteArray = PackedByteArray()
	inputs.resize(rows.size() * TripAccessJobs.DIGEST_BYTES)
	inputs.fill(0)
	var record: Dictionary = {"rev": TripAccessJobs.REUSE_REV, "base": "base", "tiles": tiles, "jobs": inputs}
	var calm: PackedByteArray = TripAccessJobs.reused_jobs(t, rows, record, "base", tiles, inputs, w)
	var x: int = -1
	for j: int in rows.size():
		if x < 0 and not rows[j].is_empty() and t.window(rows[j][0]).has_area():
			x = j
	var win: Rect2i = t.window(rows[x][0]) if x >= 0 else Rect2i()
	var b: Vector2i = win.get_center()
	var bumped: PackedByteArray = level.duplicate()
	bumped[b.y * w + b.x] = bumped[b.y * w + b.x] ^ 1
	var moved: PackedByteArray = TripAccessJobs.tile_digests({"block_level": bumped}, w, MapConst.BLOCKS_Y)
	var flags: PackedByteArray = TripAccessJobs.reused_jobs(t, rows, record, "base", moved, inputs, w)
	var tile: Rect2i = Rect2i(b / TripAccessJobs.TILE * TripAccessJobs.TILE, Vector2i.ONE * TripAccessJobs.TILE)
	var want: int = 0
	var y: int = -1
	for j: int in rows.size():
		var meets: bool = false
		for r: int in rows[j]:
			meets = meets or tile.intersects(t.window(r))
		want += 1 if meets else 0
		y = j if y < 0 and not meets and not rows[j].is_empty() else y
	var stale: int = flags.count(0)
	var changed: int = TripAccessJobs.changed_tiles(record, moved).size()
	print("trip access reuse: %d jobs, %d stale after one changed block at %s, %d jobs searched as the sample"
		% [rows.size(), stale, str(b), TripAccessJobs.sample_jobs(flags, TripAccessJobs.SAMPLE_SHARE, 7).size()])
	TestFixtures.check(res, "reuse: a changed block inside a row window marks its job stale", x >= 0 and calm.count(0) == 0
		and changed == 1 and flags[x] == 0 and stale == want and rows.size() == REUSE_JOBS and stale == REUSE_STALE,
		"job %d block %s changed tiles %d stale %d of %d want %d, pinned %d of %d" % [x, str(b), changed, stale,
		rows.size(), want, REUSE_STALE, REUSE_JOBS])
	var sample: PackedInt32Array = TripAccessJobs.sample_jobs(flags, TripAccessJobs.SAMPLE_SHARE, 7)
	var sampled_kept: bool = sample.size() == ceili((rows.size() - stale) * TripAccessJobs.SAMPLE_SHARE)
	for j: int in sample:
		sampled_kept = sampled_kept and flags[j] == 1
	TestFixtures.check(res, "reuse: a changed block outside every window of a job keeps it, and %.0f%% of the kept jobs"
		% (TripAccessJobs.SAMPLE_SHARE * 100.0) + " are searched again", y >= 0 and flags[y] == 1 and sampled_kept,
		"job %d sample %d" % [y, sample.size()])


#Moving the nearest road node of an anchor changes the input digest of that anchor job and marks it stale; an anchor far
#from the node keeps its job.
static func _case_reuse_node(res: Dictionary, t: TripAccess) -> void:
	var net: RouteNetwork = MapData.routes()
	var near: Vector2 = t.anchors[_walked_anchor(t)]
	var far: Vector2 = near
	for p: Vector2 in t.anchors:
		far = p if p.distance_squared_to(near) > far.distance_squared_to(near) else far
	var spec: Dictionary = {"anchors": PackedVector2Array([near, far]), "starts": PackedInt32Array()}
	var before: PackedByteArray = TripAccessJobs.job_inputs(spec, net)
	var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, near, TripPlanner.ROAD_MASK)
	var copy: RouteNetwork = net.duplicate(true) as RouteNetwork
	var node: RouteNode = copy.node(ids[0]) if not ids.is_empty() else null
	if node != null:
		node.pos += Vector3(1.0, 0.0, 1.0)
	var after: PackedByteArray = TripAccessJobs.job_inputs(spec, copy)
	RouteMeasure.nearest_foot_nodes(net, near, TripPlanner.ROAD_MASK)
	var rows: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var record: Dictionary = {"rev": TripAccessJobs.REUSE_REV, "base": "base", "tiles": PackedByteArray(), "jobs": before}
	var flags: PackedByteArray = TripAccessJobs.reused_jobs(t, rows, record, "base", PackedByteArray(), after, 1)
	var same: PackedByteArray = TripAccessJobs.reused_jobs(t, rows, record, "base", PackedByteArray(), before, 1)
	TestFixtures.check(res, "reuse: a moved node marks the anchors near it stale", node != null and far != near
		and flags == PackedByteArray([0, 1]) and same == PackedByteArray([1, 1]), "node %d flags %s %s" % [
		ids[0] if not ids.is_empty() else -1, str(flags), str(same)])


#Saving the table into a folder that holds the same files writes none of them; a changed row rewrites only its
#shard. The reuse record is written once and then left as it is.
static func _case_reuse_save(res: Dictionary, t: TripAccess) -> void:
	var dir: String = REUSE_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var first: String = t.save_to(dir)
	var all: int = t.written_files()
	var again: String = t.save_to(dir)
	var none: int = t.written_files()
	var copy: TripAccess = TripAccess.load_index(dir)
	var sh: TripAccessShard = copy.shard(copy.shard_count() - 1) if copy != null else null
	if sh != null and sh.row_count() > 0:
		sh.heads[3] += 1
	var one: String = copy.save_to(dir) if copy != null else "no copy"
	var changed: int = copy.written_files() if copy != null else -1
	var rec: Dictionary = TripAccessJobs.make_record("base", PackedByteArray([1, 2]), PackedByteArray([3]), dir)
	var made: int = TripAccessJobs.write_changed(dir + TripAccessJobs.REUSE_FILE, rec)
	var kept: int = TripAccessJobs.write_changed(dir + TripAccessJobs.REUSE_FILE, rec)
	var names: Array = (rec["files"] as Dictionary).keys()
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.trim_suffix("/")))
	TestFixtures.check(res, "reuse: a bake with no change rewrites no shard", first + again + one == ""
		and all == t.shard_count() + 1 and none == 0 and changed == 1 and made == 1 and kept == 0
		and names.size() == t.shard_count() + 1,
		"written %d then %d then %d, record %d %d, %d files '%s'" % [all, none, changed, made, kept, names.size(),
		first + again + one])


#Jobs kept from the full search table one and jobs searched again merge to one; a kept row that differs from its fresh
#search fails the merge, adds no row and removes the reuse record; another merge fault keeps the record.
static func _case_reuse_merge(res: Dictionary, spec: Dictionary, one: TripAccess, net: RouteNetwork) -> void:
	var rows: Array[PackedInt32Array] = TripAccessJobs.job_rows(one, spec)
	var kept: Dictionary = {}
	for j: int in rows.size():
		if j != rows.size() - 1:
			kept[j] = rows[j]
	var part: Dictionary = spec.duplicate()
	part["todo"] = PackedInt32Array([0, rows.size() - 1])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(JOBS_DIR))
	TripAccessJobs.clear_dir(JOBS_DIR)
	RouteMeasure.use_trip_access(false)
	for k: int in 2:
		RouteMeasure.reset()
		TripAccessJobs.write_var(TripAccessJobs.part_path(JOBS_DIR, k), TripAccessJobs.bake_slice(part, k, 2, net))
	RouteMeasure.use_trip_access(true)
	var m: TripAccess = _bare(spec["anchors"] as PackedVector2Array)
	var why: String = TripAccessJobs.merge(m, part, JOBS_DIR, 2, one, kept)
	var differs: Array[String] = _differing_arrays(m, one)
	var r: int = rows[0][0] if not rows[0].is_empty() else -1
	var bad: TripAccessShard = one.shard(0)
	if r >= 0:
		bad.heads[r * TripAccess.HEAD + 3] += 1
	var off: TripAccess = _bare(spec["anchors"] as PackedVector2Array)
	var fail: String = TripAccessJobs.merge(off, part, JOBS_DIR, 2, one, kept)
	if r >= 0:
		bad.heads[r * TripAccess.HEAD + 3] -= 1
	TripAccessJobs.clear_dir(JOBS_DIR)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(JOBS_DIR))
	var rec: String = REUSE_DIR + TripAccessJobs.REUSE_FILE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REUSE_DIR))
	TripAccessJobs.write_var(rec, {"rev": TripAccessJobs.REUSE_REV})
	var held: bool = not TripAccessJobs.drop_record(REUSE_DIR, "part 0 of 2: missing") and FileAccess.file_exists(rec)
	var dropped: bool = TripAccessJobs.drop_record(REUSE_DIR, fail) and not FileAccess.file_exists(rec)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(rec))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(REUSE_DIR.trim_suffix("/")))
	TestFixtures.check(res, "reuse: kept and searched jobs merge to the table of a full search; a kept row that differs"
		+ " from its search again fails the merge and removes the reuse record", why == "" and differs.is_empty()
		and m.row_count() == one.row_count() and r >= 0 and fail.contains(TripAccessJobs.SAMPLE_DIFFERS)
		and off.row_count() == 0 and held and dropped, "merge '%s' differs %s rows %d of %d, '%s', record held %s dropped %s"
		% [why, str(differs), m.row_count(), one.row_count(), fail, held, dropped])


#Anchor indices of the pair row starts of t in anchor order.
static func _start_list(t: TripAccess) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for a: int in t.starts.size():
		if t.starts[a] != 0:
			out.append(a)
	return out


#The searched walks of one point off the anchors, table off: the walk memo serves the same snapped ends under another
#mask and another limit of a found walk, searches again for other gate bits and the other class, and empties on reset
#and a patch move; a bounded list that cuts a node is not memoized.
static func _case_walk_memo(res: Dictionary, t: TripAccess) -> void:
	var net: RouteNetwork = MapData.routes()
	var p: Vector2 = Vector2(-1.0, -1.0)
	var ids: PackedInt32Array = PackedInt32Array()
	for i: int in _spread(t.anchors.size(), SAMPLE_ANCHORS):
		var c: Vector2 = t.anchors[i] + MEMO_OFFSET
		if p.x >= 0.0 or t.anchors.has(c):
			continue
		var road: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, c, TripPlanner.ROAD_MASK).duplicate()
		var foot: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, c, RouteEdge.MODE_FOOT).duplicate()
		road.sort()
		foot.sort()
		if not road.is_empty() and road == foot:
			p = c
			ids = road
	if p.x < 0.0:
		TestFixtures.check(res, "walk memo: the same ends under the road mask and the foot mask search once", false,
			"no point")
		return
	RouteMeasure.use_trip_access(false)
	RouteMeasure.reset()
	var before: int = RouteMeasure.walk_searches()
	var road_walks: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, TripPlanner.ROAD_MASK)
	var n: int = RouteMeasure.walk_searches() - before
	before = RouteMeasure.walk_searches()
	var foot_walks: Array[Dictionary] = RouteMeasure.entry_walks(p, true, false, RouteEdge.MODE_FOOT)
	var again: int = RouteMeasure.walk_searches() - before
	var same: bool = road_walks.size() == foot_walks.size()
	for a: Dictionary in road_walks:
		var match_leg: bool = false
		for b: Dictionary in foot_walks:
			match_leg = match_leg or (int(a["node"]) == int(b["node"]) and a["leg"] == b["leg"])
		same = same and match_leg
	TestFixtures.check(res, "walk memo: the same ends under the road mask and the foot mask search once",
		n >= 1 and n <= RouteMeasure.ENTRY_NODES and again == 0 and same,
		"%s nodes %s road searches %d foot searches %d legs equal %s" % [str(p), str(ids), n, again, same])
	var q: Vector2 = RouteMeasure.node_img(ids[0])
	var bits: int = RouteMeasure.gate_bits()
	RouteMeasure.reset()
	var first: int = _walk_count(p, q, ids[0], false, -1, bits)
	var held: int = _walk_count(p, q, ids[0], false, -1, bits)
	var keys: Array[int] = [_walk_count(p, q, ids[0], false, -1, bits ^ 1), _walk_count(p, q, ids[0], true, -1, bits)]
	var limited: int = _walk_count(p, q, ids[0], false, MEMO_LIMIT, bits)
	var keyed: int = 0
	for k: int in keys:
		keyed += 1 if k > 0 else 0
	TestFixtures.check(res, "walk memo: other gate bits and the other walk class search again; another limit of a found "
		+ "walk searches nothing", first > 0 and held == 0 and keyed == 2 and limited == 0,
		"first %d held %d gates, class %s; %d of 2; limit %d" % [first, held, str(keys), keyed, limited])
	RouteMeasure.reset()
	var after_reset: int = _walk_count(p, q, ids[0], false, -1, bits)
	var link: Array = _free_cell(p)
	if not link.is_empty():
		MapTrailPatch.apply([{"cells": link}])
	var after_patch: int = _walk_count(p, q, ids[0], false, -1, bits)
	MapTrailPatch.clear()
	var emptied: int = (1 if after_reset > 0 else 0) + (1 if after_patch > 0 else 0)
	TestFixtures.check(res, "walk memo: reset and a patch revision move empty it", emptied == 2,
		"reset %d patch %d; %d of 2" % [after_reset, after_patch, emptied])
	_case_cut_list(res, p, ids)
	RouteMeasure.reset()
	var leg: Dictionary = RouteMeasure.point_walk(p, q, -1, ids[0], false, -1, bits)
	if not leg.is_empty():
		(leg["parts"] as Dictionary)[FootCost.ON] = -1.0
		(leg["pts"] as PackedVector2Array).fill(Vector2.ZERO)
	before = RouteMeasure.walk_searches()
	var held_leg: Dictionary = RouteMeasure.point_walk(p, q, -1, ids[0], false, -1, bits)
	var served: int = RouteMeasure.walk_searches() - before
	RouteMeasure.reset()
	var fresh: Dictionary = RouteMeasure.point_walk(p, q, -1, ids[0], false, -1, bits)
	TestFixtures.check(res, "walk memo: a held walk gives a leg equal to a fresh search, and editing the returned parts"
		+ " leaves the next read equal", not fresh.is_empty() and served == 0 and held_leg == fresh,
		"served searches %d legs equal %s" % [served, held_leg == fresh])
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()


#Grid walks searched by one point walk from p to node id at q.
static func _walk_count(p: Vector2, q: Vector2, id: int, exempt: bool, limit: int, gates: int) -> int:
	var before: int = RouteMeasure.walk_searches()
	RouteMeasure.point_walk(p, q, -1, id, exempt, limit, gates)
	return RouteMeasure.walk_searches() - before


#Every land region record point is an anchor and no water region record point was added; the settlement, label, station
#and landing anchors keep their index and the record points follow them; the entry walks of the RECORD_REGIONS points
#under the table equal those with the table off and search no walk with the table on.
static func _case_record_anchors(res: Dictionary, t: TripAccess) -> void:
	var doc: Variant = MapData.read_json(MapData.BAKED_DIR + REGIONS_FILE)
	var rows: Array = (doc as Dictionary).get("regions", []) if doc is Dictionary else []
	var records: PackedVector2Array = BakeTripAccess.record_points(doc)
	var net: RouteNetwork = MapData.routes()
	var air: MapAirLandings = MapAirLandings.load_baked()
	var starts: PackedVector2Array = PackedVector2Array()
	var plain: PackedVector2Array = BakeTripAccess.anchor_points(net, air, starts)
	var missing: Array[String] = []
	for p: Vector2 in records:
		if t.anchor_index(p) < 0:
			missing.append(str(p))
	var water: Array[String] = []
	for i: int in mini(LocationPoint.WATER_REGIONS, rows.size()):
		var w: Vector2 = _record_of(rows[i])
		if records.has(w) or (t.anchor_index(w) >= 0 and not plain.has(w)):
			water.append(str(w))
	TestFixtures.check(res, "anchors: every land region record point is an anchor and no water region record point was added",
		records.size() == LAND_REGIONS and missing.is_empty() and water.is_empty(),
		"%d of %d record points, missing %s, water %s" % [records.size() - missing.size(), LAND_REGIONS, str(missing),
		str(water)])
	var follow: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in records:
		if not plain.has(p) and not follow.has(p):
			follow.append(p)
	var with_starts: PackedVector2Array = PackedVector2Array()
	var full: PackedVector2Array = BakeTripAccess.anchor_points(net, air, with_starts, records)
	var baked: bool = t.anchors.size() >= full.size()
	for i: int in (full.size() if baked else 0):
		baked = baked and t.anchors[i] == full[i]
	TestFixtures.check(res, "anchors: every settlement, label, station and landing anchor keeps its index, and the record "
		+ "points follow the landings", full.size() == plain.size() + follow.size() and full.slice(0, plain.size()) == plain
		and full.slice(plain.size()) == follow and with_starts == starts and baked, "%d anchors before the records, %d record "
		% [plain.size(), follow.size()] + "anchors, %d starts, baked order %s" % [starts.size(), baked])
	var points: PackedVector2Array = _record_targets(rows)
	var same: int = 0
	var diffs: Array[String] = []
	for p: Vector2 in points:
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for outward: bool in [true, false]:
				for exempt: bool in [false, true]:
					var why: String = _served_vs_fresh(p, outward, exempt, 0, mask)
					if why == "":
						same += 1
					else:
						diffs.append("%s mask %d out %s exempt %s %s" % [str(p), mask, outward, exempt, why])
	var want: int = RECORD_REGIONS.size() * 8
	TestFixtures.check(res, "anchors: entry walks of Ridge Mpevan and of Effarswyd with the table on equal the table off "
		+ "lists, both directions, both classes, road and foot mask, gate bits 0", points.size() == RECORD_REGIONS.size()
		and same == want, "%d of %d lists %s" % [same, want, str(diffs)])
	var counts: Array[String] = []
	var held: int = 0
	for p: Vector2 in points:
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for outward: bool in [true, false]:
				for exempt: bool in [false, true]:
					var n: int = _entry_searches(p, outward, exempt, mask)
					counts.append("%d" % n)
					held += n
	RouteMeasure.reset()
	TestFixtures.check(res, "anchors: entry walks of a record point with the table on search no walk", points.size()
		== RECORD_REGIONS.size() and held == 0, "walk_searches delta %d; per point road then foot, out then in, normal then "
		% held + "exempt: %s" % ", ".join(counts))


#With a gate open the first GATED entry row of a record point anchor, in region order, does not serve and the entry walks
#equal the table off walks; passes with "0 gated record rows" when no record point row is GATED.
static func _case_record_gated(res: Dictionary, t: TripAccess) -> void:
	var records: PackedVector2Array = BakeTripAccess.record_points(MapData.read_json(MapData.BAKED_DIR + REGIONS_FILE))
	var rank: Dictionary = {}
	for k: int in records.size():
		var a: int = t.anchor_index(records[k])
		if a >= 0 and not rank.has(a):
			rank[a] = k
	var pick: int = -1
	var gated: int = 0
	for r: int in t.row_count():
		var a: int = t.row_anchor(r)
		if not rank.has(a) or not t.gated(r) or (t.row_flags(r) & TripAccess.PAIR) != 0:
			continue
		gated += 1
		if pick < 0 or int(rank[a]) < int(rank[t.row_anchor(pick)]):
			pick = r
	var open: int = (1 << MapWallGates.count()) - 1
	if pick < 0:
		TestFixtures.check(res, "anchors: with a gate open a GATED row of a record point does not serve and the result "
			+ "equals the table off result", true, "0 gated record rows")
		return
	var a: int = t.row_anchor(pick)
	var outward: bool = (t.row_flags(pick) & TripAccess.OUTWARD) != 0
	var exempt: bool = (t.row_flags(pick) & TripAccess.EXEMPT) != 0
	var p: Vector2 = t.anchors[a]
	var raised: TripAccess = _one_anchor_dir(t, a, outward, exempt)
	RouteMeasure.use_trip_access(true, raised)
	var closed: bool = _raised_walks(p, outward, exempt, 0)
	RouteMeasure.use_trip_access(true, raised)
	var opened: bool = _raised_walks(p, outward, exempt, open)
	RouteMeasure.use_trip_access(true)
	var same: String = _served_vs_fresh(p, outward, exempt, open)
	RouteMeasure.reset()
	TestFixtures.check(res, "anchors: a GATED row of a record point serves while every gate is closed, does not serve with "
		+ "a gate open, and the open result equals the table off result", open > 0 and closed and not opened and same == "",
		"%d gated record rows, %s out %s exempt %s closed %s open %s %s" % [gated, str(p), outward, exempt, closed, opened,
		same])


#Grid walks searched by entry_walks of p with the table on, the caches reset and every gate closed.
static func _entry_searches(p: Vector2, outward: bool, exempt: bool, mask: int) -> int:
	RouteMeasure.use_trip_access(true)
	RouteMeasure.reset()
	var before: int = RouteMeasure.walk_searches()
	RouteMeasure.entry_walks(p, outward, exempt, mask, -1, {}, 0)
	return RouteMeasure.walk_searches() - before


#Record points of the RECORD_REGIONS rows, in that order.
static func _record_targets(rows: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for label: String in RECORD_REGIONS:
		for row: Variant in rows:
			if row is Dictionary and String((row as Dictionary).get("name", "")) == label:
				out.append(_record_of(row))
				break
	return out


static func _record_of(row: Variant) -> Vector2:
	var rec: Dictionary = row if row is Dictionary else {}
	return Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))


#A tight list whose first node holds floor 0 and every other node a floor one minute past what that walk leaves.
static func _case_cut_list(res: Dictionary, p: Vector2, ids: PackedInt32Array) -> void:
	RouteMeasure.reset()
	var first: Array[Dictionary] = RouteMeasure.entry_walks(p, false, false, TripPlanner.ROAD_MASK)
	var floors: Dictionary = {}
	if not first.is_empty():
		var lead: int = int(first[0]["node"])
		var room: int = int((first[0]["leg"] as Dictionary).get("minutes", 0))
		for id: int in RouteMeasure.nearest_foot_nodes(MapData.routes(), p, TripPlanner.ROAD_MASK):
			floors[id] = 0 if id == lead else room + 1
	RouteMeasure.reset()
	var key: Array = [p, false, false, TripPlanner.ROAD_MASK, RouteMeasure.gate_bits()]
	var cut: Array[Dictionary] = RouteMeasure.entry_walks(p, false, false, TripPlanner.ROAD_MASK, -1, floors, -1, true)
	var kept: bool = RouteMeasure._entry_memo.has(key)
	var after: Array[Dictionary] = RouteMeasure.entry_walks(p, false, false, TripPlanner.ROAD_MASK)
	RouteMeasure.reset()
	var fresh: Array[Dictionary] = RouteMeasure.entry_walks(p, false, false, TripPlanner.ROAD_MASK)
	TestFixtures.check(res, "bounded list: a bounded ask that cuts a node leaves the entry memo without that list, and "
		+ "the unbounded ask afterwards equals the list of a fresh state", first.size() >= 2
		and cut.size() < first.size() and not kept and after == fresh and fresh == first,
		"%s nodes %s: %d listed, %d after the cut, memoized %s, equal %s" % [str(p), str(ids), first.size(), cut.size(),
		str(kept), str(after == fresh)])
