class_name MapVehicleTests extends RefCounted
#Vehicle sim pause, merc vehicle states, layer, smoke, wind, picker, rig and kit cases; file cases are in MapVehicleCases.
#Run: godot --headless --path . -- --map-vehicle-tests

const B: String = MapData.BAKED_DIR
const S := MapVehicleConst.State
#Frames a test view gets to link its runs before a rig case gives up.
const RIG_WAIT_FRAMES: int = 30
#Pose distance, img px, that still counts as standing on a point.
const POSE_EPS_PX: float = 0.5
const AIR_CITIES: PackedStringArray = ["Alcazar", "Voidela", "Loebleu", "Lavanta", "Canopy", "Anadol", "Fenwyn",
	"Bayoubend", "Cypress", "Majii", "Ushoroba", "Marida", "Sierra", "Bardsborough", "Dukstalon"]

class GateSpy extends MapRenderGate:
	var dirty: int = 0

	func _ready() -> void:
		set_process(false)

	func acquire(_who: StringName) -> void:
		pass

	func release(_who: StringName) -> void:
		pass

	func mark_dirty() -> void:
		dirty += 1

class AirMerc extends MapTestFixtures.StubMerc:
	func pose_at(minute: int, frac: float = 0.0) -> Array[Dictionary]:
		var out: Array[Dictionary] = super.pose_at(minute, frac)
		for p: Dictionary in out:
			p["kind"] = &"airship"
		return out

static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var clock_was: int = CampaignClock.minutes
	var spy: GateSpy = MapTestFixtures.node(host, GateSpy.new()) as GateSpy
	MapUniforms.set_gate(spy)
	await _pause_stops(res, host, spy)
	_caravan_dispatch(res)
	_layer_smoke_wind(res, host, spy)
	_vehicle_kits(res)
	_airship_row(res)
	_airship_rules(res)
	_airship_layer(res, host)
	_airship_sim(res, host)
	CampaignClock.minutes = TrynnCalendar.START_MINUTE
	await _vehicle_hit(res, host)
	await _airship_hit(res, host)
	await _single_rig_pause(res, host)
	await _rig_halt_tick(res, host)
	_mixed_home_pose(res)
	await MapVehicleCases.run_all(res, host)
	MapWildCases.run_all(res)
	await MapCampCases.run_all(res, host)
	MapTownZoneCases.run_all(res)
	HaltPlanCases.run_all(res)
	MapBridgeClaimCases.run_all(res)
	MapVehicleLiftCases.run_all(res, host)
	MapTrainCases.run_all(res, host)
	MapVehicleDeckCases.run_all(res, host)
	MapVehicleJoinCases.run_all(res, host)
	MapTrainHaltCases.run_all(res, host)
	MapVehicleSliceCases.run_all(res)
	await MapVehicleMotionCases.run_all(res, host)
	MapAirHeightCases.run_all(res, host)
	MapAirHoverCases.run_all(res)
	MapAirLinkCases.run_all(res, host)
	MapUniforms.set_gate(null)
	MapUniforms.set_night(0.0)
	MapUniforms.set_daylight(Vector3.ONE)
	MapUniforms.set_anim_frame(0)
	MapTestFixtures.drop(spy)
	CampaignClock.minutes = clock_was
	return TestFixtures.summarize(res, "MAP VEHICLE")
static func _pause_stops(res: Dictionary, host: Node, spy: GateSpy) -> void:
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	sim.bind_clock(clock)
	sim.refresh(10, true)
	clock.ticked.emit(10, 40)
	var easing: bool = sim.is_processing()
	clock.speed_changed.emit(ClockRunner.Speed.PAUSE)
	var before: Array[Dictionary] = sim.poses().duplicate(true)
	var dirty: int = spy.dirty
	var emits := TestFixtures.count_signal(sim.poses_changed)
	MapTestFixtures.hush_clocks(host, true)
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	MapTestFixtures.hush_clocks(host, false)
	TestFixtures.check(res, "a pause ends the ease and stops processing", easing and not sim.is_processing(), "")
	TestFixtures.check(res, "paused clock: poses unchanged over two frames", sim.poses() == before and emits.count == 0,
		"emits %d" % emits.count)
	TestFixtures.check(res, "paused clock: gate not dirtied", spy.dirty == dirty, "%d -> %d" % [dirty, spy.dirty])
	sim.unbind_clock()
	MapTestFixtures.drop(sim)
	MapTestFixtures.drop(clock)

static func _caravan_dispatch(res: Dictionary) -> void:
	var t: Vector2 = MapVehicleCases.target()
	var home: Vector2 = MapPartyLinks.home_img()
	TestFixtures.check(res, "a caravan target with a route both ways exists", t != Vector2.ZERO, "")
	if t == Vector2.ZERO:
		return
	var d: int = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1440 + 480
	var job: ActiveRun = ActiveRun.new()
	job.travel_mode = "caravan"
	job.return_mode = "caravan"
	job.entry_id = 3
	job.dispatched_minute = d
	job.depart_minute = d
	var out_end: int = Reachability.arrival_minute(d, MapVehicleCases.TRAVEL_MIN)
	var ret: int = out_end + 360
	var back_end: int = Reachability.arrival_minute(ret, MapVehicleCases.TRAVEL_MIN)
	var mv: MapMercVehicles = MapVehicleCases.vehicles(job, t, "caravan", true, ret)
	var want: Array = [[d - 1, S.AT_HALL], [d, S.OUT], [out_end - 1, S.OUT], [out_end, S.AT_TARGET],
		[ret - 1, S.AT_TARGET], [ret, S.BACK], [back_end - 1, S.BACK], [back_end, -1]]
	var bad: String = ""
	for w: Array in want:
		var at_target: bool = int(w[1]) == S.AT_TARGET
		var p: Dictionary = mv._pose(3, int(w[0])) if at_target else MapVehicleCases.pose(mv, int(w[0]), 3)
		var got: int = int(p.get("state", -1))
		bad += "" if got == int(w[1]) else " m%d=%d(want %d)" % [w[0], got, w[1]]
		bad += "" if not at_target or bool(p["hidden"]) else " m%d shown" % w[0]
	TestFixtures.check(res, "states at each boundary minute, hidden at a town target", bad == "", bad)
	var hall: Dictionary = MapVehicleCases.pose(mv, d - 1, 3)
	TestFixtures.check(res, "hall and target positions", not hall.is_empty()
		and (hall["img"] as Vector2).distance_to(home) < 0.01
		and (mv._pose(3, out_end)["img"] as Vector2).distance_to(t) < 0.01
		and (mv._pose(3, ret - 1)["img"] as Vector2).distance_to(t) < 0.01, "")
	var night: ActiveRun = job.duplicate() as ActiveRun
	night.dispatched_minute = d - 480
	var nv: MapMercVehicles = MapVehicleCases.vehicles(night, t, "caravan")
	var ns: int = int(MapVehicleCases.pose(nv, d - 1, 3).get("state", -1))
	TestFixtures.check(res, "night dispatch waits for dawn, then goes out", ns == S.WAIT_DAWN
		and int(MapVehicleCases.pose(nv, d, 3)["state"]) == S.OUT, str(ns))
	var foot: ActiveRun = job.duplicate() as ActiveRun
	foot.travel_mode = "foot"
	foot.team = MapVehicleCases.party(4)
	var fv: MapMercVehicles = MapVehicleCases.vehicles(foot, t, "foot")
	var fp: Dictionary = MapVehicleCases.pose(fv, d + 10, 3)
	var undrawn: MapMercVehicles = MapVehicleCases.vehicles(job, t, "caravan", false)
	TestFixtures.check(res, "a foot link draws a foot party; an undrawn link draws nothing", fv.link_count() == 1
		and StringName(fp.get("kind", &"")) == &"foot" and int(fp.get("count", -1)) == foot.uids().size()
		and undrawn.pose_at(d + 10).is_empty(), str(fp).left(200))
	TestFixtures.check(res, "kind_of maps horse, train and airship", MapPartyLinks.kind_of("horse") == &"coach"
		and MapPartyLinks.kind_of("train") == &"train" and MapPartyLinks.kind_of("airship") == &"airship", "")
	var day: Dictionary = mv._pose(3, d + 830)
	var halted: Dictionary = mv._pose(3, d + 900)
	var later: Dictionary = mv._pose(3, d + 1140)
	var dawn: Dictionary = mv._pose(3, d + 1400)
	TestFixtures.check(res, "coach moves by day, halts 22:00 to 06:00, shown or hidden",
		StringName(day.get("kind", &"")) == &"coach" and bool(day.get("moving", false)) and not bool(halted.get("moving", true))
		and _img(halted).distance_to(_img(later)) < 0.001 and bool(dawn.get("moving", false))
		and _img(dawn).distance_to(_img(later)) > 0.01, "%s | %s" % [str(halted).left(120), str(dawn).left(120)])
	var near: float = _img(MapVehicleCases.pose(mv, out_end - 1, 3)).distance_to(t)
	var before_end: float = _img(MapVehicleCases.pose(mv, out_end - 120, 3)).distance_to(t)
	TestFixtures.check(res, "arrival lands on the target at the travel minutes", near < before_end, "")

