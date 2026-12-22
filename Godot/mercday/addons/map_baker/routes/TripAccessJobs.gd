@tool
class_name TripAccessJobs extends RefCounted

#Rows of the trip access table as jobs: job a below the anchor count makes the entry and foot rows of anchor a, job
#anchors + k the pair rows of start k. Job j belongs to slice j % count. A spec file holds the anchors, the starts, the
#gate blocks and the route md5 the rows are walked on; each slice writes one part file with its rows in job order, and
#merge joins the parts in job order, keeping the first row of each key, so the table does not depend on the slice
#count. Worker processes run one slice each: the same executable headless with WORKER_FLAG, in the same project, with
#their parts and logs under WORK_DIR. A spec with a "todo" list searches only those jobs, dealt by their place in it.
#Reuse: a record beside the table (REUSE_FILE, never loaded by the game) holds the md5 of what every row depends on
#beyond its job, a digest of each TILE block square of the walk ground grids, an input digest per job and the md5 of
#each table file. A job is kept when the record fits, its input digest is the same and no window of its rows meets a
#changed tile; a SAMPLE_SHARE of the kept jobs is searched again and must match, and a mismatch removes the record so
#the next bake searches every job. FULL_FLAG searches every job.

const WORK_DIR: String = "user://trip_access_bake/"
const SPEC_FILE: String = "jobs.bin"
const WORKER_FLAG: String = "--trip-access-worker"
const COUNT_FLAG: String = "--trip-workers"
const DEFAULT_WORKERS: int = 8
const POLL_MS: int = 500
const LOG_EVERY_MS: int = 60000
const WORKER_LIMIT_MS: int = 3 * 60 * 60 * 1000
const SPEC_KEYS: Array[String] = ["anchors", "starts", "gates", "md5"]
const REUSE_FILE: String = "reuse.bin"
const REUSE_REV: int = 1
const FULL_FLAG: String = "--trip-full-bake"
const SAMPLE_SHARE: float = 0.02
const SAMPLE_DIFFERS: String = "sampled jobs differ from their kept rows"
const TILE: int = RouteMeasure.KEEP_TILE
const DIGEST_BYTES: int = 8


#Worker count of a parent bake: "--trip-workers=N" when given and above 0, else DEFAULT_WORKERS.
static func worker_count() -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(COUNT_FLAG + "="):
			var n: int = arg.get_slice("=", 1).to_int()
			return n if n > 0 else DEFAULT_WORKERS
	return DEFAULT_WORKERS


static func job_count(spec: Dictionary) -> int:
	return (spec["anchors"] as PackedVector2Array).size() + (spec["starts"] as PackedInt32Array).size()


#Spec of the anchors of table (in index order), the anchor indices of the pair row starts and the gate blocks.
static func make_spec(table: TripAccess, starts: PackedInt32Array, gates: Array[Vector2i]) -> Dictionary:
	var g: PackedInt32Array = PackedInt32Array()
	for b: Vector2i in gates:
		g.append_array([b.x, b.y])
	return {"anchors": table.anchors.duplicate(), "starts": starts.duplicate(), "gates": g,
		"md5": TripAccess.route_md5()}


static func write_var(path: String, v: Variant) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(v)
	var ok: bool = f.get_error() == OK
	f.close()
	return ok


