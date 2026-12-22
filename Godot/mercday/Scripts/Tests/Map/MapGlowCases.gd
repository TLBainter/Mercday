class_name MapGlowCases extends RefCounted
#Ruin fire, torch tag, light pool and lighting quality cases for MapDayNightTests.
#Reads Baked/, shader text and project.godot, never writes Baked/.

const B: String = MapData.BAKED_DIR
const SH: String = "res://Scripts/Map/Shaders/"
const DIALOG: String = "res://Scenes/GUI/Shared/SettingsDialog.tscn"
const TEST_CFG: String = "user://test_glow_settings.cfg"
#Bake steps load at run time; a compile-time BakeFires or BakeChunkMerge ref leaks at exit.
const STEPS: String = "res://addons/map_baker/steps/"


static func run_all(res: Dictionary, host: Node) -> void:
	var have: bool = MapTestFixtures.require_baked(res, "fire_list")
	have = MapTestFixtures.require_baked(res, "settlements") and have
	var doc: Variant = MapTestFixtures.json(B + "fire_list.json") if have else null
	var rows: Array = (doc as Dictionary).get("rows", []) if doc is Dictionary else []
	var fires: GDScript = load(STEPS + "BakeFires.gd") as GDScript
	var rects: Array[Rect2] = fires.call("ruin_rects", MapTestFixtures.json(B + "settlements.json") if have else null)
	_ruin_exclusion(res, doc, rows, rects, fires)
	_torch_nation_tags(res, rows)
	_light_map_ruins(res, rows, rects, fires)
	_light_shaders_and_uniform(res)
	_light_level_gates(res)
	await _light_setting_dialog(res, host)
	_uniform_reads_and_frame_writes(res)


static func _body(src: String, head: String) -> String:
	var i: int = src.find(head)
	var e: int = src.find("\n}\n", maxi(i, 0))
	return "" if i < 0 else src.substr(i, (src.length() if e < 0 else e) - i)


static func _ruin_exclusion(res: Dictionary, doc: Variant, rows: Array, rects: Array[Rect2], fires: GDScript) -> void:
	var unit: Array[Rect2] = fires.call("ruin_rects", {"settlements": [{"ruin": true, "rect": [10, 20, 30, 40]},
		{"ruin": false, "rect": [0, 0, 5, 5]}]})
	var unit_ok: bool = unit.size() == 1 and unit[0] == Rect2(10.0, 20.0, 20.0, 20.0)
	unit_ok = unit_ok and fires.call("in_ruin", 10.0, 20.0, unit) and fires.call("in_ruin", 30.0, 40.0, unit)
	unit_ok = unit_ok and not fires.call("in_ruin", 30.5, 40.0, unit) and not fires.call("in_ruin", 2.0, 2.0, unit)
	TestFixtures.check(res, "ruin_rects and in_ruin are inclusive", unit_ok, str(unit))
	TestFixtures.check(res, "one ruin rect, Capria", rects.size() == 1 and rects[0] == Rect2(3222.0, 1031.0, 122.0, 77.0),
		str(rects))
	if not (doc is Dictionary) or rows.is_empty():
		TestFixtures.check(res, "fire_list readable", false, "fire_list missing or empty")
		return
	var excluded: int = int((doc as Dictionary).get("excluded", -1))
	var n: Vector4i = Vector4i.ZERO
	for r: Dictionary in rows:
		var x: float = float(r.get("x", 0.0))
		var z: float = float(r.get("z", 0.0))
		var out: bool = bool(r.get("out", false))
		var crater: bool = fires.call("in_crater", x, z)
		n += Vector4i(int(out), int(out != fires.call("in_ruin", x, z, rects)), int(out and crater), int(not out and crater))
	TestFixtures.check(res, "excluded equals out rows equals ruin fires", excluded == n.x and n.y == 0,
		"excluded %d out %d mismatch %d" % [excluded, n.x, n.y])
	TestFixtures.check(res, "crater fires stay placed", n.z == 0 and n.w > 0, "out %d kept %d" % [n.z, n.w])


