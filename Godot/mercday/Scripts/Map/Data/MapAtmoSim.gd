class_name MapAtmoSim extends RefCounted
#Local atmospheres over a MapWeatherSim: patches of a MapAtmosphereRules kind born hourly where a rule's Where, Season,
#Hours and Needs hold, at most one live patch per rule per zone and MAX_PATCHES in all. A patch grows to its Peak over
#Grow H, holds Hold Min to Hold Max hours and fades over Fade H; a Clears token met while it grows or holds starts the
#fade, as does moving into a kept out place (the Cyfrolaef mask and the fixed mist ellipses, grown by the patch radius).
#Motion carries the centre: Downwind with the surface wind, Onshore along the coast distance gradient (any sea
#direction; backing off at half speed while fading), Downslope against the level gradient, Still and Slope in place.
#A patch reads as i times (1 - d^2)^2 at distance d in radii of its ragged ellipse. Zones a fog family rule or a smog
#rule covers hand their ambient Fog or Smog weight to the rules (MapWeatherSim.ambient_weights). Randomness is seeded by
#world seed and step; to_dict and from_dict carry the state. A land only rule (land_only) is born only on land with at
#least LAND_MIN of its disc over land, and fades once its centre drifts over water.

const MAX_PATCHES: int = 48
const GROW: int = 0
const HOLD: int = 1
const FADE: int = 2
const SALT: int = 97
const PACK: int = 6
const EDGE_RAG: float = 0.2
const EDGE_LOBES: float = 5.0
const WOBBLE_RAD: float = 0.15
const WOBBLE_RATE: float = 0.3
const ASPECT_RANGE: Vector2 = Vector2(1.0, 1.6)
const COAST_ASPECT: float = 2.2
#Surface wind on land eases from NIGHT_STILL of the climate wind at night to the full wind over the DAY_WIND hours.
const NIGHT_STILL: float = 0.25
const DAY_WIND: Vector4 = Vector4(8.0, 13.0, 17.0, 21.0)
const CALM: float = 0.2
const CLEAR_WIND: float = 0.45
const COLD_C: float = 2.0
const HOT_C: float = 24.0
const DRY_M: float = 0.45
const WET_M: float = 0.6
const WINDWARD: float = 1.3
const RAIN_HOURS: Vector2i = Vector2i(1, 6)
const SUN_HOURS: Vector2i = Vector2i(9, 17)
const SHORE_CELLS: int = 3
const COAST_CELLS: int = 2
const MARGIN_CELLS: int = 3
const VOLCANO_CELLS: int = 2
const VALLEY_DROP: float = 0.5
const HIGH_LEVEL: float = 6.0
const RAINFOREST_MIN: float = 0.5
const SLOPE_MIN: float = 0.05
const FADE_BACK: float = 0.5
const FOG_FAMILY: Array[StringName] = [&"fog", &"mist", &"ice_fog", &"sea_smoke"]
const SMOG: StringName = &"smog"
const CLEAR_SKY: Array[StringName] = [&"clear", &"partly_cloudy"]
const WATER_PLACES: PackedStringArray = ["lake", "river"]
#Where tokens that let a rule reach over water; a rule naming none of them (and no coastal need) is land only.
const WET_TOKENS: PackedStringArray = ["any", "sea", "shore", "coast", "lake", "river", "water", "volcano"]
#Least land share over a land only patch disc at birth, and the disc samples: the centre plus LAND_RING at LAND_RING_R radii.
const LAND_MIN: float = 0.75
const LAND_RING: int = 12
const LAND_RING_R: float = 0.7
const PHASE_NAMES: PackedStringArray = ["GROW", "HOLD", "FADE"]

var sim: MapWeatherSim
var table: MapAtmosphereRules
#Each: {id, rule (index into table.rules), z (birth zone), x, y (img px), r (px), i (0..1), i_prev, phase (GROW, HOLD,
#FADE), age, phase_age, hold_h, vx, vy (px per hour), dx, dy (last onshore heading), travel (px), shape Vector3 (aspect,
#turn rad, seed)}.
var patches: Array[Dictionary] = []
#1 per zone a fog family rule covers, and per zone a smog rule covers.
var fog_cover: PackedByteArray = PackedByteArray()
var smog_cover: PackedByteArray = PackedByteArray()
#Kept out places: the Cyfrolaef mask (or its box without a baked mask) when use_cyfrolaef, and {centre, radii} ellipses.
var use_cyfrolaef: bool = false
var mist_areas: Array[Dictionary] = []
var volcanoes: PackedVector2Array = PackedVector2Array()
var _eligible: Array[PackedInt32Array] = []
var _rainforest: PackedByteArray = PackedByteArray()
var _live: Dictionary = {}
var _next_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
#Packed reach data per patch for the quick reject in point and patches_in: x, y, vx, vy, extent and a live flag,
#rebuilt when _rev or the patch count changes.
var _rev: int = 0
var _pack_rev: int = -1
var _pack: PackedFloat32Array = PackedFloat32Array()


