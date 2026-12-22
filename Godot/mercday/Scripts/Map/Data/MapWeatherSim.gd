class_name MapWeatherSim extends RefCounted
#Regional weather in whole game-hour steps over a MapClimate. Moving systems (MapWeatherSystems kinds) enter from the
#west, north or south edge on an hourly hazard (MapStormTuning), pass through the phases of MapStormPhases weighted by
#the region under them (MapRegionWeather storm response, windward and lee from the orographic factor, suitability, and
#faster fading where the row's precip share is lower than where they formed), steer east under a map wide wave, show
#the kinds their place mixes (MapStormKindMix) under an elliptical eye profile, draw near storms in and merge with
#overlapping ones of any core, split when heavy or crossing a ridge, and leave past the east, north or south edge or end
#in the End phase. Storm Cap and Quadrant Cap bound the count; motion that carries a storm over the quadrant cap fades
#the smallest mass ones there. A new campaign seeds its opening storms inside the map. Every ZONE_CELLS square of
#cells keeps an ambient kind drawn from its MapRegionWeather row weights, biased by its last kind and its upwind
#neighbour, among the kinds the conditions allow and never a storm kind; a zone a storm leaves holds Overcast or Light
#Rain for a wake and is marked wet. Local atmospheres (MapAtmoSim) step after the ambient draw and take the Fog and Smog
#weight of the zones their rules cover; a patch that outweighs the storms at a point names its kind there. All
#randomness is seeded by world seed and step, so a replay from the same state gives the same weather; to_dict and
#from_dict carry the state.

const STEP_MINUTES: int = 60
const MAX_SYSTEMS: int = 24
const CATCHUP_STEPS: int = 48
const WARMUP_STEPS: int = 24
const ZONE_CELLS: int = 4
const ZONE_HALF: int = 2
const SPAWN_MIN_SUIT: float = 0.5
const SPAWNED_KEEP: int = 64
const DEFAULT_SEED: int = 52219
const SPEED_PX_PER_H: float = 30.0
const SYSTEM_WINS: float = 0.25
#Eye profile: flat out to EYE radii, then (1 - u^2)^2 to the radius; the cloud skirt reaches SKIRT radii and the edge
#swells and dents by EDGE_RAG in EDGE_LOBES lobes.
const EYE: float = 0.12
const SKIRT: float = 1.25
const EDGE_RAG: float = 0.12
const EDGE_LOBES: float = 5.0
const EDGE_PHASE_STEP: float = 2.39996
const DEAD: float = 0.03
const START_INTENSITY: float = 0.2
const RADIUS_EASE: float = 0.3
const RADIUS_INTENSITY: float = 0.4
const MERGE_RADIUS_CAP: float = 2.0
const MERGE_GROWTH: float = 1.1
const MERGE_KEEP: float = 0.7
const SPLIT_SHRINK: float = 0.7
const SPLIT_CHILD: float = 0.5
const SEED_TRIES: int = 512
const SEED_SALT: int = 83
const FRONT_REACH: float = 1.5
const FRONT_BONUS: float = 0.5
const UPWIND_PX: float = 192.0
const PERSIST_SPAWN: float = 1.25
const AMBIENT_LAST: float = 0.5
const AMBIENT_UPWIND: float = 0.35
const AMBIENT_DROP_SUIT: float = 0.05
const DRY_DRAG: float = 1.0
const CHARGE_WARM_C: float = 12.0
const CHARGE_COLD: float = 0.3
const CHARGE_EASE: float = 0.1
const WET_HOLD: float = 0.5
const CITY_SMOG: float = 3.0
const DRY_NIGHT_CLEAR: float = 1.5
const DRY_NIGHT_MOIST: float = 0.4
const WINDY_REF: float = 0.55
const PHASE_START: int = 0
const PHASE_MIDDLE: int = 1
const PHASE_HEIGHTEN: int = 2
const PHASE_FADE: int = 3
const PHASE_END: int = 4
const EDGES: PackedStringArray = ["W", "N", "S"]
const RIDGE_SIDE_RAD: float = 0.5
const STEER_WAVE_SALT: int = 71

var climate: MapClimate
var systems_table: MapWeatherSystems
var tuning: MapStormTuning
var phases: MapStormPhases
#Shared with the climate, so wind meander and gusts follow the same world.
var world_seed: int = DEFAULT_SEED:
	set(v):
		world_seed = v
		if climate != null:
			climate.world_seed = v
var step: int = 0
#Each: {id, kind StringName, core StringName (the kind it entered as), x, y (img px), r, r_goal (px), i (0..1), vx, vy
#(px per hour), age, life, home (precip share of the row where it formed), phase (PHASE_*), phase_age (h), steer (rad
#off the steering heading, + turns south), spin (rad per hour, + counterclockwise), angle (rad), shape Vector3 (aspect,
#orientation rad, pattern seed), charge (0..1), mass (i * r^2 / core Radius Max^2), entry ("W", "N", "S" or "" when
#placed), crowd (true while among the smallest mass storms over Quadrant Cap in its quadrant)}.
var systems: Array[Dictionary] = []
#Counts since start: merge, split, overflow (storms newly crowded out) and seed.
var tally: Dictionary = {}
#Ambient kind per zone, as an index into climate.table.kind_ids.
var zones: PackedInt32Array = PackedInt32Array()
var zw: int = 0
var zh: int = 0
#Hours of storm wake left per zone.
var wake: PackedInt32Array = PackedInt32Array()
#Step a zone was last marked wet by a passing storm, -1 when never.
var wet: PackedInt32Array = PackedInt32Array()
#Recent spawns: {kind, x, y, step, temp, moisture, water}.
var spawned: Array[Dictionary] = []
var _next_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _kind_index: Dictionary = {}
var _wind: MapStormWind
#1 per zone under a storm at the end of the last step.
var _covered: PackedByteArray = PackedByteArray()
var atmo: MapAtmoSim


static func create(at_climate: MapClimate, table: MapWeatherSystems = null, world: int = DEFAULT_SEED) -> MapWeatherSim:
	var out: MapWeatherSim = MapWeatherSim.new()
	out.climate = at_climate
	out.systems_table = table if table != null else MapWeatherSystems.load_default()
	out.world_seed = world
	out.zw = ceili(at_climate.w / float(ZONE_CELLS))
	out.zh = ceili(at_climate.h / float(ZONE_CELLS))
	out.tuning = MapStormTuning.shared()
	out.phases = MapStormPhases.shared()
	out.zones.resize(out.zw * out.zh)
	out.wake.resize(out.zones.size())
	out.wet.resize(out.zones.size())
	out.wet.fill(-1)
	out._covered.resize(out.zones.size())
	var ids: Array[StringName] = at_climate.table.kind_ids
	for i: int in ids.size():
		out._kind_index[ids[i]] = i
	out.atmo = MapAtmoSim.create(out)
	return out


#Fresh state at the step holding minute, warmed up over the WARMUP_STEPS hours before it; seeded places the opening
#storms of a new campaign (seed_storms) before the warmup.
func start(minute: int, seeded: bool = false) -> void:
	systems.clear()
	spawned.clear()
	tally = {"merge": 0, "split": 0, "overflow": 0, "seed": 0}
	_next_id = 1
	zones.fill(0)
	wake.fill(0)
	wet.fill(-1)
	_covered.fill(0)
	atmo.reset()
	step = floori(minute / float(STEP_MINUTES)) - WARMUP_STEPS
	climate.set_time(step * STEP_MINUTES)
	for z: int in zones.size():
		_rng.seed = hash([world_seed, step, z])
		zones[z] = _draw_ambient(z)
	if seeded:
		seed_storms()
	for k: int in WARMUP_STEPS:
		step_once()


