class_name MapCampCases extends RefCounted
#Cases for MapVehicleTests: coach night camps, coach tow and no-stop spans; never writes under Baked/.
const S := MapVehicleConst.State
const AT: Vector2 = Vector2(500.0, 500.0)
const SIDE: float = MapVehicleLayer.CAMP_SIDE_PX
class CampMerc extends MapMercVehicles:
	var at: Vector2 = Vector2.ZERO
	var moving: bool = false
	func link_count() -> int: return 1
	func pose_at(_minute: int) -> Array[Dictionary]:
		var out: Array[Dictionary] = [MapCampCases._p(0, MapVehicleConst.State.OUT, moving, 9).merged({"img": at}, true)]
		return out
static func run_all(res: Dictionary, host: Node) -> void:
	_camp_state_and_pool(res)
	_tow_and_night_plan(res)
	if MapTestFixtures.require_baked(res, "vehicle_kits/hashes"):
		_camp_layer(res, host)
		_camps_clear_of_bridges(res, host)
		await _night_camp_rig(res, host)
#Entry 3, leaving at 08:00 on the day after the campaign starts.
static func _job() -> ActiveRun:
	var job: ActiveRun = ActiveRun.new()
	job.entry_id = 3
	job.depart_minute = TrynnCalendar.START_MINUTE - posmod(TrynnCalendar.START_MINUTE, 1440) + 1920
	return job
static func _p(id: int, state: int, moving: bool, entry: int = 3, kind: StringName = &"coach") -> Dictionary:
	return {"entry_id": entry, "kind": kind, "img": AT, "heading": 0.0, "moving": moving, "state": state, "shared": 0,
		"id": id, "livery": "merc"}
static func _camp_state_and_pool(res: Dictionary) -> void:
	var bad: String = ""
	for w: Array in [[_p(4, S.OUT, false), true], [_p(4, S.BACK, false), true], [_p(4, S.OUT, true), false],
			[_p(4, S.WAIT_DAWN, false), false], [_p(4, S.AT_TARGET, false), false], [_p(4, S.OUT, false, 3, &"train"), false],
			[_p(4, MapVehicleConst.Ambient.YIELDING, false, -1), false]]:
		bad += "" if MapVehicleLayer.is_camp(w[0]) == bool(w[1]) else " %s" % str(w[0])
	TestFixtures.check(res, "is_camp: halted OUT/BACK merc coaches only", bad == "", bad)
	var job: ActiveRun = _job()
	var mv: MapMercVehicles = MapVehicleCases.vehicles(job, MapVehicleCases.target(), "caravan")
	var at: Callable = func(t: int) -> Dictionary: return MapVehicleCases.pose(mv, job.depart_minute + t, 3)
	var m: int = 900 if MapVehicleLayer.is_camp(at.call(900)) else (2340 if MapVehicleLayer.is_camp(at.call(2340)) else -1)
	TestFixtures.check(res,
		"a real coach run camps at 23:00 on its first clear night, not at 06:00, same img at 05:59 and 06:00",
		m > 0 and not MapVehicleLayer.is_camp(at.call(m + 420))
		and at.call(m + 419).get("img", Vector2.INF) == at.call(m + 420).get("img"), "minute %d" % m)
	var base: Image = Image.create_empty(16, 16, false, Image.FORMAT_RG8)
	base.fill(Color8(20, 0, 0))
	base.set_pixel(5, 4, Color8(20, 255, 0))
	var raw: PackedByteArray = base.get_data()
	var pool: MapCampPool = MapCampPool.new()
	var on: bool = pool.setup(ImageTexture.create_from_image(base), base)
	TestFixtures.check(res, "pool setup on an RG8 fixture; off without a texture",
		on and not MapCampPool.new().setup(null, base), "")
	if not on: return
	var first: bool = pool.set_camps(PackedVector2Array([Vector2(9.0, 9.0)]))
	var img: Image = pool.image()
	TestFixtures.check(res, "camp splat: R 255 at its block, base 3 blocks away, ruin block kept",
		first and img.get_pixel(4, 4).r8 == 255
		and img.get_pixel(7, 4).r8 == 20 and img.get_pixel(5, 4).r8 == 20 and img.get_pixel(5, 4).g8 == 255, "")
	TestFixtures.check(res, "the same set again uploads nothing",
		not pool.set_camps(PackedVector2Array([Vector2(9.0, 9.0)])), "")
	TestFixtures.check(res, "an empty set restores the base",
		pool.set_camps(PackedVector2Array()) and pool.image().get_data() == raw, "")