#Atmospheres over at_sim; on the baked map the volcano labels and the kept out places come from the baked data.
static func create(at_sim: MapWeatherSim, rules: MapAtmosphereRules = null) -> MapAtmoSim:
	var out: MapAtmoSim = MapAtmoSim.new()
	out.sim = at_sim
	out.table = rules if rules != null else MapAtmosphereRules.shared()
	if at_sim.climate.baked:
		out.use_cyfrolaef = true
		for a: Dictionary in MapMistAreaTable.shared().areas:
			out.mist_areas.append({"centre": a["centre"], "radii": a["radii"]})
		for v: Dictionary in MapAmbienceClassifier.volcano_labels():
			out.volcanoes.append(v["pos"])
	out.bake()
	return out


#Rebuilds the zones each rule covers and the Fog and Smog cover; call after changing the places or the rules.
func bake() -> void:
	var nz: int = sim.zones.size()
	fog_cover.resize(nz)
	fog_cover.fill(0)
	smog_cover.resize(nz)
	smog_cover.fill(0)
	_eligible.clear()
	_rainforest.resize(table.rules.size())
	var place_of: Dictionary = {}
	for k: int in MapAtmosphereRules.PLACES.size():
		place_of[MapAtmosphereRules.PLACES[k]] = k
	var margin: PackedInt32Array = _near(_dusty_seeds(), MARGIN_CELLS)
	var volcano: PackedInt32Array = _near(_volcano_seeds(), VOLCANO_CELLS)
	var firsts: Array = []
	for z: int in nz:
		firsts.append(_zone_places(z, place_of, margin, volcano))
	for ri: int in table.rules.size():
		var r: Dictionary = table.rules[ri]
		_rainforest[ri] = int((r["where"] as PackedStringArray).has("rainforest"))
		var pairs: PackedInt32Array = PackedInt32Array()
		var dry: bool = land_only(r)
		for z: int in nz:
			var c: int = _match(r, firsts[z], place_of)
			if c < 0 or (dry and sim.climate.is_sea(c)):
				continue
			pairs.append(z)
			pairs.append(c)
			if FOG_FAMILY.has(r["kind"]):
				fog_cover[z] = 1
			elif r["kind"] == SMOG:
				smog_cover[z] = 1
		_eligible.append(pairs)
	_live.clear()
	for p: Dictionary in patches:
		_live[_live_key(int(p["rule"]), int(p["z"]))] = int(p["id"])


#[place bit cells (first cell per PLACES token, -1 none), {category: cell}, {nation: cell}, shore cells (land cell per
#PLACES token nearest the sea, else the first cell)] over the zone's cells that are not kept out.
func _zone_places(z: int, place_of: Dictionary, margin: PackedInt32Array, volcano: PackedInt32Array) -> Array:
	var cl: MapClimate = sim.climate
	var bits: PackedInt32Array = PackedInt32Array()
	bits.resize(MapAtmosphereRules.PLACES.size())
	bits.fill(-1)
	var shore: PackedInt32Array = bits.duplicate()
	var cats: Dictionary = {}
	var nats: Dictionary = {}
	var zx: int = (z % sim.zw) * MapWeatherSim.ZONE_CELLS
	var zy: int = floori(z / float(sim.zw)) * MapWeatherSim.ZONE_CELLS
	var order: Array[int] = []
	var mid: int = sim.zone_cell(z)
	order.append(mid)
	for y: int in range(zy, mini(zy + MapWeatherSim.ZONE_CELLS, cl.h)):
		for x: int in range(zx, mini(zx + MapWeatherSim.ZONE_CELLS, cl.w)):
			if y * cl.w + x != mid:
				order.append(y * cl.w + x)
	for c: int in order:
		if blocked(cl.centre_of(c), 0.0):
			continue
		var cat: String = cl.categories[c].to_lower()
		if not cats.has(cat):
			cats[cat] = c
		if not nats.has(cl.nations[c]):
			nats[cl.nations[c]] = c
		for token: String in MapAtmosphereRules.PLACES:
			var k: int = place_of[token]
			var nearer: bool = not cl.is_sea(c) and (shore[k] < 0 or cl.coast[c] < cl.coast[shore[k]])
			if (bits[k] < 0 or nearer) and _is_place(token, c, cat, margin, volcano):
				if bits[k] < 0:
					bits[k] = c
				if nearer:
					shore[k] = c
	for k: int in shore.size():
		if shore[k] < 0:
			shore[k] = bits[k]
	return [bits, cats, nats, shore]


