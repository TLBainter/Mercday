class_name MapStings extends Node
#Music stings over the map on the Sting bus. A step_sec() timer reads the nation under the camera target and counts
#down in real seconds: the first sting comes first_sec() after the map opens or the nation changes, then one every
#next_sec(). A nation change starts a fresh first delay; open sea and a nation without stings hold no countdown. Each
#fire plays a random segment of a sting from the nation's collection at the row volume plus gain_db(): a sine
#fade_in_sec() fade in, hold_sec() at full volume and a sine fade_out_sec() fade out that ends at least end_gap_sec()
#before the file end; a short file shortens the hold first, then the fades. The timings and gain are the Sting rows of
#MapAmbienceTuning. A played sting keeps played_scale() of its weight until every sting of its collection has played,
#then the weights reset. A cover (a GUI frame or the menu) holds the countdown and fades a playing sting out over
#fade_out_sec(); hiding the map stops the timer and does the same. presence() tells the ambience bed how far a sting
#has faded in, so the bed can duck under it.

var table: MapStingTable = null
#segment() of the last sting fired.
var last_segment: Dictionary = {}
var _view: CanvasItem = null
#Returns the nation short name the next sting is picked for.
var _nation_of: Callable = Callable()
var _timer: Timer = null
var _player: AudioStreamPlayer = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _covered: bool = false
var _shown: bool = false
#Nation of the last step and the seconds left to the next sting; -1 when no countdown runs.
var _nation: String = ""
var _left: float = -1.0
#short name -> PackedFloat32Array of live weights and PackedByteArray of played flags.
var _weights: Dictionary = {}
var _played: Dictionary = {}
var _fade: Tween = null
#Linear volume of the sting playing once faded in.
var _full: float = 0.0
#Nation, collection index and res path of the next sting, whose stream loads on a thread; index -1 when none waits.
var _next_nation: String = ""
var _next_i: int = -1
var _next_path: String = ""


func _init() -> void:
	_rng.randomize()
	_timer = Timer.new()
	_timer.wait_time = step_sec()
	_timer.timeout.connect(step)
	add_child(_timer)
	_player = AudioStreamPlayer.new()
	_player.bus = MapAudioBuses.STING
	add_child(_player)


#view drives open and hide through its visibility; t defaults to the sheet table.
func setup(view: CanvasItem, nation_of: Callable, t: MapStingTable = null) -> void:
	table = t if t != null else MapStingTable.load_default()
	_nation_of = nation_of
	_view = view
	view.visibility_changed.connect(_on_visibility)
	_on_visibility()


static func camera_nation(cam: MapCamera) -> String:
	return MapNations.short_name_of(MapData.nation_at_img(cam.target()))


func set_seed(s: int) -> void:
	_rng.seed = s


func set_covered(on: bool) -> void:
	if on == _covered:
		return
	_covered = on
	if on and _player.playing:
		_tween_to(0.0, fade_out_sec(), true)


func first_delay() -> float:
	return _rng.randf_range(first_sec().x, first_sec().y)


func next_delay() -> float:
	return _rng.randf_range(next_sec().x, next_sec().y)


func timer() -> Timer:
	return _timer


func player() -> AudioStreamPlayer:
	return _player


#0..1 share of its full volume the sting plays at; 0 when none plays.
func presence() -> float:
	if not _player.playing or _full <= 0.0:
		return 0.0
	return clampf(_player.volume_linear / _full, 0.0, 1.0)


#Seconds to the next sting; -1 when no countdown runs.
func time_left() -> float:
	return _left


func weight_of(nation: String, i: int) -> float:
	var w: PackedFloat32Array = _weights_of(nation)
	return w[i] if i >= 0 and i < w.size() else 0.0


#One timer step of dt seconds (below 0 for step_sec()): a nation change restarts the first delay, else the countdown
#runs and fires at 0 once the next sting's stream has loaded.
func step(dt: float = -1.0) -> void:
	if dt < 0.0:
		dt = step_sec()
	if _covered:
		return
	var nation: String = _current_nation()
	if nation != _nation:
		_restart(nation)
		return
	if _left < 0.0:
		return
	_left = maxf(_left - dt, 0.0)
	if _left > 0.0:
		return
	if _next_i < 0 or _next_nation != nation:
		_queue(nation)
	if _loading():
		return
	fire()
	_left = next_delay()
	if _next_i < 0:
		_queue(nation)


