class_name MapWeather extends Node

#Ties the regional weather simulation to the map look. The clock's ticks advance the shared MapWeatherSim while the map
#shows and is not locked; a reopen catches up from the last simulated hour. A SAMPLE_HZ timer samples the weather at
#the ground points a grid of view rays meets (MapWeatherField) and hands MapAtmosphere their centre weighted mean look,
#with the over camera parts (rain, snow, dust and fog sheets) scaled by the zoom gain and the frame peaks that set the
#pool counts; the field texture holds the weather per world cell, so a storm draws only over its own ground. Each
#sample only moves the target: _process eases every look key toward it with a critically damped follow (FOLLOW_S;
#PRECIP_S for rain, snow and dust; KIND_S for WEATHER_FADE_S after a kind change), so a retarget never jumps the value
#or its rate; _process runs only until the look, the sea state and the masses settle. Each clock tick sets new simulated
#centre, radius and strength targets for the masses; a TimeEase per system walks the shown values there at a steady
#rate over the real time between ticks, so a fast clock moves them smoothly. The same timer sets the sea state target,
#steers the wind heading, places the in world system masses and hands the stormy frame points to MapLightning; framed
#storms that hold less than MapWeatherField.OVER_SHARE of the frame feed MapCloudLightning. A pinned look turns the
#field off. A locked map stops the timer and freezes the look and the masses where they are; a hidden map also hides
#the masses. Both stop cloud lightning and drop the masses token.

signal sampled(sample: Dictionary)

const TOKEN: StringName = &"weather_masses"
const SAMPLE_HZ: float = 2.0
#A system's sea weight falls from full at SEA_REACH.x radii from the view centre to 0 at SEA_REACH.y.
const SEA_REACH: Vector2 = Vector2(2.0, 3.0)
const SEA_RADIUS_MUL: float = 1.25
#Footprint radius px of a pinned look's or zone weather's sea.
const SEA_ZONE_R: float = 20000.0
const SEA_S: float = 0.8
#A new target closer than this to the shown look waits for a larger change.
const LOOK_EPS: float = 0.004
#Shown values within this of the target, at a rate below SETTLE_VEL, end the ease.
const SETTLE_EPS: float = 0.0001
const SETTLE_VEL: float = 0.001
const PRECIP_KEYS: PackedStringArray = ["rain", "snow", "dust"]
#Per kind rain, snow and dust peaks; they follow at PRECIP_S with the PRECIP_FLOOR cut per component.
const PEAK_KEYS: PackedStringArray = ["precip_peak", "field_peak"]
const FOLLOW_S: float = MapConst.WEATHER_FOLLOW_S * 0.4
const KIND_S: float = MapConst.WEATHER_FADE_S * 0.25
const PRECIP_S: float = MapConst.PRECIP_FADE_S * 0.125
#Rain, snow or dust easing toward 0 ends once below this.
const PRECIP_FLOOR: float = 0.01
#Camera target move in image px that places the masses again before the minute turns.
const PLACE_MOVE_PX: float = 64.0
#A system target (centre px, radius, strength) farther than this from the last one is shown at once.
const MASS_SNAP: float = 600.0

static var _climate: MapClimate = null
#Climate read ahead by prepare_climate for the next sim() build.
static var _climate_next: MapClimate = null
static var _sim: MapWeatherSim = null
static var _seed_wanted: bool = false
#A saved state (to_dict) the first build loads in place of a fresh start; _loading marks it, so an empty one counts.
static var _saved: Dictionary = {}
static var _loading: bool = false

var masses: MapWeatherMasses = null
var field: MapWeatherField = null
var cloud_lightning: MapCloudLightning = null
var _view: Control = null
var _camera: MapCamera = null
var _gate: MapRenderGate = null
var _atm: MapAtmosphere = null
var _wind: MapWind = null
var _timer: Timer = null
var _clock: ClockRunner = null
var _holding: bool = false
var _to: Dictionary = {}
var _to_kind: StringName = MapAtmosphere.CLEAR
#Look on screen and the rate of each key, matching the look value types.
var _shown: Dictionary = {}
var _vel: Dictionary = {}
#Seconds left of the kind change follow.
var _kind_left: float = 0.0
var _sea: Vector4 = Vector4.ZERO
var _sea_to: Vector4 = Vector4.ZERO
var _sea_vel: Vector4 = Vector4.ZERO
var _sample: Dictionary = {}
var _seen: bool = false
var _placed_minute: int = -1
var _placed_at: Vector2 = Vector2.INF
#Per system id, the shown centre, radius and strength easing toward the simulation; the entries and bolts written from them.
var _mass_ease: Dictionary = {}
var _entries: Array = []
var _bolts: Array[Dictionary] = []
var _mass_on: bool = false
var _snap_next: bool = false
#Minute, zoom gain and patch and storm stamp (field_stamp) of the field cells.
var _field_at: Vector3 = Vector3(-1.0, -1.0, -1.0)


