class_name MapWeatherSound extends Node
#Weather sound layers over the ambience loops: two Weather bus players per MapWeatherSounds.tsv layer with a file. The
#fades, onset, far flash and thunder times and the step rate come from MapWeatherSoundTuning.tsv
#(MapWeatherSoundTuning). A Step Hz timer reads the look on screen (the centre weighted frame look, so a storm's
#weight is its share of the frame) with rain taken before MapWeather's zoom gain, the water share blended Frame Share
#of the way from the camera target to its mean over the camera's frame points (refreshed every Frame Every steps), the
#class the Land ambience lane holds (else the Water lane's) and the flash of storms heard from outside their
#footprint, halved for a storm outside the framed ground; it picks each layer's row (MapWeatherSoundTable.pick, one
#alternate drawn at random each time the band changes) and moves the layer toward the row's weight by at most one
#fade_for(source) share per step; the heard volume is sin(level * PI / 2) times the row gain, eased over one step by
#one looping tween, and a row volume change eases at the same pace. A layer whose file changes starts the new file on
#its idle player and crossfades the two at equal power over Switch Fade Sec. A silent layer starts only once its
#weight has held above 0 for Onset Steps steps, and then from silence at a random offset; a layer whose row disappears
#keeps its file and fades out at its source's pace, and one falling silent stops and drops its streams a step after
#its volume reaches 0. A locked map ducks every layer to the ambience cover_gain of the Weather bus and muffles the
#bus toward the ambience Cover Hz over Hide Fade Sec with the players still running; a hidden map takes every layer to
#silence over Hide Fade Sec, and the timer stops once nothing plays on a hidden map. The map zoom volume sits on the
#Weather bus (MapZoomVolume). Each step reports presence() to the ambience so a cover can rank the Weather lane.
#A file listed in MapLoopSeams starts inside its play window and, once the heard player passes its wrap point, plays
#again from its head on the idle player with the same Switch Fade Sec crossfade. A rising level and the incoming side
#of a file switch take MapAmbience.fade_pace times their time; falls and the outgoing side keep theirs.
#Over a nation whose MapNationLook row names a Thunder loop, the NATION_LAYER layer plays that loop instead of its file.
#A lightning strike swells the NATION_LAYER layer once its thunder reaches the camera centre (thunder_for).

const PRECIP_SOURCES: PackedStringArray = ["rain", "snow", "dust", "sea"]
const NATION_LAYER: String = "thunder"
const FAR_SOURCE: String = "far_flash"

var table: MapWeatherSoundTable = null
#Fade, onset, far flash and thunder tunables; the static helpers read MapWeatherSoundTuning.shared().
var tuning: MapWeatherSoundTuning = MapWeatherSoundTuning.shared()
var looks: MapNationLookTable = null
#Ambience node whose class under the camera picks Class rows; blank class without one.
var ambience: MapAmbience = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _view: Control = null
var _camera: MapCamera = null
var _atm: MapAtmosphere = null
var _timer: Timer = null
var _layers: PackedStringArray = PackedStringArray()
#Row each layer plays, {} when none.
var _rows: Array[Dictionary] = []
var _groups: PackedInt32Array = PackedInt32Array()
#Two players per layer: layer i owns _pool[2 * i] and _pool[2 * i + 1]; _cur[i] (0 or 1) is the one fading in.
var _pool: Array[AudioStreamPlayer] = []
var _cur: PackedInt32Array = PackedInt32Array()
#Path of each pooled player's stream, "" when it holds none.
var _held: PackedStringArray = PackedStringArray()
#Linear gain of the row volume each pooled player eases toward.
var _gains: PackedFloat32Array = PackedFloat32Array()
#Volume each pooled player was last sent toward.
var _vols: PackedFloat32Array = PackedFloat32Array()
#Volume each pooled player eases from, and its 0..1 progress toward _vols over one step.
var _from: PackedFloat32Array = PackedFloat32Array()
var _prog: PackedFloat32Array = PackedFloat32Array()
#Looping tween that eases every pooled player in progress; paused while none is, and _fader_at its last loop time.
var _fader: Tween = null
var _fader_at: float = 0.0
#Look of the running step, refilled from the atmosphere's look each step.
var _look: Dictionary = {}
var _levels: PackedFloat32Array = PackedFloat32Array()
#0..1 progress of each layer's incoming player in a crossfade, 1 when none runs.
var _xfade: PackedFloat32Array = PackedFloat32Array()
#0..1 progress of each layer's outgoing player in a crossfade, 1 when none runs.
var _xout: PackedFloat32Array = PackedFloat32Array()
#1 for a layer in the self-crossfade at a wrap point, whose incoming side keeps Switch Fade Sec.
var _xfix: PackedByteArray = PackedByteArray()
#Fade time of the source of each layer's last row.
var _fades: PackedFloat32Array = PackedFloat32Array()
#Steps in a row a silent layer has wanted to play.
var _onset: PackedInt32Array = PackedInt32Array()
#0 fully locked to 1 open; eased into the duck gain and the Weather bus cutoff.
var _open: float = 1.0
#Share of its level each layer keeps when fully locked; holds its last value while the lock eases out.
var _floor: float = MapAmbienceTuning.shared().cover_gain
var _cut_at: float = 1.0
var _found: Dictionary = {}
var _streams: Dictionary = {}
var _requested: Dictionary = {}
var _by_nation: bool = false
var _nation: int = 0
var _hears_far: bool = false
#Mean "water" share over the frame points; empty before the first frame read.
var _frame: Dictionary = {}
var _steps: int = 0
var _clock: float = 0.0
#Pending thunder as (due time on _clock, gain).
var _claps: Array[Vector2] = []
var _swell: float = 0.0