func _current_nation() -> String:
	return str(_nation_of.call()) if _nation_of.is_valid() else ""


#A fresh first delay for nation, or no countdown when it has no stings.
func _restart(nation: String) -> void:
	_nation = nation
	var has: bool = table != null and not table.collection(nation).is_empty()
	_left = first_delay() if has else -1.0
	if has:
		_queue(nation)


#Picks the next sting of nation and starts loading its stream on a thread.
func _queue(nation: String) -> void:
	_next_nation = nation
	_next_i = -1
	_next_path = ""
	var list: Array = table.collection(nation) if table != null else []
	var i: int = pick(nation) if not list.is_empty() else -1
	if i < 0:
		return
	var path: String = str(list[i]["file"])
	if not ResourceLoader.exists(path) or ResourceLoader.load_threaded_request(path, "AudioStream") != OK:
		return
	_next_i = i
	_next_path = path


#True while the next sting's stream still loads.
func _loading() -> bool:
	return not _next_path.is_empty() \
		and ResourceLoader.load_threaded_get_status(_next_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS


#Plays the next sting for the nation under the camera; returns its res path, empty when nothing played. A sting not
#queued for the nation is queued first and waits for its stream.
func fire() -> String:
	var nation: String = _current_nation()
	var list: Array = table.collection(nation) if table != null else []
	if list.is_empty() or _player.playing or _covered:
		return ""
	if _next_nation != nation or _next_i < 0 or _next_i >= list.size() or str(list[_next_i]["file"]) != _next_path:
		_queue(nation)
	var i: int = _next_i
	var path: String = _next_path
	_next_i = -1
	_next_path = ""
	var stream: AudioStream = ResourceLoader.load_threaded_get(path) as AudioStream if i >= 0 else null
	if stream == null:
		push_warning("MapStings: cannot load a sting of %s" % nation)
		return ""
	var row: Dictionary = list[i]
	mark_played(nation, i)
	last_segment = segment(stream.get_length(), _rng.randf_range(hold_sec().x, hold_sec().y), _rng.randf())
	_full = full_volume(float(row["db"]))
	_player.stream = stream
	_player.volume_linear = 0.0
	_player.play(float(last_segment["from"]))
	_kill_fade()
	if is_inside_tree():
		_fade = create_tween()
		_fade.tween_property(_player, "volume_linear", _full, last_segment["fade_in"]) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_fade.tween_interval(last_segment["hold"])
		_fade.tween_property(_player, "volume_linear", 0.0, last_segment["fade_out"]) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_fade.tween_callback(_player.stop)
	else:
		_player.volume_linear = _full
	return str(row["file"])


#The part of a file of length seconds a sting plays: {from, fade_in, hold, fade_out, total} in seconds, ending at least
#end_gap_sec() before the file end. A file with room for fade_in_sec() + hold + fade_out_sec() plays that span from start_t
#of its spare length; a shorter file plays from its start with the hold cut to fit, and the fades scaled down when even
#they do not fit.
static func segment(length: float, hold: float, start_t: float) -> Dictionary:
	var room: float = maxf(length - end_gap_sec(), 0.0)
	var fades: float = fade_in_sec() + fade_out_sec()
	var from: float = 0.0
	var scale: float = 1.0
	if room >= fades + hold:
		from = clampf(start_t, 0.0, 1.0) * (room - fades - hold)
	elif room >= fades:
		hold = room - fades
	else:
		hold = 0.0
		scale = room / fades
	return {"from": from, "fade_in": fade_in_sec() * scale, "hold": hold, "fade_out": fade_out_sec() * scale,
		"total": fades * scale + hold}


#Linear volume a sting row plays at once faded in.
static func full_volume(row_db: float) -> float:
	return db_to_linear(row_db + gain_db())


#Weighted index into the nation's collection; -1 when it has none.
func pick(nation: String) -> int:
	var w: PackedFloat32Array = _weights_of(nation)
	var total: float = 0.0
	for x: float in w:
		total += x
	if w.is_empty() or total <= 0.0:
		return -1
	var r: float = _rng.randf() * total
	for i: int in range(w.size()):
		r -= w[i]
		if r < 0.0:
			return i
	return w.size() - 1


func mark_played(nation: String, i: int) -> void:
	var w: PackedFloat32Array = _weights_of(nation)
	if i < 0 or i >= w.size():
		return
	var flags: PackedByteArray = _played[nation]
	flags[i] = 1
	w[i] = float(table.collection(nation)[i]["weight"]) * played_scale()
	_weights[nation] = w
	_played[nation] = flags
	if not flags.has(0):
		_weights.erase(nation)
		_played.erase(nation)


func _weights_of(nation: String) -> PackedFloat32Array:
	if not _weights.has(nation):
		var w: PackedFloat32Array = PackedFloat32Array()
		var list: Array = table.collection(nation) if table != null else []
		for row: Dictionary in list:
			w.append(float(row["weight"]))
		var flags: PackedByteArray = PackedByteArray()
		flags.resize(w.size())
		_weights[nation] = w
		_played[nation] = flags
	return _weights[nation]


#The live volume tween of the sting, null when none.
func fade() -> Tween:
	return _fade if _fade != null and _fade.is_valid() else null


#Opening the map starts the step timer and a first delay for the nation in view; hiding it stops the timer and fades
#the sting out.
func _on_visibility() -> void:
	var shown: bool = _view != null and _view.is_visible_in_tree()
	if shown == _shown:
		return
	_shown = shown
	if shown:
		_restart(_current_nation())
		_timer.start(step_sec())
		return
	_timer.stop()
	_left = -1.0
	_nation = ""
	if _player.playing:
		_tween_to(0.0, fade_out_sec(), true)


#Tweens the sting's linear volume to v over dur on a sine curve; stop ends the sting when the tween lands. Off the tree
#it acts at once.
func _tween_to(v: float, dur: float, stop: bool) -> void:
	_kill_fade()
	if not is_inside_tree():
		_player.volume_linear = v
		if stop:
			_player.stop()
		return
	_fade = create_tween()
	_fade.tween_property(_player, "volume_linear", v, dur).set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT if v > _player.volume_linear else Tween.EASE_IN)
	if stop:
		_fade.tween_callback(_player.stop)