static func _torch_nation_tags(res: Dictionary, rows: Array) -> void:
	if not (MapTestFixtures.require_baked(res, "bridge_list") and MapTestFixtures.require_baked(res, "block_nation")):
		return
	var nat: Image = ResourceLoader.load(B + "block_nation.res") as Image
	var list: Variant = MapTestFixtures.json(B + "bridge_list.json")
	if nat == null or not (list is Dictionary) or not ((list as Dictionary).get("bridges") is Array):
		TestFixtures.check(res, "block_nation and bridge_list readable", false, "load failed")
		return
	var by: Dictionary = {}
	var merge: GDScript = load(STEPS + "BakeChunkMerge.gd") as GDScript
	for b: Dictionary in (list as Dictionary)["bridges"]:
		by[String(b.get("id", ""))] = b
	var torches: Array = rows.filter(func(t: Dictionary) -> bool: return String(t.get("kind", "")) == "TORCH")
	var bad: PackedStringArray = PackedStringArray()
	for r: Dictionary in torches:
		var b: Dictionary = by.get(String(r.get("id", "")), {})
		var tag: Array = r.get("tag", [])
		if not (b.has("cx") and b.has("cz")) or tag.size() != 4:
			bad.append(String(r.get("id", "")))
			continue
		var nb: int = nat.get_pixel(clampi(int(b["cx"]) >> 1, 0, nat.get_width() - 1),
				clampi(int(b["cz"]) >> 1, 0, nat.get_height() - 1)).r8
		if int(tag[0]) != merge.call("tag_nation_byte", int(b.get("nation_mid", 0)), nb):
			bad.append("%s %d" % [String(r.get("id", "")), int(tag[0])])
	TestFixtures.check(res, "torch tags take the bridge centre nation", torches.size() == 210 and bad.is_empty(),
		"%d torches, %d bad: %s" % [torches.size(), bad.size(), ", ".join(bad.slice(0, 6))])


static func _light_map_ruins(res: Dictionary, rows: Array, rects: Array[Rect2], fires: GDScript) -> void:
	var light: GDScript = load(STEPS + "BakeLightMap.gd") as GDScript
	if not MapTestFixtures.require_baked(res, "light_map"):
		return
	var img: Image = ResourceLoader.load(B + "light_map.res") as Image
	var w: int = int(light.get("W"))
	var h: int = int(light.get("H"))
	var ok: bool = img != null and img.get_width() == w and img.get_height() == h and img.get_format() == Image.FORMAT_RG8
	TestFixtures.check(res, "light_map is RG8 at the block grid", ok,
		"format %d" % (img.get_format() if img != null else -1))
	if not ok or rects.is_empty():
		return
	var data: PackedByteArray = img.get_data()
	var in_n: int = 0
	var in_bad: int = 0
	var out_bad: int = 0
	for rc: Rect2 in rects:
		for bz: int in range(maxi(floori(rc.position.y / 2.0) - 2, 0), mini(floori(rc.end.y / 2.0) + 2, h - 1) + 1):
			for bx: int in range(maxi(floori(rc.position.x / 2.0) - 2, 0), mini(floori(rc.end.x / 2.0) + 2, w - 1) + 1):
				var j: int = bz * w + bx
				if fires.call("in_ruin", 2 * bx + 1, 2 * bz + 1, rects):
					in_n += 1
					in_bad += 1 if data[2 * j] != 0 or data[2 * j + 1] != 255 else 0
				else:
					out_bad += 1 if data[2 * j + 1] == 255 else 0
	for r: Dictionary in rows:
		var bx: int = clampi(int(float(r.get("x", 0.0))) >> 1, 0, w - 1)
		var bz: int = clampi(int(float(r.get("z", 0.0))) >> 1, 0, h - 1)
		out_bad += 1 if not fires.call("in_ruin", 2 * bx + 1, 2 * bz + 1, rects) and data[2 * (bz * w + bx) + 1] == 255 else 0
	TestFixtures.check(res, "ruin blocks have R 0 and G 255", in_n > 0 and in_bad == 0, "%d of %d wrong" % [in_bad, in_n])
	TestFixtures.check(res, "blocks outside every ruin rect have G < 255", out_bad == 0 and data[1] == 0,
		"%d with G" % out_bad)


