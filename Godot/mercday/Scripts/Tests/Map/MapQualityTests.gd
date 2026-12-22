class_name MapQualityTests extends RefCounted
#Map quality: scale table, sizes, fill, native px ratio, GameSettings round trips, tier format migration and signal,
#MapView apply, filter, gate.
#Run: godot --headless --path . -- --map-quality-tests

const TEST_CFG: String = "user://test_settings.cfg"
const BAND: Vector2 = Vector2(1280.0, 644.0)
const Settings := preload("res://Scripts/Autoloads/GameSettings.gd")
const MINIMAL: int = Settings.MapQuality.MINIMAL
const LOW: int = Settings.MapQuality.LOW
const AVERAGE: int = Settings.MapQuality.AVERAGE
const HIGH: int = Settings.MapQuality.HIGH
const ULTRA: int = Settings.MapQuality.ULTRA


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_factor(res)
	_case_size(res)
	_case_fill(res)
	_case_ratio(res)
	var saved_path: String = GameSettings.cfg_path
	var saved_w: int = GameSettings.map_water_quality
	var saved_q: int = GameSettings.map_quality
	var saved_l: int = GameSettings.map_light_quality
	var saved_p: int = GameSettings.map_particles
	var saved_v: int = GameSettings.map_view_distance
	var saved_wt: int = GameSettings.map_weather
	_case_round_trip(res)
	_case_migration(res)
	_case_signal(res)
	GameSettings.set_map_weather(saved_wt, false)
	GameSettings.cfg_path = saved_path
	GameSettings.set_map_water_quality(saved_w, false)
	GameSettings.set_map_quality(saved_q, false)
	GameSettings.set_map_light_quality(saved_l, false)
	GameSettings.set_map_particles(saved_p, false)
	GameSettings.set_map_view_distance(saved_v, false)
	await _case_view(res, host)
	await MapViewDistanceCases.run_all(res, host)
	return TestFixtures.summarize(res, "MAP QUALITY")


static func _case_factor(res: Dictionary) -> void:
	var got: Array = [
		MapRenderScale.factor(MINIMAL, 1.0), MapRenderScale.factor(LOW, 1.0), MapRenderScale.factor(AVERAGE, 1.0),
		MapRenderScale.factor(HIGH, 2.0), MapRenderScale.factor(HIGH, 0.5), MapRenderScale.factor(ULTRA, 2.0),
		MapRenderScale.factor(ULTRA, 0.5)]
	var want: Array = [0.5, 0.7, 1.0, 1.5, 1.0, 2.0, 1.0]
	var ok: bool = true
	for i: int in want.size():
		ok = ok and is_equal_approx(float(got[i]), float(want[i]))
	TestFixtures.check(res, "factor table", ok, str(got))


static func _case_size(res: Dictionary) -> void:
	var got: Array = []
	for f: float in [0.5, 0.7, 1.0, MapRenderScale.factor(ULTRA, 2.0)]:
		got.append(MapRenderScale.viewport_size(BAND, f))
	var want: Array = [Vector2i(640, 322), Vector2i(896, 451), Vector2i(1280, 644), Vector2i(2560, 1288)]
	TestFixtures.check(res, "viewport sizes for a 1280x644 band", got == want, str(got))


static func _case_fill(res: Dictionary) -> void:
	var bad: Array[String] = []
	for q: int in Settings.MapQuality.values():
		var vp: Vector2i = MapRenderScale.viewport_size(BAND, MapRenderScale.factor(q, 2.0))
		var drawn: Vector2 = MapRenderScale.container_scale(BAND, vp) * Vector2(vp)
		if absf(drawn.x - BAND.x) > 0.5 or absf(drawn.y - BAND.y) > 0.5:
			bad.append("%d %s" % [q, drawn])
	TestFixtures.check(res, "container scale times viewport fills the band", bad.is_empty(), str(bad))


static func _case_ratio(res: Dictionary) -> void:
	var rows: Array = [[1.0, MINIMAL, true], [1.0, LOW, false], [1.5, MINIMAL, true], [1.5, AVERAGE, false], [2.0, HIGH, false],
		[2.0, ULTRA, true]]
	var bad: Array[String] = []
	for row: Array in rows:
		var ws: float = float(row[0])
		var r: float = ws / MapRenderScale.factor(int(row[1]), ws)
		if MapRenderScale.is_integer_ratio(r) != bool(row[2]):
			bad.append("ws %s q %d ratio %s" % [ws, int(row[1]), r])
	TestFixtures.check(res, "native px ratio integer table", bad.is_empty(), str(bad))


