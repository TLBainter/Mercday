@tool
class_name BakeTripAccess extends MapBakeStep

#Trip access table to the folder Baked/trip_access/ (TripAccess index, one TripAccessShard per nation part). Anchors:
#every settlement label point, the poi and water label points, the station nodes, the point each dock landing walks from and the
#record point of each land region (regions rows from LocationPoint.WATER_REGIONS on). Entry rows: the walks between each anchor
#and its RouteMeasure.ENTRY_NODES nearest road nodes, out and in, then the same for its nearest foot nodes that no road row
#covers, the exempt class only where the normal walk climbs. Pair rows: the direct walk each way between a start (a station with
#no road edge or a landing) and every anchor within RouteMeasure.DIRECT_BLOCKS of it. Both walk classes. Rows come from
#RouteMeasure.entry_walks and point_walk with the table switched off and every gate closed, in TripAccessJobs worker processes:
#the measure keeps its grid search, walk ground class and gate bits in shared static state, so each worker is its own process on
#its own slice of the jobs, and the parts merge in job order. Each row keeps RouteMeasure.walk_window of its ends as recorded
#during its search, and is GATED when that window holds a block of a wall gate corridor. Wild pool: up to TripAccess.POOL_SIZE
#block centers per land region, spread evenly in block order over its wild blocks, topped up the same way from its loose blocks
#that are not wild; each is an anchor with entry rows. The merged rows split by their owning anchor into one shard per part of
#its block_nation nation, parts cut by anchor position to at most SHARD_BYTES estimated bytes (shard_keys);
#other .res files in the folder and a table file beside the folder are removed. Jobs whose inputs and row windows match the
#reuse record are kept (TripAccessJobs reuse record beside the shards), a sample of them is searched again and a mismatch
#removes the record, and TripAccessJobs.FULL_FLAG searches every job; a shard or a record that holds the same values as the new
#one is left as it is, so a bake with no change rewrites no file in the folder.

const STAGE := 9
const HELPER_REV := 7
const OUT_KEY := "trip_access/*"
#Estimated bytes: the most a shard part holds before it is cut, one row, and a walk on top of its steps.
const SHARD_BYTES: int = 400000
const ROW_BYTES: int = 76
const WALK_BYTES: int = 24
const SINGLE_FILE := "trip_access.res"
const HELPERS: Array[String] = ["res://Scripts/Map/Data/RouteMeasure.gd", "res://Scripts/Map/Data/TripPlanner.gd",
	"res://Scripts/Map/Data/GridWalkSearch.gd", "res://Scripts/Map/Data/WalkGround.gd",
	"res://Scripts/Map/Data/FootCost.gd", "res://Scripts/Map/Data/TripAccess.gd", "res://Scripts/Map/Data/TripAccessShard.gd",
	"res://Scripts/GUI/Data/GuiTypes.gd",
	"res://Scripts/Map/Core/MapConst.gd", "res://Scripts/Contracts/Generation/LocationPoint.gd",
	"res://Scripts/Map/Data/MapWallGates.gd", "res://addons/map_baker/routes/TripAccessJobs.gd"]


func _init() -> void:
	inputs = PackedStringArray(["route_network", "route_shortcuts", "air_landings", "settlements", "labels",
		"block_level", "wall_gates", "wild_mask", "region_id", "block_nation", "regions"])
	inputs.append_array(PackedStringArray(HELPERS))
	var opt: PackedStringArray = PackedStringArray()
	for key: String in WalkGround.KEYS:
		if not inputs.has(key):
			opt.append(key)
	optional = opt
	outputs = PackedStringArray([OUT_KEY])


