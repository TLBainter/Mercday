class_name MapStormShowcase extends Control
#Look around preset for the map weather. With SHOWCASE_ON and the --storm-showcase user arg a launch replaces the
#simulated weather with one storm of every MapWeatherSystems kind, a rain over snow storm on the freezing line and a
#patch of every MapAtmosphereRules rule inside the play area, each at a place where it shows as itself, spaced apart;
#a storm of a Sea kind sits on water and any other storm over land. A land row's patch sits on land of its Where whose
#climate suits its Needs in its seasons, a shore row's on water off a coast, a volcano row's at a volcano, any other
#water row's on water; a row with a coastal need sits on lifting nation land at the coast, a desert_margin row on dusty
#land. Placing caches disc shares and kind checks, so the passes after the first cost little. The weather then holds
#still: storms and patches keep their place, size and strength while the clock runs. A new campaign starts at
#LAUNCH_HOUR of its first day so every spot shows in daylight. An overlay rings and names each one; NEXT_KEY moves the
#camera to the next. Off, or without the --storm-showcase user arg, the weather seeds and moves as usual (3 to 5 opening
#storms on a new campaign) and the campaign starts at its usual minute. Rings and labels ride the nation lift.

const SHOWCASE_ON: bool = true
const FLAG: String = "--storm-showcase"
const NODE_NAME: StringName = &"StormShowcase"
const NEXT_KEY: Key = KEY_F5
const LAUNCH_HOUR: int = 12
const BLEND_NAME: String = "Rain over Snow"
const BLEND_KIND: StringName = &"heavy_rain"
#Frozen share window at the centre of the rain over snow storm, and the ring of test points in radii around it.
const BLEND_FROZEN: Vector2 = Vector2(0.3, 0.7)
const BLEND_RING: float = 0.6
const BLEND_POINTS: int = 8
#Storm radius as a share of its kind's Radius Max; patch radius as a share from Radius Min to Radius Max.
const STORM_R: float = 0.8
const PATCH_R: float = 0.0
#A row whose Radius Max is under this many px shows at Radius Max; no patch shows wider than PATCH_CAP px, so every
#row finds land room.
const SMALL_PX: float = 300.0
const PATCH_CAP: float = 260.0
#Where tokens of rows that show over water by design.
const WATER_TOKENS: PackedStringArray = ["sea", "shore", "lake", "water"]
#A shore row centres on water within MapAtmoSim.SHORE_CELLS of the coast with a SHORE_LAND share of land in its disc.
const SHORE_TOKEN: String = "shore"
const SHORE_LAND: Vector2 = Vector2(0.3, 0.65)
#A row with a coastal need centres on nation land that lifts, within MapAtmoSim.COAST_CELLS of the coast, with a
#COAST_LAND share of land in its disc, so the sea edge and the nation lift both show under it.
const COAST_NEED: String = "coastal"
const COAST_LAND: Vector2 = Vector2(0.75, 0.92)
#A DUST_KIND row whose Where names DUST_TOKEN centres where the mean dust share of its disc is at least DUST_PATCH.
const DUST_KIND: StringName = &"dust_haze"
const DUST_TOKEN: String = "desert_margin"
const DUST_PATCH: float = 0.2
#A volcano row centres on land within VOLCANO_SPOT cells of a volcano, at most VOLCANO_R px wide, so two rows share one.
const VOLCANO_TOKEN: String = "volcano"
const VOLCANO_SPOT: int = 6
const VOLCANO_R: float = 150.0
#Least land shares, tried in turn, of the disc of a storm whose kind's Where is not Sea; a Sea kind centres on water.
const STORM_LAND: PackedFloat32Array = [0.75, 0.5]
#Merge Group of the storm kinds that blow sand: they centre on a cell with at least DUST_CENTRE dust share and use the
#STORM_LAND shares as least mean dust shares of the disc.
const DUST_GROUP: StringName = &"dust"
const DUST_CENTRE: float = 0.8
#Shares of its showcase radius a storm tries in turn at each STORM_LAND share.
const STORM_SHRINK: PackedFloat32Array = [1.0, 0.75, 0.5, 0.35, 0.25]
#Least land share of a land row's disc for a first pick; cells round a birth cell tried as patch centres, near then far.
const LAND_FULL: float = 0.9
const SPOT_CELLS: int = 3
const SPOT_FAR: int = 12
#Degrees C short of a temperature need per misfit step, and misfit per unit of moisture short of a moisture need.
const TEMP_MISS: float = 10.0
const MOIST_MISS: float = 10.0
#Shares of its showcase radius a patch tries in turn until its disc finds LAND_FULL land.
const SHRINK: PackedFloat32Array = [1.0, 0.75, 0.55]
#Rings, in radii, and points per ring the land share of a patch disc samples.
const LAND_RINGS: PackedFloat32Array = [0.35, 0.7, 0.95]
const LAND_SPOKES: int = 16
#Storm strengths tried in turn, the Heighten target first, until the storm shows its own kind.
const STORM_I: PackedFloat32Array = [-1.0, 0.7, 0.5, 0.35]
#A storm centre stays this many radii inside the play area edge.
const EDGE_IN: float = 0.25
#Two entries stay this many times their summed reach apart; a storm reaches SKIRT radii, a patch its radius.
const GAP: float = 1.1
const HOLD_H: int = 1000000
const REDRAW_SEC: float = 0.1
const RING_POINTS: int = 48
const FONT_SIZE: int = 14
const LINE_PX: float = 18.0
const PANEL_AT: Vector2 = Vector2(12.0, 120.0)
const STORM_INK: Color = Color(1.0, 0.85, 0.35)
const PATCH_INK: Color = Color(0.55, 0.9, 1.0)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.85)

