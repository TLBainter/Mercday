class_name MapClimate extends RefCounted
#Climate field over a grid of CELL_PX image px cells. Water share, land level, region key and category, nation, city flag
#and coast distance are baked once; temperature, moisture, wind and orographic lift are read on demand for the minute
#given to set_time, from latitude, the calendar season and hour, altitude, the sea and the MapRegionWeather rows.

const CELL_PX: int = 64
const SAMPLES: int = 3
const LAT_REF: float = 22.0
const BASE_TEMP: float = 27.0
const LAT_COOL: float = 0.75
const SEASON_SWING: float = 5.0
const SEASON_SWING_LAT: float = 0.3
const SEA_SEASON_KEEP: float = 0.4
const SUMMER_PEAK_DAY: float = 135.0
const DIURNAL_LAND: float = 9.0
const DIURNAL_SEA: float = 2.0
const DIURNAL_PEAK_HOUR: float = 15.0
const LAPSE_PER_LEVEL: float = 0.7
const LAPSE_FROM: float = 2.0
const WIND_BASE: float = 0.55
const WIND_WINTER: float = 0.2
const WIND_SEA: float = 1.15
const MEANDER_RAD: float = 0.25
const MEANDER_MIN_H: float = 72.0
const MEANDER_MAX_H: float = 120.0
const DEFLECT: float = 0.5
const UPSLOPE_GAIN: float = 0.08
const SHADOW_LOSS: float = 0.05
const SHADOW_FREE: float = 2.0
const UPWIND_CELLS: int = 3
const ORO_MIN: float = 0.25
const ORO_MAX: float = 2.0
const COAST_WET: float = 0.35
const SHADOW_DRY: float = 0.6
const COAST_FAR: int = 99
const LEVEL_MASK: int = 63
const WATER_CATEGORIES: PackedStringArray = ["lake", "sea", "gulf", "bight", "strait", "channel", "bay", "cove", "fjord",
	"bank", "rocks"]
const CITY_KINDS: PackedStringArray = ["capital", "city"]
#Sample fields per cell: temperature C, moisture 0..1, wind x, wind y, orographic factor, row Wind roughness.
const F_TEMP: int = 0
const F_MOIST: int = 1
const F_WX: int = 2
const F_WY: int = 3
const F_ORO: int = 4
const F_ROUGH: int = 5
const FIELDS: int = 6

var w: int = 0
var h: int = 0
var world_seed: int = 0
var table: MapRegionWeather
#Per cell, row-major.
var water: PackedFloat32Array = PackedFloat32Array()
var level: PackedFloat32Array = PackedFloat32Array()
var keys: PackedStringArray = PackedStringArray()
var categories: PackedStringArray = PackedStringArray()
var nations: PackedInt32Array = PackedInt32Array()
var cities: PackedByteArray = PackedByteArray()
var coast: PackedInt32Array = PackedInt32Array()
#Per grid row, degrees north.
var lat: PackedFloat32Array = PackedFloat32Array()

var minute: int = 0
var season: String = "spring"
var night: bool = false
var hour: float = 0.0
var day_of_year: int = 0
#1 at the height of summer, -1 at the depth of winter.
var season_cos: float = 0.0
#True for the climate of the baked map.
var baked: bool = false
var _grad: PackedVector2Array = PackedVector2Array()
var _rows: Array = []
var _rows_for: String = ""
var _cache: PackedFloat32Array = PackedFloat32Array()
var _cache_stamp: PackedInt32Array = PackedInt32Array()
var _stamp: int = 1
var _kind_mix: MapStormKindMix = null
var _meander_hours: float = MEANDER_MAX_H
var _meander_phase: float = 0.0


#Blank land grid of w x h cells at level 3; latitude runs linearly from lat_north on the top row to lat_south.
static func from_grids(cols: int, rows: int, weather: MapRegionWeather, lat_north: float = 71.0,
		lat_south: float = 22.0, world: int = 0) -> MapClimate:
	var out: MapClimate = MapClimate.new()
	out._alloc(cols, rows, weather, world)
	for y: int in rows:
		out.lat[y] = lerpf(lat_north, lat_south, (y + 0.5) / float(rows))
	for c: int in cols * rows:
		out.level[c] = 3.0
	out.finish()
	return out


