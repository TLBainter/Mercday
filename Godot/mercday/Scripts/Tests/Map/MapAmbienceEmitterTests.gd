class_name MapAmbienceEmitterTests extends RefCounted
#Map ambience emitters on the baked map: the build, the night and climate gate of every emitter file, the local class
#at fixed points and its file loudest on its bus there, the top files against a full scan, and the score cost over a
#grid of listeners and reaches, and the one settlement that plays. Run from MapAmbienceTests.

const REACHES: Array[float] = [256.0, 1024.0, 2048.0]
const GRID: Vector2i = Vector2i(10, 6)
const MAX_CHECKS: int = 400
const EPS: float = 0.0001
const NEAR: Array[Vector2] = [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]

static var _built: MapAmbienceEmitters = null


#Emitters of the default classifier and table, built once per run.
static func shared() -> MapAmbienceEmitters:
	if _built == null:
		_built = MapAmbienceEmitters.build_now(MapAmbienceClassifier.load_default(), MapAmbienceTable.load_default())
	return _built


static func run(res: Dictionary, table: MapAmbienceTable) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "ambience emitters on the baked map", "no map bake")
		return
	var e: MapAmbienceEmitters = shared()
	var missing: Array[String] = []
	for path: String in e.file_path:
		if not ResourceLoader.exists(path):
			missing.append(path.get_file())
	TestFixtures.check(res, "the emitters build from the baked map and every file exists",
		e.is_ready() and e.count() > 0 and missing.is_empty(), "emitters %d files %d build %.0f ms missing %s" % [
		e.count(), e.file_path.size(), e.build_usec / 1000.0, missing])
	_case_gate(res, table, e)
	_case_points(res, table, e)
	_case_top(res, e)
	_case_cost(res, e)
	_case_settlement(res, e)


#Every emitter's day files come from rows that may play by day and its night files from rows that may play at night, and
#its snowy files never from a warm-only row.
static func _case_gate(res: Dictionary, table: MapAmbienceTable, e: MapAmbienceEmitters) -> void:
	var by_path: Dictionary = {}
	for row: Dictionary in table.rows:
		var path: String = String(row["path"]) + "|" + String(row["category"])
		if not by_path.has(path):
			by_path[path] = []
		(by_path[path] as Array).append(row)
	var bad: Array[String] = []
	var seen: int = 0
	for k: int in e.count():
		for s: int in MapAmbienceEmitters.STATES:
			var f: int = e.files[k * 4 + s]
			if f < 0:
				continue
			seen += 1
			var night: bool = s % 2 == 1
			var cold: bool = s >= 2
			var fits: bool = false
			for row: Dictionary in by_path.get(e.file_path[f] + "|" + String(e.file_bus[f]), []):
				var half_ok: bool = int(row["night"]) != int(not night)
				var climate_ok: bool = not cold or int(row["climate"]) != 0 or e.settle[k] >= 0
				fits = fits or (half_ok and climate_ok)
			if not fits:
				bad.append("%s state %d" % [e.file_path[f].get_file(), s])
	TestFixtures.check(res, "no emitter plays a night-only file by day, a day-only file at night or a warm file on snow",
		seen > 0 and bad.is_empty(), TestFixtures.detail(bad, seen, "emitter files"))


#Files of the rows the class at p picks by day on open ground.
static func _class_files(table: MapAmbienceTable, e: MapAmbienceEmitters, got: Dictionary) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var cls: String = got["class"]
	var bus: StringName = MapAudioBuses.POI if MapAmbienceClassifier.is_settle_class(cls) \
		else MapAudioBuses.category_of(cls)
	for row: Dictionary in table.pick(cls, int(got["nation"]), got["places"], false, bus):
		var f: int = e.file_of(String(row["path"]), bus)
		if f >= 0:
			out.append(f)
	return out


