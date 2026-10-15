@tool
class_name BakeRailMerge extends MapBakeStep

#Builds the rail track and truss meshes per chunk into the rail prop layer; chunk files and index come from BakeChunkMerge.

const STAGE := 6
const HELPER_REV := 1


func _init() -> void:
	step_name = &"BakeRailMerge"
	stage = STAGE
	inputs = PackedStringArray(["rail_profile", "rail_lines", "rail_bridge_list", "block_nation"])
	outputs = PackedStringArray(["props/rail/*", "props/rail/index"])
	run_last = true


func run(ctx: MapBakeContext) -> bool:
	var docs: Dictionary = {}
	for key: String in ["rail_profile", "rail_lines", "rail_bridge_list"]:
		var doc: Variant = ctx.get_value(key)
		if not (doc is Dictionary): return ctx.fail("BakeRailMerge: %s missing" % key)
		docs[key] = doc
	if ctx.get_image("block_nation") == null: return ctx.fail("BakeRailMerge: block_nation missing")
	var profile: Array = PixelKitRail.pack(docs["rail_profile"]["lines"])
	var lines: Array = docs["rail_lines"]["lines"]
	var spans: Array = docs["rail_bridge_list"]["spans"]
	var dir: String = ctx.path_of("props/%s/*" % MapConst.RAIL_LAYER).trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var idx: MapChunkIndex = MapChunkIndex.new()
	idx.layer = MapConst.RAIL_LAYER
	var st: PackedInt32Array = PackedInt32Array([0, 0, 0])
	for cz: int in MapConst.CHUNKS_Y:
		for cx: int in MapConst.CHUNKS_X:
			var c: Vector2i = Vector2i(cx, cz)
			var mesh: ArrayMesh = PixelKitRail.build_chunk(c, profile, lines, spans)
			if mesh.get_surface_count() == 0: continue
			var sv: PackedInt32Array = PackedInt32Array()
			var n: int = 0
			for s: int in mesh.get_surface_count():
				sv.append(mesh.surface_get_array_len(s))
				if sv[s] > MapConst.STRUCT_CHUNK_VERTS:
					return ctx.fail("BakeRailMerge: chunk %02d_%02d surface %d has %d vertices" % [cx, cz, s, sv[s]])
				n += sv[s]
				st[2] = maxi(st[2], sv[s])
			st[0] += n
			st[1] += sv.size()
			if not BakeChunkMerge._save(ctx, idx, dir, c, mesh, mesh.get_aabb(), n, sv): return false
	ctx.log("merge rail chunks %d verts %d surfaces %d max_surface %d" % [idx.coords.size(), st[0], st[1], st[2]])
	return BakeChunkMerge._finish(ctx, idx, dir) and not ctx.failed
