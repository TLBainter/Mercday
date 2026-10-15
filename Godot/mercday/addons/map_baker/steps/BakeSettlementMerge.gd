@tool
class_name BakeSettlementMerge extends MapBakeStep

#Merges place_settlement and place_fort into chunked prop layers; CUSTOM0 y and z carry the settlement tag.
#Chunk files, surface plan and index come from BakeChunkMerge with the struct vertex cap.

const STAGE := 4
const LAYERS: Dictionary = {"settlements": "place_settlement", "forts": "place_fort"}

func _init() -> void:
	step_name = &"BakeSettlementMerge"
	stage = STAGE
	inputs = PackedStringArray(["kits/*", "place_settlement", "place_fort", "block_nation"])
	outputs = PackedStringArray(["props/settlements/*", "props/settlements/index", "props/forts/*", "props/forts/index"])
	run_last = true

func run(ctx: MapBakeContext) -> bool:
	var nation: Image = ctx.get_image("block_nation")
	if nation == null: return ctx.fail("BakeSettlementMerge: block_nation missing")
	var kdir: String = ctx.path_of("kits/*").trim_suffix("/*") + "/"
	assert(LAYERS.keys() == Array(MapConst.SETTLE_LAYERS))
	for layer: String in LAYERS:
		var src: MapPlacementSet = ctx.get_value(String(LAYERS[layer])) as MapPlacementSet
		if src == null: return ctx.fail("BakeSettlementMerge: %s missing" % LAYERS[layer])
		var work: MapPlacementSet = src.duplicate() as MapPlacementSet
		work.sort_by_chunk()
		var dir: String = ctx.path_of("props/%s/*" % layer).trim_suffix("/*") + "/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var idx: MapChunkIndex = MapChunkIndex.new()
		idx.layer = StringName(layer)
		if not BakeChunkMerge._foliage(ctx, work, kdir, dir, idx, nation, MapConst.STRUCT_CHUNK_VERTS, true) \
				or not BakeChunkMerge._finish(ctx, idx, dir):
			return false
	return not ctx.failed
