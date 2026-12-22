class_name MapCameraTests extends RefCounted
#Camera zoom steps, clamps, height damp, fly_to, gate token, input routing, MapSpace round trips and gate update modes.
#Also the held key pan ramp, key echo, diagonal keys, the drag release fling, the edge tilt and the PLAY_RECT clamp.
#Run: godot --headless --path . -- --map-camera-tests

const DT: float = 0.05
#Half of a 2000 px fly across the PLAY_RECT centre: 1.3 s, so 13 steps of DT reach half way.
const FLY_SPAN: Vector2 = Vector2(1000.0, 0.0)
#Seconds into a corner glide at which the zoom goal changes.
const LAND_ZOOM_AFTER_S: float = 0.5
#Most steps of DT a settle-by-stepping loop runs.
const SETTLE_STEPS: int = 400
#Longest wait in s for the chunk streams and fade-ins of a new view before an idle watch.
const SETTLE_S: float = 6.0
#Frame step and length of the wheel aim cases; AIM_S is well past the time the aim and the zoom ease need to land.
const AIM_DT: float = 1.0 / 60.0
const AIM_S: float = 4.0
#Offset of the wheel aim point from the PLAY_RECT centre: 300 px.
const AIM_OFFSET: Vector2 = Vector2(180.0, 240.0)
#Wheel point as a fraction of the render size, right of and below the view centre.
const WHEEL_AT: Vector2 = Vector2(0.75, 0.6)
#Wheel glide: seconds between quick notches, first frame speed and settle speed as shares of the peak, settle and land
#deadlines.
const GLIDE_GAP_S: float = 0.15
const GLIDE_EASE_IN: float = 0.4
const GLIDE_SETTLE: float = 0.05
const GLIDE_SETTLE_S: float = 0.8
const GLIDE_LAND_S: float = 1.0
#Edge tilt walk: steps from the PLAY_RECT centre to its south-west corner and the largest tilt change a step may make.
const TILT_WALK_STEPS: int = 200
const TILT_WALK_MAX_DEG: float = 0.5
#Tilt ease: a drag crosses half the PLAY_RECT height in TILT_DRIVE_S at AIM_DT; the pose pitch may change TILT_FRAME_MAX_DEG
#a frame, and the eased tilt reaches TILT_REACH_DEG of the edge tilt within TILT_REACH_S of the stop. TILT_TAIL_S caps the
#wait for the settle.
const TILT_DRIVE_S: float = 0.25
const TILT_FRAME_MAX_DEG: float = 1.25
const TILT_REACH_DEG: float = 0.1
const TILT_REACH_S: float = 0.4
const TILT_TAIL_S: float = 4.0
#Tilt tracking: a drag crosses half the PLAY_RECT height north in TILT_TRACK_S; the pose pitch stays within
#TILT_TRACK_LAG_DEG of the pitch of the resting edge tilt at every frame.
const TILT_TRACK_S: float = 2.0
const TILT_TRACK_LAG_DEG: float = 1.0
#Drag hold: the stroke runs from HOLD_FROM toward HOLD_TO over HOLD_FRAMES of AIM_DT, then the cursor rests HOLD_REST_FRAMES
#while the height damp settles; the grabbed point may slip HOLD_SLIP_PX on its plane and its screen point may sit
#HOLD_SCREEN_PX from the cursor at most. HOLD_SPOT is the wheel case press point.
const HOLD_FROM: Vector2 = Vector2(1481.0, 1569.0)
const HOLD_TO: Vector2 = Vector2(1591.0, 1161.0)
const HOLD_FRAMES: int = 60
const HOLD_REST_FRAMES: int = 120
const HOLD_SLIP_PX: float = 1.0
const HOLD_SCREEN_PX: float = 1.0
const HOLD_SPOT: Vector2 = Vector2(0.7, 0.6)
#The press grab lands within HOLD_GRAB_PX of HOLD_FROM and the stroke carries the target HOLD_TRAVEL_PX north at least.
const HOLD_GRAB_PX: float = 20.0
const HOLD_TRAVEL_PX: float = 200.0
#World units the baked field must fall along the stroke, and the fall of the steep test field and the least it must give.
const HOLD_DROP_BAKED: float = 10.0
const HOLD_DROP_STEEP: float = 80.0
const HOLD_DROP_STEEP_MIN: float = 50.0
#View mounts: container sizes as multiples of the render size, each scaled by the inverse to cover the same band rect,
#the way MapView mounts a viewport rendered above the band size. The mount pan moves the cursor MOUNT_PAN_PX band px and
#its target travel may differ from the scale 1 mount by MOUNT_PAN_TOL image px.
const MOUNT_SCALES: Array[float] = [1.0, 2.0, 1.5]
const MOUNT_PAN_PX: float = 120.0
const MOUNT_PAN_TOL: float = 0.01
#Click glide: band fractions tried for a click on nation ground, the id of the mask the mask click case registers, and
#the least image px the nation click lands from the start target.
const CLICK_SPOTS: Array[Vector2] = [Vector2(0.3, 0.7), Vector2(0.7, 0.3), Vector2(0.4, 0.6), Vector2(0.6, 0.4),
	Vector2(0.5, 0.5)]
const CLICK_MASK_ID: int = 7
const CLICK_GLIDE_MIN_PX: float = 10.0


class GateSpy extends MapRenderGate:
	var held: Dictionary = {}
	var dirty: int = 0

	func _ready() -> void:
		set_process(false)

	func acquire(who: StringName) -> void:
		held[who] = true

	func release(who: StringName) -> void:
		held.erase(who)

	func mark_dirty() -> void:
		dirty += 1


#Picker with the scene lookups skipped; the test sets its camera and leaves levels empty (water height everywhere).
class PickerStub extends MapPicker:
	func _ready() -> void:
		pass


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_space(res)
	var vp: SubViewport = _rig(host)
	var cam: MapCamera = vp.get_node("Camera") as MapCamera
	var spy: GateSpy = vp.get_node("Gate") as GateSpy
	_case_zoom(res, cam)
	_case_clamp(res, cam)
	_case_zoom_keeps_target(res, cam)
	_case_zoom_aim(res, cam, spy)
	_case_aim_glide(res, cam)
	_case_fly_corner(res, cam)
	_case_edge_tilt(res)
	_case_tilt_pose(res, cam)
	_case_tilt_ease(res, cam)
	_case_damp(res, cam, spy)
	_case_fly(res, cam)
	_case_input(res, cam, vp.get_node("Input") as MapCameraInput, spy)
	_case_wheel_aim(res, cam, vp.get_node("Input") as MapCameraInput, vp)
	_case_wheel_warp(res, cam, vp.get_node("Input") as MapCameraInput, vp)
	_case_pan(res, cam, vp.get_node("Input") as MapCameraInput, spy)
	_case_mounts(res, cam, vp.get_node("Input") as MapCameraInput, vp)
	_case_view_margin(res, cam)
	_case_sky_dip(res, cam)
	_case_frame_points(res, cam)
	_case_pan_speed(res, cam)
	vp.queue_free()
	await _case_update_mode(res, host)
	return TestFixtures.summarize(res, "MAP CAMERA")


#The frame points the ambience and weather read lie on the ground inside the view rect.
#The pan speed reads 0 at rest, eases toward a move of half a view width in half a second (1 width a second) over
#PAN_EASE_SEC, and settles back toward 0 once the camera stops.
static func _case_pan_speed(res: Dictionary, cam: MapCamera) -> void:
	cam.settle()
	var t: Vector2 = cam.target()
	cam.sample_pan(0.5)
	var still: float = cam.sample_pan(0.5)
	cam.set_target(t + Vector2(cam.view_rect_img().size.x * 0.5, 0.0))
	var moved: float = cam.sample_pan(0.5)
	var vel: Vector2 = cam.pan_velocity()
	var want: float = lerpf(still, 1.0, 1.0 - exp(-0.5 / MapCamera.PAN_EASE_SEC))
	var after: float = moved
	for k: int in 8:
		after = cam.sample_pan(0.5)
	TestFixtures.check(res, "pan speed eases up on a move and back toward 0 at rest",
		still < 0.01 and absf(moved - want) < 0.05 and after < 0.01 and after < moved,
		"still %s moved %s want %s after %s" % [still, moved, want, after])
	TestFixtures.check(res, "pan velocity points along the move and eases back toward 0 at rest",
		vel.x > 0.0 and absf(vel.y) < 0.01 * vel.x and cam.pan_velocity().length() < 0.05 * vel.length(),
		"moved %s after %s" % [vel, cam.pan_velocity()])
	cam.set_target(t)
	cam.settle()


static func _case_frame_points(res: Dictionary, cam: MapCamera) -> void:
	cam.start_zoom = MapConst.ZOOM_DEFAULT
	cam.settle()
	var pts: PackedVector2Array = cam.frame_points_img()
	var r: Rect2 = cam.view_rect_img().grow(1.0)
	var out: int = 0
	for p: Vector2 in pts:
		if not r.has_point(p):
			out += 1
	TestFixtures.check(res, "the camera frame points are set and lie inside the view rect",
		not pts.is_empty() and out == 0, "points %d outside %d" % [pts.size(), out])


#The sky dip global carries the eye offset from the bend centre and its height over the sea; flat, every heading dips 0;
#bent, the ray at the dip in each heading grazes the bent sea, and the sky shader reads both globals.
static func _case_sky_dip(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var was_k: float = MapCurve.k
	var bad: Array[String] = []
	MapCurve.k = 0.0
	cam.curve_changed()
	var flat: Variant = MapUniforms.last(&"map_sky_dip")
	if not (flat is Vector4):
		bad.append("flat uniform %s" % [flat])
	else:
		for i: int in 8:
			var d0: float = MapCamera.sky_dip(flat, Vector2.from_angle(TAU * float(i) / 8.0), 0.0)
			if d0 != 0.0:
				bad.append("flat heading %d dip %f" % [i, d0])
	MapCurve.k = was_k if was_k > 0.0 else MapConst.CURVE_K
	cam.curve_changed()
	var spread: float = 0.0
	for z: float in [MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MIN]:
		cam.start_zoom = z
		cam.settle()
		var sky: Vector4 = MapUniforms.last(&"map_sky_dip")
		var eye: Vector3 = cam.transform.origin
		var a: Vector2 = Vector2(eye.x, eye.z) - MapCurve.center
		if not Vector3(sky.x, sky.y, sky.z).is_equal_approx(Vector3(a.x, a.y, eye.y - MapConst.CURVE_REF_Y)):
			bad.append("zoom %.2f uniform %s" % [z, sky])
		var lo: float = INF
		var hi: float = -INF
		for i: int in 8:
			var u: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0 + 0.2)
			var dip: float = MapCamera.sky_dip(sky, u, MapCurve.k)
			lo = minf(lo, dip)
			hi = maxf(hi, dip)
			var t: float = (dip - 2.0 * MapCurve.k * a.dot(u)) / (2.0 * MapCurve.k)
			var gaps: Array[float] = []
			for dt: float in [0.0, -200.0, 200.0]:
				var p: Vector2 = Vector2(eye.x, eye.z) + u * (t + dt)
				var sea: Vector3 = MapCurve.bend(Vector3(p.x, MapConst.CURVE_REF_Y, p.y))
				gaps.append(eye.y - dip * (t + dt) - sea.y)
			if t <= 0.0 or absf(gaps[0]) > 1e-2 or gaps[1] <= 0.0 or gaps[2] <= 0.0:
				bad.append("zoom %.2f heading %d dip %f t %f gaps %s" % [z, i, dip, t, gaps])
		spread = maxf(spread, hi - lo)
	MapCurve.k = was_k
	cam.start_zoom = was_zoom
	cam.settle()
	cam.curve_changed()
	var text: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_sky.gdshader")
	TestFixtures.check(res, "sky dip: 0 in every heading when flat, grazes the bent sea in every heading, read by the sky",
		bad.is_empty() and text.contains("map_sky_dip") and text.contains("map_curve_k"),
		"spread %f %s" % [spread, "; ".join(bad)])


