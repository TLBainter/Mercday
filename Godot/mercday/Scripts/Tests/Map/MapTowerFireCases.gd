class_name MapTowerFireCases extends RefCounted
#Tower fire cases for MapDayNightTests: flame cards, smoke base y, deck pools, crater walls.

const CRATER: Vector2 = Vector2(1175.0, 1625.0)

static func run_all(res: Dictionary, host: Node) -> void:
	var bit: int = int((load(MapTorchPoolCases.STEPS + "BakeWalls.gd") as GDScript).get("STRUCT_BIT"))
	_brazier_card(res)
	_card_lean(res)
	_bake_heights(res)
	_instance_colors(res, host)
	_window_heights(res, host)
	_fire_smoke_base(res, host)
	_fire_smoke_lean(res, host)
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

#GDScript copy of the map_sprite vertex at local height y over the card origin o (relief on, no lift): each vertex
#leans by its world height above CURVE_REF_Y; the instance colour does not move it.
static func _sprite_vertex(o: Vector3, y: float) -> Vector3:
	var xz: Vector2 = Vector2(o.x, o.z)
	return o + Vector3(0.0, y - MapCurve.drop(xz), 0.0) + MapCurve.lean(o.y + y, xz)

#GDScript copy of the map_prop vertex at world p.
static func _prop_vertex(p: Vector3) -> Vector3:
	return MapCurve.bend(p)

#A brazier base 40 above its prop ground 1000 east of the bend centre: the card base and top vertices land where map_prop
#puts vertices at the same world points, and the base moves by the lean of its world height past its dropped spot.
static func _card_lean(res: Dictionary) -> void:
	var was: Vector2 = MapCurve.center
	var was_k: float = MapCurve.k
	MapCurve.center = Vector2(MapConst.PLAY_W, MapConst.PLAY_H) * 0.5
	MapCurve.k = MapConst.CURVE_K
	var ground: float = MapSpace.level_to_y(MapConst.LEVEL_SHORE + 4)
	var o: Vector3 = Vector3(MapCurve.center.x + 1000.0, ground + 40.0, MapCurve.center.y)
	var xz: Vector2 = Vector2(o.x, o.z)
	var dropped: Vector3 = o - Vector3(0.0, MapCurve.drop(xz), 0.0)
	var off: Vector3 = _sprite_vertex(o, 0.0) - dropped
	var bowl: float = _sprite_vertex(o, 0.0).distance_to(_prop_vertex(o))
	var bh: float = FireCards.BRAZIER_H
	var top: float = _sprite_vertex(o, bh).distance_to(_prop_vertex(o + Vector3(0.0, bh, 0.0)))
	var ref: Vector3 = Vector3(o.x, MapConst.CURVE_REF_Y, o.z)
	var still: float = (_sprite_vertex(ref, 0.0) - (ref - Vector3(0.0, MapCurve.drop(xz), 0.0))).length()
	MapCurve.center = was
	MapCurve.k = was_k
	TestFixtures.check(res, "a brazier card base 40 above its prop ground 1000 out sits on the bowl vertex under it",
		bowl < 0.01 and off.distance_to(MapCurve.lean(o.y, xz)) < 0.01 and off.length() > 0.1,
		"bowl miss %.4f off %s" % [bowl, off])
	TestFixtures.check(res, "the brazier card top vertex lands where map_prop puts a vertex BRAZIER_H above the base",
		top < 0.01, "off by %.4f" % top)
	TestFixtures.check(res, "a card base at CURVE_REF_Y only drops", still < 0.001, "lean %.4f" % still)

