class_name MapStingTests extends RefCounted
#Map music stings: sheet load and files, delay ranges, quarter weight and reset, nation change reset, nations without
#stings, gain under the bed and sine fades, segment end gap, presence, cover hold and fade, hidden map stop, reopen
#restart and the Sting bus.
#Run: godot --headless --path . -- --map-sting-tests

const SEED: int = 7311
const DRAWS: int = 1000


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table(res)
	var view: Control = Control.new()
	host.add_child(view)
	var nation: Array[String] = ["Aerdis"]
	var stings: MapStings = MapStings.new()
	view.add_child(stings)
	stings.set_seed(SEED)
	stings.setup(view, func() -> String: return nation[0], _fake_table())
	_case_delays(res, stings)
	_case_weights(res, stings)
	_case_countdown(res, stings, nation)
	_case_silent_nations(res, stings, nation)
	_case_segment(res)
	_case_shortest(res)
	_case_gain(res, stings, nation)
	_case_cover(res, stings)
	_case_cover_fade(res, stings, nation)
	_case_hidden(res, view, stings, nation)
	view.queue_free()
	await host.get_tree().process_frame
	return TestFixtures.summarize(res, "MAP STINGS")


static func _fake_table() -> MapStingTable:
	var rows: Array[Dictionary] = [
		{"Nation": "Aerdis", "File": "a1.ogg", "Weight": "1"},
		{"Nation": "Aerdis", "File": "a2.ogg", "Weight": "2"},
		{"Nation": "Aerdis", "File": "a3.ogg", "Weight": ""},
		{"Nation": "Biruun", "File": "b1.ogg", "Weight": "1"},
	]
	return MapStingTable.from_rows(rows)


static func _case_table(res: Dictionary) -> void:
	var t: MapStingTable = MapStingTable.load_default()
	var missing: Array[String] = []
	var count: int = 0
	for n: String in t.nations():
		for row: Dictionary in t.collection(n):
			count += 1
			if not ResourceLoader.exists(str(row["file"])):
				missing.append(str(row["file"]))
	TestFixtures.check(res, "sting sheet loads and every file exists", count > 0 and missing.is_empty(),
		"rows %d missing %s" % [count, missing])
	var unknown: Array[String] = []
	var known: Array[String] = []
	for id: int in range(1, MapNations.COUNT + 1):
		known.append(MapNations.short_name_of(id))
	for n: String in t.nations():
		if not known.has(n):
			unknown.append(n)
	TestFixtures.check(res, "every sting nation is a map nation", unknown.is_empty(), str(unknown))
	TestFixtures.check(res, "Miliim has no stings", t.collection("Miliim").is_empty(),
		str(t.collection("Miliim").size()))


static func _case_delays(res: Dictionary, stings: MapStings) -> void:
	var first: Vector2 = Vector2(INF, -INF)
	var next: Vector2 = Vector2(INF, -INF)
	for i: int in range(DRAWS):
		var f: float = stings.first_delay()
		var n: float = stings.next_delay()
		first = Vector2(minf(first.x, f), maxf(first.y, f))
		next = Vector2(minf(next.x, n), maxf(next.y, n))
	TestFixtures.check(res, "first delays fall in 120..240 s",
		first.x >= 120.0 and first.y <= 240.0 and first.y - first.x > 100.0, str(first))
	TestFixtures.check(res, "later delays fall in 120..300 s",
		next.x >= 120.0 and next.y <= 300.0 and next.y - next.x > 160.0, str(next))
	var left: float = stings.time_left()
	TestFixtures.check(res, "opening the map starts a first delay on a running step timer",
		left >= 120.0 and left <= 240.0 and not stings.timer().is_stopped()
			and is_equal_approx(stings.timer().wait_time, MapStings.step_sec()),
		"left %.1f stopped %s" % [left, stings.timer().is_stopped()])


