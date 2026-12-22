class_name MapAmbienceVoices extends Node2D
#Fixed pool of positional ambience players under one AudioListener2D. A file keeps its player while it stays wanted or
#lingers: a player that falls silent keeps its file for Linger Sec, so a return resumes the loop where it is. A new file
#takes a free player, else the one silent longest. Each frame a player's volume glides toward its goal in dB at the rate
#given, TAIL times faster under MapFadeCurve.KNEE_LIN, and above it never moves more than Max Step Db in one frame. A
#rise starts at FLOOR_LIN. Players sit at a smoothed x offset from the listener, so the engine pans them. At the wrap
#point of a MapLoopSeams file the loop crosses on equal-power curves into a fresh copy of itself from its head.

#A player's own loop restarting within this many seconds of its stop counts as a restart.
const RESTART_SEC: float = 10.0
const FLOOR_LIN: float = 0.001
#Seconds the x offset of a player takes to close most of its gap.
const PAN_SEC: float = 0.25
const FAR: float = 1.0e7

#Counters: loops started, restarts of a file stopped within RESTART_SEC, wrap crossings.
var plays: int = 0
var restarts: int = 0
var wraps: int = 0
#Largest one-frame dB move of a player at or above KNEE_LIN since the last reset_watch.
var top_step_db: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
#Gain on top of each glided level: pause_creature_gain on a creature file's player, pause_gain on the rest.
var pause_gain: float = 1.0
var pause_creature_gain: float = 1.0

var _players: Array[AudioStreamPlayer2D] = []
var _listener: AudioListener2D = null
var _src: Array[AudioStream] = []
var _file: PackedInt32Array = PackedInt32Array()
var _level: PackedFloat32Array = PackedFloat32Array()
var _goal: PackedFloat32Array = PackedFloat32Array()
#Wrap crossing share 0..1 of an incoming copy (in) and an outgoing one (out); -1 when none.
var _wrap_in: PackedFloat32Array = PackedFloat32Array()
var _wrap_out: PackedFloat32Array = PackedFloat32Array()
var _quiet_at: PackedFloat32Array = PackedFloat32Array()
var _off: PackedFloat32Array = PackedFloat32Array()
var _at_ms: PackedInt64Array = PackedInt64Array()
var _job: PackedInt32Array = PackedInt32Array()
var _loose: PackedInt32Array = PackedInt32Array()
var _x: PackedFloat32Array = PackedFloat32Array()
var _aim: PackedFloat32Array = PackedFloat32Array()
var _wanted: PackedInt32Array = PackedInt32Array()
var _creature: PackedByteArray = PackedByteArray()
var _stamp: int = 0
var _now: float = 0.0
#Seconds each file last stopped at.
var _stopped: Dictionary = {}


func _init(count: int) -> void:
	_listener = AudioListener2D.new()
	add_child(_listener)
	for i: int in count:
		var p: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		var voice: AudioStreamPolyphonic = AudioStreamPolyphonic.new()
		voice.polyphony = 1
		p.stream = voice
		p.attenuation = 0.0
		p.max_distance = FAR
		p.volume_linear = 0.0
		add_child(p)
		_players.append(p)
		_src.append(null)
	_file.resize(count)
	_job.resize(count)
	_wanted.resize(count)
	_file.fill(-1)
	_job.fill(-1)
	_wanted.fill(0)
	_level.resize(count)
	_goal.resize(count)
	_wrap_in.resize(count)
	_wrap_out.resize(count)
	_quiet_at.resize(count)
	_off.resize(count)
	_x.resize(count)
	_aim.resize(count)
	_level.fill(0.0)
	_goal.fill(0.0)
	_wrap_in.fill(-1.0)
	_wrap_out.fill(-1.0)
	_quiet_at.fill(0.0)
	_off.fill(0.0)
	_x.fill(0.0)
	_aim.fill(0.0)
	_at_ms.resize(count)
	_creature.resize(count)


func size() -> int:
	return _players.size()


func set_listening(on: bool) -> void:
	if on and _listener.is_inside_tree():
		_listener.make_current()
	elif not on and _listener.is_current():
		_listener.clear_current()


#Starts a new round of wants; players no want reaches before the next step fall to silence.
func begin_wants() -> void:
	_stamp += 1


#Wants file at goal (linear) at x offset x, starting it from stream on bus when no player holds it; false when no
#player is free. A held file keeps its player and loop; its outgoing wrap copy follows the same goal. A creature file
#takes pause_creature_gain.
func want(file: int, goal: float, x: float, stream: AudioStream, bus: StringName, lead: float,
		creature: bool = false) -> bool:
	var i: int = holder(file)
	if i < 0:
		if stream == null:
			return false
		i = _claim()
		if i < 0:
			return false
		_start(i, file, stream, bus, MapLoopSeams.start_at(stream.resource_path, stream.get_length(), lead, rng.randf()))
		_x[i] = x
		MapAmbienceLog.record(MapAmbienceLog.START, file, MapAmbienceLog.WHY_TOP, linear_to_db(goal), NAN, -1, i, self)
	for j: int in _players.size():
		if j == i or (_file[j] == file and _wrap_out[j] >= 0.0):
			_wanted[j] = _stamp
			_goal[j] = goal
			_aim[j] = x
			_creature[j] = 1 if creature else 0
	return true