static var _on: int = -1
#Each: {name, kind (shown weather kind), at (img px), r, i, reach, storm (bool), id (system or patch id)}; a patch also
#carries draw and land (bool, a land row).
static var entries: Array[Dictionary] = []
#Names of the storms and atmosphere rows with no spot that shows them.
static var unplaced: PackedStringArray = PackedStringArray()
#Daily mean [temperatures, moistures] per cell, by campaign minute, for the minutes the rules are judged at.
static var _clim: Dictionary = {}
#season_minutes of each rule by name while place runs.
static var _judged: Dictionary = {}
#While place runs: img px of the entry that first blocked a storm in the current pass, by name, and for each storm a
#pass left unplaced, the spot it then scans cells away from, farthest first, in later passes.
static var _blocked: Dictionary = {}
static var _avoid: Dictionary = {}
#Names of the storms any pass left unplaced while place runs.
static var _retry: Dictionary = {}
#Names of the patches the current pass put on a fallback spot (no spot fit its ground) while place runs.
static var _fell: PackedStringArray = PackedStringArray()
#While place runs: disc land and dust shares by Vector3(img x, img y, radius) and the _kind_cells checks per cell.
static var _placing: bool = false
static var _land_memo: Dictionary = {}
static var _dust_memo: Dictionary = {}
static var _kind_memo: Dictionary = {}

var _view: MapView = null
var _cam: MapCamera = null
var _box: Control = null
var _t: float = 0.0
var _next: int = -1


static func on() -> bool:
	if _on < 0:
		_on = 1 if SHOWCASE_ON and OS.get_cmdline_user_args().has(FLAG) else 0
	return _on == 1


#Start minute of a new campaign whose clock reads now: LAUNCH_HOUR of that day with the showcase on, else now.
static func launch_minute(now: int) -> int:
	if not on():
		return now
	return now - TrynnCalendar.minute_of_day(now) + LAUNCH_HOUR * TrynnCalendar.MINUTES_PER_HOUR


static func centre() -> Vector2:
	return Vector2(MapConst.PLAY_RECT.get_center())


#Clears s and places the showcase storms and patches nearest img px near; returns the entries, also kept in entries.
#When a pass leaves any unplaced or any patch on its fallback spot, the next pass places those first, one pass per
#STORM_SHRINK share; a storm any pass left unplaced starts one share smaller per pass and scans away from the entry that
#first blocked it.
static func place(s: MapWeatherSim, near: Vector2) -> Array[Dictionary]:
	_placing = true
	_read_climates(s)
	var cells: PackedInt32Array = _cells_by_distance(s, near)
	var order: Array = _rules_by_scarcity(s) + _by_scarcity(s, cells)
	order.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	for pass_n: int in STORM_SHRINK.size():
		s.systems.clear()
		s.atmo.reset()
		entries.clear()
		unplaced.clear()
		_blocked.clear()
		_fell.clear()
		for k: Array in order:
			if k[1] is String:
				_place_storm(s, cells, BLEND_KIND, BLEND_NAME, true, pass_n if _retry.has(BLEND_NAME) else 0)
			elif k[1] is StringName:
				var label: String = String(k[1]).capitalize()
				_place_storm(s, cells, k[1], label, false, pass_n if _retry.has(label) else 0)
			else:
				_place_patch(s, near, int(k[1]))
		if unplaced.is_empty() and _fell.is_empty():
			break
		for n: String in unplaced:
			_retry[n] = true
			if _blocked.has(n) and not _avoid.has(n):
				_avoid[n] = _blocked[n]
		order = _reorder(s, order)
	_blocked.clear()
	_fell.clear()
	_avoid.clear()
	_retry.clear()
	s.step = floori(CampaignClock.now() / float(MapWeatherSim.STEP_MINUTES)) - 1
	_clim.clear()
	_judged.clear()
	_placing = false
	_land_memo.clear()
	_dust_memo.clear()
	_kind_memo.clear()
	return entries


#Place order for the next pass: the storms the last pass left unplaced first, then the rest in order, with each patch
#it left unplaced or on a fallback spot moved up to just after the storm nearest ahead of it.
static func _reorder(s: MapWeatherSim, order: Array) -> Array:
	var out: Array = []
	var later: Array = []
	for k: Array in order:
		var n: String = _label_of_key(s, k)
		if unplaced.has(n) and not k[1] is int:
			out.append(k)
		else:
			later.append(k)
	var at: int = out.size()
	for k: Array in later:
		var n: String = _label_of_key(s, k)
		if k[1] is int and (unplaced.has(n) or _fell.has(n)):
			out.insert(at, k)
			at += 1
			continue
		out.append(k)
		if not k[1] is int:
			at = out.size()
	return out


#Name that entries and unplaced use for order key k: [count, BLEND_NAME, a storm kind or a rule index].
static func _label_of_key(s: MapWeatherSim, k: Array) -> String:
	if k[1] is String:
		return BLEND_NAME
	if k[1] is StringName:
		return String(k[1]).capitalize()
	return String(s.atmo.table.rules[int(k[1])]["name"])