static func _case_round_trip(res: Dictionary) -> void:
	GameSettings.cfg_path = TEST_CFG
	GameSettings.set_map_water_quality(LOW, false)
	GameSettings.set_map_quality(MINIMAL, false)
	GameSettings.set_map_light_quality(ULTRA, false)
	GameSettings.set_map_particles(HIGH)
	GameSettings.set_map_water_quality(AVERAGE, false)
	GameSettings.set_map_quality(ULTRA, false)
	GameSettings.set_map_light_quality(MINIMAL, false)
	GameSettings.set_map_particles(MINIMAL, false)
	GameSettings.load_settings()
	var got: Array = [GameSettings.map_water_quality, GameSettings.map_quality, GameSettings.map_light_quality,
		GameSettings.map_particles]
	TestFixtures.check(res, "water, map, lighting and particles load back", got == [LOW, MINIMAL, ULTRA, HIGH], str(got))
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(GameSettings.MAP_SECTION, GameSettings.QUALITY_KEY, "extreme")
	cfg.set_value(GameSettings.MAP_SECTION, GameSettings.LIGHT_QUALITY_KEY, "extreme")
	cfg.set_value(GameSettings.MAP_SECTION, Settings.TIER_FORMAT_KEY, Settings.TIER_FORMAT)
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	got = [GameSettings.map_quality, GameSettings.map_light_quality]
	TestFixtures.check(res, "unknown names load the defaults",
		got == [Settings.QUALITY_DEFAULT, Settings.LIGHT_QUALITY_DEFAULT], str(got))
	cfg = ConfigFile.new()
	cfg.set_value(GameSettings.MAP_SECTION, "glow", "none")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	got = [GameSettings.map_water_quality, GameSettings.map_quality, GameSettings.map_light_quality,
		GameSettings.map_particles]
	var want: Array = [Settings.WATER_QUALITY_DEFAULT, Settings.QUALITY_DEFAULT, Settings.LIGHT_QUALITY_DEFAULT,
		Settings.PARTICLES_DEFAULT]
	TestFixtures.check(res, "missing keys load the defaults and a glow key is ignored", got == want and
		want == [AVERAGE, AVERAGE, LOW, LOW], str(got))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	GameSettings.load_settings()
	got = [GameSettings.map_water_quality, GameSettings.map_quality, GameSettings.map_light_quality,
		GameSettings.map_particles]
	TestFixtures.check(res, "no settings file loads the defaults", got == want, str(got))
	TestFixtures.check(res, "test settings file removed", not FileAccess.file_exists(TEST_CFG), TEST_CFG)


static func _tiers() -> Array:
	return [GameSettings.map_water_quality, GameSettings.map_quality, GameSettings.map_light_quality,
		GameSettings.map_particles, GameSettings.map_weather]


static func _stored(cfg: ConfigFile) -> Array:
	var out: Array = [cfg.get_value(GameSettings.MAP_SECTION, Settings.TIER_FORMAT_KEY, 0)]
	for key: String in [Settings.WATER_QUALITY_KEY, Settings.QUALITY_KEY, Settings.LIGHT_QUALITY_KEY, Settings.PARTICLES_KEY,
			Settings.WEATHER_KEY]:
		out.append(cfg.get_value(GameSettings.MAP_SECTION, key, ""))
	return out


static func _case_migration(res: Dictionary) -> void:
	GameSettings.cfg_path = TEST_CFG
	GameSettings.set_map_quality(HIGH, false)
	GameSettings.save_settings()
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TEST_CFG)
	TestFixtures.check(res, "saving writes the tier format marker",
		cfg.get_value(GameSettings.MAP_SECTION, Settings.TIER_FORMAT_KEY, 0) == Settings.TIER_FORMAT
		and cfg.get_value(GameSettings.MAP_SECTION, Settings.QUALITY_KEY, "") == "high", str(_stored(cfg)))
	cfg = ConfigFile.new()
	var legacy: PackedStringArray = ["medium", "low", "max", "high", "max"]
	var keys: PackedStringArray = [Settings.WATER_QUALITY_KEY, Settings.QUALITY_KEY, Settings.LIGHT_QUALITY_KEY,
		Settings.PARTICLES_KEY, Settings.WEATHER_KEY]
	for i: int in keys.size():
		cfg.set_value(GameSettings.MAP_SECTION, keys[i], legacy[i])
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	var got: Array = _tiers()
	TestFixtures.check(res, "unmarked names medium low max high max read as low minimal ultra average ultra",
		got == [LOW, MINIMAL, ULTRA, AVERAGE, ULTRA], str(got))
	cfg = ConfigFile.new()
	cfg.load(TEST_CFG)
	TestFixtures.check(res, "an unmarked file is written back once with the marker and the new names",
		_stored(cfg) == [Settings.TIER_FORMAT, "low", "minimal", "ultra", "average", "ultra"], str(_stored(cfg)))
	GameSettings.load_settings()
	got = _tiers()
	TestFixtures.check(res, "the written back file reads the same tiers", got == [LOW, MINIMAL, ULTRA, AVERAGE, ULTRA],
		str(got))
	cfg = ConfigFile.new()
	cfg.set_value(GameSettings.MAP_SECTION, Settings.TIER_FORMAT_KEY, Settings.TIER_FORMAT)
	var marked: PackedStringArray = ["low", "high", "average", "minimal", "ultra"]
	for i: int in keys.size():
		cfg.set_value(GameSettings.MAP_SECTION, keys[i], marked[i])
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	got = _tiers()
	TestFixtures.check(res, "a marked file reads its names as they are", got == [LOW, HIGH, AVERAGE, MINIMAL, ULTRA],
		str(got))
	cfg = ConfigFile.new()
	cfg.set_value(GameSettings.MAP_SECTION, Settings.QUALITY_KEY, "medium")
	cfg.set_value(GameSettings.MAP_SECTION, Settings.WEATHER_KEY, "ultra")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	got = [GameSettings.map_quality, GameSettings.map_weather]
	TestFixtures.check(res, "unmarked medium reads as low, an unknown name loads the default",
		got == [LOW, Settings.WEATHER_DEFAULT], str(got))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	GameSettings.load_settings()
	got = _tiers()
	TestFixtures.check(res, "a new profile loads the defaults and writes no file",
		got == [Settings.WATER_QUALITY_DEFAULT, Settings.QUALITY_DEFAULT, Settings.LIGHT_QUALITY_DEFAULT,
		Settings.PARTICLES_DEFAULT, Settings.WEATHER_DEFAULT] and not FileAccess.file_exists(TEST_CFG), str(got))