#Whole steps up to the step holding minute, at most CATCHUP_STEPS; a longer gap runs only its last CATCHUP_STEPS hours.
func advance_to(minute: int) -> int:
	var target: int = floori(minute / float(STEP_MINUTES))
	var n: int = target - step
	if n <= 0:
		return 0
	if n > CATCHUP_STEPS:
		step = target - CATCHUP_STEPS
		n = CATCHUP_STEPS
	for k: int in n:
		step_once()
	return n


func step_once() -> void:
	for s: Dictionary in systems:
		s["i_prev"] = s["i"]
		s["r_prev"] = s["r"]
	step += 1
	climate.set_time(step * STEP_MINUTES)
	_rng.seed = hash([world_seed, step])
	_evolve()
	_advect()
	interact()
	merge_systems()
	split_systems()
	_cull_edges()
	_spawn()
	_overflow()
	_wake()
	_ambient()
	atmo.step_once()


func minute() -> int:
	return step * STEP_MINUTES


#Weather under img px p: {kind, strength, system}. Where the strength union of the storms reaching p is SYSTEM_WINS or
#more, kind is the largest weight kind of their mix and system the id of the strongest. Else a local atmosphere patch
#whose strength, less the storm share, is SYSTEM_WINS or more names its kind, with system -1; else the ambient zone
#kind and system -1. Centres are carried forward by velocity to minute so motion between steps is smooth.
func weather_at(p: Vector2, at_minute: int = -1) -> Dictionary:
	var best: Dictionary = mix_at(p, at_minute)
	var mix: MapStormKindMix = climate.kind_mix()
	var c: int = climate.cell_at(p)
	if mix.s >= SYSTEM_WINS:
		var kind: StringName = mix.top_kind() if c < 0 or c >= climate.w * climate.h else _at_cell(mix.top_kind(), c)
		return {"kind": kind, "strength": mix.s, "system": best["id"]}
	var patch: Dictionary = atmo.point(p, at_minute)
	var ps: float = float(patch["s"]) * (1.0 - smoothstep(0.2, 0.6, mix.s))
	if ps >= SYSTEM_WINS:
		return {"kind": patch["kind"], "strength": ps, "system": -1}
	return {"kind": _at_cell(climate.table.kind_ids[zones[zone_of(c)]], c), "strength": 1.0, "system": -1}


#Resolves the climate kind mix for the storms reaching img px p at minute; returns the strongest of them, {} for none.
func mix_at(p: Vector2, at_minute: int = -1) -> Dictionary:
	var mix: MapStormKindMix = climate.kind_mix()
	mix.begin()
	var best: Dictionary = {}
	var best_s: float = 0.0
	var t: float = _step_t(at_minute)
	for s: Dictionary in systems:
		var off: Vector2 = Vector2(float(s["x"]) + float(s["vx"]) * t - p.x, float(s["y"]) + float(s["vy"]) * t - p.y)
		if off.length_squared() >= extent(s, at_minute) ** 2:
			continue
		var d: float = reach(s, p, at_minute)
		if d >= SKIRT:
			continue
		var i: float = i_at(s, at_minute)
		var st: float = profile(d) * i
		mix.add(core_class(s), st, profile(d / SKIRT) * i, float(s["charge"]), d)
		if st > best_s or best.is_empty():
			best_s = st
			best = s
	if not best.is_empty():
		mix.sample(p)
	mix.resolve()
	return best


#Mix class of storm s: MapStormKindMix.CORE_PRECIP for a rain or snow core, CORE_DUST for a dust core, else the slot of
#its kind.
func core_class(s: Dictionary) -> int:
	match systems_table.group_of(StringName(s.get("core", s["kind"]))):
		&"rain", &"snow":
			return MapStormKindMix.CORE_PRECIP
		&"dust":
			return MapStormKindMix.CORE_DUST
	return climate.kind_mix().slot(s["kind"])


#Kind that falls at cell c in place of kind: a snow kind above the snow limit gives way to its stand-in.
func _at_cell(kind: StringName, c: int) -> StringName:
	var k: int = int(_kind_index.get(kind, -1))
	if k < 0 or not _too_warm_for_snow(k, c):
		return kind
	var to: int = _stand_in(k, c)
	return climate.table.kind_ids[to] if to >= 0 else &"clear"


#True when kind index k drops snow and cell c is over Freeze C + Snow Band C.
func _too_warm_for_snow(k: int, c: int) -> bool:
	if climate.table.snowing[k] == 0:
		return false
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	return climate.temperature(c) > t.freeze_c + t.snow_band_c


#Eye profile of system s at p: 1 inside the eye to 0 at its ragged elliptical radius; scale stretches the radius.
func falloff(s: Dictionary, p: Vector2, at_minute: int = -1, scale: float = 1.0) -> float:
	return profile(reach(s, p, at_minute) / scale)


#Distance from system s to p in radii: elliptical by aspect, turned by turn_at, ragged at the edge.
func reach(s: Dictionary, p: Vector2, at_minute: int = -1) -> float:
	var shape: Vector3 = s["shape"]
	return reach_at(centre_at(s, at_minute), r_at(s, at_minute), p, shape.x, turn_at(s, at_minute), edge_phase(s))


#Heading of the long axis of system s at minute: angle carried forward by spin, plus the shape orientation.
func turn_at(s: Dictionary, at_minute: int = -1) -> float:
	var shape: Vector3 = s["shape"]
	return float(s["angle"]) + float(s["spin"]) * _step_t(at_minute) + shape.y


#Phase of the ragged edge lobes of system s, from its shape seed.
static func edge_phase(s: Dictionary) -> float:
	var shape: Vector3 = s["shape"]
	return fposmod(shape.z * EDGE_PHASE_STEP, TAU)


#Profile of distance d in radii: 1 inside EYE, (1 - u^2)^2 over u = (d - EYE) / (1 - EYE), 0 from 1 out.
static func profile(d: float) -> float:
	var u: float = clampf((d - EYE) / (1.0 - EYE), 0.0, 1.0)
	var k: float = 1.0 - u * u
	return k * k


#Distance in radii where the profile is f, for 0 < f <= 1.
static func profile_reach(f: float) -> float:
	return EYE + (1.0 - EYE) * sqrt(maxf(1.0 - sqrt(clampf(f, 0.0, 1.0)), 0.0))


#Distance from centre to p in radii r of an ellipse aspect long by 1 / aspect wide turned by turn, with EDGE_LOBES
#lobes of EDGE_RAG at edge phase edge; edge below 0 gives a smooth edge.
static func reach_at(centre: Vector2, r: float, p: Vector2, aspect: float = 1.0, turn: float = 0.0,
		edge: float = -1.0) -> float:
	var q: Vector2 = (p - centre).rotated(-turn)
	var k: float = sqrt(maxf(aspect, 0.01))
	var d: float = Vector2(q.x / k, q.y * k).length() / maxf(r, 1.0)
	if edge >= 0.0 and d > 0.0:
		d /= 1.0 + EDGE_RAG * sin(EDGE_LOBES * q.angle() + edge)
	return d


#Profile at p of a round system of radius r at centre.
static func falloff_at(centre: Vector2, r: float, p: Vector2) -> float:
	return profile(reach_at(centre, r, p))


#Largest distance in img px from the centre where system s reaches, skirt included.
func extent(s: Dictionary, at_minute: int = -1) -> float:
	var a: float = maxf(float((s["shape"] as Vector3).x), 0.01)
	return r_at(s, at_minute) * sqrt(maxf(a, 1.0 / a)) * SKIRT / (1.0 - EDGE_RAG)


func centre_at(s: Dictionary, at_minute: int = -1) -> Vector2:
	var t: float = _step_t(at_minute)
	return Vector2(float(s["x"]) + float(s["vx"]) * t, float(s["y"]) + float(s["vy"]) * t)


