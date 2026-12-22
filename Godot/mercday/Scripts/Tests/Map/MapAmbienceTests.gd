class_name MapAmbienceTests extends RefCounted
#Map ambience: table load and files, classing at fixed image points and by a volcano, row precedence, the city volume
#curve, loop seams, the zoom volume and the stream loader; MapAmbienceClimateTests, MapAmbienceVoiceTests,
#MapAmbienceEmitterTests, MapAmbienceStackTests, MapAmbiencePoiTests, MapAmbienceWorldTests and MapAmbiencePauseTests.
#Run: godot --headless --path . -- --map-ambience-tests

const EPS: float = 0.01
const SNOUT: String = "poi_snout_of_revansa"
const SNOUT_AT: Vector2 = Vector2(2132, 1357)
const SHADETRAIL: String = "poi_shadetrail"
const SHADETRAIL_AT: Vector2 = Vector2(3781, 2051)
const MARSH_AT: Vector2 = Vector2(2176, 1044)
#[label, image point, expected class]
const POINTS: Array = [
	["Halen Ocean", Vector2(4575, 2475), "sea"],
	["Marric Sea", Vector2(847, 2367), "sea"],
	["Gledd Sea shore", Vector2(2250, 400), "coast"],
	["Faisal's Eye", Vector2(2529, 1535), "lake"],
	["Sidaras Lake shore", Vector2(3600, 1400), "lakeside"],
	["Corru River", Vector2(2147, 1731), "river"],
	["Lugnaf Boreal", Vector2(4500, 800), "forest"],
	["Molbroto Tundra", Vector2(3100, 800), "snow"],
	["Batalkan", Vector2(1273, 677), "mountain"],
	["Okun", Vector2(1088, 870), "city"],
]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var table: MapAmbienceTable = MapAmbienceTable.load_default()
	_case_table(res, table)
	_case_rows(res, table)
	_case_neutral(res)
	_case_classing(res)
	_case_precedence(res, table)
	_case_city_volume(res)
	_case_loop_seams(res, table)
	var amb: MapAmbience = MapAmbience.new()
	amb.table = table
	host.add_child(amb)
	_case_zoom_volume(res, amb)
	amb.queue_free()
	MapAmbienceClimateTests.run(res, table)
	MapAmbienceVoiceTests.run(res, host, table)
	MapAmbienceEmitterTests.run(res, table)
	MapAmbienceStackTests.run(res, host, table)
	MapAmbiencePoiTests.run(res)
	MapAmbienceWorldTests.run(res, host, table)
	MapAmbiencePauseTests.run(res, host, table)
	_case_warm(res)
	return TestFixtures.summarize(res, "MAP AMBIENCE")


static func _case_table(res: Dictionary, table: MapAmbienceTable) -> void:
	TestFixtures.check(res, "MapAmbience.tsv loads without errors", table.errors.is_empty() and not table.rows.is_empty(),
		"; ".join(table.errors))
	var missing: Array[String] = []
	for path: String in table.paths():
		if not ResourceLoader.exists(path):
			missing.append(path.get_file())
	TestFixtures.check(res, "every ambience file exists", missing.is_empty(),
		TestFixtures.detail(missing, table.paths().size(), "files"))
	var no_generic: Array[String] = []
	for cls: String in table.classes():
		if not _has_generic(table, cls):
			no_generic.append(cls)
	TestFixtures.check(res, "every class has a generic row", no_generic.is_empty(),
		TestFixtures.detail(no_generic, table.classes().size(), "classes"))
	var no_loop: Array[String] = []
	for path: String in table.paths():
		var stream: AudioStreamOggVorbis = load(path) as AudioStreamOggVorbis if ResourceLoader.exists(path) else null
		if stream == null or not stream.loop:
			no_loop.append(path.get_file())
	TestFixtures.check(res, "ambience files import as looping ogg", no_loop.is_empty(),
		TestFixtures.detail(no_loop, table.paths().size(), "files"))