#The dictionary stored at path, or an empty one when it is absent or holds something else.
static func read_var(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = f.get_var()
	f.close()
	return v as Dictionary if v is Dictionary else {}


static func part_path(dir: String, k: int) -> String:
	return dir.path_join("part_%d.bin" % k)


static func log_path(dir: String, k: int) -> String:
	return dir.path_join("worker_%d.log" % k)


#Removes the spec, part and log files a bake leaves in dir.
static func clear_dir(dir: String) -> void:
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return
	for f: String in d.get_files():
		if f == SPEC_FILE or (f.begins_with("part_") and f.ends_with(".bin")) \
				or (f.begins_with("worker_") and f.ends_with(".log")):
			d.remove(f)


#Rows of slice k of count as a part: the row arrays of its shard (TripAccess.ROW_KEYS), the row end and the
#milliseconds of each job. Runs on the measure as it stands: the caller switches the table lookups off and sets up the
#walk ground.
static func bake_slice(spec: Dictionary, k: int, count: int, net: RouteNetwork) -> Dictionary:
	var table: TripAccess = TripAccess.new()
	for p: Vector2 in spec["anchors"] as PackedVector2Array:
		table.add_anchor(p)
	var gates: Array[Vector2i] = []
	var g: PackedInt32Array = spec["gates"] as PackedInt32Array
	for i: int in range(0, g.size() - 1, 2):
		gates.append(Vector2i(g[i], g[i + 1]))
	var starts: PackedInt32Array = spec["starts"] as PackedInt32Array
	var n_anchors: int = table.anchors.size()
	var ends: PackedInt32Array = PackedInt32Array()
	var ms: PackedInt32Array = PackedInt32Array()
	var todo: PackedInt32Array = todo_jobs(spec)
	for i: int in range(k, todo.size(), count):
		var j: int = todo[i]
		var t0: int = Time.get_ticks_msec()
		if j < n_anchors:
			entry_rows(table, net, j, gates)
			foot_rows(table, net, j, gates)
		else:
			pair_rows(table, starts[j - n_anchors], gates)
		RouteMeasure.record_windows(false)
		ends.append(table.row_count())
		ms.append(Time.get_ticks_msec() - t0)
	var part: Dictionary = table.shard(0).row_arrays()
	part.merge({"slice": k, "count": count, "jobs": job_count(spec), "ends": ends, "ms": ms})
	return part


#Appends the rows of every job to table in job order, a key already held keeping its first row, each walk as its
#source stores it: a searched job (todo_jobs) from the parts in dir for count slices, any other job from its rows in
#old as kept lists them (job to old row indices). A searched job that kept also lists is a sample: each of its rows
#must equal the old row of its key (flags, minutes, numbers, window and walk), an entry job in the same row count.
#Returns "" when every part is present and whole, every job is searched or kept, every sample matches and the route
#network is loaded (a walk turned raw takes its node end from it), else why not, and table keeps its rows.
static func merge(table: TripAccess, spec: Dictionary, dir: String, count: int, old: TripAccess = null,
		kept: Dictionary = {}) -> String:
	if MapData.routes() == null:
		return "the route network is not loaded"
	var jobs: int = job_count(spec)
	var todo: PackedInt32Array = todo_jobs(spec)
	var at: Dictionary = {}
	for i: int in todo.size():
		at[todo[i]] = i
	var parts: Array[TripAccessShard] = []
	var job_ends: Array[PackedInt32Array] = []
	for k: int in count:
		var part: Dictionary = read_var(part_path(dir, k))
		var why: String = _part_fault(part, k, count, jobs, todo.size())
		if why != "":
			return "part %d of %d: %s" % [k, count, why]
		var src: TripAccessShard = TripAccessShard.new()
		src.set_row_arrays(part)
		parts.append(src)
		job_ends.append(part["ends"] as PackedInt32Array)
	var differ: PackedInt32Array = PackedInt32Array()
	var sampled: int = 0
	for j: int in jobs:
		if not at.has(j) and (old == null or not kept.has(j)):
			return "job %d is neither searched nor kept" % j
		if not at.has(j) or not kept.has(j):
			continue
		sampled += 1
		var i: int = int(at[j])
		var span: Vector2i = _job_span(job_ends[i % count], floori(float(i) / count))
		var same: bool = j >= (spec["anchors"] as PackedVector2Array).size() \
			or span.y - span.x == (kept[j] as PackedInt32Array).size()
		for r: int in range(span.x, span.y):
			same = same and _same_as_old(parts[i % count], r, old)
		if not same:
			differ.append(j)
	if not differ.is_empty():
		return "%d of %d %s, first job %d" % [differ.size(), sampled, SAMPLE_DIFFERS, differ[0]]
	for j: int in kept:
		for r: int in PackedInt32Array() if at.has(j) else kept[j] as PackedInt32Array:
			if old.shard(old.row_shard(r)) == null:
				return "kept job %d: shard %d does not load" % [j, old.row_shard(r)]
	for j: int in jobs:
		if at.has(j):
			var i: int = int(at[j])
			var src: TripAccessShard = parts[i % count]
			var span: Vector2i = _job_span(job_ends[i % count], floori(float(i) / count))
			for r: int in range(span.x, span.y):
				if not table.has_row(src.row_anchor(r), src.row_other(r), src.row_flags(r)):
					table.copy_row(src, r)
			continue
		for r: int in kept[j] as PackedInt32Array:
			var s: int = old.row_shard(r)
			var sh: TripAccessShard = old.shard(s)
			var lr: int = r - old.shard_base(s)
			if not table.has_row(sh.row_anchor(lr), sh.row_other(lr), sh.row_flags(lr)):
				table.copy_row(sh, lr)
	return ""


#Rows [x, y) of the i-th job of a part with job row ends.
static func _job_span(ends: PackedInt32Array, i: int) -> Vector2i:
	return Vector2i(ends[i - 1] if i > 0 else 0, ends[i])


#True when old holds the key of row r of src with the same flags (storage bits aside), minutes, numbers, window and walk
#points and running costs.
static func _same_as_old(src: TripAccessShard, r: int, old: TripAccess) -> bool:
	var bits: int = src.row_flags(r)
	var o: int = old.row_of(src.row_anchor(r), src.row_other(r), bits)
	var s: int = old.row_shard(o) if o >= 0 else -1
	var sh: TripAccessShard = old.shard(s) if s >= 0 else null
	if sh == null:
		return false
	var lr: int = o - old.shard_base(s)
	if (sh.row_flags(lr) & ~TripAccess.RAW) != (bits & ~TripAccess.RAW) or sh.row_minutes(lr) != src.row_minutes(r) \
			or sh.row_nums(lr) != src.row_nums(r) or sh.window(lr) != src.window(r):
		return false
	if not src.has_walk(r):
		return not sh.has_walk(lr)
	return sh.has_walk(lr) and var_to_bytes(sh.walk_of(old.anchors, lr)) == var_to_bytes(src.walk_of(old.anchors, r))


#Job index and milliseconds of the slowest searched job of the parts in dir, (-1, 0) when none is read.
static func slowest_job(spec: Dictionary, dir: String, count: int) -> Vector2i:
	var out: Vector2i = Vector2i(-1, 0)
	var todo: PackedInt32Array = todo_jobs(spec)
	for k: int in count:
		var ms: PackedInt32Array = read_var(part_path(dir, k)).get("ms", PackedInt32Array()) as PackedInt32Array
		for i: int in ms.size():
			if ms[i] > out.y and k + i * count < todo.size():
				out = Vector2i(todo[k + i * count], ms[i])
	return out


#The jobs the spec has searched: its "todo" list when it holds one, else every job in order.
static func todo_jobs(spec: Dictionary) -> PackedInt32Array:
	if spec.get("todo") is PackedInt32Array:
		return spec["todo"] as PackedInt32Array
	var out: PackedInt32Array = PackedInt32Array()
	for j: int in job_count(spec):
		out.append(j)
	return out


static func _part_fault(part: Dictionary, k: int, count: int, jobs: int, searched: int) -> String:
	if part.is_empty():
		return "missing"
	var keys: Array[String] = ["slice", "count", "jobs", "ends", "ms"]
	keys.append_array(TripAccess.ROW_KEYS)
	for key: String in keys:
		if not part.has(key):
			return "no " + key
	if int(part["slice"]) != k or int(part["count"]) != count or int(part["jobs"]) != jobs:
		return "slice %d of %d over %d jobs" % [int(part["slice"]), int(part["count"]), int(part["jobs"])]
	var ends: PackedInt32Array = part["ends"] as PackedInt32Array
	var want: int = ceili(float(searched - k) / count) if searched > k else 0
	if ends.size() != want:
		return "%d of %d jobs" % [ends.size(), want]
	var heads: PackedInt32Array = part["heads"] as PackedInt32Array
	var rows: int = int(heads.size() / float(TripAccess.HEAD))
	var walks: int = (part["firsts"] as PackedInt32Array).size()
	var step_ends: PackedInt32Array = part["step_ends"] as PackedInt32Array
	var raw_ends: PackedInt32Array = part["raw_ends"] as PackedInt32Array
	var points: int = (part["pts"] as PackedVector2Array).size()
	if heads.size() != rows * TripAccess.HEAD or (part["nums"] as PackedFloat64Array).size() != rows * TripAccess.NUMS \
			or (part["wins"] as PackedInt32Array).size() != 2 * rows or (part["w"] as PackedFloat32Array).size() != points \
			or step_ends.size() != walks or (part["stubs"] as PackedFloat64Array).size() != 2 * walks \
			or (want > 0 and ends[want - 1] != rows):
		return "row arrays do not agree"
	if not TripAccess.rising(ends, rows) or not TripAccess.rising(step_ends, (part["steps"] as PackedByteArray).size()) \
			or not TripAccess.rising(raw_ends, points):
		return "row ends do not rise"
	for h: int in range(0, heads.size(), TripAccess.HEAD):
		var bits: int = heads[h + 2]
		var top: int = (raw_ends.size() if (bits & TripAccess.RAW) != 0 else walks) if (bits & TripAccess.WALKED) != 0 else 1
		if heads[h + 4] < 0 or heads[h + 4] >= top:
			return "row %d walk %d outside its arrays" % [int(h / float(TripAccess.HEAD)), heads[h + 4]]
	var classes: int = (part["costs"] as PackedFloat64Array).size()
	for s: int in part["steps"] as PackedByteArray:
		if (s >> TripAccess.DIR_BITS) >= classes:
			return "step cost class %d of %d" % [s >> TripAccess.DIR_BITS, classes]
	return ""


#Starts count worker processes on the spec in dir and waits for them all, at most WORKER_LIMIT_MS. Returns "" when every
#worker exits with 0, else which did not; at the limit the running workers are killed.
static func run_workers(ctx: MapBakeContext, dir: String, count: int) -> String:
	var exe: String = OS.get_executable_path()
	var project: String = ProjectSettings.globalize_path("res://")
	var pids: PackedInt32Array = PackedInt32Array()
	for k: int in count:
		var args: PackedStringArray = PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", project,
			"--log-file", ProjectSettings.globalize_path(log_path(dir, k)), "--", "%s=%d,%d" % [WORKER_FLAG, k, count]])
		var pid: int = OS.create_process(exe, args)
		if pid <= 0:
			for started: int in pids:
				OS.kill(started)
			return "worker %d did not start" % k
		pids.append(pid)
	var t0: int = Time.get_ticks_msec()
	var next_log: int = t0 + LOG_EVERY_MS
	var left: int = count
	while left > 0:
		OS.delay_msec(POLL_MS)
		left = 0
		for pid: int in pids:
			left += 1 if OS.is_process_running(pid) else 0
		if left > 0 and Time.get_ticks_msec() - t0 >= WORKER_LIMIT_MS:
			var late: PackedStringArray = PackedStringArray()
			for k: int in count:
				if OS.is_process_running(pids[k]):
					OS.kill(pids[k])
					late.append("worker %d timed out" % k)
			return ", ".join(late)
		if Time.get_ticks_msec() >= next_log:
			next_log += LOG_EVERY_MS
			ctx.log("trip access: %d of %d workers running after %.1f min" % [left, count,
				(Time.get_ticks_msec() - t0) / 60000.0])
	var failed: PackedStringArray = PackedStringArray()
	for k: int in count:
		var code: int = OS.get_process_exit_code(pids[k])
		if code != 0:
			failed.append("worker %d exit %d (log %s)" % [k, code, ProjectSettings.globalize_path(log_path(dir, k))])
	return ", ".join(failed)


