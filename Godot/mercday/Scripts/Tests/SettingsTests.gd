class_name SettingsTests
extends RefCounted
#The settings store: the SettingDefs table, the keyed GameSettings API, the settings file, the bus volumes and the
#DisplayConfig helpers, and the settings window through SettingsDialogCases. Every case reads and writes a scratch
#file under user://test_settings. Run with the settings-tests harness flag.

const DIR: String = "user://test_settings"
const OLD_FILE: String = """[map]

water_quality="low"
quality="medium"
lighting="high"
particles="max"
view_distance="low"
weather="high"

[audio]

ambience_volume=0.8
music_volume=0.6

[extra]

kept=7
"""
const UNBACKED: Array[StringName] = [&"fol_q", &"fol_a", &"fol_d", &"par_q", &"shadow_q", &"reflections", &"atm_i",
	&"post", &"ux_buttons", &"ux_cues", &"ux_money", &"ux_notifications", &"map_guild"]
const ROW_FIELDS: Array[String] = ["key", "tab", "parent", "kind", "section", "cfg_key", "default", "options", "backed",
	"bus"]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var real_path: String = GameSettings.cfg_path
	DirAccess.make_dir_recursive_absolute(DIR)
	_table(res)
	_round_trip(res)
	_parents(res)
	_restore(res)
	_files(res)
	_buses(res)
	_display(res)
	_disabled(res)
	await SettingsDialogCases.run(res, host)
	GameSettings.set_ambience_scale(1.0)
	GameSettings.cfg_path = real_path
	GameSettings.load_settings()
	MapZoomVolume.apply(1.0)
	return TestFixtures.summarize(res, "Settings")


#Points GameSettings at a scratch file holding text (none when text is empty) and loads it.
static func _use(file: String, text: String = "") -> String:
	var path: String = "%s/%s.cfg" % [DIR, file]
	DirAccess.remove_absolute(path)
	if text != "":
		var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	GameSettings.cfg_path = path
	GameSettings.load_settings()
	return path


static func _bus_linear(bus: StringName) -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus)))


static func _keys(rows: Array[Dictionary]) -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Dictionary in rows:
		out.append(r.key)
	return out


static func _table(res: Dictionary) -> void:
	var keys: Dictionary = {}
	var orphans: Array = []
	var no_cfg: Array = []
	var no_bus: Array = []
	var short: Array = []
	for r: Dictionary in SettingDefs.ROWS:
		keys[r.key] = true
		if r.parent != &"" and SettingDefs.row(r.parent).is_empty():
			orphans.append(r.key)
		if r.backed and (r.cfg_key == "" or r.section == ""):
			no_cfg.append(r.key)
		if r.bus != &"" and AudioServer.get_bus_index(r.bus) < 0:
			no_bus.append(r.bus)
		if not r.has_all(ROW_FIELDS):
			short.append(r.key)
	TestFixtures.check(res, "every row key is unique", keys.size() == SettingDefs.ROWS.size(),
		"%d keys, %d rows" % [keys.size(), SettingDefs.ROWS.size()])
	TestFixtures.check(res, "every parent is a row", orphans.is_empty(), str(orphans))
	TestFixtures.check(res, "every backed row has a section and cfg key", no_cfg.is_empty(), str(no_cfg))
	TestFixtures.check(res, "every bus a row names exists", no_bus.is_empty(), str(no_bus))
	TestFixtures.check(res, "every row carries the ten fields", short.is_empty(), str(short))
	var map_kids: Array[StringName] = _keys(SettingDefs.children(&"map"))
	TestFixtures.check(res, "children keep table order",
		map_kids == ([&"terrain", &"water", &"foliage", &"view_distance"] as Array[StringName]), str(map_kids))
	var quality_leaves: Array[StringName] = _keys(SettingDefs.leaves(&"quality"))
	TestFixtures.check(res, "leaves reach the rows with no child",
		quality_leaves.has(&"fol_d") and quality_leaves.has(&"post") and not quality_leaves.has(&"foliage"),
		str(quality_leaves))
	TestFixtures.check(res, "row of a missing key is empty", SettingDefs.row(&"nope").is_empty(), "")
	var tiers: Array = SettingDefs.TIER_OPTIONS.map(func(o: Dictionary) -> StringName: return o.key)
	TestFixtures.check(res, "tier options follow the quality names", tiers == Array(GameSettings.QUALITY_NAMES).map(
		func(n: String) -> StringName: return StringName(n)), str(tiers))
	var unbacked: Array = UNBACKED.filter(func(k: StringName) -> bool: return SettingDefs.row(k).backed)
	TestFixtures.check(res, "rows with no system are unbacked", unbacked.is_empty(), str(unbacked))
	var terrain: Dictionary = SettingDefs.row(&"terrain")
	var mapa: Dictionary = SettingDefs.row(&"mapa")
	TestFixtures.check(res, "old rows keep their file places",
		terrain.section == GameSettings.MAP_SECTION and terrain.cfg_key == GameSettings.QUALITY_KEY
		and mapa.section == GameSettings.AUDIO_SECTION and mapa.cfg_key == GameSettings.AMBIENCE_VOLUME_KEY,
		"%s/%s %s/%s" % [terrain.section, terrain.cfg_key, mapa.section, mapa.cfg_key])
	var old_buses: Array[String] = ["Master", "Sound Effects", "UI", "Music", "Ambience", "Vehicle", "Point of Interest",
		"Land", "Water", "Weather", "Voice", "Background", "Sting"]
	var moved: Array = []
	for i: int in old_buses.size():
		if AudioServer.get_bus_name(i) != old_buses[i]:
			moved.append(i)
	TestFixtures.check(res, "the first 13 buses keep their index", moved.is_empty(), str(moved))
	var guild: int = AudioServer.get_bus_index(&"Guild")
	var cues: int = AudioServer.get_bus_index(&"UI Cues")
	TestFixtures.check(res, "new buses send to their group bus",
		guild > 12 and cues > 12 and AudioServer.get_bus_send(guild) == &"Ambience"
		and AudioServer.get_bus_send(cues) == &"UI", "Guild %d, UI Cues %d" % [guild, cues])