func _is_place(token: String, c: int, cat: String, margin: PackedInt32Array, volcano: PackedInt32Array) -> bool:
	var cl: MapClimate = sim.climate
	var sea: bool = cl.is_sea(c)
	match token:
		"any":
			return true
		"land":
			return not sea
		"sea":
			return sea and not WATER_PLACES.has(cat)
		"shore":
			return sea and not WATER_PLACES.has(cat) and cl.coast[c] <= SHORE_CELLS
		"coast":
			return not sea and cl.coast[c] <= COAST_CELLS
		"lake", "river":
			return cat == token
		"water":
			return sea or WATER_PLACES.has(cat)
		"valley":
			return not sea and cl.level[c] < _neighbour_level(c) - VALLEY_DROP
		"high":
			return not sea and cl.level[c] >= HIGH_LEVEL
		"town":
			return not sea and cl.cities[c] != 0
		"rainforest":
			return not sea and MapStormKindMix.RAINFOREST.has(cat)
		"desert_margin":
			return not sea and margin[c] >= 0
		"volcano":
			return volcano[c] >= 0
	return false


#First cell of a zone's places that rule r's Where names, -1 for none; a rule that needs coastal takes the place's land
#cell nearest the sea.
static func _match(r: Dictionary, first: Array, place_of: Dictionary) -> int:
	var bits: PackedInt32Array = first[3] if _needs_coastal(r) else first[0]
	var cats: Dictionary = first[1]
	var nats: Dictionary = first[2]
	for token: String in r["where"]:
		if place_of.has(token):
			if bits[place_of[token]] >= 0:
				return bits[place_of[token]]
		elif cats.has(token):
			return cats[token]
	for n: int in r["nations"]:
		if nats.has(n):
			return nats[n]
	return -1


#True when rule r keeps to land: its Where names no WET_TOKENS place and it has no coastal need.
static func land_only(r: Dictionary) -> bool:
	if _needs_coastal(r):
		return false
	for token: String in r["where"]:
		if WET_TOKENS.has(token):
			return false
	return true


#Share 0..1 of land under a disc of radius px at img px at: the centre and LAND_RING points at LAND_RING_R radii.
func land_share(at: Vector2, radius: float) -> float:
	var cl: MapClimate = sim.climate
	var land: int = 0
	for k: int in LAND_RING + 1:
		var q: Vector2 = at if k == 0 else at + Vector2.from_angle(TAU * k / LAND_RING) * radius * LAND_RING_R
		var c: int = cl.cell_at(q)
		if c >= 0 and c < cl.count() and not cl.is_sea(c):
			land += 1
	return land / float(LAND_RING + 1)


#True when a patch of rule r fits at img px at with radius px: always for a rule that may reach water, else when the
#centre is land and the disc holds LAND_MIN land.
func fits_land(r: Dictionary, at: Vector2, radius: float) -> bool:
	if not land_only(r):
		return true
	var c: int = sim.climate.cell_at(at)
	if c < 0 or c >= sim.climate.count() or sim.climate.is_sea(c):
		return false
	return land_share(at, radius) >= LAND_MIN


static func _needs_coastal(r: Dictionary) -> bool:
	for need: Array in r["needs"]:
		if String(need[0]) == "coastal":
			return true
	return false


func _neighbour_level(c: int) -> float:
	var cl: MapClimate = sim.climate
	var x: int = c % cl.w
	var y: int = cl.row_of(c)
	var sum: float = 0.0
	var n: int = 0
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if (dx != 0 or dy != 0) and x + dx >= 0 and y + dy >= 0 and x + dx < cl.w and y + dy < cl.h:
				sum += cl.level[(y + dy) * cl.w + x + dx]
				n += 1
	return sum / n if n > 0 else cl.level[c]


func _dusty_seeds() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for c: int in sim.climate.count():
		if MapStormKindMix.DUSTY.has(sim.climate.categories[c].to_lower()):
			out.append(c)
	return out


func _volcano_seeds() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for v: Vector2 in volcanoes:
		out.append(sim.climate.cell_at(v))
	return out


