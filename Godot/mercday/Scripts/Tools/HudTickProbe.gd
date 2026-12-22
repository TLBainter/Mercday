extends RefCounted
#Windowed real-game tick timing: the GameHUD starts a game, hides the menu over the world map, runs the real clock at
#VERY_FAST to 17:00, then prints one HUDTICK row per tick through 08:30 of the next day and quits. The kind column is
#night for a tick that starts after hours, dawn for the night tick that lands on DAY_START, and day otherwise.
#Run: godot --path . -- --hud-tick-timing
#Phase cells are the whole ms of each phase over the tick and the frames until the next tick, with the sections they
#hold. A row starts with the frame that opens its tick. Frame work runs from the tree's process_frame to the
#renderer's frame_pre_draw, so the present and vsync wait stay out. longest_ms is the most frame work of the row; its
#phase is the one with the most self ms in that frame, or untimed when the work outside every timed section is larger.

const START_OF_DAY: int = 17 * CampaignClock.MINUTES_PER_HOUR
const END_OF_DAY: int = 8 * CampaignClock.MINUTES_PER_HOUR + 30
const WAIT_CAP_MS: int = 120000
const PHASES: Array[StringName] = [MapTickTiming.TICK, MapTickTiming.PROCESS, MapTickTiming.POSTING,
	MapTickTiming.HIRE, MapTickTiming.SCHEDULER, MapTickTiming.MANAGERS, MapTickTiming.VIEWS, MapTickTiming.TICKED,
	MapTickTiming.DAY, MapTickTiming.MAP_CLOCK, MapTickTiming.ZONES, MapTickTiming.STEP, MapTickTiming.BUILD,
	MapTickTiming.PUSH, MapTickTiming.LABELS]


static func run(host: Node) -> bool:
	var hud: GameHUD = host as GameHUD
	if hud == null:
		print("HUDTICK FAIL the harness host is not the GameHUD scene")
		return false
	GameState.start_new_game()
	hud.wire()
	for node: Node in hud.find_children("*", "", true, false):
		if node is MainMenuToggle:
			(node as MainMenuToggle).set_menu_visible(false)
	if hud.popup() != null and hud.popup().is_open():
		hud.popup().close()
	var tree: SceneTree = host.get_tree()
	await tree.process_frame
	GameState.set_speed(ClockRunner.Speed.VERY_FAST)
	var t_wait: int = Time.get_ticks_msec()
	while GameState.clock.busy or TrynnCalendar.minute_of_day(CampaignClock.now()) < START_OF_DAY:
		await tree.process_frame
		if Time.get_ticks_msec() - t_wait > WAIT_CAP_MS:
			print("HUDTICK FAIL the clock did not reach 17:00 (now %d, speed %d, held %s)" % [CampaignClock.now(),
				GameState.clock.speed, GameState.clock.is_held()])
			return false
	var end_minute: int = TrynnCalendar.day_index(CampaignClock.now() + CampaignClock.MINUTES_PER_DAY) \
		* CampaignClock.MINUTES_PER_DAY + END_OF_DAY
	var head: PackedStringArray = PackedStringArray(["HUDTICK", "from", "to", "kind"])
	for phase: StringName in PHASES:
		head.append(String(phase))
	head.append_array(PackedStringArray(["camp_n", "frames", "longest_ms", "longest_phase", "phase_ms", "untimed_ms"]))
	print("\t".join(head))
	var st: Dictionary = {"row": {}, "seen": 0, "t0": 0, "base": {}, "done": false, "end": end_minute, "from": -1,
		"to": -1}
	var on_ticked: Callable = func(from: int, to: int) -> void:
		st["from"] = from
		st["to"] = to
	var on_start: Callable = func() -> void:
		st["t0"] = Time.get_ticks_usec()
		st["base"] = MapTickTiming.self_totals()
	var on_end: Callable = func() -> void: _frame_end(st)
	GameState.clock.ticked.connect(on_ticked)
	MapTickTiming.start()
	tree.process_frame.connect(on_start)
	RenderingServer.frame_pre_draw.connect(on_end)
	var t_run: int = Time.get_ticks_msec()
	var ok: bool = true
	while not st["done"]:
		await tree.process_frame
		if Time.get_ticks_msec() - t_run > WAIT_CAP_MS:
			print("HUDTICK FAIL the clock did not reach the next 08:30 (now %d)" % CampaignClock.now())
			ok = false
			break
	RenderingServer.frame_pre_draw.disconnect(on_end)
	tree.process_frame.disconnect(on_start)
	GameState.clock.ticked.disconnect(on_ticked)
	MapTickTiming.stop()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	return ok


#Closes one frame: a new tick prints the last row and opens the next, then the frame's work joins the open row.
static func _frame_end(st: Dictionary) -> void:
	if st["done"] or int(st["t0"]) == 0:
		return
	var work: float = (Time.get_ticks_usec() - int(st["t0"])) / 1000.0
	var cur: Dictionary = MapTickTiming.self_totals()
	var row: Dictionary = st["row"]
	if MapTickTiming.ticks() != int(st["seen"]):
		if not row.is_empty():
			_print_row(row)
			if int(row["to"]) >= int(st["end"]):
				st["done"] = true
				return
		st["seen"] = MapTickTiming.ticks()
		row = {"frames": 0, "longest": 0.0, "phase": &"", "phase_ms": 0.0, "untimed": 0.0}
		st["row"] = row
	if row.is_empty():
		return
	row["from"] = st["from"]
	row["to"] = st["to"]
	row["phases"] = MapTickTiming.phases()
	row["camp_n"] = MapTickTiming.count(MapTickTiming.CAMP_UPLOAD)
	_frame(row, st["base"], cur, work)


#Counts one frame of the row and keeps it when its work is the longest so far, with the phase of most self ms.
static func _frame(row: Dictionary, base: Dictionary, cur: Dictionary, work: float) -> void:
	row["frames"] = int(row["frames"]) + 1
	if work <= float(row["longest"]):
		return
	var best: StringName = &""
	var best_ms: float = 0.0
	var timed: float = 0.0
	for phase: StringName in cur:
		var own: float = maxf(0.0, float(cur[phase]) - float(base.get(phase, 0.0)))
		timed += own
		if own > best_ms:
			best = phase
			best_ms = own
	var untimed: float = maxf(0.0, work - timed)
	row["longest"] = work
	row["phase"] = best if best_ms >= untimed else &"untimed"
	row["phase_ms"] = best_ms if best_ms >= untimed else untimed
	row["untimed"] = untimed


#night, dawn or day by the minute the tick started at and the minute it landed on.
static func _kind(row: Dictionary) -> String:
	if not ClockRunner.is_after_hours(int(row["from"])):
		return "day"
	if TrynnCalendar.minute_of_day(int(row["to"])) == ClockRunner.DAY_START:
		return "dawn"
	return "night"


static func _print_row(row: Dictionary) -> void:
	var ph: Dictionary = row.get("phases", {})
	var cells: PackedStringArray = PackedStringArray(["HUDTICK", str(int(row["from"])), str(int(row["to"])), _kind(row)])
	for phase: StringName in PHASES:
		cells.append("%.2f" % float(ph.get(phase, 0.0)))
	cells.append(str(int(row.get("camp_n", 0))))
	cells.append(str(int(row["frames"])))
	cells.append("%.2f" % float(row["longest"]))
	cells.append(String(row["phase"]))
	cells.append("%.2f" % float(row["phase_ms"]))
	cells.append("%.2f" % float(row["untimed"]))
	print("\t".join(cells))