static func _round_trip(res: Dictionary) -> void:
	_use("round_trip", "[map]\n\nquality=\"high\"\n")
	GameSettings.set_value(&"water", &"minimal")
	TestFixtures.check(res, "a level row round trips into its var",
		GameSettings.value(&"water") == &"minimal" and GameSettings.map_water_quality == GameSettings.MapQuality.MINIMAL,
		str(GameSettings.value(&"water")))
	GameSettings.set_value(&"master", 0.25)
	TestFixtures.check(res, "a volume row round trips", is_equal_approx(GameSettings.value(&"master"), 0.25),
		str(GameSettings.value(&"master")))
	GameSettings.set_value(&"display_mode", &"windowed")
	TestFixtures.check(res, "a choice row round trips", GameSettings.value(&"display_mode") == &"windowed",
		str(GameSettings.value(&"display_mode")))
	GameSettings.set_value(&"vsync", false)
	TestFixtures.check(res, "a check row round trips", GameSettings.value(&"vsync") == false,
		str(GameSettings.value(&"vsync")))
	GameSettings.set_value(&"resolution", Vector2i(1280, 720))
	TestFixtures.check(res, "the resolution holds a size", GameSettings.value(&"resolution") == Vector2i(1280, 720),
		str(GameSettings.value(&"resolution")))
	GameSettings.set_value(&"view_distance", &"maximum")
	TestFixtures.check(res, "view distance drives its var",
		GameSettings.map_view_distance == GameSettings.VIEW_DISTANCE_NAMES.find("maximum"), str(GameSettings.map_view_distance))
	var seen: Array = []
	var log_change: Callable = func(key: StringName, v: Variant) -> void: seen.append([key, v])
	GameSettings.setting_changed.connect(log_change)
	GameSettings.set_map_weather(GameSettings.MapQuality.MINIMAL)
	TestFixtures.check(res, "an old setter shows through value and emits once",
		GameSettings.value(&"atm_q") == &"minimal" and seen == [[&"atm_q", &"minimal"]], str(seen))
	seen.clear()
	GameSettings.set_value(&"terrain", &"ultra")
	TestFixtures.check(res, "set_value on an old row emits once",
		GameSettings.map_quality == GameSettings.MapQuality.ULTRA and seen == [[&"terrain", &"ultra"]], str(seen))
	seen.clear()
	GameSettings.set_value(&"master", 0.25)
	TestFixtures.check(res, "an unchanged value emits nothing", seen.is_empty(), str(seen))
	GameSettings.setting_changed.disconnect(log_change)


