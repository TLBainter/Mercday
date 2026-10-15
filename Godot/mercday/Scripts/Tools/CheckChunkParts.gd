extends SceneTree

#Checks that every part of one placed kit reaches its baked foliage chunk: the first placement of the model label,
#its chunk mesh, and per part the count of box corners that have a chunk vertex within 0.05.
#Run: godot --headless --path . --script res://Scripts/Tools/CheckChunkParts.gd -- f_cactus

const NEAR: float = 0.05


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var label: String = args[0] if args.size() > 0 else "f_cactus"
	var ps: MapPlacementSet = ResourceLoader.load(MapData.BAKED_DIR + "place_foliage.res") as MapPlacementSet
	if ps == null:
		print("CHUNK %s no place_foliage.res" % label)
		quit()
		return
	var at: int = -1
	for i: int in ps.count():
		if ps.model_of(i) == label:
			at = i
			break
	if at < 0:
		print("CHUNK %s no placement with this model label" % label)
		quit()
		return
	var k: int = ps.chunk_of(at)
	var c: Vector2i = Vector2i(k % MapConst.CHUNKS_X, floori(k / float(MapConst.CHUNKS_X)))
	var path: String = MapData.BAKED_DIR + "props/foliage/chunk_%02d_%02d.res" % [c.x, c.y]
	var chunk: ArrayMesh = ResourceLoader.load(path) as ArrayMesh
	var kit: ArrayMesh = ResourceLoader.load(MapData.BAKED_DIR + "kits/%s.res" % label) as ArrayMesh
	var id: String = label.get_slice("#", 0)
	var v: int = int(label.get_slice("#", 1)) if label.contains("#") else -1
	var m: PixelModel = PixelKitBuilder.build(StringName(id), &"buern", 0.4, v)
	if chunk == null or kit == null or m == null:
		print("CHUNK %s missing chunk %s=%s kit=%s model=%s" % [label, path, str(chunk != null), str(kit != null),
			str(m != null)])
		quit()
		return
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(PixelAtlas.load_default())
	var s: float = kit.get_aabb().size.x / maxf(0.001, b.build(m, 1.0).get_aabb().size.x)
	var p: Vector3 = ps.pos(at)
	var basis: Basis = Basis(Vector3.UP, ps.xform[5 * at + 3]).scaled(Vector3.ONE * ps.xform[5 * at + 4])
	var xf: Transform3D = Transform3D(basis, MapSpace.img_to_world(Vector2(p.x, p.z), p.y))
	var box: AABB = (xf * kit.get_aabb()).grow(NEAR)
	var near: PackedVector3Array = PackedVector3Array()
	for si: int in chunk.get_surface_count():
		for q: Vector3 in chunk.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if box.has_point(q):
				near.append(q)
	print("PLACE %s index %d chunk %02d_%02d pos %s yaw %.3f scale %.3f kit_scale %.3f verts_near %d" % [label, at, c.x,
		c.y, str(p), ps.xform[5 * at + 3], ps.xform[5 * at + 4], s, near.size()])
	var missing: int = 0
	for i: int in m.parts.size():
		var part: PixelPart = m.parts[i]
		var n: int = 0
		for corner: Vector3 in _corners(m, part, s):
			var wc: Vector3 = xf * corner
			for q: Vector3 in near:
				if q.distance_to(wc) <= NEAR:
					n += 1
					break
		if n < 4:
			missing += 1
		print("PART %d kind=%s corners=%d/8" % [i, part.kind, n])
	print("CHUNK %s parts=%d missing=%d" % [label, m.parts.size(), missing])
	quit()


#Part box corners in kit mesh space (PixelPrim frame at kit scale s); rotation is not applied.
func _corners(m: PixelModel, p: PixelPart, s: float) -> Array[Vector3]:
	var mw: float = m.W * s
	var xs: Array[float] = [((p.x - p.w / 2.0) * s - mw / 2.0) * PixelPrim.K, ((p.x + p.w / 2.0) * s - mw / 2.0) * PixelPrim.K]
	var ys: Array[float] = [p.y * s * PixelPrim.KY, (p.y + p.h) * s * PixelPrim.KY]
	var zs: Array[float] = [-(p.z - p.d / 2.0) * s * PixelPrim.K, -(p.z + p.d / 2.0) * s * PixelPrim.K]
	var out: Array[Vector3] = []
	for x: float in xs:
		for y: float in ys:
			for z: float in zs:
				out.append(Vector3(x, y, z))
	return out
