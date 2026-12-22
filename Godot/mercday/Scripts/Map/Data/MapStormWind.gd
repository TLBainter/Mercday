class_name MapStormWind extends RefCounted
#Surface wind over a MapWeatherSim: the climate wind (prevailing heading, meander and slope deflection, scaled by the row
#Wind roughness) plus each storm's circulation within REACH radii, scaled by the same roughness. A spinning core turns
#counterclockwise and INFLOW_RAD inward, with tangential speed V * d / r inside r and V * (r / d)^1.5 outside, faded to 0
#from FADE_FROM to REACH radii, where V = CORE_SPEED * intensity * core Wind Gain. A dust core does not spin; it blows
#outward inside r. Storms are bucketed by BUCKET_PX squares of their reach, so a query reads only the storms near it.

const REACH: float = 3.0
const FADE_FROM: float = 2.5
const CORE_SPEED: float = 0.6
const INFLOW_RAD: float = deg_to_rad(25.0)
const DUST_GROUP: StringName = &"dust"
const DUST_OUTFLOW: float = 4.0
const BUCKET_PX: float = 256.0

var sim: MapWeatherSim
var _key: Vector3i = Vector3i(-1, -1, -1)
var _n: int = 0
var _cx: PackedFloat32Array = PackedFloat32Array()
var _cy: PackedFloat32Array = PackedFloat32Array()
var _r: PackedFloat32Array = PackedFloat32Array()
var _reach2: PackedFloat32Array = PackedFloat32Array()
var _i: PackedFloat32Array = PackedFloat32Array()
var _v: PackedFloat32Array = PackedFloat32Array()
var _dust: PackedByteArray = PackedByteArray()
var _bw: int = 0
var _bh: int = 0
#Per bucket, row-major: indices of the storms whose reach box covers it.
var _buckets: Array[PackedInt32Array] = []


static func create(at_sim: MapWeatherSim) -> MapStormWind:
	var out: MapStormWind = MapStormWind.new()
	out.sim = at_sim
	return out


#Wind under img px p at minute as heading times strength; minute below 0 reads the current step.
func wind_at(p: Vector2, at_minute: int = -1) -> Vector2:
	_refresh(at_minute)
	var c: int = sim.climate.cell_at(p)
	return sim.climate.wind_lerp(p) + storms_at(p) * sim.climate.roughness(c)


#Sum of the storm circulations at p for the minute of the last wind_at or refresh call, before roughness.
func storms_at(p: Vector2) -> Vector2:
	var out: Vector2 = Vector2.ZERO
	for k: int in _buckets[_bucket(p)]:
		var dx: float = p.x - _cx[k]
		var dy: float = p.y - _cy[k]
		var d2: float = dx * dx + dy * dy
		if d2 >= _reach2[k] or d2 < 0.0001:
			continue
		var d: float = sqrt(d2)
		var r: float = _r[k]
		var out_hat: Vector2 = Vector2(dx / d, dy / d)
		if _dust[k] == 1:
			var u: float = d / r
			if u < 1.0:
				out += out_hat * (_v[k] * DUST_OUTFLOW * u * (1.0 - u))
			continue
		var speed: float = _v[k] * d / r
		if d >= r:
			speed = _v[k] * pow(r / d, 1.5) * smoothstep(REACH * r, FADE_FROM * r, d)
		out += out_hat.rotated(-(PI * 0.5 + INFLOW_RAD)) * speed
	return out


#Strongest storm reach at p: the eye profile (MapWeatherSim.profile) of the round distance in radii times intensity
#over all systems, 0 in open air.
func local_strength(p: Vector2, at_minute: int = -1) -> float:
	_refresh(at_minute)
	var best: float = 0.0
	for k: int in _n:
		var f: float = MapWeatherSim.profile(Vector2(p.x - _cx[k], p.y - _cy[k]).length() / _r[k])
		best = maxf(best, f * _i[k])
	return best


#Drops the cached storm list; call after editing systems in place within a step.
func invalidate() -> void:
	_key = Vector3i(-1, -1, -1)


func _bucket(p: Vector2) -> int:
	return clampi(floori(p.y / BUCKET_PX), 0, _bh - 1) * _bw + clampi(floori(p.x / BUCKET_PX), 0, _bw - 1)


func _refresh(at_minute: int) -> void:
	var key: Vector3i = Vector3i(sim.step, at_minute, sim.systems.size())
	if key == _key:
		return
	_key = key
	_n = sim.systems.size()
	_cx.resize(_n)
	_cy.resize(_n)
	_r.resize(_n)
	_reach2.resize(_n)
	_i.resize(_n)
	_v.resize(_n)
	_dust.resize(_n)
	_bw = maxi(1, ceili(sim.climate.w * MapClimate.CELL_PX / BUCKET_PX))
	_bh = maxi(1, ceili(sim.climate.h * MapClimate.CELL_PX / BUCKET_PX))
	if _buckets.size() != _bw * _bh:
		_buckets.resize(_bw * _bh)
	for b: int in _buckets.size():
		_buckets[b] = PackedInt32Array()
	for k: int in _n:
		var s: Dictionary = sim.systems[k]
		var at: Vector2 = sim.centre_at(s, at_minute)
		var core: StringName = StringName(s.get("core", s["kind"]))
		var r: float = maxf(sim.r_at(s, at_minute), 1.0)
		var i: float = sim.i_at(s, at_minute)
		_cx[k] = at.x
		_cy[k] = at.y
		_r[k] = r
		_reach2[k] = r * r * REACH * REACH
		_i[k] = i
		_v[k] = CORE_SPEED * i * sim.systems_table.wind_gain(core)
		_dust[k] = int(sim.systems_table.group_of(core) == DUST_GROUP)
		if _v[k] > 0.0:
			_add_to_buckets(k, at, r * REACH)


func _add_to_buckets(k: int, at: Vector2, reach: float) -> void:
	var x0: int = clampi(floori((at.x - reach) / BUCKET_PX), 0, _bw - 1)
	var x1: int = clampi(floori((at.x + reach) / BUCKET_PX), 0, _bw - 1)
	var y0: int = clampi(floori((at.y - reach) / BUCKET_PX), 0, _bh - 1)
	var y1: int = clampi(floori((at.y + reach) / BUCKET_PX), 0, _bh - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var list: PackedInt32Array = _buckets[y * _bw + x]
			list.append(k)
			_buckets[y * _bw + x] = list
