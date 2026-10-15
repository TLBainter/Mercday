class_name MapQualityTests extends RefCounted
#Map quality: scale table, sizes, fill, native px ratio, GameSettings round trip and signal, MapView apply, filter, gate.
#Run: godot --headless --path . -- --map-quality-tests

const TEST_CFG: String = "user://test_settings.cfg"
const BAND: Vector2 = Vector2(1280.0, 644.0)
const Settings := preload("res://Scripts/Autoloads/GameSettings.gd")
const LOW: int = Settings.MapQuality.LOW
const MEDIUM: int = Settings.MapQuality.MEDIUM
const HIGH: int = Settings.MapQuality.HIGH
const MAX: int = Settings.MapQuality.MAX


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_factor(res)
	_case_size(res)
	_case_fill(res)
	_case_ratio(res)
	var saved_path: String = GameSettings.cfg_path
	var saved_q: int = GameSettings.map_quality
	_case_round_trip(res)
	_case_signal(res)
	GameSettings.cfg_path = saved_path
	GameSettings.set_map_quality(saved_q, false)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP QUALITY")


static func _case_factor(res: Dictionary) -> void:
	var got: Array = [
		MapRenderScale.factor(LOW, 1.0), MapRenderScale.factor(MEDIUM, 1.0), MapRenderScale.factor(HIGH, 1.0),
		MapRenderScale.factor(MAX, 2.0), MapRenderScale.factor(MAX, 0.5)]
	var want: Array = [0.5, 0.7, 1.0, 2.0, 1.0]
	var ok: bool = true
	for i: int in want.size():
		ok = ok and is_equal_approx(float(got[i]), float(want[i]))
	TestFixtures.check(res, "Q1 factor table", ok, str(got))


static func _case_size(res: Dictionary) -> void:
	var got: Array = []
	for f: float in [0.5, 0.7, 1.0, MapRenderScale.factor(MAX, 2.0)]:
		got.append(MapRenderScale.viewport_size(BAND, f))
	var want: Array = [Vector2i(640, 322), Vector2i(896, 451), Vector2i(1280, 644), Vector2i(2560, 1288)]
	TestFixtures.check(res, "Q2 viewport sizes for a 1280x644 band", got == want, str(got))


static func _case_fill(res: Dictionary) -> void:
	var bad: Array[String] = []
	for q: int in Settings.MapQuality.values():
		var vp: Vector2i = MapRenderScale.viewport_size(BAND, MapRenderScale.factor(q, 2.0))
		var drawn: Vector2 = MapRenderScale.container_scale(BAND, vp) * Vector2(vp)
		if absf(drawn.x - BAND.x) > 0.5 or absf(drawn.y - BAND.y) > 0.5:
			bad.append("%d %s" % [q, drawn])
	TestFixtures.check(res, "Q3 container scale times viewport fills the band", bad.is_empty(), str(bad))


static func _case_ratio(res: Dictionary) -> void:
	var rows: Array = [[1.0, LOW, true], [1.0, MEDIUM, false], [1.5, LOW, true], [1.5, HIGH, false], [2.0, MAX, true]]
	var bad: Array[String] = []
	for row: Array in rows:
		var ws: float = float(row[0])
		var r: float = MapRenderScale.ratio(ws, MapRenderScale.factor(int(row[1]), ws))
		if MapRenderScale.is_integer_ratio(r) != bool(row[2]):
			bad.append("ws %s q %d ratio %s" % [ws, int(row[1]), r])
	TestFixtures.check(res, "Q10 native px ratio integer table", bad.is_empty(), str(bad))


