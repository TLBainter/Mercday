class_name MapAmbienceWorldTests extends RefCounted
#Map ambience on the baked map under a rig camera, run by the real frame step: Cyfrolaef by day and night and the snow
#plain held, a still view that settles with no new loop and keeps the neutral underlay, slow border walks with no loud
#step, stop, start or restart, zoom sweeps, jitter and nudges with no restart, a GUI cover and a hidden map, and the
#change latency of jumps and slow pans. Run from MapAmbienceTests.

const FRAME_DT: float = 1.0 / 60.0
const ZOOM: float = 2.0
#Calendar day and hour the climate reads, a winter afternoon.
const DAY: int = 285
const HOUR: int = 13
const CYF_IN: Vector2 = Vector2(1875, 1725)
const SNOW_PLAIN: Vector2 = Vector2(1450, 850)
#Border walks at Walk Speed image pixels a second, each way: Vaernebo into Suorr and Vaernebo into Miliim.
const WALKS: Array = [[Vector2(1700, 800), Vector2(2250, 800)], [Vector2(1300, 760), Vector2(1300, 1150)]]
const WALK_SPEED: float = 120.0
const WALK_ZOOM: float = 1.5
#A frame step of over Step Db at or above Loud Lin, a stop above Stop Lin or a start above Start Lin is a cut.
const STEP_DB: float = 1.5
const LOUD_LIN: float = 0.031623
const STOP_LIN: float = 0.001
const START_LIN: float = 0.01
#Spots the still and small move cases hold: a border, a forest, a lake shore, the sea off Vaernebo and a city.
const SPOTS: Array[Vector2] = [Vector2(1960, 800), Vector2(1280, 880), Vector2(2150, 1550), Vector2(2250, 750),
	Vector2(1200, 900)]
const JITTER_PX: Array[float] = [1.0, 3.0, 8.0]
#Seconds a still view holds before it counts as settled, then the seconds it is watched.
const SETTLE_SEC: float = 14.0
const WATCH_SEC: float = 6.0
#[label, from, to, image px a second (0: a jump)]
const LATENCY: Array = [["jump sea to forest", Vector2(4575, 2475), Vector2(4500, 800), 0.0],
	["jump forest to sea", Vector2(4500, 800), Vector2(4575, 2475), 0.0],
	["jump coast to tundra", Vector2(2250, 400), Vector2(3100, 800), 0.0],
	["slow pan walk south", Vector2(1300, 760), Vector2(1300, 1150), 40.0],
	["slow pan walk east", Vector2(1700, 800), Vector2(2250, 800), 40.0]]
#Largest seconds from a jump to its first heard change, and from a slow pan's class change to its first heard change
#and to its settle.
const JUMP_FIRST_SEC: float = 0.3
const PAN_FIRST_SEC: float = 2.0
const JUMP_SETTLE_SEC: float = 6.0
const PAN_SETTLE_SEC: float = 14.0

static var _warm: MapAmbienceWarm = null


static func run(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "map ambience on the baked map", "no map bake")
		return
	var climate: MapClimate = MapClimate.from_baked()
	climate.set_time(DAY * TrynnCalendar.MINUTES_PER_DAY + HOUR * TrynnCalendar.MINUTES_PER_HOUR)
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default(climate)
	_load_warm(table)
	_case_holds(res, host, table, c)
	_case_still(res, host, table, c)
	_case_border_walk(res, host, table, c)
	_case_small_moves(res, host, table, c)
	_case_cover(res, host, table, c)
	_case_hidden(res, host, table, c)
	_case_latency(res, host, table, c)


#Every table and neutral stream loaded once on the loader thread for all rigs.
static func _load_warm(table: MapAmbienceTable) -> void:
	if _warm != null:
		return
	_warm = MapAmbienceWarm.new()
	var all: PackedStringArray = table.paths()
	all.append_array(MapAmbienceNeutralTable.shared().paths())
	_warm.request(all)
	var until: int = Time.get_ticks_msec() + 60000
	while _warm.pending() > 0 and Time.get_ticks_msec() < until:
		OS.delay_msec(10)
		_warm.poll()