static func _row(layer: MapVehicleLayer, model: StringName) -> Vector3:
	var a: Array = layer._bufs.get(model, [])
	return Vector3(float(a[3]), float(a[7]), float(a[11])) if a.size() >= 16 else Vector3.INF
static func _side(layer: MapVehicleLayer, p: Dictionary) -> float:
	layer.push([p])
	return _row(layer, &"vh_coach|merc").z - MapSpace.img_to_world(AT, 0.0).z
static func _shown(layer: MapVehicleLayer, node: String, model: StringName) -> int:
	var inst: MapInstanceLayer = layer.get_node_or_null(node) as MapInstanceLayer
	var n: Variant = inst._nodes.get(model) if inst != null else null
	return (n as MultiMeshInstance3D).multimesh.visible_instance_count if n is MultiMeshInstance3D else -1
static func _none(layer: MapVehicleLayer) -> bool:
	return layer.camps().is_empty() and layer.camps_all().is_empty() and not _row(layer, &"campfire|camp").is_finite()
static func _camp_layer(res: Dictionary, host: Node) -> void:
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	var a: float = _side(layer, _p(4, S.OUT, false))
	var b: float = _side(layer, _p(5, S.OUT, false))
	TestFixtures.check(res, "ids 4 and 5 camp CAMP_SIDE_PX off the road line on opposite sides", absf(absf(a) - SIDE) < 0.01
		and absf(absf(b) - SIDE) < 0.01 and a * b < 0.0, "%.3f %.3f" % [a, b])
	var z: float = _side(layer, _p(4, S.OUT, false).merged({"camp_k": 0.5}, true))
	TestFixtures.check(res, "camp_k 0.5: head half way out, no camp, kit or fire",
		absf(absf(z) - 0.5 * SIDE) < 0.01 and _none(layer)
		and not _row(layer, &"fire_brazier").is_finite(), "%.3f" % z)
	var water: float = MapSpace.height_to_y(MapConst.WATER_H)
	layer.ground = func(q: Vector2) -> float: return water if q.y > AT.y + 1.0 else water + 3.0
	TestFixtures.check(res, "water on the + side: camp on the - side", absf(_side(layer, _p(4, S.OUT, false)) + SIDE) < 0.01
		and layer.camps_all().size() == 1 and layer.camps_all()[0].y < AT.y, str(layer.camps_all()))
	layer.ground = func(q: Vector2) -> float: return water + 3.0 if absf(q.y - AT.y) < 1.0 else water
	TestFixtures.check(res, "water both sides: no camp, on the road",
		absf(_side(layer, _p(6, S.OUT, false))) < 0.01 and _none(layer), "")
	layer.ground = func(q: Vector2) -> float: return water + 3.0 + q.x * 0.01 + q.y * 0.02
	TestFixtures.check(res, "camp draws one campfire kit and one fire card off the road",
		absf(_side(layer, _p(4, S.OUT, false))) > 1.0
		and _shown(layer, "Instances", &"campfire|camp") == 1 and _shown(layer, "CampFires", &"fire_brazier") == 1, "")
	var off: Vector3 = _row(layer, &"fire_brazier") - _row(layer, &"campfire|camp") - layer._flame.get_center() * Vector3(1, 0, 1)
	TestFixtures.check(res, "fire card centres on the kit flame at the kit ground y; card y scale 1",
		layer._flame.has_volume()
		and off.length() < 0.01 and float(layer._bufs[&"fire_brazier"][5]) == 1.0, "%s" % off)
	layer.push([_p(4, S.OUT, true)])
	TestFixtures.check(res, "a moving pose drops kit and card; 17 meshes", _shown(layer, "Instances", &"campfire|camp") == 0
		and _shown(layer, "CampFires", &"fire_brazier") == 0 and layer._meshes.size() == 17, "")
	layer.push([_p(8, S.OUT, true)])
	layer.push([])
	layer.push([_p(8, S.OUT, true).merged({"img": AT + Vector2(0.0, 5.0)}, true)])
	var o: Vector3 = _row(layer, &"vh_coach|merc") - MapSpace.img_to_world(AT + Vector2(-MapCoachTow.COACH_BACK, 5.0), 0.0)
	TestFixtures.check(res, "an id left out of one push reseeds straight 5 px on", Vector2(o.x, o.z).length() < 0.01,
		str(o))
	MapTestFixtures.drop(layer)