#Worker process entry for "--trip-access-worker=k,count": bakes slice k of the spec in WORK_DIR on the baked walk ground
#and writes its part. False when the spec, the ground or the route files do not fit.
static func run_worker(arg: String) -> bool:
	var bits: PackedStringArray = arg.split(",")
	if bits.size() != 2 or not bits[0].is_valid_int() or not bits[1].is_valid_int():
		push_error("trip access worker: cannot read '%s'" % arg)
		return false
	var k: int = bits[0].to_int()
	var count: int = bits[1].to_int()
	var spec: Dictionary = read_var(WORK_DIR + SPEC_FILE)
	if spec.is_empty() or k < 0 or k >= count:
		push_error("trip access worker: no spec in %s or slice %d of %d" % [WORK_DIR, k, count])
		return false
	for key: String in SPEC_KEYS:
		if not spec.has(key):
			push_error("trip access worker: the spec has no '%s'" % key)
			return false
	if spec["md5"] != TripAccess.route_md5():
		push_error("trip access worker: the route files differ from the spec")
		return false
	MapData.reset()
	RouteMeasure.reset()
	var net: RouteNetwork = MapData.routes()
	if net == null or RouteMeasure.walk_ground() == null or not RouteMeasure.ground_as_baked():
		push_error("trip access worker: route network or walk ground missing")
		return false
	RouteMeasure.use_trip_access(false)
	var t0: int = Time.get_ticks_msec()
	var part: Dictionary = bake_slice(spec, k, count, net)
	RouteMeasure.reset()
	print("trip access worker %d of %d: %d jobs, %d rows in %.1f min" % [k, count, (part["ends"] as PackedInt32Array).size(),
		int((part["heads"] as PackedInt32Array).size() / float(TripAccess.HEAD)), (Time.get_ticks_msec() - t0) / 60000.0])
	return write_var(part_path(WORK_DIR, k), part)


