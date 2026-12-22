class_name MapAmbiencePauseTests extends RefCounted
#The Ambience trim on the map buses, the Creature column of both ambience tables, and the paused-clock fade: its 0.5
#and 0.25 targets, the way back to full, the per-frame step cap, the same curve at any frame rate, the per-voice gain
#by Creature flag with no restart, and the clock the map ambience follows. Run from MapAmbienceTests.

const EPS_DB: float = 0.001
const CREATURE_FILE: String = "SFX_Forest-Night-Normal_Creatures.ogg"
const PLAIN_FILE: String = "SFX_Seaside-Loop.ogg"


static func run(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	_case_trim(res)
	_case_creature_column(res, table)
	_case_targets(res)
	_case_step_cap(res)
	_case_frame_rate(res)
	_case_voices(res, host, table)
	_case_clock(res, host)


#Every bus under the Ambience bus sits Ambience Trim Db (-6) under the zoom gain at every zoom; Sting and the Ambience
#bus itself keep theirs.
static func _case_trim(res: Dictionary) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var parent: float = MapZoomVolume.applied(&"Ambience")
	var bad: Array[String] = []
	for zoom_t: float in [0.0, 0.5, 1.0]:
		var g: float = MapZoomVolume.gain(zoom_t)
		MapZoomVolume.apply(g)
		for bus: StringName in MapZoomVolume.BUSES:
			if AudioServer.get_bus_index(bus) < 0:
				continue
			var want: float = linear_to_db(g) + (t.ambience_trim_db if bus != MapAudioBuses.STING else 0.0)
			var got: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
			if absf(got - want) > EPS_DB:
				bad.append("%s at %.1f: %.2f dB" % [bus, zoom_t, got])
	MapZoomVolume.apply(1.0)
	TestFixtures.check(res, "every bus under Ambience sits 6 dB under the zoom gain at every zoom, Sting does not",
		is_equal_approx(t.ambience_trim_db, -6.0) and is_equal_approx(MapZoomVolume.trim_db(MapAudioBuses.LAND), -6.0)
		and is_zero_approx(MapZoomVolume.trim_db(MapAudioBuses.STING)) and bad.is_empty()
		and is_equal_approx(MapZoomVolume.applied(&"Ambience"), parent), str(bad))


#Both tables read Creature: 1 is a creature loop, 0 or blank none, anything else an error; a file carries one flag.
static func _case_creature_column(res: Dictionary, table: MapAmbienceTable) -> void:
	var raw: Array[Dictionary] = TsvReader.load_header_rows(MapAmbienceTable.TSV_PATH)
	var has_col: bool = not raw.is_empty() and raw[0].has("Creature")
	var flags: Dictionary = {}
	var mixed: Array[String] = []
	for row: Dictionary in table.rows:
		var file: String = String(row["path"]).get_file()
		if flags.has(file) and flags[file] != row["creature"]:
			mixed.append(file)
		flags[file] = row["creature"]
	TestFixtures.check(res, "MapAmbience.tsv reads a Creature flag per row, one flag per file", has_col
		and table.errors.is_empty() and flags.get(CREATURE_FILE, false) == true
		and flags.get(PLAIN_FILE, true) == false and mixed.is_empty(), "col %s mixed %s" % [has_col, mixed])
	var base: Dictionary = {"Class": "forest", "Night": "Any", "File": "a.ogg", "_row": 2}
	var rows: Array[Dictionary] = []
	for cell: String in ["1", "0", "", "2"]:
		var d: Dictionary = base.duplicate()
		d["Creature"] = cell
		rows.append(d)
	var parsed: MapAmbienceTable = MapAmbienceTable.from_rows(rows)
	var got: Array = parsed.rows.map(func(r: Dictionary) -> bool: return r["creature"])
	TestFixtures.check(res, "Creature 1 is a creature, 0 and blank are not, 2 is an error",
		got == [true, false, false] and parsed.errors.size() == 1, "%s %s" % [got, parsed.errors])
	var n: MapAmbienceNeutralTable = MapAmbienceNeutralTable.shared()
	var n_rows: Array[Dictionary] = [{"Category": "Land", "Night": "Any", "File": "a.ogg", "Creature": "yes", "_row": 2},
		{"Category": "Land", "Night": "Any", "File": "b.ogg", "Creature": "1", "_row": 3}]
	var bad_n: MapAmbienceNeutralTable = MapAmbienceNeutralTable.from_rows(n_rows)
	var all_have: bool = n.rows.all(func(r: Dictionary) -> bool: return r.has("creature"))
	TestFixtures.check(res, "MapAmbienceNeutral.tsv reads its Creature column", n.errors.is_empty() and all_have
		and bad_n.errors.size() == 1 and bad_n.rows.size() == 1 and bad_n.rows[0]["creature"] == true,
		"%s %s" % [n.errors, bad_n.errors])


static func _run(p: MapAmbiencePause, sec: float, dt: float, paused: bool) -> float:
	var worst: float = 0.0
	for i: int in roundi(sec / dt):
		var a: float = p.plain_db
		var b: float = p.creature_db
		p.step(dt, paused)
		worst = maxf(worst, maxf(absf(p.plain_db - a), absf(p.creature_db - b)))
	return worst


#A paused clock settles plain voices at 0.5 and creature voices at 0.25; a running one brings both back to 1 exactly.
static func _case_targets(res: Dictionary) -> void:
	var p: MapAmbiencePause = MapAmbiencePause.new()
	var start: bool = is_equal_approx(p.gain(false), 1.0) and is_equal_approx(p.gain(true), 1.0)
	_run(p, 0.8, 1.0 / 60.0, true)
	var at_tau: float = p.plain_db
	_run(p, 9.2, 1.0 / 60.0, true)
	var down: Vector2 = Vector2(p.gain(false), p.gain(true))
	TestFixtures.check(res, "a paused clock fades plain voices to 0.5 and creature voices to 0.25",
		start and absf(down.x - 0.5) < 0.001 and absf(down.y - 0.25) < 0.001
		and absf(at_tau - linear_to_db(0.5) * (1.0 - exp(-1.0))) < 0.05,
		"plain %.4f creature %.4f at tau %.3f dB" % [down.x, down.y, at_tau])
	_run(p, 10.0, 1.0 / 60.0, false)
	TestFixtures.check(res, "a running clock fades both back to 1", p.gain(false) == 1.0 and p.gain(true) == 1.0,
		"plain %.4f creature %.4f" % [p.gain(false), p.gain(true)])


#No step moves a pause gain more than Max Step Db, at 60 fps, on a long frame or with the shortest fade.
static func _case_step_cap(res: Dictionary) -> void:
	var cap: float = MapAmbienceTuning.shared().max_step_db
	var worst: float = 0.0
	for dt: float in [1.0 / 144.0, 1.0 / 60.0, 1.0 / 30.0, 0.25, 1.0]:
		var p: MapAmbiencePause = MapAmbiencePause.new()
		worst = maxf(worst, _run(p, 6.0, dt, true))
		worst = maxf(worst, _run(p, 6.0, dt, false))
	var quick_rows: Array[Dictionary] = [{"Key": "Pause Fade Sec", "Value": "0.05"}]
	var quick: MapAmbienceTuning = MapAmbienceTuning.from_rows(quick_rows)
	var q: MapAmbiencePause = MapAmbiencePause.new()
	q.tuning = quick
	var quick_worst: float = maxf(_run(q, 2.0, 1.0 / 30.0, true), _run(q, 2.0, 1.0 / 30.0, false))
	TestFixtures.check(res, "no pause fade step moves a voice more than 1.5 dB",
		worst <= cap + EPS_DB and quick_worst <= cap + EPS_DB and quick_worst > cap - 0.01 and is_equal_approx(cap, 1.5),
		"worst %.3f quick %.3f dB" % [worst, quick_worst])


#The fade reads the same dB after the same real seconds at 30, 60 and 120 fps.
static func _case_frame_rate(res: Dictionary) -> void:
	var got: Array[float] = []
	for fps: float in [30.0, 60.0, 120.0]:
		var p: MapAmbiencePause = MapAmbiencePause.new()
		_run(p, 0.6, 1.0 / fps, true)
		got.append(p.creature_db)
		_run(p, 0.3, 1.0 / fps, false)
		got.append(p.creature_db)
	var spread: float = maxf(absf(got[0] - got[2]), absf(got[0] - got[4]))
	var back: float = maxf(absf(got[1] - got[3]), absf(got[1] - got[5]))
	TestFixtures.check(res, "the pause fade is the same at 30, 60 and 120 fps", spread < 0.01 and back < 0.01
		and got[0] < -5.0, "%s" % [got])


#Each voice takes the pause gain of its Creature flag on top of its glided level, and pause and resume start no loop.
static func _case_voices(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	var paths: Array[String] = ["", ""]
	for path: String in table.paths():
		if ResourceLoader.exists(path):
			if path.get_file() == CREATURE_FILE:
				paths[0] = path
			elif path.get_file() == PLAIN_FILE:
				paths[1] = path
	if paths.has(""):
		TestFixtures.skip(res, "pause gain per voice", "creature or plain file missing")
		return
	var v: MapAmbienceVoices = MapAmbienceVoices.new(4)
	host.add_child(v)
	var p: MapAmbiencePause = MapAmbiencePause.new()
	var levels: Array[float] = []
	for phase: bool in [false, true, false]:
		for i: int in 600:
			p.step(1.0 / 60.0, phase)
			v.pause_gain = p.gain(false)
			v.pause_creature_gain = p.gain(true)
			v.begin_wants()
			v.want(0, 0.8, 0.0, load(paths[0]) as AudioStream, MapAudioBuses.LAND, 1.0, true)
			v.want(1, 0.8, 0.0, load(paths[1]) as AudioStream, MapAudioBuses.WATER, 1.0, false)
			v.step(1.0 / 60.0, 30.0, 1.5, 4.0, 8.0)
		var c: int = v.holder(0)
		var n: int = v.holder(1)
		levels.append(v.player(c).volume_linear / v.level_of(c))
		levels.append(v.player(n).volume_linear / v.level_of(n))
	var want: Array[float] = [1.0, 1.0, 0.25, 0.5, 1.0, 1.0]
	var ok: bool = true
	for k: int in want.size():
		ok = ok and absf(levels[k] - want[k]) < 0.002
	TestFixtures.check(res, "creature voices take 0.25 and plain voices 0.5 while paused, with no loop restarted",
		ok and v.plays == 2 and v.restarts == 0, "gains %s plays %d restarts %d" % [levels, v.plays, v.restarts])
	v.queue_free()


#The map ambience follows its clock: paused fades the voice gains down by real seconds, running brings them back.
static func _case_clock(res: Dictionary, host: Node) -> void:
	var amb: MapAmbience = MapAmbience.new()
	var c: ClockRunner = ClockRunner.new()
	amb.clock = c
	host.add_child(amb)
	c.speed = ClockRunner.Speed.PAUSE
	var paused: bool = amb.clock_paused()
	for i: int in 600:
		amb.step_pause(1.0 / 60.0)
	var down: Vector2 = Vector2(amb.voices().pause_gain, amb.voices().pause_creature_gain)
	c.speed = ClockRunner.Speed.PLAY
	var running: bool = not amb.clock_paused()
	for i: int in 600:
		amb.step_pause(1.0 / 60.0)
	var up: Vector2 = Vector2(amb.voices().pause_gain, amb.voices().pause_creature_gain)
	TestFixtures.check(res, "the map ambience quiets its voices while its clock is paused and restores them on play",
		paused and running and absf(down.x - 0.5) < 0.01 and absf(down.y - 0.25) < 0.01 and up == Vector2.ONE,
		"down %s up %s" % [down, up])
	amb.queue_free()
	c.free()