static func _night_camp_rig(res: Dictionary, host: Node) -> void:
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var rigs: Array[Node] = view.find_children("VehicleRig", "", true, false)
	var rig: MapVehicleRig = rigs[0] as MapVehicleRig if rigs.size() == 1 else null
	TestFixtures.check(res, "the view holds one VehicleRig", rig != null, "")
	if rig != null:
		MapTestFixtures.hush_clocks(host, true)
		var merc: CampMerc = CampMerc.new()
		merc.at = MapPartyLinks.home_img()
		rig._layer.ground = Callable()
		view.camera().start_zoom = 1.5
		view.camera().set_target(merc.at)
		view.camera().settle()
		MapUniforms.set_night(1.0)
		rig._sim.setup(MapTestFixtures.sim_table(), MapVehicleZones.new(), merc)
		rig._sim.refresh(CampaignClock.now(), true)
		rig._on_poses()
		var lit: int = rig._sprites.window_points().size() if rig._sprites != null else 0
		TestFixtures.check(res, "night camp: smoke fires = sprite points + 1, camp token held",
			rig._layer.camps().size() == 1
			and rig._smoke._fires.size() == lit + 1 and rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN),
			"camps %d fires %d lit %d" % [rig._layer.camps().size(), rig._smoke._fires.size(), lit])
		MapUniforms.set_night(0.0)
		rig._fires()
		var day: bool = not rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN)
		MapUniforms.set_night(1.0)
		rig._fires()
		merc.moving = true
		rig._sim.refresh(CampaignClock.now(), true)
		rig._on_poses()
		TestFixtures.check(res, "day and a moving pose release the camp token",
			day and not rig._anim._tokens.has(MapVehicleRig.CAMP_TOKEN), "")
		MapTestFixtures.hush_clocks(host, false)
	view.queue_free()
	await host.get_tree().process_frame
#[team off, coach off, link error, max heading step deg] walking pts in 0.6 px steps; segment 1 is an unscored lead in.
static func _tow_run(pts: PackedVector2Array) -> PackedFloat32Array:
	var tow: MapCoachTow = MapCoachTow.new()
	var r: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var prev: Vector2 = Vector2.ZERO
	for j: int in range(1, pts.size()):
		for k: int in range(1, ceili(pts[j - 1].distance_to(pts[j]) / 0.6) + 1):
			var h: Vector2 = pts[j - 1].move_toward(pts[j], k * 0.6)
			var lay: Dictionary = tow.step(0, h, (pts[j] - pts[j - 1]).angle(), true)
			var tm: Vector2 = lay["team"]
			var hd: Vector2 = Vector2(float(lay["team_heading"]), float(lay["coach_heading"]))
			if j > 1:
				r[0] = maxf(r[0], _off(pts, tm))
				r[1] = maxf(r[1], _off(pts, lay["coach"]))
				r[2] = maxf(r[2], maxf(absf(h.distance_to(tm) - MapCoachTow.TEAM_BACK), absf(tm.distance_to(lay["coach"]) - MapCoachTow.LC)))
				r[3] = maxf(r[3], rad_to_deg(maxf(absf(angle_difference(prev.x, hd.x)), absf(angle_difference(prev.y, hd.y)))))
			prev = hd
	return r
static func _off(pts: PackedVector2Array, q: Vector2) -> float:
	var best: float = INF
	for j: int in range(1, pts.size()):
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, pts[j - 1], pts[j])))
	return best