func _init() -> void:
	name = "WeatherSound"
	_timer = Timer.new()
	_timer.wait_time = 1.0 / tuning.step_hz
	_timer.timeout.connect(step)
	add_child(_timer)


func setup(view: Control, camera: MapCamera, atmosphere: MapAtmosphere, sounds: MapWeatherSoundTable = null,
		nation_looks: MapNationLookTable = null) -> void:
	_view = view
	_camera = camera
	_atm = atmosphere
	table = sounds if sounds != null else MapWeatherSoundTable.load_default()
	looks = nation_looks if nation_looks != null else MapNationLookTable.shared()
	var nation_loops: bool = Array(looks.thunder_paths()).any(_exists)
	_by_nation = table.rows.any(func(r: Dictionary) -> bool: return int(r["nation"]) != 0)
	for layer: String in table.layers():
		var by_nation: bool = layer == NATION_LAYER and nation_loops
		var rows: Array = table.rows.filter(func(r: Dictionary) -> bool: return r["layer"] == layer)
		if not (rows.any(func(r: Dictionary) -> bool: return _exists(r["path"])) or by_nation):
			continue
		_by_nation = _by_nation or by_nation
		_hears_far = _hears_far or rows.any(func(r: Dictionary) -> bool: return r["source"] == FAR_SOURCE)
		for k: int in 2:
			var p: AudioStreamPlayer = AudioStreamPlayer.new()
			p.bus = MapAudioBuses.WEATHER
			add_child(p)
			_pool.append(p)
			_held.append("")
			_gains.append(0.0)
			_vols.append(0.0)
			_from.append(0.0)
			_prog.append(1.0)
		_layers.append(layer)
		_rows.append({})
		_groups.append(-1)
		_cur.append(0)
		_levels.append(0.0)
		_xfade.append(1.0)
		_xout.append(1.0)
		_xfix.append(0)
		_fades.append(tuning.fade_sec)
		_onset.append(0)
	for path: String in Array(table.paths()) + Array(looks.thunder_paths()):
		if _exists(path):
			_stream(path)
	if atmosphere != null and atmosphere.lightning != null:
		atmosphere.lightning.struck.connect(hear_strike)
	view.visibility_changed.connect(refresh)
	if view is MapView:
		(view as MapView).covered_changed.connect(refresh.unbind(1))
	refresh()


func shown() -> bool:
	return MapWeather.view_shown(_view)


#Starts the timer when the map shows or a layer still plays, stepping once when it was stopped; else stops it.
func refresh() -> void:
	if (_view != null and _view.is_visible_in_tree()) or live_count() > 0:
		if _timer.is_stopped():
			_timer.start()
			step()
	else:
		_stop_timer()


func timer_running() -> bool:
	return not _timer.is_stopped()


#The player each layer fades in, in layer_names order.
func players() -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for i: int in _layers.size():
		out.append(_pool[2 * i + _cur[i]])
	return out


#Both players of every layer.
func all_players() -> Array[AudioStreamPlayer]:
	return _pool


func layer_names() -> PackedStringArray:
	return _layers


#Row the layer at index i plays now, {} when none.
func current_row(i: int) -> Dictionary:
	return _rows[i]


#0..1 share of full volume per layer, in layer_names order.
func levels() -> PackedFloat32Array:
	return _levels