#Climate of the baked map, or null when the map is not baked.
static func from_baked(weather: MapRegionWeather = null, world: int = 0) -> MapClimate:
	var regions: MapRegion = MapRegion.load_default()
	if regions == null or MapData.block_level() == null:
		return null
	var out: MapClimate = MapClimate.new()
	out._alloc(ceili(MapConst.IMG_W / float(CELL_PX)), ceili(MapConst.IMG_H / float(CELL_PX)),
		weather if weather != null else MapRegionWeather.load_default(), world)
	for y: int in out.h:
		var mid: Vector2 = Vector2(MapConst.IMG_W * 0.5, (y + 0.5) * CELL_PX)
		out.lat[y] = MapSpace.map_to_latlon(MapSpace.img_to_map(mid)).x
	var step: float = CELL_PX / float(SAMPLES)
	for c: int in out.w * out.h:
		var origin: Vector2 = Vector2((c % out.w) * CELL_PX, out.row_of(c) * CELL_PX)
		var wet: int = 0
		var land_sum: float = 0.0
		var land_n: int = 0
		var votes: Dictionary = {}
		var nation_votes: Dictionary = {}
		for sy: int in SAMPLES:
			for sx: int in SAMPLES:
				var p: Vector2 = origin + Vector2((sx + 0.5) * step, (sy + 0.5) * step)
				var id: int = regions.id_at(p)
				var lv: int = MapData.level_at_img(p) & LEVEL_MASK
				var cat: String = regions.category_of(id)
				if lv == MapConst.LEVEL_SEA or (lv == MapConst.LEVEL_WATER and WATER_CATEGORIES.has(cat)):
					wet += 1
				else:
					land_sum += lv
					land_n += 1
				votes[id] = int(votes.get(id, 0)) + 1
				var n: int = MapData.nation_at_img(p)
				nation_votes[n] = int(nation_votes.get(n, 0)) + 1
		var id_best: int = _top(votes)
		out.water[c] = wet / float(SAMPLES * SAMPLES)
		out.level[c] = land_sum / land_n if land_n > 0 else 0.0
		out.keys[c] = String(regions.record(id_best).get("key", ""))
		out.categories[c] = regions.category_of(id_best)
		out.nations[c] = _top(nation_votes)
	var towns: MapSettlements = MapSettlements.load_default()
	for i: int in (towns.count() if towns != null else 0):
		var rec: Dictionary = towns.record(i)
		if not CITY_KINDS.has(String(rec.get("kind", ""))):
			continue
		var rect: Array = rec.get("rect", [rec.get("x", 0), rec.get("z", 0), rec.get("x", 0), rec.get("z", 0)])
		for cy: int in range(floori(int(rect[1]) / float(CELL_PX)), floori(int(rect[3]) / float(CELL_PX)) + 1):
			for cx: int in range(floori(int(rect[0]) / float(CELL_PX)), floori(int(rect[2]) / float(CELL_PX)) + 1):
				if cx >= 0 and cy >= 0 and cx < out.w and cy < out.h:
					out.cities[cy * out.w + cx] = 1
	out.baked = true
	out.finish()
	return out


static func _top(votes: Dictionary) -> int:
	var best: int = -1
	var best_n: int = -1
	for k: Variant in votes:
		if int(votes[k]) > best_n or (int(votes[k]) == best_n and int(k) < best):
			best = int(k)
			best_n = int(votes[k])
	return best


func _alloc(cols: int, rows: int, weather: MapRegionWeather, world: int) -> void:
	w = cols
	h = rows
	world_seed = world
	table = weather
	_meander_hours = lerpf(MEANDER_MIN_H, MEANDER_MAX_H, _hash01(0, 0, 3))
	_meander_phase = _hash01(0, 0, 1) * TAU
	var n: int = cols * rows
	water.resize(n)
	level.resize(n)
	keys.resize(n)
	categories.resize(n)
	nations.resize(n)
	cities.resize(n)
	lat.resize(rows)


