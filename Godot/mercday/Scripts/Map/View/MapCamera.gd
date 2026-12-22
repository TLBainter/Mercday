@tool
class_name MapCamera extends Camera3D
#Camera over a look-at target, pitched by zoom in image px: stepped SmoothDamp zoom, SmoothDamp height over cam_field,
#fly_to. zoom_toward also damps the target to the wheel aim point. World is map px (MapSpace); the target is clamped to
#MapConst.PLAY_RECT at every zoom; holds the gate token while it moves.

signal view_rect_changed(r: Rect2)
signal moved
signal sweep_finished

const TOKEN: StringName = &"camera"
const NEAR: float = 10.0
const DT_MAX: float = 0.1
const EPS: float = 0.01
const PAN_EASE_SEC: float = 0.5
const FIT_STEP: float = 0.05
const RAY_MAX: float = 4000.0
const EDGE_SAMPLES: int = 9
#The wheel aim lands once within AIM_SNAP image px of the aim point and slower than AIM_SNAP_VEL px/s (0.1 px a frame).
const AIM_SNAP: float = 0.5
const AIM_SNAP_VEL: float = 6.0
#The eased tilt lands on the edge tilt once within EPS degrees on both axes and slower than TILT_SNAP_VEL deg/s.
const TILT_SNAP_VEL: float = 0.1
#Fixed point passes horizon_pitch runs; each pass moves the pitch by a fraction of the last change.
const HORIZON_PITCH_PASSES: int = 5
#View rays across the frame whose ground hits the weather sound reads (frame_points_img).
const FRAME_GRID: Vector2i = Vector2i(6, 4)
#Seconds the zoom takes to ease back under a zoom cap that drops below it.
const CAP_EASE_S: float = 0.9

#Start pose; in the editor a change re-settles the camera so the open scene follows the inspector.
@export var start_target: Vector2 = Vector2(MapConst.PLAY_RECT.get_center()):
	set(v):
		start_target = v
		_target = clamp_img(v)
		if Engine.is_editor_hint() and is_inside_tree():
			settle()
@export_range(1.0, 2.0, 0.25) var start_zoom: float = MapConst.ZOOM_DEFAULT:
	set(v):
		start_zoom = v
		_zoom = v
		_zoom_to = v
		_zoom_vel = 0.0
		if Engine.is_editor_hint() and is_inside_tree():
			settle()

var locked: bool = false
#Map px the label fade end reaches past the farthest view rect corner, up to the horizon; MapView sets it per level.
var view_margin_px: float = MapConst.VIEW_DIST_PX[MapConst.VIEW_DIST_DEFAULT]
#Blurred ground height field (RF, one texel per GRID image px); null falls back to the water line.
var field: Image = null
#Highest zoom at an image px: called with (img_p, ZOOM_MAX) and returns a zoom at or above ZOOM_MAX; empty keeps ZOOM_MAX.
var zoom_cap_hook: Callable = Callable()
var _target: Vector2 = clamp_img(start_target)
var _zoom: float = start_zoom
var _zoom_to: float = start_zoom
var _zoom_vel: float = 0.0
#Cap ease: zoom at its start, share done and length in s; the length is 0 while no cap ease runs.
var _cap_from: float = 0.0
var _cap_t: float = 0.0
var _cap_dur: float = 0.0
var _y: float = 0.0
var _vy: float = 0.0
var _fly_from: Vector2 = Vector2.ZERO
var _fly_to: Vector2 = Vector2.ZERO
var _fly_t: float = 1.0
var _fly_dur: float = 0.0
#Wheel aim point the target damps toward over ZOOM_SMOOTH_S while _aiming, and the target velocity in px/s.
var _aim: Vector2 = Vector2.ZERO
var _aim_vel: Vector2 = Vector2.ZERO
var _aiming: bool = false
#Target at the wheel notch that started the aim; aim_progress measures from it.
var _aim_from: Vector2 = Vector2.ZERO
#Pose tilt in degrees damped toward edge_tilt at the target, and its velocity in deg/s. Until the first step after a
#settle the pose uses edge_tilt directly, so a camera placed from rest opens at the resting tilt.
var _tilt: Vector2 = Vector2.ZERO
var _tilt_vel: Vector2 = Vector2.ZERO
var _tilt_live: bool = false
var _holding: bool = false
#MapCameraInput key ramp or fling in progress; holds the gate token like a glide.
var _input_moving: bool = false
#Drag button held; reported by is_settled without holding the gate token.
var _dragging: bool = false
var _gate_ref: MapRenderGate = null
var _rect: Rect2 = Rect2()
#Image px ground hits of a FRAME_GRID of view rays, inside _rect.
var _frame_points: PackedVector2Array = PackedVector2Array()
#Editor only: the saved camera values, put back before each scene save.
var _saved: Dictionary = {}
#View widths per second the target and zoom moved, eased over PAN_EASE_SEC by sample_pan.
var _pan_speed: float = 0.0
var _pan_vel: Vector2 = Vector2.ZERO
var _pan_from: Vector3 = Vector3.INF
#moved and view_rect_changed owed by a pose change whose signals wait for this frame's step.
var _owe_moved: bool = false
var _owe_rect: bool = false
var _hold_signals: bool = false
#Process frame of the last step.
var _stepped_frame: int = -1
#Image px rect the target, drag and wheel aim stay inside; set_bounds keeps it within PLAY_RECT.
var _bounds: Rect2i = MapConst.PLAY_RECT
#Sweep leg ends (left, right, left), the running leg or -1, and the seconds held at the end of the last leg.
var _sweep_ends: PackedVector2Array = PackedVector2Array()
var _sweep_i: int = -1
var _sweep_hold: float = 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		_saved = MapWorldBind.capture(self, PackedStringArray(["transform", "fov", "near", "far"]))
		_apply_lens()
		return
	current = true
	_apply_lens()


