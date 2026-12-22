class_name MapShotCases extends RefCounted
#MapShot.parse label suffixes and a headless warm NOTE; run inside --map-daynight-tests.

const WARM_AT: int = 188125
const WARM_MIN: int = 240


static func run(res: Dictionary, host: Node) -> void:
	var plain: Dictionary = MapShot.parse("f_cactus")
	var ok1: bool = (plain["label"] == "f_cactus" and plain["error"] == "" and not plain["night"] and plain["min"] == -1
		and plain["lift"] == 0 and plain["zoom"] == 0.0 and (plain["probes"] as Array).is_empty())
	TestFixtures.check(res, "plain label has no suffix and no error", ok1, str(plain))
	var full: Dictionary = MapShot.parse("@10,20:night:zoom=2:lift=4:probe=1,g,2;3,4.5,5")
	var probes: Array = full["probes"]
	var ground: Array = full["ground"]
	var ok2: bool = (full["error"] == "" and full["label"] == "@10,20" and full["night"] and full["zoom"] == 2.0
		and full["lift"] == 4 and probes.size() == 2 and ground.size() == 2 and ground[0] == true and ground[1] == false
		and probes[0] == Vector3(1.0, 0.0, 2.0) and probes[1] == Vector3(3.0, 4.5, 5.0))
	TestFixtures.check(res, "night zoom lift and two probes", ok2, str(full))
	var snap: float = MapShot.parse("@10,20:zoom=1.3")["zoom"]
	var capped: float = MapShot.parse("@10,20:zoom=3.4")["zoom"]
	TestFixtures.check(res, "zoom 1.3 snaps to 1.25 and 3.4 clamps to the guild cap", snap == 1.25 and capped == GuildZoom.CAP_ZOOM,
		"1.3 -> %.3f 3.4 -> %.3f" % [snap, capped])
	var bad: PackedStringArray = PackedStringArray()
	for label: String in ["@10,20:lift=12", "@10,20:lift=0", "@10,20:probe=1,2"]:
		if String(MapShot.parse(label)["error"]) == "":
			bad.append(label)
	TestFixtures.check(res, "lift 12, lift 0 and a two-part probe give an error", bad.is_empty(),
		"no error for " + ", ".join(bad))
	var q: Dictionary = MapShot.parse("@10,20:quality=2")
	var q_bad: bool = MapShot.parse("@10,20:quality=5")["error"] != "" and MapShot.parse("@10,20:quality=x")["error"] != ""
	TestFixtures.check(res, "quality=2 parses, 5 and x give an error, none given is -1",
		q["error"] == "" and q["quality"] == 2 and q_bad and plain["quality"] == -1, str(q))
	var fr: Dictionary = MapShot.parse("@10,20:frames=4")
	var fr_top: Dictionary = MapShot.parse("@10,20:frames=240")
	var fr_bad: bool = _errors_missing(["@10,20:frames=1", "@10,20:frames=241", "f_cactus:frames=4"]).is_empty()
	TestFixtures.check(res, "frames=4 and 240 parse; 1, 241 or a kit label give an error; none given is 1",
		fr["error"] == "" and fr["frames"] == 4 and fr_top["frames"] == 240 and fr_bad and plain["frames"] == 1, str(fr))
	_series_cases(res, plain)
	_tier_cases(res, plain)
	var a: Dictionary = MapShot.parse("@10,20:lift=4:night")
	var b: Dictionary = MapShot.parse("@10,20:night:lift=4")
	var ok5: bool = a["error"] == "" and a["night"] and a["lift"] == 4 and str(a) == str(b)
	TestFixtures.check(res, "suffix order does not matter", ok5, "%s vs %s" % [str(a), str(b)])
	var w: Dictionary = MapShot.parse("@10,20:warm=120:min=200")
	var wbad: PackedStringArray = PackedStringArray()
	for label: String in ["@10,20:warm=120", "@10,20:min=200:warm=7", "@10,20:min=200:warm=1445", "@10,20:min=100:warm=120",
			"@10,20:min=-5:warm=5"]:
		if String(MapShot.parse(label)["error"]) == "":
			wbad.append(label)
	var ok6: bool = w["error"] == "" and w["warm"] == 120 and w["min"] == 200 and wbad.is_empty()
	TestFixtures.check(res, "warm 120 with min 200 parses; warm alone, 7, 1445 or min below warm give an error", ok6,
		"%s; no error for %s" % [str(w), ", ".join(wbad)])
	_warm_note(res)
	_scripted_input(res, host)