#Set one cell; call finish after the last change.
func set_cell(x: int, y: int, wet: float, lv: float, category: String = "", key: String = "", nation: int = 0,
		city: bool = false) -> void:
	var c: int = y * w + x
	water[c] = clampf(wet, 0.0, 1.0)
	level[c] = lv
	categories[c] = category
	keys[c] = key
	nations[c] = nation
	cities[c] = int(city)


#Coast distance and level gradient from the cell data.
func finish() -> void:
	var n: int = w * h
	coast.resize(n)
	coast.fill(COAST_FAR)
	var queue: PackedInt32Array = PackedInt32Array()
	for c: int in n:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o: int = _offset(c, d)
			if o >= 0 and is_sea(o) != is_sea(c):
				coast[c] = 1
				queue.append(c)
				break
	var head: int = 0
	while head < queue.size():
		var c: int = queue[head]
		head += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o: int = _offset(c, d)
			if o >= 0 and is_sea(o) == is_sea(c) and coast[o] > coast[c] + 1:
				coast[o] = coast[c] + 1
				queue.append(o)
	_grad.resize(n)
	for c: int in n:
		var e: int = _offset(c, Vector2i(1, 0))
		var wst: int = _offset(c, Vector2i(-1, 0))
		var s: int = _offset(c, Vector2i(0, 1))
		var nn: int = _offset(c, Vector2i(0, -1))
		_grad[c] = Vector2((level[e if e >= 0 else c] - level[wst if wst >= 0 else c]) * 0.5,
			(level[s if s >= 0 else c] - level[nn if nn >= 0 else c]) * 0.5)
	_cache.resize(n * FIELDS)
	_cache_stamp.resize(n)
	_cache_stamp.fill(0)
	_rows.resize(n)
	_rows.fill(null)
	_rows_for = ""
	if _kind_mix != null:
		_kind_mix.reset()


#Storm kind shares of this climate, rebaked on first read after each set_time.
func kind_mix() -> MapStormKindMix:
	if _kind_mix == null:
		_kind_mix = MapStormKindMix.create(self)
	return _kind_mix


func _offset(c: int, d: Vector2i) -> int:
	var x: int = c % w + d.x
	var y: int = row_of(c) + d.y
	return y * w + x if x >= 0 and y >= 0 and x < w and y < h else -1


#Count that rises on every set_time; equal stamps read the same climate.
func stamp() -> int:
	return _stamp


func set_time(at_minute: int) -> void:
	minute = at_minute
	var date: Dictionary = TrynnCalendar.date_of(at_minute)
	season = String(date["season"]).to_lower()
	day_of_year = posmod(TrynnCalendar.day_index(at_minute), TrynnCalendar.DAYS_PER_YEAR)
	var of_day: int = TrynnCalendar.minute_of_day(at_minute)
	hour = of_day / 60.0
	night = MapDayNight.night_at(of_day) >= 0.5
	season_cos = cos(TAU * (day_of_year - SUMMER_PEAK_DAY) / TrynnCalendar.DAYS_PER_YEAR)
	_stamp += 1
	if _kind_mix != null:
		_kind_mix.stale = true
	var rows_for: String = "%s|%d" % [season, int(night)]
	if rows_for != _rows_for:
		_rows_for = rows_for
		_rows.fill(null)


func count() -> int:
	return w * h


func cell_at(p: Vector2) -> int:
	return clampi(floori(p.y / CELL_PX), 0, h - 1) * w + clampi(floori(p.x / CELL_PX), 0, w - 1)


func row_of(c: int) -> int:
	return floori(c / float(w))


func centre_of(c: int) -> Vector2:
	return Vector2((c % w + 0.5) * CELL_PX, (row_of(c) + 0.5) * CELL_PX)


func is_sea(c: int) -> bool:
	return water[c] >= 0.5


