extends RefCounted
#Headless map timing at VERY_FAST: phase ms of the 2 hour night ticks, the dawn tick that lands on DAY_START and DAY_TICKS
#day ticks, the zone scan skip off and on over the dawn tick and one day tick, the posting round split, then camera
#flights under an unbounded and the default chunk add budget, then EFFECT, PRECIP, AMBIENCE, WEATHERSIM, WEATHERVIEW,
#WEATHERSTACK, NATIONLOOK, CYFMIST and CYFTENDRIL rows.
#Run: godot --headless --path . -- --map-tick-timing
#Headless streamed chunks load inline in MapLayer._process under the add budget; a window loads them on threads, so
#the CHUNK rows split one chunk into its load (thread work in a window) and its add (main thread in both).
#callee_ms is the camera and callee work of one frame; whole_ms is the gap between frames, MapLayer._process included.
#labels_n counts the label refreshes of a tick and labels_mean is their ms per refresh. Phase cells are whole ms with
#the sections they hold; camp_n counts light map uploads; build_pf and push_pf are the ease build and pose push ms per
#settling frame. Map views the host scene holds lose their clock ticked links while the probe runs, so every phase
#times the probe's own map alone.

const VIEW_SCENE: String = "res://Scenes/Map/MapView.tscn"
const DAY_TICKS: int = 10
const TICK_CAP: int = 60
const EASE_FRAME_CAP: int = 2000
const ROUNDS: int = 3
const PART_SEEDS: Array[int] = [7, 8, 9, 10]
const FLY_DT: float = 1.0 / 60.0
const FLY_FRAME_CAP: int = 1200
const SLOW_FRAME_MS: float = 50.0
const EFFECT_FRAMES: int = 30
const EFFECT_MOVES: int = 20
const EFFECT_MOVE_PX: float = 40.0
const AMB_GRID: Vector2i = Vector2i(8, 5)
#Seconds of each pan the AMBIENCE frame rows step through.
const AMB_PAN_SEC: float = 6.0
#Seconds the AMBIENCE show row waits at most for the first loop start.
const AMB_STILL_SEC: float = 1.0
#Seconds the AMBIENCE show row lets every loop fade out while the map is hidden.
const AMB_HIDE_SEC: float = 4.0
#Runs of the AMBIENCE rows when only "amb" runs.
const AMB_RUNS: int = 6
#Image px of the Cyfrolaef centre and the CYFMIST spots: the Yrspholahs crater, the centre, inside the north wall and
#far south of the walls, where the low zoom looks north across the whole bank.
const CYF_CENTRE: Vector2 = Vector2(1479.0, 1574.0)
const CYF_SPOTS: Dictionary = {"crater": Vector2(1175.0, 1635.0), "centre": CYF_CENTRE, "wall": Vector2(1400.0, 1430.0),
	"south": Vector2(1300.0, 2650.0)}
const TENDRIL_WARM_S: float = 12.0
#Most spawn ticks spent filling the tendril pool of a tier.
const TENDRIL_WARM_MAX: int = 600
#Gate token the CYFMIST and CYFTENDRIL rows hold so the map draws every frame they time.
const PROBE_TOKEN: StringName = &"tick_probe"
const CYF_ROUNDS: int = 3
const CYF_FRAMES: int = 16

#Window size the "cyf" rows hold, so every pose draws the map band at BAND px.
const CYF_WINDOW: Vector2i = Vector2i(1280, 720)

#Timed frames the last _gpu_ab call saw go undrawn.
static var _undrawn: int = 0
#Mode a minimized window returns to before timing; the "cyf" rows hold a windowed CYF_WINDOW.
static var _window_mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_MAXIMIZED
const EFFECT_SETTERS: Dictionary = {"weather": &"set_map_weather", "glow": &"set_map_light_quality",
	"sway": &"set_map_particles"}
const CHUNK_SAMPLES: int = 3
const FLY_POINTS: Array[Vector2] = [Vector2(0.25, 0.3), Vector2(0.75, 0.7)]
const PHASES: Array[StringName] = [MapTickTiming.TICK, MapTickTiming.PROCESS, MapTickTiming.POSTING,
	MapTickTiming.HIRE, MapTickTiming.SCHEDULER, MapTickTiming.MANAGERS, MapTickTiming.VIEWS, MapTickTiming.TICKED,
	MapTickTiming.DAY, MapTickTiming.MAP_CLOCK, MapTickTiming.ZONES, MapTickTiming.STEP, MapTickTiming.BUILD,
	MapTickTiming.PUSH, MapTickTiming.LABELS]


#only "cyf" runs the CYFMIST and CYFTENDRIL rows alone at ULTRA map quality; only "amb" runs the AMBIENCE rows alone
#AMB_RUNS times.
static func run(host: Node, only: String = "") -> bool:
	MapTickTiming.start()
	GameState.clock.set_process(false)
	GameState.start_new_game()
	var view: MapView = (load(VIEW_SCENE) as PackedScene).instantiate() as MapView
	host.add_child(view)
	var labels: MapLabels = MapLabels.attach(view)
	await host.get_tree().process_frame
	var rig: MapVehicleRig = view.get_node_or_null("VehicleRig") as MapVehicleRig
	if rig == null:
		print("TICKPROBE FAIL no vehicle rig; the map has no bake")
		return false
	var cut: Array[Callable] = _cut_other_maps(view)
	if only == "cyf":
		var saved: Array[int] = [GameSettings.map_quality, GameSettings.map_weather, GameSettings.map_particles]
		_window_mode = DisplayServer.WINDOW_MODE_WINDOWED
		_hold_window()
		await host.get_tree().process_frame
		view.position = Vector2.ZERO
		view.size = Vector2(MapShot.BAND)
		GameSettings.set_map_quality(GameSettings.MapQuality.ULTRA, false)
		view.apply_quality(GameSettings.MapQuality.ULTRA)
		await host.get_tree().process_frame
		await _cyf_cost(host, view)
		GameSettings.set_map_quality(saved[0], false)
		GameSettings.set_map_weather(saved[1], false)
		GameSettings.set_map_particles(saved[2], false)
		for c: Callable in cut:
			GameState.clock.ticked.connect(c)
		labels.queue_free()
		view.queue_free()
		await host.get_tree().process_frame
		MapTickTiming.stop()
		return true
	if only == "amb":
		for k: int in AMB_RUNS:
			_ambience(view)
		for c: Callable in cut:
			GameState.clock.ticked.connect(c)
		labels.queue_free()
		view.queue_free()
		await host.get_tree().process_frame
		MapTickTiming.stop()
		return true
	print("TICKPROBE vehicles %d, clock links cut from other map views %d" % [rig.sim().delays().size(), cut.size()])
	GameState.set_speed(ClockRunner.Speed.VERY_FAST)
	var head: PackedStringArray = PackedStringArray(["TICK", "kind", "from", "to"])
	for phase: StringName in PHASES:
		head.append(String(phase))
	head.append_array(PackedStringArray(["labels_n", "labels_mean", "camp_n", "tick_ms", "ease_build", "worst_frame_ms",
		"frames", "build_pf", "push_pf"]))
	print("\t".join(head))
	var day: Array[Dictionary] = []
	var night: Array[Dictionary] = []
	var dawn_row: Dictionary = {}
	var calls: int = 0
	while day.size() < DAY_TICKS and calls < TICK_CAP:
		calls += 1
		var at_night: bool = ClockRunner.is_after_hours(CampaignClock.now())
		var row: Dictionary = await _tick(host, rig.sim(), labels)
		if at_night:
			var kind: String = "night"
			if dawn_row.is_empty() and TrynnCalendar.minute_of_day(int(row["to"])) == ClockRunner.DAY_START:
				kind = "dawn"
				dawn_row = row
			night.append(row)
			_print_row(kind, row)
		elif not dawn_row.is_empty():
			day.append(row)
			_print_row("day", row)
	if dawn_row.is_empty() or day.is_empty():
		print("TICKPROBE FAIL no tick landed on the day start, or no day ticks followed, within %d ticks" % TICK_CAP)
		return false
	_print_row("night_mean", _mean(night))
	_print_row("day_mean", _mean(day))
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	var from: int = int(dawn_row["from"])
	_skip_ab(rig.sim(), "dawn", from, int(dawn_row["to"]))
	_skip_ab(rig.sim(), "day", int(day[0]["from"]), int(day[0]["to"]))
	_rounds()
	await _fly(host, view, labels)
	await _effect_tiers(host, view)
	for c: Callable in cut:
		GameState.clock.ticked.connect(c)
	labels.queue_free()
	view.queue_free()
	await host.get_tree().process_frame
	MapTickTiming.stop()
	return true