#Grid distance in cells from the nearest seed, up to cells; -1 past it.
func _near(seeds: PackedInt32Array, cells: int) -> PackedInt32Array:
	var cl: MapClimate = sim.climate
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(cl.count())
	out.fill(-1)
	var queue: PackedInt32Array = PackedInt32Array()
	for c: int in seeds:
		if out[c] < 0:
			out[c] = 0
			queue.append(c)
	var head: int = 0
	while head < queue.size():
		var c: int = queue[head]
		head += 1
		if out[c] >= cells:
			continue
		var x: int = c % cl.w
		var y: int = cl.row_of(c)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if x + d.x < 0 or y + d.y < 0 or x + d.x >= cl.w or y + d.y >= cl.h:
				continue
			var o: int = (y + d.y) * cl.w + x + d.x
			if out[o] < 0:
				out[o] = out[c] + 1
				queue.append(o)
	return out


#Count that moves on every patch change: a step, a spawn, a reset or a load.
func revision() -> int:
	return _rev


func reset() -> void:
	_rev += 1
	patches.clear()
	_live.clear()
	_next_id = 1


#Zone indices with their birth cell, as pairs, that rule index ri covers.
func eligible(ri: int) -> PackedInt32Array:
	return _eligible[ri] if ri >= 0 and ri < _eligible.size() else PackedInt32Array()


func step_once() -> void:
	_rng.seed = hash([sim.world_seed, sim.step, SALT])
	_rev += 1
	_evolve()
	_birth()


func _evolve() -> void:
	var cl: MapClimate = sim.climate
	var keep: Array[Dictionary] = []
	var map: Rect2 = Rect2(0.0, 0.0, cl.w * MapClimate.CELL_PX, cl.h * MapClimate.CELL_PX)
	for p: Dictionary in patches:
		var r: Dictionary = table.rules[int(p["rule"])]
		p["i_prev"] = p["i"]
		p["x"] = float(p["x"]) + float(p["vx"])
		p["y"] = float(p["y"]) + float(p["vy"])
		p["travel"] = float(p["travel"]) + Vector2(p["vx"], p["vy"]).length()
		p["age"] = int(p["age"]) + 1
		p["phase_age"] = int(p["phase_age"]) + 1
		var at: Vector2 = Vector2(p["x"], p["y"])
		var c: int = cl.cell_at(at)
		var phase: int = int(p["phase"])
		var off_land: bool = c >= 0 and c < cl.count() and cl.is_sea(c) and land_only(r)
		if phase != FADE and (clears(r, c) or blocked(at, float(p["r"])) or off_land):
			_set_phase(p, FADE)
		var peak: float = float(r["peak"])
		match int(p["phase"]):
			GROW:
				p["i"] = minf(peak, float(p["i"]) + peak / float(r["grow_h"]))
				if float(p["i"]) >= peak:
					_set_phase(p, HOLD)
			HOLD:
				if int(p["phase_age"]) >= int(p["hold_h"]):
					_set_phase(p, FADE)
			FADE:
				p["i"] = maxf(0.0, float(p["i"]) - peak / float(r["fade_h"]))
		if (int(p["phase"]) == FADE and float(p["i"]) <= 0.0) or not map.grow(float(p["r"])).has_point(at):
			_live.erase(_live_key(int(p["rule"]), int(p["z"])))
			continue
		_set_motion(p, r, c)
		keep.append(p)
	patches = keep


static func _set_phase(p: Dictionary, phase: int) -> void:
	p["phase"] = phase
	p["phase_age"] = 0


func _birth() -> void:
	var cl: MapClimate = sim.climate
	for ri: int in table.rules.size():
		if patches.size() >= MAX_PATCHES:
			return
		var r: Dictionary = table.rules[ri]
		if not MapAtmosphereRules.in_window(r, cl.season, cl.hour):
			continue
		var pairs: PackedInt32Array = _eligible[ri]
		var n: int = pairs.size() / 2
		if n == 0:
			continue
		var births: int = _poisson(float(r["chance"]) * n)
		for j: int in births:
			if patches.size() >= MAX_PATCHES:
				return
			var e: int = _rng.randi_range(0, n - 1)
			var z: int = pairs[e * 2]
			var c: int = pairs[e * 2 + 1]
			if _live.has(_live_key(ri, z)):
				continue
			if _rainforest[ri] != 0 and not rainforest_at(c) and not _other_place(r, c):
				continue
			if not needs_met(r, c, z):
				continue
			var radius: float = _rng.randf_range((r["radius"] as Vector2).x, (r["radius"] as Vector2).y)
			var jitter: Vector2 = Vector2(_rng.randf() - 0.5, _rng.randf() - 0.5) * MapClimate.CELL_PX
			var at: Vector2 = cl.centre_of(c) + jitter
			if blocked(at, radius) or not fits_land(r, at, radius):
				continue
			_spawn(ri, z, at, radius)


