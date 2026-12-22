class_name MapAmbience extends Node
#Positional ambience of the map. MapAmbienceEmitters holds baked emitter rects per loop file; every Score Sec the
#listener scores them and the Top Files loudest files play on a fixed MapAmbienceVoices pool of 2D players, panned by
#the engine from their nearest point. Every MapAmbience.tsv and MapAmbienceNeutral.tsv file is requested on a loader
#thread at setup and held once loaded. Values in Title Case come from MapAmbienceTuning.
#Listener: the camera target moved Mouse Weight of the way toward the ground point under the cursor. Reach: the view
#width times Range Views, so a zoom out widens it. Score of a file: emitter gain times (1 - distance / reach) to Falloff
#Power, its day and night files crossed on the ambience night share (MapAmbienceTuning.night_at of the shown minute),
#its snowy files where the climate is snowy, balanced over the view rect by MapAmbienceEmitters.balance_gain.
#Goal of a voice: score times the file's level, times the weather mask on the Land and Point of Interest buses (toward
#Weather Mask Gain), the cover gain and the sting duck (toward Sting Duck Gain). A file that leaves the top keeps its
#player and loop for Linger Sec while it falls silent, so a return never restarts it; while held it ranks with Keep Db.
#Glide: every frame each voice moves toward its goal in dB over a span of Glide Span Db per glide time, Glide Slow Sec on
#a still camera down to Glide Fast Sec at Fast Pan, and never more than Max Step Db a frame at audible levels. A jump of
#Jump Views or more scores at once and glides at Glide Fast Sec for Jump Fast Sec.
#The neutral Land loop of the listener's nation always plays as the base layer at Neutral Gain.
#While a GUI frame covers the map the bus heard loudest when it opened keeps Cover Primary Gain, every other Cover Gain,
#and every bus low-pass moves toward Cover Hz; covered_changed tells the weather and sting players. The weather level
#low-passes the Land and Point of Interest buses toward Weather Mask Hz. A hidden map fades every voice over Hide Fade
#Sec. Each score eases the map sound buses to the MapZoomVolume gain of the camera zoom.
#While the campaign clock is paused every voice fades toward Pause Gain, Pause Creature Gain on a Creature row, over
#real seconds (MapAmbiencePause), and back to full on resume.

signal covered_changed(on: bool)

const BUSES: Array[StringName] = [MapAudioBuses.WATER, MapAudioBuses.LAND, MapAudioBuses.POI]
const BUILD_USEC: int = 3000
const WRAP_SLACK_SEC: float = 0.25
const NEUTRAL_CLASS: String = "neutral"
const OFF_MAP: Vector2 = Vector2(-1.0, -1.0)

var table: MapAmbienceTable = null
var neutral: MapAmbienceNeutralTable = null
var tuning: MapAmbienceTuning = null
var classifier: MapAmbienceClassifier = null
var emitters: MapAmbienceEmitters = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var stings: MapStings = null
var warm: MapAmbienceWarm = MapAmbienceWarm.new()
#Quiets the voices while clock (GameState.clock when null) is paused, stepped by real seconds each frame.
var pause_fade: MapAmbiencePause = MapAmbiencePause.new()
var clock: ClockRunner = null
var plays: int:
	get:
		return _voices.plays
#Cost of the last score in usec and the emitter distance checks it ran.
var last_score_usec: int = 0
var last_checks: int = 0
var _voices: MapAmbienceVoices = null
var _view: MapView = null
var _camera: MapCamera = null
var _day: MapDayNight = null
var _active: bool = false
var _covered: bool = false
var _primary: StringName = &""
var _noted: Dictionary = {}
var _zoom_tween: Tween = null
var _zoom_live: float = 1.0
var _pace: float = 1.0
var _class: String = ""
var _speed: float = 0.0
var _hold_left: float = 0.0
var _seen_at: Vector2 = Vector2.ZERO
var _seen_w: float = 0.0
var _fast_left: float = 0.0
var _score_t: float = 0.0
var _score_due: bool = true
var _listener: Vector2 = Vector2.ZERO
var _cut: PackedFloat32Array = PackedFloat32Array()
#Underlay file id per nation * 4 + night * 2 + cold; -1 where no neutral row fits.
var _underlay: Dictionary = {}
var _real_usec: int = -1