#Lens, field and pose; current is not written here because the editor already makes the first camera current.
func _apply_lens() -> void:
	fov = MapConst.CAM_FOV
	near = NEAR
	far = MapConst.FAR_PLANE
	field = MapData.cam_field()
	settle()


func _notification(what: int) -> void:
	if not Engine.is_editor_hint() or _saved.is_empty():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		MapWorldBind.restore(self, _saved)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply_lens.call_deferred()


func _process(delta: float) -> void:
	step(delta)


func _exit_tree() -> void:
	_set_holding(false)


#Advances the glide, zoom ease, height damp and tilt ease by delta seconds and holds or releases the gate token.
func step(delta: float) -> void:
	_stepped_frame = Engine.get_process_frames()
	var dt: float = minf(DT_MAX, delta)
	var swept: bool = false
	if _fly_dur > 0.0:
		_fly_t = minf(1.0, _fly_t + dt / _fly_dur)
		_target = _fly_from.lerp(_fly_to, MapEase.ease_in_out_cubic(_fly_t))
		if _fly_t >= 1.0:
			_target = _fly_to
			_fly_dur = 0.0
			swept = _sweep_i >= 0 and _sweep_i == _sweep_ends.size() - 1
	elif _sweep_i >= 0:
		_sweep_hold += dt
		if _sweep_hold >= MapConst.SWEEP_HOLD_S:
			_sweep_leg(_sweep_i + 1)
	if swept:
		_sweep_i = -1
	if _aiming:
		_damp_aim(dt)
	_ease_cap(dt)
	if _cap_dur <= 0.0 and (_zoom != _zoom_to or _zoom_vel != 0.0):
		_damp_zoom(dt)
	var ground: float = ground_y(_target)
	var d: Vector2 = MapEase.smooth_damp(_y, ground, _vy, MapConst.CAM_SMOOTH_S, dt)
	_y = d.x
	_vy = d.y
	_damp_tilt(dt)
	_apply()
	_set_holding(_input_moving or _fly_dur > 0.0 or _sweep_i >= 0 or _aiming or absf(_vy) > EPS \
		or absf(_y - ground) > EPS or _zoom != _zoom_to or _zoom_vel != 0.0 or _tilt_vel != Vector2.ZERO \
		or _tilt != edge_tilt(_target, _zoom))
	if swept:
		sweep_finished.emit()


#SmoothDamp of the pose tilt toward edge_tilt at the target per axis; lands on it within EPS at rest.
func _damp_tilt(dt: float) -> void:
	var rest: Vector2 = edge_tilt(_target, _zoom)
	if not _tilt_live:
		_tilt = rest
		_tilt_vel = Vector2.ZERO
		_tilt_live = true
	var px: Vector2 = MapEase.smooth_damp(_tilt.x, rest.x, _tilt_vel.x, MapConst.EDGE_TILT_SMOOTH_S, dt)
	var hd: Vector2 = MapEase.smooth_damp(_tilt.y, rest.y, _tilt_vel.y, MapConst.EDGE_TILT_SMOOTH_S, dt)
	_tilt = Vector2(px.x, hd.x)
	_tilt_vel = Vector2(px.y, hd.y)
	if absf(rest.x - _tilt.x) < EPS and absf(rest.y - _tilt.y) < EPS and _tilt_vel.length() < TILT_SNAP_VEL:
		_tilt = rest
		_tilt_vel = Vector2.ZERO


