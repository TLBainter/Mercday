class_name MapViewDistanceCases extends RefCounted
#View distance setting: names, default, persist, signal, harness flag, margin tables, MapView apply per level, the
#structures layer on the whole map, and the stream fade list of a MapLayer (dither in after load, out before free).

const TEST_CFG: String = "user://test_view_distance.cfg"
const TERRAIN_INDEX: String = "res://Resources/Map/Baked/terrain/index.tres"
const STRUCT_INDEX: String = "res://Resources/Map/Baked/props/structures/index.tres"


static func run_all(res: Dictionary, host: Node) -> void:
	_case_names(res)
	var saved_path: String = GameSettings.cfg_path
	var saved_v: int = GameSettings.map_view_distance
	_case_persist(res)
	_case_signal(res)
	GameSettings.cfg_path = saved_path
	GameSettings.set_map_view_distance(saved_v, false)
	_case_harness_flag(res)
	_case_tables(res)
	await _case_fade_list(res, host)
	await _case_struct_layer(res, host)
	await _case_view_apply(res, host)


static func _case_names(res: Dictionary) -> void:
	var names: bool = GameSettings.VIEW_DISTANCE_NAMES == PackedStringArray(["low", "medium", "high", "maximum"])
	var labels: bool = SettingsDialog.VIEW_DISTANCE_LABELS == PackedStringArray(["Low", "Medium", "High", "Maximum"])
	TestFixtures.check(res, "view distance names low medium high maximum, labels to match, key view_distance",
		names and labels and GameSettings.VIEW_DISTANCE_KEY == "view_distance",
		"%s %s %s" % [GameSettings.VIEW_DISTANCE_NAMES, SettingsDialog.VIEW_DISTANCE_LABELS, GameSettings.VIEW_DISTANCE_KEY])
	TestFixtures.check(res, "view distance defaults to medium",
		GameSettings.VIEW_DISTANCE_DEFAULT == 1 and GameSettings.VIEW_DISTANCE_NAMES[GameSettings.VIEW_DISTANCE_DEFAULT] == "medium",
		str(GameSettings.VIEW_DISTANCE_DEFAULT))


static func _case_persist(res: Dictionary) -> void:
	GameSettings.cfg_path = TEST_CFG
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	GameSettings.load_settings()
	TestFixtures.check(res, "no settings file loads view distance medium", GameSettings.map_view_distance == 1,
		str(GameSettings.map_view_distance))
	GameSettings.set_map_view_distance(2)
	var cfg: ConfigFile = ConfigFile.new()
	var read: bool = cfg.load(TEST_CFG) == OK
	var stored: String = str(cfg.get_value(GameSettings.MAP_SECTION, GameSettings.VIEW_DISTANCE_KEY, "")) if read else ""
	TestFixtures.check(res, "set_map_view_distance saves the name under map/view_distance", stored == "high", stored)
	GameSettings.set_map_view_distance(0, false)
	GameSettings.load_settings()
	TestFixtures.check(res, "saved high loads back", GameSettings.map_view_distance == 2, str(GameSettings.map_view_distance))
	cfg.set_value(GameSettings.MAP_SECTION, GameSettings.VIEW_DISTANCE_KEY, "far")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	TestFixtures.check(res, "unknown view distance name loads medium", GameSettings.map_view_distance == 1,
		str(GameSettings.map_view_distance))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


static func _case_signal(res: Dictionary) -> void:
	GameSettings.set_map_view_distance(1, false)
	var hits: TestFixtures.SignalCount = TestFixtures.count_signal(GameSettings.map_view_distance_changed)
	GameSettings.set_map_view_distance(3, false)
	GameSettings.set_map_view_distance(3, false)
	var once: int = hits.count
	GameSettings.set_map_view_distance(99, false)
	var high: int = GameSettings.map_view_distance
	GameSettings.set_map_view_distance(-4, false)
	hits.stop()
	TestFixtures.check(res, "view distance emits once per change and clamps to 0..3",
		once == 1 and hits.count == 2 and high == 3 and GameSettings.map_view_distance == 0,
		"once %d total %d high %d low %d" % [once, hits.count, high, GameSettings.map_view_distance])