static func _tow_and_night_plan(res: Dictionary) -> void:
	var lead: PackedVector2Array = PackedVector2Array([Vector2(-40.0, 0.0), Vector2.ZERO])
	var arc: PackedVector2Array = lead.duplicate()
	var stair: PackedVector2Array = lead.duplicate()
	for k: int in range(1, 97):
		arc.append(Vector2(0.0, 30.0) + Vector2.from_angle(PI * (k / 96.0 - 0.5)) * 30.0)
		if k < 25: stair.append(Vector2(4.0 * ceili(k / 2.0), 4.0 * floori(k / 2.0)))
	var r: Array = [_tow_run(lead + PackedVector2Array([Vector2(100, 0), Vector2(100, 100)])), _tow_run(arc), _tow_run(stair)]
	TestFixtures.check(res,
		"L turn (coach 1.5, team 2.0 px off, step 10.5 deg), R 30 arc (coach 1.5 px), 4 px stair (step 10.5 deg)",
		r[0][1] <= 1.5 and r[0][0] <= 2.0 and r[0][2] <= 0.01 and r[0][3] <= 10.5 and r[1][1] <= 1.5 and r[1][2] <= 0.01
		and r[2][3] <= 10.5, str(r))
	var tow: MapCoachTow = MapCoachTow.new()
	tow.step(0, Vector2.ZERO, 0.0, true)
	var jump: Dictionary = tow.step(0, Vector2(0.0, 50.0), 0.0, true)
	var rev: Dictionary = tow.step(0, Vector2(0.0, 50.0), PI, false)
	TestFixtures.check(res, "a 50 px head jump reseeds straight; a stopped heading turn of PI reseeds on it",
		jump == tow.reseed(0, Vector2(0.0, 50.0), 0.0) and rev == tow.reseed(0, Vector2(0.0, 50.0), PI), str([jump, rev]))
	var d0: int = 1440 * 10 + 360
	var q: PackedVector4Array = MapMercVehicles._night_plan(1200.0, PackedVector2Array([Vector2(380, 470)]), d0, 4320)
	var bad: String = ""
	for k: int in q.size():
		if q[k].w < q[k].z or (k > 0 and (q[k].x != q[k - 1].y or q[k].z != q[k - 1].w)): bad += " seam %d" % k
		if q[k].z == q[k].w and q[k].z < 1200.0 and posmod(int(q[k].y), 1440) != 360: bad += " halt %d" % k
	TestFixtures.check(res,
		"first halt at w 470 past the span; quads contiguous, w monotone, halts end 06:00, last ends at total",
		bad == "" and q.size() > 1 and q[1] == Vector4(q[0].y, d0 + 1440, 470.0, 470.0) and q[-1].y == d0 + 4320
		and q[-1].w == 1200.0, "%s%s" % [q, bad])
	var q2: PackedVector4Array = MapMercVehicles._night_plan(1200.0, PackedVector2Array([Vector2(380, 900)]), d0, 4320)
	var q3: PackedVector4Array = MapMercVehicles._night_plan(1200.0, PackedVector2Array([Vector2(380, 1200)]), d0, 4320)
	var q4: PackedVector4Array = MapMercVehicles._night_plan(1200.0, PackedVector2Array(), d0 + 1020, 4320)
	TestFixtures.check(res,
		"span end after 06:00: no halt that night; span to total: drive on, stand; a 23:00 start halts first",
		q2.size() > 1 and q2[0].w == 900.0 and q2[0].y > d0 + 1440 and q2[1].z != q2[1].w and q3.size() == 2
		and q3[1].z == 1200.0 and q3[1].w == 1200.0 and q3[1].y == d0 + 4320 and not q4.is_empty()
		and q4[0] == Vector4(d0 + 1020, d0 + 1440, 0.0, 0.0), "%s %s %s" % [q2, q3, q4])
	var h: PackedVector4Array = PackedVector4Array([Vector4(0, 100, 0, 50), Vector4(100, 460, 50, 50), Vector4(460, 600, 50, 100)])
	var ks: Vector4 = Vector4(MapMercVehicles._plan_at(h, 100.0, 100).z, MapMercVehicles._plan_at(h, 100.0, 105).z,
		MapMercVehicles._plan_at(h, 100.0, 115).z, MapMercVehicles._plan_at(h, 100.0, 455).z)
	TestFixtures.check(res, "camp_k 0, 1/3, 1, 1/3 at halt + 0, 5, 15 and wake - 5 min",
		ks.is_equal_approx(Vector4(0, 1.0 / 3, 1, 1.0 / 3))
		and MapMercVehicles._plan_at(h, 100.0, 50) == Vector3(0.25, 1.0, 0.0), str(ks))
#"" when each of qs (image px) is outside every BRIDGE or CROSSING disc and not beside a bridge segment of leg.
static func _clear(qs: PackedVector2Array, leg: Dictionary, zs: MapVehicleZones) -> String:
	var pts: PackedVector2Array = leg["pts"]
	var fl: PackedByteArray = leg["flags"]
	var bad: String = ""
	for q: Vector2 in qs:
		for i: int in (zs.count() if zs != null else 0):
			if (zs.mask_of(i) & 6) != 0 and q.distance_to(MapSpace.map_to_img(zs.center(i))) < zs.radius_of(i): bad += " zone %d" % i
		for j: int in range(1, mini(pts.size(), fl.size() + 1)):
			var cp: Vector2 = Geometry2D.get_closest_point_to_segment(q, pts[j - 1], pts[j])
			if fl[j - 1] != 0 and cp != pts[j - 1] and cp != pts[j] and q.distance_to(cp) <= SIDE + 0.5: bad += " bridge %d" % j
	return bad