func _init() -> void:
	name = "Weather"


#The shared simulation, built on first use; null without a baked map.
static func sim() -> MapWeatherSim:
	if _sim == null:
		_climate = _climate_next if _climate_next != null else MapClimate.from_baked()
		_climate_next = null
		if _climate == null:
			return null
		_sim = MapWeatherSim.create(_climate)
		if _loading:
			_load(_sim, _saved)
		else:
			_sim.start(CampaignClock.now(), _seed_wanted)
		_seed_wanted = false
		_loading = false
		_saved = {}
		_showcase(_sim)
	return _sim


#Reads the baked climate the next sim() build starts from, so a loader pays it in its own slice.
static func prepare_climate() -> void:
	if _sim == null and _climate_next == null:
		_climate_next = MapClimate.from_baked()


#A new campaign's opening storms: a built simulation restarts at the clock minute with them, otherwise the first build
#places them.
static func request_seed() -> void:
	_loading = false
	_saved = {}
	if _sim != null:
		_sim.start(CampaignClock.now(), true)
		_showcase(_sim)
	else:
		_seed_wanted = true


static func seed_wanted() -> bool:
	return _seed_wanted


#Storms, zones and atmosphere patches for a campaign save; a load not yet built returns the dict it holds. Stored
#with store_var a load steps on exactly as the saved run; JSON text brings floats back a few ulps off.
static func state() -> Dictionary:
	if _sim == null and _loading:
		return _saved.duplicate(true)
	var s: MapWeatherSim = sim()
	return s.to_dict() if s != null else {}


#Loads a campaign save's state: its storms resume and no opening storms are placed. An empty dict starts clear at the
#clock minute and storms enter from the edges.
static func restore(d: Dictionary) -> void:
	_seed_wanted = false
	if _sim != null:
		_load(_sim, d)
		_showcase(_sim)
		return
	_saved = d.duplicate(true)
	_loading = true


static func _load(s: MapWeatherSim, d: Dictionary) -> void:
	if d.is_empty():
		s.start(CampaignClock.now())
	else:
		s.from_dict(d)


#With the showcase on (MapStormShowcase.on) its storms and patches replace the weather of s.
static func _showcase(s: MapWeatherSim) -> void:
	if MapStormShowcase.on():
		MapStormShowcase.place(s, MapStormShowcase.centre())


#Steps the simulation to minute; a jump back or past CATCHUP_STEPS hours restarts it at minute. The showcase holds it.
static func catch_up(minute: int) -> void:
	var s: MapWeatherSim = sim()
	if s == null:
		return
	if MapStormShowcase.on():
		MapStormShowcase.hold(s, minute)
		return
	var gap: int = minute - s.minute()
	if gap < -MapWeatherSim.STEP_MINUTES or gap > MapWeatherSim.CATCHUP_STEPS * MapWeatherSim.STEP_MINUTES:
		s.start(minute)
	else:
		s.advance_to(minute)


#Surface wind under image px p at minute (heading times strength); Vector2.ZERO without a baked map.
static func wind_at(p: Vector2, at_minute: int = -1) -> Vector2:
	var s: MapWeatherSim = sim()
	return s.wind_at(p, at_minute) if s != null else Vector2.ZERO


#0..1 water share of the climate cell under image px p; 0 without a baked map.
static func water_at(p: Vector2) -> float:
	if sim() == null or _climate == null:
		return 0.0
	var c: int = _climate.cell_at(p)
	return float(_climate.water[c]) if c >= 0 and c < _climate.water.size() else 0.0


