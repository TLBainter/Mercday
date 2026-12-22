class_name MapAmbienceDebugTests extends RefCounted
#Ambience debug: the MapAmbienceLog ring bound, start, fade and gate reasons, slot rows and record cost; the
#MapAmbienceDebug overlay toggle on a live map view, its panel, markers and rings, and its refresh cost.
#Run: godot --headless --path . -- --map-ambience-debug-tests

const RECORDS: int = 100
const COST_CALLS: int = 20000
const COST_MAX_USEC: float = 25.0
const REFRESH_MAX_USEC: int = 50000
const TICKS: int = 40
#Image px near Pannor in Suorr.
const SUORR_AT: Vector2 = Vector2(2183, 831)


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_ring(res)
	_case_reasons(res)
	_case_gates(res)
	_case_cost(res)
	_case_source(res)
	await _case_overlay(res, host)
	MapAmbienceLog.clear()
	return TestFixtures.summarize(res, "MAP AMBIENCE DEBUG")


static func _fake_emitters() -> MapAmbienceEmitters:
	var em: MapAmbienceEmitters = MapAmbienceEmitters.new()
	em.top_file = PackedInt32Array([5, 9])
	em.top_score = PackedFloat32Array([0.8, 0.4])
	em.top_heard = PackedFloat32Array([0.6, 0.3])
	em.top_at = PackedVector2Array([Vector2(110, 100), Vector2(100, 400)])
	return em


static func _case_ring(res: Dictionary) -> void:
	MapAmbienceLog.clear()
	for i: int in RECORDS:
		MapAmbienceLog.record(MapAmbienceLog.WRAP, i, MapAmbienceLog.WHY_WRAP_POINT, float(i))
	var newest: int = MapAmbienceLog.index_back(0)
	var oldest: int = MapAmbienceLog.index_back(MapAmbienceLog.held() - 1)
	TestFixtures.check(res, "ring holds at most CAP events and counts every record",
		MapAmbienceLog.held() == MapAmbienceLog.CAP and MapAmbienceLog.total == RECORDS
		and MapAmbienceLog.ev_db.size() == MapAmbienceLog.CAP,
		"held %d total %d size %d" % [MapAmbienceLog.held(), MapAmbienceLog.total, MapAmbienceLog.ev_db.size()])
	TestFixtures.check(res, "ring keeps the newest CAP events in order",
		MapAmbienceLog.ev_file[newest] == RECORDS - 1 and MapAmbienceLog.ev_file[oldest] == RECORDS - MapAmbienceLog.CAP,
		"newest %d oldest %d" % [MapAmbienceLog.ev_file[newest], MapAmbienceLog.ev_file[oldest]])


static func _case_reasons(res: Dictionary) -> void:
	MapAmbienceLog.clear()
	MapAmbienceLog.tick(_fake_emitters(), Vector2(100, 100), 1000.0, 0.0, false, 2)
	MapAmbienceLog.record(MapAmbienceLog.START, 9, MapAmbienceLog.WHY_TOP, -6.0, NAN, -1, 2)
	var k: int = MapAmbienceLog.index_back(0)
	TestFixtures.check(res, "a start of a top file takes its rank, score and distance from the last tick",
		MapAmbienceLog.ev_why[k] == MapAmbienceLog.WHY_TOP and MapAmbienceLog.ev_rank[k] == 1
		and is_equal_approx(MapAmbienceLog.ev_score[k], 0.4) and is_equal_approx(MapAmbienceLog.ev_dist[k], 300.0),
		"why %d rank %d score %.2f dist %.1f" % [MapAmbienceLog.ev_why[k], MapAmbienceLog.ev_rank[k],
		MapAmbienceLog.ev_score[k], MapAmbienceLog.ev_dist[k]])
	TestFixtures.check(res, "the start fills its slot row",
		MapAmbienceLog.slot_file[2] == 9 and MapAmbienceLog.slot_rank[2] == 1 and MapAmbienceLog.slot_fade_ms[2] == -1
		and is_equal_approx(MapAmbienceLog.slot_db[2], -6.0), "file %d rank %d" % [MapAmbienceLog.slot_file[2],
		MapAmbienceLog.slot_rank[2]])
	MapAmbienceLog.record(MapAmbienceLog.START, 3, MapAmbienceLog.WHY_TOP, -12.0, NAN, -1, 4)
	k = MapAmbienceLog.index_back(0)
	TestFixtures.check(res, "a start outside the top files is the neutral underlay",
		MapAmbienceLog.ev_why[k] == MapAmbienceLog.WHY_UNDERLAY and MapAmbienceLog.ev_rank[k] == -1,
		"why %d" % MapAmbienceLog.ev_why[k])
	MapAmbienceLog.record(MapAmbienceLog.FADE, 9, MapAmbienceLog.WHY_LEFT_TOP, -7.0, NAN, -1, 2)
	k = MapAmbienceLog.index_back(0)
	TestFixtures.check(res, "a fade on a shown map keeps left top and marks the slot",
		MapAmbienceLog.ev_why[k] == MapAmbienceLog.WHY_LEFT_TOP and MapAmbienceLog.slot_fade_ms[2] >= 0
		and MapAmbienceLog.slot_fade_why[2] == MapAmbienceLog.WHY_LEFT_TOP, "why %d" % MapAmbienceLog.ev_why[k])
	MapAmbienceLog.set_active(false)
	MapAmbienceLog.record(MapAmbienceLog.FADE, 3, MapAmbienceLog.WHY_LEFT_TOP, -12.0, NAN, -1, 4)
	k = MapAmbienceLog.index_back(0)
	TestFixtures.check(res, "a fade while the map is hidden is map hidden",
		MapAmbienceLog.ev_why[k] == MapAmbienceLog.WHY_HIDDEN, "why %d" % MapAmbienceLog.ev_why[k])
	MapAmbienceLog.record(MapAmbienceLog.STOP, 9, MapAmbienceLog.WHY_LINGER, -INF, NAN, -1, 2)
	TestFixtures.check(res, "a stop frees its slot row", MapAmbienceLog.slot_file[2] == -1,
		"file %d" % MapAmbienceLog.slot_file[2])


