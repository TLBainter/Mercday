class_name MapCameraInput extends Node
#Turns drag, wheel and key input from MapView._gui_input into MapCamera pan and zoom; the wheel zooms toward the cursor.
#During a wheel aim the cursor rides to the band centre with the camera; mouse motion of its own or a click stops it.
#Held pan keys ramp a pan speed up and down; a fast drag release flings the map; step drives both per frame.
#A held drag keeps the ground grabbed at the press under the cursor every frame, also while the height damp moves the eye.
#Ignored while the camera is locked; a lock drops any drag, held key and fling.

const DRAG_BUTTON: MouseButton = MOUSE_BUTTON_LEFT
const KEY_PAN: Dictionary = {KEY_LEFT: Vector2.LEFT, KEY_A: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_D: Vector2.RIGHT,
	KEY_UP: Vector2.UP, KEY_W: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_S: Vector2.DOWN}
const KEY_ZOOM: Dictionary = {KEY_EQUAL: 1, KEY_KP_ADD: 1, KEY_MINUS: -1, KEY_KP_SUBTRACT: -1}
#Wheel delta px one full notch (factor 1.0) adds; matches a browser pixel-mode notch.
const WHEEL_NOTCH_PX: float = 100.0
#Seconds from key press to full speed and from release to stop; full speed crosses PLAY_RECT in KEY_CROSS_S at ZOOM_MIN.
const KEY_RAMP_UP: float = 1.0
const KEY_RAMP_DOWN: float = 0.25
const KEY_CROSS_S: float = 3.0
#Drag release: stroke velocity over the last FLING_WINDOW s; flings above FLING_MIN img px/s, stops under FLING_STOP.
const FLING_WINDOW: float = 0.1
const FLING_MIN: float = 200.0
const FLING_STOP: float = 5.0
#Exponential decay time constant (speed is near zero after about 1 s); total travel is v0 * FLING_TAU.
const FLING_TAU: float = 0.35
const FLING_MAX_FRAC: float = 0.5
#Band px a mouse motion may land from the warped cursor point and still count as the warp's own motion.
const WARP_SLOP: float = 2.0
#Pans per drag hold and the image px slip under which the hold leaves the target.
const GRAB_PASSES: int = 3
const GRAB_EPS: float = 0.01

@export var camera_path: NodePath = NodePath("../Container/Viewport/World/Camera")
@export var container_path: NodePath = NodePath("../Container")
@export var picker_path: NodePath = NodePath("../Picker")

var _dragging: bool = false
#World y of the plane through the ground grabbed at the drag press.
var _grab_y: float = 0.0
#Image px grabbed on that plane (INF when the press ray missed it) and the band px of the drag cursor.
var _grab_img: Vector2 = Vector2(INF, INF)
var _drag_at: Vector2 = Vector2.ZERO
var _wheel_acc: float = 0.0
var _held: Dictionary = {}
#Key ramp in 0..1 and the last nonzero held direction, kept while easing out.
var _ramp: float = 0.0
var _key_dir: Vector2 = Vector2.ZERO
var _fling_v: Vector2 = Vector2.ZERO
#Drag img delta since the last step, and per-step (dt, dx, dy) samples covering the last FLING_WINDOW s.
var _drag_acc: Vector2 = Vector2.ZERO
var _samples: Array[Vector3] = []
var _moving: bool = false
#Cursor warp in band px: from the wheel point toward the band centre by the camera aim progress; expect is the last warp
#and prev the one before it, since the motion a warp sends can arrive a frame late.
var _warp_from: Vector2 = Vector2.ZERO
var _warp_expect: Vector2 = Vector2.ZERO
var _warp_prev: Vector2 = Vector2.ZERO
var _warping: bool = false


#Steps before the camera, so the camera's own step sends one moved signal for the frame.
func _ready() -> void:
	process_priority = -1
	set_process(false)