func run(ctx: MapBakeContext) -> bool:
	MapData.reset()
	var net: RouteNetwork = MapData.routes()
	var level: Image = ctx.get_image("block_level")
	var air: MapAirLandings = MapAirLandings.load_baked()
	var wild: Image = ctx.get_image("wild_mask")
	var ids: Image = ctx.get_image("region_id")
	if net == null or level == null or air == null or wild == null or ids == null:
		return ctx.fail("BakeTripAccess: route_network, block_level, air_landings, wild_mask or region_id missing")
	var regions: Variant = ctx.get_value("regions")
	if not (regions is Dictionary):
		return ctx.fail("BakeTripAccess: regions missing or not an object")
	var grids: Dictionary = {}
	for key: String in WalkGround.KEYS:
		var img: Image = ctx.get_image(key)
		if img != null and img.get_size() == level.get_size() and not BakeAirLandings.SKIP_GRIDS.has(key):
			grids[key] = img.get_data()
	if BakeAirLandings.snap_ground(WalkGround.new(grids, level.get_width(), level.get_height())) == null:
		return ctx.fail("BakeTripAccess: the route measure walk ground is missing or its walkable blocks differ")
	if not RouteMeasure.ground_as_baked():
		return ctx.fail("BakeTripAccess: a trail or terrain patch stands on the walk ground")
	var t0: int = Time.get_ticks_msec()
	var starts: PackedInt32Array = PackedInt32Array()
	var table: TripAccess = skeleton(net, air, pool_points(wild.get_data(), ids.get_data()), starts,
		record_points(regions))
	var spec: Dictionary = TripAccessJobs.make_spec(table, starts, gate_blocks())
	var out_dir: String = ctx.path_of(OUT_KEY) + "/"
	var tiles: PackedByteArray = TripAccessJobs.tile_digests(grids, level.get_width(), level.get_height())
	var inputs: PackedByteArray = TripAccessJobs.job_inputs(spec, net)
	var base: String = TripAccessJobs.base_md5(spec, HELPERS, HELPER_REV)
	var plan: Dictionary = TripAccessJobs.reuse_plan(out_dir, spec, base, tiles, inputs, level.get_width(),
		TripAccessJobs.full_bake())
	var todo: PackedInt32Array = plan["todo"] as PackedInt32Array
	var sample: PackedInt32Array = plan["sample"] as PackedInt32Array
	var kept: Dictionary = plan["kept"] as Dictionary
	if str(plan["why"]) != "":
		ctx.log("trip access: every job searched, %s" % plan["why"])
	else:
		ctx.log("trip access: %d of %d jobs kept, %d searched of which %d sampled kept jobs, %d changed tiles" % [
			kept.size(), TripAccessJobs.job_count(spec), todo.size(), sample.size(), int(plan["changed"])])
	spec["todo"] = todo
	var dir: String = TripAccessJobs.WORK_DIR
	var count: int = mini(TripAccessJobs.worker_count(), maxi(1, todo.size()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	TripAccessJobs.clear_dir(dir)
	if not TripAccessJobs.write_var(dir + TripAccessJobs.SPEC_FILE, spec):
		return ctx.fail("BakeTripAccess: cannot write the job spec to %s" % ProjectSettings.globalize_path(dir))
	ctx.log("trip access: %d jobs on %d workers, parts in %s" % [todo.size(), count, ProjectSettings.globalize_path(dir)])
	var why: String = TripAccessJobs.run_workers(ctx, dir, count)
	if why == "":
		why = TripAccessJobs.merge(table, spec, dir, count, plan["old"] as TripAccess, kept)
	if TripAccessJobs.drop_record(out_dir, why):
		why += "; the reuse record is removed, so the next bake searches every job"
	if why != "":
		return ctx.fail("BakeTripAccess: " + why)
	if not sample.is_empty():
		ctx.log("trip access: %d sampled kept jobs searched again, 0 mismatches" % sample.size())
	var slow: Vector2i = TripAccessJobs.slowest_job(spec, dir, count)
	table.stamp()
	var nation: PackedInt32Array = PackedInt32Array()
	var start: PackedByteArray = PackedByteArray()
	start.resize(table.anchors.size())
	for p: Vector2 in table.anchors:
		nation.append(MapData.nation_at_img(p))
	for a: int in starts:
		start[a] = 1
	var split: TripAccess = table.split(shard_keys(table, nation, start), start)
	RouteMeasure.reset()
	ctx.log("trip access: %d anchors, %d pool points, %d rows (%d pair rows, %d raw walks), %d points in %.1f min, %s"
		% [table.anchors.size(), table.pool_count(), table.row_count(), table.pair_count(), table.raw_count(),
		table.point_count(), (Time.get_ticks_msec() - t0) / 60000.0, "slowest job %d %.1f s" % [slow.x, slow.y / 1000.0]])
	ctx.put_value(OUT_KEY, split)
	var err: String = split.save_to(out_dir)
	if err != "":
		return ctx.fail("BakeTripAccess: " + err)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MapData.BAKED_DIR + SINGLE_FILE))
	var record: int = TripAccessJobs.write_changed(out_dir + TripAccessJobs.REUSE_FILE,
		TripAccessJobs.make_record(base, tiles, inputs, out_dir))
	if record < 0:
		return ctx.fail("BakeTripAccess: cannot write %s" % (out_dir + TripAccessJobs.REUSE_FILE))
	ctx.log("trip access: %d shards, %d table files and %d reuse record written, %s" % [split.shard_count(),
		split.written_files(), record, file_sizes(out_dir)])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + TripAccessJobs.SPEC_FILE))
	for k: int in count:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TripAccessJobs.part_path(dir, k)))
	RouteMeasure.use_trip_access(true, split)
	return not ctx.failed