static func _parents(res: Dictionary) -> void:
	_use("parents")
	var before_view: Variant = GameSettings.value(&"view_distance")
	GameSettings.set_value(&"quality", &"minimal")
	var lows: Array = [&"terrain", &"water", &"par_a", &"light_q", &"atm_q"].filter(
		func(k: StringName) -> bool: return GameSettings.value(k) == &"minimal")
	TestFixtures.check(res, "a parent pick writes every backed leaf", lows.size() == 5, str(lows))
	TestFixtures.check(res, "a parent pick leaves the choice leaf", GameSettings.value(&"view_distance") == before_view,
		str(GameSettings.value(&"view_distance")))
	TestFixtures.check(res, "parent value is the common leaf value", GameSettings.parent_value(&"quality") == &"minimal",
		str(GameSettings.parent_value(&"quality")))
	GameSettings.set_value(&"water", &"average")
	TestFixtures.check(res, "a changed leaf makes its parents custom",
		GameSettings.parent_value(&"quality") == &"custom" and GameSettings.value(&"map") == &"custom", "")
	TestFixtures.check(res, "a parent without the changed leaf stays common",
		GameSettings.parent_value(&"lighting") == &"minimal", str(GameSettings.parent_value(&"lighting")))
	GameSettings.set_value(&"map", &"low")
	TestFixtures.check(res, "a nested parent writes only its own leaves",
		GameSettings.value(&"terrain") == &"low" and GameSettings.value(&"water") == &"low"
		and GameSettings.value(&"atm_q") == &"minimal", "")


static func _restore(res: Dictionary) -> void:
	_use("restore")
	GameSettings.set_value(&"water", &"minimal")
	GameSettings.set_value(&"master", 0.3)
	GameSettings.set_value(&"mus_bg", 0.2)
	var seen: Array = []
	var log_change: Callable = func(key: StringName, _v: Variant) -> void: seen.append(key)
	GameSettings.setting_changed.connect(log_change)
	GameSettings.restore_defaults(&"audio")
	GameSettings.setting_changed.disconnect(log_change)
	TestFixtures.check(res, "restore on one tab resets only that tab",
		is_equal_approx(GameSettings.value(&"master"), 1.0) and is_equal_approx(GameSettings.value(&"mus_bg"), 1.0)
		and GameSettings.value(&"water") == &"minimal", "")
	TestFixtures.check(res, "restore emits once per changed key", seen.size() == 2, str(seen))
	GameSettings.restore_defaults()
	TestFixtures.check(res, "restore of every tab resets the rest", GameSettings.value(&"water") == &"average",
		str(GameSettings.value(&"water")))
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(GameSettings.cfg_path)
	TestFixtures.check(res, "restore saves", cfg.get_value("map", "water_quality", "") == "average",
		str(cfg.get_value("map", "water_quality", "")))
	_use("defaults")
	TestFixtures.check(res, "a fresh profile reads every backed row default", _off_default().is_empty(),
		str(_off_default()))
	GameSettings.set_value(&"view_distance", &"maximum")
	GameSettings.set_value(&"light_q", &"minimal")
	GameSettings.set_value(&"display_mode", &"borderless")
	GameSettings.set_value(&"mapa", 0.9)
	GameSettings.restore_defaults()
	TestFixtures.check(res, "restore leaves every backed row at its default", _off_default().is_empty(),
		str(_off_default()))


#The backed rows whose stored value differs from the row default.
static func _off_default() -> Array[StringName]:
	var out: Array[StringName] = []
	for def: Dictionary in SettingDefs.ROWS:
		if not def.backed:
			continue
		var v: Variant = GameSettings.value(def.key)
		var same: bool = is_equal_approx(float(v), float(def.default)) if def.kind == &"volume" else v == def.default
		if not same:
			out.append(def.key)
	return out