static func _light_shaders_and_uniform(res: Dictionary) -> void:
	var terrain: String = FileAccess.get_file_as_string(SH + "map_terrain.gdshader")
	var water: String = FileAccess.get_file_as_string(SH + "map_water.gdshader")
	var prop: String = FileAccess.get_file_as_string(SH + "map_prop.gdshader")
	var inc: String = FileAccess.get_file_as_string(SH + "map_common.gdshaderinc")
	TestFixtures.check(res, "terrain pools land only", terrain.contains("if (l > 0.0 && !water)"))
	TestFixtures.check(res, "water has no pool",
		not water.contains("light_pool") and not water.contains("map_light_map, clamp"))
	TestFixtures.check(res, "prop pools and darkens ruins", prop.contains("prop_pool(") and prop.contains("lm.g < 0.998"))
	var shaders: Array = Array(DirAccess.get_files_at(SH)).filter(func(f: String) -> bool: return f.ends_with(".gdshader"))
	var bad: Array = shaders.filter(func(f: String) -> bool: return not (load(SH + f) is Shader))
	TestFixtures.check(res, "every map shader loads as Shader", not shaders.is_empty() and bad.is_empty(),
		"bad %s" % [bad])
	var emissive: String = _body(inc, "vec3 light_emissive(")
	TestFixtures.check(res, "light_emissive ignores map_light_quality",
		not emissive.is_empty() and not emissive.contains("map_light_quality"))
	TestFixtures.check(res, "prop_pool halves side faces",
		_body(inc, "vec3 prop_pool(").contains("face == 0 ? l : 0.5 * l"))
	TestFixtures.check(res, "map_common declares the light quality", inc.contains("global uniform int map_light_quality;"))
	TestFixtures.check(res, "project.godot declares map_light_quality int",
		FileAccess.get_file_as_string("res://project.godot").contains("\nmap_light_quality={\n\"type\": \"int\""))
	TestFixtures.check(res, "MapUniforms.NAMES has map_light_quality", MapUniforms.NAMES.has(&"map_light_quality"))
	var prior: Variant = MapUniforms.last(&"map_light_quality")
	MapUniforms.set_light_quality(-1)
	var under: Variant = MapUniforms.last(&"map_light_quality")
	var top: int = GameSettings.QUALITY_NAMES.size() - 1
	MapUniforms.set_light_quality(top + 2)
	var over: Variant = MapUniforms.last(&"map_light_quality")
	TestFixtures.check(res, "set_light_quality clamps to 0 and the top level",
		under is int and int(under) == 0 and over is int and int(over) == top,
		"under %s over %s" % [under, over])
	MapUniforms.set_light_quality(0)
	MapWorldBind.bind_globals()
	var kept: Variant = MapUniforms.last(&"map_light_quality")
	TestFixtures.check(res, "bind_globals keeps a written 0", kept is int and int(kept) == 0, "after bind %s" % kept)
	MapUniforms.set_light_quality(int(prior) if prior is int else GameSettings.LIGHT_QUALITY_DEFAULT)


#Each lighting level gates its shader block by needle: no pools or lit windows when off, fresnel from the level below
#the top, slope at the top level. The off and first lit gates sit on MapConst.GLOW_NONE and GLOW_MINIMAL.
static func _light_level_gates(res: Dictionary) -> void:
	var inc: String = FileAccess.get_file_as_string(SH + "map_common.gdshaderinc")
	var water: String = FileAccess.get_file_as_string(SH + "map_water.gdshader")
	var prop: String = FileAccess.get_file_as_string(SH + "map_prop.gdshader")
	var vehicle: String = FileAccess.get_file_as_string(SH + "map_vehicle.gdshader")
	var lit_from: String = "bool lit = map_light_quality >= %d &&" % MapConst.GLOW_MINIMAL
	var top: int = GameSettings.QUALITY_NAMES.size() - 1
	TestFixtures.check(res, "glow levels match the off and first lit light levels",
		MapConst.GLOW_NONE == 0 and MapConst.GLOW_MINIMAL == 1,
		"none %d minimal %d" % [MapConst.GLOW_NONE, MapConst.GLOW_MINIMAL])
	TestFixtures.check(res, "light_pool returns early with light off", _body(inc, "vec3 light_pool(").contains(
		"if (map_light_quality <= %d || l <= 0.0)" % MapConst.GLOW_NONE))
	TestFixtures.check(res, "prop windows light from the first lit level", prop.contains(lit_from))
	TestFixtures.check(res, "vehicle lamps light from the first lit level", vehicle.contains(lit_from))
	TestFixtures.check(res, "water fresnel needs the average light level",
		water.contains("if (lit > 0.0 && map_light_quality >= %d) {" % GameSettings.MapQuality.AVERAGE))
	TestFixtures.check(res, "water slope shading needs the top light level at any water level",
		water.contains("if (lit > 0.0 && map_light_quality >= %d) {" % top))
	TestFixtures.check(res, "water reads no map_quality uniform", not water.contains("map_quality "))


