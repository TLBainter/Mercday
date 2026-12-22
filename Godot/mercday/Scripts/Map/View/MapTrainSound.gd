class_name MapTrainSound extends Node
#Train loop on the Vehicle bus; its tunables come from MapTrainSoundTuning.tsv (MapTrainSoundTuning). A Step Hz timer
#reads the vehicle poses and hears the loudest train that moves while the clock runs: silent unless the camera is at
#full zoom; then full volume only for a train at the frame centre under the cursor, Low Gain of it when centred without
#the cursor, fading to silence toward the frame edge. The bus low-pass closes toward Far Hz with the distance, moving in
#octaves over each step. The loop starts from silence at a random offset and moves toward its goal by at most one
#Fade In Sec share per step rising and one Fade Out Sec share falling, each step a sine tween over one step; it stops
#once silent. A heard train that pulls away from a stop with at least Horn Min Depart gain sounds a horn at Horn Db
#scaled by the departure gain squared, held under the loop level, at most one per Horn Gap Sec. A hidden or locked map
#takes the loop to silence. A loop file listed in MapLoopSeams starts inside its play window and, once it passes its
#wrap point, plays again from its head on a spare player crossfaded at equal power over Wrap Fade Sec.

const NO_CURSOR: Vector2 = Vector2(-1.0e9, -1.0e9)
const LOOP_PATH: String = "res://Sound/SFX/Map/Ambience/SFX_Travel-Train-Loop.ogg"
const HORN_PATHS: PackedStringArray = [
	"res://Sound/SFX/Map/Ambience/SFX_Travel-Train_Horn-OS1.ogg",
	"res://Sound/SFX/Map/Ambience/SFX_Travel-Train_Horn-OS_2.ogg",
]

#Fade, hearing, filter and horn tunables; the static helpers read MapTrainSoundTuning.shared().
var tuning: MapTrainSoundTuning = MapTrainSoundTuning.shared()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
#Start offset in seconds of the last loop start.
var last_offset: float = 0.0
var _view: MapView = null
var _camera: MapCamera = null
var _sim: MapVehicleSim = null
var _timer: Timer = null
var _player: AudioStreamPlayer = null
#Player fading out under a self-crossfade into _player.
var _spare: AudioStreamPlayer = null
var _horn: AudioStreamPlayer = null
#One looping tween, made once, blends the loop and spare volumes and the log2 cutoff from their _from to their _to
#values over each step and pauses at the end of the step.
var _blend: Tween = null
var _vol_from: float = 0.0
var _vol_to: float = 0.0
var _vol_rise: bool = false
var _spare_from: float = 0.0
var _spare_to: float = 0.0
var _cut_from: float = 0.0
var _cut_to: float = 0.0
#0..1 progress of the self-crossfade into _player; 1 when none runs.
var _xfade: float = 1.0
var _horn_tween: Tween = null
#0..1 share of full volume the loop plays at, and the goal it moves toward.
var _level: float = 0.0
var _goal: float = 0.0
var _cutoff: float = MapAudioBuses.OPEN_HZ
#Cutoff last written to the Vehicle bus; the step tween moves it to _cutoff.
var _cut_live: float = MapAudioBuses.OPEN_HZ
#Vector2i(id, entry_id) -> moving on the last step, for the horn; each step fills _seen and swaps the two.
var _was_moving: Dictionary = {}
var _seen: Dictionary = {}
var _horn_wait: float = 0.0
var _heard: String = ""
var _heard_id: Vector2i = Vector2i(-1, -1)


func _init() -> void:
	name = "TrainSound"
	rng.randomize()
	_timer = Timer.new()
	_timer.wait_time = 1.0 / tuning.step_hz
	_timer.timeout.connect(step)
	add_child(_timer)
	_player = AudioStreamPlayer.new()
	_player.bus = MapAudioBuses.VEHICLE
	add_child(_player)
	_spare = AudioStreamPlayer.new()
	_spare.bus = MapAudioBuses.VEHICLE
	add_child(_spare)
	_horn = AudioStreamPlayer.new()
	_horn.bus = MapAudioBuses.VEHICLE
	add_child(_horn)