static func _camps_clear_of_bridges(res: Dictionary, host: Node) -> void:
	var d: Variant = MapTestFixtures.json(MapData.BAKED_DIR + "settlements.json")
	var job: ActiveRun = _job()
	job.return_mode = "caravan"
	job.hours = 100.0
	var mv: MapMercVehicles = null
	var trip: Dictionary = {}
	for r: Dictionary in (((d as Dictionary).get("settlements", []) if d is Dictionary else []) as Array).slice(0, 120):
		mv = MapVehicleCases.vehicles(job, Vector2(float(r["x"]), float(r["z"])), "caravan")
		trip = mv._trips.get(3, {})
		if (str(trip.get("kind_out", "")) + str(trip.get("kind_back", "")) == "coachcoach" and Vector2(float(r["x"]),
				float(r["z"])).distance_to(MapPartyLinks.home_img()) > 150.0 and not Array(trip["out"]["no_stop"]).is_empty()):
			break
		trip = {}
	TestFixtures.check(res, "a caravan trip with an OUT no-stop span", not trip.is_empty(), "")
	if trip.is_empty(): return
	var layer: MapVehicleLayer = MapTestFixtures.node(host, MapVehicleLayer.new()) as MapVehicleLayer
	layer.setup(MapData.BAKED_DIR + "vehicle_kits/")
	var bad: String = ""
	var heads: Dictionary = {}
	for m: int in range(job.depart_minute, job.depart_minute + 6000, MapVehicleConst.STEP_CHECK_MIN):
		var p: Dictionary = MapVehicleCases.pose(mv, m, 3)
		if p.is_empty() or (posmod(m, 1440) < MapVehicleConst.NIGHT_HALT_FROM and posmod(m, 1440) >= MapVehicleConst.NIGHT_HALT_TO):
			continue
		layer.push([p])
		var leg: Dictionary = trip["out" if int(p["state"]) == S.OUT else "back"]
		var st: Dictionary = layer._tow._state.get(int(p["id"]), {})
		if MapVehicleLayer.is_camp(p) and float(p.get("camp_k", 0.0)) >= 1.0 and st.has("h") and not heads.has(st["h"]):
			heads[st["h"]] = true
			bad += _clear(PackedVector2Array([st["h"], st["t"], st["c"]]), leg, MapMercVehicles.zones())
		elif bool(p["moving"]) and int(p["state"]) in [S.OUT, S.BACK]:
			var wt: float = (leg["w"] as PackedFloat32Array)[-1]
			var pw: float = MapMercVehicles._plan_at(trip["plans"][0 if int(p["state"]) == S.OUT else 1][1], wt, m).x * wt
			var ins: bool = Array(leg["no_stop"]).any(func(v: Vector2) -> bool: return pw >= v.x - 0.01 and pw <= v.y + 0.01)
			bad += "" if ins else " move %d w %.1f" % [m, pw]
	TestFixtures.check(res, "night camps clear of bridges and crossings; night moves inside no-stop spans",
		not heads.is_empty() and bad == "",
		"camps %d spans %s%s" % [heads.size(), (trip["out"] as Dictionary)["no_stop"], bad.left(300)])
	job.hours = maxf(job.hours, float(int(trip["out_min"]) + int(trip["back_min"]) + 60) / 60.0)
	var tp: Dictionary = MapVehicleCases.pose(mv, job.depart_minute + int(trip["out_min"]), 3)
	var at: Vector3 = MapMercVehicles._along(trip["out"], 1.0, true)
	TestFixtures.check(res, "first AT_TARGET minute: out end on the chord heading, halted, camp_k 0",
		int(tp.get("state", -1)) == S.AT_TARGET
		and tp["img"] == Vector2(at.x, at.y) and float(tp["heading"]) == at.z and not bool(tp["moving"])
		and float(tp["camp_k"]) == 0.0, str(tp))
	MapTestFixtures.drop(layer)