#Header columns, the marsh, Shadetrail and warm night prairie rows.
static func _case_rows(res: Dictionary, table: MapAmbienceTable) -> void:
	var raw: Array[Dictionary] = TsvReader.load_header_rows(MapAmbienceTable.TSV_PATH)
	var cols: Array = raw[0].keys() if not raw.is_empty() else []
	TestFixtures.check(res, "MapAmbience.tsv carries no Specific column", not raw.is_empty() and not cols.has("Specific"),
		str(cols))
	var got: Array[String] = []
	for q: Array in [["marsh", false, &""], ["marsh", true, &""], ["", false, MapAudioBuses.POI],
			["", true, MapAudioBuses.POI], ["prairie", true, &""], ["default", true, &""]]:
		var places: PackedStringArray = PackedStringArray([SHADETRAIL]) if String(q[0]).is_empty() else PackedStringArray()
		got.append(_files(table.pick(q[0], 0, places, q[1], q[2], false)))
	var night: String = "SFX_Prairie-Loop2.ogg,SFX_Prairie-Loop3.ogg"
	var want: Array[String] = ["SFX_Marsh-Day.ogg,SFX_Marsh-Day2.ogg",
		"SFX_Marsh-Night.ogg,SFX_Marsh-Night2.ogg,SFX_Marsh-Night3.ogg", "SFX_ShadetrailDay.ogg", "SFX_ShadetrailNight.ogg",
		night, night]
	TestFixtures.check(res, "marsh, Shadetrail and warm night prairie and default rows play their files", got == want,
		str(got))
	var day: String = _files(table.pick("prairie", 0, PackedStringArray(), false, &"", false))
	var cold: String = _files(table.pick("prairie", 0, PackedStringArray(), true, &"", true))
	TestFixtures.check(res, "the warm night prairie row keeps off warm days and snowy nights",
		day == "SFX_Prairie-Loop.ogg" and not cold.contains("SFX_Prairie-Loop2"), "day %s cold night %s" % [day, cold])


#The neutral table reads Category, Night, Climate, Nation, File, Volume dB and Creature only, and picks by night and
#climate.
static func _case_neutral(res: Dictionary) -> void:
	var raw: Array[Dictionary] = TsvReader.load_header_rows(MapAmbienceNeutralTable.TSV_PATH)
	var cols: Array = raw[0].keys() if not raw.is_empty() else []
	var extra: Array = []
	for k: Variant in cols:
		if not String(k).begins_with("_") and not ["Category", "Night", "Climate", "Nation", "File", "Volume dB",
				"Creature"].has(k):
			extra.append(k)
	var n: MapAmbienceNeutralTable = MapAmbienceNeutralTable.shared()
	TestFixtures.check(res, "MapAmbienceNeutral.tsv loads with only its seven columns", n.errors.is_empty()
		and not n.rows.is_empty() and extra.is_empty(), "%s %s" % [str(n.errors), str(extra)])
	var picks: Array[String] = []
	for q: Array in [[false, false], [true, false], [false, true], [true, true]]:
		picks.append(_files(n.pick(MapAudioBuses.LAND, 0, q[0], q[1])))
	var want: Array[String] = ["SFX_Forest-Wind-Day.ogg", "SFX_Windstorm-Light.ogg", "SFX_Snowy-Plain-Wind_2.ogg",
		"SFX_Snowy-Plain-Wind_2.ogg"]
	TestFixtures.check(res, "the neutral Land loop by warm day, warm night and snow", picks == want, str(picks))


static func _files(rows: Array[Dictionary]) -> String:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		out.append(String(row["path"]).get_file())
	return ",".join(out)


static func _has_generic(table: MapAmbienceTable, cls: String) -> bool:
	for row: Dictionary in table.rows:
		if row["class"] == cls and int(row["nation"]) == 0 and String(row["place"]).is_empty():
			return true
	return false


static func _case_classing(res: Dictionary) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "classing at fixed points", "no map bake")
		return
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var bad: Array[String] = []
	for entry: Array in POINTS:
		var got: Dictionary = c.classify(entry[1])
		if got["class"] != entry[2]:
			bad.append("%s %s got %s" % [entry[0], str(entry[1]), got["class"]])
	TestFixtures.check(res, "classing at fixed image points", bad.is_empty(), TestFixtures.detail(bad, POINTS.size(), "points"))
	var near: Dictionary = c.classify(SNOUT_AT)
	TestFixtures.check(res, "a point by the Snout of Revansa carries the volcano place", Array(near["places"]).has(SNOUT),
		str(near))
	var shade: Dictionary = c.classify(SHADETRAIL_AT)
	var marsh: Dictionary = c.classify(MARSH_AT)
	TestFixtures.check(res, "a point inside the Shadetrail mist carries its place, and marsh ground classes as marsh",
		Array(shade["places"]).has(SHADETRAIL) and marsh["class"] == "marsh", "%s %s" % [str(shade), str(marsh)])
	_case_settlement_rows(res, c)


