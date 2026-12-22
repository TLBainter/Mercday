@tool
class_name BakeChunkMerge extends MapBakeStep
#Props per chunk: foliage ArrayMesh surfaces under the cap, ground MapInstanceChunk parts; input sets never written.

const STAGE := 3
const LAYERS := {"foliage": "place_foliage", "ground": "place_ground"}
const MAX_SURFACES := 256
const INDEX_FILE := "index.tres"
const SPIN: float = 6.2832
func _init() -> void:
	inputs = PackedStringArray(["kits/*", "place_foliage", "place_ground", "block_nation"])
	outputs = PackedStringArray(["props/foliage/*", "props/foliage/index", "props/ground/*", "props/ground/index"])
	run_last = true
func run(ctx: MapBakeContext) -> bool:
	var nation: Image = ctx.get_image("block_nation")
	if nation == null: return ctx.fail("BakeChunkMerge: block_nation missing")
	var kdir: String = ctx.path_of("kits/*").trim_suffix("/*") + "/"
	for layer: String in LAYERS:
		var src: MapPlacementSet = ctx.get_value(String(LAYERS[layer])) as MapPlacementSet
		if src == null: return ctx.fail("BakeChunkMerge: %s missing" % LAYERS[layer])
		var work: MapPlacementSet = src.duplicate() as MapPlacementSet
		work.sort_by_chunk()
		var dir: String = layer_dir(ctx, layer)
		var idx: MapChunkIndex = new_index(StringName(layer))
		var ok: bool = _foliage(ctx, work, kdir, dir, idx, nation) if layer == "foliage" \
			else _ground(ctx, work, kdir, dir, idx, nation)
		if not ok or not _finish(ctx, idx, dir): return false
	return not ctx.failed
static func _foliage(ctx: MapBakeContext, work: MapPlacementSet, kdir: String, dir: String, idx: MapChunkIndex,
		nation: Image, cap: int = MapConst.PROPS_CHUNK_VERTS, copy_tag: bool = false) -> bool:
	var kits: Dictionary = {}
	for m: String in work.models:
		kits[m] = _load(kdir + m + ".res") as ArrayMesh
		if kits[m] == null: return ctx.fail("BakeChunkMerge: kit %s%s.res missing" % [kdir, m])
	var st: PackedInt32Array = PackedInt32Array([0, 0, 0])
	PixelMeshBuilder.h_peak = 0.0
	for c: Vector2i in chunks_of(work):
		var mesh: ArrayMesh = merge(work, c, kits, nation, copy_tag, cap)
		if mesh == null: return ctx.fail("BakeChunkMerge: %s chunk %02d_%02d did not merge" % [idx.layer, c.x, c.y])
		if not save_mesh(ctx, idx, dir, c, mesh, st): return false
	ctx.log("merge %s chunks %d verts %d surfaces %d max_surface %d" % [idx.layer, idx.coords.size(), st[0], st[1], st[2]])
	log_h_peak(ctx, String(idx.layer))
	return true
#Logs the tallest prop height since the last reset, or peak when given (read back from COLOR.a, so PROP_H_MAX there
#means clamped); heights over PROP_H_MAX were clamped, so the lean is short there.
static func log_h_peak(ctx: MapBakeContext, what: String, peak: float = NAN) -> void:
	var h: float = PixelMeshBuilder.h_peak if is_nan(peak) else peak
	ctx.log("prop_h_peak %s %.1f of %.1f" % [what, h, MapConst.PROP_H_MAX])
	if h > MapConst.PROP_H_MAX or (not is_nan(peak) and h >= MapConst.PROP_H_MAX):
		push_warning("BakeChunkMerge: %s prop height %.1f clamped to PROP_H_MAX" % [what, h])
#Tallest COLOR.a height of a; 0 without colors.
static func alpha_peak(a: Array) -> float:
	var cl: Variant = a[Mesh.ARRAY_COLOR]
	var top: float = 0.0
	if cl is PackedColorArray:
		for c: Color in cl as PackedColorArray:
			top = maxf(top, c.a)
	return top * MapConst.PROP_H_MAX
