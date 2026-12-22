@tool
class_name PixelKitSkyCity extends RefCounted

#The lm_sky_city landmark: a purple-black crystal mass sunk in a dark impact bowl, torn city blocks jutting
#from its flanks and a ring of ruined buildings round its foot. z = 0 is the front (south) edge.

const W: float = 44.0
const D: float = 44.0
const CX: float = 22.0
const CZ: float = 23.0
const R: float = 15.0
const SCALE: float = 1.5
#Depth in kit units of the crystal ball below the base level, before SCALE.
const BURY: float = 7.8
const CRYS: PackedStringArray = ["#2e2044", "#4e3070", "#5e3c88", "#2c1c3c", "#7650a8", "#44285e"]
const STONE: PackedStringArray = ["#2e2a2c", "#383234", "#423a38", "#2a2426"]
const RUINS: PackedStringArray = ["cy_s02", "cy_b04", "cy_s07", "cy_b11", "cy_s05", "cy_b17", "cy_s12", "cy_b08",
	"cy_s09", "cy_b21", "cy_s14", "cy_b02"]


static func build(id: String) -> PixelModel:
	var o: Array[PixelPart] = []
	for p: PixelPart in parts():
		o.append(_xform(p, SCALE, 0.0, 0.0, 0.0, 0.0))
	return PixelKitCores.finish(id, W * SCALE, D * SCALE, o)


static func parts() -> Array[PixelPart]:
	var o: Array[PixelPart] = []
	o.append(PixelKitCores.cyl(CX, CZ, -1.6, W - 2.0, 2.0, "rock_g", "#262124"))
	o.append(PixelKitCores.cyl(CX, CZ, -1.2, 2.0 * R + 6.0, 2.0, "rock_g", "#1e1a1e"))
	_rim(o)
	_mass(o)
	_spikes(o)
	_blocks(o)
	_ruins(o)
	for k: int in 6:
		var a: float = TAU * (k + 0.3) / 6.0
		o.append_array(PixelKitRuins.deb(CX + cos(a) * (R + 4.0), CZ + sin(a) * (R + 3.0), 5, 5.0, 40 + k * 11))
	return o


#Upturned ground slabs leaning out from the mass.
static func _rim(o: Array[PixelPart]) -> void:
	for k: int in 16:
		var a: float = TAU * k / 16.0 + PixelKitRuins.n(k, 3) * 0.3
		var rr: float = R + 1.0 + PixelKitRuins.n(k, 5) * 1.2
		var x: float = CX + cos(a) * rr
		var z: float = CZ + sin(a) * rr
		var h: float = 2.5 + PixelKitRuins.n(k, 7) * 3.0
		var p: PixelPart = PixelKitHelpers.rk(x, z, 0.0, 4.5 + PixelKitRuins.n(k, 9) * 2.5, 2.2, h,
			STONE[k % STONE.size()])
		_aim(p, a, 0.5 + PixelKitRuins.n(k, 11) * 0.3, Vector3(x, 0.0, z))
		o.append(p)


#The crystal ball: a sunken sphere cap with a cluster of tall shards on top.
static func _mass(o: Array[PixelPart]) -> void:
	var prof: PackedVector2Array = PackedVector2Array()
	var lo: float = sin(deg_to_rad(-30.0))
	for k: int in 9:
		var lat: float = deg_to_rad(lerpf(-30.0, 88.0, k / 8.0))
		prof.append(Vector2((sin(lat) - lo) / (1.0 - lo), cos(lat)))
	var h: float = R * (1.0 - lo) * 1.1
	o.append(PixelKitCores.lathe(CX, CZ, -BURY, 2.0 * R, h, prof, "rock_g", CRYS[0]))
	var top: float = h - BURY - 0.4
	for r: Array in [[0.0, 0.0, 0.0, 4.2, 16.0, 1], [2.6, -1.4, 0.35, 3.0, 12.0, 4], [-2.8, 1.2, 0.4, 3.2, 11.0, 2],
			[1.0, 2.8, 0.45, 2.6, 9.0, 3], [-1.6, -2.6, 0.5, 2.4, 8.0, 5]]:
		var x: float = CX + r[0]
		var z: float = CZ + r[1]
		var p: PixelPart = PixelKitHelpers.py(x, z, top - 2.0, r[3], r[3], r[4] + 2.0, "rock_g", CRYS[int(r[5])])
		_aim(p, atan2(float(r[1]), float(r[0])), r[2], Vector3(x, top - 2.0, z))
		o.append(p)


