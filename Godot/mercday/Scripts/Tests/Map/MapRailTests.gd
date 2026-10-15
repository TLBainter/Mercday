class_name MapRailTests extends RefCounted
#Rail bake outputs on the baked data, the RJ source graph and unit cases; reads Baked/ and Art/Map/Source only.
#Run: godot --headless --path . -- --map-rail-tests

const B: String = MapData.BAKED_DIR
const SRC: String = "res://Art/Map/Source/map-paths-railroad.json"
const KEYS: Array[String] = ["rail_aligned", "rail_profile", "rail_bridge_list", "rail_lines", "station_list", "rail_mask",
	"block_raw", "block_level", "sea_frac", "river_mask", "route_network", "props/rail/index"]
const JSONS: Dictionary = {"aligned": "rail_aligned", "profile": "rail_profile", "bridges": "rail_bridge_list",
	"lines": "rail_lines", "stations": "station_list"}
const FROM_NAME: String = "Marida Station"
const TO_NAME: String = "Dukstalon Memorial Station"
const TRAIL_EDGES: int = 518
const IMAGES: Dictionary = {"raw": "block_raw", "level": "block_level", "sea": "sea_frac", "river": "river_mask",
	"mask": "rail_mask"}


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SRC))
	var src: Dictionary = parsed if parsed is Dictionary else {}
	var d: Dictionary = {"rj": src}
	TestFixtures.check(res, "RJ source loads", not src.is_empty(), SRC)
	if not src.is_empty():
		MapRailCases.rl1(res, d)
	MapRailCases.rl15(res, d)
	var ready: bool = true
	for key: String in KEYS:
		ready = MapTestFixtures.require_baked(res, key) and ready
	if ready and not src.is_empty():
		d.merge(_data())
		MapRailCases.rl2(res, d)
		MapRailCases.rl3(res, d)
		MapRailCases.rl4(res, d)
		MapRailCases.rl5(res, d)
		MapRailCases.rl6(res, d)
		MapRailCases.rl7(res, d)
		MapRailCases.rl8(res, d)
		MapRailCases.rl9(res, d)
		MapRailCases.rl10(res, d)
		MapRailCases.rl11(res, d)
		if d["network"] != null:
			rl12(res, d)
			rl13(res, d)
			rl20(res, d)
		else:
			TestFixtures.check(res, "RL12 route_network loads", false, "RouteNetwork.load_baked returned null")
		MapRailCases.rl14(res, d)
		rl16(res, d)
		MapRailCases.rl17(res, d)
		MapRailCases.rl18(res, d)
		rl19(res, d)
	return TestFixtures.summarize(res, "MAP RAIL")


#The contract keys plus "changed": ascending indices of every cell where block_level differs from block_raw.
#run merges them into its data dictionary, which already holds "rj", the RJ source.
static func _data() -> Dictionary:
	var d: Dictionary = {"network": RouteNetwork.load_baked()}
	for k: String in JSONS:
		d[k] = JSON.parse_string(FileAccess.get_file_as_string(B + str(JSONS[k]) + ".json"))
	for k: String in IMAGES:
		d[k] = SettlementGrid.bytes_of(load(B + str(IMAGES[k]) + ".res") as Image)
	var raw: PackedByteArray = d["raw"]
	var level: PackedByteArray = d["level"]
	var changed: PackedInt32Array = PackedInt32Array()
	for j: int in raw.size():
		if raw[j] != level[j]:
			changed.append(j)
	d["changed"] = changed
	return d


