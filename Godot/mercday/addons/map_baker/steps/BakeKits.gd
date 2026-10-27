@tool
class_name BakeKits extends MapBakeStep

#Writes one mesh per pixel kit and variant, the 72 lean ground clump kits and the ice box kit under Baked/kits/.
#Building kits are <id>#<v>; the prims already apply TEXEL_K and TEXEL_KY, so scale stays 1.0 and the mesh origin is the
#footprint centre-x on the south edge (x -w/2..w/2, z -d..0), the same frame as every stage 3 kit.
#A kit file is rewritten only when the MD5 of its surface arrays differs from hashes.json or the file is missing.

const STAGE := 3
const SCATTER_KEY := "src/map-scatter.json"
const HASHES_FILE := "hashes.json"

var _written: int = 0


func _init() -> void:
	outputs = PackedStringArray(["kits/*"])


func run(ctx: MapBakeContext) -> bool:
	var d2: Variant = ctx.get_value(SCATTER_KEY)
	if not (d2 is Dictionary):
		return ctx.fail("BakeKits: map-scatter.json missing")
	#BakeKits has no input key so it stays pinned; scat_ids come from the same BakeScatterRules.build call.
	var scat: Array = BakeScatterRules.build(d2, {})["scat_ids"]
	var dir: String = ctx.path_of("kits/*").trim_suffix("/*") + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var old_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + HASHES_FILE)) \
		if FileAccess.file_exists(dir + HASHES_FILE) else null
	var old: Dictionary = old_v if old_v is Dictionary else {}
	var hashes: Dictionary = {}
	_written = 0
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(PixelAtlas.load_default())
	PixelLitSwap.reset_counts()
	for sid: String in PixelKitBuilder.ids():
		var s: float = ScatterGrid.SCAT_S if scat.has(sid) else 1.0
		for v: int in range(-1, PixelKitBuilder.variant_count(StringName(sid))):
			var m: PixelModel = PixelKitBuilder.build(StringName(sid), &"buern", 0.4, v)
			if m == null:
				return ctx.fail("BakeKits: kit %s variant %d did not build" % [sid, v])
			if not _keep(ctx, dir, String(m.id), b.build(m, s), old, hashes):
				return false
	var sk: Dictionary = (d2 as Dictionary).get("SUNKEN", {})
	for base: String in BakeSunken.kit_ids(d2):
		var s: float = ScatterGrid.SCAT_S if scat.has(base) else 1.0
		for k: int in PixelKitRuins.POSES:
			var pid: String = "%s%s%d" % [base, PixelKitRuins.POSE_SEP, k]
			var m: PixelModel = PixelKitRuins.posed(pid, sk)
			if m == null:
				return ctx.fail("BakeKits: posed kit %s did not build" % pid)
			if not _keep(ctx, dir, pid, b.build(m, s), old, hashes):
				return false
	if not is_equal_approx(PixelPrim.K, MapConst.TEXEL_K) or not is_equal_approx(PixelPrim.KY, MapConst.TEXEL_KY):
		return ctx.fail("BakeKits: PixelPrim K, KY differ from MapConst TEXEL_K, TEXEL_KY")
	for sid: String in PixelKitBuilder.building_ids():
		var style: StringName = StringName(sid.get_slice("@", 1)) if sid.contains("@") else &"buern"
		for v: int in PixelKitBuilder.BUILDING_VARIANTS:
			var m: PixelModel = PixelKitBuilder.build(StringName(sid), style, 0.4, v)
			if m == null:
				return ctx.fail("BakeKits: building kit %s variant %d did not build" % [sid, v])
			var kit: String = "%s#%d" % [sid, v]
			if not _keep(ctx, dir, kit, b.build(m, 1.0), old, hashes):
				return false
	var gv: Dictionary = GroundCoverMeshes.variants()
	for kind: String in BakeGroundCover.GKI:
		for v: int in GroundCoverMeshes.VARIANTS:
			var name: String = "g_%d" % ((int(BakeGroundCover.GKI[kind]) * GroundCoverMeshes.VARIANTS + v) * 2)
			if not _keep(ctx, dir, name, GroundCoverMeshes.mesh(kind, 0, gv[kind][v]), old, hashes):
				return false
	if not _keep(ctx, dir, "ice_box", GroundCoverMeshes.ice_box(), old, hashes):
		return false
	var text: String = JSON.stringify(hashes, "\t", true)
	if not FileAccess.file_exists(dir + HASHES_FILE) or FileAccess.get_file_as_string(dir + HASHES_FILE) != text:
		var file: FileAccess = FileAccess.open(dir + HASHES_FILE, FileAccess.WRITE)
		if file == null:
			return ctx.fail("BakeKits: cannot write %s" % HASHES_FILE)
		file.store_string(text)
		var err: Error = file.get_error()
		file.close()
		if err != OK:
			return ctx.fail("BakeKits: write failed %s" % HASHES_FILE)
	ctx.log("kits rewritten %d of %d" % [_written, hashes.size()])
	ctx.log(PixelLitSwap.summary())
	return true


#Records the digest of mesh under name and saves it when changed or absent; false after a failed save.
func _keep(ctx: MapBakeContext, dir: String, name: String, mesh: ArrayMesh, old: Dictionary, hashes: Dictionary) -> bool:
	var h: HashingContext = HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	for s: int in mesh.get_surface_count():
		h.update(var_to_bytes(mesh.surface_get_arrays(s)))
	var digest: String = h.finish().hex_encode()
	hashes[name] = digest
	var path: String = dir + name + ".res"
	if String(old.get(name, "")) == digest and FileAccess.file_exists(path):
		return true
	if ResourceSaver.save(mesh, path) != OK:
		return ctx.fail("BakeKits: cannot save %s%s.res" % [dir, name])
	_written += 1
	return true