#Intensity and radius at minute run from the previous step's value to the current one across the step, so they meet
#at each step boundary; minute below 0 gives the current value.
func i_at(s: Dictionary, at_minute: int = -1) -> float:
	if at_minute < 0:
		return float(s["i"])
	return lerpf(float(s.get("i_prev", s["i"])), float(s["i"]), _step_t(at_minute))


func r_at(s: Dictionary, at_minute: int = -1) -> float:
	if at_minute < 0:
		return float(s["r"])
	return lerpf(float(s.get("r_prev", s["r"])), float(s["r"]), _step_t(at_minute))


func _step_t(at_minute: int) -> float:
	return 0.0 if at_minute < 0 else clampf((at_minute - minute()) / float(STEP_MINUTES), 0.0, 1.0)


func zone_of(c: int) -> int:
	return floori(climate.row_of(c) / float(ZONE_CELLS)) * zw + floori((c % climate.w) / float(ZONE_CELLS))


func zone_cell(z: int) -> int:
	var x: int = mini((z % zw) * ZONE_CELLS + ZONE_HALF, climate.w - 1)
	var y: int = mini(floori(z / float(zw)) * ZONE_CELLS + ZONE_HALF, climate.h - 1)
	return y * climate.w + x


func ambient_kind(z: int) -> StringName:
	return climate.table.kind_ids[zones[z]]


#Suitability of a system kind at a cell for the current step.
func suit(kind: StringName, c: int) -> float:
	return systems_table.suitability(kind, climate.temperature(c), climate.moisture(c), wind_strength(c),
		climate.water[c], climate.oro(c), climate.hour)


#Surface wind under img px p at minute (MapStormWind), heading times strength.
func wind_at(p: Vector2, at_minute: int = -1) -> Vector2:
	return storm_wind().wind_at(p, at_minute)


func storm_wind() -> MapStormWind:
	if _wind == null:
		_wind = MapStormWind.create(self)
	return _wind


func wind_strength(c: int) -> float:
	return minf(climate.wind(c).length(), 1.0)


#Spawn weight of a kind at a cell: suitability raised by matching systems upwind and the zone's ambient kind.
func spawn_score(kind: StringName, c: int) -> float:
	var s: float = suit(kind, c)
	if s <= 0.0:
		return 0.0
	var group: StringName = systems_table.group_of(kind)
	var wv: Vector2 = climate.wind(c)
	var upwind: Vector2 = climate.centre_of(c) - (wv.normalized() * UPWIND_PX if wv.length_squared() > 0.0001 else Vector2.ZERO)
	var front: float = 0.0
	for sys: Dictionary in systems:
		var reach: float = float(sys["r"]) * FRONT_REACH
		if systems_table.group_of(sys["kind"]) == group and upwind.distance_to(Vector2(sys["x"], sys["y"])) < reach:
			front = maxf(front, float(sys["i"]))
	s *= 1.0 + FRONT_BONUS * front
	var amb: StringName = ambient_kind(zone_of(c))
	if amb == kind or (systems_table.has(amb) and systems_table.group_of(amb) == group):
		s *= PERSIST_SPAWN
	return s


#Place a system directly, in phase MIDDLE with no entry edge; returns it.
func add_system(kind: StringName, at: Vector2, radius: float, intensity: float, life: int = 24) -> Dictionary:
	var s: Dictionary = {"id": _next_id, "kind": kind, "x": at.x, "y": at.y, "r": radius, "r_goal": radius, "i": intensity,
		"i_prev": intensity, "r_prev": radius, "vx": 0.0, "vy": 0.0, "age": 0, "life": life,
		"home": float(climate.row(climate.cell_at(at))["precip_share"])}
	_next_id += 1
	_fill_defaults(s)
	systems.append(s)
	return s


#Sets every storm field s lacks to its default and drops the drift fields of older saves.
func _fill_defaults(s: Dictionary) -> void:
	var defaults: Dictionary = {"core": s["kind"], "phase": PHASE_MIDDLE, "phase_age": 0, "steer": 0.0, "angle": 0.0,
		"shape": Vector3(1.0, 0.0, 0.0), "charge": 0.0, "entry": "", "crowd": false}
	for key: String in defaults:
		if not s.has(key):
			s[key] = defaults[key]
	s.erase("dx")
	s.erase("dy")
	if not s.has("spin"):
		s["spin"] = spin_of(s)
	if not s.has("mass"):
		s["mass"] = mass_of(s)


#Record of the system's core kind, or of its kind when the core is unknown.
func core_record(s: Dictionary) -> Dictionary:
	var r: Dictionary = systems_table.record(StringName(s.get("core", s["kind"])))
	return r if not r.is_empty() else systems_table.record(s["kind"])


#i * r^2 / core Radius Max^2.
func mass_of(s: Dictionary) -> float:
	var r: Dictionary = core_record(s)
	var top: float = float(r["radius"].y) if not r.is_empty() else 1.0
	return float(s["i"]) * float(s["r"]) * float(s["r"]) / maxf(top * top, 1.0)


#Rad per hour, counterclockwise: Spin Rate times the core's Spin times intensity.
func spin_of(s: Dictionary) -> float:
	return tuning.num("Spin Rate") * float(core_record(s).get("spin", MapWeatherSystems.SPIN_DEFAULT)) * float(s["i"])


#Each system takes the kind its kind mix shows at its centre, rolls its phase, eases i toward the phase target at core
#Growth up or Decay down, eases r toward r_goal scaled by i and charge toward charge_target, and turns by its spin.
#Intensity under DEAD sets FADE outside END; a storm in END is removed once under DEAD.
func _evolve() -> void:
	var keep: Array[Dictionary] = []
	for s: Dictionary in systems:
		var c: int = climate.cell_at(Vector2(s["x"], s["y"]))
		var to: StringName = climate.kind_mix().kind_at(Vector2(s["x"], s["y"]), core_class(s), float(s["i"]),
			float(s["charge"]))
		if to != &"" and systems_table.has(to):
			s["kind"] = to
		var r: Dictionary = core_record(s)
		s["age"] = int(s["age"]) + 1
		s["phase_age"] = int(s["phase_age"]) + 1
		var f: Vector3 = phase_inputs(s, c)
		set_phase(s, phases.next_phase(int(s["phase"]), int(s["phase_age"]), f.x, f.y, f.z, float(s["mass"]),
			_rng.randf()))
		var goal_i: float = phases.target(int(s["phase"]))
		var i: float = float(s["i"])
		i = move_toward(i, goal_i, float(r["growth"]) if goal_i > i else float(r["decay"]))
		s["i"] = i
		var goal: float = float(s["r_goal"]) * (1.0 - RADIUS_INTENSITY + RADIUS_INTENSITY * i)
		s["r"] = float(s["r"]) + (goal - float(s["r"])) * RADIUS_EASE
		s["charge"] = move_toward(float(s["charge"]), charge_target(s, c), CHARGE_EASE)
		s["spin"] = spin_of(s)
		s["angle"] = fposmod(float(s["angle"]) + float(s["spin"]), TAU)
		s["mass"] = mass_of(s)
		if i < DEAD:
			if int(s["phase"]) == PHASE_END:
				continue
			set_phase(s, PHASE_FADE)
		keep.append(s)
	systems = keep


#Sets phase p, restarting phase_age when it changes.
static func set_phase(s: Dictionary, p: int) -> void:
	if int(s["phase"]) != p:
		s["phase"] = p
		s["phase_age"] = 0


#Phase weight multipliers of system s at cell c: Vector3(feed, drag, kill). Feed is the row's Storm Feed times the
#orographic factor above 1 times the suitability of the kind; drag is Storm Drag divided by the orographic factor below
#1, raised where the place is drier than where the storm formed; kill is Storm Kill. A crowded storm has no feed and
#its kill is times Overflow End.
func phase_inputs(s: Dictionary, c: int) -> Vector3:
	var row: Dictionary = climate.row(c)
	var o: float = climate.oro(c)
	var drag: float = float(row["storm_drag"]) / minf(o, 1.0) * maxf(1.0 + DRY_DRAG * drying(s, c), 0.0)
	if s.get("crowd", false):
		return Vector3(0.0, drag, float(row["storm_kill"]) * tuning.num("Overflow End"))
	var feed: float = float(row["storm_feed"]) * maxf(o, 1.0) * suit(s["kind"], c)
	return Vector3(feed, drag, float(row["storm_kill"]))


