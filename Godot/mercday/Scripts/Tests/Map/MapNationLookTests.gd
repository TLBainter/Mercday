class_name MapNationLookTests extends RefCounted
#Nation looks: MapNationLook.tsv load and fallbacks, the camera nation grade ease, its return over the sea, its coast
#hold and its token, the per point nation grade fields, the MapMistAreas.tsv ellipses, the Shadetrail ground mist pass per
#tier and zoom with its fades and token, nation flash, rain and cloud tints, the flash attack and strike waits, the
#Cyfrolaef weather rows, ambience, stings, thunder loop and dark glow, and the per frame cost of the ease step and the mist
#camera move.
#Run: godot --headless --path . -- --map-nation-look-tests

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
const NATION: String = "Cyfrolaef"
const CENTRE: Vector2 = Vector2(1479.0, 1574.0)
const SHADETRAIL: Vector2 = Vector2(3781.0, 2051.0)
#Image px north of the Cyfrolaef wall.
const OUTSIDE_WALL: Vector2 = Vector2(1545.0, 1060.0)
#Marric Sea label, image px.
const SEA: Vector2 = Vector2(847.0, 2367.0)


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table(res)
	_case_weather_rows(res)
	_case_sound_glow(res)
	_case_thunder(res)
	_case_mist_areas(res)
	_case_shaders(res)
	_case_flash_timing(res, host)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP NATION LOOK")


static func _cy() -> int:
	return MapAmbienceTable.nation_id(NATION)


static func _case_table(res: Dictionary) -> void:
	var table: MapNationLookTable = MapNationLookTable.shared()
	var cy: int = _cy()
	TestFixtures.check(res, "MapNationLook.tsv loads without errors and has a Cyfrolaef row", table.errors.is_empty()
		and table.has(cy), str(table.errors))
	var look: Dictionary = table.look_of(cy)
	TestFixtures.check(res, "Cyfrolaef day grade, desaturation and flash colour",
		((look["day"] as Vector4) - Vector4(0.478431, 0.419608, 0.54902, 0.5)).length() < 0.01
		and (look["flash"] as Vector4).is_equal_approx(_hex("#cf9bff")), str(look["day"]))
	var blank: MapNationLookTable = MapNationLookTable.from_rows([{"Nation": NATION}] as Array[Dictionary])
	TestFixtures.check(res, "a row of blank cells falls back to the generic look", blank.look_of(cy) == MapNationLookTable.plain(),
		str(blank.look_of(cy)))
	TestFixtures.check(res, "a nation with no row returns the generic look", blank.look_of(1) == MapNationLookTable.plain()
		and not blank.has(1))
	var bad: MapNationLookTable = MapNationLookTable.from_rows([{"Nation": "Nowhere"}] as Array[Dictionary])
	TestFixtures.check(res, "an unknown nation is refused", bad.errors.size() == 1 and bad._by_id.is_empty())
	var g: Vector4 = Vector4(0.8, 0.7, 0.9, 0.2)
	TestFixtures.check(res, "the generic grade leaves the weather grade exactly", MapNationLookTable.combine_grade(g,
		MapNationLookTable.NONE) == g and MapNationLookTable.tinted(Vector3(0.3, 0.4, 0.5), Vector4.ZERO) == Vector3(0.3, 0.4, 0.5))
	var both: Vector4 = MapNationLookTable.combine_grade(g, Vector4(0.5, 0.5, 0.5, 0.5))
	TestFixtures.check(res, "grades multiply and desaturation combines", both.is_equal_approx(Vector4(0.4, 0.35, 0.45, 0.6)),
		str(both))
	var tex: Image = table.cloud_texture().get_image()
	TestFixtures.check(res, "cloud tint texture: Cyfrolaef pixel carries its tint, a rowless nation is clear",
		is_equal_approx(tex.get_pixel(cy, 0).a, 1.0) and tex.get_pixel(0, 0).a == 0.0 and (not table.has(1)
		or (table.look_of(1)["cloud"] as Vector4).w == tex.get_pixel(1, 0).a))
	var parts: Dictionary = MapNationLook.parts_of(look)
	TestFixtures.check(res, "night share mixes day and night grade", MapNationLook.grade_at(parts, 0.0) == look["day"]
		and MapNationLook.grade_at(parts, 1.0) == look["night"])


static func _hex(s: String) -> Vector4:
	var c: Color = Color.html(s)
	return Vector4(c.r, c.g, c.b, 1.0)


