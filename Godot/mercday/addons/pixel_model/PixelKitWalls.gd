@tool
class_name PixelKitWalls extends RefCounted

#Great wall and palisade part builders. Never registered in PixelKitBuilder; no kit files.
#Callers are WallMesh and BakePalisades. The brazier flame is dropped; its fire row comes from BakeWalls.

const IDS: PackedStringArray = ["gw_brazier", "gw_butt", "gw_door", "gw_grate", "gw_merlon", "gw_seg", "gw_tower",
	"pal_1", "pal_2", "pal_3", "pal_4", "pal_5", "pal_gate_x", "pal_gate_xR", "pal_gate_z", "pal_gate_zR", "pal_gpost"]
const TEXTURES: PackedStringArray = ["bark_g", "coals", "pal_gate_L", "pal_gate_R", "plain_white", "plank_v", "stone_tile"]
const SURF_ROOM: int = 1024
const ST: String = "stone_tile"
const PW: String = "plain_white"
const BK: String = "bark_g"
const FOOT: Dictionary = {
	"gw_seg": Vector2(4, 4), "gw_merlon": Vector2(1.3, 1.3), "gw_butt": Vector2(2.6, 2.6), "gw_tower": Vector2(11, 11),
	"gw_brazier": Vector2(11, 11), "gw_door": Vector2(3.6, 0.6), "gw_grate": Vector2(4, 0.6),
	"pal_1": Vector2(1.2, 1.2), "pal_2": Vector2(1.2, 1.2), "pal_3": Vector2(1.2, 1.2), "pal_4": Vector2(1.2, 1.2),
	"pal_5": Vector2(1.2, 1.2), "pal_gpost": Vector2(1.6, 1.6), "pal_gate_x": Vector2(4, 0.8), "pal_gate_xR": Vector2(4, 0.8),
	"pal_gate_z": Vector2(0.8, 4), "pal_gate_zR": Vector2(0.8, 4),
}

static var _cache: Dictionary = {}


static func ids() -> PackedStringArray:
	return IDS.duplicate()


static func footprint(id: String) -> Vector2:
	var f: Vector2 = FOOT.get(id, Vector2.ZERO)
	return f


static func parts(id: String) -> Array[PixelPart]:
	var out: Array[PixelPart] = []
	for p: PixelPart in _kit(id):
		out.append(p.duplicate(true) as PixelPart)
	return out


#Centre x, z and base y at (at.x, at.z, at.y + lift x KY) in world units; fx scales the footprint along its long axis.
static func emit(b: PixelMeshBuilder, id: String, at: Vector3, fy: float, lift: float = 0.0, tilt: float = 0.0,
		pitch: float = 0.0, fx: float = 1.0) -> int:
	var src: Array[PixelPart] = _kit(id)
	if src.is_empty():
		return 0
	var foot: Vector2 = footprint(id)
	var zg: bool = id == "pal_gate_z" or id == "pal_gate_zR"
	var sx: float = 1.0 if zg else fx
	var sz: float = fx if zg else 1.0
	return _put(b, src, foot.x * sx, foot.y * sz, Vector2(sx, sz), at, fy, lift, tilt, pitch, at.y)


#A single box centred on centre (world), size in world units; used for palisade lintels. ground is the world y the
#box leans from; INF keeps it upright.
static func emit_box(b: PixelMeshBuilder, centre: Vector3, size: Vector3, tex: String, tint: Color,
		ground: float = INF) -> int:
	var w: float = size.x / PixelPrim.K
	var d: float = size.z / PixelPrim.K
	var p: PixelPart = _b(w / 2.0, d / 2.0, 0.0, w, d, size.y / PixelPrim.KY, tex, "#" + tint.to_html(false))
	return _put(b, [p], w, d, Vector2.ONE, Vector3(centre.x, centre.y - size.y / 2.0, centre.z), 1.0, 0.0, 0.0, 0.0,
		ground)


static func new_builder() -> PixelMeshBuilder:
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(PixelAtlas.shared())
	return b


static func flush(b: PixelMeshBuilder, out: ArrayMesh) -> void:
	if b.vertex_count() > 0:
		var m: ArrayMesh = b.commit()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(0), [], {}, PixelMeshBuilder.FORMAT)
		b.begin(b.atlas)


static func ensure_room(b: PixelMeshBuilder, out: ArrayMesh) -> void:
	if b.vertex_count() > MapConst.STRUCT_CHUNK_VERTS - SURF_ROOM:
		flush(b, out)