#One clock tick: the phases of the frame that ran it, then frames until the sim settles (its ease and any open pass).
#A label refresh is queued after the tick so the labels phase holds at least one.
static func _tick(host: Node, sim: MapVehicleSim, labels: MapLabels) -> Dictionary:
	var from: int = CampaignClock.now()
	var t0: int = Time.get_ticks_usec()
	var marks: Dictionary = {}
	var posted: Callable = func(_n: int) -> void: marks["posted"] = (Time.get_ticks_usec() - t0) / 1000.0
	var changed: Callable = func() -> void: marks["changed"] = (Time.get_ticks_usec() - t0) / 1000.0
	GameState.contracts_posted.connect(posted)
	GameState.contracts_changed.connect(changed)
	GameState.clock.tick()
	while GameState.clock.busy:
		await host.get_tree().process_frame
	GameState.contracts_posted.disconnect(posted)
	GameState.contracts_changed.disconnect(changed)
	var tick_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	if not marks.is_empty():
		print("TICKMARK\t%d\tcontracts_posted_at_ms %.2f\tcontracts_changed_at_ms %.2f" % [from,
			float(marks.get("posted", -1.0)), float(marks.get("changed", -1.0))])
	var row: Dictionary = MapTickTiming.phases()
	row["from"] = from
	row["to"] = CampaignClock.now()
	row["tick_ms"] = tick_ms
	labels._queue_refresh()
	var sync_build: float = float(row.get(MapTickTiming.BUILD, 0.0))
	var sync_push: float = float(row.get(MapTickTiming.PUSH, 0.0))
	var worst: float = 0.0
	var frames: int = 0
	var last: int = Time.get_ticks_usec()
	while (sim.is_processing() or frames == 0) and frames < EASE_FRAME_CAP:
		await host.get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	var after: Dictionary = MapTickTiming.phases()
	for phase: StringName in [MapTickTiming.ZONES, MapTickTiming.STEP, MapTickTiming.PUSH, MapTickTiming.LABELS]:
		row[phase] = float(after.get(phase, 0.0))
	row["labels_n"] = MapTickTiming.count(MapTickTiming.LABELS)
	row["camp_n"] = MapTickTiming.count(MapTickTiming.CAMP_UPLOAD)
	row["ease_build"] = float(after.get(MapTickTiming.BUILD, 0.0)) - sync_build
	row["worst"] = worst
	row["frames"] = frames
	row["build_pf"] = float(row["ease_build"]) / frames
	row["push_pf"] = (float(after.get(MapTickTiming.PUSH, 0.0)) - sync_push) / frames
	return row


#Disconnects the clock ticked callables of nodes in map views other than view and returns them.
static func _cut_other_maps(view: MapView) -> Array[Callable]:
	var others: Array[Node] = []
	for n: Node in view.get_tree().root.find_children("*", "", true, false):
		if n is MapView and n != view:
			others.append(n)
	var out: Array[Callable] = []
	for c: Dictionary in GameState.clock.ticked.get_connections():
		var cb: Callable = c["callable"]
		var node: Node = cb.get_object() as Node
		for other: Node in others:
			if node != null and (node == other or other.is_ancestor_of(node)):
				out.append(cb)
				break
	for cb: Callable in out:
		GameState.clock.ticked.disconnect(cb)
	return out


static func _print_row(kind: String, row: Dictionary) -> void:
	var cells: PackedStringArray = PackedStringArray([kind, str(int(row.get("from", 0))), str(int(row.get("to", 0)))])
	for phase: StringName in PHASES:
		cells.append("%.2f" % float(row.get(phase, 0.0)))
	var n: float = float(row.get("labels_n", 0))
	cells.append("%.1f" % n)
	cells.append("%.3f" % (float(row.get(MapTickTiming.LABELS, 0.0)) / maxf(1.0, n)))
	cells.append("%.1f" % float(row.get("camp_n", 0)))
	for key: String in ["tick_ms", "ease_build", "worst"]:
		cells.append("%.2f" % float(row.get(key, 0.0)))
	cells.append(str(int(row.get("frames", 0))))
	for key: String in ["build_pf", "push_pf"]:
		cells.append("%.3f" % float(row.get(key, 0.0)))
	print("TICK\t" + "\t".join(cells))


