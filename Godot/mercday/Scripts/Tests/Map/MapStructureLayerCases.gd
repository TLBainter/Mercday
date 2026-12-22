class_name MapStructureLayerCases extends RefCounted
#Palisade, layer, POI and source hygiene cases; the kit cases are in MapStructureKitCases.

const PAL_KEYS: Array[String] = ["palisade_placements", "palisade_occ", "palisade_meshes", "wall_occ"]
const PAL_IN: Array[String] = ["trail_mask", "paint", "occupancy", "block_level", "settle_level", "river_mask"]
const LAYER_KEYS: Array[String] = ["props/structures/index", "wall_meshes", "palisade_meshes"]
const POI_KEYS: Array[String] = ["settlements", "settle_hit", "fort_layout", "place_fort", "sea_frac", "river_mask"]
const GATE_KITS: Array[String] = ["pal_gpost", "pal_gate_x", "pal_gate_xR", "pal_gate_z", "pal_gate_zR"]
const SRC_FILES: Array[String] = ["res://addons/map_baker/steps/BakeWalls.gd", "res://addons/map_baker/steps/BakePalisades.gd",
	"res://addons/map_baker/steps/BakeStructureMerge.gd", "res://addons/map_baker/structures/WallPath.gd",
	"res://addons/map_baker/structures/WallMesh.gd", "res://addons/pixel_model/PixelKitWalls.gd"]
const STAKE_KITS: Array[String] = ["pal_1", "pal_2", "pal_3", "pal_4", "pal_5"]

static func run_all(res: Dictionary, d: Dictionary) -> void:
	if MapStructureTests.need(res, d, PAL_KEYS) and MapStructureTests.need(res, d, PAL_IN):
		_palisade_gates(res, d)
		_palisade_stakes(res, d)
	if MapStructureTests.need(res, d, LAYER_KEYS):
		_structures_layer(res, d)
	if MapStructureTests.need(res, d, POI_KEYS):
		_poi_owners(res, d)
		_poi_placements(res, d)
	_source_hygiene(res)
	_gate_builder_kits(res)
	MapStructureKitCases.run_all(res)
static func _runs(f: Array) -> Array:
	var out: Array = []
	for i: int in f.size():
		if f[i] and (i == 0 or not f[i - 1]):
			out.append([i, i])
		elif f[i]:
			out[-1][1] = i
	return out
static func _pois(d: Dictionary) -> Array:
	if not d.has("pois"):
		var fl: Variant = (d["ctx"] as MapBakeContext).get_value("fort_layout")
		var els: Array = (fl as Dictionary).get("elements", []) if fl is Dictionary else []
		d["pois"] = els.filter(func(e: Dictionary) -> bool: return ["temple", "landmark"].has(String(e.get("kind", ""))))
	return d["pois"]
static func _palisade_gates(res: Dictionary, d: Dictionary) -> void:
	var trail: PackedByteArray = MapStructureTests.bytes(d, "trail_mask")
	var paint: PackedByteArray = MapStructureTests.bytes(d, "paint")
	var go: float = BakePalisades.GATE_HALF / WallPath.PAL_STEP
	var bad: Array[String] = []
	var total: int = 0
	for w: Dictionary in d["pal"]:
		var id: String = String(w["id"])
		var pts: Array = w["pts"]
		var n: int = pts.size() >> 1
		var f: Array = []
		for i: int in n:
			var j: int = WallPath.cell(float(pts[2 * i]), float(pts[2 * i + 1]))
			f.append(trail[j] != 0 or paint[j] != 0)
		var gates: Array = w["gates"]
		var brs: Array = gates.filter(func(g: Dictionary) -> bool: return g["kind"] == "bridge")
		var used: Dictionary = {}
		total += gates.size()
		for r: Array in _runs(f):
			var m: float = (r[0] + r[1]) / 2.0
			if r[1] - r[0] >= BakePalisades.GATE_RUN or not _far(m, brs, floori(go)):
				continue
			var lo: int = maxi(0, ceili(m - go))
			var hi: int = mini(n - 1, floori(m + go))
			var hit: bool = false
			for gi: int in gates.size():
				if gates[gi]["kind"] == "trail" and int(gates[gi]["a"]) <= lo and hi <= int(gates[gi]["b"]):
					used[gi] = true
					hit = true
			if not hit:
				bad.append("%s short run %d..%d is 16 px clear of bridges and has no trail gate" % [id, r[0], r[1]])
		for gi: int in gates.size():
			var g: Dictionary = gates[gi]
			var kind: String = String(g["kind"])
			if kind == "trail" and not used.has(gi):
				bad.append("%s trail gate %d..%d covers no short run 16 px clear of every bridge" % [id, g["a"], g["b"]])
			elif kind == "bridge" and String(g["bridge"]).is_empty():
				bad.append("%s gate %d..%d bridge id" % [id, g["a"], g["b"]])
			elif kind != "trail" and kind != "bridge":
				bad.append("%s gate kind %s" % [id, kind])
			var lv: int = int(g["leaves"])
			if int(g["posts"]) > 2 or (lv != 0 and lv != 2) or (lv == 2 and int(g["posts"]) != 2):
				bad.append("%s gate %d..%d posts %s leaves %s" % [id, g["a"], g["b"], g["posts"], g["leaves"]])
	TestFixtures.check(res,
		"gates are bridge gates or short trail runs 16 px clear of every bridge; clear runs all gated; posts, leaves",
		bad.is_empty() and total > 0, "%d gates; %s" % [total, TestFixtures.detail(bad, total, "gates")])