#Main player of file (the incoming copy in a wrap); -1 when none holds it.
func holder(file: int) -> int:
	for i: int in _players.size():
		if _file[i] == file and _wrap_out[i] < 0.0:
			return i
	return -1


func _claim() -> int:
	var best: int = -1
	var best_at: float = INF
	for i: int in _players.size():
		if _file[i] < 0:
			return i
		if _level[i] <= 0.0 and _wanted[i] != _stamp and _quiet_at[i] < best_at:
			best_at = _quiet_at[i]
			best = i
	if best >= 0:
		MapAmbienceLog.record(MapAmbienceLog.STOP, _file[best], MapAmbienceLog.WHY_TAKEN, -INF, NAN, -1, best, self)
		_stop(best)
	return best


func _start(i: int, file: int, stream: AudioStream, bus: StringName, offset: float) -> void:
	var stopped: Variant = _stopped.get(file)
	if stopped != null and _now - float(stopped) < RESTART_SEC:
		restarts += 1
	var p: AudioStreamPlayer2D = _players[i]
	_set_loose(i)
	p.bus = bus
	p.volume_linear = 0.0
	p.stop()
	p.play()
	plays += 1
	_file[i] = file
	_src[i] = stream
	_level[i] = 0.0
	_off[i] = offset
	_at_ms[i] = Time.get_ticks_msec()
	_wrap_in[i] = -1.0
	_wrap_out[i] = -1.0
	if p.has_stream_playback():
		var voice: AudioStreamPlaybackPolyphonic = p.get_stream_playback() as AudioStreamPlaybackPolyphonic
		_job[i] = WorkerThreadPool.add_task(voice.play_stream.bind(stream, offset), true)


func _stop(i: int) -> void:
	if _file[i] >= 0 and _wrap_out[i] < 0.0 and holder_count(_file[i]) == 1:
		_stopped[_file[i]] = _now
	_set_loose(i)
	_players[i].stop()
	_players[i].volume_linear = 0.0
	_file[i] = -1
	_src[i] = null
	_level[i] = 0.0
	_goal[i] = 0.0
	_wrap_in[i] = -1.0
	_wrap_out[i] = -1.0


func holder_count(file: int) -> int:
	var n: int = 0
	for i: int in _players.size():
		if _file[i] == file:
			n += 1
	return n


#One frame of dt seconds: every player glides toward its goal (0 unless wanted this round) at rate dB a second; a wrap
#pair follows its equal-power curves over wrap_sec. Silent players past linger seconds let their file go.
func step(dt: float, rate: float, max_step_db: float, wrap_sec: float, linger: float) -> void:
	_now += dt
	var k: float = 1.0 - exp(-dt / PAN_SEC)
	for i: int in _players.size():
		if _file[i] < 0:
			continue
		var goal: float = _goal[i] if _wanted[i] == _stamp else 0.0
		if _wanted[i] != _stamp:
			if _goal[i] > 0.0 and _wrap_out[i] < 0.0:
				MapAmbienceLog.record(MapAmbienceLog.FADE, _file[i], MapAmbienceLog.WHY_LEFT_TOP, linear_to_db(_level[i]),
					NAN, -1, i, self)
			_goal[i] = 0.0
		if _wrap_out[i] >= 0.0:
			_wrap_out[i] = minf(_wrap_out[i] + dt / wrap_sec, 1.0)
			goal = _goal[i] * cos(_wrap_out[i] * PI * 0.5)
			if _wrap_out[i] >= 1.0:
				goal = 0.0
		elif _wrap_in[i] >= 0.0:
			_wrap_in[i] = minf(_wrap_in[i] + dt / wrap_sec, 1.0)
			goal *= sin(_wrap_in[i] * PI * 0.5)
			if _wrap_in[i] >= 1.0:
				_wrap_in[i] = -1.0
		var fast: bool = _wrap_in[i] >= 0.0 or _wrap_out[i] >= 0.0
		var was: float = _level[i]
		_level[i] = glide(was, goal, dt, INF if fast else rate, max_step_db)
		if was >= MapFadeCurve.KNEE_LIN and _level[i] >= MapFadeCurve.KNEE_LIN:
			top_step_db = maxf(top_step_db, absf(MapFadeCurve.DB * log(_level[i] / was)))
		_players[i].volume_linear = _level[i] * (pause_creature_gain if _creature[i] == 1 else pause_gain)
		_x[i] = lerpf(_x[i], _aim[i], k)
		_players[i].position = Vector2(_x[i], 0.0)
		if _level[i] > 0.0:
			_quiet_at[i] = _now
		elif _wrap_out[i] >= 1.0 or (_now - _quiet_at[i] >= linger and _wanted[i] != _stamp):
			MapAmbienceLog.record(MapAmbienceLog.STOP, _file[i], MapAmbienceLog.WHY_WRAP_DONE if _wrap_out[i] >= 1.0
				else MapAmbienceLog.WHY_LINGER, -INF, NAN, -1, i, self)
			_stop(i)