#A torch O above deck D encodes O - TORCH_DROP; braziers encode against WallPath.ground: WATER_Y wet, level height dry.
#Tower k maps to sample towers[k], so the wet brazier names tower 1 and the dry one tower 0.
static func _bake_heights(res: Dictionary) -> void:
	var fires: GDScript = load(MapTorchPoolCases.STEPS + "BakeFires.gd") as GDScript
	var path: GDScript = load("res://addons/map_baker/structures/WallPath.gd") as GDScript
	var deck: float = 52.6
	var oy: float = 9.37
	var pts: PackedFloat32Array = PackedFloat32Array([100.0, 100.0, 140.0, 100.0])
	var lvl: PackedByteArray = PackedByteArray()
	lvl.resize(SettlementGrid.RW * SettlementGrid.RH)
	lvl[int(path.call("cell", 140.0, 100.0))] = 7
	var gy: PackedFloat32Array = path.call("ground", pts, lvl, PackedByteArray([1, 0]))
	var wet: float = float(path.get("WATER_Y"))
	var dry: float = MapSpace.level_height(7) * MapConst.HEIGHT_SCALE
	var src: Array = [[{"pos": [40.0, deck + oy, 42.0], "kind": "TORCH", "phase": 0.3, "bridge_id": "b"}],
		[{"pos": [100.0, wet + 33.25, 100.0], "kind": "BRAZIER", "phase": 0.1, "wall_id": "w", "tower": 1},
		{"pos": [140.0, dry + 41.6, 100.0], "kind": "BRAZIER", "phase": 0.6, "wall_id": "w", "tower": 0}]]
	var ids: Array = [{"b": {"id": "b", "cx": 40.0, "cz": 40.0, "yaw": 0.0, "nation_mid": 0, "index": 0, "deck_y": deck}},
		{"w": {"id": "w", "nation": 2, "gy": Array(gy), "towers": [1, 0]}}]
	var ctx: MapBakeContext = MapBakeContext.new()
	var step: Object = fires.new()
	var ps: MapPlacementSet = MapPlacementSet.new()
	var rows: Array = []
	var rects: Array[Rect2] = []
	var nat: Image = Image.create_empty(8, 8, false, Image.FORMAT_R8)
	for k: int in 2:
		step.call("_scan", ctx, src[k], "TORCH" if k == 0 else "BRAZIER", ids[k], nat, ps, rows, rects)
	var want: PackedFloat32Array = PackedFloat32Array([oy - float(fires.get("TORCH_DROP")), 33.25, 41.6])
	var got: PackedFloat32Array = PackedFloat32Array()
	var ok: bool = (not ctx.failed and ps.count() == 3 and rows.size() == 3 and is_equal_approx(gy[0], wet)
		and is_equal_approx(gy[1], dry))
	for i: int in (ps.count() if ok else 0):
		got.append(MapInstanceLayer.fire_height(ps, i))
		ok = ok and absf(got[i] - want[i]) <= 1.0 / 255.0 and absf(float(rows[i]["h"]) - want[i]) < 0.001
	var none: Dictionary = {"pos": [100.0, 90.0, 100.0], "kind": "BRAZIER", "wall_id": "w", "tower": 5}
	ok = ok and is_nan(float(fires.call("ground_y", false, ids[1]["w"], none)))
	TestFixtures.check(res, "BakeFires encodes the torch height over its deck and brazier heights over wet and dry ground",
		ok, "got %s want %s" % [got, want])

#set_static colours turn on instance colours; baked torches carry h in 0..40, braziers in 0..PROP_H_MAX, none 0, and
#fire_colors matches the fire_list h; a set without colours gives 0.
#The headless renderer reads instance colours back as 0, so there the values come from fire_height.
static func _instance_colors(res: Dictionary, host: Node) -> void:
	var read: bool = DisplayServer.get_name() != "headless"
	var layer: MapInstanceLayer = MapTestFixtures.node(host, MapInstanceLayer.new()) as MapInstanceLayer
	layer.setup(FireCards.meshes(), null)
	var xf: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(1.0, 50.0, 1.0)),
		Transform3D(Basis.IDENTITY, Vector3(5.0, 60.0, 5.0))]
	layer.set_static(&"fire_brazier", xf, PackedColorArray(), PackedColorArray([Color(4.5, 0, 0, 1), Color(30.25, 0, 0, 1)]))
	layer.set_static(&"fire_torch", xf)
	var mm: MultiMesh = _multimesh(layer, &"fire_brazier")
	var plain: MultiMesh = _multimesh(layer, &"fire_torch")
	var r1: float = mm.get_instance_color(1).r
	TestFixtures.check(res, "set_static with colours sets use_colors and the instance colour; without them colours stay off",
		mm.use_colors and (is_equal_approx(r1, 30.25) or not read) and not plain.use_colors, "r %.2f" % r1)
	var ps: MapPlacementSet = ResourceLoader.load(MapData.BAKED_DIR + MapInstanceLayer.FIRE_FILE) as MapPlacementSet
	var rows: Array = MapTorchPoolCases.rows()
	var top: Dictionary = {&"fire_torch": 40.0, &"fire_brazier": MapConst.PROP_H_MAX}
	var bad: Dictionary = {&"fire_torch": -1, &"fire_brazier": -1}
	var n: Dictionary = {&"fire_torch": 0, &"fire_brazier": 0}
	var off: int = 0
	var seen: int = 0
	if ps != null:
		layer.place_fires(ps)
		for key: StringName in top:
			var t: MultiMesh = _multimesh(layer, key)
			var cs: PackedColorArray = MapInstanceLayer.fire_colors(ps, key)
			var at: PackedVector3Array = PackedVector3Array()
			for i: int in ps.count():
				if ps.model_of(i) == String(key):
					at.append(ps.pos(i))
			bad[key] = 0 if t.use_colors and t.instance_count == cs.size() else 1
			n[key] = cs.size()
			for i: int in cs.size():
				var r: float = t.get_instance_color(i).r if read else cs[i].r
				bad[key] += 0 if r > 0.0 and r <= float(top[key]) and (not read or absf(r - cs[i].r) < 0.001) else 1
				var h: Variant = _row_h(rows, "TORCH" if key == &"fire_torch" else "BRAZIER", at[i])
				off += 0 if h is float and absf(cs[i].r - float(h)) <= 1.0 / 255.0 and cs[i].g == 0.0 else 1
				seen += 1
	TestFixtures.check(res, "baked torch cards carry a height in 0..40 and none at 0",
		bad[&"fire_torch"] == 0 and n[&"fire_torch"] > 0, "%d of %d out of range" % [bad[&"fire_torch"], n[&"fire_torch"]])
	TestFixtures.check(res, "baked brazier cards carry a height in 0..PROP_H_MAX and none at 0",
		bad[&"fire_brazier"] == 0 and n[&"fire_brazier"] > 0,
		"%d of %d out of range" % [bad[&"fire_brazier"], n[&"fire_brazier"]])
	TestFixtures.check(res, "fire_colors r is the fire_list h of every torch and brazier placement within 1/255, g 0",
		seen > 0 and off == 0, "%d of %d off" % [off, seen])
	var bare: MapPlacementSet = MapPlacementSet.new()
	bare.add(&"fire_torch", Vector3(300.0, 60.0, 300.0), 0.0, 1.0, Vector4i.ZERO)
	layer.place_fires(bare)
	var b: MultiMesh = _multimesh(layer, &"fire_torch")
	TestFixtures.check(res, "a placement set without colours gives h 0", b.instance_count == 1
		and MapInstanceLayer.fire_height(bare, 0) == 0.0 and b.get_instance_color(0).r == 0.0, "")
	MapTestFixtures.drop(layer)