static func zoom_gain(zoom: float) -> float:
	return lerpf(MapConst.WEATHER_ZOOM_GAIN, 1.0,
		clampf(inverse_lerp(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, zoom), 0.0, 1.0))


#The kind's look at strength s with the over camera amounts also scaled by gain; rain_raw is the rain without gain.
static func look_for(kind: StringName, s: float, gain: float) -> Dictionary:
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	var out: Dictionary = kinds.scaled(kind, s)
	var near: Dictionary = kinds.scaled(kind, s * gain)
	out["rain_raw"] = float(out.get("rain", 0.0))
	for key: String in ["rain", "snow", "dust"]:
		out[key] = near.get(key, 0.0)
	var fog: Vector4 = out.get("fog", Vector4.ZERO)
	fog.w = (near.get("fog", Vector4.ZERO) as Vector4).w
	out["fog"] = fog
	return out


#The frame look fl (MapWeatherField.frame_look) with the over camera parts scaled by gain; rain_raw is the rain without
#gain. precip_peak (rain, snow, dust) and fog_peak carry the gain and set the pool counts; field_peak holds the raw
#rain, snow and dust peaks the drop masks divide by, and cloud_peak the cloud count; shimmer_peak and pollen_peak hold
#the frame maxima the ripple and the pollen motes are drawn for.
static func frame_look_for(fl: Dictionary, gain: float) -> Dictionary:
	var out: Dictionary = (fl["look"] as Dictionary).duplicate()
	out["rain_raw"] = float(out.get("rain", 0.0))
	for key: String in PRECIP_KEYS:
		out[key] = float(out.get(key, 0.0)) * gain
	var fog: Vector4 = out.get("fog", Vector4.ZERO)
	fog.w *= gain
	out["fog"] = fog
	var peak: Vector3 = fl.get("peak", Vector3.ZERO)
	out["precip_peak"] = peak * gain
	out["field_peak"] = peak
	out["cloud_peak"] = float(fl.get("peak_cloud", 0.0))
	out["fog_peak"] = float(fl.get("peak_fog", 0.0)) * gain
	out["shimmer_peak"] = float(fl.get("peak_shimmer", 0.0))
	out["pollen_peak"] = float(fl.get("peak_pollen", 0.0))
	return out


func setup(view: Control, camera: MapCamera, gate: MapRenderGate, atmosphere: MapAtmosphere) -> void:
	_view = view
	_camera = camera
	_gate = gate
	_atm = atmosphere
	var rig: MapVehicleRig = view.get_node_or_null("VehicleRig") as MapVehicleRig
	_wind = rig.wind() if rig != null else null
	masses = MapWeatherMasses.new()
	camera.get_parent().add_child(masses)
	_timer = Timer.new()
	_timer.wait_time = 1.0 / SAMPLE_HZ
	_timer.timeout.connect(sample)
	add_child(_timer)
	cloud_lightning = MapCloudLightning.new()
	add_child(cloud_lightning)
	cloud_lightning.setup(gate, masses)
	field = MapWeatherField.new()
	add_child(field)
	field.bind()
	set_process(false)
	camera.moved.connect(_on_moved)
	view.visibility_changed.connect(_on_shown)
	if view is MapView:
		(view as MapView).covered_changed.connect(_on_shown.unbind(1))
	GameSettings.map_weather_changed.connect(_on_tier)
	_bind_clock()
	_on_shown()


func _exit_tree() -> void:
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
		_clock.speed_changed.disconnect(_on_speed_changed)
	if _wind != null and is_instance_valid(_wind):
		_wind.set_goal(Vector2.ZERO)
	if masses != null and is_instance_valid(masses):
		masses.queue_free()
	masses = null


func is_holding() -> bool:
	return _holding


func is_fading() -> bool:
	return is_processing()


#The look on screen.
func shown_look() -> Dictionary:
	return _shown


#The last sample: {kind, strength, system, gain, minute, nation (id under the camera target)}.
func last_sample() -> Dictionary:
	return _sample


func shown() -> bool:
	return view_shown(_view)


#True while view is visible in the tree and not covered.
static func view_shown(view: Control) -> bool:
	if view == null or not view.is_visible_in_tree():
		return false
	return not (view is MapView and (view as MapView).is_covered())


