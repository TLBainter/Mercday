@tool
class_name BakeRouteMerge extends MapBakeStep

#Merges place_trail and place_bridge into the routes prop layer; CUSTOM0 y and z carry the route tag.
#Bridge decks are unique meshes under bridges/; trail props are shared kits. Chunk files and index come from BakeChunkMerge.

const STAGE := 5

func _init() -> void:
	step_name = &"BakeRouteMerge"
	stage = STAGE
	inputs = PackedStringArray(["place_trail", "place_bridge", "kits/*", "bridges/*", "block_nation"])
	outputs = PackedStringArray(["props/routes/*", "props/routes/index"])
	run_last = true

func run(ctx: MapBakeContext) -> bool:
	var nation: Image = ctx.get_image("block_nation")
	if nation == null: return ctx.fail("BakeRouteMerge: block_nation missing")
	var work: MapPlacementSet = MapPlacementSet.new()
	for key: String in ["place_trail", "place_bridge"]:
		var src: MapPlacementSet = ctx.get_value(key) as MapPlacementSet
		if src == null: return ctx.fail("BakeRouteMerge: %s missing" % key)
		for i: int in src.count():
			var col: Color = Color8(src.color[4 * i], src.color[4 * i + 1], src.color[4 * i + 2], src.color[4 * i + 3]) \
				if src.color.size() == 4 * src.count() else Color(0, 0, 0, 0)
			var t: Vector4i = Vector4i(src.tag[4 * i], src.tag[4 * i + 1], src.tag[4 * i + 2], src.tag[4 * i + 3])
			work.add(StringName(src.model_of(i)), src.pos(i), src.xform[5 * i + 3], src.xform[5 * i + 4], t, src.zone[i], col)
	work.sort_by_chunk()
	var kdir: String = ctx.path_of("kits/*").trim_suffix("/*") + "/"
	var bdir: String = ctx.path_of("bridges/*").trim_suffix("/*") + "/"
	var kits: Dictionary = {}
	for m: String in work.models:
		kits[m] = BakeChunkMerge._load((bdir if m.begins_with("ub_") else kdir) + m + ".res") as ArrayMesh
		if kits[m] == null: return ctx.fail("BakeRouteMerge: mesh %s missing" % m)
	var dir: String = ctx.path_of("props/%s/*" % MapConst.ROUTE_LAYER).trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var idx: MapChunkIndex = MapChunkIndex.new()
	idx.layer = MapConst.ROUTE_LAYER
	var st: PackedInt32Array = PackedInt32Array([0, 0, 0])
	for c: Vector2i in BakeChunkMerge._chunks(work):
		var mesh: ArrayMesh = BakeChunkMerge.merge(work, c, kits, nation, true, MapConst.STRUCT_CHUNK_VERTS)
		if mesh == null: return ctx.fail("BakeRouteMerge: chunk %02d_%02d did not merge" % [c.x, c.y])
		var sv: PackedInt32Array = PackedInt32Array()
		var n: int = 0
		for s: int in mesh.get_surface_count():
			sv.append(mesh.surface_get_array_len(s))
			n += sv[s]
			st[2] = maxi(st[2], sv[s])
		st[0] += n
		st[1] += sv.size()
		if not sv.is_empty() and not BakeChunkMerge._save(ctx, idx, dir, c, mesh, mesh.get_aabb(), n, sv): return false
	ctx.log("merge routes chunks %d verts %d surfaces %d max_surface %d" % [idx.coords.size(), st[0], st[1], st[2]])
	return BakeChunkMerge._finish(ctx, idx, dir) and not ctx.failed