func setup(view: MapView, camera: MapCamera, sim: MapVehicleSim) -> void:
	_view = view
	_camera = camera
	_sim = sim
	view.visibility_changed.connect(refresh)
	view.covered_changed.connect(refresh.unbind(1))
	refresh()


func shown() -> bool:
	return _view != null and _view.is_visible_in_tree() and not _view.is_covered()


func refresh() -> void:
	if shown() or _player.playing:
		if _timer.is_stopped():
			_timer.start()
		step()
	else:
		_timer.stop()


func timer_running() -> bool:
	return not _timer.is_stopped()


func player() -> AudioStreamPlayer:
	return _player


func horn_player() -> AudioStreamPlayer:
	return _horn


#0..1 share of full volume the loop plays at.
func level() -> float:
	return _level


func goal() -> float:
	return _goal


func cutoff() -> float:
	return _cutoff


#Key of the train heard, blank for none.
func heard() -> String:
	return _heard


static func clock_running() -> bool:
	var clock: ClockRunner = GameState.clock
	return clock != null and clock.speed != ClockRunner.Speed.PAUSE and not clock.is_held()


func step() -> void:
	if shown() and _sim != null and _camera != null:
		offer(_sim.poses(), _camera.view_rect_img(), MapCityVolume.zoom_t(_camera.zoom()), clock_running(),
			1.0 / tuning.step_hz, _view.cursor_img())
	else:
		offer([], Rect2(), 0.0, false)
	if not shown() and not _player.playing:
		_timer.stop()


#{gain, k} of a train at img in a frame rect at zoom_t. Silent below Zoom Gate, ramping to full over Zoom Ramp. Over
#the frame, centring c is 1 inside Core, falling to 0 at the frame edge and beyond; hover h is 1 within Hover Frac of the
#frame width of cursor, falling to 0 at Hover Spread times that. Gain is Low Gain times c, up to 1 as c times h reaches
#1. k 0..1 closes the low-pass with the distance.
static func hearing(img: Vector2, rect: Rect2, zoom_t: float, cursor: Vector2 = NO_CURSOR) -> Dictionary:
	var h: Vector2 = hear(img, rect, zoom_t, cursor)
	return {"gain": h.x, "k": h.y}


#Vector2(gain, k) of hearing.
static func hear(img: Vector2, rect: Rect2, zoom_t: float, cursor: Vector2 = NO_CURSOR) -> Vector2:
	if not rect.has_area():
		return Vector2(0.0, 1.0)
	var tn: MapTrainSoundTuning = MapTrainSoundTuning.shared()
	var half: Vector2 = rect.size * 0.5
	var d: Vector2 = (img - rect.get_center()).abs()
	var n: float = maxf(d.x / half.x, d.y / half.y)
	var c: float = 1.0 - clampf((n - tn.core) / (1.0 - tn.core), 0.0, 1.0)
	var ring: float = rect.size.x * tn.hover_frac
	var h: float = 1.0 - clampf((img.distance_to(cursor) - ring) / (ring * (tn.hover_spread - 1.0)), 0.0, 1.0)
	var g: float = lerpf(tn.low_gain * c, 1.0, c * h)
	var z: float = clampf((zoom_t - tn.zoom_gate) / tn.zoom_ramp, 0.0, 1.0)
	return Vector2(g * z, clampf(tn.far_depth * minf(n, tn.near) / tn.near, 0.0, 1.0))


static func cutoff_of(k: float) -> float:
	return MapAudioBuses.OPEN_HZ * pow(MapTrainSoundTuning.shared().far_hz / MapAudioBuses.OPEN_HZ, clampf(k, 0.0, 1.0))


static func pose_key(p: Dictionary) -> String:
	return "%d:%d" % [int(p.get("id", -1)), int(p.get("entry_id", -1))]


static func pose_id(p: Dictionary) -> Vector2i:
	return Vector2i(int(p.get("id", -1)), int(p.get("entry_id", -1)))


