@tool
class_name PixelKitRail extends RefCounted

#Procedural track mesh of one chunk: ballast, deck, ties, rails, buffer stops, then the truss spans it owns.
#One builder and one surface per nation; the nation rides in CUSTOM0 byte 0 and COLOR carries the tint only.

const STEP_PX: int = 3
const BED_H: float = 1.0
const WALL_T: int = 3
const BALLAST_HALF: float = 5.0
const DRAW_NRM_R: int = 2
const TIE_STEP: float = 2.6
const TIE_START: float = 1.3
const TIE_HALF_ALONG: float = 0.7
const TIE_HALF_ACROSS: float = 3.6
const TIE_Y0: float = -0.2
const TIE_H: float = 0.9
const RAIL_OFF: float = 2.4
const RAIL_HALF_W: float = 0.6
const RAIL_Y0: float = 0.9
const RAIL_Y1: float = 1.9
const DECK_EDGE: float = 1.0
const CHORD_IN: float = 4.1
const CHORD_OUT: float = 5.05
const CHORD_LIFT: float = 0.7
const BALLAST: Color = Color("#8a8073")
const DECK: Color = Color("#4a3226")
const RUST: Color = Color("#a85f34")
const TIE_TOP: Color = Color("#8a6240")
const TIE_SIDE: Color = Color("#6e4a2c")
const RAIL_TOP: Color = Color("#d8dbe1")
const RAIL_SIDE: Color = Color("#8e939c")
const STOP_A: Color = Color("#f2efe6")
const STOP_B: Color = Color("#c8302a")
const STOP_A_SIDE: Color = Color("#c8c4bc")
const STOP_B_SIDE: Color = Color("#9a241e")
const POST: Color = Color("#5a4a3a")
const POST_SIDE: Color = Color("#4a3a2a")
const LAMP: Color = Color("#2a2a2e")
const LAMP_SIDE: Color = Color("#1e1e22")
const R_BALLAST: Rect2i = Rect2i(65, 0, 10, 8)
const R_BALLAST_SIDE: Rect2i = Rect2i(191, 0, 8, 4)
const R_RAIL_TOP: Rect2i = Rect2i(257, 0, 1, 4)
const R_RAIL_SIDE: Rect2i = Rect2i(337, 0, 4, 1)
const R_TIE_TOP: Rect2i = Rect2i(90, 0, 2, 8)
const R_TIE_SIDE: Rect2i = Rect2i(318, 0, 8, 1)


#profile = rail_profile lines, lines = rail_lines lines, spans = rail_bridge_list spans; an empty mesh when none.
static func build_chunk(c: Vector2i, profile: Array, lines: Array, spans: Array) -> ArrayMesh:
	var by_id: Dictionary = {}
	for ll: Dictionary in lines:
		by_id[String(ll["id"])] = ll
	var bs: Dictionary = {}
	for lp: Dictionary in profile:
		if by_id.has(String(lp["id"])):
			_line(bs, c, lp, by_id[String(lp["id"])])
	for sp: Dictionary in spans:
		var lp: Dictionary = profile[int(sp["index"])]
		if PixelKitTruss.owner_chunk(sp, lp) == c:
			var runs: Array = sp.get("nations", [])
			if runs.is_empty():
				runs = [{"i0": sp["i0"], "i1": sp["i1"], "nation": sp["nation"]}]
			for run: Dictionary in runs:
				var clip: Vector2 = Vector2(float(run["i0"]), float(run["i1"]))
				PixelKitTruss.add_span(_builder(bs, int(run["nation"])), sp, lp, clip)
	var mesh: ArrayMesh = ArrayMesh.new()
	var nations: Array = bs.keys()
	nations.sort()
	for nat: int in nations:
		var m: ArrayMesh = (bs[nat] as PixelMeshBuilder).commit()
		if m.get_surface_count() > 0:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(0), [], {}, PixelMeshBuilder.FORMAT)
	return mesh


static func frame(pts: PackedFloat32Array, i: int) -> Vector4:
	return PixelKitTruss.frame(pts, i, DRAW_NRM_R)


#Packed copy of the profile fields the mesher reads, so repeated chunk builds skip the Array conversion.
static func pack(profile: Array) -> Array:
	var out: Array = []
	for lp: Dictionary in profile:
		out.append({"id": lp["id"], "pts": PackedFloat32Array(lp["pts"]), "y": PackedFloat32Array(lp["y"])})
	return out


static func _builder(bs: Dictionary, nation: int) -> PixelMeshBuilder:
	if not bs.has(nation):
		var b: PixelMeshBuilder = PixelMeshBuilder.new()
		b.begin(PixelAtlas.shared())
		b.set_tag(nation, 0, 0, 0)
		bs[nation] = b
	return bs[nation]