static func _case_weather_rows(res: Dictionary) -> void:
	var region: MapRegionWeather = MapRegionWeather.load_default()
	var kinds: MapWeatherKinds = MapWeatherKinds.shared()
	var cy: int = _cy()
	var ok: bool = true
	var detail: String = ""
	for cat: String in ["mountains", "wasteland", "mounds", "sands"]:
		for season: String in ["spring", "winter"]:
			var w: PackedFloat32Array = region.row_for("", cat, cy, season, true)["weights"]
			var total: float = 0.0
			for v: float in w:
				total += v
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = 9001
			var counts: PackedInt32Array = PackedInt32Array()
			counts.resize(w.size())
			for i: int in 1000:
				counts[MapWeatherSim._weighted(w, rng.randf() * total)] += 1
			for k: int in w.size():
				if absf(counts[k] / 1000.0 - w[k] / total) > 0.04:
					ok = false
					detail += "%s %s %s %d/%f " % [cat, season, kinds.ids()[k], counts[k], w[k] / total]
			var clear: int = kinds.ids().find(&"clear")
			var high: int = 0
			for kind: StringName in [&"dark_fog", &"thunderstorm", &"smog", &"overcast"]:
				high += counts[kinds.ids().find(kind)]
			if counts[clear] > 50 or high < 700:
				ok = false
				detail += "%s %s clear %d high %d " % [cat, season, counts[clear], high]
	TestFixtures.check(res, "1000 seeded draws over the Cyfrolaef rows match the rates; Clear stays low", ok, detail)
	var other: PackedFloat32Array = region.row_for("", "mountains", 1, "spring", false)["weights"]
	var mine: PackedFloat32Array = region.row_for("", "mountains", cy, "spring", false)["weights"]
	TestFixtures.check(res, "another nation keeps its own mountain weights", other != mine)
	var row: Dictionary = region.row_for("", "mountains", cy, "summer", false)
	TestFixtures.check(res, "Cyfrolaef storms may be thunderstorms", (row["storm_kinds"] as Array).has(&"thunderstorm"),
		str(row["storm_kinds"]))


static func _file_of(rows: Array[Dictionary]) -> String:
	return "" if rows.is_empty() else String(rows[0]["path"]).get_file()


static func _case_sound_glow(res: Dictionary) -> void:
	var table: MapAmbienceTable = MapAmbienceTable.load_default()
	var cy: int = _cy()
	var none: PackedStringArray = PackedStringArray()
	var bad: Array = []
	for cls: String in ["forest", "snow", "mountain", "prairie", "city", "coast", "default"]:
		for night: bool in [false, true]:
			if not _file_of(table.pick(cls, cy, none, night)).contains(NATION):
				bad.append("%s %s" % [cls, night])
	TestFixtures.check(res, "every Cyfrolaef class picks a Cyfrolaef loop by day and night", bad.is_empty(), str(bad))
	TestFixtures.check(res, "the crater places keep their own loop", _file_of(table.pick("default", cy,
		PackedStringArray(["yrspholahs"]), false)) == "SFX_Cyfrolaef-Crater-Loop.ogg")
	var leaked: Array = []
	for id: int in range(1, 12):
		if id == cy:
			continue
		for cls: String in ["forest", "snow", "city", "default"]:
			if _file_of(table.pick(cls, id, none, false)).contains(NATION):
				leaked.append("%d %s" % [id, cls])
	TestFixtures.check(res, "other nations never pick a Cyfrolaef loop", leaked.is_empty(), str(leaked))
	var stings: MapStingTable = MapStingTable.load_default()
	TestFixtures.check(res, "Cyfrolaef has its own sting collection", stings.collection(NATION).size() == 3
		and stings.collection(NATION).all(func(s: Variant) -> bool: return str(s).contains(NATION + "/")),
		str(stings.collection(NATION)))
	TestFixtures.check(res, "Cyfrolaef settlements stay dark: glow alpha 0", MapNations.glow_color(cy).a == 0.0
		and not MapNations.GLOW_BY_SHORT.has(NATION))


static func _case_thunder(res: Dictionary) -> void:
	var file: String = "SFX_Forest-Normal_Rain.ogg"
	var looks: MapNationLookTable = MapNationLookTable.from_rows([{"Nation": NATION, "Thunder": file}] as Array[Dictionary])
	var sound: MapWeatherSound = MapWeatherSound.new()
	sound.looks = looks
	var sounds: MapWeatherSoundTable = MapWeatherSoundTable.from_rows([{"Layer": "thunder", "Source": "flash_rate",
		"Full At": "6", "Over": "Any", "File": ""}, {"Layer": "rain", "Source": "rain", "Full At": "1", "Over": "Any",
		"File": file}] as Array[Dictionary])
	var thunder: Dictionary = sounds.rows[0]
	var rain: Dictionary = sounds.rows[1]
	var own: String = MapAmbienceTable.SOUND_DIR + file
	TestFixtures.check(res, "a Thunder cell names the nation's thunder layer loop; other nations keep the layer's own file",
		looks.thunder_paths() == PackedStringArray([own]) and sound.path_for(thunder, _cy()) == own
		and sound.path_for(thunder, 1) == "" and sound.path_for(rain, _cy()) == own and sound.path_for(rain, 1) == own,
		"%s %s" % [looks.thunder_paths(), sound.path_for(thunder, _cy())])
	var missing: Array = Array(MapNationLookTable.shared().thunder_paths()).filter(
		func(p: String) -> bool: return not ResourceLoader.exists(p))
	TestFixtures.check(res, "every Thunder loop in MapNationLook.tsv exists", missing.is_empty(), str(missing))
	sound.free()