#At each fixed point an emitter within one sample of the point plays a file of its class, and outside settlements the
#loudest file on the class bus there scores from within one cell, so no class farther off outsounds it. A point off the
#play rect is read at the nearest play point, where the camera stops.
static func _case_points(res: Dictionary, table: MapAmbienceTable, e: MapAmbienceEmitters) -> void:
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var bad: Array[String] = []
	var play: Rect2 = Rect2(MapConst.PLAY_RECT).grow(-MapAmbienceEmitters.SAMPLE_PX)
	for entry: Array in MapAmbienceTests.POINTS:
		var p: Vector2 = (entry[1] as Vector2).clamp(play.position, play.end)
		var got: Dictionary = c.classify(p)
		var want: PackedInt32Array = _class_files(table, e, got)
		var held: bool = false
		for off: Vector2 in NEAR:
			var here: PackedInt32Array = e.files_at(p + off * MapAmbienceEmitters.SAMPLE_PX, 0)
			for f: int in want:
				held = held or here.has(f)
		var cls: String = got["class"]
		var near: bool = true
		if not MapAmbienceClassifier.is_settle_class(cls):
			e.set_settlement(p, p, 1024.0, 1.0, -1, 512.0)
			e.score(p, 512.0, 0.0, t.falloff_power, null)
			var bus: StringName = MapAudioBuses.category_of(cls)
			for i: int in e.top_n:
				if e.file_bus[e.top_file[i]] == bus:
					near = e.top_score[i] >= 1.0 - MapAmbienceEmitters.CELL_PX / 512.0
					break
		if not held or not near:
			bad.append("%s %s held %s near %s" % [entry[0], cls, held, near])
	TestFixtures.check(res, "each fixed point plays its own class within a sample, loudest on its bus within a cell",
		bad.is_empty(), TestFixtures.detail(bad, MapAmbienceTests.POINTS.size(), "points"))


#The top files of a score match a scan of every emitter within its reach: the loudest emitter per file, the loudest
#files, in order.
static func _case_top(res: Dictionary, e: MapAmbienceEmitters) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var bad: Array[String] = []
	var poses: int = 0
	for entry: Array in MapAmbienceTests.POINTS:
		for reach: float in REACHES:
			var p: Vector2 = entry[1]
			poses += 1
			e.set_settlement(p, p, reach, 1.0, -1, reach)
			var n: int = e.score(p, reach, 0.0, t.falloff_power, null)
			var best: Dictionary = {}
			for k: int in e.count():
				var q: Vector2 = Vector2(clampf(p.x, e.rects[k * 4], e.rects[k * 4 + 2]),
					clampf(p.y, e.rects[k * 4 + 1], e.rects[k * 4 + 3]))
				var d: float = p.distance_to(q)
				var r: float = e.reach_of(k, reach)
				if d >= r:
					continue
				for f: int in [e.files[k * 4], e.stack[k * 4]]:
					if f < 0:
						continue
					var heard: float = pow(1.0 - d / r, t.falloff_power) * e.gain[k] * e.file_lin[f]
					if heard > float(best.get(f, 0.0)):
						best[f] = heard
			var levels: Array = best.values()
			levels.sort()
			levels.reverse()
			var ok: bool = n == mini(levels.size(), e.top_file.size())
			var files: Dictionary = {}
			for i: int in n:
				files[e.top_file[i]] = true
				ok = ok and absf(e.top_heard[i] - float(levels[i])) < EPS \
					and absf(float(best.get(e.top_file[i], -1.0)) - e.top_heard[i]) < EPS
			ok = ok and files.size() == n
			if not ok:
				bad.append("%s reach %d top %d of %d" % [entry[0], int(reach), n, levels.size()])
	TestFixtures.check(res, "the top files are the loudest distinct files, each at its loudest emitter",
		bad.is_empty(), TestFixtures.detail(bad, poses, "poses"))