static func _owns(c: Vector2i, x: float, z: float) -> bool:
	return Vector2i(floori(x / MapConst.CHUNK_PX), floori(z / MapConst.CHUNK_PX)) == c


static func _line(bs: Dictionary, c: Vector2i, lp: Dictionary, ll: Dictionary) -> void:
	var pts: PackedFloat32Array = PackedFloat32Array(lp["pts"])
	var ys: PackedFloat32Array = PackedFloat32Array(lp["y"])
	var pcs: Array = ll["pieces"]
	for pc: Dictionary in pcs:
		var i: int = int(pc["i0"])
		while i < int(pc["i1"]):
			var j: int = mini(i + STEP_PX, int(pc["i1"]))
			if _owns(c, (pts[2 * i] + pts[2 * j]) * 0.5, (pts[2 * i + 1] + pts[2 * j + 1]) * 0.5):
				_step(_builder(bs, int(pc["nation"])), pts, ys, i, j, bool(pc["deck"]))
			i = j
	var n: int = pts.size() >> 1
	var p: int = 0
	var k: int = 0
	while TIE_START + k * TIE_STEP <= n - 1:
		var t: int = roundi(TIE_START + k * TIE_STEP)
		k += 1
		while p < pcs.size() - 1 and t >= int(pcs[p]["i1"]):
			p += 1
		if _owns(c, pts[2 * t], pts[2 * t + 1]):
			_tie(_builder(bs, int(pcs[p]["nation"])), pts, ys, t)
	for ev: Variant in ll["stops"]:
		var e: int = int(ev)
		var end_i: int = 0 if e == 0 else n - 1
		if _owns(c, pts[2 * end_i], pts[2 * end_i + 1]):
			var pc: Dictionary = pcs[0] if e == 0 else pcs[pcs.size() - 1]
			_stop(_builder(bs, int(pc["nation"])), pts, ys, end_i, 1 if e == 0 else n - 2)


static func _off(f: Vector4, across: float, y: float) -> Vector3:
	return MapSpace.img_to_world(Vector2(f.x + f.z * across, f.y + f.w * across), y)


static func _step(b: PixelMeshBuilder, pts: PackedFloat32Array, ys: PackedFloat32Array, i: int, j: int, deck: bool) -> void:
	var fa: Vector4 = frame(pts, i)
	var fb: Vector4 = frame(pts, j)
	var ya: float = ys[i] + BED_H
	var yb: float = ys[j] + BED_H
	var along: float = float(j - i)
	var h: float = MapRng.hh(i >> 1, 7)
	if deck:
		_deck(b, fa, fb, ya, yb, i, h)
	else:
		var fv: float = 0.94 + 0.12 * h
		var top: Array[Vector3] = PixelPrim.quad4(_off(fa, -BALLAST_HALF, ya), _off(fb, -BALLAST_HALF, yb),
			_off(fa, BALLAST_HALF, ya), _off(fb, BALLAST_HALF, yb))
		PixelKitTruss.face(b, top, R_BALLAST, PixelKitTruss.mul(Color.WHITE, fv), BALLAST_HALF * 2.0, along,
			Vector2(0.0, -float(i % 8) - along))
		var drop: float = WALL_T * MapConst.TERRACE * MapConst.HEIGHT_SCALE
		for sg: int in [-1, 1]:
			var s: float = sg * BALLAST_HALF
			var sh: float = PixelKitTruss.shade(fa.z * sg, fa.w * sg)
			var wall: Array[Vector3] = PixelPrim.quad4(_off(fa, s, ya), _off(fa, s, ys[i] - drop), _off(fb, s, yb),
				_off(fb, s, ys[j] - drop))
			PixelKitTruss.face(b, wall, R_BALLAST_SIDE, Color(sh, sh, sh), along, 4.0, Vector2(i % 8, 0.0))
	for sg: int in [-1, 1]:
		var lo: float = sg * RAIL_OFF - RAIL_HALF_W
		var hi: float = sg * RAIL_OFF + RAIL_HALF_W
		var ra: float = ya + RAIL_Y1
		var rb: float = yb + RAIL_Y1
		var rt: Array[Vector3] = PixelPrim.quad4(_off(fa, lo, ra), _off(fb, lo, rb), _off(fa, hi, ra), _off(fb, hi, rb))
		PixelKitTruss.face(b, rt, R_RAIL_TOP, Color.WHITE, 1.0, along, Vector2(0.0, -float(i % 4) - along))
		for s2: int in [-1, 1]:
			var o: float = lo if s2 < 0 else hi
			var sh: float = PixelKitTruss.shade(fa.z * s2, fa.w * s2) / 0.62
			var rs: Array[Vector3] = PixelPrim.quad4(_off(fa, o, ra), _off(fa, o, ya + RAIL_Y0), _off(fb, o, rb),
				_off(fb, o, yb + RAIL_Y0))
			PixelKitTruss.face(b, rs, R_RAIL_SIDE, PixelKitTruss.mul(Color.WHITE, sh), along, 1.0, Vector2(i % 4, 0.0))