#Path each layer's fading-in player holds, "" when none.
func paths() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for i: int in _layers.size():
		out.append(_held[2 * i + _cur[i]])
	return out


#The layer's playing players as {path, volume, gain}, volume the linear volume each was last sent toward.
func voices(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: int in 2:
		var j: int = 2 * i + k
		if _pool[j].playing:
			out.append({"path": _held[j], "volume": _vols[j], "gain": _gains[j]})
	return out


#Loudest heard weather layer, 0..1: max over layers of the heard level times the row gain, before the lock duck.
func presence() -> float:
	var out: float = 0.0
	for i: int in _layers.size():
		if _pool[2 * i + _cur[i]].playing:
			out = maxf(out, heard(_levels[i]) * _gains[2 * i + _cur[i]])
	return out


#Share of its level each layer keeps under a full lock.
func lock_floor() -> float:
	return _floor


#Linear volume share of a 0..1 layer level.
static func heard(level: float) -> float:
	return sin(clampf(level, 0.0, 1.0) * PI * 0.5)


#Seconds a layer driven by source takes to fade across its full range.
static func fade_for(source: String) -> float:
	var tn: MapWeatherSoundTuning = MapWeatherSoundTuning.shared()
	return tn.precip_fade_sec if PRECIP_SOURCES.has(source) else tn.fade_sec


func live_count() -> int:
	var n: int = 0
	for p: AudioStreamPlayer in _pool:
		if p.playing:
			n += 1
	return n


#One timer step of dt seconds; dt under 0 takes one step at Step Hz.
func step(dt: float = -1.0) -> void:
	if dt < 0.0:
		dt = 1.0 / tuning.step_hz
	var on: bool = _view != null and _view.is_visible_in_tree()
	var look: Dictionary = _look
	look.clear()
	if on and _atm != null:
		look.merge(_atm.current_look())
	var water: float = 0.0
	var nation: int = 0
	var cls: String = sound_class()
	if look.has("rain_raw"):
		look["rain"] = look["rain_raw"]
	if on and _camera != null:
		var t: Vector2 = _camera.target()
		var now: int = CampaignClock.now()
		water = MapWeather.water_at(t)
		nation = MapData.nation_at_img(t) if _by_nation else 0
		if _steps % tuning.frame_every == 0:
			_frame = frame_look(MapWeather.sim(), _camera.frame_points_img(), now)
		_steps += 1
		if not _frame.is_empty():
			water = lerpf(water, float(_frame["water"]), tuning.frame_share)
		if _hears_far:
			var framed: Rect2 = MapAtmosphere.framed_ground(_camera, _camera.ground_y(t))
			look[FAR_SOURCE] = far_flash(MapWeather.sim(), t, now, framed)
	_step_thunder(dt)
	step_look(look, cls, water, nation, dt)
	if not on and live_count() == 0:
		_stop_timer()


#One step of every layer toward the rows of look, with cls the ambience class, water the 0..1 water share and nation
#the nation under the camera; a hidden map fades every layer out and a locked one ducks and muffles them.
func step_look(look: Dictionary, cls: String, water: float, nation: int, dt: float) -> void:
	_nation = nation
	var on: bool = _view != null and _view.is_visible_in_tree()
	var locked: bool = on and _view is MapView and (_view as MapView).is_covered()
	_open = move_toward(_open, 0.0 if locked else 1.0, dt / tuning.hide_fade_sec)
	var eased: float = smoothstep(0.0, 1.0, _open)
	_muffle(eased)
	if locked:
		var g: float = ambience.cover_gain(MapAudioBuses.WEATHER) if ambience != null else 1.0
		_floor = g if g < 1.0 else MapAmbienceTuning.shared().cover_gain
	var duck: float = lerpf(_floor, 1.0, eased)
	var pace: float = ambience.fade_pace() if ambience != null and on else 1.0
	for i: int in _layers.size():
		var row: Dictionary = _choose(i, look, cls) if on else {}
		if not row.is_empty():
			_fades[i] = fade_for(String(row["source"]))
		var path: String = path_for(row, nation) if not row.is_empty() else ""
		var goal: float = MapWeatherSoundTable.weight(row, look, water) if not path.is_empty() else 0.0
		if goal > 0.0 and ambience != null and ambience.plays_file(path):
			goal = 0.0
		var share: float = dt / (_fades[i] if on else tuning.hide_fade_sec)
		var a: int = 2 * i + _cur[i]
		if not _pool[a].playing:
			_levels[i] = 0.0
			_onset[i] = _onset[i] + 1 if goal > 0.0 else 0
			if _onset[i] < tuning.onset_steps:
				goal = 0.0
		elif not path.is_empty() and path != _held[a]:
			_switch(i, path)
		elif not crossing(i):
			check_wrap(i)
		_levels[i] = move_toward(_levels[i], goal, share / pace if goal > _levels[i] else share)
		if _xfade[i] < 1.0:
			_xfade[i] = minf(_xfade[i] + dt / (tuning.switch_fade_sec * (1.0 if _xfix[i] == 1 else pace)), 1.0)
		if _xout[i] < 1.0:
			_xout[i] = minf(_xout[i] + dt / tuning.switch_fade_sec, 1.0)
		_apply(i, goal, path, share, duck)
	if ambience != null:
		ambience.note_presence(MapAudioBuses.WEATHER, presence())


#Once layer i's heard player passes the wrap point of a MapLoopSeams file, starts the same file at its head on the idle
#player and crossfades the two over Switch Fade Sec; pos 0 or more stands in for the playback position. True when it
#crossed.
func check_wrap(i: int, pos: float = -1.0) -> bool:
	var a: int = 2 * i + _cur[i]
	var p: AudioStreamPlayer = _pool[a]
	if crossing(i) or not p.playing or p.stream == null or _held[a].is_empty():
		return false
	var at: float = pos if pos >= 0.0 else p.get_playback_position()
	if not MapLoopSeams.wraps(_held[a], at, p.stream.get_length(), tuning.wrap_lead(tuning.step_hz)):
		return false
	_start(2 * i + 1 - _cur[i], p.stream, _held[a], _gains[a], MapLoopSeams.head(_held[a]))
	_cur[i] = 1 - _cur[i]
	_xfade[i] = 0.0
	_xout[i] = 0.0
	_xfix[i] = 1
	return true


#Whether layer i is in a crossfade: its incoming or outgoing player is still moving.
func crossing(i: int) -> bool:
	return _xfade[i] < 1.0 or _xout[i] < 1.0


#Layer i's crossfade progress: x incoming (at the fade pace), y outgoing (fixed Switch Fade Sec); 1 when none runs.
func crossfade(i: int) -> Vector2:
	return Vector2(_xfade[i], _xout[i])


#Starts path on the layer's idle player and crossfades toward it; a crossfade back to the file fading out reverses.
func _switch(i: int, path: String) -> void:
	var idle: int = 2 * i + 1 - _cur[i]
	if crossing(i):
		if _held[idle] == path and _pool[idle].playing:
			_cur[i] = 1 - _cur[i]
			var x: float = _xfade[i]
			_xfade[i] = 1.0 - _xout[i]
			_xout[i] = 1.0 - x
			_xfix[i] = 0
		return
	var stream: AudioStream = _stream(path)
	if stream == null:
		return
	_start(idle, stream, path, db_to_linear(float(_rows[i].get("volume_db", 0.0))))
	_cur[i] = 1 - _cur[i]
	_xfade[i] = 0.0
	_xout[i] = 0.0
	_xfix[i] = 0


#The layer's row for look: the playing row while its group still applies, else one alternate of the new group drawn at
#random; alternates with no file are skipped.
func _choose(i: int, look: Dictionary, cls: String) -> Dictionary:
	var group: Array[Dictionary] = table.pick(_layers[i], look, cls, _groups[i], _nation)
	if group.is_empty():
		_groups[i] = -1
		_rows[i] = {}
		return {}
	if int(group[0]["group"]) != _groups[i] or _rows[i].is_empty():
		var usable: Array = group.filter(func(r: Dictionary) -> bool: return _exists(r["path"]))
		if usable.is_empty():
			usable = group
		_groups[i] = int(group[0]["group"])
		_rows[i] = usable[rng.randi() % usable.size()]
	return _rows[i]


#Class the weather rows read: the one the Land ambience lane holds, else the Water lane's, else the frame class.
func sound_class() -> String:
	if ambience == null:
		return ""
	var cls: String = ambience.held_class(MapAudioBuses.LAND)
	if cls.is_empty():
		cls = ambience.held_class(MapAudioBuses.WATER)
	return cls if not cls.is_empty() else ambience.current_class()


#Mean "water" share at points; empty without a sim or points.
static func frame_look(sim: MapWeatherSim, points: PackedVector2Array, _now: int) -> Dictionary:
	if sim == null or points.is_empty():
		return {}
	var water: float = 0.0
	for p: Vector2 in points:
		water += MapWeather.water_at(p)
	return {"water": water / float(points.size())}


#Thunder of a strike dist image px from the camera centre with light radius r: (delay s, gain 0..1).
static func thunder_for(dist: float, r: float) -> Vector2:
	var tn: MapWeatherSoundTuning = MapWeatherSoundTuning.shared()
	var gain: float = 1.0 - smoothstep(0.0, 1.0, dist / maxf(r * tn.thunder_reach, 1.0))
	return Vector2(minf(dist / tn.thunder_px_per_sec, tn.thunder_delay_max_sec), gain)


#Queues the thunder of a strike at image px pos with light radius r.
func hear_strike(pos: Vector2, r: float) -> void:
	if _camera == null or not shown():
		return
	var v: Vector2 = thunder_for(_camera.target().distance_to(pos), r)
	if v.y > 0.0:
		_claps.append(Vector2(_clock + v.x, v.y))


#0..1 thunder swell on the thunder layer.
func swell() -> float:
	return _swell


func _step_thunder(dt: float) -> void:
	_clock += dt
	_swell = move_toward(_swell, 0.0, dt / tuning.thunder_fade_sec)
	for k: int in range(_claps.size() - 1, -1, -1):
		if _claps[k].x <= _clock:
			_swell = maxf(_swell, _claps[k].y)
			_claps.remove_at(k)


#Flash rate heard at t from systems outside the one over t, at their intensity and radius at now. Past the distance
#where a system stops winning the look (strength SYSTEM_WINS) the heard strength continues as SYSTEM_WINS * near, near
#falling from 1 there to 0 at Far Reach radii from its centre, and the rate is the kind's full flash rate times that
#strength squared, as inside, times Unframed Far for a system whose centre lies outside framed grown by twice its
#radius (an empty framed counts every system as framed); the loudest system wins.
static func far_flash(sim: MapWeatherSim, t: Vector2, now: int, framed: Rect2 = Rect2()) -> float:
	if sim == null:
		return 0.0
	var tn: MapWeatherSoundTuning = MapWeatherSoundTuning.shared()
	var over: int = int(sim.weather_at(t, now)["system"])
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	var best: float = 0.0
	for sys: Dictionary in sim.systems:
		if int(sys["id"]) == over:
			continue
		var r: float = maxf(sim.r_at(sys, now), 1.0)
		var i: float = sim.i_at(sys, now)
		var wins_at: float = r * MapWeatherSim.profile_reach(MapWeatherSim.SYSTEM_WINS / i) \
			if i > MapWeatherSim.SYSTEM_WINS else 0.0
		var c: Vector2 = sim.centre_at(sys, now)
		var near: float = clampf((tn.far_reach * r - c.distance_to(t)) / maxf(tn.far_reach * r - wins_at, 1.0), 0.0, 1.0)
		if near > 0.0:
			var s: float = MapWeatherSim.SYSTEM_WINS * near
			var seen: float = 1.0 if not framed.has_area() or framed.grow(r * 2.0).has_point(c) else tn.unframed_far
			best = maxf(best, float(kinds.scaled(sys["kind"], 1.0).get("flash_rate", 0.0)) * s * s * seen)
	return best


#The loop row plays over nation: the nation's Thunder loop for NATION_LAYER when it names one, else the row's own
#file; "" when neither exists.
func path_for(row: Dictionary, nation: int) -> String:
	if row["layer"] == NATION_LAYER:
		var own: String = looks.look_of(nation)["thunder"]
		if _exists(own):
			return own
	return row["path"] if _exists(row["path"]) else ""


func _exists(path: String) -> bool:
	if path.is_empty():
		return false
	if not _found.has(path):
		_found[path] = ResourceLoader.exists(path)
	return _found[path]


func _apply(i: int, goal: float, path: String, share: float, duck: float) -> void:
	var a: int = 2 * i + _cur[i]
	var b: int = 2 * i + 1 - _cur[i]
	if _levels[i] <= 0.0 and goal <= 0.0:
		if _vols[a] > 0.0 or _vols[b] > 0.0:
			_ease(a, 0.0)
			_ease(b, 0.0)
			return
		_drop(a)
		_drop(b)
		_xfade[i] = 1.0
		_xout[i] = 1.0
		return
	if _xout[i] >= 1.0 and _pool[b].playing and _vols[b] <= 0.0:
		_drop(b)
	if not _rows[i].is_empty() and _held[a] == path:
		_gains[a] = move_toward(_gains[a], db_to_linear(float(_rows[i].get("volume_db", 0.0))), share)
	var base: float = heard(_levels[i]) * duck
	if _layers[i] == NATION_LAYER and _swell > 0.0:
		base = minf(base * (1.0 + tuning.thunder_swell * smoothstep(0.0, 1.0, _swell)), 1.0)
	var x: float = _xfade[i] * PI * 0.5
	if _pool[a].playing:
		_ease(a, base * _gains[a] * sin(x))
		if _pool[b].playing:
			_ease(b, base * _gains[b] * cos(_xout[i] * PI * 0.5) if _xout[i] < 1.0 else 0.0)
		return
	if path.is_empty():
		return
	var stream: AudioStream = _stream(path)
	if stream == null:
		return
	_start(a, stream, path, db_to_linear(float(_rows[i].get("volume_db", 0.0))))
	_xfade[i] = 1.0
	_xout[i] = 1.0
	_ease(a, base * _gains[a])


#Starts pooled player j on stream from silence at offset at, or with at under 0 at a random offset inside the file's
#MapLoopSeams play window.
func _start(j: int, stream: AudioStream, path: String, gain: float, at: float = -1.0) -> void:
	var p: AudioStreamPlayer = _pool[j]
	_kill(j)
	p.stream = stream
	p.volume_linear = 0.0
	_vols[j] = 0.0
	_held[j] = path
	_gains[j] = gain
	p.play(at if at >= 0.0 else MapLoopSeams.start_at(path, stream.get_length(), tuning.wrap_lead(tuning.step_hz), rng.randf()))


#Stops pooled player j and drops its stream.
func _drop(j: int) -> void:
	_kill(j)
	var p: AudioStreamPlayer = _pool[j]
	if p.playing or p.stream != null:
		p.stop()
		p.stream = null
	p.volume_linear = 0.0
	_vols[j] = 0.0
	_held[j] = ""


#Eases pooled player j from its volume to linear volume v over one step; off the tree it sets v at once.
func _ease(j: int, v: float) -> void:
	_vols[j] = v
	if not is_inside_tree():
		_prog[j] = 1.0
		_pool[j].volume_linear = v
		return
	_from[j] = _pool[j].volume_linear
	_prog[j] = 0.0
	if _fader == null or not _fader.is_valid():
		_fader = create_tween().set_loops()
		_fader.tween_method(_fade, 0.0, 1.0, 1.0)
		_fader_at = 0.0
	elif not _fader.is_running():
		_fader.play()


#Steps every pooled player in progress toward its volume by the seconds since the fader's last loop time x; pauses the
#fader once none is in progress.
func _fade(x: float) -> void:
	var d: float = x - _fader_at
	if d < 0.0:
		d += 1.0
	_fader_at = x
	var busy: bool = false
	for j: int in _pool.size():
		if _prog[j] >= 1.0:
			continue
		_prog[j] = minf(_prog[j] + d * tuning.step_hz, 1.0)
		_pool[j].volume_linear = lerpf(_from[j], _vols[j], _prog[j])
		busy = busy or _prog[j] < 1.0
	if not busy:
		_fader.pause()


#Stops the easing of pooled player j.
func _kill(j: int) -> void:
	_prog[j] = 1.0


#Weather bus cutoff for eased 0 (locked) to 1 (open), from the ambience Cover Hz up to bypassed at 1; set only when it
#changes.
func _muffle(eased: float) -> void:
	if eased == _cut_at:
		return
	_cut_at = eased
	var lo: float = MapAmbienceTuning.shared().cover_hz
	var hz: float = lo * pow(MapAudioBuses.OPEN_HZ / lo, eased) if eased < 1.0 else MapAudioBuses.OPEN_HZ
	MapAudioBuses.set_cutoff(MapAudioBuses.WEATHER, hz)


func _stop_timer() -> void:
	_timer.stop()
	_open = 1.0
	_muffle(1.0)


#The stream at path once loaded; a first call starts a threaded load and returns null until it lands.
func _stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var stream: AudioStream = null
	if ResourceLoader.has_cached(path):
		stream = load(path) as AudioStream
	elif not _requested.has(path):
		_requested[path] = ResourceLoader.load_threaded_request(path) == OK
		return null
	elif not _requested[path]:
		return null
	else:
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		_requested.erase(path)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			return null
		stream = ResourceLoader.load_threaded_get(path) as AudioStream
	if stream != null:
		_streams[path] = stream
	return stream