#Normalised next phase chances of system s at its centre for the current step.
func phase_weights(s: Dictionary) -> PackedFloat32Array:
	var c: int = climate.cell_at(Vector2(s["x"], s["y"]))
	var f: Vector3 = phase_inputs(s, c)
	return phases.weights(int(s["phase"]), f.x, f.y, f.z, float(s["mass"]))


#Charge system s tends to at cell c: core Charge times the row's Storm Charge, times CHARGE_COLD under CHARGE_WARM_C.
func charge_target(s: Dictionary, c: int) -> float:
	var warm: float = 1.0 if climate.temperature(c) >= CHARGE_WARM_C else CHARGE_COLD
	return clampf(float(core_record(s).get("charge", 0.0)) * float(climate.row(c)["storm_charge"]) * warm, 0.0, 1.0)


#Extra fade share for a rain or snow system at cell c: up to 1 where the place is drier than where it formed, down to
#-WET_HOLD where it is wetter, 0 for other kinds or alike places.
func drying(s: Dictionary, c: int) -> float:
	var k: int = int(_kind_index.get(s["kind"], -1))
	if k < 0 or climate.table.precip[k] == 0:
		return 0.0
	var here: float = float(climate.row(c)["precip_share"])
	var home: float = float(s.get("home", here))
	var most: float = maxf(home, here)
	return clampf((home - here) / most, -WET_HOLD, 1.0) if most > 0.0 else 0.0


#Map wide steering angle off east at the current step: a sine of Steer Wave rad whose period and phase come from the
#world seed.
func steer_wave() -> float:
	var t: MapStormTuning = tuning
	var hours: float = 24.0 * lerpf(t.num("Steer Wave Min Days"), t.num("Steer Wave Max Days"), _seed01(1))
	return t.num("Steer Wave") * sin(TAU * step / maxf(hours, 1.0) + _seed01(2) * TAU)


func _seed01(salt: int) -> float:
	return float(hash([world_seed, STEER_WAVE_SALT, salt]) & 0xFFFF) / 65535.0


#Each system walks its steer, turns away from high ground ahead, moves along the steering heading at core Speed times
#the Storm Speed under it with at least Vx Floor of it eastward, and leaves once past the east, north or south edge by
#its radius.
func _advect() -> void:
	var wave: float = steer_wave()
	var clamp_rad: float = tuning.num("Steer Clamp")
	var walk: float = tuning.num("Steer Walk")
	var floor_x: float = tuning.num("Vx Floor")
	for s: Dictionary in systems:
		var at: Vector2 = Vector2(s["x"], s["y"])
		var steer: float = float(s["steer"]) + _rng.randf_range(-walk, walk)
		steer = clampf(steer + _ridge_turn(at, wave + steer), -clamp_rad, clamp_rad)
		s["steer"] = steer
		var speed: float = SPEED_PX_PER_H * float(core_record(s).get("speed", 0.0)) \
			* float(climate.row(climate.cell_at(at))["storm_speed"])
		var v: Vector2 = Vector2.RIGHT.rotated(wave + steer) * speed
		v.x = maxf(v.x, floor_x * speed)
		s["vx"] = v.x
		s["vy"] = v.y
		s["x"] = at.x + v.x
		s["y"] = at.y + v.y


#Drops every system whose centre lies past the east, north or south edge by more than its radius.
func _cull_edges() -> void:
	var wide: float = climate.w * MapClimate.CELL_PX
	var tall: float = climate.h * MapClimate.CELL_PX
	var keep: Array[Dictionary] = []
	for s: Dictionary in systems:
		var r: float = float(s["r"])
		if float(s["x"]) <= wide + r and float(s["y"]) >= -r and float(s["y"]) <= tall + r:
			keep.append(s)
	systems = keep


#Steer change at p heading along angle: Ridge Push away from the side whose ground Ridge Ahead Px ahead stands Ridge
#Level or more above p; 0 when neither or both sides do.
func _ridge_turn(p: Vector2, heading: float) -> float:
	var here: float = climate.level[climate.cell_at(p)]
	var ahead: float = tuning.num("Ridge Ahead Px")
	var rise: float = tuning.num("Ridge Level")
	var turn: float = 0.0
	for side: float in [-1.0, 1.0]:
		var q: Vector2 = p + Vector2.RIGHT.rotated(heading + side * RIDGE_SIDE_RAD) * ahead
		if climate.level[climate.cell_at(q)] - here >= rise:
			turn -= side * tuning.num("Ridge Push")
	return turn


#Storm pairs closer than Interact Reach times their summed radii draw together: each moves Pull Px per hour toward the
#pair centre and Orbit Px per hour counterclockwise around it, both times the other's share of the pair mass. A split
#pair (_split_pair) neither draws together nor merges.
func interact() -> void:
	var n: int = systems.size()
	if n < 2:
		return
	_part_pairs()
	var px: PackedFloat32Array = PackedFloat32Array()
	var py: PackedFloat32Array = PackedFloat32Array()
	var pr: PackedFloat32Array = PackedFloat32Array()
	var pm: PackedFloat32Array = PackedFloat32Array()
	for s: Dictionary in systems:
		px.append(float(s["x"]))
		py.append(float(s["y"]))
		pr.append(float(s["r"]))
		pm.append(float(s["mass"]))
	var mx: PackedFloat32Array = PackedFloat32Array()
	var my: PackedFloat32Array = PackedFloat32Array()
	mx.resize(n)
	my.resize(n)
	var reach: float = tuning.num("Interact Reach")
	var pull: float = tuning.num("Pull Px")
	var orbit: float = tuning.num("Orbit Px")
	var moved: bool = false
	for a: int in n:
		var ax: float = px[a]
		var ay: float = py[a]
		var ar: float = pr[a]
		for b: int in range(a + 1, n):
			var dx: float = px[b] - ax
			var dy: float = py[b] - ay
			var lim: float = (ar + pr[b]) * reach
			var d2: float = dx * dx + dy * dy
			if d2 >= lim * lim or d2 < 0.0001 or _split_pair(systems[a], systems[b]):
				continue
			var d: float = sqrt(d2)
			var ux: float = dx / d
			var uy: float = dy / d
			var total: float = pm[a] + pm[b]
			var wa: float = pm[b] / total if total > 0.0001 else 0.5
			var near: float = minf(pull, d * 0.5)
			mx[a] += wa * (near * ux - orbit * uy)
			my[a] += wa * (near * uy + orbit * ux)
			mx[b] += (1.0 - wa) * (-near * ux + orbit * uy)
			my[b] += (1.0 - wa) * (-near * uy - orbit * ux)
			moved = true
	if not moved:
		return
	for k: int in n:
		if mx[k] == 0.0 and my[k] == 0.0:
			continue
		var s: Dictionary = systems[k]
		s["x"] = px[k] + mx[k]
		s["y"] = py[k] + my[k]
		s["vx"] = float(s["vx"]) + mx[k]
		s["vy"] = float(s["vy"]) + my[k]