func _process(delta: float) -> void:
	step(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()


#Returns true when the event moved or zoomed the camera or started or ended a drag.
func handle(event: InputEvent) -> bool:
	var cam: MapCamera = _cam()
	if cam == null or cam.locked:
		_dragging = false
		if cam != null:
			cam.set_dragging(false)
		_wheel_acc = 0.0
		_held.clear()
		_stop_all(cam)
		return false
	if event is InputEventMouseButton:
		return _button(cam, event as InputEventMouseButton)
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _warping and mm.position.distance_to(_warp_expect) > WARP_SLOP \
				and mm.position.distance_to(_warp_prev) > WARP_SLOP:
			_warping = false
		if not _dragging:
			return false
		_drag_to(cam, mm.position)
		return true
	if event is InputEventKey:
		return _key(cam, event as InputEventKey)
	return false


#Advances the drag hold, the key ramp, the fling and the drag velocity samples by delta seconds; a lock or a glide stops
#them. A glide or wheel aim under a held drag regrabs the ground under the cursor until a motion pans and cancels it.
func step(delta: float) -> void:
	var cam: MapCamera = _cam()
	if cam == null or cam.locked:
		_held.clear()
		_stop_all(cam)
		return
	if cam.is_flying():
		if _dragging:
			_regrab(cam)
		_stop_all(cam)
		set_process(_dragging or not _held.is_empty())
		return
	var dt: float = minf(MapCamera.DT_MAX, delta)
	if _dragging:
		if cam.is_aiming():
			_regrab(cam)
		else:
			_hold_grab(cam, true)
		_samples.append(Vector3(dt, _drag_acc.x, _drag_acc.y))
		_drag_acc = Vector2.ZERO
		while _samples.size() > 1 and _sample_span() - _samples[0].x >= FLING_WINDOW:
			_samples.pop_front()
	var dir: Vector2 = held_dir()
	if dir != Vector2.ZERO:
		_key_dir = dir
		_ramp = minf(1.0, _ramp + dt / KEY_RAMP_UP)
	else:
		_ramp = maxf(0.0, _ramp - dt / KEY_RAMP_DOWN)
	#ease_in_out_cubic on both the rise and the fall: a soft start at press and a soft stop at release.
	if _ramp > 0.0:
		cam.pan_by(band_to_img(cam, _key_dir * key_speed_band(cam) * MapEase.ease_in_out_cubic(_ramp) * dt), true)
	if _fling_v != Vector2.ZERO:
		var decay: float = exp(-dt / FLING_TAU)
		cam.pan_by(_fling_v * FLING_TAU * (1.0 - decay), true)
		_fling_v *= decay
		if _fling_v.length() < FLING_STOP:
			_fling_v = Vector2.ZERO
	_set_moving(cam, _ramp > 0.0 or _fling_v != Vector2.ZERO)
	if _warping:
		_warp(cam)
	set_process(_moving or _dragging or _warping or not _held.is_empty())


func is_dragging() -> bool:
	return _dragging


#Image px of the ground grabbed by the held drag; INF when the press missed the ground plane.
func grab_point() -> Vector2:
	return _grab_img


#Image px from the grabbed point to the cursor ray hit on its plane at the current pose; INF with no grab.
func drag_slip() -> float:
	var cam: MapCamera = _cam()
	if cam == null or not _grab_img.is_finite():
		return INF
	var hit: Vector2 = _plane_hit(cam, _drag_at)
	return _grab_img.distance_to(hit) if hit.is_finite() else INF


func is_warping() -> bool:
	return _warping


#Band px of the last cursor warp; tests read it since warp_mouse does nothing headless.
func warp_expect() -> Vector2:
	return _warp_expect


func is_flinging() -> bool:
	return _fling_v != Vector2.ZERO


func key_ramp() -> float:
	return _ramp


#Normalized sum of the held pan key directions; zero when none are held or opposite keys cancel.
func held_dir() -> Vector2:
	var s: Vector2 = Vector2.ZERO
	for k: Variant in _held.keys():
		s += KEY_PAN[k] as Vector2
	return s.normalized()


#Full key speed in img px/s along x at zoom z: PLAY_RECT width per KEY_CROSS_S at ZOOM_MIN, inverse in zoom.
static func key_speed_img(z: float) -> float:
	return float(MapConst.PLAY_RECT.size.x) / KEY_CROSS_S * MapConst.ZOOM_MIN / z


#Full key speed in band px/s; the same at every zoom, so the apparent screen speed is constant.
func key_speed_band(cam: MapCamera) -> float:
	return key_speed_img(cam.zoom()) / band_to_img(cam, Vector2.RIGHT).x


#Fling start velocity for a release stroke velocity v; zero below FLING_MIN, capped to FLING_MAX_FRAC of the map width.
static func fling_start(v: Vector2) -> Vector2:
	if v.length() < FLING_MIN:
		return Vector2.ZERO
	return v.limit_length(float(MapConst.PLAY_RECT.size.x) * FLING_MAX_FRAC / FLING_TAU)


#Image px the ground moves at the target per band px of pointer travel; scales with zoom. Used for key pans.
func band_to_img(cam: MapCamera, d: Vector2) -> Vector2:
	var p: float = deg_to_rad(MapCamera.pitch_for(cam.zoom()))
	var dist: float = MapConst.CAM_HEIGHT / cam.zoom() / sin(p)
	var k: float = 2.0 * dist * tan(deg_to_rad(MapConst.CAM_FOV) * 0.5) / _view_rect().size.y / MapConst.WORLD_PER_PX
	return Vector2(d.x * k, d.y * k / sin(p))


#Any mouse press stops a fling, and any but the zoom wheel stops the cursor warp; the drag button also drops the key ramp.
#A drag release starts a fling.
func _button(cam: MapCamera, mb: InputEventMouseButton) -> bool:
	if mb.pressed:
		_fling_v = Vector2.ZERO
		if mb.button_index != MOUSE_BUTTON_WHEEL_UP and mb.button_index != MOUSE_BUTTON_WHEEL_DOWN:
			_warping = false
	if mb.button_index == DRAG_BUTTON:
		if mb.pressed:
			_ramp = 0.0
			_samples.clear()
			_drag_acc = Vector2.ZERO
			_grab_y = _grab_height(cam, mb.position)
			_drag_at = mb.position
			_grab_img = _plane_hit(cam, mb.position)
		elif _dragging:
			_fling_v = fling_start(_stroke_velocity())
			_samples.clear()
			_drag_acc = Vector2.ZERO
		_dragging = mb.pressed
		cam.set_dragging(_dragging)
		_set_moving(cam, _ramp > 0.0 or _fling_v != Vector2.ZERO)
		set_process(true)
		return true
	if not mb.pressed:
		return false
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_wheel(cam, 1, mb.factor, mb.position)
		return true
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_wheel(cam, -1, mb.factor, mb.position)
		return true
	return false


#Sums wheel delta so a smooth-scroll gesture zooms one step per WHEEL_STEP_ACCUM px; factor 0 means a whole notch.
#Each step eases the target toward the picked ground under band_px and starts the cursor warp from band_px; off the map
#or with no picker the target stays. During a held drag the step only zooms and the drag hold keeps the grab in place.
func _wheel(cam: MapCamera, dir: int, factor: float, band_px: Vector2) -> void:
	var f: float = factor if factor > 0.0 else 1.0
	_wheel_acc += float(dir) * f * WHEEL_NOTCH_PX
	if absf(_wheel_acc) < MapConst.WHEEL_STEP_ACCUM:
		return
	var dz: int = 1 if _wheel_acc > 0.0 else -1
	_wheel_acc = 0.0
	if _dragging:
		cam.zoom_step(dz)
		return
	var picker: MapPicker = _picker()
	var img: Vector2 = picker.band_to_img(band_px) if picker != null else Vector2(-1.0, -1.0)
	if img.x >= 0.0:
		if not cam.zoom_toward(dz, img):
			return
		_warp_from = band_px
		_warp_expect = band_px
		_warp_prev = band_px
		_warping = true
		set_process(true)
	else:
		cam.zoom_step(dz)


#Moves the cursor from the wheel point toward the band centre by the camera aim progress; ends on the centre when the
#aim lands. No warp without a Control host in the tree.
func _warp(cam: MapCamera) -> void:
	_warp_prev = _warp_expect
	_warp_expect = _warp_from.lerp(_band_centre(), cam.aim_progress())
	if not cam.is_aiming():
		_warping = false
	var host: Control = get_parent() as Control
	if host != null and host.is_inside_tree() and host.get_viewport() != null:
		host.get_viewport().warp_mouse(host.get_global_transform_with_canvas() * _warp_expect)


#Centre of the band Control that routes input here; the default band size without one.
func _band_centre() -> Vector2:
	var host: Control = get_parent() as Control
	if host != null and host.size.x > 0.0 and host.size.y > 0.0:
		return host.size * 0.5
	return Vector2(MapConst.BAND_SIZE) * 0.5


#Pan keys only mark held state (OS key echo is ignored); step moves the camera. A pan key press stops a fling, glide
#or cursor warp.
func _key(cam: MapCamera, key: InputEventKey) -> bool:
	if KEY_PAN.has(key.keycode):
		if not key.pressed:
			_held.erase(key.keycode)
		elif not key.echo:
			_held[key.keycode] = true
			_fling_v = Vector2.ZERO
			_warping = false
			if cam.is_flying():
				cam.set_target(cam.target())
			set_process(true)
		return true
	if KEY_ZOOM.has(key.keycode) and key.pressed and not key.echo:
		cam.zoom_step(int(KEY_ZOOM[key.keycode]))
		return true
	return false


#Img px/s of the drag over the sampled steps plus any motion since the last step; zero with no sampled time.
func _stroke_velocity() -> Vector2:
	var span: float = _sample_span()
	if span <= 0.0:
		return Vector2.ZERO
	var sum: Vector2 = _drag_acc
	for s: Vector3 in _samples:
		sum += Vector2(s.y, s.z)
	return sum / span


func _sample_span() -> float:
	var t: float = 0.0
	for s: Vector3 in _samples:
		t += s.x
	return t


func _stop_all(cam: MapCamera) -> void:
	_ramp = 0.0
	_fling_v = Vector2.ZERO
	_samples.clear()
	_drag_acc = Vector2.ZERO
	_warping = false
	_set_moving(cam, false)


#Holds the camera gate token while the key ramp or a fling moves the camera; a held drag only reports set_dragging.
func _set_moving(cam: MapCamera, v: bool) -> void:
	if v == _moving:
		return
	_moving = v
	if cam != null:
		cam.set_input_moving(v)


func _cam() -> MapCamera:
	return get_node_or_null(camera_path) as MapCamera


#Moves the drag cursor to band_px. A grab is held under it; with no grab the target pans by the band px travel and
#grabs the ground once the cursor ray meets the plane.
func _drag_to(cam: MapCamera, band_px: Vector2) -> void:
	var from: Vector2 = _drag_at
	_drag_at = band_px
	if _grab_img.is_finite():
		_drag_acc += _hold_grab(cam)
		return
	var d: Vector2 = -band_to_img(cam, band_px - from)
	_drag_acc += d
	cam.pan_by(d)
	_regrab(cam)


#Moves the target until the cursor ray meets the grab plane on the grabbed point, each pass at the pose of the target so
#far, then sets it once. A pan the clamp cuts short regrabs the ground under the cursor, so a clamped target stays put.
#Returns the target travel. in_step passes through to set_target.
func _hold_grab(cam: MapCamera, in_step: bool = false) -> Vector2:
	var start: Vector2 = cam.target()
	var t: Vector2 = start
	var pose: Transform3D = cam.transform
	var c: Vector2 = MapCurve.center
	var moved: bool = false
	var cut: bool = false
	for _i: int in GRAB_PASSES:
		var hit: Vector2 = _pose_hit(pose, c, _drag_at)
		if not hit.is_finite():
			break
		var d: Vector2 = _grab_img - hit
		if d.length() < GRAB_EPS:
			break
		var next: Vector2 = t + d
		t = MapCamera.clamp_img(next)
		moved = true
		if t != next:
			cut = true
			break
		pose = cam.pose_at(t)
		var look: Vector3 = MapSpace.img_to_world(t, 0.0)
		c = Vector2(look.x, look.z)
	if moved:
		cam.set_target(t, in_step)
	if cut:
		_regrab(cam)
	return cam.target() - start


func _regrab(cam: MapCamera) -> void:
	_grab_img = _plane_hit(cam, _drag_at)


#Image px where the cursor ray at band_px meets the bent ground of height _grab_y; INF when it passes the horizon.
func _plane_hit(cam: MapCamera, band_px: Vector2) -> Vector2:
	return _pose_hit(cam.transform, MapCurve.center, band_px)


#_plane_hit from camera pose t with the bend centred on world xz c.
func _pose_hit(t: Transform3D, c: Vector2, band_px: Vector2) -> Vector2:
	var rect: Rect2 = _view_rect()
	var f: Vector2 = (band_px - rect.position) / rect.size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * rect.size.x / rect.size.y
	var d: Vector3 = MapCamera.view_ray(t.basis, (f.x * 2.0 - 1.0) * tx, (1.0 - f.y * 2.0) * ty)
	var hit: Variant = MapCurve.ray_hit_about(t.origin, d, _grab_y, c)
	return hit as Vector2 if hit != null else Vector2(INF, INF)


#Ground height under the cursor from the picker; the camera look height when no picker is present.
func _grab_height(cam: MapCamera, band_px: Vector2) -> float:
	var look_y: float = cam.transform.origin.y - MapConst.CAM_HEIGHT / cam.zoom()
	var picker: MapPicker = _picker()
	if picker == null:
		return look_y
	var img: Vector2 = picker.band_to_img(band_px)
	return look_y if img.x < 0.0 else picker.surface_y(img)


func _picker() -> MapPicker:
	return get_node_or_null(picker_path) as MapPicker if not picker_path.is_empty() else null


#Band px rect the 3D view fills: the viewport container at its scale, else the full band.
func _view_rect() -> Rect2:
	var c: Control = get_node_or_null(container_path) as Control if not container_path.is_empty() else null
	if c != null and c.size.x > 0.0 and c.size.y > 0.0:
		return Rect2(c.position, c.size * c.scale)
	return Rect2(Vector2.ZERO, Vector2(MapConst.BAND_SIZE.x, _band_height()))


func _band_height() -> float:
	var host: Control = get_parent() as Control
	if host != null and host.size.y > 0.0:
		return host.size.y
	return float(MapConst.BAND_SIZE.y)
