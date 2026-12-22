class_name PixelBuildingTests extends RefCounted

#Building kits against the buildings.json oracle, determinism, variants, helper vertex counts and the baked kit files.
#Run: godot --headless --path . -- --pixel-building-tests. Nothing is written.

const ORACLE_PATH: String = "res://Scripts/Tests/Map/Fixtures/buildings.json"
const R: float = 0.4
const AABB_TOL: float = 0.5
const FRAME_UNIT: float = 2.0
const LOW_TOL: float = 1.0
const WALLED_VERTS: int = 6000
const BUERN_KITS: PackedStringArray = ["hut", "stall", "dar", "riad", "tower_house", "domed", "hammam", "merchant",
	"caravanserai", "minaret", "kremlin_tower", "stepped_kasbah", "l_house", "round_tower", "cathedral", "shatyor",
	"windcatcher"]

static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ORACLE_PATH))
	var kits: Dictionary = (doc as Dictionary).get("kits", {}) if doc is Dictionary else {}
	var ids: PackedStringArray = PixelKitBuilder.building_ids()
	var atlas: PixelAtlas = PixelAtlas.load_default()
	PixelKitBuildingHelpers.fixed_r = -1.0
	_buildings_load(res, kits, ids)
	_oracle_dims_parts(res, kits, ids)
	_ids_disjoint(res, ids)
	var meshes: Dictionary = {}
	for id: String in ids:
		var m: PixelModel = build(id, 0)
		if m != null:
			meshes[id] = _mesh(m, atlas)
	_build_deterministic(res, ids, atlas, meshes)
	_variant_rules(res, ids, atlas)
	_vertex_counts(res, atlas)
	_baked_aabb(res, kits, ids, meshes)
	_vertex_cap(res, meshes)
	_palette_copies(res, meshes)
	_temple_kits(res, meshes)
	_dock_deck(res, ids)
	return TestFixtures.summarize(res, "PIXEL BUILDINGS")

static func build(id: String, v: int = 0) -> PixelModel:
	var style: StringName = StringName(id.get_slice("@", 1)) if id.contains("@") else &"buern"
	return PixelKitBuilder.build(StringName(id), style, R, v)

static func _mesh(m: PixelModel, atlas: PixelAtlas) -> ArrayMesh:
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(atlas)
	return b.build(m, 1.0)

static func _count(mesh: ArrayMesh) -> int:
	return mesh.surface_get_array_len(0) if mesh.get_surface_count() > 0 else 0

static func _digest(mesh: ArrayMesh) -> String:
	var h: HashingContext = HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	for s: int in mesh.get_surface_count():
		h.update(var_to_bytes(mesh.surface_get_arrays(s)))
	return h.finish().hex_encode()

static func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) <= 1e-6 * maxf(1.0, maxf(absf(float(a)), absf(float(b))))
	if a is Array and b is Array:
		var n: int = (a as Array).size()
		return n == (b as Array).size() and range(n).all(func(i: int) -> bool: return _same(a[i], b[i]))
	return typeof(a) == typeof(b) and a == b

static func _flag(res: Dictionary, label: String, bad: Array[String], total: int) -> void:
	TestFixtures.check(res, label, total > 0 and bad.is_empty(), TestFixtures.detail(bad, total, "kits", 8))

static func _part_diff(id: String, idx: int, want: Dictionary, got: Dictionary) -> String:
	for k: String in want:
		if not got.has(k):
			return "%s part %d field %s missing" % [id, idx, k]
		if k == "tex":
			var faces: Dictionary = got[k] if got[k] is Dictionary else {}
			for face: String in want[k]:
				var t: Variant = faces.get(face)
				var tid: String = ""
				if t is Dictionary and (t as Dictionary).has("id"):
					tid = str((t as Dictionary)["id"])
				elif t != null:
					tid = str(t)
				if tid != str(want[k][face]):
					return "%s part %d tex %s want %s got %s" % [id, idx, face, str(want[k][face]), tid]
		elif k == "tint":
			var wt: String = "" if want[k] == null else str(want[k]).to_lower()
			var gt: String = "" if got[k] == null else str(got[k]).to_lower()
			if wt != gt:
				return "%s part %d tint want %s got %s" % [id, idx, str(want[k]), str(got[k])]
		elif not _same(want[k], got[k]):
			return "%s part %d field %s want %s got %s" % [id, idx, k, str(want[k]), str(got[k])]
	return ""