#True when Where of rule r names a place other than rainforest that holds at cell c.
func _other_place(r: Dictionary, c: int) -> bool:
	var where: PackedStringArray = r["where"]
	return where.size() > 1 and where.has(sim.climate.categories[c].to_lower())


#True where cell c is rainforest by climate (MapStormKindMix.rainforest_share at the daily mean temperature).
func rainforest_at(c: int) -> bool:
	var cl: MapClimate = sim.climate
	return MapStormKindMix.rainforest_share(cl.categories[c], cl.mean_temperature(c), cl.moisture(c)) >= RAINFOREST_MIN


func _spawn(ri: int, z: int, at: Vector2, radius: float) -> Dictionary:
	var r: Dictionary = table.rules[ri]
	var seed: float = float(_rng.randi() & 0xFFFF)
	var p: Dictionary = {"id": _next_id, "rule": ri, "z": z, "x": at.x, "y": at.y, "r": radius, "i": 0.0, "i_prev": 0.0,
		"phase": GROW, "age": 0, "phase_age": 0, "hold_h": _rng.randi_range((r["hold"] as Vector2i).x,
		(r["hold"] as Vector2i).y), "vx": 0.0, "vy": 0.0, "dx": 0.0, "dy": 0.0, "travel": 0.0,
		"shape": Vector3(_rng.randf_range(ASPECT_RANGE.x, ASPECT_RANGE.y), _rng.randf() * TAU, seed)}
	_next_id += 1
	var c: int = sim.climate.cell_at(at)
	if r["motion"] == "onshore":
		var d: Vector2 = _onshore(c, Vector2.ZERO)
		p["dx"] = d.x
		p["dy"] = d.y
		p["shape"] = Vector3(COAST_ASPECT, d.angle() + PI * 0.5, seed)
	_set_motion(p, r, c)
	patches.append(p)
	_live[_live_key(ri, z)] = int(p["id"])
	return p


#Places a patch of rule ri at img px at with radius px, bypassing the birth rolls; for tests and scripted events. full
#starts it at its Peak in HOLD for at least hold_h hours.
func spawn_at(ri: int, at: Vector2, radius: float, full: bool = false, hold_h: int = 0) -> Dictionary:
	_rev += 1
	var p: Dictionary = _spawn(ri, sim.zone_of(sim.climate.cell_at(at)), at, radius)
	if full:
		p["i"] = float(table.rules[ri]["peak"])
		p["i_prev"] = p["i"]
		p["hold_h"] = maxi(hold_h, int(p["hold_h"]))
		_set_phase(p, HOLD)
	return p


func _live_key(ri: int, z: int) -> int:
	return ri * sim.zones.size() + z


func _set_motion(p: Dictionary, r: Dictionary, c: int) -> void:
	var cl: MapClimate = sim.climate
	var v: Vector2 = Vector2.ZERO
	var speed: float = float(r["speed"])
	var reach_px: float = float(r["reach"]) * MapClimate.CELL_PX
	var at: Vector2 = Vector2(p["x"], p["y"])
	match String(r["motion"]):
		"downwind":
			v = sim.wind_at(at) * speed / MapClimate.WIND_BASE
		"onshore":
			var d: Vector2 = _onshore(c, Vector2(p["dx"], p["dy"]))
			p["dx"] = d.x
			p["dy"] = d.y
			if int(p["phase"]) == FADE:
				v = -d * speed * FADE_BACK
			elif cl.is_sea(c) or cl.coast[c] < int(r["reach"]):
				v = d * speed
		"downslope":
			var g: Vector2 = cl.grad(c)
			if g.length() > SLOPE_MIN:
				v = -g.normalized() * speed
	var onshore_fade: bool = r["motion"] == "onshore" and int(p["phase"]) == FADE
	if reach_px > 0.0 and float(p["travel"]) >= reach_px and r["motion"] != "onshore" and not onshore_fade:
		v = Vector2.ZERO
	p["vx"] = v.x
	p["vy"] = v.y


#Unit heading from sea to land at cell c along the coast distance gradient; keep where the gradient is flat.
func _onshore(c: int, keep: Vector2) -> Vector2:
	var cl: MapClimate = sim.climate
	var x: int = c % cl.w
	var y: int = cl.row_of(c)
	var e: int = cl.coast[y * cl.w + mini(x + 1, cl.w - 1)]
	var wst: int = cl.coast[y * cl.w + maxi(x - 1, 0)]
	var s: int = cl.coast[mini(y + 1, cl.h - 1) * cl.w + x]
	var n: int = cl.coast[maxi(y - 1, 0) * cl.w + x]
	var g: Vector2 = Vector2(e - wst, s - n)
	if g.length_squared() < 0.0001 or cl.coast[c] >= MapClimate.COAST_FAR:
		return keep
	return (-g if cl.is_sea(c) else g).normalized()


