class_name MapDayNightCases extends RefCounted
#Fire list, light map, nation glow, sprite shader, crater and map view cases for MapDayNightTests.
#Reads Baked/, Art/Map/Source and shader text only, never writes.

const B: String = MapData.BAKED_DIR
const SH: String = "res://Scripts/Map/Shaders/"
const GLOW_ROWS: Dictionary = {1: "#ff8c2e", 2: "#ffd95a", 4: "#ff8c2e", 5: "#ffd95a", 6: "#ffd95a", 7: "#fff6e6",
	8: "#ffd95a", 9: "#ffd95a", 10: "#ffd95a", 11: "#ff8c2e"}
const NEAR_PX: float = 10.0


static func run_all(res: Dictionary, host: Node) -> void:
	var doc: Dictionary = _fire_list(res)
	var rows: Array = doc["rows"] if doc.get("rows") is Array else []
	_fire_list_counts(res, rows, doc)
	_no_fire_bridges(res)
	_light_map_lit(res, rows)
	_nation_glow_texture(res)
	_sprite_shader_uniforms(res)
	_fire_anim_rect(res)
	await _view_clocks(res, host)
	_crater_mirror(res)
	_excluded_fires_dark(res, rows, doc)
	await MapGlowCases.run_all(res, host)
	MapTowerFireCases.run_all(res, host)
	MapTorchPoolCases.run_all(res)


static func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func _fire_list(res: Dictionary) -> Dictionary:
	var doc: Variant = MapTestFixtures.json(B + "fire_list.json") if MapTestFixtures.require_baked(res, "fire_list") else null
	return doc if doc is Dictionary else {}


static func _count(rows: Array, kind: String, out: Variant = null) -> int:
	var n: int = 0
	for r: Dictionary in rows:
		if String(r.get("kind", "")) == kind and (out == null or bool(r.get("out", false)) == bool(out)):
			n += 1
	return n


static func _fire_list_counts(res: Dictionary, rows: Array, doc: Dictionary) -> void:
	var have: bool = MapTestFixtures.require_baked(res, "fire_placements")
	TestFixtures.check(res, "fire_list has rows", not rows.is_empty(), "fire_list rows empty or unreadable")
	if not have or rows.is_empty():
		return
	var torch: int = _count(rows, "TORCH")
	var brazier: int = _count(rows, "BRAZIER")
	TestFixtures.check(res, "list holds 210 torches and 36 braziers", torch == 210 and brazier == 36,
		"%d and %d" % [torch, brazier])
	var count: int = int(doc.get("count", -1))
	var excluded: int = int(doc.get("excluded", -1))
	TestFixtures.check(res, "count plus excluded is 246", count + excluded == 246,
		"count %d excluded %d" % [count, excluded])
	print("NOTE fire_list excluded %d (ruin fires)" % excluded)
	var ps: MapPlacementSet = ResourceLoader.load(B + "fire_placements.res") as MapPlacementSet
	TestFixtures.check(res, "fire_placements loads", ps != null, "not a MapPlacementSet")
	if ps == null:
		return
	TestFixtures.check(res, "placements equal list count", ps.count() == count, "set %d list %d" % [ps.count(), count])
	var by: Dictionary = {}
	for i: int in ps.count():
		by[ps.model_of(i)] = int(by.get(ps.model_of(i), 0)) + 1
	var have_t: int = int(by.get("fire_torch", 0))
	var have_b: int = int(by.get("fire_brazier", 0))
	var want_t: int = _count(rows, "TORCH", false)
	var want_b: int = _count(rows, "BRAZIER", false)
	TestFixtures.check(res, "per model counts match rows left in", have_t == want_t and have_b == want_b,
		"torch %d/%d brazier %d/%d" % [have_t, want_t, have_b, want_b])
	var bridges: Variant = MapTestFixtures.json(B + "fire_sources_bridges.json")
	var walls: Variant = MapTestFixtures.json(B + "fire_sources_walls.json")
	TestFixtures.check(res, "bridge sources hold 210 rows", bridges is Array and (bridges as Array).size() == 210)
	TestFixtures.check(res, "wall sources hold 36 rows", walls is Array and (walls as Array).size() == 36)