#Crystal shards on the flanks pointing out along the surface normal.
static func _spikes(o: Array[PixelPart]) -> void:
	var i: int = 0
	for band: Array in [[8.0, 11, 0.0], [32.0, 9, 0.5], [56.0, 7, 0.2]]:
		var lat: float = deg_to_rad(band[0])
		for k: int in int(band[1]):
			i += 1
			var a: float = TAU * (k + float(band[2])) / float(band[1]) + PixelKitRuins.n(i, 13) * 0.25
			var x: float = CX + cos(a) * R * cos(lat) * 0.92
			var z: float = CZ + sin(a) * R * cos(lat) * 0.92
			var y: float = R * 1.1 * sin(lat) - 1.0
			var sl: float = 4.0 + PixelKitRuins.n(i, 17) * 6.0
			var wd: float = 1.6 + PixelKitRuins.n(i, 19) * 1.8
			var p: PixelPart = PixelKitHelpers.py(x, z, y, wd, wd, sl, "rock_g", CRYS[(i * 5) % CRYS.size()])
			_aim(p, a, PI / 2.0 - lat - 0.15, Vector3(x, y, z))
			o.append(p)


#Torn city blocks fused into the mass, leaning outward with a broken cap on each.
static func _blocks(o: Array[PixelPart]) -> void:
	var i: int = 0
	for r: Array in [[0.55, 18.0, "tw", 3.6, 11.0], [1.35, 24.0, "cc", 4.2, 9.0], [2.3, 14.0, "sc", 3.2, 12.0],
			[2.9, 30.0, "tw", 3.0, 8.0], [3.75, 20.0, "cc", 4.0, 10.0], [4.6, 12.0, "sc", 3.4, 9.5],
			[5.4, 26.0, "tw", 3.8, 10.0]]:
		i += 1
		var a: float = r[0]
		var lat: float = deg_to_rad(r[1])
		var x: float = CX + cos(a) * R * cos(lat) * 0.85
		var z: float = CZ + sin(a) * R * cos(lat) * 0.85
		var y: float = R * 1.1 * sin(lat) - 2.0
		var w: float = r[3]
		var h: float = r[4]
		var piv: Vector3 = Vector3(x, y, z)
		var cap: float = 1.5 + PixelKitRuins.n(i, 23) * 2.0
		var ps: Array[PixelPart] = [PixelKitHelpers.cyf(r[2], x, z, y, w, w * 0.9, h),
			PixelKitHelpers.cyf("sc", x - w * 0.15, z, y + h, w * 0.6, w * 0.7, cap),
			PixelKitHelpers.rk(x, z, y - 1.0, w + 1.6, w + 1.2, 2.4, "#3a2e2a")]
		for p: PixelPart in ps:
			_aim(p, a, PI / 2.0 - lat - 0.55, piv)
		o.append_array(ps)


#Ruined buildings around the foot of the mass, front arc kept low.
static func _ruins(o: Array[PixelPart]) -> void:
	for k: int in RUINS.size():
		var a: float = TAU * (k + 0.5) / RUINS.size()
		var front: bool = sin(a) < -0.4
		var rr: float = R + 4.5 + PixelKitRuins.n(k, 29) * 1.5
		var m: PixelModel = PixelKitRuins.build(StringName(RUINS[k]))
		if m == null:
			continue
		var s: float = 0.45 if front else 0.6
		_place(o, m, s, clampf(CX + cos(a) * rr, 5.0, W - 5.0), clampf(CZ + sin(a) * rr, 5.0, D - 5.0))


#Scale model m by s and centre it on (cx, cz).
static func _place(o: Array[PixelPart], m: PixelModel, s: float, cx: float, cz: float) -> void:
	for src: PixelPart in m.parts:
		o.append(_xform(src, s, m.W / 2.0, m.D / 2.0, cx, cz))


#Copy of p scaled by s about (ox, oz) and moved to (cx, cz), pivot included.
static func _xform(src: PixelPart, s: float, ox: float, oz: float, cx: float, cz: float) -> PixelPart:
	var p: PixelPart = src.duplicate() as PixelPart
	p.x = (p.x - ox) * s + cx
	p.z = (p.z - oz) * s + cz
	p.y *= s
	p.w *= s
	p.d *= s
	p.h *= s
	if p.has_pivot:
		p.pivot = Vector3((p.pivot.x - ox) * s + cx, p.pivot.y * s, (p.pivot.z - oz) * s + cz)
	return p


#Lean part p by ang from upright toward compass angle a (x = cos a, z = sin a) about piv.
static func _aim(p: PixelPart, a: float, ang: float, piv: Vector3) -> void:
	var up: float = cos(ang)
	p.tilt = -atan2(sin(ang) * cos(a), up)
	p.pitch = atan2(sin(ang) * sin(a), up)
	p.pivot = piv
	p.has_pivot = true
