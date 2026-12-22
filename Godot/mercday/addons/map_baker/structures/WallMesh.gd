@tool
class_name WallMesh extends RefCounted
#Great wall piece rows, gate leaf rows and fire rows, per chunk meshes, save and cleanup for walls and palisades.

const ARCH: float = 12.0
const MERLON_OUT: float = 2.6
const MERLON_IN: float = 2.6
const MERLON_IN_FY: float = 0.55
const MERLON_DROP: float = 0.3
const BUTT_OUT: float = 4.6
const BUTT_FY: float = 0.72
const BUTT_H: float = 25.0
const SEG_H: float = 31.0
const TOWER_H: float = 47.4
const BRAZIER_LIFT: float = 44.6
const FLAME_UP: float = 3.2
const GRATE_OFF: float = 3.5
const GRATE_FY: float = 1.2
const DOOR_S: float = 7.7
const DOOR_N: float = 8.5
const KY: float = MapConst.TEXEL_KY
const MERLON_EVERY: int = 2
const BUTT_EVERY: int = 6
const BUTT_AT: int = 3
const BUTT_GAP: int = 2
#Closed gate leaves fill the arch: map_common GATE_LEAF_H holds LEAF_H x MapConst.TEXEL_KY and needs a hand edit
#when either changes. Seg body width in kit units.
const LEAF_H: float = ARCH
const SEG_BODY_W: float = 4.1

#Emit order per sample: seg, grates, merlons, butt, tower, brazier, door. Butt river gap (flags riv i-2..i+2).
static func pieces(run: Dictionary) -> Array:
	var id: String = String(run.get("id", ""))
	var pts: PackedFloat32Array = PackedFloat32Array(run.get("pts", []))
	var nrm: PackedFloat32Array = PackedFloat32Array(run.get("nrm", []))
	var gy: PackedFloat32Array = PackedFloat32Array(run.get("gy", []))
	var top: PackedFloat32Array = PackedFloat32Array(run.get("top", []))
	var hu: PackedFloat32Array = PackedFloat32Array(run.get("hU", []))
	var flg: PackedByteArray = PackedByteArray(run.get("flags", []))
	var tw: PackedInt32Array = PackedInt32Array(run.get("towers", []))
	var out_side: String = String(run.get("out", "n"))
	var doors: bool = run.get("doors", true) == true
	var rows: Array = []
	var k: int = 0
	for i: int in pts.size() >> 1:
		var p: Vector2 = Vector2(pts[2 * i], pts[2 * i + 1])
		var n: Vector2 = Vector2(nrm[2 * i], nrm[2 * i + 1])
		var g: float = gy[i]
		var u: float = hu[i]
		var arch: bool = (flg[i] & 5) != 0
		rows.append(_p(id, "gw_seg", i, p, g, maxf(0.05, (u - ARCH) / SEG_H) if arch else u / SEG_H, ARCH if arch else 0.0, -1))
		if (flg[i] & 2) != 0:
			rows.append(_p(id, "gw_grate", i, p + n * GRATE_OFF, g, GRATE_FY, 0.0, -1))
			rows.append(_p(id, "gw_grate", i, p - n * GRATE_OFF, g, GRATE_FY, 0.0, -1))
		if i % MERLON_EVERY == 0:
			rows.append(_p(id, "gw_merlon", i, p + n * MERLON_OUT, g, 1.0, u - MERLON_DROP, -1))
			rows.append(_p(id, "gw_merlon", i, p - n * MERLON_IN, g, MERLON_IN_FY, u - MERLON_DROP, -1))
		if i % BUTT_EVERY == BUTT_AT and not arch and not WallPath.riv_near(flg, i, BUTT_GAP):
			rows.append(_p(id, "gw_butt", i, p + n * BUTT_OUT, g, BUTT_FY * u / BUTT_H, 0.0, -1))
		while k < tw.size() and tw[k] < i: k += 1
		if k < tw.size() and tw[k] == i:
			var ht: float = maxf(u + WallPath.TOWER_HU_ADD, (top[i] + WallPath.TOWER_UP - g) / KY)
			rows.append(_p(id, "gw_tower", i, p, g, ht / TOWER_H, 0.0, k))
			rows.append(_p(id, "gw_brazier", i, p, g, 1.0, BRAZIER_LIFT * ht / TOWER_H, k))
			if doors and (out_side == "n" or out_side == "s"):
				rows.append(_p(id, "gw_door", i, p + Vector2(0.0, DOOR_S if out_side == "n" else -DOOR_N), g, 1.0, 0.0, k))
	return rows