static func _img(p: Dictionary) -> Vector2:
	var v: Variant = p.get("img", Vector2.INF)
	return v if v is Vector2 else Vector2.INF

static func _layer_smoke_wind(res: Dictionary, host: Node, spy: GateSpy) -> void:
	var layer: MapVehicleLayer = null
	if MapTestFixtures.require_baked(res, "vehicle_kits/hashes"):
		layer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
		var ok: bool = layer.setup(B + "vehicle_kits/")
		TestFixtures.check(res, "layer builds 19 meshes and the shader loads", ok and layer._meshes.size() == 19
			and load(MapVehicleLayer.SHADER) is Shader, "")
		TestFixtures.check(res, "layer holds an Instances MapInstanceLayer",
			layer.get_node_or_null("Instances") is MapInstanceLayer, "")
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	var smoke: MapSmoke = MapTestFixtures.node(host, MapSmoke.new()) as MapSmoke
	var puff: Mesh = layer.mesh(&"vh_puff") if layer != null else null
	smoke.setup(puff, layer.material_for("", true) if layer != null else null, wind)
	for i: int in 650:
		smoke.spawn(Vector2(i, 0.0), 0.0, 0.0)
	TestFixtures.check(res, "smoke pool cap holds at 600", smoke.live() == MapVehicleConst.SMOKE_POOL, str(smoke.live()))
	wind._write_dir(wind.direction())
	var w0: int = wind.writes()
	var d0: int = spy.dirty
	var bad: String = ""
	var wrote: int = 0
	for i: int in 300:
		var last: float = wind._last
		var before: int = wind.writes()
		var any: bool = wind.advance(0.05)
		var did: bool = wind._last != last
		wrote += int(did)
		bad += "" if did == (last < 0.0 or absf(wind.wind() - last) >= MapWind.WRITE_MIN) else " %d" % i
		bad += "" if any == (wind.writes() > before) else " r%d" % i
	TestFixtures.check(res, "wind writes only when it moved 1/64", bad == "" and wrote > 0 and wrote < 300,
		"%d of 300%s" % [wrote, bad])
	TestFixtures.check(res, "writes() and the gate follow the writes", wind.writes() - w0 >= wrote and spy.dirty > d0, "")
	_wind_heading(res, wind, spy)
	_wind_paused_start(res, host)
	for n: Node in [smoke, wind, layer]:
		MapTestFixtures.drop(n)

#The heading eases toward the field goal over game minutes: unit length, about 63% of a turn in 30 minutes, settled
#after 240, writes on a 1/64 move, still on a still clock.
static func _wind_heading(res: Dictionary, wind: MapWind, spy: GateSpy) -> void:
	var d: Vector2 = wind.direction()
	TestFixtures.check(res, "wind direction is unit length", absf(d.length() - 1.0) < 1e-4, "%.5f" % d.length())
	var saved: int = CampaignClock.minutes
	var base: Vector2 = wind.heading()
	wind.set_goal(base * 0.8)
	var goal: Vector2 = base.rotated(PI * 0.5)
	wind.set_goal(goal * 0.8)
	var w0: int = wind.writes()
	var d0: int = spy.dirty
	var bad: String = ""
	var wrote: int = 0
	var half: float = 0.0
	for i: int in 240:
		CampaignClock.minutes = saved + i + 1
		var last: Vector2 = wind._last_dir
		var writes: int = wind.writes()
		wind.advance(MapVehicleConst.WIND_DT)
		var now: Vector2 = wind.direction()
		var did: bool = wind._last_dir != last
		wrote += wind.writes() - writes
		var moved: bool = absf(now.x - last.x) >= MapWind.WRITE_MIN or absf(now.y - last.y) >= MapWind.WRITE_MIN
		bad += "" if did == moved else " %d" % i
		if i == 29:
			half = 1.0 - absf(wind.heading().angle_to(goal)) / (PI * 0.5)
	var off: float = absf(rad_to_deg(wind.heading().angle_to(goal)))
	CampaignClock.minutes = saved
	TestFixtures.check(res, "30 game minutes close 55..70% of a heading turn", half >= 0.55 and half <= 0.7,
		"%.3f" % half)
	TestFixtures.check(res, "240 game minutes settle the heading within 1 deg", off <= 1.0, "%.3f deg" % off)
	TestFixtures.check(res, "wind heading writes only when it moved 1/64", bad == "" and wrote > 0, "%d writes%s" % [wrote, bad])
	#A write marks the gate for its uniform and for each of the three moving offsets it rebases that changed.
	var marks: int = spy.dirty - d0
	TestFixtures.check(res, "writes count and mark the gate", wind.writes() - w0 == wrote
		and marks >= wrote and marks <= wrote * 4, "%d marks for %d writes" % [marks, wrote])
	wind.set_goal(goal.rotated(-PI * 0.5) * 0.8)
	var held: Vector2 = wind.heading()
	wind.advance(MapVehicleConst.WIND_DT)
	TestFixtures.check(res, "a still clock keeps the heading", wind.heading() == held, "")
	wind.set_goal(Vector2.ZERO)

#A wind built under a paused clock writes the heading at once, with no advance.
static func _wind_paused_start(res: Dictionary, host: Node) -> void:
	var clock: ClockRunner = MapTestFixtures.node(host, ClockRunner.new()) as ClockRunner
	var followed: ClockRunner = GameState.clock
	GameState.clock = clock
	MapUniforms.set_wind_dir(Vector2.ZERO)
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	var want: Vector2 = wind.direction()
	var got: Variant = MapUniforms.last(&"map_wind_dir")
	TestFixtures.check(res, "a wind under a paused clock writes its heading on entering the tree",
		clock.speed == ClockRunner.Speed.PAUSE and got is Vector2 and (got as Vector2).is_equal_approx(want)
		and wind.writes() == 1, "got %s want %s writes %d" % [str(got), str(want), wind.writes()])
	GameState.clock = followed
	MapTestFixtures.drop(wind)
	MapTestFixtures.drop(clock)

static func _vehicle_hit(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var cam: MapCamera = view.camera()
	var merc: MapTestFixtures.StubMerc = MapTestFixtures.StubMerc.new()
	merc.at = MapPartyLinks.home_img()
	merc.active = true
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), merc)
	cam.set_target(merc.at)
	cam.settle()
	var picker: MapVehiclePicker = MapTestFixtures.node(host, MapVehiclePicker.new()) as MapVehiclePicker
	picker.setup(view, cam, sim)
	view.set_vehicle_hit(picker.hit_pose)
	sim.refresh(CampaignClock.now(), true)
	await host.get_tree().process_frame
	var at: Variant = picker.screen_point(merc.at)
	TestFixtures.check(res, "the vehicle projects to a band point", at is Vector2, "")
	if at is Vector2:
		var p: Vector2 = at
		TestFixtures.check(res, "hit at the projected point returns the id", picker.hit(p) == 9, str(picker.hit(p)))
		TestFixtures.check(res, "hit 30 px away returns -1", picker.hit(p + Vector2(30.0, 0.0)) == -1, "")
		MapVehicleCases.vehicle_pick(res, view, picker, p, p + Vector2(30.0, 0.0))
		merc.active = false
		sim.refresh(CampaignClock.now(), true)
		TestFixtures.check(res, "no linked vehicle gives -1", picker.hit(p) == -1, "")
	MapTestFixtures.drop(picker)
	MapTestFixtures.drop(sim)
	view.queue_free()
	await host.get_tree().process_frame