#Label fade distances follow the view distance: fade_end is the view rect corner farthest from the target plus the margin,
#capped at the horizon distance ahead of the target.
static func _case_view_margin(res: Dictionary, cam: MapCamera) -> void:
	var lr: float = MapCamera.load_radius(Rect2(0.0, 0.0, 100.0, 50.0), Vector2(10.0, 10.0), 5.0)
	TestFixtures.check(res, "load_radius is the farthest rect corner from the target plus the margin",
		is_equal_approx(lr, Vector2(90.0, 40.0).length() + 5.0), "%f" % lr)
	var was_zoom: float = cam.zoom_target()
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_DEFAULT]:
		cam.start_zoom = z
		cam.settle()
		var hz: float = MapCamera.horizon_radius(z, MapCamera.edge_tilt(cam.target(), z).x)
		var ends: Array[float] = []
		var bad: Array[String] = []
		for i: int in MapConst.VIEW_DIST_PX.size():
			cam.set_view_margin(MapConst.VIEW_DIST_PX[i])
			var want: float = minf(MapCamera.load_radius(cam.view_rect_img(), cam.target(), MapConst.VIEW_DIST_PX[i]), hz)
			var u: Variant = MapUniforms.last(&"map_curve")
			if not is_equal_approx(MapCurve.fade_end, want) \
					or not is_equal_approx(MapCurve.fade_start, MapConst.HORIZON_FADE_START * want) \
					or not (u is Vector4 and is_equal_approx((u as Vector4).w, want)):
				bad.append("level %d end %f want %f start %f" % [i, MapCurve.fade_end, want, MapCurve.fade_start])
			if not ends.is_empty() and MapCurve.fade_end < ends[ends.size() - 1]:
				bad.append("level %d end %f below %f" % [i, MapCurve.fade_end, ends[ends.size() - 1]])
			ends.append(MapCurve.fade_end)
		TestFixtures.check(res, "zoom %.2f: fade_end is the load radius capped at the horizon %.1f, start 0.55 of it" % [z, hz],
			bad.is_empty() and ends[ends.size() - 1] <= hz + 0.01, "; ".join(bad) if not bad.is_empty() else str(ends))
		if z == MapConst.ZOOM_MIN:
			TestFixtures.check(res, "zoomed out every view distance reaches the horizon cap, so no label shows past it",
				is_equal_approx(ends[0], hz) and is_equal_approx(ends[ends.size() - 1], hz), "%s horizon %f" % [ends, hz])
		else:
			TestFixtures.check(res, "at the default zoom low stays inside the horizon and maximum stops at it",
				ends[0] < hz and is_equal_approx(ends[ends.size() - 1], hz), "%s horizon %f" % [ends, hz])
	cam.set_view_margin(MapConst.VIEW_DIST_PX[MapConst.VIEW_DIST_DEFAULT])
	cam.start_zoom = was_zoom
	cam.settle()


static func _rig(host: Node) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.size = MapConst.RENDER_SIZE
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var spy: GateSpy = GateSpy.new()
	spy.name = "Gate"
	vp.add_child(spy)
	var cam: MapCamera = MapCamera.new()
	cam.name = "Camera"
	cam.set_gate(spy)
	vp.add_child(cam)
	var input: MapCameraInput = MapCameraInput.new()
	input.name = "Input"
	input.camera_path = NodePath("../Camera")
	vp.add_child(input)
	host.add_child(vp)
	cam.set_process(false)
	cam.field = _flat_field(0.3)
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()
	return vp


static func _flat_field(h: float) -> Image:
	var w: int = ceili(float(MapConst.IMG_W) / MapConst.GRID) + 1
	var hh: int = ceili(float(MapConst.IMG_H) / MapConst.GRID) + 1
	var img: Image = Image.create_empty(w, hh, false, Image.FORMAT_RF)
	img.fill(Color(h, 0.0, 0.0))
	return img


static func _steps(cam: MapCamera, n: int) -> void:
	for _i: int in n:
		cam.step(DT)


static func _case_space(res: Dictionary) -> void:
	var p: Vector2 = Vector2(1234.0, 987.0)
	var m: Vector2 = MapSpace.img_to_map(p)
	TestFixtures.check(res, "img to map subtracts the pad", m == Vector2(434.0, 487.0), str(m))
	TestFixtures.check(res, "map to img round trip", MapSpace.map_to_img(m) == p, str(p))
	var w: Vector3 = MapSpace.img_to_world(p, 42.0)
	TestFixtures.check(res, "world round trip keeps image px and height", MapSpace.world_to_img(w) == p and w.y == 42.0, str(w))


static func _case_zoom(res: Dictionary, cam: MapCamera) -> void:
	TestFixtures.check(res, "zoom starts at the default", cam.zoom() == MapConst.ZOOM_DEFAULT, str(cam.zoom()))
	cam.zoom_step(1)
	TestFixtures.check(res, "one wheel step adds 0.25", is_equal_approx(cam.zoom_target(), 1.75), str(cam.zoom_target()))
	cam.step(DT)
	var mid: float = cam.zoom()
	_steps(cam, 40)
	var eased: bool = mid > 1.5 and mid < 1.75 and cam.zoom() == 1.75
	TestFixtures.check(res, "zoom eases then snaps to the goal", eased, "%s %s" % [mid, cam.zoom()])
	for _i: int in 4:
		cam.zoom_step(1)
	TestFixtures.check(res, "zoom stops at ZOOM_MAX", cam.zoom_target() == MapConst.ZOOM_MAX, str(cam.zoom_target()))
	cam.settle()
	var near_w: float = cam.view_rect_img().size.x
	for _i: int in 8:
		cam.zoom_step(-1)
	TestFixtures.check(res, "zoom stops at ZOOM_MIN", cam.zoom_target() == MapConst.ZOOM_MIN, str(cam.zoom_target()))
	cam.settle()
	var far_w: float = cam.view_rect_img().size.x
	TestFixtures.check(res, "zoomed out view rect is wider", far_w > near_w * 1.5, "%s %s" % [far_w, near_w])
	TestFixtures.check(res, "view rect holds the target", cam.view_rect_img().has_point(cam.target()), str(cam.view_rect_img()))
	cam.zoom_step(2)
	cam.settle()


#Points outside PLAY_RECT clamp onto its edge, the same at ZOOM_MIN and ZOOM_MAX.
static func _case_clamp(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var r: Rect2i = MapConst.PLAY_RECT
	var lo: Vector2 = Vector2(r.position)
	var hi: Vector2 = Vector2(r.end - Vector2i.ONE)
	var c: Vector2 = Vector2(r.get_center())
	var rows: Array = [[Vector2(-100.0, -100.0), lo], [Vector2(99999.0, 99999.0), hi],
		[Vector2(lo.x - 500.0, c.y), Vector2(lo.x, c.y)], [Vector2(c.x, lo.y - 500.0), Vector2(c.x, lo.y)],
		[Vector2(hi.x + 500.0, c.y), Vector2(hi.x, c.y)], [Vector2(c.x, hi.y + 500.0), Vector2(c.x, hi.y)]]
	var bad: PackedStringArray = PackedStringArray()
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_MAX]:
		cam.start_zoom = z
		cam.settle()
		for row: Array in rows:
			cam.set_target(row[0])
			if cam.target() != row[1] or MapCamera.clamp_img(row[0]) != row[1]:
				bad.append("zoom %.2f %s to %s want %s" % [z, row[0], cam.target(), row[1]])
		cam.set_target(Vector2(hi.x, c.y))
		cam.pan_by(Vector2(-99999.0, 0.0))
		if cam.target() != Vector2(lo.x, c.y):
			bad.append("zoom %.2f pan west stopped at %s" % [z, cam.target()])
	TestFixtures.check(res, "targets and pans outside PLAY_RECT stop on its edge at ZOOM_MIN and ZOOM_MAX alike", bad.is_empty(),
		"; ".join(bad))
	cam.start_zoom = was_zoom
	cam.set_target(c)
	cam.settle()


static func _corners() -> Array[Vector2]:
	var r: Rect2i = MapConst.PLAY_RECT
	var lo: Vector2 = Vector2(r.position)
	var hi: Vector2 = Vector2(r.end - Vector2i.ONE)
	return [lo, Vector2(hi.x, lo.y), Vector2(lo.x, hi.y), hi]


#Steps the camera until the zoom ease and any glide finish; false when SETTLE_STEPS runs out first.
static func _step_to_settle(cam: MapCamera) -> bool:
	for _i: int in SETTLE_STEPS:
		cam.step(DT)
		if not cam.is_flying() and cam.zoom() == cam.zoom_target():
			return true
	return false