#Every settlement plays its own class or settlement row, also inside regions that carry a place row.
static func _case_settlement_rows(res: Dictionary, c: MapAmbienceClassifier) -> void:
	var table: MapAmbienceTable = MapAmbienceTable.load_default()
	var settlements: MapSettlements = MapSettlements.load_default()
	var bad: Array[String] = []
	var n: int = 0
	for i: int in settlements.count():
		var rec: Dictionary = settlements.record(i)
		if not MapAmbienceClassifier.SETTLE_KIND.has(String(rec.get("kind", ""))):
			continue
		n += 1
		var id: String = String(rec.get("id", "")).to_lower()
		var got: Dictionary = c.classify(Vector2(float(rec.get("x", 0)), float(rec.get("z", 0))))
		for night: bool in [false, true]:
			for row: Dictionary in table.pick(got["class"], got["nation"], got["places"], night):
				if String(row["class"]).is_empty() and String(row["place"]) != id:
					bad.append("%s %s plays %s" % [id, got["class"], String(row["path"]).get_file()])
	TestFixtures.check(res, "settlement classes win over region place rows", n > 0 and bad.is_empty(),
		TestFixtures.detail(bad, n, "settlements"))


static func _file_of(rows: Array[Dictionary]) -> String:
	var files: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		files.append(String(row["path"]).get_file())
	files.sort()
	return ",".join(files)


static func _case_precedence(res: Dictionary, table: MapAmbienceTable) -> void:
	var none: PackedStringArray = PackedStringArray()
	var copari: int = MapAmbienceTable.nation_id("Copari")
	var kathaya: int = MapAmbienceTable.nation_id("Kathaya")
	var got: String = _file_of(table.pick("city", copari, none, false))
	TestFixtures.check(res, "a nation row beats the generic row", got == "SFX_Coparian-City-Loop.ogg", got)
	got = _file_of(table.pick("city", kathaya, none, false))
	TestFixtures.check(res, "a nation without a row plays the generic row",
		got == "SFX_Buern_Rossade_Vaernebo-City-Loop.ogg", got)
	got = _file_of(table.pick("sea", 0, PackedStringArray(["rossian_channel"]), true))
	TestFixtures.check(res, "a place row beats class and night rows", got == "SFX_Rossian-Channel-Loop.ogg", got)
	got = _file_of(table.pick("coast", 0, none, true))
	TestFixtures.check(res, "a night row beats the day rows at night", got == "SFX_Seaside-Night-Loop.ogg", got)
	got = _file_of(table.pick("coast", 0, none, false))
	TestFixtures.check(res, "equal day rows are alternates", got == "SFX_Seaside-Loop.ogg,SFX_Seaside-Loop_02.ogg", got)
	got = _file_of(table.pick("river_forest", 0, none, false))
	TestFixtures.check(res, "a sub class plays its own row", got == "SFX_River-Forest-Loop_01.ogg", got)
	got = _file_of(table.pick("lakeside", 0, PackedStringArray(["sidaras_lake"]), false))
	TestFixtures.check(res, "lakeside plays its own row", got == "SFX_Lakeside-Loop.ogg", got)
	got = _file_of(table.pick("nowhere", 0, none, false))
	TestFixtures.check(res, "an unknown class falls back to the default row", got == "SFX_Prairie-Loop.ogg", got)
	var cyfrolaef: int = MapAmbienceTable.nation_id("Cyfrolaef")
	got = _file_of(table.pick("forest", cyfrolaef, none, true))
	TestFixtures.check(res, "Cyfrolaef nights play the two night loops as alternates",
		got == "SFX_Cyfrolaef-Ambience-Night-Loop.ogg,SFX_Cyfrolaef-Ambience-Night-Loop2.ogg", got)
	got = _file_of(table.pick("mountain", cyfrolaef, PackedStringArray([SNOUT]), true))
	TestFixtures.check(res, "the Snout of Revansa plays its two loops as alternates",
		got == "SFX_Snout-of-Revansa.ogg,SFX_Snout-of-Revansa2.ogg", got)
	var bad: MapAmbienceTable = MapAmbienceTable.from_rows([{"Class": "", "Place": "", "File": "a.ogg", "_row": 2},
		{"Class": "sea", "Nation": "Atlantis", "File": "b.ogg", "_row": 3},
		{"Class": "sea", "Night": "Dusk", "File": "c.ogg", "_row": 4}])
	TestFixtures.check(res, "bad rows report their line", bad.errors.size() == 3 and bad.rows.is_empty(), str(bad.errors))