static func _light_setting_dialog(res: Dictionary, host: Node) -> void:
	var saved_path: String = GameSettings.cfg_path
	var saved_l: int = GameSettings.map_light_quality
	GameSettings.cfg_path = TEST_CFG
	GameSettings.set_map_light_quality(GameSettings.LIGHT_QUALITY_DEFAULT, false)
	var hits := TestFixtures.count_signal(GameSettings.map_light_quality_changed)
	GameSettings.set_map_light_quality(0, false)
	var first: int = hits.count
	GameSettings.set_map_light_quality(0, false)
	GameSettings.set_map_light_quality(-3, false)
	hits.stop()
	TestFixtures.check(res, "set_map_light_quality emits once, repeats emit nothing", first == 1 and hits.count == 1 and
		GameSettings.map_light_quality == 0,
		"first %d total %d level %d" % [first, hits.count, GameSettings.map_light_quality])
	GameSettings.set_map_light_quality(GameSettings.LIGHT_QUALITY_DEFAULT, false)
	var dialog: SettingsDialog = (load(DIALOG) as PackedScene).instantiate() as SettingsDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	dialog.open_settings()
	var drop: OptionDropdown = dialog.light_quality_dropdown()
	var lighting: SettingRow = dialog.row(&"light_q")
	TestFixtures.check(res, "dialog opens and light_quality_dropdown is the Lighting row control",
		dialog.is_open() and drop != null and lighting != null and lighting.control() == drop)
	var saved_key: StringName = StringName(GameSettings.QUALITY_NAMES[GameSettings.LIGHT_QUALITY_DEFAULT])
	TestFixtures.check(res, "Lighting row shows the saved light quality", drop != null and drop.selected == saved_key,
		"selected %s" % (drop.selected if drop != null else &""))
	if drop != null:
		drop.select(SettingDefs.TIER_OPTIONS[0].key, true)
	GameSettings.load_settings()
	TestFixtures.check(res, "light pick saves and loads back", GameSettings.map_light_quality == 0,
		"level %d" % GameSettings.map_light_quality)
	dialog.close()
	dialog.queue_free()
	GameSettings.cfg_path = saved_path
	GameSettings.set_map_light_quality(saved_l, false)
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


static func _uniform_reads_and_frame_writes(res: Dictionary) -> void:
	var todo: Array[String] = ["res://Scripts"]
	var all: Array[String] = []
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		todo.append_array(Array(DirAccess.get_directories_at(dir)).map(func(d: String) -> String: return dir + "/" + d))
		all.append_array(Array(DirAccess.get_files_at(dir)).map(func(f: String) -> String: return dir + "/" + f))
	var gd: Array = all.filter(func(p: String) -> bool: return p.ends_with(".gd") and not p.begins_with("res://Scripts/Tests/"))
	var live: Callable = func(l: String) -> bool: return l.contains("global_shader_parameter_get") and l.strip_edges()[0] != "#"
	var hits: Array = gd.filter(func(p: String) -> bool: return Array(FileAccess.get_file_as_string(p).split("\n")).any(live))
	TestFixtures.check(res, "no runtime global_shader_parameter_get in Scripts", hits.is_empty() and
		gd.has("res://Scripts/Map/Core/MapUniforms.gd"), "%d scanned, hits %s" % [gd.size(), hits])
	var clock: MapAnimClock = MapAnimClock.new()
	var seq: Array = []
	for n: int in [7, 3]:
		MapUniforms.set_anim_frame(n)
		clock._process(0.001)
		seq.append(MapUniforms.last(&"map_anim_frame"))
	TestFixtures.check(res, "same frame writes once", seq == [0, 3] and clock.last_frame() == 0, str(seq))
	clock.free()
	MapUniforms.set_anim_frame(0)