#Minutes rule r is judged at: the climate minute for a rule of any season, else the middle day of the next run of
#each of its seasons, at the same time of day.
static func season_minutes(r: Dictionary, now: int) -> PackedInt32Array:
	var seasons: PackedStringArray = r["seasons"]
	if seasons.is_empty():
		return PackedInt32Array([now])
	var runs: Dictionary = {}
	for d: int in TrynnCalendar.DAYS_PER_YEAR:
		var season: String = String(TrynnCalendar.date_of(now + d * TrynnCalendar.MINUTES_PER_DAY)["season"]).to_lower()
		if not seasons.has(season):
			continue
		var run: Vector2i = runs.get(season, Vector2i(d, d))
		if d <= run.y + 1:
			runs[season] = Vector2i(run.x, d)
	var out: PackedInt32Array = PackedInt32Array()
	for season: String in runs:
		var run: Vector2i = runs[season]
		out.append(now + floori((run.x + run.y) / 2.0) * TrynnCalendar.MINUTES_PER_DAY)
	return out if not out.is_empty() else PackedInt32Array([now])


#Fills _clim for every minute a rule of s is judged at, then sets the climate back to its own minute.
static func _read_climates(s: MapWeatherSim) -> void:
	var cl: MapClimate = s.climate
	var kept: int = cl.minute
	_clim.clear()
	_judged.clear()
	for r: Dictionary in s.atmo.table.rules:
		_judged[r["name"]] = season_minutes(r, kept)
		for m: int in _judged[r["name"]]:
			if _clim.has(m):
				continue
			cl.set_time(m)
			var t: PackedFloat32Array = PackedFloat32Array()
			var wet: PackedFloat32Array = PackedFloat32Array()
			t.resize(cl.count())
			wet.resize(cl.count())
			for c: int in cl.count():
				t[c] = cl.mean_temperature(c)
				wet[c] = cl.moisture(c)
			_clim[m] = [t, wet]
	cl.set_time(kept)


#[count, kind] for each storm kind of s, count the cells on its ground that show it, and [count, BLEND_NAME] for the
#land cells with a BLEND_FROZEN share, fewest first; with the rules of _rules_by_scarcity this sets the place order,
#so the rare ones keep their few places.
static func _by_scarcity(s: MapWeatherSim, cells: PackedInt32Array) -> Array:
	var mix: MapStormKindMix = s.climate.kind_mix()
	var blend: int = 0
	for c: int in cells:
		var frozen: float = mix.share(c, MapStormKindMix.SH_FROZEN)
		if not s.climate.is_sea(c) and frozen >= BLEND_FROZEN.x and frozen <= BLEND_FROZEN.y:
			blend += 1
	var keyed: Array = [[blend, BLEND_NAME]]
	for kind: StringName in s.systems_table.ids():
		var core: int = s.core_class({"kind": kind, "core": kind})
		var n: int = 0
		for c: int in cells:
			if not storm_ground(s, kind, c, 0.0, 0.0):
				continue
			var at: Vector2 = s.climate.centre_of(c)
			var charge: float = s.charge_target({"kind": kind, "core": kind}, c)
			for try_i: float in STORM_I:
				var i: float = s.phases.target(MapWeatherSim.PHASE_HEIGHTEN) if try_i < 0.0 else try_i
				if mix.kind_at(at, core, i, charge) == kind:
					n += 1
					break
		keyed.append([n, kind])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return keyed


#[count, rule index] for each atmosphere rule of s, fewest first; count the spots in the play area at its least whole
#misfit step whose disc at the last SHRINK share lies in the play area and suits patch_fit; a volcano row counts at
#most one per volcano.
static func _rules_by_scarcity(s: MapWeatherSim) -> Array:
	var keyed: Array = []
	for ri: int in s.atmo.table.rules.size():
		var rule: Dictionary = s.atmo.table.rules[ri]
		var r: float = radius_of(rule) * SHRINK[SHRINK.size() - 1]
		var inner: Rect2 = Rect2(MapConst.PLAY_RECT).grow(-r)
		var pairs: PackedInt32Array = s.atmo.eligible(ri)
		var steps: Dictionary = {}
		var seen: Dictionary = {}
		for k: int in range(1, pairs.size(), 2):
			for c: int in _spots(s, rule, pairs[k], SPOT_CELLS):
				if seen.has(c):
					continue
				seen[c] = true
				var at: Vector2 = s.climate.centre_of(c)
				if inner.has_point(at) and patch_fit(s, rule, c, at, r) >= 1.0:
					var step: float = floorf(misfit(s, rule, c))
					steps[step] = int(steps.get(step, 0)) + 1
		var least: Array = steps.keys()
		least.sort()
		var n: int = int(steps[least[0]]) if not least.is_empty() else 0
		keyed.append([mini(n, s.atmo.volcanoes.size()) if volcano_row(rule) else n, ri])
	keyed.sort()
	return keyed