static func _mean(rows: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in rows:
		for key: Variant in row:
			out[key] = float(out.get(key, 0.0)) + float(row[key]) / rows.size()
	out["from"] = 0
	out["to"] = 0
	return out


#Runs the from..to yield pass in one call on fresh sims over the live rows, mercs and zones, scan skip off then on.
static func _skip_ab(live: MapVehicleSim, what: String, from: int, to: int) -> void:
	var delays: Array[PackedInt32Array] = []
	for skip: bool in [false, true]:
		var sim: MapVehicleSim = MapVehicleSim.new()
		sim.scan_skip = skip
		sim.setup(live._table, live._zones, live._merc)
		sim.refresh(from, true)
		sim.zone_scans = 0
		MapTickTiming.begin()
		var t0: int = Time.get_ticks_usec()
		sim.refresh(to, false)
		var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		var ph: Dictionary = MapTickTiming.phases()
		print("SKIP\t%s\t%d..%d\tskip %s\tpass_ms %.2f\tzones %.2f\tstep %.2f\tbuild %.2f\tscans %d" % [what, from, to,
			skip, ms, float(ph.get(MapTickTiming.ZONES, 0.0)), float(ph.get(MapTickTiming.STEP, 0.0)),
			float(ph.get(MapTickTiming.BUILD, 0.0)), sim.zone_scans])
		delays.append(sim.delays())
		sim.free()
	print("SKIP\t%s\tsame delays %s" % [what, delays[0] == delays[1]])


#ROUNDS posting rounds outside the tick, each split into its context and the generate, sweep and provision part.
static func _rounds() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	for i: int in ROUNDS:
		var now: int = CampaignClock.now()
		var t0: int = Time.get_ticks_usec()
		var ctx: Dictionary = DailyContractRound.context(GameState.board, now)
		var t1: int = Time.get_ticks_usec()
		var out: Dictionary = DailyContractRound.run_with(ctx, GameState.board, now, rng)
		var t2: int = Time.get_ticks_usec()
		print("ROUND\t%d\tcontext_ms %.2f\trun_with_ms %.2f\ttotal_ms %.2f\tgenerated %d\tprovisioned %d" % [i,
			(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t2 - t0) / 1000.0, int(out.get("generated", 0)),
			int(out.get("provisioned", 0))])
	_round_parts()


#PART_SEEDS entries split on one context, then one whole generate_one per seed on fresh streams.
static func _round_parts() -> void:
	var board: ContractBoard = GameState.board
	var now: int = CampaignClock.now()
	var ctx: Dictionary = DailyContractRound.context(board, now)
	for s: int in PART_SEEDS:
		_entry_parts(ctx, board, s)
	for s: int in PART_SEEDS:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = s + PART_SEEDS.size()
		var issuer: int = GenIssuer.pick([], now, rng)
		if issuer < 0:
			continue
		var t: int = Time.get_ticks_usec()
		GenPosting.generate_one(ctx, board, now, rng, issuer)
		_part("generate_one", t)


#The parts of one generated entry, a nearest node scan for an unseen point and the same point again.
static func _entry_parts(ctx: Dictionary, board: ContractBoard, s: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = s
	var shares: Dictionary = GenPosting.shares_of(board, float(ctx["diff_centre"]))
	var places: Array[Dictionary] = ctx["places"]
	var t: int = Time.get_ticks_usec()
	var row: ContractData = GenPick.row(ctx, shares, rng, [], {}, places)
	_part("pick_row", t)
	if row == null:
		return
	var level: int = GenLevel.roll(float(ctx["level_centre"]), rng)
	var side: RandomNumberGenerator = RandomNumberGenerator.new()
	side.seed = rng.state
	var place: String = str(GenLocation.pick(row, places, shares["near"], shares["far"], side)["place"])
	t = Time.get_ticks_usec()
	var contract: ContractData = ContractGenerator.generate_row(row, level,
		ContractGenerator.snap_half(float(ctx["diff_centre"])), place, rng, "", side)
	_part("generate_row", t)
	if contract == null:
		return
	t = Time.get_ticks_usec()
	var point: ResolvedLocation = GenAccess.resolve(contract.location_a, side, GenPosting.pool_hint(contract), ctx["access"])
	_part("access_resolve", t)
	if point == null:
		return
	print("ROUNDPOINT\t%s\t%s\tvia_country %s" % [point.kind, point.name, point.via_country])
	t = Time.get_ticks_usec()
	GenPosting.measured_km(point)
	_part("measured_km", t)
	t = Time.get_ticks_usec()
	GenPosting.mode_minutes_of(point)
	_part("mode_minutes_of", t)
	var net: RouteNetwork = MapData.routes()
	var unseen: Vector2 = MapSpace.img_to_map(point.img_px) + Vector2(0.5, 0.5)
	for part: String in ["nearest_cold", "nearest_warm"]:
		t = Time.get_ticks_usec()
		net.nearest_node(unseen, RouteEdge.MODE_CARAVAN)
		_part(part, t)


static func _part(part: String, start_usec: int) -> void:
	print("ROUNDPART\t%s\t%.3f" % [part, (Time.get_ticks_usec() - start_usec) / 1000.0])


#An untimed flight over both points warms the file cache; then the same flight runs under an unbounded add budget
#(every finished chunk in one frame) and under the default budget, each from the first point after a full drain.
static func _fly(host: Node, view: MapView, labels: MapLabels) -> void:
	var cam: MapCamera = view.camera()
	cam.set_process(false)
	var rect_calls: Array[Callable] = _cut(cam.view_rect_changed)
	var move_calls: Array[Callable] = _cut(cam.moved)
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var a: Vector2 = play.position + play.size * FLY_POINTS[0]
	var b: Vector2 = play.position + play.size * FLY_POINTS[1]
	var calls: Array[Array] = [rect_calls, move_calls]
	MapLayer.add_budget_ms = INF
	await _flight(host, view, labels, a, calls, {})
	await _flight(host, view, labels, b, calls, {})
	await _flight(host, view, labels, a, calls, {})
	_chunk_split(host, view)
	print("CAM\trun\tcallee\ttotal_ms\tmean_ms\tmax_ms\tcalls")
	for run_mode: String in ["unbounded", "default"]:
		MapLayer.add_budget_ms = INF if run_mode == "unbounded" else MapConst.CHUNK_ADD_BUDGET_MS
		var stats: Dictionary = {}
		var m: Dictionary = await _flight(host, view, labels, b, calls, stats)
		for key: String in stats:
			var s: Array = stats[key]
			print("CAM\t%s\t%s\t%.2f\t%.3f\t%.2f\t%d" % [run_mode, key, float(s[0]), float(s[0]) / maxi(1, int(s[2])),
				float(s[1]), int(s[2])])
		print(("FLY %s frames %d callee_ms %.2f whole_ms %.2f mean_whole_ms %.2f over_%d_ms %d view_wait_frames %d "
			+ "view_wait_after_end %d drain_frames %d chunks_added %d draw_calls_max %d frames_drawn %d") % [run_mode,
			m["frames"], m["callee"], m["whole"], m["mean"], int(SLOW_FRAME_MS), m["slow"], m["view_wait"], m["view_after"],
			m["drain"], m["added"], m["draws"], m["drawn"]])
		MapLayer.add_budget_ms = INF
		await _flight(host, view, labels, a, calls, {})
	MapLayer.add_budget_ms = MapConst.CHUNK_ADD_BUDGET_MS
	for c: Callable in rect_calls:
		cam.view_rect_changed.connect(c)
	for c: Callable in move_calls:
		cam.moved.connect(c)


#Flies to p calling each cut callee once a frame, then steps frames until no layer streams. stats gets per callee ms.
static func _flight(host: Node, view: MapView, labels: MapLabels, p: Vector2, calls: Array[Array],
		stats: Dictionary) -> Dictionary:
	var cam: MapCamera = view.camera()
	var m: Dictionary = {"frames": 0, "callee": 0.0, "whole": 0.0, "mean": 0.0, "slow": 0, "view_wait": 0,
		"view_after": 0, "drain": 0, "added": 0, "draws": 0, "drawn": 0}
	var start: int = _resident(view)
	var sum: float = 0.0
	var gaps: int = 0
	#Draw calls are read after each drawn frame; a headless run draws none and keeps 0.
	var sample: Callable = func() -> void:
		var total: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		m["draws"] = maxi(int(m["draws"]), total)
		m["drawn"] = int(m["drawn"]) + 1
	RenderingServer.frame_post_draw.connect(sample)
	cam.fly_to(p)
	var prev: int = Time.get_ticks_usec()
	var n: int = 0
	while cam.is_flying() and n < FLY_FRAME_CAP:
		n += 1
		var frame0: int = Time.get_ticks_usec()
		var t: int = frame0
		cam.step(FLY_DT)
		_stat(stats, "MapCamera.step", t)
		var r: Rect2 = cam.view_rect_img()
		for c: Callable in calls[0]:
			t = Time.get_ticks_usec()
			c.call(r)
			_stat(stats, _name(c), t)
		for c: Callable in calls[1]:
			t = Time.get_ticks_usec()
			c.call()
			_stat(stats, _name(c) + " (moved)", t)
		t = Time.get_ticks_usec()
		labels.refresh()
		_stat(stats, "MapLabels.refresh", t)
		m["callee"] = maxf(float(m["callee"]), (Time.get_ticks_usec() - frame0) / 1000.0)
		await host.get_tree().process_frame
		var gap: float = (Time.get_ticks_usec() - prev) / 1000.0
		prev = Time.get_ticks_usec()
		_frame(m, view, gap)
		sum += gap
		gaps += 1
	m["frames"] = n
	while view.streaming() and int(m["drain"]) < FLY_FRAME_CAP:
		await host.get_tree().process_frame
		var gap: float = (Time.get_ticks_usec() - prev) / 1000.0
		prev = Time.get_ticks_usec()
		var waiting: bool = _in_view(view) > 0
		_frame(m, view, gap)
		sum += gap
		gaps += 1
		m["drain"] = int(m["drain"]) + 1
		m["view_after"] = int(m["view_after"]) + (1 if waiting else 0)
	RenderingServer.frame_post_draw.disconnect(sample)
	m["mean"] = sum / maxi(1, gaps)
	m["added"] = _resident(view) - start
	return m


static func _frame(m: Dictionary, view: MapView, gap: float) -> void:
	m["whole"] = maxf(float(m["whole"]), gap)
	m["slow"] = int(m["slow"]) + (1 if gap > SLOW_FRAME_MS else 0)
	m["view_wait"] = int(m["view_wait"]) + (1 if _in_view(view) > 0 else 0)


#Per layer, CHUNK_SAMPLES chunks: an uncached load and the add of that resource on a scratch layer.
static func _chunk_split(host: Node, view: MapView) -> void:
	print("CHUNK\tlayer\tload_ms_mean\tload_ms_max\tadd_ms_mean\tadd_ms_max")
	for layer: MapLayer in view.layers():
		if layer._index == null or layer._index.paths.is_empty():
			continue
		var scratch: MapLayer = MapLayer.new()
		scratch.material = layer.material
		host.add_child(scratch)
		var load_ms: PackedFloat32Array = PackedFloat32Array()
		var add_ms: PackedFloat32Array = PackedFloat32Array()
		var n: int = layer._index.paths.size()
		for k: int in mini(CHUNK_SAMPLES, n):
			var i: int = floori(float(k * n) / float(CHUNK_SAMPLES))
			var t0: int = Time.get_ticks_usec()
			var res: Resource = ResourceLoader.load(layer._index.paths[i], "", ResourceLoader.CACHE_MODE_IGNORE)
			var t1: int = Time.get_ticks_usec()
			scratch._add(Vector2i(layer._index.coords[i]), res)
			var t2: int = Time.get_ticks_usec()
			load_ms.append((t1 - t0) / 1000.0)
			add_ms.append((t2 - t1) / 1000.0)
		scratch.queue_free()
		print("CHUNK\t%s\t%.2f\t%.2f\t%.2f\t%.2f" % [layer.name, _avg(load_ms), _top(load_ms), _avg(add_ms), _top(add_ms)])


static func _avg(v: PackedFloat32Array) -> float:
	var s: float = 0.0
	for x: float in v:
		s += x
	return s / maxi(1, v.size())


static func _top(v: PackedFloat32Array) -> float:
	var s: float = 0.0
	for x: float in v:
		s = maxf(s, x)
	return s


static func _cut(sig: Signal) -> Array[Callable]:
	var out: Array[Callable] = []
	for c: Dictionary in sig.get_connections():
		out.append(c["callable"] as Callable)
	for c: Callable in out:
		sig.disconnect(c)
	return out


static func _stat(stats: Dictionary, key: String, start_usec: int) -> void:
	var ms: float = (Time.get_ticks_usec() - start_usec) / 1000.0
	var s: Array = stats.get(key, [0.0, 0.0, 0])
	stats[key] = [float(s[0]) + ms, maxf(float(s[1]), ms), int(s[2]) + 1]


static func _name(c: Callable) -> String:
	var obj: Object = c.get_object()
	var script: Script = obj.get_script() as Script if obj != null else null
	var cls: String = String(script.get_global_name()) if script != null else (obj.get_class() if obj != null else "?")
	var who: String = cls + ("/" + String((obj as Node).name) if obj is Node else "")
	return who + "." + String(c.get_method())


static func _resident(view: MapView) -> int:
	var n: int = 0
	for layer: MapLayer in view.layers():
		n += layer.resident_count()
	return n


static func _in_view(view: MapView) -> int:
	var n: int = 0
	for layer: MapLayer in view.layers():
		n += layer.waiting_in_view()
	return n


#EFFECT rows: per weather, glow and sway tier, the ms of the setting change, the mean whole frame ms over
#EFFECT_FRAMES frames at rest and the mean ms of the effect's camera move handler over EFFECT_MOVES moves; the camera
#starts at its current pose. Weather runs the heavy_rain look.
static func _effect_tiers(host: Node, view: MapView) -> void:
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	if atm == null:
		print("EFFECT none: the view has no Atmosphere")
		return
	var glow: MapGlow = view.get_node("Glow") as MapGlow
	var sway: MapSway = view.get_node("Sway") as MapSway
	var moved: Dictionary = {"weather": atm._on_moved, "glow": glow._write_uniform, "sway": sway._refresh}
	var saved: Array[int] = [GameSettings.map_weather, GameSettings.map_light_quality, GameSettings.map_particles]
	atm.set_kind(&"heavy_rain")
	print("\t".join(PackedStringArray(["EFFECT", "effect", "tier", "set_ms", "frame_ms", "move_ms"])))
	for effect: String in EFFECT_SETTERS:
		for q: int in GameSettings.QUALITY_NAMES.size():
			var t0: int = Time.get_ticks_usec()
			GameSettings.call(EFFECT_SETTERS[effect], q, false)
			var set_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			await host.get_tree().process_frame
			var f0: int = Time.get_ticks_usec()
			for i: int in EFFECT_FRAMES:
				await host.get_tree().process_frame
			var frame_ms: float = (Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES
			var move_ms: float = _move_ms(view.camera(), moved[effect])
			print("EFFECT\t%s\t%d\t%.3f\t%.3f\t%.4f" % [effect, q, set_ms, frame_ms, move_ms])
	await _precip_tiers(host, atm)
	atm.set_kind(MapAtmosphere.CLEAR)
	_ambience(view)
	_weather_sim()
	await _weather_view(host, view)
	await _weather_stack(host, view)
	await _weather_world(host, view)
	await _nation_look(host, view)
	await _cyf_cost(host, view)
	GameSettings.set_map_weather(saved[0], false)
	GameSettings.set_map_light_quality(saved[1], false)
	GameSettings.set_map_particles(saved[2], false)


#PRECIP rows: per precipitation kind and weather tier, the rain and snow instances shown and the mean whole frame ms
#over EFFECT_FRAMES frames.
static func _precip_tiers(host: Node, atm: MapAtmosphere) -> void:
	print("\t".join(PackedStringArray(["PRECIP", "kind", "tier", "rain", "snow", "frame_ms"])))
	for k: StringName in [&"heavy_rain", &"blizzard", &"thunderstorm"]:
		atm.set_kind(k)
		for q: int in GameSettings.QUALITY_NAMES.size():
			GameSettings.set_map_weather(q, false)
			await host.get_tree().process_frame
			var f0: int = Time.get_ticks_usec()
			for i: int in EFFECT_FRAMES:
				await host.get_tree().process_frame
			var frame_ms: float = (Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES
			print("PRECIP\t%s\t%d\t%d\t%d\t%.3f" % [k, q, atm.pools.rain.multimesh.visible_instance_count,
				atm.pools.snow.multimesh.visible_instance_count, frame_ms])


#Mean ms of handler after each of EFFECT_MOVES camera steps made with the camera signals blocked, so only it runs.
static func _move_ms(cam: MapCamera, handler: Callable) -> float:
	var base: Vector2 = cam.target()
	var total: float = 0.0
	cam.set_block_signals(true)
	for i: int in EFFECT_MOVES:
		cam.set_target(base + Vector2(EFFECT_MOVE_PX * float(i + 1), 0.0))
		var t: int = Time.get_ticks_usec()
		handler.call()
		total += (Time.get_ticks_usec() - t) / 1000.0
	cam.set_block_signals(false)
	cam.set_target(base)
	return total / EFFECT_MOVES


#AMBIENCE rows: the emitter count and build ms, the score usec and distance checks at each camera pose of an AMB_GRID
#across the play rect, then the frame and score cost under a fast and a slow pan (_ambience_frames) and the show row.
static func _ambience(view: MapView) -> void:
	var amb: MapAmbience = null
	for n: Node in view.get_children():
		if n is MapAmbience:
			amb = n
	if amb == null or amb.emitters == null:
		print("AMBIENCE none: the view has no ambience")
		return
	amb.finish_cycle()
	print("AMBIENCE\temitters\tcount %d\tgroups %d\tfiles %d\tbuild_ms %.1f" % [amb.emitters.count(),
		amb.emitters.group_count(), amb.emitters.file_path.size(), amb.emitters.build_usec / 1000.0])
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var cam: MapCamera = view.camera()
	var base: Vector2 = cam.target()
	var score_us: PackedFloat32Array = PackedFloat32Array()
	var checks: PackedFloat32Array = PackedFloat32Array()
	for gx: int in AMB_GRID.x:
		for gy: int in AMB_GRID.y:
			cam.set_target(play.position + play.size * Vector2((gx + 0.5) / AMB_GRID.x, (gy + 0.5) / AMB_GRID.y))
			cam.settle()
			amb.tick_now()
			score_us.append(amb.last_score_usec)
			checks.append(amb.last_checks)
	print("AMBIENCE\tscore\tposes %d\tusec_mean %.1f\tusec_max %.1f\tchecks_mean %.1f\tchecks_max %.0f" % [
		score_us.size(), _avg(score_us), _top(score_us), _avg(checks), _top(checks)])
	for pan: Array in [["fast", MapAmbienceTuning.shared().fast_pan], ["slow", MapAmbienceTuning.shared().still_pan * 2.0]]:
		_ambience_frames(amb, cam, String(pan[0]), float(pan[1]))
	_ambience_show(amb, cam)
	cam.set_target(base)
	cam.settle()


#AMBIENCE show row: the ms of the frame that shows the map with the camera still, the max ms of a frame after it up to
#the first loop start or AMB_STILL_SEC, and the seconds until that start (-1 when none started in time).
static func _ambience_show(amb: MapAmbience, cam: MapCamera) -> void:
	var was: bool = amb.is_active()
	amb.set_active(false)
	for i: int in ceili(AMB_HIDE_SEC / FLY_DT):
		amb.step(FLY_DT)
	cam.set_target(Rect2(MapConst.PLAY_RECT).get_center())
	cam.settle()
	var plays: int = amb.plays
	var t: int = Time.get_ticks_usec()
	amb.set_active(true)
	var show_ms: float = (Time.get_ticks_usec() - t) / 1000.0
	var frame_max: float = 0.0
	var first: float = -1.0
	for i: int in ceili(AMB_STILL_SEC / FLY_DT):
		var f0: int = Time.get_ticks_usec()
		amb.step(FLY_DT)
		frame_max = maxf(frame_max, (Time.get_ticks_usec() - f0) / 1000.0)
		if amb.plays > plays:
			first = (i + 1) * FLY_DT
			break
	print("AMBIENCE\tshow\tshow_ms %.4f\tframe_max %.4f\tfirst_play_sec %.3f" % [show_ms, frame_max, first])
	if not was:
		amb.set_active(false)


#AMBIENCE frame and score rows of one pan of AMB_PAN_SEC at speed view widths a second across the play rect, stepped at
#FLY_DT: the mean and max ms of a frame step, and the mean and max usec and distance checks of the scores in it.
static func _ambience_frames(amb: MapAmbience, cam: MapCamera, label: String, speed: float) -> void:
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var was: bool = amb.is_active()
	amb.set_active(true)
	var at: Vector2 = play.position + play.size * Vector2(0.1, 0.5)
	cam.set_target(at)
	cam.settle()
	amb.step(FLY_DT)
	var w: float = cam.view_rect_img().size.x
	var frame_ms: PackedFloat32Array = PackedFloat32Array()
	var score_us: PackedFloat32Array = PackedFloat32Array()
	var checks: PackedFloat32Array = PackedFloat32Array()
	var last: int = amb.last_score_usec
	for i: int in ceili(AMB_PAN_SEC / FLY_DT):
		at.x += w * speed * FLY_DT
		if at.x > play.end.x:
			at.x = play.position.x
		cam.set_target(at)
		cam.settle()
		amb.last_score_usec = -1
		var t: int = Time.get_ticks_usec()
		amb.step(FLY_DT)
		frame_ms.append((Time.get_ticks_usec() - t) / 1000.0)
		if amb.last_score_usec >= 0:
			score_us.append(amb.last_score_usec)
			checks.append(amb.last_checks)
		else:
			amb.last_score_usec = last
	print("AMBIENCE\tframe\tpan %s\tframes %d\tframe_mean %.4f\tframe_max %.4f" % [label, frame_ms.size(),
		_avg(frame_ms), _top(frame_ms)])
	print("AMBIENCE\ttick\tpan %s\tscores %d\tusec_mean %.1f\tusec_max %.1f\tchecks_max %.0f" % [label, score_us.size(),
		_avg(score_us), _top(score_us), _top(checks)])
	if not was:
		amb.set_active(false)


#WEATHERSIM row: the baked climate build ms, the start ms with its warm-up hours, the mean and max ms of one
#simulation step over a day, the ms of a full hidden catch-up, and the system count after it.
static func _weather_sim() -> void:
	var t: int = Time.get_ticks_usec()
	var climate: MapClimate = MapClimate.from_baked()
	if climate == null:
		print("WEATHERSIM none: the map is not baked")
		return
	var build_ms: float = (Time.get_ticks_usec() - t) / 1000.0
	var sim: MapWeatherSim = MapWeatherSim.create(climate)
	t = Time.get_ticks_usec()
	sim.start(CampaignClock.now())
	var start_ms: float = (Time.get_ticks_usec() - t) / 1000.0
	var step_ms: PackedFloat32Array = PackedFloat32Array()
	for i: int in 24:
		t = Time.get_ticks_usec()
		sim.step_once()
		step_ms.append((Time.get_ticks_usec() - t) / 1000.0)
	t = Time.get_ticks_usec()
	var ran: int = sim.advance_to(sim.minute() + MapWeatherSim.CATCHUP_STEPS * 60 * 4)
	var head: String = "WEATHERSIM\tbuild_ms %.1f\tstart_ms %.1f\tstep_mean %.3f\tstep_max %.3f"
	print((head + "\tcatchup_ms %.1f\tsteps %d\tsystems %d") % [build_ms, start_ms, _avg(step_ms), _top(step_ms),
		(Time.get_ticks_usec() - t) / 1000.0, ran, sim.systems.size()])


#WEATHERVIEW rows: per weather tier, the mean and max ms of one 2 Hz sample with the masses placed, the visible mass
#count, the dust instances shown, the mean ms per frame of a WEATHER_FADE_S crossfade and the whole frame ms at rest.
static func _weather_view(host: Node, view: MapView) -> void:
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var sim: MapWeatherSim = MapWeather.sim()
	if weather == null or sim == null:
		print("WEATHERVIEW none: no Weather node or no baked map")
		return
	var atm: MapAtmosphere = view.get_node("Atmosphere") as MapAtmosphere
	atm.release()
	print("\t".join(PackedStringArray(["WEATHERVIEW", "tier", "sample_mean", "sample_max", "masses", "dust", "fade_ms",
		"frame_ms"])))
	var t: Vector2 = view.camera().target()
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_weather(q, false)
		sim.systems.clear()
		sim.add_system(&"sandstorm", t, 220.0, 1.0)
		for k: int in MapConst.SYSTEM_MASS_MAX:
			sim.add_system(&"thunderstorm", t + Vector2(400.0 + 60.0 * k, 0.0), 120.0, 0.8)
		weather.snap()
		var ms: PackedFloat32Array = PackedFloat32Array()
		for i: int in EFFECT_MOVES:
			var t0: int = Time.get_ticks_usec()
			weather.place_masses(sim, CampaignClock.now() + i)
			weather.sample()
			ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		var masses: int = weather.masses.mesh.multimesh.visible_instance_count
		var dust: int = atm.pools.dust.multimesh.visible_instance_count
		var fade_ms: PackedFloat32Array = PackedFloat32Array()
		sim.systems.clear()
		sim.add_system(&"seastorm", t, 220.0, 1.0)
		weather.sample()
		for i: int in ceili(MapConst.WEATHER_FADE_S / FLY_DT):
			var t1: int = Time.get_ticks_usec()
			weather._process(FLY_DT)
			fade_ms.append((Time.get_ticks_usec() - t1) / 1000.0)
		await host.get_tree().process_frame
		var f0: int = Time.get_ticks_usec()
		for i: int in EFFECT_FRAMES:
			await host.get_tree().process_frame
		var frame_ms: float = (Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES
		print("WEATHERVIEW\t%d\t%.3f\t%.3f\t%d\t%d\t%.4f\t%.3f" % [q, _avg(ms), _top(ms), masses, dust, _avg(fade_ms),
			frame_ms])
	sim.systems.clear()
	weather.snap()


#WEATHERWORLD rows: with a storm over half the frame, the mean and max ms of the frame look (view rays and point
#looks), of a field rebuild and of a field blend frame; with an off centre strike, the mean ms of a strike (light,
#screen glow and thunder queue), of a flash frame and of a weather sound step with thunder pending, and the whole frame
#ms while the strike flashes.
static func _weather_world(host: Node, view: MapView) -> void:
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var sim: MapWeatherSim = MapWeather.sim()
	var found: Array[Node] = view.find_children("WeatherSound", "MapWeatherSound", true, false)
	if weather == null or sim == null or weather.field == null or found.is_empty():
		print("WEATHERWORLD none: no Weather field, WeatherSound or baked map")
		return
	var sound: MapWeatherSound = found.front() as MapWeatherSound
	var atm: MapAtmosphere = view.get_node("Atmosphere") as MapAtmosphere
	var cam: MapCamera = view.camera()
	atm.release()
	GameSettings.set_map_weather(GameSettings.MapQuality.ULTRA, false)
	var t: Vector2 = cam.target()
	var rect: Rect2 = MapAtmosphere.framed_ground(cam, cam.ground_y(t))
	sim.systems.clear()
	sim.add_system(&"thunderstorm", t - Vector2(rect.size.x * 0.5, 0.0), rect.size.x * 0.5, 1.0)
	weather.snap()
	var look_ms: PackedFloat32Array = PackedFloat32Array()
	var build_ms: PackedFloat32Array = PackedFloat32Array()
	var blend_ms: PackedFloat32Array = PackedFloat32Array()
	for i: int in EFFECT_MOVES:
		var t0: int = Time.get_ticks_usec()
		var fs: Array = MapWeatherField.frame_samples(cam)
		MapWeatherField.frame_look(sim, fs[0], fs[1], CampaignClock.now())
		var t1: int = Time.get_ticks_usec()
		weather.field.rebuild(sim, rect, CampaignClock.now() + i, 1.0)
		var t2: int = Time.get_ticks_usec()
		weather.field._process(FLY_DT)
		look_ms.append((t1 - t0) / 1000.0)
		build_ms.append((t2 - t1) / 1000.0)
		blend_ms.append((Time.get_ticks_usec() - t2) / 1000.0)
	weather.field.settle()
	var strike_ms: PackedFloat32Array = PackedFloat32Array()
	var flash_ms: PackedFloat32Array = PackedFloat32Array()
	var snd_ms: PackedFloat32Array = PackedFloat32Array()
	var at: Vector2 = t + Vector2(rect.size.x * 0.25, 0.0)
	for i: int in EFFECT_MOVES:
		var t3: int = Time.get_ticks_usec()
		atm.lightning.strike_at(at, MapLightning.ZONE_STRIKE_R)
		var t4: int = Time.get_ticks_usec()
		atm.lightning._process(FLY_DT)
		var t5: int = Time.get_ticks_usec()
		sound.step()
		strike_ms.append((t4 - t3) / 1000.0)
		flash_ms.append((t5 - t4) / 1000.0)
		snd_ms.append((Time.get_ticks_usec() - t5) / 1000.0)
	var f0: int = Time.get_ticks_usec()
	for i: int in EFFECT_FRAMES:
		if i % 8 == 0:
			atm.lightning.strike_at(at, MapLightning.ZONE_STRIKE_R)
		await host.get_tree().process_frame
	print("\t".join(PackedStringArray(["WEATHERWORLD", "look_mean", "look_max", "build_mean", "build_max", "blend_mean",
		"strike_mean", "flash_mean", "sound_mean", "flash_frame_ms"])))
	print("WEATHERWORLD\t%.3f\t%.3f\t%.3f\t%.3f\t%.4f\t%.4f\t%.4f\t%.4f\t%.3f" % [_avg(look_ms), _top(look_ms),
		_avg(build_ms), _top(build_ms), _avg(blend_ms), _avg(strike_ms), _avg(flash_ms), _avg(snd_ms),
		(Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES])
	sim.systems.clear()
	weather.snap()


#WEATHERSTACK rows: per weather tier with a thunderstorm over the camera and framed storms around it, the mean and max
#ms of one sample with the masses placed, the mean ms of one weather sound step, the cloud lightning sources, the mean
#ms per frame of a cloud flash decay, the whole frame ms at rest and the whole frame ms while both flashes decay.
static func _weather_stack(host: Node, view: MapView) -> void:
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var sim: MapWeatherSim = MapWeather.sim()
	var found: Array[Node] = view.find_children("WeatherSound", "MapWeatherSound", true, false)
	if weather == null or sim == null or found.is_empty():
		print("WEATHERSTACK none: no Weather, WeatherSound or baked map")
		return
	var sound: MapWeatherSound = found.front() as MapWeatherSound
	var atm: MapAtmosphere = view.get_node("Atmosphere") as MapAtmosphere
	var cam: MapCamera = view.camera()
	atm.release()
	print("\t".join(PackedStringArray(["WEATHERSTACK", "tier", "sample_mean", "sample_max", "sound_ms", "cloud_sources",
		"cloud_decay_ms", "frame_ms", "flash_frame_ms"])))
	var t: Vector2 = cam.target()
	var reach: float = MapAtmosphere.framed_ground(cam, cam.ground_y(t)).size.x * 0.35
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_weather(q, false)
		sim.systems.clear()
		sim.add_system(&"thunderstorm", t, 220.0, 1.0)
		for k: int in 6:
			sim.add_system(&"thunderstorm", t + Vector2.from_angle(TAU * k / 6.0) * reach, 140.0, 0.9)
		weather.snap()
		var ms: PackedFloat32Array = PackedFloat32Array()
		for i: int in EFFECT_MOVES:
			var t0: int = Time.get_ticks_usec()
			weather.place_masses(sim, CampaignClock.now() + i)
			weather.sample()
			ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		var snd: PackedFloat32Array = PackedFloat32Array()
		for i: int in EFFECT_MOVES:
			var t1: int = Time.get_ticks_usec()
			sound.step()
			snd.append((Time.get_ticks_usec() - t1) / 1000.0)
		var cloud: MapCloudLightning = weather.cloud_lightning
		var sources: int = cloud.source_count()
		var decay: PackedFloat32Array = PackedFloat32Array()
		cloud.strike()
		for i: int in ceili(MapLightning.LENGTH_S / FLY_DT):
			var t2: int = Time.get_ticks_usec()
			cloud._process(FLY_DT)
			decay.append((Time.get_ticks_usec() - t2) / 1000.0)
		await host.get_tree().process_frame
		var f0: int = Time.get_ticks_usec()
		for i: int in EFFECT_FRAMES:
			await host.get_tree().process_frame
		var frame_ms: float = (Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES
		var f1: int = Time.get_ticks_usec()
		var flashing: int = 0
		while flashing < EFFECT_FRAMES:
			if flashing % 8 == 0:
				cloud.strike()
				atm.lightning.strike()
			await host.get_tree().process_frame
			flashing += 1
		print("WEATHERSTACK\t%d\t%.3f\t%.3f\t%.4f\t%d\t%.4f\t%.3f\t%.3f" % [q, _avg(ms), _top(ms), _avg(snd), sources,
			_avg(decay), frame_ms, (Time.get_ticks_usec() - f1) / 1000.0 / EFFECT_FRAMES])
	sim.systems.clear()
	weather.snap()
	for i: int in ceili(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().fade_sec) + 1:
		sound.step()


#NATIONLOOK rows: per weather tier with the camera over Cyfrolaef, the mean and max ms of one border ease step, the
#whole frame ms at rest and the whole frame ms while the grade eases in from a nation without a look row.
static func _nation_look(host: Node, view: MapView) -> void:
	var look: MapNationLook = view.get_node_or_null("NationLook") as MapNationLook
	var spots: Array = _look_spots()
	if look == null or spots.is_empty():
		print("NATIONLOOK none: no NationLook or nation without a look row")
		return
	var cam: MapCamera = view.camera()
	var home: Vector2 = cam.target()
	var looked: int = MapData.nation_at_img(spots[0])
	var bare: int = int(spots[1])
	cam.set_target(spots[0])
	cam.settle()
	print("\t".join(PackedStringArray(["NATIONLOOK", "tier", "ease_mean", "ease_max", "frame_ms", "ease_frame_ms"])))
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_weather(q, false)
		look._snap_next = true
		look.on_sampled({"nation": bare})
		look.on_sampled({"nation": looked})
		var ease: PackedFloat32Array = PackedFloat32Array()
		while look.is_easing() and ease.size() < EASE_FRAME_CAP:
			var t0: int = Time.get_ticks_usec()
			look.step(FLY_DT)
			ease.append((Time.get_ticks_usec() - t0) / 1000.0)
		await host.get_tree().process_frame
		var f0: int = Time.get_ticks_usec()
		for i: int in EFFECT_FRAMES:
			await host.get_tree().process_frame
		var frame_ms: float = (Time.get_ticks_usec() - f0) / 1000.0 / EFFECT_FRAMES
		look._snap_next = true
		look.on_sampled({"nation": bare})
		look.on_sampled({"nation": looked})
		var f1: int = Time.get_ticks_usec()
		for i: int in EFFECT_FRAMES:
			await host.get_tree().process_frame
		print("NATIONLOOK\t%d\t%.4f\t%.4f\t%.3f\t%.3f" % [q, _avg(ease), _top(ease), frame_ms,
			(Time.get_ticks_usec() - f1) / 1000.0 / EFFECT_FRAMES])
	cam.set_target(home)
	cam.settle()
	look.snap()


#CYFMIST rows: per spot, camera zoom and weather tier, whether the Cyfrolaef mist shows, the meshes drawn, the mean ms
#of its camera move handler, then the median GPU ms of the map viewport plus the mist's own viewports over CYF_ROUNDS
#rounds of CYF_FRAMES frames each with the mist shown, with the canopy alone and with both hidden, the mean whole frame
#ms shown and hidden, then the mist viewport's own GPU ms shown. CYFTENDRIL rows: per spot, zoom and particle tier,
#the live tendrils after at least TENDRIL_WARM_S of spawns and until the tier's pool is full, the mean spawn tick ms
#and the same GPU and frame columns with the cards shown and hidden. Both row kinds end with the timed frames that went
#undrawn, so a nonzero count marks stale GPU reads. The map size and gate lock lead each pose. The GPU columns read 0
#and every timed frame counts as undrawn under --headless.
static func _cyf_cost(host: Node, view: MapView) -> void:
	var mist: MapCyfrolaefMist = view.find_child("CyfrolaefMist", true, false) as MapCyfrolaefMist
	var tendrils: MapCyfrolaefTendrils = view.find_child("CyfrolaefTendrils", true, false) as MapCyfrolaefTendrils
	if mist == null or tendrils == null or not MapCyfrolaefTable.has_mask():
		print("CYFMIST none: no CyfrolaefMist, CyfrolaefTendrils or baked mask")
		return
	var cam: MapCamera = view.camera()
	var home: Vector2 = cam.target()
	view.gate().acquire(PROBE_TOKEN)
	var zooms: Array[float] = [MapConst.ZOOM_MIN, lerpf(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, 0.5), MapConst.ZOOM_MAX]
	print("	".join(PackedStringArray(["CYFMIST", "spot", "zoom", "tier", "shown", "meshes", "move_ms", "gpu_on",
		"gpu_canopy", "gpu_off", "frame_on", "frame_off", "gpu_own", "undrawn"])))
	for spot: String in CYF_SPOTS:
		for zoom: float in zooms:
			MapShot._pose(cam, CYF_SPOTS[spot], zoom)
			_print_pose(view)
			for q: int in GameSettings.QUALITY_NAMES.size():
				GameSettings.set_map_weather(q, false)
				mist.show_mist(MapCyfrolaefMist.frames_mist(MapAtmosphere.framed_ground(cam, cam.ground_y(cam.target()))),
					true)
				var move_ms: float = _move_ms(cam, mist._on_moved)
				for i: int in EFFECT_FRAMES:
					await host.get_tree().process_frame
				var meshes: int = mist.visible_count()
				var ab: Array[Vector3] = await _gpu_ab(host, _drawn.bind(view, mist), [mist.set_volume_shown,
					mist.set_visible])
				var row: String = "CYFMIST\t%s\t%.2f\t%d\t%s\t%d\t%.4f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%d"
				print(row % [spot, zoom, q, meshes > 0, meshes, move_ms, ab[0].x, ab[1].x, ab[2].x, ab[0].y, ab[2].y,
					ab[0].z, _undrawn])
	print("	".join(PackedStringArray(["CYFTENDRIL", "spot", "zoom", "tier", "live", "tick_ms", "gpu_on", "gpu_off",
		"frame_on", "frame_off", "undrawn"])))
	for spot: String in CYF_SPOTS:
		for zoom: float in zooms:
			MapShot._pose(cam, CYF_SPOTS[spot], zoom)
			_print_pose(view)
			for q: int in GameSettings.QUALITY_NAMES.size():
				GameSettings.set_map_particles(q, false)
				var ticks: PackedFloat32Array = PackedFloat32Array()
				var warm: int = roundi(TENDRIL_WARM_S / MapCyfrolaefTendrils.TICK_S)
				for i: int in TENDRIL_WARM_MAX:
					if i >= warm and tendrils.live_count() >= MapCyfrolaefTendrils.pool_for(q):
						break
					var t0: int = Time.get_ticks_usec()
					tendrils._tick()
					ticks.append((Time.get_ticks_usec() - t0) / 1000.0)
				await host.get_tree().process_frame
				var live: int = tendrils.live_count()
				var ab: Array[Vector3] = await _gpu_ab(host, _drawn.bind(view, mist), [tendrils.set_visible])
				var row: String = "CYFTENDRIL\t%s\t%.2f\t%d\t%d\t%.4f\t%.3f\t%.3f\t%.3f\t%.3f\t%d"
				print(row % [spot, zoom, q, live, _avg(ticks), ab[0].x, ab[1].x, ab[0].y, ab[1].y, _undrawn])
	for vp: SubViewport in _drawn(view, mist):
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), false)
	view.gate().release(PROBE_TOKEN)
	view.gate().reapply()
	cam.set_target(home)
	cam.settle()


static func _print_pose(view: MapView) -> void:
	var win: Vector2i = DisplayServer.window_get_size() if DisplayServer.get_name() != "headless" else Vector2i.ZERO
	print("CYFPOSE map %dx%d window %dx%d locked %s target %s" % [view._vp.size.x, view._vp.size.y, win.x, win.y,
		view.gate().is_locked(), view.camera().target()])


#The map viewport and the mist's own viewports while they draw.
static func _drawn(view: MapView, mist: MapCyfrolaefMist) -> Array[SubViewport]:
	var out: Array[SubViewport] = [view._vp]
	out.append_array(mist.render_viewports())
	return out


#Per state, the median summed GPU ms of the drawn viewports, the mean whole frame ms and the median GPU ms of the drawn
#viewports past the map's own: all shown, then each setter in hides turned off in order, over CYF_ROUNDS rounds of
#CYF_FRAMES frames per state with every drawn viewport timing its renders and drawing every frame; every setter is
#turned back on at the end. A minimized window is restored first, since it draws no frames; _undrawn counts the timed
#frames that still went undrawn.
static func _gpu_ab(host: Node, drawn: Callable, hides: Array) -> Array[Vector3]:
	_hold_window()
	_undrawn = 0
	var gpu: Array[PackedFloat32Array] = []
	var own: Array[PackedFloat32Array] = []
	var whole: PackedFloat32Array = PackedFloat32Array()
	gpu.resize(hides.size() + 1)
	own.resize(hides.size() + 1)
	whole.resize(hides.size() + 1)
	for r: int in CYF_ROUNDS:
		for state: int in hides.size() + 1:
			_hold_window()
			for k: int in hides.size():
				(hides[k] as Callable).call(k >= state)
			_draw_all(drawn.call())
			await host.get_tree().process_frame
			await host.get_tree().process_frame
			var f0: int = Time.get_ticks_usec()
			for i: int in CYF_FRAMES:
				var vps: Array[SubViewport] = drawn.call()
				_draw_all(vps)
				var drawn_before: int = Engine.get_frames_drawn()
				await host.get_tree().process_frame
				_undrawn += 1 if Engine.get_frames_drawn() == drawn_before else 0
				var ms: float = 0.0
				for vp: SubViewport in vps:
					ms += RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
				gpu[state].append(ms)
				own[state].append(ms - RenderingServer.viewport_get_measured_render_time_gpu(vps[0].get_viewport_rid()))
			whole[state] += (Time.get_ticks_usec() - f0) / 1000.0 / CYF_FRAMES / CYF_ROUNDS
	for k: int in hides.size():
		(hides[k] as Callable).call(true)
	var out: Array[Vector3] = []
	for state: int in hides.size() + 1:
		gpu[state].sort()
		own[state].sort()
		out.append(Vector3(gpu[state][gpu[state].size() / 2], whole[state], own[state][own[state].size() / 2]))
	return out


#Restores a minimized window to _window_mode, and a windowed one to CYF_WINDOW px; the mode is set up to twice, since a
#window restored from minimized can come back maximized.
static func _hold_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var windowed: bool = _window_mode == DisplayServer.WINDOW_MODE_WINDOWED
	for i: int in 2:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED \
				or (windowed and DisplayServer.window_get_mode() != _window_mode):
			DisplayServer.window_set_mode(_window_mode)
	if windowed and DisplayServer.window_get_size() != CYF_WINDOW:
		DisplayServer.window_set_size(CYF_WINDOW)


static func _draw_all(vps: Array[SubViewport]) -> void:
	for vp: SubViewport in vps:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


#[the Cyfrolaef centre, the id of a nation with no look row], or [] when every nation has a look.
static func _look_spots() -> Array:
	var table: MapNationLookTable = MapNationLookTable.shared()
	for id: int in range(1, MapNations.TEX_SIZE):
		if not table.has(id) or MapNationLook.same_look(MapNationLook.parts_of(table.look_of(id)),
				MapNationLook.parts_of(MapNationLookTable.plain())):
			return [CYF_CENTRE, id]
	return []
