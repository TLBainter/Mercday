class_name MapGroundTests extends RefCounted

#Ground cases: lean kits, ice box, ice stacks, kit table, instancer, both merge paths, caps, wiring text and the real bake.
#Run: godot --headless --path . -- --map-ground-tests. Step cases write kits/ and props/ under the bake test scratch dir.

const GROUND_INDEX: String = "props/ground/index"
const FL: Array = [[0.96, 0.95, 0.9], [0.98, 0.86, 0.3], [0.95, 0.55, 0.65], [0.7, 0.5, 0.9], [0.9, 0.35, 0.3]]
const W0: Color = Color(0.97, 0.99, 1.0)
const W1: Color = Color(0.88, 0.94, 0.98)
const C8: float = 1.0 / 255.0
const TOL: float = 1e-4

static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var d2: Dictionary = MapBakeContext.new().get_value(BakeScatterRules.SCATTER_KEY)
	var grass: ArrayMesh = GroundCoverMeshes.mesh("grass", 0, d2["GV"]["grass"][0])
	_case_kit(res, grass, d2); _case_ice(res); _case_table(res, grass); _case_instancer(res, grass)
	_case_variants(res, grass)
	var root: String = ProjectSettings.globalize_path(MapBakeTests.SCRATCH_DIR)
	_wipe(root.path_join("kits")); _wipe(root.path_join("props"))
	DirAccess.make_dir_recursive_absolute(root.path_join("kits"))
	_case_ground_step(res, grass); _case_foliage_step(res)
	_wipe(root.path_join("kits")); _wipe(root.path_join("props")); DirAccess.remove_absolute(root)
	_case_caps(res); _case_text(res); _case_baked(res)
	return TestFixtures.summarize(res, "MAP GROUND")
static func _close(a: Array, b: Array, tol: float) -> bool:
	var ok: bool = a.size() == b.size()
	for i: int in mini(a.size(), b.size()): ok = ok and absf(float(a[i]) - float(b[i])) <= tol
	return ok
static func _load(path: String) -> Resource:
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(path) else null
static func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir): return
	for d: String in DirAccess.get_directories_at(dir): _wipe(dir.path_join(d))
	for f: String in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
#The G4 fixture, unsorted: two mirrored grass clumps and one ty 0 ice stack, all in chunk 0.
static func _fixture() -> MapPlacementSet:
	var ps: MapPlacementSet = MapPlacementSet.new(); var c: Color = Color(0.5, 0.6, 0.7)
	ps.add(&"g/grass/0/0", Vector3(10, 1, 20), 0.0, 1.0, Vector4i.ZERO, -1, c)
	ps.add(&"g/grass/0/1", Vector3(12, 1, 20), 0.0, 1.0, Vector4i.ZERO, -1, c)
	ps.add(&"ice/0", Vector3(30, 2, 40), 0.0, 1.0, Vector4i.ZERO, -1, W0)
	return ps
static func _nation() -> Image:
	var img: Image = Image.create_empty(MapConst.BLOCKS_X, MapConst.BLOCKS_Y, false, Image.FORMAT_R8)
	img.fill(Color8(7, 0, 0)); return img
static func _ctx(foliage: MapPlacementSet, ground: MapPlacementSet) -> MapBakeContext:
	var ctx: MapBakeContext = MapBakeTests.FileCtx.new(); ctx.put_value("place_foliage", foliage)
	ctx.put_value("place_ground", ground); ctx.put_value("block_nation", _nation()); return ctx
