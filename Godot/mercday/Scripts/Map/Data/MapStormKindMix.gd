class_name MapStormKindMix extends RefCounted
#Weighted mix of weather kinds a moving storm shows at a place. Shares per climate cell are baked once per hour on first
#read (MapClimate.set_time marks them stale): frozen z = 1 - smoothstep(0, 2, T), dust (1 - smoothstep(0.30, 0.45, m))
#on desert, sands, wasteland and canyon cells, sea, warm (T past THUNDER_C over WARM_BAND_C), wind strength and the
#rainforest share (rainforest_share); each is the mean of its 3 x 3 cell block and
#reads bilinear between cell centres. Storms reaching a point add their strength s, cloud strength s_c, charge and
#distance; resolve turns their strength union into kind weights through the liquid, frozen and dust ladders, each rung
#eased over a BAND wide band of its test value, under an Overcast skirt where s is under SKIRT_S. Rain and snow cores
#run every ladder by the shares, dust cores the dust ladder alone, other cores keep their kind. Dust Haze has its own
#slot, or the Sandstorm slot in a kind table without it.

const BAND: float = 0.1
const HEAVY_S: float = 0.35
const THUNDER_CHARGE: float = 0.4
const THUNDER_C: float = 12.0
const WARM_BAND_C: float = 1.0
const SEA_W: float = 0.35
const SEA_S: float = 0.5
const BLIZZARD_W: float = 0.6
const BLIZZARD_S: float = 0.5
const SAND_CHARGE: float = 0.3
const SAND_W: float = 0.5
const SAND_S: float = 0.5
const SKIRT_S: float = 0.1
const FROZEN_C: Vector2 = Vector2(0.0, 2.0)
const DRY_M: Vector2 = Vector2(0.30, 0.45)
const RAINFOREST_C: float = 22.0
const RAINFOREST_M: float = 0.7
const DUSTY: PackedStringArray = ["desert", "sands", "wasteland", "canyon"]
const MARSH: PackedStringArray = ["marsh", "swamp", "bog", "fen", "wetland"]
const RAINFOREST: PackedStringArray = ["marsh", "swamp", "bog", "fen", "wetland", "forest"]
#Channel shaping of a local strength s: cloud by s_c^CLOUD_POW, grade by s^GRADE_POW, fog by s^FOG_POW, flash by
#smoothstep(FLASH_S.x, FLASH_S.y, s)^2 cut to 0 from FLASH_CUT.x to FLASH_CUT.y radii.
const CLOUD_POW: float = 0.5
const GRADE_POW: float = 0.8
const FOG_POW: float = 1.3
const FLASH_S: Vector2 = Vector2(0.45, 0.9)
const FLASH_CUT: Vector2 = Vector2(0.5, 0.6)
const LAYERS: int = 3

const SH_FROZEN: int = 0
const SH_DUST: int = 1
const SH_SEA: int = 2
const SH_WARM: int = 3
const SH_WIND: int = 4
const SH_FOREST: int = 5
const SHARES: int = 6
const F_DUSTY: int = 1
const F_RAINFOREST: int = 2
const F_SEA: int = 4

const CORE_PRECIP: int = -1
const CORE_DUST: int = -2

const K_OVERCAST: int = 0
const K_LIGHT: int = 1
const K_HEAVY: int = 2
const K_THUNDER: int = 3
const K_SEA: int = 4
const K_SNOW: int = 5
const K_BLIZZARD: int = 6
const K_SAND: int = 7
const BASE_KINDS: Array[StringName] = [&"overcast", &"light_rain", &"heavy_rain", &"thunderstorm", &"seastorm", &"snow",
	&"blizzard", &"sandstorm"]

#Cells baked and smoothed cells evaluated by every kind mix since reset_counts.
static var baked_cells: int = 0
static var smoothed_cells: int = 0