func latitude(c: int) -> float:
	return lat[row_of(c)]


#Merged MapRegionWeather row for the cell at the current season and time of day.
func row(c: int) -> Dictionary:
	if _rows[c] == null:
		_rows[c] = table.row_for(keys[c], categories[c], nations[c], season, night)
	return _rows[c]


func temperature(c: int) -> float:
	return _field(c, F_TEMP)


func moisture(c: int) -> float:
	return _field(c, F_MOIST)


#Wind as heading times strength; strength runs about 0.4..0.9 and 0 where the row Wind is 0.
func wind(c: int) -> Vector2:
	return Vector2(_field(c, F_WX), _field(c, F_WY))


#Temperature, moisture and wind x and y of cell c in one read.
func core_fields(c: int) -> Vector4:
	if _cache_stamp[c] != _stamp:
		_fill(c)
	var i: int = c * FIELDS
	return Vector4(_cache[i + F_TEMP], _cache[i + F_MOIST], _cache[i + F_WX], _cache[i + F_WY])


#core_fields of the cols x rows cells from c0 rightward and down, row major; the block stays inside the grid.
func core_block(c0: int, cols: int, rows: int) -> PackedVector4Array:
	var out: PackedVector4Array = PackedVector4Array()
	out.resize(cols * rows)
	var o: int = 0
	for j: int in rows:
		var c: int = c0 + j * w
		for k: int in cols:
			if _cache_stamp[c] != _stamp:
				_fill(c)
			var i: int = c * FIELDS
			out[o] = Vector4(_cache[i + F_TEMP], _cache[i + F_MOIST], _cache[i + F_WX], _cache[i + F_WY])
			o += 1
			c += 1
	return out


#Wind at image point p, bilinear between the four nearest cell centres.
func wind_lerp(p: Vector2) -> Vector2:
	var fx: float = clampf(p.x / CELL_PX - 0.5, 0.0, w - 1.0)
	var fy: float = clampf(p.y / CELL_PX - 0.5, 0.0, h - 1.0)
	var x0: int = mini(floori(fx), w - 2) if w > 1 else 0
	var y0: int = mini(floori(fy), h - 2) if h > 1 else 0
	var x1: int = mini(x0 + 1, w - 1)
	var y1: int = mini(y0 + 1, h - 1)
	var tx: float = fx - x0
	var ty: float = fy - y0
	var a: int = _filled(y0 * w + x0) * FIELDS + F_WX
	var b: int = _filled(y0 * w + x1) * FIELDS + F_WX
	var c: int = _filled(y1 * w + x0) * FIELDS + F_WX
	var d: int = _filled(y1 * w + x1) * FIELDS + F_WX
	var top: Vector2 = Vector2(lerpf(_cache[a], _cache[b], tx), lerpf(_cache[a + 1], _cache[b + 1], tx))
	var low: Vector2 = Vector2(lerpf(_cache[c], _cache[d], tx), lerpf(_cache[c + 1], _cache[d + 1], tx))
	return top.lerp(low, ty)


#Row Wind of the cell: 0 in still air, 1 for open ground and water.
func roughness(c: int) -> float:
	return _field(c, F_ROUGH)


#Map wide meander angle of the prevailing heading at the current minute.
func meander() -> float:
	return MEANDER_RAD * sin(TAU * (minute / 60.0) / _meander_hours + _meander_phase)


#Orographic factor: above 1 on windward slopes, below 1 in the lee of higher ground.
func oro(c: int) -> float:
	return _field(c, F_ORO)


func _field(c: int, f: int) -> float:
	if _cache_stamp[c] != _stamp:
		_fill(c)
	return _cache[c * FIELDS + f]


#Cell c with its fields filled for the current minute.
func _filled(c: int) -> int:
	if _cache_stamp[c] != _stamp:
		_fill(c)
	return c


#Level gradient of cell c per cell, x east and y south.
func grad(c: int) -> Vector2:
	return _grad[c] if c >= 0 and c < _grad.size() else Vector2.ZERO