#Storms of any cores closer than Merge Reach times their summed radii join into one (_join).
func merge_systems() -> void:
	var px: PackedFloat32Array = PackedFloat32Array()
	var py: PackedFloat32Array = PackedFloat32Array()
	var pr: PackedFloat32Array = PackedFloat32Array()
	for s: Dictionary in systems:
		px.append(float(s["x"]))
		py.append(float(s["y"]))
		pr.append(float(s["r"]))
	var reach: float = tuning.num("Merge Reach")
	_part_pairs()
	var n: int = px.size()
	var i: int = 0
	while i < n:
		var ax: float = px[i]
		var ay: float = py[i]
		var ar: float = pr[i]
		var j: int = i + 1
		while j < n:
			var dx: float = px[j] - ax
			var dy: float = py[j] - ay
			var lim: float = (ar + pr[j]) * reach
			if dx * dx + dy * dy < lim * lim and not _split_pair(systems[i], systems[j]):
				var a: Dictionary = systems[i]
				_join(a, systems[j])
				systems.remove_at(j)
				px.remove_at(j)
				py.remove_at(j)
				pr.remove_at(j)
				n -= 1
				ax = float(a["x"])
				ay = float(a["y"])
				ar = float(a["r"])
				px[i] = ax
				py[i] = ay
				pr[i] = ar
				j = i + 1
			else:
				j += 1
		i += 1


#True when one of a and b split from the other (_mass_split, _ridge_split) and the two have not yet parted.
static func _split_pair(a: Dictionary, b: Dictionary) -> bool:
	return (int(a.get("parent", -1)) == int(b["id"]) and not bool(a.get("parted", true))) \
		or (int(b.get("parent", -1)) == int(a["id"]) and not bool(b.get("parted", true)))


#A split child parts from its parent once they stand Interact Reach times their summed radii apart, or once the
#parent is gone; from then on the pair draws together and merges like any other.
func _part_pairs() -> void:
	var reach: float = tuning.num("Interact Reach")
	for s: Dictionary in systems:
		if bool(s.get("parted", true)):
			continue
		var parent: Dictionary = {}
		for o: Dictionary in systems:
			if int(o["id"]) == int(s.get("parent", -1)):
				parent = o
				break
		if parent.is_empty():
			s["parted"] = true
			continue
		var lim: float = (float(s["r"]) + float(parent["r"])) * reach
		if Vector2(float(s["x"]) - float(parent["x"]), float(s["y"]) - float(parent["y"])).length_squared() >= lim * lim:
			s["parted"] = true


#Folds b into a: the core, kind, home and entry of the larger mass; i = max + MERGE_KEEP * min, capped at 1; r =
#MERGE_GROWTH * sqrt(ra^2 + rb^2) up to MERGE_RADIUS_CAP core Radius Max; centre, velocity, charge, steer and spin mass
#weighted; phase Heighten from hour 0.
func _join(a: Dictionary, b: Dictionary) -> void:
	var ma: float = float(a["mass"])
	var mb: float = float(b["mass"])
	var t: float = mb / (ma + mb) if ma + mb > 0.0001 else 0.5
	var big: Dictionary = a if ma >= mb else b
	var cap: float = float(core_record(big)["radius"].y) * MERGE_RADIUS_CAP
	var ra: float = float(a["r"])
	var rb: float = float(b["r"])
	var r: float = minf(MERGE_GROWTH * sqrt(ra * ra + rb * rb), cap)
	var left: int = maxi(int(a["life"]) - int(a["age"]), int(b["life"]) - int(b["age"]))
	for key: String in ["kind", "core", "home", "entry"]:
		if big.has(key):
			a[key] = big[key]
	for key: String in ["x", "y", "vx", "vy", "charge", "steer", "spin"]:
		a[key] = lerpf(float(a.get(key, 0.0)), float(b.get(key, 0.0)), t)
	a["i"] = minf(1.0, maxf(float(a["i"]), float(b["i"])) + MERGE_KEEP * minf(float(a["i"]), float(b["i"])))
	a["r"] = r
	a["r_goal"] = minf(maxf(r, maxf(float(a["r_goal"]), float(b["r_goal"]))), cap)
	a["age"] = mini(int(a["age"]), int(b["age"]))
	a["life"] = int(a["age"]) + left
	a["phase"] = PHASE_HEIGHTEN
	a["phase_age"] = 0
	a["crowd"] = false
	a["mass"] = mass_of(a)
	tally["merge"] = int(tally.get("merge", 0)) + 1


#Each storm may split once per hour, times the Storm Split under it. A Middle or Heighten storm over Split Mass sheds a
#child (_mass_split) at Mass Split; a storm crossing a ridge (_ridge_ahead) parts in two halves (_ridge_split) at Ridge
#Split. A split skips at Storm Cap storms or when the child's quadrant holds Quadrant Cap.
func split_systems() -> void:
	var cap: int = int(tuning.num("Storm Cap"))
	var counts: PackedInt32Array = quadrant_counts()
	var born: Array[Dictionary] = []
	for s: Dictionary in systems:
		if systems.size() + born.size() >= cap:
			break
		var at: Vector2 = Vector2(s["x"], s["y"])
		var mul: float = float(climate.row(climate.cell_at(at))["storm_split"])
		var phase: int = int(s["phase"])
		var twin: Dictionary = {}
		if (phase == PHASE_MIDDLE or phase == PHASE_HEIGHTEN) and float(s["mass"]) > tuning.num("Split Mass") \
				and _rng.randf() < tuning.num("Mass Split") * mul:
			twin = _mass_split(s, counts)
		elif _ridge_ahead(s) and _rng.randf() < tuning.num("Ridge Split") * mul:
			twin = _ridge_split(s, counts)
		if not twin.is_empty():
			born.append(twin)
	systems.append_array(born)


#Child of s at SPLIT_CHILD r south of it with SPLIT_CHILD of its radius, in Start with parent the id of s, not yet
#parted (_part_pairs); s takes Fade. {} when the child's quadrant is full.
func _mass_split(s: Dictionary, counts: PackedInt32Array) -> Dictionary:
	var r: float = float(s["r"])
	var child: Dictionary = _split_child(s, Vector2(s["x"], s["y"]) + Vector2(0.0, SPLIT_CHILD * r), counts)
	if child.is_empty():
		return child
	child["r"] = r * SPLIT_CHILD
	child["r_goal"] = float(s["r_goal"]) * SPLIT_CHILD
	child["r_prev"] = child["r"]
	child["phase"] = PHASE_START
	child["mass"] = mass_of(child)
	set_phase(s, PHASE_FADE)
	return child


#Halves of s at SPLIT_SHRINK of its radius, SPLIT_CHILD r either side of its track and Split Steer rad apart, the
#second with parent the id of s, not yet parted. {} when either half would take a quadrant over Quadrant Cap.
func _ridge_split(s: Dictionary, counts: PackedInt32Array) -> Dictionary:
	var side: Vector2 = Vector2(s["vx"], s["vy"]).orthogonal().normalized()
	if side == Vector2.ZERO:
		side = Vector2.DOWN
	var r: float = float(s["r"]) * SPLIT_SHRINK
	var off: Vector2 = side * float(s["r"]) * SPLIT_CHILD
	var at: Vector2 = Vector2(s["x"], s["y"])
	var q_from: int = quadrant_of(at)
	var q_to: int = quadrant_of(at - off)
	if q_to != q_from:
		if counts[q_to] >= int(tuning.num("Quadrant Cap")):
			return {}
		counts[q_to] += 1
		counts[q_from] -= 1
	var child: Dictionary = _split_child(s, at + off, counts)
	if child.is_empty():
		if q_to != q_from:
			counts[q_to] -= 1
			counts[q_from] += 1
		return child
	var half: float = tuning.num("Split Steer") * 0.5
	var clamp_rad: float = tuning.num("Steer Clamp")
	var steer: float = float(s["steer"])
	for pair: Array in [[s, -1.0], [child, 1.0]]:
		var d: Dictionary = pair[0]
		d["r"] = r
		d["r_prev"] = r
		d["r_goal"] = float(d["r_goal"]) * SPLIT_SHRINK
		d["steer"] = clampf(steer + half * float(pair[1]), -clamp_rad, clamp_rad)
		d["mass"] = mass_of(d)
	s["x"] = float(s["x"]) - off.x
	s["y"] = float(s["y"]) - off.y
	return child