#Two closed leaf rows for a wall_gates row: they fill the arch opening between the unlifted samples first - 1 and last + 1
#along the map axis nearest the wall direction, standing on the ground of the centre sample.
static func leaves(run: Dictionary, gate: Dictionary) -> Array:
	var id: String = String(run.get("id", ""))
	var pts: PackedFloat32Array = PackedFloat32Array(run.get("pts", []))
	var gy: PackedFloat32Array = PackedFloat32Array(run.get("gy", []))
	var n: int = pts.size() >> 1
	var c: int = int(gate["centre"])
	var i0: int = clampi(int(gate["first"]) - 1, 0, n - 1)
	var i1: int = clampi(int(gate["last"]) + 1, 0, n - 1)
	var a: Vector2 = Vector2(pts[2 * i0], pts[2 * i0 + 1])
	var b: Vector2 = Vector2(pts[2 * i1], pts[2 * i1 + 1])
	var along_x: bool = absf(b.x - a.x) >= absf(b.y - a.y)
	var axis: Vector2 = Vector2(signf(b.x - a.x), 0.0) if along_x else Vector2(0.0, signf(b.y - a.y))
	var open: float = maxf(0.0, (b - a).dot(axis) - SEG_BODY_W * PixelPrim.K)
	var mid: Vector2 = (a + b) * 0.5
	var kit: String = "pal_gate_x" if along_x else "pal_gate_z"
	var fy: float = LEAF_H / PixelKitWalls.parts(kit)[0].h
	var foot: Vector2 = PixelKitWalls.footprint(kit)
	var fx: float = open * 0.5 / ((foot.x if along_x else foot.y) * PixelPrim.K)
	var rows: Array = []
	for side: int in [-1, 1]:
		var r: Dictionary = _p(id, kit if side < 0 else kit + "R", c, mid + axis * (open * 0.25 * float(side)), gy[c], fy,
			0.0, -1)
		r["fx"] = fx
		rows.append(r)
	return rows

static func fire_rows(run: Dictionary, wall_index: int, pieces_of_run: Array) -> Array:
	var out: Array = []
	var id: String = String(run.get("id", ""))
	for r: Dictionary in pieces_of_run:
		if String(r["kit"]) != "gw_brazier": continue
		var k: int = int(r["tower"])
		var y: float = float(r["y"]) + (float(r["lift"]) + FLAME_UP) * KY
		out.append({"pos": [float(r["x"]), y, float(r["z"])], "kind": "BRAZIER", "phase": MapRng.hh(wall_index, k),
			"wall_id": id, "tower": k})
	return out

#Rows whose kit starts "lintel_" carry "centre" and "size" (world), "tex" and "tint" and go through emit_box.
static func build_chunks(rows: Array, bit: int = 0) -> Dictionary:
	var groups: Dictionary = {}
	for r: Dictionary in rows:
		(groups.get_or_add(MapSpace.chunk_at(float(r["x"]), float(r["z"])), []) as Array).append(r)
	var out: Dictionary = {}
	for c: Vector2i in groups:
		var mesh: ArrayMesh = mesh_of(groups[c], bit)
		if mesh.get_surface_count() > 0:
			out[c] = mesh
	return out

#One mesh of all rows, whatever chunk they lie in; bit as in build_chunks.
static func mesh_of(rows: Array, bit: int = 0) -> ArrayMesh:
	var b: PixelMeshBuilder = PixelKitWalls.new_builder()
	var mesh: ArrayMesh = ArrayMesh.new()
	for r: Dictionary in rows:
		PixelKitWalls.ensure_room(b, mesh)
		var kit: String = String(r["kit"])
		if kit.begins_with("lintel_"):
			var tint: Color = r.get("tint", Color.WHITE)
			PixelKitWalls.emit_box(b, r["centre"], r["size"], String(r.get("tex", "bark_g")), tint,
				float(r.get("y", INF)))
			continue
		var at: Vector3 = MapSpace.img_to_world(Vector2(float(r["x"]), float(r["z"])), float(r["y"]))
		PixelKitWalls.emit(b, kit, at, float(r["fy"]), float(r.get("lift", 0.0)), float(r.get("tilt", 0.0)),
			float(r.get("pitch", 0.0)), float(r.get("fx", 1.0)))
	PixelKitWalls.flush(b, mesh)
	return mesh if bit == 0 or mesh.get_surface_count() == 0 else tag_w(mesh, bit)

#The mesh again with bit ored into every CUSTOM0 w byte (BakeWalls.STRUCT_BIT).
static func tag_w(mesh: ArrayMesh, bit: int) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var t: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
		for i: int in range(3, t.size(), 4): t[i] |= bit
		a[Mesh.ARRAY_CUSTOM0] = t
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, PixelMeshBuilder.FORMAT)
	return out

static func save_all(ctx: MapBakeContext, folder: String, wall_id: String, meshes: Dictionary, nation: int,
		out_rows: Array) -> int:
	var keys: Array = meshes.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var big: int = 0
	for c: Vector2i in keys:
		var mesh: ArrayMesh = meshes[c]
		var verts: int = 0
		for s: int in mesh.get_surface_count():
			var n: int = mesh.surface_get_array_len(s)
			if n > MapConst.STRUCT_CHUNK_VERTS:
				ctx.fail("WallMesh: %s chunk %d,%d surface %d has %d vertices" % [wall_id, c.x, c.y, s, n])
				return n
			verts += n
			big = maxi(big, n)
		var key: String = "%s/%s_%02d_%02d" % [folder, wall_id, c.x, c.y]
		ctx.put_resource(key, mesh)
		out_rows.append({"wall_id": wall_id, "chunk": [c.x, c.y], "key": key, "nation": nation, "verts": verts})
	return big

static func clear(folder: String) -> void:
	var dir: String = MapData.BAKED_DIR + folder + "/"
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".res"):
			DirAccess.remove_absolute(dir + f)

static func _p(id: String, kit: String, s: int, at: Vector2, y: float, fy: float, lift: float, k: int) -> Dictionary:
	return {"wall": id, "kit": kit, "s": s, "x": at.x, "z": at.y, "y": y, "fy": fy, "lift": lift, "tower": k}