static func _case_weights(res: Dictionary, stings: MapStings) -> void:
	TestFixtures.check(res, "blank weight reads as 1", is_equal_approx(stings.weight_of("Aerdis", 2), 1.0),
		str(stings.weight_of("Aerdis", 2)))
	stings.mark_played("Aerdis", 1)
	TestFixtures.check(res, "a played sting drops to a quarter weight",
		is_equal_approx(stings.weight_of("Aerdis", 1), 0.5) and is_equal_approx(stings.weight_of("Aerdis", 0), 1.0),
		"%.2f %.2f" % [stings.weight_of("Aerdis", 1), stings.weight_of("Aerdis", 0)])
	stings.mark_played("Aerdis", 0)
	TestFixtures.check(res, "weights hold until every sting has played",
		is_equal_approx(stings.weight_of("Aerdis", 0), 0.25) and is_equal_approx(stings.weight_of("Aerdis", 1), 0.5),
		"%.2f %.2f" % [stings.weight_of("Aerdis", 0), stings.weight_of("Aerdis", 1)])
	stings.mark_played("Aerdis", 2)
	TestFixtures.check(res, "weights reset after every sting has played",
		is_equal_approx(stings.weight_of("Aerdis", 0), 1.0) and is_equal_approx(stings.weight_of("Aerdis", 1), 2.0)
			and is_equal_approx(stings.weight_of("Aerdis", 2), 1.0),
		"%.2f %.2f %.2f" % [stings.weight_of("Aerdis", 0), stings.weight_of("Aerdis", 1), stings.weight_of("Aerdis", 2)])
	var hits: Array[int] = [0, 0, 0]
	for i: int in range(DRAWS):
		hits[stings.pick("Aerdis")] += 1
	TestFixtures.check(res, "picks follow the weights", hits[1] > hits[0] and hits[1] > hits[2] and hits[0] > 0
		and hits[2] > 0, str(hits))


static func _case_countdown(res: Dictionary, stings: MapStings, nation: Array[String]) -> void:
	nation[0] = "Aerdis"
	stings.step()
	var start: float = stings.time_left()
	for i: int in range(10):
		stings.step()
	TestFixtures.check(res, "each step counts the delay down by step_sec()",
		is_equal_approx(start - stings.time_left(), 10.0 * MapStings.step_sec()),
		"%.2f -> %.2f" % [start, stings.time_left()])
	var resets: int = 0
	for i: int in range(6):
		for k: int in range(40):
			stings.step()
		nation[0] = "Biruun" if nation[0] == "Aerdis" else "Aerdis"
		stings.step()
		var left: float = stings.time_left()
		if left >= MapStings.first_sec().x and left <= MapStings.first_sec().y:
			resets += 1
	TestFixtures.check(res, "a nation change starts a fresh first delay", resets == 6 and not stings.player().playing,
		"resets %d" % resets)
	nation[0] = "Aerdis"
	stings.step()
	var fired_at: float = -1.0
	var before: float = stings.time_left()
	for i: int in range(int(MapStings.first_sec().y / MapStings.step_sec()) + 2):
		stings.step()
		if stings.time_left() > before:
			fired_at = float(i + 1) * MapStings.step_sec()
			break
		before = stings.time_left()
	var left2: float = stings.time_left()
	TestFixtures.check(res, "the first delay runs out, then a later delay starts",
		fired_at > 0.0 and fired_at <= MapStings.first_sec().y + MapStings.step_sec()
			and left2 >= MapStings.next_sec().x and left2 <= MapStings.next_sec().y,
		"fired at %.1f left %.1f" % [fired_at, left2])


static func _case_silent_nations(res: Dictionary, stings: MapStings, nation: Array[String]) -> void:
	TestFixtures.check(res, "stings play on the Sting bus", stings.player().bus == MapAudioBuses.STING,
		str(stings.player().bus))
	for n: String in ["Miliim", ""]:
		nation[0] = "Aerdis"
		stings.step()
		nation[0] = n
		stings.step()
		var cleared: bool = stings.time_left() < 0.0
		for i: int in range(int(MapStings.next_sec().y / MapStings.step_sec()) + 2):
			stings.step()
		TestFixtures.check(res, "%s clears the countdown and plays nothing" % ("open sea" if n.is_empty() else n),
			cleared and stings.time_left() < 0.0 and not stings.player().playing,
			"left %.1f playing %s" % [stings.time_left(), stings.player().playing])
	nation[0] = "Aerdis"
	stings.step()
	TestFixtures.check(res, "returning to a nation with stings starts a first delay",
		stings.time_left() >= MapStings.first_sec().x and stings.time_left() <= MapStings.first_sec().y,
		"left %.1f" % stings.time_left())