#SmoothDamp of the target toward _aim per axis; a clamped axis drops its velocity. Lands within AIM_SNAP at rest.
func _damp_aim(dt: float) -> void:
	var ax: Vector2 = MapEase.smooth_damp(_target.x, _aim.x, _aim_vel.x, MapConst.ZOOM_SMOOTH_S, dt)
	var ay: Vector2 = MapEase.smooth_damp(_target.y, _aim.y, _aim_vel.y, MapConst.ZOOM_SMOOTH_S, dt)
	var t: Vector2 = Vector2(ax.x, ay.x)
	_target = clamp_img(t, _bounds)
	_aim_vel = Vector2(ax.y if _target.x == t.x else 0.0, ay.y if _target.y == t.y else 0.0)
	if _target.distance_to(_aim) < AIM_SNAP and _aim_vel.length() < AIM_SNAP_VEL:
		_target = _aim
		_aim_vel = Vector2.ZERO
		_aiming = false


#A zoom goal above the cap at the goal point eases down to the cap over CAP_EASE_S, in-out cubic.
func _ease_cap(dt: float) -> void:
	var cap: float = zoom_cap(_goal_point())
	if _zoom_to > cap + MapConst.ZOOM_SNAP:
		_cap_from = _zoom
		_cap_t = 0.0
		_cap_dur = CAP_EASE_S
		_zoom_to = cap
		_zoom_vel = 0.0
	if _cap_dur <= 0.0:
		return
	_cap_t = minf(1.0, _cap_t + dt / _cap_dur)
	_zoom = lerpf(_cap_from, _zoom_to, MapEase.ease_in_out_cubic(_cap_t))
	if _cap_t >= 1.0:
		_zoom = _zoom_to
		_cap_dur = 0.0


#Where the target is headed: the glide end, the wheel aim point, else the target.
func _goal_point() -> Vector2:
	if _fly_dur > 0.0:
		return _fly_to
	return _aim if _aiming else _target


#Highest zoom at image px img_p: zoom_cap_hook, never below ZOOM_MAX.
func zoom_cap(img_p: Vector2) -> float:
	if not zoom_cap_hook.is_valid():
		return MapConst.ZOOM_MAX
	return maxf(MapConst.ZOOM_MAX, float(zoom_cap_hook.call(img_p, MapConst.ZOOM_MAX)))


#The cap source changed: the next step eases the zoom under a lower cap.
func cap_changed() -> void:
	set_process(true)


func is_cap_easing() -> bool:
	return _cap_dur > 0.0


#SmoothDamp of the zoom toward _zoom_to inside ZOOM_MIN and the goal; lands within ZOOM_SNAP once slow.
func _damp_zoom(dt: float) -> void:
	var z: Vector2 = MapEase.smooth_damp(_zoom, _zoom_to, _zoom_vel, MapConst.ZOOM_SMOOTH_S, dt)
	_zoom = clampf(z.x, MapConst.ZOOM_MIN, maxf(MapConst.ZOOM_MAX, _zoom_to))
	_zoom_vel = z.y if _zoom == z.x else 0.0
	if absf(_zoom_to - _zoom) < MapConst.ZOOM_SNAP and absf(_zoom_vel) < MapConst.ZOOM_SNAP_VEL:
		_zoom = _zoom_to
		_zoom_vel = 0.0


#The pose moves at once. in_step marks a caller that processes before this camera each frame: while the camera stepped
#last frame and still processes, its step this frame sends moved and view_rect_changed once for both moves.
func set_target(img_p: Vector2, in_step: bool = false) -> void:
	_sweep_i = -1
	_fly_dur = 0.0
	_aiming = false
	_aim_vel = Vector2.ZERO
	_target = clamp_img(img_p, _bounds)
	_hold_signals = in_step and is_processing() and _stepped_frame == Engine.get_process_frames() - 1
	_apply()
	_hold_signals = false
	set_process(true)


func pan_by(img_delta: Vector2, in_step: bool = false) -> void:
	set_target(_target + img_delta, in_step)