#Keeps s still at minute: no step runs; the step only moves on when minute leaves the catch up window, and stays one
#step behind so every between step value reads its settled end.
static func hold(s: MapWeatherSim, minute: int) -> void:
	var gap: int = minute - s.minute()
	if gap < 0 or gap > (MapWeatherSim.CATCHUP_STEPS - 1) * MapWeatherSim.STEP_MINUTES:
		s.step = floori(minute / float(MapWeatherSim.STEP_MINUTES)) - 1


static func _cells_by_distance(s: MapWeatherSim, near: Vector2) -> PackedInt32Array:
	var cl: MapClimate = s.climate
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var keyed: Array = []
	for c: int in cl.w * cl.h:
		var at: Vector2 = cl.centre_of(c)
		if play.has_point(at):
			keyed.append([at.distance_squared_to(near), c])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: PackedInt32Array = PackedInt32Array()
	for k: Array in keyed:
		out.append(int(k[1]))
	return out


static func _clear_of(at: Vector2, reach: float) -> bool:
	for e: Dictionary in entries:
		var gap: float = (reach + float(e["reach"])) * GAP
		if at.distance_squared_to(e["at"]) < gap * gap:
			return false
	return true


#Img px of the entry nearest at.
static func _nearest_entry(at: Vector2) -> Vector2:
	var best: Vector2 = at
	var best_d: float = INF
	for e: Dictionary in entries:
		var d: float = at.distance_squared_to(e["at"])
		if d < best_d:
			best_d = d
			best = e["at"]
	return best


#First cell of cells, EDGE_IN radii inside the play area, on the ground storm_ground asks, where a storm of kind shows
#that kind at its centre, or with blend shows rain and snow round it, at the first STORM_I strength any cell takes;
#each STORM_LAND share is tried at each STORM_SHRINK radius from index first on. A storm with an _avoid spot scans
#cells farthest from that spot first. A storm with no such cell is listed in unplaced. Only _kind_cells are scanned.
static func _place_storm(s: MapWeatherSim, cells: PackedInt32Array, kind: StringName, label: String,
		blend: bool, first: int) -> void:
	var rec: Dictionary = s.systems_table.record(kind)
	var mix: MapStormKindMix = s.climate.kind_mix()
	var core: int = s.core_class({"kind": kind, "core": kind})
	var list: PackedInt32Array = cells
	if _avoid.has(label):
		list = _cells_by_distance(s, _avoid[label])
		list.reverse()
	var fits: Array[PackedInt32Array] = []
	for ti: int in STORM_I.size():
		fits.append(_kind_cells(s, list, kind, blend, ti, mix, core))
	for least: float in STORM_LAND:
		for k: float in STORM_SHRINK.slice(first):
			var r: float = float(rec["radius"].y) * STORM_R * k
			var inner: Rect2 = Rect2(MapConst.PLAY_RECT).grow(-r * EDGE_IN)
			for ti: int in STORM_I.size():
				for c: int in fits[ti]:
					if _try_storm(s, c, kind, label, blend, Vector3(r, _strength(s, ti), least), inner):
						return
	unplaced.append(label)


#Strength of STORM_I index ti: the Heighten target for a negative entry.
static func _strength(s: MapWeatherSim, ti: int) -> float:
	return s.phases.target(MapWeatherSim.PHASE_HEIGHTEN) if STORM_I[ti] < 0.0 else STORM_I[ti]


#Cells of list, in order, on the centre ground storm_ground asks where a storm of kind at STORM_I index ti shows that
#kind at its centre, or with blend where the land centre has a BLEND_FROZEN share; kept in _kind_memo while place runs.
static func _kind_cells(s: MapWeatherSim, list: PackedInt32Array, kind: StringName, blend: bool, ti: int,
		mix: MapStormKindMix, core: int) -> PackedInt32Array:
	var key: String = "%s:%s:%d" % [kind, blend, ti]
	var memo: PackedByteArray = _kind_memo.get(key, PackedByteArray())
	if memo.is_empty():
		memo.resize(s.climate.count())
	var i: float = _strength(s, ti)
	var out: PackedInt32Array = PackedInt32Array()
	for c: int in list:
		if memo[c] == 0:
			var ok: bool = storm_ground(s, kind, c, 0.0, 0.0)
			if ok and blend:
				var frozen: float = mix.share(c, MapStormKindMix.SH_FROZEN)
				ok = frozen >= BLEND_FROZEN.x and frozen <= BLEND_FROZEN.y
			elif ok:
				ok = mix.kind_at(s.climate.centre_of(c), core, i, s.charge_target({"kind": kind, "core": kind}, c)) == kind
			memo[c] = 1 if ok else 2
		if memo[c] == 1:
			out.append(c)
	if _placing:
		_kind_memo[key] = memo
	return out


#True when a storm of kind fits its ground at cell c: a Sea kind on water, a DUST_GROUP kind on dry dusty land (a
#DUST_CENTRE dust share at c and a least mean dust share in its disc of radius px r), any other kind on land with least
#land in that disc; r 0 checks the centre only.
static func storm_ground(s: MapWeatherSim, kind: StringName, c: int, r: float, least: float) -> bool:
	var sea: bool = s.climate.is_sea(c)
	if String(s.systems_table.record(kind)["where"]) == "sea":
		return sea
	if sea:
		return false
	var at: Vector2 = s.climate.centre_of(c)
	if s.systems_table.group_of(kind) == DUST_GROUP:
		return s.climate.kind_mix().share(c, MapStormKindMix.SH_DUST) >= DUST_CENTRE \
			and (r <= 0.0 or dust_of(s, at, r) >= least)
	return r <= 0.0 or land_of(s, at, r) >= least