#Copy of s at p with a fresh id and pattern seed and parent the id of s, not yet parted, counted in its quadrant; {}
#when that quadrant holds Quadrant Cap.
func _split_child(s: Dictionary, p: Vector2, counts: PackedInt32Array) -> Dictionary:
	var q: int = quadrant_of(p)
	if counts[q] >= int(tuning.num("Quadrant Cap")):
		return {}
	counts[q] += 1
	var child: Dictionary = s.duplicate()
	child["id"] = _next_id
	_next_id += 1
	child["parent"] = int(s["id"])
	child["parted"] = false
	child["x"] = p.x
	child["y"] = p.y
	child["i_prev"] = child["i"]
	child["phase_age"] = 0
	child["crowd"] = false
	var shape: Vector3 = s["shape"]
	child["shape"] = Vector3(shape.x, shape.y, float(_rng.randi() & 0xFFFF))
	child["life"] = int(s["age"]) + maxi(floori((int(s["life"]) - int(s["age"])) / 2.0), 1)
	tally["split"] = int(tally.get("split", 0)) + 1
	return child


#True when the ground Ridge Ahead Px ahead of s along its track is at the orographic floor (MapClimate.ORO_MIN) or
#stands Split Level or more above the ground under it.
func _ridge_ahead(s: Dictionary) -> bool:
	var v: Vector2 = Vector2(s["vx"], s["vy"])
	if v.length_squared() < 0.0001:
		return false
	var at: Vector2 = Vector2(s["x"], s["y"])
	var ahead: int = climate.cell_at(at + v.normalized() * tuning.num("Ridge Ahead Px"))
	if climate.oro(ahead) <= MapClimate.ORO_MIN:
		return true
	return climate.level[ahead] - climate.level[climate.cell_at(at)] >= tuning.num("Split Level")


#Storm count per quadrant (quadrant_of).
func quadrant_counts() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
	for s: Dictionary in systems:
		out[quadrant_of(Vector2(s["x"], s["y"]))] += 1
	return out


#In a quadrant holding more than Quadrant Cap storms, the smallest mass ones over the cap are crowded: they take Fade,
#roll with no feed and End times Overflow End (phase_inputs) until the quadrant is back at the cap.
func _overflow() -> void:
	var qcap: int = int(tuning.num("Quadrant Cap"))
	var by_q: Array = [[], [], [], []]
	for s: Dictionary in systems:
		by_q[quadrant_of(Vector2(s["x"], s["y"]))].append(s)
	for list: Array in by_q:
		var over: int = list.size() - qcap
		if over > 0:
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["mass"]) < float(b["mass"]))
		for k: int in list.size():
			var s: Dictionary = list[k]
			var crowd: bool = k < over
			if crowd and not s.get("crowd", false):
				tally["overflow"] = int(tally.get("overflow", 0)) + 1
			s["crowd"] = crowd
			if crowd and int(s["phase"]) != PHASE_END:
				set_phase(s, PHASE_FADE)


#Opening storms of a new campaign: Seed Min to Seed Max at random cells, each core drawn as at an edge entry
#(_entry_kind), in Middle or Heighten at that phase's intensity, at least Seed Gap times the larger core Radius Max
#apart and at most Seed Per Quadrant per quadrant, within SEED_TRIES cell draws. Returns the count placed.
func seed_storms() -> int:
	_rng.seed = hash([world_seed, step, SEED_SALT])
	var t: MapStormTuning = tuning
	var want: int = _rng.randi_range(int(t.num("Seed Min")), int(maxf(t.num("Seed Min"), t.num("Seed Max"))))
	var per_q: int = int(t.num("Seed Per Quadrant"))
	var counts: PackedInt32Array = quadrant_counts()
	var placed: Array[Dictionary] = []
	for attempt: int in SEED_TRIES:
		if placed.size() >= want or systems.size() >= int(t.num("Storm Cap")):
			break
		var c: int = _rng.randi_range(0, climate.w * climate.h - 1)
		var kind: StringName = _entry_kind(c, _rng.randf())
		if kind == &"":
			continue
		var rec: Dictionary = systems_table.record(kind)
		var at: Vector2 = climate.centre_of(c)
		var q: int = quadrant_of(at)
		if counts[q] >= per_q or _seed_close(placed, at, float(rec["radius"].y)):
			continue
		var phase: int = PHASE_MIDDLE if _rng.randf() < 0.5 else PHASE_HEIGHTEN
		var radius: float = _rng.randf_range(rec["radius"].x, rec["radius"].y)
		var sys: Dictionary = add_system(kind, at, radius, phases.target(phase), _rng.randi_range(rec["life"].x,
			rec["life"].y))
		sys["phase"] = phase
		if _rng.randf() >= t.num("Spawn Straight"):
			sys["steer"] = _rng.randf_range(-t.num("Spawn Steer"), t.num("Spawn Steer"))
		sys["shape"] = Vector3(_rng.randf_range(t.num("Aspect Min"), maxf(t.num("Aspect Min"), t.num("Aspect Max"))),
			_rng.randf() * PI, float(_rng.randi() & 0xFFFF))
		sys["charge"] = charge_target(sys, c)
		sys["spin"] = spin_of(sys)
		sys["mass"] = mass_of(sys)
		counts[q] += 1
		placed.append(sys)
	tally["seed"] = int(tally.get("seed", 0)) + placed.size()
	return placed.size()


#True when a storm in placed lies closer to p than Seed Gap times the larger of its core Radius Max and top.
func _seed_close(placed: Array[Dictionary], p: Vector2, top: float) -> bool:
	for s: Dictionary in placed:
		var gap: float = tuning.num("Seed Gap") * maxf(top, float(core_record(s)["radius"].y))
		if p.distance_squared_to(Vector2(s["x"], s["y"])) < gap * gap:
			return true
	return false


#Chance per hour of a storm entering with n living storms whose mean distance from their entry edges is e_mean px, at
#season_cos (1 at the summer peak, -1 in deep winter); 0 at Storm Cap.
func spawn_chance(n: int, e_mean: float, season_cos: float) -> float:
	var t: MapStormTuning = tuning
	var cap: float = t.num("Storm Cap")
	if n >= cap:
		return 0.0
	var f: float = maxf(t.num("Season Base") - t.num("Season Swing") * season_cos, 0.01)
	var c: float = pow(cap / (cap - n), t.num("C Power"))
	var d: float = t.num("D Min")
	if n > 0:
		d = clampf(t.num("E Ref") / maxf(e_mean, 1.0), t.num("D Min"), t.num("D Max"))
	return 1.0 - exp(-1.0 / (t.num("G Base") / f * c * d))


#Mean over systems of the centre's distance from the edge it entered by (x for W, y for N, height less y for S);
#a placed system counts from the west edge.
func entry_distance_mean() -> float:
	if systems.is_empty():
		return 0.0
	var tall: float = climate.h * MapClimate.CELL_PX
	var total: float = 0.0
	for s: Dictionary in systems:
		match String(s.get("entry", "")):
			"N":
				total += maxf(float(s["y"]), 0.0)
			"S":
				total += maxf(tall - float(s["y"]), 0.0)
			_:
				total += maxf(float(s["x"]), 0.0)
	return total / systems.size()


#Quadrant 0..3 of img px p clamped into the image: +1 east half, +2 south half.
func quadrant_of(p: Vector2) -> int:
	var wide: float = climate.w * MapClimate.CELL_PX
	var tall: float = climate.h * MapClimate.CELL_PX
	return int(clampf(p.x, 0.0, wide) >= wide * 0.5) + 2 * int(clampf(p.y, 0.0, tall) >= tall * 0.5)


func quadrant_count(q: int) -> int:
	var n: int = 0
	for s: Dictionary in systems:
		n += int(quadrant_of(Vector2(s["x"], s["y"])) == q)
	return n


