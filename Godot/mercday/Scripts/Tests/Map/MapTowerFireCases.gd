class_name MapTowerFireCases extends RefCounted
#Tower fire cases for MapDayNightTests: flame cards, smoke base y, deck pools, crater walls.

const CRATER: Vector2 = Vector2(1175.0, 1625.0)

static func run_all(res: Dictionary, host: Node) -> void:
	var bit: int = int((load(MapTorchPoolCases.STEPS + "BakeWalls.gd") as GDScript).get("STRUCT_BIT"))
	_brazier_card(res)
	_window_heights(res, host)
	_fire_smoke_base(res, host)
	var img: Image = MapTorchPoolCases.light_map(res)
	if img != null:
		_brazier_decks_and_crater(res, MapTorchPoolCases.rows(), img.get_data(), img.get_width(), bit)
	_crater_props_untagged(res, bit)
static func _brazier_card(res: Dictionary) -> void:
	var v: PackedVector3Array = FireCards.brazier().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flat: int = 0
	for b: int in range(0, v.size(), 4):
		flat += 0 if v[b].y == v[b + 1].y and v[b + 2].y == v[b + 3].y and v[b].y != v[b + 2].y else 1
	TestFixtures.check(res, "brazier card has no flat quad", v.size() == 12 and flat == 0, "%d verts" % v.size())

static func _window_heights(res: Dictionary, host: Node) -> void:
	var layer: MapInstanceLayer = MapTestFixtures.node(host, MapInstanceLayer.new()) as MapInstanceLayer
	layer.setup(FireCards.meshes(), null)
	var xf: Array[Transform3D] = [Transform3D(Basis.IDENTITY, MapSpace.img_to_world(Vector2(300, 300), 50.0)),
		Transform3D(Basis.IDENTITY, MapSpace.img_to_world(Vector2(310, 300), 90.0))]
	layer.set_static(&"fire_brazier", xf)
	layer.set_window(Rect2(290, 290, 30, 20))
	var hy: PackedFloat32Array = layer.window_heights()
	var ok: bool = layer.window_points().size() == 2 and hy == PackedFloat32Array([50.0, 90.0])
	layer.set_window(Rect2(2000, 2000, 10, 10))
	TestFixtures.check(res, "window heights follow window points", ok and layer.window_points().is_empty()
		and layer.window_heights().is_empty(), "%s" % hy)
	MapTestFixtures.drop(layer)

static func _fire_smoke_base(res: Dictionary, host: Node) -> void:
	var smoke: MapSmoke = MapTestFixtures.node(host, MapSmoke.new()) as MapSmoke
	smoke.setup(null, null, null)
	smoke.set_fires(PackedVector2Array([Vector2(300, 300)]), true, PackedFloat32Array([120.0]))
	var top: float = smoke._pos[posmod(smoke._head - 1, smoke._pos.size())].y
	smoke.set_fires(PackedVector2Array([Vector2(300, 300), Vector2(320, 300)]), true, PackedFloat32Array([120.0]))
	smoke._spawn_fire(1)
	var camp: float = smoke._pos[posmod(smoke._head - 1, smoke._pos.size())].y - MapSpace.height_to_y(MapConst.WATER_H)
	TestFixtures.check(res, "fire smoke starts at the flame", is_equal_approx(top, 120.0 + MapSmoke.FIRE_UP)
		and is_equal_approx(camp, MapSmoke.FIRE_UP), "flame %.2f camp over ground %.2f" % [top, camp])
	MapTestFixtures.drop(smoke)

