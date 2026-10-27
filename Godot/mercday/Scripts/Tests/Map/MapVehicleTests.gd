class_name MapVehicleTests extends RefCounted
#Vehicle sim pause, merc vehicle states, layer, smoke, wind, picker, rig and kit cases; file cases are in MapVehicleCases.
#Run: godot --headless --path . -- --map-vehicle-tests

const B: String = MapData.BAKED_DIR
const S := MapVehicleConst.State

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

static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var clock_was: int = CampaignClock.minutes
	var spy: GateSpy = MapTestFixtures.node(host, GateSpy.new()) as GateSpy
	MapUniforms.set_gate(spy)
	await _pause_stops(res, host, spy)
	_caravan_dispatch(res)
	_layer_smoke_wind(res, host, spy)
	_vehicle_kits(res)
	CampaignClock.minutes = TrynnCalendar.START_MINUTE
	await _vehicle_hit(res, host)
	await _single_rig_pause(res, host)
	await MapVehicleCases.run_all(res, host)
	MapWildCases.run_all(res)
	await MapCampCases.run_all(res, host)
	MapVehicleLiftCases.run_all(res, host)
	MapTrainCases.run_all(res, host)
	MapVehicleDeckCases.run_all(res, host)
	MapVehicleJoinCases.run_all(res, host)
	MapTrainHaltCases.run_all(res, host)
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
	job.hours = 100.0
	var mv: MapMercVehicles = MapVehicleCases.vehicles(job, t, "caravan")
	var out_end: int = d + MapVehicleCases.TRAVEL_MIN
	var back_end: int = d + 6000
	var ret: int = maxi(back_end - int(RouteMeasure.measure(t, home, "caravan")["minutes"]), out_end)
	var want: Array = [[d - 1, S.AT_HALL], [d, S.OUT], [out_end - 1, S.OUT], [out_end, S.AT_TARGET if ret > out_end else S.BACK],
		[ret - 1, S.AT_TARGET if ret > out_end else S.OUT], [ret, S.BACK], [back_end - 1, S.BACK], [back_end, -1]]
	var bad: String = ""
	for w: Array in want:
		var got: int = int(MapVehicleCases.pose(mv, int(w[0]), 3).get("state", -1))
		bad += "" if got == int(w[1]) or (ret == out_end and int(w[0]) == ret - 1) else " m%d=%d(want %d)" % [w[0], got, w[1]]
	TestFixtures.check(res, "states at each boundary minute", bad == "", bad)
	TestFixtures.check(res, "hall and target positions", MapVehicleCases.pose(mv, d - 1, 3)["img"].distance_to(home) < 0.01
		and MapVehicleCases.pose(mv, out_end, 3)["img"].distance_to(t) < 0.01, "")
	var night: ActiveRun = job.duplicate() as ActiveRun
	night.dispatched_minute = d - 480
	var nv: MapMercVehicles = MapVehicleCases.vehicles(night, t, "caravan")
	var ns: int = int(MapVehicleCases.pose(nv, d - 1, 3).get("state", -1))
	TestFixtures.check(res, "night dispatch waits for dawn, then goes out", ns == S.WAIT_DAWN
		and int(MapVehicleCases.pose(nv, d, 3)["state"]) == S.OUT, str(ns))
	var foot: ActiveRun = job.duplicate() as ActiveRun
	foot.travel_mode = "foot"
	var fv: MapMercVehicles = MapVehicleCases.vehicles(foot, t, "foot")
	var undrawn: MapMercVehicles = MapVehicleCases.vehicles(job, t, "caravan", false)
	TestFixtures.check(res, "foot and undrawn links draw nothing", fv.link_count() == 1 and fv.pose_at(d + 10).is_empty()
		and undrawn.pose_at(d + 10).is_empty(), "")
	TestFixtures.check(res, "kind_of maps horse, train and airship", MapPartyLinks.kind_of("horse") == &"coach"
		and MapPartyLinks.kind_of("train") == &"train" and MapPartyLinks.kind_of("airship") == &"", "")
	var day: Dictionary = MapVehicleCases.pose(mv, d + 830, 3)
	var halted: Dictionary = MapVehicleCases.pose(mv, d + 900, 3)
	var later: Dictionary = MapVehicleCases.pose(mv, d + 1140, 3)
	TestFixtures.check(res, "coach moves by day, halts 22:00 to 06:00", StringName(day.get("kind", &"")) == &"coach"
		and bool(day.get("moving", false)) and not bool(halted.get("moving", true))
		and _img(halted).distance_to(_img(later)) < 0.001 and bool(MapVehicleCases.pose(mv, d + 1400, 3).get("moving", false))
		and _img(MapVehicleCases.pose(mv, d + 1400, 3)).distance_to(_img(later)) > 0.01, "")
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
		TestFixtures.check(res, "layer builds 17 meshes and the shader loads", ok and layer._meshes.size() == 17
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
	var w0: int = wind.writes()
	var d0: int = spy.dirty
	var bad: String = ""
	var wrote: int = 0
	for i: int in 300:
		var last: float = wind._last
		var did: bool = wind.advance(0.05)
		wrote += int(did)
		bad += "" if did == (last < 0.0 or absf(wind.wind() - last) >= MapWind.WRITE_MIN) else " %d" % i
	TestFixtures.check(res, "wind writes only when it moved 1/64", bad == "" and wrote > 0 and wrote < 300,
		"%d of 300%s" % [wrote, bad])
	TestFixtures.check(res, "writes() and the gate follow the writes", wind.writes() - w0 == wrote and spy.dirty > d0, "")
	for n: Node in [smoke, wind, layer]:
		MapTestFixtures.drop(n)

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
		var running: bool = false
		for n: Node in view.get_children():
			running = running or (n is MapAnimClock and (n as MapAnimClock).is_running())
		TestFixtures.check(res, "at PAUSE the sim is idle", sim != null and not sim.is_processing(), "")
		TestFixtures.check(res, "at PAUSE the anim clock is not running", not running, "")
	view.queue_free()
	await host.get_tree().process_frame

static func _vehicle_kits(res: Dictionary) -> void:
	var ids: PackedStringArray = PixelKitVehicles.ids()
	TestFixtures.check(res, "ids() has 17 entries, no airship", ids.size() == 17
		and not "".join(ids).contains("airship"), "%d ids" % ids.size())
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
	TestFixtures.check(res, "part count, kinds and box dims match", off == "" and fix.size() == 17, off)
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
	TestFixtures.check(res, "vehicle_kits: 17 hashed meshes load", keys.size() == 17 and bad == "", bad)