static func _case_city_volume(res: Dictionary) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var full: int = int(t.city_full_buildings)
	TestFixtures.check(res, "the quiet zoom and the farthest zoom are silent even centred and hovered",
		is_zero_approx(MapCityVolume.shape(t.city_quiet_zoom, 0.0, 0.0, true))
		and is_zero_approx(MapCityVolume.shape(0.0, 0.0, 0.0, true)), str(MapCityVolume.shape(0.0, 0.0, 0.0, true)))
	var tuned: MapAmbienceTuning = MapAmbienceTuning.from_rows([{"Key": "City Floor", "Value": "0.2"},
		{"Key": "City Centre Views", "Value": "0.5"}, {"Key": "City Mouse Views", "Value": "0.1"},
		{"Key": "City Centre Weight", "Value": "0.6"}, {"Key": "City Near Power", "Value": "3"},
		{"Key": "Zoom Floor", "Value": "0.25"}, {"Key": "City Full Buildings", "Value": "90"},
		{"Key": "Glide Hold Sec", "Value": "1.5"}])
	TestFixtures.check(res, "the city, zoom and glide hold values read from the tuning sheet",
		tuned.errors.is_empty() and is_equal_approx(tuned.city_floor, 0.2) and is_equal_approx(tuned.city_centre_views, 0.5)
		and is_equal_approx(tuned.city_mouse_views, 0.1) and is_equal_approx(tuned.city_centre_weight, 0.6)
		and is_equal_approx(tuned.city_near_power, 3.0) and is_equal_approx(tuned.zoom_floor, 0.25)
		and is_equal_approx(tuned.city_full_buildings, 90.0) and is_equal_approx(tuned.glide_hold_sec, 1.5)
		and is_equal_approx(MapZoomVolume.gain(0.0), t.zoom_floor),
		str(tuned.errors))
	var top: float = MapCityVolume.gain(full, 1.0, 0.0, 0.0, true)
	var off: float = MapCityVolume.gain(full, 1.0, 1.0, 1.0, false)
	var centred: float = MapCityVolume.gain(full, 1.0, 0.0, 1.0, false)
	var half: float = MapCityVolume.gain(full, 0.75, 0.0, 0.0, true)
	TestFixtures.check(res, "full only zoomed in, centred and hovered; off-centre unhovered plays at the floor",
		is_equal_approx(top, 1.0) and is_equal_approx(off, t.city_floor) and centred < 0.5 and centred > off
		and half < 0.5, "top %.3f off %.3f centred %.3f half zoom %.3f" % [top, off, centred, half])
	var zoom_up: bool = true
	var near_up: bool = true
	for hovered: bool in [false, true]:
		var prev: float = -1.0
		for i: int in 21:
			var g: float = MapCityVolume.gain(80, float(i) / 20.0, 0.1, 0.05, hovered)
			zoom_up = zoom_up and g >= prev
			prev = g
	var prev_n: float = 2.0
	for i: int in 21:
		var g: float = MapCityVolume.gain(80, 1.0, float(i) / 20.0, float(i) / 40.0, false)
		near_up = near_up and g <= prev_n
		prev_n = g
	var size_up: bool = true
	var prev_s: float = -1.0
	for b: int in range(0, 301, 5):
		var g: float = MapCityVolume.gain(b, 0.9, 0.0, 0.0, true)
		size_up = size_up and g >= prev_s
		prev_s = g
	TestFixtures.check(res, "gain never falls as zoom, size or nearness grow, and larger cities are louder",
		zoom_up and near_up and size_up and MapCityVolume.gain(150, 0.9, 0.0, 0.0, false)
		> MapCityVolume.gain(10, 0.9, 0.0, 0.0, false), "zoom %s near %s size %s" % [zoom_up, near_up, size_up])