static func _case_harness_flag(res: Dictionary) -> void:
	var want: Array[int] = [0, 1, 2, 3, 3, -1, -1]
	var got: Array[int] = []
	for spec: String in ["low", "medium", "high", "maximum", " Maximum ", "far", ""]:
		got.append(HarnessFlags.view_distance_level(spec))
	TestFixtures.check(res, "--map-view-distance values read as levels 0..3, unknown or empty as -1", got == want,
		str(got))
	var flag: String = HarnessFlags.flag_name("--map-view-distance=maximum")
	TestFixtures.check(res, "--map-view-distance is a known harness flag",
		flag == "--map-view-distance" and HarnessEntry.EXTRA_FLAGS.has(flag), flag)


static func _case_tables(res: Dictionary) -> void:
	var px: bool = MapConst.VIEW_DIST_PX.size() == MapConst.VIEW_DIST_CHUNKS.size()
	for i: int in MapConst.VIEW_DIST_PX.size() if px else 0:
		px = px and is_equal_approx(MapConst.VIEW_DIST_PX[i], float(MapConst.VIEW_DIST_CHUNKS[i] * MapConst.CHUNK_PX))
	TestFixtures.check(res, "view distance margins are 1, 2, 4 and 1000 chunks, px at CHUNK_PX per chunk",
		MapConst.VIEW_DIST_CHUNKS == PackedInt32Array([1, 2, 4, 1000]) and px and MapConst.VIEW_DIST_DEFAULT == 1,
		"%s %s" % [MapConst.VIEW_DIST_CHUNKS, MapConst.VIEW_DIST_PX])


#The index coord nearest the play rect centre whose fade case neighbours are all in the index too.
static func _inner_coord(idx: MapChunkIndex) -> Vector2i:
	var have: Dictionary = {}
	for c: Vector2 in idx.coords:
		have[Vector2i(c)] = true
	var mid: Vector2 = Vector2(MapConst.PLAY_RECT.get_center()) / float(MapConst.CHUNK_PX)
	var best: Vector2i = Vector2i(-1, -1)
	for c: Vector2i in have.keys():
		var all: bool = true
		for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(4, 0), Vector2i(0, 1)]:
			all = all and have.has(c + d)
		if all and (best.x < 0 or Vector2(c).distance_to(mid) < Vector2(best).distance_to(mid)):
			best = c
	return best


static func _chunk_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c * MapConst.CHUNK_PX) + Vector2(16.0, 16.0), Vector2(32.0, 32.0))


static func _node_at(layer: MapLayer, c: Vector2i) -> Node:
	return layer.get_node_or_null(NodePath("chunk_%02d_%02d" % [c.x, c.y]))