#Places a storm of kind at cell c, one of its _kind_cells, when it fits; size is (radius px, strength, least land share).
static func _try_storm(s: MapWeatherSim, c: int, kind: StringName, label: String, blend: bool, size: Vector3,
		inner: Rect2) -> bool:
	var r: float = size.x
	var i: float = size.y
	var reach: float = r * MapWeatherSim.SKIRT
	var at: Vector2 = s.climate.centre_of(c)
	if not inner.has_point(at) or not storm_ground(s, kind, c, r, size.z):
		return false
	var charge: float = s.charge_target({"kind": kind, "core": kind}, c)
	if not _clear_of(at, reach):
		if not _blocked.has(label):
			_blocked[label] = _nearest_entry(at)
		return false
	var sys: Dictionary = s.add_system(kind, at, r, i, HOLD_H)
	sys["phase"] = MapWeatherSim.PHASE_HEIGHTEN
	sys["charge"] = charge
	sys["spin"] = 0.0
	sys["mass"] = s.mass_of(sys)
	if not (_shows_blend(s, sys) if blend else _shows_kind(s, sys, kind)):
		s.systems.pop_back()
		return false
	entries.append({"name": label, "kind": kind, "at": at, "r": r, "i": i, "reach": reach, "storm": true,
		"id": sys["id"]})
	return true


static func _shows_kind(s: MapWeatherSim, sys: Dictionary, kind: StringName) -> bool:
	return s.weather_at(Vector2(sys["x"], sys["y"]))["kind"] == kind


#True when the ring around sys shows both rain and snow kinds.
static func _shows_blend(s: MapWeatherSim, sys: Dictionary) -> bool:
	var at: Vector2 = Vector2(sys["x"], sys["y"])
	if s.climate.is_sea(s.climate.cell_at(at)):
		return false
	var frozen: float = s.climate.kind_mix().share(s.climate.cell_at(at), MapStormKindMix.SH_FROZEN)
	if frozen < BLEND_FROZEN.x or frozen > BLEND_FROZEN.y:
		return false
	var groups: Dictionary = {}
	for k: int in BLEND_POINTS:
		var p: Vector2 = at + Vector2.from_angle(TAU * k / BLEND_POINTS) * float(sys["r"]) * BLEND_RING
		groups[s.systems_table.group_of(StringName(s.weather_at(p)["kind"]))] = true
	return groups.has(&"rain") and groups.has(&"snow")


#True when rule r shows over water by design: its Where names a WATER_TOKENS place.
static func water_row(r: Dictionary) -> bool:
	for token: String in r["where"]:
		if WATER_TOKENS.has(token):
			return true
	return false


static func shore_row(r: Dictionary) -> bool:
	return (r["where"] as PackedStringArray).has(SHORE_TOKEN)


static func volcano_row(r: Dictionary) -> bool:
	return (r["where"] as PackedStringArray).has(VOLCANO_TOKEN)


static func coastal_row(r: Dictionary) -> bool:
	for need: Array in r["needs"]:
		if String(need[0]) == COAST_NEED:
			return true
	return false


static func dusty_row(r: Dictionary) -> bool:
	return StringName(r["kind"]) == DUST_KIND and (r["where"] as PackedStringArray).has(DUST_TOKEN)


#True when the land under img px at belongs to a nation that lifts on hover.
static func lifts(at: Vector2) -> bool:
	var b: int = MapData.lift_byte_at_img(at)
	return (b & ~MapData.NATION_MASK) == 0 and (b & MapData.NATION_MASK) != 0


#How well a patch of rule at cell c (img px at, radius px r) suits its ground: share_fit of its disc land share; a
#coastal_row needs lifting land within MapAtmoSim.COAST_CELLS of the coast and a COAST_LAND share, a dusty_row a
#DUST_PATCH mean dust share. 1 fits; under 1 the further it falls short.
static func patch_fit(s: MapWeatherSim, rule: Dictionary, c: int, at: Vector2, r: float) -> float:
	var land: float = land_of(s, at, r)
	if coastal_row(rule):
		if s.climate.is_sea(c) or s.climate.coast[c] > MapAtmoSim.COAST_CELLS or not lifts(at):
			return 0.0
		return 1.0 - maxf(maxf(COAST_LAND.x - land, land - COAST_LAND.y), 0.0)
	var fit: float = share_fit(rule, land)
	if fit >= 1.0 and dusty_row(rule):
		return minf(dust_of(s, at, r) / DUST_PATCH, 1.0)
	return fit


#Rank of a fitting spot among those with the same misfit step, lower first: coast distance for a coastal or shore
#row, so the patch meets the coast; tenths of dust short of a full disc for a dusty_row; else the index in its Where
#of the cell's category.
static func _spot_rank(s: MapWeatherSim, rule: Dictionary, c: int, at: Vector2, r: float) -> float:
	if coastal_row(rule) or shore_row(rule):
		return float(s.climate.coast[c])
	if dusty_row(rule):
		return roundf((1.0 - dust_of(s, at, r)) * 10.0)
	var where: PackedStringArray = rule["where"]
	var rank: int = where.find(s.climate.categories[c].to_lower())
	return float(rank if rank >= 0 else where.size())