#At ZOOM_MAX on each PLAY_RECT corner, one zoom step out and back in, stepped to settle, leaves the target in place.
static func _case_zoom_keeps_target(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var bad: PackedStringArray = PackedStringArray()
	for corner: Vector2 in _corners():
		cam.start_zoom = MapConst.ZOOM_MAX
		cam.set_target(corner)
		cam.settle()
		cam.zoom_step(-1)
		var out_ok: bool = _step_to_settle(cam)
		var mid: Vector2 = cam.target()
		cam.zoom_step(1)
		var in_ok: bool = _step_to_settle(cam)
		if not out_ok or not in_ok or cam.target().distance_to(corner) > 0.5 or mid.distance_to(corner) > 0.5:
			bad.append("%s out %s in %s zoomed out %s back %s" % [corner, out_ok, in_ok, mid, cam.target()])
	TestFixtures.check(res, "a PLAY_RECT corner target keeps its place within 0.5 px through a zoom out and back in",
		bad.is_empty(), "; ".join(bad))
	cam.start_zoom = was_zoom
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()


#Steps the camera n frames of AIM_DT; returns the target distances to p after each frame.
static func _aim_steps(cam: MapCamera, n: int, p: Vector2) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for _i: int in n:
		cam.step(AIM_DT)
		out.append(cam.target().distance_to(p))
	return out


#Puts the camera at rest on t at zoom z.
static func _aim_reset(cam: MapCamera, t: Vector2, z: float) -> void:
	cam.start_zoom = z
	cam.set_target(t)
	cam.settle()


#zoom_toward damps the target to the clamped aim point from rest with no overshoot; a pan cancels it, settle finishes
#it, it does nothing at either zoom limit, and a plain zoom_step keeps the target.
static func _case_zoom_aim(res: Dictionary, cam: MapCamera, spy: GateSpy) -> void:
	var was_zoom: float = cam.zoom_target()
	var t: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var p: Vector2 = t + AIM_OFFSET
	var n: int = roundi(AIM_S / AIM_DT)
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	cam.zoom_toward(1, p)
	var d0: float = t.distance_to(p)
	cam.step(AIM_DT)
	var d1: float = cam.target().distance_to(p)
	cam.step(AIM_DT)
	var d2: float = cam.target().distance_to(p)
	TestFixtures.check(res, "the wheel aim starts from rest: the second frame covers more ground than the first",
		d0 - d1 > 0.0 and d1 - d2 > d0 - d1, "first %.3f second %.3f" % [d0 - d1, d1 - d2])
	var dist: PackedFloat32Array = _aim_steps(cam, n, p)
	var bad: PackedStringArray = PackedStringArray()
	var prev: float = d2
	for i: int in dist.size():
		if dist[i] > 0.0 and dist[i] >= prev:
			bad.append("frame %d %.3f after %.3f" % [i, dist[i], prev])
		prev = dist[i]
	TestFixtures.check(res, "the aim distance shrinks every frame until it lands", bad.is_empty(),
		TestFixtures.detail(bad, 4, "stalls"))
	TestFixtures.check(res, "after 4 s the target is on the aim point and the zoom on the new goal",
		cam.target() == p and cam.zoom() == MapConst.ZOOM_DEFAULT + MapConst.ZOOM_STEP and cam.zoom() == cam.zoom_target(),
		"target %s zoom %.3f goal %.3f" % [cam.target(), cam.zoom(), cam.zoom_target()])
	var q: Vector2 = Vector2(MapConst.PLAY_RECT.position) - Vector2(500.0, 500.0)
	var lo: Vector2 = MapCamera.clamp_img(q)
	cam.zoom_toward(-1, q)
	var axis: Vector2 = lo - cam.target()
	var past: bool = false
	for _i: int in n:
		cam.step(AIM_DT)
		past = past or (lo - cam.target()).dot(axis) < 0.0
	TestFixtures.check(res, "a wheel aim outside PLAY_RECT lands on its clamped point without passing it",
		cam.target() == lo and not past and cam.zoom() == MapConst.ZOOM_DEFAULT,
		"target %s want %s past %s" % [cam.target(), lo, past])
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	cam.zoom_toward(1, p)
	cam.step(AIM_DT)
	cam.set_target(t)
	_aim_steps(cam, 60, p)
	TestFixtures.check(res, "a set_target on the next frame cancels the wheel aim", cam.target() == t, str(cam.target()))
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	cam.zoom_toward(1, p)
	cam.settle()
	TestFixtures.check(res, "settle lands a wheel aim at once", cam.target() == p and not cam.is_moving(), str(cam.target()))
	_aim_reset(cam, t, MapConst.ZOOM_MAX)
	cam.step(AIM_DT)
	var took_in: bool = cam.zoom_toward(1, p)
	cam.step(AIM_DT)
	TestFixtures.check(res, "at ZOOM_MAX a wheel zoom in does nothing: no aim, no token, target kept",
		not took_in and not cam.is_aiming() and cam.target() == t and not spy.held.has(MapCamera.TOKEN), str(cam.target()))
	_aim_reset(cam, t, MapConst.ZOOM_MIN)
	cam.step(AIM_DT)
	var took_out: bool = cam.zoom_toward(-1, p)
	cam.step(AIM_DT)
	TestFixtures.check(res, "at ZOOM_MIN a wheel zoom out does nothing: no aim, target kept",
		not took_out and not cam.is_aiming() and cam.target() == t, str(cam.target()))
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	cam.zoom_step(1)
	_aim_steps(cam, 60, p)
	TestFixtures.check(res, "a key zoom step from rest keeps the target over 60 frames", cam.target() == t, str(cam.target()))
	_aim_reset(cam, t, was_zoom)


#Per-frame target speed of one wheel notch and of three notches GLIDE_GAP_S apart: the single notch eases in (first
#frame under GLIDE_EASE_IN of the peak), settles under GLIDE_SETTLE of the peak within GLIDE_SETTLE_S and lands within
#GLIDE_LAND_S; past its first frame the triple never stops before the last notch and gains speed at each notch. Prints one
#line per frame.
static func _case_aim_glide(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var t: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var d0: float = AIM_OFFSET.length()
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	var one: PackedFloat32Array = _glide(cam, [t + AIM_OFFSET], "single")
	var peak: float = 0.0
	var peak_at: int = 0
	for i: int in one.size():
		if one[i] > peak:
			peak = one[i]
			peak_at = i
	var settle_at: int = -1
	for i: int in range(peak_at, one.size()):
		if one[i] < peak * GLIDE_SETTLE:
			settle_at = i
			break
	var settle_s: float = float(settle_at + 1) * AIM_DT if settle_at >= 0 else INF
	var land_s: float = float(one.size()) * AIM_DT if not cam.is_aiming() else INF
	print("AIMGLIDE single aim %.0f px peak %.1f px/s (%.2f aim/s) at %.3f s first frame %.1f px/s settle %.3f s land %.3f s" % [
		d0, peak, peak / d0, float(peak_at + 1) * AIM_DT, one[0], settle_s, land_s])
	TestFixtures.check(res, "one wheel notch eases in: the first frame speed is under 40% of the peak",
		one.size() > 1 and one[0] < peak * GLIDE_EASE_IN, "first %.1f peak %.1f" % [one[0] if one.size() > 0 else 0.0, peak])
	TestFixtures.check(res, "one wheel notch settles under 5% of its peak speed within 0.8 s", settle_s <= GLIDE_SETTLE_S,
		"settle %.3f s peak %.1f px/s" % [settle_s, peak])
	TestFixtures.check(res, "one wheel notch lands on the aim point and the zoom step within 1 s",
		land_s <= GLIDE_LAND_S and cam.target() == t + AIM_OFFSET and cam.zoom() == cam.zoom_target(),
		"land %.3f s target %s zoom %.3f" % [land_s, cam.target(), cam.zoom()])
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT - MapConst.ZOOM_STEP)
	var aims: Array = [t + AIM_OFFSET, t + AIM_OFFSET * 1.5, t + AIM_OFFSET * 2.0]
	var three: PackedFloat32Array = _glide(cam, aims, "triple")
	var gap: int = roundi(GLIDE_GAP_S / AIM_DT)
	var last: int = gap * (aims.size() - 1)
	var low: float = INF
	for i: int in range(1, mini(last + 1, three.size())):
		low = minf(low, three[i])
	var drops: PackedStringArray = PackedStringArray()
	for k: int in range(1, aims.size()):
		var at: int = gap * k
		if at < three.size() and three[at] < three[at - 1]:
			drops.append("notch %d %.1f after %.1f" % [k + 1, three[at], three[at - 1]])
	print("AIMGLIDE triple min speed from frame 1 to the last notch %.1f px/s first frame %.1f px/s zoom %.3f" % [
		low, three[0] if three.size() > 0 else 0.0, cam.zoom()])
	TestFixtures.check(res, "three wheel notches 150 ms apart never stop the target between notches and lose no speed at a notch",
		low > 0.0 and drops.is_empty() and cam.target() == aims[aims.size() - 1] and cam.zoom() == MapConst.ZOOM_MAX,
		"min %.1f drops %s target %s zoom %.3f" % [low, drops, cam.target(), cam.zoom()])
	_aim_reset(cam, t, was_zoom)


#Steps a wheel notch toward aims[k] every GLIDE_GAP_S, then on until the aim lands or AIM_S runs out; returns the
#target speed of every frame in px/s and prints it.
static func _glide(cam: MapCamera, aims: Array, label: String) -> PackedFloat32Array:
	var gap: int = roundi(GLIDE_GAP_S / AIM_DT)
	var out: PackedFloat32Array = PackedFloat32Array()
	var prev: Vector2 = cam.target()
	var notch: int = 0
	for i: int in roundi(AIM_S / AIM_DT):
		if i % gap == 0 and notch < aims.size():
			cam.zoom_toward(1, aims[notch])
			notch += 1
		elif not cam.is_aiming() and cam.zoom() == cam.zoom_target():
			break
		cam.step(AIM_DT)
		var v: float = cam.target().distance_to(prev) / AIM_DT
		prev = cam.target()
		out.append(v)
		print("AIMGLIDE %s frame %d t %.3f speed %.2f zoom %.4f" % [label, i, float(i + 1) * AIM_DT, v, cam.zoom()])
	return out


#A wheel notch with no picker zooms in place; with a picker mounted it eases the target to the picked ground point.
static func _case_wheel_aim(res: Dictionary, cam: MapCamera, input: MapCameraInput, vp: SubViewport) -> void:
	var was_zoom: float = cam.zoom_target()
	var t: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var n: int = roundi(AIM_S / AIM_DT)
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	ev.position = Vector2(MapConst.RENDER_SIZE) * WHEEL_AT
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	var used: bool = input.handle(ev)
	_aim_steps(cam, n, t)
	TestFixtures.check(res, "a wheel notch with no picker zooms in one step and keeps the target",
		used and cam.target() == t and cam.zoom() == MapConst.ZOOM_DEFAULT + MapConst.ZOOM_STEP,
		"target %s zoom %.3f" % [cam.target(), cam.zoom()])
	var picker: PickerStub = PickerStub.new()
	picker.name = "Picker"
	picker.camera = cam
	vp.add_child(picker)
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	var hit: Vector2 = picker.band_to_img(ev.position)
	var aim: Vector2 = MapCamera.clamp_img(hit)
	input.handle(ev)
	cam.step(AIM_DT)
	var step_dir: Vector2 = cam.target() - t
	var toward: bool = hit.x >= 0.0 and step_dir.length() > 0.0 and step_dir.normalized().dot((aim - t).normalized()) > 0.999
	_aim_steps(cam, n, aim)
	TestFixtures.check(res, "with a picker a wheel notch eases the target to the ground point under the cursor",
		toward and aim.distance_to(t) > 10.0 and cam.target() == aim and cam.zoom() == MapConst.ZOOM_DEFAULT + MapConst.ZOOM_STEP,
		"hit %s first step %s landed %s zoom %.3f" % [hit, step_dir, cam.target(), cam.zoom()])
	vp.remove_child(picker)
	picker.free()
	_aim_reset(cam, t, was_zoom)


#A wheel aim warps the cursor from the wheel point to the band centre with the aim progress, landing on it with the
#camera; motion of its own stops the warp but not the aim, and a second wheel notch restarts it from its point.
static func _case_wheel_warp(res: Dictionary, cam: MapCamera, input: MapCameraInput, vp: SubViewport) -> void:
	var was_zoom: float = cam.zoom_target()
	var t: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var n: int = roundi(AIM_S / AIM_DT)
	var centre: Vector2 = Vector2(MapConst.BAND_SIZE) * 0.5
	var left: Vector2 = Vector2(float(MapConst.BAND_SIZE.x) * 0.15, centre.y)
	var right: Vector2 = Vector2(float(MapConst.BAND_SIZE.x) * 0.8, centre.y)
	var picker: PickerStub = PickerStub.new()
	picker.name = "Picker"
	picker.camera = cam
	vp.add_child(picker)
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	input.handle(_wheel_ev(left))
	var started: bool = cam.is_aiming() and input.is_warping() and input.warp_expect() == left
	var path: Dictionary = _warp_path(cam, input, n, centre)
	TestFixtures.check(res, "a wheel aim warps the cursor toward the band centre every frame and lands on it with the camera",
		started and path["steady"] and path["landed"], "started %s %s" % [started, path])
	_aim_reset(cam, t, MapConst.ZOOM_DEFAULT)
	input.handle(_wheel_ev(left))
	for _i: int in 5:
		cam.step(AIM_DT)
		input.step(AIM_DT)
	var own: InputEventMouseMotion = InputEventMouseMotion.new()
	own.position = input.warp_expect()
	input.handle(own)
	var kept: bool = input.is_warping()
	var moved: InputEventMouseMotion = InputEventMouseMotion.new()
	moved.position = input.warp_expect() + Vector2(10.0, 0.0)
	input.handle(moved)
	var held: Vector2 = input.warp_expect()
	cam.step(AIM_DT)
	input.step(AIM_DT)
	var stopped: bool = not input.is_warping() and input.warp_expect() == held and cam.is_aiming()
	TestFixtures.check(res, "the warp's own motion keeps it; motion 10 px off stops the warp while the camera keeps aiming",
		kept and stopped, "kept %s stopped %s aiming %s" % [kept, stopped, cam.is_aiming()])
	input.handle(_wheel_ev(right))
	var again: bool = cam.is_aiming() and input.is_warping() and input.warp_expect() == right
	var back: Dictionary = _warp_path(cam, input, n, centre)
	TestFixtures.check(res, "a second wheel notch restarts the warp from its point and lands on the band centre",
		again and back["steady"] and back["landed"], "restarted %s %s" % [again, back])
	vp.remove_child(picker)
	picker.free()
	_aim_reset(cam, t, was_zoom)


#Steps camera and input until the aim lands: steady when the warp point never moves away from centre, landed when it
#ends within 1 px of centre with the warp over on the frame the aim lands.
static func _warp_path(cam: MapCamera, input: MapCameraInput, n: int, centre: Vector2) -> Dictionary:
	var prev: float = input.warp_expect().distance_to(centre)
	var steady: bool = true
	var landed: bool = false
	var frames: int = 0
	for _i: int in n:
		cam.step(AIM_DT)
		input.step(AIM_DT)
		frames += 1
		var d: float = input.warp_expect().distance_to(centre)
		steady = steady and d <= prev + 0.001
		prev = d
		if not cam.is_aiming():
			landed = d <= 1.0 and not input.is_warping()
			break
	return {"steady": steady, "landed": landed, "frames": frames, "end": input.warp_expect()}


static func _wheel_ev(at: Vector2) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP
	ev.pressed = true
	ev.position = at
	return ev


#A glide from the PLAY_RECT centre to each corner lands on the corner at every grid goal zoom, and when the zoom goal
#changes LAND_ZOOM_AFTER_S into the glide.
static func _case_fly_corner(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var c: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	var n: int = roundi((MapConst.ZOOM_MAX - MapConst.ZOOM_MIN) / MapConst.ZOOM_STEP) + 1
	var bad: PackedStringArray = PackedStringArray()
	for corner: Vector2 in _corners():
		for i: int in n:
			var z: float = MapConst.ZOOM_MIN + MapConst.ZOOM_STEP * float(i)
			for mid_flight: bool in [false, true]:
				cam.start_zoom = MapConst.ZOOM_DEFAULT if mid_flight else z
				cam.set_target(c)
				cam.settle()
				cam.fly_to(corner)
				if mid_flight:
					for _j: int in roundi(LAND_ZOOM_AFTER_S / DT):
						cam.step(DT)
					var steps: int = roundi((z - cam.zoom_target()) / MapConst.ZOOM_STEP)
					for _j: int in absi(steps):
						if not cam.is_flying():
							bad.append("%s zoom %.2f camera is not flying when the zoom step is taken" % [corner, z])
						cam.zoom_step(signi(steps))
				var ok: bool = _step_to_settle(cam)
				if not ok or cam.target() != corner or cam.zoom() != z:
					bad.append("%s zoom %.2f mid %s landed %s at zoom %.2f" % [corner, z, mid_flight, cam.target(), cam.zoom()])
	TestFixtures.check(res, "a glide to a PLAY_RECT corner lands on it at every goal zoom, set before or during the glide",
		bad.is_empty(), TestFixtures.detail(bad, 8, "misses"))
	cam.start_zoom = was_zoom
	cam.set_target(c)
	cam.settle()


#Edge tilt: the band ease falls from 1 at the edge to 0 at EDGE_TILT_BAND with no kink at either end; north pitches down,
#south pitches up and the sides turn toward the continent, the south and side terms growing with zoom.
static func _case_edge_tilt(res: Dictionary) -> void:
	var band: float = MapConst.EDGE_TILT_BAND
	var ends: bool = MapCamera.edge_ease(band) == 0.0 and MapCamera.edge_ease(band + 0.1) == 0.0 \
		and MapCamera.edge_ease(0.5) == 0.0 and MapCamera.edge_ease(0.0) == 1.0 and MapCamera.edge_ease(-0.1) == 1.0
	var h: float = band * 0.001
	var slope_in: float = (1.0 - MapCamera.edge_ease(h)) / h
	var slope_out: float = MapCamera.edge_ease(band - h) / h
	var prev: float = 1.0
	var falling: bool = true
	for i: int in range(1, 101):
		var v: float = MapCamera.edge_ease(band * float(i) / 100.0)
		falling = falling and v <= prev
		prev = v
	TestFixtures.check(res, "the band ease is 1 at the edge, 0 from EDGE_TILT_BAND in, falling, flat at both ends",
		ends and falling and slope_in < 0.01 and slope_out < 0.01 and is_equal_approx(MapCamera.edge_ease(band * 0.5), 0.5),
		"ends %s falling %s slopes %.5f %.5f" % [ends, falling, slope_in, slope_out])
	_case_north_ease(res)
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var c: Vector2 = play.get_center()
	var n_deg: float = MapConst.EDGE_TILT_NORTH_DEG
	var n_mid: float = n_deg * MapCamera.north_ease((c.y - play.position.y) / play.size.y)
	var n_end: float = play.position.y + MapConst.EDGE_TILT_NORTH_BAND * play.size.y
	var n_half: float = play.position.y + MapConst.EDGE_TILT_NORTH_BAND * 0.5 * play.size.y
	var bad: PackedStringArray = PackedStringArray()
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_MAX]:
		var s_deg: float = MapConst.EDGE_TILT_SOUTH_DEG * MapCamera.edge_gain(z)
		var w_deg: float = MapConst.EDGE_TILT_SIDE_DEG * MapCamera.edge_gain(z)
		var cases: Array = [["north", Vector2(c.x, play.position.y), Vector2(n_deg, 0.0)],
			["south", Vector2(c.x, play.end.y), Vector2(-s_deg, 0.0)],
			["east", Vector2(play.end.x, c.y), Vector2(n_mid, -w_deg)],
			["west", Vector2(play.position.x, c.y), Vector2(n_mid, w_deg)],
			["north-west", play.position, Vector2(n_deg, w_deg)],
			["south-west", Vector2(play.position.x, play.end.y), Vector2(-s_deg, w_deg)],
			["centre", c, Vector2(n_mid, 0.0)],
			["0.30 in from west", Vector2(play.position.x + 0.30 * play.size.x, c.y), Vector2(n_mid, 0.0)],
			["half the north band in", Vector2(c.x, n_half), Vector2(n_deg * 0.25, 0.0)],
			["north band start", Vector2(c.x, n_end), Vector2.ZERO]]
		for row: Array in cases:
			var got: Vector2 = MapCamera.edge_tilt(row[1], z)
			if not got.is_equal_approx(row[2]):
				bad.append("zoom %.2f %s %s want %s" % [z, row[0], got, row[2]])
	TestFixtures.check(res,
		"north pitches down over its band, south up, west turns east, east west, corners add, the north band start none",
		bad.is_empty(), "; ".join(bad))
	var s_lo: float = MapCamera.edge_tilt(Vector2(c.x, play.end.y), MapConst.ZOOM_MIN).x
	var s_hi: float = MapCamera.edge_tilt(Vector2(c.x, play.end.y), MapConst.ZOOM_MAX).x
	TestFixtures.check(res, "the south edge pitches up 6 degrees at ZOOM_MIN and about 10 at ZOOM_MAX",
		is_equal_approx(s_lo, -6.0) and s_hi < -9.5 and s_hi > -10.5, "%.3f %.3f" % [s_lo, s_hi])
	var w_lo: float = MapCamera.edge_tilt(Vector2(play.position.x, c.y), MapConst.ZOOM_MIN).y
	var w_hi: float = MapCamera.edge_tilt(Vector2(play.position.x, c.y), MapConst.ZOOM_MAX).y
	var e_hi: float = MapCamera.edge_tilt(Vector2(play.end.x, c.y), MapConst.ZOOM_MAX).y
	TestFixtures.check(res, "the side edges turn 8 degrees toward the continent at ZOOM_MIN and about 13 at ZOOM_MAX",
		is_equal_approx(w_lo, 8.0) and w_hi > 12.5 and w_hi < 13.5 and is_equal_approx(e_hi, -w_hi),
		"west %.3f %.3f east %.3f" % [w_lo, w_hi, e_hi])
	var part: Vector2 = MapCamera.edge_tilt(Vector2(play.position.x + 0.15 * play.size.x, c.y), MapConst.ZOOM_MIN)
	TestFixtures.check(res, "0.15 of the width in from the west edge turns east by half of EDGE_TILT_SIDE_DEG at ZOOM_MIN",
		absf(part.x - n_mid) < 0.001 and absf(part.y - MapConst.EDGE_TILT_SIDE_DEG * 0.5) < 0.001, str(part))
	_case_tilt_walk(res, play)
	_case_tilt_guards(res, play)


#North ease: 1 at and past the north edge, 0 from EDGE_TILT_NORTH_BAND in, a quarter at half the band, falling, and
#continuous at both ends.
static func _case_north_ease(res: Dictionary) -> void:
	var band: float = MapConst.EDGE_TILT_NORTH_BAND
	var ends: bool = MapCamera.north_ease(0.0) == 1.0 and MapCamera.north_ease(-0.1) == 1.0 \
		and MapCamera.north_ease(band) == 0.0 and MapCamera.north_ease(band + 0.1) == 0.0 and MapCamera.north_ease(1.0) == 0.0
	var h: float = band * 0.0001
	var near_edge: float = 1.0 - MapCamera.north_ease(h)
	var near_start: float = MapCamera.north_ease(band - h)
	var prev: float = 1.0
	var falling: bool = true
	for i: int in range(1, 101):
		var v: float = MapCamera.north_ease(band * float(i) / 100.0)
		falling = falling and v <= prev
		prev = v
	var half: float = MapCamera.north_ease(band * 0.5)
	TestFixtures.check(res, "the north ease is 1 at the edge, 0 from EDGE_TILT_NORTH_BAND in, 0.25 at half, falling, continuous",
		ends and falling and near_edge < 0.001 and near_start < 0.001 and is_equal_approx(half, 0.25),
		"ends %s falling %s near edge %.6f near start %.6f half %.4f" % [ends, falling, near_edge, near_start, half])


#A TILT_WALK_STEPS walk from the PLAY_RECT centre to its south-west corner at ZOOM_DEFAULT changes neither the pitch
#delta nor the heading by more than TILT_WALK_MAX_DEG a step.
static func _case_tilt_walk(res: Dictionary, play: Rect2) -> void:
	var from: Vector2 = play.get_center()
	var to: Vector2 = Vector2(play.position.x, play.end.y)
	var prev: Vector2 = MapCamera.edge_tilt(from, MapConst.ZOOM_DEFAULT)
	var worst: Vector2 = Vector2.ZERO
	for i: int in range(1, TILT_WALK_STEPS + 1):
		var t: Vector2 = MapCamera.edge_tilt(from.lerp(to, float(i) / float(TILT_WALK_STEPS)), MapConst.ZOOM_DEFAULT)
		worst = Vector2(maxf(worst.x, absf(t.x - prev.x)), maxf(worst.y, absf(t.y - prev.y)))
		prev = t
	TestFixtures.check(res, "a 200 step walk from the centre to the south-west corner at zoom 1.5 turns 0.5 deg a step at most",
		worst.x <= TILT_WALK_MAX_DEG and worst.y <= TILT_WALK_MAX_DEG and prev.x < 0.0 and prev.y > 0.0,
		"largest pitch step %.4f heading step %.4f end %s" % [worst.x, worst.y, prev])


#A pitch up stops at the horizon pitch; the pose pitch stays inside CAM_PITCH_MIN_DEG..CAM_PITCH_MAX_DEG and the heading
#within EDGE_TILT_HEADING_MAX_DEG at every point on and past PLAY_RECT, at every zoom and past ZOOM_MAX.
static func _case_tilt_guards(res: Dictionary, play: Rect2) -> void:
	var was_k: float = MapCurve.k
	MapCurve.k = 0.0
	var flat_floor: float = MapCamera.view_pitch(MapConst.ZOOM_MIN, -90.0)
	MapCurve.k = was_k
	var hp_max: float = MapCamera.horizon_pitch(MapConst.ZOOM_MAX)
	var floor_ok: bool = is_equal_approx(flat_floor, MapConst.CAM_PITCH_MIN_DEG) \
		and is_equal_approx(MapCamera.view_pitch(MapConst.ZOOM_MAX, -90.0), maxf(MapConst.CAM_PITCH_MIN_DEG, hp_max)) \
		and hp_max < MapCamera.pitch_for(MapConst.ZOOM_MAX) \
		and is_equal_approx(MapCamera.view_pitch(MapConst.ZOOM_MAX, 90.0), MapConst.CAM_PITCH_MAX_DEG)
	var hp_min: float = MapCamera.horizon_pitch(MapConst.ZOOM_MIN)
	var base_min: float = MapCamera.pitch_for(MapConst.ZOOM_MIN)
	var held_min: bool = hp_min < base_min or is_equal_approx(MapCamera.view_pitch(MapConst.ZOOM_MIN, -90.0), base_min)
	TestFixtures.check(res, "a pitch up stops at min(pitch_for, horizon pitch); on a flat map it stops at CAM_PITCH_MIN_DEG",
		held_min and floor_ok, "horizon pitch min %.2f max %.2f flat floor %.2f" % [hp_min, hp_max, flat_floor])
	var bad: PackedStringArray = PackedStringArray()
	var n: int = 0
	for z: float in [MapConst.ZOOM_MIN, MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MAX, MapConst.ZOOM_MAX * 2.0]:
		for i: int in range(-2, 23):
			for j: int in range(-2, 23):
				n += 1
				var p: Vector2 = play.position + play.size * Vector2(float(i), float(j)) / 20.0
				var t: Vector2 = MapCamera.edge_tilt(p, z)
				var pitch: float = MapCamera.view_pitch(z, t.x)
				if pitch < MapConst.CAM_PITCH_MIN_DEG or pitch > MapConst.CAM_PITCH_MAX_DEG \
						or absf(t.y) > MapConst.EDGE_TILT_HEADING_MAX_DEG:
					bad.append("zoom %.2f %s pitch %.2f heading %.2f" % [z, p, pitch, t.y])
	TestFixtures.check(res, "the pitch floor and cap clamp, and no point or zoom leaves the pitch range or the heading cap",
		floor_ok and bad.is_empty(), "floor %s %s" % [floor_ok, TestFixtures.detail(bad, n, "points")])


#At the north, south and east PLAY_RECT edges the pose tilts, the look point stays under the target and the view rect
#swings west at the east edge.
static func _case_tilt_pose(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var r: Rect2i = MapConst.PLAY_RECT
	var c: Vector2 = Vector2(r.get_center())
	cam.start_zoom = MapConst.ZOOM_MIN
	cam.set_target(c)
	cam.settle()
	var mid: Vector2 = _sides(cam)
	var flat_down: float = sin(deg_to_rad(MapCamera.pitch_for(cam.zoom())))
	var looks: PackedStringArray = PackedStringArray()
	for spot: Vector2 in [Vector2(c.x, r.position.y), Vector2(r.end.x - 1, c.y), Vector2(r.end.x - 1, r.position.y),
			Vector2(c.x, r.end.y - 1), Vector2(r.position.x, r.end.y - 1)]:
		cam.set_target(spot)
		cam.settle()
		var gap: float = _look_point(cam).distance_to(cam.target())
		if gap > 1.0:
			looks.append("%s off %.2f" % [cam.target(), gap])
	TestFixtures.check(res, "at the north, east, south and corner PLAY_RECT edges the look point stays within 1 px of the target",
		looks.is_empty(), "; ".join(looks))
	cam.set_target(Vector2(c.x, r.position.y))
	cam.settle()
	var north: Vector2 = MapCamera.edge_tilt(cam.target(), cam.zoom())
	var down: float = cam.transform.basis.z.y
	TestFixtures.check(res, "at the north PLAY_RECT edge the view points further down than pitch_for alone, with no turn",
		north.x > 0.0 and is_zero_approx(north.y) and down > flat_down + 0.001,
		"tilt %s forward down %.4f vs %.4f" % [north, down, flat_down])
	_case_south_pose(res, cam)
	cam.start_zoom = MapConst.ZOOM_MIN
	cam.set_target(c)
	cam.settle()
	cam.set_target(Vector2(r.end.x - 1, c.y))
	cam.settle()
	var east: Vector2 = MapCamera.edge_tilt(cam.target(), cam.zoom())
	var row_pitch: float = MapCamera.edge_tilt(c, cam.zoom()).x
	var sides: Vector2 = _sides(cam)
	TestFixtures.check(res, "at the east PLAY_RECT edge the view turns west and the view rect reaches further west than east",
		east.y < 0.0 and is_equal_approx(east.x, row_pitch) and absf(mid.x - mid.y) < 1.0 and sides.x > sides.y + 10.0,
		"tilt %s centre west %.1f east %.1f, edge west %.1f east %.1f" % [east, mid.x, mid.y, sides.x, sides.y])
	cam.start_zoom = was_zoom
	cam.set_target(c)
	cam.settle()


#At every zoom step the south PLAY_RECT edge pose shows at least as much map ahead of the target as the untilted pose at
#the north band start; at ZOOM_MAX it points less far down than pitch_for alone, with no turn. Prints the reach of both
#poses per zoom.
static func _case_south_pose(res: Dictionary, cam: MapCamera) -> void:
	var r: Rect2i = MapConst.PLAY_RECT
	var mid: Vector2 = Vector2(r.get_center())
	var c: Vector2 = Vector2(mid.x, r.position.y + MapConst.EDGE_TILT_NORTH_BAND * r.size.y)
	var s: Vector2 = Vector2(c.x, r.end.y - 1)
	var short: PackedStringArray = PackedStringArray()
	var z: float = MapConst.ZOOM_MIN
	while z <= MapConst.ZOOM_MAX + 0.001:
		cam.start_zoom = z
		cam.set_target(c)
		cam.settle()
		var ahead_c: float = cam.target().y - cam.view_rect_img().position.y
		cam.set_target(s)
		cam.settle()
		var ahead_s: float = cam.target().y - cam.view_rect_img().position.y
		var pose: float = rad_to_deg(asin(clampf(cam.transform.basis.z.y, -1.0, 1.0)))
		print("SOUTHPOSE zoom %.2f ahead flat %.0f south %.0f pose pitch %.2f pitch_for %.2f horizon_pitch %.2f" % [
			z, ahead_c, ahead_s, pose, MapCamera.pitch_for(z), MapCamera.horizon_pitch(z)])
		if ahead_s < ahead_c - 1.0:
			short.append("zoom %.2f south %.0f flat %.0f" % [z, ahead_s, ahead_c])
		z += MapConst.ZOOM_STEP
	TestFixtures.check(res, "at every zoom step the south edge pose shows at least as much map ahead as the untilted pose",
		short.is_empty(), "; ".join(short))
	cam.start_zoom = MapConst.ZOOM_MAX
	cam.set_target(s)
	cam.settle()
	var south: Vector2 = MapCamera.edge_tilt(cam.target(), cam.zoom())
	var up: float = cam.transform.basis.z.y
	var flat_down: float = sin(deg_to_rad(MapCamera.pitch_for(cam.zoom())))
	TestFixtures.check(res, "at the south PLAY_RECT edge at ZOOM_MAX the view points less far down than pitch_for alone, no turn",
		south.x < 0.0 and is_zero_approx(south.y) and up < flat_down - 0.001,
		"tilt %s forward down %.4f vs %.4f" % [south, up, flat_down])


#A drag from the PLAY_RECT centre to the north edge and back eases the pitch in and out with no jolt, the tilt lands on the
#edge tilt within TILT_REACH_S of the stop and the camera settles only once it has; a fresh camera placed at the north
#edge opens at the edge tilt.
static func _case_tilt_ease(res: Dictionary, cam: MapCamera) -> void:
	var was_zoom: float = cam.zoom_target()
	var was_field: Image = cam.field
	cam.field = null
	cam.start_zoom = MapConst.ZOOM_DEFAULT
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var c: Vector2 = play.get_center()
	var north: Vector2 = MapCamera.clamp_img(Vector2(c.x, play.position.y))
	var n_mid: float = MapCamera.edge_tilt(c, MapConst.ZOOM_DEFAULT).x
	for leg: Array in [["north", c, north], ["south", north, c]]:
		var s: Dictionary = _tilt_drive(cam, leg[1], leg[2], leg[0], TILT_DRIVE_S)
		TestFixtures.check(res, "a 0.25 s drag %s across the north band changes the pose pitch under %.2f deg a frame" % [
				leg[0], TILT_FRAME_MAX_DEG],
			float(s["worst"]) < TILT_FRAME_MAX_DEG and float(s["swing"]) > (MapConst.EDGE_TILT_NORTH_DEG - n_mid) * 0.9,
			"largest step %.4f deg, pitch swing %.3f" % [s["worst"], s["swing"]])
		TestFixtures.check(res,
			"after the %s drag stops the tilt reaches 0.1 deg of the edge tilt within %.2f s and only then settles" % [
				leg[0], TILT_REACH_S],
			float(s["reach"]) >= 0.0 and float(s["reach"]) <= TILT_REACH_S and float(s["settle"]) >= float(s["reach"]) \
				and not bool(s["early"]), "reach %.3f s settle %.3f s early %s" % [s["reach"], s["settle"], s["early"]])
	var slow: Dictionary = _tilt_drive(cam, c, north, "slow north", TILT_TRACK_S)
	TestFixtures.check(res, "a 2.0 s drag north keeps the pose pitch within %.1f deg of the resting edge tilt every frame" %
		TILT_TRACK_LAG_DEG, float(slow["lag"]) <= TILT_TRACK_LAG_DEG, "worst lag %.4f deg" % slow["lag"])
	var fresh: MapCamera = MapCamera.new()
	fresh.field = null
	fresh.start_zoom = MapConst.ZOOM_DEFAULT
	fresh.set_target(north)
	var rest: Vector2 = MapCamera.edge_tilt(north, fresh.zoom())
	var want: float = MapCamera.view_pitch(fresh.zoom(), rest.x)
	var got: float = _pose_pitch(fresh)
	TestFixtures.check(res, "a fresh camera set at the north edge opens at the edge tilt on its first pose",
		fresh.tilt_at(fresh.target()).is_equal_approx(rest) and absf(got - want) < 0.001 and rest.x > 0.0,
		"tilt %s rest %s pitch %.4f want %.4f" % [fresh.tilt_at(fresh.target()), rest, got, want])
	fresh.free()
	cam.field = was_field
	cam.start_zoom = was_zoom
	cam.set_target(c)
	cam.settle()


#Settles at from, then sets the target once per AIM_DT frame along a straight line to to over secs with the drag button
#held, releases and steps until settled or TILT_TAIL_S. Prints one TILTEASE line per frame. Returns the largest per-frame
#pose pitch change, the pitch swing, the largest gap between the pose pitch and the pitch of the resting edge tilt, the
#seconds after the stop when the tilt first comes within TILT_REACH_DEG of the edge tilt and when the camera settles (-1
#for never), and whether it settled while still further off.
static func _tilt_drive(cam: MapCamera, from: Vector2, to: Vector2, tag: String, secs: float) -> Dictionary:
	cam.set_target(from)
	cam.settle()
	var frames: int = roundi(secs / AIM_DT)
	var tail: int = roundi(TILT_TAIL_S / AIM_DT)
	var start: float = _pose_pitch(cam)
	var prev: float = start
	var out: Dictionary = {"worst": 0.0, "swing": 0.0, "lag": 0.0, "reach": -1.0, "settle": -1.0, "early": false}
	cam.set_dragging(true)
	for i: int in range(1, frames + tail + 1):
		if i <= frames:
			cam.set_target(from.lerp(to, float(i) / float(frames)))
		if i == frames:
			cam.set_dragging(false)
		cam.step(AIM_DT)
		var rest: Vector2 = MapCamera.edge_tilt(cam.target(), cam.zoom())
		var eased: Vector2 = cam.tilt_at(cam.target())
		var pitch: float = _pose_pitch(cam)
		var dp: float = pitch - prev
		prev = pitch
		out["worst"] = maxf(float(out["worst"]), absf(dp))
		out["swing"] = maxf(float(out["swing"]), absf(pitch - start))
		out["lag"] = maxf(float(out["lag"]), absf(pitch - MapCamera.view_pitch(cam.zoom(), rest.x)))
		var gap: float = maxf(absf(eased.x - rest.x), absf(eased.y - rest.y))
		var after: float = float(i - frames) * AIM_DT
		print("TILTEASE %s frame %d target y %.1f rest %.3f eased %.3f pitch delta %.4f" % [tag, i, cam.target().y,
			rest.x, eased.x, dp])
		if i < frames:
			continue
		if float(out["reach"]) < 0.0 and gap <= TILT_REACH_DEG:
			out["reach"] = after
		if cam.is_settled():
			out["early"] = gap > TILT_REACH_DEG
			out["settle"] = after
			break
	print("TILTEASE %s largest pitch step %.4f deg, largest lag %.4f deg, reach %.3f s, settle %.3f s after the stop" % [
		tag, out["worst"], out["lag"], out["reach"], out["settle"]])
	return out


#Pose pitch in degrees below the horizon.
static func _pose_pitch(cam: MapCamera) -> float:
	return rad_to_deg(asin(clampf(cam.transform.basis.z.y, -1.0, 1.0)))


#View rect reach west and east of the target column, in image px.
static func _sides(cam: MapCamera) -> Vector2:
	var v: Rect2 = cam.view_rect_img()
	return Vector2(cam.target().x - v.position.x, v.end.x - cam.target().x)


#Image px where the view axis from the eye meets the flat plane at the camera look height.
static func _look_point(cam: MapCamera) -> Vector2:
	var eye: Vector3 = cam.transform.origin
	var d: Vector3 = -cam.transform.basis.z
	var y: float = cam.ground_y(cam.target())
	return MapSpace.world_to_img(eye + d * ((y - eye.y) / d.y))


static func _case_damp(res: Dictionary, cam: MapCamera, spy: GateSpy) -> void:
	var y0: float = cam.global_position.y
	var goal: float = MapSpace.height_to_y(0.6)
	var gap: float = goal - MapSpace.height_to_y(0.3)
	cam.field = _flat_field(0.6)
	var start: int = spy.dirty
	cam.step(DT)
	var rise: float = cam.global_position.y - y0
	TestFixtures.check(res, "height damp eases in from rest", rise > 0.0 and rise < 0.05 * gap, str(rise))
	var held: bool = cam.is_moving() and spy.held.has(MapCamera.TOKEN)
	TestFixtures.check(res, "camera holds the gate token while damping", held, str(spy.held))
	_steps(cam, 160)
	var y: float = cam.global_position.y - MapConst.CAM_HEIGHT / cam.zoom()
	TestFixtures.check(res, "height damp converges on the field", absf(y - goal) < 0.01, "%s vs %s" % [y, goal])
	TestFixtures.check(res, "token released once still", not cam.is_moving() and spy.held.is_empty(), str(spy.held))
	TestFixtures.check(res, "moving marks the gate dirty", spy.dirty > start, str(spy.dirty - start))
	var still: int = spy.dirty
	_steps(cam, 10)
	var quiet: bool = spy.dirty == still and spy.held.is_empty()
	TestFixtures.check(res, "a still camera stops marking dirty", quiet, str(spy.dirty - still))


static func _case_fly(res: Dictionary, cam: MapCamera) -> void:
	TestFixtures.check(res, "fly duration has a 0.6 s floor", is_equal_approx(MapCamera.fly_seconds(0.0), 0.6), "")
	TestFixtures.check(res, "fly duration is 0.5 + dist / 2500", is_equal_approx(MapCamera.fly_seconds(1250.0), 1.0), "")
	TestFixtures.check(res, "fly duration has a 1.6 s cap", is_equal_approx(MapCamera.fly_seconds(9000.0), 1.6), "")
	var e: float = MapEase.ease_in_out_cubic(0.25)
	TestFixtures.check(res, "easeInOutCubic shape", e == 0.0625 and MapEase.ease_in_out_cubic(0.5) == 0.5, str(e))
	var c: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	cam.set_target(c - FLY_SPAN)
	cam.fly_to(c + FLY_SPAN)
	_steps(cam, 13)
	TestFixtures.check(res, "fly is half way at half time", absf(cam.target().x - c.x) < 1.0, str(cam.target()))
	_steps(cam, 15)
	TestFixtures.check(res, "fly lands on the goal", cam.target() == c + FLY_SPAN, str(cam.target()))
	cam.fly_to(c - FLY_SPAN)
	cam.step(DT)
	var at: Vector2 = cam.target()
	cam.pan_by(Vector2.ZERO)
	_steps(cam, 10)
	TestFixtures.check(res, "a pan cancels the glide", cam.target() == at, str(cam.target()))
	cam.settle()
	_case_catch_up(res, cam)


#A long frame up to DT_MAX advances the glide as far as the short frames it spans; a longer one clamps to DT_MAX.
static func _case_catch_up(res: Dictionary, cam: MapCamera) -> void:
	var spots: Array[Vector2] = []
	var c: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	for dts: Array in [[0.1, 0.1], [0.05, 0.05, 0.05, 0.05], [1.0], [MapCamera.DT_MAX]]:
		cam.set_target(c - FLY_SPAN)
		cam.fly_to(c + FLY_SPAN)
		for dt: Variant in dts:
			cam.step(float(dt))
		spots.append(cam.target())
	cam.settle()
	TestFixtures.check(res, "two 0.1 s frames glide as far as four 0.05 s frames; a 1 s frame clamps to DT_MAX",
		MapCamera.DT_MAX >= 0.1 and spots[0].distance_to(spots[1]) < 0.01 and spots[2] == spots[3] and spots[2] != spots[0],
		"DT_MAX %.2f; targets %s" % [MapCamera.DT_MAX, spots])


static func _case_input(res: Dictionary, cam: MapCamera, input: MapCameraInput, spy: GateSpy) -> void:
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	var z: float = cam.zoom_target()
	var out: bool = input.handle(wheel) and cam.zoom_target() == z - MapConst.ZOOM_STEP
	TestFixtures.check(res, "wheel down zooms out one step", out, str(cam.zoom_target()))
	var press: InputEventMouseButton = _drag_ev(true)
	press.position = Vector2(MapConst.BAND_SIZE) * 0.5
	input.handle(press)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(10.0, 0.0)
	motion.position = press.position + motion.relative
	var x: float = cam.target().x
	TestFixtures.check(res, "drag right moves the target west", input.handle(motion) and cam.target().x < x, str(cam.target()))
	var held: bool = not cam.is_settled() and not spy.held.has(MapCamera.TOKEN)
	var d0: int = spy.dirty
	press.pressed = false
	input.handle(press)
	TestFixtures.check(res, "a held drag is unsettled without the gate token; release settles and marks dirty", held
		and cam.is_settled() and spy.dirty > d0 and not spy.held.has(MapCamera.TOKEN), "held %s dirty %d" % [held, spy.dirty - d0])
	press.pressed = true
	input.handle(press)
	cam.locked = true
	var at: Vector2 = cam.target()
	var used: bool = input.handle(motion) or input.handle(wheel)
	var kept: bool = cam.target() == at and cam.zoom_target() == z - MapConst.ZOOM_STEP
	TestFixtures.check(res, "locked camera ignores input", not used and kept, str(cam.target()))
	TestFixtures.check(res, "lock drops the drag", not input.is_dragging() and cam.is_settled(), "")
	cam.locked = false


#The gate leaves UPDATE_ALWAYS once the map is idle and puts it back off after the container wakes it on show.
static func _case_update_mode(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: Dictionary = _pin_settings()
	var view: MapView = MapTestFixtures.make_view(host)
	var vp: SubViewport = view.get_node_or_null("Container/Viewport") as SubViewport
	if vp == null:
		TestFixtures.check(res, "MapView has Container/Viewport", false, "")
		view.queue_free()
		_restore_settings(saved)
		return
	var live: bool = view.is_visible_in_tree() and not view.gate().is_locked()
	TestFixtures.check(res, "map view is shown with an unlocked gate", live, "frames open: %d" % GuiFrameStack.depth())
	if not live:
		view.queue_free()
		_restore_settings(saved)
		return
	var anim_on: bool = MapTestFixtures.anim_busy(view)
	TestFixtures.check(res, "fire clock idle in daylight", not anim_on, "clock token held at %d" % CampaignClock.minutes)
	await _settle_streams(host, view)
	await _watch(host, vp, 1.0)
	var busy: int = await _watch(host, vp, 0.5)
	var why: String = "%d frames ALWAYS, mode %d" % [busy, vp.render_target_update_mode]
	TestFixtures.check(res, "idle map leaves UPDATE_ALWAYS and stays off", busy == 0 and _idle_mode(vp), why)
	view.hide()
	await host.get_tree().process_frame
	view.show()
	var woke: bool = vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS
	await _watch(host, vp, 0.5)
	busy = await _watch(host, vp, 0.5)
	why = "woke %s, %d frames ALWAYS, mode %d" % [woke, busy, vp.render_target_update_mode]
	TestFixtures.check(res, "update mode survives a hide and show", woke and busy == 0 and _idle_mode(vp), why)
	await _case_frame_readout(res, host, view)
	await _case_chunk_budget(res, host, view)
	_case_click_glide(res, view)
	view.queue_free()
	_restore_settings(saved)


#The idle and streaming checks depend on every map setting, so the case pins them all and puts the saved values back.
static func _pin_settings() -> Dictionary:
	var saved: Dictionary = {
		"quality": GameSettings.map_quality, "water": GameSettings.map_water_quality,
		"light": GameSettings.map_light_quality, "particles": GameSettings.map_particles,
		"view": GameSettings.map_view_distance, "weather": GameSettings.map_weather}
	GameSettings.set_map_quality(GameSettings.MapQuality.MINIMAL, false)
	GameSettings.set_map_water_quality(GameSettings.MapQuality.MINIMAL, false)
	GameSettings.set_map_light_quality(GameSettings.LIGHT_QUALITY_DEFAULT, false)
	GameSettings.set_map_particles(GameSettings.PARTICLES_DEFAULT, false)
	GameSettings.set_map_view_distance(GameSettings.VIEW_DISTANCE_DEFAULT, false)
	GameSettings.set_map_weather(GameSettings.MapQuality.MINIMAL, false)
	return saved


static func _restore_settings(saved: Dictionary) -> void:
	GameSettings.set_map_quality(saved["quality"], false)
	GameSettings.set_map_water_quality(saved["water"], false)
	GameSettings.set_map_light_quality(saved["light"], false)
	GameSettings.set_map_particles(saved["particles"], false)
	GameSettings.set_map_view_distance(saved["view"], false)
	GameSettings.set_map_weather(saved["weather"], false)


#Jumps across the map under the default, a zero and an unbounded chunk add budget. A zero budget adds one chunk a
#frame over every layer and finishes the in-view chunks of all layers before any margin chunk; INF adds them all at once.
static func _case_chunk_budget(res: Dictionary, host: Node, view: MapView) -> void:
	var cam: MapCamera = view.camera()
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var west: Vector2 = play.position + play.size * Vector2(0.15, 0.2)
	var east: Vector2 = play.position + play.size * Vector2(0.85, 0.8)
	var first: Vector2 = west if cam.target().x > play.get_center().x else east
	var second: Vector2 = east if first == west else west
	await host.get_tree().process_frame
	var jump_run: PackedInt32Array = await _budget_jump(host, view, first, MapConst.CHUNK_ADD_BUDGET_MS)
	TestFixtures.check(res, "a jump across the map under the default add budget finishes streaming",
		jump_run[3] == 0 and jump_run[2] > 0, "most %d a frame over %d frames, %d still streaming" % [jump_run[0], jump_run[2], jump_run[3]])
	jump_run = await _budget_jump(host, view, second, 0.0)
	TestFixtures.check(res, "a zero add budget adds one chunk a frame and finishes streaming",
		jump_run[0] == 1 and jump_run[3] == 0, "most %d a frame over %d frames, %d still streaming" % [jump_run[0], jump_run[2], jump_run[3]])
	TestFixtures.check(res, "a zero add budget adds every in-view chunk before any margin chunk",
		jump_run[1] > 0 and jump_run[4] > 0 and jump_run[4] <= jump_run[1],
		"%d in view at the jump, cleared after %d frames" % [jump_run[1], jump_run[4]])
	jump_run = await _budget_jump(host, view, first, INF)
	TestFixtures.check(res, "an unbounded add budget adds every finished chunk in the first frame",
		jump_run[2] == 1 and jump_run[3] == 0, "%d frames, most %d a frame, %d still streaming" % [jump_run[2], jump_run[0], jump_run[3]])
	MapLayer.add_budget_ms = MapConst.CHUNK_ADD_BUDGET_MS


#Sets the budget, jumps the camera to p and steps frames until streaming ends. Returns the most adds in a frame,
#the in-view chunks waiting at the jump, the frames, the layers still streaming and the frame the view cleared.
static func _budget_jump(host: Node, view: MapView, p: Vector2, budget_ms: float) -> PackedInt32Array:
	MapLayer.add_budget_ms = budget_ms
	view.camera().set_target(p)
	view.camera().settle()
	var view_start: int = _in_view(view)
	var view_frame: int = 0
	var last: int = _resident(view)
	var most: int = 0
	var frames: int = 0
	while view.streaming() and frames < 600:
		await host.get_tree().process_frame
		frames += 1
		var now: int = _resident(view)
		most = maxi(most, now - last)
		last = now
		if view_frame == 0 and _in_view(view) == 0:
			view_frame = frames
	var left: int = 0
	for layer: MapLayer in view.layers():
		left += 1 if layer.streaming() else 0
	return PackedInt32Array([most, view_start, frames, left, view_frame])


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


#F9 builds the frame label on its first press and fills every field each frame; a second press hides it.
static func _case_frame_readout(res: Dictionary, host: Node, view: MapView) -> void:
	var readout: MapDebugReadout = MapDebugReadout.new(view, view.picker())
	var before: bool = readout.frame_label() == null
	var routed: bool = readout.press(MapDebugReadout.FRAME_KEY)
	var label: Label = readout.frame_label()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	var text: String = label.text if label != null else ""
	var fields: bool = true
	for key: String in ["frame ", " ms  worst ", "draw calls ", "chunks ", "instances ", "tick "]:
		fields = fields and text.contains(key)
	var shown: bool = label != null and label.visible and label.get_parent() == view
	readout.press(MapDebugReadout.FRAME_KEY)
	var hidden: bool = label != null and not label.visible
	if label != null:
		label.queue_free()
	TestFixtures.check(res, "F9 builds the frame label on first press, shows every field, and hides on a second press",
		before and routed and shown and fields and hidden, "text %s" % text.replace("\n", " | "))


static func _idle_mode(vp: SubViewport) -> bool:
	return vp.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED]


#Steps frames until no layer streams or fades chunks in, at most SETTLE_S, so the idle watch starts on a loaded map.
static func _settle_streams(host: Node, view: MapView) -> void:
	var end: int = Time.get_ticks_msec() + int(SETTLE_S * 1000.0)
	while Time.get_ticks_msec() < end:
		var busy: bool = false
		for layer: MapLayer in view.layers():
			busy = busy or layer.streaming() or layer.is_fading()
		if not busy:
			return
		await host.get_tree().process_frame


#Waits secs of frames and returns how many of them had the viewport on UPDATE_ALWAYS.
static func _watch(host: Node, vp: SubViewport, secs: float) -> int:
	var end: int = Time.get_ticks_msec() + int(secs * 1000.0)
	var busy: int = 0
	while Time.get_ticks_msec() < end:
		await host.get_tree().process_frame
		if vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			busy += 1
	return busy


#Held keys ramp to full speed, ease out, combine diagonally and ignore OS echo; a drag release flings within the cap.
static func _case_pan(res: Dictionary, cam: MapCamera, input: MapCameraInput, spy: GateSpy) -> void:
	var r: Rect2i = MapConst.PLAY_RECT
	var mid: Vector2 = Vector2(r.get_center())
	var west: Vector2 = Vector2(r.position.x + 100.0, mid.y)
	for _i: int in 8:
		cam.zoom_step(-1)
	_pan_reset(cam, input, mid)
	input.handle(_key_ev(KEY_RIGHT, true, false))
	input.handle(_key_ev(KEY_UP, true, false))
	_input_steps(input, 10)
	var d: Vector2 = cam.target() - mid
	var sp: float = sin(deg_to_rad(MapCamera.pitch_for(cam.zoom())))
	var even: bool = absf(absf(d.x) - absf(d.y) * sp) <= absf(d.x) * 0.01
	TestFixtures.check(res, "right and up held pan diagonally at equal screen speed", d.x > 0.0 and d.y < 0.0 and even, str(d))
	_pan_reset(cam, input, west)
	input.handle(_key_ev(KEY_RIGHT, true, false))
	var dx: PackedFloat32Array = _step_dx(cam, input, 21)
	var rising: bool = true
	for i: int in range(1, 20):
		rising = rising and dx[i] > dx[i - 1]
	TestFixtures.check(res, "held key speed ramps up over the first second", rising and dx[0] > 0.0, str(dx.slice(0, 4)))
	var full: float = MapCameraInput.key_speed_img(MapConst.ZOOM_MIN)
	var rate: float = dx[20] / DT
	var at_rate: bool = absf(rate - float(r.size.x) / 3.0) <= full * 0.02 and cam.zoom() == MapConst.ZOOM_MIN
	TestFixtures.check(res, "full key speed crosses the play rect in 3 s at zoom out", at_rate, "%.1f img px/s" % rate)
	TestFixtures.check(res, "a held key pan holds the gate token", spy.held.has(MapCamera.TOKEN), "")
	input.handle(_key_ev(KEY_RIGHT, false, false))
	var out: PackedFloat32Array = _step_dx(cam, input, 6)
	var easing: bool = out[0] < dx[20] and out[5] == 0.0
	for i: int in range(1, 6):
		easing = easing and (out[i] < out[i - 1] or out[i] == 0.0)
	TestFixtures.check(res, "key release eases out and stops within 0.3 s", easing, str(out))
	var tail: int = 0
	cam.step(DT)
	while cam.is_moving() and tail < roundi(TILT_TAIL_S / DT):
		cam.step(DT)
		tail += 1
	var rested: bool = cam.tilt_at(cam.target()) == MapCamera.edge_tilt(cam.target(), cam.zoom())
	var freed: bool = not spy.held.has(MapCamera.TOKEN) and not cam.is_moving() and rested
	TestFixtures.check(res, "stopped key pan releases the gate token once the tilt ease lands", freed,
		"%d more steps of %.2f s" % [tail, DT])
	_pan_reset(cam, input, mid)
	input.handle(_key_ev(KEY_RIGHT, true, false))
	var plain: float = _step_dx(cam, input, 4)[3]
	_pan_reset(cam, input, mid)
	input.handle(_key_ev(KEY_RIGHT, true, false))
	var echoed: float = 0.0
	var still: bool = true
	for _i: int in 4:
		var at: Vector2 = cam.target()
		input.handle(_key_ev(KEY_RIGHT, true, true))
		input.handle(_key_ev(KEY_RIGHT, true, true))
		still = still and cam.target() == at
		input.step(DT)
		echoed = cam.target().x - at.x
	var why: String = "%.3f vs %.3f" % [echoed, plain]
	TestFixtures.check(res, "key echo adds no displacement", still and is_equal_approx(echoed, plain), why)
	_case_fling(res, cam, input, mid)


#Runs from the PLAY_RECT west edge, so the stroke and a full fling fit inside it; tag ends each check label.
static func _case_fling(res: Dictionary, cam: MapCamera, input: MapCameraInput, mid: Vector2, tag: String = "") -> void:
	var west: Vector2 = Vector2(MapConst.PLAY_RECT.position.x + 100.0, mid.y)
	var cap: float = float(MapConst.PLAY_RECT.size.x) * MapCameraInput.FLING_MAX_FRAC
	var k: float = input.band_to_img(cam, Vector2.RIGHT).x
	_pan_reset(cam, input, west)
	_stroke(input, 3.0 * cap / MapCameraInput.FLING_TAU / k)
	var at: Vector2 = cam.target()
	var flung: bool = input.is_flinging()
	for _i: int in 400:
		if not input.is_flinging():
			break
		input.step(DT)
	var travel: float = cam.target().distance_to(at)
	var why: String = "travel %.1f, cap %.1f" % [travel, cap]
	TestFixtures.check(res, "hard drag release flings at most half and at least a quarter of the map" + tag, flung
		and travel <= cap + 0.5 and travel >= cap * 0.5, why)
	_pan_reset(cam, input, west)
	_stroke(input, MapCameraInput.FLING_MIN * 0.5 / k)
	TestFixtures.check(res, "slow drag release does not fling" + tag, not input.is_flinging(), "")
	_pan_reset(cam, input, west)
	_stroke(input, 3.0 * cap / MapCameraInput.FLING_TAU / k)
	_input_steps(input, 3)
	input.handle(_drag_ev(true))
	at = cam.target()
	input.step(DT)
	var stopped: bool = not input.is_flinging() and cam.target() == at
	input.handle(_drag_ev(false))
	TestFixtures.check(res, "a mouse press stops a fling" + tag, stopped and not input.is_flinging(),
		str(cam.target() - at))
	_pan_reset(cam, input, west)
	input.handle(_key_ev(KEY_DOWN, true, false))
	_input_steps(input, 3)
	_stroke(input, 3.0 * cap / MapCameraInput.FLING_TAU / k)
	var both: bool = input.is_flinging() and input.key_ramp() > 0.0
	cam.locked = true
	input.step(DT)
	at = cam.target()
	input.step(DT)
	var idle: bool = both and not input.is_flinging() and input.key_ramp() == 0.0 and cam.target() == at
	TestFixtures.check(res, "a locked camera stops the fling and the key ramp" + tag, idle, "both %s" % both)
	cam.locked = false
	_pan_reset(cam, input, Vector2(MapConst.PLAY_RECT.get_center()))


#Presses the drag button at the view centre and moves it left by band_px_s band px/s over two steps, then releases.
static func _stroke(input: MapCameraInput, band_px_s: float) -> void:
	var pos: Vector2 = input._view_rect().get_center()
	var press: InputEventMouseButton = _drag_ev(true)
	press.position = pos
	input.handle(press)
	input.step(DT)
	for _i: int in 2:
		var mm: InputEventMouseMotion = InputEventMouseMotion.new()
		mm.relative = Vector2(-band_px_s * DT, 0.0)
		pos += mm.relative
		mm.position = pos
		input.handle(mm)
		input.step(DT)
	var up: InputEventMouseButton = _drag_ev(false)
	up.position = pos
	input.handle(up)


#A lock drops held keys, ramp and fling; the camera then settles at p with the gate token released.
static func _pan_reset(cam: MapCamera, input: MapCameraInput, p: Vector2) -> void:
	cam.locked = true
	input.step(DT)
	cam.locked = false
	cam.set_target(p)
	cam.settle()
	cam.step(DT)


static func _step_dx(cam: MapCamera, input: MapCameraInput, n: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for _i: int in n:
		var x: float = cam.target().x
		input.step(DT)
		out.append(cam.target().x - x)
	return out


static func _input_steps(input: MapCameraInput, n: int) -> void:
	for _i: int in n:
		input.step(DT)


static func _key_ev(code: Key, pressed: bool, echo: bool) -> InputEventKey:
	var e: InputEventKey = InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	e.echo = echo
	return e


static func _drag_ev(pressed: bool) -> InputEventMouseButton:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = MapCameraInput.DRAG_BUTTON
	e.pressed = pressed
	return e


#A drag stroke from HOLD_FROM toward HOLD_TO, then the cursor at rest, keeps the grabbed point under the cursor every
#frame while the height damp moves the eye, on the baked cam_field and on a steep field; a wheel notch mid drag only zooms.
#The screen point of the grabbed ground is checked against the cursor apart from the hold's own plane hit, and the grab
#must not be taken again during the stroke. Needs the bake and a mounted view; tag ends each check label.
static func _case_drag_hold(res: Dictionary, cam: MapCamera, input: MapCameraInput, picker: MapPicker,
		tag: String) -> void:
	var was_zoom: float = cam.zoom_target()
	var was_field: Image = cam.field
	cam.field = MapData.cam_field()
	cam.start_zoom = MapConst.ZOOM_DEFAULT
	var top: float = cam.ground_y(HOLD_FROM)
	var s: Dictionary = _hold_stroke(cam, input, picker)
	TestFixtures.check(res,
		"a drag toward the lower ground keeps the grabbed point within 1 px of the cursor every frame" + tag,
		_held(s) and float(s["drop"]) > HOLD_DROP_BAKED, _hold_text(s))
	cam.field = _steep_field(top, HOLD_DROP_STEEP)
	s = _hold_stroke(cam, input, picker)
	TestFixtures.check(res,
		"a drag over ground that falls 50 units or more keeps the grabbed point under the cursor" + tag,
		_held(s) and float(s["drop"]) >= HOLD_DROP_STEEP_MIN, _hold_text(s))
	cam.field = MapData.cam_field()
	_pan_reset(cam, input, HOLD_FROM)
	var spot: Vector2 = Vector2(MapConst.RENDER_SIZE) * HOLD_SPOT
	var grab_y: float = picker.surface_y(picker.band_to_img(spot))
	var press: InputEventMouseButton = _drag_ev(true)
	press.position = spot
	input.handle(press)
	var grab: Vector2 = input.grab_point()
	var z0: float = cam.zoom_target()
	input.handle(_wheel_ev(spot))
	var plain: bool = not cam.is_aiming() and not input.is_warping() and cam.zoom_target() == z0 + MapConst.ZOOM_STEP
	var worst: Vector3 = _hold_frames(cam, input, spot, spot, MapSpace.img_to_world(grab, grab_y))
	var kept: bool = input.grab_point() == grab
	press.pressed = false
	input.handle(press)
	TestFixtures.check(res,
		"a wheel notch during a held drag zooms with no aim or warp and the grab stays under the cursor" + tag,
		plain and kept and worst.x <= HOLD_SLIP_PX and worst.y <= HOLD_SCREEN_PX and cam.zoom() == z0 + MapConst.ZOOM_STEP,
		"plain %s kept %s worst %.4f px screen %.4f px zoom %.3f grab %s" % [plain, kept, worst.x, worst.y, cam.zoom(), grab])
	cam.field = was_field
	cam.start_zoom = was_zoom
	_pan_reset(cam, input, Vector2(MapConst.PLAY_RECT.get_center()))


#Presses at the band centre over HOLD_FROM, strokes the cursor to the start screen point of HOLD_TO mirrored through
#HOLD_FROM, rests and releases. Returns the grab, the worst plane slip and screen gap, whether the grab was kept, the
#target and the ground fall under it.
static func _hold_stroke(cam: MapCamera, input: MapCameraInput, picker: MapPicker) -> Dictionary:
	_pan_reset(cam, input, HOLD_FROM)
	var centre: Vector2 = Vector2(MapConst.RENDER_SIZE) * 0.5
	var mirror: Vector2 = HOLD_FROM * 2.0 - HOLD_TO
	var end: Vector2 = cam.unproject_position(MapSpace.img_to_world(mirror, cam.ground_y(mirror)))
	var y0: float = cam.ground_y(HOLD_FROM)
	var grab_y: float = picker.surface_y(picker.band_to_img(centre))
	var press: InputEventMouseButton = _drag_ev(true)
	press.position = centre
	input.handle(press)
	var grab: Vector2 = input.grab_point()
	var worst: Vector3 = _hold_frames(cam, input, centre, end, MapSpace.img_to_world(grab, grab_y))
	var out: Dictionary = {"grab": grab, "slip": worst.x, "gap": worst.y, "frame": int(worst.z),
		"kept": input.grab_point() == grab, "target": cam.target(), "drop": y0 - cam.ground_y(cam.target())}
	press.pressed = false
	press.position = end
	input.handle(press)
	return out


static func _held(s: Dictionary) -> bool:
	return (s["grab"] as Vector2).distance_to(HOLD_FROM) < HOLD_GRAB_PX and bool(s["kept"]) \
		and float(s["slip"]) <= HOLD_SLIP_PX and float(s["gap"]) <= HOLD_SCREEN_PX \
		and (s["target"] as Vector2).y < HOLD_FROM.y - HOLD_TRAVEL_PX


static func _hold_text(s: Dictionary) -> String:
	return "grab %s kept %s worst %.4f px at frame %d screen %.4f px target %s ground drop %.1f" % [s["grab"], s["kept"],
		s["slip"], s["frame"], s["gap"], s["target"], s["drop"]]


#One column cam field whose ground falls drop world units from top between HOLD_FROM.y and HOLD_TO.y, flat past both.
static func _steep_field(top: float, drop: float) -> Image:
	var rows: int = MapConst.IMG_H / MapConst.GRID
	var img: Image = Image.create_empty(1, rows, false, Image.FORMAT_RF)
	for r: int in rows:
		var t: float = clampf((HOLD_FROM.y - float(r * MapConst.GRID)) / (HOLD_FROM.y - HOLD_TO.y), 0.0, 1.0)
		img.set_pixel(0, r, Color((top - drop * t) / MapConst.HEIGHT_SCALE, 0.0, 0.0))
	return img


#Steps HOLD_FRAMES with the cursor moving from a to b, then HOLD_REST_FRAMES at rest. Returns the largest drag slip on
#the grab plane, the largest band px from the cursor to the screen point of the grabbed world point w, and the frame of
#the largest slip.
static func _hold_frames(cam: MapCamera, input: MapCameraInput, a: Vector2, b: Vector2, w: Vector3) -> Vector3:
	var worst: Vector3 = Vector3(0.0, 0.0, -1.0)
	var at: Vector2 = a
	for i: int in HOLD_FRAMES + HOLD_REST_FRAMES:
		cam.step(AIM_DT)
		if i < HOLD_FRAMES:
			var mm: InputEventMouseMotion = InputEventMouseMotion.new()
			mm.position = a.lerp(b, float(i + 1) / float(HOLD_FRAMES))
			mm.relative = mm.position - at
			at = mm.position
			input.handle(mm)
		input.step(AIM_DT)
		var slip: float = input.drag_slip()
		if not (slip <= worst.x):
			worst = Vector3(slip, worst.y, float(i))
		var sp: Variant = MapCurve.screen_point(cam, w)
		var gap: float = (sp as Vector2).distance_to(at) if sp != null else INF
		if not (gap <= worst.y):
			worst.y = gap
	return worst


#At each of MOUNT_SCALES the input view rect is the band rect the container covers, a fixed drag pans as far as at
#scale 1, and the fling and, with the bake, the drag hold cases pass.
static func _case_mounts(res: Dictionary, cam: MapCamera, input: MapCameraInput, vp: SubViewport) -> void:
	var baked: bool = MapTestFixtures.require_baked(res, "terrain/index.tres")
	var base: Vector2 = Vector2.ZERO
	for f: float in MOUNT_SCALES:
		var tag: String = " (container %.1fx the render size at scale 1/%.1f)" % [f, f]
		var rect: Control = _mount_view(vp, f)
		var view: Rect2 = input._view_rect()
		TestFixtures.check(res, "the drag view rect is the band rect the container covers" + tag,
			view.is_equal_approx(Rect2(Vector2.ZERO, Vector2(MapConst.RENDER_SIZE))), str(view))
		var pan: Vector2 = _pan_travel(cam, input)
		if f == 1.0:
			base = pan
		TestFixtures.check(res, "a %.0f band px drag pans the target east as far as at scale 1%s" % [MOUNT_PAN_PX, tag],
			pan.x > 0.0 and pan.distance_to(base) <= MOUNT_PAN_TOL, "travel %s, at scale 1 %s" % [pan, base])
		_case_fling(res, cam, input, Vector2(MapConst.PLAY_RECT.get_center()), tag)
		if baked:
			var picker: PickerStub = _mount_picker(cam, vp)
			_case_drag_hold(res, cam, input, picker, "" if f == 1.0 else tag)
			_unmount(vp, picker)
		_unmount(vp, rect)


#Target travel of a held drag whose cursor moves MOUNT_PAN_PX band px left from the view centre in one motion, at the
#PLAY_RECT centre; the camera is put back there after the release.
static func _pan_travel(cam: MapCamera, input: MapCameraInput) -> Vector2:
	var mid: Vector2 = Vector2(MapConst.PLAY_RECT.get_center())
	_pan_reset(cam, input, mid)
	var press: InputEventMouseButton = _drag_ev(true)
	press.position = input._view_rect().get_center()
	input.handle(press)
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.relative = Vector2(-MOUNT_PAN_PX, 0.0)
	mm.position = press.position + mm.relative
	input.handle(mm)
	var d: Vector2 = cam.target() - mid
	press.pressed = false
	press.position = mm.position
	input.handle(press)
	_pan_reset(cam, input, mid)
	return d


#A view rect Control f times the render size scaled by 1 / f, so it covers the render size in band px at every f and
#the picker and the input read band px alike.
static func _mount_view(vp: SubViewport, f: float) -> Control:
	var rect: Control = Control.new()
	rect.name = "Container"
	rect.size = Vector2(MapConst.RENDER_SIZE) * f
	rect.scale = Vector2.ONE / f
	vp.add_child(rect)
	return rect


#A picker over the baked levels.
static func _mount_picker(cam: MapCamera, vp: SubViewport) -> PickerStub:
	var picker: PickerStub = PickerStub.new()
	picker.name = "Picker"
	picker.camera = cam
	picker.levels = MapData.block_level()
	vp.add_child(picker)
	return picker


static func _unmount(vp: SubViewport, n: Node) -> void:
	vp.remove_child(n)
	n.free()


#A click on nation ground emits its nation and glides the camera to the clicked point, a click with no mask under it
#(water or unclaimed ground) glides with no click, and a click on a mask above nations emits clicked and stays.
static func _case_click_glide(res: Dictionary, view: MapView) -> void:
	var cam: MapCamera = view.camera()
	var picker: MapPicker = view.picker()
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()
	var spot: Vector2 = Vector2(-1.0, -1.0)
	var img: Vector2 = Vector2(-1.0, -1.0)
	var nation: int = 0
	for f: Vector2 in CLICK_SPOTS:
		var hit: Dictionary = picker.pick(view.size * f)
		if int(hit["kind"]) == MapGroupState.Kind.NATION and int(hit["id"]) != 0:
			spot = view.size * f
			img = hit["img"]
			nation = int(hit["id"])
			break
	var clicks: Array[Vector2i] = []
	var on_click: Callable = func(kind: int, id: int) -> void: clicks.append(Vector2i(kind, id))
	view.clicked.connect(on_click)
	var from: Vector2 = cam.target()
	_click(view, spot)
	var flying: bool = cam.is_flying()
	cam.settle()
	var emitted: bool = clicks.size() == 1 and clicks[0] == Vector2i(MapGroupState.Kind.NATION, nation)
	TestFixtures.check(res, "a click on nation ground emits its nation and glides the camera to the clicked point",
		spot.x >= 0.0 and emitted and flying and cam.target() == MapCamera.clamp_img(img)
		and from.distance_to(img) > CLICK_GLIDE_MIN_PX,
		"spot %s img %s clicks %s from %s target %s" % [spot, img, clicks, from, cam.target()])
	picker.register_mask(MapGroupState.Kind.NATION, _click_mask(0), 0)
	cam.set_target(from)
	cam.settle()
	clicks.clear()
	var miss: Dictionary = picker.pick(spot)
	_click(view, spot)
	flying = cam.is_flying()
	cam.settle()
	picker.register_mask(MapGroupState.Kind.NATION, MapData.block_nation(), 0)
	var miss_img: Vector2 = miss["img"]
	TestFixtures.check(res, "a click on the map with no mask under it glides to the clicked point and emits nothing",
		int(miss["id"]) == 0 and miss_img.x >= 0.0 and clicks.is_empty() and flying
		and cam.target() == MapCamera.clamp_img(miss_img) and from.distance_to(miss_img) > CLICK_GLIDE_MIN_PX,
		"miss %s clicks %s target %s" % [miss, clicks, cam.target()])
	picker.register_mask(MapGroupState.Kind.POI, _click_mask(CLICK_MASK_ID), MapConst.SETTLE_HIT_PRIORITY + 1)
	clicks.clear()
	var at: Vector2 = cam.target()
	_click(view, spot)
	var still: bool = not cam.is_flying() and cam.target() == at
	picker.register_mask(MapGroupState.Kind.POI, null, 0)
	view.clicked.disconnect(on_click)
	TestFixtures.check(res, "a click on a mask hit emits clicked and does not glide",
		clicks.has(Vector2i(MapGroupState.Kind.POI, CLICK_MASK_ID)) and still, "clicks %s still %s" % [clicks, still])


static func _click(view: MapView, at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var e: InputEventMouseButton = _drag_ev(pressed)
		e.position = at
		view._gui_input(e)


#One texel covering the whole image with id.
static func _click_mask(id: int) -> Image:
	var img: Image = Image.create_empty(1, 1, false, Image.FORMAT_R8)
	img.set_pixel(0, 0, Color8(id, 0, 0))
	return img