#Rig camera and active ambience over at: [viewport, camera, ambience, day night].
static func _rig(host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier, at: Vector2, night: bool,
		zoom: float = ZOOM) -> Array:
	var vp: SubViewport = MapCameraTests._rig(host)
	var cam: MapCamera = vp.get_node("Camera") as MapCamera
	cam.field = MapData.cam_field()
	cam.start_zoom = zoom
	var dn: MapDayNight = MapDayNight.new()
	dn._shown = 1.0 if night else 0.0
	dn._from_min = 0.0 if night else 720.0
	dn._to_min = dn._from_min
	var amb: MapAmbience = MapAmbience.new()
	amb.table = table
	amb.neutral = MapAmbienceNeutralTable.shared()
	amb.classifier = c
	amb.emitters = MapAmbienceEmitterTests.shared()
	amb.warm = _warm
	amb.rng.seed = 11
	amb._camera = cam
	cam.moved.connect(amb._wake)
	amb._day = dn
	host.add_child(amb)
	cam.set_target(at)
	cam.settle()
	amb.set_active(true)
	amb.finish_cycle()
	return [vp, cam, amb, dn]


static func _drop(rig: Array) -> void:
	var amb: MapAmbience = rig[2]
	amb.set_active(false)
	amb.queue_free()
	(rig[0] as Node).queue_free()
	(rig[3] as Node).queue_free()


static func _watch_new() -> Dictionary:
	return {"prev": {}, "mute": false, "steps": 0, "stops": 0, "starts": 0, "clock": 0.0, "notes": {}}


#Moves the camera from a to b over sec seconds at frame steps, easing zoom to zoom when above 0 and shaking it by up to
#jitter pixels a frame, stepping the ambience and watching every voice each frame when w is given.
static func _move(rig: Array, w: Dictionary, a: Vector2, b: Vector2, sec: float, zoom: float = 0.0, jitter: float = 0.0,
		rng: RandomNumberGenerator = null) -> void:
	var cam: MapCamera = rig[1]
	var amb: MapAmbience = rig[2]
	var n: int = ceili(sec / FRAME_DT)
	var z0: float = cam.zoom_target()
	for i: int in n:
		var p: Vector2 = a.lerp(b, float(i + 1) / float(n))
		if jitter > 0.0 and rng != null:
			p += Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter))
		if zoom > 0.0:
			cam._zoom_to = lerpf(z0, zoom, float(i + 1) / float(n))
		cam.set_target(p)
		cam.settle()
		amb.step(FRAME_DT)
		if not w.is_empty():
			w["clock"] = float(w["clock"]) + FRAME_DT
			_watch(amb, w)


#Counts loud steps, audible stops and audible starts of every voice since the last frame.
static func _watch(amb: MapAmbience, w: Dictionary) -> void:
	var prev: Dictionary = w["prev"]
	var v: MapAmbienceVoices = amb.voices()
	for i: int in v.size():
		var f: int = v.file_of(i)
		var lv: float = v.level_of(i) if f >= 0 else 0.0
		var was: Array = prev.get(i, [-1, 0.0])
		if int(was[0]) >= 0 and int(was[0]) != f and float(was[1]) > STOP_LIN:
			_flag(w, "stops", "stop %d %.4f" % [was[0], was[1]])
		if f >= 0 and int(was[0]) != f and lv > START_LIN:
			_flag(w, "starts", "start %d %.4f" % [f, lv])
		elif f >= 0 and int(was[0]) == f and maxf(lv, float(was[1])) > LOUD_LIN:
			var d: float = absf(linear_to_db(maxf(lv, LOUD_LIN)) - linear_to_db(maxf(float(was[1]), LOUD_LIN)))
			if d > STEP_DB + 0.001:
				_flag(w, "steps", "step %d %.4f to %.4f at %.2f" % [f, was[1], lv, w["clock"]])
		prev[i] = [f, lv]


static func _flag(w: Dictionary, kind: String, note: String) -> void:
	if w["mute"]:
		return
	w[kind] = int(w[kind]) + 1
	if not w["notes"].has(kind):
		w["notes"][kind] = note


#File name of the loudest voice on bus; blank when none.
static func _loudest(amb: MapAmbience, bus: StringName) -> String:
	var v: MapAmbienceVoices = amb.voices()
	var best: float = 0.0
	var out: String = ""
	for i: int in v.size():
		var f: int = v.file_of(i)
		if f >= 0 and amb.emitters.file_bus[f] == bus and v.level_of(i) > best:
			best = v.level_of(i)
			out = amb.emitters.file_path[f].get_file()
	return out