#Rows of anchor a to its RouteMeasure.ENTRY_NODES nearest road nodes, out and in, both walk classes.
static func entry_rows(table: TripAccess, net: RouteNetwork, a: int, gates: Array[Vector2i]) -> void:
	var p: Vector2 = table.anchors[a]
	var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, p, TripPlanner.ROAD_MASK)
	for outward: bool in [true, false]:
		for exempt: bool in [false, true]:
			var by_node: Dictionary = {}
			RouteMeasure.record_windows(true)
			for e: Dictionary in RouteMeasure.entry_walks(p, outward, exempt, TripPlanner.ROAD_MASK, -1, {}, 0):
				by_node[int(e["node"])] = e["leg"]
			var flags: int = (TripAccess.OUTWARD if outward else 0) | (TripAccess.EXEMPT if exempt else 0)
			for id: int in ids:
				var n_img: Vector2 = RouteMeasure.node_img(id)
				if n_img != p:
					var win: Rect2i = RouteMeasure.walk_window(p, n_img) if outward else RouteMeasure.walk_window(n_img, p)
					table.add_row(a, id, flags, by_node.get(id, {}) as Dictionary, win, gated(win, gates))


#Rows of anchor a to its nearest foot nodes that no road row holds: the normal class always, the exempt class where the
#normal walk climbs up or down.
static func foot_rows(table: TripAccess, net: RouteNetwork, a: int, gates: Array[Vector2i]) -> void:
	var p: Vector2 = table.anchors[a]
	var ids: PackedInt32Array = RouteMeasure.nearest_foot_nodes(net, p, RouteEdge.MODE_FOOT)
	for outward: bool in [true, false]:
		var climbs: Dictionary = {}
		for exempt: bool in [false, true]:
			var flags: int = (TripAccess.OUTWARD if outward else 0) | (TripAccess.EXEMPT if exempt else 0)
			var todo: Array[int] = []
			for id: int in ids:
				if RouteMeasure.node_img(id) != p and not table.has_row(a, id, flags) \
						and (not exempt or bool(climbs.get(id, false))):
					todo.append(id)
			if todo.is_empty():
				continue
			var by_node: Dictionary = {}
			RouteMeasure.record_windows(true)
			for e: Dictionary in RouteMeasure.entry_walks(p, outward, exempt, RouteEdge.MODE_FOOT, -1, {}, 0):
				by_node[int(e["node"])] = e["leg"]
			for id: int in todo:
				var n_img: Vector2 = RouteMeasure.node_img(id)
				var leg: Dictionary = by_node.get(id, {}) as Dictionary
				climbs[id] = TripAccess.climbs(leg)
				var win: Rect2i = RouteMeasure.walk_window(p, n_img) if outward else RouteMeasure.walk_window(n_img, p)
				table.add_row(a, id, flags, leg, win, gated(win, gates))