#Runs the blend and horn tweens dt seconds ahead of the scene tree.
func advance(dt: float) -> void:
	if _blend != null and _blend.is_valid() and _blend.is_running():
		_blend.custom_step(dt)
	if _horn_tween != null and _horn_tween.is_valid() and _horn_tween.is_running():
		_horn_tween.custom_step(dt)


#One step of dt seconds (one Step Hz step below 0): the loudest moving train of poses in rect sets the goal; running
#false hears no train.
func offer(poses: Array, rect: Rect2, zoom_t: float, running: bool, dt: float = -1.0,
		cursor: Vector2 = NO_CURSOR) -> void:
	if dt < 0.0:
		dt = 1.0 / tuning.step_hz
	var best: float = 0.0
	var best_k: float = 1.0
	var best_i: int = -1
	var depart: float = 0.0
	_seen.clear()
	for i: int in poses.size():
		var p: Dictionary = poses[i]
		if StringName(p.get("kind", &"")) != &"train" or not p.has("img"):
			continue
		var key: Vector2i = pose_id(p)
		var moving: bool = running and bool(p.get("moving", false))
		var was: bool = bool(_was_moving.get(key, moving))
		_seen[key] = moving
		if not moving:
			continue
		var h: Vector2 = hear(p["img"], rect, zoom_t, cursor)
		if not was:
			depart = maxf(depart, h.x)
		if h.x > best:
			best = h.x
			best_k = h.y
			best_i = i
	if running:
		var last: Dictionary = _was_moving
		_was_moving = _seen
		_seen = last
	_set_heard(poses, best_i)
	_goal = best
	_horn_wait = maxf(_horn_wait - dt, 0.0)
	if depart >= tuning.horn_min_depart and _horn_wait <= 0.0:
		_sound_horn(depart)
	_level = move_toward(_level, _goal, dt / (tuning.fade_in_sec if _goal > _level else tuning.fade_out_sec))
	_cutoff = MapAudioBuses.step_cutoff(_cutoff, cutoff_of(best_k) if best > 0.0 else MapAudioBuses.OPEN_HZ, dt,
		tuning.cutoff_octaves_per_sec)
	if _cutoff >= MapAudioBuses.OPEN_HZ - 1.0:
		_cutoff = MapAudioBuses.OPEN_HZ
	_hold()
	_cut_to = log(_cutoff) / log(2.0)
	_apply(dt)
	_run_blend()


#Keys the heard train as poses[i], none for i -1; the key string is built only when the heard train changes.
func _set_heard(poses: Array, i: int) -> void:
	var id: Vector2i = Vector2i(-1, -1) if i < 0 else pose_id(poses[i])
	if i < 0:
		_heard = ""
	elif id != _heard_id or _heard.is_empty():
		_heard = pose_key(poses[i])
	_heard_id = id


#Holds the loop, spare and cutoff at their live values until the step sets a goal for them.
func _hold() -> void:
	_hold_volumes()
	_cut_from = log(_cut_live) / log(2.0)
	_cut_to = _cut_from


func _hold_volumes() -> void:
	_vol_from = _player.volume_linear
	_vol_to = _vol_from
	_spare_from = _spare.volume_linear
	_spare_to = _spare_from


#Blends from the held values to the goals over one step: the loop on a sine curve easing out rising and in falling,
#the spare on a sine curve, the cutoff in log2 space. Off the tree the goals apply at once.
func _run_blend() -> void:
	if not is_inside_tree():
		_blend_at(1.0)
		return
	if _blend == null or not _blend.is_valid():
		_blend = create_tween().set_loops()
		_blend.tween_method(_blend_at, 0.0, 1.0, 1.0 / tuning.step_hz)
		_blend.loop_finished.connect(_end_blend.unbind(1))
	_blend.stop()
	_blend.play()


func _blend_at(t: float) -> void:
	var a: float = t * PI * 0.5
	_player.volume_linear = lerpf(_vol_from, _vol_to, sin(a) if _vol_rise else 1.0 - cos(a))
	_spare.volume_linear = lerpf(_spare_from, _spare_to, 0.5 - 0.5 * cos(t * PI))
	_set_cut_log(lerpf(_cut_from, _cut_to, t))


func _end_blend() -> void:
	_hold()
	_blend.pause()