static func _single_rig_pause(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
	TestFixtures.check(res, "the view holds exactly one VehicleRig", rigs.size() == 1 and rigs[0] is MapVehicleRig,
		"%d found" % rigs.size())
	if rigs.size() == 1 and rigs[0] is MapVehicleRig:
		var sim: MapVehicleSim = (rigs[0] as MapVehicleRig).sim()
		if sim != null: sim._on_speed_changed(ClockRunner.Speed.PAUSE)
		await host.get_tree().process_frame
		await host.get_tree().process_frame
		var running: bool = MapTestFixtures.anim_busy(view)
		TestFixtures.check(res, "at PAUSE the sim is idle", sim != null and not sim.is_processing(), "")
		TestFixtures.check(res, "at PAUSE the anim clock holds no vehicle or fire token", not running, "")
	view.queue_free()
	await host.get_tree().process_frame

#A scheduler that builds its home list after the rig linked its run: the link keeps the old list until the next clock
#tick, which hands the view the list and built bits the scheduler holds then, without a relink.
static func _rig_halt_tick(res: Dictionary, host: Node) -> void:
	var board_was: ContractBoard = GameState.board
	var runs_was: Dictionary = GameState.active_contracts
	var board: ContractBoard = ContractBoard.new()
	var entry: BoardEntry = BoardEntry.new()
	entry.id = 77
	var sched: ContractScheduler = ContractScheduler.new()
	sched.out_halts.assign([{"night": MapVehicleConst.NIGHT_HALT_FROM, "town": "", "w": 5.0}])
	sched.halts_built = 1
	sched.back_start_minute = CampaignClock.now()
	entry.scheduler = sched
	board.entries.append(entry)
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = entry.id
	GameState.board = board
	GameState.active_contracts = {entry.id: run}
	var view: MapView = MapTestFixtures.make_view(host)
	var merc: MapMercVehicles = null
	for i: int in RIG_WAIT_FRAMES:
		await host.get_tree().process_frame
		var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
		merc = (rigs[0] as MapVehicleRig)._merc if rigs.size() == 1 else null
		if merc != null and merc.link_count() == 1:
			break
	var linked: bool = merc != null and merc._links.has(entry.id)
	var before: int = int((merc._links[entry.id] as Dictionary).get("halts", {}).get("built", -1)) if linked else -1
	var home: Array[Dictionary] = [{"night": MapVehicleConst.NIGHT_HALT_FROM + HaltPlan.DAY_MIN, "town": "listed", "w": 9.0}]
	sched.back_halts = home
	sched.halts_built |= 2
	var still: int = int((merc._links[entry.id] as Dictionary).get("halts", {}).get("built", -1)) if linked else -1
	if GameState.clock != null:
		GameState.clock.ticked.emit(CampaignClock.now(), CampaignClock.now())
	var after: Dictionary = (merc._links[entry.id] as Dictionary).get("halts", {}) if linked else {}
	var updated: bool = linked and before == 1 and still == 1 and int(after.get("built", -1)) == 3 \
		and after.get("back", []) == home and after.get("out", []) == sched.out_halts
	TestFixtures.check(res,
		"rig: a scheduler whose home list is built at the first night home updates the link at the next tick", updated,
		"linked %s before %d still %d after %s" % [linked, before, still, after])
	view.queue_free()
	await host.get_tree().process_frame
	GameState.board = board_was
	GameState.active_contracts = runs_was

#A party out by train or airship with a foot leg home stands at the home point of its link at the end of that leg.
static func _mixed_home_pose(res: Dictionary) -> void:
	var t: Vector2 = HaltPlanCases.foot_target()
	var home: Vector2 = LocationPoint.trip_start(t, "foot")
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = 6
	run.team = MapVehicleCases.party(4)
	run.return_mode = "foot"
	run.depart_minute = TrynnCalendar.START_MINUTE
	var mode: String = ""
	var pose: Dictionary = {}
	var ok: bool = false
	for key: String in ["train", "airship"]:
		var start: Vector2 = LocationPoint.trip_start(t, key)
		var out: Dictionary = RouteMeasure.measure(start, t, key) if t != Vector2.INF else {}
		if start == home or not bool(out.get("ok", false)):
			continue
		run.travel_mode = key
		var travel: int = int(out["minutes"])
		var link: Dictionary = {"entry_id": 6, "run": run, "start_img": start, "home_img": home, "target_img": t,
			"mode": key, "return_mode": "foot", "placed": true, "travel_min": travel, "back_min": -1,
			"back_start": run.depart_minute + travel + HaltPlan.DAY_MIN}
		var mv: MapMercVehicles = MapMercVehicles.new()
		mv.rebuild([link])
		var legs: Vector4i = mv._legs(6)
		ok = bool((mv._trips[6]["back"] as Dictionary).get("ok", false))
		pose = mv._pose(6, legs.w)
		mode = key
		break
	var img: Vector2 = pose.get("img", Vector2.INF)
	TestFixtures.check(res, "merc party: the last pose of a mixed-mode leg home lies at the home point",
		ok and int(pose.get("state", -1)) == MapVehicleConst.State.DONE and img.distance_to(home) <= POSE_EPS_PX,
		"mode %s home %s pose %s state %d" % [mode, home, img, int(pose.get("state", -1))])

static func _vehicle_kits(res: Dictionary) -> void:
	var ids: PackedStringArray = PixelKitVehicles.ids()
	TestFixtures.check(res, "ids() has 19 entries with both airship frames", ids.size() == 19
		and ids.has("vh_airship#0") and ids.has("vh_airship#1"), "%d ids" % ids.size())
	var atlas: PixelAtlas = PixelAtlas.new()
	atlas.json_path = PixelKitVehicles.ATLAS_JSON
	atlas.reload()
	var parsed: Variant = MapTestFixtures.json(MapVehicleCases.FIX)
	var fix: Dictionary = parsed as Dictionary if parsed is Dictionary else {}
	var empty: String = ""
	var off: String = ""
	for id: String in ids:
		var m: ArrayMesh = PixelKitVehicles.build(id, atlas)
		empty += "" if m.get_surface_count() > 0 and m.surface_get_array_len(0) > 0 else " " + id
		off += _kit_diff(id, fix)
	TestFixtures.check(res, "every id builds a non-empty mesh", empty == "", empty)
	var puff: ArrayMesh = PixelKitVehicles.build("vh_puff", atlas)
	var tris: int = floori(puff.get_faces().size() / 3.0)
	var norms: PackedVector3Array = PackedVector3Array()
	if puff.get_surface_count() > 0 and puff.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] != null:
		norms = puff.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var unit: bool = not norms.is_empty()
	for v: Vector3 in norms:
		unit = unit and absf(v.length() - 1.0) < 1e-3
	TestFixtures.check(res, "vehicle box has 12 triangles, unit normals", tris == 12 and unit,
		"tris %d unit %s" % [tris, unit])
	TestFixtures.check(res, "part count, kinds and box dims match", off == "" and fix.size() == 19, off)
	_kit_files(res, ids)

#Empty when the parts of vehicle id match the fixture rows (count, kind, box dims and position); else a note.
static func _kit_diff(id: String, fix: Dictionary) -> String:
	var parts: Array[PixelPart] = PixelKitVehicles.parts_of(id)
	var rows: Array = (fix.get(id, {}) as Dictionary).get("parts", [])
	if parts.size() != rows.size() or rows.is_empty():
		return " %s %d/%d" % [id, parts.size(), rows.size()]
	for i: int in parts.size():
		var r: Dictionary = rows[i]
		var p: PixelPart = parts[i]
		if String(r["kind"]) != String(p.kind):
			return " %s part %d kind %s/%s" % [id, i, p.kind, r["kind"]]
		if String(r["kind"]) != "box":
			continue
		var got: Array = [p.w, p.d, p.h, p.x, p.z, p.y]
		var want: Array = (r["box"] as Array) + (r["pos"] as Array)
		for k: int in 6:
			if absf(float(got[k]) - float(want[k])) > 1e-3:
				return " %s box %d field %d %s/%s" % [id, i, k, got[k], want[k]]
	return ""