#Ends any fade at once; MapShot calls it so a capture shows the target look.
func snap() -> void:
	_placed_minute = -1
	_snap_next = true
	sample()
	_snap_next = false
	_settle()
	if masses != null:
		masses.settle()
	if field != null:
		field.settle()
	if _atm != null and _atm.pools != null:
		_atm.pools.settle_box()


func sample() -> void:
	if not shown():
		_rest()
		return
	_bind_clock()
	var now: int = CampaignClock.now()
	catch_up(now)
	var s: MapWeatherSim = sim()
	if s == null or _camera == null:
		return
	var t: Vector2 = _camera.target()
	var fs: Array = MapWeatherField.frame_samples(_camera)
	var fl: Dictionary = MapWeatherField.frame_look(s, fs[0], fs[1], now)
	if fl.is_empty():
		fl = MapWeatherField.frame_look(s, PackedVector2Array([t]), PackedFloat32Array([1.0]), now)
	var gain: float = zoom_gain(_camera.zoom())
	var kind: StringName = fl["kind"]
	var system: int = int(fl["system"])
	var share: Dictionary = fl["share"]
	_sample = {"kind": kind, "strength": float(share.get(system, 1.0)), "system": system, "share": share, "gain": gain,
		"minute": now, "nation": MapData.nation_at_img(t)}
	retarget(frame_look_for(fl, gain), kind)
	_update_field(s, now, gain)
	if _atm != null and _atm.lightning != null:
		_atm.lightning.set_sources(fl["strikes"], t)
	_sea_to = sea_target(s, t, now, system < 0)
	if not _sea_to.is_equal_approx(_sea):
		set_process(true)
	if _wind != null and _climate != null:
		_wind.set_goal(s.wind_at(t, now), s.storm_wind().local_strength(t, now))
	if now != _placed_minute or t.distance_to(_placed_at) > PLACE_MOVE_PX:
		place_masses(s, now)
	sampled.emit(_sample)


#Moves the target to look; a new kind starts the KIND_S follow. The ease starts unless the shown look already lies
#within LOOK_EPS of the target.
func retarget(look: Dictionary, kind: StringName) -> void:
	var changed: bool = kind != _to_kind
	if changed:
		_kind_left = MapConst.WEATHER_FADE_S
	_to = look
	_to_kind = kind
	if _shown.is_empty():
		_shown = look.duplicate()
		_vel.clear()
		_kind_left = 0.0
		_show(_shown)
	elif changed or not _close(_shown, look, LOOK_EPS):
		set_process(true)
	elif not is_processing():
		_show(_shown)


func _process(delta: float) -> void:
	_ease_masses(delta)
	_kind_left = maxf(0.0, _kind_left - delta)
	var settled: bool = _kind_left <= 0.0
	for key: String in _to:
		if key == "name":
			continue
		var precip: bool = key in PRECIP_KEYS or key in PEAK_KEYS
		var smooth: float = PRECIP_S if precip else (KIND_S if _kind_left > 0.0 else FOLLOW_S)
		var r: Array = damp(_shown.get(key, _to[key]), _to[key], _vel.get(key, null), smooth, delta)
		if key in PRECIP_KEYS and float(_to[key]) == 0.0 and absf(float(r[0])) < PRECIP_FLOOR:
			r = [0.0, 0.0]
		elif key in PEAK_KEYS:
			r = _floor_peak(r, _to[key])
		_shown[key] = r[0]
		_vel[key] = r[1]
		settled = settled and _near(r[0], _to[key], r[1])
	_shown["name"] = _to.get("name", "")
	var sea: Array = damp(_sea, _sea_to, _sea_vel, SEA_S, delta)
	_sea = sea[0]
	_sea_vel = sea[1]
	if settled and _near(_sea, _sea_to, _sea_vel):
		_settle()
		set_process(not _masses_settled())
		return
	_show(_shown)
	MapUniforms.set_sea_state(_sea)


#Zeroes each peak component whose target is 0 once it falls under PRECIP_FLOOR.
static func _floor_peak(r: Array, to: Vector3) -> Array:
	var v: Vector3 = r[0]
	var vel: Vector3 = r[1]
	for i: int in 3:
		if to[i] == 0.0 and absf(v[i]) < PRECIP_FLOOR:
			v[i] = 0.0
			vel[i] = 0.0
	return [v, vel]