static func _ground(ctx: MapBakeContext, work: MapPlacementSet, kdir: String, dir: String, idx: MapChunkIndex,
		nation: Image) -> bool:
	var kits: Dictionary = {}
	var nv: int = GroundCoverMeshes.VARIANTS
	for kind: String in BakeGroundCover.GKI:
		for v: int in nv:
			var kit: Resource = _load(kdir + "g_%d.res" % ((int(BakeGroundCover.GKI[kind]) * nv + v) * 2))
			if kit != null: kits["g/%s/%d" % [kind, v]] = kit
	if FileAccess.file_exists(kdir + "ice_box.res"): kits["ice"] = _load(kdir + "ice_box.res")
	for kind: String in BakeGroundCover.GKI:
		var list: Array = []
		for v: int in nv:
			if kits.has("g/%s/%d" % [kind, v]): list.append(kits["g/%s/%d" % [kind, v]])
		if list.is_empty(): continue
		var tm: ArrayMesh = GroundKitTable.template(list)
		if tm == null: return ctx.fail("BakeChunkMerge: %s kits are not quads in clump index order" % kind)
		var path: String = dir + "kind_%s.res" % kind
		if ResourceSaver.save(tm, path, ResourceSaver.FLAG_COMPRESS) != OK: return ctx.fail("BakeChunkMerge: cannot save " + path)
		kits["g/" + kind] = _load(path)
	if ResourceSaver.save(GroundKitTable.table(kits), dir + "kit_table.res", ResourceSaver.FLAG_COMPRESS) != OK:
		return ctx.fail("BakeChunkMerge: cannot save %skit_table.res" % dir)
	for m: String in work.models:
		var key: String = "ice" if m.begins_with("ice/") else m.substr(0, m.rfind("/"))
		if not kits.has(key): return ctx.fail("BakeChunkMerge: kit %s for %s missing in %s" % [key, m, kdir])
	var instances: int = 0
	var verts: int = 0
	var parts: int = 0
	var max_parts: int = 0
	var max_verts: int = 0
	for c: Vector2i in chunks_of(work):
		var chunk: MapInstanceChunk = GroundInstancer.build(work, c, kits, nation)
		if chunk == null: return ctx.fail("BakeChunkMerge: ground chunk %02d_%02d did not build" % [c.x, c.y])
		var n: int = chunk.total_verts()
		if not _save(ctx, idx, dir, c, chunk, chunk.aabb, n, chunk.part_verts): return false
		instances += chunk.total_instances()
		verts += n
		parts += chunk.parts.size()
		max_parts = maxi(max_parts, chunk.parts.size())
		max_verts = maxi(max_verts, n)
	ctx.log("merge ground chunks %d instances %d verts %d parts %d max_parts %d max_verts %d" % [idx.coords.size(),
		instances, verts, parts, max_parts, max_verts])
	return true