static func _case_shaders(res: Dictionary) -> void:
	var proj: String = FileAccess.get_file_as_string("res://project.godot")
	TestFixtures.check(res, "map_nation_cloud declared and named", proj.contains("\nmap_nation_cloud={\n\"type\": \"sampler2D\"")
		and MapUniforms.NAMES.has(&"map_nation_cloud"))
	var cloud: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_cloud.gdshader")
	TestFixtures.check(res, "clouds sample the nation cloud tint field per fragment and mix it by weight",
		cloud.contains("texture(map_nation_cloud, v_img / MAP_IMG_SIZE)")
		and cloud.contains("cloud_tint * (1.0 - nation_tint.a) + nation_tint.rgb") and not cloud.contains("v_nation_tint"))
	_case_cloud_field(res)
	var mist: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_ground_mist.gdshader")
	TestFixtures.check(res, "mist marches the depth buffer through the block levels and reads zoom, near fade, night and flash",
		mist.contains("depth_tex") and mist.contains("INV_VIEW_MATRIX") and mist.contains("ground_level")
		and mist.contains("zoom_alpha") and mist.contains("near_fade") and mist.contains("map_night")
		and mist.contains("map_flash") and mist.contains("area_shape") and not mist.contains("look_tex"))
	var steps: bool = MapGroundMist.steps_for(Q.MINIMAL) > 0
	for q: int in range(1, GameSettings.QUALITY_NAMES.size()):
		steps = steps and MapGroundMist.steps_for(q) > MapGroundMist.steps_for(q - 1) and MapGroundMist.steps_for(q) <= 8
	TestFixtures.check(res, "mist ray steps rise per tier from the minimal tier up to 8, wisps only at ultra, and the zoom floor",
		steps and MapGroundMist.WISPS[Q.ULTRA] > 0.0 and MapGroundMist.WISPS[Q.AVERAGE] == 0.0
		and is_equal_approx(MapGroundMist.zoom_alpha(MapConst.ZOOM_MAX), MapGroundMist.ZOOM_FLOOR)
		and is_equal_approx(MapGroundMist.zoom_alpha(MapConst.ZOOM_MIN), 1.0) and MapGroundMist.FADE_S >= 1.0
		and MapGroundMist.FADE_S <= 2.0, str(MapGroundMist.STEPS))