#dir +1 zooms in one step, -1 out; the goal snaps to the 0.25 grid inside ZOOM_MIN and the zoom cap at the goal point.
#A step stops a running cap ease where it is.
func zoom_step(dir: int) -> void:
	var s: float = MapConst.ZOOM_STEP
	_cap_dur = 0.0
	_zoom_to = clampf(roundf((_zoom_to + float(dir) * s) / s) * s, MapConst.ZOOM_MIN, zoom_cap(_goal_point()))
	set_process(true)


#zoom_step, and the target damps toward img_p clamped into the bounds; returns false and does nothing when the goal is already
#at the limit for dir. A notch mid-aim keeps the target velocity and moves
#only the goal. Any pan or glide cancels it.
func zoom_toward(dir: int, img_p: Vector2) -> bool:
	var before: float = _zoom_to
	zoom_step(dir)
	if is_equal_approx(before, _zoom_to):
		return false
	_sweep_i = -1
	_fly_dur = 0.0
	_aim_from = _target
	_aim = clamp_img(img_p, _bounds)
	_aiming = true
	set_process(true)
	return true


#Share of the wheel aim distance covered so far in 0..1; 1.0 when no aim is running.
func aim_progress() -> float:
	var d0: float = _aim_from.distance_to(_aim)
	if not _aiming or d0 <= 0.0:
		return 1.0
	return clampf(1.0 - _target.distance_to(_aim) / d0, 0.0, 1.0)


#True while the target damps toward a wheel aim point.
func is_aiming() -> bool:
	return _aiming


#Glides to img_p clamped into the bounds over seconds; 0.0 takes fly_seconds of the distance. Stops a sweep.
func fly_to(img_p: Vector2, seconds: float = 0.0) -> void:
	_sweep_i = -1
	_glide(img_p, seconds)


func _glide(img_p: Vector2, seconds: float) -> void:
	_aiming = false
	_aim_vel = Vector2.ZERO
	_fly_from = _target
	_fly_to = clamp_img(img_p, _bounds)
	_fly_t = 0.0
	_fly_dur = seconds if seconds > 0.0 else fly_seconds(_fly_from.distance_to(_fly_to))
	set_process(true)


#Keeps the target, drag and wheel aim inside rect intersected with PLAY_RECT; an empty rect means PLAY_RECT.
func set_bounds(rect: Rect2i) -> void:
	var r: Rect2i = rect.intersection(MapConst.PLAY_RECT) if rect.has_area() else MapConst.PLAY_RECT
	_bounds = r if r.has_area() else MapConst.PLAY_RECT
	if _fly_dur > 0.0:
		_fly_to = clamp_img(_fly_to, _bounds)
	if _aiming:
		_aim = clamp_img(_aim, _bounds)
	if not _aiming and _fly_dur <= 0.0 and clamp_img(_target, _bounds) != _target:
		_glide(_target, 0.0)


#Zooms to fit rect with a 10% margin, inside ZOOM_MIN and the zoom cap, and glides to its centre. Stops a sweep.
func frame_rect(rect: Rect2) -> void:
	_sweep_i = -1
	var c: Vector2 = rect.get_center()
	if rect.has_area():
		_cap_dur = 0.0
		_zoom_to = _fit_zoom(rect.grow_individual(rect.size.x * 0.05, rect.size.y * 0.05,
			rect.size.x * 0.05, rect.size.y * 0.05), zoom_cap(c))
		_zoom_vel = 0.0
	_glide(c, 0.0)


#The highest zoom from cap down to ZOOM_MIN, in FIT_STEP steps, whose ground rect posed at rest at the centre of
#need holds it.
func _fit_zoom(need: Rect2, cap: float) -> float:
	var keep: float = _zoom
	var keep_target: Vector2 = _target
	var keep_center: Vector2 = MapCurve.center
	var keep_live: bool = _tilt_live
	var keep_y: float = _y
	_target = need.get_center()
	_y = ground_y(_target)
	_tilt_live = false
	var look: Vector3 = MapSpace.img_to_world(_target, _y)
	MapCurve.center = Vector2(look.x, look.z)
	var z: float = maxf(cap, MapConst.ZOOM_MIN)
	while z > MapConst.ZOOM_MIN:
		_zoom = z
		var t: Transform3D = pose_at(_target)
		if _ground_rect(t.origin, t.basis).encloses(need):
			break
		z -= FIT_STEP
	_zoom = keep
	_target = keep_target
	MapCurve.center = keep_center
	_tilt_live = keep_live
	_y = keep_y
	return maxf(z, MapConst.ZOOM_MIN)