#Surface wind strength at cell c: the storm wind at its centre, eased down to NIGHT_STILL on land at night.
func surface_wind(c: int) -> float:
	var cl: MapClimate = sim.climate
	var w: float = sim.wind_at(cl.centre_of(c)).length()
	if cl.is_sea(c):
		return w
	var h: float = cl.hour
	var day: float = smoothstep(DAY_WIND.x, DAY_WIND.y, h) * (1.0 - smoothstep(DAY_WIND.z, DAY_WIND.w, h))
	return w * lerpf(NIGHT_STILL, 1.0, day)


func sky_clear(z: int) -> bool:
	return CLEAR_SKY.has(sim.ambient_kind(z)) and not sim.covered(z)


#True when every Needs token of rule r holds at cell c of zone z.
func needs_met(r: Dictionary, c: int, z: int) -> bool:
	var cl: MapClimate = sim.climate
	for need: Array in r["needs"]:
		var a: float = float(need[1])
		var ok: bool = true
		match String(need[0]):
			"calm":
				ok = surface_wind(c) < CALM
			"clear":
				ok = sky_clear(z)
			"cold":
				ok = cl.temperature(c) <= COLD_C
			"hot":
				ok = cl.temperature(c) >= HOT_C
			"dry":
				ok = cl.moisture(c) < DRY_M
			"wet":
				ok = cl.moisture(c) >= WET_M
			"coastal":
				ok = not cl.is_sea(c) and cl.coast[c] <= COAST_CELLS
			"after_rain":
				var since: int = sim.step - sim.wet[z]
				ok = sim.wet[z] >= 0 and since >= RAIN_HOURS.x and since <= RAIN_HOURS.y
			"air_below_water":
				ok = _water(c) and cl.temperature(c) <= 0.0 and cl.season_cos < 0.0
			"water_below_air":
				ok = _water_below_air(c)
			"windward":
				ok = cl.oro(c) >= WINDWARD
			"above":
				ok = cl.temperature(c) >= a
			"below":
				ok = cl.temperature(c) <= a
			"moist":
				ok = cl.moisture(c) >= a
			"wind":
				var sw: float = surface_wind(c)
				ok = sw >= a and sw <= float(need[2])
		if not ok:
			return false
	return true


func _water(c: int) -> bool:
	return sim.climate.is_sea(c) or WATER_PLACES.has(sim.climate.categories[c].to_lower())


#True on a sea cell whose daily mean temperature is under that of the first land cell onshore of it.
func _water_below_air(c: int) -> bool:
	var cl: MapClimate = sim.climate
	if not cl.is_sea(c):
		return false
	var d: Vector2 = _onshore(c, Vector2.ZERO)
	if d == Vector2.ZERO:
		return false
	var at: Vector2 = cl.centre_of(c)
	for k: int in range(1, SHORE_CELLS + 3):
		var o: int = cl.cell_at(at + d * MapClimate.CELL_PX * k)
		if not cl.is_sea(o):
			return cl.mean_temperature(o) > cl.mean_temperature(c)
	return false


#True when a Clears token of rule r holds at cell c.
func clears(r: Dictionary, c: int) -> bool:
	var cl: MapClimate = sim.climate
	var z: int = sim.zone_of(c)
	var h: int = int(r["clear_hour"])
	if h >= 0 and MapAtmosphereRules.in_hours(Vector2i(h, (h + 12) % 24), cl.hour):
		return true
	for token: String in r["clears"]:
		match token:
			"wind":
				if surface_wind(c) > CLEAR_WIND:
					return true
			"sun":
				if MapAtmosphereRules.in_hours(SUN_HOURS, cl.hour) and sky_clear(z):
					return true
			"rain":
				if cl.table.precip[sim.zones[z]] != 0:
					return true
			"storm":
				if sim.covered(z):
					return true
	return false


#True when a patch of radius px at img px at reaches a kept out place.
func blocked(at: Vector2, radius: float) -> bool:
	for a: Dictionary in mist_areas:
		var radii: Vector2 = (a["radii"] as Vector2) + Vector2(radius, radius)
		if ((at - (a["centre"] as Vector2)) / radii.max(Vector2.ONE)).length() < 1.0:
			return true
	if not use_cyfrolaef or not MapCyfrolaefTable.bbox().grow(radius).has_point(at):
		return false
	if not MapCyfrolaefTable.has_mask():
		return true
	for q: Vector2 in [at, at + Vector2(radius, 0.0), at - Vector2(radius, 0.0), at + Vector2(0.0, radius),
			at - Vector2(0.0, radius)]:
		if MapCyfrolaefTable.mask_at(q).r > 0.0 or MapCyfrolaefTable.spill_at(q) > MapCyfrolaefTable.SPILL_MIN:
			return true
	return false