static func _buildings_load(res: Dictionary, kits: Dictionary, ids: PackedStringArray) -> void:
	TestFixtures.check(res, "buildings.json loads", not kits.is_empty(), "%d kits in %s" % [kits.size(), ORACLE_PATH])
	var bad: Array[String] = []
	for id: String in ids:
		if not kits.has(id):
			bad.append("%s not in oracle" % id)
	for key: String in kits:
		if not key.contains("@") and not ids.has(key):
			bad.append("%s not in building_ids" % key)
	_flag(res, "oracle and building_ids agree", bad, ids.size())

static func _oracle_dims_parts(res: Dictionary, kits: Dictionary, ids: PackedStringArray) -> void:
	var dims: Array[String] = []
	var parts: Array[String] = []
	var total: int = 0
	PixelKitBuildingHelpers.fixed_r = R
	for id: String in ids:
		var m: PixelModel = build(id, 0) if kits.has(id) else null
		if m == null:
			continue
		total += 1
		var want: Dictionary = kits[id]
		var first: Array = want["first3"]
		var why: String = ""
		if m.parts.size() != int(want["parts"]):
			why = "%s parts want %d got %d" % [id, int(want["parts"]), m.parts.size()]
		for i: int in mini(first.size(), m.parts.size()):
			if why.is_empty():
				why = _part_diff(id, i, first[i], m.parts[i].to_dict())
		if not why.is_empty():
			parts.append(why)
		if not _same(m.W, want["W"]) or not _same(m.D, want["D"]):
			dims.append("%s W x D want %s x %s got %s x %s" % [id, str(want["W"]), str(want["D"]), str(m.W), str(m.D)])
	PixelKitBuildingHelpers.fixed_r = -1.0
	_flag(res, "W and D equal the oracle", dims, total)
	_flag(res, "part count and first 3 parts equal the oracle", parts, total)

static func _ids_disjoint(res: Dictionary, ids: PackedStringArray) -> void:
	var bad: Array[String] = []
	var kit_ids: PackedStringArray = PixelKitBuilder.ids()
	for i: int in ids.size():
		if (i > 0 and not ids[i - 1] < ids[i]) or kit_ids.has(ids[i]):
			bad.append("%s unsorted, repeated or also in ids()" % ids[i])
	_flag(res, "building_ids sorted, unique, disjoint from ids", bad, ids.size())

static func _build_deterministic(res: Dictionary, ids: PackedStringArray, atlas: PixelAtlas, meshes: Dictionary) -> void:
	var bad: Array[String] = []
	for id: String in ids:
		var again: PixelModel = build(id, 0)
		if not meshes.has(id) or again == null or _digest(_mesh(again, atlas)) != _digest(meshes[id] as ArrayMesh):
			bad.append(id)
	_flag(res, "build is deterministic", bad, ids.size())

static func _differ(id: String, atlas: PixelAtlas) -> bool:
	var a: PixelModel = build(id, 0)
	var b: PixelModel = build(id, 1)
	return a == null or b == null or _digest(_mesh(a, atlas)) != _digest(_mesh(b, atlas))

static func _variant_rules(res: Dictionary, ids: PackedStringArray, atlas: PixelAtlas) -> void:
	var bad: Array[String] = []
	if not ids.has("kt_falsefront") or not _differ("kt_falsefront", atlas):
		bad.append("kt_falsefront variants equal or missing")
	if not ids.has("hut") or _differ("hut", atlas):
		bad.append("hut variants differ or missing")
	_flag(res, "variants differ for falsefront and match for hut", bad, 2)