#Zooms to SWEEP_ZOOM and glides along the vertical centre of r: left end, right end, left end, SWEEP_LEG_S each, held
#SWEEP_HOLD_S after the first two. The ends sit half a view width inside r; sweep_finished sends on the last arrival.
func sweep_rect(r: Rect2) -> void:
	var c: Vector2 = r.get_center()
	var z: float = clampf(MapConst.SWEEP_ZOOM, MapConst.ZOOM_MIN, zoom_cap(c))
	var half: float = _rect.size.x * 0.5 * _zoom / z if _rect.has_area() else 0.0
	var left: Vector2 = clamp_img(Vector2(minf(r.position.x + half, c.x), c.y), _bounds)
	var right: Vector2 = clamp_img(Vector2(maxf(r.end.x - half, c.x), c.y), _bounds)
	_cap_dur = 0.0
	_zoom_to = z
	_zoom_vel = 0.0
	_sweep_ends = PackedVector2Array([left, right, left])
	_sweep_leg(0)


func _sweep_leg(i: int) -> void:
	_sweep_i = i
	_sweep_hold = 0.0
	_glide(_sweep_ends[i], MapConst.SWEEP_LEG_S)


func stop_sweep() -> void:
	_sweep_i = -1


func is_sweeping() -> bool:
	return _sweep_i >= 0


#Finishes any glide, wheel aim, zoom, height and tilt ease at once. Stops a sweep.
func settle() -> void:
	_sweep_i = -1
	if _fly_dur > 0.0:
		_target = _fly_to
		_fly_dur = 0.0
	if _aiming:
		_target = _aim
		_aiming = false
	_aim_vel = Vector2.ZERO
	_zoom_to = minf(_zoom_to, zoom_cap(_target))
	_zoom = _zoom_to
	_zoom_vel = 0.0
	_cap_dur = 0.0
	_y = ground_y(_target)
	_vy = 0.0
	_tilt_live = false
	_tilt_vel = Vector2.ZERO
	_apply()
	_set_holding(_input_moving)


func view_rect_img() -> Rect2:
	return _rect


func frame_points_img() -> PackedVector2Array:
	return _frame_points


func zoom() -> float:
	return _zoom


func zoom_target() -> float:
	return _zoom_to


func target() -> Vector2:
	return _target


func is_moving() -> bool:
	return _holding


#At rest: no glide, zoom ease, height damp, held key, fling or held drag button.
func is_settled() -> bool:
	return not _holding and not _dragging


#A drag release marks the gate dirty so one more frame renders and the labels refresh on the settle.
func set_dragging(v: bool) -> void:
	_dragging = v
	if not v:
		_mark_dirty()


#One sample dt seconds after the last: the target movement plus the view width change, in view widths per second,
#eased toward over PAN_EASE_SEC. Callers sample it from a timer.
func sample_pan(dt: float) -> float:
	var w: float = _rect.size.x
	var now: Vector3 = Vector3(_target.x, _target.y, w)
	if _pan_from != Vector3.INF and dt > 0.0 and w > 0.0:
		var step: Vector2 = Vector2(now.x, now.y) - Vector2(_pan_from.x, _pan_from.y)
		var moved: float = step.length() + absf(w - _pan_from.z)
		var ease_t: float = 1.0 - exp(-dt / PAN_EASE_SEC)
		_pan_speed = lerpf(_pan_speed, moved / dt / w, ease_t)
		_pan_vel = _pan_vel.lerp(step / dt, ease_t)
	_pan_from = now
	return _pan_speed


func pan_speed() -> float:
	return _pan_speed


#Image px per second the target moved, eased with the pan speed.
func pan_velocity() -> Vector2:
	return _pan_vel


func is_flying() -> bool:
	return _fly_dur > 0.0


#Continuous input pans hold the gate token from the first frame; the next step releases it once all else is idle.
func set_input_moving(v: bool) -> void:
	_input_moving = v
	if v:
		_set_holding(true)
	else:
		set_process(true)


#World y of the blurred ground under image px p, bilinear over the field.
func ground_y(p: Vector2) -> float:
	if field == null:
		return MapSpace.height_to_y(MapConst.WATER_H)
	var g: Vector2 = p / float(MapConst.GRID)
	var w: int = field.get_width()
	var h: int = field.get_height()
	var x0: int = clampi(floori(g.x), 0, w - 1)
	var y0: int = clampi(floori(g.y), 0, h - 1)
	var x1: int = mini(x0 + 1, w - 1)
	var y1: int = mini(y0 + 1, h - 1)
	var fx: float = clampf(g.x - float(x0), 0.0, 1.0)
	var fy: float = clampf(g.y - float(y0), 0.0, 1.0)
	var top: float = lerpf(field.get_pixel(x0, y0).r, field.get_pixel(x1, y0).r, fx)
	var bot: float = lerpf(field.get_pixel(x0, y1).r, field.get_pixel(x1, y1).r, fx)
	return MapSpace.height_to_y(lerpf(top, bot, fy))