#A wheel notch through the normal path is dropped while scripted input is on; the same notch with the script device zooms.
static func _scripted_input(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	var cam: MapCamera = view.camera()
	var zoom_0: float = cam.zoom_target()
	var start: bool = view.is_scripted_input()
	view.set_scripted_input(true)
	view._gui_input(_notch(false))
	var dropped: bool = cam.zoom_target() == zoom_0
	view._gui_input(_notch(true))
	var moved: bool = cam.zoom_target() != zoom_0
	view.set_scripted_input(false)
	var zoom_1: float = cam.zoom_target()
	view._gui_input(_notch(false))
	var back: bool = cam.zoom_target() != zoom_1
	MapTestFixtures.rows(res, [
		["scripted input is off by default", start, false],
		["scripted input drops a notch from the normal path", dropped, true],
		["scripted input takes a notch from the script device", moved, true],
		["the normal path zooms again once scripted input is off", [back, view.is_scripted_input()], [true, false]],
	])
	MapTestFixtures.drop(view)


static func _notch(script: bool) -> InputEventMouseButton:
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_WHEEL_UP
	mb.factor = 1.0
	mb.pressed = true
	mb.position = Vector2(50.0, 50.0)
	if script:
		mb.device = MapView.SCRIPT_DEVICE
	return mb


#The labels that parse with no error.
static func _errors_missing(labels: Array) -> PackedStringArray:
	var none: PackedStringArray = PackedStringArray()
	for label: String in labels:
		if String(MapShot.parse(label)["error"]) == "":
			none.append(label)
	return none


#:water, :light, :particles and :wtime bounds, defaults and the :water with :quality clash.
static func _tier_cases(res: Dictionary, plain: Dictionary) -> void:
	var t: Dictionary = MapShot.parse("@10,20:water=3:light=0:particles=2:wtime=6824.5")
	var t_ok: bool = (t["error"] == "" and t["water"] == 3 and t["light"] == 0 and t["particles"] == 2
		and is_equal_approx(float(t["wtime"]), 6824.5))
	var kit: Dictionary = MapShot.parse("f_cactus:water=0:wtime=0")
	var defaults: Array = [plain["water"], plain["light"], plain["particles"], plain["wtime"]]
	MapTestFixtures.rows(res, [
		["water 3, light 0, particles 2 and wtime 6824.5 parse", t_ok, true],
		["water 0 and wtime 0 parse on a kit label", [kit["error"], kit["water"], kit["wtime"]], ["", 0, 0.0]],
		["tier and wtime defaults are -1", defaults, [-1, -1, -1, -1.0]],
		["water, light and particles 5, -1 or x, wtime -1, 100001 or x give an error", _errors_missing([
			"@10,20:water=5", "@10,20:water=-1", "@10,20:water=x", "@10,20:light=5", "@10,20:particles=-1",
			"@10,20:particles=x", "@10,20:wtime=-1", "@10,20:wtime=100001", "@10,20:wtime=x", "@10,20:water=2:water=3"]),
			PackedStringArray()],
		["water with quality gives an error", String(MapShot.parse("@10,20:water=2:quality=3")["error"]) != "", true],
		["wtime 100000 is the top", float(MapShot.parse("@10,20:wtime=100000")["wtime"]), MapShot.WTIME_MAX],
	])


#:gap, :wheel, :at, :sweep, :drag and :hold bounds, defaults and combinations, and the sweep end points.
static func _series_cases(res: Dictionary, plain: Dictionary) -> void:
	var g0: Dictionary = MapShot.parse("@10,20:frames=120:gap=0")
	var g16: Dictionary = MapShot.parse("@10,20:gap=16")
	var g2000: Dictionary = MapShot.parse("@10,20:gap=2000")
	var g_none: PackedStringArray = _errors_missing(["@10,20:gap=15", "@10,20:gap=2001", "@10,20:gap=-1", "@10,20:gap=x",
		"f_cactus:gap=100"])
	TestFixtures.check(res, "gap 0, 16 and 2000 parse; 15, 2001, -1, x or a kit label give an error; none given is -1",
		g0["error"] == "" and g0["gap"] == 0 and g0["frames"] == 120 and g16["gap"] == 16 and g2000["gap"] == 2000
		and plain["gap"] == -1 and g_none.is_empty(), "%s; no error for %s" % [str(g0), ", ".join(g_none)])
	var w: Dictionary = MapShot.parse("@10,20:wheel=3")
	var w_at: Dictionary = MapShot.parse("@10,20:wheel=-12:at=0.5,0.25:frames=60")
	var w_none: PackedStringArray = _errors_missing(["@10,20:wheel=0", "@10,20:wheel=13", "@10,20:wheel=-13",
		"@10,20:wheel=x", "f_cactus:wheel=1", "@10,20:at=0.5,0.5", "@10,20:wheel=1:at=1.5,0.5", "@10,20:wheel=1:at=0.5",
		"@10,20:wheel=1:at=0.5,-0.1", "@10,20:wheel=1:gap=0", "@10,20:wheel=1:sweep=north"])
	TestFixtures.check(res, "wheel 3 takes the default at and the full series; wheel -12 with at and frames parses",
		w["error"] == "" and w["wheel"] == 3 and w["at"] == MapShot.WHEEL_AT and w["frames"] == MapShot.FRAMES_MAX
		and w_at["error"] == "" and w_at["wheel"] == -12 and w_at["at"] == Vector2(0.5, 0.25) and w_at["frames"] == 60
		and plain["wheel"] == 0, "%s; %s" % [str(w), str(w_at)])
	TestFixtures.check(res, "wheel 0, 13, -13, x, a kit label, at without wheel, at out of 0..1, gap or sweep with wheel"
		+ " give an error", w_none.is_empty(), "no error for " + ", ".join(w_none))
	var s_ok: bool = plain["sweep"] == ""
	for dir: String in MapShot.SWEEPS:
		var s: Dictionary = MapShot.parse("@10,20:sweep=" + dir)
		s_ok = s_ok and s["error"] == "" and s["sweep"] == dir and s["frames"] == MapShot.FRAMES_MAX
	var s_none: PackedStringArray = _errors_missing(["@10,20:sweep=up", "@10,20:sweep=", "f_cactus:sweep=north",
		"@10,20:sweep=south:gap=100"])
	TestFixtures.check(res, "the four sweep names parse; up, empty, a kit label or gap with sweep give an error",
		s_ok and s_none.is_empty(), "no error for " + ", ".join(s_none))
	var dr: Dictionary = MapShot.parse("@10,20:drag=1591,1161")
	var dr_none: PackedStringArray = _errors_missing(["@10,20:drag=1591", "@10,20:drag=x,1", "@10,20:drag=-1,5",
		"f_cactus:drag=5,5", "@10,20:drag=5,5:sweep=north", "@10,20:drag=5,5:wheel=1", "@10,20:drag=5,5:gap=100"])
	TestFixtures.check(res, "drag to an image px parses with the full series; bad points, a kit label, gap, sweep or wheel"
		+ " with drag give an error", dr["error"] == "" and dr["drag"] == Vector2(1591.0, 1161.0)
		and dr["frames"] == MapShot.FRAMES_MAX and plain["drag"] == MapShot.NO_DRAG and dr_none.is_empty(),
		"%s; no error for %s" % [str(dr), ", ".join(dr_none)])
	var h_drag: Dictionary = MapShot.parse("@10,20:drag=5,5:hold=8")
	var h_sweep: Dictionary = MapShot.parse("@10,20:sweep=west:hold=0.5")
	var h_none: PackedStringArray = _errors_missing(["@10,20:hold=5", "@10,20:wheel=1:hold=5", "@10,20:drag=5,5:hold=0.4",
		"@10,20:drag=5,5:hold=31", "@10,20:drag=5,5:hold=x", "f_cactus:hold=5"])
	TestFixtures.check(res, "hold 8 with drag and 0.5 with sweep parse; hold alone, with wheel, out of 0.5..30, x or on a"
		+ " kit label gives an error", h_drag["error"] == "" and is_equal_approx(float(h_drag["hold"]), 8.0)
		and h_sweep["error"] == "" and is_equal_approx(float(h_sweep["hold"]), 0.5) and float(plain["hold"]) == 0.0
		and h_none.is_empty(), "%s; no error for %s" % [str(h_drag), ", ".join(h_none)])
	var from: Vector2 = Vector2(1000.0, 1000.0)
	var r: Rect2i = MapConst.PLAY_RECT
	var ends: Array[Vector2] = [MapShot.sweep_end(from, "north"), MapShot.sweep_end(from, "south"),
		MapShot.sweep_end(from, "east"), MapShot.sweep_end(from, "west")]
	var want: Array[Vector2] = [Vector2(1000.0, r.position.y), Vector2(1000.0, r.end.y - 1), Vector2(r.end.x - 1, 1000.0),
		Vector2(r.position.x, 1000.0)]
	TestFixtures.check(res, "sweep ends sit on the PLAY_RECT edge straight along each direction", ends == want,
		"%s vs %s" % [str(ends), str(want)])


#A warm on a bare sim; passes whatever the delays are and prints them as a NOTE.
static func _warm_note(res: Dictionary) -> void:
	var what: String = "a %d minute warm to %d keeps one delay per vehicle" % [WARM_MIN, WARM_AT]
	var missing: PackedStringArray = PackedStringArray()
	for path: String in [MapData.BAKED_DIR + MapVehicleTimetable.FILE_NAME, MapVehicleZones.BAKED_PATH]:
		if not FileAccess.file_exists(path):
			missing.append(path.get_file())
	if not missing.is_empty():
		TestFixtures.check(res, what, false, "needs a Bake Map run: no %s under Baked/" % ", ".join(missing))
		return
	var sim: MapVehicleSim = MapVehicleSim.new()
	sim.setup(MapVehicleTimetable.load_default(), MapVehicleZones.load_default(), MapMercVehicles.new())
	for m: int in range(WARM_AT - WARM_MIN, WARM_AT + 1, MapVehicleConst.STEP_CHECK_MIN):
		sim.refresh(m, true)
	var d: PackedInt32Array = sim.delays()
	var n: int = sim.poses().size()
	sim.free()
	print("NOTE shot warm %d delays %s" % [WARM_AT, MapShot.delay_list(d)])
	TestFixtures.check(res, what, n > 0 and d.size() == n, "%d delays, %d poses" % [d.size(), n])
