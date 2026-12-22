class_name MapAmbienceVoiceTests extends RefCounted
#The positional voice pool of the map ambience: glide steps at loud levels, a held loop kept through a short silence and
#let go after its linger, the restart count, a full pool, an unloaded stream, the smoothed pan, the wrap crossing at
#equal power and room for every top file and the underlay to wrap at once. Run from MapAmbienceTests.

const DT: float = 1.0 / 60.0
const EPS_DB: float = 0.001
const RATE: float = 30.0
const LINGER: float = 8.0
const WRAP_SEC: float = 4.0


static func run(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	_case_glide(res)
	var streams: Array[AudioStream] = []
	for path: String in table.paths():
		if streams.size() < 3 and ResourceLoader.exists(path) and not MapLoopSeams.listed(path):
			streams.append(load(path) as AudioStream)
	if streams.size() < 3:
		TestFixtures.skip(res, "voice pool cases", "fewer than three ambience files")
		return
	_case_hold(res, host, streams)
	_case_full(res, host, streams)
	_case_pan(res, host, streams[0])
	_case_wrap(res, host, table)
	_case_room(res, host, table)


static func _pool(host: Node, count: int) -> MapAmbienceVoices:
	var v: MapAmbienceVoices = MapAmbienceVoices.new(count)
	v.rng.seed = 3
	host.add_child(v)
	return v


static func _frames(v: MapAmbienceVoices, sec: float, rate: float = RATE, linger: float = LINGER) -> void:
	for i: int in ceili(sec / DT):
		v.step(DT, rate, 1.5, WRAP_SEC, linger)


#No frame at any rate, frame length or goal moves a level at or above the knee more than Max Step Db; a rise from silence
#reaches its goal, a fall reaches zero and an unlimited rate still keeps the cap.
static func _case_glide(res: Dictionary) -> void:
	var worst: float = 0.0
	var levels: Array[float] = [0.0, 0.0005, 0.02, 0.031623, 0.05, 0.2, 0.5, 1.0]
	for rate: float in [1.0, RATE, 75.0, 600.0, INF]:
		for dt: float in [DT, 0.1, 0.5]:
			for a: float in levels:
				for b: float in levels:
					var got: float = MapAmbienceVoices.glide(a, b, dt, rate, 1.5)
					if a >= MapFadeCurve.KNEE_LIN and got >= MapFadeCurve.KNEE_LIN:
						worst = maxf(worst, absf(MapFadeCurve.DB * log(got / a)))
	var up: float = 0.0
	var t_up: float = 0.0
	while up < 0.5 and t_up < 30.0:
		up = MapAmbienceVoices.glide(up, 0.5, DT, RATE, 1.5)
		t_up += DT
	var down: float = 0.5
	var t_down: float = 0.0
	while down > 0.0 and t_down < 30.0:
		down = MapAmbienceVoices.glide(down, 0.0, DT, RATE, 1.5)
		t_down += DT
	var fast: float = MapAmbienceVoices.glide(0.0, 0.01, DT, INF, 1.5)
	TestFixtures.check(res, "no glide frame moves a loud level more than 1.5 dB, and rises and falls finish",
		worst <= 1.5 + EPS_DB and is_equal_approx(up, 0.5) and t_up < 30.0 and down == 0.0 and t_down < 30.0
		and is_equal_approx(fast, 0.01), "worst %.3f dB rise %.2f s fall %.2f s" % [worst, t_up, t_down])


#A loop that falls silent and is wanted again within its linger keeps its player and play; one let go past the linger
#starts again and counts as a restart.
static func _case_hold(res: Dictionary, host: Node, streams: Array[AudioStream]) -> void:
	var v: MapAmbienceVoices = _pool(host, 4)
	v.begin_wants()
	v.want(0, 0.5, 0.0, streams[0], MapAudioBuses.LAND, 1.0)
	_frames(v, 6.0)
	var i: int = v.holder(0)
	var loud: float = v.level_of(i) if i >= 0 else 0.0
	v.begin_wants()
	_frames(v, 3.0)
	var quiet: float = v.level_of(i) if i >= 0 else 1.0
	v.begin_wants()
	v.want(0, 0.5, 0.0, streams[0], MapAudioBuses.LAND, 1.0)
	_frames(v, 2.0)
	var kept: bool = v.holder(0) == i and v.plays == 1 and v.restarts == 0
	TestFixtures.check(res, "a loop wanted again within its linger keeps its player with no restart",
		loud > 0.4 and quiet < 0.01 and kept, "loud %.3f quiet %.4f plays %d restarts %d" % [loud, quiet, v.plays,
		v.restarts])
	v.begin_wants()
	_frames(v, 2.0, RATE, 0.5)
	var gone: bool = v.holder(0) < 0
	v.begin_wants()
	v.want(0, 0.5, 0.0, streams[0], MapAudioBuses.LAND, 1.0)
	TestFixtures.check(res, "a loop let go past its linger and wanted again counts one restart",
		gone and v.plays == 2 and v.restarts == 1, "gone %s plays %d restarts %d" % [gone, v.plays, v.restarts])
	v.queue_free()


#A full pool refuses a new file until a voice falls silent and unwanted, then hands that voice over; an unloaded stream
#takes no voice.
static func _case_full(res: Dictionary, host: Node, streams: Array[AudioStream]) -> void:
	var v: MapAmbienceVoices = _pool(host, 2)
	v.begin_wants()
	var none: bool = not v.want(5, 0.5, 0.0, null, MapAudioBuses.LAND, 1.0)
	v.want(0, 0.5, 0.0, streams[0], MapAudioBuses.LAND, 1.0)
	v.want(1, 0.5, 0.0, streams[1], MapAudioBuses.LAND, 1.0)
	var refused: bool = not v.want(2, 0.5, 0.0, streams[2], MapAudioBuses.LAND, 1.0)
	_frames(v, 4.0)
	v.begin_wants()
	v.want(1, 0.5, 0.0, streams[1], MapAudioBuses.LAND, 1.0)
	_frames(v, 3.0)
	var took: bool = v.want(2, 0.5, 0.0, streams[2], MapAudioBuses.LAND, 1.0)
	TestFixtures.check(res, "a full pool refuses a file until a silent unwanted voice frees, and a null stream waits",
		none and refused and took and v.holder(0) < 0 and v.holder(1) >= 0 and v.holder(2) >= 0,
		"none %s refused %s took %s" % [none, refused, took])
	v.queue_free()


#A voice moves toward its new pan offset over frames and reaches it.
static func _case_pan(res: Dictionary, host: Node, stream: AudioStream) -> void:
	var v: MapAmbienceVoices = _pool(host, 2)
	v.begin_wants()
	v.want(0, 0.5, -400.0, stream, MapAudioBuses.LAND, 1.0)
	v.step(DT, RATE, 1.5, WRAP_SEC, LINGER)
	v.begin_wants()
	v.want(0, 0.5, 400.0, stream, MapAudioBuses.LAND, 1.0)
	var i: int = v.holder(0)
	v.step(DT, RATE, 1.5, WRAP_SEC, LINGER)
	var one: float = v.x_of(i)
	_frames(v, 2.0)
	var end: float = v.x_of(i)
	TestFixtures.check(res, "a voice glides to a new pan offset over frames with no jump",
		one > -400.0 and one < -300.0 and absf(end - 400.0) < 1.0 and is_equal_approx(v.player(i).position.x, end),
		"first %.1f end %.1f" % [one, end])
	v.queue_free()


static func _listed(table: MapAmbienceTable, count: int) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for path: String in table.paths():
		if out.size() < count and MapLoopSeams.listed(path) and ResourceLoader.exists(path):
			out.append(load(path) as AudioStream)
	return out


#A listed loop past its wrap point crosses into a copy from its head once, with summed power within -3 dB of the level
#before, no restart and one held voice after.
static func _case_wrap(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	var listed: Array[AudioStream] = _listed(table, 1)
	if listed.is_empty():
		TestFixtures.check(res, "an ambience file is listed in MapLoopSeams", false)
		return
	var stream: AudioStream = listed[0]
	var path: String = stream.resource_path
	var lead: float = WRAP_SEC + MapAmbience.sample_sec() + MapAmbience.WRAP_SLACK_SEC
	var v: MapAmbienceVoices = _pool(host, 3)
	v.begin_wants()
	v.want(0, 0.5, 0.0, stream, MapAudioBuses.LAND, lead)
	_frames(v, 8.0)
	var i: int = v.holder(0)
	var before: float = v.level_of(i)
	var fired: int = v.check_wraps(lead, MapLoopSeams.wrap_at(path, stream.get_length(), lead) + 0.01)
	var low: float = INF
	var high: float = 0.0
	for k: int in ceili((WRAP_SEC + 1.0) / DT):
		v.begin_wants()
		v.want(0, 0.5, 0.0, stream, MapAudioBuses.LAND, lead)
		fired += v.check_wraps(lead, MapLoopSeams.head(path))
		v.step(DT, RATE, 1.5, WRAP_SEC, LINGER)
		var power: float = 0.0
		for j: int in v.size():
			if v.file_of(j) == 0:
				power += v.level_of(j) * v.level_of(j)
		low = minf(low, power)
		high = maxf(high, power)
	var ref: float = before * before
	TestFixtures.check(res, "a listed loop past its wrap point crosses into its head once at equal power",
		before > 0.4 and fired == 1 and v.wraps == 1 and v.restarts == 0 and v.plays == 1 and v.holder_count(0) == 1
		and low >= ref * 0.5 and high <= ref * 1.05, "%s before %.3f fired %d low %.3f high %.3f held %d" % [
		path.get_file(), before, fired, low, high, v.holder_count(0)])
	v.queue_free()


#The ambience pool holds every top file and the underlay with each in a wrap crossing at the same time.
static func _case_room(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	var amb: MapAmbience = MapAmbience.new()
	var k: int = MapAmbienceTuning.shared().top_files + 1
	var listed: Array[AudioStream] = _listed(table, k)
	if listed.size() < k:
		TestFixtures.skip(res, "pool room for every top file in a wrap", "too few listed loops")
		amb.free()
		return
	host.add_child(amb)
	var v: MapAmbienceVoices = amb.voices()
	var lead: float = WRAP_SEC + MapAmbience.sample_sec() + MapAmbience.WRAP_SLACK_SEC
	v.begin_wants()
	var all: bool = true
	for f: int in k:
		all = all and v.want(f, 0.3, 0.0, listed[f], MapAudioBuses.LAND, lead)
	var past: float = 0.0
	for s: AudioStream in listed:
		past = maxf(past, MapLoopSeams.wrap_at(s.resource_path, s.get_length(), lead) + 0.01)
	var crossed: int = v.check_wraps(lead, past)
	TestFixtures.check(res, "the pool holds every top file and the underlay, each wrapping at once",
		all and crossed == k and v.size() >= 2 * k, "wanted %s crossed %d of %d pool %d" % [all, crossed, k, v.size()])
	amb.queue_free()