static func _case_gates(res: Dictionary) -> void:
	MapAmbienceLog.clear()
	var em: MapAmbienceEmitters = _fake_emitters()
	MapAmbienceLog.tick(em, Vector2.ZERO, 1000.0, 0.0, false, 2)
	var first: int = MapAmbienceLog.total
	MapAmbienceLog.tick(em, Vector2.ZERO, 1000.0, 0.7, false, 2)
	var night_on: bool = MapAmbienceLog.total == 1 and MapAmbienceLog.ev_why[MapAmbienceLog.index_back(0)] \
		== MapAmbienceLog.WHY_NIGHT_ON
	MapAmbienceLog.tick(em, Vector2.ZERO, 1000.0, 0.8, true, 2)
	var snow_on: bool = MapAmbienceLog.total == 2 and MapAmbienceLog.ev_why[MapAmbienceLog.index_back(0)] \
		== MapAmbienceLog.WHY_SNOW_ON
	MapAmbienceLog.tick(em, Vector2.ZERO, 1000.0, 0.2, true, 2)
	var night_off: bool = MapAmbienceLog.total == 3 and MapAmbienceLog.ev_kind[MapAmbienceLog.index_back(0)] \
		== MapAmbienceLog.GATE and MapAmbienceLog.ev_why[MapAmbienceLog.index_back(0)] == MapAmbienceLog.WHY_NIGHT_OFF
	TestFixtures.check(res, "night and snow crossings record gate events, the first tick none",
		first == 0 and night_on and snow_on and night_off, "first %d on %s snow %s off %s" % [first, night_on, snow_on,
		night_off])


static func _case_cost(res: Dictionary) -> void:
	MapAmbienceLog.clear()
	MapAmbienceLog.tick(_fake_emitters(), Vector2(100, 100), 1000.0, 0.0, false, 2)
	var t0: int = Time.get_ticks_usec()
	for i: int in COST_CALLS:
		MapAmbienceLog.record(MapAmbienceLog.START, 9, MapAmbienceLog.WHY_TOP, -6.0, NAN, -1, i % 18)
	var per: float = float(Time.get_ticks_usec() - t0) / COST_CALLS
	TestFixtures.check(res, "record costs %.2f usec a call (under %.0f)" % [per, COST_MAX_USEC], per < COST_MAX_USEC,
		"%.2f usec" % per)
	TestFixtures.check(res, "recording keeps the ring at CAP", MapAmbienceLog.ev_ms.size() == MapAmbienceLog.CAP
		and MapAmbienceLog.slot_file.size() == MapAmbienceLog.SLOTS, "%d" % MapAmbienceLog.ev_ms.size())


static func _case_source(res: Dictionary) -> void:
	MapAmbienceLog.clear()
	var a: RefCounted = RefCounted.new()
	var b: RefCounted = RefCounted.new()
	MapAmbienceLog.watch(a)
	MapAmbienceLog.record(MapAmbienceLog.WRAP, 1, MapAmbienceLog.WHY_WRAP_POINT, 0.0, NAN, -1, -1, a)
	MapAmbienceLog.record(MapAmbienceLog.WRAP, 2, MapAmbienceLog.WHY_WRAP_POINT, 0.0, NAN, -1, -1, b)
	MapAmbienceLog.set_active(true, b)
	TestFixtures.check(res, "a watched pool keeps the log; other pools are dropped",
		MapAmbienceLog.total == 1 and MapAmbienceLog.source == a, "total %d" % MapAmbienceLog.total)
	MapAmbienceLog.watch(null)
	MapAmbienceLog.set_active(true, b)
	MapAmbienceLog.record(MapAmbienceLog.WRAP, 3, MapAmbienceLog.WHY_WRAP_POINT, 0.0, NAN, -1, -1, b)
	TestFixtures.check(res, "unwatched, the ambience shown last takes the log",
		MapAmbienceLog.source == b and MapAmbienceLog.total == 1 and MapAmbienceLog.ev_file[MapAmbienceLog.index_back(0)]
		== 3, "total %d" % MapAmbienceLog.total)


