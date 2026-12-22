class_name MapSettleLightCases extends RefCounted
#Settlement night light cases for MapGlowTests: MapLights.tsv covers every placed type, the bake is deterministic, lights
#every living settlement, keeps Cyfrolaef dark, fits the disk budget, and the shaders and late night curve match.
#Reads Baked/, never writes it.

const B: String = MapData.BAKED_DIR
const SH: String = "res://Scripts/Map/Shaders/"
#Bake steps load at run time; a compile-time step ref leaks at exit.
const STEP: String = "res://addons/map_baker/steps/BakeSettleLight.gd"
const FIRES: String = "res://addons/map_baker/steps/BakeFires.gd"
const MAX_BYTES: int = 4 * 1024 * 1024
const MIN_PEAK: int = 40
const CYFROLAEF: int = 3


static func run_all(res: Dictionary) -> void:
	var step: GDScript = load(STEP) as GDScript
	var table: MapLightsTable = MapLightsTable.from_file()
	_table_rows(res, table)
	_synthetic(res, step, table)
	_baked(res, step)
	_shader_and_curve(res)


static func _table_rows(res: Dictionary, table: MapLightsTable) -> void:
	TestFixtures.check(res, "MapLights.tsv parses clean", table.errors.is_empty(), "; ".join(table.errors))
	var missing: Dictionary = {}
	var seen: int = 0
	for key: String in ["place_settlement", "place_fort"]:
		if not MapTestFixtures.require_baked(res, key):
			return
		var ps: MapPlacementSet = load(B + key + ".res") as MapPlacementSet
		for m: String in ps.models:
			seen += 1
			if table.row_for(m).is_empty():
				missing[PixelLitSwap.base_id(m)] = true
	TestFixtures.check(res, "every placed building type has a MapLights row", seen > 0 and missing.is_empty(),
		"%d models, missing %s" % [seen, ", ".join(PackedStringArray(missing.keys()))])
	TestFixtures.check(res, "lamp and plaza rows exist", not table.row_for("lamp").is_empty()
		and not table.row_for("plaza").is_empty())


static func _box(_m: String) -> AABB:
	return AABB(Vector3(-4.0, 0.0, -8.0), Vector3(8.0, 10.0, 8.0))


static func _gather(step: GDScript, table: MapLightsTable, nation: int, owner_kind: String) -> Dictionary:
	var ps: MapPlacementSet = MapPlacementSet.new()
	ps.add(&"ae_cottage", Vector3(2000.0, 90.0, 1200.0), 0.0, 1.0, Vector4i(nation, 1, 5, 0))
	ps.add(&"ae_pub", Vector3(2030.0, 90.0, 1200.0), 0.0, 1.0, Vector4i(nation, 1, 5, 0))
	var sets: Dictionary = {"settlements": [{"owner": 5, "kind": owner_kind, "buildings": 40, "ruin": false,
		"rect": [1980, 1180, 2050, 1210]}]}
	var nat: Image = Image.create_empty(MapConst.IMG_W / 2, MapConst.IMG_H / 2, false, Image.FORMAT_R8)
	var parts: Array[MapPlacementSet] = [ps, MapPlacementSet.new()]
	return step.call("gather", table, sets, {"sites": []}, parts, nat, MapSettleLightCases._box)