#True when no bridge point lies within BR_DROP of run mid m; a bridge k sits fg points inside each unclipped gate end.
static func _far(m: float, brs: Array, fg: int) -> bool:
	for g: Dictionary in brs:
		var gap: float = (int(g["a"]) + fg - m) if m < int(g["a"]) else ((m - int(g["b"]) + fg) if m > int(g["b"]) else 0.0)
		if gap * WallPath.PAL_STEP < BakePalisades.BR_DROP:
			return false
	return true
static func _gate_builder_kits(res: Dictionary) -> void:
	var bp: BakePalisades = BakePalisades.new()
	var rows: Array = []
	var bad: Array[String] = []
	for dz: int in 2:
		var pts: PackedFloat32Array = PackedFloat32Array()
		for i: int in 9:
			pts.append_array(PackedFloat32Array([100.0 + WallPath.PAL_STEP * i * (1 - dz), 100.0 + WallPath.PAL_STEP * i * dz]))
		var g: Dictionary = bp._gate(pts, 3, 5, [10.0, "unit"], 60.0, rows)
		if int(g["posts"]) != 2 or int(g["leaves"]) != 2:
			bad.append("axis %d posts %s leaves %s" % [dz, g["posts"], g["leaves"]])
	var seen: Dictionary = {}
	for r: Dictionary in rows:
		seen[String(r["kit"])] = true
		if not String(r["kit"]).begins_with("lintel_") and not GATE_KITS.has(String(r["kit"])):
			bad.append("kit %s" % r["kit"])
	for k: String in GATE_KITS:
		if not seen.has(k) or not PixelKitWalls.ids().has(k):
			bad.append("gate kit %s not emitted or not a PixelKitWalls id" % k)
	TestFixtures.check(res,
		"gate builder emits only pal_gpost and pal_gate_x/xR/z/zR kits, all PixelKitWalls ids; 2 posts and 2 leaves",
		bad.is_empty(), TestFixtures.detail(bad, rows.size(), "rows"))
