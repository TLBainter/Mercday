class_name MapCameraInput extends Node
#Turns drag, wheel and key input routed from MapView._gui_input into MapCamera pan and zoom calls.
#Held pan keys ramp a pan speed up and down; a fast drag release flings the map; step drives both per frame.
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

@export var camera_path: NodePath = NodePath("../Container/Viewport/World/Camera")
@export var container_path: NodePath = NodePath("../Container")
@export var picker_path: NodePath = NodePath("../Picker")

var _dragging: bool = false
#World y of the plane through the ground grabbed at the drag press.
var _grab_y: float = 0.0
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


func _ready() -> void:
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
		if not _dragging:
			return false
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var d: Vector2 = _drag_delta(cam, mm.position - mm.relative, mm.position)
		_drag_acc += d
		cam.pan_by(d)
		return true
	if event is InputEventKey:
		return _key(cam, event as InputEventKey)
	return false


#Advances the key ramp, the fling and the drag velocity samples by delta seconds; a lock or a glide stops both.
func step(delta: float) -> void:
	var cam: MapCamera = _cam()
	if cam == null or cam.locked:
		_held.clear()
		_stop_all(cam)
		return
	if cam.is_flying():
		_stop_all(cam)
		set_process(not _held.is_empty())
		return
	var dt: float = minf(MapCamera.DT_MAX, delta)
	if _dragging:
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
		cam.pan_by(band_to_img(cam, _key_dir * key_speed_band(cam) * MapEase.ease_in_out_cubic(_ramp) * dt))
	if _fling_v != Vector2.ZERO:
		var decay: float = exp(-dt / FLING_TAU)
		cam.pan_by(_fling_v * FLING_TAU * (1.0 - decay))
		_fling_v *= decay
		if _fling_v.length() < FLING_STOP:
			_fling_v = Vector2.ZERO
	_set_moving(cam, _ramp > 0.0 or _fling_v != Vector2.ZERO)
	set_process(_moving or _dragging or not _held.is_empty())


func is_dragging() -> bool:
	return _dragging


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
	var p: float = deg_to_rad(MapConst.CAM_PITCH_DEG)
	var dist: float = MapConst.CAM_HEIGHT / cam.zoom() / sin(p)
	var k: float = 2.0 * dist * tan(deg_to_rad(MapConst.CAM_FOV) * 0.5) / _band_height() / MapConst.WORLD_PER_PX
	return Vector2(d.x * k, d.y * k / sin(p))


#Any mouse press stops a fling; the drag button also drops the key ramp. A drag release starts a fling.
func _button(cam: MapCamera, mb: InputEventMouseButton) -> bool:
	if mb.pressed:
		_fling_v = Vector2.ZERO
	if mb.button_index == DRAG_BUTTON:
		if mb.pressed:
			_ramp = 0.0
			_samples.clear()
			_drag_acc = Vector2.ZERO
			_grab_y = _grab_height(cam, mb.position)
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
		_wheel(cam, 1, mb.factor)
		return true
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_wheel(cam, -1, mb.factor)
		return true
	return false


#Sums wheel delta so a smooth-scroll gesture zooms one step per WHEEL_STEP_ACCUM px; factor 0 means a whole notch.
func _wheel(cam: MapCamera, dir: int, factor: float) -> void:
	var f: float = factor if factor > 0.0 else 1.0
	_wheel_acc += float(dir) * f * WHEEL_NOTCH_PX
	if absf(_wheel_acc) < MapConst.WHEEL_STEP_ACCUM:
		return
	cam.zoom_step(1 if _wheel_acc > 0.0 else -1)
	_wheel_acc = 0.0


#Pan keys only mark held state (OS key echo is ignored); step moves the camera. A pan key press stops a fling or glide.
func _key(cam: MapCamera, key: InputEventKey) -> bool:
	if KEY_PAN.has(key.keycode):
		if not key.pressed:
			_held.erase(key.keycode)
		elif not key.echo:
			_held[key.keycode] = true
			_fling_v = Vector2.ZERO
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


#Image px the target moves so the ground grabbed under from stays under to (previous minus current cursor ray hit).
func _drag_delta(cam: MapCamera, from: Vector2, to: Vector2) -> Vector2:
	var a: Vector2 = _plane_hit(cam, from)
	var b: Vector2 = _plane_hit(cam, to)
	if not a.is_finite() or not b.is_finite():
		return -band_to_img(cam, to - from)
	return a - b


#Image px where the cursor ray at band_px meets the plane y = _grab_y; INF when it points at or above the horizon.
func _plane_hit(cam: MapCamera, band_px: Vector2) -> Vector2:
	var p: float = deg_to_rad(MapConst.CAM_PITCH_DEG)
	var rect: Rect2 = _view_rect()
	var f: Vector2 = (band_px - rect.position) / rect.size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * rect.size.x / rect.size.y
	var fw: Vector3 = Vector3(0.0, -sin(p), -cos(p))
	var up: Vector3 = Vector3(0.0, cos(p), -sin(p))
	var d: Vector3 = fw + Vector3((f.x * 2.0 - 1.0) * tx, 0.0, 0.0) + up * ((1.0 - f.y * 2.0) * ty)
	if d.y >= -0.0001:
		return Vector2(INF, INF)
	var eye: Vector3 = cam.transform.origin
	return MapSpace.world_to_img(eye + d * ((_grab_y - eye.y) / d.y))


#Ground height under the cursor from the picker; the camera look height when no picker is present.
func _grab_height(cam: MapCamera, band_px: Vector2) -> float:
	var look_y: float = cam.transform.origin.y - MapConst.CAM_HEIGHT / cam.zoom()
	var picker: MapPicker = get_node_or_null(picker_path) as MapPicker if not picker_path.is_empty() else null
	if picker == null:
		return look_y
	var img: Vector2 = picker.band_to_img(band_px)
	return look_y if img.x < 0.0 else picker.surface_y(img)


#Band px rect the 3D view fills: the viewport container, else the full band.
func _view_rect() -> Rect2:
	var c: Control = get_node_or_null(container_path) as Control if not container_path.is_empty() else null
	if c != null and c.size.x > 0.0 and c.size.y > 0.0:
		return Rect2(c.position, c.size)
	return Rect2(Vector2.ZERO, Vector2(MapConst.BAND_SIZE.x, _band_height()))


func _band_height() -> float:
	var host: Control = get_parent() as Control
	if host != null and host.size.y > 0.0:
		return host.size.y
	return float(MapConst.BAND_SIZE.y)