func _poisson(mean: float) -> int:
	if mean <= 0.0:
		return 0
	if mean > 20.0:
		return maxi(roundi(mean + sqrt(mean) * _rng.randfn()), 0)
	var limit: float = exp(-mean)
	var k: int = 0
	var p: float = _rng.randf()
	while p > limit:
		k += 1
		p *= _rng.randf()
	return k


func rule_of(p: Dictionary) -> Dictionary:
	return table.rules[int(p["rule"])]


func kind_of(p: Dictionary) -> StringName:
	return rule_of(p)["kind"]


func centre_at(p: Dictionary, at_minute: int = -1) -> Vector2:
	var t: float = _step_t(at_minute)
	return Vector2(float(p["x"]) + float(p["vx"]) * t, float(p["y"]) + float(p["vy"]) * t)


func i_at(p: Dictionary, at_minute: int = -1) -> float:
	if at_minute < 0:
		return float(p["i"])
	return lerpf(float(p.get("i_prev", p["i"])), float(p["i"]), _step_t(at_minute))


func turn_at(p: Dictionary, at_minute: int = -1) -> float:
	var shape: Vector3 = p["shape"]
	var age: float = float(p["age"]) + _step_t(at_minute)
	return shape.y + WOBBLE_RAD * sin(age * WOBBLE_RATE + shape.z)


func _step_t(at_minute: int) -> float:
	if at_minute < 0:
		return 0.0
	return clampf((at_minute - sim.minute()) / float(MapWeatherSim.STEP_MINUTES), 0.0, 1.0)


#Shape of patch p at minute for strength_of: {at, r, aspect, turn, edge, i, ext, kind, draw, id, look}; look is the
#rule's shared Mist look, read only.
func snapshot(p: Dictionary, at_minute: int = -1) -> Dictionary:
	var shape: Vector3 = p["shape"]
	var r: float = float(p["r"])
	var a: float = maxf(shape.x, 0.01)
	var rule: Dictionary = rule_of(p)
	return {"at": centre_at(p, at_minute), "r": r, "aspect": a, "turn": turn_at(p, at_minute),
		"edge": fposmod(shape.z * MapWeatherSim.EDGE_PHASE_STEP, TAU), "i": i_at(p, at_minute),
		"ext": ext_of(p), "kind": rule["kind"], "draw": rule["draw"], "id": p["id"], "look": rule.get("look", {})}


func _packed() -> PackedFloat32Array:
	if _pack_rev == _rev and _pack.size() == patches.size() * PACK:
		return _pack
	_pack_rev = _rev
	_pack.resize(patches.size() * PACK)
	for n: int in patches.size():
		var p: Dictionary = patches[n]
		var j: int = n * PACK
		_pack[j] = float(p["x"])
		_pack[j + 1] = float(p["y"])
		_pack[j + 2] = float(p["vx"])
		_pack[j + 3] = float(p["vy"])
		_pack[j + 4] = ext_of(p) + 1.0
		_pack[j + 5] = 1.0 if float(p["i"]) > 0.0 or float(p.get("i_prev", 0.0)) > 0.0 else 0.0
	return _pack


#Farthest img px from its centre that patch p reaches.
static func ext_of(p: Dictionary) -> float:
	var a: float = maxf((p["shape"] as Vector3).x, 0.01)
	return float(p["r"]) * sqrt(maxf(a, 1.0 / a)) / (1.0 - EDGE_RAG)