static func _case_round_trip(res: Dictionary) -> void:
	GameSettings.cfg_path = TEST_CFG
	GameSettings.set_map_quality(LOW, false)
	GameSettings.set_map_quality(HIGH)
	GameSettings.set_map_quality(LOW, false)
	GameSettings.load_settings()
	TestFixtures.check(res, "Q4 saved HIGH loads back", GameSettings.map_quality == HIGH, str(GameSettings.map_quality))
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(GameSettings.MAP_SECTION, GameSettings.QUALITY_KEY, "ultra")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	TestFixtures.check(res, "Q4 unknown name loads LOW", GameSettings.map_quality == LOW, str(GameSettings.map_quality))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	TestFixtures.check(res, "Q4 test settings file removed", not FileAccess.file_exists(TEST_CFG), TEST_CFG)


static func _case_signal(res: Dictionary) -> void:
	GameSettings.set_map_quality(LOW, false)
	var hits: Array[int] = [0]
	var count: Callable = func(_q: int) -> void: hits[0] += 1
	GameSettings.map_quality_changed.connect(count)
	GameSettings.set_map_quality(MEDIUM, false)
	GameSettings.set_map_quality(MEDIUM, false)
	var once: int = hits[0]
	GameSettings.set_map_quality(HIGH, false)
	GameSettings.map_quality_changed.disconnect(count)
	TestFixtures.check(res, "Q5 emits once per change, not on a repeat", once == 1 and hits[0] == 2, "%d %d" % [once, hits[0]])


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var view: MapView = MapTestFixtures.make_view(host)
	var vp: SubViewport = view.get_node("Container/Viewport") as SubViewport
	var box: SubViewportContainer = view.get_node("Container") as SubViewportContainer
	TestFixtures.check(res, "Q8 runtime MapView uses MSAA 4x", vp.msaa_3d == Viewport.MSAA_4X, str(vp.msaa_3d))
	var band: Vector2 = view.size
	view.apply_quality(HIGH)
	var why: String = "band %s vp %s scale %s" % [band, vp.size, view.render_scale]
	var high: bool = vp.size == Vector2i(band.round()) and view.render_scale.is_equal_approx(Vector2.ONE)
	TestFixtures.check(res, "Q6 HIGH renders at band px", high and band == BAND, why)
	var hi_px: Vector2 = view.picker()._band_to_viewport(Vector2(640.0, 322.0))
	view.apply_quality(LOW)
	var low: bool = not box.stretch and view.render_scale == Vector2(2.0, 2.0)
	TestFixtures.check(res, "Q6 LOW scales the container by 2", low and box.scale == Vector2(2.0, 2.0), str(view.render_scale))
	var ws: float = MapRenderScale.window_scale(view.get_window())
	var near: bool = box.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
	why = "ws %s stretch %s filter %d vp %s band %s" % [ws, box.stretch, box.texture_filter, vp.size, band]
	var eleven: bool = is_equal_approx(ws, 1.0) and not box.stretch and near and vp.size == Vector2i(640, 322)
	TestFixtures.check(res, "Q11 LOW at window scale 1 is stretch off, nearest, 640x322", eleven and band == BAND, why)
	var lo_px: Vector2 = view.picker()._band_to_viewport(Vector2(640.0, 322.0))
	var picked: bool = lo_px == Vector2(320.0, 161.0) and hi_px == Vector2(640.0, 322.0)
	TestFixtures.check(res, "Q7 picker band to viewport px at LOW and HIGH", picked, "%s %s" % [lo_px, hi_px])
	await _case_locked_draw(res, host, view, vp)
	view.apply_quality(GameSettings.map_quality)
	view.queue_free()


static func _case_locked_draw(res: Dictionary, host: Node, view: MapView, vp: SubViewport) -> void:
	var gate: MapRenderGate = view.gate()
	var was: bool = gate.is_locked()
	gate.set_locked(true)
	view.apply_quality(HIGH)
	await host.get_tree().process_frame
	var once: bool = vp.render_target_update_mode == SubViewport.UPDATE_ONCE or gate.is_once_pending()
	var why: String = "mode %d pending %s" % [vp.render_target_update_mode, gate.is_once_pending()]
	TestFixtures.check(res, "Q9 locked gate still draws one frame on a quality change", once, why)
	gate.set_locked(was)