#The look the ease moves toward.
func target_look() -> Dictionary:
	return _to


#Ends the ease on the target look and sea state.
func _settle() -> void:
	set_process(false)
	_kind_left = 0.0
	if not _to.is_empty():
		_shown = _to.duplicate()
		_show(_shown)
	_vel.clear()
	_sea = _sea_to
	_sea_vel = Vector4.ZERO
	MapUniforms.set_sea_state(_sea)


#Critically damped step of a float or vector value toward to; vel null starts at rest. Returns [value, vel].
static func damp(cur: Variant, to: Variant, vel: Variant, smooth: float, dt: float) -> Array:
	if to is float:
		var f: Vector2 = MapEase.smooth_damp(float(cur), float(to), 0.0 if vel == null else float(vel), smooth, dt)
		return [f.x, f.y]
	var c: Variant = cur
	var v: Variant = to * 0.0 if vel == null else vel
	for k: int in _size(to):
		var r: Vector2 = MapEase.smooth_damp(float(c[k]), float(to[k]), float(v[k]), smooth, dt)
		c[k] = r.x
		v[k] = r.y
	return [c, v]


static func _size(v: Variant) -> int:
	match typeof(v):
		TYPE_VECTOR2:
			return 2
		TYPE_VECTOR3:
			return 3
		_:
			return 4


#Within SETTLE_EPS, scaled up for large values such as image px positions held as 32 bit vectors.
static func _near(cur: Variant, to: Variant, vel: Variant) -> bool:
	if to is float:
		return _near_1(float(cur), float(to), float(vel))
	for k: int in _size(to):
		if not _near_1(float(cur[k]), float(to[k]), float(vel[k])):
			return false
	return true


static func _near_1(cur: float, to: float, vel: float) -> bool:
	var scale: float = maxf(1.0, absf(to))
	return absf(cur - to) <= SETTLE_EPS * scale and absf(vel) <= SETTLE_VEL * scale


func _show(look: Dictionary) -> void:
	if _atm == null or _atm.pinned or look.is_empty():
		return
	if _atm.kind == _to_kind and _close(_atm.current_look(), look, SETTLE_EPS):
		return
	_atm.show_look(look.duplicate(), _to_kind)


#True when every number in b lies within eps of the same key in a.
static func _close(a: Dictionary, b: Dictionary, eps: float = LOOK_EPS) -> bool:
	for key: String in b:
		var vb: Variant = b[key]
		var t: int = typeof(vb)
		if not t in [TYPE_FLOAT, TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4, TYPE_COLOR]:
			continue
		var va: Variant = a.get(key, null)
		if typeof(va) != t:
			return false
		if t == TYPE_FLOAT:
			if absf(float(va) - float(vb)) > eps:
				return false
			continue
		for k: int in _size(vb):
			if absf(float(va[k]) - float(vb[k])) > eps:
				return false
	return true


#Sea state target as (centre, footprint radius, state): the system sea, weighted down from SEA_REACH.x to SEA_REACH.y
#radii from the view centre, that is roughest. A pinned look or zone weather under the camera offers its sea over a
#SEA_ZONE_R footprint at the view centre.
func sea_target(s: MapWeatherSim, t: Vector2, now: int, zone: bool) -> Vector4:
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	var pinned: bool = _atm != null and _atm.pinned
	var best: Vector4 = Vector4(t.x, t.y, SEA_ZONE_R, 0.0)
	if _atm != null and (pinned or zone):
		best.w = float(_atm.current_look().get("sea", 0.0))
	if not pinned:
		for sys: Dictionary in s.systems:
			var c: Vector2 = s.centre_at(sys, now)
			var r: float = s.r_at(sys, now)
			var state: float = float(kinds.profile(sys["kind"]).get("sea", 0.0)) * s.i_at(sys, now)
			state *= 1.0 - smoothstep(r * SEA_REACH.x, r * SEA_REACH.y, c.distance_to(t))
			if state > best.w:
				best = Vector4(c.x, c.y, r * SEA_RADIUS_MUL, state)
	return best