#Pair rows each way and in both walk classes between start anchor sa and every anchor within
#RouteMeasure.DIRECT_BLOCKS of it; a row the table holds is kept.
static func pair_rows(table: TripAccess, sa: int, gates: Array[Vector2i]) -> void:
	var sb: Vector2i = RouteMeasure.snap_block(table.anchors[sa])
	for b: int in table.anchors.size():
		var pb: Vector2i = RouteMeasure.snap_block(table.anchors[b])
		if b == sa or sb.x < 0 or pb.x < 0 or Vector2(sb - pb).length() > RouteMeasure.DIRECT_BLOCKS:
			continue
		for exempt: bool in [false, true]:
			_pair_row(table, sa, b, exempt, gates)
			_pair_row(table, b, sa, exempt, gates)


static func gated(win: Rect2i, gates: Array[Vector2i]) -> bool:
	for b: Vector2i in gates:
		if win.has_point(b):
			return true
	return false


static func _pair_row(table: TripAccess, a: int, b: int, exempt: bool, gates: Array[Vector2i]) -> void:
	var flags: int = TripAccess.PAIR | (TripAccess.EXEMPT if exempt else 0)
	if table.has_row(a, b, flags):
		return
	var p: Vector2 = table.anchors[a]
	var q: Vector2 = table.anchors[b]
	RouteMeasure.record_windows(true)
	var leg: Dictionary = RouteMeasure.point_walk(p, q, -1, -1, exempt, -1, 0)
	var win: Rect2i = RouteMeasure.walk_window(p, q)
	table.add_row(a, b, flags, leg, win, gated(win, gates))