static func _kit_files(res: Dictionary, ids: PackedStringArray) -> void:
	var variants: int = 0
	for id: String in PixelKitBuilder.ids():
		variants += PixelKitBuilder.variant_count(StringName(id))
	TestFixtures.check(res, "PixelKitBuilder 148 ids, 155 variants", PixelKitBuilder.ids().size() == 148 and variants == 155,
		str(variants))
	var hv: Variant = MapTestFixtures.json(B + "vehicle_kits/hashes.json")
	var keys: Array = (hv as Dictionary).keys() if hv is Dictionary else []
	var bad: String = ""
	for id: String in ids:
		var file: String = B + "vehicle_kits/" + id.replace("#", "_") + ".res"
		bad += "" if keys.has(id) and ResourceLoader.exists(file) and ResourceLoader.load(file) is ArrayMesh else " " + id
	TestFixtures.check(res, "vehicle_kits: 19 hashed meshes load", keys.size() == 19 and bad == "", bad)

#Index of the only airship row of t; -1 when there is none or more than one.
static func _air_index(t: MapVehicleTimetable) -> int:
	var at: int = -1
	for i: int in (t.count() if t != null else 0):
		if str(t.row(i).get("kind", "")) == "airship":
			if at >= 0:
				return -1
			at = i
	return at

#Map px stop of each AIR_CITIES city in list order: the anchor of the first station named after it, replaced by the
#anchor of its last settlement row with kind other than station when one exists; a city with no station ends the list.
static func _city_points(stations: Array, settlements: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for city: String in AIR_CITIES:
		var at: Variant = null
		for s: Variant in stations:
			var label: String = String((s as Dictionary).get("name", "")) if s is Dictionary else ""
			if at == null and (label == city or label.begins_with(city + " ")):
				at = Vector2(float(s["x"]), float(s["z"]))
		for row: Variant in settlements:
			var d: Dictionary = row as Dictionary if row is Dictionary else {}
			if at != null and String(d.get("name", "")) == city and String(d.get("kind", "")) != "station":
				at = Vector2(float(d["x"]), float(d["z"]))
		if at == null:
			return out
		out.append(MapSpace.img_to_map(at))
	return out

static func _airship_row(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, MapVehicleTimetable.FILE_NAME.get_basename()):
		return
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data(MapTestFixtures.baked_json("vehicle_routes"))
	var i: int = _air_index(t)
	TestFixtures.check(res, "the baked table holds exactly one airship row", i >= 0, "")
	if i < 0:
		return
	var r: Dictionary = t.row(i)
	var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(r.get("path", []) as Array))
	var want: PackedVector2Array = _city_points(MapTestFixtures.baked_json("station_list").get("stations", []),
		MapTestFixtures.baked_json("settlements").get("settlements", []))
	var at: PackedInt32Array = _stop_index(pts, want)
	var off: String = "" if at.size() == 15 and want.size() == 15 and at[0] == 0 and pts[pts.size() - 1] == pts[0] \
		else "%d/%d" % [at.size(), want.size()]
	for k: int in (15 if off == "" else 0):
		for j: int in k:
			off += "" if want[j].distance_to(want[k]) > 1.0 else " %d=%d" % [j, k]
	TestFixtures.check(res, "airship loop: 15 distinct stops at the city stops in order, closed", off == "", off)
	var cyc: int = t.cycle_of(i)
	TestFixtures.check(res, "airship cycle is whole days and local 0 is 06:00", cyc > 0 and cyc % 1440 == 0
		and int(r.get("offset_min", -1)) == 360, "cycle %d offset %s" % [cyc, r.get("offset_min")])
	var seg: PackedFloat32Array = PackedFloat32Array(r.get("seg", []) as Array)
	var dwell: float = float(MapVehicleConst.AIRSHIP_DWELL_MIN)
	var last_q: int = (seg.size() >> 2) - 1
	var bad_night: String = ""
	var bad_day: String = ""
	var nights: int = 0
	var days: int = 0
	var closing: String = "none"
	for q: int in range(1, seg.size() >> 2):
		var prev_moved: bool = seg[q * 4 - 2] != seg[q * 4 - 1]
		var stopped: bool = seg[q * 4 + 2] == seg[q * 4 + 3]
		if not prev_moved or not stopped:
			continue
		var arrive: float = seg[q * 4]
		var leave: float = seg[q * 4 + 1]
		var day_end: float = ceilf(arrive / 1440.0) * 1440.0
		if q == last_q:
			var ok_end: bool = absf(leave - day_end) < 0.01
			closing = "ok" if ok_end else "q%d leaves %.2f want %.2f" % [q, leave, day_end]
			bad_night += "" if ok_end else " close"
			continue
		var clock: float = fposmod(arrive + 360.0, 1440.0)
		if clock >= MapVehicleConst.NIGHT_HALT_FROM or clock < MapVehicleConst.NIGHT_HALT_TO:
			nights += 1
			var want_night: float = maxf(arrive + dwell, day_end)
			bad_night += "" if absf(leave - want_night) < 0.01 else " q%d" % q
		else:
			days += 1
			bad_day += "" if absf(leave - (arrive + dwell)) < 0.01 else " q%d" % q
	TestFixtures.check(res, "night arrivals hold until 06:00 and at least the dwell", nights > 0 and bad_night == "",
		"%d night arrivals%s, closing hold %s" % [nights, bad_night, closing])
	TestFixtures.check(res, "day arrivals leave after AIRSHIP_DWELL_MIN", days > 0 and bad_day == "",
		"%d day arrivals%s" % [days, bad_day])
	var alt: int = int(r.get("alt_y", -1))
	var prof: PackedFloat32Array = PackedFloat32Array(r.get("alt_profile", []) as Array)
	var top: float = -INF
	for v: float in prof:
		top = maxf(top, v)
	var km: Array = r.get("cum_km", [])
	var stand_y: float = FlightProfile.value_at(prof, float(km.back()) if not km.is_empty() else 0.0, 0.0)
	var p0: Dictionary = t.pose_at(i, 360)
	var y0: float = float(p0.get("alt_y", -1.0))
	TestFixtures.check(res, "at 06:00 day 0 the airship stands above Alcazar at alt_y", not prof.is_empty()
		and alt == mini(ceili(top), 400) and _img(p0).distance_to(MapSpace.map_to_img(pts[0])) < 0.01
		and absf(y0 - stand_y) <= 0.11 and MapAirHeightCases.baked_stop_ok(y0) and not bool(p0.get("moving", true)),
		"alt_y %d top %.1f pose %.3f stand_y %.3f %s" % [alt, top, y0, stand_y, str(p0)])
	var pre: Dictionary = t.pose_at(i, 359)
	var turn: float = absf(wrapf(float(p0.get("heading", 0.0)) - float(pre.get("heading", 9.0)), -PI, PI))
	TestFixtures.check(res, "the heading and bank carry over the cycle wrap above Alcazar", turn < 0.001
		and absf(float(p0.get("bank", 1.0))) < 0.001 and absf(float(pre.get("bank", 1.0))) < 0.001,
		"turn %.4f bank %s %s" % [turn, pre.get("bank"), p0.get("bank")])
	var s1: int = at[1] if at.size() > 1 and seg.size() >= 8 else 1
	var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
	var mid: Dictionary = t.pose_at(i, 360.0 + _minute_at(seg, 1, (cum[s1 - 1] + cum[s1]) * 0.5))
	var a: Vector2 = MapSpace.map_to_img(pts[s1 - 1])
	var b: Vector2 = MapSpace.map_to_img(pts[s1])
	var on: Vector2 = Geometry2D.get_closest_point_to_segment(_img(mid), a, b)
	TestFixtures.check(res, "a pose mid way along the straight tail of the first leg lies on it, heading along it, level",
		bool(mid.get("moving", false)) and on.distance_to(_img(mid)) < 0.05 and _img(mid).distance_to(a) > 1.0
		and _img(mid).distance_to(b) > 1.0 and absf(angle_difference(float(mid["heading"]), (b - a).angle())) < 1e-4
		and absf(float(mid.get("bank", 1.0))) < 1e-6, str(mid))