static func _put(b: PixelMeshBuilder, src: Array, w: float, d: float, s: Vector2, at: Vector3, fy: float, lift: float,
		tilt: float, pitch: float, ground: float) -> int:
	b.h_ground = ground
	var ox: float = at.x / PixelPrim.K
	var oz: float = at.z / PixelPrim.K
	var oy: float = at.y / PixelPrim.KY + lift
	var n0: int = b.vertex_count()
	var q: PixelPart = PixelPart.new()
	if tilt != 0.0 or pitch != 0.0:
		q.tilt = tilt
		q.pitch = pitch
		q.pivot = Vector3(w / 2.0 + ox, oy, -oz)
		q.has_pivot = true
	for p: PixelPart in src:
		q.kind = p.kind
		q.x = p.x * s.x + ox
		q.z = p.z * s.y - d / 2.0 - oz
		q.y = p.y * fy + oy
		q.w = p.w * s.x
		q.d = p.d * s.y
		q.h = p.h * fy
		q.tint_color = p.tint_color
		q.tex = p.tex
		b.prim_of(q.kind).emit(q, w, b)
	b.set_rot(0.0, 0.0, Vector3.ZERO)
	b.h_ground = INF
	return b.vertex_count() - n0


static func _kit(id: String) -> Array[PixelPart]:
	if not _cache.has(id):
		_cache[id] = _make(id)
	return _cache[id]


static func _b(x: float, z: float, y: float, w: float, d: float, h: float, t: String, c: String, top: String = "") -> PixelPart:
	return PixelKitHelpers.tb(x, z, y, w, d, h, t, c, top if top != "" else t)


static func _py(x: float, z: float, y: float, w: float, d: float, h: float, c: String) -> PixelPart:
	return PixelKitHelpers.py(x, z, y, w, d, h, BK, c)