#One hazard roll per hour; on a hit a storm enters from an edge drawn by the edge weights and its drawn steer (the north
#or south edge only while steer and the steering heading both point inward), at an edge cell drawn by Storm Rate,
#with a core drawn from the cell's Storm Kinds by spawn score. A full quadrant, an overlapping storm or no suitable
#kind moves on to another cell, up to Entry Tries cells.
func _spawn() -> void:
	var roll: float = _rng.randf()
	if roll >= spawn_chance(systems.size(), entry_distance_mean(), climate.season_cos):
		return
	var t: MapStormTuning = tuning
	var steer: float = 0.0
	if _rng.randf() >= t.num("Spawn Straight"):
		steer = _rng.randf_range(-t.num("Spawn Steer"), t.num("Spawn Steer"))
	var heading: float = steer_wave() + steer
	var edge_w: PackedFloat32Array = [t.num("Edge West"), t.num("Edge North") if steer > 0.0 and heading > 0.0 else 0.0,
		t.num("Edge South") if steer < 0.0 and heading < 0.0 else 0.0]
	var edge: String = EDGES[_weighted(edge_w, _rng.randf() * (edge_w[0] + edge_w[1] + edge_w[2]))]
	var cells: PackedInt32Array = _edge_cells(edge)
	var rates: PackedFloat32Array = PackedFloat32Array()
	rates.resize(cells.size())
	var total: float = 0.0
	for k: int in cells.size():
		rates[k] = maxf(float(climate.row(cells[k])["storm_rate"]), 0.0)
		total += rates[k]
	if total <= 0.0:
		return
	var qcap: int = int(t.num("Quadrant Cap"))
	for attempt: int in int(t.num("Entry Tries")):
		var c: int = cells[_weighted(rates, _rng.randf() * total)]
		var roll_kind: float = _rng.randf()
		var along: float = _rng.randf_range(-0.5, 0.5) * MapClimate.CELL_PX
		var kind: StringName = _entry_kind(c, roll_kind)
		if kind == &"":
			continue
		var rec: Dictionary = systems_table.record(kind)
		var radius: float = _rng.randf_range(rec["radius"].x, rec["radius"].y)
		var at: Vector2 = _entry_point(edge, c, radius * 0.5, along)
		if quadrant_count(quadrant_of(at)) >= qcap or _crowded(at, radius * 0.5):
			continue
		_spawn_at(kind, c, at, radius, edge, steer)
		return


func _edge_cells(edge: String) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if edge == "W":
		for y: int in climate.h:
			out.append(y * climate.w)
	else:
		var y: int = 0 if edge == "N" else climate.h - 1
		for x: int in climate.w:
			out.append(y * climate.w + x)
	return out


#Core kind drawn at edge cell c from its Storm Kinds by spawn score times Spawn Weight, among kinds scoring
#SPAWN_MIN_SUIT or more; &"" when none does.
func _entry_kind(c: int, roll: float) -> StringName:
	var kinds: Array[StringName] = []
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for kind: StringName in climate.row(c)["storm_kinds"]:
		if not systems_table.has(kind):
			continue
		var s: float = spawn_score(kind, c)
		if s < SPAWN_MIN_SUIT:
			continue
		kinds.append(kind)
		weights.append(s * float(systems_table.record(kind)["spawn_weight"]))
		total += weights[weights.size() - 1]
	if total <= 0.0:
		return &""
	return kinds[_weighted(weights, roll * total)]


#Centre radius r outside the edge, beside edge cell c, shifted along the edge by along px.
func _entry_point(edge: String, c: int, r: float, along: float) -> Vector2:
	var mid: Vector2 = climate.centre_of(c)
	match edge:
		"N":
			return Vector2(mid.x + along, -r)
		"S":
			return Vector2(mid.x + along, climate.h * MapClimate.CELL_PX + r)
	return Vector2(-r, mid.y + along)


#True when a storm centre lies within r plus its radius of p.
func _crowded(p: Vector2, r: float) -> bool:
	for s: Dictionary in systems:
		var reach: float = r + float(s["r"])
		if p.distance_squared_to(Vector2(s["x"], s["y"])) < reach * reach:
			return true
	return false


func _spawn_at(kind: StringName, c: int, at: Vector2, radius: float, edge: String, steer: float) -> void:
	var r: Dictionary = systems_table.record(kind)
	var s: float = spawn_score(kind, c)
	var sys: Dictionary = add_system(kind, at, radius * 0.5, START_INTENSITY + 0.2 * minf(s, 1.0),
		_rng.randi_range(r["life"].x, r["life"].y))
	sys["r_goal"] = radius
	sys["home"] = float(climate.row(c)["precip_share"])
	sys["entry"] = edge
	sys["steer"] = steer
	sys["phase"] = PHASE_START if _rng.randf() < tuning.num("Start Share") else PHASE_MIDDLE
	sys["shape"] = Vector3(_rng.randf_range(tuning.num("Aspect Min"), maxf(tuning.num("Aspect Min"),
		tuning.num("Aspect Max"))), _rng.randf() * PI, float(_rng.randi() & 0xFFFF))
	sys["charge"] = charge_target(sys, c)
	sys["spin"] = spin_of(sys)
	sys["mass"] = mass_of(sys)
	spawned.append({"kind": kind, "x": at.x, "y": at.y, "step": step, "temp": climate.temperature(c),
		"moisture": climate.moisture(c), "water": climate.water[c], "entry": edge})
	if spawned.size() > SPAWNED_KEEP:
		spawned.pop_front()


#Marks the zones under a storm; a zone a storm has just left holds Overcast or Light Rain for Wake Min Hours to Wake
#Max Hours and is marked wet.
func _wake() -> void:
	var now: PackedByteArray = cover_mask()
	var calm: Array[int] = [int(_kind_index.get(&"overcast", -1)), int(_kind_index.get(&"light_rain", -1))]
	for z: int in now.size():
		if _covered[z] == 1 and now[z] == 0:
			var pick: int = calm[int(_rng.randf() < 0.5)]
			if pick < 0:
				continue
			zones[z] = pick
			wake[z] = _rng.randi_range(int(tuning.num("Wake Min Hours")), int(tuning.num("Wake Max Hours")))
			wet[z] = step
	_covered = now


#True when a storm covered zone z at the end of the last step.
func covered(z: int) -> bool:
	return z >= 0 and z < _covered.size() and _covered[z] != 0


#1 per zone whose centre cell a storm wins at the current step (profile times intensity at SYSTEM_WINS or more).
func cover_mask() -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(zones.size())
	var zone_px: float = ZONE_CELLS * MapClimate.CELL_PX
	for s: Dictionary in systems:
		var at: Vector2 = Vector2(s["x"], s["y"])
		var r: float = extent(s)
		var i: float = float(s["i"])
		if i < SYSTEM_WINS:
			continue
		var x0: int = clampi(floori((at.x - r) / zone_px), 0, zw - 1)
		var x1: int = clampi(floori((at.x + r) / zone_px), 0, zw - 1)
		var y0: int = clampi(floori((at.y - r) / zone_px), 0, zh - 1)
		var y1: int = clampi(floori((at.y + r) / zone_px), 0, zh - 1)
		for zy: int in range(y0, y1 + 1):
			for zx: int in range(x0, x1 + 1):
				var z: int = zy * zw + zx
				if out[z] == 0 and falloff(s, climate.centre_of(zone_cell(z))) * i >= SYSTEM_WINS:
					out[z] = 1
	return out