static func rl12(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var train: int = 0
	var bad: int = 0
	for e: RouteEdge in net.edges:
		if e.mode_mask != RouteEdge.MODE_TRAIN:
			continue
		train += 1
		bad += int(net.nodes[e.a].kind != RouteNode.Kind.STATION or net.nodes[e.b].kind != RouteNode.Kind.STATION
			or e.surface != -1 or e.bridge_id != -1)
	var rest: int = net.edges.size() - train
	TestFixtures.check(res, "RL12 14 TRAIN edges between STATION nodes, surface and bridge -1; %d other edges" % TRAIL_EDGES,
		train == 14 and bad == 0 and rest == TRAIL_EDGES, "train %d bad %d other %d" % [train, bad, rest])


static func _station_node(net: RouteNetwork, d: Dictionary, station: String) -> int:
	for st: Dictionary in (d["stations"] as Dictionary)["stations"]:
		if st["id"] == station:
			return net.node_for_settlement(StringName(str(st["key"])))
	return -1


static func rl13(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var a: int = _station_node(net, d, FROM_NAME)
	var b: int = _station_node(net, d, TO_NAME)
	var path: RoutePath = net.route(a, b, RouteEdge.MODE_TRAIN)
	var days: float = path.days("train")
	TestFixtures.check(res, "RL13 train route Marida to Dukstalon is 3640.2 km +-1% and 14.56 +-0.2 days",
		a >= 0 and b >= 0 and not path.is_empty() and absf(path.length_km - 3640.2) <= 36.402 and absf(days - 14.56) <= 0.2,
		"%.1f km %.2f days" % [path.length_km, days])


static func rl16(res: Dictionary, _d: Dictionary) -> void:
	var idx: MapChunkIndex = load(MapData.BAKED_DIR + "props/rail/index.tres") as MapChunkIndex
	var over: int = 0
	var bad: int = 0
	var n: int = idx.coords.size() if idx != null else 0
	for i: int in n:
		for v: int in idx.surfaces_of(i):
			over += int(v > MapConst.STRUCT_CHUNK_VERTS)
	var picks: Array = [0, n >> 1, n - 1] if n > 0 else []
	for i: int in picks:
		var mesh: ArrayMesh = load(idx.paths[i]) as ArrayMesh
		bad += int(mesh == null)
		for s: int in mesh.get_surface_count() if mesh != null else 0:
			var arr: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			var tags: PackedByteArray = arr if arr is PackedByteArray else PackedByteArray()
			for k: int in range(0, tags.size(), 4):
				bad += int(tags[k] != tags[0])
			bad += int(tags.is_empty())
	TestFixtures.check(res, "RL16 rail index has layer rail, surfaces within the cap, one nation byte per sampled surface",
		idx != null and idx.layer == &"rail" and n > 0 and over == 0 and bad == 0,
		"%d chunks, %d over, %d mixed, empty or unloaded" % [n, over, bad])


static func rl19(res: Dictionary, d: Dictionary) -> void:
	var worst: float = 0.0
	var total: float = 0.0
	for a: Dictionary in d["aligned"]:
		var f: Array = a["pts"]
		for k: int in range(2, f.size() - 1, 2):
			var g: float = Vector2(float(f[k - 2]), float(f[k - 1])).distance_to(Vector2(float(f[k]), float(f[k + 1])))
			worst = maxf(worst, g)
			total += g
	TestFixtures.check(res, "RL19 sample gap <= 1.5 px and total length 6650.7 px +-0.5%", worst <= 1.5
		and absf(total - 6650.7) <= 6650.7 * 0.005, "max gap %.3f, total %.1f" % [worst, total])


static func rl20(res: Dictionary, d: Dictionary) -> void:
	var net: RouteNetwork = d["network"]
	var a: int = _station_node(net, d, FROM_NAME)
	var b: int = _station_node(net, d, TO_NAME)
	var foot_train: int = 0
	var train_other: int = 0
	for eid: int in net.route(a, b, RouteEdge.MODE_FOOT).edge_ids:
		foot_train += int((net.edge(eid).mode_mask & RouteEdge.MODE_TRAIN) != 0)
	for eid: int in net.route(a, b, RouteEdge.MODE_TRAIN).edge_ids:
		train_other += int(net.edge(eid).mode_mask != RouteEdge.MODE_TRAIN)
	TestFixtures.check(res, "RL20 foot route uses no TRAIN edge; train route uses only TRAIN edges",
		a >= 0 and b >= 0 and foot_train == 0 and train_other == 0,
		"foot on train %d, train on other %d" % [foot_train, train_other])