static func _files(res: Dictionary) -> void:
	var path: String = _use("cfg_round_trip")
	GameSettings.set_value(&"master", 0.4)
	GameSettings.set_value(&"resolution", Vector2i(1600, 900))
	GameSettings.set_value(&"display_mode", &"fullscreen")
	GameSettings.set_value(&"master", 1.0, false)
	GameSettings.load_settings()
	TestFixtures.check(res, "a saved volume loads back", is_equal_approx(GameSettings.value(&"master"), 0.4),
		str(GameSettings.value(&"master")))
	TestFixtures.check(res, "a saved size loads back", GameSettings.value(&"resolution") == Vector2i(1600, 900),
		str(GameSettings.value(&"resolution")))
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	TestFixtures.check(res, "a choice is written as plain text",
		typeof(cfg.get_value("display", "display_mode")) == TYPE_STRING and GameSettings.value(&"display_mode") == &"fullscreen",
		str(cfg.get_value("display", "display_mode")))
	_use("old_file", OLD_FILE)
	TestFixtures.check(res, "an old file loads its eight keys",
		GameSettings.value(&"water") == &"minimal" and GameSettings.value(&"terrain") == &"low"
		and GameSettings.value(&"par_a") == &"ultra" and GameSettings.value(&"view_distance") == &"low"
		and is_equal_approx(GameSettings.ambience_volume, 0.8) and is_equal_approx(GameSettings.music_volume, 0.6), "")
	TestFixtures.check(res, "a missing volume key in a file reads full",
		is_equal_approx(GameSettings.value(&"master"), 1.0) and is_equal_approx(GameSettings.value(&"ux"), 1.0),
		"%s %s" % [GameSettings.value(&"master"), GameSettings.value(&"ux")])
	TestFixtures.check(res, "a missing other key reads its default",
		GameSettings.value(&"display_mode") == &"borderless" and GameSettings.value(&"vsync") == true
		and GameSettings.value(&"language") == &"en", "")
	GameSettings.set_value(&"ux", 0.7)
	cfg = ConfigFile.new()
	cfg.load(GameSettings.cfg_path)
	TestFixtures.check(res, "an unknown section survives a save", cfg.get_value("extra", "kept", 0) == 7,
		str(cfg.get_value("extra", "kept", 0)))
	TestFixtures.check(res, "old keys keep their form after a save",
		cfg.get_value("map", "quality", "") == "low" and is_equal_approx(cfg.get_value("audio", "ambience_volume", 0.0), 0.8),
		"")
	_use("fresh")
	TestFixtures.check(res, "a first launch seeds the groups at half",
		is_equal_approx(GameSettings.value(&"ux"), 0.5) and is_equal_approx(GameSettings.value(&"mapa"), 0.5)
		and is_equal_approx(GameSettings.value(&"music"), 0.5) and is_equal_approx(GameSettings.value(&"master"), 1.0)
		and is_equal_approx(GameSettings.value(&"map_world"), 1.0), "")
	TestFixtures.check(res, "a first launch writes no file", not FileAccess.file_exists(GameSettings.cfg_path), "")


static func _buses(res: Dictionary) -> void:
	_use("buses", OLD_FILE)
	GameSettings.set_value(&"music", 0.5)
	GameSettings.set_value(&"mapa", 0.4)
	TestFixtures.check(res, "the Music bus plays the stored value", is_equal_approx(_bus_linear(&"Music"), 0.5),
		str(_bus_linear(&"Music")))
	TestFixtures.check(res, "the Ambience bus plays the stored value", is_equal_approx(_bus_linear(&"Ambience"), 0.4),
		str(_bus_linear(&"Ambience")))
	GameSettings.set_value(&"ux", 1.0)
	var ui_db: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"UI"))
	GameSettings.set_value(&"ux", 0.5)
	var ui_half: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"UI"))
	TestFixtures.check(res, "the UI bus keeps its layout level under the volume",
		is_equal_approx(ui_db, -6.0) and is_equal_approx(ui_half, -6.0 + linear_to_db(0.5)), "%.2f %.2f" % [ui_db, ui_half])
	GameSettings.set_value(&"mus_bg", 0.25)
	TestFixtures.check(res, "a leaf off the zoom buses sets its own bus", is_equal_approx(_bus_linear(&"Background"), 0.25),
		str(_bus_linear(&"Background")))
	GameSettings.set_ambience_scale(0.5)
	TestFixtures.check(res, "the ambience scale halves the Ambience bus", is_equal_approx(_bus_linear(&"Ambience"), 0.2),
		str(_bus_linear(&"Ambience")))
	GameSettings.set_value(&"mapa", 0.8)
	TestFixtures.check(res, "the ambience scale survives a volume change",
		is_equal_approx(_bus_linear(&"Ambience"), 0.4) and is_equal_approx(GameSettings.value(&"mapa"), 0.8),
		str(_bus_linear(&"Ambience")))
	var text: String = FileAccess.get_file_as_string(GameSettings.cfg_path)
	TestFixtures.check(res, "the ambience scale is never stored",
		not text.contains("scale") and text.contains("ambience_volume=0.8"), "")
	GameSettings.set_ambience_scale(1.0)
	TestFixtures.check(res, "scale 1.0 gives the stored value back", is_equal_approx(_bus_linear(&"Ambience"), 0.8),
		str(_bus_linear(&"Ambience")))
	GameSettings.set_value(&"master", 0.5)
	GameSettings.set_value(&"map_vehicles", 0.5)
	TestFixtures.check(res, "effective volume is master x group x leaf",
		is_equal_approx(GameSettings.effective_volume(&"map_vehicles"), 0.5 * 0.8 * 0.5)
		and is_equal_approx(GameSettings.effective_volume(&"master"), 0.5), str(GameSettings.effective_volume(&"map_vehicles")))
	MapZoomVolume.apply(1.0)
	var trim: float = db_to_linear(MapZoomVolume.trim_db(&"Vehicle"))
	TestFixtures.check(res, "the zoom volume takes the leaf gain", is_equal_approx(MapZoomVolume.applied(&"Vehicle"), 0.5 * trim),
		"%.3f of %.3f" % [MapZoomVolume.applied(&"Vehicle"), trim])
	MapZoomVolume.apply(0.5)
	GameSettings.set_value(&"map_vehicles", 1.0)
	TestFixtures.check(res, "a leaf change re-applies the last zoom gain",
		is_equal_approx(MapZoomVolume.applied(&"Vehicle"), 0.5 * trim), str(MapZoomVolume.applied(&"Vehicle")))
	TestFixtures.check(res, "a bus with no row has gain 1", is_equal_approx(GameSettings.bus_gain(&"Water"), 1.0)
		and is_equal_approx(GameSettings.bus_gain(&"Guild"), 1.0), "")
	MapZoomVolume.apply(1.0)