static func _deck(b: PixelMeshBuilder, fa: Vector4, fb: Vector4, ya: float, yb: float, i: int, h: float) -> void:
	var bc: Color = PixelKitTruss.mul(DECK, 0.9 + 0.18 * h)
	var top: Array[Vector3] = PixelPrim.quad4(_off(fa, -BALLAST_HALF, ya), _off(fb, -BALLAST_HALF, yb),
		_off(fa, BALLAST_HALF, ya), _off(fb, BALLAST_HALF, yb))
	PixelKitTruss.face(b, top, Rect2i(), bc)
	var rc: Color = PixelKitTruss.mul(RUST, 0.85 + 0.3 * MapRng.hh(i, 11))
	for sg: int in [-1, 1]:
		var sh: float = PixelKitTruss.shade(fa.z * sg, fa.w * sg)
		var s: float = sg * BALLAST_HALF
		var edge: Array[Vector3] = PixelPrim.quad4(_off(fa, s, ya), _off(fa, s, ya - DECK_EDGE), _off(fb, s, yb),
			_off(fb, s, yb - DECK_EDGE))
		PixelKitTruss.face(b, edge, Rect2i(), PixelKitTruss.mul(bc, sh))
		var ci: float = sg * CHORD_IN
		var co: float = sg * CHORD_OUT
		var ta: float = ya + CHORD_LIFT
		var tb: float = yb + CHORD_LIFT
		var chord: Array[Vector3] = PixelPrim.quad4(_off(fa, ci, ta), _off(fb, ci, tb), _off(fa, co, ta), _off(fb, co, tb))
		PixelKitTruss.face(b, chord, Rect2i(), rc)
		var outer: Array[Vector3] = PixelPrim.quad4(_off(fa, co, ta), _off(fa, co, ya), _off(fb, co, tb), _off(fb, co, yb))
		PixelKitTruss.face(b, outer, Rect2i(), PixelKitTruss.mul(rc, sh))


static func _tie(b: PixelMeshBuilder, pts: PackedFloat32Array, ys: PackedFloat32Array, t: int) -> void:
	var f: Vector4 = frame(pts, t)
	var y: float = ys[t] + BED_H
	PixelKitTruss.box(b, f.x, f.y, Vector2(f.w, -f.z), TIE_HALF_ALONG, Vector2(f.z, f.w), TIE_HALF_ACROSS, y + TIE_Y0,
		y + TIE_H, Color.WHITE, Color.WHITE, R_TIE_TOP, R_TIE_SIDE)


static func _stop(b: PixelMeshBuilder, pts: PackedFloat32Array, ys: PackedFloat32Array, e: int, di: int) -> void:
	var end: Vector2 = Vector2(pts[2 * e], pts[2 * e + 1])
	var d: Vector2 = (end - Vector2(pts[2 * di], pts[2 * di + 1])).normalized()
	var nv: Vector2 = Vector2(-d.y, d.x)
	var y0: float = ys[e] + BED_H
	var c: Vector2 = end - d * 1.2
	var pad: Vector2 = c - d * 0.8
	PixelKitTruss.box(b, pad.x, pad.y, d, 1.6, nv, BALLAST_HALF, y0 - 0.2, y0 + 0.5, TIE_TOP, TIE_SIDE)
	for sg: int in [-1, 1]:
		var post: Vector2 = c + nv * (sg * RAIL_OFF)
		PixelKitTruss.box(b, post.x, post.y, d, 0.45, nv, 0.45, y0, y0 + 3.4, POST, POST_SIDE)
		var brace: Vector2 = post + d
		PixelKitTruss.box(b, brace.x, brace.y, d, 0.9, nv, 0.35, y0, y0 + 1.8, POST, POST_SIDE)
		var lamp: Vector2 = c - d * 0.95 + nv * (sg * 1.2)
		PixelKitTruss.box(b, lamp.x, lamp.y, d, 0.25, nv, 0.6, y0 + 2.3, y0 + 3.1, LAMP, LAMP_SIDE)
	var w: float = (RAIL_OFF + 1.0) / 3.0
	for k: int in range(-3, 3):
		var bar: Vector2 = c - d * 0.5 + nv * ((k + 0.5) * w)
		PixelKitTruss.box(b, bar.x, bar.y, d, 0.45, nv, w / 2.0, y0 + 2.2, y0 + 3.3, STOP_A if k & 1 else STOP_B,
			STOP_A_SIDE if k & 1 else STOP_B_SIDE)