#Writes the masses for every live system and holds the token while one meets the framed ground.
func place_masses(s: MapWeatherSim = null, now: int = -1) -> void:
	s = sim() if s == null else s
	now = CampaignClock.now() if now < 0 else now
	if s == null or masses == null or _camera == null:
		return
	var on: bool = GameSettings.map_weather >= GameSettings.MapQuality.LOW and shown()
	var entries: Array = []
	var bolts: Array[Dictionary] = []
	var seen: bool = false
	var live: Dictionary = {}
	if on:
		var kinds: MapWeatherKinds = MapAtmosphere.kinds()
		var nations: MapNationLookTable = MapNationLookTable.shared()
		var share: Dictionary = _sample.get("share", {})
		var stamp: int = Time.get_ticks_msec()
		var rect: Rect2 = MapAtmosphere.framed_ground(_camera, _camera.ground_y(_camera.target()))
		for sys: Dictionary in s.systems:
			var at: Vector4 = _eased_mass(int(sys["id"]), s, sys, now, stamp)
			live[int(sys["id"])] = true
			var c: Vector2 = Vector2(at.x, at.y)
			var r: float = at.z
			var i: float = at.w
			var nation: int = MapData.nation_at_img(c)
			entries.append({"pos": c, "ground": _camera.ground_y(c), "r": r, "i": i, "kind": sys["kind"],
				"id": int(sys["id"]), "nation": nation, "turn": s.turn_at(sys, now),
				"aspect": float((sys["shape"] as Vector3).x)})
			var framed: bool = rect.grow(r * 2.0).has_point(c)
			seen = seen or framed
			var flashes: float = kinds.flash_rate(sys["kind"], i)
			var over: bool = float(share.get(int(sys["id"]), 0.0)) >= MapWeatherField.OVER_SHARE
			if framed and flashes > 0.0 and not over and i >= MapWeatherMasses.MIN_I:
				bolts.append({"pos": c, "r": r, "rate": flashes, "id": int(sys["id"]),
					"color": MapNationLookTable.tinted(MapLightning.COLOR, nations.look_of(nation)["flash"])})
	if on:
		for id: int in _mass_ease.keys():
			if not live.has(id):
				_mass_ease.erase(id)
	else:
		_mass_ease.clear()
	_entries = entries
	_bolts = bolts
	_mass_on = on
	var n: int = masses.set_systems(entries)
	masses.visible = on
	masses.set_focus(_camera.target())
	masses.set_flash_lit(MapAtmosphere.FLASH_LIT if GameSettings.map_weather == GameSettings.MapQuality.ULTRA else 0.0)
	if cloud_lightning != null:
		cloud_lightning.set_sources(bolts)
		cloud_lightning.set_shown(on and n > 0)
	_placed_minute = now
	_placed_at = _camera.target()
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, on and n > 0 and seen)
	if not _masses_settled():
		set_process(true)


#The shown centre (x, y), radius (z) and strength (w) of a system; a new system or a snap shows the simulation at once.
func _eased_mass(id: int, s: MapWeatherSim, sys: Dictionary, now: int, stamp: int) -> Vector4:
	var to: Vector4 = Vector4(0.0, 0.0, s.r_at(sys, now), s.i_at(sys, now))
	var c: Vector2 = s.centre_at(sys, now)
	to.x = c.x
	to.y = c.y
	var e: TimeEase = _mass_ease.get(id, null)
	if e == null:
		e = TimeEase.new(to)
		e.snap_dist = MASS_SNAP
		_mass_ease[id] = e
	elif _snap_next:
		e.snap(to)
	else:
		e.set_target(to, stamp)
	return e.value()


func _masses_settled() -> bool:
	for id: int in _mass_ease:
		if not (_mass_ease[id] as TimeEase).is_settled():
			return false
	return true


#Walks every moving system and rewrites the mass instances and the cloud lightning sources from the shown values.
func _ease_masses(delta: float) -> void:
	if not _mass_on or _mass_ease.is_empty() or masses == null or _camera == null:
		return
	var moving: bool = false
	for id: int in _mass_ease:
		var e: TimeEase = _mass_ease[id]
		if not e.is_settled():
			e.step(delta)
			moving = true
	if not moving:
		return
	for e: Dictionary in _entries:
		var at: Vector4 = (_mass_ease[int(e["id"])] as TimeEase).value()
		var c: Vector2 = Vector2(at.x, at.y)
		e["pos"] = c
		e["ground"] = _camera.ground_y(c)
		e["r"] = at.z
		e["i"] = at.w
	for b: Dictionary in _bolts:
		var at: Vector4 = (_mass_ease[int(b["id"])] as TimeEase).value()
		b["pos"] = Vector2(at.x, at.y)
		b["r"] = at.z
	masses.set_systems(_entries)
	if cloud_lightning != null:
		cloud_lightning.set_sources(_bolts)