#Ambient kind weights at a zone for the current step.
func ambient_weights(z: int) -> PackedFloat32Array:
	var c: int = zone_cell(z)
	var row: Dictionary = climate.row(c)
	var ids: Array[StringName] = climate.table.kind_ids
	var wts: PackedFloat32Array = (row["weights"] as PackedFloat32Array).duplicate()
	var total: float = 0.0
	for k: int in wts.size():
		total += wts[k]
	if total > 0.0:
		wts[zones[z]] += total * AMBIENT_LAST
		wts[zones[_upwind_zone(z)]] += total * AMBIENT_UPWIND
	for k: int in wts.size():
		match ids[k]:
			&"smog":
				wts[k] *= CITY_SMOG if climate.cities[c] != 0 else 1.0
			&"clear":
				wts[k] *= DRY_NIGHT_CLEAR if climate.night and climate.moisture(c) < DRY_NIGHT_MOIST else 1.0
			&"windy":
				wts[k] *= wind_strength(c) / WINDY_REF
	_hand_to_atmo(wts, z)
	for k: int in wts.size():
		if wts[k] > 0.0 and ambient_suit(ids[k], c) <= AMBIENT_DROP_SUIT:
			var to: int = _stand_in(k, c)
			if to >= 0:
				wts[to] += wts[k]
			wts[k] = 0.0
	return wts


#Moves the Fog weight of a zone a fog family atmosphere covers, and the Smog weight of one a smog atmosphere covers, to
#Clear, so the patches show them and the rain and snow share holds.
func _hand_to_atmo(wts: PackedFloat32Array, z: int) -> void:
	var to: int = int(_kind_index.get(&"clear", -1))
	if to < 0:
		return
	for pair: Array in [[&"fog", atmo.fog_cover], [&"smog", atmo.smog_cover]]:
		var k: int = int(_kind_index.get(pair[0], -1))
		if k >= 0 and (pair[1] as PackedByteArray)[z] != 0:
			wts[to] += wts[k]
			wts[k] = 0.0


#Kind index that takes the weight of rain or snow kind k where k cannot form at cell c, so the place keeps its
#rain and snow share: snow then light rain where the cell is frozen, else light rain then snow; -1 for
#other kinds or when none fits.
func _stand_in(k: int, c: int) -> int:
	var ids: Array[StringName] = climate.table.kind_ids
	if climate.table.precip[k] == 0:
		return -1
	var order: Array[StringName] = [&"light_rain", &"snow"]
	if _frozen(c):
		order.reverse()
	for kind: StringName in order:
		if _kind_index.has(kind) and climate.table.storm[_kind_index[kind]] == 0 and ambient_suit(kind, c) > AMBIENT_DROP_SUIT:
			return int(_kind_index[kind])
	return -1


#True where cell c sits at or under the middle of the kind mix freezing band, where its frozen share is half.
func _frozen(c: int) -> bool:
	return climate.temperature(c) <= (MapStormKindMix.FROZEN_C.x + MapStormKindMix.FROZEN_C.y) * 0.5


#Rain or snow kind falling at cell c for kind: snow where a rain kind is frozen, light rain where a snow kind thaws,
#else kind.
func _phase_of(kind: StringName, c: int) -> StringName:
	var k: int = int(_kind_index.get(kind, -1))
	if k < 0 or climate.table.precip[k] == 0:
		return kind
	var frozen: bool = _frozen(c)
	if frozen and climate.table.snowing[k] == 0:
		return &"snow"
	if not frozen and climate.table.snowing[k] != 0:
		return &"light_rain"
	return kind


#Suitability gate of a system kind as ambient weather; 0 for a snow kind at a cell over the snow limit, 1 for other
#kinds. The row weights carry dryness, so moisture
#is held inside the kind's window.
func ambient_suit(kind: StringName, c: int) -> float:
	if _kind_index.has(kind) and _too_warm_for_snow(int(_kind_index[kind]), c):
		return 0.0
	if not systems_table.has(kind):
		return 1.0
	var m: Vector2 = systems_table.record(kind)["moisture"]
	return systems_table.suitability(kind, climate.temperature(c), clampf(climate.moisture(c), m.x, m.y),
		wind_strength(c), climate.water[c], climate.oro(c), climate.hour)


func _upwind_zone(z: int) -> int:
	var c: int = zone_cell(z)
	var wv: Vector2 = climate.wind(c)
	if wv.length_squared() < 0.0001:
		return z
	return zone_of(climate.cell_at(climate.centre_of(c) - wv.normalized() * ZONE_CELLS * MapClimate.CELL_PX))


func _ambient() -> void:
	var next: PackedInt32Array = zones.duplicate()
	for z: int in zones.size():
		var c: int = zone_cell(z)
		var kind: StringName = ambient_kind(z)
		var roll: float = _rng.randf()
		var held: bool = ambient_suit(kind, c) <= AMBIENT_DROP_SUIT
		if wake[z] > 0 and not held:
			wake[z] -= 1
		elif held or roll < float(climate.row(c)["ambient_chance"]):
			next[z] = _draw_ambient(z)
			kind = climate.table.kind_ids[next[z]]
		var to: StringName = _phase_of(kind, c)
		if to != kind and _kind_index.has(to) and climate.table.storm[_kind_index[to]] == 0 \
				and ambient_suit(to, c) > AMBIENT_DROP_SUIT:
			next[z] = _kind_index[to]
	zones = next


func _draw_ambient(z: int) -> int:
	var wts: PackedFloat32Array = ambient_weights(z)
	var total: float = 0.0
	for v: float in wts:
		total += v
	return _weighted(wts, _rng.randf() * total) if total > 0.0 else 0


static func _weighted(weights: PackedFloat32Array, at: float) -> int:
	var acc: float = 0.0
	for k: int in weights.size():
		acc += weights[k]
		if at < acc:
			return k
	return weights.size() - 1


func to_dict() -> Dictionary:
	var list: Array = []
	for s: Dictionary in systems:
		var d: Dictionary = s.duplicate()
		d["kind"] = String(s["kind"])
		d["core"] = String(s["core"])
		var shape: Vector3 = s["shape"]
		d["shape"] = [shape.x, shape.y, shape.z]
		list.append(d)
	return {"seed": world_seed, "step": step, "next_id": _next_id, "systems": list, "zones": Array(zones),
		"wake": Array(wake), "wet": Array(wet), "atmo": atmo.to_dict()}


func from_dict(d: Dictionary) -> void:
	world_seed = int(d.get("seed", world_seed))
	step = int(d.get("step", step))
	_next_id = int(d.get("next_id", 1))
	systems.clear()
	for raw: Variant in d.get("systems", []):
		var s: Dictionary = (raw as Dictionary).duplicate()
		s["kind"] = StringName(String(s["kind"]))
		s["id"] = int(s["id"])
		s["age"] = int(s["age"])
		s["life"] = int(s["life"])
		if s.has("core"):
			s["core"] = StringName(String(s["core"]))
		if s.has("phase"):
			s["phase"] = int(s["phase"])
			s["phase_age"] = int(s.get("phase_age", 0))
		var shape: Variant = s.get("shape", null)
		if shape is Array and (shape as Array).size() == 3:
			s["shape"] = Vector3(float(shape[0]), float(shape[1]), float(shape[2]))
		elif not (shape is Vector3):
			s.erase("shape")
		if not systems_table.has(s["kind"]):
			continue
		_fill_defaults(s)
		systems.append(s)
	var z: Array = d.get("zones", [])
	if z.size() == zones.size():
		for k: int in z.size():
			zones[k] = int(z[k])
	wake = _ints_or(d.get("wake", []), zones.size(), 0)
	wet = _ints_or(d.get("wet", []), zones.size(), -1)
	climate.set_time(step * STEP_MINUTES)
	_covered = cover_mask()
	atmo.from_dict(d.get("atmo", {}))
	if _wind != null:
		_wind.invalidate()


#raw as n ints when it holds n entries, else n copies of blank.
static func _ints_or(raw: Variant, n: int, blank: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(n)
	out.fill(blank)
	var a: Array = raw if raw is Array else []
	if a.size() == n:
		for k: int in n:
			out[k] = int(a[k])
	return out