static func _find_ambience(view: MapView) -> MapAmbience:
	for c: Node in view.get_children():
		if c is MapAmbience:
			return c as MapAmbience
	return null


static func _tick_usec(amb: MapAmbience) -> float:
	var total: int = 0
	for i: int in TICKS:
		amb.tick_now()
		total += amb.last_score_usec
	return float(total) / TICKS


static func _case_overlay(res: Dictionary, host: Node) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "ambience debug overlay on a map view", "no map bake")
		return
	MapAmbienceLog.clear()
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var amb: MapAmbience = _find_ambience(view)
	if amb == null:
		TestFixtures.check(res, "MapView has an ambience child", false)
		MapTestFixtures.drop(view)
		return
	amb.emitters = MapAmbienceEmitterTests.shared()
	var cam: MapCamera = view.camera()
	cam.set_target(SUORR_AT)
	cam.settle()
	amb.set_active(true)
	var off_usec: float = _tick_usec(amb)
	var children: int = view.get_child_count()
	TestFixtures.check(res, "overlay is off by default", MapAmbienceDebug.find(view) == null, "")
	var shown: bool = MapAmbienceDebug.toggle(view)
	var d: MapAmbienceDebug = MapAmbienceDebug.find(view)
	TestFixtures.check(res, "toggle adds one overlay node", shown and d != null and d.is_inside_tree()
		and view.get_child_count() == children + 1, "children %d -> %d" % [children, view.get_child_count()])
	if d == null:
		MapTestFixtures.drop(view)
		return
	amb.tick_now()
	for i: int in 6:
		await host.get_tree().process_frame
	var t0: int = Time.get_ticks_usec()
	for i: int in 10:
		d.refresh()
	var refresh_usec: int = (Time.get_ticks_usec() - t0) / 10
	var on_usec: float = _tick_usec(amb)
	TestFixtures.check(res, "panel lists the header and voices", d._left.size() >= 6 and d._left[0].begins_with(
		"AMBIENCE DEBUG") and not d._right.is_empty(), "%d left rows" % d._left.size())
	TestFixtures.check(res, "markers for the files in view, at most MAX_MARKERS", d._mk_pos.size() > 0
		and d._mk_pos.size() <= MapAmbienceDebug.MAX_MARKERS, "%d markers" % d._mk_pos.size())
	TestFixtures.check(res, "reach rings and a listener point project", not d._rings.is_empty() and d._ear != null,
		"%d rings" % d._rings.size())
	TestFixtures.check(res, "overlay refresh %d usec (under %d)" % [refresh_usec, REFRESH_MAX_USEC],
		refresh_usec < REFRESH_MAX_USEC, "%d usec" % refresh_usec)
	TestFixtures.check(res, "ambience tick %.0f usec with overlay off, %.0f on" % [off_usec, on_usec], true, "")
	var cls: MapAmbienceClassifier = amb.classifier
	if cls != null:
		var grid: MapClimate = MapAmbienceClimateTests._grid_climate(MapAmbienceClimateTests.COLD_LAT)
		grid.set_time(MapAmbienceClimateTests.minute_at(285, MapAmbienceClimateTests.NIGHT_HOUR))
		cls.set_climate(grid)
		amb.tick_now()
		var held: Dictionary = cls._snow.duplicate()
		var stamps: Dictionary = cls._snow_minute.duplicate()
		for i: int in 3:
			d.refresh()
		TestFixtures.check(res, "overlay refresh leaves the snow cache unchanged", not held.is_empty()
			and cls._snow.hash() == held.hash() and cls._snow_minute.hash() == stamps.hash(), "%d cells" % held.size())
	var hidden: bool = not MapAmbienceDebug.toggle(view)
	await host.get_tree().process_frame
	TestFixtures.check(res, "second toggle removes the overlay", hidden and MapAmbienceDebug.find(view) == null
		and view.get_child_count() == children, "children %d" % view.get_child_count())
	MapAmbienceDebug.attach(view)
	MapAmbienceDebug.attach(view)
	TestFixtures.check(res, "attach twice keeps one overlay", view.get_child_count() == children + 1,
		"children %d" % view.get_child_count())
	MapAmbienceDebug.detach(view)
	TestFixtures.check(res, "the launch flag is a GUI flag", HarnessHook.GUI_FLAGS.has(MapAmbienceDebug.FLAG), "")
	amb.set_active(false)
	MapTestFixtures.drop(view)
	await host.get_tree().process_frame