static func _case_mist_areas(res: Dictionary) -> void:
	var areas: MapMistAreaTable = MapMistAreaTable.shared()
	var shade: Dictionary = areas.areas[0] if not areas.areas.is_empty() else {}
	TestFixtures.check(res, "MapMistAreas.tsv loads without errors and has the Shadetrail ellipse", areas.errors.is_empty()
		and str(shade.get("name", "")) == "Shadetrail", "%s %s" % [areas.errors, shade])
	if shade.is_empty():
		return
	var tint: Vector3 = shade["mist_tint"]
	TestFixtures.check(res, "Shadetrail sits on its label plus the offset with 115 x 90 radii, thin, white and low",
		(shade["centre"] as Vector2).distance_to(SHADETRAIL) < 1.5 and shade["radii"] == Vector2(115.0, 90.0)
		and float(shade["mist"]) < 0.8 and tint.x > 0.85 and tint.y > 0.85 and tint.z > 0.95
		and float(shade["mist_height"]) < MapMistAreaTable.MIST_HEIGHT, str(shade))
	var blank: Dictionary = MapMistAreaTable.mist_of({})
	var tinted: Dictionary = MapMistAreaTable.mist_of({"Mist Tint": "#102030"})
	TestFixtures.check(res, "blank mist cells take the defaults and a blank glow takes the tint", blank["mist"] == 0.0
		and blank["mist_shine"] == MapMistAreaTable.MIST_SHINE and blank["mist_height"] == MapMistAreaTable.MIST_HEIGHT
		and blank["mist_flow"] == MapMistAreaTable.MIST_FLOW and blank["mist_tier"] == MapMistAreaTable.MIST_TIER
		and tinted["mist_glow"] == tinted["mist_tint"], str(blank))
	var r: Vector2 = shade["radii"]
	var c: Vector2 = shade["centre"]
	var dens: float = float(shade["mist"])
	var inner: float = MapMistAreaTable.weight_at(shade, c + Vector2(r.x * 0.5, 0.0))
	var rim: float = MapMistAreaTable.weight_at(shade, c + Vector2(r.x * (1.0 - float(shade["edge"]) * 0.5), 0.0))
	var out: float = MapMistAreaTable.weight_at(shade, c + Vector2(0.0, r.y * 1.01))
	TestFixtures.check(res, "area mask: full inside, soft at the rim, none past the ellipse",
		is_equal_approx(MapMistAreaTable.weight_at(shade, c), dens) and is_equal_approx(inner, dens)
		and rim > 0.0 and rim < inner and out == 0.0, "%f %f %f" % [inner, rim, out])
	var near: Rect2 = Rect2(c + Vector2(r.x * 0.9, -20.0), Vector2(200.0, 40.0))
	var far: Rect2 = Rect2(c + Vector2(r.x * 1.2, r.y * 1.2), Vector2(200.0, 200.0))
	var tier: int = int(shade["mist_tier"])
	TestFixtures.check(res, "an area frames mist only where its ellipse meets the rect and from its tier up",
		areas.overlaps(near, tier) and areas.overlaps(near, Q.ULTRA) and not areas.overlaps(far, Q.ULTRA)
		and not areas.overlaps(near, tier - 1))
	var labels: MapLabelSet = load(MapMistAreaTable.LABELS) as MapLabelSet
	var by_text: MapMistAreaTable = MapMistAreaTable.from_rows([{"Area": "A", "At": "Shadetrail", "Radius X": "10",
		"Radius Z": "10"}, {"Area": "B", "At": "Nowhere", "Radius X": "10", "Radius Z": "10"}, {"Area": "C",
		"At": "Shadetrail", "Radius X": "0", "Radius Z": "10"}] as Array[Dictionary], labels)
	TestFixtures.check(res, "areas resolve a label by text; unknown labels and empty radii are refused",
		by_text.areas.size() == 1 and by_text.errors.size() == 2 and (by_text.areas[0]["centre"] as Vector2).distance_to(
		SHADETRAIL - Vector2(28.0, 26.0)) < 1.5 and is_equal_approx(float(by_text.areas[0]["edge"]), MapMistAreaTable.EDGE),
		str(by_text.errors))
	var many: Array[Dictionary] = []
	for i: int in MapMistAreaTable.MAX + 2:
		many.append({"Area": "A%d" % i, "At": "poi_shadetrail", "Radius X": "5", "Radius Z": "5", "Mist Density": "1"})
	var capped: MapMistAreaTable = MapMistAreaTable.from_rows(many, labels)
	TestFixtures.check(res, "areas past the limit are dropped with an error", capped.areas.size() == MapMistAreaTable.MAX
		and capped.errors.size() == 2)


#Samples id confirm_samples(id) times, the run a nation change needs.
static func _cross(look: MapNationLook, id: int) -> void:
	for i: int in MapNationLook.confirm_samples(id):
		look.on_sampled({"nation": id})


#Feeds 2 Hz samples of id with the ease stepped between them; returns the samples until the look settles on id, or -1.
static func _ease_samples(look: MapNationLook, id: int) -> int:
	for n: int in 40:
		look.on_sampled({"nation": id})
		if look.nation == id and not look.is_easing():
			return n + 1
		for i: int in 30:
			look.step(1.0 / 60.0)
	return -1