#One chunk (unsorted sets sorted on a copy): kits in world space, CUSTOM0.x block_nation, UV2.y the hash angle.
#copy_tag also writes the placement tag y and z into CUSTOM0.y and z, and a nonzero tag nation into CUSTOM0.x with the
#block islet bit kept, so docks on water blocks carry their town nation.
static func merge(set: MapPlacementSet, c: Vector2i, kits: Dictionary, nation: Image, copy_tag: bool = false,
		cap: int = MapConst.PROPS_CHUNK_VERTS) -> ArrayMesh:
	var work: MapPlacementSet = set
	if set.chunk_starts.is_empty():
		work = set.duplicate() as MapPlacementSet
		work.sort_by_chunk()
	var r: Vector2i = work.range_of(c)
	var data: Dictionary = {}
	var kv: PackedInt32Array = PackedInt32Array()
	for i: int in range(r.x, r.y):
		var id: String = work.model_of(i)
		if not data.has(id):
			var km: ArrayMesh = (kits[id] if kits.has(id) else kits.get(StringName(id))) as ArrayMesh
			if km == null or km.get_surface_count() == 0:
				push_error("BakeChunkMerge: kit %s missing" % id)
				return null
			data[id] = km.surface_get_arrays(0)
		kv.append(((data[id] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	var plan: Dictionary = plan_surfaces(kv, cap)
	if not String(plan["error"]).is_empty():
		push_error("BakeChunkMerge: chunk %02d_%02d %s" % [c.x, c.y, plan["error"]])
		return null
	var counts: PackedInt32Array = plan["counts"]
	var mesh: ArrayMesh = ArrayMesh.new()
	var surf: Surf = Surf.new()
	for i: int in range(r.x, r.y):
		var p: Vector3 = work.pos(i)
		var b: Basis = Basis(Vector3.UP, work.xform[5 * i + 3]).scaled(Vector3.ONE * work.xform[5 * i + 4])
		var nb: int = 0 if nation == null else nation.get_pixel(clampi(int(p.x) >> 1, 0, nation.get_width() - 1),
				clampi(int(p.z) >> 1, 0, nation.get_height() - 1)).r8
		var tg: Vector2i = Vector2i(-1, 0)
		if copy_tag:
			tg = Vector2i(work.tag[4 * i + 1], work.tag[4 * i + 2])
			nb = tag_nation_byte(work.tag[4 * i], nb)
		surf.add(data[work.model_of(i)], Transform3D(b, MapSpace.img_to_world(Vector2(p.x, p.z), p.y)), nb,
			MapRng.hh(int(p.x), int(p.z)) * SPIN, tg)
		if mesh.get_surface_count() < counts.size() and surf.n == counts[mesh.get_surface_count()]:
			surf.flush(mesh)
			surf = Surf.new()
	return mesh
#Tag nation over the block byte, block islet bit kept; a tag nation of 0 keeps the block byte.
static func tag_nation_byte(tag_x: int, nb: int) -> int:
	var tn: int = tag_x & MapData.NATION_MASK
	return nb if tn == 0 else tn | (nb & BakeNations.ISLET_BIT)
#Per-instance vertex counts to surface vertex counts under cap; error "" on success.
static func plan_surfaces(kit_verts: PackedInt32Array, cap: int) -> Dictionary:
	var counts: PackedInt32Array = PackedInt32Array()
	var n: int = 0
	for i: int in kit_verts.size():
		if kit_verts[i] > cap:
			return {"counts": PackedInt32Array(), "error": "kit %d has %d vertices, cap %d" % [i, kit_verts[i], cap]}
		if n + kit_verts[i] > cap and n > 0:
			counts.append(n)
			n = 0
		n += kit_verts[i]
	if n > 0: counts.append(n)
	var err: String = ("needs %d surfaces" % counts.size()) if counts.size() > MAX_SURFACES else ""
	return {"counts": counts, "error": err}
#Coords of the chunks that hold placements in work, in chunk index order.
static func chunks_of(work: MapPlacementSet) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k: int in maxi(0, work.chunk_starts.size() - 1):
		if work.chunk_starts[k + 1] > work.chunk_starts[k]:
			out.append(Vector2i(k % MapConst.CHUNKS_X, floori(k / float(MapConst.CHUNKS_X))))
	return out
static func _load(path: String) -> Resource:
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) if FileAccess.file_exists(path) else null
static func layer_dir(ctx: MapBakeContext, layer: String) -> String:
	var dir: String = ctx.path_of("props/%s/*" % layer).trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	return dir
static func new_index(layer: StringName) -> MapChunkIndex:
	var idx: MapChunkIndex = MapChunkIndex.new()
	idx.layer = layer
	return idx
#Saves a merged mesh with at least one surface; st gains verts, surfaces and the largest surface.
static func save_mesh(ctx: MapBakeContext, idx: MapChunkIndex, dir: String, c: Vector2i, mesh: ArrayMesh,
		st: PackedInt32Array) -> bool:
	var sv: PackedInt32Array = PackedInt32Array()
	var n: int = 0
	for s: int in mesh.get_surface_count():
		sv.append(mesh.surface_get_array_len(s))
		n += sv[s]
		st[2] = maxi(st[2], sv[s])
	st[0] += n
	st[1] += sv.size()
	return sv.is_empty() or _save(ctx, idx, dir, c, mesh, mesh.get_aabb(), n, sv)
static func _save(ctx: MapBakeContext, idx: MapChunkIndex, dir: String, c: Vector2i, res: Resource, box: AABB, n: int,
		sv: PackedInt32Array) -> bool:
	var path: String = dir + "chunk_%02d_%02d.res" % [c.x, c.y]
	var err: Error = ResourceSaver.save(res, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK: return ctx.fail("BakeChunkMerge: cannot save %s (error %d)" % [path, err])
	box.size.y += MapConst.LIFT
	idx.coords.append(Vector2(c))
	idx.paths.append(path)
	idx.aabbs.append(box)
	idx.vert_counts.append(n)
	idx.surface_verts.append(sv)
	return true
static func _finish(ctx: MapBakeContext, idx: MapChunkIndex, dir: String) -> bool:
	var verts: Dictionary = {}
	for i: int in idx.paths.size():
		verts[idx.paths[i].get_file().get_basename()] = idx.vert_counts[i]
	BakeTerrainWriter._remove_stale(dir, verts)
	var err: Error = ResourceSaver.save(idx, dir + INDEX_FILE)
	if err != OK: return ctx.fail("BakeChunkMerge: cannot save %s (error %d)" % [dir + INDEX_FILE, err])
	var lv: Variant = ctx.get_value(MapBakeManifest.VERTS_KEY)
	var layers: Dictionary = lv if lv is Dictionary else {}
	layers[String(idx.layer)] = verts
	ctx.put_value(MapBakeManifest.VERTS_KEY, layers)
	return true
#Open surface buffers in the PixelMeshBuilder format; absent kit arrays read as zeros, COLOR as white.
#COLOR.a is the vertex height above t.origin (PixelMeshBuilder.with_h) unless keep_h keeps the source alpha.
class Surf:
	var n: int = 0
	var pos: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var uv2: PackedVector2Array = PackedVector2Array()
	var col: PackedColorArray = PackedColorArray()
	var c0: PackedByteArray = PackedByteArray()
	var c1: PackedByteArray = PackedByteArray()
	var idx: PackedInt32Array = PackedInt32Array()
	func add(a: Array, t: Transform3D, nb: int, spin: float, tg: Vector2i, keep_h: bool = false) -> void:
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var k: int = vs.size()
		var u: Variant = a[Mesh.ARRAY_TEX_UV]
		var u2: Variant = a[Mesh.ARRAY_TEX_UV2]
		var cl: Variant = a[Mesh.ARRAY_COLOR]
		var t0: PackedByteArray = _bytes(a[Mesh.ARRAY_CUSTOM0], 4 * k)
		for j: int in k:
			var p: Vector3 = t * vs[j]
			pos.append(p)
			uv.append((u as PackedVector2Array)[j] if u is PackedVector2Array else Vector2.ZERO)
			uv2.append(Vector2((u2 as PackedVector2Array)[j].x if u2 is PackedVector2Array else 0.0, spin))
			var c: Color = (cl as PackedColorArray)[j] if cl is PackedColorArray else Color.WHITE
			col.append(c if keep_h else PixelMeshBuilder.with_h(c, p.y - t.origin.y))
			t0[4 * j] = nb
			if tg.x >= 0:
				t0[4 * j + 1] = tg.x
				t0[4 * j + 2] = tg.y
		c0.append_array(t0)
		c1.append_array(_bytes(a[Mesh.ARRAY_CUSTOM1], 8 * k))
		var src: Variant = a[Mesh.ARRAY_INDEX]
		var ia: PackedInt32Array = (src as PackedInt32Array) if src is PackedInt32Array else PackedInt32Array(range(k))
		for e: int in ia:
			idx.append(e + n)
		n += k
	static func _bytes(v: Variant, size: int) -> PackedByteArray:
		var b: PackedByteArray = (v as PackedByteArray).duplicate() if v is PackedByteArray else PackedByteArray()
		b.resize(size)
		return b
	func flush(mesh: ArrayMesh) -> void:
		var arrays: Array = [pos, null, null, col, uv, uv2, c0, c1, null, null, null, null, idx]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, PixelMeshBuilder.FORMAT)