static func _case_kit(res: Dictionary, grass: ArrayMesh, d2: Dictionary) -> void:
	var a: Array = grass.surface_get_arrays(0); var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var alpha0: bool = not cols.is_empty(); var head: bool = false
	for c: Color in cols: alpha0 = alpha0 and c.a == 0.0
	var fl: Array = FL[floori(MapRng.hh(200, 90) * 5.0)]; var want: Array = [fl[0] * 0.5, fl[1] * 0.5, fl[2] * 0.5]
	var flowers: ArrayMesh = GroundCoverMeshes.mesh("flowers", 0, d2["GV"]["flowers"][0])
	for c: Color in flowers.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
		head = head or (absf(c.a - 0.5) <= C8 and _close([c.r, c.g, c.b], want, C8))
	MapTestFixtures.rows(res, [["grass kit: one surface", grass.get_surface_count(), 1],
		["grass kit: no UV", a[Mesh.ARRAY_TEX_UV] == null, true],
		["grass kit: no CUSTOM0", a[Mesh.ARRAY_CUSTOM0] == null, true],
		["grass kit: colour per vertex", cols.size(), (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()],
		["grass kit: alpha 0", alpha0, true], ["grass kit: flower head FL * 0.5", head, true]])
static func _case_ice(res: Dictionary) -> void:
	var a: Array = GroundCoverMeshes.ice_box().surface_get_arrays(0); var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]; var lo: Vector3 = Vector3.INF; var hi: Vector3 = -Vector3.INF
	var counts: Array = [0, 0]; var shades: Array = []; var want: Array = []
	for v: Vector3 in vs:
		lo = lo.min(v); hi = hi.max(v)
		counts[0] += 1 if absf(v.z + 0.5) < TOL else 0; counts[1] += 1 if absf(v.y) < TOL else 0
	for q: int in mini(4, cols.size() >> 2): shades.append_array([cols[q * 4].r, cols[q * 4].g, cols[q * 4].b])
	for s: float in [0.5, 0.4, 0.35, 0.43]: want.append_array([s, s, s])
	MapTestFixtures.rows(res, [["ice box: vertices", vs.size(), 16],
		["ice box: indices", (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 24],
		["ice box: min", lo.is_equal_approx(Vector3(-0.5, 0, -0.5)), true], ["ice box: max", hi.is_equal_approx(Vector3(0.5, 1, 0.5)),
		true], ["ice box: z -0.5 and y 0 counts", counts, [6, 6]], ["ice box: quad shades", _close(shades, want, C8), true]])
	var b0: Array[PackedFloat32Array] = IceStacks.boxes(0, 100, 200, 5.0)
	var b5: Array[PackedFloat32Array] = IceStacks.boxes(5, 100, 200, 5.0)
	var box0: Array = [100.0, 200.0, 5.0 + MapRng.hh(131, 217) * 4.0, 3.0 + MapRng.hh(162, 234) * 3.0, 5.0, 0.9, 1.0]
	var tower: bool = b5.size() == 4; var n4: int = IceStacks.boxes(4, 100, 200, 5.0).size()
	for k: int in maxi(0, b5.size() - 1):
		tower = tower and b5[k + 1][4] > b5[k][4] and absf(b5[k + 1][2] - b5[k][2] * 0.68) <= TOL
	MapTestFixtures.rows(res, [["ice stacks: ty 0 box", b0.size() == 1 and _close(Array(b0[0]), box0, TOL), true],
		["ice stacks: ty 5 tower", tower, true],
		["ice stacks: ty 2 count", IceStacks.boxes(2, 100, 200, 5.0).size(), 5 + floori(MapRng.hh(131, 217) * 3.0)],
		["ice stacks: ty 1 count", IceStacks.boxes(1, 100, 200, 5.0).size(), 2],
		["ice stacks: ty 3 count", IceStacks.boxes(3, 100, 200, 5.0).size(), 2],
		["ice stacks: ty 4 count 4..6", n4 >= 4 and n4 <= 6, true],
		["ice stacks: ty 6 count", IceStacks.boxes(6, 100, 200, 5.0).size(), 5]])
static func _case_instancer(res: Dictionary, grass: ArrayMesh) -> void:
	var ps: MapPlacementSet = _fixture(); ps.sort_by_chunk(); var before: PackedFloat32Array = ps.xform.duplicate()
	var kits: Dictionary = {"g/grass/0": grass, "g/grass": GroundKitTable.template([grass]),
		"ice": GroundCoverMeshes.ice_box()}
	var ch: MapInstanceChunk = GroundInstancer.build(ps, Vector2i.ZERO, kits, _nation())
	if ch == null or ch.parts.size() != 2:
		TestFixtures.check(res, "instancer: instancer chunk", false, "build returned null or not two parts"); return
	var g: PackedFloat32Array = ch.parts[0].buffer; var ice: PackedFloat32Array = ch.parts[1].buffer
	var sizes: Array = [g.size(), ice.size()]; g.resize(32); ice.resize(16)
	var o1: Vector3 = MapSpace.img_to_world(Vector2(10, 20), 1.0); var o2: Vector3 = MapSpace.img_to_world(Vector2(12, 20), 1.0)
	var box: AABB = ch.aabb.grow(0.001); var gv: int = grass.surface_get_array_len(0)
	var ice_want: Array = [5.0 + MapRng.hh(61, 57) * 4.0, 0.9, 3.0 + MapRng.hh(92, 74) * 3.0, W1.r, W1.g, W1.b, 2.0]
	MapTestFixtures.rows(res, [["instancer: models", Array(ch.models), ["g/grass", "ice"]],
		["instancer: instance_counts", MapTestFixtures.ints(ch.instance_counts),
		[2, 1]], ["instancer: buffer sizes", sizes, [32, 16]],
		["instancer: row x", _close(Array(g.slice(0, 4)), [1.0, 0.0, 0.0, o1.x], TOL), true], ["instancer: mirror", g[16], -1.0],
		["instancer: custom", _close(Array(g.slice(12, 16)), [0.5, 0.6, 0.7, 7.0 + 256.0], C8), true],
		["instancer: template mesh", ch.parts[0].mesh == kits["g/grass"] and ch.parts[1].mesh == kits["ice"], true],
		["instancer: ice", _close([ice[0], ice[5], ice[10], ice[12], ice[13], ice[14], ice[7]], ice_want, TOL), true],
		["instancer: part_verts", MapTestFixtures.ints(ch.part_verts), [2 * gv, 16]],
		["instancer: aabb", box.has_point(o1) and box.has_point(o2), true],
		["instancer: set unchanged", ps.xform == before, true]])
#Two variants of one kind share one part, v0 instances first, each tagged with its own table slot.
static func _case_variants(res: Dictionary, grass: ArrayMesh) -> void:
	var ps: MapPlacementSet = MapPlacementSet.new(); var c: Color = Color(0.5, 0.6, 0.7)
	ps.add(&"g/grass/1/0", Vector3(14, 1, 20), 0.0, 1.0, Vector4i.ZERO, -1, c)
	ps.add(&"g/grass/0/0", Vector3(10, 1, 20), 0.0, 1.0, Vector4i.ZERO, -1, c)
	ps.add(&"g/snow/0/0", Vector3(16, 1, 20), 0.0, 1.0, Vector4i.ZERO, -1, c); ps.sort_by_chunk()
	var kits: Dictionary = {"g/grass/0": grass, "g/grass/1": grass, "g/snow/0": grass,
		"g/grass": GroundKitTable.template([grass]), "g/snow": GroundKitTable.template([grass])}
	var ch: MapInstanceChunk = GroundInstancer.build(ps, Vector2i.ZERO, kits, _nation())
	if ch == null or ch.parts.size() != 2:
		TestFixtures.check(res, "variants: chunk", false, "build returned null or not two parts"); return
	var g: PackedFloat32Array = ch.parts[0].buffer; var o0: Vector3 = MapSpace.img_to_world(Vector2(10, 20), 1.0)
	var o1: Vector3 = MapSpace.img_to_world(Vector2(14, 20), 1.0); var gv: int = grass.surface_get_array_len(0)
	var box: AABB = ch.parts[0].custom_aabb.grow(0.001)
	var bare: Dictionary = {"g/grass/0": grass, "g/grass/1": grass, "g/snow/0": grass}
	MapTestFixtures.rows(res, [["variants: models", Array(ch.models), ["g/grass", "g/snow"]],
		["variants: counts", MapTestFixtures.ints(ch.instance_counts), [2, 1]],
		["variants: v0 first", _close([g[3], g[19]], [o0.x, o1.x], TOL), true],
		["variants: slots", [g[15], g[31], ch.parts[1].buffer[15]], [7.0 + 256.0, 7.0 + 512.0, 7.0 + 256.0 * 61.0]],
		["variants: part_verts", MapTestFixtures.ints(ch.part_verts), [2 * gv, gv]],
		["variants: box holds both", box.has_point(o0) and box.has_point(o1), true],
		["variants: no template", GroundInstancer.build(ps, Vector2i.ZERO, bare, _nation()), null]])
#Template quads, the table rows and the null template for a kit outside the clump index order.
static func _case_table(res: Dictionary, grass: ArrayMesh) -> void:
	var a: Array = grass.surface_get_arrays(0); var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]; var tm: ArrayMesh = GroundKitTable.template([grass])
	var ta: Array = tm.surface_get_arrays(0) if tm != null else []
	var bad: ArrayMesh = ArrayMesh.new(); var ba: Array = []; ba.resize(Mesh.ARRAY_MAX)
	ba[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.ONE])
	ba[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3]); bad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ba)
	var img: Image = GroundKitTable.table({"g/grass/0": grass, "g/snow/11": grass}).get_image()
	var row: int = GroundKitTable.slot("snow", 11) - 1; var last: int = vs.size() - 1
	var p: Color = img.get_pixel(2 * last, row); var q: Color = img.get_pixel(2 * last + 1, row)
	MapTestFixtures.rows(res, [["table: slots", [GroundKitTable.slot("grass", 0), GroundKitTable.slot("snow", 11)], [1, 72]],
		["table: template verts", (ta[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() if tm != null else -1, vs.size()],
		["table: template indices", ta[Mesh.ARRAY_INDEX] == a[Mesh.ARRAY_INDEX] if tm != null else false, true],
		["table: kit index order", a[Mesh.ARRAY_INDEX] == GroundKitTable.quads(vs.size() / 4), true],
		["table: bad kit", GroundKitTable.template([bad]), null], ["table: size", img.get_size(), Vector2i(2 * vs.size(), 72)],
		["table: format", img.get_format(), Image.FORMAT_RGBAF],
		["table: position", Vector3(p.r, p.g, p.b) == vs[last], true], ["table: colour", q == cols[last], true],
		["table: empty row zero", img.get_pixel(0, 1), Color(0, 0, 0, 0)]])
static func _case_ground_step(res: Dictionary, grass: ArrayMesh) -> void:
	var dir: String = MapBakeTests.SCRATCH_DIR
	var errs: int = ResourceSaver.save(grass, dir + "kits/g_0.res")
	errs += ResourceSaver.save(GroundCoverMeshes.ice_box(), dir + "kits/ice_box.res")
	var ok: bool = BakeChunkMerge.new().run(_ctx(MapPlacementSet.new(), _fixture()))
	var idx: MapChunkIndex = _load(dir + "props/ground/index.tres") as MapChunkIndex
	MapTestFixtures.rows(res, [["ground step: kits saved", errs, OK], ["ground step: run", ok, true],
		["ground step: index", idx != null and idx.paths.size() == 1, true]])
	if idx == null or idx.paths.size() != 1: return
	var gv: int = grass.surface_get_array_len(0); var ch: MapInstanceChunk = _load(idx.paths[0]) as MapInstanceChunk
	var p0: MultiMesh = ch.parts[0] if ch != null and ch.parts.size() > 0 else null
	MapTestFixtures.rows(res, [["ground step: coords", Array(idx.coords), [Vector2(0, 0)]],
		["ground step: surfaces_of", MapTestFixtures.ints(idx.surfaces_of(0)), [2 * gv, 16]],
		["ground step: vert_counts", idx.vert_counts[0], 2 * gv + 16],
		["ground step: aabb lift", idx.aabbs[0].size.y >= MapConst.LIFT, true],
		["ground step: chunk parts", ch.parts.size() if ch != null else -1, 2],
		["ground step: part 0 instances", p0.instance_count if p0 != null else -1, 2],
		["ground step: template referenced", p0 != null and p0.mesh != null and p0.mesh.resource_path.ends_with(
			"props/ground/kind_grass.res"), true],
		["ground step: table saved", _load(dir + "props/ground/kit_table.res") is ImageTexture, true],
		["ground step: tag", p0.buffer[15] if p0 != null else -1.0, 7.0 + 256.0],
		["ground step: part 0 buffer", p0.buffer.size() if p0 != null else -1, 32]])
static func _case_foliage_step(res: Dictionary) -> void:
	var dir: String = MapBakeTests.SCRATCH_DIR; var fol: MapPlacementSet = MapPlacementSet.new()
	for i: int in 3: fol.add(&"k16", Vector3(10 + 40 * i, 1, 10 + 20 * i), 0.0, 1.0, Vector4i.ZERO)
	var err: int = ResourceSaver.save(MapTestFixtures.quads(4), dir + "kits/k16.res")
	var ok: bool = BakeChunkMerge.new().run(_ctx(fol, MapPlacementSet.new()))
	var idx: MapChunkIndex = _load(dir + "props/foliage/index.tres") as MapChunkIndex
	var plan: Array = MapTestFixtures.ints(BakeChunkMerge.plan_surfaces(PackedInt32Array([16, 16, 16]),
		MapConst.PROPS_CHUNK_VERTS)["counts"])
	var has: bool = idx != null and not idx.coords.is_empty()
	var sv: Array = MapTestFixtures.ints(idx.surface_verts[0]) if has and not idx.surface_verts.is_empty() else []
	MapTestFixtures.rows(res, [["foliage step: kit saved", err, OK], ["foliage step: run", ok, true],
		["foliage step: plan", plan, [48]],
		["foliage step: surface_verts", sv, plan],
		["foliage step: surfaces_of", MapTestFixtures.ints(idx.surfaces_of(0)) if has else [], plan]])
static func _case_caps(res: Dictionary) -> void:
	var bc: BakeBudgetCheck = BakeBudgetCheck.new(); var cap: int = BakeBudgetCheck.cap_for(&"ground")
	var over: PackedStringArray = bc.check_index(_index([10, 500001], [[10], [200000, 200001]]), cap)
	var under: PackedStringArray = bc.check_index(_index([10], [[10]]), cap)
	MapTestFixtures.rows(res, [["caps: cap_for ground", cap, MapConst.GROUND_CHUNK_VERTS],
		["caps: cap value", MapConst.GROUND_CHUNK_VERTS, 500000],
		["caps: one message", over.size(), 1], ["caps: no message", under.size(), 0],
		["caps: chunk message", over.size() == 1 and over[0].contains("chunk 1,0 has 500001"), true]])
static func _index(counts: Array, sv: Array) -> MapChunkIndex:
	var idx: MapChunkIndex = MapChunkIndex.new(); idx.layer = &"ground"
	for i: int in counts.size():
		idx.coords.append(Vector2(i, 0)); idx.vert_counts.append(int(counts[i]))
		idx.surface_verts.append(PackedInt32Array(sv[i]))
	return idx
static func _case_text(res: Dictionary) -> void:
	var sh: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_ground.gdshader")
	var ly: String = FileAccess.get_file_as_string("res://Scripts/Map/View/MapLayer.gd")
	var vw: String = FileAccess.get_file_as_string("res://Scripts/Map/View/MapView.gd")
	var mt: String = FileAccess.get_file_as_string("res://Resources/Map/Materials/map_ground.tres")
	MapTestFixtures.rows(res, [["wiring: shader INSTANCE_CUSTOM", sh.contains("INSTANCE_CUSTOM"), true],
		["wiring: shader keeps islet bit", sh.contains("float(raw)")
			and not sh.contains("int(INSTANCE_CUSTOM.a + 0.5) & NATION_MASK"), true],
		["wiring: shader no CUSTOM0", sh.contains("CUSTOM0"), false],
		["wiring: shader tilts each kit vertex to the planet up", sh.contains("planet_tilt(o, v_xz)"), true],
		["wiring: shader reads the kit table", sh.contains("texelFetch(kit_table, at, 0)") and sh.contains("VERTEX_ID * 2"), true],
		["wiring: material kit table", mt.contains("Baked/props/ground/kit_table.res"), true],
		["wiring: layer MapInstanceChunk", ly.contains("MapInstanceChunk"), true],
		["wiring: layer hint", ly.contains("load_threaded_request(path, \"\")"), true],
		["wiring: view find_children", vw.contains("find_children"), true],
		["wiring: view no _terrain", vw.contains("_terrain"), false]])
static func _case_baked(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, GROUND_INDEX): return
	var b: String = MapData.BAKED_DIR; var idx: MapChunkIndex = _load(b + GROUND_INDEX + ".tres") as MapChunkIndex
	if idx == null or idx.paths.is_empty():
		TestFixtures.check(res, "baked ground: index", false, "props/ground/index.tres is not a non-empty MapChunkIndex"); return
	var surf: bool = true; var even: bool = true; var total: int = idx.total_verts()
	for i: int in idx.vert_counts.size():
		var sum: int = 0
		for n: int in idx.surfaces_of(i): sum += n
		surf = surf and idx.surfaces_of(i).size() <= BakeGroundCover.GKI.size() + 1 and sum == idx.vert_counts[i]
	var ch: MapInstanceChunk = _load(idx.paths[idx.paths.size() >> 1]) as MapInstanceChunk
	var ground: Array = Array(DirAccess.get_files_at(b + "kits")).filter(
		func(f: String) -> bool: return f.begins_with("g_") and f.ends_with(".res"))
	for mid: int in range(0, 144, 2): even = even and ground.has("g_%d.res" % mid)
	var tables: bool = ResourceLoader.exists(b + "props/ground/kit_table.res")
	for kind: String in BakeGroundCover.GKI: tables = tables and ResourceLoader.exists(b + "props/ground/kind_%s.res" % kind)
	MapTestFixtures.rows(res, [["baked ground: coords > 100", idx.coords.size() > 100, true],
		["baked ground: total 10M..20M", total >= 10000000 and total <= 20000000, true], ["baked ground: surfaces", surf, true],
		["baked ground: chunk", ch != null and ch.parts.size() > 0 and ch.parts[0].mesh != null, true],
		["baked ground: table and templates", tables, true],
		["baked ground: ground kits", [ground.size(), even], [72, true]],
		["baked ground: ice kit", FileAccess.file_exists(b + "kits/ice_box.res"), true],
		["baked ground: Baked bytes", BakeBudgetCheck.dir_bytes(b) <= MapConst.BAKED_CAP_BYTES, true]])