#Shard key of each anchor: the nations of nation (one id per anchor) in id order, each cut into parts of its owning
#anchors, numbered from 0. The owner of a row is the start of a pair row whose first anchor is no start (start flags the
#starts), else its first anchor; a row is estimated at ROW_BYTES plus WALK_BYTES and its steps when walked. A part over
#SHARD_BYTES with two or more anchors is cut in two across the longer axis of its anchor positions at the half of its
#bytes. Anchors that own no row take the first key of their nation.
static func shard_keys(table: TripAccess, nation: PackedInt32Array, start: PackedByteArray) -> PackedInt32Array:
	var n: int = table.anchors.size()
	var est: PackedInt32Array = PackedInt32Array()
	est.resize(n)
	var owns: PackedByteArray = PackedByteArray()
	owns.resize(n)
	for r: int in table.row_count():
		var a: int = table.row_anchor(r)
		var b: int = table.row_other(r)
		var o: int = TripAccess.owner_anchor(a, b, table.row_flags(r), start)
		if o < 0 or o >= n:
			continue
		est[o] += ROW_BYTES + (WALK_BYTES + table.walk_size(r) - 3 if table.has_walk(r) else 0)
		owns[o] = 1
	var by_nation: Dictionary = {}
	for a: int in n:
		var id: int = nation[a] if a < nation.size() else 0
		if not by_nation.has(id):
			var fresh: Array[int] = []
			by_nation[id] = fresh
		if owns[a] != 0:
			var list: Array[int] = by_nation[id]
			list.append(a)
	var ids: Array[int] = []
	ids.assign(by_nation.keys())
	ids.sort()
	var first: Dictionary = {}
	var keys: PackedInt32Array = PackedInt32Array()
	keys.resize(n)
	var next: int = 0
	for id: int in ids:
		var parts: Array[PackedInt32Array] = []
		var owned: Array[int] = by_nation[id]
		_bisect(table.anchors, est, PackedInt32Array(owned), parts)
		first[id] = next
		for part: PackedInt32Array in parts:
			for a: int in part:
				keys[a] = next
			next += 1
		next = maxi(next, int(first[id]) + 1)
	for a: int in n:
		if owns[a] == 0:
			keys[a] = int(first[nation[a] if a < nation.size() else 0])
	return keys


#Appends ids to parts as one part when their estimates in est sum to SHARD_BYTES or less or it holds one anchor, else
#cuts them by position (ties by the other axis and the anchor index) where the running sum reaches half and recurses.
static func _bisect(points: PackedVector2Array, est: PackedInt32Array, ids: PackedInt32Array,
		parts: Array[PackedInt32Array]) -> void:
	if ids.is_empty():
		return
	var total: int = 0
	var lo: Vector2 = points[ids[0]]
	var hi: Vector2 = lo
	for a: int in ids:
		total += est[a]
		lo = lo.min(points[a])
		hi = hi.max(points[a])
	if total <= SHARD_BYTES or ids.size() < 2:
		parts.append(ids)
		return
	var ax: int = 0 if hi.x - lo.x >= hi.y - lo.y else 1
	var order: Array[int] = []
	order.assign(Array(ids))
	order.sort_custom(func(p: int, q: int) -> bool:
		var u: Vector2 = points[p]
		var v: Vector2 = points[q]
		if u[ax] != v[ax]:
			return u[ax] < v[ax]
		if u[1 - ax] != v[1 - ax]:
			return u[1 - ax] < v[1 - ax]
		return p < q)
	var acc: int = 0
	var cut: int = order.size() - 1
	for k: int in order.size():
		acc += est[order[k]]
		if 2 * acc >= total:
			cut = clampi(k + 1, 1, order.size() - 1)
			break
	_bisect(points, est, PackedInt32Array(order.slice(0, cut)), parts)
	_bisect(points, est, PackedInt32Array(order.slice(cut)), parts)