static func _palisade_stakes(res: Dictionary, d: Dictionary) -> void:
	var lv: PackedByteArray = RouteLand.levels(d["ctx"] as MapBakeContext, false)
	var occ: PackedByteArray = MapStructureTests.bytes(d, "occupancy")
	var river: PackedByteArray = MapStructureTests.bytes(d, "river_mask")
	var trail: PackedByteArray = MapStructureTests.bytes(d, "trail_mask")
	var paint: PackedByteArray = MapStructureTests.bytes(d, "paint")
	var cells: Dictionary = {}
	var bad: Array[String] = []
	var stakes: int = 0
	var side: int = 0
	for w: Dictionary in d["pal"]:
		stakes += (w["stakes"] as Array).size()
		side += int(w["sidestepped"])
		for s: Dictionary in w["stakes"]:
			var j: int = WallPath.cell(float(s["x"]), float(s["z"]))
			cells[j] = true
			var ok0: bool = int(lv[j]) >= MapConst.LEVEL_SHORE and river[j] == 0 and occ[j] != 1 and occ[j] != 2 \
				and trail[j] == 0 and paint[j] == 0
			if not ok0 or not STAKE_KITS.has(String(s["kit"])) or absf(float(s["tilt"])) > BakePalisades.CROOK_LEAN + 1e-6 \
					or absf(float(s["pitch"])) > BakePalisades.PITCH + 1e-6:
				bad.append("%s stake %d at cell %d" % [w["id"], int(s["i"]), j])
	var pocc: PackedByteArray = MapStructureTests.bytes(d, "palisade_occ")
	var wocc: PackedByteArray = MapStructureTests.bytes(d, "wall_occ")
	var nz: PackedInt32Array = MapStructureTests.nonzero(d, "palisade_occ")
	for j: int in nz:
		if not cells.has(j) or pocc[j] != 3 or wocc[j] == 0:
			bad.append("occ cell %d" % j)
	TestFixtures.check(res,
		"stakes: 365 placed, 74 sidestepped, cells ok0, kits and lean valid, palisade_occ 3 on stake cells only",
		bad.is_empty() and stakes == 365 and side == 74 and nz.size() == cells.size(),
		"stakes %d sidestepped %d occ %d cells %d; %s" % [stakes, side, nz.size(), cells.size(),
		TestFixtures.detail(bad, stakes, "stakes")])