static func _synthetic(res: Dictionary, step: GDScript, table: MapLightsTable) -> void:
	var consts: Dictionary = step.get_script_constant_map()
	var w: int = consts["W"]
	var got: Dictionary = _gather(step, table, 1, "city")
	var img: Image = step.call("build", got["emitters"], got["blockers"], null)
	var again: Dictionary = _gather(step, table, 1, "city")
	var img2: Image = step.call("build", again["emitters"], again["blockers"], null)
	TestFixtures.check(res, "two builds are byte equal", img.get_data() == img2.get_data())
	TestFixtures.check(res, "settle light is RGBA8 over the play rect",
		img.get_format() == Image.FORMAT_RGBA8 and w * int(consts["TEXEL"]) == MapConst.PLAY_W, str(img.get_size()))
	var t: Vector2i = step.call("texel_of", Vector2(2000.0, 1201.0))
	var far: Vector2i = step.call("texel_of", Vector2(2200.0, 1201.0))
	var near: Color = img.get_pixelv(t)
	TestFixtures.check(res, "light pools at the emitters and is gone past the radius",
		near.r8 + near.g8 > MIN_PEAK and near.a8 > 90 and img.get_pixelv(far).r8 + img.get_pixelv(far).g8 == 0,
		"near %d/%d top %d" % [near.r8, near.g8, near.a8])
	var dark: Dictionary = _gather(step, table, CYFROLAEF, "city")
	TestFixtures.check(res, "a Cyfrolaef building gives no emitter", (dark["emitters"] as Array).is_empty()
		and int(dark["counts"]["dark"]) == 2, str(dark["counts"]))
	var occluded: Array = [{"rect": Rect2(2000.0, 1200.0, 0.0, 0.0), "s": 1.0, "r": 30.0, "tone": 0.5, "late": 0.0,
		"top": 100.0, "id": 0}]
	var open: Image = step.call("build", occluded, [], null)
	var walled: Image = step.call("build", occluded, [{"rect": Rect2(2006.0, 1180.0, 6.0, 40.0), "id": 1}], null)
	var behind: Vector2i = step.call("texel_of", Vector2(2018.0, 1200.0))
	TestFixtures.check(res, "a building between emitter and ground blocks light",
		walled.get_pixelv(behind).g8 < open.get_pixelv(behind).g8,
		"%d vs %d" % [walled.get_pixelv(behind).g8, open.get_pixelv(behind).g8])


static func _baked(res: Dictionary, step: GDScript) -> void:
	if not MapTestFixtures.require_baked(res, "settle_light"):
		return
	var img: Image = load(B + "settle_light.res") as Image
	var bytes: int = FileAccess.get_file_as_bytes(B + "settle_light.res").size()
	TestFixtures.check(res, "settle_light within its budget", bytes <= MAX_BYTES and bytes > 0, "%d bytes" % bytes)
	var nat: Image = load(B + "block_nation.res") as Image
	var fires: GDScript = load(FIRES) as GDScript
	var lit: int = 0
	var unlit: PackedStringArray = PackedStringArray()
	var dark_lit: PackedStringArray = PackedStringArray()
	for row: Dictionary in MapTestFixtures.baked_json("settlements").get("settlements", []):
		var nation: int = step.call("nation_at", nat, float(row["x"]), float(row["z"]))
		var is_dark: bool = step.call("is_dark_nation", nation) or step.call("is_dark_nation", int(row["nation"]) & 127)
		var peak: int = _peak(step, img, row["rect"])
		if is_dark:
			if peak > 0:
				dark_lit.append(String(row["name"]))
		elif bool(row["ruin"]) or fires.call("in_crater", float(row["x"]), float(row["z"])):
			continue
		elif peak > MIN_PEAK:
			lit += 1
		else:
			unlit.append("%s %d" % [row["name"], peak])
	TestFixtures.check(res, "light around every living settlement", lit > 0 and unlit.is_empty(),
		"%d lit, unlit %s" % [lit, ", ".join(unlit)])
	TestFixtures.check(res, "no light under the Cyfrolaef rule", dark_lit.is_empty(), ", ".join(dark_lit))
	MapWorldBind.bind_globals()
	TestFixtures.check(res, "bind_globals binds map_settle_light", MapUniforms.last(&"map_settle_light") is Texture2D)


static func _peak(step: GDScript, img: Image, rect: Array) -> int:
	var a: Vector2i = step.call("texel_of", Vector2(float(rect[0]), float(rect[1])))
	var b: Vector2i = step.call("texel_of", Vector2(float(rect[2]), float(rect[3])))
	if a.x < 0 or b.x < 0:
		return 0
	var best: int = 0
	for z: int in range(a.y, b.y + 1):
		for x: int in range(a.x, b.x + 1):
			var c: Color = img.get_pixel(x, z)
			best = maxi(best, c.r8 + c.g8)
	return best