#Image px p clamped into r, MapConst.PLAY_RECT by default.
static func clamp_img(p: Vector2, r: Rect2i = MapConst.PLAY_RECT) -> Vector2:
	return Vector2(clampf(p.x, r.position.x, r.end.x - 1), clampf(p.y, r.position.y, r.end.y - 1))


static func fly_seconds(dist: float) -> float:
	return clampf(MapConst.FLY_BASE_S + dist / MapConst.FLY_PX_PER_S, MapConst.FLY_MIN_S, MapConst.FLY_MAX_S)


#Pitch in degrees at zoom z: CAM_PITCH_FAR_DEG at ZOOM_MIN, CAM_PITCH_DEG at ZOOM_MAX, linear between.
static func pitch_for(z: float) -> float:
	var f: float = clampf((z - MapConst.ZOOM_MIN) / (MapConst.ZOOM_MAX - MapConst.ZOOM_MIN), 0.0, 1.0)
	return lerpf(MapConst.CAM_PITCH_FAR_DEG, MapConst.CAM_PITCH_DEG, f)


#Edge tilt in degrees at image px img_p and zoom z: x is the pitch delta (positive down near the north edge, negative up
#near the south edge), y the heading east of north toward the continent (negative near the east edge). The south and
#side terms grow with zoom by edge_gain; corners add both terms.
static func edge_tilt(img_p: Vector2, z: float) -> Vector2:
	var r: Rect2 = Rect2(MapConst.PLAY_RECT)
	var f: Vector2 = (img_p - r.position) / r.size
	var g: float = edge_gain(z)
	var pitch: float = MapConst.EDGE_TILT_NORTH_DEG * north_ease(f.y) - MapConst.EDGE_TILT_SOUTH_DEG * g * edge_ease(1.0 - f.y)
	var heading: float = MapConst.EDGE_TILT_SIDE_DEG * g * (edge_ease(f.x) - edge_ease(1.0 - f.x))
	var cap: float = MapConst.EDGE_TILT_HEADING_MAX_DEG
	return Vector2(pitch, clampf(heading, -cap, cap))


#Zoom scale of the south and side tilt: 1 at ZOOM_MIN up to EDGE_TILT_ZOOM_GAIN at ZOOM_MAX, linear between.
static func edge_gain(z: float) -> float:
	var f: float = clampf((z - MapConst.ZOOM_MIN) / (MapConst.ZOOM_MAX - MapConst.ZOOM_MIN), 0.0, 1.0)
	return lerpf(1.0, MapConst.EDGE_TILT_ZOOM_GAIN, f)


#Tilt share at fraction d of PLAY_RECT in from an edge: 1 at or past the edge, smootherstep down to 0 at EDGE_TILT_BAND.
static func edge_ease(d: float) -> float:
	return 1.0 - MapEase.smootherstep(clampf(d / MapConst.EDGE_TILT_BAND, 0.0, 1.0))


#North pitch share at fraction d of PLAY_RECT height in from the north edge: 1 at or past the edge, (1 - d / band) squared
#inside EDGE_TILT_NORTH_BAND, 0 from the band start on.
static func north_ease(d: float) -> float:
	var u: float = 1.0 - clampf(d / MapConst.EDGE_TILT_NORTH_BAND, 0.0, 1.0)
	return u * u


#Pose pitch in degrees at zoom z with pitch delta tilt_deg, inside CAM_PITCH_MIN_DEG..CAM_PITCH_MAX_DEG. A pitch up stops
#at horizon_pitch: past it the frame top is over the horizon and the ground ahead only shrinks as the eye moves back.
static func view_pitch(z: float, tilt_deg: float) -> float:
	var base: float = pitch_for(z)
	var p: float = base + tilt_deg
	if tilt_deg < 0.0:
		p = maxf(p, minf(base, horizon_pitch(z)))
	return clampf(p, MapConst.CAM_PITCH_MIN_DEG, MapConst.CAM_PITCH_MAX_DEG)