static func full_bake() -> bool:
	return OS.get_cmdline_user_args().has(FULL_FLAG)


#md5 of what every row depends on beyond its own job: the reuse and helper revisions, the scripts, the anchors, the
#starts, the gate blocks and the connector file of the spec.
static func base_md5(spec: Dictionary, scripts: Array[String], rev: int) -> String:
	var md5s: PackedStringArray = PackedStringArray()
	for path: String in scripts:
		md5s.append(FileAccess.get_md5(path))
	return _md5(var_to_bytes([REUSE_REV, rev, TILE, md5s, spec["anchors"], spec["starts"], spec["gates"],
		(spec["md5"] as PackedStringArray)[1]])).hex_encode()


#DIGEST_BYTES per TILE block square of a w by h block map, row by row: the md5 of the bytes of every grid (block
#sized byte arrays by key, any bytes per block) inside the square, in key order.
static func tile_digests(grids: Dictionary, w: int, h: int) -> PackedByteArray:
	var tx: int = ceili(float(w) / TILE)
	var out: PackedByteArray = PackedByteArray()
	var keys: Array = grids.keys()
	keys.sort()
	for y0: int in range(0, h, TILE):
		var hs: Array[HashingContext] = []
		for x: int in tx:
			var hc: HashingContext = HashingContext.new()
			hc.start(HashingContext.HASH_MD5)
			hs.append(hc)
		for key: Variant in keys:
			var data: PackedByteArray = grids[key]
			@warning_ignore("integer_division")
			var bpp: int = data.size() / (w * h) if w * h > 0 else 0
			for x: int in tx:
				hs[x].update(str(key).to_utf8_buffer())
			if bpp <= 0:
				continue
			for y: int in range(y0, mini(y0 + TILE, h)):
				var row: PackedByteArray = data.slice(y * w * bpp, (y + 1) * w * bpp)
				for x: int in tx:
					hs[x].update(row.slice(x * TILE * bpp, mini((x + 1) * TILE, w) * bpp))
		for x: int in tx:
			out.append_array(hs[x].finish().slice(0, DIGEST_BYTES))
	return out


#DIGEST_BYTES per job of spec over net and the current walk ground. An anchor job: its point and the id and position
#of each of its nearest road and foot nodes. A start job: its anchor and point, then the index and snapped block of
#every anchor its pair rows reach (snapped within RouteMeasure.DIRECT_BLOCKS).
static func job_inputs(spec: Dictionary, net: RouteNetwork) -> PackedByteArray:
	var anchors: PackedVector2Array = spec["anchors"] as PackedVector2Array
	var out: PackedByteArray = PackedByteArray()
	for p: Vector2 in anchors:
		var v: Array = [p]
		for mask: int in [TripPlanner.ROAD_MASK, RouteEdge.MODE_FOOT]:
			for id: int in RouteMeasure.nearest_foot_nodes(net, p, mask):
				var n: RouteNode = net.node(id)
				v.append_array([id, n.pos if n != null else Vector3.INF])
		out.append_array(_md5(var_to_bytes(v)).slice(0, DIGEST_BYTES))
	var snaps: Array[Vector2i] = []
	for p: Vector2 in anchors:
		snaps.append(RouteMeasure.snap_block(p))
	for sa: int in spec["starts"] as PackedInt32Array:
		var v: Array = [sa, anchors[sa], snaps[sa]]
		for b: int in anchors.size():
			if b != sa and snaps[sa].x >= 0 and snaps[b].x >= 0 \
					and Vector2(snaps[sa] - snaps[b]).length() <= RouteMeasure.DIRECT_BLOCKS:
				v.append_array([b, snaps[b]])
		out.append_array(_md5(var_to_bytes(v)).slice(0, DIGEST_BYTES))
	return out