static func _structures_layer(res: Dictionary, d: Dictionary) -> void:
	var idx: MapChunkIndex = (d["ctx"] as MapBakeContext).get_value("props/structures/index") as MapChunkIndex
	if idx == null:
		TestFixtures.check(res, "structures index loads as a MapChunkIndex", false, "null")
		return
	var nats: Dictionary = {}
	var sum: int = 0
	for m: Dictionary in (d["wall_meshes"] as Array) + (d["pal_meshes"] as Array):
		var key: String = "%d,%d" % [int(m["chunk"][0]), int(m["chunk"][1])]
		if not nats.has(key):
			nats[key] = {}
		(nats[key] as Dictionary)[int(m["nation"])] = true
		sum += int(m["verts"])
	var bad: Array[String] = []
	var n: int = idx.paths.size()
	for i: int in n:
		var sv: PackedInt32Array = idx.surfaces_of(i)
		var tot: int = 0
		for s: int in sv:
			tot += s
			if s > MapConst.STRUCT_CHUNK_VERTS:
				bad.append("chunk %d surface of %d verts" % [i, s])
		if sv.size() > BakeBudgetCheck.STRUCT_DRAW_CAP or tot != idx.vert_counts[i]:
			bad.append("chunk %d: %d surfaces, sum %d vs %d" % [i, sv.size(), tot, idx.vert_counts[i]])
	for i: int in range(0, n, maxi(1, (n + 7) >> 3)):
		var mesh: ArrayMesh = ResourceLoader.load(idx.paths[i], "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
		var key: String = "%d,%d" % [int(idx.coords[i].x), int(idx.coords[i].y)]
		if mesh == null or not nats.has(key):
			bad.append("chunk %s unreadable or without mesh rows" % key)
			continue
		var ns: Dictionary = nats[key]
		for s: int in mesh.get_surface_count():
			var c0: PackedByteArray = mesh.surface_get_arrays(s)[Mesh.ARRAY_CUSTOM0]
			for v: int in c0.size() >> 2:
				var gate_leaf: bool = c0[4 * v + 1] == MapGroupState.Kind.GATE and c0[4 * v + 2] > 0
				if not gate_leaf and (c0[4 * v + 1] != 0 or c0[4 * v + 2] != 0) or not ns.has(int(c0[4 * v])):
					bad.append("chunk %s vertex %d tag %d,%d,%d" % [key, v, c0[4 * v], c0[4 * v + 1], c0[4 * v + 2]])
					break
	TestFixtures.check(res, "structures layer: surfaces and draws within caps, sums match, tags clean, mesh rows add up",
		idx.layer == MapConst.STRUCT_LAYER and n > 0 and sum == idx.total_verts() and bad.is_empty(),
		"layer %s chunks %d rows %d vs index %d; %s" % [idx.layer, n, sum, idx.total_verts(), TestFixtures.detail(bad, n, "chunks")])
static func _poi_owners(res: Dictionary, d: Dictionary) -> void:
	MapSettlements.reset()
	var ms: MapSettlements = MapSettlements.load_default()
	var hit: PackedByteArray = MapStructureTests.bytes(d, "settle_hit")
	var by: Dictionary = {}
	for e: Dictionary in _pois(d):
		by[String(e["id"])] = e
	var bad: Array[String] = []
	for owner: int in range(109, 124):
		var r: Dictionary = ms.record(MapSettlements.index_from_pick(owner))
		var rc: Array = r.get("rect", [0, 0, -1, -1])
		var painted: bool = false
		for cz: int in range(int(rc[1]) >> 1, (int(rc[3]) >> 1) + 1):
			for cx: int in range(int(rc[0]) >> 1, (int(rc[2]) >> 1) + 1):
				painted = painted or hit[cz * SettlementGrid.RW + cx] == owner
		var e: Dictionary = by.get(String(r.get("id", "")), {})
		if int(r.get("owner", 0)) != owner or int(r.get("index", -1)) != owner - 1 or not ["temple", "landmark"].has(r.get("kind")):
			bad.append("owner %d row %s kind %s" % [owner, r.get("id"), r.get("kind")])
		elif not painted or e.is_empty() or int(e["x"]) != int(r["x"]) or int(e["z"]) != int(r["z"]):
			bad.append("owner %d %s unpainted or moved" % [owner, r["id"]])
	TestFixtures.check(res,
		"owners 109..123 are temple or landmark rows, painted in settle_hit, at their fort_layout position",
		bad.is_empty() and ms.count() >= 123, "rows %d; %s" % [ms.count(), TestFixtures.detail(bad, 15, "owners")])
static func _poi_placements(res: Dictionary, d: Dictionary) -> void:
	var ps: MapPlacementSet = (d["ctx"] as MapBakeContext).get_value("place_fort") as MapPlacementSet
	var ms: MapSettlements = MapSettlements.load_default()
	var sea: PackedByteArray = MapStructureTests.bytes(d, "sea_frac")
	var river: PackedByteArray = MapStructureTests.bytes(d, "river_mask")
	var pois: Array = _pois(d)
	var bad: Array[String] = []
	for e: Dictionary in pois:
		var rc: Array = ms.record(ms.index_of_id(String(e["id"]))).get("rect", [0, 0, -1, -1])
		var found: bool = false
		for i: int in (ps.count() if ps != null else 0):
			var p: Vector3 = ps.pos(i)
			if absf(p.x - float(e["x"])) > 1.0 or absf(p.z - float(e["z"])) > 1.0 or not ps.model_of(i).begins_with(String(e["kit"])):
				continue
			found = true
			var j: int = WallPath.cell(p.x, p.z)
			if p.x < float(rc[0]) or p.x > float(rc[2]) or p.z < float(rc[1]) or p.z > float(rc[3]) or sea[j] >= 128 or river[j] != 0:
				bad.append("%s outside its rect or wet" % e["id"])
		if not found:
			bad.append("%s has no fort placement" % e["id"])
	TestFixtures.check(res, "each of 15 POI kit placements lies in its rect on dry ground",
		pois.size() == 15 and bad.is_empty(),
		"%d POIs; %s" % [pois.size(), TestFixtures.detail(bad, pois.size(), "POIs")])
static func _source_hygiene(res: Dictionary) -> void:
	var bad: Array[String] = []
	for path: String in SRC_FILES:
		if not FileAccess.file_exists(path):
			bad.append("missing " + path.get_file())
			continue
		var text: String = FileAccess.get_file_as_string(path)
		for word: String in ["randi(", "randf(", "modifies"]:
			if text.contains(word):
				bad.append("%s contains %s" % [path.get_file(), word])
	for path: String in SRC_FILES.slice(0, 3):
		var sc: GDScript = load(path) as GDScript if FileAccess.file_exists(path) else null
		var cm: Dictionary = sc.get_script_constant_map() if sc != null else {}
		if int(cm.get("STAGE", -1)) != 7 or int(cm.get("HELPER_REV", 0)) < 1:
			bad.append("%s STAGE or HELPER_REV" % path.get_file())
	TestFixtures.check(res, "sources have no randi, randf or modifies; steps carry STAGE 7 and HELPER_REV >= 1",
		bad.is_empty(),
		TestFixtures.detail(bad, SRC_FILES.size(), "files"))