static func _brazier_decks_and_crater(res: Dictionary, rows: Array, data: PackedByteArray, w: int, bit: int) -> void:
	var light: GDScript = load(MapTorchPoolCases.STEPS + "BakeLightMap.gd") as GDScript
	var fires: GDScript = load(MapTorchPoolCases.STEPS + "BakeFires.gd") as GDScript
	var n: Vector4i = Vector4i.ZERO
	var low: String = ""
	var first: Dictionary = {}
	for r: Dictionary in rows.filter(func(q: Dictionary) -> bool: return str(q.get("kind", "")) == "BRAZIER"):
		var at: Vector2 = Vector2(float(r.get("x", 0.0)), float(r.get("z", 0.0)))
		var tag: Array = r.get("tag", [])
		n += Vector4i(1, 0 if w > 0 and MapTorchPoolCases.block_ok(light, rows, data, w, int(at.x) >> 1, int(at.y) >> 1) else 1,
			0 if tag.size() == 4 and (int(tag[3]) & bit) != 0 else 1, 0)
		var dy: float = float(r.get("y", 0.0)) - float(light.get("BRAZIER_DECK_DROP")) - MapSpace.level_to_y(MapData.level_at_img(at))
		low += "" if float(light.call("pool_at", 1.0, dy)) == 0.0 else " %s@%d,%d dy %.1f" % [r.get("id"), at.x, at.y, dy]
		if fires.call("in_crater", at.x, at.y):
			first = r if first.is_empty() and str(r.get("id", "")) == "gw_buern" else first
			n.w += 0 if w > 0 and data[2 * ((int(at.y) >> 1) * w + (int(at.x) >> 1))] > 0 else 1
	TestFixtures.check(res, "brazier texels hold the deck y", n.x > 0 and n.y == 0, "%d of %d" % [n.y, n.x])
	TestFixtures.check(res, "no tower pool reaches the ground", low == "", low)
	TestFixtures.check(res, "every crater wall brazier lights its block; a gw_buern one is in the crater",
		not first.is_empty()
		and n.w == 0, "%d dark" % n.w)
	var tag: Vector4i = fires.call("brazier_tag", 2, 0.6)
	TestFixtures.check(res, "STRUCT_BIT on brazier_tag and every fire_list brazier row; crater mirrors BakeFires",
		(tag.w & bit) != 0
		and (tag.w & 3) == 2 and n.z == 0 and fires.get("CRATER") == CRATER, "%d untagged" % n.z)
	if first.is_empty():
		return
	var cell: String = "_%02d_%02d.res" % [int(first["x"]) >> 8, int(first["z"]) >> 8]
	var k: Vector2i = _bits(ResourceLoader.load(MapTorchPoolCases.B + "structures/walls/gw_buern" + cell) as ArrayMesh, false, bit)
	var m: Vector2i = _bits(ResourceLoader.load(MapTorchPoolCases.B + "props/structures/chunk" + cell) as ArrayMesh, false, bit)
	TestFixtures.check(res,
		"the crater gw_buern wall chunk and its merged structures chunk keep STRUCT_BIT on every wall vertex",
		k.x > 0 and k.y == 0 and m.x - m.y >= k.x, "%s: %d verts %d without, merged %d tagged" % [cell, k.x, k.y, m.x - m.y])

#Vector2i(vertices, vertices without bit); crater_only counts only vertices inside the crater radius.
static func _bits(mesh: ArrayMesh, crater_only: bool, bit: int) -> Vector2i:
	var n: Vector2i = Vector2i.ZERO
	for s: int in (mesh.get_surface_count() if mesh != null else 0):
		var a: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var t: Variant = a[Mesh.ARRAY_CUSTOM0]
		for i: int in (v.size() if t is PackedByteArray and (t as PackedByteArray).size() == v.size() * 4 else 0):
			if crater_only and MapSpace.world_to_img(v[i]).distance_to(CRATER) >= MapConst.GLOW_CRATER_PX: continue
			n.x += 1
			n.y += 1 if (int((t as PackedByteArray)[4 * i + 3]) & bit) == 0 else 0
	return n

static func _crater_props_untagged(res: Dictionary, bit: int) -> void:
	var n: Vector2i = Vector2i.ZERO
	for c: int in 27:
		var kind: String = ["foliage", "routes", "settlements"][floori(c / 9.0)]
		var path: String = MapTorchPoolCases.B + "props/%s/chunk_%02d_%02d.res" % [kind, 3 + c % 3, 5 + floori(c / 3.0) % 3]
		n += _bits(ResourceLoader.load(path) as ArrayMesh if ResourceLoader.exists(path) else null, true, bit)
	var common: String = FileAccess.get_file_as_string(MapTorchPoolCases.SH + "map_common.gdshaderinc")
	var prop: String = FileAccess.get_file_as_string(MapTorchPoolCases.SH + "map_prop.gdshader")
	TestFixtures.check(res, "crater foliage, route and settlement props stay untagged, so glow_blocked keeps them dark",
		n.x > 0
		and n.y == n.x and common.contains("(int(tag.w) & STRUCT_BIT) == 0") and prop.contains("!glow_blocked(v_img, v_tag)"),
		"%d of %d untagged" % [n.y, n.x])