#The "h" of the placed fire_list row of kind at base pos p; null when no row sits there.
static func _row_h(rows: Array, kind: String, p: Vector3) -> Variant:
	for r: Dictionary in rows:
		if String(r.get("kind", "")) != kind or bool(r.get("out", false)):
			continue
		if Vector3(float(r["x"]), float(r["y"]), float(r["z"])).distance_to(p) < 0.01:
			return r.get("h")
	return null

static func _multimesh(layer: MapInstanceLayer, model: StringName) -> MultiMesh:
	return (layer.get_node(NodePath(String(model))) as MultiMeshInstance3D).multimesh

static func _window_heights(res: Dictionary, host: Node) -> void:
	var layer: MapInstanceLayer = MapTestFixtures.node(host, MapInstanceLayer.new()) as MapInstanceLayer
	layer.setup(FireCards.meshes(), null)
	var xf: Array[Transform3D] = [Transform3D(Basis.IDENTITY, MapSpace.img_to_world(Vector2(300, 300), 50.0)),
		Transform3D(Basis.IDENTITY, MapSpace.img_to_world(Vector2(310, 300), 90.0))]
	layer.set_static(&"fire_brazier", xf, PackedColorArray(), PackedColorArray([Color(12.5, 0.0, 0.0, 1.0), Color.WHITE]))
	layer.set_window(Rect2(290, 290, 30, 20))
	var hy: PackedFloat32Array = layer.window_heights()
	var ok: bool = layer.window_points().size() == 2 and hy == PackedFloat32Array([50.0, 90.0])
	layer.set_window(Rect2(2000, 2000, 10, 10))
	TestFixtures.check(res, "window heights follow window points",
		ok and layer.window_points().is_empty() and layer.window_heights().is_empty(), str(hy))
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

#A flame base 108 above its prop ground 1000 out from the bend centre: the puff starts FIRE_UP over the base, so once
#bent it meets the flame card vertex FIRE_UP over the card base.
static func _fire_smoke_lean(res: Dictionary, host: Node) -> void:
	var was: Vector2 = MapCurve.center
	var was_k: float = MapCurve.k
	var img: Vector2 = Vector2(600.0, 600.0)
	var base: Vector3 = MapSpace.img_to_world(img, 120.0)
	var xz: Vector2 = Vector2(base.x, base.z)
	MapCurve.k = MapConst.CURVE_K
	MapCurve.center = xz - Vector2(1000.0, 0.0)
	var smoke: MapSmoke = MapTestFixtures.node(host, MapSmoke.new()) as MapSmoke
	smoke.setup(null, null, null)
	smoke.set_fires(PackedVector2Array([img]), true, PackedFloat32Array([120.0]))
	var puff: Vector3 = smoke._pos[posmod(smoke._head - 1, smoke._pos.size())]
	var w: Vector3 = MapSpace.img_to_world(Vector2(puff.x, puff.z), puff.y)
	var card: Vector3 = _sprite_vertex(base, MapSmoke.FIRE_UP)
	var miss: float = MapCurve.bend(w).distance_to(card)
	var at: float = w.distance_to(base + Vector3(0.0, MapSmoke.FIRE_UP, 0.0))
	var moved: float = card.distance_to(base + Vector3(0.0, MapSmoke.FIRE_UP, 0.0))
	MapCurve.center = was
	MapCurve.k = was_k
	TestFixtures.check(res, "a flame 108 above its prop ground 1000 out puffs where its bent card is FIRE_UP over the base",
		miss < 0.01 and at < 0.001 and moved > 1.0, "miss %.4f at %.4f bend moved %.3f" % [miss, at, moved])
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