static func _ease_time(look: MapNationLook, gate: MapRenderGate, to: int) -> Array:
	var dt: float = 1.0 / 60.0
	_cross(look, to)
	var held: bool = look.is_holding() and gate.is_held(MapNationLook.TOKEN) and look.is_processing()
	var t: float = 0.0
	var at95: float = -1.0
	while look.is_easing() and t < 10.0:
		var p: float = look.step(dt)
		t += dt
		if at95 < 0.0 and p >= 0.95:
			at95 = t
	return [at95, held, not look.is_holding() and not gate.is_held(MapNationLook.TOKEN) and not look.is_processing()]


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_weather
	GameSettings.set_map_weather(Q.AVERAGE, false)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var look: MapNationLook = view.get_node_or_null("NationLook") as MapNationLook
	var mist: MapGroundMist = view.find_child("GroundMist", true, false) as MapGroundMist
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	if look == null or mist == null or atm == null or weather == null:
		TestFixtures.check(res, "MapView has NationLook, GroundMist, Atmosphere and Weather", false)
		GameSettings.set_map_weather(saved, false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var cy: int = _cy()
	var table: MapNationLookTable = MapNationLookTable.shared()
	TestFixtures.check(res, "the camera nation rides on the weather sample", weather.last_sample().has("nation"),
		str(weather.last_sample()))
	look._snap_next = true
	look.on_sampled({"nation": 1})
	TestFixtures.check(res, "a settled look holds no token and runs no _process", not look.is_holding()
		and not look.is_processing() and not gate.is_held(MapNationLook.TOKEN))
	look.on_sampled({"nation": cy})
	var one_waits: bool = look.nation == 1 and not look.is_easing()
	look.on_sampled({"nation": 0})
	look.on_sampled({"nation": cy})
	TestFixtures.check(res, "one sample of a new nation starts no ease, and a sample between breaks the run",
		one_waits and look.nation == 1 and not look.is_easing(), "nation %d" % look.nation)
	var into: Array = _ease_time(look, gate, cy)
	var parts_cy: Dictionary = MapNationLook.parts_of(table.look_of(cy))
	var grade: Vector4 = MapNationLook.grade_at(parts_cy, 0.0)
	var grade_night: Vector4 = MapNationLook.grade_at(parts_cy, 1.0)
	var out: Array = _ease_time(look, gate, 1)
	var want95: float = 2.38 * MapNationLook.SMOOTH_S
	TestFixtures.check(res, "crossing into Cyfrolaef reaches 95% in about 3.8 s and releases the token after",
		absf(float(into[0]) - want95) <= 0.25 and into[1] and into[2], "%s want %.2f" % [into, want95])
	TestFixtures.check(res, "crossing out reaches 95% in about 3.8 s and releases the token after",
		absf(float(out[0]) - want95) <= 0.25 and out[1] and out[2], "%s want %.2f" % [out, want95])
	look._snap_next = true
	look.on_sampled({"nation": cy})
	var coast: bool = true
	for i: int in 3 * MapNationLook.SEA_CONFIRM_SAMPLES:
		look.on_sampled({"nation": 0 if i % 2 == 0 else cy})
		coast = coast and look.nation == cy and not look.is_easing() and not look.is_processing()
	TestFixtures.check(res, "a coast graze of sea and Cyfrolaef samples in turn starts no ease", coast)
	var plain_parts: Dictionary = MapNationLook.parts_of(MapNationLookTable.plain())
	var kind: Dictionary = atm.current_look()
	var kind_fog: Vector4 = kind.get("fog", Vector4.ZERO)
	var sea_n: int = _ease_samples(look, 0)
	var sea_max: int = MapNationLook.SEA_CONFIRM_SAMPLES + 16
	TestFixtures.check(res, "Cyfrolaef then the sea eases fully to the plain look within %d samples" % sea_max,
		sea_n > MapNationLook.SEA_CONFIRM_SAMPLES and sea_n <= sea_max and look.nation == 0
		and MapNationLook.same_look(look.current(), plain_parts) and atm.nation_grade == MapNationLookTable.NONE
		and atm.lightning != null and atm.lightning.color.is_equal_approx(MapLightning.COLOR)
		and (MapUniforms.last(&"map_weather_grade") as Vector4).is_equal_approx(kind.get("grade", MapAtmosphere.IDENTITY_GRADE))
		and (MapUniforms.last(&"map_fog") as Vector4).is_equal_approx(kind_fog), "samples %d nation %d" % [sea_n, look.nation])
	var land_n: int = _ease_samples(look, cy)
	var land_max: int = MapNationLook.CONFIRM_SAMPLES + 16
	TestFixtures.check(res, "the sea then Cyfrolaef eases the look in within %d samples" % land_max,
		land_n > MapNationLook.CONFIRM_SAMPLES and land_n <= land_max and look.nation == cy
		and MapNationLook.same_look(look.current(), parts_cy), "samples %d nation %d" % [land_n, look.nation])
	look.snap()
	look._snap_next = true
	look.on_sampled({"nation": cy})
	var night_u: Variant = MapUniforms.last(&"map_weather_grade_night")
	var night_want: Vector4 = MapNationLookTable.combine_grade(atm.current_look().get("grade", MapAtmosphere.IDENTITY_GRADE),
		grade_night)
	TestFixtures.check(res, "a settled Cyfrolaef look writes its day grade into the atmosphere and its night grade apart",
		atm.nation_grade.is_equal_approx(grade) and night_u is Vector4 and (night_u as Vector4).is_equal_approx(night_want),
		"%s %s night %s %s" % [atm.nation_grade, grade, night_u, night_want])
	var flash: Vector4 = table.look_of(cy)["flash"]
	var rain: Vector4 = table.look_of(cy)["rain"]
	var kind_rain: Vector3 = atm.current_look().get("rain_tint", MapAtmosphere._vec3(MapWeatherKinds.RAIN_TINT))
	TestFixtures.check(res, "Cyfrolaef flash colour follows the camera nation; the rain tint stays the weather kind's",
		atm.lightning != null and atm.lightning.color.is_equal_approx(Vector3(flash.x, flash.y, flash.z))
		and (MapUniforms.last(&"map_rain_tint") as Vector3).is_equal_approx(kind_rain),
		"%s %s" % [atm.lightning.color if atm.lightning != null else null, MapUniforms.last(&"map_rain_tint")])
	look._snap_next = true
	look.on_sampled({"nation": 1})
	var plain_flash: bool = atm.lightning != null and (not table.has(1) or (table.look_of(1)["flash"] as Vector4).w == 0.0) \
		and atm.lightning.color.is_equal_approx(MapLightning.COLOR)
	TestFixtures.check(res, "a nation without a flash colour keeps the plain flash", plain_flash)
	var purple: Vector3 = Vector3(flash.x, flash.y, flash.z)
	var other: int = 2 if cy != 2 else 3
	_cross(look, other)
	TestFixtures.check(res, "crossing between nations of the same look takes no ease and holds no token",
		MapNationLook.same_look(MapNationLook.parts_of(table.look_of(1)), MapNationLook.parts_of(table.look_of(other)))
		and look.nation == other and not look.is_easing() and not look.is_processing() and not gate.is_held(MapNationLook.TOKEN))
	_cross(look, cy)
	look.step(0.5)
	var rise: Vector4 = look.current()["flash"]
	look._snap_next = true
	look.on_sampled({"nation": cy})
	_cross(look, 1)
	look.step(0.5)
	var fall: Vector4 = look.current()["flash"]
	look.snap()
	TestFixtures.check(res, "easing to and from a tintless look moves only the tint weight, never the colour",
		Vector3(rise.x, rise.y, rise.z).is_equal_approx(purple) and rise.w > 0.0 and rise.w < 1.0
		and Vector3(fall.x, fall.y, fall.z).is_equal_approx(purple) and fall.w > 0.0 and fall.w < 1.0, "%s %s" % [rise, fall])
	var cl: MapCloudLightning = weather.cloud_lightning
	if cl != null:
		cl.set_sources([{"pos": CENTRE, "r": 200.0, "rate": 1.0, "color": purple}] as Array[Dictionary])
		cl.strike()
		var lit: bool = cl.strike_color().is_equal_approx(purple)
		cl.set_sources([{"pos": CENTRE, "r": 200.0, "rate": 1.0}] as Array[Dictionary])
		cl.strike()
		TestFixtures.check(res, "cloud lightning flashes in each source's colour", lit and cl.strike_color() == cl.color)
		cl._finish()
		cl.set_sources([] as Array[Dictionary])
	else:
		TestFixtures.check(res, "cloud lightning present", false)
	var storm: Dictionary = MapWeatherKinds.shared().profile(&"thunderstorm")
	var style: int = MapWeatherMasses.style_of(&"thunderstorm")
	var cy_look: Dictionary = table.look_of(cy)
	var bare_look: Dictionary = MapNationLookTable.plain()
	var c_cy: Color = MapWeatherMasses.mass_tint(storm, cy_look, 1.0)
	var w_cy: Color = MapWeatherMasses.curtain_tint(style, storm, cy_look)
	var cloud: Vector4 = cy_look["cloud"]
	var lit: float = lerpf(0.95, 0.5, float(storm.get("cloud", 0.5)) * float(storm.get("cloud", 0.5)))
	TestFixtures.check(res, "storm masses and curtains take the nation cloud and rain tints",
		Vector3(c_cy.r, c_cy.g, c_cy.b).is_equal_approx(Vector3(cloud.x, cloud.y, cloud.z) * lit)
		and Vector3(w_cy.r, w_cy.g, w_cy.b).is_equal_approx(Vector3(rain.x, rain.y, rain.z))
		and MapWeatherMasses.mass_tint(storm, bare_look, 1.0) != c_cy
		and MapWeatherMasses.curtain_tint(style, storm, bare_look) != w_cy, "%s %s" % [c_cy, w_cy])
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	TestFixtures.check(res, "the mist is one full screen quad under the camera", mist.mesh.get_parent() == cam
		and mist.mesh.mesh is QuadMesh)
	MapShot._pose(cam, SHADETRAIL, MapConst.ZOOM_MIN)
	mist.set_tier(Q.ULTRA)
	var easing_in: bool = mist.is_fading() or is_equal_approx(float(mist.param(&"fade")), 1.0)
	mist.show_mist(true, true)
	TestFixtures.check(res, "framed Shadetrail shows the mist, eased in, at the ultra tier steps and wisps", easing_in
		and mist.mesh.visible and mist.visible_count() == MapGroundMist.STEPS[Q.ULTRA] and float(mist.param(&"wisps")) > 0.0
		and is_equal_approx(float(mist.param(&"fade")), 1.0))
	MapShot._pose(cam, SHADETRAIL + Vector2(30.0, 20.0), MapConst.ZOOM_MIN)
	mist._on_moved()
	TestFixtures.check(res, "a camera nudge inside the mist starts no fade", not mist.is_fading()
		and is_equal_approx(float(mist.param(&"fade")), 1.0))
	var sim: MapWeatherSim = MapWeather.sim()
	var kept: Dictionary = sim.atmo.to_dict()
	mist.set_patches([] as Array[Dictionary])
	var p: Dictionary = sim.atmo.spawn_at(sim.atmo.table.find("Coastal Mist"), SHADETRAIL + Vector2(30.0, 20.0), 200.0)
	p["i"] = 0.5
	p["i_prev"] = 0.5
	mist._on_ticked(CampaignClock.now(), CampaignClock.now())
	TestFixtures.check(res, "a clock tick uploads a mist patch born near the framed ground", mist.patch_count() > 0,
		str(mist.patch_count()))
	sim.atmo.from_dict(kept)
	mist.set_patches([] as Array[Dictionary])
	var off: Rect2 = Rect2(Vector2(-4000.0, -4000.0), Vector2(400.0, 400.0))
	var rect: Rect2 = Rect2(SHADETRAIL - Vector2(200.0, 200.0), Vector2(400.0, 400.0))
	var cyf: Rect2 = Rect2(CENTRE - Vector2(100.0, 100.0), Vector2(200.0, 200.0))
	var area_tier: int = int(MapMistAreaTable.shared().areas[0]["mist_tier"])
	TestFixtures.check(res, "ground mist frames only rects over a mist area, from its tier up; Cyfrolaef holds none",
		mist.frames_mist(rect, area_tier) and not mist.frames_mist(rect, area_tier - 1)
		and not mist.frames_mist(off, Q.ULTRA) and not mist.frames_mist(cyf, Q.ULTRA))
	mist.set_tier(Q.MINIMAL)
	var low_still: bool = (mist.mesh.visible and not bool(mist.param(&"flowing")) and not mist.is_holding()
		and not gate.is_held(MapGroundMist.TOKEN) and mist.visible_count() == MapGroundMist.STEPS[Q.MINIMAL])
	TestFixtures.check(res, "at the minimal tier Shadetrail keeps its mist, held still with no token", low_still
		and mist.frames_mist(rect, Q.MINIMAL), str(mist.param(&"steps")))
	MapShot._pose(cam, Vector2(-4000.0, -4000.0), MapConst.ZOOM_MIN)
	mist._on_moved()
	var fading_out: bool = mist.is_fading() and mist.mesh.visible
	mist.show_mist(false, true)
	TestFixtures.check(res, "framing no area fades the mist out, then hides the quad and drops its token", fading_out
		and not mist.mesh.visible and mist.visible_count() == 0 and not mist.is_holding()
		and not gate.is_held(MapGroundMist.TOKEN))
	mist.set_patches([] as Array[Dictionary])
	var empty: MapMistAreaTable = MapMistAreaTable.from_rows([] as Array[Dictionary], null)
	mist.set_sources(empty)
	TestFixtures.check(res, "no mist rows, no mist sources", int(mist.param(&"area_count")) == 0)
	mist.set_sources(MapMistAreaTable.shared())
	MapShot._pose(cam, SHADETRAIL, MapConst.ZOOM_MAX)
	mist.set_tier(Q.AVERAGE)
	TestFixtures.check(res, "mist alpha at ZOOM_MAX sits on the floor", is_equal_approx(float(mist.param(&"zoom_alpha")),
		MapGroundMist.ZOOM_FLOOR), str(mist.param(&"zoom_alpha")))
	mist.show_mist(true, true)
	var t0: int = Time.get_ticks_usec()
	for i: int in 20:
		mist._on_moved()
	var move_ms: float = (Time.get_ticks_usec() - t0) / 20000.0
	look._snap_next = true
	look.on_sampled({"nation": 1})
	_cross(look, cy)
	t0 = Time.get_ticks_usec()
	for i: int in 60:
		look.step(1.0 / 600.0)
	var step_ms: float = (Time.get_ticks_usec() - t0) / 60000.0
	look.snap()
	TestFixtures.check(res, "tick cost: mist camera move under 1 ms, ease step under 0.2 ms per frame",
		move_ms < 1.0 and step_ms < 0.2, "move %.3f ms, step %.4f ms" % [move_ms, step_ms])
	var mist_held: bool = mist.visible_count() > 0 and mist.is_holding() and gate.is_held(MapGroundMist.TOKEN)
	view.visible = false
	TestFixtures.check(res, "a hidden map ends the ease and drops the grade token", not look.is_processing()
		and not gate.is_held(MapNationLook.TOKEN))
	TestFixtures.check(res, "shown mist holds its token and a hidden map drops it", mist_held and not mist.is_holding()
		and not gate.is_held(MapGroundMist.TOKEN))
	view.visible = true
	GameSettings.set_map_weather(saved, false)
	MapTestFixtures.drop(view)


static func _case_cloud_field(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "nation_field"):
		return
	var table: MapNationLookTable = MapNationLookTable.shared()
	var img: Image = table.cloud_field().get_image()
	var size: Vector2 = Vector2(img.get_width(), img.get_height())
	var at: Vector2i = Vector2i((CENTRE / Vector2(MapConst.IMG_W, MapConst.IMG_H) * size).floor())
	var px: Color = img.get_pixel(at.x, at.y)
	var tint: Vector4 = table.look_of(_cy())["cloud"]
	var texel: Vector2 = (Vector2(at) + Vector2(0.5, 0.5)) * Vector2(MapConst.IMG_W, MapConst.IMG_H) / size
	var w: float = tint.w * (MapCyfrolaefTable.shared().cloud_weight(texel) if MapCyfrolaefTable.has_mask() else 1.0)
	var want: Color = Color(tint.x * w, tint.y * w, tint.z * w, w)
	TestFixtures.check(res, "cloud tint field: long side CLOUD_FIELD_PX, the Cyfrolaef centre holds its weighted tint",
		maxi(img.get_width(), img.get_height()) == MapNationLookTable.CLOUD_FIELD_PX
		and absf(px.r - want.r) < 0.01 and absf(px.g - want.g) < 0.01 and absf(px.b - want.b) < 0.01
		and absf(px.a - want.a) < 0.01 and img.get_pixel(0, 0).a == 0.0, "%s want %s" % [px, want])
	var rain_img: Image = table.rain_field().get_image()
	var rain: Vector4 = table.look_of(_cy())["rain"]
	var rw: float = rain.w * MapNationLookTable.wall_weight(texel)
	var rpx: Color = rain_img.get_pixel(at.x, at.y)
	var out_at: Vector2i = Vector2i((OUTSIDE_WALL / Vector2(MapConst.IMG_W, MapConst.IMG_H) * size).floor())
	var glow: Color = table.glow_field().get_image().get_pixel(at.x, at.y)
	var glow_want: float = (table.look_of(_cy())["rain_glow"] as Vector4).x * MapNationLookTable.wall_weight(texel)
	TestFixtures.check(res, "rain tint and glow fields: the Cyfrolaef centre holds its tint and glow, past the walls is clear",
		absf(rpx.r - rain.x * rw) < 0.01 and absf(rpx.b - rain.z * rw) < 0.01 and absf(rpx.a - rw) < 0.01
		and absf(glow.r - glow_want) < 0.01 and rain_img.get_pixel(out_at.x, out_at.y).a == 0.0
		and table.glow_field().get_image().get_pixel(out_at.x, out_at.y).r == 0.0, "%s glow %s" % [rpx, glow])
	var gw: float = MapNationLookTable.wall_weight(texel)
	var sea_at: Vector2i = Vector2i((SEA / Vector2(MapConst.IMG_W, MapConst.IMG_H) * size).floor())
	var grades_ok: bool = MapNationLookTable.wall_weight(OUTSIDE_WALL) == 0.0 or not MapCyfrolaefTable.has_mask()
	var got: Array[String] = []
	for night: bool in [false, true]:
		var field: Image = table.grade_field(night).get_image()
		var g: Vector4 = table.look_of(_cy())["night" if night else "day"]
		var want_g: Color = Color.WHITE.lerp(Color(g.x, g.y, g.z, 1.0 - g.w), gw)
		var c: Color = field.get_pixel(at.x, at.y)
		got.append("%s want %s" % [c, want_g])
		grades_ok = (grades_ok and field.get_size() == img.get_size() and absf(c.r - want_g.r) < 0.01
			and absf(c.g - want_g.g) < 0.01 and absf(c.b - want_g.b) < 0.01 and absf(c.a - want_g.a) < 0.01
			and field.get_pixel(sea_at.x, sea_at.y) == Color.WHITE and field.get_pixel(out_at.x, out_at.y) == Color.WHITE)
	TestFixtures.check(res, "grade fields: the Cyfrolaef centre holds its day and night grade, the sea and past the walls white",
		grades_ok, ", ".join(got))


#The flash rises from dark without a step, and a storm rate rise draws a fresh wait in place of the calm one.
static func _case_flash_timing(res: Dictionary, host: Node) -> void:
	var smooth: bool = MapLightning.envelope(0.0) == 0.0
	var prev: float = 0.0
	for i: int in range(1, 9):
		var v: float = MapLightning.envelope(MapLightning.ATTACK_S * float(i) / 8.0)
		smooth = smooth and v >= prev and v - prev < 0.25
		prev = v
	TestFixtures.check(res, "the flash attack eases up from 0 to 1 in small steps", smooth and is_equal_approx(prev, 1.0))
	var bolt: MapLightning = MapTestFixtures.node(host, MapLightning.new()) as MapLightning
	bolt._rng.seed = 7
	bolt.set_shown(true)
	bolt.set_rate(0.01)
	var calm: float = (bolt.get_child(0) as Timer).time_left
	bolt.set_rate(6.0)
	var storm: float = (bolt.get_child(0) as Timer).time_left
	bolt.set_rate(6.5)
	var held: float = (bolt.get_child(0) as Timer).time_left
	TestFixtures.check(res, "a rate rise past RATE_REDRAW draws a new wait; a small one keeps it",
		calm > 60.0 and storm < calm and storm <= 60.0 and is_equal_approx(held, storm), "%s %s %s" % [calm, storm, held])
	bolt.set_shown(false)
	MapTestFixtures.drop(bolt)