#Path index of each stop in want order, searched forward from the last; stops early when one is missing.
static func _stop_index(pts: PackedVector2Array, want: PackedVector2Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var from: int = 0
	for w: Vector2 in want:
		var found: int = -1
		for j: int in range(from, pts.size()):
			if pts[j].distance_to(w) < 0.01:
				found = j
				break
		if found < 0:
			return out
		out.append(found)
		from = found + 1
	return out

#Local minute at km on the flight seg quad q.
static func _minute_at(seg: PackedFloat32Array, q: int, km: float) -> float:
	var o: int = q * 4
	return seg[o] + (km - seg[o + 2]) / (seg[o + 3] - seg[o + 2]) * (seg[o + 1] - seg[o])

static func _airship_rules(res: Dictionary) -> void:
	var tl: int = MapVehicleConst.MERC_COACH_CAP
	var al: int = tl + MapVehicleConst.MERC_TRAIN_CAP
	var ids: Array[int] = [0, tl - 1, tl, al - 1, al, al + MapVehicleConst.MERC_AIRSHIP_CAP - 1]
	var kinds: Array[StringName] = [&"coach", &"coach", &"train", &"train", &"airship", &"airship"]
	var bad: String = ""
	for k: int in ids.size():
		var got: StringName = MapMercVehicles._pool_kind(ids[k])
		bad += "" if got == kinds[k] else " %d:%s" % [ids[k], got]
	TestFixtures.check(res, "mercenary pool ids fall into coach, train and airship blocks in order", bad == "", bad)
	var lo_ok: bool = MapMercVehicles._pool_lo(&"coach") == 0 and MapMercVehicles._pool_lo(&"train") == tl \
		and MapMercVehicles._pool_lo(&"airship") == al
	var cap_ok: bool = MapMercVehicles._pool_cap(&"coach") == MapVehicleConst.MERC_COACH_CAP \
		and MapMercVehicles._pool_cap(&"train") == MapVehicleConst.MERC_TRAIN_CAP \
		and MapMercVehicles._pool_cap(&"airship") == MapVehicleConst.MERC_AIRSHIP_CAP
	TestFixtures.check(res, "mercenary pool bounds and capacities agree with the pool kinds", lo_ok and cap_ok,
		"lo %s cap %s" % [lo_ok, cap_ok])
	var alt: float = MapVehicleConst.AIRSHIP_ALT_Y
	var p: Vector2 = Vector2(10, 10)
	var ya: float = MapVehicleGround.new().y_at(p, &"airship", 5.0)
	var la: float = MapVehicleGround.lift(null, p, &"airship", 5.0)
	var lc: float = MapVehicleGround.lift(null, p, &"coach", 5.0)
	TestFixtures.check(res, "an airship rides at its fixed altitude while a coach without decks keeps its base height",
		is_equal_approx(ya, alt) and is_equal_approx(la, alt) and is_equal_approx(lc, 5.0),
		"y_at %f lift %f coach %f" % [ya, la, lc])
	if not MapTestFixtures.require_baked(res, MapVehicleTimetable.FILE_NAME.get_basename()):
		return
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data(MapTestFixtures.baked_json("vehicle_routes"))
	var i: int = _air_index(t)
	if i < 0:
		TestFixtures.check(res, "the vehicle table has an airship row", false, "no airship row")
		return
	var r: Dictionary = t.row(i)
	var seg: PackedFloat32Array = PackedFloat32Array(r.get("seg", []) as Array)
	var pts: PackedVector2Array = MapSpace.pairs(PackedFloat32Array(r.get("path", []) as Array))
	var cum: PackedFloat32Array = PackedFloat32Array(r.get("cum_km", []) as Array)
	var at: PackedInt32Array = _stop_index(pts, _city_points(MapTestFixtures.baked_json("station_list").get("stations", []),
		MapTestFixtures.baked_json("settlements").get("settlements", [])))
	if at.size() != AIR_CITIES.size() or seg.size() < at.size() * 8:
		TestFixtures.check(res, "the airship path holds every city stop", false, "%d stops" % at.size())
		return
	at.append(pts.size() - 1)
	var off: float = float(r.get("offset_min", 0))
	_air_parked(res, t, i, pts, seg, at, off)
	_air_arcs(res, t, i, pts, cum, seg, at, off)
	_air_bank(res, t, i, cum, seg, at, off)
	_air_departures(res, pts, at)
	_air_avoid(res, t, i, pts, at)
	_air_turn_signs(res, t, i, seg, off)
	_air_two_turns(res)

#Heading of the leg arriving at path point v; the last leg for the first point.
static func _parked(pts: PackedVector2Array, v: int) -> float:
	return (pts[v] - pts[v - 1]).angle() if v > 0 else (pts[pts.size() - 1] - pts[pts.size() - 2]).angle()

#Over the longest stop after a flight the airship keeps the heading it arrived with and flies level.
static func _air_parked(res: Dictionary, t: MapVehicleTimetable, i: int, pts: PackedVector2Array, seg: PackedFloat32Array,
		at: PackedInt32Array, off: float) -> void:
	var best: int = 1
	for k: int in range(1, at.size() - 1):
		if seg[k * 8 + 1] - seg[k * 8] > seg[best * 8 + 1] - seg[best * 8]:
			best = k
	var t0: float = seg[best * 8]
	var t1: float = seg[best * 8 + 1]
	var want: float = _parked(pts, at[best])
	var bad: String = ""
	var m: float = t0 + 0.25
	while m < t1:
		var p: Dictionary = t.pose_at(i, off + m)
		if bool(p["moving"]) or float(p["bank"]) != 0.0 or absf(angle_difference(float(p["heading"]), want)) > 1e-5:
			bad += " %.2f" % m
		m += 7.25
	TestFixtures.check(res, "a parked airship keeps its arrival heading at bank 0 for the whole stop",
		t1 - t0 >= float(MapVehicleConst.AIRSHIP_DWELL_MIN) and bad == "", "stop %d %.0f..%.0f%s" % [best, t0, t1, bad])

#On the first leg with a baked arc: bank into the turn mid arc, level mid tail, a half minute pose between its
#whole minute neighbours; over the whole cycle the heading moves at most the arc rate per minute while flying.
static func _air_arcs(res: Dictionary, t: MapVehicleTimetable, i: int, pts: PackedVector2Array, cum: PackedFloat32Array,
		seg: PackedFloat32Array, at: PackedInt32Array, off: float) -> void:
	var k: int = -1
	for j: int in at.size() - 1:
		if at[j + 1] - at[j] >= 3:
			k = j
			break
	if k < 0:
		TestFixtures.check(res, "the airship path has a leg with a turning arc", false, "")
		return
	var tail: int = at[k + 1] - 1
	var turn: float = wrapf((pts[at[k + 1]] - pts[tail]).angle() - _parked(pts, at[k]), -PI, PI)
	var m_arc: float = _minute_at(seg, k * 2 + 1, (cum[at[k]] + cum[tail]) * 0.5)
	var arc: Dictionary = t.pose_at(i, off + m_arc)
	var line: Dictionary = t.pose_at(i, off + _minute_at(seg, k * 2 + 1, (cum[tail] + cum[at[k + 1]]) * 0.5))
	var ab: float = float(arc["bank"])
	TestFixtures.check(res, "the airship banks toward the turn inside an arc and flies level on the straight tail",
		bool(arc["moving"]) and bool(line["moving"]) and ab != 0.0 and signf(ab) == signf(turn)
		and absf(ab) <= MapVehicleConst.AIRSHIP_BANK + 1e-6 and absf(float(line["bank"])) < 1e-6,
		"leg %d turn %.3f arc bank %f line bank %f" % [k, turn, ab, float(line["bank"])])
	var m0: float = floorf(m_arc)
	var pa: Dictionary = t.pose_at(i, off + m0)
	var ph: Dictionary = t.pose_at(i, off + m0 + 0.5)
	var pb: Dictionary = t.pose_at(i, off + m0 + 1.0)
	var on: Vector2 = Geometry2D.get_closest_point_to_segment(_img(ph), _img(pa), _img(pb))
	var d1: float = angle_difference(float(pa["heading"]), float(ph["heading"]))
	var d2: float = angle_difference(float(ph["heading"]), float(pb["heading"]))
	TestFixtures.check(res, "an airship pose at a half minute lies between the poses of the minutes either side",
		on.distance_to(_img(ph)) < 0.02 and _img(ph).distance_to(_img(pa)) > 0.05 and _img(ph).distance_to(_img(pb)) > 0.05
		and d1 != 0.0 and signf(d1) == signf(d2), "%s %s %s turn %f %f" % [_img(pa), _img(ph), _img(pb), d1, d2])
	var worst: float = 0.0
	var prev: Dictionary = t.pose_at(i, off)
	for m: int in range(1, t.cycle_of(i) + 1):
		var p: Dictionary = t.pose_at(i, off + m)
		if bool(p["moving"]) and bool(prev["moving"]):
			worst = maxf(worst, absf(angle_difference(float(prev["heading"]), float(p["heading"]))))
		prev = p
	TestFixtures.check(res, "a flying airship turns at most the arc rate per minute",
		worst > 0.0 and worst <= MapVehicleConst.AIRSHIP_ARC_RATE * 1.02 + 1e-4,
		"worst %.5f rad/min, arc rate %.5f" % [worst, MapVehicleConst.AIRSHIP_ARC_RATE])

#Bank per leg: near 0 a half minute after leaving the stop, 0 at the tangent point and on a leg with no arc, full mid
#way along the longest turn; over the whole cycle the bank moves at most the ramp slope per minute.
static func _air_bank(res: Dictionary, t: MapVehicleTimetable, i: int, cum: PackedFloat32Array, seg: PackedFloat32Array,
		at: PackedInt32Array, off: float) -> void:
	var bank: float = MapVehicleConst.AIRSHIP_BANK
	var ramp: float = MapConst.km(MapVehicleConst.AIRSHIP_BANK_RAMP_PX)
	var start_bad: String = ""
	var end_bad: String = ""
	var level_bad: String = ""
	var level_legs: int = 0
	var long_k: int = -1
	for k: int in at.size() - 1:
		var q: int = k * 2 + 1
		var tail: int = at[k + 1] - 1
		if tail <= at[k]:
			level_legs += 1
			var mid: Dictionary = t.pose_at(i, off + _minute_at(seg, q, (cum[at[k]] + cum[at[k + 1]]) * 0.5))
			level_bad += "" if bool(mid["moving"]) and float(mid["bank"]) == 0.0 else " %d" % k
			continue
		var b0: float = absf(float(t.pose_at(i, off + seg[q * 4] + 0.5)["bank"]))
		start_bad += "" if b0 < bank * 0.01 else " %d:%.5f" % [k, b0]
		var b1: float = absf(float(t.pose_at(i, off + _minute_at(seg, q, cum[tail]))["bank"]))
		end_bad += "" if b1 < 1e-9 else " %d:%g" % [k, b1]
	var turns: PackedFloat32Array = t._arcs[i]
	for j: int in turns.size() / 3:
		if long_k < 0 or turns[j * 3 + 1] - turns[j * 3] > turns[long_k * 3 + 1] - turns[long_k * 3]:
			long_k = j
	TestFixtures.check(res, "an airship banks under 1% of the full bank a half minute after leaving a stop",
		long_k >= 0 and start_bad == "", start_bad)
	TestFixtures.check(res, "an airship bank is 0 at the tangent point that ends each leg's last turn",
		long_k >= 0 and end_bad == "", end_bad)
	var flat: MapVehicleTimetable = MapVehicleTimetable.from_data({"vehicles": [{"kind": "airship",
		"path": [0.0, 0.0, 100.0, 0.0], "cum_km": [0.0, MapConst.km(100.0)],
		"seg": [0.0, 10.0, 0.0, 0.0, 10.0, 110.0, 0.0, MapConst.km(100.0)], "cycle_min": 0, "offset_min": 0}]})
	var fp: Dictionary = flat.pose_at(0, 60.0)
	var rows: int = 0
	for r: int in t.count():
		if str(t.row(r).get("kind", "")) != "airship":
			continue
		var rs: PackedFloat32Array = t._segs[r]
		var ra: PackedFloat32Array = t._arcs[r]
		for q: int in rs.size() >> 2:
			var bent: bool = false
			for j: int in ra.size() / 3:
				bent = bent or (ra[j * 3 + 1] > rs[q * 4 + 2] and ra[j * 3] < rs[q * 4 + 3])
			if rs[q * 4 + 3] != rs[q * 4 + 2] and not bent:
				rows += 1
				break
	TestFixtures.check(res, "an airship flies level on a leg with no arc",
		bool(fp["moving"]) and float(fp["bank"]) == 0.0 and level_bad == "",
		"flat leg bank %f; %d baked level legs%s; %d airship rows with a level leg" % [float(fp["bank"]), level_legs,
		level_bad, rows])
	var arc_px: float = (turns[long_k * 3 + 1] - turns[long_k * 3]) / MapConst.KM_PER_PX if long_k >= 0 else 0.0
	var full: float = 0.0
	if long_k >= 0:
		var km_mid: float = (turns[long_k * 3] + turns[long_k * 3 + 1]) * 0.5
		full = absf(float(t.pose_at(i, off + _minute_on(seg, km_mid))["bank"]))
	TestFixtures.check(res, "an airship reaches the full bank mid way along its longest turn",
		arc_px > 4.0 * MapVehicleConst.AIRSHIP_BANK_RAMP_PX and absf(full - bank) < 1e-6,
		"turn %d arc %.1f px sweep %.1f deg bank %f" % [long_k, arc_px,
		rad_to_deg(arc_px / MapVehicleConst.AIRSHIP_TURN_RADIUS_PX), full])
	var limit: float = bank * 1.5 * MapVehicleConst.km_per_min("airship") / ramp
	var worst: float = 0.0
	var prev: float = float(t.pose_at(i, off)["bank"])
	for m: int in range(1, t.cycle_of(i) + 1):
		var b: float = float(t.pose_at(i, off + m)["bank"])
		worst = maxf(worst, absf(b - prev))
		prev = b
	TestFixtures.check(res, "the airship bank changes at most the ramp slope per minute over a whole cycle",
		worst > 0.0 and worst <= limit * 1.02 + 1e-7, "worst %.6f rad/min, ramp slope %.6f" % [worst, limit])

#Every departure that turns by at least the arc minimum toward the first corner of its leg (or the next stop) beyond the
#turn circle has bent path points within 3 radii of the stop.
static func _air_departures(res: Dictionary, pts: PackedVector2Array, at: PackedInt32Array) -> void:
	var rad: float = MapVehicleConst.AIRSHIP_TURN_RADIUS_PX
	var corners: Array = BakeVehicleRoutes.air_corners()
	var turns: int = 0
	var bad: String = ""
	for k: int in at.size() - 1:
		var p: Vector2 = pts[at[k]]
		var way: PackedVector2Array = corners[k] if k < corners.size() else PackedVector2Array()
		var q: Vector2 = way[0] if not way.is_empty() else pts[at[k + 1]]
		if absf(wrapf((q - p).angle() - _parked(pts, at[k]), -PI, PI)) < deg_to_rad(BakeVehicleRoutes.AIR_ARC_MIN_DEG) \
				or p.distance_to(q) <= 2.0 * rad:
			continue
		turns += 1
		var bent: bool = at[k + 1] - at[k] >= 2 and pts[at[k] + 1].distance_to(p) <= 3.0 * rad \
			and absf((pts[at[k] + 1] - p).cross(pts[at[k] + 2] - pts[at[k] + 1])) > 1e-3
		bad += "" if bent else " %d" % k
	TestFixtures.check(res, "each turning departure bends through baked arc points near the stop", turns > 0 and bad == "",
		"%d turning departures, flat at%s" % [turns, bad])

#Local minute at km on the flight seg quad that covers it; -1.0 when none does.
static func _minute_on(seg: PackedFloat32Array, km: float) -> float:
	for q: int in seg.size() >> 2:
		if seg[q * 4 + 3] > seg[q * 4 + 2] and km >= seg[q * 4 + 2] and km <= seg[q * 4 + 3]:
			return _minute_at(seg, q, km)
	return -1.0

#No path sample over a MapNoFly nation or nearer than its margin less the bake slack, every stop outside them, a 24 day
#cycle; prints the loop km, the cycle and the least clearance of every leg to every no-fly nation.
static func _air_avoid(res: Dictionary, t: MapVehicleTimetable, i: int, pts: PackedVector2Array,
		at: PackedInt32Array) -> void:
	var img: Image = MapData.block_nation()
	if img == null:
		TestFixtures.skip(res, "airship nation clearance", "no block_nation bake")
		return
	var nat: PackedByteArray = SettlementGrid.bytes_of(img)
	var least: float = MapNoFly.MARGIN_PX - BakeVehicleRoutes.AIR_CHECK_SLACK_PX
	var cells: Dictionary = {}
	var bad: String = ""
	var legs: Array[Dictionary] = []
	for k: int in at.size() - 1:
		var clr: Dictionary = BakeVehicleRoutes.air_clearance(pts, at[k], at[k + 1], nat, img.get_width(),
			MapNoFly.NATIONS, cells)
		legs.append(clr)
		for id: int in clr:
			bad += "" if float(clr[id][0]) >= least else " leg %d n%d %.1f" % [k, id, float(clr[id][0])]
	TestFixtures.check(res, "no airship sample lies over a no-fly nation or within its margin less the slack",
		legs.size() == AIR_CITIES.size() and bad == "", bad)
	var inside: String = ""
	for k: int in at.size() - 1:
		var id: int = MapData.nation_at_img(MapSpace.map_to_img(pts[at[k]]))
		inside += "" if not MapNoFly.NATIONS.has(id) else " %s:n%d" % [AIR_CITIES[k], id]
	TestFixtures.check(res, "every airship stop lies outside the no-fly nations", inside == "", inside)
	var cyc: int = t.cycle_of(i)
	TestFixtures.check(res, "the baked airship cycle_min is 24 days", cyc == 34560, "cycle_min %d" % cyc)
	print("AIRLOOP loop %.1f km, cycle %.2f days, cycle_min %d" % [float(Array(t.row(i).get("cum_km", [0.0])).back()),
		cyc / 1440.0, cyc])
	for k: int in legs.size():
		var parts: PackedStringArray = PackedStringArray()
		for id: int in MapNoFly.NATIONS:
			parts.append("%s %s" % [MapNations.short_name_of(id),
				"%.1f px" % float(legs[k][id][0]) if legs[k].has(id) else "> %.0f px" % BakeVehicleRoutes.AIR_SEARCH_PX])
		print("AIRLOOP leg %s>%s least clearance %s" % [AIR_CITIES[k], AIR_CITIES[(k + 1) % AIR_CITIES.size()],
			", ".join(parts)])

#Inside each baked turn the bank leans with the turn sign; while flying outside every turn it is 0. Prints the bank
#signs per leg that turns more than once.
static func _air_turn_signs(res: Dictionary, t: MapVehicleTimetable, i: int, seg: PackedFloat32Array,
		off: float) -> void:
	var turns: PackedFloat32Array = t._arcs[i]
	var bad: String = ""
	var signs: Dictionary = {}
	var legs: Array = t.row(i).get("arcs", []) as Array
	for j: int in turns.size() / 3:
		var m: float = _minute_on(seg, (turns[j * 3] + turns[j * 3 + 1]) * 0.5)
		var b: float = float(t.pose_at(i, off + m)["bank"]) if m >= 0.0 else 0.0
		bad += "" if b != 0.0 and signf(b) == signf(turns[j * 3 + 2]) else " %d:%f" % [j, b]
	var stray: int = 0
	for m: int in t.cycle_of(i):
		var p: Dictionary = t.pose_at(i, off + m)
		if float(p["bank"]) == 0.0:
			continue
		var km: float = float(p["km"])
		var held: bool = false
		for j: int in turns.size() / 3:
			held = held or (km >= turns[j * 3] and km <= turns[j * 3 + 1])
		stray += 0 if held else 1
	TestFixtures.check(res, "the airship banks with each turn's sign inside it and only inside a turn",
		turns.size() >= 3 and bad == "" and stray == 0, "%d turns%s, %d banked minutes outside" % [turns.size() / 3,
		bad, stray])
	for k: int in legs.size():
		if (legs[k] as Array).size() < 2:
			continue
		var line: String = ""
		for tr: Variant in legs[k] as Array:
			var km_mid: float = (float(tr[0]) + float(tr[1])) * 0.5
			var b: float = float(t.pose_at(i, off + _minute_on(seg, km_mid))["bank"])
			line += " +" if b > 0.0 else (" -" if b < 0.0 else " 0")
		signs[k] = line
		print("AIRLOOP leg %s>%s bank signs%s" % [AIR_CITIES[k], AIR_CITIES[(k + 1) % AIR_CITIES.size()], line])
	TestFixtures.check(res, "the Marida leg and the Voidela leg each carry two or more baked turns",
		signs.has(AIR_CITIES.find("Marida")) and signs.has(AIR_CITIES.find("Voidela")), str(signs.keys()))

#A leg with two baked turns of opposite sign banks one way in the first, the other in the second and flies level
#between them; a row without arcs keeps one departure turn per leg that bends and none on a straight leg.
static func _air_two_turns(res: Dictionary) -> void:
	var row: Dictionary = {"kind": "airship", "path": [0.0, 0.0, 300.0, 0.0], "cum_km": [0.0, MapConst.km(300.0)],
		"seg": [0.0, 10.0, 0.0, 0.0, 10.0, 310.0, 0.0, MapConst.km(300.0)], "cycle_min": 0, "offset_min": 0,
		"arcs": [[[MapConst.km(40.0), MapConst.km(100.0), 1.0], [MapConst.km(180.0), MapConst.km(240.0), -1.0]]]}
	var t: MapVehicleTimetable = MapVehicleTimetable.from_data({"vehicles": [row]})
	var seg: PackedFloat32Array = PackedFloat32Array(row["seg"])
	var b1: float = float(t.pose_at(0, _minute_on(seg, MapConst.km(70.0)))["bank"])
	var b0: float = float(t.pose_at(0, _minute_on(seg, MapConst.km(140.0)))["bank"])
	var b2: float = float(t.pose_at(0, _minute_on(seg, MapConst.km(210.0)))["bank"])
	TestFixtures.check(res, "two opposite turns on one leg bank right then left and fly level between",
		absf(b1 - MapVehicleConst.AIRSHIP_BANK) < 1e-6 and absf(b2 + MapVehicleConst.AIRSHIP_BANK) < 1e-6 and b0 == 0.0,
		"%f %f %f" % [b1, b0, b2])
	var stops: PackedVector2Array = PackedVector2Array([Vector2(0.0, 0.0), Vector2(400.0, 0.0), Vector2(200.0, 300.0)])
	var air: Dictionary = BakeVehicleRoutes.air_path(stops)
	var pts: PackedVector2Array = air["path"]
	var at: PackedInt32Array = air["stops"]
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	var flat: Array = [pts[0].x, pts[0].y]
	for k: int in range(1, pts.size()):
		cum.append(cum[k - 1] + MapConst.km(pts[k].distance_to(pts[k - 1])))
		flat.append_array([pts[k].x, pts[k].y])
	var bent: PackedFloat32Array = BakeVehicleRoutes.air_seg(cum, at, MapVehicleConst.km_per_min("airship"),
		MapVehicleConst.AIRSHIP_DWELL_MIN)
	var loop: MapVehicleTimetable = MapVehicleTimetable.from_data({"vehicles": [{"kind": "airship", "path": flat,
		"cum_km": Array(cum), "seg": Array(bent), "cycle_min": ceili(VehicleTimetable.end_minute(bent)), "offset_min": 0}]})
	var got: PackedFloat32Array = loop._arcs[0]
	var n: int = stops.size()
	var want: int = 0
	var bad: String = ""
	for k: int in at.size() - 1:
		if (air["turns"][k] as Array).is_empty():
			continue
		var q: int = k * 2 + 1
		var side: float = signf((stops[k] - stops[(k + n - 1) % n]).cross(stops[(k + 1) % n] - stops[k]))
		var j: int = want * 3
		want += 1
		if j + 2 >= got.size() or bent[q * 4 + 3] <= bent[q * 4 + 2]:
			bad += " leg %d missing" % k
			continue
		var b: float = float(loop.pose_at(0, _minute_on(bent, (got[j] + got[j + 1]) * 0.5))["bank"])
		if not is_equal_approx(got[j], bent[q * 4 + 2]) or got[j + 2] != side or b == 0.0 or signf(b) != side:
			bad += " leg %d [%f, %f, %f] bank %f" % [k, got[j], got[j + 1], got[j + 2], b]
	TestFixtures.check(res, "an airship row without arcs keeps one turn from the start of each bending flight",
		want == n and got.size() == want * 3 and bad == "", "%d of %d turns%s" % [got.size() / 3, want, bad])
	row.erase("arcs")
	var bare: MapVehicleTimetable = MapVehicleTimetable.from_data({"vehicles": [row]})
	TestFixtures.check(res, "an airship row without arcs keeps no turn on a straight leg",
		bare._arcs[0].is_empty() and float(bare.pose_at(0, 160.0)["bank"]) == 0.0, str(bare._arcs[0]))

static func _airship_layer(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.has_baked("vehicle_kits/hashes"):
		TestFixtures.skip(res, "airship layer cases", "needs the vehicle kit bake")
		return
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(B + "vehicle_kits/")
	var pose: Dictionary = {"id": 0, "kind": &"airship", "livery": "copper", "img": Vector2(400.0, 300.0),
		"heading": 0.3, "moving": true, "alt_y": 260.0, "bank": 0.05, "entry_id": -1}
	var first: Array = _air_push(layer, pose)
	TestFixtures.check(res, "layer push of an airship gives a vh_airship instance at alt_y",
		String(first[0]).begins_with(" vh_airship#") and String(first[0]).count(" ") == 1 and is_equal_approx(float(first[1][7]), 260.0), str(first[0]))
	pose["img"] = Vector2(400.0 + MapVehicleLayer.PROP_PX * 1.2, 300.0)
	var second: Array = _air_push(layer, pose)
	TestFixtures.check(res, "the airship prop frame follows the odometer", String(first[0]) == " vh_airship#0|copper"
		and String(second[0]) == " vh_airship#1|copper", "%s then %s" % [first[0], second[0]])
	pose["bank"] = 0.0
	var level: Array = _air_push(layer, pose)
	var rolled: Array = first[1]
	TestFixtures.check(res, "the airship rolls by its bank and flies upright at bank 0", absf(float(rolled[1])) > 0.01
		and float(rolled[5]) < 0.9999 and absf(float(level[1][1])) < 1e-5 and is_equal_approx(float(level[1][5]), 1.0),
		"rolled %s level %s" % [rolled.slice(0, 12), (level[1] as Array).slice(0, 12)])
	MapTestFixtures.drop(layer)

#Pushes one pose and returns [keys of the non-empty buffers, a copy of the first non-empty buffer].
static func _air_push(layer: MapVehicleLayer, pose: Dictionary) -> Array:
	var poses: Array[Dictionary] = [pose]
	layer.push(poses)
	var keys: String = ""
	var list: Array = []
	for model: StringName in layer._bufs:
		var b: Array = layer._bufs[model]
		if not b.is_empty():
			keys += " " + String(model)
			list = b.duplicate() if list.is_empty() else list
	if list.is_empty():
		list.resize(16)
		list.fill(NAN)
	return [keys, list]

#An ambient coach and an airship on one leg with a merc-held zone ahead: the coach yields, the airship never does.
static func _airship_sim(res: Dictionary, host: Node) -> void:
	var coach: Dictionary = MapTestFixtures.sim_table().row(0)
	var air: Dictionary = coach.duplicate(true)
	air["kind"] = "airship"
	var zones: MapVehicleZones = MapVehicleZones.new()
	zones.add(Vector2(50.0, 0.0), 3.0, MapVehicleZones.Kind.CROSSING)
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapVehicleTimetable.from_data({"period_min": 1000, "vehicles": [coach, air]}), zones, null)
	var held: PackedInt32Array = PackedInt32Array([0])
	var none: PackedInt32Array = PackedInt32Array()
	var coach_yields: int = 0
	var air_yields: int = 0
	for m: int in range(0, 80, 5):
		sim._acc = m
		sim._step_one(0, 5, held, none, held)
		sim._step_one(1, 5, held, none, held)
		coach_yields += sim._yield[0]
		air_yields += sim._yield[1] + sim._delay[1]
	TestFixtures.check(res, "the airship never yields at a held zone the coach yields at", coach_yields > 0 and air_yields == 0,
		"coach %d airship %d" % [coach_yields, air_yields])
	MapTestFixtures.drop(sim)
	_ease_interval(res, host)

#The ease runs over the measured refresh interval clamped to EASE_MIN_S..EASE_MAX_S, EASE_S before a second refresh.
static func _ease_interval(res: Dictionary, host: Node) -> void:
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	var got: Array[float] = [sim._tick_s]
	for ms: int in [1000, 1100, 6100, 6900]:
		sim._measure(ms)
		got.append(sim._tick_s)
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), null)
	got.append(sim._tick_s)
	var want: Array[float] = [1.0, 1.0, MapVehicleSim.EASE_MIN_S, MapVehicleSim.EASE_MAX_S, 0.8, 1.0]
	var same: bool = got.size() == want.size()
	for k: int in (want.size() if same else 0):
		same = same and is_equal_approx(got[k], want[k])
	TestFixtures.check(res, "the vehicle ease interval defaults to 1 s, then follows the refresh gap clamped to 0.25..2 s",
		same and sim._last_ms == -1, str(got))
	sim.refresh(10, true)
	sim._last_ms = Time.get_ticks_msec() - 1500
	sim._on_ticked(10, 11)
	var slow: float = sim._ease_s
	var eased: bool = sim.is_processing()
	sim._finish(sim._build(1.0))
	sim._last_ms = Time.get_ticks_msec()
	sim._on_ticked(11, 12)
	TestFixtures.check(res, "a tick eases over the measured gap since the last refresh", eased and sim.is_processing()
		and absf(slow - 1.5) < 0.1 and is_equal_approx(sim._ease_s, MapVehicleSim.EASE_MIN_S),
		"slow %.3f fast %.3f" % [slow, sim._ease_s])
	sim._finish(sim._build(1.0))
	var stamp: int = Time.get_ticks_msec() - 1500
	sim._last_ms = stamp
	sim._tick_s = 0.6
	sim.refresh(12, true)
	var snap_kept: bool = sim._last_ms == stamp and is_equal_approx(sim._tick_s, 0.6)
	sim._on_speed_changed(ClockRunner.Speed.PAUSE)
	var paused_reset: bool = sim._last_ms == -1 and is_equal_approx(sim._tick_s, MapVehicleSim.EASE_S)
	sim._last_ms = stamp
	sim._on_speed_changed(1)
	sim._on_ticked(12, 13)
	TestFixtures.check(res, "a snap refresh is not measured and a speed change restarts the tick measure at EASE_S",
		snap_kept and paused_reset and sim.is_processing() and is_equal_approx(sim._ease_s, MapVehicleSim.EASE_S)
		and sim._last_ms >= 0, "snap %s pause %s ease %.3f" % [snap_kept, paused_reset, sim._ease_s])
	MapTestFixtures.drop(sim)

static func _airship_hit(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var cam: MapCamera = view.camera()
	var merc: AirMerc = AirMerc.new()
	merc.at = MapPartyLinks.home_img()
	merc.active = true
	var sim: MapVehicleSim = MapTestFixtures.node(host, MapVehicleSim.new()) as MapVehicleSim
	sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), merc)
	cam.set_target(merc.at)
	cam.settle()
	var picker: MapVehiclePicker = MapTestFixtures.node(host, MapVehiclePicker.new()) as MapVehiclePicker
	picker.setup(view, cam, sim)
	sim.refresh(CampaignClock.now(), true)
	await host.get_tree().process_frame
	var air: Variant = picker.screen_point(merc.at, &"airship")
	var low: Variant = picker.screen_point(merc.at)
	TestFixtures.check(res, "a merc airship hits at its altitude point, not on the ground below", air is Vector2 and low is Vector2
		and picker.hit(air) == 9 and (air as Vector2).distance_to(low) > MapVehicleConst.HIT_PX_AIRSHIP and picker.hit(low) == -1,
		"%s %s" % [air, low])
	MapTestFixtures.drop(picker)
	MapTestFixtures.drop(sim)
	view.queue_free()
	await host.get_tree().process_frame