#Daily mean temperature of cell c: temperature without the time-of-day swing.
func mean_temperature(c: int) -> float:
	return temperature(c) - _diurnal(c, row(c))


func _diurnal(c: int, r: Dictionary) -> float:
	var day_cos: float = cos(TAU * (hour - DIURNAL_PEAK_HOUR) / 24.0)
	return lerpf(DIURNAL_LAND, DIURNAL_SEA, water[c]) * (1.0 - 0.5 * float(r["moisture"])) * day_cos


func _fill(c: int) -> void:
	var r: Dictionary = row(c)
	var la: float = lat[row_of(c)]
	var wet: float = water[c]
	var wv: Vector2 = _wind_of(c, r)
	var o: float = _oro_of(c, wv)
	var m: float = maxf(float(r["moisture"]), wet)
	if not is_sea(c):
		m += (1.0 - m) * COAST_WET * exp(-(coast[c] - 1) * 0.5)
	if o < 1.0:
		m *= lerpf(1.0, o, SHADOW_DRY)
	var t: float = BASE_TEMP - LAT_COOL * (la - LAT_REF)
	t += (SEASON_SWING + SEASON_SWING_LAT * maxf(la - LAT_REF, 0.0)) * lerpf(1.0, SEA_SEASON_KEEP, wet) * season_cos
	t += _diurnal(c, r)
	t -= LAPSE_PER_LEVEL * maxf(level[c] - LAPSE_FROM, 0.0)
	t += float(r["temp"])
	var i: int = c * FIELDS
	_cache[i + F_TEMP] = t
	_cache[i + F_MOIST] = clampf(m, 0.0, 1.0)
	_cache[i + F_WX] = wv.x
	_cache[i + F_WY] = wv.y
	_cache[i + F_ORO] = o
	_cache[i + F_ROUGH] = float(r["wind"])
	_cache_stamp[c] = _stamp


#Prevailing heading by latitude band: trades south of 30, westerlies 30..60, polar easterlies north of 60.
static func prevailing(la: float) -> Vector2:
	var trades: Vector2 = Vector2(-1.0, 0.35).normalized()
	var wester: Vector2 = Vector2(1.0, -0.25).normalized()
	var polar: Vector2 = Vector2(-1.0, 0.3).normalized()
	var d: Vector2 = trades.lerp(wester, smoothstep(27.0, 33.0, la))
	d = d.lerp(polar, smoothstep(57.0, 63.0, la))
	return d.normalized() if d.length_squared() > 0.0001 else wester


func _wind_of(c: int, r: Dictionary) -> Vector2:
	var dir: Vector2 = prevailing(lat[row_of(c)]).rotated(meander())
	var g: Vector2 = _grad[c]
	var up: float = dir.dot(g)
	if up > 0.0 and g.length_squared() > 0.0001:
		dir = (dir - g * (up / g.length_squared()) * DEFLECT).normalized()
	var strength: float = WIND_BASE * (1.0 + WIND_WINTER * maxf(-season_cos, 0.0)) * float(r["wind"])
	if is_sea(c):
		strength *= WIND_SEA
	return dir * strength


func _oro_of(c: int, wv: Vector2) -> float:
	if wv.length_squared() < 0.0001:
		return 1.0
	var dir: Vector2 = wv.normalized()
	var at: Vector2 = centre_of(c)
	var upslope: float = maxf(level[c] - level[cell_at(at - dir * CELL_PX)], 0.0)
	var barrier: float = -INF
	for k: int in range(1, UPWIND_CELLS + 1):
		barrier = maxf(barrier, level[cell_at(at - dir * CELL_PX * k)] - level[c])
	return clampf(1.0 + UPSLOPE_GAIN * upslope - SHADOW_LOSS * maxf(barrier - SHADOW_FREE, 0.0), ORO_MIN, ORO_MAX)


func _hash01(a: int, b: int, salt: int) -> float:
	return float(hash([world_seed, a, b, salt]) & 0xFFFF) / 65535.0