func _init() -> void:
	_voices = MapAmbienceVoices.new(2 * MapAmbienceTuning.shared().top_files + 4)
	_voices.rng = rng
	add_child(_voices)
	_cut.resize(BUSES.size())
	_cut.fill(MapAudioBuses.OPEN_HZ)


func _ready() -> void:
	set_process(_active)


func setup(view: MapView, camera: MapCamera, day: MapDayNight) -> void:
	_view = view
	_camera = camera
	_day = day
	if table == null:
		table = MapAmbienceTable.load_default()
	if neutral == null:
		neutral = MapAmbienceNeutralTable.shared()
	if classifier == null:
		var sim: MapWeatherSim = MapWeather.sim()
		classifier = MapAmbienceClassifier.load_default(sim.climate if sim != null else null)
	if emitters == null:
		emitters = MapAmbienceEmitters.new()
		emitters.begin(classifier, table)
	preload_streams()
	view.visibility_changed.connect(_refresh)
	camera.moved.connect(_wake)
	GuiFrameStack.add_changed_hook(_refresh)
	view.covered_changed.connect(_refresh.unbind(1))
	_refresh()


func _exit_tree() -> void:
	_voices.reap(true)
	if _view != null:
		GuiFrameStack.remove_changed_hook(_refresh)


func _refresh() -> void:
	set_active(_view.is_visible_in_tree() and not _view.is_quiet())
	set_covered(_view.is_covered())


func _tuning() -> MapAmbienceTuning:
	if tuning == null:
		tuning = MapAmbienceTuning.shared()
	return tuning


#Visible map: the listener is current and the next frame scores. Hidden: every voice fades out over Hide Fade Sec and
#the frame step stops once all are silent.
func set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	MapAmbienceLog.set_active(on, _voices)
	_voices.set_listening(on)
	_seen_w = 0.0
	_score_due = true
	set_process(true)


func is_active() -> bool:
	return _active


#Finishes the emitter build at once and scores on the next step.
func finish_cycle() -> void:
	if emitters != null and not emitters.is_ready():
		emitters.build_step(1 << 62)
	_score_due = true


#Covered (a GUI frame over the map): every voice keeps playing, ducked and low-passed (cover_gain, cover_hz). The bus
#heard loudest at the change is the primary one.
func set_covered(on: bool) -> void:
	if on == _covered:
		return
	_covered = on
	_primary = _loudest_bus() if on else &""
	covered_changed.emit(on)
	_score_due = true


func is_covered() -> bool:
	return _covered


#Bus that keeps Cover Primary Gain under the cover; blank when uncovered or none plays.
func primary_bus() -> StringName:
	return _primary


#Share of its level a voice on bus keeps: Cover Primary Gain on the primary bus and Cover Gain on the rest while
#covered, else 1.
func cover_gain(bus: StringName) -> float:
	if not _covered:
		return 1.0
	return _tuning().cover_primary_gain if bus == _primary else _tuning().cover_gain


#Low-pass cutoff every bus moves toward: Cover Hz while covered, else OPEN_HZ.
func cover_hz() -> float:
	return _tuning().cover_hz if _covered else MapAudioBuses.OPEN_HZ


#Heard linear level of a sound outside this node (the Weather bus), so a cover can pick it as the primary bus.
func note_presence(bus: StringName, level: float) -> void:
	_noted[bus] = maxf(level, 0.0)


func _bus_level(bus: StringName) -> float:
	if not BUSES.has(bus):
		return float(_noted.get(bus, 0.0))
	var top: float = 0.0
	for i: int in _voices.size():
		var f: int = _voices.file_of(i)
		if f >= 0 and emitters.file_bus[f] == bus:
			top = maxf(top, _voices.level_of(i))
	return top


func _loudest_bus() -> StringName:
	var best: StringName = &""
	var top: float = 0.0
	for bus: StringName in BUSES:
		var v: float = _bus_level(bus) if emitters != null else 0.0
		if v > top:
			top = v
			best = bus
	for bus: StringName in _noted:
		var v: float = _bus_level(bus)
		if v > top:
			top = v
			best = bus
	return best


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	step_pause(0.0 if _real_usec < 0 else float(now - _real_usec) / 1000000.0)
	_real_usec = now
	step(delta)


#Moves the pause gains over dt real seconds toward the clock's paused or running targets and hands them to the voices.
func step_pause(dt: float) -> void:
	pause_fade.step(dt, clock_paused())
	_voices.pause_gain = pause_fade.gain(false)
	_voices.pause_creature_gain = pause_fade.gain(true)