var climate: MapClimate
#Set by MapClimate.set_time and finish; the next read rebakes.
var stale: bool = true
#Kind per weight slot; a core kind outside the ladders takes a slot of its own on first use.
var kinds: Array[StringName] = []
#Slot of Dust Haze: its own when the kind table has it, else K_SAND.
var haze: int = K_SAND
#Shares at the last sample point.
var at: PackedFloat32Array = PackedFloat32Array()
#Kind weights of the last resolve, one per slot, summing to 1 where a storm reaches.
var weights: PackedFloat32Array = PackedFloat32Array()
#Strength union, cloud strength union and flash shaping of the last resolve.
var s: float = 0.0
var s_c: float = 0.0
var flash: float = 0.0
#Clear layer values and per slot full minus clear layer values, LAYERS per slot.
var clear: PackedVector4Array = PackedVector4Array()
var deltas: PackedVector4Array = PackedVector4Array()
var _stamp: int = 1
#Unsmoothed shares per cell: frozen, dust, sea and warm in _raw4, wind and forest in _raw2.
var _raw4: PackedVector4Array = PackedVector4Array()
var _raw2: PackedVector2Array = PackedVector2Array()
var _raw_stamp: PackedInt32Array = PackedInt32Array()
#Smoothed shares per cell, split as _raw4 and _raw2.
var _smooth4: PackedVector4Array = PackedVector4Array()
var _smooth2: PackedVector2Array = PackedVector2Array()
var _smooth_stamp: PackedInt32Array = PackedInt32Array()
#Dusty, rainforest and sea bits per cell, built with the share arrays.
var _flags: PackedByteArray = PackedByteArray()
var _slot_of: Dictionary = {}
var _keep: float = 1.0
var _keep_c: float = 1.0
var _cut: float = 0.0
var _precip_s: float = 0.0
var _precip_q: float = 0.0
var _dust_s: float = 0.0
var _dust_q: float = 0.0
var _own: PackedFloat32Array = PackedFloat32Array()
var _own_total: float = 0.0


static func reset_counts() -> void:
	baked_cells = 0
	smoothed_cells = 0


static func create(at_climate: MapClimate) -> MapStormKindMix:
	var out: MapStormKindMix = MapStormKindMix.new()
	out.climate = at_climate
	out.at.resize(SHARES)
	var table: MapWeatherKinds = MapWeatherKinds.shared()
	out.clear = layer_values(table.profile(&"clear"))
	for kind: StringName in BASE_KINDS:
		out._add_slot(kind)
	if table.has(&"dust_haze"):
		out.haze = out._add_slot(&"dust_haze")
	else:
		out._slot_of[&"dust_haze"] = K_SAND
	return out


#Layer values of a look: rain, snow, dust, cloud; grade rgb, desaturation; fog density, shimmer, pollen and one unused.
static func layer_values(look: Dictionary) -> PackedVector4Array:
	var g: Vector4 = look.get("grade", Vector4(1.0, 1.0, 1.0, 0.0))
	var fog: Vector4 = look.get("fog", Vector4.ZERO)
	return PackedVector4Array([Vector4(float(look.get("rain", 0.0)), float(look.get("snow", 0.0)),
		float(look.get("dust", 0.0)), float(look.get("cloud", 0.0))), g,
		Vector4(fog.w, float(look.get("shimmer", 0.0)), float(look.get("pollen", 0.0)), 0.0)])


#0 to 1 as v crosses a BAND wide band centred on at_v.
static func band(v: float, at_v: float) -> float:
	return smoothstep(at_v - BAND * 0.5, at_v + BAND * 0.5, v)


#Flash shaping at strength st and distance d radii from the nearest storm centre.
static func flash_shape(st: float, d: float) -> float:
	var k: float = smoothstep(FLASH_S.x, FLASH_S.y, st)
	return k * k * (1.0 - smoothstep(FLASH_CUT.x, FLASH_CUT.y, d))


#Weight slot of a kind, adding one for a kind outside the ladders.
func slot(kind: StringName) -> int:
	if _slot_of.has(kind):
		return int(_slot_of[kind])
	return _add_slot(kind)


func _add_slot(kind: StringName) -> int:
	var k: int = kinds.size()
	kinds.append(kind)
	_slot_of[kind] = k
	weights.resize(kinds.size())
	_own.resize(kinds.size())
	var full: PackedVector4Array = layer_values(MapWeatherKinds.shared().scaled(kind, 1.0))
	for layer: int in LAYERS:
		deltas.append(full[layer] - clear[layer])
	return k


#Kind of the largest weight of the last resolve.
func top_kind() -> StringName:
	var best: int = 0
	for k: int in weights.size():
		if weights[k] > weights[best]:
			best = k
	return kinds[best]