static func _make(id: String) -> Array[PixelPart]:
	var o: Array[PixelPart] = []
	match id:
		"gw_seg":
			o = [_b(2, 2, 0, 4.6, 4.6, 3, ST, "#6e6250"), _b(2, 2, 3, 4.1, 4.1, 12, ST, "#a8987a"),
				_b(2, 2, 15, 4.35, 4.35, 1, PW, "#6a5e4c"), _b(2, 2, 16, 3.8, 3.8, 14, ST, "#b8a98a"),
				_b(2, 2, 30, 4.1, 4.1, 1, PW, "#d8ccb0")]
		"gw_merlon":
			o = [_b(0.65, 0.65, 0, 1.3, 1.3, 2.6, ST, "#cdbf9f")]
		"gw_butt":
			o = [_b(1.3, 1.3, 0, 2.6, 2.6, 10, ST, "#948e82"), _b(1.3, 1.3, 10, 2, 2, 9, ST, "#9c968a"),
				_b(1.3, 1.3, 19, 1.3, 1.3, 6, ST, "#a49e92")]
		"gw_tower":
			var m: String = "#dccfae"
			o = [_b(5.5, 5.5, 0, 11.6, 11.6, 5, ST, "#8e8778"), _b(5.5, 5.5, 5, 10.6, 10.6, 18, ST, "#cbb994"),
				_b(5.5, 5.5, 23, 10.9, 10.9, 1, PW, "#857e70"), _b(5.5, 5.5, 24, 10.2, 10.2, 19, ST, "#cbb994"),
				_b(5.5, 5.5, 43, 11.6, 11.6, 1.6, PW, "#8a8374")]
			for i: int in 5:
				var u: float = 0.8 + float(i) * 2.48
				o.append_array([_b(u, 0.8, 44.6, 1.4, 1.4, 2.8, ST, m), _b(u, 10.2, 44.6, 1.4, 1.4, 2.8, ST, m)])
				if i > 0 and i < 4:
					o.append_array([_b(0.8, u, 44.6, 1.4, 1.4, 2.8, ST, m), _b(10.2, u, 44.6, 1.4, 1.4, 2.8, ST, m)])
			for y: float in [12.0, 32.0]:
				o.append_array([_b(3.6, 10.85, y, 0.6, 0.2, 3, PW, "#1e1a16"), _b(7.4, 10.85, y, 0.6, 0.2, 3, PW, "#1e1a16"),
					_b(10.85, 5.5, y, 0.2, 0.6, 3, PW, "#1e1a16"), _b(0.15, 5.5, y, 0.2, 0.6, 3, PW, "#1e1a16")])
		"gw_brazier":
			for c: Array in [[3.6, 3.6], [7.4, 3.6], [3.6, 7.4], [7.4, 7.4]]:
				o.append(_b(c[0], c[1], 0, 0.5, 0.5, 2, PW, "#2e2a28"))
			o.append_array([_b(5.5, 5.5, 1.8, 4.8, 4.8, 1.3, PW, "#3a3430"), _b(5.5, 5.5, 3.1, 5.2, 5.2, 0.3, PW, "#4a423c"),
				_b(5.5, 5.5, 3.1, 4.2, 4.2, 0.35, "coals", "")])
			for c: Array in [[4.4, 4.6, 0.9], [6.4, 4.8, 1.1], [5.2, 6.4, 1.0], [6.6, 6.5, 0.8], [4.3, 6.2, 0.7], [5.6, 5.4, 1.2]]:
				o.append(_b(c[0], c[1], 3.35, c[2], c[2], float(c[2]) * 0.55, "coals", ""))
		"gw_door":
			o = [_b(1.8, 0.2, 0, 3.6, 0.4, 8.2, ST, "#7a7468"), _b(1.8, 0.45, 0, 2.6, 0.3, 6.6, "plank_v", "#6a4a2e", PW),
				_b(1.8, 0.45, 6.6, 1.6, 0.3, 0.7, "plank_v", "#5e4228", PW), _b(1.8, 0.55, 3.2, 2.6, 0.12, 0.3, PW, "#2a2420")]
		"gw_grate":
			for x: float in [0.4, 1.2, 2.0, 2.8, 3.6]:
				o.append(_b(x, 0.3, 0, 0.3, 0.3, 10, PW, "#3a3632"))
			o.append_array([_b(2, 0.3, 4, 4, 0.3, 0.35, PW, "#3a3632"), _b(2, 0.3, 8, 4, 0.3, 0.35, PW, "#3a3632")])
		"pal_1":
			o = [_b(0.6, 0.6, 0, 1, 1, 9, BK, "#7a5a3a"), _py(0.6, 0.6, 9, 1, 1, 1.4, "#6a4a2e")]
		"pal_2":
			o = [_b(0.6, 0.6, 0, 0.8, 0.8, 9.6, BK, "#6e5234"), _py(0.6, 0.6, 9.6, 0.8, 0.8, 1.6, "#5e4428")]
		"pal_3":
			o = [_b(0.35, 0.6, 0, 0.55, 0.9, 8.6, BK, "#7e5e3c"), _b(0.85, 0.6, 0, 0.55, 0.9, 9.4, BK, "#745436"),
				_py(0.35, 0.6, 8.6, 0.55, 0.9, 1, "#6a4a2e"), _py(0.85, 0.6, 9.4, 0.55, 0.9, 1.1, "#6a4a2e")]
		"pal_4":
			o = [_b(0.6, 0.6, 0, 1, 1, 9.2, BK, "#82603c"), _py(0.6, 0.6, 9.2, 1, 1, 1.3, "#6a4a2e"),
				_b(0.6, 0.6, 6.8, 1.12, 1.12, 0.4, PW, "#3a2a1e"), _b(0.6, 0.6, 2.4, 1.12, 1.12, 0.35, PW, "#3a2a1e")]
		"pal_5":
			o = [_b(0.6, 0.6, 0, 1, 1, 8.2, BK, "#6a4e32"), _b(0.4, 0.6, 8.2, 0.5, 1, 1.4, BK, "#6a4e32"),
				_b(0.85, 0.5, 8.2, 0.4, 0.8, 0.6, BK, "#5e442a")]
		"pal_gpost":
			o = [_b(0.8, 0.8, 0, 1.5, 1.5, 11, BK, "#5e4428"), _py(0.8, 0.8, 11, 1.5, 1.5, 1.6, "#4e3820"),
				_b(0.8, 0.8, 7.6, 1.62, 1.62, 0.45, PW, "#2e2620"), _b(0.8, 0.8, 2.2, 1.62, 1.62, 0.45, PW, "#2e2620")]
		"pal_gate_x", "pal_gate_xR", "pal_gate_z", "pal_gate_zR":
			var alx: bool = id.begins_with("pal_gate_x")
			o = [_b(2.0 if alx else 0.4, 0.4 if alx else 2.0, 0, 4.0 if alx else 0.8, 0.8 if alx else 4.0, 8.5,
				"pal_gate_R" if id.ends_with("R") else "pal_gate_L", "#b08a5c")]
	return o