static func _display(res: Dictionary) -> void:
	TestFixtures.check(res, "suites run on the headless display", DisplayConfig.headless(), DisplayServer.get_name())
	TestFixtures.check(res, "monitors and sizes are empty headless",
		DisplayConfig.monitors().is_empty() and DisplayConfig.sizes_for(0).is_empty(), "")
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	DisplayConfig.apply(0, Vector2i(1280, 720), &"fullscreen", false)
	TestFixtures.check(res, "apply does nothing headless", DisplayServer.window_get_mode() == mode, str(mode))
	var clamps: Array = [[Vector2i.ZERO, Vector2i(640, 360)], [Vector2i(0, 900), Vector2i(640, 360)],
		[Vector2i(100, 100), Vector2i(640, 360)], [Vector2i(1920, 200), Vector2i(1920, 360)],
		[Vector2i(1600, 900), Vector2i(1600, 900)]]
	var bad: Array = clamps.filter(func(c: Array) -> bool: return DisplayConfig.clamp_size(c[0], 0) != c[1])
	TestFixtures.check(res, "clamp_size table", bad.is_empty(), str(bad))
	var parses: Array = [["1920x1080", Vector2i(1920, 1080)], ["1920X1080", Vector2i(1920, 1080)],
		["1920,1080", Vector2i(1920, 1080)], ["1920 1080", Vector2i(1920, 1080)], [" 800 x 600 ", Vector2i(800, 600)],
		["", Vector2i(640, 360)], ["wide", Vector2i(640, 360)], ["1920", Vector2i(640, 360)],
		["19.5x10", Vector2i(640, 360)]]
	var wrong: Array = parses.filter(func(p: Array) -> bool: return DisplayConfig.parse_size(p[0]) != p[1])
	TestFixtures.check(res, "parse_size table", wrong.is_empty(), str(wrong))


static func _disabled(res: Dictionary) -> void:
	_use("disabled")
	GameSettings.set_value(&"language", &"de")
	GameSettings.set_value(&"par_a", &"none")
	GameSettings.set_value(&"fol_q", &"minimal")
	GameSettings.set_value(&"display_mode", &"tiny")
	TestFixtures.check(res, "a disabled option is never picked",
		GameSettings.value(&"language") == &"en" and GameSettings.value(&"par_a") == &"low", "")
	TestFixtures.check(res, "an unbacked row keeps its default", GameSettings.value(&"fol_q") == &"average",
		str(GameSettings.value(&"fol_q")))
	TestFixtures.check(res, "a value outside the options is ignored", GameSettings.value(&"display_mode") == &"borderless",
		str(GameSettings.value(&"display_mode")))
	TestFixtures.check(res, "ignored picks write no file", not FileAccess.file_exists(GameSettings.cfg_path), "")
	GameSettings.set_value(&"display_mode", &"windowed")
	var text: String = FileAccess.get_file_as_string(GameSettings.cfg_path)
	TestFixtures.check(res, "disabled and unbacked values are absent from the file",
		not text.contains("\"de\"") and not text.contains("none") and not text.contains("fol_q"), "")