static func _case_segment(res: Dictionary) -> void:
	var fade_ok: bool = is_equal_approx(MapStings.fade_in_sec(), 10.0) and is_equal_approx(MapStings.fade_out_sec(), 15.0) \
		and MapStings.hold_sec().x >= 10.0 and MapStings.hold_sec().y <= 15.0
	TestFixtures.check(res, "sting fades in over 10 s and out over 15 s, the hold 10..15 s", fade_ok,
		"%.1f %.1f %s" % [MapStings.fade_in_sec(), MapStings.fade_out_sec(), MapStings.hold_sec()])
	var bad: Array[String] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	for i: int in range(DRAWS):
		var length: float = rng.randf_range(45.0, 240.0)
		var hold: float = rng.randf_range(MapStings.hold_sec().x, MapStings.hold_sec().y)
		var s: Dictionary = MapStings.segment(length, hold, rng.randf())
		var total: float = float(s["fade_in"]) + float(s["hold"]) + float(s["fade_out"])
		if float(s["from"]) < 0.0 or float(s["from"]) + total > length - MapStings.end_gap_sec() + 0.001 \
				or not is_equal_approx(s["hold"], hold) \
				or not is_equal_approx(s["fade_in"], MapStings.fade_in_sec()) \
				or not is_equal_approx(s["fade_out"], MapStings.fade_out_sec()) or total < 35.0 or total > 40.0:
			bad.append("%.1f %s" % [length, s])
	TestFixtures.check(res, "segments start inside the file and run 35..40 s with full fades", bad.is_empty(),
		str(bad.slice(0, 3)))
	var lo: Dictionary = MapStings.segment(100.0, 12.0, 0.0)
	var hi: Dictionary = MapStings.segment(100.0, 12.0, 1.0)
	TestFixtures.check(res, "segment starts span the spare length up to the end gap",
		is_zero_approx(float(lo["from"]))
			and is_equal_approx(float(hi["from"]) + float(hi["total"]), 100.0 - MapStings.end_gap_sec()),
		"%s %s" % [lo, hi])
	var short: Dictionary = MapStings.segment(33.7, 12.0, 0.7)
	var whole: float = float(short["fade_in"]) + float(short["hold"]) + float(short["fade_out"])
	TestFixtures.check(res, "a short file keeps full fades, cuts the hold and ends the end gap before the file end",
		is_zero_approx(float(short["from"])) and is_equal_approx(whole, 33.7 - MapStings.end_gap_sec())
			and is_equal_approx(float(short["fade_in"]), MapStings.fade_in_sec())
			and is_equal_approx(float(short["fade_out"]), MapStings.fade_out_sec()) and float(short["hold"]) < 12.0,
		str(short))
	var tiny: Dictionary = MapStings.segment(6.0, 12.0, 0.7)
	TestFixtures.check(res, "a file too short for both fades scales them down and drops the hold",
		is_zero_approx(float(tiny["hold"])) and is_equal_approx(float(tiny["total"]), 6.0 - MapStings.end_gap_sec())
			and float(tiny["fade_in"]) > 0.0 and float(tiny["fade_in"]) < MapStings.fade_in_sec(), str(tiny))


#The shortest Kathaya file at the longest hold still ends its fade out before the file end.
static func _case_shortest(res: Dictionary) -> void:
	var t: MapStingTable = MapStingTable.load_default()
	var shortest: float = INF
	for row: Dictionary in t.collection("Kathaya"):
		var stream: AudioStream = load(str(row["file"])) as AudioStream if ResourceLoader.exists(str(row["file"])) else null
		if stream != null:
			shortest = minf(shortest, stream.get_length())
	var worst: float = -INF
	for start_t: float in [0.0, 0.5, 1.0]:
		var s: Dictionary = MapStings.segment(shortest, MapStings.hold_sec().y, start_t)
		worst = maxf(worst, float(s["from"]) + float(s["total"]))
	TestFixtures.check(res, "the shortest Kathaya sting fades out before its file ends",
		is_finite(shortest) and worst <= shortest - MapStings.end_gap_sec() + 0.001,
		"length %.2f ends %.2f" % [shortest, worst])