#Level a frame of dt seconds moves v toward goal at rate dB a second (TAIL times under KNEE_LIN, through
#MapFadeCurve.grow on a rise), never more than max_step_db at or above KNEE_LIN; a rise starts at FLOOR_LIN and a fall
#under it ends at goal.
static func glide(v: float, goal: float, dt: float, rate: float, max_step_db: float) -> float:
	if is_equal_approx(v, goal):
		return goal
	var cap: float = db_to_linear(max_step_db)
	if goal > v:
		var from: float = maxf(v, FLOOR_LIN)
		var up: float = goal if rate == INF else MapFadeCurve.grow(from, dt, rate)
		if up >= MapFadeCurve.KNEE_LIN:
			up = minf(up, maxf(from, MapFadeCurve.KNEE_LIN) * cap)
		return minf(up, goal)
	var down: float = goal
	if rate != INF:
		var tail: float = MapFadeCurve.TAIL if v < MapFadeCurve.KNEE_LIN else 1.0
		down = v / db_to_linear(rate * tail * dt)
	if v >= MapFadeCurve.KNEE_LIN:
		down = maxf(down, v / cap)
	if down < FLOOR_LIN and goal < FLOOR_LIN:
		return goal
	return maxf(down, goal)


#Crosses each main player past the wrap point of its MapLoopSeams file into a copy from its head on a free player;
#pos 0 or more stands in for every playback position. Returns the crossings started.
func check_wraps(lead: float, pos: float = -1.0) -> int:
	var n: int = 0
	for i: int in _players.size():
		if _file[i] < 0 or _wrap_out[i] >= 0.0 or _wrap_in[i] >= 0.0 or _wanted[i] != _stamp or _src[i] == null:
			continue
		var src: AudioStream = _src[i]
		var path: String = src.resource_path
		var at: float = pos if pos >= 0.0 else position_of(i)
		if not MapLoopSeams.wraps(path, at, src.get_length(), lead):
			continue
		var j: int = _claim()
		if j < 0:
			continue
		var file: int = _file[i]
		var goal: float = _goal[i]
		var x: float = _x[i]
		_stopped.erase(file)
		_start(j, file, src, _players[i].bus, MapLoopSeams.head(path))
		MapAmbienceLog.record(MapAmbienceLog.WRAP, file, MapAmbienceLog.WHY_WRAP_POINT, linear_to_db(goal), NAN, -1, j, self)
		plays -= 1
		wraps += 1
		_wrap_out[i] = 0.0
		_wrap_in[j] = 0.0
		_wanted[j] = _stamp
		_goal[j] = goal
		_x[j] = x
		_aim[j] = _aim[i]
		_creature[j] = _creature[i]
		n += 1
	return n


#Seconds into its loop player i plays.
func position_of(i: int) -> float:
	var length: float = _src[i].get_length() if _src[i] != null else 0.0
	var at: float = _off[i] + float(Time.get_ticks_msec() - _at_ms[i]) / 1000.0
	return fposmod(at, length) if length > 0.0 else at


func _set_loose(i: int) -> void:
	if _job[i] >= 0:
		_loose.append(_job[i])
		_job[i] = -1


#Clears the finished loop hand-off tasks; with all set it waits for those still running.
func reap(all: bool = false) -> void:
	for i: int in _job.size():
		if _job[i] >= 0 and (all or WorkerThreadPool.is_task_completed(_job[i])):
			WorkerThreadPool.wait_for_task_completion(_job[i])
			_job[i] = -1
	for k: int in range(_loose.size() - 1, -1, -1):
		if all or WorkerThreadPool.is_task_completed(_loose[k]):
			WorkerThreadPool.wait_for_task_completion(_loose[k])
			_loose.remove_at(k)


func reset_watch() -> void:
	top_step_db = 0.0


func file_of(i: int) -> int:
	return _file[i]


func level_of(i: int) -> float:
	return _level[i]


func goal_of(i: int) -> float:
	return _goal[i] if _wanted[i] == _stamp else 0.0


func x_of(i: int) -> float:
	return _x[i]


func stream_at(i: int) -> AudioStream:
	return _src[i]


func player(i: int) -> AudioStreamPlayer2D:
	return _players[i]


func players() -> Array[AudioStreamPlayer2D]:
	return _players


#True while player i crosses out of a wrap.
func wrapping_out(i: int) -> bool:
	return _wrap_out[i] >= 0.0