#How well a disc holding land share suits rule: 1 when it fits (a land row LAND_FULL land, a shore row a SHORE_LAND
#share, any other water row any share), under 1 the further it falls short.
static func share_fit(rule: Dictionary, share: float) -> float:
	if shore_row(rule):
		return 1.0 - maxf(maxf(SHORE_LAND.x - share, share - SHORE_LAND.y), 0.0)
	if water_row(rule):
		return 1.0
	return 1.0 if share >= LAND_FULL else share


#Showcase radius of rule r: PATCH_R from Radius Min to Radius Max up to PATCH_CAP, or Radius Max for a row under SMALL_PX;
#a volcano row's up to VOLCANO_R.
static func radius_of(r: Dictionary) -> float:
	var rr: Vector2 = r["radius"]
	var out: float = rr.y if rr.y < SMALL_PX else minf(lerpf(rr.x, rr.y, PATCH_R), PATCH_CAP)
	return minf(out, VOLCANO_R) if volcano_row(r) else out


#Patch of rule ri held at its Peak, clear of the others, on a cell its Where names, searched SPOT_CELLS round each birth
#cell and then SPOT_FAR, with the whole disc inside the play area. It takes a centre whose disc share_fit takes, at the
#largest SHRINK share of its showcase radius with the fewest whole misfit steps; failing all, the clear centre whose
#disc comes nearest at full radius. A row with no spot is listed in unplaced; a land row is never put over water. Among
#full spots of one radius the fewest misfit steps win, then the place named first in its Where, then the one nearest
#near.
static func _place_patch(s: MapWeatherSim, near: Vector2, ri: int) -> void:
	var rule: Dictionary = s.atmo.table.rules[ri]
	var full_r: float = radius_of(rule)
	var r: float = full_r
	var best: Vector2 = Vector2.INF
	var best_step: float = INF
	var fall: Vector2 = Vector2.INF
	var aim: Vector2 = _volcano_near(s, near) if volcano_row(rule) else near
	for k: float in SHRINK:
		var found: Dictionary = _patch_spot(s, aim, rule, ri, full_r * k)
		if k == SHRINK[0]:
			fall = found["fall"]
		if found["best"] != Vector2.INF and float(found["step"]) < best_step:
			best = found["best"]
			best_step = found["step"]
			r = full_r * k
		if best_step <= 0.0:
			break
	if best == Vector2.INF:
		r = full_r
		best = fall
		if fall != Vector2.INF:
			_fell.append(String(rule["name"]))
	if best == Vector2.INF:
		unplaced.append(String(rule["name"]))
		return
	var p: Dictionary = s.atmo.spawn_at(ri, best, r, true, HOLD_H)
	p["vx"] = 0.0
	p["vy"] = 0.0
	entries.append({"name": String(rule["name"]), "kind": rule["kind"], "draw": String(rule["draw"]), "at": best,
		"r": r, "i": float(p["i"]), "reach": r, "storm": false, "id": p["id"], "land": not water_row(rule)})


#Spots for a patch of rule (index ri) of radius px r: {best (fitting spot or INF), step (its whole misfit step),
#fall (clear centre with the best patch_fit or INF)}, as _place_patch ranks them (misfit step, _spot_rank, distance to
#near). The SPOT_FAR search runs unless a near spot fully meets the Needs.
static func _patch_spot(s: MapWeatherSim, near: Vector2, rule: Dictionary, ri: int, r: float) -> Dictionary:
	var pairs: PackedInt32Array = s.atmo.eligible(ri)
	var inner: Rect2 = Rect2(MapConst.PLAY_RECT).grow(-r)
	var best: Vector2 = Vector2.INF
	var best_key: Vector3 = Vector3.INF
	var fall: Vector2 = Vector2.INF
	var fall_k: float = 0.0
	for spread: int in [SPOT_CELLS, SPOT_FAR]:
		for k: int in range(1, pairs.size(), 2):
			for c: int in _spots(s, rule, pairs[k], spread):
				var at: Vector2 = s.climate.centre_of(c)
				if not inner.has_point(at) or not _clear_of(at, r) or s.atmo.blocked(at, 0.0):
					continue
				var share: float = patch_fit(s, rule, c, at, r)
				if share >= 1.0:
					var key: Vector3 = Vector3(floorf(misfit(s, rule, c)), _spot_rank(s, rule, c, at, r),
						at.distance_squared_to(near))
					if best == Vector2.INF or key < best_key:
						best = at
						best_key = key
				elif share > fall_k:
					fall = at
					fall_k = share
		if best != Vector2.INF and best_key.x <= 0.0:
			break
	return {"best": best, "step": best_key.x, "fall": fall}


#How far the daily mean climate of cell c falls short of the Needs of rule in the best of its seasons (season_minutes),
#or at the climate minute outside place: degrees C over TEMP_MISS for a temperature need (air_below_water wants freezing
#air), moisture times MOIST_MISS for a moisture need; 0 when every such need holds. Sky, wind and timing needs count 0.
static func misfit(s: MapWeatherSim, rule: Dictionary, c: int) -> float:
	if _clim.is_empty():
		return misfit_at(rule, s.climate.mean_temperature(c), s.climate.moisture(c))
	var out: float = INF
	for m: int in _judged[rule["name"]]:
		var at: Array = _clim[m]
		out = minf(out, misfit_at(rule, (at[0] as PackedFloat32Array)[c], (at[1] as PackedFloat32Array)[c]))
	return out