static func _case_gain(res: Dictionary, stings: MapStings, nation: Array[String]) -> void:
	var fake: MapStingTable = stings.table
	stings.table = MapStingTable.load_default()
	nation[0] = "Kathaya"
	var file: String = stings.fire()
	var row_db: float = 0.0
	for row: Dictionary in stings.table.collection("Kathaya"):
		if str(row["file"]) == file:
			row_db = float(row["db"])
	var seg: Dictionary = stings.last_segment
	var start: float = stings.player().volume_linear
	var stream_len: float = stings.player().stream.get_length() if stings.player().stream != null else 0.0
	var pres_start: float = stings.presence()
	var pres_mid: float = -1.0
	var from_ok: bool = stings.player().get_playback_position() >= float(seg.get("from", 0.0)) - 0.05
	var tw: Tween = stings.fade()
	var full: float = MapStings.full_volume(row_db)
	var tick: float = 0.1
	var worst_in: float = 0.0
	var prev: float = start
	var t: float = 0.0
	while tw != null and t < float(seg["fade_in"]) - 0.0001:
		tw.custom_step(tick)
		t += tick
		worst_in = maxf(worst_in, absf(stings.player().volume_linear - prev))
		prev = stings.player().volume_linear
		if pres_mid < 0.0 and t >= float(seg["fade_in"]) * 0.5:
			pres_mid = stings.presence()
	var at_full: float = stings.player().volume_linear
	var pres_full: float = stings.presence()
	if tw != null:
		tw.custom_step(float(seg["hold"]) - 0.05)
	var held: float = stings.player().volume_linear
	var bus: int = AudioServer.get_bus_index(GameSettings.MUSIC_BUS)
	var at_db: float = stings.player().volume_db
	var worst_out: float = 0.0
	prev = held
	t = 0.0
	while tw != null and tw.is_valid() and t < float(seg["fade_out"]) + 1.0:
		tw.custom_step(tick)
		t += tick
		worst_out = maxf(worst_out, absf(stings.player().volume_linear - prev))
		prev = stings.player().volume_linear
	TestFixtures.check(res, "a nation with stings plays one of its own", file.contains("/Kathaya/") and from_ok, file)
	TestFixtures.check(res, "a sting sits 3 dB further under the bed than the level-with-bed gain",
		is_equal_approx(MapStings.gain_db(), -9.0), str(MapStings.gain_db()))
	TestFixtures.check(res, "a sting fades in on a sine curve from silence to the row volume plus the sting gain",
		start == 0.0 and tw != null and is_equal_approx(at_full, full)
			and is_equal_approx(full, db_to_linear(row_db + MapStings.gain_db()))
			and worst_in <= full * tick / float(seg["fade_in"]) * PI * 0.5 + 0.001,
		"start %.3f end %.3f full %.3f worst %.3f" % [start, at_full, full, worst_in])
	TestFixtures.check(res, "presence rises from 0 to 1 over the fade in",
		is_zero_approx(pres_start) and pres_mid > 0.5 and pres_mid < 1.0 and is_equal_approx(pres_full, 1.0),
		"%.2f %.2f %.2f" % [pres_start, pres_mid, pres_full])
	TestFixtures.check(res, "the segment ends the end gap before the file end",
		float(seg["from"]) + float(seg["total"]) <= stream_len - MapStings.end_gap_sec() + 0.001,
		"%s length %.2f" % [seg, stream_len])
	TestFixtures.check(res, "the sting gain sits on the player through the hold, apart from the Music bus slider",
		is_equal_approx(held, full) and absf(at_db - (row_db + MapStings.gain_db())) < 0.01 and bus >= 0,
		"player %.2f dB" % at_db)
	TestFixtures.check(res, "a sting fades out on a sine curve after its hold, then stops",
		not stings.player().playing and stings.player().volume_linear < 0.001 and is_zero_approx(stings.presence())
			and worst_out <= full * tick / float(seg["fade_out"]) * PI * 0.5 + 0.001,
		"worst %.3f playing %s" % [worst_out, stings.player().playing])
	stings.player().stop()
	stings.table = fake
	nation[0] = "Aerdis"
	stings.step()