#Score cost over a grid of listeners at each reach: the distance checks stay under MAX_CHECKS.
static func _case_cost(res: Dictionary, e: MapAmbienceEmitters) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var notes: PackedStringArray = PackedStringArray()
	var worst: int = 0
	for reach: float in REACHES:
		var top: int = 0
		var sum: int = 0
		var usec: int = 0
		for gx: int in GRID.x:
			for gy: int in GRID.y:
				var p: Vector2 = play.position + play.size * Vector2((gx + 0.5) / GRID.x, (gy + 0.5) / GRID.y)
				var t0: int = Time.get_ticks_usec()
				e.set_settlement(p, p, reach, 1.0, -1, reach)
				e.score(p, reach, 0.3, t.falloff_power, null)
				usec = maxi(usec, Time.get_ticks_usec() - t0)
				top = maxi(top, e.checks)
				sum += e.checks
		worst = maxi(worst, top)
		notes.append("reach %d checks mean %.0f max %d usec max %d" % [int(reach), float(sum) / (GRID.x * GRID.y), top,
			usec])
	TestFixtures.check(res, "a score runs at most %d distance checks at every reach" % MAX_CHECKS, worst <= MAX_CHECKS,
		"; ".join(notes))


#One settlement plays at a time: the hovered one, else the nearest to the camera, at MapCityVolume.gain of its camera
#and cursor distances; full only zoomed in, centred and hovered, silent zoomed out.
static func _case_settlement(res: Dictionary, e: MapAmbienceEmitters) -> void:
	var at: Vector2 = MapAmbienceTests.POINTS[MapAmbienceTests.POINTS.size() - 1][1]
	var w: float = 1024.0
	var live: Array[int] = []
	for p: Vector2 in [at, at + Vector2(200, 0), at + Vector2(-300, 150), at + Vector2(0, 700)]:
		e.set_settlement(p, p, w, 1.0, -1, w)
		var n: int = 0
		for k: int in e.count():
			if e.settle[k] >= 0 and e.gain[k] > 0.0:
				n += 1
		live.append(n)
	e.set_settlement(at, at, w, 1.0, -1, w)
	var k0: int = e.playing_settlement
	var okun: int = e.settlement_id(k0) if k0 >= 0 else -2
	var inside: bool = k0 >= 0 and e.rect_of(e.settlement_emitter(k0)).has_point(at)
	e.set_settlement(at, at, w, 1.0, okun, w)
	var full: float = e.gain[e.settlement_emitter(k0)] if k0 >= 0 else -1.0
	var size: float = MapCityVolume.size_gain(e.settlement_buildings(k0)) if k0 >= 0 else -1.0
	var cam: Vector2 = at + Vector2(0.25 * w, 0)
	var mouse: Vector2 = at + Vector2(0, 0.1 * w)
	e.set_settlement(cam, mouse, w, 0.8, -1, w)
	var k1: int = e.playing_settlement
	var em: int = e.settlement_emitter(k1) if k1 >= 0 else -1
	var want: float = MapCityVolume.gain(e.settlement_buildings(k1), 0.8, e.rect_dist(em, cam) / w,
		e.rect_dist(em, mouse) / w, false) if k1 >= 0 else -2.0
	var off: float = e.gain[em] if em >= 0 else -1.0
	e.set_settlement(at, at, w, 0.0, okun, w)
	var far: float = e.gain[e.settlement_emitter(k0)] if k0 >= 0 else -1.0
	var other: int = e.settlement_id((k0 + 1) % e.settlement_count()) if k0 >= 0 else -3
	e.set_settlement(at, at, w, 1.0, other, w)
	var hovered_other: bool = e.playing_settlement >= 0 and e.settlement_id(e.playing_settlement) == other
	var silent_prev: bool = k0 >= 0 and is_zero_approx(e.gain[e.settlement_emitter(k0)])
	TestFixtures.check(res, "one settlement plays: the hovered one, else the nearest; full only close, centred, hovered",
		inside and live.max() <= 1 and live.min() >= 0 and hovered_other and silent_prev and is_equal_approx(full, size)
		and absf(off - want) < EPS and off < full and is_zero_approx(far),
		"live %s full %.3f size %.3f off %.3f want %.3f far %.3f hover %s" % [str(live), full, size, off, want, far,
		hovered_other])
