@tool
class_name BakeStructureMerge extends MapBakeStep

#Merges wall and palisade chunk meshes into the structures prop layer; CUSTOM0 x is the row nation. CUSTOM0 y and z are
#the row "kind" and "group" (a gate leaf row: MapGroupState.Kind.GATE and the gate number), 0 and 0 for every other row.
#Chunk files and index come from BakeChunkMerge.

const STAGE := 7
const HELPER_REV := 2


func _init() -> void:
	inputs = PackedStringArray(["wall_meshes", "palisade_meshes", "structures/walls/*", "structures/palisades/*"])
	outputs = PackedStringArray(["props/structures/*", "props/structures/index"])
	run_last = true


func run(ctx: MapBakeContext) -> bool:
	var groups: Dictionary = {}
	for key: String in ["wall_meshes", "palisade_meshes"]:
		var doc: Variant = ctx.get_value(key)
		if not (doc is Dictionary): return ctx.fail("BakeStructureMerge: %s missing" % key)
		for row: Dictionary in (doc as Dictionary)["meshes"]:
			var c: Vector2i = Vector2i(int(row["chunk"][0]), int(row["chunk"][1]))
			if not groups.has(c): groups[c] = []
			(groups[c] as Array).append(row)
	var coords: Array = groups.keys()
	coords.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var dir: String = ctx.path_of("props/%s/*" % MapConst.STRUCT_LAYER).trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var idx: MapChunkIndex = MapChunkIndex.new()
	idx.layer = MapConst.STRUCT_LAYER
	var verts: int = 0
	var surfaces: int = 0
	var max_surface: int = 0
	var max_draws: int = 0
	var peak: float = 0.0
	for c: Vector2i in coords:
		var mesh: ArrayMesh = ArrayMesh.new()
		var surf: BakeChunkMerge.Surf = BakeChunkMerge.Surf.new()
		for row: Dictionary in groups[c]:
			var src: ArrayMesh = ctx.get_value(String(row["key"])) as ArrayMesh
			if src == null: return ctx.fail("BakeStructureMerge: mesh %s missing" % row["key"])
			var tag: Vector2i = Vector2i(int(row.get("kind", 0)), int(row.get("group", 0)))
			for s: int in src.get_surface_count():
				var arrays: Array = src.surface_get_arrays(s)
				var k: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				if k > MapConst.STRUCT_CHUNK_VERTS:
					return ctx.fail("BakeStructureMerge: mesh %s surface %d has %d vertices" % [row["key"], s, k])
				if surf.n + k > MapConst.STRUCT_CHUNK_VERTS and surf.n > 0:
					surf.flush(mesh)
					surf = BakeChunkMerge.Surf.new()
				surf.add(arrays, Transform3D.IDENTITY, int(row["nation"]), 0.0, tag, true)
				peak = maxf(peak, BakeChunkMerge.alpha_peak(arrays))
		if surf.n > 0: surf.flush(mesh)
		var sv: PackedInt32Array = PackedInt32Array()
		var n: int = 0
		for s: int in mesh.get_surface_count():
			sv.append(mesh.surface_get_array_len(s))
			if sv[s] > MapConst.STRUCT_CHUNK_VERTS:
				return ctx.fail("BakeStructureMerge: chunk %02d_%02d surface %d has %d vertices" % [c.x, c.y, s, sv[s]])
			n += sv[s]
			max_surface = maxi(max_surface, sv[s])
		verts += n
		surfaces += sv.size()
		max_draws = maxi(max_draws, sv.size())
		if not BakeChunkMerge._save(ctx, idx, dir, c, mesh, mesh.get_aabb(), n, sv): return false
	ctx.log("merge structures chunks %d verts %d surfaces %d max_surface %d max_draws %d"
		% [idx.coords.size(), verts, surfaces, max_surface, max_draws])
	BakeChunkMerge.log_h_peak(ctx, "structures", peak)
	return BakeChunkMerge._finish(ctx, idx, dir) and not ctx.failed