static func _case_signal(res: Dictionary) -> void:
	GameSettings.set_map_quality(MINIMAL, false)
	var hits := TestFixtures.count_signal(GameSettings.map_quality_changed)
	GameSettings.set_map_quality(LOW, false)
	GameSettings.set_map_quality(LOW, false)
	var once: int = hits.count
	GameSettings.set_map_quality(AVERAGE, false)
	hits.stop()
	TestFixtures.check(res, "emits once per change, not on a repeat", once == 1 and hits.count == 2, "%d %d" % [once, hits.count])


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var view: MapView = MapTestFixtures.make_view(host)
	var vp: SubViewport = view.get_node("Container/Viewport") as SubViewport
	var box: SubViewportContainer = view.get_node("Container") as SubViewportContainer
	TestFixtures.check(res, "runtime MapView uses MSAA 4x", vp.msaa_3d == Viewport.MSAA_4X, str(vp.msaa_3d))
	var band: Vector2 = view.size
	view.apply_quality(AVERAGE)
	var why: String = "band %s vp %s scale %s" % [band, vp.size, view.render_scale]
	var high: bool = vp.size == Vector2i(band.round()) and view.render_scale.is_equal_approx(Vector2.ONE)
	TestFixtures.check(res, "AVERAGE renders at band px", high and band == BAND, why)
	var hi_px: Vector2 = view.picker()._band_to_viewport(Vector2(640.0, 322.0))
	view.apply_quality(MINIMAL)
	var low: bool = not box.stretch and view.render_scale == Vector2(2.0, 2.0)
	TestFixtures.check(res, "MINIMAL scales the container by 2", low and box.scale == Vector2(2.0, 2.0), str(view.render_scale))
	var ws: float = MapRenderScale.window_scale(view.get_window())
	var near: bool = box.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	why = "ws %s stretch %s filter %d vp %s band %s" % [ws, box.stretch, box.texture_filter, vp.size, band]
	var eleven: bool = is_equal_approx(ws, 1.0) and not box.stretch and near and vp.size == Vector2i(640, 322)
	TestFixtures.check(res, "MINIMAL at window scale 1 is stretch off, nearest, 640x322", eleven and band == BAND, why)
	var lo_px: Vector2 = view.picker()._band_to_viewport(Vector2(640.0, 322.0))
	var picked: bool = lo_px == Vector2(320.0, 161.0) and hi_px == Vector2(640.0, 322.0)
	TestFixtures.check(res, "picker band to viewport px at MINIMAL and AVERAGE", picked, "%s %s" % [lo_px, hi_px])
	await _case_locked_draw(res, host, view, vp)
	view.apply_quality(GameSettings.map_quality)
	view.queue_free()


static func _case_locked_draw(res: Dictionary, host: Node, view: MapView, vp: SubViewport) -> void:
	var gate: MapRenderGate = view.gate()
	var was: bool = gate.is_locked()
	gate.set_locked(true)
	view.apply_quality(AVERAGE)
	await host.get_tree().process_frame
	var once: bool = vp.render_target_update_mode == SubViewport.UPDATE_ONCE or gate.is_once_pending()
	var why: String = "mode %d pending %s" % [vp.render_target_update_mode, gate.is_once_pending()]
	TestFixtures.check(res, "locked gate still draws one frame on a quality change", once, why)
	gate.set_locked(was)