static func _no_fire_bridges(res: Dictionary) -> void:
	var cy: Dictionary = {"nations": [{"id": 3, "name": "Corrupted Lands of Cyfrolaef"}]}
	TestFixtures.check(res, "bad_nation finds Cyfrolaef", BakeBridges.bad_nation(cy) == 3)
	TestFixtures.check(res, "bad_nation empty list is 0", BakeBridges.bad_nation({"nations": []}) == 0)
	if not (MapTestFixtures.require_baked(res, "bridge_list") and MapTestFixtures.require_baked(res, "fire_sources_bridges")):
		return
	var list: Variant = MapTestFixtures.json(B + "bridge_list.json")
	var src: Variant = MapTestFixtures.json(B + "fire_sources_bridges.json")
	var dark: Dictionary = {}
	if list is Dictionary and (list as Dictionary).get("bridges") is Array:
		for b: Dictionary in (list as Dictionary)["bridges"]:
			if bool(b.get("no_fire", false)):
				dark[String(b.get("id", ""))] = true
	var leaks: int = 0
	for r: Dictionary in (src if src is Array else []):
		leaks += 1 if dark.has(String(r.get("bridge_id", ""))) else 0
	TestFixtures.check(res, "no_fire bridges have no fire rows", leaks == 0,
		"%d rows on %d no_fire bridges" % [leaks, dark.size()])


static func _byte(data: PackedByteArray, w: int, h: int, x: float, z: float) -> int:
	return data[(clampi(int(z) >> 1, 0, h - 1) * w + clampi(int(x) >> 1, 0, w - 1)) * 2]


static func _light() -> Image:
	return ResourceLoader.load(B + "light_map.res") as Image if FileAccess.file_exists(B + "light_map.res") else null


static func _light_map_lit(res: Dictionary, rows: Array) -> void:
	if not MapTestFixtures.require_baked(res, "light_map"):
		return
	var img: Image = _light()
	TestFixtures.check(res, "light_map loads as Image", img != null)
	if img == null:
		return
	var w: int = img.get_width()
	var h: int = img.get_height()
	var size_ok: bool = w == BakeLightMap.W and h == BakeLightMap.H and img.get_format() == Image.FORMAT_RG8
	TestFixtures.check(res, "light_map size and format", size_ok, "%dx%d format %d" % [w, h, img.get_format()])
	var data: PackedByteArray = img.get_data()
	var top: int = 0
	for i: int in range(0, data.size(), 2):
		top = maxi(top, data[i])
	TestFixtures.check(res, "light_map has lit blocks", top > 0, "max byte %d" % top)
	TestFixtures.check(res, "corner block is dark", data.size() > 0 and data[0] == 0)
	var seen: int = 0
	var dark: int = 0
	for r: Dictionary in rows:
		if bool(r.get("out", false)) or seen >= 5:
			continue
		seen += 1
		dark += 1 if _byte(data, w, h, float(r["x"]), float(r["z"])) == 0 else 0
	TestFixtures.check(res, "first five placed fires are lit", seen == 5 and dark == 0, "seen %d dark %d" % [seen, dark])


static func _close(a: Color, b: Color) -> bool:
	var t: float = 1.0 / 255.0 + 1e-4
	return absf(a.r - b.r) <= t and absf(a.g - b.g) <= t and absf(a.b - b.b) <= t and absf(a.a - b.a) <= t


static func _nation_glow_texture(res: Dictionary) -> void:
	var tex: ImageTexture = MapNations.glow_texture()
	var img: Image = tex.get_image()
	TestFixtures.check(res, "glow texture is 256x1", img.get_width() == 256 and img.get_height() == 1)
	TestFixtures.check(res, "texel 0 is glow yellow", _close(img.get_pixel(0, 0), MapNations.GLOW_YELLOW))
	var cy: int = 0
	for id: int in range(1, MapNations.COUNT + 1):
		cy = id if MapNations.name_of(id).contains("Cyfrolaef") else cy
	TestFixtures.check(res, "Cyfrolaef id found with no glow", cy > 0 and img.get_pixel(cy, 0).a == 0.0, "id %d" % cy)
	var bad: PackedStringArray = PackedStringArray()
	for id: int in GLOW_ROWS:
		if not _close(img.get_pixel(id, 0), Color(String(GLOW_ROWS[id]))):
			bad.append("%d=%s" % [id, img.get_pixel(id, 0).to_html(false)])
	TestFixtures.check(res, "nation glow rows match the table", bad.is_empty(), ", ".join(bad))
	MapNations.bind_all()
	TestFixtures.check(res, "bind_all keeps the cached glow texture", tex != null and MapNations.glow_texture() == tex)


