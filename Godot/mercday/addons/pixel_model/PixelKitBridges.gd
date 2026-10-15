@tool
class_name PixelKitBridges extends RefCounted

#One unique mesh per bridge (MC:1109-1137): deck slab, parapets, arch band, piers and torch bodies. Local frame: +x along the
#axis, +z across, y 0 = deck_y, origin at the deck midpoint. Torch flames come from fire_sources_bridges, never from the mesh.

const BW: float = 3.2
const PAR_H: float = 1.4
const PAR_W: float = 0.7
const SLAB: float = 1.0
const PIER_W: float = 0.6
const TORCH_UP: float = 2.2
const FLAME_UP: float = 3.6
const STN: Color = Color(0.6118, 0.5725, 0.5255)
const CAP: Color = Color(0.8392, 0.8039, 0.749)
const PIERC: Color = Color(0.5216, 0.4824, 0.4392)
const IRON: Color = Color(0.2275, 0.2039, 0.1882)
const UNDER: float = 0.55
const SIDE_P: float = 0.82
const SIDE_N: float = 0.7
static var _atlas: PixelAtlas = null


static func build(rec: Dictionary) -> ArrayMesh:
	if _atlas == null:
		_atlas = PixelAtlas.load_default()
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(_atlas)
	var n: int = int(rec["n"])
	for i: int in n - 1:
		_segment(b, rec, i)
	var arch: Array = rec["arch"]
	if int(arch[1]) - int(arch[0]) >= 2:
		_arch(b, rec, int(arch[0]), int(arch[1]))
	if not bool(rec.get("no_fire", false)):
		var pos: PackedFloat32Array = BridgeFit.torch_pos(rec)
		for a: float in pos:
			for sg: int in [-1, 1]:
				_torch(b, _x(rec, a), _hump(rec, a), sg * (BW - PAR_W / 2.0))
	return b.commit()


#Torch flame anchors (pillar top + 3.6), local: x along, y above deck_y, z across; pillar order -1 then +1 per position.
static func torch_offsets(rec: Dictionary) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if bool(rec.get("no_fire", false)):
		return out
	for a: float in BridgeFit.torch_pos(rec):
		for sg: int in [-1, 1]:
			out.append(Vector3(_x(rec, a), _hump(rec, a) + PAR_H + TORCH_UP + FLAME_UP, sg * (BW - PAR_W / 2.0)))
	return out


static func _x(rec: Dictionary, a: float) -> float:
	return (a / float(int(rec["n"]) - 1) - 0.5) * float(rec["len"])


static func _hump(rec: Dictionary, a: float) -> float:
	return float(rec["hump_max"]) * sin(PI * clampf(a / float(int(rec["n"]) - 1), 0.0, 1.0))


static func _c(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, 1.0)


static func _q(b: PixelMeshBuilder, p: Array[Vector3], face: int, tint: Color) -> void:
	b.quad(p, face, {}, tint, true, Rect2i())


#Top-facing quad: x xa to xb, heights ya and yb, z za < zb.
static func _flat(b: PixelMeshBuilder, xa: float, xb: float, ya: float, yb: float, za: float, zb: float, tint: Color) -> void:
	_q(b, PixelPrim.quad4(Vector3(xa, ya, za), Vector3(xa, ya, zb), Vector3(xb, yb, za), Vector3(xb, yb, zb)), 0, tint)


#Vertical quad at z facing sf (+1 toward +z, -1 toward -z): top and bottom heights at xa and at xb.
static func _wall(b: PixelMeshBuilder, xa: float, xb: float, ta: float, ba: float, tb: float, bb: float, z: float, sf: int,
		tint: Color) -> void:
	var p: Array[Vector3] = PixelPrim.quad4(Vector3(xa, ta, z), Vector3(xa, ba, z), Vector3(xb, tb, z), Vector3(xb, bb, z))
	if sf < 0:
		p = PixelPrim.quad4(Vector3(xb, tb, z), Vector3(xb, bb, z), Vector3(xa, ta, z), Vector3(xa, ba, z))
	_q(b, p, 1, tint)


static func _box(b: PixelMeshBuilder, cx: float, cz: float, hx: float, hz: float, y0: float, y1: float, top: Color,
		side: Color) -> void:
	var x0: float = cx - hx
	var x1: float = cx + hx
	var z0: float = cz - hz
	var z1: float = cz + hz
	_flat(b, x0, x1, y1, y1, z0, z1, top)
	_wall(b, x0, x1, y1, y0, y1, y0, z1, 1, side)
	_wall(b, x0, x1, y1, y0, y1, y0, z0, -1, side)
	_q(b, PixelPrim.quad4(Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0)), 3, side)
	_q(b, PixelPrim.quad4(Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1)), 2, side)