#Shares at img px p into at, bilinear between the four nearest cell centres.
func sample(p: Vector2) -> void:
	_refresh()
	var w: int = climate.w
	var h: int = climate.h
	var fx: float = clampf(p.x / MapClimate.CELL_PX - 0.5, 0.0, w - 1.0)
	var fy: float = clampf(p.y / MapClimate.CELL_PX - 0.5, 0.0, h - 1.0)
	var x0: int = floori(fx)
	var y0: int = floori(fy)
	var x1: int = mini(x0 + 1, w - 1)
	var y1: int = mini(y0 + 1, h - 1)
	sample_cells(y0 * w + x0, y0 * w + x1, y1 * w + x0, y1 * w + x1, fx - x0, fy - y0)


#Shares into at, bilinear by tx and ty between cells ca, cb (same row) and cc, cd (next row); prepare runs first.
func sample_cells(ca: int, cb: int, cc: int, cd: int, tx: float, ty: float) -> void:
	if _smooth_stamp[ca] != _stamp and _smooth_stamp[cd] != _stamp and cb == ca + 1 and cd == cc + 1 			and cc == ca + climate.w:
		_smoothed_block(ca)
	if _smooth_stamp[ca] != _stamp:
		_smoothed(ca)
	if _smooth_stamp[cb] != _stamp:
		_smoothed(cb)
	if _smooth_stamp[cc] != _stamp:
		_smoothed(cc)
	if _smooth_stamp[cd] != _stamp:
		_smoothed(cd)
	var v4: Vector4 = _smooth4[ca].lerp(_smooth4[cb], tx).lerp(_smooth4[cc].lerp(_smooth4[cd], tx), ty)
	var v2: Vector2 = _smooth2[ca].lerp(_smooth2[cb], tx).lerp(_smooth2[cc].lerp(_smooth2[cd], tx), ty)
	at[SH_FROZEN] = v4.x
	at[SH_DUST] = v4.y
	at[SH_SEA] = v4.z
	at[SH_WARM] = v4.w
	at[SH_WIND] = v2.x
	at[SH_FOREST] = v2.y


#Readies the share arrays for sample_cells after the climate time or grids change.
func prepare() -> void:
	_refresh()


#Smoothed shares of cell c, for tests and dumps.
func shares_of(c: int) -> PackedFloat32Array:
	_refresh()
	_smoothed(c)
	var v4: Vector4 = _smooth4[c]
	var v2: Vector2 = _smooth2[c]
	return PackedFloat32Array([v4.x, v4.y, v4.z, v4.w, v2.x, v2.y])


#Smoothed share k of cell c.
func share(c: int, k: int) -> float:
	_refresh()
	_smoothed(c)
	return _smooth4[c][k] if k < 4 else _smooth2[c][k - 4]


#Drops the per cell flags and shares after the climate grids change.
func reset() -> void:
	_raw_stamp.resize(0)
	stale = true


func _refresh() -> void:
	var n: int = climate.w * climate.h
	if _raw_stamp.size() != n:
		_raw4.resize(n)
		_raw2.resize(n)
		_smooth4.resize(n)
		_smooth2.resize(n)
		_raw_stamp.resize(n)
		_smooth_stamp.resize(n)
		_raw_stamp.fill(0)
		_smooth_stamp.fill(0)
		_flags.resize(n)
		for c: int in n:
			var cat: String = climate.categories[c].to_lower()
			_flags[c] = (F_DUSTY if DUSTY.has(cat) else 0) | (F_RAINFOREST if RAINFOREST.has(cat) else 0) \
				| (F_SEA if climate.is_sea(c) else 0)
		stale = true
	if stale:
		stale = false
		_stamp += 1


func _smoothed(c: int) -> int:
	if _smooth_stamp[c] == _stamp:
		return c
	var w: int = climate.w
	@warning_ignore("integer_division")
	var y: int = c / w
	var x: int = c - y * w
	var x0: int = maxi(x - 1, 0)
	var x1: int = mini(x + 1, w - 1)
	var y1: int = mini(y + 1, climate.h - 1)
	var a4: Vector4 = Vector4.ZERO
	var a2: Vector2 = Vector2.ZERO
	for yy: int in range(maxi(y - 1, 0), y1 + 1):
		for cc: int in range(yy * w + x0, yy * w + x1 + 1):
			if _raw_stamp[cc] != _stamp:
				_bake(cc)
			a4 += _raw4[cc]
			a2 += _raw2[cc]
	var inv: float = 1.0 / ((x1 - x0 + 1) * (y1 - maxi(y - 1, 0) + 1))
	_smooth4[c] = a4 * inv
	_smooth2[c] = a2 * inv
	_smooth_stamp[c] = _stamp
	smoothed_cells += 1
	return c