#misfit of rule for daily mean temperature t and moisture m.
static func misfit_at(rule: Dictionary, t: float, m: float) -> float:
	var out: float = 0.0
	for need: Array in rule["needs"]:
		var a: float = float(need[1])
		match String(need[0]):
			"hot":
				out += maxf(0.0, MapAtmoSim.HOT_C - t) / TEMP_MISS
			"above":
				out += maxf(0.0, a - t) / TEMP_MISS
			"cold":
				out += maxf(0.0, t - MapAtmoSim.COLD_C) / TEMP_MISS
			"below":
				out += maxf(0.0, t - a) / TEMP_MISS
			"air_below_water":
				out += maxf(0.0, t) / TEMP_MISS
			"dry":
				out += maxf(0.0, m - MapAtmoSim.DRY_M) * MOIST_MISS
			"wet":
				out += maxf(0.0, MapAtmoSim.WET_M - m) * MOIST_MISS
			"moist":
				out += maxf(0.0, a - m) * MOIST_MISS
	return out


#Share 0..1 of land inside the play area under the disc of radius px at img px at: the centre and LAND_SPOKES points on
#each LAND_RINGS ring.
static func land_of(s: MapWeatherSim, at: Vector2, radius: float) -> float:
	var key: Vector3 = Vector3(at.x, at.y, radius)
	if _placing and _land_memo.has(key):
		return _land_memo[key]
	var cl: MapClimate = s.climate
	var pts: PackedVector2Array = _disc_points(at, radius)
	var land: int = 0
	for q: Vector2 in pts:
		var c: int = _play_cell(cl, q)
		if c >= 0 and not cl.is_sea(c):
			land += 1
	var out: float = land / float(pts.size())
	if _placing:
		_land_memo[key] = out
	return out


#Mean dust share (MapStormKindMix.SH_DUST) inside the play area under the disc of radius px at img px at, sampled as
#land_of samples; dry desert, sands, wasteland and canyon read 1.
static func dust_of(s: MapWeatherSim, at: Vector2, radius: float) -> float:
	var key: Vector3 = Vector3(at.x, at.y, radius)
	if _placing and _dust_memo.has(key):
		return _dust_memo[key]
	var cl: MapClimate = s.climate
	var mix: MapStormKindMix = cl.kind_mix()
	var pts: PackedVector2Array = _disc_points(at, radius)
	var dust: float = 0.0
	for q: Vector2 in pts:
		var c: int = _play_cell(cl, q)
		if c >= 0:
			dust += mix.share(c, MapStormKindMix.SH_DUST)
	var out: float = dust / float(pts.size())
	if _placing:
		_dust_memo[key] = out
	return out