static func _case_cover(res: Dictionary, stings: MapStings) -> void:
	var before: float = stings.time_left()
	stings.set_covered(true)
	for i: int in range(20):
		stings.step()
	var held: float = stings.time_left()
	stings.set_covered(false)
	stings.step()
	TestFixtures.check(res, "a cover holds the countdown and keeps the remaining time",
		is_equal_approx(before, held) and is_equal_approx(held - stings.time_left(), MapStings.step_sec()),
		"before %.2f held %.2f after %.2f" % [before, held, stings.time_left()])


#A GUI frame opening over a playing sting fades it out and blocks new stings until it closes.
static func _case_cover_fade(res: Dictionary, stings: MapStings, nation: Array[String]) -> void:
	var fake: MapStingTable = stings.table
	stings.table = MapStingTable.load_default()
	nation[0] = "Kathaya"
	stings.fire()
	if stings.fade() != null:
		stings.fade().custom_step(float(stings.last_segment["fade_in"]))
	var full: float = stings.player().volume_linear
	stings.set_covered(true)
	var tw: Tween = stings.fade()
	var mid_playing: bool = stings.player().playing
	var worst: float = 0.0
	var prev: float = full
	for i: int in range(int(ceil(MapStings.fade_out_sec() / MapStings.step_sec())) + 1):
		if tw != null and tw.is_valid():
			tw.custom_step(MapStings.step_sec())
		worst = maxf(worst, absf(stings.player().volume_linear - prev))
		prev = stings.player().volume_linear
	var blocked: String = stings.fire()
	TestFixtures.check(res, "a cover fades a playing sting out on a sine curve, then stops it",
		full > 0.0 and mid_playing and not stings.player().playing
			and worst <= full * MapStings.step_sec() / MapStings.fade_out_sec() * PI * 0.5 + 0.001,
		"full %.3f worst %.3f playing %s" % [full, worst, stings.player().playing])
	TestFixtures.check(res, "no sting starts while covered", blocked.is_empty() and not stings.player().playing, blocked)
	stings.set_covered(false)
	stings.table = fake
	nation[0] = "Aerdis"
	stings.step()


static func _case_hidden(res: Dictionary, view: Control, stings: MapStings, nation: Array[String]) -> void:
	var fake: MapStingTable = stings.table
	stings.table = MapStingTable.load_default()
	nation[0] = "Kathaya"
	stings.fire()
	if stings.fade() != null:
		stings.fade().custom_step(float(stings.last_segment["fade_in"]))
	var full: float = stings.player().volume_linear
	view.visible = false
	var tw: Tween = stings.fade()
	var worst: float = 0.0
	var prev: float = full
	var ticks: int = int(ceil(MapStings.fade_out_sec() / MapStings.step_sec()))
	var mid_playing: bool = stings.player().playing
	for i: int in range(ticks + 1):
		if tw != null and tw.is_valid():
			tw.custom_step(MapStings.step_sec())
		worst = maxf(worst, absf(stings.player().volume_linear - prev))
		prev = stings.player().volume_linear
	TestFixtures.check(res, "a hidden map stops the timer and clears the countdown",
		stings.timer().is_stopped() and stings.time_left() < 0.0, "left %.1f" % stings.time_left())
	TestFixtures.check(res, "a hidden map fades the sting out, then stops it",
		full > 0.0 and mid_playing and not stings.player().playing
			and worst <= full * MapStings.step_sec() / MapStings.fade_out_sec() * PI * 0.5 + 0.001,
		"full %.3f worst %.3f playing %s" % [full, worst, stings.player().playing])
	stings.table = fake
	nation[0] = "Aerdis"
	view.visible = true
	var left: float = stings.time_left()
	TestFixtures.check(res, "reopening restarts the timer and a first delay",
		left >= MapStings.first_sec().x and left <= MapStings.first_sec().y and not stings.timer().is_stopped(),
		"left %.1f stopped %s" % [left, stings.timer().is_stopped()])