#Smooths the 2 x 2 cells from c (c, c + 1 and the two below) from one 4 x 4 read of the unsmoothed shares when the
#block sits off the map edge; else leaves them to _smoothed.
func _smoothed_block(c: int) -> void:
	var w: int = climate.w
	@warning_ignore("integer_division")
	var y: int = c / w
	var x: int = c - y * w
	if x < 1 or x + 2 >= w or y < 1 or y + 2 >= climate.h:
		return
	var c4: PackedVector4Array = PackedVector4Array()
	c4.resize(8)
	var c2: PackedVector2Array = PackedVector2Array()
	c2.resize(8)
	var cf: PackedVector4Array = climate.core_block(c - w - 1, 4, 4)
	for k: int in 4:
		var top4: Vector4 = Vector4.ZERO
		var top2: Vector2 = Vector2.ZERO
		var r: int = c - w - 1 + k
		for j: int in 4:
			if _raw_stamp[r] != _stamp:
				_bake_with(r, cf[j * 4 + k])
			var v4: Vector4 = _raw4[r]
			var v2: Vector2 = _raw2[r]
			if j < 3:
				top4 += v4
				top2 += v2
			if j > 0:
				c4[4 + k] += v4
				c2[4 + k] += v2
			r += w
		c4[k] = top4
		c2[k] = top2
	var inv: float = 1.0 / 9.0
	for q: int in 4:
		var row: int = (q >> 1) * 4
		var col: int = q & 1
		var s4: Vector4 = (c4[row + col] + c4[row + col + 1] + c4[row + col + 2]) * inv
		var s2: Vector2 = (c2[row + col] + c2[row + col + 1] + c2[row + col + 2]) * inv
		var cell: int = c + col + (q >> 1) * w
		_smooth4[cell] = s4
		_smooth2[cell] = s2
		_smooth_stamp[cell] = _stamp
	smoothed_cells += 4


func _bake(c: int) -> void:
	_bake_with(c, climate.core_fields(c))


#Bakes the unsmoothed shares of cell c from its core climate fields cf (MapClimate.core_fields).
func _bake_with(c: int, cf: Vector4) -> void:
	var t: float = cf.x
	var f: int = _flags[c]
	_raw4[c] = Vector4(1.0 - smoothstep(FROZEN_C.x, FROZEN_C.y, t),
		1.0 - smoothstep(DRY_M.x, DRY_M.y, cf.y) if f & F_DUSTY != 0 else 0.0,
		1.0 if f & F_SEA != 0 else 0.0,
		smoothstep(THUNDER_C - WARM_BAND_C * 0.5, THUNDER_C + WARM_BAND_C * 0.5, t))
	var forest: float = 0.0
	if f & F_RAINFOREST != 0:
		forest = rainforest_share(climate.categories[c], t, cf.y)
	_raw2[c] = Vector2(minf(sqrt(cf.z * cf.z + cf.w * cf.w), 1.0), forest)
	_raw_stamp[c] = _stamp
	baked_cells += 1


#Rainforest share of a cell of category at temperature t and moisture m: 1 on marsh, swamp, bog, fen and wetland, and
#on forest eased in over WARM_BAND_C under RAINFOREST_C and over BAND under RAINFOREST_M.
static func rainforest_share(category: String, t: float, m: float) -> float:
	var cat: String = category.to_lower()
	if MARSH.has(cat):
		return 1.0
	if cat != "forest":
		return 0.0
	return smoothstep(RAINFOREST_C - WARM_BAND_C, RAINFOREST_C, t) * smoothstep(RAINFOREST_M - BAND, RAINFOREST_M, m)


#Starts a point: no storm reaches it.
func begin() -> void:
	_keep = 1.0
	_keep_c = 1.0
	_cut = 0.0
	_precip_s = 0.0
	_precip_q = 0.0
	_dust_s = 0.0
	_dust_q = 0.0
	_own_total = 0.0
	_own.fill(0.0)