static func _vertex_counts(res: Dictionary, atlas: PixelAtlas) -> void:
	var bad: Array[String] = []
	var rows: Array = [["card", PixelKitBuildingHelpers.card(5.0, 5.0, 0.0, 4.0, 3.0, "#ffffff", "pise_wall"), 4]]
	var profs: Dictionary = {"cyl": PixelKitBuildingHelpers.cyl(2.0, 3.0), "cone": PixelKitBuildingHelpers.cone(2.0, 3.0),
		"onion": PixelKitBuildingHelpers.onion(2.0, 3.0)}
	for kind: String in profs:
		var part: PixelPart = PixelKitBuildingHelpers.lathe(5.0, 5.0, 0.0, profs[kind], "#ffffff")
		rows.append([kind, part, ((part.prof.size() >> 1) - 1) * MapConst.LATHE_SEGMENTS * 4])
	for row: Array in rows:
		var m: PixelModelStatic = PixelModelStatic.new()
		var list: Array[PixelPart] = [row[1] as PixelPart]
		m.W = 10.0
		m.D = 10.0
		m.set_parts(list)
		var got: int = _count(_mesh(m, atlas))
		if got != int(row[2]) or got <= 0:
			bad.append("%s verts want %d got %d" % [row[0], int(row[2]), got])
	_flag(res, "card and lathe vertex counts", bad, rows.size())

static func _baked_aabb(res: Dictionary, kits: Dictionary, ids: PackedStringArray, meshes: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "kits/hashes"):
		return
	var bad: Array[String] = []
	var worst: float = 0.0
	for id: String in ids:
		var path: String = "%skits/%s#0.res" % [MapData.BAKED_DIR, id]
		var baked: ArrayMesh = load(path) as ArrayMesh if ResourceLoader.exists(path) else null
		if baked == null or not meshes.has(id):
			bad.append("%s unbaked" % id)
			continue
		var bb: AABB = baked.get_aabb()
		var fresh: AABB = (meshes[id] as ArrayMesh).get_aabb()
		if bb.position.distance_to(fresh.position) > AABB_TOL or bb.size.distance_to(fresh.size) > AABB_TOL:
			bad.append("%s baked %s fresh %s" % [id, str(bb), str(fresh)])
		elif kits.has(id):
			var w: float = float(kits[id]["W"]) * MapConst.TEXEL_K
			var d: float = float(kits[id]["D"]) * MapConst.TEXEL_K
			var out: float = maxf(maxf(-w / 2.0 - bb.position.x, bb.end.x - w / 2.0), maxf(-d - bb.position.z, bb.end.z))
			var gap: float = maxf(bb.position.x + w / 2.0, w / 2.0 - bb.end.x)
			var low: float = -bb.position.y
			var is_dock: bool = PixelKitCivic.DOCKS.has(id.get_slice("_", 0))
			var lv: String = id.get_slice("@", 0).get_slice("_", 2)
			var sink: float = PixelKitCivic.deck_rise(int(lv.substr(1))) * PixelPrim.KY if lv.begins_with("l") else 0.0
			if id == "lm_sky_city":
				sink = PixelKitSkyCity.BURY * PixelKitSkyCity.SCALE * PixelPrim.KY
			worst = maxf(worst, maxf(out, 0.0 if is_dock else gap))
			if out > FRAME_UNIT or (gap > FRAME_UNIT and not is_dock) or low > LOW_TOL + sink:
				bad.append("%s out %.2f gap %.2f low %.2f px, w %.1f d %.1f" % [id, out, gap, low, w, d])
	var ok: bool = not ids.is_empty() and bad.is_empty()
	TestFixtures.check(res, "baked kit AABB within 2 px of the footprint frame", ok,
			"max over %.2f px" % worst if ok else TestFixtures.detail(bad, ids.size(), "kits", 8))

static func _vertex_cap(res: Dictionary, meshes: Dictionary) -> void:
	var bad: Array[String] = []
	for id: String in meshes:
		var n: int = _count(meshes[id] as ArrayMesh)
		if n > (WALLED_VERTS if id.begins_with("walled_core_") or id == "lm_sky_city" else 2000) or n == 0:
			bad.append("%s %d verts" % [id, n])
	_flag(res, "max verts per kit <= 2000 (walled cores and lm_sky_city 6000)", bad, meshes.size())