#Pitch in degrees at zoom z whose top centre frame ray grazes the horizon straight ahead of the look point.
static func horizon_pitch(z: float) -> float:
	var hgt: float = MapConst.CAM_HEIGHT / z
	var p: float = pitch_for(z)
	for _i: int in HORIZON_PITCH_PASSES:
		p = MapConst.CAM_FOV * 0.5 + rad_to_deg(atan(2.0 * MapCurve.k * horizon_ahead(hgt, p)))
	return p


#Camera basis pitched down by p radians, then turned about the world up axis to heading radians east of north.
static func pose_basis(p: float, heading: float) -> Basis:
	return Basis(Vector3.UP, -heading) * Basis(Vector3.RIGHT, -p)


#Pose tilt in degrees for a target at img_p: the eased tilt once stepped, else edge_tilt at img_p.
func tilt_at(img_p: Vector2) -> Vector2:
	return _tilt if _tilt_live else edge_tilt(img_p, _zoom)


#Pose with the target at image px img_p at the current zoom, height and tilt: view_pitch with tilt_at, eye
#CAM_HEIGHT / zoom above the look point and back along the view axis.
func pose_at(img_p: Vector2) -> Transform3D:
	var tilt: Vector2 = tilt_at(img_p)
	var p: float = deg_to_rad(view_pitch(_zoom, tilt.x))
	var b: Basis = pose_basis(p, deg_to_rad(tilt.y))
	var look: Vector3 = MapSpace.img_to_world(img_p, _y)
	return Transform3D(b, look + b.z * (MapConst.CAM_HEIGHT / _zoom / sin(p)))


#Poses the camera at the target, then sends the owed signals unless a set_target holds them for the step.
func _apply() -> void:
	var t: Transform3D = pose_at(_target)
	if not t.is_equal_approx(transform) or not _rect.has_area():
		_pose(t)
	if _hold_signals:
		return
	if _owe_moved:
		_owe_moved = false
		moved.emit()
	if _owe_rect:
		_owe_rect = false
		view_rect_changed.emit(_rect)


func _pose(t: Transform3D) -> void:
	transform = t
	var look: Vector3 = MapSpace.img_to_world(_target, _y)
	if not Engine.is_editor_hint():
		MapCurve.center = Vector2(look.x, look.z)
	var r: Rect2 = _ground_rect(t.origin, t.basis)
	if not Engine.is_editor_hint():
		var tilt: Vector2 = tilt_at(_target)
		MapCurve.fade_end = minf(load_radius(r, _target, view_margin_px), horizon_radius(_zoom, tilt.x))
		MapCurve.fade_start = MapConst.HORIZON_FADE_START * MapCurve.fade_end
		MapUniforms.set_curve(Vector4(look.x, look.z, MapCurve.fade_start, MapCurve.fade_end))
		var eye_a: Vector2 = Vector2(t.origin.x, t.origin.z) - MapCurve.center
		MapUniforms.set_sky_dip(Vector4(eye_a.x, eye_a.y, t.origin.y - MapConst.CURVE_REF_Y, 0.0))
	_owe_moved = true
	_mark_dirty()
	_frame_points = _frame_hits(t.origin, t.basis, r)
	if not r.is_equal_approx(_rect):
		_rect = r
		_owe_rect = true


#Bend amount changed: recomputes the curve uniform and the view rect at the current pose.
func curve_changed() -> void:
	_rect = Rect2()
	_apply()


#Distance from the look point to the horizon straight ahead at zoom z with the signed edge tilt pitch delta extra_deg;
#caps the label fade end so no label shows past it. A lower pitch moves the eye back and shortens it; the heading does not.
static func horizon_radius(z: float, extra_deg: float = 0.0) -> float:
	return horizon_ahead(MapConst.CAM_HEIGHT / z, view_pitch(z, extra_deg))


#Slope below the horizontal of the bent sea edge in unit heading u at bend k from the sky uniform (eye offset a from the
#bend centre in xy, eye height over CURVE_REF_Y in z); 0 when flat; mirrors map_sky.gdshader.
static func sky_dip(sky: Vector4, u: Vector2, k: float) -> float:
	var a: Vector2 = Vector2(sky.x, sky.y)
	return 2.0 * sqrt(maxf(k * (sky.z + k * a.length_squared()), 0.0)) + 2.0 * k * a.dot(u)