#"name bytes" of each file in dir and their total.
static func file_sizes(dir: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var total: int = 0
	for f: String in DirAccess.get_files_at(dir):
		var file: FileAccess = FileAccess.open(dir + f, FileAccess.READ)
		var n: int = file.get_length() if file != null else 0
		total += n
		parts.append("%s %d" % [f, n])
	return "%s, total %d bytes" % [", ".join(parts), total]


#Table with the anchors and the wild pool and no rows; starts receives the anchor indices of the pair row starts. pool
#holds the wild pool as pool_points gives it, records the region record points as record_points gives them.
static func skeleton(net: RouteNetwork, air: MapAirLandings, pool: Array[Vector3i], starts: PackedInt32Array,
		records: PackedVector2Array = PackedVector2Array()) -> TripAccess:
	var table: TripAccess = TripAccess.new()
	var at: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in anchor_points(net, air, at, records):
		table.add_anchor(p)
	for e: Vector3i in pool:
		var b: Vector2i = Vector2i(e.y % MapConst.BLOCKS_X, floori(float(e.y) / MapConst.BLOCKS_X))
		table.add_pool_point(e.x, (Vector2(b) + Vector2(0.5, 0.5)) * MapConst.BLOCK_PX, e.z)
	for s: Vector2 in at:
		starts.append(table.anchor_index(s))
	return table


#Anchor points in a fixed order without repeats; starts receives the pair row starts. records follow the landings and
#are no starts.
static func anchor_points(net: RouteNetwork, air: MapAirLandings, starts: PackedVector2Array,
		records: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	var seen: Dictionary = {}
	var ms: MapSettlements = MapSettlements.load_default()
	for i: int in ms.count():
		seen[LocationPoint.label_px(ms.record(i))] = true
	var lpath: String = MapData.BAKED_DIR + "labels.tres"
	var labels: MapLabelSet = load(lpath) as MapLabelSet if ResourceLoader.exists(lpath) else null
	if labels != null:
		for i: int in labels.count():
			if labels.keys[i].begins_with("poi_") or labels.keys[i].begins_with("water_"):
				seen[Vector2(labels.pos[i].x, labels.pos[i].z)] = true
	for id: int in net.nodes.size():
		var n: RouteNode = net.node(id)
		if n != null and n.kind == RouteNode.Kind.STATION and not net.edges_of(id, RouteEdge.MODE_TRAIN).is_empty():
			var img: Vector2 = RouteMeasure.node_img(id)
			seen[img] = true
			if not TripPlanner.is_road_node(net, id) and not starts.has(img):
				starts.append(img)
	for l: Dictionary in air.landings(MapAirLandings.SET_ALL):
		var node: int = TripPlanner.landing_node(net, l)
		var at: Vector2 = RouteMeasure.node_img(node) if node >= 0 else l["pos"] as Vector2
		seen[at] = true
		if not starts.has(at):
			starts.append(at)
	for p: Vector2 in records:
		seen[p] = true
	var out: PackedVector2Array = PackedVector2Array()
	for p: Variant in seen:
		out.append(p as Vector2)
	return out


#Record point (x, z) of each regions row from LocationPoint.WATER_REGIONS on, in row order; empty when doc is no
#Dictionary.
static func record_points(doc: Variant) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if not (doc is Dictionary):
		return out
	var rows: Array = (doc as Dictionary).get("regions", [])
	for i: int in range(LocationPoint.WATER_REGIONS, rows.size()):
		var rec: Dictionary = rows[i] if rows[i] is Dictionary else {}
		out.append(Vector2(float(rec.get("x", 0)), float(rec.get("z", 0))))
	return out


#Wild pool of every land region in region order as (region index, block index, tier), from the wild_mask and region_id
#block bytes.
static func pool_points(wild: PackedByteArray, ids: PackedByteArray) -> Array[Vector3i]:
	var by_region: Dictionary = {}
	for j: int in mini(wild.size(), ids.size()):
		var r: int = ids[j] - 1
		var tier: int = TripAccess.TIER_WILD if (wild[j] & LocationPoint.BIT_WILD) != 0 \
			else (TripAccess.TIER_LOOSE if (wild[j] & LocationPoint.BIT_LOOSE) != 0 else -1)
		if r < LocationPoint.WATER_REGIONS or tier < 0:
			continue
		if not by_region.has(r):
			by_region[r] = [[], []]
		((by_region[r] as Array)[tier] as Array).append(j)
	var regions: Array = by_region.keys()
	regions.sort()
	var out: Array[Vector3i] = []
	for r: int in regions:
		var left: int = TripAccess.POOL_SIZE
		for tier: int in [TripAccess.TIER_WILD, TripAccess.TIER_LOOSE]:
			var blocks: Array = (by_region[r] as Array)[tier]
			var n: int = mini(left, blocks.size())
			for k: int in n:
				out.append(Vector3i(r, int(blocks[floori((k + 0.5) * blocks.size() / float(n))]), tier))
			left -= n
	return out


#Blocks of every wall gate corridor.
static func gate_blocks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for j: int in MapConst.BLOCKS_X * MapConst.BLOCKS_Y:
		if MapWallGates.gate_id_at(j) != "":
			out.append(Vector2i(j % MapConst.BLOCKS_X, floori(float(j) / MapConst.BLOCKS_X)))
	return out