func _kill_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null


#Seconds range of the first delay, from the Sting First Min Sec and Sting First Max Sec rows.
static func first_sec() -> Vector2:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return Vector2(t.sting_first_min_sec, maxf(t.sting_first_max_sec, t.sting_first_min_sec))


#Seconds range between stings, from the Sting Next Min Sec and Sting Next Max Sec rows.
static func next_sec() -> Vector2:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return Vector2(t.sting_next_min_sec, maxf(t.sting_next_max_sec, t.sting_next_min_sec))


#Seconds range of the hold at full volume, from the Sting Hold Min Sec and Sting Hold Max Sec rows.
static func hold_sec() -> Vector2:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return Vector2(t.sting_hold_min_sec, maxf(t.sting_hold_max_sec, t.sting_hold_min_sec))


#Seconds between nation reads and countdown steps.
static func step_sec() -> float:
	return MapAmbienceTuning.shared().sting_step_sec


#Share of its weight a played sting keeps until its collection has played through.
static func played_scale() -> float:
	return MapAmbienceTuning.shared().sting_played_scale


#Seconds a sting ends before its file end at least.
static func end_gap_sec() -> float:
	return MapAmbienceTuning.shared().sting_end_gap_sec


static func gain_db() -> float:
	return MapAmbienceTuning.shared().sting_gain_db


static func fade_in_sec() -> float:
	return MapAmbienceTuning.shared().sting_fade_in_sec


static func fade_out_sec() -> float:
	return MapAmbienceTuning.shared().sting_fade_out_sec