static func _palette_copies(res: Dictionary, meshes: Dictionary) -> void:
	var bad: Array[String] = []
	var recolored: int = 0
	var total: int = 0
	for base: String in BUERN_KITS:
		for style: String in ["vaernebo", "rossade"]:
			var copy: String = "%s@%s" % [base, style]
			total += 1
			if not meshes.has(base) or not meshes.has(copy):
				bad.append("%s or %s missing" % [base, copy])
				continue
			var a: Array = (meshes[base] as ArrayMesh).surface_get_arrays(0)
			var b: Array = (meshes[copy] as ArrayMesh).surface_get_arrays(0)
			for slot: int in Mesh.ARRAY_MAX:
				if slot != Mesh.ARRAY_COLOR and a[slot] != b[slot]:
					bad.append("%s differs from %s in array %d" % [copy, base, slot])
					break
			if a[Mesh.ARRAY_COLOR] != b[Mesh.ARRAY_COLOR]:
				recolored += 1
	TestFixtures.check(res, "palette copies differ in COLOR only", total > 0 and bad.is_empty() and recolored > 0,
		"%s; %d of %d copies recolored" % [TestFixtures.detail(bad, total, "copies", 8), recolored, total])

#Dock "_l<n>" copies: the wl deck plank top sits DECK_TOP over the water line and one stair step spans plot top to deck.
static func _dock_deck(res: Dictionary, ids: PackedStringArray) -> void:
	var bad: Array[String] = []
	var total: int = 0
	for id: String in ids:
		var lv: String = id.get_slice("@", 0).get_slice("_", 2)
		if not id.begins_with("dock_") or not lv.begins_with("l"):
			continue
		total += 1
		var dy: float = PixelKitCivic.deck_rise(int(lv.substr(1)))
		var m: PixelModel = build(id, 0)
		if m == null:
			bad.append("%s did not build" % id)
			continue
		var deck: float = INF
		var plank: PixelPart = null
		var stair: bool = false
		for q: PixelPart in m.parts:
			if q.extra.has("wl") and q.tint_color == "#9a7048":
				deck = q.y + q.h
				plank = q
		for q: PixelPart in m.parts:
			if not q.extra.has("wl") and absf(q.y - deck) < 0.01 and absf(q.y + q.h) < 0.01:
				stair = _shore_edge(plank, q)
		if absf(deck + dy - PixelKitCivic.DECK_TOP) > 1.0 or not stair:
			bad.append("%s deck top %.2f over water line, stair %s" % [id, deck + dy, str(stair)])
	_flag(res, "dock deck at the water line with a stair to the plot top", bad, total)


#The top step starts flush with the deck plank's shore end along the plank's long axis, so no gap opens at the plot edge.
static func _shore_edge(plank: PixelPart, step: PixelPart) -> bool:
	if plank == null:
		return false
	var along_z: bool = plank.d >= plank.w
	var pc: float = plank.z if along_z else plank.x
	var pl: float = (plank.d if along_z else plank.w) * 0.5
	var sc: float = step.z if along_z else step.x
	var sl: float = (step.d if along_z else step.w) * 0.5
	return absf((sc - sl) - (pc - pl)) < 0.01 or absf((sc + sl) - (pc + pl)) < 0.01


#Temples and landmarks: every id builds with parts, and W x D times TEXEL_K is the baked fort_layout footprint (the
#exact landmark kits already hold the 2x scale).
static func _temple_kits(res: Dictionary, meshes: Dictionary) -> void:
	var fl: Variant = JSON.parse_string(FileAccess.get_file_as_string(MapData.BAKED_DIR + "fort_layout.json"))
	var foot: Dictionary = {}
	for e: Variant in (fl as Dictionary).get("elements", []) if fl is Dictionary else []:
		foot[String((e as Dictionary).get("kit", ""))] = e
	var bad: Array[String] = []
	for id: String in PixelKitTemples.IDS:
		var m: PixelModel = build(id, 0)
		if m == null or m.parts.is_empty() or not meshes.has(id):
			bad.append("%s no model or parts" % id)
			continue
		if not foot.has(id):
			bad.append("%s not in fort_layout" % id)
			continue
		var w: float = float(foot[id]["w"])
		var d: float = float(foot[id]["d"])
		if absf(m.W * MapConst.TEXEL_K - w) > FRAME_UNIT or absf(m.D * MapConst.TEXEL_K - d) > FRAME_UNIT:
			bad.append("%s %s x %s px, fort_layout %s x %s" % [id, str(m.W * MapConst.TEXEL_K), str(m.D * MapConst.TEXEL_K), w, d])
	_flag(res, "temple and landmark kits build and match the fort_layout footprint", bad, PixelKitTemples.IDS.size())