static func _shader_and_curve(res: Dictionary) -> void:
	var inc: String = FileAccess.get_file_as_string(SH + "map_common.gdshaderinc")
	var gains: PackedStringArray = PackedStringArray()
	for g: float in MapConst.SETTLE_LIGHT_GAIN:
		gains.append(String.num(g, 2) if g != floorf(g) else "%.1f" % g)
	var mirror: String = "SETTLE_LIGHT_GAIN[5] = float[5](%s)" % ", ".join(gains)
	TestFixtures.check(res, "shader settle light gain mirrors MapConst", inc.contains(mirror), mirror)
	MapTestFixtures.shader_calls(res, "terrain and props apply settle light", SH + "map_terrain.gdshader",
		["settle_light(lit, col, settle_light_at(v_img)"])
	MapTestFixtures.shader_calls(res, "props light facades and thin windows late", SH + "map_prop.gdshader",
		["settle_light(pooled, rgb, sl", "map_night_late", "window_hash(tx, v_img)"])
	TestFixtures.check(res, "settle tone keeps the fire share FIRE_ORANGE and leans only the pale share to the nation",
		inc.contains("vec3 tone = mix(FIRE_ORANGE, mix(SETTLE_PALE, g.rgb, SETTLE_NATION_MIX), s.b);"))
	var fire: Color = MapGlowTests.shader_fire_orange(inc)
	var glow: Color = MapNations.glow_color(MapGlowTests.nation_id("Suorr"))
	var mix_k: float = _const_float(inc, "SETTLE_NATION_MIX")
	var pale: Color = const_vec3(inc, "SETTLE_PALE")
	var fire_tone: Color = _settle_tone(fire, pale, glow, mix_k, 0.0)
	var pale_tone: Color = _settle_tone(fire, pale, glow, mix_k, 1.0)
	TestFixtures.check(res, "a Suorr fire tone equals FIRE_ORANGE; its pale tone leans to the white glow",
		fire.a > 0.0 and mix_k > 0.0 and fire_tone.is_equal_approx(fire) and pale_tone.is_equal_approx(pale.lerp(glow, mix_k)),
		"fire %s pale %s" % [fire_tone, pale_tone])
	var curve: Array = [MapDayNight.night_late_at(20 * 60), MapDayNight.night_late_at(2 * 60),
		MapDayNight.night_late_at(12 * 60), MapDayNight.night_late_at(23 * 60)]
	TestFixtures.check(res, "late night share 0 in the evening, 1 in the small hours, 0 by day",
		curve[0] == 0.0 and curve[1] == 1.0 and curve[2] == 0.0 and curve[3] > 0.0 and curve[3] < 1.0, str(curve))


#The settle_light tone expression for tone byte b.
static func _settle_tone(fire: Color, pale: Color, glow: Color, k: float, b: float) -> Color:
	return fire.lerp(pale.lerp(glow, k), b)


static func _const_float(inc: String, name: String) -> float:
	var head: String = "const float %s = " % name
	var at: int = inc.find(head)
	return inc.substr(at + head.length(), inc.find(";", at) - at - head.length()).to_float() if at >= 0 else 0.0


static func const_vec3(inc: String, name: String) -> Color:
	var head: String = "const vec3 %s = vec3(" % name
	var at: int = inc.find(head)
	if at < 0:
		return Color(0.0, 0.0, 0.0, 0.0)
	var c: PackedStringArray = inc.substr(at + head.length(), inc.find(")", at) - at - head.length()).split(",")
	return Color(c[0].to_float(), c[1].to_float(), c[2].to_float()) if c.size() == 3 else Color(0.0, 0.0, 0.0, 0.0)