func _set_cut_log(octave: float) -> void:
	_cut_live = pow(2.0, octave)
	MapAudioBuses.set_cutoff(MapAudioBuses.VEHICLE, _cut_live)


func _apply(dt: float) -> void:
	if _level <= 0.0 and _goal <= 0.0:
		_drop_spare()
		if _player.playing and _player.volume_linear > 0.0:
			_ease(0.0)
			return
		if _player.playing:
			_player.stop()
		return
	if not _player.playing:
		var stream: AudioStream = load(LOOP_PATH) as AudioStream if ResourceLoader.exists(LOOP_PATH) else null
		if stream == null:
			return
		_player.stream = stream
		_player.volume_linear = 0.0
		last_offset = MapLoopSeams.start_at(LOOP_PATH, stream.get_length(), tuning.wrap_lead(tuning.step_hz), rng.randf())
		_player.play(last_offset)
	if _xfade >= 1.0:
		check_wrap()
	else:
		_xfade = minf(_xfade + dt / tuning.wrap_fade_sec, 1.0)
	var v: float = _level * db_to_linear(tuning.gain_db)
	var x: float = _xfade * PI * 0.5
	if _spare.playing:
		if _xfade >= 1.0 and _spare.volume_linear <= 0.0:
			_drop_spare()
		else:
			_ease_spare(0.0 if _xfade >= 1.0 else v * cos(x))
	_ease(v * sin(x))


#Once the loop passes the wrap point of a MapLoopSeams file, starts it again at its head on the spare player, which
#becomes the heard one, and crossfades the two over Wrap Fade Sec; pos 0 or more stands in for the playback position.
#True when it crossed.
func check_wrap(pos: float = -1.0) -> bool:
	if _xfade < 1.0 or not _player.playing or _player.stream == null:
		return false
	var path: String = _player.stream.resource_path
	var at: float = pos if pos >= 0.0 else _player.get_playback_position()
	if not MapLoopSeams.wraps(path, at, _player.stream.get_length(), tuning.wrap_lead(tuning.step_hz)):
		return false
	var old: AudioStreamPlayer = _player
	_player = _spare
	_spare = old
	_player.stream = old.stream
	_player.volume_linear = 0.0
	_player.play(MapLoopSeams.head(path))
	_xfade = 0.0
	_hold_volumes()
	return true


#Sets the spare goal to linear volume v for the step blend.
func _ease_spare(v: float) -> void:
	_spare_from = _spare.volume_linear
	_spare_to = v


func _drop_spare() -> void:
	_xfade = 1.0
	if _spare.playing or _spare.stream != null:
		_spare.stop()
		_spare.stream = null
	_spare.volume_linear = 0.0
	_spare_from = 0.0
	_spare_to = 0.0


#Linear horn volume for a departure gain depart while the loop plays at level: Horn Db times depart squared, capped
#by the loop level with Horn Floor under it.
static func horn_volume(depart: float, level: float) -> float:
	var tn: MapTrainSoundTuning = MapTrainSoundTuning.shared()
	return minf(depart * depart, maxf(level, tn.horn_floor)) * db_to_linear(tn.horn_db)


func _sound_horn(depart: float) -> void:
	var path: String = HORN_PATHS[rng.randi() % HORN_PATHS.size()]
	var stream: AudioStream = load(path) as AudioStream if ResourceLoader.exists(path) else null
	if stream == null:
		return
	_horn_wait = tuning.horn_gap_sec
	var v: float = horn_volume(depart, _level)
	if _horn_tween != null and _horn_tween.is_valid():
		_horn_tween.kill()
	_horn_tween = null
	_horn.stream = stream
	_horn.volume_linear = 0.0 if is_inside_tree() else v
	_horn.play()
	if is_inside_tree():
		_horn_tween = create_tween()
		_horn_tween.tween_property(_horn, "volume_linear", v, tuning.horn_rise_sec).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT)


#Sets the loop goal to linear volume v for the step blend.
func _ease(v: float) -> void:
	_vol_from = _player.volume_linear
	_vol_to = v
	_vol_rise = v > _vol_from