#False while the view keeps the scene live through a paused clock.
func clock_paused() -> bool:
	if _view != null and _view.live_paused:
		return false
	var c: ClockRunner = clock if clock != null else GameState.clock
	return c != null and c.speed == ClockRunner.Speed.PAUSE


#One frame of delta seconds: builds the emitters within BUILD_USEC until ready, watches the camera, scores every Score
#Sec (at once after a jump or a change of state) and glides every voice.
func step(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	if emitters != null and not emitters.is_ready():
		emitters.build_step(BUILD_USEC)
		return
	if not _active:
		_voices.begin_wants()
		_glide(dt, _tuning().glide_span_db / maxf(_tuning().hide_fade_sec, 0.01), 0.0)
		if not _sounding():
			_voices.reap(true)
			set_process(false)
		return
	if _camera == null or emitters == null:
		return
	_watch(dt)
	_score_t += dt
	if _score_due or _score_t >= _tuning().score_sec:
		tick_now()
	_glide(dt, _tuning().glide_span_db / glide_sec(), _tuning().linger_sec)


#Wakes the frame step when the camera moves.
func _wake() -> void:
	if _active:
		set_process(true)


#Pan speed in view widths a second, eased over Raw Window Sec; a move of Jump Views or more counts as a jump.
func _watch(dt: float) -> void:
	var t: MapAmbienceTuning = _tuning()
	var at: Vector2 = _camera.target()
	var w: float = _camera.view_rect_img().size.x
	var d: float = 0.0
	if _seen_w > 0.0 and w > 0.0:
		d = ((at - _seen_at).length() + absf(w - _seen_w)) / w
	_seen_at = at
	_seen_w = w
	_fast_left = maxf(_fast_left - dt, 0.0)
	_hold_left = t.glide_hold_sec if d > 0.0 else maxf(_hold_left - dt, 0.0)
	if d >= t.jump_views:
		_fast_left = t.jump_fast_sec
		_score_due = true
		d = 0.0
	if dt > 0.0:
		_speed = lerpf(_speed, d / dt, 1.0 - exp(-dt / maxf(t.raw_window_sec, 0.001)))
	_pace = pace_of(_speed)


#Glide time of a voice: Glide Slow Sec on a still camera, Glide Pan Sec at Still Pan and for Glide Hold Sec after a move,
#down to Glide Fast Sec at Fast Pan or after a jump.
func glide_sec() -> float:
	var t: MapAmbienceTuning = _tuning()
	if _fast_left > 0.0:
		return t.glide_fast_sec
	var speed: float = maxf(_speed, t.still_pan) if _hold_left > 0.0 else _speed
	if speed < t.still_pan:
		return lerpf(t.glide_slow_sec, t.glide_pan_sec, smoothstep(0.0, t.still_pan, speed))
	return lerpf(t.glide_pan_sec, t.glide_fast_sec, smoothstep(t.still_pan, t.fast_pan, speed))


func pan_speed() -> float:
	return _speed


func listener() -> Vector2:
	return _listener


#Scores the emitters from the listener now and sets every voice's goal and pan.
func tick_now() -> void:
	if _camera == null or emitters == null or not emitters.is_ready():
		return
	var t0: int = Time.get_ticks_usec()
	var t: MapAmbienceTuning = _tuning()
	_score_t = 0.0
	_score_due = false
	poll_streams()
	if _view != null:
		set_covered(_view.is_covered())
	if _covered and _bus_level(_primary) <= 0.0:
		_primary = _loudest_bus()
	var zoom_t: float = MapCityVolume.zoom_t(_camera.zoom())
	ease_zoom_volume(MapZoomVolume.gain(zoom_t))
	var w: float = maxf(_camera.view_rect_img().size.x, 1.0)
	var cursor: Vector2 = _view.cursor_img() if _view != null else OFF_MAP
	_listener = _camera.target()
	if cursor.x >= 0.0:
		_listener = _listener.lerp(cursor, t.mouse_weight)
	var night: float = t.night_at(MapDayNight.of_day(_day.shown_minute())) if _day != null else 0.0
	var mouse: Vector2 = cursor if cursor.x >= 0.0 else Vector2(INF, INF)
	emitters.set_settlement(_camera.target(), mouse, w, zoom_t, _hovered_settlement(), w * t.range_views)
	emitters.set_balance(_camera.view_rect_img(), t)
	for i: int in _voices.size():
		emitters.hold(_voices.file_of(i))
	var n: int = emitters.score(_listener, w * t.range_views, night, t.falloff_power, classifier)
	last_checks = emitters.checks
	MapAmbienceLog.tick(emitters, _listener, w * t.range_views, night,
		classifier != null and classifier.snowy_peek(_listener), n, _voices)
	var screen: float = _screen_width()
	var duck: float = lerpf(1.0, t.sting_duck_gain, sting_presence())
	var mask: float = lerpf(1.0, t.weather_mask_gain, weather_mask())
	var lead: float = t.wrap_fade_sec + t.score_sec + WRAP_SLACK_SEC
	var under: int = _underlay_file(night)
	var under_goal: float = t.neutral_gain if under >= 0 else 0.0
	_voices.begin_wants()
	var best: float = 0.0
	_class = ""
	for i: int in n:
		var f: int = emitters.top_file[i]
		if emitters.file_stack[f] == 1 and _voices.holder(emitters.stack_base(f)) < 0:
			continue
		var bus: StringName = emitters.file_bus[f]
		var goal: float = emitters.top_heard[i] * cover_gain(bus) * duck * (1.0 if bus == MapAudioBuses.WATER else mask)
		if f == under:
			goal = maxf(goal, under_goal * emitters.file_lin[f] * cover_gain(bus) * duck * mask)
			under = -1
		var x: float = (emitters.top_at[i].x - _listener.x) / w * screen
		if _voices.want(f, goal, x, stream_of(emitters.file_path[f]), bus, lead, emitters.file_creature[f] == 1) \
				and goal > best:
			best = goal
			_class = emitters.file_class[f]
	if under >= 0 and under_goal > 0.0:
		var g: float = under_goal * emitters.file_lin[under] * cover_gain(MapAudioBuses.LAND) * duck * mask
		_voices.want(under, g, 0.0, stream_of(emitters.file_path[under]), MapAudioBuses.LAND, lead,
			emitters.file_creature[under] == 1)
	_voices.check_wraps(lead)
	last_score_usec = Time.get_ticks_usec() - t0


#Neutral Land loop at the listener: its nation, the shown night and its snow, cached per state.
func _underlay_file(night: float) -> int:
	if neutral == null or classifier == null:
		return -1
	var nation: int = classifier.nation_at(_listener)
	var nt: bool = night >= 0.5
	var cold: bool = classifier.snowy(_listener)
	var key: int = nation * 4 + (2 if nt else 0) + (1 if cold else 0)
	var f: Variant = _underlay.get(key)
	if f == null:
		var rows: Array[Dictionary] = neutral.pick(MapAudioBuses.LAND, nation, nt, cold)
		f = emitters.extra_file(rows[0], NEUTRAL_CLASS) if not rows.is_empty() else -1
		_underlay[key] = f
	return int(f)


func _screen_width() -> float:
	if _view != null and _view.size.x > 0.0:
		return _view.size.x
	return get_viewport().get_visible_rect().size.x if is_inside_tree() else 1920.0


#Settlement index under the cursor when it has an ambience class; -1 otherwise.
func _hovered_settlement() -> int:
	if _view == null or _view.highlight() == null:
		return -1
	var h: Vector2i = _view.highlight().hovered()
	if h.x != MapGroupState.Kind.SETTLEMENT:
		return -1
	var i: int = MapSettlements.index_from_pick(h.y)
	var rec: Dictionary = MapSettlements.load_default().record(i)
	return i if MapAmbienceClassifier.SETTLE_KIND.has(String(rec.get("kind", ""))) else -1


#Glides every voice over dt at rate dB a second, steps the bus low-passes and clears finished loop hand-offs.
func _glide(dt: float, rate: float, linger: float) -> void:
	var t: MapAmbienceTuning = _tuning()
	_voices.step(dt, rate, t.max_step_db, t.wrap_fade_sec, linger)
	var weather: float = weather_hz(weather_mask())
	for b: int in BUSES.size():
		var bus: StringName = BUSES[b]
		var hz: float = cover_hz() if bus == MapAudioBuses.WATER else minf(cover_hz(), weather)
		_cut[b] = MapAudioBuses.step_cutoff(_cut[b], hz, dt, t.cutoff_octaves_per_sec)
		if _cut[b] >= MapAudioBuses.OPEN_HZ - 1.0:
			_cut[b] = MapAudioBuses.OPEN_HZ
		MapAudioBuses.set_cutoff(bus, _cut[b], emitters != null and _bus_level(bus) > 0.0)
	_voices.reap()


func _sounding() -> bool:
	for i: int in _voices.size():
		if _voices.file_of(i) >= 0:
			return true
	return false


#Steps the voices by delta seconds with no camera watch or score, and the zoom volume tween with them.
func advance(delta: float) -> void:
	_glide(maxf(delta, 0.0), _tuning().glide_span_db / glide_sec(), _tuning().linger_sec)
	if _zoom_tween != null and _zoom_tween.is_valid() and _zoom_tween.is_running():
		_zoom_tween.custom_step(delta)


#Weather mask 0..1 from the heard Weather bus level, eased.
func weather_mask() -> float:
	return smoothstep(0.0, 1.0, clampf(float(_noted.get(MapAudioBuses.WEATHER, 0.0)), 0.0, 1.0))


#Bus low-pass cutoff under weather mask w; OPEN_HZ with none.
static func weather_hz(w: float) -> float:
	return MapAudioBuses.OPEN_HZ * pow(MapAmbienceTuning.shared().weather_mask_hz / MapAudioBuses.OPEN_HZ, w)


#Seconds between scores (Score Sec), for callers without an instance.
static func sample_sec() -> float:
	return MapAmbienceTuning.shared().score_sec


#Share 0..1 of its full volume a map sting plays at; 0 when none plays.
func sting_presence() -> float:
	return stings.presence() if stings != null and is_instance_valid(stings) else 0.0


#Class of the loudest file at the last score; blank when none plays.
func current_class() -> String:
	return _class


#True when a voice holds the file of path.
func plays_file(path: String) -> bool:
	if emitters == null:
		return false
	var file: String = path.get_file()
	for i: int in _voices.size():
		var f: int = _voices.file_of(i)
		if f >= 0 and _voices.goal_of(i) > 0.0 and emitters.file_path[f].get_file() == file:
			return true
	return false


#Class of the loudest wanted voice on bus; blank when none.
func held_class(bus: StringName) -> String:
	if emitters == null:
		return ""
	var best: float = 0.0
	var out: String = ""
	for i: int in _voices.size():
		var f: int = _voices.file_of(i)
		if f >= 0 and emitters.file_bus[f] == bus and _voices.goal_of(i) > best \
				and emitters.file_class[f] != NEUTRAL_CLASS:
			best = _voices.goal_of(i)
			out = emitters.file_class[f]
	return out


#Requests every table and neutral file on a loader thread.
func preload_streams() -> void:
	var all: PackedStringArray = table.paths() if table != null else PackedStringArray()
	if neutral != null:
		all.append_array(neutral.paths())
	warm.request(all)


#Collects the loads that finished since the last call.
func poll_streams() -> void:
	warm.poll()


#The stream at path once loaded (MapAmbienceWarm.stream_of).
func stream_of(path: String) -> AudioStream:
	return warm.stream_of(path)


func failed(path: String) -> bool:
	return warm.failed(path)


#Rise time multiplier at a camera pan speed in view widths a second: Pace Still at Still Pan and under, Pace Fast at
#Fast Pan and over.
static func pace_of(speed: float) -> float:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return lerpf(t.pace_still, t.pace_fast, smoothstep(t.still_pan, t.fast_pan, maxf(speed, 0.0)))


func fade_pace() -> float:
	return _pace


#Sets the rise time multiplier the weather sound reads; the next camera watch sets it from the pan speed.
func set_fade_pace(pace: float) -> void:
	_pace = maxf(pace, 0.01)


#Eases the map sound buses from the gain last set to g over Score Sec on a sine curve; off the tree it sets g at once.
func ease_zoom_volume(g: float) -> void:
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	_zoom_tween = null
	if not is_inside_tree() or is_equal_approx(g, _zoom_live):
		_set_zoom_volume(g)
		return
	_zoom_tween = create_tween()
	_zoom_tween.tween_method(_set_zoom_volume, _zoom_live, g, _tuning().score_sec).set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)


func _set_zoom_volume(g: float) -> void:
	_zoom_live = g
	MapZoomVolume.apply(g)


func voices() -> MapAmbienceVoices:
	return _voices


func players() -> Array[AudioStreamPlayer2D]:
	return _voices.players()


#Loop player p plays; null when none.
func source_of(p: AudioStreamPlayer2D) -> AudioStream:
	var i: int = _voices.players().find(p)
	return _voices.stream_at(i) if i >= 0 else null