#Rows of old per job of spec (whose anchors are those of old) in the order a search makes them: an anchor job holds
#the entry and foot rows of its anchor, a start job every pair row with its start at either end, by other anchor, walk
#class and direction.
static func job_rows(old: TripAccess, spec: Dictionary) -> Array[PackedInt32Array]:
	var n: int = (spec["anchors"] as PackedVector2Array).size()
	var starts: PackedInt32Array = spec["starts"] as PackedInt32Array
	var job_of: Dictionary = {}
	for k: int in starts.size():
		job_of[starts[k]] = n + k
	var lists: Array[Array] = []
	for j: int in n + starts.size():
		lists.append([])
	for r: int in old.row_count():
		var a: int = old.row_anchor(r)
		var bits: int = old.row_flags(r)
		if (bits & TripAccess.PAIR) == 0:
			if a >= 0 and a < n:
				lists[a].append(Vector2i(0, r))
			continue
		var b: int = old.row_other(r)
		var ex: int = 2 if (bits & TripAccess.EXEMPT) != 0 else 0
		if job_of.has(a):
			lists[int(job_of[a])].append(Vector2i(b * 4 + ex, r))
		if job_of.has(b):
			lists[int(job_of[b])].append(Vector2i(a * 4 + ex + 1, r))
	var out: Array[PackedInt32Array] = []
	for list: Array in lists:
		list.sort()
		var ids: PackedInt32Array = PackedInt32Array()
		for e: Vector2i in list:
			ids.append(e.y)
		out.append(ids)
	return out


#Tiles whose digest differs between the record and tiles; every tile when their sizes differ.
static func changed_tiles(record: Dictionary, tiles: PackedByteArray) -> PackedInt32Array:
	var was: PackedByteArray = record.get("tiles", PackedByteArray()) as PackedByteArray
	var out: PackedInt32Array = PackedInt32Array()
	@warning_ignore("integer_division")
	var n: int = tiles.size() / DIGEST_BYTES
	for t: int in n:
		var at: int = t * DIGEST_BYTES
		if was.size() != tiles.size() or was.slice(at, at + DIGEST_BYTES) != tiles.slice(at, at + DIGEST_BYTES):
			out.append(t)
	return out