#One storm reaching the point: core CORE_PRECIP, CORE_DUST or a slot, strength st, cloud strength sc, charge and the
#distance d in radii.
func add(core: int, st: float, sc: float, charge: float, d: float) -> void:
	_keep *= 1.0 - clampf(st, 0.0, 1.0)
	_keep_c *= 1.0 - clampf(sc, 0.0, 1.0)
	_cut = maxf(_cut, 1.0 - smoothstep(FLASH_CUT.x, FLASH_CUT.y, d))
	if core == CORE_PRECIP:
		_precip_s += st
		_precip_q += st * charge
	elif core == CORE_DUST:
		_dust_s += st
		_dust_q += st * charge
	else:
		_own[core] += st
		_own_total += st


#Kind weights for the storms added since begin, at the shares in at; s, s_c and flash take the point's shaping inputs.
func resolve() -> void:
	weights.fill(0.0)
	s = 1.0 - _keep
	s_c = 1.0 - _keep_c
	var k: float = smoothstep(FLASH_S.x, FLASH_S.y, s)
	flash = k * k * _cut
	if s_c <= 0.0:
		return
	var skirt: float = 1.0 - smoothstep(SKIRT_S - BAND * 0.5, SKIRT_S + BAND * 0.5, s)
	weights[K_OVERCAST] = skirt
	var total: float = _precip_s + _dust_s + _own_total
	if total <= 0.0:
		weights[K_OVERCAST] = 1.0
		return
	var body: float = (1.0 - skirt) / total
	if _precip_s > 0.0:
		var share: float = _precip_s * body
		var charge: float = _precip_q / _precip_s
		var z: float = at[SH_FROZEN]
		var dd: float = at[SH_DUST]
		_liquid(share * (1.0 - z) * (1.0 - dd), charge)
		_frozen(share * z)
		_dust(share * (1.0 - z) * dd, charge)
	if _dust_s > 0.0:
		_dust(_dust_s * body, _dust_q / _dust_s)
	if _own_total > 0.0:
		for i: int in _own.size():
			if _own[i] > 0.0:
				weights[i] += _own[i] * body


func _liquid(share: float, charge: float) -> void:
	if share <= 0.0:
		return
	var hb: float = BAND * 0.5
	var sea: float = 0.0
	if at[SH_SEA] > 0.0:
		sea = at[SH_SEA] * smoothstep(SEA_W - hb, SEA_W + hb, at[SH_WIND]) * smoothstep(SEA_S - hb, SEA_S + hb, s)
	var thunder: float = 0.0
	if at[SH_WARM] > 0.0:
		thunder = smoothstep(THUNDER_CHARGE - hb, THUNDER_CHARGE + hb, charge * s) * at[SH_WARM]
	var heavy: float = smoothstep(HEAVY_S - hb, HEAVY_S + hb, s)
	weights[K_SEA] += share * sea
	weights[K_THUNDER] += share * (1.0 - sea) * thunder
	weights[K_HEAVY] += share * (1.0 - sea) * (1.0 - thunder) * heavy
	weights[K_LIGHT] += share * (1.0 - sea) * (1.0 - thunder) * (1.0 - heavy)


func _frozen(share: float) -> void:
	if share <= 0.0:
		return
	var hb: float = BAND * 0.5
	var bliz: float = smoothstep(BLIZZARD_W - hb, BLIZZARD_W + hb, at[SH_WIND]) \
		* smoothstep(BLIZZARD_S - hb, BLIZZARD_S + hb, s)
	weights[K_BLIZZARD] += share * bliz
	weights[K_SNOW] += share * (1.0 - bliz)


func _dust(share: float, charge: float) -> void:
	if share <= 0.0:
		return
	var hb: float = BAND * 0.5
	var sand: float = maxf(smoothstep(SAND_CHARGE - hb, SAND_CHARGE + hb, charge * s),
		smoothstep(SAND_W - hb, SAND_W + hb, at[SH_WIND]) * smoothstep(SAND_S - hb, SAND_S + hb, s))
	weights[K_SAND] += share * sand
	weights[haze] += share * (1.0 - sand)


#Kind of a lone storm of core at strength st and charge over img px p: its eye kind.
func kind_at(p: Vector2, core: int, st: float, charge: float) -> StringName:
	sample(p)
	begin()
	add(core, st, st, charge, 0.0)
	resolve()
	return top_kind() if st > 0.0 else kinds[core] if core >= 0 else &""