#Stamp of the patches and storms the field cells hold: the atmosphere revision and the storm ids, so a patch or storm
#placed between minutes reaches the cells.
static func field_stamp(s: MapWeatherSim) -> float:
	var ids: PackedInt32Array = PackedInt32Array()
	for sys: Dictionary in s.systems:
		ids.append(int(sys["id"]))
	return float(hash([s.atmo.revision() if s.atmo != null else -1, ids]) & 0xFFFFFF)


#Rebuilds the field cells when the minute, the zoom gain or the field stamp changes or the framed ground leaves the
#box; off while a look is pinned.
func _update_field(s: MapWeatherSim, now: int, gain: float) -> void:
	if field == null or _camera == null:
		return
	if _atm != null and _atm.pinned:
		field.set_off()
		_field_at = Vector3(-1.0, -1.0, -1.0)
		return
	var rect: Rect2 = MapAtmosphere.framed_ground(_camera, _camera.ground_y(_camera.target()))
	var at: Vector3 = Vector3(now, gain, field_stamp(s))
	if at.is_equal_approx(_field_at) and not field.needs_box(rect):
		return
	_field_at = at
	field.rebuild(s, rect, now, gain)


func _on_moved() -> void:
	if masses != null and _camera != null:
		masses.set_focus(_camera.target())
	if field != null and field.is_on() and _camera != null and shown():
		var rect: Rect2 = MapAtmosphere.framed_ground(_camera, _camera.ground_y(_camera.target()))
		if field.needs_box(rect):
			var s: MapWeatherSim = sim()
			if s != null:
				_field_at = Vector3(s.minute(), zoom_gain(_camera.zoom()), field_stamp(s))
				field.rebuild(s, rect, s.minute(), _field_at.y)


func _on_tier(_q: int) -> void:
	_placed_minute = -1
	if shown():
		sample()


func _on_ticked(_from_minute: int, to_minute: int) -> void:
	if not shown():
		return
	catch_up(to_minute)
	if _camera != null and sim() != null:
		place_masses(sim(), to_minute)


func _on_speed_changed(_speed: int) -> void:
	for id: int in _mass_ease:
		(_mass_ease[id] as TimeEase).on_speed_changed()


#A reopen after the map was hidden snaps to the weather now; an unlock resumes the ease from where it froze.
func _on_shown() -> void:
	var seen: bool = _view != null and _view.is_visible_in_tree()
	if shown():
		_timer.start()
		_placed_minute = -1
		if _seen and not _shown.is_empty():
			set_process(not _close(_shown, _to, SETTLE_EPS))
			sample()
		else:
			snap()
	else:
		_timer.stop()
		_rest(not seen)
	_seen = seen


#Stops the ease, cloud lightning and the masses token. hide also ends the ease on its target and hides the masses;
#otherwise the look and the masses hold still where they are. The next shown sample places the masses again.
func _rest(hide: bool = true) -> void:
	if hide and is_processing():
		_settle()
	set_process(false)
	_placed_minute = -1
	if masses != null:
		masses.visible = masses.visible and not hide
	if field != null and hide:
		field.settle()
	if cloud_lightning != null:
		cloud_lightning.set_shown(false)
	_holding = MapRenderGate.hold(_gate, TOKEN, _holding, false)


func _bind_clock() -> void:
	var clock: ClockRunner = GameState.clock
	if clock == _clock:
		return
	if _clock != null and is_instance_valid(_clock) and _clock.ticked.is_connected(_on_ticked):
		_clock.ticked.disconnect(_on_ticked)
		_clock.speed_changed.disconnect(_on_speed_changed)
	_clock = clock
	if _clock != null:
		_clock.ticked.connect(_on_ticked)
		_clock.speed_changed.connect(_on_speed_changed)