static func _sprite_shader_uniforms(res: Dictionary) -> void:
	var sprite: String = _text(SH + "map_sprite.gdshader")
	TestFixtures.check(res, "map_sprite loads as Shader", load(SH + "map_sprite.gdshader") is Shader)
	TestFixtures.check(res, "sprite shader reads night and anim frame",
		sprite.contains("map_night") and sprite.contains("map_anim_frame"))
	TestFixtures.check(res, "sprite shader has no TIME", not sprite.contains("TIME"))


static func _fire_anim_rect(res: Dictionary) -> void:
	var atlas: PixelAtlas = PixelAtlas.load_default()
	TestFixtures.check(res, "default atlas loads", atlas != null)
	if atlas != null:
		var want: Rect2i = Rect2i(31, 0, MapConst.FIRE_W * MapConst.FIRE_FRAMES, MapConst.FIRE_H)
		TestFixtures.check(res, "fire_anim rect", atlas.rect_of(&"fire_anim") == want,
			"got %s want %s" % [atlas.rect_of(&"fire_anim"), want])
	TestFixtures.check(res, "sprite shader pins the fire origin",
		_text(SH + "map_sprite.gdshader").contains("ivec2(31, 0)"))


static func _view_clocks(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	CampaignClock.minutes = TrynnCalendar.START_MINUTE
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var days: Array[MapDayNight] = []
	var clocks: Array[MapAnimClock] = []
	for n: Node in view.get_children():
		if n is MapDayNight:
			days.append(n as MapDayNight)
		elif n is MapAnimClock:
			clocks.append(n as MapAnimClock)
	TestFixtures.check(res, "view holds one day-night and one anim clock", days.size() == 1 and clocks.size() == 1,
		"day-night %d anim %d" % [days.size(), clocks.size()])
	if days.size() == 1:
		TestFixtures.check(res, "daylight start writes night 0", days[0].last_written() == 0.0,
			"written %.4f" % days[0].last_written())
	if clocks.size() == 1:
		TestFixtures.check(res, "fire clock idle in daylight", not MapTestFixtures.anim_busy(view))
	view.queue_free()
	await host.get_tree().process_frame


static func _crater_mirror(res: Dictionary) -> void:
	var doc: Variant = MapTestFixtures.json("res://Art/Map/Source/map-region.json")
	var found: Vector2 = Vector2(-1.0, -1.0)
	for r: Variant in ((doc as Dictionary).get("regions", []) if doc is Dictionary else []):
		if r is Dictionary and int((r as Dictionary).get("id", -1)) == 69:
			found = Vector2(float((r as Dictionary).get("label_x", -1.0)), float((r as Dictionary).get("label_y", -1.0)))
	TestFixtures.check(res, "BakeFires.CRATER matches region 69 label", BakeFires.CRATER == found, "label %s" % found)
	var inc: String = _text(SH + "map_common.gdshaderinc")
	var mirrored: bool = inc.contains("vec2(1175.0, 1625.0)") and inc.contains("MAP_GLOW_CRATER_PX = %.1f" % MapConst.GLOW_CRATER_PX)
	TestFixtures.check(res, "shader include mirrors the crater", mirrored)


static func _excluded_fires_dark(res: Dictionary, rows: Array, doc: Dictionary) -> void:
	var img: Image = _light()
	if img == null or rows.is_empty():
		TestFixtures.check(res, "light_map and fire_list readable", false, "light_map or fire_list missing")
		return
	var data: PackedByteArray = img.get_data()
	var lit: Array[Vector2] = []
	for r: Dictionary in rows:
		if not bool(r.get("out", false)):
			lit.append(Vector2(float(r["x"]), float(r["z"])))
	var outs: int = 0
	var checked: int = 0
	var glowing: int = 0
	for r: Dictionary in rows:
		if not bool(r.get("out", false)):
			continue
		outs += 1
		var p: Vector2 = Vector2(float(r["x"]), float(r["z"]))
		var shared: bool = false
		for q: Vector2 in lit:
			shared = shared or p.distance_to(q) <= NEAR_PX
		if not shared:
			checked += 1
			glowing += 1 if _byte(data, img.get_width(), img.get_height(), p.x, p.y) != 0 else 0
	var excluded: int = int(doc.get("excluded", -1))
	TestFixtures.check(res, "out count equals excluded", outs == excluded, "out %d excluded %d" % [outs, excluded])
	TestFixtures.check(res, "excluded fires leave their blocks dark", glowing == 0, "%d of %d lit" % [glowing, checked])