#1 per job of rows (job_rows of old) that is kept, else 0: the record fits base, tiles and inputs, the input digest of
#the job is the one recorded, and no window of its rows in old meets a changed tile of a map w blocks wide.
static func reused_jobs(old: TripAccess, rows: Array[PackedInt32Array], record: Dictionary, base: String,
		tiles: PackedByteArray, inputs: PackedByteArray, w: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(rows.size())
	out.fill(0)
	if not record_fits(record, base, tiles, inputs):
		return out
	var was: PackedByteArray = record["jobs"] as PackedByteArray
	var tx: int = ceili(float(w) / TILE)
	var rects: Array[Rect2i] = []
	for t: int in changed_tiles(record, tiles):
		rects.append(Rect2i(Vector2i(t % tx, floori(float(t) / tx)) * TILE, Vector2i.ONE * TILE))
	for j: int in rows.size():
		var at: int = j * DIGEST_BYTES
		var keep: bool = was.slice(at, at + DIGEST_BYTES) == inputs.slice(at, at + DIGEST_BYTES)
		for r: int in rows[j]:
			if not keep:
				break
			var win: Rect2i = old.window(r)
			for rect: Rect2i in rects:
				keep = keep and not rect.intersects(win)
		out[j] = 1 if keep else 0
	return out


static func record_fits(record: Dictionary, base: String, tiles: PackedByteArray, inputs: PackedByteArray) -> bool:
	return int(record.get("rev", -1)) == REUSE_REV and str(record.get("base", "")) == base \
		and (record.get("tiles", PackedByteArray()) as PackedByteArray).size() == tiles.size() \
		and (record.get("jobs", PackedByteArray()) as PackedByteArray).size() == inputs.size()


#About share of the kept jobs of flags (1 per kept job), at least one when any is kept, spread evenly over them from an
#offset that seed picks.
static func sample_jobs(flags: PackedByteArray, share: float, seed: int) -> PackedInt32Array:
	var kept: PackedInt32Array = PackedInt32Array()
	for j: int in flags.size():
		if flags[j] == 1:
			kept.append(j)
	var out: PackedInt32Array = PackedInt32Array()
	if kept.is_empty():
		return out
	var m: int = ceili(kept.size() * share)
	var stride: float = float(kept.size()) / m
	var off: float = posmod(seed, 1000) / 1000.0
	for i: int in m:
		out.append(kept[mini(floori((i + off) * stride), kept.size() - 1)])
	return out


#What a bake of spec into dir searches and keeps: {"why": the reason every job is searched or "", "old": the table in
#dir, "kept": job to its rows in old, "todo": the searched jobs in order, "sample": the kept jobs searched again,
#"changed": changed tiles}. full searches every job.
static func reuse_plan(dir: String, spec: Dictionary, base: String, tiles: PackedByteArray, inputs: PackedByteArray,
		w: int, full: bool) -> Dictionary:
	var plan: Dictionary = {"why": "", "old": null, "kept": {}, "todo": todo_jobs({"anchors": spec["anchors"],
		"starts": spec["starts"]}), "sample": PackedInt32Array(), "changed": changed_tiles({}, tiles).size()}
	var record: Dictionary = read_var(dir + REUSE_FILE)
	var why: String = ""
	if full:
		why = "full bake flag"
	elif record.is_empty():
		why = "no reuse record"
	elif not record_fits(record, base, tiles, inputs):
		why = "scripts, anchors, starts, gates or connectors differ from the record"
	elif var_to_bytes(file_md5s(dir)) != var_to_bytes(record.get("files", {})):
		why = "the table files differ from the record"
	var old: TripAccess = TripAccess.load_index(dir) if why == "" else null
	if why == "" and (old == null or old.anchors != spec["anchors"] or not _whole(old)):
		why = "the table in %s does not load whole" % dir
	if why != "":
		plan["why"] = why
		return plan
	var rows: Array[PackedInt32Array] = job_rows(old, spec)
	var flags: PackedByteArray = reused_jobs(old, rows, record, base, tiles, inputs, w)
	var sample: PackedInt32Array = sample_jobs(flags, SAMPLE_SHARE, int(Time.get_unix_time_from_system()))
	var todo: PackedInt32Array = PackedInt32Array()
	var kept: Dictionary = {}
	for j: int in flags.size():
		if flags[j] == 1:
			kept[j] = rows[j]
		if flags[j] == 0 or sample.has(j):
			todo.append(j)
	plan.merge({"old": old, "kept": kept, "todo": todo, "sample": sample,
		"changed": changed_tiles(record, tiles).size()}, true)
	return plan


#Removes the reuse record in dir when why is a sample mismatch of merge, so the next bake searches every job. True when
#the record is gone.
static func drop_record(dir: String, why: String) -> bool:
	if not why.contains(SAMPLE_DIFFERS):
		return false
	var path: String = ProjectSettings.globalize_path(dir + REUSE_FILE)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return not FileAccess.file_exists(path)


#md5 of each .res file in dir by name, in name order.
static func file_md5s(dir: String) -> Dictionary:
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	files.sort()
	var out: Dictionary = {}
	for f: String in files:
		if f.get_extension() == "res":
			out[f] = FileAccess.get_md5(dir + f)
	return out


static func make_record(base: String, tiles: PackedByteArray, inputs: PackedByteArray, dir: String) -> Dictionary:
	return {"rev": REUSE_REV, "base": base, "tiles": tiles, "jobs": inputs, "files": file_md5s(dir)}


#Stores v at path unless the dictionary stored there is the same: 1 written, 0 left as it is, -1 not written.
static func write_changed(path: String, v: Dictionary) -> int:
	if var_to_bytes(read_var(path)) == var_to_bytes(v):
		return 0
	return 1 if write_var(path, v) else -1


static func _whole(t: TripAccess) -> bool:
	for s: int in t.shard_count():
		if t.shard(s) == null:
			return false
	return not t.is_off()


static func _md5(bytes: PackedByteArray) -> PackedByteArray:
	var hc: HashingContext = HashingContext.new()
	hc.start(HashingContext.HASH_MD5)
	if not bytes.is_empty():
		hc.update(bytes)
	return hc.finish()