#Snapshots of the patches reaching rect at minute.
func patches_in(rect: Rect2, at_minute: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var st: float = _step_t(at_minute)
	var pk: PackedFloat32Array = _packed()
	for n: int in patches.size():
		var j: int = n * PACK
		var e: float = pk[j + 4]
		var at: Vector2 = Vector2(pk[j] + pk[j + 2] * st, pk[j + 1] + pk[j + 3] * st)
		if not rect.grow(e).has_point(at):
			continue
		var snap: Dictionary = snapshot(patches[n], at_minute)
		if float(snap["i"]) > 0.0 and rect.grow(float(snap["ext"])).has_point(snap["at"]):
			out.append(snap)
	return out


#Up to n Mist draw snapshots nearest img px from, nearest first.
func mist_near(from: Vector2, n: int, at_minute: int = -1) -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for p: Dictionary in patches:
		if rule_of(p)["draw"] == "mist" and float(p["i"]) > 0.0:
			var snap: Dictionary = snapshot(p, at_minute)
			snap["d"] = (snap["at"] as Vector2).distance_to(from) - float(snap["ext"])
			all.append(snap)
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	return all.slice(0, n)


#Strength of snapshot snap at img px q: i times the patch profile at its ragged elliptical distance.
static func strength_of(snap: Dictionary, q: Vector2) -> float:
	return float(snap["i"]) * profile(reach_of(snap, q))


static func reach_of(snap: Dictionary, q: Vector2) -> float:
	var v: Vector2 = (q - (snap["at"] as Vector2)).rotated(-float(snap["turn"]))
	var k: float = sqrt(float(snap["aspect"]))
	var d: float = Vector2(v.x / k, v.y * k).length() / maxf(float(snap["r"]), 1.0)
	if d > 0.0:
		d /= 1.0 + EDGE_RAG * sin(EDGE_LOBES * v.angle() + float(snap["edge"]))
	return d


#(1 - d^2)^2 inside one radius, 0 past it.
static func profile(d: float) -> float:
	var u: float = clampf(d, 0.0, 1.0)
	var k: float = 1.0 - u * u
	return k * k


#Strongest patch at img px p: {kind, s, id, draw}; s 0 and kind &"" where none reaches.
func point(p: Vector2, at_minute: int = -1) -> Dictionary:
	var best: Dictionary = {"kind": &"", "s": 0.0, "id": -1, "draw": ""}
	var st: float = _step_t(at_minute)
	var pk: PackedFloat32Array = _packed()
	for n: int in patches.size():
		var j: int = n * PACK
		if pk[j + 5] == 0.0:
			continue
		var dx: float = pk[j] + pk[j + 2] * st - p.x
		var dy: float = pk[j + 1] + pk[j + 3] * st - p.y
		if dx * dx + dy * dy > pk[j + 4] * pk[j + 4]:
			continue
		var snap: Dictionary = snapshot(patches[n], at_minute)
		var s: float = strength_of(snap, p)
		if s > float(best["s"]):
			best = {"kind": snap["kind"], "s": s, "id": snap["id"], "draw": snap["draw"]}
	return best


#point over snapshots already culled to the area holding p (patches_in).
static func point_of(snaps: Array[Dictionary], p: Vector2) -> Dictionary:
	var best: Dictionary = {"kind": &"", "s": 0.0, "id": -1, "draw": ""}
	for snap: Dictionary in snaps:
		var e: float = float(snap["ext"]) + 1.0
		if (snap["at"] as Vector2).distance_squared_to(p) > e * e:
			continue
		var s: float = strength_of(snap, p)
		if s > float(best["s"]):
			best = {"kind": snap["kind"], "s": s, "id": snap["id"], "draw": snap["draw"]}
	return best


#Phase name of patch p, for logs and tests.
static func phase_name(p: Dictionary) -> String:
	return PHASE_NAMES[clampi(int(p["phase"]), 0, PHASE_NAMES.size() - 1)]


func to_dict() -> Dictionary:
	var list: Array = []
	for p: Dictionary in patches:
		var d: Dictionary = p.duplicate()
		var shape: Vector3 = p["shape"]
		d["shape"] = [shape.x, shape.y, shape.z]
		d["rule"] = String(table.rules[int(p["rule"])]["name"])
		list.append(d)
	return {"next_id": _next_id, "patches": list}


#Restores the state of to_dict; patches of a rule missing from the table drop.
func from_dict(d: Dictionary) -> void:
	reset()
	_next_id = int(d.get("next_id", 1))
	for raw: Variant in d.get("patches", []):
		if not (raw is Dictionary):
			continue
		var p: Dictionary = (raw as Dictionary).duplicate()
		var ri: int = table.find(String(p.get("rule", "")))
		var shape: Variant = p.get("shape", null)
		if ri < 0 or not (shape is Array) or (shape as Array).size() != 3:
			continue
		p["rule"] = ri
		p["shape"] = Vector3(float(shape[0]), float(shape[1]), float(shape[2]))
		for key: String in ["id", "z", "phase", "age", "phase_age", "hold_h"]:
			p[key] = int(p.get(key, 0))
		for key: String in ["x", "y", "r", "i", "i_prev", "vx", "vy", "dx", "dy", "travel"]:
			p[key] = float(p.get(key, 0.0))
		patches.append(p)
		_live[_live_key(ri, int(p["z"]))] = int(p["id"])