#Distance from the look point to the horizon straight ahead of an eye hgt above it at pitch p_deg.
static func horizon_ahead(hgt: float, p_deg: float) -> float:
	var back: float = hgt / tan(deg_to_rad(p_deg))
	return MapCurve.horizon_dist(hgt + back * back * MapCurve.k) - back


#View distance changed: the label fade radius follows at the current pose.
func set_view_margin(px: float) -> void:
	view_margin_px = px
	curve_changed()


#Distance from aim to the farthest corner of the view rect r plus margin: the edge of the loaded chunks.
static func load_radius(r: Rect2, aim: Vector2, margin: float) -> float:
	var far_px: float = 0.0
	for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		far_px = maxf(far_px, aim.distance_to(c))
	return far_px + margin


#Image px bounding rect of EDGE_SAMPLES rays along each frame edge hitting the bent ground at the damped height.
#A ray over the horizon stops at the horizon distance along its heading, taken from the eye height over the bent
#ground under the eye; every point stays within RAY_MAX of the eye.
func _ground_rect(eye: Vector3, b: Basis) -> Rect2:
	var view: Vector2 = Vector2(MapConst.RENDER_SIZE)
	if is_inside_tree():
		view = get_viewport().get_visible_rect().size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * view.x / maxf(view.y, 1.0)
	var hd: float = MapCurve.horizon_dist(eye.y - _y + MapCurve.drop(Vector2(eye.x, eye.z)))
	var at: Vector2 = MapSpace.world_to_img(eye)
	var r: Rect2 = Rect2(_target, Vector2.ZERO)
	for c: Vector2 in edge_points():
		var d: Vector3 = view_ray(b, c.x * tx, c.y * ty).normalized()
		var hit: Variant = MapCurve.ray_hit(eye, d, _y)
		var w: Vector2 = (hit as Vector2) - at if hit != null else Vector2(d.x, d.z).normalized() * hd
		r = r.expand(at + w.limit_length(RAY_MAX))
	return r


#Image px ground hits of a FRAME_GRID of rays across the frame; misses and hits outside r drop.
func _frame_hits(eye: Vector3, b: Basis, r: Rect2) -> PackedVector2Array:
	var view: Vector2 = Vector2(MapConst.RENDER_SIZE)
	if is_inside_tree():
		view = get_viewport().get_visible_rect().size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * view.x / maxf(view.y, 1.0)
	var grid: Vector2i = FRAME_GRID
	var keep: Rect2 = r.grow(1.0)
	var out: PackedVector2Array = PackedVector2Array()
	for y: int in grid.y:
		for x: int in grid.x:
			var sx: float = lerpf(-1.0, 1.0, (float(x) + 0.5) / float(grid.x))
			var sy: float = lerpf(1.0, -1.0, (float(y) + 0.5) / float(grid.y))
			var hit: Variant = MapCurve.ray_hit(eye, view_ray(b, sx * tx, sy * ty).normalized(), _y)
			if hit != null and keep.has_point(hit as Vector2):
				out.append(hit as Vector2)
	return out


#Frame points in -1..1, EDGE_SAMPLES evenly spaced along each of the four edges, corners included.
static func edge_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in EDGE_SAMPLES:
		var f: float = lerpf(-1.0, 1.0, float(i) / float(EDGE_SAMPLES - 1))
		out.append_array([Vector2(f, -1.0), Vector2(f, 1.0), Vector2(-1.0, f), Vector2(1.0, f)])
	return out


#Unnormalized view ray at pitch p heading north; sx and sy are the tan-scaled right and up offsets from the view centre.
static func frustum_ray(p: float, sx: float, sy: float) -> Vector3:
	return view_ray(pose_basis(p, 0.0), sx, sy)


#Unnormalized view ray of camera basis b; sx and sy are the tan-scaled right and up offsets from the view centre.
static func view_ray(b: Basis, sx: float, sy: float) -> Vector3:
	return b * Vector3(sx, sy, -1.0)


#MapView injects its gate after this camera readies; a World.tscn opened alone has none.
func set_gate(g: MapRenderGate) -> void:
	_gate_ref = g
	if g != null and _holding and not Engine.is_editor_hint():
		g.acquire(TOKEN)


func _mark_dirty() -> void:
	if _gate_ref != null:
		_gate_ref.mark_dirty()


#Processing stops once settled; set_target, zoom_step, zoom_toward and fly_to wake it.
func _set_holding(v: bool) -> void:
	if Engine.is_editor_hint():
		set_process(false)
		_holding = v
		return
	set_process(v)
	_holding = MapRenderGate.hold(_gate_ref, TOKEN, _holding, v)