static func _segment(b: PixelMeshBuilder, rec: Dictionary, i: int) -> void:
	var xa: float = _x(rec, float(i))
	var xb: float = _x(rec, float(i + 1))
	var ya: float = _hump(rec, float(i))
	var yb: float = _hump(rec, float(i + 1))
	var dc: Color = _c(STN, 0.92 + 0.12 * _hsh(i))
	_flat(b, xa, xb, ya, yb, -BW, BW, dc)
	_wall(b, xa, xb, ya, ya - SLAB, yb, yb - SLAB, BW, 1, _c(dc, SIDE_P))
	_wall(b, xa, xb, ya, ya - SLAB, yb, yb - SLAB, -BW, -1, _c(dc, SIDE_N))
	_q(b, PixelPrim.quad4(Vector3(xa, ya - SLAB, BW), Vector3(xa, ya - SLAB, -BW), Vector3(xb, yb - SLAB, BW),
		Vector3(xb, yb - SLAB, -BW)), 1, _c(dc, UNDER))
	for sg: int in [-1, 1]:
		var zi: float = sg * (BW - PAR_W)
		var zo: float = sg * (BW + 0.05)
		_flat(b, xa, xb, ya + PAR_H, yb + PAR_H, minf(zi, zo), maxf(zi, zo), CAP)
		_wall(b, xa, xb, ya + PAR_H, ya, yb + PAR_H, yb, zi, -sg, _c(CAP, SIDE_N))
		_wall(b, xa, xb, ya + PAR_H, ya, yb + PAR_H, yb, zo, sg, _c(CAP, SIDE_P))


static func _hsh(i: int) -> float:
	var h: int = (i * 2654435761) & 0xFFFFFFFF
	h ^= h >> 15
	return float(h % 1000) / 1000.0


static func _arch(b: PixelMeshBuilder, rec: Dictionary, s: int, e: int) -> void:
	var lr: float = float(e - s)
	var nm: int = maxi(0, floori((lr - 2.0 * BridgeFit.END_W) / BridgeFit.MID_W + 0.5))
	var ew: float = BridgeFit.END_W if nm > 0 else lr / 2.0
	var mw: float = (lr - 2.0 * BridgeFit.END_W) / float(nm) if nm > 0 else 0.0
	var uh: float = float(b.rect_for({"id": &"ubridge_mid"}).size.y) / cos(deg_to_rad(55.0))
	_piece(b, rec, float(s), float(s) + ew, &"ubridge_end", false, uh)
	for k: int in nm:
		_piece(b, rec, float(s) + ew + k * mw, float(s) + ew + (k + 1) * mw, &"ubridge_mid", false, uh)
	_piece(b, rec, float(e) - ew, float(e), &"ubridge_end", true, uh)
	var gc: Array = rec["gc"]
	for k: int in (nm + 1 if nm > 0 else 0):
		var a: float = float(s) + ew + k * mw
		var yt: float = _hump(rec, a) + PAR_H - uh + 0.2
		var g: float = MapSpace.level_to_y(maxi(0, int(gc[mini(int(rec["n"]) - 2, floori(a))]))) - float(rec["deck_y"]) \
			- MapConst.TERRACE * MapConst.HEIGHT_SCALE
		if yt > g:
			_box(b, _x(rec, a), 0.0, PIER_W, BW * 0.8, g, yt, PIERC, PIERC)


static func _piece(b: PixelMeshBuilder, rec: Dictionary, a0: float, a1: float, id: StringName, mirror: bool, uh: float) -> void:
	var r: Rect2i = b.rect_for({"id": id})
	var wq: float = float(r.size.x)
	var u0: Vector2 = Vector2.ZERO
	if mirror:
		wq = -wq
		u0 = Vector2(float(r.size.x), 0.0)
	var xa: float = _x(rec, a0)
	var xb: float = _x(rec, a1)
	var ya: float = _hump(rec, a0) + PAR_H
	var yb: float = _hump(rec, a1) + PAR_H
	for sg: int in [-1, 1]:
		var z: float = sg * (BW + 0.06)
		var p: Array[Vector3] = PixelPrim.quad4(Vector3(xa, ya, z), Vector3(xa, ya - uh, z), Vector3(xb, yb, z),
			Vector3(xb, yb - uh, z))
		if sg < 0:
			p = PixelPrim.quad4(Vector3(xb, yb, z), Vector3(xb, yb - uh, z), Vector3(xa, ya, z), Vector3(xa, ya - uh, z))
		b.emit_quad(p, 1, r, Color.WHITE, wq, float(r.size.y), u0)


static func _torch(b: PixelMeshBuilder, x: float, yd: float, z: float) -> void:
	var yt: float = yd + PAR_H + TORCH_UP
	_box(b, x, z, 0.6, 0.6, yd, yt, CAP, STN)
	_box(b, x, z, 0.75, 0.75, yt, yt + 0.3, CAP, CAP)
	_box(b, x, z, 0.4, 0.4, yt + 0.3, yt + 0.75, IRON, IRON)