#The centre and LAND_SPOKES points on each LAND_RINGS ring of the disc of radius px at img px at.
static func _disc_points(at: Vector2, radius: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([at])
	for ri: int in LAND_RINGS.size():
		for k: int in LAND_SPOKES:
			pts.append(at + Vector2.from_angle(TAU * (k + 0.5 * ri) / LAND_SPOKES) * radius * LAND_RINGS[ri])
	return pts


#Climate cell under img px q inside the play area, or -1.
static func _play_cell(cl: MapClimate, q: Vector2) -> int:
	var c: int = cl.cell_at(q)
	return c if Rect2(MapConst.PLAY_RECT).has_point(q) and c >= 0 and c < cl.count() else -1


#Cells to try for a patch of rule born at cell c: c, then the cells within spread of it with its category, and within
#SPOT_CELLS a town for a town row born in a town. A water row keeps to water; a land row skips sea cells and, when c
#lies on the sea, takes the land cells round it of any category. A shore row takes water cells of any category within
#MapAtmoSim.SHORE_CELLS of the coast; a volcano row, land cells of any category round the volcanoes (_volcano_spots).
#A rainforest row takes cells of any rainforest category, a dusty_row cells of any dusty category; a coastal_row keeps
#within MapAtmoSim.COAST_CELLS of the coast.
static func _spots(s: MapWeatherSim, rule: Dictionary, c: int, spread: int) -> PackedInt32Array:
	if volcano_row(rule):
		return _volcano_spots(s)
	var cl: MapClimate = s.climate
	var out: PackedInt32Array = PackedInt32Array()
	var land: bool = not water_row(rule)
	var shore: bool = shore_row(rule)
	var coastal: bool = coastal_row(rule)
	var forest: bool = (rule["where"] as PackedStringArray).has("rainforest")
	var dusty: bool = dusty_row(rule)
	var town: bool = spread <= SPOT_CELLS and (rule["where"] as PackedStringArray).has("town") and cl.cities[c] != 0
	var sea_birth: bool = cl.is_sea(c)
	if not (land and sea_birth):
		out.append(c)
	var cat: String = cl.categories[c]
	var x: int = c % cl.w
	var y: int = cl.row_of(c)
	for dy: int in range(-spread, spread + 1):
		for dx: int in range(-spread, spread + 1):
			if (dx == 0 and dy == 0) or x + dx < 0 or y + dy < 0 or x + dx >= cl.w or y + dy >= cl.h:
				continue
			var o: int = (y + dy) * cl.w + x + dx
			if (land and cl.is_sea(o)) or (not land and not cl.is_sea(o)) or (town and cl.cities[o] == 0):
				continue
			if shore and (cl.coast[o] > MapAtmoSim.SHORE_CELLS or MapAtmoSim.WATER_PLACES.has(cl.categories[o].to_lower())):
				continue
			if coastal and cl.coast[o] > MapAtmoSim.COAST_CELLS:
				continue
			var kin: bool = (forest and MapStormKindMix.RAINFOREST.has(cl.categories[o].to_lower())) \
				or (dusty and MapStormKindMix.DUSTY.has(cl.categories[o].to_lower()))
			if (land and sea_birth) or shore or cl.categories[o] == cat or kin:
				out.append(o)
	return out


#Volcano of s nearest img px near, or near when the map has none.
static func _volcano_near(s: MapWeatherSim, near: Vector2) -> Vector2:
	var out: Vector2 = near
	for v: Vector2 in s.atmo.volcanoes:
		if out == near or v.distance_squared_to(near) < out.distance_squared_to(near):
			out = v
	return out


#Land cells within VOLCANO_SPOT cells of a volcano of s, nearest first; empty when the map has no volcano.
static func _volcano_spots(s: MapWeatherSim) -> PackedInt32Array:
	var cl: MapClimate = s.climate
	var keyed: Array = []
	for v: Vector2 in s.atmo.volcanoes:
		var vc: int = cl.cell_at(v)
		var x: int = vc % cl.w
		var y: int = cl.row_of(vc)
		for dy: int in range(-VOLCANO_SPOT, VOLCANO_SPOT + 1):
			for dx: int in range(-VOLCANO_SPOT, VOLCANO_SPOT + 1):
				if x + dx < 0 or y + dy < 0 or x + dx >= cl.w or y + dy >= cl.h:
					continue
				var o: int = (y + dy) * cl.w + x + dx
				if not cl.is_sea(o) and dx * dx + dy * dy <= VOLCANO_SPOT * VOLCANO_SPOT:
					keyed.append([dx * dx + dy * dy, o])
	keyed.sort()
	var out: PackedInt32Array = PackedInt32Array()
	for k: Array in keyed:
		out.append(int(k[1]))
	return out


static func find(view: Control) -> MapStormShowcase:
	return view.get_node_or_null(NodePath(NODE_NAME)) as MapStormShowcase


static func attach(view: MapView) -> MapStormShowcase:
	var d: MapStormShowcase = find(view)
	if d == null:
		d = MapStormShowcase.new()
		d.name = NODE_NAME
		d._view = view
		view.add_child(d)
	return d


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 10
	_cam = _view.camera()
	_box = _view.get_node_or_null("Container") as Control


func _process(delta: float) -> void:
	_t += delta
	if _t >= REDRAW_SEC:
		_t = 0.0
		queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k == null or not k.pressed or k.echo or k.keycode != NEXT_KEY or entries.is_empty() or _cam == null:
		return
	_next = (_next + 1) % entries.size()
	_cam.set_target(entries[_next]["at"])
	get_viewport().set_input_as_handled()


func _px(p: Vector2) -> Variant:
	var lift: float = MapCardPicker.lift_of(MapData.lift_byte_at_img(p), 0, 0)
	var s: Variant = MapCurve.screen_point(_cam, MapSpace.img_to_world(p, _cam.ground_y(p) + lift))
	if s == null:
		return null
	return (s as Vector2) * _view.render_scale + (_box.position if _box != null else Vector2.ZERO)


func _draw() -> void:
	if _cam == null:
		return
	var font: Font = get_theme_default_font()
	var rows: PackedStringArray = PackedStringArray(["%s: next of %d" % [OS.get_keycode_string(NEXT_KEY), entries.size()]])
	for n: int in entries.size():
		var e: Dictionary = entries[n]
		var ink: Color = STORM_INK if bool(e["storm"]) else PATCH_INK
		var label: String = "%d %s" % [n + 1, label_of(e)]
		rows.append(("> " if n == _next else "  ") + label)
		var pts: PackedVector2Array = PackedVector2Array()
		for k: int in RING_POINTS + 1:
			var q: Variant = _px(Vector2(e["at"]) + Vector2.from_angle(TAU * k / RING_POINTS) * float(e["r"]))
			if q == null:
				pts.clear()
				break
			pts.append(q)
		if pts.size() > 1:
			draw_polyline(pts, ink, 2.0)
		var c: Variant = _px(e["at"])
		if c != null:
			_text(font, c as Vector2, label, ink)
	for n: String in unplaced:
		rows.append("  - %s: no spot" % n)
	for n: int in rows.size():
		_text(font, PANEL_AT + Vector2(0.0, LINE_PX * n), rows[n], Color.WHITE)


#Name with the shown kind, and the draw for a patch: "Haar (Fog, Mist)".
static func label_of(e: Dictionary) -> String:
	var kind: String = String(e["kind"]).capitalize()
	if bool(e["storm"]):
		return "%s (%s)" % [e["name"], kind] if String(e["name"]) != kind else String(e["name"])
	return "%s (%s, %s)" % [e["name"], kind, String(e.get("draw", "")).capitalize()]


func _text(font: Font, at: Vector2, s: String, c: Color) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, 4, SHADOW)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, c)