#Every MapLoopSeams file that exists starts at or past its head and at least the lead plus its tail before its end.
static func _case_loop_seams(res: Dictionary, table: MapAmbienceTable) -> void:
	var lead: float = MapAmbienceTuning.shared().wrap_fade_sec + MapAmbience.sample_sec() + MapAmbience.WRAP_SLACK_SEC
	var dirs: Dictionary = {}
	for path: String in table.paths():
		dirs[path.get_base_dir()] = true
	dirs["res://Sound/SFX/Map/Ambience"] = true
	var bad: Array[String] = []
	var found: int = 0
	var seams: Dictionary = MapLoopSeams.seams()
	for file: String in seams:
		for dir: String in dirs:
			var path: String = dir.path_join(file)
			if not ResourceLoader.exists(path):
				continue
			found += 1
			var length: float = (load(path) as AudioStream).get_length()
			var s: Vector2 = seams[file]
			for u: float in [0.0, 0.37, 1.0]:
				var at: float = MapLoopSeams.start_at(path, length, lead, u)
				if at < s.x - 0.001 or at > length - s.y - lead + 0.001:
					bad.append("%s u %s at %s of %s" % [file, u, at, length])
	var plain: float = MapLoopSeams.start_at("res://x/SFX_Unlisted.ogg", 10.0, 1.0, 0.5)
	TestFixtures.check(res, "listed loops start inside head to wrap point, unlisted loops anywhere", found > 0
		and bad.is_empty() and is_equal_approx(plain, 5.0) and not MapLoopSeams.wraps("res://x/a.ogg", 9.9, 10.0, 1.0)
		and MapLoopSeams.errors().is_empty() and seams.size() >= 20, "found %d bad %s errors %s" % [found, bad,
		MapLoopSeams.errors()])



#The map zoom volume is 0.5 fully out, 1 fully in and smooth between, set once on the map sound buses only.
static func _case_zoom_volume(res: Dictionary, amb: MapAmbience) -> void:
	var smooth: bool = true
	var prev: float = MapZoomVolume.gain(0.0)
	for k: int in range(1, 101):
		var g: float = MapZoomVolume.gain(k / 100.0)
		smooth = smooth and g >= prev and g - prev <= 0.02
		prev = g
	TestFixtures.check(res, "map zoom volume is 0.5 fully out, 1.0 fully in and smooth between",
		is_equal_approx(MapZoomVolume.gain(0.0), 0.5) and is_equal_approx(MapZoomVolume.gain(1.0), 1.0)
		and is_equal_approx(MapZoomVolume.gain(0.5), 0.75) and smooth, "mid %s" % MapZoomVolume.gain(0.5))
	var parents: Array[float] = [MapZoomVolume.applied(&"Ambience"), MapZoomVolume.applied(&"Music")]
	amb.ease_zoom_volume(MapZoomVolume.gain(0.0))
	amb.advance(MapAmbience.sample_sec() + 0.01)
	var out: bool = MapZoomVolume.BUSES.all(func(b: StringName) -> bool:
		return is_equal_approx(MapZoomVolume.applied(b), 0.5 * db_to_linear(MapZoomVolume.trim_db(b))))
	amb.ease_zoom_volume(1.0)
	amb.advance(MapAmbience.sample_sec() * 0.5)
	var mid: float = MapZoomVolume.applied(MapAudioBuses.STING)
	amb.advance(MapAmbience.sample_sec() * 0.5 + 0.01)
	var back: bool = MapZoomVolume.BUSES.all(func(b: StringName) -> bool:
		return is_equal_approx(MapZoomVolume.applied(b), db_to_linear(MapZoomVolume.trim_db(b))))
	var weather: Dictionary = load("res://Scripts/Map/View/MapWeatherSound.gd").get_script_constant_map()
	var once: bool = not weather.has("ZOOM_FLOOR") \
		and is_equal_approx(MapZoomVolume.applied(&"Ambience"), parents[0]) \
		and is_equal_approx(MapZoomVolume.applied(&"Music"), parents[1])
	TestFixtures.check(res, "zoom volume eases the map buses to 0.5 and back with no second zoom gain stacked",
		out and mid > 0.5 and mid < 1.0 and back and once, "out %s mid %s back %s once %s" % [out, mid, back, once])



#A loop stream requested on the loader thread and then loaded at once is held with no load pending.
static func _case_warm(res: Dictionary) -> void:
	var path: String = "res://Sound/SFX/Map/Ambience/SFX_Windstorm2.ogg"
	var warm: MapAmbienceWarm = MapAmbienceWarm.new()
	warm.request(PackedStringArray([path]))
	var now: AudioStream = load(path) as AudioStream
	var got: AudioStream = warm.stream_of(path)
	TestFixtures.check(res, "a requested loop stream loaded at once is held with no load pending",
		now != null and got != null and warm.pending() == 0 and not warm.failed(path) and warm.loaded() == 1,
		"got %s pending %d failed %s" % [got != null, warm.pending(), warm.failed(path)])