static func _case_fade_list(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index"):
		return
	var idx: MapChunkIndex = load(TERRAIN_INDEX) as MapChunkIndex
	var c: Vector2i = _inner_coord(idx)
	if c.x < 0:
		TestFixtures.check(res, "terrain index holds a chunk with its fade case neighbours", false, "")
		return
	var layer: MapLayer = MapLayer.new()
	layer.index_path = TERRAIN_INDEX
	host.add_child(layer)
	layer.load_margin = 1
	layer.set_view_rect(_chunk_rect(c))
	_drain_now(layer)
	var ring: Vector2i = c + Vector2i(0, 1)
	TestFixtures.check(res, "first view shows its chunk at once and the margin ring at map_fade 0, processing",
		layer.fade_of(c) == 1.0 and layer.fade_of(ring) == 0.0 and layer.is_fading() and layer.is_processing(),
		"view %.2f ring %.2f processing %s" % [layer.fade_of(c), layer.fade_of(ring), layer.is_processing()])
	layer.step_fade(MapConst.STREAM_FADE_S * 0.5)
	var half: float = layer.fade_of(ring)
	layer.step_fade(MapConst.STREAM_FADE_S * 0.5 + 0.01)
	TestFixtures.check(res, "a streamed chunk is half in at half STREAM_FADE_S and full after it, then processing stops",
		absf(half - 0.5) < 0.01 and layer.fade_of(ring) == 1.0 and not layer.is_fading() and not layer.is_processing(),
		"half %.2f end %.2f processing %s" % [half, layer.fade_of(ring), layer.is_processing()])
	var west: Vector2i = c + Vector2i(-1, 0)
	var west_node: Node = _node_at(layer, west)
	layer.set_view_rect(_chunk_rect(c + Vector2i(3, 0)))
	_drain_now(layer)
	var count: int = layer.resident_count()
	TestFixtures.check(res, "a chunk past the keep ring dithers out and still draws instead of freeing at once",
		layer.leaving_count() > 0 and layer.fade_of(west) == 1.0 and west_node != null \
		and not west_node.is_queued_for_deletion(),
		"leaving %d fade %.2f node %s" % [layer.leaving_count(), layer.fade_of(west), west_node])
	layer.step_fade(MapConst.STREAM_FADE_S * 0.5)
	var out_half: float = layer.fade_of(west)
	layer.step_fade(MapConst.STREAM_FADE_S)
	var queued: bool = west_node != null and west_node.is_queued_for_deletion()
	TestFixtures.check(res, "a leaving chunk frees only once its fade out reaches 0",
		absf(out_half - 0.5) < 0.01 and layer.leaving_count() == 0 and layer.fade_of(west) == 0.0 and queued \
		and layer.resident_count() == count and not layer.is_processing(),
		"half %.2f leaving %d queued %s resident %d of %d" % [out_half, layer.leaving_count(), queued,
		layer.resident_count(), count])
	var far: Vector2i = c + Vector2i(4, 0)
	var far_node: Node = _node_at(layer, far)
	layer.set_view_rect(_chunk_rect(c))
	_drain_now(layer)
	layer.step_fade(MapConst.STREAM_FADE_S * 0.5)
	layer.set_view_rect(_chunk_rect(c + Vector2i(3, 0)))
	_drain_now(layer)
	var taken: float = layer.fade_of(far)
	layer.step_fade(MapConst.STREAM_FADE_S)
	TestFixtures.check(res, "a chunk taken back while it dithers out stays the same node and fades in from where it was",
		far_node != null and _node_at(layer, far) == far_node and not far_node.is_queued_for_deletion() \
		and absf(taken - 0.5) < 0.01 and layer.fade_of(far) == 1.0,
		"taken at %.2f end %.2f node %s" % [taken, layer.fade_of(far), far_node])
	layer.queue_free()
	await host.get_tree().process_frame


static func _case_struct_layer(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "props/structures/index"):
		return
	var idx: MapChunkIndex = load(STRUCT_INDEX) as MapChunkIndex
	var layer: MapLayer = MapLayer.new()
	layer.index_path = STRUCT_INDEX
	host.add_child(layer)
	layer.load_margin = MapConst.VIEW_DIST_CHUNKS[0]
	layer.set_view_rect(Rect2(10.0, 10.0, 20.0, 20.0))
	_drain_now(layer)
	var first: int = layer.resident_count()
	layer.set_view_rect(Rect2(MapConst.IMG_W - 30.0, MapConst.IMG_H - 30.0, 20.0, 20.0))
	_drain_now(layer)
	var settled: bool = true
	for c: Vector2 in idx.coords:
		settled = settled and layer.fade_of(Vector2i(c)) == 1.0
	var verts: int = 0
	var surfaces: int = 0
	for i: int in idx.coords.size():
		verts += idx.vert_counts[i]
		surfaces = maxi(surfaces, idx.surfaces_of(i).size())
	TestFixtures.check(res, "the structures layer keeps every chunk at low view distance from any corner and never fades",
		layer.is_whole_map() and first == idx.coords.size() and settled and layer.resident_count() == idx.coords.size() \
		and not layer.is_fading() and layer.leaving_count() == 0,
		"resident %d of %d chunks, %d verts, settled %s" % [layer.resident_count(), idx.coords.size(), verts, settled])
	TestFixtures.check(res, "whole map structures stay within STRUCT_DRAW_CAP surfaces per chunk",
		surfaces <= BakeBudgetCheck.STRUCT_DRAW_CAP, "max %d cap %d" % [surfaces, BakeBudgetCheck.STRUCT_DRAW_CAP])
	layer.queue_free()
	await host.get_tree().process_frame


#Adds every queued chunk of layer now, the way the game's drain does across frames.
static func _drain_now(layer: MapLayer) -> void:
	var saved: float = MapLayer.add_budget_ms
	MapLayer.add_budget_ms = INF
	layer._drain(true)
	layer._drain(false)
	MapLayer.add_budget_ms = saved
	layer._watch()


static func _case_view_apply(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index"):
		return
	var saved: int = GameSettings.map_view_distance
	#Low first on a fresh view, so its resident count holds no chunks a wider level loaded; the levels then only grow.
	GameSettings.set_map_view_distance(0, false)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var layers: Array[MapLayer] = []
	var rig: MapVehicleRig = null
	var inner: Array[MapInstanceLayer] = []
	for n: Node in view.find_children("*", "", true, false):
		if n is MapLayer:
			layers.append(n as MapLayer)
		elif n is MapVehicleRig:
			rig = n as MapVehicleRig
		elif n is MapInstanceLayer and n.get_parent() is MapVehicleLayer:
			inner.append(n as MapInstanceLayer)
	var sprites: MapInstanceLayer = view.get_node_or_null(^"Container/Viewport/Sprites") as MapInstanceLayer
	var cam: MapCamera = view.camera()
	var bad: Array[String] = []
	var rows: Array[String] = []
	for level: int in MapConst.VIEW_DIST_CHUNKS.size():
		GameSettings.set_map_view_distance(level, false)
		var px: float = MapConst.VIEW_DIST_PX[level]
		for layer: MapLayer in layers:
			if layer.load_margin != MapConst.VIEW_DIST_CHUNKS[level]:
				bad.append("level %d %s margin %d" % [level, layer.name, layer.load_margin])
		if not is_equal_approx(cam.view_margin_px, px):
			bad.append("level %d camera margin %.0f" % [level, cam.view_margin_px])
		if sprites != null and not is_equal_approx(sprites.window_margin_px, px):
			bad.append("level %d fire margin %.0f" % [level, sprites.window_margin_px])
		if rig != null and not is_equal_approx(rig.window_margin_px, px):
			bad.append("level %d vehicle margin %.0f" % [level, rig.window_margin_px])
		var rig_w: Rect2 = cam.view_rect_img().grow(px)
		for il: MapInstanceLayer in inner:
			if il.window_margin_px != 0.0 or not il._window.is_equal_approx(rig_w):
				bad.append("level %d %s window %s want %s" % [level, il.name, il._window, rig_w])
		var want: float = minf(MapCamera.load_radius(cam.view_rect_img(), cam.target(), px),
			MapCamera.horizon_radius(cam.zoom(), MapCamera.edge_tilt(cam.target(), cam.zoom()).x))
		if not is_equal_approx(MapCurve.fade_end, want):
			bad.append("level %d fade_end %.0f want %.0f" % [level, MapCurve.fade_end, want])
		var n: int = 0
		for layer: MapLayer in layers:
			n += layer.resident_count()
		rows.append("%s %d chunks %.0f px fade_end %.0f of horizon %.0f resident %d" % [
			GameSettings.VIEW_DISTANCE_NAMES[level], MapConst.VIEW_DIST_CHUNKS[level], px, MapCurve.fade_end,
			MapCamera.horizon_radius(cam.zoom(), MapCamera.edge_tilt(cam.target(), cam.zoom()).x), n])
	TestFixtures.check(res, "MapView follows the view distance signal: layer, camera, fire and vehicle margins per level",
		bad.is_empty() and sprites != null and rig != null and inner.size() == 2 and not layers.is_empty(),
		"; ".join(bad) if not bad.is_empty() else " | ".join(rows))
	GameSettings.set_map_view_distance(saved, false)
	view.queue_free()
	await host.get_tree().process_frame