#Inside Cyfrolaef the loudest Land voice is its day or night loop; on the snow plain it is the snow plain loop.
static func _case_holds(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var got: PackedStringArray = PackedStringArray()
	var ok: bool = true
	for night: bool in [false, true]:
		var rig: Array = _rig(host, table, c, CYF_IN, night)
		_move(rig, {}, CYF_IN, CYF_IN, 10.0)
		var land: String = _loudest(rig[2], MapAudioBuses.LAND)
		got.append("cyfrolaef %s %s" % ["night" if night else "day", land])
		ok = ok and land.contains("Cyfrolaef-Ambience-Night" if night else "Cyfrolaef-Ambience-Loop")
		_drop(rig)
	var snow: Array = _rig(host, table, c, SNOW_PLAIN, false)
	_move(snow, {}, SNOW_PLAIN, SNOW_PLAIN, 10.0)
	var plain: String = _loudest(snow[2], MapAudioBuses.LAND)
	got.append("snow plain %s" % plain)
	ok = ok and plain.contains("Snowy-Plain")
	_drop(snow)
	TestFixtures.check(res, "Cyfrolaef plays its day and night loop loudest on land, the snow plain its snow loop", ok,
		" | ".join(got))


#A still view settles: after SETTLE_SEC no loop starts, none restarts and every voice sits within 1 dB of its goal.
static func _case_still(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var bad: Array[String] = []
	var quiet: Array[String] = []
	for at: Vector2 in SPOTS:
		var rig: Array = _rig(host, table, c, at, false, WALK_ZOOM)
		var amb: MapAmbience = rig[2]
		_move(rig, {}, at, at, SETTLE_SEC)
		var plays: int = amb.plays
		var restarts: int = amb.voices().restarts
		_move(rig, {}, at, at, WATCH_SEC)
		var v: MapAmbienceVoices = amb.voices()
		var off: float = 0.0
		for i: int in v.size():
			if v.file_of(i) >= 0 and not v.wrapping_out(i) and v.goal_of(i) >= MapFadeCurve.KNEE_LIN:
				off = maxf(off, absf(linear_to_db(maxf(v.level_of(i), 0.0001)) - linear_to_db(v.goal_of(i))))
		if amb.plays != plays or v.restarts != restarts or off > 1.0:
			bad.append("%s plays +%d restarts +%d off %.2f dB" % [at, amb.plays - plays, v.restarts - restarts, off])
		var under: float = _underlay_level(amb)
		if under < 0.0:
			quiet.append("%s underlay %.4f" % [at, under])
		_drop(rig)
	TestFixtures.check(res, "a still view settles with no new loop, no restart and every voice at its goal",
		bad.is_empty(), TestFixtures.detail(bad, SPOTS.size(), "spots"))
	TestFixtures.check(res, "a still view keeps the neutral underlay playing at its gain", quiet.is_empty(),
		TestFixtures.detail(quiet, SPOTS.size(), "spots"))


#Level of the neutral underlay voice once still, or a negative value when it is missing or under half its gain.
static func _underlay_level(amb: MapAmbience) -> float:
	var f: int = amb._underlay_file(0.0)
	if f < 0:
		return -1.0
	var want: float = amb._tuning().neutral_gain * amb.emitters.file_lin[f]
	var v: MapAmbienceVoices = amb.voices()
	for i: int in v.size():
		if v.file_of(i) == f:
			return v.level_of(i) if v.level_of(i) >= 0.5 * want else -v.level_of(i) - 0.0001
	return -1.0


#Slow walks across the Vaernebo borders by day and night, each way: no loud step over 1.5 dB, no audible stop or start,
#no restart.
static func _case_border_walk(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var w: Dictionary = _watch_new()
	var restarts: int = 0
	var top_db: float = 0.0
	for night: bool in [false, true]:
		for walk: Array in WALKS:
			for back: bool in [false, true]:
				var a: Vector2 = walk[1] if back else walk[0]
				var b: Vector2 = walk[0] if back else walk[1]
				var rig: Array = _rig(host, table, c, a, night, WALK_ZOOM)
				var amb: MapAmbience = rig[2]
				w["prev"] = {}
				w["mute"] = true
				_move(rig, w, a, a, 3.0)
				w["mute"] = false
				amb.voices().reset_watch()
				_move(rig, w, a, b, (b - a).length() / WALK_SPEED)
				_move(rig, w, b, b, 4.0)
				restarts += amb.voices().restarts
				top_db = maxf(top_db, amb.voices().top_step_db)
				_drop(rig)
	TestFixtures.check(res, "slow walks across the Vaernebo borders never step a loud loop over 1.5 dB, cut or restart",
		w["steps"] == 0 and w["stops"] == 0 and w["starts"] == 0 and restarts == 0 and top_db <= STEP_DB + 0.001,
		"steps %d stops %d starts %d restarts %d top step %.2f dB first %s" % [w["steps"], w["stops"], w["starts"],
		restarts, top_db, w["notes"]])


#Zoom sweeps, a zoom wobble, jitter of 1 to 8 pixels and short nudges about one spot never restart a loop file.
static func _case_small_moves(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var bad: Array[String] = []
	var top_db: float = 0.0
	for at: Vector2 in SPOTS:
		var rig: Array = _rig(host, table, c, at, false, WALK_ZOOM)
		var cam: MapCamera = rig[1]
		var amb: MapAmbience = rig[2]
		_move(rig, {}, at, at, 3.0)
		amb.voices().reset_watch()
		_move(rig, {}, at, at, 4.0, 2.0)
		_move(rig, {}, at, at, 4.0, 1.0)
		for k: int in 6:
			_move(rig, {}, at, at, 0.8, WALK_ZOOM + (0.12 if k % 2 == 0 else -0.12))
		for px: float in JITTER_PX:
			_move(rig, {}, at, at, 3.0, 0.0, px, rng)
		var view: float = cam.view_rect_img().size.x
		for k: int in 4:
			var to: Vector2 = at + Vector2(0.1 * view * (1.0 if k % 2 == 0 else -1.0), 0.0)
			_move(rig, {}, at, to, 0.5)
			_move(rig, {}, to, at, 0.5)
			_move(rig, {}, at, at, 1.0)
		top_db = maxf(top_db, amb.voices().top_step_db)
		if amb.voices().restarts > 0:
			bad.append("%s restarts %d" % [at, amb.voices().restarts])
		_drop(rig)
	TestFixtures.check(res, "zoom sweeps, jitter and small nudges never restart a loop or step it over 1.5 dB",
		bad.is_empty() and top_db <= STEP_DB + 0.001, "top step %.2f dB %s" % [top_db,
		TestFixtures.detail(bad, SPOTS.size(), "spots")])


#A cover ducks the primary bus to Cover Primary Gain and the rest to Cover Gain with every loop kept, and lifting it
#raises the same loops with no new play.
static func _case_cover(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var at: Vector2 = SPOTS[3]
	var rig: Array = _rig(host, table, c, at, false, WALK_ZOOM)
	var amb: MapAmbience = rig[2]
	var v: MapAmbienceVoices = amb.voices()
	var got: Array[bool] = []
	var note: Callable = func(on: bool) -> void: got.append(on)
	amb.covered_changed.connect(note)
	_move(rig, {}, at, at, 8.0)
	amb.tick_now()
	var goals: Dictionary = {}
	for i: int in v.size():
		if v.goal_of(i) > 0.0:
			goals[v.file_of(i)] = v.goal_of(i)
	var plays: int = amb.plays
	amb.set_covered(true)
	amb.tick_now()
	var ratio_ok: bool = not goals.is_empty() and not amb.primary_bus().is_empty()
	for i: int in v.size():
		var f: int = v.file_of(i)
		if goals.has(f) and not v.wrapping_out(i):
			var want: float = t.cover_primary_gain if amb.emitters.file_bus[f] == amb.primary_bus() else t.cover_gain
			ratio_ok = ratio_ok and absf(v.goal_of(i) / float(goals[f]) - want) < 0.01
	_move(rig, {}, at, at, 6.0)
	amb.set_covered(false)
	_move(rig, {}, at, at, 8.0)
	var back: bool = amb.plays == plays and v.restarts == 0 and got == [true, false]
	for f: int in goals:
		back = back and v.holder(f) >= 0
	TestFixtures.check(res, "a cover ducks the primary bus and the rest and lifting it keeps every loop with no new play",
		ratio_ok and back, "ratios %s back %s plays +%d signals %s" % [ratio_ok, back, amb.plays - plays, got])
	amb.covered_changed.disconnect(note)
	_drop(rig)


#A hidden map fades every voice out within Hide Fade Sec and lets the frame step stop.
static func _case_hidden(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var at: Vector2 = SPOTS[1]
	var rig: Array = _rig(host, table, c, at, false, WALK_ZOOM)
	var amb: MapAmbience = rig[2]
	_move(rig, {}, at, at, 8.0)
	var loud: float = 0.0
	for i: int in amb.voices().size():
		loud = maxf(loud, amb.voices().level_of(i))
	amb.set_active(false)
	var left: int = 0
	for i: int in ceili((MapAmbienceTuning.shared().hide_fade_sec * 1.5) / FRAME_DT):
		amb.step(FRAME_DT)
	for i: int in amb.voices().size():
		if amb.voices().file_of(i) >= 0:
			left += 1
	TestFixtures.check(res, "a hidden map fades every voice out and stops its frame step",
		loud > 0.0 and left == 0 and not amb.is_processing(), "loud %.3f left %d processing %s" % [loud, left,
		amb.is_processing()])
	_drop(rig)


#dB of every voice by index, floored at -60.
static func _levels(amb: MapAmbience) -> PackedFloat32Array:
	var v: MapAmbienceVoices = amb.voices()
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(v.size())
	for i: int in v.size():
		out[i] = maxf(linear_to_db(maxf(v.level_of(i), 0.000001)), -60.0) if v.file_of(i) >= 0 else -60.0
	return out


static func _gap(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s: float = 0.0
	for i: int in a.size():
		s += absf(a[i] - b[i])
	return s


#Seconds from a jump (or a slow pan's first class change) to the first frame whose voice levels differ by over 1 dB in
#sum from the frame before it, and to the last frame over 1 dB from the final levels.
static func _case_latency(res: Dictionary, host: Node, table: MapAmbienceTable, c: MapAmbienceClassifier) -> void:
	var rows: PackedStringArray = PackedStringArray()
	var ok: bool = true
	for cs: Array in LATENCY:
		var a: Vector2 = cs[1]
		var b: Vector2 = cs[2]
		var speed: float = cs[3]
		var rig: Array = _rig(host, table, c, a, false, WALK_ZOOM)
		var cam: MapCamera = rig[1]
		var amb: MapAmbience = rig[2]
		_move(rig, {}, a, a, 6.0)
		var trace: Array[PackedFloat32Array] = []
		var t0: float = 0.0 if speed <= 0.0 else -1.0
		var cls0: String = String(c.classify(a)["class"])
		var n: int = 0 if speed <= 0.0 else ceili((b - a).length() / speed / FRAME_DT)
		var base: PackedFloat32Array = _levels(amb)
		for i: int in n + ceili(10.0 / FRAME_DT):
			var p: Vector2 = b if speed <= 0.0 else a.lerp(b, minf(float(i + 1) / float(n), 1.0))
			cam.set_target(p)
			cam.settle()
			amb.step(FRAME_DT)
			trace.append(_levels(amb))
			if t0 < 0.0 and String(c.classify(p)["class"]) != cls0:
				t0 = (i + 1) * FRAME_DT
				base = trace[maxi(trace.size() - 2, 0)]
		var first: float = -1.0
		var settle: float = -1.0
		var last: PackedFloat32Array = trace[trace.size() - 1]
		for i: int in trace.size():
			var at: float = (i + 1) * FRAME_DT
			if t0 >= 0.0 and at >= t0 and first < 0.0 and _gap(trace[i], base) > 1.0:
				first = at - t0
			if _gap(trace[i], last) > 1.0:
				settle = at - maxf(t0, 0.0)
		rows.append("%s first %.3f settle %.3f" % [cs[0], first, settle])
		if speed <= 0.0:
			ok = ok and first >= 0.0 and first <= JUMP_FIRST_SEC and settle <= JUMP_SETTLE_SEC
		else:
			ok = ok and first >= 0.0 and first <= PAN_FIRST_SEC and settle <= PAN_SETTLE_SEC
		_drop(rig)
	TestFixtures.check(res, "jumps are heard within %.1f s, slow pans within %.1f s of a class change and settle in %.0f s" % [
		JUMP_FIRST_SEC, PAN_FIRST_SEC, PAN_SETTLE_SEC], ok, " | ".join(rows))
